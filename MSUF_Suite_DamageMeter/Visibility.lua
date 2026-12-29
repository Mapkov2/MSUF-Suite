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
    motion:SetDuration(.18)
    motion:SetSmoothing("OUT")
    local fade = group:CreateAnimation("Alpha")
    fade:SetOrder(2)
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    fade:SetDuration(.18)
    fade:SetSmoothing("OUT")
    return { group = group, start = start, motion = motion }
end

function D.StopEntrance(win)
    local entry = win.entrance
    if entry and entry.group:IsPlaying() then entry.group:Stop() end
end

-- Prepare on configuration changes, even for a combat-only window.
function D.PrepareEntrance(win)
    local mode = M.config.windowEntrance
    D.StopEntrance(win)
    if not mode or mode == 1 then return end
    local entry = win.entrance
    if not entry then
        entry = NewEntrance(win.frame)
        win.entrance = entry
    end
    if entry.mode ~= mode then
        local dy = mode == 3 and 9 or mode == 4 and -9 or 0
        entry.start:SetOffset(0, -dy)
        entry.motion:SetOffset(0, dy)
        entry.mode = mode
    end
end

function D.PlayEntrance(win)
    if win.entrance and win.shown and M.config.windowEntrance ~= 1 and not M.forced
        and not win.previewed and win.hudAlpha == 1 then
        win.entrance.group:Play()
    end
end

-- HUD opacity is independent of the meter's own mouseover-only mode.
-- A dimmed meter keeps its session and rows; a hidden one stays at zero.
local hud = NS.HUDVisibility
function D.ApplyOpacity(win, hidden)
    local alpha = 1
    if hidden then
        alpha = 0
    elseif hud and not M.forced and not win.previewed then
        alpha = hud.Factor("damageMeter", win.hover)
    end
    if win.hudAlpha ~= alpha then
        if win.entrance and alpha ~= 1 then D.StopEntrance(win) end
        win.hudAlpha = alpha
        win.frame:SetAlpha(alpha)
    end
end

if hud then
    hud.Register("damageMeter", function()
        if not M.active then return end
        for i = 1, M.config.windowCount do
            local win = D.windows[i]
            if win and win.shown then D.ApplyOpacity(win, win.faded) end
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
    local c = M.config
    load.possible, load.combat, load.group, load.target = false, false, false, false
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
    load.zone, load.grouped, load.hasTarget = nil, nil, false
    if not load.possible or M.forced or M.sessionHidden then return end
    load.zone = ZoneKey()
    if load.group then
        local grouped = IsInGroup()
        if S.Public(grouped) and type(grouped) == "boolean" then load.grouped = grouped end
    end
    if load.target then load.hasTarget = HasTarget() end
end

function D.WindowLoadState(index)
    if M.forced then return true, false end
    local c, keys, mode = M.config, D.KEYS[index], load[index]
    if M.sessionHidden or mode == VISIBILITY.NEVER then return false, false end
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
    D.HideTip()
    D.EvaluateVisibility()
    for i = 1, D.MAX do
        local win = D.windows[i]
        if win and win.shown then D.ApplyHover(win) end
    end
    D.MarkAll()
    D.PaintDirty()
end
