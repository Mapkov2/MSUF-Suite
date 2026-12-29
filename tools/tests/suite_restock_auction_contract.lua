-- Client boundary: a price response alone must never spend gold.
local root = assert(arg[1])
local secret = newproxy(true)
local function public(v) return v ~= secret end
local function number(v) return public(v) and type(v) == "number" end
local function field(t, k)
    if public(t) and type(t) == "table" and public(t[k]) then return t[k] end
end
local house, combat, quantity, money, price, remaining = true, false, 1, 100000, 12000, 0
local store, events, ctx = {}, {}, {}
local spec, cap, confirm, shown, button, timeout
local searches, quotes, purchases, parses = 0, 0, 0, 0
local clicking = false
local NS = { DB = {}, Client = { isForever = false },
    CharacterData = function(k) assert(k == "restockPriceLimits") return store end,
    InCombat = function() return combat end, Safety = { CanAccessFrame = function() return true end },
    InventoryLists = { Quantities = function(text) parses = parses + 1 return { [11] = tonumber(text:match("=(%d+)")) } end } }
AuctionHouseFrame = { IsVisible = function() return house end, BuyDialog = { IsShown = function() return false end } }
C_Item = { GetItemCount = function(id) assert(id == 11) return quantity end }
GetMoney = function() return money end
C_AuctionHouse = {
    GetQuoteDurationRemaining = function() return remaining end,
    IsThrottledMessageSystemReady = function() return true end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key) assert(key.itemID == 11) searches = searches + 1 end,
    GetNumCommoditySearchResults = function() return 1 end,
    GetCommoditySearchResultInfo = function(id) return { itemID = id, unitPrice = price, quantity = 50 } end,
    StartCommoditiesPurchase = function(id, n)
        assert(clicking, "the client blocks a quote request outside the player's click")
        assert(id == 11 and n == 3)
        quotes, remaining = quotes + 1, 9
    end,
    CancelCommoditiesPurchase = function() remaining = 0 end,
    ConfirmCommoditiesPurchase = function(id, n)
        assert(id == 11 and n == 3)
        purchases, remaining = purchases + 1, 0
    end,
}
local tools = {
    Open = function(_, s) spec, shown = s, true end,
    IsOpen = function() return shown end,
    Close = function() if shown then shown = false spec.onHide() end end,
    Refresh = function() end,
}
local S = { Public = public, Finite = number, PublicField = field,
    PublicText = function(x) return public(x) and type(x) == "string" and x end,
    InventoryData = { Label = function() return "Flask |A:Tier2:15:17:1:0|a" end }, MoneyText = tostring,
    Text = function(t) return t end, Print = function() end,
    CreateFrame = function()
        button = { SetSize = function() end, SetPoint = function() end,
            SetText = function(_, text) button.text = text end,
            Hide = function() end, Show = function() end, SetScript = function(_, _, fn) button.click = fn end }
        return button
    end,
    AskText = function(_, data) cap = data.callback end,
    Confirm = function(_, data) confirm = data end,
    HideQuestion = function() end, ToolListWindow = tools,
    QoLRestrictedCall = function(fn, ...) fn(...) return true end }
function ctx:After(_, fn) timeout = fn end
function ctx:Cancel(fn) if timeout == fn then timeout = nil end end
function ctx:Event(name, fn) events[name] = fn end
function ctx:RemoveEvent(name) events[name] = nil end
local m = { active = true, context = ctx, config = { targets = "11=4" },
    Rows = function() return { { itemID = 11, label = "Flask", detail = "Stock" } } end }
local p = { NS = NS, Suite = S }
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/RestockAuction.lua"))("Suite", p)
local a = p.RestockAuction
a.Refresh(m)
assert(not next(events))
m.config.auction = true
a.Refresh(m)
assert(button.text == "Stock targets")
button.click()
local row = spec.rows()[1]
local limit, check, buy = spec.actions[1], spec.actions[2], spec.actions[3]
assert(buy.label == "Buy", "the quote needs a click of its own")
local function fire(event, ...) assert(events[event], event)(m, event, ...) end
local function search()
    check.run(nil, row)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 12)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
    clicking = true
    buy.run(nil, row)
    clicking = false
end
local function ask()
    confirm = nil
    search()
    fire("COMMODITY_PRICE_UPDATED", 12000, 36000)
    assert(confirm and confirm.text_arg1:find("36000") and purchases == 0)
    assert(confirm.text_arg1:find("|A:Tier2", 1, true))
    return confirm.callback
end
check.run(nil, row)
assert(searches == 0)
limit.run(nil, row)
cap("1,2345")
assert(store[11] == 12345)
price = 12346
search()
assert(quotes == 0 and not timeout)
price = secret
search()
assert(quotes == 0)
price = 12000
search()
fire("COMMODITY_PRICE_UPDATED", 12000, 36001)
assert(not confirm and not timeout)
local accept = ask()
AuctionHouseFrame.BuyDialog.IsShown = function() return true end
accept()
assert(purchases == 0 and not timeout)
AuctionHouseFrame.BuyDialog.IsShown = function() return false end
remaining = 0
accept = ask()
quantity = 2
accept()
quantity = 1
accept = ask()
remaining = 0
accept()
accept = ask()
money = 5
accept()
money = 100000
accept = ask()
NS.DB = {}
accept()
accept = ask()
combat = true
fire("PLAYER_REGEN_DISABLED")
accept()
assert(purchases == 0 and not shown and not timeout and not events.COMMODITY_PRICE_UPDATED)
combat, remaining = false, 0
fire("AUCTION_HOUSE_SHOW")
timeout(m)
button.click()
accept = ask()
timeout()
accept()
accept = ask()
accept()
accept()
assert(purchases == 1)
fire("COMMODITY_PURCHASED", 11, 3)
assert(not check.enabled(nil, row) and not events.COMMODITY_PRICE_UPDATED)
quantity = 4
a.Bags()
quantity = 1
assert(check.enabled(nil, row))
assert(parses == 1, "repeated quote and bag events must reuse the parsed targets")
m.config.targets = "11=1"
assert(not check.enabled(nil, row) and parses == 2)
-- The order guards its item only until the player took it out of the mailbox, whatever the
-- bags held meanwhile. Outside an order nobody listens to the mail.
m.config.targets = "11=4"
local function mail(...)
    if events.MAIL_SHOW then events.MAIL_SHOW(m, "MAIL_SHOW") end
    for _, count in ipairs({ ... }) do
        quantity = count
        a.Bags()
    end
    if events.MAIL_CLOSED then events.MAIL_CLOSED(m, "MAIL_CLOSED") end
end
local function free() return check.enabled(nil, row) and not spec.rows()[1].detail:find("Check your mailbox", 1, true) end
local function order(answered)
    quantity = 1
    a.Bags()
    assert(free(), "the item was not free to order")
    search()
    fire("COMMODITY_PRICE_UPDATED", 12000, 36000)
    confirm.callback()
    if answered == "late" then
        quantity = 4
        a.Bags()
        fire("COMMODITY_PURCHASED", 11, 3)
        return
    end
    if answered then fire("COMMODITY_PURCHASED", 11, 3) else timeout() end
    assert(not free() and not events.COMMODITY_PURCHASED, "an order still in the mailbox could be repeated")
end
order("late")
order(true)
quantity = 0
a.Bags()
quantity = 3
a.Bags()
assert(not free(), "items from elsewhere passed as the delivery")
quantity = 0
a.Bags()
mail()
mail(2)
assert(not free(), "one of three is still in the mailbox")
mail(3)
assert(free(), "the item stays blocked after its delivery was taken, one short of the target")
assert(not events.MAIL_SHOW and not events.MAIL_CLOSED, "the mailbox is watched without an order")
order(true)
quantity = 0
a.Bags()
mail()
quantity = 3
a.Bags()
assert(free(), "the last stack reached the bags after the mailbox closed and was not counted")
order(false)
mail()
assert(free(), "an unanswered order blocks its item after the player checked the mailbox")
-- What is taken while the option is off goes unseen; the next visit settles it.
order(true)
m.config.auction = false
a.Refresh(m)
assert(not next(events))
m.config.auction = true
a.Refresh(m)
button.click()
assert(not free())
mail()
assert(free(), "switching the option off and on lost track of the order")
a.Disable(m)
assert(not next(events) and not shown)
print("Confirmed commodity restocking and stale quote checks passed")
