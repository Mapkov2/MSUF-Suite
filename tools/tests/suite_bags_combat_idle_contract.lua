-- A fight with every bag window closed costs the Bags nothing: no Bags code
-- runs for the events of that fight (CombatIdle.lua). Measured with a line
-- hook over every MSUF_Suite_Bags source, with all listening features on,
-- in the stock (unprotected) and the protected bag model. What changed
-- during the pause shows once a window opens, in combat or after it: bag and
-- keyring contents, the gold history and the session gold.
local root, client = assert(arg[1]), arg[2] or "Mainline"
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local forever = client == "Forever"
local KEYRING = -2

local STREAM = {
    { "BAG_UPDATE", 0 }, { "BAG_UPDATE_DELAYED" }, { "ITEM_LOCK_CHANGED", 0, 1 }, { "ITEM_LOCK_CHANGED", KEYRING, 1 },
    { "BAG_UPDATE_COOLDOWN" }, { "GET_ITEM_INFO_RECEIVED", 101, true }, { "ITEM_DATA_LOAD_RESULT", 101, true },
    { "PLAYER_MONEY" }, { "CURRENCY_DISPLAY_UPDATE" }, { "PLAYER_EQUIPMENT_CHANGED", 16 },
    { "UNIT_QUEST_LOG_CHANGED", "player" }, { "QUEST_ACCEPTED" }, { "QUEST_REMOVED" }, { "CURSOR_CHANGED" },
    { "INVENTORY_SEARCH_UPDATE" }, { "BAG_CONTAINER_UPDATE" }, { "SPELLS_CHANGED" }, { "SKILL_LINES_CHANGED" },
    { "UPDATE_FACTION" }, { "PLAYER_LEVEL_UP" }, { "EQUIPMENT_SETS_CHANGED" }, { "UNIT_INVENTORY_CHANGED", "player" },
}

local function S_MONEY(amount) return _G.MSUFSuite.Suite.MoneyText(amount) end

local function World(unprotected, isSecret)
    if forever then KEYRING_CONTAINER = KEYRING end
    local W = H.New(root, { client = client, catalogPresentation = true, unprotectedBags = unprotected, isSecret = isSecret,
        config = { inventoryView = 3, showUpgradeMarker = true, category_myArmorSlot = true, showGoldHistory = true,
            showSessionGold = true, showItemLevel = true, showBindBadge = true } })
    if forever then
        _G.KEYRING = "Keyring"
        C_ActionBar.ShouldShowKeyring = function() return true end
        GetCVarBool = function(name) return name == "showKeyring" end
        GetKeyRingSize = function() return W.sizes[KEYRING] or 0 end
        local containerSize = C_Container.GetContainerNumSlots
        C_Container.GetContainerNumSlots = function(bag)
            if bag == KEYRING then return 0 end
            return containerSize(bag)
        end
        W.sizes[KEYRING] = 4
    end
    W.sizes[0], W.sizes[1] = 16, 20
    for i = 1, 30 do W.Define(100 + i, { name = "Item " .. i, maxStack = 20 }) end
    for i = 1, 16 do W.Put(0, i, 100 + i, 5) end
    for i = 1, 10 do W.Put(1, i, 116 + i, 5) end
    W.Define(900, { name = "Old key" })
    W.Define(901, { name = "Combat key" })
    W.Define(950, { name = "Combat loot" })
    -- Equipment makes the upgrade marker answer (and settle) before the
    -- fight; a late item keeps an item level badge waiting for its data.
    W.Define(940, { name = "Worn-out chest", equipLoc = "INVTYPE_CHEST", level = 500, class = 4 })
    W.Define(960, { name = "Late chest", equipLoc = "INVTYPE_CHEST", level = 510, class = 4, cached = false })
    W.Put(1, 15, 940, 1)
    W.Put(1, 16, 960, 1)
    if forever then W.Put(KEYRING, 1, 900) end
    W.Apply()
    W.OpenBags()
    W.Settle()
    W.CloseBags()
    W.Settle()
    return W
end

-- Lines executed in MSUF_Suite_Bags files while fn runs.
local function BagsLines(fn)
    local lines, files = 0, {}
    debug.sethook(function()
        local source = debug.getinfo(2, "S").source
        if source:find("MSUF_Suite_Bags", 1, true) then
            lines = lines + 1
            files[source:match("MSUF_Suite_Bags[/\\]([^/\\]+)$") or source] = true
        end
    end, "l")
    fn()
    debug.sethook()
    local names = {}
    for name in pairs(files) do names[#names + 1] = name end
    table.sort(names)
    return lines, table.concat(names, ", ")
end

local function Fight(W)
    for i = 1, #STREAM do W.Fire(unpack(STREAM[i])) end
    W.Settle()
end

local function Shows(W, itemID)
    local items = W.P.InventoryView.index.items
    for i = 1, #items do
        if items[i].itemID == itemID and items[i].button:IsVisible() then return true end
    end
    return false
end

local function TodayEarned(W)
    local record = W.NS.GoldLedger.Characters()[UnitGUID("player")]
    local days = record and record.days
    return days and days[#days] and days[#days].earned or 0
end

-- Every frame registered for an event, as "event frame" keys.
local function Registrations(W)
    local set = {}
    for event, frames in pairs(W.events) do
        for i = 1, #frames do set[event .. " " .. tostring(frames[i])] = true end
    end
    return set
end

local function SameRegistrations(before, after)
    for key in pairs(before) do if not after[key] then return false, "lost " .. key end end
    for key in pairs(after) do if not before[key] then return false, "gained " .. key end end
    return true
end

local function AssertClean(W, label)
    assert(#W.errors == 0 and #W.taint == 0 and #W.combatLayout == 0, label .. ": "
        .. table.concat(W.errors, "; ") .. table.concat(W.taint, "; ") .. table.concat(W.combatLayout, "; "))
end

-- The real closed city bag profile records its gold history and keeps the
-- normal Recent section, without observed pickup totals or transfer tracking.
do
    local W = World(true)
    local view, gear, marker = W.P.InventoryView, W.P.PlayerGear, W.P.UpgradeMarker
    local function Watches(frame, event)
        for _, listener in ipairs(W.events[event] or {}) do if listener == frame then return true end end
        return false
    end
    assert(W.P.SlotCache.paused and not Watches(W.P.SlotCache.events, "UNIT_QUEST_LOG_CHANGED")
        and not Watches(W.P.SlotCache.events, "BAG_UPDATE"), "unused closed cache still observes physical state")
    assert(not Watches(view.events, "TRADE_SHOW") and not Watches(view.events, "GET_ITEM_INFO_RECEIVED"),
        "closed inventory view still receives presentation events")
    assert(not Watches(gear.events, "SPELLS_CHANGED") and not Watches(marker.events, "PLAYER_EQUIPMENT_CHANGED"),
        "closed equipment display still receives equipment events")
    local reads = 0
    local containerInfo = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(...)
        if not W.secure then reads = reads + 1 end
        return containerInfo(...)
    end
    W.OpenBags()
    W.Settle()
    local occupied = forever and 29 or 28
    assert(reads == occupied, "warm reopen must only reread occupied slots; actual " .. reads)
    reads = 0
    assert(Watches(view.events, "TRADE_SHOW") and Watches(gear.events, "SPELLS_CHANGED"),
        "opening did not restore live transaction and equipment events")
    W.CloseBags()
    W.Put(0, 1, 950, 1)
    W.BagChanged(0)
    W.Put(0, 2, 102, 9, { bound = true, locked = true, quest = true })
    assert(reads == 0, "a hidden slot change eagerly scanned inventory")
    W.OpenBags()
    W.Settle()
    assert(Shows(W, 950) and reads == occupied, "an unobserved change used stale slots or reread empties: " .. reads)
    local updated, quest = W.P.SlotCache.Get(0, 2)
    assert(updated.itemID == 102 and updated.stackCount == 9 and updated.isBound and updated.isLocked and quest,
        "same-ID changes to stack size, binding, lock or quest state were missed")

    W.CloseBags()
    -- Parent visibility can change while the child stays locally shown.
    -- Frame scripts propagate in the client; the fixture exposes those edges explicitly.
    W.OpenBags()
    view.Request()
    W.Native(function()
        UIParent:Hide()
        W.RunScript(W.CF, "OnHide")
    end)
    local revision = view.index.revision
    W.Settle()
    assert(W.CF:IsShown() and not W.CF:IsVisible() and W.P.SlotCache.paused
        and view.index.revision == revision and not Watches(view.events, "TRADE_SHOW"),
        "a scheduled refresh ran behind a hidden parent")
    W.Native(function()
        UIParent:Show()
        W.RunScript(W.CF, "OnShow")
    end)
    W.Settle()
    assert(view.index.revision > revision and Watches(view.events, "TRADE_SHOW"),
        "restoring the parent missed the first inventory pass")
    -- Blizzard may clear its native search box between two window edges.
    view.scroll = 3
    BagItemSearchBox:SetText("Old search")
    W.CloseBags()
    BagItemSearchBox:SetText("")
    W.Fire("INVENTORY_SEARCH_UPDATE")
    assert(view.scroll == 3, "a hidden search event changed the inventory")
    W.OpenBags()
    assert(view.scroll == 0, "a changed hidden search retained its old scroll offset")
    W.CloseBags()
    W.S.Set("bags", "bankView", W.NS.BagsBankView.CATEGORIES)
    W.OpenBank()
    W.Settle()
    assert(Watches(gear.events, "SPELLS_CHANGED") and not Watches(view.events, "TRADE_SHOW"),
        "bank-only display failed to isolate equipment from the closed backpack")
    W.CloseBank()
    W.Settle()
    assert(not Watches(gear.events, "SPELLS_CHANGED"), "bank closure kept the equipment display active")
    W.S.Set("bags", "bankView", W.NS.BagsBankView.TABS)
    W.OpenBank()
    W.Settle()
    assert(W.P.SlotCache.paused and not Watches(marker.events, "PLAYER_EQUIPMENT_CHANGED"),
        "native bank tabs armed the Suite slot cache or inventory upgrade display")
    W.CloseBank()

end

do
    local W = World(true)
    assert(W.S.SetMany("bags", { showRecent = true, showRecentGains = true }))
    W.EnterCombat()
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    W.fighting = false
    assert(not W.P.SlotCache.paused, "combat exit left slot cache paused")
    local listening = false
    for _, frame in ipairs(W.events.BAG_UPDATE_DELAYED or {}) do
        if frame == W.P.InventoryView.events then listening = true end
    end
    assert(listening, "closed bag lost pickup observer")
end

-- Closed-bag combat end with pickup totals: Recent needs current stack counts,
-- not a visual reread of every occupied slot's quest table. Opening afterwards
-- still rebuilds the slot cache, including loot, stack and quest changes.
local function OccupiedCarried(W)
    local n = 0
    for bag = 0, 5 do
        for slot = 1, W.sizes[bag] or 0 do
            if W.Item(bag, slot) then n = n + 1 end
        end
    end
    return n
end

do
    local W = World(true)
    assert(W.S.SetMany("bags", { showRecent = true, showRecentGains = true }))
    W.CloseBags()
    W.Settle()
    W.EnterCombat()
    W.Put(1, 11, 950, 3)
    W.LeaveCombat()
    W.Frame()
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Settle()
    local recent = W.P.InventoryIndex.Recent()
    assert(recent.gains[950] and recent.gains[950].added == 3, "world entry swallowed combat loot")
end

-- The first bag may have been counted before a move into a later bag.
-- Restart on the content event even if the native combat flag lingers.
do
    local W = World(true)
    assert(W.S.SetMany("bags", { showRecent = true, showRecentGains = true }))
    W.CloseBags()
    W.Settle()
    W.EnterCombat()
    W.Put(1, 11, 950, 3)
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    W.Frame()
    W.items[1][12], W.items[0][1] = W.items[0][1], nil
    W.Fire("BAG_UPDATE", 0)
    W.Fire("BAG_UPDATE", 1)
    W.Fire("BAG_UPDATE_DELAYED")
    W.fighting = false
    W.Settle()
    local gains = W.P.InventoryIndex.Recent().gains
    assert(gains[950] and gains[950].added == 3 and not gains[101], "move during combat exit counted an extra stack")
end

local function RecentGains(W)
    local recent = W.P.InventoryIndex.Recent()
    return recent and recent.gains
end

do
    local W = World(true)
    assert(W.S.SetMany("bags", { showRecent = true, showRecentGains = true }))
    W.CloseBags()
    W.Settle()
    W.EnterCombat()
    W.Settle()
    assert(W.P.BagsIdle.paused, "recent counts kept closed bags awake in combat")
    local lines = BagsLines(function()
        W.Put(1, 11, 950, 3)
        W.Put(0, 2, 102, 9, { quest = true })
        Fight(W)
        W.Settle()
    end)
    assert(lines == 0, "closed bags with pickup totals ran " .. lines .. " lines in combat")

    W.calls.info, W.calls.quest = 0, 0
    local slots, sync, summedSlots = W.P.SlotCache, W.P.SlotCache.Sync, 0
    slots.Sync = function(bag, countsOnly, totals)
        local size, summed = sync(bag, countsOnly, totals)
        if summed then
            assert(countsOnly and totals, "a visual scan accumulated pickup totals")
            summedSlots = summedSlots + size
        end
        return size, summed
    end
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    W.Frame() -- UnitAffectingCombat can outlast lockdown and the regen tick.
    W.fighting = false
    W.Settle()
    slots.Sync = sync
    local occupied = OccupiedCarried(W)
    assert(summedSlots >= occupied, "closed pickup totals made a second pass over the bag cache")
    assert(W.calls.quest == 0, "closed combat-end totals read quest info: " .. W.calls.quest)
    assert(W.calls.info == occupied, "closed combat-end totals reread " .. W.calls.info
        .. " item tables, occupied " .. occupied)
    local gains = RecentGains(W)
    assert(gains and gains[950] and gains[950].added == 3, "combat loot was not counted after combat")
    assert(gains[102] and gains[102].added == 4, "a grown stack was not counted after combat")

    W.calls.info, W.calls.quest = 0, 0
    W.Put(0, 3, 101, 2)
    W.BagChanged(0)
    W.Settle()
    gains = RecentGains(W)
    assert(gains[101] and gains[101].added == 2, "a closed pickup after combat was not counted")
    assert(W.calls.quest == 0, "a closed pickup after combat read quest info: " .. W.calls.quest)

    -- A slot event between counting and first display supersedes the
    -- cached item. Other slots need only their missing quest metadata.
    W.Put(0, 4, 104, 7, { locked = true, quest = true })
    W.Fire("ITEM_LOCK_CHANGED", 0, 4)
    local _, unknownQuest, countedVersion = W.P.SlotCache.Get(0, 2)
    assert(unknownQuest == nil, "pickup count published a stale quest marker")
    W.calls.info, W.calls.quest = 0, 0
    W.P.SlotCache.Sync(0)
    local _, nowQuest, displayVersion = W.P.SlotCache.Get(0, 2)
    assert(nowQuest and displayVersion ~= countedVersion, "quest metadata reused the incomplete slot version")
    local changed, marked = W.P.SlotCache.Get(0, 4)
    assert(changed.stackCount == 7 and changed.isLocked and marked, "slot change lost before quest refresh")
    assert(W.calls.info == 1 and W.calls.quest == W.sizes[0], "display reread unchanged item tables")
    W.P.SlotCache.Sync(0)
    assert(W.calls.info == 1 and W.calls.quest == W.sizes[0], "display did not settle the quest refresh")

    W.calls.info, W.calls.quest = 0, 0
    W.OpenBags()
    W.Settle()
    assert(Shows(W, 950) and Shows(W, 102), "opening after combat missed loot or the changed stack")
    local updated, quest = W.P.SlotCache.Get(0, 2)
    assert(updated.itemID == 102 and updated.stackCount == 9 and quest, "opening kept a stale quest slot")
    assert(W.calls.quest > 0, "opening after combat skipped the visual quest reread")
    AssertClean(W, "closed combat-end totals")
end

do
    local secret = {}
    local W = World(true, function(v) return rawequal(v, secret) end)
    assert(W.S.SetMany("bags", { showRecent = true, showRecentGains = true }))
    W.Settle()
    local slots, info = W.P.SlotCache, C_Container.GetContainerItemInfo
    slots.Sync(0)
    W.Fire("ITEM_LOCK_CHANGED", 0, 3)
    W.calls.quest = 0
    slots.Sync(0, true)
    slots.Sync(0)
    assert(W.calls.quest == 1, "one slot event forced a quest scan of the entire bag")

    W.EnterCombat()
    W.Settle()
    W.Put(0, 2, 950, 4, { quest = true })
    C_Container.GetContainerItemInfo = function(bag, slot)
        if bag == 0 and slot == 2 then return secret end
        return info(bag, slot)
    end
    W.LeaveCombat()
    W.Settle()
    assert(slots.dirtySlots[2] and slots.Get(0, 2) == nil, "unreadable slot was cached as current")
    C_Container.GetContainerItemInfo = info
    W.OpenBags()
    W.Settle()
    local found, quest = slots.Get(0, 2)
    assert(found and found.itemID == 950 and quest and Shows(W, 950), "unreadable slot did not recover on open")
    W.CloseBags()
    W.Settle()
    slots.MarkBag(0)
    slots.Sync(0, true)
    W.Put(0, 2, 102, 5)
    W.Fire("UNIT_QUEST_LOG_CHANGED", "player")
    slots.Sync(0)
    found, quest = slots.Get(0, 2)
    assert(found.itemID == 102 and not quest, "quest event did not supersede the counts-only sync")
    AssertClean(W, "closed counts and late metadata")
end

do
    local W = World(true)
    assert(W.S.SetMany("bags", { showRecent = true, showRecentGains = true }))
    W.CloseBags()
    W.Settle()
    W.EnterCombat()
    W.Settle()
    W.calls.info, W.calls.quest = 0, 0
    W.LeaveCombat()
    W.Settle()
    assert(W.calls.quest == 0, "an unchanged closed combat end still read quest info")
    assert(not RecentGains(W) or not RecentGains(W)[950], "an unchanged combat end invented a pickup")
    W.EnterCombat()
    W.Settle()
    assert(W.P.BagsIdle.paused and W.P.SlotCache.paused, "re-entering combat left closed bags awake")
    W.LeaveCombat()
    W.Settle()
    W.OpenBags()
    W.Settle()
    assert(Shows(W, 101), "re-entering combat hid the unchanged inventory")
    AssertClean(W, "unchanged combat end")
end

do
    local W = World(true)
    assert(W.S.SetMany("bags", { showRecent = true, showRecentGains = true }))
    W.OpenBags()
    W.Settle()
    W.EnterCombat()
    W.Settle()
    assert(not W.P.BagsIdle.paused, "an open bag was paused")
    W.Put(1, 11, 950, 3)
    W.BagChanged(1)
    W.LeaveCombat()
    W.Settle()
    local gains = RecentGains(W)
    assert(Shows(W, 950) and gains and gains[950] and gains[950].added == 3,
        "combat loot in an open bag was missing after combat")
    W.EnterCombat()
    W.Settle()
    W.LeaveCombat()
    W.Settle()
    assert(Shows(W, 950), "re-entering combat lost the open bag contents")
    AssertClean(W, "open combat-end totals")
end

do
    local W = World(true)
    assert(W.S.SetMany("bags", { showRecent = true, showRecentGains = true }))
    W.CloseBags()
    W.Settle()
    W.sizes[1] = 22
    W.EnterCombat()
    W.Put(1, 21, 950, 1)
    W.LeaveCombat()
    W.Settle()
    local gains = RecentGains(W)
    assert(gains and gains[950] and gains[950].added == 1, "a slot in a resized bag was missed after combat")
    W.OpenBags()
    W.Settle()
    assert(Shows(W, 950), "opening missed loot from a resized bag")
    AssertClean(W, "resized bag combat end")
end

for _, unprotected in ipairs({ true, false }) do
    local label = (unprotected and "stock" or "protected") .. " bags, " .. client
    local W = World(unprotected)
    assert(not W.P.UpgradeMarker.dirty, label .. ": the upgrade marker never settled before the fight")
    assert(forever or W.M.pending[960], label .. ": no item level badge waits for item data")
    local registered = Registrations(W)
    local gearRevision = W.P.PlayerGear.revision
    local goldBefore = W.M.windows[W.CF].goldLabel:GetText()
    W.EnterCombat()
    W.Settle()
    assert(W.P.BagsIdle.paused, label .. ": a fight with the bags closed did not pause them")

    -- The fight itself: loot, money, equipment, quests, reputation.
    local earned = TodayEarned(W)
    W.money = W.money + 4321
    W.Put(1, 11, 950, 3)
    if forever then W.Put(KEYRING, 2, 901) end
    W.data[960].cached = true
    local lines, files = BagsLines(function()
        Fight(W)
        W.Fire("GET_ITEM_INFO_RECEIVED", 960, true)
        W.Settle()
    end)
    assert(lines == 0, label .. ": closed bags ran " .. lines .. " lines in combat (" .. files .. ")")

    W.LeaveCombat()
    W.Settle()
    assert(not W.P.BagsIdle.paused, label .. ": the fight's end did not wake the bags")
    local same, change = SameRegistrations(registered, Registrations(W))
    assert(same, label .. ": waking did not restore the event registrations: " .. tostring(change))
    assert(TodayEarned(W) == earned + 4321, label .. ": the gold history lost the fight's income")
    assert(W.M.windows[W.CF].goldLabel:GetText() == goldBefore, label .. ": invisible session footer was painted")
    W.OpenBags()
    W.Settle()
    local gold = W.M.windows[W.CF].goldLabel:GetText()
    assert(gold ~= goldBefore and gold:find(S_MONEY(4321), 1, true), label .. ": visible session footer missed the combat gain")
    assert(W.P.PlayerGear.revision > gearRevision, label .. ": stale gear eligibility after reopening")
    assert(Shows(W, 950), label .. ": loot from the fight is missing")
    assert(not W.M.pending[960], label .. ": a badge still waits for data that arrived in the fight")
    if forever then assert(Shows(W, 901), label .. ": a key from the fight is missing") end

    -- Awake again: an open bag follows its events, also in combat.
    W.CloseBags()
    W.Settle()
    W.EnterCombat()
    W.Settle()
    W.Put(1, 12, 101, 1)
    W.BagChanged(1)
    W.OpenBags()
    W.Settle()
    assert(not W.P.BagsIdle.paused, label .. ": opening the bag in combat left it paused")
    if unprotected then
        assert(Shows(W, 101) and W.Item(1, 12), label .. ": a bag opened in combat shows stale contents")
        W.Put(1, 13, 102, 1)
        W.BagChanged(1)
        W.Settle()
        assert(Shows(W, 102), label .. ": an open bag stopped following its contents in combat")
    end
    W.CloseBags()
    W.Settle()
    assert(W.P.BagsIdle.paused, label .. ": closing the last window in combat did not pause")
    lines, files = BagsLines(function() Fight(W) end)
    assert(lines == 0, label .. ": closed bags ran " .. lines .. " lines after a reopen (" .. files .. ")")
    -- Any read while paused resumes the slot cache with every container stale.
    W.Put(1, 14, 103, 1)
    local Slots = W.P.SlotCache
    Slots.Sync(1)
    local info = Slots.Get(1, 14)
    assert(Slots.paused and info and info.itemID == 103, label .. ": isolated read returned stale slots or armed the closed cache")

    -- An open bank keeps the Bags awake.
    W.LeaveCombat()
    W.Settle()
    W.OpenBank()
    W.EnterCombat()
    W.Settle()
    assert(not W.P.BagsIdle.paused, label .. ": an open bank window was paused")
    W.CloseBank()
    W.Settle()
    assert(W.P.BagsIdle.paused, label .. ": closing the bank in combat did not pause")
    W.LeaveCombat()
    W.Settle()
    AssertClean(W, label)
end

print("Bags run no code in a fight with every window closed, and catch up afterwards: " .. client)
