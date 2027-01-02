local _, P = ...
-- The Experience bar tab's homes (format: Menu/EditorHomes.lua): the rows of the flat list, the sections each
-- home's settings column shows and the picture tiles. Data only, keyed on registry part and setting keys
-- (XPBarRegistry.lua).
-- Whole bar: the module's own switch (the old pinned row); the global part's colors and layout are tiles.
local RGB = P.Suite.RGB
-- EditorContent loads on demand after login, when the Class Style palette already holds the player's class.
-- The bar's fill and background of a style: the runtime paints the shared Suite palette
-- (MSUF_Suite_QualityOfLife/Experience/ExperienceBar.lua ApplyLook: NS.ChatLookPresets).
local function Swatches(look)
    local preset = P.Suite.ChatLookPresets[look]
    return { { RGB(preset.accentColor) }, { RGB(preset.panelColor) } }
end

local function Font(prefix)
    return prefix .. "Font " .. prefix .. "Outline " .. prefix .. "Rendering " .. prefix .. "Shadow "
        .. prefix .. "ShadowOpacity " .. prefix .. "ShadowDistance " .. prefix .. "Color"
end

P.XPBarHomesData = {
    homes = {
        { key = "whole", label = "Whole bar", sub = "Layout, style, size, place", switch = "whole", parts = { "whole", "anchor" },
            sections = { "+Layout", "+Colors", "~What it counts", "Track", "Hide the game's own bar", "Size and place" },
            styles = { ["Layout"] = "tiles", ["Colors"] = "tiles" }, switches = { ["Hide the game's own bar"] = "hideBlizzard" } },
        { key = "whenShown", label = "When shown", sub = "Only on gain, max level, fading", parts = { "animation", "visibility" },
            sections = { "+When it shows", "+Fading" } },
        { key = "bar", label = "Bar", sub = "Texture, color, rested XP, lines", parts = { "fill", "rested", "divisions" },
            sections = { "+Texture", "+Color", "+On the bar" } },
        { key = "petXP", label = "Pet XP bar", sub = "Move in Edit Mode", switch = "petXP", parts = { "petXP" },
            sections = { "+What it shows", "+Color", "+Size and place" } },
        -- The background has no switch of its own: the row's switch is the border's (outline thickness 0 = off).
        { key = "background", label = "Background", sub = "Border, color", switch = "outline", parts = { "background", "outline" },
            sections = { "+Bar background", "+Panel", "+Border", "+Color" } },
        { key = "level", label = "Level", switch = "level", parts = { "level" }, sections = { "+What it shows", "+Font", "Place" } },
        { key = "xp", label = "Current XP", switch = "xp", parts = { "xp" }, sections = { "+What it shows", "+Font", "Place" } },
        { key = "percent", label = "Percent", switch = "percent", parts = { "percent" }, sections = { "+What it shows", "+Font", "Place" } },
        { key = "session", label = "XP this session", switch = "session", parts = { "session" },
            sections = { "+What it shows", "+Font", "Place" } },
        { key = "rate", label = "XP per hour", switch = "rate", parts = { "rate" }, sections = { "+What it shows", "+Font", "Place" } },
        { key = "eta", label = "Time to level", switch = "eta", parts = { "eta" }, sections = { "+What it shows", "+Font", "Place" } },
        { key = "levelTime", label = "Time played", switch = "levelTime", parts = { "levelTime" },
            sections = { "+What it shows", "+Font", "Place" } },
    },
    rules = {
        whole = {
            ["Layout"] = "displayStyle",
            ["Colors"] = "look separateTextColor customText",
            ["Track"] = "track",
            ["Hide the game's own bar"] = "hideBlizzard hideBlizzardTracking",
            ["Size and place"] = "scale",
        },
        anchor = { ["Size and place"] = "point" },
        petXP = { ["What it shows"] = "petText", ["Color"] = "petColor", ["Size and place"] = "petPoint" },
        animation = { ["When it shows"] = "showOnGain", ["Fading"] = "displaySeconds fadeIn fadeOut" },
        visibility = { ["When it shows"] = "hideAtMax" },
        fill = { ["Texture"] = "barTexture", ["Color"] = "customFill" },
        rested = { ["Color"] = "customRested", ["On the bar"] = "showRested" },
        divisions = { ["On the bar"] = "showSegments" },
        background = { ["Bar background"] = "backgroundTexture trackOpacity",
            ["Panel"] = "panelOpacity panelTexture surfaceGradient surfaceTint surfaceDirection", ["Color"] = "customPanel" },
        outline = { ["Border"] = "borderSize", ["Color"] = "customBorder" },
        level = { ["What it shows"] = "levelTextVisibility levelTextFormat levelTextNumbers", ["Font"] = Font("levelText"),
            ["Place"] = "levelTextAnchor" },
        xp = { ["What it shows"] = "xpTextVisibility xpTextFormat xpTextNumbers", ["Font"] = Font("xpText"),
            ["Place"] = "xpTextAnchor" },
        percent = { ["What it shows"] = "percentTextVisibility percentTextFormat", ["Font"] = Font("percentText"),
            ["Place"] = "percentTextAnchor" },
        session = { ["What it shows"] = "sessionTextFormat sessionTextNumbers", ["Font"] = Font("sessionText"),
            ["Place"] = "sessionTextAnchor" },
        rate = { ["What it shows"] = "rateTextFormat rateTextNumbers", ["Font"] = Font("rateText"),
            ["Place"] = "rateTextAnchor" },
        eta = { ["What it shows"] = "etaTextFormat", ["Font"] = Font("etaText"), ["Place"] = "etaTextAnchor" },
        levelTime = { ["What it shows"] = "levelTimeTextFormat", ["Font"] = Font("levelTimeText"),
            ["Place"] = "levelTimeTextAnchor" },
    },
    -- Catalog choices (QualityOfLifeIndicators.lua): displayStyle Framed, Minimal, Segmented, Single row; look Midnight Blue,
    -- Midnight Dark, MSUF Forever, Custom, Clean Modern, Class Style.
    tiles = {
        ["whole/Layout"] = {
            { label = "Framed", set = { displayStyle = 1 } }, { label = "Minimal", set = { displayStyle = 2 } },
            { label = "Segmented", set = { displayStyle = 3 } }, { label = "Single row", set = { displayStyle = 4 } },
        },
        ["whole/Colors"] = {
            { label = "Midnight Dark", colors = Swatches(2), set = { look = 2 } },
            { label = "Midnight Blue", colors = Swatches(1), set = { look = 1 } },
            { label = "MSUF Forever", colors = Swatches(3), set = { look = 3 } },
            { label = "Clean Modern", colors = Swatches(5), set = { look = 5 } },
            { label = "Class Style", colors = Swatches(6), set = { look = 6 } },
            { label = "My colors", set = { look = 4 } },
        },
    },
}
-- WoW Forever only: the part exists on that client alone, its switch is all it has.
if P.Suite.Client.isForever then
    local homes = P.XPBarHomesData.homes
    homes[#homes + 1] = { key = "questXP", label = "Forever XP Optimizer", sub = "What gives the most XP", switch = "questXP",
        parts = { "questXP" }, sections = {} }
end
