local _, P = ...
local NS, S = P.NS, P.Suite
-- Current and Overall listen to sessionID 0, pinned windows to their own ID.
-- Coalesce dirty data at refreshRate in combat or 0.1 s outside it. A separate timer advances visible clocks.
-- Combat end paints once and again after 0.5 s because declassification can lag the regen edge.
local D = P.DamageMeter
local M = D.M
-- Window.lua D.SyncWatch keeps this table for the lifetime of the meter.
local watchTypes = M.watchTypes
-- Context:Event's named option: the meter's events also run in combat.
local IN_COMBAT = { inCombat = true }
-- The session event storm (22,487 in 60 s of the 2026-10-07 raid trace, 375
-- per second) reaches SessionUpdated straight from its own frame, without
-- the Dispatch per event (options.direct, MSUF_Suite_Modules/Runtime.lua).
local DIRECT = { inCombat = true, direct = true, single = true }
local Public = S.Public
-- The client's secret test (Platform.lua) for the session event storm.
local IsSecret = NS.IsSecret
local max, format = math.max, string.format
local HOST_KEY = "external:msuf.blizzard:damagemeter"
local WHITE = "Interface\\Buttons\\WHITE8X8"
-- Delves report the instance type "scenario", like every scenario. D.ZoneKey
-- gives the Delves their own switch; the other scenarios stay with Hide in
-- dungeons, as they did before Hide in Delves existed.
local ZONES = { party = "HideDungeon", scenario = "HideDungeon", raid = "HideRaid", pvp = "HidePvP", arena = "HidePvP" }
local TEXT_STYLE, SESSION = D.TEXT_STYLE, D.SESSION
local OUTLINED = { [TEXT_STYLE.OUTLINE] = "OUTLINE", [TEXT_STYLE.OUTLINE_SHADOW] = "OUTLINE",
    [TEXT_STYLE.THICK] = "THICKOUTLINE", [TEXT_STYLE.THICK_SHADOW] = "THICKOUTLINE" }
local SHADOWED = { [TEXT_STYLE.SHADOW] = true, [TEXT_STYLE.OUTLINE_SHADOW] = true, [TEXT_STYLE.THICK_SHADOW] = true }
-- The fontRendering choice "Slug" draws no shadow (S.SetStyledFont).
local SLUG = NS.FontRendering.SLUG

-- A dropdown draft belongs to one sample window. Never replace the live cache or its fill and number handlers.
function D.BuildStyle(draft)
    local c, style = draft or M.config, draft and {} or M.style or {}
    D.ConfigureAbbreviation(draft and style, c)
    style.font = S.ResolveFont(c.font)
    style.outline = OUTLINED[c.outline] or ""
    style.rendering = c.rendering
    style.shadow = SHADOWED[c.outline] == true and c.rendering ~= SLUG
    style.shadowOpacity, style.shadowDistance = c.shadowOpacity, c.shadowDistance
    style.textAlpha, style.baseline = c.textOpacity / 100, c.baseline
    style.leftSize, style.rightSize, style.barHeight, style.spacing = c.leftSize, c.rightSize, c.barHeight, c.barSpacing
    style.texture = S.ResolveTexture(c.barTexture, WHITE)
    style.breakdownTexture = c.breakdownOwnTexture and S.ResolveTexture(c.breakdownTexture, style.texture) or style.texture
    style.barAlpha = c.barAlpha / 100
    style.glossEnabled, style.glossStrength = c.glossEnabled == true, c.glossStrength or 50
    style.barR, style.barG, style.barB = S.RGB(c.barColor)
    style.gradientLeft, style.gradientRight, style.gradientUp, style.gradientDown =
        c.gradientDirLeft, c.gradientDirRight, c.gradientDirUp, c.gradientDirDown
    style.gradientEnabled = c.gradientEnabled and c.gradientStrength > 0
        and (style.gradientLeft or style.gradientRight or style.gradientUp or style.gradientDown)
    style.gradientStrength = c.gradientStrength / 100
    style.gradientR, style.gradientG, style.gradientB = S.RGB(c.gradientColor)
    if style.gradientEnabled then
        style.gradientClear = CreateColor(style.gradientR, style.gradientG, style.gradientB, 0)
        style.gradientTint = CreateColor(style.gradientR, style.gradientG, style.gradientB, style.gradientStrength)
    else
        style.gradientClear, style.gradientTint = nil, nil
    end
    style.trackR, style.trackG, style.trackB = S.RGB(c.trackColor)
    style.trackA = c.trackAlpha / 100
    style.leftR, style.leftG, style.leftB = S.RGB(c.leftColor)
    style.rightR, style.rightG, style.rightB = S.RGB(c.rightColor)
    style.classColors, style.leftClass, style.rightClass = c.classColors, c.leftClassColor, c.rightClassColor
    style.iconStyle, style.zoom = c.iconStyle, c.iconZoom / 100
    D.BuildDecorationStyle(style, c)
    style.iconSkin = NS.HostBridge.IconSkinLook(c.iconSkin, style.iconShape)
    style.rank, style.numberFormat, style.valueOrder, style.valueSeparator, style.percent, style.showPlayer =
        c.rank, c.numberFormat, c.valueOrder, c.valueSeparator, c.percent, c.showPlayer
    style.emphasis = c.markSelf or c.valueHeat
    style.markSelf, style.valueHeat, style.totalRow = c.markSelf, c.valueHeat, c.totalRow
    D.BuildValuePlan(style, c)
    style.smoothFill = c.smoothFill == NS.DamageMeterSmoothFill.ON
    if not draft then M.style = style end
    D.UseBarFill(style.smoothFill, draft and style)
    return style
end

function D.MarkAll()
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win then win.dirty = true end
    end
end

-- Header timers: the options page's sample clock (Preview.lua), the stored
-- duration of a pinned fight, live Current duration (memoized per displayed
-- second), nothing for Overall.
function D.UpdateTimers()
    local c = M.config
    local current, currentResolved
    for i = 1, c.windowCount do
        local win = D.windows[i]
        if win and win.shown and not win.faded then
            local seconds
            if M.style.headerClock and not win.hideHeaderTimer then
                if win.previewed and not win.overall then
                    seconds = D.previewSample.durationSeconds
                elseif win.sessionID then
                    seconds = win.pinDuration
                elseif not win.overall then
                    if not currentResolved then
                        if M.inCombat then
                            current = D.LiveDuration()
                        else
                            current = D.Duration(D.CURRENT)
                        end
                        current = current or false
                        currentResolved = true
                    end
                    seconds = current or nil
                end
            end
            D.SetTimerText(win, seconds)
        end
    end
    D.UpdateTimer(current, currentResolved and M.inCombat and not M.forced)
end

-- DAMAGE_METER_COMBAT_SESSION_UPDATED fires twice per change, hundreds of
-- times per second in raid combat. While a paint is pending and every shown
-- window is already dirty, further updates cannot change what that paint
-- draws: it fetches the session when it runs. The event is unregistered for
-- that span and registered again, with the target cache invalidated, as
-- soon as the pending paint clears or any window paints, before anything is
-- drawn. So a muted meter always has every shown window dirty.
local SESSION_EVENT = "DAMAGE_METER_COMBAT_SESSION_UPDATED"
local EVENT_OPTIONS = { [SESSION_EVENT] = DIRECT }
local SessionUpdated

local function MuteSessionUpdates()
    if M.sessionMuted or not M.events[SESSION_EVENT] then return end
    M.sessionMuted = true
    M.context:RemoveEvent(SESSION_EVENT)
end

function D.ResumeSessionUpdates()
    if not M.sessionMuted then return end
    M.sessionMuted = false
    D.InvalidateTargets()
    if M.events[SESSION_EVENT] then M.context:Event(SESSION_EVENT, SessionUpdated, DIRECT) end
end

-- Deferred paints, clock ticks, the timer's tenths and the late repaint are
-- ctx:Coalesce jobs (M:Enable makes them): at most one tick in flight each,
-- no timer object per paint or per second. A pending job is the request;
-- Clear forgets it, so a tick still in flight finds nothing to do, and a
-- newer request reuses that tick instead of scheduling another. The paint
-- and clock jobs are also kept as locals for the per-event paths.
local paintJob, clockJob
function D.CancelPaint()
    if paintJob then paintJob:Clear() end
    D.ResumeSessionUpdates()
end

function D.PaintDirty()
    D.CancelPaint()
    local c = M.config
    -- A batch may contain several windows showing the same meter/session.
    -- Reuse that one API snapshot only within this paint pass; session data
    -- can change before the next event, and breakdowns fetch their own source.
    local batch = (M.paintBatch or 0) + 1
    M.paintBatch = batch
    for i = 1, c.windowCount do
        local win = D.windows[i]
        if win and win.shown and win.dirty and not win.faded then
            local previous
            if not win.bd.open then
                for j = 1, i - 1 do
                    local candidate = D.windows[j]
                    -- Threat reads the watched enemy whatever fight a window has picked. A window
                    -- on the options page's sample neither lends nor borrows live data.
                    if candidate and candidate.paintBatch == batch and candidate.meterType == win.meterType
                        and candidate.damageTarget == win.damageTarget
                        and (win.meterType == D.THREAT
                            or candidate.sessionType == win.sessionType and candidate.sessionID == win.sessionID)
                        and candidate.previewed == win.previewed then
                        previous = candidate
                        break
                    end
                end
            end
            -- Only a completed window can lend its snapshot to later windows.
            -- A broken paint is reported without cancelling their work.
            local painted
            if previous then
                painted = S.Dispatch(NS.Finish, D.Paint, win, previous.session, true)
            else
                painted = S.Dispatch(NS.Finish, D.Paint, win)
            end
            if painted and not win.bd.open then win.paintBatch = batch end
        end
    end
    D.UpdateTimers()
    if M.inCombat or M.inEncounter then M.nextPaint = GetTime() + max(.2, c.refreshRate) end
end

-- Mouseover-only windows retain dirty data while faded. There is no data
-- timer unless a dirty window can actually be painted.
function D.HasDirtyVisible()
    if not M.anyShown then return false end
    for i = 1, M.config.windowCount do
        local win = D.windows[i]
        if win and win.shown and win.dirty and not win.faded then return true end
    end
    return false
end

-- Only Current headers and the separate combat timer need changing seconds.
-- Pinned durations and Overall have no live clock work.
function D.NeedClock()
    local c = M.config
    if not M.active or not M.inCombat or not c.combatTime then return false end
    if c.timer and D.TimerAnchorShown() and not (M.sessionHidden and c.toggleTimer) then return true end
    if not M.style.headerClock or not M.anyShown then return false end
    for i = 1, c.windowCount do
        local win = D.windows[i]
        if win and win.shown and not win.faded and not win.sessionID and not win.overall and not win.hideHeaderTimer then return true end
    end
    return false
end

function D.StopClock()
    if clockJob then clockJob:Clear() end
end

-- The clock job: runs just after each whole second of the combat.
function D.ClockTick()
    if not D.NeedClock() then return end
    D.UpdateTimers()
    D.SyncClock()
end

function D.SyncClock()
    if not D.NeedClock() then
        D.StopClock()
        return
    end
    if clockJob.pending then return end
    local origin = M.combatStart or 0
    clockJob.delay = 1 - ((GetTime() - origin) % 1) + .02
    clockJob:Request()
end

-- The paint job: one paint for every request since the last one.
function D.DeferredPaint()
    D.ResumeSessionUpdates()
    if D.HasDirtyVisible() then D.PaintDirty() end
end

function D.RequestPaint()
    if paintJob.pending or not M.active or not D.HasDirtyVisible() then return end
    local delay = .1
    if M.inCombat or M.inEncounter then
        local now = GetTime()
        delay = max(.01, (M.nextPaint or now) - now)
    end
    paintJob.delay = delay
    paintJob:Request()
end

-- A pinned historic fight returns to Current (autoCurrent, resets).
function D.ClearPins()
    for i = 1, M.config.windowCount do
        local win = D.windows[i]
        if win and win.sessionID and D.AutoCurrent(win) then
            D.ClearTarget(win)
            D.ApplySession(win, SESSION.CURRENT, nil, nil)
            D.CloseBreakdown(win, true)
            win.offset, win.timerSecond, win.dirty = 0, false, true
            D.UpdateTitle(win)
        end
    end
end

function D.ZoneKey()
    local inside, kind = IsInInstance()
    if not Public(inside) or not Public(kind) or not inside then return "HideWorld" end
    if kind == "scenario" then
        -- Blizzard's InstanceDifficulty asks C_DelvesUI too (Retail and Forever).
        local delve = C_DelvesUI.HasActiveDelve()
        if Public(delve) and delve == true then return "HideDelve" end
    end
    return ZONES[kind] or "HideWorld"
end

-- Only out of combat do all public events invalidate hover targets.
-- Combat drops unwatched types before reading the session ID and checks
-- registration only when a matching update could change a window.
-- A pending paint can mute events only once every visible meter is dirty.
SessionUpdated = function(frame, event, meterType, sessionID)
    if not M.active or IsSecret(meterType) then return end
    local heard = watchTypes[meterType]
    if not M.inCombat and not M.inEncounter then
        if not frame.callbacks[event] or IsSecret(sessionID) then return end
        D.InvalidateTargets()
        if not heard or not heard[sessionID] then return end
    elseif not heard or IsSecret(sessionID) or not heard[sessionID] or not frame.callbacks[event] then return end
    local windows, dirty, clean = D.windows, false, false
    for i = 1, M.config.windowCount do
        local win = windows[i]
        if win and win.shown then
            local kind = win.meterType
            if kind == meterType or (win.damageTarget and meterType == D.TYPE.EnemyDamageTaken) then
                local id = win.sessionID
                if (id and id == sessionID) or (not id and sessionID == 0) then win.dirty, dirty = true, true end
            end
            -- A threat window never hears session updates, so it never keeps them on.
            if not clean and not win.dirty and kind ~= D.THREAT then clean = true end
        end
    end
    if dirty and not paintJob.pending then D.RequestPaint() end
    if not clean and paintJob.pending then MuteSessionUpdates() end
end
local function CurrentUpdated(self)
    D.InvalidateTargets()
    local dirty = false
    for i = 1, self.config.windowCount do
        local win = D.windows[i]
        if win and win.shown and not win.sessionID and not win.overall and win.meterType ~= D.THREAT then
            if win.damageTarget then
                D.ClearTarget(win)
                D.CloseBreakdown(win, true)
                D.UpdateTitle(win)
            end
            win.dirty, dirty = true, true
        end
    end
    if dirty then D.RequestPaint() end
end
local function CloseAnalyses()
    D.ClosePullCompare()
    D.CloseFightSummary()
end

local function Reset()
    D.ClearDeaths()
    CloseAnalyses()
    D.InvalidateTargets()
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win then
            D.ClearTarget(win)
            D.UpdateTitle(win)
            if win.sessionID then
                D.ApplySession(win, SESSION.CURRENT, nil, nil)
                D.UpdateTitle(win)
            end
            D.CloseBreakdown(win, true)
            win.offset, win.timerSecond, win.dirty = 0, false, true
        end
    end
    M.lastDuration = nil
    D.HideTip()
    D.PaintDirty()
end
local function CombatStart(self)
    D.ClearDeaths()
    D.InvalidateTargets()
    M.inCombat = true
    CloseAnalyses()
    M.combatStart = GetTime()
    M.nextPaint = nil
    M.preview = false
    D.ClearPins()
    for i = 1, self.config.windowCount do
        local win = D.windows[i]
        if win and win.damageTarget then D.ClearTarget(win) D.CloseBreakdown(win, true) D.UpdateTitle(win) end
    end
    if M.overlays then D.CombatMeters(true) end
    D.HideTip()
    D.EvaluateVisibility()
    D.MarkAll()
    D.PaintDirty()
    D.SyncClock()
end
-- Panels that only said "after combat" return to their list once data is readable.
local function CloseBlocked()
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win and win.bd.open and win.bd.blocked then D.CloseBreakdown(win, true) end
    end
end
local function LateRepaint()
    if not M.active or M.inCombat then return end
    D.SnapshotIdentities()
    D.PruneRemoteSpecs()
    CloseBlocked()
    D.MarkAll()
    D.PaintDirty()
end
local function CombatEnd()
    D.InvalidateTargets()
    M.inCombat = false
    -- Only the floating timer keeps this; it keeps what it showed: the combat
    -- clock while it shows tenths (Timer.lua), else the session duration.
    local clock = M.config.timerDecimals and M.combatStart and GetTime() - M.combatStart
    M.lastDuration = clock or D.Duration(D.CURRENT) or M.lastDuration
    D.StopClock()
    D.CancelPaint()
    M.nextPaint = nil
    if M.overlays then D.CombatMeters(false) end
    CloseBlocked()
    -- Saved picks made in combat refresh the whole module; otherwise paint once.
    if not D.FlushWrites() then
        D.EvaluateVisibility()
        D.MarkAll()
        D.PaintDirty()
    end
    D.lateJob:Request()
end
local function Encounter(self, event, _, _, _, _, success)
    D.InvalidateTargets()
    if event == "ENCOUNTER_START" then
        M.inEncounter = true
        D.ClearPins()
    elseif event == "ENCOUNTER_END" then
        M.inEncounter, M.nextPaint = false, nil
        if M.overlays then D.EncounterEnded(success) end
        if not M.anyShown then D.UpdateEvents() end
        if not M.inCombat and D.lateJob then D.lateJob:Request() end
    end
    D.MarkAll()
    D.RequestPaint()
end
local roleLoginApplied = false
local function ApplyLoginRole()
    if roleLoginApplied then return end
    roleLoginApplied = true
    D.ApplyRoleMeters()
end

-- isInitialLogin: the first world entry of a session, when the role meters apply.
local function World(self, event, isInitialLogin, isReloadingUi)
    D.EnteredWorld(event, isInitialLogin, isReloadingUi)
    CloseAnalyses()
    D.ClearIdentities()
    D.InvalidateTargets()
    local combat = NS.IsCombatLocked()
    M.inEncounter = D.EncounterActive()
    if combat and not M.inCombat then CombatStart(self) elseif not combat and M.inCombat then CombatEnd() end
    M.available, M.reason = S.DamageMeterAvailability()
    if Public(isInitialLogin) and isInitialLogin == true then ApplyLoginRole()
    elseif M.role == false then D.NoteRole() end
    D.EvaluateVisibility()
    D.PruneRemoteSpecs()
    D.MarkAll()
    D.RequestPaint()
end
local function Roster()
    local raid = IsInRaid()
    raid = Public(raid) and raid == true
    local raidChanged, resized = raid ~= M.inRaid, false
    if raidChanged then
        M.inRaid = raid
        for i = 1, M.config.windowCount do
            local win, rows = D.windows[i], M.config[D.KEYS[i].RaidRows]
            if win and rows and rows > 0 then
                -- An outdated window waits for its next show, which also sets the title.
                if win.styleGen == M.styleGen then D.StyleWindowLayout(win) end
                win.dirty, resized = true, true
            end
        end
    end
    if resized then D.PlaceWindows() end
    D.ClearIdentities()
    D.SnapshotIdentities()
    D.PruneRemoteSpecs()
    if M.threatOn then D.ThreatRosterChanged() end
    local groupMode = M.load.group
    if groupMode or resized and not M.inCombat then D.EvaluateVisibility() end
    if groupMode or raidChanged then D.RequestPaint() end
end

local function WantsRaidRows(c)
    for i = 1, c.windowCount do
        if (c[D.KEYS[i].RaidRows] or 0) > 0 then return true end
    end
    return false
end
local function SpecChanged(_, _, unit)
    if not Public(unit) or type(unit) ~= "string" then return end
    if unit == "player" then
        if D.WantsRoleMeters() then D.RoleChanged() end
    else
        D.RemoteSpecChanged(unit)
    end
end
-- Fires after a restriction lifted: session data is readable again.
local function Restriction(_, _, _, state)
    if Public(state) and state == Enum.AddOnRestrictionState.Inactive then
        D.InvalidateTargets()
        if not M.inCombat then CloseBlocked() D.SnapshotIdentities() end
        D.MarkAll()
        D.RequestPaint()
    end
end

-- unit: a C-side unit filter. It is fixed when an event is registered, so a
-- different filter registers the event again.
local function Want(event, on, handler, unit)
    on = on and true or false
    if on and M.events[event] and M.eventUnits[event] ~= unit then
        M.events[event] = nil
        M.context:RemoveEvent(event)
    end
    if (M.events[event] == true) == on then return end
    M.events[event], M.eventUnits[event] = on or nil, on and unit or nil
    if on then M.context:Event(event, handler, EVENT_OPTIONS[event] or IN_COMBAT, unit) else M.context:RemoveEvent(event) end
end
-- A visible Forever threat meter watches target/pet changes and filters threat events
-- to the target unless it watches a friendly target's enemy. Roster handles GROUP_ROSTER_UPDATE.
local function TargetChanged()
    if M.load.target and not M.forced and not M.sessionHidden and D.LoadTargetChanged() then
        D.EvaluateVisibility()
        D.RequestPaint()
    end
    if M.threatOn then D.ThreatTargetChanged() end
end

local function WantThreat(threat)
    if threat and not M.threatOn then D.ThreatStart() end
    M.threatOn = threat
    Want("UNIT_THREAT_LIST_UPDATE", threat, D.ThreatListUpdated, threat and D.ThreatListUnit() or nil)
    Want("PLAYER_TARGET_CHANGED", threat or (M.load.target and not M.forced and not M.sessionHidden), TargetChanged)
    Want("UNIT_TARGET", threat, D.ThreatTargetsTarget, "target")
    Want("UNIT_PET", threat, D.ThreatPetChanged)
end
-- A faded meter still follows the current session. Combat tracking also serves
-- windows that could appear and the standalone timer. Keep the matching combat
-- end when Edit Mode or preview stops forcing windows after the pull.
function D.UpdateEvents()
    local c = M.config
    local possible = M.forced or M.preview or M.load.possible
    local clock = possible or (c.combatTime and c.timer)
    local threat = M.anyShown and D.THREAT ~= nil and D.ThreatShown()
    local shown = M.anyShown
    local data = shown
    if shown then
        local windows = D.windows
        shown, data = false, false
        for i = 1, c.windowCount do
            local win = windows[i]
            if win and win.shown and win.meterType ~= D.THREAT then
                shown, data = true, not win.faded
                if data then break end
            end
        end
    end
    M.dataVisible = data == true
    local remoteSpecs = D.TrackRemoteSpecs(M.available and c.iconStyle == D.ICON.SPEC and M.preview ~= true
        and (shown or (M.load.combat and not M.sessionHidden)))
    WantThreat(threat)
    Want("PLAYER_REGEN_DISABLED", D.Overlays(possible) or clock or M.compareOpen, CombatStart)
    Want("PLAYER_REGEN_ENABLED", clock or M.inCombat, CombatEnd)
    local roles = D.WantsRoleMeters()
    local entries = clock or roles or M.compareOpen or c.instanceReset
    -- A watch that starts inside an instance has missed the entry into it.
    if entries and not M.events.PLAYER_ENTERING_WORLD then D.NoteInstance() end
    Want("PLAYER_ENTERING_WORLD", entries, World)
    Want("PLAYER_SPECIALIZATION_CHANGED", roles or remoteSpecs, SpecChanged, not remoteSpecs and "player" or nil)
    Want("INSPECT_READY", remoteSpecs, D.RemoteSpecReady)
    Want("ZONE_CHANGED_NEW_AREA", possible, World)
    Want("UI_SCALE_CHANGED", possible, D.PlaceWindows)
    Want("DISPLAY_SIZE_CHANGED", possible, D.PlaceWindows)
    Want("GROUP_ROSTER_UPDATE", (possible and M.load.group) or (shown and D.WantsGroupDetails())
        or threat or M.autoInspectSpecs or M.remoteSpecs or possible and WantsRaidRows(c), Roster)
    local mythic = D.WantsMythicEvents()
    Want("CHALLENGE_MODE_START", mythic, D.MythicStart)
    Want("CHALLENGE_MODE_COMPLETED", mythic, D.MythicEnd)
    Want("DAMAGE_METER_COMBAT_SESSION_UPDATED", data, SessionUpdated)
    Want("DAMAGE_METER_CURRENT_SESSION_UPDATED", shown, CurrentUpdated)
    Want("DAMAGE_METER_RESET", true, Reset) -- A hidden window still holds its picked fight.
    Want("ENCOUNTER_START", shown, Encounter)
    Want("ENCOUNTER_END", shown or M.inEncounter or M.overlays, Encounter)
    Want("ADDON_RESTRICTION_STATE_CHANGED", shown, Restriction)
end

-- Visibility: Edit Mode (out of combat) and the options preview of All windows
-- force every configured window; the preview of one window shows that window
-- (Preview.lua S.DamageMeterPreview). Otherwise each window follows its own
-- load conditions. Mouseover keeps windows shown and fades them (see D.ApplyHover).
function D.EvaluateVisibility()
    local c = M.config
    -- A window's preview ends with the window (a lower window count).
    if M.preview ~= true and M.preview and M.preview > c.windowCount then M.preview = false end
    M.forced = M.preview == true or (S.editMode == true and not M.inCombat)
    D.ReadLoadConditions()
    local any = false
    for i = 1, D.MAX do
        local win = D.windows[i]
        local show, prepareCombat = false, false
        local previewed = i <= c.windowCount and (M.preview == true or M.preview == i)
        if previewed then show = true elseif i <= c.windowCount then show, prepareCombat = D.WindowLoadState(i) end
        if show and not win then
            win = D.EnsureWindow(i)
            D.SyncWindow(win)
        end
        if win then
            win.previewed = previewed
            D.SetShown(win, show)
            D.ApplyMouse(win)
            if (show or prepareCombat) and not M.forced and not M.inCombat and M.available then
                if win.styleGen ~= M.styleGen then D.StyleWindow(win) end
                D.PrepareRows(win)
            end
        end
        any = any or show
    end
    local wasShown = M.anyShown
    M.anyShown = any
    if any and not wasShown and not M.inEncounter then M.inEncounter = D.EncounterActive() end
    if any and not wasShown then D.SnapshotIdentities() elseif not any then D.ClearIdentities() end
    D.UpdateEvents()
    if not D.HasDirtyVisible() then D.CancelPaint() end
    D.UpdateTimer()
    D.SyncClock()
end

function M:Enable()
    local ctx = self.context
    paintJob, clockJob = ctx:Coalesce(.1, D.DeferredPaint), ctx:Coalesce(1, D.ClockTick)
    D.paintJob, D.clockJob = paintJob, clockJob
    D.timerJob, D.lateJob = ctx:Coalesce(.1, D.TimerTick), ctx:Coalesce(.5, LateRepaint)
    if D.THREAT then D.ThreatEnable(ctx) end
    M.inCombat, M.inEncounter = NS.IsCombatLocked(), D.EncounterActive()
    M.preview, M.pendingWrites, M.lastDuration, M.nextPaint = false, nil, nil, nil
    D.SessionTypes()
    D.TrackUIVisibility()
    self:Refresh()
    -- Deferred startup can follow the first world entry; apply that login's
    -- role once here when its event has already passed. Reload keeps picks.
    if NS.startingModules and NS.loginKind == "login" and not roleLoginApplied then
        ctx:After(0, ApplyLoginRole)
    else
        D.NoteRole()
    end
end

-- The meter hotkey can also hide the QoL action tracker. Its export repaints
-- the tracker, so it is called only when the answer changes, not on every
-- refresh (each slider tick of a meter setting).
local historyPushed
local historyAnchor
function S.GetActionTrackerMeterAnchor() return historyAnchor end

local function SyncHistoryAnchor(anchor)
    if historyAnchor == anchor then return end
    historyAnchor = anchor
    if S.RefreshActionTrackerMeterAnchor then S.RefreshActionTrackerMeterAnchor() end
end

local function SyncHistoryVisibility()
    local hidden = M.active and M.config.toggleHistory and M.sessionHidden or false
    if hidden == historyPushed or not S.SetActionTrackerSessionHidden then return end
    historyPushed = hidden
    S.SetActionTrackerSessionHidden(hidden)
end

function M:Refresh()
    local c = self.config
    local raid = IsInRaid()
    self.inRaid = Public(raid) and raid == true
    NS.HostBridge.WatchIconSkins("damageMeter", c.iconSkin ~= "CUSTOM")
    SyncHistoryVisibility()
    D.InvalidateTargets()
    -- Blizzard's own meter UI stays hidden (reversible CVar; the data API keeps
    -- working) and MSUF's mover for it steps aside while this module is active.
    self.context:CVar("damageMeterEnabled", 0)
    S.SuppressHostElement(self.id, HOST_KEY, true)
    M.styleGen = M.styleGen + 1
    D.BuildStyle()
    M.available, M.reason = S.DamageMeterAvailability()
    for i = 1, c.windowCount do
        local win = D.EnsureWindow(i)
        local layer = c["w" .. i .. "Layer"]
        local restored = S.ApplyOwnedLayer(win.frame, layer)
        S.ApplyOwnedChildLayer(win.body, win.frame, layer, 1, restored)
        S.ApplyOwnedChildLayer(win.header, win.frame, layer, 3, restored)
        S.ApplyOwnedChildLayer(win.border, win.frame, layer, 10, restored)
        S.ApplyOwnedChildLayer(win.grip, win.frame, layer, 12, restored)
        if win.panel then S.ApplyOwnedChildLayer(win.panel, win.frame, layer, 5, restored) end
        D.PrepareEntrance(win)
        D.SyncWindow(win)
    end
    SyncHistoryAnchor(D.windows[1] and D.windows[1].header)
    D.HideTip()
    D.EvaluateVisibility()
    D.StyleTimer()
    D.SnapshotIdentities()
    D.MarkAll()
    D.PaintDirty()
end

-- Frames are kept and reused by the next Enable.
function M:Disable()
    D.ClearDeaths()
    SyncHistoryAnchor(nil)
    CloseAnalyses()
    D.UntrackUIVisibility()
    NS.HostBridge.WatchIconSkins("damageMeter", false)
    M.sessionHidden = nil
    D.ClearIdentities()
    D.ClearRemoteSpecs()
    SyncHistoryVisibility()
    D.StopClock()
    D.CancelPaint()
    D.CancelReport()
    D.HideTypeMenu()
    M.preview, M.pendingWrites, M.forced, M.anyShown, M.inCombat, M.inEncounter, M.nextPaint = false, nil, false, false, false, false, nil
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win then
            D.CloseBreakdown(win, true)
            win.targetCache = nil
            D.ClearTarget(win)
            win.shown, win.hover, win.previewed, win.cfgType = false, false, false, nil
            D.StopEntrance(win)
            win.frame:Hide()
        end
    end
    D.SyncWatch()
    D.HideTip()
    if M.timerFrame then M.timerFrame:Hide() end
    S.SuppressHostElement(self.id, HOST_KEY, false)
    for event in pairs(M.events) do
        M.events[event], M.eventUnits[event] = nil, nil
        self.context:RemoveEvent(event)
    end
    M.threatOn = false
end

local movers
local function Movers()
    if movers then return movers end
    movers = {}
    local label = S.BlizzardText("DAMAGE_METER_LABEL", "Damage meter")
    for i = 1, D.MAX do
        local index, keys = i, D.KEYS[i]
        movers[i] = {
            openSettings = function() return NS.Menu.OpenMeterWindow(index) end,
            elementID = "window" .. i, label = format("%s %d", label, i), point = "BOTTOMRIGHT", order = 900 + i,
            xKey = keys.X, yKey = keys.Y,
            getFrame = function()
                local win = D.windows[index]
                return win and win.frame
            end,
            isEnabled = function() return index <= M.config.windowCount end,
            -- On release the moved window anchors to the screen. Begin at its
            -- visible corner and keep its old anchor in the undo state.
            capture = function(origin)
                local win = D.windows[index]
                if not win or not D.AnchorParent(index) then return end
                local x, y = D.ScreenOffsets(win.frame)
                if x then origin[keys.X], origin[keys.Y] = x, y end
            end,
            move = function(_, _, request)
                local win = D.windows[index]
                if win and (request.deltaX or 0) == 0 and (request.deltaY or 0) == 0 and D.AnchorParent(index) then
                    D.PlaceWindow(win)
                    return true
                end
            end,
            moveValues = { [keys.AnchorWindow] = 1 },
            resetKeys = { keys.AnchorWindow },
            historyKeys = { keys.Width, keys.Height, keys.Scale, keys.AnchorWindow },
            extraControls = {
                { id = "width", label = "Width", kind = "number", min = 150, max = 900, step = 1,
                    get = function() return S.Config("damageMeter")[keys.Width] end,
                    set = function(value) return S.Set("damageMeter", keys.Width, value) end },
                { id = "height", label = "Height", kind = "number", min = 50, max = 900, step = 1,
                    get = function() return S.Config("damageMeter")[keys.Height] end,
                    set = function(value) return S.Set("damageMeter", keys.Height, value) end },
                { id = "scale", label = "Scale %", kind = "number", min = 50, max = 200, step = 5,
                    get = function() return S.Config("damageMeter")[keys.Scale] end,
                    set = function(value) return S.Set("damageMeter", keys.Scale, value) end },
            },
        }
    end
    movers.timer = {
        openSettings = function() return NS.Menu.OpenMeterWindow("timer") end,
        label = "Combat timer", point = "CENTER", order = 906, xKey = "timerX", yKey = "timerY",
        getFrame = function() return M.timerFrame end,
        isEnabled = function() return M.config.combatTime and M.config.timer == true and M.config.timerAnchor == 1 end,
        historyKeys = { "timerSize" },
        extraControls = {
            { id = "size", label = "Text size", kind = "number", min = 10, max = 40, step = 1,
                get = function() return S.Config("damageMeter").timerSize end,
                set = function(value) return S.Set("damageMeter", "timerSize", value) end },
        },
    }
    return movers
end
function M:RegisterMovers()
    local list = Movers()
    for i = 1, D.MAX do S.RegisterOwnedMover(self.id, list[i].elementID, list[i]) end
    S.RegisterOwnedMover(self.id, "timer", list.timer)
end

function S.ToggleDamageMeterViews()
    if not M.active then return false end
    M.sessionHidden = not M.sessionHidden
    D.EvaluateVisibility()
    D.UpdateTimer()
    D.MarkAll()
    D.RequestPaint()
    SyncHistoryVisibility()
    return true
end

S.Install("damageMeter", M)
