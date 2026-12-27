-- The Filtered loot notice tab's item lists (MSUF_Suite_Options/Pages/HUD/HUDLootLists.lua) on the options
-- fixture: the registry gives itemIDs and itemGoals the list rows; the stored text reads as the runtime reads
-- it; a field takes an ID or an item link, the strip a dropped item; bad IDs, repeats, a full list and bad
-- amounts are refused with the reason; every add, remove or amount change is one undo step; names that load
-- late repaint; the row grows with its list; the field keeps the setting's search identity.
local root = assert(arg[1], "repository root required")
SUITE_OPTIONS_FIXTURE = true
-- The list keeps its state in lowercase fields: unset ones read as nil, as on a client frame.
SUITE_OPTIONS_FIXTURE_DATA_FIELDS = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local P, S = F.optionsNS, F.S
local Lists = assert(P.HUDLootLists, "the loot list editor is not loaded")
local mod = assert(P.EditorRegistry.Modules().lootToastFilter, "no Filtered loot notice editor")
local ID = "lootToastFilter"

-- Client item data: IDs below 50000 exist; two have names, one of them loads late.
local NAMES, QUALITY = { [4304] = "Thick Leather", [19019] = "Thunderfury" }, { [4304] = 1, [19019] = 5 }
local loaded, requested = { [4304] = true }, {}
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function(id) if id < 50000 then return id end end
C_Item.GetItemNameByID = function(id) return loaded[id] and NAMES[id] or nil end
C_Item.GetItemIconByID = function(id) return 100000 + id end
C_Item.RequestLoadItemDataByID = function(id) requested[id] = true end
C_Item.GetItemQualityByID = function(id) return loaded[id] and QUALITY[id] or nil end
C_Item.GetItemQualityColor = function(quality) return quality / 10, .5, .25, "ffffffff" end
local cursor
GetCursorInfo = function() if cursor then return "item", cursor, "|Hitem:" .. cursor .. "::|h[x]|h" end end
ClearCursor = function() cursor = nil end
local writes, run = 0, F.M.RunWithHistory
F.M.RunWithHistory = function(...)
    writes = writes + 1
    return run(...)
end

------------------------------------------------------------------ model
local function Text(entries)
    local parts = {}
    for index, entry in ipairs(entries) do parts[index] = entry.id .. (entry.amount and (":" .. entry.amount) or "") end
    return table.concat(parts, ",")
end
assert(Text(Lists.Parse(false, "100, 200;100 bad 0 300")) == "100,200,300", "the item list does not read as the runtime reads it")
assert(Text(Lists.Parse(true, "4304:20, x, 19019:5\n4304:30, 7:0")) == "4304:30,19019:5",
    "the goal list does not read as the runtime reads it (a repeated goal keeps its last amount)")
assert(Lists.Format(true, Lists.Parse(true, " 4304 : 20 ;19019:5")) == "4304:20,19019:5", "goals are not written back as pairs")
assert(Lists.ItemID("|cff9d9d9d|Hitem:4304::::::|h[Thick Leather]|h|r") == 4304 and Lists.ItemID(" 19019 ") == 19019,
    "an ID or an item link is not taken")
local function Refused(text, reason)
    local id, why = Lists.ItemID(text)
    assert(id == nil and why == reason, ("%q: %s"):format(text, tostring(why)))
end
Refused("abc", "Enter an item ID or an item link.")
Refused("12.5", "Item IDs are whole numbers from 1 to 9999999.")
Refused("-3", "Item IDs are whole numbers from 1 to 9999999.")
Refused("60000", "No item has the ID 60000.")

------------------------------------------------------------------ registry: the two settings get the list rows
local part = mod.registry.Part("lootNotice")
local planned = {}
for _, group in ipairs(mod.registry.GroupsFor(part)) do
    for _, spec in ipairs(mod.rows.Plan(part, group)) do planned[spec.keys[1]] = spec.editor end
end
assert(planned.itemIDs == "lootItems" and planned.itemGoals == "lootGoals", "the item lists lost their list rows")
assert(mod.rows.EDITORS.lootItems and mod.rows.EDITORS.lootGoals, "the list rows have no builder")

------------------------------------------------------------------ the item list row
local ctx = { refreshers = {} }
local layouts = 0
local panel = { rowByKey = {}, frame = F.Widget("Frame") }
local current, layout = mod.allSettings.Current, mod.allSettings.Layout
mod.allSettings.Current = function() return panel end
mod.allSettings.Layout = function() layouts = layouts + 1 end
local function Refresh() for _, refresh in ipairs(ctx.refreshers) do refresh() end end
local function Build(key, editor)
    local row = { frame = F.Widget("Frame"), widgets = {} }
    local env = { ctx = ctx, ui = {}, width = 360, controlWidth = 320, sectionId = "suite_hud_lootToastFilter_lootNotice_content" }
    local bottom = mod.rows.EDITORS[editor](env, row, { keys = { key } })
    row.height, panel.rowByKey[key] = math.ceil(-bottom) + 4, row
    return row, assert(row.lootList, "the list row keeps no state")
end
assert(S.Set(ID, "enabled", false) and S.Set(ID, "itemIDs", "") and S.Set(ID, "itemGoals", ""))
local items, list = Build("itemIDs", "lootItems")
local input = items.widgets[1]
-- MSUF's search and the page search land on the field: it carries the setting's identity and takes the focus.
assert(input == list.input and input.editBox == input, "the field is not the row's first widget")
local meta = input.registeredMeta
assert(meta and meta.settingKey == "msufsuite.lootToastFilter.itemIDs" and meta.sectionId
    == "suite_hud_lootToastFilter_lootNotice_content", "the item list lost its search identity")
assert(list.empty:IsShown() and #list.lines == 0, "an empty list does not say what it does")
assert(not list.add:IsEnabled(), "the list is editable while the notice is off")
assert(S.Set(ID, "enabled", true))
Refresh()
assert(list.add:IsEnabled(), "the list stays locked while the notice is on")
local function Enter(text)
    input:SetText(text)
    input.scripts.OnEnterPressed(input)
end
local before = writes
Enter("abc")
assert(list.message == "Enter an item ID or an item link." and list.status:IsShown() and P.Get(ID, "itemIDs") == "",
    "a bad ID was not refused with its reason")
Enter("60000")
assert(list.message == "No item has the ID 60000." and writes == before, "an unknown item was written")
Enter("4304")
assert(P.Get(ID, "itemIDs") == "4304" and writes == before + 1 and input:GetText() == "" and not list.message,
    "adding an item is not one undo step")
local height = items.height
local line = list.lines[1]
assert(line.scripts.OnLeave == P.Suite.Safety.HideOwnedTooltip and line.scripts.OnHide == line.scripts.OnLeave,
    "loot tooltip exits must use the shared ownership check directly")
assert(line:IsShown() and line.name.text == "Thick Leather" and line.idText.text == "4304" and line.icon.texture == 104304
    and line.name.textColor[1] == .1, "the listed item does not show its icon, name, quality color and ID")
assert(not list.empty:IsShown(), "the empty note shows under a list")
Enter("4304")
assert(list.message == "This item is already listed." and writes == before + 1, "a repeated item was written")
-- A drop from the bags adds the item; a name the client loads later repaints.
cursor = 19019
list.drop.scripts.OnReceiveDrag(list.drop)
assert(P.Get(ID, "itemIDs") == "4304,19019" and cursor == nil and writes == before + 2, "a dropped item was not added")
assert(list.lines[2].name.text == "Loading item…" and list.lines[2].idText.text == "19019" and requested[19019],
    "a name that is not loaded does not wait for it")
assert(items.height == height + 24 and layouts > 0, "the row did not grow with its list")
loaded[19019] = true
list.watcher.scripts.OnEvent(list.watcher, "ITEM_DATA_LOAD_RESULT", 19019, true)
assert(list.lines[2].name.text == "Thunderfury" and list.lines[2].name.textColor[1] == .5, "a late item name did not repaint")
cursor = 19019
list.drop.scripts.OnMouseUp(list.drop)
assert(list.message == "This item is already listed." and P.Get(ID, "itemIDs") == "4304,19019", "a clicked drop of a listed item")
list.lines[1].remove.scripts.OnClick(list.lines[1].remove)
assert(P.Get(ID, "itemIDs") == "19019" and writes == before + 3 and not list.lines[2]:IsShown(),
    "removing an item is not one undo step")
assert(items.height == height, "the row did not shrink with its list")
-- A full list refuses more (the runtime reads 100 IDs).
local hundred = {}
for index = 1, 100 do hundred[index] = tostring(index) end
assert(S.Set(ID, "itemIDs", table.concat(hundred, ",")))
Refresh()
Enter("4304")
assert(list.message == "The list holds up to 100 items." and #Lists.Parse(false, P.Get(ID, "itemIDs")) == 100,
    "a full list took one more item")

------------------------------------------------------------------ the goal list row
local goals, goalList = Build("itemGoals", "lootGoals")
assert(goals.widgets[1] == goalList.input and goalList.amount, "the goal row has no amount field")
assert(goalList.input.registeredMeta.settingKey == "msufsuite.lootToastFilter.itemGoals", "the goal list lost its search identity")
before = writes
goalList.input:SetText("4304")
goalList.input.scripts.OnEnterPressed(goalList.input)
assert(goalList.message == "Enter an amount from 1 to 1000000." and P.Get(ID, "itemGoals") == "" and writes == before,
    "a goal without an amount was written")
goalList.amount:SetText("20")
goalList.add.scripts.OnClick(goalList.add)
assert(P.Get(ID, "itemGoals") == "4304:20" and writes == before + 1, "adding a goal is not one undo step")
goalList.input:SetText("19019:5")
goalList.input.scripts.OnEnterPressed(goalList.input)
assert(P.Get(ID, "itemGoals") == "4304:20,19019:5", "an ID:amount pair in the field was not added")
local amount = goalList.lines[1].amount
assert(amount.text == "20", "a goal line does not show its amount")
amount:SetText("25")
amount.scripts.OnEditFocusLost(amount)
assert(P.Get(ID, "itemGoals") == "4304:25,19019:5" and writes == before + 3, "changing an amount is not one undo step")
amount:SetText("99")
amount.scripts.OnEscapePressed(amount)
amount.scripts.OnEditFocusLost(amount)
assert(P.Get(ID, "itemGoals") == "4304:25,19019:5" and writes == before + 3 and amount.text == "25", "Escape wrote an amount")
amount:SetText("0")
amount.scripts.OnEditFocusLost(amount)
assert(P.Get(ID, "itemGoals") == "4304:25,19019:5" and amount.text == "25" and goalList.message
    == "Enter an amount from 1 to 1000000.", "a bad amount was written or not refused")
goalList.lines[2].remove.scripts.OnClick(goalList.lines[2].remove)
assert(P.Get(ID, "itemGoals") == "4304:25" and writes == before + 4, "removing a goal is not one undo step")

-- Runtime stops reading at the hundredth distinct goal, even if a duplicate follows.
do
    local items = { "4304:10" }
    for id = 1001, 1099 do items[#items + 1] = id .. ":1" end
    local text = table.concat(items, ",") .. ",4304:20"
    assert(S.Set(ID, "itemGoals", text))
    assert(Lists.Parse(true, text)[1].amount == 10, "duplicate beyond the goal limit changed a visible amount")
    assert(Lists.Remove(true, 1099))
    local remaining = Lists.Parse(true, P.Get(ID, "itemGoals"))
    assert(#remaining == 99 and remaining[1].amount == 10, "removal changed another goal")
end

-- Shift+click on Remove leaves the focus in an amount field: its number never lands on the item that moves up.
for focused = 1, 2 do
    assert(S.Set(ID, "itemGoals", "4304:10,19019:20,6948:30"))
    Refresh()
    local box, hasFocus = goalList.lines[focused].amount, true
    box.HasFocus = function() return hasFocus end
    box:SetText("77")
    Refresh()
    assert(box:GetText() == "77", "a repaint of the same item dropped the amount being typed")
    before = writes
    goalList.lines[1].remove.scripts.OnClick(goalList.lines[1].remove)
    hasFocus = false
    box.scripts.OnEditFocusLost(box)
    assert(P.Get(ID, "itemGoals") == "19019:20,6948:30" and writes == before + 1,
        ("removing the first goal with line %d focused stored %s"):format(focused, P.Get(ID, "itemGoals")))
end
mod.allSettings.Current, mod.allSettings.Layout = current, layout
assert(S.Set(ID, "itemIDs", "") and S.Set(ID, "itemGoals", "") and S.Set(ID, "enabled", false))
print("HUD loot notice item lists: model, rows, validation, drop, late names, undo steps and search identity passed")
