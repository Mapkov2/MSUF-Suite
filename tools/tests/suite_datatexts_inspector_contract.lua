-- DataTexts inspector and parts list (Suite pattern v2, P3 owner review 2026-12-01), on the real page
-- (menu fixture), both flavors:
--  * "All bars" is the first scope tab; it lists the shared settings only, a bar tab only that bar's
--    own (a style part only while the bar has its own style, then on the bar's own keys);
--  * "Applies to" names the tab; the adapter's exact texts follow the own style;
--  * numbered places, source heading and search follow a data change. Only occupied places and + are listed.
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

-- 4. The numbered list in Places owns Add data and the selected source.
SetScope("bar1")
local panel = Ui().elementPanel
local function List()
    local current = mod.allSettings.Current(Ui())
    local slot = P.DataTextsPlaces.Selected(Ui(), P.DataTextsRegistry.Bar())
    local row = current.rowByKey[Scope() .. "Slot" .. slot]
    assert(row and row.frame:IsVisible(), "selected source hidden " .. Scope() .. " " .. slot)
    return assert(row.places)
end
Select("place1")
assert(List().slots[1].name:GetText() == P.Tr("Clock") and List().slots[1].value:GetText() == "1", "place 1 lost its name")
assert(panel.rowByKey["home:places"] and not panel.filterOn and not panel.globalRow, "expected flat homes")
do
    local add = List().add
    assert(add._msuf2Role == "success", "the Add data tile is not green")
    local popup, create = nil, P.MenuPopupPanel
    P.MenuPopupPanel = function(...)
        popup = create(...)
        return popup
    end
    assert(add:IsVisible() and add:IsEnabled(), "Add data is hidden")
    assert(add.hint:find(P.Tr("Place %d"):format(4), 1, true), "next free place is not named")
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
    add = List().add
    assert(add:IsVisible() and add:IsEnabled(), "an empty bar cannot add its first data source")
    F.MenuWorld.FireScript(panel.keys, "OnSpacePressed")
    assert(popup:IsShown() and popup.bar == 2 and popup.slot == 1, "Space on Places did not add to the empty bar")
    F.MenuWorld.FireScript(popup.search, "OnEscapePressed")
    assert(P.S.SetMany(ID, saved))
    SetScope("allBars")
    assert(not add:IsVisible(), "All bars offers to write to an unspecified bar")
    SetScope("bar1")
    Select("place1")
    add = List().add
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
    assert(Ui().preview.slots[4]:IsShown() and List().slots[4].name:GetText():find("FPS", 1, true)
        and config.bar1Slot1 == SOURCE.clock and config.bar1Slot3 == SOURCE.gold, "adding FPS displaced existing data")
    -- Refresh the selected place even when its source stays the same.
    local modeKey, flash, flashes = "bar1Slot4TextColorMode", P.EditorHomesList.FlashColor, 0
    local previousMode = P.Get(ID, modeKey)
    P.EditorHomesList.FlashColor = function(group, key, ...)
        if key == "bar1Slot4ValueColor" and group.header.colorDots:IsVisible() then flashes = flashes + 1 end
        return flash(group, key, ...)
    end
    M.Refresh(Ui().ctx)
    assert(flashes == 0, "refreshing place 4 without a color change flashed the color dots")
    assert(P.S.Set(ID, modeKey, P.Suite.DataTextPlaceColorMode.CUSTOM))
    M.Refresh(Ui().ctx)
    M.Refresh(Ui().ctx)
    P.EditorHomesList.FlashColor = flash
    assert(flashes == 1, "switching place 4 to Custom color should flash the color dots exactly once")
    assert(P.S.Set(ID, modeKey, previousMode))
    mw:RunTimers(1000)
    local fill, restore = {}, {}
    for slot = 4, P.Suite.DataTextSlotLimit do
        local key = "bar1Slot" .. slot
        fill[key], restore[key] = SOURCE.clock, P.Get(ID, key)
    end
    assert(P.S.SetMany(ID, fill))
    mw:RunTimers(1000)
    add = List().add
    assert(add:IsVisible() and not add:IsEnabled() and add.hint == P.Tr("This bar is full."),
        "a full bar still offers a free place")
    assert(P.S.Set(ID, "bar1Slot4", 1))
    mw:RunTimers(1000)
    F.MenuWorld.FireScript(add, "OnClick")
    assert(popup:IsShown() and popup.slot == 4, "a gap before a filled place cannot be reused")
    F.MenuWorld.FireScript(popup.search, "OnEscapePressed")
    assert(P.Get(ID, "bar1Slot4") == 1 and P.Get(ID, "bar1Slot5") == SOURCE.clock, "cancelling the add changed the bar")
    restore.bar1Slot4 = 1
    assert(P.S.SetMany(ID, restore))
    mw:RunTimers(1000)
    P.MenuPopupPanel = create
end
-- The title is the home. The source name appears in the numbered list, heading and page search.
local clockName = P.Tr("Place %d"):format(1) .. " - " .. P.Tr("Clock")
assert(Select("place1").title:GetText() == P.Tr("Places") and List().heading:GetText() == P.Tr("Clock"))
local hit = mod.search.Query("clock", "bar1").parts[1]
assert(hit and hit.partKey == "place1" and hit.label == clockName, "the page search does not find the place by its data")
assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.gold }))
mw:RunTimers(1000)
local goldName = P.Tr("Place %d"):format(1) .. " - " .. P.Tr("Gold")
assert(List().slots[1].name:GetText() == P.Tr("Gold") and List().heading:GetText() == P.Tr("Gold"), "old place label")
assert(mod.registry.Label(mod.registry.Part("place1"), "bar1") == goldName, "old search label")
assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.clock }))
mw:RunTimers(1000)
local function Shown(slot) return List().slots[slot]:IsVisible() end
assert(Listed("place5", "bar1"), "an empty place left the registry (the searches would lose it)")
assert(Shown(3) and not Shown(4) and not Shown(5), "bar 1 lists empty placeholders")
local _, on = mod.rows.Presence(mod.registry.Part("place4"), "bar1")
assert(on == false, "the free place counts as on")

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
-- The selected source's Remove data button invokes the same presence write.
Select("place3")
assert(List().remove:IsVisible())
F.MenuWorld.FireScript(List().remove, "OnClick")
mw:RunTimers(1000)
assert(P.Get(ID, "bar1Slot3") == 1 and not Shown(3) and Ui().inspectedKey == "places" and List().add:IsEnabled(),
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
Ui().preview.options.onElement("bagBadge")
local badge = mod.allSettings.Current(Ui()).rowByKey.bar2BagBadge
assert(badge and badge.frame:IsVisible() and Ui().inspectedKey == "bagBadge", "preview did not open the bag medallion section")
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
    -- Both jumps reach the same picker, with only the selected place's targets.
    local targets, dots = {}, nil
    for i, suffix in ipairs({ "LabelColor", "ValueColor" }) do
        local key = "bar1Slot1" .. suffix
        assert(mod.nav.Reveal(key, { quiet = true }), key)
        local panel = mod.allSettings.Current(Ui())
        assert(not panel.rowByKey[key] and panel.rowByKey.bar1Slot1TextColorMode.frame:IsVisible(), key)
        local _, group = mod.allSettings.Reveal(Ui(), key, { quiet = true })
        assert(group.header.colorDots:IsVisible() and (not dots or dots == group.header.colorDots), key)
        dots = group.header.colorDots
    end
    local open = P.W.OpenContextColors
    P.W.OpenContextColors = function(_, _, list)
        for _, target in ipairs(list) do
            assert(target.settingKey:find("^msufsuite%.dataTexts%.bar1Slot1%u"), "another place in the picker")
            if target.settingKey == "msufsuite.dataTexts.bar1Slot1LabelColor" then targets[1] = target end
            if target.settingKey == "msufsuite.dataTexts.bar1Slot1ValueColor" then targets[2] = target end
        end
    end
    F.MenuWorld.FireScript(dots, "OnClick", "LeftButton")
    P.W.OpenContextColors = open
    assert(targets[1] and targets[2], "place colors must share a picker")
    local saved = assert(targets[2].captureState(), "the picker keeps no state")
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

-- 10. Mouse drag-and-drop reordering of Places in the numbered Places list.
do
    assert(P.S.SetMany(ID, { bar1Slot1 = SOURCE.clock, bar1Slot2 = SOURCE.fps, bar1Slot3 = SOURCE.gold,
        bar1Slot1TextColorMode = P.Suite.DataTextPlaceColorMode.CUSTOM, bar1Slot1ValueColor = "112233",
        bar1Slot2TextColorMode = P.Suite.DataTextPlaceColorMode.BAR_DEFAULT,
        bar1Slot3TextColorMode = P.Suite.DataTextPlaceColorMode.BAR_DEFAULT }))
    mw:RunTimers(1000)
    SetScope("bar1")
    Select("place1")
    local list = List()
    local r1, r3 = list.slots[1], list.slots[3]
    assert(r1:IsVisible() and r1:GetScript("OnDragStart"), "place has no drag handler")
    list.host.IsMouseOver = function() return true end
    r1.IsMouseOver = function() return true end
    F.MenuWorld.FireScript(r3, "OnDragStart")
    F.MenuWorld.FireScript(r1, "OnEnter")
    assert(list.drag and list.drag.source == r3 and list.drag.target == r1 and list.dropMarker:IsShown(),
        "dragging Place 3 above Place 1 did not target slot 1")
    F.MenuWorld.FireScript(r3, "OnDragStop")
    mw:RunTimers(1000)
    assert(not list.drag and not list.dropMarker:IsShown() and r3:GetAlpha() == 1, "drop left drag visuals or state active")
    assert(config.bar1Slot1 == SOURCE.gold and config.bar1Slot2 == SOURCE.clock and config.bar1Slot3 == SOURCE.fps,
        "drag-and-drop did not reorder Places in DB")
    assert(config.bar1Slot2ValueColor == "112233" and config.bar1Slot2TextColorMode == P.Suite.DataTextPlaceColorMode.CUSTOM,
        "reordering Places did not carry per-place text color settings")
    assert(Ui().inspectedKey == "place1", "moved Place did not stay selected at destination slot")
    -- Dropping a row back onto its own slot is a clean no-op.
    F.MenuWorld.FireScript(r1, "OnDragStart")
    assert(list.drag and list.drag.source == r1 and not list.drag.target and not list.dropMarker:IsShown(),
        "hovering own slot should hide insertion marker")
    F.MenuWorld.FireScript(r1, "OnDragStop")
    assert(config.bar1Slot1 == SOURCE.gold, "dropping on own slot changed order")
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
    assert(P.Set(ID, "bar1Name", "Orangetiger"))
    F.MenuWorld.FireScript(bar1Btn, "OnClick", "LeftButton")
    mw:RunTimers(500)
    local find = Ui().elementPanel.find
    assert(Scope() == "bar1" and find.box:IsVisible(), "bar 1 search is not active")
    local function Search(text)
        find.box:SetText(text)
        F.MenuWorld.FireScript(find.box, "OnTextChanged", true)
        mw:RunTimers(500)
    end
    Search("Orangetiger")
    assert(find.first and find.first:IsVisible() and find.cursorIndex, "named bar has no selectable results")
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
    assert(find.box:GetText() == "Orangetiger" and #find.order == 0 and not find.first and not find.cursorIndex,
        "renaming the selected bar left selectable results for its old name")
    Search("Raid HUD")
    assert(find.first and find.first:IsVisible(), "new bar name did not populate search results")
    Search("")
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
-- The name switch follows the selected source without replacing its saved override.
do
    local key, modes = "bar1Slot1LabelMode", P.Suite.DataTextPlaceLabelMode
    assert(P.S.SetMany(ID, { enabled = true, bar1Enabled = true, bar1Slot1 = SOURCE.fps,
        bar1StyleOverride = false, showLabels = true, [key] = modes.BAR_DEFAULT }))
    mw:RunTimers(500)
    assert(mod.nav.Reveal(key, { quiet = true }), key)
    local choices = {}
    for _, choice in ipairs(P.DataTextsSourcePicker.Choices("", true)) do choices[choice.key] = choice end
    -- Isolate the switch getter from the preview, which also resolves the bar style.
    local getter, rows = nil, P.W.SettingsRows
    P.W.SettingsRows = function(_, _, grid)
        getter = grid.rows[1].get
        return { list = {}, bottomY = 0 }
    end
    mod.adapter.Editors.placeName({ controlWidth = 300 }, {}, { keys = { key } })
    P.W.SettingsRows = rows
    local function Check(source, enabled, checked, saved)
        mw:RunTimers(500)
        local row = assert(mod.allSettings.Current(Ui()).rowByKey[key], key)
        local toggle = assert(row.widgets[1])
        assert(toggle:IsVisible() and P.Get(ID, "bar1Slot1") == SOURCE[source], source .. " lost the name switch")
        assert(P.RuleEnabled(ID, mod.rows.Rule(key)) == enabled, source .. " name rule")
        assert(toggle:IsEnabled() == enabled, source .. " name switch enabled state")
        assert((toggle:GetChecked() == true) == checked, source .. " name checkmark")
        assert(P.Get(ID, key) == saved, source .. " changed the saved name mode")
        local calls, style = 0, P.Suite.DataTextEffectiveStyle
        P.Suite.DataTextEffectiveStyle = function(...)
            calls = calls + 1
            return style(...)
        end
        local state = getter()
        P.Suite.DataTextEffectiveStyle = style
        assert(state == checked, source .. " name getter")
        assert(enabled or calls == 0, source .. " resolved a discarded bar style")
        return toggle
    end
    local function Choose(source, enabled, checked, saved)
        assert(P.DataTextsSourcePicker.Choose(1, 1, assert(choices[source])))
        return Check(source, enabled, checked, saved)
    end
    F.MenuWorld.FireScript(Check("fps", true, true, modes.BAR_DEFAULT), "OnClick")
    Check("fps", true, false, modes.HIDE)
    -- Even an already dispatched click must not overwrite Hide after the source changed.
    F.MenuWorld.FireScript(Choose("compass", false, false, modes.HIDE), "OnClick")
    F.MenuWorld.FireScript(Choose("fps", true, false, modes.HIDE), "OnClick")
    Check("fps", true, true, modes.SHOW)
    for _, source in ipairs({ "compass", "microMenu", "progressBar" }) do
        Choose(source, false, false, modes.SHOW)
        Choose("fps", true, true, modes.SHOW)
    end
end
print("DataTexts inspector PASS")
