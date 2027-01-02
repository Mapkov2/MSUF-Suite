local _, P = ...
-- The Minimap page's homes (Menu/EditorHomes.lua): the rows of the flat list in order, the sections each home's
-- settings column shows and the picture tiles. Data only, keyed on registry part and setting keys
-- (MinimapRegistryData.lua). Settings the preview edits (geometry) and a part's own switch need no rule.
P.MinimapHomesData = {
    homes = {
        { key = "map", label = "Map", sub = "Shape, zoom, rotation, clicks", parts = { "minimap", "map", "anchor" },
            sections = { "+Shape", "Rotation and zoom", "Clicks", "Damage meter", "Size on mouseover", "Screen anchor",
                "Buttons around the map", "Style preset", "Whole minimap" } },
        { key = "visibility", label = "When shown", value = "visibility", sub = "Combat, pet battle, vehicle", parts = { "visibility" },
            sections = { "+When shown" } },
        { key = "border", label = "Border and shadow", parts = { "border", "shadow" },
            sections = { "+Border", "Outer frame", "Shadow" } },
        { key = "art", label = "Artwork and glow", switch = "artwork", sub = "Ring, frame, background plate", parts = { "artwork", "glow", "plate" },
            sections = { "+Artwork", "Glow", "Background plate" } },
        { key = "texts", label = "Texts", sub = "Clock, zone, coordinates, FPS ...", picker = true,
            parts = { "clock", "location", "coordinates", "fps", "latency", "durability", "weather", "dayNight" },
            sections = { "+Clock", "24-hour clock", "Show seconds", "Date", "+Zone name", "+Coordinates", "+FPS",
                "Performance colors", "+Latency", "+Durability", "Durability colors", "+Weather", "Click opens", "Tooltip",
                "~Text", "Place", "Font and outline", "Color", "Background", "When shown" },
            switches = { ["24-hour clock"] = "infoClock24Hour", ["Show seconds"] = "infoClockSeconds" },
            styles = { ["Clock"] = "tiles" } },
        { key = "buttons", label = "Buttons and icons", sub = "Tracking, calendar, mail, queue ...", picker = true,
            parts = { "tracking", "calendar", "mail", "crafting", "difficulty", "queueStatus", "portals", "zoom", "externalEvent" },
            sections = { "+Show as", "+How it looks", "When shown", "Place", "Font and outline", "Color", "Background" } },
        { key = "drawer", label = "Addon buttons", sub = "Drawer, which ones stay", switch = "drawer", parts = { "drawer" },
            sections = { "+Show as", "+Drawer", "Opening", "Which ones stay" } },
        { key = "folio", label = "Expansion button", sub = "Icon, right-click menu", switch = "folio", parts = { "folio" },
            sections = { "+Icon", "+Right-click menu · Suite" } },
        { key = "specialization", label = "Specialization", sub = "Switch spec and loot spec", switch = "specialization",
            parts = { "specialization" }, sections = { "+Menu", "Corner" } },
        { key = "lockouts", label = "Lockouts in tooltips", sub = "Raids, rewards, scale", parts = { "lockouts" },
            sections = { "+What the tooltip lists", "Tooltip size" } },
    },
    rules = {
        minimap = {
            ["Whole minimap"] = "enabled",
            ["Style preset"] = "stylePreset iconSkin",
            ["Buttons around the map"] = "elementRow elementSize elementSpacing elementDistance",
        },
        map = {
            ["Shape"] = "shape uiShape mapOpacity",
            ["Rotation and zoom"] = "rotate showNorth scrollZoom zoomResetSeconds",
            ["Clicks"] = "middleClick rightClick",
            ["Damage meter"] = "meterWindow meterSide meterGap",
            ["Size on mouseover"] = "hoverResize hoverModifier",
        },
        anchor = { ["Screen anchor"] = "point" },
        visibility = { ["When shown"] = "visibility hidePetBattle hideVehicle hideInstances" },
        border = {
            ["Border"] = "borderSize borderAlpha borderColor borderClassColor",
            ["Outer frame"] = "outerBorderSize outerBorderGap outerBorderColor",
        },
        shadow = { ["border/Shadow"] = "shadowShown shadowSize shadowAlpha shadowColor" },
        artwork = { ["Artwork"] = "styleTexture styleTexturePath styleColor styleAlpha styleBlend styleRotation" },
        glow = { ["art/Glow"] = "styleGlow styleGlowAlpha styleGlowColor" },
        plate = { ["art/Background plate"] = "styleBackdrop styleBackdropAlpha styleBackdropColor" },
        clock = {
            ["Clock"] = "infoClockSource",
            ["24-hour clock"] = "infoClock24Hour",
            ["Show seconds"] = "infoClockSeconds",
            ["Date"] = "infoClockDate infoClockDatePosition",
            ["Click opens"] = "infoClockClick",
            ["Tooltip"] = "infoClockTooltip",
            ["Place"] = "infoClockAnchor",
            ["Font and outline"] = "infoClockFont infoClockOutline infoClockRendering infoClockShadow infoClockShadowDistance"
                .. " infoClockShadowOpacity",
            ["Color"] = "infoClockColor infoClockClassColor",
            ["Background"] = "infoClockBox infoClockBoxColor",
            ["When shown"] = "infoClockReveal",
        },
        location = {
            ["Zone name"] = "infoLocationSource infoLocationZone infoLocationSubzone infoLocationBelow",
            ["Click opens"] = "infoLocationClick",
            ["Place"] = "infoLocationAnchor",
            ["Font and outline"] = "infoLocationFont infoLocationOutline infoLocationRendering infoLocationShadow"
                .. " infoLocationShadowDistance infoLocationShadowOpacity",
            ["Color"] = "infoLocationColor infoLocationZoneColor infoLocationClassColor",
            ["Background"] = "infoLocationBox infoLocationBoxColor",
            ["When shown"] = "infoLocationReveal",
        },
        coordinates = {
            ["Coordinates"] = "infoCoordinatesMode infoCoordinatesDecimals infoCoordinatesInterval",
            ["Place"] = "infoCoordinatesAnchor",
            ["Font and outline"] = "infoCoordinatesFont infoCoordinatesOutline infoCoordinatesRendering infoCoordinatesShadow"
                .. " infoCoordinatesShadowDistance infoCoordinatesShadowOpacity",
            ["Color"] = "infoCoordinatesColor infoCoordinatesClassColor",
            ["Background"] = "infoCoordinatesBox infoCoordinatesBoxColor",
            ["When shown"] = "infoCoordinatesHideInstance",
        },
        fps = {
            ["FPS"] = "infoFPSInterval infoFPSWarning infoFPSGood",
            ["Performance colors"] = "infoStatusColors infoGoodColor infoWarningColor infoBadColor",
            ["Tooltip"] = "infoFPSTooltip",
            ["Place"] = "infoFPSAnchor",
            ["Font and outline"] = "infoFPSFont infoFPSOutline infoFPSRendering infoFPSShadow infoFPSShadowDistance"
                .. " infoFPSShadowOpacity",
            ["Color"] = "infoFPSColor infoFPSClassColor",
            ["Background"] = "infoFPSBox infoFPSBoxColor",
            ["When shown"] = "infoFPSReveal",
        },
        latency = {
            ["Latency"] = "infoLatencySource infoLatencyInterval infoLatencyWarning infoLatencyBad",
            ["Tooltip"] = "infoLatencyTooltip",
            ["Place"] = "infoLatencyAnchor",
            ["Font and outline"] = "infoLatencyFont infoLatencyOutline infoLatencyRendering infoLatencyShadow"
                .. " infoLatencyShadowDistance infoLatencyShadowOpacity",
            ["Color"] = "infoLatencyColor infoLatencyClassColor",
            ["Background"] = "infoLatencyBox infoLatencyBoxColor",
            ["When shown"] = "infoLatencyReveal",
        },
        durability = {
            ["Durability"] = "infoDurabilityIcon infoDurabilityMode infoDurabilityWarning infoDurabilityBad",
            ["Durability colors"] = "infoDurabilityStatusColors infoDurabilityGoodColor infoDurabilityWarningColor"
                .. " infoDurabilityBadColor",
            ["Place"] = "infoDurabilityAnchor",
            ["Font and outline"] = "infoDurabilityFont infoDurabilityOutline infoDurabilityRendering infoDurabilityShadow"
                .. " infoDurabilityShadowDistance infoDurabilityShadowOpacity",
            ["Color"] = "infoDurabilityColor infoDurabilityClassColor",
            ["Background"] = "infoDurabilityBox infoDurabilityBoxColor",
            ["When shown"] = "infoDurabilityReveal",
        },
        weather = {
            ["Weather"] = "infoWeatherDisplay infoWeatherIconStyle",
            ["Place"] = "infoWeatherAnchor",
            ["Font and outline"] = "infoWeatherFont infoWeatherOutline infoWeatherRendering infoWeatherShadow"
                .. " infoWeatherShadowDistance infoWeatherShadowOpacity",
            ["Color"] = "infoWeatherColor infoWeatherClassColor",
            ["Background"] = "infoWeatherBox infoWeatherBoxColor",
            ["When shown"] = "infoWeatherReveal",
        },
        tracking = {
            ["How it looks"] = "trackingIcon",
            ["When shown"] = "trackingMouseover",
        },
        calendar = {
            ["Show as"] = "infoCalendarDay showCalendar",
            ["How it looks"] = "calendarIcon",
            ["When shown"] = "infoCalendarDayReveal",
            ["Place"] = "infoCalendarDayAnchor",
            ["Font and outline"] = "infoCalendarDayFont infoCalendarDayOutline infoCalendarDayRendering infoCalendarDayShadow"
                .. " infoCalendarDayShadowDistance infoCalendarDayShadowOpacity",
            ["Color"] = "infoCalendarDayColor infoCalendarDayClassColor",
            ["Background"] = "infoCalendarDayBox infoCalendarDayBoxColor",
        },
        difficulty = {
            ["Show as"] = "infoDifficulty showDifficulty",
            ["How it looks"] = "infoDifficultyColors",
            ["When shown"] = "infoDifficultyReveal",
            ["Place"] = "infoDifficultyAnchor",
            ["Font and outline"] = "infoDifficultyFont infoDifficultyOutline infoDifficultyRendering infoDifficultyShadow"
                .. " infoDifficultyShadowDistance infoDifficultyShadowOpacity",
            ["Color"] = "infoDifficultyColor",
            ["Background"] = "infoDifficultyBox infoDifficultyBoxColor",
        },
        queueStatus = {
            ["Show as"] = "dungeonButton queueStatusEnabled",
            ["How it looks"] = "dungeonStyle dungeonIcon dungeonIconTint dungeonIconColor",
            ["When shown"] = "queueStatusHidden dungeonShow",
            ["Place"] = "dungeonAnchor",
        },
        portals = {
            ["How it looks"] = "dungeonPortals:portalSet dungeonPortals:flyoutScale dungeonPortals:travelHearths dungeonPortals:favoriteHearths",
        },
        zoom = {
            ["How it looks"] = "zoomLayout",
            ["When shown"] = "zoomButtons",
        },
        drawer = {
            ["Show as"] = "collectButtons showCompartment quickStrip quickX quickY",
            ["Drawer"] = "drawerRow drawerStyle drawerButtonSize drawerColumns",
            ["Opening"] = "drawerMouseover drawerOpenOnHover drawerAutoClose",
            ["Which ones stay"] = "drawerList drawerKeep drawerHide",
        },
        folio = {
            ["Icon"] = "showLanding landingIcon",
            ["Right-click menu · Suite"] = "mapLandingShortcuts:enabled mapLandingShortcuts:showVault"
                .. " mapLandingShortcuts:showJournal mapLandingShortcuts:showMap",
        },
        specialization = {
            ["Menu"] = "specShowSpec specShowLoot",
            ["Corner"] = "specCorner",
        },
        lockouts = {
            ["What the tooltip lists"] = "tooltipInstanceKind tooltipExpired tooltipWorldBosses tooltipBossProgress"
                .. " tooltipRewardLevels tooltipRows",
            ["Tooltip size"] = "tooltipScale",
        },
    },
    -- infoClockSource: 1 realm time, 2 local time, 3 both (Catalog/Minimap.lua).
    tiles = {
        ["texts/Clock"] = {
            { label = "Server time", set = { infoClockSource = 1 } },
            { label = "My time", set = { infoClockSource = 2 } },
            { label = "Both", set = { infoClockSource = 3 } },
        },
    },
}
-- Every home is on the page's Minimap tab (Looks is no homes tab): a pick on Looks switches there first.
for _, home in ipairs(P.MinimapHomesData.homes) do home.tab = "minimap" end
