local _, P = ...
-- The Flight timer tab's homes (WoW Forever; format: Menu/EditorHomes.lua): list rows, sections and the layout tiles,
-- keyed on the registry's part and setting keys (HUDRegistryData2.lua). The Timer bar's Style stays a choice: it
-- also writes its bar color (the catalog's look presets, FlightBarLooks).
P.FlightTimerHomesData = {
    palette = true,
    homes = {
        { key = "whole", label = "Whole timer", sub = "Layout and size", switch = "flightTimer", parts = { "flightTimer" },
            sections = { "+Layout", "+What it shows", "+Size" }, styles = { ["Layout"] = "tiles" } },
        { key = "background", label = "Background and border", sub = "Color, texture, opacity", parts = {},
            sections = { "+Background", "+Border" } },
        { key = "bar", label = "Timer bar", sub = "Style, texture, color", parts = { "flightBar" },
            sections = { "+How it looks", "+Bar background", "+Spark", "Experience bar" } },
        { key = "text", label = "Text", sub = "Font, size, colors", parts = {},
            sections = { "+Font", "+Colors", "Text shadow" } },
        { key = "whenShown", label = "When shown", sub = "Hide the timer", parts = { "visibility" }, sections = { "+When it shows" } },
    },
    rules = {
        flightTimer = {
            ["Layout"] = "displayStyle",
            ["What it shows"] = "showStops routePreview arrivalClock",
            ["background/Background"] = "backgroundOpacity backgroundTexture surfaceGradient surfaceTint surfaceDirection backgroundColor",
            ["background/Border"] = "borderSize borderOpacity borderColor",
            ["text/Font"] = "font timerFontSize fontOutline fontRendering",
            ["text/Colors"] = "classColor textColor timerColor secondaryTextColor",
            ["text/Text shadow"] = "fontShadow fontShadowOpacity fontShadowDistance",
            ["Size"] = "scale",
        },
        flightBar = {
            ["How it looks"] = "barLook barTexture barOpacity barColor journeyBarColor",
            ["Bar background"] = "trackOpacity trackTexture trackColor", ["Spark"] = "barSpark sparkColor",
            ["Experience bar"] = "replaceXPBar",
        },
        visibility = { ["When it shows"] = "hideDisplay" },
    },
    -- Catalog choices (QualityOfLifeDetails.lua): Card, Timer bar, Modern RPG, Blizzard Classic.
    tiles = {
        ["whole/Layout"] = {
            { label = "Card", set = { displayStyle = 1 } }, { label = "Timer bar", set = { displayStyle = 2 } },
            { label = "Modern RPG", set = { displayStyle = 3 } }, { label = "Blizzard Classic", set = { displayStyle = 4 } },
        },
    },
}
