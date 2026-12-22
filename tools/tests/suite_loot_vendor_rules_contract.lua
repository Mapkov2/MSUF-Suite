local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local module, sold, printed, reported = nil, {}, {}, {}
local frames = Support.EventFrames()
local combat, cursor = false, false
local bagSlots = { [0] = {}, [1] = {}, [2] = {}, [3] = {}, [4] = {}, [5] = {} }

Enum = { BagIndex = { Backpack = 0, ReagentBag = 5 } }
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
local function Item(id, guid, quality, extras)
    local info = { itemID = id, quality = quality, hyperlink = "item-" .. id,
        hasNoValue = false, hasLoot = false, isLocked = false }
    for key, value in pairs(extras or {}) do info[key] = value end
    return { guid = guid, info = info, quest = { isQuestItem = false } }
end
bagSlots[0][1] = Item(100, "sale-one", 1)
bagSlots[0][2] = Item(100, "rare", 3)
bagSlots[0][3] = Item(100, "quest", 1)
bagSlots[0][3].quest = { isQuestItem = true, questID = 900 }
bagSlots[0][4] = Item(200, "gear", 2)
bagSlots[0][5] = Item(100, "box", 1, { hasLoot = true })
bagSlots[0][6] = Item(100, "no-value", 1, { hasNoValue = true })
bagSlots[1][1] = Item(100, "sale-two", 2)
-- GetContainerItemPurchaseInfo by "bag:slot"; refund.all answers every slot.
local refund = {}
local function InRefundWindow(money) return { refundSeconds = 600, money = money, itemCount = 0, currencyCount = 0 } end

C_Container = {
    GetContainerItemPurchaseInfo = function(bag, slot, equipped)
        assert(equipped == false, "bag items ask without the equipped flag")
        return refund[bag .. ":" .. slot] or refund.all
    end,
    GetContainerNumSlots = function(bag) return bag == 0 and 6 or bag == 1 and 1 or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local item = bagSlots[bag][slot]
        return item and item.info or nil
    end,
    GetContainerItemQuestInfo = function(bag, slot)
        local item = bagSlots[bag][slot]
        return item and item.quest or nil
    end,
    UseContainerItem = function(bag, slot) sold[#sold + 1] = { bag, slot } end,
}
C_Item = {
    GetItemGUID = function(location)
        local item = bagSlots[location.bag][location.slot]
        return item and item.guid or nil
    end,
    IsEquippableItem = function(link) return link == "item-200" and true or false end,
}
CursorHasItem = function() return cursor end
local dialogs = Support.StaticPopups()
local function Question() return dialogs.Last("GENERIC_CONFIRMATION") end
GameTooltip_Hide = function() end
GameTooltip = {}
MerchantFrame = { shown = false, selectedTab = 1, GetFrameLevel = function() return 20 end }
function MerchantFrame:IsShown() return self.shown end

local buttonCount = 0
local merchantListeners = {}
local S = { WatchMerchant = function(owner, callback) merchantListeners[owner] = callback end,
    UnwatchMerchant = function(owner) merchantListeners[owner] = nil end,
    Dispatch = Support.Dispatcher(reported),
    Public = function(value) return value ~= "secret" end,
    Finite = function(value) return type(value) == "number" and value == value
        and value > -math.huge and value < math.huge end,
    -- A translation of the counted label, so the label must be one sentence.
    Text = function(value) return value == "Sell marked items (%d)" and "Verkaufen (%d)" or value end,
    BlizzardText = function(_, fallback) return fallback end,
    Install = function(id, instance) assert(id == "lootVendorRules"); module = instance end,
    CreateFrame = function(kind, _, _, template)
        if kind == "Frame" and not template then return frames.Create() end
        buttonCount = buttonCount + 1
        local button = { shown = false }
        function button:SetSize(w, h) self.width, self.height = w, h end
        function button:SetPoint(...) self.point = { ... } end
        function button:SetFrameLevel(value) self.level = value end
        function button:SetText(value) self.text = value end
        function button:SetScript(name, callback) self[name] = callback end
        function button:SetEnabled(value) self.enabled = value end
        function button:Show() self.shown = true end
        function button:Hide() self.shown = false end
        return button
    end,
}
local NS = {
    Safety = { IsForbidden = function() return false end },
    IsCombatLocked = function() return combat end,
    InCombat = function() return combat end,
    Print = function(value) printed[#printed + 1] = value end,
}
Support.QoLStyleFixture(root, S)
dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua").DisabledProtection(root, NS, S)
local context = { events = {} }
function context:Event(name, callback) self.events[name] = callback end
function context:RemoveEvent(name) self.events[name] = nil end

-- SharedItems.lua loads first in the TOC: the shared ID list, bag-item
-- GUID and item-data helpers.
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/SharedItems.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Loot/LootVendorRules.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
module.config = { itemIDs = "100, 200; 100 bad", maxQuality = 2, includeGear = false }
module.context, module.active = context, true
module:Enable()
assert(buttonCount == 0 and context.events.MERCHANT_SHOW and not context.events.BAG_UPDATE_DELAYED,
    "vendor rule helper did work before a merchant opened")

local slotReads, slots = 0, C_Container.GetContainerNumSlots
C_Container.GetContainerNumSlots = function(bag) slotReads = slotReads + 1 return slots(bag) end
local repaint = merchantListeners[module]
for _, order in ipairs({ "paint first", "event first", "event before show" }) do
    MerchantFrame.shown = order ~= "event before show"
    slotReads = 0
    if order == "paint first" then repaint(module) end
    context.events.MERCHANT_SHOW(module, "MERCHANT_SHOW")
    if not MerchantFrame.shown then context.events.BAG_UPDATE_DELAYED(module) end
    MerchantFrame.shown = true
    repaint(module)
    assert(slotReads == 6 and module.button.shown, "expected one opening bag scan with " .. order)
    if order ~= "event before show" then
        MerchantFrame.shown = false
        context.events.MERCHANT_CLOSED(module, "MERCHANT_CLOSED")
    end
end
context.events.BAG_UPDATE_DELAYED(module)
assert(slotReads == 12, "an inventory change skipped the sale preview")
assert(buttonCount == 1 and module.button.shown and module.button.enabled
    and module.button.text == "Verkaufen (2)"
    and context.events.BAG_UPDATE_DELAYED,
    "the merchant button did not preview only eligible non-gear stacks")
-- Inside its refund window Blizzard's click opens the refund dialog
-- (ContainerFrame_GetExtendedPriceString); a direct use would sell it.
refund["1:1"] = InRefundWindow(50)
module:UpdateButton()
assert(module.button.text == "Verkaufen (1)", "a stack inside its refund window was offered for sale")
refund["1:1"] = InRefundWindow(0)
module:UpdateButton()
assert(module.button.text == "Verkaufen (2)", "a purchase with nothing to refund blocked the sale")
refund["1:1"] = nil
module.button.OnClick(module.button)
local question = Question()
assert(question and question.text == "Sell 2 marked item stacks to this merchant?" and #sold == 0
    and question.acceptText == "Sell" and question.cancelText == "Cancel" and question.alert,
    "click sold without an explicit confirmation or previewed the wrong count")

-- Replacing a slot after confirmation is shown must not sell the new item.
bagSlots[0][1] = Item(100, "replacement", 1)
dialogs.Accept(question)
assert(#sold == 1 and sold[1][1] == 1 and sold[1][2] == 1,
    "confirmation sold a changed slot or skipped its still-matching item")
assert(#printed == 1, "sale request was not reported")

-- A tab click fires no event: the merchant watcher hides the button on Buyback and brings it back.
local function Tab(index)
    MerchantFrame.selectedTab = index
    repaint(module)
    return module.button.shown
end
assert(Tab(1), "the first repaint hid the sale button")
assert(not Tab(2), "the sale button stayed on the Buyback tab")
context.events.BAG_UPDATE_DELAYED(module)
assert(Tab(1) and module.button.enabled, "the sale button did not return from the Buyback tab")
slotReads = 0
assert(Tab(1) and slotReads == 0, "a repaint of the same tab scanned the bags")
C_Container.GetContainerNumSlots = slots

combat = true
module:UpdateButton()
assert(not module.button.shown and context.events.PLAYER_REGEN_ENABLED,
    "combat did not hide the sale action")
combat = false
context.events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
assert(module.button.shown and module.button.enabled,
    "merchant action did not return after combat")

module.config.includeGear, module.config.maxQuality = true, 3
module:Refresh()
assert(buttonCount == 1 and module.button.text == "Verkaufen (4)",
    "explicit gear opt-in and quality cap did not update the preview")
module.button.OnClick(module.button)
local first = Question().data
-- A second click asks again in place of the first question.
module.button.OnClick(module.button)
assert(dialogs.Count("GENERIC_CONFIRMATION") == 1 and Question().data ~= first,
    "a second click kept the first question")
local stale = Question().data
MerchantFrame.shown = false
context.events.MERCHANT_CLOSED(module, "MERCHANT_CLOSED")
assert(not Question(), "closing the merchant left the sale question open")
stale.callback()
assert(#sold == 1 and not module.button.shown and not context.events.BAG_UPDATE_DELAYED,
    "closing merchant allowed a stale confirmation to sell")

module.active = false
module:Disable()
assert(not context.events.MERCHANT_SHOW and not context.events.MERCHANT_CLOSED
    and not context.events.BAG_UPDATE_DELAYED and not module.button.shown,
    "disable left merchant handlers or its button")
module.active, MerchantFrame.shown = true, true
module:Enable()
-- A second item window beside the merchant keeps the sale manual.
MailFrame = { IsShown = function() return true end }
module.button.OnClick(module.button)
dialogs.Accept(Question())
assert(#sold == 1, "a sale ran while another item window was open")
MailFrame = nil
module.button.OnClick(module.button)
-- The client refuses a restricted item use with ADDON_ACTION_BLOCKED, not
-- with a Lua error.
C_Container.UseContainerItem = function(bag, slot)
    frames.Fire("ADDON_ACTION_BLOCKED", "MSUF_Suite_QualityOfLife", "UseContainerItem()")
end
dialogs.Accept(Question())
assert(#sold == 1 and #reported == 0 and printed[#printed]
    == "Marked item sale stopped; earlier items may already have been sold.",
    "a blocked merchant item use hid the partial-sale warning")
-- A stack that enters its refund window after the question opened stays unsold.
C_Container.UseContainerItem = function(bag, slot) sold[#sold + 1] = { bag, slot } end
local soldBefore = #sold
module.button.OnClick(module.button)
local late = Question()
assert(late, "the sale question did not open again")
refund.all = InRefundWindow(10)
dialogs.Accept(late)
assert(#sold == soldBefore, "confirmation sold a stack that became refundable")

refund.all = nil
bagSlots[0][1].info.stackCount = 3
bagSlots[1][1].info.stackCount = 1
local matches = { { bag = 0, slot = 1, itemID = 100, count = 3, link = "item-100" } }
assert(module:CanSellMatches(), "open merchant refused the marked search action")
module:SellMatches(matches)
local matching = assert(Question(), "search action skipped its sale confirmation")
assert(matching.text == "Sell 1 marked item stacks to this merchant?",
    "search action included non-matching marked stacks")
bagSlots[0][1].info.stackCount = 2
dialogs.Accept(matching)
assert(#sold == soldBefore, "search sold a stack changed after confirmation")
bagSlots[0][1].info.stackCount = 3
module:SellMatches(matches)
dialogs.Accept(assert(Question()))
assert(#sold == soldBefore + 1 and sold[#sold][1] == 0 and sold[#sold][2] == 1,
    "search action sold outside the selected marked slots")
print("Suite marked vendor rules: preview, revalidation, combat, merchant close passed")
