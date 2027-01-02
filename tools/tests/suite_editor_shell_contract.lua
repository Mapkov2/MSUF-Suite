-- Generic real-host contract of the shared editor shell (Menu/EditorShell.lua)
-- for one module page (pattern v2). Usage:
--   lua suite_editor_shell_contract.lua <root> <flavor> <host> <moduleId>
-- It checks, on every scope of the module:
--   (a) the parts: Register made every editor part (a module that registered
--       its data alone gets them on MSUF's first search); the parts list has
--       the global row first, a row for every part of the scope and no preview
--       squares (the switch is the one truth); a page's list groups in order and its moved parts (SHAPES);
--   (b) fold: a group header folds its rows, remembers it, opens again;
--   (c) filter: "On" lists only parts that are on, "All" every part;
--   (d) live state: a part's switch written elsewhere repaints its row; the
--       adapter's Presence / SetPresence decide and write a part's switch;
--   (e) chips: Colors / Outline / Layer follow what the part has; the Layer
--       chip of a preview-edited layer selects the element in the preview;
--   (f) geometry (owner 2026-12-01): a preview-edited setting has no row in
--       the inspector (its hint stays as a note), no slider for number
--       settings, and the group headers and the tab count agree with the rows;
--   (g) every setting with a row is revealable (Nav.Reveal lands on its part,
--       All settings, the row inside the clip); a preview-edited key selects
--       its element in the preview, on that key (adapter.SelectInPreview);
--   (h) search: the page search finds settings by name and a hit lands; MSUF's
--       sidebar search gets one row per setting and part from the registry;
--   (i) help: every hint has an inline kind, and every shown inline hint is one
--       sentence of at most 80 characters, shown once per group; every control
--       tooltip is one sentence of at most 100.
--   (i)-(p) the pass-4 hooks (tools/tests/editor_shell_hooks.lua); then the layout, exact fields
--       and MSUF Colors checks (tools/tests/editor_layout_checks.lua).
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local ID = arg[4] or "nameplates"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, nativeButtonLifecycle = true, beforeCore = InstallLineMethods })
local env, M, world = mw.env, mw.M, mw.world
rawset(env, "Constants", setmetatable({ ChatFrameConstants = { MaxChatWindows = 10 } }, { __index = env.Constants }))
env.GetChatWindowInfo = function(index) return index == 1 and "General" or "" end
local methods = world.widgets.Methods
methods.SetTextHeight = function(self, value) self.textHeight = value end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
methods.SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end
methods.ClearTextureSlice = function() end
methods.CreateMaskTexture = function(self) return self:CreateTexture() end
methods.AddMaskTexture = function(self, mask) self.testMask = mask end
methods.RemoveMaskTexture = function(self) self.testMask = nil end
methods.SetVertexOffset = function() end
methods.SetGradient = function(self, axis) self.gradientAxis = axis end
methods.SetPropagateKeyboardInput = methods.SetPropagateKeyboardInput or function(self, value) self.propagate = value end
-- Widgets a module preview draws with (the HUD tabs: the AFK model, the sample sliders, the custom-tab
-- scroll list); no-ops where the world has none.
for _, name in ipairs({ "SetUnit", "SetPortraitZoom", "SetRotation", "SetFacing", "SetCamDistanceScale", "SetDisplayInfo",
    "ClearModel", "RefreshUnit", "SetAnimation", "SetModelScale", "SetPosition", "SetHideIfUnscrollable", "SetKeepModelOnHide" }) do
    methods[name] = methods[name] or function() end
end
methods.GetThumbTexture = function(self)
    self.testThumb = self.testThumb or self:CreateTexture()
    return self.testThumb
end
do
    local create = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template, ...)
        local frame = create(kind, name, parent, template, ...)
        if type(template) == "string" and template:find("ScrollFrameTemplate") and not frame.ScrollBar then
            frame.ScrollBar = create("Slider", nil, frame)
        end
        return frame
    end
end
-- Cooldown and art methods a module's preview calls; no-ops in this world.
for _, name in ipairs({ "SetDrawBling", "SetDrawEdge", "SetDrawSwipe", "SetHideCountdownNumbers", "SetSwipeColor",
    "SetSwipeTexture", "SetCooldown", "Clear", "SetReverse", "SetEdgeTexture", "SetCountdownFont", "SetDesaturated",
    "SetUseCircularEdge", "SetTexelSnappingBias", "SetSnapToPixelGrid", "SetBlendMode", "SetRotation",
    "SetCooldownFromDurationObject", "SetMinimumCountdownDuration", "SetCountdownAbbrevThreshold" }) do
    if not methods[name] then methods[name] = function() end end
end
methods.GetCountdownFontString = methods.GetCountdownFontString or function(self)
    self.testCountdown = self.testCountdown or self:CreateFontString()
    return self.testCountdown
end
methods.SetMotionScriptsWhileDisabled = methods.SetMotionScriptsWhileDisabled or function() end
methods.SetMaxBytes = methods.SetMaxBytes or function(self, value) self.maxBytes = value end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
-- Keep the client world's active talent group for Forever spell search.
env.C_SpecializationInfo.GetSpecialization = function() return 1 end
env.C_SpecializationInfo.GetSpecializationInfo = function()
    return flavor == "Forever" and 1482 or 71, "Fixture specialization"
end
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name)
        local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil
        return loaded, loaded
    end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
local function Load(addon, namespace)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a")
    file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
            assert(ok, tostring(message))
        end
    end
end
env.C_CVar.GetCVar = function() return "1" end
-- The client's global string the level-up sample names health with (every part now shows its sample).
rawset(env, "HEALTH", "Health")
env.C_GameRules = { IsGameRuleActive = function() return false end, GetGameRuleAsFloat = function() return 0 end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
-- The editors' named search resolvers, so (n) can ask them like MSUF's search does.
local resolvers, registerResolver = {}, Suite.HostBridge.RegisterSearchTargetResolver
Suite.HostBridge.RegisterSearchTargetResolver = function(menu, name, resolver)
    resolvers[name] = resolver
    return registerResolver(menu, name, resolver)
end
-- A module with a store of its own (STORES below) has no Suite config.
if Suite.Suite.Config(ID) then Suite.Suite.Config(ID).enabled = true end
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

-- What a module needs on before its parts can show (its look, its skins).
local PREPARE = {
    nameplates = function() assert(P.SetMany("nameplates", { enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4, enemy = true, friendly = true })) end,
    -- The cooldown manager's preview reads the class and specialization catalog (target picker).
    cooldownManager = function()
        env.C_CreatureInfo = env.C_CreatureInfo or { GetClassInfo = function(id)
            return { className = "Class " .. id, classFile = "CLASS" .. id } end }
        env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 2 end
        env.GetSpecializationInfoForClassID = env.GetSpecializationInfoForClassID or function(classID, index)
            return classID * 10 + index, "Spec " .. index, nil, 134400 end
    end,
    -- Every window is a scope tab; windows above the count keep their settings but have no tab.
    damageMeter = function() assert(P.SetMany("damageMeter", { windowCount = 5 })) end,
    -- The page opens on its Looks tab (suite_minimap_looks_contract.lua); the editor's checks run on the Minimap tab.
    minimap = function() Suite.HostBridge.GetPersistentMenuState(P.M, "MSUF_Suite_MinimapTab").tab = "minimap" end,
    -- The skin engine (load-on-demand in the game) with its real files.
    skinning = function()
        for _, name in ipairs({ "SetTextureSliceMargins", "SetTextureSliceMode", "SetSnapToPixelGrid", "SetTexelSnappingBias",
            "SetDataProvider" }) do
            methods[name] = methods[name] or function() end
        end
        env.MSUFSuiteSkinDB = {}
        -- The world's quest greeting pool and event check (suite_skin_registry_contract.lua does the same).
        env.QuestFrameGreetingPanel = { titleButtonPool = { EnumerateActive = function() return next, {} end } }
        env.C_EventUtils = { IsEventValid = function() return true end }
        env.LegacySystemFrame = false
        env.MicroMenu = false -- the Micro Bar sample draws every button of this client
        -- The world's PixelUtil answers stubs; the window glyph layout needs a number.
        rawset(env.PixelUtil, "GetNearestPixelSize", function(value) return value end)
        Load("MSUF_Suite_Skin", {})
        assert(Suite.Skin.EnsureEngine() and env.MapkoSkin and env.MapkoSkin.DB, "the skin engine did not load")
    end,
}
if PREPARE[ID] then PREPARE[ID]() end
-- A module whose settings live in a store of its own (no catalog rules): how
-- a switch is written elsewhere, and the catalog-like spec its search feed takes.
local STORES = {
    skinning = { spec = { id = "skinning", title = "Skinning" }, write = function(key, value)
        return P.SkinningStore.SetOn(key, P.EditorRegistry.Get("skinning").Setting(key), value)
    end },
}

-- A module whose page has not been ported yet runs on a small fixture
-- registry and the generic page (P.EditorShell.Attach without a preview), so
-- the shell's own layout, parts list model and top bar are checked too. Once
-- the module registers its own data, its real page is checked instead.
local FIXTURES = {
    minimap = function(ALL) return {
        { "map", "Whole minimap", "global", ALL },
        { "size", { "size", ALL, false, basics = true, size = true }, { "x", ALL, false, position = true },
            { "y", ALL, false, position = true } },
        { "look", { "shape", ALL, false, basics = true } },
        { "shown", { "visibility", ALL, false, basics = true } },
        { "border", "Border", "frame", ALL },
        { "size", { "borderSize", ALL, false, basics = true, number = true } },
        { "colors", { "borderColor", ALL, false, basics = true }, { "borderClassColor", ALL, false } },
        { "dungeon", "Dungeon button", "buttons", ALL },
        { "size", { "dungeonWidth", ALL, false, size = true }, { "dungeonHeight", ALL, false, size = true },
            { "dungeonX", ALL, false, position = true }, { "dungeonY", ALL, false, position = true } },
        { "colors", { "dungeonIconColor", ALL, false } },
        { "shown", { "dungeonButton", ALL, false, presence = true, basics = true }, { "dungeonShow", ALL, false } },
    } end,
}
if not P.EditorRegistry.Get(ID) and FIXTURES[ID] then
    local page = P.catalog[ID].page or ("suite_" .. ID)
    -- REGISTRY_FORMAT's way: the data alone. MSUF's menu search creates the
    -- editor parts (and the target resolver) before the page was ever built.
    P.EditorRegistry.Register(ID, { page = page, global = "map",
        listGroups = { { id = "frame", title = "Frame" }, { id = "buttons", title = "Buttons" } },
        data = { function(_, ALL) return FIXTURES[ID](ALL) end } })
    assert(not P.EditorRegistry.Modules()[ID].searchHost, "registering the data built editor parts at load")
    assert(P.EditorSearchHost.AppendRows({}, { key = page }, P.catalog[ID]) == true,
        "MSUF's search took no rows from a module that registered its data alone")
    for _, spec in ipairs(P.pages) do
        if spec.key == page then
            spec.build = function(ctx) P.EditorShell.Attach(ctx, { module = ID, title = spec.title }) end
        end
    end
end

local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end
local function Click(button, mouse)
    return button:Click(mouse or "LeftButton")
end

------------------------------------------------------------------ (a) parts
local mod = assert(P.EditorRegistry.Modules()[ID], "no editor module " .. ID)
-- arg[5] "nohomes": the per-part view (the page without homes), to compare its reveal and search counts.
if arg[5] == "nohomes" then mod.spec.homes = nil end
for _, name in ipairs({ "registry", "rows", "allSettings", "inspector", "overlay", "nav", "search", "searchHost" }) do
    assert(mod[name], ID .. " has no editor part " .. name)
end
local Registry, Rows, Nav, AllSettings, Inspector = mod.registry, mod.rows, mod.nav, mod.allSettings, mod.inspector
if ID == "damageMeter" then
    local text = P.EditorChips.NeedsText(mod, "barTexture", "choice", "Solid", Registry.HomeOf("barTexture"))
    assert(text and text:find("Solid", 1, true), "Choice is absent: "..tostring(text))
    local owner = env.CreateFrame("Frame", nil, env.UIParent)
    owner:SetSize(400, 60)
    local button = env.CreateFrame("CheckButton", nil, owner)
    button:SetSize(40, 20)
    button._msuf2Label = button:CreateFontString()
    button._msuf2Label:SetText('Bar texture')
    P.W.SetControlDisabledReason(button, "Requires an active meter.")
    P.W.SetControlEnabled(button, false)
    P.EditorChips.RefreshBasicsLinks(mod, {partOff = false}, Registry.HomeOf("barTexture"), {button})
    local link = button._msufSuiteNeedsLink
    assert(link and link:IsShown() and link.cached == "Requires an active meter." and not link.needKey, "Missing plain reason")
    P.W.SetControlEnabled(button, true)
    P.EditorChips.RefreshBasicsLinks(mod, {partOff = false}, Registry.HomeOf("barTexture"), {button})
    assert(not link:IsShown(), "Reason stayed on after enabling")
end
assert(M.SelectPage(mod.page), "the page " .. mod.page .. " did not open")
mw:RunTimers(1000)
local Hooks = dofile(root .. "/tools/tests/editor_shell_hooks.lua")
local attachAFK = ID == "afkScreen" and Hooks.DeferAFK(P, mod, resolvers)
local ui = assert(Nav.ui or Nav.Ui(true), "the page did not attach the editor navigation")
if ID == "nameplates" and M.NavigateMenu then
    local workspace = P.NameplatesWorkspace
    local initialKind, initialPart = Nav.Current()
    assert(M.SelectPage("home") and M.SelectPage(mod.page))
    assert(Nav.SelectPart("health") and Nav.SelectPart("name"))
    local function Step(move, area, part)
        assert(move() and M.activeKey == mod.page, "History skipped the last Nameplates step")
        local _, current = Nav.Current()
        assert(workspace.Tab() == area and (not part or current == part),
            "Wrong Nameplates destination: " .. tostring(workspace.Tab()) .. "/" .. tostring(current))
    end
    Step(M.GoBackPage, "enemy", "health")
    Step(M.GoForwardPage, "enemy", "name")
    workspace.PickTab("friendly")
    workspace.PickTab("all")
    Step(M.GoBackPage, "friendly", "name")
    Step(M.GoBackPage, "enemy", "name")
    Step(M.GoForwardPage, "friendly", "name")
    Step(M.GoForwardPage, "all")
    assert(M.SelectPage("home"))
    Step(M.GoBackPage, "all")
    workspace.PickTab("enemy")
    assert(not M.GetPageHistoryState().canForward, "New editor visit kept Forward")
    if P.NameplatesPersonal then
        workspace.PickTab("personal")
        assert(ui.personalPreviewEnabled and ui.personalPage.frame:IsShown(), "Personal did not open")
        Step(M.GoBackPage, "enemy", "health")
        Step(M.GoForwardPage, "personal")
        assert(ui.personalPreviewEnabled and ui.personalPage.frame:IsShown(), "Forward missed Personal")
        workspace.PickTab("friendly")
        Step(M.GoBackPage, "personal")
        Step(M.GoBackPage, "enemy", "health")
        assert(P.NameplatesOverlay.Open(ui, "personalDisplay"))
        Step(M.GoBackPage, "enemy", "health")
    end
    assert(Nav.SelectPart("health"))
    local handle = assert(P.NameplatesElementPanel.Handle(ui, P.NameplatesElements.BY_KEY.name))
    local function Click(widget)
        MenuWorld.FireScript(widget, "OnClick", "LeftButton")
        mw:RunTimers(100)
    end
    Click(handle)
    assert(select(2, Nav.Current()) == "name", "the preview did not select Name")
    Click(M.pageHistoryBackButton)
    assert(M.activeKey == mod.page and select(2, Nav.Current()) == "health", "Back skipped the preview selection")
    Nav.SelectPart("health")
    assert(M.GetPageHistoryState().canForward, "selecting the same part lost Forward")
    Click(M.pageHistoryForwardButton)
    assert(M.activeKey == mod.page and select(2, Nav.Current()) == "name", "Forward missed the preview selection")
    assert(Nav.SelectPart(initialPart, { kind = initialKind }))
end
local panel = assert(ui.elementPanel, "the editor has no parts list")
local inspector = assert(ui.inspector, "the editor has no inspector")
local model = panel.model
-- A page that opens on a look tab shows its settings first (HOMES-SEAM: adapter.ShowSettings, else the first home's
-- page tab through adapter.SetHomesTab).
local homesData = mod.spec.homes and mod.spec.homes()
local firstHome = P.EditorHomes.Of(mod) and P.EditorHomes.Of(mod).List()[1]
if mod.adapter.ShowSettings then
    mod.adapter.ShowSettings(ui)
elseif firstHome and firstHome.tab and mod.adapter.SetHomesTab and mod.adapter.HomesTab(ui) ~= firstHome.tab then
    mod.adapter.SetHomesTab(ui, firstHome.tab)
end
mw:RunTimers(200)
local function Place()
    ui.body:SetSize(1500, 700)
    if ui.Layout then ui:Layout() end
    inspector:ClearAllPoints()
    inspector:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
    inspector:SetSize(Inspector.WIDTH, 760)
    inspector.allHolder:SetSize(Inspector.WIDTH - 2, 636)
    inspector.allHolder.clip:SetSize(Inspector.WIDTH - 2, 636)
    inspector.clip:SetSize(Inspector.WIDTH - 2, 636)
    inspector:Show()
    Inspector.Refresh(ui)
end
-- Nameplates and HUD tabs share the page header. Drive its actual button so a stale tab callback fails too.
if M.EditorShell and M.EditorShell.LayoutButton then
    local header = ui.layoutButton and ui or (ID == "nameplates" and P.NameplatesWorkspace.ui or P.HUDMenu.ui.head)
    local button = assert(header.layoutButton, "missing editor layout selector")
    local state, dropdown = M.GetPersistentMenuStateTable("editorView"), M.Widgets.OpenDropdown
    local order, previous = state.order, state.beforePreview
    local function LayoutMenu()
        local choices, choose
        M.Widgets.OpenDropdown = function(_, items, _, callback) choices, choose = items, callback end
        Click(button)
        M.Widgets.OpenDropdown = dropdown
        return choices, choose
    end
    local startsPaired = ID == "damageMeter" or ID == "dataTexts" or ID == "cooldownManager"
        or (ID == "buffReminders" and firstHome ~= nil)
    local orders = { "right", "center", "first", "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts" }
    local function X(frame) return select(4, frame:GetPoint(1)) end
    local function Tick(left)
        local driver = assert(ui.orderMotion, "no hover animation for " .. ID)
        driver.foldClock.GetSmoothProgress = function() return left end
        if left == 0 then driver.foldGroup:Finish() end
        MenuWorld.FireScript(driver, "OnUpdate", 0)
    end
    for _, width in ipairs({ 1500, 612, 1220 }) do
        ui.body:SetSize(width, 700)
        ui:Layout()
        -- Looks and the Reminders picker share the list's space. Selecting the global part opens the full editor.
        if width == 1500 and startsPaired then
            local pair = LayoutMenu()
            assert(not panel:IsShown() and pair and #pair == 2 and pair[1].value == "right" and pair[2].value == "center",
                ID .. " is missing the two paired layouts")
            assert(Nav.SelectPart(), ID .. " could not open its global part")
            mw:RunTimers(200)
            assert(panel:IsVisible() and inspector:IsVisible(), ID .. " did not show Parts and Settings")
        end
        for index, expected in ipairs(orders) do
            local choices, choose = LayoutMenu()
            assert(choices and #choices == 6, "missing editor layouts")
            local row = choices[index]
            assert(row.value == expected and (row.dividerBefore == true) == (index == 3 or index == 5))
            local cols = ui.columns
            if width == 1500 and index == 3 then
                local isOpen = M.Widgets.IsDropdownOpen
                M.Widgets.IsDropdownOpen = function(owner) return owner == button end
                local focus = assert(button._msuf2DropdownFocus)
                local saved = state.beforePreview
                focus(row)
                assert(ui.orderTask and ui.orderTask.timer.delay == 0.040, ID .. " did not queue hover")
                mw:RunTimers(200)
                Tick(0.5)
                local x = X(panel)
                assert(x > 0 and x < cols.inspector and ui.orderMotion.foldClock.duration == 0.150, "no intermediate position")
                focus(choices[5])
                mw:RunTimers(200)
                assert(X(panel) == x, "rapid hover snapped")
                Tick(0)
                assert(state.order == "center" and state.beforePreview == saved and ui.columns == cols and cols.order == "center")
                if cols.preview > 0 then
                    assert(X(ui.previewColumn or ui.canvas) == 0, "preview did not move to the left")
                    -- (A preview with its own toolbar: the Nameplates canvas. The CDM's canvas has none.)
                    if ui.previewToolbar then assert(X(ui.previewToolbar) == 0 and X(ui.sizeBar or ui.tools) == 0) end
                end
                focus(nil)
                Tick(0)
                assert(X(panel) == cols.listX and X(inspector) == cols.inspectorX, "cancel lost the saved order")
                M.Widgets.IsDropdownOpen = isOpen
            end
            choose(row.value)
            cols = ui.columns
            local settingsFirst = index == 3 or index == 4 or index == 6
            Check(cols.order == expected and (cols.inspectorX < cols.listX) == settingsFirst,
                "wrong parts position for " .. expected .. " at " .. width)
            if cols.preview > 0 and not cols.stacked then
                Check((cols.previewX < cols.listX) == (index >= 4) and (cols.previewX < cols.inspectorX) == (index == 2 or index >= 5),
                    "wrong preview position for " .. expected .. " at " .. width)
            end
        end
    end
    state.order, state.beforePreview = order, previous
end
Place()
local global = Registry.Part(mod.spec.global or "") or Registry.Parts()[1]
local scopes = Registry.Scopes()
local function SetScope(scope)
    if mod.spec.scopes and P.EditorRegistry.Scope(mod) ~= scope then mod.adapter.SetScope(scope) end
    mw:RunTimers(200)
end
local function RowOf(key)
    for _, row in ipairs(panel.rows) do if row.def.key == key then return row end end
end
local function InspectorOwner(part)
    if ID == "nameplates" and part.key == "castShield" then return Registry.Part("cast") end
    return part.checklistParent or part
end
local function Walk(frame, visit, depth)
    depth = depth or 0
    if depth > 30 or not frame or not frame.GetChildren then return end
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit, depth + 1) end
end

-- A homes page (spec.homes, Menu/EditorHomes.lua): one row per home with optional captions and no
-- pinned global row, folds or All | On. Each branch below asserts the homes equivalent.
local homes = P.EditorHomes.Of(mod)
local HomesList = P.EditorHomesList
local function HomeRow(home)
    for _, row in ipairs(panel.rows) do if row.def.home == home and not row.def.dim then return row end end
end
if homes then
    -- No pinned row: the global part's home is a regular row, listed on every scope
    -- where it holds something.
    P.ElementList.Layout(panel)
    Check(panel.globalRow == nil, "the homes list pins the global part")
    for _, scope in ipairs(scopes) do
        SetScope(scope)
        local home, listed = homes.HomeOf(global), false
        HomesList.ShowTab(mod, ui, global)
        P.ElementList.BuildRest(panel)
        P.ElementList.Layout(panel)
        for _, row in ipairs(panel.rows) do listed = listed or row.def.home == home and row:IsShown() end
        Check(listed or not HomesList.Shows(mod, home, scope, Rows.SuiteFont()), scope .. ": the global part's home is not listed")
    end
else
    Check(panel.globalRow ~= nil and panel.order[1] == panel.globalRow, "the global part is not pinned first")
end
if ui.mod == mod then
    -- The generic page: Parts | Preview (when the page has one) | Inspector (wider without a preview)
    -- and the parts list's search field (no search box in the top bar).
    local columns = ui.columns or {}
    local hasPreview = ui.preview or ui.canvas
    local previewColumn = hasPreview and (columns.preview or 0) > 0 or not hasPreview and columns.preview == 0
    Check(columns.list and columns.list > 0 and columns.inspector and columns.inspector >= 320 and previewColumn,
        "the generic page did not lay out Parts | Preview | Inspector")
    Check(ui.searchBar == nil and ui.elementPanel.find and ui.elementPanel.find.box, "the parts list has no search field")
end
Walk(panel, function(frame) Check(frame.layerKey == nil, "the parts list has a preview square") end)
for _, row in ipairs(panel.rows) do Check(row.eye == nil, "row " .. row.def.key .. " has a preview square") end
for _, scope in ipairs(scopes) do
    SetScope(scope)
    for _, part in ipairs(Registry.PartsFor(scope)) do
        -- adapter.Listed(part, scope) == false: the list leaves the part out for now (DataTexts: a
        -- place without data after the next free one); it stays revealable (the reveal pass below).
        local listed = mod.adapter.Listed
        if homes then
            -- The part's home has a listed row on the scope (dimmed or not) wherever it shows anything there.
            local home = homes.HomeOf(part)
            HomesList.ShowTab(mod, ui, part)
            local applies = false
            for _, row in ipairs(panel.rows) do
                if row.def.home == home and model.Applies(ui, row.def) then applies = true end
            end
            -- (adapter.Listed as above: the CDM lists only the homes the bar's type uses.)
            Check(applies or not HomesList.Shows(mod, home, scope, Rows.SuiteFont()) or listed and listed(part, scope) == false,
                scope .. ": no home row for " .. part.key)
        elseif part ~= global and not (listed and listed(part, scope) == false) then
            local parent = part.checklistParent
            if parent then
                local found = false
                for _, item in ipairs(Registry.Checklist(parent, scope)) do
                    if item == part then found = true end
                end
                local row = RowOf(part.key)
                Check(found and (not row or not model.Applies(ui, row.def)), scope .. ": missing checklist item " .. part.key)
            else
                local row = RowOf(part.key)
                if InspectorOwner(part) ~= part then
                    Check(not row or not model.Applies(ui, row.def), "shield must use its Castbar inspector")
                else
                    Check(row and model.Applies(ui, row.def), scope .. ": no list row for " .. part.key)
                end
            end
        end
    end
end
if firstHome and firstHome.tab and mod.adapter.SetHomesTab then mod.adapter.SetHomesTab(ui, firstHome.tab) end
SetScope(scopes[1])

-- The unit frame's list structure (owner 2026-12-11): Frame first, then the kinds of element, Other settings last;
-- the parts that moved sit in their new group (group ids stay where no part moved: saved fold state). The Frame
-- group's Anchor, Visibility and Opacity parts are pinned on the first scope that has them.
local SHAPES = {
    damageMeter = { "window=Frame titleBar=Title bar bars=Bars barTexts=Text extras=Other settings", name = "barTexts",
        anchor = "window", windowShown = "window" },
    tooltipAppearance = { "frame=Frame header=Text bars=Bars", position = "frame", visibility = "frame", lines = "header", health = "bars" },
    chat = { "general=General window=Frame header=Header text=Text buttons=Buttons windows=Other windows", opacity = "window",
        history = "general", sounds = "general", keywordAlerts = "general",
        input = "window", messages = "text", links = "text", tabs = "header", toolbar = "buttons", sidebar = "buttons" },
    bags = { "window=Frame items=Items layout=Layout footer=Footer windows=Other windows tools=Other settings", anchor = "window",
        items = "items", groups = "layout", sidebar = "layout", pinned = "layout", recent = "layout", list = "layout" },
    actionbars = { "frame=Frame buttons=Buttons texts=Text decor=Background and endcaps more=Other settings",
        anchor = "frame", visibility = "frame", opacity = "frame" },
    xpBar = { "frame=Frame bar=Bar texts=Text", anchor = "frame", visibility = "frame" },
    dataTexts = { "places=Places look=Frame text=Text other=Other settings", anchor = "look", visibility = "look",
        text = "text" },
    minimap = { "map=Frame texts=Text buttons=Buttons", anchor = "map", visibility = "map" },
    objectives = { "frame=Frame tracker=Tracker groups=Tracked groups instances=Dungeons and raids", anchor = "frame",
        visibility = "frame" },
    announcements = { "frame=Frame banner=Banner types=Announcement types", anchor = "frame" },
    skyriding = { "frame=Frame text=Text bars=Bars", anchor = "frame", visibility = "frame" },
    flightTimer = { "frame=Frame bars=Bars", visibility = "frame" },
    characterPanel = { "window=Frame header=Header tabs=Tabs and pages screen=On your screen blizzard=Blizzard windows" },
    skinning = { "frame=Frame controls=Controls text=Text and icons windows=Windows interface=Interface addons=Addons" },
    nameplates = { "frame=Frame health=Bars text=Text auras=Auras icons=Icons and markers status=Status icons cast=Castbar",
        backdrop = "frame", glow = "frame", visibility = "frame", opacity = "frame", health = "health", enemyPower = "health",
        name = "text", healthText = "text", level = "text", ExtraTextTarget = "text", ExtraTextForces = "text",
        raidIcon = "icons", StatusDead = "status", identity = "status", cast = "cast" },
}
-- The group headers every scope shows, in order (a group without a part on the scope shows none).
local SCOPE_GROUPS = { nameplates = "Frame|Bars|Text|Auras|Icons and markers|Status icons|Castbar" }
if homes then
    -- Only the navigation changes order. Declare the expected sections independently of
    -- the data registry, which still determines which homes exist on each scope and tab.
    local expected = ({
        nameplates = "Frame:plate frame|Bars:health power classResource cast|Text:name healthText powerText forces questProgress|"
            .. "Auras:auras buffs|Indicators:threat targetArrows focusMarker mouseover targetFocus icons",
        actionbars = "Layout:rows shown buttons background sideArt|Feedback:highlights cooldowns usable|Text:keybind macro count font|Actions:paging flyouts special keyAudit autoUprank",
        cooldownManager = "Layout:spells rows visibility|Appearance:icons cooldown glow timer icon|Text:charges number stacks keybind name time|Alerts:range aura next buffs pandemic",
        damageMeter = "Window:window shown titleBar background clock|Rows:bars icons name values|Details:detailsClick detailsHover",
        dataTexts = "Layout:places bar visibility minimized|Appearance:background border accent separators|Content:text labels icons dataOptions",
        xpBar = "Bar:whole whenShown bar petXP background|Progress:level xp percent questXP|Session:session rate eta levelTime",
        announcements = "Banner:banner artwork frame|Text:headline subtitle biome|Events:zones quests achievements level scenario events",
        skinning = "Appearance:skin colors window material titleButtons grip|Controls:buttons menus lists|Text and icons:text fonts itemIcons|Game menu:microBar microButtons microIcons",
        bags = "Layout:window search footer gold|Organization:sorting categories pinned recent|Items:slots marks reagent bagButtons",
        chat = "Layout:window tabs input buttons|Formatting:messages time names words|Activity:history filters sounds guildCover",
        objectives = "Frame:tracker shown heading|Content:tracks order items mythic raid|Text:titles objectives",
    })[ID]
    local rank, caption, n = {}, {}, 0
    for title, keys in (expected or ""):gmatch("([^|:]+):([^|]+)") do
        for key in keys:gmatch("%S+") do
            n = n + 1
            rank[key], caption[key] = n, title
        end
    end

    -- Each home is listed exactly where it shows something. A page
    -- with tabs of homes (data tabs, adapter.SetHomesTab) lists on each tab only that tab's homes.
    local pageTabs = {}
    for index = 1, #(homesData and homesData.tabs or {}), 2 do pageTabs[#pageTabs + 1] = homesData.tabs[index] end
    if #pageTabs == 0 then pageTabs[1] = false end
    for _, scope in ipairs(scopes) do for _, pageTab in ipairs(pageTabs) do
        SetScope(scope)
        if pageTab then mod.adapter.SetHomesTab(ui, pageTab) end
        P.ElementList.BuildRest(panel)
        P.ElementList.Layout(panel)
        -- (Homes off on this plate, adapter.HomesDimmed, follow below their line in the same order.)
        local got, dimmed, want, below = {}, {}, {}, {}
        for _, row in ipairs(panel.order) do
            got[#got + 1], dimmed[row.def.home.key] = row.def.home.key, row.def.dim
        end
        for _, home in ipairs(homes.List()) do
            local listed, homePart = mod.adapter.Listed, Registry.Part(home.key)
            local sharedLink = home.sharedScope and scope ~= home.sharedScope and #homes.PartsOn(home, scope) == 0
            if sharedLink then
                Check(HomesList.Shows(mod, home, home.sharedScope, Rows.SuiteFont()), "empty shared destination " .. home.key)
            end
            if (not pageTab or home.tab == nil or home.tab == pageTab) and (sharedLink or HomesList.Shows(mod, home, scope, Rows.SuiteFont()))
                and not (listed and homePart and listed(homePart, scope) == false) then
                local list = dimmed[home.key] and below or want
                list[#list + 1] = home.key
            end
        end
        if expected then
            local seen, bottom = {}, 0
            for _, row in ipairs(panel.order) do
                local def = row.def
                local header, title = panel.headers[def.group], caption[def.home.key]
                if not def.dim and title then
                    Check(header:IsShown() and not header.fold and header.title:GetText() == title
                        and header.count:GetText() == "", scope .. " caption for " .. def.home.key)
                    local height = ID == "chat" and 40 or 33
                    Check(not P.T.editorType or row.sub or row.baseHeight == height, "wrong height for " .. def.home.key)
                elseif not def.dim then
                    Check(not header:IsShown() and not def.rowHeight, scope .. " flat row changed " .. def.home.key)
                end
                if header:IsShown() and not seen[def.group] then
                    Check(header.listY >= bottom - 1, scope .. " overlapping caption " .. def.group)
                    bottom = header.listY + header:GetHeight()
                    seen[def.group] = true
                end
                Check(row.listY >= bottom - 1, scope .. " overlapping row " .. def.home.key)
                bottom = row.listY + row:GetHeight()
            end
            for id, header in pairs(panel.headers) do
                Check(not header:IsShown() or seen[id], scope .. " empty caption " .. id)
            end
            local order = {}
            for i, key in ipairs(want) do order[key] = rank[key] or n + i end
            table.sort(want, function(a, b) return order[a] < order[b] end)
        end

        for _, key in ipairs(below) do want[#want + 1] = key end
        Check(table.concat(got, "|") == table.concat(want, "|"), scope .. " homes: " .. table.concat(got, "|"))
        if ID == "actionbars" and scope == "all" then
            for _, key in ipairs({ "font", "buttons", "font", "shown" }) do
                local home = homes.Index().byKey[key]
                Click(assert(HomeRow(home)))
                mw:RunTimers(50)
                Check(model.Current(ui) == HomeRow(home).def and AllSettings.Current(ui).part.home == home,
                    "Action Bars list click did not open " .. key)
            end
        end
    end end
    if pageTabs[1] then mod.adapter.SetHomesTab(ui, pageTabs[1]) end
    SetScope(scopes[1])
elseif SHAPES[ID] then
    local names = {}
    for _, group in ipairs(model.GROUPS) do
        if group.title then names[#names + 1] = group.id .. "=" .. group.title end
    end
    Check(table.concat(names, " ") == SHAPES[ID][1], "list groups: " .. table.concat(names, " "))
    for key, group in pairs(SHAPES[ID]) do
        local part, row = key ~= 1 and Registry.Part(key), nil
        for _, scope in ipairs(part and scopes or {}) do
            if not row and Registry.HasScope(part.applies, scope) then SetScope(scope) row = RowOf(key) end
        end
        Check(key == 1 or row and row.def.group == group, tostring(key) .. " is not listed in " .. tostring(group))
    end
    SetScope(scopes[1])
end
for _, scope in ipairs(SCOPE_GROUPS[ID] and not homes and scopes or {}) do
    SetScope(scope)
    P.ElementList.Layout(panel)
    local shown = {}
    for _, group in ipairs(model.GROUPS) do
        if panel.headers[group.id]:IsShown() then shown[#shown + 1] = group.title end
    end
    Check(table.concat(shown, "|") == SCOPE_GROUPS[ID], scope .. " list groups: " .. table.concat(shown, "|"))
end
if SCOPE_GROUPS[ID] then SetScope(scopes[1]) end

------------------------------------------------------------------ (b) fold, (c) filter
if homes then
    -- (b) The folds are the column's: a closed section of a home opens on its header and closes again.
    -- (c) No All | On filter or folding list headers: every home row shows, with 8.0's row look.
    local folded
    for _, home in ipairs(homes.List()) do
        -- A page whose tabs hold different homes (Buff Reminders): each home is looked at on its own tab.
        if not folded then HomesList.ShowTab(mod, ui, nil, home) end
        local row = not folded and HomeRow(home)
        if row and model.Applies(ui, row.def) then
            model.Inspect(ui, row.def, true)
            -- The shown groups: a panel keeps the groups another scope built, hidden.
            for _, group in ipairs(AllSettings.Current(ui).order) do
                if not folded and group.header and group.style == "fold" then folded = group end
            end
        end
    end
    if Check(folded, "no home has a folding section") then
        local general = env.MSUF_DB.general
        local reduced, open = general.reduceMotion, folded.open
        general.reduceMotion = true
        Click(folded.header)
        Check(folded.open ~= open, "a section header did not fold")
        Click(folded.header)
        Check(folded.open == open, "a section header did not open again")
        general.reduceMotion = reduced
    end
    Check(panel.filterOn == nil and panel.globalRow == nil, "the homes list keeps All | On or a pinned row")
    P.ElementList.Layout(panel)
    local first = panel.order[1]
    for _, group in ipairs(model.GROUPS) do
        Check(not (group.bare and panel.headers[group.id] and panel.headers[group.id]:IsShown()), "the homes list shows a heading")
    end
    P.ElementList.PaintSelection(panel, first, true, true)
    local tone = first.text.textColor or {}
    local height = first.def.rowHeight or (ID == "chat" and 52 or 42)
    Check(first.selected.colorTexture[4] == 0.28 and first.baseHeight == (P.T.editorType and not first.sub and height or 24 + (first.sub and 14 or 0))
        and (not P.T.editorType or first.stripe and first.stripe:IsShown() and first.stripe:GetWidth() == 3)
        and tone[1] == P.T.colors.text[1], ID .. ": the selected home row is not 8.0's")
    P.ElementList.Layout(panel)
    for _, row in ipairs(panel.rows) do Check(row.swatch == nil, ID .. ": a home row has a marker square") end
else
    P.ElementList.Layout(panel)
    local group, rows
    for _, candidate in ipairs(model.GROUPS) do
        rows = {}
        for _, row in ipairs(panel.rows) do if row.def.group == candidate.id and row:IsShown() then rows[#rows + 1] = row end end
        if #rows > 0 then group = candidate break end
    end
    -- A module whose only part is its global part (one display) has no list group to fold.
    local listed = #panel.rows > 0 and group ~= nil
    if not listed then
        for _, row in ipairs(panel.rows) do Check(not row:IsShown(), "a visible part has no fold group") end
    end
    if listed and Check(group and panel.headers[group.id].fold, "no group folds") then
        local header = panel.headers[group.id]
        -- "Reduce menu motion" lays a fold out at once (the fold's motion: suite_menu_motion_contract).
        local general = env.MSUF_DB.general
        local reduced = general.reduceMotion
        general.reduceMotion = true
        Click(header)
        Check(panel.foldClosed[group.id] == true and not rows[1]:IsShown(), "a folded group kept its rows")
        Click(header)
        Check(not panel.foldClosed[group.id] and rows[1]:IsShown(), "an opened group kept its rows hidden")
        general.reduceMotion = reduced
    end
    -- One look on every page, MSUF 8.0's unit editor list: the caret left of the title, an accent rule under the
    -- 30-unit header, the count kept at the right, 24-unit rows, the selected row filled at 0.28 with its name's tone
    -- kept, no marker square on the pinned row.
    Check(model.OPTIONS.rowHeight == nil and model.OPTIONS.unitLook == nil, ID .. ": the list still has a second look")
    local header = listed and panel.headers[group.id]
    if header then
        local foldPoint, _, _, foldX = header.fold:GetPoint(1)
        local titlePoint, _, _, titleX = header.title:GetPoint(1)
        local accent, line = P.ElementList.Accent(), header.line.colorTexture or {}
        Check(foldPoint == "LEFT" and titlePoint == "LEFT" and foldX < titleX and header.count:GetPoint(1) == "RIGHT"
            and (#rows < 2 or (header.count:GetText() or ""):find("/", 1, true)) and header.band == nil
            and header.baseHeight == 30 and line[1] == accent[1] and line[4] == 0.55,
            ID .. ": the 8.0 look: no caret left of the title, rule or count")
        P.ElementList.PaintSelection(panel, rows[1], true, true)
        local tone = rows[1].text.textColor or {}
        Check(rows[1].selected.colorTexture[4] == 0.28 and rows[1].baseHeight == 24 and tone[1] == P.T.colors.text[1],
            ID .. ": the selected row is not 8.0's")
        P.ElementList.Layout(panel)
    end
    Check(panel.globalRow.swatch == nil, ID .. ": the pinned row kept its marker square")
    if Check(panel.filterOn and panel.filterAll, "the list has no All | On filter") then
        Click(panel.filterOn)
        for _, row in ipairs(panel.rows) do
            if row:IsShown() then Check(model.On(ui, row.def), "On lists " .. row.def.key .. ", which is off") end
        end
        Click(panel.filterAll)
        Check(panel.onlyOn == nil, "All did not list every part again")
    end
end

------------------------------------------------------------------ (d) live state
-- A switch written elsewhere: a "<module>:<rule>" key (a part that holds another catalog
-- module's rule, CONSISTENCY K1) is written to that module.
local function WriteElsewhere(key, value)
    local module, rule = key:match("^(%w+):(.+)$")
    if module then return P.SetMany(module, { [rule] = value }) end
    return P.SetMany(ID, { [key] = value })
end
do
    local scope, chosen, checkbox, switches = scopes[1], nil, nil, 0
    for _, part in ipairs(Registry.PartsFor(scope)) do
        local keys, on = Rows.Presence(part, scope)
        if #keys > 0 and RowOf(part.key) then switches = switches + 1 end
        local rule = keys[1] and Rows.Rule(keys[1])
        -- A plain switch: the stored value is the part's state (no inverted on/off values).
        local record = keys[1] and Registry.Setting(keys[1])
        local plain = record and record.on == nil and record.off == nil
            and (rule and type(rule.default) == "boolean" or STORES[ID] and keys[1] and type(on) == "boolean")
        -- Not plain: a switch that reads off for another reason too (the Minimap shadow at size 0, adapter.PresenceOn).
        if plain and not STORES[ID] then
            local module, name = keys[1]:match("^(%w+):(.+)$")
            plain = P.Get(module or ID, name or keys[1]) == on
        end
        if not checkbox and part.checklistParent and #keys == 1 and plain then
            checkbox = { part = part, key = keys[1], on = on }
        end
        if not chosen and #keys == 1 and plain and RowOf(part.key)
            and model.Locked(ui, RowOf(part.key).def) == nil then chosen = { part = part, key = keys[1], on = on } end
    end
    local function Write(key, value)
        if STORES[ID] then return STORES[ID].write(key, value) end
        return WriteElsewhere(key, value)
    end
    -- A module without a switchable listed part (one display, or only membership switches) has nothing to follow.
    if not chosen and checkbox then
        local parent = checkbox.part.checklistParent
        local state = AllSettings.State()
        state.open[parent.key] = state.open[parent.key] or {}
        state.open[parent.key].checklist = true
        assert(Nav.SelectPart(checkbox.part.key, { kind = scope, tab = "all" }))
        local row = assert(AllSettings.Current(ui).rowByKey[checkbox.key])
        local control = assert(row.widgets[1])
        assert(Write(checkbox.key, not checkbox.on))
        mw:RunTimers(500)
        Check(control:GetChecked() == not checkbox.on, "the checklist missed an external change")
        assert(Write(checkbox.key, checkbox.on))
        mw:RunTimers(500)
        Check(control:GetChecked() == checkbox.on, "the checklist missed the restored value")
    -- A homes page lists switches only for homes with a `switch` part; with none plain on this client (Minimap on
    -- Forever: the drawer's is a choice) the picker ticks carry them.
    elseif switches > 0 and (homes and not chosen or Check(chosen, "no part with a plain switch")) and chosen then
        local row = RowOf(chosen.part.key)
        Write(chosen.key, not chosen.on)
        mw:RunTimers(500)
        Check(row.switch and row.switch.on == (not chosen.on), "the row did not follow a switch written elsewhere")
        Write(chosen.key, chosen.on)
        mw:RunTimers(500)
        Check(row.switch.on == (chosen.on == true), "the row did not follow the switch back")
        -- REGISTRY_FORMAT's whole-part hooks: Presence decides the switch,
        -- SetPresence writes it (a module without WritePresence).
        local adapter = mod.adapter
        local presence, setPresence = adapter.Presence, adapter.SetPresence
        adapter.Presence = function(part) if part == chosen.part then return not chosen.on end end
        local _, on = Rows.Presence(chosen.part, scope)
        Check(on == (not chosen.on), "the adapter's Presence did not decide the part's switch")
        adapter.Presence = presence
        if not adapter.WritePresence then
            local written
            adapter.SetPresence = function(part, _, value) written = { part = part, on = value } return true end
            Check(Rows.SetPresence(chosen.part, scope, not chosen.on) == true and written and written.part == chosen.part
                and written.on == (not chosen.on), "the adapter's SetPresence did not write the part's switch")
            adapter.SetPresence = setPresence
        end
    end
end

------------------------------------------------------------------ (e) chips
local selected = {}
local selectInPreview = mod.adapter.SelectInPreview
mod.adapter.SelectInPreview = function(partKey, key, ...)
    selected[#selected + 1] = { part = partKey, key = key }
    if selectInPreview then return selectInPreview(partKey, key, ...) end
    return true
end
do
    local chips = assert(inspector.chips, "the inspector has no shortcut chips")
    local shown, offered, pinned = { colors = 0, layer = 0 }, 0, 0
    for _, scope in ipairs(scopes) do
        for _, part in ipairs(Registry.PartsFor(scope)) do
            Nav.SelectPart(part.key, { kind = scope, tab = "basics" })
            local owner = InspectorOwner(part)
            -- A size shortcut targets the current scope's preview field without adding a second editor.
            if part.row.previewLink and homes then
                -- A homes page has no size link in the column: the size is edited under the preview, so the key's
                -- reveal selects its element there (Menu/EditorNav SelectInPreview).
                local key = part.row.previewLink:gsub("%*", scope)
                local record, bits = Registry.Setting(key)
                if record and Registry.HasScope(bits, scope) and (ui.preview or ui.columns.preview > 0) then
                    selected = {}
                    Check(Registry.PreviewEdited(record) and Nav.Reveal(key, { kind = scope, quiet = true })
                        and selected[1] and selected[1].key == key, key .. ": the size does not open under the preview")
                end
            elseif part.row.previewLink then
                local key = part.row.previewLink:gsub("%*", scope)
                local record, bits = Registry.Setting(key)
                local full = inspector.allHolder.current
                local pane = inspector.tab == "basics" and inspector.current or full and full.linkFrame
                local link = pane and pane.previewLink
                if record and Registry.HasScope(bits, scope) and (ui.preview or ui.columns.preview > 0) then
                    if Check(link and Registry.PreviewEdited(record), key .. ": missing preview shortcut") and link:IsShown() then
                        local before = #selected
                        link:Click("LeftButton")
                        local hit = selected[before + 1]
                        Check(hit and hit.part == part.key and hit.key == key, key .. ": shortcut missed its preview field")
                    end
                else
                    Check(not link, key .. ": shortcut without a preview field")
                end
            end
            local offer = P.EditorChips.Offer(mod, inspector, owner, scope)
            local home = homes and homes.Shown(ui, owner)
            local palette = home and home.def.headerColors and homes.Sections(home.panel, scope, mod.rows.SuiteFont(), owner).headerColors
            if palette then pinned = pinned + 1 end
            if offer.colors then offered = offered + 1 end
            for _, id in ipairs({ "colors", "layer", "outline" }) do
                local chip = chips[id]
                if chip then
                    local want = (offer[id] ~= nil and offer[id] ~= false) or (id == "colors" and palette ~= nil)
                    Check(chip:IsShown() == want, ("%s %s: the %s chip shows %s"):format(scope, part.key, id, tostring(chip:IsShown())))
                    if want and shown[id] then shown[id] = shown[id] + 1 end
                end
            end
            local layer = type(offer.layer) == "table" and offer.layer[1]
            if layer and Registry.PreviewEdited(Registry.Setting(layer)) then
                selected = {}
                Click(chips.layer)
                Check(selected[1] and selected[1].part == owner.key and selected[1].key == layer,
                    scope .. " " .. part.key .. ": the Layer chip did not select the element in the preview")
            end
        end
    end
    -- A module without any color setting (a planner, a visibility list) offers no Colors chip.
    if homes then
        -- Section palettes may be pinned in the header. The generic Colors chip is still excluded.
        Check(shown.colors == pinned and offered == 0, "a homes page has a missing or unexpected header palette")
    else
        Check(shown.colors > 0 or offered == 0 and not P.catalog[ID].colorSections, "no part shows the Colors chip")
    end
end

------------------------------------------------------------------ (f) geometry, (g) reveal
local function OpenAll(part)
    local state = AllSettings.State()
    state.open[part.key] = {}
    -- A home's panel part opens the sections of its home.
    for _, group in ipairs(part.home and part.home.sections or part.groups) do state.open[part.key][group.id] = true end
end

-- Whether a setting has a row on this client and font mode (the registry flags, read here on their own).
local client = Suite.Client.isForever and "forever" or "retail"
local function HasRow(record, variant)
    if record.noControl or record.previewOnly then return false end
    if (record.hidden == true or record.hidden == client) and not record.editor then return false end
    if record.font == "shared" then return not variant end
    if record.font == "suite" then return variant == true end
    return true
end

local function GeometryKeys(scope, part, group, variant)
    local keys = {}
    for _, key in ipairs(Registry.SettingsFor(part, group, scope)) do
        local record = Registry.Setting(key)
        local preview = record.position or record.size or record.layer or record.geometry ~= nil
        if preview and HasRow(record, variant) and not Registry.Dropped(key) then
            keys[#keys + 1] = key
            Check(Registry.PreviewEdited(record), scope .. " " .. key .. ": a geometry flag the registry ignores")
        end
    end
    return keys
end

local function CheckPanel(scope, part, panelAll)
    local variant = Rows.SuiteFont()
    local counted, targets = 0, {}
    for _, group in ipairs(panelAll.order) do
        local notes = {}
        -- A preview-edited setting has no row: the preview and its selection bar edit it; its hint is a note.
        for _, key in ipairs(GeometryKeys(scope, part, group.registry, variant)) do
            local row = panelAll.rowByKey[key]
            local code = Registry.Setting(key).hint
            Check(not row or row.spec.note, ("%s %s %s: a preview-edited setting has a row"):format(scope, part.key, key))
            if code and Registry.Hint(code) then
                local text = Registry.Hint(code)
                local shown = row and row.hint and row.hint:GetText() == P.Tr(text)
                for _, other in ipairs(group.shown or {}) do
                    shown = shown or other.hint and other.hint:GetText() == P.Tr(text)
                end
                Check(shown, ("%s %s %s: its hint is not shown"):format(scope, part.key, key))
                notes[#notes + 1] = { key = key, geometry = true }
            else
                targets[#targets + 1] = { key = key, geometry = true }
            end
        end
        for _, row in ipairs(group.shown or {}) do
            if not row.spec.note then
                counted = counted + 1
                for _, widget in ipairs(row.widgets) do
                    Check(not (row.spec.number and widget._msuf2ControlKind == "slider"),
                        ("%s %s: a slider for %s"):format(scope, part.key, row.keys[1]))
                end
                for _, key in ipairs(row.keys) do targets[#targets + 1] = { key = key } end
            end
        end
        for _, note in ipairs(notes) do targets[#targets + 1] = note end
    end
    Check(counted == Registry.Count(part, scope, variant), ("%s %s: %d rows, the tab counts %d"):format(scope, part.key,
        counted, Registry.Count(part, scope, variant)))
    return targets
end

local function Reveal(scope, part, target)
    selected = {}
    if not Check(Nav.Reveal(target.key, { kind = scope, quiet = true }), "Reveal failed: " .. target.key) then return end
    local kind, partKey, tab = Nav.Current()
    Check(partKey == InspectorOwner(part).key and (not part.checklistParent or ui.checklistItem == part) and tab == "all" and (kind == scope or not mod.spec.scopes),
        ("Reveal %s landed on %s %s %s"):format(target.key, tostring(kind), tostring(partKey), tostring(tab)))
    if target.geometry then
        Check(selected[1] and selected[1].part == part.key and selected[1].key == target.key,
            "a preview-edited key did not select its element in the preview: " .. target.key)
        return
    end
    local setting = Registry.Setting(target.key)
    if setting and setting.slider and Registry.PreviewEdited(setting) then
        Check(selected[1] and selected[1].key == target.key and selected[1].part == part.key,
            "a size slider did not also select its preview field: " .. target.key)
    end
    local current = AllSettings.Current(ui)
    local row = current and current.rowByKey[target.key]
    -- Palettes pinned in the inspector header stay above the scrolling rows.
    local palette = inspector.colorGroup
    for _, key in ipairs(not row and palette and palette.dotColors.keys or {}) do
        if key == target.key then
            local home = current and current.part.home
            Check(home and home.def.headerColors == palette.id and inspector.headerPalette.registry == palette
                and inspector.chips.colors == inspector.colorDots and inspector.colorDots:IsVisible(),
                scope .. " " .. key .. ": missing pinned inspector palette")
            return
        end
    end
    -- A homes section's color has no row: its heading's ::: is in the clip (EditorHomesList.FlashColor).
    for _, group in ipairs(not row and homes and current and current.order or {}) do
        for _, key in ipairs(group.registry.dotColors and group.registry.dotColors.keys or {}) do
            if key == target.key then row = { frame = group.header.colorDots, height = group.header.baseHeight, dotsTop = group.top } end
        end
    end
    -- A part's switch its section's heading carries has no row: the heading's switch (EditorHomesList.FlashSwitch).
    for _, group in ipairs(not row and homes and current and current.order or {}) do
        local switch = group.header.homeSwitch
        if group.registry.switchKey == target.key and switch and switch:IsShown() then
            row = { frame = switch, height = group.header.baseHeight, dotsTop = group.top }
        end
    end
    local holder = inspector.allHolder
    local top = row and (row.dotsTop or AllSettings.Offset(ui, row))
    local overlay = row and row.spec and row.spec.overlay
    Check(row and (overlay or top and row.frame:IsVisible() and top >= (holder.offset or 0) - 0.5
        and top + math.min(row.height, holder.clip:GetHeight()) <= (holder.offset or 0) + holder.clip:GetHeight() + 0.5),
        scope .. " " .. target.key .. ": the row is not inside the inspector clip")
    if overlay then mod.overlay.Close() end
end

-- A homes page: every key the per-part view would reveal (its planned rows, its preview-edited keys) and every key
-- of a home's sections (a color: its section's :::) lands in the home its rules name, a row visible in the clip or its
-- element selected in the preview. A part pick opens the part's home.
local function HomeReveal(scope, key, geometry)
    selected = {}
    if not Check(Nav.Reveal(key, { kind = scope, quiet = true }), "Reveal failed: " .. key) then return false end
    -- A row its condition hides: the reveal lands on the setting that shows it (EditorNav Reveal).
    local record = Registry.Setting(key)
    local blocker = record and record.showWhen and P.MergedRows.HiddenBy(mod.id, record, key, scope)
    if not geometry and blocker and blocker ~= key and Registry.PartOf(blocker) then key = blocker end
    local _, home = homes.Place(Registry.HomeOf(key), key)
    local current = AllSettings.Current(ui)
    if geometry then
        local part = Registry.PartOf(key)
        return Check(selected[1] and selected[1].key == key and selected[1].part == part.key,
            "a preview-edited key did not select its element in the preview: " .. key)
    end
    Check(current and current.part.home == home, ("%s %s: revealed in %s, its home is %s"):format(scope, key,
        current and current.part.home and current.part.home.key or "nothing", home.key))
    Reveal(scope, Registry.PartOf(key), { key = key })
    return true
end
local function HomeKeys(scope)
    local keys, geometry, variant, hidden = {}, {}, Rows.SuiteFont(), {}
    local function Add(key, isGeometry)
        if not keys[key] then keys[#keys + 1], keys[key], geometry[key] = key, true, isGeometry end
    end
    -- A row its requirement hides (adapter.RowShown) may have nothing to land on; the reveal pass skips it only when
    -- the reveal did not bring it in (a selection, Data Bars' place, does) and it is still hidden after it.
    local shown = mod.adapter.RowShown
    local function Hide(plan)
        for _, spec in ipairs(shown and plan or {}) do
            if shown(spec, scope) == false then
                for _, key in ipairs(spec.keys) do hidden[key] = hidden[key] or spec end
            end
        end
    end
    for _, part in ipairs(Registry.PartsFor(scope)) do
        Nav.SelectPart(part.key, { kind = scope })
        local current = AllSettings.Current(ui)
        Check(current and current.part.home == homes.HomeOf(part), scope .. ": a pick of " .. part.key .. " did not open its home")
        for _, group in ipairs(Registry.ShownGroupsFor(part, scope)) do
            local plan = Rows.Plan(part, group, scope, variant)
            Hide(plan)
            for _, spec in ipairs(plan) do
                if not spec.note and not spec.checklist and Registry.HomeOf(spec.keys[1]) == part then
                    for _, key in ipairs(spec.keys) do Add(key) end
                end
            end
            for _, key in ipairs(GeometryKeys(scope, part, group, variant)) do Add(key, true) end
        end
    end
    for _, home in ipairs(homes.List()) do
        for _, group in ipairs(homes.Sections(home.panel, scope, variant)) do
            Hide(group.plan)
            -- Its colors behind the heading's ::: (a hidden one is not listed in the picker either).
            Hide(group.dotColors and group.dotColors.specs or {})
            for _, key in ipairs(group.keys) do Add(key) end
        end
    end
    return keys, geometry, hidden
end
-- A homes page's own editors (tiles, pickers, checkbox lists) are rows of one scope: a row built for one scope never
-- shows on another (it would write the first scope's settings).
local editorRows = {}
for _, scope in ipairs(homes and scopes or {}) do
    for _, home in ipairs(homes.List()) do
        local focus
        for _, part in ipairs(homes.PartsOn(home, scope)) do
            if not focus and homes.HomeOf(part) == home and not part.checklistParent then focus = part end
        end
        if focus then
            OpenAll(home.panel)
            Nav.SelectPart(focus.key, { kind = scope, tab = "all" })
            local current = AllSettings.Current(ui)
            for _, group in ipairs(current and current.order or {}) do
                for _, row in ipairs(group.shown or {}) do
                    local was = row.spec.editor and editorRows[row]
                    Check(not was or was == scope, ("%s %s: the %s row built for %s shows here too"):format(scope, home.key,
                        tostring(row.spec.editor), tostring(was)))
                    if row.spec.editor then editorRows[row] = scope end
                end
            end
        end
    end
end
local revealed = 0
for _, scope in ipairs(homes and scopes or {}) do
    local keys, geometry, hidden = HomeKeys(scope)
    for _, key in ipairs(keys) do
        local spec = not geometry[key] and hidden[key]
        if spec and Nav.Reveal(key, { kind = scope, quiet = true }) then
            local current = AllSettings.Current(ui)
            local row = current and current.rowByKey[key]
            if row and row.frame:IsVisible() or mod.adapter.RowShown(spec, scope) ~= false then spec = nil end
        end
        if not spec and HomeReveal(scope, key, geometry[key]) then revealed = revealed + 1 end
    end
end
for _, scope in ipairs(not homes and scopes or {}) do
    for _, part in ipairs(Registry.PartsFor(scope)) do
        local owner = InspectorOwner(part)
        OpenAll(owner)
        Nav.SelectPart(part.key, { kind = scope, tab = "all" })
        local panelAll = AllSettings.Current(ui)
        if part.checklistParent then
            Check(panelAll and panelAll.part == owner and ui.checklistItem == part,
                "checklist selection did not mark " .. part.key .. " under " .. owner.key)
            for _, key in ipairs(Registry.PresenceFor(part, scope)) do
                local row = panelAll and panelAll.rowByKey[key]
                Check(row and row.spec.checklist == part, "no checkbox for " .. key)
            end
        elseif owner ~= part then
            Check(panelAll and panelAll.part == owner, "shield did not select its Castbar inspector")
            for _, group in ipairs(Registry.GroupsFor(part, scope)) do
                for _, key in ipairs(GeometryKeys(scope, part, group, Rows.SuiteFont())) do
                    Reveal(scope, part, { key = key, geometry = true })
                    revealed = revealed + 1
                end
            end
        elseif Check(panelAll and panelAll.part == part, "no All settings for " .. part.key .. " " .. scope) then
            for _, target in ipairs(CheckPanel(scope, part, panelAll)) do
                Reveal(scope, Registry.PartOf(target.key) or part, target)
                revealed = revealed + 1
            end
        end
    end
end
if revealed == 0 then
    for _, entry in ipairs(mod.search.Entries()) do
        local part = Registry.PartOf(entry.key)
        if Check(part and Nav.Reveal(entry.key, { kind = entry.kindList[1], quiet = true }), "no reveal for " .. entry.key) then
            local _, current = Nav.Current()
            Check(current == (part.checklistParent or part).key, "rowless setting landed on " .. tostring(current))
            revealed = revealed + 1
        end
    end
end
Check(revealed > 0, "nothing was revealed")

------------------------------------------------------------------ (i) help
-- No paragraphs (HINTS_BRIEF): a row shows an inline hint only for a registry hint of a known
-- kind or a requirement; a catalog rule's tooltip is the control's one short note.
do
    local function CheckHelp(text, limit, what)
        Check(#text <= limit and not text:find("\n", 1, true) and not text:find("[%.!?]%s+%S"),
            ("%s: %q is not one sentence of at most %d characters"):format(what, text, limit))
    end
    local kinds = {}
    for _, kind in pairs(P.EditorRegistry.HINT_KINDS) do kinds[kind] = true end
    for code, hint in pairs(mod.spec.hints and mod.spec.hints() or {}) do
        if Check(type(hint) == "table" and kinds[hint.kind], "hint " .. tostring(code) .. " has no inline kind") then
            CheckHelp(hint.text, 80, "hint " .. tostring(code))
        end
    end
    -- A hint without a known kind (a plain string) never reaches a row.
    local hints = mod.index and mod.index.hints
    if Check(hints ~= nil, "the registry index was not built") then
        hints["test:plain"] = "A plain note."
        Check(Registry.Hint("test:plain") == nil, "a hint without an inline kind reached a row")
        hints["test:plain"] = nil
    end
    -- A setting's searchWords (the words of a help text it no longer shows) find it on the page search
    -- and are keywords of its row in MSUF's search.
    local menuRows, keywords = {}, {}
    P.EditorSearchHost.AppendRows(menuRows, { key = mod.page }, P.catalog[ID] or STORES[ID] and STORES[ID].spec)
    for _, row in ipairs(menuRows) do
        if row.suiteRuleKey then
            -- Its own words, then the lists it shares with other rows (keywordSets).
            local words = {}
            for _, list in ipairs({ row.keywords or {}, unpack(row.keywordSets or {}) }) do words[#words + 1] = table.concat(list, "\031") end
            keywords[row.suiteRuleKey] = table.concat(words, "\031")
        end
    end
    for _, entry in ipairs(mod.search.Entries()) do
        if entry.extraWords then
            Check(not entry.rule or (keywords[entry.key] or ""):find(entry.extraWords, 1, true),
                entry.key .. ": MSUF's search row lacks its search words")
            local found = false
            for _, item in ipairs(mod.search.Query(entry.extraWords, entry.kindList[1]).settings) do
                if item.key == entry.key then found = true end
            end
            Check(found, ("%s: its search words %q do not find it"):format(entry.key, entry.extraWords))
        end
    end
    local seen = {}
    for _, scope in ipairs(scopes) do
        for _, part in ipairs(Registry.PartsFor(scope)) do
            for _, group in ipairs(Registry.GroupsFor(part, scope)) do
                for _, key in ipairs(Registry.SettingsFor(part, group, scope)) do
                    local rule = not seen[key] and Rows.Rule(key)
                    seen[key] = true
                    if rule and rule.tooltip then CheckHelp(rule.tooltip, 100, key .. " tooltip") end
                end
            end
            OpenAll(part)
            Nav.SelectPart(part.key, { kind = scope, tab = "all" })
            local panelAll = AllSettings.Current(ui)
            for _, group in ipairs(panelAll and panelAll.order or {}) do
                local lines = {}
                for _, row in ipairs(group.shown or {}) do
                    local text = row.hint and row.hint:GetText() or nil
                    if text then
                        CheckHelp(text, 80, scope .. " " .. row.keys[1] .. " hint")
                        local _, hintKind = Registry.Hint(row.spec.record.hint)
                        Check(hintKind == "tag" or not lines[text], ("%s %s: %q shows twice in one group"):format(scope, row.keys[1], text))
                        -- "0 = off" is the one form for a special value (wording rule N14); any other "=" or "|" is raw.
                        Check(not text:gsub("%-?%d+ = %a", ""):find("[|=]"), ("%s %s: %q shows a raw requirement"):format(scope, row.keys[1], text))
                        lines[text] = true
                    end
                end
            end
        end
    end
end

------------------------------------------------------------------ (h) search
do
    local Search = mod.search
    local entries = Search.Entries()
    local hits, sampled = 0, 0
    local variant = Rows.SuiteFont()
    local withRow = 0
    for _, entry in ipairs(entries) do
        -- A setting without a row in this font mode opens on another page (or lives in the preview).
        local record = Registry.Setting(entry.key)
        withRow = withRow + (record and Registry.RowId(record, entry.key, variant) and 1 or 0)
        if withRow % 25 == 1 and record and Registry.RowId(record, entry.key, variant) then
            sampled = sampled + 1
            local scope = entry.kindList[1]
            local found
            for _, item in ipairs(Search.Query(entry.label, scope).settings) do
                if item.key == entry.key then found = item end
            end
            if Check(found, "the page search misses " .. entry.key .. " by its name") then
                -- adapter.RevealTarget: a setting whose row waits for a switch opens on that switch (as Reveal does).
                local redirect = mod.adapter.RevealTarget and mod.adapter.RevealTarget(entry.key, {})
                Check(Search.Open(found), "the page search hit did not open " .. entry.key)
                local _, partKey = Nav.Current()
                local part = redirect and Registry.PartOf(redirect) or Registry.Part(entry.partKey)
                if Check(partKey == InspectorOwner(part).key and (not part.checklistParent or ui.checklistItem == part), "the hit on " .. entry.key .. " landed on " .. tostring(partKey)) then hits = hits + 1 end
            end
        end
    end
    if sampled == 0 and entries[1] then
        local entry = entries[1]
        for _, hit in ipairs(Search.Query(entry.label, entry.kindList[1]).settings) do
            if hit.key == entry.key then
                sampled = 1
                if Search.Open(hit) then
                    local _, current = Nav.Current()
                    local part = Registry.Part(entry.partKey)
                    hits = current == (part.checklistParent or part).key and 1 or 0
                end
                break
            end
        end
    end
    Check(sampled > 0 and hits == sampled, ("%d of %d page search hits landed"):format(hits, sampled))
    local rows, parts = {}, {}
    local spec = P.catalog[ID] or STORES[ID] and STORES[ID].spec
    Check(P.EditorSearchHost.AppendRows(rows, { key = mod.page }, spec) == true, "MSUF's search took no rows from the editor")
    -- MSUF's search also has the settings only it finds here (AllEntries: hidden rules with a row, other
    -- modules' settings this page shows); the page search above keeps to the page's own (Entries).
    local all = Search.AllEntries()
    for _, entry in ipairs(all) do parts[entry.partKey] = true end
    local partCount = 0
    for _ in pairs(parts) do partCount = partCount + 1 end
    -- adapter.SearchRows adds module action rows (flag editorAction; DataTexts: each bar's actions).
    local actionRows = 0
    for _, row in ipairs(rows) do if row.editorAction then actionRows = actionRows + 1 end end
    -- A Quality of Life feature's switch has its own result (Menu/Search.lua), so the editor adds no row
    -- for it (EditorSearchHost.SettingOwner: a "<module>:<key>" setting with a rule is that module's).
    local switches = {}
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures or {}) do switches[feature.id .. "." .. feature.switch] = true end
    local function FeatureSwitch(entry)
        local id = spec.id .. "." .. entry.key
        if entry.rule then return switches[id] and id end
        local owner, key = entry.key:match("^([^:]+):(.+)$")
        if not (owner and P.catalog[owner] and P.catalog[owner].rules[key]) then return nil end
        id = owner .. "." .. key
        return switches[id] and id or nil
    end
    local sidebar = 0
    for _, entry in ipairs(all) do
        if not mod.adapter.SidebarSearchable or mod.adapter.SidebarSearchable(entry.key) ~= false then
            local switch = FeatureSwitch(entry)
            if not switch then sidebar = sidebar + 1 else
                -- The feature's own result carries the switch's setting key: it opens this row.
                mod.searchHost.ResolveTarget(mod.page, { settingKey = "msufsuite." .. switch })
                Check(mod.hostState.pending == entry.key, "the feature result for " .. entry.key .. " does not open its row")
                mod.hostState.pending, mod.hostState.pendingScope = nil, nil
            end
        elseif not entry.globalOnly then
            local found = false
            for _, item in ipairs(Search.Query(entry.label, entry.kindList[1]).settings) do
                if item.key == entry.key then found = true end
            end
            Check(found, "the page search lost instance setting " .. entry.key)
        end
    end
    Check(#rows - actionRows == sidebar + partCount,
        ("MSUF's search has %d rows for %d settings and %d parts"):format(#rows - actionRows, #all, partCount))
end
-- Action bars: Keybind Mode lives in the top bar's "..." menu; MSUF's search finds it and lands on that
-- button (Menu/SearchActions.lua view.more) through MSUF's own exact-target route.
if ID == "actionbars" then
    -- Favorites from before Button size moved out of the preview still name a bar.
    for index = 1, Suite.ActionBarCount do
        local scope = "bar" .. index
        local key = scope .. "Size"
        local page, focus = mod.searchHost.ResolveTarget(mod.page, {
            settingKey = "msufsuite.actionbars." .. key, sectionId = "suite_actionbars_buttons_size",
        })
        Check(page == mod.page and focus and focus.sectionId == "suite_actionbars_actionBar_size"
            and mod.hostState.pending == key, "stale Button size target lost " .. key)
        mod.hostState.pending, mod.hostState.pendingScope = nil, nil
        Check(not Registry.PreviewEdited(Registry.Setting(key)) and HomeReveal(scope, key, false),
            "Button size did not reveal its layout row for " .. scope)
    end
    -- Two ways to get to the one setting. Reusing the chip must follow the current bar.
    for _, scope in ipairs({ "bar1", "bar2" }) do
        for _, source in ipairs({ "actionBar", "visibility" }) do
            Nav.SelectPart(source, { kind = scope, tab = "basics" })
            local button = inspector.actionChips.emptySlots
            Check(not Registry.InPart(scope .. "ShowEmpty", Registry.Part(source)), "duplicate empty slots switch in " .. source)
            if source == "actionBar" then
                local anchored, links = P.AnchoredContextMenu, {}
                P.AnchoredContextMenu = function(_, build)
                    build(nil, { CreateButton = function(_, name, click)
                        links[name] = click
                        return { CreateRadio = function() end }
                    end })
                end
                Check(not button or not button:IsShown(), "empty slots still in the layout header")
                MenuWorld.FireScript(ui.topActions.more, "OnClick", "LeftButton")
                P.AnchoredContextMenu = anchored
                if Check(links[P.Tr("Empty slots")] and links[P.Tr("Button size")], "missing bar links in More") then
                    links[P.Tr("Button size")]()
                    local sizeKind, sizePart = Nav.Current()
                    Check(sizeKind == scope and sizePart == "actionBar", "wrong More size link for " .. scope)
                    links[P.Tr("Empty slots")]()
                    local kind, part = Nav.Current()
                    Check(kind == scope and part == "buttons", "wrong More link for " .. scope)
                end
            elseif Check(button and button:IsShown(), "no empty slots link in " .. source) then
                MenuWorld.FireScript(button, "OnClick", "LeftButton")
                local kind, part = Nav.Current()
                Check(kind == scope and part == "buttons" and not button:IsShown(), "wrong empty slots link for " .. scope)
            end
        end
    end
    Nav.SelectPart("buttons", { kind = "all", tab = "basics" })
    local wanted, row = P.Meta(mod.page, ID, "action.keybindMode", "action", "suite_actionbars_actionbars_module").controlId, nil
    for _, each in ipairs(P.SearchRows()) do
        if each.controlId == wanted and each.label == P.Tr("Keybind Mode") then row = each end
    end
    if Check(row, "MSUF's search does not find Keybind Mode") then
        local target = { controlId = row.controlId, sectionId = row.sectionId }
        local selected = M.SearchBridge.OpenSearchTarget(mod.page, row.label, nil, nil, nil, target)
        mw:RunTimers(200)
        local _, widget = M.RuntimeControlCatalog.ResolveExactTarget(mod.page, target)
        Check(selected and widget and widget:IsVisible() and widget:GetScript("OnClick"),
            "the Keybind Mode hit does not land on its visible action button")
    end
end
mod.adapter.SelectInPreview = selectInPreview

------------------------------------------------------------------ (i)-(p) pass-4 hooks
local landed = Hooks.Run({ mod = mod, ui = ui, Nav = Nav, Registry = Registry,
    Rows = Rows, Inspector = Inspector, AllSettings = AllSettings, P = P, mw = mw, Check = Check, Click = Click,
    SetScope = SetScope, RowOf = RowOf, scopes = scopes, global = global, OpenAll = OpenAll, resolvers = resolvers })

------------------------------------------------------------------ (i)-(iv) layout, exact fields, MSUF Colors
if ID == "actionbars" then
    local head, relayout = ui.head, M.RelayoutPageHeaderHost
    local width = head:GetWidth()
    ui.fittingWidth = true
    head:SetWidth(260)
    M.RelayoutPageHeaderHost = nil
    ui.fitHeader()
    M.RelayoutPageHeaderHost = relayout
    Check(head:GetHeight() > 56, "narrow header did not grow without host relayout")
    if M.EditorShell and M.EditorShell.Mount then
        local button = ui.layoutButton
        local y = select(5, button:GetPoint(1))
        MenuWorld.FireScript(head, "OnSizeChanged", 260, head:GetHeight())
        Check(y < -14 and select(5, button:GetPoint(1)) == y, "resize moved Layout out of its wrapped row")
    end
    head:SetWidth(width)
    ui.fittingWidth = nil
    ui.fitHeader()
end
-- Columns at every menu width, the preview column's scroll, the exact fields under the preview
-- and the module's MSUF Colors section (editor_layout_checks.lua).
assert(loadfile(root .. "/tools/tests/editor_layout_checks.lua"))({ fire = MenuWorld.FireScript, env = env, P = P, M = M, mw = mw, mod = mod, ui = ui,
    Check = Check, ID = ID, SetScope = SetScope })
-- A homes page's colors behind each section's ::: (editor_homes_colors_checks.lua).
assert(loadfile(root .. "/tools/tests/editor_homes_colors_checks.lua"))({ P = P, M = M, mod = mod, ui = ui, Check = Check, ID = ID })

------------------------------------------------------------------ (v) rows over frames
-- The parts list builds the rows that can show first and the rest over the next frames (element_list_queue_checks.lua).
assert(loadfile(root .. "/tools/tests/element_list_queue_checks.lua"))({ P = P, widgets = world.widgets, panel = panel,
    Check = Check, label = ID })

------------------------------------------------------------------ (vi) the view onto a picked part
local ViewOf, viewKey = assert(loadfile(root .. "/tools/tests/editor_view_checks.lua"))({ P = P, ui = ui, mod = mod,
    panel = panel, Check = Check, ID = ID })
assert(loadfile(root .. "/tools/tests/editor_all_settings_checks.lua"))(env, P, mod, ui, Check, ID, OpenAll, scopes)
if attachAFK then attachAFK() end
------------------------------------------------------------------ (vii) maximize, then restore
-- Maximize builds a second copy of the page; Restore shows the first again. The parts list, the inspector
-- and the page's fit then drive the copy on screen, not the hidden one.
do
    local state = M.frame._msuf2WindowState
    local function Reopen(to)
        M.frame._msuf2WindowState = to
        Check(M.SelectPage("home") and M.SelectPage(mod.page), "could not reopen the page " .. to)
        mw:RunTimers(200)
    end
    -- A list pick with opts.view zooms the view of the copy on screen, not the hidden copy's (each copy's view as built).
    -- The checks before may have left a part in view on this copy: back to Fit first.
    if ViewOf and viewKey then Nav.SelectPart(nil, { view = true }) end
    local views = { ViewOf and viewKey and ViewOf(ui) }
    local function Zooms(shown, step)
        if not (views[1] and views[2]) then return end
        Nav.SelectPart(viewKey, { show = true, view = true })
        Check(views[shown].part == viewKey and views[3 - shown].part ~= viewKey,
            "after " .. step .. " a list pick does not zoom the view of the copy on screen")
        Nav.SelectPart(nil, { view = true })
    end
    -- The client shows children before their parent.
    local function FireShown(frame)
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsShown() then FireShown(child) end
        end
        MenuWorld.FireScript(frame, "OnShow")
    end
    local function Copy(frame, other)
        local theirs = {}
        while other do
            theirs[other] = true
            other = other:GetParent()
        end
        while frame:GetParent() and not theirs[frame:GetParent()] do frame = frame:GetParent() end
        return frame
    end
    local hud = ID == "characterPanel" and P.HUDMenu.ui
    if hud then
        P.HUDMenu.Choose(hud, ID)
        mod.adapter.SetScope("inspect")
    elseif ID == "skinning" then
        P.SkinningLooks.Choose(ui, "windows")
    end
    Reopen("maximized")
    if Check(Nav.ui ~= ui, "fixture: maximize did not build its own copy of the editor") then
        views[2] = views[1] and ViewOf(Nav.ui)
        Check(not views[1] or views[2] ~= views[1], "fixture: the maximized copy shares the view of the first")
        Zooms(2, "Maximize")
        if hud then
            mod.adapter.SetScope("own")
        elseif ID == "skinning" then
            FireShown(Nav.ui.body)
            P.SkinningLooks.Choose(Nav.ui, "style")
        end
        Reopen("normal")
        -- The preview shows while the HUD still points at the maximized copy.
        if hud then MenuWorld.FireScript(hud.characterPreview, "OnShow") end
        if ID == "skinning" then FireShown(ui.body) else MenuWorld.FireScript(ui.body, "OnShow") end
        if hud then MenuWorld.FireScript(hud.body, "OnShow") end
        Check(Nav.ui == ui, "after Restore the editor drives the hidden maximized copy")
        local section = ui.head and M.scrollFrame and ui.body:GetParent()
        if section then
            MenuWorld.FireScript(section, "OnShow")
            local own, isVisible, asked = rawget(section, "IsVisible"), section.IsVisible, false
            section.IsVisible = function(self) asked = true; return isVisible(self) end
            MenuWorld.FireScript(M.scrollFrame, "OnSizeChanged")
            section.IsVisible = own
            Check(asked, "after Restore the page fits the hidden maximized copy")
        end
        -- The page copy whose view was picked first (a HUD tab's search may have rebuilt the page since `ui`).
        if views[2] then FireShown(Copy(views[1].canvas, views[2].canvas)) end
        Zooms(1, "Restore")
        if hud then
            local host, own = hud.characterPreview
            Check(hud.scopeBar.buttons.own:GetAlpha() == 1, "Restore left Inspect picked in the top bar")
            for _, button in ipairs({ host:GetChildren() }) do
                local label = P.HM.GetControlLabel(button) or button
                if label.GetText and label:GetText() == "Own character" then own = button end
            end
            Check(own and own:GetAlpha() == 1, "Restore left Inspect on the Own character tab")
        elseif ID == "skinning" then
            Check(ui.skinTab == "style" and ui.skinPreview.scope == "style", "Restore left the Windows preview on Style")
        end
    end
    M.frame._msuf2WindowState = state
end

------------------------------------------------------------------ (viii) the Frame group's parts
-- Anchor, Visibility and Opacity: their order and the moved settings' old routes. The last check: the old route of a
-- section that no longer exists (objectives) makes MSUF's search build the page anew.
assert(loadfile(root .. "/tools/tests/editor_frame_parts_checks.lua"))({ P = P, M = M, mw = mw, mod = mod, ui = ui,
    Registry = Registry, Nav = Nav, Check = Check, SetScope = SetScope })

if ID == "actionbars" or ID == "buffReminders" or ID == "cooldownManager" or ID == "damageMeter" then
    local section = ui.body:GetParent()
    local function Resize(width)
        M.scrollFrame:SetWidth(width)
        MenuWorld.FireScript(M.scrollFrame, "OnSizeChanged")
        -- A deferred editor fits the parent once the viewport event has returned.
        -- The fixture does not propagate the new section width to the anchored body.
        if ui.requestResize then mw:RunTimers(200) end
        ui.body:SetSize(section:GetWidth() - 24, 600)
        if ui.requestResize then
            MenuWorld.FireScript(ui.body, "OnSizeChanged", ui.body:GetSize())
            mw:RunTimers(200)
        else
            ui:Layout()
        end
    end
    if ID == "cooldownManager" then
        local key = P.Suite.CDM.KEYS.ess.readyResources
        assert(Nav.Reveal(key, { kind = "ess", quiet = true }))
        local row = assert(AllSettings.Current(ui).rowByKey[key])
        Check(row.needsY and row.needsY <= -18 and row.height >= 16 - row.needsY,
            "ready glow requirement overlaps checkbox")
    end
    Resize(660)
    M.RelayoutPageHeaderHost()
    -- The meter test stands on a window tab here: its hidden switch keeps a stale anchor until All shows it.
    if ui.enableSwitch and (ID ~= "damageMeter" or ui.enableSwitch:IsShown()) then
        local _, owner, edge, x = ui.enableSwitch:GetPoint()
        -- The Damage Meter flows its head actions from TOPLEFT; the other pages pin the switch TOPRIGHT.
        local right = edge == "TOPLEFT" and x or ui.head:GetWidth() + x
        -- One corner only: a second one (the host's own TOPLEFT) stretched the module switch across the row.
        Check(owner == ui.head and (edge == "TOPRIGHT" or edge == "TOPLEFT") and right <= ui.head:GetWidth() and
            ui.enableSwitch:GetPoint(2) == nil and
            right >= ui.enableSwitch:GetWidth() + ui.enableSwitch.text:GetWidth() + 8,
            ("%s enable control leaves header or is stretched: %s %s %s, right %s of %s"):format(ID, tostring(owner == ui.head),
                tostring(edge), tostring(ui.enableSwitch:GetPoint(2)), tostring(right), tostring(ui.head:GetWidth())))
    end
    Check(ui.head:GetWidth() <= 660 - ui.builder.x, ID .. " header leaves viewport")
    Check(ui.columns.stacked and ui.columns.preview >= 320 and select(5, ui.previewColumn:GetPoint()) < 0,
        ID .. " missing preview below settings")
    local scale = ui.body.GetEffectiveScale
    ui.body.GetEffectiveScale = function() return env.UIParent:GetEffectiveScale() * 1.2 end
    Resize(1250)
    ui.body.GetEffectiveScale = scale
    Check(math.abs(section:GetWidth() - (1250 - 2 * ui.builder.x)) < 1, ID .. " stale page after widening")
    Check(not ui.columns.stacked and ui.columns.previewX + ui.columns.preview <= 1250 - 2 * ui.builder.x - 24,
        ID .. " preview exceeds zoomed viewport")
    if ID == "actionbars" then
        Check(ui.selector.more and ui.head:GetHeight() == 56, "bar tabs wrap")
        for _, button in ipairs(ui.selector.buttons) do
            if button:IsShown() then Check(select(5, button:GetPoint()) == 0, "bar tab outside first row") end
        end
    end
end

if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    error(("%d failures (%d reveals)"):format(#failures, revealed))
end
print(("ok editor shell %s (%s): %d parts, %d reveals, %d search hits landed without a control"):format(ID, flavor,
    #Registry.Parts(), revealed, landed))
