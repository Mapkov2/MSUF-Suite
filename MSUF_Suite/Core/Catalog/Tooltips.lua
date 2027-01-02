local _, Suite = ...
local Build = Suite.CatalogBuild
local Positions = {
    sources = {
        { id = "worldUnit", label = "Units in the world" },
        { id = "worldObject", label = "Objects in the world" },
        { id = "unitFrame", label = "Unit frames" },
        { id = "uiElement", label = "Buttons and windows" },
    },
    byID = {},
    sides = { { "LEFT", "RIGHT" }, { "RIGHT", "LEFT" }, { "BOTTOM", "TOP" }, { "TOP", "BOTTOM" } },
}
Suite.TooltipPositions = Positions
for _, source in ipairs(Positions.sources) do
    local id = source.id
    source.mode, source.x, source.y = id .. "Anchor", id .. "X", id .. "Y"
    source.direction, source.side, source.point = id .. "Direction", id .. "Side", id .. "CursorPoint"
    Positions.byID[id] = source
end

local Appearance = {}
Suite.TooltipAppearance = Appearance

local defaults = {
    preset = "", presetBase = "", item = true, spell = false, icon = true, level = true, kind = true,
    itemStyle = "", spellStyle = "", unitStyle = "", questStyle = "", lootStyle = "suite",
    cardSurface = "unified", lootSurface = "auto", backgroundTexture = "", headerTexture = "",
    unitHealth = "native", unitPower = false, unitValueText = false,
    unitHealthTextFormat = "", unitHealthTextFont = "", unitHealthTextSize = 0,
    unitHealthTextOutline = 1, unitHealthTextRendering = 1, unitHealthTextShadow = 1,
    unitHealthTextShadowOpacity = 100, unitHealthTextShadowDistance = 1,
    unitPowerTextFont = "", unitPowerTextSize = 0, unitPowerTextX = 0, unitPowerTextY = 0, unitPowerTextColor = { 1, 1, 1, 1 },
    unitPowerTextOutline = 1, unitPowerTextRendering = 1, unitPowerTextShadow = 1,
    unitPowerTextShadowOpacity = 100, unitPowerTextShadowDistance = 1,
    unitHealthTextColor = { 1, 1, 1, 1 }, unitHealthTextX = 0, unitHealthTextY = 0,
    unitHealthHeight = 12, unitPowerHeight = 10,
    unitHealthColor = { .24, .75, .36, 1 }, unitPowerColor = { .29, .58, .94, 1 },
    unitHealthWidth = 100, unitPowerWidth = 100, unitBarsFit = true,
    unitHealthX = 0, unitHealthY = 0, unitPowerX = 0, unitPowerY = 0,
    unitHealthTexture = "", unitPowerTexture = "",
    unitHealthBackground = "", unitPowerBackground = "",
    unitHealthBackgroundColor = { .03, .04, .05, .95 }, unitPowerBackgroundColor = { .03, .04, .05, .95 },
    palette = false, paletteGradient = false, paletteDirection = "VERTICAL",
    fillColor = {}, endColor = {}, titleColor = {}, accentColor = {},
    tint = true, rule = true, iconSize = 30, x = 10, y = 0, height = 48,
    headerColor = { 0.09, 0.10, 0.13, 0 },
    borderMode = "suite", borderWidth = 1, borderColor = { 0.42, 0.52, 0.66, 1 },
}
Appearance.defaults = { tooltipLayout = defaults, itemTooltipStyle = "compact" }

-- Keep only the saved layout fields the renderer understands. Empty palette
-- colors inherit the current look, so they are valid as well as RGBA values.
local function ReadColor(value)
    if type(value) ~= "table" then return end
    local r, g, b, a = value[1], value[2], value[3], value[4]
    if Suite.Finite(r) and Suite.Finite(g) and Suite.Finite(b) and Suite.Finite(a)
        and r >= 0 and r <= 1 and g >= 0 and g <= 1 and b >= 0 and b <= 1 and a >= 0 and a <= 1 then
        return { r, g, b, a }
    end
end

local function CopyLayout(source)
    local layout = {}
    local IsSecret = Suite.IsSecret
    if IsSecret(source) then return layout end
    for field, default in pairs(defaults) do
        local value = source[field]
        local kind = type(value)
        if kind == type(default) and not IsSecret(value) then
            if kind == "table" then
                layout[field] = ReadColor(value)
            elseif kind == "boolean" or kind == "string" and #value <= 260
                or kind == "number" and value - value == 0 then
                layout[field] = value
            end
        end
    end
    return layout
end

local id = "tooltipAppearance"
Build.Module(id, {
    addon = "MSUF_Suite_Tooltips", page = "suite_tooltips", title = "Tooltips",
    description = "Show tooltips",
    defaultEnabled = true, core = true, conflicts = { "TipTac", "TacoTip", "LUI" },
}).rules.enabled.label = "Suite tooltip look"
Build.Add(id, { key = "tooltipLayout", default = {}, copy = CopyLayout, hidden = true })
Build.Add(id, { key = "itemTooltipStyle", label = "Tooltip layout preset", default = "compact", maxLength = 16, hidden = true })
Build.Add(id, { key = "configured", default = false, hidden = true })

-- A split-out layout is owned by the Suite profile. Import it once when the
-- matching Skinning profile is readable, or let a standalone edit claim it.
function Appearance.ImportLegacy(theme, name)
    if not theme or not Suite.DB or Suite.Database.GetActiveProfileName() ~= name
        or not Suite.DB.suite or Suite.DB.suite.schema ~= 1 then return false end
    local config = Suite.Suite.Config(id)
    if config.configured then return false end
    local layout = type(theme.tooltipLayout) == "table" and CopyLayout(theme.tooltipLayout) or {}
    config.tooltipLayout = layout
    config.itemTooltipStyle = theme.itemTooltipStyle == "card" and "card" or "compact"
    config.configured = true
    return true
end

function Appearance.Engine()
    if not Suite.Client.AddOnEnabled("MSUF_Suite_Tooltips") then return end
    if not Suite.Tooltips and not Suite.InCombat() then
        C_AddOns.LoadAddOn("MSUF_Suite_Tooltips")
    end
    return Suite.Tooltips
end

-- Tooltip visibility: the old Hide switches with their reveal key (None, Shift, Ctrl, Alt) as the choices with the same effect.
local SHOWN = { hideItems = "showItems", hideSpells = "showSpells", hideUnits = "showUnits" }
local ALWAYS, HELD, NEVER = 1, 4, 5
local VISIBILITY_REVISION = 51
local function HasKey(key) return key == 2 or key == 3 or key == 4 end

function Suite.MigrateTooltipVisibility(modules, db)
    local config = Suite.SuiteMigrationSteps.EnsureModule(modules, "tooltipVisibility")
    if type(db.moduleState) ~= "table" then db.moduleState = {} end
    local states = db.moduleState
    if type(states.tooltipVisibility) ~= "table" then states.tooltipVisibility = {} end
    local state, key = states.tooltipVisibility, config.revealModifier
    local edited = type(state.edited) == "table" and state.edited
    -- Profile variants hold only differences from these. ProfileVariants.lua takes them, MSUF can be missing until then.
    state.oldRules = { revealModifier = key }
    if key == 4 then config.revealModifier = 1 end
    for old, new in pairs(SHOWN) do
        state.oldRules[old] = config[old]
        if config[old] == true then config[new] = HasKey(key) and HELD or NEVER end
        config[old] = nil
        if edited and edited[old] then edited[new], edited[old] = true, nil end
    end
end

-- The settings a profile sync group leaves alone (saved as paths) under their new names.
function Suite.MigrateTooltipExclusions(group)
    local list = type(group) == "table" and group.exclude
    if type(list) ~= "table" then return end
    local seen, count, size = {}, 0, #list
    for i = 1, size do
        local path, key = list[i], nil
        if type(path) == "table" and #path == 3 and path[1] == "suiteModules" and path[2] == "tooltipVisibility" then
            key = SHOWN[path[3]] or path[3]
            path[3] = key
        end
        if not key or not seen[key] then
            count = count + 1
            list[count] = path
        end
        if key then seen[key] = true end
    end
    for i = count + 1, size do list[i] = nil end
end

-- The old rules of a suite table no migration has touched yet, nil for a current one.
function Suite.OldTooltipRules(revision, config)
    if type(revision) == "number" and revision >= VISIBILITY_REVISION then return nil end
    return type(config) == "table" and config or {}
end

-- The tooltip visibility fields of a variant patch by key, nil without one.
local function VisibilityFields(patch)
    local fields
    for _, field in ipairs(patch) do
        local path = type(field) == "table" and field.path
        if type(path) == "table" and #path == 3 and path[1] == "suiteModules" and path[2] == "tooltipVisibility" then
            fields = fields or {}
            fields[path[3]] = field
        end
    end
    return fields
end

function Suite.HasTooltipVariant(patch)
    local fields = VisibilityFields(patch)
    return fields ~= nil and (fields.revealModifier or fields.hideItems or fields.hideSpells or fields.hideUnits) ~= nil
end

local function Choice(key, value, remove)
    return { path = { "suiteModules", "tooltipVisibility", key }, value = value, remove = remove == true }
end

-- Core journals one number per setting. Negative patch values distinguish old switches from explicit choices.
local WEIGHT = { showItems = 1, showSpells = 2, showUnits = 4 }
local KEY_COUNT = 4
-- One of four old keys plus the three inherited hide flags still fits the original modifier field.
local function LegacyKey(key, rules)
    local mask = 0
    if rules and HasKey(key) ~= HasKey(rules.revealModifier) then
        for old, new in pairs(SHOWN) do
            if rules[old] == true then mask = mask + WEIGHT[new] end
        end
    end
    return -(mask * KEY_COUNT + key)
end

local function KeyNumber(value)
    return (-value - 1) % KEY_COUNT + 1
end

function Suite.LegacyTooltipValue(key, value)
    if type(value) ~= "number" or Suite.IsSecret(value) or value >= 0 then return false end
    if key == "revealModifier" then return value >= -8 * KEY_COUNT and value <= -1 and value % 1 == 0 end
    return WEIGHT[key] ~= nil and (value == -HELD or value == -NEVER)
end

-- Keep the key and hide overrides independent until Core applies the matching entries in priority order.
function Suite.MigrateTooltipPatch(patch, rules, baseHolds)
    local fields = VisibilityFields(patch)
    if not fields then return patch end
    local own, hides = fields.revealModifier, fields.hideItems or fields.hideSpells or fields.hideUnits
    if not (rules or hides or own and own.value == 4) then return patch end
    local held = rules and HasKey(rules.revealModifier)
    if not rules and hides then held = baseHolds() end
    local out, swap = {}, {}
    if own then
        local key = own.value
        if own.remove then key = 1
        elseif Suite.LegacyTooltipValue("revealModifier", key) then key = KeyNumber(key) end
        if key == 1 or HasKey(key) then swap[own] = Choice("revealModifier", LegacyKey(key, rules)) end
    end
    for old, new in pairs(SHOWN) do
        local hide, show = fields[old], fields[new]
        if hide then
            local choice = hide.value == true and (held and -HELD or -NEVER) or ALWAYS
            swap[hide] = not show and Choice(new, not hide.remove and choice or nil, hide.remove)
        elseif show and rules and Suite.LegacyTooltipValue(new, show.value) then
            -- A restore point may have been checked before its own base was known.
            swap[show] = Choice(new, held and -HELD or -NEVER)
        end
    end
    if next(swap) == nil then return patch end
    for _, field in ipairs(patch) do
        local value = swap[field]
        if value == nil then value = field end
        if value then out[#out + 1] = value end
    end
    return out
end

-- The external root reads the original inputs for Core's journal. The actual profile only sees menu choices.
local function ReadInput(view, key)
    local value, input = view.config[key], view.inputs[key]
    if input then
        if value == view.display[key] then return input end
        if key == "revealModifier" and input < 0 and value then
            -- Keep the inherited hide mask when rebinding a held key. Today's Alt (1) was 4.
            local oldKey = KeyNumber(input)
            if HasKey(oldKey) then
                input = input + oldKey - (value == 1 and 4 or value)
                view.inputs[key], view.display[key] = input, value
                return input
            end
        end
        -- A captured menu edit now owns this field, even if a later edit returns to the same display.
        view.inputs[key] = nil
    end
    return value
end

local function Display(view, key, input, value)
    view.config[key] = value
    view.inputs[key] = input ~= value and input or nil
    view.display[key] = value
end

local function ShowChoice(view, key, input, modifier, path)
    if input == nil then return end
    local choice = input
    if input < 0 then
        choice = modifier < 0 and (HasKey(KeyNumber(modifier)) and HELD or NEVER) or -input
    elseif path and modifier < 0 and (input == HELD or input == NEVER) then
        local mask = math.floor((-modifier - 1) / KEY_COUNT)
        if math.floor(mask / WEIGHT[key]) % 2 == 1 and not view.source(path) then
            choice = HasKey(KeyNumber(modifier)) and HELD or NEVER
        end
    end
    Display(view, key, input, choice)
end

local paths = {}
for key in pairs(WEIGHT) do paths[key] = { "suiteModules", "tooltipVisibility", key } end

local function WriteInput(view, key, value)
    if key == "revealModifier" and value then
        local modifier = value < 0 and KeyNumber(value) or value
        Display(view, key, value, modifier == 4 and 1 or modifier)
        for name, path in pairs(paths) do
            ShowChoice(view, name, ReadInput(view, name), value, path)
        end
    elseif WEIGHT[key] and value then
        ShowChoice(view, key, value, ReadInput(view, "revealModifier") or 1)
    else
        view.config[key] = value
    end
end

local viewMeta = { __index = ReadInput, __newindex = WriteInput }

function Suite.TooltipVariantRoot(modules, source)
    local view = setmetatable({ config = modules.tooltipVisibility, inputs = {}, display = {}, source = source }, viewMeta)
    return setmetatable({ tooltipVisibility = view }, { __index = modules, __newindex = modules, tooltipView = view })
end

function Suite.TooltipVariantInputs(view, copy)
    for key in pairs(view.inputs) do copy[key] = ReadInput(view, key) end
end
