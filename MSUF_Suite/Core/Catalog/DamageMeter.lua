local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_DamageMeter")
local Number, Bool, Choice, Color, Font, Texture = B.Number, B.Bool, B.Choice, B.Color, B.Font, B.Texture

-- Meter windows read the client's own combat data (C_DamageMeter). Its values
-- are secret during combat, which the runtime handles.
local MAX_WINDOWS = 5
NS.DamageMeterMaxWindows = MAX_WINDOWS
-- Choice index = Enum.DamageMeterType value + 1 (identical on all clients).
NS.DamageMeterTypeLabels = {
    "Damage done", "Damage per second", "Healing done", "Healing per second", "Absorbs",
    "Interrupts", "Dispels", "Damage taken", "Avoidable damage taken", "Deaths", "Enemy damage taken",
}
-- WoW Forever windows can also show threat (MSUF_Suite_DamageMeter/Threat.lua):
-- one more choice after Blizzard's types, so its value is the next one. Saved
-- windows keep that number: a meter type Blizzard adds later goes after it.
if NS.Client.isForever then
    NS.DamageMeterTypeLabels[#NS.DamageMeterTypeLabels + 1] = "Threat"
    NS.DamageMeterThreatType = #NS.DamageMeterTypeLabels - 1
end

-- The choice values of the settings below (each is its label's position
-- there); the damage meter runtime names its modes through these.
local VISIBILITY = { ALWAYS = 1, COMBAT = 2, GROUP = 3, MOUSEOVER = 4, NEVER = 5, OUT_OF_COMBAT = 6 }
NS.DamageMeterVisibility = VISIBILITY
NS.DamageMeterGroupCondition = { ANY = 1, SOLO = 2, GROUP = 3 }
local windowModes = { false, VISIBILITY.ALWAYS, VISIBILITY.COMBAT, VISIBILITY.OUT_OF_COMBAT, VISIBILITY.MOUSEOVER, VISIBILITY.NEVER }
function NS.DamageMeterWindowVisibility(config, key)
    return windowModes[config[key]] or config.visibility or VISIBILITY.ALWAYS
end
NS.DamageMeterSession = { CURRENT = 1, OVERALL = 2 }
NS.DamageMeterIconStyle = { NONE = 1, SPEC = 2, CLASS = 3 }
NS.DamageMeterRowBorder = { NONE = 1, FULL = 2, FILLED = 3 }
NS.DamageMeterTextStyle = { SHADOW = 1, OUTLINE = 2, THICK = 3, NONE = 4, OUTLINE_SHADOW = 5, THICK_SHADOW = 6 }
NS.DamageMeterValueFormat = { RATE = 1, PRIMARY = 2, PARENTHESES = 3, BAR = 4, CUSTOM = 5, COLUMNS = 6 }
NS.DamageMeterTimerFormat = { PLAIN = 1, PARENTHESES = 2, BRACKETS = 3, BRACES = 4 }
NS.DamageMeterClickThrough = { NEVER = 1, COMBAT = 2, ALWAYS = 3 }
NS.DamageMeterSmoothFill = { OFF = 1, ON = 2 }
-- The lines of a chat report, by the position of its choice.
NS.DamageMeterReportLines = { 3, 5, 10 }
local ICON, BORDER, TEXT = NS.DamageMeterIconStyle, NS.DamageMeterRowBorder, NS.DamageMeterTextStyle
local SHADOWED = { [TEXT.SHADOW] = true, [TEXT.OUTLINE_SHADOW] = true, [TEXT.THICK_SHADOW] = true }

B.Module("damageMeter", {
    title = "Damage Meter",
    description = "Meter windows for damage, healing, interrupts, dispels, deaths and damage taken.",
    core = true, page = "suite_damageMeter",
    conflicts = { "EllesmereUIDamageMeters" },
    cvars = { damageMeterEnabled = true },
    summary = "look wType wSession windowCount visibility barHeight iconStyle leftSize rightSize bgAlpha"
        .. " headerHeight hoverTooltip tooltipRows timer combatTime",
})

local id = "damageMeter"
local midnight = {
    barColor = "57c7df", trackColor = "0a1522", trackAlpha = 42,
    leftColor = "f4f7fb", rightColor = "f4f7fb",
    bgColor = "0a1220", bgAlpha = 82, borderSize = 1, borderColor = "41627a",
    headerColor = "122434", headerAlpha = 92, titleColor = "f4f7fb",
}
local midnightDark = {
    barColor = "b9ab86", trackColor = "111315", trackAlpha = 42,
    leftColor = "e9e9e4", rightColor = "e9e9e4",
    bgColor = "151719", bgAlpha = 82, borderSize = 1, borderColor = "575b58",
    headerColor = "202326", headerAlpha = 88, titleColor = "f3f0e7",
}
local forever = {
    barColor = "d8b66a", trackColor = "111517", trackAlpha = 35,
    leftColor = "f4f3eb", rightColor = "f4f3eb",
    bgColor = "14181b", bgAlpha = 82, borderSize = 1, borderColor = "9f8960",
    headerColor = "20272a", headerAlpha = 82, titleColor = "f1e3c4",
}
local cleanModern = {
    barColor = "e6ecf2", trackColor = "101010", trackAlpha = 42,
    leftColor = "f5f5f5", rightColor = "f5f5f5",
    bgColor = "101010", bgAlpha = 82, borderSize = 1, borderColor = "333333",
    headerColor = "191919", headerAlpha = 92, titleColor = "f5f5f5",
}
-- The "look" choice values (Style preset below).
local LOOK = { MIDNIGHT_BLUE = 1, MIDNIGHT_DARK = 2, FOREVER = 3, CUSTOM = 4, CLEAN_MODERN = 5, CLASS_STYLE = 6 }
NS.DamageMeterLook = LOOK
NS.DamageMeterHeaderButtonStyle = { ORIGINAL = 1, DARK = 2 }
local DROPDOWN = { ORIGINAL = 1, METER = 2, MODERN = 3, BLUE = 4, DARK = 5, FOREVER = 6, CLASS = 7 }
NS.DamageMeterDropdownStyle = DROPDOWN
NS.DamageMeterDropdownLooks = {
    [DROPDOWN.MODERN] = LOOK.CLEAN_MODERN, [DROPDOWN.BLUE] = LOOK.MIDNIGHT_BLUE,
    [DROPDOWN.DARK] = LOOK.MIDNIGHT_DARK, [DROPDOWN.FOREVER] = LOOK.FOREVER, [DROPDOWN.CLASS] = LOOK.CLASS_STYLE,
}
NS.DamageMeterLookPresets = { [LOOK.MIDNIGHT_BLUE] = midnight, [LOOK.MIDNIGHT_DARK] = midnightDark,
    [LOOK.FOREVER] = forever, [LOOK.CLEAN_MODERN] = cleanModern }
NS.DamageMeterLookPresets[LOOK.CLASS_STYLE] = B.ClassPreset(cleanModern, { barColor = "accent", borderColor = "border", titleColor = "label" })
NS.DamageMeterLookVisualKeys = {}
for key in pairs(midnight) do NS.DamageMeterLookVisualKeys[key] = true end
NS.SuiteCatalog[id].look = {
    key = "look", presets = NS.DamageMeterLookPresets, visualKeys = NS.DamageMeterLookVisualKeys,
    custom = LOOK.CUSTOM, global = true,
}
local initial = NS.Client.isForever and forever or midnightDark
B.Section(id, "look", "Choose a look", {
    Choice("look", "Style preset", NS.Client.isForever and LOOK.FOREVER or LOOK.MIDNIGHT_DARK,
        { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Custom", "Clean Modern", "Class Style" }),
    B.Tooltip(Choice("dropdownStyle", "Dropdown style", DROPDOWN.ORIGINAL,
        { "Original menus", "Same as meter", "Clean Modern", "Midnight Blue", "Midnight Dark", "MSUF Forever", "Class Style" }),
        "Styles the meter, fight, target and window menus."),
})
B.Section(id, "general", "Windows and data", {
    Number("windowCount", "Number of windows", 2, 1, MAX_WINDOWS),
    Number("refreshRate", "Update interval in combat (seconds)", 1.5, 0.2, 2, 0.1),
    Choice("visibility", "When to show", VISIBILITY.ALWAYS,
        { "Always", "In combat", "In a group", "Mouseover", "Never", "Out of combat" }),
    Bool("hideDuringBoss", "Hide during boss fights", false),
    Choice("windowEntrance", "Window animations", 1, { "None", "Fade in", "Slide up", "Slide down", "Slide left", "Slide right" }),
    Number("windowEntranceSpeed", "Animation speed (%)", 100, 25, 300, 5),
    Bool("autoCurrent", "Back to the current fight when combat starts", true),
    Bool("mythicReset", "Reset data when a Mythic+ keystone starts", true),
    B.Tooltip(Bool("instanceReset", "Reset data when you enter another instance", false),
        "Not on login, reload or when you walk back into the same instance."),
    Bool("toggleTimer", "Meter hotkey also toggles combat timer", true),
    Bool("toggleHistory", "Meter hotkey also toggles spell history", false),
    Bool("confirmReset", "Ask before resetting data", true),
    Choice("reportLines", "Lines in chat reports", 2, { "3 lines", "5 lines", "10 lines" }),
    B.String("favoriteMeters", "Favorite meters", "0,2,5,9", 128),
})
-- WoW Forever's threat windows can warn before you pull aggro (Threat.lua Warn);
-- Retail has no threat meter, so the rules are hidden there (below).
B.Section(id, "general", "Windows and data", {
    Bool("threatWarning", "Warning sound before you pull aggro", false),
    B.Tooltip(Number("threatWarningAt", "Warn at (% of your pull threshold)", 90, 5, 95, 5),
        "Bosses hide threat numbers: there it plays once you pass the tank."),
})
B.Section(id, "bars", "Bars", {
    Texture("barTexture", "Bar texture"),
    Number("barHeight", "Bar height", 18, 8, 40),
    Number("barSpacing", "Bar spacing", 2, -1, 10),
    Number("barsOffsetX", "Bars: horizontal", 0, -200, 200),
    Number("barsOffsetY", "Bars: vertical", 0, -200, 200),
    B.Tooltip(Number("barsLayer", "Bars: MSUF layer", -1, -1, 30), "Auto or 1-30."),
    Bool("classColors", "Class-colored bars", true),
    Color("barColor", "Bar color", initial.barColor),
    Number("barAlpha", "Bar opacity (%)", 100, 0, 100, 5),
    B.Tooltip(Choice("smoothFill", "Smooth bar fill", NS.DamageMeterSmoothFill.OFF, { "Off", "On" }),
        "Bars glide to their new length instead of jumping."),
    Color("trackColor", "Bar background color", initial.trackColor),
    Number("trackAlpha", "Bar background opacity (%)", initial.trackAlpha, 0, 100, 5),
    Choice("iconStyle", "Bar icons", 2, { "None", "Specialization", "Class" }),
    B.Automation(B.Tooltip(Bool("inspectRemoteSpecs", "Update group specializations", false), "Sends inspect requests to your group.")),
    B.String("iconSkin", "Icon skin", "CUSTOM", 64),
    Number("iconZoom", "Icon zoom (%)", 6, 0, 20),
    Number("iconOffsetX", "Icons: horizontal", 0, -200, 200),
    Number("iconOffsetY", "Icons: vertical", 0, -200, 200),
    B.Tooltip(Number("iconLayer", "Icons: MSUF layer", -1, -1, 30), "Auto or 1-30."),
    B.Tooltip(Number("iconSize", "Icon size", 0, 0, 40), "0 = bar height."),
    Choice("rowBorderMode", "Row border", 1, { "None", "Full row", "Filled portion" }),
    Number("rowBorderSize", "Row border thickness", 1, 1, 16),
    Color("rowBorderColor", "Row border color", "575b58"),
    Bool("rowBorderIcon", "Include icon in row border", false),
    Bool("iconBorder", "Separate icon border", false),
    B.Bool("markSelf", "Highlight my row", false),
    B.Bool("estimateDeaths", "Estimate hidden death times", false),
    B.Bool("hideFeign", "Hide confirmed feign deaths", true),
    Bool("showPlayer", "Keep your own bar visible", true),
    B.Tooltip(Bool("totalRow", "Show group total", false), "One extra row at the top with the whole group's amount."),
    Bool("glossEnabled", "Glossy bars", false),
    B.Tooltip(Number("glossStrength", "Gloss strength (%)", 50, 0, 100, 5), "0 = off."),
    Bool("gradientEnabled", "Bar gradient", false),
    Number("gradientStrength", "Gradient strength (%)", 45, 0, 100, 5),
    Color("gradientColor", "Gradient color", "000000"),
    Bool("gradientDirLeft", "Gradient left", false),
    Bool("gradientDirRight", "Gradient right", true),
    Bool("gradientDirUp", "Gradient up", false),
    Bool("gradientDirDown", "Gradient down", false),
})
B.Section(id, "text", "Shared text style", {
    Font("font", "Font"),
    Choice("outline", "Text style", 2, { "Shadow", "Outline", "Thick outline", "None", "Outline + shadow", "Thick outline + shadow" }),
    Choice("rendering", "Font rendering", NS.FontRendering.SLUG, { "Smooth", "Sharp / pixel", "Slug" }),
    Number("shadowOpacity", "Shadow opacity (%)", 100, 20, 100, 5),
    Choice("shadowDistance", "Shadow distance", 1, { "1", "2" }),
    Number("textOpacity", "Text opacity (%)", 100, 50, 100, 5),
    Number("baseline", "Text baseline", 0, -4, 4),
})
B.HeadingStyle(id, "window", "Window and header", "header", "meter")
B.Section(id, "window", "Window and header", {
    Color("bgColor", "Background color", initial.bgColor),
    Number("bgAlpha", "Background opacity (%)", initial.bgAlpha, 0, 100, 5),
    Number("borderSize", "Border thickness", initial.borderSize, 0, 16),
    Color("borderColor", "Border color", initial.borderColor),
    Bool("headerVisible", "Show header", true),
    Bool("headerOutside", "Place header above the window", false),
    Bool("overallTitlePrefix", "Show Overall before the meter name", false),
    Bool("headerSelectors", "Show session and meter selectors", true),
    Bool("headerSessionShortcuts", "Show Current / Overall toggle", true),
    Number("headerHeight", "Header height", 22, 14, 40),
    Color("headerColor", "Header color", initial.headerColor),
    Number("headerAlpha", "Header opacity (%)", initial.headerAlpha, 0, 100, 5),
    Number("headerFontSize", "Header text size", 11, 8, 18),
    Color("titleColor", "Header text color", initial.titleColor),
    Number("headerIconSize", "Header button size", 18, 14, 30),
    Choice("headerButtonStyle", "Button style", NS.DamageMeterHeaderButtonStyle.ORIGINAL, { "Default", "Midnight Dark" }),
    Number("titleOffsetX", "Title: horizontal", 0, -200, 200),
    Number("titleOffsetY", "Title: vertical", 0, -200, 200),
    Number("buttonsOffsetX", "Header buttons: horizontal", 0, -200, 200),
    Number("buttonsOffsetY", "Header buttons: vertical", 0, -200, 200),
    Number("settingsOffsetX", "Horizontal position", 0, -200, 200),
    Number("settingsOffsetY", "Vertical position", 0, -200, 200),
    Number("resetOffsetX", "Horizontal position", 0, -200, 200),
    Number("resetOffsetY", "Vertical position", 0, -200, 200),
    Number("sessionOffsetX", "Horizontal position", 0, -200, 200),
    Number("sessionOffsetY", "Vertical position", 0, -200, 200),
    Number("typeOffsetX", "Horizontal position", 0, -200, 200),
    Number("typeOffsetY", "Vertical position", 0, -200, 200),
    Number("settingsSize", "Header button size", 0, 0, 64),
    Number("resetSize", "Header button size", 0, 0, 64),
    Number("sessionSize", "Header button size", 0, 0, 64),
    Number("typeSize", "Header button size", 0, 0, 64),
    Number("targetSize", "Header button size", 0, 0, 64),
    Number("targetOffsetX", "Horizontal position", 0, -200, 200),
    Number("targetOffsetY", "Vertical position", 0, -200, 200),
    B.Tooltip(Number("titleSize", "Title size", 0, 0, 40), "0 = header text size."),
    Bool("headerMouseover", "Show header buttons only on mouseover", false),
})
B.Section(id, "details", "Details", {
    Bool("targetSelector", "Show target filter button", true),
    B.Tooltip(Bool("combatDetails", "Show party spell details in combat", true), "Only the spells the game identifies in combat."),
    Bool("inlineRecap", "Open death details inside the meter", false),
    Choice("tooltipAnchor", "Tooltip position", 1, { "Above hovered row", "Screen center", "Left of window", "Right of window" }),
    Bool("breakdownOwnTexture", "Use a separate breakdown texture", false),
    Texture("breakdownTexture", "Breakdown bar texture"),
    B.Tooltip(Bool("hoverTooltip", "Show target damage on mouseover", true), "Shows spells where target damage is not available."),
    Number("tooltipRows", "Tooltip rows", 10, 3, 20),
    Number("tooltipScale", "Tooltip scale (%)", 100, 80, 150, 5),
    Bool("spellTooltips", "Show spell tooltips in the breakdown", true),
})
local timerFormats = { "1:35", "(1:35)", "[1:35]", "{1:35}" }
local TIMER_FORMAT = NS.DamageMeterTimerFormat
B.Section(id, "timer", "Combat timer", {
    Bool("combatTime", "Show combat time", true),
    Bool("headerTimer", "Show duration in window headers", true),
    Choice("headerTimerFormat", "Header timer format", TIMER_FORMAT.PARENTHESES, timerFormats),
    Number("headerTimerOffsetX", "Header timer: horizontal", 0, -200, 200),
    Number("headerTimerOffsetY", "Header timer: vertical", 0, -200, 200),
    B.Tooltip(Number("headerTimerSize", "Header timer size", 0, 0, 40), "0 = header text size."),
    Bool("timer", "Show a separate floating timer", false),
    Choice("timerFormat", "Floating timer format", TIMER_FORMAT.PLAIN, timerFormats),
    Number("timerSize", "Timer text size", 26, 10, 40),
    Bool("timerDecimals", "Show tenths of a second", false),
    Bool("timerDesaturate", "Dim timer color outside combat", false),
    Color("timerTextColor", "Timer text color", "ffffff"),
    Color("timerBackground", "Timer background color", "101010"),
    Number("timerBackgroundAlpha", "Timer background opacity (%)", 0, 0, 100, 5),
    Number("timerBorderSize", "Timer border thickness", 0, 0, 4),
    Color("timerBorderColor", "Timer border color", "575b58"),
    Bool("timerKeep", "Keep the last duration after combat", false),
    B.FrameAnchor("timerFrameAnchor"),
    Number("timerX", "Timer: horizontal", 0, -3000, 3000),
    Number("timerY", "Timer: vertical", 250, -2000, 2000),
})


B.Section(id, "surfaces", "Background textures", {
    Bool("bgTextured", "Use a window background texture", false),
    Texture("bgTexture", "Window background texture"),
    Bool("headerTextured", "Use a header background texture", false),
    Texture("headerTexture", "Header background texture"),
})
local borderLooks = { "Solid", "Tooltip", "Dialog", "Gold" }
B.Section(id, "borders", "Border styling", {
    Choice("borderStyle", "Window border style", 1, borderLooks),
    Choice("borderArea", "Window border surrounds", 1, { "Automatic", "Window and header", "Content only" }),
    Number("borderAlpha", "Window border opacity (%)", 100, 0, 100, 5),
    Number("borderGap", "Window border distance", 0, -8, 16),
    Bool("borderTop", "Window border: top", true),
    Bool("borderBottom", "Window border: bottom", true),
    Bool("borderLeft", "Window border: left", true),
    Bool("borderRight", "Window border: right", true),
    Choice("rowBorderStyle", "Row border style", 1, borderLooks),
    Number("rowBorderAlpha", "Row border opacity (%)", 100, 0, 100, 5),
    Number("rowBorderGap", "Row border distance", 0, -4, 8),
    Bool("rowBorderTop", "Row border: top", true),
    Bool("rowBorderBottom", "Row border: bottom", true),
    Bool("rowBorderLeft", "Row border: left", true),
    Bool("rowBorderRight", "Row border: right", true),
})
B.Section(id, "iconBorder", "Icon border styling", {
    Bool("iconBorderCustom", "Use independent icon border settings", false),
    Choice("iconBorderStyle", "Icon border style", 1, borderLooks),
    Number("iconBorderSize", "Icon border thickness", 1, 1, 16),
    Color("iconBorderColor", "Icon border color", "575b58"),
    Number("iconBorderAlpha", "Icon border opacity (%)", 100, 0, 100, 5),
    Number("iconBorderGap", "Icon border distance", 0, -4, 8),
})
B.Section(id, "separators", "Separators", {
    Bool("rowSeparators", "Show row separators", false),
    Bool("iconSeparator", "Separate icons from bars", false),
    Bool("headerSeparator", "Show a line below the header", false),
    Color("separatorColor", "Separator color", "575b58"),
    Number("separatorAlpha", "Separator opacity (%)", 70, 0, 100, 5),
    Number("separatorSize", "Separator thickness", 1, 1, 4),
    Number("separatorInset", "Separator inset", 0, 0, 6),
})
B.Section(id, "namesFont", "Name font", {
    Bool("showNames", "Show names on bars", true),
    Number("leftSize", "Name size", 11, 8, 18),
    Bool("rank", "Show rank numbers", true),
})
B.Section(id, "valuesFont", "Value font", {
    Bool("showValues", "Show bar values", true),
    Number("rightSize", "Value size", 11, 8, 18),
})
B.Section(id, "headerFont", "Header font", {
    Bool("showTitle", "Show meter title", true),
})
do
    local Derive = B.Derive
    local fontRoles = { { "names", "Name font" }, { "values", "Value font" }, { "header", "Header font" },
        { "details", "Breakdown font" }, { "timer", "Floating timer font" } }
    local fontCustomProto = Bool("", "Use a separate font and text style", false)
    local fontProto = Font("", "Font")
    local outlineProto = Choice("", "Text style", 2,
        { "Shadow", "Outline", "Thick outline", "None", "Outline + shadow", "Thick outline + shadow" })
    local renderingProto = Choice("", "Font rendering", NS.FontRendering.SLUG, { "Smooth", "Sharp / pixel", "Slug" })
    for _, role in ipairs(fontRoles) do
        local prefix = role[1]
        B.Section(id, prefix .. "Font", role[2], {
            Derive(fontCustomProto, prefix .. "FontCustom"),
            Derive(fontProto, prefix .. "Font"),
            Derive(outlineProto, prefix .. "Outline"),
            Derive(renderingProto, prefix .. "Rendering"),
            B.Tooltip(Number(prefix .. "ShadowOpacity", "Shadow opacity (%)", 0, 0, 100, 5), "0 = automatic."),
            Choice(prefix .. "ShadowDistance", "Shadow distance", 1, { "Same as meter", "1", "2" }),
        })
        local shadow = { key = prefix .. "Outline", values = SHADOWED }
        local rules = NS.SuiteCatalog[id].rules
        rules[prefix .. "ShadowOpacity"].requiresChoice = shadow
        rules[prefix .. "ShadowDistance"].requiresChoice = shadow
    end
end
B.Section(id, "namesFont", "Name font", {
    Bool("showRealm", "Show server names", false),
    B.Tooltip(Number("nameMaxChars", "Shorten names after (characters)", 0, 0, 40), "0 = off."),
    Bool("nameEllipsis", "Add an ellipsis (…) to shortened names", true),
    Bool("leftClassColor", "Class-colored names", false),
    Color("leftColor", "Name color", initial.leftColor),
    B.Tooltip(Number("nameLayer", "Names: MSUF layer", -1, -1, 30), "Auto or 1-30."),
    Number("nameOffsetX", "Names: horizontal", 0, -200, 200),
    Number("nameOffsetY", "Names: vertical", 0, -200, 200),
})
B.Section(id, "valuesFont", "Value font", {
    Choice("numberFormat", "Value format", 3, {
        "Per second only", "Primary value only", "Primary (secondary)", "Primary | secondary", "Custom layout", "Columns",
    }),
    Bool("percent", "Show share of the total when available", false),
    Choice("valueOrder", "Value order", 1, {
        "Total, per second, percent", "Total, percent, per second",
        "Per second, total, percent", "Per second, percent, total",
        "Percent, total, per second", "Percent, per second, total",
    }),
    Choice("valueSeparator", "Value separator", 2, { "None (spaces)", "Parentheses ( )", "Square brackets [ ]", "Vertical bar |", "Slash /", "Hyphen -" }),
    Number("totalColumnWidth", "Total column width", 48, 24, 180),
    Number("rateColumnWidth", "Per second column width", 44, 24, 180),
    Number("percentColumnWidth", "Percent column width", 34, 24, 180),
    Bool("englishNumbers", "Use English K/M/B abbreviations", false),
    B.Tooltip(Number("englishDecimals", "English K/M/B decimal places", -1, -1, 2), "-1 = Auto."),
    B.Tooltip(Number("englishKDecimals", "English K decimal places", -1, -1, 2), "-1 = same as K/M/B."),
    B.Bool("valueHeat", "Color values from red to green", false),
    Bool("rightClassColor", "Class-colored values", false),
    Color("rightColor", "Value color", initial.rightColor),
    B.Tooltip(Number("valueLayer", "Values: MSUF layer", -1, -1, 30), "Auto or 1-30."),
    Number("valueOffsetX", "Values: horizontal", 0, -200, 200),
    Number("valueOffsetY", "Values: vertical", 0, -200, 200),
})
B.Section(id, "timerDock", "Timer placement", {
    Choice("timerAnchor", "Timer anchor", 1, { "Free position", "Top left", "Top right", "Bottom left", "Bottom right" }),
    Number("timerWindow", "Attach to window", 1, 1, MAX_WINDOWS),
    Number("timerDockX", "Docked timer: horizontal", 0, -200, 200),
    Number("timerDockY", "Docked timer: vertical", 0, -200, 200),
    Choice("timerAlign", "Timer text alignment", 2, { "Left", "Center", "Right" }),
})

do
    local Derive = B.Derive
    local defaultTypes = { 1, 3, 8, 6, 10 }
    -- A choice of any meter, or none: the Mythic+ start, each role, combat and a boss wipe.
    local meterOrKeep = { "Keep selected meter", unpack(NS.DamageMeterTypeLabels) }
    local windowVisibility = { "Same as All windows", "Always", "In combat", "Out of combat", "Mouseover", "Never" }
    local ROLE_TIP = "Applies at login and when you change specialization."
    local windowAnchors = { "Screen" }
    for index = 1, MAX_WINDOWS - 1 do
        windowAnchors[index + 1] = NS.Text("Window %d"):format(index)
    end
    local winXProto = Number("", "Horizontal position", -20, -4000, 4000)
    winXProto.previewOnly, winXProto.category = true, "advanced"
    local winYProto = Number("", "Vertical position", 0, -3000, 3000)
    winYProto.previewOnly, winYProto.category = true, "advanced"
    -- Edit Mode owns these offsets. A detached window keeps its screen position.
    local mapX = Number("", "Horizontal position", 0, -4000, 4000)
    local mapY = Number("", "Vertical position", 0, -3000, 3000)
    mapX.hidden, mapY.hidden = true, true
    local mythicSwapProto = Bool("", "Switch to Overall when a Mythic+ run ends", false)
    local mythicTypeProto = Choice("", "Meter at Mythic+ start", 1, meterOrKeep)
    if NS.Client.isForever then
        mythicSwapProto.hidden = true
        mythicTypeProto.hidden = true
    end
    local WIN_PROTOS = {
        Type = Choice("", "Meter", 1, NS.DamageMeterTypeLabels),
        Session = Choice("", "Fight", 1, { "Current fight", "Overall" }),
        Width = Number("", "Width", NS.Client.isForever and 340 or 260, 150, 900),
        Height = Number("", "Height", 170, 50, 900),
        RaidRows = B.Tooltip(Number("", "Rows in raids", 0, 0, 30), "0 = fit the window height."),
        AnchorWindow = B.Tooltip(Choice("", "Anchor to", 1, windowAnchors),
            "Moving the other meter moves this window too."),
        AnchorSide = Choice("", "Position relative to the other meter", 1, { "Below", "Above", "Right", "Left" }),
        AnchorGap = Number("", "Space between windows", 8, 0, 100),
        Scale = Number("", "Window scale (%)", 100, 50, 200, 5),
        Layer = B.Tooltip(Number("", "MSUF layer", -1, -1, 30), "Auto or 1-30."),
        X = winXProto,
        Y = winYProto,
        Locked = Bool("", "Lock window", false),
        ClickThrough = B.Tooltip(Choice("", "Click through the window", NS.DamageMeterClickThrough.NEVER,
            { "Never", "In combat", "Always" }), "Mouseover windows cannot be click-through."),
        HideHeaderTimer = Bool("", "Hide combat timer in this window", false),
        AutoCurrent = Choice("", "Return to current fight", 1, { "Same as All windows", "Always", "Never" }),
        SyncSession = Bool("", "Synchronize fight selection", false),
        MythicSwap = mythicSwapProto,
        MythicType = mythicTypeProto,
        RoleTank = B.Tooltip(Choice("", "Meter as tank", 1, meterOrKeep), ROLE_TIP),
        RoleHealer = B.Tooltip(Choice("", "Meter as healer", 1, meterOrKeep), ROLE_TIP),
        RoleDamager = B.Tooltip(Choice("", "Meter as damage dealer", 1, meterOrKeep), ROLE_TIP),
        CombatType = B.Tooltip(Choice("", "Meter in combat", 1, meterOrKeep), "The window returns to its own meter when combat ends."),
        WipeType = B.Tooltip(Choice("", "Meter after a boss wipe", 1, meterOrKeep),
            "Shown after a failed boss attempt until the next fight starts."),
        OwnSpells = B.Tooltip(Bool("", "Show only my spells", false), "Lists your own spells for this meter instead of the group."),
        LoadVisibility = Choice("", "When to show", 1, windowVisibility),
        GroupCondition = Choice("", "Group condition", NS.DamageMeterGroupCondition.ANY, { "Any group status", "Solo", "In a group" }),
        RequireTarget = Bool("", "Require a target", false),
        HideDungeon = Bool("", "Hide in dungeons", false),
        HideDelve = Bool("", "Hide in Delves", false),
        HideRaid = Bool("", "Hide in raids", false),
        HidePvP = Bool("", "Hide in battlegrounds and arenas", false),
        HideWorld = Bool("", "Hide outside instances", false),
    }
    for _, key in ipairs({ "LoadVisibility", "GroupCondition", "RequireTarget", "HideDungeon",
        "HideDelve", "HideRaid", "HidePvP", "HideWorld" }) do
        WIN_PROTOS[key].loadCondition = true
    end
    for i = 1, MAX_WINDOWS do
        local p = "w" .. i
        local title = NS.Text("Window %d"):format(i)
        B.Section(id, p, title, {
            Derive(WIN_PROTOS.Type, p .. "Type", defaultTypes[i]),
            Derive(WIN_PROTOS.Session, p .. "Session"),
            Derive(WIN_PROTOS.Width, p .. "Width"),
            Derive(WIN_PROTOS.Height, p .. "Height"),
            Derive(WIN_PROTOS.RaidRows, p .. "RaidRows"),
            Derive(WIN_PROTOS.AnchorWindow, p .. "AnchorWindow"),
            Derive(WIN_PROTOS.AnchorSide, p .. "AnchorSide"),
            Derive(WIN_PROTOS.AnchorGap, p .. "AnchorGap"),
            Derive(WIN_PROTOS.Scale, p .. "Scale"),
            Derive(WIN_PROTOS.Layer, p .. "Layer"),
            Derive(WIN_PROTOS.X, p .. "X"),
            Derive(WIN_PROTOS.Y, p .. "Y", (NS.Client.isForever and 60 or 20) + (i - 1) * 190),
            Derive(mapX, p .. "MapX"),
            Derive(mapY, p .. "MapY"),
            Derive(WIN_PROTOS.Locked, p .. "Locked"),
            Derive(WIN_PROTOS.ClickThrough, p .. "ClickThrough"),
            Derive(WIN_PROTOS.HideHeaderTimer, p .. "HideHeaderTimer"),
            Derive(WIN_PROTOS.AutoCurrent, p .. "AutoCurrent"),
            Derive(WIN_PROTOS.SyncSession, p .. "SyncSession"),
            Derive(WIN_PROTOS.MythicSwap, p .. "MythicSwap"),
            Derive(WIN_PROTOS.MythicType, p .. "MythicType"),
            Derive(WIN_PROTOS.RoleTank, p .. "RoleTank"),
            Derive(WIN_PROTOS.RoleHealer, p .. "RoleHealer"),
            Derive(WIN_PROTOS.RoleDamager, p .. "RoleDamager"),
            Derive(WIN_PROTOS.CombatType, p .. "CombatType"),
            Derive(WIN_PROTOS.WipeType, p .. "WipeType"),
            Derive(WIN_PROTOS.OwnSpells, p .. "OwnSpells"),
        }, { window = i })
        B.Section(id, p, title, {
            Derive(WIN_PROTOS.LoadVisibility, p .. "LoadVisibility"),
            Derive(WIN_PROTOS.GroupCondition, p .. "GroupCondition"),
            Derive(WIN_PROTOS.RequireTarget, p .. "RequireTarget"),
            Derive(WIN_PROTOS.HideDungeon, p .. "HideDungeon"),
            Derive(WIN_PROTOS.HideDelve, p .. "HideDelve"),
            Derive(WIN_PROTOS.HideRaid, p .. "HideRaid"),
            Derive(WIN_PROTOS.HidePvP, p .. "HidePvP"),
            Derive(WIN_PROTOS.HideWorld, p .. "HideWorld"),
        }, { window = i, loadCondition = true })
    end
end

-- Presentation dependencies for the menu: enableKey needs the named switch on,
-- disabledBy needs it off, requiresChoice needs one of the listed choices.
local rules = NS.SuiteCatalog.damageMeter.rules
rules.headerSeparator.requiresChoice = { key = "headerLine", values = { [1] = true } }
rules.visibility.loadCondition = true
rules.windowEntranceSpeed.requiresChoice = { key = "windowEntrance",
    values = { [2] = true, [3] = true, [4] = true, [5] = true, [6] = true } }
-- Positions are edited through the preview. Keep their profile rules and
-- ranges so existing layouts, imports and Edit Mode use the same values.
for _, rule in pairs(rules) do
    if not rule.previewOnly and rule.key:match("[XY]$") then rule.previewOnly = true end
end
for _, kind in ipairs({ "settings", "reset", "session", "type", "target" }) do
    rules[kind .. "OffsetX"].hidden, rules[kind .. "OffsetY"].hidden, rules[kind .. "Size"].hidden = true, true, true
end
rules.favoriteMeters.hidden = true
-- WoW Forever has no Mythic+ keystones: like the window's Mythic+ choices
-- above, the reset has nothing to act on (D.WantsMythicEvents).
rules.mythicReset.hidden = NS.Client.isForever or nil
rules.threatWarning.hidden = not NS.Client.isForever or nil
rules.threatWarningAt.hidden = rules.threatWarning.hidden
rules.threatWarningAt.enableKey = "threatWarning"
rules.leftColor.disabledBy = "leftClassColor"
rules.rightColor.disabledBy = "rightClassColor"
rules.barColor.disabledBy = "classColors"
rules.gradientStrength.enableKey = "gradientEnabled"
rules.gradientColor.enableKey = "gradientEnabled"
for _, key in ipairs({ "gradientDirLeft", "gradientDirRight", "gradientDirUp", "gradientDirDown" }) do
    rules[key].hidden = true -- The Bars-style D-pad below owns these switches.
    rules[key].enableKey = "gradientEnabled"
end
rules.iconSkin.hidden = true
rules.inspectRemoteSpecs.requiresChoice = { key = "iconStyle", values = { [ICON.SPEC] = true } }
rules.iconZoom.requiresChoice = { key = "iconStyle", values = { [ICON.SPEC] = true, [ICON.CLASS] = true } }
rules.shadowOpacity.requiresChoice = { key = "outline", values = SHADOWED }
rules.shadowDistance.requiresChoice = { key = "outline", values = SHADOWED }
local CUSTOM = { [NS.DamageMeterValueFormat.CUSTOM] = true }
rules.valueOrder.requiresChoice = { key = "numberFormat", values = CUSTOM }
rules.valueSeparator.requiresChoice = { key = "numberFormat", values = CUSTOM }
for _, key in ipairs({ "totalColumnWidth", "rateColumnWidth", "percentColumnWidth" }) do
    rules[key].requiresChoice = { key = "numberFormat", values = { [NS.DamageMeterValueFormat.COLUMNS] = true } }
end
-- The target filter button hides with the session and meter selectors (Window.lua HeaderSlots).
rules.targetSelector.enableKey = "headerSelectors"
rules.englishDecimals.enableKey = "englishNumbers"
rules.englishKDecimals.enableKey = "englishNumbers"
for _, key in ipairs({ "headerTimerFormat", "headerTimerSize", "headerTimerOffsetX", "headerTimerOffsetY" }) do
    rules[key].enableKey = "headerTimer"
end
for _, key in ipairs({ "tooltipRows", "tooltipScale" }) do rules[key].enableKey = "hoverTooltip" end
for _, key in ipairs({ "timerFormat", "timerSize", "timerKeep", "timerX", "timerY", "timerDecimals", "timerDesaturate", "timerTextColor",
    "timerBackground", "timerBackgroundAlpha", "timerBorderSize", "timerBorderColor" }) do
    rules[key].enableKey = "timer"
end
-- Including the icon applies to the full-row and filled-portion borders. The
-- border thickness and color also draw the separate icon border, so they
-- stay editable with Row border None (Rows.lua StyleRowBorder).
rules.rowBorderIcon.requiresChoice = { key = "rowBorderMode", values = { [BORDER.FULL] = true, [BORDER.FILLED] = true } }
rules.timerX.category, rules.timerY.category = "advanced", "advanced"
for i = 1, MAX_WINDOWS do
    local prefix = "w" .. i
    local targets = {}
    for choice = 2, i do targets[choice] = true end
    for _, key in ipairs({ "AnchorSide", "AnchorGap" }) do
        rules[prefix .. key].requiresChoice = { key = prefix .. "AnchorWindow", values = targets }
    end
end

local METER_CHOICES = { "Type", "MythicType", "RoleTank", "RoleHealer", "RoleDamager", "CombatType", "WipeType" }

-- Delves used to hide with "Hide in dungeons" (the client calls them
-- scenarios). A profile saved before Hide in Delves existed keeps that
-- behaviour: the new switch starts from the old one, once, because a stored
-- value (even false) is never derived again.
-- A WoW Forever profile can name Threat, which other clients lack: there the
-- window starts with its default meter and a pick keeps the selected one. The
-- generic check would clamp the number to the last, unrelated meter.
NS.SuiteCatalog[id].prepareConfig = function(config)
    for i = 1, MAX_WINDOWS do
        local prefix = "w" .. i
        local dungeon, delve = prefix .. "HideDungeon", prefix .. "HideDelve"
        if config[delve] == nil and config[dungeon] == true then config[delve] = true end
        for _, name in ipairs(METER_CHOICES) do
            local key = prefix .. name
            local rule, value = rules[key], config[key]
            if type(value) == "number" and value > #rule.choices then config[key] = rule.default end
        end
    end
end

for _, key in ipairs({ "iconBorderStyle", "iconBorderSize", "iconBorderColor", "iconBorderAlpha", "iconBorderGap" }) do
    rules[key].enableKey = "iconBorderCustom"
end
for _, key in ipairs({ "timerAnchor", "timerWindow", "timerDockX", "timerDockY", "timerAlign" }) do
    rules[key].enableKey = "timer"
end
