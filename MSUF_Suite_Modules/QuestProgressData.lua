local _, P = ...
local NS, S = P.NS, P.Suite
local D = {}
P.QuestProgressData = D
S.QuestObjectiveLabel = P.Objectives.ObjectiveProgressLabel

local Finite, Public, Text = S.Finite, S.Public, S.PublicText
local MESSAGE_NAMES = {
    "ERR_QUEST_ADD_KILL_SII",
    "ERR_QUEST_ADD_ITEM_SII",
    "ERR_QUEST_ADD_FOUND_SII",
    "ERR_QUEST_ADD_PLAYER_KILL_SII",
    "ERR_QUEST_OBJECTIVE_COMPLETE_S",
}

local function Escape(text)
    return (text:gsub("(%p)", "%%%1"))
end

-- Build patterns from this client's localized messages, including locales
-- that reorder the subject and counts with positional format arguments.
local function Compile(format)
    if not format then return end
    local parts, order, cursor = { "^" }, {}, 1
    while true do
        local first, last, position, kind = format:find("%%(%d*%$?)([sd%%])", cursor)
        if not first then break end
        parts[#parts + 1] = Escape(format:sub(cursor, first - 1))
        if kind == "%" then
            parts[#parts + 1] = "%%"
        else
            order[#order + 1] = tonumber(position:match("%d+")) or #order + 1
            parts[#parts + 1] = kind == "s" and "(.+)" or "(%d+)"
        end
        cursor = last + 1
    end
    if #order ~= 1 and #order ~= 3 then return end
    parts[#parts + 1] = Escape(format:sub(cursor)) .. "$"
    return table.concat(parts), order
end

function D.BuildTypes()
    local types = {}
    for _, name in ipairs(MESSAGE_NAMES) do
        local id = _G["LE_GAME_" .. name]
        if Finite(id) then
            local pattern, order = Compile(Text(_G[name]))
            types[id] = { pattern = pattern, order = order, complete = name == "ERR_QUEST_OBJECTIVE_COMPLETE_S" }
        end
    end
    return types
end

local function Parse(spec, text)
    if not spec.pattern then return end
    local first, second, third = text:match(spec.pattern)
    if not first then return end
    local order = spec.order
    local capture = { [order[1]] = first }
    if second then capture[order[2]], capture[order[3]] = second, third end
    local current, required = tonumber(capture[2]), tonumber(capture[3])
    if not (Finite(current) and Finite(required) and required > 0) then current, required = nil, nil end
    return capture[1], current, required
end

function D.Notice(spec, message)
    local label, current, required = Parse(spec, message)
    return {
        spec = spec, message = message, label = label or message, parsed = label ~= nil,
        current = current, required = required, complete = spec.complete or (required and current >= required),
    }
end

local function Subject(notice, objectiveText, current, required, types)
    if objectiveText == notice.message or objectiveText == notice.label then return true end
    if Parse(notice.spec, objectiveText) == notice.label then return true end
    if notice.spec.complete then
        for _, spec in pairs(types) do
            if not spec.complete and Parse(spec, objectiveText) == notice.label then return true end
        end
    end
    return P.Objectives.ObjectiveProgressLabel(objectiveText, current, required) == notice.label
end

local function MatchObjective(notice, objective, types)
    if not (Public(objective) and type(objective) == "table" and canaccesstable(objective)) then return false end
    local label = Text(objective.text)
    if not label then return false end
    local current, required = objective.numFulfilled, objective.numRequired
    if notice.required then
        if not (Finite(current) and Finite(required) and required == notice.required
            and current >= notice.current) then return false end
    elseif notice.complete then
        local done = objective.finished
        if not Public(done) or done ~= true then return false end
    end
    return Subject(notice, label, current, required, types), current, required
end

local function ReadQuest(id, title)
    local objectives = C_QuestLog.GetQuestObjectives(id)
    if Public(objectives) and type(objectives) == "table" and canaccesstable(objectives) then
        return { id = id, title = title, objectives = objectives }
    end
end

-- Read only in a batch that received an actual quest notice. Watch-update
-- hints also cover quests whose log header is currently collapsed.
function D.Quests(hints)
    local quests = {}
    local count = C_QuestLog.GetNumQuestLogEntries()
    if Finite(count) then
        for index = 1, count do
            local info = C_QuestLog.GetInfo(index)
            if Public(info) and type(info) == "table" and canaccesstable(info) then
                local id = info.questID
                if Finite(id) and id > 0 then quests[id] = ReadQuest(id, Text(info.title)) end
            end
        end
    end
    for id in pairs(hints) do
        if not quests[id] then quests[id] = ReadQuest(id, S.ReadText(C_QuestLog.GetTitleForQuestID, id)) end
    end
    return quests
end

-- QuestLogDocumentation.lua exposes ReadyForTurnIn on Retail and Forever.
-- An unreadable value must never turn a completed quest into a new transition.
function D.ReadyStates(previous, notify)
    local count = C_QuestLog.GetNumQuestLogEntries()
    if not Finite(count) then return previous end
    local states = {}
    for index = 1, count do
        local info = C_QuestLog.GetInfo(index)
        if Public(info) and type(info) == "table" and canaccesstable(info) then
            local id = info.questID
            local task, hidden = info.isTask, info.isHidden
            if Finite(id) and id > 0 and Public(task) and task ~= true and Public(hidden) and hidden ~= true then
                local ready = C_QuestLog.ReadyForTurnIn(id)
                if not Public(ready) or type(ready) ~= "boolean" then ready = previous[id] end
                states[id] = ready
                if ready == true and previous[id] == false and notify then
                    notify(id, Text(info.title))
                end
            end
        end
    end
    return states
end

local function MatchQuest(notice, quest, types)
    for index = 1, #quest.objectives do
        local matched, current, required = MatchObjective(notice, quest.objectives[index], types)
        if matched then return index, current, required end
    end
end

function D.Associate(notice, quests, hints, types)
    local best, score, ambiguous, objectiveIndex, current, required
    for id, quest in pairs(quests) do
        local index, fulfilled, total = MatchQuest(notice, quest, types)
        if index then
            local rank = hints[id] and 2 or 1
            if not score or rank > score then
                best, score, ambiguous = quest, rank, false
                objectiveIndex, current, required = index, fulfilled, total
            elseif rank == score then
                ambiguous = true
            end
        end
    end
    if not best or ambiguous then return end
    notice.questID, notice.questTitle, notice.objectiveIndex = best.id, best.title, objectiveIndex
    if notice.complete and not notice.required and Finite(current) and Finite(required) and required > 0 then
        notice.current, notice.required = current, required
    end
end

-- UIErrorsFrame.lua exposes a selective filter for UI_INFO_MESSAGE on Retail
-- (ab5cb850) and Forever (d9c22e32). QuestMapFrame_OnEvent also adds a
-- separate, untyped QUEST_LOG_CRITERIA_UPDATE line directly to the frame.
-- It has no per-type filter and stays with Blizzard.
local QUERY = {}

local function Usable(frame)
    return frame and not NS.Safety.IsForbidden(frame)
end

function D.ReleaseFilter(self)
    local frame = self.native
    if Usable(frame) then
        for id in pairs(self.filtered) do
            local enabled = frame:ShouldDisplayMessageType(id, QUERY)
            if Public(enabled) and enabled == false then frame:SetMessageTypeEnabled(id, true) end
        end
    end
    self.native, self.filtered = nil, nil
end

function D.SyncFilter(self)
    local frame = _G.UIErrorsFrame
    local replace = self.config.replaceBlizzard and not S.editMode
    if frame ~= self.native or not replace then D.ReleaseFilter(self) end
    if not replace then
        self.context:RemoveEvent("ADDON_LOADED")
    elseif not Usable(frame) then
        self.context:Event("ADDON_LOADED", D.SyncFilter)
    else
        self.context:RemoveEvent("ADDON_LOADED")
        if self.native then return end
        self.native, self.filtered = frame, {}
        for id in pairs(self.types) do
            local enabled = frame:ShouldDisplayMessageType(id, QUERY)
            if Public(enabled) and enabled == true then
                frame:SetMessageTypeEnabled(id, false)
                self.filtered[id] = true
            end
        end
    end
end
