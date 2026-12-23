local _, P = ...
local NS, S = P.NS, P.Suite
local UI = {}
S.InventoryToolsUI = UI

function UI.Number(owner, title, value, save, valid)
    S.ToolListWindow.Edit(owner, { title = title, label = "Enter a whole quantity from 1 to 99,999.", text = tostring(value or 1),
        maxBytes = 5, valid = valid, onSave = function(self, text)
            local count = tonumber(text)
            if not count or count % 1 ~= 0 or count < 1 or count > 99999 then return false, S.Text("Enter a whole quantity from 1 to 99,999.") end
            return save(self, count)
        end })
end

function UI.Text(owner, title, value, limit, save, valid)
    S.ToolListWindow.Edit(owner, { title = title, text = value or "", maxBytes = limit or 64, valid = valid,
        onSave = function(self, text)
            text = text:gsub("[\r\n]", " ")
            if not text:find("%S") then return false, S.Text("Enter a name.") end
            return save(self, text)
        end })
end

-- Names a row whose item the client has loaded since; true when one changed.
local function NameRows(rows)
    local changed = false
    for i = 1, #rows do
        local row = rows[i]
        local label = S.InventoryData.Label(row.itemID)
        if row.label ~= label then
            row.label, row.search, changed = label, S.InventoryData.Name(row.itemID) .. " " .. row.itemID, true
        end
    end
    return changed
end

local function ByName(a, b) return a.search < b.search end

-- pick(owner, id) returns false and the reason when it refuses the item.
function UI.PickItem(owner, pick, back, valid)
    local items = S.InventoryData.Bags()
    local rows, seen = {}, {}
    for i = 1, #items do
        local item = items[i]
        if not seen[item.itemID] then
            seen[item.itemID] = true
            rows[#rows + 1] = { key = item.itemID, itemID = item.itemID, icon = item.icon,
                detail = S.Text("Choose this item to add it to your list.") }
        end
    end
    S.ToolListWindow.Open(owner, { title = "Choose an item", help = "Search your bags by name. You can also enter an item link or ID.",
        empty = "No items found in your bags. Enter an item link or ID to add an item.", valid = valid,
        rows = function()
            if NameRows(rows) then table.sort(rows, ByName) end
            return rows
        end,
        actions = {
            { label = "Choose item", enabled = function(_, row) return row ~= nil end,
                run = function(self, row, window)
                    local picked, why = pick(self, row.itemID)
                    if picked == false then window:SetStatus(why) end
                end },
            { label = "Item link or ID", run = function(self)
                S.ToolListWindow.Edit(self, { title = "Item link or ID", label = "Paste an item link or enter its item ID.", maxBytes = 1024, valid = valid,
                    onSave = function(module, text)
                        local id = tonumber(text:match("item:(%d+)")) or tonumber(text)
                        if not id or id % 1 ~= 0 or id < 1 or id > 9999999 then return false, S.Text("Enter a valid item link or ID.") end
                        return pick(module, id)
                    end })
            end },
            { label = "Back", run = back },
        } })
end

function UI.Quantities(owner, title, get, set, back, valid, itemID)
    local baseline = NS.InventoryLists.EncodeQuantities(get())
    local function Valid()
        return (not valid or valid()) and NS.InventoryLists.EncodeQuantities(get()) == baseline
    end
    -- set(values) may refresh this window before it returns, so the new
    -- baseline has to be in place by then; a refusal gives the old one back.
    local function Store(values)
        if not Valid() then return false end
        local encoded = NS.InventoryLists.EncodeQuantities(values)
        if not encoded then return false end
        local previous = baseline
        baseline = encoded
        local saved = set(values) or false
        if not saved then baseline = previous end
        return saved
    end
    local Open
    local function AddItem(module, id)
        UI.Number(module, "Item quantity", get()[id] or 1, function(_, count)
            local values = get()
            values[id] = count
            if Store(values) == false then return false, S.Text("This list is full.") end
            Open()
        end, Valid)
    end
    Open = function()
        S.ToolListWindow.Open(owner, { title = title, valid = Valid,
            help = "Add items from your bags, then choose the quantity for each item.",
            empty = "Your list is empty. Choose Add item to begin.",
            rows = function() local counts = S.InventoryData.Counts() return S.InventoryData.QuantityRows(get(), counts) end,
            actions = {
                { label = "Add item", run = function(self) UI.PickItem(self, AddItem, Open, Valid) end,
                    drop = function(self, id) AddItem(self, id) end },
                { label = "Quantity", enabled = function(_, row) return row ~= nil end, run = function(self, row)
                    local id = row.itemID
                    UI.Number(self, "Item quantity", row.quantity, function(_, count)
                        local values = get()
                        values[id] = count
                        return Store(values)
                    end, Valid)
                end },
                { label = "Remove", enabled = function(_, row) return row ~= nil end, run = function(_, row)
                    local values = get()
                    values[row.itemID] = nil
                    Store(values)
                end },
                { label = "Back", run = back or function() S.ToolListWindow.Close(owner) end },
            } })
    end
    Open()
    if itemID then AddItem(owner, itemID) end
end
