-- F1: item level labels (and bind badges) of the bags ignore Blizzard's bag search.
-- Usage: lua5.1 F1.lua <suite-root>
-- Loads the full Bags TOC through the repository's own client model (suite_bags_harness.lua). The model's
-- combined bag lacks Blizzard's search handler, so it is added here exactly as in ContainerFrame.lua (Retail 12.2.0):
--   580-586 UpdateSearchResults only calls SetMatchesSearch; 622-623 INVENTORY_SEARCH_UPDATE calls nothing else;
--   800/828 the event is registered in OnShow and unregistered in OnHide.
local root = assert(arg[1], "suite root required")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")

local function World(client, view)
    local W = H.New(root, { client = client, config = { inventoryView = view } })
    local CF = W.CF
    function CF:UpdateSearchResults()
        for _, button in self:EnumerateValidItems() do
            local info = C_Container.GetContainerItemInfo(button:GetBagID(), button:GetID())
            button.matchesSearch = not (info and info.isFiltered)
        end
    end
    local onShow, onHide = CF.scripts.OnShow, CF.scripts.OnHide
    CF.scripts.OnShow = function(self) onShow(self); self:RegisterEvent("INVENTORY_SEARCH_UPDATE") end
    CF.scripts.OnHide = function(self) self:UnregisterEvent("INVENTORY_SEARCH_UPDATE"); onHide(self) end
    CF.scripts.OnEvent = function(self, event)
        if event == "INVENTORY_SEARCH_UPDATE" then self:UpdateSearchResults() end
    end
    W.sizes[0] = 6
    W.Define(1, { name = "Hero Helm", class = 4, equipLoc = "INVTYPE_HEAD", level = 600, quality = 4 })
    W.Define(2, { name = "Long Sword", class = 2, equipLoc = "INVTYPE_WEAPON", level = 610, quality = 4 })
    W.Define(3, { name = "Linen Cloth", class = 7, maxStack = 200 })
    W.Put(0, 1, 1)
    W.Put(0, 2, 2)
    W.Apply()
    W.OpenBags()
    W.Settle()
    return W
end

local function Label(W, bag, slot)
    for _, button in W.CF:EnumerateValidItems() do
        if button:GetBagID() == bag and button:GetID() == slot then
            local record = W.M.overlays[button]
            return record and record.label and record.label:IsShown() or false, button
        end
    end
end

local bad = 0
local function Expect(what, got, want)
    print(("  %-58s %s%s"):format(what, tostring(got), got == want and "" or "   <-- expected " .. tostring(want)))
    if got ~= want then bad = bad + 1 end
end
local function OnlySword(item) return item.id == 2 end

for _, client in ipairs({ "Mainline", "Forever" }) do
    print(client .. ", Blizzard grid, default item level labels")
    local W = World(client, 4)
    assert(Label(W, 0, 1) and Label(W, 0, 2), "both labels start visible")
    W.Search(OnlySword) W.CF:UpdateSearchResults() W.Settle()
    local helm, button = Label(W, 0, 1)
    assert(button.matchesSearch == false, "Blizzard dims the helm")
    Expect("search 'sword': label on the dimmed helm", helm, false)
    Expect("search 'sword': label on the matching sword", (Label(W, 0, 2)), true)
    W.Put(0, 3, 3, 5)
    W.items[0][3].filtered = true
    W.BagChanged(0) W.Settle()
    Expect("loot during the search: label on the dimmed helm", (Label(W, 0, 1)), false)
    W.Search(nil) W.CF:UpdateSearchResults() W.Settle()
    assert(button.matchesSearch == true, "Blizzard undims the helm")
    Expect("search cleared: label on the helm", (Label(W, 0, 1)), true)
    W.CloseBags() W.OpenBags() W.Settle()
    Expect("after closing and opening the bag", (Label(W, 0, 1)), true)
end

-- The Suite views filter through the same native search (InventoryView.lua 27, 337): a hidden item loses its label in
-- the same UpdateItems and comes back without it once the search ends.
for _, client in ipairs({ "Mainline", "Forever" }) do
    for _, view in ipairs({ { 1, "All items" }, { 2, "By bag" }, { 3, "Categories" } }) do
        print(client .. ", Suite view " .. view[2])
        local W = World(client, view[1])
        W.Search(OnlySword) W.CF:UpdateSearchResults() W.Settle()
        W.Put(0, 3, 3, 5)
        W.items[0][3].filtered = true
        W.BagChanged(0) W.Settle()
        W.Search(nil) W.CF:UpdateSearchResults() W.Settle()
        local helm, button = Label(W, 0, 1)
        assert(button:IsVisible(), "the helm is back on screen")
        Expect("loot during the search, search cleared: label on the helm", helm, true)
    end
end

if bad > 0 then print("BUG") os.exit(1) end
print("OK")
