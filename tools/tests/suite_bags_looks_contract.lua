-- The Bags page's Looks tab (Pages/Bags/BagsLooks.lua on Menu/LookPage.lua) and its tabs on the real menu world:
--   1. the tabs Looks | Bags | Bank; the first visit opens Looks (the look column shows, the parts list and
--      settings hide), Bags and Bank show them and pick that preview sample; the tab shown last is kept;
--   2. the cards: Current look, then Midnight Dark, Midnight Blue, Clean Modern, Class Style, MSUF Forever;
--      each writes the look choice and exactly its preset's colors (the catalog look's visualKeys) as one
--      undo step, is marked, and undoes (the pictures: suite_bags_look_pictures_contract.lua);
--   3. the sort tiles (the Sorting home's tiles): each writes its view and list switch as one undo step,
--      is marked while they hold, and undoes;
--   4. the homes layer's tab hooks: HomesTab reads the tab, SetHomesTab opens it.
-- usage: lua suite_bags_looks_contract.lua <root> <flavor> <MSUF host>
local root, mode = assert(arg[1]):gsub("\\", "/"), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
arg[4] = mode
local env, M, P = F.env, F.M, F.P
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
end
assert(P.LoadEditors(), "the editor content did not load")
assert(M.SyncExternalHistoryState(), "no undo baseline")
local Tr, ID = P.Tr, "bags"
local methods = F.world.widgets.Methods
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end

-- "bank": the page builds with Bank remembered; its sample, selected part and fields are the bank's.
if mode == "bank" then
    P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_BagsTabs").tab = "bank"
    Check(M.SelectPage("suite_bags"), "could not open the Bags page")
    F.mw:RunTimers(1000)
    local view, part = P.BagsAdapter.page.ui.preview, P.EditorRegistry.Module(ID).inspector.Part(P.BagsAdapter.page.ui)
    Check(P.BagsAdapter.HomesTab() == "bank" and view.selected == "bank" and part and part.key == "bank"
        and view.selectedPart == "bank" and view.fieldPart == "bank", ("a page built on Bank shows sample %s, part %s,"
        .. " fields %s"):format(tostring(view.selected), tostring(part and part.key), tostring(view.fieldPart)))
    print(("suite bags looks contract (%s, built on Bank): %d checks"):format(arg[2] or "Mainline", checks))
    return
end

Check(M.SelectPage("suite_bags"), "could not open the Bags page")
F.mw:RunTimers(1000)
local adapter = P.BagsAdapter
local page = assert(adapter.page, "the Bags page did not build its tabs")
local ui, looks = page.ui, page.looks
ui.body:SetSize(1260, 640)
ui:Layout()

-- 1. tabs.
local selector = assert(page.selector, "no tab bar")
local names = {}
for index, button in ipairs(selector.buttons) do names[index] = button._msuf2Value end
Check(table.concat(names, " ") == "looks bags bank", "the tabs are not Looks | Bags | Bank: " .. table.concat(names, " "))
Check(adapter.HomesTab(ui) == "looks" and looks.active and looks.frame:IsShown()
    and not ui.elementPanel:IsShown() and not ui.inspector:IsShown(), "the first visit does not open Looks")
Check(ui.preview.selected == "bags" and ui.preview.frame:IsShown(), "Looks does not show the bag sample")
-- The sample stands in a stone box with the click hint above it, as on the other editor pages.
Check(ui.preview.stone and tostring(ui.preview.stone.texture):find("dark_stone", 1, true), "the preview has no stone box")
Check(ui.preview.hint and ui.preview.hint:GetText() == "Click a part to change it", "the preview has no click hint")
local function Tab(value)
    for _, button in ipairs(selector.buttons) do
        if button._msuf2Value == value then F.MenuWorld.FireScript(button, "OnClick") end
    end
end
Tab("bank")
Check(adapter.HomesTab(ui) == "bank" and not looks.frame:IsShown() and ui.elementPanel:IsShown()
    and ui.preview.selected == "bank", "the Bank tab does not show the settings with the bank sample")
Tab("bags")
Check(adapter.HomesTab(ui) == "bags" and ui.preview.selected == "bags", "the Bags tab does not show the bag sample")
Check(P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_BagsTabs").tab == "bags", "the tab shown last is not kept")
do
    local view = ui.preview
    view.frame:SetSize(274, 700)
    F.MenuWorld.FireScript(view.frame, "OnSizeChanged")
    Check(view.toolbar.rowHeight >= 2 * P.PreviewToolbar.ROW, "the zoom tools cover the Bags hint")
end
-- 4. the homes layer's hooks.
adapter.SetHomesTab(ui, "bank")
Check(adapter.HomesTab(ui) == "bank" and ui.preview.selected == "bank", "SetHomesTab does not open the tab")
adapter.SetHomesTab(ui, "looks")
Check(looks.active and ui.preview.selected == "bags", "SetHomesTab does not open Looks")
-- The simulated host does not run OnShow on Show.
if not looks.built then F.MenuWorld.FireScript(looks.frame, "OnShow") end
looks:Layout()
looks:Refresh(true)
F.mw:RunTimers(100) -- the pictures paint a batch per frame

-- 2. cards.
local look = P.catalog[ID].look
local KEYS = { "look" }
for key in pairs(look.visualKeys) do KEYS[#KEYS + 1] = key end
Check(#KEYS == #P.BagsLooks.Keys(), "the cards write other keys than the look's visualKeys")
for _, key in ipairs(KEYS) do
    local found = false
    for _, written in ipairs(P.BagsLooks.Keys()) do found = found or written == key end
    Check(found, "the cards do not write " .. key)
end
local choices = P.catalog[ID].rules.look.choices
local order = {}
for index, frame in ipairs(looks.cards) do order[index] = frame.card.key end
Check(table.concat(order, " ") == "current 2 1 5 6 3", "the cards are not in the drawn order: " .. table.concat(order, " "))
local before = {}
for _, key in ipairs(KEYS) do before[key] = P.Get(ID, key) end
local function Holds(values)
    for _, key in ipairs(KEYS) do
        if P.Get(ID, key) ~= values[key] then return false, key end
    end
    return true
end
for index = 2, #looks.cards do
    local frame = looks.cards[index]
    local key, steps = frame.card.key, #M.historyUndo
    local preset = look.presets[key]
    local values = { look = key }
    for name in pairs(look.visualKeys) do values[name] = preset[name] end
    Check(frame.card.name == choices[key], "card " .. key .. " is not named by its look choice")
    local already = Holds(values)
    Click(frame)
    local same, wrong = Holds(values)
    Check(same, "card " .. frame.card.name .. " did not write " .. tostring(wrong))
    Check(already and #M.historyUndo == steps or #M.historyUndo == steps + 1 and M.historyUndo[#M.historyUndo].label
        == Tr("%s, Look: %s"):format(Tr("Bags"), Tr(frame.card.name)), "card " .. frame.card.name .. " is not one named undo step")
    Check(frame.selected and frame.note:GetText() == Tr("Selected"), "card " .. frame.card.name .. " is not marked")
    local undone = already or M.Undo()
    local back, wrongBack = Holds(before)
    Check(undone and back, "card " .. frame.card.name .. " did not undo " .. tostring(wrongBack))
    looks:Refresh()
end

-- 3. sort tiles.
local tiles = looks.rows[1].items
local VIEW = P.Suite.BagsView
local expected = { { VIEW.ALL, false }, { VIEW.CATEGORIES, false }, { VIEW.BY_BAG, false }, { VIEW.ALL, true } }
Check(#tiles == 4, "the sort row does not have four tiles")
local view, list = P.Get(ID, "inventoryView"), P.Get(ID, "listView")
-- The saved view's tile is marked as the tab opens (the default: one big bag).
looks:Refresh()
Check(view == VIEW.ALL and list == false and tiles[1].selected and not tiles[2].selected,
    ("the saved view (%s, list %s) has no marked tile"):format(tostring(view), tostring(list)))
for index, tile in ipairs(tiles) do
    local steps = #M.historyUndo
    local already = P.Get(ID, "inventoryView") == expected[index][1] and P.Get(ID, "listView") == expected[index][2]
    Click(tile)
    Check(P.Get(ID, "inventoryView") == expected[index][1] and P.Get(ID, "listView") == expected[index][2],
        "tile " .. tile.item.name .. " did not write its view")
    Check(already or #M.historyUndo == steps + 1, "tile " .. tile.item.name .. " is not one undo step")
    Check(tile.selected and tile.picture.bagsGlyph, "tile " .. tile.item.name .. " is not marked or has no picture")
    for other = 1, #tiles do
        Check(other == index or not tiles[other].selected, "tile " .. tiles[other].item.name .. " is marked beside " .. tile.item.name)
    end
    Check(already or M.Undo(), "tile " .. tile.item.name .. " did not undo")
    Check(P.Get(ID, "inventoryView") == view and P.Get(ID, "listView") == list, "tile " .. tile.item.name .. " did not undo")
    looks:Refresh()
end

-- 5. the homes on the tabs: every setting in one home and section (suite_homes_support), jumps open the tab of
-- their home, every home's part keeps its own switch and selection, a picked tab edits its own window.
local mod = P.EditorRegistry.Module(ID)
local nav, AllSettings = mod.nav, mod.allSettings
do
    local editor = P.EditorRegistry.Module(ID)
    assert(editor.nav.SelectPart("itemLevel"))
    local tile = assert(editor.allSettings.Tile(ui, editor.registry.Part("itemLevel")))
    Check(tile.icon and tile.icon.texture and tile.tick:GetPoint(1) == "TOPRIGHT"
        and tile:GetHeight() >= 70 and P.HM.GetControlLabel(tile):GetPoint(1) == "TOPLEFT", "no picture above the item mark name")
    adapter.SetHomesTab(ui, "looks")
end
local failures = dofile(root .. "/tools/tests/suite_homes_support.lua").Check(P, ID)
for _, text in ipairs(failures) do print("FAIL homes: " .. text) end
Check(#failures == 0, #failures .. " homes problems")
local function Home() local current = AllSettings.Current(ui) return current and current.part.home.key end
local function Inspected() local part = mod.inspector.Part(ui) return part and part.key end
local function Jump(key, tab, home)
    adapter.SetHomesTab(ui, "looks")
    Check(nav.Reveal(key), "Reveal failed: " .. key)
    Check(adapter.HomesTab(ui) == tab and not looks.active and ui.inspector:IsShown() and Home() == home,
        ("a jump to %s from Looks opens %s on %s, not %s on %s"):format(key, tostring(Home()), adapter.HomesTab(ui), home, tab))
end
Jump("showPinnedHint", "bags", "pinned")
Jump("bankView", "bank", "bankSorting")
Jump("currencyIDs", "bags", "gold")
-- Parts presented as homes of their own (their switch on the home row or picker tile) are no checklist items.
for _, key in ipairs({ "search", "freeSlots", "bankTransfer", "upgradeMarker", "setName",
    arg[2] == "Forever" and "transmog" or "upgradeTrack", arg[2] ~= "Forever" and "keystone" or nil }) do
    local part = mod.registry.Part(key)
    Check(part and #mod.registry.PresenceFor(part, "all") > 0, key .. " has no switch of its own")
    Check(nav.SelectPart(key) and Inspected() == key and Home() == mod.homes.HomeOf(part).key,
        "a pick of " .. key .. " opens " .. tostring(Inspected()) .. " in " .. tostring(Home()))
end
do
    local view = ui.preview
    Tab("bags")
    Click(view.toolbar.actions.zoomIn)
    Check(view.zoom.hand, "manual zoom is unavailable")
    local env, fire = F.mw.env, F.MenuWorld.FireScript
    local ctrl, cursor = env.IsControlKeyDown, env.GetCursorPosition
    local x, part, last = 60, Inspected(), view.preview.lastSlot
    local slot = view.preview.slots[1] or view.preview.kit.Slot(view.preview.content)
    env.IsControlKeyDown = function() return true end
    env.GetCursorPosition = function() return x, 50 end
    fire(slot, "OnMouseDown", "LeftButton")
    x = x + 20 * view.zoom.canvas:GetEffectiveScale()
    fire(slot, "OnMouseUp", "LeftButton")
    fire(slot, "OnClick", "LeftButton")
    env.IsControlKeyDown, env.GetCursorPosition = ctrl, cursor
    Check(math.abs(view.zoom.x - 20) < .001 and Inspected() == part and view.preview.lastSlot == last,
        "moving the camera clicked a bag slot")
    Check(nav.SelectPart("itemLevel", { view = true }) and not view.zoom.hand and not view.zoom.partScale,
        "Marks on items did not fit the whole bag")
    Click(view.toolbar.actions.zoomIn)
    Tab("bank")
    Check(not view.zoom.hand and not view.zoom.partScale and view.zoom.x == 0 and view.zoom.y == 0,
        "Bank inherited the bag zoom")
    view.frame:SetSize(704, 700)
    F.MenuWorld.FireScript(view.frame, "OnSizeChanged")
    Check(view.fieldBar:GetWidth() == 680, "Bank fields kept the old width")
    for _, field in ipairs(view.fieldBar.visibleFields) do
        if field.label then
            Check(field.label:GetWidth() >= field.label:GetUnboundedStringWidth(), "Bank field caption wraps beside its value")
        end
    end
end
-- A bank part keeps the Bank tab and its sample.
Tab("bank")
for _, key in ipairs({ "bankItems", "bankTransfer", "bank" }) do
    Check(nav.SelectPart(key) and adapter.HomesTab(ui) == "bank" and ui.preview.selected == "bank",
        "a pick of " .. key .. " leaves the Bank tab or its sample")
end
-- A picked tab selects its window: the fields under the preview never edit the window that is not shown.
Tab("bags")
Check(Inspected() == "window" and ui.preview.selectedPart == "window", "the Bags tab keeps " .. tostring(Inspected()))
Tab("bank")
Check(Inspected() == "bank" and ui.preview.selectedPart == "bank", "the Bank tab keeps " .. tostring(Inspected()))
-- Looks shows the bag sample: no part and no fields stay selected (a bank field would move the hidden bank).
Tab("looks")
Check(ui.preview.selected == "bags" and ui.preview.selectedPart == nil and ui.preview.fieldPart == nil,
    "Looks keeps the fields of " .. tostring(ui.preview.fieldPart))
Tab("bank")
Check(ui.preview.fieldPart == "bank" and Inspected() == "bank", "back from Looks, Bank has the fields of " .. tostring(ui.preview.fieldPart))
-- The other page copy (Maximize) changed the tab: this one follows when it shows again.
P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_BagsTabs").tab = "bags"
F.MenuWorld.FireScript(ui.body, "OnShow")
Check(adapter.HomesTab(ui) == "bags" and ui.preview.selected == "bags" and Inspected() == "window",
    "a page shown again keeps its old tab content")
-- The currency strip (the finance part's element) opens the home that holds the currency picker.
F.MenuWorld.FireScript(ui.preview.preview.finance, "OnClick")
local _, pickerHome = mod.homes.Place(mod.registry.Part("finance"), "currencyIDs")
Check(Home() == pickerHome.key, "the currency strip opens " .. tostring(Home()) .. ", the picker is in " .. pickerHome.key)
-- Old section ids of the split bank part and of the dropped checklists still land.
for _, id in ipairs({ "bank_organisation", "bank_checklist", "items_checklist", "window_checklist" }) do
    Check(nav.RevealSection("suite_bags_" .. id), "the old section suite_bags_" .. id .. " does not resolve")
end
do
    local errors = {}
    local function Need(ok, what) if not ok then errors[#errors + 1] = what end end
    local v = ui.preview
    Tab("looks")
    Need(looks.cardHeight >= 145, "small cards")
    Need(ui.topActions.more and not ui.topActions.open:IsShown() and not ui.topActions.categories:IsShown(), "More actions")
    local entries = {}
    if ui.actionSpec.more then
        ui.actionSpec.more({ CreateButton = function(_, label, click)
            entries[label] = click
            return { SetEnabled = function() end }
        end })
    end
    Need(entries["Open bags"] and entries["Edit categories"], "More entries")
    Need(v.hintBox and v.animate and v.animate:IsShown() and v.snap, "hint, Animate and Snap")
    local snap = P.PreviewSnap.Enabled()
    Click(v.snap)
    Need(P.PreviewSnap.Enabled() ~= snap, "snap toggle")
    Click(v.snap)
    Need(P.PreviewSnap.Enabled() == snap, "snap restore")
    Tab("bank")
    local model = P.EditorHomesList.Model(mod, {})
    Need(model.Title() == "Bank", "Bank title")
    local function Field(key, label)
        local field = v.fieldBar.fields[key]
        Need(field and field.source.label == label, key .. " caption")
    end
    if not P.Suite.Client.isForever then Field("bankWindowScale", "Size") Field("bankWindowX", "X") Field("bankWindowY", "Y") end
    Tab("bags")
    Need(ui.topActions.resetBags and ui.topActions.resetBags:IsShown(), "Reset Bags")
    Field("windowX", "X") Field("windowY", "Y")
    for _, def in ipairs(model.LIST) do
        local key = def.home.key
        if key == "window" or key == "categories" then Need(model.PresenceLabel(ui, def) == "", key .. " counter") end
        if key == "bagButtons" then Need(model.PresenceLabel(ui, def) == "Hidden", "Hidden summary") end
        if key == "footer" then Need(def.sub == "Session gold, currencies", "footer subtitle") end
        if key == "gold" then Need(def.sub == "All characters", "gold subtitle") end
    end
    nav.SelectPart("itemLevel")
    local tile = AllSettings.Tile(ui, mod.registry.Part("itemLevel"))
    local before = P.Get(ID, "showItemLevel")
    Click(tile)
    Need(P.Get(ID, "showItemLevel") ~= before, "mark body toggle")
    if P.Get(ID, "showItemLevel") ~= before then Need(M.Undo() and P.Get(ID, "showItemLevel") == before, "mark undo") end
    Need(v.fieldSets.itemLevel.resetSize, "Reset size")
    Field("itemLevelSize", "Item level  Size")
    local default = P.catalog.bags.rules.itemLevelSize.default
    P.Set(ID, "itemLevelSize", default + 1)
    Click(v.fieldSets.itemLevel.resetSize)
    Need(P.Get(ID, "itemLevelSize") == default, "size reset value")
    Need(M.Undo() and P.Get(ID, "itemLevelSize") == default + 1, "size reset undo")
    M.Undo()
    Need(v.chips and #v.chips == 4 and v.chips[1]:IsShown(), "Show me chips")
    if v.chips then
        Click(v.chips[2])
        Need(v.showcase == "search", "search chip")
        Click(v.chips[1])
        Need(v.showcase == "bags", "normal chip")
    end
    nav.SelectPart("upgradeMarker")
    local panel = AllSettings.Current(ui)
    AllSettings.LockPart(ui, mod.registry.Part("upgradeMarker"))
    for _, group in ipairs(panel.order) do
        Need(not group.offCover or not group.offCover:IsShown(), "unrelated switch covered")
    end
    AllSettings.LockPart(ui, nil)
    local home = mod.homes.HomeOf(mod.registry.Part("upgradeMarker"))
    local seen = {}
    for _, group in ipairs(mod.homes.Sections(home.panel, "all", nil, mod.registry.Part("upgradeMarker"))) do
        for _, spec in ipairs(group.plan) do seen[spec.keys[1] or ""] = spec.editor end
    end
    for _, key in ipairs({"qualityColor", "showBankItemLevel", "mergeStacks"}) do
        Need(seen[key] == "markSwitch", key .. " persistent switch")
    end
    assert(#errors == 0, table.concat(errors, ", "))
end
print(("suite bags looks contract (%s): %d checks"):format(arg[2] or "Mainline", checks))
