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
-- All HUD paints once per show (no picture twice), and its QualityOfLife pictures come after that paint: the open
-- itself loads nothing, the frames after it load the add-on, nothing loads while the tab does not show.
local Pictures, draws, qolLoads = P.HUDOverviewPictures, {}, 0
local draw, nativeLoad = Pictures.Draw, env.C_AddOns.LoadAddOn
Pictures.Draw = function(id, frame)
    draws[frame] = (draws[frame] or 0) + 1
    return draw(id, frame)
end
env.C_AddOns.LoadAddOn = function(addon, ...)
    if addon == "MSUF_Suite_QualityOfLife" then qolLoads = qolLoads + 1 end
    return nativeLoad(addon, ...)
end
local function OnePaint(when)
    local frames, twice = 0, 0
    for _, count in pairs(draws) do
        frames = frames + 1
        if count > 1 then twice = twice + 1 end
    end
    assert(frames > 0 and twice == 0, ("All HUD %s: %d of %d pictures painted twice"):format(when, twice, frames))
    draws = {}
end
-- The test world's unanchored frames measure 100: the tab gets a real size before it builds, and its shows and
-- hides run its OnShow and OnHide as the game's do.
local build = P.HUDOverview.Build
P.HUDOverview.Build = function(page, ui, panel, ...)
    panel:SetSize(1500, 700)
    MenuWorld.FireVisibilityScripts(panel)
    return build(page, ui, panel, ...)
end
assert(M.SelectPage("suite_hud"))
P.HUDOverview.Build = build
OnePaint("first open")
assert(qolLoads == 0, "the first open of All HUD loaded QualityOfLife before it painted")
Page.ui.panels.all:Hide()
M.frame:Hide()
mw:RunTimers(1000)
assert(qolLoads == 0, "QualityOfLife loaded after All HUD closed")
M.frame:Show()
assert(M.SelectPage("suite_hud"))
Page.ui.panels.all:Show()
OnePaint("show again")
mw:RunTimers(1000)
assert(qolLoads == 1, "the frames after the open did not load QualityOfLife: " .. qolLoads)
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

-- The first visit opens All HUD: a card with a switch for every other tab, no reset of its own.
assert(tabs[1].id == "all" and ui.selected == "all" and ui.shells.all and #ui.shells.all.cards == #tabs - 1,
    "All HUD is not the first tab or lacks a card")
for index, card in ipairs(ui.shells.all.cards) do
    assert(card.tab == tabs[index + 1] and card.switch and card.picture.cover, card.tab.id .. ": card without switch or picture")
end
do
    local drawing = ui.shells.all.cardOf.afkScreen.picture.content.overviewDrawing
    local away = drawing.away
    local _, _, _, x = away:GetPoint(1)
    assert(away:GetText() == "AWAY FROM KEYBOARD" and away.wordWrap and away:GetWidth() > 0
        and x + away:GetWidth() <= drawing:GetWidth(), "AFK message must wrap inside its picture")
end
assert(not resetKeys["suite_hud:all"], "All HUD has a reset of its own")
do
    -- Before any tab has its editor, an old section id (search, favourite) still lands on its tab.
    local resolve = assert(P.HM.GetMissingSectionResolver(ui.ctx.entry), "All HUD has no section resolver")
    assert(resolve("suite_hud_announcements_module") and ui.selected == "announcements",
        "an old section id did not leave All HUD for its tab")
    draws = {}
    Page.Choose(ui, "all")
    OnePaint("return")
    local overview = ui.shells.all
    overview.body:SetSize(1500, 700)
    overview:Layout()
    -- A card switch writes its display's own enabled; the screen hides a display that is off.
    assert(overview.animate and overview.snap, "All HUD lacks Animate or Snap")
    local label = P.HM.GetControlLabel(overview.animate)
    local original = label.GetUnboundedStringWidth
    label.GetUnboundedStringWidth = function() return 96 end
    MenuWorld.FireScript(overview.snap, "OnShow")
    assert(overview.animate:GetWidth() >= 120, "All HUD clips the translated Animate label")
    label.GetUnboundedStringWidth = original
    MenuWorld.FireScript(overview.snap, "OnShow")
    local snap = P.PreviewSnap.Enabled()
    overview.snap:GetScript("OnClick")(overview.snap)
    assert(P.PreviewSnap.Enabled() ~= snap, "HUD Snap ignored the shared setting")
    overview.snap:GetScript("OnClick")(overview.snap)
    local card = overview.cards[1]
    local id, slot = card.tab.registry, nil
    for _, entry in ipairs(overview.slots) do slot = slot or entry.tab == card.tab and entry end
    local before = P.Get(id, "enabled") == true
    local single, step = P.SetSingle
    P.SetSingle = function(module, key, value, label)
        step = label
        return single(module, key, value, label)
    end
    card.switch:GetScript("OnClick")(card.switch)
    P.SetSingle = single
    assert(step == P.SwitchStepLabel(card.tab.label, not before, "HUD"), "overview switch lacks its HUD step")
    assert((P.Get(id, "enabled") == true) == not before, id .. ": the card switch did not write enabled")
    overview:Refresh()
    assert(not slot or slot:IsShown() == not before, id .. ": the screen does not follow the switch")
    card.switch:GetScript("OnClick")(card.switch)
    overview:Refresh()
    assert((P.Get(id, "enabled") == true) == before and (not slot or slot:IsShown() == before), id .. ": the switch back failed")
    -- The Layout button's preview-first orders put the screen before the cards (hosts with the Core 8 orders).
    local view = M.GetPersistentMenuStateTable("editorView")
    local saved = view.order
    for _, order in ipairs({ "right", "center", "previewPartsSettings", "previewSettingsParts" }) do
        view.order = order
        overview:Layout()
        local cardsX, stageX = select(4, overview.cardsFrame:GetPoint(1)), select(4, overview.stage:GetPoint(1))
        local first = order == "previewPartsSettings" or order == "previewSettingsParts"
        assert(overview.columns.order == nil or overview.columns.order == order and (stageX < cardsX) == first,
            "All HUD ignores the order " .. order)
    end
    view.order = saved
    overview:Layout()
    -- A sample the display hides (a Loot notice filter that lets no sample through) leaves no picture and no place.
    local loot = overview.slotOf.lootToastFilter
    if loot then
        local fake
        P.S.DrawLootToastFilterPreview = function(parent)
            fake = fake or env.CreateFrame("Frame", nil, parent)
            fake:SetSize(300, 60)
            fake:Hide()
            return fake
        end
        local enabled = P.Get("lootToastFilter", "enabled") == true
        P.Set("lootToastFilter", "enabled", true)
        overview:Refresh()
        assert(not loot:IsShown() and not loot.tag:IsShown(), "a hidden Loot notice sample leaves its place on the screen")
        assert(Pictures.Draw("lootToastFilter", env.CreateFrame("Frame")) == nil, "a hidden Loot notice sample gives a picture")
        P.Set("lootToastFilter", "enabled", enabled)
        P.S.DrawLootToastFilterPreview = nil
        overview:Refresh()
    end
    -- The screen's zoom tools: + spreads the screen from its centre, Fit brings it back.
    local fitScale = overview.screenScale
    local quest, tracker = overview.slotOf.questProgress, overview.slotOf.objectives
    if quest:IsShown() and tracker:IsShown() then
        assert(select(4, quest:GetPoint()) + quest:GetWidth() / 2 <= select(4, tracker:GetPoint()) - tracker:GetWidth() / 2,
            "tracker covers quest progress")
    end
    overview.zoomBar.actions.zoomIn:GetScript("OnClick")(overview.zoomBar.actions.zoomIn)
    assert(overview.screenScale > fitScale and overview.screenRatio > 1, "the screen's + did not zoom in")
    overview.zoomBar.actions.zoomFit:GetScript("OnClick")(overview.zoomBar.actions.zoomFit)
    assert(overview.screenScale == fitScale and overview.screenRatio == 1, "the screen's Fit did not return")
    overview.body:SetSize(762, 700)
    overview.stage:SetHeight(700)
    overview:Layout()
    local bar = overview.zoomBar
    local _, _, _, _, y = bar.actions.zoomFit:GetPoint()
    assert(bar.rowHeight == 2 * P.PreviewToolbar.ROW + P.PreviewToolbar.ROW_GAP and y < -20,
        "narrow HUD zoom controls did not move together below the hint")
    for _, height in ipairs({ 700, 250 }) do
        overview.stage:SetHeight(height)
        overview:Refresh()
        for _, sample in ipairs(overview.slots) do
            if sample:IsShown() then
                local _, _, _, x, y = sample:GetPoint()
                local half = math.max(sample:GetWidth(), sample.tag:GetWidth()) / 2
                assert(-y >= bar.rowHeight + P.PreviewToolbar.INSET + 26 and -y + sample:GetHeight() <= height,
                    sample.tab.id .. " overlaps the zoom controls or leaves the screen")
                assert(x >= half and x + half <= overview.stage:GetWidth(), sample.tab.id .. " clips at the side")
            end
        end
    end
    local savedEnabled = {}
    for _, sample in ipairs(overview.slots) do
        local key = sample.tab.registry
        savedEnabled[key] = P.Get(key, "enabled") == true
        P.Set(key, "enabled", key == "announcements")
    end
    local banner, progress = overview.slotOf.announcements, overview.slotOf.questProgress
    overview.stage:SetSize(300, 700)
    bar.actions.zoomOne:GetScript("OnClick")(bar.actions.zoomOne)
    local top = -select(5, banner:GetPoint())
    assert(banner:IsShown() and top >= 26 and top + banner:GetHeight() <= 700, "1:1 lost the banner")
    bar.actions.zoomFit:GetScript("OnClick")(bar.actions.zoomFit)
    -- At Fit the last occupied row must give the controls their second row, even without a stage resize.
    local snapLabel = P.HM.GetControlLabel(overview.snap)
    local snapMeasure = snapLabel.GetUnboundedStringWidth
    local metric = 40
    snapLabel.GetUnboundedStringWidth = function() return metric end
    label.GetUnboundedStringWidth = function() return metric end
    overview.stage:SetSize(200, 446)
    MenuWorld.FireScript(overview.snap, "OnShow")
    overview:Refresh()
    local function Bottom() return -select(5, banner:GetPoint()) + banner:GetHeight() end
    local bottom = Bottom()
    assert(banner:IsShown() and select(3, overview.animate:GetPoint()) == "LEFT")
    metric = 90
    MenuWorld.FireScript(overview.snap, "OnShow")
    assert(select(3, overview.animate:GetPoint()) == "TOPRIGHT")
    local toolTop = 446 - 8 - overview.snap:GetHeight() - 4 - overview.animate:GetHeight()
    assert(Bottom() < bottom and Bottom() <= toolTop, "HUD last row did not make room for stacked Animate")
    metric = 40
    MenuWorld.FireScript(overview.snap, "OnShow")
    assert(math.abs(Bottom() - bottom) < .001 and select(3, overview.animate:GetPoint()) == "LEFT")
    label.GetUnboundedStringWidth, snapLabel.GetUnboundedStringWidth = original, snapMeasure
    MenuWorld.FireScript(overview.snap, "OnShow")
    overview.stage:SetSize(864, 464)
    P.Set("questProgress", "enabled", true)
    overview:Refresh()
    assert(progress:IsShown() and -select(5, progress:GetPoint()) - 26 >= -select(5, banner:GetPoint()) + banner:GetHeight(),
        "Quest progress label covers Announcements")
    for _, height in ipairs({ 464, 300 }) do
        overview.stage:SetHeight(height)
        for _, scale in ipairs({ .5, .25 }) do
            overview.zoom.Set(scale)
            local labelTop = -select(5, progress:GetPoint()) - progress.tag:GetHeight() - 6
            assert(overview.screenScale == scale and labelTop + .001 >= -select(5, banner:GetPoint()) + banner:GetHeight(),
                "Quest progress label covers Announcements at " .. scale * 100 .. "%, height " .. height)
        end
    end
    overview.stage:SetHeight(464)
    overview.zoom.Reset()
    for key, enabled in pairs(savedEnabled) do P.Set(key, "enabled", enabled) end
    -- A click on a picture opens its tab.
    card.picture.cover:GetScript("OnClick")(card.picture.cover)
    assert(ui.selected == card.tab.id, "a picture click did not open " .. card.tab.id)
end
table.remove(tabs, 1)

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
do
    local tracker = ui.hudPreviews.objectives.preview
    local saved = { showQuestLogCount = P.Get("objectives", "showQuestLogCount"), showHeader = P.Get("objectives", "showHeader") }
    P.HUDPreview.SetMode(tracker, "quests")
    assert(P.SetMany("objectives", { showHeader = true, showQuestLogCount = false }))
    tracker:Paint()
    local tracked = tracker.labels[2]:GetText()
    assert(tonumber(tracked) and P.Set("objectives", "showQuestLogCount", true))
    tracker:Paint()
    assert(tracker.labels[2]:GetText():match("^%d+/%d+$"), "quest log usage preview still shows the tracked count")
    assert(P.Set("objectives", "showQuestLogCount", false))
    tracker:Paint()
    assert(tracker.labels[2]:GetText() == tracked)
    assert(P.SetMany("objectives", saved))
end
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
local characterLooks = assert(ui.shells.characterPanel.characterLooks, "character presets were not attached")

-- Edit Mode's Settings of a HUD display that QoL owned (QoLOwners PAGES suite_hud) opens its HUD tab.
for _, id in ipairs({ "xpBar", "lootToastFilter", flavor == "Forever" and "flightTimer" or "skyriding" }) do
    Page.Choose(ui, "objectives")
    assert(P.Suite.Menu.FocusQualityOfLifeModule(id) and ui.selected == id, "Edit Mode settings of " .. id .. " missed its tab")
end

Page.Choose(ui, "objectives")
assert(P.Suite.Menu.FocusOwnedTool("reputationBar") and ui.selected == "characterPanel"
    and P.EditorRegistry.Modules().characterPanel.inspector.Part(ui.shells.characterPanel).key == "reputationBar",
    "Edit Mode missed the reputation bar on the Character tab")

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
assert(ui.shells.characterPanel.characterLooks == characterLooks, "returning to Character rebuilt the presets")
character.adapter.SetScope("inspect")
assert(P.EditorRegistry.Scope(character) == "inspect", "the Character Panel scope did not switch")
if ui.characterPreview then
    assert(ui.characterPreview.ChooseMode, "the Character Panel preview cannot follow the scope")
end
character.adapter.SetScope("own")
-- The key bindings belong to the own character: the Inspect tab closes them.
assert(character.nav.Reveal("characterBindingSlot1", { quiet = true }) and character.overlay.IsOpen(), "the key bindings did not open")
character.adapter.SetScope("inspect")
assert(not character.overlay.IsOpen(), "the own key bindings stayed open on the Inspect tab")
character.adapter.SetScope("own")
-- "Show me": a chip below the sample shows its example (view only) and marks itself.
Page.Choose(ui, "announcements")
mw:RunTimers(200)
local sample = ui.hudPreviews.announcements.preview
local chips = assert(sample.chipRows and sample.chipRows.announcements, "the banner sample has no Show me chips")
local level
for _, button in ipairs(chips.buttons) do level = level or button.value == "achievement" and button end
level:GetScript("OnClick")(level)
assert(P.HUDPreview.Mode("announcements") == "achievement" and level:GetAlpha() == 1, "the Achievement chip did not show its sample")
P.HUDPreview.SetMode(sample, "zone")
do
    local saved = {}
    local choices = { enabled = true, zone = true, hideNewAreaSubtitle = true, quests = false,
        achievements = false, level = false, scenario = false, eventToasts = false }
    for key in pairs(choices) do saved[key] = P.Get("announcements", key) end
    assert(P.SetMany("announcements", choices))
    sample:Paint()
    assert(sample.bannerArt.subtitle:GetText() == "Isle of Dorn" and sample.texts.subtitle:IsShown(),
        "hiding the New Area fallback hid the named zone subtitle")
    assert(announcements.nav.Reveal("subtitleSize") and sample.geo.selected == "subtitle", "lost named subtitle handles")
    local title, subtitle = sample.texts.title, sample.texts.subtitle
    sample.handles:Select(subtitle)
    assert(sample.handles:Toggle(title), "banner group could not be selected")
    sample.handles.opts.tip(title, false)
    local edges = subtitle._suitePreviewSelectionEdges
    assert(edges and edges.shown and edges.thickness == 2, "group member lost its selection outline")
    sample.handles:Ungroup()
    sample.handles.opts.tip(subtitle, true)
    assert(edges.shown and edges.thickness == 1, "plain hover does not use a thin outline")
    sample.handles.opts.tip(subtitle, false)
    assert(P.SetMany("announcements", saved))
end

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
    assert(chip and chip.inMore, "the tracker style action must use More")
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

-- The HUD Shape row stays editable with the Objectives tracker off: the other HUD modules draw that shape too.
do
    local on, rules = P.Get("objectives", "enabled"), P.catalog.objectives.rules
    P.Set("objectives", "enabled", false)
    assert(P.RuleEnabled("objectives", rules.uiShape) and not P.RuleEnabled("objectives", rules.backgroundColor),
        "the HUD Shape row greys out while the Objectives tracker is off")
    P.Set("objectives", "enabled", on)
end

-- The normal and maximized layouts retain their own tabs.
do
    local normal = Page.ui
    local function Resize(state)
        M.frame._msuf2WindowState = state
        M._msuf2LayoutVersion = (M._msuf2LayoutVersion or 0) + 1
        M.SetActivePageHeader(nil)
        M.activeKey = nil
        assert(M.SelectPage("suite_hud"))
    end
    Page.Choose(normal, "objectives")
    Resize("maximized")
    assert(Page.ui ~= normal)
    Page.Choose(Page.ui, "announcements")
    Resize(nil)
    assert(normal.ctx.entry == M.cache.suite_hud)
    if Page.ui ~= normal then
        MenuWorld.FireVisibilityScripts(normal.body)
        normal.body:Hide()
        normal.body:Show()
    end
    local provider = assert(M.PageResetProviders.suite_hud)
    local fixed = provider.resolveConfirmKey("suite_hud")
    assert(Page.ui == normal and fixed == "suite_hud:objectives", "Reset page targets the hidden maximized tab")
    Page.Choose(normal, "all")
    assert(not provider.canReset("suite_hud") and provider.resolveConfirmKey(fixed) == fixed,
        "All HUD acquired a reset or changed a pending confirmation")
end

print("ok suite_hud_basics_view_contract " .. flavor)
