local _, P = ...
local D, S, NS = P.DamageMeter, P.Suite, P.NS
local M = D.M

function D.AutoCurrent(win)
    local value = M.config[D.KEYS[win.index].AutoCurrent]
    if value == 2 then return true end
    if value == 3 then return false end
    return M.config.autoCurrent
end

-- Disable forgets the type, but a retained historical ID still has a return rule.
local function ExpiresOnPull(win)
    if win.sessionID then return D.AutoCurrent(win) end
    return win.damageTarget ~= nil
end

function D.HasExpiringSelection()
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win and ExpiresOnPull(win) then return true end
    end
    return false
end

-- Encounter start releases counted pins only. A pull also expires filters and
-- ends retained wipes. The controller batches visible changes with combat picks.
function D.ClearPins(started)
    local count, watch = M.config.windowCount, false
    for i = 1, started and D.MAX or count do
        local win = D.windows[i]
        if win then
            if i > count and win.overlay == "wipe" then
                win.overlay = nil
                D.ShowMeter(win, win.cfgType, true, true)
            end
            if (win.sessionID or started and win.damageTarget) and ExpiresOnPull(win) then
                if win.sessionID then
                    D.ApplySession(win, D.SESSION.CURRENT, nil, nil, true)
                    win.offset, win.timerSecond, win.dirty = 0, false, true
                else
                    D.ClearTarget(win)
                end
                if win.shown then
                    if not win.faded then watch = true end
                    D.CloseBreakdown(win, true)
                    D.UpdateTitle(win)
                else
                    win.titleText = nil
                end
            end
        end
    end
    if watch and not started then
        D.SyncWatch()
        if M.inCombat then D.SyncClock() end
    end
    return watch
end

local function ChangeSession(win, value, sessionID, duration, writes)
    D.ApplySession(win, value, sessionID, duration, true)
    D.CloseBreakdown(win, true)
    win.offset, win.timerSecond, win.dirty = 0, false, true
    if win.shown then D.UpdateTitle(win) else win.titleText = nil end
    writes[D.KEYS[win.index].Session] = value
end

local function CommitSelection(writes)
    local typed, sessions = false, false
    for i = 1, M.config.windowCount do
        local keys = D.KEYS[i]
        typed = typed or writes[keys.Type] ~= nil
        sessions = sessions or writes[keys.Session] ~= nil
    end
    if (typed or sessions) and M.anyShown then D.SyncWatch() end
    if D.PersistMany(writes) then return end
    -- A session-only Mythic+ swap may have removed the last pending return.
    if typed or sessions and M.expireOnly then D.UpdateEvents() end
    if sessions and M.inCombat then D.SyncClock() end
    -- Pins and combat picks change no saved style. Refresh only the headers
    -- whose meter type changed, then paint all selected windows in one pass.
    for i = 1, M.config.windowCount do
        if writes[D.KEYS[i].Type] ~= nil then D.StyleHeader(D.windows[i]) end
    end
    D.PaintDirty()
end

function D.SelectSession(win, value, sessionID, duration)
    local writes = {}
    local sync = win.meterType ~= D.THREAT and M.config[D.KEYS[win.index].SyncSession]
    for i = 1, M.config.windowCount do
        local other = D.windows[i]
        if other and (other == win or (sync and M.config[D.KEYS[i].SyncSession] and other.meterType ~= D.THREAT)) then
            ChangeSession(other, value, sessionID, duration, writes)
        end
    end
    CommitSelection(writes)
end

function D.MythicStart()
    if NS.Client.isForever then return end
    if M.config.mythicReset then C_DamageMeter.ResetAllCombatSessions() end
    local writes = {}
    for i = 1, M.config.windowCount do
        local win, keys = D.windows[i], D.KEYS[i]
        if win then
            local meter = M.config[keys.MythicType]
            if meter > 1 then D.SetWindowType(win, meter - 2, writes) end
            if M.config[keys.MythicSwap] and win.meterType ~= D.THREAT then
                ChangeSession(win, D.SESSION.CURRENT, nil, nil, writes)
            end
        end
    end
    CommitSelection(writes)
end

function D.MythicEnd()
    if NS.Client.isForever then return end
    local writes = {}
    for i = 1, M.config.windowCount do
        local win = D.windows[i]
        if win and not win.sessionID and M.config[D.KEYS[i].MythicSwap] and win.meterType ~= D.THREAT then
            ChangeSession(win, D.SESSION.OVERALL, nil, nil, writes)
        end
    end
    CommitSelection(writes)
end

-- Meter per role: each window picks a meter (or Keep) for tank, healer and
-- damage dealer. The pick applies at the first world entry of a session and
-- when a specialization change brings another role. Mythic+ precedence: a
-- window with a Mythic+ meter (MythicType) belongs to that choice from the
-- key's start to its end, so a role pick skips it while a key runs (a login
-- in a running key). The key's start (D.MythicStart) applies after any role
-- pick and wins. A Mythic+ choice of Keep leaves the window to its role.
-- WoW Forever has no Mythic+ choices, so its roles always apply.
local ROLE_KEYS = { TANK = "RoleTank", HEALER = "RoleHealer", DAMAGER = "RoleDamager" }

-- WoW Forever has one specialization per class, a damage dealer: the talent build names the role there.
local BUILD_ROLES = { protWarrior = "RoleTank", protPaladin = "RoleTank", guardian = "RoleTank",
    holyPaladin = "RoleHealer", discipline = "RoleHealer", holyPriest = "RoleHealer", restoShaman = "RoleHealer", restoDruid = "RoleHealer" }

-- The setting suffix of the current specialization's role, or nil. event: the running combat event, if any.
local function PlayerRole(event)
    if NS.Client.isForever then
        local build = NS.Client.ForeverBuild(event)
        return build and (BUILD_ROLES[build] or "RoleDamager")
    end
    local index = C_SpecializationInfo.GetSpecialization()
    if not S.Finite(index) or index < 1 then return nil end
    local role = select(5, C_SpecializationInfo.GetSpecializationInfo(index))
    return S.Public(role) and ROLE_KEYS[role] or nil
end

local function KeyOwnsWindow(keys)
    return not NS.Client.isForever and M.config[keys.MythicType] > 1 and C_ChallengeMode.IsChallengeModeActive() == true
end

-- When the login role arrives late, only windows picked by hand in the meantime keep their meter.
function D.ApplyRoleMeters(role)
    role = role or PlayerRole()
    if not role then
        M.role, M.loginPicks = false, {}
        return
    end
    local keep = M.loginPicks
    M.role, M.loginPicks = role, nil
    local writes = {}
    for i = 1, M.config.windowCount do
        local win, keys = D.windows[i], D.KEYS[i]
        local meter = M.config[keys[role]]
        if meter > 1 and not (keep and keep[win]) and not KeyOwnsWindow(keys) then
            if win then D.SetWindowType(win, meter - 2, writes) else writes[keys.Type] = meter - 1 end
        end
    end
    if next(writes) then CommitSelection(writes) end
end

-- A start outside the login (reload, switched on again) keeps the meters and
-- only notes the role to compare with.
function D.NoteRole()
    M.role = PlayerRole() or false
end

-- PLAYER_SPECIALIZATION_CHANGED: a change inside one role keeps a meter the
-- player picked by hand. A role the client does not name says nothing.
function D.RoleChanged(_, event)
    local role = PlayerRole(event)
    if not role then return end
    if M.role == false and not M.loginPicks then
        M.role = role
    elseif role ~= M.role then
        D.ApplyRoleMeters(role)
    end
end

function D.WantsRoleMeters()
    for i = 1, M.config.windowCount do
        local keys = D.KEYS[i]
        if M.config[keys.RoleTank] > 1 or M.config[keys.RoleHealer] > 1 or M.config[keys.RoleDamager] > 1 then
            return true
        end
    end
    return false
end

function D.WantsMythicEvents()
    if NS.Client.isForever then return false end
    if M.config.mythicReset then return true end
    for i = 1, M.config.windowCount do
        local keys = D.KEYS[i]
        if M.config[keys.MythicSwap] or M.config[keys.MythicType] > 1 then return true end
    end
    return false
end

-- Combat and wipe overlays: a window's CombatType shows from combat start to
-- combat end, its WipeType from a failed boss attempt to the next combat
-- start. win.overlay names the one shown; the saved pick (win.cfgType) stays
-- and returns when it ends. A pick by hand ends it (Menus.lua D.SetWindowType).
-- Returns whether the shown meter changed.
local function Overlay(win, kind, pick)
    local meter = pick > 1 and pick - 2 or win.overlay and win.cfgType
    local restoreWipe = pick <= 1 and win.overlay == "wipe"
    win.overlay = pick > 1 and kind or nil
    if pick > 1 then M.overlaid = true end
    if not meter or not D.ShowMeter(win, meter, true, restoreWipe) then return false end
    if win.styleGen == M.styleGen then D.StyleHeader(win) end
    return true
end

-- One watch and event sync after a wipe or the end of combat.
local function CommitOverlays(changed)
    if changed then
        D.SyncWatch()
        D.UpdateEvents()
    end
end

-- A wipe overlay ends on the next pull, restoring the saved meter unless combat has its own pick.
function D.PullMeter(win)
    local pick = M.config[D.KEYS[win.index].CombatType]
    return pick > 1 and pick - 2 or win.cfgType
end

-- started: combat began (each window takes its combat pick, or ends a wipe
-- overlay); else it ended and only the combat overlays end. The controller
-- calls it only while M.overlays is set.
function D.CombatMeters(started)
    local changed, left = false, false
    for i = 1, M.config.windowCount do
        local win = D.windows[i]
        if win and (started or win.overlay == "combat") then
            changed = Overlay(win, "combat", started and M.config[D.KEYS[i].CombatType] or 1) or changed
        end
        left = left or win ~= nil and win.overlay ~= nil
    end
    M.overlaid = left
    if started then return changed end -- CombatStart syncs watches, then evaluates visibility and events.
    CommitOverlays(changed)
end

-- ENCOUNTER_END's success is 0 for a wipe. Called only while M.overlays is set.
function D.EncounterEnded(success)
    if not S.Public(success) or success ~= 0 then return end
    local changed = false
    for i = 1, M.config.windowCount do
        local win, pick = D.windows[i], M.config[D.KEYS[i].WipeType]
        if win and pick > 1 then changed = Overlay(win, "wipe", pick) or changed end
    end
    CommitOverlays(changed)
end

-- Run by D.UpdateEvents, without window reads. M.overlays: a window that can
-- show (possible) has a combat or wipe pick, or a window may still show an
-- overlay that must end (M.overlaid, kept by Overlay and D.CombatMeters).
-- The picks are read once per settings refresh (a new M.styleGen).
function D.Overlays(possible)
    if M.overlayGen ~= M.styleGen then
        local c, picks = M.config, false
        for i = 1, c.windowCount do
            local keys = D.KEYS[i]
            if c[keys.CombatType] > 1 or c[keys.WipeType] > 1 then
                picks = true
                break
            end
        end
        M.overlayGen, M.overlayPicks = M.styleGen, picks
    end
    M.overlays = possible and M.overlayPicks or M.overlaid == true
    return M.overlays
end

-- Reset on entering another instance (instanceReset). The instance last
-- entered stays through the open world, so a corpse run back in keeps the
-- data; the first entry after a login or reload only notes it. Its difficulty
-- is no part of that: a keystone start changes it inside the running instance.
function D.NoteInstance()
    local inside = IsInInstance()
    if not S.Public(inside) or not inside then return false end
    local instance = select(8, GetInstanceInfo())
    if not S.Finite(instance) then return false end
    -- A reload empties M. The character's data keeps the note for the rest of the login (Startup.lua counts logins).
    local saved = S.CharacterData("damageMeter")
    local login = saved and NS.RootDB.xpSessionGeneration
    local last = M.instanceID or saved and saved.login == login and saved.instanceID
    M.instanceID = instance
    if saved then saved.instanceID, saved.login = instance, login end
    return instance ~= last
end

function D.EnteredWorld(event, isInitialLogin, isReloadingUi)
    if event ~= "PLAYER_ENTERING_WORLD" or not D.NoteInstance() or not M.config.instanceReset then return end
    if S.Public(isInitialLogin) and isInitialLogin or S.Public(isReloadingUi) and isReloadingUi then return end
    C_DamageMeter.ResetAllCombatSessions()
end
