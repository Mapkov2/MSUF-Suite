local _, NS = ...

-- The authored palettes (NS.PresetOverrides) and complete looks
-- (NS.LookPresets) on top of the factory settings of Defaults.lua, and the
-- client's default look applied to those factory settings.
-- Defaults.lua's private helpers: taken off NS again, so nothing internal
-- stays reachable through _G.MapkoSkin.
local Shared = NS.DefaultsShared
NS.DefaultsShared = nil
local Color, Hex, WithAlpha = Shared.Color, Shared.Hex, Shared.WithAlpha
local darkColors = Shared.darkColors

-- Independent menu overrides. -1 keeps the original corners and border of each
-- material, including the saved "square" (solid) style from earlier profiles.
NS.DropdownOptions = {
    dropdownStyle = NS.DropdownStyles, dropdownTexture = "texture",
    dropdownRadius = { -1, 0, 4, 6, 8, 12, 16 }, dropdownBorder = { -1, 0, 1, 2 },
    dropdownColorSource = { "popup", "dropdown" }, dropdownDirection = NS.GradientDirections,
    dropdownOpacity = "opacity", dropdownGlassStrength = "opacity", dropdownTextureOpacity = "opacity",
}
do
    local theme = NS.Defaults.theme
    theme.dropdownRadius, theme.dropdownBorder = -1, -1
    theme.dropdownColorSource, theme.dropdownDirection = "popup", "VERTICAL"
    theme.dropdownOpacity, theme.dropdownGlassStrength, theme.dropdownTextureOpacity = 1, 1, .36
end

function NS.DropdownValue(key, value)
    local option = NS.DropdownOptions[key]
    if option == "texture" then
        if NS.IsSolidTextureKey(value) then return value end
    elseif option == "opacity" then
        if type(value) == "number" and value >= 0 and value <= 1 then return value end
    elseif option and NS.IsListed(option, value) then
        return value
    end
end

function NS.NormalizeDropdown(theme)
    for key in pairs(NS.DropdownOptions) do
        theme[key] = NS.DropdownValue(key, theme[key]) or NS.Defaults.theme[key]
    end
end

-- New palettes are authored as complete five-ramp systems instead of accent
-- swaps.  The compact source form keeps each design reviewable: four neutral
-- layers, four text levels, three action colors, three interaction states and
-- two structural lines.  Shared semantic colors stay stable across looks so
-- success, warning and danger never change meaning.
local SHARED_SUCCESS = Hex("58C78B")
local SHARED_WARNING = Hex("E2B85C")
local SHARED_DANGER = Hex("E45D68")

local function CuratedPalette(packed)
    local c = {}
    for hex in packed:gmatch("%x+") do c[#c + 1] = Hex(hex) end
    local surface = WithAlpha(c[3], 0.970)
    local raised = WithAlpha(c[4], 0.980)
    local rim = WithAlpha(c[15], 0.900)
    local disabled = WithAlpha(c[8], 0.820)
    return {
        background = WithAlpha(c[1], 0.985),
        ink = WithAlpha(c[2], 0.980),
        surface = surface,
        raised = raised,
        rim = rim,
        blue = c[9],
        accent = c[10],
        accentBright = c[11],
        text = c[5],
        title = c[6],
        muted = WithAlpha(c[7], 0.960),
        dim = WithAlpha(c[8], 0.920),
        disabled = disabled,
        border = rim,
        borderSoft = WithAlpha(c[16], 0.760),
        card = WithAlpha(c[4], 0.970),
        popup = WithAlpha(c[1], 0.995),
        input = WithAlpha(c[1], 0.990),
        buttonFill = raised,
        buttonFillAlt = surface,
        buttonBorder = rim,
        iconBorder = WithAlpha(c[15], 0.920),
        hover = WithAlpha(c[12], 0.950),
        pressed = c[13],
        active = WithAlpha(c[14], 0.960),
        success = SHARED_SUCCESS,
        warning = SHARED_WARNING,
        blizzardYellow = SHARED_WARNING,
        blizzardArrow = c[11],
        blizzardExpand = c[11],
        blizzardExpandPressed = c[10],
        blizzardExpandHover = c[11],
        checkmark = c[11],
        blizzardClose = c[11],
        blizzardClosePressed = c[10],
        blizzardCloseHover = c[6],
        blizzardCloseDisabled = disabled,
        danger = SHARED_DANGER,
        accentAlt = c[17],
    }
end

-- Four neutral layers, four text levels, three action colors, three
-- interaction states, two structural lines and one secondary accent.
local CURATED_SPECS = {
    carbon = "0B0D10 111419 171B21 202630 E8ECF2 F8FAFC 9AA4B2 697383 233F69 72A7FF A7C8FF 1E3049 284C80 2A4D80 303947 242B35 AAB4C2",
    blueprint = "0B1624 101E30 172940 203650 EEF5FC F8FBFF 9EAFBF 66798D 21486F 6AA6E8 9CC9F2 1D3B59 28577F 2A5A8C 365474 29415C 7BD0C5",
    patina = "071312 0B1D1C 102826 183632 E9F2EF F5FAF8 96AAA4 637C75 1C4B46 4FC7B2 85E0D0 123A36 1D5D54 23655C 2D514B 213D39 D49A62",
    moss = "0F1412 151B18 1C2520 273129 EDF1EC F8FAF7 A5ADA6 6F7971 344A38 A8C7A5 D0E1CC 29382B 3B523F 445C48 3E4B42 303B34 C9AF7A",
    dune = "15110D 1C1712 251E17 30271E F2ECE2 FBF7F0 B4A792 7C6F5F 563626 C9875B E7B58C 38271F 5F3D2B 714A35 4B3D2E 3B3025 8CB5A1",
    workshop = "101418 151A1F 1E242A 282F36 F0F3F5 FFFFFF A8B0B8 717B85 284B5B 6DB6D9 A9DCF0 203B47 315E72 396E85 46515B 353E47 F0C45C",
    signal = "090A0C 0D0F12 15181D 1D2229 F2F4F7 FFFFFF A4ADB8 6A7582 64220B FF6A2A FF9A6A 3C1B0F 7A2D0E 8F3515 343B44 272D35 73B6FF",
    merlot = "130B0E 1B0E13 26131A 321B24 F5E9ED FFF7FA BEA1AB 826773 592237 E67B9B F5ABC0 461C2A 6B2941 7E324C 55303D 40242E DDBB78",
    lilac = "111016 17151F 201D2A 2A2636 EFECF5 FAF8FD A8A1B5 736C81 423362 A98CEB CBB9F5 30264A 4D3A75 5B4787 443E55 342F41 8EB8A6",
    gallery = "130F16 1A141E 241C29 302638 F1EDF2 FCF9FC B0A5B3 786D7C 2C5140 85D7B1 B7EBD0 253C32 365A49 3F6E59 51405C 3D3046 D9A86C",
    deepSea = "07101A 0A1826 102337 172F46 E8F2FA F5FAFF 94AABD 60788F 173F66 369BD6 7CC7F2 122E4C 1B4E7A 225C8F 294966 1D374E E58B6F",
    titanium = "17191D 202329 292D34 343941 F0F2F5 FFFFFF B1B7C0 7A828D 414853 D6D9DE FFFFFF 3C414A 4A515C 535B67 59616D 444B55 9FB3CE",
    citron = "0D100C 121610 191F17 222A1E EFF3EC F9FBF7 A6B09F 707A69 3D4D1B B8D85A D7ED8E 283116 46591F 566C28 374431 2A3426 8AB8C7",
    inkSand = "0A0D16 0F1420 171D2A 212839 EEF0F6 FAFBFF A2A9B8 687286 4E392B E2A77D F4C7A8 33271F 5F4432 72543E 36415A 283247 86A8E7",
}

local function BuildForeverGlass(presets)
    -- Keep Glass's translucency while matching the Forever menu's authored
    -- graphite, ivory and muted-gold color roles. The ordinary Glass look stays
    -- class-colored for profiles that already use it.
    local foreverGlass = {}
    for key, value in pairs(presets.glass) do
        foreverGlass[key] = { value[1], value[2], value[3], value[4] }
    end
    local tints = {
        background = "14181B", ink = "111517", surface = "20272A", raised = "292F31",
        card = "292F31", popup = "191D20", input = "111517",
        buttonFill = "292F31", buttonFillAlt = "20272A",
        rim = "9F8960", border = "9F8960", borderSoft = "68716F",
        buttonBorder = "727774", iconBorder = "9F8960",
        blue = "363C3C", active = "363C3C", hover = "454A47", pressed = "363C3C",
        accent = "D8B66A", accentBright = "F1E3C4", accentAlt = "C3B48E",
        text = "F4F3EB", title = "F1E3C4", muted = "D4DCE2",
        dim = "D4DCE2", disabled = "8F9999",
        blizzardYellow = "F4F3EB", blizzardArrow = "D4DCE2",
        blizzardExpand = "D4DCE2", blizzardExpandPressed = "D8B66A",
        blizzardExpandHover = "F1E3C4", checkmark = "D8B66A",
        blizzardClose = "F1E3C4", blizzardClosePressed = "D8B66A",
        blizzardCloseHover = "F4F3EB", blizzardCloseDisabled = "8F9999",
        microBarFill = "0E1C28", microBarFillAlt = "122431", microBarBorder = "9F8960",
        microButtonFill = "292F31", microButtonFillAlt = "20272A", microButtonBorder = "727774",
        microIcon = "D8B66A", microIconHover = "F1E3C4",
        microIconPressed = "D8B66A", microIconDisabled = "8F9999",
    }
    for key, hex in pairs(tints) do
        local color = foreverGlass[key] or foreverGlass[NS.MicroColorSources[key]]
        foreverGlass[key] = Hex(hex, color[4])
    end
    return foreverGlass
end

local function BuildMidnightDark(presets)
    -- A neutral glass variant: the material depth of Forever without its gold
    -- trim or the blue cast of the original Midnight palette.
    local midnightDark = {}
    for key, value in pairs(presets.foreverGlass) do
        midnightDark[key] = { value[1], value[2], value[3], value[4] }
    end
    local tints = {
        background = "151719", ink = "111315", surface = "202326", raised = "292D31",
        card = "292D31", popup = "1A1C1F", input = "111315",
        buttonFill = "292D31", buttonFillAlt = "202326",
        rim = "62635E", border = "575B58", borderSoft = "414541",
        buttonBorder = "555A56", iconBorder = "77766E",
        blue = "303537", active = "353A37", hover = "A8AD9F", pressed = "303532",
        accent = "B9AB86", accentBright = "D8CEB5", accentAlt = "A9A089",
        text = "E9E9E4", title = "F3F0E7", muted = "B9BDB9",
        dim = "A3A8A3", disabled = "878D88",
        blizzardYellow = "E9E9E4", blizzardArrow = "B9BDB9",
        blizzardExpand = "B9BDB9", blizzardExpandPressed = "B9AB86",
        blizzardExpandHover = "D8CEB5", checkmark = "B9AB86",
        blizzardClose = "E9E9E4", blizzardClosePressed = "B9AB86",
        blizzardCloseHover = "F3F0E7", blizzardCloseDisabled = "878D88",
        microBarFill = "151719", microBarFillAlt = "111315", microBarBorder = "62635E",
        microButtonFill = "292D31", microButtonFillAlt = "202326", microButtonBorder = "555A56",
        microIcon = "E9E9E4", microIconHover = "D8CEB5",
        microIconPressed = "B9AB86", microIconDisabled = "878D88",
    }
    for key, hex in pairs(tints) do
        midnightDark[key] = Hex(hex, midnightDark[key][4])
    end
    return midnightDark
end

local PALETTE_BUILDERS = {
    violet = function()
        return {
            blue = Color(0.376, 0.235, 0.741, 1), accent = Color(0.545, 0.361, 0.965, 1),
            accentBright = Color(0.671, 0.510, 1.000, 1), active = Color(0.376, 0.235, 0.741, 0.96),
            hover = Color(0.157, 0.094, 0.310, 0.96), pressed = Color(0.286, 0.173, 0.561, 1),
        }
    end,
    emerald = function()
        return {
            blue = Color(0.078, 0.518, 0.361, 1), accent = Color(0.157, 0.827, 0.573, 1),
            accentBright = Color(0.353, 0.925, 0.710, 1), active = Color(0.078, 0.518, 0.361, 0.96),
            hover = Color(0.039, 0.216, 0.157, 0.96), pressed = Color(0.063, 0.388, 0.271, 1),
        }
    end,
    ember = function()
        return {
            blue = Color(0.706, 0.255, 0.118, 1), accent = Color(0.965, 0.420, 0.173, 1),
            accentBright = Color(1.000, 0.604, 0.322, 1), active = Color(0.706, 0.255, 0.118, 0.96),
            hover = Color(0.286, 0.098, 0.047, 0.96), pressed = Color(0.510, 0.180, 0.078, 1),
        }
    end,
    monochrome = function()
        return {
            blue = Color(0.420, 0.470, 0.550, 1), accent = Color(0.690, 0.735, 0.810, 1),
            accentBright = Color(0.855, 0.882, 0.930, 1), active = Color(0.300, 0.340, 0.410, 0.96),
            hover = Color(0.130, 0.155, 0.200, 0.96), pressed = Color(0.230, 0.270, 0.330, 1),
        }
    end,
    studio = function()
        return {
            background = Color(0.018, 0.020, 0.026, 0.985), ink = Color(0.027, 0.031, 0.039, 0.980),
            surface = Color(0.043, 0.047, 0.057, 0.970), raised = Color(0.067, 0.073, 0.086, 0.980),
            rim = Color(0.180, 0.196, 0.224, 0.820), card = Color(0.052, 0.057, 0.068, 0.970),
            popup = Color(0.016, 0.018, 0.023, 0.995), input = Color(0.010, 0.012, 0.016, 0.990),
            buttonFill = Color(0.067, 0.073, 0.086, 0.980), buttonFillAlt = Color(0.043, 0.047, 0.057, 0.970),
            buttonBorder = Color(0.200, 0.216, 0.247, 0.860), border = Color(0.200, 0.216, 0.247, 0.860),
            borderSoft = Color(0.135, 0.149, 0.176, 0.760), hover = Color(0.135, 0.216, 0.337, 0.950),
            pressed = Color(0.125, 0.302, 0.604, 1.000),
        }
    end,
    frost = function()
        return {
            background = Color(0.025, 0.047, 0.067, 0.840), ink = Color(0.035, 0.071, 0.094, 0.800),
            surface = Color(0.067, 0.122, 0.153, 0.740), raised = Color(0.102, 0.169, 0.204, 0.800),
            buttonFill = Color(0.102, 0.169, 0.204, 0.800), buttonFillAlt = Color(0.067, 0.122, 0.153, 0.740),
            buttonBorder = Color(0.337, 0.612, 0.737, 0.720), rim = Color(0.337, 0.612, 0.737, 0.720),
            blue = Color(0.098, 0.553, 0.737, 1.000), accent = Color(0.243, 0.769, 0.910, 1.000),
            accentBright = Color(0.565, 0.886, 1.000, 1.000), active = Color(0.098, 0.553, 0.737, 0.940),
            hover = Color(0.063, 0.251, 0.337, 0.900), pressed = Color(0.078, 0.400, 0.553, 1.000),
        }
    end,
    grid = function()
        return {
            background = Color(0.060, 0.060, 0.060, 0.980), ink = Color(0.080, 0.080, 0.080, 0.980),
            surface = Color(0.100, 0.100, 0.100, 1.000), raised = Color(0.130, 0.130, 0.130, 1.000),
            rim = Color(0.000, 0.000, 0.000, 1.000), blue = Color(0.050, 0.320, 0.540, 1.000),
            accent = Color(0.090, 0.520, 0.820, 1.000), accentBright = Color(0.250, 0.680, 0.960, 1.000),
            text = Color(0.900, 0.900, 0.900, 1.000), title = Color(1.000, 1.000, 1.000, 1.000),
            muted = Color(0.700, 0.700, 0.700, 0.960), dim = Color(0.500, 0.500, 0.500, 0.920),
            disabled = Color(0.350, 0.350, 0.350, 0.820), border = Color(0.000, 0.000, 0.000, 1.000),
            borderSoft = Color(0.000, 0.000, 0.000, 0.880), card = Color(0.100, 0.100, 0.100, 1.000),
            popup = Color(0.060, 0.060, 0.060, 1.000), input = Color(0.050, 0.050, 0.050, 1.000),
            buttonFill = Color(0.130, 0.130, 0.130, 1.000), buttonFillAlt = Color(0.100, 0.100, 0.100, 1.000),
            buttonBorder = Color(0.000, 0.000, 0.000, 1.000), hover = Color(0.180, 0.180, 0.180, 0.950),
            pressed = Color(0.070, 0.300, 0.490, 1.000), active = Color(0.090, 0.520, 0.820, 0.920),
            success = Color(0.220, 0.760, 0.360, 1.000), warning = Color(0.950, 0.680, 0.200, 1.000),
            blizzardYellow = Color(0.950, 0.780, 0.120, 1.000), blizzardArrow = Color(0.900, 0.900, 0.900, 1.000),
            blizzardExpand = Color(0.900, 0.900, 0.900, 1.000), blizzardExpandPressed = Color(0.090, 0.520, 0.820, 1.000),
            blizzardExpandHover = Color(0.250, 0.680, 0.960, 1.000), checkmark = Color(0.090, 0.520, 0.820, 1.000),
            danger = Color(0.850, 0.180, 0.180, 1.000), accentAlt = Color(0.700, 0.700, 0.700, 1.000),
        }
    end,
    cleanStudio = function()
        return {
            background = Color(0.080, 0.080, 0.080, 0.920), ink = Color(0.040, 0.040, 0.040, 0.850),
            surface = Color(0.060, 0.060, 0.060, 0.940), raised = Color(0.100, 0.100, 0.100, 0.960),
            rim = Color(0.200, 0.200, 0.200, 1.000), blue = Color(0.280, 0.300, 0.325, 1.000),
            accent = Color(0.900, 0.925, 0.950, 1.000), accentBright = Color(1.000, 1.000, 1.000, 1.000),
            text = Color(0.920, 0.920, 0.920, 1.000), title = Color(1.000, 1.000, 1.000, 1.000),
            muted = Color(0.650, 0.650, 0.650, 0.960), dim = Color(0.450, 0.450, 0.450, 0.920),
            disabled = Color(0.330, 0.330, 0.330, 0.820), border = Color(0.200, 0.200, 0.200, 1.000),
            borderSoft = Color(0.150, 0.150, 0.150, 0.820), card = Color(0.040, 0.040, 0.040, 0.900),
            popup = Color(0.030, 0.030, 0.030, 0.980), input = Color(0.025, 0.025, 0.025, 0.960),
            buttonFill = Color(0.100, 0.100, 0.100, 0.960), buttonFillAlt = Color(0.060, 0.060, 0.060, 0.940),
            buttonBorder = Color(0.200, 0.200, 0.200, 1.000), hover = Color(0.220, 0.235, 0.255, 0.950),
            pressed = Color(0.325, 0.345, 0.370, 1.000), active = Color(0.270, 0.290, 0.315, 0.980),
            success = Color(0.047, 0.824, 0.616, 1.000), warning = Color(0.900, 0.700, 0.200, 1.000),
            blizzardYellow = Color(0.920, 0.920, 0.920, 1.000), blizzardArrow = Color(0.900, 0.925, 0.950, 1.000),
            blizzardExpand = Color(0.800, 0.800, 0.800, 1.000), blizzardExpandPressed = Color(0.900, 0.925, 0.950, 1.000),
            blizzardExpandHover = Color(1.000, 1.000, 1.000, 1.000), checkmark = Color(0.900, 0.925, 0.950, 1.000),
            danger = Color(0.900, 0.250, 0.250, 1.000), accentAlt = Color(0.700, 0.700, 0.700, 1.000),
        }
    end,
    -- The setup and factory name this white-accented Studio palette Clean Modern.
    -- Stored profiles retain their own explicit colors until a look is selected.
    cleanModern = function(presets) return NS.CopyValue(presets.cleanStudio) end,
    glass = function()
        return {
            background = Color(0.018, 0.020, 0.026, 0.820), ink = Color(0.027, 0.031, 0.039, 0.760),
            surface = Color(0.043, 0.047, 0.057, 0.780), raised = Color(0.067, 0.073, 0.086, 0.760),
            rim = Color(0.667, 0.706, 0.761, 0.320), blue = Color(0.180, 0.337, 0.541, 0.620),
            accent = Color(0.439, 0.647, 0.957, 1.000), accentBright = Color(0.678, 0.816, 1.000, 0.800),
            text = Color(0.933, 0.957, 1.000, 1.000), title = Color(0.957, 0.973, 1.000, 1.000),
            muted = Color(0.773, 0.804, 0.847, 0.960), dim = Color(0.580, 0.630, 0.700, 0.920),
            disabled = Color(0.460, 0.510, 0.590, 0.820), border = Color(0.557, 0.604, 0.667, 0.380),
            borderSoft = Color(0.412, 0.463, 0.529, 0.260), card = Color(0.052, 0.057, 0.068, 0.660),
            popup = Color(0.016, 0.018, 0.023, 0.940), input = Color(0.010, 0.012, 0.016, 0.860),
            buttonFill = Color(0.067, 0.073, 0.086, 0.760), buttonFillAlt = Color(0.043, 0.047, 0.057, 0.700),
            buttonBorder = Color(0.627, 0.671, 0.729, 0.360), iconBorder = Color(0.682, 0.722, 0.773, 0.540),
            hover = Color(0.439, 0.647, 0.957, 0.340), pressed = Color(0.180, 0.337, 0.541, 0.560),
            active = Color(0.250, 0.420, 0.640, 0.420), success = Color(0.345, 0.780, 0.545, 1.000),
            warning = Color(0.886, 0.722, 0.361, 1.000), blizzardYellow = Color(0.933, 0.957, 1.000, 1.000),
            blizzardArrow = Color(0.773, 0.804, 0.847, 1.000), blizzardExpand = Color(0.773, 0.804, 0.847, 1.000),
            blizzardExpandPressed = Color(0.439, 0.647, 0.957, 1.000), blizzardExpandHover = Color(0.678, 0.816, 1.000, 1.000),
            checkmark = Color(0.439, 0.647, 0.957, 1.000), blizzardClose = Color(0.678, 0.816, 1.000, 1.000),
            blizzardClosePressed = Color(0.439, 0.647, 0.957, 1.000), blizzardCloseHover = Color(0.957, 0.973, 1.000, 1.000),
            blizzardCloseDisabled = Color(0.460, 0.510, 0.590, 0.820), danger = Color(0.894, 0.365, 0.408, 1.000),
            accentAlt = Color(0.659, 0.706, 0.780, 1.000),
        }
    end,
    foreverGlass = BuildForeverGlass,
    midnightDark = BuildMidnightDark,
    modernUI2010 = function()
        return {
            background = Color(0.060, 0.060, 0.060, 0.820), ink = Color(0.045, 0.045, 0.045, 0.900),
            surface = Color(0.100, 0.100, 0.100, 0.960), raised = Color(0.125, 0.125, 0.125, 1.000),
            rim = Color(0.000, 0.000, 0.000, 1.000), blue = Color(0.115, 0.115, 0.115, 1.000),
            accent = Color(0.090, 0.520, 0.820, 1.000), accentBright = Color(0.160, 0.600, 0.900, 1.000),
            text = Color(0.920, 0.920, 0.920, 1.000), title = Color(1.000, 1.000, 1.000, 1.000),
            muted = Color(0.680, 0.680, 0.680, 0.960), dim = Color(0.480, 0.480, 0.480, 0.920),
            disabled = Color(0.360, 0.360, 0.360, 0.820), border = Color(0.000, 0.000, 0.000, 1.000),
            borderSoft = Color(0.000, 0.000, 0.000, 0.900), card = Color(0.100, 0.100, 0.100, 0.960),
            popup = Color(0.060, 0.060, 0.060, 0.940), input = Color(0.050, 0.050, 0.050, 0.960),
            buttonFill = Color(0.125, 0.125, 0.125, 1.000), buttonFillAlt = Color(0.095, 0.095, 0.095, 1.000),
            buttonBorder = Color(0.000, 0.000, 0.000, 1.000), iconBorder = Color(0.000, 0.000, 0.000, 1.000),
            hover = Color(0.090, 0.520, 0.820, 1.000), pressed = Color(0.065, 0.360, 0.580, 1.000),
            active = Color(0.155, 0.155, 0.155, 0.980), success = Color(0.220, 0.780, 0.380, 1.000),
            warning = Color(0.950, 0.750, 0.180, 1.000), blizzardYellow = Color(0.920, 0.920, 0.920, 1.000),
            blizzardArrow = Color(0.920, 0.920, 0.920, 1.000), blizzardExpand = Color(0.920, 0.920, 0.920, 1.000),
            blizzardExpandPressed = Color(0.055, 0.340, 0.560, 1.000),
            blizzardExpandHover = Color(0.160, 0.600, 0.900, 1.000), checkmark = Color(0.090, 0.520, 0.820, 1.000),
            blizzardClose = Color(0.920, 0.920, 0.920, 1.000), blizzardClosePressed = Color(0.055, 0.340, 0.560, 1.000),
            blizzardCloseHover = Color(0.160, 0.600, 0.900, 1.000),
            blizzardCloseDisabled = Color(0.360, 0.360, 0.360, 0.820),
            danger = Color(0.860, 0.220, 0.220, 1.000), accentAlt = Color(0.680, 0.680, 0.680, 1.000),
        }
    end,
    rose = function()
        return {
            blue = Color(0.635, 0.180, 0.388, 1.000), accent = Color(0.925, 0.306, 0.557, 1.000),
            accentBright = Color(1.000, 0.565, 0.741, 1.000), active = Color(0.635, 0.180, 0.388, 0.960),
            hover = Color(0.286, 0.071, 0.169, 0.960), pressed = Color(0.502, 0.125, 0.298, 1.000),
        }
    end,
    bronze = function()
        return {
            blue = Color(0.596, 0.357, 0.137, 1.000), accent = Color(0.871, 0.596, 0.251, 1.000),
            accentBright = Color(1.000, 0.776, 0.420, 1.000), active = Color(0.596, 0.357, 0.137, 0.960),
            hover = Color(0.255, 0.149, 0.063, 0.960), pressed = Color(0.459, 0.267, 0.102, 1.000),
        }
    end,
}

-- Palettes materialize lazily on first lookup so unused themes do not hold
-- hundreds of color tables in memory during normal play. Callers that need
-- the full key list must iterate NS.PaletteOrder (plus "custom"), not pairs().
NS.PresetOverrides = setmetatable({
    custom = {},
    -- Dynamic values are compiled from Blizzard's current player-class color
    -- by Theme.BuildClassPalette.  Keeping the key here makes the persisted
    -- palette identity valid without storing a second source of class data.
    classColor = {},
    dark = darkColors,
    midnight = {},
}, {
    __index = function(self, name)
        local builder = PALETTE_BUILDERS[name]
        local palette = builder and builder(self) or (CURATED_SPECS[name] and CuratedPalette(CURATED_SPECS[name])) or nil
        if palette then rawset(self, name, palette) end
        return palette
    end,
})

NS.PaletteOrder = {
    "dark", "midnight", "midnightDark", "classColor", "modernUI2010", "grid", "cleanStudio", "cleanModern", "glass", "foreverGlass", "studio",
    "monochrome", "frost", "violet", "emerald", "ember", "rose", "bronze",
    "carbon", "blueprint", "patina", "moss", "dune", "workshop", "signal",
    "merlot", "lilac", "gallery", "deepSea", "titanium", "citron", "inkSand",
}

NS.PaletteLabels = {
    dark = "Dark", midnight = "Midnight Blue", midnightDark = "Midnight Dark", classColor = "Class Color",
    modernUI2010 = "ModernUI2010", grid = "Classic Grid", cleanStudio = "Clean Studio", cleanModern = "Clean Modern", glass = "Glass",
    foreverGlass = "MSUF Forever Glass",
    studio = "Studio", monochrome = "Monochrome", frost = "Frost",
    violet = "Violet", emerald = "Emerald", ember = "Ember", rose = "Rose",
    bronze = "Bronze", carbon = "Carbon", blueprint = "Blueprint",
    patina = "Patina", moss = "Moss", dune = "Dune", workshop = "Workshop",
    signal = "Signal", merlot = "Merlot", lilac = "Lilac", gallery = "Gallery",
    deepSea = "Deep Sea", titanium = "Titanium", citron = "Citron",
    inkSand = "Ink & Sand",
}

-- Keep older authored looks loadable for saved profiles and imports. The
-- visible catalog has the same six choices on every supported client.
NS.LookOrder = { "cleanModern", "midnight", "foreverGlass", "midnightDark", "classColor", "modernUI2010" }
NS.LookPresets = {
    custom = {
        label = "Custom",
        description = "Your current hand-tuned combination of palette, material and geometry.",
    },
    dark = {
        label = "Dark",
        description = "Dense near-black studio layers with restrained neutral controls.",
        palette = "dark",
        appearance = { gradient = false, gradientStrength = 1, materialDepth = 0.14, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 1 },
        geometry = { family = "continuous", radius = 8, border = 1, controlShape = "round" },
    },
    midnight = {
        label = "Midnight Blue",
        description = "Deep navy materials, clear blue focus and softly rounded controls.",
        palette = "midnight",
        appearance = { gradient = true, gradientStrength = 1, materialDepth = 0.20, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 1 },
        geometry = { family = "continuous", radius = 8, border = 1, controlShape = "pill" },
    },
    midnightDark = {
        label = "Midnight Dark",
        description = "Neutral charcoal glass with soft ivory text and restrained warm focus.",
        palette = "midnightDark",
        appearance = { gradient = true, gradientStrength = 0.50, materialDepth = 0.14, gradientDirection = "VERTICAL", shellOpacity = 0.92,
            panelOpacity = 0.92, controlOpacity = 0.96, borderOpacity = 0.72, hoverStyle = "outline", hoverIntensity = 1,
            iconBorderStyle = "quality", iconBorderThickness = 1, iconBorderPadding = 1, iconBorderOpacity = 0.78 },
        geometry = { family = "continuous", radius = 12, border = 1, controlShape = "continuous" },
    },
    classColor = {
        label = "Class Style",
        description = "Dark, readable panels with accents that follow your current character's class.",
        palette = "classColor",
        dynamicPalette = "playerClass",
        appearance = { gradient = true, gradientStrength = 0.78, materialDepth = 0.18, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 0.96, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 1 },
        geometry = { family = "continuous", radius = 8, border = 1, controlShape = "pill" },
    },
    modernUI2010 = {
        label = "ModernUI2010",
        description = "Sharp square panels, 1 px black borders, matte charcoal surfaces and classic blue focus.",
        palette = "modernUI2010",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 1 },
        geometry = { family = "square", radius = 4, border = 1, controlShape = "square" },
    },
    gridClassic = {
        label = "Classic Grid",
        description = "Compact flat panels, hard one-pixel structure and familiar blue selection.",
        palette = "grid",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0.06, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 1, hoverStyle = "softFill", hoverIntensity = 0.72 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "round" },
    },
    cleanStudio = {
        label = "Clean Studio",
        description = "Neutral matte panels with a crisp white accent and minimal depth.",
        palette = "cleanStudio",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0.04, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 1 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "round" },
    },
    cleanModern = {
        label = "Clean Modern",
        description = "Matte charcoal studio panels, crisp white focus and minimal depth.",
        palette = "cleanModern",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0.04, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 1 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "round" },
    },
    glass = {
        label = "Glass",
        description = "Smoked near-black glass with crisp hairlines and restrained class-color focus.",
        palette = "glass",
        dynamicPalette = "playerClassGlass",
        appearance = { gradient = true, gradientStrength = 0.50, materialDepth = 0.14, gradientDirection = "VERTICAL", shellOpacity = 0.92,
            panelOpacity = 0.92, controlOpacity = 0.96, borderOpacity = 0.72, hoverStyle = "softFill", hoverIntensity = 0.68,
            iconBorderStyle = "quality", iconBorderThickness = 1, iconBorderPadding = 1, iconBorderOpacity = 0.78 },
        geometry = { family = "continuous", radius = 12, border = 1, controlShape = "continuous" },
    },
    foreverGlass = {
        label = "MSUF Forever Glass",
        description = "The Glass material with MSUF Forever graphite, ivory and muted-gold colors.",
        palette = "foreverGlass",
        appearance = { gradient = true, gradientStrength = 0.50, materialDepth = 0.14, gradientDirection = "VERTICAL", shellOpacity = 0.92,
            panelOpacity = 0.92, controlOpacity = 0.96, borderOpacity = 0.72, hoverStyle = "softFill", hoverIntensity = 0.68,
            iconBorderStyle = "quality", iconBorderThickness = 1, iconBorderPadding = 1, iconBorderOpacity = 0.78 },
        geometry = { family = "continuous", radius = 12, border = 1, controlShape = "continuous" },
    },
    studioFlat = {
        label = "Studio Flat",
        description = "Quiet graphite surfaces, compact corners and no decorative shading.",
        palette = "studio",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 0.85, hoverStyle = "softFill", hoverIntensity = 0.55 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "continuous" },
    },
    obsidian = {
        label = "Obsidian",
        description = "Monochrome depth with softened outlines and cool silver interaction states.",
        palette = "monochrome",
        appearance = { gradient = true, gradientStrength = 0.25, materialDepth = 0.22, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 0.98, controlOpacity = 1, borderOpacity = 0.7, hoverStyle = "outline", hoverIntensity = 0.75 },
        geometry = { family = "continuous", radius = 6, border = 1, controlShape = "continuous" },
    },
    nightGlass = {
        label = "Night Glass",
        description = "Cool transparent blue layers with generous curves and low-key highlights.",
        palette = "frost",
        appearance = { gradient = true, gradientStrength = 0.72, materialDepth = 0.30, gradientDirection = "VERTICAL", shellOpacity = 0.82,
            panelOpacity = 0.74, controlOpacity = 0.94, borderOpacity = 0.8, hoverStyle = "softFill", hoverIntensity = 0.45 },
        geometry = { family = "squircle", radius = 12, border = 1, controlShape = "pill" },
    },
    arcane = {
        label = "Arcane",
        description = "Horizontal violet energy, stronger framing and sculpted squircle controls.",
        palette = "violet",
        appearance = { gradient = true, gradientStrength = 0.8, materialDepth = 0.20, gradientDirection = "HORIZONTAL", shellOpacity = 1,
            panelOpacity = 0.94, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 1 },
        geometry = { family = "squircle", radius = 8, border = 2, controlShape = "squircle" },
    },
    emberGlow = {
        label = "Ember Glow",
        description = "Warm ember focus over dark materials with soft selected-state fills.",
        palette = "ember",
        appearance = { gradient = true, gradientStrength = 0.9, materialDepth = 0.18, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 0.96, controlOpacity = 1, borderOpacity = 0.9, hoverStyle = "softFill", hoverIntensity = 0.55 },
        geometry = { family = "continuous", radius = 8, border = 1, controlShape = "pill" },
    },
    carbon = {
        label = "Carbon",
        description = "Matte black with cool blue focus and compact corners.",
        palette = "carbon",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 0.80, hoverStyle = "outline", hoverIntensity = 0.80 },
        geometry = { family = "continuous", radius = 6, border = 1, controlShape = "round" },
    },
    blueprint = {
        label = "Blueprint",
        description = "Navy panels, slim blue lines and compact controls.",
        palette = "blueprint",
        appearance = { gradient = true, gradientStrength = 0.25, materialDepth = 0.08, gradientDirection = "HORIZONTAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 0.90, hoverStyle = "outline", hoverIntensity = 0.76 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "continuous" },
    },
    patina = {
        label = "Patina",
        description = "Dark teal with a small copper secondary accent.",
        palette = "patina",
        appearance = { gradient = true, gradientStrength = 0.45, materialDepth = 0.16, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 0.96, controlOpacity = 1, borderOpacity = 0.88, hoverStyle = "softFill", hoverIntensity = 0.48 },
        geometry = { family = "continuous", radius = 8, border = 1, controlShape = "pill" },
    },
    moss = {
        label = "Moss",
        description = "Warm charcoal with muted green controls.",
        palette = "moss",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0.06, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 0.78, hoverStyle = "softFill", hoverIntensity = 0.40 },
        geometry = { family = "continuous", radius = 8, border = 1, controlShape = "continuous" },
    },
    dune = {
        label = "Dune",
        description = "Warm brown-black panels with sand-copper focus.",
        palette = "dune",
        appearance = { gradient = true, gradientStrength = 0.30, materialDepth = 0.12, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 0.98, controlOpacity = 1, borderOpacity = 0.88, hoverStyle = "softFill", hoverIntensity = 0.44 },
        geometry = { family = "squircle", radius = 8, border = 1, controlShape = "continuous" },
    },
    workshop = {
        label = "Workshop",
        description = "Steel panels, technical blue controls and safety-yellow details.",
        palette = "workshop",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 0.85 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "round" },
    },
    signal = {
        label = "Signal",
        description = "Near-black panels with a direct orange focus color.",
        palette = "signal",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0.02, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 1, hoverStyle = "outline", hoverIntensity = 1 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "round" },
    },
    merlot = {
        label = "Merlot",
        description = "Wine-black panels with dusty rose controls.",
        palette = "merlot",
        appearance = { gradient = true, gradientStrength = 0.28, materialDepth = 0.12, gradientDirection = "HORIZONTAL", shellOpacity = 1,
            panelOpacity = 0.96, controlOpacity = 1, borderOpacity = 0.86, hoverStyle = "softFill", hoverIntensity = 0.42 },
        geometry = { family = "squircle", radius = 8, border = 1, controlShape = "pill" },
    },
    lilac = {
        label = "Lilac",
        description = "Soft violet-black panels with wide curves.",
        palette = "lilac",
        appearance = { gradient = true, gradientStrength = 0.20, materialDepth = 0.08, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 0.98, controlOpacity = 1, borderOpacity = 0.76, hoverStyle = "outline", hoverIntensity = 0.72 },
        geometry = { family = "squircle", radius = 12, border = 1, controlShape = "continuous" },
    },
    gallery = {
        label = "Gallery",
        description = "Aubergine panels with mint controls and warm details.",
        palette = "gallery",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0.05, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 0.72, hoverStyle = "softFill", hoverIntensity = 0.45 },
        geometry = { family = "continuous", radius = 8, border = 1, controlShape = "continuous" },
    },
    deepSea = {
        label = "Deep Sea",
        description = "Deep navy panels with clean cyan-blue focus.",
        palette = "deepSea",
        appearance = { gradient = true, gradientStrength = 0.38, materialDepth = 0.18, gradientDirection = "VERTICAL", shellOpacity = 0.95,
            panelOpacity = 0.92, controlOpacity = 0.98, borderOpacity = 0.82, hoverStyle = "softFill", hoverIntensity = 0.48 },
        geometry = { family = "squircle", radius = 12, border = 1, controlShape = "pill" },
    },
    titanium = {
        label = "Titanium",
        description = "Cool gray layers with monochrome controls and thin borders.",
        palette = "titanium",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 0.68, hoverStyle = "outline", hoverIntensity = 0.72 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "continuous" },
    },
    citron = {
        label = "Citron",
        description = "Black-green panels with a sharp citrus accent.",
        palette = "citron",
        appearance = { gradient = false, gradientStrength = 0, materialDepth = 0.03, gradientDirection = "VERTICAL", shellOpacity = 1,
            panelOpacity = 1, controlOpacity = 1, borderOpacity = 0.90, hoverStyle = "outline", hoverIntensity = 0.82 },
        geometry = { family = "round", radius = 4, border = 1, controlShape = "round" },
    },
    inkSand = {
        label = "Ink & Sand",
        description = "Blue-black panels with a warm sand accent.",
        palette = "inkSand",
        appearance = { gradient = true, gradientStrength = 0.34, materialDepth = 0.15, gradientDirection = "HORIZONTAL", shellOpacity = 1,
            panelOpacity = 0.96, controlOpacity = 1, borderOpacity = 0.86, hoverStyle = "softFill", hoverIntensity = 0.46 },
        geometry = { family = "continuous", radius = 8, border = 1, controlShape = "pill" },
    },
}

NS.LookPresets.modern = NS.CopyValue(NS.LookPresets.glass)
NS.LookPresets.modern.label = "Modern"
NS.LookPresets.modern.description =
    "Floating smoked glass, soft corners and a restrained class-color focus."

-- Item-quality information remains the semantic baseline for every complete
-- look.  Applying a named look also resets these four appearance values so its
-- rendered result cannot inherit an unrelated previous icon configuration.
-- A look may still author a deliberate override, as Glass does for its airier
-- icon treatment.
for _, look in pairs(NS.LookPresets) do
    if look.appearance then
        look.appearance.iconBorderStyle = look.appearance.iconBorderStyle or "quality"
        look.appearance.iconBorderThickness = look.appearance.iconBorderThickness or 1
        look.appearance.iconBorderPadding = look.appearance.iconBorderPadding or 0
        look.appearance.iconBorderOpacity = look.appearance.iconBorderOpacity or 1
        if look.appearance.flatBlizzardButtons == nil then look.appearance.flatBlizzardButtons = true end
    end
end

for name, look in pairs(NS.LookPresets) do
    if name ~= "custom" then
        look.appearance.dropdownStyle = (name == "cleanModern" or name == "modernUI2010"
            or name == "glass" or name == "foreverGlass" or name == "modern") and "glass" or "theme"
        local classic = name == "foreverGlass" or name == "gridClassic"
            or name == "midnight"
        look.microStyle = classic and name ~= "midnight" and "forever"
            or name == "midnightDark" and "midnightDark" or "modern"
    end
end

-- Only newly created skin profiles use the client's default look.
-- Normalization fills missing fields on existing profiles but never replaces
-- their saved palette, look, opacity, or geometry.
do
    local defaultLookName = "cleanModern"
    local look = NS.LookPresets[defaultLookName]
    local colors = NS.CopyValue(NS.BaseColors)
    for key, value in pairs(NS.PresetOverrides[look.palette]) do
        colors[key] = NS.CopyValue(value)
    end
    for target, source in pairs(NS.MicroColorSources) do
        if not NS.PresetOverrides[look.palette][target] then
            colors[target] = NS.CopyValue(colors[source])
        end
    end
    NS.Defaults.theme.colors = colors
    for key, value in pairs(look.appearance) do NS.Defaults.theme[key] = value end
    for key, value in pairs(look.geometry) do NS.Defaults.geometry[key] = value end
    local micro = NS.Defaults.icons.microMenu
    for _, key in ipairs(NS.MicroMenuLookKeys) do
        micro[key] = NS.MicroMenuPresetValues[look.microStyle][key]
    end
    micro.preset = look.microStyle
    if NS.Client.isForever then
        local position = NS.MicroMenuPositionPresets.bottomCenter
        micro.layoutPoint, micro.layoutRelativePoint = position.point, position.relativePoint
        micro.layoutX, micro.layoutY = position.x, position.y
        micro.positionPreset = "bottomCenter"
    elseif NS.Client.isMainline then
        -- Retail Modern's two-column bar sits beside the factory Damage Meter.
        micro.orientation = "vertical"
        micro.buttonsPerLine = 6
        micro.scale = 0.7
        micro.layoutPoint, micro.layoutRelativePoint = "BOTTOMRIGHT", "BOTTOMRIGHT"
        micro.layoutX, micro.layoutY = -522, 0
        micro.positionPreset = "custom"
        -- Match both the meter base and the top edge of its DataTexts cap.
        NS.AlignRetailPanelMicroBar(micro)
    end
    NS.Defaults.theme.preset = look.palette
    NS.Defaults.theme.look = defaultLookName
end
