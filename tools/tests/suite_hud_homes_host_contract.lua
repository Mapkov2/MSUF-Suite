-- Real-host contract of the HUD tabs' homes (Menu/EditorHomes.lua; Experience bar, Skyriding,
-- Loot notice, Fade out, Planner, Character, Flight timer, Quest tracker, Announcements, Quest progress): the shared homes check (tools/tests/suite_homes_support.lua)
-- holds on every scope and font variant of this client, red when a rule is removed or an unknown setting is named;
-- the list is one row per home in the data's order; every row opens its home whole, titled with its label; every
-- placed setting is revealed on a visible row inside its home's column; every picture tile writes all its values.
-- usage: lua suite_hud_homes_host_contract.lua <root> <flavor> <host>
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
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
-- The AFK screen keeps the plain list: its one row is its switch (no home would hold a setting).
local IDS = { "xpBar", flavor == "Forever" and "flightTimer" or "skyriding", "lootToastFilter", "hudVisibility",
    "planningTools", "characterPanel", "objectives", "announcements", "questProgress" }
for _, id in ipairs(IDS) do Suite.Suite.Config(id).enabled = true end
Suite.Suite.Config("afkScreen").enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

if flavor == "Forever" then
    local mod = assert(P.EditorShell.Module("flightTimer"))
    local homes = {
        background = "backgroundColor backgroundTexture backgroundOpacity borderSize borderOpacity borderColor",
        text = "font timerFontSize textColor timerColor secondaryTextColor classColor fontOutline fontRendering",
        bar = "barColor journeyBarColor barOpacity barTexture trackColor trackTexture trackOpacity barSpark sparkColor",
    }
    for home, keys in pairs(homes) do
        for key in keys:gmatch("%S+") do
            assert(P.catalog.flightTimer.rules[key], "missing flight timer setting " .. key)
            local section, destination = P.EditorHomes.Of(mod).Place(mod.registry.PartOf(key), key)
            assert(section and destination.key == home, "misplaced flight timer setting " .. key)
        end
    end
end

-- This host loads only the editor. Supply the regions the XP renderer gives its text handles.
function P.S.DrawExperienceBarPreview(stage, config)
    if not stage.suiteXPPreview then
        local host = env.CreateFrame("Frame", nil, stage)
        local view = { host = host, segments = {}, edges = {} }
        for _, spec in ipairs(P.Suite.ExperienceBarLayout.Texts) do
            view[spec.region] = host:CreateFontString()
        end
        stage.suiteXPPreview = view
    end
    local host = stage.suiteXPPreview.host
    host:SetSize(config.width, config.height)
    return host, config.width, config.height
end

local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end
local Support = dofile(root .. "/tools/tests/suite_homes_support.lua")
Check(not assert(P.EditorShell.Module("afkScreen"), "no editor module afkScreen").spec.homes, "afkScreen: homes for its switch only")
for _, id in ipairs(IDS) do
    local mod = assert(P.EditorShell.Module(id), "no editor module " .. id)
    -- The HUD page's Register sets spec.homes from P.<Id>HomesData (HUD-SEAM.md); xpBar and characterPanel name theirs.
    local data = id == "xpBar" and P.XPBarHomesData or P[id:sub(1, 1):upper() .. id:sub(2) .. "HomesData"]
    Check(mod.spec.homes and mod.spec.homes() == data, id .. ": the registry does not name its homes data")
    for _, message in ipairs(Support.Check(P, id)) do Check(false, id .. ": " .. message) end
end

-- The check itself goes red: a rule removed, an unknown setting named; green again after.
do
    local rules = P.XPBarHomesData.rules.whole
    local track = rules.Track
    rules.Track = nil
    Support.Reset(P, "xpBar")
    local missing = table.concat(Support.Check(P, "xpBar"), "\n")
    rules.Track = track .. " noSuchSetting"
    Support.Reset(P, "xpBar")
    local unknown = table.concat(Support.Check(P, "xpBar"), "\n")
    rules.Track = track
    Support.Reset(P, "xpBar")
    Check(missing:find("track", 1, true) ~= nil, "removing the Track rule left the check green")
    Check(unknown:find("noSuchSetting", 1, true) ~= nil, "an unknown setting in the rules left the check green")
    Check(#Support.Check(P, "xpBar") == 0, "the check did not return to green")
    Support.Reset(P, "xpBar")
end

-- The Background row's switch is the border's numeric thickness: off writes 0, on brings the thickness back (never a
-- boolean).
do
    local mod = P.EditorShell.Module("xpBar")
    local part, scope = mod.registry.Part("outline"), mod.registry.Scopes()[1]
    P.Set("xpBar", "borderSize", 2)
    mod.rows.SetPresence(part, scope, false)
    Check(P.Get("xpBar", "borderSize") == 0, "the Background switch did not turn the border off: " .. tostring(P.Get("xpBar", "borderSize")))
    mod.rows.SetPresence(part, scope, true)
    Check(P.Get("xpBar", "borderSize") == 2, "the Background switch did not bring the border back: " .. tostring(P.Get("xpBar", "borderSize")))
    local pet = assert(mod.registry.Part("petXP"), "HUD experience bar has no pet XP switch")
    Check(P.Get("xpBar", "showPetXP") == false, "pet XP must be opt-in")
    local track = P.Get("xpBar", "track")
    mod.rows.SetPresence(pet, scope, true)
    Check(P.Get("xpBar", "showPetXP") == true and P.Get("xpBar", "track") == track, "pet XP replaced the player track")
    mod.rows.SetPresence(pet, scope, false)
end

local function Descends(frame, ancestor)
    while frame do
        if frame == ancestor then return true end
        frame = frame:GetParent()
    end
    return false
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
local function CheckHit(id, button, key, home)
    if not Check(button and button:IsVisible(), id .. ": missing preview target for " .. key) then return end
    local mod = P.EditorShell.Module(id)
    Click(button)
    local _, destination = P.EditorHomes.Of(mod).Place(mod.registry.PartOf(key), key)
    local panel = mod.allSettings.Current(mod.nav.ui)
    Check(destination.key == home and panel.part.home == destination, id .. ": click missed " .. home .. " for " .. key)
    return panel
end
local hoverTabs = 0

-- One tab: list rows, homes open whole, every placed setting revealed, tiles write their values.
local function CheckTab(id)
    local mod = P.EditorShell.Module(id)
    local Registry, Nav, AllSettings, Inspector, homes = mod.registry, mod.nav, mod.allSettings, mod.inspector, P.EditorHomes.Of(mod)
    if not (P.HUDMenu and P.HUDMenu.ui) then
        assert(M.SelectPage(mod.page), id .. ": the page did not open")
        mw:RunTimers(1000)
    end
    P.HUDMenu.Choose(P.HUDMenu.ui, id)
    mw:RunTimers(1000)
    local ui = assert(Nav.ui or Nav.Ui(true), id .. ": no navigation")
    local panel, inspector = ui.elementPanel, ui.inspector
    if id == "objectives" or id == "xpBar" or id == "announcements" then
        local actions = P.HUDMenu.ui.activeActions.topActions
        Check(actions.more and not actions.resetSession and not actions["planner.raid"], id .. ": missing More or loose action")
    end
    ui.body:SetSize(1500, 700)
    if ui.Layout then ui:Layout() end
    if id == "announcements" then
        local preview = P.HUDMenu.ui.hudPreviews[id].preview
        ui.previewColumn:SetHeight(680)
        preview:Layout(360)
        Check(preview.canvasHeight > 450 and preview.height <= 680, "banner preview did not fill its column")
        Check(preview.hint and preview.hint:GetText() == "Click a part to change it", "missing banner editing hint")
        Check(preview.geo.values:BoxFor("scale") and preview.resetPlace, "banner size or reset missing")
        local focus = P.PreviewToolbar.FocusPart
        local target
        P.PreviewToolbar.FocusPart = function(_, key) target = key end
        P.HUDPreview.Tools.Focus(preview, "artwork")
        P.PreviewToolbar.FocusPart = focus
        Check(target == nil and preview.scale <= preview.fit, "artwork zooms to a single accent")
        local chips = preview.chipRows[id]
        Check(chips:GetWidth() * chips:GetScale() <= 344, "banner samples leave the narrow canvas")
    end
    inspector:ClearAllPoints()
    inspector:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
    inspector:SetSize(Inspector.WIDTH, 760)
    inspector.allHolder:SetSize(Inspector.WIDTH - 2, 636)
    inspector.allHolder.clip:SetSize(Inspector.WIDTH - 2, 636)
    inspector.clip:SetSize(Inspector.WIDTH - 2, 636)
    inspector:Show()
    Inspector.Refresh(ui, true)
    if id == "announcements" then
        local preview = P.HUDMenu.ui.hudPreviews[id].preview
        local art = CheckHit(id, preview.geo.buttons.artwork, "artAccentColor", "artwork")
        Check(art and art.groups["How it looks"].open, "the artwork accent section stayed closed")
        CheckHit(id, preview.geo.buttons.banner, "surfaceDirection", "banner")
    end
    if id == "xpBar" then
        local bar = P.HUDMenu.ui.indicatorPreviews.xpBar
        Check(bar.geo.selected == "displayStyle" and bar.geo.values:BoxFor("width") and bar.geo.values:BoxFor("height"),
            "XP opens without whole bar size fields")
        Check(bar.geo.values.columns(640) == 4, "XP strip wraps Height")
        local colors = AllSettings.Current(ui).groups.Colors.registry.dotColors
        Check(colors and colors.keys[1] == "customText", "XP text color is outside the three-dot picker")
        Check(bar.resetSize and bar.resetSize:IsShown(), "missing Reset size button")
        if bar.resetSize then
            local saved, keys = P.ResetRules
            P.ResetRules = function(module, _, _, list) if module == id then keys = list end end
            bar.resetSize:GetScript("OnClick")(bar.resetSize)
            P.ResetRules = saved
            Check(keys and table.concat(keys, ",") == "width,height", "size reset touches other settings")
        end
    end
    -- A part row under the pointer marks its element with the preview's own hover outline; leaving clears it.
    local hud = P.HUDMenu.ui
    local shared, indicator = hud.hudPreviews and hud.hudPreviews[id], hud.indicatorPreviews and hud.indicatorPreviews[id]
    local feature = hud.featurePreviews and hud.featurePreviews[id]
    local geo = shared and shared.preview.geo or indicator and indicator.geo
    local targets = geo and geo.buttons or feature and feature.targets or {}
    local selected = geo and geo.buttons[geo.selected or ""] or feature and feature.handles:Selected()
    local hovered, hoveredPart
    for key, button in pairs(targets) do
        local part = geo and button.entry and button.entry.part or not geo and key
        if not hovered and button ~= selected and button:IsVisible() and part and Registry.Part(part) then
            hovered, hoveredPart = button, part
        end
    end
    local function Marked()
        for _, button in pairs(targets) do
            local edges = button ~= selected and button._suitePreviewSelectionEdges
            if edges and edges.shown then return button end
        end
    end
    -- This world draws no Skyriding, Flight timer or Loot notice sample (their runtime is not loaded): no target.
    if id ~= "characterPanel" and next(targets) and Check(hovered, id .. ": no preview element to hover") then
        hoverTabs = hoverTabs + 1
        mod.adapter.Hover(ui, hoveredPart, true)
        local edges = hovered._suitePreviewSelectionEdges
        Check(edges and edges.shown, id .. ": hovering " .. hoveredPart .. " did not mark its element")
        mod.adapter.Hover(ui, hoveredPart, false)
        Check(Marked() == nil, id .. ": the hover mark stayed after leaving " .. hoveredPart)
        mod.adapter.Hover(ui, "noSuchPart", true)
        Check(Marked() == nil, id .. ": an unknown part marked an element")
    end
    local scope = Registry.Scopes()[1]
    P.ElementList.BuildRest(panel)
    P.ElementList.Layout(panel)
    local want, got = {}, {}
    -- The grouped lists show Content before Text and put the Forever optimizer under Progress.
    local sections
    if id == "objectives" then
        sections = { "tracker shown heading", flavor == "Forever" and "tracks order items raid"
            or "tracks order items mythic raid", "titles objectives" }
    elseif id == "xpBar" then
        sections = { "whole whenShown bar petXP background", flavor == "Forever" and "level xp percent questXP"
            or "level xp percent", "session rate eta levelTime" }
    end
    if sections then
        local byKey = {}
        for _, home in ipairs(homes.List()) do byKey[home.key] = home end
        for index, keys in ipairs(sections) do
            for key in keys:gmatch("%S+") do
                local home = assert(byKey[key], id .. ": missing home " .. key)
                local row = panel.order[#want + 1]
                Check(row and row.def.home == home and row.def.group == "section" .. index,
                    id .. ": wrong section or position for " .. key)
                want[#want + 1] = home.label
            end
        end
        Check(#want == #homes.List(), id .. ": unaccounted homes")
    else
        for _, home in ipairs(homes.List()) do want[#want + 1] = home.label end
    end
    for _, row in ipairs(panel.order) do
        got[#got + 1] = row.label
        panel.model.Inspect(ui, row.def, true)
        local shown = AllSettings.Current(ui)
        Check(shown and shown.part.home == row.def.home, id .. ": the row " .. tostring(row.label) .. " does not open its home")
        Check(inspector.crumbLabel == row.label, id .. ": the column of " .. tostring(row.label) .. " is titled " .. tostring(inspector.crumbLabel))
    end
    Check(table.concat(got, "|") == table.concat(want, "|"), id .. ": list rows " .. table.concat(got, "|"))
    if id == "objectives" then
        Check(panel.model.Title() == "Quest tracker", "wrong tracker list and search title")
        local part = Registry.Part("readyGroup")
        Nav.SelectPart(part.key)
        local tile = assert(AllSettings.Tile(ui, part))
        Check(tile.strip and tile.tick:GetPoint(1) == "TOPRIGHT" and tile.tick:GetWidth() == tile.tick:GetHeight()
            and P.HM.GetControlLabel(tile):GetPoint(1) == "TOPLEFT", "tracker needs a strip and tick above the name")
        local tracks = AllSettings.Current(ui)
        Check(tracks.groups.Quests and tracks.groups["Show quest level"].registry.switchKey == "showQuestLevel"
            and tracks.groups["Symbols for the quest type"] and tracks.groups["Grouped by zone"].registry.switchKey == "groupQuestsByZone"
            and tracks.groups["Dungeon quests only in dungeons"].registry.switchKey == "dungeonQuestsOnly",
            "quest settings missing below categories")
        local before, top = P.Get(id, "groupReadyQuests"), inspector.contentTop
        local many, step = P.SetMany
        P.SetMany = function(module, values, label)
            step = label
            return many(module, values, label)
        end
        mod.rows.SetPresence(part, scope, not before)
        P.SetMany = many
        Check(step and step:find("Quest tracker, Ready to turn in: ", 1, true), "tracker step missing its tab")
        Inspector.Refresh(ui, true)
        Check(top == inspector.contentTop, "the track grid moved when Ready to turn in changed")
        mod.rows.SetPresence(part, scope, before)
        local sample = P.HUDMenu.ui.hudPreviews[id].preview
        P.HUDPreview.Tools.Show(sample, "readyGroup")
        Check(sample.bounds.quests and sample.bounds.questTitle and sample.bounds.objective, "What it tracks lost the quest rows")
        Check(sample.geo.values:BoxFor("width") and sample.geo.values:BoxFor("x") and sample.geo.values:BoxFor("y")
            and sample.resetPlace, "tracker placement fields missing")
        sample:Layout(260)
        Check(sample.chipRows[id]:GetWidth() <= 244 and sample.canvasHeight >= 300, "small HUD sample or chip overflow")
        local saved, values = {}, { showHeader = true, headerBorderSize = 2, groupReadyQuests = true,
            showWorldQuests = true, groupHeaderOpacity = 72 }
        for key in pairs(values) do saved[key] = P.Get(id, key) end
        assert(P.SetMany(id, values))
        sample:Layout(410)
        local buttons, rect = sample.geo.buttons, sample.bounds.heading
        Check(rect and rect[1] == 0 and rect[2] == 0 and rect[3] == sample.config.width
            and rect[4] <= -33, "tracker heading misses its frame")
        CheckHit(id, buttons.heading, "headerDirection", "heading")
        for _, name in ipairs({ "groupHeadingReady", "groupHeading", "groupHeadingWorld" }) do
            local panel = CheckHit(id, buttons[name], "groupHeaderDirection", "order")
            if panel then
                Check(panel.groups.Background.open and sample.geo.selected == name, "wrong heading selected: " .. name)
            end
        end
        for _, key in ipairs({ "complete", "world" }) do
            Click(buttons[key])
            Check(AllSettings.Current(ui).part.home.key == "tracks", "heading stole the " .. key .. " content selection")
        end
        assert(P.SetMany(id, saved))
    elseif id == "xpBar" then
        for _, name in ipairs({ "displayStyle", "customBorder" }) do
            local note = Registry.AppliesTo(name, scope)
            Check(note and not note:find(" more", 1, true) and #note <= 80, "XP footer omits parts for " .. name)
        end
    end
    local shadow = Registry.Setting("fontShadowOpacity")
    local savedShadow
    if shadow and shadow.showWhen then
        savedShadow = { fontRendering = P.Get(id, "fontRendering"), fontShadow = P.Get(id, "fontShadow") }
        for _, rendering in ipairs({ 1, 3 }) do
            assert(P.SetMany(id, { fontRendering = rendering, fontShadow = false }))
            for _, key in ipairs({ "fontShadowOpacity", "fontShadowDistance" }) do
                assert(Nav.Reveal(key, { kind = scope, quiet = true }))
                local panel = AllSettings.Current(ui)
                local blocker = rendering == 3 and "fontRendering" or "fontShadow"
                local target = panel and panel.rowByKey[blocker]
                Check(target and target.frame:IsVisible(), id .. " " .. key .. " did not reveal " .. blocker)
                Check(panel and not (panel.rowByKey[key] and panel.rowByKey[key].frame:IsVisible()), id .. " hidden " .. key .. " remained visible")
            end
        end
        assert(P.SetMany(id, { fontRendering = 1, fontShadow = true }))
    end
    local revealed, seen = 0, {}
    for _, home in ipairs(homes.List()) do
        for _, group in ipairs(homes.Sections(home.panel, scope, mod.rows.SuiteFont and mod.rows.SuiteFont() or false)) do
            for _, key in ipairs(group.keys) do
                local record = Registry.Setting(key)
                if not seen[key] and not (record and record.editor and record.editor:match("^overlay:")) then
                    seen[key] = true
                    Check(Nav.Reveal(key, { kind = scope, quiet = true }), id .. ": Reveal failed for " .. key)
                    local current = AllSettings.Current(ui)
                    local row = current and current.rowByKey[key]
                    -- A color behind its section's ::: lands on the heading, the dots in view.
                    for _, other in ipairs(not row and current and group.dotColors and group.dotColors.keys or {}) do
                        local shown = other == key and current.groups[group.id]
                        if shown then row = { frame = shown.header.colorDots } end
                    end
                    -- A part's switch its section's heading carries has no row: the heading's switch is its place.
                    local headed = not row and current and group.switchKey == key and current.groups[group.id]
                    if headed and headed.header.homeSwitch then row = { frame = headed.header.homeSwitch } end
                    Check(current and current.part.home == home, ("%s %s: revealed in %s, placed in %s"):format(id, key,
                        tostring(current and current.part.home and current.part.home.key), home.key))
                    if Check(row and row.frame:IsVisible() and Descends(row.frame, inspector.allHolder), id .. " " .. key .. ": no visible row") then
                        revealed = revealed + 1
                    end
                end
            end
        end
    end
    if savedShadow then assert(P.SetMany(id, savedShadow)) end
    local clicked = 0
    for name, tiles in pairs(homes.Data().tiles or {}) do
        local homeKey, section = name:match("^([^/]+)/(.+)$")
        local home
        for _, entry in ipairs(homes.List()) do if entry.key == homeKey then home = entry end end
        local first = home and homes.PartsOn(home, scope)[1]
        if Check(first, id .. ": tiles " .. name .. " have no home part") then Nav.SelectPart(first.key, { kind = scope }) end
        local current = AllSettings.Current(ui)
        local tileRow
        for _, row in ipairs(current and current.groups[section] and current.groups[section].shown or {}) do
            if row.spec.editor == "homeTiles" then tileRow = row end
        end
        if Check(tileRow and #tileRow.widgets == #tiles, id .. ": no tiles row for " .. name) then
            for index, tile in ipairs(tiles) do
                if id == "announcements" then
                    local tile = tileRow.widgets[index]
                    Check(tile.bannerArt and tile.bannerArt.requested == (tile.values.artStyle or 0), "wrong banner picture")
                    Check(tile:GetHeight() == 80 and tile:GetWidth() > 0, "banner tiles must fit two columns")
                end
                if name == "whole/Layout" and id == "xpBar" then
                    Check(tileRow.widgets[index].barPicture and tileRow.widgets[index]:GetHeight() == 80, "XP layout needs a bar picture")
                end
                if id == "xpBar" and tile.set.look == 4 then
                    Check(tileRow.widgets[index].barPicture and tile.label == "My colors", "custom XP colors have no picture")
                end
                local many, step = P.SetMany
                P.SetMany = function(module, values, label)
                    step = label
                    return many(module, values, label)
                end
                Click(tileRow.widgets[index])
                P.SetMany = many
                if step and (id == "xpBar" or id == "announcements") then
                    local heading = id == "announcements" and "Artwork" or section
                    Check(step == P.TranslatedStepLabel(mod.adapter.tabLabel .. ", " .. heading .. ": " .. tile.label),
                        id .. ": tile history missing its section")
                end
                for key, value in pairs(tile.set) do
                    Check(P.Get(id, key) == value, ("%s %s tile %s: %s is %s"):format(id, name, tile.label, key, tostring(P.Get(id, key))))
                end
                clicked = clicked + 1
            end
        end
    end
    -- The page's refresh after those writes, with a home's column shown (Pages/MergedRows.lua Watch): no error.
    mw:RunTimers(1000)
    ui.body:SetSize(1400, 700)
    return revealed, clicked, #want
end
-- A profile from another client can name an uninstalled SharedMedia file.
-- Even probing it with SetFont can raise before the tab has hidden the old panel.
do
    local missing = [[Interface\Addons\SharedMedia\fonts\tex_gyre_adventor\texgyreadventor-bold.otf]]
    local tracker = Suite.Suite.Config("objectives")
    local original, setFont = tracker.font, methods.SetFont
    tracker.font = missing
    methods.SetFont = function(self, path, ...)
        assert(path ~= missing, "SetFont received the missing profile font")
        return setFont(self, path, ...)
    end
    assert(M.SelectPage("suite_hud"))
    mw:RunTimers(1000)
    local page = P.HUDMenu
    page.Choose(page.ui, "announcements")
    page.Choose(page.ui, "objectives")
    mw:RunTimers(1000)
    assert(page.ui.panels.objectives:IsVisible() and not page.ui.panels.announcements:IsVisible())
    assert(tracker.font == missing and Suite.ResolveChatFont(missing) == Suite.GlobalFontPath())
    tracker.font, methods.SetFont = original, setFont
end
local summary = {}
for _, id in ipairs(IDS) do
    local revealed, clicked, rows = CheckTab(id)
    summary[#summary + 1] = ("%s %d/%d/%d"):format(id, rows, revealed, clicked)
end
-- A SavedVariables file copied from Retail to WoW Forever carries the edit of a planner tab only Retail lists: the
-- Planner opens there, marks no home for it and lists none. Retail marks the planner's home.
do
    local id, state = "planningTools", Suite.Suite.ModuleState("planningTools")
    local mod, edited = P.EditorShell.Module(id), state.edited
    local count = #mod.homes.List()
    P.HUDMenu.Choose(P.HUDMenu.ui, "questProgress")
    Suite.Suite.Config(id).loadouts, state.edited = false, { loadouts = true }
    local ok, message = pcall(P.HUDMenu.Choose, P.HUDMenu.ui, id)
    if Check(ok, "the Planner does not open: " .. tostring(message)) then
        local home = next(mod.nav.ui.elementPanel.changes or {})
        Check((home and home.key) == (flavor == "Mainline" and "whole" or nil), "the loadouts edit marks " .. tostring(home and home.key))
        Check(#mod.homes.List() == count, "the loadouts edit added a home to the Planner")
    end
    Suite.Suite.Config(id).loadouts, state.edited = true, edited
end
-- Undo also schedules unrelated unit-frame work, so run this after the HUD timer checks.
do
    local id = "announcements"
    P.HUDMenu.Choose(P.HUDMenu.ui, id)
    local preview = P.HUDMenu.ui.hudPreviews[id].preview
    local rules = P.catalog[id].rules
    -- frameAnchor is Edit Mode's "Attach to": the offsets count from that frame while it is set.
    local place = { anchor = 2, x = 10, y = 486, frameAnchor = "target" }
    assert(P.SetMany(id, place))
    local count = #M.historyUndo
    Click(preview.resetPlace)
    for key in pairs(place) do
        Check(P.Get(id, key) == rules[key].default, "the banner's Reset left " .. key .. " at " .. tostring(P.Get(id, key)))
    end
    Check(#M.historyUndo == count + 1 and M.Undo(), "the banner's Reset is not one undo step")
    for key, value in pairs(place) do Check(P.Get(id, key) == value, "Undo did not bring back " .. key) end
end
-- Every preview kind: the HUD samples, the experience bar and the feature canvases.
Check(hoverTabs >= 6, "the list row hover was checked on only " .. hoverTabs .. " tabs")
-- Exercise the shipped painter on a single reused stage, including the first
-- plain card (no status bar yet) and a return from both travel layouts.
if flavor == "Forever" then
    local S, private = Suite.Suite, {}
    local live = S.Config("flightTimer")
    local rules = P.catalog.flightTimer.rules
    local slider = P.RuleRow("suite_hud", "flightTimer", rules.backgroundOpacity)
    assert(P.RuleValueText("flightTimer", rules.backgroundOpacity, -1) == "Auto")
    assert(P.RuleValueText("flightTimer", rules.backgroundOpacity, 0) == "0")
    live.displayStyle, live.barLook, live.backgroundOpacity = 2, 1, -1
    assert(slider.min == 0 and slider.get() == 82 and slider.format(82):find("Auto"))
    live.backgroundOpacity = 0
    assert(slider.get() == 0 and slider.format(0) == "0")
    live.backgroundOpacity, live.barLook = -1, 2
    assert(slider.get() == 94)
    assert(P.RuleRow("colors", "flightTimer", rules.timerColor).get() == 216 / 255)
    local function File(path)
        local ok, message = world:LoadFile(root .. "/" .. path .. ".lua", "MSUF_Suite_QualityOfLife", private)
        assert(ok, tostring(message))
    end
    local function Ignore() end
    local function Binding()
        return { SetFontString = Ignore, SetEnabled = Ignore, SetFormatter = Ignore, SetExpiredText = Ignore, SetUpdateInterval = Ignore,
            SetDesiredUnitCount = Ignore, SetMinInterval = Ignore, SetDefaultAbbreviation = Ignore }
    end
    env.C_DurationUtil = { CreateDuration = Binding, CreateDurationTextBinding = Binding }
    env.C_StringUtil = { CreateSecondsFormatter = Binding }
    env.Enum.SecondsFormatterInterval, env.Enum.SecondsFormatterAbbreviation = { Seconds = 1 }, { OneLetter = 1 }
    S.Public, S.Finite, S.Text, S.Install = Suite.Public, Suite.Finite, Suite.Text, Ignore
    S.PublicText, S.Number, S.ReadText = Suite.PublicText, Suite.Number, Suite.ReadText
    File("MSUF_Suite_Modules/Surfaces")
    File("MSUF_Suite_QualityOfLife/Bootstrap")
    File("MSUF_Suite_QualityOfLife/Navigation/FlightJourney")
    File("MSUF_Suite_QualityOfLife/Navigation/FlightTimer")
    local function Record(name, key)
        local original = methods[name]
        methods[name] = function(self, ...)
            self[key] = { ... }
            if original then return original(self, ...) end
        end
    end
    Record("SetVertexColor", "flightTint")
    Record("SetTextColor", "flightText")
    Record("SetStatusBarColor", "flightFill")
    Record("SetColorTexture", "flightSolid")
    Record("SetTexture", "flightTexture")
    local stage = env.CreateFrame("Frame", nil, env.UIParent)
    local route = { names = { "Stormwind", "Lakeshire", "Darkshire" }, destination = "Darkshire" }
    local c = {}
    for key, rule in pairs(P.catalog.flightTimer.rules) do c[key] = rule.default end
    local function Draw(layout, learning)
        c.displayStyle = layout
        return S.DrawFlightTimerPreview(stage, c, route, learning)
    end
    local function Color(rgb, hex)
        local r, g, b = Suite.RGB(hex)
        return rgb[1] == r and rgb[2] == g and rgb[3] == b
    end
    local card = Draw(1)
    env.CreateColor = env.CreateColor or function(...) return { ... } end
    c.surfaceGradient, c.surfaceDirection = 50, 3
    Draw(1)
    assert(card.background.surfaceBits == 3 and card.background.surfaceEdges[1].gradientAxis == "HORIZONTAL")
    c.surfaceGradient = 0
    Draw(1)
    assert(not card.background.surfaceEdges[1]:IsShown() and not card.background.surfaceEdges[2]:IsShown())
    assert(card.background.flightTint[4] == .92 and not card.bar)
    local bar = Draw(2)
    assert(bar.background.flightTint[4] == .94 and bar.bar.track.flightTint[4] == .98 and bar.sheen:IsShown())
    assert(Color(bar.title.flightText, "f1e3c4") and Color(bar.time.flightText, "d8b66a"))
    c.barLook = 1
    Draw(2)
    assert(bar.background.flightTint[4] == .82 and bar.bar.track.flightTint[4] == .55 and not bar.edges[1]:IsShown())
    c.barLook, c.backgroundOpacity, c.trackOpacity, c.barOpacity = 2, 0, 37, 64
    c.borderSize, c.borderColor, c.borderOpacity = 2, "198abc", 49
    c.textColor, c.timerColor, c.secondaryTextColor, c.timerFontSize = "eaf123", "478ae2", "2384ff", 29
    c.trackColor, c.sparkColor, c.journeyBarColor = "086241", "aabbcc", "56ffbb"
    for _, layout in ipairs({ 2, 3, 4, 1 }) do
        local view = Draw(layout)
        assert(view.background.flightTint[4] == 0 and not view.sheen:IsShown())
        assert(Color(view.title.flightText, c.textColor) and Color(view.time.flightText, c.timerColor))
        assert(stage.suiteFlightTimerSample.timerSize == 29)
        assert(Color(view.edges[1].flightSolid, c.borderColor) and view.edges[1].flightSolid[4] == .49)
        if layout ~= 2 then assert(Color(view.status.flightText, c.secondaryTextColor)) end
        if layout ~= 1 then
            assert(Color(view.bar.track.flightTint, c.trackColor) and view.bar.track.flightTint[4] == .37)
            assert(Color(view.bar.flightFill, layout == 2 and c.barColor or c.journeyBarColor) and view.bar.flightFill[4] == .64)
            assert(view.bar.spark:IsShown() and Color(view.bar.spark.flightTint, c.sparkColor))
        else
            assert(not view.bar:IsShown() and not view.nextStop:IsShown())
        end
    end
    c.borderSize = 0
    assert(not Draw(2, true).edges[1]:IsShown() and not bar.bar.spark:IsShown())
    env.UnitClass = function() return "Mage", "MAGE" end
    env.RAID_CLASS_COLORS = { MAGE = { r = .1, g = .3, b = .9 } }
    c.classColor, c.backgroundTexture, c.trackTexture = true, "Panel", "Track"
    local resolve = S.ResolveTexture
    S.ResolveTexture = function(key, fallback)
        if key == "Panel" or key == "Track" then return key end
        return resolve(key, fallback)
    end
    Draw(2)
    assert(bar.title.flightText[1] == .1 and bar.time.flightText[3] == .9)
    assert(bar.background.flightTexture[1] == "Panel" and bar.bar.track.flightTexture[1] == "Track")
    c.classColor, c.backgroundTexture, c.trackTexture = false, "", ""
    Draw(2)
    assert(Color(bar.time.flightText, c.timerColor) and Color(bar.title.flightText, c.textColor))
    assert(bar.background.flightTexture[1] ~= "Panel" and bar.bar.track.flightTexture[1] ~= "Track")
    local slot = env.CreateFrame("Frame", nil, stage)
    slot:SetSize(220, 20)
    S.DrawFlightTimerPreview(stage, c, route, false, slot)
    assert(stage.suiteFlightTimerSample.timerSize == 13 and c.timerFontSize == 29)
    Draw(2)
    assert(stage.suiteFlightTimerSample.timerSize == 29)
    P.HUDMenu.Choose(P.HUDMenu.ui, "flightTimer")
    local flight = P.HUDMenu.ui.featurePreviews.flightTimer
    flight:Paint()
    CheckHit("flightTimer", flight.targets.flightTimer, "surfaceDirection", "background")
    CheckHit("flightTimer", flight.targets.flightBar, "barLook", "bar")
    CheckHit("flightTimer", flight.clip, "displayStyle", "whole")
    local function Defaults(id)
        local config = {}
        for key, rule in pairs(P.catalog[id].rules) do config[key] = rule.default end
        return config
    end
    Suite.ResolveTexture = S.ResolveTexture
    local quest = Defaults("questProgress")
    quest.backgroundTexture, quest.backgroundOpacity, quest.trackTexture, quest.trackOpacity = "Panel", 41, "Track", 19
    quest.showBar, quest.cardStyle = true, 1
    quest.surfaceGradient, quest.surfaceDirection = 30, 5
    local row = env.CreateFrame("Frame", nil, stage)
    Suite.QuestProgressArt.Build(row, S.CreateTexture, S.CreateFontString, S.CreateFrame)
    local item = { current = 2, required = 5, label = "Test" }
    Suite.QuestProgressArt.Paint(row, quest, item)
    assert(row.background.flightTexture[1] == "Panel" and row.background.flightTint[4] == .41)
    assert(row.background.surfaceBits == 5 and row.background.surfaceEdges[4].gradientAxis == "VERTICAL")
    assert(row.track.flightTexture[1] == "Track" and row.track.flightTint[4] == .19)
    quest.cardStyle = 3
    Suite.QuestProgressArt.Paint(row, quest, item)
    assert(not row.background:IsShown() and not row.bar:IsShown())
    assert(not row.background.surfaceEdges[4]:IsShown(), "text-only quest progress kept the panel gradient")
    File("MSUF_Suite_QualityOfLife/SharedItems")
    File("MSUF_Suite_QualityOfLife/Loot/LootToastFilter")
    local loot = Defaults("lootToastFilter")
    loot.surfaceGradient, loot.surfaceDirection = 80, 6
    loot.backgroundTexture, loot.backgroundOpacity, loot.backgroundColor = "Panel", 31, "325477"
    local toast = S.DrawLootToastFilterPreview(stage, loot, { id = 1, name = "Item", quality = 5, quantity = 1 }).toast
    assert(toast.bg.surfaceBits == 6 and toast.bg.surfaceEdges[2].gradientAxis == "HORIZONTAL")
    assert(toast.bg.flightTexture[1] == "Panel" and toast.bg.flightTint[4] == .31 and Color(toast.bg.flightTint, "325477"))
    for _, name in ipairs({ "ExperienceTrack", "ExperienceBarText", "ExperienceBarShape", "PetExperienceBar", "ExperienceBar" }) do
        File("MSUF_Suite_QualityOfLife/Experience/" .. name)
    end
    local xp = Defaults("xpBar")
    xp.surfaceGradient, xp.surfaceDirection = 40, 9
    xp.displayStyle, xp.panelTexture, xp.backgroundTexture, xp.foreverOptimizer = 1, "Panel", "Track", false
    local sample = { xp = 46, rested = 15 }
    S.DrawExperienceBarPreview(stage, xp, sample)
    local view = stage.suiteXPPreview
    assert(view.panel.surfaceBits == 9 and view.panel.surfaceEdges[8]:IsShown())
    assert(view.panel.flightTexture[1] == "Panel" and view.background.flightTexture[1] == "Track")
    assert(view.panel.flightTint[4] == .94 and view.background.flightTint[4] == .98)
    Record("SetShadowOffset", "xpShadow")
    xp.levelTextRendering, xp.levelTextShadow, xp.levelTextShadowDistance, xp.levelTextColor = 2, true, 2, "478ae2"
    S.DrawExperienceBarPreview(stage, xp, sample)
    assert(Color(view.levelText.flightText, "478ae2") and not Color(view.percentText.flightText, "478ae2"))
    assert(view.levelText.xpShadow and view.levelText.xpShadow[1] == 2)
    xp.levelTextRendering, xp.levelTextColor = 3, ""
    S.DrawExperienceBarPreview(stage, xp, sample)
    assert(view.levelText.xpShadow[1] == 0 and not Color(view.levelText.flightText, "478ae2"))
    xp.panelOpacity, xp.trackOpacity = 0, 27
    S.DrawExperienceBarPreview(stage, xp, sample)
    assert(not view.panel.surfaceEdges[8]:IsShown() and not view.panel.surfaceEdges[1]:IsShown())
    assert(view.panel.flightTint[4] == 0 and view.background.flightTint[4] == .27 and view.fill:IsShown())
    do
        -- Use the shipped HUD surface, mover and profile writer. Only supply the
        -- client pet data and capture the events and external element they bind.
        local oldExists, oldUI, oldXP = env.UnitExists, env.HasPetUI, env.GetPetExperience
        local oldAPI, oldActive, oldEdit = env.MSUF_EditModeAPI, S.states.xpBar.active, S.editMode
        local current, maximum, exists, reads = 0, 400, true, 0
        env.UnitExists = function(unit) if unit == "pet" then return exists end return oldExists(unit) end
        env.HasPetUI = function() return exists end
        env.GetPetExperience = function() reads = reads + 1 return current, maximum end
        methods.AddRoleset = methods.AddRoleset or Ignore
        methods.IsTruncated = methods.IsTruncated or function() return false end
        local events, element = {}, nil
        env.MSUF_EditModeAPI = { RegisterElement = function(id, spec)
            assert(id == "MSUFSuite.xpBar" and spec.id == "petXP")
            element = spec
            return true
        end }
        File("MSUF_Suite_Modules/EditMode")
        local context = {}
        function context:Event(event, callback, options, unit)
            assert(options.inCombat and not events[event])
            events[event] = { callback, unit }
        end
        function context:RemoveEvent(event) events[event] = nil end
        local pet, cfg = private.PetExperienceBar, S.Config("xpBar")
        local owner = { config = cfg, context = context, appliedTexture = view.appliedTexture, appliedBackground = view.appliedBackground }
        pet.Refresh(owner)
        assert(not owner.petXP and not next(events) and reads == 0)
        xp.showPetXP, xp.petWidth, xp.petHeight = true, 320, 20
        S.DrawExperienceBarPreview(stage, xp, sample)
        local preview = view.petXP
        assert(preview.host:GetWidth() == 320 and preview.fill:GetWidth() == 320 * .46 and reads == 0)
        xp.showPetXP = false
        S.DrawExperienceBarPreview(stage, xp, sample)
        assert(not preview.host:IsShown())
        local x, y = cfg.x, cfg.y
        cfg.showPetXP, S.editMode = true, false
        pet.Refresh(owner)
        local bar = owner.petXP
        assert(events.UNIT_PET[2] == "player" and events.UNIT_LEVEL[2] == "pet")
        assert(bar.host:IsShown() and not bar.fill:IsShown() and bar.text:GetText():find("0 / 400"))
        current = 120
        events.UNIT_PET_EXPERIENCE[1](owner)
        assert(bar.fill:IsShown() and bar.fill:GetWidth() == cfg.petWidth * .3 and bar.text:GetText():find("120 / 400"))
        maximum = 0
        events.UNIT_LEVEL[1](owner)
        assert(not bar.host:IsShown(), "max level pet still visible")
        maximum, exists = 400, false
        events.UNIT_PET[1](owner)
        assert(not bar.host:IsShown(), "dismissed pet kept stale XP")
        S.editMode, S.states.xpBar.active = true, true
        pet.Refresh(owner)
        pet.RegisterMover(owner)
        assert(element.isEnabled() and element.getFrame() == bar.host and bar.host:IsShown())
        local state = element.captureState()
        assert(element.movePosition({ state = state, phase = "commit", deltaX = 34, deltaY = -21 }))
        assert(cfg.petX == state.values.petX + 34 and cfg.petY == state.values.petY - 21 and cfg.x == x and cfg.y == y)
        assert(element.restoreState(state) and cfg.petX == state.values.petX and cfg.petY == state.values.petY)
        S.editMode = false
        pet.Refresh(owner)
        assert(not bar.host:IsShown(), "Edit Mode sample escaped")
        exists, current = true, 300
        events.UNIT_PET[1](owner)
        assert(bar.host:IsShown() and bar.fill:GetWidth() == cfg.petWidth * .75)
        cfg.showPetXP = false
        pet.Refresh(owner)
        assert(not element.isEnabled() and not bar.host:IsShown() and not next(events))
        env.UnitExists, env.HasPetUI, env.GetPetExperience = oldExists, oldUI, oldXP
        env.MSUF_EditModeAPI, S.states.xpBar.active, S.editMode = oldAPI, oldActive, oldEdit
    end
    -- The same live FontStrings must switch between custom colors and the
    -- semantic quest / quality colors as their respective settings change.
    Record("SetFont", "lootFont")
    Record("SetShadowColor", "lootShadow")
    local function Loot(id)
        local cfg = Defaults(id)
        cfg.fontOutline, cfg.fontRendering, cfg.fontShadow = 3, 2, true
        cfg.fontShadowOpacity, cfg.fontShadowDistance = 65, 2
        cfg.nameQuality, cfg.nameColor, cfg.countColor = false, "ff2200", "88aa11"
        return { config = cfg, previewParent = stage, previewViewport = { width = 650, height = 500, scale = 1 } }
    end
    local function Styled(label, color)
        assert(Color(label.flightText, color))
        assert(label.lootFont[3] == "THICKOUTLINE,MONOCHROME")
        assert(label.xpShadow[1] == 2 and label.xpShadow[2] == -2 and label.lootShadow[4] == .65)
    end
    File("MSUF_Suite_QualityOfLife/Loot/LootWindowView")
    local window = Loot("lootWindow")
    window.entries = { { name = "Item", icon = 134400, subtitle = "Quest", quest = true, amount = "x 4" } }
    window.config.subtitleColor = "66bbcc"
    private.LootWindowView.Layout(window)
    local slot = window.rows[1]
    Styled(slot.name, "ff2200")
    Styled(slot.subtitle, "66bbcc")
    Styled(slot.count, "88aa11")
    window.config.subtitleColor, window.config.fontRendering = "", 3
    private.LootWindowView.Layout(window)
    assert(slot.subtitle.flightText[2] == .82 and slot.subtitle.lootFont[3] == "OUTLINE,SLUG")
    assert(slot.subtitle.xpShadow[1] == 0 and slot.subtitle.lootShadow[4] == 0)

    File("MSUF_Suite_QualityOfLife/Loot/LootRollView")
    local rolls = Loot("lootRolls")
    rolls.config.detailsColor, rolls.config.resultColor = "a232e1", "fbd410"
    rolls.config.remainingColor, rolls.config.participantColor = "fedcba", "e5f6a8"
    private.LootRollView.Layout(rolls)
    local roll = rolls.rows[1]
    Styled(roll.name, "ff2200")
    Styled(roll.details, "a232e1")
    Styled(roll.status, "fbd410")
    Styled(roll.remaining, "fedcba")
    Styled(roll.participants.label, "e5f6a8")
    Styled(roll.actions[1].count, "88aa11")
    roll.qualityRed, roll.qualityGreen, roll.qualityBlue = .25, .5, .75
    rolls.config.nameQuality = true
    private.LootRollView.Layout(rolls)
    assert(roll.name.flightText[1] == .25 and roll.name.flightText[2] == .5 and roll.name.flightText[3] == .75)
    Styled(roll.status, "fbd410")
end
if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    print(("%d failures"):format(#failures))
    os.exit(1)
end
print(("ok HUD tabs homes on the real host (%s; homes/revealed/tiles): %s"):format(flavor, table.concat(summary, ", ")))
