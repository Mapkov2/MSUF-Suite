local _, P = ...
local NS, S = P.NS, P.Suite
if not NS.Client.isForever then return end
-- Turns the character's tracking spell back on after a login, a loading
-- screen or a death. Only the player's own change is remembered: what the
-- game clears while the character is dead or loading is not.
local ID = "foreverTracking"
local IN_COMBAT = { inCombat = true }
local M = {}

local function Each(visit, saved)
    local count = C_Minimap.GetNumTrackingTypes()
    if not S.Finite(count) then return end
    for index = 1, count do
        local info = C_Minimap.GetTrackingInfo(index)
        if S.Public(info) and type(info) == "table" and S.Finite(info.spellID) and S.Public(info.active) then
            visit(saved, index, info)
        end
    end
end

local function Remember(saved, _, info) saved[info.spellID] = info.active == true or nil end
local function TurnOn(saved, index, info)
    if not saved[info.spellID] then return end
    M.found = true
    if not info.active then C_Minimap.SetTracking(index, true) end
end
-- The spell counts as active only once its cast is through. Another tracking
-- that is on instead is the player's new choice.
local function Check(saved, _, info)
    if info.active and not saved[info.spellID] then M.chosen = true end
    if saved[info.spellID] and not info.active then M.waiting = true end
end

local function Dead()
    local dead = UnitIsDeadOrGhost("player")
    return not S.Public(dead) or dead
end

-- Until every saved tracking is back on, a change is the restore itself and
-- removes nothing from the saved choice.
local Restore
local function Changed(self)
    if Dead() then return end
    local saved = S.CharacterData(ID)
    if not saved then return end
    if not self.ready then
        self.chosen, self.waiting = nil, nil
        Each(Check, saved)
        if not self.chosen and (self.waiting or not self.found) then
            -- The client's list came after the restore.
            if not self.found then self.context:After(1, Restore) end
            return
        end
        self.ready = true
    end
    Each(Remember, saved)
end

Restore = function(self, event)
    if Dead() then return end
    if NS.InCombat(event) then
        self.context:Event("PLAYER_REGEN_ENABLED", Restore, IN_COMBAT)
        return
    end
    self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
    local saved = S.CharacterData(ID)
    if not saved then return end
    self.found = next(saved) == nil
    Each(TurnOn, saved)
    if self.found then Changed(self) end
end

-- The client sends its tracking list shortly after the world or the body.
local function Settle(self) self.context:After(1, Restore) end
local function Pause(self)
    self.ready, self.found = nil, nil
    self.context:Cancel(Restore)
end

function M:Enable()
    self.context:Event("MINIMAP_UPDATE_TRACKING", Changed, IN_COMBAT)
    self.context:Event("PLAYER_ENTERING_WORLD", Settle, IN_COMBAT)
    self.context:Event("PLAYER_ALIVE", Settle, IN_COMBAT)
    self.context:Event("PLAYER_UNGHOST", Settle, IN_COMBAT)
    self.context:Event("PLAYER_DEAD", Pause, IN_COMBAT)
    self.context:Event("PLAYER_LEAVING_WORLD", Pause, IN_COMBAT)
    Settle(self)
end

function M:Disable() Pause(self) end

S.Install(ID, M)
