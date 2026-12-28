local root = assert(arg[1], "repository root required")
-- Merchant helpers (repair, junk selling) and quest automation: which visits
-- spend money, what stays manual, and which events stay registered.
local secret = {}
issecretvalue = function(value) return value == secret end
local combat, shift = false, false
local repairs, messages = {}, {}
local money, repairCost, canRepair, merchantRepairs = 500000, 30000, true, true
local guildAllowed, guildAllowance, guildFunds = false, 0, 0
local nativeJunk, nativeEnabled, nativeRequests = 3, true, 0

InCombatLockdown = function() return combat end
IsShiftKeyDown = function() return shift end
CanMerchantRepair = function() return merchantRepairs end
GetRepairAllCost = function() return repairCost, canRepair end
GetMoney = function() return money end
RepairAllItems = function(guild) repairs[#repairs + 1] = guild == true and "guild" or "own" end
CanGuildBankRepair = function() return guildAllowed end
GetGuildBankWithdrawMoney = function() return guildAllowance end
GetGuildBankMoney = function() return guildFunds end
C_MerchantFrame = {
    IsSellAllJunkEnabled = function() return nativeEnabled end,
    GetNumJunkItems = function() return nativeJunk end,
    SellAllJunkItems = function() nativeRequests = nativeRequests + 1 end,
}

local suite = { instances = {} }
suite.Availability = function(id) assert(id == "qol"); return true end
suite.Public = function(value) return not issecretvalue(value) end
suite.Number = function(value) return suite.Public(value) and type(value) == "number" and value == value end
suite.Finite = function(value) return suite.Number(value) and value > -math.huge and value < math.huge end
suite.Text = function(value) return value end
function suite.Install(id, module)
    assert((id == "qol" or id == "quests") and not suite.instances[id])
    suite.instances[id] = module
end
local owner = {
    Safety = { IsForbidden = function(frame) return frame and frame.forbidden end },
    IsCombatLocked = function() return combat end,
    InCombat = function(event) return combat or event == "PLAYER_REGEN_DISABLED" end,
    Print = function(message) messages[#messages + 1] = message end,
}
dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua").DisabledProtection(root, owner, suite)
for _, file in ipairs({ "Merchant", "QuestHelpers" }) do
    assert(loadfile(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_QualityOfLife", file) .. ".lua"))(
        "MSUF_Suite_QualityOfLife", { NS = owner, Suite = suite })
end

local function Context()
    local context = { events = {} }
    context.callbacks = context.events
    function context:Event(name, callback) self.events[name] = callback end
    function context:RemoveEvent(name) self.events[name] = nil end
    return context
end
local function Fire(module, name, ...)
    local callback = assert(module.context.events[name], "missing event " .. name)
    callback(module, name, ...)
end
------------------------------------------------------------------ merchant
local merchant = assert(suite.instances.qol)
merchant.active = true
merchant.context = Context()
merchant.config = { repair = true, repairLimit = 50, guildRepair = false, repairFallback = true,
    autoJunk = true, junkReport = true }
merchant:Enable()
assert(merchant.context.events.MERCHANT_SHOW and merchant.context.events.MERCHANT_CLOSED
    and not merchant.context.events.BAG_UPDATE_DELAYED, "merchant events were not registered on demand")

-- A visit repairs within the limit and delegates the eligible junk list to
-- Blizzard's native action (which applies backpack and bag exclusions).
Fire(merchant, "MERCHANT_SHOW")
assert(#repairs == 1 and repairs[1] == "own", "a repair within the limit did not use the player's money")
assert(nativeRequests == 1 and merchant.saleRequested,
    "junk was not delegated to Blizzard's native merchant API")
Fire(merchant, "MERCHANT_SHOW")
assert(nativeRequests == 1, "duplicate merchant event repeated the sale")
Fire(merchant, "MERCHANT_CLOSED")
assert(messages[1] == "Junk sale requested." and not merchant.saleRequested
    and not merchant.context.events.BAG_UPDATE_DELAYED, "closing the merchant misreported the request")
nativeJunk = 0

-- Costs above the limit or above the player's money are never paid.
repairs = {}
repairCost = 600000
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
repairCost, money = 30000, 1000
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
money = 500000
assert(#repairs == 0, "a repair above the limit or the player's money was paid")

-- Guild repair first; without guild money the fallback decides.
merchant.config.guildRepair = true
guildAllowed, guildAllowance, guildFunds = true, -1, 100000
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
guildFunds = 0
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
merchant.config.repairFallback = false
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
assert(#repairs == 2 and repairs[1] == "guild" and repairs[2] == "own",
    "guild repair did not come first or the fallback setting was ignored")
merchant.config.guildRepair, merchant.config.repairFallback = false, true

-- A secret cost never authorizes a repair.
repairs = {}
repairCost = secret
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
repairCost = 30000
assert(#repairs == 0, "a secret repair cost was paid")
merchantRepairs = secret
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
merchantRepairs = true
assert(#repairs == 0, "an unreadable merchant repair capability authorized spending")

-- Native availability, unreadable counts, Shift and combat all fail closed.
repairs, messages = {}, {}
merchant.config.repair = false
nativeJunk = 14
nativeEnabled = false
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
nativeEnabled = secret
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
nativeEnabled, nativeJunk = true, secret
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
nativeJunk = math.huge
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
nativeJunk = 0
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
nativeJunk = 14
shift = secret
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
shift = true
Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
shift, combat = false, true
Fire(merchant, "MERCHANT_SHOW")
combat = false
Fire(merchant, "MERCHANT_CLOSED")
assert(nativeRequests == 1 and #messages == 0,
    "native gating, unreadable count, Shift or combat did not pause junk selling")

Fire(merchant, "MERCHANT_SHOW")
Fire(merchant, "MERCHANT_CLOSED")
assert(nativeRequests == 2 and messages[1] == "Junk sale requested.",
    "normal merchant visit did not resume native junk selling")

-- Turning both helpers off releases the merchant events.
merchant.config.repair, merchant.config.autoJunk = false, false
merchant:Refresh()
assert(not next(merchant.context.events), "disabled merchant helpers kept their events")
merchant:Disable()
print("Suite merchant: repair limits, guild order, native junk, pauses and events passed")

------------------------------------------------------------------ quests
local accepted, completed, rewards, selected = 0, 0, {}, {}
local questID, questCost, questChoices, completable = 101, 0, 1, true
local accountDone, trivial, logIndex, questInfo = {}, {}, {}, {}
local active, available = {}, {}
GetQuestMoneyToGet = function() return questCost end
GetQuestID = function() return questID end
local pvpQuest
QuestFlagsPVP = function() return pvpQuest end
AcceptQuest = function() accepted = accepted + 1 end
IsQuestCompletable = function() return completable end
CompleteQuest = function() completed = completed + 1 end
GetNumQuestChoices = function() return questChoices end
GetQuestReward = function(choice) rewards[#rewards + 1] = choice end
C_QuestLog = {
    IsQuestFlaggedCompletedOnAccount = function(id) return accountDone[id] == true end,
    IsQuestTrivial = function(id) return trivial[id] == true end,
    GetLogIndexForQuestID = function(id) return logIndex[id] end,
    GetInfo = function(index) return questInfo[index] end,
}
C_GossipInfo = {
    GetActiveQuests = function() return active end,
    GetAvailableQuests = function() return available end,
    SelectActiveQuest = function(id) selected[#selected + 1] = "turnin:" .. id end,
    SelectAvailableQuest = function(id) selected[#selected + 1] = "accept:" .. id end,
}
local greetingActive, greetingAvailable = {}, {}
GetNumActiveQuests = function() return #greetingActive end
GetActiveQuestID = function(index) return greetingActive[index].questID end
GetActiveTitle = function(index) return "Active", greetingActive[index].isComplete end
GetNumAvailableQuests = function() return #greetingAvailable end
GetAvailableQuestInfo = function(index)
    local info = greetingAvailable[index]
    return info.isTrivial, info.frequency, nil, nil, info.questID
end
SelectActiveQuest = function(index) selected[#selected + 1] = "greeting-active:" .. index end
SelectAvailableQuest = function(index) selected[#selected + 1] = "greeting-available:" .. index end

local quests = assert(suite.instances.quests)
quests.active = true
quests.context = Context()
quests.config = { accept = true, complete = true, reward = true, gossip = true, firstTime = false,
    skipTrivial = false, skipDaily = false, skipWeekly = false,
    onlyIDs = "", skipIDs = "" }
quests:Enable()
local registered = quests.context.events
assert(registered.QUEST_DETAIL and registered.QUEST_PROGRESS and registered.QUEST_COMPLETE
    and registered.QUEST_FINISHED and registered.GOSSIP_SHOW and registered.GOSSIP_CLOSED,
    "quest automation events were not registered")

-- Offered quests are accepted, ready ones completed, single rewards taken;
-- each dialog step acts once per quest.
Fire(quests, "QUEST_DETAIL")
Fire(quests, "QUEST_DETAIL")
Fire(quests, "QUEST_PROGRESS")
Fire(quests, "QUEST_COMPLETE")
assert(accepted == 1 and completed == 1 and #rewards == 1 and rewards[1] == 1,
    "quest dialogs were not handled exactly once")
local handled = quests.handled
Fire(quests, "QUEST_FINISHED")
assert(quests.handled == handled and not next(handled), "closing a quest dialog allocated a new record")
completable = false
Fire(quests, "QUEST_PROGRESS")
assert(not quests.handled.QUEST_PROGRESS, "an incomplete quest was marked handled")
completable = true
Fire(quests, "QUEST_PROGRESS")
assert(completed == 2, "a quest that became completable was not retried")
Fire(quests, "QUEST_FINISHED")
Fire(quests, "QUEST_DETAIL")
assert(accepted == 2, "a finished dialog did not allow the next quest")

-- Blizzard's Accept button confirms a quest that flags the player for PvP: the
-- offer stays open for it, also when the flag is unreadable.
Fire(quests, "QUEST_FINISHED")
for _, flag in ipairs({ true, secret }) do
    pvpQuest = flag
    Fire(quests, "QUEST_DETAIL")
    Fire(quests, "QUEST_DETAIL")
    assert(accepted == 2 and not quests.handled.QUEST_DETAIL, "a PvP quest was accepted without Blizzard's confirmation")
end
pvpQuest = false
Fire(quests, "QUEST_DETAIL")
assert(accepted == 3, "a quest without a PvP flag stayed manual")
accepted, pvpQuest = 2, nil

-- Reward choices and quests that cost money stay manual; so does Shift.
questChoices = 2
Fire(quests, "QUEST_FINISHED")
Fire(quests, "QUEST_COMPLETE")
assert(not quests.handled.QUEST_COMPLETE, "manual reward choice was marked handled")
questChoices, questCost = 1, 5000
Fire(quests, "QUEST_FINISHED")
Fire(quests, "QUEST_COMPLETE")
questCost = secret
Fire(quests, "QUEST_FINISHED")
Fire(quests, "QUEST_COMPLETE")
questCost, shift = 0, true
Fire(quests, "QUEST_FINISHED")
Fire(quests, "QUEST_COMPLETE")
shift = false
assert(#rewards == 1, "a reward choice, a money cost, a secret cost or Shift was automated")

-- Holding to automate applies to each eligible stage and never spends money.
quests.config.questModifierMode = 2
Fire(quests, "QUEST_FINISHED")
Fire(quests, "QUEST_COMPLETE")
assert(#rewards == 1, "hold mode must leave the dialogue manual without the key")
shift = true
Fire(quests, "QUEST_COMPLETE")
assert(#rewards == 2, "hold mode must accept the single reward with the key held")
Fire(quests, "QUEST_FINISHED")
questCost = 100
Fire(quests, "QUEST_COMPLETE")
assert(#rewards == 2, "holding the key must not authorize spending")
shift, questCost, quests.config.questModifierMode = false, 0, nil
rewards[#rewards] = nil

-- Filters: skipped IDs, an only-list, and account-completed quests.
Fire(quests, "QUEST_FINISHED")
quests.config.skipIDs = "101"
quests:Refresh()
Fire(quests, "QUEST_DETAIL")
quests.config.skipIDs, quests.config.onlyIDs = "", "202, 303"
quests:Refresh()
Fire(quests, "QUEST_DETAIL")
assert(accepted == 2, "a skipped or unlisted quest was accepted")
questID = 202
Fire(quests, "QUEST_DETAIL")
quests.config.onlyIDs, quests.config.firstTime = "", true
quests:Refresh()
questID, accountDone[303] = 303, true
Fire(quests, "QUEST_DETAIL")
assert(accepted == 3, "the only-list or the first-time filter was ignored")
quests.config.firstTime = false
quests:Refresh()

-- The new exclusions preserve old profiles until selected. Unknown quest
-- frequency stays manual when either repeatable-quest exclusion is enabled.
quests.config.skipTrivial = true
trivial[501] = true
questID = 501
Fire(quests, "QUEST_FINISHED")
Fire(quests, "QUEST_DETAIL")
assert(accepted == 3, "trivial quest was accepted")
quests.config.skipTrivial, quests.config.skipDaily = false, true
questID = 502
Fire(quests, "QUEST_DETAIL")
assert(accepted == 3, "unknown quest frequency was accepted")
logIndex[502], questInfo[1] = 1, { frequency = 1 }
Fire(quests, "QUEST_DETAIL")
assert(accepted == 3, "daily quest was accepted")
questInfo[1] = { frequency = 0 }
Fire(quests, "QUEST_DETAIL")
assert(accepted == 4, "ordinary quest with known frequency was not accepted")
quests.config.skipDaily, quests.config.skipWeekly = false, true
questID, logIndex[503], questInfo[2] = 503, 2, { frequency = 2 }
Fire(quests, "QUEST_FINISHED")
Fire(quests, "QUEST_DETAIL")
assert(accepted == 4, "weekly quest was accepted")

-- Gossip metadata is retained for the subsequent quest dialog, even after
-- Blizzard closes the gossip window during selection.
quests.config.skipDaily, quests.config.skipWeekly = true, true
active = {}
available = { { questID = 601, frequency = 1 }, { questID = 602, frequency = 2 },
    { questID = 603, frequency = 0 } }
Fire(quests, "GOSSIP_SHOW")
assert(selected[1] == "accept:603", "gossip did not skip daily and weekly offers")
Fire(quests, "GOSSIP_CLOSED")
questID = 603
Fire(quests, "QUEST_DETAIL")
assert(accepted == 5, "selected ordinary gossip quest lost its frequency metadata")
Fire(quests, "QUEST_FINISHED")
quests.config.skipTrivial = true
available = { { questID = 604, frequency = 0, isTrivial = secret },
    { questID = 605, frequency = 0, isTrivial = false } }
Fire(quests, "GOSSIP_SHOW")
assert(selected[2] == "accept:605", "unreadable triviality was not left manual")
Fire(quests, "GOSSIP_CLOSED")
Fire(quests, "QUEST_FINISHED")
questID = secret
Fire(quests, "QUEST_DETAIL")
assert(accepted == 5, "secret quest ID reached an automation decision")
quests.config.skipTrivial, quests.config.skipDaily, quests.config.skipWeekly = false, false, false
selected = {}

-- Gossip: completed quests are turned in before new ones are picked, once
-- per dialog; the choice resets when the dialog closes.
active = { { questID = 404, isComplete = false }, { questID = 405, isComplete = true } }
available = { { questID = 406 } }
Fire(quests, "GOSSIP_SHOW")
Fire(quests, "GOSSIP_SHOW")
assert(#selected == 1 and selected[1] == "turnin:405", "gossip did not turn in the completed quest once")
Fire(quests, "GOSSIP_CLOSED")
active = {}
Fire(quests, "GOSSIP_SHOW")
assert(#selected == 2 and selected[2] == "accept:406", "gossip did not pick the offered quest")
Fire(quests, "GOSSIP_CLOSED")

-- QuestFrame's old greeting lists use indexes, unlike C_GossipInfo.
greetingActive = { { questID = 701, isComplete = false }, { questID = 702, isComplete = true } }
greetingAvailable = { { questID = 703, frequency = 1 }, { questID = 704, frequency = 0 } }
Fire(quests, "QUEST_GREETING")
Fire(quests, "QUEST_GREETING")
assert(#selected == 3 and selected[3] == "greeting-active:2", "native greeting did not select the ready quest once")
Fire(quests, "QUEST_FINISHED")
greetingActive = {}
quests.config.skipDaily = true
quests:Refresh()
shift = true
Fire(quests, "QUEST_GREETING")
shift = false
combat = true
Fire(quests, "QUEST_GREETING")
combat = false
assert(#selected == 3, "native greeting bypassed pause or combat")
Fire(quests, "QUEST_GREETING")
assert(#selected == 4 and selected[4] == "greeting-available:2", "native greeting did not skip the daily offer")
questID = 704
Fire(quests, "QUEST_DETAIL")
assert(accepted == 6, "native greeting lost offer frequency before accepting")
Fire(quests, "QUEST_FINISHED")
quests.config.gossip = false
quests:Refresh()
assert(not registered.QUEST_GREETING, "dialogue selection off kept the native greeting event")

-- The menu locks the reward option while completing is off, so it must do nothing then.
quests.config.skipDaily = false
Fire(quests, "QUEST_COMPLETE")
assert(#rewards == 2, "a ready quest was not handed in before completing was switched off")
Fire(quests, "QUEST_FINISHED")
local late = registered.QUEST_COMPLETE
quests.config.complete = false
quests:Refresh()
assert(not registered.QUEST_COMPLETE and registered.QUEST_FINISHED, "reward collection still listened without completing")
late(quests, "QUEST_COMPLETE")
assert(#rewards == 2, "a quest was handed in with completing switched off")

-- Turning the actions off releases their events, also with the reward option left on, and ends the open dialog.
Fire(quests, "QUEST_DETAIL")
assert(quests.handled.QUEST_DETAIL == 704)
quests.config.accept = false
quests:Refresh()
assert(not next(quests.context.events), "disabled quest actions kept their events")
assert(not next(quests.handled) and not quests.selectedQuestInfo, "a dialog open while the actions went off was kept")
quests:Disable()

-- "Hold to automate" writes its key hint on the open dialog. The client hides only the dialog, so
-- the label would be back with every later one: whatever ends the selection there takes it along.
GossipFrame, QuestFrame = {}, {}
QuestFrameGreetingPanel, QuestFrameDetailPanel = { parent = QuestFrame }, { parent = QuestFrame }
QuestFrameProgressPanel, QuestFrameRewardPanel = { parent = QuestFrame }, { parent = QuestFrame }
local panels = { QUEST_GREETING = QuestFrameGreetingPanel, QUEST_DETAIL = QuestFrameDetailPanel,
    QUEST_PROGRESS = QuestFrameProgressPanel, QUEST_COMPLETE = QuestFrameRewardPanel }
local labels, writes, hiddenVisibility = {}, 0, nil
function suite.CreateFontString(parent)
    local label = { parent = parent }
    labels[#labels + 1] = label
    function label:SetPoint(point, anchor, relative, x, y)
        assert(point == "BOTTOM" and anchor == (parent.parent or parent) and relative == point and x == 0 and y == 43)
    end
    function label:SetText(text)
        writes = writes + 1
        self.text = text
    end
    function label:Show() self.shown = true end
    function label:Hide() self.shown = false end
    function label:IsVisible()
        if issecretvalue(hiddenVisibility) then return hiddenVisibility end
        return self.shown and parent.shown and (not parent.parent or parent.parent.shown)
    end
    return label
end
local function Dialog(frame, event, open)
    if open then frame.shown = true end
    if frame == QuestFrame then
        for name, panel in pairs(panels) do panel.shown = event == name end
    end
    if registered[event] then registered[event](quests, event) end
    if not open then frame.shown = false end
end
local function Hinted(frame)
    local found
    for _, label in ipairs(labels) do
        if (label.parent.parent or label.parent) == frame and label:IsVisible() then
            assert(not found, "more than one key hint on a dialog")
            found = label.text
        end
    end
    return found
end
local function Set(values)
    for key, value in pairs(values) do quests.config[key] = value end
    quests:Refresh()
end
active, available, selected = {}, { { questID = 801 } }, {}
Set({ accept = true, complete = true, reward = false, gossip = true, questModifierMode = 2, pauseModifier = 1 })
for index, off in ipairs({ { gossip = false }, { accept = false, complete = false } }) do
    shift = true
    Dialog(GossipFrame, "GOSSIP_SHOW", true)
    assert(Hinted(GossipFrame) and #selected == index, "an open dialog had no key hint or ignored the held key")
    Set(off)
    assert(not Hinted(GossipFrame), "the key hint stayed on the open dialog after its option went off")
    Dialog(GossipFrame, "GOSSIP_CLOSED")
    Dialog(GossipFrame, "GOSSIP_SHOW", true)
    assert(not Hinted(GossipFrame) and #selected == index, "a later dialog brought the key hint back")
    Dialog(GossipFrame, "GOSSIP_CLOSED")
    Set({ accept = true, complete = true, gossip = true })
end
Dialog(GossipFrame, "GOSSIP_SHOW", true)
assert(Hinted(GossipFrame) and #selected == 3, "a dialog missed the hint or its quest after the option came back")
Dialog(GossipFrame, "GOSSIP_CLOSED")
assert(quests.hints[GossipFrame].shown == false, "a closed dialog kept its key hint")
shift = false

Dialog(GossipFrame, "GOSSIP_SHOW", true)
Set({ pauseModifier = 2 })
assert(Hinted(GossipFrame) and quests.hints[GossipFrame].text:find("Ctrl", 1, true) and #selected == 3,
    "changing the key left a stale gossip hint or selected a quest")
Dialog(GossipFrame, "GOSSIP_CLOSED")
local closedWrites = writes
Set({ pauseModifier = 1 })
assert(not quests.hints[GossipFrame].shown and writes == closedWrites, "a key change repainted a closed hint")
Dialog(GossipFrame, "GOSSIP_SHOW", true)
assert(Hinted(GossipFrame):find("Shift", 1, true) and writes == closedWrites + 1, "reopen missed the new key")
Dialog(GossipFrame, "GOSSIP_CLOSED")
Dialog(GossipFrame, "GOSSIP_SHOW", true)
Set({ gossip = false })
Set({ gossip = true })
Dialog(GossipFrame, "GOSSIP_SHOW", true)
assert(Hinted(GossipFrame):find("Shift", 1, true) and writes == closedWrites + 1, "reopen rewrote the same key")
Dialog(GossipFrame, "GOSSIP_CLOSED")

-- A greeting and a direct offer share the window, but only the greeting needs gossip.
Dialog(QuestFrame, "QUEST_GREETING", true)
Set({ gossip = false })
assert(not Hinted(QuestFrame) and registered.QUEST_DETAIL, "a disabled greeting kept the acceptance hint")
Set({ gossip = true })
assert(not Hinted(QuestFrame), "enabling greeting replayed a closed hint")
Dialog(QuestFrame, "QUEST_FINISHED")
Dialog(QuestFrame, "QUEST_DETAIL", true)
Set({ gossip = false })
assert(Hinted(QuestFrame), "the quest window lost its key hint with the dialog option")
Set({ accept = false })
assert(not Hinted(QuestFrame) and registered.QUEST_PROGRESS, "a detail hint survived on completion alone")
Dialog(QuestFrame, "QUEST_PROGRESS", true)
assert(Hinted(QuestFrame), "an enabled progress hint was lost")
Set({ accept = false, complete = false })
assert(not Hinted(QuestFrame), "the key hint stayed on the quest window with nothing left to automate")
Dialog(QuestFrame, "QUEST_FINISHED")

-- A forbidden parent or a first event in combat cannot build a reward hint.
Set({ complete = true, reward = true })
local built = #labels
combat = true
Dialog(QuestFrame, "QUEST_COMPLETE", true)
combat = false
QuestFrameRewardPanel.forbidden = true
Dialog(QuestFrame, "QUEST_COMPLETE", true)
QuestFrameRewardPanel.forbidden = nil
assert(#labels == built and not Hinted(QuestFrame), "created a reward hint on a restricted panel")
Dialog(QuestFrame, "QUEST_FINISHED")

-- Native OnShow swaps panels without closing QuestFrame, even for an unsubscribed destination.
local function Transition(source, target, option, enabled)
    Set({ gossip = true, complete = true, [option] = enabled, pauseModifier = 1 })
    Dialog(QuestFrame, source, true)
    assert(Hinted(QuestFrame):find("Shift", 1, true) and (registered[target] ~= nil) == enabled)
    local accepts, completes, claims, picks = accepted, completed, #rewards, #selected
    shift = not enabled
    local prior = writes
    Dialog(QuestFrame, target, true)
    local before = Hinted(QuestFrame)
    Set({ pauseModifier = 2 })
    local after = Hinted(QuestFrame)
    if enabled then
        assert(before and before:find("Shift", 1, true) and after and after:find("Ctrl", 1, true), target)
    else
        assert(not before and not after and writes == prior, "manual page inherited a key hint: " .. target)
    end
    assert(accepted == accepts and completed == completes and #rewards == claims and #selected == picks,
        "a manual transition or key change triggered automation")
    shift = false
    Dialog(QuestFrame, "QUEST_FINISHED")
end
for _, enabled in ipairs({ false, true }) do
    Transition("QUEST_PROGRESS", "QUEST_COMPLETE", "reward", enabled)
    Transition("QUEST_GREETING", "QUEST_DETAIL", "accept", enabled)
end

-- A restricted visibility result cannot authorize rewriting a previous panel.
do
    local Secrets = dofile(root .. "/tools/tests/suite_test_support.lua").StrictSecrets(root)
    Secrets.GUARD_NAMES.falsy.Public = true
    local path = debug.getinfo(quests.Refresh, "S").source:sub(2)
    local stop = Secrets.Watch(path, { strict = true })
    local original = issecretvalue
    issecretvalue = Secrets.IsSecret
    Dialog(QuestFrame, "QUEST_PROGRESS", true)
    local prior = writes
    hiddenVisibility = Secrets.New("boolean")
    Set({ pauseModifier = 3 })
    hiddenVisibility, issecretvalue = nil, original
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(writes == prior and not Hinted(QuestFrame), "private visibility reused a stale hint")
    Dialog(QuestFrame, "QUEST_PROGRESS", true)
    assert(Hinted(QuestFrame):find("Alt", 1, true), "public event did not restore the hint")
    Dialog(QuestFrame, "QUEST_FINISHED")
end
quests:Disable()
print("Suite quest helpers: accept, complete, single rewards, manual costs, filters, gossip, key hint and events passed")
