local _, P = ...
-- The tooltip page's row builders: the editor's All settings and Basics (TooltipsAdapter.lua)
-- edit the card fields and host settings through these rows: one getter, setter and undo
-- entry for each, so nothing is written twice.
local Kit, Tr = P.SkinPageKit, P.Tr
local Rows = {}
P.TooltipRows = Rows

local PAGE = "suite_tooltips"
local styleKey, styleSection = "theme.itemTooltipStyle", "tooltips"
local builderSection = "tooltip_builder"
Rows.PAGE, Rows.builderSection = PAGE, builderSection
Rows.basicsSection, Rows.typesSection = PAGE .. "_tooltipAppearance_module", "suite_skin_tooltips"
Rows.layoutSection = "suite_skin_tooltip_layout"
Rows.typeChoices = {
    { id = "item", label = "Item tooltip style" },
    { id = "spell", label = "Spell tooltip style" },
    { id = "unit", label = "Unit tooltip style" },
    { id = "quest", label = "Quest and object tooltip style" },
    { id = "loot", label = "Loot tooltip style" },
}
local presetKeys = { "compact", "detailed", "minimal", "dense", "custom" }
local presetValues = { compact = "Default", detailed = "Detailed", minimal = "Minimal", dense = "Dense", custom = "Custom" }
local typeValues = { inherit = "Use preset", suite = "Suite style", custom = "Tooltip builder" }

function Rows.Preset(skin)
    local card = skin and skin.ItemTooltipCard
    local choices = Kit.Values(presetKeys, presetValues)
    for _, entry in ipairs(skin and skin.TooltipPalette and skin.TooltipPalette.choices or {}) do
        choices[#choices + 1] = { value = entry.key, text = Tr(entry.label) }
    end
    local row = Kit.Row("dropdown", "Tooltip layout preset", styleKey, styleSection, card and card.PresetChoice,
        function(value)
            return Kit.Change(skin, "Tooltip layout preset", styleKey, function()
                return card.SetPreset(value, value ~= "custom", true)
            end)
        end, choices)
    row.previewSample = function(value) P.TooltipPreview.Try("preset", value) end
    row.sectionId = Rows.basicsSection
    return row
end

-- The style row of one tooltip type (`spec` is an entry of Rows.typeChoices).
function Rows.Type(skin, spec, values)
    local card = skin and skin.ItemTooltipCard
    values = values or Kit.Values({ "inherit", "suite", "custom" }, typeValues)
    local key = "theme.tooltipLayout." .. spec.id .. "Style"
    local row = Kit.Row("dropdown", spec.label, key, styleSection,
        function() return card.TypeStyleChoice(spec.id) end, function(value)
            return Kit.Change(skin, spec.label, key, function()
                return card.SetTypeStyle(spec.id, value)
            end)
        end, values)
    row.previewSample = function(value) P.TooltipPreview.Try(spec.id .. "Style", value) end
    row.sectionId = Rows.typesSection
    return row
end

function Rows.Edit(skin, label, field, value)
    if field == "unitHealth" and value == "hide" then
        if P.Combat() then return false end
        local mod = P.EditorRegistry.Module("tooltipAppearance")
        local ok, reason = mod.rows.SetPresence(mod.registry.Part("health"), "unit", false)
        P.Refresh()
        return ok, reason
    end
    return Kit.Change(skin, label, "theme.tooltipLayout." .. field, function()
        return skin.ItemTooltipCard.Set(field, value)
    end)
end

-- The unitframe tooltip settings the host owns: field, label, choices.
Rows.hostSpecs = {
    { "unitTooltipProvider", "Unit frame tooltip", {
        { value = "GAME", text = "Blizzard tooltip (works with other addons)" }, { value = "MSUF", text = "MSUF's own tooltip" },
    } },
    { "unitTooltipAnchor", "MSUF tooltip position", {
        { value = "EXTERNAL", text = "Set by Blizzard or another addon" }, { value = "FIXED", text = "Fixed spot" },
        { value = "CURSOR", text = "At the cursor" },
    } },
    { "unitTooltipMode", "Show unit frame tooltips", {
        { value = "ALWAYS", text = "Always, also in combat" }, { value = "OOC", text = "Only out of combat" },
        { value = "COMBAT_MODIFIER", text = "In combat only while holding a key", asksHost = true },
        { value = "MODIFIER", text = "Only while holding a key" }, { value = "NEVER", text = "Never" },
    } },
    { "unitTooltipModifier", "Key to hold", {
        { value = "ALT", text = "Alt" }, { value = "CTRL", text = "Ctrl" }, { value = "SHIFT", text = "Shift" },
    } },
}

-- The row of one host setting (`spec` is an entry of Rows.hostSpecs).
function Rows.Host(host, section, spec)
    local field, label = spec[1], spec[2]
    local values = {}
    for _, choice in ipairs(spec[3]) do
        -- An older MSUF would store "always" for a value it does not know.
        if not choice.asksHost or host.AcceptsUnitFrameTooltipSetting
            and host.AcceptsUnitFrameTooltipSetting(field, choice.value) then
            local item = { value = choice.value, text = Tr(choice.text) }
            if field == "unitTooltipAnchor" and choice.value == "EXTERNAL" then
                item.disabled = function() return host.GetUnitFrameTooltipSetting("unitTooltipProvider") == "MSUF" end
            end
            values[#values + 1] = item
        end
    end
    local row = Kit.Row("dropdown", label, field, section,
        function() return host.GetUnitFrameTooltipSetting(field) or spec[3][1].value end,
        function(value)
            if P.Combat() then return end
            local result = P.WithHistory(label, "suite:" .. field, function()
                return host.SetUnitFrameTooltipSetting(field, value)
            end)
            P.Refresh()
            return result
        end, values)
    if field == "unitTooltipProvider" or field == "unitTooltipAnchor" then
        row.previewSample = function(value) P.TooltipPreview.Try(field, value) end
    end
    return row
end

-- The row of one card field (`field` of theme.tooltipLayout) for the editor's All settings
-- and Basics: the same getter, setter and undo entry as before, on the editor's section.
-- Preview-edited fields (offsets, sizes) have no row; nil for them and unknown fields.
local TOGGLES = { icon = "Icon", level = "Item level", kind = "Type", tint = "Color the title by quality or class",
    rule = "Show accent line",
    palette = "Custom colors", paletteGradient = "Shaded surfaces", unitPower = "Resource bar",
    unitBarsFit = "Fit bars to tooltip width", unitValueText = "Show bar values" }
local TEXTURES = { backgroundTexture = "Background texture", headerTexture = "Header texture",
    unitHealthTexture = "Bar texture", unitHealthBackground = "Bar background", unitPowerTexture = "Bar texture",
    unitPowerBackground = "Bar background" }
local CHOICES = {
    cardSurface = { "Tooltip card background", { "unified", "split" }, { unified = "Unified", split = "Separate header" } },
    lootSurface = { "Loot row background", { "auto", "match", "native" },
        { auto = "Default", match = "Same as tooltip", native = "Blizzard" } },
    borderMode = { "Tooltip frame", { "suite", "title", "custom", "native" },
        { suite = "Suite style", title = "Same as tooltip title", custom = "Custom", native = "Blizzard" } },
    unitHealth = { "Health bar", { "native", "show", "hide" }, { native = "Blizzard", show = "Custom", hide = "Disabled" } },
    unitHealthTextFormat = { "Health text", { "", "off", "percent", "value" },
        { [""] = "Default", off = "Disabled", percent = "Percentage", value = "Current / maximum" } },
    unitHealthTextOutline = { "Text outline", { 1, 2, 3, 4 }, { "Same as Blizzard", "None", "Outline", "Thick outline" } },
    unitHealthTextRendering = { "Font rendering", { 1, 2, 3 }, { "Smooth", "Sharp / pixel", "Slug" } },
    unitHealthTextShadow = { "Text shadow", { 1, 2, 3 }, { "Same as Blizzard", "On", "Off" } },
    unitHealthTextShadowDistance = { "Shadow distance", { 1, 2 }, { "1", "2" } },
}
for _, suffix in ipairs({ "Outline", "Rendering", "Shadow", "ShadowDistance" }) do
    CHOICES["unitPowerText" .. suffix] = CHOICES["unitHealthText" .. suffix]
end
local PALETTE = { fillColor = "Background", endColor = "Gradient color", titleColor = "Title text", accentColor = "Accent color" }
local BAR_COLORS = { unitHealthColor = "Bar color", unitHealthBackgroundColor = "Bar background color",
    unitPowerColor = "Bar color", unitPowerBackgroundColor = "Bar background color", unitHealthTextColor = "Color", unitPowerTextColor = "Color" }
-- The card fields whose row is a color (ColorRow below): the editor gives them no row, the
-- inspector's color shortcut (:::) edits them (TooltipsKeys.Rule marks them, TooltipsAdapter's Colors).
Rows.colorFields = { headerColor = true, borderColor = true }
for field in pairs(PALETTE) do Rows.colorFields[field] = true end
for field in pairs(BAR_COLORS) do Rows.colorFields[field] = true end

local function ColorRow(skin, label, field, get, set)
    local key = "theme.tooltipLayout." .. field
    return Kit.Row("color", label, key, builderSection, get, function(r, g, b, a)
        return Kit.Change(skin, label, key, function() return set(r, g, b, a) end)
    end)
end

local function CardRow(skin, field)
    local card = skin and skin.ItemTooltipCard
    local function Get() return card.Setting(field) end
    local function Set(value) return Rows.Edit(skin, TOGGLES[field] or field, field, value) end
    if TOGGLES[field] then return Kit.Row("toggle", TOGGLES[field], "theme.tooltipLayout." .. field, builderSection, Get, Set) end
    if TEXTURES[field] then
        return Kit.Row("dropdown", TEXTURES[field], "theme.tooltipLayout." .. field, builderSection, Get,
            function(value) return Rows.Edit(skin, TEXTURES[field], field, value) end,
            function() return P.TextureValues(card and card.Setting(field)) end)
    end
    local choice = CHOICES[field]
    if choice then
        return Kit.Row("dropdown", choice[1], "theme.tooltipLayout." .. field, builderSection, Get,
            function(value) return Rows.Edit(skin, choice[1], field, value) end, Kit.Values(choice[2], choice[3]))
    end
    if field == "unitHealthTextFont" or field == "unitPowerTextFont" then
        return Kit.Row("dropdown", "Font", "theme.tooltipLayout." .. field, builderSection, Get,
            function(value) return Rows.Edit(skin, "Font", field, value) end,
            function() return P.FontValues(card and card.Setting(field), "Blizzard") end)
    end
    if field == "paletteDirection" then
        return Kit.Row("dropdown", "Gradient direction", "theme.tooltipLayout." .. field, builderSection,
            function() return card.Setting(field):lower() end,
            function(value) return Rows.Edit(skin, "Gradient direction", field, value:upper()) end,
            Kit.Values({ "vertical", "horizontal", "down", "left" }, {
                vertical = "Gradient up", horizontal = "Gradient right", down = "Gradient down", left = "Gradient left" }))
    end
    if field == "borderWidth" or field == "unitHealthTextShadowOpacity" or field == "unitPowerTextShadowOpacity" then
        local label = field == "borderWidth" and "Tooltip frame thickness" or "Shadow opacity (%)"
        local row = Kit.Row("number", label, "theme.tooltipLayout." .. field, builderSection, Get,
            function(value) return Rows.Edit(skin, label, field, value) end)
        row.min, row.max = card.Range(field)
        row.step = field == "borderWidth" and 1 or 5
        return row
    end
    if PALETTE[field] then
        return ColorRow(skin, PALETTE[field], field, function() return skin.TooltipPalette.Color(field) end,
            function(...) return card.SetPaletteColor(field, ...) end)
    end
    if BAR_COLORS[field] then
        return ColorRow(skin, BAR_COLORS[field], field, function() return card.UnitBarColor(field) end,
            function(...) return card.SetUnitBarColor(field, ...) end)
    end
    if field == "headerColor" then return ColorRow(skin, "Tooltip header tint", field, card.HeaderColor, card.SetHeaderColor) end
    if field == "borderColor" then return ColorRow(skin, "Tooltip frame color", field, card.BorderColor, card.SetBorderColor) end
    for _, spec in ipairs(Rows.typeChoices) do
        if field == spec.id .. "Style" then return Rows.Type(skin, spec) end
    end
end

local function TextChoice(skin, row, field, prefix, shadow)
    local card, render = skin.ItemTooltipCard, prefix .. "Rendering"
    local get, set, need = row.get, row.set, shadow and 2 or 4
    local function Slug() return card.Setting(render) == P.Suite.FontRendering.SLUG end
    row.chooseRendering = true
    row.get = function()
        local value = get()
        if value == need and Slug() then return 3 end
        return value
    end
    row.set = function(value, anchor)
        if value ~= need or not Slug() then return set(value) end
        local apply = Kit.PendingChange(skin, row.label, "theme.tooltipLayout." .. field, function(mode)
            if not Slug() or not card.Set(render, mode == "SHARP" and 2 or 1) then return false end
            return get() == value or card.Set(field, value)
        end)
        return P.FontEditing.ChooseRendering(anchor, apply)
    end
end

function Rows.Card(skin, field, sectionId)
    if not (skin and skin.ItemTooltipCard) then return nil end
    local row = CardRow(skin, field)
    if row then
        row.sectionId = sectionId or row.sectionId
        local prefix = field:match("^(unit%a+Text)Shadow$") or field:match("^(unit%a+Text)Outline$")
        if prefix then TextChoice(skin, row, field, prefix, field:match("Shadow$")) end
        if row.kind == "dropdown" and not row.previewSample then
            row.previewSample = function(value) P.TooltipPreview.Try(field, value) end
        end
    end
    return row
end

-- The color picker's target of a color row. The title's text is always drawn opaque: no opacity for it.
function Rows.ColorTarget(skin, field, sectionId)
    local row, card = Rows.Card(skin, field, sectionId), skin and skin.ItemTooltipCard
    if not row then return nil end
    local target = P.SkinColorTarget(skin, row)
    target.hasOpacity = field ~= "titleColor"
    target.captureState = function() return card.CaptureColor(field) end
    target.restoreState = function(saved)
        if card.RestoreColor(saved) then P.Refresh() end
    end
    return target
end
