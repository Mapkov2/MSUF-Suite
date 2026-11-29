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
    title = "Damage meter",
    description = "Lightweight meter windows for damage, healing, interrupts, dispels, deaths and damage taken. They read the client's own combat data; Blizzard's meter window stays hidden while this module is active.",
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
        { "Original menus", "Match meter look", "Clean Modern", "Midnight Blue", "Midnight Dark", "MSUF Forever", "Class Style" }),
        "Styles the meter, fight, target and window menus. Click the fight button in the preview to try it."),
})
B.Section(id, "general", "Windows and data", {
    Number("windowCount", "Number of windows", 2, 1, MAX_WINDOWS),
    Number("refreshRate", "Update interval in combat (seconds)", 1.5, 0.2, 2, 0.1),
    Choice("visibility", "Show windows", VISIBILITY.ALWAYS,
        { "Always", "In combat", "In a group", "Mouseover", "Never", "Out of combat" }),
    Bool("autoCurrent", "Return to the current fight when combat starts", true),
    Bool("mythicReset", "Reset data when a Mythic+ keystone starts", true),
    Bool("toggleTimer", "Meter hotkey also toggles combat timer", true),
    Bool("toggleHistory", "Meter hotkey also toggles spell history", false),
    Bool("confirmReset", "Ask before resetting data", true),
    Choice("reportLines", "Lines in chat reports", 2, { "3 lines", "5 lines", "10 lines" }),
    B.String("favoriteMeters", "Favorite meters", "0,2,5,9", 128),
})
B.Section(id, "bars", "Bars", {
    Texture("barTexture", "Bar texture"),
    Number("barHeight", "Bar height", 18, 8, 40),
    Number("barSpacing", "Bar spacing", 2, -1, 10),
    Number("barsOffsetX", "Bars: horizontal", 0, -200, 200),
    Number("barsOffsetY", "Bars: vertical", 0, -200, 200),
    Number("barsLayer", "Bars: MSUF layer (-1 = Auto)", -1, -1, 30),
    Bool("classColors", "Class-colored bars", true),
    Color("barColor", "Bar color", initial.barColor),
    Number("barAlpha", "Bar opacity (percent)", 100, 0, 100, 5),
    B.Tooltip(Choice("smoothFill", "Smooth bar fill", NS.DamageMeterSmoothFill.OFF, { "Off", "On" }),
        "Bars glide to their new length instead of jumping. The client animates them, so it costs no extra updates."),
    Color("trackColor", "Bar background color", initial.trackColor),
    Number("trackAlpha", "Bar background opacity (percent)", initial.trackAlpha, 0, 100, 5),
    Choice("iconStyle", "Bar icons", 2, { "None", "Specialization", "Class" }),
    B.Automation(Bool("inspectRemoteSpecs", "Update group specializations (sends inspect requests)", false)),
    B.String("iconSkin", "Icon skin", "CUSTOM", 64),
    Number("iconZoom", "Icon zoom (percent)", 6, 0, 20),
    Number("iconOffsetX", "Icons: horizontal", 0, -200, 200),
    Number("iconOffsetY", "Icons: vertical", 0, -200, 200),
    Number("iconLayer", "Icons: MSUF layer (-1 = Auto)", -1, -1, 30),
    Number("iconSize", "Icon size (0 = bar height)", 0, 0, 40),
    Choice("rowBorderMode", "Row border", 1, { "None", "Full row", "Filled portion" }),
    Number("rowBorderSize", "Row border thickness", 1, 1, 16),
    Color("rowBorderColor", "Row border color", "575b58"),
    Bool("rowBorderIcon", "Include icon in row border", false),
    Bool("iconBorder", "Separate icon border", false),
    Bool("showPlayer", "Keep your own bar visible", true),
    Bool("glossEnabled", "Glossy bars", false),
    Number("glossStrength", "Gloss strength (percent)", 50, 0, 100, 5),
    Bool("gradientEnabled", "Bar gradient", false),
    Number("gradientStrength", "Gradient strength (percent)", 45, 0, 100, 5),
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
    Number("shadowOpacity", "Shadow opacity (percent)", 100, 20, 100, 5),
    Choice("shadowDistance", "Shadow distance", 1, { "1 px", "2 px" }),
    Number("textOpacity", "Text opacity (percent)", 100, 50, 100, 5),
    Number("baseline", "Text baseline (px)", 0, -4, 4),
})
B.Section(id, "window", "Window and header", {
    Color("bgColor", "Background color", initial.bgColor),
    Number("bgAlpha", "Background opacity (percent)", initial.bgAlpha, 0, 100, 5),
    Number("borderSize", "Border thickness", initial.borderSize, 0, 16),
    Color("borderColor", "Border color", initial.borderColor),
    Bool("headerVisible", "Show header", true),
    Bool("headerOutside", "Place header above the window", false),
    Bool("overallTitlePrefix", "Show Overall before the meter name", false),
    Bool("headerSelectors", "Show session and meter selectors", true),
    Bool("headerSessionShortcuts", "Show Current / Overall toggle", true),
    Number("headerHeight", "Header height", 22, 14, 40),
    Color("headerColor", "Header color", initial.headerColor),
    Number("headerAlpha", "Header opacity (percent)", initial.headerAlpha, 0, 100, 5),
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
    Number("titleSize", "Title size (0 = header text size)", 0, 0, 40),
    Bool("headerMouseover", "Show header buttons only on mouseover", false),
})
B.Section(id, "details", "Details", {
    Bool("targetSelector", "Show target filter button", true),
    Bool("combatDetails", "Show identifiable party spell details in combat", true),
    Bool("inlineRecap", "Open death details inside the meter", false),
    Choice("tooltipAnchor", "Breakdown position", 1, { "Above hovered row", "Screen center", "Left of window", "Right of window" }),
    Bool("breakdownOwnTexture", "Use a separate breakdown texture", false),
    Texture("breakdownTexture", "Breakdown bar texture"),
    Bool("hoverTooltip", "Show target damage on mouseover (spells when unavailable)", true),
    Number("tooltipRows", "Breakdown rows", 10, 3, 20),
    Number("tooltipScale", "Breakdown scale (percent)", 100, 80, 150, 5),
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
    Number("headerTimerSize", "Header timer size (0 = header text size)", 0, 0, 40),
    Bool("timer", "Show a separate floating timer", false),
    Choice("timerFormat", "Floating timer format", TIMER_FORMAT.PLAIN, timerFormats),
    Number("timerSize", "Timer text size", 26, 10, 40),
    Bool("timerDecimals", "Show tenths of a second", false),
    Bool("timerDesaturate", "Dim timer color outside combat", false),
    Color("timerTextColor", "Timer text color", "ffffff"),
    Color("timerBackground", "Timer background color", "101010"),
    Number("timerBackgroundAlpha", "Timer background opacity (percent)", 0, 0, 100, 5),
    Number("timerBorderSize", "Timer border thickness", 0, 0, 4),
    Color("timerBorderColor", "Timer border color", "575b58"),
    Bool("timerKeep", "Keep the last duration after combat", false),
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
    Number("borderAlpha", "Window border opacity (percent)", 100, 0, 100, 5),
    Number("borderGap", "Window border distance", 0, -8, 16),
    Bool("borderTop", "Window border: top", true),
    Bool("borderBottom", "Window border: bottom", true),
    Bool("borderLeft", "Window border: left", true),
    Bool("borderRight", "Window border: right", true),
    Choice("rowBorderStyle", "Row border style", 1, borderLooks),
    Number("rowBorderAlpha", "Row border opacity (percent)", 100, 0, 100, 5),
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
    Number("iconBorderAlpha", "Icon border opacity (percent)", 100, 0, 100, 5),
    Number("iconBorderGap", "Icon border distance", 0, -4, 8),
})
B.Section(id, "separators", "Separators", {
    Bool("rowSeparators", "Show row separators", false),
    Bool("iconSeparator", "Separate icons from bars", false),
    Bool("headerSeparator", "Show a line below the header", false),
    Color("separatorColor", "Separator color", "575b58"),
    Number("separatorAlpha", "Separator opacity (percent)", 70, 0, 100, 5),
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
local fontRoles = { { "names", "Name font" }, { "values", "Value font" }, { "header", "Header font" },
    { "details", "Breakdown font" }, { "timer", "Floating timer font" } }
for _, role in ipairs(fontRoles) do
    B.Section(id, role[1] .. "Font", role[2], {
        Bool(role[1] .. "FontCustom", "Use a separate font and text style", false),
        Font(role[1] .. "Font", "Font"),
        Choice(role[1] .. "Outline", "Text style", 2,
            { "Shadow", "Outline", "Thick outline", "None", "Outline + shadow", "Thick outline + shadow" }),
        Choice(role[1] .. "Rendering", "Font rendering", NS.FontRendering.SLUG, { "Smooth", "Sharp / pixel", "Slug" }),
    })
end
B.Section(id, "namesFont", "Name font", {
    Bool("showRealm", "Show server names", false),
    Number("nameMaxChars", "Shorten names after characters (0 = off)", 0, 0, 40),
    Bool("nameEllipsis", "Add ... to shortened names", true),
    Bool("leftClassColor", "Class-colored names", false),
    Color("leftColor", "Name color", initial.leftColor),
    Number("nameLayer", "Names: MSUF layer (-1 = Auto)", -1, -1, 30),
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
    Number("englishDecimals", "English K/M/B decimal places (-1 = Auto)", -1, -1, 2),
    Number("englishKDecimals", "English K decimal places (-1 = shared)", -1, -1, 2),
    Bool("rightClassColor", "Class-colored values", false),
    Color("rightColor", "Value color", initial.rightColor),
    Number("valueLayer", "Values: MSUF layer (-1 = Auto)", -1, -1, 30),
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

local defaultTypes = { 1, 3, 8, 6, 10 }
-- A choice of any meter, or none: the Mythic+ start and each role.
local meterOrKeep = { "Keep selected meter", unpack(NS.DamageMeterTypeLabels) }
local windowVisibility = { "Use shared setting", "Always", "In combat", "Out of combat", "Mouseover", "Never" }
local ROLE_TIP = "Applies at login and when a specialization change brings this role. A Mythic+ meter keeps its window during a keystone."
local windowAnchors = { "Screen" }
for index = 1, MAX_WINDOWS - 1 do
    windowAnchors[index + 1] = NS.Text("Window %d"):format(index)
end
for i = 1, MAX_WINDOWS do
    local p = "w" .. i
    local title = NS.Text("Window %d"):format(i)
    B.Section(id, p, title, {
        Choice(p .. "Type", "Meter", defaultTypes[i], NS.DamageMeterTypeLabels),
        Choice(p .. "Session", "Fight", 1, { "Current fight", "Overall" }),
        Number(p .. "Width", "Width", NS.Client.isForever and 340 or 260, 150, 900),
        Number(p .. "Height", "Height", 170, 50, 900),
        Number(p .. "RaidRows", "Rows in raids (0 uses the window height)", 0, 0, 30),
        B.Tooltip(Choice(p .. "AnchorWindow", "Anchor to", 1, windowAnchors),
            "Attach this window to a lower-numbered meter. Move that meter to move both windows."),
        Choice(p .. "AnchorSide", "Position relative to the other meter", 1, { "Below", "Above", "Right", "Left" }),
        Number(p .. "AnchorGap", "Space between windows", 8, 0, 100),
        Number(p .. "Scale", "Window scale (percent)", 100, 50, 200, 5),
        Number(p .. "Layer", "MSUF layer (-1 = Auto)", -1, -1, 30),
        Number(p .. "X", "Horizontal position", -20, -4000, 4000),
        Number(p .. "Y", "Vertical position", (NS.Client.isForever and 60 or 20) + (i - 1) * 190, -3000, 3000),
        Bool(p .. "Locked", "Lock window", false),
        B.Tooltip(Choice(p .. "ClickThrough", "Click through the window", NS.DamageMeterClickThrough.NEVER,
            { "Never", "In combat", "Always" }),
            "Clicks pass through the window to the game. Edit Mode and the preview still use the mouse, and Mouseover windows cannot be click-through."),
        Choice(p .. "AutoCurrent", "Return to current fight", 1, { "Use shared setting", "Always", "Never" }),
        Bool(p .. "SyncSession", "Synchronize fight selection", false),
        Bool(p .. "MythicSwap", "Switch to Overall when a Mythic+ run ends", false),
        Choice(p .. "MythicType", "Meter at Mythic+ start", 1, meterOrKeep),
        B.Tooltip(Choice(p .. "RoleTank", "Meter as tank", 1, meterOrKeep), ROLE_TIP),
        B.Tooltip(Choice(p .. "RoleHealer", "Meter as healer", 1, meterOrKeep), ROLE_TIP),
        B.Tooltip(Choice(p .. "RoleDamager", "Meter as damage dealer", 1, meterOrKeep), ROLE_TIP),
    }, { window = i })
    B.Section(id, p, title, {
        Choice(p .. "LoadVisibility", "When to show", 1, windowVisibility),
        Choice(p .. "GroupCondition", "Group condition", NS.DamageMeterGroupCondition.ANY, { "Any group status", "Solo", "In a group" }),
        Bool(p .. "RequireTarget", "Require a target", false),
        Bool(p .. "HideDungeon", "Hide in dungeons", false),
        Bool(p .. "HideDelve", "Hide in Delves", false),
        Bool(p .. "HideRaid", "Hide in raids", false),
        Bool(p .. "HidePvP", "Hide in battlegrounds and arenas", false),
        Bool(p .. "HideWorld", "Hide outside instances", false),
    }, { window = i, loadCondition = true })
    if NS.Client.isForever then
        NS.SuiteCatalog[id].rules[p .. "MythicSwap"].hidden = true
        NS.SuiteCatalog[id].rules[p .. "MythicType"].hidden = true
    end
end

-- Presentation dependencies for the menu: enableKey needs the named switch on,
-- disabledBy needs it off, requiresChoice needs one of the listed choices.
local rules = NS.SuiteCatalog.damageMeter.rules
rules.visibility.loadCondition = true
-- Positions are edited through the preview. Keep their profile rules and
-- ranges so existing layouts, imports and Edit Mode use the same values.
for _, rule in pairs(rules) do
    if rule.key:match("[XY]$") then rule.previewOnly = true end
end
for _, kind in ipairs({ "settings", "reset", "session", "type", "target" }) do
    rules[kind .. "OffsetX"].hidden, rules[kind .. "OffsetY"].hidden, rules[kind .. "Size"].hidden = true, true, true
end
rules.favoriteMeters.hidden = true
-- WoW Forever has no Mythic+ keystones: like the window's Mythic+ choices
-- above, the reset has nothing to act on (D.WantsMythicEvents).
rules.mythicReset.hidden = NS.Client.isForever or nil
rules.breakdownTexture.enableKey = "breakdownOwnTexture"
rules.leftColor.disabledBy = "leftClassColor"
rules.rightColor.disabledBy = "rightClassColor"
rules.barColor.disabledBy = "classColors"
rules.glossStrength.enableKey = "glossEnabled"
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
rules.englishDecimals.enableKey = "englishNumbers"
rules.englishKDecimals.enableKey = "englishNumbers"
rules.headerTimer.enableKey = "combatTime"
for _, key in ipairs({ "headerTimerFormat", "headerTimerSize", "headerTimerOffsetX", "headerTimerOffsetY" }) do
    rules[key].enableKey = "headerTimer"
end
rules.timer.enableKey = "combatTime"
for _, key in ipairs({ "tooltipRows", "tooltipScale", "spellTooltips" }) do rules[key].enableKey = "hoverTooltip" end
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
    rules["w" .. i .. "X"].category = "advanced"
    rules["w" .. i .. "Y"].category = "advanced"
    local prefix = "w" .. i
    local targets = {}
    for choice = 2, i do targets[choice] = true end
    for _, key in ipairs({ "AnchorSide", "AnchorGap" }) do
        rules[prefix .. key].requiresChoice = { key = prefix .. "AnchorWindow", values = targets }
    end
end

-- Delves used to hide with "Hide in dungeons" (the client calls them
-- scenarios). A profile saved before Hide in Delves existed keeps that
-- behaviour: the new switch starts from the old one, once, because a stored
-- value (even false) is never derived again.
NS.SuiteCatalog[id].prepareConfig = function(config)
    for i = 1, MAX_WINDOWS do
        local dungeon, delve = "w" .. i .. "HideDungeon", "w" .. i .. "HideDelve"
        if config[delve] == nil and config[dungeon] == true then config[delve] = true end
    end
end

rules.bgTexture.enableKey = "bgTextured"
rules.headerTexture.enableKey = "headerTextured"
for _, role in ipairs(fontRoles) do
    for _, suffix in ipairs({ "Font", "Outline", "Rendering" }) do
        rules[role[1] .. suffix].enableKey = role[1] .. "FontCustom"
    end
end
for _, key in ipairs({ "iconBorderStyle", "iconBorderSize", "iconBorderColor", "iconBorderAlpha", "iconBorderGap" }) do
    rules[key].enableKey = "iconBorderCustom"
end
for _, key in ipairs({ "timerAnchor", "timerWindow", "timerDockX", "timerDockY", "timerAlign" }) do
    rules[key].enableKey = "timer"
end
