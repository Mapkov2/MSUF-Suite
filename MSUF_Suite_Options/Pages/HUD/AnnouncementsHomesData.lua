local _, P = ...
-- The Announcements tab's homes (format: Menu/EditorHomes.lua). Keys only: parts of HUDRegistryData2.lua and their
-- setting keys; the preview edits the text sizes and offsets and the banner's place (no rule).
local function Art(label, style) return { label = label, set = { showBoxArt = true, artStyle = style } } end
P.AnnouncementsHomesData = {
    homes = {
        { key = "banner", label = "Whole banner", sub = "Place, size, background, font", switch = "banner",
            parts = { "banner", "anchor" }, sections = { "+Size and place", "+Display", "Background", "Font" } },
        { key = "artwork", label = "Artwork", sub = "Lines, arrows, glow", switch = "artwork", parts = { "artwork" },
            sections = { "+Pick an artwork", "+How it looks" }, styles = { ["Pick an artwork"] = "tiles" } },
        { key = "frame", label = "Frame", sub = "Shape, color", switch = "frame", parts = { "frame" }, sections = { "+Frame" } },
        { key = "headline", label = "Headline", parts = { "headline" }, sections = { "+Colors" } },
        { key = "subtitle", label = "Second line", parts = { "subtitle" },
            sections = { "+Second line" } },
        { key = "zones", label = "Zones", switch = "zoneType", parts = { "zoneType" }, sections = { "+Zones" } },
        { key = "quests", label = "Quests", switch = "questType", parts = { "questType" }, sections = {} },
        { key = "achievements", label = "Achievements", switch = "achievementType", parts = { "achievementType" },
            sections = {} },
        { key = "level", label = "Level up", sub = "What you gained", switch = "levelType", parts = { "levelType" },
            sections = { "+Level up", "+What you gained" } },
        { key = "scenario", label = "Scenario and delve", switch = "scenarioType", parts = { "scenarioType" },
            sections = {} },
        { key = "events", label = "Other events", sub = "Instead of the game's banners", switch = "eventType",
            parts = { "eventType" }, sections = {} },
    },
    rules = {
        banner = {
            ["Size and place"] = "scale",
            ["Display"] = "duration animateBanner",
            ["headline/Colors"] = "colorStyle",
            ["Background"] = "backgroundOpacity backgroundTexture surfaceGradient surfaceTint surfaceDirection backgroundColor",
            ["Font"] = "font fontOutline fontRendering fontShadow fontShadowOpacity fontShadowDistance",
        },
        anchor = { ["Size and place"] = "anchor" },
        artwork = { ["Pick an artwork"] = "artStyle", ["How it looks"] = "bannerGleam artOpacity artAccentColor" },
        frame = { ["Frame"] = "frameStyle frameThickness frameOpacity frameColorSource frameColor" },
        subtitle = { ["Second line"] = "subtitleColor" },
        zoneType = { ["headline/Colors"] = "zoneColor", ["Zones"] = "hideNewAreaSubtitle" },
        questType = { ["headline/Colors"] = "questColor" },
        achievementType = { ["headline/Colors"] = "achievementColor" },
        levelType = { ["headline/Colors"] = "levelColor", ["Level up"] = "levelClean",
            ["What you gained"] = "levelHealth levelPower levelTalents levelAttributes" },
        scenarioType = { ["headline/Colors"] = "scenarioColor" },
        eventType = { ["headline/Colors"] = "noticeColor" },
    },
    -- artStyle 1-5 (Catalog/HUD.lua: Classic lines, Twin arrows, Gilded edges, Soft glow, Wayfarer); No artwork turns the
    -- artwork off and keeps the style.
    tiles = {
        ["artwork/Pick an artwork"] = {
            Art("Classic lines", 1), Art("Twin arrows", 2), Art("Gilded edges", 3), Art("Soft glow", 4), Art("Wayfarer", 5),
            { label = "No artwork", set = { showBoxArt = false } },
        },
    },
}

-- Only WoW Forever has biomes: the line's home follows the second line's.
if P.Suite.Client.isForever then
    local data = P.AnnouncementsHomesData
    table.insert(data.homes, 6, { key = "biome", label = "Biome line", switch = "biome", parts = { "biome" },
        sections = { "+Biome line" } })
    data.rules.biome = { ["Biome line"] = "biomeForestColor biomeMarshColor biomeWastelandColor biomeDesertColor biomeSnowyColor "
        .. "biomeMountainousColor biomeHauntedColor biomeCavernousColor biomeCityColor" }
end
