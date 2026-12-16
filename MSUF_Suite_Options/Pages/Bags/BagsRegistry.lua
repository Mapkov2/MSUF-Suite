local _, P = ...
-- The Bags editor registry (Suite editor pattern v2): every setting the Bags
-- page shows or owns, in exactly one part and group. BagsRegistryData.lua holds the
-- rows (Menu/EditorRegistry.lua has the row format). Nothing here runs per
-- frame; the framework builds its indexes on the first lookup.
--
-- Keys: bare = a bags catalog rule; "<module>:<rule>" = a rule of another catalog
-- module the page owns (inventoryArchive, restockPlanner, craftShopping,
-- bankTransfer, currencyGoals; QoL: inventoryProtection, lootVendorRules,
-- cheapestItem); editor "tool:<module>" = P.BagsAdapter builds their rows on
-- that module. No scopes: every row applies to ALL. P.EditorShell.Register
-- makes the editor parts at load, so the menu search finds every setting.
-- Not parts of the bag window (owner D4): the tools and the Blizzard bag buttons are the groups of
-- ONE part, "Inventory tools" (a plain settings page: each tool's switch is the first row of its
-- group); the item marks, the search bar and the free slot count are checklist items (part field
-- checklist) of Item slots, the window and the Bank. Merged rows (one control for settings that
-- belong together) are the editors of P.MergedRows plus borderThickness (Bags.lua).
-- Bags flags beyond the shared set: editMode (screen position, also moved in
-- MSUF Edit Mode; X/Y as numbers in the preview's selection bar), keep (data
-- and position flags a part reset keeps), action = "resetPosition" (the
-- *Moved flag a "Reset position" chip writes false). P.BagsPreviewMeta names
-- the preview handles and what each grip, drag and size field writes.
-- Catalog gating (enableKey, requiresChoice) and P.Gates.bags stay the
-- source of greyed states; shared = "bank" marks settings the bank views use.
local function GroupTitles() return {
    "order", "Order and reagents", "use", "Using items", "cleanup", "Clean up", "grouping", "Grouping",
    "categories", "Built-in categories", "columns", "Columns", "currencies", "Currencies",
    "organisation", "Bank organisation", "archive", "Inventory archive", "stock", "Stock targets",
    "craftShopping", "Crafting shopping list", "protect", "Never sell items", "sale", "Sell marked items",
    "delete", "Delete cheapest item", "currencyGoals", "Currency goals", "bagBar", "Blizzard bag buttons",
    "bagBarHide", "Hide the bag buttons when",
} end

-- BEGIN REGISTRY TABLES
-- Old section ids (suite_bags_<id>; other pages by their full id) -> "part group".
local function LegacyTable() return {
    appearance = "window look",
    bagBar = "tools bagBar",
    bagBar_hideWhen = "tools bagBarHide",
    bagBar_shown = "tools bagBar",
    bags_module = "window shown",
    bank = "bankItems organisation",
    bank_checklist = "bankTransfer shown",
    bank_organisation = "bankItems organisation",
    bankTransfer_module = "bankTransfer shown",
    bankWindow = "bank look",
    categories = "sidebar categories",
    cheapestItem_delete = "tools delete",
    cheapestItem_shown = "tools delete",
    collections = "pinned shown",
    craftShopping = "tools craftShopping",
    craftShopping_module = "tools craftShopping",
    craftShopping_shown = "tools craftShopping",
    currency_goals = "tools currencyGoals",
    currencyGoals_module = "tools currencyGoals",
    currencyGoals_notices = "tools currencyGoals",
    currencyGoals_shown = "tools currencyGoals",
    finance = "finance shown",
    inventoryProtection_protect = "tools protect",
    inventoryProtection_shown = "tools protect",
    inventoryArchive = "tools archive",
    inventoryArchive_archive = "tools archive",
    inventoryArchive_module = "tools archive",
    inventoryArchive_shown = "tools archive",
    itemLevels = "itemLevel text",
    items_checklist = "upgradeMarker shown",
    listView = "list shown",
    look = "window look",
    lootVendorRules_sale = "tools sale",
    lootVendorRules_shown = "tools sale",
    organisation = "items order",
    reagentWindow = "reagentWindow size",
    restockPlanner = "tools stock",
    restockPlanner_module = "tools stock",
    restockPlanner_shown = "tools stock",
    restockPlanner_stock = "tools stock",
    ["suite_qualityOfLife:suite_qualityOfLife_cheapestItem_cheapestItem"] = "tools delete",
    ["suite_qualityOfLife:suite_qualityOfLife_cheapestItem_module"] = "tools delete",
    ["suite_qualityOfLife:suite_qualityOfLife_inventoryProtection_inventoryProtection"] = "tools protect",
    ["suite_qualityOfLife:suite_qualityOfLife_inventoryProtection_module"] = "tools protect",
    ["suite_qualityOfLife:suite_qualityOfLife_lootVendorRules_marked_sales"] = "tools sale",
    ["suite_qualityOfLife:suite_qualityOfLife_lootVendorRules_module"] = "tools sale",
    suite_qualityOfLife_cheapestItem_cheapestItem = "tools delete",
    suite_qualityOfLife_cheapestItem_module = "tools delete",
    suite_qualityOfLife_inventoryProtection_inventoryProtection = "tools protect",
    suite_qualityOfLife_inventoryProtection_module = "tools protect",
    suite_qualityOfLife_lootVendorRules_marked_sales = "tools sale",
    suite_qualityOfLife_lootVendorRules_module = "tools sale",
    ["tab:appearance"] = "window look",
    ["tab:bags"] = "window look",
    ["tab:bank"] = "bankItems organisation",
    ["tab:inventory"] = "items look",
    ["tab:layout"] = "window size",
    transmog = "transmog shown",
    window = "window size",
    window_checklist = "search shown",
} end
-- Dropped settings: none. Every rule the page shows or owns has a part (mapping.json).
local function DroppedTable() return {} end
-- Conditions a setting works under (its hint field holds the code).
local function HintTable() return {
    APPEARANCE = { kind = "override", text = "Reduced motion turns these animations off." },
    CATEGORIES = { kind = "override", text = "Items of a category that is off show under Other items." },
    FINANCE = { kind = "warning", text = "The history starts when this is on; earlier gold is not known." },
} end
-- END REGISTRY TABLES

P.EditorShell.Register("bags", {
    page = "suite_bags", prefix = "suite_bags_", global = "window",
    listGroups = {
        { id = "window", title = "Frame" },
        { id = "items", title = "Items" },
        { id = "layout", title = "Layout" },
        { id = "footer", title = "Footer" },
        { id = "windows", title = "Other windows" },
        { id = "tools", title = "Other settings" },
    },
    groupTitles = GroupTitles(),
    data = P.BagsRegistryData,
    legacy = LegacyTable, dropped = DroppedTable, hints = HintTable,
    homes = P.BagsHomes,
}, P.BagsAdapter)
