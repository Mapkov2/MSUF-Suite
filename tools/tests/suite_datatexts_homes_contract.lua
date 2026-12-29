-- Real menu and undo provider, both clients and host layouts.
local root = assert(arg[1]):gsub("\\", "/")
arg[4] = "fixture"
local F = dofile(root .. "/tools/tests/suite_menu_geometry_contract.lua")
local P, M, mw = F.P, F.M, F.mw
local ID = "dataTexts"
local mod = P.EditorRegistry.Module(ID)
local function UI() return assert(mod.nav.ui) end
local function Click(button) F.MenuWorld.FireScript(button, "OnClick", "LeftButton") end
local function SetScope(scope)
    mod.adapter.SetScope(scope)
end
local function Looks(clipWidth)
    local ui = UI()
    ui.body:SetSize(1440, 800)
    ui:Layout()
    local page = assert(ui.dataTextLooks)
    assert(page.active and not ui.elementPanel:IsShown() and not ui.inspector:IsShown(), "look tab hidden")
    if not page.built then F.MenuWorld.FireScript(page.frame, "OnShow") end
    page.holder.clip:SetWidth(clipWidth or 700)
    page:Layout()
    -- Drain just the picture batches. Global timers after Undo also run unrelated host modules.
    local queue, after = {}, F.env.C_Timer.After
    F.env.C_Timer.After = function(delay, draw)
        assert(delay == 0)
        queue[#queue + 1] = draw
    end
    page:Refresh(true)
    for i, draw in ipairs(queue) do
        assert(i <= 3, "picture loop")
        draw()
    end
    F.env.C_Timer.After = after
    return page
end
local function Get(key) return P.Get(ID, key) end
local config = P.S.Config(ID)
config.barIds = "1,2"
assert(P.S.SetMany(ID, { bar1StyleOverride = false, bar2StyleOverride = true, bar2Enabled = true, bar2MinimapDock = true,
    bar1Slot1 = 5, bar1Slot2 = 6, look = 1, customColors = true, bar2Look = 5, bar2CustomColors = true }))
P.DataTextsRegistry.Sync()
local support = dofile(root .. "/tools/tests/suite_homes_support.lua")
local errors = support.Check(P, ID)
assert(#errors == 0, table.concat(errors, "\n"))
local rules = P.DataTextsHomesData.rules.bar
local original = rules.Style
for _, bad in ipairs({ "", original .. " unknownKey" }) do
    rules.Style = bad
    support.Reset(P, ID)
    assert(#support.Check(P, ID) > 0, "accepted a missing or unknown rule")
end
rules.Style = original
support.Reset(P, ID)
assert(#support.Check(P, ID) == 0)
assert(P.S.Set(ID, "bar1StyleOverride", true))
P.DataTextsRegistry.Sync()
local current = support.Check(P, ID)
assert(#current == 0, "stale homes after enabling own style: " .. table.concat(current, "\n"))
assert(P.S.Set(ID, "bar1StyleOverride", false))
P.DataTextsRegistry.Sync()
assert(M.SyncExternalHistoryState())
assert(M.SelectPage("suite_dataTexts"))
mw:RunTimers(1000)
local function Layouts(looks)
    local ui = UI()
    if not (M.EditorShell and M.EditorShell.LayoutButton) then return end
    local expected = looks and { "right", "center" } or { "right", "center", "first", "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts" }
    local open, choices, choose = M.Widgets.OpenDropdown
    for _, width in ipairs({ 1500, 612, 1220 }) do
        ui.body:SetSize(width, 700)
        ui:Layout()
        for i, order in ipairs(expected) do
            M.Widgets.OpenDropdown = function(_, items, _, callback) choices, choose = items, callback end
            Click(ui.layoutButton)
            M.Widgets.OpenDropdown = open
            assert(#choices == #expected and choices[i].value == order)
            choose(order)
            if ui.orderMotion then M.Widgets.PlayLayoutMotion(ui.orderMotion, true) end
            local columns = ui.columns
            assert(columns.order == order and M.GetPersistentMenuStateTable("editorView").order == order)
            assert(ui.dataTextLooks.active == looks and ui.inspector:IsShown() ~= looks)
            if not columns.stacked and columns.preview > 0 then
                local x = select(4, ui.previewColumn:GetPoint(1))
                if looks then
                    assert((x == 0) == (order == "center"), "wrong preview side " .. order)
                else
                    assert(x == columns.previewX and select(4, ui.elementPanel:GetPoint(1)) == columns.listX)
                end
            end
        end
    end
end
do
    local open, entries, opened = P.AnchoredContextMenu
    local enabled, ids = Get("enabled"), config.barIds
    P.AnchoredContextMenu = function(anchor, build)
        opened = opened + 1
        assert(anchor == UI().topActions.more and anchor:IsVisible(), "search opened a hidden Data Bars action")
        local function Entry(_, title) entries[title] = true end
        build(nil, { CreateButton = Entry, CreateCheckbox = Entry })
    end
    for _, case in ipairs({ { "action.deleteBars", "action", "Delete bars" } }) do
        SetScope("allBars")
        entries, opened = {}, 0
        local link = P.Meta(mod.page, ID, case[1], case[2], mod.page .. "_dataTexts_module")
        M.SearchBridge.OpenSearchTarget(mod.page, case[3], nil, nil, nil, link)
        mw:RunTimers(200)
        assert(enabled == Get("enabled") and ids == config.barIds, "navigation changed Data Bars")
        assert(opened == 1 and entries[case[3]] and UI().dataTextLooks.active, "search did not reveal " .. case[3] .. " on the overview")
    end
    -- The module's switch is the big switch on All bars (Menu/ModuleSwitch.lua): the search shows it, More stays shut.
    SetScope("allBars")
    entries, opened = {}, 0
    M.SearchBridge.OpenSearchTarget(mod.page, "Enable Data Bars", nil, nil, nil,
        P.Meta(mod.page, ID, "enabled", "setting", mod.page .. "_dataTexts_module"))
    mw:RunTimers(200)
    assert(enabled == Get("enabled") and opened == 0 and UI().enableSwitch:IsVisible(), "search missed the module switch")
    assert(mod.nav.Reveal("enabled", { quiet = true }) and opened == 0, "quiet section navigation opened More")
    assert(mod.nav.Reveal("enabled") and opened == 0, "editor search missed the module switch")
    -- From a bar's tab the hit opens All bars first: no other tab shows the switch.
    SetScope("bar1")
    assert(mod.nav.Reveal("enabled") and opened == 0 and UI().enableSwitch:IsVisible(), "a hit from a bar tab missed the module switch")
    P.AnchoredContextMenu = open
    SetScope("bar1")
    SetScope("allBars")
end
local page = Looks()
do
    local ui = UI()
    local tabs = ui.selector.buttons
    local plus = ui.topActions.addBar
    local _, anchor, edge = plus:GetPoint()
    local issues = {}
    local function Check(ok, why) if not ok then issues[#issues + 1] = why end end
    Check(anchor == tabs[#tabs] and edge == "RIGHT" and plus:GetWidth() <= 34, "plus placement")
    Check(ui.topActions.more and ui.enableSwitch:IsShown() and ui.topActions.deleteBars == nil, "extra header actions")
    Check(ui.enableSwitch.text:IsShown() and select(2, ui.topActions.more:GetPoint()) == ui.enableSwitch.text,
        "More stands left of the module switch's label")
    local open, entries = P.AnchoredContextMenu, {}
    P.AnchoredContextMenu = function(_, build)
        build(nil, { CreateButton = function(_, name, click) entries[name] = click end,
            CreateCheckbox = function(_, name, get, click) entries[name] = click end })
    end
    if ui.topActions.more then Click(ui.topActions.more) end
    P.AnchoredContextMenu = open
    Check(not entries["Enable Data Bars"] and entries["Delete bars"], "More keeps the old enable entry or lost Delete bars")
    Check(page.cards[1].name._msuf2FontRole == "card", "regular data caption")
    Check(ui.preview.toolbar.actions.help and ui.preview.toolbar.actions.help:IsShown()
        and not ui.preview.toolbar.actions.zoomOne:IsShown(), "overview toolbar")
    Check(not ui.preview.selection:IsShown() and not ui.preview.scopeInfo.detail:IsShown(), "duplicate overview label")
    Check(ui.preview.snap and ui.preview.snap:IsShown(), "snap missing")
    if ui.preview.snap then
        local before = P.PreviewSnap.Enabled()
        local snap, animate = ui.preview.snap, ui.preview.animate
        local a, b = P.HM.GetControlLabel(animate), P.HM.GetControlLabel(snap)
        local oldA, oldB = a.GetUnboundedStringWidth, b.GetUnboundedStringWidth
        local current = b:GetText()
        a.GetUnboundedStringWidth = function() return 90 end
        b.GetUnboundedStringWidth = function(self) return self:GetText() == current and 65 or 102 end
        F.MenuWorld.FireScript(snap, "OnShow")
        Check(animate:GetWidth() >= 114 and snap:GetWidth() >= 126, "overview tools clipped after a font change")
        a.GetUnboundedStringWidth, b.GetUnboundedStringWidth = oldA, oldB
        F.MenuWorld.FireScript(snap, "OnShow")
        local sample = { preview = ui.preview, inspectedKey = "text", dataTextGrips = { Attach = function() end } }
        P.DataTextsShellPreview.Refresh(sample)
        local look = mod.rows.LookValue("fontSize")
        local function CheckResize()
            local size, _, _, snapped = sample.dataTextGripSpec.clamp(look + 1, nil, false, 2)
            Check(size == (P.PreviewSnap.Enabled() and look or look + 1) and snapped == P.PreviewSnap.Enabled(),
                "Data Bars resize ignored Snap")
        end
        CheckResize()
        Click(ui.preview.snap)
        Check(P.PreviewSnap.Enabled() ~= before, "snap ignored")
        CheckResize()
        Click(ui.preview.snap)
    end
    assert(#issues == 0, table.concat(issues, ", "))
end
Layouts(true)
Click(UI().topActions.addBar)
assert(mod.overlay.IsOpen() and not page.active)
Click(mod.overlay.frame.back)
assert(not mod.overlay.IsOpen() and page.active, "Back from gallery lost the look tab")
assert(#UI().preview.slots < P.Suite.DataTextSlotLimit, "empty preview places allocated on open")
assert(#page.cards == 6 and #page.rows[1].items == #P.Suite.DataTextPresets)
assert(P.S.SetMany(ID, { customColors = false, look = 5 }))
page:Refresh()
assert(page.cards[4].selected and page.cards[1].note:GetText() == "As it was before", "shared look lost to own bar colors")
assert(P.S.SetMany(ID, { customColors = true, look = 1 }))
page:Refresh()
local regressions = {}
local function Expect(ok, text)
    if not ok then regressions[text] = true end
end
do
    for _, card in ipairs(page.cards) do
        local strip = card.picture.bar
        strip:SetWidth(210)
        F.MenuWorld.FireScript(strip, "OnSizeChanged")
        Expect(#strip.strip.labels == 4 and strip.strip.accent:GetHeight() >= 2, "faint palette preview")
        for _, label in ipairs(strip.strip.labels) do
            local plain = label:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local _, size = label:GetFont()
            Expect(plain ~= "" and label:IsShown() and size >= 14 and label:GetHeight() >= 20, "unreadable palette values")
            Expect(label:GetWidth() >= #plain * 6 and math.abs(select(5, label:GetPoint())) >= 10, "DB-1 crowded samples")
        end
    end
    local strip = page.cards[2].picture.bar
    local clock = strip.strip.labels[2]
    -- Simulate a long localized clock label. The fixture normally counts color codes as glyphs.
    local measure = clock.GetUnboundedStringWidth
    clock.GetUnboundedStringWidth = function() return 124 end
    strip:SetWidth(174)
    F.MenuWorld.FireScript(strip, "OnSizeChanged")
    local compact = clock:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    Expect(compact == "20:45", "narrow palette lost the time")
    strip:SetWidth(320)
    F.MenuWorld.FireScript(strip, "OnSizeChanged")
    Expect(clock:GetText():find("Time", 1, true) and clock:GetText():find("20:45", 1, true), "wide palette lost the clock label")
    clock.GetUnboundedStringWidth = measure
end
local width, source = Get("bar1Width"), Get("bar1Slot1")
local function Original()
    assert(Get("look") == 1 and Get("customColors") and Get("bar2Look") == 5 and Get("bar2CustomColors"), "palette not restored")
end
for i, key in ipairs({ 2, 1, 5, 6, 3 }) do
    local button = page.cards[i + 1]
    local steps = #M.historyUndo
    assert(button.card.key == key and button.picture.bar.strip, "missing card picture")
    Click(button)
    assert(P.LookPage.Selected(page) == key and Get("look") == key and not Get("customColors"), "wrong shared palette")
    assert(Get("bar2StyleOverride") and Get("bar2Look") == key and not Get("bar2CustomColors"), "own palette did not follow")
    assert(Get("bar1Width") == width and Get("bar1Slot1") == source and not Get("bar1StyleOverride"), "a look changed content")
    assert(#M.historyUndo == steps + 1 and M.Undo(), "expected one undo per look")
    Original()
end
Click(page.cards[2])
Click(page.cards[1])
Original()
assert(P.LookPage.Selected(page) == "current")
Click(page.wide)
assert(not page.active and UI().elementPanel:IsShown() and UI().inspector:IsShown(), "wide button did not open settings")
SetScope("bar1")
SetScope("allBars")
page = Looks()
SetScope("bar1")
do
    local more, open, remove = UI().topActions.more, P.AnchoredContextMenu
    assert(more:IsVisible() and not UI().topActions.deleteBars, "saved deletion link has no visible destination")
    P.AnchoredContextMenu = function(anchor, build)
        assert(anchor == more)
        build(nil, { CreateCheckbox = function() end, CreateButton = function(_, name, click)
            if name == "Delete bars" then remove = click end
        end })
    end
    Click(more)
    P.AnchoredContextMenu = open
    assert(type(remove) == "function", "Delete bars is missing from More on Bar 1")
end
assert(UI().inspectedKey == "place1", "tab should start on the first filled place")
SetScope("allBars")
page = Looks()
local mapFailures = {}
local strip = assert(UI().preview.strips[1])
assert(UI().preview.overviewMap and UI().preview.overviewMap:IsShown(), "missing minimap on docked bar")
do
    local view = UI().preview
    assert(view.overviewShade and view.overviewShade:IsShown(), "unreadable bar names on bright stone")
    assert(strip.title:GetHeight() >= 22 and view.mainName:GetHeight() >= 22, "small bar captions")
    local hostWidth, hostHeight = view.width, view.height
    local function CheckMap()
        local map, main = view.overviewMap, view.sampleHeight * view.fit
        local first = view.config["bar" .. view.bar .. "Dock"] == P.Suite.DataTextDock.TOP
        local extra = select(3, view.animate:GetPoint()) == "TOPRIGHT" and view.animate:GetHeight() + 4 or 0
        local room = view.viewHeight - 74 - main - extra
        local mainTop = (view.viewHeight + 12 - main) / 2 - view.stageOffset
        local mapTop, stripTop = -select(5, map:GetPoint()), -select(5, strip:GetPoint())
        local bottom = stripTop + strip:GetHeight()
        assert(view.overviewCount == 1 and map:IsShown() and strip:IsShown() and strip:GetPoint() == "TOP")
        assert(map:GetHeight() >= 80 and mapTop >= 6 and mapTop + map:GetHeight() + 4 <= stripTop + .001)
        assert(strip:GetHeight() == (view.dense and 32 or 44))
        if view.dense ~= (room < 164) then
            mapFailures[#mapFailures + 1] = "minimap strip density disagrees with remaining height " .. room
        end
        assert(mainTop >= 32 and (first and mainTop + main <= mapTop - (view.dense and 0 or 32) + .001
            or not first and bottom <= mainTop - 32 + .001), "minimap or caption overlaps main bar")
        if math.max(mainTop + main, bottom) > view.viewHeight + 12 - 6 - view.snap:GetHeight() - extra + .001 then
            mapFailures[#mapFailures + 1] = "minimap preview overlaps the tools"
        end
    end
    -- Keep the compact host, then resolve the viewport insets the fixture does not derive from anchors.
    CheckMap()
    local function Size(width, height)
        view.viewport:SetWidth(width - 24)
        F.MenuWorld.FireScript(view.viewport, "OnSizeChanged", width - 24, view.viewHeight + 12)
        F.MenuWorld.FireScript(view.host, "OnSizeChanged", width, height)
    end
    Size(hostWidth, hostHeight)
    CheckMap()
    Size(760, 890)
    CheckMap()
    assert(not view.dense and select(3, view.animate:GetPoint()) == "LEFT")
    assert(strip:GetHeight() >= 36 and strip:GetPoint() == "TOP", "small bar at the right edge")
    Size(hostWidth, hostHeight)
end
local animate = assert(UI().preview.animate)
Click(animate)
assert(UI().preview.pauseSamples and not UI().dataTextMotion.armed)
Click(animate)
assert(not UI().preview.pauseSamples)
Click(strip)
assert(not animate:IsShown() and not UI().preview.overviewMap:IsShown())
assert(not UI().preview.overviewShade:IsShown(), "overview shading leaked into the editor")
assert(P.DataTextsRegistry.Bar() == 2, "other bar in preview did not open")
Layouts(false)
local view = UI().preview
assert(P.S.Set(ID, "bar2Visibility", P.Suite.DataTextVisibility.MOUSEOVER))
assert(P.HM.GetControlLabel(view.samples[1]):GetPoint() == "CENTER", "Normal loses its last letter to button padding")
for i, button in ipairs(view.samples) do
    Click(button)
    assert(view.sampleMode == i and view.sample:GetAlpha() == (i == 3 and 1 or .2))
end
-- A checked box that the Visibility decides does not hide the sample either.
assert(P.S.SetMany(ID, { bar2Visibility = P.Suite.DataTextVisibility.IN_COMBAT, bar2LoadCondHideInCombat = true }))
for i = 1, 2 do
    Click(view.samples[i])
    assert(view.sample:GetAlpha() == (i == 2 and 1 or .2), "a greyed Hide when box dimmed the In combat sample")
end
assert(P.S.SetMany(ID, { bar2Visibility = P.Suite.DataTextVisibility.MOUSEOVER, bar2LoadCondHideInCombat = false }))
Click(view.samples[3])
SetScope("allBars")
-- Check the displayed size as the preset grid wraps and reuses its pictures.
do
    local screens = {}
    for _, layout in ipairs({ {700, 3}, {482, 2}, {210, 1}, {700, 3} }) do
        local tiles = Looks(layout[1]).rows[1].items
        local firstY, columns = select(5, tiles[1]:GetPoint()), 0
        for i, button in ipairs(tiles) do
            if select(5, button:GetPoint()) == firstY then columns = columns + 1 end
            local screen = assert(button.picture.screen)
            assert(not screens[i] or screens[i] == screen, "recreated preset picture on resize")
            screens[i] = screen
            local scale = screen:GetScale()
            Expect(math.abs(screen:GetWidth() * scale - (button:GetWidth() - 12)) < 1, "preset width: " .. button.item.key)
            for _, label in ipairs({ screen:GetRegions() }) do
                if label:GetObjectType() == "FontString" then
                    local _, size = label:GetFont()
                    Expect(size * scale >= 14 and label:GetStringWidth() <= label:GetWidth(), "preset text fit: " .. button.item.key)
                end
            end
        end
        Expect(columns == layout[2], "preset columns at width " .. layout[1])
    end
end
local count = #P.Suite.DataTextPresets
for i = 1, count do
    page = Looks()
    local button = page.rows[1].items[i]
    local steps = #M.historyUndo
    local screen = assert(button.picture.screen, "missing preset picture")
    local caption
    for _, region in ipairs({ screen:GetRegions() }) do
        if region:GetObjectType() == "FontString" and region:IsShown() and (region:GetText() or "") ~= "" then
            caption = region:GetText()
            local _, size = region:GetFont()
            Expect(size >= 16 and region:GetHeight() >= 22, "small preset text: " .. button.item.key)
        end
    end
    Expect(screen:GetHeight() >= 86 and screen:GetWidth() >= 188 and caption, "missing readable preset content: " .. button.item.key)
    Expect(screen:GetWidth() * screen:GetScale() <= button:GetWidth() - 11 and screen:GetHeight() <= button:GetHeight() - 32,
        "clipped preset: " .. button.item.key)
    Click(button)
    assert(Get("barIds") == "1,2,3" and P.DataTextsRegistry.Bar() == 3, "preset did not open a new bar " .. button.item.key)
    Expect(P.HM.GetControlLabel(UI().topActions.resetBar):GetText() == "Reset " .. P.DataTextPage.BarName(3),
        "DB-6 reset name")
    local sources = P.Suite.DataTextPresetSources(button.item.key)
    for slot, key in ipairs(sources) do assert(P.DataTextsRegistry.PlaceSource(3, slot) == key, key) end
    assert(#M.historyUndo == steps + 1 and M.Undo(), "preset was not one undo step")
    assert(Get("barIds") == "1,2" and Get("bar1Slot1") == source, "preset undo lost previous bars")
    assert(UI().dataTextLooks.active, "undo restored details of a removed bar")
    SetScope("allBars")
end
SetScope("bar1")
local function Places(slot)
    assert(mod.nav.SelectPart("place" .. slot, { tab = "all", group = "data" }))
    local panel = mod.allSettings.Current(UI())
    local row = assert(panel.rowByKey["bar1Slot" .. slot], "no place editor")
    assert(row.frame:IsVisible(), "selected place hidden")
    return assert(row.places)
end
local list = Places(1)
do
    local panel = mod.allSettings.Current(UI())
    for _, suffix in ipairs({ "Broker", "Currency", "Stat", "MenuLabel", "MenuSound", "MaxWidth" }) do
        local row = panel.rowByKey["bar1Slot1" .. suffix]
        Expect(not row or not row.frame:IsVisible(), "DB-4 unrelated options")
    end
end
assert(list.tiles[7]:GetWidth() >= 114 or list.tiles[7]:GetWidth() == list.host:GetWidth(), "Coordinates is too narrow")
assert(list.slots[1]:IsVisible() and list.add:IsEnabled() and list.tiles[1].selected)
for i = 1, 11 do
    SetScope("bar1")
    list = Places(1)
    local button = list.tiles[i]
    local previous, steps = Get("bar1Slot1"), #M.historyUndo
    Click(button)
    M.Refresh(UI().ctx)
    assert(Get("bar1Slot1") == button.entry.index and button.selected, "source tile failed " .. button.entry.key)
    if previous ~= button.entry.index then
        local part = UI().inspectedKey
        assert(#M.historyUndo == steps + 1 and M.Undo() and Get("bar1Slot1") == previous, "source undo " .. button.entry.key)
        Expect(mod.scope == "bar1" and UI().inspectedKey == part and not UI().dataTextLooks.active, "DB-3 undo left place")
    end
end
do
    local failures = {}
    for message in pairs(regressions) do failures[#failures + 1] = message end
    assert(#failures == 0, table.concat(failures, ", "))
end
SetScope("bar1")
list = Places(1)
local clock = assert(list.clock[1])
local beforeClock = Get("clock24Hour")
assert(clock:IsVisible())
clock:Click()
assert(Get("clock24Hour") ~= beforeClock and M.Undo() and Get("clock24Hour") == beforeClock)
SetScope("bar1")
list = Places(1)
Click(list.tiles[6])
M.Refresh(UI().ctx)
assert(list.sourceLink:IsVisible() and not list.clock[1]:IsVisible(), "wrong source controls for bags")
Click(list.sourceLink)
assert(P.DataTextsRegistry.Bar() == nil and not UI().dataTextLooks.active, "bag medallion did not open the shared setting")
assert(M.Undo())
-- Replacing hidden data keeps it hidden. Adding to the empty place shows the new data.
do
    local picker, sources = P.DataTextsSourcePicker, P.Suite.DataTextSourceIndex
    local function Choose(key) return picker.Choose(1, 2, { key = key, index = sources[key] }) end
    assert(P.SetMany(ID, { bar1Slot2 = sources.clock, bar1Slot2Hidden = true }))
    assert(Choose("gold") and Get("bar1Slot2Hidden"), "replacing hidden data revealed it")
    assert(Choose("none") and P.DataTextsRegistry.FirstFreePlace(1) == 2)
    local count = #M.historyUndo
    assert(Choose("fps") and Get("bar1Slot2") == sources.fps and not Get("bar1Slot2Hidden"), "added data stayed hidden")
    assert(#M.historyUndo == count + 1 and M.Undo() and Get("bar1Slot2") == sources.none and Get("bar1Slot2Hidden"))
    assert(M.Undo() and M.Undo() and M.Undo())
end
-- A place offers the chooser of its own data once; data without one leaves no gap.
do
    local sources, saved, bare = P.Suite.DataTextSourceIndex, Get("bar1Slot1"), nil
    local choosers = { broker = "Choose loaded broker", currency = "Choose discovered currency",
        travel = "Choose dungeon portals", portals = "Choose dungeon portals" }
    local function Shown(frame, text)
        if not frame:IsVisible() then return 0 end
        local label = frame.GetObjectType and frame:GetObjectType() == "Button" and P.HM.GetControlLabel(frame)
        local count = label and label:GetText() == text and 1 or 0
        for _, child in ipairs({ frame:GetChildren() }) do count = count + Shown(child, text) end
        return count
    end
    for _, key in ipairs({ "friends", "currency", "broker", "travel", "portals", "friends", "currency" }) do
        assert(P.S.Set(ID, "bar1Slot1", sources[key]))
        SetScope("bar1")
        Places(1)
        M.Refresh(UI().ctx)
        local portals = key == "travel" or key == "portals"
        local own = not (portals and P.Suite.Client.isForever) and choosers[key]
        for _, text in pairs(choosers) do
            assert(Shown(UI().inspector, P.Tr(text)) == (text == own and 1 or 0), key .. " place: wrong button " .. text)
        end
        local height = mod.allSettings.Current(UI()).rowByKey.bar1Slot1.height
        bare = bare or height
        assert(own and height > bare or height == bare, key .. " place: wrong room for its button")
    end
    assert(P.S.Set(ID, "bar1Slot1", saved) and M.SyncExternalHistoryState())
    M.Refresh(UI().ctx)
end
SetScope("bar1")
list = Places(1)
local first, second = list.slots[1], list.slots[2]
assert(second:IsShown())
local old1, old2 = Get("bar1Slot1"), Get("bar1Slot2")
list.host.IsMouseOver = function() return true end
second.IsMouseOver = function() return true end
F.MenuWorld.FireScript(first, "OnDragStart")
F.MenuWorld.FireScript(second, "OnEnter")
assert(list.drag and list.drag.target == second and list.dropMarker:IsShown())
F.MenuWorld.FireScript(first, "OnDragStop")
assert(Get("bar1Slot1") == old2 and Get("bar1Slot2") == old1 and not list.drag)
assert(M.Undo() and Get("bar1Slot1") == old1)
local picker, create = nil, P.MenuPopupPanel
P.MenuPopupPanel = function(...)
    picker = create(...)
    return picker
end
SetScope("bar1")
list = Places(1)
Click(list.tiles[12])
assert(picker and picker:IsShown() and picker.slot == 1, "full picker missing")
SetScope("bar2")
assert(not picker:IsShown(), "picker left open on other bar")
P.MenuPopupPanel = create
local beforeName, beforeOn = Get("bar2Name"), Get("bar2Enabled")
local confirm, oldConfirm = nil, P.Confirm
P.Confirm = function(_, _, accept) confirm = accept end
local other = Get("bar1Width")
assert(P.Set(ID, "bar2Width", 725))
local function Press(id)
    local button = UI().topActions[id]
    UI().head:SetWidth(1440)
    F.MenuWorld.FireScript(UI().head, "OnSizeChanged", 1440, 60)
    assert(button:IsVisible(), id .. " is hidden on a wide bar tab")
    Click(button)
end
Press("resetBar")
assert(confirm and Get("bar2Width") == 725, "bar reset did not ask first")
confirm()
assert(Get("bar2Width") == P.catalog[ID].rules.bar2Width.default and Get("bar1Width") == other)
assert(Get("bar2Name") == beforeName and Get("bar2Enabled") == beforeOn, "reset changed the bar identity")
assert(M.Undo() and Get("bar2Width") == 725, "reset did not undo")
-- Bars 1 to 3 return to their standard contents; an added bar keeps what each place shows and hides.
do
    local source = P.Suite.DataTextSourceIndex
    assert(P.Set(ID, "bar2Slot1Broker", "Details"))
    Press("resetBar")
    confirm()
    assert(Get("bar2Slot1Broker") == "" and M.Undo() and M.Undo())
    local added = P.Suite.DataTextBarCreationValues(config, 4)
    local content = { bar4Slot1 = source.broker, bar4Slot1Broker = "Details", bar4Slot2 = source.currency, bar4Slot2Currency = 1191,
        bar4Slot3 = source.secondaryStat, bar4Slot3Stat = P.Suite.DataTextStat.CRIT + 1, bar4Slot3Hidden = true,
        bar4Slot9 = source.broker, bar4Slot9Broker = "Skada" }
    for key, value in pairs(content) do added[key] = value end
    added.bar4Width, added.bar4Slot1Scale = 725, 150
    P.DataTextPage.ChangeBars(added, 4)
    assert(Get("barIds") == "1,2,4" and mod.scope == "bar4")
    Press("resetBar")
    confirm()
    local rules = P.catalog[ID].rules
    assert(Get("bar4Width") == rules.bar4Width.default and Get("bar4Slot1Scale") == rules.bar4Slot1Scale.default,
        "the added bar was not reset")
    for key, value in pairs(content) do assert(Get(key) == value, "reset emptied " .. key) end
    assert(M.Undo() and Get("bar4Width") == 725 and Get("bar4Slot1Scale") == 150, "reset did not undo")
    assert(M.Undo() and Get("barIds") == "1,2")
end
P.Confirm = oldConfirm
SetScope("bar2")
Press("copyBar")
assert(Get("barIds") == "1,2,3" and Get("bar3Width") == 725 and Get("bar1Width") == other)
assert(M.Undo() and Get("barIds") == "1,2", "copy did not undo")
-- Search hits go to the right scope and actual visible row. Conditional rows open
-- the switch that exposes them. A bar and its own-style copy never share a setting.
local function CheckRoutes()
    local homes, count = P.EditorHomes.Of(mod), 0
    for _, scope in ipairs(mod.registry.Scopes()) do
        SetScope(scope)
        assert(mod.nav.SelectPart("bar"))
        local ui = UI()
        ui.body:SetSize(1440, 800)
        ui:Layout()
        -- The menu fixture does not propagate anchors into the inspector clip.
        ui.inspector.allHolder:SetSize(430, 636)
        ui.inspector.allHolder.clip:SetSize(430, 636)
        local panel = ui.elementPanel
        assert(not panel.globalRow and not panel.filterOn and not ui.inspector.basicsTab:IsShown())
        local first = assert(panel.order[1], "empty home list")
        assert(first.def.home.key == "places", scope .. " first home")
        panel.model.Inspect(ui, first.def, true)
        assert(mod.allSettings.Current(ui).part.home.key == "places")
        if scope ~= "allBars" then
            ui.preview.options.onSelect(2)
            assert(ui.inspectedKey == "place2" and panel.model.Current(ui).home.key == "places")
            assert(ui.preview.selectedSlot == 2, "preview selection did not follow place")
            local whole = panel.rowByKey.bar
            assert(whole and panel.model.Inspect(ui, whole.def, true))
            assert(ui.inspectedKey == nil and not ui.preview.selectedSlot, "whole bar kept a place selected")
        end
        local seen = {}
        for _, home in ipairs(homes.List()) do
            for _, group in ipairs(homes.Sections(home.panel, scope, mod.rows.SuiteFont())) do
                for _, key in ipairs(group.keys) do
                    assert(not seen[key], "duplicate " .. scope .. " " .. key)
                    seen[key] = true
                    assert(mod.nav.Reveal(key, { kind = scope, quiet = true }), "unreachable " .. scope .. " " .. key)
                    local shown = mod.allSettings.Current(ui)
                    local record = mod.registry.Setting(key)
                    local gate = record.showWhen and P.MergedRows.HiddenBy(ID, record, key, scope)
                    local row = shown.rowByKey[gate or key]
                    assert(not ui.dataTextLooks.active and mod.scope == scope and shown.part.home == (gate and homes.HomeOf(mod.registry.PartOf(gate)) or home),
                        "wrong tab or home " .. key)
                    -- A color behind its section's ::: lands on the heading, the dots in view.
                    local dotted = false
                    for _, other in ipairs(not gate and group.dotColors and group.dotColors.keys or {}) do dotted = dotted or other == key end
                    local dots = dotted and shown.groups[group.id] and shown.groups[group.id].header.colorDots
                    assert(dots and dots:IsVisible() or row and row.frame:IsVisible() and mod.allSettings.Offset(ui, row), "row hidden " .. key)
                    count = count + 1
                end
            end
        end
    end
    print("Visible settings", count)
    assert(P.S.SetMany(ID, { fontShadow = true, fontRendering = 1 }))
    assert(mod.nav.Reveal("fontShadowOpacity", { quiet = true }))
    local ui = UI()
    local row = mod.allSettings.Current(ui).rowByKey.fontShadowOpacity
    local holder = ui.inspector.allHolder
    local top = row and mod.allSettings.Offset(ui, row)
    local height, offset = holder.clip:GetHeight(), holder.offset or 0
    assert(top and row.frame:IsVisible() and top >= offset - .5 and top + math.min(row.height, height) <= offset + height + .5,
        "enabled shadow opacity outside the inspector")
end
CheckRoutes()

-- Cancel and Undo restore both the place color and mode. Reopening the dots gets a fresh target.
do
    local MODE = P.Suite.DataTextPlaceColorMode
    SetScope("bar1")
    assert(P.S.SetMany(ID, { bar1Slot1TextColorMode = MODE.BAR_DEFAULT, bar1Slot1ValueColor = "112233" }))
    local key = "bar1Slot1ValueColor"
    local function Target()
        assert(mod.nav.Reveal(key, { quiet = true }))
        local row, group = mod.allSettings.Reveal(UI(), key, { quiet = true })
        local dots = assert(not row and group and group.header.colorDots, "no place color dots")
        local open, picked = P.W.OpenContextColors
        P.W.OpenContextColors = function(_, _, targets) picked = targets end
        dots:GetScript("OnClick")(dots, "LeftButton")
        P.W.OpenContextColors = open
        for _, target in ipairs(assert(picked, "no place color picker")) do
            if target.settingKey == "msufsuite.dataTexts." .. key then return target end
        end
        error("no value color in the picker")
    end
    local target = Target()
    local saved = assert(target.captureState(), "no color mode for Cancel")
    assert(target.set(0.2, 0.8, 0.4) ~= false and Get("bar1Slot1TextColorMode") == MODE.CUSTOM)
    target.restoreState(saved)
    assert(Get("bar1Slot1TextColorMode") == MODE.BAR_DEFAULT and Get(key) == "112233", "Cancel left the place on Custom")
    -- The intercepted picker restored the values directly, outside the host's Cancel transaction.
    assert(M.SyncExternalHistoryState())
    local steps = #M.historyUndo
    assert(target.set(0.2, 0.8, 0.4) ~= false and #M.historyUndo == steps + 1 and M.Undo())
    assert(Get("bar1Slot1TextColorMode") == MODE.BAR_DEFAULT and Get(key) == "112233", "Undo left the place on Custom")
    target = Target()
    assert(target.captureState(), "the picker opens again")
    assert(target.set(0.4, 0.2, 0.8) ~= false and Get(key) == "6633cc", "a place color pick after Undo did not save")
    target = Target()
    saved = target.captureState()
    assert(P.Edited(ID, key) and P.Edited(ID, "bar1Slot1TextColorMode"))
    assert(target.set(0.1, 0.3, 0.5) ~= false)
    target.restoreState(saved)
    assert(Get(key) == "6633cc" and P.Edited(ID, key) and P.Edited(ID, "bar1Slot1TextColorMode"),
        "Cancel dropped the saved place color or its Reset markers")
    assert(M.Undo())
    assert(M.Undo())
end

-- A bar without data opens on its Places, not on an empty place (whose off cover locks the tiles and the +),
-- from the look tab and from a bar whose selected place the next bar lacks.
do
    SetScope("bar1")
    assert(mod.nav.SelectPart("place2"))
    local values = { barIds = "1,2,3", bar3Enabled = true }
    for slot = 1, P.Suite.DataTextSlotLimit do values["bar3Slot" .. slot] = 1 end
    -- Enabled bars are listed even when omitted from barIds. Restore every temporary value.
    local previous = {}
    for key in pairs(values) do previous[key] = Get(key) end
    assert(P.S.SetMany(ID, values))
    P.DataTextsRegistry.Sync()
    for _, fromLooks in ipairs({ false, true }) do
        if fromLooks then
            SetScope("allBars")
            Looks()
        end
        SetScope("bar3")
        local ui = UI()
        ui:Layout()
        assert(ui.inspectedKey == "places" and not ui.inspector.offCover:IsShown(),
            "an empty bar opened on " .. tostring(ui.inspectedKey) .. (fromLooks and " from the looks" or " from bar 1"))
        SetScope("bar1")
    end
    assert(P.S.SetMany(ID, previous))
    P.DataTextsRegistry.Sync()
    SetScope("bar1")
end

-- Shared settings shown again after a look pick show the saved values (the rows were cached while the looks showed).
do
    SetScope("allBars")
    page = Looks()
    Click(page.wide)
    local panel = mod.allSettings.Current(UI())
    assert(panel and panel.part.home.key == "bar" and panel.rowByKey.look, "For all data bars did not open the shared rows")
    P.DataTextsLooks.Show(UI(), true)
    assert(P.LookPage.Apply(page, Get("look") == 5 and 1 or 5))
    local refresh, seen = mod.rows.Refresh, false
    mod.rows.Refresh = function(row, ...)
        seen = seen or row == panel.rowByKey.look
        return refresh(row, ...)
    end
    Click(page.wide)
    mod.rows.Refresh = refresh
    assert(seen, "shared settings kept the look from before the pick")
    assert(M.Undo())
end

-- The overview keeps Snap visible, but a hidden sample row must wait for the next individual bar.
do
    SetScope("bar1")
    local view = UI().preview
    local snap, row, width = view.snap, view.sampleRow, view.width
    local label = P.HM.GetControlLabel(snap)
    local measure, metric = label.GetUnboundedStringWidth, 40
    label.GetUnboundedStringWidth = function() return metric end
    view.width = 420
    P.T.RefreshTabLayouts()
    P.DataTextsLooks.Samples(UI())
    assert(snap:GetWidth() == 84 and row:IsShown() and select(3, view.samples[2]:GetPoint(1)) == "RIGHT")
    SetScope("allBars")
    assert(snap:IsVisible() and not row:IsShown(), "overview must hide samples and keep Snap")
    local writes, restore = 0, {}
    local function Watch(control, method)
        local original = control[method]
        control[method] = function(...)
            writes = writes + 1
            return original(...)
        end
        restore[#restore + 1] = function() control[method] = original end
    end
    Watch(row.caption, "SetShown")
    for _, button in ipairs(view.samples) do
        Watch(button, "ClearAllPoints")
        Watch(button, "SetPoint")
    end
    view.width, metric = 420, 105
    P.T.RefreshTabLayouts()
    assert(snap:GetWidth() >= 129, "visible Snap missed the overview font change")
    for _, size in ipairs({ 544, 420 }) do
        view.width = size
        F.MenuWorld.FireScript(view.viewport, "OnSizeChanged", size - 24, 300)
    end
    for _, reset in ipairs(restore) do reset() end
    assert(writes == 0, "overview wrote hidden sample anchors or caption")
    SetScope("bar1")
    view.width = 420
    P.DataTextsLooks.Samples(UI())
    assert(row:IsShown() and select(3, view.samples[2]:GetPoint(1)) == "TOPLEFT", "return missed wider Snap")
    local errors = mapFailures
    local function Check(ok, message) if not ok then errors[#errors + 1] = message end end
    local animate = view.animate
    local text = P.HM.GetControlLabel(animate)
    local original, span = text.GetUnboundedStringWidth, view.viewport.GetWidth
    local reads, animateMetric = 0, 90
    text.GetUnboundedStringWidth = function() reads = reads + 1 return animateMetric end
    view.viewport.GetWidth = function() return 200 end
    writes, restore = 0, {}
    Watch(animate, "SetWidth")
    Watch(animate, "ClearAllPoints")
    Watch(animate, "SetPoint")
    assert(snap:IsVisible() and not animate:IsShown())
    P.T.RefreshTabLayouts()
    Check(reads == 0 and writes == 0, "hidden Animate measured or changed on font update")
    for _, size in ipairs({ 200, 520 }) do F.MenuWorld.FireScript(view.viewport, "OnSizeChanged", size, 446) end
    Check(writes == 0, "hidden Animate anchors changed on resize")
    reads, writes = 0, 0
    SetScope("allBars")
    Check(reads == 1 and animate:GetWidth() == 115 and select(3, animate:GetPoint()) == "TOPRIGHT",
        "Animate missed a single fit on return with Snap still visible")
    for _, reset in ipairs(restore) do reset() end
    text.GetUnboundedStringWidth, view.viewport.GetWidth = original, span
    SetScope("bar1")
    label.GetUnboundedStringWidth, view.width = measure, width
    P.T.RefreshTabLayouts()
    local values = { enabled = true, barIds = "1,2,3,4,5", bar1Dock = P.Suite.DataTextDock.TOP, bar1Vertical = false }
    for i = 1, 5 do
        values["bar" .. i .. "Enabled"] = true
        values["bar" .. i .. "MinimapDock"] = false
        values["bar" .. i .. "StyleOverride"] = i ~= 1
    end
    local previous = {}
    for key in pairs(values) do previous[key] = Get(key) end
    assert(P.S.SetMany(ID, values))
    P.DataTextsRegistry.Sync()
    SetScope("bar1")
    local view = UI().preview
    SetScope("allBars")
    Looks()
    assert(UI().preview == view, "scope switch replaced the configured preview")
    assert(view.bar == 1, "expected the sole shared bar 1, got " .. tostring(view.bar))
    local animate, snap, width = view.animate, view.snap, view.width
    local text, label = P.HM.GetControlLabel(animate), P.HM.GetControlLabel(snap)
    local original, measure, span = text.GetUnboundedStringWidth, label.GetUnboundedStringWidth, view.viewport.GetWidth
    view.viewport.GetWidth = function() return 200 end
    text.GetUnboundedStringWidth = function() return animateMetric end
    label.GetUnboundedStringWidth = function() return metric end
    animateMetric, metric = 40, 40
    P.T.RefreshTabLayouts()
    -- A 224-wide host gives a 200 x 446 viewport, with a 184 x 434 inner area.
    local hostHeight, zoom = view.height, view.zoom
    view.width, view.height = 224, hostHeight + 434 - view.viewHeight
    view.view.Set(40 * view.viewZoom / (view.sampleHeight * view.fit))
    assert(view.viewWidth == 184 and view.viewHeight == 434 and math.abs(view.sampleHeight * view.fit - 40) < .001)
    local function Bottom()
        local last = assert(view.strips[4])
        assert(last:IsShown() and view.overviewCount == 4 and not view.mapIndex)
        local _, _, _, x, y = last:GetPoint()
        assert(100 + x + last:GetWidth() / 2 > 194 - animate:GetWidth(), "last bar must reach Animate horizontally")
        return -y + last:GetHeight()
    end
    assert(not view.dense and math.abs(Bottom() - 394) < .001 and select(3, animate:GetPoint()) == "LEFT")
    animateMetric, metric = 90, 105
    P.T.RefreshTabLayouts()
    assert(animate:GetWidth() == 115 and snap:GetWidth() == 130 and select(3, animate:GetPoint()) == "TOPRIGHT")
    local top = 446 - 6 - snap:GetHeight() - select(5, animate:GetPoint()) - animate:GetHeight()
    local bottom = Bottom()
    Check(bottom <= top, "last data bar overlaps stacked Animate at " .. top .. " (bottom " .. bottom .. ")")
    animateMetric, metric = 40, 40
    P.T.RefreshTabLayouts()
    Check(not view.dense and math.abs(Bottom() - 394) < .001 and select(3, animate:GetPoint()) == "LEFT",
        "one-row controls did not restore the four full-size strips")
    text.GetUnboundedStringWidth, view.viewport.GetWidth = original, span
    view.width, view.height = width, hostHeight
    view.view.Set(zoom)
    assert(P.S.SetMany(ID, previous))
    P.DataTextsRegistry.Sync()
    SetScope("bar1")
    assert(#errors == 0, table.concat(errors, "\n"))
    label.GetUnboundedStringWidth, view.width = measure, width
    P.T.RefreshTabLayouts()
end

-- The sample buttons wrap in a narrow preview instead of running past it.
do
    SetScope("bar1")
    local view = UI().preview
    local width = view.width
    local snap = view.snap
    local label = P.HM.GetControlLabel(snap)
    local measure = label.GetUnboundedStringWidth
    view.width = 405
    label.GetUnboundedStringWidth = function() return 112 end
    F.MenuWorld.FireScript(snap, "OnShow")
    assert(select(3, view.samples[2]:GetPoint(1)) == "TOPLEFT", "translated Snap overlaps the sample row")
    label.GetUnboundedStringWidth = measure
    F.MenuWorld.FireScript(snap, "OnShow")
    view.width = 156
    P.DataTextsLooks.Samples(UI())
    for i = 2, #view.samples do
        local point, anchor, relative = view.samples[i]:GetPoint(1)
        assert(anchor == view.samples[i - 1] and point == "BOTTOMLEFT" and relative == "TOPLEFT", "sample buttons run past a narrow preview")
    end
    view.width = width
    P.DataTextsLooks.Samples(UI())
    assert(select(3, view.samples[2]:GetPoint(1)) == "RIGHT", "sample buttons stay stacked in a wide preview")
end
assert(P.Set(ID, "bar1StyleOverride", true))
SetScope("bar1")
SetScope("allBars")
page = Looks()
local main = UI().preview
main:Refresh()
assert(main.sample:IsShown() and P.DataTextsRegistry.OwnStyle(main.bar), "own-style bars lost the editable overview sample")
local selected = main.bar
main.options.onSelect(1)
assert(P.DataTextsRegistry.Bar() == selected and UI().inspectedKey == "place1")
do
    local key = "bar1Slot1ValueColor"
    P.S.ModuleState(ID).edited = nil
    assert(M.SyncExternalHistoryState())
    assert(P.Set(ID, "bar1StyleOverride", false) and M.Undo())
    local steps = #M.historyUndo
    local picker = mod.adapter.HostColor(key)
    M.RunWithHistory("Place color", "suite:dataTexts." .. key, function()
        local saved = picker.captureState()
        assert(picker.set(.2, .4, .6) ~= false and P.Edited(ID, key))
        picker.restoreState(saved)
        return true
    end)
    assert(#M.historyUndo == steps and P.S.ModuleState(ID).edited == nil and M.Redo(), "first place color Cancel changed history")
    assert(P.S.Set(ID, "enabled", true) and P.S.ApplyGlobalLook("midnightDark"))
    assert(Get("look") == 2 and P.S.Set(ID, "enabled", false) and P.S.ApplyGlobalLook("cleanModern"))
    local records = P.Suite.DB.suite.moduleLooks
    local function Cancel()
        local target = mod.adapter.HostColor(key)
        local saved = target.captureState()
        assert(target.set(.2, .4, .6) ~= false)
        target.restoreState(saved)
    end
    Cancel()
    assert(records[ID] == "midnightDark", "Cancel changed the disabled bar's look record")
    assert(P.S.Set(ID, "enabled", true) and Get("look") == 5, "the bar skipped Clean Modern")
    records[ID] = nil
    Cancel()
    assert(records[ID] == nil, "Cancel created a look record")
end
-- The menu button and an information bar should share the center of the
-- overview. A long source gets space without changing its saved width.
do
    local source = P.Suite.DataTextSourceIndex
    local retail = not P.Suite.Client.isForever
    local values = {
        enabled = true, bar1Enabled = true, bar2Enabled = true, bar1Name = "Micro menu", bar2Name = "Empty bar",
        bar1StyleOverride = false, bar2StyleOverride = true, bar1Vertical = false, bar2Vertical = false,
        bar1MinimapDock = false, bar2MinimapDock = false, bar1FullScreen = false, bar2FullScreen = false,
        bar1Width = 180, bar1Height = 26, bar2Width = 390, bar1Layout = P.Suite.DataTextLayout.EQUAL,
        bar1Slot1 = source.microMenu, bar2Slot1 = source.durability, bar2ShowLabels = true, bar2BagBadge = false,
        bar2Slot2 = retail and source.mythicRating or source.clock, bar2Slot3 = retail and source.portals or source.gold,
    }
    for i = 2, P.Suite.DataTextSlotLimit do
        values["bar1Slot" .. i] = 1
        if i > 3 then values["bar2Slot" .. i] = 1 end
    end
    P.S.Config(ID).barIds = "1,2"
    assert(P.S.SetMany(ID, values))
    P.DataTextsRegistry.Sync()
    SetScope("bar1")
    SetScope("allBars")
    Looks()
    local view = UI().preview
    local button = assert(view.strips[1])
    -- The fixture counts markup as visible text. Measure actual characters here.
    local function Measure(label)
        local text = label:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        return #text * 8
    end
    for _, label in ipairs(button.strip.labels) do label.GetUnboundedStringWidth = Measure end
    F.MenuWorld.FireScript(view.host, "OnSizeChanged", 760, 890)
    assert(view.bar == 1 and button.bar == 2 and button:IsShown() and view.mainName:IsShown())
    assert(view.mainName.label:GetText() == "Micro menu" and button.title.label:GetText() == "Empty bar")
    assert(view.sampleHeight * view.fit >= 40 and math.abs(view.stageOffset) < view.viewHeight / 4, "small or edge-pinned main bar")
    assert(button:GetWidth() > 390 and button:GetWidth() <= view.viewWidth and button:GetHeight() >= 40)
    for i = 1, 3 do
        local label = button.strip.labels[i]
        assert(label:IsShown() and label:GetWidth() >= Measure(label), "clipped source " .. i)
    end
    if retail then assert(button.strip.labels[3]:GetText():find("Dungeon portals", 1, true), "lost portals label") end
    assert(Get("bar1Width") == 180 and Get("bar1Height") == 26 and Get("bar2Width") == 390, "preview wrote live sizes")
    local crowded = { bar1Vertical = true, bar1FullScreen = true }
    for i = 4, P.Suite.DataTextSlotLimit do crowded["bar2Slot" .. i] = source.clock end
    assert(P.S.SetMany(ID, crowded))
    SetScope("allBars")
    view = UI().preview
    F.MenuWorld.FireScript(view.host, "OnSizeChanged", 320, 570)
    button = view.strips[1]
    assert(view.vertical and view.sampleHeight * view.fit <= view.viewHeight - 110, "vertical Fit crowded out the other bar")
    -- Resolve the two viewport insets, then cross the wrap threshold by font alone.
    local text, snap = P.HM.GetControlLabel(view.animate), P.HM.GetControlLabel(view.snap)
    local oldText, oldSnap, oldWidth = text.GetUnboundedStringWidth, snap.GetUnboundedStringWidth, view.viewport.GetWidth
    view.viewport.GetWidth = function() return 296 end
    local metric = 40
    text.GetUnboundedStringWidth = function() return metric end
    snap.GetUnboundedStringWidth = text.GetUnboundedStringWidth
    local function Font(width)
        metric = width
        P.T.RefreshTabLayouts()
    end
    local function CheckFit(extra)
        local main = view.sampleHeight * view.fit
        local remaining = view.viewHeight - 74 - extra - main
        assert(select(3, view.animate:GetPoint()) == (extra == 0 and "LEFT" or "TOPRIGHT"))
        assert(not view.zoom and math.abs(remaining - 42) < .001 and button:IsShown(),
            ("vertical Fit leaves %.3f for the second strip with %d extra, shown %s"):format(remaining, extra, tostring(button:IsShown())))
    end
    Font(40)
    CheckFit(0)
    local fitted = view.view.Fit()
    Font(130)
    CheckFit(28)
    local stacked = view.view.Fit()
    assert(stacked < fitted)
    Font(40)
    CheckFit(0)
    assert(view.view.Fit() == fitted)
    view.view.Set(fitted * 2)
    view.view.Pan(0, 7)
    local selected, pan = view.view.Current(), view.panY
    assert(pan == 7)
    Font(130)
    assert(view.view.Fit() == stacked and view.view.Current() == selected and view.panY == pan, "wrap reset manual camera")
    Font(40)
    assert(view.view.Fit() == fitted and view.view.Current() == selected and view.panY == pan, "unwrap reset manual camera")
    view.view.Set(nil)
    CheckFit(0)
    -- Each visible Fit must use the current controls, even before the separate footer layout settles.
    local errors = {}
    local function ReturnAfterFont(width, extra)
        SetScope("bar1")
        assert(view.snap:IsVisible() and not view.animate:IsShown() and not view.mainName:IsShown())
        local reads, trace = 0, {}
        text.GetUnboundedStringWidth = function() reads = reads + 1 return metric end
        Font(width)
        assert(reads == 0 and view.snap:GetWidth() == math.max(84, width + 25))
        local setScale = view.sample.SetScale
        view.sample.SetScale = function(self, scale)
            trace[#trace + 1] = { active = view.overviewActive, scale = scale, height = view.viewHeight,
                extra = view.toolExtra, footer = view.footer or 0, sample = view.sampleHeight }
            return setScale(self, scale)
        end
        SetScope("allBars")
        view.sample.SetScale = setScale
        text.GetUnboundedStringWidth = snap.GetUnboundedStringWidth
        assert(UI().preview == view and view.bar == 1 and reads == 1 and view.animate:IsVisible())
        assert(view.mainName:IsShown() and view.mainName.label:GetText() == "Micro menu" and button.title.label:GetText() == "Empty bar")
        CheckFit(extra)
        local last
        for _, step in ipairs(trace) do
            local remaining = step.height - 74 - extra - step.sample * step.scale
            local details = ("return %d active=%s SetScale=%.9f height=%.3f toolExtra=%d footer=%.3f sample=%.3f remaining=%.3f")
                :format(width, tostring(step.active), step.scale, step.height, step.extra, step.footer, step.sample, remaining)
            if step.active then
                if step.extra ~= extra or math.abs(remaining - 42) >= .001 then errors[#errors + 1] = "stale Fit " .. details end
                if last and last.height == step.height and last.footer == step.footer and last.sample == step.sample then
                    errors[#errors + 1] = "repeated Fit at unchanged geometry " .. details
                end
                last = step
            end
        end
        assert(last, "the vertical overview never scaled the sample")
    end
    ReturnAfterFont(130, 28)
    ReturnAfterFont(40, 0)
    assert(#errors == 0, table.concat(errors, "\n"))
    text.GetUnboundedStringWidth, snap.GetUnboundedStringWidth, view.viewport.GetWidth = oldText, oldSnap, oldWidth
    P.T.RefreshTabLayouts()
    assert(button:IsShown() and select(2, view.mainName:GetPoint()) == view.viewport, "lost the pinned caption")
    local summary
    for _, label in ipairs(button.strip.labels) do
        if label:IsShown() then
            assert(label:GetWidth() >= Measure(label), "crowded bar clipped a value")
            summary = label:GetText()
        end
    end
    assert(summary and summary:find("more", 1, true), "missing count of extra places")
    Click(button.title)
    assert(P.DataTextsRegistry.Bar() == 2 and not view.overviewShade:IsShown(), "caption opened the wrong bar")
end
-- A color is always pickable: it shows the look's until picked, and the first pick keeps the look's others.
do
    local palette = P.Suite.DataTextLooks[5]
    assert(P.S.SetMany(ID, { look = 5, customColors = false, borderColor = "123456", bar2Look = 5, bar2CustomColors = false }))
    assert(Get("borderColor") == palette.border and Get("bar2AccentColor") == palette.accent, "color ignored its look")
    local steps = #M.historyUndo
    assert(P.Set(ID, "borderColor", "ff0000") and #M.historyUndo == steps + 1, "a first color is not one step")
    assert(Get("customColors") and Get("borderColor") == "ff0000" and Get("backgroundColor") == palette.background,
        "first color lost the look's other colors")
    assert(P.Edited(ID, "borderColor") and not P.Edited(ID, "backgroundColor"), "a kept look color counts as changed")
    assert(P.Set(ID, "bar2AccentColor", "00ff00") and Get("bar2CustomColors") and not Get("bar1CustomColors")
        and Get("bar2LabelColor") == palette.label, "own style color")
    assert(M.Undo() and M.Undo() and not Get("customColors") and Get("borderColor") == palette.border, "undo")
end
-- Opening the shared inspector when every bar has its own style must clear preview entries and disarm sample motion.
do
    local prev1, prev2 = Get("bar1StyleOverride"), Get("bar2StyleOverride")
    local prevSlot1 = Get("bar1Slot1")
    assert(P.S.SetMany(ID, { bar1StyleOverride = true, bar2StyleOverride = true,
        bar1Slot1 = P.Suite.DataTextSourceIndex.clock }))
    SetScope("bar1")
    assert(UI().preview.entries and UI().dataTextMotion.armed, "own-style bar with clock did not arm sample motion")
    SetScope("allBars")
    Click(Looks().wide)
    assert(not UI().preview.sample:IsShown() and UI().preview.entries == nil and not UI().dataTextMotion.armed,
        "hidden shared sample kept entries or live motion armed when all bars use own styles")
    SetScope("bar1")
    assert(UI().preview.entries and UI().dataTextMotion.armed, "returning to own-style clock bar did not rearm motion")
    assert(P.S.SetMany(ID, { bar1StyleOverride = prev1, bar2StyleOverride = prev2, bar1Slot1 = prevSlot1 }))
end
-- MSUF's Colors page keeps one tab per bar: they follow a rename, a deleted bar, a reused id and Undo.
do
    local built
    local segment = P.W.SegmentTabs
    P.W.SegmentTabs = function(ctx, body, opts)
        if opts.values[1].value == "shared" then built = opts end
        return segment(ctx, body, opts)
    end
    local function Tabs(expected, why)
        M.SetMenuStateValue("colorsPainterCategory", "suite")
        assert(M.SelectPage("opt_colors"))
        P.EnsureSectionContent(assert(M.cache.opt_colors.sections.colors_suite_dataTexts))
        local names = {}
        for i, tab in ipairs(built.values) do names[i] = tab.text end
        names = table.concat(names, ",")
        assert(names == expected, why .. ": " .. names)
        return M.cache.opt_colors
    end
    assert(P.SetMany(ID, { barIds = "1,2", bar1Name = "Mint", bar2Name = "Cherry", bar2StyleOverride = true }))
    local page = Tabs("Shared,Mint,Cherry", "first tabs")
    local clean, cleaned = P.Suite.DataTextCleanBarName, 0
    P.Suite.DataTextCleanBarName = function(...)
        cleaned = cleaned + 1
        return clean(...)
    end
    assert(P.Set(ID, "bar2BorderColor", "00ff00"))
    P.Suite.DataTextCleanBarName = clean
    assert(cleaned == 0, "a color write cleaned " .. cleaned .. " bar names")
    assert(Tabs("Shared,Mint,Cherry", "a color write") == page, "a color write rebuilt the page")
    assert(P.Set(ID, "bar2Name", "Berry") and Tabs("Shared,Mint,Berry", "a rename") ~= page)
    assert(M.Undo())
    Tabs("Shared,Mint,Cherry", "an undone rename")
    assert(M.SelectPage("suite_dataTexts"))
    assert(P.SetMany(ID, P.Suite.DataTextBarRemovalValues(P.S.Config(ID), 2)))
    Tabs("Shared,Mint", "a deleted bar")
    local again = P.Suite.DataTextBarCreationValues(P.S.Config(ID), 2)
    again.bar2Name = "Mango"
    assert(M.SelectPage("suite_dataTexts") and P.SetMany(ID, again))
    Tabs("Shared,Mint,Mango", "a new bar under the old id")
    assert(P.SetMany(ID, { barIds = "1,3", bar2Enabled = false, bar3Enabled = true, bar3Name = "Mango" }))
    Tabs("Shared,Mint,Mango", "a replacement with the same name")
    assert(built.values[3].value == "bar3", "a replacement kept the old tab target")
    P.W.SegmentTabs = segment
end

-- The Colors row and its picker snapshot must agree on which place owns the text mode.
do
    local mode = P.Suite.DataTextPlaceColorMode
    local block, modeKey = "bar3Slot12", "bar3Slot12TextColorMode"
    local palette, neighbor = Get("bar3CustomColors"), Get("bar3Slot1TextColorMode")
    local function Check(field, previous, cancel)
        local key = block .. field
        local rule = P.catalog[ID].rules[key]
        assert(P.S.SetMany(ID, { [modeKey] = previous, [key] = "112233" }))
        assert(M.SyncExternalHistoryState())
        local oldModeMark, oldColorMark = P.Edited(ID, modeKey), P.Edited(ID, key)
        local target = P.RuleColorTarget(ID, rule)
        local saved = assert(target.captureState())
        local steps = #M.historyUndo
        P.RuleRow("colors", ID, rule).set(.2, .8, .4)
        assert(Get(key) == "33cc66" and Get(modeKey) == mode.CUSTOM, "Colors left " .. key .. " inactive")
        local data = P.S.Config(ID)
        local style = P.Suite.DataTextSlotStyle(P.Suite.DataTextEffectiveStyle(data, 3), data, block)
        assert(style[field == "LabelColor" and "labelColor" or "valueColor"] == "33cc66")
        assert(Get("bar3CustomColors") == palette and Get("bar3Slot1TextColorMode") == neighbor)
        assert(P.Edited(ID, key) and P.Edited(ID, modeKey) and #M.historyUndo == steps + 1)
        if cancel then target.restoreState(saved) else assert(M.Undo()) end
        assert(Get(key) == "112233" and Get(modeKey) == previous, "Colors failed to restore " .. key)
        assert(P.Edited(ID, modeKey) == oldModeMark and P.Edited(ID, key) == oldColorMark)
    end
    Check("LabelColor", mode.BAR_DEFAULT, true)
    Check("ValueColor", mode.CLASS, false)
    Check("ValueColor", mode.DYNAMIC, true)
end

print("Data Bars looks, presets, places, undo and navigation PASS", arg[2], arg[3])
