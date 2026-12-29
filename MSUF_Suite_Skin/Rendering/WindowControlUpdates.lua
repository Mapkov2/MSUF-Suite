local _, NS = ...
local Safety, Policy, Chrome = NS.Safety, NS.WindowControlPolicy, NS.WindowControlChrome
local WindowControls, activeStates, SafeControls, IsCombat, RefreshHiddenClamps
local CanChangeFrameGeometry, EndMove, ApplyStoredPosition, SuspendPositionHook

function Policy.ResumePark(state, controlled)
    if state.minimized and (controlled or NS.IsCombatLocked()) and not NS.Client.IsGamepadUI() then
        Policy.HoldPark(state)
        return true
    end
    return not Policy.RestorePark(state)
end

function Policy.ParkClosed(state)
    state.minimized = false
    state.restore:Hide()
    NS.Registry.QueueJob(state.replayShow)
end

local function RefreshQueued()
    RefreshHiddenClamps()
    WindowControls.Refresh()
end

-- Counts the repaints of this session, none before the first.
local colorRevision
local function Recolor(state)
    state.colorRevision = colorRevision
    if state.name == "WorldMapFrame" or state.name == "BankFrame" then Chrome.RecolorGrip(state.grip) end
    if state.inventory then Chrome.RecolorControl(state.titleDrag) end
    if state.restore then Chrome.RecolorControl(state.restore) end
end

-- A window that was closed during a repaint catches up when it shows. Its
-- caption is painted by every layout.
function Chrome.CatchUpColors(state)
    if state.colorRevision ~= colorRevision then Recolor(state) end
end

local function RecolorMinimize()
    colorRevision = (colorRevision or 0) + 1
    for _, state in pairs(activeStates) do
        if SafeControls(state) then
            Recolor(state)
            Chrome.RecolorCaption(state)
        elseif IsCombat() then NS.CombatGate.RunOrDefer("windowControls:colors", RecolorMinimize) end
    end
end

-- Coalesce settings writes before repainting the visible windows.
local function OnThemeChanged(self, domain, key)
    if domain == "profile" or domain == "theme" and key == "look" then NS.Registry.QueueJob(RefreshQueued) end
    if domain ~= "theme" and domain ~= "color" and domain ~= "appearance" and domain ~= "profile"
        and domain ~= "windowAction" then return end
    NS.Registry.QueueJob(RecolorMinimize)
end

local function ResetScales()
    if IsCombat() then return false, "combat" end
    NS.DB.windowControls.scales = {}
    for _, state in pairs(WindowControls.states) do
        if state.fit then Chrome.LeaveFit(state) end
        if type(state.originalScale) == "number" and CanChangeFrameGeometry(state.frame) then
            WindowControls.SetScale(state.frame, state.originalScale)
        end
        state.customScale = false
    end
    RefreshHiddenClamps()
    WindowControls.Refresh()
    return true
end

local function FinishRestore(state)
    Policy.RestoreNativePosition(state)
    return true
end

local function ResetPositions()
    if IsCombat() then return false, "combat" end
    for _, state in pairs(WindowControls.states) do
        if state.moving then EndMove(state) end
        if state.fit then Chrome.LeaveFit(state) end
        if state.park then Policy.RestorePark(state) end
    end
    NS.DB.windowControls.positions = {}
    -- Blizzard's layout pass must not move panels back while they return
    -- to their native anchors. Each restore is its own boundary, so a failed
    -- one is reported and the layout hook always resumes.
    local failed = false
    SuspendPositionHook(true)
    for _, state in pairs(WindowControls.states) do
        if state.customPosition and not Safety.Dispatch(FinishRestore, state) then
            failed = true
        end
    end
    SuspendPositionHook(false)
    -- Reset returns to the selected look's default placement on Forever.
    for _, state in pairs(WindowControls.states) do
        if next(state.owners) then ApplyStoredPosition(state) end
    end
    WindowControls.Refresh()
    if failed then return false, "error" end
    return true
end

local function ResetLayout()
    if IsCombat() then return false, "combat" end
    local scaled = WindowControls.ResetScales()
    local moved = WindowControls.ResetPositions()
    return scaled and moved
end

function NS.BindWindowControlUpdates(controls, active, isSafe, combat, refreshClamps, changeGeometry, endMove, applyPosition, suspendHook)
    WindowControls, activeStates, SafeControls, IsCombat, RefreshHiddenClamps = controls, active, isSafe, combat, refreshClamps
    CanChangeFrameGeometry, EndMove, ApplyStoredPosition, SuspendPositionHook = changeGeometry, endMove, applyPosition, suspendHook
    controls.OnThemeChanged, controls.ResetScales = OnThemeChanged, ResetScales
    controls.ResetPositions, controls.ResetLayout = ResetPositions, ResetLayout
    NS.Registry.AddListener(controls, OnThemeChanged)
end
