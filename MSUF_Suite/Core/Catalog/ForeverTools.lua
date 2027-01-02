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
    B.Tooltip(B.Bool("unexplored", "Show unexplored areas"),
        "Shows the parts of a zone map your character has not discovered yet. They are darker than the parts you know."),
    B.Number("unexploredBrightness", "Unexplored area brightness (%)", 55, 20, 100, 5),
})
NS.SuiteCatalog.foreverWorldMap.rules.unexploredBrightness.enableKey = "unexplored"

B.Module("foreverPartyMap", {
    title = "Party members on the world map (Forever)",
    defaultEnabled = true, page = "suite_qualityOfLife", available = Forever,
})

B.Module("foreverTracking", {
    title = "Keep tracking on (Forever)",
    description = "Turns your tracking back on after a login, a loading screen or a death.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Forever,
})

-- Class displays and battleground timers: one movable host each. MSUF Edit
-- Mode sets the position, so the three position rules have no row.
local function ForClass(class, reason)
    return function()
        if not NS.Client.isForever then return Forever() end
        local _, own = UnitClass("player")
        if not NS.Public(own) or own ~= class then return false, reason end
        return true
    end
end
local function Display(id, section, title, name, element, available, description, x, y, rows)
    B.Module(id, {
        title = name, description = description,
        optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
        available = available, editElement = element,
    })
    for _, rule in ipairs({
        B.Number("scale", "Scale (%)", 100, 50, 200, 5),
        B.Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
        B.FrameAnchor(),
        B.Number("x", "Horizontal position", x, -4000, 4000),
        B.Number("y", "Vertical position", y, -3000, 3000),
    }) do rows[#rows + 1] = rule end
    B.Section(id, section, title, rows)
    local rules = NS.SuiteCatalog[id].rules
    for _, key in ipairs({ "point", "x", "y" }) do rules[key].hidden = true end
end
Display("battlegroundTimers", "battleground_timers", "Battleground timers", "Battleground timers (Forever)", "timers", Forever,
    "Shows how long until an attacked base, tower or graveyard changes hands in Alterac Valley and Arathi Basin.",
    0, 260, { B.Font("font", "Font") })
Display("igniteTracker", "ignite_tracker", "Ignite tracker", "Ignite tracker (Forever Mage)", "cue", ForClass("MAGE", "Available only to Mages"),
    "Shows the time left on your Ignite on the target. The damage per tick appears while the game lets addons read it.",
    0, -130, { B.Font("font", "Font") })
Display("powershiftPreview", "powershift_preview", "Powershift preview", "Powershift preview (Forever Druid)", "cue", ForClass("DRUID", "Available only to Druids"),
    "Shows the energy you would have after shifting into Cat Form now, and how many shifts your mana allows. Needs the Furor talent.",
    0, -130, { B.Bool("combatOnly", "Show only in combat", true), B.Font("font", "Font") })
Display("totemSets", "totem_sets", "Totem sets", "Totem sets (Forever Shaman)", "sets", ForClass("SHAMAN", "Available only to Shamans"),
    "Shows every totem set you have learned as its own row. Right-click a totem outside combat to choose another.",
    0, -220, { B.Number("buttonSize", "Button size", 34, 20, 60), B.Number("spacing", "Button spacing", 3, 0, 12) })

for _, card in ipairs({
    { "battlegroundTimers", "battleground_timers", "Battleground timers" },
    { "igniteTracker", "ignite_tracker", "Ignite tracker" },
    { "powershiftPreview", "powershift_preview", "Powershift preview" },
}) do
    B.TextStyle(card[1], card[2], card[3])
    B.Add(card[1], B.QoLTextColor(card[1], "textColor", "Text color"), card[2], card[3])
    NS.AddQoLVisualStyle(card[1], card[2], card[3])
end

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
