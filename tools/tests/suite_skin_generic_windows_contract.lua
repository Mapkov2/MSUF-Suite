-- GenericWindows pooled-row lifecycle, the static Blizzard catalog contract and
-- the Blizzard window adapters that build on the shared AdapterKit.
local root = assert(arg[1], "Suite root required")
local skin = root .. "/MSUF_Suite_Skin/"
local dressingRoomOnly = arg[2] == "--dressing-room"
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

-- Adapter sections collect their failures, so one broken adapter cannot hide
-- the result of the others.
local failures = {}
local function Expect(value, message)
    checks = checks + 1
    if not value then failures[#failures + 1] = message end
end

local function Section(name, body)
    if arg[3] == "bag-slots" and name ~= "common menus" then return end
    if arg[3] == "window-chrome" and name ~= "catalog shop and customer support chrome" then return end
    local ok, message = pcall(body)
    if not ok then failures[#failures + 1] = name .. ": " .. tostring(message) end
end

local function ReadSource(path)
    local file = assert(io.open(path, "rb"))
    local source = file:read("*a")
    file:close()
    return source
end

-- Catalog: classified once at load, each entry fail-closed and diagnosable.
-- Catalog.lua holds the data and the review; CatalogGlass.lua classifies it.
-- Whether the catalog still matches its review (fingerprint, entry and root
-- counts) is this test's contract: an unreviewed edit fails here, while the
-- game keeps every entry it can classify.
local function Hash(text, seed, multiplier, modulus)
    local value = seed
    for index = 1, #text do
        value = (value * multiplier + text:byte(index)) % modulus
    end
    return value
end

-- Entry order, ids, categories, addon owners, skip flags and ordered roots.
local function CatalogFingerprint(entries)
    local parts = { tostring(#entries) }
    for index = 1, #entries do
        local entry = entries[index]
        parts[#parts + 1] = table.concat({
            type(entry.id) == "string" and entry.id or "",
            type(entry.category) == "string" and entry.category or "",
            type(entry.addon) == "string" and entry.addon or "",
            entry.skipGeneric == true and "1" or "0",
            type(entry.frames) == "table" and table.concat(entry.frames, "\31") or "",
        }, "\30")
    end
    local text = table.concat(parts, "\29")
    return ("%08x-%08x"):format(
        Hash(text, 216613626, 131, 2147483647),
        Hash(text, 16777619, 137, 2147483629))
end

-- The review problems of one loaded catalog data table.
local function ReviewProblems(data, catalog)
    local problems = {}
    local fingerprint = CatalogFingerprint(data.entries)
    if fingerprint ~= data.reviewedFingerprint then
        problems[#problems + 1] = "catalog-snapshot-unreviewed:" .. fingerprint
    end
    if #data.entries ~= data.reviewedEntries then
        problems[#problems + 1] = "catalog-entry-count:" .. #data.entries
    end
    if #catalog.frames ~= data.reviewedRoots then
        problems[#problems + 1] = "catalog-root-count:" .. #catalog.frames
    end
    return problems
end

local function HasProblem(problems, prefix)
    for _, problem in ipairs(problems) do
        if problem:sub(1, #prefix) == prefix then return true end
    end
    return false
end

if not dressingRoomOnly then
    -- Core/Client.lua loads before the catalog (TOC); the review is Retail's.
    local NS = { Client = { isForever = false } }
    assert(loadfile(skin .. "Adapters/Catalog.lua"))("MSUF_Suite_Skin", NS)
    local data = NS.BlizzardCatalogData
    local byte, concat, hashed = string.byte, table.concat, 0
    string.byte = function(...) hashed = hashed + 1; return byte(...) end
    assert(loadfile(skin .. "Adapters/CatalogGlass.lua"))("MSUF_Suite_Skin", NS)
    string.byte = byte
    Check(hashed == 0, "loading the catalog hashed it in game")
    local catalog = NS.BlizzardCatalog
    Check(catalog.glass.valid
        and #catalog.GetGlassErrors() == 0, "reviewed catalog is valid")
    local problems = ReviewProblems(data, catalog)
    Check(#problems == 0, "the catalog changed without its review: " .. table.concat(problems, ", "))

    local validated = 0
    hashed = 0
    string.byte = function(...) hashed = hashed + 1; return byte(...) end
    table.concat = function(...) hashed = hashed + 1; return concat(...) end
    for _ = 1, 50 do
        for _, entry in ipairs(catalog.entries) do
            if catalog.ValidateGlassEntry(entry) then
                validated = validated + 1
            end
        end
    end
    string.byte, table.concat = byte, concat
    Check(hashed == 0 and validated == 50 * #catalog.entries,
        "glass validation rehashed the catalog instead of using its load-time result")
    Check(not catalog.ValidateGlassEntry({ id = "foreign", frames = {} })
        and not catalog.ValidateGlassEntry(nil),
        "a foreign entry passed glass validation")

    local source = ReadSource(skin .. "Adapters/Catalog.lua")
    Check(not source:find("function", 1, true) and not source:find("NS.BlizzardCatalog =", 1, true),
        "Catalog.lua holds code again instead of data only")
    local function LoadModified(pattern, replacement)
        local modified, count = source:gsub(pattern, replacement)
        assert(count == 1, "catalog fixture pattern missing: " .. pattern)
        local copy = { Client = NS.Client }
        assert(loadstring(modified, "modified catalog"))("MSUF_Suite_Skin", copy)
        local modifiedData = copy.BlizzardCatalogData
        assert(loadfile(skin .. "Adapters/CatalogGlass.lua"))("MSUF_Suite_Skin", copy)
        return copy.BlizzardCatalog, modifiedData
    end
    -- An unreviewed catalog fails this contract; the game keeps its entries.
    local unreviewed, unreviewedData = LoadModified('local REVIEWED_CATALOG_FINGERPRINT = "[^"]+"',
        'local REVIEWED_CATALOG_FINGERPRINT = "00000000-00000000"')
    Check(HasProblem(ReviewProblems(unreviewedData, unreviewed), "catalog-snapshot-unreviewed:"),
        "the review contract missed an unreviewed catalog snapshot")
    Check(unreviewed.ValidateGlassEntry(unreviewed.entries[1]) and unreviewed.glass.valid,
        "an unreviewed catalog snapshot switched the catalog off in game")
    local recounted, recountedData = LoadModified("local REVIEWED_CATALOG_ROOTS = %d+", "local REVIEWED_CATALOG_ROOTS = 1")
    Check(HasProblem(ReviewProblems(recountedData, recounted), "catalog-root-count:"),
        "the review contract missed a changed root inventory")
    Check(recounted.ValidateGlassEntry(recounted.entries[1]),
        "a changed root inventory switched the catalog off in game")
    -- A root the review cannot classify closes only its own entry.
    local first = catalog.entries[1]
    local broken = LoadModified('id = "' .. first.id .. '",', 'id = "' .. first.id .. '", skipGeneric = true,')
    local brokenErrors = broken.GetGlassErrors()
    Check(not broken.ValidateGlassEntry(broken.entries[1]) and broken.ValidateGlassEntry(broken.entries[2])
        and #brokenErrors > 0 and brokenErrors[1].id == first.id,
        "an unclassifiable entry did not close alone with a listed reason")
end

-- Blizzard's callback isolation (securecallfunction): an error is reported to
-- the error handler and the caller goes on. Reports are counted, so a
-- boundary can be shown to report instead of swallowing.
local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2, table.maxn(results))
end

-- hooksecurefunc post-hooks: the original runs first, then the hook.
function hooksecurefunc(target, method, callback)
    if type(target) == "string" then
        target, method, callback = _G, target, method
    end
    local original = target[method]
    assert(type(original) == "function", "hook target missing: " .. tostring(method))
    target[method] = function(...)
        original(...)
        callback(...)
    end
end

-- GenericWindows with the real Safety, AdapterKit and Catalog and stubbed renderers.
local locked = false
local listener
local listeners = {}
local counters = { attach = 0, yellow = 0, checkmarks = 0, unregister = 0 }
local yellowFrames
local registered = {}
local createdFrames = {}

local function NewFrame()
    local frame = { scripts = {}, events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(name, callback) self.scripts[name] = callback end
    function frame:HookScript(name, callback) self.scripts[name] = callback end
    function frame:SetParent(parent) self.parent = parent end
    function frame:GetParent() return self.parent end
    function frame:ClearAllPoints() end
    function frame:SetAllPoints() end
    function frame:SetFrameStrata() end
    function frame:SetFrameLevel() end
    function frame:EnableMouse(enabled) self.mouse = enabled end
    function frame:IsVisible() return self.shown and (not self.parent or self.parent.shown ~= false) end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    createdFrames[#createdFrames + 1] = frame
    return frame
end
CreateFrame = function() return NewFrame() end
ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
-- Global callbacks the window adapters register; none fires in this contract.
EventRegistry = { RegisterCallback = function() end, UnregisterCallback = function() end }

local NS
NS = {
    -- The skin's locale table (Locales/Localization.lua) is ready before
    -- any of this runs; here every key reads as itself.
    L = setmetatable({}, { __index = function(_, key) return key end }),
    IsCombatLocked = function() return locked end,
    -- The skin's handle on the Suite core (Core/Bootstrap.lua).
    SuiteCore = function() return MSUFSuite end,
    Client = {
        IsAddOnLoaded = function() return true end,
        HasAddOn = function() return true end,
    },
    CombatGate = {
        RunOrDefer = function(_, callback)
            if locked then return false, "combat" end
            callback()
            return true
        end,
        Cancel = function() end,
        -- This gate never keeps a job for later.
        IsPending = function() return false end,
    },
    Surface = {
        Attach = function(target, spec)
            counters.attach = counters.attach + 1
            target.surfaceSpec = spec
            return { spec = spec, edge = { SetDrawLayer = function() end } }
        end,
        -- The update-hook attach (Surface.Ensure) counts as an attach here.
        Ensure = function(target, spec) return NS.Surface.Attach(target, spec) end,
        SetVisible = function(target, visible) target.surfaceVisible = visible end,
        SetActive = function(target, active) target.surfaceActive = active end,
    },
    Cosmetics = {
        Fade = function() return true end,
        FadeDecoration = function() return true end,
        HideDecoration = function() return true end,
        FadeNineSlice = function() end,
        VisitNineSlice = function(nineSlice, visit, owner)
            if type(nineSlice) ~= "table" then return end
            for _, key in ipairs({ "TopLeftCorner", "TopRightCorner", "BottomLeftCorner",
                "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }) do
                if nineSlice[key] then visit(nineSlice[key], owner) end
            end
        end,
        FadeDialogHeader = function() end,
        Restore = function() end,
        RestoreOwner = function() end,
        SuppressVertexAlpha = function() end,
        Hide = function() return true end,
        ClearAtlas = function() return true end,
        GetOwner = function() return nil end,
    },
    ControlSkin = {
        MarkFixedButtonSpec = function(spec) return spec end,
        IsWarm = function() return false end,
        GetOwner = function(target) return target.controlOwner end,
        DisableOwner = function() end,
        RefreshOwner = function() end,
        Refresh = function() return true end,
        IsApplied = function() return false end,
    },
    IconSkin = {
        Apply = function() return {} end,
        DisableOwner = function() end,
        GetOwner = function() return nil end,
    },
    ScrollBarSkin = { DisableOwner = function() end },
    Registry = {
        RegisterRootFlush = assert,
        ClosedWindowRoot = function() end,
        ClosedCache = function() return {} end,
        AddListener = function(owner, callback)
            listeners[owner] = callback
            if owner == NS.GenericWindows then listener = callback end
        end,
        RemoveListener = function(owner) listeners[owner] = nil end,
        GetSurface = function() return nil end,
        -- Coalesced repaints run at once here.
        QueueJob = function(job) job() end,
    },
    Theme = { GetColor = function() return 1, 1, 1, 1 end },
    BlizzardYellow = {
        TrackFrame = function(frame)
            counters.yellow = counters.yellow + 1
            if yellowFrames then yellowFrames[frame] = true end
        end,
        TrackFrames = function(frames, count)
            for index = 1, count do
                counters.yellow = counters.yellow + 1
                if yellowFrames then yellowFrames[frames[index]] = true end
            end
        end,
        TrackMenuSelection = function() end,
    },
    Checkmarks = {
        TrackFrame = function() counters.checkmarks = counters.checkmarks + 1 end,
        TrackDropdown = function() end,
        IsDropdown = function() return false end,
        GetWindowAction = function() return nil end,
        UntrackOwner = function() end,
        TrackTexture = function() return true end,
        UntrackTexture = function() end,
        TrackButton = function() return true end,
    },
    WindowActionSkin = {
        GetExplicitKind = function() return nil end,
        Apply = function() return nil end,
        SyncNativeVisual = function() return nil end,
        DisableOwner = function() end,
    },
    WindowControls = { TrackFocus = function() end, Attach = function() end, DisableOwner = function() end },
    -- Adapters that load after the generic windows; none owns a frame here.
    CharacterDetails = { IsHost = function() return false end },
    CharacterStats = { IsHost = function() return false end },
    EQoLCharacter = { IsHost = function() return false end },
    MacroWindow = { Apply = function() end, Disable = function() end },
    CatalogShopMotion = { Apply = function() end, Disable = function() end },
    QuestText = { Activate = function() end, Deactivate = function() end },
    Adapters = { Refresh = function() return true end },
}
-- The shared value helpers and the Retail Micro Bar line length of
-- Defaults.lua, which loads before every adapter.
do
    local defaults = { Client = NS.Client }
    assert(loadfile(skin .. "Core/Defaults.lua"))("MSUF_Suite_Skin", defaults)
    assert(loadfile(skin .. "Core/DefaultsLooks.lua"))("MSUF_Suite_Skin", defaults)
    NS.Clamp, NS.IsListed = defaults.Clamp, defaults.IsListed
    NS.MicroMenuMaxButtonsPerLine = defaults.MicroMenuMaxButtonsPerLine
end
local function ColdSource(file)
    local baseline = os.getenv("SUITE_SKIN_COLD_BASELINE")
    local path = baseline and baseline .. "/MSUF_Suite_Skin/" .. file
    local found = path and io.open(path, "rb")
    if found then found:close(); return path end
    return skin .. file
end
-- Safety reads issecretvalue at load; "generic traversal secrets" assigns it later.
local fixtureMode, fixtureFlavor = ...
if fixtureMode == "flight-map-fixture" then NS.Client.isForever = fixtureFlavor == "Forever" end
if dressingRoomOnly then NS.Client.isForever = arg[3] == "Forever" end
dofile(root .. "/tools/tests/suite_test_support.lua").SecretValues()
for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "Core/SuiteOwnership.lua",
    "Adapters/Catalog.lua", "Adapters/CatalogGlass.lua",
    "Adapters/AdapterKit.lua", "Adapters/AdapterTextColors.lua", "Adapters/SharedChrome.lua",
    "Adapters/GenericWindows.lua", "Adapters/GenericWindowsNodes.lua", "Adapters/GenericWindowsFrames.lua",
    "Adapters/FlightMapChrome.lua", "Adapters/GenericWindowsCatalog.lua" }) do
    assert(loadfile(ColdSource(file)))("MSUF_Suite_Skin", NS)
end
local GenericWindows = NS.GenericWindows
local Kit = NS.AdapterKit
local genericLoadFrame = createdFrames[#createdFrames]

local function Frame(name, children)
    local frame = { name = name, children = children or {}, childReads = 0 }
    function frame:GetObjectType() return "Frame" end
    function frame:GetName() return self.name end
    function frame:CreateTexture() return {} end
    function frame:GetChildren()
        self.childReads = self.childReads + 1
        return unpack(self.children)
    end
    function frame:GetNumChildren() return #self.children end
    return frame
end

if fixtureMode == "flight-map-fixture" then
    local initialChecks = checks
    return {
        NS = NS, loadFrame = genericLoadFrame, source = ColdSource, frame = Frame, expect = Expect,
        inCombat = function() return locked end,
        setCombat = function(value) locked = value end,
        noErrors = function() assert(#reported == 0, table.concat(reported, "\n")) end,
        finish = function()
            assert(#failures == 0, table.concat(failures, "\n"))
            return checks - initialChecks
        end,
    }
end

Section("dressing room side panels and controls", function()
    local previousFade, previousApply = NS.Cosmetics.Fade, NS.ControlSkin.ApplyButton
    local previousTimer, previousRoot = C_Timer, _G.DressUpFrame
    local queue = {}
    C_Timer = { After = function(_, callback) queue[#queue + 1] = callback end }
    NS.Cosmetics.Fade = function(region)
        region.alpha = 0
        return true
    end
    NS.ControlSkin.ApplyButton = function(button, _, spec)
        button.controlSpec = spec
        if button.Background and spec.regions and spec.regions[1] == "Background" then button.Background.alpha = 0 end
        if button.Middle then button.Middle.alpha = 0 end
        return true
    end
    local function Texture(atlas)
        return { alpha = 1, GetObjectType = function() return "Texture" end, GetAtlas = function() return atlas end }
    end
    local root = Frame("DressUpFrame")
    root.shown = false
    function root:IsVisible() return self.shown end
    local function Child(kind)
        local child = Frame(nil)
        function child:GetParent() return root end
        function child:GetObjectType() return kind end
        function child:HookScript(script, callback) self[script] = callback end
        return child
    end
    root.HookScript = function(self, script, callback) self[script] = callback end
    local details, selection = Child("Frame"), Child("Frame")
    root.CustomSetDetailsPanel, root.SetSelectionPanel = details, selection
    details.BlackBackground, details.ClassBackground = Texture(), Texture()
    selection.BlackBackground = Texture()
    local detailBorder, itemIcon = Texture("dressingroom-sideframe"), Texture("loottoast-itemborder-green")
    function details:GetRegions() return self.BlackBackground, self.ClassBackground, detailBorder, itemIcon end
    selection.Border = Texture("dressingroom-sideframe")
    function selection:GetRegions() return self.BlackBackground, self.Border end

    local toggle, dropdown, link = Child("Button"), Child("DropdownButton"), Child("DropdownButton")
    local toggleIcon = Texture("dressingroom-button-appearancelist-up")
    function toggle:GetNormalTexture() return toggleIcon end
    dropdown.Background, dropdown.Arrow, link.Middle = Texture(), Texture(), Texture()
    root.ToggleCustomSetDetailsButton, root.CustomSetDropdown, root.LinkButton = toggle, dropdown, link
    _G.DressUpFrame = root

    -- GenericWindows is deliberately not run. These are the named parts on
    -- Blizzard's portrait shell, which can appear before the catalog visits it.
    local owner = "dressing-room-contract"
    NS.SharedChrome.Apply(owner)
    Expect(details.surfaceSpec and selection.surfaceSpec, "shared chrome did not paint both panels on startup")
    Expect(toggle.surfaceSpec and toggleIcon.alpha == 1, "appearance-list toggle lost its Suite surface or native icon")
    Expect(dropdown.Background.alpha == 0 and link.Middle.alpha == 0 and dropdown.Arrow.alpha == 1,
        "native outfit controls were missed or lost the dropdown arrow")
    local function RestoreNativePaint()
        dropdown.Background.alpha, link.Middle.alpha = 1, 1
        detailBorder.alpha, selection.Border.alpha = 1, 1
    end
    root.shown = true
    if root.OnShow then root:OnShow() end
    RestoreNativePaint()
    if details.OnShow then details:OnShow() end
    if selection.OnShow then selection:OnShow() end
    Expect(#queue == 1, "opening the window and its panels must queue one post-show repaint")
    if queue[1] then table.remove(queue, 1)() end
    Expect(detailBorder.alpha == 0 and selection.Border.alpha == 0, "late native gold borders remained visible")
    Expect(dropdown.Background.alpha == 0 and link.Middle.alpha == 0, "late stock button art remained visible")
    Expect(details.BlackBackground.alpha == 0 and details.ClassBackground.alpha == 0 and selection.BlackBackground.alpha == 0,
        "native dressing room panel backgrounds still cover the Suite skin")
    Expect(itemIcon.alpha == 1, "dressing room skin touched item quality art")

    if details.OnShow then details:OnShow() end
    NS.SharedChrome.Disable(owner)
    RestoreNativePaint()
    if queue[1] then table.remove(queue, 1)() end
    Expect(details.surfaceVisible == false and selection.surfaceVisible == false and detailBorder.alpha == 1,
        "a queued dressing room repaint survived disabling the skin")
    if root.OnShow then root:OnShow() end
    Expect(#queue == 0, "disabled dressing room scheduled a fresh repaint")
    C_Timer, _G.DressUpFrame = previousTimer, previousRoot
    NS.Cosmetics.Fade, NS.ControlSkin.ApplyButton = previousFade, previousApply
end)

if dressingRoomOnly then
    assert(#failures == 0, table.concat(failures, "\n"))
    assert(#reported == 0, table.concat(reported, "\n"))
    print("Dressing room checks passed: " .. checks)
    return
end

local rowChild = Frame(nil)
local rowOne, rowTwo = Frame(nil, { rowChild }), Frame(nil)
local scrollBox = Frame("ContractScrollBox")
scrollBox.rows = { rowOne }
function scrollBox:HasView() return true end
function scrollBox:RegisterCallback(event, callback, owner)
    registered[owner] = { event = event, callback = callback }
end
function scrollBox:UnregisterCallback(event, owner)
    counters.unregister = counters.unregister + 1
    registered[owner] = nil
end
function scrollBox:ForEachFrame(callback)
    for _, row in ipairs(self.rows) do callback(row) end
end
function scrollBox:Initialize(row)
    for owner, registration in pairs(registered) do
        registration.callback(owner, row)
    end
end
local window = Frame("ContractWindow", { scrollBox })
local MODE = { role = "shell", allowImplicitProtected = true }

Section("selected macro icon", function()
    local fade = NS.Cosmetics.Fade
    local function Checkbox()
        local box = Frame()
        box.normal = { alpha = 1 }
        function box:GetObjectType() return "CheckButton" end
        function box:GetNormalTexture() return self.normal end
        return box
    end
    local selected, ordinary = Checkbox(), Checkbox()
    selected.Icon = selected.normal
    local macros = Frame("MacroFrame", { selected, ordinary })
    macros.SelectedMacroButton = selected
    NS.Cosmetics.Fade = function(region) region.alpha = 0 return true end
    GenericWindows.ApplyFrame(macros, "macro", MODE)
    selected.Icon.file = 102
    GenericWindows.ApplyFrame(macros, "macro", MODE)
    NS.Cosmetics.Fade = fade
    Check(selected.Icon.alpha == 1 and ordinary.normal.alpha == 0, "selected macro icon faded like checkbox art")
end)
Check(GenericWindows.ApplyFrame(window, "contract", MODE), "generic window did not apply")
do
    local divider = Frame(nil)
    divider.isSpacer = true
    function divider:GetObjectType() return "Button" end
    function divider:GetFontString() return self end
    scrollBox:Initialize(divider)
    Check(not divider.surfaceSpec, "a pooled divider acquired a row surface")
    GenericWindows.ApplyFrame(Frame(nil, { divider }), "contract", MODE)
    Check(not divider.surfaceSpec, "a divider acquired button hover art during a subtree pass")
end
Check(next(registered) ~= nil and rowOne.childReads == 1 and rowOne.surfaceSpec
    and rowOne.surfaceSpec.listItem == true,
    "visible pooled row did not receive its full skin pass at registration")

counters.attach, counters.yellow = 0, 0
yellowFrames = {}
scrollBox:Initialize(rowOne)
Check(counters.attach == 0 and counters.checkmarks > 0 and yellowFrames[rowOne],
    "recycled row repeated the full frame-skin pass instead of refreshing its state")
Expect(yellowFrames[rowChild] == true,
    "a recycled row refreshed Blizzard gold only on its own regions, not in its child frames")
yellowFrames = nil

scrollBox:Initialize(rowTwo)
Check(rowTwo.childReads == 1 and rowTwo.surfaceSpec == rowOne.surfaceSpec,
    "new pooled row was not skinned once with the shared row spec")

collectgarbage("collect")
collectgarbage("stop")
local before = collectgarbage("count")
for _ = 1, 2000 do
    scrollBox:Initialize(rowOne)
    scrollBox:Initialize(rowTwo)
end
local grown = collectgarbage("count") - before
collectgarbage("restart")
Check(grown < 1, ("pooled row refresh allocated %.2f KB for 4000 callbacks"):format(grown))
rowOne.childReads, counters.yellow = 0, 0
scrollBox:Initialize(rowOne)
Check(rowOne.childReads == 0 and counters.yellow > 0,
    "a recycled row enumerated its children again instead of revisiting its recorded subtree")

do
    -- Supply the same immediate child tuple that the glyph pass already reads.
    local previous, replacement = NS.Checkmarks.TrackFrame, Frame(nil)
    local testRow = Frame(nil, { rowChild })
    scrollBox:Initialize(testRow)
    NS.Checkmarks.TrackFrame = function(frame, owner, tracked, pass)
        if pass then
            pass.collected = true
            for _, child in ipairs(frame.children) do pass.append(pass, child) end
        end
        return previous(frame, owner, tracked)
    end
    scrollBox:Initialize(testRow)
    yellowFrames = {}
    testRow.children[1] = replacement
    scrollBox:Initialize(testRow)
    Check(yellowFrames[replacement] and not yellowFrames[rowChild], "same-count row child replacement kept stale text")
    yellowFrames = {}
    testRow.children[1] = nil
    scrollBox:Initialize(testRow)
    Check(not yellowFrames[replacement] and yellowFrames[testRow], "a row continued visiting its removed child")
    yellowFrames = {}
    testRow.children[1] = rowChild
    scrollBox:Initialize(testRow)
    Check(yellowFrames[rowChild] and not yellowFrames[replacement], "a previously empty row missed its new label")
    NS.Checkmarks.TrackFrame, yellowFrames = previous, nil
end

-- The visible row pays one effective-visibility read to suppress all of its
-- cosmetic work while hidden. Budget this accepted gate separately.
do
    local instructions, visibilityReads = 0, 0
    function scrollBox:IsVisible() visibilityReads = visibilityReads + 1; return true end
    local function CountInstruction() instructions = instructions + 1 end
    debug.sethook(CountInstruction, "", 1)
    scrollBox:Initialize(rowOne)
    debug.sethook()
    print(("Visible row budget: %d VM; %d visibility reads"):format(instructions, visibilityReads))
    -- Accepted: the public-row guard adds 20 VM instructions (175 -> 195).
    -- One native visibility read; hidden rows perform no cosmetic pass.
    Check(instructions <= 210 and visibilityReads <= 1, "visible row exceeded its visibility gate budget")
    scrollBox.IsVisible = nil
end

locked = true
rowOne.childReads, counters.yellow = 0, 0
scrollBox:Initialize(rowOne)
locked = false
Check(rowOne.childReads == 0 and counters.yellow > 0, "safe pooled native text was not repainted in combat")

Check(type(listener) == "function", "row registration did not follow theme changes")
counters.attach = 0
listener(GenericWindows, "theme", "look")
scrollBox:Initialize(rowOne)
Check(counters.attach == 1, "theme change did not invalidate the pooled row skin")
counters.attach = 0
listener(GenericWindows, "category", "group")
scrollBox:Initialize(rowOne)
Check(counters.attach == 0, "a category notification re-skinned pooled rows")

Check(GenericWindows.Disable("contract") and counters.unregister == 1 and next(registered) == nil,
    "disable did not unregister the pooled row callback")
rowOne.childReads = 0
Check(GenericWindows.ApplyFrame(window, "contract", MODE) and rowOne.childReads == 1,
    "re-enabling did not re-skin the visible pooled row")

Section("graphics options pooled row", function()
    -- Graphics.xml gives one pooled quality section both Base and Raid tabs.
    -- Even the hidden tab consumes traversal nodes. Each dropdown owns
    -- three separate buttons, plus the row wrapper and NewFeature frame.
    local function Child(parent, key, objectType)
        local frame = Frame(nil)
        frame.GetParent = function() return parent end
        if objectType then frame.GetObjectType = function() return objectType end end
        parent.children[#parent.children + 1] = frame
        parent[key] = frame
        return frame
    end

    local buttons = {}
    local function QualityControls(row, key)
        local group = Child(row, key)
        for index = 1, 12 do
            local option = Child(group, index)
            local control = Child(option, "Control")
            Child(option, "NewFeature")
            local back = Child(control, "DecrementButton", "Button")
            local nextButton = Child(control, "IncrementButton", "Button")
            local dropdown = Child(control, "Dropdown", "DropdownButton")
            back.normalAtlas = "common-dropdown-icon-back"
            nextButton.normalAtlas = "common-dropdown-icon-next"
            buttons[#buttons + 1] = back
            buttons[#buttons + 1] = nextButton
            buttons[#buttons + 1] = dropdown
        end
        for _, key in ipairs({ "GraphicsQuality", "ViewDistance", "EnvironmentDetail", "GroundClutter" }) do
            local slider = Child(Child(group, key), "SliderWithSteppers")
            Child(slider, "Back", "Button")
            Child(slider, "Forward", "Button")
            Child(slider, "Slider", "Slider")
        end
        return group
    end

    local apply, isDropdown = NS.ControlSkin.ApplyButton, NS.Checkmarks.IsDropdown
    local applyScrollBar = NS.ScrollBarSkin.Apply
    NS.ScrollBarSkin.Apply = function() return false end
    local paints, trackDropdown, classified, repeated = 0, NS.Checkmarks.TrackDropdown, {}, 0
    NS.Checkmarks.TrackDropdown = function(frame)
        local dropdown = frame:GetObjectType() == "DropdownButton"
        classified[frame] = true
        return dropdown, dropdown
    end
    NS.Checkmarks.IsDropdown = function(frame)
        if classified[frame] then repeated = repeated + 1 end
        return frame:GetObjectType() == "DropdownButton"
    end
    NS.ControlSkin.ApplyButton = function()
        paints = paints + 1
        return true
    end
    local graphics = Frame(nil)
    Child(graphics, "Button", "Button")
    Child(graphics, "NineSlice")
    Child(graphics, "RaidTab", "Button")
    Child(graphics, "BaseTab", "Button")
    QualityControls(graphics, "BaseQualityControls")
    local raid = QualityControls(graphics, "RaidQualityControls")
    Child(raid.GraphicsQuality, "Checkbox", "CheckButton")
    raid.IsShown = function() return false end
    scrollBox:Initialize(graphics)
    local coldPaints = paints
    NS.Checkmarks.TrackDropdown = trackDropdown
    Expect(next(classified) and repeated == 0, "button dispatch repeated a known dropdown classification")
    Expect(coldPaints == #buttons, ("graphics row styled %d/%d buttons across Base and Raid"):format(paints, #buttons))

    local warmup = graphics.childReads
    scrollBox:Initialize(graphics)
    Expect(graphics.childReads == warmup + 1, "graphics row did not build the reusable refresh list")
    local reads = graphics.childReads
    yellowFrames = {}
    scrollBox:Initialize(graphics)
    local refreshed = 0
    for _, button in ipairs(buttons) do
        if yellowFrames[button] then refreshed = refreshed + 1 end
    end
    Expect(refreshed == #buttons, "a recycled graphics row missed some native button text")
    yellowFrames = nil

    collectgarbage("collect")
    collectgarbage("stop")
    local memory = collectgarbage("count")
    for _ = 1, 512 do scrollBox:Initialize(graphics) end
    local grown = collectgarbage("count") - memory
    collectgarbage("restart")
    Expect(grown < 1, ("graphics row refresh allocated %.2f KB for 512 callbacks"):format(grown))
    Expect(graphics.childReads == reads and paints == coldPaints, "recycling graphics repeated traversal or skinning")
    NS.ControlSkin.ApplyButton, NS.Checkmarks.IsDropdown = apply, isDropdown
    NS.ScrollBarSkin.Apply = applyScrollBar
end)

-- The catalog entry list is sorted once; counts reuse it.
Check(GenericWindows.GetCounts().total > 0, "reviewed catalog entries are missing")
local sort, sorted = table.sort, 0
table.sort = function(...) sorted = sorted + 1; return sort(...) end
GenericWindows.GetCounts()
GenericWindows.GetCategories()
local catalogCount = GenericWindows.GetCounts().total
table.sort = sort
Check(sorted == 0 and catalogCount > 0, "catalog entries were rebuilt for a status query")

-- Surfaces a running Suite module replaces stay with that module
-- (Core/SuiteOwnership.lua); free ones keep their skin.
local suiteOwned = {}
MSUFSuite = { Suite = { OwnsBlizzardSurface = function(surface) return suiteOwned[surface] == true end } }
-- The chat adapter keeps its colour ledger in the Suite core's skin boundary.
dofile(root .. "/tools/tests/suite_test_support.lua").SuiteSkinBoundary(root, MSUFSuite)
assert(loadfile(skin .. "Core/SuiteOwnership.lua"))("MSUF_Suite_Skin", NS)

local faded, fade = {}, NS.Cosmetics.Fade
NS.Cosmetics.Fade = function(region, ...)
    faded[region] = true
    return fade(region, ...)
end
local freeBag = Frame("ContainerFrameCombinedBags")
freeBag.Bg = {}
ContainerFrameCombinedBags = freeBag
Check(GenericWindows.ApplyFrame(freeBag, "bags", MODE) and freeBag.surfaceSpec and faded[freeBag.Bg],
    "a bag window without the Bags module lost its skin")
suiteOwned.bagWindows = true
local ownedBag = Frame("ContainerFrameCombinedBags")
ownedBag.Bg = {}
ContainerFrameCombinedBags = ownedBag
Check(GenericWindows.ApplyFrame(ownedBag, "bags", MODE) and ownedBag.surfaceSpec == nil
    and not faded[ownedBag.Bg], "the skin painted a bag shell the Bags module owns")
NS.Cosmetics.Fade = fade
Check(MODE.rootSurface == nil and MODE.preserveRootArt == nil, "the owned bag mode changed the caller's mode")
local otherWindow = Frame("ContractOtherWindow")
Check(GenericWindows.ApplyFrame(otherWindow, "bags", MODE) and otherWindow.surfaceSpec,
    "the bag shell rule reached another window")
ContainerFrameCombinedBags = nil
suiteOwned.bagWindows = nil

local bagBarEntry
for _, entry in ipairs(NS.BlizzardCatalog.entries) do
    if entry.id == "hud-bag-bar" then bagBarEntry = entry end
end
suiteOwned.bagBar = true
local entryApplied, entryState = GenericWindows.ApplyEntry(bagBarEntry, "entries")
Check(not entryApplied and entryState == "disabled" and GenericWindows.GetStatus("hud-bag-bar") == "disabled",
    "the skin styled the bag bar DataTexts hides")
suiteOwned.bagBar = false
entryApplied, entryState = GenericWindows.ApplyEntry(bagBarEntry, "entries")
Check(entryState ~= "disabled", "the skin left a visible bag bar unstyled")

-- The Forever roots must travel through the real catalog's LoD dispatcher,
-- native X skinning and the normal shared geometry attachment.
do
    local forever = {}
    for key, value in pairs(NS) do forever[key] = value end
    local loaded, attached, painted = {}, {}, {}
    forever.Client = { isForever = true,
        IsAddOnLoaded = function(addon) return loaded[addon] == true end,
        HasAddOn = function() return true end }
    forever.WindowControls = { TrackFocus = function() end,
        Attach = function(frame, owner) attached[frame] = owner end,
        DisableOwner = function() end,
    }
    forever.ControlSkin = {}
    for key, value in pairs(NS.ControlSkin) do forever.ControlSkin[key] = value end
    forever.ControlSkin.ApplyButton = function(button) painted[button] = true; return {} end
    forever.Checkmarks = {}
    for key, value in pairs(NS.Checkmarks) do forever.Checkmarks[key] = value end
    forever.Checkmarks.GetWindowAction = function(button) return button.nativeClose and "close" or nil end
    assert(loadfile(arg[2] or skin .. "Adapters/Catalog.lua"))("MSUF_Suite_Skin", forever)
    local data = forever.BlizzardCatalogData
    for _, file in ipairs({ "Adapters/CatalogGlass.lua", "Adapters/GenericWindows.lua",
        "Adapters/GenericWindowsNodes.lua", "Adapters/GenericWindowsFrames.lua",
        "Adapters/FlightMapChrome.lua", "Adapters/GenericWindowsCatalog.lua" }) do
        assert(loadfile(skin .. file))("MSUF_Suite_Skin", forever)
    end
    Check(#ReviewProblems(data, forever.BlizzardCatalog) == 0 and forever.BlizzardCatalog.glass.valid,
        "Forever catalog fingerprint, root count or classifications are stale")
    local loader = createdFrames[#createdFrames]
    local legacy = forever.BlizzardCatalog.FindByFrame("LegacySystemFrame")
    Check(legacy.skipGeneric == true and data.dedicatedOwners[legacy.id] == "ForeverLegacyTree",
        "the Legacy window must stay outside the generic CheckButton traversal")
    for _, name in ipairs({ "PetStableFrame" }) do
        local entry = forever.BlizzardCatalog.FindByFrame(name)
        Check(entry ~= nil, name .. " has no Forever catalog entry")
        local panel = Frame(name)
        panel.scripts = {}
        function panel:HookScript(script, callback) self.scripts[script] = callback end
        panel.CloseButton = Frame(name .. "CloseButton")
        function panel.CloseButton:GetObjectType() return "Button" end
        panel.CloseButton.nativeClose, panel.CloseButton.shown = true, false
        local nativeClick = function() end
        panel.CloseButton.OnClick = nativeClick
        local prior = _G[name]
        _G[name] = panel
        local owner = "contract:forever:" .. name
        local applied, status = forever.GenericWindows.ApplyEntry(entry, owner)
        Check(not applied and status == "waiting" and loader.events.ADDON_LOADED
            and not attached[panel] and not painted[panel.CloseButton], name .. " skipped its native LoD gate")
        loaded[entry.addon] = true
        loader.scripts.OnEvent(loader, "ADDON_LOADED", entry.addon)
        Check(attached[panel] == owner and painted[panel.CloseButton] and panel.surfaceSpec,
            name .. " did not receive its native X skin and shared controls after addon load")
        Check(not loader.events.ADDON_LOADED and not panel.CloseButton.shown
            and panel.CloseButton.OnClick == nativeClick, name .. " changed native close behavior or retained a load poll")
        forever.GenericWindows.Disable(owner)
        _G[name] = prior
    end
end

Section("Loss of Control has one visual owner", function()
    local prior, priorBanner = LossOfControlFrame, BossBanner
    LossOfControlFrame, BossBanner = Frame("LossOfControlFrame"), Frame("BossBanner")
    local entry = assert(NS.BlizzardCatalog.FindByFrame("LossOfControlFrame"))
    local applied = GenericWindows.ApplyEntry(entry, "alerts")
    Expect(applied and LossOfControlFrame.childReads == 0 and BossBanner.childReads > 0,
        "the generic HUD pass must leave only the Loss of Control alert to SemanticHUD")
    GenericWindows.Disable("alerts")
    LossOfControlFrame, BossBanner = prior, priorBanner
end)

-- Cooldown viewers: Loss of Control keeps its skin, the viewers wait for
-- Blizzard only while the Suite cooldown manager is off.
local waits = 0
EventUtil = { ContinueOnAddOnLoaded = function() waits = waits + 1 end }
NS.Client.IsAddOnLoaded = function() return false end
local platform = {}
MSUF_NS = MSUF_NS or { Client = { Flavor = "Mainline" } }
assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))("MSUF_Suite", platform)
MSUFSuite.Safety = platform.Safety
assert(loadfile(skin .. "Adapters/SemanticHUD.lua"))("MSUF_Suite_Skin", NS)
suiteOwned.cooldownViewers = true
local hudApplied, hudState = NS.SemanticHUD.Apply("ownedHud")
Check(hudApplied and hudState == "applied" and waits == 0,
    "the skin waited for cooldown viewers the Suite cooldown manager owns")
NS.SemanticHUD.Disable("ownedHud")
suiteOwned.cooldownViewers = false
hudApplied, hudState = NS.SemanticHUD.Apply("freeHud")
Check(hudApplied and hudState == "waiting" and waits == 1,
    "the skin stopped styling cooldown viewers the Suite left to Blizzard")
NS.SemanticHUD.Disable("freeHud")
NS.Client.IsAddOnLoaded = function() return true end
EventUtil = nil

-------------------------------------------------------------------------------
-- Adapter sections
-------------------------------------------------------------------------------

local function Load(file, namespace)
    if file == "DeepWindows.lua" then
        local target = namespace or NS
        target.ProfessionTools = { Attach = function() end, Hide = function() end }
    end
    if file == "EncounterJournal.lua" then
        assert(loadfile(skin .. "Adapters/EncounterJournalPanels.lua"))("MSUF_Suite_Skin", namespace or NS)
    end
    local override = file == "PlayerSpells.lua" and os.getenv("SUITE_PLAYER_SPELLS_SOURCE")
    assert(loadfile(override or ColdSource("Adapters/" .. file)))("MSUF_Suite_Skin", namespace or NS)
end

-- A text region whose color reads back the way the client stores it.
local function Text(r, g, b, a)
    local text = { color = { r, g, b, a or 1 } }
    function text:GetObjectType() return "FontString" end
    function text:GetTextColor() return unpack(self.color) end
    function text:SetTextColor(red, green, blue, alpha)
        self.color = { red, green, blue, alpha or 1 }
    end
    return text
end

local function Near(left, right)
    return math.abs(left - right) <= 1 / 255
end

-- Counts GenericWindows passes per frame while body runs.
local function CountingApplyFrame()
    local calls = {}
    local original = GenericWindows.ApplyFrame
    GenericWindows.ApplyFrame = function(frame, ...)
        calls[frame] = (calls[frame] or 0) + 1
        return original(frame, ...)
    end
    return calls, function() GenericWindows.ApplyFrame = original end
end

-- A ScrollBox that reports rows to its registrations like CallbackRegistry.
local function RowBox()
    local box = { callbacks = {}, rows = {} }
    function box:RegisterCallback(_, callback, owner) self.callbacks[owner] = callback end
    function box:UnregisterCallback(_, owner) self.callbacks[owner] = nil end
    function box:ForEachFrame(callback)
        for _, row in ipairs(self.rows) do callback(row) end
    end
    function box:Initialize(row)
        for owner, callback in pairs(self.callbacks) do callback(owner, row) end
    end
    return box
end

Section("adapter kit colors", function()
    -- Colors read back with 8-bit precision. Neither a refresh nor the restore
    -- may mistake our installed color for the native one.
    local function Quantize(value) return math.floor(value * 255 + 0.5) / 255 end
    local font = Text(0.1, 0.2, 0.3, 1)
    function font:SetTextColor(r, g, b, a)
        self.color = { Quantize(r), Quantize(g), Quantize(b), Quantize(a or 1) }
    end
    local getColor = NS.Theme.GetColor
    NS.Theme.GetColor = function() return 0.8123, 0.4567, 0.1234, 1 end
    local colors = Kit.NewTextColors()
    Kit.SetTextColor(colors, font, "text")
    Kit.SetTextColor(colors, font, "text", true)
    Kit.RestoreTextColors(colors)
    NS.Theme.GetColor = getColor
    Expect(Near(font.color[1], 0.1) and Near(font.color[2], 0.2) and Near(font.color[3], 0.3),
        "restoring text colors compared floats exactly and kept the skin color")
end)

Section("selection indicator combat gate", function()
    local created = #createdFrames
    locked = true
    local shown = Kit.SelectionIndicator({ owner = "indicator", surfaces = Kit.WeakSet() }, {},
        Frame("ContractTab"), Frame("ContractPanel"))
    locked = false
    Expect(shown == false and #createdFrames == created,
        "a selection indicator was created or moved in combat")
end)

Section("profiler pin HUD keeps its skin and content-only opening effect", function()
    local pins, menu = Frame("PinDisplay"), Frame("ProfilerMenu")
    local contentOnly, callbackCount = {}, 0
    GenericWindows.SetMenuMotionProvider(function(frame, _, only)
        contentOnly[frame], callbackCount = only, callbackCount + 1
    end, function() end, function() end)
    Expect(GenericWindows.ApplyFrame(pins, "pins", { role = "shell", contentOnlyMotion = true })
        and GenericWindows.ApplyFrame(menu, "profiler", { role = "shell" }), "profiler surfaces failed to paint")
    Expect(pins.surfaceSpec and menu.surfaceSpec and callbackCount == 2
        and contentOnly[pins] == true and contentOnly[menu] == false,
        "profiler skin did not limit menu-tree observation to the interactive window")
    GenericWindows.Disable("pins")
    GenericWindows.Disable("profiler")
    GenericWindows.SetMenuMotionProvider(function() end, function() end, function() end)
end)

Section("native character stats stay outside generic skin registration", function()
    local stats = Frame("CharacterStatsPaneScrollBox")
    local list = Frame("CharacterStatsPaneScrollBoxScrollBox")
    stats.children = { list }
    function list:HasView() return true end
    function list:RegisterCallback() error("generic skin registered on the native stats list") end
    function list:ForEachFrame() end
    local character = Frame("CharacterFrame", { stats })
    local popup = Frame("GearManagerPopupFrame")
    _G.CharacterFrame, _G.GearManagerPopupFrame = character, popup
    local motion = {}
    GenericWindows.SetMenuMotionProvider(function(frame) motion[frame] = true end, function() end, function() end)
    Expect(GenericWindows.ApplyAll("native-character"), "native character catalog pass failed")
    Expect(character.childReads == 0 and stats.childReads == 0 and not motion[character],
        "generic skin traversed or registered menu motion on the native character window")
    Expect(GenericWindows.GetStatus("character") == "applied" and popup.surfaceSpec and motion[popup],
        "native character exclusion also skipped the separate gear manager popup")
    GenericWindows.Disable("native-character")
    GenericWindows.SetMenuMotionProvider(function() end, function() end, function() end)
    _G.CharacterFrame, _G.GearManagerPopupFrame = nil, nil
end)

Section("catalog entries are isolated", function()
    local raising = Frame("GearManagerPopupFrame")
    function raising:GetChildren() error("contract: GearManagerPopupFrame raised") end
    local bank = Frame("BankFrame")
    _G.GearManagerPopupFrame, _G.BankFrame = raising, bank
    local before = #reported
    local ok = pcall(GenericWindows.ApplyAll, "isolation")
    Expect(ok and bank.surfaceSpec ~= nil,
        "a raising catalog entry stopped the entries after it")
    Expect(GenericWindows.GetStatus("character") == "error" and #reported > before,
        "a raising catalog entry was not reported as an error")
    GenericWindows.Disable("isolation")

    -- Entries waiting for the same load-on-demand addon are isolated too.
    local laterBank = Frame("BankFrame")
    _G.BankFrame = laterBank
    local addonLoaded = false
    NS.Client.IsAddOnLoaded = function(addon)
        return addon ~= "Blizzard_UIPanels_Game" or addonLoaded
    end
    GenericWindows.ScheduleLoadOnDemand("bucket")
    addonLoaded = true
    ok = pcall(genericLoadFrame.scripts.OnEvent, genericLoadFrame, "ADDON_LOADED", "Blizzard_UIPanels_Game")
    NS.Client.IsAddOnLoaded = function() return true end
    Expect(ok and laterBank.surfaceSpec ~= nil,
        "a raising entry of a loaded addon stopped the other waiting entries")
    GenericWindows.Disable("bucket")
    _G.GearManagerPopupFrame, _G.BankFrame = nil, nil
end)

Section("shared chrome", function()
    local SharedChrome = NS.SharedChrome
    local calls, restore = CountingApplyFrame()
    _G.TalkingHeadFrame = setmetatable({}, {
        __index = function() error("contract: talking head raised") end,
    })
    local raid = Frame("RaidParentFrame")
    _G.RaidParentFrame = raid
    local entries = { Frame(nil), Frame(nil) }
    local queue = Frame("QueueStatusFrame")
    function queue:IsShown() return true end
    queue.statusEntriesPool = {
        EnumerateActive = function()
            local index = 0
            return function()
                index = index + 1
                return entries[index]
            end
        end,
    }
    _G.QueueStatusFrame = queue
    local choice = Frame("PlayerChoiceFrame")
    function choice:SetupOptions() end
    function choice:OnPageChanged() end
    _G.PlayerChoiceFrame = choice

    local before = #reported
    local ok = pcall(SharedChrome.Apply, "chrome")
    Expect(ok and calls[raid] == 1 and #reported == before + 1,
        "a raising chrome kind stopped the other kinds or was not reported")
    Expect(calls[queue] == 1 and calls[entries[1]] == 1 and calls[entries[2]] == 1,
        "the queue status root and entries were not skinned")

    for frame in pairs(calls) do calls[frame] = nil end
    SharedChrome:OnQueueStatusUpdated()
    SharedChrome:OnQueueStatusUpdated()
    Expect(calls[queue] == nil and calls[entries[1]] == nil,
        "queue updates re-skinned the status root and its known entries")
    entries[3] = Frame(nil)
    SharedChrome:OnQueueStatusUpdated()
    Expect(calls[entries[3]] == 1 and calls[entries[1]] == nil and calls[queue] == nil,
        "a new queue entry was not skinned alone")
    for owner, callback in pairs(listeners) do callback(owner, "theme", "look") end
    SharedChrome:OnQueueStatusUpdated()
    Expect(calls[queue] == 1 and calls[entries[1]] == 1,
        "a look change did not give the queue status one fresh pass")

    for frame in pairs(calls) do calls[frame] = nil end
    choice:SetupOptions()
    Expect(calls[choice] == 1, "rebuilt player choice options were not skinned")

    SharedChrome.Disable("chrome")
    restore()
    _G.TalkingHeadFrame, _G.RaidParentFrame, _G.QueueStatusFrame, _G.PlayerChoiceFrame = nil, nil, nil, nil
end)

Section("shared chrome battle.net toast", function()
    local SharedChrome = NS.SharedChrome
    local toast, timeAlert = Frame("BNToastFrame"), Frame("TimeAlertFrame")
    _G.BNToastFrame, _G.TimeAlertFrame = toast, timeAlert
    for _, owned in ipairs({ false, true }) do
        suiteOwned.battleNetToast = owned
        GenericWindows.ApplyAll("toast")
        SharedChrome.Apply("toast")
        Expect(toast.surfaceSpec == nil, owned and "shared chrome painted over the toast module"
            or "shared chrome skinned the native Battle.net toast with the toast skin off")
        Expect(timeAlert.surfaceSpec ~= nil, "shared chrome dropped the separate session-time alert skin")
        SharedChrome.Disable("toast")
        GenericWindows.Disable("toast")
        toast.surfaceSpec, timeAlert.surfaceSpec = nil, nil
    end
    Expect(NS.BlizzardCatalog.FindByFrame("BNToastFrame") == nil,
        "the general window catalog still claimed the Battle.net toast")
    _G.BNToastFrame, _G.TimeAlertFrame, suiteOwned.battleNetToast = nil, nil, nil
end)

Section("deep windows", function()
    -- A private namespace: the post-hooks installed here stay local.
    local deepNS = setmetatable({}, { __index = NS })
    local motionWatches, motionPlays = {}, 0
    deepNS.ContentMotion = {
        Watch = function(frame, owner)
            if not frame or frame == deepNS.protectedBook then return false end
            motionWatches[frame] = owner
            return true
        end,
        Play = function(frame, owner, skill)
            Check(locked and motionWatches[frame] == owner and skill == 171,
                "the combat profession switch bypassed the prepared page")
            motionPlays = motionPlays + 1
        end,
    }
    Load("DeepWindows.lua", deepNS)
    Load("DeepWindowsProfessions.lua", deepNS)
    local calls, restore = CountingApplyFrame()

    -- Blizzard_ProfessionsFrame.lua: ProfessionsMixin:Refresh refreshes every
    -- page (self.Pages) before its own title and tabs.
    local professionsMixin = {}
    function professionsMixin:Refresh()
        for _, page in ipairs(self.Pages) do page:Refresh(self.professionInfo) end
    end
    local craftingMixin = {}
    function craftingMixin:Init() end
    function craftingMixin:Refresh() end
    function craftingMixin:SchematicPostInit() end
    _G.ProfessionsMixin, _G.ProfessionsCraftingPageMixin = professionsMixin, craftingMixin
    -- XML frames carry their own copy of the mixin. The window holds about
    -- 1,200 nodes, most of them in its pages.
    local function Leaves(parent, count)
        for index = 1, count do
            local leaf = Frame(nil)
            leaf.parent = parent
            function leaf:GetParent() return self.parent end
            parent.children[index] = leaf
        end
    end
    local professions = Frame("ProfessionsFrame")
    professions.scripts = {}
    function professions:HookScript(script, callback) self.scripts[script] = callback end
    professions.Refresh = professionsMixin.Refresh
    local crafting = Frame(nil)
    for key, method in pairs(craftingMixin) do crafting[key] = method end
    function crafting:GetParent() return professions end
    professions.CraftingPage = crafting
    local schematic = Frame(nil)
    function schematic:GetParent() return crafting end
    crafting.SchematicForm = schematic
    local spec = Frame(nil)
    function spec:Refresh() end
    function spec:GetParent() return professions end
    professions.SpecPage = spec
    professions.Pages = { crafting, spec }
    local chrome = Frame(nil)
    function chrome:GetParent() return professions end
    Leaves(crafting, 600)
    crafting.children[#crafting.children + 1] = schematic
    Leaves(schematic, 100)
    Leaves(spec, 300)
    Leaves(chrome, 200)
    professions.children = { crafting, spec, chrome }
    _G.ProfessionsFrame = professions

    local traitMixin = {}
    function traitMixin:ApplyLayout() end
    _G.GenericTraitFrameMixin = traitMixin
    local traits = Frame("GenericTraitFrame")
    traits.scripts = {}
    function traits:HookScript(script, callback) self.scripts[script] = callback end
    traits.ApplyLayout = traitMixin.ApplyLayout
    _G.GenericTraitFrame = traits

    local queued = {}
    C_Timer = { After = function(_, callback) queued[#queued + 1] = callback end }
    local function NextFrame()
        while #queued > 0 do table.remove(queued, 1)() end
    end
    local descendants = {}
    local applyDescendant = GenericWindows.ApplyDescendant
    GenericWindows.ApplyDescendant = function(frame, ...)
        descendants[frame] = (descendants[frame] or 0) + 1
        return applyDescendant(frame, ...)
    end
    local function Reset()
        for frame in pairs(calls) do calls[frame] = nil end
        for frame in pairs(descendants) do descendants[frame] = nil end
    end

    local forever = NS.Client.isForever
    NS.Client.isForever = true
    function professions:RightTabSelected() end
    local book, rank = Frame(nil), Frame(nil)
    deepNS.protectedBook = book
    -- Forever's rank bar (ProfessionsRankBarTemplate): Background and Border
    -- are the ornate art; Fill and the Rank lane (y -3) carry the value.
    rank.Rank, rank.Background, rank.Border, rank.Fill = Frame(nil), {}, {}, {}
    function rank:GetFrameLevel() return 7 end
    local unlearn = Frame(nil)
    book.ProfessionsContentFrame = { PrimaryProfession1 = { StatusBar = rank, UnlearnButton = unlearn } }
    professions.BookPage = book
    -- Forever side tabs (LargeSideTabButtonTemplate): overview + one per profession.
    local function SideTab()
        local tab = Frame(nil)
        tab.Icon, tab.Background, tab.TabGlow = {}, {}, {}
        tab.SelectedTexture = { shown = false, IsShown = function(self) return self.shown end }
        function tab:SetChecked(checked) self.SelectedTexture.shown = checked end
        return tab
    end
    local overviewTab, miningTab = SideTab(), SideTab()
    professions.ProfessionsOverviewTab, professions.rightProfessionTabs = overviewTab, { miningTab }
    local rankFaded, rankButtons, rankTrack = {}, {}, nil
    local fadeBefore, applyButtonBefore, createBefore = NS.Cosmetics.Fade, NS.ControlSkin.ApplyButton, CreateFrame
    NS.Cosmetics.Fade = function(region, ...) rankFaded[region] = true; return fadeBefore(region, ...) end
    NS.ControlSkin.ApplyButton = function(button, owner, spec) rankButtons[button] = spec; return {} end
    -- The portrait (profession icon) and the anonymous ornate recipe frame.
    local portrait = {}
    professions.PortraitContainer = { portrait = portrait, GetFrameLevel = function() return 9 end }
    local insideFrame = { GetAtlas = function() return "common-insideframe" end }
    function schematic:GetRegions() return insideFrame end
    local ownedFrames = {}
    CreateFrame = function(frameType, name, parent)
        Check(parent == nil, "an owned frame was created with a parent (Forever SmartNavigation hook)")
        local frame = createBefore(frameType, name, parent)
        function frame:SetPoint(point, relative) self.points = (self.points or 0) + 1; self.lane = relative end
        function frame:SetFrameLevel(level) self.level = level end
        function frame:CreateTexture()
            local texture = {}
            function texture:SetTexture(path) self.path = path end
            function texture:SetDesaturated(value) self.desaturated = value end
            function texture:SetVertexColor() self.tinted = true end
            function texture:ClearAllPoints() end
            function texture:SetPoint(_, relative) self.anchor = self.anchor or relative end
            self.ring = texture
            return texture
        end
        ownedFrames[#ownedFrames + 1] = frame
        return frame
    end
    deepNS.DeepWindows.Apply("deep")
    -- First the rank track (book pass), then the portrait bezel.
    rankTrack = ownedFrames[1]
    local bezel = ownedFrames[2]
    Expect(bezel and bezel.parent == professions.PortraitContainer and bezel.level == 17
        and bezel.ring.desaturated and bezel.ring.tinted and bezel.ring.anchor == portrait,
        "the profession portrait missed its owned bezel")
    Expect(rankFaded[insideFrame], "Forever's ornate recipe frame (common-insideframe) stayed visible")
    NS.Cosmetics.Fade, NS.ControlSkin.ApplyButton, CreateFrame = fadeBefore, applyButtonBefore, createBefore
    Expect(rankTrack and rankTrack.parent == rank and rankTrack.lane == rank.Rank and rankTrack.points == 2
        and rankTrack.level == 6 and rankTrack.surfaceSpec and rankTrack.surfaceSpec.role == "status",
        "the Forever rank bar track is not an owned status surface on the Rank lane below the bar")
    Expect(rankFaded[rank.Background] and rankFaded[rank.Border] and not rankFaded[rank.Fill],
        "the rank bar faded its value fill or kept its ornate frame")
    Expect(rankButtons[unlearn] and rankButtons[unlearn].role == "button" and not rankFaded[unlearn],
        "the unlearn button stayed unskinned or lost its icon")
    for _, tab in ipairs({ overviewTab, miningTab }) do
        Expect(tab.surfaceSpec and tab.surfaceSpec.role == "navigation" and tab.surfaceSpec.selectionEdge
            and tab.surfaceSpec.radius == 6, "a Forever profession side tab missed the Legacy tab tile")
        Expect(rankFaded[tab.Background] and rankFaded[tab.SelectedTexture] and not rankFaded[tab.Icon],
            "a profession side tab kept its ornate frame or lost its icon")
    end
    -- Blizzard's SetChecked drives the tile's selection.
    local getSurface = NS.Registry.GetSurface
    NS.Registry.GetSurface = function(target)
        return target.surfaceSpec and { spec = target.surfaceSpec, visible = true } or nil
    end
    miningTab:SetChecked(true)
    overviewTab:SetChecked(false)
    NS.Registry.GetSurface = getSurface
    Expect(miningTab.surfaceActive == true and overviewTab.surfaceActive == false,
        "the profession side tab selection did not follow Blizzard's SetChecked")
    Expect(motionWatches[crafting] == "deep" and motionWatches[spec] == "deep" and motionWatches[rank] == "deep"
        and not motionWatches[book], "profession animations missed exact pages or targeted the protected book")
    locked = true
    professions:RightTabSelected({ skillLine = 164 })
    professions:RightTabSelected({ skillLine = 164 })
    professions:RightTabSelected({ skillLine = 171 })
    professions:RightTabSelected({ skillLine = 171 })
    professions:RightTabSelected({})
    Expect(motionPlays == 1, "the same-page combat animation missed a skill switch or replayed a refresh")
    locked, NS.Client.isForever = false, forever
    NextFrame()
    Reset()
    locked = true
    crafting:SchematicPostInit()
    Expect(calls[professions] == nil and descendants[schematic] == 1,
        "a safe combat recipe change did not paint its schematic immediately")
    locked = false
    NextFrame()
    Reset()
    function professions:IsProtected() return true, false end
    locked = true
    deepNS.DeepWindows:OnProfessionsTabSet(professions)
    crafting:SchematicPostInit()
    Expect(calls[professions] == 1 and descendants[schematic] == 1,
        "protected profession shell suppressed the safe schematic")
    professions.IsProtected = nil
    locked = false
    NextFrame()
    Reset()
    -- A recipe click (SchematicPostInit) re-skins the schematic at once, in
    -- Blizzard's call: no frame shows native art, and no full window pass.
    crafting:SchematicPostInit()
    Expect(calls[professions] == nil and descendants[schematic] == 1,
        "a recipe click ran a full profession pass or left its schematic unskinned until the next frame")
    crafting:SchematicPostInit()
    Expect(descendants[schematic] == 1, "one frame skinned the same schematic twice")
    NextFrame()
    Reset()
    crafting:Init()
    Expect(calls[professions] == nil and descendants[crafting] == 1,
        "a crafting page signal did not re-skin just that page")
    NextFrame()
    Reset()
    -- ProfessionsFrame:Refresh runs on every trade skill list update, so on
    -- every craft: its pages pass over their own subtrees, and the window,
    -- applied in this skin generation, takes no second full pass.
    professions:Refresh()
    Expect(calls[professions] == nil and descendants[crafting] == 1 and descendants[spec] == 1,
        "a profession window refresh walked the whole window again, or skipped a page")
    NextFrame()
    Reset()
    local function RefreshCost()
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        local ticks = 0
        debug.sethook(function() ticks = ticks + 1 end, "", 1)
        professions:Refresh()
        debug.sethook()
        local kilobytes = collectgarbage("count") - before
        collectgarbage("restart")
        NextFrame()
        Reset()
        return ticks, kilobytes
    end
    RefreshCost()
    -- Measured 2026-10-02 in this fixture (GC stopped): 3,129,656 VM
    -- instructions before the skin-generation guard (each page walked again
    -- inside the window's full pass) and 126.7 KB, 1,655,494 and 78.4 KB with
    -- it; budgets +2 %.
    local cost, kilobytes = RefreshCost()
    Expect(cost <= 1688600, ("a profession window refresh costs %d VM instructions (budget 1688600)"):format(cost))
    Expect(kilobytes <= 80, ("a profession window refresh allocates %.1f KB (budget 80)"):format(kilobytes))
    -- A tab switch gives the window its full pass; the other signals of that
    -- frame take none.
    deepNS.DeepWindows:OnProfessionsTabSet(professions)
    crafting:Init()
    crafting:SchematicPostInit()
    professions.scripts.OnShow(professions)
    Expect(calls[professions] == 1 and next(descendants) == nil,
        "one burst of profession lifecycle signals took more than one pass")
    NextFrame()
    -- Reopening a window applied in this skin generation takes no pass.
    Reset()
    professions.scripts.OnShow(professions)
    Expect(calls[professions] == nil, "reopening an applied profession window repeated its full pass")
    -- After a look change the first signal gives the window its full pass.
    for owner, callback in pairs(listeners) do callback(owner, "theme", "look") end
    crafting:SchematicPostInit()
    Expect(calls[professions] == 1 and next(descendants) == nil,
        "a look change did not give the profession window a full pass")
    NextFrame()

    Reset()
    traits:ApplyLayout()
    traits.scripts.OnShow(traits)
    Expect(calls[traits] == 1,
        "generic trait lifecycle hooks targeted the mixin instead of the existing frame")
    NextFrame()
    Reset()
    traits.scripts.OnShow(traits)
    Expect(calls[traits] == nil, "reopening an applied trait window repeated its full pass")
    C_Timer = nil
    GenericWindows.ApplyDescendant = applyDescendant

    -- The window families apply in their order from before the split (quest
    -- and bank, professions, customer orders, the warband collection, generic
    -- traits), and the customer-order window gets its pass.
    local customerOrders = Frame("ProfessionsCustomerOrdersFrame")
    _G.ProfessionsCustomerOrdersFrame = customerOrders
    local category, list = Frame(nil), Frame(nil)
    for _, key in ipairs({ "Text", "NormalTexture", "HighlightTexture", "SelectedTexture", "Lines", "SpacerLine" }) do
        category[key] = Frame(nil)
    end
    category.isSpacer = true
    function list:HasView() return true end
    function list:ForEachFrame(visit) visit(category) end
    customerOrders.BrowseOrders = { CategoryList = { ScrollBox = list } }
    local decorated
    deepNS.ControlSkin = setmetatable({
        ApplyButton = function(button, owner) if button == category then decorated = owner end return true end,
        GetOwner = function() return decorated end, IsApplied = function() return decorated ~= nil end,
        Disable = function(button) assert(button == category) decorated = nil end,
    }, { __index = NS.ControlSkin })
    local FAMILIES = {
        "Blizzard_UIPanels_Game", "Blizzard_Professions", "Blizzard_ProfessionsCustomerOrders",
        "Blizzard_Collections", "Blizzard_GenericTraitUI",
    }
    local isFamily, seen, order = {}, {}, {}
    for _, addon in ipairs(FAMILIES) do isFamily[addon] = true end
    local isAddOnLoaded = NS.Client.IsAddOnLoaded
    NS.Client.IsAddOnLoaded = function(addon)
        if isFamily[addon] and not seen[addon] then
            seen[addon] = true
            order[#order + 1] = addon
        end
        return true
    end
    Reset()
    deepNS.DeepWindows.Apply("family-order")
    NS.Client.IsAddOnLoaded = isAddOnLoaded
    Expect(table.concat(order, ",") == table.concat(FAMILIES, ","),
        "the deep window families applied in another order: " .. table.concat(order, ","))
    Expect(calls[customerOrders] == 1, "the customer-order window was not skinned")
    Expect(not decorated, "the fresh category divider acquired a control")
    for _, spacer in ipairs({ false, true, false }) do
        category.isSpacer = spacer
        deepNS.DeepWindows.Apply("family-order")
        Expect((decorated == nil) == spacer, "the recycled category did not release or reclaim its control")
    end
    deepNS.ControlSkin = nil
    deepNS.DeepWindows.Disable("family-order")
    _G.ProfessionsCustomerOrdersFrame = nil

    -- Every window is its own error boundary: a raising one is reported and
    -- the other windows still apply.
    deepNS.DeepWindows.Disable("deep")
    Expect(rankTrack and rankTrack.surfaceVisible == false, "disabling the deep windows left the rank bar track visible")
    Reset()
    local brokenProfessions = Frame("ProfessionsFrame")
    function brokenProfessions:GetChildren() error("contract: professions raised") end
    _G.ProfessionsFrame = brokenProfessions
    local reportedBefore = #reported
    local applied = pcall(deepNS.DeepWindows.Apply, "deep")
    Expect(applied and calls[traits] == 1 and #reported == reportedBefore + 1,
        "a raising deep window stopped the other windows or was not reported")
    _G.ProfessionsFrame = professions

    -- A raising bag renderer is reported, not raised into Blizzard's caller.
    local generate = function() end
    _G.ContainerFrame_GenerateFrame = generate
    deepNS.DeepWindows.InstallContainerGenerateHook(function() error("contract: bag renderer raised") end)
    local before = #reported
    local ok = pcall(_G.ContainerFrame_GenerateFrame, Frame("ContainerFrame1"))
    Expect(ok and #reported == before + 1,
        "a raising bag renderer escaped into ContainerFrame_GenerateFrame's caller")

    deepNS.DeepWindows.Disable("deep")
    restore()
    _G.ProfessionsFrame, _G.GenericTraitFrame, _G.ContainerFrame_GenerateFrame = nil, nil, nil
    _G.ProfessionsMixin, _G.ProfessionsCraftingPageMixin, _G.GenericTraitFrameMixin = nil, nil, nil
end)

-- The five carrier frames are secure buttons (Blizzard_Deprecated_ArenaUI): the
-- skin's portrait ring must hang on the plain frame that shows their border art.
Section("battleground carrier frames", function()
    local deepNS = setmetatable({}, { __index = NS })
    Load("DeepWindows.lua", deepNS)
    local isForever, createBefore = NS.Client.isForever, CreateFrame
    NS.Client.isForever = false
    Load("CarrierFrames.lua", deepNS)
    local created = {}
    CreateFrame = function(...)
        local frame = createBefore(...)
        function frame:CreateTexture()
            self.ring = { SetTexture = function() end, SetDesaturated = function() end, SetVertexColor = function() end,
                ClearAllPoints = function() end, SetPoint = function(ring, _, relative) ring.anchor = relative end }
            return self.ring
        end
        created[#created + 1] = frame
        return frame
    end
    local arts = {}
    for index = 1, 5 do
        local name = "ArenaEnemyMatchFrame" .. index
        local button, art = Frame(name), Frame(nil)
        function button:IsProtected() return true, true end
        function button:GetFrameLevel() return 3 end
        function button:CreateTexture() error("contract: a region on the secure carrier button") end
        function art:GetFrameLevel() return 5 end
        button.classPortrait = { GetParent = function() return button end }
        arts[index] = { art = art, portrait = button.classPortrait }
        _G[name], _G[name .. "ClassPortrait"] = button, button.classPortrait
        _G[name .. "Texture"] = { GetParent = function() return art end }
    end
    deepNS.DeepWindows.Apply("carriers")
    for index = 1, 5 do
        local bezel, expected = created[index], arts[index]
        Expect(bezel and bezel.parent == expected.art and bezel.ring.anchor == expected.portrait and bezel.shown,
            "the class portrait of carrier " .. index .. " got no ring")
    end
    deepNS.DeepWindows.Disable("carriers")
    Expect(created[1] and created[1].shown == false, "a carrier's portrait ring stayed after the skin was switched off")
    Expect(#created == 5, "the carrier rings were created more than once")
    CreateFrame, NS.Client.isForever = createBefore, isForever
    for index = 1, 5 do
        local name = "ArenaEnemyMatchFrame" .. index
        _G[name], _G[name .. "ClassPortrait"], _G[name .. "Texture"] = nil, nil, nil
    end
end)

local function MicroTimers(queue)
    return {
        After = function(_, callback) queue[#queue + 1] = callback end,
        NewTimer = function(_, callback)
            local cancelled = false
            queue[#queue + 1] = function() if not cancelled then callback() end end
            return { Cancel = function() cancelled = true end }
        end,
    }
end

local function CheckBankChrome(isForever)
    local client = setmetatable({ isForever = isForever }, { __index = NS.Client })
    local deepNS = setmetatable({ Client = client }, { __index = NS })
    Load("DeepWindows.lua", deepNS)
    local bank, panel = Frame("BankFrame"), Frame("BankPanel")
    bank.BankPanel = panel
    function bank:IsShown() return self.shown end
    local function Slot(parent)
        local button = Frame(nil)
        button.icon, button.IconBorder, button.Background, button.NormalTexture = {}, {}, {}, {}
        button.parent, button.DisabledOverlay = parent, {}
        function button:GetParent() return self.parent end
        function button:GetNormalTexture() return self.NormalTexture end
        return button
    end
    local item, bag, tab = Slot(panel), Slot(bank), Slot(bank)
    tab.Icon, tab.SelectedTexture = {}, { IsShown = function() return tab.selected end }
    local divider = { GetAtlas = function() return "bank-divider" end }
    local otherArt = { GetAtlas = function() return "bank-other-art" end }
    function bank:GetRegions() return divider, otherArt end
    local moneyBorder = Frame(nil)
    local goldTrim = { GetObjectType = function() return "Texture" end }
    function moneyBorder:GetRegions() return goldTrim end
    panel.MoneyFrame = { Border = moneyBorder }
    local function Pool(owner, key, object)
        owner[key] = { EnumerateActive = function() return next, { [object] = true } end }
    end
    function panel:GenerateItemSlotsForSelectedTab() Pool(panel, "itemButtonPool", item) end
    function bank:RefreshBagButtons() Pool(bank, "itemButtonBagPool", bag) end
    function bank:RefreshPageTabs() Pool(bank, "bankPageTabPool", tab) end

    local oldBank, fade, restore = BankFrame, NS.Cosmetics.Fade, NS.Cosmetics.RestoreOwner
    local queue, iconApply = NS.Registry.QueueJob, NS.IconSkin.Apply
    local faded, jobs, painted = {}, {}, {}
    NS.Cosmetics.Fade = function(region, owner) faded[region] = owner return true end
    NS.Cosmetics.RestoreOwner = function(owner)
        for region, painter in pairs(faded) do if painter == owner then faded[region] = nil end end
    end
    NS.IconSkin.Apply = function(button, _, spec)
        painted[button] = spec.icon == button.icon and spec.nativeBorder == button.IconBorder
        return {}
    end
    NS.Registry.QueueJob = function(job) jobs[job] = true end
    local function Flush()
        for job in pairs(jobs) do jobs[job] = nil job() end
    end

    BankFrame, bank.shown = bank, false
    deepNS.DeepWindows.Apply("bank")
    bank.shown, tab.selected = true, true
    bank:RefreshBagButtons()
    bank:RefreshPageTabs()
    panel:GenerateItemSlotsForSelectedTab()
    Expect(next(faded) == nil, "bank paint ran inside a native rebuild")
    Flush()
    Expect(item.surfaceSpec and item.surfaceSpec.role == "button" and painted[item]
        and faded[item.NormalTexture] and faded[item.Background], "bank item slots kept their native plates")
    Expect(faded[goldTrim] and moneyBorder.surfaceSpec and moneyBorder.surfaceSpec.role == "status"
        and not faded[otherArt], "bank skin did not replace only the gold trim")
    if isForever then
        Expect(bag.surfaceSpec and painted[bag] and faded[bag.NormalTexture] and faded[bag.Background]
            and not faded[bag.DisabledOverlay], "Forever bag slot kept its border or lost its lock indicator")
        Expect(tab.surfaceActive == true and faded[tab.SelectedTexture] and faded[tab.Background]
            and faded[divider] and not faded[tab.Icon], "Forever bank chrome kept gold art or lost its icon")
        tab.selected = false
        bank:RefreshPageTabs()
        Flush()
        Expect(tab.surfaceActive == false, "Forever bank page change left a stale selection")
    else
        Expect(not bag.surfaceSpec and not tab.surfaceSpec and not faded[divider], "Retail used the Camelot bank paint")
    end

    item = Slot(panel)
    panel:GenerateItemSlotsForSelectedTab()
    Flush()
    Expect(painted[item], "bank page change left unskinned slots")

    local releasedItem = item
    item = Slot(panel)
    panel:GenerateItemSlotsForSelectedTab()
    bank.shown = false
    Flush()
    Expect(not painted[item], "a queued bank pass painted a closed bank")
    bank.shown = true
    panel:GenerateItemSlotsForSelectedTab()
    deepNS.DeepWindows.Disable("bank")
    Flush()
    Expect(not next(faded) and not painted[item] and releasedItem.surfaceVisible == false,
        "disabling the bank skin failed to restore art or cancel pending paint")

    BankFrame, NS.Cosmetics.Fade, NS.Cosmetics.RestoreOwner = oldBank, fade, restore
    NS.Registry.QueueJob, NS.IconSkin.Apply = queue, iconApply
end

Section("Forever bank chrome", function() CheckBankChrome(true) end)
Section("Retail bank chrome", function() CheckBankChrome(false) end)

-- WoW Forever 1.60.2: one paged grid of pooled entries and headers replaces
-- the slot pools, and the divider moved onto BankPanel (Camelot/BankFrame.xml).
Section("Forever paged bank grid", function()
    local client = setmetatable({ isForever = true }, { __index = NS.Client })
    local deepNS = setmetatable({ Client = client }, { __index = NS })
    Load("DeepWindows.lua", deepNS)
    local bank, panel, grid, view = Frame("BankFrame"), Frame("BankPanel"), Frame(nil), Frame(nil)
    bank.BankPanel, panel.PaginatedContainerGrid, grid.View1 = panel, grid, view
    function bank:IsShown() return self.shown end
    local strip, edge, foreignArt = {}, {}, {}
    panel.BankDivider = {}
    panel.TopBackgroundStripHost = { TopBackgroundStrip = strip, TopBackgroundStripBottomEdge = edge, Other = foreignArt }
    local function Slot(parent)
        local button = Frame(nil)
        button.icon, button.IconBorder, button.Background, button.NormalTexture = {}, {}, {}, {}
        button.parent, button.DisabledOverlay = parent, {}
        function button:GetParent() return self.parent end
        function button:GetNormalTexture() return self.NormalTexture end
        return button
    end
    local entries, headers, registrations, onUpdate, updateOwner = {}, {}, 0, nil, nil
    local function Active(list)
        local set = {}
        for index = 1, #list do set[list[index]] = true end
        return next, set
    end
    function grid:EnumerateValidEntries() return Active(entries) end
    function grid:EnumerateValidHeaders() return Active(headers) end
    function grid:RegisterCallback(event, callback, owner)
        assert(event == "OnUpdate" and type(owner) == "table", "the bank grid got a wrong registration")
        registrations, onUpdate, updateOwner = registrations + 1, callback, owner
    end
    local oldBank, oldPaged = BankFrame, PagedContentFrameBaseMixin
    PagedContentFrameBaseMixin = { Event = { OnUpdate = "OnUpdate" } }
    local fade, restore, attach = NS.Cosmetics.Fade, NS.Cosmetics.RestoreOwner, NS.Surface.Attach
    local queue, iconApply = NS.Registry.QueueJob, NS.IconSkin.Apply
    local faded, jobs, attached = {}, {}, {}
    NS.Cosmetics.Fade = function(region, owner) faded[region] = owner return true end
    NS.Cosmetics.RestoreOwner = function(owner)
        for region, painter in pairs(faded) do if painter == owner then faded[region] = nil end end
    end
    NS.Surface.Attach = function(target, spec)
        attached[target] = (attached[target] or 0) + 1
        return attach(target, spec)
    end
    NS.IconSkin.Apply = function() return {} end
    NS.Registry.QueueJob = function(job) jobs[job] = true end
    -- One native rebuild: both pools hold their new page before OnUpdate.
    local function Rebuild(newEntries, newHeaders)
        entries, headers = newEntries, newHeaders
        onUpdate(updateOwner)
        for job in pairs(jobs) do jobs[job] = nil job() end
    end

    BankFrame, bank.shown = bank, false
    deepNS.DeepWindows.Apply("bank")
    deepNS.DeepWindows.Apply("bank")
    Expect(registrations == 1, "the paged bank grid got no single rebuild callback")
    if registrations == 1 then
        local first, second, below, inline, foreign = Slot(view), Slot(view), Slot(grid), Slot(view), Slot(bank)
        bank.shown = true
        Rebuild({ first, foreign }, { below })
        Expect(attached[first] == 1 and attached[below] == 1 and faded[first.NormalTexture] and faded[below.Background],
            "paged bank slots kept their native plates")
        Expect(not attached[foreign], "the bank grid skinned a button outside its views")
        Expect(not faded[below.DisabledOverlay], "a paged bank bag slot lost its lock indicator")
        Expect(faded[panel.BankDivider] and faded[strip] and faded[edge] and not faded[foreignArt],
            "the paged bank kept its divider or strip")
        Rebuild({ first, second }, { below, inline })
        Expect(attached[first] == 1 and attached[second] == 1 and attached[below] == 1 and attached[inline] == 1,
            "a bank page change left unskinned or twice skinned slots")
        deepNS.DeepWindows.Disable("bank")
        Expect(not next(faded) and first.surfaceVisible == false and below.surfaceVisible == false,
            "disabling the paged bank skin failed to restore its art")
    end

    BankFrame, PagedContentFrameBaseMixin = oldBank, oldPaged
    NS.Cosmetics.Fade, NS.Cosmetics.RestoreOwner, NS.Surface.Attach = fade, restore, attach
    NS.Registry.QueueJob, NS.IconSkin.Apply = queue, iconApply
end)

Section("common menus", function()
    Load("DeepWindows.lua")
    Load("DeepWindowsProfessions.lua")
    local bag = Frame("ContainerFrame1")
    local items = {}
    -- ContainerFrame_GenerateFrame shows the bag, whose OnShow fires the
    -- OpenBag callback, then UpdateItems sets each reused button's quality
    -- border for its current contents; the post-hook runs last.
    _G.ContainerFrame_GenerateFrame = function(frame)
        NS.CommonMenus:OnBagOpened(frame)
        for _, item in ipairs(items) do _G.SetItemButtonQuality(item, item.contents) end
    end
    Load("CommonMenus.lua")
    local itemSkins = {}
    local raiseFor
    local attach, fade = NS.Surface.Attach, NS.Cosmetics.Fade
    local applyButton = NS.ControlSkin.ApplyButton or function() return {} end
    local buttonSkinCalls, faded = 0, {}
    NS.ControlSkin.ApplyButton = function(button, ...)
        if button.GetBagID then
            buttonSkinCalls = buttonSkinCalls + 1
            return {}
        end
        return applyButton(button, ...)
    end
    NS.Surface.Attach = function(button, spec)
        if button.GetBagID then
            if button == raiseFor then error("contract: item skin raised") end
            itemSkins[button] = (itemSkins[button] or 0) + 1
        end
        return attach(button, spec)
    end
    NS.Cosmetics.Fade = function(region, owner)
        faded[region] = owner
        return fade(region, owner)
    end
    NS.ControlSkin.ApplySearchBox = function() return {} end
    -- IconSkin reads the native quality border while it skins.
    local iconStates, iconPaints = {}, {}
    local getState, getOwner = NS.IconSkin.GetState, NS.IconSkin.GetOwner
    NS.IconSkin.Apply = function(button, owner, spec)
        button.skinnedQuality = spec.nativeBorder.quality
        iconPaints[button] = (iconPaints[button] or 0) + 1
        iconStates[button] = { owner = owner, icon = spec.icon, nativeBorder = spec.nativeBorder }
        return iconStates[button]
    end
    NS.IconSkin.GetState = function(button) return iconStates[button] end
    NS.IconSkin.GetOwner = function(button)
        local iconState = iconStates[button]
        return iconState and iconState.owner or nil
    end
    -- The paint-only repaint (Rendering/IconSkin.lua) reads the same border.
    local repaint = NS.IconSkin.Repaint
    NS.IconSkin.Repaint = function(button)
        button.repaintedQuality = button.IconBorder.quality
        return true
    end
    local function Item()
        local button = Frame(nil)
        button.icon, button.IconBorder, button.contents = {}, { quality = "empty" }, "common"
        function button:GetBagID() return 0 end
        function button:GetID() return 1 end
        function button:GetParent() return bag end
        items[#items + 1] = button
        return button
    end
    Item()
    Item()
    bag.itemButtonPool = {
        EnumerateActive = function()
            local index = 0
            return function()
                index = index + 1
                return items[index]
            end
        end,
    }
    local calls, restore = CountingApplyFrame()
    -- ContainerFrameMixin:UpdateItems sets each button's border through it.
    _G.SetItemButtonQuality = function(button, quality) button.IconBorder.quality = quality end
    NS.CommonMenus.Apply("menus")
    -- Both the catalog's first reveal and the bag callback can run first.
    -- Count actual descendant visits, including the catalog's private entry point.
    local previousRoot = ContainerFrameCombinedBags
    local entry = NS.BlizzardCatalog.FindByFrame("ContainerFrameCombinedBags")
    local function OpenThroughBoth(catalogFirst)
        local child = Frame("BagStaticControl", {Frame(nil)})
        local root = Frame("ContainerFrameCombinedBags", {child})
        ContainerFrameCombinedBags = root
        local function CatalogPass() GenericWindows.ApplyEntry(entry, "menus") end
        local function BagPass() NS.CommonMenus:OnBagOpened(root) end
        local first, second = CatalogPass, BagPass
        if not catalogFirst then first, second = BagPass, CatalogPass end
        first()
        local visited = child.childReads
        second()
        Expect(visited > 0 and child.childReads == visited,
            "catalog and bag callbacks repeated the same static subtree on first reveal")
        local _, status = GenericWindows.GetStatus("inventory")
        Expect(status and status.metrics and status.metrics.nodes > 0, "shared bag pass lost catalog metrics")
        for owner, callback in pairs(listeners) do callback(owner, "theme", "look") end
        BagPass()
        Expect(child.childReads == visited * 2, "a theme change did not repaint the shared bag shell")
        CatalogPass()
        Expect(child.childReads == visited * 2, "theme change repeated the shared bag shell")
        GenericWindows.ApplyEntry(entry, "separate-bag-owner")
        Expect(child.childReads == visited * 3, "a second owner reused another owner's bag shell")
        GenericWindows.Disable("separate-bag-owner")
        CatalogPass()
        Expect(child.childReads == visited * 4, "a disabled owner left the bag marked as current")
        suiteOwned.bagWindows = true
        CatalogPass()
        Expect(root.surfaceVisible == false, "the static bag pass did not release the Suite-owned shell")
        root.surfaceSpec = nil
        suiteOwned.bagWindows = false
        CatalogPass()
        Expect(root.surfaceSpec ~= nil, "the static bag pass did not restore the released shell")
        local beforeCombat = child.childReads
        locked = true
        CatalogPass()
        BagPass()
        locked = false
        local afterCombat = child.childReads
        CatalogPass()
        Expect(child.childReads > afterCombat and afterCombat >= beforeCombat,
            "a partial combat traversal was recorded as a complete static bag skin")
    end
    OpenThroughBoth(true)
    OpenThroughBoth(false)
    ContainerFrameCombinedBags = previousRoot
    _G.ContainerFrame_GenerateFrame(bag, 16, 0)
    Expect(calls[bag] == 1 and itemSkins[items[1]] == 1,
        "one bag opening skinned the bag window or its items twice")
    local slotSpec = items[1].surfaceSpec
    Expect(buttonSkinCalls == 0 and slotSpec and slotSpec.interactive == false and slotSpec.motion == false,
        "the bag skin must leave native slot button states and click scripts alone")
    Expect(items[1].skinnedQuality == "common",
        "a bag button took its quality border before UpdateItems had set it")
    local added = Item()
    items[1].contents = "epic"
    local paints = iconPaints[items[1]]
    _G.ContainerFrame_GenerateFrame(bag, 16, 0)
    Expect(iconPaints[items[1]] == paints + 1, "reopening a bag repainted a reused border twice")
    Expect(calls[bag] == 1 and itemSkins[added] == 1 and itemSkins[items[1]] == 1,
        "reopening a bag re-skinned more than its new item buttons")
    Expect(items[1].skinnedQuality == "epic",
        "a reused bag button kept the quality border of its old contents")
    local previousMail, previousForever, queueJob = MailFrame, NS.Client.isForever, NS.Registry.QueueJob
    local jobs = {}
    MailFrame, NS.Client.isForever = { IsShown = function() return true end }, true
    NS.Registry.QueueJob = function(job) jobs[job] = true end
    items[1].contents = "uncommon"
    _G.ContainerFrame_GenerateFrame(bag, 16, 0)
    Expect(items[1].IconBorder.quality == "uncommon" and items[1].skinnedQuality == "epic",
        "Forever bag skin wrote to a bag during the mailbox opening stack")
    for job in pairs(jobs) do job() end
    Expect(next(jobs) and items[1].skinnedQuality == "uncommon", "the queued mailbox bag pass lost the current item")
    MailFrame, NS.Client.isForever, NS.Registry.QueueJob = previousMail, previousForever, queueJob

    -- Initialize gives a button moved into the combined bag an ItemSlotBackground.
    items[2].ItemSlotBackground = {}
    _G.ContainerFrame_GenerateFrame(bag, 16, 0)
    Expect(itemSkins[items[2]] == 2 and itemSkins[items[1]] == 1 and faded[items[2].ItemSlotBackground] == "menus",
        "a reused bag button's new ItemSlotBackground was not faded")

    -- BAG_UPDATE, or item data that loads after opening, updates an open bag
    -- through UpdateItems alone.
    local skins = itemSkins[items[1]]
    _G.SetItemButtonQuality(items[1], "rare")
    Expect(items[1].skinnedQuality == "rare" and itemSkins[items[1]] == skins,
        "an open bag's item border kept the quality it had before a bag update")
    local foreign = Frame(nil)
    foreign.icon, foreign.IconBorder = {}, { quality = "empty" }
    _G.SetItemButtonQuality(foreign, "epic")
    Expect(foreign.skinnedQuality == nil, "the border hook painted an item button no skin owns")
    -- BankPanelItemButtonMixin:Refresh and other item windows set borders
    -- through the same function; every border IconSkin owns follows it.
    local bankButton = Frame(nil)
    bankButton.icon, bankButton.IconBorder = {}, { quality = "common" }
    Kit.SkinItemIcon(bankButton, "bank", bankButton.icon, bankButton.IconBorder, true)
    _G.SetItemButtonQuality(bankButton, "epic")
    Expect(bankButton.skinnedQuality == "epic", "a bank item border kept the quality of its old contents")
    -- Looting in combat with the bags open: the owned border lines take the
    -- new quality as paint only, without a skin pass.
    local combatSkins = itemSkins[items[1]]
    locked = true
    _G.SetItemButtonQuality(items[1], "legendary")
    _G.SetItemButtonQuality(foreign, "legendary")
    locked = false
    Expect(items[1].skinnedQuality == "rare" and itemSkins[items[1]] == combatSkins,
        "a bag item was skinned again in combat")
    Expect(items[1].repaintedQuality == "legendary", "a bag item border kept its old quality in combat")
    Expect(foreign.repaintedQuality == nil, "the combat repaint reached an item button no skin owns")

    raiseFor = Item()
    local before = #reported
    local ok = pcall(_G.ContainerFrame_GenerateFrame, bag, 16, 0)
    Expect(ok and #reported > before,
        "a raising bag pass escaped into Blizzard's bag update")
    local iconApply = NS.IconSkin.Apply
    NS.IconSkin.Apply = function() error("contract: bag border raised") end
    before = #reported
    ok = pcall(_G.SetItemButtonQuality, items[1], "epic")
    NS.IconSkin.Apply = iconApply
    Expect(ok and items[1].IconBorder.quality == "epic" and #reported == before + 1,
        "a raising bag border repaint escaped into Blizzard's item update")
    -- The Bags module's stroke painter owns these native item buttons. Test
    -- both discovery paths: generic child traversal and the bag pool pass.
    -- Initialize records containerFrame on both supported clients, including
    -- reagent buttons whose parent the Suite later changes to the Backpack.
    local previousBag, previousItems = bag, items
    local previousCombined, previousReagent = ContainerFrameCombinedBags, ContainerFrame6
    local previousOwned, previousClient = suiteOwned.bagWindows, NS.Client.isForever
    for _, forever in ipairs({false,true}) do
        NS.Client.isForever = forever
        for _, reagent in ipairs({false,true}) do
            bag, items = Frame(reagent and "ContainerFrame6" or "ContainerFrameCombinedBags"), {}
            bag.itemButtonPool = previousBag.itemButtonPool
            if reagent then ContainerFrame6=bag else ContainerFrameCombinedBags=bag end
            suiteOwned.bagWindows = true
            local ownedItem = Item()
            ownedItem.containerFrame = bag
            ownedItem.NormalTexture = {}
            ownedItem.name = "ContainerFrameCombinedBagsItem1"
            function ownedItem:GetObjectType() return "Button" end
            function ownedItem:SetItemButtonQuality() end
            bag.children = items
            GenericWindows.ApplyFrame(bag,"owned-slots",MODE)
            Expect(not ownedItem.surfaceSpec and not iconStates[ownedItem],
                "generic traversal drew an extra surface or icon border over a Suite bag slot")
            _G.ContainerFrame_GenerateFrame(bag,16,0)
            Expect(not itemSkins[ownedItem] and not iconStates[ownedItem],
                "bag pool skin drew an extra border over a Suite-owned slot")
            _G.SetItemButtonQuality(ownedItem,"rare")
            Expect(not iconStates[ownedItem],"quality update reintroduced the generic border on a Suite bag slot")
            suiteOwned.bagWindows = false
            _G.ContainerFrame_GenerateFrame(bag,16,0)
            Expect(itemSkins[ownedItem] and iconStates[ownedItem],
                "turning Bags off did not return native slots to the general skin")
            GenericWindows.Disable("owned-slots")
        end
    end
    bag,items = previousBag,previousItems
    ContainerFrameCombinedBags,ContainerFrame6 = previousCombined,previousReagent
    suiteOwned.bagWindows,NS.Client.isForever = previousOwned,previousClient
    NS.CommonMenus.Disable("menus")
    Expect(items[1].surfaceVisible == false, "disabling the bag skin left a slot surface visible")
    NS.Surface.Attach, NS.ControlSkin.ApplyButton, NS.Cosmetics.Fade = attach, applyButton, fade
    restore()
    NS.IconSkin.GetState, NS.IconSkin.GetOwner, NS.IconSkin.Repaint = getState, getOwner, repaint
    _G.ContainerFrame_GenerateFrame, _G.SetItemButtonQuality = nil, nil
end)

Section("legacy windows", function()
    Load("LegacyWindows.lua")
    Load("LegacyWindowsAchievements.lua")
    _G.CalendarFrame = Frame("CalendarFrame")
    local day = Frame("CalendarDayButton1")
    function day:GetNormalTexture() error("contract: calendar day raised") end
    _G.CalendarDayButton1 = day
    _G.MerchantFrame = Frame("MerchantFrame")
    local merchantItem = Frame("MerchantItem1")
    _G.MerchantItem1 = merchantItem
    -- The backplate lookup must leave unrelated regional art and label alone.
    -- WindowActionSkin owns native arrow slots separately.
    local function Region(objectType, file)
        local region = {}
        function region:GetObjectType() return objectType end
        function region:GetParent() return self.parent end
        if file then function region:GetTextureFilePath() return file end end
        return region
    end
    local prevPlate = Region("Texture", "Interface/Buttons/UI-PageButton-Background.blp")
    local nextPlate = Region("Texture")
    function nextPlate:GetTextureFileID() return 130822 end
    local fallbackPlate = Region("Texture")
    function fallbackPlate:GetTexture() return 130822 end
    local arrow = Region("Texture", "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
    local fileID = Region("Texture", 136040)
    function fileID:GetTextureFileID() return 136040 end
    local label = Region("FontString")
    for name, regions in pairs({ MerchantPrevPageButton = { label, prevPlate, arrow },
        MerchantNextPageButton = { nextPlate, fallbackPlate, fileID } }) do
        local button = Frame(name)
        function button:GetParent() return _G.MerchantFrame end
        function button:GetRegions() return unpack(regions) end
        for _, region in ipairs(regions) do region.parent = button end
        _G[name] = button
    end
    local faded, fadeDecoration = {}, NS.Cosmetics.FadeDecoration
    local directions, applyExplicit = {}, NS.WindowActionSkin.ApplyExplicit
    NS.Cosmetics.FadeDecoration = function(region) faded[region] = true; return true end
    NS.WindowActionSkin.ApplyExplicit = function(button, owner, kind, motion, options)
        assert(kind == "page" and owner == "legacy:legacy-windows:merchant-rows")
        directions[button] = options.direction
        return {}
    end
    local before = #reported
    local ok, applied, state = pcall(NS.LegacyWindows.Apply, "legacy")
    Expect(ok and applied and state == "partial" and merchantItem.surfaceSpec ~= nil
        and #reported == before + 1,
        "a raising legacy window group stopped the other groups")
    Expect(faded[prevPlate] and faded[nextPlate] and faded[fallbackPlate], "a merchant page button kept its stone backplate")
    Expect(not faded[arrow] and not faded[fileID] and not faded[label],
        "the backplate lookup also concealed an unrelated region or label")
    Expect(directions[MerchantPrevPageButton] == "left" and directions[MerchantNextPageButton] == "right",
        "merchant backplates and native arrow slots did not share the correct pager directions")
    NS.Cosmetics.FadeDecoration, NS.WindowActionSkin.ApplyExplicit = fadeDecoration, applyExplicit
    NS.LegacyWindows.Disable("legacy")
    _G.CalendarFrame, _G.CalendarDayButton1, _G.MerchantFrame, _G.MerchantItem1 = nil, nil, nil, nil
    _G.MerchantPrevPageButton, _G.MerchantNextPageButton = nil, nil
end)

Section("Retail achievement summary and recycled category rows", function()
    local getSurface = NS.Registry.GetSurface
    NS.Registry.GetSurface = function(target) return target.surfaceSpec and { spec = target.surfaceSpec } end
    local box = RowBox()
    local row = { Button = Frame("Category"), selected = true }
    row.Button.Background, row.Button.Highlight = {}, {}
    function row:GetElementData() return { selected = self.selected } end
    function row:UpdateSelectionState(selected) self.selected = selected end
    function row.Button:GetHighlightTexture() return self.Highlight end
    box.rows[1] = row
    local catNineSlice = { TopEdge = {}, BottomEdge = {} }
    AchievementFrame = {
        Background = {},
        Header = { PointBorder = {}, Shield = {} },
        Categories = Frame("AchievementFrameCategories"),
    }
    AchievementFrame.Categories.ScrollBox = box
    AchievementFrame.Categories.NineSlice = catNineSlice
    ACHIEVEMENT_GOLD_BORDER_COLOR = {}
    local borderNineSlice = { TopEdge = {}, LeftEdge = {} }
    local border = { backdropBorderColor = ACHIEVEMENT_GOLD_BORDER_COLOR, TopEdge = {}, NineSlice = borderNineSlice }
    local other = { TopEdge = {} }
    AchievementFrameSummary = Frame("AchievementFrameSummary", { border, other })
    AchievementFrameMetalBorderLeft = {}
    local barName = "AchievementFrameSummaryCategoriesCategory12"
    local bar = Frame(barName)
    local barButton = Frame(barName .. "Button")
    _G[barName], _G[barName .. "Middle"], _G[barName .. "Bar"] = bar, {}, {}
    _G[barName .. "Button"], _G[barName .. "ButtonHighlight"] = barButton, {}
    local card = Frame("AchievementFrameSummaryAchievement1")
    card.Description, card.Background, card.Icon, card.Shield = Text(0, 0, 0), {}, {}, {}
    card.NineSlice, card.Highlight = { TopEdge = {} }, {}
    AchievementFrameSummaryAchievements = {}
    function AchievementFrameSummary_UpdateAchievements(incomplete)
        AchievementFrameSummaryAchievements.buttons = { card }
        if incomplete then
            card.saturatedStyle = nil
            card.Description:SetTextColor(1, 1, 1, 1)
        else
            card.saturatedStyle = "normal"
            card.Description:SetTextColor(0, 0, 0, 1)
        end
    end
    local faded, fade = {}, NS.Cosmetics.Fade
    local hide, fadeDeco = NS.Cosmetics.HideDecoration, NS.Cosmetics.FadeDecoration
    local applyButton, applyTab = NS.ControlSkin.ApplyButton, NS.ControlSkin.ApplyPanelTab
    card.TitleBar = {}
    NS.ControlSkin.ApplyButton = function(button, _, spec) button.surfaceSpec = spec; return {} end
    NS.ControlSkin.ApplyPanelTab = function(tab, _, spec) tab.surfaceSpec = spec; return {} end
    NS.Cosmetics.HideDecoration = function(region) if region then faded[region] = true end; return true end
    NS.Cosmetics.FadeDecoration = function(region) if region then faded[region] = true end; return true end
    local tinted, track = {}, NS.Checkmarks.TrackTexture
    NS.Checkmarks.TrackTexture = function(region, _, role) if region then tinted[region] = role end end
    NS.Cosmetics.Fade = function(region) faded[region] = true; return true end
    NS.LegacyWindows.Apply("achievement-test")
    Check(faded[AchievementFrame.Background], "Retail rock background survived")
    Check(faded[border.TopEdge] and faded[borderNineSlice] and faded[borderNineSlice.TopEdge]
        and faded[catNineSlice] and faded[catNineSlice.TopEdge] and not faded[other.TopEdge],
        "gold NineSlice border survived or targeted unrelated child")
    Check(AchievementFrame.Categories.surfaceSpec and AchievementFrame.Categories.surfaceSpec.role == "panel"
        and AchievementFrame.Categories.surfaceSpec.fillVisible == false
        and AchievementFrame.Categories.surfaceSpec.forceEdge == true
        and AchievementFrameSummary.surfaceSpec and AchievementFrameSummary.surfaceSpec.role == "panel"
        and AchievementFrameSummary.surfaceSpec.fillVisible == false
        and AchievementFrameSummary.surfaceSpec.forceEdge == true,
        "categories or summary pane missed its border-only glassy panel spec")
    Check(tinted[AchievementFrame.Header.PointBorder] == "rim" and not tinted[AchievementFrame.Header.Shield], "incorrect points badge tinted")
    Check(tinted[_G[barName .. "Bar"]] == "accentBright", "progress bar fill missed the accent")
    Check(bar.surfaceSpec and bar.surfaceSpec.role == "input" and bar.surfaceSpec.listItem == false
        and faded[_G[barName .. "Middle"]] and faded[_G[barName .. "ButtonHighlight"]]
        and barButton.surfaceSpec and not faded[_G[barName .. "Bar"]],
        "progress bar lost its dark track, kept yellow highlight or lost its fill")
    Check(faded[row.Button.Background] and row.Button.surfaceSpec and row.Button.surfaceSpec.role == "navigation"
        and row.Button.surfaceActive == true, "existing category missed its navigation skin or selection")
    row:UpdateSelectionState(false)
    Check(row.Button.surfaceActive == false, "category selection did not clear on UpdateSelectionState(false)")
    local recycled = { Button = Frame("NewCategory") }
    recycled.Button.Background = {}
    box:Initialize(recycled)
    Check(recycled.Button.surfaceSpec and faded[recycled.Button.Background], "late category missed its skin")
    AchievementFrameSummary_UpdateAchievements()
    Check(card.surfaceSpec and card.surfaceSpec.listItem ~= true and faded[card.Background] and faded[card.TitleBar]
        and faded[card.NineSlice] and faded[card.Highlight] and not faded[card.Icon] and not faded[card.Shield],
        "late summary card lost its content or kept Blizzard borders/highlight")
    Check(card.Description:GetTextColor() == 1, "completed description stayed black on the dark surface")
    local originalDefer, replay = NS.CombatGate.RunOrDefer, nil
    NS.CombatGate.RunOrDefer = function(_, callback) replay = callback end
    locked = true
    local combatRow = { Button = Frame("CombatCategory") }
    box.rows[1] = combatRow
    box:Initialize(combatRow)
    AchievementFrameSummary_UpdateAchievements()
    Check(replay and not combatRow.Button.surfaceSpec and card.Description:GetTextColor() == 0, "combat update wrote to a row")
    locked = false
    replay()
    NS.CombatGate.RunOrDefer = originalDefer
    Check(combatRow.Button.surfaceSpec and card.Description:GetTextColor() == 1, "combat replay missed the visible row or card")
    NS.LegacyWindows.Disable("achievement-test")
    Check(not next(box.callbacks) and card.surfaceVisible == false and card.Description:GetTextColor() == 0, "disable did not restore summary")
    AchievementFrameSummary_UpdateAchievements()
    Check(card.Description:GetTextColor() == 0, "disabled summary hook repainted the card")
    NS.LegacyWindows.Apply("achievement-test")
    Check(card.Description:GetTextColor() == 1 and next(box.callbacks), "warm enable missed existing cards or categories")
    local empty, heading = { shown = true, text = "No recent guild achievements" }, { text = "Recent achievements" }
    function empty:IsShown() return self.shown end
    function empty:GetText() return self.text end
    heading.GetText = empty.GetText
    function heading:SetText(value) self.text = value end
    AchievementFrameSummaryAchievementsEmptyText, AchievementFrameSummaryAchievementsHeaderTitle = empty, heading
    card.shown = true
    function card:IsShown() return self.shown end
    local desc = card.Description
    desc.y, desc.height = -27, 13
    function desc:GetNumPoints() return 1 end
    function desc:GetPoint() return "TOP", card, "TOP", 0, self.y end
    function desc:SetPoint(_, _, _, _, y) self.y = y end
    function desc:GetHeight() return self.height end
    function desc:SetHeight(value) self.height = value end
    AchievementFrameSummary_UpdateAchievements(true)
    Check(faded[empty] and heading.text == empty.text, "empty message overlapped the first suggested achievement")
    Check(desc.y <= -20 and desc.height >= 24 and -desc.y + desc.height <= 50, "long summary description clipped")
    card.shown = false
    AchievementFrameSummary_UpdateAchievements(true)
    Check(heading.text == "Recent achievements", "a genuinely empty summary lost its native heading")
    card.shown = true
    empty.shown = false
    AchievementFrameSummary_UpdateAchievements()
    Check(heading.text == "Recent achievements", "personal summary kept the empty guild heading")
    empty.shown = true
    AchievementFrameSummary_UpdateAchievements(true)
    NS.LegacyWindows.Disable("achievement-test")
    Check(desc.height == 13 and desc.y == -27 and heading.text == "Recent achievements", "disable failed to restore localized summary geometry or heading")
    AchievementFrameSummaryAchievementsEmptyText, AchievementFrameSummaryAchievementsHeaderTitle = nil, nil
    Check(card.Description:GetTextColor() == 1, "disable restored a completed card's black text on an incomplete card")
    NS.Cosmetics.Fade, NS.Cosmetics.HideDecoration, NS.Cosmetics.FadeDecoration = fade, hide, fadeDeco
    NS.ControlSkin.ApplyButton, NS.ControlSkin.ApplyPanelTab = applyButton, applyTab
    NS.Checkmarks.TrackTexture = track
    NS.Registry.GetSurface = getSurface
    AchievementFrameSummary, ACHIEVEMENT_GOLD_BORDER_COLOR = nil, nil
    AchievementFrame, AchievementFrameMetalBorderLeft, AchievementFrameSummaryAchievements, AchievementFrameSummary_UpdateAchievements = nil, nil, nil, nil
    _G[barName], _G[barName .. "Middle"], _G[barName .. "Bar"], _G[barName .. "Button"], _G[barName .. "ButtonHighlight"] = nil, nil, nil, nil, nil
end)

Section("Retail achievement list cards, objectives, filter, search and comparison", function()
    local getSurface = NS.Registry.GetSurface
    NS.Registry.GetSurface = function(target) return target.surfaceSpec and { spec = target.surfaceSpec } end
    local fade, fadeDeco, hideDeco = NS.Cosmetics.Fade, NS.Cosmetics.FadeDecoration, NS.Cosmetics.HideDecoration
    local applyBtn, applySearch, applyTab = NS.ControlSkin.ApplyButton, NS.ControlSkin.ApplySearchBox, NS.ControlSkin.ApplyPanelTab
    local iconApply, iconDisable = NS.IconSkin.Apply, NS.IconSkin.DisableOwner
    local trackTex, trackBtn, untrackOwner = NS.Checkmarks.TrackTexture, NS.Checkmarks.TrackButton, NS.Checkmarks.UntrackOwner
    local getColor = NS.Theme.GetColor
    local roles = {
        title = { 1, 1, 1, 1 }, text = { 0.92, 0.92, 0.92, 1 }, muted = { 0.68, 0.68, 0.68, 1 },
        success = { 0.22, 0.78, 0.38, 1 }, accentBright = { 0.16, 0.60, 0.90, 1 },
        blizzardArrow = { 0.90, 0.92, 0.95, 1 }, disabled = { 0.36, 0.36, 0.36, 1 },
    }
    NS.Theme.GetColor = function(role) local c = roles[role] or roles.text; return c[1], c[2], c[3], c[4] end
    local faded, concealed, icons, tinted, trackedBtns, iconsDisabled, untracked = {}, {}, {}, {}, {}, 0, 0
    NS.ControlSkin.ApplyButton = function(button, _, spec) button.surfaceSpec = spec; return {} end
    NS.ControlSkin.ApplySearchBox = function(box, _, spec) box.surfaceSpec = spec; return {} end
    NS.ControlSkin.ApplyPanelTab = function(tab, _, spec) tab.surfaceSpec = spec; return {} end
    NS.Cosmetics.Fade = function(region) if region then faded[region] = true end; return true end
    NS.Cosmetics.FadeDecoration = function(region) if region then concealed[region] = true end; return true end
    NS.Cosmetics.HideDecoration = function(region) if region then concealed[region] = true end; return true end
    NS.IconSkin.Apply = function(holder, _, spec) icons[holder] = spec.icon; return {} end
    NS.IconSkin.DisableOwner = function() iconsDisabled = iconsDisabled + 1 end
    NS.Checkmarks.TrackTexture = function(region, _, role) if region then tinted[region] = role end end
    NS.Checkmarks.TrackButton = function(button) if button then trackedBtns[button] = true end end
    NS.Checkmarks.UntrackOwner = function() untracked = untracked + 1 end

    local function ShadowText(r, g, b, sx, sy)
        local t = Text(r, g, b)
        t.sx, t.sy = sx or 0, sy or 0
        function t:GetShadowOffset() return self.sx, self.sy end
        function t:SetShadowOffset(x, y) self.sx, self.sy = x, y end
        return t
    end
    local function ArrowTexture()
        local tex = { shown = false }
        function tex:SetTexture(path) self.texture = path end
        function tex:SetSize(w, h) self.w, self.h = w, h end
        function tex:SetPoint(...) self.point = { ... } end
        function tex:SetRotation(rot) self.rotation = rot end
        function tex:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
        function tex:Show() self.shown = true end
        function tex:Hide() self.shown = false end
        return tex
    end

    local achBox, compBox, searchBoxList = RowBox(), RowBox(), RowBox()
    local filter = Frame("FilterDropdown")
    filter.Background = {}
    local filterArrowTex = ArrowTexture()
    function filter:CreateTexture() return filterArrowTex end
    function filter:IsEnabled() return true end
    local searchInput = Frame("SearchBox")
    searchInput.Left, searchInput.Middle, searchInput.Right = {}, {}, {}
    searchInput.Instructions = ShadowText(0.35, 0.35, 0.35)
    local preview = Frame("SearchPreviewContainer")
    preview.Background, preview.TopBorder = {}, {}
    preview.SearchPreview1 = Frame("Preview1")
    preview.SearchPreview1.SelectedTexture, preview.SearchPreview1.Icon, preview.SearchPreview1.IconFrame = {}, {}, {}
    preview.SearchPreview1.Name = ShadowText(0.9, 0.8, 0.5)
    preview.ShowAllSearchResults = Frame("ShowAll")
    preview.ShowAllSearchResults.SelectedTexture, preview.ShowAllSearchResults.Text = {}, ShadowText(0.9, 0.8, 0.5)
    searchInput.SearchPreviewContainer = preview
    local searchResults = Frame("SearchResults")
    searchResults.ScrollBox = searchBoxList

    local achRow = Frame("AchievementRow1")
    achRow.saturatedStyle = "normal"
    achRow.selected = false
    achRow.NineSlice = { TopEdge = {}, BottomEdge = {} }
    achRow.Highlight, achRow.Background, achRow.Glow = {}, {}, {}
    achRow.TitleBar, achRow.RewardBackground, achRow.TopTsunami1, achRow.BottomTsunami1 = {}, {}, {}, {}
    achRow.BottomLeftTsunami, achRow.GuildCornerL, achRow.PlusMinus = {}, {}, {}
    achRow.Icon = Frame("AchIcon")
    achRow.Icon.texture, achRow.Icon.frame, achRow.Icon.bling = {}, {}, {}
    achRow.Label = ShadowText(1, 1, 1, 1, -1)
    achRow.Description = ShadowText(0, 0, 0, 0, 0)
    achRow.HiddenDescription = ShadowText(0.18, 0.12, 0.06, 0, 0)
    achRow.Reward = ShadowText(1, 0.82, 0, 1, -1)
    achRow.Tracked = Frame("AchTracked")
    achRow.Tracked.norm, achRow.Tracked.push = {}, {}
    function achRow.Tracked:GetNormalTexture() return self.norm end
    function achRow.Tracked:GetPushedTexture() return self.push end
    function achRow:IsSelected() return self.selected end
    function achRow:Saturate()
        self.saturatedStyle = "normal"
        self.Description:SetTextColor(0, 0, 0, 1)
        self.Description:SetShadowOffset(0, 0)
    end
    function achRow:Desaturate()
        self.saturatedStyle = nil
        self.Description:SetTextColor(1, 1, 1, 1)
        self.Description:SetShadowOffset(1, -1)
    end
    function achRow:Expand() self.selected = true end
    function achRow:Collapse() self.selected = false end
    function achRow:SetSelected(v) self.selected = v end
    achBox.rows[1] = achRow

    local compRow = { Player = Frame("CompPlayer"), Friend = Frame("CompFriend") }
    compRow.Player.NineSlice, compRow.Player.Background, compRow.Player.Glow, compRow.Player.TitleBar = { TopEdge = {} }, {}, {}, {}
    compRow.Player.Icon = Frame("CompPlayerIcon")
    compRow.Player.Icon.texture, compRow.Player.Icon.frame, compRow.Player.Icon.bling = {}, {}, {}
    compRow.Player.Description = ShadowText(0, 0, 0, 0, 0)
    compRow.Player.saturatedStyle = "normal"
    function compRow.Player:Saturate() self.saturatedStyle = "normal"; self.Description:SetTextColor(0, 0, 0, 1) end
    function compRow.Player:Desaturate() self.saturatedStyle = nil; self.Description:SetTextColor(1, 1, 1, 1) end
    compRow.Friend.NineSlice, compRow.Friend.Background, compRow.Friend.Glow, compRow.Friend.TitleBar = { TopEdge = {} }, {}, {}, {}
    compBox.rows[1] = compRow

    local searchResultRow = Frame("SearchResult1")
    searchResultRow.Icon, searchResultRow.IconFrame = {}, {}
    searchResultRow.Name, searchResultRow.Path, searchResultRow.ResultType = ShadowText(1, 1, 0), ShadowText(0.5, 0.4, 0.3), ShadowText(0.5, 0.4, 0.3)
    searchBoxList.rows[1] = searchResultRow

    local critCompleted = { Check = { IsShown = function() return true end }, Name = ShadowText(0, 0, 0, 0, 0) }
    local critOpen = { Check = { IsShown = function() return false end }, Name = ShadowText(0.6, 0.6, 0.6, 1, -1) }
    local metaCompleted = Frame("Meta1")
    metaCompleted.Icon, metaCompleted.Border = {}, {}
    metaCompleted.Check = { IsShown = function() return true end }
    metaCompleted.Label = ShadowText(0, 0, 0, 0, 0)
    -- Pooled criteria bars are nameless; their border pieces have no key either.
    local function BarTexture() return { GetObjectType = function() return "Texture" end } end
    local objBar, objBarTex, objBarBorder, objBarBG = Frame(), BarTexture(), BarTexture(), BarTexture()
    function objBar:GetRegions() return objBarBG, objBarBorder, objBarTex end
    function objBar:GetStatusBarTexture() return objBarTex end
    local mini = Frame("Mini1")
    mini.Icon, mini.Border = {}, {}
    local objectives = {
        completed = true,
        criterias = { critCompleted, critOpen },
        metas = { metaCompleted },
        progressBars = { objBar },
        miniAchivements = { mini },
    }
    AchievementFrameAchievementsObjectives = objectives
    function AchievementObjectives_DisplayCriteria(frame)
        frame.criterias[1].Name:SetTextColor(0, 0, 0, 1)
        frame.criterias[1].Name:SetShadowOffset(0, 0)
        frame.metas[1].Label:SetTextColor(0, 0, 0, 1)
        frame.metas[1].Label:SetShadowOffset(0, 0)
    end
    function AchievementObjectives_DisplayProgressiveAchievement() end

    ACHIEVEMENT_GOLD_BORDER_COLOR = {}
    local achGold = { backdropBorderColor = ACHIEVEMENT_GOLD_BORDER_COLOR, NineSlice = { RightEdge = {} } }
    AchievementFrame = {
        HeaderDetails = { Filters = { FilterDropdown = filter, SearchBox = searchInput } },
        SearchResults = searchResults,
    }
    AchievementFrameAchievements = Frame("AchievementFrameAchievements", { achGold })
    AchievementFrameAchievements.ScrollBox = achBox
    AchievementFrameComparison = Frame("AchievementFrameComparison")
    AchievementFrameComparison.AchievementContainer = { ScrollBox = compBox }
    AchievementFrameMetalBorderLeft = {}

    NS.LegacyWindows.Apply("achievement-overhaul")
    Check(faded[achGold.NineSlice] and concealed[achGold.NineSlice.RightEdge], "achievements gold NineSlice survived")
    Check(achRow.surfaceSpec and achRow.surfaceSpec.role == "card" and achRow.surfaceSpec.listItem ~= true,
        "achievement card missed its elevated card surface")
    Check(faded[achRow.NineSlice] and concealed[achRow.NineSlice.TopEdge] and faded[achRow.Highlight]
        and faded[achRow.Background] and concealed[achRow.Glow] and concealed[achRow.TitleBar]
        and concealed[achRow.RewardBackground] and concealed[achRow.TopTsunami1] and concealed[achRow.BottomTsunami1],
        "achievement card kept Blizzard parchment, glow, tsunami, title bar, reward bar or yellow highlight")
    Check(icons[achRow.Icon] == achRow.Icon.texture and concealed[achRow.Icon.frame] and concealed[achRow.Icon.bling],
        "achievement icon missed IconSkin framing or SetVertexColor-safe frame/bling concealment")
    Check(tinted[achRow.PlusMinus] == "blizzardExpand" and achRow.Tracked.surfaceSpec and trackedBtns[achRow.Tracked],
        "achievement PlusMinus or Tracked checkbox missed its skin")
    local dr = achRow.Description:GetTextColor()
    local hr = achRow.HiddenDescription:GetTextColor()
    Check(dr > 0.9 and achRow.Description.sx == 1 and achRow.Description.sy == -1
        and hr > 0.9 and achRow.HiddenDescription.sx == 1 and achRow.HiddenDescription.sy == -1,
        "completed achievement description or hidden description stayed black/unshadowed")
    achRow:Desaturate()
    Check(achRow.Description:GetTextColor() == 1 and achRow.HiddenDescription:GetTextColor() > 0.6,
        "incomplete achievement lost readable description or hidden description")
    achRow:Saturate()
    Check(achRow.Description:GetTextColor() > 0.9 and achRow.Description.sx == 1,
        "Saturate hook failed to keep completed description readable")
    achRow:Expand()
    Check(achRow.surfaceActive == true, "expanded achievement card did not mark active")
    achRow:Collapse()
    Check(achRow.surfaceActive == false, "collapsed achievement card stayed active")

    AchievementObjectives_DisplayCriteria(objectives)
    local cr, cg = critCompleted.Name:GetTextColor()
    local mr, mg = metaCompleted.Label:GetTextColor()
    Check(cg > 0.7 and critCompleted.Name.sx == 1 and mg > 0.7 and metaCompleted.Label.sx == 1,
        "completed criteria or meta-criteria text stayed black")
    Check(critOpen.Name:GetTextColor() == 0.6, "incomplete criteria text was altered unexpectedly")
    Check(icons[metaCompleted] == metaCompleted.Icon and concealed[metaCompleted.Border] and icons[mini] == mini.Icon,
        "meta or progressive mini icon missed IconSkin")
    Check(objBar.surfaceSpec and objBar.surfaceSpec.role == "input" and objBar.surfaceSpec.listItem == false
        and faded[objBarBorder] and faded[objBarBG] and not faded[objBarTex]
        and tinted[objBarTex] == "accentBright", "objective progress bar missed track or border fade")

    Check(filter.surfaceSpec and concealed[filter.Background] and filterArrowTex.shown
        and filterArrowTex.texture and filterArrowTex.w == 12 and filterArrowTex.h == 12 and filterArrowTex.point[2] == filter
        and filterArrowTex.rotation < 0 and filterArrowTex.color and filterArrowTex.color[1] > 0.8,
        "FilterDropdown missed its skin, Background concealment or owned arrow")
    Check(searchInput.surfaceSpec and concealed[searchInput.Left] and concealed[searchInput.Middle] and concealed[searchInput.Right]
        and preview.surfaceSpec and searchResults.surfaceSpec and searchResultRow.surfaceSpec,
        "SearchBox, preview container or search results missed their skin")
    Check(compRow.Player.surfaceSpec and faded[compRow.Player.NineSlice] and compRow.Player.Description:GetTextColor() > 0.9
        and compRow.Friend.surfaceSpec and faded[compRow.Friend.NineSlice],
        "comparison player or friend card missed its skin or readability")

    roles.blizzardArrow = { 0.3, 0.6, 0.9, 1 }
    for _, cb in pairs(listeners) do cb(nil, "color") end
    Check(filterArrowTex.color[1] == 0.3, "theme color update did not repaint FilterDropdown arrow")

    NS.LegacyWindows.Disable("achievement-overhaul")
    Check(not next(achBox.callbacks) and not next(compBox.callbacks) and not next(searchBoxList.callbacks)
        and not filterArrowTex.shown and iconsDisabled > 0 and untracked > 0
        and achRow.Description.sx == 0 and achRow.Description:GetTextColor() == 0,
        "disable did not cleanly restore achievement list, shadows, icons, arrows and callbacks")

    NS.Cosmetics.Fade, NS.Cosmetics.FadeDecoration, NS.Cosmetics.HideDecoration = fade, fadeDeco, hideDeco
    NS.ControlSkin.ApplyButton, NS.ControlSkin.ApplySearchBox, NS.ControlSkin.ApplyPanelTab = applyBtn, applySearch, applyTab
    NS.IconSkin.Apply, NS.IconSkin.DisableOwner = iconApply, iconDisable
    NS.Checkmarks.TrackTexture, NS.Checkmarks.TrackButton, NS.Checkmarks.UntrackOwner = trackTex, trackBtn, untrackOwner
    NS.Theme.GetColor, NS.Registry.GetSurface = getColor, getSurface
    AchievementFrame, AchievementFrameAchievements, AchievementFrameComparison = nil, nil, nil
    AchievementFrameAchievementsObjectives, AchievementFrameMetalBorderLeft, ACHIEVEMENT_GOLD_BORDER_COLOR = nil, nil, nil
    AchievementObjectives_DisplayCriteria, AchievementObjectives_DisplayProgressiveAchievement = nil, nil
end)

Section("the generic row pass leaves Retail achievement cards to their renderer", function()
    local getSurface, getColor, forever = NS.Registry.GetSurface, NS.Theme.GetColor, NS.Client.isForever
    NS.Registry.GetSurface = function(target) return target.surfaceSpec and { spec = target.surfaceSpec } end
    NS.Theme.GetColor = function() return 0.9, 0.9, 0.9, 1 end
    local function CompletedRow()
        local row = Frame("AchievementRow")
        row.Description, row.selected = Text(0, 0, 0), false
        row.Description.shadow = 0
        function row.Description:GetShadowOffset() return self.shadow, -self.shadow end
        function row.Description:SetShadowOffset(x) self.shadow = x end
        function row:IsSelected() return self.selected end
        function row:SetSelected(selected) self.selected = selected end
        function row:Saturate()
            self.saturatedStyle = "normal"
            self.Description:SetTextColor(0, 0, 0)
            self.Description:SetShadowOffset(0, 0)
        end
        function row:Desaturate()
            self.saturatedStyle = nil
            self.Description:SetTextColor(1, 1, 1)
            self.Description:SetShadowOffset(1, -1)
        end
        function row:Expand() end
        function row:Collapse() end
        row:Saturate()
        return row
    end
    local function List()
        local list = Frame("List")
        for key, value in pairs(RowBox()) do list[key] = value end
        function list:GetView() return {} end
        return list
    end
    AchievementFrame = {}
    for _, first in ipairs({ "generic", "journal" }) do
        local box, other = List(), List()
        AchievementFrameAchievements = Frame("AchievementFrameAchievements", { box, other })
        AchievementFrameAchievements.ScrollBox = box
        NS.LegacyWindows.Apply("journal-cards")
        local journal = next(box.callbacks)
        Check(journal and GenericWindows.ApplyFrame(AchievementFrameAchievements, "journal-catalog"),
            "the achievement list missed one of its two passes")
        local function Initialize(row)
            for pass = 1, 2 do
                for owner, callback in pairs(box.callbacks) do
                    if (owner == journal) == ((pass == 1) == (first == "journal")) then callback(owner, row) end
                end
            end
        end
        local function CheckCard(row, selected, state)
            Expect(row.surfaceSpec and row.surfaceSpec.activeRole == "navigationActive" and row.surfaceActive == selected,
                first .. " first, " .. state .. ": achievement card lost its selection paint")
            Expect(row.Description:GetTextColor() > 0.8 and row.Description.shadow == 1,
                first .. " first, " .. state .. ": achievement text stayed black without a shadow")
        end
        local row, plain = CompletedRow(), Frame("PlainRow")
        box.rows[1], other.rows[1] = row, plain
        Initialize(row)
        other:Initialize(plain)
        CheckCard(row, false, "first pass")
        row:SetSelected(true)
        CheckCard(row, true, "selected")
        row:Saturate()
        CheckCard(row, true, "completed again")
        row:Desaturate()
        row:SetSelected(false)
        Initialize(row)
        CheckCard(row, false, "reused for an open achievement")
        row:Saturate()
        Initialize(row)
        CheckCard(row, false, "reused for a completed achievement")
        Expect(plain.surfaceSpec and plain.surfaceSpec.listItem == true,
            first .. " first: another list of the window lost its generic row card")
        GenericWindows.Disable("journal-catalog")
        Expect(row.surfaceVisible ~= false, first .. " first: releasing the catalog hid the achievement card")
        NS.LegacyWindows.Disable("journal-cards")
        Expect(row.surfaceVisible == false and row.Description:GetTextColor() == 0,
            first .. " first: release kept the achievement card or its text color")
    end

    -- Forever has no achievement renderer, so its rows keep the generic card.
    NS.Client.isForever = true
    local box, row = List(), CompletedRow()
    AchievementFrameAchievements = Frame("AchievementFrameAchievements", { box })
    AchievementFrameAchievements.ScrollBox, box.rows[1] = box, row
    GenericWindows.ApplyFrame(AchievementFrameAchievements, "forever-journal")
    Expect(row.surfaceSpec and row.surfaceSpec.listItem == true, "Forever achievement rows lost their generic card")
    GenericWindows.Disable("forever-journal")
    AchievementFrame, AchievementFrameAchievements = nil, nil
    NS.Registry.GetSurface, NS.Theme.GetColor, NS.Client.isForever = getSurface, getColor, forever
end)

Section("Retail first open tabs and recycled statistics headers", function()
    Load("LegacyWindows.lua")
    Load("LegacyWindowsAchievements.lua")
    local loaded, events = NS.Client.IsAddOnLoaded, EventUtil
    local applyTab, fade, fadeDeco = NS.ControlSkin.ApplyPanelTab, NS.Cosmetics.Fade, NS.Cosmetics.FadeDecoration
    local getSurface = NS.Registry.GetSurface
    NS.Registry.GetSurface = function(target) return target.surfaceSpec and { spec = target.surfaceSpec } end
    local ready, painted, faded = nil, {}, {}
    NS.Client.IsAddOnLoaded = function(addon) return addon ~= "Blizzard_AchievementUI" or AchievementFrame ~= nil end
    EventUtil = { ContinueOnAddOnLoaded = function(_, callback) ready = callback end }
    NS.ControlSkin.ApplyPanelTab = function(tab) painted[tab] = true; return {} end
    NS.Cosmetics.Fade = function(region) if region then faded[region] = true end; return true end
    NS.Cosmetics.FadeDecoration = function(region) if region then faded[region] = true end; return true end
    AchievementStatTemplateMixin = { Init = function(self, data) self.isHeader = data and data.header == true end }
    AchievementFrameStats_UpdateDataProvider = function() end
    NS.LegacyWindows.Apply("cold-achievement")
    Check(ready, "missing achievement addon continuation")
    AchievementFrame = Frame("AchievementFrame")
    for i = 1, 3 do AchievementFrame["Tab" .. i] = Frame("AchievementFrameTab" .. i) end
    local stats, comparison = RowBox(), RowBox()
    AchievementFrameStats = Frame("AchievementFrameStats")
    AchievementFrameStats.ScrollBox = stats
    AchievementFrameComparison = Frame("AchievementFrameComparison")
    AchievementFrameComparison.StatContainer = { ScrollBox = comparison }
    local header = Frame("Character")
    header.isHeader, header.Left, header.Middle, header.Right, header.Title, header.Value = true, {}, {}, {}, {}, {}
    local subHeader = Frame("DastardlyDuos")
    local extraTex = { GetObjectType = function() return "Texture" end }
    subHeader.isHeader, subHeader.Left, subHeader.Middle, subHeader.Right, subHeader.Background = false, {}, {}, {}, {}
    subHeader.Title = Text(1, 0.82, 0)
    local scans = 0
    function subHeader:GetRegions()
        scans = scans + 1
        return self.Left, self.Middle, self.Right, self.Background, extraTex
    end
    stats.rows[1], stats.rows[2] = header, subHeader
    ready()
    Check(painted[AchievementFrame.Tab1] and painted[AchievementFrame.Tab2] and painted[AchievementFrame.Tab3], "cold open missed a bottom tab")
    Check(AchievementFrameStats.surfaceSpec and AchievementFrameStats.surfaceSpec.fillVisible == false,
        "stats pane painted an opaque fill over the glassy shell")
    Check(header.surfaceSpec and faded[header.Left] and faded[header.Middle] and faded[header.Right], "first Character header kept its plate")
    Check(faded[subHeader.Left] and faded[subHeader.Middle] and faded[subHeader.Right]
        and faded[subHeader.Background] and faded[extraTex],
        "value row skipped concealing reusable header plates or native textures")
    -- ScrollBox invokes the row initializer immediately before OnInitializedFrame.
    faded[subHeader.Left], faded[subHeader.Middle], faded[subHeader.Right] = nil, nil, nil
    scans = 0
    AchievementStatTemplateMixin.Init(subHeader, { header = true })
    stats:Initialize(subHeader)
    Expect(scans == 1, "stat row decorated repeatedly in one native initialization")
    Check(faded[subHeader.Left] and faded[subHeader.Middle] and faded[subHeader.Right]
        and subHeader.Title:GetTextColor() == 1,
        "recycled subcategory header (Dastardly Duos / Legion Remix) kept its Blizzard header plate")
    faded[subHeader.Left] = nil
    AchievementFrameStats_UpdateDataProvider()
    Check(faded[subHeader.Left], "UpdateDataProvider hook missed refreshing visible stat rows")
    header.isHeader = false
    stats:Initialize(header)
    Check(header.surfaceVisible == false and not faded[header.Value] and not faded[header.Title], "value row kept its header surface or lost text")
    header.isHeader = true
    stats:Initialize(header)
    Check(header.surfaceVisible == true, "recycled Wealth header lost its surface")
    local compare = Frame("Skills")
    compare.isHeader, compare.Middle2 = true, {}
    comparison:Initialize(compare)
    Check(compare.surfaceSpec and faded[compare.Middle2], "comparison header kept its second plate")
    -- GenericWindows can take the row's single surface after our callback.
    compare.surfaceSpec, compare.surfaceVisible, compare.isHeader = {}, true, false
    comparison:Initialize(compare)
    Check(compare.surfaceVisible, "stat row hid a surface taken over by GenericWindows")
    NS.LegacyWindows.Disable("cold-achievement")
    Check(not next(stats.callbacks) and not next(comparison.callbacks) and not header.surfaceVisible, "statistics callback survived disable")
    Check(compare.surfaceVisible, "disable hid a surface owned by GenericWindows")
    NS.Registry.GetSurface = getSurface
    NS.ControlSkin.ApplyPanelTab, NS.Cosmetics.Fade, NS.Cosmetics.FadeDecoration = applyTab, fade, fadeDeco
    NS.Client.IsAddOnLoaded, EventUtil = loaded, events
    AchievementFrame, AchievementFrameStats, AchievementFrameComparison = nil, nil, nil
    AchievementStatTemplateMixin, AchievementFrameStats_UpdateDataProvider = nil, nil
end)

-- Native pagers can receive secret Booleans, which OnEnable and OnDisable
-- scripts would make the client refuse. Their glyphs follow the methods.
Section("glyph buttons can keep a native enabled state", function()
    for _, file in ipairs({ "PublicWidgetParts.lua", "PublicWidgetSkin.lua" }) do
        assert(loadfile(skin .. "Rendering/" .. file))("MSUF_Suite_Skin", NS)
    end
    local glyph = { shown = false }
    function glyph:SetPoint() end
    function glyph:SetText(text) self.text = text end
    function glyph:SetTextColor(role) self.role = role end
    function glyph:Show() self.shown = true end
    function glyph:Hide() self.shown = false end
    local button = { enabled = false, hooks = {} }
    function button:GetObjectType() return "Button" end
    function button:GetName() return "ContractNextPageButton" end
    function button:IsEnabled() return self.enabled end
    function button:Enable() self.enabled = true end
    function button:Disable() self.enabled = false end
    function button:SetEnabled(enabled) self.enabled = enabled end
    function button:CreateFontString() return glyph end
    function button:HookScript(script, callback) self.hooks[script] = callback end
    local window = Frame("ContractPagerWindow", { button })
    local applyButton, getColor, isSecret = NS.ControlSkin.ApplyButton, NS.Theme.GetColor, issecretvalue
    local secret = setmetatable({}, { __eq = function() error("contract: compared a secret enabled state") end })
    issecretvalue = function(value) return rawequal(value, secret) end
    NS.ControlSkin.ApplyButton = function() return {} end
    -- Colors read back as their theme role names.
    NS.Theme.GetColor = function(role) return role end
    local ok, message = pcall(function()
        Expect(GenericWindows.ApplyFrame(window, "pager-glyph", MODE) and glyph.text == ">" and glyph.shown
            and glyph.role == "muted", "a disabled pager showed its arrow as active")
        Expect(not (button.hooks.OnEnable or button.hooks.OnDisable),
            "the arrow glyph installed a script that blocks secret enabled state")
        button.enabled = true
        GenericWindows.ApplyFrame(window, "pager-glyph", MODE)
        Expect(glyph.role == "accentBright", "an enabled pager kept its muted arrow")
        button.enabled = false
        listener(nil, "theme")
        Expect(glyph.role == "muted", "a theme repaint brightened a disabled pager's arrow")
        -- Blizzard_ArchaeologyUI.lua and Blizzard_Calendar.lua do this per page.
        button:Enable()
        Expect(glyph.role == "accentBright", "a pager Blizzard enabled kept its muted arrow")
        button:Disable()
        Expect(glyph.role == "muted", "a pager Blizzard disabled on its last page kept a bright arrow")
        button:SetEnabled(true)
        Expect(glyph.role == "accentBright", "a pager enabled by SetEnabled kept its muted arrow")
        local reports = #reported
        button:SetEnabled(secret)
        Expect(rawequal(button.enabled, secret) and #reported == reports, "a secret enabled state raised in the glyph")
        button:Disable()
        -- The same button reached again by the pass is observed once.
        local paints, paint = 0, glyph.SetTextColor
        function glyph:SetTextColor(role) paints = paints + 1; paint(self, role) end
        GenericWindows.ApplyFrame(window, "pager-glyph", MODE)
        paints = 0
        button:Enable()
        Expect(paints == 1, "one enable painted the arrow " .. paints .. " times")
        GenericWindows.Disable("pager-glyph")
        button:Disable()
        Expect(paints == 1 and not glyph.shown, "a released arrow still followed its button")
    end)
    GenericWindows.Disable("pager-glyph")
    NS.ControlSkin.ApplyButton, NS.Theme.GetColor, issecretvalue = applyButton, getColor, isSecret
    assert(ok, message)
end)

-- PetitionFrame.xml, GuildRegistrarFrame.xml and AM_QuestDialog.xml print black
-- quest fonts on a parchment that is the root's own Bg or Background texture.
Section("quest labels without their parchment", function()
    local palette = { title = { 1, 0.9, 0.5, 1 }, text = { 0.9, 0.9, 0.9, 1 } }
    local getColor, fade, names = NS.Theme.GetColor, NS.Cosmetics.Fade, {}
    NS.Theme.GetColor = function(role) return unpack(palette[role] or { 0.2, 0.2, 0.2, 1 }) end
    NS.Cosmetics.Fade = function(region) region.alpha = 0; return true end
    local function Global(name, value)
        assert(_G[name] == nil, name .. " is already part of the fixture")
        names[#names + 1], _G[name] = name, value
        return value
    end
    local labels = {}
    local function Label(role, name)
        local label = { role = role, name = name, color = { 0, 0, 0, 1 } }
        function label:GetObjectType() return "FontString" end
        function label:GetTextColor() return unpack(self.color) end
        function label:SetTextColor(...) self.color = { ... } end
        labels[#labels + 1] = label
        return label
    end
    local function ExpectLabels(message)
        for _, label in ipairs(labels) do
            local want = palette[label.role]
            Expect(label.color[1] == want[1] and label.color[2] == want[2] and label.color[3] == want[3],
                message .. ": " .. label.name)
        end
    end
    local function Window(name, key)
        local window = Global(name, Frame(name))
        window[key] = { alpha = 1, GetObjectType = function() return "Texture" end, GetParent = function() return window end }
        return window, window[key]
    end
    local petition, charterPaper = Window("PetitionFrame", "Bg")
    for _, name in ipairs({ "CharterTitle", "MasterTitle", "MemberTitle" }) do
        Global("PetitionFrame" .. name, Label("title", "charter " .. name))
    end
    for _, name in ipairs({ "CharterName", "MasterName", "Instructions", "MemberName1", "MemberName9" }) do
        Global("PetitionFrame" .. name, Label("text", "charter " .. name))
    end
    local registrar, registrarPaper = Window("GuildRegistrarFrame", "Bg")
    Global("AvailableServicesText", Label("title", "registrar services"))
    Global("GuildRegistrarText", Label("text", "registrar text"))
    Global("GuildRegistrarPurchaseText", Label("text", "registrar purchase"))
    for index = 1, 2 do
        local service = Label("text", "registrar service " .. index)
        Global("GuildRegistrarButton" .. index, { GetFontString = function() return service end })
    end
    local dialog, questPane = Window("AdventureMapQuestChoiceDialog", "Background")
    dialog.Details = { Child = {
        TitleHeader = Label("title", "scouting title"), DescriptionText = Label("text", "scouting description"),
        ObjectivesHeader = Label("title", "scouting objectives header"), ObjectivesText = Label("text", "scouting objectives"),
    } }
    local ok, message = pcall(function()
        for _, window in ipairs({ petition, dialog }) do
            GenericWindows.ApplyEntry(NS.BlizzardCatalog.FindByFrame(window.name), "parchment")
        end
        Expect(registrar.surfaceSpec and charterPaper.alpha == 0 and registrarPaper.alpha == 0 and questPane.alpha == 0,
            "the parchment windows were not skinned")
        ExpectLabels("a quest label stayed black on the dark window")
        palette.title, palette.text = { 0.3, 0.6, 1, 1 }, { 0.7, 0.8, 0.9, 1 }
        listener(nil, "color")
        ExpectLabels("a quest label kept the previous theme color")
        GenericWindows.Disable("parchment")
        palette.title, palette.text = { 0, 0, 0, 1 }, { 0, 0, 0, 1 }
        ExpectLabels("a quest label kept the theme color on Blizzard's parchment")
        palette.title = { 1, 0.9, 0.5, 1 }
        listener(nil, "color")
        Expect(PetitionFrameCharterTitle.color[1] == 0, "a theme change painted a released quest label")
    end)
    NS.Theme.GetColor, NS.Cosmetics.Fade = getColor, fade
    for _, name in ipairs(names) do _G[name] = nil end
    assert(ok, message)
end)

-- TabardFrame.xml: Accept and Cancel are ordinary panel buttons. The shared
-- button skin has already painted them when the client shows children first.
Section("buttons that only have Tab in their name", function()
    local applyTab, applyButton = NS.ControlSkin.ApplyTab, NS.ControlSkin.ApplyButton
    local function Kind(kind)
        return function(button)
            if button.kind and button.kind ~= kind then return nil, "kind" end
            button.kind = kind
            return {}
        end
    end
    NS.ControlSkin.ApplyTab, NS.ControlSkin.ApplyButton = Kind("tab"), Kind("button")
    local function Button(name, kind)
        local button = Frame(name)
        button.Left, button.Middle, button.Right, button.kind = {}, {}, {}, kind
        function button:GetObjectType() return "Button" end
        function button:GetFontString() return {} end
        return button
    end
    local accept, cancel = Button("TabardFrameAcceptButton", "button"), Button("TabardFrameCancelButton")
    local purchase, rename = Button("GuildControlBankTab1BuyPurchaseButton"), Button("StableTabletButton")
    local tabs = { Button("ContractFrameTab1"), Button("ContractInfoTab"), Button("ContractFrameTabButton12") }
    TabardFrame = Frame("TabardFrame", { accept, cancel, purchase, rename, unpack(tabs) })
    local ok, message = pcall(GenericWindows.ApplyEntry, NS.BlizzardCatalog.FindByFrame("TabardFrame"), "tabard")
    for _, button in ipairs({ accept, cancel, purchase, rename }) do
        Expect(button.kind == "button" and button.surfaceSpec == nil, button.name .. " was not skinned as a button")
    end
    for _, tab in ipairs(tabs) do Expect(tab.kind == "tab", tab.name .. " lost its tab look") end
    GenericWindows.Disable("tabard")
    NS.ControlSkin.ApplyTab, NS.ControlSkin.ApplyButton, TabardFrame = applyTab, applyButton, nil
    assert(ok, message)
end)

Section("social ui tabs", function()
    Load("SocialUI.lua")
    local mixin = {}
    function mixin:RefreshTabs() self.tabs = self.nextTabs end
    function mixin:RefreshTabStates() end
    function mixin:EnumerateTabs()
        local index = 0
        return function()
            index = index + 1
            return self.tabs[index]
        end
    end
    _G.SocialUIFrameMixin = mixin
    local cardMixin = {}
    function cardMixin:Initialize() end
    function cardMixin:SetSelected() end
    _G.FriendsListSocialCardMixin = cardMixin
    local social = Frame("SocialUIFrame")
    for key, method in pairs(mixin) do social[key] = method end
    social.tabs = {}
    local friends = Frame(nil)
    friends.ScrollBox = RowBox()
    social.FriendsList = friends
    _G.SocialUIFrame = social
    NS.SocialUISkin.Apply("social")
    local tab = Frame("SocialTab")
    tab.SelectedTexture = { IsShown = function() return true end }
    social.nextTabs = { tab }
    social:RefreshTabs()
    Expect(tab.surfaceSpec ~= nil and tab.surfaceSpec.role == "navigation" and tab.surfaceActive == true,
        "social tabs were not skinned after the frame rebuilt them")
    local tabAttaches = 0
    local tabAttach = NS.Surface.Attach
    NS.Surface.Attach = function(target, ...)
        if target == tab then tabAttaches = tabAttaches + 1 end
        return tabAttach(target, ...)
    end
    tab.SelectedTexture = { IsShown = function() return false end }
    social:RefreshTabStates()
    NS.Surface.Attach = tabAttach
    Expect(tabAttaches == 0 and tab.surfaceActive == false,
        "a tab state refresh re-attached the tab surfaces instead of following the selection")
    local raisingTab = setmetatable({}, { __index = function() error("contract: social tab raised") end })
    social.nextTabs = { raisingTab }
    local before = #reported
    local rebuilt = pcall(social.RefreshTabs, social)
    Expect(rebuilt and social.tabs[1] == raisingTab and #reported == before + 1,
        "a raising social tab escaped into Blizzard's RefreshTabs")
    social.nextTabs = { tab }
    social:RefreshTabs()

    -- A friend card Blizzard creates now carries the (hooked) mixin; the
    -- ScrollBox then reports it. It is skinned once.
    local attaches = 0
    local attach = NS.Surface.Attach
    NS.Surface.Attach = function(target, ...)
        attaches = attaches + 1
        return attach(target, ...)
    end
    local card = Frame(nil)
    for key, method in pairs(cardMixin) do card[key] = method end
    for _, key in ipairs({ "Background", "PresenceHolder", "PartyButton", "GameIconHolder",
        "TextHolder", "StateDisplay", "FriendName" }) do
        card[key] = {}
    end
    function card:GetParent() return friends end
    card:Initialize()
    friends.ScrollBox:Initialize(card)
    NS.Surface.Attach = attach
    Expect(attaches == 1, "a friend card was skinned by both its Initialize hook and the ScrollBox")

    locked = true
    card:Initialize()
    friends.ScrollBox:Initialize(card)
    card:SetSelected(true)
    Expect(card.surfaceSpec and card.surfaceActive == true,
        "a recycled social card lost its skin or selection during combat")
    card:SetSelected(false)
    Expect(card.surfaceActive == false, "a social card kept its selection after deselecting it in combat")
    local combatTab = Frame("CombatSocialTab")
    combatTab.SelectedTexture = { IsShown = function() return true end }
    social.nextTabs = { combatTab }
    social:RefreshTabs()
    Expect(combatTab.surfaceSpec and combatTab.surfaceActive == true,
        "a new social tab was not skinned and selected in combat")
    function card:IsProtected() return true, false end
    local backgroundFaded = false
    local fade = NS.Cosmetics.Fade
    NS.Cosmetics.Fade = function(region, ...)
        if region == card.Background then backgroundFaded = true end
        return fade(region, ...)
    end
    friends.ScrollBox:Initialize(card)
    NS.Cosmetics.Fade = fade
    Expect(not backgroundFaded,
        "a protected social card lost its native background in combat")
    locked = false
    NS.SocialUISkin.Disable("social")
    _G.SocialUIFrame, _G.SocialUIFrameMixin, _G.FriendsListSocialCardMixin = nil, nil, nil
end)

Section("encounter journal row colors", function()
    Load("EncounterJournal.lua")
    local journal = Frame("EncounterJournal")
    local monthly = Frame(nil)
    local box = RowBox()
    monthly.ScrollBox = box
    journal.MonthlyActivitiesFrame = monthly
    NS.ControlSkin.ApplyTab = function() return {} end
    local getColor = NS.Theme.GetColor
    local roleColors = { muted = { 0.41, 0.42, 0.43, 1 }, blizzardYellow = { 0.95, 0.77, 0.2, 1 } }
    NS.Theme.GetColor = function(role)
        local color = roleColors[role]
        if color then return color[1], color[2], color[3], color[4] end
        return 0.61, 0.62, 0.63, 1
    end
    NS.EncounterJournalSkin.Apply(journal, "journal")
    local name, conditions = Text(1, 1, 1), Text(1, 0.125, 0.125)
    local row = Frame(nil)
    row.TextContainer = { NameText = name, ConditionsText = conditions }
    box:Initialize(row)
    Expect(Near(name.color[1], 0.61), "a plain activity name was not themed")
    Expect(Near(conditions.color[1], 1) and Near(conditions.color[2], 0.125),
        "unmet activity conditions lost their red")
    -- The row is reused for an activity whose conditions are met, then for
    -- an unmet one again.
    conditions:SetTextColor(1, 0.82, 0)
    box:Initialize(row)
    Expect(Near(conditions.color[1], 0.61), "met activity conditions were not themed")
    conditions:SetTextColor(1, 0.125, 0.125)
    box:Initialize(row)
    Expect(Near(conditions.color[2], 0.125), "a reused row painted over Blizzard's red")
    local power = Frame(nil)
    power.Name = Text(1, 0.5, 0)
    box:Initialize(power)
    Expect(Near(power.Name.color[2], 0.5), "a legendary power name lost its quality color")
    -- Completed activities are painted black: their completion signal.
    local completed = Frame(nil)
    completed.TextContainer = { NameText = Text(0, 0, 0), ConditionsText = Text(0, 0, 0) }
    box:Initialize(completed)
    Expect(Near(completed.TextContainer.NameText.color[1], 0.41)
        and Near(completed.TextContainer.ConditionsText.color[1], 0.41),
        "a completed activity lost its distinct completion color")
    -- Gold the skin already retinted to its own Blizzard-yellow is plain too.
    local retinted = Frame(nil)
    retinted.TextContainer = { NameText = Text(0.95, 0.77, 0.2) }
    box:Initialize(retinted)
    Expect(Near(retinted.TextContainer.NameText.color[1], 0.61),
        "a row label in the skin's Blizzard-yellow kept that color")
    -- Only the skin's own yellow is plain; a gold Blizzard painted near it is not.
    local nearYellow = Frame(nil)
    nearYellow.TextContainer = { NameText = Text(0.96, 0.78, 0.21) }
    box:Initialize(nearYellow)
    Expect(Near(nearYellow.TextContainer.NameText.color[1], 0.96),
        "a Blizzard color near the skin's yellow was taken for the skin's own")
    -- A look change keeps a label Blizzard recolored in place since our pass.
    local recolored = Frame(nil)
    recolored.TextContainer = { NameText = Text(1, 1, 1), ConditionsText = Text(1, 1, 1) }
    box:Initialize(recolored)
    recolored.TextContainer.ConditionsText:SetTextColor(1, 0.125, 0.125)
    roleColors.muted = { 0.45, 0.46, 0.47, 1 }
    NS.EncounterJournalSkin:OnThemeChanged()
    Expect(Near(recolored.TextContainer.ConditionsText.color[2], 0.125),
        "a look change repainted a row label Blizzard had recolored")
    Expect(Near(recolored.TextContainer.NameText.color[1], 0.61),
        "a look change dropped the theme color of a plain row label")
    Expect(Near(completed.TextContainer.NameText.color[1], 0.45),
        "a look change did not repaint a completed activity in the new muted color")
    -- A theme tint can coincide with a native template color.
    local activity = completed.TextContainer
    roleColors.muted = { 1, 1, 1, 1 }
    NS.EncounterJournalSkin:OnThemeChanged()
    Expect(Near(activity.NameText.color[1], 1) and Near(activity.ConditionsText.color[1], 1),
        "the completed activity did not receive the white tint")
    roleColors.muted = { 0.4, 0.4, 0.4, 1 }
    NS.EncounterJournalSkin:OnThemeChanged()
    Expect(Near(activity.NameText.color[1], 0.4) and Near(activity.ConditionsText.color[1], 0.4),
        "the theme's own white tint changed the completed activity to an open one")
    roleColors.muted = { 1, 1, 1, 1 }
    NS.EncounterJournalSkin:OnThemeChanged()
    activity.NameText:SetTextColor(1, 1, 1)
    activity.ConditionsText:SetTextColor(1, 0.82, 0)
    box:Initialize(completed)
    Expect(Near(activity.NameText.color[1], 0.61) and Near(activity.ConditionsText.color[1], 0.61),
        "a completed row reused for an open activity kept the white tint")
    local defer, replay = NS.CombatGate.RunOrDefer, nil
    NS.CombatGate.RunOrDefer = function(_, callback) replay = callback end
    box.rows = { completed, recolored }
    local function Complete()
        activity.NameText:SetTextColor(0, 0, 0)
        activity.ConditionsText:SetTextColor(0, 0, 0)
        box:Initialize(completed)
    end
    Complete()
    locked = true
    box:Initialize(recolored)
    locked = false
    replay()
    roleColors.muted = { 0.4, 0.4, 0.4, 1 }
    NS.EncounterJournalSkin:OnThemeChanged()
    Expect(Near(activity.NameText.color[1], 0.4) and Near(activity.ConditionsText.color[1], 0.4),
        "a combat initialization of another row reset the completed activity")
    roleColors.muted = { 1, 1, 1, 1 }
    Complete()
    roleColors.muted = { 0.4, 0.4, 0.4, 1 }
    locked = true
    activity.NameText:SetTextColor(1, 1, 1)
    activity.ConditionsText:SetTextColor(1, 0.82, 0)
    box:Initialize(completed)
    Expect(Near(activity.NameText.color[1], 1), "combat initialization painted a protected row")
    locked = false
    NS.EncounterJournalSkin:OnThemeChanged()
    replay()
    NS.CombatGate.RunOrDefer = defer
    Expect(Near(activity.NameText.color[1], 0.61) and Near(activity.ConditionsText.color[1], 0.61),
        "a queued theme repaint masked a native combat row reuse")
    -- A pooled label that alternates between Blizzard's meaningful color and
    -- a plain one allocates nothing per initialization.
    local label = { r = 1, g = 1, b = 1, a = 1 }
    function label:GetObjectType() return "FontString" end
    function label:GetTextColor() return self.r, self.g, self.b, self.a end
    function label:SetTextColor(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a or 1 end
    local flipping = Frame(nil)
    flipping.TextContainer = { ConditionsText = label }
    local attachStub, staticSurface = NS.Surface.Attach, { spec = {} }
    NS.Surface.Attach = function() return staticSurface end
    box:Initialize(flipping)
    collectgarbage("collect")
    collectgarbage("stop")
    local memory = collectgarbage("count")
    for _ = 1, 500 do
        label:SetTextColor(1, 0.125, 0.125)
        box:Initialize(flipping)
        label:SetTextColor(1, 1, 1)
        box:Initialize(flipping)
    end
    local grown = collectgarbage("count") - memory
    collectgarbage("restart")
    NS.Surface.Attach = attachStub
    Expect(grown < 2, ("alternating row colors allocated %.1f KB for 1000 initializations"):format(grown))
    NS.EncounterJournalSkin.Disable(journal, "journal")
    NS.Theme.GetColor = getColor
    Expect(Near(name.color[1], 1) and Near(conditions.color[2], 0.125),
        "disable did not restore plain row text or overwrote Blizzard's current color")
end)

Section("player spells tab colors", function()
    Load("PlayerSpells.lua")
    local label = Text(1, 0.82, 0)
    local tab = Frame("PlayerSpellsTab")
    tab.Text, tab.isSelected = label, true
    local spells = Frame("PlayerSpellsFrame")
    spells.shown, spells.hooks = true, {}
    function spells:IsShown() return self.shown end
    function spells:HookScript(name, callback)
        assert(not self.hooks[name], "duplicate spellbook hook")
        self.hooks[name] = callback
    end
    spells.TabSystem = { tabs = { tab } }
    -- The spell book's search box takes the shared search box skin.
    local spellBook = Frame(nil)
    spellBook.SearchBox = Frame(nil)
    spells.SpellBookFrame = spellBook
    local talents = Frame(nil)
    talents.shown = false
    function talents:IsShown() return self.shown end
    spells.TalentsFrame = talents
    local searchBoxes = {}
    local attached = {}
    local attachControls = NS.WindowControls.Attach
    local releaseControls = NS.WindowControls.DisableOwner
    local releasedOwner
    NS.WindowControls.Attach = function(frame, owner)
        attached[#attached + 1] = { frame = frame, owner = owner }
    end
    NS.WindowControls.DisableOwner = function(owner) releasedOwner = owner end
    local applySearchBox = NS.ControlSkin.ApplySearchBox
    NS.ControlSkin.ApplySearchBox = function(box)
        searchBoxes[box] = true
        return {}
    end
    local getColor = NS.Theme.GetColor
    local themeRed, themeReads = 0.71, 0
    NS.Theme.GetColor = function() themeReads = themeReads + 1; return themeRed, 0.72, 0.73, 1 end
    -- The portrait overhangs the frame corner: a round copy sits in the spell
    -- book's free top-left corner, like the Legacy emblem, and follows
    -- Blizzard's portrait changes (spellbook, class, spec).
    local spellsPortrait = { texture = 136830, coords = { 0, 0, 0, 1, 1, 0, 1, 1 } }
    function spellsPortrait:GetTexture() return self.texture end
    function spellsPortrait:GetTexCoord() return unpack(self.coords) end
    function spellsPortrait:SetTexture(texture) self.texture = texture end
    function spellsPortrait:SetTexCoord(...) self.coords = { ... } end
    spells.PortraitContainer = { portrait = spellsPortrait, GetFrameLevel = function() return 4 end }
    local createSpells, spellFrames = CreateFrame, {}
    CreateFrame = function(...)
        local frame = createSpells(...)
        function frame:SetFrameLevel(level) self.level = level end
        function frame:GetFrameLevel() return self.level or 1 end
        function frame:SetSize(width, height) self.width, self.height = width, height end
        function frame:SetPoint(...) self.point = { ... } end
        function frame:IsShown() return self.shown == true end
        function frame:CreateTexture()
            local texture = {}
            function texture:SetAllPoints() end
            function texture:SetTexture(value) self.texture = value end
            function texture:SetTexCoord(...) self.coords = { ... } end
            function texture:SetDesaturated(value) self.desaturated = value end
            function texture:SetVertexColor() end
            function texture:ClearAllPoints() end
            function texture:SetPoint(_, relative) self.anchor = self.anchor or relative end
            self.icon = texture
            return texture
        end
        spellFrames[#spellFrames + 1] = frame
        return frame
    end
    NS.PlayerSpellsSkin.Apply(spells, "spells")
    CreateFrame = createSpells
    local spellBadge, spellBezel
    for _, frame in ipairs(spellFrames) do
        if frame.parent == spellBook and frame.icon then spellBadge = frame end
    end
    for _, frame in ipairs(spellFrames) do
        if spellBadge and frame.parent == spellBadge then spellBezel = frame end
    end
    Expect(spellBadge and spellBadge.shown and spellBadge.width == 40
        and spellBadge.point[1] == "TOPLEFT" and spellBadge.point[2] == spellBook
        and spellBadge.point[4] > 0 and spellBadge.point[5] < 0,
        "the spellbook portrait lacks its emblem inside the book's top-left corner")
    Expect(spellBezel and spellBezel.icon and spellBezel.icon.desaturated and spellBezel.icon.anchor == spellBadge,
        "the spellbook emblem lacks its themed ring")
    Expect(spellBadge.icon.texture == 136830 and spellBadge.icon.coords[8] == 1,
        "the portrait badge does not show Blizzard's portrait")
    spellsPortrait:SetTexCoord(0.25, 0, 0.25, 0.5, 0.5, 0, 0.5, 0.5)
    spellsPortrait:SetTexture("Interface/TargetingFrame/UI-Classes-Circles")
    Expect(spellBadge.icon.texture == "Interface/TargetingFrame/UI-Classes-Circles"
        and spellBadge.icon.coords[1] == 0.25 and spellBadge.icon.coords[8] == 0.5,
        "the portrait badge missed Blizzard's class portrait change")
    NS.ControlSkin.ApplySearchBox = applySearchBox
    Expect(searchBoxes[spellBook.SearchBox], "the spell book search box was not skinned")
    Expect(talents.surfaceSpec and talents.surfaceSpec.role == "panel" and talents.childReads == 0,
        "hidden talents lacked a prepared shell or traversed the hidden tree")
    Expect(#attached == 1 and attached[1].frame == spells and attached[1].owner == "spells",
        "the dedicated spellbook adapter did not attach window controls to its root")
    NS.PlayerSpellsSkin:OnFrameTabSet(spells)
    Expect(#attached == 2 and attached[2].frame == spells and attached[2].owner == "spells",
        "native spellbook tab changes did not reapply its stored window controls")
    Expect(Near(label.color[1], 0.71), "the selected tab label was not themed")
    local stableTabWrites, previousSetter = 0, label.SetTextColor
    function label:SetTextColor(...)
        stableTabWrites = stableTabWrites + 1
        return previousSetter(self, ...)
    end
    NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    Expect(stableTabWrites == 0, "spell row notifications rewrote an unchanged tab label")
    label:SetTextColor(1, .82, 0)
    local writesAfterReset = stableTabWrites
    NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    Expect(stableTabWrites == writesAfterReset + 1 and Near(label.color[1], .71),
        "native tab color reset did not receive exactly one repair")
    local attachBefore, paintBefore = #attached, counters.attach
    spells.shown = false
    for _ = 1, 100 do
        NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
        NS.PlayerSpellsSkin:OnFrameTabSet(spells)
    end
    NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    themeRed = 0.81
    NS.PlayerSpellsSkin:OnThemeChanged()
    Expect(Near(label.color[1], 0.71), "theme change repainted a hidden spellbook")
    Expect(#attached == attachBefore and counters.attach == paintBefore,
        "hidden spellbook callbacks exceeded zero visual work budget")
    Expect(spells.hooks.OnShow ~= nil, "hidden spellbook has no show refresh")
    spells.shown = true
    if spells.hooks.OnShow then spells.hooks.OnShow(spells) end
    Expect(#attached == attachBefore + 1, "show lost the coalesced page refresh")
    Expect(Near(label.color[1], 0.81), "show lost the hidden theme change")
    attachBefore, paintBefore = #attached, counters.attach
    local readsBefore, visits, applyTab = themeReads, 0, NS.ControlSkin.ApplyTab
    function NS.ControlSkin.ApplyTab(...)
        visits = visits + 1
        return applyTab(...)
    end
    if spells.hooks.OnShow then spells.hooks.OnShow(spells) end
    Expect(#attached == attachBefore and counters.attach == paintBefore and themeReads == readsBefore and visits == 0,
        "show without invalidation repeated visual work")
    local defer, deferred = NS.CombatGate.RunOrDefer, nil
    NS.CombatGate.RunOrDefer = function(_, callback) deferred = callback end
    locked = true
    NS.PlayerSpellsSkin:OnFrameTabSet(spells)
    Expect(#attached == attachBefore and deferred ~= nil, "combat refresh was not deferred")
    spells.shown, locked = false, false
    if deferred then deferred() end
    Expect(#attached == attachBefore, "combat-end job painted a closed spellbook")
    spells.shown = true
    if spells.hooks.OnShow then spells.hooks.OnShow(spells) end
    Expect(#attached == attachBefore + 1, "reopen lost combat-deferred page work")
    locked = true
    NS.PlayerSpellsSkin:OnFrameTabSet(spells)
    locked = false
    NS.PlayerSpellsSkin:QueueRefresh(spells)
    paintBefore, readsBefore, visits = counters.attach, themeReads, 0
    if deferred then deferred() end
    NS.ControlSkin.ApplyTab = applyTab
    Expect(counters.attach == paintBefore and themeReads == readsBefore and visits == 0,
        "older combat job repeated an already completed refresh")
    NS.CombatGate.RunOrDefer = defer
    NS.PlayerSpellsSkin.Disable(spells, "spells")
    Expect(releasedOwner == "spells", "disabling the dedicated spellbook skin did not release its window controls")
    Expect(spellBadge and spellBadge.shown == false, "disabling the spellbook skin left the portrait badge visible")
    local previousSpells, previousDB = _G.PlayerSpellsFrame, NS.DB
    local cold = Frame("PlayerSpellsFrame")
    cold.TalentsFrame, cold.SpellBookFrame = Frame(nil), Frame(nil)
    function cold:IsShown() return true end
    function cold:IsProtected() return true, false end
    function cold.SpellBookFrame:IsProtected() return true, false end
    function cold.SpellBookFrame:IsShown() return false end
    function cold:HookScript() end
    _G.PlayerSpellsFrame = cold
    NS.DB = { enabled = true, skins = {} }
    locked = true
    NS.PlayerSpellsSkin.AttachWindowControls(cold, "spells")
    Expect(cold.TalentsFrame.surfaceSpec and not cold.surfaceSpec and not cold.SpellBookFrame.surfaceSpec,
        "first combat opening skipped safe talent chrome or wrote a protected shell")
    locked = false
    NS.PlayerSpellsSkin.Disable(cold, "spells")
    _G.PlayerSpellsFrame, NS.DB = previousSpells, previousDB
    NS.WindowControls.Attach = attachControls
    NS.WindowControls.DisableOwner = releaseControls
    NS.Theme.GetColor = getColor
    Expect(Near(label.color[1], 1) and Near(label.color[2], 0.82),
        "a tab refresh recaptured our own color as the native one")
end)

-- The footer selects the native menu description; it never extracts the responder.
Section("forever spellbook ranks toggle", function()
    NS.SpellLearning = { Attach = function() end, Hide = function() end, RefreshSetting = function() end }
    Load("PlayerSpells.lua")
    local forever, gamepad, create = NS.Client.isForever, NS.Client.IsGamepadUI, CreateFrame
    local saved = { GetCVarBool, SetCVar, UnitClass, SHOW_ALL_SPELL_RANKS,
        GameTooltip, GameTooltip_SetTitle, GameTooltip_AddNormalLine, GameTooltip_Hide, NS.ControlSkin.Refresh,
        issecurevariable, MenuInputContext }
    NS.Client.isForever, NS.Client.IsGamepadUI = true, function() return false end
    local cvars, tooltip, class, active = { ShowAllSpellRanks = "0" }, {}, "MAGE", {}
    local clickPhase, searchResults, writes = nil, false, 0
    issecurevariable = function() return true end
    MenuInputContext = { MouseButton = "native mouse input" }
    GetCVarBool = function(name) return cvars[name] == "1" end
    SetCVar = function(name, value)
        cvars[name] = value and value ~= "0" and "1" or "0"
        writes = writes + 1
    end
    UnitClass = function() return "Class", class end
    SHOW_ALL_SPELL_RANKS = "Show All Spell Ranks"
    GameTooltip = {
        SetOwner = function(self, owner) self.owner = owner end,
        IsOwned = function(self, owner) return self.owner == owner end,
        Show = function() tooltip.shown = true end,
        Hide = function(self) tooltip.shown = false; self.owner = nil end,
    }
    GameTooltip_SetTitle = function(_, text) tooltip.title = text end
    local tooltipLines = {}
    GameTooltip_AddNormalLine = function(_, text) tooltipLines[#tooltipLines + 1] = text end
    GameTooltip_Hide = function() GameTooltip:Hide() end
    NS.ControlSkin.Refresh = function(target, on) active[target] = on return true end
    local created = {}
    CreateFrame = function(kind, _, parent, template)
        local frame = create()
        frame.kind, frame.template = kind, template
        function frame:SetSize(width, height) self.width, self.height = width, height end
        function frame:SetPoint(...) self.point = { ... } end
        function frame:RegisterForClicks() end
        function frame:CreateTexture()
            local dot = {}
            function dot:SetSize() end
            function dot:SetPoint() end
            function dot:SetColorTexture(...) self.color = { ... } end
            return dot
        end
        function frame:CreateFontString()
            local text = Text(1, 1, 1)
            function text:SetText(value) self.text = value end
            function text:SetPoint() end
            function text:GetStringWidth() return 120 end
            return text
        end
        created[#created + 1] = frame
        return frame
    end
    local function Book()
        local spells = Frame("PlayerSpellsFrame")
        spells.shown, spells.hooks = true, {}
        function spells:IsShown() return self.shown end
        function spells:HookScript(name, callback) self.hooks[name] = callback end
        local book = Frame(nil)
        book.PagedSpellsFrame = Frame(nil)
        function book:IsInSearchResultsMode() return searchResults end
        spells.SpellBookFrame = book
        return spells, book
    end
    local spells, book = Book()
    local refreshes, entries, rowOwner = 0, 1, "native"
    function book:UpdateDisplayedSpells()
        -- Model ownership of the pooled rows created on this execution path.
        rowOwner = clickPhase
        entries = GetCVarBool("ShowAllSpellRanks") and 3 or 1
        refreshes = refreshes + 1
        NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    end
    local rankOption = { text = SHOW_ALL_SPELL_RANKS }
    function rankOption:IsCheckbox() return true end
    function rankOption:CanSelect() return not searchResults end
    function rankOption:HasResponder() return true end
    function rankOption:Pick()
        SetCVar("ShowAllSpellRanks", not GetCVarBool("ShowAllSpellRanks"))
        book:UpdateDisplayedSpells()
    end
    local description = {}
    function description:GetTag() return "MENU_SPELL_BOOK_SETTINGS" end
    function description:EnumerateElementDescriptions() return ipairs({ rankOption }) end
    book.SettingsDropdown = Frame(nil)
    function book.SettingsDropdown:GetMenuDescription() return description end
    NS.PlayerSpellsSkin.Apply(spells, "ranks")
    local toggle
    for _, frame in ipairs(created) do
        if frame.Text and frame.Text.text == "Show All Spell Ranks" then toggle = frame end
    end
    Expect(toggle and toggle.kind == "Button" and not toggle.template and toggle.parent == book and toggle.shown
        and toggle.point[2] == book.PagedSpellsFrame and toggle.width > 120 and toggle.height == 24,
        "Forever's spellbook lacks the Show All Spell Ranks toggle button")
    Expect(toggle and active[toggle] == false and toggle.on == false, "the ranks toggle does not show Blizzard's setting")
    if toggle then
        local originalQueue, queued = NS.Registry.QueueJob, nil
        NS.Registry.QueueJob = function(job) queued = job end
        cvars.ShowAllSpellRanks = "1"
        NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
        NS.PlayerSpellsSkin:OnFrameTabSet(spells)
        NS.Registry.QueueJob = originalQueue
        Expect(queued and active[toggle] == false, "Forever spellbook repainted during Blizzard's native callback")
        if queued then queued() end
        Expect(active[toggle] == true, "queued native spellbook refresh did not synchronize the toggle")
        cvars.ShowAllSpellRanks = "0"
        toggle.scripts.OnShow(toggle)
        local clickHandler = toggle.scripts.OnClick
        local function Click(mouseButton, down)
            clickPhase = "addon"
            if toggle.scripts.PreClick then toggle.scripts.PreClick(toggle, mouseButton or "LeftButton", down or false) end
            local handler = toggle.scripts.OnClick
            if handler then handler(toggle, mouseButton or "LeftButton", down or false) end
            if toggle.scripts.PostClick then toggle.scripts.PostClick(toggle, mouseButton or "LeftButton", down or false) end
            clickPhase = nil
        end
        Expect(clickHandler and not toggle.scripts.PreClick and not toggle.scripts.PostClick,
            "rank toggle changed the hardware click handlers")
        toggle.scripts.OnEnter(toggle)
        Expect(tooltipLines[1] == "Takes effect when you switch spellbook tabs."
            and tooltipLines[2] == "To apply immediately, use the rank checkbox in the spellbook settings menu.",
            "the ranks tooltip did not explain when the preference takes effect")
        -- SL6-4: Ranks toggle hides only its own tooltip on OnLeave and OnHide.
        Expect(tooltip.shown and GameTooltip:IsOwned(toggle), "ranks toggle OnEnter did not own tooltip")
        Expect(toggle.scripts.OnHide ~= nil, "ranks toggle is missing OnHide tooltip cleanup")
        if toggle.scripts.OnHide then toggle.scripts.OnHide(toggle) end
        Expect(not tooltip.shown and not GameTooltip:IsOwned(toggle), "hiding ranks toggle retained its own tooltip")
        local foreign = {}
        GameTooltip:SetOwner(foreign); GameTooltip:Show()
        toggle.scripts.OnLeave(toggle)
        Expect(tooltip.shown and GameTooltip:IsOwned(foreign), "ranks toggle OnLeave hid a foreign tooltip")
        if toggle.scripts.OnHide then toggle.scripts.OnHide(toggle) end
        Expect(tooltip.shown and GameTooltip:IsOwned(foreign), "ranks toggle OnHide hid a foreign tooltip")
        toggle.scripts.OnEnter(toggle)
        toggle.scripts.OnLeave(toggle)
        Expect(not tooltip.shown and not GameTooltip:IsOwned(toggle), "ranks toggle OnLeave did not hide its own tooltip")

        Click()
        Expect(refreshes == 0 and entries == 1 and rowOwner == "native",
            "the Suite footer rebuilt native spell rows during its click")
        Expect(writes == 1 and active[toggle] == true, "the Suite footer did not save and paint the rank preference")
        clickPhase = "native"
        book:UpdateDisplayedSpells()
        clickPhase = nil
        Expect(entries == 3 and refreshes == 1 and rowOwner == "native",
            "a native category change did not create the lower-rank rows from the preference")

        Click()
        Expect(writes == 2 and refreshes == 1 and entries == 3 and active[toggle] == false,
            "the Suite footer did not save the hide-ranks preference separately from the list")
        clickPhase = "native"
        book:UpdateDisplayedSpells()
        Expect(entries == 1 and rowOwner == "native", "the next native category change did not hide the lower ranks")
        rankOption:Pick()
        clickPhase = nil
        Expect(writes == 3 and entries == 3 and refreshes == 3 and active[toggle] == true and rowOwner == "native",
            "the native checkbox did not immediately update visible rows and synchronize the footer")
        cvars.ShowAllSpellRanks = "0"
        Click()
        Expect(writes == 4 and GetCVarBool("ShowAllSpellRanks") and active[toggle] == true and refreshes == 3,
            "the next click used stale selection state")

        locked = true
        Click()
        locked = false
        searchResults = true
        Click()
        searchResults = false
        Click("RightButton")
        Click("LeftButton", true)
        Expect(writes == 4 and refreshes == 3 and active[toggle] == true and toggle.scripts.OnClick == clickHandler,
            "combat, search results, or a non-left-up click changed the rank preference")
        NS.PlayerSpellsSkin.Disable(spells, "ranks")
        Expect(toggle.shown == false, "disabling the spellbook skin left the ranks toggle visible")
    end
    -- Rogues and warriors have no ranks; Blizzard's menu omits the option too.
    class = "ROGUE"
    created = {}
    Load("PlayerSpells.lua")
    local rogue = Book()
    NS.PlayerSpellsSkin.Apply(rogue, "ranks")
    local rogueToggle = false
    for _, frame in ipairs(created) do rogueToggle = rogueToggle or (frame.Text and frame.Text.text == "Show All Spell Ranks") end
    Expect(not rogueToggle, "a rogue spellbook gained a ranks toggle")
    NS.PlayerSpellsSkin.Disable(rogue, "ranks")
    CreateFrame, NS.Client.isForever, NS.Client.IsGamepadUI = create, forever, gamepad
    GetCVarBool, SetCVar, UnitClass, SHOW_ALL_SPELL_RANKS = saved[1], saved[2], saved[3], saved[4]
    GameTooltip, GameTooltip_SetTitle, GameTooltip_AddNormalLine, GameTooltip_Hide = saved[5], saved[6], saved[7], saved[8]
    NS.ControlSkin.Refresh, issecurevariable, MenuInputContext = saved[9], saved[10], saved[11]
end)

Section("prepared Forever spells window combat artwork", function()
    local oldClient, oldCosmetics, oldGetSurface = NS.Client, NS.Cosmetics, NS.Registry.GetSurface
    local oldLockdown, oldUnitClass = InCombatLockdown, UnitClass
    NS.Client = { isForever = true, IsGamepadUI = function() return false end }
    InCombatLockdown = function() return locked end
    -- A warrior's book has no ranks checkbox: this section is about artwork.
    UnitClass = function() return "Warrior", "WARRIOR" end
    assert(loadfile(skin .. "../MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite_Skin", NS)
    Load("PlayerSpells.lua")
    local writes = 0
    local function Art()
        return { alpha = 1, GetAlpha = function(self) return self.alpha end,
            SetAlpha = function(self, value) self.alpha = value; writes = writes + 1 end }
    end
    local spells, book, talents = Frame("PlayerSpellsFrame"), Frame(nil), Frame(nil)
    spells.SpellBookFrame, spells.TalentsFrame = book, talents
    spells.shown, book.shown, talents.shown = false, true, false
    for _, frame in ipairs({ spells, book, talents }) do
        function frame:IsShown() return self.shown end
        function frame:IsProtected() return true, false end
    end
    function spells:HookScript(_, callback) self.onShow = callback end
    book.BookBGHalved, book.BookBGLeft = Art(), Art()
    talents.ClassBackground, talents.BackgroundBorder = Art(), Art()
    local shell = { fill = { IsShown = function() return true end } }
    NS.Registry.GetSurface = function(target)
        if (target == book or target == talents) and target.surfaceSpec then return shell end
    end
    local previousAdapters, previousDB, previousSpells = NS.Adapters, NS.DB, PlayerSpellsFrame
    local previousEvents, previousAddOns = EventUtil, C_AddOns
    local continuation, loads = nil, 0
    PlayerSpellsFrame, NS.DB, book.shown = nil, { enabled = true, skins = {} }, false
    spells.Bg = Art()
    NS.Client.HasAddOn = function(addon) return addon == "Blizzard_PlayerSpells" end
    NS.Client.IsAddOnLoaded = function() return PlayerSpellsFrame ~= nil end
    EventUtil = { ContinueOnAddOnLoaded = function(addon, callback)
        assert(addon == "Blizzard_PlayerSpells" and not continuation)
        continuation = callback
    end }
    C_AddOns = { LoadAddOn = function(addon)
        assert(not locked and addon == "Blizzard_PlayerSpells" and loads == 0)
        loads, PlayerSpellsFrame = loads + 1, spells
        continuation()
    end }
    local originalTrackTree = NS.Checkmarks.TrackControlTree
    NS.Checkmarks.TrackControlTree = function() end
    Load("Blizzard.lua")
    local adapters = NS.Adapters
    assert(not adapters.Apply("playerSpells") and loads == 0, "native addon loaded inside the login pass")
    if adapters.PrepareCombatWindows then adapters.PrepareCombatWindows() end
    Expect(loads == 1 and not spells.shown and not book.shown and not talents.shown
        and spells.surfaceSpec and book.surfaceSpec and talents.surfaceSpec and spells.Bg.alpha == 0
        and talents.ClassBackground.alpha == 0 and talents.BackgroundBorder.alpha == 0,
        "hidden native shells or the Forever talent backdrop were not prepared before the first fight")
    local prepared = NS.PlayerSpellsSkin.states[spells] ~= nil
    PlayerSpellsFrame, NS.DB, NS.Adapters = previousSpells, previousDB, previousAdapters
    EventUtil, C_AddOns, NS.Checkmarks.TrackControlTree = previousEvents, previousAddOns, originalTrackTree
    if not prepared then return end

    book.BookBGHalved.alpha = 1
    book.BookBGLeft.alpha = 1
    function book.BookBGLeft:IsProtected() return true, true end
    spells.shown, book.shown, locked = true, true, true
    local attaches = counters.attach
    NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    Expect(book.BookBGHalved.alpha == 1, "spell-data update traversed prepared chrome")
    spells.onShow(spells)
    Expect(book.BookBGHalved.alpha == 0 and book.BookBGLeft.alpha == 1,
        "combat reopening did not repair safe spellbook artwork or touched a protected region")
    local painted = writes
    spells.onShow(spells)
    Expect(writes == painted, "unchanged combat artwork performed another write")
    talents.ClassBackground.alpha = 1
    book.shown, talents.shown = false, true
    local applyButton, applyPasses = NS.ControlSkin.ApplyButton, 0
    talents.ApplyButton = Frame(nil)
    NS.ControlSkin.ApplyButton = function()
        applyPasses = applyPasses + 1
        return {}
    end
    NS.PlayerSpellsSkin:OnFrameTabSet(spells)
    NS.PlayerSpellsSkin:OnFrameTabSet(spells)
    NS.ControlSkin.ApplyButton = applyButton
    Expect(talents.ClassBackground.alpha == 0 and counters.attach == attaches,
        "combat tab selection did not repair the prepared artwork without reattaching")
    Expect(applyPasses == 1, "unchanged combat talent controls repainted or stayed native")

    local hides = 0
    local function NativeArt()
        return { shown = true, IsShown = function(self) return self.shown end, Show = function(self) self.shown = true end,
            Hide = function(self) self.shown, hides = false, hides + 1 end }
    end
    local header, row, button = Frame(nil), Frame(nil), Frame(nil)
    header.Backplate, header.Border, header.Text = NativeArt(), NativeArt(), Text(0.4, 0.2, 0.1)
    row.Backplate, row.Button = NativeArt(), button
    row.TextContainer = { Name = Text(0.4, 0.2, 0.1), SubName = Text(0.4, 0.2, 0.1) }
    button.Border = NativeArt()
    function button:IsProtected() return true, true end
    local displayed = { header, row }
    local pageReads = 0
    book.PagedSpellsFrame = { GetFrames = function() pageReads = pageReads + 1; return displayed end }
    book.shown, talents.shown = true, false
    NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    Expect(not (header.Backplate.shown or header.Border.shown or row.Backplate.shown),
        "pooled spellbook rows or header kept their native combat art")
    Expect(row.TextContainer.Name.color[1] == NS.Theme.GetColor("text")
        and row.TextContainer.SubName.color[1] == NS.Theme.GetColor("muted"),
        "pooled spell labels waited until combat ended")
    Expect(not button.surfaceSpec and not button.Border.shown,
        "spellbook combat paint touched the protected cast button or missed its safe border")
    local hidden = hides
    NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    Expect(hides == hidden, "unchanged spellbook rows hid their art again")
    local visiblePageReads = pageReads
    function book:IsVisible() return false end
    NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    Expect(pageReads == visiblePageReads, "hidden spellbook rows were visited during combat")

    locked = false
    NS.PlayerSpellsSkin.Disable(spells, "prepared-spells")
    spells.shown, book.shown, talents.shown = false, false, false
    NS.ControlSkin.ApplyButton = function()
        applyPasses = applyPasses + 1
        return {}
    end
    NS.PlayerSpellsSkin.Apply(spells, "prepared-spells")
    spells.shown, talents.shown, locked = true, true, true
    NS.PlayerSpellsSkin:OnFrameTabSet(spells)
    Expect(applyPasses == 2, "re-enabled talent controls retained stale skin ownership")
    NS.ControlSkin.ApplyButton = applyButton
    locked = false
    NS.PlayerSpellsSkin.Disable(spells, "prepared-spells")
    local oldSpells, oldDB = PlayerSpellsFrame, NS.DB
    local cold = Frame("PlayerSpellsFrame")
    cold.TalentsFrame, cold.Bg = Frame(nil), Art()
    cold.NineSlice = Frame(nil)
    cold.NineSlice.TopEdge = Art()
    cold.TitleContainer = { TitleText = Text(0.4, 0.2, 0.1) }
    function cold:IsProtected() return true, false end
    function cold:IsShown() return true end
    function cold.TalentsFrame:IsShown() return true end
    function cold:HookScript() end
    PlayerSpellsFrame, NS.DB, locked = cold, { enabled = true, skins = {} }, true
    NS.PlayerSpellsSkin.AttachWindowControls(cold, "prepared-spells")
    Expect(cold.TalentsFrame.surfaceSpec and not cold.surfaceSpec
        and cold.Bg.alpha == 1 and cold.NineSlice.TopEdge.alpha == 1
        and cold.TitleContainer.TitleText.color[1] == NS.Theme.GetColor("title"),
        "cold protected talent root lost its shell, safe title styling or protection")
    locked = false
    NS.PlayerSpellsSkin.Disable(cold, "prepared-spells")

    local oldEvents, oldGate, oldApplyButton = EventRegistry, NS.CombatGate, NS.ControlSkin.ApplyButton
    local function ColdBook(forever)
        NS.Client.isForever = forever
        local root, spellBook, talentPage = Frame("PlayerSpellsFrame"), Frame(nil), Frame(nil)
        root.SpellBookFrame, root.TalentsFrame = spellBook, talentPage
        spellBook.shown, talentPage.shown = true, false
        spellBook.BookBGLeft, talentPage.Background, root.Bg = Art(), Art(), Art()
        for _, frame in ipairs({ root, spellBook, talentPage }) do
            function frame:IsShown() return self.shown == true end
            function frame:IsProtected() return true, self.explicit == true end
            function frame:CreateTexture()
                assert(not locked, "cold combat path wrote to a protected container")
                return {}
            end
        end
        function root:HookScript(event, callback)
            assert(event == "OnShow" and not self.onShow, "cold root hooked twice")
            self.onShow = callback
        end

        local function SpellRow()
            local item, cast = Frame(nil), Frame(nil)
            item.Button, item.TextContainer = cast, { Name = Text(0.4, 0.2, 0.1) }
            cast.Border = NativeArt()
            function cast:IsProtected() return true, true end
            return item
        end
        local rows = { SpellRow() }
        spellBook.PagedSpellsFrame = { GetFrames = function() return rows end }
        talentPage.ApplyButton = Frame(nil)
        local applied, callbacks, jobs, registrations = 0, {}, {}, 0
        NS.ControlSkin.ApplyButton = function(frame)
            assert(frame == talentPage.ApplyButton, "combat path painted an unexpected control")
            applied = applied + 1
            return {}
        end
        EventRegistry = {
            RegisterCallback = function(_, event, callback, owner)
                assert(not callbacks[event], "native event registered twice")
                callbacks[event] = { callback, owner }
                registrations = registrations + 1
            end,
            UnregisterCallback = function(_, event) callbacks[event] = nil end,
        }
        NS.CombatGate = {
            RunOrDefer = function(key, callback) jobs[key] = callback end,
            IsPending = function(key) return jobs[key] ~= nil end,
            Cancel = function(key) jobs[key] = nil end,
        }
        local function Fire(event, ...)
            local registration = assert(callbacks[event], "cold native event was not registered")
            registration[1](registration[2], ...)
        end

        PlayerSpellsFrame, locked = root, true
        NS.PlayerSpellsSkin.Apply(root, "cold-spells")
        assert(root.onShow and next(callbacks) == nil, "hidden first open registered visual callbacks")
        root.shown = true
        root.onShow(root)
        Expect(registrations == 2 and rows[1].surfaceSpec
            and rows[1].TextContainer.Name.color[1] == NS.Theme.GetColor("text"),
            "first combat spellbook did not activate and paint safe rows")
        Expect(not root.surfaceSpec and not spellBook.surfaceSpec and not rows[1].Button.surfaceSpec
            and root.Bg.alpha == 1 and spellBook.BookBGLeft.alpha == 1 and root.childReads == 0,
            "cold combat altered a protected shell, cast button or native artwork without a replacement")

        rows[1] = SpellRow()
        Fire("PlayerSpellsFrame.SpellBookFrame.DisplayedSpellsChanged")
        Expect(rows[1].surfaceSpec and not rows[1].Button.Border.shown and not rows[1].Button.surfaceSpec,
            "recycled cold spell row did not repaint its safe decoration")
        spellBook.shown, talentPage.shown = false, true
        Fire("PlayerSpellsFrame.TabSet", root)
        Fire("PlayerSpellsFrame.TabSet", root)
        Expect(applied == 1 and not talentPage.surfaceSpec and talentPage.Background.alpha == 1
            and talentPage.childReads == 0,
            "cold talent page did not paint only its safe controls")

        locked = false
        if forever then
            root.explicit = true
            assert(jobs["playerSpells:apply"])()
            Expect(not root.surfaceSpec and NS.PlayerSpellsSkin.callbacksRegistered,
                "a refused full upgrade dropped the safe lane")
            spellBook.shown, talentPage.shown = true, false
            rows[1] = SpellRow()
            Fire("PlayerSpellsFrame.SpellBookFrame.DisplayedSpellsChanged")
            Expect(rows[1].surfaceSpec, "a refused full upgrade froze safe row updates")
            root.explicit = false
        end
        assert(jobs["playerSpells:apply"])()
        Expect(root.surfaceSpec and spellBook.surfaceSpec and talentPage.surfaceSpec
            and registrations == 2 and not rows[1].Button.surfaceSpec,
            "combat exit did not upgrade the same skin state without duplicate callbacks")
        NS.PlayerSpellsSkin.Disable(root, "cold-spells")
        Expect(next(callbacks) == nil, "disabling the adapter retained native callbacks")
    end
    ColdBook(false)
    ColdBook(true)
    EventRegistry, NS.CombatGate, NS.ControlSkin.ApplyButton = oldEvents, oldGate, oldApplyButton
    PlayerSpellsFrame, NS.DB = oldSpells, oldDB
    NS.Client, NS.Cosmetics, NS.Registry.GetSurface = oldClient, oldCosmetics, oldGetSurface
    InCombatLockdown, UnitClass = oldLockdown, oldUnitClass
end)

Section("edit mode and game menu pools", function()
    Load("EditMode.lua")
    Load("GameMenu.lua")
    local acquires = 0
    local function Pool(active)
        return {
            Acquire = function() acquires = acquires + 1; return Frame(nil) end,
            Release = function() end,
            GetNumActive = function() return #active end,
            IsActive = function(_, object)
                for _, button in ipairs(active) do
                    if button == object then return true end
                end
                return false
            end,
            EnumerateActive = function()
                local index = 0
                return function()
                    index = index + 1
                    return active[index]
                end
            end,
        }
    end
    local settings = { Frame(nil) }
    local dialog = Frame("EditModeSystemSettingsDialog")
    function dialog:UpdateDialog() end
    local system, otherSystem = Frame("PlayerFrame"), Frame("TargetFrame")
    dialog.attachedToSystem = system
    local settingPool = Pool(settings)
    dialog.pools = {
        GetPool = function() return settingPool end,
        EnumerateActiveByTemplate = function(_, template)
            if template ~= "EditModeSettingDropdownTemplate" then return function() end end
            return settingPool.EnumerateActive()
        end,
    }
    _G.EditModeSystemSettingsDialog = dialog
    local manager = Frame("EditModeManagerFrame")
    function manager:SetHasActiveChanges() end
    local gridCheck = Frame(nil)
    gridCheck.Button = Frame(nil)
    function gridCheck:SetControlChecked(checked) self.checked = checked end
    manager.ShowGridCheckButton = gridCheck
    NS.EditModeSkin.Apply(manager, "edit")
    Expect(acquires == 0, "Edit Mode acquired Blizzard pool frames from addon code")
    Expect(settings[1].surfaceSpec ~= nil, "an active Edit Mode setting was not skinned")
    settings[2] = Frame(nil)
    dialog:UpdateDialog(system)
    Expect(settings[2].surfaceSpec ~= nil, "settings Blizzard acquired later were not skinned")
    -- UpdateSystems calls UpdateDialog for every system; only the attached
    -- one changes the dialog. A slider step re-acquires skinned frames.
    local attaches = counters.attach
    settings[3] = Frame(nil)
    dialog:UpdateDialog(otherSystem)
    Expect(counters.attach == attaches and settings[3].surfaceSpec == nil,
        "UpdateDialog for another system skinned the settings dialog")
    dialog:UpdateDialog(system)
    Expect(counters.attach == attaches + 1 and settings[3].surfaceSpec ~= nil,
        "UpdateDialog skinned setting frames again that were already skinned")
    -- Blizzard's setter runs our repaint inside its own call: a raising
    -- repaint is reported and Blizzard's change goes on.
    local checkApply = NS.ControlSkin.ApplyButton
    NS.ControlSkin.ApplyButton = function() error("contract: edit mode check raised") end
    local before = #reported
    local checked = pcall(gridCheck.SetControlChecked, gridCheck, true)
    NS.ControlSkin.ApplyButton = checkApply
    Expect(checked and gridCheck.checked == true and #reported == before + 1,
        "a raising Edit Mode check repaint escaped into Blizzard's setter")
    NS.EditModeSkin.Disable(manager, "edit")
    _G.EditModeSystemSettingsDialog = nil

    acquires = 0
    local skinned = {}
    local skinnedInset = {}
    local pending = {}
    local priorTimer = C_Timer
    C_Timer = { After = function(_, callback) pending[#pending + 1] = callback end }
    NS.ControlSkin.ApplyThreeSliceButton = function(button, _, spec)
        skinned[button] = (skinned[button] or 0) + 1
        skinnedInset[button] = spec.inset
        return {}
    end
    local panelSkinned = {}
    local panelInset = {}
    local priorApplyButton = NS.ControlSkin.ApplyButton
    NS.ControlSkin.ApplyButton = function(button, _, spec)
        panelSkinned[button] = true
        panelInset[button] = spec.inset
        return {}
    end
    local buttons = { Frame(nil) }
    buttons[1].GetObjectType = function() return "Button" end
    buttons[1].Left, buttons[1].Center, buttons[1].Right = {}, {}, {}
    local menu = Frame("GameMenuFrame")
    menu.shown = true
    function menu:IsShown() return self.shown end
    menu.children[1] = buttons[1]
    menu.buttonPool = Pool(buttons)
    function menu:InitButtons() end
    local header = Text(1, 0.82, 0)
    menu.Header = { Text = header }
    NS.GameMenuSkin.Apply(menu, "menu")
    Expect(skinned[buttons[1]] == 1, "the Game Menu initial pass skinned a pooled button twice")
    Expect(acquires == 0, "the Game Menu acquired Blizzard pool frames from addon code")
    buttons[2] = Frame(nil)
    local direct = Frame(nil)
    function direct:GetObjectType() return "Button" end
    direct.Left, direct.Center, direct.Right = {}, {}, {}
    menu.children[2] = direct
    menu:InitButtons()
    Expect(skinned[buttons[1]] == 2, "the Game Menu rebuild skinned a pooled button twice")
    Expect(skinned[buttons[1]] and skinned[buttons[2]],
        "Game Menu buttons Blizzard acquired were not skinned")
    Expect(skinned[direct], "a direct Game Menu button added after the first pass was not skinned")
    menu:InitButtons()
    menu:InitButtons()
    Expect(#pending == 1, "Game Menu rebuilds did not coalesce their late direct-button pass")
    local late = Frame(nil)
    function late:GetObjectType() return "Button" end
    late.Left, late.Center, late.Right = {}, {}, {}
    menu.children[3] = late
    local msuf = Frame(nil)
    function msuf:GetObjectType() return "Button" end
    menu.MSUF, menu.children[4] = msuf, msuf
    local msufThree = Frame(nil)
    function msufThree:GetObjectType() return "Button" end
    msufThree.Left, msufThree.Center, msufThree.Right = {}, {}, {}
    Expect(#pending == 1, "Game Menu did not schedule a late direct-button pass")
    local poolApplies = skinned[buttons[1]]
    pending[1]()
    Expect(skinned[buttons[1]] == poolApplies, "the Game Menu late pass re-skinned active pooled buttons")
    Expect(skinned[late] and panelSkinned[msuf],
        "Game Menu buttons added after InitButtons did not receive the Suite skin")
    Expect(skinnedInset[buttons[1]] == 0 and skinnedInset[late] == 0,
        "the Game Menu pool or direct buttons lost their shared full-width bounds")
    -- Compare the painted border on both buttons, not a border to a raw frame.
    local function BorderMatchesMacros(inset)
        return type(inset) == "number" and inset == skinnedInset[buttons[1]]
    end
    Expect(BorderMatchesMacros(panelInset[msuf]),
        "the MSUF fallback button border does not align with Macros")
    menu.MSUF, menu.children[4] = msufThree, msufThree
    menu:InitButtons()
    Expect(BorderMatchesMacros(skinnedInset[msufThree]),
        "the MSUF three-slice button border does not align with Macros")
    for _, stop in ipairs({ "hidden", "disabled" }) do
        menu:InitButtons()
        local reads = menu.childReads
        if stop == "hidden" then menu.shown = false end
        if stop == "combat" then locked = true end
        if stop == "disabled" then NS.GameMenuSkin.Disable(menu, "menu") end
        Expect(pending[#pending] == pending[1], "Game Menu rebuild allocated another late-pass callback")
        pending[#pending]()
        Expect(menu.childReads == reads, "Game Menu late pass still ran while " .. stop)
        menu.shown, locked = true, false
    end
    NS.GameMenuSkin.Apply(menu, "menu")
    menu:InitButtons()
    local resumedReads = menu.childReads
    pending[#pending]()
    Expect(menu.childReads == resumedReads + 1,
        "Game Menu late pass did not resume after an inactive or combat callback")
    C_Timer = priorTimer
    NS.ControlSkin.ApplyButton = priorApplyButton
    -- The native title color comes back only while the theme's is shown.
    header:SetTextColor(0.5, 0.5, 0.5)
    NS.GameMenuSkin.Disable(menu, "menu")
    Expect(Near(header.color[1], 0.5) and Near(header.color[2], 0.5),
        "disabling the Game Menu skin overwrote a header color Blizzard had set")
    NS.GameMenuSkin.Apply(menu, "menu")
    NS.GameMenuSkin.Disable(menu, "menu")
    Expect(Near(header.color[1], 0.5), "the Game Menu header did not get its native color back")
end)

Section("cooldown viewer acquire hooks", function()
    local specs, applies = {}, 0
    local qualityReads = 0
    NS.IconSkin.Apply = function(_, _, spec)
        applies = applies + 1
        specs[spec] = true
        -- The viewer overlay is white frame art: no quality colour to read.
        if spec.nativeQuality ~= false then qualityReads = qualityReads + 1 end
        return {}
    end
    local names = {
        { "BuffBarCooldownViewer", "BuffBarCooldownViewerMixin" },
        { "BuffIconCooldownViewer", "BuffIconCooldownViewerMixin" },
        { "EssentialCooldownViewer", "EssentialCooldownViewerMixin" },
        { "UtilityCooldownViewer", "UtilityCooldownViewerMixin" },
    }
    local viewers = {}
    for index, pair in ipairs(names) do
        local mixin = {}
        function mixin:OnAcquireItemFrame() end
        function mixin:RefreshLayout()
            self.active = {}
            for _, item in ipairs(self.pending) do
                self.active[#self.active + 1] = item
                self:OnAcquireItemFrame(item)
            end
        end
        function mixin:OnShow() end
        _G[pair[2]] = mixin
        local viewer = Frame(pair[1])
        for key, method in pairs(mixin) do viewer[key] = method end
        viewer.active, viewer.pending = {}, {}
        viewer.itemFramePool = {
            EnumerateActive = function()
                local position = 0
                return function()
                    position = position + 1
                    return viewer.active[position]
                end, nil, nil
            end,
        }
        _G[pair[1]] = viewer
        viewers[index] = viewer
    end
    local function IconItem()
        local overlay = {}
        function overlay:GetObjectType() return "Texture" end
        function overlay:GetName() return nil end
        function overlay:GetAtlas() return "UI-HUD-CoolDownManager-IconOverlay" end
        local item = Frame(nil)
        item.Icon = {}
        function item:GetRegions() return overlay end
        return item
    end
    NS.SemanticHUD.Apply("viewers")
    local essential = viewers[3]
    for index = 1, 8 do essential.pending[index] = IconItem() end
    applies = 0
    essential:RefreshLayout()
    Expect(applies == 8, ("a cooldown layout of 8 items took %d icon passes"):format(applies))
    Expect(qualityReads == 0, "cooldown icons took their border colour from the white viewer overlay")
    local count = 0
    for _ in pairs(specs) do count = count + 1 end
    Expect(count == 1, "each cooldown icon pass built its own icon spec")
    -- RefreshLayout acquires the items in a loop: a raising item is reported
    -- and the loop goes on.
    local raisingItem = essential.pending[3]
    NS.IconSkin.Apply = function(button)
        if button == raisingItem then error("contract: cooldown icon raised") end
        applies = applies + 1
        return {}
    end
    applies = 0
    local before = #reported
    local ok = pcall(essential.RefreshLayout, essential)
    Expect(ok and #essential.active == 8 and applies == 7 and #reported == before + 1,
        "a raising cooldown icon stopped Blizzard's RefreshLayout or was not reported")
    -- SL6-1: Secret GetObjectType/GetName/GetAtlas on cooldown regions must never
    -- be compared or mistaken for the anonymous IconOverlay.
    do
        local prevSecret = issecretvalue
        local secretAtlas = "UI-HUD-CoolDownManager-IconOverlay"
        local secretName = "SecretOverlay"
        local secretKind = "Texture"
        local secretRegion = {}
        local secretSet = { [secretRegion] = true }
        local secretAtlasMode, secretNameMode, secretKindMode = false, false, false
        issecretvalue = function(v)
            if secretSet[v] then return true end
            if secretAtlasMode and v == secretAtlas then return true end
            if secretNameMode and v == secretName then return true end
            if secretKindMode and v == secretKind then return true end
            return false
        end
        local overlayWithSecretAtlas = {
            GetObjectType = function() return "Texture" end,
            GetName = function() return nil end,
            GetAtlas = function() return secretAtlas end,
        }
        local overlayWithSecretName = {
            GetObjectType = function() return "Texture" end,
            GetName = function() return secretName end,
            GetAtlas = function() return "UI-HUD-CoolDownManager-IconOverlay" end,
        }
        local overlayWithSecretKind = {
            GetObjectType = function() return secretKind end,
            GetName = function() return nil end,
            GetAtlas = function() return "UI-HUD-CoolDownManager-IconOverlay" end,
        }
        NS.IconSkin.Apply = function() applies = applies + 1; return {} end
        local itemA, itemB, itemC = Frame(nil), Frame(nil), Frame(nil)
        itemA.Icon, itemB.Icon, itemC.Icon = {}, {}, {}
        function itemA:GetRegions() return secretRegion, overlayWithSecretAtlas end
        function itemB:GetRegions() return overlayWithSecretName end
        function itemC:GetRegions() return overlayWithSecretKind end
        applies = 0
        secretAtlasMode = true
        essential.pending = { itemA }
        essential:RefreshLayout()
        secretAtlasMode = false
        Expect(applies == 0, "SemanticHUD matched a cooldown overlay with a secret atlas")
        secretNameMode = true
        essential.pending = { itemB }
        essential:RefreshLayout()
        secretNameMode = false
        Expect(applies == 0, "SemanticHUD treated a secret-named cooldown overlay as anonymous")
        secretKindMode = true
        essential.pending = { itemC }
        essential:RefreshLayout()
        secretKindMode = false
        Expect(applies == 0, "SemanticHUD matched a cooldown overlay with a secret object type")
        issecretvalue = prevSecret
    end
    NS.SemanticHUD.Disable("viewers")
    for _, pair in ipairs(names) do _G[pair[1]], _G[pair[2]] = nil, nil end
end)

Section("chat color flag", function()
    Load("ChatFrames.lua")
    ChatTypeInfo = {
        SYSTEM = { r = 1, g = 1, b = 0 },
        MONSTER_SAY = { r = 1, g = 1, b = 0.6 },
        MONSTER_PARTY = { r = 0.6, g = 0.6, b = 1 },
    }
    local raiseOnce = true
    function ChangeChatColor(chatType, r, g, b)
        if raiseOnce then
            raiseOnce = false
            error("contract: ChangeChatColor raised")
        end
        local info = ChatTypeInfo[chatType]
        info.r, info.g, info.b = r, g, b
    end
    function FCFTab_UpdateColors() end
    local nativeTabColors, originalDock = FCFTab_UpdateColors, GENERAL_CHAT_DOCK
    GENERAL_CHAT_DOCK = {}
    -- Blizzard_ChatFrameBase loads at startup: the dock and CHAT_FRAMES exist.
    GeneralDockManager, CHAT_FRAMES = Frame("GeneralDockManager"), {}
    local chatFrame = Frame("ChatFrame1")
    local tab = Frame("ChatFrame1Tab")
    tab.Text = Text(1, 0.82, 0)
    _G.ChatFrame1, _G.ChatFrame1Tab = chatFrame, tab
    local before = #reported
    local ok = pcall(NS.ChatFramesSkin.Apply, chatFrame, "chat")
    Expect(ok and #reported == before + 1, "a raising chat color change escaped the skin")
    -- The player picks a new system color: it is theirs from now on. A
    -- theme change does not paint over it and a disable does not reset it,
    -- which only holds while the hook still observes changes.
    ChangeChatColor("SYSTEM", 0.2, 0.3, 0.4)
    NS.ChatFramesSkin:OnThemeChanged("color", "blizzardYellow")
    Expect(ChatTypeInfo.SYSTEM.r == 0.2 and ChatTypeInfo.SYSTEM.b == 0.4,
        "a failed color change left later chat color changes ignored")
    -- The Suite observes the dock after Blizzard finished its native tab updates.
    local raisingTab = Frame("ChatFrame2Tab")
    function raisingTab:GetName() error("contract: chat tab raised") end
    GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES = { { Tab = raisingTab }, chatFrame }
    GENERAL_CHAT_DOCK.selected = chatFrame
    tab.Text:SetTextColor(1, 0.82, 0)
    before = #reported
    ok = pcall(MSUFSuite.ChatState.Report, "layout")
    Expect(ok and #reported == before + 1, "a raising chat tab repaint escaped the layout notification")
    Expect(FCFTab_UpdateColors == nativeTabColors, "chat skin hooked Blizzard's native tab color update")
    Expect(Near(tab.Text.color[1], 1) and Near(tab.Text.color[2], 1), "a failed tab prevented the next tab from being themed")
    -- A tab color Blizzard set near ours is Blizzard's: disable keeps it.
    tab.Text:SetTextColor(0.99, 0.99, 0.99)
    NS.ChatFramesSkin.Disable(nil, "chat")
    Expect(Near(tab.Text.color[2], 0.99), "disable overwrote a chat tab color Blizzard had set")
    Expect(ChatTypeInfo.SYSTEM.r == 0.2, "disable reset the system color the player picked")
    ChatTypeInfo, ChangeChatColor, FCFTab_UpdateColors = nil, nil, nil
    GENERAL_CHAT_DOCK = originalDock
    GeneralDockManager, CHAT_FRAMES = nil, nil
    _G.ChatFrame1, _G.ChatFrame1Tab = nil, nil
end)

Section("damage meter rows", function()
    NS.ScrollMotion, NS.ResultMotion = { ReleaseOwner = function() end }, { ReleaseOwner = function() end }
    Load("DamageMeter.lua")
    NS.DB = { hud = { damageMeterRows = true, damageMeterDetails = true, damageMeterWindows = true } }
    local box = RowBox()
    box.viewReady = false
    function box:HasView() return self.viewReady end
    function box:ForEachFrame(callback)
        assert(self.viewReady, "ForEachFrame reached an uninitialized Blizzard view")
        for _, row in ipairs(self.rows) do callback(row) end
    end
    local window = Frame("DamageMeterSessionWindow1")
    window.MinimizeContainer = { ScrollBox = box }
    window.MinimizeButton = Frame(nil)
    function window:SetMinimized(minimized) self.minimized = minimized end
    local meter = Frame("DamageMeter")
    function meter:ForEachSessionWindow(callback) callback(window) end
    local ok = pcall(NS.DamageMeterSkin.Apply, meter, "meter")
    Expect(ok, "the damage meter walked a ScrollBox before Blizzard built its view")
    local row = Frame(nil)
    row.StatusBar = Frame(nil)
    box:Initialize(row)
    Expect(row.StatusBar.surfaceSpec ~= nil, "an initialized damage meter row was not skinned")
    local syncVisual = NS.WindowActionSkin.SyncNativeVisual
    NS.WindowActionSkin.SyncNativeVisual = function() error("contract: minimize repaint raised") end
    local before = #reported
    local minimized = pcall(window.SetMinimized, window, true)
    NS.WindowActionSkin.SyncNativeVisual = syncVisual
    Expect(minimized and window.minimized == true and #reported == before + 1,
        "a raising minimize repaint escaped into Blizzard's SetMinimized")
    NS.DamageMeterSkin.Disable(nil, "meter")
    Expect(next(box.callbacks) == nil, "the damage meter row callback survived disable")
    NS.DB = nil
end)

-- Session windows the player opens after the skin applied come from
-- DamageMeter:SetupSessionWindow (Blizzard_DamageMeter/DamageMeter.lua:284),
-- which creates the window on first use.
Section("damage meter windows opened later", function()
    Load("DamageMeter.lua")
    NS.DB = { hud = { damageMeterRows = true, damageMeterDetails = true, damageMeterWindows = true } }
    local windows = {}
    local meter = Frame("DamageMeter")
    function meter:ForEachSessionWindow(callback)
        for _, window in ipairs(windows) do callback(window) end
    end
    function meter:SetupSessionWindow(index, windowData)
        if windowData.sessionWindow then return end
        local window = Frame("DamageMeterSessionWindow" .. index)
        window.MinimizeContainer = { ScrollBox = RowBox() }
        window.MinimizeButton = Frame(nil)
        function window:SetMinimized(minimized) self.minimized = minimized end
        windowData.sessionWindow = window
        windows[#windows + 1] = window
    end
    meter:SetupSessionWindow(1, {})
    Expect(NS.DamageMeterSkin.Apply(meter, "meter") and windows[1].surfaceSpec ~= nil,
        "the primary damage meter window was not skinned")
    local second = {}
    meter:SetupSessionWindow(2, second)
    Expect(second.sessionWindow.surfaceSpec ~= nil, "a damage meter window opened after the skin applied stayed unskinned")
    Expect(next(second.sessionWindow.MinimizeContainer.ScrollBox.callbacks) ~= nil,
        "the rows of a damage meter window opened later are not skinned")
    -- In combat the pass waits for the gate; one pass covers every window.
    local deferred = {}
    local runOrDefer = NS.CombatGate.RunOrDefer
    NS.CombatGate.RunOrDefer = function(key, callback) deferred[key] = callback; return false end
    locked = true
    local third = {}
    meter:SetupSessionWindow(3, third)
    locked = false
    NS.CombatGate.RunOrDefer = runOrDefer
    local pass = deferred["damageMeter:windows"]
    Expect(third.sessionWindow.surfaceSpec == nil and pass, "a damage meter window set up in combat was not deferred")
    if pass then pass() end
    Expect(third.sessionWindow.surfaceSpec ~= nil, "the deferred pass did not skin the window set up in combat")
    NS.DamageMeterSkin.Disable(nil, "meter")
    local fourth = {}
    meter:SetupSessionWindow(4, fourth)
    Expect(fourth.sessionWindow.surfaceSpec == nil, "a damage meter window set up after disable was skinned")
    NS.DB = nil
end)

-- A separate panel-level edge can be square or covered by the button.
-- Only the button should draw the active outline, using its own hover asset.
local function CheckNavigationSelection(button, panel, observer)
    local spec = button.lastSpec
    Expect(observer.parent == panel and observer.mouse == false and not observer.surfaceSpec,
        button.name .. " painted a second selection surface or intercepted input")
    Expect(spec.useControlShape and spec.activeEdge and spec.activeRole == "navigationActive",
        button.name .. " selection did not use the control's hover edge")
    Expect(button.surfaceActive == (panel.shown ~= false), button.name .. " missed initial selection")
    Expect(observer.scripts.OnShow and observer.scripts.OnHide, button.name .. " lost panel visibility changes")
end

-- The season popup prints black and dark red on parchment, which the dark card
-- replaces. Live has a reward line, 12.2 two journey lines (Blizzard_PVPUI.xml).
Section("major windows pvp season popup", function()
    Load("MajorWindows.lua")
    Load("MajorWindowsItems.lua")
    local function Popup(keys)
        local popup = Frame("NewSeasonPopup")
        popup.NewSeason = Text(0, 0, 0)
        for _, key in ipairs(keys) do popup[key] = Text(0.28, 0.02, 0.02) end
        function popup:HookScript(script, callback)
            assert(script == "OnShow" and not self.shown, "the season popup hook was installed twice")
            self.shown = callback
        end
        -- NewPvpSeasonMixin:OnShow creates the lines, then the post-hook runs.
        function popup:Show()
            self.SeasonDescriptions = self.SeasonDescriptions or { Text(0.28, 0.02, 0.02), Text(0.28, 0.02, 0.02) }
            self.shown(self)
        end
        return popup
    end
    local clients = {
        live = { "SeasonDescriptionHeader", "SeasonRewardText" },
        ["12.2"] = { "SeasonDescriptionHeader", "SeasonJourneyDescription", "SeasonJourneyRewardLabel" },
    }
    _G.PVPUIFrame, _G.PVPQueueFrame = Frame("PVPUIFrame"), Frame("PVPQueueFrame")
    for client, keys in pairs(clients) do
        local popup = Popup(keys)
        _G.PVPQueueFrame.NewSeasonPopup = popup
        NS.MajorWindows.Apply("popup")
        local roles = NS.MajorWindows.owners.popup.textColors.roles
        Expect(roles[popup.NewSeason] == "title", client .. " season popup kept its black title")
        for _, key in ipairs(keys) do
            Expect(roles[popup[key]] == "text", client .. " season popup kept dark ink on " .. key)
        end
        popup:Show()
        local lines = popup.SeasonDescriptions
        Expect(roles[lines[1]] == "text" and roles[lines[2]] == "text" and Near(lines[2].color[1], 1),
            client .. " season popup kept dark ink on the lines Blizzard adds on show")
        NS.MajorWindows.Apply("popup")
        NS.MajorWindows.Disable("popup")
        popup:Show()
        Expect(popup.NewSeason.color[1] == 0 and Near(lines[1].color[1], 0.28) and Near(popup[keys[2]].color[1], 0.28),
            client .. " season popup lost Blizzard's inks after disable")
    end
    _G.PVPUIFrame, _G.PVPQueueFrame = nil, nil
end)
Section("major windows pvp categories", function()
    Load("MajorWindows.lua")
    Load("MajorWindowsItems.lua")
    _G.PVPUIFrame = Frame("PVPUIFrame")
    local queue = Frame("PVPQueueFrame")
    for index = 1, 5 do queue["CategoryButton" .. index] = Frame("CategoryButton" .. index) end
    _G.PVPQueueFrame = queue
    _G.HonorFrame = Frame("HonorFrame")
    local bonus = Frame("BonusFrame")
    _G.HonorFrame.BonusFrame = bonus
    local bonusKeys = { "RandomBGButton", "RandomEpicBGButton", "Arena1Button", "BrawlButton", "BrawlButton2" }
    for _, key in ipairs(bonusKeys) do
        local button = Frame(key)
        bonus[key] = button
        button.NormalTexture = { alpha = key == "BrawlButton2" and 0.5 or 1 }
        function button.NormalTexture:GetAlpha() return self.alpha end
        function button.NormalTexture:SetAlpha(value) self.alpha = value end
    end
    _G.LFGListPVPStub = Frame("LFGListPVPStub")
    _G.TrainingGroundsFrame = Frame("TrainingGroundsFrame")
    -- 12.1.5 and Forever name the first Training Grounds button
    -- RandomTrainingGroundBGButton (Blizzard_PVPUI/Mainline/Blizzard_PVPUI.xml:1543).
    local trainingList = Frame("BonusTrainingGroundList")
    trainingList.RandomTrainingGroundBGButton = Frame("RandomTrainingGroundBGButton")
    trainingList.RandomTrainingGroundArenaButton = Frame("RandomTrainingGroundArenaButton")
    _G.TrainingGroundsFrame.BonusTrainingGroundList = trainingList
    local paintedPvP = {}
    local pvpApplyButton = NS.ControlSkin.ApplyButton
    local pvpDisable = NS.ControlSkin.Disable
    local pvpIsApplied = NS.ControlSkin.IsApplied
    -- Exercise the real fade path. HonorFrameBonusFrame_Update restores the BG
    -- and Brawl alphas, but only updates the title and reward for Arena1Button.
    local surface = { kind = "button" }
    local controls = setmetatable({
        Registry = { GetSurface = function() return surface end },
        Surface = {
            SkinOwnedButton = function(button, spec)
                button.lastSpec = spec
                return surface
            end,
            EnsureOwnedButtonHighlightLayer = function() end,
            SetVisible = function() end,
        },
    }, { __index = NS })
    assert(loadfile(skin .. "Rendering/ControlSkin.lua"))("MSUF_Suite_Skin", controls)
    NS.ControlSkin.ApplyButton = function(button, owner, spec)
        paintedPvP[button] = true
        if button.NormalTexture or button.name:match("^CategoryButton") then
            return controls.ControlSkin.ApplyButton(button, owner, spec)
        end
        return {}
    end
    NS.ControlSkin.IsApplied = controls.ControlSkin.IsApplied
    NS.ControlSkin.Disable = controls.ControlSkin.Disable
    local prevFadeDec = NS.Cosmetics.FadeDecoration
    NS.Cosmetics.FadeDecoration = function() return false end
    local prevDBNative = NS.DB
    NS.DB = { theme = { flatBlizzardButtons = false } }
    NS.MajorWindows.Apply("major")
    local indicators = NS.MajorWindows.indicators
    Expect(indicators[queue.CategoryButton1] ~= nil and indicators[queue.CategoryButton3] ~= nil
        and indicators[queue.CategoryButton4] ~= nil,
        "PvP categories after a missing panel lost their selection indicator")
    local quick, rated = queue.CategoryButton1, queue.CategoryButton2
    local first = indicators[quick]
    _G.ConquestFrame = Frame("ConquestFrame")
    _G.ConquestFrame.shown = false
    NS.MajorWindows.Apply("major")
    Expect(indicators[quick] == first, "reapplying PvP replaced the selection observer")
    CheckNavigationSelection(quick, _G.HonorFrame, first)
    CheckNavigationSelection(rated, _G.ConquestFrame, indicators[rated])
    local function Select(from, to)
        local old, current = indicators[from], indicators[to]
        old.parent.shown, current.parent.shown = false, true
        if old.scripts.OnHide then old.scripts.OnHide(old) end
        if current.scripts.OnShow then current.scripts.OnShow(current) end
        Expect(from.surfaceActive == false and to.surfaceActive == true,
            "PvP selection did not follow the click on " .. to.name)
    end
    Select(quick, rated)
    Select(rated, quick)
    _G.ConquestFrame = nil
    for _, key in ipairs(bonusKeys) do
        local button = bonus[key]
        Expect(not controls.ControlSkin.IsApplied(button),
            "native PvP mode painted a conflicting button skin over rounded art on " .. key)
        Expect(button.NormalTexture.alpha == (key == "BrawlButton2" and 0.5 or 1),
            "native Quick Match hid the enabled or disabled texture on " .. key)
    end
    NS.DB = { theme = { flatBlizzardButtons = true } }
    NS.MajorWindows.RefreshPVPButtons()
    Expect(paintedPvP[trainingList.RandomTrainingGroundBGButton]
        and paintedPvP[trainingList.RandomTrainingGroundArenaButton],
        "the 12.1.5 and Forever Training Grounds battleground button stayed unskinned (P2-2)")
    NS.Cosmetics.FadeDecoration = prevFadeDec
    NS.ControlSkin.ApplyButton = pvpApplyButton
    NS.ControlSkin.IsApplied = pvpIsApplied
    NS.ControlSkin.Disable = pvpDisable
    NS.DB = prevDBNative
    NS.MajorWindows.Disable("major")
    Expect(not first.shown and not indicators[rated].shown, "PvP observers stayed active after disable")
    _G.PVPUIFrame, _G.PVPQueueFrame, _G.HonorFrame = nil, nil, nil
    _G.LFGListPVPStub, _G.TrainingGroundsFrame = nil, nil

    -- Flat Blizzard activity buttons (default on): conceals native NormalTexture
    -- and SelectedTexture even after native SetAlpha/Show resets, fades
    -- ShadowOverlay, syncs active surface state across Bonus, Training Grounds
    -- and Specific Battlegrounds rows, styles PvP role checks with button inset 6,
    -- and restores native art without colliding button skins when turned off.
    local prevCosmetics, prevSetActive = NS.Cosmetics, NS.Surface.SetActive
    local prevControlApply, prevControlApplied, prevControlDisable =
        NS.ControlSkin.ApplyButton, NS.ControlSkin.IsApplied, NS.ControlSkin.Disable
    assert(loadfile(skin .. "../MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite_Skin", NS)
    local activeStates, controlApplied = {}, {}
    NS.Surface.SetActive = function(target, active) activeStates[target] = active == true; return true end
    NS.ControlSkin.ApplyButton = function(button, _, spec)
        controlApplied[button] = spec
        return {}
    end
    NS.ControlSkin.IsApplied = function(button) return controlApplied[button] ~= nil end
    NS.ControlSkin.Disable = function(button) controlApplied[button] = nil; return true end
    local function Tex(parent, alpha, shown)
        local t = { alpha = alpha or 1, shown = shown ~= false }
        function t:GetParent() return parent end
        function t:GetObjectType() return "Texture" end
        function t:GetAlpha() return self.alpha end
        function t:SetAlpha(v) self.alpha = v end
        function t:SetVertexColor(_, _, _, a) if a then self.alpha = a end end
        function t:IsShown() return self.shown end
        function t:Show() self.shown = true end
        function t:Hide() self.shown = false end
        function t:SetShown(v) self.shown = v == true end
        return t
    end
    _G.PVPUIFrame = Frame("PVPUIFrame")
    _G.PVPQueueFrame = Frame("PVPQueueFrame")
    _G.HonorFrame = Frame("HonorFrame")
    _G.HonorFrame.BonusFrame = Frame("BonusFrame")
    local bonusShadow = Tex(_G.HonorFrame.BonusFrame, 1, true)
    _G.HonorFrame.BonusFrame.ShadowOverlay = bonusShadow
    local randBG = Frame("RandomBGButton")
    randBG.NormalTexture = Tex(randBG, 1, true)
    randBG.SelectedTexture = Tex(randBG, 1, true)
    _G.HonorFrame.BonusFrame.RandomBGButton = randBG
    _G.HonorFrame.BonusFrame.selectedButton = randBG
    local skirmish = Frame("Arena1Button")
    skirmish.NormalTexture = Tex(skirmish, 1, true)
    skirmish.SelectedTexture = Tex(skirmish, 1, false)
    _G.HonorFrame.BonusFrame.Arena1Button = skirmish
    local roleList = Frame("RoleList")
    local dpsIcon = Frame("DPSIcon")
    local dpsCheck = Frame("DPSCheck")
    dpsCheck.pushed = Tex(dpsCheck, 1, true)
    function dpsCheck:GetPushedTexture() return self.pushed end
    dpsIcon.checkButton = dpsCheck
    roleList.DPSIcon = dpsIcon
    _G.HonorFrame.RoleList = roleList
    local specRow = Frame("SpecificBGRow")
    specRow.bgID = 7
    specRow.SelectedTexture = Tex(specRow, 1, true)
    local specBox = Frame("SpecificScrollBox")
    specBox.selectionID = 7
    function specBox:RegisterCallback(event, cb, owner) self.cb, self.cbEvent, self.cbOwner = cb, event, owner end
    function specBox:UnregisterCallback(event, owner)
        if self.cbEvent == event and self.cbOwner == owner then self.cb, self.cbEvent, self.cbOwner = nil, nil, nil end
    end
    function specBox:HasView() return true end
    function specBox:ForEachFrame(fn) fn(specRow) end
    _G.HonorFrame.SpecificScrollBox = specBox
    _G.TrainingGroundsFrame = Frame("TrainingGroundsFrame")
    local tgList = Frame("BonusTrainingGroundList")
    local tgShadow = Tex(tgList, 1, true)
    tgList.ShadowOverlay = tgShadow
    local tgBG = Frame("RandomTrainingGroundBGButton")
    tgBG.NormalTexture = Tex(tgBG, 1, true)
    tgBG.SelectedTexture = Tex(tgBG, 1, true)
    tgBG.queueOption = "RandomTrainingGroundBG"
    function tgBG:IsSelected() return tgList.selectedQueueOption == self.queueOption end
    function tgBG:RefreshSelectedHighlight() self.SelectedTexture:SetShown(self:IsSelected()) end
    function tgBG:SetButtonState(enabled) self.NormalTexture:SetAlpha(enabled and 1 or 0.5) end
    function tgList:SetSelectedQueueOption(opt) self.selectedQueueOption = opt; tgBG:RefreshSelectedHighlight() end
    function tgList:Refresh() tgBG:RefreshSelectedHighlight() end
    tgList.selectedQueueOption = "RandomTrainingGroundBG"
    tgList.RandomTrainingGroundBGButton = tgBG
    _G.TrainingGroundsFrame.BonusTrainingGroundList = tgList
    local prevScrollMixin = _G.ScrollBoxListMixin
    _G.ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
    _G.HonorFrameBonusFrame_Update = function()
        _G.HonorFrame.BonusFrame.selectedButton = skirmish
        skirmish.SelectedTexture:Show()
    end
    _G.HonorFrameBonusFrame_SelectButton = function(button)
        _G.HonorFrame.BonusFrame.selectedButton = button
        button.SelectedTexture:Show()
    end
    _G.HonorFrameBonusFrame_SetButtonState = function(button, enabled)
        button.NormalTexture:SetAlpha(enabled and 1 or 0.5)
    end
    _G.HonorFrameSpecificBattlegroundButton_OnClick = function(row)
        specBox.selectionID = row.bgID
        row.SelectedTexture:Show()
    end
    local prevDB = NS.DB
    NS.DB = { theme = { flatBlizzardButtons = true } }
    NS.MajorWindows.Apply("flat-pvp")
    -- Native Blizzard updates must not expose NormalTexture or yellow SelectedTexture.
    _G.HonorFrameBonusFrame_SetButtonState(randBG, true)
    _G.HonorFrameBonusFrame_Update()
    tgBG:SetButtonState(true)
    tgList:SetSelectedQueueOption("RandomTrainingGroundBG")
    _G.HonorFrameSpecificBattlegroundButton_OnClick(specRow)
    Expect(randBG.NormalTexture.alpha == 0 and not randBG.NormalTexture.shown
        and not skirmish.SelectedTexture.shown and tgBG.NormalTexture.alpha == 0
        and not tgBG.SelectedTexture.shown and not specRow.SelectedTexture.shown,
        "flat PvP activity buttons or Specific BG rows leaked native NormalTexture or SelectedTexture")
    Expect(bonusShadow.alpha == 0 and tgShadow.alpha == 0,
        "PvP ShadowOverlay was not faded cleanly")
    Expect(activeStates[skirmish] == true and activeStates[randBG] == false
        and activeStates[tgBG] == true and activeStates[specRow] == true,
        "flat PvP activity buttons or Specific BG rows did not sync active selection state")
    Expect(controlApplied[randBG] and controlApplied[randBG].inset == 2,
        "flat PvP activity buttons did not match Premade Groups inset 2")
    Expect(dpsCheck.surfaceSpec and dpsCheck.surfaceSpec.role == "button"
        and dpsCheck.surfaceSpec.inset == 6 and dpsCheck.surfaceSpec.useControlShape == true
        and dpsCheck.pushed.alpha == 0,
        "PvP role checkbox did not receive inset-6 button surface and pushed fade")
    -- A card or specific battleground chosen in combat, and a row first created there,
    -- follow in one deferred pass; the pass reads the choice that is current then.
    local runOrDefer, deferred = NS.CombatGate.RunOrDefer, {}
    NS.CombatGate.RunOrDefer = function(key, callback)
        if not locked then return runOrDefer(key, callback) end
        deferred[key] = callback
        return false, "combat"
    end
    local newRow = Frame("SpecificBGRow2")
    newRow.bgID, newRow.SelectedTexture = 9, Tex(newRow, 1, false)
    function specBox:ForEachFrame(fn) fn(specRow); fn(newRow) end
    locked = true
    _G.HonorFrameBonusFrame_SelectButton(skirmish)
    _G.HonorFrameBonusFrame_SelectButton(randBG)
    specBox.cb(specBox.cbOwner, newRow)
    _G.HonorFrameSpecificBattlegroundButton_OnClick(newRow)
    Expect(activeStates[skirmish] == true and not controlApplied[newRow], "PvP buttons were painted in combat")
    locked = false
    local pass = deferred["major-windows:pvp-buttons"]
    Expect(pass, "a PvP choice made in combat queued no pass")
    if pass then pass() end
    Expect(activeStates[randBG] == true and activeStates[skirmish] == false,
        "the flat PvP cards still mark the activity chosen before combat")
    Expect(controlApplied[newRow] and activeStates[newRow] == true and activeStates[specRow] == false,
        "a specific battleground row created and chosen in combat stayed native or unmarked")
    NS.CombatGate.RunOrDefer = runOrDefer
    _G.HonorFrameBonusFrame_SelectButton(skirmish)
    -- Turning the option off restores native Blizzard art cleanly and disables flat button skins.
    NS.DB.theme.flatBlizzardButtons = false
    NS.MajorWindows.RefreshPVPButtons()
    Expect(randBG.NormalTexture.alpha == 1 and randBG.NormalTexture.shown
        and skirmish.SelectedTexture.shown and tgBG.NormalTexture.alpha == 1
        and tgBG.SelectedTexture.shown and specRow.SelectedTexture.shown
        and not controlApplied[randBG] and not controlApplied[tgBG] and not controlApplied[specRow]
        and not specBox.cb,
        "disabling flatBlizzardButtons did not restore native PvP art and release flat control skins")
    NS.MajorWindows.Disable("flat-pvp")
    NS.DB = prevDB
    _G.ScrollBoxListMixin = prevScrollMixin
    NS.Cosmetics, NS.Surface.SetActive = prevCosmetics, prevSetActive
    NS.ControlSkin.ApplyButton, NS.ControlSkin.IsApplied, NS.ControlSkin.Disable =
        prevControlApply, prevControlApplied, prevControlDisable
    _G.PVPUIFrame, _G.PVPQueueFrame, _G.HonorFrame, _G.TrainingGroundsFrame = nil, nil, nil, nil
    _G.HonorFrameBonusFrame_Update, _G.HonorFrameBonusFrame_SelectButton,
        _G.HonorFrameBonusFrame_SetButtonState, _G.HonorFrameSpecificBattlegroundButton_OnClick = nil, nil, nil, nil

    _G.PVPUIFrame = setmetatable({}, { __index = function() error("contract: pvp window raised") end })
    local vault = Frame("WeeklyRewardsFrame")
    _G.WeeklyRewardsFrame = vault
    local before = #reported
    local ok, applied, state = pcall(NS.MajorWindows.Apply, "isolated")
    Expect(ok and applied and state == "partial" and vault.surfaceSpec ~= nil and #reported == before + 1,
        "a raising major window group stopped the other groups or was not reported")
    NS.MajorWindows.Disable("isolated")
    _G.PVPUIFrame, _G.WeeklyRewardsFrame = nil, nil
end)

local function PanelFixtures()
    local prevCosmetics, prevControl = NS.Cosmetics, NS.ControlSkin
    assert(loadfile(skin .. "../MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite_Skin", NS)
    local surface = { kind = "button" }
    local controls = setmetatable({
        Registry = { GetSurface = function() return surface end },
        Checkmarks = setmetatable({ UntrackDropdown = function() end }, { __index = NS.Checkmarks }),
        Surface = {
            SkinOwnedButton = function() return surface end,
            EnsureOwnedButtonHighlightLayer = function() end,
            RepairOwnedTabLayers = function() end,
            SetNativeStateSync = function() end,
            SetVisible = NS.Surface.SetVisible,
            Attach = function() return surface end,
        },
    }, { __index = NS })
    assert(loadfile(skin .. "Rendering/ControlSkin.lua"))("MSUF_Suite_Skin", controls)
    NS.ControlSkin = controls.ControlSkin

    local function Tex(parent)
        local t = { alpha = 1, shown = true }
        function t:GetParent() return parent end
        function t:GetObjectType() return "Texture" end
        function t:GetAlpha() return self.alpha end
        function t:SetAlpha(v) self.alpha = v end
        function t:SetVertexColor(_, _, _, a) if a then self.alpha = a end end
        function t:IsShown() return self.shown end
        function t:Show() self.shown = true end
        function t:Hide() self.shown = false end
        function t:SetShown(v) self.shown = v == true end
        return t
    end
    local function Child(name, parent, kind)
        local frame = Frame(name)
        frame.parent = parent
        function frame:GetParent() return self.parent end
        if kind then function frame:GetObjectType() return kind end end
        return frame
    end
    local function PanelButton(name, parent)
        local btn = Child(name, parent, "Button")
        btn.Left, btn.Middle, btn.Right = Tex(btn), Tex(btn), Tex(btn)
        return btn
    end
    return Child, Tex, PanelButton, function() NS.Cosmetics, NS.ControlSkin = prevCosmetics, prevControl end
end

Section("friends and who footer buttons and chrome", function()
    local Child, Tex, PanelButton, restore = PanelFixtures()
    local friends = Child("FriendsFrame", nil)
    local list = Child("FriendsListFrame", friends)
    local addFriend = PanelButton("FriendsFrameAddFriendButton", list)
    local sendMsg = PanelButton("FriendsFrameSendMessageButton", list)
    local ignore = Child("IgnoreListWindow", friends)
    local unignore = PanelButton("UnignorePlayerButton", ignore)
    ignore.UnignorePlayerButton = unignore
    friends.IgnoreListWindow = ignore
    local who = Child("WhoFrame", friends)
    local whoRefresh = PanelButton("WhoFrameWhoButton", who)
    local whoAdd = PanelButton("WhoFrameAddFriendButton", who)
    local whoInvite = PanelButton("WhoFrameGroupInviteButton", who)
    local whoInset = Child("WhoFrameListInset", who)
    whoInset.Bg = Tex(whoInset)
    whoInset.NineSlice = Child("NineSlice", whoInset)
    whoInset.NineSlice.BottomEdge = Tex(whoInset.NineSlice)
    local whoEdit = Child("WhoFrameEditBox", who, "EditBox")
    whoEdit.Left, whoEdit.Middle, whoEdit.Right, whoEdit.Backdrop = Tex(whoEdit), Tex(whoEdit), Tex(whoEdit), Tex(whoEdit)
    _G.FriendsFrame, _G.FriendsListFrame, _G.WhoFrame = friends, list, who
    _G.FriendsFrameAddFriendButton, _G.FriendsFrameSendMessageButton = addFriend, sendMsg
    _G.WhoFrameWhoButton, _G.WhoFrameAddFriendButton, _G.WhoFrameGroupInviteButton = whoRefresh, whoAdd, whoInvite
    _G.WhoFrameListInset, _G.WhoFrameEditBox = whoInset, whoEdit

    local ok = NS.GenericWindows.ApplyFrame(friends, "friends-owner", { allowImplicitProtected = true })
    Expect(ok, "FriendsFrame pass failed")
    for _, btn in ipairs({ addFriend, sendMsg, unignore, whoRefresh, whoAdd, whoInvite }) do
        btn.Left:Show()
        Expect(NS.ControlSkin.IsApplied(btn) and not btn.Left.shown and not btn.Middle.shown and not btn.Right.shown,
            "FriendsFrame/WhoFrame button exposed native slices: " .. tostring(btn.name))
    end
    Expect(whoEdit.Backdrop.alpha == 0, "WhoFrameEditBox Backdrop was not faded by ApplySearchBox")
    whoInset.NineSlice.BottomEdge:SetAlpha(1)
    whoInset.NineSlice.BottomEdge:Show()
    Expect(whoInset.NineSlice.BottomEdge.alpha == 0 and not whoInset.NineSlice.BottomEdge.shown,
        "WhoFrameListInset NineSlice was not concealed")

    NS.GenericWindows.Disable("friends-owner")
    restore()
    _G.FriendsFrame, _G.FriendsListFrame, _G.WhoFrame = nil, nil, nil
    _G.FriendsFrameAddFriendButton, _G.FriendsFrameSendMessageButton = nil, nil
    _G.WhoFrameWhoButton, _G.WhoFrameAddFriendButton, _G.WhoFrameGroupInviteButton = nil, nil, nil
    _G.WhoFrameListInset, _G.WhoFrameEditBox = nil, nil
end)

Section("legacy menu first opening", function()
    -- The catalog can paint after UIDropDownMenu.Show on the first opening.
    -- The same pooled list must keep CheckmarksMenus' 6 px popup corners.
    local entry = NS.BlizzardCatalog.FindByFrame("DropDownList1")
    local saved = {}
    for _, name in ipairs(entry.frames) do
        saved[name], _G[name] = _G[name], Frame(name)
        _G[name].IsShown = function() return true end
    end
    GenericWindows.ApplyEntry(entry, "contract:legacy-menu")
    for _, name in ipairs(entry.frames) do
        local spec = _G[name].surfaceSpec
        Expect(spec and spec.role == "popup" and spec.radius == 6, "first opening changed the radius of " .. name)
        Expect(spec.appearanceToken == "dropdown", "first opening did not use the dropdown material on " .. name)
        _G[name] = saved[name]
    end
    GenericWindows.Disable("contract:legacy-menu")
end)

Section("standalone match windows", function()
    local Child, Tex, PanelButton, restore = PanelFixtures()
    local previousBar, previousForever = NS.ScrollBarSkin.Apply, NS.Client.isForever
    local previousAction = NS.Checkmarks.GetWindowAction
    NS.Checkmarks.GetWindowAction = function(button) return button.action end
    NS.ScrollBarSkin.Apply = function(bar) bar.paints = (bar.paints or 0) + 1; return true end
    local function Atlas(parent, atlas)
        local texture = Tex(parent)
        function texture:GetAtlas() return atlas end
        return texture
    end
    local function Match(catalog, name, results, opaque)
        local entry, old, target = catalog.FindByFrame(name), _G[name], Child(name)
        local forever = NS.Client.isForever
        function target:IsShown() return true end
        local close = Child(nil, target, "Button")
        close.action = "close"
        target[forever and not results and "ClosePanelButton" or "CloseButton"] = close
        local border, background = target, nil
        local emblem = Atlas(target, "unrelated")
        if forever then
            border = Child(nil, target)
            target.NineSlice = border
            target.HeaderContainer = Child(nil, target)
            target.HeaderContainer.Text = { text = "Victory" }
        else
            -- SetupArtwork builds the border directly on the window before ShowUIPanel.
            background = Atlas(target, "groupfinder-background")
        end
        function target:GetRegions() return emblem, background end
        border.TopEdge, border.BottomLeftCorner = Tex(border), Tex(border)
        local content = Child(nil, target)
        target[results and "content" or "Content"] = content
        local strip, headers, bar = Child(nil, content), Child(nil, content), Child(nil, content)
        content[results and "scrollCategories" or "ScrollCategories"] = headers
        content[results and "tabContainer" or "TabContainer"] = strip
        local inset, stone, line
        if forever then
            inset, stone = Atlas(content, "UI-Character-Info-Stat-BG"), Atlas(headers, "UI-Character-Info-Stat-StoneBG3")
            if results then line = Atlas(content, "UI-Character-Info-ScrollLine") end
            function content:GetRegions() return inset, line end
            function headers:GetRegions() return stone end
        else
            inset = Tex(content)
            content[results and "background" or "Background"] = inset
            content.InsetBorderTopLeft, content.InsetBorderRight = Tex(content), Tex(content)
            strip.InsetBorderTop = Tex(strip)
        end
        local box = Child(nil, content)
        content[results and "scrollBox" or "ScrollBox"] = box
        local row = Child(nil, box)
        function box:GetView() return self end
        function box:RegisterCallback(event) if event == "OnInitializedFrame" then self.watched = true end end
        function box:UnregisterCallback() end
        function box:ForEachFrame(visit) self.visited = true; visit(row) end
        bar.Back, bar.Forward = Child(nil, bar), Child(nil, bar)
        content[results and "scrollBar" or "ScrollBar"] = bar
        target[results and "scrollBar" or "ScrollBar"] = bar
        local group = Child(nil, strip)
        strip[results and "tabGroup" or "TabGroup"] = group
        target[results and "tabGroup" or "TabGroup"] = group
        local parentReads = 0
        local function CountParent(self)
            parentReads = parentReads + 1
            return self.parent
        end
        group.GetParent, bar.GetParent = CountParent, CountParent
        target.Tabs = {}
        for i = 1, 3 do
            local tab = PanelButton((results and "PVPScoreFrameTab" or "PVPScoreboardTab") .. i, group)
            tab.GetParent = CountParent
            tab.MiddleActive = Tex(tab)
            tab.MiddleActive:SetShown(i == 1)
            target.Tabs[i] = tab
        end
        local footer, requeue, leave, middle
        if results then
            footer = Child(nil, target)
            leave = PanelButton(nil, footer)
            middle, leave.text = leave.Middle, "Leave Match (2m)"
            target.buttonContainer, footer.leaveButton = footer, leave
            if forever then
                leave.Center, leave.Middle = middle, nil -- SharedButtonTemplate
            else
                target.overlay = Child(nil, target)
                target.overlay.decorator, target.glowTop = Tex(target.overlay), Tex(target)
                requeue = PanelButton(nil, footer)
                footer.requeueButton, requeue.enabled = requeue, false
            end
        end
        -- Exercise both normal traversal and public named fields with an opaque child tuple.
        if not opaque then
            target.children = { content, close, footer }
            content.children, strip.children, group.children = { headers, box, bar, strip }, { group }, target.Tabs
            if footer then footer.children = { leave, requeue } end
        end
        _G[name] = target
        GenericWindows.ApplyEntry(entry, "contract:match")
        local spec = target.surfaceSpec
        Expect(spec and spec.role == "panel" and spec.windowCorners, "match window lost its panel material or window corners")
        Expect((not background or background.alpha == 0) and border.TopEdge.alpha == 0 and border.BottomLeftCorner.alpha == 0
            and emblem.alpha == 1, name .. " left the native match border or replaced unrelated art")
        Expect(NS.ControlSkin.IsApplied(close), name .. " missed the close button")
        Expect(content.surfaceSpec and inset.alpha == 0, name .. " left the native table background")
        if forever then
            Expect(stone.alpha == 0 and (not line or line.alpha == 0) and target.HeaderContainer.Text.text == "Victory",
                name .. " failed to separate Camelot stone textures from the title")
        else
            Expect(content.InsetBorderTopLeft.alpha == 0 and content.InsetBorderRight.alpha == 0
                and strip.InsetBorderTop.alpha == 0, name .. " left native insets")
        end
        Expect(not box.watched and not box.visited and not row.surfaceSpec, name .. " adopted Blizzard's dynamic score rows")
        Expect(bar.paints == 1, name .. " missed or repainted its scrollbar")
        if not opaque then
            Expect(parentReads == 0, name .. " repeated " .. parentReads .. " parent reads on already skinned match controls")
        end
        for i, tab in ipairs(target.Tabs) do
            Expect(NS.ControlSkin.IsApplied(tab) and tab.MiddleActive.alpha == 0 and tab.MiddleActive.shown == (i == 1),
                name .. " missed faction tab " .. i .. " or changed selection")
        end
        if requeue then
            Expect(target.overlay.decorator.alpha == 0 and target.glowTop.alpha == 1,
                "match results kept the faction frame ornament or lost the outcome glow")
            requeue.Left:SetAlpha(1)
            requeue.Left:Show()
            Expect(NS.ControlSkin.IsApplied(requeue) and not requeue.Left.shown and requeue.enabled == false,
                "role check exposed the Queue As Team bevel or changed its disabled state")
        end
        if leave then
            middle:SetAlpha(1)
            middle:Show()
            Expect(NS.ControlSkin.GetKind(leave) == (forever and "threeSlice" or "button")
                and not middle.shown and leave.text == "Leave Match (2m)",
                "Leave Match lost its skin or countdown")
        end
        GenericWindows.Disable("contract:match")
        Expect((not background or background.alpha == 1) and border.TopEdge.alpha == 1 and inset.alpha == 1
            and (not stone or stone.alpha == 1) and (not line or line.alpha == 1)
            and target.Tabs[1].MiddleActive.alpha == 1, name .. " did not restore native artwork")
        if leave then Expect(middle.shown and middle.alpha == 1, "match footer did not restore") end
        if requeue then Expect(requeue.Left.shown and target.overlay.decorator.alpha == 1, "skirmish art did not restore") end
        _G[name] = old
    end
    for _, forever in ipairs({ false, true }) do
        NS.Client.isForever = forever
        local client = { Client = NS.Client }
        assert(loadfile(ColdSource("Adapters/Catalog.lua")))("MSUF_Suite_Skin", client)
        assert(loadfile(ColdSource("Adapters/CatalogGlass.lua")))("MSUF_Suite_Skin", client)
        for _, opaque in ipairs({ false, true }) do
            Match(client.BlizzardCatalog, "PVPMatchResults", true, opaque)
            Match(client.BlizzardCatalog, "PVPMatchScoreboard", false, opaque)
        end
    end
    NS.ScrollBarSkin.Apply, NS.Client.isForever = previousBar, previousForever
    NS.Checkmarks.GetWindowAction = previousAction
    restore()
end)

Section("catalog shop and customer support chrome", function()
    local previousCosmetics, previousCreate, previousShop, previousUI =
        NS.Cosmetics, CreateFrame, _G.CatalogShopFrame, _G.UIParent
    local previousHelp = _G.HelpFrame
    local previousForever, previousAttach = NS.Client.isForever, NS.Surface.Attach
    assert(loadfile(skin .. "../MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite_Skin", NS)
    NS.Surface.Attach = function(target, spec)
        target.surfaceVisible = true
        return previousAttach(target, spec)
    end
    local function Art(parent, alpha)
        local region = { alpha = alpha, writes = 0 }
        function region:GetParent() return parent end
        function region:GetAlpha() return self.alpha end
        function region:SetAlpha(value) self.alpha = value; self.writes = self.writes + 1 end
        return region
    end
    local titleBand, bands, logo
    CreateFrame = function()
        local frame = NewFrame()
        function frame:ClearAllPoints() self.points = {} end
        function frame:SetPoint(...) self.points[#self.points + 1] = { ... } end
        function frame:SetFrameLevel(level) self.level = level end
        function frame:EnableMouse(enabled) self.mouse = enabled end
        function frame:CreateTexture()
            logo = NewFrame()
            function logo:SetSize(width, height) self.width, self.height = width, height end
            function logo:SetPoint(...) self.point = { ... } end
            function logo:SetTexture(asset) self.asset = asset end
            function logo:AddMaskTexture(mask) self.mask = mask end
            return logo
        end
        function frame:CreateMaskTexture() return { SetAllPoints = function() end, SetTexture = function() end } end
        frame.points = {}
        titleBand, bands = frame, bands + 1
        return frame
    end
    local function Run(name)
        local entry = NS.BlizzardCatalog.FindByFrame(name)
        local help = name == "HelpFrame"
        local expectedBands = help and 0 or 1
        for _, forever in ipairs({ false, true }) do
            NS.Client.isForever = forever
            local owner = "contract:window-chrome:" .. name .. ":" .. tostring(forever)
            local frame, nineSlice, title = Frame(name), Frame(), Frame()
            local container, card, portrait = Frame(), Frame(), Frame()
            function nineSlice:GetFrameLevel() return 500 end
            function title:GetFrameLevel() return 510 end
            function portrait:GetFrameLevel() return 400 end
            frame.NineSlice, frame.TitleContainer, frame.BackgroundContainer = nineSlice, title, container
            if help then
                frame.Browser, frame.SpinnerOverlay = container, card
                function container:GetObjectType() return "Browser" end
                function container:GetParent() return frame end
                container.BrowserInset = Art(container, 0.75)
                frame.Bg = Art(frame, 0.85)
            else
                frame.PortraitContainer = portrait
                function portrait:GetParent() return frame end
                portrait.portrait = Art(portrait, 0.9)
                local close = Frame("CatalogShopFrameCloseButton")
                function close:GetParent() return frame end
                function close:GetObjectType() return "Button" end
                function close:CreateFontString() error("the shop close button must keep its native art") end
                frame.CloseButton = close
            end
            frame.children = { nineSlice, title, container, card }
            if frame.CloseButton then frame.children[#frame.children + 1] = frame.CloseButton end
            function nineSlice:GetParent() return frame end
            function title:GetParent() return frame end
            nineSlice.TopEdge, nineSlice.BottomEdge = Art(nineSlice, 0.9), Art(nineSlice, 1)
            frame.TopTileStreaks, container.Background_1, card.Preview = Art(frame, 0.8), Art(container, 1), Art(card, 1)
            local nativeAction = function() end
            card.OnClick = nativeAction
            frame.shown, frame.hooks = false, {}
            function frame:IsShown() return self.shown end
            function frame:HookScript(script, callback) self.hooks[script] = callback end
            function frame:GetParent() return _G.UIParent end
            function frame:GetWidth() return help and 974 or 1615 end
            function frame:GetHeight() return help and 628 or 932 end
            _G.UIParent = { GetWidth = function() return 1620 end, GetHeight = function() return 940 end }
            _G[name] = frame
            titleBand, bands, logo = nil, 0, nil

            GenericWindows.ApplyEntry(entry, owner)
            Expect(bands == 0 and frame.hooks.OnShow and nineSlice.TopEdge.writes == 0,
                "hidden window was painted before it opened")
            frame.shown = true
            frame.hooks.OnShow(frame)
            Expect(nineSlice.surfaceSpec and nineSlice.surfaceSpec.parentShell, "focus did not follow the painted window chrome")
            if help then
                Expect(bands == 0 and nineSlice.surfaceSpec and nineSlice.surfaceSpec.opaqueFill == true
                    and nineSlice.surfaceSpec.fillVisible ~= false,
                    "customer support needs one opaque shell without a separate title band")
                Expect(container.BrowserInset.alpha == 0 and frame.Bg.alpha == 0,
                    "customer support left its native inset or background showing through")
            else
                Expect(bands == 1 and titleBand.parent == frame and titleBand.surfaceSpec
                    and titleBand.surfaceSpec.fillVisible ~= false,
                    "first opening did not paint a title band on the shop chrome")
                Expect(titleBand and titleBand.level == 399 and titleBand.mouse == false,
                    "title band must stay below native title, close and portrait")
                Expect(titleBand and titleBand.points[1] and titleBand.points[1][2] == frame
                    and titleBand.points[2] and titleBand.points[2][2] == title,
                    "title band did not span the shop from its left edge to the caption controls")
                Expect(nineSlice.surfaceSpec and nineSlice.surfaceSpec.fillVisible == false,
                    "the shop shell filled its product canvas")
                Expect(logo and logo.width == 16 and logo.height == 16 and logo.shown and logo.mask
                    and logo.point[1] == "LEFT" and logo.point[2] == titleBand and portrait.portrait.alpha == 0,
                    "the shop did not fit the logo inside the title band")
                Expect(frame.CloseButton.surfaceSpec == nil, "generic skins changed the native shop close button")
            end
            Expect(nineSlice.TopEdge.alpha == 0 and nineSlice.BottomEdge.alpha == 0 and frame.TopTileStreaks.alpha == 0,
                "window did not replace the native decorative border")
            Expect(frame.surfaceSpec == nil and container.Background_1.writes == 0
                and card.Preview.writes == 0 and card.OnClick == nativeAction,
                "skin affected its content, background or click behavior")

            if help then
                Expect(container.childReads == 0 and card.childReads == 0,
                    "customer support skin traversed the browser or spinner")
            end
            GenericWindows.ApplyEntry(entry, owner)
            Expect(bands == expectedBands, "repaint duplicated the title band")
            GenericWindows.Disable(owner)
            Expect(nineSlice.TopEdge.alpha == 0.9 and nineSlice.BottomEdge.alpha == 1
                and frame.TopTileStreaks.alpha == 0.8 and (help or titleBand and titleBand.surfaceVisible == false)
                and nineSlice.surfaceVisible == false, "disabling the skin did not restore its chrome")
            if help then
                Expect(container.BrowserInset.alpha == 0.75 and frame.Bg.alpha == 0.85,
                    "disabling customer support skin did not restore the native inset and background")
            else
                Expect(logo and not logo.shown and portrait.portrait.alpha == 0.9,
                    "disabling the shop skin did not restore the native portrait")
            end
            GenericWindows.ApplyEntry(entry, owner)
            Expect(bands == expectedBands and (help or titleBand and titleBand.surfaceVisible == true)
                and nineSlice.surfaceVisible == true and nineSlice.TopEdge.alpha == 0,
                "skin could not be re-enabled on a visible frame")
            GenericWindows.Disable(owner)

            function frame:IsForbidden() return true end
            local painted = GenericWindows.ApplyEntry(entry, owner)
            Expect(not painted and bands == expectedBands and nineSlice.TopEdge.alpha == 0.9,
                "forbidden root was painted")
            GenericWindows.Disable(owner)
        end
    end
    Run("HelpFrame")
    Run("CatalogShopFrame")
    NS.Client.isForever, NS.Cosmetics, CreateFrame = previousForever, previousCosmetics, previousCreate
    NS.Surface.Attach = previousAttach
    _G.CatalogShopFrame, _G.HelpFrame, _G.UIParent = previousShop, previousHelp, previousUI
end)

Section("unreadable window", function()
    local reads = 0
    local forbidden = Frame("UnavailableWindow")
    function forbidden:IsForbidden() return true end
    setmetatable(forbidden, { __index = function(_, key)
        if type(key) == "string" and key:find("^Attach") then reads = reads + 1 end
    end })
    local ok, reason = GenericWindows.ApplyFrame(forbidden, "unavailable")
    Expect(not ok and reason == "protected" and reads == 0, "rejected frame probed for compositor methods")

    local menu = Frame("CompositorWindow")
    local function Attach() error("attempted to modify the compositor") end
    menu.AttachTexture, menu.AttachFontString, menu.AttachFrame, menu.AttachTemplate = Attach, Attach, Attach, Attach
    ok, reason = GenericWindows.ApplyFrame(menu, "compositor")
    Expect(not ok and reason == "compositor", "readable compositor lost its refusal reason")
end)

Section("taxi map semantic artwork", function()
    -- Shared/TaxiFrame.lua on Mainline and Forever paints the actual map into
    -- InsetBg with SetTaxiMap; it is not the decorative inset of other panels.
    local previousCosmetics, previousButton = NS.Cosmetics, NS.ControlSkin.ApplyButton
    local previousAction, previousControls = NS.Checkmarks.GetWindowAction, NS.WindowControls.Attach
    local previousTaxi, previousTrade = _G.TaxiFrame, _G.TradeFrame
    assert(loadfile(skin .. "../MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite_Skin", NS)
    local function Texture(parent, path)
        local texture = { parent = parent, path = path, alpha = 1, writes = 0 }
        function texture:GetObjectType() return "Texture" end
        function texture:GetParent() return self.parent end
        function texture:GetAlpha() return self.alpha end
        function texture:SetAlpha(value) self.alpha = value; self.writes = self.writes + 1 end
        return texture
    end
    local node = Frame("TaxiButton1")
    function node:GetObjectType() return "Button" end
    node.NormalTexture = Texture(node, "Interface\\TaxiFrame\\UI-Taxi-Icon-White")
    local nativeClick = function() end
    node.OnClick = nativeClick
    local routeMap = Frame("TaxiRouteMap", { node })
    routeMap.Route = Texture(routeMap, "Interface\\TaxiFrame\\UI-Taxi-Line")
    local frame = Frame("TaxiFrame", { routeMap })
    frame.InsetBg = Texture(frame, "native-eastern-kingdoms-map")
    frame.Bg = Texture(frame, "native-window-background")
    frame.CloseButton = Frame("TaxiFrameCloseButton")
    function frame.CloseButton:GetObjectType() return "Button" end
    frame.CloseButton.OnClick = nativeClick
    frame.shown, frame.hooks = false, {}
    function frame:IsShown() return self.shown end
    function frame:HookScript(script, callback) self.hooks[script] = callback end
    NS.ControlSkin.ApplyButton = function(button) button.skinned = true; return {} end
    NS.Checkmarks.GetWindowAction = function(button) return button == frame.CloseButton and "close" or nil end
    NS.WindowControls.Attach = function(target) target.controlsAttached = true end
    _G.TaxiFrame = frame
    local trade = Frame("TradeFrame")
    trade.InsetBg = Texture(trade, "native-decorative-inset")
    _G.TradeFrame = trade
    local entry = NS.BlizzardCatalog.FindByFrame("TaxiFrame")
    local owner = "contract:taxi-map"
    GenericWindows.ApplyEntry(entry, owner)
    Expect(frame.surfaceSpec == nil and frame.InsetBg.writes == 0 and frame.hooks.OnShow,
        "hidden taxi map was skinned before its native opening")
    frame.shown = true
    frame.hooks.OnShow(frame)
    local function CheckMap(stage)
        Expect(frame.InsetBg.alpha == 1 and frame.InsetBg.writes == 0,
            stage .. ": skin erased the native taxi map stored in InsetBg")
        Expect(frame.surfaceSpec and frame.surfaceSpec.fillVisible == false,
            stage .. ": taxi shell lays a material fill over semantic map art")
        Expect(frame.InsetBg.path == "native-eastern-kingdoms-map"
            and routeMap.Route.alpha == 1 and node.NormalTexture.alpha == 1,
            stage .. ": native taxi texture, route or node art changed")
        Expect(node.OnClick == nativeClick and frame.CloseButton.OnClick == nativeClick,
            stage .. ": native taxi or close action changed")
        Expect(frame.CloseButton.skinned and frame.controlsAttached,
            stage .. ": taxi close skin or window controls were lost")
        Expect(routeMap.surfaceSpec == nil and node.surfaceSpec == nil,
            stage .. ": semantic taxi canvas or node gained an extra surface")
    end
    CheckMap("first opening")
    Expect(trade.InsetBg.alpha == 0 and trade.surfaceSpec.fillVisible,
        "taxi exception changed ordinary NPC window inset skinning")
    GenericWindows.ApplyEntry(entry, owner)
    CheckMap("reapply")
    frame.shown = false
    frame.shown = true
    frame.hooks.OnShow(frame)
    CheckMap("reopen")
    GenericWindows.Disable(owner)
    Expect(frame.InsetBg.alpha == 1 and frame.InsetBg.writes == 0 and frame.surfaceVisible == false,
        "disabling the taxi skin changed native map opacity or retained the shell")
    Expect(trade.InsetBg.alpha == 1, "disabling did not restore the ordinary decorative inset")
    GenericWindows.ApplyEntry(entry, owner)
    CheckMap("reenable")
    GenericWindows.Disable(owner)
    _G.TaxiFrame, _G.TradeFrame = previousTaxi, previousTrade
    NS.Cosmetics, NS.ControlSkin.ApplyButton = previousCosmetics, previousButton
    NS.Checkmarks.GetWindowAction, NS.WindowControls.Attach = previousAction, previousControls
end)

Section("native loot contents under the skinned shell", function()
    local previousLoot = LootFrame
    local item, money = Frame("TestLootItem"), Frame("TestLootMoney")
    local list = Frame("LootFrameScrollBox", { item, money })
    function list:HasView() return true end
    function list:RegisterCallback() error("the loot skin subscribed to pooled rows") end
    local frame = Frame("LootFrame", { list })
    frame.ScrollBox = list
    LootFrame = frame
    local entry, owner = NS.BlizzardCatalog.FindByFrame("LootFrame"), "contract:loot-shell"
    GenericWindows.ApplyEntry(entry, owner)
    Expect(frame.surfaceSpec and frame.surfaceSpec.fillVisible and frame.surfaceSpec.motion == false,
        "loot did not receive its themed window shell")
    Expect(list.childReads == 0 and not list.surfaceSpec and not item.surfaceSpec and not money.surfaceSpec,
        "loot skin touched Blizzard's item or money elements")
    list.children = { Frame("RecycledLootItem"), Frame("LateLootCurrency") }
    GenericWindows.ApplyEntry(entry, owner)
    Expect(list.childReads == 0 and not list.children[1].surfaceSpec and not list.children[2].surfaceSpec,
        "reapplying the loot skin covered the replenished contents")
    GenericWindows.Disable(owner)
    Expect(frame.surfaceVisible == false and list.childReads == 0, "disabling the shell affected its contents")
    LootFrame = previousLoot
end)

Section("prey scouting map", function()
    -- Retail/Forever reuse CovenantMissionFrame for the midnight texture kit.
    -- MapTab, its scroll child and detail tiles use the root's frame level;
    -- a root BACKGROUND fill therefore washes over the semantic map tiles.
    Load("MajorWindows.lua")
    Load("MajorWindowsItems.lua")
    local previousCosmetics = NS.Cosmetics
    assert(loadfile(skin .. "../MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite_Skin", NS)
    local function Texture(parent, atlas)
        local texture = { parent = parent, atlas = atlas, alpha = 1 }
        function texture:GetObjectType() return "Texture" end
        function texture:GetParent() return self.parent end
        function texture:GetAtlas() return self.atlas end
        function texture:GetAlpha() return self.alpha end
        function texture:SetAlpha(alpha) self.alpha = alpha end
        return texture
    end
    local child = Frame(nil)
    child.TiledBackground = Texture(child, "AdventureMap_TileBg")
    child.Tile = Texture(child, "native-map-tile")
    local pin = Frame(nil)
    pin.Icon = Texture(pin, "AdventureMapIcon-Quest")
    local scroll = Frame(nil, { child, pin })
    scroll.Child = child
    local map = Frame(nil, { scroll })
    map.ScrollContainer = scroll
    local raised = Frame(nil)
    raised.TopEdge = Texture(raised, "native-raised-edge")
    local close = Frame(nil)
    function close:GetObjectType() return "Button" end
    local nativeClick = function() end
    close.OnClick = nativeClick
    local mission = Frame("CovenantMissionFrameMissions")
    local frame = Frame("CovenantMissionFrame", { map, raised, close, mission })
    frame.MapTab, frame.RaisedBorder, frame.CloseButton = map, raised, close
    frame.Border = Texture(frame, "UI-Frame-midnight-Border")
    frame.BackgroundTile = Texture(frame, "Adventures-Missions-BG-02")
    frame.Top, frame.Bottom = Texture(frame), Texture(frame)
    frame.Left, frame.Right = Texture(frame), Texture(frame)
    frame.TopLeftCorner, frame.TopRightCorner = Texture(frame), Texture(frame)
    frame.BotLeftCorner, frame.BotRightCorner = Texture(frame), Texture(frame)
    frame.TopBorder, frame.BottomBorder = Texture(frame), Texture(frame)
    frame.LeftBorder, frame.RightBorder = Texture(frame), Texture(frame)
    frame.OverlayElements = { CloseButtonBorder = Texture(close, "native-close-ring") }
    function frame:UpdateTextures()
        self.Border.atlas = "UI-Frame-" .. (self.textureKit or "midnight") .. "-Border"
        self.Border:SetAlpha(1)
        self.RaisedBorder.TopEdge:SetAlpha(1)
        self.OverlayElements.CloseButtonBorder:SetAlpha(1)
        self.nativeUpdates = (self.nativeUpdates or 0) + 1
    end
    local priorRoot = _G.CovenantMissionFrame
    _G.CovenantMissionFrame = nil
    local previousButton, previousAction = NS.ControlSkin.ApplyButton, NS.Checkmarks.GetWindowAction
    NS.ControlSkin.ApplyButton = function(button) button.controlSkinned = true; return {} end
    NS.Checkmarks.GetWindowAction = function(button) return button == close and "close" or nil end
    local previousLoaded, previousEvents = NS.Client.IsAddOnLoaded, EventUtil
    local onLoaded
    NS.Client.IsAddOnLoaded = function(addon) return addon ~= "Blizzard_GarrisonUI" end
    EventUtil = { ContinueOnAddOnLoaded = function(addon, callback)
        if addon == "Blizzard_GarrisonUI" then onLoaded = callback end
    end }
    NS.MajorWindows.Apply("prey")
    Expect(type(onLoaded) == "function", "scouting skin missed late Blizzard_GarrisonUI loading")
    _G.CovenantMissionFrame = frame
    NS.Client.IsAddOnLoaded, EventUtil = previousLoaded, previousEvents
    if onLoaded then onLoaded() end
    local previousHook, hookCount = hooksecurefunc, 0
    hooksecurefunc = function(target, method, callback)
        if target == frame and method == "UpdateTextures" then hookCount = hookCount + 1 end
        return previousHook(target, method, callback)
    end
    -- A late generic catalog pass must keep the dedicated skin's clear canvas.
    local entry = NS.BlizzardCatalog.FindByFrame("CovenantMissionFrame")
    GenericWindows.ApplyEntry(entry, "prey")
    Expect(frame.surfaceSpec and frame.surfaceSpec.fillVisible == false,
        "late generic catalog pass covered Prey map with a root fill")
    NS.MajorWindows.Apply("prey")
    Expect(frame.surfaceSpec and frame.surfaceSpec.fillVisible == false,
        "Prey map is covered by a generic root material fill")
    Expect(frame.Border.alpha == 0 and raised.TopEdge.alpha == 0
        and frame.OverlayElements.CloseButtonBorder.alpha == 0,
        "Midnight scouting border, raised border or close ring stayed native")
    Expect(frame.Top.alpha == 0 and frame.BotLeftCorner.alpha == 0,
        "legacy scouting corner/edge chrome stayed native")
    Expect(map.surfaceSpec == nil and child.surfaceSpec == nil and pin.surfaceSpec == nil
        and child.Tile.alpha == 1 and child.TiledBackground.alpha == 1 and pin.Icon.alpha == 1,
        "scouting skin changed map art, pins or canvas surfaces")
    Expect(mission.childReads > 0 and close.controlSkinned and close.OnClick == nativeClick,
        "scouting fix removed mission traversal or changed the native close action")
    frame:UpdateTextures()
    Expect(frame.nativeUpdates == 1 and frame.Border.alpha == 0 and raised.TopEdge.alpha == 0
        and frame.OverlayElements.CloseButtonBorder.alpha == 0,
        "native UpdateTextures restored scouting chrome on reopening")
    frame.textureKit = "Dragonflight"
    frame:UpdateTextures()
    Expect(frame.Border.atlas == "UI-Frame-Dragonflight-Border" and frame.Border.alpha == 0,
        "texture-kit switch escaped the scouting skin or changed its native atlas")
    local previousDB = NS.DB
    NS.DB = { skinCategories = { expansion = false } }
    frame:UpdateTextures()
    Expect(frame.Border.alpha == 1, "disabled expansion category was reskinned by the hook")
    NS.DB = previousDB
    local previousDefer, pending = NS.CombatGate.RunOrDefer, nil
    NS.CombatGate.RunOrDefer = function(key, callback)
        if locked and key == "major-windows:scouting-map" then pending = callback; return false end
        return previousDefer(key, callback)
    end
    locked = true
    frame:UpdateTextures()
    Expect(frame.Border.alpha == 0 and pending ~= nil, "safe scouting chrome waited for combat end")
    locked = false
    if pending then pending() end
    Expect(pending ~= nil and frame.Border.alpha == 0,
        "scouting structural completion lost its styling")
    NS.CombatGate.RunOrDefer = previousDefer
    function frame:IsProtected() return true, true end
    frame:UpdateTextures()
    Expect(frame.Border.alpha == 1, "scouting hook decorated an explicitly protected root")
    frame.IsProtected = nil
    NS.MajorWindows.Apply("prey")
    NS.MajorWindows.Disable("prey")
    GenericWindows.Disable("prey")
    Expect(frame.Border.alpha == 1 and frame.Top.alpha == 1 and raised.TopEdge.alpha == 1
        and frame.OverlayElements.CloseButtonBorder.alpha == 1,
        "scouting disable did not restore native chrome")
    local before = counters.attach
    frame:UpdateTextures()
    Expect(frame.Border.alpha == 1 and counters.attach == before,
        "scouting hook kept painting after disable")
    GenericWindows.ApplyEntry(entry, "prey")
    NS.MajorWindows.Apply("prey")
    frame:UpdateTextures()
    Expect(frame.Border.alpha == 0 and frame.surfaceSpec.fillVisible == false,
        "scouting skin failed to re-enable")
    Expect(hookCount == 0, "scouting repaint or re-enable installed a duplicate native hook")
    NS.MajorWindows.Disable("prey")
    GenericWindows.Disable("prey")
    _G.CovenantMissionFrame = priorRoot
    NS.ControlSkin.ApplyButton, NS.Checkmarks.GetWindowAction = previousButton, previousAction
    NS.Cosmetics = previousCosmetics
    hooksecurefunc = previousHook
end)

Section("common art", function()
    Load("CommonArt.lua")
    local previousTimer = C_Timer
    C_Timer = { After = function(_, callback) callback() end }
    _G.PVEFrame = Frame("PVEFrame")
    local list = Frame("LFGListFrame")
    _G.LFGListFrame = list
    _G.LFGListCategorySelection_UpdateCategoryButtons = function() end
    NS.CommonArt.Apply("art")
    Expect(list.surfaceSpec == nil, "a missing Group Finder panel path skinned its root instead")
    local card = Frame("LFGListCategoryCard")
    NS.ControlSkin.ApplyButton = function(button)
        if button == card then error("contract: category card raised") end
        return {}
    end
    local before = #reported
    local ok = pcall(_G.LFGListCategorySelection_UpdateCategoryButtons, { CategoryButtons = { card } })
    Expect(ok and #reported == before + 1,
        "a raising category card pass escaped into Blizzard's caller")
    NS.CommonArt.Disable("art")
    _G.PVEFrame, _G.LFGListFrame, _G.LFGListCategorySelection_UpdateCategoryButtons = nil, nil, nil
    C_Timer = previousTimer
end)

Section("micro menu", function()
    local visualApplies, relayouts = 0, 0
    local raisePrepare = false
    local bar = Frame("MapkoSkinMicroBar")
    local microNS = setmetatable({
        Client = { isForever = false },
        MicroMenuLoadConditions = {},
        DB = { icons = { microMenu = {
            iconStyle = "bold", tint = "native", layoutMode = "owned",
            buttonBackground = false, buttonBorder = 0, barBackground = false, barBorder = 0,
        } } },
        MicroMenuVisual = {
            Prepare = function()
                if raisePrepare then error("contract: micro button raised") end
                return true
            end,
            Apply = function() visualApplies = visualApplies + 1; return true end,
            Restore = function() return true end,
        },
        OwnedMicroBar = {
            Apply = function() return bar, "owned" end,
            GetFrames = function() return bar end,
            TrackHoverButtons = function() end,
            Relayout = function() relayouts = relayouts + 1; return true end,
            Disable = function() return true end,
            HoverEnter = function() end,
            HoverLeave = function() end,
        },
    }, { __index = NS })
    Load("MicroMenuStates.lua", microNS)
    Load("MicroButtonAppearance.lua", microNS)
    Load("MicroMenu.lua", microNS)
    Load("MicroMenuSettings.lua", microNS)
    local menu = Frame("MicroMenu")
    _G.MicroMenu = menu
    local container = Frame("MicroMenuContainer")
    function container:Layout() end
    _G.MicroMenuContainer = container
    local buttons = {}
    for index, name in ipairs({ "CharacterMicroButton", "QuestLogMicroButton" }) do
        local button = Frame(name)
        button.shown = true
        function button:GetObjectType() return "Button" end
        function button:GetParent() return menu end
        function button:IsShown() return self.shown end
        function button:HookScript() end
        for _, method in ipairs({ "SetPushed", "SetNormal", "OnEnable", "OnDisable" }) do
            button[method] = function() end
        end
        _G[name] = button
        buttons[index] = button
    end
    local queued = {}
    C_Timer = MicroTimers(queued)
    local skinApi = microNS.MicroMenuSkin
    skinApi.Apply(menu, "micro")
    local applied = visualApplies
    container:Layout()
    table.remove(queued, 1)()
    Expect(visualApplies == applied and relayouts == 0,
        "a layout signal with the same shown buttons re-skinned or re-laid the Micro Bar")
    buttons[2].shown = false
    container:Layout()
    table.remove(queued, 1)()
    Expect(visualApplies == applied and relayouts == 1,
        "a hidden Micro Bar button re-skinned the bar instead of placing its grid again")

    raisePrepare = true
    local ok = pcall(skinApi.RefreshActive)
    raisePrepare = false
    local before = visualApplies
    buttons[1]:SetNormal()
    table.remove(queued, 1)()
    Expect(ok and visualApplies == before + 1,
        "a raising Micro Bar transition left the button hooks silenced")

    -- UpdateMicroButtons walks every button: a raising repaint is reported
    -- and the walk goes on.
    local visualApply = microNS.MicroMenuVisual.Apply
    microNS.MicroMenuVisual.Apply = function(button, ...)
        if button == buttons[1] then error("contract: micro repaint raised") end
        return visualApply(button, ...)
    end
    before = visualApplies
    local reportedBefore = #reported
    ok = pcall(function()
        for _, button in ipairs(buttons) do button:SetNormal() end
        table.remove(queued, 1)()
    end)
    microNS.MicroMenuVisual.Apply = visualApply
    Expect(ok and visualApplies == before + 1 and #reported == reportedBefore + 1,
        "a raising Micro Bar repaint stopped Blizzard's button loop or was not reported")
    skinApi.Disable()
    C_Timer = nil
    _G.MicroMenu, _G.MicroMenuContainer = nil, nil
    _G.CharacterMicroButton, _G.QuestLogMicroButton = nil, nil
end)

-- Blizzard pools filled only by Blizzard: an Acquire outside its own
-- update path counts as one made by our code.
local blizzardAcquiring = false
local addonAcquires = 0
local function CardPool()
    local pool = { active = {}, inactive = {} }
    function pool:Acquire()
        if not blizzardAcquiring then addonAcquires = addonAcquires + 1 end
        local card = table.remove(self.inactive)
        if not card then
            card = Frame(nil)
            card.Background, card.Divider = {}, {}
        end
        self.active[#self.active + 1] = card
        return card
    end
    function pool:Release(card)
        for index, active in ipairs(self.active) do
            if active == card then
                table.remove(self.active, index)
                self.inactive[#self.inactive + 1] = card
                return
            end
        end
    end
    function pool:ReleaseAll()
        for index = #self.active, 1, -1 do self:Release(self.active[index]) end
    end
    function pool:GetNumActive() return #self.active end
    function pool:EnumerateActive()
        local index = 0
        return function()
            index = index + 1
            return self.active[index]
        end
    end
    function pool:GetNextActive(current)
        if current == nil then return self.active[1] end
        for index, active in ipairs(self.active) do
            if active == current then return self.active[index + 1] end
        end
        return nil
    end
    return pool
end

local function BlizzardFill(pool, count)
    blizzardAcquiring = true
    pool:ReleaseAll()
    for _ = 1, count do pool:Acquire() end
    blizzardAcquiring = false
end

Section("encounter journal journey cards", function()
    Load("EncounterJournal.lua")
    NS.ControlSkin.ApplyTab = function() return {} end
    local journal = Frame("EncounterJournal")
    local journeys = Frame(nil)
    local progress = Frame(nil)
    progress.rewardPool = CardPool()
    function progress:SetRewards() BlizzardFill(self.rewardPool, 2) end
    local highlights = Frame(nil)
    highlights.highlightPool = CardPool()
    function highlights:DisplayHighlights() BlizzardFill(self.highlightPool, 3) end
    local overview = Frame(nil)
    overview.Highlights = highlights
    journeys.JourneyProgress, journeys.JourneyOverview = progress, overview
    journal.JourneysFrame = journeys
    addonAcquires = 0
    NS.EncounterJournalSkin.Apply(journal, "journeys")
    Expect(addonAcquires == 0, "the Encounter Journal acquired Blizzard pool frames from addon code")
    progress:SetRewards()
    highlights:DisplayHighlights()
    Expect(progress.rewardPool.active[2].surfaceSpec ~= nil
        and highlights.highlightPool.active[3].surfaceSpec ~= nil,
        "journey cards Blizzard acquired were not skinned")
    NS.EncounterJournalSkin.Disable(journal, "journeys")
end)

Section("housing catalog and blueprint category rails", function()
    Load("MajorWindows.lua")
    Load("MajorWindowsHousing.lua")
    Load("MajorWindowsItems.lua")
    local previousFade = NS.Cosmetics.Fade
    NS.Cosmetics.Fade = function(region) region.faded = true return true end
    local dashboard = Frame("HousingDashboardFrame")
    for _, key in ipairs({ "CatalogContent", "CollectionContent" }) do
        local categories = Frame(nil)
        categories.Background, categories.TopBorder, categories.SubcategoriesDivider = {}, {}, {}
        categories.CategoryPlaceholder = { Icon = {}, SelectedBackground = {} }
        dashboard[key] = { Categories = categories }
    end
    _G.HousingDashboardFrame = dashboard
    NS.MajorWindows.Apply("housing-rail")
    for _, key in ipairs({ "CatalogContent", "CollectionContent" }) do
        local rail = dashboard[key].Categories
        Expect(rail.surfaceSpec and rail.Background.faded and rail.TopBorder.faded and rail.SubcategoriesDivider.faded,
            key .. " retained the wooden navigation strip or gold trim")
        Expect(not rail.CategoryPlaceholder.Icon.faded and not rail.CategoryPlaceholder.SelectedBackground.faded,
            key .. " lost its category icon or selection")
    end
    NS.MajorWindows.Disable("housing-rail")
    NS.GenericWindows.Disable("housing-rail")
    NS.Cosmetics.Fade, _G.HousingDashboardFrame = previousFade, nil
end)

Section("housing load after disable", function()
    Load("MajorWindows.lua")
    Load("MajorWindowsHousing.lua")
    Load("MajorWindowsItems.lua")
    local loaded, enabled, events, registry = NS.Client.IsAddOnLoaded, GenericWindows.IsCategoryEnabled, EventUtil, EventRegistry
    local ready, listener, category = nil, nil, true
    NS.Client.IsAddOnLoaded = function(name) return name ~= "Blizzard_HousingDashboard" end
    GenericWindows.IsCategoryEnabled = function(key) return key == "housing" and category end
    EventUtil = { ContinueOnAddOnLoaded = function(_, callback) ready = callback end }
    EventRegistry = {
        RegisterCallback = function(_, event, callback) if event == "HousingUpgradeFrame.Shown" then listener = callback end end,
        UnregisterCallback = function(_, event) if event == "HousingUpgradeFrame.Shown" then listener = nil end end,
    }
    NS.MajorWindows.Apply("late")
    NS.MajorWindows.Disable("late")
    _G.HousingDashboardFrame = Frame("HousingDashboardFrame")
    ready()
    Expect(not listener, "late housing load attached a listener after disable")
    NS.MajorWindows.Apply("late")
    Expect(listener, "housing listener was not restored")
    category = false
    NS.MajorWindows.Apply("late")
    Expect(not listener, "disabled housing category retained its listener")
    NS.MajorWindows.Disable("late")
    NS.Client.IsAddOnLoaded, GenericWindows.IsCategoryEnabled, EventUtil, EventRegistry = loaded, enabled, events, registry
    _G.HousingDashboardFrame = nil
end)

Section("housing reward cards", function()
    Load("MajorWindows.lua")
    Load("MajorWindowsHousing.lua")
    Load("MajorWindowsItems.lua")
    local upgrade = Frame(nil)
    upgrade.rewardPoolLarge, upgrade.rewardPoolSmall = CardPool(), CardPool()
    upgrade.RewardsFrame = Frame(nil)
    upgrade.houseLevelRewardInfos = { { rewards = { 1, 2, 3 } }, { rewards = { 1, 2, 3, 4, 5, 6 } } }
    function upgrade:AllRewardsLoaded() return true end
    function upgrade:SetRewards() BlizzardFill(self.rewardPoolLarge, 3) end
    local dashboard = Frame("HousingDashboardFrame")
    dashboard.HouseInfoContent = { ContentFrame = { HouseUpgradeFrame = upgrade } }
    _G.HousingDashboardFrame = dashboard
    addonAcquires = 0
    NS.MajorWindows.Apply("housing")
    Expect(addonAcquires == 0, "the housing dashboard acquired Blizzard pool frames from addon code")
    upgrade:SetRewards()
    Expect(upgrade.rewardPoolLarge.active[1].surfaceSpec ~= nil
        and upgrade.rewardPoolLarge.active[3].surfaceSpec ~= nil,
        "housing reward cards Blizzard acquired were not skinned")
    NS.MajorWindows.Disable("housing")
    _G.HousingDashboardFrame = nil
end)

Section("12.2 housing overview and showcase", function()
    Load("MajorWindows.lua")
    Load("MajorWindowsHousing.lua")
    Load("MajorWindowsItems.lua")
    local fade, apply, gate = NS.Cosmetics.Fade, NS.ControlSkin.ApplyButton, NS.CombatGate.RunOrDefer
    local pending = {}
    NS.CombatGate.RunOrDefer = function(key, callback) pending[key] = callback end
    NS.Cosmetics.Fade = function(region) region.faded = true return true end
    NS.ControlSkin.ApplyButton = function(button, _, spec)
        button.skin = spec
        for _, name in ipairs(spec.regions or {}) do
            if button[name] then NS.Cosmetics.Fade(button[name]) end
        end
        return true
    end
    local function Panel()
        local panel = Frame(nil)
        panel.Background, panel.ButtonBackground = {}, {}
        return panel
    end
    local function List()
        local list = Panel()
        local box = Frame(nil)
        list.ScrollBox = box
        box.rows, box.listeners, box.registrations = {}, {}, 0
        function box:RegisterCallback(event, callback, owner)
            Check(event == "OnInitializedFrame", "housing watched rows before initialization")
            self.listeners[owner] = callback
            self.registrations = self.registrations + 1
        end
        function box:UnregisterCallback(_, owner) self.listeners[owner] = nil end
        function box:ForEachFrame(visit) for _, row in ipairs(self.rows) do visit(row) end end
        function box:Populate(row)
            self.rows = { row }
            for owner, callback in pairs(self.listeners) do callback(owner, row) end
        end
        return list
    end
    local dashboard, showcase, houses, entries = Frame("HousingDashboardFrame"), Panel(), List(), List()
    local overview = { ShowcaseOverview = showcase, HousesOverview = houses, OverlayFrame = { Divider = {}, FiligreeBL = {} } }
    dashboard.HouseInfoContent = { ContentFrame = { OverviewFrame = overview } }
    local detail = { OverviewFrame = Panel(), ShowcaseListFrame = entries, OverlayFrame = { DividerBL = {}, FiligreeTL = {} } }
    dashboard.ShowcaseContent = detail
    dashboard.CatalogContent, dashboard.CollectionContent = Panel(), Panel()
    for _, key in ipairs({ "HouseInfo", "Catalog", "Collection", "Showcase" }) do
        local tab = Panel()
        tab.Icon, tab.SelectedTexture, tab.HighlightTexture = {}, {}, {}
        dashboard[key .. "TabButton"] = tab
        dashboard[key .. "Content"].shown = key == "HouseInfo"
    end
    _G.HousingDashboardFrame = dashboard
    _G.HousingVisitCodeFrame, _G.HousingSubmitShowcaseFrame, _G.HousingViewShowcaseSubmissionFrame = Panel(), Panel(), Panel()
    HousingVisitCodeFrame.Header, HousingSubmitShowcaseFrame.DecorativeFoliage, HousingViewShowcaseSubmissionFrame.LikesIcon = {}, {}, {}
    local pool, hooks = CardPool(), 0
    showcase.showcaseButtonPool = pool
    function showcase:GetScript(script) if script == "OnEvent" then return BlizzardFill end end
    function showcase:HookScript(script, hook)
        Check(script == "OnEvent", "unexpected showcase hook")
        hooks, self.afterEvent = hooks + 1, hook
    end
    local house, bar = Panel(), Panel()
    bar.BarFill, bar.Frame = {}, {}
    house.InitiativeInfoFrame = { ProgressBar = bar, ActiveFlag = Panel(), RewardsChest = { Chest = {} } }
    house.TeleportToHouseButton = { Icon = {} }
    houses.ScrollBox.rows = { house }
    addonAcquires = 0
    BlizzardFill(pool, 1)
    pool.active[1].Texture = {}
    NS.MajorWindows.Apply("housing122")
    NS.MajorWindows.Apply("housing122")
    Expect(houses.surfaceSpec and showcase.surfaceSpec and houses.Background.faded and showcase.Background.faded
        and overview.OverlayFrame.Divider.faded and overview.OverlayFrame.FiligreeBL.faded, "12.2 overview chrome remains")
    Expect(detail.OverviewFrame.ButtonBackground.faded and entries.Background.faded and detail.OverlayFrame.DividerBL.faded
        and detail.OverlayFrame.FiligreeTL.faded, "showcase tab chrome remains")
    Expect(house.surfaceSpec and house.Background.faded and bar.surfaceSpec and bar.Frame.faded and not bar.BarFill.faded
        and not house.InitiativeInfoFrame.ActiveFlag.Background.faded and not house.InitiativeInfoFrame.RewardsChest.Chest.faded
        and not house.TeleportToHouseButton.Icon.faded, "house card must preserve progress, rewards, status and teleport")
    Expect(HousingVisitCodeFrame.Header.faded and HousingSubmitShowcaseFrame.DecorativeFoliage.faded
        and HousingViewShowcaseSubmissionFrame.Background.faded and not HousingViewShowcaseSubmissionFrame.LikesIcon.faded,
        "visit or submission dialog missed, or likes removed")
    local tabs = NS.MajorWindows.indicators
    local home, show = dashboard.HouseInfoTabButton, dashboard.ShowcaseTabButton
    Expect(tabs[home] and tabs[dashboard.CatalogTabButton] and tabs[dashboard.CollectionTabButton] and tabs[show]
        and home.surfaceActive and show.Background.faded and show.SelectedTexture.faded and not show.Icon.faded
        and not show.HighlightTexture.faded, "housing side tabs missing or icons and hover lost")
    if tabs[home] and tabs[show] then
        dashboard.HouseInfoContent.shown, detail.shown = false, true
        tabs[home].scripts.OnHide(tabs[home])
        tabs[show].scripts.OnShow(tabs[show])
        Expect(not home.surfaceActive and show.surfaceActive, "housing selection did not follow showcase")
    end
    Expect(hooks == 1 and houses.ScrollBox.registrations == 1 and entries.ScrollBox.registrations == 1,
        "missing or duplicated housing callbacks")
    Expect(pool.active[1].skin and pool.active[1].Texture.faded, "already active showcase missed")
    local empty, entry = Panel(), Panel()
    entry.Divider, entry.HoverHighlight, entry.LikesFrame = {}, {}, { Icon = {} }
    houses.ScrollBox:Populate(empty)
    entries.ScrollBox:Populate(entry)
    Expect(empty.surfaceSpec and empty.ButtonBackground.faded and entry.surfaceSpec and entry.Divider.faded
        and not entry.HoverHighlight.faded and not entry.LikesFrame.Icon.faded, "new housing rows or hover/likes incorrect")
    entry.Background.faded = false
    entries.ScrollBox:Populate(entry)
    Expect(entry.Background.faded, "recycled listing retained native art")
    local function Receive(count)
        BlizzardFill(pool, count)
        local card = pool.active[count]
        card.Texture, card.TimeRemainingFrame = {}, { TimerIcon = {} }
        if showcase.afterEvent then showcase:afterEvent("ON_SHOWCASE_EVENTS_RECIEVED") end
        return card
    end
    local card = Receive(2)
    Expect(card.skin and card.Texture.faded and card.Divider.faded and not card.TimeRemainingFrame.TimerIcon.faded
        and addonAcquires == 0, "late showcase was not skinned from the native pool")
    locked = true
    local stale, current = Panel(), Panel()
    houses.ScrollBox:Populate(stale)
    houses.ScrollBox:Populate(current)
    local late = Receive(3)
    locked = false
    Expect(not late.skin and not current.surfaceSpec, "housing painted in combat")
    for _, job in pairs(pending) do job() end
    Expect(late.skin and current.surfaceSpec and not stale.surfaceSpec, "housing missed current rows after combat")
    NS.MajorWindows.Disable("housing122")
    Expect(tabs[home] and tabs[show] and not tabs[home].shown and not tabs[show].shown,
        "disabled housing retained selection observers")
    Expect(not next(entries.ScrollBox.listeners) and not next(houses.ScrollBox.listeners)
        and current.surfaceVisible == false and not Receive(4).skin, "disabled housing retained callbacks or surfaces")
    NS.GenericWindows.Disable("housing122")
    NS.Cosmetics.Fade, NS.ControlSkin.ApplyButton, NS.CombatGate.RunOrDefer = fade, apply, gate
    _G.HousingDashboardFrame, _G.HousingVisitCodeFrame, _G.HousingSubmitShowcaseFrame, _G.HousingViewShowcaseSubmissionFrame = nil, nil, nil, nil
end)

Section("micro menu tint read-back", function()
    local previousTimer, queued = C_Timer, {}
    C_Timer = MicroTimers(queued)
    -- Vertex colors read back at 8-bit precision.
    local function Quantize(value) return math.floor(value * 255 + 0.5) / 255 end
    local icon = { r = 1, g = 1, b = 1, a = 1 }
    function icon:GetVertexColor() return self.r, self.g, self.b, self.a end
    function icon:SetVertexColor(r, g, b, a)
        self.r, self.g, self.b, self.a = Quantize(r), Quantize(g), Quantize(b), Quantize(a or 1)
    end
    local bar = Frame("MapkoSkinMicroBar")
    local function Yes() return true end
    local microNS = setmetatable({
        Client = { isForever = false },
        MicroMenuLoadConditions = {},
        DB = { icons = { microMenu = {
            iconStyle = "blizzardIcons", tint = "native", normalOpacity = 0.5, layoutMode = "owned",
            buttonBackground = false, buttonBorder = 0, barBackground = false, barBorder = 0,
        } } },
        MicroMenuVisual = { Prepare = Yes, Apply = Yes, Restore = Yes },
        OwnedMicroBar = {
            Apply = function() return bar, "owned" end,
            GetFrames = function() return bar end,
            TrackHoverButtons = function() end,
            Relayout = Yes,
            Disable = Yes,
            HoverEnter = function() end,
            HoverLeave = function() end,
        },
    }, { __index = NS })
    Load("MicroMenuStates.lua", microNS)
    Load("MicroButtonAppearance.lua", microNS)
    Load("MicroMenu.lua", microNS)
    Load("MicroMenuSettings.lua", microNS)
    local menu = Frame("MicroMenu")
    local container = Frame("MicroMenuContainer")
    function container:Layout() end
    local button = Frame("CharacterMicroButton")
    function button:GetObjectType() return "Button" end
    function button:GetParent() return menu end
    function button:IsShown() return true end
    function button:HookScript() end
    function button:GetNormalTexture() return icon end
    for _, method in ipairs({ "SetPushed", "SetNormal", "OnEnable", "OnDisable" }) do
        button[method] = function() end
    end
    _G.MicroMenu, _G.MicroMenuContainer, _G.CharacterMicroButton = menu, container, button
    microNS.MicroMenuSkin.Apply(menu, "tint")
    Expect(Near(icon.a, 0.5), "the Blizzard micro icon did not take its opacity")
    for _ = 1, 3 do button:SetNormal() end
    table.remove(queued, 1)()
    Expect(Near(icon.a, 0.5), ("state hooks compounded the micro icon opacity to %.3f"):format(icon.a))
    microNS.MicroMenuSkin.Disable()
    Expect(Near(icon.a, 1), "disable did not give the micro icon its native color back")
    -- Monochrome icon colors also desaturate the native icon (the settings of
    -- the pass, MicroMenuStates.ApplyTextureTint); disable restores it.
    icon.desaturated = false
    function icon:IsDesaturated() return self.desaturated end
    function icon:SetDesaturated(value) self.desaturated = value end
    microNS.DB.icons.microMenu.tint = "monochrome"
    microNS.MicroMenuSkin.Apply(menu, "tint")
    Expect(icon.desaturated == true, "a monochrome Micro Bar did not desaturate the Blizzard icon")
    button:SetNormal()
    table.remove(queued, 1)()
    Expect(icon.desaturated == true, "a state hook dropped the monochrome desaturation")
    microNS.MicroMenuSkin.Disable()
    Expect(icon.desaturated == false, "disable did not give the micro icon its native saturation back")
    _G.MicroMenu, _G.MicroMenuContainer, _G.CharacterMicroButton = nil, nil, nil
    C_Timer = previousTimer
end)

Section("static popup hooks", function()
    -- SharedXML button handlers every client has; the adapter post-hooks them.
    _G.UIPanelButton_OnShow = function() end
    _G.UIPanelCloseButton_SetBorderAtlas = function() end
    local popup = Frame("StaticPopup1")
    popup.CloseButton = Frame(nil)
    function popup:SetupButtons() end
    function popup:SetupCloseButton() self.closeSetup = true end
    _G.StaticPopup1 = popup
    local popupNS = setmetatable({ DB = {} }, { __index = NS })
    Load("UIPanelButtons.lua", popupNS)
    popupNS.UIPanelButtons.active = true
    local adopt = NS.WindowActionSkin.AdoptNativeVisual
    NS.WindowActionSkin.AdoptNativeVisual = function() error("contract: popup close raised") end
    local before = #reported
    local ok = pcall(popup.SetupCloseButton, popup, { closeButton = true })
    NS.WindowActionSkin.AdoptNativeVisual = adopt
    Expect(ok and popup.closeSetup and #reported == before + 1,
        "a raising popup skin escaped into Blizzard's StaticPopup setup")
    popupNS.UIPanelButtons.active = false
    _G.StaticPopup1, _G.UIPanelButton_OnShow, _G.UIPanelCloseButton_SetBorderAtlas = nil, nil, nil
end)

Section("owned micro bar", function()
    local previousTimer, queued = C_Timer, {}
    C_Timer = MicroTimers(queued)
    -- Retail and Forever scale MicroMenu by this game rule (0: no factor).
    C_GameRules = { GetGameRuleAsFloat = function() return 0 end }
    Enum = Enum or {}
    Enum.GameRule = Enum.GameRule or { MicrobarScale = 1 }
    -- Widgets with the frame and texture methods the owned bar calls.
    local placements = {}
    local function Noop() end
    local Widget
    local widgetMethods = {
        "SetAllPoints", "EnableMouse", "SetFrameLevel", "SetSize", "SetMovable",
        "SetClampedToScreen", "Hide", "Show", "SetShown", "SetFrameStrata", "RegisterForDrag",
        "RegisterEvent", "RegisterUnitEvent", "UnregisterEvent", "SetAlpha", "ClearAllPoints",
        "SetScale", "SetOverrideScale", "StartMoving", "StopMovingOrSizing", "AddMaskTexture",
        "SetTexture", "SetDesaturated", "SetVertexColor", "SetColorTexture", "SetHeight",
        "SetText", "ResetMicroMenuPosition", "OverrideMicroMenuPosition",
    }
    Widget = function(name, parent)
        local widget = { name = name, parent = parent, scripts = {}, alpha = 1 }
        for _, method in ipairs(widgetMethods) do widget[method] = Noop end
        function widget:GetName() return self.name end
        function widget:GetObjectType() return "Frame" end
        function widget:GetParent() return self.parent end
        function widget:SetParent(newParent) self.parent = newParent end
        function widget:GetFrameLevel() return 0 end
        function widget:IsShown() return true end
        function widget:GetAlpha() return self.alpha end
        function widget:SetAlpha(alpha) self.alpha = alpha end
        function widget:SetPoint() placements[self] = (placements[self] or 0) + 1 end
        function widget:SetScript(script, callback) self.scripts[script] = callback end
        function widget:HookScript(script, callback) self.scripts[script] = callback end
        function widget:CreateTexture() return Widget() end
        function widget:CreateMaskTexture() return Widget() end
        function widget:CreateFontString() return Widget() end
        return widget
    end

    local surfaces, attaches, prepares = {}, 0, 0
    local microNS = setmetatable({
        Client = { isForever = false, SupportsEvent = function() return true end },
        SuiteCore = function() return { HostBridge = { EditModeAPI = Noop } } end,
        MicroMenuLoadConditions = {},
        DB = { icons = { microMenu = {
            iconStyle = "blizzardIcons", tint = "native", layoutMode = "owned", locked = true,
            buttonBackground = true, buttonBorder = 1, barBackground = false, barBorder = 0,
        } } },
        MicroMenuVisual = {
            HealthGate = function() end, FollowBarAlpha = function() end,
            Prepare = function() prepares = prepares + 1; return true end,
            Apply = function() return true end,
            Restore = function() return true end,
        },
        Registry = {
            GetSurface = function(target) return surfaces[target] end,
            AddListener = function() end,
            RemoveListener = function() end,
        },
        Surface = {
            Attach = function(target, spec)
                attaches = attaches + 1
                local surface = surfaces[target] or {}
                surface.spec, surface.visible = spec, true
                surfaces[target] = surface
                return surface
            end,
            SetVisible = function(target, visible)
                if surfaces[target] then surfaces[target].visible = visible end
                return true
            end,
        },
    }, { __index = NS })

    local createFrame, uiParent = CreateFrame, UIParent
    local created = {}
    CreateFrame = function(_, name, parent)
        local widget = Widget(name, parent)
        created[#created + 1] = widget
        return widget
    end
    UIParent = Widget("UIParent")
    -- Retail and Forever keep MicroMenu's frame level when reparenting it.
    local frameUtil = FrameUtil
    FrameUtil = { SetParentMaintainRenderLayering = function(frame, parent) frame:SetParent(parent) end }
    for _, file in ipairs({ "OwnedMicroBarLayout.lua", "OwnedMicroBarVisibility.lua", "OwnedMicroBarEditMode.lua",
        "OwnedMicroBar.lua" }) do
        Load(file, microNS)
    end
    local eventFrame = created[1]
    Load("MicroMenuStates.lua", microNS)
    Load("MicroButtonAppearance.lua", microNS)
    Load("MicroMenu.lua", microNS)
    Load("MicroMenuSettings.lua", microNS)

    local container = Widget("MicroMenuContainer")
    function container:Layout() end
    local root = Widget("MicroMenu", container)
    function root:Layout() end
    _G.MicroMenu, _G.MicroMenuContainer = root, container
    local buttons = {}
    for index, name in ipairs({ "CharacterMicroButton", "QuestLogMicroButton" }) do
        local button = Widget(name, root)
        function button:GetObjectType() return "Button" end
        for _, method in ipairs({ "SetPushed", "SetNormal", "OnEnable", "OnDisable" }) do
            button[method] = Noop
        end
        button.Background, button.PushedBackground = Widget(), Widget()
        _G[name] = button
        buttons[index] = button
    end
    function root:GetChildren() return buttons[1], buttons[2] end
    -- Blizzard_HelpFrame creates the help ticket button at startup on every client.
    local help = Widget("HelpOpenWebTicketButton")
    local helpPoint
    function help:SetPoint(...) helpPoint = { ... } end
    _G.HelpOpenWebTicketButton = help

    local skinApi = microNS.MicroMenuSkin
    skinApi.Apply(root, "owned")
    local bar = microNS.OwnedMicroBar.GetFrames()
    Expect(root.parent == bar and prepares == 2, "the owned Micro Bar did not take the menu")

    -- A native state hook keeps the plate the full pass attached.
    attaches = 0
    buttons[1]:SetPushed()
    assert(table.remove(queued, 1), "native button state did not queue its visual refresh")()
    Expect(attaches == 0, "a Micro Bar state hook built and attached a new button plate")

    -- Combat end with nothing deferred keeps the bar where it is: combat
    -- moved nothing (suite_skin_micro_bar_combat_end_contract.lua).
    attaches, prepares = 0, 0
    for widget in pairs(placements) do placements[widget] = nil end
    eventFrame.scripts.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
    Expect(prepares == 0 and attaches == 0 and next(placements) == nil,
        "combat end with nothing deferred placed or re-skinned the owned Micro Bar")
    -- A loading screen or a pet battle only place the bar again.
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PET_BATTLE_CLOSE" }) do
        eventFrame.scripts.OnEvent(eventFrame, event)
    end
    Expect(prepares == 0 and attaches == 0,
        "a loading screen re-skinned the owned Micro Bar instead of placing it again")
    Expect((placements[bar] or 0) > 0 and (placements[root] or 0) > 0,
        "a loading screen did not place the owned Micro Bar again")
    -- Once Blizzard has taken the menu back, the bar takes it and skins it again.
    root.parent = container
    eventFrame.scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
    Expect(root.parent == bar and prepares == 2, "the owned Micro Bar did not take the menu back")

    -- MicroMenu:Layout runs inside Blizzard's calls: a raising grid pass is
    -- reported and Blizzard's caller goes on.
    function root:ClearAllPoints() error("contract: owned grid raised") end
    local before = #reported
    local ok = pcall(root.Layout, root)
    root.ClearAllPoints = Noop
    Expect(ok and #reported == before + 1, "a raising owned grid pass escaped into MicroMenu:Layout")

    -- On Retail (MicroMenuPositionEnum) the help ticket button follows the
    -- screen quadrant of the owned bar, not the saved anchor (bottom right
    -- by default): with the bar in the top left it sits below the left edge
    -- button.
    _G.MicroMenuPositionEnum = {}
    buttons[1].layoutIndex, buttons[2].layoutIndex = 1, 2
    buttons[1].GetCenter = function() return 10, 10 end
    buttons[2].GetCenter = function() return 50, 10 end
    function bar:GetCenter() return 100, 700 end
    function UIParent:GetCenter() return 500, 400 end
    Expect(microNS.OwnedMicroBar.Relayout(root) and helpPoint and helpPoint[2] == buttons[2]
        and helpPoint[5] == -25, "the help ticket button did not follow the owned bar's quadrant")
    _G.HelpOpenWebTicketButton, _G.MicroMenuPositionEnum = nil, nil

    skinApi.Disable()
    CreateFrame, UIParent, FrameUtil = createFrame, uiParent, frameUtil
    C_Timer = previousTimer
    _G.MicroMenu, _G.MicroMenuContainer = nil, nil
    _G.CharacterMicroButton, _G.QuestLogMicroButton = nil, nil
end)

Section("world map", function()
    local stable, mark = {}, NS.ControlSkin.MarkFixedButtonSpec
    NS.ControlSkin.MarkFixedButtonSpec = function(spec, reuse)
        if reuse then stable[spec] = true end
        return spec
    end
    Load("WorldMapQuests.lua")
    Load("WorldMap.lua")
    NS.ControlSkin.MarkFixedButtonSpec = mark
    local calls, restore = CountingApplyFrame()
    local navSkins = 0
    local applyButton = NS.ControlSkin.ApplyButton
    local navSpecs, repairs = {}, 0
    local wasWarm, repair = NS.ControlSkin.IsWarm, NS.ControlSkin.RepairBindings
    NS.ControlSkin.IsWarm = function(button, owner, spec) return navSpecs[button] == spec and stable[spec] end
    NS.ControlSkin.RepairBindings = function() repairs = repairs + 1 return true end
    NS.ControlSkin.ApplyButton = function(button, owner, spec)
        navSpecs[button] = spec
        navSkins = navSkins + 1
        return {}
    end
    -- QuestMapFrame.QuestsFrame.ScrollFrame (QuestScrollFrame) owns the row
    -- pools; QuestLogQuests_Update releases and refills them.
    local contents = Frame(nil)
    local scroll = Frame("QuestScrollFrame", { contents })
    local quests = Frame(nil, { scroll })
    quests.ScrollFrame = scroll
    local questLog = Frame("QuestMapFrame", { quests })
    questLog.QuestsFrame = quests
    function contents:GetParent() return scroll end
    function scroll:GetParent() return quests end
    function quests:GetParent() return questLog end
    local activeRows = {}
    scroll.titleFramePool = {
        EnumerateActive = function() return pairs(activeRows) end,
    }
    local function AcquireRow()
        local row = Frame(nil)
        function row:GetObjectType() return "Button" end
        function row:GetFontString() return {} end
        function row:GetParent() return contents end
        contents.children[#contents.children + 1] = row
        activeRows[row] = true
        return row
    end
    local rowAttaches = {}
    local countingAttach = NS.Surface.Attach
    NS.Surface.Attach = function(target, ...)
        rowAttaches[target] = (rowAttaches[target] or 0) + 1
        return countingAttach(target, ...)
    end
    local function Outlined(row)
        return row.surfaceSpec ~= nil and row.surfaceSpec.role == "button"
    end
    _G.QuestLogQuests_Update = function() end
    local firstRow = AcquireRow()
    local map = Frame("WorldMapFrame")
    function map:HookScript(key, callback) self.scripts = self.scripts or {} self.scripts[key] = callback end
    map.visible = true
    function map:IsVisible() return self.visible end
    function map:IsShown() return self.visible end
    map.QuestLog = questLog
    map.NavBar = Frame(nil)
    map.NavBar.navList = { Frame("HomeButton") }
    -- WorldMapNavBarMixin:Refresh runs on every map change. NavigationBar.lua
    -- frees the whole path and takes the buttons back last in, first out.
    local freeCrumbs, openMap = {}, 1
    function map.NavBar:Refresh()
        local list = self.navList
        for index = 2, #list do freeCrumbs[#freeCrumbs + 1], list[index] = list[index], nil end
        for index = 2, openMap do list[index] = table.remove(freeCrumbs) or Frame("Crumb" .. index) end
    end
    NS.WorldMapSkin.Apply(map, "map")
    Expect(calls[questLog] == 1, "the world map quest log was not skinned")
    Expect(Outlined(firstRow), "a quest log row did not get its hover outline")
    -- Opening the map again keeps what this skin generation applied; the
    -- navigation bar, which the new map can rebuild, is refreshed.
    navSkins = 0
    NS.WorldMapSkin:OnWorldMapShown()
    Expect(calls[questLog] == 1 and navSkins == 0 and repairs == 1,
        "reopening the world map repeated its full pass or skipped the navigation bar")

    local nav = map.NavBar.navList
    local first = nav[1]
    Expect(stable[navSpecs[first]] and navSpecs[first].active, "unchanged navigation used a cold paint spec")
    nav[2] = Frame("Second")
    NS.WorldMapSkin:OnWorldMapShown()
    Expect(stable[navSpecs[first]] and not navSpecs[first].active and navSpecs[nav[2]].active,
        "extending the breadcrumb retained the previous selection")
    nav[2] = Frame("Replacement")
    NS.WorldMapSkin:OnWorldMapShown()
    Expect(navSpecs[nav[2]].active, "a same-length replacement did not receive the selected style")
    NS.ControlSkin.RepairBindings = function() return false end
    navSkins = 0
    NS.WorldMapSkin:OnWorldMapShown()
    Expect(navSkins == 2, "a failed breadcrumb repair did not fall back to the full control owner")
    NS.ControlSkin.RepairBindings = function() repairs = repairs + 1 return true end
    local function ExpectPath(message)
        for index, button in ipairs(nav) do
            local spec = navSpecs[button]
            Expect(spec and spec.active == (index == #nav), message .. " (crumb " .. index .. " of " .. #nav .. ")")
        end
    end
    local function GoTo(depth)
        openMap, navSkins, repairs = depth, 0, 0
        map.NavBar:Refresh()
    end
    GoTo(4)
    ExpectPath("entering a deeper map kept Blizzard's or the previous breadcrumb look")
    GoTo(2)
    ExpectPath("zooming the open map out marked the wrong breadcrumb")
    local immediate, jobs = NS.Registry.QueueJob, {}
    NS.Registry.QueueJob = function(job) jobs[job] = true end
    local function RunJobs()
        for job in pairs(jobs) do jobs[job] = nil; job() end
    end
    NS.Client.isForever = true
    GoTo(3)
    Expect(navSkins == 0 and repairs == 0, "Forever painted the breadcrumbs inside Blizzard's map change")
    RunJobs()
    ExpectPath("a Forever map change left the wrong breadcrumb look")
    NS.Client.isForever = false
    locked = true
    GoTo(5)
    Expect(navSkins == 0 and repairs == 0, "the breadcrumbs were painted in combat")
    locked = false
    RunJobs()
    ExpectPath("a map change in combat was not caught up after it")
    -- OnShow changes the map before the open callback, which paints the path.
    map.visible = false
    map.scripts.OnHide(map)
    GoTo(3)
    map.visible = true
    GoTo(4)
    Expect(navSkins == 0 and repairs == 0, "a closed or opening map painted its breadcrumbs before the open callback")
    locked = true
    NS.WorldMapSkin:OnWorldMapShown()
    locked = false
    RunJobs()
    ExpectPath("a map opened in combat kept its old breadcrumbs after it")
    NS.Registry.QueueJob = immediate
    -- QuestLogQuests_Update repaints reused titles in Blizzard's gold; the
    -- skin's yellow follows on every update, not only on the first pass.
    yellowFrames = {}
    _G.QuestLogQuests_Update()
    Expect(yellowFrames[firstRow] == true, "a reused quest row kept Blizzard's gold after an update")
    yellowFrames = nil

    -- While the map is closed, Blizzard's quest log update acquires a row its
    -- pool had to create; it has its outline once the map opens again.
    local closedRow = AcquireRow()
    local firstAttaches = rowAttaches[firstRow]
    map.visible = false
    _G.QuestLogQuests_Update()
    Expect(not Outlined(closedRow), "a hidden map skinned a new quest row")
    map.visible = true
    NS.WorldMapSkin:OnWorldMapShown()
    Expect(Outlined(closedRow), "a quest row created while the map was closed had no outline after reopening")
    Expect(rowAttaches[firstRow] == firstAttaches and calls[questLog] == 1,
        "a quest log update skinned known rows again or repeated the full pass")
    -- Hold the registry job through lockdown, as the real registry does.
    local queueJob, deferred = NS.Registry.QueueJob
    NS.Registry.QueueJob = function(job) deferred = job end
    local combatRow = AcquireRow()
    locked = true
    _G.QuestLogQuests_Update()
    Expect(not Outlined(combatRow), "a quest row was skinned in combat")
    locked = false
    if deferred then NS.Safety.Dispatch(deferred) end
    Expect(Outlined(combatRow), "a combat quest row had no outline after unlock")
    deferred = nil
    -- Blizzard returns before the queued paint. A raising row is reported
    -- through the registry's job boundary.
    local raisingRow = AcquireRow()
    function raisingRow:GetObjectType() error("contract: quest row raised") end
    local before = #reported
    local updated = pcall(_G.QuestLogQuests_Update)
    NS.Registry.QueueJob = queueJob
    Expect(updated and deferred and #reported == before, "quest paint ran inside QuestLogQuests_Update")
    if deferred then NS.Safety.Dispatch(deferred) end
    Expect(#reported == before + 1, "a queued quest-row paint error went unreported")
    activeRows[raisingRow] = nil
    table.remove(contents.children)
    NS.Surface.Attach = countingAttach

    for owner, callback in pairs(listeners) do callback(owner, "theme", "look") end
    NS.WorldMapSkin:OnWorldMapShown()
    Expect(calls[questLog] == 2, "a look change did not give the reopened world map a pass")

    -- The quest log's display-mode refresh builds no field lists.
    restore()
    local applyFrame, attach, staticSurface = GenericWindows.ApplyFrame, NS.Surface.Attach, { spec = {} }
    GenericWindows.ApplyFrame = function() return true end
    NS.Surface.Attach = function() return staticSurface end
    NS.WorldMapSkin:OnQuestLogModeChanged()
    collectgarbage("collect")
    collectgarbage("stop")
    local memory = collectgarbage("count")
    for _ = 1, 200 do NS.WorldMapSkin:OnQuestLogModeChanged() end
    local grown = collectgarbage("count") - memory
    collectgarbage("restart")
    GenericWindows.ApplyFrame, NS.Surface.Attach = applyFrame, attach
    Expect(grown < 1, ("the quest log refresh allocated %.1f KB for 200 passes"):format(grown))

    -- Rows the quest log pass did not reach (beyond its depth, or past its
    -- node limit) are not taken for skinned: the next update skins them.
    -- Frames whose GetParent follows their children lists.
    local function Linked(frame)
        for _, child in ipairs(frame.children) do
            function child:GetParent() return frame end
            Linked(child)
        end
        return frame
    end
    local function QuestMap(name, rowParent, row)
        local mapRows = { [row] = true }
        local mapScroll = Frame(name .. "Scroll", { rowParent })
        mapScroll.titleFramePool = { EnumerateActive = function() return pairs(mapRows) end }
        local mapQuests = Frame(nil, { mapScroll })
        mapQuests.ScrollFrame = mapScroll
        local mapLog = Linked(Frame(name .. "QuestLog", { mapQuests }))
        mapLog.QuestsFrame = mapQuests
        local mapFrame = Frame(name)
        function mapFrame:HookScript(key, callback) self.scripts = self.scripts or {} self.scripts[key] = callback end
        function mapFrame:IsVisible() return true end
        mapFrame.QuestLog = mapLog
        return mapFrame
    end
    local function QuestRow()
        local row = Frame(nil)
        function row:GetObjectType() return "Button" end
        function row:GetFontString() return {} end
        return row
    end
    local deepRow = QuestRow()
    local deepMap = QuestMap("ContractDeepMap",
        Frame(nil, { Frame(nil, { Frame(nil, { Frame(nil, { deepRow }) }) }) }), deepRow)
    NS.WorldMapSkin.Apply(deepMap, "deep-map")
    local wideRow = QuestRow()
    local fillers = {}
    for index = 1, 430 do fillers[index] = Frame(nil) end
    fillers[#fillers + 1] = wideRow
    local wideMap = QuestMap("ContractWideMap", Frame(nil, fillers), wideRow)
    NS.WorldMapSkin.Apply(wideMap, "wide-map")
    _G.QuestLogQuests_Update()
    Expect(Outlined(deepRow), "a quest row beyond the quest log pass's depth was taken for skinned")
    Expect(Outlined(wideRow), "a quest row past the quest log pass's node limit was taken for skinned")
    NS.WorldMapSkin.Disable(deepMap, "deep-map")
    NS.WorldMapSkin.Disable(wideMap, "wide-map")
    NS.WorldMapSkin.Disable(map, "map")
    NS.ControlSkin.IsWarm, NS.ControlSkin.RepairBindings = wasWarm, repair
    NS.ControlSkin.ApplyButton = applyButton
    _G.QuestLogQuests_Update = nil
end)

Section("communities column layout", function()
    Load("Communities.lua")
    NS.Checkmarks.TrackControlTree = function() end
    -- Blizzard_Communities loads at startup; its mixin names the frame events.
    CommunitiesFrameMixin = { Event = { DisplayModeChanged = "DisplayModeChanged", ClubSelected = "ClubSelected" } }
    local communities = Frame("CommunitiesFrame")
    local columns = Frame(nil)
    function columns:LayoutColumns() end
    local raise = false
    columns.columnHeaders = {
        EnumerateActive = function()
            if raise then error("contract: column headers raised") end
            return function() end
        end,
    }
    communities.MemberList = Frame(nil)
    communities.MemberList.ColumnDisplay = columns
    NS.CommunitiesSkin.Apply(communities, "communities")
    raise = true
    local before = #reported
    local ok = pcall(columns.LayoutColumns, columns)
    raise = false
    Expect(ok and #reported == before + 1,
        "a raising column header pass escaped into Blizzard's LayoutColumns")
    -- Another owner takes the frame over: the first owner's skin comes off
    -- with that owner's records.
    local restoreOwner, restored = NS.Cosmetics.RestoreOwner, {}
    NS.Cosmetics.RestoreOwner = function(owner) restored[#restored + 1] = owner end
    NS.CommunitiesSkin.Apply(communities, "communities-other")
    Expect(restored[1] == "communities" and NS.CommunitiesSkin.states[communities].owner == "communities-other",
        "a new Communities owner did not take the previous owner's skin off")
    NS.CommunitiesSkin.Disable(communities, "communities-other")
    NS.Cosmetics.RestoreOwner = restoreOwner
    NS.Checkmarks.TrackControlTree = nil
    CommunitiesFrameMixin = nil
end)

-- GuildRoster.xml: the member dialog's X (TOPRIGHT +3,-4) sits inside the
-- popup's corner while the skin is on, and back at Blizzard's place after.
Section("communities member dialog close", function()
    NS.Checkmarks.TrackControlTree = function() end
    CommunitiesFrameMixin = { Event = { DisplayModeChanged = "DisplayModeChanged", ClubSelected = "ClubSelected" } }
    local communities, detail, close = Frame("CommunitiesFrame"), Frame(nil), Frame(nil)
    close.points = { { "TOPRIGHT", detail, "TOPRIGHT", 3, -4 } }
    function close:GetNumPoints() return #self.points end
    function close:GetPoint(index) return unpack(self.points[index]) end
    function close:ClearAllPoints() self.points = {} end
    function close:SetPoint(...) self.points[#self.points + 1] = { ... } end
    detail.CloseButton, communities.GuildMemberDetailFrame = close, detail
    local function At(x, y)
        local point = close.points[1]
        return #close.points == 1 and point[1] == "TOPRIGHT" and point[2] == detail
            and point[3] == "TOPRIGHT" and point[4] == x and point[5] == y
    end
    NS.CommunitiesSkin.Apply(communities, "member-close")
    NS.CommunitiesSkin:OnDisplayChanged()
    Expect(At(-4, -4), "the member dialog's X still hung past the popup's right edge")
    NS.CommunitiesSkin.Disable(communities, "member-close")
    Expect(At(3, -4), "turning the skin off left the member dialog's X moved")
    NS.CommunitiesSkin.Apply(communities, "member-close")
    close:ClearAllPoints()
    close:SetPoint("TOPRIGHT", detail, "TOPRIGHT", 0, 0)
    NS.CommunitiesSkin.Disable(communities, "member-close")
    Expect(At(0, 0), "turning the skin off moved an X someone else placed since")
    NS.Checkmarks.TrackControlTree, CommunitiesFrameMixin = nil, nil
end)

Section("generic traversal secrets", function()
    -- 12.x getters return secrets; comparing one raises in the client.
    local secretMeta = { __eq = function() error("contract: compared a secret value") end }
    local secretParent = setmetatable({ secret = true }, secretMeta)
    local uiParent = setmetatable(Frame("UIParent"), secretMeta)
    local isSecret, previousParent = issecretvalue, UIParent
    issecretvalue = function(value) return type(value) == "table" and value.secret == true end
    UIParent = uiParent
    local secretChild = setmetatable({ secret = true, reads = 0 }, {
        __index = function(child, key)
            rawset(child, "reads", rawget(child, "reads") + 1)
            return nil
        end,
    })
    local window = Frame("ContractSecretWindow")
    function window:GetParent() return secretParent end
    local ok, applied = pcall(GenericWindows.ApplyFrame, window, "secrets", MODE)
    Expect(ok and applied, "a window with a secret parent was compared or not skinned")
    local parentWindow = Frame("ContractSecretChildren", { secretChild })
    ok, applied = pcall(GenericWindows.ApplyFrame, parentWindow, "secrets", MODE)
    local child = Frame("ContractSecretParentChild")
    function child:GetParent() return secretParent end
    local parentChecked, isParent = pcall(Kit.ParentIs, child, uiParent)
    local descendantChecked, isDescendant = pcall(Kit.IsDescendantOf, child, uiParent, 4)
    issecretvalue, UIParent = isSecret, previousParent
    Expect(ok and applied and rawget(secretChild, "reads") == 0, "the traversal read a secret child")
    Expect(parentChecked and not isParent and descendantChecked and not isDescendant,
        "the adapter kit compared a secret parent")
    GenericWindows.Disable("secrets")
end)

Section("shared checkmark walk and hidden native pages", function()
    local real = setmetatable({ Registry = { AddListener = function() end, RegisterRootFlush = assert } }, { __index = NS })
    assert(loadfile(ColdSource("Core/Checkmarks.lua")))("MSUF_Suite_Skin", real)
    local previous = NS.Checkmarks.TrackFrame
    local tracked = {}
    function real.Checkmarks.TrackButton(frame) tracked[frame] = (tracked[frame] or 0) + 1 end
    NS.Checkmarks.TrackFrame = real.Checkmarks.TrackFrame
    local old = Frame(nil)
    local page = Frame(nil, { old })
    local window = Frame("ContractPageHost", { page })
    local mode = { maxDepth = 3, maxNodes = 20, pages = { "CraftingPage" } }
    window.CraftingPage = page
    function page:GetParent() return window end
    function page:IsShown() return self.shown == true end
    function page:GetScript() return function() end end
    function page:HookScript(event, hook) self[event] = hook end
    GenericWindows.ApplyFrame(window, "pages", mode)
    Expect(window.childReads == 1 and page.childReads == 1 and old.childReads == 1 and tracked[old] == 1,
        "checkmark tracking and traversal queried a child tuple twice")
    local replacement = Frame(nil)
    page.children[1] = replacement
    GenericWindows.ApplyFrame(window, "pages", mode)
    Expect(page.childReads == 1 and type(page.OnShow) == "function" and not tracked[replacement],
        "hidden native page was rescanned or did not schedule its reveal")
    page.shown = true
    if page.OnShow then page:OnShow() end
    Expect(page.childReads == 2 and tracked[replacement] == 1 and replacement.childReads == 1,
        "revealing a cached page missed a same-count replacement")
    page.shown = false
    GenericWindows.ApplyFrame(window, "pages", mode)
    GenericWindows.Disable("pages")
    local reads = page.childReads
    page.shown = true
    if page.OnShow then page:OnShow() end
    Expect(page.childReads == reads, "disabled page retained a reveal pass")
    NS.Checkmarks.TrackFrame = previous
end)

Section("traversal tracks each button once", function()
    -- A parent's Checkmarks child pass tracks every child button, so each
    -- node but the root of a pass skips its own button tracking.
    local tracked, trackFrame = {}, NS.Checkmarks.TrackFrame
    NS.Checkmarks.TrackFrame = function(frame, _, buttonTracked)
        tracked[frame] = buttonTracked == true
    end
    local grandchild = Frame(nil)
    local child = Frame(nil, { grandchild })
    local sibling = Frame(nil)
    local window = Frame("ContractTrackOnceWindow", { child, sibling })
    GenericWindows.ApplyFrame(window, "track-once", MODE)
    Expect(tracked[window] == false and tracked[child] == true and tracked[sibling] == true
        and tracked[grandchild] == true, "a frame pass tracked a child button twice or skipped its root")
    tracked = {}
    GenericWindows.ApplyDescendant(child, "track-once", MODE)
    Expect(tracked[child] == false and tracked[grandchild] == true,
        "a descendant pass skipped the button of its own root")
    local pooledMode = { maxDepth = 3, maxNodes = 16 }
    function child:IsProtected() return self.protected == true, false end
    locked = true
    tracked = {}
    Expect(GenericWindows.ApplyDescendant(child, "track-once", pooledMode) and tracked[child] == false,
        "safe native pooled descendant could not initialize during combat")
    tracked = {}
    Expect(GenericWindows.RefreshDescendant(child, "track-once", pooledMode) and tracked[child] ~= nil,
        "safe native pooled descendant lost its combat recolor")
    child.protected = true
    tracked = {}
    Expect(not GenericWindows.ApplyDescendant(child, "track-once", pooledMode)
        and not GenericWindows.RefreshDescendant(child, "track-once", pooledMode) and next(tracked) == nil,
        "protected descendant entered combat styling")
    child.protected = false
    child.IsVisible = function() return false end
    Expect(not GenericWindows.ApplyDescendant(child, "track-once", pooledMode)
        and not GenericWindows.RefreshDescendant(child, "track-once", pooledMode), "hidden descendant performed combat work")
    child.IsVisible = nil
    locked = false
    NS.Checkmarks.TrackFrame = trackFrame
    GenericWindows.Disable("track-once")
end)

Section("supported clients and shared helpers", function()
    -- The Suite supports Retail and Forever, which both load the Mainline TOC.
    local toc = ReadSource(skin .. "MSUF_Suite_Skin_Mainline.toc")
    Expect(not toc:find("ClientWindows", 1, true) and io.open(skin .. "Adapters/ClientWindows.lua") == nil,
        "the Classic-only client window adapter is still shipped")
    local chromeAt = toc:find("Adapters\\PaperDollChrome.lua", 1, true)
    local panelAt = toc:find("Adapters\\CharacterPanel.lua", 1, true)
    local inspectAt = toc:find("Adapters\\InspectPanel.lua", 1, true)
    Expect(chromeAt and panelAt and inspectAt and chromeAt < panelAt and chromeAt < inspectAt,
        "PaperDollChrome must load before both PaperDoll panels")
    for _, file in ipairs({ "UIPanelButtons", "SemanticHUD", "EquipmentInfo", "CharacterDetails",
        "CharacterStats", "EQoLCharacter", "CharacterPanel", "ChatFrames", "DamageMeter",
        "EditMode", "MacroWindow", "MicroMenu", "MicroMenuStates", "OwnedMicroBar" }) do
        local source = ReadSource(skin .. "Adapters/" .. file .. ".lua")
        Expect(not source:find("local function HasMethod", 1, true)
            and not source:find("local function Accessible", 1, true)
            and not source:find("local function Read(", 1, true)
            and not source:find("local function ReadAlpha", 1, true)
            and not source:find("local function ReadVertex", 1, true)
            and not source:find("local function PublicCall", 1, true)
            and not source:find("local function IsSecret", 1, true),
            file .. " keeps its own copy of a Safety reader")
    end
    Expect(Kit.ReadMethod == nil, "the unused AdapterKit.ReadMethod is still shipped")
    -- Colour comparisons use Safety.SameColor with its shared tolerances.
    for _, file in ipairs({ "QuestText", "EncounterJournal", "ChatFrames", "SharedChrome",
        "AdapterKit" }) do
        local source = ReadSource(skin .. "Adapters/" .. file .. ".lua")
        Expect(not source:find("COLOR_TOLERANCE", 1, true) and not source:find("math.abs", 1, true),
            file .. " keeps its own colour tolerance")
    end
    for _, file in ipairs({ "MicroMenu", "MicroMenuStates", "OwnedMicroBar", "SharedChrome", "AdapterKit" }) do
        Expect(not ReadSource(skin .. "Adapters/" .. file .. ".lua"):find('Call%(%s*[%w_]+,%s*"GetParent"%)'),
            file .. " compares a GetParent result that can be secret")
    end
    -- Stored-colour checks go through the secret-safe Safety.ColorMatches.
    for _, file in ipairs({ "ChatFrames", "QuestText", "AdapterKit", "MicroMenuStates" }) do
        local source = ReadSource(skin .. "Adapters/" .. file .. ".lua")
        Expect(source:find("Safety.ColorMatches", 1, true) ~= nil
            and not source:find("local function SameRGB", 1, true)
            and not source:find("local function ShowsColor", 1, true)
            and not source:find("local function MatchesColor", 1, true)
            and not source:find("local function SameVertex", 1, true),
            file .. " keeps its own colour-match wrapper")
    end
    local microSource = ReadSource(skin .. "Adapters/MicroMenu.lua")
    Expect(not microSource:find("Blizzard keeps ownership of\n-- layout", 1, true)
        and microSource:find("OwnedMicroBar takes the whole MicroMenu", 1, true),
        "the Micro Menu header still says Blizzard owns the layout")
    -- GenericWindows is split into cohesive files in load order.
    local previousAt = 0
    for _, file in ipairs({ "GenericWindows", "GenericWindowsNodes", "GenericWindowsFrames", "GenericWindowsCatalog" }) do
        local at = toc:find("Adapters\\" .. file .. ".lua", 1, true)
        Expect(at and at > previousAt, file .. " is missing from the TOC or out of order")
        previousAt = at or previousAt
        local handle = io.open(skin .. "Adapters/" .. file .. ".lua", "rb")
        local lines = 0
        if handle then
            for _ in handle:read("*a"):gmatch("\n") do lines = lines + 1 end
            handle:close()
        end
        Expect(lines > 0 and lines < 900, file .. (" has %d lines"):format(lines))
    end
end)

-- Split adapters load after the file they build on, and every code file stays
-- below 900 lines (Catalog.lua is the reviewed data table). Retail and Forever
-- APIs are called without existence checks.
Section("adapter file structure", function()
    local toc = ReadSource(skin .. "MSUF_Suite_Skin_Mainline.toc")
    local order = {}
    for file in toc:gmatch("Adapters\\([%w_]+)%.lua") do order[#order + 1] = file end
    local position = {}
    for index, file in ipairs(order) do position[file] = index end
    for _, chain in ipairs({
        { "Catalog", "CatalogGlass", "AdapterKit", "SharedChrome" },
        { "DeepWindows", "DeepWindowsProfessions" },
        { "MajorWindows", "MajorWindowsHousing", "MajorWindowsProfessions", "MajorWindowsItems" },
        { "OwnedMicroBarLayout", "OwnedMicroBarVisibility", "OwnedMicroBarEditMode", "OwnedMicroBar",
            "MicroMenuStates", "MicroMenu", "MicroMenuSettings" },
    }) do
        for index = 2, #chain do
            Expect(position[chain[index - 1]] and position[chain[index]]
                and position[chain[index - 1]] < position[chain[index]],
                chain[index] .. " is missing from the TOC or loads before " .. chain[index - 1])
        end
    end
    local guards = {
        "type(hooksecurefunc)", "type(CreateFrame)", "_G.C_Timer", "C_Timer and", "C_Item and",
        "not C_Item", "C_TooltipInfo and", "_G.EventRegistry", "not EventRegistry", "_G.EventUtil",
        "not EventUtil", "EventUtil and", "type(_G.SetPortraitTexture)", "type(_G.IsInInstance)",
        "type(_G.RegisterStateDriver)", "type(_G.UnregisterStateDriver)", "GameTooltip and",
        "not GameTooltip", "type(UpdateUIPanelPositions)", "type(GetInventoryItemLink)", "type(_G.",
    }
    for _, file in ipairs(order) do
        local source = ReadSource(skin .. "Adapters/" .. file .. ".lua")
        local _, lines = source:gsub("\n", "")
        Expect(file == "Catalog" or lines < 900, file .. (" has %d lines"):format(lines))
        if file ~= "AdapterKit" and file ~= "Blizzard" and source:find("NS.AdapterKit", 1, true) then
            Expect(position[file] > position.AdapterKit, file .. " reads AdapterKit before it loads")
        end
        if file ~= "Blizzard" then
            for _, guard in ipairs(guards) do
                Expect(not source:find(guard, 1, true), file .. " still checks that " .. guard .. " exists")
            end
            -- Parents of foreign frames can be secret: Safety.Read or Kit.ParentIs.
            Expect(not source:find('Call%(%s*[%w_]+,%s*"GetParent"%)'),
                file .. " reads a parent that can be secret without Safety.Read")
        end
    end
    Expect(not ReadSource(skin .. "Adapters/SharedChrome.lua"):find("function AdapterKit.", 1, true),
        "SharedChrome.lua defines AdapterKit helpers again")
    for _, file in ipairs({ "EncounterJournal", "PlayerSpells" }) do
        Expect(not ReadSource(skin .. "Adapters/" .. file .. ".lua"):find("local function SkinSearchBox", 1, true),
            file .. " keeps its own search box skin")
    end

    -- The shared search box skin: one input look, reversible text colors.
    local skinned
    local applySearchBox = NS.ControlSkin.ApplySearchBox
    NS.ControlSkin.ApplySearchBox = function(box, owner, spec)
        skinned = { box = box, owner = owner, role = spec.role, height = spec.pillHeight }
        return {}
    end
    local box, placeholder = Text(0.9, 0.9, 0.9), Text(0.5, 0.5, 0.5)
    box.Instructions = placeholder
    local context = { owner = "search", textColors = Kit.NewTextColors() }
    Kit.SkinSearchBox(context, box)
    NS.ControlSkin.ApplySearchBox = applySearchBox
    Expect(skinned and skinned.box == box and skinned.owner == "search" and skinned.role == "input"
        and skinned.height == 28 and box.color[1] == 1 and placeholder.color[1] == 1,
        "the shared search box skin did not style the box and its placeholder")
    Kit.RestoreTextColors(context.textColors)
    Expect(box.color[1] == 0.9 and placeholder.color[1] == 0.5,
        "the shared search box skin did not restore the native text colors")
end)

local function CheckItemReferenceCaption(isForever)
    local priorTooltip, priorLockdown, priorFlavor = ItemRefTooltip, InCombatLockdown, NS.Client.isForever
    local priorCaption, priorCreate = MSUFSuite.WindowCaption, CreateFrame
    NS.Client.isForever = isForever
    local tooltip = Frame("ItemRefTooltip")
    function tooltip:IsVisible() return self.shown == true end
    function tooltip:HookScript() end
    local close = Frame(nil)
    function close:GetParent() return tooltip end
    function close:GetFrameLevel() return 510 end
    function close:IsShown() return true end
    local hooks = {}
    function close:HookScript(script, callback) hooks[script] = callback end
    tooltip.CloseButton, ItemRefTooltip = close, tooltip

    local cell, alpha, panelCalls, hides = nil, 1, 0, 0
    function tooltip:Hide()
        assert(not self:IsProtected(), "protected tooltip was hidden")
        self.shown = false
        hides = hides + 1
    end
    function tooltip:IsProtected() return self.protected, self.protected end
    -- ItemRef.xml calls HideUIPanel, which refuses an insecure combat call.
    local function NativeClick()
        panelCalls = panelCalls + 1
        if not locked then tooltip:Hide() end
    end
    close.OnClick = NativeClick
    function close:SetScript() error("the native click handler was replaced") end
    CreateFrame = function(kind, name, parent)
        assert(name == nil and parent == nil)
        assert(not cell, "the caption was recreated")
        cell = NewFrame()
        function cell:EnableMouse(enabled) self.mouseEnabled = enabled end
        function cell:RegisterForClicks(button) self.clickButton = button end
        function cell:SetAllPoints(relative) self.relative = relative end
        function cell:SetFrameLevel(level) self.level = level end
        function cell:SetShown(shown) self.shown = shown end
        return cell
    end
    MSUFSuite.WindowCaption = { SetKind = function() end, Dress = function(frame, kind) frame.kind = kind end }
    local function Ignore() end
    local module, addonLoaded, captionOwner
    local config = { configured = true }
    -- The generic catalog retains window focus. Tooltip Appearance owns the X
    -- through Enable / its native ADDON_LOADED handler / Disable.
    local appearance = {
        Client = NS.Client, Safety = NS.Safety, SuiteCore = function() return MSUFSuite end,
        NS = { SharedMedia = Ignore, Registry = { AddListener = Ignore }, Skin = { TooltipAppearanceChanged = Ignore } },
        Suite = { Config = function() return config end, Install = function(id, value)
            assert(id == "tooltipAppearance"); module = value
        end },
        TooltipChrome = { Apply = function() return true end, DisableOwner = Ignore },
        ItemTooltipCard = { Refresh = Ignore }, LootTooltipRows = { Apply = Ignore, Disable = Ignore },
        TooltipPalette = { Title = Ignore }, Surface = { RefreshMedia = Ignore }, RefreshPalette = Ignore,
        Cosmetics = {
            Fade = function(target, source)
                assert(target == close and source and (not captionOwner or source == captionOwner))
                captionOwner, alpha = source, 0
                return true
            end,
            Restore = function(target, source)
                assert(target == close and source == captionOwner)
                alpha = 1
            end,
        },
    }
    local folder = root .. "/MSUF_Suite_Tooltips/"
    assert(loadfile(folder .. "ItemReference.lua"))("MSUF_Suite_Tooltips", appearance)
    assert(loadfile(folder .. "Appearance.lua"))("MSUF_Suite_Tooltips", appearance)
    module.context = { Event = function(_, name, callback)
        assert(name == "ADDON_LOADED"); addonLoaded = callback
    end }
    InCombatLockdown = function() return locked end
    locked = true
    tooltip.shown = true
    function close:IsProtected() return true, true end
    module.active = true
    module:Enable()
    Expect(not cell and alpha == 1, "an explicitly protected item reference button was modified")
    function close:IsProtected() return false, false end
    addonLoaded(nil, "ADDON_LOADED", "Blizzard_UIPanels_Game")
    Expect(cell and cell.kind == "close" and cell.relative == close and cell.level == 511 and cell.shown
        and cell.mouseEnabled == true and cell.clickButton == "LeftButtonUp" and alpha == 0,
        "the first combat item link did not get a clickable caption")
    if cell then
        local function ClickX()
            if cell.shown and cell.mouseEnabled then cell.scripts.OnClick(cell)
            else close.OnClick() end
        end
        Expect(close.OnClick == NativeClick and not hooks.OnClick, "the native handler was altered")
        ClickX()
        Expect(hides == 1 and not tooltip.shown and panelCalls == 0, "the Suite X did not close the tooltip in combat")
        hooks.OnHide()
        Expect(not cell.shown, "a hidden native button left its caption visible")
        tooltip.shown = true
        hooks.OnShow()
        Expect(cell.shown, "combat reopening lost the caption")
        tooltip.protected = true
        ClickX()
        Expect(tooltip.shown and hides == 1, "the Suite X tried to hide a protected tooltip")
        tooltip.protected = false
        locked = false
        ClickX()
        Expect(hides == 2 and not tooltip.shown and panelCalls == 0, "the Suite X did not close the tooltip out of combat")
    end
    locked = false
    module.active = false
    module:Disable()
    if cell then
        hooks.OnShow()
        tooltip.shown = true
        if cell.scripts.OnClick then cell.scripts.OnClick(cell) end
        Expect(tooltip.shown and hides == 2, "a disabled caption closed the tooltip")
    end
    Expect(cell and not cell.shown and alpha == 1, "disabling the skin did not restore the native X")
    ItemRefTooltip, InCombatLockdown, NS.Client.isForever = priorTooltip, priorLockdown, priorFlavor
    MSUFSuite.WindowCaption, CreateFrame = priorCaption, priorCreate
end

Section("chat item reference closes through its Suite caption in combat", function()
    CheckItemReferenceCaption(false)
    CheckItemReferenceCaption(true)
end)


Section("hidden windows defer cosmetic work until visible", function()
    local function Window(name)
        local frame = Frame(name)
        frame.shown, frame.parentShown, frame.hooks = false, true, {}
        function frame:IsShown() return self.shown end
        function frame:IsVisible() return self.shown and self.parentShown end
        function frame:HookScript(script, callback)
            self.hooks[script] = self.hooks[script] or {}
            table.insert(self.hooks[script], callback)
        end
        function frame:Display(shown)
            self.shown = shown
            if shown then
                if self.beforeShow then self.beforeShow(self) end
                for _, callback in ipairs(self.hooks.OnShow or {}) do callback(self) end
            end
        end
        return frame
    end
    local function Paints() return counters.attach + counters.yellow end
    do
        local oldGossip, oldMail, oldUI = GossipFrame, MailFrame, UIParent
        local previousLoaded, loaded = NS.Client.IsAddOnLoaded, false
        local ensure, attach = NS.Surface.Ensure, NS.Surface.Attach
        UIParent = { GetWidth = function() return 1280 end, GetHeight = function() return 720 end }
        local function Sized(name, width)
            local window = Window(name)
            window.width = width
            function window:GetWidth() return self.width end
            function window:GetHeight() return 420 end
            function window:GetParent() return UIParent end
            return window
        end
        GossipFrame, MailFrame = Sized("GossipFrame", 380), Sized("MailFrame", 400)
        local paints = {}
        NS.Surface.Attach = function(frame, spec)
            paints[frame] = (paints[frame] or 0) + 1
            return attach(frame, spec)
        end
        NS.Surface.Ensure = function(frame, spec, prepare)
            if frame.surfaceSpec == spec and (frame.surfaceVisible ~= false or frame.prepared) then
                if not prepare and frame.prepared then frame.surfaceVisible, frame.prepared = true, nil end
                return {}
            end
            local surface = NS.Surface.Attach(frame, spec)
            if prepare then frame.surfaceVisible, frame.prepared = false, true end
            return surface
        end
        NS.Client.IsAddOnLoaded = function(addon) return addon ~= "Blizzard_MailFrame" or loaded end
        GenericWindows.ApplyAll("initialized-shells")
        Expect(paints[GossipFrame] == 1 and not paints[MailFrame],
            "ApplyAll did not prepare the loaded hidden shell independently of LoD")
        loaded = true
        genericLoadFrame.scripts.OnEvent(genericLoadFrame, "ADDON_LOADED", "Blizzard_MailFrame")
        Expect(paints[MailFrame] == 1 and MailFrame.childReads == 0,
            "an available LoD shell waited for first show or traversed unpopulated children")
        local child = Frame("NewGossipChild", {Frame(nil)})
        GossipFrame.children = {child}
        GossipFrame:Display(true)
        local visited = child.childReads
        Expect(paints[GossipFrame] == 1 and visited > 0,
            "first show repeated shell painting or missed newly created content")
        GossipFrame:Display(false)
        GossipFrame:Display(true)
        Expect(paints[GossipFrame] == 1 and child.childReads == visited,
            "a warm reopen repeated a completed shell or content traversal")
        local tiny, full, protected = Sized("TinyShell", 1), Sized("FullShell", 1280), Sized("ProtectedShell", 400)
        function full:GetHeight() return 720 end
        function protected:IsProtected() return true, true end
        GenericWindows.ApplyEntry({id="unsafe-shells", category="quest", frames={tiny, full, protected}}, "initialized-shells")
        Expect(not paints[tiny] and not paints[full] and not paints[protected], "cold pass decorated an unsafe root")
        tiny.width = 300
        tiny:Display(true)
        Expect(paints[tiny] == 1, "deferred skin did not recover when usable geometry appeared")
        local resized = Sized("ResizedShell", 400)
        GenericWindows.ApplyEntry({id="resized-shell", category="quest", frames={resized}}, "initialized-shells")
        resized.width = 1280
        function resized:GetHeight() return 720 end
        resized:Display(true)
        Expect(resized.surfaceVisible == false, "first show did not suppress a hidden shell that grew to fullscreen")
        resized.width = 420
        for _, fn in ipairs(resized.hooks.OnSizeChanged or {}) do fn(resized) end
        Expect(resized.surfaceVisible == true, "valid native resize failed to recover the prepared shell")
        -- Native OnShow/protection ordering can keep the entire catalog entry
        -- deferred until combat ends. No prepared artwork may leak meanwhile.
        local unsafe = Sized("LateProtectedShell", 360)
        GenericWindows.ApplyEntry({id="late-protected-shell", category="quest", frames={unsafe}}, "initialized-shells")
        function unsafe:IsProtected() return self.secure == true, self.secure == true end
        unsafe.width, unsafe.secure, locked = 1280, true, true
        function unsafe:GetHeight() return 720 end
        unsafe:Display(true)
        Expect(unsafe.surfaceVisible == false and unsafe.childReads == 0,
            "fullscreen protected reveal exposed prepared art before its validation")
        locked = false
        local scaled = Sized("ScaledShell", 400)
        function UIParent:GetEffectiveScale() return 1 end
        function scaled:GetEffectiveScale() return self.zoom or 1 end
        GenericWindows.ApplyEntry({id="scaled-shell",category="quest",frames={scaled}}, "initialized-shells")
        scaled.zoom, scaled.width = 2, 640
        scaled:Display(true)
        Expect(scaled.surfaceVisible == false, "a scaled full-screen shell was revealed")
        scaled:Display(false)
        scaled.zoom, scaled.width = 1, 400
        scaled:Display(true)
        Expect(scaled.surfaceVisible == true, "normal native reopen failed to recover the scaled shell")
        UIParent.GetEffectiveScale = nil

        local lateRoot, protectedChild = Sized("LateChildShell",380), Frame("ProtectedNewChild")
        function protectedChild:IsProtected() return true, true end
        GenericWindows.ApplyEntry({id="late-child-shell", category="quest", frames={lateRoot}}, "initialized-shells")
        lateRoot.children = { protectedChild }
        locked = true
        lateRoot:Display(true)
        Expect(lateRoot.surfaceVisible == true and protectedChild.childReads == 0 and not protectedChild.surfaceSpec,
            "new protected child blocked valid shell or was painted in combat")
        locked = false
        local held = Sized("CombatShell", 360)
        locked = true
        GenericWindows.ApplyEntry({id="held-shell", category="quest", frames={held}}, "initialized-shells")
        locked = false
        Expect(not paints[held], "combat applied a cold shell")
        GenericWindows.Disable("initialized-shells")
        Expect(GossipFrame.surfaceVisible == false and MailFrame.surfaceVisible == false,
            "disable left the prepared shell visible before its first reveal")
        NS.Surface.Ensure, NS.Surface.Attach, NS.Client.IsAddOnLoaded = ensure, attach, previousLoaded
        GossipFrame, MailFrame, UIParent = oldGossip, oldMail, oldUI
    end
    do
        local previousMail, previousForever, timers = MailFrame, NS.Client.isForever, C_Timer
        local queued
        local mailbox = Window("MailFrame")
        MailFrame, NS.Client.isForever = mailbox, true
        C_Timer = { After = function(delay, job) assert(delay == 0); queued = job end }
        local entry = NS.BlizzardCatalog.FindByFrame("MailFrame")
        GenericWindows.ApplyEntry(entry, "mail-opening")
        mailbox:Display(true)
        Expect(not mailbox.surfaceSpec and queued, "Forever mailbox painted before its native reading emote")
        if queued then queued() end
        Expect(mailbox.surfaceSpec, "the mailbox did not receive its deferred skin")
        GenericWindows.Disable("mail-opening")
        MailFrame, NS.Client.isForever, C_Timer = previousMail, previousForever, timers
    end
    do
        local oldHouse, timers, fade = AuctionHouseFrame, C_Timer, NS.Cosmetics.Fade
        local queued, faded = nil, {}
        C_Timer = { After = function(_, job) queued = job end }
        NS.Cosmetics.Fade = function(region) faded[region] = true return true end
        local house = Window("AuctionHouseFrame")
        AuctionHouseFrame = house
        GenericWindows.ApplyEntry(NS.BlizzardCatalog.FindByFrame("AuctionHouseFrame"), "auction-opening")
        house:Display(true)
        local function Child(parent)
            local child = Frame(nil)
            function child:GetParent() return parent end
            parent.children[#parent.children + 1] = child
            return child
        end
        local function Inset(parent, atlas)
            local inset = Child(parent)
            inset.layoutType = "InsetFrameTemplate"
            inset.Bg = { GetParent = function() return inset end, GetAtlas = function() return atlas end,
                GetObjectType = function() return "Texture" end }
            inset.NineSlice = Child(inset)
            inset.NineSlice.TopEdge, inset.Icon, inset.LoadingSpinner = {}, {}, {}
            return inset
        end
        -- Auctionator constructs these anonymous frames after the host's OnShow.
        local shopping = Child(house)
        local list = Inset(Child(shopping), "auctionhouse-background-index")
        local results = Inset(shopping, "auctionhouse-background-index")
        local prices = Inset(Child(house), "auctionhouse-background-sell-right")
        local other = Inset(shopping, "other-art")
        local wrongParent = Inset(shopping, "auctionhouse-background-index")
        wrongParent.NineSlice = other.NineSlice
        if queued then queued() end
        for _, pane in ipairs({ list, results, prices }) do
            Expect(pane.surfaceSpec and pane.surfaceSpec.role == "panel" and faded[pane.Bg] and faded[pane.NineSlice.TopEdge],
                "late Auctionator list retained its native inset")
            Expect(not faded[pane.Icon] and not faded[pane.LoadingSpinner], "Auctionator lost semantic art")
        end
        Expect(not other.surfaceSpec and not wrongParent.surfaceSpec and not faded[other.NineSlice.TopEdge],
            "auction inset recognition escaped its template")
        GenericWindows.Disable("auction-opening")
        Expect(list.surfaceVisible == false, "disabled auction skin left a panel behind")
        AuctionHouseFrame, C_Timer, NS.Cosmetics.Fade = oldHouse, timers, fade
    end
    Load("SocialUI.lua")
    local social = Window("SocialUIFrame")
    social.FriendsList = { ScrollBox = RowBox() }
    function social:EnumerateTabs() return function() end end
    function social:RefreshTabs() end
    function social:RefreshTabStates() end
    _G.SocialUIFrame = social
    local beforeSocial = Paints()
    NS.SocialUISkin.Apply("hidden-social")
    NS.SocialUISkin.Apply("hidden-social")
    Expect(Paints() == beforeSocial and not social.surfaceSpec,
        "closed social window was skinned before its native opening")
    local socialState = NS.SocialUISkin.owners["hidden-social"]
    Expect(next(socialState.scrollBoxes) == nil, "closed social list acquired row/motion callbacks")
    Expect(#(social.hooks.OnShow or {}) == 1, "repeated hidden social applies duplicated its wake hook")
    social.beforeShow = function()
        Expect(Paints() == beforeSocial, "social skin ran before native OnShow")
    end
    social:Display(true)
    social.beforeShow = nil
    Expect(social.surfaceSpec ~= nil and next(socialState.scrollBoxes) ~= nil,
        "native social opening did not acquire its full skin")
    social:Display(false)
    local afterSocial = Paints()
    NS.SocialUISkin.Apply("hidden-social")
    Expect(Paints() == afterSocial, "hidden social refresh mutated its native content")
    NS.SocialUISkin.Disable("hidden-social")
    social:Display(true)
    Expect(Paints() == afterSocial and NS.SocialUISkin.owners["hidden-social"] == nil,
        "cancelled social skin woke on a later opening")
    _G.SocialUIFrame = nil
    local combatSocial = Window("SocialUIFrame")
    combatSocial.FriendsList = { ScrollBox = RowBox() }
    combatSocial.EnumerateTabs = social.EnumerateTabs
    combatSocial.RefreshTabs, combatSocial.RefreshTabStates = social.RefreshTabs, social.RefreshTabStates
    _G.SocialUIFrame = combatSocial
    local runOrDefer, cancel = NS.CombatGate.RunOrDefer, NS.CombatGate.Cancel
    local queued = {}
    NS.CombatGate.RunOrDefer = function(key, callback)
        if locked then queued[key] = callback return false, "combat" end
        callback()
        return true
    end
    NS.CombatGate.Cancel = function(key) queued[key] = nil end
    local function Drain()
        for key, callback in pairs(queued) do
            queued[key] = nil
            callback()
        end
    end
    local combatPaints = Paints()
    local lockdown = InCombatLockdown
    -- The Suite reports the combat edge before the raw client lockdown flag.
    InCombatLockdown = function() return false end
    locked = true
    NS.SocialUISkin.Apply("combat-social")
    local callbacks = combatSocial.FriendsList.ScrollBox.callbacks
    Expect(Paints() == combatPaints and next(callbacks) == nil,
        "an apply during combat touched the closed social window")
    combatSocial:Display(true)
    Expect(combatSocial.surfaceSpec and next(callbacks) ~= nil,
        "first social opening during combat did not skin the window and acquire its row callback")
    combatSocial:Display(false)
    local closedPaints = Paints()
    locked = false
    Drain()
    Expect(Paints() == closedPaints, "combat-end replay skinned a closed social window")
    NS.SocialUISkin.Disable("combat-social")

    combatSocial.surfaceSpec = nil
    function combatSocial:IsProtected() return self.protected == true, false end
    NS.SocialUISkin.Apply("protected-social")
    combatSocial.protected, locked = true, true
    combatSocial:Display(true)
    Expect(next(queued) ~= nil and not combatSocial.surfaceSpec and next(callbacks) == nil,
        "a protected social window was skinned in combat or lost its deferred request")
    combatSocial:Display(false)
    closedPaints = Paints()
    locked = false
    Drain()
    Expect(Paints() == closedPaints, "unlock painted the protected social window while it was closed")
    combatSocial:Display(true)
    Expect(combatSocial.surfaceSpec and next(callbacks) ~= nil,
        "the protected social skin did not recover on the next native opening")
    NS.SocialUISkin.Disable("protected-social")
    InCombatLockdown = lockdown
    NS.CombatGate.RunOrDefer, NS.CombatGate.Cancel = runOrDefer, cancel
    _G.SocialUIFrame = nil
    local ordered, order = Window("OrderedSkin"), {}
    local function Order(value) order[#order + 1] = value end
    Kit.DeferHidden(ordered, {}, Order, "common", nil, nil, 20)
    Kit.DeferHidden(ordered, {}, Order, "major", nil, nil, 10)
    Kit.DeferHidden(ordered, {}, Order, "generic")
    ordered:Display(true)
    Expect(table.concat(order, ",") == "generic,major,common", "hidden skin layers did not retain generic-before-specialized order")
    local shared = Window("CancellationWindow")
    local ownerA, ownerB, calls = {}, {}, 0
    local function CancelOther(other)
        calls = calls + 1
        NS.AdapterKit.CancelHidden(other)
    end
    NS.AdapterKit.DeferHidden(shared, ownerA, CancelOther, ownerB)
    NS.AdapterKit.DeferHidden(shared, ownerB, CancelOther, ownerA)
    shared:Display(true)
    Expect(calls == 1, "same-show cancellation dispatched a canceled owner")
    shared:Display(false)
    local replaced = 0
    local function Replacement() replaced = replaced + 1 end
    local function HideAndReplace(other)
        shared:Display(false)
        NS.AdapterKit.DeferHidden(shared, other, Replacement)
    end
    NS.AdapterKit.DeferHidden(shared, ownerA, HideAndReplace, ownerB)
    NS.AdapterKit.DeferHidden(shared, ownerB, HideAndReplace, ownerA)
    shared:Display(true)
    Expect(replaced == 0, "OnShow dispatched replacement work after the frame hid again")
    shared:Display(true)
    Expect(replaced == 1, "replacement request did not survive until the next show")
    collectgarbage("collect")
    collectgarbage("stop")
    local memory = collectgarbage("count")
    for _ = 1, 1000 do shared:Display(true) end
    local growth = collectgarbage("count") - memory
    collectgarbage("restart")
    Expect(growth < 1, "clean OnShow allocated pending request tables")
    Load("MajorWindows.lua")
    Load("MajorWindowsItems.lua")
    local previous = _G.PVPUIFrame
    local panel = Window("PVPUIFrame")
    _G.PVPUIFrame = panel
    local before = Paints()
    NS.MajorWindows.Apply("cold-major")
    Expect(Paints() == before and panel.surfaceSpec == nil, "hidden major window performed initial cosmetic traversal")
    for _ = 1, 30 do NS.MajorWindows.Apply("cold-major") end
    Expect(Paints() == before, "repeated hidden major requests painted")
    Expect(#(panel.hooks.OnShow or {}) == 1, "hidden major requests added duplicate/missing show hooks")
    panel:Display(true)
    Expect(panel.surfaceSpec ~= nil and Paints() > before, "first show did not paint the deferred major window")
    before = Paints()
    panel:Display(false)
    panel:Display(true)
    Expect(Paints() == before, "clean major reopen repeated a tree pass")
    panel:Display(false)
    NS.MajorWindows.Apply("cold-major")
    NS.MajorWindows.Disable("cold-major")
    before = Paints()
    panel:Display(true)
    Expect(Paints() == before, "hidden major request repainted after disable")
    local originalGate, pending = NS.CombatGate, {}
    NS.CombatGate = {
        RunOrDefer = function(key, callback)
            if locked then pending[key] = callback else callback() end
        end,
        Cancel = function(key) pending[key] = nil end,
        IsPending = function(key) return pending[key] ~= nil end,
    }
    panel = Window("PVPUIFrame")
    _G.PVPUIFrame = panel
    local priorQueue, priorHonor, priorNativeLock = _G.PVPQueueFrame, _G.HonorFrame, InCombatLockdown
    local specialCard = Frame("ProtectedHonorBonus")
    function specialCard:IsProtected() return true, false end
    _G.HonorFrame = { BonusFrame = specialCard }
    _G.PVPQueueFrame = {}
    InCombatLockdown = function() return false end
    NS.MajorWindows.Apply("cold-combat")
    before = Paints()
    locked = true
    panel:Display(true)
    Expect(Paints() > before and next(pending) ~= nil, "first combat show lost safe styling or structural completion")
    Expect(specialCard.surfaceSpec == nil, "combat show painted a protected specialized card")
    before = Paints()
    panel:Display(false)
    locked = false
    for key, callback in pairs(pending) do pending[key] = nil; callback() end
    Expect(Paints() == before, "combat end painted a window that had hidden again")
    panel:Display(true)
    Expect(Paints() > before, "post-combat first show did not apply the latest skin")
    Expect(specialCard.surfaceSpec and specialCard.surfaceSpec.role == "panel",
        "post-combat completion lost the specialized protected card")
    _G.PVPQueueFrame, _G.HonorFrame, InCombatLockdown = priorQueue, priorHonor, priorNativeLock
    NS.MajorWindows.Disable("cold-combat")
    NS.CombatGate = originalGate
    _G.PVPUIFrame = previous

    local previousBook, previousContent, previousForever = ProfessionsBookFrame, ProfessionsContentFrame, NS.Client.isForever
    local book, content = Window("ProfessionsBookFrame"), Window("ProfessionsContentFrame")
    ProfessionsBookFrame, ProfessionsContentFrame, NS.Client.isForever = book, content, false
    local oldPrimary, oldMotion = PrimaryProfession1, NS.ContentMotion
    local card, rank = Window("PrimaryProfession1"), Window(nil)
    PrimaryProfession1, card.statusBar = card, rank
    local watched = {}
    NS.ContentMotion = { Watch = function(frame)
        if not frame or frame == book then return false end
        watched[frame] = true
        return true
    end }
    local priorNativeLockdown = InCombatLockdown
    InCombatLockdown = function() return locked end
    function book:IsProtected() return true, false end
    NS.MajorWindows.Apply("retail-profession-book")
    Expect(not book:IsShown() and book.surfaceSpec and content.surfaceSpec,
        "standalone Retail profession book did not prepare while closed")
    Expect(watched[rank] and not watched[book], "the protected standalone book lost its safe opening animation")
    before = Paints()
    locked = true
    book:Display(true)
    Expect(book.surfaceSpec and Paints() == before,
        "first combat open repainted the Retail profession book or lost its prepared skin")
    locked = false
    NS.MajorWindows.Disable("retail-profession-book")
    local foreignBook = Window("ProfessionsBookFrame")
    ProfessionsBookFrame, NS.Client.isForever = foreignBook, true
    NS.MajorWindows.Apply("forever-profession-book")
    Expect(not foreignBook.surfaceSpec and not foreignBook.hooks.OnShow,
        "Forever applied the standalone Retail profession book adapter")
    NS.MajorWindows.Disable("forever-profession-book")
    ProfessionsBookFrame, ProfessionsContentFrame, NS.Client.isForever = previousBook, previousContent, previousForever
    PrimaryProfession1, NS.ContentMotion = oldPrimary, oldMotion
    InCombatLockdown = priorNativeLockdown

    local frame = Window("ColdGenericFrame")
    local entry = { id = "cold-generic", category = "utility", frames = { frame }, mode = { role = "panel" } }
    local prepared, tracked
    GenericWindows.SetMenuMotionProvider(function(target, owner, _, windowCandidate)
        if target == frame and owner == "cold-generic" then tracked = windowCandidate end
    end, function(owner)
        if owner == prepared then prepared = nil end
    end, function(target, owner)
        if target == frame then prepared = owner end
    end)
    before = Paints()
    GenericWindows.ApplyEntry(entry, "cold-generic")
    Expect(prepared == "cold-generic" and tracked == nil and Paints() == before and frame.surfaceSpec == nil,
        "hidden catalog frame did not prepare motion before its deferred tree pass")
    frame.shown, frame.parentShown = true, false
    local cancelHidden, cancellationScans = Kit.CancelHidden, 0
    Kit.CancelHidden = function(owner) cancellationScans = cancellationScans + 1; return cancelHidden(owner) end
    for _ = 1, 30 do GenericWindows.ApplyEntry(entry, "cold-generic") end
    Kit.CancelHidden = cancelHidden
    Expect(cancellationScans == 0, "catalog apply scanned unrelated hidden windows")
    Expect(Paints() == before, "a shown frame under a hidden parent performed a tree pass")
    frame.parentShown = true
    frame:Display(true)
    Expect(frame.surfaceSpec ~= nil and Paints() > before and tracked == true,
        "catalog panel did not catch up or retain its window classification on show")
    frame:Display(false)
    GenericWindows.ApplyEntry(entry, "cold-generic")
    GenericWindows.Disable("cold-generic")
    before = Paints()
    frame:Display(true)
    Expect(Paints() == before and prepared == nil, "hidden catalog work survived owner disable")
    GenericWindows.SetMenuMotionProvider(function() end, function() end, function() end)

    local combatWindow = Window("CombatFirstWindow")
    local combatEntry = { id = "combat-first-window", category = "utility", frames = { combatWindow } }
    GenericWindows.ApplyEntry(combatEntry, "combat-first-window")
    before = Paints()
    locked = true
    combatWindow:Display(true)
    Expect(combatWindow.surfaceSpec ~= nil and Paints() > before,
        "unprotected catalog window lost its skin on first combat opening")
    local combatReads, combatPaints = combatWindow.childReads, Paints()
    for _ = 1, 100 do combatWindow:Display(false); combatWindow:Display(true) end
    Expect(combatWindow.childReads == combatReads and Paints() == combatPaints,
        "clean combat reopening repeated traversal or painting")
    locked = false
    GenericWindows.Disable("combat-first-window")

    -- Protected HUD roots (ExtraActionBarFrame, OverrideActionBar, SpellFlyout,
    -- TargetFrame ...) are decided at once, as before hidden deferral: they show
    -- mostly in combat, so an OnShow wait wakes in combat and re-arms after it.
    local previousLockdown = InCombatLockdown
    InCombatLockdown = function() return locked end
    local explicitRoot, implicitRoot = Window("ColdExplicitRoot"), Window("ColdImplicitRoot")
    function explicitRoot:IsProtected() return true, true end
    function implicitRoot:IsProtected() return true, false end
    local _, explicitState = GenericWindows.ApplyEntry(
        { id = "cold-explicit", category = "utility", frames = { explicitRoot } }, "cold-protected")
    local _, implicitState = GenericWindows.ApplyEntry(
        { id = "cold-implicit", category = "utility", frames = { implicitRoot } }, "cold-protected")
    Expect(explicitState == "protected" and GenericWindows.GetStatus("cold-explicit") == "protected"
        and explicitRoot.hooks.OnShow == nil, "a hidden protected root waited for its OnShow instead of reading protected")
    Expect(implicitState == "applied" and implicitRoot.surfaceSpec ~= nil and implicitRoot.hooks.OnShow == nil,
        "a hidden implicitly protected root waited for an OnShow in combat instead of painting out of combat")
    GenericWindows.Disable("cold-protected")
    InCombatLockdown = previousLockdown
    -- Unprotected HUD roots (EncounterTimeline, the encounter warnings, cooldown
    -- viewers shown in combat) paint at once as well, for the same reason.
    Expect(NS.BlizzardCatalog.FindByFrame("BossTargetFrameContainer") == nil,
        "the legacy native Bossframes are still registered for skinning")
    Expect(NS.BlizzardCatalog.FindByFrame("BossFrameContainer") == nil,
        "the compact native Bossframes are registered for skinning")
    local hudEntry = NS.BlizzardCatalog.FindByFrame("EncounterTimeline")
    local previousTimeline = _G.EncounterTimeline
    local timeline = Window("EncounterTimeline")
    _G.EncounterTimeline = timeline
    local _, hudState = GenericWindows.ApplyEntry(hudEntry, "cold-hud")
    Expect(hudEntry.category == "hud" and hudState == "applied"
        and GenericWindows.GetStatus(hudEntry.id) == "applied" and timeline.hooks.OnShow == nil,
        "a hidden HUD root waited for an OnShow in combat instead of painting at once")
    GenericWindows.Disable("cold-hud")
    _G.EncounterTimeline = previousTimeline

    local list = Window("ColdScrollBox")
    local row = Frame("ColdRow")
    local rowCallback, rowOwner, visits
    visits = 0
    function list:HasView() return true end
    function list:RegisterCallback(_, callback, owner) rowCallback, rowOwner = callback, owner end
    function list:UnregisterCallback() rowCallback, rowOwner = nil, nil end
    function list:ForEachFrame(callback) visits = visits + 1; callback(row) end
    local host = Frame("VisibleHost", { list })
    GenericWindows.ApplyFrame(host, "cold-rows", MODE)
    Expect(visits == 0 and row.surfaceSpec == nil, "hidden ScrollBox enumerated its pooled rows")
    before = Paints()
    for _ = 1, 30 do rowCallback(rowOwner, row) end
    Expect(visits == 0 and Paints() == before, "hidden row initializations painted")
    collectgarbage("collect")
    collectgarbage("stop")
    memory = collectgarbage("count")
    for _ = 1, 1000 do rowCallback(rowOwner, row) end
    growth = collectgarbage("count") - memory
    collectgarbage("restart")
    Expect(growth < 1 and Paints() == before, "warm hidden row callbacks allocated jobs or painted")
    list:Display(true)
    Expect(visits == 1 and row.surfaceSpec ~= nil, "shown ScrollBox did not catch up once")
    before = Paints()
    list:Display(false)
    rowCallback(rowOwner, row)
    GenericWindows.Disable("cold-rows")
    before = Paints()
    list:Display(true)
    Expect(visits == 1 and Paints() == before, "disabled ScrollBox retained a cosmetic job")

    local weak = setmetatable({}, { __mode = "v" })
    do
        local disposable = Window("DisposableScrollBox")
        disposable.HasView, disposable.RegisterCallback = list.HasView, function() end
        disposable.UnregisterCallback, disposable.ForEachFrame = function() end, function() end
        GenericWindows.ApplyFrame(disposable, "gc-rows", MODE)
        weak[1] = disposable
    end
    collectgarbage("collect")
    collectgarbage("collect")
    Expect(weak[1] == nil, "hidden row registration retained a discarded ScrollBox")
    GenericWindows.Disable("gc-rows")

    local first, second = Window("SiblingA"), Window("SiblingB")
    local siblings = { id = "cold-siblings", category = "utility", frames = { first, second } }
    GenericWindows.ApplyEntry(siblings, "cold-siblings")
    first:Display(true)
    local firstReads = first.childReads
    second:Display(true)
    Expect(first.childReads == firstReads, "showing a sibling repeated the visible sibling's generic pass")
    first:Display(false)
    second:Display(false)
    first:Display(true)
    local siblingPaints = Paints()
    first:Display(false)
    second:Display(true)
    second:Display(false)
    first:Display(true)
    Expect(Paints() == siblingPaints, "alternating clean catalog siblings re-armed full passes")
    GenericWindows.Disable("cold-siblings")
    first, second = Window("ExclusiveA"), Window("ExclusiveB")
    siblings = { id = "cold-exclusive", category = "utility", frames = { first, second } }
    GenericWindows.ApplyEntry(siblings, "cold-exclusive")
    first:Display(true)
    first:Display(false)
    second:Display(true)
    second:Display(false)
    siblingPaints = Paints()
    first:Display(true)
    first:Display(false)
    second:Display(true)
    Expect(Paints() == siblingPaints, "exclusive catalog siblings re-armed each other")
    GenericWindows.Disable("cold-exclusive")

    local overlap = Window("SharedCatalogFrame")
    GenericWindows.ApplyEntry({ id = "overlap-one", category = "utility", frames = { overlap } }, "overlap")
    GenericWindows.ApplyEntry({ id = "overlap-two", category = "utility", frames = { overlap } }, "overlap")
    overlap:Display(true)
    Expect(GenericWindows.GetStatus("overlap-one") == "applied" and GenericWindows.GetStatus("overlap-two") == "applied",
        "two catalog entries sharing a frame overwrote a pending pass")
    GenericWindows.Disable("overlap")
    local firstError, broken, unvisited = Window("BeforeError"), Window("BrokenWindow"), Window("AfterError")
    broken.shown = true
    function broken:GetChildren() error("cold entry sibling failure") end
    local failedEntry = { id = "cold-errors", category = "utility", frames = { firstError, broken, unvisited } }
    local failed = pcall(GenericWindows.ApplyEntry, failedEntry, "cold-errors")
    Expect(not failed, "raising sibling did not reach the entry error boundary")
    firstError:Display(true)
    Expect(GenericWindows.GetStatus("cold-errors") == "error", "reveal erased an incomplete catalog entry failure")
    GenericWindows.Disable("cold-errors")
    broken, firstError = Window("DeferredError"), Window("OtherDeferred")
    function broken:GetChildren() error("deferred entry sibling failure") end
    failedEntry = { id = "cold-deferred-errors", category = "utility", frames = { broken, firstError } }
    GenericWindows.ApplyEntry(failedEntry, "cold-deferred-errors")
    broken:Display(true)
    firstError:Display(true)
    Expect(GenericWindows.GetStatus("cold-deferred-errors") == "error", "sibling reveal erased a deferred frame error")
    broken.GetChildren = function() return end
    GenericWindows.ApplyEntry(failedEntry, "cold-deferred-errors")
    Expect(GenericWindows.GetStatus("cold-deferred-errors") == "applied", "successful full refresh retained a stale error")
    GenericWindows.Disable("cold-deferred-errors")

    local deferred, savedGate = {}, NS.CombatGate
    NS.CombatGate = {
        RunOrDefer = function(key, callback) if locked then deferred[key] = callback else callback() end end,
        Cancel = function(key) deferred[key] = nil end,
        IsPending = function(key) return deferred[key] ~= nil end,
    }
    local savedLockdown = InCombatLockdown
    InCombatLockdown = function() return false end
    local safe, guarded = Window("CombatLoadedSafe"), Window("CombatLoadedProtected")
    safe.shown, guarded.shown = true, true
    local nativeFade, guardedWrites = NS.Cosmetics.Fade, 0
    local guardedArt = Frame("ProtectedNamedChrome")
    function guardedArt:IsProtected() return true, false end
    safe.Bg = guardedArt
    NS.Cosmetics.Fade = function(region, ...)
        if region == guardedArt then guardedWrites = guardedWrites + 1 end
        return nativeFade(region, ...)
    end
    function guarded:IsProtected() return true, false end
    local loadedEntry = { id = "combat-loaded", category = "utility", frames = { safe, guarded } }
    locked = true -- InCombatLockdown is still false at this event edge.
    GenericWindows.ApplyEntry(loadedEntry, "combat-loaded")
    Expect(safe.surfaceSpec ~= nil and guarded.surfaceSpec == nil and guarded.childReads == 0,
        "combat-loaded entry skipped its safe root or traversed its protected sibling")
    Expect(guardedWrites == 0, "combat pass wrote protected named chrome")
    local safeReads = safe.childReads
    safe:Display(false)
    locked = false
    for key, callback in pairs(deferred) do deferred[key] = nil; callback() end
    Expect(safe.childReads == safeReads and guarded.surfaceSpec ~= nil,
        "combat completion painted a closed root or lost protected work")
    safe:Display(true)
    Expect(safe.childReads > safeReads, "post-combat reveal lost structural completion")
    Expect(guardedWrites > 0, "post-combat reveal lost protected named chrome")
    NS.Cosmetics.Fade = nativeFade
    GenericWindows.Disable("combat-loaded")
    local inactive = Window("CombatDisabled")
    inactive.shown = true
    locked = true
    GenericWindows.ApplyEntry({ id = "combat-disabled", category = "utility", frames = { inactive } }, "combat-disabled")
    GenericWindows.Disable("combat-disabled")
    local inactiveReads = inactive.childReads
    locked = false
    for key, callback in pairs(deferred) do deferred[key] = nil; callback() end
    Expect(inactive.childReads == inactiveReads, "disabled owner replayed a combat completion")

    InCombatLockdown = savedLockdown
    local rows = { Frame("CatchupOne"), Frame("CatchupTwo") }
    local catchup = Window("CombatScrollBox")
    catchup.HasView, catchup.RegisterCallback = list.HasView, list.RegisterCallback
    catchup.UnregisterCallback = list.UnregisterCallback
    function catchup:ForEachFrame(callback) for _, item in ipairs(rows) do callback(item) end end
    GenericWindows.ApplyFrame(Frame("CatchupHost", { catchup }), "catchup-rows", MODE)
    locked = true
    catchup:Display(true)
    Expect(rows[1].surfaceSpec ~= nil and rows[2].surfaceSpec ~= nil, "safe row catchup lost combat first-show styling")
    locked = false
    for key, callback in pairs(deferred) do deferred[key] = nil; callback() end
    Expect(rows[1].surfaceSpec ~= nil and rows[2].surfaceSpec ~= nil, "combat first show lost the pending ScrollBox catchup")
    catchup:Display(false)
    rows = { Frame("ProtectedCatchupOne"), Frame("ProtectedCatchupTwo") }
    rowCallback(rowOwner, rows[1])
    function catchup:IsProtected() return true, false end
    locked = true
    catchup:Display(true)
    Expect(rows[1].surfaceSpec == nil and rows[2].surfaceSpec == nil,
        "protected ScrollBox catchup painted during combat")
    locked = false
    catchup.IsProtected = nil
    for key, callback in pairs(deferred) do deferred[key] = nil; callback() end
    Expect(rows[1].surfaceSpec ~= nil and rows[2].surfaceSpec ~= nil,
        "combat first show lost the pending ScrollBox catchup")
    catchup:Display(false)
    rows = { Frame("NativeShowOne"), Frame("NativeShowTwo") }
    rowCallback(rowOwner, rows[1])
    rowCallback(rowOwner, rows[2])
    catchup.shown = true
    rowCallback(rowOwner, rows[1])
    catchup:Display(true)
    Expect(rows[1].surfaceSpec ~= nil and rows[2].surfaceSpec ~= nil, "native show initialization canceled the remaining row catchup")
    GenericWindows.Disable("catchup-rows")
    NS.CombatGate = savedGate

    Load("CommonArt.lua")
    local previousFinderTimer, finderJobs = C_Timer, {}
    C_Timer = { After = function(_, callback) finderJobs[#finderJobs + 1] = callback end }
    local function RunFinderJobs()
        local waiting = finderJobs
        finderJobs = {}
        for _, callback in ipairs(waiting) do callback() end
    end
    local oldCategoryHook = _G.LFGListCategorySelection_UpdateCategoryButtons
    _G.LFGListCategorySelection_UpdateCategoryButtons = function() end
    local oldPVE, oldNavigation, oldButton = _G.PVEFrame, _G.GroupFinderFrame, NS.ControlSkin.ApplyButton
    NS.ControlSkin.ApplyButton = function(button, _, spec) button.lastSpec = spec; return {} end
    local function Finder(shown, owner)
        local finder, navigation = Window("PVEFrame"), Frame("GroupFinderFrame")
        navigation.groupButton1 = Frame("GroupFinderFrameGroupButton1")
        local oldPanel = _G.LFDParentFrame
        _G.LFDParentFrame = Frame("LFDParentFrame")
        finder.children = { navigation }
        finder.shown = shown
        _G.PVEFrame, _G.GroupFinderFrame = finder, navigation
        finder.beforeShow = function()
            _G.LFGListCategorySelection_UpdateCategoryButtons({ CategoryButtons = {} })
        end
        local entry = { id = "ordered-finder", category = "group", frames = { finder } }
        GenericWindows.ApplyEntry(entry, owner)
        NS.MajorWindows.Apply(owner)
        NS.CommonArt.Apply(owner)
        if not shown then finder:Display(true) end
        Expect(#finderJobs == 1, "Group Finder painted before Blizzard's opening returned")
        RunFinderJobs()
        local spec = navigation.groupButton1.lastSpec
        CheckNavigationSelection(navigation.groupButton1, _G.LFDParentFrame, NS.CommonArt.navigationIndicators[navigation.groupButton1])
        _G.LFDParentFrame = oldPanel
        Expect(spec and spec.radius == 8 and spec.pillHeight == 48 and spec.activeRole == "navigationActive",
            "hidden Group Finder reversed the final CommonArt navigation style")
        finder:Display(false)
        GenericWindows.ApplyEntry(entry, owner)
        NS.MajorWindows.Apply(owner)
        NS.CommonArt.Apply(owner)
        navigation.groupButton1.lastSpec = nil
        finder:Display(true)
        RunFinderJobs()
        spec = navigation.groupButton1.lastSpec
        Expect(spec and spec.radius == 8 and spec.pillHeight == 48,
            "hidden settings refresh changed the Group Finder's final navigation style")
        local previousList = _G.LFGListFrame
        local category = Frame("LatePremadeCategory")
        local selection = { CategoryButtons = { category } }
        _G.LFGListFrame = { CategorySelection = selection }
        finder:Display(false)
        _G.LFGListCategorySelection_UpdateCategoryButtons(selection)
        finder:Display(true)
        RunFinderJobs()
        Expect(category.lastSpec, "Group Finder lost a category updated while hidden")
        _G.LFGListFrame = previousList
        NS.CommonArt.Disable(owner)
        NS.MajorWindows.Disable(owner)
        GenericWindows.Disable(owner)
    end
    Finder(true, "visible-finder")
    Finder(false, "hidden-finder")
    local oldList = _G.LFGListFrame
    local pooled = Window("LFGSearchScrollBox")
    pooled.callbacks = {}
    pooled.rows = { Frame("LFGFirstRow"), Frame("LFGSecondRow") }
    pooled.HasView = function() return true end
    pooled.RegisterCallback, pooled.UnregisterCallback = RowBox().RegisterCallback, RowBox().UnregisterCallback
    pooled.ForEachFrame, pooled.Initialize = RowBox().ForEachFrame, RowBox().Initialize
    _G.PVEFrame = Window("PVEFrame")
    _G.PVEFrame.shown = true
    _G.GroupFinderFrame = nil
    _G.LFGListFrame = { SearchPanel = { ScrollBox = pooled } }
    local nativeGate, rowJobs = NS.CombatGate, {}
    NS.CombatGate = {
        RunOrDefer = function(key, callback) if locked then rowJobs[key] = callback else callback() end end,
        Cancel = function(key) rowJobs[key] = nil end,
        IsPending = function(key) return rowJobs[key] ~= nil end,
    }
    GenericWindows.ApplyFrame(Frame("GenericRowsHost", { pooled }), "shared-rows", MODE)
    NS.CommonArt.Apply("shared-rows")
    RunFinderJobs()
    pooled:Initialize(pooled.rows[1])
    Expect(not pooled.rows[1].lastSpec and not pooled.rows[2].lastSpec, "CommonArt painted hidden finder rows")
    locked = true
    pooled:Display(true)
    Expect(not pooled.rows[1].lastSpec and next(rowJobs) ~= nil, "CommonArt lost its precombat hidden obligation")
    locked = false
    for key, callback in pairs(rowJobs) do rowJobs[key] = nil; callback() end
    Expect(pooled.rows[1].lastSpec and pooled.rows[2].lastSpec, "CommonArt did not restore every deferred row after combat")
    pooled:Display(false)
    pooled.rows = { Frame("LFGRecycledOne"), Frame("LFGRecycledTwo") }
    pooled:Initialize(pooled.rows[1])
    pooled.shown = true
    pooled:Initialize(pooled.rows[1])
    pooled:Display(true)
    Expect(pooled.rows[1].lastSpec and pooled.rows[2].lastSpec, "native row initialization lost CommonArt sibling rows")
    pooled:Display(false)
    pooled:Initialize(pooled.rows[1])
    NS.CommonArt.Disable("shared-rows")
    GenericWindows.Disable("shared-rows")
    pooled.rows = { Frame("DisabledCommonRow") }
    pooled:Display(true)
    Expect(pooled.rows[1].lastSpec == nil and next(rowJobs) == nil, "disabled CommonArt retained row work")
    NS.CombatGate, _G.LFGListFrame = nativeGate, oldList
    _G.LFGListCategorySelection_UpdateCategoryButtons = oldCategoryHook
    C_Timer = previousFinderTimer

    local retained = setmetatable({}, { __mode = "v" })
    local metricOwner = { deferred = {} }
    local metricNS = setmetatable({ GenericWindows = { PrepareWindowMotion = function() end }, GenericWindowsShared = {
        DEFAULT_OWNER = "metrics", frameStates = {}, OwnerState = function() return metricOwner end,
        OwnerKey = tostring, CatalogMode = function(mode) return type(mode) == "table" and mode or {} end,
        CanSkin = function() return true end, DeactivateOwner = function() end,
        ApplyFrameNow = function()
            local metrics = { nodes = 1, surfaces = 2, controls = 3, scrollBars = 4, protected = 0, errors = 0 }
            for index = 1, 200 do metrics["scratch" .. index] = {} end
            retained[1] = metrics
            return true, "applied", metrics
        end,
    } }, { __index = NS })
    Load("GenericWindowsCatalog.lua", metricNS)
    local metricFrame = Window("MetricsLifetime")
    metricFrame.shown = true
    metricNS.GenericWindows.ApplyEntry({ id = "metrics-lifetime", category = "utility", frames = { metricFrame } })
    collectgarbage("collect")
    collectgarbage("collect")
    Expect(retained[1] == nil, "catalog retained a frame pass's scratch metrics")
    _G.PVEFrame, _G.GroupFinderFrame, NS.ControlSkin.ApplyButton = oldPVE, oldNavigation, oldButton
end)

Section("map canvas chrome", function()
    for _, name in ipairs({ "FlightMapFrame", "BattlefieldMapFrame", "TaxiFrame" }) do
        local entry = NS.BlizzardCatalog.FindByFrame(name)
        local mode = entry.frameModes and entry.frameModes[name] or entry.mode
        Expect(type(mode) == "table" and mode.preserveRootArt == true and mode.fillVisible == false,
            name .. " covers the native map canvas with a full window fill")
    end
end)

Section("native chat configuration", function()
    local owner = "chat-config-contract"
    NS.DB = { enabled = true }
    local surfaces, jobs = {}, {}
    NS.Surface = {
        Ensure = function(target, spec) return NS.Surface.Attach(target, spec) end,
        Attach = function(target, spec)
            local surface = { spec = spec, visible = true }
            surfaces[target] = surface
            return surface
        end,
        SetActive = function(target, active) surfaces[target].active = active end,
        SetVisible = function(target, visible) surfaces[target].visible = visible end,
    }
    NS.Registry.GetSurface = function(target) return surfaces[target] end
    NS.CombatGate.RunOrDefer = function(key, callback)
        if locked then jobs[key] = callback else callback() end
    end
    NS.CombatGate.Cancel = function(key) jobs[key] = nil end
    assert(loadfile(skin .. "../MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite_Skin", NS)
    assert(loadfile(skin .. "Core/Checkmarks.lua"))("MSUF_Suite_Skin", NS)
    local function Noop() end
    NS.Checkmarks.TrackDropdown = Noop
    NS.WindowActionSkin.HasOwnedStates = function() return false end
    NS.WindowActionSkin.IsApplied = function() return false end
    NS.Theme.GetColor = function(role)
        if role == "checkmark" then return 0.25, 0.75, 1, 1 end
        if role == "title" then return 0.95, 0.97, 1, 1 end
        if role == "muted" then return 0.65, 0.70, 0.78, 1 end
        if role == "disabled" then return 0.45, 0.50, 0.58, 1 end
        return 1, 1, 1, 1
    end
    local controlButtons, controlInputs, scrollApplied = {}, {}, {}
    NS.ControlSkin.ApplyButton = function(button, _, spec)
        controlButtons[button] = spec
        return true
    end
    NS.ControlSkin.ApplySearchBox = function(box, _, spec)
        controlInputs[box] = spec
        return true
    end
    NS.ControlSkin.states = {}
    NS.ScrollBarSkin.Apply = function(bar)
        scrollApplied[bar] = true
        return true
    end
    assert(loadfile(os.getenv("SUITE_CHAT_CONFIG_SKIN_SOURCE") or skin .. "Adapters/ChatConfig.lua"))("MSUF_Suite_Skin", NS)

    local function Region(alpha, isTexture)
        local region = {
            alpha = alpha, shown = true,
            GetAlpha = function(self) return self.alpha end,
            SetAlpha = function(self, value) self.alpha = value end,
            IsShown = function(self) return self.shown end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
            SetShown = function(self, value) self.shown = value == true end,
            SetVertexColor = function(self, _, _, _, a) if a ~= nil then self.alpha = a end end,
        }
        if isTexture then region.GetObjectType = function() return "Texture" end end
        return region
    end
    local function Label(r, g, b)
        return {
            r = r or 1, g = g or 0.82, b = b or 0, a = 1,
            vr = 1, vg = 1, vb = 1, va = 1,
            GetTextColor = function(self) return self.r, self.g, self.b, self.a end,
            SetTextColor = function(self, cr, cg, cb, ca) self.r, self.g, self.b, self.a = cr, cg, cb, ca or 1 end,
            GetVertexColor = function(self) return self.vr, self.vg, self.vb, self.va end,
            SetVertexColor = function(self, cr, cg, cb, ca) self.vr, self.vg, self.vb, self.va = cr, cg, cb, ca or 1 end,
        }
    end
    local function Panel(name, realTextures)
        local panel = Frame(name)
        panel.NineSlice = { TopEdge = Region(0.5, realTextures), Center = Region(1, realTextures) }
        return panel
    end
    local function CheckTexture(alpha)
        local texture = Region(alpha)
        texture.red, texture.green, texture.blue = 1, 1, 1
        texture.writes = 0
        texture.GetTexture = function() return 12345 end
        texture.GetVertexColor = function(self) return self.red, self.green, self.blue, self.alpha end
        texture.SetVertexColor = function(self, r, g, b, a)
            self.red, self.green, self.blue, self.alpha = r, g, b, a
            self.writes = self.writes + 1
        end
        texture.IsDesaturated = function(self) return self.desaturated == true end
        texture.SetDesaturated = function(self, value) self.desaturated = value end
        return texture
    end
    local function Checkbox()
        local check = Frame(nil)
        check.alpha, check.checkedArt, check.disabledArt = 1, CheckTexture(1), CheckTexture(0.6)
        check.normalArt, check.pushedArt, check.highlightArt = Region(1), Region(1), Region(1)
        check.GetObjectType = function() return "CheckButton" end
        check.GetNormalTexture = function(self) return self.normalArt end
        check.GetPushedTexture = function(self) return self.pushedArt end
        check.GetHighlightTexture = function(self) return self.highlightArt end
        check.GetCheckedTexture = function(self) return self.checkedArt end
        check.GetDisabledCheckedTexture = function(self) return self.disabledArt end
        check.SetChecked = function(self, value) self.checked = value end
        check.Click = function(self) self:SetChecked(not self.checked) end
        return check
    end
    local function Tinted(texture, alpha)
        return texture and texture.desaturated and texture.red == 0.25
            and texture.green == 0.75 and texture.blue == 1 and texture.alpha == alpha
    end
    local function TintedCheck(check)
        return Tinted(check.checkedArt, 1) and Tinted(check.disabledArt, 0.6)
    end
    local function FilterRow()
        local row = Panel(nil)
        row.layoutType = "TooltipDefaultLayout"
        row.CheckButton, row.ColorSwatch = Checkbox(), Region(1)
        return row
    end
    local function Tab()
        local tab = Frame(nil)
        tab.alpha = 0.6
        tab.GetObjectType = function() return "Button" end
        tab.IsShown = function() return true end
        tab.GetAlpha = function(self) return self.alpha end
        tab.SetAlpha = function(self, value) self.alpha = value end
        tab.Left, tab.ActiveMiddle, tab.HighlightMiddle, tab.glow = Region(1), Region(1), Region(1), Region(1)
        tab.Text = Label(1, 0.82, 0)
        return tab
    end
    local function CombatTab(name)
        local tab = Frame(name)
        tab.alpha = 0.75
        tab.GetObjectType = function() return "Button" end
        tab.GetAlpha = function(self) return self.alpha end
        tab.SetAlpha = function(self, value) self.alpha = value end
        tab.Left, tab.Middle, tab.Right = Region(1), Region(1), Region(1)
        tab.highlight = Region(1)
        tab.GetHighlightTexture = function(self) return self.highlight end
        tab.Text = Label(1, 1, 1)
        tab.Text.vr, tab.Text.vg, tab.Text.vb = 1, 0.82, 0
        return tab
    end
    local function Category()
        local button = Frame(nil)
        button.Highlight = Region(1)
        button.NormalText = Label(1, 0.82, 0)
        button.IsHighlightLocked = function(self) return self.locked == true end
        return button
    end
    local frame, group, panel = Frame("ChatConfigFrame"), Panel("ChatConfigChatSettingsLeft"), Panel(nil, true)
    local categoryPane = Panel("ChatConfigCategoryFrame", true)
    frame.Border = {
        TopLeftCorner = Region(1, true), TopEdge = Region(1, true), Bg = Region(1, true),
    }
    frame.Header = Frame(nil)
    frame.Header.LeftBG, frame.Header.CenterBG, frame.Header.RightBG = Region(1, true), Region(1, true), Region(1, true)
    frame.Header.Text = Label(1, 0.82, 0)
    frame.Header.Setup = function(self) self.Text:SetTextColor(1, 0.82, 0, 1) end
    local okayButton = Frame("ChatConfigFrameOkayButton")
    local availableGroup = Panel("ChatConfigChannelSettingsAvailable")
    local availableRow = Panel(nil)
    availableRow.Button = Frame(nil)
    availableGroup.children[1] = availableRow
    local swatchGroup = Panel("ChatConfigOtherSettingsAdditionalColors")
    local swatchRow = Panel(nil)
    swatchGroup.children[1] = swatchRow
    local staticBox = Panel("CombatConfigColorsHighlighting")
    local staticCheck = Checkbox()
    staticBox.children[1] = staticCheck
    local combatTab1, combatTab2 = CombatTab("CombatConfigTab1"), CombatTab("CombatConfigTab2")
    local nameEditBox = Frame("CombatConfigSettingsNameEditBox")
    local filtersPane = Panel("ChatConfigCombatSettingsFilters", true)
    filtersPane.ScrollBar = Frame(nil)
    local firstTab, secondTab = Tab(), Tab()
    local firstCategory, secondCategory = Category(), Category()
    local firstRow, thirdTab = FilterRow(), Tab()
    local tiered = Panel("CombatConfigMessageTypesLeft")
    local tieredParent, tieredChild = Checkbox(), Checkbox()
    group.children[1] = firstRow
    tiered.children[1] = tieredParent
    tieredParent.children[1] = tieredChild
    _G.CombatConfigMessageTypesLeft = tiered
    _G.CombatConfigMessageTypesLeftCheckbox1 = tieredParent
    firstCategory.locked = true
    secondTab.ActiveMiddle.shown = false
    frame.ChatTabManager = { Tabs = { firstTab, secondTab } }
    frame.ChatTabManager.UpdateSelection = function(self, selected)
        for index, tab in ipairs(self.Tabs) do
            tab.ActiveMiddle.shown, tab.ActiveMiddle.alpha = index == selected, 1
            tab.Text:SetTextColor(1, 0.82, 0, 1)
        end
    end
    frame.ChatTabManager.UpdateTabDisplay = function(self) self:UpdateSelection(1) end
    _G.ChatConfigFrame, _G.ChatConfigBackgroundFrame, _G.ChatConfigChatSettingsLeft = frame, panel, group
    _G.ChatConfigCategoryFrame, _G.ChatConfigCombatSettingsFilters = categoryPane, filtersPane
    _G.ChatConfigFrameOkayButton = okayButton
    _G.ChatConfigChannelSettingsAvailable = availableGroup
    _G.ChatConfigOtherSettingsAdditionalColors = swatchGroup
    _G.CombatConfigColorsHighlighting = staticBox
    _G.CombatConfigTab1, _G.CombatConfigTab2 = combatTab1, combatTab2
    _G.CombatConfigTab3 = CombatTab("CombatConfigTab3")
    _G.CombatConfigSettingsNameEditBox = nameEditBox
    _G.ChatConfigCategoryFrameButton1, _G.ChatConfigCategoryFrameButton2 = firstCategory, secondCategory
    _G.ChatConfigCategory_UpdateEnabled = function(enabled)
        secondCategory.IsEnabled = function() return enabled end
    end
    _G.ChatConfigCategory_OnClick = function(button)
        firstCategory.locked, secondCategory.locked = button == firstCategory, button == secondCategory
    end
    _G.ChatConfig_CreateCheckboxes = function(parent, row) parent.children[#parent.children + 1] = row end
    _G.ChatConfig_UpdateCheckboxes = function(parent)
        for _, row in ipairs(parent.children) do row.CheckButton:SetChecked(true) end
    end
    _G.ChatConfig_CreateColorSwatches = function(parent, row) parent.children[#parent.children + 1] = row end
    _G.ChatConfig_CreateBoxes = function(parent, row) parent.children[#parent.children + 1] = row end
    _G.ChatConfig_UpdateCombatTabs = function(selectedID)
        combatTab1.alpha = selectedID == 1 and 1 or 0.75
        combatTab2.alpha = selectedID == 2 and 1 or 0.75
        combatTab1.Text:SetVertexColor(selectedID == 1 and 1 or 1, selectedID == 1 and 1 or 0.82, selectedID == 1 and 1 or 0, 1)
        combatTab2.Text:SetVertexColor(selectedID == 2 and 1 or 1, selectedID == 2 and 1 or 0.82, selectedID == 2 and 1 or 0, 1)
    end
    _G.ChatConfig_CreateTieredCheckboxes = function(parent, row)
        local index = #parent.children + 1
        parent.children[index] = row
        _G[parent:GetName() .. "Checkbox" .. index] = row
    end
    _G.ChatConfig_UpdateTieredCheckboxes = function(parent, index)
        local row = parent.children[index]
        row:SetChecked(true)
        row.children[1]:SetChecked(true)
    end

    local function Selected(target, selected)
        return surfaces[target] and surfaces[target].active == selected
    end
    local function Hidden(target)
        return surfaces[target] and surfaces[target].visible == false
    end
    local entry
    for _, candidate in ipairs(NS.BlizzardCatalog.entries) do
        if candidate.id == "chat-configuration" then entry = candidate end
    end
    Expect(GenericWindows.ApplyEntry(entry, owner), "ChatConfig must skin through the utility catalog")
    Expect(frame.Border.TopLeftCorner.alpha == 0 and not frame.Border.TopLeftCorner.shown
        and frame.Border.Bg.alpha == 0 and not frame.Border.Bg.shown,
        "ChatConfig DialogBorder chrome was not concealed")
    Expect(surfaces[frame.Header] and frame.Header.LeftBG.alpha == 0 and not frame.Header.LeftBG.shown
        and frame.Header.Text.r == 0.95 and frame.Header.Text.g == 0.97,
        "ChatConfig DialogHeader did not receive MSUF header chrome and title color")
    frame.Header:Setup("Combat Log Config")
    Expect(frame.Header.Text.r == 0.95 and frame.Header.Text.g == 0.97,
        "ChatConfig Header:Setup reset header title color")
    Expect(surfaces[categoryPane] and categoryPane.NineSlice.TopEdge.alpha == 0 and not categoryPane.NineSlice.Center.shown
        and surfaces[panel] and panel.NineSlice.TopEdge.alpha == 0 and not panel.NineSlice.Center.shown
        and firstRow.NineSlice.TopEdge.alpha == 0,
        "native ChatConfig panel/row NineSlices still stack borders")
    Expect(firstRow.CheckButton.alpha == 1 and firstRow.ColorSwatch.alpha == 1
        and surfaces[firstRow.CheckButton] and firstRow.CheckButton.normalArt.alpha == 0
        and firstRow.CheckButton.pushedArt.alpha == 0 and firstRow.CheckButton.highlightArt.alpha == 0,
        "ChatConfig filter controls lost semantic art or kept native checkbox chrome")
    Expect(controlButtons[okayButton] and controlButtons[okayButton].role == "buttonPrimary",
        "ChatConfigFrameOkayButton was not styled as a primary button")
    Expect(availableGroup.NineSlice.TopEdge.alpha == 0 and availableRow.NineSlice.TopEdge.alpha == 0
        and controlButtons[availableRow.Button] ~= nil
        and swatchGroup.NineSlice.TopEdge.alpha == 0 and swatchRow.NineSlice.TopEdge.alpha == 0
        and staticBox.NineSlice.TopEdge.alpha == 0 and TintedCheck(staticCheck)
        and controlInputs[nameEditBox] ~= nil and scrollApplied[filtersPane.ScrollBar] == true,
        "ChatConfig available channels, swatches, static boxes or combat controls missed skinning")
    Expect(TintedCheck(firstRow.CheckButton), "Chat filters did not tint both file-based checkbox states")
    Expect(TintedCheck(tieredParent) and TintedCheck(tieredChild),
        "Combat Log Message Types did not tint parent and child checkbox states")
    firstRow.CheckButton:Click()
    Expect(firstRow.CheckButton.checked and TintedCheck(firstRow.CheckButton),
        "native checkbox click did not retain checked state and theme")
    local beforeUpdate = firstRow.CheckButton.checkedArt.writes
    _G.ChatConfig_UpdateCheckboxes(group)
    Expect(firstRow.CheckButton.checkedArt.writes == beforeUpdate, "stable checkmark was repainted on a native update")
    Expect(Selected(firstTab, true) and Selected(secondTab, false)
        and firstTab.Left.alpha == 0 and firstTab.ActiveMiddle.alpha == 0 and firstTab.glow.alpha == 0
        and firstTab.alpha == 1 and secondTab.alpha == 1
        and firstTab.Text.r == 0.95 and secondTab.Text.r == 0.65,
        "ChatConfig tabs did not distinguish the initial native selection")
    _G.ChatConfig_UpdateCombatTabs(2)
    Expect(Selected(combatTab2, true) and Selected(combatTab1, false)
        and combatTab1.Left.alpha == 0 and combatTab1.highlight.alpha == 0
        and combatTab1.alpha == 1 and combatTab1.Text.vg == 1 and combatTab2.Text.r == 0.95,
        "CombatConfig sub-tabs did not skin cleanly or neutralize yellow vertex color")
    Expect(Selected(firstCategory, true) and Selected(secondCategory, false)
        and firstCategory.Highlight.alpha == 0,
        "ChatConfig category highlight did not follow the initial native selection")

    frame.ChatTabManager.Tabs[3] = thirdTab
    frame.ChatTabManager:UpdateSelection(3)
    _G.ChatConfigCategory_OnClick(secondCategory)
    _G.ChatConfigCategory_UpdateEnabled(false)
    Expect(secondCategory.NormalText.r == 0.45, "disabled category still looks available")
    _G.ChatConfigCategory_UpdateEnabled(true)
    Expect(secondCategory.NormalText.r == 0.95, "selected category did not recover its title color")
    local lateRow, unrelated = FilterRow(), FilterRow()
    _G.ChatConfig_CreateCheckboxes(group, lateRow)
    _G.ChatConfig_CreateCheckboxes(Panel(nil), unrelated)
    local lateBox = Panel(nil)
    lateBox.Button = Frame(nil)
    _G.ChatConfig_CreateBoxes(availableGroup, lateBox)
    Expect(lateBox.NineSlice.TopEdge.alpha == 0 and controlButtons[lateBox.Button] ~= nil,
        "lazy Retail available channel box was not skinned")
    Expect(Selected(thirdTab, true) and Selected(firstTab, false)
        and firstTab.ActiveMiddle.alpha == 0, "recycled ChatConfig tabs lost their owned selected style")
    Expect(secondCategory.locked and Selected(secondCategory, true) and Selected(firstCategory, false),
        "clicking a native ChatConfig category left stale selected chrome")
    Expect(lateRow.NineSlice.TopEdge.alpha == 0 and unrelated.NineSlice.TopEdge.alpha == 0.5,
        "ChatConfig did not skin newly created filter rows within its own groups")
    Expect(TintedCheck(lateRow.CheckButton) and not TintedCheck(unrelated.CheckButton),
        "lazy Chat filter creation missed a checkbox or painted a foreign one")
    local newTier, newChild = Checkbox(), Checkbox()
    newTier.children[1] = newChild
    _G.ChatConfig_CreateTieredCheckboxes(tiered, newTier)
    Expect(TintedCheck(newTier) and TintedCheck(newChild), "new Combat Log parent or child missed the theme")
    newChild.checkedArt = CheckTexture(1)
    _G.ChatConfig_UpdateTieredCheckboxes(tiered, 2)
    Expect(newTier.checked and newChild.checked and TintedCheck(newChild),
        "programmatic Combat Log update did not repaint replacement check art")
    lateRow.CheckButton.disabledArt = CheckTexture(0.6)
    _G.ChatConfig_UpdateCheckboxes(group)
    Expect(TintedCheck(lateRow.CheckButton), "programmatic Chat filter update missed replacement disabled art")

    locked = true
    _G.ChatConfig_UpdateCombatTabs(1)
    _G.ChatConfig_UpdateCombatTabs(3)
    Expect(Selected(combatTab2, true), "combat tab skin changed during combat")
    tieredChild.checkedArt = CheckTexture(1)
    _G.ChatConfig_UpdateTieredCheckboxes(tiered, 1)
    Expect(not TintedCheck(tieredChild), "Combat Log checkmark changed during combat")
    frame.ChatTabManager:UpdateSelection(2)
    _G.ChatConfigCategory_OnClick(firstCategory)
    local key, refresh = next(jobs)
    Expect(key and next(jobs, key) == nil and Selected(thirdTab, true) and firstTab.ActiveMiddle.alpha == 1,
        "ChatConfig updated native cosmetics in combat or queued multiple jobs")
    locked = false
    if key then
        jobs[key] = nil
        refresh()
    end
    Expect(Selected(secondTab, true) and Selected(thirdTab, false) and Selected(firstCategory, true),
        "ChatConfig combat replay did not read the latest native selection")
    Expect(TintedCheck(tieredChild), "deferred Combat Log checkmark did not repaint")
    Expect(Selected(_G.CombatConfigTab3, true) and Selected(combatTab2, false), "combat replay kept the previous Combat Log tab")
    locked = true
    _G.ChatConfig_UpdateCombatTabs(0)
    locked = false
    local reset, repaint = next(jobs)
    if reset then jobs[reset] = nil repaint() end
    Expect(Selected(_G.CombatConfigTab3, false) and Selected(combatTab2, false), "disabled Combat Log tabs retained selection")
    GenericWindows.Disable(owner)
    Expect(frame.Border.TopLeftCorner.alpha == 1 and frame.Border.TopLeftCorner.shown
        and frame.Header.LeftBG.alpha == 1 and frame.Header.LeftBG.shown and Hidden(frame.Header)
        and frame.Header.Text.r == 1 and frame.Header.Text.g == 0.82
        and categoryPane.NineSlice.Center.shown and panel.NineSlice.Center.shown
        and firstTab.alpha == 0.6 and combatTab1.alpha == 0.75 and combatTab1.Text.vg == 0.82
        and firstRow.NineSlice.TopEdge.alpha == 0.5 and lateRow.NineSlice.TopEdge.alpha == 0.5
        and firstCategory.Highlight.alpha == 1 and thirdTab.Left.alpha == 1 and Hidden(panel),
        "ChatConfig disable did not restore native art and hide owned surfaces")
    Expect(not TintedCheck(firstRow.CheckButton) and not TintedCheck(tieredChild)
        and tieredChild.checkedArt.red == 1 and tieredChild.disabledArt.alpha == 0.6 and tieredChild.checked,
        "ChatConfig disable did not restore native marks or changed the filter value")
    local disabledRow = FilterRow()
    _G.ChatConfig_CreateCheckboxes(group, disabledRow)
    frame.ChatTabManager:UpdateSelection(3)
    Expect(disabledRow.NineSlice.TopEdge.alpha == 0.5 and Hidden(thirdTab) and not TintedCheck(disabledRow.CheckButton),
        "disabled ChatConfig hooks still styled the native window")
    _G.ChatConfigCategoryFrame, _G.ChatConfigCombatSettingsFilters = nil, nil
    _G.ChatConfigFrameOkayButton, _G.ChatConfigChannelSettingsAvailable = nil, nil
    _G.ChatConfigOtherSettingsAdditionalColors, _G.CombatConfigColorsHighlighting = nil, nil
    _G.CombatConfigTab1, _G.CombatConfigTab2, _G.CombatConfigSettingsNameEditBox = nil, nil, nil
    _G.CombatConfigTab3, _G.ChatConfigCategory_UpdateEnabled = nil, nil
    _G.ChatConfig_CreateColorSwatches, _G.ChatConfig_CreateBoxes, _G.ChatConfig_UpdateCombatTabs = nil, nil, nil
end)

-- SL6-4: RecipeBrowser hides owned row tooltips when paging onto a shorter page
-- and hides owned tab tooltips when the strip hides, without hiding foreign tooltips.
Section("recipe browser tooltip ownership", function()
    local saved = {
        GameTooltip = GameTooltip, C_TradeSkillUI = C_TradeSkillUI, C_Item = C_Item,
        C_CurrencyInfo = C_CurrencyInfo, GetProfessions = GetProfessions,
        GetProfessionInfo = GetProfessionInfo, Enum = Enum, ITEM_QUALITY_COLORS = ITEM_QUALITY_COLORS,
        SuiteCore = NS.SuiteCore, ProfessionTools = NS.ProfessionTools,
    }
    local function Noop() end
    local widgets = {}
    local function Widget()
        local w = { shown = true, events = {} }
        function w:RegisterEvent(e) self.events[e] = true end
        function w:UnregisterEvent(e) self.events[e] = nil end
        function w:SetScript(k, fn) self[k] = fn end
        function w:SetText(v) self.value = v end
        function w:IsShown() return self.shown end
        function w:IsVisible() return self.shown end
        function w:SetShown(on) self.shown = on end
        function w:Show() self.shown = true end
        function w:Hide() self.shown = false; if self.OnHide then self:OnHide() end end
        for _, k in ipairs({ "SetPoint", "SetWidth", "SetHeight", "ClearAllPoints", "SetSize",
            "SetColorTexture", "SetTexture", "SetAllPoints", "SetFrameStrata", "EnableMouse",
            "EnableMouseWheel", "SetClampedToScreen", "SetEnabled", "SetAlpha", "SetWordWrap",
            "SetTexCoord", "SetJustifyH", "SetTextColor" }) do w[k] = Noop end
        widgets[#widgets + 1] = w
        return w
    end
    local suite = {
        Finite = function(v) return type(v) == "number" and v == v end,
        Text = function(v) return v end,
        CreateFrame = function() return Widget() end,
        CreateTexture = function() return Widget() end,
        CreateFontString = function() return Widget() end,
        PrepareIconTexture = function(t) return t end,
        SetFont = Noop,
    }
    NS.SuiteCore = function() return { Suite = suite, Safety = platform.Safety, InCombat = function() return locked end } end
    NS.ProfessionTools = { Chance = function() return nil end }
    Enum = { ItemBind = { OnEquip = 2, OnUse = 3 } }
    ITEM_QUALITY_COLORS = { [3] = { r = 0, g = 0.5, b = 1 } }
    C_Item = { GetItemInfo = function() return "item", nil, 3, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, 2 end }
    C_CurrencyInfo = { GetCoinTextureString = function(n) return tostring(n) end }
    C_TradeSkillUI = {
        IsTradeSkillLinked = Noop, IsTradeSkillGuild = Noop,
        GetAllRecipeIDs = function() return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 } end,
        IsRecipeInSkillLine = function(_, line) return line == 10 end,
        GetRecipeInfo = function(id) return { recipeID = id, learned = true, name = "Recipe " .. id, icon = 12 } end,
        GetRecipeSchematic = function() return { outputItemID = 100, quantityMin = 1, reagentSlotSchematics = {} } end,
    }
    GetProfessions = function() return 1, nil, nil, 2 end
    GetProfessionInfo = function(i) return "Prof " .. i, 12, nil, nil, nil, nil, i end
    local tipOwner, tipShown = nil, false
    GameTooltip = {
        SetOwner = function(_, target) tipOwner = target end,
        IsOwned = function(_, target) return tipOwner == target end,
        SetItemByID = Noop, SetText = Noop, AddLine = Noop,
        Show = function() tipShown = true end,
        Hide = function() tipShown = false; tipOwner = nil end,
    }
    assert(loadfile(skin .. "Adapters/RecipeBrowser.lua"))("MSUF_Suite_Skin", NS)
    local rootFrame = Widget()
    function rootFrame:GetProfessionInfo() return { professionID = 10 } end
    rootFrame.CraftingPage = { SelectRecipe = Noop }
    NS.ProfessionTools.Attach(rootFrame)
    local browseBtn, tabBtn
    for _, w in ipairs(widgets) do
        if w.text and w.text.value == "Recipes" then browseBtn = w end
        if w.tip and w.line and w.OnEnter then tabBtn = w end
    end
    Expect(browseBtn and tabBtn, "RecipeBrowser strip did not create browse button and tab")
    browseBtn:OnClick()
    local panel
    for _, w in ipairs(widgets) do if w.OnMouseWheel and w.rows then panel = w end end
    local row2 = panel and panel.rows[2]
    Expect(panel and row2 and row2.recipe, "RecipeBrowser panel did not populate page 1 rows")
    local release = platform.Safety.HideOwnedTooltip
    Expect(row2.OnLeave == release and row2.OnHide == release and tabBtn.OnLeave == release and tabBtn.OnHide == release,
        "recipe rows and tabs must release tooltips through the core owner check")
    row2:OnEnter()
    Expect(tipShown and GameTooltip:IsOwned(row2), "hovered recipe row did not own tooltip")
    panel:OnMouseWheel(-1)
    Expect(panel.page == 2 and not row2:IsShown() and not tipShown and not GameTooltip:IsOwned(row2),
        "paging to a shorter recipe page retained the hidden row tooltip")
    local foreign = {}
    GameTooltip:SetOwner(foreign); GameTooltip:Show()
    row2:OnLeave()
    if row2.OnHide then row2:OnHide() end
    Expect(tipShown and GameTooltip:IsOwned(foreign), "recipe row hid a foreign tooltip")
    tabBtn:OnEnter()
    Expect(tipShown and GameTooltip:IsOwned(tabBtn), "hovered profession tab did not own tooltip")
    NS.ProfessionTools.Hide()
    Expect(not tipShown and not GameTooltip:IsOwned(tabBtn), "hiding profession strip retained the tab tooltip")
    GameTooltip:SetOwner(foreign); GameTooltip:Show()
    tabBtn:OnLeave()
    if tabBtn.OnHide then tabBtn:OnHide() end
    Expect(tipShown and GameTooltip:IsOwned(foreign), "profession tab hid a foreign tooltip")
    GameTooltip, C_TradeSkillUI, C_Item = saved.GameTooltip, saved.C_TradeSkillUI, saved.C_Item
    C_CurrencyInfo, GetProfessions, GetProfessionInfo = saved.C_CurrencyInfo, saved.GetProfessions, saved.GetProfessionInfo
    Enum, ITEM_QUALITY_COLORS = saved.Enum, saved.ITEM_QUALITY_COLORS
    NS.SuiteCore, NS.ProfessionTools = saved.SuiteCore, saved.ProfessionTools
end)

Section("pooled rows skip top-level window work and retain their contents", function()
    local motionCalls, focusCalls, attachCalls, explicitProbes = 0, 0, 0, 0
    local motionTargets = {}
    local savedTrackFocus, savedAttach = NS.WindowControls.TrackFocus, NS.WindowControls.Attach
    local savedSettingsPanel, savedIsDropdown = _G.SettingsPanel, NS.Checkmarks.IsDropdown
    local savedSurfaceAttach, savedSurfaceEnsure = NS.Surface.Attach, NS.Surface.Ensure
    local attached = {}
    if not NS.Checkmarks.IsDropdown then NS.Checkmarks.IsDropdown = function() return false end end
    NS.Surface.Attach = function(target, spec, ...)
        attached[target] = spec
        return savedSurfaceAttach(target, spec, ...)
    end
    NS.Surface.Ensure = function(target, spec, ...)
        attached[target] = spec
        return savedSurfaceEnsure(target, spec, ...)
    end
    NS.WindowControls.TrackFocus = function(frame, ...)
        focusCalls = focusCalls + 1
        return savedTrackFocus(frame, ...)
    end
    NS.WindowControls.Attach = function(frame, ...)
        attachCalls = attachCalls + 1
        return savedAttach(frame, ...)
    end
    GenericWindows.SetMenuMotionProvider(function(frame)
        motionCalls = motionCalls + 1
        motionTargets[frame] = true
    end, function() end, function() end)

    local function MakeScrollBox(name, rows)
        local box = Frame(name)
        local cbs = {}
        box.rows = rows
        function box:HasView() return true end
        function box:RegisterCallback(event, callback, owner) cbs[owner] = { event = event, callback = callback } end
        function box:UnregisterCallback(_, owner) cbs[owner] = nil end
        function box:ForEachFrame(callback)
            for _, row in ipairs(self.rows) do callback(row) end
        end
        function box:Initialize(row)
            for owner, reg in pairs(cbs) do reg.callback(owner, row) end
        end
        return box
    end

    local catRows = {}
    for i = 1, 22 do
        local r = Frame(nil)
        r.Texture = { alpha = 1 }
        r.Label = {}
        catRows[#catRows + 1] = r
    end
    local header1, header2 = Frame(nil), Frame(nil)
    header1.Label, header2.Label = {}, {}
    catRows[#catRows + 1] = header1
    catRows[#catRows + 1] = header2
    local spacer = Frame(nil)
    spacer.isSpacer = true
    catRows[#catRows + 1] = spacer

    local settingRows = {}
    for i = 1, 15 do
        local childBtn = Frame(nil)
        function childBtn:GetObjectType() return "Button" end
        function childBtn:GetFontString() return self end
        local row = Frame(nil, { childBtn })
        local mt = {
            __index = function(_, key)
                if key == "OkayButton" or key == "SearchBox" or key == "Inset" then
                    explicitProbes = explicitProbes + 1
                end
                return nil
            end,
        }
        setmetatable(row, mt)
        settingRows[#settingRows + 1] = row
    end

    local catBox = MakeScrollBox("SettingsCategoryScrollBox", catRows)
    local setBox = MakeScrollBox("SettingsListScrollBox", settingRows)
    local catList = Frame("SettingsCategoryList", { catBox })
    catList.ScrollBox = catBox
    local setList = Frame("SettingsList", { setBox })
    setList.ScrollBox = setBox
    local container = Frame("SettingsContainer", { setList })
    container.SettingsList = setList
    local panel = Frame("SettingsPanel", { catList, container })
    panel.CategoryList = catList
    panel.Container = container
    _G.SettingsPanel = panel

    counters.attach = 0
    local applied = GenericWindows.ApplyFrame(panel, "settings-bench", "window")
    local rowSurfaces, catBtnSurfaces, settingRowSurfaces = 0, 0, 0
    for i = 1, 22 do if attached[catRows[i]] then catBtnSurfaces = catBtnSurfaces + 1 end end
    for i = 1, 15 do if attached[settingRows[i]] then settingRowSurfaces = settingRowSurfaces + 1 end end
    rowSurfaces = catBtnSurfaces + (attached[header1] and 1 or 0) + (attached[header2] and 1 or 0) + settingRowSurfaces
    print(("SettingsPanel open counters: motion=%d focus=%d winAttach=%d explicitProbes=%d catBtnSurfaces=%d settingRowSurfaces=%d totalRowSurfaces=%d")
        :format(motionCalls, focusCalls, attachCalls, explicitProbes, catBtnSurfaces, settingRowSurfaces, rowSurfaces))

    Expect(applied, "SettingsPanel apply failed")
    Expect(motionTargets[panel] == true and motionCalls == 1,
        "pooled ScrollBox rows triggered TrackMenuMotion (" .. motionCalls .. " calls)")
    Expect(focusCalls == 1 and attachCalls == 1,
        "pooled ScrollBox rows triggered WindowControls focus/attach (" .. focusCalls .. "/" .. attachCalls .. ")")
    Expect(explicitProbes == 0,
        "pooled ScrollBox rows probed top-level explicit dialog fields (" .. explicitProbes .. " probes)")
    Expect(catBtnSurfaces == 22,
        "SettingsPanel CategoryList buttons lost generic row surfaces (" .. catBtnSurfaces .. ")")
    Expect(attached[header1] ~= nil and attached[header2] ~= nil and not attached[spacer],
        "SettingsPanel CategoryList headers/spacers lost expected handling")
    Expect(settingRowSurfaces == 15,
        "SettingsList rows were not skinned (" .. settingRowSurfaces .. ")")
    Expect(attached[settingRows[1].children[1]] ~= nil,
        "SettingsList child button was not skinned via TraverseTree")

    GenericWindows.Disable("settings-bench")
    GenericWindows.SetMenuMotionProvider(function() end, function() end, function() end)
    NS.WindowControls.TrackFocus, NS.WindowControls.Attach = savedTrackFocus, savedAttach
    NS.Surface.Attach, NS.Surface.Ensure = savedSurfaceAttach, savedSurfaceEnsure
    NS.Checkmarks.IsDropdown = savedIsDropdown
    _G.SettingsPanel = savedSettingsPanel
end)

Section("CheckmarksMenus warm category switches, native recolor, generation invalidation, and recycled rows", function()
    local savedER, savedSB, savedBG, savedDD, savedHook, savedGT, savedWipe =
        EventRegistry, ScrollBoxListMixin, ButtonGroupBaseMixin, DropdownButtonMixin, hooksecurefunc, GetTime, wipe
    local now = 100
    GetTime = function() return now end
    if not wipe then wipe = function(t) for k in pairs(t) do t[k] = nil end end end
    local function Registry()
        local reg = { cbs = {} }
        function reg:RegisterCallback(event, cb, owner)
            self.cbs[event] = self.cbs[event] or {}
            self.cbs[event][owner] = cb
        end
        function reg:UnregisterCallback(event, owner)
            if self.cbs[event] then self.cbs[event][owner] = nil end
        end
        function reg:Fire(event, ...)
            for owner, cb in pairs(self.cbs[event] or {}) do cb(owner, ...) end
        end
        return reg
    end
    local er = Registry()
    EventRegistry = er
    ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
    ButtonGroupBaseMixin = { Event = { Selected = "Selected" } }
    DropdownButtonMixin = { Event = { OnMenuOpen = "OnMenuOpen", OnMenuClose = "OnMenuClose" } }
    local hookCalls = 0
    hooksecurefunc = function(tbl, name, cb)
        hookCalls = hookCalls + 1
        local orig = tbl[name]
        tbl[name] = function(...)
            if orig then orig(...) end
            cb(...)
        end
    end

    local stats = { applyBtn = 0, switchSel = 0, repair = 0, fade = 0, setText = 0, trackBtn = 0 }
    local warmActive, warmGen = {}, 1
    local fixedSpecs = {}
    local localNS = {
        DB = { enabled = true, blizzardWindowsEnabled = true },
        IsCombatLocked = function() return locked end,
        Theme = { GetColor = function() return 0.9, 0.9, 0.9, 1 end },
        Cosmetics = {
            Fade = function(region)
                stats.fade = stats.fade + 1
                if type(region) == "table" then region.alpha = 0 end
                return true
            end,
            RestoreOwner = function() end,
        },
        Registry = { AddListener = function() end, RegisterRootFlush = function() end },
        BlizzardYellow = {
            TrackDropdown = function() end,
            SetSettingsText = function(labels, label, role)
                stats.setText = stats.setText + 1
                labels[label] = role
                label.role = role
            end,
            ReleaseSettings = function() end,
        },
        WindowActionSkin = {
            GetExplicitKind = function() end,
            HasOwnedStates = function() return false end,
            IsApplied = function() return false end,
            Disable = function() end,
            DisableOwner = function() end,
            Restore = function() end,
        },
        ControlSkin = {
            MarkFixedButtonSpec = function(spec, reuse)
                fixedSpecs[spec] = reuse and "stablePaint" or true
                return spec
            end,
            IsWarm = function(button, owner, spec)
                local w = warmActive[button]
                return w ~= nil and w.owner == owner and w.spec == spec and w.gen == warmGen and fixedSpecs[spec] == "stablePaint"
            end,
            SwitchFixedSelection = function(button, owner, specs, active)
                local w = warmActive[button]
                if not w or w.owner ~= owner or w.spec ~= specs[not active] or w.gen ~= warmGen then return false end
                stats.switchSel = stats.switchSel + 1
                w.spec = specs[active]
                w.active = active
                return true
            end,
            RepairBindings = function()
                stats.repair = stats.repair + 1
                return true
            end,
            ApplyButton = function(button, owner, spec)
                stats.applyBtn = stats.applyBtn + 1
                warmActive[button] = { owner = owner, spec = spec, active = spec.active == true, gen = warmGen }
                return warmActive[button]
            end,
            IsApplied = function() return false end,
            Refresh = function() return true end,
        },
        GenericWindows = { Disable = function() end },
        NativeMenuRows = { Track = function() return false end, Close = function() end },
    }
    assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", localNS)
    assert(loadfile(skin .. "Core/Checkmarks.lua"))("MSUF_Suite_Skin", localNS)
    local origTrackButton = localNS.Checkmarks.TrackButton
    localNS.Checkmarks.TrackButton = function(btn, owner, resolve)
        if btn ~= nil then stats.trackBtn = stats.trackBtn + 1 end
        return origTrackButton(btn, owner, resolve)
    end
    assert(loadfile(skin .. "Core/CheckmarksMenus.lua"))("MSUF_Suite_Skin", localNS)

    local catRows = {}
    for i = 1, 24 do
        local tex = { atlas = i == 1 and "Options_List_Active" or "Options_List_Hover", shown = i == 1, alpha = 1 }
        function tex:GetAtlas() return self.atlas end
        function tex:IsShown() return self.shown end
        function tex:GetAlpha() return self.alpha end
        local toggle = {}
        function toggle:GetObjectType() return "Button" end
        local row = { Label = {}, Texture = tex, Toggle = toggle }
        function row:UpdateStateInternal() end
        catRows[i] = row
    end
    local catBox = Registry()
    function catBox:ForEachFrame(cb) for i = 1, #catRows do cb(catRows[i]) end end
    local setBox = Registry()
    local setRows = {}
    function setBox:ForEachFrame(cb) for i = 1, #setRows do cb(setRows[i]) end end
    local panel = { CategoryList = { ScrollBox = catBox }, Container = { SettingsList = { ScrollBox = setBox } } }

    Expect(localNS.Checkmarks.TrackSettingsCategories(panel.CategoryList, "settings", panel),
        "TrackSettingsCategories failed")
    Expect(stats.applyBtn == 24 and stats.fade == 24 and stats.trackBtn == 24,
        "initial Settings category pass did not skin all 24 rows")

    -- Simulate 4 category switches (B04-B07): only 2 rows flip per switch.
    stats.applyBtn, stats.switchSel, stats.repair, stats.fade, stats.setText, stats.trackBtn = 0, 0, 0, 0, 0, 0
    local activeIdx = 1
    for step = 2, 5 do
        catRows[activeIdx].Texture.atlas, catRows[activeIdx].Texture.shown = "Options_List_Hover", false
        catRows[step].Texture.atlas, catRows[step].Texture.shown = "Options_List_Active", true
        -- Simulate native alpha reset on one unrelated row during step 3
        if step == 3 then catRows[10].Texture.alpha = 1 end
        activeIdx = step
        er:Fire("Settings.CategoryChanged", { id = step })
    end
    print(("4 Settings category switches (96 rows): applyBtn=%d switchSel=%d trackBtn=%d fade=%d setText=%d")
        :format(stats.applyBtn, stats.switchSel, stats.trackBtn, stats.fade, stats.setText))
    Expect(stats.applyBtn == 0, "warm category switches re-ran full ApplyButton (" .. stats.applyBtn .. ")")
    Expect(stats.switchSel == 8, "warm category switches did not use SwitchFixedSelection on 2 rows/switch (" .. stats.switchSel .. ")")
    Expect(stats.trackBtn == 0, "warm category switches redundantly tracked Toggle (" .. stats.trackBtn .. ")")
    Expect(stats.fade == 9 and catRows[10].Texture.alpha == 0,
        "warm category switches did not limit Fade to changed/reset textures (" .. stats.fade .. ")")
    Expect(stats.setText == 96, "native label recolor was skipped (" .. stats.setText .. ")")

    -- Generation bump (theme change) must invalidate warm fast-path and re-apply all 24 rows.
    warmGen = warmGen + 1
    stats.applyBtn, stats.switchSel, stats.trackBtn = 0, 0, 0
    er:Fire("Settings.CategoryChanged", { id = 6 })
    Expect(stats.applyBtn == 24 and stats.trackBtn == 24,
        "new theme generation did not fall back to full ApplyButton (" .. stats.applyBtn .. ")")

    -- Recycled category row (OnInitializedFrame) must repair bindings, re-fade Texture, and re-track Toggle.
    stats.applyBtn, stats.switchSel, stats.repair, stats.fade, stats.trackBtn = 0, 0, 0, 0, 0
    catBox:Fire("OnInitializedFrame", catRows[1])
    Expect(stats.applyBtn == 0 and stats.repair == 1 and stats.fade == 1 and stats.trackBtn == 1,
        "recycled category row did not repair bindings/fade/toggle")

    -- A pooled row can receive new children even during the same frame.
    local childA, childB = {}, {}
    local controlRow = { Text = {} }
    function controlRow:DisplayEnabled() end
    function controlRow:GetChildren() return childA, childB end
    stats.trackBtn = 0
    setBox:Fire("OnInitializedFrame", controlRow)
    childB = {}
    setBox:Fire("OnInitializedFrame", controlRow)
    Expect(stats.trackBtn == 6 and controlRow.Text.role == "text", "recycled settings row lost controls")

    -- Combat safety: no hooks installed during combat lockdown.
    local combatRow = { Label = {}, Texture = catRows[2].Texture }
    function combatRow:UpdateStateInternal() end
    local hooksBefore = hookCalls
    locked = true
    catBox:Fire("OnInitializedFrame", combatRow)
    locked = false
    Expect(hookCalls == hooksBefore, "hook installed during combat lockdown")

    localNS.Checkmarks.ReleaseMenus()
    EventRegistry, ScrollBoxListMixin, ButtonGroupBaseMixin, DropdownButtonMixin, hooksecurefunc, GetTime, wipe =
        savedER, savedSB, savedBG, savedDD, savedHook, savedGT, savedWipe
end)

if #failures > 0 then
    error(#failures .. " adapter check(s) failed:\n  " .. table.concat(failures, "\n  "))
end
print("Suite skin generic windows: " .. checks .. " checks passed")
