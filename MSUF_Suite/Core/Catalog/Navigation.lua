local _, NS = ...
local Build = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local Bool, Number, Choice, Color = Build.Bool, Build.Number, Build.Choice, Build.Color

local spec = Build.Module("navigation", {
    title = "Navigation and waypoints", page = "suite_qualityOfLife", optIn = true, defaultEnabled = false,
    description = "Follow quests, map pins and saved places with a world marker, destination card and direction arrow.",
    available = function()
        return C_Navigation ~= nil, "World navigation is not available on this client."
    end,
})
Build.Section("navigation", "navigation_basics", "Navigation", {
    Choice("look", "Navigation preset", 1, { "Balanced", "Compact", "Atmospheric", "Custom" }),
    Choice("display", "World marker display", 1, { "Automatic", "Waypoint only", "Destination card only" }),
    Number("nearDistance", "Show destination card within (yards)", 80, 10, 500, 5),
    Number("hideDistance", "Hide within (yards, 0 = never)", 0, 0, 50),
    Bool("navigator", "Show direction when the destination is off-screen", true),
    Choice("navigatorStyle", "Off-screen direction display", 1, { "Arrow and symbol", "Arrow only", "Symbol only" }),
    Choice("units", "Distance units", 1, { "Yards", "Meters" }),
    Bool("showDistance", "Show destination distance", true),
    Bool("showETA", "Show estimated travel time"),
    Bool("showName", "Show destination name", true),
    Bool("showInfo", "Show destination details", true),
    Bool("showInCombat", "Show navigation in combat", true),
    Bool("showWithHiddenUI", "Show navigation when the interface is hidden"),
    Bool("fadeOnHover", "Fade navigation under the pointer", true),
    Bool("rightClickClear", "Right-click navigation to stop tracking"),
})
Build.Section("navigation", "navigation_appearance", "Appearance", {
    Number("markerSize", "Waypoint symbol size", 34, 16, 80),
    Choice("shape", "Waypoint symbol shape", 1, { "Diamond", "Circle" }),
    Bool("beam", "Show waypoint light beam", true),
    Bool("beamPulse", "Animate the light beam", true),
    Number("beamHeight", "Light beam height", 180, 40, 500, 5),
    Number("beamOpacity", "Light beam opacity (%)", 45, 0, 100, 5),
    Number("opacity", "Navigation opacity (%)", 95, 10, 100, 5),
    Number("cardWidth", "Destination card width", 280, 180, 480, 10),
    Number("fontSize", "Navigation text size", 14, 10, 24),
    Build.Font("font", "Navigation font"),
    Color("textColor", "Destination color", "ffffff"),
    Color("detailColor", "Secondary text color", "ccd9e6"),
    Color("distanceColor", "Distance", "d9e6f2"),
    Bool("worldScale", "Scale the waypoint with its distance"),
    Number("minScale", "Minimum waypoint scale (%)", 65, 30, 100, 5),
    Number("maxScale", "Maximum waypoint scale (%)", 120, 100, 180, 5),
    Number("navigatorX", "Direction display horizontal offset", 0, -600, 600),
    Number("navigatorY", "Direction display vertical offset", 0, -400, 400),
    Bool("dynamicOffset", "Use adaptive direction spacing"),
    Color("questColor", "Active quest color", "f2cf73"),
    Color("completeColor", "Completed quest color", "8bd6a3"),
    Color("repeatColor", "Repeatable quest color", "80bfff"),
    Color("importantColor", "Campaign quest color", "e9a7ff"),
    Color("pinColor", "Map pin color", "8ecfff"),
    Color("beamColor", "Light beam color", "b5e1ff"),
    Color("backgroundColor", "Destination card background", "111820"),
})
Build.TextStyle("navigation", "navigation_appearance", "Appearance")
Build.Section("navigation", "navigation_sources", "Destinations and maps", {
    Bool("trackQuests", "Follow the focused quest", true),
    Bool("trackerLinks", "Offer navigation in the objective tracker", true),
    Bool("trackPins", "Follow map waypoints", true),
    Bool("trackPOIs", "Follow tracked points of interest", true),
    Bool("mapPins", "Show saved places on the world map", true),
    Bool("flightMapPins", "Show the map pin and focused quest on the flight map", true),
    Bool("minimapPins", "Show nearby saved places on the minimap", true),
    Bool("minimapPlacement", "Ctrl-click the minimap to save a place"),
    Bool("autoTrackPins", "Follow a newly placed map pin", true),
    Bool("autoTrackLinks", "Follow a map pin opened from chat"),
    Bool("autoNext", "Continue to the next saved route stop on arrival"),
    Number("pinSize", "Saved map pin size", 20, 12, 32),
})
Build.Section("navigation", "navigation_audio", "Sounds", {
    Bool("sound", "Enable navigation sounds"),
    Bool("soundTarget", "Sound when the destination changes", true),
    Bool("soundNear", "Sound on entering the destination area", true),
    Bool("soundLeave", "Sound on leaving the destination area"),
    Number("soundDistance", "Sound proximity (yards)", 30, 5, 200, 5),
    Number("soundFile", "Custom navigation sound file ID (0 = default)", 0, 0, 10000000),
})
Build.Section("navigation", "navigation_integrations", "Guides and routes", {
    Bool("guideTomTom", "Follow TomTom destinations"),
    Bool("guideRestedXP", "Follow RestedXP destinations"),
    Bool("guideAPR", "Follow Azeroth Pilot Reloaded destinations"),
    Bool("guideMapzeroth", "Follow Mapzeroth travel steps"),
    Bool("replaceManual", "Let guide updates replace a manually selected destination"),
    Choice("pathfinding", "Route planning", 1, { "Direct destination", "FarstriderLib", "Mapzeroth" }),
})
spec.look = {
    key = "look", custom = 4,
    presets = {
        [1] = { markerSize = 34, beam = true, beamHeight = 180, beamOpacity = 45, fontSize = 14, opacity = 95 },
        [2] = { markerSize = 24, beam = false, beamHeight = 120, beamOpacity = 25, fontSize = 12, opacity = 90 },
        [3] = { markerSize = 42, beam = true, beamHeight = 300, beamOpacity = 60, fontSize = 16, opacity = 100 },
    },
    visualKeys = { markerSize = true, beam = true, beamHeight = true, beamOpacity = true, fontSize = true, opacity = true },
}
for _, key in ipairs({ "beamPulse", "beamHeight", "beamOpacity", "beamColor" }) do spec.rules[key].enableKey = "beam" end
spec.rules.navigatorStyle.enableKey = "navigator"
for _, key in ipairs({ "minScale", "maxScale" }) do spec.rules[key].enableKey = "worldScale" end
for _, key in ipairs({ "soundTarget", "soundNear", "soundLeave", "soundDistance", "soundFile" }) do
    spec.rules[key].enableKey = "sound"
end
Build.Tooltip(spec.rules.showInCombat,
    "Applies in the open world; in instances, navigation always pauses in combat.")
Build.Tooltip(spec.rules.guideTomTom,
    "Also follows Dugi and SilverDragon through TomTom; map pins use Follow map waypoints.")
Build.Tooltip(spec.rules.pathfinding, "Route providers are separate addons; plan with Plan current route.")

local hud = Build.Module("navigationHUD", {
    title = "Map overlay and compass", page = "suite_qualityOfLife", optIn = true, defaultEnabled = false,
    description = "Open a click-through map with a shortcut and add a separate heading compass.",
})
Build.Section("navigationHUD", "navigation_hud", "Map overlay and compass", {
    Choice("shortcutMode", "Map overlay shortcut", 1, { "Shift+M (default)", "Custom key binding" }),
    Bool("showCompass", "Compass"),
    Bool("showMarkers", "Show Suite markers", true),
    Bool("showWaypoint", "Show the active map waypoint", true),
    Bool("showMapMarkers", "Show nearby map markers", true),
    Bool("showQuestOffers", "Show available quest starts"),
    Bool("showMapServices", "Show known mailboxes and services"),
    Bool("showHandyNotes", "Use HandyNotes markers"),
    Bool("showQuestie", "Use Questie markers"),
    Bool("showNavigationMinimap", "Show navigation markers on the minimap"),
    Bool("showKnownGathering", "Show known gathering spots", true),
    Bool("showGatheringMinimap", "Show gathering spots on the minimap"),
    Bool("hideInCombat", "Hide in combat", true),
    Number("mapWidth", "Map overlay width", 360, 200, 600, 10),
    Number("mapOpacity", "Map opacity (%)", 55, 15, 95, 5),
    Choice("mapZoom", "Map overlay zoom", 2, { "Close-up", "Standard view", "Wide view" }),
    Number("compassWidth", "Compass width", 280, 180, 520, 10),
    Choice("compassStyle", "Artwork style", 1, { "Default", "Wayfarer", "Vector" }),
    Color("accentColor", "Accent color", "57c7df"),
    Build.Font("font", "Font"),
    Color("textColor", "Title", "f2f7ff"),
    Color("compassColor", "Compass", "", function()
        if NS.Suite.Config("navigationHUD").compassStyle == 2 then return 1, .92, .74 end
        return .95, .97, 1
    end),
    Color("markerColor", "Focus marker color", "ffffff"),
    Color("distanceColor", "Distance", "e0cb83"),
    Build.FrameAnchor("mapFrameAnchor"),
    Number("mapX", "Horizontal offset", 0, -4000, 4000),
    Number("mapY", "Vertical offset", 24, -4000, 4000),
    Build.FrameAnchor("compassFrameAnchor"),
    Number("compassX", "Horizontal offset", 0, -4000, 4000),
    Number("compassY", "Vertical offset", -62, -4000, 4000),
})
Build.TextStyle("navigationHUD", "navigation_hud", "Map overlay and compass")
hud.rules.compassColor.enableKey = "showCompass"
hud.rules.markerColor.enableKey, hud.rules.distanceColor.enableKey = "showCompass", "showCompass"
for _, key in ipairs({ "mapX", "mapY", "compassX", "compassY" }) do hud.rules[key].hidden = true end
hud.rules.compassWidth.enableKey = "showCompass"
hud.rules.compassStyle.enableKey = "showCompass"
for _, key in ipairs({ "showWaypoint", "showMapMarkers", "showQuestOffers", "showMapServices",
    "showHandyNotes", "showQuestie", "showNavigationMinimap", "showKnownGathering", "showGatheringMinimap" }) do
    hud.rules[key].enableKey = "showMarkers"
end
Build.Tooltip(hud.rules.showQuestOffers, "Shows quest starts available on Blizzard's world map.")
hud.rules.showMapServices.hidden = not NS.Client.isForever
Build.Tooltip(hud.rules.showMapServices,
    "Auction houses, banks, innkeepers and trainers too, where data is available.")
Build.Tooltip(hud.rules.showHandyNotes,
    "Needs HandyNotes loaded.")
Build.Tooltip(hud.rules.showQuestie,
    "WoW Forever only; a loaded QuestieDB also refines service locations.")
Build.Tooltip(hud.rules.showNavigationMinimap, "Also shows enabled quest, service and nearby map markers on the minimap.")
Build.Tooltip(hud.rules.showKnownGathering, "Also remembers your successful gathers.")
Build.Tooltip(hud.rules.showGatheringMinimap, "Alongside Blizzard's own tracking.")
