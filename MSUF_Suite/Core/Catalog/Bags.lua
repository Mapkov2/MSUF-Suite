local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_Bags")

-- The combined bag window and the item APIs exist on Retail and Forever. The
-- combinedBags setting may be missing from a client build; Blizzard's own
-- settings panel checks it the same way.
local function Available()
    local value = C_CVar.GetCVar("combinedBags")
    if not NS.Public(value) then
        return false, "The combined bag setting is protected on this client"
    end
    if type(value) ~= "string" then
        return false, "This client has no combined bag setting"
    end
    return true
end

B.Module("bags", {
    title = "Bags",
    description = "One combined bag window with item levels, categories and a list view.",
    core = true, page = "suite_bags", available = Available,
    conflicts = { "EllesmereUIBags", "ElvUI", "Bagnon", "BetterBags", "AdiBags", "ArkInventory", "Inventorian",
        "Baganator", "Combuctor", "LiteBag", "Bagnonium", "Baggins", "GW2_UI", "LUI",
        "NaowhForever_Bags" },
    cvars = { combinedBags = true },
    summary = "look windowScale windowMoved reagentWindowMoved showItemLevel itemLevelSize backgroundOpacity",
})

-- The choice values of the view and sorting settings below (each is its
-- label's position there); the Bags runtime names its modes through these.
NS.BagsAnimation = { OFF = 1, SIMPLE = 2, FULL = 3 }
NS.BagsPresentation = { WINDOW = 1, PANEL = 2 }
NS.BagsBorderStyle = { DEFAULT = 1, CUSTOM = 2 }
NS.BagsGoldPeriod = { SESSION = 1, TODAY = 2, BOTH = 3 }
NS.BagsView = { ALL = 1, BY_BAG = 2, CATEGORIES = 3, BLIZZARD_GRID = 4, SINGLE = 5, REAGENT_SECTION = 6 }
NS.BagsViewsWithReagents = { [NS.BagsView.SINGLE] = true, [NS.BagsView.REAGENT_SECTION] = true }
NS.BagsBarVisibility = { ALWAYS = 1, OUT_OF_COMBAT = 2, IN_COMBAT = 3, MOUSEOVER = 4, NEVER = 5 }
-- Unit-frame conditions that the secure macro parser can evaluate on both clients.
NS.BagsBarConditions = {
    { "bagBarHideMounted", "Mounted", "[mounted] hide" },
    { "bagBarHideInVehicle", "In vehicle", "[@player,unithasvehicleui] hide; [vehicleui] hide" },
    { "bagBarHideResting", "Resting", "[resting] hide" },
    { "bagBarHideNoTarget", "No target", "[@target,noexists] hide" },
    { "bagBarHideOutOfCombatNoTarget", "Out of combat and no target", "[nocombat,@target,noexists] hide" },
    { "bagBarHideStealthed", "Stealthed", "[stealth] hide" },
    { "bagBarHideSolo", "Solo", "[nogroup] hide" },
    { "bagBarHideInGroup", "In group", "[group] hide" },
}
local bagBarRules = {
    B.Choice("bagBarVisibility", "Show Blizzard bag buttons", NS.BagsBarVisibility.NEVER,
        { "Always", "Out of combat", "In combat", "Mouseover", "Never" }),
}
for _, condition in ipairs(NS.BagsBarConditions) do
    local rule = B.Bool(condition[1], condition[2], false)
    rule.requiresChoice = { key = "bagBarVisibility", values = { [1] = true, [2] = true, [3] = true, [4] = true } }
    bagBarRules[#bagBarRules + 1] = rule
end
B.Section("bags", "bagBar", "Blizzard bag buttons", bagBarRules)
function NS.BagsPhysicalOrder(config)
    local view = config.inventoryView
    return NS.Client.isForever and (view == NS.BagsView.ALL or NS.BagsViewsWithReagents[view] == true)
end
NS.BagsBankView = { TABS = 1, CHARACTER = 2, WARBANK = 3, CATEGORIES = 4 }
NS.BagsSortDirection = { BLIZZARD = 1, FROM_TOP = 2, FROM_BOTTOM = 3 }
-- The order of the Suite views' items (the "sortMode" setting).
NS.BagsSort = { NAME = 1, QUALITY = 2, ITEM_LEVEL = 3, TYPE = 4, EXPANSION = 5, STACK = 6, PRICE = 7 }

-- The organised bank covers Blizzard's own slots, which stay shown underneath:
-- its panel is always opaque, whichever color it takes. Dark panel is the
-- color it has always had; Match the bag window follows the bags' background
-- color (and so every look preset).
NS.BagsBankBackground = { DARK = 1, MATCH_BAGS = 2 }
NS.BagsBankDark = "0f1214"
function NS.BagsBankColor(config)
    if config.bankBackground == NS.BagsBankBackground.MATCH_BAGS then return config.backgroundColor end
    return NS.BagsBankDark
end

-- Bags first kept Blizzard's own item grid under a Suite surface; the Suite
-- inventory views came later. A profile saved before them keeps Blizzard's
-- grid until its player picks a Suite view; new profiles start with All items.
function NS.MigrateBagsInventoryView(modules)
    local bags = modules.bags
    if type(bags) == "table" and next(bags) ~= nil and bags.inventoryView == nil then
        bags.inventoryView = NS.BagsView.BLIZZARD_GRID
    end
end

-- Glow's old hover strip still caught clicks over its split bottom action bars.
-- Keep intentional button visibility, custom conditions and other layouts.
function NS.MigrateGlowBagBar(modules, db)
    local preset = db.resetPreset
    if type(preset) ~= "table" or preset.layout ~= "glow" then return end
    local overrides = preset.overrides
    if type(overrides) == "table" and (overrides.bags == false or overrides.actionbars == false) then return end
    local bags, bars = modules.bags, modules.actionbars
    local mode = NS.BagsBarVisibility
    if type(bags) ~= "table" or not bags.enabled or bags.bagBarVisibility ~= mode.MOUSEOVER
        or type(bars) ~= "table" or not bars.enabled or NS.AnchorPoints[bars.bar1Point] ~= "BOTTOM"
        or bars.bar1Point ~= bars.bar2Point or bars.bar1Y ~= bars.bar2Y
        or type(bars.bar1X) ~= "number" or bars.bar1X >= 0 or bars.bar2X ~= -bars.bar1X then return end
    local state = type(db.moduleState) == "table" and db.moduleState.bags
    local edited = type(state) == "table" and type(state.edited) == "table" and state.edited
    if edited and edited.bagBarVisibility then return end
    for _, condition in ipairs(NS.BagsBarConditions) do
        if bags[condition[1]] or edited and edited[condition[1]] then return end
    end
    bags.bagBarVisibility = mode.NEVER
end

NS.BagsLookPresets = {
    [1] = { backgroundColor = "0a1522", backgroundOpacity = 96, accentColor = "5794d2" },
    [2] = { backgroundColor = "151719", backgroundOpacity = 96, accentColor = "b9ab86" },
    [3] = { backgroundColor = "14181b", backgroundOpacity = 98, accentColor = "9f8960" },
    [5] = { backgroundColor = "101010", backgroundOpacity = 96, accentColor = "e6ecf2" },
}
NS.BagsLookPresets[6] = B.ClassPreset(NS.BagsLookPresets[5], { accentColor = "accent" })
NS.BagsLookVisualKeys = { backgroundColor = true, backgroundOpacity = true, accentColor = true }
NS.SuiteCatalog.bags.look = {
    key = "look", presets = NS.BagsLookPresets, visualKeys = NS.BagsLookVisualKeys,
    custom = 4, global = true,
}
local initial = NS.BagsLookPresets[NS.Client.isForever and 3 or 2]
B.Section("bags", "look", "Choose a look", {
    B.Choice("look", "Style preset", NS.Client.isForever and 3 or 2,
        { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Custom", "Clean Modern", "Class Style" }),
})
B.Section("bags", "appearance", "Window appearance", {
    B.Color("backgroundColor", "Background color", initial.backgroundColor),
    B.Number("backgroundOpacity", "Background opacity (%)", initial.backgroundOpacity, 0, 100, 1),
    B.Color("accentColor", "Accent color", initial.accentColor),
    B.Choice("backpackBorderStyle", "Backpack border", NS.BagsBorderStyle.DEFAULT, { "Default", "Custom" }),
    B.Color("backpackBorderColor", "Border color", "101010"),
    B.Tooltip(B.Number("backpackBorderWidth", "Thickness", 1, 0, 4, 1), "0 = skin border, -1 = no border."),
    B.Number("backpackBorderOpacity", "Border opacity (%)", 100, 0, 100, 1),
    B.Number("slotBorderWidth", "Item slot border thickness", 1, 0, 4, 1),
    B.Number("emptySlotBorderWidth", "Empty slot border thickness", 1, 0, 4, 1),
    B.Choice("animationMode", "Bag animations", NS.BagsAnimation.SIMPLE, { "Off", "Simple", "Full" }),
})

B.Section("bags", "itemLevels", "Item levels", {
    B.Bool("showItemLevel", "Show item levels on equipment", true),
    B.Bool("showBankItemLevel", "Show item levels in the bank", true),
    B.Bool("showBindBadge", "Show BoE and Warbound badges on items"),
    B.Number("itemLevelSize", "Item level text size", 12, 8, 20),
    B.Bool("qualityColor", "Color item levels by quality", true),
    B.Color("itemLevelColor", "Item level", "ffffff"),
    B.Color("itemCountColor", "Stack count", "ffffff"),
    B.Color("upgradeTextColor", "Upgrade rank", "ffffff"),
    B.Color("equipmentSetNameColor", "Equipment set", "ffffff"),
    B.Color("keystoneLevelColor", "Keystone level", "ffffff"),
    B.Color("keystoneDungeonColor", "Dungeon name", "ffffff"),
    B.Font("font", "Font"),
    B.Choice("fontRendering", "Font rendering", NS.FontRendering.SLUG, { "Smooth", "Sharp / pixel", "Slug" }),
    B.Choice("fontOutline", "Text outline", 1, { "Outline", "Thick outline", "None" }),
    B.Bool("fontShadow", "Text shadow"),
    B.Number("fontShadowOpacity", "Shadow opacity (%)", 100, 20, 100, 5),
    B.Choice("fontShadowDistance", "Shadow distance", 1, { "1", "2" }),
})
B.LinkFontShadow(NS.SuiteCatalog.bags.rules)

B.Section("bags", "transmog", "Transmog collection", {
    B.Bool("showTransmogStatus", "Show transmog status in item tooltips"),
    B.Tooltip(B.Bool("showTransmogBadges", "Mark missing transmog on items", true),
        "\"!\" = appearance missing, \"+\" = appearance known but this source missing."),
})

B.Section("bags", "window", "Combined bag window", {
    B.Choice("windowPresentation", "Bag presentation", NS.BagsPresentation.PANEL, { "Compact window", "Side panel" }),
    B.Bool("hideSearchBar", "Hide Search Bar"),
    B.Bool("panelFullHeight", "Use full screen height", false),
    B.Bool("showSessionGold", "Show gold summary", true),
    B.Number("windowScale", "Window size", 1, 0.65, 1.5, 0.01),
    B.Bool("windowMoved", "Use custom window position", false),
    B.Bool("keepResizeCorner", "Keep the nearest corner in place on resize", false),
    B.Number("windowX", "Horizontal position", 0, -16384, 16384),
    B.Number("windowY", "Vertical position", 0, -16384, 16384),
})
B.Section("bags", "organisation", "Inventory organisation", {
    B.Choice("inventoryView", "Default inventory view", NS.BagsView.ALL, {
        "All items", "By bag", "Categories", "Blizzard grid", "One bag",
        NS.Client.isForever and "One bag, reagent bag and keyring" or "One bag with reagent section",
    }),
    B.Bool("collapseCategorySidebar", "Collapse category sidebar"),
    B.Bool("combineReagentBag", "Combine reagent bag with backpack"),
    B.Bool("markReagentBagOrigin", "Mark items stored in the reagent bag", false),
    B.Choice("sortMode", "Sort items by", NS.BagsSort.NAME,
        { "Name", "Quality", "Item level", "Type", "Expansion", "Stack count", "Vendor price" }),
    B.Number("inventoryColumns", "Items per row", 12, 8, 20),
    B.Number("inventoryRows", "Visible rows", 10, 4, 16),
    B.Bool("autoSizeWindow", "Fit window to contents", true),
    B.Bool("bagWheel", "Scroll bags with the mouse wheel", false),
    B.Bool("compactGroups", "Place small groups side by side", true),
    B.Bool("hideEmptySlots", "Hide empty slots"),
    B.Bool("hideEmptyCategories", "Hide empty categories", true),
    B.Bool("mergeStacks", "Combine identical stacks visually"),
    B.Choice("sortDirection", "Native bag sorting direction", 1, { "Blizzard setting", "Fill from the top", "Fill from the bottom" }),
    B.Bool("stackSplitter", "Stack split presets and automatic splitting", true),
    B.Bool("desaturateJunk", "Desaturate junk items"),
    B.Bool("desaturateInactiveQuestItems", "Gray out inactive quest items", true),
    B.Bool("holdGrid", "Keep grid positions when removing items", false),
    B.Bool("bagTools", "Show quick actions and item locks", false),
    B.Bool("useSyndicator", "Show Syndicator inventories", false),
    B.Bool("groupEquipmentSets", "Group equipment by set", true),
    B.Bool("groupEquipmentSlots", "Group equipment by slot", true),
    B.Bool("groupExpansions", "Group by expansion"),
    B.Bool("groupReagentTypes", "Group reagents by material type"),
    B.Bool("showEquipmentSetNames", "Show equipment set names"),
    B.Number("equipmentSetNameSize", "Equipment set name text size", 9, 7, 16),
    B.Bool("showUpgradeTrack", "Show upgrade track and rank"),
    B.Bool("showPetFood", "Mark food your hunter pet can eat"),
    B.Number("upgradeTextSize", "Upgrade rank text size", 9, 7, 16),
    B.Bool("showFreeSlots", "Show the free slot count", true),
    B.Bool("showUpgradeMarker", "Mark items that beat what you wear"),
    B.Bool("showKeystoneDetails", "Show keystone level and dungeon", true),
    B.Number("keystoneLevelSize", "Keystone level text size", 16, 8, 24),
    B.Number("keystoneDungeonSize", "Dungeon abbreviation text size", 9, 7, 16),
    B.Number("itemCountSize", "Item count text size", 12, 8, 20),
    B.String("customCategories", "Custom category data", "", 16000),
})
-- The list presentation of the Suite bag and organised bank views
-- (MSUF_Suite_Bags/ListView.lua). Rows keep Blizzard's item buttons; a click
-- on a column title sorts and is kept in the module state, not here.
B.Section("bags", "listView", "List view", {
    B.Bool("listView", "Show bag items as a sortable list"),
    B.Bool("bankListView", "Show bank items as a sortable list"),
    B.Bool("listShowTrack", "Upgrade track column", true),
    B.Bool("listShowBinding", "Binding column", true),
    B.Bool("listShowValue", "Vendor value column", true),
    B.Bool("listShowType", "Item type column"),
    B.String("listColumnOrder", "List column order", "", 80),
})
B.Section("bags", "categories", "Built-in categories", {
    B.Bool("category_myArmorSlot", "My Armor Slot", true),
    B.Bool("category_equipment", "Equipment category", true),
    B.Bool("category_consumables", "Consumables category", true),
    B.Bool("category_ammo", "Ammunition category", true),
    B.Bool("category_reagents", "Reagents category", true),
    B.Bool("category_recipes", "Recipes category", true),
    B.Bool("category_quest", "Quest items category", true),
    B.Bool("category_junk", "Junk category", true),
    B.Bool("category_professionGear", "Profession gear category"),
    B.Bool("category_collectibles", "Collectibles category"),
    B.Bool("category_containers", "Containers category"),
})
B.Section("bags", "finance", "Gold and currencies", {
    B.Automation(B.Tooltip(B.Bool("balanceGold", "Balance gold when opening the bank", false),
        "Deposits excess gold and withdraws missing gold from the Warband bank.")),
    B.Number("keepGold", "Gold to keep on this character", 10000, 1, 9999999),
    B.Bool("showGoldHistory", "Record gold history and character balances", true),
    B.Choice("goldPeriod", "Gold display period", NS.BagsGoldPeriod.SESSION, { "Since login", "Today", "Since login and today" }),
    B.String("currencyIDs", "Currency IDs (up to 8, separated by commas)", "", 120),
})
B.Section("bags", "collections", "Pinned and recent items", {
    B.Bool("showPinned", "Show pinned items", true),
    B.Bool("showRecent", "Show recent items", true),
    B.Bool("personalPins", "Separate pins per character", false),
    B.Bool("showPinnedHint", "Show pinned item hints", true),
    B.Bool("showRecentHint", "Show recent item hints", true),
    B.Tooltip(B.Bool("recentNewTypesOnly", "Skip stacks I already carry", false),
        "More of a stackable item you already carry does not count as a recent item."),
    B.Bool("showRecentGains", "Show the amount picked up", false),
    B.Number("recentHours", "Keep recent items for (hours)", 24, 1, 168),
})
NS.SuiteCatalog.bags.rules.keepGold.enableKey = "balanceGold"
if NS.Client.isForever then
    for _, key in ipairs({ "keepGold", "balanceGold", "useSyndicator" }) do NS.SuiteCatalog.bags.rules[key].hidden = true end
end
B.Section("bags", "bank", "Bank organisation", {
    B.Choice("bankView", "Default bank view", 1, { "Bank tabs", "Combined bank", "Combined warbank", "Bank categories" }),
    B.Bool("bankGroupExpansions", "Group bank items by expansion"),
    B.Bool("bankGroupEquipmentSlots", "Group bank equipment by slot", true),
    B.Bool("bankGroupReagentTypes", "Group bank reagents by material type", true),
    B.Bool("bankHideEmptySlots", "Hide empty bank slots"),
    B.Bool("showBankTabs", "Show individual bank tabs in the sidebar", true),
})
B.Section("bags", "bankWindow", "Bank window", {
    B.Choice("bankBackground", "Bank background", NS.BagsBankBackground.DARK, { "Dark panel", "Same as bag window" }),
    B.Number("bankWindowScale", "Bank window size", 1, 0.65, 1.5, 0.01),
    B.Bool("bankWindowMoved", "Use custom bank window position", false),
    B.Number("bankWindowX", "Horizontal position", 0, -16384, 16384),
    B.Number("bankWindowY", "Vertical position", 0, -16384, 16384),
})
B.Section("bags", "reagentWindow", "Reagent bag window", {
    B.Bool("reagentWindowMoved", "Use custom reagent bag position", false),
    B.Number("reagentWindowX", "Horizontal position", 0, -16384, 16384),
    B.Number("reagentWindowY", "Vertical position", 0, -16384, 16384),
})

local rules = NS.SuiteCatalog.bags.rules
local customBorder = { key = "backpackBorderStyle", values = { [NS.BagsBorderStyle.CUSTOM] = true } }
rules.backpackBorderColor.requiresChoice = customBorder
rules.backpackBorderOpacity.requiresChoice = customBorder
rules.markReagentBagOrigin.hidden = NS.Client.isForever
rules.recentNewTypesOnly.enableKey = "showRecent"
rules.showRecentGains.enableKey = "showRecent"
rules.combineReagentBag.requiresChoice = { key = "inventoryView", values = {
    [NS.BagsView.ALL] = true, [NS.BagsView.BY_BAG] = true, [NS.BagsView.CATEGORIES] = true,
} }
rules.category_ammo.hidden = not NS.Client.isForever
rules.showPetFood.hidden = true
if NS.Client.isForever then
    local _, playerClass = UnitClass("player")
    rules.showPetFood.hidden = not NS.Public(playerClass) or playerClass ~= "HUNTER"
end
local suiteViews = { key = "inventoryView", values = {
    [NS.BagsView.ALL] = true, [NS.BagsView.BY_BAG] = true, [NS.BagsView.CATEGORIES] = true, [NS.BagsView.SINGLE] = true,
    [NS.BagsView.REAGENT_SECTION] = true,
} }
rules.desaturateInactiveQuestItems.requiresChoice = suiteViews
rules.bagWheel.requiresChoice = suiteViews
-- The bank views and the bank window exist on Retail only.
for _, key in ipairs({ "bankWindowScale", "bankWindowMoved", "bankWindowX", "bankWindowY" }) do
    rules[key].hidden = NS.Client.isForever
end
-- These only act in the Categories view, so the menu greys them in the others.
-- category_*, groupEquipmentSets and hideEmptyCategories are read by the bank's
-- category view too (BankInventory.lua copies them); Pages/Bags.lua gates those.
local categoriesOnly = { key = "inventoryView", values = { [NS.BagsView.CATEGORIES] = true } }
rules.collapseCategorySidebar.requiresChoice = categoriesOnly
for _, key in ipairs({ "groupEquipmentSlots", "groupExpansions", "groupReagentTypes" }) do
    rules[key].requiresChoice = categoriesOnly
end
local bankCategoriesOnly = { key = "bankView", values = { [NS.BagsBankView.CATEGORIES] = true } }
for _, key in ipairs({ "bankGroupEquipmentSlots", "bankGroupExpansions", "bankGroupReagentTypes" }) do
    rules[key].requiresChoice = bankCategoriesOnly
end
rules.panelFullHeight.requiresChoice = { key = "windowPresentation", values = { [NS.BagsPresentation.PANEL] = true } }
-- The bag list replaces a Suite grid; Blizzard's own grid has none.
rules.listView.requiresChoice = { key = "inventoryView", values = {
    [NS.BagsView.ALL] = true, [NS.BagsView.BY_BAG] = true, [NS.BagsView.CATEGORIES] = true, [NS.BagsView.SINGLE] = true,
    [NS.BagsView.REAGENT_SECTION] = true,
} }
rules.bankListView.requiresChoice = { key = "bankView", values = {
    [NS.BagsBankView.CHARACTER] = true, [NS.BagsBankView.WARBANK] = true, [NS.BagsBankView.CATEGORIES] = true,
} }
-- Upgrade tracks are read from C_Item.GetItemUpgradeInfo on Retail only.
rules.listShowTrack.hidden = NS.Client.isForever
rules.showUpgradeTrack.hidden = NS.Client.isForever
rules.upgradeTextSize.hidden = NS.Client.isForever
rules.listColumnOrder.hidden = true
rules.showKeystoneDetails.hidden = NS.Client.isForever
rules.keystoneLevelSize.hidden = NS.Client.isForever
rules.keystoneDungeonSize.hidden = NS.Client.isForever
rules.equipmentSetNameSize.enableKey = "showEquipmentSetNames"
rules.upgradeTextSize.enableKey = "showUpgradeTrack"
rules.keystoneLevelSize.enableKey = "showKeystoneDetails"
rules.keystoneDungeonSize.enableKey = "showKeystoneDetails"
rules.itemLevelColor.disabledBy = "qualityColor"
for _, name in ipairs({ "upgradeText", "equipmentSetName", "keystoneLevel", "keystoneDungeon" }) do
    local source, color = rules[name .. "Size"], rules[name .. "Color"]
    color.hidden, color.enableKey = source.hidden, source.enableKey
end
rules.customCategories.hidden = true
rules.recentHours.enableKey = "showRecent"
rules.showTransmogBadges.enableKey = "showTransmogStatus"
rules.showBindBadge.hidden = NS.Client.isForever
