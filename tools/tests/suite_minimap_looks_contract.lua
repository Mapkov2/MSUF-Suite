-- The Minimap page's tabs and look cards (Pages/Minimap/MinimapLooks.lua on Menu/LookPage.lua), on the real host:
--   1. the first visit opens Looks: the look column stands for the parts list and settings, the preview stays;
--   2. the cards are Current look, the ten drawn style presets and Blizzard (the "MSUF Blizzard" setup preset's
--      look; MSUF Forever only when that look is missing); every card writes the look keys (visual keys and the
--      style preset) as one undo step "Minimap, Look: <card>", is marked, undoes, and Current look brings back
--      the first snapshot; the pictures are the preview's map art;
--   3. every chip is its part's list switch: a click turns the part off and on again, one undo step each;
--   4. the tabs: Minimap shows the editor and is remembered, Compass and arrows opens the navigation settings
--      and keeps the tab, a part picked in the preview leaves Looks.
-- usage: lua suite_minimap_looks_contract.lua <suite root> [Mainline|Forever] [host root]
local root = assert(arg[1]):gsub("\\", "/")
local flavor, mode = arg[2] or "Mainline", arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
arg[4] = mode
local M, P, mw = F.M, F.P, F.mw
local Suite, Tr = P.Suite, P.Tr
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, flavor .. ": " .. message)
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
local ID, PAGE = "minimap", "suite_minimap"

-- The setup presets do not decode here (no native codec): the reader gets the Blizzard look's module table.
local BLIZZARD = { shape = 2, borderSize = 0, borderColor = "c5ad6a", borderAlpha = 95, styleTexture = 8, stylePreset = 1 }
local layout, rawModule = Suite.Presets.Layout, Suite.ProfileIO.RawModule
Suite.Presets.Layout = function(name, part) return name == "blizzard" and part == "Module" and "fixture" or nil end
Suite.ProfileIO.RawModule = function(text, id)
    if text == "fixture" and id == ID then return BLIZZARD end
end
-- A real menu already has usable geometry before the preview column mounts.
local buildPreview = P.BuildMinimapPreview
P.BuildMinimapPreview = function(ctx, parent, shell)
    shell.body:SetSize(1260, 640)
    return buildPreview(ctx, parent, shell)
end
local initialLayouts = 0
local layout = P.ElementList.Layout
P.ElementList.Layout = function(...)
    initialLayouts = initialLayouts + 1
    return layout(...)
end
Check(M.SelectPage(PAGE), "could not open Minimap settings")
P.ElementList.Layout = layout
P.BuildMinimapPreview = buildPreview
Check(initialLayouts == 0, "the Looks tab laid out the hidden parts list")
mw:RunTimers(1000)
-- The card pictures (built on the first show of Looks, below): how often a map art paints and reads the terrain.
local paints, terrains = 0, 0
local create = P.CreateMinimapPreviewArt
P.CreateMinimapPreviewArt = function(...)
    local art = create(...)
    local paint, refresh = art.Paint, art.RefreshTerrain
    art.Paint = function(...) paints = paints + 1 return paint(...) end
    art.RefreshTerrain = function(...) terrains = terrains + 1 return refresh(...) end
    return art
end
-- Compass and arrows opens Quality of Life through the menu's own entry (the page may not be built yet).
local opened = {}
local open = Suite.Menu.Open
Suite.Menu.Open = function(page, module) opened[#opened + 1] = tostring(page) .. "/" .. tostring(module) return true end
local mod = P.EditorRegistry.Module(ID)
local ui = assert(mod.nav.ui, "the page is not on the editor shell")
ui.body:SetSize(1260, 640)
ui:Layout()
local page, tabs = ui.minimapLooks, ui.minimapTabs
Check(page and tabs and #tabs.buttons == 3, "the page has no Looks tab or no tab row of three")

-- 1. Looks first.
Check(page.active and page.frame:IsShown() and not ui.elementPanel:IsShown() and not ui.inspector:IsShown(),
    "the first visit did not open Looks")
Check(ui.previewColumn:IsShown() and tabs:GetValue() == "looks", "the preview or the tab mark went with the Looks tab")
Check(not ui.topActions.navigation, "Compass and arrows duplicates a header action")
local mapView = ui.minimapPreview
Check(page.spec.stone and page.spec.cardHeight == 124, "wrong map card size or background")
Check(mapView.lookHint and mapView.lookHint:GetText() == Tr("Click something on the map to change it"), "missing map hint")
Check(mapView.lookTags.infoClock and mapView.lookTags.drawer, "missing map labels")
mapView.canvas:SetSize(620, 640)
F.MenuWorld.FireScript(mapView.canvas, "OnSizeChanged")
Check(mapView.map:GetWidth() > 270 and not mapView.selection:IsShown(), "Looks kept the small editor map")
do
    local config, env = P.S.Config(ID), F.env
    local cluster, calendar, source = env.MinimapCluster, env.GameTimeFrame, P.S.MinimapDrawerPreviewSource
    local function Widget(kind)
        local frame = env.CreateFrame(kind, nil, env.UIParent)
        frame:SetSize(23, 23)
        frame:Show()
        return frame
    end
    local tracking, mailbox = Widget("Frame"), Widget("Frame")
    tracking.Button = Widget("Button")
    mailbox:Hide()
    env.MinimapCluster = { Tracking = tracking, IndicatorFrame = { MailFrame = mailbox } }
    env.GameTimeFrame = Widget("Button")
    P.S.MinimapDrawerPreviewSource = function() return true, nil, true end
    local icons = {}
    for _, item in ipairs(mapView.iconItems) do icons[item.spec[1]] = item end
    local drawer, mail = icons.drawer.button, icons.mail.button
    local step = config.elementSize + config.elementSpacing
    local function CheckPacking(row)
        config.drawerRow = row
        mapView.Paint()
        Check(mapView.looks and drawer:IsVisible() and drawer.previewDrawerGrid:IsVisible() and mail:IsVisible()
            and icons.mail.sampleRow and mapView.layerWanted.tracking and mapView.layerWanted.calendar,
            "expected visible tracking and calendar, the Looks drawer and an empty mailbox sample")
        local point, parent, relative, x, y = drawer:GetPoint(1)
        local mp, target, mr, mx, my = mail:GetPoint(1)
        local delta = (y - my) / mapView.art.scale
        Check(point == "TOPRIGHT" and relative == "TOPLEFT" and parent == mapView.map
            and point == mp and target == parent and relative == mr and x == mx, "drawer and mail have different anchors")
        Check(math.abs(delta - step) < .001, ("mail must follow the Looks drawer by one slot (row %d, delta %.3f)"):format(row, delta))
        return y / mapView.art.scale
    end
    local saved = config.drawerRow
    Check(config.elementRow == 1 and saved == 5, "expected default minimap rows")
    CheckPacking(config.elementRow)
    local slot = CheckPacking(saved)
    P.S.MinimapDrawerPreviewSource = function() return false end
    mapView.Paint()
    Check(not drawer:IsShown() and mail:IsVisible() and math.abs(select(5, mail:GetPoint(1)) / mapView.art.scale - slot) < .001,
        "an empty drawer reserved a slot before mail")
    env.MinimapCluster, env.GameTimeFrame, P.S.MinimapDrawerPreviewSource = cluster, calendar, source
    mapView.Paint()
end
for _, def in ipairs(ui.elementPanel.model.LIST) do
    if def.home.key == "map" then Check(ui.elementPanel.model.PresenceLabel(ui, def) == "", "Map has a switch count") end
    if def.home.key == "visibility" then Check(def.home.value == "visibility", "missing visibility value") end
end
-- The simulated host does not run OnShow on Show.
if not page.built then F.MenuWorld.FireScript(page.frame, "OnShow") end
page.frame.clip:SetWidth(660)
page:Layout()
page:Refresh(true)
-- The pictures paint in batches, one per frame.
mw:RunTimers(200)
Check(terrains == 1, "the card pictures read the terrain " .. terrains .. " times, not once")
-- A write no picture draws (the clock) repaints no picture.
local painted = paints
Check(painted >= 11, "the card pictures did not paint (" .. painted .. ")")
P.Set(ID, "infoClock", not P.Get(ID, "infoClock"))
page:Refresh()
mw:RunTimers(200)
P.Set(ID, "infoClock", not P.Get(ID, "infoClock"))
page:Refresh()
mw:RunTimers(200)
Check(paints == painted, "a clock switch repainted " .. (paints - painted) .. " card pictures")

-- 2. The cards.
local names = {}
for index, frame in ipairs(page.cards) do names[index] = frame.card.name end
Check(table.concat(names, ",") == "Current look,Midnight Dark,Midnight Blue,Clean Modern,Clean,Class Style,Arcane,Ember,"
    .. "Astral,Steel,Antique Map,Blizzard", "the cards are " .. table.concat(names, ","))
-- Clean Modern matches the untouched map. Choosing the identical snapshot moves the mark without a write.
local clean, current = page.cards[4], page.cards[1]
Check(clean.selected and not current.selected and current.note:GetText() == Tr("As it was before"),
    "the initial Clean Modern map was not marked")
local initialSteps = #M.historyUndo
Click(current)
Check(not clean.selected and #M.historyUndo == initialSteps, "choosing the matching snapshot kept Clean Modern marked or wrote history")
Check(page.cards[1].selected and page.cards[2].picture.minimapArt and page.cards[2].picture.minimapArt.map,
    "Current look is not marked or a card has no map picture")
local look = P.catalog[ID].look
local KEYS = page.spec.keys()
for key in pairs(look.visualKeys) do
    local found = false
    for _, listed in ipairs(KEYS) do found = found or listed == key end
    Check(found, "a visual key is not a look key: " .. key)
end
Check(#KEYS == 1 + (function() local n = 0 for _ in pairs(look.visualKeys) do n = n + 1 end return n end)(),
    "the look keys are not the visual keys and the style preset")
local before = {}
for _, key in ipairs(KEYS) do before[key] = P.Get(ID, key) end
local function Holds(values)
    for _, key in ipairs(KEYS) do
        if P.Get(ID, key) ~= values[key] then return false, key end
    end
    return true
end
Check(M.SyncExternalHistoryState(), "no undo baseline")
for index = 2, #page.cards do
    local frame = page.cards[index]
    local values = P.LookPage.CardValues(page, frame.card.key)
    local steps, already = #M.historyUndo, Holds(values)
    Click(frame)
    local holds, wrong = Holds(values)
    Check(holds, frame.card.name .. " did not write " .. tostring(wrong))
    -- A look that is set already writes nothing and adds no step.
    Check(already and #M.historyUndo == steps or #M.historyUndo == steps + 1 and M.historyUndo[#M.historyUndo].label
        == Tr("%s, Look: %s"):format(Tr("Minimap"), Tr(frame.card.name)), frame.card.name .. " is not one named undo step")
    page:Refresh(true)
    Check(frame.selected and P.LookPage.Selected(page) == frame.card.key, frame.card.name .. " is not marked")
    if not already then
        Check(M.Undo() and Holds(before), frame.card.name .. " did not undo")
    end
end
Click(page.cards[#page.cards])
Check(P.Get(ID, "styleTexture") == 8 and P.Get(ID, "shape") == 2 and P.Get(ID, "stylePreset") == 1,
    "the Blizzard card did not write the setup preset's look")
Click(page.cards[1])
Check(Holds(before), "Current look did not bring back the look before the first pick")

-- 3. The chips.
local chips = page.rows[1].items
Check(#chips >= 12, "the chip row has " .. #chips .. " chips")
for _, chip in ipairs(chips) do
    local item, part = chip.item, mod.registry.Part(chip.item.key:sub(6))
    local was = select(2, mod.rows.Presence(part, "all")) == true
    Check(item.get() == (was and not mod.adapter.Blocker(nil, part)), item.name .. " does not show its part's switch")
    Click(chip)
    Check((select(2, mod.rows.Presence(part, "all")) == true) == not was, item.name .. " did not switch its part")
    Click(chip)
    Check((select(2, mod.rows.Presence(part, "all")) == true) == was, item.name .. " did not switch back")
end
-- A chip shows what the map shows: Queue reads off while "Hide queue status eye" keeps it hidden, and turning it on
-- clears that, one undo step.
local function ChipOf(key)
    for _, chip in ipairs(chips) do if chip.item.key == "chip." .. key then return chip end end
end
local queue = ChipOf("queueStatus")
P.SetMany(ID, { queueStatusEnabled = false, dungeonButton = true, queueStatusHidden = false })
Click(queue)
Click(queue)
P.SetMany(ID, { queueStatusEnabled = true, dungeonButton = false, queueStatusHidden = true })
Check(queue and not queue.item.get(), "Queue reads on while the queue eye is hidden")
local steps = #M.historyUndo
Click(queue)
Check(queue.item.get() and P.Get(ID, "queueStatusHidden") == false and #M.historyUndo == steps + 1,
    "turning Queue on left the queue eye hidden or took more than one step")
Check(P.Get(ID, "queueStatusEnabled") and not P.Get(ID, "dungeonButton"), "Queue restored an earlier group finder button")
Check(M.Undo() and P.Get(ID, "queueStatusHidden") and P.Get(ID, "queueStatusEnabled") and not P.Get(ID, "dungeonButton"),
    "undo did not hide the chosen queue eye again")
P.SetMany(ID, { queueStatusHidden = false })

-- 4. The tabs.
local function Tab(value)
    for _, button in ipairs(tabs.buttons) do
        if button._msuf2Value == value then return button end
    end
end
-- A chip switched on Looks shows in the flat list (its home's row) when the Minimap tab comes back.
local chip = ChipOf("drawer")
local was = chip.item.get()
Click(chip)
Click(Tab("minimap"))
Check(not page.active and ui.elementPanel:IsShown() and ui.inspector:IsShown() and P.MinimapLooks.Current() == "minimap",
    "the Minimap tab did not show the editor")
P.ElementList.Layout(ui.elementPanel)
local listed
for _, row in ipairs(ui.elementPanel.rows) do
    if row.def.home and row.def.home.key == "drawer" and not row.def.dim then listed = row end
end
Check(listed and listed.switch and listed.switch.on == not was, "the flat list missed a chip switched on Looks")
Click(chip)
Check(chip.item.get() == was, "the chip did not switch back")
do
    local confirm, enabled = P.Confirm, P.Get(ID, "enabled")
    P.Confirm = function(_, _, accept) accept() end
    P.SetMany(ID, { drawerKeep = "LibDBIcon10_Alpha", drawerHide = "LibDBIcon10_Beta", drawerColumns = 7 })
    local before = #M.historyUndo
    Click(ui.topActions.resetMap)
    P.Confirm = confirm
    Check(P.Get(ID, "drawerKeep") == "" and P.Get(ID, "drawerHide") == "" and P.Get(ID, "drawerColumns") == 4,
        "Reset Minimap left kept or hidden addon buttons")
    Check(P.Get(ID, "enabled") == enabled and #M.historyUndo == before + 1 and M.Undo()
        and P.Get(ID, "drawerKeep") == "LibDBIcon10_Alpha" and P.Get(ID, "drawerHide") == "LibDBIcon10_Beta"
        and P.Get(ID, "drawerColumns") == 7, "minimap reset was not one reversible step")
end
-- Compass and arrows: Quality of Life's Travel features (map overlay and compass, and navigation next to it),
-- opened through Menu.Open (it builds the page when it is not cached); the Minimap tab stays.
Click(Tab("compass"))
Check(opened[1] == "suite_qualityOfLife/navigationHUD" and P.MinimapLooks.Current() == "minimap" and not page.active,
    "Compass and arrows opened " .. tostring(opened[1]))
local together
for _, category in ipairs(P.QoLView.GetCategories()) do
    for _, group in ipairs(category.subgroups) do
        local ids = {}
        for _, feature in ipairs(group.features) do ids[feature.id] = true end
        together = together or ids.navigationHUD and ids.navigation
    end
end
Check(together, "the compass and the navigation settings do not list together")
Click(Tab("looks"))
Check(page.active and P.MinimapLooks.Current() == "looks", "the Looks tab did not come back")
Check(mod.nav.SelectPart("clock") and not page.active and ui.elementPanel:IsShown(), "a picked part stayed on Looks")

-- A click on the map in the preview, and the preview's Open settings, leave Looks.
local function Handle(part)
    for _, h in ipairs(ui.minimapPreview.handles) do
        if h:IsVisible() and P.MinimapAdapter.PartOfHandle(h.previewKey) == part then return h end
    end
end
Click(Tab("looks"))
local handle = Handle("border") or Handle("map")
Check(handle, "the preview shows no map handle")
handle:GetScript("OnClick")(handle, "LeftButton")
Check(not page.active and ui.elementPanel:IsShown() and tabs:GetValue() == "minimap", "a click in the preview stayed on Looks")
Click(Tab("looks"))
Check(mod.nav.SelectPart("fps", { tab = "all", show = false }) and not page.active, "Open settings stayed on Looks")

do
    assert(mod.nav.Reveal("shape", { quiet = true }))
    local sizeLink = mod.allSettings.Current(ui).rowByKey.shape.frame.previewLink
    Check(sizeLink and sizeLink:IsVisible(), "missing minimap size shortcut")
    local previousSize = P.Get(ID, "size")
    Click(sizeLink)
    local selected = mapView.body._selectedHandle
    Check(selected and selected.previewKey == "map" and P.Get(ID, "size") == previousSize, "size shortcut missed the map or resized it")
end
-- The Buttons picker controls the existing portal owner, including a previously hidden flyout.
do
    assert(mod.nav.SelectPart("queueStatus"))
    local buttons = mod.allSettings.Current(ui).groups.picker.shown[1]
    local portal
    for _, tile in ipairs(buttons.widgets) do if tile.part.key == "portals" then portal = tile end end
    Check((portal ~= nil) == (flavor == "Mainline"), "wrong client for Dungeon portals")
    if portal then
        local c = P.S.Config("dungeonPortals")
        c.enabled, c.showMinimap = false, false
        Check(portal.tick:IsShown() and portal.tick.enabled, "portal switch unavailable")
        Click(portal.tick)
        mapView.Paint()
        Check(c.enabled and c.showMinimap and mapView.layerShown.portals, "portal switch missed the secure owner or preview")
        Click(portal)
        local options = mod.allSettings.Current(ui).rowByKey
        local set = options["dungeonPortals:portalSet"]
        Check(set and options["dungeonPortals:flyoutScale"] and Handle("portals"), "missing portal options or handle")
        local picker, clicked = P.DungeonPortalMenu
        P.DungeonPortalMenu = function() clicked = true end
        Click(set.widgets[#set.widgets])
        P.DungeonPortalMenu = picker
        Check(clicked, "the portal picker is not the one used by Data Bars")
        Check(mod.search.EntryFor("dungeonPortals:portalSet").partKey == "portals", "the portal search missed its button")
        c.joinPopup, c.portalSet = true, 1
        Click(portal.tick)
        mapView.Paint()
        Check(not c.showMinimap and c.enabled and c.joinPopup and c.portalSet == 1 and not mapView.layerShown.portals,
            "hiding the button changed portal preferences")
    end
end
P.Set(ID, "infoClock", true)
mapView.Paint()
assert(mod.nav.SelectPart("clock"))
local clockPanel = mod.allSettings.Current(ui)
local textRow = clockPanel and clockPanel.groups.picker and clockPanel.groups.picker.shown[1]
Check(textRow and textRow.widgets[1].textSample, "Texts has no examples")
for _, tile in ipairs(textRow.widgets) do
    Check(tile.tick.tick and tile.tick:GetWidth() == tile.tick:GetHeight()
        and tile.textSample:GetWidth() <= tile:GetWidth() - tile.tick:GetWidth() - 8, "MM-3 sample under switch")
end
local clockRow = clockPanel and clockPanel.groups.Clock and clockPanel.groups.Clock.shown[1]
Check(clockRow and clockRow.widgets[3] and clockRow.widgets[3].timeSample, "clock tiles need time samples")
do
    local both = clockRow.widgets[3]
    Check(both:GetHeight() >= 3 * 16 + 14 and both.timeSample:GetText() == "21:47\n22:47", "MM-2 two times overlap Both")
end
Check(select(5, clockRow.widgets[3].timeSample:GetPoint(1)) < 0, "time sample escapes its tile")
-- A cached page shows again (the window restored after another copy of the page chose a tab): it shows the
-- remembered tab, the mark and the content alike.
local selectedClock = assert(mapView.body._selectedHandle)
local clockX = P.Get(ID, "infoClockX")
Click(Tab("looks"))
F.MenuWorld.FireScript(selectedClock, "OnKeyDown", "RIGHT")
Check(P.Get(ID, "infoClockX") == clockX and not mapView.body._selectedHandle and not mapView.state.selected
    and not mapView.suspendedSelection and not mapView.group, "Looks kept the clock's keyboard selection")
Click(Tab("minimap"))
Check(ui.inspectedKey == "clock" and mapView.body._selectedHandle == selectedClock
    and mapView.tools.grips.handle == selectedClock and mapView.fields:IsShown(),
    "returning from Looks lost the inspected clock's selection and fields")
Click(Tab("looks"))
Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_MinimapTab").tab = "minimap"
F.MenuWorld.FireScript(ui.body, "OnShow")
Check(not page.active and ui.elementPanel:IsShown() and tabs:GetValue() == "minimap", "a cached page showed Looks under Minimap")
Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_MinimapTab").tab = "looks"
F.MenuWorld.FireScript(ui.body, "OnShow")
Check(page.active and tabs:GetValue() == "looks", "a cached page showed the editor under Looks")

-- The old section id of the tooltip settings (suite_minimap_minimap_hover) lands on their part.
local part, group = mod.registry.LegacySection("suite_minimap_minimap_hover")
Check(part and part.key == "lockouts" and group and group.id == "hover", "suite_minimap_minimap_hover lost its place")

-- A shorter canvas at higher menu scale must keep the map out of the selection row.
Click(Tab("minimap"))
assert(mod.nav.SelectPart("lockouts", { view = true }))
local preview = ui.minimapPreview
local canvas, map = preview.canvas, preview.map
Check(not preview.lookHint:IsShown() and preview.selection:IsShown(), "map labels stayed in the editor")
local actions = preview.toolbar.actions
canvas:SetSize(480, 260)
Click(actions.zoomOne)
for _ = 1, 5 do Click(actions.zoomIn) end
canvas:SetSize(480, 128)
F.MenuWorld.FireScript(canvas, "OnSizeChanged", 480, 128)
local enlarged = map:GetHeight()
Click(actions.zoomFit)
local fitted = map:GetHeight() <= canvas:GetHeight()
canvas:SetSize(110, 260)
F.MenuWorld.FireScript(canvas, "OnSizeChanged", 110, 260)
Check(enlarged > 128 and canvas:DoesClipChildren() and fitted
    and map:GetWidth() <= canvas:GetWidth() and map:GetHeight() <= canvas:GetHeight(),
    "the Minimap canvas does not clip zoomed content or Fit leaves the map outside the canvas")

local config = P.S.Config(ID)
preview.body:SetWidth(480)
preview.Place()
canvas:SetSize(480, 250)
local function WithFit(values, verify)
    local old = {}
    for key, value in pairs(values) do old[key], config[key] = config[key], value end
    Click(actions.zoomFit)
    verify()
    for key in pairs(values) do config[key] = old[key] end
end
do
    local values = { size = 242, iconSkin = "CUSTOM", infoClock = false }
    for key, value in pairs(Suite.MinimapStylePresets[3]) do values[key] = value end
    WithFit(values, function()
        local art = preview.art
        local texture = art.style.artOver
        local function Fits(region)
            local _, _, _, x, y = region:GetPoint(1)
            return region:GetWidth() + 2 * math.abs(x or 0) <= canvas:GetWidth()
                and region:GetHeight() + 2 * math.abs(y or 0) <= canvas:GetHeight()
        end
        local glow = art.style.glow:IsShown() and Fits(art.style.glow)
        config.styleGlow, config.styleX, config.styleY = false, -100, 54
        preview.Paint()
        local artwork = texture:IsShown() and Fits(texture)
        local rotation = config.styleRotation
        config.styleRotation = -30
        local w, h = Suite.MinimapStyle.PreviewBounds(config, map:GetWidth() / art.scale, map:GetHeight() / art.scale)
        config.styleRotation = rotation
        local diagonal = math.sqrt(texture:GetWidth() ^ 2 + texture:GetHeight() ^ 2) / art.scale
        Check(w >= diagonal + 200 - .001 and h >= diagonal + 108 - .001, "Fit clipped rotating offset artwork")
        config.styleAlpha, config.styleBackdrop = 0, false
        config.outerBorderSize, config.outerBorderGap, config.shadowSize = 6, 20, 24
        preview.Paint()
        local shadow = Fits(art.shadows[3].disc)
        config.shadowShown = false
        preview.Paint()
        Check(glow and artwork and shadow and Fits(art.outerDisc), "Fit clipped glow, offset artwork, shadow or outer border")
    end)
end
local zoomValues = { size = 300, zoomButtons = Suite.MinimapZoomButtons.ALWAYS,
    zoomLayout = Suite.MinimapZoomLayout.LEFT, zoomGroupY = 355 }
WithFit(zoomValues, function()
    local grip = preview.zoomGroup
    Check(grip:IsShown() and math.abs(grip.zoomAnchorY - map:GetHeight() / 2) + grip:GetHeight() / 2 <= canvas:GetHeight() / 2,
        "Fit clipped the fixed-size zoom group grip")
end)
zoomValues.zoomGroupY = -600
WithFit(zoomValues, function()
    local scale = preview.art.scale
    local percent = actions.zoomLevel.text:GetText()
    local bottom = map:GetHeight() / 2 - math.min(preview.zoomItems[1].zoomAnchorY, preview.zoomItems[2].zoomAnchorY)
    Click(actions.zoomOut)
    Check(scale < .2 and bottom <= canvas:GetHeight() / 2 and percent == math.floor(scale * 100 + .5) .. "%"
        and preview.art.scale == math.max(.01, scale - .1) and preview.art.scale <= scale,
        "Fit or its readout was incorrect, or Zoom out failed to step down from Fit")
end)
WithFit({ size = 300 }, function()
    local paint, count = preview.art.Paint, 0
    preview.art.Paint = function(...) count = count + 1 return paint(...) end
    local fitted = true
    for i = 1, 10 do
        config.size = 300 + 10 * i
        preview.Paint()
        fitted = fitted and map:GetHeight() <= canvas:GetHeight()
    end
    preview.art.Paint = paint
    Check(count == 10 and fitted, "ten fitted size edits produced " .. count .. " full paints or clipped the map")
end)
WithFit({ size = 220, shape = Suite.MinimapShape.SQUARE }, function()
    local grips, cursor = preview.tools.grips, F.env.GetCursorPosition
    preview.state.Set(.1)
    canvas.left, canvas.bottom = 0, 0
    map:GetParent().left, map:GetParent().bottom = 0, 0
    map.left, map.bottom = (480 - map:GetWidth()) / 2, (250 - map:GetHeight()) / 2
    F.env.GetCursorPosition = function() return 251, 136 end
    assert(grips:Attach(map))
    grips:Begin(grips.grips[3], "LeftButton")
    local initial = assert(grips.active).a
    local wrote = grips:Finish(true)
    Check(not wrote and config.size == 220 and initial == 220, "a grip click snapped or saved the map size at 10% zoom")

    local down, offset = F.env.IsMouseButtonDown, 0
    F.env.IsMouseButtonDown = function() return true end
    F.env.GetCursorPosition = function() return 251 + offset, 136 - offset end
    assert(grips:Attach(map))
    grips:Begin(grips.grips[3], "LeftButton")
    offset = 1
    grips:Update()
    local started = grips.active.started
    offset = 0
    grips:Update()
    local saved = grips:Finish(true)
    F.env.IsMouseButtonDown = down
    Check(not started and not saved and config.size == 220, "zero resize delta snapped the map to its Look")

    config.size = 190
    preview.state.Set(1)
    map.left, map.bottom = 145, 30
    local held, y = F.env.IsMouseButtonDown, 220
    F.env.GetCursorPosition = function() return 335, y end
    F.env.IsMouseButtonDown = function() return true end
    assert(grips:Attach(map))
    local grip = grips.grips[3]
    grips:Begin(grip, "LeftButton")
    y = y + 200
    grips:Update()
    local point, _, _, _, dy = grips.tag:GetPoint(1)
    local top = grips.active.gripY / canvas:GetEffectiveScale() - grip:GetHeight() / 2 + dy
    Check(grips.tag:IsShown() and point == "TOP" and top <= canvas:GetHeight() and top >= grips.tag:GetHeight(),
        "the resize tag followed the upper grip outside the canvas")
    grips:Cancel()
    F.env.GetCursorPosition, F.env.IsMouseButtonDown = cursor, held

    preview.state.Set(.01)
    local arrow = preview.art.arrow
    Check(arrow:IsShown() and arrow:GetWidth() <= map:GetWidth() and arrow:GetHeight() <= map:GetHeight(),
        "the player arrow was cropped at minimum zoom")
end)
WithFit({ size = 300, shape = Suite.MinimapShape.SQUARE, infoWeather = false }, function()
    local grips, cursor = preview.tools.grips, F.env.GetCursorPosition
    F.env.GetCursorPosition = function() return 240, 246 end
    canvas.left, canvas.bottom = 0, 0
    map:GetParent().left, map:GetParent().bottom = 0, 0
    map.left, map.bottom = (480 - map:GetWidth()) / 2, (250 - map:GetHeight()) / 2
    local function TagAt(index, expected)
        assert(grips:Attach(map))
        local grip = grips.grips[index]
        grip.bottom = map.bottom + map:GetHeight() * grip.gy - grip:GetHeight() / 2
        grips:Begin(grip, "LeftButton")
        local point, parent, relative, dx = grips.tag:GetPoint(1)
        local center = map.left + map:GetWidth() * grip.gx + dx
        local ok = grips.tag:IsShown() and parent == grip and point == expected and relative ~= point
        grips:Cancel()
        return ok, math.min(center, canvas:GetWidth() - center) >= grips.tag:GetWidth() / 2 - .001
    end
    Check(TagAt(1, "TOP") and TagAt(3, "TOP") and TagAt(5, "BOTTOM"), "resize tag clipped above a fitted map")
    local left = map.left
    map.left = 4
    local _, leftFits = TagAt(1, "TOP")
    map.left = canvas:GetWidth() - map:GetWidth() - 4
    local _, rightFits = TagAt(5, "BOTTOM")
    map.left = left
    Check(leftFits and rightFits, "resize tag clipped at the left or right edge")
    F.env.GetCursorPosition = cursor
end)
-- Fit must leave room for the entire clock target, including its minimum hit height.
config.shape, config.size = Suite.MinimapShape.SQUARE, 242
config.infoClock, config.infoClockAnchor = true, Suite.MinimapTextAnchor.BELOW
config.infoClockY, config.borderSize = -4, 1
Click(actions.zoomFit)
local clock = assert(P.MinimapAdapter.HandleFor(preview, "clock"))
local function ClockFits()
    local _, relative, _, _, y = clock:GetPoint(1)
    return clock:IsShown() and relative == map and map:GetHeight() / 2 + math.abs(y) + clock:GetHeight() <= canvas:GetHeight() / 2
end
Check(ClockFits(), "Fit clipped the clock below the map")
config.infoClockAnchor, config.infoClockY = Suite.MinimapTextAnchor.ABOVE, 48
preview.Paint()
Check(ClockFits(), "Fit ignored the clock offset above the map")

-- A sample or a size edit can change the map without resizing the canvas.
config.infoClock, config.size = false, 190
config.hoverResize, config.hoverWidth, config.hoverHeight = true, 600, 600
local function Sample(id) preview.toolbar.spec.setView(id) end
Click(actions.zoomFit)
local normal = preview.art.scale
Sample("mouseover")
Check(map:GetHeight() <= canvas:GetHeight() and preview.art.scale < normal, "Fit clipped the mouseover sample")
Click(actions.zoomFit)
local large = preview.art.scale
Sample("default")
Check(preview.art.scale == normal, "Default kept the mouseover zoom")
Sample("mouseover")
config.hoverWidth, config.hoverHeight = 300, 300
preview.Paint()
Check(preview.art.scale > large and map:GetHeight() <= canvas:GetHeight(), "Fit ignored the edited mouseover size")
Click(actions.zoomOne)
Sample("default")
config.size = 300
preview.Paint()
Check(preview.art.scale == 1 and preview.state.hand, "a size edit replaced manual zoom")
Click(actions.zoomFit)
preview.Focus("map", { map })
local focused = preview.art.scale
config.hoverHeight = 600
Sample("mouseover")
canvas:SetSize(480, 200)
F.MenuWorld.FireScript(canvas, "OnSizeChanged", 480, 200)
Check(preview.state.part == "map" and preview.art.scale == focused, "a sample change replaced part zoom")
preview.Focus(nil)
Check(map:GetHeight() <= canvas:GetHeight(), "leaving part focus ignored the new sample or canvas size")

Suite.Presets.Layout, Suite.ProfileIO.RawModule, Suite.Menu.Open = layout, rawModule, open
P.CreateMinimapPreviewArt = create
print(("Minimap looks %s: %d checks passed"):format(flavor, checks))
