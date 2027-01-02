local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Sounds and speech. A ready cooldown also pulses in the screen center when
-- its bar asks for it (ReadyPulse.lua). Ready alerts for cooldowns play from
-- Lua with a 1 s throttle per entry; aura gain and loss sounds from files
-- are registered with C_UnitAuras.AddAuraSound, so Blizzard plays them
-- without any Lua per aura event. Known Blizzard CDM kits resolve to their
-- sound files; only unknown kits need the aura-button sensor
-- (AuraButtons.lua) through PlayAura.
-- Nothing plays while muted or during the short silence after a loading
-- screen (C.state.soundQuietUntil, set by the controller).
local Alerts = { pending = false }
C.Alerts = Alerts
local Pulse, views = C.Pulse, C.views

local GetTime = GetTime
local pairs, type, tonumber = pairs, type, tonumber
local wipe = C.wipe
local Public = S.Public
local EMPTY = C.EMPTY
local KIND = C.Const.KIND
local FAMILY = C.Const.FAMILY
local THROTTLE = 1
-- Container switches (ours, or an ancestor such as the UI being hidden for
-- a cinematic) show and hide aura buttons: their sensors keep quiet this
-- long after one.
local HUSH = .3
local TRIGGER = Enum.UnitAuraSoundTrigger
local ADDED, REMOVED = TRIGGER.Added, TRIGGER.Removed

local kinds, args = {}, {}                   -- parsed sound values, once per distinct value
local last = setmetatable({}, { __mode = "k" }) -- entry -> time of its last ready alert
local gained, lost = {}, {}                  -- entry key -> time of its last kit gain / loss sound
-- Kit edges wait one frame (FlushAura): entry key -> frame time of the
-- edge, and the hush gate of the container that heard it.
local gainAt, lossAt, gainGate, lossGate = {}, {}, {}, {}
local anyGate = {}                         -- hush gate for callers without their own
local flushArmed = false
local have = {}                            -- registration key -> {id, refs}
local want = {}                            -- scratch: registration key -> refs
local regs = {}                            -- registration key -> what to register
local failed = {}                          -- registration key -> true: its value resolves to no file
local info = {}                            -- reused UnitAuraSoundInfo
local kitParams = {}                       -- reused Blizzard cooldown alert params
local armed = false

-- Blizzard Cooldown Viewer kits by their sound files (core: Catalog/CooldownManagerData.lua).
local kitFiles = NS.CDM.SoundKitFiles

------------------------------------------------------------------ sound values
-- "lsm:<name>", "kit:<soundKitID>", "file:<fileID>"; anything else is silent.
local function Parse(value)
    local kind = kinds[value]
    if kind ~= nil then return kind, args[value] end
    kind = false
    if type(value) == "string" then
        local prefix, rest = value:match("^(%l+):(.+)$")
        if prefix == "lsm" then
            kind, args[value] = "lsm", rest
        elseif prefix == "kit" or prefix == "file" then
            local id = tonumber(rest)
            if id and id > 0 and id % 1 == 0 then kind, args[value] = prefix, id end
        end
    end
    kinds[value] = kind
    return kind, args[value]
end

-- LibSharedMedia path or file ID; LSM maps its "None" entry to 1.
local function Media(name)
    local media = NS.SharedMedia()
    local path = media and media:Fetch("sound", name, true)
    if type(path) == "string" and path ~= "" then return path end
    if type(path) == "number" and path > 1 then return path end
end

local function Channel()
    local channel = C.state.soundChannel
    return (channel == "SFX" or channel == "Dialog") and channel or "Master"
end

-- PlaySoundFile is not in Blizzard's UI source mirror, so its presence on
-- both clients is not verified there: it keeps its probe.
local function Emit(value)
    local kind, arg = Parse(value)
    if not kind then return false end
    local channel = Channel()
    if kind == "kit" then
        local file = kitFiles[arg]
        if file and type(PlaySoundFile) == "function" and PlaySoundFile(file, channel) == true then return true end
        kitParams.soundKitID, kitParams.uiSoundSubType = arg, channel
        return C_Sound.PlaySoundWithOptions(kitParams) == true
    end
    if kind == "lsm" then
        arg = Media(arg)
        if not arg then return false end
    end
    return type(PlaySoundFile) == "function" and PlaySoundFile(arg, channel) == true
end

-- Blizzard's text-to-speech with the player's chosen voice, rate and volume.
local function Speak(text)
    if not Public(text) or type(text) ~= "string" or text == "" then return false end
    local tts = C_TTSSettings
    local id = tts.GetVoiceOptionID(Enum.TtsVoiceType.Standard) or 0
    local rate, volume = tts.GetSpeechRate() or 0, tts.GetSpeechVolume() or 100
    C_VoiceChat.SpeakText(id, text, rate, volume, true)
    return true
end
Alerts.Speak = Speak

-- Options preview: force plays even while muted or in the quiet window.
function Alerts.Play(value, force)
    if type(value) ~= "string" or value == "" then return false end
    if not force then
        local state = C.state
        if state.muteSounds or GetTime() < (state.soundQuietUntil or 0) then return false end
    end
    return Emit(value)
end

-- A cooldown became ready (called by the time layer on the edge). Aura
-- entries sound through their native registrations instead; a totem slot
-- that empties is no cooldown coming back (no pulse, sound or speech).
function Alerts.Ready(entry, resourcesOnly)
    if not entry or entry.family == FAMILY.AURA or entry.src == "t" then return end
    local view = views[entry.slot]
    -- Charge returns have their own visual edges. Recovering energy can
    -- enable a sound, but is never a second cooldown completion.
    if view and view.readyVisual and not resourcesOnly and not (entry.icon and entry.icon.pulseSpell) then
        if entry.icon and entry.icon.customFlash then Pulse.Flash(entry.icon, view) end
        if view.readyPulse then Pulse.Ready(entry) end
    end
    local ov = entry.ov
    if not ov then return end
    local sound, tts = ov.sound, ov.tts
    if sound == "" then sound = nil end
    if not sound and tts ~= true then return end
    if entry.resourceMode and not entry.resourcesAvailable then return end
    local state = C.state
    if state.muteSounds then return end
    local now = GetTime()
    if now < (state.soundQuietUntil or 0) then return end
    local prev = last[entry]
    if prev and now - prev < THROTTLE then return end
    last[entry] = now
    if sound then Emit(sound) end
    if tts == true then
        local phrase = ov.ttsText
        Speak(phrase and phrase ~= "" and phrase or entry.name)
    end
end

-- "Sound when used" (the cooldown started) and "Sound when a charge
-- returns" (a running recharge ran out): the time layer calls these on its
-- edges, only for entries with that sound. Mute, the quiet window and a
-- 1 s gap per entry and sound keep repeats from piling up.
local usedAt = setmetatable({}, { __mode = "k" })   -- entry -> time of its last "used" sound
local chargeAt = setmetatable({}, { __mode = "k" }) -- entry -> time of its last charge sound
local function EdgeSound(entry, value, seen)
    if type(value) ~= "string" or value == "" or entry.family == FAMILY.AURA then return false end
    local state = C.state
    if state.muteSounds then return false end
    local now = GetTime()
    if now < (state.soundQuietUntil or 0) then return false end
    local prev = seen[entry]
    if prev and now - prev < THROTTLE then return false end
    seen[entry] = now
    return Emit(value)
end
-- One cast can start the cooldown of other spells too (a Shaman's shocks):
-- their icons follow it without the "used" sound. Two casts of one frame both
-- run before the first event arrives, so a sound kept back here still plays
-- when the entry's own event comes in that frame. Alerts.kept: its time.
local keptAt = setmetatable({}, { __mode = "k" })   -- entry -> frame time of the "used" sound kept back
local following = false                             -- event stamp of the entries that follow
function Alerts.Follow(refresh, reads, list, mark)
    following = mark
    S.Dispatch(refresh, reads, list, mark)
    following = false
end
function Alerts.Used(entry)
    if entry.cdStamp ~= following then return EdgeSound(entry, entry.ov.usedSound, usedAt) end
    local now = GetTime()
    keptAt[entry], Alerts.kept = now, now
    return false
end
local function PlayKept(list, now)
    for i = 1, #list do
        local entry = list[i]
        if keptAt[entry] == now then EdgeSound(entry, entry.ov.usedSound, usedAt) end
    end
end
function Alerts.Own(spells, bases)
    local now = GetTime()
    if Alerts.kept ~= now then
        Alerts.kept = nil
        return
    end
    PlayKept(spells or EMPTY, now)
    PlayKept(bases or EMPTY, now)
end
function Alerts.Charge(entry) return EdgeSound(entry, entry.ov.chargeSound, chargeAt) end

-- Unlike a cooldown, each glow and replacement has an explicit end. A new
-- edge can sound immediately. If both events announce the same change in
-- one frame, play an identical selection just once.
local lastBase, lastValue, lastTime, lastKind
local function SpellSound(base, value, kind)
    if not value or value == "" or C.state.preview then return false end
    local now = GetTime()
    if lastTime == now and lastBase == base and lastValue == value and lastKind ~= kind then return true end
    if not Alerts.Play(value) then return false end
    lastBase, lastValue, lastTime, lastKind = base, value, now, kind
    return true
end
function Alerts.Proc(entry)
    return C.Index.SpellEntry(entry) and SpellSound(entry.base, entry.ov.procSound, "proc")
end

-- One observed ID per base across bars. Keep this independent of the
-- catalog: an icon update can arrive before the viewer event, or alone.
function Alerts.Override(base, id)
    if not Public(base) or not Public(id) then return end
    local observed = C.Index.overrideSounds
    local previous = observed[base]
    if not previous then return end
    if id == nil or id == 0 then id = base end
    if type(id) ~= "number" or id < 1 or previous == id then return end
    observed[base] = id
    if id == base or C.Ranks.on and C.Ranks.Canon(id) == C.Ranks.Canon(base) then return end
    local list = C.Index.byBase[base]
    for i = 1, #list do
        local entry = list[i]
        local ov = entry.ov
        if ov and ov.overrideSound and C.Index.SpellEntry(entry) then
            local filter = ov.overrideSoundSpell
            if (not filter or filter == 0 or filter == id) and SpellSound(base, ov.overrideSound, "override") then return end
        end
    end
end
function Alerts.OverrideIcon(base)
    if not Public(base) then return end
    local observed = C.Index.overrideSounds
    if base == nil then
        for spell in pairs(observed) do Alerts.Override(spell, C_Spell.GetOverrideSpell(spell)) end
    elseif observed[base] then
        Alerts.Override(base, C_Spell.GetOverrideSpell(base))
    end
end

------------------------------------------------------------------ aura kit sounds
-- "kit:<soundKitID>" values: aura entries play these from a sensor.
local function IsKit(value)
    if type(value) ~= "string" then return false end
    local kind, id = Parse(value)
    return kind == "kit" and kitFiles[id] == nil
end
Alerts.IsKit = IsKit
local function SensorSound(entry, value)
    return IsKit(value) or entry.unit == "group" and type(value) == "string" and value ~= ""
end
function Alerts.AuraSensor(entry)
    local ov = entry.ov or EMPTY
    return SensorSound(entry, ov.sound) or SensorSound(entry, ov.lossSound)
end

-- A container was switched (retarget, pause, rebuild, bar or UI shown or
-- hidden): its buttons shown or hidden now are no aura gains or losses.
-- gate: the container's record (fields hushFrom, hushUntil), so a retarget
-- never silences the player's buffs. Overlapping hushes merge into one
-- window; GetTime() is the frame's time, so a hush later in the same frame
-- still covers an edge heard before it.
local function Hush(gate)
    gate = gate or anyGate
    local now = GetTime()
    local till = gate.hushUntil
    if not till or now > till then gate.hushFrom = now end
    gate.hushUntil = now + HUSH
end
Alerts.Hush = Hush
local function Hushed(gate, at)
    local from = gate and gate.hushFrom
    return from ~= nil and at >= from and at < gate.hushUntil
end

-- One kit edge after its frame: mute, the quiet window after a loading
-- screen, the container's hush and a 1 s throttle per entry and direction.
local function Settle(key, at, loss, gate)
    local entry = C.entries[key]
    if not entry or entry.family == FAMILY.COOLDOWN then return end
    if at < (C.state.soundQuietUntil or 0) or Hushed(gate, at) or Hushed(anyGate, at) then return end
    local view = C.views[entry.slot]
    if not loss and view and view.auraReady and not C.state.preview then Pulse.Aura(entry, view) end
    local ov = entry and entry.ov
    if not ov or ov == EMPTY or C.state.muteSounds then return end
    local value
    if loss then
        value = ov.lossSound
    else
        value = ov.sound
    end
    if not SensorSound(entry, value) then return end
    local now = GetTime()
    local seen = loss and lost or gained
    local prev = seen[key]
    if prev and now - prev < THROTTLE then return end
    seen[key] = now
    Emit(value)
end

-- Next frame: an entry heard both hiding and showing is a button reset (a
-- full aura rebuild releases and re-acquires every button in one pass, and
-- a new aura instance swaps buttons), not a change: both edges drop.
local function FlushAura()
    flushArmed = false
    for key, at in pairs(gainAt) do
        gainAt[key] = nil
        local gate = gainGate[key]
        gainGate[key] = nil
        if lossAt[key] then
            lossAt[key], lossGate[key] = nil, nil
        else
            Settle(key, at, false, gate)
        end
    end
    for key, at in pairs(lossAt) do
        lossAt[key] = nil
        local gate = lossGate[key]
        lossGate[key] = nil
        Settle(key, at, true, gate)
    end
end

-- A sensor saw an aura entry's button show ("gain") or hide ("loss"). Only
-- entries with visuals or a kit listen (files are native registrations); the
-- edge is decided one frame later (FlushAura). No aura data is read: the
-- sensor only knows it showed. Returns whether the edge was taken.
function Alerts.PlayAura(key, which, gate)
    local entry = type(key) == "string" and C.entries[key]
    if not entry or entry.family == FAMILY.COOLDOWN then return false end
    local state = C.state
    local view = C.views[entry.slot]
    if not (view and view.auraReady and not state.preview) and (state.muteSounds or not Alerts.AuraSensor(entry)) then return false end
    local now = GetTime()
    if now < (state.soundQuietUntil or 0) then return false end
    if which == "loss" then
        lossAt[key], lossGate[key] = now, gate
    else
        gainAt[key], gainGate[key] = now, gate
    end
    if flushArmed then return true end
    flushArmed = true
    C_Timer.After(0, FlushAura)
    return true
end

------------------------------------------------------------------ aura sounds
-- Registrations are counted per (unit, spell, trigger, channel, sound):
-- entries sharing one keep a single native registration.
local function Wanted(set, unit, trigger, channel, value)
    for spell in pairs(set) do
        local key = unit .. "\031" .. spell .. "\031" .. trigger .. "\031" .. channel .. "\031" .. value
        want[key] = (want[key] or 0) + 1
        if not regs[key] then regs[key] = { unit = unit, spell = spell, trigger = trigger, channel = channel, value = value } end
    end
end
local function Want(entry, trigger, value, channel)
    if entry.unit == "group" or type(value) ~= "string" or value == "" then return end
    -- Group buffs use caster-filtered button sensors for every sound kind.
    -- The shipped CDM kits resolve to files. Unknown kits still play from
    -- the aura button's sensor instead (PlayAura).
    local kind, id = Parse(value)
    if kind ~= "lsm" and kind ~= "file" and not (kind == "kit" and kitFiles[id]) then return end
    local auras = C.Auras
    local set = auras.Ids(entry)
    if not set then return end
    local unit = auras.UnitOf(entry)
    if unit ~= "both" then return Wanted(set, unit, trigger, channel, value) end
    -- Blizzard entries watch the player and the target ("both" is no unit
    -- token). A native sound cannot check the caster or the target's
    -- disposition, so a self aura keeps to the player: a target
    -- registration would sound it again for a friendly target or yourself.
    Wanted(set, "player", trigger, channel, value)
    if not entry.selfAura then Wanted(set, "target", trigger, channel, value) end
end
local function WantAll(entries, channel)
    for i = 1, #entries do
        local entry = entries[i]
        local ov = entry.ov
        if ov and ov ~= EMPTY and entry.src ~= "p" and entry.family ~= FAMILY.COOLDOWN then
            Want(entry, ADDED, ov.sound, channel)
            Want(entry, REMOVED, ov.lossSound, channel)
        end
    end
end

-- Returns the native id, or nil plus whether the value cannot resolve to a
-- file at all (a SharedMedia name nobody registered). Only a refusal by the
-- native call itself is worth retrying on every pending flush.
local function Register(add, reg)
    local kind, file = Parse(reg.value)
    if kind == "lsm" then file = Media(file) end
    if kind == "kit" then file = kitFiles[file] end
    if not file then return nil, true end
    info.unitToken, info.spellID, info.outputChannel = reg.unit, reg.spell, reg.channel
    if type(file) == "number" then
        info.soundFileID, info.soundFileName = file, nil
    else
        info.soundFileName, info.soundFileID = file, nil
    end
    local id = add(reg.trigger, info)
    if Public(id) and type(id) == "number" then return id end
end

local function QuietOver()
    armed = false
    if not Alerts.released then Alerts.SyncAuraSounds() end
end
local QUIET_WAKE = C.NewWake(QuietOver)
local function Arm(wait)
    if armed then return end
    armed = true
    C.Wake(QUIET_WAKE, wait + .05)
end

-- Cold: after resolve, spell choices, mute/channel changes and loading
-- screens. Out of combat only; in combat it waits for FlushPending. Values
-- that resolved to no file are tried again on the next cold sync, not on
-- every pending flush (keepFailed): they would hold `pending` forever.
function Alerts.SyncAuraSounds(keepFailed, combatStart)
    Alerts.released = false
    if not keepFailed then wipe(failed) end
    local add, remove = C_UnitAuras.AddAuraSound, C_UnitAuras.RemoveAuraSound
    if NS.IsCombatLocked() then
        Alerts.pending = true
        return
    end
    local restricted = C_Secrets.ShouldAurasBeSecret()
    if not Public(restricted) or restricted then
        Alerts.pending = true
        return
    end
    Alerts.pending = false
    wipe(want)
    local state = C.state
    -- Only native registrations can resume early, before combat blocks them.
    local wait = combatStart and 0 or (state.soundQuietUntil or 0) - GetTime()
    if not state.muteSounds and wait <= 0 then
        local channel = Channel()
        for _, plan in pairs(C.plans) do
            if plan.kind ~= KIND.COOLDOWN then
                WantAll(plan.entries, channel)
                -- A buff on another one's place (Resolve.Share) keeps its own sounds.
                WantAll(plan.guests or EMPTY, channel)
            end
        end
    end
    for key, reg in pairs(have) do
        if not want[key] then
            have[key] = nil
            remove(reg.id)
        end
    end
    for key, refs in pairs(want) do
        local reg = have[key]
        if reg then
            reg.refs = refs
        elseif not failed[key] then
            local id, unresolved = Register(add, regs[key])
            if id then
                have[key] = { id = id, refs = refs }
            elseif unresolved then
                failed[key] = true
            else
                Alerts.pending = true
            end
        end
    end
    for key in pairs(failed) do
        if not want[key] then failed[key] = nil end
    end
    if wait > 0 and not state.muteSounds then Arm(wait) end
end

function Alerts.CombatStart()
    if not armed or Alerts.released then return end
    Alerts.SyncAuraSounds(nil, true)
end

function Alerts.ReleaseAll()
    lastBase, lastValue, lastTime, lastKind = nil, nil, nil, nil
    Pulse.Release()
    local remove = C_UnitAuras.RemoveAuraSound
    for key, reg in pairs(have) do
        have[key] = nil
        remove(reg.id)
    end
    wipe(gained)
    wipe(lost)
    wipe(gainAt)
    wipe(lossAt)
    wipe(gainGate)
    wipe(lossGate)
    wipe(failed)
    Alerts.pending = false
    Alerts.released = true
end

-- Diagnostics and tests: live native registrations and their counts.
function Alerts.Registrations()
    local n = 0
    for _ in pairs(have) do n = n + 1 end
    return n, have
end


