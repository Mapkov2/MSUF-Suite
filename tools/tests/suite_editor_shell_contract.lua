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
env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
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
env.C_GameRules = { IsGameRuleActive = function() return false end }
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
        env.C_SpecializationInfo.GetActiveSpecGroup = env.C_SpecializationInfo.GetActiveSpecGroup or function() return 1 end
        env.GetSpecializationInfoForClassID = env.GetSpecializationInfoForClassID or function(classID, index)
            return classID * 10 + index, "Spec " .. index, nil, 134400 end
    end,
    -- Every window is a scope tab; windows above the count keep their settings but have no tab.
    damageMeter = function() assert(P.SetMany("damageMeter", { windowCount = 5 })) end,
    -- The skin engine (load-on-demand in the game) with its real files.
    skinning = function()
        for _, name in ipairs({ "SetTextureSliceMargins", "SetTextureSliceMode", "SetSnapToPixelGrid", "SetTexelSnappingBias",
            "SetDataProvider" }) do
            methods[name] = methods[name] or function() end
        end
        env.MSUFSuiteSkinDB = {}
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
-- A page that hosts several modules (HUD tabs) attaches a module's editor when its navigation asks.
local ui = assert(Nav.ui or Nav.Ui(true), "the page did not attach the editor navigation")
local panel = assert(ui.elementPanel, "the editor has no parts list")
local inspector = assert(ui.inspector, "the editor has no inspector")
local model = panel.model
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
    local order, previous, choices, choose = state.order, state.beforePreview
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
        for index, expected in ipairs(orders) do
            M.Widgets.OpenDropdown = function(_, items, _, callback) choices, choose = items, callback end
            Click(button)
            M.Widgets.OpenDropdown = dropdown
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
                    if ui.canvas then assert(X(ui.previewToolbar) == 0 and X(ui.sizeBar or ui.tools) == 0) end
                end
                focus(nil)
                Tick(0)
                assert(X(panel) == cols.listX and X(inspector) == cols.inspectorX, "cancel lost the saved order")
                M.Widgets.IsDropdownOpen = isOpen
            end
            choose(row.value)
            choices, choose = nil, nil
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

Check(panel.globalRow ~= nil and panel.order[1] == panel.globalRow, "the global part is not pinned first")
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
        if part ~= global and not (listed and listed(part, scope) == false) then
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
if SHAPES[ID] then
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
for _, scope in ipairs(SCOPE_GROUPS[ID] and scopes or {}) do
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
do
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
    elseif switches > 0 and Check(chosen, "no part with a plain switch") then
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
    local shown, offered = { colors = 0, layer = 0 }, 0
    for _, scope in ipairs(scopes) do
        for _, part in ipairs(Registry.PartsFor(scope)) do
            Nav.SelectPart(part.key, { kind = scope, tab = "basics" })
            local owner = InspectorOwner(part)
            -- A size shortcut targets the current scope's preview field without adding a second editor.
            if part.row.previewLink then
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
            if offer.colors then offered = offered + 1 end
            for _, id in ipairs({ "colors", "layer", "outline" }) do
                local chip = chips[id]
                if chip then
                    local want = offer[id] ~= nil and offer[id] ~= false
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
    Check(shown.colors > 0 or offered == 0 and not P.catalog[ID].colorSections, "no part shows the Colors chip")
end

------------------------------------------------------------------ (f) geometry, (g) reveal
local function OpenAll(part)
    local state = AllSettings.State()
    state.open[part.key] = {}
    for _, group in ipairs(part.groups) do state.open[part.key][group.id] = true end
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
    local current = AllSettings.Current(ui)
    local row = current and current.rowByKey[target.key]
    local holder = inspector.allHolder
    local top = row and AllSettings.Offset(ui, row)
    local overlay = row and row.spec.overlay
    Check(row and (overlay or top and row.frame:IsVisible() and top >= (holder.offset or 0) - 0.5
        and top + math.min(row.height, holder.clip:GetHeight()) <= (holder.offset or 0) + holder.clip:GetHeight() + 0.5),
        scope .. " " .. target.key .. ": the row is not inside the inspector clip")
    if overlay then mod.overlay.Close() end
end

local revealed = 0
for _, scope in ipairs(scopes) do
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
        if row.suiteRuleKey then keywords[row.suiteRuleKey] = table.concat(row.keywords or {}, "\031") end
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
                Check(Search.Open(found), "the page search hit did not open " .. entry.key)
                local _, partKey = Nav.Current()
                local part = Registry.Part(entry.partKey)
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
    for _, entry in ipairs(entries) do parts[entry.partKey] = true end
    local partCount = 0
    for _ in pairs(parts) do partCount = partCount + 1 end
    -- adapter.SearchRows adds module action rows (flag editorAction; DataTexts: each bar's actions).
    local actionRows = 0
    for _, row in ipairs(rows) do if row.editorAction then actionRows = actionRows + 1 end end
    local sidebar = 0
    for _, entry in ipairs(entries) do
        if not mod.adapter.SidebarSearchable or mod.adapter.SidebarSearchable(entry.key) ~= false then
            sidebar = sidebar + 1
        else
            local found = false
            for _, item in ipairs(Search.Query(entry.label, entry.kindList[1]).settings) do
                if item.key == entry.key then found = true end
            end
            Check(found, "the page search lost instance setting " .. entry.key)
        end
    end
    Check(#rows - actionRows == sidebar + partCount,
        ("MSUF's search has %d rows for %d settings and %d parts"):format(#rows - actionRows, #entries, partCount))
end
-- Action bars: Keybind Mode lives in the top bar's "..." menu; MSUF's search finds it and lands on that
-- button (Menu/SearchActions.lua view.more) through MSUF's own exact-target route.
if ID == "actionbars" then
    -- Two ways to get to the one setting. Reusing the chip must follow the current bar.
    for _, scope in ipairs({ "bar1", "bar2" }) do
        for _, source in ipairs({ "actionBar", "visibility" }) do
            Nav.SelectPart(source, { kind = scope, tab = "basics" })
            local button = inspector.actionChips.emptySlots
            Check(not Registry.InPart(scope .. "ShowEmpty", Registry.Part(source)), "duplicate empty slots switch in " .. source)
            if Check(button and button:IsShown(), "no empty slots link in " .. source) then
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
local landed = dofile(root .. "/tools/tests/editor_shell_hooks.lua").Run({ mod = mod, ui = ui, Nav = Nav, Registry = Registry,
    Rows = Rows, Inspector = Inspector, AllSettings = AllSettings, P = P, mw = mw, Check = Check, Click = Click,
    SetScope = SetScope, RowOf = RowOf, scopes = scopes, global = global, OpenAll = OpenAll, resolvers = resolvers })

------------------------------------------------------------------ (i)-(iv) layout, exact fields, MSUF Colors
-- Columns at every menu width, the preview column's scroll, the exact fields under the preview
-- and the module's MSUF Colors section (editor_layout_checks.lua).
assert(loadfile(root .. "/tools/tests/editor_layout_checks.lua"))({ env = env, P = P, M = M, mw = mw, mod = mod, ui = ui,
    Check = Check, ID = ID, SetScope = SetScope })

------------------------------------------------------------------ (v) rows over frames
-- The parts list builds the rows that can show first and the rest over the next frames (element_list_queue_checks.lua).
assert(loadfile(root .. "/tools/tests/element_list_queue_checks.lua"))({ P = P, widgets = world.widgets, panel = panel,
    Check = Check, label = ID })

------------------------------------------------------------------ (vi) the view onto a picked part
-- On the pages whose preview zooms and pans (editor_view_checks.lua); then All settings' sections (editor_all_settings_checks.lua).
local ViewOf, viewKey = assert(loadfile(root .. "/tools/tests/editor_view_checks.lua"))({ P = P, ui = ui, mod = mod,
    panel = panel, Check = Check, ID = ID })
assert(loadfile(root .. "/tools/tests/editor_all_settings_checks.lua"))(env, P, mod, ui, Check, ID, OpenAll, scopes)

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
    -- The client fires OnShow down the shown copy's frames (from the one that differs from the other copy's).
    local function FireShown(frame)
        MenuWorld.FireScript(frame, "OnShow")
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsShown() then FireShown(child) end
        end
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
    Reopen("maximized")
    if Check(Nav.ui ~= ui, "fixture: maximize did not build its own copy of the editor") then
        views[2] = views[1] and ViewOf(Nav.ui)
        Check(not views[1] or views[2] ~= views[1], "fixture: the maximized copy shares the view of the first")
        Zooms(2, "Maximize")
        Reopen("normal")
        -- The fixture does not dispatch OnShow to the shown copy's frames; the client does.
        MenuWorld.FireScript(ui.body, "OnShow")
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
    end
    M.frame._msuf2WindowState = state
end

------------------------------------------------------------------ (viii) the Frame group's parts
-- Anchor, Visibility and Opacity: their order and the moved settings' old routes. The last check: the old route of a
-- section that no longer exists (objectives) makes MSUF's search build the page anew.
assert(loadfile(root .. "/tools/tests/editor_frame_parts_checks.lua"))({ P = P, M = M, mw = mw, mod = mod, ui = ui,
    Registry = Registry, Nav = Nav, Check = Check, SetScope = SetScope })

if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    error(("%d failures (%d reveals)"):format(#failures, revealed))
end
print(("ok editor shell %s (%s): %d parts, %d reveals, %d search hits landed without a control"):format(ID, flavor,
    #Registry.Parts(), revealed, landed))
