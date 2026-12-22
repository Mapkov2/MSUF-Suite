local _, P = ...
local S = P.Suite
local Finite, Public, Text = S.Finite, S.Public, S.PublicText

-- The one store of the character's raid encounter records, kept by the
-- objective tracker's raid view (Raid.lua):
-- CharacterData("objectives").raidRecords[encounterID .. ":" .. difficultyID]
-- = { fastest, kills, best, bestPhases }. Keep per-mod phase progress
-- separate from the best health result across all attempts.
local R = {}
S.RaidRecords = R

-- A phase from a different boss mod is not comparable. Legacy selections
-- without a source retain their previous display until the next attempt.
function R.BestPhase(record, source)
    local phases = record and record.bestPhases
    if not phases or source == "health" then return end
    if source then return phases[source] end
    return phases.DBM or phases.BigWigs
end

-- A second report of the same kill within this many seconds is that kill
-- again.
local SAME_RESULT = 5
local lastKey, lastAt, lastBest, lastNewBest, lastKills, lastTimed

-- A delayed state change or a duplicate end must not erase the finished pull.
function R.Recent(view, instance, difficulty)
    return view.lastEnd and instance == view.instanceID and difficulty == view.difficultyID
        and GetTime() - view.lastEnd < SAME_RESULT
end

-- The retired run summary once kept its own { best, kills } per encounter in
-- its character data. Its best was the fastest kill, now record.fastest. The old
-- records move once and are dropped, so nothing is counted twice.
local function AdoptSummaryRecords(records)
    local legacy = S.CharacterData("runSummary")
    local old = legacy and legacy.raidRecords
    if type(old) ~= "table" then return end
    for key, entry in pairs(old) do
        if type(entry) == "table" then
            local record = type(records[key]) == "table" and records[key] or {}
            records[key] = record
            if Finite(entry.best) and (not Finite(record.fastest) or entry.best < record.fastest) then
                record.fastest = entry.best
            end
            if Finite(entry.kills) and not (Finite(record.kills) and record.kills >= entry.kills) then
                record.kills = entry.kills
            end
        end
    end
    legacy.raidRecords = nil
end

-- The records and the character's data table, or nil while the character is
-- unknown.
function R.Store()
    local data = S.CharacterData("objectives")
    if not data then return nil end
    if type(data.raidRecords) ~= "table" then data.raidRecords = {} end
    AdoptSummaryRecords(data.raidRecords)
    return data.raidRecords, data
end

local function BetterProgress(candidate, previous)
    return candidate and (not previous or candidate.defeated > previous.defeated
        or candidate.defeated == previous.defeated and candidate.remaining < previous.remaining)
end

local function BetterPhase(candidate, previous)
    return not previous or candidate.step > previous.step
        or candidate.step == previous.step and candidate.remaining
            and (not previous.remaining or (candidate.defeated or 0) > (previous.defeated or 0)
                or (candidate.defeated or 0) == (previous.defeated or 0) and candidate.remaining < previous.remaining)
end

local function MergeRecord(record, pending)
    if Finite(pending.fastest) and (not Finite(record.fastest) or pending.fastest < record.fastest) then
        record.fastest = pending.fastest
    end
    if Finite(pending.kills) then record.kills = (Finite(record.kills) and record.kills or 0) + pending.kills end
    if BetterProgress(pending.best, record.best) then record.best = pending.best end
    if pending.bestPhases then
        record.bestPhases = record.bestPhases or {}
        for source, phase in pairs(pending.bestPhases) do
            if BetterPhase(phase, record.bestPhases[source]) then record.bestPhases[source] = phase end
        end
    end
end

function R.Bind(view)
    local records, data = R.Store()
    if not data then
        view.records = view.records or {}
        return view.recordOwner, false
    end
    -- Identity can become readable after the result. Merge pending bests once,
    -- preserving stronger saved results and any already durable binding.
    if view.records and not view.recordOwner and view.records ~= records then
        for key, record in pairs(view.records) do
            if records[key] then MergeRecord(records[key], record)
            else records[key] = record end
        end
        if view.pendingEncounter then data.raidLastEncounter = view.pendingEncounter end
    end
    local changed = view.recordOwner ~= data
    view.records, view.recordOwner, view.pendingEncounter = records, data, nil
    return data, changed
end

-- A later boss at 70% beats an earlier boss at 1%. EncounterUnitStatus is
-- evaluated only after a wipe, when Blizzard supplies every engaged unit.
function R.Progress(status, live)
    if not Public(status) or type(status) ~= "table" then return nil end
    local defeated, remaining, boss, total = 0, nil, nil, 0
    local activeNames, activeRemaining, activeBoss = {}, nil, nil
    for i = 1, 10 do
        local active = live[i]
        if active and active.name then activeNames[active.name] = true end
    end
    for i = 1, math.min(#status, 20) do
        local unit = status[i]
        if Public(unit) and type(unit) == "table" then
            -- Encounter-end health is fractional; records and text use 0..100.
            local fraction = unit.remainingHealthPercent
            if Finite(fraction) and fraction >= 0 and fraction <= 1 then
                local percent = fraction * 100
                total = total + 1
                if percent == 0 then
                    defeated = defeated + 1
                else
                    local name = Text(unit.creatureName)
                    if not remaining or percent > remaining then remaining, boss = percent, name end
                    if name and activeNames[name] and (not activeRemaining or percent > activeRemaining) then
                        activeRemaining, activeBoss = percent, name
                    end
                end
            end
        end
    end
    if activeRemaining then remaining, boss = activeRemaining, activeBoss end
    if total == 0 or not remaining then return nil end
    return { defeated = defeated, remaining = remaining, boss = boss, total = total }
end

function R.Wipe(record, progress, source, stage, step)
    if BetterProgress(progress, record.best) then record.best = progress end
    if not stage or not step or not source then return end
    record.bestPhases = record.bestPhases or {}
    local phase = { stage = stage, step = step, remaining = progress and progress.remaining,
        defeated = progress and progress.defeated, boss = progress and progress.boss }
    if BetterPhase(phase, record.bestPhases[source]) then record.bestPhases[source] = phase end
end

-- Counts one kill of an encounter in records (nil while the character is
-- unknown: the figures then describe this kill alone) and keeps the fastest
-- time. Returns the fastest time, whether this kill set it and the kill count.
function R.Kill(records, key, elapsed)
    local now = GetTime()
    local timed = Finite(elapsed)
    local duplicate = key == lastKey and now - lastAt < SAME_RESULT
    -- A timed report of the same kill replaces an untimed one.
    if duplicate and (lastTimed or not timed) then return lastBest, lastNewBest, lastKills end
    local record = records and records[key]
    if records and type(record) ~= "table" then
        record = {}
        records[key] = record
    end
    local best = record and record.fastest
    local newBest = timed and (not Finite(best) or elapsed < best) or false
    if newBest then best = elapsed end
    local kills = duplicate and lastKills or (record and Finite(record.kills) and record.kills or 0) + 1
    if record then record.fastest, record.kills = best, kills end
    lastKey, lastAt, lastBest, lastNewBest, lastKills, lastTimed = key, duplicate and lastAt or now, best, newBest, kills, timed
    return best, newBest, kills
end
