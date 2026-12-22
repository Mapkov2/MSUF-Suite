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
    Collapse(client)
    ShownSlots(client)
    Bank(client)
end
print("bag grid hold: collapse, shown slots, combined stacks and bank tabs lay out again on both clients")
