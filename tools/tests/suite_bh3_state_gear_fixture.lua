BH3("S08-A1",function()
-- Probe: does the "Inline gear" toggle (characterDetails.inlineGear) change the
-- Character window's inline gear annotations? Loads the real GearAnnotations.lua
-- and the real Database.lua normalization rule that forces a view.
local root = arg[1] .. "/"

local NS
local function Mock(name)
    local m = { _name = name, _shown = true, _click = name == "Button", _motion = name == "Button" }
    return setmetatable(m, { __index = function(t, k)
        if k == "Show" then return function(self) self._shown = true end end
        if k == "Hide" then return function(self) self._shown = false end end
        if k == "SetShown" then return function(self, v) self._shown = v and true or false end end
        if k == "IsShown" or k == "IsVisible" then return function(self) return self._shown end end
        if k == "SetMouseClickEnabled" then return function(self, v) self._click = v end end
        if k == "SetMouseMotionEnabled" then return function(self, v) self._motion = v end end
        if k == "EnableMouse" then return function(self, v) self._click, self._motion = v, v end end
        if k == "SetPropagateMouseClicks" then
            return function() assert(not NS.IsCombatLocked(), "ADDON_ACTION_BLOCKED SetPropagateMouseClicks") end
        end
        if k == "GetFrameLevel" then return function() return 5 end end
        if k == "GetWidth" or k == "GetHeight" then return function() return 37 end end
        if k == "CreateFontString" or k == "CreateTexture" then
            return function() return Mock(name .. "." .. k) end
        end
        if k == "GetText" then return function() return "" end end
        return function() end
    end })
end

NS = {
    IsCombatLocked = function() return false end,
    SuiteCore = function() return { Skin = {} } end,
    AdapterKit = { DEFAULT_FONT = "Fonts\\FRIZQT__.TTF", FontPath = function() return "Fonts\\FRIZQT__.TTF" end },
    Safety = {
        Public = function() return true end,
        Read = function(target, name, ...) return target[name](target, ...) end,
        CanCreateRegions = function() return true end,
        CreateChildFrame = function(kind, parent) return Mock(kind) end,
        GetProtection = function() return nil end,
    },
    Surface = { SkinOwnedButton = function() return {} end, SetVisible = function() end },
    path = "", Client = { isForever = false },
    L = setmetatable({}, { __index = function(_, k) return k end }),
    EquipmentInfo = { AddTooltip = function() end },
    CharacterDetails = { views = {} },
}
for _, file in ipairs({ "Defaults", "DefaultsLooks", "Registry", "Theme" }) do
    assert(loadfile(root .. "MSUF_Suite_Skin/Core/" .. file .. ".lua"))("MSUF_Suite_Skin", NS)
end
ITEM_QUALITY_COLORS = { [4] = { r = 1, g = 0, b = 1 } }
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
GameTooltip = Mock("GameTooltip")
CharacterHeadSlot = Mock("CharacterHeadSlot")
InspectHeadSlot = Mock("InspectHeadSlot")

assert(loadfile(root .. "MSUF_Suite_Skin/Adapters/GearGeometry.lua"))("MSUF_Suite_Skin", NS)
local Gear = assert(loadfile(root .. "MSUF_Suite_Skin/Adapters/GearAnnotations.lua"))("MSUF_Suite_Skin", NS)

local function Run(kind, inlineGear)
    NS.DB = NS.CopyValue(NS.Defaults)
    NS.DB.characterDetails = { view = "modern", enabled = true, expanded = true,
        styleEQoL = true, inlineGear = inlineGear, wideLayout = true }
    local v = { kind = kind, host = Mock("host"), rows = {}, unit = kind == "inspect" and "target" or "player" }
    local row = { slot = 1, slotName = "HeadSlot",
        audit = { link = "item:1::", name = "Helm", itemLevel = 700, quality = 4, enchantApplicable = true } }
    Gear.Update(v, row, "HeadSlot")
    local a = row.annotation
    return a ~= nil and a.host._shown == true, a, v, row
end

-- The note and its gem icons show tooltips and never take the slot's clicks.
local function HoverOnly(a, statusHover)
    assert(a.status._motion == statusHover and not a.status._click, "S08-A1: the gear note took the slot's clicks")
    assert(#a.gems == 4, "S08-A1: the gem icons were not drawn")
    for _, gem in ipairs(a.gems) do
        assert(gem._motion and not gem._click, "S08-A1: a gem icon took the slot's clicks or lost its tooltip")
    end
end

assert(Run("character",true) and not Run("character",false), "S08-A1: Inline gear off retained character annotations")
NS.IsCombatLocked = function() return true end
assert(Run("character",true) and Run("inspect",true), "S08-A1: Cold safe combat annotations were refused")
local _, note, view, noteRow = Run("character", true)
HoverOnly(note, true)
view.wide = true
Gear.Update(view, noteRow, "HeadSlot")
HoverOnly(note, true)
view.wide = false
Gear.Update(view, noteRow, "HeadSlot")
HoverOnly(note, true)
EnhanceQoL = { variables = { itemSlots = { CharacterHeadSlot } } }
CharacterHeadSlot.trackLabel, CharacterHeadSlot.ilvl, CharacterHeadSlot.gems = false, false, false
CharacterHeadSlot.enchant = Mock("provider text")
CharacterHeadSlot.enchant.GetText = function() return "Provider" end
Gear.Update(view, noteRow, "HeadSlot")
HoverOnly(note, false)
EnhanceQoL = nil

-- One wide row keeps its annotation while the upgrade bar comes and goes: by the
-- "Upgrade track" setting, by a provider's own label, and through the compact layout.
do
    NS.IsCombatLocked = function() return false end
    NS.DB = NS.CopyValue(NS.Defaults)
    local config = NS.DB.characterDetails
    config.view, config.wideLayout, config.inlineGear, config.showUpgradeTrack = "modern", true, true, true
    local v = { kind = "character", host = Mock("host"), rows = {}, unit = "player", wide = true }
    local row = { slot = 1, slotName = "HeadSlot", audit = { link = "item:1::", name = "Helm", itemLevel = 700,
        quality = 4, enchantApplicable = true, upgradeCurrent = 2, upgradeMax = 8, upgradeText = "2/8" } }
    local function Bar(expected, label)
        Gear.Update(v, row, "HeadSlot")
        local a = row.annotation
        assert(a.upgradeBack:IsShown() == expected and a.upgradeFill:IsShown() == expected, label)
        return a
    end
    local a = Bar(true, "the wide row drew no upgrade bar")
    config.showUpgradeTrack = false
    Bar(false, "Upgrade track off kept the bar")
    config.showUpgradeTrack = true
    assert(Bar(true, "Upgrade track on again left the bar without its background") == a)
    CharacterHeadSlot.enchant, CharacterHeadSlot.ilvl, CharacterHeadSlot.gems = false, false, false
    CharacterHeadSlot.trackLabel = { IsShown = function() return true end, GetText = function() return "2/8" end }
    EnhanceQoL = { variables = { itemSlots = { CharacterHeadSlot } } }
    Bar(false, "the bar was drawn under a provider's label")
    EnhanceQoL = nil
    Bar(true, "the bar came back without its background after the provider's label")
    v.wide = false
    Bar(false, "the compact row drew an upgrade bar")
    v.wide = true
    Bar(true, "the wide row lost the bar after the compact layout")
    local writes, setShown = 0, a.upgradeBack.SetShown
    a.upgradeBack.SetShown = function(...) writes = writes + 1 return setShown(...) end
    Bar(true, "an unchanged row lost the bar")
    assert(writes == 0, "an unchanged row wrote the bar background again")
end

end)
