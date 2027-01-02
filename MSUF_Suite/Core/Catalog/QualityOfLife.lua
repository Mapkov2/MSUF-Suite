local _, NS = ...
local Tooltips = NS.CatalogBuild.ForAddon("MSUF_Suite_Tooltips")
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local Number, Bool, Choice, String = B.Number, B.Bool, B.Choice, B.String

-- Status colors (low durability, missing pet, Bloodlust lockout) stay semantic.
NS.QoLVisualStyles = {
    [1] = { background = "0a1220", border = "41627a", accent = "57c7df", text = "f4f7fb", muted = "aab5c2" },
    [2] = { background = "151719", border = "575b58", accent = "b9ab86", text = "e9e9e4", muted = "b9bdb9" },
    [3] = { background = "14181b", border = "9f8960", accent = "d8b66a", text = "f4f3eb", muted = "d4dce2" },
    [4] = { background = "101010", border = "333333", accent = "e6ecf2", text = "f5f5f5", muted = "bfc4c9" },
}
for _, style in ipairs(NS.PresetLootStyles) do NS.QoLVisualStyles[style.look] = style end
NS.QoLVisualStyles[5] = B.ClassPreset(NS.QoLVisualStyles[4], { border = "border", accent = "accent" })
function NS.AddQoLVisualStyle(id, section, title)
    NS.SuiteCatalog[id].look = { key = "look", global = { 1, 2, 3, [5] = 4, [6] = 5 } }
    local styles = { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Clean Modern", "Class Style" }
    if id == "combatPetStatus" then styles[6] = "Wayfarer" end
    if id == "lootWindow" or id == "lootRolls" or id == "lootToastFilter" then
        for _, style in ipairs(NS.PresetLootStyles) do styles[style.look] = style.label end
    end
    B.Add(id, Choice("look", "Style", 1, styles), section, title)
end

NS.AddQoLTextStyle = B.TextStyle

-- A blank swatch keeps following the selected look, including class colors.
local function CardColor(id, key, label, role)
    return B.Color(key, label, "", function()
        return NS.RGB(NS.QoLCardPalette.Style(NS.Suite.Config(id))[role])
    end)
end

-- This independent recent-cast display starts with a restrained game-like
-- palette, regardless of the profile's global Suite look.
B.Module("actionTracker", {
    title = "Action tracker",
    description = "A compact, movable history of your recent successful spells.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "actions",
})
NS.ActionTrackerLooks = {
    [1] = { panelColor = "171316", panelOpacity = 88, borderColor = "563938",
        accentColor = "d4a64c", textColor = "f2eeea" },
    [2] = { panelColor = "0a1220", panelOpacity = 90, borderColor = "41627a",
        accentColor = "57c7df", textColor = "f4f7fb" },
    [3] = { panelColor = "151719", panelOpacity = 90, borderColor = "575b58",
        accentColor = "b9ab86", textColor = "e9e9e4" },
    [4] = { panelColor = "14181b", panelOpacity = 90, borderColor = "9f8960",
        accentColor = "d8b66a", textColor = "f4f3eb" },
    [6] = { panelColor = "101010", panelOpacity = 90, borderColor = "333333",
        accentColor = "e6ecf2", textColor = "f5f5f5" },
}
NS.ActionTrackerLooks[7] = B.ClassPreset(NS.ActionTrackerLooks[6], { borderColor = "border", accentColor = "accent" })
NS.SuiteCatalog.actionTracker.look = {
    key = "look", presets = NS.ActionTrackerLooks,
    visualKeys = { panelColor = true, panelOpacity = true, borderColor = true,
        accentColor = true, textColor = true }, custom = 5,
    global = { 2, 3, 4, [5] = 6, [6] = 7 },
}
local actionLook = NS.ActionTrackerLooks[1]
B.Section("actionTracker", "action_tracker", "Recent actions", {
    Choice("look", "Style", 1, { "Classic UI", "Midnight Blue", "Midnight Dark", "MSUF Forever", "Custom", "Clean Modern", "Class Style" }),
    Choice("displayPreset", "Display preset", 1, { "Standard rows", "Icons only" }),
    Bool("glossEnabled", "Glossy icons"),
    Number("glossStrength", "Gloss strength (%)", 50, 0, 100, 5),
    Number("rows", "Visible actions", 5, 1, 8),
    Number("width", "Display width", 210, 150, 420, 5),
    Number("rowHeight", "Row height", 31, 24, 48),
    Number("rowGap", "Space between rows", 2, 0, 10),
    Choice("growth", "History growth direction", 1, { "Down", "Up", "Right", "Left" }),
    Choice("insertAnimation", "New action animation", 1, { "None", "Fade in", "Pop in" }),
    Bool("showHeader", "Show recent-spell header"),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    B.Tooltip(Number("hideAfter", "Hide after inactivity (seconds)", 15, 0, 60), "0 = never hide."),
    Bool("pauseInCombat", "Pause inactivity timeout in combat", true),
    Bool("showNames", "Show spell names", true),
    Bool("showChevron", "Show gold action markers", true),
    B.Font("font", "Font"),
    Number("fontSize", "Spell name size", 12, 9, 20),
    Choice("anchorTarget", "Attach to", 1, { "Screen", "Damage Meter" }),
    Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", -40, -3000, 3000),
})
NS.AddQoLTextStyle("actionTracker", "action_tracker", "Recent actions")
NS.SuiteCatalog.actionTracker.rules.glossStrength.enableKey = "glossEnabled"
B.Section("actionTracker", "action_tracker_visibility", "Where to show recent actions", {
    Bool("showDungeons", "Dungeons", true),
    Bool("showRaids", "Raids", true),
    Bool("showDelves", "Delves", true),
    Bool("showPvP", "Battlegrounds and arenas", true),
    Bool("showWorld", "Outside instances", true),
})
-- Position is owned by MSUF Edit Mode; these catalog rules remain available
-- for mover persistence, profile import and undo without duplicate sliders.
for _, key in ipairs({ "point", "x", "y" }) do
    NS.SuiteCatalog.actionTracker.rules[key].hidden = true
end
B.Section("actionTracker", "action_tracker_colors", "Colors", {
    B.Color("panelColor", "Row background", actionLook.panelColor),
    Number("panelOpacity", "Row opacity (%)", actionLook.panelOpacity, 0, 100),
    B.Color("borderColor", "Row border", actionLook.borderColor),
    B.Color("accentColor", "Action marker", actionLook.accentColor),
    B.Color("textColor", "Spell name", actionLook.textColor),
}, { category = "advanced" })

-- Comfort modules are opt-in: setup presets and shared profiles never turn on
-- spending, automation, or combat logging. automation marks a module that acts
-- for the player (spends, sells, uses or cancels things, changes Blizzard
-- settings, sends requests): an imported profile never switches it on.
local MERCHANT_AUTOMATION = { "sellAllJunk", "vendorPoorEnable",
    "vendorCommonEnable", "vendorUncommonEnable", "vendorRareEnable", "vendorEpicEnable" }
local function EnhanceQoLMerchantAutomation(vendorLoaded)
    local addon = _G.EnhanceQoL
    if NS.IsSecret(addon) or type(addon) ~= "table" then return true end
    local config = addon.db
    if NS.IsSecret(config) or type(config) ~= "table" then return true end
    local repair = config.autoRepair
    if NS.IsSecret(repair) or repair then return true end
    if not vendorLoaded then return false end
    for _, key in ipairs(MERCHANT_AUTOMATION) do
        local value = config[key]
        if NS.IsSecret(value) or value then return true end
    end
    local include = config.vendorIncludeSellList
    if NS.IsSecret(include) then return true end
    if type(include) ~= "table" then return false end
    local first = next(include)
    return NS.IsSecret(first) or first ~= nil
end
local function MerchantAvailable()
    -- EQoL loads Vendor even when every repair and sale option is off.
    local vendorLoaded = NS.Client.IsAddOnLoaded("EnhanceQoLVendor")
    if (vendorLoaded or NS.Client.IsAddOnLoaded("EnhanceQoL")) and EnhanceQoLMerchantAutomation(vendorLoaded) then
        return false, NS.FormatStatus("Managed by %s", vendorLoaded and "EnhanceQoLVendor" or "EnhanceQoL")
    end
    return true
end
B.Module("qol", {
    title = "Repair and sell junk",
    description = "Repair equipment and sell poor-quality items when a merchant opens.",
    optIn = true, automation = true, page = "suite_qualityOfLife",
    available = MerchantAvailable,
    conflicts = { "Scrap", "SellJunk" },
})
-- The page switches Repair and Junk independently; the shared addon gate is
-- derived from those two feature switches rather than shown as a third toggle.
NS.SuiteCatalog.qol.rules.enabled.hidden = true
B.Section("qol", "repair", "Repair", {
    B.Automation(Bool("repair", "Automatically repair equipment")),
    Number("repairLimit", "Maximum repair cost (gold)", 100, 0, 10000, 10),
    Bool("guildRepair", "Use guild repair when available"),
    Bool("repairFallback", "Fall back to character money", true),
})
B.Section("qol", "junk", "Junk", {
    B.Automation(Bool("autoJunk", "Sell poor-quality items")),
    Bool("junkReport", "Report junk sale requests in chat", true),
})
NS.SuiteCatalog.qol.rules.repairLimit.enableKey = "repair"
NS.SuiteCatalog.qol.rules.guildRepair.enableKey = "repair"
NS.SuiteCatalog.qol.rules.repairFallback.enableKey = "guildRepair"
NS.SuiteCatalog.qol.rules.junkReport.enableKey = "autoJunk"

B.Module("quests", {
    title = "Quest helpers",
    description = "Accept and turn in quests automatically; reward choices and paid quests stay manual.",
    optIn = true, automation = true, page = "suite_qualityOfLife",
})
B.Section("quests", "automation", "Quest actions", {
    Bool("accept", "Automatically accept offered quests"),
    Bool("complete", "Automatically complete ready quests"),
    Bool("reward", "Collect rewards without a choice"),
    Bool("gossip", "Select offered or completed quests in dialogs"),
    Choice("questModifierMode", "Quest automation key behavior", 1, { "Hold to pause", "Hold to automate" }),
    Choice("pauseModifier", "Quest automation key", 1, { "Shift", "Ctrl", "Alt" }),
})
local onlyIDs = B.Tooltip(String("onlyIDs", "Only these quest IDs", "", 1600),
    "Quest IDs separated by commas, empty = every quest; Tooltip IDs shows a quest's ID on its tooltip.")
onlyIDs.ids = true
local skipIDs = B.Tooltip(String("skipIDs", "Never automate these quest IDs", "", 1600),
    "Quest IDs separated by commas; Tooltip IDs shows a quest's ID on its tooltip.")
skipIDs.ids = true
B.Section("quests", "filters", "Quest filters", {
    Bool("firstTime", "Only quests not yet completed on this account"),
    Bool("skipTrivial", "Leave trivial quests manual"),
    Bool("skipDaily", "Leave daily quests manual"),
    Bool("skipWeekly", "Leave weekly quests manual"),
    onlyIDs, skipIDs,
}, { category = "advanced" })
NS.SuiteCatalog.quests.rules.reward.enableKey = "complete"

B.Module("merchantLevel", {
    title = "Merchant item levels",
    description = "Show the item level on equipment sold by a merchant.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Merchant item levels are available only in Retail" end
        return true
    end,
})

B.Module("vaultSpec", {
    title = "Great Vault loot spec",
    description = "Show your selected loot specialization in the Great Vault window.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "The Great Vault is available only in Retail" end
        return true
    end,
})

Tooltips.Module("tooltipIDs", {
    title = "Tooltip IDs",
    description = "Show item, spell, creature, quest, currency and temporary weapon enchant IDs on the main tooltip.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
}).rules.enabled.label = "Tooltip IDs"
B.Section("tooltipIDs", "tooltip_ids", "Tooltip IDs", {
    B.Tooltip(Choice("idModifier", "Key for tooltip IDs", 1, { "Alt", "Shift", "Ctrl", "Always" }),
        "Show enabled tooltip IDs with this key."),
    Bool("showQuestCurrency", "Show quest and currency IDs", true),
    Bool("showSpellIcon", "Show spell icon ID"),
    Bool("showTempEnchant", "Show temporary weapon enchant ID", true),
    Bool("showAccountCurrency", "Show currency on other characters"),
})
NS.SuiteCatalog.tooltipIDs.rules.idModifier.hidden = true -- drawn in Tooltips > Basics

Tooltips.Module("tooltipVisibility", {
    title = "Tooltip visibility",
    description = "Use the same tooltip visibility rules everywhere.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
}).rules.enabled.label = "Tooltip visibility"
-- The five choices of MSUF's own unit frame tooltips, in the same words.
local TOOLTIP_SHOWN = { "Always, also in combat", "Only out of combat", "In combat only while holding a key",
    "Only while holding a key", "Never" }
B.Section("tooltipVisibility", "tooltip_visibility", "Tooltip visibility", {
    Bool("inCombat", "Hide main tooltip in combat"),
    Bool("inInstances", "Hide main tooltip in instances"),
    Choice("showItems", "Show item tooltips", 1, TOOLTIP_SHOWN),
    B.Tooltip(Bool("itemHeaderIcon", "Show item icons in tooltip headers"),
        "Shows the item icon beside the name in item and comparison tooltips outside combat."),
    Choice("showSpells", "Show spell tooltips", 1, TOOLTIP_SHOWN),
    Choice("showUnits", "Show unit tooltips", 1, TOOLTIP_SHOWN),
    B.Tooltip(Choice("revealModifier", "Key to hold", 1, { "Alt", "Shift", "Ctrl" }),
        "The key for item, spell and unit tooltips that show only while you hold a key."),
    B.Tooltip(Number("scale", "Main tooltip scale (%)", 100, 50, 150, 5),
        "Other tooltips keep their size."),
})
-- Keep retired location and combat switches readable in imported profiles.
NS.SuiteCatalog.tooltipVisibility.rules.inCombat.hidden = true
NS.SuiteCatalog.tooltipVisibility.rules.inInstances.hidden = true

Tooltips.Module("itemCounts", {
    title = "Item counts in tooltips",
    description = "Show how many you own of an item in its tooltip.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
}).rules.enabled.label = "Item counts"
B.Section("itemCounts", "item_counts", "Item counts", {
    Bool("byLocation", "Separate item counts by location"),
})

B.Module("socketGemSuggestions", {
    title = "Gems in bags",
    description = "Show carried gems beside Blizzard's socket window for manual review.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "The socket window is available only in Retail" end
        return true
    end,
})

Tooltips.Module("tooltipSpellCopy", {
    title = "Copy spell ID",
    description = "Select the last public spell tooltip ID for copying with /msufcopyspell.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
}).rules.enabled.label = NS.Client.isForever and "Copy spell ID" or "Copy Anything"

B.Section("tooltipSpellCopy", "copy_spell_id", "Copy Anything", {
    B.Choice("copyKey", "Copy Anything shortcut", 1, { "Off", "Ctrl-Shift-C", "Alt-Shift-C", "Ctrl-Alt-C" }),
})
if NS.Client.isForever then NS.SuiteCatalog.tooltipSpellCopy.rules.copyKey.hidden = true end

Tooltips.Module("tooltipMPlusScore", {
    title = "Mythic+ score in tooltips",
    description = "Show a player's public current-season Mythic+ score on their main tooltip.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Mythic+ scores are available only in Retail" end
        return true
    end,
}).rules.enabled.label = "Mythic+ season score"

Tooltips.Module("tooltipClassColors", {
    title = "Class-colored player names",
    description = "Color player names by class on the main tooltip.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
}).rules.enabled.label = "Class-colored player names"

B.Module("chatProfileLinks", {
    title = "Character profile links",
    description = "Copy Raider.IO or Warcraft Logs profile URLs from native character context menus.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Character profile links are available only in Retail" end
        return true
    end,
})
B.Section("chatProfileLinks", "profile_links", "Character profile links", {
    Bool("raiderIO", "Show Raider.IO link", true),
    Bool("warcraftLogs", "Show Warcraft Logs link", true),
    Bool("raidProgress", "Show applicant raid progress (Raider.IO)", true),
})

B.Module("waypoints", {
    title = "Waypoint command",
    description = "Set a native map waypoint with /way x y or /msufway x y.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        return true
    end,
})
B.Section("waypoints", "waypoint_command", "Waypoint command", {
    Bool("openMap", "Open the map after setting a waypoint"),
    Bool("superTrack", "Track the new waypoint", true),
})

local parallelWindows = B.Module("parallelWindows", {
    title = "Keep Blizzard windows open",
    description = "Keep supported Blizzard windows open together, such as the auction house, bags and quest details.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
})
parallelWindows.rules.enabled.label = parallelWindows.title
B.Tooltip(parallelWindows.rules.enabled, parallelWindows.description)
B.Section("parallelWindows", "parallel_windows", parallelWindows.title, {
    B.Tooltip(Number("windowLimit", "Blizzard window limit", 0, 0, 20),
        "Opening one more closes the oldest window the Suite can close; bags count as one, 0 = no limit."),
})

B.Module("dailyComfort", {
    title = "Daily UI comforts",
    description = "Optional shortcuts for tutorials, item deletion and screenshot notices.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    cvars = {
        -- Legacy chat CVar recovery still accepts records from this owner.
        showTutorials = true, chatMouseScroll = true, chatClassColorOverride = true, mapFade = true,
        worldMapShowPlayerCoords = true, worldMapShowCursorCoords = true,
        doNotFlashLowHealthWarning = true, overrideScreenFlash = true,
        Sound_EnableMusic = true, Sound_EnableAmbience = true,
        Sound_EnableDialog = true, Sound_EnableErrorSpeech = true,
        whisperMode = true,
    },
})
-- Both skips end Blizzard's movie or cinematic from addon code (owner
-- decision, 2026-10-03: they stay; their controls carry this warning).
local CINEMATIC_WARNING =
    "Can rarely cause an \"Interface action blocked\" message later."
B.Section("dailyComfort", "daily_comfort", "Daily UI comforts", {
    B.Tooltip(Bool("skipCinematicConfirm", "Skip cinematic confirmation"), CINEMATIC_WARNING),
    B.Tooltip(B.Automation(Bool("autoSkipCinematic", "Automatically skip cinematics and movies")), CINEMATIC_WARNING),
    Bool("hideTutorials", "Hide tutorial prompts"),
    Bool("fillDelete", "Fill DELETE in item confirmations"),
    Bool("hideScreenshotSuccess", "Hide screenshot success notice"),
    Bool("vendorCharacter", "Open equipment window at merchants"),
    B.Tooltip(Bool("auctionExpansionHint", "Mark Current Expansion Only while off"), "Marks the auction house filter while Current Expansion Only is off."),
})
B.Section("dailyComfort", "daily_cvars", "Map, screen and sound", {
    Bool("keepMapVisible", "Keep world map visible while moving"),
    Bool("playerMapCoords", "Show player coordinates on the world map"),
    Bool("cursorMapCoords", "Show cursor coordinates on the world map"),
    Bool("hideLowHealthFlash", "Hide low-health screen flash"),
    Bool("alternateScreenFlash", "Use alternate screen flashes"),
    Bool("muteMusic", "Mute music"),
    Bool("muteAmbience", "Mute ambience"),
    Bool("muteDialog", "Mute spoken dialog"),
    Bool("muteErrorSpeech", "Mute error speech"),
})

B.Module("collectionNewMarkers", {
    title = "Collection new markers",
    description = "Clear new mount, pet and toy fanfares acquired while this helper is active.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Collection markers are available only in Retail" end
        return true
    end,
})
B.Section("collectionNewMarkers", "collection_markers", "Collection new markers", {
    Bool("mounts", "Clear new mount markers", true),
    Bool("pets", "Clear new pet markers", true),
    Bool("toys", "Clear new toy markers", true),
})

B.Module("guildChatPrivacy", {
    title = "Guild chat privacy cover",
    description = "Manually cover whole chat windows that contain guild or officer messages.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Guild chat privacy is available only in Retail" end
        return true
    end,
})
B.Section("guildChatPrivacy", "guild_privacy", "Guild chat privacy cover", {
    Choice("revealClick", "Reveal the chat with", 2,
        { "Left-click", "Ctrl + left-click", "Shift + left-click", "Alt + left-click" }),
    B.Tooltip(Bool("communities", "Also cover Guild & Communities chat", true), "Covers the guild chat in Blizzard's Guild & Communities window too."),
})

B.Module("uiErrorFilter", {
    title = "Quiet repeated errors",
    description = "Choose individual recurring UI errors to hide with Blizzard's own message filter.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
})
B.Section("uiErrorFilter", "ui_error_filter", "UI error messages", {
    Bool("range", "Hide spell out of range"),
    Bool("target", "Hide no valid target"),
    Bool("mana", "Hide not enough mana"),
    Bool("item", "Hide item cooldown and cannot use item"),
    Bool("throttle", "Hide doing that too fast"),
    Bool("facing", "Hide facing and position errors"),
    B.Tooltip(Bool("resources", "Hide other resource errors"), "For example not enough energy or rage."),
    Bool("spellCooldown", "Hide spell and ability cooldown errors"),
})
NS.SuiteCatalog.uiErrorFilter.rules.spellCooldown.hidden = not NS.Client.isForever
NS.SuiteCatalog.uiErrorFilter.rules.resources.hidden = not NS.Client.isForever

B.Module("cursorEffects", {
    title = "Cursor highlight",
    description = "A ring around the mouse pointer, optionally filled by your global cooldown or cast.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "gcd",
})
B.Section("cursorEffects", "cursor_effects", "Pointer highlight", {
    B.Color("color", "Highlight color", "ffffff"),
    Choice("ringShape", "Ring shape", 1, { "Segments", "Thin ring", "Dots", "No ring" }),
    Number("size", "Size", 36, 20, 72),
    Number("ringThickness", "Ring thickness", 2, 1, 10),
    Number("opacity", "Opacity (%)", 85, 10, 100, 5),
    Bool("showTrail", "Mouse trail"),
    Bool("showDot", "Mark the pointer's center with a dot"),
    Number("dotSize", "Dot size", 4, 1, 12),
    B.Tooltip(Bool("cameraHoldOnly", "Show only while turning the camera"), "Shows the ring, dot and trail only while you turn the camera with the mouse."),
})
B.Section("cursorEffects", "cursor_progress", "Progress inside the ring", {
    Bool("showGCD", "Show GCD"),
    Bool("showCast", "Casts and channels"),
    Bool("castSpark", "Cast edge"),
})
B.Section("cursorEffects", "cursor_gcd", "Global cooldown on its own", {
    Bool("gcdDetached", "GCD position"),
    Number("gcdSize", "Circle size", 40, 20, 120),
    Number("gcdOpacity", "Circle opacity (%)", 80, 10, 100, 5),
    Choice("gcdPoint", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor("gcdFrameAnchor"),
    Number("gcdX", "Horizontal position", 0, -4000, 4000),
    Number("gcdY", "Vertical position", -140, -3000, 3000),
})
B.Section("cursorEffects", "cursor_when", "When to show", {
    Bool("combatOnly", "Only while in combat"),
    Choice("zone", "Where", 1, { "Everywhere", "Only inside instances", "Only outside instances" }),
    Choice("ringWhen", "Ring, dot and trail", 1, { "Always", "In combat", "Out of combat" }),
    Choice("gcdWhen", "Global cooldown", 1, { "Always", "In combat", "Out of combat" }),
    Choice("castWhen", "Cast fill", 1, { "Always", "In combat", "Out of combat" }),
})
do
    local rules = NS.SuiteCatalog.cursorEffects.rules
    rules.gcdPoint.hidden, rules.gcdX.hidden, rules.gcdY.hidden = true, true, true -- Placed in Edit Mode.
    rules.dotSize.enableKey, rules.castSpark.enableKey, rules.castWhen.enableKey = "showDot", "showCast", "showCast"
    rules.gcdDetached.enableKey, rules.gcdWhen.enableKey = "showGCD", "showGCD"
    rules.gcdSize.enableKey, rules.gcdOpacity.enableKey = "gcdDetached", "gcdDetached"
end
NS.SuiteCatalog.cursorEffects.look = {
    key = "look", global = { 1, 2, 3, [5] = 4, [6] = 6 }, custom = 5,
    visualKeys = { color = true }, presets = {},
}
for index, palette in pairs(NS.QoLVisualStyles) do
    if index < 5 then NS.SuiteCatalog.cursorEffects.look.presets[index] = { color = palette.accent } end
end
NS.SuiteCatalog.cursorEffects.look.presets[6] = B.ClassPreset({ color = "e6ecf2" }, { color = "accent" })
B.Add("cursorEffects", Choice("look", "Style", 5,
    { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Clean Modern", "Custom", "Class Style" }),
    "cursor_effects", "Pointer highlight")

B.Module("mapLandingShortcuts", {
    title = "Expansion shortcuts",
    description = "Right-click the expansion button for Great Vault, Adventure Guide and world map shortcuts.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Expansion shortcuts are available only in Retail" end
        return true
    end,
})
B.Section("mapLandingShortcuts", "expansion_shortcuts", "Expansion shortcuts", {
    Bool("showVault", "Include Great Vault", true),
    Bool("showJournal", "Include Adventure Guide", true),
    Bool("showMap", "Include world map", true),
})

-- The rules both warning cards end with: pulse, sound and placement (y: the default height).
local function WarningCard(rules, y)
    for _, rule in ipairs({ Bool("pulse", "Pulse while shown"), Bool("sound", "Play a warning sound"),
        String("soundChoice", "Sound", "", 128), Number("scale", "Scale (%)", 100, 50, 200, 5),
        B.FrameAnchor(),
        Choice("point", "Anchor on screen", 5, NS.AnchorLabels), Number("x", "Horizontal position", 0, -4000, 4000),
        Number("y", "Vertical position", y, -3000, 3000) }) do rules[#rules + 1] = rule end
    return rules
end

B.Module("combatPetStatus", {
    title = "Pet status warning",
    description = "Show a movable warning when your pet is missing or dead.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "warning",
})
B.Section("combatPetStatus", "pet_status", "Pet status warning", WarningCard({
    Bool("showMissing", "Warn when pet is missing", true),
    Bool("showDead", "Warn when pet is dead", true),
    Bool("combatOnly", "Show only in combat"),
    Bool("anyClass", "Warn on classes without a permanent pet"),
    B.Font("font", "Font"),
    B.Color("missingColor", "Pet missing", "ffcc6e"),
    B.Color("deadColor", "Pet dead", "ff7a6b"),
}, 0))
B.TextStyle("combatPetStatus", "pet_status", "Pet status warning")

B.Module("combatMovementCue", {
    title = "Movement ability cue",
    description = "Briefly show a ready movement spell from your chosen IDs when you start moving.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Movement ability cue is available only in Retail" end
        return true
    end,
    editElement = "combat",
})
local movementIDs = B.Tooltip(String("spellIDs", "Movement spell IDs", "", 128),
    "Spell IDs separated by commas, such as 1953 (Blink); Tooltip IDs shows a spell's ID on its tooltip.")
movementIDs.ids = true
B.Section("combatMovementCue", "movement_cue", "Movement ability cue", WarningCard({
    movementIDs,
    Choice("layout", "Show", 1, { "Icon and text", "Text only", "Icon only" }),
    Bool("combatOnly", "Show only in combat", true),
    Number("duration", "Display duration (seconds)", 2.5, 1, 10, .5),
    B.Font("font", "Font"),
    CardColor("combatMovementCue", "textColor", "Text color", "text"),
}, -120))
B.TextStyle("combatMovementCue", "movement_cue", "Movement ability cue")
for _, id in ipairs({ "combatPetStatus", "combatMovementCue" }) do
    local rules = NS.SuiteCatalog[id].rules
    for _, key in ipairs({ "point", "x", "y" }) do rules[key].hidden = true end
    rules.soundChoice.soundPicker, rules.soundChoice.enableKey = true, "sound"
end

B.Module("burningRushCue", {
    title = "Burning Rush cue",
    description = "Show the active Burning Rush aura during combat through Blizzard's native aura container.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Burning Rush cue is available only in Retail" end
        local _, class = UnitClass("player")
        if not NS.Public(class) or class ~= "WARLOCK" then return false, "Available only to Warlocks" end
        return true
    end,
    editElement = "combat",
})
B.Section("burningRushCue", "burning_rush_cue", "Burning Rush cue", {
    B.Font("font", "Font"),
    CardColor("burningRushCue", "textColor", "Text color", "text"),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Choice("point", "Anchor on screen", 5, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", -170, -3000, 3000),
})
B.TextStyle("burningRushCue", "burning_rush_cue", "Burning Rush cue")
for _, key in ipairs({ "point", "x", "y" }) do
    NS.SuiteCatalog.burningRushCue.rules[key].hidden = true
end

B.Module("loadoutReminder", {
    title = "Loadout reminder",
    description = "Show your talent build and loot specialization on ready checks or instance entry.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Talent loadouts are available only in Retail" end
        return true
    end,
    editElement = "reminder",
})
B.Section("loadoutReminder", "loadout_reminder", "When to remind", {
    Bool("onReadyCheck", "On ready check", true),
    Bool("onLfgProposal", "When a dungeon queue pops"),
    Bool("onInstanceEntry", "On instance entry", true),
    Bool("onlyMismatch", "Show only when saved selection differs"),
    B.Font("font", "Header font"),
    CardColor("loadoutReminder", "textColor", "Header text color", "accent"),
    B.Color("warningColor", "Warning color", "ff8a6b"),
    Number("duration", "Display duration (seconds)", 8, 3, 20),
    Bool("sound", "Play a warning sound"),
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Choice("point", "Anchor on screen", 2, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", 0, -4000, 4000),
    Number("y", "Vertical position", -155, -3000, 3000),
    B.Tooltip(Bool("exportSavedSelection", "Include the saved selection in exports"), "The export string then identifies this character."),
})
B.TextStyle("loadoutReminder", "loadout_reminder", "When to remind")
B.Section("loadoutReminder", "loadout_details", "Details", {
    B.Font("detailFont", "Text font"),
    CardColor("loadoutReminder", "detailColor", "Details", "text"),
})
B.AddTextStyle(function(rule) B.Add("loadoutReminder", rule, "loadout_details", "Details") end, "detail", nil, 1)
for _, key in ipairs({ "point", "x", "y" }) do
    NS.SuiteCatalog.loadoutReminder.rules[key].hidden = true
end
B.Section("loadoutReminder", "loadout_expectation", "Saved selection", {
    Number("expectedConfigID", "Expected talent build ID (0: any)", 0, 0, 100000000),
    Number("expectedLootSpecID", "Expected loot spec ID (0: any)", 0, 0, 100000),
    String("expectedCharacterGUID", "Expected character", "", 100),
    String("dungeonAbilities", "Required dungeon abilities", "", 2400),
}, { category = "advanced" })
-- The saved selection belongs to one character: hidden, and exported only
-- when the player chose to (ProfileIO resets personal rules otherwise), since
-- a foreign build ID without its character would remind every importer.
for _, key in ipairs({ "expectedCharacterGUID", "expectedConfigID", "expectedLootSpecID", "dungeonAbilities" }) do
    local rule = NS.SuiteCatalog.loadoutReminder.rules[key]
    rule.hidden, rule.personal = true, true
end
-- The choice itself stays with this profile: no export or import carries it.
NS.SuiteCatalog.loadoutReminder.personalExport = "exportSavedSelection"
NS.SuiteCatalog.loadoutReminder.rules.exportSavedSelection.personal = true

B.Module("quietPopups", {
    title = "Quiet Blizzard popups",
    description = "Hide Talking Head, Boss Banner and Quick Join toasts one by one.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
})
B.Section("quietPopups", "quiet_popups", "Popups", {
    Bool("talkingHead", "Hide Talking Head"),
    Bool("bossBanner", "Hide Boss Banner"),
    Bool("quickJoin", "Hide Quick Join toast"),
})

B.Module("loot", {
    title = "Collecting loot and loot history",
    description = "Collect all unlocked loot slots at once; roll decisions stay manual.",
    optIn = true, page = "suite_qualityOfLife",
})
NS.SuiteCatalog.loot.rules.enabled.hidden = true
B.Section("loot", "collection", "Collecting loot", {
    B.Automation(Bool("quickLoot", "Collect available loot automatically")),
    Choice("lootModifier", "Collection rule", 2, { "Always", "Except while holding Shift", "Only while holding Shift" }),
})
B.Section("loot", "history", "Loot history", {
    Bool("manageHistory", "Customize loot history visibility"),
    Choice("historyMode", "Loot history behavior", 1, { "Hide automatically", "Close after a delay" }),
    Number("historyDelay", "Close after (seconds)", 5, 1, 30),
})
NS.SuiteCatalog.loot.rules.lootModifier.enableKey = "quickLoot"
NS.SuiteCatalog.loot.rules.historyMode.enableKey = "manageHistory"
NS.SuiteCatalog.loot.rules.historyDelay.enableKey = "manageHistory"

B.Module("lootContainers", {
    title = "Open new containers",
    description = "Open newly acquired loot containers one at a time outside combat.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Automatic container opening is available only in Retail" end
        return true
    end,
})

B.Section("lootContainers", "open_containers", "Open new containers", {
    Bool("skipWarbound", "Keep Warbound containers unopened", true),
    B.Tooltip(Bool("holdDundun", "Hold Artisan payouts while Dundun is capped"), "Leaves Midnight Artisan payouts unopened while Shard of Dundun is capped."),
})

-- skipWarbound arrived after Open new containers shipped. Players who already
-- used the helper keep opening Warbound containers; new users start with the
-- Warbound rule on. Normalization writes the default only afterwards.
function NS.MigrateLootContainersWarbound(modules)
    local config = modules.lootContainers
    if type(config) == "table" and config.enabled == true and config.skipWarbound == nil then
        config.skipWarbound = false
    end
end

B.Module("lootVendorRules", {
    title = "Sell marked items",
    description = "At a merchant, review and confirm sales from an explicit item ID list.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Marked item selling is available only in Retail" end
        return true
    end,
})

B.Module("lootToastFilter", {
    title = "Filtered Loot Notice",
    description = "Show compact notices for your loot, filtered by item quality and item list.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    editElement = "notices",
})
local toastIDs = B.Tooltip(String("itemIDs", "Only these item IDs", "", 800),
    "Item IDs separated by commas, empty = every qualifying item; Tooltip IDs shows them on tooltips.")
toastIDs.ids = true
B.Section("lootToastFilter", "filtered_loot", "Filtered Loot Notice", {
    Bool("suiteFont", "Suite font for the toast text"),
    B.Font("font", "Font"),
    CardColor("lootToastFilter", "textColor", "Name", "text"),
    CardColor("lootToastFilter", "countColor", "Count color", "muted"),
    Number("backgroundOpacity", "Background opacity (%)", 94, 0, 100),
    B.Texture("backgroundTexture", "Background texture"),
    B.Color("backgroundColor", "Background color", "", function()
        return NS.RGB(NS.QoLCardPalette.Style(NS.Suite.Config("lootToastFilter")).background)
    end),
    Number("minQuality", "Minimum item quality", 4, 0, 6),
    Choice("kindFilter", "Item type filter", 1,
        { "All matching items", "Mount items only", "Pet items only", "Mount and pet items" }),
    toastIDs,
    Number("scale", "Scale (%)", 100, 50, 200, 5),
    Choice("point", "Anchor on screen", 3, NS.AnchorLabels),
    B.FrameAnchor(),
    Number("x", "Horizontal position", -24, -4000, 4000),
    Number("y", "Vertical position", -162, -3000, 3000),
})
B.AddTextStyle(function(rule) B.Add("lootToastFilter", rule, "filtered_loot", "Filtered Loot Notice") end, "font", nil, 1)
for _, key in ipairs({ "font", "fontOutline", "fontRendering", "fontShadow" }) do
    NS.SuiteCatalog.lootToastFilter.rules[key].enableKey = "suiteFont"
end
for _, key in ipairs({ "point", "x", "y" }) do
    NS.SuiteCatalog.lootToastFilter.rules[key].hidden = true
end

B.Module("autoUprank", {
    title = "Auto-uprank (Forever)",
    description = "Update action slots when you learn a higher spell rank.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if not NS.Client.isForever then return false, "Auto-uprank is available only in Forever" end
        return C_SpellBook.IsSpellBookItemLowRank ~= nil and Enum.ActionBarSet ~= nil
    end,
})
-- Exceptions name exact ranks: the setter accepts only digits, spaces and commas.
local uprankExceptions = B.Tooltip(String("exceptSpellIDs", "Never replace these spell ranks", "", 600),
    "Spell IDs of exact ranks, separated by commas; Tooltip IDs shows a spell's ID on its tooltip.")
uprankExceptions.ids = true
uprankExceptions.help = "Slots with a listed rank keep it, also for Update placed spell ranks now."
B.Section("autoUprank", "auto_uprank", "New spell ranks", {
    B.Automation(Bool("replaceLowerRanks", "Also replace deliberately lower ranks", false)),
    Bool("report", "Report updated action slots", true),
    uprankExceptions,
})

B.Module("trainerLearnAll", {
    title = NS.Client.isForever and "Trainer budget" or "Learn all at trainer",
    description = NS.Client.isForever and "See the combined cost of available paid abilities at the trainer."
        or "Review the total cost, then learn available non-profession abilities at a trainer.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
})

if NS.Client.isForever then
    B.Section("trainerLearnAll", "trainer_budget", "Trainer budget", {
        B.Tooltip(Number("reserveSilver", "Gold to reserve (silver)", 0, 0, 100000), "0 = off."),
    })
end

B.Module("characterUpgradeWindow", {
    title = "Equipment window at upgrades",
    description = "Open your equipment window beside an item upgrade merchant and close only the window MSUF opened.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Item upgrade window is available only in Retail" end
        return true
    end,
})

B.Module("professionAppearance", {
    title = "Profession appearance remover",
    description = "Remove selected profession outfit auras outside combat; fishing is excluded.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife",
    available = function()
        if NS.Client.isForever then return false, "Profession appearance removal is available only in Retail" end
        return true
    end,
})
B.Section("professionAppearance", "profession_outfits", "Profession appearance remover", {
    Bool("alchemy", "Remove alchemy outfit", true),
    Bool("blacksmithing", "Remove blacksmithing outfit", true),
    Bool("cooking", "Remove cooking outfit", true),
    Bool("enchanting", "Remove enchanting outfit", true),
    Bool("engineering", "Remove engineering outfit", true),
    Bool("herbalism", "Remove herbalism outfit", true),
    Bool("inscription", "Remove inscription outfit", true),
    Bool("jewelcrafting", "Remove jewelcrafting outfit", true),
    Bool("mining", "Remove mining outfit", true),
    Bool("skinning", "Remove skinning outfit", true),
    Bool("tailoring", "Remove tailoring outfit", true),
    Bool("leatherworking", "Remove leatherworking outfit", true),
    Bool("orbDeception", "Remove Orb of Deception disguise"),
    B.Tooltip(Bool("holidayCostumes", "Remove Hallow's End costumes"), "Pirate, ninja and leper gnome costumes."),
    B.Tooltip(Bool("noggenfoggerSkeleton", "Remove Noggenfogger skeleton"), "Also removes its underwater breathing."),
})
local cosmeticIDs = B.Tooltip(String("cosmeticSpellIDs", "Extra cosmetic aura spell IDs to remove", "", 240),
    "Spell IDs separated by commas; Tooltip IDs shows an aura's spell ID on its tooltip.")
cosmeticIDs.ids = true
B.Add("professionAppearance", cosmeticIDs, "profession_outfits", "Profession appearance remover")
local vendorIDs = String("itemIDs", "Item IDs to offer for sale", "", 1600)
vendorIDs.ids = true
B.Section("lootVendorRules", "marked_sales", "Sell marked items", {
    vendorIDs,
    Number("maxQuality", "Highest allowed quality", 2, 0, 3),
    Bool("includeGear", "Allow equippable items"),
})

B.Module("combatLog", {
    title = "Automatic combat logging", available = function() return LoggingCombat ~= nil end,
    description = "Start the combat log in the instance types you choose.",
    optIn = true, automation = true, page = "suite_qualityOfLife",
})
B.Section("combatLog", "log_dungeons", "Dungeons", {
    Bool("dungeonNormal", "Normal dungeons"),
    Bool("dungeonHeroic", "Heroic dungeons"),
    Bool("dungeonMythic", "Mythic dungeons"),
    Bool("dungeonMythicPlus", "Mythic+ dungeons", true),
    Bool("dungeonTimewalking", "Timewalking dungeons"),
})
B.Section("combatLog", "log_raids", "Raids", {
    Bool("raidLFR", "Raid Finder"),
    Bool("raidNormal", "Normal raids", true),
    Bool("raidHeroic", "Heroic raids", true),
    Bool("raidMythic", "Mythic raids", true),
    Bool("raidTimewalking", "Timewalking raids"),
})
B.Section("combatLog", "log_other", "Other instances", {
    Bool("pvp", "Battlegrounds and arenas"),
    Bool("scenario", "Scenarios"),
    Bool("delve", "Delves"),
})
B.Section("combatLog", "log_exit", "When leaving", {
    Choice("stopPolicy", "After leaving selected content", 2,
        { "Stop immediately", "Stop after 30 seconds", "Leave logging on" }),
    Bool("chatNotice", "Show a chat message when MSUF changes logging"),
})
