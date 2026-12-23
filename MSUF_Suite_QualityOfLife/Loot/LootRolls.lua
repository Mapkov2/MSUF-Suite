local _, P = ...
local NS, S = P.NS, P.Suite
local Data, View = P.LootRollData, P.LootRollView
local History, List = P.LootRollHistory, P.LootRollList
local ID = "lootRolls"
local IN_COMBAT = { inCombat = true }
local MAX_TRACKED, RESULT_WAIT, CHOICE_SECONDS = 48, 8, 3
local BUTTON_KEYS = { "NeedButton", "GreedButton", "TransmogButton", "DisenchantButton", "PassButton" }
local M = {}
local Flush, RetryItems, WatchItems

local function PublicTable(value)
    return S.Public(value) and type(value) == "table"
end

local ACTION_NAMES = { [0] = "Pass", "Need", "Greed", "Disenchant", "Transmog" }

local function ResultText(entry, short, detailed)
    local name = entry.statusName or S.Text("Unknown")
    local action = entry.statusChoice and ACTION_NAMES[entry.statusChoice]
    if action and S.Finite(entry.statusRoll) then
        local format, label = S.Text(detailed), S.Text(action)
        local highlighted = Data.HighlightRollFormat(format, entry.statusRoll)
        return format:format(name, label, entry.statusRoll), highlighted and highlighted:format(name, label, entry.statusRoll)
    end
    return S.Text(short):format(name)
end

local function SetStatus(entry)
    entry.highlightedStatusText = nil
    if entry.status == "winner" then
        entry.statusText, entry.highlightedStatusText = ResultText(entry, "Winner: %s", "Winner: %s (%s %d)")
    elseif entry.status == "leader" then
        entry.statusText, entry.highlightedStatusText = ResultText(entry, "Current leader: %s", "Current leader: %s (%s %d)")
    elseif entry.status == "allPassed" then
        entry.statusText = S.Text("Everyone passed")
    elseif entry.choice or entry.cancelled then
        entry.statusText = S.Text("Waiting for result")
    else
        entry.statusText = nil
    end
end

local function Schedule(self)
    if self.active then self.context:After(0, Flush) end
end

local function RecordChoice(entry, choice, now)
    if entry.choice == nil then entry.choiceUntil = now + CHOICE_SECONDS end
    entry.choice = choice
end

local function IsActionable(entry, now)
    return not entry.finished and not entry.cancelled and entry.choice == nil and now < entry.endsAt
end

local function RestoreNative(self, record)
    if not record.muted then return end
    self.context:Unmute(record.frame)
    for _, control in ipairs(record.controls) do
        self.context:RestoreProperty(control, "EnableMouse")
    end
    record.muted = nil
end

local function PlainFrame(frame)
    if not frame or NS.Safety.IsForbidden(frame) then return false end
    local protected = frame:IsProtected()
    return S.Public(protected) and protected == false
end

local function NativeControls(frame)
    local result = { frame }
    local owner = frame.LootButtonContainer or frame
    if frame.IconFrame then result[#result + 1] = frame.IconFrame end
    for _, key in ipairs(BUTTON_KEYS) do
        if owner[key] then result[#result + 1] = owner[key] end
    end
    return result
end

local function SetNative(self, record, hidden)
    if not hidden then return RestoreNative(self, record) end
    for _, control in ipairs(record.controls) do
        if not PlainFrame(control) then return RestoreNative(self, record) end
    end
    -- Preserve native Show/Hide and roll cleanup. The shared shown mute host
    -- suppresses rendering; explicit child input ownership prevents ghost clicks.
    if not self.context:Mute(record.frame) then return end
    for _, control in ipairs(record.controls) do
        self.context:UnprotectedProperty(control, "IsMouseEnabled", "EnableMouse", false)
    end
    record.muted = true
end

local function NativeShown()
    Schedule(M)
end

local function AttachNative(self)
    local count = 0
    for index = 1, 4 do
        local frame = _G["GroupLootFrame" .. index]
        if PlainFrame(frame) then
            count = count + 1
            if not self.native[frame] then
                self.native[frame] = { frame = frame, controls = NativeControls(frame) }
                frame:HookScript("OnShow", NativeShown)
                frame:HookScript("OnHide", NativeShown)
            end
        end
    end
    if count == 4 then self.context:RemoveEvent("ADDON_LOADED") end
end

local function AddRoll(self, rollID, duration, now)
    if not S.Finite(rollID) or rollID <= 0 then return end
    if self.rolls[rollID] then return end
    local entry = Data.ReadRoll(rollID, duration, now)
    if not entry then
        self.pending[rollID] = S.Finite(duration) and duration or 0
        return
    end
    if #self.order >= MAX_TRACKED then return end
    self.pending[rollID] = nil
    self.rolls[rollID] = entry
    self.order[#self.order + 1] = entry
end

local function SeedRolls(self)
    local ids = GetActiveLootRollIDs()
    if not PublicTable(ids) then return end
    local now = GetTime()
    for index = 1, math.min(#ids, MAX_TRACKED) do
        local id = ids[index]
        if S.Finite(id) and id > 0 then AddRoll(self, id, C_Loot.GetLootRollDuration(id), now) end
    end
end

local function IgnoreHistory(self, token)
    if self.ignoredHistory[token] then return end
    self.ignoredHistory[token] = true
    self.ignoredOrder[#self.ignoredOrder + 1] = token
    if #self.ignoredOrder > 1024 then
        self.ignoredHistory[table.remove(self.ignoredOrder, 1)] = nil
    end
end

local function StoreDrop(self, encounterID, key)
    local entry = Data.ReadDrop(encounterID, key)
    if not entry then return end
    if self.historySince and entry.startedAt and entry.startedAt < self.historySince then return end
    local token = tostring(entry.encounterID) .. ":" .. tostring(entry.lootKey)
    if self.ignoredHistory[token] then return end
    if self.seedingHistory and entry.finished then
        IgnoreHistory(self, token)
        return
    end
    local old = self.histories[token]
    entry.token = token
    entry.removeAt = old and old.removeAt
    entry.choice = entry.selfChoice
    if entry.choice == nil and old then entry.choice = old.choice end
    if entry.finished and not entry.removeAt then entry.removeAt = GetTime() + self.config.resultSeconds end
    if not old then
        if #self.historyOrder >= MAX_TRACKED then
            local first = table.remove(self.historyOrder, 1)
            self.histories[first] = nil
        end
        self.historyOrder[#self.historyOrder + 1] = token
    end
    self.histories[token] = entry
    SetStatus(entry)
    if not self.historyOutside or self.archive[token]
        or self.historyLeftAt and entry.startedAt and entry.startedAt <= self.historyLeftAt then
        History.Record(self, entry)
    end
end

local function RefreshEncounter(self, encounterID)
    Data.EncounterKeys(encounterID, self.keys)
    for _, key in ipairs(self.keys) do StoreDrop(self, encounterID, key) end
end

local function SeedHistory(self)
    self.seedingHistory = true
    Data.EncounterIDs(self.encounters)
    for _, id in ipairs(self.encounters) do RefreshEncounter(self, id) end
    self.seedingHistory = nil
end

local function HistoryFor(self, link)
    local match, count, complete = nil, 0, 0
    for _, token in ipairs(self.historyOrder) do
        local history = self.histories[token]
        if history and history.link == link then
            match, count = history, count + 1
            if history.finished then complete = complete + 1 end
        end
    end
    return match, count, complete
end

local function RollCount(self, link)
    local count = 0
    for _, entry in ipairs(self.order) do
        if entry.link == link then count = count + 1 end
    end
    return count
end

local function BindHistory(self, now)
    for _, token in ipairs(self.historyOrder) do
        local entry = self.histories[token]
        if entry then entry.attached = nil end
    end
    for _, entry in ipairs(self.order) do
        local history, count, complete = HistoryFor(self, entry.link)
        local rolls = RollCount(self, entry.link)
        entry.counts, entry.rollNames = nil, nil
        entry.players, entry.winner = nil, nil
        entry.selfRoll = nil
        entry.finished, entry.status, entry.statusName, entry.statusRoll, entry.statusChoice = nil, nil, nil, nil, nil
        if entry.link and (count > 1 or rolls > 1) then self.ambiguousLinks[entry.link] = true end
        if history and count == 1 and rolls == 1 and not self.ambiguousLinks[entry.link] then
            history.attached = true
            entry.counts, entry.rollNames = history.counts, history.rollNames
            entry.players, entry.winner = history.players, history.winner
            entry.finished, entry.status = history.finished, history.status
            entry.statusName, entry.statusRoll, entry.statusChoice = history.statusName, history.statusRoll, history.statusChoice
            if history.choice ~= nil then RecordChoice(entry, history.choice, now) end
            entry.selfRoll = history.selfRoll
            if history.removeAt then entry.removeAt = history.removeAt end
        elseif entry.cancelled and count >= rolls and complete == count and count > 0 then
            -- Equal hyperlinks carry no native rollID. Show each history key
            -- independently instead of assigning somebody else's winner.
            entry.removeAt = now
        end
        SetStatus(entry)
        if not entry.removeAt and entry.endsAt then entry.removeAt = entry.endsAt + RESULT_WAIT end
    end
end

local function ReconcileRequests(self, now)
    -- Blizzard rebuilds its roll controls from the pending IDs. History and
    -- CANCEL_LOOT_ROLL can arrive on different frames from that change.
    local activeIDs
    for _, entry in ipairs(self.order) do
        if entry.requestedChoice ~= nil and not entry.confirmationRequired and IsActionable(entry, now) then
            if not activeIDs then
                local ids = GetActiveLootRollIDs()
                if not PublicTable(ids) then return end
                for _, id in ipairs(ids) do
                    if not S.Finite(id) then return end
                end
                activeIDs = ids
            end
            local pending = false
            for _, id in ipairs(activeIDs) do
                if id == entry.rollID then
                    pending = true
                    break
                end
            end
            if not pending then RecordChoice(entry, entry.requestedChoice, now) end
        end
    end
end

local function Purge(self, now)
    local changed = false
    for index = #self.order, 1, -1 do
        local entry = self.order[index]
        if entry.removeAt and entry.removeAt <= now then
            self.rolls[entry.rollID] = nil
            table.remove(self.order, index)
            changed = true
        end
    end
    for index = #self.historyOrder, 1, -1 do
        local token = self.historyOrder[index]
        local entry = self.histories[token]
        if entry and entry.removeAt and entry.removeAt <= now then
            if entry.finished then IgnoreHistory(self, token) end
            self.histories[token] = nil
            table.remove(self.historyOrder, index)
            changed = true
        end
    end
    for link in pairs(self.ambiguousLinks) do
        local _, count = HistoryFor(self, link)
        if count == 0 and RollCount(self, link) == 0 then self.ambiguousLinks[link] = nil end
    end
    return changed
end

local function ChoiceExpiry(self, entry)
    if not entry.choiceUntil then return nil end
    if not entry.finished and (self.openRoll == entry.rollID or self.config.showParticipants) and S.Finite(entry.endsAt) then
        return math.max(entry.choiceUntil, entry.endsAt)
    end
    return entry.choiceUntil
end

local function NextExpiry(self, now)
    local deadline
    for _, entry in ipairs(self.order) do
        if entry.removeAt and (not deadline or entry.removeAt < deadline) then deadline = entry.removeAt end
        local visibleUntil = ChoiceExpiry(self, entry) or not entry.cancelled and entry.endsAt
        if visibleUntil and visibleUntil > now and (not deadline or visibleUntil < deadline) then
            deadline = visibleUntil
        end
    end
    for _, token in ipairs(self.historyOrder) do
        local entry = self.histories[token]
        if entry and entry.removeAt and (not deadline or entry.removeAt < deadline) then deadline = entry.removeAt end
    end
    if deadline then
        self.context:After(math.max(0, deadline - now), Flush)
    else
        self.context:Cancel(Flush)
    end
end

local function Append(self, entry)
    if #self.visibleEntries < self.config.maxRows then
        self.visibleEntries[#self.visibleEntries + 1] = entry
    end
end

local function SelectRows(self, now)
    for index = #self.visibleEntries, 1, -1 do self.visibleEntries[index] = nil end
    -- Unanswered choices always precede waiting/results. Overflow keeps its
    -- native window, so limiting the custom stack cannot hide a decision.
    for _, entry in ipairs(self.order) do
        if IsActionable(entry, now) then Append(self, entry) end
    end
    for _, entry in ipairs(self.order) do
        local visibleUntil = ChoiceExpiry(self, entry)
        if visibleUntil and now < visibleUntil and (not entry.finished or not self.config.showResults) then
            Append(self, entry)
        end
    end
    if not self.config.showResults then return end
    for _, entry in ipairs(self.order) do
        if entry.finished then Append(self, entry) end
    end
    for _, token in ipairs(self.historyOrder) do
        local entry = self.histories[token]
        if entry and entry.finished and not entry.attached then Append(self, entry) end
    end
end

local function NativeVisible(self, rollID, now)
    local claimed = self.rolls[rollID]
    if claimed and claimed.requestedChoice ~= nil and claimed.choice ~= nil and not claimed.cancelled then
        return true
    end
    for _, entry in ipairs(self.visibleEntries) do
        if entry.rollID == rollID and IsActionable(entry, now) then return true end
    end
    return false
end

local function Samples()
    return {
        { name = S.Text("Example equipment"), icon = "Interface\\Icons\\INV_Sword_04",
            quality = 4, itemLevel = 120, count = 1, bindOnPickUp = true,
            canNeed = true, canGreed = true, counts = { [1] = 2, [2] = 3, [0] = 1 },
            remaining = 42 },
        { name = S.Text("Example equipment"), icon = "Interface\\Icons\\INV_Misc_QuestionMark",
            quality = 3, count = 1, canNeed = true, canGreed = true, choice = 1 },
        { name = S.Text("Example equipment"), icon = "Interface\\Icons\\INV_Shield_04",
            quality = 4, count = 1, finished = true, choice = 2,
            statusText = S.Text("Winner: %s"):format(S.Text("Example player")) },
    }
end

local function TestSamples(size)
    local entries = Samples()
    local sample = entries[1]
    sample.token, sample.players = "preview", {}
    local classes = { "WARRIOR", "PRIEST", "MAGE", "DRUID", "ROGUE" }
    local choices = { S.Text("Main spec"), S.Text("Off spec"), S.Text("Greed"), S.Text("Pass"), S.Text("Pending") }
    for index = 1, size do
        local slot = math.ceil(index * #choices / size)
        local name = S.Text("Example player %d"):format(index)
        sample.players[index] = { name = name, coloredName = name, class = classes[(index - 1) % #classes + 1],
            key = name, label = choices[slot], roll = slot <= 3 and (index == 1 and 100 or math.max(1, 90 - index * 5)),
            winner = index == 1 }
    end
    return entries
end

local function EndTest(self)
    self.testEntries, self.openRoll, self.rollListClosed = nil, nil, nil
    Schedule(self)
end

local function Tick(_, elapsed)
    if not M.active then return end
    M.tickElapsed = (M.tickElapsed or 0) + elapsed
    if M.tickElapsed < .1 then return end
    M.tickElapsed = 0
    View.Tick(M, GetTime())
end

Flush = function(self)
    if not self.active then return end
    AttachNative(self)
    local now = GetTime()
    Purge(self, now)
    BindHistory(self, now)
    if Purge(self, now) then BindHistory(self, now) end
    ReconcileRequests(self, now)
    self.visibleEntries = self.liveEntries
    SelectRows(self, now)
    NextExpiry(self, now)
    WatchItems(self)
    local pad = S.GamepadUI()
    if self.testEntries and #self.visibleEntries > 0 then
        self.testEntries = nil
        self.context:Cancel(EndTest)
    end
    self.showingTest = self.testEntries ~= nil and #self.visibleEntries == 0 and not pad and not S.editMode
    if self.showingTest then
        self.visibleEntries = self.testEntries
        self.showingSamples = true
    elseif S.editMode and #self.visibleEntries == 0 and not pad then
        self.sampleEntries = self.sampleEntries or Samples()
        self.visibleEntries = self.sampleEntries
        self.showingSamples = true
    elseif self.showingSamples then
        self.showingSamples = nil
    end
    View.Paint(self)
    local ticking = View.Tick(self, now)
    self.host:SetShown(not pad and #self.visibleEntries > 0)
    List.Update(self, pad or S.editMode)
    for frame, record in pairs(self.native) do
        local rollID = frame.rollID
        local hidden = not pad and not S.editMode and S.Finite(rollID) and NativeVisible(self, rollID, now)
        SetNative(self, record, hidden)
    end
    self.host:SetScript("OnUpdate", not pad and ticking and Tick or nil)
end

local function CheckSubmission(self)
    Flush(self)
end

WatchItems = function(self)
    local needed = next(self.pending) ~= nil
    for _, entry in ipairs(self.order) do
        if self.config.showItemLevel and not entry.itemLevel then needed = true end
    end
    for _, token in ipairs(self.historyOrder) do
        local entry = self.histories[token]
        if entry and (not entry.icon or not entry.name or entry.name == entry.link) then needed = true end
    end
    if needed then self.context:Event("GET_ITEM_INFO_RECEIVED", RetryItems, IN_COMBAT)
    else
        self.context:RemoveEvent("GET_ITEM_INFO_RECEIVED")
        self.context:Cancel(RetryItems)
    end
end

RetryItems = function(self)
    if not self.active then return end
    local now = GetTime()
    for rollID, duration in pairs(self.pending) do AddRoll(self, rollID, duration, now) end
    for _, entry in ipairs(self.order) do
        local current = Data.ReadRoll(entry.rollID, nil, now)
        if current then
            entry.name, entry.icon, entry.itemLevel = current.name, current.icon, current.itemLevel
            entry.link, entry.quality = current.link, current.quality
        end
    end
    for _, token in ipairs(self.historyOrder) do
        local entry = self.histories[token]
        if entry and (not entry.icon or not entry.name or entry.name == entry.link) then
            StoreDrop(self, entry.encounterID, entry.lootKey)
        end
    end
    WatchItems(self)
    Schedule(self)
end

local function StartRoll(self, _, rollID, duration)
    AddRoll(self, rollID, duration, GetTime())
    if next(self.pending) then self.context:After(.2, RetryItems) end
    WatchItems(self)
    Schedule(self)
end

local function CancelRoll(self, _, rollID)
    if not S.Finite(rollID) then return end
    self.pending[rollID] = nil
    local entry = self.rolls[rollID]
    if entry then
        entry.cancelled = true
        local now = GetTime()
        if entry.choice == nil and entry.requestedChoice ~= nil and not entry.confirmationRequired and now < entry.endsAt then
            RecordChoice(entry, entry.requestedChoice, now)
        end
    end
    Schedule(self)
end

local function ConfirmRoll(self, _, rollID, rollType)
    if not S.Finite(rollID) or not S.Finite(rollType) then return end
    local entry = self.rolls[rollID]
    if entry and entry.requestedChoice == rollType then entry.confirmationRequired = true end
end

local function NativeConfirmed(rollID, rollType)
    if not M.active or not S.Finite(rollID) or not S.Finite(rollType) then return end
    local entry = M.rolls[rollID]
    if not entry or not entry.confirmationRequired or entry.requestedChoice ~= rollType then return end
    entry.confirmationRequired = nil
    local now = GetTime()
    -- The cancel event can fire inside ConfirmLootRoll, before the post-hook.
    if entry.cancelled and entry.choice == nil and now < entry.endsAt then RecordChoice(entry, rollType, now) end
    Schedule(M)
    M.context:After(.25, CheckSubmission)
end

local function CancelAll(self)
    for _, entry in ipairs(self.order) do entry.removeAt = 0 end
    for key in pairs(self.pending) do self.pending[key] = nil end
    Schedule(self)
end

local function HistoryDrop(self, _, encounterID, key)
    StoreDrop(self, encounterID, key)
    Schedule(self)
end

local function HistoryEncounter(self, _, encounterID)
    RefreshEncounter(self, encounterID)
    Schedule(self)
end

local function ClearHistory(self)
    self.histories, self.historyOrder, self.ignoredHistory, self.ignoredOrder = {}, {}, {}, {}
    self.ambiguousLinks = {}
    if not self.rolls[self.openRoll] then self.openRoll = nil end
    self.rollListClosed, self.historySince = nil, nil
    History.Reset(self)
    Schedule(self)
end

local function ZoneChanged(self)
    local location = History.Location()
    if not location then return end
    if location == "none" and self.historyLocation and self.historyLocation ~= "none" then
        -- A corpse run can enter the open world before returning to the same instance.
        if not self.historyOutside then self.historyLeftAt = History.Time() end
        self.historyOutside = true
        return
    end
    self.historyOutside, self.historyLeftAt = nil, nil
    if self.historyLocation and location ~= self.historyLocation then
        ClearHistory(self)
        self.historySince = History.Time()
    end
    self.historyLocation = location
end

local function InterfaceChanged(self)
    SeedRolls(self)
    Schedule(self)
end

function M:Choose(entry, rollType)
    if not self.active or S.editMode or S.GamepadUI() or not entry or not S.Finite(entry.rollID) then return end
    local now = GetTime()
    if self.rolls[entry.rollID] ~= entry or not IsActionable(entry, now) then return end
    local live = Data.ReadRoll(entry.rollID, nil, now)
    if not live or not S.Finite(rollType) then return end
    local allowed = rollType == 0 or rollType == 1 and live.canNeed or rollType == 2 and live.canGreed
        or rollType == 3 and live.canDisenchant or rollType == 4 and live.canTransmog
    if not allowed then return end
    entry.requestedChoice = rollType
    entry.confirmationRequired = nil
    RollOnLoot(entry.rollID, rollType)
    Schedule(self)
    self.context:After(.25, CheckSubmission)
end

function M:ToggleParticipants(entry)
    if not self.active or not entry then return end
    local key = entry.rollID or entry.token
    if self.rollListPanel and self.rollListPanel.frame:IsShown() and self.rollListPanel.key == key then
        self.openRoll, self.rollListClosed = nil, self.firstRollListKey or key
    else
        self.openRoll, self.rollListClosed = key, nil
    end
    List.Update(self, S.GamepadUI() or S.editMode)
    Schedule(self)
end

function M:ToggleRollHistory(recent)
    if self.active and not S.GamepadUI() and not S.editMode then List.ToggleHistory(self, recent) end
end

function M:Preview(size)
    if not self.active or NS.InCombat() or S.GamepadUI() or S.editMode then return end
    if self.showingTest then
        self.context:Cancel(EndTest)
        EndTest(self)
    elseif #self.liveEntries == 0 then
        self.testEntries = TestSamples(size)
        self.openRoll, self.rollListClosed = nil, nil
        self.context:After(30, EndTest)
        Schedule(self)
    end
end

function M:Enable()
    List.Invalidate(self)
    self.rolls, self.order, self.pending = {}, {}, {}
    self.histories, self.historyOrder = {}, {}
    self.visibleEntries, self.keys, self.encounters = {}, {}, {}
    self.liveEntries, self.ignoredHistory, self.ignoredOrder = self.visibleEntries, {}, {}
    self.ambiguousLinks = {}
    self.historyLocation, self.historySince = History.Location(), nil
    self.historyOutside, self.historyLeftAt = nil, nil
    self.openRoll, self.rollListClosed = nil, nil
    History.Reset(self)
    self.native = self.native or {}
    if not self.confirmHooked then
        hooksecurefunc("ConfirmLootRoll", NativeConfirmed)
        self.confirmHooked = true
    end
    View.Layout(self)
    self.context:Event("START_LOOT_ROLL", StartRoll, IN_COMBAT)
    self.context:Event("CANCEL_LOOT_ROLL", CancelRoll, IN_COMBAT)
    self.context:Event("CANCEL_ALL_LOOT_ROLLS", CancelAll, IN_COMBAT)
    self.context:Event("CONFIRM_LOOT_ROLL", ConfirmRoll, IN_COMBAT)
    self.context:Event("CONFIRM_DISENCHANT_ROLL", ConfirmRoll, IN_COMBAT)
    self.context:Event("LOOT_HISTORY_UPDATE_DROP", HistoryDrop, IN_COMBAT)
    self.context:Event("LOOT_HISTORY_UPDATE_ENCOUNTER", HistoryEncounter, IN_COMBAT)
    self.context:Event("LOOT_HISTORY_CLEAR_HISTORY", ClearHistory, IN_COMBAT)
    self.context:Event("PLAYER_ENTERING_WORLD", ZoneChanged, IN_COMBAT)
    self.context:Event("INPUT_DEVICE_INTERFACE_TRANSITION", InterfaceChanged, IN_COMBAT)
    self.context:Event("ADDON_LOADED", NativeShown, IN_COMBAT)
    AttachNative(self)
    SeedRolls(self)
    SeedHistory(self)
    WatchItems(self)
    Flush(self)
end

function M:Refresh()
    if self.showingSamples then self.visibleEntries = {} end
    List.Invalidate(self)
    View.Layout(self)
    Flush(self)
end

function M:Disable()
    for _, record in pairs(self.native or {}) do RestoreNative(self, record) end
    if self.host then
        self.host:SetScript("OnUpdate", nil)
        self.host:Hide()
    end
    List.Update(self, true)
    self.showingSamples, self.showingTest, self.testEntries = nil, nil, nil
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "lootrolls", {
        label = "Loot roll window", order = 629,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return NS.AnchorPoints[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "width", "rowHeight", "scale" },
        sizeKeys = { "width", "rowHeight", "scale" },
    })
end

function S.DrawLootRollPreview(parent, config, _, viewport)
    local view = parent.suiteLootRollPreview
    if not view then
        view = { previewParent = parent, visibleEntries = Samples() }
        parent.suiteLootRollPreview = view
    end
    view.config, view.previewViewport = config, viewport
    View.Layout(view)
    View.Paint(view)
    View.Tick(view, GetTime())
    return view.host
end

-- The options preview counts its open sample roll down as the game does and
-- starts it again at the end. The menu's one preview driver calls this
-- (MSUF_Suite_Options/Menu/PreviewMotion.lua) only while the preview shows and
-- out of combat; it returns false once the sample is gone.
function S.TickLootRollPreview(parent, now)
    local view = parent.suiteLootRollPreview
    if not (view and view.host and view.host:IsVisible() and S.Finite(now)) then return false end
    for index = 1, view.viewCount or 0 do
        local entry = view.visibleEntries[index]
        if entry and S.Finite(entry.remaining) and not (S.Finite(entry.endsAt) and entry.endsAt > now) then
            entry.duration, entry.endsAt = entry.remaining, now + entry.remaining
        end
    end
    View.Tick(view, now)
    return true
end

function S.DrawLootRollListTest(parent, config, viewport)
    local view = parent.suiteLootRollListTest
    if not view then
        local entry = TestSamples(40)[1]
        local winner = entry.players[1].name
        entry.statusText = S.Text("Winner: %s"):format(winner)
        view = { previewParent = parent, entry = entry, lootWins = { [winner] = 2 } }
        parent.suiteLootRollListTest = view
    end
    view.config = config
    return List.DrawTest(view, viewport)
end

S.Install(ID, M)
