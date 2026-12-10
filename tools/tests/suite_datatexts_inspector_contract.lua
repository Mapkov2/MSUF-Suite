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
assert(labels.place1 == P.Tr("Place %d"):format(1) .. " \194\183 " .. P.Tr("Clock"), "place 1 is not named with its data: "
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
local clockName = P.Tr("Place %d"):format(1) .. " \194\183 " .. P.Tr("Clock")
assert(Select("place1").title:GetText() == clockName, "the breadcrumb does not name the place's data: "
    .. tostring(Ui().inspector.title:GetText()))
local hit = mod.search.Query("clock", "bar1").parts[1]
assert(hit and hit.partKey == "place1" and hit.label == clockName, "the page search does not find the place by its data")
assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.gold }))
mw:RunTimers(1000)
local goldName = P.Tr("Place %d"):format(1) .. " \194\183 " .. P.Tr("Gold")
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
print("DataTexts inspector PASS")
