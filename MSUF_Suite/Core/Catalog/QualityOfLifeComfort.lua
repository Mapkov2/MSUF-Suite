local _, NS = ...
local Tooltips = NS.CatalogBuild.ForAddon("MSUF_Suite_Tooltips")
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local Forever = NS.CatalogBuild.Forever
local function Retail()
    if not NS.Client.isForever then return true end
    return false, "Available only in Retail"
end
B.Module("questRewardValue", {
    title = "Quest reward value",
    description = "Mark the reward choice with the highest vendor value, including its stack size.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Forever,
})
B.Section("questRewardValue", "quest_reward_value", "Quest reward value", {})
Tooltips.Module("auctionPriceTooltip", {
    title = "Auction house price comparison",
    description = "Show auction and vendor prices and the net cost of replacing your equipped item.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Forever,
}).rules.enabled.label = "Auction price"
B.Section("auctionPriceTooltip", "auction_price_tooltip", "Auction house price comparison", {})
B.Module("mailRecipients", {
    title = "Mail recipients",
    description = "Remember characters you visit and list them beside the mail window.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Retail,
})
B.Section("mailRecipients", "mail_recipients", "Mail recipients", {
    B.Choice("sort", "Recipient order", 1, { "Name", "Level", "Recently visited" }),
    B.Number("minimumLevel", "Minimum character level", 1, 1, 100),
    B.Number("rows", "Visible recipients", 8, 3, 16),
    B.Bool("showHidden", "Show hidden recipients"),
})
B.Module("groupFinderTools", {
    title = "Group Finder panel",
    description = "Filters beside Premade Groups, leader scores and group marks on listings, and Mythic+ statistics.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Retail,
    conflicts = { "PremadeGroupsFilter" },
})
B.Section("groupFinderTools", "group_finder_tools", "Search filters", {
    B.Bool("filters", "Show saved filter controls", true),
    B.Choice("difficulty", "Dungeon difficulty", 1, { "All difficulties", "Normal", "Heroic", "Mythic", "Mythic+" }),
    B.Number("minimumRating", "Minimum leader rating", 0, 0, 5000, 50),
    B.String("activities", "Dungeon activity group IDs (empty: all)", "", 400),
    B.Bool("needsRole", "Require room for your selected roles", true),
    B.Bool("hasTank", "Require a tank", true), B.Bool("hasHealer", "Require a healer", true),
    B.Bool("battleRes", "Require a battle res", true), B.Bool("bloodlust", "Require Bloodlust", true),
    B.Bool("needsMyClass", "No other player of my class", true),
    B.Bool("listingMarks", "Show leader score and group marks on listings", true),
})
B.Section("groupFinderTools", "group_finder_statistics", "Application statistics", {
    B.Bool("statistics", "Count Mythic+ applications", true),
    B.Choice("scope", "Statistics scope", 1, { "Session", "Character", "Account" }),
})
B.Module("bonusRollConfirm", {
    title = "Bonus roll protection",
    description = "Hold Shift when clicking Roll or Pass on the bonus roll prompt outside combat.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Retail,
})
B.Section("bonusRollConfirm", "bonus_roll", "Bonus roll protection", {})
B.Module("dialogKeys", {
    title = "Quest dialog keys",
    description = "Use the keyboard to advance NPC dialogs and choose rewards outside combat.",
    optIn = true, defaultEnabled = false, page = "suite_qualityOfLife",
})
B.Section("dialogKeys", "dialog_keys", "Quest dialog keys", {
    B.Tooltip(B.Bool("useSpace", "Use Space to advance dialog", true),
        "Set Advance NPC dialogue in Keybindings > MSUF Suite to use a different key."),
    B.Bool("numberChoices", "Use number keys for dialog and reward choices", true),
})
B.Module("fishingComfort", {
    title = "Fishing comfort",
    description = "A secure fishing key with optional rod, lure and a temporary sound profile.",
    optIn = true, automation = true, defaultEnabled = false, page = "suite_qualityOfLife", available = Forever,
    cvars = { Sound_MusicVolume = true, Sound_AmbienceVolume = true, Sound_SFXVolume = true },
})
B.Section("fishingComfort", "fishing_comfort", "Fishing comfort", {
    B.String("rod", "Fishing rod item ID (empty: equipped rod)", "", 12),
    B.String("lure", "Lure item ID (separate key binding)", "", 12),
    B.Bool("sameKeyInteract", "Use the Fishing key to interact during a cast"),
    B.Bool("bobberHint", "Show when the Fishing key can reel in"),
    B.Bool("audio", "Use fishing sound profile during your cast"),
    B.Tooltip(B.Bool("warnInInstance", "Warn about an equipped rod in instances", true),
        "Warns when you enter an instance with a fishing rod equipped."),
    B.Number("music", "Fishing music volume (%)", 10, 0, 100, 5),
    B.Number("ambience", "Fishing ambience volume (%)", 20, 0, 100, 5),
    B.Number("effects", "Fishing effects volume (%)", 100, 0, 100, 5),
})

NS.SuiteCatalog.fishingComfort.rules.bobberHint.enableKey = "sameKeyInteract"
NS.SuiteCatalog.fishingComfort.rules.rod.hidden = true
NS.SuiteCatalog.fishingComfort.rules.lure.hidden = true
NS.SuiteCatalog.groupFinderTools.rules.activities.hidden = true
NS.AddQoLVisualStyle("mailRecipients", "mail_recipients", "Mail recipients")
NS.AddQoLVisualStyle("groupFinderTools", "group_finder_tools", "Search filters")
