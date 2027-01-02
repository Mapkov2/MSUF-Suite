local _, P = ...
local NS, S = P.NS, P.Suite
local IN_COMBAT = { inCombat = true }
local M = {}
local Public = S.Public
local STOP_DELAY = 30
local EVENTS = {
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_DIFFICULTY_CHANGED", "UPDATE_INSTANCE_INFO",
    "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET",
}

-- Unknown difficulties are intentionally left alone. New client difficulties
-- should not silently disable a log that the player or another addon started.
local dungeon = {
    [1] = "dungeonNormal",
    [150] = "dungeonNormal",
    [216] = "dungeonNormal",
    [2] = "dungeonHeroic",
    [23] = "dungeonMythic",
    [8] = "dungeonMythicPlus",
    [24] = "dungeonTimewalking",
}
local raid = {
    [7] = "raidLFR",
    [17] = "raidLFR",
    [151] = "raidLFR",
    [3] = "raidNormal",
    [4] = "raidNormal",
    [9] = "raidNormal",
    [14] = "raidNormal",
    [220] = "raidNormal",
    [242] = "raidNormal", -- Forever 20-player
    [243] = "raidNormal", -- Forever 10-player
    [5] = "raidHeroic",
    [6] = "raidHeroic",
    [15] = "raidHeroic",
    [16] = "raidMythic",
    [233] = "raidMythic",
    [33] = "raidTimewalking",
}

local function LoggingState()
    -- Same read-only query as Blizzard_ChatFrameBase/Shared/SlashCommands.lua.
    local enabled = LoggingCombat()
    if not Public(enabled) or type(enabled) ~= "boolean" then return nil end
    return enabled
end

local function Decision(config)
    local _, instanceType, difficulty, _, _, _, _, instanceID = GetInstanceInfo()
    if not Public(instanceType) then return nil end
    if instanceType == "none" then return false end
    if instanceType == "pvp" or instanceType == "arena" then return config.pvp == true end
    -- Delves report the "scenario" instance type (difficulty 208), so the
    -- Delves switch decides them before the Scenarios switch.
    if instanceType == "scenario" then
        local delve = C_DelvesUI.HasActiveDelve()
        if Public(delve) and delve == true or Public(difficulty) and difficulty == 208 then
            return config.delve == true
        end
        return config.scenario == true
    end
    if (M.logNever or M.logAlways) and (instanceType == "party" or instanceType == "raid") then
        if not Public(instanceID) or type(instanceID) ~= "number" or instanceID <= 0 then return nil end
        if M.logNever and M.logNever[instanceID] then return false end
        if M.logAlways and M.logAlways[instanceID] then return true end
    end
    if not Public(difficulty) or type(difficulty) ~= "number" then return nil end
    local key = instanceType == "party" and dungeon[difficulty]
        or instanceType == "raid" and raid[difficulty]
    if not key then return nil end
    return config[key] == true
end

local function Notice(self, enabled)
    if self.config.chatNotice then
        NS.Print(S.Text(enabled and "Combat logging started." or "Combat logging stopped."))
    end
end

-- A delayed stop is one job: the first request starts the STOP_DELAY wait.
local function CancelStop(self)
    self.stopJob:Cancel()
end

local function StopOwned(self)
    if not self.startedBySuite then return end
    if LoggingState() == true then
        LoggingCombat(false)
        if LoggingState() == false then Notice(self, false) end
    end
    self.startedBySuite = false
end

local function StartLogging(self, current)
    CancelStop(self)
    -- A manual stop during a selected instance wins until the player
    -- leaves that category, whoever started the log. No combat-log event
    -- stream is sampled.
    if (self.startedBySuite or self.seenOn) and not current then
        self.startedBySuite = false
        self.manualStop = true
    end
    self.seenOn = current
    if current or self.manualStop then return end
    LoggingCombat(true)
    if LoggingState() == true then
        self.startedBySuite = true
        Notice(self, true)
    end
end

local function DelayedStop(self)
    -- Zone and difficulty can change without another reliable event
    -- before the wait ends. Recheck before stopping the log.
    if Decision(self.config) == false then StopOwned(self) end
end

local function ScheduleStop(self)
    self.stopJob:Request()
end

local UNREADABLE = "unreadable"
local function Evaluate(self)
    local wanted = Decision(self.config)
    if wanted == nil then return UNREADABLE end
    local current = LoggingState()
    if current == nil then return UNREADABLE end
    if wanted then
        StartLogging(self, current)
        return
    end

    self.manualStop, self.seenOn = nil, nil
    if not self.startedBySuite or not current then
        self.startedBySuite = false
        CancelStop(self)
        return
    end
    local policy = self.config.stopPolicy
    if policy == 3 then
        -- Leave the log running: the player now owns it.
        CancelStop(self)
        self.startedBySuite = false
    elseif policy == 2 then
        ScheduleStop(self)
    else
        CancelStop(self)
        StopOwned(self)
    end
end

local function ReadOverrides(self)
    local c = self.config
    self.logAlways = c.logAlways and c.logAlways ~= "" and S.QoLParseIDs(c.logAlways, 200) or nil
    self.logNever = c.logNever and c.logNever ~= "" and S.QoLParseIDs(c.logNever, 200) or nil
end

function M:Refresh()
    ReadOverrides(self)
    -- An unreadable refresh cannot confirm the old stop under the new settings.
    if Evaluate(self) == UNREADABLE then CancelStop(self) end
end

function M:Enable()
    ReadOverrides(self)
    self.stopJob = self.context:Coalesce(STOP_DELAY, DelayedStop)
    -- A /reload keeps the log running: inside selected content it is still the one the Suite started. A log met by any
    -- later start (a setting, another profile) is the player's.
    self.startedBySuite = self.startedBySuite == nil and S.combatLogAtLogin
        and LoggingState() == true and Decision(self.config) == true
    self.manualStop = nil
    for i = 1, #EVENTS do self.context:Event(EVENTS[i], Evaluate, IN_COMBAT) end
    Evaluate(self)
end

function M:Disable()
    self.logNever, self.logAlways = nil, nil
    CancelStop(self)
    StopOwned(self)
    self.manualStop, self.seenOn = nil, nil
end

S.Install("combatLog", M)
