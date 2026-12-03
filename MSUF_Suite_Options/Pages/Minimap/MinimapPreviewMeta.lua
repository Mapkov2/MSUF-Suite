local _, P = ...
-- What the shared preview tools edit on the minimap preview (pattern v2): per
-- preview handle the settings a drag moves, a grip resizes and the layer menu
-- orders, and the samples that animate. Data only, read by the page's wiring
-- of Menu/PreviewResize.lua, PreviewLayerMenu.lua and PreviewMotion.lua; the
-- registry (MinimapRegistry.lua) flags the same keys as geometry, and the
-- registry check keeps both in step.
--
-- HANDLES[id] (the handle ids of MinimapPreview.lua and MinimapPreviewExtras.lua):
--   part     the registry part the handle selects
--   move     { xKey, yKey }: a drag and the arrow keys write them (preview units;
--            editMode: MSUF Edit Mode moves the same screen position)
--   resize   { { kind, key, sample =, font =, display = }, ... }: kind size (both
--            axes), width or height; font: the key is the text's font size; percent: a percent; pad: the
--            key is a padding around the map (both sides grow); sample: the grip shows
--            only in that preview sample (default otherwise); display: only while
--            infoWeatherDisplay is one of these values. A size with a width beside it
--            takes the corner grips, the width the side grips (texts).
--            "<module>:<rule>" keys belong to another catalog module (the shortcuts).
--   shared   the resize writes a setting other handles share (the button row)
--   grow     where a resize grows from: CENTER (both sides, no X/Y write),
--            "anchor:<key>" (away from the anchor point the setting names),
--            "row" (along the button row, MinimapRowGeometry)
--   layer    { key, front = value, back = value }: Bring forward / Send back
--   limits   where min, max and step come from: the catalog rule of the key
local Meta = {}
P.MinimapPreviewMeta = Meta
Meta.LIMITS = "catalog" -- P.catalog[<module>].rules[key].min / .max / .step

-- A key's catalog module and rule name: "<module>:<rule>" (the expansion
-- shortcuts' own module) or a minimap rule.
function Meta.Split(key)
    local module, rule = tostring(key):match("^(%w+):(%w+)$")
    if module then return module, rule end
    return "minimap", key
end

local ROW = "elementSize"
local function Text(name, part)
    local prefix = "info" .. name
    return { part = part, move = { prefix .. "X", prefix .. "Y" }, grow = "anchor:" .. prefix .. "Anchor",
        resize = { { "width", prefix .. "Width" }, { "size", prefix .. "Size", font = true } } }
end
local function RowButton(part, prefix)
    return { part = part, move = { prefix .. "X", prefix .. "Y" }, resize = { { "size", ROW } }, shared = true, grow = "row" }
end
local function Edge()
    return { part = "artwork", move = { "styleX", "styleY" }, resize = { { "size", "styleScale", percent = true } }, grow = "CENTER",
        layer = { "stylePlacement", front = 1, back = 2 } }
end

Meta.HANDLES = {
    map = { part = "map", move = { "x", "y" }, editMode = true, grow = "CENTER",
        resize = { { "size", "size" }, { "width", "hoverWidth", sample = "mouseover" },
            { "height", "hoverHeight", sample = "mouseover" } } },
    style = { part = "border" },
    compass = { part = "map" },
    ornament = Edge(), ornament_bottom = Edge(), ornament_left = Edge(), ornament_right = Edge(),
    -- The rings around the map (MinimapPreviewExtras.lua): a click between the map and a ring's edge
    -- selects the smallest ring there. Border and shadow thickness stay number fields (line widths).
    glow = { part = "glow", resize = { { "size", "styleGlowScale", percent = true } }, grow = "CENTER" },
    plate = { part = "plate", resize = { { "size", "styleBackdropPadding", pad = true } }, grow = "CENTER" },
    outerBorder = { part = "outerBorder" },
    shadow = { part = "shadow" },
    infoClock = Text("Clock", "clock"),
    infoFPS = Text("FPS", "fps"),
    infoLatency = Text("Latency", "latency"),
    infoCoordinates = Text("Coordinates", "coordinates"),
    infoDurability = Text("Durability", "durability"),
    infoLocation = Text("Location", "location"),
    infoDifficulty = Text("Difficulty", "difficulty"),
    infoCalendarDay = Text("CalendarDay", "calendar"),
    -- Weather display 1 text, 2 icon, 3 both: the text takes the font size and the width; the icon alone
    -- is the icon size; with both, the icon is a handle of its own (its drag moves the whole weather).
    infoWeather = { part = "weather", move = { "infoWeatherX", "infoWeatherY" }, grow = "anchor:infoWeatherAnchor",
        resize = { { "width", "infoWeatherWidth", display = "1 3" }, { "size", "infoWeatherSize", font = true, display = "1 3" },
            { "size", "infoWeatherIconSize", display = "2" } } },
    infoWeatherIcon = { part = "weather", move = { "infoWeatherX", "infoWeatherY" }, grow = "LEFT",
        resize = { { "size", "infoWeatherIconSize", display = "3" } } },
    externalEvent = { part = "buttonRow", resize = { { "size", ROW } }, shared = true, grow = "row" },
    tracking = RowButton("tracking", "buttonTracking"),
    calendar = RowButton("calendar", "buttonCalendar"),
    mail = RowButton("mail", "buttonMail"),
    crafting = RowButton("crafting", "buttonCrafting"),
    compartment = RowButton("drawer", "buttonCompartment"),
    drawer = RowButton("drawer", "drawer"),
    difficulty = { part = "difficulty", move = { "difficultyButtonX", "difficultyButtonY" }, resize = { { "size", ROW } },
        shared = true, grow = "TOPRIGHT" },
    queueStatus = { part = "queueStatus", move = { "queueStatusX", "queueStatusY" }, resize = { { "size", "queueStatusSize" } },
        grow = "CENTER" },
    zoomIn = { part = "zoom", move = { "zoomInX", "zoomInY" } },
    zoomOut = { part = "zoom", move = { "zoomOutX", "zoomOutY" } },
    zoomGroup = { part = "zoom", move = { "zoomGroupX", "zoomGroupY" } },
    dungeon = { part = "queueStatus", move = { "dungeonX", "dungeonY" }, grow = "anchor:dungeonAnchor",
        resize = { { "width", "dungeonWidth" }, { "height", "dungeonHeight" } } },
    folio = { part = "folio", move = { "landingX", "landingY" }, client = "retail" },
    specialization = { part = "specialization", move = { "specX", "specY" }, resize = { { "size", "specSize" } },
        grow = "anchor:specCorner", client = "retail" },
    -- The shortcuts card beside the expansion button (MSUF_Suite_QualityOfLife/MapLandingShortcuts.lua:101)
    -- and Forever's day/night ring on the rim (MSUF_Suite_Minimap/Elements.lua LayoutDiel; Blizzard places it).
    landingShortcuts = { part = "landingShortcuts", client = "retail",
        move = { "mapLandingShortcuts:offsetX", "mapLandingShortcuts:offsetY" },
        resize = { { "size", "mapLandingShortcuts:size" } }, grow = "TOPLEFT" },
    dayNight = { part = "dayNight", client = "forever" },
}

-- The samples of the preview (the toolbar's sample buttons): the default one
-- draws every part that is on; mouseover shows the map at its mouseover size
-- (hoverResize, the W/H grips edit it); queued plays the searching eye.
Meta.SAMPLES = { "default", "mouseover", "queued" }

-- What moves in the game, the runtime's timing source, and how the preview
-- plays it (one driver, only while the preview shows and out of combat).
Meta.MOTION = {
    { id = "artworkRotation", handles = "ornament", setting = "styleRotation",
        when = "styleTexture ~= None and styleRotation ~= 0",
        source = "MSUF_Suite/Core/MinimapStyle.lua:288 (Rotate: native AnimationGroup, 360 / |deg per s| s a turn);"
            .. " started by MSUF_Suite_Minimap/Host.lua:451",
        play = "engine: MinimapPreviewArt.lua passes animate = true to style:Paint while shown; Rotate(..., false) on hide/combat" },
    { id = "clock", handles = "infoClock", setting = "infoClockSeconds",
        source = "MSUF_Suite_Minimap/Info.lua:80 (Clock), :357 (S.ScheduleDataTick)",
        play = "Lua mover: the clock text repaints once a second while it shows (the runtime listener too)" },
    { id = "fps", handles = "infoFPS", setting = "infoFPSInterval",
        source = "MSUF_Suite_Minimap/Info.lua:95 (FPS), :551 (entry.interval)",
        play = "live through the runtime listener only; static sample otherwise" },
    { id = "latency", handles = "infoLatency", setting = "infoLatencyInterval",
        source = "MSUF_Suite_Minimap/Info.lua:107 (Latency), :416 (RefreshLatency), :551",
        play = "live through the runtime listener only" },
    { id = "coordinates", handles = "infoCoordinates", setting = "infoCoordinatesInterval",
        source = "MSUF_Suite_Minimap/Info.lua:126 (Coordinates), :551",
        play = "live through the runtime listener only" },
    { id = "queueEye", handles = "dungeon queueStatus", sample = "queued",
        source = "MSUF_Suite/Core/MinimapStyle.lua:140 (groupfinder-eye-flipbook-searching, 11 x 8 frames)",
        play = "Lua mover: steps the eye's flipbook cell in the queued sample (the last cell stays when it stops)" },
    { id = "dayNight", handles = "dayNight", setting = "showDayNight",
        source = "MSUF_Suite/Core/MinimapSky.lua (the shared painter: Sky.TICK 60 s, Scroll/Flash AnimationGroups);"
            .. " driven by MSUF_Suite_Minimap/DielSky.lua (Tick, weather events)",
        play = "engine: the same sky; a repeating Sky.TICK timer group repaints the hour, the weather's scroll and"
            .. " lightning groups play on the driver (still with reduced motion)" },
}
