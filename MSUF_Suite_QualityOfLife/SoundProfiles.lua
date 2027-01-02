local _, P = ...
local NS, S = P.NS, P.Suite
local M = {}
local IN_COMBAT = { inCombat = true }
local CVARS = { Sound_MusicVolume = "Music", Sound_AmbienceVolume = "Ambience", Sound_SFXVolume = "Effects" }
-- The activities (S.InstanceKind) that always have a volume profile. Battlegrounds
-- and arenas ("pvp") keep the player's own volumes until their profile is on.
local PROFILES = { world = true, party = true, raid = true }
local EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED" }
-- At most this many sound file IDs of the player's list count (mutedFileIDs).
local MAX_MUTED = 200
local NONE = {}
-- The files this module muted. Edits and disable undo exactly these, so a
-- file muted by something else is never unmuted here.
local muted = {}
-- Mutes the files of wanted ({ [fileDataID] = true }) and unmutes the rest of
-- the ones muted here.
local function SyncMuted(wanted)
    for id in pairs(muted) do
        if not wanted[id] then
            UnmuteSoundFile(id)
            muted[id] = nil
        end
    end
    for id in pairs(wanted) do
        if not muted[id] then
            MuteSoundFile(id)
            muted[id] = true
        end
    end
end
local function Restore()
    for key in pairs(CVARS) do S.RestoreCVar("soundProfiles", key) end
    M.kind = nil
end
-- The activity whose volume profile applies now. Without "Apply volume
-- profiles" none does; unset (an older profile) counts as on.
local function Profile()
    local c = M.config
    if c.applyVolumes == false then return nil end
    local kind = S.InstanceKind()
    if PROFILES[kind] or (kind == "pvp" and c.pvpProfile) then return kind end
end
local Apply
local function FinishApply()
    Apply()
end
Apply = function(_, event)
    if not M.active then return end
    if NS.InCombat() then
        if event == "PLAYER_REGEN_ENABLED" and not NS.IsCombatLocked() and NS.CombatGate then
            NS.CombatGate.RunOrDefer("qol:sound-profiles", FinishApply)
        end
        return
    end
    if NS.CombatGate then NS.CombatGate.Cancel("qol:sound-profiles") end
    local fishing = S.instances.fishingComfort
    if fishing and fishing.audio then return end
    local kind = Profile()
    if not kind then
        Restore()
        return
    end
    if M.kind == kind then return end
    Restore()
    for key, suffix in pairs(CVARS) do M.context:CVar(key, M.config[kind .. suffix] / 100) end
    M.kind = kind
end
-- The profiles follow the activity, so their events are heard only while
-- they are applied; muting sound files needs none.
local function SyncEvents(self)
    local applied = self.config.applyVolumes ~= false
    for _, event in ipairs(EVENTS) do
        if applied then
            self.context:Event(event, Apply, IN_COMBAT)
        else
            self.context:RemoveEvent(event)
        end
    end
    -- The volumes are account-wide: a profile still applied at logout would be the next character's "before" value.
    if applied then
        self.context:Event("PLAYER_LOGOUT", Restore, IN_COMBAT)
    else
        self.context:RemoveEvent("PLAYER_LOGOUT")
    end
end
function M:Enable()
    self:Refresh()
end
function M:Refresh()
    SyncEvents(self)
    Restore()
    Apply()
    local wanted = S.QoLParseIDs(self.config.mutedFileIDs, MAX_MUTED)
    for i = 1, 3 do
        local key = "muteGroup" .. i
        if self.config[key] then
            local ids = S.QoLParseIDs(self.config[key .. "IDs"], MAX_MUTED)
            for id in pairs(ids) do wanted[id] = true end
        end
    end
    SyncMuted(wanted)
end
function M:Disable()
    if NS.CombatGate then NS.CombatGate.Cancel("qol:sound-profiles") end
    Restore()
    SyncMuted(NONE)
end
function S.SuspendSoundProfile()
    if M.kind then Restore() end
end
S.RefreshSoundProfile = Apply
S.Install("soundProfiles", M)
