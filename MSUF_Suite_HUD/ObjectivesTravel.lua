local _, P = ...
local NS, S, O = P.NS, P.Suite, P.Objectives
local Public, Finite, Read = S.Public, S.Finite, O.Read
local OWNER = "MSUF_Suite_HUD"

local function Available()
    if not NS.Client.isForever or not O.M.config.questProviders then return end
    local addon = _G.ShortestPathForever
    local api = S.PublicField(addon, "API")
    if Public(api) and type(api) == "table" and Public(api.Navigate) and type(api.Navigate) == "function" then return api end
end

local function JourneyChanged(changes)
    local self = O.M
    if not self.active then return end
    local api = Available()
    if not Public(changes) then return end
    if changes and not (S.PublicField(changes, "started") or S.PublicField(changes, "changed")
        or S.PublicField(changes, "ended") or S.PublicField(changes, "stop") or S.PublicField(changes, "leg")) then return end
    local journey
    if api and type(api.Journey) == "function" then journey = S.Dispatch(api.Journey) end
    local legs = S.PublicField(journey, "legs")
    local first = S.PublicField(legs, 1)
    local step = S.PublicText(S.PublicField(first, "text"))
    local goal = S.PublicText(S.PublicField(S.PublicField(journey, "goal"), "title"))
    local label = step or goal
    if label ~= self.journeyStep then
        self.journeyStep, self.layoutDirty = label, true
        self.flushJob:Request()
    end
end

function O.SyncJourney(self, disabled)
    local api = not disabled and Available() or nil
    if self.journeyAPI == api then return end
    if self.unsubscribeJourney then S.Dispatch(self.unsubscribeJourney) end
    self.journeyAPI, self.unsubscribeJourney, self.journeyStep = api, nil, nil
    if api and type(api.Subscribe) == "function" then
        local cancel = S.Dispatch(api.Subscribe, JourneyChanged)
        if Public(cancel) and type(cancel) == "function" then self.unsubscribeJourney = cancel end
        JourneyChanged()
    end
end

local function PlanJourney(id)
    local api = Available()
    if not api or NS.InCombat() then return end
    local map = Read(GetQuestUiMapID, id, true)
    local points = Finite(map) and map > 0 and Read(C_QuestLog.GetQuestsOnMap, map)
    if type(points) == "table" and canaccesstable(points) then
        for _, point in ipairs(points) do
            if S.PublicField(point, "questID") == id and Finite(point.x) and Finite(point.y) then
                local title = S.PublicText(Read(C_QuestLog.GetTitleForQuestID, id)) or S.Text("Quest destination")
                local ok = S.Dispatch(api.Navigate, OWNER, map, point.x, point.y, title)
                if Public(ok) and ok == true then return end
                break
            end
        end
    end
    S.Print(S.Text("No route to this quest is available."))
end

local function OpenChain(id)
    if NS.InCombat() or not S.CanOpenNativeWindow() then return end
    local db, chars, frame = _G.BtWQuestsDatabase, _G.BtWQuestsCharacters, _G.BtWQuestsFrame
    local player = chars:GetPlayer()
    local quest = db:GetQuestItem(id, player)
    local item = S.PublicField(quest, "item")
    if not item then S.Print(S.Text("No quest chain found.")) return end
    local name, surname = UnitName("player")
    if not S.PublicText(name) then return end
    if NS.Client.isForever and S.PublicText(surname) and surname ~= "" then name = name .. " " .. surname end
    frame:Show()
    frame:SelectCharacter(name, GetRealmName())
    frame:SelectItem(item)
end

function O.GuideActions(root, id)
    if not O.M.config.questProviders then return end
    if Available() then
        root:CreateButton(S.Text("Plan journey") .. " - Shortest Path Forever", function() PlanJourney(id) end)
    end
    if _G.BtWQuestsDatabase and _G.BtWQuestsCharacters and _G.BtWQuestsFrame
        and type(BtWQuestsDatabase.GetQuestItem) == "function" and type(BtWQuestsCharacters.GetPlayer) == "function"
        and type(BtWQuestsFrame.SelectItem) == "function" and type(BtWQuestsFrame.SelectCharacter) == "function" then
        root:CreateButton(S.Text("Open quest chain") .. " - BtWQuests", function() S.Dispatch(OpenChain, id) end)
            :SetEnabled(S.CanOpenNativeWindow())
    end
end

local function Walkable(entry)
    return not entry.zoneOnly and entry.complete and not entry.autoComplete
end

function O.RouteActive(self)
    return self.routeIDs ~= nil or S.Navigation ~= nil and S.Navigation.quests ~= nil
end

local function XP(id)
    local xp = GetQuestLogRewardXP(id)
    if Finite(xp) and xp >= 0 then return xp end
end

function O.RouteTip(self, button)
    local list = self.sources.quests
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(O.RouteActive(self) and S.Text("Stop turn-in route") or S.Text("Start turn-in route"))
    local total, known = 0, true
    for i = 1, list and list.count or 0 do
        local entry = list[i]
        if Walkable(entry) then
            local value = Read(HaveQuestRewardData, entry.id) and XP(entry.id)
            if value then total = total + value else known = false end
            GameTooltip:AddLine(entry.title, .85, .91, 1)
        end
    end
    if known and total > 0 then GameTooltip:AddLine(S.Text("%s XP"):format(BreakUpLargeNumbers(total)), .6, 1, .7) end
    GameTooltip:Show()
end

local function Closest(list, ids, excluded)
    local best, distance, fallback
    for i = 1, list and list.count or 0 do
        local entry = list[i]
        local id = entry.id
        if id ~= excluded and ((ids and ids[id] and Walkable(entry)) or (not ids and not entry.complete and not entry.zoneOnly)) then
            local d, same = C_QuestLog.GetDistanceSqToQuest(id)
            if Finite(d) and Public(same) and same == true and (not distance or d < distance) then
                best, distance = id, d
            end
            fallback = fallback or id
        end
    end
    return best or (ids and fallback or nil)
end

-- Without Suite navigation the route only owns the quest it focused. A user
-- choosing a different destination ends it. There is no distance ticker.
local function Release(self)
    self.routeIDs, self.routeCurrent, self.routeAdvance, self.routeHadPoint = nil, nil, nil, nil
end

local function NextStop(self, list)
    local id = Closest(list, self.routeIDs)
    if not id then
        if self.routeCurrent and Read(C_SuperTrack.GetSuperTrackedQuestID) == self.routeCurrent then
            C_SuperTrack.SetSuperTrackedQuestID(0)
        end
        Release(self)
        return
    end
    self.routeCurrent, self.routeAdvance = id, nil
    C_SuperTrack.SetSuperTrackedQuestID(id)
end

function O.ToggleRoute(self)
    if NS.InCombat() or not self.active then return end
    local navigation, list = S.Navigation, self.sources.quests
    if self.routeIDs then
        if Read(C_SuperTrack.GetSuperTrackedQuestID) == self.routeCurrent then C_SuperTrack.SetSuperTrackedQuestID(0) end
        Release(self)
    elseif navigation and navigation.quests then
        navigation.StopQuests()
    elseif list then
        local ids, set = {}, {}
        for i = 1, list.count do
            local entry = list[i]
            if Walkable(entry) then ids[#ids + 1], set[entry.id] = entry.id, true end
        end
        if #ids == 0 then return end
        if navigation and navigation.owner then
            if not navigation.RouteQuests(ids, #ids) then S.Print(S.Text("No route to this quest is available.")) end
        else
            self.routeHadPoint = Read(C_Map.GetUserWaypoint) ~= nil
            self.routeIDs = set
            NextStop(self, list)
        end
    end
    O.Render(self)
end

function O.NoteTravel(self, event, id)
    if event ~= "QUEST_TURNED_IN" and event ~= "QUEST_REMOVED" then return end
    if not Finite(id) then return end
    if self.routeIDs then
        self.routeIDs[id] = nil
        if self.routeCurrent == id then self.routeAdvance = true end
    elseif self.config.autoNextQuest and not O.RouteActive(self) and event == "QUEST_TURNED_IN" then
        local list = self.sources.quests
        if list and list.focus == id then self.lastTurnIn = id end
    end
end

function O.UpdateTravel(self)
    if NS.InCombat() then return end
    local list = self.sources.quests
    if not list or not list.known then return end
    local focus = list.focus
    if (self.routeIDs or self.lastTurnIn) and not Public(C_SuperTrack.GetSuperTrackedQuestID()) then return end
    if self.routeIDs then
        local point = C_Map.GetUserWaypoint()
        if not Public(point) then return end
        if point and not self.routeHadPoint then Release(self) return end
        if Finite(focus) and focus > 0 and focus ~= self.routeCurrent then Release(self)
        elseif self.routeAdvance then NextStop(self, list) end
    elseif self.lastTurnIn then
        local id = self.lastTurnIn
        self.lastTurnIn = nil
        if not self.config.autoNextQuest or O.RouteActive(self) or (focus and focus ~= 0 and focus ~= id) then return end
        local point = C_Map.GetUserWaypoint()
        -- The pin is what counts: Navigation remembers a chosen place also after its pin is gone.
        if not Public(point) or point or self.journeyStep then return end
        local nextID = Closest(list, nil, id)
        if nextID then C_SuperTrack.SetSuperTrackedQuestID(nextID) end
    end
end

function O.StopTravel(self)
    Release(self)
    self.lastTurnIn, self.rewardRow = nil, nil
    O.SyncJourney(self, true)
end

local function Reward(name, icon, quantity)
    if not S.PublicText(name) then return end
    local prefix = Finite(icon) and ("|T%d:14|t "):format(icon) or ""
    local suffix = Finite(quantity) and quantity > 1 and (" × " .. quantity) or ""
    GameTooltip:AddLine(prefix .. name .. suffix, .9, .92, 1, true)
end

local function Items(id, count, getter)
    if not Finite(count) then return end
    for index = 1, math.min(8, count) do Reward(getter(index, id)) end
end

local function Currencies(id)
    local rewards = Read(C_QuestLog.GetQuestRewardCurrencies, id)
    if type(rewards) ~= "table" or not canaccesstable(rewards) then return end
    for index = 1, #rewards do
        local entry = rewards[index]
        if Public(entry) and type(entry) == "table" and canaccesstable(entry) then
            Reward(entry.name, entry.texture, entry.totalRewardAmount)
        end
    end
end

local function AddRewards(id)
    local xp = XP(id)
    if xp and xp > 0 then GameTooltip:AddLine(S.Text("%s XP"):format(BreakUpLargeNumbers(xp)), .6, 1, .7) end
    local money = GetQuestLogRewardMoney(id)
    if Finite(money) and money > 0 then GameTooltip:AddLine(GetMoneyString(money, true)) end
    Currencies(id)
    local honor = GetQuestLogRewardHonor(id)
    if Finite(honor) and honor > 0 then Reward(S.BlizzardText("HONOR", "Honor"), nil, honor) end
    Items(id, GetNumQuestLogRewards(id), GetQuestLogRewardInfo)
    local count = GetNumQuestLogChoices(id)
    if Finite(count) and count > 0 then
        GameTooltip:AddLine(S.BlizzardText("CHOOSE_ONE_REWARD", "Choose a reward"))
        Items(id, count, GetQuestLogChoiceInfo)
    end
end

function O.QuestTooltip(row)
    local id = row.questID
    local size = Read(C_QuestLog.GetSuggestedGroupSize, id)
    local tag = S.PublicText(S.PublicField(Read(C_QuestLog.GetQuestTagInfo, id), "tagName"))
    if Finite(size) and size > 1 then tag = (tag or S.BlizzardText("GROUP", "Group")) .. " " .. size end
    GameTooltip:AddDoubleLine(tag or " ", "ID " .. id, 1, .84, .5, .65, .71, .8)
    O.M.rewardRow = nil
    if Read(HaveQuestRewardData, id) == true then
        AddRewards(id)
    else
        O.M.rewardRow, O.M.rewardID = row, id
        C_QuestLog.RequestLoadQuestByID(id)
    end
    if Read(IsInGroup) then
        local info = Read(C_TooltipInfo.GetQuestPartyProgress, id, true)
        local lines = S.PublicField(info, "lines")
        if type(lines) == "table" and canaccesstable(lines) then
            for i = 1, #lines do
                local line = lines[i]
                local left = S.PublicText(S.PublicField(line, "leftText"))
                local right = S.PublicText(S.PublicField(line, "rightText"))
                if left then GameTooltip:AddDoubleLine(left, right or "", .75, .88, 1, 1, 1, 1) end
            end
        end
    end
end

function O.RewardLoaded(self, _, id, ok)
    local row = self.rewardRow
    if not row or not Finite(id) or self.rewardID ~= id then return end
    self.rewardRow = nil
    if Public(ok) and ok == true and self.config.questDetails and row.questID == id and row:IsVisible()
        and GameTooltip:IsOwned(row) and Read(HaveQuestRewardData, id) == true then
        AddRewards(id)
        GameTooltip:Show()
    end
end
