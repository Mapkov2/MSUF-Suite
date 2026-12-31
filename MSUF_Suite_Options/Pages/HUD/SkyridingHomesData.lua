local _, P = ...
-- The Skyriding tab's homes (Retail; format: Menu/EditorHomes.lua): list rows, sections and picture tiles, keyed on
-- the registry's part and setting keys (HUDRegistryData2.lua).
-- A style tile writes the style and its catalog preset (NS.SkyridingLookPresets), as the Style choice does; every
-- color of the preset is in the section picker, including the bar colors.
local RGB = P.Suite.RGB
-- EditorContent loads on demand after login, when the Class Style palette already holds the player's class.
local function Style(label, look)
    local preset = P.Suite.SkyridingLookPresets[look]
    local set = { look = look }
    if not preset then return { label = label, set = set } end
    for key, value in pairs(preset) do set[key] = value end
    return { label = label, set = set, colors = { { RGB(preset.accentColor) }, { RGB(preset.panelColor) } } }
end

P.SkyridingHomesData = {
    homes = {
        { key = "whole", label = "Whole display", sub = "Layout, colors, panel, size", switch = "skyriding",
            parts = { "skyriding", "anchor" }, sections = { "+Layout", "+Colors", "Panel", "Bars", "Size and place" },
            styles = { ["Layout"] = "tiles", ["Colors"] = "tiles" } },
        { key = "whenShown", label = "When shown", sub = "Only while airborne", parts = { "visibility" }, sections = { "+When it shows" } },
        { key = "text", label = "Text", sub = "Font, outline, shadow", parts = { "skyText" }, sections = { "+Font", "Shadow" } },
        { key = "speed", label = "Speed bar", sub = "Maximum, Thrill speed", switch = "skySpeed", parts = { "skySpeed" },
            sections = { "+Speed" } },
        { key = "vigor", label = "Vigor", sub = "Bars or gems, sound", switch = "skyVigor", parts = { "skyVigor" },
            sections = { "+How it looks", "Sound" } },
        { key = "wind", label = "Second Wind", switch = "skyWind", parts = { "skyWind" }, sections = {} },
        { key = "surge", label = "Whirling Surge", sub = "Icon size", switch = "skySurge", parts = { "skySurge" }, sections = { "+Size" } },
    },
    rules = {
        skyriding = {
            ["Layout"] = "displayStyle",
            ["Colors"] = "look panelColor borderColor trackColor textColor mutedColor",
            ["Panel"] = "panelOpacity panelTexture surfaceGradient surfaceTint surfaceDirection borderSize trackOpacity trackTexture",
            ["Bars"] = "barTexture glossEnabled glossStrength barHeight rowGap",
            ["Size and place"] = "scale",
        },
        anchor = { ["Size and place"] = "point" },
        visibility = { ["When it shows"] = "airborneOnly" },
        skyText = { ["Font"] = "font fontOutline fontRendering", ["Shadow"] = "fontShadow fontShadowOpacity fontShadowDistance" },
        skySpeed = { ["Speed"] = "speedMax thrillSpeed", ["whole/Colors"] = "thrillColor" },
        skyVigor = { ["How it looks"] = "vigorDisplay gemScale", ["whole/Colors"] = "accentColor", ["Sound"] = "chargeSound" },
        skyWind = { ["whole/Colors"] = "windColor" },
        skySurge = { ["Size"] = "surgeAutoSize" },
    },
    -- Catalog choices (QualityOfLifeIndicators.lua): displayStyle Framed, Minimal; look Midnight Blue, Midnight Dark,
    -- MSUF Forever, Custom, Clean Modern, Class Style.
    tiles = {
        ["whole/Layout"] = { { label = "Framed", set = { displayStyle = 1 } }, { label = "Minimal", set = { displayStyle = 2 } } },
        ["whole/Colors"] = {
            Style("Midnight Dark", 2), Style("Midnight Blue", 1), Style("MSUF Forever", 3),
            Style("Clean Modern", 5), Style("Class Style", 6), Style("Custom", 4),
        },
    },
}
