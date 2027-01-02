-- DataTexts places that are configured but not shown when the bars refresh
-- (a Mouseover bar not hovered yet, a bar a load condition hides) work once
-- they show, on Retail and WoW Forever:
--   * a Hearthstone place has its Hearthstone: the text names it and the
--     secure overlay uses it (hovering a Mouseover bar only rebinds);
--   * Retail: a Crests place observes the season's upgrade stages.
-- Bars that only combat shows, and every bar of a reload in combat, show
-- the current data, read once for all places of a source.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local IN_COMBAT, MOUSEOVER = 3, 4

local function Choice(NS, key)
    for index, value in ipairs(NS.DataTextSourceKeys) do
        if value == key then return index end
    end
    error("unknown DataText source " .. key)
end

local function World(flavor, extra)
    return H.New(root, flavor, { clientSecurity = true, beforeModules = function(world)
        local G = world.G
        G.GetMoney = function() return 120000 end
        G.C_Container = {
            GetContainerNumSlots = function() return 20 end,
            GetContainerNumFreeSlots = function() return 8, 0 end,
        }
        G.PlayerHasToy = function() return false end
        G.C_Item = {
            GetItemCount = function(id) return id == 6948 and 1 or 0 end,
            GetItemInfo = function(id)
                return id == 6948 and "Hearthstone" or nil, nil, nil, nil, nil, nil, nil, nil, nil, 134414
            end,
        }
        G.C_Spell = { GetSpellCooldownDuration = function() return nil end }
        if extra then extra(world) end
    end })
end

local function Hover(W, bar, place, hovered)
    bar.frame.mouseOver, place.mouseOver = hovered, hovered
    if hovered then
        W.Fire(bar.frame, "OnEnter")
        W.Fire(place, "OnEnter")
    else
        W.Fire(place, "OnLeave")
        W.Fire(bar.frame, "OnLeave")
    end
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local W = World(flavor)
    local G, S, NS = W.G, W.S, W.Suite
    function G.GameTooltip:SetItemByID(id) self.lines = { "item:" .. id } end
    W.LoadAddon("MSUF_Suite_DataTexts")
    local M = assert(S.instances.dataTexts)
    local A = W.private.DataTextActions
    S.Start()
    assert(S.SetMany("dataTexts", { enabled = true, bar1Enabled = true, bar1Visibility = MOUSEOVER,
        bar1Slot1 = Choice(NS, "clock"), bar1Slot2 = Choice(NS, "hearth"), bar1Slot3 = 1, bar1Slot4 = 1,
        bar1Slot5 = 1, bar1Slot6 = 1 }))
    local bar = assert(M.bars[1])
    local hearth = bar.slots[2]
    assert(not (M.activeSources or {})[hearth.source], "a Mouseover bar that is not hovered counted as shown")
    -- The first hover after login: the place names its Hearthstone and the
    -- overlay uses it.
    Hover(W, bar, hearth, true)
    assert(hearth.extra.hearth and hearth.extra.hearth.id == 6948,
        "the Hearthstone place of a Mouseover bar has no Hearthstone: " .. flavor)
    assert(hearth.text == "Hearthstone: Hearthstone",
        "the Hearthstone place of a Mouseover bar shows " .. tostring(hearth.text) .. ": " .. flavor)
    local overlay = A.overlay
    assert(overlay and overlay.shown and overlay.owner == hearth and overlay:GetAttribute("item1") == "item:6948",
        "the Hearthstone place of a Mouseover bar has no secure overlay: " .. flavor)
    local before = #W.secureActions
    W.Click(overlay)
    local used = W.secureActions[#W.secureActions]
    assert(#W.secureActions == before + 1 and used.type == "item" and used.item == "item:6948",
        "clicking the Hearthstone place of a Mouseover bar used nothing: " .. flavor)
    Hover(W, bar, hearth, false)
    W.Fire(overlay, "OnLeave")
    G.C_Item.GetItemCount = function() return 0 end
    W.Event("BAG_UPDATE_DELAYED")
    assert(hearth.extra.hearth == nil, "hidden hearth place retained a lost item")
    Hover(W, bar, hearth, true)
    assert(not overlay.shown, "first show offered a stale secure hearth action")
    print("Suite DataTexts hidden places passed: " .. flavor)
end

-- The roster arrives after hover. Even when the online count stays the same,
-- the open tooltip must show the new zones without asking for another roster.
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local zone, online, requests, reads = "Stormwind", 1, 0, 0
    local W = World(flavor, function(world)
        local G = world.G
        G.IsInGuild = function() return true end
        G.C_GuildInfo = { GuildRoster = function() requests = requests + 1 end }
        G.GetNumGuildMembers = function() return 2, online end
        G.GetGuildRosterInfo = function(index)
            reads = reads + 1
            return index == 1 and "First" or "Second", nil, nil, 70, nil, zone, nil, nil, index <= online
        end
    end)
    local S, NS, tip = W.S, W.Suite, W.G.GameTooltip
    W.LoadAddon("MSUF_Suite_DataTexts")
    local M = assert(S.instances.dataTexts)
    S.Start()
    assert(S.SetMany("dataTexts", { enabled = true, bar1Enabled = true, bar1Visibility = MOUSEOVER,
        bar1Slot1 = Choice(NS, "clock"), bar1Slot2 = Choice(NS, "guild"), bar1Slot3 = 1, bar1Slot4 = 1,
        bar1Slot5 = 1, bar1Slot6 = 1 }))
    local bar = assert(M.bars[1])
    local guild = bar.slots[2]
    Hover(W, bar, guild, true)
    assert(requests == 1 and table.concat(tip.lines, "\n"):find(zone, 1, true), "missing initial guild tooltip")
    local function RefreshRoster()
        W.Event("GUILD_ROSTER_UPDATE")
        W.Advance(.21)
    end
    zone, reads = "Ironforge", 0
    W.Event("GUILD_ROSTER_UPDATE")
    RefreshRoster()
    local lines = table.concat(tip.lines, "\n")
    assert(lines:find(zone, 1, true) and not lines:find("Stormwind", 1, true), "stale guild zone after roster update")
    assert(reads == 1, "a roster burst should rebuild the guild tooltip just once")
    W.Advance(16)
    online = 2
    RefreshRoster()
    assert(table.concat(tip.lines, "\n"):find("Members online | 2", 1, true), "stale guild count")
    assert(requests == 1, "repainting the tooltip requested another roster")
    reads = 0
    tip:Hide()
    RefreshRoster()
    assert(not tip:IsShown() and reads == 0, "roster update reopened a hidden tooltip")
    tip:SetOwner(W.G.UIParent, "ANCHOR_TOP")
    tip:Show()
    RefreshRoster()
    assert(tip:IsOwned(W.G.UIParent) and reads == 0, "roster update replaced another tooltip")
end

-- Retail: a Crests place in the default "Observed upgrade stages" mode on a
-- Mouseover bar observes the season's stages while an item sits in
-- Blizzard's upgrade frame (ITEM_UPGRADE_MASTER_SET_ITEM;
-- C_ItemUpgrade.GetItemUpgradeItemInfo returns nothing once it closes), so
-- the place shows them when it is hovered later.
do
    local upgradeInfo, reads = nil, 0
    local stones = { name = "Valorstones", quantity = 1500, iconFileID = 1, discovered = true, maxQuantity = 2000, useTotalEarnedForMaxQty = false }
    local crest = { name = "Weathered Crest", quantity = 45, iconFileID = 2, discovered = true }
    local W = World("Mainline", function(world)
        local G = world.G
        G.C_Item = { GetItemCount = function() return 0 end, GetItemInfo = function() end }
        G.C_CurrencyInfo = { GetCurrencyInfo = function(id)
            reads = reads + 1
            if id == 3008 then return stones end
            if id == 3107 then return crest end
        end }
        G.C_ItemUpgrade = { GetItemUpgradeItemInfo = function() return upgradeInfo end }
    end)
    local S, NS = W.S, W.Suite
    W.LoadAddon("MSUF_Suite_DataTexts")
    local M = assert(S.instances.dataTexts)
    local X = W.private.DataTextSources
    S.Start()
    assert(S.SetMany("dataTexts", { enabled = true, bar1Enabled = true, bar1Visibility = MOUSEOVER,
        bar1Slot1 = Choice(NS, "clock"), bar1Slot2 = Choice(NS, "crests"), bar1Slot3 = 1, bar1Slot4 = 1,
        bar1Slot5 = 1, bar1Slot6 = 1 }))
    local bar = assert(M.bars[1])
    local crests = bar.slots[2]
    assert(S.Config("dataTexts").crestMode ~= NS.DataTextCrestMode.SELECTED, "the default crest mode is not Observed")
    upgradeInfo = { name = "Some Helm", upgradeCostTypesForSeason = {
        { orderIndex = 1, currencyID = 3008, sourceString = "a" },
        { orderIndex = 2, currencyID = 3107, sourceString = "b" } } }
    W.Event("ITEM_UPGRADE_MASTER_SET_ITEM")
    upgradeInfo = nil
    W.Step()
    assert(X.seasonCosts and #X.seasonCosts == 2,
        "a Crests place on a Mouseover bar did not observe the upgrade stages")
    Hover(W, bar, crests, true)
    assert(crests.text == "Crests: 1500 / 45", "the hovered Crests place shows " .. tostring(crests.text))

    local function Update(expected, keepHover)
        reads = 0
        W.Event("CURRENCY_DISPLAY_UPDATE", 3107)
        assert(crests.text == "Crests: " .. expected, "unexpected stock or season progress: " .. tostring(crests.text))
        assert(reads == 2, "one currency update should sample each of the two resources once")
        if not keepHover then W.Fire(crests, "OnEnter") end
        assert(reads == 2, "the tooltip read the same balances again")
        return table.concat(W.G.GameTooltip.lines, "\n")
    end
    crest.useTotalEarnedForMaxQty, crest.totalEarned, crest.maxQuantity = true, 90, 120
    crest.quantityEarnedThisWeek, crest.maxWeeklyQuantity = 5, 15
    local tooltip = Update("1500 / 45 (90/120)", true)
    assert(tooltip:find("Weathered Crest | 45 available", 1, true) and tooltip:find("Earned / season cap | 90 / 120", 1, true), tooltip)
    assert(not tooltip:find("2000", 1, true) and not tooltip:find("5 / 15", 1, true), "stock or weekly limit shown as a season cap")
    crest.quantity = 0
    Update("1500 / 0 (90/120)")
    crest.totalEarned = 120
    Update("1500 / 0 (120/120)")
    for _, limit in ipairs({ 0, -1, math.huge, W.secret }) do
        crest.maxQuantity = limit
        assert(not Update("1500 / 0", true):find("Earned / season cap", 1, true), "removed or unknown limit left a stale cap")
    end
    crest.maxQuantity, crest.totalEarned = 120, W.secret
    Update("1500 / 0")
    crest.totalEarned = nil
    Update("1500 / 0")
    crest.totalEarned, crest.useTotalEarnedForMaxQty = 90, W.secret
    Update("1500 / 0")
    crest.useTotalEarnedForMaxQty = nil
    Update("1500 / 0")
    crest.useTotalEarnedForMaxQty, crest.quantity = true, W.secret
    assert(not Update("1500"):find("Weathered Crest", 1, true), "an unreadable balance kept the old tooltip row")

    -- Neither a new currency with the same balance nor an item replacing it changes the bar text.
    local function Observe(cost)
        upgradeInfo = { name = "Another Helm", upgradeCostTypesForSeason = { cost } }
        W.Event("ITEM_UPGRADE_MASTER_SET_ITEM")
        upgradeInfo = nil
        return table.concat(W.G.GameTooltip.lines, "\n")
    end
    crest.quantity, crest.maxQuantity = 1500, 0
    tooltip = Observe({ orderIndex = 1, currencyID = 3107 })
    assert(crests.text == "Crests: 1500" and tooltip:find("Weathered Crest | 1500 available", 1, true), tooltip)
    crest.name = "Renamed Crest"
    W.Event("CURRENCY_DISPLAY_UPDATE", 3107)
    assert(table.concat(W.G.GameTooltip.lines, "\n"):find("Renamed Crest", 1, true), "a new name with the same balance left the old tooltip")
    local item, requests, itemReads = W.G.C_Item, 0, 0
    local loaded = { [71] = "Polished Stone" }
    item.GetItemCount = function() return 1500 end
    item.GetItemInfo = function(id) itemReads = itemReads + 1; return loaded[id] end
    item.RequestLoadItemDataByID = function(id) requests = requests + 1; assert(id == 72 or id == 73) end
    tooltip = Observe({ orderIndex = 1, itemID = 71 })
    assert(crests.text == "Crests: 1500" and tooltip:find("Polished Stone | 1500 available", 1, true), "rebind kept the currency tooltip")
    Observe({ orderIndex = 1, itemID = 72 })
    W.Event("BAG_UPDATE_DELAYED")
    Observe({ orderIndex = 1, itemID = 72 })
    assert(requests == 1, "an uncached crest item must be requested once")
    local before = itemReads
    W.Event("ITEM_DATA_LOAD_RESULT", 999, true)
    W.Event("ITEM_DATA_LOAD_RESULT", W.secret, true)
    assert(itemReads == before, "an unrelated item completion refreshed the crest place")
    loaded[72] = "Engraved Stone"
    W.Event("ITEM_DATA_LOAD_RESULT", 72, true)
    assert(crests.text == "Crests: 1500" and table.concat(W.G.GameTooltip.lines, "\n"):find("Engraved Stone | 1500 available", 1, true),
        "uncached crest item did not appear under the resting pointer")
    assert(not M.context.callbacks.ITEM_DATA_LOAD_RESULT, "completed crest load left a listener")
    Observe({ orderIndex = 1, itemID = 73 })
    Hover(W, bar, crests, false)
    before = itemReads
    W.Event("ITEM_DATA_LOAD_RESULT", 73, true)
    Observe({ orderIndex = 1, itemID = 74 })
    assert(requests == 2 and itemReads == before and not M.context.callbacks.ITEM_DATA_LOAD_RESULT, "a hidden crest place kept loading items")

    crest.maxQuantity = 120
    crest.quantity, crest.totalEarned = 7, 0
    assert(S.SetMany("dataTexts", { crestMode = NS.DataTextCrestMode.SELECTED, crestCurrencyIDs = "3107,3008", crestSeparator = " + " }))
    Hover(W, bar, crests, true)
    tooltip = Update("7 (0/120) + 1500")
    assert(tooltip:find("Selected crest currencies", 1, true) and not tooltip:find("Some Helm", 1, true), "selected currencies used the observed item")
    print("Suite DataTexts hidden Crests place passed: Mainline")
end

------------------------------------------------------------------ first shown in combat
-- One bar per entry of bars: its visibility mode and the source keys of its places. settings: further options.
local function CombatWorld(flavor, reload, bars, extra, settings)
    local errors, reads = {}, {}
    local function Read(name, ...)
        reads[name] = (reads[name] or 0) + 1
        return ...
    end
    local W = H.New(root, flavor, { clientSecurity = true, dispatchErrors = errors, beforeModules = function(world)
        extra(world.G, Read)
    end })
    W.LoadAddon("MSUF_Suite_DataTexts")
    local S, NS = W.S, W.Suite
    for _, key in ipairs(NS.SuiteOrder) do S.Config(key).enabled = false end
    local config = S.Config("dataTexts")
    config.enabled = true
    for key, value in pairs(settings or {}) do config[key] = value end
    for index, bar in ipairs(bars) do
        config["bar" .. index .. "Enabled"], config["bar" .. index .. "Visibility"] = true, bar[1]
        for slot = 1, 6 do config["bar" .. index .. "Slot" .. slot] = bar[slot + 1] and Choice(NS, bar[slot + 1]) or 1 end
    end
    if reload then
        W.G.UnitAffectingCombat = function() return true end
        NS.startingBeforeLockdown = true
    end
    S.Start()
    NS.startingBeforeLockdown = nil
    local M = S.instances.dataTexts
    return W, M, reads, errors, function(bar, slot) return M.bars[bar].slots[slot].text end
end

local function Providers(G, Read)
    G.HasNewMail = function() return Read("mail", true) end
    G.C_EquipmentSet = {
        GetEquipmentSetIDs = function() return Read("equipmentSet", { 77 }) end,
        GetEquipmentSetInfo = function(id) return "Test Gear", 1, id, true end,
    }
    G.C_ClassTalents = {
        GetLastSelectedSavedConfigID = function() return Read("talentLoadout", 111) end,
        GetStarterBuildActive = function() return false end,
    }
    G.C_Traits = { GetConfigInfo = function() return { name = "Previous" } end }
    G.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return 63 end }
    G.C_MythicPlus = { GetOwnedKeystoneLevel = function() return Read("keystone", 11) end,
        GetOwnedKeystoneChallengeMapID = function() return 140 end }
    G.C_ChallengeMode = { GetMapUIInfo = function() return "Test Map" end }
end

local PROVIDERS = {
    Mainline = { "mail", "equipmentSet", "talentLoadout", "keystone" },
    Forever = { "mail", "equipmentSet" },
}
local PROVIDER_TEXT = { mail = "Mail: New mail", equipmentSet = "Equipment set: Test Gear",
    talentLoadout = "Talent loadout: Previous", keystone = "Mythic+ Keystone: +11 Test Map" }
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local kinds = PROVIDERS[flavor]
    for _, reload in ipairs({ false, true }) do
        local mode = reload and 1 or IN_COMBAT
        local W, M, reads, errors, Text = CombatWorld(flavor, reload, { { mode, unpack(kinds) }, { mode, unpack(kinds) } },
            Providers)
        if not reload then W.SetCombat(true) end
        for slot, kind in ipairs(kinds) do
            for bar = 1, 2 do
                assert(Text(bar, slot) == PROVIDER_TEXT[kind], ("%s in combat shows %s: %s%s"):format(kind,
                    tostring(Text(bar, slot)), flavor, reload and " reload" or ""))
            end
            assert(reads[kind] == 1, kind .. " was read once per place: " .. flavor)
        end
        assert(#errors == 0, errors[1])
        -- The one read is no subscription: a bar shown after combat reads again.
        W.SetCombat(false)
        if not reload then
            local before = reads.mail
            M.bars[1].frame:SetShown(true)
            assert(reads.mail == before + 1, "a bar shown after combat kept the old mail state: " .. flavor)
        end
    end
    print("Suite DataTexts places first shown in combat passed: " .. flavor)
end

-- WoW Forever: a Supplies place first painted by such a bar counts its items, asks for no more than one bag read and
-- leaves no listener behind. Item 7 has no item data yet.
for items, shown in pairs({ ["2512"] = "42", [""] = "\226\128\148", ["7"] = "\226\128\148" }) do
    for _, reload in ipairs({ false, true }) do
        local W, M, reads, errors, Text = CombatWorld("Forever", reload,
            { { reload and 1 or IN_COMBAT, "supplies", "supplies" }, { 1, "gold" } }, function(G, Read)
                G.GetMoney = function() return 170000 end
                G.NUM_BAG_SLOTS = 4
                G.C_Container = { GetContainerNumSlots = function(bag) return Read("bag" .. bag, 0) end }
                G.C_PaperDollInfo = { GetInventorySlotInfo = function() return 0 end }
                G.GetInventoryItemID = function() end
                G.C_Item = { GetItemCount = function() return 42 end, RequestLoadItemDataByID = function() end,
                    GetItemInfo = function(id) return id ~= 7 and "Arrows" or nil end }
            end, { suppliesItems = items })
        if not reload then W.SetCombat(true) end
        assert(#errors == 0 and W.S.states.dataTexts.active and not W.S.states.dataTexts.error,
            "a Supplies place stopped the data bars: " .. tostring(errors[1] or W.S.states.dataTexts.error))
        assert(Text(1, 1) == "Supplies: " .. shown and Text(1, 2) == Text(1, 1),
            ("Supplies of '%s' in combat show %s"):format(items, tostring(Text(1, 1))))
        assert(M.bars[1].frame:IsVisible() and M.bars[2].frame:IsVisible() and Text(2, 1) == "Gold: 17g")
        assert(reads.bag0 == 1, "the bags were searched once per place")
        for _, frame in ipairs(W.frames) do
            assert(not frame.events.GET_ITEM_INFO_RECEIVED and not frame.events.PLAYER_EQUIPMENT_CHANGED,
                "a hidden Supplies place kept listening")
        end
    end
end
print("Suite DataTexts Supplies first shown in combat passed: Forever")

-- What changed while a bar was hidden shows once combat reveals the bar or the pointer finds it: every source is read
-- once as combat starts. Bar 4 stays hidden (in an instance) and reads nothing.
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local money, free, reward = 170000, 7, false
    local W, M, reads, errors, Text = CombatWorld(flavor, false, { { 1, "gold" },
        { IN_COMBAT, "gold", "bags", flavor == "Mainline" and "vault" or nil }, { MOUSEOVER, "gold" }, { IN_COMBAT, "durability" } },
        function(G, Read)
            G.GetMoney = function() return Read("gold", money) end
            G.C_Container = { GetContainerNumSlots = function(bag) return Read("bag" .. bag, bag == 0 and 16 or 0) end,
                GetContainerNumFreeSlots = function(bag) return bag == 0 and free or 0, 0 end }
            G.GetInventoryItemDurability = function() Read("durability") end
            G.IsInInstance = function() return true end
            G.C_WeeklyRewards = { HasAvailableRewards = function() return reward end, GetActivities = function() return {} end }
        end, { bagBadge = true, bar4LoadCondHideInInstance = true })
    W.Suite.Client.HasAddOn = function() return true end
    local function Fight(gold, bags, vault)
        W.Advance(1)
        local before = reads.gold
        W.SetCombat(true)
        local bar, place = M.bars[3], M.bars[3].slots[1]
        Hover(W, bar, place, true)
        W.Advance(3)
        assert(M.bars[2].frame:IsVisible() and bar.frame:GetAlpha() == 1)
        for index = 1, 3 do
            assert(Text(index, 1) == gold, ("bar %d shows %s in combat, not %s: %s"):format(index, tostring(Text(index, 1)),
                gold, flavor))
        end
        assert(Text(2, 2) == bags and M.bars[2].badge.text == bags, "a bar kept its bag space from before it was hidden: " .. flavor)
        assert(flavor == "Forever" or Text(2, 3) == vault, "the Great Vault place shows " .. tostring(Text(2, 3)))
        assert(reads.gold == before + 1 and not reads.durability,
            "the hidden bars did not share one read as combat started, or one that stays hidden was read: " .. flavor)
        Hover(W, bar, place, false)
        W.SetCombat(false)
    end
    money, free = 830000, 3
    W.Event("PLAYER_MONEY")
    Fight("Gold: 83g", "Bags: 3/16", "Great Vault: 0 / 0 slots")
    money, free, reward = 840000, 2, true
    W.Event("PLAYER_MONEY")
    Fight("Gold: 84g", "Bags: 2/16", "Great Vault: Reward available")
    assert(#errors == 0, errors[1])
    print("Suite DataTexts hidden values as combat starts passed: " .. flavor)
end

-- FPS stays live in a fight, the latency beside it does not: a bar that combat or the pointer reveals takes the
-- latency of the start of that fight, like the plain latency place next to it.
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local world = 35
    local function Client(G)
        G.GetFramerate = function() return 60 end
        G.GetNetStats = function() return 0, 0, 20, world end
    end
    local W, M, _, errors, Text = CombatWorld(flavor, false,
        { { IN_COMBAT, "fpsLatency", "latency" }, { MOUSEOVER, "fpsLatency" } }, Client)
    local function Fight()
        W.Advance(60)
        W.SetCombat(true)
        Hover(W, M.bars[2], M.bars[2].slots[1], true)
        W.Advance(3)
        for bar = 1, 2 do
            assert(Text(bar, 1) == "FPS / World: 60 / " .. world .. " ms",
                ("bar %d shows %s at a latency of %d: %s"):format(bar, tostring(Text(bar, 1)), world, flavor))
        end
        assert(Text(1, 2) == "World: " .. world .. " ms")
        Hover(W, M.bars[2], M.bars[2].slots[1], false)
        W.SetCombat(false)
    end
    Fight()
    world = 400
    Fight()
    local reloaded
    W, M, _, reloaded, Text = CombatWorld(flavor, true, { { 1, "fpsLatency" } }, Client)
    assert(Text(1, 1) == "FPS / World: 60 / 400 ms", "a reload in combat shows " .. tostring(Text(1, 1)) .. ": " .. flavor)
    assert(#errors == 0 and #reloaded == 0, errors[1] or reloaded[1])
    print("Suite DataTexts latency beside FPS in combat passed: " .. flavor)
end

-- A reload in combat: a Hearthstone place names its Hearthstone at once, and its overlay uses it after the fight.
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local W, M, reads, errors, Text = CombatWorld(flavor, true, { { 1, "hearth", "hearth", "gold" } }, function(G, Read)
        G.GetMoney = function() return 170000 end
        G.PlayerHasToy = function() return false end
        G.C_Item = { GetItemCount = function(id) return Read("count", id == 6948 and 1 or 0) end,
            GetItemInfo = function(id) return id == 6948 and "Hearthstone" or nil, nil, nil, nil, nil, nil, nil, nil, nil, 134414 end }
        G.C_Spell = { GetSpellCooldownDuration = function() return nil end }
    end)
    function W.G.GameTooltip:SetItemByID(id) self.lines = { "item:" .. id } end
    local bar, overlay = M.bars[1], nil
    for slot = 1, 2 do
        assert(Text(1, slot) == "Hearthstone: Hearthstone" and bar.slots[slot].iconCount == 1,
            ("the Hearthstone place shows %s after a reload in combat: %s"):format(tostring(Text(1, slot)), flavor))
    end
    assert(Text(1, 3) == "Gold: 17g" and reads.count == 1, "the owned Hearthstones were not read once: " .. flavor)
    overlay = W.private.DataTextActions.overlay
    assert(not overlay or not overlay.shown, "a reload in combat attached the secure overlay: " .. flavor)
    W.G.UnitAffectingCombat = function() return false end
    W.SetCombat(false)
    Hover(W, bar, bar.slots[1], true)
    overlay = W.private.DataTextActions.overlay
    assert(overlay.shown and overlay:GetAttribute("item1") == "item:6948",
        "the Hearthstone place has no secure overlay after the fight: " .. flavor)
    assert(#errors == 0, errors[1])
    print("Suite DataTexts Hearthstone after a reload in combat passed: " .. flavor)
end

-- Unprotected Mouseover and HUD-0% DataText bars hide bar.visual instead of rendering at alpha 0,
-- while dropping non-FPS source work until hovered or restored; state-driven bars keep bar.visual shown.
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local money = 150000
    local W, M, reads, errors, Text = CombatWorld(flavor, false,
        { { MOUSEOVER, "gold" }, { 1, "gold" }, { IN_COMBAT, "gold" } },
        function(G, Read) G.GetMoney = function() return Read("gold", money) end end)
    local moBar, alwaysBar, driverBar = M.bars[1], M.bars[2], M.bars[3]
    assert(moBar.frame:IsVisible() and not moBar.visual:IsShown() and moBar.frame:GetAlpha() == 1,
        "mouseover bar did not hide bar.visual while keeping frame hitbox: " .. flavor)
    assert(alwaysBar.visual:IsShown() and M.activeSources.gold, "always bar should be visible and active: " .. flavor)
    Hover(W, moBar, moBar.slots[1], true)
    assert(moBar.visual:IsShown() and Text(1, 1) == "Gold: 15g", "hovered mouseover bar did not reveal visual: " .. flavor)
    Hover(W, moBar, moBar.slots[1], false)
    assert(not moBar.visual:IsShown(), "leaving mouseover bar did not re-hide visual: " .. flavor)
    W.Suite.HUDVisibility.Changed({ dataTexts = true }, 0, true)
    assert(not alwaysBar.visual:IsShown() and not M.activeSources.gold,
        "HUD 0% did not hide unprotected DataTexts visual and stop non-FPS sources: " .. flavor)
    assert(not driverBar.visual:IsShown() and driverBar.frame:GetAlpha() == 1,
        "unprotected state-driven bar must hide bar.visual instead of rendering at alpha 0: " .. flavor)
    -- A protected visual still falls back safely to frame alpha.
    local prevProtected = driverBar.visual.IsProtected
    driverBar.visual.IsProtected = function() return true end
    W.Suite.HUDVisibility.Changed({}, 1, false)
    W.Suite.HUDVisibility.Changed({ dataTexts = true }, 0, true)
    assert(driverBar.visual:IsShown() and driverBar.frame:GetAlpha() == 0,
        "protected bar.visual must keep visual shown and fall back to frame alpha: " .. flavor)
    driverBar.visual.IsProtected = prevProtected
    W.Suite.HUDVisibility.Changed({}, 1, false)
    W.Suite.HUDVisibility.Changed({ dataTexts = true }, 0, true)
    assert(not driverBar.visual:IsShown() and driverBar.frame:GetAlpha() == 1,
        "unprotected bar.visual did not return to visual hide: " .. flavor)
    local before = reads.gold
    money = 250000
    W.Event("PLAYER_MONEY")
    assert(reads.gold == before, "HUD-hidden DataTexts bar still read money events: " .. flavor)
    Hover(W, alwaysBar, alwaysBar.slots[1], true)
    assert(alwaysBar.visual:IsShown() and M.activeSources.gold and Text(2, 1) == "Gold: 25g",
        "hovering a HUD-0% bar with hoverReveal did not wake visual and repaint: " .. flavor)
    Hover(W, alwaysBar, alwaysBar.slots[1], false)
    assert(not alwaysBar.visual:IsShown() and not M.activeSources.gold,
        "leaving HUD-0% bar did not re-hide visual: " .. flavor)
    W.Suite.HUDVisibility.Changed({}, 1, false)
    assert(alwaysBar.visual:IsShown() and M.activeSources.gold, "restoring HUD opacity did not show visual: " .. flavor)
    assert(#errors == 0, errors[1])
    print("Suite DataTexts visual hide and HUD-0% dormancy passed: " .. flavor)
end
