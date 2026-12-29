-- Keep grid positions (holdGrid): a removed item leaves its place free, any other
-- change of the view lays the grid out again. Full Bags TOC, both clients.
local root = assert(arg[1], "repository root required")
local Harness = dofile(root .. "/tools/tests/suite_bags_harness.lua")

local function World(client, extra)
    local config = { inventoryView = 3, inventoryColumns = 8, inventoryRows = 8, holdGrid = true, hideEmptySlots = false,
        hideEmptyCategories = true, compactGroups = false, showRecent = false, mergeStacks = false,
        bankView = 4, showBankTabs = true, bankListView = false, bankHideEmptySlots = false }
    for key, value in pairs(extra or {}) do config[key] = value end
    local W = Harness.New(root, { client = client, config = config })
    -- Four consumables, one trade good, five empty slots.
    W.sizes[0] = 10
    for i = 1, 5 do
        W.Define(10 + i, { name = "Item " .. i, class = i == 5 and 7 or 0, quality = 1, maxStack = 20 })
        W.Put(0, i, 10 + i)
    end
    if config.full then -- no empty slot; pins covers every item of the first bag
        W.sizes[1] = 2
        for i = 6, 12 do
            W.Define(10 + i, { name = "More " .. i, class = 7 })
            W.Put(i > 10 and 1 or 0, i > 10 and i - 10 or i, 10 + i)
        end
        W.moduleState.pinned = {}
        for id = 11, config.pins and 20 or 0 do W.moduleState.pinned[id] = true end
    end
    return W
end

local function OpenBag(client, extra)
    local W = World(client, extra)
    W.Apply(); W.OpenBags(); W.Settle()
    local view = W.P.InventoryView
    assert(view.active and view.model.hold, "the bag did not hold its grid")
    return W, view
end

-- "line,column" of the item's button in the laid out grid.
local function Place(view, id)
    for _, cell in ipairs(view.model.layout) do
        if cell.row and cell.row.item.itemID == id then return cell.line .. "," .. cell.column end
    end
end

local function Click(W, button)
    assert(button:IsVisible(), "a click needs a visible button")
    W.Insecure(button.scripts.OnClick, button, "LeftButton"); W.Settle()
end

local function Sell(W, slot)
    W.items[0][slot] = nil
    W.BagChanged(0); W.Settle()
end

-- Selling the second item keeps every other item in place, with the empty slot shown or hidden.
local function Removal(client)
    for title, extra in pairs({ shown = {}, hidden = { hideEmptySlots = true }, first = { full = true },
        bands = { compactGroups = true }, byBag = { inventoryView = 2, sortMode = 2 },
        pinned = { inventoryView = 2, sortMode = 2, full = true, pins = true },
        -- Forever shows its physical slots in this view, which hold no positions.
        pinnedAll = client == "Mainline" and { inventoryView = 1, sortMode = 2, full = true, pins = true } or nil }) do
        local W, view = OpenBag(client, extra)
        local groups = view.model.groupsByKey
        assert(not extra.full or not groups.empty and not groups["bag:0"] and (groups.pinned ~= nil) == (extra.pins == true))
        local sold, third, places = Place(view, 12), Place(view, 13), {}
        for id = 11, 22 do places[id] = Place(view, id) end
        assert(sold and third and places[15] and (not extra.full or places[21]))
        Sell(W, 2)
        for id, place in pairs(places) do
            assert(id == 12 or Place(view, id) == place, title .. ": a sold item moved the items after it")
        end
        Sell(W, 5)
        assert(Place(view, 13) == third, title .. ": the last item of a group moved the others when it was sold")
        local slots = {}
        for _, cell in ipairs(view.model.layout) do
            local place = cell.line .. "," .. cell.column
            assert(not slots[place], title .. ": two cells share one place")
            slots[place] = cell.row and cell.row.item.slot or "heading"
        end
        assert(slots[sold] == (not extra.hideEmptySlots and 2 or nil), title .. ": the empty slot is not where the sold item was")
        -- A new item in that slot lays everything out again, as Close gaps does.
        W.Define(40, { name = "Item 0", class = 0, quality = 1 })
        W.Put(0, 2, 40); W.BagChanged(0); W.Settle()
        local new, moved, lines = Place(view, 40), Place(view, 13), view.model.lineCount
        view.model.hold = nil; view.Request(); W.Settle()
        assert(new and new == Place(view, 40) and moved == Place(view, 13) and lines == view.model.lineCount,
            title .. ": a new item left the old gaps")
    end
end

-- An item put back into its emptied slot is new: the other gap closes too.
local function Refill(client, hideEmpty)
    local W, view = OpenBag(client, { hideEmptySlots = hideEmpty })
    Sell(W, 2); Sell(W, 3)
    W.Put(0, 3, 13); W.BagChanged(0); W.Settle()
    assert(Place(view, 13) == "1,1", "a refilled slot left the old gaps")
end

local function Collapse(client)
    local W, view = OpenBag(client, { hideEmptySlots = true })
    local lines, place = view.model.lineCount, Place(view, 15)
    Click(W, view.labels[1].hit)
    assert(view.model.groups[1].collapsed and view.model.lineCount < lines and Place(view, 15) ~= place,
        "a collapsed group kept its space")
    Click(W, view.labels[1].hit)
    assert(not view.model.groups[1].collapsed and view.model.lineCount == lines and Place(view, 15) == place,
        "an expanded group did not get its space back")
end

-- The kept items must also stay in the order the view gives them.
local function MovedCategory(client)
    for _, collapsed in ipairs({ false, true }) do
        local W, view = OpenBag(client, { customCategories = "1|Alpha|11\n1|Beta|12", hideEmptySlots = true })
        if collapsed then Click(W, view.labels[1].hit); Click(W, view.labels[2].hit) end
        assert(view.model.groups[1].label == "Alpha" and view.model.layout[1].line == 0)
        W.S.Set("bags", "customCategories", "1|Beta|12\n1|Alpha|11"); W.Settle()
        local line = -1
        for _, cell in ipairs(view.model.layout) do
            if not cell.row then
                assert(cell.line > line, client .. ": the grid kept the old order of a moved category")
                line = cell.line
            end
        end
        assert(view.model.groups[1].label == "Beta" and view.model.layout[1].group == view.model.groups[1])
    end
end

local function LateItemData(client)
    -- Quality, item level, type, stack count (equal counts: by name) and price, best item loaded last.
    for sortMode, late in pairs({ [3] = { level = 90 }, [4] = { class = 0 }, [6] = { name = "A" }, [7] = { sellPrice = 90 } }) do
        local W = Harness.New(root, { client = client, config = { inventoryView = 2, inventoryColumns = 8, sortMode = sortMode, holdGrid = true } })
        W.sizes[0] = 5
        W.Define(11, { name = "M", class = 4, level = 50, sellPrice = 50 })
        W.Define(12, { name = "N", class = 7, level = 40, sellPrice = 40 })
        W.Define(13, { name = late.name or "Z", class = late.class or 9, level = late.level or 10, sellPrice = late.sellPrice or 1, cached = false })
        for i = 1, 3 do W.Put(0, i, 10 + i) end
        W.Apply(); W.OpenBags(); W.Settle()
        local view = W.P.InventoryView
        W.data[13].cached = true
        W.Fire("GET_ITEM_INFO_RECEIVED", 13, true); W.Settle()
        assert(Place(view, 13) == "1,0" and Place(view, 11) == "1,1" and Place(view, 12) == "1,2",
            client .. ": late item data left the old order in sort mode " .. sortMode)
    end
end

-- Taking from a stack is a removal too, also when the grid is sorted by count.
local function UsedStack(client)
    local W = World(client, { inventoryView = 2, sortMode = 6 })
    W.items[0][1].count, W.items[0][2].count = 9, 8
    W.Apply(); W.OpenBags(); W.Settle()
    local view = W.P.InventoryView
    local first, second = Place(view, 11), Place(view, 12)
    assert(first == "1,0" and second == "1,1")
    W.items[0][1].count = 5
    W.BagChanged(0); W.Settle()
    assert(Place(view, 11) == first and Place(view, 12) == second, client .. ": using up a stack moved the grid")
    view.model.hold = nil; view.Request(); W.Settle()
    assert(Place(view, 12) == first, "fixture: the smaller stack does not sort behind")
end

local function Merchant(W, open)
    W.Native(function() MerchantFrame:SetShown(open) end)
    W.Fire(open and "MERCHANT_SHOW" or "MERCHANT_CLOSED"); W.Settle()
end

local function ShownSlots(client)
    local W, view = OpenBag(client)
    local lines = view.model.lineCount
    W.S.Set("bags", "hideEmptySlots", true); W.Settle()
    assert(view.model.lineCount < lines, "hidden empty slots kept their lines")
    W, view = OpenBag(client, { hideEmptySlots = true })
    W.Put(0, 2, 11); W.BagChanged(0); W.Settle()
    assert(Place(view, 13) == "1,2")
    W.S.Set("bags", "mergeStacks", true); W.Settle()
    assert(Place(view, 13) == "1,1", "combined stacks left a gap")
    Merchant(W, true)
    assert(Place(view, 13) == "1,2", "a merchant did not split the combined stacks")
    Merchant(W, false)
    assert(Place(view, 13) == "1,1", "closing the merchant left a gap without a sale")
end

local function OpenBank(client, group)
    local W = World(client)
    W.bankTabs[Enum.BankType.Character] = { { ID = 6, name = "A" }, { ID = 7, name = "B" }, { ID = 8, name = "C" } }
    for bag = 6, 8 do
        W.sizes[bag] = 98
        for slot = 1, 98 do W.Put(bag, slot, slot > group and 15 or 11) end
    end
    W.Apply(); W.OpenBank(Enum.BankType.Character); W.Settle()
    local bank = W.P.BankInventory
    assert(bank.active and bank.model.hold, "the bank did not hold its grid")
    return W, bank
end

local function Bank(client)
    local W, bank = OpenBank(client, 23)
    local lines = bank.model.lineCount
    Click(W, bank.labels[1].hit)
    assert(bank.model.groups[1].collapsed and bank.model.lineCount < lines, "a collapsed bank group kept its space")

    W, bank = OpenBank(client, 98)
    lines = bank.model.lineCount
    local function Choose(key)
        for _, button in ipairs(bank.categories) do
            if button.key == key then return Click(W, button) end
        end
        error("no bank button " .. key)
    end
    Choose("tab:8")
    assert(bank.renderedTab == 8 and bank.model.layout[2].line == 1 and bank.model.lineCount < lines,
        "a bank tab kept its place in the whole bank")
    Choose("all")
    assert(bank.model.lineCount == lines, "the whole bank did not return")
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    Removal(client)
    Refill(client, false)
    Refill(client, true)
    Collapse(client)
    MovedCategory(client)
    LateItemData(client)
    UsedStack(client)
    ShownSlots(client)
    Bank(client)
end
print("bag grid hold: sold items keep the grid; collapse, moved categories, late item data, shown slots, combined stacks and bank tabs lay out again on both clients")
