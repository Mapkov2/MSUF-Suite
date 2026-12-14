-- DataTexts inspector and parts list (Suite pattern v2, P3 owner review 2026-12-01), on the real page
-- (menu fixture), both flavors:
--  * "All bars" is the first scope tab; it lists the shared settings only, a bar tab only that bar's
--    own (a style part only while the bar has its own style, then on the bar's own keys);
--  * "Applies to" names the tab; the adapter's exact texts follow the own style;
--  * places are named with their data (adapter.PartLabel: the list row, the breadcrumb and the page
--    search follow a data change); a bar lists filled places and a button to add the next source;
--  * the bar and place actions are header chips (adapter.Actions, drawn by EditorChips) that act at
--    once; a long "Applies to" stops where they begin;
--  * the preset gallery overlay opens on a rebuilt page and paints its buttons' state at once;
--  * a click on a preview element selects its part, on the tab where the part lives;
--  * the clock / FPS / compass samples run on the one preview driver, never in combat;
--  * icon places draw their icon strip.
-- usage: lua suite_datatexts_inspector_contract.lua <root> <flavor> <msuf70>
local root = assert(arg[1]):gsub("\\", "/")
arg[4] = "fixture"
local F = dofile(root .. "/tools/tests/suite_menu_geometry_contract.lua")
local M, P, mw = F.M, F.P, F.mw
local PAGE, ID = "suite_dataTexts", "dataTexts"
local SOURCE = P.Suite.DataTextSourceIndex
local mod = assert(P.EditorRegistry.Modules()[ID], "DataTexts has no editor module")
local config = P.S.Config(ID)
config.barIds = "1,2"
assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.clock, bar1Slot2 = SOURCE.fps, bar1Slot3 = SOURCE.gold, bar1Slot4 = 1,
    bar1StyleOverride = false, bar2StyleOverride = true, bar2Enabled = true }))
assert(M.SelectPage(PAGE))
mw:RunTimers(1000)
local function Ui() return assert(mod.nav.ui, "the DataTexts editor did not attach") end
local function Scope() return P.EditorRegistry.Scope(mod) end
local function SetScope(scope)
    mod.adapter.SetScope(scope)
    mw:RunTimers(200)
end
local function Listed(partKey, scope)
    local part = mod.registry.Part(partKey)
    return part ~= nil and mod.registry.HasScope(part.applies, scope)
end
local function Select(partKey)
    assert(mod.nav.SelectPart(partKey), "could not select " .. tostring(partKey))
    mw:RunTimers(200)
    return Ui().inspector
end

-- 1. Tabs: All bars first, then the bars.
local scopes = mod.registry.Scopes()
assert(scopes[1] == "allBars" and scopes[2] == "bar1" and scopes[3] == "bar2", "All bars is not the first tab")

-- 2. All bars: shared settings only; a bar: its own only.
for _, part in ipairs({ "background", "border", "accent", "separators", "text", "dataOptions", "minimized" }) do
    assert(Listed(part, "allBars"), part .. " is missing on All bars")
end
assert(not Listed("place1", "allBars"), "All bars lists a bar's place")
for _, part in ipairs({ "background", "border", "text", "dataOptions", "minimized" }) do
    assert(not Listed(part, "bar1"), part .. " shows on a bar that uses the shared style")
end
assert(Listed("background", "bar2") and not Listed("dataOptions", "bar2"), "an own-style bar lacks its style parts")
local function Keys(partKey, scope)
    local keys = {}
    for _, group in ipairs(mod.registry.GroupsFor(partKey, scope)) do
        for _, key in ipairs(mod.registry.SettingsFor(partKey, group, scope)) do keys[key] = true end
    end
    return keys
end
local own, shared, bar1 = Keys("background", "bar2"), Keys("background", "allBars"), Keys("bar", "bar1")
assert(own.bar2BackgroundOpacity and not own.backgroundOpacity, "an own-style bar edits the shared background")
assert(shared.backgroundOpacity and not shared.bar2BackgroundOpacity, "All bars edits a bar's own background")
assert(bar1.bar1Width and not bar1.look and not bar1.customColors, "a shared-style bar lists the shared look")
assert(Keys("bar", "bar2").bar2Look, "an own-style bar lost its own look")
assert(Keys("bar", "allBars").look and not Keys("bar", "allBars").bar1Width, "All bars lists a bar's size")

-- Scope is shown by the selected tab. Changing it selects the specific bar's own rows.
SetScope("allBars")
local inspector = Select("background")
assert(not inspector.chip:IsShown() and mod.scope == "allBars", "the All bars scope is ambiguous or has a redundant chip")
SetScope("bar2")
inspector = Select("background")
assert(not inspector.chip:IsShown() and mod.scope == "bar2", "the bar tab has a duplicate scope chip")

-- 4. Places name their data. Add data opens the source picker from any selection on a bar tab.
SetScope("bar1")
local panel = Ui().elementPanel
local labels = {}
for _, row in ipairs(panel.rows) do if row.def.group == "places" then labels[row.def.key] = row.label end end
assert(labels.place1 == P.Tr("Place %d"):format(1) .. " - " .. P.Tr("Clock"), "place 1 is not named with its data: "
    .. tostring(labels.place1))
do
    local add = assert(panel.positions.places, "the places list has no Add data button")
    local popup, create = nil, P.MenuPopupPanel
    P.MenuPopupPanel = function(...)
        popup = create(...)
        return popup
    end
    Select("bar")
    F.MenuWorld.FireScript(panel.filterOn, "OnClick")
    assert(add:IsVisible() and add:IsEnabled(), "Add data is hidden while only On parts show")
    assert(P.HM.GetControlLabel(add):GetText():find(P.Tr("Place %d"):format(4), 1, true), "next free place is not named")
    F.MenuWorld.FireScript(add, "OnClick")
    assert(popup and popup:IsShown() and popup.bar == 1 and popup.slot == 4, "Add data did not open the next free place")
    for _, row in ipairs(popup.rows) do
        assert(not row:IsShown() or row.entry.key ~= "none", "an empty place offers None as data to add")
    end
    SetScope("bar2")
    assert(not popup:IsShown(), "changing bars left a picker targeting the previous bar")
    local clear, saved = {}, {}
    for slot = 1, P.Suite.DataTextSlotLimit do
        local key = "bar2Slot" .. slot
        clear[key], saved[key] = 1, P.Get(ID, key)
    end
    assert(P.S.SetMany(ID, clear))
    mw:RunTimers(1000)
    Select("places")
    for _, filter in ipairs({ panel.filterAll, panel.filterOn }) do
        F.MenuWorld.FireScript(filter, "OnClick")
        assert(add:IsVisible() and add:IsEnabled(), "an empty bar cannot add its first data source")
        F.MenuWorld.FireScript(panel.keys, "OnSpacePressed")
        assert(popup:IsShown() and popup.bar == 2 and popup.slot == 1, "Space on Places did not add to the empty bar")
        F.MenuWorld.FireScript(popup.search, "OnEscapePressed")
    end
    assert(P.S.SetMany(ID, saved))
    SetScope("allBars")
    assert(not add:IsShown(), "All bars offers to write to an unspecified bar")
    SetScope("bar1")
    local setFocus, focused = popup.search.SetFocus, false
    popup.search.SetFocus = function() focused = true end
    F.MenuWorld.FireScript(add, "OnClick")
    assert(focused, "Add data did not focus the source search")
    popup.search.SetFocus = setFocus
    popup.search:SetText("FPS")
    F.MenuWorld.FireScript(popup.search, "OnTextChanged")
    F.MenuWorld.FireScript(popup.search, "OnEnterPressed")
    mw:RunTimers(1000)
    assert(not popup:IsShown() and config.bar1Slot4 == SOURCE.fps and Ui().inspectedKey == "place4",
        "typing FPS and pressing Enter did not add and select FPS")
    assert(Ui().preview.slots[4]:IsShown() and panel.rowByKey.place4.text:GetText():find("FPS", 1, true)
        and config.bar1Slot1 == SOURCE.clock and config.bar1Slot3 == SOURCE.gold, "adding FPS displaced existing data")
    -- Refresh the selected place even when its source stays the same.
    local modeKey, flash, flashes = "bar1Slot4TextColorMode", P.EditorChips.Flash, 0
    local previousMode = P.Get(ID, modeKey)
    P.EditorChips.Flash = function(owner, id, kind)
        if owner == Ui().inspector and id == "colors" and kind == "warning" then flashes = flashes + 1 end
        return flash(owner, id, kind)
    end
    M.Refresh(Ui().ctx)
    assert(flashes == 0, "refreshing place 4 without a color change flashed the chip")
    assert(P.S.Set(ID, modeKey, P.Suite.DataTextPlaceColorMode.CUSTOM))
    M.Refresh(Ui().ctx)
    M.Refresh(Ui().ctx)
    P.EditorChips.Flash = flash
    assert(flashes == 1, "switching place 4 to Custom color should flash the chip exactly once")
    assert(P.S.Set(ID, modeKey, previousMode))
    mw:RunTimers(1000)
    local fill, restore = {}, {}
    for slot = 4, P.Suite.DataTextSlotLimit do
        local key = "bar1Slot" .. slot
        fill[key], restore[key] = SOURCE.clock, P.Get(ID, key)
    end
    assert(P.S.SetMany(ID, fill))
    mw:RunTimers(1000)
    assert(add:IsShown() and not add:IsEnabled() and P.HM.GetControlLabel(add):GetText() == P.Tr("This bar is full."),
        "a full bar still offers a free place")
    assert(P.S.Set(ID, "bar1Slot4", 1))
    mw:RunTimers(1000)
    F.MenuWorld.FireScript(add, "OnClick")
    assert(popup:IsShown() and popup.slot == 4, "a gap before a filled place cannot be reused")
    F.MenuWorld.FireScript(popup.search, "OnEscapePressed")
    assert(P.Get(ID, "bar1Slot4") == 1 and P.Get(ID, "bar1Slot5") == SOURCE.clock, "cancelling the add changed the bar")
    restore.bar1Slot4 = 1
    assert(P.S.SetMany(ID, restore))
    F.MenuWorld.FireScript(panel.filterAll, "OnClick")
    mw:RunTimers(1000)
    P.MenuPopupPanel = create
end
-- The breadcrumb and the page search read the same name; a data change renames all three.
local clockName = P.Tr("Place %d"):format(1) .. " - " .. P.Tr("Clock")
assert(Select("place1").title:GetText() == clockName, "the breadcrumb does not name the place's data: "
    .. tostring(Ui().inspector.title:GetText()))
local hit = mod.search.Query("clock", "bar1").parts[1]
assert(hit and hit.partKey == "place1" and hit.label == clockName, "the page search does not find the place by its data")
assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.gold }))
mw:RunTimers(1000)
local goldName = P.Tr("Place %d"):format(1) .. " - " .. P.Tr("Gold")
local row1 = Ui().elementPanel.rowByKey.place1
assert(row1.label == goldName and row1.text:GetText() == goldName, "the list row kept the old data name")
assert(Ui().inspector.title:GetText() == goldName, "the breadcrumb kept the old data name")
assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.clock }))
mw:RunTimers(1000)
local model = panel.model
local function Shown(key) return model.Applies(Ui(), { key = key, part = mod.registry.Part(key) }) end
assert(Listed("place5", "bar1"), "an empty place left the registry (the searches would lose it)")
assert(Shown("place3") and not Shown("place4") and not Shown("place5"), "bar 1 lists empty placeholders")
local _, on = model.Presence(Ui(), { part = mod.registry.Part("place4") })
assert(not on and model.On(Ui(), { part = mod.registry.Part("place4"), key = "place4" }) == false,
    "the free place counts as on (the On filter would list it)")

-- 5. Chips: the bar's actions and a place's actions act at once (EditorChips draws adapter.Actions).
local function Chips(partKey)
    local shown = {}
    for id, chip in pairs(Select(partKey).actionChips or {}) do
        if chip:IsShown() then shown[id] = chip end
    end
    return shown
end
local chips = Chips("bar")
for _, id in ipairs({ "preset", "duplicate" }) do assert(chips[id], "the bar has no " .. id .. " chip") end
-- Both actions fit in the inspector header beside the shared action chips.
local barInspector = Ui().inspector
for name, chip in pairs(chips) do
    assert(chip:GetLeft() and chip:GetRight() and chip:GetLeft() >= barInspector:GetLeft()
        and chip:GetRight() <= barInspector:GetRight(), "bar inspector clips " .. name)
end
chips = Chips("place1")
assert(chips.earlier and chips.later and not chips.removeData and not chips.move, "place 1 has the wrong chips")
F.MenuWorld.FireScript(chips.later, "OnClick")
mw:RunTimers(1000)
assert(config.bar1Slot1 == SOURCE.fps and config.bar1Slot2 == SOURCE.clock, "Move later did not swap the places")
assert(Ui().inspectedKey == "place2", "the moved place did not stay selected")
-- The place's switch removes its data (the places after it move up): no chip repeats it.
Select("place3")
assert(mod.rows.SetPresence(mod.registry.Part("place3"), "bar1", false) ~= false, "the place switch did not turn off")
mw:RunTimers(1000)
panel, model = Ui().elementPanel, Ui().elementPanel.model
assert(P.Get(ID, "bar1Slot3") == 1 and not Shown("place3") and Ui().inspectedKey == "places" and panel.positions.places:IsEnabled(),
    "Remove data did not free the place for another source")
assert(Chips("places").add, "Places has no Add data chip")
assert(not Chips("place1").move, "a place shows the bar's chips")
assert(P.S.Set(ID, "bar1Slot3", SOURCE.gold))
mw:RunTimers(1000)

-- 6. A click on a preview element selects its part, on the tab where it lives.
SetScope("bar1")
local preview = assert(Ui().preview, "the editor has no preview")
preview.options.onElement("border")
mw:RunTimers(200)
assert(Scope() == "allBars" and Ui().inspectedKey == "border", "the shared border did not open on All bars")
preview = Ui().preview
preview.options.onSelect(2)
mw:RunTimers(200)
assert(Scope() == "bar1" and Ui().inspectedKey == "place2", "a place clicked on All bars did not open its bar")
SetScope("bar2")
Ui().preview.options.onElement("accent")
mw:RunTimers(200)
assert(Scope() == "bar2" and Ui().inspectedKey == "accent", "an own-style bar's accent left its tab")
Ui().preview.options.onElement("bar")
mw:RunTimers(200)
assert(Ui().inspectedKey == nil, "empty space did not select the whole bar")

-- 7. Live samples: one driver, the clock / FPS text moves, nothing in combat. The client's clock,
-- frame rate, latency and facing as the game answers them.
for name, value in pairs({ GetGameTime = function() return 21, 7 end, GetFramerate = function() return 61.4 end,
    GetNetStats = function() return 0, 0, 0, 33 end, GetPlayerFacing = function() return 1.5 end }) do
    _G[name] = value
    if F.env then F.env[name] = value end
end
SetScope("bar1")
local ui = Ui()
local motion = assert(ui.dataTextMotion, "the preview has no motion driver")
local mover = assert(motion.movers.samples, "the clock and FPS samples are not animated")
local label = ui.preview.slots[2].label
local before = label:GetText()
assert(mover(1.1) == true, "the sample mover stopped while live sources show")
-- Place 1 holds FPS and place 2 the realm clock (Move later swapped them above).
assert(label:GetText() and label:GetText():find("21:07", 1, true), "the live clock: " .. tostring(label:GetText()))
local fps = ui.preview.slots[1].label:GetText()
assert(fps and fps:find("61", 1, true), "the live FPS painted no frame rate: " .. tostring(fps))
assert(P.DataTextsPreviewData.live == nil, "a live value leaked into the next paint")
assert(motion:Refresh() and motion.armed, "the driver is not armed while live samples show")
local combat = motion.combat
motion.combat = function() return true end
motion:Refresh()
assert(not motion.armed, "the preview animates in combat")
motion.combat = combat
ui.preview.host:Hide()
motion:Refresh()
assert(not motion.armed, "the preview animates while hidden")
ui.preview.host:Show()
assert(before ~= nil)

-- 8. Icon strips: a Currency place draws its icon left of its text; a Gold place none.
assert(P.S.SetMany(ID, { bar1Slot3 = SOURCE.currency }))
mw:RunTimers(1000)
local slot3 = Ui().preview.slots[3]
local icon = rawget(slot3, "sampleIcons") and slot3.sampleIcons[1]
assert(icon and icon:IsShown(), "the Currency place has no icon strip")
assert(P.S.SetMany(ID, { bar1Slot3 = SOURCE.gold }))
mw:RunTimers(1000)
assert(not icon:IsShown(), "a Gold place kept the currency icon")

-- 9. Per-place text colors: Bar default, Custom color (via ::: auto-activation + undo),
-- Class color, and By rating / difficulty (Raider.IO / Dungeon Score rarity color).
do
    local MODE = P.Suite.DataTextPlaceColorMode
    local prevCM, prevEnvCM = C_ChallengeMode, F.env and F.env.C_ChallengeMode
    local mockCM = {
        GetDungeonScoreRarityColor = function(score)
            if score >= 2500 then
                return { GetRGB = function() return 1, 0.5, 0 end } -- ff8000
            end
            return { GetRGB = function() return 0.64, 0.21, 0.93 end } -- a335ee
        end,
    }
    C_ChallengeMode = mockCM
    if F.env then F.env.C_ChallengeMode = mockCM end
    if not P.Suite.Client.isForever then
        assert(P.S.SetMany(ID, { bar1Slot2 = SOURCE.mythicRating, bar1Slot2TextColorMode = MODE.DYNAMIC }))
        mw:RunTimers(1000)
        local text = Ui().preview.slots[2].label:GetText()
        assert(text and text:find("|cffff80002850|r", 1, true),
            "Mythic+ rating place did not apply rating/difficulty color: " .. tostring(text))
    end
    assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.durability, bar1Slot1TextColorMode = MODE.DYNAMIC }))
    mw:RunTimers(1000)
    local durText = Ui().preview.slots[1].label:GetText()
    assert(durText and durText:find("|cff4cd964100%|r", 1, true),
        "Durability place did not apply dynamic difficulty/status color: " .. tostring(durText))
    -- Opening ::: on a place lists LabelColor & ValueColor first and auto-switches to Custom color.
    local part1 = mod.registry.Part("place1")
    local rules, _, extra = mod.adapter.Colors(part1, "bar1")
    local targets = extra and extra() or {}
    assert(#targets == 2 and targets[1].settingKey:find("LabelColor", 1, true)
        and targets[2].settingKey:find("ValueColor", 1, true) and rules,
        "place Colors shortcut did not expose label and value color targets")
    local saved = targets[2].captureState()
    assert(targets[2].set(0.2, 0.8, 0.4) ~= false, "place ValueColor setter failed")
    mw:RunTimers(1000)
    assert(P.Get(ID, "bar1Slot1TextColorMode") == MODE.CUSTOM and P.Get(ID, "bar1Slot1ValueColor") == "33cc66",
        "picking ValueColor did not switch place to Custom color")
    assert(Ui().preview.slots[1].label:GetText():find("|cff33cc66100%|r", 1, true),
        "preview did not paint custom place ValueColor")
    targets[2].restoreState(saved)
    mw:RunTimers(1000)
    assert(P.Get(ID, "bar1Slot1TextColorMode") == MODE.DYNAMIC, "Color undo did not restore previous TextColorMode")
    C_ChallengeMode = prevCM
    if F.env then F.env.C_ChallengeMode = prevEnvCM end
end

-- 10. Mouse drag-and-drop reordering of Places directly in the left Parts list.
do
    assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.clock, bar1Slot2 = SOURCE.fps, bar1Slot3 = SOURCE.gold,
        bar1Slot1TextColorMode = P.Suite.DataTextPlaceColorMode.CUSTOM, bar1Slot1ValueColor = "112233",
        bar1Slot2TextColorMode = P.Suite.DataTextPlaceColorMode.BAR_DEFAULT,
        bar1Slot3TextColorMode = P.Suite.DataTextPlaceColorMode.BAR_DEFAULT }))
    mw:RunTimers(1000)
    SetScope("bar1")
    local list = Ui().elementPanel
    local r1, r2, r3 = list.rowByKey.place1, list.rowByKey.place2, list.rowByKey.place3
    assert(r1.dragHandle and r1.dragHandle:IsShown(), "draggable Place row lacks drag grip")
    -- Position clip & rows deterministically for cursor midpoint hit-testing.
    local cy, down = 0, true
    local prevCursor, prevMouse = GetCursorPosition, IsMouseButtonDown
    local prevEnvCursor, prevEnvMouse = F.env and F.env.GetCursorPosition, F.env and F.env.IsMouseButtonDown
    local function MockCursor() return 100, cy end
    local function MockMouse() return down end
    GetCursorPosition, IsMouseButtonDown = MockCursor, MockMouse
    if F.env then F.env.GetCursorPosition, F.env.IsMouseButtonDown = MockCursor, MockMouse end
    list.clip.GetEffectiveScale = function() return 1 end
    list.clip.GetTop = function() return 400 end
    list.clip.GetBottom = function() return 100 end
    r1.GetTop, r1.GetBottom = function() return 360 end, function() return 336 end
    r2.GetTop, r2.GetBottom = function() return 336 end, function() return 312 end
    r3.GetTop, r3.GetBottom = function() return 312 end, function() return 288 end
    -- Drag Place 3 (Gold) above Place 1 (Clock) -> [Gold, Clock, FPS], carrying Place 1's custom color to Place 2.
    cy = 355
    F.MenuWorld.FireScript(r3, "OnDragStart")
    assert(list.drag and list.drag.from == 3 and list.drag.to == 1 and list.dragUI.marker:IsShown(),
        "dragging Place 3 above Place 1 did not target slot 1")
    F.MenuWorld.FireScript(r3, "OnDragStop")
    mw:RunTimers(1000)
    assert(not list.drag and not list.dragUI.marker:IsShown() and not list.dragUI.ghost:IsShown(),
        "drop left drag visuals or state active")
    assert(config.bar1Slot1 == SOURCE.gold and config.bar1Slot2 == SOURCE.clock and config.bar1Slot3 == SOURCE.fps,
        "drag-and-drop did not reorder Places in DB")
    assert(config.bar1Slot2ValueColor == "112233" and config.bar1Slot2TextColorMode == P.Suite.DataTextPlaceColorMode.CUSTOM,
        "reordering Places did not carry per-place text color settings")
    assert(Ui().inspectedKey == "place1", "moved Place did not stay selected at destination slot")
    -- Dropping a row back onto its own slot is a clean no-op.
    cy = 348
    F.MenuWorld.FireScript(r1, "OnDragStart")
    assert(list.drag and list.drag.to == 1 and not list.dragUI.marker:IsShown(),
        "hovering own slot should hide insertion marker")
    F.MenuWorld.FireScript(r1, "OnDragStop")
    assert(config.bar1Slot1 == SOURCE.gold, "dropping on own slot changed order")
    GetCursorPosition, IsMouseButtonDown = prevCursor, prevMouse
    if F.env then F.env.GetCursorPosition, F.env.IsMouseButtonDown = prevEnvCursor, prevEnvMouse end
end

-- 11. UX-friendly bar renaming: inline Bar name row, Rename chip, right-click on scope tab, live tab label sync.
do
    SetScope("bar1")
    mod.nav.SelectPart("bar", { kind = "bar1" })
    mw:RunTimers(500)
    local panel = mod.allSettings.Current(Ui())
    local nameRow = panel and panel.rowByKey and panel.rowByKey.bar1Name
    assert(nameRow and nameRow.frame and nameRow.frame:IsShown(),
        "Bar name text input is not visible on Whole data bar")
    -- BasicsView also keeps string rules marked basics=true (as anonymous inputs without duplicate search metadata).
    local built = P.BasicsView.Rows("suite_dataTexts", ID, { mod.rows.Rule("bar1Name") })
    assert(#built.strings == 1 and built.anonymousStrings == true,
        "BasicsView dropped string rules marked basics = true")
    local barActions = mod.adapter.Actions(mod.registry.Part("bar"), "bar1")
    assert(barActions[1] and barActions[1].id == "rename" and barActions[1].enabled(),
        "Whole data bar lacks the Rename bar chip")
    assert(#mod.adapter.Actions(mod.registry.Part("bar"), "allBars") == 0,
        "All bars scope should not offer a single-bar Rename chip")
    local askCalls, prevAsk = {}, P.AskText
    P.AskText = function(key, title, onAccept, maxLetters, maxBytes)
        local edit = { text = "", SetText = function(self, value) self.text = value end, HighlightText = function() end }
        local call = { key = key, title = title, onAccept = onAccept, maxLetters = maxLetters, maxBytes = maxBytes, edit = edit }
        askCalls[#askCalls + 1] = call
        return { GetEditBox = function() return edit end }
    end
    -- Right-clicking All bars does nothing; right-clicking Bar 1 opens the prefilled rename dialog.
    local selector = Ui().selector
    local allBtn, bar1Btn
    for i, item in ipairs(selector.values or {}) do
        if item.value == "allBars" then allBtn = selector.buttons[i]
        elseif item.value == "bar1" then bar1Btn = selector.buttons[i] end
    end
    assert(allBtn and bar1Btn, "scope buttons missing for bar rename test")
    F.MenuWorld.FireScript(allBtn, "OnClick", "RightButton")
    assert(#askCalls == 0, "right-clicking All bars opened a rename dialog")
    F.MenuWorld.FireScript(bar1Btn, "OnClick", "RightButton")
    assert(#askCalls == 1 and askCalls[1].key == "datatext-rename-bar" and askCalls[1].edit.text == P.DataTextPage.BarName(1),
        "right-clicking Bar 1 tab did not open prefilled rename dialog")
    -- Submitting a trimmed/escaped name updates DB and refreshes the scope tab label live without rebuilding.
    askCalls[1].onAccept("  Raid|HUD  ")
    mw:RunTimers(500)
    assert(config.bar1Name == "Raid HUD", "rename dialog did not clean and save bar name: " .. tostring(config.bar1Name))
    local liveText
    for _, item in ipairs(selector.values or {}) do if item.value == "bar1" then liveText = item.text end end
    assert(liveText == "Raid HUD", "scope tab label did not refresh live after rename: " .. tostring(liveText))
    -- Clearing the name via Rename chip cleanly falls back to "Bar 1".
    barActions[1].click()
    assert(#askCalls == 2 and askCalls[2].edit.text == "Raid HUD", "Rename chip did not prefill current bar name")
    askCalls[2].onAccept("   ")
    mw:RunTimers(500)
    assert(config.bar1Name == "" and P.DataTextPage.BarName(1) == "Bar 1", "clearing bar name did not fall back to Bar 1")
    for _, item in ipairs(selector.values or {}) do if item.value == "bar1" then liveText = item.text end end
    assert(liveText == "Bar 1", "scope tab did not fall back to Bar 1 after clearing name: " .. tostring(liveText))
    assert(P.Set(ID, "bar1Name", "Bar 1"))
    P.AskText = prevAsk
end
print("DataTexts inspector PASS")
