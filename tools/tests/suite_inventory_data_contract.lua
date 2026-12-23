local root = assert(arg[1], "repository root required")
local F = dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua")
local E = F.New(root)
local S, NS = E.S, E.NS
local Data, UI, Lists = S.InventoryData, S.InventoryToolsUI, NS.InventoryLists
local checks = 0
local function eq(actual, expected, label)
    checks = checks + 1
    assert(actual == expected, label .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local function OpenList(owner)
    local window
    for _, frame in ipairs(E.frames) do if frame.owner == owner and frame.actions then window = frame end end
    return assert(window, "no list window is open for the owner")
end

-- Uncached item names: asked for once, repainted in the open list on arrival.
local cached, requested = {}, {}
C_Item.GetItemNameByID = function(id) return cached[id] end
C_Item.RequestLoadItemDataByID = function(id) requested[id] = (requested[id] or 0) + 1 end
local create = S.CreateFrame
S.CreateFrame = function(...)
    local frame = create(...)
    -- The fixture frame has no UnregisterEvent.
    function frame:UnregisterEvent(event) self.events[event] = nil end
    return frame
end
local due
S.Debounce = function(_, fn) return { Request = function() due = fn end } end
local restock = E:Start("restockPlanner", { targets = "555=2" })
restock:Open()
local list = OpenList(restock)
eq(list.items[1].label:find("Item 555", 1, true) ~= nil, true, "uncached item shows its number")
eq(requested[555], 1, "uncached item requested")
S.ToolListWindow.Refresh(restock); restock:Rows(); Data.Name(555); Data.QuantityRows({ [555] = 1 })
eq(requested[555], 1, "item data asked for again")
local listener
for _, frame in ipairs(E.frames) do if frame.events.GET_ITEM_INFO_RECEIVED then listener = frame end end
assert(listener, "nothing listened for the item data")
listener.scripts.OnEvent(listener, "GET_ITEM_INFO_RECEIVED", 999, true)
eq(due, nil, "an unrelated item arrived and repainted the list")
eq(listener.events.GET_ITEM_INFO_RECEIVED, true, "an unrelated item ended the wait")
cached[555] = "Moon Cloth"
listener.scripts.OnEvent(listener, "GET_ITEM_INFO_RECEIVED", 555, true)
eq(list.items[1].label:find("Moon Cloth", 1, true), nil, "the repaint ran inside the event")
eq(listener.events.GET_ITEM_INFO_RECEIVED, nil, "the event stayed registered with nothing outstanding")
due()
eq(list.items[1].label:find("Moon Cloth", 1, true) ~= nil, true, "the open list kept the placeholder")
eq(requested[555], 1, "arrived item asked for again")

-- The open item picker names and sorts a row once its item data arrives, without a new bag scan.
cached[600], cached[601] = "Runecloth", "Silk"
E:Item(0, 1, 600, 1); E:Item(0, 2, 602, 1); E:Item(0, 3, 601, 1)
UI.PickItem(restock)
list = OpenList(restock)
eq(list.items[1].label, "Item 602", "uncached bag item shows its number")
list.buttons[2]:Click()
local scans = E.calls.scan
cached[602] = "Zephyr Ore"
for _, frame in ipairs(E.frames) do if frame.events.GET_ITEM_INFO_RECEIVED then listener = frame end end
listener.scripts.OnEvent(listener, "GET_ITEM_INFO_RECEIVED", 602, true)
due()
eq(list.items[3].label, "Zephyr Ore", "the open picker kept the placeholder or its place")
eq(list:Selected().itemID, 600, "the arriving name moved the selection")
list.search:SetText("zephyr")
eq(#list.filtered, 1, "the picker cannot find an item by its new name")
eq(E.calls.scan, scans, "a keystroke scanned the bags")
list.search:SetText("")
E.bags = {}

-- A full list refuses a new item with its own message and stays open.
local lines = {}
for i = 1, 200 do lines[i] = i .. "=1" end
local store = table.concat(lines, "\n")
local owner = { active = true }
UI.Quantities(owner, "Targets", function() return Lists.Quantities(store) or {} end, function(values)
    local text = Lists.EncodeQuantities(values)
    if not text then return false end
    store = text
    return true
end, function() end)
list = OpenList(owner)
list.actions[1]:Click()
list.actions[2]:Click()
local save, editor
for _, frame in ipairs(E.frames) do
    if frame.text == "Save" then save = frame end
    if frame.input and frame.error then editor = frame end
end
editor.input:SetText("201"); save:Click()
editor.input:SetText("1"); save:Click()
eq(editor.error:GetText(), "This list is full.", "a full list gave no message")
eq(editor:IsShown(), true, "the editor closed instead of showing the message")
save:Click()
eq(editor:IsShown(), true, "the editor closed on the second attempt")
S.ToolListWindow.Refresh(owner)
eq(list:IsShown(), true, "a refused save closed the list")

-- A refusal that comes from the saver keeps the list open too.
local accept = false
UI.Quantities(owner, "Targets", function() return Lists.Quantities(store) or {} end, function() return accept end, function() end)
list = OpenList(owner)
list.buttons[1]:Click()
list.actions[3]:Click()
S.ToolListWindow.Refresh(owner)
eq(list:IsShown(), true, "a refusing saver closed the list")

-- The never sell list refuses its 201st item where the player adds it; a listed one passes.
E:Item(0, 1, 555, 1, 0)
lines[200] = nil
local protection = E:Start("inventoryProtection", { items = table.concat(lines, "\n"), sets = false })
local function Add(id)
    protection:Open()
    list = OpenList(protection)
    list.actions[1]:Click()
    if id then list.actions[2]:Click(); editor.input:SetText(id); save:Click() else list.buttons[1]:Click(); list.actions[1]:Click() end
end
Add("200")
eq(editor:IsShown(), false, "the 200th item kept its editor open")
eq(protection:IsProtected(200), true, "the 200th item was not listed")
Add("555")
eq(editor:IsShown(), true, "a refused item closed its editor")
eq(editor.error:GetText(), "This list is full.", "a full never sell list gave no message in the editor")
editor:Hide()
Add()
eq(list.status:GetText(), "This list is full.", "a full never sell list gave no message in the picker")
eq(protection:IsProtected(555), false, "a refused item counts as listed")
Add("200")
eq(editor:IsShown(), false, "a full list refused an item it holds")
-- Stock totals need only item IDs and counts. Check an occupied slot,
-- allowing the lists to look up the few names they actually display.
local readQuest, slotReads = C_Container.GetContainerItemQuestInfo, 0
C_Container.GetContainerItemQuestInfo = function(...)
    slotReads = slotReads + 1
    return readQuest(...)
end
E:Item(0, 1, 555, 3)
restock:Rows()
eq(slotReads, 0, "restock built detailed bag rows")
local shopping = E:Start("craftShopping", { quantities = "", choices = "" })
shopping:Rows()
eq(slotReads, 0, "craft shopping built detailed bag rows")
local mail = E:Start("mailTemplates", { templates = "Items|||555=1" })
mail.selected, mail.preview = 1, true
mail:Rows()
eq(slotReads, 0, "mail preview built detailed bag rows")
UI.Quantities(owner, "Targets", function() return { [555] = 2 } end, function() end, function() end)
eq(slotReads, 0, "quantity editor built detailed bag rows")
C_Container.GetContainerItemQuestInfo = readQuest
print("inventory data: " .. checks .. " behavior checks")
