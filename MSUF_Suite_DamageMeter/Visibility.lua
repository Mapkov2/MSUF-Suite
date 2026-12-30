local _, P = ...
local D, S = P.DamageMeter, P.Suite
local M = D.M
local NS = P.NS
local VISIBILITY, GROUP = D.VISIBILITY, NS.DamageMeterGroupCondition
local load = {}
M.load = load

-- Animate the whole Suite window once on reveal. No row, timer or paint
-- callback participates. The two translations cancel at the real anchor.
local function NewEntrance(frame)
    local group = frame:CreateAnimationGroup()
    local start = group:CreateAnimation("Translation")
    start:SetOrder(1)
    start:SetDuration(0)
    local motion = group:CreateAnimation("Translation")
    motion:SetOrder(2)
    motion:SetSmoothing("OUT")
    local fade = group:CreateAnimation("Alpha")
    fade:SetOrder(2)
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    fade:SetSmoothing("OUT")
    return { group = group, start = start, motion = motion, fade = fade }
end

function D.StopEntrance(win)
    local entry = win.entrance
    if entry and entry.group:IsPlaying() then entry.group:Stop() end
    if win.closing then
        win.closing = nil
        win.exitGroup:Stop()
    end
end

-- Prepare on configuration changes, even for a combat-only window.
function D.PrepareEntrance(win, config)
    local c = config or M.config
    local mode, speed = c.windowEntrance, c.windowEntranceSpeed or 100
    local entry = win.entrance
    if not mode or mode == 1 then
        if entry and entry.mode then
            D.StopEntrance(win)
            entry.mode = nil
        end
        return
    end
    -- A refresh can arrive while a newly opened window is still moving.
    if entry and entry.mode == mode and entry.speed == speed then return end
    if not entry then
        entry = NewEntrance(win.frame)
        win.entrance = entry
    else
        D.StopEntrance(win)
    end
    if entry.mode ~= mode then
        local dx = mode == 5 and -9 or mode == 6 and 9 or 0
        local dy = mode == 3 and 9 or mode == 4 and -9 or 0
        entry.start:SetOffset(-dx, -dy)
        entry.motion:SetOffset(dx, dy)
        entry.mode = mode
    end
    if entry.speed ~= speed then
        local duration = .18 * 100 / speed
        entry.motion:SetDuration(duration)
        entry.fade:SetDuration(duration)
        entry.speed = speed
    end
    return true
end

function D.PlayEntrance(win)
    if win.entrance and win.entrance.mode and win.shown and not win.closing and not M.forced
        and not win.previewed and win.hudAlpha == 1 then
        win.entrance.group:Play()
    end
end

-- Only the window selected on the minimap has a tab. Its session state is
-- independent of the global hotkey, load conditions and saved coordinates.
local function ToggleDocked(hidden)
    M.mapClosed = hidden
    M.mapTab.fill:SetColorTexture(.08, .08, .1, hidden and .72 or 1)
    D.EvaluateVisibility()
    if not hidden then D.RequestPaint() end
end

local function NewExit(win)
    local group = win.frame:CreateAnimationGroup()
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetSmoothing("IN")
    local motion = group:CreateAnimation("Translation")
    motion:SetSmoothing("IN")
    group:SetScript("OnFinished", function()
        if not win.closing then return end
        win.closing = nil
        if D.windows[M.mapIndex] == win then ToggleDocked(true) end
    end)
    win.exitGroup, win.exitFade, win.exitMotion = group, fade, motion
end

local function ClickMapTab()
    local win = D.windows[M.mapIndex]
    if not win or M.forced or win.previewed or M.sessionHidden then return end
    if M.mapClosed then return ToggleDocked(false) end
    if not win.shown then return end
    if win.closing then
        D.StopEntrance(win)
        return
    end
    local entry = win.entrance
    if not entry or not entry.mode or win.faded or win.hudAlpha ~= 1 then return ToggleDocked(true) end
    D.StopEntrance(win)
    if not win.exitGroup then NewExit(win) end
    local duration = 18 / entry.speed
    win.exitFade:SetDuration(duration)
    win.exitMotion:SetDuration(duration)
    win.exitMotion:SetOffset(entry.mode == 5 and 9 or entry.mode == 6 and -9 or 0,
        entry.mode == 3 and -9 or entry.mode == 4 and 9 or 0)
    win.closing = true
    win.exitGroup:Play()
end

local function TabHover(hover)
    local dock, win = S.MinimapDock, M.mapWindow
    if not win or dock.tabHovered == hover then return end
    dock.tabHovered, win.mapHover = hover, hover
    if dock.tabHover then dock.tabHover(M.mapTab, hover) end
    -- Leaving the tab must not cancel a mouseover window's pending close.
    if M.active and win.shown and not win.closing then D.ApplyHover(win) end
end
local function EnterTab() TabHover(true) end
local function LeaveTab() TabHover(nil) end

local function NewMapTab(map)
    local tab = S.CreateFrame("Button", nil, map)
    tab:Hide()
    tab:RegisterForClicks("LeftButtonUp")
    tab:SetScript("OnClick", ClickMapTab)
    tab:SetScript("OnEnter", EnterTab)
    tab:SetScript("OnLeave", LeaveTab)
    tab:SetScript("OnHide", LeaveTab)
    tab.fill = S.CreateTexture(tab, nil, "BACKGROUND")
    tab.fill:SetAllPoints(tab)
    tab.fill:SetColorTexture(.08, .08, .1, 1)
    local glow = S.CreateTexture(tab, nil, "HIGHLIGHT")
    glow:SetAllPoints(tab)
    glow:SetColorTexture(1, .84, .54, .24)
    for i = 1, 3 do
        local bar = S.CreateTexture(tab, nil, "ARTWORK")
        bar:SetSize(2, 2 + i * 2)
        bar:SetPoint("CENTER", tab, "CENTER", 3 * (i - 2), i - 2)
        bar:SetColorTexture(.94, .81, .59, 1)
    end
    return tab
end

function D.ClearMapDock()
    if not M.mapIndex then return end
    local win = M.mapWindow
    LeaveTab()
    if win then D.StopEntrance(win) end
    M.mapTab:Hide()
    M.mapIndex, M.mapClosed, M.mapConfig = nil, nil, nil
    M.mapBelow, M.mapWindow, M.mapSide = nil, nil, nil
    S.MinimapDock.SetMeterFooter(nil)
end

function D.SyncMapDock()
    local dock = S.MinimapDock
    local index = dock and dock.meter
    -- Closing an earlier slot moves the window before the minimap setting
    -- catches up. Keep the same dock and tab through that first refresh.
    if index and index == M.mapIndex and M.mapWindow and M.mapWindow.index < index then
        index = M.mapWindow.index
        M.mapIndex = index
    end
    local map = index and index <= M.config.windowCount and dock.Anchor()
    if not map then return D.ClearMapDock() end
    if index == M.mapIndex and M.mapWindow == D.windows[index] and M.mapConfig == M.config and M.mapTab:GetParent() == map then return end
    D.ClearMapDock()
    M.mapIndex, M.mapConfig = index, M.config
    if not M.mapTab then M.mapTab = NewMapTab(map)
    elseif M.mapTab:GetParent() ~= map then M.mapTab:SetParent(map) end
    M.mapClosed = S.editMode and M.editClosedWindow and M.editClosedWindow == D.windows[index] or nil
    M.mapTab.fill:SetColorTexture(.08, .08, .1, M.mapClosed and .72 or 1)
end

function S.RefreshMinimapMeter()
    if not M.active or not M.style then return end
    D.SyncMapDock()
    D.PlaceWindows()
    D.EvaluateVisibility()
    D.RequestPaint()
end

-- HUD opacity is independent of the meter's own mouseover-only mode.
-- A dimmed meter keeps its session and rows; a hidden one stays at zero.
local hud = NS.HUDVisibility
function D.HUDHidden(win)
    return hud ~= nil and not M.forced and not win.previewed and hud.Factor("damageMeter", win.hover or win.mapHover) <= 0
end

function D.ApplyOpacity(win, hidden)
    local alpha = 1
    if hidden then
        alpha = 0
    elseif hud and not M.forced and not win.previewed then
        alpha = hud.Factor("damageMeter", win.hover or win.mapHover)
    end
    if win.hudAlpha ~= alpha then
        if win.entrance and alpha ~= 1 and not win.closing then D.StopEntrance(win) end
        win.hudAlpha = alpha
        win.frame:SetAlpha(alpha)
    end
end

if hud then
    hud.Register("damageMeter", function()
        if not M.active then return end
        for i = 1, M.config.windowCount do
            local win = D.windows[i]
            if win and win.shown then D.ApplyHover(win) end
        end
    end)
end

local function HasTarget()
    local exists = UnitExists("target")
    return S.Public(exists) and exists == true
end

function D.LoadTargetChanged()
    return HasTarget() ~= load.hasTarget
end

function D.WindowVisibility(index)
    return NS.DamageMeterWindowVisibility(M.config, D.KEYS[index].LoadVisibility)
end

-- Delves have their own visibility setting. Other scenarios follow the dungeon setting.
local Public = S.Public
local ZONES = { party = "HideDungeon", scenario = "HideDungeon", raid = "HideRaid", pvp = "HidePvP", arena = "HidePvP" }
local function ZoneKey()
    local inside, kind = IsInInstance()
    if not Public(inside) or not Public(kind) or not inside then return "HideWorld" end
    if kind == "scenario" then
        -- Blizzard's InstanceDifficulty asks C_DelvesUI too (Retail and Forever).
        local delve = C_DelvesUI.HasActiveDelve()
        if Public(delve) and delve == true then return "HideDelve" end
    end
    return ZONES[kind] or "HideWorld"
end

-- Reused between visibility transitions. Paints and hover changes consume
-- the event interest without rechecking game context.
function D.ReadLoadConditions()
    local c, wasBoss = M.config, load.boss
    load.possible, load.combat, load.group, load.target, load.boss = false, false, false, false, false
    for i = 1, c.windowCount do
        local keys, mode = D.KEYS[i], D.WindowVisibility(i)
        local group = c[keys.GroupCondition] or GROUP.ANY
        load[i] = mode
        if mode ~= VISIBILITY.NEVER then
            load.possible = true
            load.combat = load.combat or mode == VISIBILITY.COMBAT
            load.group = load.group or mode == VISIBILITY.GROUP or group ~= GROUP.ANY
            load.target = load.target or c[keys.RequireTarget] == true
        end
    end
    local boss = c.hideDuringBoss == true and load.possible
    if boss and not wasBoss and not M.inEncounter then M.inEncounter = D.EncounterActive() end
    load.boss = boss
    load.zone, load.grouped, load.hasTarget = nil, nil, false
    if not load.possible or M.forced or M.sessionHidden then return end
    load.zone = ZoneKey()
    if load.group then
        local grouped = IsInGroup()
        if S.Public(grouped) and type(grouped) == "boolean" then load.grouped = grouped end
    end
    if load.target then load.hasTarget = HasTarget() end
end

function D.BossHidden()
    return load.boss == true and M.inEncounter == true and not M.forced
end

function D.WindowLoadState(index)
    if M.forced then return true, false end
    local c, keys, mode = M.config, D.KEYS[index], load[index]
    if M.sessionHidden or D.BossHidden() or mode == VISIBILITY.NEVER then return false, false end
    if load.zone and c[keys[load.zone]] then return false, false end
    local group = c[keys.GroupCondition]
    if (mode == VISIBILITY.GROUP or group == GROUP.GROUP) and load.grouped ~= true then return false, false end
    if group == GROUP.SOLO and load.grouped ~= false then return false, false end
    if c[keys.RequireTarget] and not load.hasTarget then return false, false end
    if mode == VISIBILITY.COMBAT then
        return M.inCombat == true, not M.inCombat and M.available
    end
    if mode == VISIBILITY.OUT_OF_COMBAT then return not M.inCombat, false end
    -- The second result marks windows that will be shown on the next pull.
    return true, not M.inCombat and M.available
end

-- Remember a missed combat or encounter refresh without running a job while UIParent is hidden.
function D.RequestLateRepaint()
    if M.uiHidden then M.lateDue = true else D.lateJob:Request() end
end

-- This owned, eventless child follows UIParent's effective visibility.
-- Native OnShow/OnHide propagation keeps visibility queries off paint paths.
local function VisibilityChanged(frame)
    if not M.active then return end
    local hidden = not frame:IsVisible()
    if hidden == M.uiHidden then return end
    M.uiHidden = hidden
    for i = 1, M.config.windowCount do
        local win = D.windows[i]
        if win and win.shown then D.ApplyHover(win, true) end
    end
    D.SyncWatch()
    D.UpdateEvents()
    D.CancelPaint()
    D.UpdateTimer()
    D.SyncClock()
    if hidden then
        D.timerJob:Clear()
        M.lateDue = D.lateJob.pending
        D.lateJob:Clear()
        if D.threatJob then D.threatJob:Clear() end
    else
        D.RefreshSessionIdentities()
        if M.lateDue then
            M.lateDue = false
            D.lateJob:Request()
        end
        D.PaintDirty()
        D.SyncClock()
    end
end

function D.TrackUIVisibility()
    local frame = M.visibilityProbe
    if not frame then
        frame = S.CreateFrame("Frame", nil, UIParent)
        frame:EnableMouse(false)
        M.visibilityProbe = frame
    end
    frame:SetScript("OnShow", VisibilityChanged)
    frame:SetScript("OnHide", VisibilityChanged)
    M.uiHidden, M.lateDue = not frame:IsVisible(), false
end

function D.UntrackUIVisibility()
    local frame = M.visibilityProbe
    if not frame then return end
    frame:SetScript("OnShow", nil)
    frame:SetScript("OnHide", nil)
end

-- Edit Mode only flips M.forced (visibility, mouseover reveal, click-through, sample rows);
-- keep window style, layers and CVar state untouched across enter/exit transitions.
function M:OnEditModeChanged()
    -- Undo can rebind the map while Edit Mode is showing all windows.
    -- Restore the user's collapsed tab when leaving that temporary preview.
    if S.editMode then
        self.editClosedWindow = self.mapClosed and self.mapWindow or nil
    else
        if self.editClosedWindow and self.editClosedWindow == self.mapWindow then
            self.mapClosed = true
            self.mapTab.fill:SetColorTexture(.08, .08, .1, .72)
        end
        self.editClosedWindow = nil
    end
    D.HideTip()
    D.EvaluateVisibility()
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win and win.shown then D.ApplyHover(win) end
    end
    D.MarkAll()
    D.PaintDirty()
end
