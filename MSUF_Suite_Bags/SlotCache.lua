local _, P = ...
local S = P.Suite
-- One read of every container slot, shared by the item levels (Bags.lua), the
-- inventory view and the bank view. C_Container.GetContainerItemInfo and
-- GetContainerItemQuestInfo build a new table per call, so a slot is read
-- again only after BAG_UPDATE(bag), ITEM_LOCK_CHANGED(bag, slot), a search
-- change or a quest change said it may differ; the native container frames
-- refresh on the same events (ContainerFrame.lua ContainerFrame_OnEvent).
-- Slot keys are bag * KEY + slot (bank tabs hold 98 slots).
-- bankTabs: the bank tab IDs read through the cache (BankIndex.lua).
-- questInfo: Blizzard's own quest values of a slot with a quest mark, for the slots the Suite draws itself.
local SlotCache = { info = {}, quest = {}, questInfo = {}, version = {}, sizes = {}, dirtyBags = {}, dirtySlots = {}, bankTabs = {},
    KEY = 1000 }
P.SlotCache = SlotCache
local KEY = SlotCache.KEY
local RECHECK, QUESTS = "recheck", "quests"
local items, versions, dirtySlots = SlotCache.info, SlotCache.version, SlotCache.dirtySlots
local client = P.NS and P.NS.Client
local KEYRING_BAG = client and client.isForever and KEYRING_CONTAINER or nil
local Finite, Public = S.Finite, S.Public
local bindings, bindLocation = {}, nil
local BIND_NONE, BIND_ON_EQUIP, BIND_UNTIL_EQUIPPED = 0, 2, 9

-- Lua 5.1 makes room for an absent key even to store nil: only a marked slot touches the table.
local function KeepQuest(key, values)
    if values or SlotCache.questInfo[key] then SlotCache.questInfo[key] = values end
end

local function Forget(key)
    SlotCache.info[key], SlotCache.quest[key], SlotCache.dirtySlots[key], bindings[key] = nil, nil, nil, nil
    KeepQuest(key)
    SlotCache.version[key] = (SlotCache.version[key] or 0) + 1
end

-- Blizzard marks active quest objectives with isQuestItem and quest starters
-- with questID. Only a readable, unmarked slot can hold an inactive quest item.
-- Also returns the values of a marked slot, if all of them are readable.
local function QuestState(quest)
    if not Public(quest) or type(quest) ~= "table" then return nil end
    local objective, questID, active = quest.isQuestItem, quest.questID, quest.isActive
    if not Public(objective) then return nil end
    local readable = Public(questID) and Public(active)
    if objective == false and readable and questID == nil and active == false then return false end
    return objective == true or nil, readable and quest or nil
end

local function ReadQuest(bag, slot, key)
    local quest, values = QuestState(C_Container.GetContainerItemQuestInfo(bag, slot))
    SlotCache.quest[key] = quest
    KeepQuest(key, values)
end

local quests, marked = SlotCache.quest, SlotCache.questInfo
local HasSecret = P.NS and P.NS.HasSecretValues
-- A full scan can sum the freshly read stacks in slot order. Finish the bag
-- even on failure, but stop appending to the scratch table at the first
-- unreadable value, just like a separate count after Sync.
local function Read(bag, first, countsOnly, last, recheck, totals)
    local base = bag * KEY
    local summed = totals and true
    for slot = first, last or first do
        local key = base + slot
        local skip = false
        if recheck and items[key] == false then
            local occupied = C_Container.HasContainerItem(bag, slot)
            skip = Public(occupied) and occupied == false
        end
        if skip then
            dirtySlots[key] = nil
        else
            local info = C_Container.GetContainerItemInfo(bag, slot)
            bindings[key] = nil
            versions[key] = (versions[key] or 0) + 1
            if Public(info) then
                items[key], dirtySlots[key] = info or false, nil
                if summed and info then
                    local id, amount = info.itemID, info.stackCount
                    if HasSecret then
                        if HasSecret(id, amount) or type(id) ~= "number" or id - id ~= 0
                            or type(amount) ~= "number" or amount - amount ~= 0 then summed = false end
                    elseif not Finite(id) or not Finite(amount) then
                        summed = false
                    end
                    if summed then totals[id] = (totals[id] or 0) + amount end
                end
            else
                items[key], dirtySlots[key] = nil, true
                info, summed = nil, false
            end
            if not info or countsOnly then
                quests[key] = nil
                if marked[key] then marked[key] = nil end
            else
                ReadQuest(bag, slot, key)
            end
        end
    end
    return summed
end

-- Brings one container up to date and returns its slot count.
function SlotCache.Sync(bag, countsOnly, totals)
    if not Finite(bag) then return 0 end
    if SlotCache.paused then
        -- A native OnShow can read before the visibility hook runs. A
        -- one-off request with every window closed observes just this bag.
        if P.BagsIdle.NeedsSlotEvents() then
            SlotCache.Resume()
        else
            SlotCache.dirtyBags[bag] = RECHECK
        end
    end
    local size
    if client and client.isForever and bag == KEYRING_BAG then
        local keyringSize = GetKeyRingSize
        if not keyringSize then return 0 end
        size = keyringSize()
    else
        size = C_Container.GetContainerNumSlots(bag)
    end
    if not Finite(size) or size < 0 or size >= KEY then size = 0 end
    local base = bag * KEY
    local known = SlotCache.sizes[bag]
    local dirty = SlotCache.dirtyBags[bag]
    -- Closed pickup totals already refreshed the item records. Complete
    -- their quest metadata on first display, unless a newer event dirtied
    -- the bag or changed its size. Slot invalidations still take precedence.
    if dirty == QUESTS and known == size then
        if not countsOnly then
            for slot = 1, size do
                local key = base + slot
                if dirtySlots[key] then
                    Read(bag, slot)
                elseif items[key] then
                    ReadQuest(bag, slot, key)
                    -- InventoryIndex reuses rows by slot version, including their quest marker.
                    versions[key] = versions[key] + 1
                end
            end
            SlotCache.dirtyBags[bag] = nil
            return size
        end
    elseif dirty or known ~= size then
        local summed = Read(bag, 1, countsOnly, size, dirty == RECHECK, totals)
        for slot = size + 1, known or 0 do Forget(base + slot) end
        SlotCache.sizes[bag], SlotCache.dirtyBags[bag] = size, countsOnly and QUESTS or nil
        if totals then return size, summed end
        return size
    end
    if next(dirtySlots) then
        -- A single lock event should not turn a clean bag into a full
        -- quest refresh. Only defer when the bag already owes that pass.
        local deferQuest = countsOnly and dirty == QUESTS
        for slot = 1, size do
            if dirtySlots[base + slot] then
                Read(bag, slot, deferQuest)
            end
        end
    end
    return size
end

-- Slot info, quest state (true for an objective, false for confirmed unmarked,
-- nil for a starter or unknown), and read version.
function SlotCache.Get(bag, slot)
    local key = bag * KEY + slot
    local info = items[key]
    return info or nil, SlotCache.quest[key], versions[key] or 0
end

function SlotCache.MarkBag(bag)
    if Finite(bag) then SlotCache.dirtyBags[bag] = true end
end

-- The slot instance, not GetItemInfo's generic enum, identifies Warbound until
-- equipped (Blizzard ContainerFrame_ConsiderItemButtonForWarboundUntilEquipTutorial).
-- Share one result per slot read between the badge and inventory search. Reuse
-- the location object; neither a refresh nor a changed slot allocates one.
function SlotCache.Binding(bag, slot, bindType)
    local key = bag * KEY + slot
    local known = bindings[key]
    if known ~= nil then return known end
    local info = SlotCache.info[key]
    if not info or bindType == nil then return nil end
    if C_Item.IsBoundToAccountUntilEquip then
        if bindLocation then
            bindLocation:SetBagAndSlot(bag, slot)
        else
            bindLocation = ItemLocation:CreateFromBagAndSlot(bag, slot)
        end
        -- Selling or moving an item can empty the slot before its cached read expires.
        local exists = C_Item.DoesItemExist(bindLocation)
        if not Public(exists) or exists ~= true then
            SlotCache.dirtySlots[key] = true
            return nil
        end
        local untilEquipped = C_Item.IsBoundToAccountUntilEquip(bindLocation)
        if not Public(untilEquipped) or untilEquipped == nil then return nil end
        if untilEquipped then
            bindings[key] = BIND_UNTIL_EQUIPPED
            return bindings[key]
        end
        if bindType == BIND_UNTIL_EQUIPPED then bindType = BIND_NONE end
    end
    if bindType == BIND_ON_EQUIP or bindType == BIND_UNTIL_EQUIPPED then
        if not Public(info.isBound) then return nil end
        if info.isBound ~= false then bindType = BIND_NONE end
    end
    bindings[key] = bindType
    return bindType
end

-- Equipment slots report ITEM_LOCK_CHANGED(inventorySlot, nil); only a
-- container slot changes cached contents.
function SlotCache.MarkSlot(bag, slot)
    if Finite(bag) and Finite(slot) then SlotCache.dirtySlots[bag * KEY + slot] = true end
end

-- Reads one slot again without the rest of its bag.
function SlotCache.SyncSlot(bag, slot)
    Read(bag, slot)
    return SlotCache.info[bag * KEY + slot] or nil
end

function SlotCache.MarkAll()
    for bag in pairs(SlotCache.sizes) do SlotCache.dirtyBags[bag] = true end
end

function SlotCache.Reset()
    for key in pairs(bindings) do bindings[key] = nil end
    for _, t in ipairs({ SlotCache.info, SlotCache.quest, SlotCache.questInfo, SlotCache.sizes, SlotCache.dirtyBags,
        SlotCache.dirtySlots, SlotCache.bankTabs }) do
        for key in pairs(t) do t[key] = nil end
    end
end

local MARK_ALL = { QUEST_ACCEPTED = true, QUEST_REMOVED = true,
    BAG_CONTAINER_UPDATE = true, PLAYER_ENTERING_WORLD = true, BANKFRAME_OPENED = true }

-- A search changes only isFiltered. The bank view never reads it (its native
-- buttons refresh themselves on INVENTORY_SEARCH_UPDATE), so a search marks
-- the bags alone, never the bank tabs.
local function MarkSearched()
    for bag in pairs(SlotCache.sizes) do
        if not SlotCache.bankTabs[bag] then SlotCache.dirtyBags[bag] = true end
    end
end

local function OnEvent(_, event, bag, slot)
    if event == "BAG_UPDATE" then
        SlotCache.MarkBag(bag)
        if SlotCache.onBagChanged and Finite(bag) then SlotCache.onBagChanged(bag) end
    elseif event == "ITEM_LOCK_CHANGED" then
        SlotCache.MarkSlot(bag, slot)
    elseif event == "INVENTORY_SEARCH_UPDATE" then
        MarkSearched()
        -- Blizzard changes the search overlay without UpdateItems. Paint
        -- after invalidating our own cache, independent of event ordering.
        local bags = P.BagsModule
        if bags and bags.active and (bags.config.showItemLevel or bags.config.showBindBadge) then bags:UpdateVisible() end
    elseif event == "UNIT_QUEST_LOG_CHANGED" then
        if bag == "player" then SlotCache.MarkAll() end
    elseif MARK_ALL[event] then
        SlotCache.MarkAll()
    end
end

-- UNIT_QUEST_LOG_CHANGED is registered for the player alone (Start): quest
-- changes of group members say nothing about the player's bags.
local EVENTS = { "BAG_UPDATE", "ITEM_LOCK_CHANGED", "INVENTORY_SEARCH_UPDATE",
    "QUEST_ACCEPTED", "QUEST_REMOVED", "BAG_CONTAINER_UPDATE", "PLAYER_ENTERING_WORLD", "BANKFRAME_OPENED" }

local function Listen()
    for i = 1, #EVENTS do SlotCache.events:RegisterEvent(EVENTS[i]) end
    SlotCache.events:RegisterUnitEvent("UNIT_QUEST_LOG_CHANGED", "player")
end

-- Bags.lua starts the cache before its first read and stops it on disable.
-- Contents can change while the module is off: a start reads everything again.
function SlotCache.Start()
    if not SlotCache.events then
        SlotCache.events = S.CreateFrame("Frame")
        SlotCache.events:SetScript("OnEvent", OnEvent)
    end
    if SlotCache.listening then return end
    SlotCache.Reset()
    Listen()
    SlotCache.listening = true
end

function SlotCache.Stop()
    if SlotCache.events then SlotCache.events:UnregisterAllEvents() end
    SlotCache.listening, SlotCache.paused = false, false
    SlotCache.Reset()
end

-- Closed windows have no cache listeners. Each previously observed bag
-- is verified when a visible view or an explicit reader next needs it.
function SlotCache.Pause()
    if not SlotCache.listening or SlotCache.paused then return end
    SlotCache.events:UnregisterAllEvents()
    SlotCache.paused = true
end

function SlotCache.Resume()
    if not SlotCache.paused then return end
    SlotCache.paused = false
    Listen()
    for bag in pairs(SlotCache.sizes) do SlotCache.dirtyBags[bag] = RECHECK end
end
