local _, P = ...
-- The Bags page's homes (format: Menu/EditorHomes.lua): the rows of the flat list on the Bags and Bank
-- tabs and the sections each home's settings column shows. Data only, keyed on registry
-- part and setting keys (BagsRegistryData.lua); read when the page first lists its homes.
-- A setting of one part shown in another home's section is a "<home>/<Section>" rule there.
local RETAIL, FOREVER = not P.Suite.Client.isForever, P.Suite.Client.isForever

-- The part keys this client lists (a part of the other client only has no registry entry here).
local function Parts(...)
    local list = {}
    for index = 1, select("#", ...) do
        local key = select(index, ...)
        if key then list[#list + 1] = key end
    end
    return list
end

P.BagsHomesData = {
    tabs = { "bags", "Bags", "bank", "Bank" },
    homes = {
        -- The module's own switch is the Window home's first section (the row has none, as drawn).
        { key = "window", label = "Window", sub = "Size, columns, side panel, animation", tab = "bags",
            parts = { "window", "border", "buttons", "anchor" },
            sections = { "+Suite bags", "+Size", "+Window or side panel", "Colors", "Border", "Text", "Animation", "Clean up button" } },
        { key = "sorting", label = "Sorting and groups", sub = "By set, slot, expansion, list", tab = "bags",
            value = "inventoryView", parts = { "groups", "list" },
            sections = { "+How items are sorted", "+Groups", "List view" } },
        { key = "categories", label = "Categories", sub = "Which ones, your own", tab = "bags",
            parts = { "sidebar" }, sections = { "+Shown categories", "Sidebar" } },
        { key = "pinned", label = "Pinned items", tab = "bags", switch = "pinned",
            parts = { "pinned" }, sections = { "+Pinned items" } },
        { key = "recent", label = "Recent items", sub = "How long, amount", tab = "bags", switch = "recent",
            parts = { "recent" }, sections = { "+Recent items" } },
        { key = "slots", label = "Item slots", sub = "Border, empty slots, stacks", tab = "bags",
            parts = { "items", "itemCount" }, sections = { "+Borders", "+Empty slots and junk", "Stacks" } },
        -- Each mark is a tile with its switch; Stack count (the itemCount part's setting) shows under every tile.
        { key = "marks", label = "Marks on items", sub = "Item level, upgrade, transmog", tab = "bags", picker = true, sharedPart = "itemLevel",
            parts = Parts("itemLevel", "upgradeMarker", "transmog", RETAIL and "upgradeTrack", RETAIL and "bindBadge", "setName",
                RETAIL and "keystone", FOREVER and "petFood"),
            sections = { "+Item level", "+Stack count", "+Text color", "+Missing transmog" } },
        { key = "search", label = "Search bar", tab = "bags", switch = "search", parts = { "search" }, sections = {} },
        { key = "footer", label = "Free slots and gold", sub = "Session gold, currencies", tab = "bags", switch = "freeSlots",
            parts = { "freeSlots", "sessionGold" }, sections = { "+Gold this session" } },
        -- The currency strip is the finance part's element: a click on it opens this home with its picker.
        { key = "gold", label = "Gold history", sub = "All characters", tab = "bags", switch = "finance",
            parts = { "finance" }, sections = { "+Currencies", "Warband bank" } },
        { key = "reagent", label = "Reagent bag", sub = "In the bag or its own window", tab = "bags",
            parts = { "reagentWindow" }, sections = { "+Reagent bag" } },
        -- The inventory tools are groups of the same part (owner D4); a tool whose addon is off has no rows.
        { key = "bagButtons", label = "Blizzard bag buttons", tab = "bags", value = "bagBarVisibility", parts = { "tools" },
            sections = { "+Show the buttons", "Hide them when" } },
        { key = "bankWindow", label = "Bank window", sub = "Background, size, place", tab = "bank",
            parts = { "bank" }, sections = { "+Background" } },
        { key = "bankSorting", label = "Sorting and groups", sub = "Bank tabs, list, groups", tab = "bank",
            parts = { "bankItems" }, sections = { "+How bank items show", "List view", "+Groups" } },
        { key = "bankTransfer", label = "Transfer preview", tab = "bank", switch = "bankTransfer",
            parts = { "bankTransfer" }, sections = {} },
    },
    rules = {
        window = {
            ["Suite bags"] = "enabled",
            ["Size"] = "autoSizeWindow bagWheel",
            ["Window or side panel"] = "windowPresentation panelFullHeight",
            ["Colors"] = "look backgroundColor backgroundOpacity accentColor uiShape",
            ["Text"] = "font fontRendering fontOutline fontShadow fontShadowDistance fontShadowOpacity",
            ["Animation"] = "animationMode",
            ["sorting/How items are sorted"] = "inventoryView",
        },
        border = { ["Border"] = "backpackBorderStyle backpackBorderWidth backpackBorderOpacity backpackBorderColor" },
        buttons = { ["Clean up button"] = "sortDirection" },
        anchor = { ["Size"] = "keepResizeCorner" },
        groups = { ["Groups"] = "compactGroups holdGrid bagTools useSyndicator hideEmptyCategories groupEquipmentSets groupEquipmentSlots groupExpansions"
            .. " groupReagentTypes" },
        list = { ["List view"] = "listView listShowTrack listShowBinding listShowValue listShowType" },
        sidebar = {
            ["Shown categories"] = "category_myArmorSlot category_equipment category_consumables category_ammo"
                .. " category_reagents category_recipes category_quest category_junk category_professionGear"
                .. " category_collectibles category_containers",
            ["Sidebar"] = "collapseCategorySidebar",
        },
        pinned = { ["Pinned items"] = "showPinnedHint personalPins" },
        recent = { ["Recent items"] = "recentHours showRecentGains recentNewTypesOnly showRecentHint" },
        items = {
            ["Borders"] = "slotBorderWidth emptySlotBorderWidth",
            ["Empty slots and junk"] = "hideEmptySlots desaturateJunk desaturateInactiveQuestItems",
            ["Stacks"] = "stackSplitter",
            ["sorting/How items are sorted"] = "sortMode",
            ["reagent/Reagent bag"] = "combineReagentBag markReagentBagOrigin",
        },
        itemCount = { ["marks/Stack count"] = "mergeStacks itemCountColor" },
        itemLevel = { ["Item level"] = "qualityColor itemLevelColor" },
        upgradeTrack = { ["Text color"] = "upgradeTextColor" },
        setName = { ["Text color"] = "equipmentSetNameColor" },
        keystone = { ["Text color"] = "keystoneLevelColor keystoneDungeonColor" },
        transmog = { ["Missing transmog"] = "showTransmogBadges" },
        sessionGold = { ["Gold this session"] = "showSessionGold goldPeriod" },
        finance = { ["Currencies"] = "currencyIDs", ["Warband bank"] = "balanceGold keepGold" },
        tools = {
            ["Show the buttons"] = "bagBarVisibility",
            ["Hide them when"] = "bagBarHideMounted bagBarHideInVehicle bagBarHideResting bagBarHideNoTarget"
                .. " bagBarHideOutOfCombatNoTarget bagBarHideStealthed bagBarHideSolo bagBarHideInGroup",
        },
        bank = {
            ["Background"] = "bankBackground",
            ["marks/Item level"] = "showBankItemLevel",
        },
        bankItems = {
            ["How bank items show"] = "bankView showBankTabs bankHideEmptySlots",
            ["List view"] = "bankListView",
            ["Groups"] = "bankGroupEquipmentSlots bankGroupExpansions bankGroupReagentTypes",
        },
    },
}

-- The inventory tools' sections under the bag buttons, each only while its addon is on (BagsRegistryData
-- ToolGroups builds no group for a tool that is off); added once, when the page first lists its homes.
local TOOLS = {
    { "inventoryArchive", "Inventory archive", "enabled tooltips characters" },
    { "restockPlanner", "Stock targets", "enabled merchantPreview auction" },
    { "craftShopping", "Crafting shopping list", "enabled" },
    { "inventoryProtection", "Never sell items", "enabled sets" },
    { "lootVendorRules", "Sell marked items", "enabled itemIDs maxQuality includeGear" },
    { "cheapestItem", "Delete cheapest item", "enabled quality confirm keepEnchanting" },
    { "currencyGoals", "Currency goals", "enabled notifyGoal notifyCap capPercent" },
}
local toolsAdded = false

function P.BagsHomes()
    local data = P.BagsHomesData
    if toolsAdded then return data end
    toolsAdded = true
    local adapter, sections = P.BagsAdapter, nil
    for _, home in ipairs(data.homes) do
        if home.key == "bagButtons" then sections = home.sections end
    end
    for _, tool in ipairs(TOOLS) do
        local module, title = tool[1], tool[2]
        if not (adapter and adapter.ToolOff(module)) then
            local keys = {}
            for name in tool[3]:gmatch("%S+") do keys[#keys + 1] = module .. ":" .. name end
            sections[#sections + 1] = title
            data.rules.tools[title] = table.concat(keys, " ")
        end
    end
    return data
end
