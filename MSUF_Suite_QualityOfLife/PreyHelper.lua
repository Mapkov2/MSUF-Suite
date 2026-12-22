local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local M, Log, Track = {}, C_QuestLog, C_SuperTrack
local REWARDS = { [3392] = 2, [3341] = 3, [3391] = 3, [3316] = 4 }
local EVENTS = { "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
    "ZONE_CHANGED_NEW_AREA" }

local function Positive(n) return S.Finite(n) and n > 0 end
local function WorldHunt(id)
    return S.PublicField(Log.GetQuestTagInfo(id), "worldQuestType") == Enum.QuestTagType.Prey
end

-- Some hunts have a separate world objective in the hunt zone. Resolve it
-- only on a quest/zone transition and never guess between several objectives.
local function Target(id)
    if WorldHunt(id) then return id, true end
    local zone = GetQuestUiMapID(id, true)
    if not Positive(zone) then zone = C_TaskQuest.GetQuestZoneID(id) end
    if not Positive(zone) then return id end
    local tasks = C_TaskQuest.GetQuestsOnMap(zone)
    if not S.Public(tasks) or type(tasks) ~= "table" then return id end
    local match
    for i = 1, math.min(#tasks, 256) do
        local task = S.PublicField(tasks[i], "questID")
        if Positive(task) and WorldHunt(task) then
            local active = C_TaskQuest.IsActive(task)
            if S.Public(active) and active then
                if match and match ~= task then return id end
                match = task
            end
        end
    end
    if match then return match, true end
    return id
end

local function Release(self, watch, arrow)
    if self.watch and self.watch ~= watch then
        local remove = self.world and Log.RemoveWorldQuestWatch or Log.RemoveQuestWatch
        remove(self.watch)
        self.watch, self.world = nil, nil
    end
    if self.arrow and self.arrow ~= arrow then
        local current = Track.GetSuperTrackedQuestID()
        if S.Finite(current) and current == self.arrow then Track.SetSuperTrackedQuestID(0) end
        self.arrow = nil
    end
end

local function Sync(self)
    if not self.active then return end
    if NS.InCombat() then
        self.context:Event("PLAYER_REGEN_ENABLED", self.sync)
        return
    end
    self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
    local id = Log.GetActivePreyQuest()
    if not S.Public(id) then return end
    local target, world
    if Positive(id) then target, world = Target(id) end
    local c = self.config
    Release(self, c.watch and target, c.arrow and target)
    self.hunt, self.target = id, target
    if not target then return end
    if c.watch and self.watch ~= target then
        local kind = Log.GetQuestWatchType(target)
        if S.Public(kind) and kind == nil then
            local added
            if world then added = Log.AddWorldQuestWatch(target, Enum.QuestWatchType.Manual)
            else
                added = Log.AddQuestWatch(target)
            end
            if S.Public(added) and added then self.watch, self.world = target, world end
        end
    end
    if c.arrow and self.arrow ~= target then
        -- A map pin, a corpse or a user waypoint can own the arrow even with no quest ID.
        local busy = Track.IsSuperTrackingAnything()
        if S.Public(busy) and busy == false then
            Track.SetSuperTrackedQuestID(target)
            self.arrow = target
        end
    end
end

-- false means unreadable, nil means a known unavailable choice.
local function Choice(i)
    local kind = GetQuestItemInfoLootType("choice", i)
    if not S.Finite(kind) then return false end
    if kind == 2 then return 5 end
    if kind ~= 1 then return false end
    local reward = C_QuestOffer.GetQuestRewardCurrencyInfo("choice", i)
    local id = S.PublicField(reward, "currencyID")
    if not Positive(id) or not REWARDS[id] then return false end
    local info = C_CurrencyInfo.GetCurrencyInfo(id)
    local cap = S.PublicField(info, "maxQuantity")
    if not S.Finite(cap) or cap < 0 then return false end
    if cap > 0 then
        local earned = info.useTotalEarnedForMaxQty
        if not S.Public(earned) or type(earned) ~= "boolean" then return false end
        local have = S.PublicField(info, earned and "totalEarned" or "quantity")
        local amount = S.PublicField(reward, "totalRewardAmount") or S.PublicField(reward, "quantity")
        if not S.Finite(have) or have < 0 or not Positive(amount) then return false end
        if have >= cap or have + amount > cap then return end
    end
    return REWARDS[id]
end

local function Manual(event)
    local shift = IsShiftKeyDown()
    return NS.InCombat(event) or not S.Public(shift) or shift ~= false
end

local function Open(self, event, id)
    if not Positive(id) or Manual(event) then return end
    local hunt = Log.GetActivePreyQuest()
    if not S.Public(hunt) or (Positive(hunt) and hunt ~= id and hunt ~= self.hunt)
        or (id ~= hunt and id ~= self.hunt and id ~= self.target) then return end
    self.pending = id
    ShowQuestComplete(id)
end

local function Complete(self, event)
    local id = self.pending
    self.pending = nil
    if not id or Manual(event) or not self.config.autoReward or self.config.reward <= 1 then return end
    local current, cost, count = GetQuestID(), GetQuestMoneyToGet(), GetNumQuestChoices()
    if not S.Finite(current) or current ~= id or not S.Finite(cost) or cost ~= 0
        or not Positive(count) or count <= 1 or count > 16 then return end
    local preferred, backup
    for i = 1, count do
        local kind = Choice(i)
        if kind == false then return end
        if kind == self.config.reward then
            if preferred then return end
            preferred = i
        elseif kind and kind == self.config.fallback then
            if backup then return end
            backup = i
        end
    end
    if preferred or backup then GetQuestReward(preferred or backup) end
end

local function Clear(self) self.pending = nil end
function M:Refresh()
    if not self.sync then return end
    self.pending = nil
    if self.config.autoReward and self.config.reward > 1 then
        self.context:Event("QUEST_AUTOCOMPLETE", Open)
        self.context:Event("QUEST_COMPLETE", Complete)
        self.context:Event("QUEST_FINISHED", Clear)
    else
        self.context:RemoveEvent("QUEST_AUTOCOMPLETE")
        self.context:RemoveEvent("QUEST_COMPLETE")
        self.context:RemoveEvent("QUEST_FINISHED")
    end
    self.sync:Request()
end
function M:Enable()
    self.sync = self.context:Coalesce(.15, Sync)
    for _, event in ipairs(EVENTS) do self.context:Event(event, self.sync, true) end
    self:Refresh()
end
function M:Disable()
    Release(self)
    self.sync, self.hunt, self.target, self.pending = nil, nil, nil, nil
end
S.Install("preyHelper", M)
