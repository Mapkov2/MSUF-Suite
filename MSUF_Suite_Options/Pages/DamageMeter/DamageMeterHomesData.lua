local _, P = ...
-- The damage meter's homes (the format: Menu/EditorHomes.lua): the rows of a window tab's list and the sections of
-- their settings, in the order of the approved picture (MSUF-DamageMeter-Bars.png). Every registry part is in one
-- home (the part's own), and rules sort each part's setting keys into its sections by what a player asks. A window
-- tab shows the window's own settings and the styling every window shares; "For all windows" (the All windows tab
-- behind its look page) shows the shared ones and the meter-wide ones (look, windows and updates, resets, chat reports).
-- Data only: read on the first open of a home.
local RETAIL = not P.Suite.Client.isForever
local SHARED = "Applies to all windows"
-- WoW Forever has no Mythic+ keystones: those settings are dropped there (DamageMeterRegistry.lua D1).
local MYTHIC = RETAIL and " *MythicSwap *MythicType" or ""

P.DamageMeterHomesData = {
    homes = {
        { key = "window", label = "Whole window", sub = "Size, place, font", parts = { "meter", "window", "anchor" },
            sections = { "+Meter and fight", "Meter by role", "Meter in combat", "Size", "Attach to another window", "Mouse",
                -- On a window tab Font is the meter's one font: it changes every window.
                -- Threat warning has rows on WoW Forever only (Retail drops it, D2); a section without rows is not shown.
                "~Same for all windows", "Threat warning", "Font",
                "Look and menus", "Windows and updates", "Resets", "Chat reports" } },
        { key = "shown", label = "When shown", sub = "Combat, group, animation", value = "*LoadVisibility", parts = { "windowShown" },
            sections = { "+When it shows", "Hide in", "Animation" } },
        { key = "titleBar", label = "Title bar", sub = SHARED, switch = "header",
            parts = { "header", "title", "buttons", "headerTimer" },
            sections = { "+Color", "Gradient", "Accent line", "Border", "Title", "Buttons", "Combat time", "Text", "Texture and place" } },
        { key = "bars", label = "Bars", sub = "Color, texture, height, border", parts = { "bars", "rowBorder", "separators" },
            sections = { "+Color", "+Texture", "~In the list", "Always show me", "Group total", "Rank numbers", "Deaths", "Lines between bars",
                "~How they look", "Border around each bar",
                "Gradient and gloss", "Empty part of the bar", "Opacity", "Moves smoothly", "Space between bars" },
            switches = { ["Always show me"] = "showPlayer", ["Group total"] = "totalRow", ["Rank numbers"] = "rank",
                ["Lines between bars"] = "rowSeparators", ["Moves smoothly"] = "smoothFill" },
            styles = { ["Color"] = "tiles" } },
        { key = "icons", label = "Icons", sub = "Size, border", value = "iconStyle", parts = { "icon", "iconBorder" },
            sections = { "+Icon", "Border" }, switches = { ["Border"] = "iconBorder" } },
        { key = "name", label = "Name", sub = SHARED, switch = "name", parts = { "name" },
            sections = { "+Color", "+Length and server", "Font" } },
        { key = "values", label = "Values", sub = SHARED, switch = "value", parts = { "value" },
            sections = { "+What it shows", "+Color", "Number format", "Font" } },
        { key = "background", label = "Background", sub = SHARED, switch = "windowBg", parts = { "windowBg", "windowBorder" },
            sections = { "+Color", "+Texture", "Border" } },
        { key = "detailsClick", label = "Details on click", sub = "Spells, deaths", parts = { "details" },
            sections = { "+What it shows", "Texture", "Font" } },
        { key = "detailsHover", label = "Details on mouseover", sub = SHARED, switch = "tooltip",
            parts = { "tooltip" }, sections = { "+Tooltip" } },
        { key = "clock", label = "Combat clock", sub = SHARED, switch = "floatingTimer",
            parts = { "floatingTimer" }, sections = { "+Clock", "Place", "Color", "Font" } },
    },
    rules = {
        meter = {
            ["Meter and fight"] = "*Type *Session *OwnSpells *AutoCurrent *SyncSession *HideHeaderTimer" .. MYTHIC,
            ["Meter by role"] = "*RoleTank *RoleHealer *RoleDamager",
            ["Meter in combat"] = "*CombatType *WipeType",
            ["Threat warning"] = not RETAIL and "threatWarning threatWarningAt" or nil,
            ["Font"] = "font outline rendering shadowOpacity shadowDistance textOpacity baseline",
            ["Look and menus"] = "look dropdownStyle uiShape",
            ["Windows and updates"] = "enabled windowCount refreshRate toggleHistory",
            ["Resets"] = "autoCurrent confirmReset instanceReset" .. (RETAIL and " mythicReset" or ""),
            ["Chat reports"] = "reportLines",
        },
        window = {
            ["Size"] = "*RaidRows",
            ["Mouse"] = "*Locked *ClickThrough",
        },
        anchor = {
            ["Attach to another window"] = "*AnchorWindow *AnchorSide *AnchorGap",
        },
        windowShown = {
            ["When it shows"] = "visibility hideDuringBoss *LoadVisibility *GroupCondition *RequireTarget",
            ["Hide in"] = "*HideDungeon *HideDelve *HideRaid *HidePvP *HideWorld",
            ["Animation"] = "windowEntrance windowEntranceSpeed",
        },
        header = {
            ["Color"] = "headerColor headerAlpha titleColor",
            ["Gradient"] = "headerGradient headerTint headerDirection",
            ["Accent line"] = "headerLine headerAccentColor",
            ["Border"] = "headerBorderSize headerBorderColor",
            ["Text"] = "headerFontSize headerFontCustom headerFont headerOutline headerRendering headerShadowOpacity headerShadowDistance",
            ["Texture and place"] = "headerTextured headerTexture headerOutside",
        },
        title = {
            ["Title"] = "showTitle overallTitlePrefix",
        },
        buttons = {
            ["Buttons"] = "headerSelectors targetSelector headerSessionShortcuts headerMouseover headerButtonStyle",
        },
        headerTimer = {
            ["Combat time"] = "headerTimer headerTimerFormat",
        },
        bars = {
            ["Color"] = "classColors barColor",
            ["Texture"] = "barTexture",
            ["Always show me"] = "showPlayer markSelf", ["Group total"] = "totalRow", ["Deaths"] = "estimateDeaths hideFeign", ["Rank numbers"] = "rank",
            ["Gradient and gloss"] = "glossEnabled glossStrength gradientEnabled gradientStrength gradientColor"
                .. " gradientDirLeft gradientDirRight gradientDirUp gradientDirDown",
            ["Empty part of the bar"] = "trackColor trackAlpha",
            ["Opacity"] = "barAlpha",
            ["Moves smoothly"] = "smoothFill",
            ["Space between bars"] = "barSpacing",
        },
        rowBorder = {
            ["Border around each bar"] = "rowBorderMode rowBorderSize rowBorderStyle rowBorderColor rowBorderAlpha"
                .. " rowBorderIcon rowBorderGap rowBorderTop rowBorderBottom rowBorderLeft rowBorderRight",
        },
        separators = {
            ["Lines between bars"] = "rowSeparators iconSeparator headerSeparator separatorColor separatorAlpha separatorSize separatorInset",
        },
        icon = {
            ["Icon"] = "iconStyle iconZoom iconSkin inspectRemoteSpecs",
        },
        iconBorder = {
            ["Border"] = "iconBorder iconBorderCustom iconBorderStyle iconBorderSize iconBorderColor iconBorderAlpha"
                .. " iconBorderGap",
        },
        name = {
            ["Color"] = "leftClassColor leftColor",
            ["Length and server"] = "showRealm nameMaxChars nameEllipsis",
            ["Font"] = "namesFontCustom namesFont namesOutline namesRendering namesShadowOpacity namesShadowDistance",
        },
        value = {
            ["What it shows"] = "numberFormat percent valueOrder valueSeparator",
            ["Color"] = "rightClassColor rightColor valueHeat",
            ["Number format"] = "englishNumbers englishDecimals englishKDecimals",
            ["Font"] = "valuesFontCustom valuesFont valuesOutline valuesRendering valuesShadowOpacity valuesShadowDistance",
        },
        windowBg = {
            ["Color"] = "bgColor bgAlpha",
            ["Texture"] = "bgTextured bgTexture",
        },
        windowBorder = {
            ["Border"] = "borderSize borderStyle borderColor borderAlpha borderArea borderGap"
                .. " borderTop borderBottom borderLeft borderRight",
        },
        details = {
            ["What it shows"] = "inlineRecap combatDetails spellTooltips",
            ["Texture"] = "breakdownOwnTexture breakdownTexture",
            ["Font"] = "detailsFontCustom detailsFont detailsOutline detailsRendering detailsShadowOpacity detailsShadowDistance",
        },
        tooltip = {
            ["Tooltip"] = "tooltipAnchor tooltipRows",
        },
        floatingTimer = {
            ["Clock"] = "timerFormat timerDecimals timerKeep toggleTimer",
            ["Place"] = "timerAnchor timerWindow timerAlign",
            ["Color"] = "timerTextColor timerDesaturate timerBackground timerBackgroundAlpha timerBorderColor timerBorderSize",
            ["Font"] = "timerFontCustom timerFont timerOutline timerRendering timerShadowOpacity timerShadowDistance",
        },
    },
    tiles = {
        -- The class colors of the sample (Warrior, Mage, Priest, Druid): the bars keep the class colors.
        ["bars/Color"] = {
            { label = "Class color", colors = { { 0.78, 0.61, 0.43 }, { 0.25, 0.78, 0.92 }, { 0.96, 0.55, 0.73 }, { 0.67, 0.83, 0.45 } },
                set = { classColors = true } },
            { label = "One color", set = { classColors = false } },
        },
    },
}
