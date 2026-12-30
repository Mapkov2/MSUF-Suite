local _, NS = ...

local Theme = {}
NS.Theme = Theme

local unpack, Registry = unpack, NS.Registry
local Clamp = NS.Clamp
local IsListed = NS.IsListed
local microColorSources = NS.MicroColorSources
local materials, defaultPanelMaterial = NS.Materials, NS.Materials.panel
local defaultTheme, defaultColors = NS.Defaults.theme, NS.Defaults.theme.colors
local defaultText = defaultColors.text
local presetOverrides, baseColors = NS.PresetOverrides, NS.BaseColors

local WHITE = { 1, 1, 1 }

local cachedClassToken, cachedClassName, cachedClassColor

local function Mix(first, second, amount)
    return Clamp(first + (second - first) * amount, 0, 1)
end

-- A new color moved from r, g, b toward target by amount.
local function Blend(r, g, b, target, amount, alpha)
    return { Mix(r, target[1], amount), Mix(g, target[2], amount), Mix(b, target[3], amount), alpha }
end

local function LinearChannel(value)
    if value <= 0.03928 then return value / 12.92 end
    return ((value + 0.055) / 1.055) ^ 2.4
end

local function RelativeLuminance(r, g, b)
    return LinearChannel(r) * 0.2126
        + LinearChannel(g) * 0.7152
        + LinearChannel(b) * 0.0722
end

local function ContrastRatio(r, g, b, background)
    local foregroundLuminance = RelativeLuminance(r, g, b)
    local backgroundLuminance = RelativeLuminance(background[1], background[2], background[3])
    local lighter = math.max(foregroundLuminance, backgroundLuminance)
    local darker = math.min(foregroundLuminance, backgroundLuminance)
    return (lighter + 0.05) / (darker + 0.05)
end

local function BrightenForContrast(r, g, b, background, minimum)
    if ContrastRatio(r, g, b, background) >= minimum then
        return r, g, b
    end

    local low, high = 0, 1
    for _ = 1, 10 do
        local amount = (low + high) * 0.5
        local testR, testG, testB = Mix(r, 1, amount), Mix(g, 1, amount), Mix(b, 1, amount)
        if ContrastRatio(testR, testG, testB, background) >= minimum then
            high = amount
        else
            low = amount
        end
    end
    return Mix(r, 1, high), Mix(g, 1, high), Mix(b, 1, high)
end

-- Reads a Blizzard class color: a ColorMixin or a RAID_CLASS_COLORS entry.
local function ReadColor(color)
    if type(color) ~= "table" then return nil end
    local r, g, b, a = color.r, color.g, color.b, color.a
    if (type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number")
        and type(color.GetRGBA) == "function" then
        r, g, b, a = color:GetRGBA()
    end
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
        return nil
    end
    return Clamp(r, 0, 1), Clamp(g, 0, 1), Clamp(b, 0, 1), Clamp(type(a) == "number" and a or 1, 0, 1)
end

local function ResolvePlayerClassColor(refresh)
    if refresh then
        cachedClassToken, cachedClassName, cachedClassColor = nil, nil, nil
    end
    if cachedClassColor then
        return cachedClassColor[1], cachedClassColor[2], cachedClassColor[3], cachedClassColor[4],
            cachedClassToken, cachedClassName
    end

    local className, classToken = UnitClass("player")
    local r, g, b, a
    if classToken then
        r, g, b, a = ReadColor(C_ClassColor.GetClassColor(classToken))
        if not r then r, g, b, a = ReadColor(RAID_CLASS_COLORS[classToken]) end
    end
    if not r then
        local fallback = NS.BaseColors.accent
        r, g, b, a = fallback[1], fallback[2], fallback[3], fallback[4]
    end

    cachedClassToken = type(classToken) == "string" and classToken or "UNKNOWN"
    cachedClassName = type(className) == "string" and className or "Player"
    cachedClassColor = { r, g, b, a }
    return r, g, b, a, cachedClassToken, cachedClassName
end

function Theme.GetPlayerClassColor(refresh)
    return ResolvePlayerClassColor(refresh == true)
end

function Theme.GetClassLookLabel()
    local _, _, _, _, _, className = ResolvePlayerClassColor(false)
    return NS.L["Class: %s"]:format(className)
end

-- Midnight base with increasing class tint. Entries are key, amount and optional alpha.
local CLASS_TINTS = {
    { "background", 0.035 }, { "ink", 0.045 }, { "surface", 0.065 }, { "raised", 0.100 },
    { "card", 0.075 }, { "popup", 0.025 }, { "input", 0.030 }, { "buttonFill", 0.100 },
    { "buttonFillAlt", 0.065 }, { "buttonBorder", 0.480, 0.90 }, { "iconBorder", 0.480, 0.92 },
    { "rim", 0.420, 0.90 }, { "border", 0.480, 0.90 }, { "borderSoft", 0.280, 0.76 },
}

function Theme.BuildClassPalette(refresh)
    local r, g, b = ResolvePlayerClassColor(refresh == true)
    local defaults = NS.BaseColors
    local palette = {}
    for index = 1, #CLASS_TINTS do
        local key, amount, alpha = CLASS_TINTS[index][1], CLASS_TINTS[index][2], CLASS_TINTS[index][3]
        local source = defaults[key]
        palette[key] = { Mix(source[1], r, amount), Mix(source[2], g, amount), Mix(source[3], b, amount), alpha or source[4] }
    end

    local dark = defaults.background
    palette.blue = Blend(r, g, b, dark, 0.48, 1)
    palette.accent = { r, g, b, 1 }
    palette.accentBright = Blend(r, g, b, WHITE, 0.22, 1)
    palette.hover = Blend(r, g, b, dark, 0.76, 0.96)
    palette.pressed = Blend(r, g, b, dark, 0.52, 1)
    palette.active = Blend(r, g, b, dark, 0.58, 0.96)
    palette.blizzardArrow = { r, g, b, 1 }
    palette.blizzardExpand = { r, g, b, 1 }
    palette.blizzardExpandPressed = { r, g, b, 1 }
    palette.blizzardExpandHover = { r, g, b, 1 }
    palette.checkmark = { r, g, b, 1 }
    palette.blizzardClose = Blend(r, g, b, WHITE, 0.22, 1)
    palette.blizzardClosePressed = { r, g, b, 1 }
    palette.blizzardCloseHover = Blend(r, g, b, WHITE, 0.38, 1)
    palette.blizzardCloseDisabled = Blend(r, g, b, dark, 0.72, 0.82)
    palette.accentAlt = Blend(r, g, b, WHITE, 0.12, 1)
    return palette
end

function Theme.BuildGlassPalette(refresh)
    local r, g, b = ResolvePlayerClassColor(refresh == true)
    local palette = NS.CopyValue(NS.PresetOverrides.glass)
    local dark = palette.background or { 0, 0, 0, 1 }
    local focusR, focusG, focusB = BrightenForContrast(r, g, b,
        palette.surface or dark, 4.6)

    -- Keep broad selected and pressed fills on the neutral Glass blue ramp.
    -- The player-class hue is reserved for lightweight focus, glyph and edge
    -- details, with dark class colors minimally lifted for readability.
    palette.accent = { focusR, focusG, focusB, 1 }
    palette.accentBright = Blend(focusR, focusG, focusB, WHITE, 0.32, 0.80)
    palette.hover = { focusR, focusG, focusB, 0.34 }
    palette.blizzardExpandPressed = { focusR, focusG, focusB, 1 }
    palette.blizzardExpandHover = Blend(focusR, focusG, focusB, WHITE, 0.32, 1)
    palette.checkmark = { focusR, focusG, focusB, 1 }
    palette.blizzardClose = Blend(focusR, focusG, focusB, WHITE, 0.32, 1)
    palette.blizzardClosePressed = { focusR, focusG, focusB, 1 }
    palette.blizzardCloseHover = Blend(focusR, focusG, focusB, WHITE, 0.46, 1)
    palette.blizzardCloseDisabled = Blend(focusR, focusG, focusB, dark, 0.76, 0.82)
    return palette
end

local function ResolvePaletteOverrides(paletteName, refreshDynamic, dynamicPalette)
    if dynamicPalette == "playerClassGlass" then
        return Theme.BuildGlassPalette(refreshDynamic)
    end
    if paletteName == "classColor" then
        return Theme.BuildClassPalette(refreshDynamic)
    end
    return NS.PresetOverrides[paletteName] or {}
end

-- Micro Bar preset names that always use a named palette's micro colors.
local microNamedPalettes = {
    modern = "midnight", midnightDark = "midnightDark", forever = "foreverGlass",
}
local lookMicroColors = { cleanModern = "cleanModern", classColor = false, modernUI2010 = "modernUI2010" }

local function CopyChannels(source, target)
    target[1], target[2], target[3], target[4] = source[1], source[2], source[3], source[4]
end

-- Install class RGB at login or profile/palette changes. Capture the underlying colors for later restoration.
local function ApplyClassColors(profile, capture)
    local theme = profile.theme
    local flags, colors = theme.classColors, theme.colors
    if type(flags) ~= "table" or type(colors) ~= "table" then return end
    local r, g, b
    for key, on in pairs(flags) do
        local color = on == true and colors[key]
        if color then
            if capture then
                theme.classColorBase = theme.classColorBase or {}
                theme.classColorBase[key] = theme.classColorBase[key] or {}
                CopyChannels(color, theme.classColorBase[key])
            end
            if not r then r, g, b = ResolvePlayerClassColor(false) end
            color[1], color[2], color[3] = r, g, b
        end
    end
end
Theme.ApplyClassColors = ApplyClassColors

-- Full palettes seed missing Micro Bar colors from their base roles.
local function InstallPalette(profile, overrides)
    local colors = NS.CopyValue(NS.BaseColors)
    for key, value in pairs(overrides) do colors[key] = NS.CopyValue(value) end
    for target, source in pairs(NS.MicroColorSources) do
        if not overrides[target] and colors[source] then colors[target] = NS.CopyValue(colors[source]) end
    end
    profile.theme.colors = colors
    ApplyClassColors(profile, true)
end

local function InstallLookValues(profile, look)
    for key, value in pairs(look.appearance or {}) do profile.theme[key] = value end
    for key, value in pairs(look.geometry or {}) do profile.geometry[key] = value end
end

local function AnyMicroClassColor(flags)
    for key, on in pairs(flags or {}) do
        if on == true and microColorSources[key] then return true end
    end
    return false
end

-- A complete look also brings its Micro Bar artwork. A class color stays on it: the named style waits (SetClassColor).
local function InstallMicroStyle(profile, look)
    local micro = profile.icons and profile.icons.microMenu
    local preset = NS.MicroMenuPresetValues[look.microStyle]
    if not micro or not preset then return end
    for _, key in ipairs(NS.MicroMenuLookKeys) do
        if preset[key] ~= nil then micro[key] = preset[key] end
    end
    local base, classed = profile.theme.classColorBase, AnyMicroClassColor(profile.theme.classColors)
    micro.preset = classed and "custom" or look.microStyle
    if base then base.microPreset = classed and look.microStyle or "" end -- a style probe has none
    NS.AlignRetailPanelMicroBar(micro)
end

local function InstallLook(profile, look, lookName)
    InstallPalette(profile, ResolvePaletteOverrides(look.palette, look.dynamicPalette ~= nil, look.dynamicPalette))
    InstallLookValues(profile, look)
    InstallMicroStyle(profile, look)
    profile.theme.preset = look.palette
    profile.theme.look = lookName
end
-- Prepare an installer profile without repainting or mutating the active one.
function Theme.StyleProfile(profile, lookName)
    local look = NS.LookPresets[lookName]
    if type(profile) ~= "table" or not look or not look.palette then return false end
    if type(profile.theme) ~= "table" or type(profile.geometry) ~= "table" then return false end
    if not NS.PresetOverrides[look.palette] then return false end
    InstallLook(profile, look, lookName)
    return true
end

local function GetColorTable(key)
    local db, pending = NS.DB, Registry and Registry.beforeColorFlush
    local theme = db and db.theme
    if pending and pending[key] and theme and pending.palette == theme.colors and NS.IsCombatLocked() then return pending[key] end
    local source = microColorSources[key]
    if source and db then
        local icons = db.icons
        local micro = icons and icons.microMenu
        local preset = micro and micro.preset
        if preset == "custom" and theme then
            local base, flags = theme.classColorBase, theme.classColors
            if base and not (flags and flags[key]) then preset = base.microPreset end
        end
        local paletteName = microNamedPalettes[preset]
        if preset == "modern" then
            local look = lookMicroColors[theme.look]
            if look ~= nil then paletteName = look end -- false uses the installed class tokens
        end
        if paletteName then
            local palette = presetOverrides[paletteName]
            return palette[key] or palette[source] or baseColors[key] or baseColors[source]
        end
    end
    local colors = theme and theme.colors
    return colors and colors[key] or defaultColors[key] or defaultText
end
Theme.GetColorTable = GetColorTable
function Theme.GetColor(key)
    local color = GetColorTable(key)
    return color[1], color[2], color[3], color[4]
end

-- Static surface gradients share at most two color objects per known material.
-- The exact channels cover in-place palette edits and changes of opacity.
-- Animated or caller-prepared colors keep their own previous value.
local materialGradients = {}
for _, material in pairs(materials) do materialGradients[material] = {} end

function Theme.ReuseColor(color, r, g, b, a, material, endpoint)
    if color and color.r == r and color.g == g and color.b == b and color.a == a then
        return color
    end
    local colors = material and materialGradients[material]
    if colors then
        color = colors[endpoint]
        if color and color.r == r and color.g == g and color.b == b and color.a == a then return color end
        color = CreateColor(r, g, b, a)
        colors[endpoint] = color
        return color
    end
    return CreateColor(r, g, b, a)
end

function Theme.GetMaterial(role)
    return materials[role] or defaultPanelMaterial
end

function Theme.IsAllSolidSurfaces()
    local theme = NS.DB and NS.DB.theme or defaultTheme
    if theme.solidSurfaces ~= true then return false end
    local scopes = theme.solidSurfaceScopes
    if type(scopes) ~= "table" then return true end
    for index = 1, #NS.SolidSurfaceScopes do
        if scopes[NS.SolidSurfaceScopes[index]] == false then return false end
    end
    return true
end

function Theme.IsSolidScope(scope)
    local theme = NS.DB and NS.DB.theme or defaultTheme
    if theme.solidSurfaces ~= true then return false end
    if scope == nil then return Theme.IsAllSolidSurfaces() end
    local scopes = theme.solidSurfaceScopes
    return type(scopes) ~= "table" or scopes[scope] ~= false
end

local function RefreshAndNotify(kind, key)
    NS.Registry.QueueRefresh()
    NS.Registry.NotifyListeners(kind, key)
    return true
end

function Theme.SetSolidSurfaceScope(scope, enabled)
    if NS.IsCombatLocked() or not NS.Safety.Public(enabled) or type(enabled) ~= "boolean" then return false end
    local theme = NS.DB.theme
    local scopes = theme.solidSurfaceScopes
    if type(scopes) ~= "table" then
        scopes = NS.CopyValue(NS.Defaults.theme.solidSurfaceScopes)
        theme.solidSurfaceScopes = scopes
    end
    if scope == "all" then
        for index = 1, #NS.SolidSurfaceScopes do scopes[NS.SolidSurfaceScopes[index]] = enabled end
    elseif IsListed(NS.SolidSurfaceScopes, scope) then
        scopes[scope] = enabled
    else
        return false
    end
    return RefreshAndNotify("appearance", "solidSurfaces")
end

function Theme.GetMaterialOpacity(material, scope)
    local db = NS.DB
    local theme = db and db.theme or defaultTheme
    if theme.solidSurfaces == true and Theme.IsSolidScope(scope) then return 1 end
    local kind = material and material.opacity or "panel"
    if kind == "shell" then return theme.shellOpacity end
    if kind == "control" then return theme.controlOpacity end
    return theme.panelOpacity
end

function Theme.GetBorderOpacity()
    return (NS.DB and NS.DB.theme or defaultTheme).borderOpacity
end

-- Hand edits preserve the look's modern Micro Bar colors through the installed tokens.
local function DetachLook()
    local theme, micro = NS.DB.theme, NS.DB.icons and NS.DB.icons.microMenu
    if lookMicroColors[theme.look] ~= nil then
        local base = theme.classColorBase
        if micro and micro.preset == "modern" then micro.preset = "custom" end
        if base and base.microPreset == "modern" then base.microPreset = "" end
    end
    -- Custom keeps the look's control shape as the one that counts as no hand edit (Geometry.LookControlShape).
    theme.lookControlShape = NS.Geometry.LookControlShape()
    theme.look = "custom"
end

-- A native row can be recycled while the picker repaint waits for combat
-- to end. Preserve the first RGBA for that batch. The outline is synchronous.
local function BeforeColorWrite(key)
    if key == "windowOutline" then return end
    local pending, palette = NS.Registry.beforeColorFlush, NS.DB.theme.colors
    if not pending or pending.palette ~= palette then
        pending = { palette = palette }
        NS.Registry.beforeColorFlush = pending
    end
    if not pending[key] then pending[key] = { Theme.GetColor(key) } end
end

local function WriteColor(key, r, g, b, a)
    BeforeColorWrite(key)
    local color = NS.DB.theme.colors[key]
    color[1] = math.max(0, math.min(1, tonumber(r) or color[1]))
    color[2] = math.max(0, math.min(1, tonumber(g) or color[2]))
    color[3] = math.max(0, math.min(1, tonumber(b) or color[3]))
    color[4] = math.max(0, math.min(1, tonumber(a) or color[4]))
end

local deferredColorKeys = {}
local function FlushDeferredColors()
    if NS.IsCombatLocked() then return end
    for key in pairs(deferredColorKeys) do
        deferredColorKeys[key] = nil
        NS.Registry.NotifyListeners("color", key)
    end
end
local function NotifyColorKey(key)
    if NS.Registry.NotifyListeners("color", key) == false then
        deferredColorKeys[key] = true
        NS.CombatGate.RunOrDefer("theme:color-notify", FlushDeferredColors)
    end
end
function Theme.NotifyColor(key, micro, previous, waiting)
    local notice, base = key, waiting and NS.DB.theme.classColorBase
    if base and base.microPreset ~= waiting then
        -- Compare while the waiting palette is active, then publish the final state to listeners.
        if waiting ~= "" then base.microPreset = waiting end
        if previous == "custom" and micro.preset == "custom" then
            local colors = NS.DB.theme.colors
            for token in pairs(microColorSources) do
                local a, b = GetColorTable(token), colors[token]
                if token ~= key and a ~= b and (a[1] ~= b[1] or a[2] ~= b[2] or a[3] ~= b[3] or a[4] ~= b[4]) then
                    NS.Registry.QueueRefresh(token)
                    if not notice or token == "microBarFill" then notice = token end
                end
            end
        end
        if waiting == "" then base.microPreset = "" end
    end
    if micro and micro.preset ~= previous then
        for token in pairs(microColorSources) do NS.Registry.QueueRefresh(token) end
        NotifyColorKey("microBarFill")
        if not key or microColorSources[key] then return end
    end
    if key and key ~= "windowOutline" then NS.Registry.QueueRefresh(key) end
    if notice then NotifyColorKey(notice) end
end
function Theme.SetColor(key, r, g, b, a)
    if NS.IsCombatLocked() or not defaultColors[key] then return false end
    WriteColor(key, r, g, b, a)
    local flags, icons = NS.DB.theme.classColors, NS.DB.icons
    if flags and flags[key] then flags[key] = false end
    if key == "windowOutline" then return NS.Registry.NotifyListeners("color", key) end
    local micro = icons and icons.microMenu
    local previous, barColor = micro and micro.preset, microColorSources[key]
    if barColor and micro then micro.preset = "custom" end
    NS.DB.theme.preset = "custom"
    DetachLook()
    Theme.NotifyColor(key, micro, previous, barColor and "")
    return true
end
function Theme.IsClassColor(key)
    local flags = NS.DB and NS.DB.theme.classColors
    return flags and flags[key] == true or false
end
function Theme.SetClassColor(key, on)
    if NS.IsCombatLocked() or not NS.Defaults.theme.colors[key] then return false end
    local theme, micro = NS.DB.theme, NS.DB.icons and NS.DB.icons.microMenu
    theme.classColors, theme.classColorBase = theme.classColors or {}, theme.classColorBase or {}
    local color, base = theme.colors[key], theme.classColorBase[key] or {}
    if (theme.classColors[key] == true) == (on == true) then return true end
    BeforeColorWrite(key)
    if on == true then
        CopyChannels(color, base)
        theme.classColorBase[key], theme.classColors[key] = base, true
        color[1], color[2], color[3] = ResolvePlayerClassColor(false)
        if micro and microColorSources[key] and micro.preset ~= "custom" then
            theme.classColorBase.microPreset, micro.preset = micro.preset, "custom"
        end
    else
        theme.classColors[key] = false
        if base[1] then CopyChannels(base, color) end
        local named = theme.classColorBase.microPreset
        if micro and microColorSources[key] and IsListed(NS.MicroMenuPresets, named)
            and micro.preset == "custom" and not AnyMicroClassColor(theme.classColors) then
            micro.preset, theme.classColorBase.microPreset = named, ""
        end
    end
    Theme.NotifyColor(key)
    return true
end
function Theme.MicroPresetBeforeClassColor() return NS.DB.theme.classColorBase.microPreset end
function Theme.RestoreColor(key, r, g, b, a, preset, look, microPreset, classColor, priorBar, onCombatEdge)
    local locked = onCombatEdge == true and NS.SuiteCore().IsCombatLocked() or onCombatEdge ~= true and NS.IsCombatLocked()
    if locked or not NS.Defaults.theme.colors[key] then return false end
    WriteColor(key, r, g, b, a)
    if classColor ~= nil then
        NS.DB.theme.classColors = NS.DB.theme.classColors or {}
        NS.DB.theme.classColors[key] = classColor == true
    end
    NS.DB.theme.preset, NS.DB.theme.look = preset or NS.DB.theme.preset, look or NS.DB.theme.look
    local micro = NS.DB.icons and NS.DB.icons.microMenu
    local previous = micro and micro.preset
    if microPreset and micro then micro.preset = microPreset end
    Theme.NotifyColor(key, micro, previous, priorBar)
    return true
end

function Theme.SetGradient(enabled)
    if NS.IsCombatLocked() then return false end
    NS.DB.theme.gradient = enabled == true
    DetachLook()
    return RefreshAndNotify("theme", "gradient")
end

local appearanceChoices = { gradientDirection = "GradientDirections", hoverStyle = "HoverStyles",
    iconBorderStyle = "IconBorderStyles", dropdownStyle = "DropdownStyles" }

local appearanceRanges = {}
for index = 1, #NS.AppearanceRanges do
    local range = NS.AppearanceRanges[index]
    appearanceRanges[range[1]] = range
end

local requiredLookAppearance = {
    "gradient", "gradientStrength", "materialDepth", "gradientDirection",
    "shellOpacity", "panelOpacity", "controlOpacity", "borderOpacity",
    "hoverStyle", "hoverIntensity", "flatBlizzardButtons", "iconBorderStyle", "dropdownStyle",
    "iconBorderThickness", "iconBorderPadding", "iconBorderOpacity",
}
local requiredLookGeometry = { "family", "radius", "border", "controlShape" }

local geometryChoices = { family = "GeometryFamilies", radius = "GeometryRadii",
    border = "GeometryBorders", controlShape = "ControlShapes" }

local function KeySet(list)
    local set = {}
    for index = 1, #list do set[list[index]] = true end
    return set
end

local allowedLookAppearance = KeySet(requiredLookAppearance)
local allowedLookGeometry = KeySet(requiredLookGeometry)

-- Exactly the required keys, nothing else.
local function HasExactKeys(values, required, allowed)
    for key in pairs(values) do
        if not allowed[key] then return false, "invalid" end
    end
    for index = 1, #required do
        if values[required[index]] == nil then return false, "incomplete" end
    end
    return true
end

local function ValidAppearanceValues(appearance)
    if type(appearance.gradient) ~= "boolean" or type(appearance.flatBlizzardButtons) ~= "boolean" then
        return false
    end
    for key, listName in pairs(appearanceChoices) do
        if not IsListed(NS[listName], appearance[key]) then return false end
    end
    for key, value in pairs(appearance) do
        local range = appearanceRanges[key]
        if range and (type(value) ~= "number" or value < range[2] or value > range[3]
            or range[4] and value % 1 ~= 0) then
            return false
        end
    end
    return true
end

local function ValidGeometryValues(geometry)
    for key, listName in pairs(geometryChoices) do
        if not IsListed(NS[listName], geometry[key]) then return false end
    end
    return true
end

function Theme.ValidateLook(lookName)
    local look = type(lookName) == "string" and NS.LookPresets[lookName] or nil
    if not look or type(look.label) ~= "string" or look.label == ""
        or type(look.description) ~= "string" or look.description == "" then
        return false, "missing look metadata"
    end
    if type(look.palette) ~= "string" or not NS.PresetOverrides[look.palette] then
        return false, "missing palette"
    end
    if look.dynamicPalette ~= nil and look.dynamicPalette ~= "playerClass"
        and look.dynamicPalette ~= "playerClassGlass" then
        return false, "invalid dynamic palette"
    end
    if look.dynamicPalette == "playerClass" and look.palette ~= "classColor"
        or look.dynamicPalette == "playerClassGlass" and look.palette ~= "glass" then
        return false, "dynamic palette mismatch"
    end

    local appearance = look.appearance
    if type(appearance) ~= "table" then return false, "missing appearance" end
    local exact, problem = HasExactKeys(appearance, requiredLookAppearance, allowedLookAppearance)
    if not exact then
        return false, problem == "invalid" and "invalid appearance key" or "incomplete appearance"
    end
    if not ValidAppearanceValues(appearance) then return false, "invalid appearance value" end

    local geometry = look.geometry
    if type(geometry) ~= "table" then return false, "missing geometry" end
    exact, problem = HasExactKeys(geometry, requiredLookGeometry, allowedLookGeometry)
    if not exact then
        return false, problem == "invalid" and "invalid geometry key" or "incomplete geometry"
    end
    if not ValidGeometryValues(geometry) then return false, "invalid geometry value" end
    return true
end

local function NotifyMotion(key)
    NS.Registry.NotifyListeners("motion", key)
    NS.Registry.QueueRefresh()
    return true
end

function Theme.GetWindowAnimationMode()
    local theme = NS.DB.theme
    local mode = theme.windowAnimations
    if mode then return mode end
    return theme.menuAnimations == false and "off" or "subtle"
end

function Theme.GetScrollBehavior()
    local theme = NS.DB.theme
    if theme.smoothScrolling == false then return "native" end
    return theme.adaptiveScrolling == true and "adaptive" or "smooth"
end

function Theme.SetScrollBehavior(mode)
    if NS.IsCombatLocked() or (mode ~= "native" and mode ~= "smooth" and mode ~= "adaptive") then return false end
    local theme = NS.DB.theme
    theme.smoothScrolling = mode ~= "native"
    theme.adaptiveScrolling = mode == "adaptive" or nil
    return NotifyMotion("smoothScrolling")
end

function Theme.SetWindowArtwork(name, key, value)
    if NS.IsCombatLocked() or not NS.Safety.Public(name) or not NS.Safety.Public(key)
        or not NS.Safety.Public(value) then return false end
    local ok, changed = NS.UpdateWindowArtwork(NS.DB.theme, name, key, value)
    if changed then return RefreshAndNotify("appearance", "windowArt") end
    return ok
end

function Theme.SetAppearance(key, value)
    if NS.IsCombatLocked() then return false end
    if key == "gradient" then return Theme.SetGradient(value) end
    local dropdown = key == "dropdownStyle" or key == "dropdownTexture"
    if dropdown or key == "solidSurfaces" or key == "flatBlizzardButtons" or key == "solidTexture"
        or key == "nativeSystemChatColor" or key == "itemTooltipStyle" then
        if not NS.Safety.Public(value) then return false end
        if key == "dropdownStyle" then
            if not IsListed(NS.DropdownStyles, value) then return false end
        elseif key == "itemTooltipStyle" then
            if value ~= "compact" and value ~= "card" then return false end
        elseif key == "solidTexture" or key == "dropdownTexture" then
            if not NS.IsSolidTextureKey(value) then return false end
        elseif type(value) ~= "boolean" then return false end
        if NS.DB.theme[key] == value then return true end
        NS.DB.theme[key] = value
        if key == "nativeSystemChatColor" then return NS.Registry.NotifyListeners("chatColor", key) end
        if key == "itemTooltipStyle" then return NS.Registry.NotifyListeners("tooltipStyle", key) end
        if dropdown then
            NS.Registry.QueueRefresh("dropdown")
            return NS.Registry.NotifyListeners("appearance", key)
        end
        return RefreshAndNotify("appearance", key)
    end
    if key == "windowOutlineMatchTooltip" then
        if not NS.Safety.Public(value) or type(value) ~= "boolean" then return false end
        NS.DB.theme[key] = value
        return NS.Registry.NotifyListeners("appearance", key)
    end
    if key == "windowAnimations" then
        if not NS.Safety.Public(value) or not IsListed(NS.WindowAnimationModes, value) then return false end
        NS.DB.theme.windowAnimations = value
        return NotifyMotion(key)
    end
    if key == "readableValues" then
        if type(value) ~= "boolean" then return false end
        NS.DB.theme[key] = value
        -- Value fonts and symbols need only module and preview repaints.
        return NS.Registry.NotifyListeners("readability", key)
    end
    if key == "menuAnimations" or key == "reduceMotion" or key == "dropdownDimming"
        or key == "windowFocusDimming" or key == "smoothScrolling" or key == "scrollEdgeBounce" then
        if type(value) ~= "boolean" then return false end
        NS.DB.theme[key] = value
        return NotifyMotion(key)
    end
    local listName = appearanceChoices[key]
    if listName then
        if not IsListed(NS[listName], value) then return false end
    else
        local range = appearanceRanges[key]
        if not range then return false end
        value = tonumber(value)
        if not value then return false end
        value = math.max(range[2], math.min(range[3], value))
        if range[4] then value = math.floor(value + 0.5) end
    end
    NS.DB.theme[key] = value
    if key == "windowOutline" then return NS.Registry.NotifyListeners("appearance", key) end
    if key ~= "iconBorderStyle" then DetachLook() end
    if key == "hoverStyle" or key == "hoverIntensity" then
        NS.Registry.QueueRefresh("hover")
    else
        NS.Registry.QueueRefresh()
    end
    NS.Registry.NotifyListeners("appearance", key)
    return true
end

function Theme.SetGeometry(key, value)
    if NS.IsCombatLocked() then return false end
    local listName = geometryChoices[key]
    if not listName then return false end
    if key == "radius" or key == "border" then value = tonumber(value) end
    if not IsListed(NS[listName], value) then return false end

    NS.DB.geometry[key] = value
    -- The look's own control shape is no hand edit (the Suite's Shapes Reset writes it back).
    if key ~= "controlShape" or value ~= NS.Geometry.LookControlShape() then DetachLook() end
    return RefreshAndNotify("geometry", key)
end

-- Rounded windows are no part of a look, so changing them keeps the look.
function Theme.SetWindowRounding(key, value)
    if NS.IsCombatLocked() then return false end
    if key == "roundWindows" then
        value = value == true
    elseif key ~= "windowRadius" or not IsListed(NS.WindowRadii, tonumber(value)) then
        return false
    end
    NS.DB.geometry[key] = key == "windowRadius" and tonumber(value) or value
    return RefreshAndNotify("geometry", key)
end

function Theme.PaletteProfile(profile, name)
    InstallPalette(profile, ResolvePaletteOverrides(name, name == "classColor"))
    profile.theme.preset, profile.theme.classColorBase.microPreset = name, ""
end
function Theme.ApplyPreset(presetName)
    if NS.IsCombatLocked() or not NS.PresetOverrides[presetName] then return false end
    DetachLook()
    Theme.PaletteProfile(NS.DB, presetName)
    return RefreshAndNotify("theme", "preset")
end

function Theme.ApplyLook(lookName, preserveModules)
    local look = NS.LookPresets[lookName]
    if NS.IsCombatLocked() or not Theme.ValidateLook(lookName) then return false end
    InstallLook(NS.DB, look, lookName)
    -- The Suite's modules follow the look. Their code is foreign here: an
    -- error is reported and the skin still repaints with the new look.
    local suite = _G.MSUFSuite
    if type(suite) == "table" and suite.Suite
        and type(suite.Suite.ApplyGlobalLook) == "function" then
        NS.Safety.Dispatch(suite.Suite.ApplyGlobalLook, lookName, preserveModules)
    end
    return RefreshAndNotify("theme", "look")
end

local function RefreshDynamicPalette()
    local theme = NS.DB.theme
    local look = NS.LookPresets[theme.look]
    local dynamic = look and look.dynamicPalette
    if not dynamic and theme.preset ~= "classColor" or dynamic and not Theme.ValidateLook(theme.look) then return false end
    local palette = ResolvePaletteOverrides(dynamic and look.palette or "classColor", true, dynamic)
    -- No look owns the window outline (SetColor): a picked color stays, also the one under its class color.
    palette.windowOutline = (Theme.IsClassColor("windowOutline") and theme.classColorBase or theme.colors).windowOutline
    InstallPalette(NS.DB, palette)
    if dynamic then theme.preset = look.palette end
    return true
end

-- Login and profile changes: a dynamic palette is rebuilt (it applies the class colors itself); otherwise the
-- colors set to the class color read the class once here.
function Theme.RefreshDynamicLook()
    if not NS.DB then return false end
    if RefreshDynamicPalette() then return true end
    ApplyClassColors(NS.DB)
    return false
end

function Theme.ResetColors()
    if NS.IsCombatLocked() then return false end
    DetachLook()
    NS.Database.ResetColors()
    return RefreshAndNotify("theme", "colors")
end

function Theme.GetRGBA(key)
    return unpack(Theme.GetColorTable(key))
end
