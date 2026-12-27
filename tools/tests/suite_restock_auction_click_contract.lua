-- Restocking at the auction house as the player clicks it: the real window, planner, dialogs and restricted-call watch.
-- The client takes C_AuctionHouse.StartCommoditiesPurchase (AuctionHouseDocumentation.lua HasRestrictions) only while a
-- click of the player is handled and refuses it elsewhere with ADDON_ACTION_BLOCKED. Search rows and quotes arrive as
-- events, after the click.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Fixture = dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua")
local FLASK, HERB, UNIT = 11, 12, 12000
local READY = "Buy 3 × Item 11 for 36000?"

local function New(forever)
    local E = Fixture.New(root, forever)
    local S, NS = E.S, E.NS
    local T = { E = E, rows = {}, searched = {}, quotes = {}, purchases = {}, refused = 0, quoteLeft = 0, reported = {}, prints = {} }
    local frames, dialogs = Support.EventFrames(), Support.StaticPopups()
    local native = { CreateFrame = frames.Create, Dispatch = Support.Dispatcher(T.reported), GamepadUI = function() return false end }
    Support.QoLStyleFixture(root, native)
    for _, name in ipairs({ "QoLRestrictedCall", "Confirm", "HideQuestion", "AskText" }) do S[name] = assert(native[name], name) end
    S.Print = function(text) T.prints[#T.prints + 1] = text end
    S.MoneyText, S.PublicField = tostring, function(owner, key)
        if S.Public(owner) and type(owner) == "table" and S.Public(owner[key]) then return owner[key] end
    end
    NS.Safety = { CanAccessFrame = function(frame) return type(frame) == "table" end, IsForbidden = function() return false end }
    local store = {}
    NS.CharacterData = function(key) store[key] = store[key] or {} return store[key] end
    S.InventoryArchive.Supply = function() end
    ACCEPT, CANCEL = "Accept", "Cancel"
    T.money, T.have = 1000000, { [FLASK] = 1, [HERB] = 0 }
    GetMoney = function() return T.money end
    C_Item.GetItemCount = function(id) return T.have[id] end
    AuctionHouseFrame = S.CreateFrame("Frame")
    AuctionHouseFrame:Hide()
    AuctionHouseFrame.BuyDialog = S.CreateFrame("Frame")
    AuctionHouseFrame.BuyDialog:Hide()
    C_AuctionHouse = {
        IsThrottledMessageSystemReady = function() return not T.throttled end,
        GetQuoteDurationRemaining = function() return T.quoteLeft end,
        MakeItemKey = function(id) return { itemID = id } end,
        SendSearchQuery = function(key) T.searched[#T.searched + 1] = key.itemID end,
        GetNumCommoditySearchResults = function(id) return T.rows[id] and #T.rows[id] or 0 end,
        GetCommoditySearchResultInfo = function(id, i) return T.rows[id][i] end,
        StartCommoditiesPurchase = function(id, quantity)
            if not E.hardware then
                T.refused = T.refused + 1
                frames.Fire("ADDON_ACTION_BLOCKED", "MSUF_Suite_QualityOfLife", "C_AuctionHouse.StartCommoditiesPurchase()")
                return
            end
            T.quotes[#T.quotes + 1], T.quoteLeft = id .. "x" .. quantity, 9
        end,
        CancelCommoditiesPurchase = function() T.quoteLeft = 0 end,
        ConfirmCommoditiesPurchase = function(id, quantity)
            assert(E.hardware, "gold spent without the player's click")
            T.purchases[#T.purchases + 1], T.quoteLeft = id .. "x" .. quantity, 0
        end,
    }
    -- The fixture loaded the feature before this client was complete.
    S.instances = {}
    E:Load("MSUF_Suite_QualityOfLife/RestockAuction.lua")
    E:Load("MSUF_Suite_QualityOfLife/RestockPlanner.lua")
    T.planner = E:Start("restockPlanner", { targets = FLASK .. "=4\n" .. HERB .. "=2", auction = true, merchantPreview = false })
    local open = S.ToolListWindow.Open
    S.ToolListWindow.Open = function(owner, ...)
        T.owner, T.window = owner, open(owner, ...)
        return T.window
    end
    function T.Button(label)
        for _, button in ipairs(T.window.actions) do
            if button:IsShown() and button:GetText() == label then return button end
        end
    end
    function T.Click(label)
        local button = assert(T.Button(label), "no button: " .. label)
        assert(button.enabled, "not clickable: " .. label)
        button:Click()
    end
    function T.Can(label)
        local button = T.Button(label)
        return button ~= nil and button.enabled and true or false
    end
    function T.Status() return T.window.status:GetText() end
    function T.Select(id)
        for _, button in ipairs(T.window.buttons) do
            if button:IsShown() and button.text:GetText():find("Item " .. id, 1, true) then button:Click() return end
        end
        error("no row for " .. id)
    end
    function T.Question() return dialogs.Last("GENERIC_CONFIRMATION") end
    function T.Accept(dialog)
        E.hardware = true
        dialogs.Accept(dialog)
        E.hardware = false
    end
    function T.Limit(gold)
        T.Click("Set price limit")
        local dialog = dialogs.Last("GENERIC_INPUT_BOX")
        dialog:GetEditBox():SetText(gold)
        T.Accept(dialog)
    end
    function T.Emit(event, ...) E:Emit(T.planner, event, ...) end
    function T.Listening() return T.planner.context.events.COMMODITY_SEARCH_RESULTS_UPDATED ~= nil end
    -- The answer to a search: rows of { unit price, quantity, of these the player's own }, cheapest first.
    function T.Answer(id, ...)
        local rows = {}
        for i, row in ipairs({ ... }) do rows[i] = { itemID = id, unitPrice = row[1], quantity = row[2], numOwnerItems = row[3] or 0 } end
        T.rows[id] = rows
        T.Emit("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    end
    function T.OpenList()
        AuctionHouseFrame:Show()
        T.Emit("AUCTION_HOUSE_SHOW")
        E:Flush()
        for _, frame in ipairs(E.frames) do
            if frame.parent == AuctionHouseFrame and frame:GetText() == "Stock targets" then frame:Click() end
        end
        assert(T.owner, "the auction house button did not open the list")
        T.Select(FLASK)
    end
    -- Up to the priced order: limit set, price checked, rows received.
    function T.Priced()
        if not T.owner then T.OpenList() end
        if not T.Can("Check price") then T.Limit("1.3") end
        T.Click("Check price")
        T.Answer(FLASK, { UNIT, 50 })
        return T
    end
    return T
end

local function Quiet(T) return #T.quotes == 0 and #T.purchases == 0 and T.refused == 0 end
local function Idle(T) return not T.Listening() and not next(T.E.timers) and T.Status() == "" and not T.Can("Buy") end

-- Changing the auction setting keeps the current stock list and its selection.
do
    local t = New(false)
    t.planner:Open()
    t.window.search:SetText("Item " .. HERB)
    t.Select(HERB)
    assert(t.Can("Auction house"))
    for _, enabled in ipairs({ false, true }) do
        assert(t.E.S.Set("restockPlanner", "auction", enabled))
        assert(t.Can("Auction house") == enabled, "auction action did not follow the setting")
        t.Click("Refresh")
        t.Emit("BAG_UPDATE_DELAYED")
        assert((t.Button("Auction house") ~= nil) == enabled, "wrong auction action visibility after redraw")
        assert(t.window.search:GetText() == "Item " .. HERB and t.window:Selected().itemID == HERB, "stock list reset")
    end
    AuctionHouseFrame:Show()
    t.Click("Auction house")
    assert(t.Button("Back") and not t.Button("Refresh"))
    assert(t.E.S.Set("restockPlanner", "auction", false))
    assert(not t.window:IsShown() and Quiet(t), "disabling auctions left the auction view open")
end

-- The whole order: check, buy, confirm.
local T = New(false)
T.OpenList()
assert(not T.Can("Check price") and not T.Can("Buy"), "an item without a price limit can be ordered")
T.Limit("1.3")
T.Click("Check price")
assert(#T.searched == 1 and T.Status() == "Waiting for auction house confirmation" and not T.Can("Buy"), "the price check did not start")
T.Answer(HERB, { 1, 50 })
assert(not T.Can("Buy"), "the rows of another item priced the order")
T.Answer(FLASK, { UNIT, 50 })
assert(T.refused == 0, "the search answer asked for the quote outside a click and the client blocked it")
assert(#T.quotes == 0 and not T.Question(), "the search answer alone ordered something")
assert(T.Status() == READY and T.Can("Buy") and not T.Can("Check price"), "the checked price cannot be bought: " .. T.Status())
assert(not next(T.E.timers), "a price that waits for the player still runs into the request timeout")
T.Click("Buy")
assert(table.concat(T.quotes, ",") == "11x3" and T.refused == 0, "Buy did not ask for the quote")
assert(#T.purchases == 0 and not T.Question() and not T.Can("Buy") and next(T.E.timers), "Buy must wait for the quote")
T.Emit("COMMODITY_PRICE_UPDATED", UNIT, 3 * UNIT)
assert(T.Question() and T.Question().text == READY and #T.purchases == 0, "the quote was not put to the player")
T.Accept(T.Question())
assert(table.concat(T.purchases, ",") == "11x3", "the confirmed order was not bought")
T.Emit("COMMODITY_PURCHASE_SUCCEEDED")
assert(Idle(T) and T.prints[#T.prints] == "Purchase complete. Collect your items from the mailbox.", "the order did not finish")
assert(#T.prints == 1 and #T.reported == 0, "the order reported a problem")

local function Asked()
    local t = New(false).Priced()
    t.Click("Buy")
    t.Emit("COMMODITY_PRICE_UPDATED", UNIT, 3 * UNIT)
    assert(t.Question() and t.quoteLeft > 0, "no open quote")
    return t
end

-- The price on show follows the rows; Buy takes only the price the player read.
T = New(false).Priced()
T.Answer(FLASK, { UNIT, 2 }, { UNIT + 500, 50 })
assert(T.Status() == "Buy 3 × Item 11 for 36500?" and T.Can("Buy"), "new rows kept the old price: " .. T.Status())
T.rows[FLASK][2].unitPrice = UNIT + 900
T.Click("Buy")
assert(Quiet(T) and Idle(T) and T.Can("Check price"), "Buy ordered at a price the player has not seen")
assert(T.prints[1] == "Order changed or expired. Request a new price.", "the changed price was not explained")
T = New(false).Priced()
T.Answer(FLASK, { UNIT + 5000, 50 })
assert(Quiet(T) and Idle(T) and T.prints[1] == "Not enough stock within your price limit or not enough gold.",
    "rows above the limit kept the offer")
T = New(false).Priced()
T.money = 5
T.Click("Buy")
assert(Quiet(T) and Idle(T) and #T.prints == 1, "Buy asked for a quote the player cannot pay")
T = New(false).Priced()
AuctionHouseFrame.BuyDialog:Show()
T.Click("Buy")
assert(Quiet(T) and Idle(T), "Buy asked for a quote over an order in Blizzard's own dialog")
-- The auction house never sells the player his own listings (AuctionHouseUtil.AggregateSearchResultsByQuantity).
T = New(false).Priced()
T.Answer(FLASK, { UNIT - 1000, 5, 5 }, { UNIT, 50 })
assert(T.Status() == READY, "the player's own listing was priced in: " .. T.Status())
T.Click("Buy")
T.Emit("COMMODITY_PRICE_UPDATED", UNIT, 3 * UNIT)
assert(T.Question() and T.Question().text == READY, "the auction house's own total was refused")
T = New(false).Priced()
T.Answer(FLASK, { UNIT - 1000, 5, 4 }, { UNIT, 50 })
assert(T.Status() == "Buy 3 × Item 11 for 35000?", "a shared row was not split: " .. T.Status())
T.Answer(FLASK, { UNIT - 1000, 5, 5 })
assert(Quiet(T) and Idle(T) and T.prints[1] == "Not enough stock within your price limit or not enough gold.",
    "the player's own listing passed as stock")

-- A busy auction house takes no quote; the price stays for the next click.
T = New(false).Priced()
for _, busy in ipairs({ { throttled = true, quoteLeft = 0 }, { throttled = false, quoteLeft = 5 } }) do
    T.throttled, T.quoteLeft = busy.throttled, busy.quoteLeft
    T.Click("Buy")
    assert(Quiet(T) and T.Status() == READY and T.prints[#T.prints] == "Auction house busy. Try again shortly.",
        "a busy auction house was asked for a quote or cost the player the price")
end
T.throttled, T.quoteLeft = false, 0
T.Click("Buy")
assert(#T.quotes == 1 and T.refused == 0, "the price did not survive the busy auction house")

-- A priced order holds nothing up: another item can be checked and the limit changed.
T = New(false).Priced()
T.Select(HERB)
assert(not T.Can("Buy") and T.Status() == READY, "Buy acts on an item that is not selected")
T.Limit("2")
assert(T.Status() == READY, "the limit of another item dropped the offer")
T.Click("Check price")
assert(T.searched[2] == HERB and T.Status() == "Waiting for auction house confirmation", "the second item was not checked")
T.Answer(FLASK, { UNIT, 50 })
assert(not T.Can("Buy"), "the first item's rows priced the second")
T.Answer(HERB, { 100, 50 })
T.Click("Buy")
assert(table.concat(T.quotes, ",") == "12x2" and T.refused == 0, "the second item was not quoted")
T = New(false).Priced()
T.Limit("1.25")
assert(Quiet(T) and Idle(T) and T.Can("Check price"), "a new limit kept the price checked under the old one")

-- Whatever ends an order ends the offer too, without a quote to take back and without a word.
local ends = {
    combat = function(t) t.E.combat = true t.Emit("PLAYER_REGEN_DISABLED") end,
    targets = function(t) t.E.S.Set("restockPlanner", "targets", FLASK .. "=9") end,
    bags = function(t) t.have[FLASK] = 4 t.Emit("BAG_UPDATE_DELAYED") end,
    window = function(t) t.window:Hide() end,
    house = function(t) t.Emit("AUCTION_HOUSE_CLOSED") end,
    disabled = function(t) t.planner.active = false t.planner:Disable() end,
}
for name, finish in pairs(ends) do
    T = New(false).Priced()
    finish(T)
    assert(not T.Listening() and not next(T.E.timers) and Quiet(T) and #T.prints == 0, name .. " left the offer behind")
end
-- An open quote is taken back on every way out, or the next price check meets a busy auction house.
ends.targets, ends.bags = nil, nil
ends.back = function(t) t.Click("Back") end
ends.house = function(t)
    AuctionHouseFrame:Hide()
    t.Emit("AUCTION_HOUSE_CLOSED")
end
for name, finish in pairs(ends) do
    T = Asked()
    finish(T)
    assert(T.quoteLeft == 0 and not T.Question() and #T.purchases == 0, name .. " left the quote open")
end
T = Asked()
AuctionHouseFrame.BuyDialog:Show()
T.window:Hide()
assert(T.quoteLeft > 0, "the quote of Blizzard's own dialog was taken back")
-- A quote someone else asked for is not this order's.
T = New(false).Priced()
T.Emit("COMMODITY_PRICE_UPDATED", UNIT, 3 * UNIT)
assert(not T.Question() and Idle(T) and Quiet(T), "a foreign quote was taken for the order's own")

-- WoW Forever has no such auction house: neither the button nor the action exists.
T = New(true)
assert(not next(T.E.timers) and not T.planner.context.events.AUCTION_HOUSE_SHOW, "Forever watches the auction house")
T.planner:Open()
assert(T.Button("Refresh") and not T.Button("Auction house"), "Forever offers the auction house")
print("suite_restock_auction_click_contract: OK")
