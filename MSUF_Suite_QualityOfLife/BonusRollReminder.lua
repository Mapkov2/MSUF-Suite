local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local M, CURRENCY = {}, 3418
local RAIDS = { [2987] = true, [3004] = true, [3095] = true }

local function Seasonal(kind, map)
    if kind == "raid" then return RAIDS[map] end
    if kind ~= "party" then return false end
    local maps = C_ChallengeMode.GetMapTable()
    if not S.Public(maps) or type(maps) ~= "table" then return false end
    for i = 1, math.min(64, #maps) do
        if S.Finite(maps[i]) then
            local instance = select(6, C_ChallengeMode.GetMapUIInfo(maps[i]))
            if S.Finite(instance) and instance == map then return true end
        end
    end
end

local function Check(self)
    if not self.active or NS.InCombat() then return end
    local _, kind, difficulty, _, _, _, _, map = GetInstanceInfo()
    if not S.PublicText(kind) or not S.Finite(map) or not S.Finite(difficulty) then return end
    if kind ~= "party" and kind ~= "raid" then
        self.notified = nil
        return
    end
    if self.notified == map or difficulty == 8 or not Seasonal(kind, map) then return end
    local key = C_ChallengeMode.IsChallengeModeActive()
    if not S.Public(key) or key ~= false then return end
    local fight = C_InstanceEncounter.IsEncounterInProgress()
    if not S.Public(fight) or fight ~= false then return end
    local info = C_CurrencyInfo.GetCurrencyInfo(CURRENCY)
    if S.PublicField(info, "discovered") ~= true then return end
    local max, earned = S.PublicField(info, "maxQuantity"), S.PublicField(info, "totalEarned")
    if not S.Finite(max) or not S.Finite(earned) or earned < 0 or max <= earned then return end
    self.notified = map
    S.Print(S.Text("Bonus rolls still available to earn: %d"):format(max - earned))
end

local function Enter(self)
    self.context:After(.5, Check)
end
function M:Enable()
    self.context:Event("PLAYER_ENTERING_WORLD", Enter)
    self.context:Event("CHALLENGE_MODE_MAPS_UPDATE", Enter)
    self.context:Event("ZONE_CHANGED_NEW_AREA", Enter)
    Enter(self)
end
function M:Refresh() Enter(self) end
function M:Disable() self.notified = nil end
S.Install("bonusRollReminder", M)
