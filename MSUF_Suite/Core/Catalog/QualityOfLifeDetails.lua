local _, NS = ...
local Tooltips = NS.CatalogBuild.ForAddon("MSUF_Suite_Tooltips")
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local Number, Bool, Choice = B.Number, B.Bool, B.Choice

B.Add("waypoints", Bool("chatLinks", "Make /way coordinates clickable in chat"),
    "waypoint_command", "Waypoint command")
B.Add("dailyComfort", B.Tooltip(Bool("rememberMapView", "Mark the last world map view"),
    "When you reopen the map in the same zone, a brief outline shows the area you last zoomed in on."), "daily_cvars", "Map, screen and sound")
B.Section("dailyComfort", "daily_moments", "Screenshots and logout", {
    Bool("screenshotLevel", "Take a screenshot on level-up"),
    Bool("screenshotAchievement", "Take a screenshot on earning an achievement"),
    Bool("screenshotBoss", "Take a screenshot on defeating a boss"),
    Number("screenshotDelay", "Screenshot delay (seconds)", .75, .1, 5, .05),
})
if NS.Client.isForever then
    B.Add("dailyComfort", Bool("restedLogout", "Warn when logging out outside a rest area"),
        "daily_moments", "Screenshots and logout")
end
B.SurfaceGradient("lootToastFilter", "filtered_loot", "Filtered Loot Notice")
B.Section("lootToastFilter", "filtered_loot", "Filtered Loot Notice", {
    B.Tooltip(B.String("itemGoals", "Loot goals by item ID and amount", "", 800),
        "Item ID:amount pairs separated by commas, for example 4304:20."),
    Bool("goalSound", "Play a sound when a loot goal is reached", true),
    Number("displaySeconds", "Display time (seconds)", 5, 2, 20),
    Number("fadeIn", "Fade in (seconds)", 0, 0, 2, .05),
    Number("fadeOut", "Fade out (seconds)", 0, 0, 2, .05),
})

-- The threat meter (threatMeter) retired 2026-12-18 by owner order: the Damage Meter's threat windows (WoW Forever)
-- list the same threat, also on bosses, and carry its pull warning sound. Saved threatMeter settings stay untouched.
B.Module("flightTimer", {
    title = "Flight Route Timer (Forever)", description = "Learn flight-master route times, show the route and request landing at the next stop.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if not NS.Client.isForever then return false, "Flight Route Timer is available in WoW Forever" end
        return true
    end,
    editElement = "flight",
})
-- displayStyle: the card it always was (route, stops, time, status and the
-- landing button) a slim Timer bar or a complete travel preset.
-- The two travel layouts share the native timed bar without taking the XP slot.
-- The menu swatches and both painters share the same defaults. Empty colors
-- and Auto sliders follow the selected layout without writing into the profile.
local CARD = { panel = "090b0f", panelAlpha = 92, text = "ffffff", time = "ffffff", muted = "ffffff" }
local BARS = {
    { panel = "0b0e12", panelAlpha = 82, track = "000000", trackAlpha = 55,
        text = "ffffff", time = "ffffff", spark = "d6efff" },
    { panel = "14181b", panelAlpha = 94, track = "20272a", trackAlpha = 98, sheen = .07,
        text = "f1e3c4", time = "d8b66a", spark = "ffe6a8", border = "9f8960", trim = "d8b66a" },
}
local TRAVEL = {
    [3] = { panel = "21170f", panelAlpha = 94, track = "4c3a28", trackAlpha = 100, fill = "cf9d49",
        text = "fff0cf", time = "ffcf75", spark = "fff1bc", border = "946e39", trim = "dcb873", muted = "d4c2a2" },
    [4] = { panel = "0b0b0b", panelAlpha = 96, track = "303d42", trackAlpha = 100, fill = "418cc1",
        text = "fff0cb", time = "ffcd66", spark = "ffdc82", border = "a4773c", trim = "e9c78c", muted = "c1cfd1" },
}
function NS.FlightTimerLook(c)
    if c.displayStyle == 2 then return BARS[c.barLook] or BARS[2] end
    return TRAVEL[c.displayStyle] or CARD
end
function NS.FlightTimerAuto(c, key)
    local look = NS.FlightTimerLook(c)
    if key == "backgroundOpacity" then return look.panelAlpha end
    if key == "trackOpacity" then return look.trackAlpha or BARS[2].trackAlpha end
    if key == "borderSize" then return look.border and 1 or 0 end
    if key == "timerFontSize" then return math.floor(c.fontSize * (look.fill and 1.65 or c.displayStyle == 2 and 1 or 1.5)) end
end
local function FlightColor(key, label, role)
    return B.Color(key, label, "", function()
        local look = NS.FlightTimerLook(NS.Suite.Config("flightTimer"))
        return NS.RGB(look[role] or BARS[2][role] or "ffffff")
    end)
end
B.SurfaceGradient("flightTimer", "flight_route", "Flight Route Timer")
B.Section("flightTimer", "flight_route", "Flight Route Timer", {
    Bool("hideDisplay", "Hide the flight timer"),
    Choice("displayStyle", "Layout", 1, { "Card", "Timer bar", "Modern RPG", "Blizzard Classic" }),
    Bool("showStops", "Show intermediate flight stops", true),
    Choice("arrivalClock", "Arrival time in route preview", 1, { "Off", "Local time", "Realm time" }),
    Bool("routePreview", "Flight route preview in the taxi tooltip", true), Bool("classColor", "Use class color"),
    Number("width", "Width", 340, 180, 700), Number("fontSize", "Font size", 12, 8, 24),
    B.Font("font", "Font"),
    Number("timerFontSize", "Timer font size", 0, 0, 40),
    FlightColor("textColor", "Destination color", "text"),
    FlightColor("timerColor", "Timer color", "time"),
    FlightColor("secondaryTextColor", "Secondary text color", "muted"),
    Number("backgroundOpacity", "Background opacity (%)", -1, -1, 100),
    B.Texture("backgroundTexture", "Background texture"),
    FlightColor("backgroundColor", "Background color", "panel"),
    Number("borderSize", "Border size", -1, -1, 2),
    Number("borderOpacity", "Border opacity (%)", 86, 0, 100),
    FlightColor("borderColor", "Border color", "border"),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000), Number("y", "Vertical position", 180, -3000, 3000),
})

NS.AddQoLTextStyle("flightTimer", "flight_route", "Flight Route Timer")
-- The Timer bar's own look, and whether it takes the MSUF experience bar's
-- place while the player flies (replaceXPBar; ExperienceBarSlot.lua lends it).
-- barLook: Modern, the slim frameless bar, or MSUF Forever, matching the
-- Forever skin. Choosing one here writes its
-- fill color (the menu's look presets).
-- The bar follows the Suite-wide Skinning look (extra, as the buff reminders
-- and cooldown manager do; the shared palettes are NS.DataTextLooks): MSUF
-- Forever draws the MSUF Forever bar, every other look the Modern bar filled
-- in that look's accent, Class Style in the class color again at each login
-- (Looks.RefreshConfig). A style chosen here holds until the Skinning look
-- changes again; a look's fill writes a color, which ends Class Style.
NS.FlightBarLooks = { [1] = { barColor = "4a98f5" }, [2] = { barColor = "d8b66a" } }
NS.SuiteCatalog.flightTimer.look = {
    key = "barLook", presets = NS.FlightBarLooks,
    extra = function(values, lookIndex)
        values.barLook = lookIndex == NS.SuiteLooks.indexes.foreverGlass and 2 or 1
        values.barColor = NS.DataTextLooks[lookIndex].accent
    end,
}
B.Section("flightTimer", "flight_bar", "Timer bar", {
    Choice("barLook", "Style", 2, { "Modern", "MSUF Forever" }),
    Number("barHeight", "Bar height", 4, 2, 16),
    B.Color("barColor", "Bar color", NS.FlightBarLooks[2].barColor),
    FlightColor("journeyBarColor", "Travel bar color", "fill"),
    B.Texture("barTexture", "Bar texture"),
    Number("barOpacity", "Bar opacity (%)", 100, 0, 100),
    Number("trackOpacity", "Track opacity (%)", -1, -1, 100),
    B.Texture("trackTexture", "Track texture"),
    FlightColor("trackColor", "Track color", "track"),
    Bool("barSpark", "Show a spark", true),
    FlightColor("sparkColor", "Spark color", "spark"),
    Bool("replaceXPBar", "Replace the experience bar while flying", true),
})
do
    local rules = NS.SuiteCatalog.flightTimer.rules
    local card, bar = { key = "displayStyle", values = { [1] = true } }, { key = "displayStyle", values = { [2] = true } }
    card.values[3], card.values[4] = true, true
    rules.showStops.requiresChoice, rules.secondaryTextColor.requiresChoice = card, card
    rules.textColor.disabledBy, rules.timerColor.disabledBy = "classColor", "classColor"
    rules.journeyBarColor.requiresChoice = { key = "displayStyle", values = { [3] = true, [4] = true } }
    rules.sparkColor.enableKey = "barSpark"
    local progress = { key = "displayStyle", values = { [2] = true, [3] = true, [4] = true } }
    for _, key in ipairs({ "barHeight", "barTexture", "barOpacity", "trackOpacity", "trackTexture", "trackColor", "barSpark", "sparkColor" }) do
        rules[key].requiresChoice = progress
    end
    for _, key in ipairs({ "barLook", "barColor", "replaceXPBar" }) do
        rules[key].requiresChoice = bar
    end
end

-- The Forever nameplate controller supplies the native soft-interact anchor.
B.Module("glimmer", {
    title = "Glimmer (Forever)",
    prepareConfig = function(config)
        -- Portable per-client stamp: Retail normalization must not consume it.
        if NS.Client.isForever and config.foreverDefaultApplied ~= true then
            config.enabled, config.foreverDefaultApplied = true, true
        end
    end,
    description = "Highlight the nearby herb, ore or quest object selected by the game's interact target.",
    optIn = true, defaultEnabled = NS.Client.isForever == true, page = "suite_qualityOfLife",
    available = function()
        if not NS.Client.isForever then return false, "Glimmer is available only in WoW Forever" end
        -- These APIs belong to Forever's loaded native nameplate controller.
        return true
    end,
    -- Keep SoftTargetInteract declared so recovery records from older versions can be restored.
    cvars = { SoftTargetInteract = true, SoftTargetNameplateInteract = true,
        SoftTargetIconGameObject = true, SoftTargetInteractRange = true, SoftTargetInteractOnlyInRange = true,
        SoftTargetInteractArc = true, outlineModeShowLootEffectWhenDisabled = true },
})
B.Add("glimmer", Bool("foreverDefaultApplied", "Enable module", false)).hidden = true
B.Section("glimmer", "glimmer_objects", "Glimmer objects", {
    Bool("questSparkle", "Quest item sparkle", true),
    Bool("ore", "Ore", true), Bool("herb", "Herbs", true), Bool("quest", "Quest objects", true),
    Bool("skinning", "Skinnable corpses", true),
    Bool("other", "Other interactable objects", false),
    Bool("hideInstances", "Hide in instances", true),
    Number("range", "Interact target range", 15, 5, 20),
})
B.Section("glimmer", "glimmer_appearance", "Glimmer appearance", {
    Choice("style", "Effect", 3, { "Glow", "Ring", "Sparkles", "Beam", "Brackets" }),
    B.Color("color", "Effect color", "ffd166"),
    Number("size", "Effect size", 80, 24, 200, 4),
    Number("opacity", "Effect opacity (%)", 85, 10, 100, 5),
    Number("offsetY", "Effect Y", -20, -120, 120, 2),
    Bool("pulse", "Pulse effect", true),
})

local function RetailExtras()
    if not NS.Client.modernEquipment then return false, "This feature is available only in Retail" end
    return true
end
B.Module("characterExtras", {
    title = "Character sheet additions",
    description = "A summary with gem sockets, durability and PvP item level, plus item levels on equipment choices.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = RetailExtras,
})
B.Section("characterExtras", "character_extras", "Summary beside the character sheet", {
    Bool("summaryPanel", "Show the summary beside the character sheet", true),
    Bool("summarySockets", "List gear with gem sockets (click to socket)", true),
    Bool("summaryDurability", "Total durability of equipped gear", true),
    Bool("summaryPvP", "PvP item level"),
    Bool("shortcutVault", "Great Vault button", true),
    Bool("shortcutExpansion", "Expansion page button", true),
    B.Font("summaryFont", "Font"),
    Number("summaryFontSize", "Text size of the summary and item levels", 11, 8, 22),
    B.Color("summaryColor", "Text color", "ffffff"),
    B.Color("openSocketColor", "Empty sockets", "ffc759"),
    B.Color("filledSocketColor", "Filled sockets", "9edb9e"),
})
B.AddTextStyle(function(rule)
    B.Add("characterExtras", rule, "character_extras", "Summary beside the character sheet")
end, "summary")
B.Section("characterExtras", "character_model", "On the character sheet", {
    Bool("modelDurability", "Total durability on the character model"),
    Number("modelDurabilityX", "Durability text X", 0, -200, 200),
    Number("modelDurabilityY", "Durability text Y", -150, -250, 250),
    B.Tooltip(Number("slotIconCrop", "Crop gear slot icons (%)", 0, 0, 20), "On the character and Inspect sheets."),
})
B.Section("characterExtras", "character_flyouts", "Equipment choices", {
    Bool("choiceItemLevels", "Item levels on equipment choices", true),
    Bool("slotArrowsHidden", "Hide the arrows beside gear slots"),
})
do
    local rules = NS.SuiteCatalog.characterExtras.rules
    for _, key in ipairs({ "summarySockets", "summaryDurability", "summaryPvP", "shortcutVault", "shortcutExpansion" }) do
        rules[key].enableKey = "summaryPanel"
    end
    rules.modelDurabilityX.enableKey, rules.modelDurabilityY.enableKey = "modelDurability", "modelDurability"
end
B.Module("merchantList", {
    title = "Scrollable merchant offers",
    description = "The merchant's whole stock in one scrolling list with prices, quality colors and item levels.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = RetailExtras,
})
B.Section("merchantList", "merchant_list", "Merchant list", {
    Number("rowHeight", "Offer row height", 44, 36, 72),
    Bool("hideKnownOffers", "Hide already known recipes and collectibles", false),
})
B.Module("merchantQuestNeeds", {
    title = "Quest items at merchants",
    description = "Mark offers that match an unfinished collection objective and show how many are still needed.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
})
-- inspectHovered sends inspect requests for hovered players, so the module
-- counts as automation for profile imports.
Tooltips.Module("tooltipDetails", {
    title = "Tooltip details and anchor",
    description = "Shared tooltip anchor for items, spells, auras and unit frames, with optional tooltip details.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "tooltip",
}).rules.enabled.label = "Tooltip details and anchor"
Tooltips.Add("tooltipDetails", { key = "unitContentOrder", default = "", maxLength = 80, hidden = true })
Tooltips.Add("tooltipDetails", { key = "creatureContentOrder", default = "", maxLength = 48, hidden = true })
Tooltips.Add("tooltipDetails", { key = "itemContentOrder", default = "", maxLength = 32, hidden = true })
-- The tooltip's corner at the cursor. Bottom left is where the client's own cursor anchor puts it.
local function CursorPoint(key)
    return Choice(key, "Anchor point", 2, { "Bottom right", "Bottom left", "Top right", "Top left" })
end
local HIDDEN_LINE = "Blanks the text; text the game keeps private is never changed."
B.Section("tooltipDetails", "tooltip_details", "Tooltip details", {
    Choice("anchor", "General tooltip anchor", 1, { "Blizzard", "Cursor", "Fixed screen corner" }),
    Number("cursorX", "Cursor X offset", 16, -500, 500),
    Number("cursorY", "Cursor Y offset", 16, -500, 500),
    CursorPoint("cursorPoint"),
    Choice("growth", "Fixed corner / growth direction", 1,
        { "Bottom right / up left", "Bottom left / up right", "Top right / down left", "Top left / down right" }),
    Number("fixedX", "Fixed X offset", -24, -4000, 4000),
    Number("fixedY", "Fixed Y offset", 24, -3000, 3000),
    B.Tooltip(Bool("plainAnchor", "Also move plain text tooltips of buttons"),
        "Off: text-only tooltips stay at their button unless \"Buttons and windows\" has its own position."),
    Bool("titles", "Show unit titles", true),
    Bool("itemLevel", "Item level for you and the unit in the Inspect window", true),
    B.Automation(Bool("inspectHovered", "Request item levels of hovered players (sends inspect requests)")),
    B.Tooltip(Bool("spec", "Specialization next to the item level", true),
        "Uses the inspect result that supplies the item level, so it sends no request."),
    Bool("ownedMount", "Collection marker on native mount tooltips", true),
    Bool("guildRank", "Guild rank", true),
    Bool("unitMount", "Currently ridden mount in unit tooltips (out of combat)", true),
    Bool("unitMountOwned", "Collection marker for the hovered mount", true),
    Bool("target", "Hovered unit target", true),
    Bool("selfTarget", "Highlight targets that are you", true),
    Bool("unitCombatStatus", "Combat status icon"),
    Bool("unitIdentityIcons", "Class and PvP icons"),
    Bool("unitFaction", "Unit faction"),
    Bool("unitClassification", "Elite and rare classification"),
    Bool("unitLocation", "Unit zone and subzone"),
    Bool("unitThreatStatus", "Threat status indicator"),
    Bool("unitThreatPercent", "Threat percentage"),
    B.Tooltip(Choice("unitTargeters", "Units targeting the hovered unit", 1, { "Off", "Group", "Visible nameplates" }),
        "Counts targets in the selected group of units when Blizzard makes the comparisons available."),
    B.Tooltip(Bool("mythicForces", "Mythic+ enemy forces on enemy tooltips (in keystones)", true),
        "Shows an enemy's share of the keystone's enemy forces in a running Mythic+ key."),
    Bool("hideHealth", "Hide unit tooltip health bar"),
    Bool("maxStack", "Item maximum stack", true),
    Bool("iconID", "Item and spell icon file IDs"),
    B.Tooltip(Choice("borderColor", "Tooltip border color", 1, { "Same as Tooltip frame", "Item quality", "Class or reaction", "Both" }),
        "Quality color for items, class or reaction color for units, or the Tooltip frame's border color."),
    B.Tooltip(Bool("hideFaction", "Hide the faction line"), HIDDEN_LINE),
    B.Tooltip(Bool("hidePvP", "Hide the PvP line"), HIDDEN_LINE),
    B.Tooltip(Bool("hideRealm", "Hide realm names"), HIDDEN_LINE),
    B.Tooltip(Bool("hideGuild", "Hide the guild line"), HIDDEN_LINE),
})
do
    local rules = NS.SuiteCatalog.tooltipDetails.rules
    -- MSUF Edit Mode places the fixed-corner tooltip; the offsets stay for its
    -- mover, profile import and undo.
    rules.fixedX.hidden, rules.fixedY.hidden = true, true
    -- One "Anchor point" row edits growth (fixed corner) or cursorPoint (cursor), whichever the position uses.
    rules.cursorPoint.hidden = true
    rules.hideRealm.hidden = NS.Client.isForever == true
    rules.inspectHovered.enableKey = "itemLevel"
    -- Menu switches ask this before turning it on (Controls.lua P.RuleRow); imports and presets never ask.
    rules.inspectHovered.costly = "Inspect hovered players?\n\nEach time you hover another player, the Suite asks the server"
        .. " for their gear. Their tooltip then shows item level and specialization like yours.\n\nThis costs performance"
        .. " and can delay inspects of other addons. It works in and out of combat, for players near you only; Blizzard"
        .. " shows the zone for your group only."
    rules.spec.enableKey = "itemLevel"
    rules.selfTarget.enableKey = "target"
    rules.cursorX.requiresChoice = { key = "anchor", values = { [2] = true } }
    rules.cursorY.requiresChoice = { key = "anchor", values = { [2] = true } }
    rules.growth.requiresChoice = { key = "anchor", values = { [2] = true, [3] = true } }
    rules.plainAnchor.requiresChoice = { key = "anchor", values = { [2] = true, [3] = true } }
    -- WoW Forever loads no Mythic+ (Blizzard_ChallengesUI: standard, mists); every other detail
    -- uses APIs and tooltip data Forever shares with Retail (Gethe forever d3c9f5a2).
    if NS.Client.isForever then rules.mythicForces.hidden = true end
end

local sourceRows = {}
for _, source in ipairs(NS.TooltipPositions.sources) do
    local choices = { "Use default position", "Blizzard", "Cursor", "Fixed screen corner" }
    if source.id == "unitFrame" or source.id == "uiElement" then choices[5] = "At UI element" end
    sourceRows[#sourceRows + 1] = Choice(source.mode, "Position", 1, choices)
    sourceRows[#sourceRows + 1] = Number(source.x, "Horizontal offset", 12, -500, 500)
    sourceRows[#sourceRows + 1] = Number(source.y, "Vertical offset", 12, -500, 500)
    sourceRows[#sourceRows + 1] = Choice(source.direction, "Anchor point", 1,
        { "Bottom right", "Bottom left", "Top right", "Top left" })
    sourceRows[#sourceRows + 1] = CursorPoint(source.point)
    sourceRows[#sourceRows + 1] = Choice(source.side, "Side of UI element", 1,
        { "Right", "Left", "Above", "Below" })
end
B.Section("tooltipDetails", "tooltip_details", "Tooltip details", sourceRows)
do
    local rules = NS.SuiteCatalog.tooltipDetails.rules
    for _, row in ipairs(sourceRows) do rules[row.key].hidden = true end
    -- Like growth above: the corner counts at the cursor and in a fixed screen corner, the side at a UI element.
    for _, source in ipairs(NS.TooltipPositions.sources) do
        rules[source.direction].requiresChoice = { key = source.mode, values = { [3] = true, [4] = true } }
        if rules[source.mode].choices[5] then
            rules[source.side].requiresChoice = { key = source.mode, values = { [5] = true } }
        end
    end
end
B.Module("popupAttention", {
    title = "Dialogs and loot toasts",
    description = "A Suite look, font and position for Blizzard dialogs, resurrection offers and loot toasts.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = RetailExtras,
    editElement = "popup",
})
B.Section("popupAttention", "popup_attention", "Dialogs", {
    Bool("skin", "Suite style for Blizzard dialogs"),
    Bool("dialogFont", "Suite font for dialog text"),
    Number("fontSize", "Dialog text size", 14, 8, 24),
    B.Tooltip(Number("minHeight", "Minimum dialog height", 0, 0, 360), "0 = Blizzard's height."),
    Bool("move", "Custom dialog position"),
    Number("x", "Dialog X", 0, -4000, 4000),
    Number("y", "Dialog Y", 160, -3000, 3000),
})
B.Section("popupAttention", "popup_revive", "Resurrection offers", {
    Choice("reviveCue", "Mark resurrection offers", 2, { "No mark", "Colored frame", "Colored frame and sound" }),
    Bool("reviveButton", "Frame the offer's accept button", true),
})
B.Section("popupAttention", "popup_toasts", "Loot toasts", {
    Bool("lootQualityName", "Write the item quality on loot toasts", true),
    B.Font("qualityFont", "Font"),
    B.Color("qualityColor", "Item quality", "", function()
        local epic = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[4]
        if epic then return epic.r, epic.g, epic.b end
        return NS.RGB("a335ee")
    end),
    Bool("moneyToastFrame", "Gold frame on money toasts", true),
})
B.AddTextStyle(function(rule) B.Add("popupAttention", rule, "popup_toasts", "Loot toasts") end, "quality")
do
    local rules = NS.SuiteCatalog.popupAttention.rules
    for _, key in ipairs({ "qualityFont", "qualityColor", "qualityOutline", "qualityRendering", "qualityShadow" }) do
        rules[key].enableKey = "lootQualityName"
    end
    -- MSUF Edit Mode moves the dialogs; x and y stay for its mover, profile
    -- import and undo.
    rules.x.hidden, rules.y.hidden = true, true
    rules.fontSize.enableKey = "dialogFont"
end

-- Blizzard's Battle.net toast (friends coming online or going offline,
-- broadcasts, invitations). Until MSUF Edit Mode moves it, it stays at
-- Blizzard's spot above the chat; point, x and y stay for its mover, profile
-- import and undo. Look, font, scale and layer are set once outside combat
-- (MSUF_Suite_QualityOfLife/BattleNetToast.lua). Its settings show on the
-- Skinning page (MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLifeOwners.lua).
B.Module("bnetToast", {
    title = "Battle.net toast",
    description = "Move Blizzard's Battle.net toast in MSUF Edit Mode and give it a Suite look and font.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "toast",
})
B.Section("bnetToast", "bnet_toast", "Battle.net toast", {
    Choice("look", "Style", 1,
        { "Blizzard", "Midnight Blue", "Midnight Dark", "MSUF Forever", "Clean Modern", "Class Style" }),
    Number("opacity", "Background opacity (%)", 92, 20, 100, 5),
    Bool("accent", "Accent stripe on the left", true),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Bool("raise", "Show the toast above other frames"),
    Bool("suiteFont", "Suite font for the toast text"),
    B.Font("font", "Font"),
    Number("fontSize", "Toast text size", 12, 9, 16),
    Bool("moved", "Custom toast position"),
    Choice("point", "Anchor on screen", 7, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", 0, -3000, 3000),
})
NS.AddQoLTextStyle("bnetToast", "bnet_toast", "Battle.net toast")
-- The Suite-wide Skinning look picks the matching toast style (choice 1 is
-- Blizzard's own look, so every palette sits one choice later).
NS.SuiteCatalog.bnetToast.look = { key = "look", global = { 2, 3, 4, [5] = 5, [6] = 6 } }
do
    local rules = NS.SuiteCatalog.bnetToast.rules
    for _, key in ipairs({ "moved", "point", "x", "y" }) do rules[key].hidden = true end
    local suiteLook = { key = "look", values = { [2] = true, [3] = true, [4] = true, [5] = true, [6] = true } }
    rules.opacity.requiresChoice, rules.accent.requiresChoice = suiteLook, suiteLook
    for _, key in ipairs({ "font", "fontSize", "fontOutline", "fontRendering", "fontShadow" }) do
        rules[key].enableKey = "suiteFont"
    end
end

do
    local excluded = B.Tooltip(B.String("excludedSpells", "Hide spells from the action tracker", "", 600),
        "Enter spell IDs separated by commas. Only readable spell IDs can be filtered.")
    excluded.ids = true
    B.Add("actionTracker", excluded, "action_tracker", "Recent actions")
    B.Add("autoUprank", Bool("reviewRanksOnly", "Review learned ranks before replacing them", false), "auto_uprank", "New spell ranks")
    for _, setting in ipairs({
        { "logAlways", "Always log these instance IDs" },
        { "logNever", "Never log these instance IDs" },
    }) do
        local rule = B.Tooltip(B.String(setting[1], setting[2], "", 600),
            "Enter dungeon or raid instance IDs separated by commas. Never takes priority. Remove an ID to use the difficulty setting.")
        rule.ids = true
        B.Add("combatLog", rule, "log_other", "Other instances")
    end
    if not NS.Client.isForever then
        local vars = NS.SuiteCatalog.dailyComfort.cvars
        vars.findYourselfAnywhere, vars.findYourselfModeCircle = true, true
        vars.findYourselfModeOutline, vars.findYourselfModeIcon = true, true
        B.Add("dailyComfort", Choice("selfHighlight", "Highlight my character", 1, {
            "Use game setting", "Off", "Circle", "Outline", "Circle and outline", "Icon", "Circle and icon",
            "Outline and icon", "Circle, outline and icon",
        }), "daily_cvars", "Map, screen and sound")
    end
end
