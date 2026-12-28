local root = assert(arg[1], "repository root required")
local module
local scheduled = {}
local bagSlots = 4
local combat = false
local bag = {
    [1] = { itemID = 100, itemName = "Zed Gem", hyperlink = "gem:100", iconFileID = 10, stackCount = 2 },
    [2] = { itemID = 102, hyperlink = "gear:102", iconFileID = 12, stackCount = 1 },
    [3] = { itemID = 101, itemName = "Amy Gem", hyperlink = "gem:101", iconFileID = 11, stackCount = 1 },
}

local function Widget(parent)
    local w = { parent = parent, shown = true }
    local noOp = function() end
    w.SetSize, w.SetPoint, w.SetAllPoints, w.SetColorTexture = noOp, noOp, noOp, noOp
    w.SetTexture, w.SetWidth, w.SetJustifyH, w.SetWordWrap = noOp, noOp, noOp, noOp
    function w:GetParent() return self.parent end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:IsShown() return self.shown end
    function w:EnableMouse() end
    function w:EnableMouseWheel() end
    function w:SetScript(event, fn) self[event] = fn end
    function w:SetTexCoord(l, r, t, b)
        assert(l == .08 and t == .08 and r == .92 and b == .92, "item and spell icons should crop the stock rim")
    end
    function w:CreateTexture() return Widget(self) end
    function w:CreateFontString()
        local fs = Widget(self)
        function fs:SetFontObject(font) assert(font); self.font = font end
        function fs:SetText(value)
            assert(self.font, "SetText without a font")
            self.text = value
        end
        return fs
    end
    return w
end

CreateFrame = function(_, _, parent) return Widget(parent) end
GameFontNormalSmall, GameFontDisableSmall, GameFontHighlightSmall = {}, {}, {}
Enum = { ItemClass = { Gem = 3 } }
C_Container = {
    GetContainerNumSlots = function(index) return index == 0 and bagSlots or 0 end,
    GetContainerItemInfo = function(index, slot) return index == 0 and bag[slot] or nil end,
}
C_Item = {
    GetItemInfoInstant = function(link)
        return nil, nil, nil, nil, nil, link:find("gem:", 1, true) and 3 or 4
    end,
}
C_Timer = { After = function(_, fn) scheduled[#scheduled + 1] = fn end }
GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    IsOwned = function(self, frame) return self.owner == frame end,
    SetBagItem = function(self, index, slot) self.bag, self.slot = index, slot end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown = false end,
}
-- One translated sentence, so a test sees text built from fragments.
local translations = { ["More gems in your bags (%d)"] = "Weitere Edelsteine (%d)" }
local S = {
    Text = function(value) return translations[value] or value end,
    Public = function(value) return value ~= "secret" end,
    Finite = function(value) return type(value) == "number" and value == value end,
    Install = function(id, instance)
        assert(id == "socketGemSuggestions")
        module = instance
    end,
}
local NS = {
    IsCombatLocked = function() return combat end,
    InCombat = function() return combat end,
    Dispatch = function(callback, ...) return callback(...) end,
}
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local platform = Support.LoadPlatform(root)
NS.Safety, S.PrepareIconTexture = platform.Safety, platform.PrepareIconTexture
Support.QoLSquareShapes(S)
local context = Support.ModuleTimers(root, S, NS)(
    "socketGemSuggestions", nil, { events = {} })
-- As Context:Event: a job registers its event function.
function context:Event(name, fn) self.events[name] = type(fn) == "table" and fn:EventFunction() or fn end
function context:RemoveEvent(name) self.events[name] = nil end

assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/SocketGemSuggestions.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
module.context, module.active = context, true
S.instances.socketGemSuggestions = module
module:Enable()
assert(not module.panel, "socket panel was created outside the native UI")

ItemSocketingFrame = Widget()
ItemSocketingFrame:Hide()
context.events.SOCKET_INFO_UPDATE(module, "SOCKET_INFO_UPDATE")
ItemSocketingFrame:Show() -- Blizzard shows its native window during the event.
scheduled[1]()
assert(module.panel and module.panel:IsShown(), "native socket opening did not show gems")
assert(module.panel.rows[1].name.text == "Amy Gem", "gems were not sorted by name")
assert(module.panel.rows[2].name.text == "Zed Gem"
    and module.panel.rows[2].count.text == "2", "stack count was not shown")
assert(not module.panel.rows[3]:IsShown(), "non-gems were displayed")
module.panel.rows[1].OnEnter(module.panel.rows[1]) -- Native bag tooltip remains available.
assert(GameTooltip.bag == 0 and GameTooltip.slot == 3)
module.panel.rows[2].OnLeave(module.panel.rows[2])
assert(GameTooltip.shown, "leaving another gem row hid this row's tooltip")
GameTooltip.IsForbidden = function() return true end
module.panel.rows[1].OnHide(module.panel.rows[1])
assert(GameTooltip.shown, "hiding a gem row touched a forbidden tooltip")
GameTooltip.IsForbidden = nil
module.panel.rows[1].OnLeave(module.panel.rows[1])
assert(not GameTooltip.shown, "leaving a gem row kept its tooltip")

bag[3] = { itemID = 101, hyperlink = "secret", iconFileID = 11, stackCount = 1 }
context.events.BAG_UPDATE_DELAYED(module, "BAG_UPDATE_DELAYED")
assert(module.panel.rows[1].name.text == "Zed Gem"
    and not module.panel.rows[2]:IsShown(), "secret item was read or displayed")

for slot = 5, 11 do
    bag[slot] = { itemID = 200 + slot, itemName = "Gem " .. slot,
        hyperlink = "gem:" .. slot, iconFileID = 20 + slot, stackCount = 1 }
end
bagSlots = 11
context.events.BAG_UPDATE_DELAYED(module, "BAG_UPDATE_DELAYED")
assert(module.panel.more:IsShown() and module.panel.more.text:find("(2)", 1, true),
    "additional carried gems were silently truncated")
assert(module.panel.more.text == "Weitere Edelsteine (2)", "the extra gem hint is not one translatable sentence")

combat = true
context.events.BAG_UPDATE_DELAYED(module, "BAG_UPDATE_DELAYED")
assert(not module.panel:IsShown() and context.events.PLAYER_REGEN_ENABLED,
    "combat did not defer its optional panel")
combat = false
context.events.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
assert(module.panel:IsShown() and not context.events.PLAYER_REGEN_ENABLED,
    "panel did not resume after combat")

local proposed, pickup, menu = 0, nil, {}
function GetCursorInfo() if pickup then return "item", pickup end end
function CursorHasItem() return pickup ~= nil end
function S.PublicText(text) return S.Public(text) and text end
function S.ContextMenu(_, fill) fill(nil, menu) end
function menu:CreateTitle() end
function menu:CreateButton(label, fn) self[#self + 1] = fn end
function C_Container.PickupContainerItem(_, slot) pickup = bag[slot].itemID end
C_ItemSocketInfo = {
    GetNumSockets = function() return 2 end,
    GetExistingSocketLink = function() end,
    GetNewSocketLink = function() end,
    ClickSocketButton = function(i) proposed, pickup = i, nil end,
}
local first = module.panel.rows[1]
first.OnClick(first)
assert(#menu == 2 and proposed == 0)
local old = bag[first.gem.slot]
bag[first.gem.slot] = bag[2]
menu[2]()
assert(proposed == 0 and not pickup, "must reject a swapped item")
bag[first.gem.slot] = old
menu[2]()
assert(proposed == 2 and not pickup, "must propose the selected socket")
first:OnEnter()
local slot = first.gem.slot
assert(GameTooltip.shown and GameTooltip.slot == slot)
module.panel:OnMouseWheel(1)
context.events.BAG_UPDATE_DELAYED(module, "BAG_UPDATE_DELAYED")
assert(first.gem.slot == slot and GameTooltip.shown, "unchanged gem lost its tooltip")
module.panel:OnMouseWheel(-1)
assert(module.panel.offset == 1 and first.gem.slot ~= slot, "extra gems must be reachable")
assert(not GameTooltip.shown, "scrolling kept the previous gem tooltip")

first:OnEnter()
assert(GameTooltip.shown and GameTooltip.slot == first.gem.slot)
bag[4] = { itemID = 204, itemName = "Amber", hyperlink = "gem:4", iconFileID = 24, stackCount = 1 }
context.events.BAG_UPDATE_DELAYED(module, "BAG_UPDATE_DELAYED")
assert(first.gem.slot == slot and not GameTooltip.shown, "bag reorder kept the previous gem tooltip")
first:OnEnter()
bag[3], bag[slot] = bag[slot], nil
context.events.BAG_UPDATE_DELAYED(module, "BAG_UPDATE_DELAYED")
assert(first.gem.slot == 3 and not GameTooltip.shown, "moving the same gem kept the previous slot tooltip")
first:OnEnter()
bag[3].itemID = 301
context.events.BAG_UPDATE_DELAYED(module, "BAG_UPDATE_DELAYED")
assert(first.gem.id == 301 and not GameTooltip.shown, "replacing a gem kept the old tooltip")
first:OnEnter()
GameTooltip:SetOwner(ItemSocketingFrame)
module.panel:OnMouseWheel(1)
assert(GameTooltip.shown and GameTooltip:IsOwned(ItemSocketingFrame), "scrolling hid a foreign tooltip")
context.events.SOCKET_INFO_CLOSE(module)
assert(not context.events.BAG_UPDATE_DELAYED and not module.panel:IsShown())
module:Disable()
module.active = false
assert(not module.panel:IsShown() and not context.events.SOCKET_INFO_UPDATE
    and not context.events.BAG_UPDATE_DELAYED and not context.events.PLAYER_REGEN_ENABLED,
    "disable left UI or events active")
module.active = true
module:Enable()
assert(module.panel:IsShown() and context.events.SOCKET_INFO_UPDATE,
    "enable did not restore the panel")
context.events.SOCKET_INFO_UPDATE(module, "SOCKET_INFO_UPDATE")
local deferred = scheduled[#scheduled]
module:Disable()
module.active = false
deferred()
assert(not module.panel:IsShown(), "a pending socket event revived disabled UI")
print("suite_socket_gem_suggestions_contract: ok")
