-- The reagent bag in the Suite's bag without opening Blizzard's reagent window
-- from addon code. OpenBag, ToggleBag and UpdateItems write fields that every
-- later click on a bag slot reads; written by the Suite, they make the client
-- refuse potions, food and toys until a reload. The harness records those
-- calls in W.taint, and marks a click on a button the Suite initialized.
local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local BAG, SECRET = 5, {}

local function World(client, config, protected)
    local W = H.New(root, { client = client, unprotectedBags = not protected, config = config,
        isSecret = function(value) return value == SECRET end })
    W.sizes[0], W.sizes[BAG] = 8, 4
    W.Define(101, { name = "Potion", class = 0, quality = 2, maxStack = 200 })
    W.Define(102, { name = "Cloth", class = 7, quality = 3, maxStack = 200 })
    W.Define(103, { name = "Ore", class = 7, quality = 4, maxStack = 200 })
    W.Put(0, 1, 101)
    W.Put(BAG, 1, 102, 20)
    W.Put(BAG, 2, 103, 5)
    W.Apply()
    return W
end

local function Clean(W, label)
    assert(#W.errors == 0 and #W.taint == 0 and #W.combatLayout == 0, label .. ": "
        .. table.concat(W.errors, "; ") .. table.concat(W.taint, "; ") .. table.concat(W.combatLayout, "; "))
end

-- The reagent slots of the bag window: every one visible, in its window and
-- once, with its own item, and used by the player's click.
local function Reagents(W, label, native)
    local items, slots = W.P.InventoryView.index.items, {}
    for _, item in ipairs(items) do
        if item.bag == BAG then
            assert(not slots[item.slot], label .. ": reagent slot " .. item.slot .. " is there twice")
            slots[item.slot] = item.button
        end
    end
    assert(#items == W.sizes[0] + W.sizes[BAG], label .. ": the bag lists " .. #items .. " slots")
    for slot = 1, W.sizes[BAG] do
        local button = assert(slots[slot], label .. ": reagent slot " .. slot .. " is missing")
        assert(button:IsVisible() and button.points[1][2] == W.CF, label .. ": reagent slot " .. slot .. " is not in the bag")
        assert(button:GetBagID() == BAG and button:GetID() == slot, label .. ": reagent slot " .. slot .. " reaches another slot")
        assert((button == W.Reagent.Items[slot]) == native, label .. ": reagent slot " .. slot .. " is the wrong button")
        local item = W.Item(BAG, slot)
        assert(not button:HasItem() == not item, label .. ": reagent slot " .. slot .. " shows the wrong content")
        if item then
            assert(button.icon:GetTexture() == 100 + item.id and button.Count:IsShown()
                and tostring(button.Count:GetText()) == tostring(item.count), label .. ": reagent slot " .. slot .. " shows another item")
            W.Native(button:GetScript("OnClick"), button, "RightButton")
            local use = W.calls.uses[#W.calls.uses]
            assert(use[1] == BAG and use[2] == slot, label .. ": the click used another slot")
            assert(not use.refused, label .. ": the client refuses the item of reagent slot " .. slot)
        end
    end
    for _, button in W.CF:EnumerateValidItems() do assert(not button.addonFields, label .. ": a bag slot is refused") end
    assert(W.P.ReagentInventory.active, label .. ": the reagent bag is not part of the bag")
    return slots
end

local function Shell(W, label, muted)
    assert(W.Reagent:IsShown() and (W.Reagent:GetAlpha() == 0) == muted, label .. ": Blizzard's reagent window")
end

---------------------------------------------------------------- merged views, opened with the backpack alone
local function Merged(client)
    -- All items, bags and categories with the setting; one bag and one bag with a reagent section without it.
    for _, view in ipairs({ 1, 2, 3, 5, 6 }) do
        local W = World(client, { inventoryView = view, combineReagentBag = view <= 3, showRecent = false, showPinned = false })
        local label = client .. " view " .. view
        for opening = 1, 2 do
            W.Native(W.Backpack.Click, W.Backpack)
            W.Settle()
            assert(not W.Reagent:IsShown(), label .. ": the Suite opened Blizzard's reagent window")
            Reagents(W, label .. " opening " .. opening, false)
            assert(view == 5 or W.P.InventoryView.model.groupsByKey.reagentBag, label .. ": the reagent section is missing")
            W.Native(W.Backpack.Click, W.Backpack)
            W.Settle()
        end
        Clean(W, label)
    end
end

-- Contents, locks, the new-item glow and the bag's size follow the client.
local function Contents(client)
    local W = World(client, { combineReagentBag = true, desaturateInactiveQuestItems = false })
    W.OpenBags()
    W.Settle()
    local slots = Reagents(W, "contents", false)
    local cloth, empty = slots[1], slots[3]
    assert(W.M.overlays[cloth].strokeQuality == 3, "a reagent slot lost its quality border")

    W.Item(BAG, 1).locked = true
    W.Fire("ITEM_LOCK_CHANGED", BAG, 1)
    W.Settle()
    assert(cloth.icon.desaturated == true, "a reagent on the cursor is not grayed")
    W.Item(BAG, 1).locked = false
    W.Fire("ITEM_LOCK_CHANGED", BAG, 1)
    W.Settle()
    assert(cloth.icon.desaturated == false, "a reagent put back stays gray")

    W.newItems[BAG * 1000 + 3] = true
    W.Put(BAG, 3, 103, 7)
    W.BagChanged(BAG)
    W.Settle()
    assert(Reagents(W, "new reagent", false)[3] == empty and empty.NewItemTexture:IsShown()
        and W.M.overlays[empty].strokeQuality == 4, "a looted reagent does not appear")
    assert(not cloth.NewItemTexture:IsShown() and not cloth.BattlepayItemTexture:IsShown(), "an old reagent glows")
    local reads = W.calls.info
    W.P.InventoryView.Request()
    W.Settle()
    assert(W.calls.info == reads, "unchanged reagent slots are read again")
    W.CloseBags()
    W.Settle()
    assert(not C_NewItems.IsNewItem(BAG, 3), "closing the bag kept the reagent new")
    W.OpenBags()
    W.Settle()
    assert(not empty.NewItemTexture:IsShown(), "a seen reagent still glows")

    W.Search(function(item) return item.id == 103 end)
    W.Settle()
    assert(empty:IsVisible() and empty.matchesSearch and not cloth:IsVisible(), "search does not filter the reagent bag")
    W.Search(nil)
    W.Settle()
    Reagents(W, "search cleared", false)

    W.items[BAG][3] = nil
    W.sizes[BAG] = 2
    W.BagChanged(BAG)
    W.Settle()
    Reagents(W, "smaller reagent bag", false)
    assert(not slots[3]:IsVisible() and not slots[4]:IsVisible(), "slots of the old reagent bag stay")
    W.items[BAG], W.sizes[BAG] = {}, 0
    W.BagChanged(BAG)
    W.Settle()
    assert(not W.P.ReagentInventory.active and #W.P.InventoryView.index.items == 8 and not cloth:IsVisible(),
        "an unequipped reagent bag keeps its slots")
    W.sizes[BAG] = 4
    W.Put(BAG, 1, 102, 20)
    W.BagChanged(BAG)
    W.Settle()
    Reagents(W, "new reagent bag", false)
    assert(W.S.Set("bags", "combineReagentBag", false))
    W.Settle()
    assert(not cloth:IsVisible() and #W.P.InventoryView.index.items == 8, "the separate setting keeps the reagent slots")
    Clean(W, client .. " contents")
end

-- Quest starters wear Blizzard's bang, objectives and accepted starters its border.
local function Quests(client)
    local W = World(client, { combineReagentBag = true })
    W.Put(BAG, 3, 101, 2, { questID = 777 })
    W.Put(BAG, 4, 101, 2, { quest = true })
    W.OpenBags()
    W.Settle()
    local slots = Reagents(W, "quest", false)
    local function Mark(slot, texture, reason)
        local mark = slots[slot].IconQuestTexture
        assert(mark:IsShown() == (texture ~= nil) and (not texture or mark:GetTexture() == texture), client .. ": " .. reason)
    end
    Mark(3, TEXTURE_ITEM_QUEST_BANG, "a quest starter in the reagent bag has no bang")
    Mark(4, TEXTURE_ITEM_QUEST_BORDER, "a quest objective in the reagent bag has no border")
    Mark(1, nil, "an ordinary reagent has a quest mark")

    W.Item(BAG, 3).questActive = true
    W.Fire("QUEST_ACCEPTED", 777)
    W.Native(function() W.CF:UpdateItems() end)
    W.Settle()
    Mark(3, TEXTURE_ITEM_QUEST_BORDER, "an accepted starter keeps its bang")

    local quests = W.calls.quest
    W.Item(BAG, 3).questID = SECRET
    W.items[BAG][4] = nil
    W.BagChanged(BAG)
    W.Settle()
    Mark(3, nil, "an unreadable quest keeps the old mark")
    Mark(4, nil, "an empty reagent slot keeps the quest mark")
    assert(W.calls.quest == quests + 3, client .. ": a changed reagent is asked for its quest more than once")
    Clean(W, client .. " quests")
end

-- Blizzard draws crafting quality and similar overlays from the item data and
-- waits for it (ContainerFrameMixin:AddItemsForRefresh).
local function LateData(client)
    local W = World(client, { combineReagentBag = true })
    local paints, overlay = {}, {}
    SetItemButtonQuality = function(button, quality, link)
        local id = link and tonumber(link:match("item:(%d+)"))
        button.quality, overlay[button] = quality, id and W.data[id].cached or nil
        paints[button] = (paints[button] or 0) + 1
    end
    W.data[102].cached, W.data[103].cached = false, false
    W.OpenBags()
    W.Settle()
    local slots = Reagents(W, "late data", false)
    local cloth, ore = slots[1], slots[2]
    assert(paints[cloth] == 1 and not overlay[cloth] and paints[ore] == 1, client .. ": the reagents were not drawn once")
    local reads = W.calls.info
    W.data[102].cached = true
    W.Fire("GET_ITEM_INFO_RECEIVED", 102, true)
    W.Settle()
    assert(overlay[cloth], client .. ": a reagent keeps the look it had without its item data")
    W.Fire("GET_ITEM_INFO_RECEIVED", 102, true)
    W.Fire("GET_ITEM_INFO_RECEIVED", 103, false)
    W.Settle()
    assert(paints[cloth] == 2 and paints[ore] == 1 and W.calls.info == reads, client .. ": item data repaints or rereads other slots")
    Clean(W, client .. " late data")
end

---------------------------------------------------------------- Blizzard opens and closes its own reagent window
local function Handover(client, combat)
    local label = client .. (combat and " combat" or "")
    local W = World(client, { combineReagentBag = true })
    if combat then W.EnterCombat() end
    W.OpenBags()
    W.Settle()
    local own = Reagents(W, label .. " backpack", false)
    W.Native(OpenBag, BAG)
    W.Settle()
    Reagents(W, label .. " open all", true)
    Shell(W, label .. " open all", true)
    for slot = 1, 4 do assert(not own[slot]:IsVisible(), label .. ": the Suite's reagent slot lies over Blizzard's") end
    W.Native(function() W.Reagent:Hide() end)
    W.Settle()
    Reagents(W, label .. " reagent window closed", false)
    for _, button in W.Reagent:EnumerateValidItems() do
        assert(button:GetParent() == W.Reagent and not button:IsVisible(), label .. ": Blizzard's slot stayed in the bag")
    end
    W.CloseBags()
    W.Settle()
    W.OpenBags()
    W.Native(OpenBag, BAG)
    W.Settle()
    Reagents(W, label .. " opened together", true)
    W.CloseBags()
    W.Native(function() W.Reagent:Hide() end)
    W.Settle()
    if combat then
        W.LeaveCombat()
        if W.queuedApply then W.Apply() end
        W.Settle()
    end
    W.OpenBags()
    W.Settle()
    Reagents(W, label .. " backpack again", false)
    Clean(W, label)
end

-- Blizzard's stack split window belongs to the button it was opened on.
local function Split(client)
    local W = World(client, { combineReagentBag = true, windowPresentation = 2 })
    local Width = W.P.BagPresentation.CompanionWidth
    W.OpenBags()
    W.Settle()
    local owner = Reagents(W, "split", false)[1]
    W.ShiftClick(owner)
    assert(W.StackSplitFrame:IsShown() and W.StackSplitFrame.owner == owner, "the split window did not open")
    W.Native(OpenBag, BAG)
    W.Settle()
    assert(W.StackSplitFrame:IsShown() and owner:IsVisible(), "Blizzard's reagent window closed the split")
    assert(Width(W.config) == W.Reagent:GetWidth(), "the bag leaves no room for the reagent window beside it")
    W.SplitCancel()
    W.Settle()
    Reagents(W, "split done", true)
    assert(Width(W.config) == 0, "the bag keeps room for a hidden reagent window")
    local native = W.Reagent.Items[1]
    W.ShiftClick(native)
    W.Native(function() W.Reagent:Hide() end)
    W.Settle()
    assert(W.StackSplitFrame:IsShown() and native:IsVisible(), "closing Blizzard's reagent window closed the split")
    W.SplitCancel()
    W.Settle()
    owner = Reagents(W, "native split done", false)[1]
    W.ShiftClick(owner)
    W.CloseBags()
    W.Settle()
    Clean(W, client .. " split")
end

-- A protected host has to keep its physical layout during combat. Its existing
-- reagent buttons still represent the current physical stacks.
local function ProtectedContents(client)
    local W = World(client, { combineReagentBag = true }, true)
    W.OpenBags()
    W.Settle()
    local slots = Reagents(W, client .. " before combat", false)
    W.EnterCombat()
    assert(W.P.InventoryView.layout == "combat")
    local first = slots[1]
    local point = first.points[1]
    local cooldown = first.UpdateCooldown
    first.UpdateCooldown = function(button, ...)
        assert(not W.combat, "attempted a protected cooldown layout during combat")
        return cooldown(button, ...)
    end
    W.Put(BAG, 1, 103, 7, { locked = true })
    W.BagChanged(BAG)
    W.Settle()
    assert(first.icon:GetTexture() == 203 and tostring(first.Count:GetText()) == "7", client .. " combat kept a stale item or count")
    assert(first.icon.desaturated and first.points[1] == point, "lock tint or physical position changed incorrectly")
    W.Item(BAG, 1).locked = false
    W.Fire("ITEM_LOCK_CHANGED", BAG, 1)
    W.Settle()
    assert(not first.icon.desaturated, "unlock left the reagent dimmed")
    W.items[BAG][1] = nil
    W.BagChanged(BAG)
    W.Settle()
    assert(not first:HasItem() and not first.Count:IsShown(), "an emptied slot still shows its stack")
    W.Put(BAG, 1, 102, 3)
    W.BagChanged(BAG)
    W.Settle()
    assert(Reagents(W, client .. " in combat", false)[1] == first, "replaced a combat slot")
    W.LeaveCombat()
    W.Settle()
    Reagents(W, client .. " after combat", false)
    Clean(W, client .. " protected combat")
end

-- One protected reagent button also prevents a reorder of an otherwise
-- unprotected bag. Its deferred release may span a close and reopen.
local function ProtectedSlot(client)
    local W = World(client, { combineReagentBag = true, hideEmptySlots = true })
    W.OpenBags()
    W.Settle()
    local first = W.P.InventoryView.index.buttons[BAG * W.P.SlotCache.KEY + 1]
    first.guarded = true
    W.EnterCombat()
    W.items[BAG][1] = nil
    W.BagChanged(BAG)
    W.Settle()
    assert(first:IsVisible() and not first:HasItem(), "removing an item hid the protected slot")
    W.Native(ToggleBackpack_Combined)
    W.Settle()
    W.Put(BAG, 1, 103, 7)
    W.BagChanged(BAG)
    W.Native(ToggleBackpack_Combined)
    W.Settle()
    assert(not first:IsVisible() or first.icon:GetTexture() == 203 and tostring(first.Count:GetText()) == "7",
        "reopening the bag in combat showed a stale item")
    W.LeaveCombat()
    if W.queuedApply then W.Apply() end
    W.Settle()
    assert(first:IsVisible() and first.icon:GetTexture() == 203, "combat recovery lost the reagent")
    Clean(W, client .. " protected slot")
end

local function ReagentGrid(client)
    local W = World(client, { inventoryView = 2, mergeStacks = true, combineReagentBag = true })
    W.Put(BAG, 2, 102, 5)
    W.OpenBags()
    W.Native(OpenBag, BAG)
    W.Settle()
    local first, second = W.Reagent.Items[1], W.Reagent.Items[2]
    assert(tostring(first.Count:GetText()) == "25" and not second:IsShown(), "test needs a merged stack")
    assert(W.S.Set("bags", "inventoryView", W.NS.BagsView.BLIZZARD_GRID))
    W.Settle()
    assert(first:IsVisible() and second:IsVisible(), "a physical reagent stack disappeared")
    assert(tostring(first.Count:GetText()) == "20" and tostring(second.Count:GetText()) == "5", "reagent grid kept merged counts")
    Clean(W, client .. " reagent grid")
end

---------------------------------------------------------------- handing the bag back to Blizzard's grid
local function BlizzardGrid(client)
    local W = World(client, { inventoryView = 2, mergeStacks = true, combineReagentBag = false })
    W.Put(0, 2, 101, 20)
    W.Put(0, 3, 101, 5)
    W.Put(0, 4, 103, 9, { locked = true })
    W.OpenBags()
    W.Settle()
    local slots = {}
    for _, button in W.CF:EnumerateValidItems() do slots[button:GetID()] = button end
    assert(W.S.Set("bags", "inventoryView", W.NS.BagsView.BLIZZARD_GRID))
    W.Settle()
    for slot = 1, 8 do
        local item, button = W.Item(0, slot), slots[slot]
        assert(button:IsVisible() and button.points[1][1] == "BOTTOMRIGHT", "Blizzard's grid misses slot " .. slot)
        assert(button.Count:IsShown() == (item ~= nil and item.count > 1), "slot " .. slot .. " has a wrong count label")
        if item and item.count > 1 then assert(tostring(button.Count:GetText()) == tostring(item.count), "slot " .. slot .. " kept a merged count") end
        assert((button.icon.desaturated == true) == (item ~= nil and item.locked == true), "slot " .. slot .. " kept its tint")
        assert(not item or W.M.overlays[button].strokeQuality == (item.id == 103 and 4 or 2), "slot " .. slot .. " lost its border")
    end
    Clean(W, client .. " Blizzard grid")
end

---------------------------------------------------------------- the reagent bag's icon in the equipped-bag strip
local function Strip(client)
    local W = World(client, { combineReagentBag = false })
    local pickups, drops = {}, {}
    PickupBagFromSlot = function(id) pickups[#pickups + 1] = id end
    PutItemInBag = function(id) drops[#drops + 1] = id; W.cursor = nil end
    W.GameTooltip.SetInventoryItem = function() return true end
    W.OpenBags()
    W.Settle()
    local strip = W.P.EquippedBags
    strip.Toggle()
    W.Settle()
    local icon = strip.buttons[BAG]
    local function Cover()
        for _, frame in ipairs(W.frames) do
            if frame:GetAttribute("clickbutton") == W.ReagentSlot then return frame end
        end
    end
    local function Hover()
        W.RunScript(icon, "OnEnter")
        local cover = assert(Cover(), "the reagent bag's icon has no secure click")
        assert(cover:IsShown() and cover:GetParent() == W.UIParent and cover.points[1][2] == icon, "the secure click is not on the icon")
        cover.IsMouseOver = function() return true end
        W.RunScript(icon, "OnLeave")
        W.RunScript(cover, "OnEnter")
        assert(cover:IsShown() and W.GameTooltip:IsShown() and W.GameTooltip:IsOwned(icon), "the icon lost its tooltip")
        return cover
    end
    icon:Click()
    assert(#W.taint == 0 and not W.Reagent:IsShown(), "the icon opens the reagent bag from addon code")
    local cover = Hover()
    W.SecureClick(cover)
    W.Settle()
    Shell(W, "reagent icon", false)
    W.SecureClick(cover)
    W.Settle()
    assert(not W.Reagent:IsShown(), "a second click does not close the reagent bag")
    W.modified = "PICKUPITEM"
    W.SecureClick(cover)
    W.modified = nil
    assert(pickups[#pickups] == icon.inventoryID and #pickups == 1 and not W.Reagent:IsShown(), "a modified click does not pick the bag up")
    W.RunScript(cover, "OnDragStart")
    assert(#pickups == 2 and pickups[2] == icon.inventoryID, "dragging the icon does not pick the bag up")
    W.cursor = { id = 101, count = 1 }
    W.RunScript(cover, "OnReceiveDrag")
    assert(#drops == 1 and drops[1] == icon.inventoryID, "a bag dropped on the icon is not equipped")
    W.cursor = { id = 101, count = 1 }
    W.SecureClick(cover)
    assert(#drops == 2 and not W.Reagent:IsShown(), "a held bag clicked on the icon is not equipped once")
    W.cursor = nil
    W.RunScript(cover, "OnLeave")
    assert(not cover:IsShown() and cover:GetNumPoints() == 0 and not W.GameTooltip:IsShown(), "the secure click outlived the hover")

    W.sizes[BAG] = 0
    W.RunScript(icon, "OnEnter")
    assert(not cover:IsShown(), "an empty reagent slot opens a window")
    W.RunScript(icon, "OnLeave")
    W.sizes[BAG] = 4
    Hover()
    W.EnterCombat()
    assert(not cover:IsShown() and cover:GetNumPoints() == 0 and not W.GameTooltip:IsShown(), "the secure click stays in combat")
    W.LeaveCombat()
    W.Settle()
    strip.Toggle()
    Hover()
    strip.Toggle()
    assert(not cover:IsShown(), "the secure click outlived the strip")
    Clean(W, client .. " strip")
end

local function ProtectedNativeOpen(client)
    local W = World(client, { combineReagentBag = true, keepResizeCorner = true, windowPresentation = 2 })
    W.OpenBags()
    W.Settle()
    local own = Reagents(W, "before native open", false)
    W.EnterCombat()
    W.Reagent.guarded = true
    W.Native(OpenBag, BAG)
    W.Settle()
    assert(not own[1]:IsVisible() and W.Reagent.Items[1]:IsVisible() and W.Reagent:GetAlpha() == 1,
        "an independent protected bag duplicated the reagent slots")
    W.LeaveCombat()
    W.Settle()
    Reagents(W, "after native open", true)
    Clean(W, client .. " protected native open")
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    ProtectedNativeOpen(client)
    Merged(client)
    Contents(client)
    Quests(client)
    LateData(client)
    Handover(client, false)
    Handover(client, true)
    Split(client)
    BlizzardGrid(client)
    ProtectedContents(client)
    ProtectedSlot(client)
    ReagentGrid(client)
    Strip(client)
end
print("the reagent bag without Blizzard's window opened by the Suite passed")
