local _, P = ...
local NS, S = P.NS, P.Suite
-- Current and Overall listen to sessionID 0, pinned windows to their own ID.
-- Coalesce dirty data at refreshRate in combat or 0.1 s outside it. A separate timer advances visible clocks.
-- Combat end paints once and again after 0.5 s because declassification can lag the regen edge.
local D = P.DamageMeter
local M = D.M
-- Window.lua D.SyncWatch keeps this table for the lifetime of the meter.
local watchTypes = M.watchTypes
local paintWindows = D.windows
local IN_COMBAT = { inCombat = true }
-- The session event storm (22,487 in 60 s of the 2026-10-07 raid trace, 375
-- per second) reaches SessionUpdated straight from its own frame, without
-- the Dispatch per event (options.direct, MSUF_Suite_Modules/Runtime.lua).
local DIRECT = { inCombat = true, direct = true, single = true }
local Public = S.Public
local IsSecret = NS.IsSecret
local max, format = math.max, string.format
local HOST_KEY = "external:msuf.blizzard:damagemeter"
local WHITE = "Interface\\Buttons\\WHITE8X8"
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

-- While all shown windows are dirty and a paint is pending, mute session
-- updates. Paint reads fresh data. Restore events and invalidate targets
-- before any window paints or the request clears.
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

-- Coalesced jobs keep one timer in flight per paint, clock, tenths and
-- late repaint. Clear forgets the request and a new one reuses the tick.
-- Paint and clock jobs stay local for the per-event paths.
local paintJob, clockJob, pendingSecond
function D.CancelPaint()
    if pendingSecond then
        -- A zero-delay tick must never serve the next regular refresh.
        pendingSecond = nil
        paintJob:Cancel()
    elseif paintJob then
        paintJob:Clear()
    end
    D.ResumeSessionUpdates()
end

local function PaintBatch(c, scheduled)
    -- A batch may contain several windows showing the same meter/session.
    -- Reuse that one API snapshot only within this paint pass; session data
    -- can change before the next event, and breakdowns fetch their own source.
    local batch
    for i = 1, c.windowCount do
        local win = paintWindows[i]
        if win and win.shown and win.dirty and not win.faded then
            if not batch then
                batch = (M.paintBatch or 0) + 1
                M.paintBatch = batch
            end
            local previous
            if not win.bd.open then
                for j = 1, i - 1 do
                    local candidate = paintWindows[j]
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
    if scheduled and not batch then return end
    D.UpdateTimers()
    if M.inCombat or M.inEncounter then M.nextPaint = GetTime() + max(.2, c.refreshRate) end
end

function D.PaintDirty()
    D.CancelPaint()
    PaintBatch(M.config)
end

-- Mouseover-only windows retain dirty data while faded. There is no data
-- timer unless a dirty window can actually be painted.
function D.HasDirtyVisible()
    if not M.anyShown then return false end
    for i = 1, M.config.windowCount do
        local win = paintWindows[i]
        if win and win.shown and win.dirty and not win.faded then return true end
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

-- Never carry a session snapshot across frames. Same-meter windows,
-- previews and breakdowns keep the normal batch.
local function CombatList(win)
    return win.shown and not win.faded and not win.previewed and win.meterType ~= D.THREAT
        and not win.bd.open and not win.bd.own and not win.ownSpells
end

function D.DeferredPaint()
    D.ResumeSessionUpdates()
    if pendingSecond then
        local first, second = paintWindows[1], pendingSecond
        pendingSecond = nil
        if second.shown and second.dirty and not second.faded then
            S.Dispatch(NS.Finish, D.Paint, second)
        end
        -- New data for the first list belongs to the regular deadline.
        if first and first.dirty then D.RequestPaint() end
        D.UpdateTimers()
    elseif M.anyShown then
        local c = M.config
        if M.inCombat and c.windowCount == 2 and not M.forced then
            local first, second = paintWindows[1], paintWindows[2]
            if first and first.dirty and second and second.dirty and first.meterType ~= second.meterType
                and CombatList(first) and CombatList(second) then
                M.nextPaint = GetTime() + max(.2, c.refreshRate)
                pendingSecond = second
                paintJob.delay = 0
                paintJob:Request()
                S.Dispatch(NS.Finish, D.Paint, first)
                return
            end
        end
        PaintBatch(c, true)
    end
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

-- Only out of combat do all public events invalidate hover targets.
-- Combat drops unwatched types before reading the session ID and checks
-- registration only when a matching update could change a window.
-- A pending paint can mute events only once every visible meter is dirty.
SessionUpdated = function(frame, event, meterType, sessionID)
    if IsSecret(meterType) then return end
    local heard = watchTypes[meterType]
    if not M.inCombat and not M.inEncounter then
        if not M.active or not frame.callbacks[event] or IsSecret(sessionID) then return end
        D.InvalidateTargets()
        if not heard or not heard[sessionID] then return end
    elseif not heard or IsSecret(sessionID) or not heard[sessionID] or not M.active or not frame.callbacks[event] then return end
    local dirty, clean = false, false
    for i = 1, M.config.windowCount do
        local win = paintWindows[i]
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
    local dirty, watch = false, false
    for i = 1, self.config.windowCount do
        local win = D.windows[i]
        if win and win.shown and not win.sessionID and not win.overall and win.meterType ~= D.THREAT then
            if win.damageTarget then
                D.ClearTarget(win)
                if not win.faded then watch = true end
                D.CloseBreakdown(win, true)
                D.UpdateTitle(win)
            end
            win.dirty, dirty = true, true
        end
    end
    if watch then D.SyncWatch() end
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
    local pins, targets = false, false
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win then
            if win.sessionID then
                D.ApplySession(win, SESSION.CURRENT, nil, nil, true)
                if win.shown and not win.faded then pins = true end
            else
                if win.damageTarget and win.shown and not win.faded then targets = true end
                D.ClearTarget(win)
            end
            if win.shown then D.UpdateTitle(win) else win.titleText = nil end
            D.CloseBreakdown(win, true)
            win.offset, win.timerSecond, win.dirty = 0, false, true
        end
    end
    if pins or targets then D.SyncWatch() end
    if pins and M.inCombat then D.SyncClock() end
    M.lastDuration = nil
    if M.expireOnly then D.UpdateEvents() end
    D.HideTip()
    D.PaintDirty()
end
local Want
local function CombatStart(_, event)
    -- World calls directly to restore combat tracking, even without a visible meter.
    if event and M.expireOnly then
        D.ClearPins(true)
        M.expireOnly = false
        Want("PLAYER_REGEN_DISABLED", false)
        return
    end
    D.ClearDeaths()
    D.InvalidateTargets()
    M.inCombat = true
    CloseAnalyses()
    M.combatStart = GetTime()
    M.nextPaint = nil
    M.preview = false
    local watch = D.ClearPins(true)
    if M.overlays then watch = D.CombatMeters(true) or watch end
    if watch then D.SyncWatch() end
    D.HideTip()
    D.EvaluateVisibility()
    D.MarkAll()
    D.PaintDirty()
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
    D.RefreshSessionIdentities(true)
    D.PruneRemoteSpecs()
    CloseBlocked()
    D.MarkAll()
    D.PaintDirty()
end
local flushingPicks -- SetMany refreshes synchronously while Overall may still be restricted.
local function CombatEnd(self, event)
    D.InvalidateTargets()
    if M.role == false then D.RoleChanged(self, event) end -- Include deferred role picks in this flush.
    M.inCombat = false
    -- Freeze the floating timer at its combat clock for tenths, otherwise at session duration.
    local clock = M.config.timerDecimals and M.combatStart and GetTime() - M.combatStart
    M.lastDuration = clock or D.Duration(D.CURRENT) or M.lastDuration
    D.StopClock()
    D.CancelPaint()
    M.nextPaint = nil
    if M.overlays then D.CombatMeters(false) end
    CloseBlocked()
    flushingPicks = true
    local refreshed = D.FlushWrites()
    flushingPicks = false
    if not refreshed then
        D.EvaluateVisibility()
        D.MarkAll()
        D.PaintDirty()
    end
    D.RequestLateRepaint()
end
local function Encounter(self, event, _, _, _, _, success)
    D.InvalidateTargets()
    if event == "ENCOUNTER_START" then
        M.inEncounter = true
        D.ClearPins()
        if M.load.boss then D.EvaluateVisibility() end
    elseif event == "ENCOUNTER_END" then
        M.inEncounter, M.nextPaint = false, nil
        if M.overlays then D.EncounterEnded(success) end
        if M.load.boss then
            D.EvaluateVisibility()
        elseif not M.anyShown then
            D.UpdateEvents()
        end
        if not M.inCombat and D.lateJob then D.RequestLateRepaint() end
    end
    D.MarkAll()
    D.RequestPaint()
end
local roleLoginApplied = false
local function ApplyLoginRole()
    if roleLoginApplied then return end
    roleLoginApplied = true
    if D.WantsRoleMeters() then D.ApplyRoleMeters() end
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
    elseif M.role == false then D.RoleChanged() end
    D.EvaluateVisibility(true)
    D.PruneRemoteSpecs()
    D.MarkAll()
    D.RequestPaint()
end
local function LevelChanged()
    M.available, M.reason = S.DamageMeterAvailability()
    if not M.available then return end
    D.EvaluateVisibility(true)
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
    D.PruneRemoteSpecs()
    if M.threatOn then D.ThreatRosterChanged() end
    local groupMode = M.load.group
    if groupMode or resized and not M.inCombat then D.EvaluateVisibility(true)
    else D.SnapshotIdentities() end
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
        if not M.meterShown then return D.RefreshSessionIdentities(true) end
        D.InvalidateTargets()
        if not M.inCombat then CloseBlocked() D.RefreshSessionIdentities(true) end
        D.MarkAll()
        D.RequestPaint()
    end
end

-- unit: a C-side unit filter. It is fixed when an event is registered, so a
-- different filter registers the event again.
Want = function(event, on, handler, unit)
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
        D.EvaluateVisibility(false, true)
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
local function StopReleaseWatch() Want("ADDON_RESTRICTION_STATE_CHANGED", false) end
local function StopPartyWatches()
    Want("GROUP_ROSTER_UPDATE", false)
    StopReleaseWatch()
end
-- Faded meters still follow the session. Keep combat end even if Edit Mode or preview stops forcing windows.
function D.UpdateEvents()
    local c = M.config
    local possible = M.forced or M.preview or M.load.possible
    local clock = possible or (c.combatTime and c.timer)
    local threat = M.anyShown and D.THREAT ~= nil and D.ThreatShown()
    local shown, data, prepare = false, false, false
    local windows, any, scan = D.windows, M.anyShown, M.pullWindows
    local count = (any or scan) and c.windowCount or 0
    for i = 1, count do
        local win = windows[i]
        if win and win.shown and win.meterType ~= D.THREAT then
            if any then shown, data = true, data or not win.faded end
            if data and (prepare or not scan) then break end
        -- A hidden window or an active threat overlay can switch to damage on the next pull.
        elseif win and win.pullShown and not prepare and D.damageTypes[D.PullMeter(win)] then
            prepare = true
            if not any or data then break end
        end
    end
    local bossHidden = D.BossHidden()
    local party = (prepare or bossHidden or (shown and not M.load.group)) and D.WantsGroupDetails()
    M.dataVisible, M.meterShown, M.prepareParty = data, shown, prepare and party
    local remoteSpecs = D.TrackRemoteSpecs(M.available and c.iconStyle == D.ICON.SPEC and M.preview ~= true
        and (shown or bossHidden or (M.load.combat and not M.sessionHidden)))
    WantThreat(threat)
    local track = D.Overlays(possible) or clock or M.compareOpen
    M.expireOnly = not track and D.HasExpiringSelection()
    Want("PLAYER_REGEN_DISABLED", track or M.expireOnly, CombatStart)
    Want("PLAYER_REGEN_ENABLED", clock or M.inCombat, CombatEnd)
    local roles = D.WantsRoleMeters()
    local entries = clock or roles or M.compareOpen or c.instanceReset
    -- A watch that starts inside an instance has missed the entry into it.
    if entries and not M.events.PLAYER_ENTERING_WORLD then D.NoteInstance() end
    Want("PLAYER_ENTERING_WORLD", entries, World)
    Want("PLAYER_SPECIALIZATION_CHANGED", roles or remoteSpecs, SpecChanged, not remoteSpecs and "player" or nil)
    -- Each new watch compares against the role at its start, including same-role spec changes.
    if roles then
        if M.role == nil then D.NoteRole() end
    elseif M.role ~= nil then M.role, M.loginPicks = nil, nil end
    Want("ACTIVE_COMBAT_CONFIG_CHANGED", roles and NS.Client.isForever, D.RoleChanged)
    Want("INSPECT_READY", remoteSpecs, D.RemoteSpecReady)
    Want("ZONE_CHANGED_NEW_AREA", possible, World)
    Want("PLAYER_LEVEL_CHANGED", not M.available, LevelChanged)
    Want("UI_SCALE_CHANGED", possible, D.PlaceWindows)
    Want("DISPLAY_SIZE_CHANGED", possible, D.PlaceWindows)
    local roster = possible and M.load.group or party or threat or M.autoInspectSpecs or M.remoteSpecs or possible and WantsRaidRows(c)
    -- A temporary target loss can leave only threat showing. A release must invalidate the retained snapshot.
    local held = any and not shown and not M.prepareParty and D.HasIdentities()
    M.stopIdentityWatch = held and (roster and StopReleaseWatch or StopPartyWatches)
    Want("GROUP_ROSTER_UPDATE", roster or held, Roster)
    local mythic = D.WantsMythicEvents()
    Want("CHALLENGE_MODE_START", mythic, D.MythicStart)
    Want("CHALLENGE_MODE_COMPLETED", mythic, D.MythicEnd)
    Want("DAMAGE_METER_COMBAT_SESSION_UPDATED", data, SessionUpdated)
    Want("DAMAGE_METER_CURRENT_SESSION_UPDATED", shown, CurrentUpdated)
    Want("DAMAGE_METER_RESET", true, Reset) -- A hidden window still holds its picked fight.
    Want("ENCOUNTER_START", shown or M.load.boss, Encounter)
    Want("ENCOUNTER_END", shown or M.inEncounter or M.overlays or M.load.boss, Encounter)
    Want("ADDON_RESTRICTION_STATE_CHANGED", shown or M.prepareParty or (held and not M.inCombat), Restriction)
end

-- Edit Mode and preview can force windows. Mouseover keeps windows shown and fades them.
function D.EvaluateVisibility(refreshParty, targetChanged)
    local c, any, pulls, hadData, wasPreparing, journal = M.config, false, false, M.dataVisible, M.prepareParty
    if M.preview ~= true and M.preview and M.preview > c.windowCount then M.preview = false end
    M.forced = M.preview == true or (S.editMode == true and not M.inCombat)
    D.ReadLoadConditions()
    M.partySeeded = false
    for i = 1, D.MAX do
        local win, show, prepareCombat = D.windows[i], false, false
        local previewed = i <= c.windowCount and (M.preview == true or M.preview == i)
        if previewed then show = true elseif i <= c.windowCount then show, prepareCombat = D.WindowLoadState(i) end
        if i == M.mapIndex then
            M.mapTab:SetShown(show and not M.forced and not previewed)
            if M.mapClosed and not M.forced and not previewed then show, prepareCombat = false, false end
        end
        if show and not win then
            win = D.EnsureWindow(i)
            journal = D.SyncWindow(win, journal)
        end
        if win then
            win.pullShown = prepareCombat and c.combatDetails and (not show or D.THREAT ~= nil) and not win.ownSpells
            win.previewed, pulls = previewed, pulls or win.pullShown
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
    if M.mapIndex then
        local win = D.windows[M.mapIndex]
        S.MinimapDock.SetMeterFooter(M.mapBelow and win and win.shown and win.frame or nil)
    end
    M.anyShown, M.pullWindows = any, pulls
    if any and not wasShown and not M.inEncounter and not M.load.boss then M.inEncounter = D.EncounterActive() end
    D.UpdateEvents()
    local opened, refresh = M.dataVisible and not hadData, refreshParty and not M.partySeeded
    if not M.prepareParty and (not any and not D.BossHidden() or refresh and not M.meterShown and not M.inCombat) then D.ClearIdentities()
    elseif refresh then D.RefreshSessionIdentities()
    elseif (opened or any and not wasShown) and not M.partySeeded then D.SeedIdentities(true)
    elseif M.prepareParty and not (wasPreparing or M.partySeeded) then D.SeedIdentities(targetChanged and M.load.hasTarget) end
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
    -- Deferred startup missed world entry. Let the login callback read the role once after Enable.
    local login = NS.startingModules and NS.loginKind == "login" and not roleLoginApplied
    if login then M.role = false end
    self:Refresh()
    if login then ctx:After(0, ApplyLoginRole) end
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
    local c, raid = self.config, IsInRaid()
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
    D.SyncMapDock()
    local journal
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
        journal = D.SyncWindow(win, journal)
    end
    SyncHistoryAnchor(D.windows[1] and D.windows[1].header)
    D.HideTip()
    D.EvaluateVisibility(not flushingPicks or not D.HasIdentities())
    D.StyleTimer()
    D.MarkAll()
    D.PaintDirty()
end

-- Frames are kept and reused by the next Enable.
function M:Disable()
    D.ClearMapDock()
    D.ClearDeaths()
    SyncHistoryAnchor(nil)
    CloseAnalyses()
    D.UntrackUIVisibility()
    NS.HostBridge.WatchIconSkins("damageMeter", false)
    M.sessionHidden, M.overlaid, M.expireOnly = nil, false, false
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
            win.shown, win.hover, win.previewed, win.cfgType, win.overlay = false, false, false, nil, nil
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
    M.threatOn, M.role, M.loginPicks, M.prepareParty, M.pullWindows = false, nil, nil, false, false
end

local movers
local function MoverNumber(key, id, label, min, max, step)
    return { id = id, label = label, kind = "number", min = min, max = max, step = step,
        get = function() return S.Config("damageMeter")[key] end,
        set = function(value) return S.Set("damageMeter", key, value) end }
end
local function Movers()
    if movers then return movers end
    movers = {}
    local label = S.BlizzardText("DAMAGE_METER_LABEL", "Damage meter")
    for i = 1, D.MAX do
        local index, keys = i, D.KEYS[i]
        movers[i] = {
            openSettings = function() return NS.Menu.OpenMeterWindow(index) end,
            anchorTarget = true, elementID = "window" .. i, label = format("%s %d", label, i), point = "BOTTOMRIGHT", order = 900 + i,
            xKey = keys.X, yKey = keys.Y,
            getFrame = function() local win = D.windows[index] return win and win.frame end,
            isEnabled = function() return index <= M.config.windowCount end,
            offsetKeys = function() if index == M.mapIndex then return keys.MapX, keys.MapY end end,
            -- Only a meter-to-meter anchor detaches on release.
            capture = function(origin)
                local win = D.windows[index]
                if index == M.mapIndex then return D.CaptureMapPosition(win, keys, origin) end
                if not win or not D.AnchorParent(index) then return end
                local x, y = D.ScreenOffsets(win.frame)
                if x then origin[keys.X], origin[keys.Y] = x, y end
            end,
            move = function(x, y, request)
                local win = D.windows[index]
                if win then return D.MoveWindow(win, keys, x, y, request) end
            end,
            moveValues = { [keys.AnchorWindow] = 1 }, resetKeys = { keys.AnchorWindow },
            historyKeys = { keys.Width, keys.Height, keys.Scale, keys.AnchorWindow, keys.MapX, keys.MapY },
            extraControls = {
                MoverNumber(keys.Width, "width", "Width", 150, 900, 1),
                MoverNumber(keys.Height, "height", "Height", 50, 900, 1),
                MoverNumber(keys.Scale, "scale", "Scale %", 50, 200, 5),
            },
        }
    end
    movers.timer = {
        openSettings = function() return NS.Menu.OpenMeterWindow("timer") end,
        label = "Combat timer", point = "CENTER", order = 906, xKey = "timerX", yKey = "timerY",
        getFrame = function() return M.timerFrame end,
        isEnabled = function() return M.config.combatTime and M.config.timer == true and M.config.timerAnchor == 1 end,
        historyKeys = { "timerSize" },
        extraControls = { MoverNumber("timerSize", "size", "Text size", 10, 40, 1) },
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
