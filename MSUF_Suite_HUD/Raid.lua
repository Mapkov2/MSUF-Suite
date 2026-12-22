local _, P = ...
local NS, S = P.NS, P.Suite
local IN_COMBAT = { inCombat = true }

-- Encounter records belong to the Suite objective HUD. Blizzard supplies the
-- engaged boss list at ENCOUNTER_END, including bosses from earlier phases.
-- Retail and WoW Forever both document every API the view reads (catalog
-- HUD.lua lists them), so it runs on both clients.
local H = {}
local Finite, Public, Text = S.Finite, S.Public, S.PublicText
-- The client's secret test (Platform.lua), called directly on boss health.
local IsSecret = NS.IsSecret
local Dispatch, Finish = S.Dispatch, NS.Finish
local Clock = S.ClockText
local RaidRecords = S.RaidRecords
local Tr = S.Text
local SEPARATOR = "  -  "
-- Translated once; the view repaints with every event of a pull.
local L = {
    lastPull = Tr("LAST PULL  %s"), boss = Tr("Boss %d"), active = Tr("ACTIVE BOSSES  %s"),
    hpUnavailable = Tr("HP unavailable"), defeated = Tr("%d defeated"), bestPull = Tr("BEST PULL  %s"),
    waiting = Tr("Waiting for raid encounter"), phase = Tr("PHASE  %s"), bestPhase = Tr("BEST PULL  PHASE %s"),
    fastest = Tr("FASTEST KILL  %s"), encounter = Tr("Raid encounter"), difficulty = Tr("Difficulty %d"),
    unavailable = Tr("RESULT UNAVAILABLE"), kill = Tr("KILL"), wipe = Tr("WIPE \194\183 %s", true),
}
-- 12.1 has five boss unit tokens (UnitTokenType Boss1-Boss5). Live health
-- listens to exactly these instead of every raid member's UNIT_HEALTH.
local BOSS_UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5" }
local BOSS_INDEX = {}
for index, unit in ipairs(BOSS_UNITS) do BOSS_INDEX[unit] = index end
-- Boss health changes with every damage tick. The boss row is redrawn at
-- most five times per second; the rest is redrawn by its events (and by the
-- one-second ticker where the client cannot write the pull clock itself).
local LIVE_PAINT_DELAY = .2
local ReadPending

local function SetText(widget, value)
    if widget.cachedText ~= value then
        widget:SetText(value)
        widget.cachedText = value
    end
end

local function Position(line, y)
    line:SetPoint("TOPLEFT", 4, -y)
    line:SetPoint("TOPRIGHT", -4, -y)
end

local function Line(parent, size, y)
    local line = S.CreateFontString(parent, nil, "OVERLAY")
    S.SetStyledFont(line, S.GlobalFontPath(), size, NS.HUDTextArgs())
    Position(line, y)
    line:SetJustifyH("LEFT")
    line:SetWordWrap(false)
    return line
end

-- Separately cache the public format and the slots that supply live secret args.
-- A slot is a boss row and the field of that row to show.
local secretArgs = {}
local function SecretSlots(view)
    local slots, fields = view.secretSlots, view.secretFields
    if not view.secretSlotsDirty then return slots end
    local count = 0
    for i = 1, #BOSS_UNITS do
        local boss = view.live[i]
        if boss and boss.hidden then
            count = count + 1
            slots[count], fields[count] = i, "unitName"
        end
        if boss and boss.secret then
            count = count + 1
            slots[count], fields[count] = i, "secretPercent"
        end
    end
    for i = count + 1, #slots do slots[i] = nil end
    view.secretSlotsDirty = false
    return slots
end

local function BuildLiveText(view, secret)
    local parts = {}
    for i = 1, #BOSS_UNITS do
        local boss = view.live[i]
        if boss then
            local label = boss.hidden and "%s" or secret and boss.escapedLabel or boss.label
            if boss.secret then
                label = label .. " %.1f%%"
            elseif boss.percent then
                label = label .. string.format(secret and " %.1f%%%%" or " %.1f%%", boss.percent)
            end
            parts[#parts + 1] = label
        end
    end
    return L.active:format(#parts > 0 and table.concat(parts, " - ") or L.hpUnavailable)
end

local function PaintCurrent(view)
    if not view.pull then
        SetText(view.current, L.lastPull:format(view.lastResult or "--"))
        return
    end
    local slots = SecretSlots(view)
    local count = #slots
    if not view.liveText then view.liveText = BuildLiveText(view, count > 0) end
    if count == 0 then
        SetText(view.current, view.liveText)
        return
    end
    view.current.cachedText = nil
    local live, fields = view.live, view.secretFields
    if count == 1 then
        view.current:SetFormattedText(view.liveText, live[slots[1]][fields[1]])
        return
    end
    for i = 1, count do secretArgs[i] = live[slots[i]][fields[i]] end
    view.current:SetFormattedText(view.liveText, unpack(secretArgs, 1, count))
    for i = 1, count do secretArgs[i] = nil end
end

local function PaintLive(owner)
    local view = owner.raid
    if view.pull and owner.active and owner.raidActive then
        ReadPending(view)
        PaintCurrent(view)
    end
end

local function Create(owner)
    if owner.raid then return owner.raid end
    local panel = S.CreateFrame("Frame", nil, owner.content)
    panel:SetPoint("TOPLEFT", owner.content, "TOPLEFT", 0, 0)
    panel:SetPoint("TOPRIGHT", owner.content, "TOPRIGHT", 0, 0)
    panel:SetHeight(230)
    local view = { frame = panel, height = 230, live = {}, liveDirty = {}, secretSlots = {}, secretFields = {} }
    view.name = Line(panel, 16, 5)
    view.elapsed = Line(panel, 23, 34)
    view.phase = Line(panel, 13, 72)
    view.current = Line(panel, 13, 100)
    view.best = Line(panel, 13, 148)
    view.fastest = Line(panel, 13, 205)
    view.current:SetWordWrap(true)
    view.best:SetWordWrap(true)
    view.current:SetJustifyV("TOP")
    view.best:SetJustifyV("TOP")
    -- Health storms share one deferred redraw (a job of the owner's context).
    view.liveJob = owner.context:Coalesce(LIVE_PAINT_DELAY, PaintLive)
    panel:Hide()
    owner.raid = view
    return view
end

local function Record(view)
    local key = view.encounterID and (view.encounterID .. ":" .. view.difficultyID)
    return key and view.records and view.records[key] or nil
end

local function ProgressText(best)
    local boss = best.boss and (best.boss .. "  ") or ""
    local progress = best.defeated > 0 and (L.defeated:format(best.defeated) .. SEPARATOR) or ""
    return progress .. boss .. string.format("%.1f%%", best.remaining)
end

local function BestText(best)
    return L.bestPull:format(best and ProgressText(best) or "--")
end

local function Paint(owner)
    local view = owner.raid
    if not view then return end
    if view.pull then ReadPending(view) end
    local record = Record(view)
    SetText(view.name, view.encounterName or L.waiting)
    -- While the client writes the pull clock (StartClock) the line is its.
    if not view.clockRunning then
        SetText(view.elapsed, view.pull and Clock(GetTime() - view.pull.started)
            or view.lastTime and Clock(view.lastTime) or "--:--")
    end
    local bestPhase = RaidRecords.BestPhase(record, view.stageSource or view.bestSource)
    SetText(view.phase, L.phase:format(view.stage and (view.stage .. SEPARATOR .. view.stageSource) or "--"))
    PaintCurrent(view)
    if bestPhase then
        local best = L.bestPhase:format(bestPhase.stage)
        if bestPhase.defeated and bestPhase.defeated > 0 then
            best = best .. " - " .. L.defeated:format(bestPhase.defeated)
        end
        if bestPhase.remaining then
            best = best .. " - " .. (bestPhase.boss and (bestPhase.boss .. " ") or "")
                .. string.format("%.1f%%", bestPhase.remaining)
        end
        SetText(view.best, best)
    else
        SetText(view.best, BestText(record and record.best))
    end
    SetText(view.fastest, L.fastest:format(Clock(record and record.fastest)))
end

-- A fitted tracker can be just 220 units tall including the heading.
-- Reserve two lines per result without measuring live boss health text.
local function FitRecords(view, c, header)
    local room = (c.height or 570) - (header or 40) - 5
    local size, compact = c.objectiveSize or 13, room < 230
    local elapsed = math.max(compact and 0 or 34, (c.entrySize or 15) + 12)
    local phase = math.max(compact and 0 or 72, elapsed + math.max(23, (c.titleSize or 18) + 5) + 7)
    local current = math.max(compact and 0 or 100, phase + size + 7)
    local gap = size * 2 + 8
    local footer = math.max(compact and 0 or 25, size + 8)
    local height = math.max(math.min(230, room), current + 2 * gap + footer)
    local fastest = height - footer
    local best = compact and math.floor((current + fastest) / 2) or math.max(148, current + gap)
    Position(view.elapsed, elapsed)
    Position(view.phase, phase)
    Position(view.current, current)
    Position(view.best, best)
    Position(view.fastest, fastest)
    view.current:SetHeight(best - current - 3)
    view.best:SetHeight(fastest - best - 3)
    view.height = height
    view.frame:SetHeight(height)
end

function H.Theme(owner)
    local view = owner.raid
    if not view then return end
    local c, font = owner.config, owner.font or S.GlobalFontPath()
    local primary = owner.textRGB or { .95, .96, .98 }
    local muted = owner.mutedRGB or { .78, .81, .85 }
    for _, line in ipairs({ view.name, view.elapsed, view.phase, view.current, view.best, view.fastest }) do
        S.SetStyledFont(line, font, c.objectiveSize or 13, NS.HUDTextArgs(c))
        line:SetTextColor(unpack(primary))
    end
    S.SetStyledFont(view.name, font, c.entrySize or 15, NS.HUDTextArgs(c))
    S.SetStyledFont(view.elapsed, font, math.max(23, (c.titleSize or 18) + 5), NS.HUDTextArgs(c))
    view.current:SetTextColor(unpack(muted))
    view.phase:SetTextColor(unpack(muted))
    view.fastest:SetTextColor(unpack(muted))
    FitRecords(view, c, owner.headerHeight)
end

function H.Detect(owner)
    if not owner.config.showRaid then return false end
    local inside, kind = IsInInstance()
    return Public(inside) and Public(kind) and inside == true and kind == "raid"
end

-- Keep only aggregate bests and one encounter selection, never a saved pull.
local function ClearEncounter(view)
    view.encounterID, view.difficultyID, view.encounterName, view.difficultyName = nil, nil, nil, nil
    view.stage, view.stageStep, view.stageSource = nil, nil, nil
    view.bestSource = nil
    view.lastTime, view.lastResult, view.instanceID, view.lastEnd = nil, nil, nil, nil
end

local function RaidScope()
    local _, kind, difficulty, _, _, _, _, instance = GetInstanceInfo()
    if not Public(kind) or kind ~= "raid" or not Finite(instance) or instance <= 0
        or not Finite(difficulty) or difficulty <= 0 then return end
    return instance, difficulty
end

local function RestoreEncounter(owner, view, data, changed)
    local instance, difficulty = RaidScope()
    if view.pull then
        if not instance or not view.instanceID or view.instanceID == instance and view.difficultyID == difficulty then return end
        H.Stop(owner)
    end
    local active = C_InstanceEncounter.IsEncounterInProgress()
    if not Public(active) or active ~= false then
        if not changed and instance and RaidRecords.Recent(view, instance, difficulty) then return end
        ClearEncounter(view)
        return Public(active) and active == true
    end
    if not changed and instance and view.instanceID == instance and view.difficultyID == difficulty then return end
    ClearEncounter(view)
    local saved = data and data.raidLastEncounter
    if not instance or not Public(saved) or type(saved) ~= "table"
        or not Finite(saved.encounterID) or saved.encounterID <= 0
        or not Finite(saved.instanceID) or not Finite(saved.difficultyID)
        or saved.instanceID ~= instance or saved.difficultyID ~= difficulty then return end
    local key = saved.encounterID .. ":" .. difficulty
    if type(view.records[key]) ~= "table" then return end
    view.encounterID, view.difficultyID, view.instanceID = saved.encounterID, difficulty, instance
    view.bestSource = Text(saved.bestSource)
    view.encounterName = Text(saved.encounterName) or L.encounter
    view.difficultyName = Text(GetDifficultyInfo(difficulty)) or L.difficulty:format(difficulty)
end

local function RememberEncounter(view, data)
    local instance, difficulty = RaidScope()
    if not instance or instance ~= view.instanceID or difficulty ~= view.difficultyID then return end
    local selected = { encounterID = view.encounterID, difficultyID = difficulty,
        encounterName = Text(view.encounterName), instanceID = instance, bestSource = view.stageSource or view.bestSource }
    if data then data.raidLastEncounter = selected else view.pendingEncounter = selected end
end

-- Probe and prepare an inactive native writer ahead of an encounter whenever
-- the view is already available. A view first discovered in combat still binds
-- when its clock starts.
local function PrepareClock(view)
    if view and view.clock then return true end
    local format = S.ElapsedClock()
    if not format or not view then return false end
    view.clock, view.clockDuration = C_DurationUtil.CreateDurationTextBinding(), C_DurationUtil.CreateDuration()
    view.clock:SetEnabled(false)
    view.clock:SetFontString(view.elapsed)
    view.clock:SetTextFormat("{}", format)
    view.clock:SetUpdateInterval(1)
    return true
end

function H.PrepareClock(owner)
    if owner.config.showRaid and not NS.InCombat() then PrepareClock(owner.raid) end
end

-- Records belong to the character (MSUF_Suite/Core/CharacterData.lua); the
-- one-time move from profiles also converted old 0..1 wipe fractions.
function H.Show(owner, starting)
    if not H.Detect(owner) then return false end
    local view = Create(owner)
    H.PrepareClock(owner)
    local data, changed = RaidRecords.Bind(view)
    local inProgress = RestoreEncounter(owner, view, data, changed)
    owner.raidActive = true
    view.frame:Show()
    H.Bind(owner, inProgress and not starting)
    Paint(owner)
    return true
end

-- The pull clock. Where the client can write it (S.ElapsedClock) a duration
-- text binding on the elapsed line shows the time since the pull, and nothing
-- runs per second: every other line of the panel is painted by its event.
-- Otherwise it ticks once a second on the owner's context (ctx:Ticker).
local function StartClock(owner, view)
    if not PrepareClock(view) then
        owner.context:Ticker(1, H.Tick)
        return
    end
    view.clockDuration:SetTimeFromStart(view.pull.started, S.CLOCK_SPAN)
    view.clock:SetDuration(view.clockDuration)
    view.clock:SetEnabled(true)
    view.clock:UpdateFontString()
    view.clockRunning = true
end

local function StopTicker(owner)
    owner.context:Cancel(H.Tick)
    local view = owner.raid
    if view and view.clockRunning then
        view.clockRunning = false
        view.clock:SetEnabled(false)
        -- The client wrote the line: what Lua last wrote there is not what it shows.
        view.elapsed.cachedText = nil
    end
end

function H.Stop(owner)
    local view = owner.raid
    if not view then return end
    StopTicker(owner)
    H.Unbind(owner)
    owner.context:RemoveEvent("UNIT_HEALTH")
    owner.context:RemoveEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    view.pull = nil
    ClearEncounter(view)
    view.live = {}
    view.liveText, view.secretSlotsDirty = nil, true
    for index in pairs(view.liveDirty) do view.liveDirty[index] = nil end
    view.frame:Hide()
    owner.raidActive = false
end

-- UnitHealthPercent is 0..1; Blizzard's ScaleTo100 curve makes it display
-- percent. Returns the readable percent (or nil), whether the reading is
-- secret, and the secret reading itself, which only reaches SetFormattedText.
local function ReadPercent(unit)
    local percent = UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)
    if IsSecret(percent) then return nil, true, percent end
    if type(percent) == "number" and percent >= 0 and percent <= 100 then return percent, false end
    return nil, false
end

-- Reads one boss unit into view.live. True when its row changed.
local function ReadBoss(view, index, unit, keepMissing)
    local before = view.live[index]
    local exists = UnitExists(unit)
    if not IsSecret(exists) and exists == false then
        -- Encounter-end tokens can already be gone. Keep their last identity
        -- for the phase result instead of replacing it with an absent token.
        if keepMissing then return false end
        if not before then return false end
        view.live[index] = nil
        view.liveText, view.secretSlotsDirty = nil, true
        return true
    end
    local unitName = UnitName(unit)
    local name = Text(unitName)
    local hidden = not name and IsSecret(unitName)
    local percent, secret, secretPercent = ReadPercent(unit)
    if before and not secret and not before.secret and not hidden and not before.hidden
        and before.name == name and before.percent == percent then
        return false
    end
    -- name and percent are readable (or nil); a secret reading's own value
    -- stays out of the comparison.
    if not name and not percent and not secret and not hidden then
        if not before then return false end
        view.live[index] = nil
        view.liveText, view.secretSlotsDirty = nil, true
        return true
    end
    local boss = before
    if not boss then
        boss = {}
        view.live[index] = boss
    end
    if not boss.label or boss.name ~= name then
        local label = name or L.boss:format(index)
        boss.label, boss.escapedLabel = label, label:gsub("%%", "%%%%")
        view.liveText = nil
    end
    if boss.secret ~= secret or boss.hidden ~= hidden then
        view.liveText, view.secretSlotsDirty = nil, true
    elseif boss.percent ~= percent then
        view.liveText = nil
    end
    boss.name, boss.percent, boss.secret, boss.secretPercent = name, percent, secret, secretPercent
    boss.unitName, boss.hidden = unitName, hidden
    return true
end

ReadPending = function(view, keepMissing)
    for index = 1, #BOSS_UNITS do
        if view.liveDirty[index] then
            view.liveDirty[index] = nil
            ReadBoss(view, index, BOSS_UNITS[index], keepMissing)
        end
    end
end

-- Health storms mark their boss without reading a native snapshot per tick.
-- The existing live paint reads each dirty boss once at the latest value.
local function BossHealth(owner, _, unit)
    local view = owner.raid
    if not view or not view.pull or IsSecret(unit) then return end
    local index = BOSS_INDEX[unit]
    if not index then return end
    view.liveDirty[index] = true
    local job = view.liveJob
    if job.pending then return end
    job:Request()
end

-- Engage changes (a boss appears or leaves) are drawn at once.
function H.UpdateBosses(owner)
    local view = owner.raid
    if not view or not view.pull then return end
    local changed = false
    for index, unit in ipairs(BOSS_UNITS) do
        view.liveDirty[index] = nil
        changed = ReadBoss(view, index, unit) or changed
    end
    if changed then Paint(owner) end
end

-- DBM and BigWigs know fight-specific transitions from their boss modules.
-- Their public callbacks are optional; the Suite never guesses stages from HP.
-- Every call into a boss mod runs through Dispatch: its error is reported
-- and reads as nothing (an unknown stage), never stopping the raid view.
local function CallMethod(object, method, ...)
    return object[method](object, ...)
end

local function Ask(object, method, ...)
    return Dispatch(Finish, CallMethod, object, method, ...)
end

local function MatchesEncounter(boss, encounterID)
    if not Public(boss) or type(boss) ~= "table" then return false end
    local asked, matches = Ask(boss, "IsEncounterID", encounterID)
    return asked == true and Public(matches) and matches == true
end

function H.Stage(owner, source, stage, step)
    local view = owner.raid
    if not view or not view.pull or not Finite(stage) or stage <= 0 then return end
    if view.stageSource and view.stageSource ~= source then return end
    view.bestSource = nil
    if view.stage ~= stage then
        view.stageStep = Finite(step) and step > 0 and step or (view.stageStep or 0) + 1
    elseif Finite(step) and step > (view.stageStep or 0) then
        view.stageStep = step
    end
    view.stageSource, view.stage = source, stage
    Paint(owner)
end

local function DBMMatchesEncounter(boss, reportedID, encounterID)
    if Finite(reportedID) and reportedID == encounterID then return true end
    if not Public(boss) or type(boss) ~= "table" then return false end
    -- DBM reports the first ID even when a different ID started this module.
    local ids = boss.multiEncounterPullDetection
    if not Public(ids) or type(ids) ~= "table" then return false end
    for i = 1, #ids do
        if Finite(ids[i]) and ids[i] == encounterID then return true end
    end
    return false
end

local function FindDBMPull(dbm, encounterID)
    local mods = dbm.Mods
    if not Public(mods) or type(mods) ~= "table" then return end
    local engaged
    for i = 1, #mods do
        local boss = mods[i]
        if Public(boss) and type(boss) == "table" and Public(boss.inCombat) and boss.inCombat == true
            and (not encounterID or DBMMatchesEncounter(boss, boss.encounterId, encounterID)) then
            if engaged then return end
            engaged = boss
        end
    end
    return engaged
end

local function RecoverDBMPull(owner, boss, encounterID)
    local _, difficultyID = RaidScope()
    local active = C_InstanceEncounter.IsEncounterInProgress()
    local ids, info = boss.multiEncounterPullDetection, boss.combatInfo
    -- With several IDs only Blizzard can disambiguate the active encounter.
    if not difficultyID or not Public(active) or active ~= true or not Public(ids) or ids ~= nil
        or not Finite(encounterID) or encounterID <= 0 or not Public(info) or type(info) ~= "table" then return end
    local started = info.pull -- DBM stores the clock origin, including its timer recovery offset.
    if not Finite(started) or started < 0 or started > GetTime() then return end
    local ok, strings = Ask(boss, "GetLocalizedStrings")
    local name = ok and Public(strings) and type(strings) == "table" and Text(strings.name) or nil
    if H.Start(owner, encounterID, name, difficultyID, started) then P.Objectives.Render(owner) end
end

local function SyncDBMPull(owner)
    local view = owner.raid
    local boss = view.dbmBoss
    view.dbmBoss = nil
    if not owner.raidActive or not view.dbm or (view.pull and view.stage) then return end
    if not view.pull or not boss or not DBMMatchesEncounter(boss, boss.encounterId, view.encounterID) then
        boss = FindDBMPull(view.dbm, view.pull and view.encounterID)
    end
    if not boss then return end
    local engaged, inCombat = Ask(boss, "IsInCombat")
    if not engaged or not Public(inCombat) or inCombat ~= true then return end
    local encounterID = boss.encounterId
    if not view.pull then RecoverDBMPull(owner, boss, encounterID) end
    if view.pull and not view.stage and DBMMatchesEncounter(boss, encounterID, view.encounterID) then
        local read, stage, totality = Ask(boss, "GetStage")
        if read and Finite(totality) and totality > 0 then H.Stage(owner, "DBM", stage, totality) end
        if not view.stage then
            view.bestSource = "health"
            Paint(owner)
        end
    end
end

-- A pull can precede encounter confirmation by more than a frame. Reconcile
-- on the actual state transition, including when ENCOUNTER_START was missed.
local function EncounterStateChanged(owner, _, active)
    if not Public(active) or active ~= true then return end
    local view = owner.raid
    view.lastEnd = nil
    if not view.pull and not view.dbmBoss then owner.context:After(0, SyncDBMPull) end
end

-- DBM fires its result callback before clearing stageTotality. Keep that
-- snapshot for the corresponding native end, never as an independent result.
local function DBMResult(boss, success)
    if not Public(boss) or type(boss) ~= "table" then return end
    local info = boss.combatInfo
    if not Public(info) or type(info) ~= "table" or not Finite(info.pull) then return end
    local ok, stage, step = Ask(boss, "GetStage")
    local result = { boss = boss, success = success, started = info.pull, at = GetTime() }
    if ok and Finite(stage) and stage > 0 and Finite(step) and step > 0 then
        result.stage, result.step = stage, step
    end
    return result
end

function H.Bind(owner, inProgress)
    local view = owner.raid
    if not view then return end
    local dbm = _G.DBM
    if view.dbm and inProgress and not view.dbmBoss then
        owner.context:After(0, SyncDBMPull)
    elseif not view.dbm and Public(dbm) and type(dbm) == "table" and type(dbm.RegisterCallback) == "function" then
        view.dbmCallback = view.dbmCallback or function(_, boss, _, stage, encounterID, totality)
            if view.pull and DBMMatchesEncounter(boss, encounterID, view.encounterID) then
                H.Stage(owner, "DBM", stage, totality)
            elseif not view.pull and not view.dbmBoss then
                view.dbmPullCallback(nil, boss)
            end
        end
        view.dbmPullCallback = view.dbmPullCallback or function(_, boss)
            if not owner.raidActive or (view.pull and view.stage) or not Public(boss) or type(boss) ~= "table" then return end
            view.dbmBoss = boss
            -- DBM_Pull precedes OnLimitedCombatStart and the native start can arrive later.
            owner.context:After(0, SyncDBMPull)
        end
        view.dbmResultCallback = view.dbmResultCallback or function(event, boss)
            if owner.raidActive and not view.pull and Public(event) then
                view.dbmResult = DBMResult(boss, event == "DBM_Kill" and 1 or 0)
            end
        end
        Ask(dbm, "RegisterCallback", "DBM_SetStage", view.dbmCallback)
        Ask(dbm, "RegisterCallback", "DBM_Pull", view.dbmPullCallback)
        Ask(dbm, "RegisterCallback", "DBM_Kill", view.dbmResultCallback)
        Ask(dbm, "RegisterCallback", "DBM_Wipe", view.dbmResultCallback)
        view.dbm = dbm
        owner.context:Event("ENCOUNTER_STATE_CHANGED", EncounterStateChanged, IN_COMBAT)
        local active = C_InstanceEncounter.IsEncounterInProgress()
        if view.pull or Public(active) and active == true then owner.context:After(0, SyncDBMPull) end
    end
    local loader = _G.BigWigsLoader
    if not view.bigWigs and type(loader) == "table" and type(loader.RegisterMessage) == "function" then
        view.bigWigsListener = view.bigWigsListener or {}
        view.bigWigsCallback = view.bigWigsCallback or function(_, boss, stage)
            if view.pull and MatchesEncounter(boss, view.encounterID) then H.Stage(owner, "BigWigs", stage) end
        end
        Dispatch(Finish, loader.RegisterMessage, view.bigWigsListener, "BigWigs_SetStage", view.bigWigsCallback)
        view.bigWigs = loader
    end
end

function H.Unbind(owner)
    local view = owner.raid
    if not view then return end
    if view.dbm and type(view.dbm.UnregisterCallback) == "function" then
        Ask(view.dbm, "UnregisterCallback", "DBM_SetStage", view.dbmCallback)
        Ask(view.dbm, "UnregisterCallback", "DBM_Pull", view.dbmPullCallback)
        Ask(view.dbm, "UnregisterCallback", "DBM_Kill", view.dbmResultCallback)
        Ask(view.dbm, "UnregisterCallback", "DBM_Wipe", view.dbmResultCallback)
    end
    if view.bigWigs and type(view.bigWigs.UnregisterMessage) == "function" then
        Dispatch(Finish, view.bigWigs.UnregisterMessage, view.bigWigsListener, "BigWigs_SetStage")
    end
    view.dbm, view.bigWigs = nil, nil
    view.dbmBoss, view.dbmResult = nil, nil
    owner.context:RemoveEvent("ENCOUNTER_STATE_CHANGED")
    owner.context:Cancel(SyncDBMPull)
end

function H.Tick(owner)
    local view = owner.raid
    if owner.active and owner.raidActive and view and view.pull then Paint(owner) end
end

-- BigWigs' engaged module of this encounter, walking its iterator through
-- Dispatch as well (bounded: a broken iterator cannot loop forever).
local function ReadBigWigsStage(owner, view)
    local bigWigs = _G.BigWigs
    if not bigWigs or type(bigWigs.IterateBossModules) ~= "function" then return end
    local ok, iterator, state, control = Ask(bigWigs, "IterateBossModules")
    if not ok or type(iterator) ~= "function" then return end
    for _ = 1, 500 do
        local stepped, key, boss = Dispatch(Finish, iterator, state, control)
        if not stepped or key == nil then return end
        control = key
        if MatchesEncounter(boss, view.encounterID) then
            local asked, engaged = Ask(boss, "IsEngaged")
            if asked and Public(engaged) and engaged == true then
                local read, stage = Ask(boss, "GetStage")
                if read then H.Stage(owner, "BigWigs", stage) end
                return
            end
        end
    end
end

local function ReadInitialStage(owner)
    local view = owner.raid
    local dbm = view.dbm
    if dbm and type(dbm.GetStage) == "function" then
        local ok, stage, totality, encounterID = Ask(dbm, "GetStage")
        -- DBM resets the phase counter between fights but can keep the old phase value.
        if ok and Finite(totality) and totality > 0 and Finite(encounterID) and encounterID == view.encounterID then
            H.Stage(owner, "DBM", stage, totality)
        elseif ok and not view.dbmBoss and not view.pull.estimated and Finite(encounterID) then
            owner.context:After(0, SyncDBMPull)
        end
    end
    if not view.stage then ReadBigWigsStage(owner, view) end
end

function H.Start(owner, encounterID, encounterName, difficultyID, dbmStarted)
    if not H.Detect(owner) or not Finite(encounterID) or not Finite(difficultyID) then return false end
    H.Show(owner, true)
    local view = owner.raid
    StopTicker(owner)
    view.dbmResult, view.lastEnd = nil, nil
    view.encounterID, view.difficultyID = encounterID, difficultyID
    local instance, difficulty = RaidScope()
    view.instanceID = difficulty == difficultyID and instance or nil
    view.encounterName = Text(encounterName) or L.encounter
    view.difficultyName = Text(GetDifficultyInfo(difficultyID)) or L.difficulty:format(difficultyID)
    view.lastTime, view.lastResult = nil, nil
    view.stage, view.stageStep, view.stageSource = nil, nil, nil
    view.bestSource = nil
    view.live = {}
    view.liveText, view.secretSlotsDirty = nil, true
    for index in pairs(view.liveDirty) do view.liveDirty[index] = nil end
    view.pull = { started = dbmStarted or GetTime(), estimated = dbmStarted ~= nil }
    ReadInitialStage(owner)
    owner.context:Event("UNIT_HEALTH", BossHealth, IN_COMBAT, BOSS_UNITS)
    owner.context:Event("INSTANCE_ENCOUNTER_ENGAGE_UNIT", H.UpdateBosses, IN_COMBAT)
    H.UpdateBosses(owner)
    StartClock(owner, view)
    Paint(owner)
    return true
end

-- A tracker enabled mid-fight can receive the authoritative result without
-- a start. Recover only the current raid/difficulty, never a timed record.
local function EndWithoutStart(view, encounterID, name, difficultyID, success)
    local instance, difficulty = RaidScope()
    if not instance or difficulty ~= difficultyID or encounterID <= 0
        or not Public(success) or (success ~= 0 and success ~= 1) then return end
    if view.encounterID == encounterID and RaidRecords.Recent(view, instance, difficulty) then return end
    local now, result = GetTime(), view.dbmResult
    if view.dbm and (not result or result.at ~= now) then
        result = DBMResult(FindDBMPull(view.dbm, encounterID), success)
    end
    local matched = result and result.success == success and result.started >= 0 and result.started <= now
        and DBMMatchesEncounter(result.boss, result.boss.encounterId, encounterID)
    if not matched then
        local active = C_InstanceEncounter.IsEncounterInProgress()
        if not Public(active) or active ~= false then return end
    end
    ClearEncounter(view)
    view.encounterID, view.difficultyID, view.instanceID = encounterID, difficultyID, instance
    view.encounterName = Text(name) or L.encounter
    view.difficultyName = Text(GetDifficultyInfo(difficultyID)) or L.difficulty:format(difficultyID)
    view.live = {}
    if matched then
        view.stage, view.stageStep = result.stage, result.step
        view.stageSource = result.stage and "DBM" or nil
        view.bestSource = "health"
        return { started = result.started, estimated = true }
    end
    return { estimated = true }
end

function H.End(owner, encounterID, name, difficultyID, _, success, status)
    local view = owner.raid
    if not view or not owner.raidActive or not Finite(encounterID) or not Finite(difficultyID) then return end
    local pull = view.pull or EndWithoutStart(view, encounterID, name, difficultyID, success)
    if not pull then return end
    if view.encounterID ~= encounterID or view.difficultyID ~= difficultyID then
        if pull.estimated then
            local active = C_InstanceEncounter.IsEncounterInProgress()
            if Public(active) and active == false then
                H.Stop(owner)
                H.Show(owner)
            end
        end
        return
    end
    if view.pull then ReadPending(view, true) end
    view.lastEnd, view.dbmResult, view.dbmBoss = GetTime(), nil, nil
    if view.dbm then owner.context:Cancel(SyncDBMPull) end
    StopTicker(owner)
    owner.context:RemoveEvent("UNIT_HEALTH")
    owner.context:RemoveEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    local elapsed = pull.started and view.lastEnd - pull.started
    view.lastTime = Finite(elapsed) and elapsed >= 0 and elapsed or nil
    view.pull = nil
    local data = RaidRecords.Bind(view)
    local key = view.encounterID .. ":" .. view.difficultyID
    local record = view.records[key] or {}
    view.records[key] = record
    local decided = not IsSecret(success) and (success == 0 or success == 1)
    if not decided then
        view.lastResult = L.unavailable
    elseif success == 1 then
        view.lastResult = L.kill
        RaidRecords.Kill(view.records, key, not pull.estimated and view.lastTime or nil)
    else
        local progress = RaidRecords.Progress(status, view.live)
        view.lastResult = L.wipe:format(progress and ProgressText(progress) or L.hpUnavailable)
        RaidRecords.Wipe(record, progress, view.stageSource, view.stage, view.stageStep)
    end
    if decided then RememberEncounter(view, data) end
    Paint(owner)
end

H.AttemptProgress = RaidRecords.Progress
S.Raid = H
