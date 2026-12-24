local _, Presets = ...
-- Raw look keys only. suite_damage_meter_looks_contract compares both cards with
-- the full setup profile. Factory files contain compact strings only.
Presets.BlizzardLooks = {
    source = Presets.BlizzardModuleCompact,
    damageMeter = {
        barColor = "e6ecf2", bgAlpha = 55, bgColor = "151310", borderColor = "807865", borderSize = 1,
        headerAlpha = 55, headerColor = "242017", leftColor = "ffffff", look = 4, rightColor = "ffffff",
        titleColor = "ffd54a", trackAlpha = 42, trackColor = "101010",
    },
    minimap = {
        borderAlpha = 95, borderClassColor = false, borderColor = "c5ad6a", borderSize = 0, outerBorderSize = 0,
        shadowAlpha = 45, shadowColor = "000000", shadowSize = 0, shape = 2, styleAlpha = 100, styleBackdrop = false,
        styleBackdropAlpha = 82, styleBackdropColor = "101010", styleBackdropPadding = 4, styleBlend = 1,
        styleColor = "ffffff", styleGlow = false, styleGlowAlpha = 50, styleGlowColor = "7963bf", styleGlowScale = 145,
        stylePlacement = 1, stylePreset = 1, styleRotation = 0, styleScale = 100, styleTexture = 8,
        styleTexturePath = "", styleX = 0, styleY = 0,
    },
}

-- Last file of the addon: the core loader (MSUF_Suite/Core/Presets.lua) takes
-- every preset string from this addon's table and marks the presets loaded.
getmetatable(Presets).__index.Presets.Publish(Presets)
