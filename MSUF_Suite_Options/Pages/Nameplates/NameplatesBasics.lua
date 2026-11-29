local _, P = ...
-- The basics the inspector shows next to the nameplate preview: for the
-- selected element (or the whole plate) the few settings most players
-- change. Each one is a catalog rule the page's sections also hold; the
-- sections stay its complete home under All settings. Lists name settings
-- for the sample shown (side and plate kind) and skip keys this client lacks.
local ID = "nameplates"
local Style = P.Suite.NameplateStyle
local Elements = P.NameplatesElements
local Layers = P.NameplatesEditorLayers
local Basics = {}
P.NameplatesBasics = Basics

local CENTER_NAME = { enemy = "enemyCenterName", neutral = "neutralCenterName", friendly = "friendlyCenterName",
    friendlyNpc = "friendlyNpcCenterName" }
local NAME_COLOR = { enemy = "enemyPlateNameClassColor", neutral = "neutralPlateNameTypeColor",
    friendly = "friendlyNameClassColor", friendlyNpc = "friendlyNpcPlateNameTypeColor" }
local PLATE_DISPLAY = { enemy = "enemyPlateNameOnly", neutral = "neutralPlateNameOnly", friendly = "friendlyNamesOnly",
    friendlyNpc = "friendlyNPCs" }
local PLAYER_PLATES = { enemy = true, friendly = true }
local SIZE_OVERRIDE = { neutral = "neutralNpcSizeOverride", friendlyNpc = "friendlyNpcSizeOverride" }
local AURA_GROUP = { auras = "Debuff", buffs = "Buff", controlAura = "Control" }

-- The non-nil keys, in order.
local function Keys(...)
    local keys = {}
    for index = 1, select("#", ...) do
        local key = select(index, ...)
        if key then keys[#keys + 1] = key end
    end
    return keys
end

-- Outline, frame and glow settings follow the plate kind's own appearance
-- while it overrides the shared one (as NameplatesEditorLayers.DecorSetting).
local function Outline(ui, field)
    local scope = ui.scope or ui.sampleKind
    if P.Get(ID, Style.AppearanceSwitch(scope, "outline")) then return scope .. "Style" .. field end
    return ui.sampleKind .. field
end

-- A text element's font on hosts without MSUF's nameplate font scope (that
-- scope's font is a host row, Basics.HostFontRows).
local function Font(key)
    if P.NameplateFonts.HostTypography() then return nil end
    return key
end

local function Highlight() return Keys("highlightBorderSize") end
local function Aura(_, side, _, key)
    local group = side == "enemy" and "Enemy" or "Friendly"
    return Keys("aura" .. group .. AURA_GROUP[key] .. "Scale", "auraTimeText", "auraTimeSize")
end

-- Element key (NameplatesElements.LIST) -> function(ui, side, scope, key).
local LISTS = {
    health = function(ui, side, scope)
        local prefix = P.NameplatesSize.HealthScope(ui, side)
        return Keys(SIZE_OVERRIDE[scope], prefix .. "HealthWidthDelta", prefix .. "HealthHeightDelta",
            side == "enemy" and "enemyRoleColors" or nil, side == "enemy" and "enemyUnitFrameColors" or nil,
            "nativeHealthFillTexture", "nativeHealthBackgroundTexture")
    end,
    name = function(_, side, scope)
        return Keys(side .. "NameSize", Font(side .. "NameFont"), side .. "NameRelativeAnchor", CENTER_NAME[scope],
            NAME_COLOR[scope])
    end,
    healthText = function(_, side)
        return Keys(side .. "HealthTextSize", Font(side .. "NameFont"), side == "enemy" and "enemyTextMode" or nil)
    end,
    level = function(_, side)
        return Keys(side .. "LevelSize", side .. "LevelAnchor", side == "enemy" and "enemyLevelColor" or nil)
    end,
    cast = function(_, side)
        return Keys(side .. "CastHeight", side .. "CastWidthDelta", "nativeCastFillTexture", "nativeCastBackgroundTexture",
            "enemyCastImportant", "enemyCastTargetHighlight")
    end,
    castText = function(_, side) return Keys(side .. "CastSize", Font(side .. "CastFont")) end,
    castTime = function(_, side) return Keys(side .. "CastTimeFormat", side .. "CastTimeSize", Font(side .. "CastFont")) end,
    castIcon = function(_, side) return Keys(side .. "CastIconSize", side .. "CastIconRelativeAnchor") end,
    castTarget = function() return Keys("enemyCastTargetHighlight") end,
    enemyPower = function() return Keys("enemyPowerHeight", "enemyPowerWidth", "powerFillTexture", "enemyPowerTextVisible") end,
    auras = Aura, buffs = Aura, controlAura = Aura,
    raidIcon = function(_, side) return Keys(side .. "RaidIconSize", side .. "RaidRelativeAnchor") end,
    eliteMarker = function(_, side) return Keys(side .. "EliteMarkerSize", side .. "EliteMarkerAnchor") end,
    questMarker = function(_, side) return Keys(side .. "QuestMarkerSize", side .. "QuestMarkerAnchor") end,
    target = function() return Keys("enemyTargetStyle", "enemyTargetLayout", "enemyTargetMarkerSize") end,
    focusMarker = function() return Keys("enemyFocusMarkerSize") end,
    threshold = function() return Keys("enemyThresholdPercent", "enemyThresholdWidth") end,
    softTarget = function() return Keys("softTargetIconGate") end,
    backdrop = function(_, side) return Keys(side .. "BackdropAlpha") end,
    border = function(ui) return Keys(Outline(ui, "OutlineMode"), Outline(ui, "BorderSize"), Outline(ui, "BorderStyle")) end,
    outerFrame = function(ui) return Keys(Outline(ui, "OuterFrameSize")) end,
    shadow = function(ui) return Keys(Outline(ui, "EffectSize")) end,
    glow = function(ui) return Keys(Outline(ui, "GlowMode"), Outline(ui, "EffectSize")) end,
    roleFill = function()
        return Keys("enemyUnitFrameColors", "enemyColorsInDungeons", "enemyColorsOutside", "enemyQuestColors", "enemyTankMode")
    end,
    highlightBorders = Highlight, targetBorder = Highlight, focusBorder = Highlight,
    mouseoverBorder = Highlight, aggroBorder = Highlight,
    targetScale = function() return Keys("targetScalePercent") end,
}

-- The switch an element's own switch waits for (its presence "can" is
-- false until this mode is on). Shown first, so the element can be enabled.
local GATES = {
    castText = "enemyCastDisplay", castIcon = "enemyCastDisplay", castTarget = "enemyCastDisplay",
    threatFlash = "threatSignalMode", threatHighlight = "threatSignalMode",
}
local function Gate(ui, def)
    if Elements.AURA_KINDS[def.key] then return Layers.AuraGroup(ui) .. "AuraMode" end
    return GATES[def.key]
end

local function PlateKeys(ui, side, scope)
    return Keys("look", "nativeSize", PLATE_DISPLAY[scope], PLAYER_PLATES[scope] and "classColors" or nil,
        "nativeHealthFillTexture", Font(side .. "NameFont"), "targetScaleEnabled", "targetScalePercent")
end

-- The setting keys for one element (nil: the whole plate), its switch first.
function Basics.Keys(ui, def)
    local side, scope = ui.sampleKind, ui.scope or ui.sampleKind
    if not def then return PlateKeys(ui, side, scope) end
    local list = LISTS[def.key]
    local keys = list and list(ui, side, scope, def.key) or {}
    -- Status texts and icons: their status item's settings. Aura groups:
    -- their setup and layout, as the group's own section starts.
    local item = def.statusItem and P.NameplatesStatus.Item(scope, def.key)
    if item then keys = Keys(unpack(item.keys)) end
    if def.sharedText then keys = Keys("aura" .. def.sharedText .. "Size", "aura" .. def.sharedText .. "Point") end
    if def.auraContainer then
        local model = P.Suite.NameplateAuraDisplay
        local prefix = model.Prefix(model.Scope(side), def.auraContainer)
        keys = Keys(prefix .. "Type", prefix .. "Display", prefix .. "Anchor", prefix .. "Growth", prefix .. "Max",
            prefix .. "Size", prefix .. "PerRow")
    end
    -- First the switch that shows it: its own, the setting hiding it, or the
    -- mode its own switch waits for.
    local presence = Elements.Presence(ui, def)
    local _, hiddenBy = Elements.On(ui, def)
    local first = presence or hiddenBy or (def.presence and Gate(ui, def))
    if first then table.insert(keys, 1, first) end
    -- On, but another setting hides it (an aura master switch, name-only plates): that one leads.
    if presence and hiddenBy and hiddenBy ~= presence then table.insert(keys, 1, hiddenBy) end
    return keys
end

-- Catalog rules behind Basics.Keys that have a control on this client, and
-- a signature that changes whenever that list does.
function Basics.Rules(ui, def)
    local catalog = P.catalog[ID]
    local available = catalog.controlAvailable
    local rules, seen, names = {}, {}, {}
    for _, key in ipairs(Basics.Keys(ui, def)) do
        local rule = catalog.rules[key]
        if rule and not seen[key] and not rule.hidden and not rule.color and not rule.previewOnly
            and (not available or available(rule)) and not P.NameplatesStatus.IsOffset(key) then
            seen[key] = true
            rules[#rules + 1] = rule
            names[#names + 1] = key
        end
    end
    return rules, table.concat(names, ",")
end

-- MSUF's nameplate font (face and outline) on the plate and its text
-- elements, where the host's Fonts page owns it (NameplateFonts.HostRows).
local HOST_FONT = { name = true, healthText = true, castText = true, castTime = true }
function Basics.HostFontRows(def)
    if def and not HOST_FONT[def.key] then return nil end
    return P.NameplateFonts.HostRows()
end
