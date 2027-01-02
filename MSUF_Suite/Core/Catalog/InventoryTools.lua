local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local function Retail()
    if not NS.Client.isForever then return true end
    return false, "Available only in Retail"
end
local PAGES = { inventoryArchive = "suite_bags", restockPlanner = "suite_bags", craftShopping = "suite_bags", bankTransfer = "suite_bags" }
local function Module(id, title, description, retail, settings)
    B.Module(id, { title = title, description = description, optIn = true, defaultEnabled = false,
        page = PAGES[id] or "suite_qualityOfLife", available = retail and Retail or nil })
    B.Section(id, id, title, settings or {})
end
Module("inventoryArchive", "Inventory archive",
    "Search the last recorded bags and banks of your characters.", false, {
    B.Bool("tooltips", "Show recorded owner counts in item tooltips", true),
    B.Number("characters", "Maximum archived characters", 30, 5, 100, 5),
})
Module("restockPlanner", "Stock targets", "Set item quantities to keep in your bags and see missing amounts and recorded bank supplies.", false, {
    B.String("targets", "Stock target data", "", 12000),
    B.Bool("merchantPreview", "Show missing stock at merchants", true),
    B.Bool("auction", "Restock commodities at the auction house", false),
})
if NS.Client.isForever then NS.SuiteCatalog.restockPlanner.rules.auction.hidden = true end
Module("craftShopping", "Crafting shopping list",
    "Combine tracked recipe requirements for your chosen craft quantities.", true, {
    B.String("quantities", "Craft quantity data", "", 12000), B.String("choices", "Reagent choice data", "", 12000),
})
Module("inventoryProtection", "Never sell items", "Protect selected items and equipment sets from all Suite sale actions.", false, {
    B.String("items", "Protected item data", "", 12000), B.Bool("sets", "Protect items in equipment sets", true),
})
NS.SuiteCatalog.inventoryProtection.rules.sets.help =
    "With equipment sets, all equippable items are protected."
-- The highest quality Delete cheapest item offers (its "quality" choice).
NS.CheapestItemQuality = { POOR = 1, COMMON = 2, UNCOMMON = 3 }
Module("cheapestItem", "Delete cheapest item",
    "Review the cheapest stacks in a separate window and delete a chosen stack to make room in your bags.", false, {
    B.Choice("quality", "Highest quality to delete", NS.CheapestItemQuality.POOR, { "Poor", "Common", "Uncommon" }),
    B.Bool("confirm", "Ask before deleting Poor items", true),
    B.Bool("keepEnchanting", "Protect enchanting materials from deletion", true),
    B.String("keep", "Never delete item data", "", 2000),
})
NS.SuiteCatalog.cheapestItem.rules.keep.hidden = true
NS.SuiteCatalog.cheapestItem.rules.quality.help = "Stacks above Poor quality always ask before they are deleted."
Module("bankTransfer", "Bank transfer preview", "Review matching stacks and move one selected stack with each click while your bank is open.", false)
Module("mailReceipts", "Recently sent mail",
    "Review sent mail and check when incoming mail will expire.", false, {
        B.Number("expiryDays", "Warn about expiring mail (days, 0 = off)", 0, 0, 7),
    })
Module("mailTemplates", "Mail templates",
    "Prepare mail for your own characters with saved subjects and item quantities.", true, {
    B.String("templates", "Mail template data", "", 24000),
})
for id, keys in pairs({ restockPlanner = { "targets" }, craftShopping = { "quantities", "choices" },
    inventoryProtection = { "items" }, mailTemplates = { "templates" } }) do
    for i = 1, #keys do NS.SuiteCatalog[id].rules[keys[i]].hidden = true end
end
-- Each template names the character it mails to, so the data stays on this
-- client: ProfileIO resets personal rules in an export and a shared import.
NS.SuiteCatalog.mailTemplates.rules.templates.personal = true
