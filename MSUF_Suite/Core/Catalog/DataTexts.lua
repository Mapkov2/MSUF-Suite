local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_DataTexts")
local Choice, Bool, Number, Color, Font, Texture = B.Choice, B.Bool, B.Number, B.Color, B.Font, B.Texture

NS.DataTextSources = {
    "None", "Gold", "Bag space", "Durability", "Clock", "FPS", "Latency", "Coordinates", "Location", "XP", "Session gold", "Date", "FPS / latency",
}
NS.DataTextSourceKeys = {
    false, "gold", "bags", "durability", "clock", "fps", "latency", "coordinates", "location", "xp", "sessionGold", "date", "fpsLatency",
}
-- Bounds imported configurations to at most 3072 place buttons.
-- Frames are acquired on demand and recycled across profile transitions.
NS.DataTextBarLimit = 256
NS.DataTextSlotLimit = 12
for _, source in ipairs({ { "Broker plugin", "broker" }, { "Currency", "currency" }, { "Crests", "crests" },
    { "Item level", "itemLevel" }, { "Professions", "professions" }, { "Specialization", "specialization" },
    { "Audio volume", "audio" }, { "Hearthstone", "hearth" }, { "XP / reputation", "progress" },
    { "Dungeon portals", "portals" }, { "Micro menu", "microMenu" },
    { "Specialization / loot", "specLoot" }, { "Travel cooldowns", "travel" }, { "Addon memory", "memory" },
    { "Great Vault", "vault" }, { "Supplies", "supplies" }, { "Friends online", "friends" },
    { "Guild online", "guild" }, { "Secondary stat", "secondaryStat" }, { "Mythic+ rating", "mythicRating" },
    { "Home latency", "homeLatency" }, { "XP / reputation bar", "progressBar" }, { "Gold today", "todayGold" },
    { "Equipment set", "equipmentSet" }, { "Talent loadout", "talentLoadout" }, { "Mail", "mail" },
    { "Mythic+ Keystone", "keystone" }, { "Time played", "timePlayed" }, { "Compass", "compass" } }) do
    NS.DataTextSources[#NS.DataTextSources + 1] = source[1]
    NS.DataTextSourceKeys[#NS.DataTextSourceKeys + 1] = source[2]
end
-- The saved value of each source is its position in the lists above.
NS.DataTextSourceIndex = { none = 1 }
for index, key in ipairs(NS.DataTextSourceKeys) do
    if key then NS.DataTextSourceIndex[key] = index end
end
function NS.DataTextSourceAvailable(key)
    if key == "talentLoadout" or key == "keystone" then return not NS.Client.isForever end
    if key == "vault" then return not NS.Client.isForever and NS.Client.HasAddOn("Blizzard_WeeklyRewards") end
    if key == "supplies" then return NS.Client.isForever == true end
    if key == "specLoot" then return not NS.Client.isForever end
    -- Mythic+ is Retail only.
    if key == "mythicRating" then return not NS.Client.isForever end
    if key == "itemLevel" or key == "crests" or key == "portals" then return NS.Client.modernEquipment == true end
    return true
end
NS.DataTextPoints = NS.AnchorPoints
-- The choice values of the bar and source settings below (each is its
-- label's position there); the DataTexts runtime names its modes through these.
NS.DataTextVisibility = { ALWAYS = 1, OUT_OF_COMBAT = 2, IN_COMBAT = 3, MOUSEOVER = 4 }
NS.DataTextLayout = { EQUAL = 1, FIT = 2 }
NS.DataTextPlacement = { FLOW = 1, CENTER = 2, FILL = 3 }
NS.DataTextDock = { FREE = 1, TOP = 2, BOTTOM = 3, LEFT = 4, RIGHT = 5 }
NS.DataTextAccentPosition = { BOTTOM = 1, TOP = 2 }
NS.DataTextCrestMode = { OBSERVED = 1, SELECTED = 2 }
NS.DataTextClockSource = { REALM = 1, LOCAL = 2 }
-- The stat choices of the Secondary stat place, in the order of their labels.
NS.DataTextStat = { CRIT = 1, HASTE = 2, MASTERY = 3, VERSATILITY = 4, LEECH = 5 }
NS.DataTextStatLabels = { "Critical strike", "Haste", "Mastery", "Versatility", "Leech" }
NS.DataTextPlaceColorMode = { BAR_DEFAULT = 1, CUSTOM = 2, CLASS = 3, DYNAMIC = 4 }
NS.DataTextPlaceLabelMode = { BAR_DEFAULT = 1, SHOW = 2, HIDE = 3 }
NS.DataTextPlaceColorLabels = { "Bar default", "Custom color", "Class color", "By rating / difficulty" }

function NS.CenterDefaultDataTexts(modules)
    local data = modules.dataTexts
    -- The Retail Suite installer once placed this bar at the right edge.
    -- Change only its untouched coordinates; Forever uses that edge on purpose.
    if type(data) == "table" and data.bar1Point == 9
        and data.bar1X == 0 and data.bar1Y == 170 then
        data.bar1Point = 8
    end
end
-- Each bar owns its visibility conditions independently of the unit frames.
NS.DataTextLoadConditions = {
    { "HideInHousing", "Housing" },
    { "HideInCombat", "In combat", "[combat] hide" },
    { "HideInGroup", "In group", "[group] hide" },
    { "HideInInstance", "In instance" },
    { "HideInVehicle", "In vehicle", "[@player,unithasvehicleui] hide; [vehicleui] hide" },
    { "HideMounted", "Mounted", "[mounted] hide" },
    { "HideNoTarget", "No target", "[@target,noexists] hide" },
    { "HideOutOfCombat", "Out of combat", "[nocombat] hide" },
    { "HideOutOfCombatNoTarget", "Out of combat and no target", "[nocombat,@target,noexists] hide" },
    { "HideResting", "Resting", "[resting] hide" },
    { "HideSolo", "Solo", "[nogroup] hide" },
    { "HideStealthed", "Stealthed", "[stealth] hide" },
    { "ShowWhenInjured", "Show only below 100% health" },
}
NS.DataTextDecidedConditions = { -- Greyed conditions are ignored until the visibility mode changes.
    [NS.DataTextVisibility.OUT_OF_COMBAT] = { HideInCombat = true, HideOutOfCombat = true },
    [NS.DataTextVisibility.IN_COMBAT] = { HideInCombat = true, HideOutOfCombat = true, HideOutOfCombatNoTarget = true },
}
NS.DataTextInjuryConditions = { HideNoTarget = true, HideOutOfCombat = true, HideOutOfCombatNoTarget = true }
NS.DataTextLooks = {
    { background = "0a1220", border = "41627a", accent = "57c7df", label = "a9ccdf",
      value = "f4f7fb", separator = "41627a", warning = "ff7575" },
    { background = "151719", border = "575b58", accent = "b9ab86", label = "d8ceb5",
      value = "e9e9e4", separator = "555a56", warning = "ed8d80" },
    { background = "14181b", border = "9f8960", accent = "d8b66a", label = "d8b66a",
      value = "f4f3eb", separator = "727774", warning = "ed8d80" },
    [5] = { background = "101010", border = "333333", accent = "e6ecf2", label = "bfc4c9",
      value = "f5f5f5", separator = "333333", warning = "ed8d80" },
}
NS.DataTextLooks[6] = B.ClassPreset(NS.DataTextLooks[5], {
    border = "border", separator = "border", accent = "accent", label = "label",
})
local initialLook = NS.Client.isForever and 3 or 2
local initial = NS.DataTextLooks[initialLook]
local function Capital(key) return key:sub(1, 1):upper() .. key:sub(2) end
function NS.DataTextBarStyleKey(bar, key) return "bar" .. bar .. Capital(key) end

B.Module("dataTexts", {
    title = "Data Bars",
    description = "Movable information bars with individually chosen data sources.",
    core = NS.Client.isForever, optIn = not NS.Client.isForever,
    page = "suite_dataTexts",
    -- Information bar addons: Titan Panel, ChocolateBar, Bazooka, EllesmereUIDataBars.
    conflicts = { "Titan", "ChocolateBar", "Bazooka", "EllesmereUIDataBars" },
    summary = "look barLook barWidth barHeight barVisibility barFontSize fontSize textAlign backgroundEnabled"
        .. " backgroundOpacity trackAltGold hideBlizzardBagBar",
})
-- New Forever setups use the small strip shown by the selected look.
NS.SuiteCatalog.dataTexts.rules.enabled.default = true
NS.SuiteCatalog.dataTexts.rules.enabled.label = "Enable Data Bars"
-- A global look selects its palette for the shared and own-style bars.
NS.SuiteCatalog.dataTexts.look = {
    key = "look", global = true,
    extra = function(values, lookIndex, config)
        values.customColors = false
        for _, bar in ipairs(NS.DataTextBarIDs(config)) do
            if config["bar" .. bar .. "StyleOverride"] then
                values["bar" .. bar .. "Look"] = lookIndex
                values["bar" .. bar .. "CustomColors"] = false
            end
        end
    end,
}

local barStyle = {
    Choice("look", "MSUF style", initialLook, { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Custom", "Clean Modern", "Class Style" }),
    Bool("backgroundEnabled", "Show background", true), Texture("backgroundTexture", "Background texture"),
    Number("backgroundOpacity", "Background opacity (%)", NS.Client.isForever and 94 or 82, 0, 100, 5),
    Bool("backgroundGradient", "Gradient", false), Color("backgroundFadeColor", "Background fade color", "10283a"),
    Number("surfaceDirection", "Gradient direction", 8, 1, 15), Number("surfaceGradient", "Gradient strength (%)", 100, 1, 100),
    Bool("borderEnabled", "Show border", true), Number("borderSize", "Border thickness", 1, 1, 4),
    Bool("accentEnabled", "Show accent line", true), Choice("accentPosition", "Accent position", 1, { "Bottom", "Top" }),
    Bool("separatorEnabled", "Separate places", false), Number("separatorSize", "Separator thickness", 1, 1, 3),
    Number("separatorLength", "Separator height (%)", 100, 10, 100, 5),
    Number("padding", "Space around text", 5, 0, 20), Number("gap", "Space between places", 0, 0, 20),
    Bool("bagBadge", "Show bag medallion", false), Number("bagBadgeSize", "Bag medallion size", 68, 36, 96),
    Bool("customColors", "Custom colors", false),
    Color("backgroundColor", "Background color", initial.background), Color("borderColor", "Border color", initial.border),
    Color("accentColor", "Accent color", initial.accent), Color("separatorColor", "Separator color", initial.separator),
    Bool("backgroundClassColor", "Class-colored background", false), Bool("borderClassColor", "Class-colored border", false),
    Bool("accentClassColor", "Class-colored accent line", false), Bool("separatorClassColor", "Class-colored separators", false),
}
local textStyle = {
    Font("font", "Font"), Number("fontSize", "Text size", NS.Client.isForever and 11 or 12, 9, 22),
    Choice("textOutline", "Text outline", 1, { "Outline", "Thick outline", "None", "Monochrome outline" }),
    Choice("fontRendering", "Font rendering", NS.FontRendering.SLUG, { "Smooth", "Sharp / pixel", "Slug" }),
    Bool("fontShadow", "Text shadow"), Number("fontShadowOpacity", "Shadow opacity (%)", 100, 20, 100, 5),
    Choice("fontShadowDistance", "Shadow distance", 1, { "1", "2" }), Choice("textAlign", "Text alignment", 2, { "Left", "Center", "Right" }),
    Bool("showLabels", "Show data names", true), Bool("sourceIcons", "Show data icons", false),
    Bool("fpsAccent", "Show FPS with unit and accent color", false), Bool("performanceLabels", "Separate FPS and latency labels", false),
    Bool("colorMemoryUnit", "Use a separate memory unit color", false), Color("memoryUnitColor", "Memory unit color", "28a6a1"),
    Bool("labelColon", "Colon after data names", true), Bool("clockLabel", "Show \"Time\" before the clock", true),
    Bool("bagsPercent", "Show used bag space as percent", false),
    Color("labelColor", "Label color", initial.label), Color("valueColor", "Value color", initial.value),
    Bool("valueClassColor", "Use class color for values", false), Color("warningColor", "Warning color", initial.warning),
}
local dependencies = {
    backgroundTexture = "backgroundEnabled", backgroundOpacity = "backgroundEnabled", borderSize = "borderEnabled",
    backgroundFadeColor = "backgroundGradient", surfaceDirection = "backgroundGradient", surfaceGradient = "backgroundGradient",
    accentPosition = "accentEnabled", separatorSize = "separatorEnabled", separatorLength = "separatorEnabled",
    bagBadgeSize = "bagBadge",
}
-- The first pick keeps the other look colors and enables customColors (Options Menu/Bridge.lua).
NS.DataTextPaletteColors = { backgroundColor = "background", borderColor = "border", accentColor = "accent",
    separatorColor = "separator", labelColor = "label", valueColor = "value", warningColor = "warning" }
-- Each class-color switch and the color it replaces with the player's class color (runtime BarStyle, preview).
NS.DataTextClassColors = { valueClassColor = "valueColor", backgroundClassColor = "backgroundColor",
    borderClassColor = "borderColor", accentClassColor = "accentColor", separatorClassColor = "separatorColor" }
NS.DataTextStyleKeys = {}
for _, group in ipairs({ barStyle, textStyle }) do
    for _, rule in ipairs(group) do
        NS.DataTextStyleKeys[#NS.DataTextStyleKeys + 1] = rule.key
        rule.enableKey = dependencies[rule.key]
    end
end
B.Section("dataTexts", "appearance", "Shared bar style", barStyle)
B.Section("dataTexts", "textStyle", "Shared text style", textStyle)
-- After the dependency table, which would clear the shadow's enable keys;
-- each bar's own style copies the linked rules below.
B.LinkFontShadow(NS.SuiteCatalog.dataTexts.rules)
B.Section("dataTexts", "minimizedWindows", "Minimized windows", {
    Bool("showMinimizedWindows", "Show minimized windows", false),
    Choice("minimizedWindowsPoint", "Position", 8, NS.AnchorLabels),
})
B.Section("dataTexts", "bags", "Blizzard bag buttons", {
    Bool("hideBlizzardBagBar", "Hide Blizzard bag buttons; use the Bag space DataText", true),
    Bool("bagBarMouseover", "Mouseover", false),
})
NS.SuiteCatalog.dataTexts.rules.bagBarMouseover.disabledBy = "hideBlizzardBagBar"
NS.SuiteCatalog.dataTexts.rules.hideBlizzardBagBar.hidden = true
NS.SuiteCatalog.dataTexts.rules.bagBarMouseover.hidden = true
B.Section("dataTexts", "gold", "Gold across characters", {
    Bool("trackAltGold", "Count this character's gold in the total", false),
})
B.Section('dataTexts', 'sources', 'Additional data sources', {
    Bool('itemLevelEquipped', 'Show equipped item level', true),
    Number('itemLevelDecimals', 'Item level decimals', 1, 0, 2),
    Choice('audioChannel', 'Audio channel', 1, { 'Master', 'Sound effects', 'Music', 'Ambience', 'Dialog' }),
    B.String('hearthItems', 'Hearthstone item / toy IDs in preference order', '6948', 1000),
    Bool('randomHearth', 'Choose a random owned Hearthstone variant for the next click', false),
    B.String('crestCurrencies', 'Observed seasonal upgrade stages in display order (empty = all)', '', 256),
    Choice('crestMode', 'Crest selection source', 1, { 'Observed upgrade stages', 'Selected crest currencies' }),
    B.String('crestCurrencyIDs', 'Selected crest currency IDs in display order', '', 1000),
    B.String('crestSeparator', 'Separator between Crest amounts', ' / ', 20),
    Bool('showTokenPrice', 'Show the native WoW Token market price in Gold tooltips', false),
})
NS.SuiteCatalog.dataTexts.rules.hearthItems.placeholder = "6948, 110560"

for _, key in ipairs({ "itemLevelEquipped", "itemLevelDecimals", "crestCurrencies", "crestMode",
    "crestCurrencyIDs", "crestSeparator", "showTokenPrice" }) do
    NS.SuiteCatalog.dataTexts.rules[key].hidden = not NS.Client.modernEquipment or nil
end

-- The built-in Clock, FPS, Latency, Durability and Coordinates places. The
-- defaults are what these places always showed.
B.Section("dataTexts", "clock", "Clock", {
    Choice("clockSource", "Clock time", NS.DataTextClockSource.REALM, { "Realm time", "Local time" }),
    Bool("clock24Hour", "Use 24-hour format", true),
    Bool("clockSeconds", "Show seconds", false),
})
B.Section("dataTexts", "warnings", "Warning thresholds", {
    Number("durabilityWarning", "Durability warns at or below (%)", 20, 1, 99),
    B.Tooltip(Number("bagSpaceWarning", "Bag space warns at or below (slots)", NS.Client.isForever and 4 or 0, 0, 50),
        "0 = off."),
    Number("fpsWarning", "FPS warns below", 30, 1, 300),
    Number("latencyWarning", "Latency warns at or above (ms)", 200, 20, 2000),
})
B.Section("dataTexts", "coordinates", "Coordinates", {
    Number("coordinateDecimals", "Coordinate decimal places", 1, 0, 3),
})

-- Settings are copied from the shared style when an override is switched on.
-- Section titles are built here, so their format strings translate here.
local BAR_TITLE, LOAD_TITLE, STYLE_TITLE = NS.Text("Bar %d"), NS.Text("Bar %d Visibility"), NS.Text("Bar %d styling")
-- Bars 1 to 3 are registered like any rule. Every other bar, the legacy bars
-- 4 to 12 included, builds its rules from the templates on demand (DynamicRule)
-- with the same keys, defaults, labels and sections. Their legacy defaults
-- differ from the template only in the name and the height on the screen.
local PHYSICAL_BARS, LEGACY_BARS = 3, 12
local function LegacyY(bar) return 85 + (bar - 1) * 36 end

-- One canonical template per bar suffix; bars 1..3 and dynamic bars 4..N all
-- share these templates via compact 2-key rules backed by per-suffix metatables.
local templates, templateMeta, templateOrder, legacy = {}, {}, {}, {}
local dynamic, dynamicCtx, dynamicOrder, dynamicCursor = {}, {}, {}, 1
NS.DataTextSlotSuffixes = { "", "Broker", "Currency", "MaxWidth", "Placement", "Weight", "Padding",
    "Background", "Alpha", "IconColor", "TextColorMode", "LabelColor", "ValueColor",
    "Scale", "Stat", "MenuLabel", "MenuSound", "Hidden", "LabelMode" }

local function MakeBarCtx(id)
    local p, barTitle = "bar" .. id, BAR_TITLE:format(id)
    return { id = id, prefix = p, reqs = {}, sec = p, secBlocks = p .. "Blocks", secLoad = p .. "Load",
        secStyle = p .. "Style", title = barTitle, titleBlocks = barTitle,
        titleLoad = LOAD_TITLE:format(id), titleStyle = STYLE_TITLE:format(id) }
end
local MICRO_VALUES = { [NS.DataTextSourceIndex.microMenu] = true }
local STAT_VALUES = { [NS.DataTextSourceIndex.secondaryStat] = true }
local SECTION_TITLES = { [""] = BAR_TITLE, Blocks = BAR_TITLE, Load = LOAD_TITLE, Style = STYLE_TITLE }
local function BindTemplate(suffix, rule, secKind, enableSuf, reqSuf, reqValues, isLegacy)
    rule.section, rule.sectionTitle = "bar12" .. secKind, SECTION_TITLES[secKind]:format(LEGACY_BARS)
    if enableSuf then rule.enableKey = "bar12" .. enableSuf end
    if reqSuf then rule.requiresChoice = { key = "bar12" .. reqSuf, values = reqValues } end
    templates[suffix], templateOrder[#templateOrder + 1] = rule, suffix
    if isLegacy then legacy[suffix] = true end
    local reqKey = reqSuf and (reqSuf .. (reqValues == MICRO_VALUES and ":m" or reqValues == STAT_VALUES and ":s" or ":o")) or nil
    templateMeta[suffix] = B.ContextMeta(rule, "_b", {
        section = "sec" .. secKind, sectionTitle = "title" .. secKind,
        enableFn = enableSuf and function(ctx) return ctx.prefix .. enableSuf end or nil,
        reqFn = reqSuf and function(ctx)
            local req = ctx.reqs[reqKey]
            if not req then
                req = { key = ctx.prefix .. reqSuf, values = reqValues }
                ctx.reqs[reqKey] = req
            end
            return req
        end or nil,
    })
end
local function RegisterSlotTemplates(prefix, slotProtos, first, last, fieldOrder, isLegacy)
    local Derive = B.Derive
    for slot = first, last do
        local slotBase = "Slot" .. slot
        for _, field in ipairs(fieldOrder) do
            local entry, suffix = slotProtos[field], slotBase .. field
            local rule = Derive(entry[1], prefix .. suffix)
            if entry[3] then rule.label = entry[3]:format(slot) end
            BindTemplate(suffix, rule, entry[2], isLegacy and entry[2] == "" and "Enabled" or nil,
                entry[4] and slotBase or nil, entry[4], isLegacy)
        end
    end
end
local function InitBarTemplates()
    local prefix = "bar" .. LEGACY_BARS
    local function AddBar(suffix, rule) BindTemplate(suffix, rule, "", suffix ~= "Enabled" and "Enabled" or nil, nil, nil, true) end
    local enabled = Bool(prefix .. "Enabled", "Show bar", false)
    enabled.hidden = true
    local nameRule = B.String(prefix .. "Name", "Bar name", BAR_TITLE:format(LEGACY_BARS), 64)
    nameRule.placeholder = "Leave empty for default name"
    AddBar("Name", nameRule)
    AddBar("Vertical", Bool(prefix .. "Vertical", "Vertical bar", false))
    AddBar("FullScreen", Bool(prefix .. "FullScreen", "Span the entire screen width or height", false))
    AddBar("Dock", Choice(prefix .. "Dock", "Snap to screen edge", 1, { "Free", "Top", "Bottom", "Left", "Right" }))
    AddBar("MinimapDock", Bool(prefix .. "MinimapDock", "Attach below the minimap", false))
    AddBar("MinimapDockGap", Number(prefix .. "MinimapDockGap", "Gap below the minimap", 0, 0, 80))
    AddBar("Enabled", enabled)
    AddBar("Width", Number(prefix .. "Width", "Width", 390, 180, 900, 5))
    AddBar("Height", Number(prefix .. "Height", "Height", 26, 18, 100))
    AddBar("Layout", Choice(prefix .. "Layout", "Slot sizing", 1, { "Fixed width", "Fit text" }))
    AddBar("Visibility", Choice(prefix .. "Visibility", "Visibility", 1, { "Always", "Out of combat", "In combat", "Mouseover" }))
    AddBar("Layer", B.Tooltip(Number(prefix .. "Layer", "MSUF layer", -1, -1, 30), "Auto or 1-30."))
    AddBar("Point", Choice(prefix .. "Point", "Anchor on screen", 8, NS.AnchorLabels))
    AddBar("X", Number(prefix .. "X", "Horizontal position", 0, -4000, 4000))
    AddBar("Y", Number(prefix .. "Y", "Vertical position", LegacyY(LEGACY_BARS), -3000, 3000))
    local slotProtos = {
        [""] = { Choice("", "", 1, NS.DataTextSources), "", NS.Text("Place %d") },
        Broker = { B.String("", "", "", 100), "Blocks", NS.Text("Place %d broker name") },
        Currency = { Number("", "", 0, 0, 100000), "Blocks", NS.Text("Place %d currency ID") },
        MaxWidth = { Number("", "", 180, 40, 600), "Blocks", NS.Text("Place %d maximum broker width") },
        Placement = { Choice("", "", 1, { "Flow", "Exact center", "Fill remaining space" }), "Blocks", NS.Text("Place %d position") },
        Weight = { B.Tooltip(Number("", "", 100, 25, 400, 5), "Changes this place's share of the bar in the Fixed width layout."),
            "Blocks", NS.Text("Place %d relative width") },
        Padding = { B.Tooltip(Number("", "", -1, -1, 30), "-1 = Auto."), "Blocks", NS.Text("Place %d space around text") },
        Background = { Color("", "", "101010"), "Blocks", NS.Text("Place %d background") },
        Alpha = { Number("", "", 0, 0, 100), "Blocks", NS.Text("Place %d background opacity (%%)") },
        IconColor = { Color("", "", "ffffff"), "Blocks", NS.Text("Place %d icon color") },
        TextColorMode = { Choice("", "", 1, NS.DataTextPlaceColorLabels), "Blocks", NS.Text("Place %d text color") },
        LabelColor = { Color("", "", initial.label), "Blocks", NS.Text("Place %d label color") },
        ValueColor = { Color("", "", initial.value), "Blocks", NS.Text("Place %d value color") },
        Scale = { Number("", "", 100, 50, 200, 5), "Blocks", NS.Text("Place %d scale") },
        MenuLabel = { B.String("", "Button label", "", 64), "Blocks", nil, MICRO_VALUES },
        MenuSound = { Bool("", "Sound effects", true), "Blocks", nil, MICRO_VALUES },
        Stat = { Choice("", "", NS.DataTextStat.CRIT, NS.DataTextStatLabels), "Blocks", NS.Text("Place %d stat"), STAT_VALUES },
        Hidden = { Bool("", "", false), "Blocks", NS.Text("Hide place %d") },
        LabelMode = { Choice("", "", 1, { "Bar default", "Show", "Hide" }), "Blocks", NS.Text("Place %d data name") },
    }
    slotProtos.Hidden[1].hidden = true -- the place cell's check is its control; no search row (16-bar search budget)
    RegisterSlotTemplates(prefix, slotProtos, 1, 6, NS.DataTextSlotSuffixes, true)
    for _, cond in ipairs(NS.DataTextLoadConditions) do
        BindTemplate("LoadCond" .. cond[1], Bool(prefix .. "LoadCond" .. cond[1], cond[2], false), "Load", "Enabled", nil, nil, true)
    end
    local switch = Bool(prefix .. "StyleOverride", "Own style", false)
    switch.hidden = true
    BindTemplate("StyleOverride", switch, "Style", "Enabled", nil, nil, true)
    for _, group in ipairs({ barStyle, textStyle }) do
        for _, rule in ipairs(group) do
            local ownKey = NS.DataTextBarStyleKey(LEGACY_BARS, rule.key)
            local enableKey = rule.enableKey and NS.DataTextBarStyleKey(LEGACY_BARS, rule.enableKey) or switch.key
            local reqSuf = rule.requiresChoice and NS.DataTextBarStyleKey(LEGACY_BARS, rule.requiresChoice.key):match("^bar12(.+)$") or nil
            BindTemplate(ownKey:match("^bar12(.+)$"), B.Derive(rule, ownKey), "Style", enableKey:match("^bar12(.+)$"),
                reqSuf, rule.requiresChoice and rule.requiresChoice.values or nil, true)
        end
    end
    RegisterSlotTemplates(prefix, slotProtos, 7, NS.DataTextSlotLimit, NS.DataTextSlotSuffixes, false)
end
InitBarTemplates()

local function MakeBarRule(ctx, suffix, default)
    local rule = { key = ctx.prefix .. suffix, _b = ctx }
    if default ~= nil and default ~= templates[suffix].default then rule.default = default end
    return setmetatable(rule, templateMeta[suffix])
end
local function RegisterPhysicalBars()
    local defaults = { { 3, 4, 5 }, { 5, 8, 9 }, { 3, 7, 10 } }
    local foreverBar1 = NS.Client.isForever and { Width = 340, Height = 28, Layout = 2, Point = 9, X = -20, Y = 20 } or nil
    local function PhysicalDefault(bar, suffix)
        if suffix == "Enabled" then return bar == 1 end
        if suffix == "Name" then return BAR_TITLE:format(bar) end
        if bar == 1 and foreverBar1 and foreverBar1[suffix] ~= nil then return foreverBar1[suffix] end
        if suffix == "Y" then return LegacyY(bar) end
        local slot = suffix:match("^Slot([1-6])$")
        if slot then return defaults[bar] and defaults[bar][tonumber(slot)] or 1 end
    end
    for bar = 1, PHYSICAL_BARS do
        local ctx = MakeBarCtx(bar)
        for _, suffix in ipairs(templateOrder) do
            if legacy[suffix] then
                local rule = MakeBarRule(ctx, suffix, PhysicalDefault(bar, suffix))
                B.Add("dataTexts", rule, rule.section, rule.sectionTitle)
            end
        end
    end
end
RegisterPhysicalBars()

local spec = NS.SuiteCatalog.dataTexts
B.Add("dataTexts", B.String("barIds", "Configured bar IDs", "", 2048)).hidden = true
local function ValidID(value)
    local id = tonumber(value)
    return id and id >= 1 and id <= 1000000 and id == math.floor(id) and id or nil
end
-- The default a bar built on demand gets, read without building its rule.
local function LazyDefault(id, suffix)
    if suffix == "Name" then return BAR_TITLE:format(id) end
    if suffix == "Y" and id <= LEGACY_BARS then return LegacyY(id) end
    return templates[suffix].default
end
local function DynamicRule(id, suffix)
    local rules = dynamic[id]
    local ctx = dynamicCtx[id]
    if not rules then
        local retired = dynamicOrder[dynamicCursor]
        if retired then
            dynamic[retired], dynamicCtx[retired] = nil, nil
        end
        dynamicOrder[dynamicCursor], dynamicCursor = id, dynamicCursor % NS.DataTextBarLimit + 1
        rules, ctx = {}, MakeBarCtx(id)
        dynamic[id], dynamicCtx[id] = rules, ctx
    end
    local key = ctx.prefix .. suffix
    local rule = rules[key]
    if not rule then
        rule = MakeBarRule(ctx, suffix, LazyDefault(id, suffix))
        rules[key] = rule
    end
    return rule
end
setmetatable(spec.rules, { __index = function(_, key)
    if type(key) ~= "string" then return end
    local raw, suffix = key:match("^bar(%d+)(.+)$")
    local id = ValidID(raw)
    if id and tostring(id) == raw and templates[suffix] then return DynamicRule(id, suffix) end
end })
-- The rules of the legacy bars 4 to 12 in menu order, built for tools that list
-- every registered setting (tools/suite_inventory_catalog.lua).
spec.legacyControls = function()
    local out = {}
    for id = PHYSICAL_BARS + 1, LEGACY_BARS do
        for _, suffix in ipairs(templateOrder) do
            if legacy[suffix] then out[#out + 1] = DynamicRule(id, suffix) end
        end
    end
    return out
end
local legacyKeyBar, legacyKeyDefault
local function AddBarID(ids, seen, raw)
    local id = ValidID(raw)
    if id and not seen[id] and #ids < NS.DataTextBarLimit then
        seen[id] = true
        ids[#ids + 1] = id
    end
end
function NS.DataTextBarIDs(config)
    local ids, seen, barIds = {}, {}, config.barIds
    if type(barIds) == "string" and barIds ~= "" then
        for raw in barIds:gmatch("%d+") do AddBarID(ids, seen, raw) end
    else
        for id = 1, PHYSICAL_BARS do AddBarID(ids, seen, id) end
        if not legacyKeyBar then
            legacyKeyBar, legacyKeyDefault = {}, {}
            for id = PHYSICAL_BARS + 1, LEGACY_BARS do
                local prefix = "bar" .. id
                for suffix in pairs(templates) do
                    local key = prefix .. suffix
                    legacyKeyBar[key], legacyKeyDefault[key] = id, LazyDefault(id, suffix)
                end
            end
        end
        for key, value in pairs(config) do
            local legId = legacyKeyBar[key]
            if legId and not seen[legId] and value ~= legacyKeyDefault[key] then AddBarID(ids, seen, legId) end
        end
    end
    for key, value in pairs(config) do
        if value == true and type(key) == "string" and key:byte(1) == 98 and key:byte(-1) == 100 then
            AddBarID(ids, seen, key:match("^bar(%d+)Enabled$"))
        end
    end
    table.sort(ids)
    return ids
end
local controlMaps = setmetatable({}, { __mode = "k" })
local function ControlMap(config, force)
    local record = controlMaps[config]
    if record and not force and record.signature == config.barIds then return record end
    record = { signature = config.barIds, present = {}, enabled = {} }
    for _, id in ipairs(NS.DataTextBarIDs(config)) do record.present[id] = true end
    for key, value in pairs(config) do
        local raw = type(key) == "string" and key:match("^bar(%d+)Enabled$")
        if raw then record.enabled[tonumber(raw)] = value end
    end
    controlMaps[config] = record
    return record
end
spec.controlAvailable = function(rule, config)
    local id = tonumber(rule.key:match("^bar(%d+)"))
    if not id then return true end
    -- The editor shell asks without a profile: the active one.
    config = config or NS.Suite.Config("dataTexts")
    if type(config) ~= "table" then return true end
    local record = ControlMap(config)
    if record.enabled[id] ~= config["bar" .. id .. "Enabled"] then record = ControlMap(config, true) end
    if (config.barIds == nil or config.barIds == "") and id > PHYSICAL_BARS and id <= LEGACY_BARS then
        -- Legacy customizations can create a retained bar without an ID list.
        -- These templates are bounded and require no list allocation.
        local prefix = "bar" .. id
        for suffix in pairs(templates) do
            local value = config[prefix .. suffix]
            if value ~= nil and value ~= LazyDefault(id, suffix) then return true end
        end
        return false
    end
    return record.present[id] == true
end
spec.getControls = function(config, checkpoint)
    local out = {}
    local present = ControlMap(config, true).present
    for _, rule in ipairs(spec.controls) do
        if checkpoint then checkpoint() end
        if not rule.key:match("^bar%d+") then out[#out + 1] = rule end
    end
    local ids = {}
    for id in pairs(present) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local prefix = "bar" .. id
        for _, suffix in ipairs(templateOrder) do
            if checkpoint then checkpoint() end
            -- The ID and template are already known here. Keep physical rules
            -- authoritative and materialize other slots through their owner.
            local rule = rawget(spec.rules, prefix .. suffix) or DynamicRule(id, suffix)
            out[#out + 1] = rule
        end
    end
    return out
end
function NS.DataTextBarControls(config, bar)
    local out = {}
    if not ValidID(bar) or not ControlMap(config).present[bar] then return out end
    for _, suffix in ipairs(templateOrder) do out[#out + 1] = spec.rules["bar" .. bar .. suffix] end
    return out
end
function NS.DataTextNextBarID(config)
    local ids = NS.DataTextBarIDs(config)
    if #ids >= NS.DataTextBarLimit then return end
    local seen = {}
    for _, id in ipairs(ids) do
        seen[id] = true
    end
    for id = 1, #ids + 1 do if not seen[id] then return id end end
end
local CENTER_POINT = 5 -- Index of CENTER in NS.AnchorPoints.
function NS.DataTextFreePositionValues(prefix)
    return { [prefix .. "Dock"] = NS.DataTextDock.FREE,
        [prefix .. "Point"] = CENTER_POINT, [prefix .. "X"] = 0, [prefix .. "Y"] = 0 }
end

function NS.DataTextBarCreationValues(config, id, presetID)
    local ids = NS.DataTextBarIDs(config)
    ids[#ids + 1] = id
    table.sort(ids)
    local prefix = "bar" .. id
    local values = NS.DataTextFreePositionValues(prefix)
    values.barIds = table.concat(ids, ",")
    for suffix in pairs(templates) do
        local key = prefix .. suffix
        if values[key] == nil then values[key] = spec.rules[key].default end
    end
    values[prefix .. "Enabled"] = true
    if presetID then
        local preset = NS.DataTextPresetValues(presetID, id, config)
        if not preset then return nil end
        for key, value in pairs(preset) do values[key] = value end
    end
    return values
end
function NS.DataTextBarRemovalValues(config, id)
    local ids = {}
    for _, current in ipairs(NS.DataTextBarIDs(config)) do if current ~= id then ids[#ids + 1] = current end end
    return { barIds = #ids > 0 and table.concat(ids, ",") or "0", ["bar" .. id .. "Enabled"] = false }
end
spec.prepareConfig = function(config)
    local check = NS.Suite.CheckProfileValue
    local function Repaired(rule, value)
        local checked = check(rule, value)
        if checked ~= nil then
            return checked
        end
        return rule.default
    end
    -- Registered rules stay legacy-only; lazy rules never seed another profile.
    -- A bar the profile shows gets its lazy rules: a legacy bar its former
    -- settings and a newer bar every setting, with invalid values repaired,
    -- and the further places it stores. Other bars keep their stored values
    -- unread until they are shown again.
    for _, id in ipairs(NS.DataTextBarIDs(config)) do
        for _, suffix in ipairs(templateOrder) do
            local key = "bar" .. id .. suffix
            local value = config[key]
            if not rawget(spec.rules, key) and (id > LEGACY_BARS or legacy[suffix] or value ~= nil) then
                config[key] = Repaired(spec.rules[key], value)
            end
        end
    end
end

-- A per-bar starting point based on the three-source antique footer. The
-- resulting ordinary settings remain editable, and other bars are untouched.
function NS.DataTextAntiqueFooterValues(bar, config)
    local prefix, values = "bar" .. bar, { enabled = true }
    values[prefix .. "Enabled"] = true
    values[prefix .. "Width"] = 380
    values[prefix .. "Height"] = 36
    values[prefix .. "Layout"] = 1
    values[prefix .. "StyleOverride"] = true
    for slot = 1, NS.DataTextSlotLimit do values[prefix .. "Slot" .. slot] = ({ 3, 4, 5 })[slot] or 1 end
    local ornate = {
        backgroundEnabled = true, backgroundTexture = "", backgroundOpacity = 100,
        backgroundGradient = true, backgroundColor = "06101c", backgroundFadeColor = "153247",
        borderEnabled = true, borderSize = 1, borderColor = "3c5260",
        accentEnabled = true, accentPosition = 2, accentColor = "c49a55",
        separatorEnabled = true, separatorSize = 1, separatorColor = "715a3b",
        padding = 5, gap = 0, bagBadge = true, bagBadgeSize = 38,
        customColors = true, fontSize = 11, textAlign = 2, showLabels = true,
        labelColon = false, clockLabel = false, bagsPercent = true,
        labelColor = "d6aa69", valueColor = "d6aa69", warningColor = "ff8b74",
    }
    for _, key in ipairs(NS.DataTextStyleKeys) do
        local value = ornate[key]
        -- Shared class colors would override the preset's own palette.
        if value == nil then value = not NS.DataTextClassColors[key] and config[key] end
        values[NS.DataTextBarStyleKey(bar, key)] = value
    end
    return values
end

local information = { "microMenu", "progress" }
if not NS.Client.isForever then information[#information + 1] = "specLoot" end
for _, key in ipairs({ "durability", "clock", "professions", "gold", "fps", "latency", "travel" }) do
    information[#information + 1] = key
end
local modernStyle = { Look = 5, BackgroundEnabled = true, BackgroundTexture = "", BackgroundGradient = false,
    BackgroundOpacity = 92, BorderEnabled = false, AccentEnabled = false, SeparatorEnabled = false,
    BagBadge = false, ShowLabels = false, SourceIcons = true, FpsAccent = true,
    FontSize = 12, Padding = 6, Gap = 0, TextAlign = 2 }
NS.DataTextPresets = {
    { id = "empty", title = "Empty bar", description = "Start with an empty bar and choose your own data.", sources = {} },
    { id = "infoTop", title = "Top information bar", description = "Everyday information across the top of your screen.",
        sources = information },
    { id = "infoBottom", title = "Bottom information bar", description = "Everyday information across the bottom of your screen.",
        sources = information },
    { id = "minimap", title = "Minimap companion",
        description = "A compact clock, FPS and latency bar attached below the Suite minimap.",
        sources = { "clock", "fps", "latency" } },
    { id = "microMenu", title = "Micro menu button",
        description = "Quick access to the native game menus.", sources = { "microMenu" }, style = modernStyle },
    { id = "antique", title = "Antique footer", description = "Bags, durability and clock with the antique bag medallion.",
        sources = { "bags", "durability", "clock" } },
    { id = "modern", title = "Modern data bar",
        description = "A slim top bar with progress, a centered clock and essential information.",
        sources = { "microMenu", "progressBar", "durability", "clock", "professions", "gold", "fps", "latency", "location" },
        style = modernStyle,
    },
}
local presetsByID = {}
for _, preset in ipairs(NS.DataTextPresets) do presetsByID[preset.id] = preset end
function NS.DataTextPresetSources(id)
    local preset = presetsByID[id]
    return preset and preset.sources
end

local function SlotValues(config, bar, from, to, values)
    local prefix = "bar" .. bar .. "Slot"
    for _, suffix in ipairs(NS.DataTextSlotSuffixes) do
        local key = prefix .. to .. suffix
        local value = from and config[prefix .. from .. suffix]
        if value == nil then value = spec.rules[key].default end
        values[key] = value
    end
end
local function ValidSlot(slot)
    return type(slot) == "number" and slot >= 1 and slot <= NS.DataTextSlotLimit and slot == math.floor(slot)
end
function NS.DataTextMoveSlotValues(config, bar, from, to)
    if not ValidID(bar) or not ValidSlot(from) or not ValidSlot(to) then return nil end
    local values, step = {}, from < to and 1 or -1
    SlotValues(config, bar, from, to, values)
    for slot = from, to - step, step do SlotValues(config, bar, slot + step, slot, values) end
    return values
end
function NS.DataTextRemoveSlotValues(config, bar, slot)
    if not ValidID(bar) or not ValidSlot(slot) then return nil end
    local values = {}
    for current = slot, NS.DataTextSlotLimit - 1 do SlotValues(config, bar, current + 1, current, values) end
    SlotValues({}, bar, nil, NS.DataTextSlotLimit, values)
    return values
end
function NS.DataTextDuplicateBarValues(config, source, target)
    if not ValidID(source) or not ValidID(target) or source == target then return nil end
    for _, id in ipairs(NS.DataTextBarIDs(config)) do if id == target then return nil end end
    local values = NS.DataTextBarCreationValues(config, target)
    for _, suffix in ipairs(templateOrder) do
        local value = config["bar" .. source .. suffix]
        if value ~= nil then values["bar" .. target .. suffix] = value end
    end
    local nameKey = "bar" .. target .. "Name"
    local name = NS.Text("Copy of %s"):format(NS.DataTextBarName(config, source))
    local limit = spec.rules[nameKey].maxLength
    if #name > limit then
        local edge = limit + 1
        while edge > 1 and name:byte(edge) >= 128 and name:byte(edge) < 192 do edge = edge - 1 end
        name = name:sub(1, edge - 1)
    end
    values[nameKey] = name
    values["bar" .. target .. "Enabled"] = true
    return values
end

-- Presets are ordinary reversible settings. Every slot field is reset so a
-- previous broker, center position or scale cannot leak into the new layout.
function NS.DataTextPresetValues(id, bar, config)
    local preset = presetsByID[id]
    if not preset or not ValidID(bar) then return nil end
    local prefix, values = "bar" .. bar, { enabled = true }
    for slot = 1, NS.DataTextSlotLimit do
        SlotValues({}, bar, nil, slot, values)
        values[prefix .. "Slot" .. slot] = NS.DataTextSourceIndex.none
    end
    for slot, key in ipairs(preset.sources) do values[prefix .. "Slot" .. slot] = NS.DataTextSourceIndex[key] end
    values[prefix .. "Name"] = id == "microMenu" and NS.Text("Menu bar") or NS.Text(preset.title)
    values[prefix .. "Enabled"], values[prefix .. "Vertical"] = true, false
    values[prefix .. "FullScreen"], values[prefix .. "Dock"] = false, NS.DataTextDock.FREE
    values[prefix .. "MinimapDock"] = false
    values[prefix .. "Width"], values[prefix .. "Height"] = 390, 28
    values[prefix .. "Layout"], values[prefix .. "StyleOverride"] = NS.DataTextLayout.EQUAL, false
    if id == "infoTop" or id == "infoBottom" or id == "modern" then
        values[prefix .. "FullScreen"], values[prefix .. "Width"] = true, 900
        values[prefix .. "Dock"] = id == "infoBottom" and NS.DataTextDock.BOTTOM or NS.DataTextDock.TOP
        for slot, key in ipairs(preset.sources) do
            if key == "clock" then values[prefix .. "Slot" .. slot .. "Placement"] = NS.DataTextPlacement.CENTER end
        end
    elseif id == "minimap" then
        -- Attached below the Suite minimap and as wide as it (within the bar's
        -- range); the free position below stands in while the map is off.
        local map = NS.Suite.Config("minimap")
        local size = map and tonumber(map.size)
        local width = spec.rules[prefix .. "Width"]
        local low, high = width and width.min or 180, width and width.max or 900
        values[prefix .. "Width"] = size and math.max(low, math.min(high, size)) or 240
        values[prefix .. "Point"], values[prefix .. "X"], values[prefix .. "Y"] = 3, -20, -220
        values[prefix .. "MinimapDock"], values[prefix .. "MinimapDockGap"] = true, 2
    elseif id == "microMenu" then
        values[prefix .. "Width"] = 180
    elseif id == "antique" then
        for key, value in pairs(NS.DataTextAntiqueFooterValues(bar, config)) do values[key] = value end
    end
    if preset.style then
        values[prefix .. "Height"], values[prefix .. "StyleOverride"] = 26, true
        for key, value in pairs(preset.style) do values[prefix .. key] = value end
    end
    local free, previousDock = NS.DataTextDock.FREE, config[prefix .. "Dock"]
    if previousDock and previousDock ~= free and values[prefix .. "Dock"] == free and not values[prefix .. "Point"] then
        for key, value in pairs(NS.DataTextFreePositionValues(prefix)) do values[key] = value end
    end
    return values
end

-- Resolve on settings or profile changes. Timed updates reuse each bar's style. A nil bar selects the shared style.
function NS.DataTextEffectiveStyle(config, bar)
    local prefix = bar and config["bar" .. bar .. "StyleOverride"] and "bar" .. bar or nil
    local function Value(key) return config[prefix and NS.DataTextBarStyleKey(bar, key) or key] end
    local palette = NS.DataTextLooks[Value("look")] or NS.DataTextLooks[initialLook]
    local custom = Value("customColors") == true
    local function ColorValue(key) return custom and Value(key .. "Color") or palette[key] end
    return {
        backgroundEnabled = Value("backgroundEnabled"), backgroundTexture = Value("backgroundTexture"),
        backgroundOpacity = Value("backgroundOpacity"), backgroundColor = ColorValue("background"),
        backgroundGradient = Value("backgroundGradient"), backgroundFadeColor = Value("backgroundFadeColor"),
        surfaceDirection = Value("surfaceDirection"), surfaceGradient = Value("surfaceGradient"),
        borderEnabled = Value("borderEnabled"), borderSize = Value("borderSize"), borderColor = ColorValue("border"),
        accentEnabled = Value("accentEnabled"), accentPosition = Value("accentPosition"),
        accentColor = ColorValue("accent"),
        separatorEnabled = Value("separatorEnabled"), separatorSize = Value("separatorSize"),
        separatorLength = Value("separatorLength"),
        separatorColor = ColorValue("separator"), padding = Value("padding"), gap = Value("gap"),
        bagBadge = Value("bagBadge"), bagBadgeSize = Value("bagBadgeSize"),
        font = Value("font"), fontSize = Value("fontSize"), textOutline = Value("textOutline"),
        fontRendering = Value("fontRendering"), fontShadow = Value("fontShadow"),
        fontShadowOpacity = Value("fontShadowOpacity"), fontShadowDistance = Value("fontShadowDistance"),
        textAlign = Value("textAlign"), showLabels = Value("showLabels"),
        sourceIcons = Value("sourceIcons"), fpsAccent = Value("fpsAccent"),
        labelColon = Value("labelColon"), clockLabel = Value("clockLabel"), bagsPercent = Value("bagsPercent"),
        labelColor = ColorValue("label"), valueColor = ColorValue("value"), warningColor = ColorValue("warning"),
        valueClassColor = Value("valueClassColor"), backgroundClassColor = Value("backgroundClassColor"),
        borderClassColor = Value("borderClassColor"), accentClassColor = Value("accentClassColor"),
        separatorClassColor = Value("separatorClassColor"),
        performanceLabels = Value("performanceLabels"), colorMemoryUnit = Value("colorMemoryUnit"),
        memoryUnitColor = Value("memoryUnitColor"),
    }
end

if NS.Client.isForever then
    B.Section("dataTexts", "supplies", "Supplies", {
        Bool("suppliesLearn", "Remember carried reagents", true),
        B.Tooltip(Number("ammoWarning", "Ammunition warns below", 0, 0, 5000), "0 = off."),
        B.String("suppliesItems", "Additional supply item IDs", "", 400),
    })
end
if NS.Client.isForever then NS.SuiteCatalog.dataTexts.rules.suppliesItems.hidden = true end
