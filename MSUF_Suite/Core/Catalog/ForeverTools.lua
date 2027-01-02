local _, NS = ...
local Tooltips = NS.CatalogBuild.ForAddon("MSUF_Suite_Tooltips")
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local Forever = NS.CatalogBuild.Forever

B.Module("foreverFlightPoints", {
    title = "Show all flight points (Forever)",
    description = "Show discovered and undiscovered flight points from both factions on zone and continent maps.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Forever,
})

B.Module("foreverWorldMap", {
    title = "World map information (Forever)",
    description = "Zone levels and travel markers on the world map; click a marker to place a map pin.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Forever,
})
B.Section("foreverWorldMap", "forever_world_map", "World map information", {
    B.Bool("zoneLevels", "Show zone level ranges", true),
    B.Tooltip(B.Bool("layerID", "Show observed layer ID"),
        "Estimated from nearby NPCs; players on the same layer can see different IDs."),
    B.Bool("transports", "Show boats, zeppelins and skycutters", true),
    B.Bool("flightPoints", "Show flight points", true),
    B.Bool("dungeonEntrances", "Show dungeon entrances and approaches", true),
    B.Bool("zoneRoutes", "Show roads to nearby zones", true),
    B.Bool("onlyOwnFaction", "Hide travel markers for the other faction", true),
    B.Number("pinSize", "Map marker size", 20, 12, 32),
})

B.Module("foreverPartyMap", {
    title = "Party members on the world map (Forever)",
    defaultEnabled = true, page = "suite_qualityOfLife", available = Forever,
})

B.Module("professionHints", {
    title = "Profession hints (Forever)",
    description = "Hover over a profession skill bar for recipes, gathering zones, and where to learn the next rank.",
    optIn = true, defaultEnabled = NS.Client.isForever == true, page = "suite_qualityOfLife", available = Forever,
})

Tooltips.Module("gatheringTooltips", {
    title = "Gathering tooltips (Forever)",
    description = "Show the required and current profession skill for known herbs and ore deposits.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Forever,
}).rules.enabled.label = "Gathering skill"
B.Section("gatheringTooltips", "gathering_tooltips", "Gathering skill", {
    B.Bool("worldTooltips", "Show gathering skill on world objects", true),
    B.Bool("minimapTooltips", "Show gathering skill on minimap nodes", true),
    B.Bool("lockboxSkill", "Show lockpicking skill on lockboxes", false),
    B.Bool("skillColors", "Color gathering information by skill margin", true),
})
