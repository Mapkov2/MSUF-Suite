-- Item levels in the Suite's own bank views (full Bags TOC, client model of
-- suite_bags_harness.lua). The client names a slot for every item, and every
-- item has a level: INVTYPE_NON_EQUIP_IGNORE stands for "nobody can wear it".
-- The number belongs on equipment only.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local BANK, WARBANK, NO_SLOT = 6, 12, "INVTYPE_NON_EQUIP_IGNORE"
local ITEMS = {
    { id = 10, name = "Potion", class = 0, maxStack = 20, level = 80, equipLoc = NO_SLOT },
    { id = 11, name = "Herb", class = 7, maxStack = 1000, level = 70, equipLoc = NO_SLOT },
    { id = 12, name = "Quest item", class = 12, level = 60, equipLoc = NO_SLOT },
    { id = 13, name = "Old letter", class = 15, level = 1, equipLoc = "" },
    { id = 20, name = "Helm", class = 4, level = 650, equipLoc = "INVTYPE_HEAD", shows = "650" },
    { id = 21, name = "Bow", class = 2, level = 640, equipLoc = "INVTYPE_RANGED", shows = "640" },
}

-- Every item number the bank writes, by "bag:slot", from the first page to
-- the last; "" for a button without one. Scrolling reuses the buttons.
local function Written(W)
    local bank, seen = W.P.BankInventory, {}
    local Wheel, top = bank.frame.scripts.OnMouseWheel
    Wheel(bank.frame, 100)
    repeat
        for _, button in ipairs(bank.buttons) do
            local record = button.shown and button.record
            if record and record.itemID then
                seen[record.bag .. ":" .. record.slot] = button.level.shown and button.level.text or ""
            end
        end
        top = bank.scroll
        Wheel(bank.frame, -1)
    until bank.scroll == top
    return seen
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, { client = client, config = { bankView = 2 } })
    local reads, Level, Equippable = {}, C_Item.GetDetailedItemLevelInfo, C_Item.IsEquippableItem
    C_Item.GetDetailedItemLevelInfo = function(link)
        reads[link] = (reads[link] or 0) + 1
        return Level(link)
    end
    C_Item.IsEquippableItem = function(link)
        return Equippable(link) and select(4, C_Item.GetItemInfoInstant(link)) ~= NO_SLOT
    end
    W.sizes[0], W.sizes[BANK], W.sizes[WARBANK] = 4, 8, 8
    W.bankTabs[Enum.BankType.Character] = { { ID = BANK, name = "Bank tab" } }
    W.bankTabs[Enum.BankType.Account] = { { ID = WARBANK, name = "Warband tab" } }
    for slot, item in ipairs(ITEMS) do
        W.Define(item.id, item)
        W.Put(BANK, slot, item.id, 1)
        W.Put(WARBANK, slot, item.id, 1)
    end
    W.Apply()
    assert(W.config.showBankItemLevel == true, "item levels in the bank are on by default")
    W.OpenBank(Enum.BankType.Character)
    W.Settle()

    -- Combined bank, combined warbank and bank categories, grid and list.
    for _, view in ipairs({ { 2, BANK }, { 3, WARBANK }, { 4, BANK }, { 4, WARBANK } }) do
        -- A single-bank view follows Blizzard's active deposit tab.
        if view[1] == 3 then W.Native(W.BankFrame.BankPanel.SetBankType, W.BankFrame.BankPanel, Enum.BankType.Account) end
        for _, listed in ipairs({ false, true }) do
            assert(W.S.Set("bags", "bankView", view[1]))
            assert(W.S.Set("bags", "bankListView", listed))
            W.Settle()
            local where = client .. ", bank view " .. view[1] .. (listed and " as a list" or " as a grid")
            local seen = Written(W)
            for slot, item in ipairs(ITEMS) do
                local level = assert(seen[view[2] .. ":" .. slot], where .. ": not in view: " .. item.name)
                assert(level == (item.shows or ""), where .. ": " .. item.name .. " shows item level '" .. level .. "'")
            end
        end
    end
    for _, item in ipairs(ITEMS) do
        local count = reads["item:" .. item.id] or 0
        assert(count == 0 or item.shows, client .. ": the level of an item nobody can wear was read: " .. item.name)
    end

    assert(W.S.Set("bags", "showBankItemLevel", false))
    W.Settle()
    local seen = Written(W)
    for slot, item in ipairs(ITEMS) do
        assert(seen[BANK .. ":" .. slot] == "", client .. ": " .. item.name .. " shows an item level with the option off")
    end
end

-- Switched on for the first time while Blizzard's own bank is already open.
-- The client raises "Font not set" for text on a font string without a font.
for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, { client = client, config = { enabled = false, bankView = 1 } })
    local panel, buttons = W.BankFrame.BankPanel, {}
    W.sizes[BANK] = 2
    W.bankTabs[Enum.BankType.Character] = { { ID = BANK, name = "Bank tab" } }
    for slot = 1, 2 do
        W.Define(20 + slot, { name = "Helm " .. slot, class = 4, level = 600 + slot, equipLoc = "INVTYPE_HEAD" })
        W.Put(BANK, slot, 20 + slot)
        local button = W.NewWidget("ItemButton", nil, panel, true)
        function button:GetBankTabID() return BANK end
        function button:GetContainerSlotID() return slot end
        function button:Refresh() end
        local Create = button.CreateFontString
        function button:CreateFontString(name, layer, template)
            local text = Create(self, name, layer, template)
            local SetText, SetFont, font = text.SetText, text.SetFont, template
            function text:SetFont(...) font = true; return SetFont(self, ...) end
            function text:SetText(value) return SetText(assert(font and self, "FontString:SetText(): Font not set"), value) end
            return text
        end
        buttons[slot] = button
    end
    function panel:EnumerateValidItems()
        local slot = 0
        return function() slot = slot + 1; return buttons[slot] end
    end
    W.Apply()
    W.OpenBank(Enum.BankType.Character)
    W.Settle()
    W.config.enabled = true
    W.Apply()
    for slot, button in ipairs(buttons) do
        local record = assert(W.M.bankOverlays[button], client .. ": an open bank gets no item level when Bags is switched on")
        assert(record.label.shown and record.label.text == tostring(600 + slot), client .. ": wrong item level in the open bank")
    end
end
print("bank item levels: only equipment shows one, in every Suite bank view, as a grid and as a list")
