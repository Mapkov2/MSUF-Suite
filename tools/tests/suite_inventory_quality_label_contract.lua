-- The quality tiers of a reagent are separate items with one name; the client tells them apart by an
-- icon only (Blizzard_AuctionHouseTableBuilder.lua). The item lists have to show it, or a player cannot
-- know which tier is chosen, stocked or bought.
local root = assert(arg[1], "repository root required")
local F = dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua")
local checks = 0
local function eq(actual, expected, label)
    checks = checks + 1
    assert(actual == expected, label .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local LOW, MID, HIGH, CLOTH, WOOL, BAR = 210930, 210931, 210932, 2589, 2592, 50
local TIERS = { [LOW] = 1, [MID] = 2, [HIGH] = 3 }

local function World(forever)
    local E = F.New(root, forever)
    local W = { E = E, S = E.S, reads = 0,
        names = { [LOW] = "Bismuth", [MID] = "Bismuth", [HIGH] = "Bismuth", [CLOTH] = "Linen Cloth", [WOOL] = "Wool Cloth", [BAR] = "Bismuth Bar" } }
    C_Item.GetItemNameByID = function(id) return W.names[id] end
    C_Item.RequestLoadItemDataByID = function() end
    -- nil for an item without a reagent quality, which is every item here on WoW Forever.
    C_TradeSkillUI.GetItemReagentQualityInfo = function(id)
        W.reads = W.reads + 1
        if W.secret then return E.secret end
        local tier = not forever and TIERS[id]
        if not tier then return nil end
        return { quality = tier, iconChat = "Professions-ChatIcon-Quality-Tier" .. tier }
    end
    local create = E.S.CreateFrame
    E.S.CreateFrame = function(...)
        local frame = create(...)
        function frame:UnregisterEvent(event) self.events[event] = nil end
        return frame
    end
    E.S.Debounce = function(_, fn) return { Request = fn } end
    function W.Window(owner)
        for _, frame in ipairs(E.frames) do if frame.owner == owner and frame.actions then return frame end end
        error("no list window is open for the owner")
    end
    function W.Texts(window)
        local texts = {}
        for i, button in ipairs(window.buttons) do if button:IsShown() then texts[i] = button.text:GetText() end end
        return texts
    end
    return W
end
-- What the player reads: every icon becomes its tier.
local function Read(text) return (text:gsub("|A:Professions%-ChatIcon%-Quality%-Tier(%d)[^|]*|a", "<%1>")) end
local function Lines(texts)
    local lines = {}
    for i = 1, #texts do lines[i] = Read(texts[i]) end
    return table.concat(lines, "\n")
end
local function Slot(count, ...)
    local reagents = {}
    for i = 1, select("#", ...) do reagents[i] = { itemID = (select(i, ...)) } end
    return { required = true, quantityRequired = count, variableQuantities = {}, reagents = reagents }
end

-- Crafting shopping list, Retail only: choose a tier for each recipe and read it back everywhere.
local W = World(false)
local E = W.E
E.recipes = { 101, 102, 103 }
E.schematics[101] = { name = "Sword", reagentSlotSchematics = { Slot(20, LOW, MID, HIGH) } }
E.schematics[102] = { name = "Belt", reagentSlotSchematics = { Slot(20, LOW, MID, HIGH), Slot(1, BAR) } }
E.schematics[103] = { name = "Bandage", reagentSlotSchematics = { Slot(2, CLOTH, WOOL) } }
local craft = E:Start("craftShopping", { quantities = "", choices = "" })
craft:Open()
local window = W.Window(craft)
local function Choose(row, option)
    window.tabs[3]:Click(); window.buttons[row]:Click(); window.actions[2]:Click()
    local labels = {}
    for i, entry in ipairs(E.menu) do labels[i] = entry[1] end
    E.menu[option][2]()
    return Lines(labels)
end
eq(Choose(1, 3), "Bismuth <1>\nBismuth <2>\nBismuth <3>", "the choice does not tell the tiers apart")
Choose(2, 1)
eq(Choose(4, 2), "Linen Cloth\nWool Cloth", "materials without a quality keep their plain name")
eq(craft.config.choices, "101:0:1=210932\n102:0:1=210930\n103:0:1=2592", "the chosen tiers are stored")
eq(Lines(W.Texts(window)), "Sword — Bismuth <3> × 20\nBelt — Bismuth <1> × 20\nBelt — Bismuth Bar × 1\nBandage — Wool Cloth × 2",
    "the material rows do not show the chosen tier")
window.tabs[1]:Click()
eq(Lines(W.Texts(window)), "Bismuth <1> — need 20, missing 20\nBismuth <3> — need 20, missing 20\n"
    .. "Bismuth Bar — need 1, missing 1\nWool Cloth — need 2, missing 2", "the shopping rows do not show or sort the tiers")
E:Item(0, 1, HIGH, 5)
E.bags[0][2] = E.secret
E:Emit(craft, "BAG_UPDATE_DELAYED")
eq(Read(W.Texts(window)[2]), "Bismuth <3> — need 20, bag quantity unavailable", "unreadable bags lose the tier")
E.bags = {}

-- The icon is no text: a search finds names, never the markup.
local function Found(tab, query)
    window.tabs[tab]:Click()
    window.search:SetText(query)
    local count = #window.filtered
    window.search:SetText("")
    return count
end
for _, tab in ipairs({ 1, 3 }) do
    eq(Found(tab, "quality"), 0, "the search matches the icon's markup in tab " .. tab)
    eq(Found(tab, "bismuth"), 3, "the search finds a material by its name in tab " .. tab)
end
eq(Found(1, "210930"), 1, "the shopping search finds an item ID")
eq(Found(3, "bismuth × 20"), 2, "the material search finds the text of a row")
eq(Found(3, "belt"), 2, "the material search finds a recipe")

-- A repaint asks the client nothing it has already answered.
craft.tab = "shopping"
craft:Rows()
local reads = W.reads
craft:Rows()
craft.tab = "materials"
craft:Rows()
eq(W.reads, reads, "a repaint read the quality of a known item again")

-- The window folds accented and Cyrillic capitals in the typed text; the filter has to fold the row the same way.
W = World(false)
E = W.E
W.names[CLOTH] = "Öl der Tiefen"
E.recipes, E.schematics[101] = { 101 }, { name = "Ледяной меч", reagentSlotSchematics = { Slot(2, CLOTH) } }
craft = E:Start("craftShopping", { quantities = "", choices = "" })
craft:Open()
window = W.Window(craft)
for _, case in ipairs({ { 1, "Öl" }, { 1, "öl" }, { 2, "Ледяной" }, { 2, "ледяной" }, { 3, "Öl" }, { 3, "ледяной" } }) do
    eq(Found(case[1], case[2]), 1, "the search misses " .. case[2] .. " in tab " .. case[1])
end

-- An item the client has not loaded shows its number, then its name and tier.
W = World(false)
E = W.E
E.recipes, E.schematics[101] = { 101 }, { name = "Sword", reagentSlotSchematics = { Slot(20, LOW, MID, HIGH) } }
W.names[HIGH] = nil
craft = E:Start("craftShopping", { quantities = "", choices = "101:0:1=" .. HIGH })
eq(craft:Rows()[1].label, "Item 210932 — need 20, missing 20", "an unloaded item shows its number")
W.names[HIGH], W.secret = "Bismuth", true
eq(craft:Rows()[1].label, "Bismuth — need 20, missing 20", "an unreadable quality leaves the plain name")
W.secret = nil
eq(Read(craft:Rows()[1].label), "Bismuth <3> — need 20, missing 20", "the tier is missing after the item data arrived")

-- The other lists of chosen items, on both clients.
for _, forever in ipairs({ false, true }) do
    W = World(forever)
    E = W.E
    local where = forever and "Forever: " or "Retail: "
    local function Same(texts, expected, label)
        eq(Lines(texts), forever and expected:gsub(" <%d>", "") or expected, where .. label)
    end
    E:Item(0, 1, HIGH, 5); E:Item(0, 2, LOW, 2); E:Item(0, 3, BAR, 1)
    local restock = E:Start("restockPlanner", { targets = HIGH .. "=7\n" .. LOW .. "=7", merchantPreview = false })
    restock:Open()
    window = W.Window(restock)
    Same(W.Texts(window), "Bismuth <1> — missing 5\nBismuth <3> — missing 2", "the stock targets do not tell the tiers apart")
    window.search:SetText("quality")
    eq(#window.filtered, 0, where .. "the stock search matches the icon's markup")
    window.search:SetText("")
    window.actions[1]:Click()
    Same(W.Texts(window), "Bismuth <1> — target 7, in bags 2\nBismuth <3> — target 7, in bags 5", "the target editor does not tell the tiers apart")
    window.actions[1]:Click()
    Same(W.Texts(window), "Bismuth <1>\nBismuth <3>\nBismuth Bar", "the item picker does not tell the tiers apart")
    window.search:SetText("quality")
    eq(#window.filtered, 0, where .. "the picker search matches the icon's markup")
    window.search:SetText("")
    E.bags[0][4] = E.secret
    Same({ restock:Rows()[1].label }, "Bismuth <1> — bag quantity unavailable", "unreadable bags lose the tier of a stock target")
    E.bags[0][4] = nil

    local protection = E:Start("inventoryProtection", { items = HIGH .. "=1\n" .. LOW .. "=1", sets = false })
    protection:Open()
    Same(W.Texts(W.Window(protection)), "Bismuth <1>\nBismuth <3>", "the protected items do not tell the tiers apart")

    if not forever then
        local mail = E:Start("mailTemplates", { templates = assert(E.NS.InventoryLists.EncodeTemplates({
            { name = "Mats", recipient = "Beta-Realm", subject = "Mats", items = HIGH .. "=4\n" .. LOW .. "=4" } })) })
        mail.selected, mail.preview = 1, true
        local rows = mail:Rows()
        Same({ rows[1].label, rows[2].label }, "Bismuth <1> — wanted 4, attached 0, in bags 2\nBismuth <3> — wanted 4, attached 0, in bags 5",
            "the mail materials do not tell the tiers apart")
        E.bags[0][4] = E.secret
        Same({ mail:Rows()[1].label }, "Bismuth <1> — need 4, bag quantity unavailable", "unreadable bags lose the tier of a mail material")
    end
end
print("inventory quality labels: " .. checks .. " behavior checks")
