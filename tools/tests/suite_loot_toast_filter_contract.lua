local root = assert(arg[1], "repository root required")
local module, frames, shows = nil, {}, 0
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local combat = false

local function Widget(parent)
    local widget = { parent = parent, shown = true }
    local noOp = function() end
    function widget:SetSize(w, h) self.width, self.height = w, h end
    widget.SetPoint, widget.SetAllPoints = noOp, noOp
    widget.SetColorTexture, widget.SetWidth, widget.SetJustifyH = noOp, noOp, noOp
    widget.SetWordWrap, widget.EnableMouse, widget.SetTexture = noOp, noOp, noOp
    widget.SetTextColor, widget.SetScale, widget.ClearAllPoints = noOp, noOp, noOp
    widget.CreateAnimationGroup = Support.AlphaGroup
    function widget:GetAlpha() return self.alpha or 1 end
    function widget:SetAlpha(value) self.alpha = value end
    function widget:Show() self.shown = true; shows = shows + 1 end
    function widget:Hide() self.shown = false end
    function widget:SetShown(value) self.shown = value end
    function widget:IsShown() return self.shown end
    function widget:SetScript(name, fn) self[name] = fn end
    function widget:SetTexCoord(l, r, t, b)
        assert(l == .08 and t == .08 and r == .92 and b == .92, "item and spell icons should crop the stock rim")
    end
    function widget:CreateTexture() return Widget(self) end
    function widget:CreateFontString()
        local fs = Widget(self)
        function fs:SetPoint(_, _, _, _, y) self.y = y end
        function fs:SetFontObject(font) assert(font); self.font = font end
        function fs:SetText(text)
            assert(self.font, "SetText without a font")
            self.text = text
        end
        return fs
    end
    return widget
end

UIParent = Widget()
-- The toasts hang on the host the notices stack on; only they count as frames.
CreateFrame = function(_, _, parent)
    local frame = Widget(parent)
    if parent ~= UIParent then frames[#frames + 1] = frame end
    return frame
end
GameFontHighlightSmall, GameFontNormalSmall = {}, {}
GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    IsOwned = function(self, frame) return self.owner == frame end,
    SetHyperlink = function(_, link) assert(link == "item:100") end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown = false end,
}
local clock = Support.Clock()
local items = {
    [100] = { "Epic item", 4, 1000 },
    [101] = { "Rare item", 3, 1001 },
    [102] = { "Mount item", 4, 1002 },
    [103] = { "Pet item", 4, 1003 },
}
C_MountJournal = { GetMountFromItem = function(itemID)
    if itemID == 102 then return 77 end
end }
C_PetJournal = { GetPetInfoByItemID = function(itemID)
    if itemID == 103 then return "Pet species" end
end }
C_Item = {
    GetItemInfoInstant = function(link)
        local itemID = tonumber(link:match("item:(%d+)"))
        return itemID, nil, nil, nil, nil, itemID == 103 and 17 or 15
    end,
    GetItemInfo = function(link)
        local item = items[tonumber(link:match("item:(%d+)"))]
        if item then return item[1], link, item[2], nil, nil, nil, nil, nil, nil, item[3] end
    end,
}
local S = {
    CreateFrame = CreateFrame,
    GlobalFontPath = function() return "font" end,
    SetFont = function(label, _, size) label.size = size end,
    Public = function(value) return value ~= "secret" end,
    PublicText = function(value)
        return value ~= "secret" and type(value) == "string" and value ~= "" and value or nil
    end,
    Finite = function(value) return type(value) == "number" and value == value end,
    Install = function(id, instance) assert(id == "lootToastFilter"); module = instance end,
}
local NS = {
    Client = { isForever = false },
    Safety = dofile(root .. "/tools/fixtures/core_public_values.lua").Safety,
    IsCombatLocked = function() return combat end,
    Dispatch = function(callback, ...) return callback(...) end,
}
local reduced = false
NS.HostBridge = { MenuReducedMotion = function() return reduced end }
assert(loadfile(root .. "/MSUF_Suite/Core/HUDVisibility.lua"))("MSUF_Suite", NS)
local context = Support.ModuleTimers(root, S, NS)("lootToastFilter", nil, { events = {} })
function context:Event(name, callback) self.events[name] = callback end
function context:RemoveEvent(name) self.events[name] = nil end

assert(loadfile(root .. "/tools/tests/suite_test_support.lua"))().QoLStyleFixture(root, S)
-- SharedItems.lua loads first in the TOC: the shared ID list, bag-item
-- GUID and item-data helpers.
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/SharedItems.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Loot/LootToastFilter.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
module.context, module.active = context, true
S.instances.lootToastFilter = module
module.config = { minQuality = 4, itemIDs = "", scale = 100, point = 3, x = -24, y = -162 }
module:Enable()
local function Toast(kind, link, quantity, personal)
    context.events.SHOW_LOOT_TOAST(module, "SHOW_LOOT_TOAST", kind, link, quantity,
        0, 0, personal)
end
Toast("item", "item:101", 1, true)
Toast("item", "item:100", 1, false)
Toast("currency", "item:100", 1, true)
Toast("item", "secret", 1, true)
assert(#frames == 0, "filter displayed other-player, non-item, low-quality or secret data")

-- Blizzard's own loot toasts show in combat; so does this notice.
combat = true
Toast("item", "item:100", 2, true)
combat = false
assert(#frames == 1 and frames[1]:IsShown() and frames[1].name.text == "Epic item"
    and frames[1].count.text == "x2", "personal epic toast was not rendered in combat")
frames[1].OnEnter(frames[1])
assert(GameTooltip.shown and GameTooltip.owner == frames[1], "the toast did not show its item")
GameTooltip.owner = "another frame"
frames[1].OnLeave(frames[1])
assert(GameTooltip.shown, "leaving the toast hid a tooltip another frame owns")
GameTooltip.owner = frames[1]
frames[1].OnHide(frames[1])
assert(not GameTooltip.shown, "hidden toast kept tooltip")
frames[1].OnEnter(frames[1])
frames[1].OnLeave(frames[1])
assert(not GameTooltip.shown, "leaving the toast kept its tooltip")
clock.Advance(3)
Toast("item", "item:100", 1, true)
Toast("item", "item:100", 1, true)
Toast("item", "item:100", 1, true)
assert(#frames == 1 and frames[1].count.text == "x5", "repeated drops did not reuse one toast")
clock.Advance(2.5)
assert(frames[1]:IsShown(), "the original timeout hid a merged toast")
clock.Advance(2.6)
assert(not frames[1]:IsShown() and not frames[1].link, "a toast outlived its five seconds")

Toast("item", "item:100:1", 1, true)
Toast("item", "item:100:2", 1, true)
Toast("item", "item:100:3", 1, true)
Toast("item", "item:100:4", 1, true)
assert(#frames == 3 and frames[1].link == "item:100:3" and frames[2].link == "item:100:4",
    "different item variants were merged or escaped the pool limit")

module.config.itemIDs = "101"
module.config.minQuality = 3
module:Refresh()
Toast("item", "item:100", 1, true)
assert(frames[1].name.text == "Epic item", "item ID allowlist did not filter")
Toast("item", "item:101", 1, true)
assert(frames[3].name.text == "Rare item", "allowed item ID was hidden")

module.config.itemIDs, module.config.minQuality = "", 4
module.config.kindFilter = 2
module:Refresh()
local before = shows
Toast("item", "item:100", 1, true)
assert(shows == before, "mount-only filter showed a normal item")
Toast("item", "item:102", 1, true)
assert(shows == before + 1, "mount-only filter missed a mount item")
module.config.kindFilter = 3
module:Refresh()
before = shows
Toast("item", "item:102", 1, true)
assert(shows == before, "pet-only filter showed a mount item")
Toast("item", "item:103", 1, true)
assert(shows == before + 1, "pet-only filter missed a pet item")
module.config.kindFilter = 4
module:Refresh()
before = shows
Toast("item", "item:100", 1, true)
Toast("item", "item:103", 1, true)
assert(shows == before + 1, "mount-or-pet filter did not restrict ordinary items")

module.config.kindFilter = 1
module:Refresh()
-- A first-seen item has no data yet (GetItemInfo returns nothing): its toast
-- waits for GET_ITEM_INFO_RECEIVED of that item and is shown then.
local waitShows = shows
Toast("item", "item:104", 1, true)
Toast("item", "item:104", 2, true)
assert(shows == waitShows and context.events.GET_ITEM_INFO_RECEIVED,
    "a loot toast for an uncached item was dropped instead of waiting for its data")
context.events.GET_ITEM_INFO_RECEIVED(module, "GET_ITEM_INFO_RECEIVED", 999, true)
assert(shows == waitShows, "another item's data showed the waiting toast")
items[104] = { "New mount item", 4, 1004 }
context.events.GET_ITEM_INFO_RECEIVED(module, "GET_ITEM_INFO_RECEIVED", 104, true)
local arrivedToast
for _, frame in ipairs(frames) do
    if frame:IsShown() and frame.name.text == "New mount item" then arrivedToast = frame end
end
assert(shows == waitShows + 1 and arrivedToast and arrivedToast.count.text == "x3"
    and not context.events.GET_ITEM_INFO_RECEIVED, "the waiting drops did not merge when item data arrived")
Toast("item", "item:105", 1, true)
assert(context.events.GET_ITEM_INFO_RECEIVED, "the second uncached item did not wait")

module:Disable()
module.active = false
assert(not context.events.SHOW_LOOT_TOAST and not context.events.GET_ITEM_INFO_RECEIVED and not frames[1]:IsShown()
    and not frames[2]:IsShown() and not frames[3]:IsShown(),
    "disable left toasts or events active")
frames[2].shown = true
clock.Advance(6)
assert(frames[2]:IsShown(), "a cancelled toast timeout still ran after disable")
frames[2].shown = false
NS.Client.isForever = true
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "%2$d times: %1$s."
module.active = true
module:Enable()
assert(context.events.CHAT_MSG_LOOT and not context.events.SHOW_LOOT_TOAST,
    "Forever did not use its personal loot chat source exclusively")
local function Chat(message)
    context.events.CHAT_MSG_LOOT(module, "CHAT_MSG_LOOT", message)
end
local link = "|cff9f50ff|Hitem:100|h[Epic item]|h|r"
local before = shows
Chat("secret")
Chat("Another player receives loot: " .. link .. ".")
Chat("You receive loot: |Hcurrency:12|h[Currency]|h.")
assert(shows == before, "Forever showed secret data, currency or someone else's loot")
Chat("You receive loot: " .. link .. ".")
Chat("3 times: " .. link .. ".")
local item
for _, frame in ipairs(frames) do if frame.link == link then item = frame end end
assert(shows == before + 1 and item and item.count.text == "x4",
    "Forever drops and localized stacked count did not merge")
module:Disable()
assert(not context.events.CHAT_MSG_LOOT, "Forever left its loot listener active")

NS.Client.isForever = false
local carried, sounds = 18, 0
C_Item.GetItemCount = function(id) assert(id == 101); return carried end
S.Text = function(value) return value end
SOUNDKIT = { UI_WORLDQUEST_COMPLETE = 12 }
PlaySound = function(sound) assert(sound == 12); sounds = sounds + 1 end
module.config.itemGoals, module.config.goalSound = "bad, 101:20", true
module:Enable()
link = "|Hitem:101|h[Rare item]|h"
Toast("item", link, 2, true)
Chat("2 times: " .. link .. ".")
assert(context.events.BAG_UPDATE_DELAYED and sounds == 0)
carried = 20
context.events.BAG_UPDATE_DELAYED(module, "BAG_UPDATE_DELAYED")
for _, frame in ipairs(frames) do if frame.link == link then item = frame end end
assert(item and item.count.text == "20 / 20" and item.quantity == 2 and sounds == 1)
assert(not context.events.BAG_UPDATE_DELAYED)
module:Disable()
module.config.itemGoals = ""
module.config.fadeIn, module.config.fadeOut, module.config.displaySeconds = .25, .6, 4
module:Enable()
Toast("item", "item:100", 1, true)
item = frames[module.nextIndex]
local fade = assert(item.suiteActivityFade)
assert(fade.opacity.from == 0 and fade.opacity.to == 1 and fade.opacity.duration == .25)
Toast("item", "item:100", 1, true)
assert(fade.plays == 1 and item.quantity == 2)
fade:Finish()
clock.Advance(4.1)
assert(fade.opacity.to == 0 and fade.opacity.duration == .6 and item:IsShown())
Toast("item", "item:100", 1, true)
assert(fade.opacity.from == .5 and fade.opacity.to == 1 and item.quantity == 3)
fade:Finish()
clock.Advance(4.1)
fade:Finish()
assert(not item:IsShown() and not item.link)
reduced = true
Toast("item", "item:100", 1, true)
item = frames[module.nextIndex]
assert(item.alpha == 1 and item:IsShown() and not item.suiteActivityFade)
clock.Advance(4.1)
assert(not item:IsShown())
reduced = false
Toast("item", "item:100", 1, true)
item = frames[module.nextIndex]
module:Disable()
assert(not item.suiteActivityFade:IsPlaying() and not item:IsShown() and not item.link)
-- Stay inside the original hitbox while raising small preset labels.
local sample = Widget()
local item = { id = 100, kind = "loot", quality = 4, name = "Item", icon = 1, quantity = 2 }
local config = { scale = 50, minQuality = 1, itemIDs = "", look = 7, kindFilter = 1 }
local stack = S.DrawLootToastFilterPreview(sample, config, item, true)
assert(stack.height == 154, "screen sample centered one notification instead of the full stack")
local toast = S.DrawLootToastFilterPreview(sample, config, item).toast
assert(stack.height == 48, "options canvas retained the in-layout stack height")
assert(toast.name.size == 18 and toast.count.size == 16 and toast.name.y == 9)
config.scale, item.quantity = 100, 1
S.DrawLootToastFilterPreview(sample, config, item)
assert(toast.name.size == 13 and toast.name.y == 0 and toast.count.text == "")
config.itemGoals = "100:5"
S.DrawLootToastFilterPreview(sample, config, item)
assert(toast.name.y > 0 and toast.count.text == "1 / 5")
print("suite_loot_toast_filter_contract: ok")
