-- Shared by the suite contract tests (not a test itself). Files load in TOC
-- order, so the tests follow load-order changes without their own file lists.
local Support = {}

local function HostRoot(root)
    return os.getenv("MSUF_SUITE_TEST_HOST") or root .. "/../MidnightSimpleUnitFrames-7.0"
end

Support.HostRoot = HostRoot

-- Full contracts retain the archived bridge. Development binds only the selected Core.
function Support.CompatibilityHosts(root)
    local current = HostRoot(root)
    local legacy = root .. "/../_repo_backups/6.22"
    return os.getenv("MSUF_SUITE_TEST_HOST") and { current } or { legacy, current }, current
end

function Support.StrictSecrets(root)
    return dofile(HostRoot(root) .. "/tools/tests/classpower_secrets.lua")
end

-- Load the real helpers independently of module fixtures that wrap loadfile.
function Support.LoadPlatform(root, host)
    local platform = {}
    local path = root .. "/MSUF_Suite/Core/Platform.lua"
    local file = assert(io.open(path, "rb"))
    local source = file:read("*a")
    file:close()
    local loadPlatform = assert(loadstring(source, "@" .. path))
    setfenv(loadPlatform, setmetatable({ _G = { MSUF_NS = host or {} } }, { __index = _G }))
    loadPlatform("MSUF_Suite", platform)
    return platform
end

-- Joint development contracts use the selected Core's real layer owner.
-- Standalone fixtures retain Platform's fallback for hosts without layers.
function Support.LayerPlatform(root)
    local path, host = os.getenv("MSUF_SUITE_TEST_HOST"), {}
    if path then
        local load = assert(loadfile(path .. "/MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Layers.lua"))
        load("MidnightSimpleUnitFrames", host)
    end
    return Support.LoadPlatform(root, host), host.UF and host.UF.Layers
end

function Support.IconSampling(root, suite)
    suite.PrepareIconTexture = Support.LoadPlatform(root).PrepareIconTexture
    return suite
end

-- Blizzard and the Suite dialog runtime both return a hoverable radio
-- descriptor. Keep each picker separate so stale choices can be replayed.
function Support.ReadOverlapMenu(owner, build)
    local choices = {}
    local function Radio(_, label, _, choose)
        local entry = { label = label, choose = choose }
        function entry:SetOnEnter(callback) self.enter = callback end
        function entry:SetOnLeave(callback) self.leave = callback end
        choices[#choices + 1] = entry
        return entry
    end
    build(owner, { CreateTitle = function() end, CreateRadio = Radio })
    return choices
end

-- The game supplies a separate namespace for the native editor-content addon.
function Support.InstallEditorLoader(api, loadAddon)
    local native = api.LoadAddOn
    local loaded
    api.LoadAddOn = function(addon, ...)
        if addon == "MSUF_Suite_EditorContent" then
            if not loaded then
                loadAddon(addon, {})
                loaded = true
            end
            return true
        end
        return native(addon, ...)
    end
end
-- Most fixtures never load Blizzard's mail UI or other native add-ons.
if not EventUtil then EventUtil = { ContinueOnAddOnLoaded = function() end } end
-- These native APIs exist on both supported clients. Most contracts do not
-- care about character color; tests that do supply their own fixture.
if not UnitClass then UnitClass = function() return nil end end
if not C_ClassColor then C_ClassColor = { GetClassColor = function() return nil end } end
if not C_InstanceEncounter then C_InstanceEncounter = { IsEncounterInProgress = function() return false end } end
-- The player's combat flag exists on both clients too. Without a fixture of
-- its own, a test's flag follows its lockdown; a test of the combat start
-- (PLAYER_REGEN_DISABLED, the flag already true, the lockdown still false)
-- supplies one.
if not UnitAffectingCombat then
    UnitAffectingCombat = function(unit)
        return unit == "player" and type(InCombatLockdown) == "function" and InCombatLockdown() == true
    end
end
-- The client's strsplit(delimiter, text): every piece, empty ones included.
if not strsplit then
    strsplit = function(delimiter, text)
        local pieces, start = {}, 1
        while true do
            local at = text:find(delimiter, start, true)
            if not at then break end
            pieces[#pieces + 1] = text:sub(start, at - 1)
            start = at + #delimiter
        end
        pieces[#pieces + 1] = text:sub(start)
        return unpack(pieces)
    end
end

-- The Suite's anchor point list (NS.AnchorPoints, MSUF_Suite/Core/
-- SuiteCatalog.lua), read from the shipped file.
-- The client's issecretvalue never changes, so the skin's Safety reads it
-- once, at load. A contract that turns values secret part-way still assigns
-- the global; call this before Safety loads, and the function Safety keeps
-- answers with whatever the global holds at each call (the function there
-- before, or nothing secret, while the global is this stand-in or nil).
function Support.SecretValues()
    local before = issecretvalue
    local standIn
    standIn = function(value)
        local current = issecretvalue
        if current == standIn then current = before end
        if current == nil then return false end
        return current(value)
    end
    issecretvalue = standIn
    return standIn
end

function Support.AnchorPoints(root)
    local file = assert(io.open(root .. "/MSUF_Suite/Core/SuiteCatalog.lua", "rb"))
    local source = file:read("*a")
    file:close()
    local list = assert(source:match("\nNS%.AnchorPoints = (%b{})"), "NS.AnchorPoints is missing from SuiteCatalog.lua")
    return assert(loadstring("return " .. list))()
end

-- STYLE > Shapes with every target Square, the profile default (today's art),
-- for a harness without the real resolver (MSUF_Suite/Core/Shape.lua needs
-- every module's catalog): its readers. No target has an own choice and the
-- Skin's Round all windows never counts; a fixture that needs either loads
-- the real resolver. Given the namespace `ns`, it becomes ns.Shape (an
-- existing ns.Shape keeps its other fields) beside the real ShapeArt.lua.
-- The one square stub of the tests; returns the resolver.
local SQUARE = {
    Family = function() return "square" end, Size = function() return 2 end, Strength = function() return 2 end, Lean = function() return 1 end,
    Revision = function() return 0 end, Global = function() return "square", 2, 1 end,
    IsExplicit = function() return false end, RoundsAllWindows = function() return false end,
}
function Support.SquareShape(root, ns)
    local shape = ns and ns.Shape or {}
    for name, read in pairs(SQUARE) do shape[name] = read end
    if ns then
        ns.Shape = shape
        if not ns.ShapeArt then assert(loadfile(root .. "/MSUF_Suite/Core/ShapeArt.lua"))("MSUF_Suite", ns) end
    end
    return shape
end

-- On a stub Suite table S (a QoL module loaded without its Bootstrap.lua), the
-- QoL shape helpers as Square leaves them: no painter call, no outline.
function Support.QoLSquareShapes(S)
    local function None() return nil end
    S.QoLShapeBar, S.QoLShapePanel, S.QoLRing, S.QoLSwapLines = None, None, None, None
    S.QoLShapeCard, S.QoLShapeIcon, S.QoLShapePanelTrial = None, None, None
    return S
end

-- Isolated QoL module tests load one file without the addon's Bootstrap.lua.
-- Install the real palette bridge (with the cards and S.PlaceHost) with a
-- minimal core namespace that has the Suite's anchor points, and the shared
-- windows and copy dialog (MSUF_Suite_Modules/Dialogs.lua). palettes
-- (optional) replaces the single default palette.
function Support.QoLStyleFixture(root, suite, palettes)
    Support.IconSampling(root, suite)
    suite.ResolveFont = suite.ResolveFont or function(key) return key and key ~= "" and key or nil end
    suite.GlobalFontPath = suite.GlobalFontPath or function() return "font" end
    suite.SetStyledFont = suite.SetStyledFont or function(...) return suite.SetFont(...) end
    assert(loadfile(root .. "/MSUF_Suite_Modules/Dialogs.lua"))("MSUF_Suite_Modules", { Suite = suite })
    suite.RGB = suite.RGB or function() return 1, 1, 1 end
    local previous = _G.MSUFSuite
    _G.MSUFSuite = { Suite = suite, QoLVisualStyles = palettes or {
        [1] = { background = "0a1220", border = "41627a", accent = "57c7df",
            text = "f4f7fb", muted = "aab5c2" },
    }, Finish = function(callback, ...) return true, callback(...) end, AnchorPoints = Support.AnchorPoints(root),
        CDM = { SoundKitFiles = { [316401] = 7466002 } },
        RGB = suite.RGB }
    Support.SquareShape(root, _G.MSUFSuite)
    -- The core's QoL card palette, which Bootstrap.lua publishes on the Suite table.
    assert(loadfile(root .. "/MSUF_Suite/Core/QoLCardPalette.lua"))("MSUF_Suite", _G.MSUFSuite)
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Bootstrap.lua"))(
        "MSUF_Suite_QualityOfLife", {})
    _G.MSUFSuite = previous
end

-- The client's dialogs for Suite questions (Blizzard_StaticPopup/
-- StaticPopup.lua, Blizzard_StaticPopup_Game/GameDialogDefs.lua and
-- GameDialog.lua; the same on upstream/live and upstream/forever).
-- StaticPopupDialogs is Blizzard's table: an entry written by an addon
-- raises. The generic confirmation and input box take text, labels and
-- callbacks as data and allow several dialogs at a time. Four dialog frames
-- are shared by every dialog, so an edit box keeps what a caller set on it
-- (SetNumeric, SetMaxLetters) into the next dialog; hiding clears its text.
-- The input box's Accept and Enter work only while its text is not empty.
-- Returns dialogs: Last(which) (the newest shown) and Count(which); Accept,
-- Cancel, Enter and Escape (the edit box's: a hide without cancel) answer
-- one.
function Support.StaticPopups()
    local dialogs, shown = { frames = {} }, {}
    local GENERIC = {
        GENERIC_CONFIRMATION = { accept = "Yes", cancel = "No" },
        GENERIC_INPUT_BOX = { accept = "Done", cancel = "Cancel", hasEditBox = true },
    }
    StaticPopupDialogs = setmetatable({}, {
        __index = GENERIC,
        __newindex = function(_, key) error("an addon wrote " .. tostring(key) .. " into Blizzard's StaticPopupDialogs") end,
    })
    local function Frame()
        local dialog = { shown = false }
        local edit = { text = "", numeric = false, maxLetters = 0 }
        function edit:SetText(value)
            self.text = value
            dialog.acceptEnabled = value ~= ""
            if self.onTextChanged then self.onTextChanged(self) end
        end
        function edit:GetText() return self.text end
        function edit:SetNumeric(value) self.numeric = value == true end
        function edit:HookScript(name, callback) assert(name == "OnTextChanged" and not self.onTextChanged); self.onTextChanged = callback end
        function edit:IsNumeric() return self.numeric end
        function edit:SetMaxLetters(value) self.maxLetters = value end
        function edit:SetCountInvisibleLetters() end
        function edit:HighlightText() self.highlighted = true end
        function edit:GetParent() return dialog end
        function dialog:GetEditBox() return edit end
        function dialog:IsShown() return self.shown end
        function dialog:Hide()
            if not self.shown then return end
            self.shown = false
            for i = #shown, 1, -1 do
                if shown[i] == self then table.remove(shown, i) end
            end
            local onHide = self.onHide
            self.onHide = nil
            if onHide then onHide(self) end
            edit:SetText("")
        end
        return dialog
    end
    for i = 1, 4 do dialogs.frames[i] = Frame() end
    local function Cancel(dialog)
        local data = dialog.data
        dialog:Hide()
        if data and data.cancelCallback then data.cancelCallback() end
    end
    StaticPopup_Show = function(which, _, _, data, _, onHide)
        local info = GENERIC[which]
        if not info then error("Dialog " .. tostring(which) .. " does not exist.") end
        for _, open in ipairs(shown) do
            if open.which == which and open.data == data then Cancel(open) break end
        end
        local dialog
        for _, frame in ipairs(dialogs.frames) do
            if not frame.shown then dialog = frame break end
        end
        if not dialog then
            if data.cancelCallback then data.cancelCallback() end
            return nil
        end
        dialog.which, dialog.data, dialog.onHide = which, data, onHide
        dialog.text = string.format(data.text, data.text_arg1, data.text_arg2)
        dialog.acceptText = data.acceptText or info.accept
        dialog.cancelText = data.cancelText or info.cancel
        dialog.alert = which == "GENERIC_CONFIRMATION" and data.showAlert == true
        if info.hasEditBox then
            dialog:GetEditBox():SetMaxLetters(data.maxLetters or 24)
            dialog.acceptEnabled = dialog:GetEditBox():GetText() ~= ""
        end
        dialog.shown = true
        shown[#shown + 1] = dialog
        return dialog
    end
    StaticPopup_ShowCustomGenericConfirmation = function(data, inserted)
        StaticPopup_Show("GENERIC_CONFIRMATION", nil, nil, data, inserted)
    end
    StaticPopup_ShowCustomGenericInputBox = function(data, inserted)
        StaticPopup_Show("GENERIC_INPUT_BOX", nil, nil, data, inserted)
    end
    StaticPopup_Hide = function(which, data)
        for i = #shown, 1, -1 do
            local dialog = shown[i]
            if dialog and dialog.which == which and (not data or data == dialog.data) then dialog:Hide() end
        end
    end
    function dialogs.Last(which)
        for i = #shown, 1, -1 do
            if shown[i].which == which then return shown[i] end
        end
    end
    function dialogs.Count(which)
        local count = 0
        for _, dialog in ipairs(shown) do
            if dialog.which == which then count = count + 1 end
        end
        return count
    end
    function dialogs.Accept(dialog)
        assert(dialog and dialog.shown, "no shown dialog to accept")
        local data = dialog.data
        if dialog.which == "GENERIC_INPUT_BOX" then
            assert(dialog.acceptEnabled, "Accept is disabled while the input box is empty")
            data.callback(dialog:GetEditBox():GetText())
        else
            data.callback()
        end
        dialog:Hide()
    end
    function dialogs.Enter(dialog)
        if not dialog.acceptEnabled then return end
        dialog.data.callback(dialog:GetEditBox():GetText())
        dialog:Hide()
    end
    dialogs.Cancel = Cancel
    function dialogs.Escape(dialog) dialog:Hide() end
    return dialogs
end

-- Opt-in: the shipped combat and restriction rules of MSUF_Suite/Core/
-- Platform.lua (Suite.InCombat, ChatLocked, GroupActionsRestricted,
-- RestrictedNotice) for module tests with a stub core namespace. env holds
-- the client functions they read (InCombatLockdown, UnitAffectingCombat,
-- C_ChatInfo, C_RestrictedActions, Enum); Text translates like the test's
-- Suite.Text. The player's combat flag (UnitAffectingCombat("player")) is
-- true from PLAYER_REGEN_DISABLED, before the lockdown, to
-- PLAYER_REGEN_ENABLED; without a flag of its own, a test gets one that
-- follows its lockdown.
function Support.Platform(root, env)
    if not env.UnitAffectingCombat and env.InCombatLockdown then
        local locked = env.InCombatLockdown
        env.UnitAffectingCombat = function(unit)
            assert(unit == "player", "the combat rules read the player's combat flag only")
            return locked()
        end
    end
    local file = assert(io.open(root .. "/MSUF_Suite/Core/Platform.lua", "rb"))
    local source = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    local block = assert(source:match("\n(function Suite%.InCombat%(event%)\n.-\nfunction Suite%.RestrictedNotice%(%)\n.-\nend)\n"),
        "the combat and restriction rules are missing from Platform.lua")
    local chunk = assert(loadstring("local Suite = ...\n" .. block .. "\nreturn Suite"))
    setfenv(chunk, env)
    return chunk({ Text = env.Text or function(text) return text end })
end

-- The client sends PLAYER_REGEN_DISABLED while InCombatLockdown() is still
-- false; tests fire that event first and only then turn their lockdown on.
-- isFighting (optional) is the player's combat flag, which is already true
-- then.
function Support.InCombat(root, isLocked, isFighting)
    return Support.Platform(root, { InCombatLockdown = isLocked, UnitAffectingCombat = isFighting }).InCombat
end

-- The client's combat start: PLAYER_REGEN_DISABLED arrives while
-- InCombatLockdown() is still false and the player's combat flag is already
-- true. Runs handler(frame, event) as a handler of that dispatch;
-- setFlag(true) and setFlag(false) switch the test's combat flag around it,
-- and the test's lockdown stays as it is. Returns the handler's results.
function Support.CombatStart(setFlag, handler)
    setFlag(true)
    local results = { handler({}, "PLAYER_REGEN_DISABLED") }
    setFlag(false)
    return unpack(results, 1, table.maxn(results))
end

-- The client's slash command registry (Blizzard_ChatFrameBase/Shared:
-- ChatFrameSetup.lua, ChatFrameUtil.lua ImportListToHash, ChatFrameEditBox.lua
-- ParseText). SlashCmdList carries a proxy metatable; every typed command
-- first imports the list (aliases into hash_SlashCmdList, handlers into the
-- proxy, list wiped) and then runs what hash_SlashCmdList holds.
function Support.SlashRegistry()
    local proxy = {}
    SlashCmdList = setmetatable({}, { __index = proxy })
    hash_SlashCmdList = {}
    local registry = { proxy = proxy }
    function registry.Import()
        local imported = {}
        for key, handler in pairs(SlashCmdList) do
            local index = 1
            local tag = _G["SLASH_" .. key .. index]
            while tag do
                hash_SlashCmdList[tag:upper()] = handler
                index = index + 1
                tag = _G["SLASH_" .. key .. index]
            end
            proxy[key] = handler
            imported[#imported + 1] = key
        end
        for _, key in ipairs(imported) do rawset(SlashCmdList, key, nil) end
    end
    -- Returns true when a handler ran for the typed text.
    function registry.Type(text)
        registry.Import()
        local command, message = text:match("^(/%S+)%s*(.-)$")
        local handler = hash_SlashCmdList[command:upper()]
        if not handler then return false end
        handler(message)
        return true
    end
    return registry
end

-- Blizzard_UIParentPanelManager as addon code meets it: ShowUIPanel and
-- HideUIPanel refuse a call from addon code in combat (the "interface action
-- blocked" message, no Lua error); otherwise the secure delegate shows or
-- hides the panel. ToggleCharacter runs CharacterFrame's tab code in the
-- caller's context, which addon code must not do. inCombat() is the
-- fixture's InCombatLockdown().
function Support.UIPanels(inCombat)
    local panels = { shown = 0, hidden = 0, blocked = 0 }
    InCombatLockdown = inCombat
    ShowUIPanel = function(frame)
        if inCombat() then panels.blocked = panels.blocked + 1 return end
        if not frame:IsShown() then
            panels.shown = panels.shown + 1
            frame:Show()
        end
    end
    HideUIPanel = function(frame)
        if inCombat() then panels.blocked = panels.blocked + 1 return end
        if frame:IsShown() then
            panels.hidden = panels.hidden + 1
            frame:Hide()
        end
    end
    ToggleCharacter = function() error("ToggleCharacter ran CharacterFrame's tab code from addon code") end
    return panels
end

-- Frames that receive client events: frames:Create() is a CreateFrame stand-in;
-- frames.Fire(event, ...) runs OnEvent on every frame registered for it, as
-- the client does for a synchronous event raised inside an API call.
function Support.EventFrames()
    local frames = { list = {} }
    function frames.Create()
        local frame = { events = {}, scripts = {} }
        function frame:SetScript(name, callback) self.scripts[name] = callback end
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:UnregisterAllEvents() self.events = {} end
        frames.list[#frames.list + 1] = frame
        return frame
    end
    function frames.Fire(event, ...)
        for _, frame in ipairs(frames.list) do
            if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
        end
    end
    return frames
end

-- Blizzard's tooltip data processor (Blizzard_SharedXMLGame/Tooltip/
-- TooltipDataHandler.lua) for isolated tooltip helper tests: post-calls per
-- tooltip type and line pre-calls are recorded; fixture.Run(kind, tooltip,
-- data) runs the post-calls of one build. Loads the shared TooltipLines.lua.
-- Loads the Suite's real catalog, editor and host in an isolated client for page contracts.
function Support.MenuOptions(root, flavor, host)
    flavor, host = flavor or "Mainline", host or HostRoot(root)
    local menuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
    local mw = menuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true })
    local env, world = mw.env, mw.world
    local methods = world.widgets.Methods
    for _, name in ipairs({ "ClearTextureSlice", "SetTextureSliceMargins", "SetTextureSliceMode", "SetGradient",
        "SetVertexOffset", "SetStartPoint", "SetEndPoint", "SetThickness", "SetPointsOffset", "SetTextHeight" }) do
        methods[name] = methods[name] or function(self, ...) self[name .. "Args"] = { ... } end
    end
    methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
    methods.CreateMaskTexture = methods.CreateMaskTexture or function(self) return self:CreateTexture() end
    methods.AddMaskTexture = methods.AddMaskTexture or function(self, mask) self.mask = mask end
    methods.RemoveMaskTexture = methods.RemoveMaskTexture or function(self) self.mask = nil end
    methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() end
    env.C_AddOns = {
        IsAddOnLoaded = function(name) local loaded = name:match("^MidnightSimpleUnitFrames") ~= nil return loaded, loaded end,
        DoesAddOnExist = function(name) return name:match("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end,
        LoadAddOn = function() return false, "MISSING" end, GetNumAddOns = function() return 0 end,
        GetAddOnMetadata = function() end,
    }
    env.InCombatLockdown = function() return false end
    env.C_CVar.GetCVar = function() return "1" end
    env.C_GameRules = { IsGameRuleActive = function() return false end }
    -- A client string; the world stubs unknown globals as tables (the profile variants format this title).
    env.TRAINING_ROOM_ENCOUNTER_PANEL_TITLE = "Training Room"
    local function LoadAddon(addon, ns)
        -- WoW Forever loads the Mainline TOC, as in the host world.
        for _, name in ipairs(Support.TocFiles(root, addon, world.client.tocSuffix or flavor)) do
            local ok, err = world:LoadFile(root .. "/" .. addon .. "/" .. name, addon, ns)
            assert(ok, tostring(err))
        end
    end
    LoadAddon("MSUF_Suite", {})
    assert(env.MSUFSuite.Database.Initialize(nil))
    local pages = {}
    Support.InstallEditorLoader(env.C_AddOns, LoadAddon)
    LoadAddon("MSUF_Suite_Options", pages)
    return pages, mw
end

function Support.LoadTooltipPositions(root, ns)
    local catalogBuild = ns.CatalogBuild
    ns.CatalogBuild = { Add = function() end, Module = function() return { rules = { enabled = {} } } end }
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/Tooltips.lua"))("MSUF_Suite", ns)
    ns.CatalogBuild = catalogBuild
end

function Support.TooltipFixture(root, suite, ns)
    ns.Safety.CanAccessFrame = ns.Safety.CanAccessFrame or function(frame)
        return suite.Public(frame) and type(frame) == "table" and not ns.Safety.IsForbidden(frame)
            and frame.contextAllowed ~= false
    end
    local fixture = { post = {}, pre = {} }
    TooltipDataProcessor = {
        AllTypes = "ALL",
        AddTooltipPostCall = function(kind, callback)
            local list = fixture.post[kind] or {}
            fixture.post[kind] = list
            list[#list + 1] = callback
        end,
        AddLinePreCall = function(kind, callback) fixture.pre[kind] = callback end,
    }
    if not canaccesstable then canaccesstable = function() return true end end
    assert(loadfile(root .. "/MSUF_Suite_Modules/TooltipLines.lua"))(
        "MSUF_Suite_QualityOfLife", { NS = ns, Suite = suite })
    function fixture.Run(kind, tooltip, data)
        for _, callback in ipairs(fixture.post.ALL or {}) do callback(tooltip, data) end
        for _, callback in ipairs(fixture.post[kind] or {}) do callback(tooltip, data) end
    end
    return fixture
end

-- The client's frame clock and C_Timer (UITimerDocumentation.lua): GetTime()
-- is the time of the current frame, and a callback fires on the first frame
-- at or after its due time, never inside the call that scheduled it (a delay
-- of 0 means the next frame). C_Timer.After cannot be cancelled; NewTimer and
-- NewTicker return a handle with Cancel and IsCancelled and pass it to the
-- callback. clock.Frame(dt) runs one frame, clock.Advance(seconds) frames
-- until that much time passed; clock.native counts the C_Timer calls.
function Support.Clock(start)
    local clock = { now = start or 1000, frame = 1 / 60, native = 0, tickers = 0 }
    local entries, sequence = {}, 0
    local function Add(seconds, callback)
        assert(type(seconds) == "number" and seconds == seconds, "C_Timer needs a number of seconds")
        assert(type(callback) == "function", "C_Timer needs a callback function")
        sequence = sequence + 1
        entries[#entries + 1] = { at = clock.now + math.max(0, seconds), sequence = sequence, callback = callback }
        clock.native = clock.native + 1
    end
    local function Handle()
        local handle = { cancelled = false }
        function handle:Cancel() self.cancelled = true end
        function handle:IsCancelled() return self.cancelled end
        return handle
    end
    GetTime = function() return clock.now end
    C_Timer = {
        After = Add,
        NewTimer = function(seconds, callback)
            local handle = Handle()
            Add(seconds, function()
                if handle.cancelled then return end
                handle.cancelled = true
                callback(handle)
            end)
            return handle
        end,
        NewTicker = function(seconds, callback, iterations)
            local handle, left = Handle(), iterations
            clock.tickers = clock.tickers + 1
            local function Tick()
                if handle.cancelled then return end
                if left then
                    left = left - 1
                    if left <= 0 then handle.cancelled = true end
                end
                if not handle.cancelled then Add(seconds, Tick) end
                callback(handle)
            end
            Add(seconds, Tick)
            return handle
        end,
    }
    function clock.Frame(dt)
        clock.now = clock.now + (dt or clock.frame)
        local limit = sequence
        while true do
            local best
            for i, entry in ipairs(entries) do
                if entry.sequence <= limit and entry.at <= clock.now + 1e-9 then
                    local current = entries[best]
                    if not current or entry.at < current.at
                        or (entry.at == current.at and entry.sequence < current.sequence) then best = i end
                end
            end
            if not best then return end
            table.remove(entries, best).callback()
        end
    end
    function clock.Advance(seconds)
        local target = clock.now + seconds
        repeat clock.Frame(math.min(clock.frame, target - clock.now)) until clock.now >= target - 1e-9
    end
    function clock.Queued()
        return #entries
    end
    return clock
end

-- MSUF_Suite_Modules/Timers.lua for module tests with a stub context: loads
-- the shipped timer methods once per suite table (suite.instances is the
-- module registry they read, ns.Dispatch runs the callbacks) and returns
-- Context(id, module, fields), which registers module under id and gives the
-- stub context `fields` the real ctx:After, Coalesce, Ticker and Cancel.
function Support.ModuleTimers(root, suite, ns)
    suite.instances = suite.instances or {}
    local methods = {}
    assert(loadfile(root .. "/MSUF_Suite_Modules/Timers.lua"))("MSUF_Suite_Modules",
        { NS = ns, Suite = suite, Context = methods })
    local meta = { __index = methods }
    return function(id, module, fields)
        suite.instances[id] = module
        local context = setmetatable(fields or {}, meta)
        context.id = id
        return context
    end
end

-- The named Context:Event option (Runtime.lua) of an event the module also
-- handles in combat: an options table with inCombat = true.
function Support.InCombatOption(options)
    return type(options) == "table" and options.inCombat == true
end

-- What Context:Event (Runtime.lua) registers for a callback: a job's event
-- function, since Dispatch takes functions only. Stub contexts use it too.
function Support.EventCallback(callback)
    if type(callback) == "table" then return callback:EventFunction() end
    return callback
end

-- The client's securecallfunction: an error is reported, nothing returned.
-- It takes a function only; a callable table is refused, as the client may.
function Support.Dispatcher(reported)
    return function(callback, ...)
        assert(type(callback) == "function", "securecallfunction needs a function, got " .. type(callback))
        local results = { pcall(callback, ...) }
        if not results[1] then reported[#reported + 1] = tostring(results[2]) return end
        return unpack(results, 2)
    end
end

function Support.TocFiles(root, addon, flavor)
    local path = root .. "/" .. addon .. "/" .. addon .. "_" .. (flavor or "Mainline") .. ".toc"
    local toc = assert(io.open(path, "rb"), "missing " .. path)
    local text = toc:read("*a"):gsub("\r", "")
    toc:close()
    local files = {}
    for line in text:gmatch("[^\n]+") do
        line = line:match("^%s*(.-)%s*$")
        if line ~= "" and line:sub(1, 1) ~= "#" then files[#files + 1] = (line:gsub("\\", "/")) end
    end
    return files
end

-- Native LoadAddOn fixture for the real selected-language companion. Unknown
-- names remain with the caller's module/missing-addon model.
function Support.LoadLocaleAddon(root, addon, environment)
    if addon ~= "MSUF_Suite_Locales" then return false end
    for _, file in ipairs(Support.TocFiles(root, addon)) do
        local chunk = assert(loadfile(root .. "/" .. addon .. "/" .. file))
        if environment then setfenv(chunk, environment) end
        chunk(addon, {})
    end
    return true
end

-- Adds the host bridge's named getters (MSUF_Suite/Core/HostBridgeRuntime.lua)
-- to a stand-in Suite's bridge, creating the bridge when it has none. They
-- read MSUF's globals at call time, as in the client. Returns the bridge.
function Support.HostBridgeGetters(root, suite)
    suite.HostBridge = suite.HostBridge or {}
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", suite)
    return suite.HostBridge
end

-- Native LoadAddOn fixture for the load-on-demand setup presets: the addon's
-- files run with their own private table, as in the client, after the Suite
-- core published itself as _G.MSUFSuite (Core/Presets.lua takes the strings).
function Support.LoadPresetsAddon(root, addon)
    if addon ~= "MSUF_Suite_Presets" then return false end
    local private = {}
    for _, file in ipairs(Support.TocFiles(root, addon)) do
        assert(loadfile(root .. "/" .. addon .. "/" .. file))(addon, private)
    end
    return true
end

-- Loads the addon's Lua files up to and including `through` (for example
-- "Core/Suite.lua"). Files listed in `skip` are left out.
function Support.Load(root, addon, namespace, through, skip, flavor)
    local reached = through == nil
    for _, file in ipairs(Support.TocFiles(root, addon, flavor)) do
        if file:match("%.lua$") and not (skip and skip[file]) then
            assert(loadfile(root .. "/" .. addon .. "/" .. file))(addon, namespace)
        end
        if file == through then reached = true; break end
    end
    assert(reached, tostring(through) .. " is not listed in the " .. addon .. " TOC")
    return namespace
end

-- The Suite's profile name rule (MSUF_Suite/Core/Database.lua). The skin's
-- profile store asks MSUFSuite.Database for it, as in the client, where the
-- skin loads after MSUF_Suite. Gives suite (default _G.MSUFSuite, created
-- when missing) the real Database unless it has one, publishes it as
-- _G.MSUFSuite and returns it.
function Support.SuiteProfileNames(root, suite)
    suite = suite or _G.MSUFSuite or {}
    if not suite.Database then
        local core = {}
        assert(loadfile(root .. "/MSUF_Suite/Core/Database.lua"))("MSUF_Suite", core)
        suite.Database = core.Database
    end
    _G.MSUFSuite = suite
    return suite
end

-- The Suite core's skin boundary (MSUF_Suite/Integrations/MapkoSkin.lua) with
-- its chat colour ledger, which the skin's chat adapter keeps in
-- MSUFSuite.Skin, as in the client, where the skin loads after MSUF_Suite.
-- Gives suite (default _G.MSUFSuite, created when missing) the real boundary
-- and the core readers it uses unless it has them, and a fresh saved-
-- variables root unless it has one; publishes it as _G.MSUFSuite and
-- returns it.
function Support.SuiteSkinBoundary(root, suite)
    suite = suite or _G.MSUFSuite or {}
    Support.IconSampling(root, suite)
    suite.RootDB = suite.RootDB or {}
    suite.PublicText = suite.PublicText or function(value)
        return type(value) == "string" and value ~= "" and value or nil
    end
    suite.Finite = suite.Finite or function(value)
        return type(value) == "number" and value == value and value > -math.huge and value < math.huge
    end
    suite.Dispatch = suite.Dispatch or securecallfunction
    suite.Finish = suite.Finish or function(callback, ...) return true, callback(...) end
    suite.ChatState = suite.ChatState or Support.ChatStateMock()
    UnitGUID = UnitGUID or function() return "Player-1" end
    if not suite.CharacterData then
        assert(loadfile(root .. "/MSUF_Suite/Core/CharacterData.lua"))("MSUF_Suite", suite)
    end
    if not (suite.Skin and suite.Skin.RememberChatColor) then
        assert(loadfile(root .. "/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite", suite)
    end
    _G.MSUFSuite = suite
    return suite
end

-- The step of a MIGRATIONS entry (MSUF_Suite/Core/Suite.lua) found by the
-- function it runs, and the number of steps, so that a test does not depend on
-- the order in which branches appended their steps.
function Support.MigrationStep(root, name)
    local file = assert(io.open(root .. "/MSUF_Suite/Core/Suite.lua", "rb"))
    local source = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    local block = assert(source:match("\nlocal MIGRATIONS = {\n(.-)\n}\n"), "MIGRATIONS table not found")
    local steps, step = 0, nil
    for line in (block .. "\n"):gmatch("(.-)\n") do
        local run = line:match("^%s*{ run = ([%w_%.]+)")
        if run then
            steps = steps + 1
            if run == name then step = steps end
        end
    end
    return assert(step, "no migration step runs " .. name), steps
end

-- One module's catalog defaults (MSUF_Suite/Core/Catalog/<file>.lua): the
-- complete config the controller hands a module whose profile changed
-- nothing. Tests then override only what they exercise.
-- Isolated Nameplate runtime/preview fixtures need the same plate-kind keys and views as the core TOC.
function Support.HookScript(frame, script, callback)
    return frame:HookScript(script, callback)
end

function Support.NameplateKinds(root, ns)
    if ns.Safety and not ns.Safety.HookScript then ns.Safety.HookScript = Support.HookScript end
    if ns.NameplateKinds then return ns.NameplateKinds end
    if not ns.AnchorPoints then
        local schema = {}
        assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", schema)
        ns.AnchorPoints, ns.AnchorLabels = schema.AnchorPoints, schema.AnchorLabels
    end
    if not (ns.NameplateExtensions and ns.NameplateExtensions.OpacityScopes and ns.NameplateExtensions.Kinds) then
        assert(loadfile(root .. "/MSUF_Suite/Core/NameplateExtensions.lua"))("MSUF_Suite", ns)
    end
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateKindData.lua"))("MSUF_Suite", ns)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateKinds.lua"))("MSUF_Suite", ns)
    return ns.NameplateKinds
end

-- Feed isolated drawing contracts the same per-type view tables Skin:Refresh builds.
-- Their concise fixtures express a shared value once and can override one type with the current catalog key.
function Support.NameplateConfig(ns, values)
    local kinds, config = ns.NameplateKinds, {}
    for key, value in pairs(values) do config[key] = value end
    kinds.Each(function(legacy, _, stored)
        if config[stored] == nil then config[stored] = values[legacy] end
    end)
    kinds.Resolve(config)
    return config
end

function Support.NameplateViews(ns, values)
    Support.NameplateConfig(ns, values)
    return ns.NameplateKinds.Views
end

function Support.CatalogDefaults(root, id, file, client)
    local ns = { Client = client or { isForever = false }, Text = function(text) return text end,
        Public = function(value) return not (issecretvalue and issecretvalue(value)) end }
    assert(loadfile(root .. "/MSUF_Suite/Core/Presets.lua"))("MSUF_Suite", ns)
    assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", ns)
    file = file or (id:sub(1, 1):upper() .. id:sub(2))
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/" .. file .. ".lua"))("MSUF_Suite", ns)
    if file == "ActionBars" then
        assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/ActionBarConditions.lua"))("MSUF_Suite", ns)
    end
    local config = {}
    for key, rule in pairs(ns.SuiteCatalog[id].rules) do config[key] = rule.default end
    return config, ns
end

-- Skin names that read the same in German: the German pack keeps no entry
-- identical to the English text (suite_locale_tool.py rejects one).
Support.SKIN_SAME_IN_GERMAN = { ["MSUF Forever Glass"] = true, ["Ink & Sand"] = true,
    ["(%.0f%% DR, +%.1fk)"] = true }

-- The skin's English table (MSUF_Suite_Skin/Locales/enUS.lua): key -> text.
function Support.SkinEnglish(root)
    local captured
    assert(loadfile(root .. "/MSUF_Suite_Skin/Locales/enUS.lua"))("MSUF_Suite_Skin",
        { RegisterLocale = function(_, values) captured = values end })
    return assert(captured, "enUS.lua did not register")
end

-- MSUF's locale table for a language as the Suite sees it: MSUF's own pack
-- (the Classic sibling; MSUF's wording comes first), then the Suite pack
-- (MSUF_Suite/Locales/<locale>.lua) adds the Suite's strings. English -> text.
function Support.SuitePack(root, locale)
    local pack = {}
    local host = MSUF_NS
    MSUF_NS = { LOCALE = locale, RegisterLocale = function(requested) return requested == locale and pack or {} end }
    assert(loadfile(HostRoot(root) .. "/MidnightSimpleUnitFrames/Locales/" .. locale .. ".lua"))(
        "MidnightSimpleUnitFrames", {})
    assert(loadfile(root .. "/MSUF_Suite/Locales/" .. locale .. ".lua"))("MSUF_Suite", {})
    MSUF_NS = host
    return pack
end

-- The skin's NS.L and NS.SourceText as a reader of `locale` sees them: the
-- real Locales/Localization.lua over the English table, translated the way
-- Suite.Text does through that locale's Suite pack.
function Support.SkinLocale(root, locale)
    local pack = locale == "enUS" and {} or Support.SuitePack(root, locale)
    local suite = MSUFSuite
    MSUFSuite = { Text = function(english)
        local value = pack[english]
        return type(value) == "string" and value ~= "" and value or english
    end }
    local ns = {}
    for _, file in ipairs({ "Localization.lua", "enUS.lua" }) do
        assert(loadfile(root .. "/MSUF_Suite_Skin/Locales/" .. file))("MSUF_Suite_Skin", ns)
    end
    ns.InitializeLocalization()
    MSUFSuite = suite
    return ns.L, ns.SourceText, pack
end

-- The nameplate token lists exactly as MSUF_Suite_Modules/Runtime.lua builds
-- them (S.NameplateUnits, S.NameplateUnit), for contracts that load a module
-- on a stub Suite table without the shared runtime.
-- The Bags addon's P.ChildFrame (MSUF_Suite_Bags/Bootstrap.lua) over the
-- test's Suite table S: frames below Blizzard's bag and bank windows are
-- created without a parent and parented afterwards.
function Support.BagsChildFrame(root, S)
    local previous, private = _G.MSUFSuite, {}
    _G.MSUFSuite = { Suite = S }
    assert(loadfile(root .. "/MSUF_Suite_Bags/Bootstrap.lua"))("MSUF_Suite_Bags", private)
    _G.MSUFSuite = previous
    return private.ChildFrame
end

function Support.NameplateUnits(root)
    local suite = {}
    local ns = setmetatable({ Suite = suite }, { __index = function() return function() end end })
    local chunk = assert(loadfile(root .. "/MSUF_Suite_Modules/Runtime.lua"))
    local env = setmetatable({ MSUFSuite = ns }, { __index = _G })
    env._G = env
    setfenv(chunk, env)
    chunk("MSUF_Suite_Modules", {})
    return suite.NameplateUnits, suite.NameplateUnit
end

-- Kernel/MSUF_Libs.lua without optional LSM or a C_UIFileAsset inventory:
-- addon paths are known; an unlisted native asset remains unknown, not false.
function Support.HostMediaProviders(providers, util)
    providers.MSUF_SetRoundLayoutToNearestPixel = function(region, enabled)
        if not (region and type(region.SetRoundLayoutToNearestPixel) == "function") then return false end
        region:SetRoundLayoutToNearestPixel(enabled ~= false)
        return true
    end
    util.PreparePixelLayoutLeaf = function(region)
        providers.MSUF_SetRoundLayoutToNearestPixel(region, true)
        return region
    end
    providers.MSUF_GetSharedMedia = function() return nil end
    providers.MSUF_IsKnownFileAsset = function(asset)
        if type(asset) ~= "string" or asset == "" then return false end
        local path = asset:gsub("/", "\\"):lower()
        if path:sub(1, 17) == "interface\\addons\\" then return true end
        return nil
    end
end

function Support.BagsWidgetsFixture(P)
    return { Refresh = function() end,
        Scroll = function(parent, width)
            local scroll = P.ChildFrame("ScrollFrame", parent)
            local child = P.ChildFrame("Frame", scroll)
            scroll:SetWidth(width)
            child:SetSize(width, 1)
            scroll:SetScrollChild(child)
            scroll.bagScrollBar = { accent = P.BagsModule.config.accentColor }
            return scroll, child
        end,
        UpdateScroll = function() end,
    }
end

function Support.LoadBossTargetIndicator(root, host)
    local core = HostRoot(root) .. "/MidnightSimpleUnitFrames/"
    local env = setmetatable({}, { __index = _G })
    env._G = env
    local setup = {}
    setfenv(assert(loadfile(core .. "Kernel/MSUF_Bootstrap.lua")), env)("MidnightSimpleUnitFrames", setup)
    setfenv(assert(loadfile(core .. "Kernel/MSUF_Require.lua")), env)("MidnightSimpleUnitFrames", setup)
    setup.Client = { IsRetail = true }
    setfenv(assert(loadfile(core .. "Shell/EditMode/MSUF_EditMode_Geometry.lua")), env)("MidnightSimpleUnitFrames", setup)
    setfenv(assert(loadfile(core .. "Kernel/MSUF_Util.lua")), env)("MidnightSimpleUnitFrames", setup)
    local requireBefore = host.Require
    host.Require = setup.Require
    assert(loadfile(core .. "UnitFrames/Engine/Elements/MSUF_UF_BossTargetIndicator.lua"))("MidnightSimpleUnitFrames", host)
    host.Require = requireBefore
end

-- Suite.ChatState (MSUF_Suite/Core/ChatState.lua) for chat fixtures: Watch
-- keeps each owner's handlers and Report delivers one report to every
-- watcher, as the core's follower, events and EventRegistry callbacks do.
-- Nothing in a fixture hooks Blizzard's chat code to drive the module.
function Support.ChatStateMock(maxWindows)
    local mock = { owners = {}, hovered = {} }
    function mock.RequestGeometry() end
    function mock.GeometryRepaired() end
    function mock.IsMoving() return false end
    function mock.Watch(owner, handlers) mock.owners[owner] = handlers end
    function mock.Unwatch(owner) mock.owners[owner] = nil end
    function mock.IsPermanentBox(box)
        local name = box and box.GetName and box:GetName()
        local index = type(name) == "string" and tonumber(name:match("^ChatFrame(%d+)EditBox$"))
        local parent = index and _G["ChatFrame" .. index]
        return index ~= nil and index <= (maxWindows or 10) and parent ~= nil and parent.isTemporary ~= true
    end
    function mock.IsHovered(frame) return mock.hovered[frame] == true end
    function mock.Report(kind, ...)
        if kind == "hover" then
            local frame, on = ...
            mock.hovered[frame] = on or nil
        end
        local owners = {}
        for owner, handlers in pairs(mock.owners) do owners[#owners + 1] = { owner, handlers } end
        for _, pair in ipairs(owners) do
            local handler = pair[2][kind]
            if handler then handler(pair[1], ...) end
        end
    end
    return mock
end

-- Advance the native opacity group explicitly while the clock drives deadlines.
function Support.AlphaGroup()
    local group = { plays = 0 }
    function group:CreateAnimation(kind)
        assert(kind == "Alpha")
        local opacity = {}
        function opacity:SetFromAlpha(value) self.from = value end
        function opacity:SetToAlpha(value) self.to = value end
        function opacity:SetSmoothing(value) assert(value == "IN_OUT") end
        function opacity:SetDuration(value) assert(value > 0) self.duration = value end
        function opacity:GetSmoothProgress() return .5 end
        return opacity
    end
    function group:SetScript(key, callback) assert(key == "OnFinished") self.finish = callback end
    function group:Play() self.plays = self.plays + 1 self.playing = true end
    function group:IsPlaying() return self.playing end
    function group:Stop() self.playing = false end
    function group:Finish() assert(self.playing) self:Stop() self:finish() end
    return group
end

return Support
