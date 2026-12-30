local _, P = ...
-- The Minimap editor registry (Suite pattern v2): every minimap setting in
-- exactly one part and group. Format: Menu/EditorRegistry.lua (the Nameplates
-- row format; MinimapRegistryData.lua holds the rows). Data only: the framework
-- builds the indexes on the first lookup, nothing here runs per frame.
--
-- Part row:  { key, label, listGroup, ALL, parent =, locked =, presence =, handles =, client = }
--            handles: the preview handle ids (MinimapPreview.lua; glow and plate are new ring handles,
--            MinimapPreviewMeta.lua). client: the part exists on that client only.
-- Group row: { id, setting, ... } in the order size, look, colors, text, shown, then the part's own groups.
-- Setting:   { key, ALL, section, flags }
--            key: a minimap rule, or "<module>:<rule>" of another catalog module (the expansion shortcuts
--            of mapLandingShortcuts, owned by this page through QualityOfLifeOwners).
--            section: the old section id (suite_minimap_<section>; "preview_offset_<key>" for the
--            preview-only offsets; "<page>:<section id>" on another page; false = none).
--            flags: basics; presence (+ off when the off value is not false); geometry (x | y | width |
--            height | size | layer: the preview edits it, never a slider, no row; font sizes too); editMode (a
--            screen position MSUF Edit Mode also moves); number (a number field without a slider: line
--            thickness, a scale or size the preview has no frame for); noControl + keep (a runtime
--            marker with no row that survives a part reset); hidden; editor ("<id>" or "overlay:<id>");
--            readOnly; client; hint (code in the hint table); shared (other parts it changes);
--            editor "choice" + control + label + choices, showWhen: one dropdown over several settings, rows that
--            come and go with a value (Pages/MergedRows.lua). A part with such a "Show as" choice over its switches
--            keeps all its records in one group, so it shows no group titles while a mode hides rows.
local Data = P.MinimapRegistryData

-- BEGIN REGISTRY TABLES
local LIST_GROUPS = {
    { id = "global" },
    { id = "map", title = "Frame" },
    { id = "texts", title = "Text" },
    { id = "buttons", title = "Buttons" },
}
local GROUP_TITLES = {
    "buttons", "Buttons",
    "outerFrame", "Outer frame",
    "rightClick", "Right-click menu - Suite",
    "hover", "Hover details",
    "mouseZoom", "Mouse and zoom",
    "time", "Time and date",
    "mouse", "Mouse",
    "updates", "Updates",
    "performance", "Performance colors",
    "durability", "Durability value",
    "place", "Place name",
    "menu", "Menu choices",
}
-- Old section ids (suite_minimap_<id>, favourites, links) -> "part group".
local function LegacySections() return {
    addons = "drawer shown",
    behavior = "map mouseZoom",
    meter = "map mouseZoom",
    dungeon = "queueStatus shown",
    elements = "minimap buttons",
    buttonRow_size = "minimap buttons",
    buttonRow_shown = "minimap buttons",
    hover_size = "map size",
    info_calendarday = "calendar shown",
    info_clock = "clock shown",
    info_colors = "fps performance",
    info_coordinates = "coordinates shown",
    info_difficulty = "difficulty shown",
    info_durability = "durability shown",
    info_fps = "fps shown",
    info_latency = "latency shown",
    info_location = "location shown",
    info_tooltips = "lockouts hover",
    info_weather = "weather shown",
    information = "clock shown",
    landing = "folio shown",
    layout = "map size",
    -- The tooltip settings sat in the minimap part (suite_minimap_minimap_hover) before they had a part of their own.
    minimap_hover = "lockouts hover",
    minimap_module = "minimap shown",
    navigation = "minimap shown",
    preview = "minimap look",
    shape = "border look",
    portals = "portals shown",
    specialization = "specialization shown",
    style_art = "artwork look",
    style_backdrop = "plate shown",
    style_glow = "glow shown",
    style_presets = "minimap look",
    suite_qualityOfLife_mapLandingShortcuts_expansion_shortcuts = "folio rightClick",
    visibility = "visibility shown",
} end
-- The preview's exact X/Y targets (suite_minimap_preview_offset_<key>) land on the part's size and position.
local function LegacyOffsets() return {
    preview_offset_buttonExternalEventX = "externalEvent shown",
    preview_offset_buttonExternalEventY = "externalEvent shown",
    preview_offset_buttonDayNightX = "dayNight shown",
    preview_offset_buttonDayNightY = "dayNight shown",
    preview_offset_buttonCalendarX = "calendar shown",
    preview_offset_buttonCalendarY = "calendar shown",
    preview_offset_buttonCompartmentX = "drawer shown",
    preview_offset_buttonCompartmentY = "drawer shown",
    preview_offset_buttonCraftingX = "crafting size",
    preview_offset_buttonCraftingY = "crafting size",
    preview_offset_buttonMailX = "mail size",
    preview_offset_buttonMailY = "mail size",
    preview_offset_buttonTrackingX = "tracking size",
    preview_offset_buttonTrackingY = "tracking size",
    preview_offset_difficultyButtonX = "difficulty shown",
    preview_offset_difficultyButtonY = "difficulty shown",
    preview_offset_drawerX = "drawer shown",
    preview_offset_drawerY = "drawer shown",
    preview_offset_dungeonX = "queueStatus shown",
    preview_offset_dungeonY = "queueStatus shown",
    preview_offset_infoCalendarDayX = "calendar shown",
    preview_offset_infoCalendarDayY = "calendar shown",
    preview_offset_infoClockX = "clock size",
    preview_offset_infoClockY = "clock size",
    preview_offset_infoCoordinatesX = "coordinates size",
    preview_offset_infoCoordinatesY = "coordinates size",
    preview_offset_infoDifficultyX = "difficulty shown",
    preview_offset_infoDifficultyY = "difficulty shown",
    preview_offset_infoDurabilityX = "durability size",
    preview_offset_infoDurabilityY = "durability size",
    preview_offset_infoFPSX = "fps size",
    preview_offset_infoFPSY = "fps size",
    preview_offset_infoLatencyX = "latency size",
    preview_offset_infoLatencyY = "latency size",
    preview_offset_infoLocationX = "location size",
    preview_offset_infoLocationY = "location size",
    preview_offset_infoWeatherX = "weather size",
    preview_offset_infoWeatherY = "weather size",
    preview_offset_landingX = "folio size",
    preview_offset_landingY = "folio size",
    preview_offset_queueStatusX = "queueStatus shown",
    preview_offset_queueStatusY = "queueStatus shown",
    preview_offset_portalX = "portals size",
    preview_offset_portalY = "portals size",
    preview_offset_specX = "specialization size",
    preview_offset_specY = "specialization size",
    preview_offset_styleX = "artwork size",
    preview_offset_styleY = "artwork size",
    preview_offset_x = "map size",
    preview_offset_y = "map size",
    preview_offset_zoomGroupX = "zoom size",
    preview_offset_zoomGroupY = "zoom size",
    preview_offset_zoomInX = "zoom size",
    preview_offset_zoomInY = "zoom size",
    preview_offset_zoomOutX = "zoom size",
    preview_offset_zoomOutY = "zoom size",
} end
-- Settings left out: { code, user-facing reason, keys..., client = the client it is dropped on }.
local function DroppedTable() return {
    { "D1", "WoW Forever has no expansion button on the minimap, so these settings do nothing there.", client = "forever",
        "showLanding landingIcon landingX landingY landingScale",
    },
} end
-- Conditions a setting works under (its hint field holds the code).
local function HintTable() return {
    H7 = { kind = "override", text = "Latency uses the FPS performance colors." },
    H8 = { kind = "override", text = "Set by Skinning › Icon skin." },
} end
-- END REGISTRY TABLES

local function LegacyTable()
    local legacy = LegacySections()
    for id, home in pairs(LegacyOffsets()) do legacy[id] = home end
    return legacy
end

-- The adapter (MinimapAdapter.lua) joins at load, so both searches find every setting before the page opens.
P.EditorShell.Register("minimap", {
    page = "suite_minimap",
    prefix = "suite_minimap_",
    global = "minimap",
    listGroups = LIST_GROUPS,
    groupTitles = GROUP_TITLES,
    data = Data,
    legacy = LegacyTable,
    dropped = DroppedTable,
    hints = HintTable,
    -- The flat list of homes (Menu/EditorHomes.lua): MinimapHomesData.lua.
    homes = function() return P.MinimapHomesData end,
    -- The expansion shortcuts (QualityOfLifeOwners puts them on this page) are rows of this registry, so
    -- MSUF's sidebar search builds no second row set for their module (EditorSearchHost.Fed).
    feeds = { "mapLandingShortcuts" },
    -- Element keys of the old element list (favourites, menu state) -> today's parts.
    retired = { addons = "drawer", backdrop = "plate", calendarDay = "calendar", compartment = "drawer", compass = "map",
        difficultyText = "difficulty", dungeon = "queueStatus", buttonRow = "minimap", north = "map", ornament = "artwork",
        player = "map", outerBorder = "border", landingShortcuts = "folio" },
}, P.MinimapAdapter)
