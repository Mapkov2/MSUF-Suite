local _, P = ...
local Suite, M, W, T, Tr, HM = P.Suite, P.M, P.W, P.T, P.Tr, P.HM
local PAGE = "suite_skin"
local format = string.format
local Button = P.SkinSearchButton
local Kit = P.SkinPageKit
local Engine, Change, Values = Kit.Engine, Kit.Change, Kit.Values
local Row, Section = Kit.Row, Kit.Section
local SkinColorRow, ConfigRow = Kit.SkinColorRow, Kit.ConfigRow
local SkinUtilityButtons

local CATEGORY_LABELS = {
    character = "Character and equipment", inventory = "Bags and bank",
    npc = "Merchants and NPCs", quest = "Quests and gossip",
    social = "Social, mail and guild", group = "Group Finder and PvE",
    profession = "Professions and crafting", economy = "Auction and economy",
    journal = "Collections and journals", map = "Map interfaces",
    calendar = "Calendar", utility = "Utility windows and dialogs",
    ["item-service"] = "Item services and upgrades", expansion = "Expansion interfaces",
    housing = "Housing interfaces", hud = "Blizzard HUD and alerts",
    tutorial = "Tutorials and help overlays",
}
local MICRO_PRESET_LABELS = {
    forever = "MSUF Forever", modern = "Midnight Blue", midnightDark = "Midnight Dark",
    blizzard = "Blizzard original",
}
local BAR_MATERIAL_LABELS = {
    modern = "Midnight Blue", midnightDark = "Midnight Dark",
    forever = "MSUF Forever", theme = "Same as Suite style",
}

------------------------------------------------------------------ Micro Bar
local MICRO_PRESETS = { "modern", "midnightDark", "forever", "blizzard" }

local function MicroOption(skin, label, key)
    return function(value)
        Change(skin, label, "micro." .. key, function() return skin.MicroMenuSkin.SetOption(key, value) end)
    end
end

-- "Never" turns the bar off: every other Micro Bar row stays visible but inert until it shows again.
local MICRO_OFF = "Show Micro Bar is set to Never, so the Micro Bar is off."
local function MicroOff(skin)
    if skin.DB.icons.microMenu.visibility == "never" then return MICRO_OFF end
end

local function GateMicroRows(skin, rows, first)
    local off = function() return MicroOff(skin) end
    for index = first, #rows do rows[index].unavailable = off end
    return rows
end

local function MicroRows(skin)
    local settings = function() return skin.DB.icons.microMenu end
    return GateMicroRows(skin, {
        Row("toggle", "Style the Micro Bar", "skins.microMenu", "micro",
            function() return skin.DB.skins.microMenu end,
            function(value)
                Change(skin, "Micro Bar", "skins.microMenu",
                    function() return skin.Adapters.SetEnabled("microMenu", value) end)
            end),
        Row("toggle", "Micro Bar frame", "icons.microMenu.barFrame", "micro",
            function() return settings().barFrame ~= false end,
            MicroOption(skin, "Micro Bar frame", "barFrame")),
        Row("dropdown", "Bar direction", "icons.microMenu.orientation", "micro",
            function() return settings().orientation end,
            MicroOption(skin, "Micro Bar direction", "orientation"), Values(skin.MicroMenuOrientations)),
        Row("slider", "Buttons per line", "icons.microMenu.buttonsPerLine", "micro",
            function() return settings().buttonsPerLine end,
            MicroOption(skin, "Micro Bar buttons", "buttonsPerLine"),
            nil, 1, skin.Client and skin.Client.isForever and 14 or 13, 1),
        Row("slider", "Scale", "icons.microMenu.scale", "micro",
            function() return settings().scale end,
            MicroOption(skin, "Micro Bar scale", "scale"), nil, 0.5, 1.5, 0.05),
    }, 2)
end

local function MicroLoadRows(skin)
    local rows = {
        Row("dropdown", "Show Micro Bar", "icons.microMenu.visibility", "micro",
            function() return skin.DB.icons.microMenu.visibility end,
            MicroOption(skin, "Micro Bar visibility", "visibility"), Values(skin.MicroMenuVisibilityModes)),
    }
    for _, condition in ipairs(skin.MicroMenuLoadConditions) do
        local key, label = condition[1], condition[2]
        rows[#rows + 1] = Row("toggle", label, "icons.microMenu." .. key, "micro",
            function() return skin.DB.icons.microMenu[key] end,
            MicroOption(skin, format(Tr("Micro Bar %s"), Tr(label)), key))
    end
    return GateMicroRows(skin, rows, 2)
end

local function MicroHint(settings)
    if settings.visibility == "never" then return Tr(MICRO_OFF) end
    local preset = settings.preset
    local label = MICRO_PRESET_LABELS[preset] or preset == "custom" and "Custom" or "Other style"
    if settings.layoutMode == "owned" and settings.visibility == "mouseover" then
        return Tr("The Micro Bar appears on mouseover. Open MSUF Edit Mode to see and move it.")
    end
    local detail = preset == "blizzard" and settings.layoutMode ~= "owned"
        and "Blizzard's original Micro Bar and buttons. Use Blizzard Edit Mode to move it."
        or "MSUF looks use Suite glyphs and a player portrait. Blizzard keeps every button action and tooltip."
    return format(Tr("Selected: %s. %s"), Tr(label), Tr(detail))
end

-- Preset buttons, the selected preset's note and the Data Texts link: the
-- Micro Bar's microPresets editor (SkinningEditors.lua).
function Kit.MicroPresetExtra(ctx, skin)
    return function(body, y, width, prepare)
        local half = math.floor((width - 12) / 2)
        for index, style in ipairs(MICRO_PRESETS) do
            local button = Button(ctx, body, MICRO_PRESET_LABELS[style],
                16 + ((index - 1) % 2) * (half + 12), y - math.floor((index - 1) / 2) * 38, half, function()
                    Change(skin, format(Tr("Micro Bar %s"), Tr(MICRO_PRESET_LABELS[style])), "micro.preset",
                        function() return skin.MicroMenuSkin.ApplyPreset(style) end)
                end, nil, P.Meta(PAGE, "skin", "micro.preset." .. style, "action", "suite_skin_micro"))
            if button then
                HM.SetSearchTargetPrepare(button, prepare)
                M.TrackRefresh(ctx, function() W.SetControlEnabled(button, MicroOff(skin) == nil) end)
            end
        end
        local description = P.Text(body, "", 16, y - 72, width)
        local function RefreshMicroHint()
            description:SetText(MicroHint(skin.DB.icons.microMenu))
        end
        RefreshMicroHint()
        M.TrackRefresh(ctx, RefreshMicroHint)
        local descHeight = math.max(22, math.ceil(description:GetStringHeight() or 22))
        return P.DataTextPage.MicroMenuPresetLink(ctx, body, y - 82 - descHeight, width, prepare)
    end
end

-- { label, key, kind, values, min, max, step } of the detail rows.
local function MicroDetailSpecs(skin)
    return {
        { "Anchor on the bar", "layoutPoint", "dropdown", skin.MicroMenuPoints },
        { "Anchor on screen", "layoutRelativePoint", "dropdown", skin.MicroMenuPoints },
        { "Horizontal position", "layoutX", "slider", nil, -4096, 4096, 1 },
        { "Vertical position", "layoutY", "slider", nil, -4096, 4096, 1 },
        { "Layout engine", "layoutMode", "dropdown", skin.MicroMenuLayoutModes },
        { "Growth direction", "growth", "dropdown", skin.MicroMenuGrowthModes },
        { "Button spacing", "spacing", "slider", nil, -8, 16, 1 },
        { "Space around buttons", "padding", "slider", nil, 0, 16, 1 },
        { "Width", "layoutWidth", "slider", nil, 0, 800, 4 },
        { "Bar material", "barMaterial", "dropdown", skin.MicroMenuBarMaterials },
        { "Icon artwork", "iconStyle", "dropdown", skin.MicroMenuIconStyles },
        { "Icon colors", "tint", "dropdown", skin.MicroMenuTintModes },
        { "Button size", "buttonSize", "slider", nil, 20, 32, 1 },
        { "Glyph size", "iconSize", "slider", nil, 10, 28, 1 },
        { "Mouseover effect", "hoverStyle", "dropdown", skin.MicroMenuHoverStyles },
        { "Bar background", "barBackground", "toggle" },
        { "Bar border", "barBorder", "dropdown", { 0, 1, 2 } },
        { "Button backgrounds", "buttonBackground", "toggle" },
        { "Button borders", "buttonBorder", "dropdown", { 0, 1, 2 } },
        { "Bar and button shape", "shape", "dropdown", skin.MicroMenuShapes },
        { "Corner radius", "radius", "dropdown", skin.GeometryRadii },
        { "Normal icon opacity", "normalOpacity", "slider", nil, 0, 1, 0.05 },
        { "Mouseover icon opacity", "hoverOpacity", "slider", nil, 0, 1, 0.05 },
        { "Pressed icon opacity", "pressedOpacity", "slider", nil, 0, 1, 0.05 },
        { "Disabled icon opacity", "disabledOpacity", "slider", nil, 0, 1, 0.05 },
    }
end

-- A glyph needs 4 px of room inside its button; bigger glyphs grow the button.
local function SetMicroDetail(skin, key, value)
    if key == "iconSize" and value > (skin.DB.icons.microMenu.buttonSize or 28) - 4 then
        local required = math.min(32, math.floor(value + 4.5))
        if skin.MicroMenuSkin.SetOption("buttonSize", required) == false then return false end
    end
    return skin.MicroMenuSkin.SetOption(key, value)
end

-- The two anchor rows store point names: the 3x3 grid of the other pages (Menu/AnchorGrid.lua) maps each name to
-- its place, the labels are the Suite's anchor names.
local function AnchorGridMap()
    local map, labels = { pointOf = {}, valueAt = {}, extras = {}, extraOf = {} }, {}
    for index, point in ipairs(Suite.AnchorPoints) do
        map.pointOf[point], map.valueAt[index], labels[point] = index, point, Suite.AnchorLabels[index]
    end
    return map, labels
end

-- The style itself is chosen with the preset buttons in the Micro Bar section.
local function MicroDetailRows(skin)
    local details = {}
    local anchorMap, anchorLabels = AnchorGridMap()
    for _, spec in ipairs(MicroDetailSpecs(skin)) do
        local label, key, kind = spec[1], spec[2], spec[3]
        local anchor = spec[4] == skin.MicroMenuPoints
        local values = kind == "dropdown"
            and Values(spec[4], key == "barMaterial" and BAR_MATERIAL_LABELS or anchor and anchorLabels or nil) or nil
        local row = Row(kind, label, "icons.microMenu." .. key, "micro",
            function() return skin.DB.icons.microMenu[key] end,
            function(value)
                Change(skin, label, "micro." .. key, function() return SetMicroDetail(skin, key, value) end)
            end, values, spec[5], spec[6], spec[7])
        if anchor then row.anchorGrid = anchorMap end
        details[#details + 1] = row
    end
    return GateMicroRows(skin, details, 1)
end

-- The Micro Bar's rows for the editor's store; Reset is a header chip.
local function BuildMicroBar(ctx, _, skin)
    ctx.collect("micro", MicroRows(skin))
    ctx.collect("micro_load_conditions", MicroLoadRows(skin))
    ctx.collect("micro_details", MicroDetailRows(skin))
end
Kit.MicroHint = MicroHint

------------------------------------------------------------------ sections
-- The whole Skinning module: Blizzard windows and Suite windows together.
-- The Skinning page uses these functions for its switch.

function P.SetSkinningEnabled(value)
    local skin = Engine()
    return Change(skin, "Skinning", "enabled", function()
        if not skin.Adapters.SetMasterEnabled(value) then return false end
        if Suite.Suite.started then Suite.Suite.ApplyAll() end
        return true
    end)
end

-- The whole skin's switches (the Basics accordion before the editor).
local function BuildFrameBasics(ctx, _, skin)
    ctx.collect("frame_basic", {
        Row("toggle", "Enable Skinning", "enabled", "frame_basic", P.SkinningEnabled, P.SetSkinningEnabled),
        Row("toggle", "Skin Blizzard windows", "enabled.windows", "frame_basic",
            function() return skin.DB.blizzardWindowsEnabled ~= false end,
            function(value)
                Change(skin, "Skin Blizzard windows", "enabled.windows",
                    function() return skin.Adapters.SetBlizzardWindowsEnabled(value) end)
            end),
        Row("toggle", "Skin Suite windows and buttons", "suiteEnabled", "frame_basic",
            function() return Suite.Skin.enabled end,
            function(value)
                Change(skin, "Skin Suite windows", "suiteEnabled", function() return Suite.Skin.SetEnabled(value) end)
            end),
    })
end

local function BuildLook(ctx, b, skin)
    local looks, present, older = {}, { custom = true }, {}
    for _, key in ipairs(skin.LookOrder) do
        present[key] = true
        looks[#looks + 1] = { value = key, text = Tr(skin.LookPresets[key].label) }
    end
    for key, preset in pairs(skin.LookPresets) do
        if not present[key] then older[#older + 1] = { value = key, text = Tr(preset.label) } end
    end
    table.sort(older, function(left, right) return left.text < right.text end)
    for _, entry in ipairs(older) do looks[#looks + 1] = entry end
    looks[#looks + 1] = { value = "custom", text = Tr("Custom"), disabled = true }
    -- The palette reads "Same as style" while it is the look's own; a palette picked by hand turns the look
    -- custom, and a Style preset brings the same palette back (so that choice is shown, not picked).
    local paletteValues = { { value = "style", text = Tr("Same as style"), disabled = true } }
    for _, entry in ipairs(Values(skin.PaletteOrder, skin.PaletteLabels)) do paletteValues[#paletteValues + 1] = entry end
    paletteValues[#paletteValues + 1] = { value = "custom", text = Tr("Custom"), disabled = true }
    local function LookPalette()
        return P.SkinningStore.StylePalette(skin)
    end
    -- The section's three dots edit the whole skin palette; MSUF Colors lists
    -- the same colors under Suite skin.
    local paletteRows = {}
    for _, entry in ipairs(skin.ColorOrder or {}) do
        paletteRows[#paletteRows + 1] = SkinColorRow(skin, entry[1], skin.SourceText(entry[2]) or entry[1])
    end
    Section(ctx, b, "basic", "Choose a style",
        "When you change styles, you choose which individual looks to replace.", {
            Row("dropdown", "Style", "theme.look", "basic",
                function() return skin.DB.theme.look end,
                function(value)
                    local picker = P.SkinningLooks
                    return picker.Pick(skin, value, picker.dropdown, Kit.PendingChange(skin, "Style", "look", function(keep)
                        return picker.Apply(skin, value, keep)
                    end))
                end, looks),
            Row("dropdown", "Color palette", "theme.preset", "basic",
                function()
                    local preset = skin.DB.theme.preset
                    return preset == LookPalette() and "style" or preset
                end,
                function(value)
                    local palette = value == "style" and LookPalette() or value
                    Change(skin, "Color palette", "palette", function() return skin.Theme.ApplyPreset(palette) end)
                end, paletteValues),
        }, true, nil, paletteRows)
end

local HUD_TOGGLES = {
    { "Damage Meter windows", "damageMeterWindows" },
    { "Damage Meter rows", "damageMeterRows" },
    { "Damage Meter details", "damageMeterDetails" },
}

-- The Suite damage meter turns Blizzard's meter off, and the skin leaves it
-- alone then. Its section is built only while Blizzard's meter is in use.
local function BlizzardMeterInUse()
    return not P.S.OwnsBlizzardSurface("damageMeter")
end

-- Which meter the built page was made for; nil while no page is built.
local builtForBlizzardMeter

-- P.Refresh runs after every Suite change (module switch, profile, undo).
-- When the meter changes hands the page is rebuilt: at once while it is
-- shown, otherwise on its next visit.
function P.RefreshSkinPageShape()
    if builtForBlizzardMeter == nil or P.Combat() or BlizzardMeterInUse() == builtForBlizzardMeter then return end
    builtForBlizzardMeter = nil
    local rebuilt = M.activeKey == PAGE and M.RebuildPageKeepingScroll and M.RebuildPageKeepingScroll(PAGE)
    if not rebuilt and M.InvalidatePage then M.InvalidatePage(PAGE) end
end

local function BuildHUD(ctx, b, skin)
    local hud = {
        Row("toggle", "Style Blizzard damage meter", "skins.damageMeter", "hud",
            function() return skin.DB.skins.damageMeter end,
            function(value)
                Change(skin, "Blizzard damage meter", "skins.damageMeter",
                    function() return skin.Adapters.SetEnabled("damageMeter", value) end)
            end),
    }
    for _, spec in ipairs(HUD_TOGGLES) do
        local label, key = spec[1], spec[2]
        hud[#hud + 1] = Row("toggle", label, "hud." .. key, "hud",
            function() return skin.DB.hud[key] end,
            function(value)
                Change(skin, label, "hud." .. key, function()
                    skin.DB.hud[key] = value == true
                    skin.Adapters.Refresh("damageMeter")
                    skin.Registry.NotifyListeners("hud", key)
                    return true
                end)
            end)
    end
    Section(ctx, b, "hud", "Blizzard HUD",
        "Applies to Blizzard's damage meter.",
        hud, false)
end

local MATERIAL_SPECS = {
    { "Solid backgrounds", "solidSurfaces", "toggle" },
    { "Background texture", "solidTexture", "dropdown" },
    { "Window opacity", "shellOpacity", "slider", nil, 0.35, 1, 0.05 },
    { "Content opacity", "panelOpacity", "slider", nil, 0.35, 1, 0.05 },
    { "Controls opacity", "controlOpacity", "slider", nil, 0.35, 1, 0.05 },
    { "Border opacity", "borderOpacity", "slider", nil, 0, 1, 0.05 },
    { "Surface depth", "materialDepth", "slider", nil, 0, 1, 0.05 },
    { "Shaded surfaces", "gradient", "toggle" },
    { "Light direction", "gradientDirection", "dropdown", { "VERTICAL", "HORIZONTAL" } },
    { "Shading strength", "gradientStrength", "slider", nil, 0, 1, 0.05 },
}

local function BuildMaterial(ctx, b, skin)
    local material = {}
    for _, spec in ipairs(MATERIAL_SPECS) do
        ConfigRow(skin, material, "material", spec[1], "theme", spec[2], spec[3], spec[4], spec[5], spec[6], spec[7],
            skin.Theme.SetAppearance)
        local row = material[#material]
        if spec[2] == "solidSurfaces" then
            row.tooltip = Tr("Removes window and panel translucency for a solid, opaque look.")
        elseif spec[2] == "solidTexture" then
            row.values = function() return Kit.SolidTextureValues(skin) end
            row.unavailable = function()
                if not skin.DB.theme.solidSurfaces then return Tr("Solid backgrounds") .. "  ·  " .. Tr("Off") end
            end
        elseif spec[2] == "shellOpacity" or spec[2] == "panelOpacity" or spec[2] == "controlOpacity" then
            row.unavailable = function()
                if skin.Theme.IsAllSolidSurfaces() then return Tr("Disabled while Solid backgrounds is on.") end
            end
        elseif spec[2] == "gradientDirection" or spec[2] == "gradientStrength" then
            row.unavailable = function()
                if not skin.DB.theme.gradient then return Tr("Requires shaded surfaces.") end
            end
        end
    end
    Section(ctx, b, "material", "Glass and surfaces",
        "Adjust the glass effect while keeping your colors and window coverage.", material, true)
end

local function BuildShape(ctx, b, skin)
    local shape = {}
    for _, spec in ipairs({
        { "Window corners", "family", skin.GeometryFamilies },
        { "Button corners", "controlShape", skin.ControlShapes },
        { "Corner radius", "radius", skin.GeometryRadii },
        { "Outline thickness", "border", skin.GeometryBorders },
    }) do
        ConfigRow(skin, shape, "shape", spec[1], "geometry", spec[2], "dropdown", spec[3], nil, nil, nil,
            skin.Theme.SetGeometry)
    end
    Kit.AddWindowRoundingRows(shape, skin)
    ConfigRow(skin, shape, "shape", "Hover highlight", "theme", "hoverStyle", "dropdown", skin.HoverStyles,
        nil, nil, nil, skin.Theme.SetAppearance)
    ConfigRow(skin, shape, "shape", "Hover strength", "theme", "hoverIntensity", "slider", nil,
        0, 1, 0.05, skin.Theme.SetAppearance)
    ConfigRow(skin, shape, "shape", "Flat Blizzard activity buttons", "theme", "flatBlizzardButtons", "toggle", nil,
        nil, nil, nil, skin.Theme.SetAppearance)
    shape[#shape].tooltip = Tr(
        "Replaces Blizzard's illustrated activity buttons (such as PvP queues) with flat themed buttons.")
    shape[#shape + 1] = Row("toggle", "Menu animations", "theme.menuAnimations", "shape",
        function() return skin.DB.theme.menuAnimations ~= false end,
        function(value) Change(skin, "Menu animations", "theme.menuAnimations",
            function() return skin.Theme.SetAppearance("menuAnimations", value) end) end)
    Kit.AddWindowAnimationRow(shape, skin)
    ConfigRow(skin, shape, "shape", "Window outline", "theme", "windowOutline", "slider", nil,
        0, 10, 1, skin.Theme.SetAppearance)
    shape[#shape].outlineOverview = "suite.skin.windowOutline"
    ConfigRow(skin, shape, "shape", "Match tooltip border", "theme", "windowOutlineMatchTooltip", "toggle", nil,
        nil, nil, nil, skin.Theme.SetAppearance)
    shape[#shape + 1] = Kit.SkinColorRow(skin, "windowOutline", "Outline color")
    shape[#shape + 1] = Row("toggle", "Dim background for dropdowns", "theme.dropdownDimming", "shape",
        function() return skin.DB.theme.dropdownDimming ~= false end,
        function(value) Change(skin, "Dim background for dropdowns", "theme.dropdownDimming",
            function() return skin.Theme.SetAppearance("dropdownDimming", value) end) end)
    shape[#shape + 1] = Row("toggle", "Dim inactive windows", "theme.windowFocusDimming", "shape",
        function() return skin.DB.theme.windowFocusDimming ~= false end,
        function(value) Change(skin, "Dim inactive windows", "theme.windowFocusDimming",
            function() return skin.Theme.SetAppearance("windowFocusDimming", value) end) end)
    Kit.AddScrollRows(shape, skin)
    shape[#shape + 1] = Row("toggle", "Readable values and status symbols", "theme.readableValues", "shape",
        function() return skin.DB.theme.readableValues == true end,
        function(value) Change(skin, "Readable values and status symbols", "theme.readableValues",
            function()
                if not skin.Theme.SetAppearance("readableValues", value) then return false end
                P.S.RefreshReadableValues()
                return true
            end) end)
    shape[#shape + 1] = Row("toggle", "Reduced motion", "theme.reduceMotion", "shape",
        function() return skin.DB.theme.reduceMotion == true end,
        function(value) Change(skin, "Reduced motion", "theme.reduceMotion",
            function() return skin.Theme.SetAppearance("reduceMotion", value) end) end)
    Section(ctx, b, "shape", "Corners and hover", "Window shape, button shape, outlines and mouseover feedback.", shape, false)
end

local FONT_TOGGLES = {
    { "Chat and Communities", "applyChat", "SetApplyChat" },
    { "Quest, mail and combat text", "includeSpecial", "SetIncludeSpecial" },
}

-- Typography.GetStatus().error: why the chosen font is not in use.
local FONT_PROBLEMS = {
    ["invalid-path"] = "The chosen font was not found, so Blizzard text keeps its own font.",
    ["font-unavailable"] = "The game could not use the chosen font, so Blizzard text keeps its own font.",
}
local FONT_PROBLEM_UNKNOWN = "The chosen font could not be applied."

-- The line under the font controls; blank while the font works.
function Kit.FontStatusLine(ctx, body, skin, y, width)
    local line = P.Text(body, "", 16, y, width, T.colors.danger)
    M.TrackRefresh(ctx, function()
        local problem = skin.Typography.GetStatus().error
        P.SetTranslatedText(line, problem and Tr(FONT_PROBLEMS[problem] or FONT_PROBLEM_UNKNOWN) or "")
    end)
    return y - 30
end

local function BuildFonts(ctx, b, skin)
    local fonts = {
        Row("toggle", "Override Blizzard fonts", "font.enabled", "fonts",
            function() return skin.DB.typography.enabled end,
            function(value)
                Change(skin, "Blizzard fonts", "font.enabled", function() return skin.Typography.SetEnabled(value) end)
            end),
    }
    local function FontValues()
        local values = {}
        for _, key in ipairs(skin.Typography.GetSelectionValues()) do
            values[#values + 1] = { value = key, text = skin.Typography.GetSelectionLabel(key),
                fontPath = skin.Typography.GetSelectionPath(key) }
        end
        return values
    end
    fonts[#fonts + 1] = Row("dropdown", "Font", "font.face", "fonts", skin.Typography.GetSelection,
        function(value)
            Change(skin, "Blizzard font", "font.face", function() return skin.Typography.SetSelection(value) end)
        end, FontValues)
    for _, spec in ipairs(FONT_TOGGLES) do
        local label, key, setter = spec[1], spec[2], spec[3]
        fonts[#fonts + 1] = Row("toggle", label, "font." .. key, "fonts",
            function() return skin.DB.typography[key] end,
            function(value)
                Change(skin, label, "font." .. key, function() return skin.Typography[setter](value) end)
            end)
    end
    -- A text field in the editor (SkinningEditors.lua), with the font status line.
    fonts[#fonts + 1] = Row("textinput", "Custom font path", "font.path", "fonts",
        function() return skin.DB.typography.customPath or "" end,
        function(value)
            Change(skin, "Custom font path", "font.path", function() return skin.Typography.SetCustomPath(value or "") end)
        end)
    Section(ctx, b, "fonts", "Fonts", "Blizzard keeps its text sizes and outlines.", fonts, false)
end

function Kit.WindowActionUnavailable(skin, key)
    local options = skin.DB.icons.windowActions
    local style, closeStyle = options.style, options.closeStyle or "bare"
    if closeStyle == "global" then closeStyle = style end
    if key == "surfaceShape" or key == "surfaceRadius" or key == "surfaceInset" then
        if style ~= "soft" and style ~= "outline" and closeStyle ~= "soft" and closeStyle ~= "outline" then
            return Tr("Requires the Soft or Outline window action style.")
        end
        if key == "surfaceRadius" and options.surfaceShape == "global" and skin.DB.geometry.controlShape == "pill" then
            return Tr("Requires rounded action buttons.")
        end
    elseif key == "closeGlyphSize" and closeStyle == "native" then
        return Tr("Choose a custom close X style to change its glyph.")
    elseif key == "glyphSize" and style == "native" then
        return Tr("Choose a custom window action style to change its glyphs.")
    elseif style == "native" and closeStyle == "native" then
        return Tr("Choose a custom window action or close X style to change the glyphs.")
    end
end

local function BuildIcons(ctx, b, skin)
    local icons = Kit.GripRows(skin)
    for _, spec in ipairs({
        { "Window action style", "style", "dropdown", skin.WindowActionStyles },
        { "Close X style", "closeStyle", "dropdown", skin.WindowCloseStyles },
        { "Maximize/minimize symbols", "glyphMode", "dropdown", skin.WindowActionGlyphModes },
        { "Line weight", "weight", "dropdown", skin.WindowActionWeights },
        { "Maximize/minimize size", "glyphSize", "slider", nil, 8, 18, 1 },
        { "Close X size", "closeGlyphSize", "slider", nil, 6, 18, 1 },
        { "Action button shape", "surfaceShape", "dropdown", skin.WindowActionShapes },
        { "Action corner radius", "surfaceRadius", "dropdown", skin.GeometryRadii },
        { "Visual inset", "surfaceInset", "slider", nil, 0, 6, 1 },
        { "Glyph X", "glyphOffsetX", "slider", nil, -4, 4, 1 },
        { "Glyph Y", "glyphOffsetY", "slider", nil, -4, 4, 1 },
        { "Idle glyph opacity", "opacity", "slider", nil, 0.35, 1, 0.05 },
    }) do
        local label, key, kind = spec[1], spec[2], spec[3]
        local row = Row(kind, label, "icons.windowActions." .. key, "icons",
            function() return skin.DB.icons.windowActions[key] end,
            function(value)
                Change(skin, label, "icons.windowActions." .. key,
                    function() return skin.WindowActionSkin.SetOption(key, value) end)
            end,
            kind == "dropdown" and Values(spec[4]) or nil, spec[5], spec[6], spec[7])
        if key ~= "style" and key ~= "closeStyle" and key ~= "glyphMode" then
            row.unavailable = function() return Kit.WindowActionUnavailable(skin, key) end
        end
        icons[#icons + 1] = row
    end
    for _, spec in ipairs({
        { "Item icon border", "iconBorderStyle", "dropdown", skin.IconBorderStyles },
        { "Item border thickness", "iconBorderThickness", "slider", nil, 1, 3, 1 },
        { "Space around item icon", "iconBorderPadding", "slider", nil, 0, 3, 1 },
        { "Item border opacity", "iconBorderOpacity", "slider", nil, 0, 1, 0.05 },
    }) do
        ConfigRow(skin, icons, "icons", spec[1], "theme", spec[2], spec[3], spec[4], spec[5], spec[6], spec[7],
            skin.Theme.SetAppearance)
    end
    Section(ctx, b, "icons", "Window buttons and icon borders",
        "Close, expand and minimize symbols plus item borders.", icons, false)
end

local function BuildWindowControls(ctx, b, skin)
    Section(ctx, b, "window_controls", "Window position, size and minimize",
        "Drag the top edge to move a window or the bottom-right grip to resize it.", {
            Row("toggle", "Move, resize and minimize Blizzard windows", "windowControls.enabled", "window_controls",
                function() return skin.DB.windowControls.enabled end,
                function(value)
                    Change(skin, "Blizzard window controls", "windowControls.enabled",
                        function() return skin.WindowControls.SetEnabled(value) end)
                end),
        }, false)
end

-- Micro Bar and damage meter adapters have their own sections above.
local function BuildWindows(ctx, b, skin)
    local windows = {}
    local order, definitions = skin.Adapters.GetDefinitions()
    for _, id in ipairs(order) do
        if id ~= "microMenu" and id ~= "damageMeter" then
            local definition = definitions[id]
            -- English: the row and its history entry translate it.
            local label = definition and definition.labelKey and skin.SourceText(definition.labelKey) or id
            windows[#windows + 1] = Row("toggle", label, "skins." .. id, "windows",
                function() return skin.DB.skins[id] end,
                function(value)
                    Change(skin, label, "skins." .. id, function() return skin.Adapters.SetEnabled(id, value) end)
                end)
            if id == "playerSpells" and Suite.Client.isForever then
                windows[#windows + 1] = Row("toggle", "Spells to Learn", "foreverSpellLearning", "windows",
                    function() return skin.DB.foreverSpellLearning ~= false end,
                    function(value)
                        Change(skin, "Spells to Learn", "foreverSpellLearning",
                            function() return skin.SpellLearning.SetEnabled(value) end)
                    end)
                -- Works also while Spells to Learn is off (its own level-up notice).
                windows[#windows + 1] = Row("toggle", "Trainer reminders on level-up", "foreverTrainerReminder", "windows",
                    function() return skin.DB.foreverTrainerReminder == true end,
                    function(value)
                        Change(skin, "Trainer reminders on level-up", "foreverTrainerReminder",
                            function() return skin.SpellLearning.SetTrainerNotice(value) end)
                    end)
            end
        end
    end
    Kit.AddAlertRows(windows, skin)
    Section(ctx, b, "windows", "Blizzard windows",
        "", windows, false)
end

local function BuildCoverage(ctx, b, skin)
    local categories = {}
    for _, item in ipairs(skin.GenericWindows.GetCategories()) do
        local id = item.id
        categories[#categories + 1] = Row("toggle", CATEGORY_LABELS[id] or id,
            "coverage." .. id, "coverage", function() return skin.DB.skinCategories[id] end,
            function(value)
                Change(skin, format(Tr("Skin %s"), Tr(CATEGORY_LABELS[id] or id)), "coverage." .. id,
                    function() return skin.GenericWindows.SetCategoryEnabled(id, value) end)
            end)
    end
    Section(ctx, b, "coverage", "Window categories",
        "Narrow general Blizzard window coverage by category.", categories, false)
end

-- Restore the installed skin and global look, keeping switches and other pages' custom styles.
local function ResetSkinProfile(skin)
    local enabled, windowsEnabled = skin.DB.enabled, skin.DB.blizzardWindowsEnabled
    local characterDetails, characterStats = skin.DB.characterDetails, skin.DB.characterStats
    local theme = skin.DB.theme
    skin.Database.ResetAll(Suite.SuiteProfiles.PageSkinDefaults(skin))
    skin.DB.theme.nativeSystemChatColor = theme.nativeSystemChatColor
    skin.DB.theme.tooltipLayout, skin.DB.theme.itemTooltipStyle = theme.tooltipLayout, theme.itemTooltipStyle
    skin.DB.enabled, skin.DB.blizzardWindowsEnabled = enabled, windowsEnabled
    skin.DB.characterDetails, skin.DB.characterStats = characterDetails, characterStats
    P.S.ApplyGlobalLook(skin.DB.theme.look, true)
    skin.Typography.ApplyConfigured()
    skin.Adapters.ApplyAll()
    skin.Registry.RefreshAll()
    skin.Registry.NotifyListeners("theme", "reset")
    return true
end
P.ResetSkinPage = function()
    local skin = Engine()
    if not skin or P.Combat() then return false end
    local suiteWindows = Suite.Skin.enabled
    if not ResetSkinProfile(skin) then return false end
    return Suite.Skin.SetEnabled(suiteWindows)
end

-- "Restore chat colors": a chat category the skin themes gets its recorded
-- original back, or Blizzard's default while it shows the skin's colour;
-- every other category keeps the player's colour (MSUF_Suite/Integrations/
-- MapkoSkin.lua). The only recovery of a chat colour the skin may have left
-- behind. It asks first and names every category it changes, and Yes changes
-- no other; refused in combat.
local CHAT_CATEGORY_NAMES = { SYSTEM = "System messages", MONSTER_SAY = "NPC speech", MONSTER_PARTY = "NPC party chat" }
local function RestoreQuestion(plan)
    local lines, asked = { Tr("Restore these chat colors?"), "" }, {}
    for _, step in ipairs(plan) do
        asked[step.chatType] = true
        local name = Tr(CHAT_CATEGORY_NAMES[step.chatType])
        lines[#lines + 1] = format(Tr(step.recorded and "%s: back to the color it had before the skin"
            or "%s: back to Blizzard's default color"), name)
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = Tr("Your other chat colors stay as they are.")
    return table.concat(lines, "\n"), asked
end
function P.RestoreChatColors()
    if P.Combat() then return false end
    local plan = Suite.Skin.ChatColorRestorePlan()
    if #plan == 0 then
        if M.ShowStatusFeedback then
            M.ShowStatusFeedback(Tr("No chat color needs restoring: none shows the skin's color, and none was recorded."),
                "ok", 2)
        end
        return true
    end
    local question, asked = RestoreQuestion(plan)
    P.Confirm("restore-chat-colors", question,
        function()
            -- ok, written, failed; or false and a refusal reason ("combat").
            local ok, written = Suite.Skin.RestoreChatColors(asked)
            if not M.ShowStatusFeedback then return end
            if ok then
                M.ShowStatusFeedback(Tr("Chat colors restored"), "ok", 1.5)
            elseif type(written) ~= "number" then
                -- Refused before any write: combat began after the question.
                M.ShowStatusFeedback(Tr(written == "combat" and "Finish combat first."
                    or "Chat colors could not be restored"), "warning", 2)
            elseif written == 0 then
                M.ShowStatusFeedback(Tr("Chat colors could not be restored"), "warning", 2)
            else
                M.ShowStatusFeedback(Tr("Some chat colors could not be restored"), "warning", 2)
            end
        end, Tr("Restore"), Tr("Cancel"))
    return true
end

-- "Save setup as…" and "Restore chat colors" need neither the skin engine
-- nor the Skin addon: this page builds them in every state (Basics,
-- the engine-unavailable Basics, the notice while the Skin addon is off),
-- and search always finds them (suiteAlways, Menu/Search.lua).
local MAINTENANCE_ACTIONS = {
    { label = "Save setup as…", key = "maintenance.saveSetup", run = function() return P.SaveSetupAs() end },
    { label = "Restore chat colors", key = "maintenance.restoreChatColors", run = function() return P.RestoreChatColors() end },
}
SkinUtilityButtons = function(ctx, body, y, width, sectionId)
    for _, action in ipairs(MAINTENANCE_ACTIONS) do
        local meta = P.Meta(PAGE, "skin", action.key, "action", sectionId)
        meta.suiteAlways = true
        Button(ctx, body, action.label, 16, y, width, action.run, function() return not P.Combat() end, meta)
        y = y - 34
    end
    return y
end

-- Basics without the skin engine: its notice, then the maintenance actions.
local function BuildBasicsWithoutEngine(ctx, b, notice)
    Section(ctx, b, "frame_basic", "Basics", notice, {}, true, function(body, y, width)
        return SkinUtilityButtons(ctx, body, y, width, "suite_skin_frame_basic") - 6
    end)
end

-- Every row of the page for the Skinning editor's store (SkinningStore.lua):
-- ctx.collect(sectionId, rows, contextRows), no widgets. The Blizzard damage
-- meter's rows are always there; its part shows while Blizzard's meter is in use.
function Kit.CollectRows(ctx, skin)
    local b = {}
    BuildFrameBasics(ctx, b, skin)
    BuildLook(ctx, b, skin)
    BuildMicroBar(ctx, b, skin)
    BuildHUD(ctx, b, skin)
    BuildMaterial(ctx, b, skin)
    BuildShape(ctx, b, skin)
    BuildFonts(ctx, b, skin)
    BuildIcons(ctx, b, skin)
    BuildWindowControls(ctx, b, skin)
    BuildWindows(ctx, b, skin)
    P.BuildSkinQuestLogSection(ctx, b, skin)
    BuildCoverage(ctx, b, skin)
    P.BuildSkinAddonSection(ctx, b, skin)
end

-- MSUF's sidebar search: the Character page's skin rows, the editor's rows
-- from its registry (found before the engine loads), the maintenance actions
-- (also while the Skin addon is off) and the tooltip rows.
function P.SkinSearchRows(checkpoint)
    local ctx, b = { searchRows = {}, searchCheckpoint = checkpoint }, {}
    local skin = _G.MapkoSkin
    local loaded = skin and skin.addonName == "MSUF_Suite_Skin" and skin.DB and skin.Theme
    Kit.BuildCharacter(ctx, b)
    local enabled = Suite.Client.AddOnEnabled("MSUF_Suite_Skin")
    if enabled then P.SkinningEditor.AppendSearchRows(ctx.searchRows, checkpoint) end
    SkinUtilityButtons(ctx, nil, 0, 720, enabled and "suite_skin_frame_basic" or nil)
    P.BuildTooltipSearchRows(ctx, b, loaded and Suite.Tooltips or nil)
    if loaded then Kit.RefreshButton(ctx, nil, skin) end
    return ctx.searchRows
end
Kit.SkinUtilityButtons = function(...) return SkinUtilityButtons(...) end

local combatWatcher
local function FlushCombatPages()
    if not combatWatcher or P.Combat() then return end
    combatWatcher:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local active = M.activeKey
    local rebuild = active and combatWatcher.pages[active]
    wipe(combatWatcher.pages)
    if rebuild and M.InvalidatePage and M.SelectPage then
        M.InvalidatePage(active)
        M.SelectPage(active)
    end
end
local function OnCombatEndEvent()
    if Suite.IsCombatLocked() then return end
    if P.Combat() and Suite.CombatGate then return Suite.CombatGate.RunOrDefer("options:appearance-combat-end", FlushCombatPages) end
    FlushCombatPages()
end
local function WatchCombatEnd(pageKey)
    if not combatWatcher then
        combatWatcher = CreateFrame("Frame")
        combatWatcher.pages = {}
        combatWatcher:SetScript("OnEvent", OnCombatEndEvent)
    end
    combatWatcher.pages[pageKey] = true
    combatWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
end
Kit.WatchCombatEnd = WatchCombatEnd
local function Build(ctx)
    local skin = Engine()
    if not skin then
        local b = W.PageBuilder(ctx)
        if P.Combat() then WatchCombatEnd(PAGE) end
        -- The chat colors the skin themes outlive the engine.
        BuildBasicsWithoutEngine(ctx, b, P.Combat() and "Settings will load automatically once combat ends."
            or "The Suite skin engine did not load. Check that \"MSUF Suite - Skinning\" is on and up to date in the AddOn list, then reload.")
        -- Suite modules shown here keep their settings without the engine.
        P.QoLOwners.Build(ctx, b, PAGE)
        return
    end
    builtForBlizzardMeter = BlizzardMeterInUse()
    -- Parts | Preview | Inspector on the shared editor shell (SkinningEditor.lua).
    return P.SkinningEditor.Build(ctx, skin)
end

-- The Skin addon is off in Blizzard's AddOn list: below the notice
-- (Menu/Register.lua), from y down; returns the next free y.
local function BuildNotice(ctx, y)
    return SkinUtilityButtons(ctx, ctx.wrapper, y, math.max(240, (ctx.width or 720) - 32), nil)
end

P.RegisterPage({ key = PAGE, label = "Skinning", title = "Skinning", build = Build, notice = BuildNotice, icon = { 4, 1 },
    nav = "style", navOrder = 1,
    aliases = { "suite_skin", "mapkoskin", "skinning" } })
