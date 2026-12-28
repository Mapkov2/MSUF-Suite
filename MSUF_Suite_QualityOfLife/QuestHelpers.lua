local _, P = ...
local NS, S = P.NS, P.Suite
local M = {}
local Public = S.Public
local MAX_GOSSIP_QUESTS = 100
local MODIFIER_KEYS = { IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown }
local MODIFIER_LABELS = { "Shift", "Ctrl", "Alt" }
local HOLD_TO_AUTOMATE = 2

local function SetHintKey(label, key)
    label:SetText(S.Text("Hold %s when opening the dialog to automate quests."):format(S.Text(key)))
    label.questKey = key
end

local function HideModifierHint(label)
    if label and label.questEvent then
        label.questEvent = nil
        label:Hide()
    end
end

local function QuestPanel(event)
    if event == "QUEST_GREETING" then return QuestFrameGreetingPanel end
    if event == "QUEST_DETAIL" then return QuestFrameDetailPanel end
    if event == "QUEST_PROGRESS" then return QuestFrameProgressPanel end
    return QuestFrameRewardPanel
end

local function QuestHintVisible(label)
    local visible = label:IsVisible()
    return Public(visible) and visible
end

local function PaintModifierHint(self, frame, event)
    if self.config.questModifierMode ~= HOLD_TO_AUTOMATE or not self.active then return end
    local key = MODIFIER_LABELS[self.config.pauseModifier] or "Shift"
    local parent = frame
    if event ~= "GOSSIP_SHOW" then
        local current = self.questHint
        if current and current.questEvent == event and current.questKey == key then return end
        -- A manual next page hides the old panel without sending this module an event.
        parent = QuestPanel(event)
        if NS.Safety.IsForbidden(parent) or not parent then return end
    end
    if NS.Safety.IsForbidden(frame) or not frame then return end
    self.hints = self.hints or {}
    local label = self.hints[parent]
    if not label then
        label = S.CreateFontString(parent, nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("BOTTOM", frame, "BOTTOM", 0, 43)
        self.hints[parent] = label
    end
    if parent ~= frame and self.questHint ~= label then
        HideModifierHint(self.questHint)
        self.questHint = label
    end
    if label.questKey ~= key then SetHintKey(label, key) end
    if not label.questEvent then label:Show() end
    label.questEvent = event
end

local function Paused(self)
    local held = (MODIFIER_KEYS[self.config.pauseModifier] or IsShiftKeyDown)()
    if not Public(held) then return true end
    if self.config.questModifierMode == HOLD_TO_AUTOMATE then return held ~= true end
    return held == true
end

local function QuestFrequency(self, id, info)
    if not info then
        local selected = self.selectedQuestInfo
        if selected and selected.questID == id then info = selected end
    end
    if not info then
        local index = C_QuestLog.GetLogIndexForQuestID(id)
        if not Public(index) then return nil end
        if type(index) == "number" and index > 0 then info = C_QuestLog.GetInfo(index) end
    end
    if not Public(info) or type(info) ~= "table" then return nil end
    local frequency = info.frequency
    if not Public(frequency) then return nil end
    -- Gossip and quest-log metadata omit the frequency for ordinary quests.
    if frequency == nil then return 0 end
    return type(frequency) == "number" and frequency or nil
end

local function Allowed(self, id, info)
    if not Public(id) or type(id) ~= "number" or id <= 0 or self.skip[id] then return false end
    if self.hasOnly and not self.only[id] then return false end
    local c = self.config
    if c.skipTrivial then
        local trivial = info and info.isTrivial
        if not Public(trivial) then return false end
        if trivial == nil then trivial = C_QuestLog.IsQuestTrivial(id) end
        if not Public(trivial) or type(trivial) ~= "boolean" or trivial then return false end
    end
    if c.skipDaily or c.skipWeekly then
        local frequency = QuestFrequency(self, id, info)
        -- If Blizzard cannot identify the frequency, leave the quest manual.
        if not frequency or c.skipDaily and frequency == 1 or c.skipWeekly and frequency == 2 then return false end
    end
    if self.config.firstTime then
        local done = C_QuestLog.IsQuestFlaggedCompletedOnAccount(id)
        if not Public(done) or done then return false end
    end
    return true
end

-- First allowed quest of a gossip list; completable ones only when required.
local function FirstQuest(self, quests, needComplete)
    if not Public(quests) or type(quests) ~= "table" then return nil end
    for i = 1, math.min(#quests, MAX_GOSSIP_QUESTS) do
        local quest = quests[i]
        if Public(quest) and type(quest) == "table"
            and (not needComplete or (Public(quest.isComplete) and quest.isComplete))
            and Allowed(self, quest.questID, quest) then
            return quest.questID, quest
        end
    end
    return nil
end

local function Gossip(self, event)
    if event == "GOSSIP_CLOSED" then
        self.gossipChosen = nil
        if self.hints then HideModifierHint(self.hints[GossipFrame]) end
        return
    end
    if NS.InCombat(event) then return end
    PaintModifierHint(self, GossipFrame, event)
    if Paused(self) or self.gossipChosen then return end
    if self.config.complete then
        local questID, info = FirstQuest(self, C_GossipInfo.GetActiveQuests(), true)
        if questID then
            self.gossipChosen = true
            self.selectedQuestInfo = info
            C_GossipInfo.SelectActiveQuest(questID)
            return
        end
    end
    if self.config.accept then
        local questID, info = FirstQuest(self, C_GossipInfo.GetAvailableQuests(), false)
        if questID then
            self.gossipChosen = true
            self.selectedQuestInfo = info
            C_GossipInfo.SelectAvailableQuest(questID)
        end
    end
end

-- The native QuestFrame greeting has its own event and index-based choices.
local function Greeting(self, event)
    if NS.InCombat(event) then return end
    PaintModifierHint(self, QuestFrame, event)
    if Paused(self) or self.greetingChosen then return end
    if self.config.complete then
        local count = GetNumActiveQuests()
        if S.Finite(count) then
            for index = 1, math.min(count, MAX_GOSSIP_QUESTS) do
                local _, complete = GetActiveTitle(index)
                if Public(complete) and (complete == true or complete == 1) and Allowed(self, GetActiveQuestID(index)) then
                    self.greetingChosen = true
                    SelectActiveQuest(index)
                    return
                end
            end
        end
    end
    if not self.config.accept then return end
    local count = GetNumAvailableQuests()
    if not S.Finite(count) then return end
    for index = 1, math.min(count, MAX_GOSSIP_QUESTS) do
        local trivial, frequency, _, _, id = GetAvailableQuestInfo(index)
        local info = { isTrivial = trivial, frequency = frequency, questID = id }
        if Allowed(self, id, info) then
            self.greetingChosen = true
            self.selectedQuestInfo = info
            SelectAvailableQuest(index)
            return
        end
    end
end

local function Quest(self, event)
    if event == "QUEST_FINISHED" then
        HideModifierHint(self.questHint)
        self.questHint = nil
        for key in pairs(self.handled) do self.handled[key] = nil end
        self.selectedQuestInfo = nil
        self.greetingChosen = nil
        return
    end
    if NS.InCombat(event) then return end
    PaintModifierHint(self, QuestFrame, event)
    if Paused(self) then return end
    local cost = GetQuestMoneyToGet()
    -- An unreadable cost cannot authorize spending on a quest turn-in.
    if event ~= "QUEST_DETAIL" and (not Public(cost) or type(cost) ~= "number" or cost > 0) then return end
    local questID = GetQuestID()
    local info
    if Public(questID) and self.selectedQuestInfo and self.selectedQuestInfo.questID == questID then
        info = self.selectedQuestInfo
    end
    if not Allowed(self, questID, info) or self.handled[event] == questID then return end
    local c = self.config
    if event == "QUEST_DETAIL" and c.accept then
        -- Blizzard's own Accept button asks first when the quest flags the player for PvP.
        local flags = QuestFlagsPVP()
        if not Public(flags) or flags then return end
        self.handled[event] = questID
        AcceptQuest()
    elseif event == "QUEST_PROGRESS" and c.complete then
        local ready = IsQuestCompletable()
        if Public(ready) and ready then
            self.handled[event] = questID
            CompleteQuest()
        end
    elseif event == "QUEST_COMPLETE" and c.complete and c.reward then
        local choices = GetNumQuestChoices()
        if Public(choices) and type(choices) == "number" and choices >= 0 and choices <= 1 then
            self.handled[event] = questID
            GetQuestReward(choices)
        end
    end
end

local function WantEvent(context, event, wanted, handler)
    if wanted then
        context:Event(event, handler)
    else
        context:RemoveEvent(event)
    end
end

function M:Refresh()
    local context, c = self.context, self.config
    self.only, self.skip = {}, {}
    for id in c.onlyIDs:gmatch("%d+") do self.only[tonumber(id)] = true end
    for id in c.skipIDs:gmatch("%d+") do self.skip[tonumber(id)] = true end
    self.hasOnly = next(self.only) ~= nil
    local acts = c.accept or c.complete
    local gossip = c.gossip and acts
    WantEvent(context, "GOSSIP_SHOW", gossip, Gossip)
    WantEvent(context, "GOSSIP_CLOSED", gossip, Gossip)
    WantEvent(context, "QUEST_GREETING", gossip, Greeting)
    -- Without the listeners the end of an open dialog would go unnoticed and its key hint would stay.
    if not gossip then
        Gossip(self, "GOSSIP_CLOSED")
        self.greetingChosen = nil
    end
    WantEvent(context, "QUEST_DETAIL", c.accept, Quest)
    WantEvent(context, "QUEST_PROGRESS", c.complete, Quest)
    -- The reward option belongs to completing: the menu locks it without that.
    WantEvent(context, "QUEST_COMPLETE", c.complete and c.reward, Quest)
    WantEvent(context, "QUEST_FINISHED", acts, Quest)
    -- The same for the quest window.
    if not acts then Quest(self, "QUEST_FINISHED") end

    if not self.hints then return end
    local key = MODIFIER_LABELS[c.pauseModifier] or "Shift"
    for parent, label in pairs(self.hints) do
        local event = label.questEvent
        if event then
            if c.questModifierMode ~= HOLD_TO_AUTOMATE or not context.callbacks[event] then
                HideModifierHint(label)
            elseif label.questKey ~= key and not NS.Safety.IsForbidden(parent) then
                if event == "GOSSIP_SHOW" or QuestHintVisible(label) then
                    SetHintKey(label, key)
                else
                    HideModifierHint(label)
                end
            end
        end
    end
end

function M:Enable()
    self.handled = {}
    self:Refresh()
end

function M:Disable()
    if self.hints then for _, label in pairs(self.hints) do HideModifierHint(label) end end
    self.questHint = nil
    self.handled = {}
    self.gossipChosen = nil
    self.greetingChosen = nil
    self.selectedQuestInfo = nil
end

S.Install("quests", M)
