-- Real-host HUD page on the editor shell (pattern v2, Pages/HUD/HUDPage.lua): every HUD tab of this
-- client attaches its registry's editor (Parts | Preview | Inspector, without the preview where it has none) and its reset;
-- only the selected tab shows; Basics hold at most 8 registry basics and never a preview-edited key; old
-- section ids and exact search open the right tab, part and group. Replaces the accordion Basics view
-- checks (BasicsView strip, section roles), which the inspector's Basics | All settings tabs took over.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env, M, world = mw.env, mw.M, mw.world
local methods = world.widgets.Methods
methods.SetTextHeight = function(self, value) self.textHeight = value end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
methods.SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end
-- Widgets the HUD tabs' previews draw with (the AFK model, the sample sliders, the custom-tab scroll list).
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
methods.ClearTextureSlice = function() end
methods.CreateMaskTexture = function(self) return self:CreateTexture() end
methods.AddMaskTexture = function(self, mask) self.testMask = mask end
methods.RemoveMaskTexture = function(self) self.testMask = nil end
methods.SetVertexOffset = function() end
methods.SetGradient = function(self, axis) self.gradientAxis = axis end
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
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

local function Walk(frame, visit, depth)
    depth = depth or 0
    if depth > 30 or not frame or not frame.GetChildren then return end
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit, depth + 1) end
end

local Page = P.HUDMenu
assert(M.SelectPage("suite_hud"))
mw:RunTimers(1000)
-- Lazy tabs (was the HUDWorkspace facade in suite_lazy_sections_contract): only the shown tab has a shell.
for id in pairs(assert(Page.ui, "the HUD page has no tabs").shells) do
    assert(id == Page.ui.selected, id .. " built its editor before it was shown")
end
local ui = assert(Page.ui, "the HUD page has no tabs")
local client = flavor == "Forever" and "forever" or "retail"
local tabs, listed = Page.Tabs(), {}
for _, tab in ipairs(tabs) do listed[tab] = true end
for _, tab in ipairs(P.HUDRegistryTabs) do
    assert((listed[tab] == true) == (not tab.client or tab.client == client), tab.id .. ": wrong tab availability")
end
local resetKeys = {}
for _, target in ipairs(Page.ResetTargets) do resetKeys[target.key] = true end

-- Every tab: its own editor, attached navigation, reset; only it shows.
for _, tab in ipairs(tabs) do
    Page.Choose(ui, tab.id)
    mw:RunTimers(200)
    local shell = assert(ui.shells[tab.id], tab.id .. " has no editor")
    assert(ui.selected == tab.id and ui.panels[tab.id]:IsShown(), tab.id .. " is not shown")
    for id, panel in pairs(ui.panels) do assert(id == tab.id or not panel:IsShown(), id .. " stays shown on " .. tab.id) end
    assert(shell.elementPanel and shell.inspector, tab.id .. " lacks the parts list or the inspector")
    assert((shell.preview ~= nil) == (tab.preview ~= false), tab.id .. " has the wrong preview column")
    assert(resetKeys["suite_hud:" .. tab.id], tab.id .. " has no reset")
    assert(P.EditorRegistry.Modules()[tab.registry].nav.ui == shell, tab.id .. ": navigation not attached")
end
-- HUD visibility is a tab of its own; the reputation bar is a part of the Character Panel tab.
assert(ui.shells.hudVisibility and P.EditorRegistry.Get("characterPanel").Part("reputationBar"),
    "HUD visibility or the reputation bar lost its place")

-- Basics: at most 8 registry basics per part, never a preview-edited (geometry) key.
for _, tab in ipairs(tabs) do
    local registry = P.EditorRegistry.Get(tab.registry)
    for _, part in ipairs(registry.Parts()) do
        local basics = 0
        for _, group in ipairs(part.groups) do
            for _, record in ipairs(group.records) do
                if record.basics then
                    basics = basics + 1
                    assert(not registry.PreviewEdited(record), tab.id .. " " .. part.key .. ": geometry key in Basics")
                end
            end
        end
        assert(basics <= 8, tab.id .. " " .. part.key .. " has " .. basics .. " Basics")
    end
end

-- An old section id on another tab opens that tab, its part and group (preview clicks and favourites).
Page.Choose(ui, "objectives")
local announcements = P.EditorRegistry.Modules().announcements
assert(announcements.nav.RevealSection("suite_hud_announcements_frame"), "the old banner frame section did not land")
local part = announcements.inspector.Part(ui.shells.announcements)
assert(ui.selected == "announcements" and part and part.key == "frame", "the banner frame section opened elsewhere")
-- Exact search on a setting of another tab: its tab, part and All settings.
local objectives = P.EditorRegistry.Modules().objectives
assert(objectives.nav.Reveal("scale"), "the tracker scale did not land")
local shell = ui.shells.objectives
assert(ui.selected == "objectives" and objectives.inspector.Part(shell).key == "tracker"
    and objectives.inspector.Tab(shell, objectives.inspector.Part(shell)) == "all", "the tracker scale opened elsewhere")
assert(objectives.nav.Reveal("illustratedGroupHeadings")
    and objectives.inspector.Part(shell).key == "groupHeadings", "tracker header art opened in the wrong editor")
-- Every tab searches in its own parts list (no search box in the page's top bar).
assert(ui.searchBar == nil and shell.elementPanel.find, "the shown tab's parts list has no search field")
Page.Choose(ui, "characterPanel")
assert(ui.shells.characterPanel.elementPanel.find, "the character panel's parts list has no search field")

-- Edit Mode's Settings of a HUD display that QoL owned (QoLOwners PAGES suite_hud) opens its HUD tab.
for _, id in ipairs({ "xpBar", "lootToastFilter", flavor == "Forever" and "flightTimer" or "skyriding" }) do
    Page.Choose(ui, "objectives")
    assert(P.Suite.Menu.FocusQualityOfLifeModule(id) and ui.selected == id, "Edit Mode settings of " .. id .. " missed its tab")
end

-- UX12 E40: displays move in MSUF Edit Mode (host toolbar); no tab keeps its own "Move in Edit Mode" action.
for _, id in ipairs({ "objectives", "announcements", "questProgress", "xpBar", "lootToastFilter",
    flavor == "Forever" and "flightTimer" or "skyriding" }) do
    for _, action in ipairs(Page.Actions(id)) do assert(action.key ~= "edit", id .. " still has its own Edit Mode action") end
end
-- The planner tab keeps one entry per planner area this client supports (was one button per planner card).
local plannerKeys = {}
for _, action in ipairs(Page.Actions("planningTools")) do plannerKeys[action.key] = true end
for _, spec in ipairs(P.PlannerSections) do
    local available = not spec.hidden and not (spec.retail and flavor == "Forever")
    local key = spec.key == "characters" and "openPlanner" or "planner." .. spec.key
    assert((plannerKeys[key] == true) == available, "planner action availability changed: " .. spec.key)
end
-- The page search finds the other tabs' settings (each hit opens its own tab).
Page.Choose(ui, "objectives")
local api = objectives.adapter.SearchApi()
local word = flavor == "Forever" and "rested" or "vigor"
local hits = api.Query(word).otherKinds
assert(#hits > 0 and hits[1].hudModule, "the page search does not find '" .. word .. "' on another tab")
local target = hits[1].hudModule
assert(api.Open(hits[1]) and ui.selected ~= "objectives" and target.nav.ui == ui.shells[ui.selected],
    "an other-tab hit did not open its tab")
-- Character Panel: one scope. The top-bar segment and the preview's mode follow each other.
local character = P.EditorRegistry.Modules().characterPanel
Page.Choose(ui, "characterPanel")
mw:RunTimers(200)
character.adapter.SetScope("inspect")
assert(P.EditorRegistry.Scope(character) == "inspect", "the Character Panel scope did not switch")
if ui.characterPreview then
    assert(ui.characterPreview.ChooseMode, "the Character Panel preview cannot follow the scope")
end
character.adapter.SetScope("own")

-- UX12 (HUD page review): E7, E8, E9, E10, E39 as the player meets them.
do
    local mods = P.EditorRegistry.Modules()
    -- E7: the quest sounds grey while "Quest progress sound" does not play them.
    local rules, sound = P.catalog.questProgress.rules, P.Get("questProgress", "sound")
    local function Open(key) return P.RuleEnabled("questProgress", rules[key], nil, nil, true) end
    P.Set("questProgress", "sound", 1)
    assert(not Open("objectiveTone") and not Open("progressTone"), "E7: the quest sounds stay editable while the sound is Off")
    P.Set("questProgress", "sound", 2)
    assert(Open("objectiveTone") and not Open("progressTone"), "E7: Completion only did not open just the completion sound")
    P.Set("questProgress", "sound", sound)
    -- E8: Minimum item quality names the game's qualities (inspector and Basics).
    env.ITEM_QUALITY2_DESC = "Uncommon"
    local loot = P.EditorRegistry.Get("lootToastFilter")
    local named = false
    for _, choice in ipairs(P.HUDLootLists.QualityChoices(P.catalog.lootToastFilter.rules.minQuality)) do
        named = named or choice.value == 2 and choice.text == "Uncommon"
    end
    assert(named and loot.Setting("minQuality").editor == "quality", "E8: item quality is still a bare number")
    -- E9: the style chip names the choice it picks (the Tracker's "Custom colors", not "Custom style").
    local look = P.catalog.objectives.look
    local savedLook = P.Get("objectives", look.key)
    P.Set("objectives", look.key, look.custom == 1 and 2 or 1)
    local chip
    for _, part in ipairs(P.EditorRegistry.Get("objectives").Parts()) do
        local actions = mods.objectives.adapter.Actions(part, P.EditorRegistry.Scope(mods.objectives))
        chip = chip or actions and actions[1]
    end
    P.Set("objectives", look.key, savedLook)
    local choice = P.catalog.objectives.rules[look.key].choices[look.custom]
    assert(chip and chip.label == "Use " .. choice, "E9: the style chip label is " .. tostring(chip and chip.label))
    -- E10: the tracked groups are parts of their own, not a checklist under the Tracker.
    for _, part in ipairs(P.EditorRegistry.Get("objectives").Parts()) do
        local parent = part.checklistParent
        assert(not (parent and parent.key == "tracker"), "E10: " .. part.key .. " is still a checklist item of the Tracker")
    end
    -- E39: the shadow rows stay listed and grey for Slug rendering (a hidden row read as a missing option).
    for _, id in ipairs({ "objectives", "announcements", "questProgress", flavor == "Forever" and "flightTimer" or "skyriding" }) do
        local record = P.EditorRegistry.Get(id).Setting("fontShadowOpacity")
        assert(record and record.showWhen == nil and record.requires, "E39: " .. id .. " hides its shadow opacity row")
    end
    -- Skyriding is a Retail tab, the flight route timer a Forever one (the other client keeps an empty module record).
    if flavor ~= "Forever" then
        local proxy = {}
        mods.skyriding.adapter.Proxy(proxy, { key = "gemScale" })
        assert(proxy.requiresChoice and proxy.requiresChoice.values[2], "E39: Vigor gem scale is not greyed for Bars")
    else
        local style = P.Get("flightTimer", "displayStyle")
        P.Set("flightTimer", "displayStyle", style == 2 and 1 or style)
        assert(mods.flightTimer.adapter.Blocker(nil, { key = "flightBar" }) == "displayStyle",
            "E39: the Timer bar does not say it needs the Bar display style")
        P.Set("flightTimer", "displayStyle", style)
    end
end

print("ok suite_hud_basics_view_contract " .. flavor)
