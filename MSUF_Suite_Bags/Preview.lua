local _, P = ...
local NS, S, Model = P.NS, P.Suite, P.InventoryModel
-- icon, quality, item level, count, classID, equipLoc, beats what is worn
local SAMPLES = {
    { 135274, 4, 450, 1, 4, "INVTYPE_HEAD", true },
    { 132529, 3, 437, 1, 4, "INVTYPE_HEAD" },
    { 132608, 4, 450, 1, 4, "INVTYPE_CHEST", true },
    { 134829, 2, 0, 20, 0 }, { 134830, 2, 0, 5, 0 },
    { 134414, 1, 0, 200, 7 }, { 133739, 2, 0, 80, 7 }, { 134414, 3, 0, 12, 7 },
    { 132727, 4, 450, 1, 4, "INVTYPE_CHEST" },
    { 132574, 3, 437, 1, 4, "INVTYPE_CHEST" },
    { 134328, 2, 0, 8, 0 }, { 134328, 1, 0, 50, 0 },
}
-- What the list view (ListColumns.lua) shows of a sample: name and type in
-- words the Suite translates, vendor price (copper), binding (equipment is
-- soulbound, item 10 binds on equip) and upgrade rank (Retail).
local WORDS = { [0] = { "Combat potion", "Consumables" }, [4] = { "Example equipment", "Armor" },
    [7] = { "Example cloth", "Reagents" } }
local NAMES = { [11] = "Buff food", [12] = "Buff food" }
local PRICES = { 61423, 38410, 64780, 2500, 1200, 15, 90, 15, 58125, 37290, 400, 125 }
local RANKS, MAX_RANK, BOE = { 6, 2, 6 }, 8, 10
local BIND_EQUIP = 2 -- Enum.ItemBind.OnEquip
-- The Retail keystone while its details show (InventoryDetails.lua keyLevel,
-- keyMap): a reagent of the keystone subclass, as the client reports it.
local KEYSTONE_ICON, KEYSTONE_LEVEL = 525134, 10
local KEYSTONE_SUBCLASS = 1 -- Enum.ItemReagentSubclass.Keystone

local function Sample(i)
    local sample = SAMPLES[i]
    local words, armor = WORDS[sample[5]], sample[6] ~= nil
    local item = {
        icon = sample[1], quality = sample[2], itemLevel = sample[3], count = sample[4],
        classID = sample[5], equipLoc = sample[6], upgrade = sample[7], myArmorSlot = armor,
        itemID = i, key = i, slot = i, bag = i > 6 and 1 or 0,
        bagName = S.Text(i > 6 and "Bags" or "Backpack"),
        slotName = sample[6] and _G[sample[6]], name = S.Text(NAMES[i] or words[1]),
        className = S.Text(words[2]), sellPrice = PRICES[i],
    }
    if armor then item.bound, item.bindType = i ~= BOE, i == BOE and BIND_EQUIP or nil end
    if RANKS[i] and not NS.Client.isForever then
        item.listTrack, item.listTrackRank = RANKS[i] .. "/" .. MAX_RANK, RANKS[i]
    end
    return item
end

local function Keystone(key)
    return { itemID = key, key = key, slot = 7, bag = 0, bagName = S.Text("Backpack"), icon = KEYSTONE_ICON,
        quality = 4, count = 1, classID = Enum.ItemClass.Reagent, subclassID = KEYSTONE_SUBCLASS, bound = true,
        name = S.Text("Keystone"), className = S.Text("Reagents"), subclassName = S.Text("Keystone"),
        keyLevel = KEYSTONE_LEVEL, keyMap = P.InventoryDetails.NameTag(S.Text("Example Dungeon")) }
end

function S.BagsNewPreview()
    local preview = { model = Model.New(), items = {}, reagentItems = {}, config = {}, state = {} }
    for i = 1, #SAMPLES do preview.items[i] = Sample(i) end
    for i = 1, 3 do
        local item = {}
        for key, value in pairs(preview.items[i + 5]) do item[key] = value end
        item.itemID, item.key, item.slot = #SAMPLES + i, #SAMPLES + i, i
        item.bag, item.bagName, item.reagentBag = Enum.BagIndex.ReagentBag, S.Text("Reagent bag"), true
        preview.reagentItems[i] = item
    end
    local key = #SAMPLES + #preview.reagentItems + 1
    if NS.Client.isForever then
        preview.keyringItem = {
            itemID = key, key = key, slot = 1, bag = KEYRING_CONTAINER, keyring = true,
            bagName = KEYRING, name = KEYRING, icon = 134235, quality = 1, count = 1,
        }
    else
        preview.keystoneItem = Keystone(key + 1)
    end
    preview.pinnedItems = {}
    for i, sourceIndex in ipairs({ 1, 4 }) do
        local item = {}
        for k, value in pairs(preview.items[sourceIndex]) do item[k] = value end
        item.itemID, item.key, item.slot = key + i + 1, key + i + 1, 7 + i
        item.bag, item.bagName = 0, S.Text("Backpack")
        preview.pinnedItems[i] = item
    end
    return preview
end

-- The sample's items after the twelve: the reagent bag's while it is part of
-- the window, the key (sectioned Forever view), the keystone (bag views), and
-- the pinned items when shown.
local function Extras(preview, c, bank, reagent, keyring, pinned)
    local items, n = preview.items, #SAMPLES
    for i = n + 1, #items do items[i] = nil end
    local statePinned = preview.state.pinned or {}
    for id in pairs(statePinned) do statePinned[id] = nil end
    preview.state.pinned = statePinned
    for i = 1, reagent and #preview.reagentItems or 0 do
        n = n + 1
        items[n] = preview.reagentItems[i]
    end
    if keyring then
        n = n + 1
        items[n] = keyring
    end
    if not bank and c.showKeystoneDetails and preview.keystoneItem then
        n = n + 1
        items[n] = preview.keystoneItem
    end
    for i = 1, pinned and #preview.pinnedItems or 0 do
        local item = preview.pinnedItems[i]
        n = n + 1
        items[n] = item
        statePinned[item.itemID] = true
    end
end

function S.BagsPreviewLayout(preview, config, bank, geometry)
    local c = preview.config
    for key, value in pairs(config) do c[key] = value end
    local oneBag = NS.BagsViewsWithReagents[c.inventoryView]
    local reagent = not bank and (c.combineReagentBag or oneBag)
    local sectioned = not bank and c.inventoryView == NS.BagsView.REAGENT_SECTION
    local keyring = sectioned and preview.keyringItem or nil
    local pinned = not bank and c.showPinned == true and not oneBag and not NS.BagsPhysicalOrder(c)
        and c.inventoryView ~= NS.BagsView.BLIZZARD_GRID
    Extras(preview, c, bank, reagent, keyring, pinned)
    if bank then
        Model.BankConfig(c, config)
        local view = P.BankInventory
        preview.width = view and view.frame and view.frame:GetWidth() or 738
        c.inventoryColumns = Model.BankColumns(preview.width, config.bankView == P.NS.BagsBankView.CATEGORIES)
    else
        preview.width = nil
        if geometry then c.inventoryColumns = geometry.columns end
        if P.BagPresentation.IsPanel(c) or oneBag then c.compactGroups = false end
    end
    preview.context = preview.context or {}
    preview.context.hasReagent = reagent
    preview.context.hasKeyring = keyring ~= nil
    preview.context.physicalSlots = sectioned and NS.BagsPhysicalOrder(c)
    Model.Build(preview.model, preview.items, c, preview.state, preview.context)
    return Model.Layout(preview.model, c.inventoryColumns, c.compactGroups)
end

-- The list view of the sample, read only (ListView.lua, ListColumns.lua):
-- after S.BagsPreviewLayout, its lines in the list's order (a group title,
-- then the group's rows), the columns shown in width and the saved sort
-- (else Name). The menu draws them as InventoryRendering.lua PaintList does.
local NAME_SORT = { key = "name", desc = false }
function S.BagsPreviewList(preview, width, bank)
    local List, Columns = P.BagList, P.BagListColumns
    local list = preview.list or List.New()
    preview.list = list
    local state = S.ModuleState("bags")
    local saved = state and state[bank and "bankListSort" or "listSort"]
    local spec = NAME_SORT
    if type(saved) == "table" and Columns.Valid(saved.key) then
        spec = list.savedSort or {}
        spec.key, spec.desc, list.savedSort = saved.key, saved.desc == true, spec
    end
    list.sort = spec
    List.Layout(list, preview.model, spec, preview.config)
    Columns.Fit(preview.config, width, list.fit, list.fitScratch)
    list.left, list.rowHeight, list.arrow = List.LEFT_COLUMNS, List.ROW_HEIGHT, List.SORT_ARROW
    return list
end

function S.BagsPreviewListText(key, row) return P.BagListColumns.Text(key, row) end

-- Whether the reagent bag is part of the bag window; else the sample draws its own window.
function S.BagsReagentMerged(config) return P.ReagentInventory.Enabled(config) end
