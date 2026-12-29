local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local A, AH, Tools = {}, C_AuctionHouse, S.ToolListWindow
P.RestockAuction = A
local CAP, BUY = "suite-stock-cap", "suite-stock-buy"
local SORT = { { sortOrder = 0, reverseSort = false } } -- AuctionHouseSortOrder.Price
local EVENTS = { "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASE_FAILED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASED", "ITEM_SEARCH_RESULTS_UPDATED" }
local MAIL = { "MAIL_SHOW", "MAIL_CLOSED" }
local COMBAT = { inCombat = true }
local order, owner, caps, bought = nil, nil, nil, {}

local function Positive(n) return S.Finite(n) and n > 0 and n % 1 == 0 end
local function House()
    if not owner or not owner.active or not owner.config.auction or NS.InCombat() then return false end
    local frame = AuctionHouseFrame
    if not NS.Safety.CanAccessFrame(frame) then return false end
    local shown = frame:IsVisible()
    return S.Public(shown) and shown == true
end

-- While Blizzard's own dialog is open, the quote belongs to it.
local function DialogClosed()
    local dialog = AuctionHouseFrame.BuyDialog
    if not NS.Safety.CanAccessFrame(dialog) then return false end
    local shown = dialog:IsShown()
    return S.Public(shown) and shown == false
end
local function Idle() return House() and Tools.IsOpen(A) and DialogClosed() end

local function Count(id)
    local count = C_Item.GetItemCount(id, false, false, false, false)
    if S.Finite(count) and count >= 0 then return count end
end

-- Reuse the parsed targets while the settings string is unchanged. Bag
-- counts must still be read live at both price request and confirmation.
local targetText, targets
local function Missing(id)
    if targetText ~= owner.config.targets then
        targetText = owner.config.targets
        targets = NS.InventoryLists.Quantities(targetText)
    end
    local target = targets and targets[id]
    if not Positive(target) then return end
    local count = Count(id)
    if count and target > count then return target - count end
end

-- bought[id] keeps an item from being ordered twice while its delivery waits in the mailbox:
-- left is what the player still has to take out. Only a visit to the mailbox counts it down,
-- since the bags also gain and lose the item in other ways.
local function Release(id)
    bought[id] = nil
    if next(bought) then return end
    for _, event in ipairs(MAIL) do owner.context:RemoveEvent(event) end
end

local function Mailbox(_, event)
    for id, delivery in pairs(bought) do
        if event == "MAIL_SHOW" then
            delivery.count, delivery.closed = Count(id), nil
        elseif delivery.answered then
            -- The last stack can reach the bags just after the mailbox closed.
            delivery.closed = true
        elseif delivery.count then
            -- Nobody knows whether anything was bought; the player has looked.
            Release(id)
        end
    end
end

local function Watch()
    for _, event in ipairs(MAIL) do owner.context:Event(event, Mailbox, COMBAT) end
end

local function Delivered(id, delivery)
    local before, count = delivery.count, Count(id)
    if not before or not count then return false end
    delivery.left = delivery.left - math.max(0, count - before)
    delivery.count = not delivery.closed and count or nil
    return delivery.left <= 0
end

local function Valid(o)
    return o and order == o and o.profile == NS.DB and Idle() and o.targets == owner.config.targets
        and o.cap == caps[o.id] and o.quantity == Missing(o.id)
end

local function Stop(message)
    local o = order
    if not o then return end
    order, A.rows = nil, nil
    owner.context:Cancel(A.Timeout)
    for _, event in ipairs(EVENTS) do owner.context:RemoveEvent(event) end
    S.HideQuestion(BUY)
    if o.state == "quote" or o.state == "confirm" then
        if DialogClosed() then S.QoLRestrictedCall(AH.CancelCommoditiesPurchase) end
    end
    if message then S.Print(S.Text(message)) end
    Tools.Refresh(A)
end

function A.Timeout()
    Stop("Auction request expired. Check your mail before ordering again.")
end

local function Cancel()
    if order and order.state == "confirm" then Stop() end
end

local function Confirm(o)
    if order ~= o or o.state ~= "confirm" then return end
    local remaining, money = AH.GetQuoteDurationRemaining(), GetMoney()
    if not Valid(o) or not S.Finite(remaining) or remaining <= .25 or not S.Finite(money)
        or money < o.total or o.total > o.cap * o.quantity then
        Stop("Order changed or expired. Request a new price.")
        return
    end
    o.state = "sent"
    bought[o.id] = { left = o.quantity }
    Watch()
    owner.context:After(12, A.Timeout)
    if not S.QoLRestrictedCall(AH.ConfirmCommoditiesPurchase, o.id, o.quantity) and order == o then
        Release(o.id)
        Stop("Auction purchase failed.")
    end
end

-- The quote event carries prices only. Permit a single pending request and
-- require an exact match to the selected quantity and the priced search rows.
local function Price(o, unit, total)
    if not Positive(unit) or not Positive(total) or unit > o.cap or total ~= o.total then
        Stop("Order changed or expired. Request a new price.")
        return
    end
    o.state = "confirm"
    S.Confirm(BUY, { text = "%s", text_arg1 = o.text, callback = function() Confirm(o) end, cancelCallback = Cancel })
end

local function Total(o)
    local n = AH.GetNumCommoditySearchResults(o.id)
    if not Positive(n) then return end
    local left, total = o.quantity, 0
    for i = 1, math.min(n, 1000) do
        local row = AH.GetCommoditySearchResultInfo(o.id, i)
        local price, qty = S.PublicField(row, "unitPrice"), S.PublicField(row, "quantity")
        if S.PublicField(row, "itemID") ~= o.id or not Positive(price) or price > o.cap or not Positive(qty) then return end
        -- The row counts the player's own listings too; the auction house never sells them back.
        local take = math.min(qty - (S.PublicField(row, "numOwnerItems") or 0), left)
        total, left = total + take * price, left - take
        if left <= 0 then return total end
    end
end

-- The search rows only price the order: the client accepts StartCommoditiesPurchase
-- solely inside the player's own click, so the quote waits for Buy.
local function Offer(o)
    local total, money = Total(o), GetMoney()
    if not total or not S.Finite(money) or money < total then
        Stop("Not enough stock within your price limit or not enough gold.")
        return
    end
    o.state, o.total = "ready", total
    o.text = S.Text("Buy %d × %s for %s?"):format(o.quantity, S.InventoryData.Label(o.id), S.MoneyText(total))
    owner.context:Cancel(A.Timeout)
    Tools.Refresh(A)
end

local function HouseFree()
    local ready, remaining = AH.IsThrottledMessageSystemReady(), AH.GetQuoteDurationRemaining()
    if S.Public(ready) and ready and S.Finite(remaining) and remaining <= 0 then return true end
    S.Print(S.Text("Auction house busy. Try again shortly."))
    return false
end

local function Ready(row)
    return row ~= nil and order ~= nil and order.state == "ready" and order.id == row.itemID
end

-- Takes only the price on show; rows that changed since then need a new check.
local function Buy(_, row)
    if not Ready(row) then return end
    local o, money = order, GetMoney()
    if not Valid(o) or Total(o) ~= o.total or not S.Finite(money) or money < o.total then
        Stop("Order changed or expired. Request a new price.")
        return
    end
    if not HouseFree() then return end
    o.state = "quote"
    owner.context:After(12, A.Timeout)
    Tools.Refresh(A)
    if not S.QoLRestrictedCall(AH.StartCommoditiesPurchase, o.id, o.quantity) then Stop("Auction purchase failed.") end
end

local function Response(_, event, first, second)
    local o = order
    if not o then return end
    if o.state == "sent" then
        if event == "COMMODITY_PURCHASED" and S.Finite(first) and first == o.id and S.Finite(second) and second == o.quantity
            or event == "COMMODITY_PURCHASE_SUCCEEDED" then
            if bought[o.id] then bought[o.id].answered = true end
            Stop("Purchase complete. Collect your items from the mailbox.")
        elseif event == "COMMODITY_PURCHASE_FAILED" then
            Release(o.id)
            Stop("Auction purchase failed.")
        end
        return
    end
    if not Valid(o) then
        Stop()
        return
    end
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        if (o.state == "search" or o.state == "ready") and S.Finite(first) and first == o.id then Offer(o) end
    elseif o.state == "search" then
        if event == "ITEM_SEARCH_RESULTS_UPDATED" and S.PublicField(first, "itemID") == o.id then
            Stop("Only stackable auction commodities are supported.")
        end
    elseif event == "COMMODITY_PRICE_UPDATED" and o.state == "quote" then
        Price(o, first, second)
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" or event == "COMMODITY_PURCHASE_FAILED"
        or event == "COMMODITY_PRICE_UPDATED" then
        Stop("Order changed or expired. Request a new price.")
    end
end

-- A priced order waits for the player only: other items and limits stay open.
local function Busy() return order ~= nil and order.state ~= "ready" end

local function Search(_, row)
    if not row or Busy() or not Idle() or bought[row.itemID] then return end
    local id = row.itemID
    local qty, cap = Missing(id), caps[id]
    if not qty or not Positive(cap) or cap > 100000000000 then return end
    if not HouseFree() then return end
    order = { id = id, quantity = qty, cap = cap, state = "search", profile = NS.DB, targets = owner.config.targets }
    for _, event in ipairs(EVENTS) do owner.context:Event(event, Response) end
    owner.context:After(8, A.Timeout)
    Tools.Refresh(A)
    if not S.QoLRestrictedCall(AH.SendSearchQuery, AH.MakeItemKey(id), SORT, false) then Stop("Auction purchase failed.") end
end

local function SetCap(_, row)
    if not row or Busy() or not Idle() then return end
    local id, profile = row.itemID, NS.DB
    S.AskText(CAP, { text = S.Text("Maximum gold per item (up to 4 decimals, 0 clears the limit)"),
        maxLetters = 13, acceptText = ACCEPT, cancelText = CANCEL, callback = function(text)
            if not Idle() or NS.DB ~= profile or Busy() or not S.PublicText(text) then return end
            local raw = text:gsub(",", ".")
            local gold = raw:match("^%d+%.?%d?%d?%d?%d?$") and tonumber(raw)
            if not gold or gold > 10000000 then
                S.Print(S.Text("Invalid price."))
                return
            end
            caps[id] = gold > 0 and math.floor(gold * 10000 + .5) or nil
            if order and not Valid(order) then return Stop() end
            A.rows = nil
            Tools.Refresh(A)
        end })
end

local function Rows()
    if A.rows then return A.rows end
    local rows = owner:Rows()
    for _, row in ipairs(rows) do
        local id = row.itemID
        local price = Positive(caps[id]) and S.MoneyText(caps[id]) or S.Text("Set price limit")
        row.label = row.label .. "  /  " .. price
        row.detail = row.detail .. "\n" .. S.Text("Maximum per item: %s"):format(price)
        if bought[id] then row.detail = S.Text("Check your mailbox before ordering again.") end
    end
    A.rows = rows
    return rows
end

local function Hide()
    A.rows = nil
    Stop()
    S.HideQuestion(CAP)
end

local function Open()
    if not House() then
        S.Print(S.Text("Open the auction house first."))
        return
    end
    caps = NS.CharacterData("restockPriceLimits")
    if not caps then return end
    Tools.Open(A, { title = "Auction house restocking", rows = Rows, valid = House, onHide = Hide,
        help = "Select a commodity, set a unit price limit, then review the total before buying.",
        empty = "No stock targets yet. Choose Edit targets to add your consumables or materials.",
        status = function()
            if not order then return "" end
            return order.state == "ready" and order.text or S.Text("Waiting for auction house confirmation")
        end,
        actions = {
            { label = "Set price limit", run = SetCap, enabled = function(_, row) return row and not Busy() end },
            { label = "Check price", run = Search, enabled = function(_, row)
                return row and not Busy() and not Ready(row) and not bought[row.itemID] and Positive(caps[row.itemID])
                    and Missing(row.itemID) ~= nil
            end },
            { label = "Buy", run = Buy, enabled = function(_, row) return Ready(row) end },
            { label = "Back", run = function() owner:Open() end },
        } })
end
A.Action = { label = "Auction house", run = Open }

function A.Bags()
    if not owner then return end
    A.rows = nil
    for id, delivery in pairs(bought) do
        if not Missing(id) or Delivered(id, delivery) then Release(id) end
    end
    if order and order.state ~= "sent" and not Valid(order) then Stop() end
    Tools.Refresh(A)
end

local function Closed()
    if A.button then A.button:Hide() end
    Tools.Close(A)
    Hide()
end

local Update
local function Show(self)
    if not House() then return end
    if not A.button then
        A.button = S.CreateFrame("Button", nil, AuctionHouseFrame, "UIPanelButtonTemplate")
        A.button:SetSize(170, 24)
        A.button:SetText(S.Text("Stock targets"))
        A.button:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -48, -1)
        A.button:SetScript("OnClick", Open)
    end
    self.context:Event("PLAYER_REGEN_DISABLED", Update, COMBAT)
    A.button:Show()
end

-- The auction UI can load and show during the same event. Run after its
-- handler, only for this visit, and cancel on combat or closing.
Update = function(self, event)
    if event == "AUCTION_HOUSE_SHOW" then
        self.context:After(.05, Show)
        return
    end
    self.context:Cancel(Show)
    Closed()
    self.context:RemoveEvent("PLAYER_REGEN_DISABLED")
end

function A.Disable(self)
    if owner ~= self then return end
    self.context:Cancel(Show)
    Closed()
    for _, event in ipairs(MAIL) do self.context:RemoveEvent(event) end
    -- What the player takes out meanwhile goes unseen, so the next visit settles these.
    for _, delivery in pairs(bought) do delivery.answered, delivery.count = nil, nil end
    owner, caps, targetText, targets = nil, nil, nil, nil
    self.context:RemoveEvent("AUCTION_HOUSE_SHOW")
    self.context:RemoveEvent("AUCTION_HOUSE_CLOSED")
    self.context:RemoveEvent("PLAYER_REGEN_DISABLED")
end

function A.Refresh(self)
    if not self.config.auction then
        if owner then A.Disable(self) end
        return
    end
    owner = self
    if next(bought) then Watch() end
    A.rows = nil
    if order and not Valid(order) then Stop() end
    Tools.Refresh(A)
    self.context:Event("AUCTION_HOUSE_SHOW", Update)
    self.context:Event("AUCTION_HOUSE_CLOSED", Update, COMBAT)
    Show(self)
end
