local _, P = ...
-- The Tooltips editor's setting keys (pattern v2). The registry (TooltipsRegistryData.lua)
-- names four kinds of keys; this file reads, writes and labels each of them:
--   "<rule>"                          a rule of the catalog module tooltipAppearance
--   "<module>:<rule>"                 a rule of another catalog module (tooltipDetails, ...)
--   "skin:theme.tooltipLayout.<field>" a field of the tooltip card (ItemTooltipCard, one
--                                     Kit.Change history step per write, refused in combat)
--   "general.<key>"                   an MSUF host setting (HostBridge.UnitFrameTooltipAPI)
-- Rules of other modules come back as tagged proxies (`_tooltipModule`; never hidden: a rule its
-- own module hides because the tooltip page draws it, as the ID key, has its control here), card and host
-- settings as small stand-in rules (`_tooltipCard` / `_tooltipHost`): TooltipsAdapter.lua
-- sends each to its own module, card or host. Data and closures only; nothing runs per frame.
local Kit, Tr, Rows = P.SkinPageKit, P.Tr, P.TooltipRows
local Keys = {}
P.TooltipsKeys = Keys
local OWN, CARD = "tooltipAppearance", "skin:theme.tooltipLayout."
local tagged, stand = {}, {}

local function Skin() return P.Suite.TooltipAppearance.Engine() end
local function Card()
    local skin = Skin()
    return skin and skin.ItemTooltipCard, skin
end
Keys.Card = Card

-- kind ("own" | "module" | "card" | "host"), owner (module id or field), rule key.
function Keys.Split(key)
    local field = key:match("^skin:theme%.tooltipLayout%.(.+)$")
    if field then return "card", field end
    local host = key:match("^general%.(.+)$")
    if host then return "host", host end
    local module, rule = key:match("^(%w+):(.+)$")
    if module then return "module", module, rule end
    return "own", OWN, key
end

------------------------------------------------------------------ labels
local STYLE_TYPES = { itemStyle = "item", spellStyle = "spell", unitStyle = "unit", questStyle = "quest", lootStyle = "loot" }
Keys.STYLE_TYPES = STYLE_TYPES
local CARD_LABELS = {
    preset = "Tooltip layout preset", presetBase = "Tooltip layout preset", palette = "Custom colors",
    item = "Item tooltip style", spell = "Spell tooltip style",
    itemStyle = "Item tooltip style", spellStyle = "Spell tooltip style", unitStyle = "Unit tooltip style",
    questStyle = "Quest and object tooltip style", lootStyle = "Loot tooltip style",
    height = "Header height", headerTexture = "Header texture", cardSurface = "Tooltip card background",
    headerColor = "Tooltip header tint", x = "X", y = "Y",
    tint = "Color the title by quality or class", titleColor = "Title text", iconSize = "Icon size", icon = "Icon",
    level = "Item level", kind = "Type", accentColor = "Accent color", rule = "Show accent line",
    unitHealthX = "X", unitHealthY = "Y", unitHealthWidth = "Bar width", unitHealthHeight = "Bar height",
    unitBarsFit = "Fit bars to tooltip width", unitHealth = "Health bar", unitHealthTexture = "Bar texture",
    unitHealthBackground = "Bar background", unitHealthColor = "Bar color", unitHealthBackgroundColor = "Bar background color",
    unitHealthTextX = "X", unitHealthTextY = "Y", unitHealthTextSize = "Font size", unitHealthTextColor = "Color",
    unitHealthTextFormat = "Health text", unitHealthTextFont = "Font",
    unitHealthTextOutline = "Text outline", unitHealthTextRendering = "Font rendering", unitHealthTextShadow = "Text shadow",
    unitHealthTextShadowOpacity = "Shadow opacity (%)", unitHealthTextShadowDistance = "Shadow distance",
    unitPowerX = "X", unitPowerY = "Y", unitPowerWidth = "Bar width", unitPowerHeight = "Bar height",
    unitPowerTexture = "Bar texture", unitPowerBackground = "Bar background", unitPowerColor = "Bar color",
    unitPowerBackgroundColor = "Bar background color", unitValueText = "Show bar values", unitPower = "Resource bar",
    borderMode = "Tooltip frame", borderWidth = "Tooltip frame thickness", borderColor = "Tooltip frame color",
    backgroundTexture = "Background texture", lootSurface = "Loot row background", fillColor = "Background",
    paletteGradient = "Shaded surfaces", endColor = "Gradient color", paletteDirection = "Gradient direction",
}
for _, suffix in ipairs({ "Font", "Size", "X", "Y", "Color", "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }) do
    CARD_LABELS["unitPowerText" .. suffix] = CARD_LABELS["unitHealthText" .. suffix]
end
local HOST_LABELS = {}
for _, spec in ipairs(Rows.hostSpecs) do HOST_LABELS[spec[1]] = spec[2] end
Keys.HOST_LABELS = HOST_LABELS

local function ModuleRule(module, rule)
    local spec = P.catalog[module]
    return spec and spec.rules[rule] or nil
end

-- The English label of a key, or nil.
function Keys.Label(key)
    local kind, owner, rule = Keys.Split(key)
    if kind == "card" then return CARD_LABELS[owner] end
    if kind == "host" then return HOST_LABELS[owner] end
    local found = kind and ModuleRule(owner, rule)
    if not found then return nil end
    if rule == "enabled" and kind == "module" then return P.catalog[owner].title or found.label end
    return found.label
end

------------------------------------------------------------------ rules
-- The rule a key names (tagged proxy or stand-in), or nil.
function Keys.Rule(key)
    local kind, owner, rule = Keys.Split(key)
    if kind == "own" then return ModuleRule(OWN, rule) end
    if kind == "module" then
        local found = ModuleRule(owner, rule)
        if not found then return nil end
        local proxy = tagged[key]
        if not proxy or getmetatable(proxy).__index ~= found then
            proxy = setmetatable({ _tooltipModule = owner, _tooltipKey = key, hidden = false }, { __index = found })
            tagged[key] = proxy
        end
        return proxy
    end
    if not kind or not Keys.Label(key) then return nil end
    local rule = stand[key]
    if not rule then
        rule = { key = key, label = Keys.Label(key), _tooltipCard = kind == "card" and owner or nil,
            _tooltipHost = kind == "host" and owner or nil,
            color = kind == "card" and P.TooltipRows.colorFields[owner] == true or nil }
        if owner == "borderWidth" then rule.min, rule.max, rule.step = 1, 4, 1 end
        if owner == "unitHealthTextShadowOpacity" or owner == "unitPowerTextShadowOpacity" then
            rule.min, rule.max, rule.step = 20, 100, 5
        end
        stand[key] = rule
    end
    return rule
end

-- Whether a key can have a control on this client now.
function Keys.Available(key)
    local kind, owner, rule = Keys.Split(key)
    -- Asking for the engine loads its addon: only where the answer depends on it (the menu search asks for every key).
    if kind == "card" then return P.Suite.Client.AddOnEnabled("MSUF_Suite_Tooltips") == true or Skin() ~= nil end
    if kind == "host" then return HOST_LABELS[owner] ~= nil end
    local found = kind and ModuleRule(owner, rule)
    if not found or not found.label then return false end
    return not (found.requires and P.Requires[found.requires] and not P.Requires[found.requires]())
end

------------------------------------------------------------------ values
local function HostApi() return P.Suite.HostBridge.UnitFrameTooltipAPI() end

-- The value a key holds now (nil where its owner is not loaded).
function Keys.Get(key)
    local kind, owner, rule = Keys.Split(key)
    if kind == "card" then
        local card, skin = Card()
        if not card then return nil end
        if STYLE_TYPES[owner] then return card.TypeStyle(STYLE_TYPES[owner]) end
        if owner == "headerColor" then return card.HeaderColor() end
        if owner == "borderColor" then return card.BorderColor() end
        if owner:match("Color$") and owner:match("^unit") then return card.UnitBarColor(owner) end
        if owner:match("Color$") and skin.TooltipPalette then return skin.TooltipPalette.Color(owner) end
        return card.Setting(owner)
    end
    if kind == "host" then
        local host = HostApi()
        return host and host.GetUnitFrameTooltipSetting(owner) or nil
    end
    if not (kind and ModuleRule(owner, rule)) then return nil end
    return P.Get(owner, rule)
end

-- A card field's write: one history step, refused in combat.
function Keys.SetCard(field, value)
    local card, skin = Card()
    if not card or P.Combat() then return false end
    local label = CARD_LABELS[field] or field
    if STYLE_TYPES[field] then
        return Kit.Change(skin, label, CARD .. field, function() return card.SetTypeStyle(STYLE_TYPES[field], value) end)
    end
    return Rows.Edit(skin, label, field, value)
end

-- Writes { [key] = value } through each owner: catalog modules in one batch each.
function Keys.Write(values)
    if P.Combat() then return false end
    local batches, ok = {}, true
    for key, value in pairs(values) do
        local kind, owner, rule = Keys.Split(key)
        if kind == "card" then
            ok = Keys.SetCard(owner, value) ~= false and ok
        elseif kind == "host" then
            local host = HostApi()
            ok = host ~= nil and host.SetUnitFrameTooltipSetting(owner, value) ~= false and ok
        elseif kind and ModuleRule(owner, rule) then
            batches[owner] = batches[owner] or {}
            batches[owner][rule] = value
        end
    end
    for module, batch in pairs(batches) do ok = P.SetMany(module, batch) ~= false and ok end
    P.Refresh()
    return ok
end

local function SameValue(a, b)
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.0001 end
    return a == b
end
Keys.SameValue = SameValue

-- A short text for a key's value (summaries, the geometry row's values line).
function Keys.Format(key, value)
    if value == nil then value = Keys.Get(key) end
    local rule = Keys.Rule(key)
    if rule and rule.choices then
        local index = type(value) == "boolean" and (value and 2 or 1) or tonumber(value)
        local choice = index and rule.choices[index]
        if choice then return Tr(choice) end
    end
    if type(value) == "boolean" then return Tr(value and "On" or "Off") end
    if type(value) == "number" then return tostring(math.floor(value * 100 + 0.5) / 100) end
    if value == nil or value == "" then return Tr("Default") end
    if type(value) == "table" then return "" end
    return tostring(value)
end
