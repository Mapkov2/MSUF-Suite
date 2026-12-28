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

-- The compact label follows the visible fields without changing the equipment audit.
do
    local previous = NS.L
    assert(loadfile(root .. "MSUF_Suite_Skin/Locales/enUS.lua"))("MSUF_Suite_Skin", {
        RegisterLocale = function(_, strings) NS.L = strings end,
    })
    for _, kind in ipairs({"character", "inspect"}) do
        local _, a, view, row = Run(kind, true)
        local cfg, info = NS.DB.characterDetails, row.audit
        cfg.view, cfg.wideLayout = "classic", false
        info.sockets, info.emptySockets, info.gemSlotsKnown, info.warning = 1, 1, true, true
        info.enchanted, info.enchantRank, info.enchantLabel = true, 2, "Quickness"
        local label, textWrites, covered = nil, 0, false
        function a.enchant:SetText(value) label, textWrites = value, textWrites + 1 end
        local function Draw(gems, enchants, text, token)
            cfg.showGems, cfg.showEnchants = gems, enchants
            Gear.Update(view, row, row.slotName)
            local visible = enchants and not covered
            assert(row.annotation == a and view.host:IsVisible() and a.host:IsShown() and a.enchant:IsShown() == visible)
            assert(a.gems[1]:IsShown() == (gems ~= false), "socket visibility disagreed with its switch")
            assert(row.audit == info and info.emptySockets == 1 and info.warning, "presentation changed the audit")
            if visible then
                assert(label == text and a.statusToken == token, kind .. " expected " .. text .. " with " .. token)
            end
        end
        Draw(true, true, "1 empty", "danger")
        Draw(false, true, "Ench. 2/2", "muted")
        Draw(false, false)
        Draw(false, true, "Ench. 2/2", "muted")
        Draw(true, true, "1 empty", "danger")
        Draw(nil, true, "1 empty", "danger")
        local function HiddenEnchant(provider)
            Draw(true, true, "1 empty", "danger")
            local slot = kind == "character" and CharacterHeadSlot or InspectHeadSlot
            if provider then
                slot.trackLabel, slot.ilvl, slot.gems = false, false, false
                slot.enchant = Mock("provider text")
                slot.enchant.GetText = function() return "Provider" end
                slot.enchant.SetText = function() error("wrote provider text") end
                EnhanceQoL = { variables = { itemSlots = { slot } } }
                covered = true
            end
            -- With a provider, leave the option on. Otherwise hide the field by its own option.
            Draw(true, provider)
            textWrites = 0
            for i = 1, 12 do
                Draw(false, provider)
                Draw(true, provider)
            end
            assert(textWrites == 0, kind .. (provider and " rewrote provider-covered enchant" or " rewrote hidden enchant"))
            assert(not a.status:IsShown())
            info.upgradeCurrent, info.upgradeMax, info.upgradeText = 2, 8, "2/8"
            Draw(false, provider)
            assert(textWrites == 0 and a.status:IsShown() and a.track:IsShown() and a.track.gearText == "2/8")
            info.upgradeCurrent, info.upgradeMax, info.upgradeText = nil, nil, nil
            if provider then
                assert(slot.enchant:IsShown() and slot.enchant:GetText() == "Provider")
                EnhanceQoL, slot.enchant, covered = nil, false, false
            end
            Draw(false, true, "Ench. 2/2", "muted")
            assert(textWrites == 1 and a.status:IsShown(), "revealed enchant did not use the current setting")
        end
        HiddenEnchant(false)
        HiddenEnchant(true)
        info.enchantRank, info.lowEnchant = 1, true
        Draw(false, true, "Ench. 1/2", "warning")
        info.enchantRank, info.lowEnchant = nil, false
        Draw(false, true, "Ench. +", "muted")
        info.enchanted, info.missingEnchant = false, true
        Draw(true, true, "No ench.", "danger")
        Draw(false, true, "No ench.", "danger")
        info.missingEnchant, info.enchantApplicable = false, nil
        Draw(false, true, "Check ?", "muted")
        if kind == "character" then
            info.enchanted, info.enchantRank, info.enchantApplicable = true, 2, true
            view.wide = true
            Draw(false, true, "Quickness", "success")
            Draw(true, true, "Quickness", "success")
            view.wide = false
            Draw(false, true, "Ench. 2/2", "muted")
        end
    end
    NS.L = previous
end

end)
