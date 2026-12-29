local _, NS = ...

-- Clean-room adapter for Blizzard's native 12.1 Damage Meter. Class-colored
-- StatusBar fills, text, icons, clicks, dropdowns, resize behavior, Edit Mode
-- ownership, and combat-session refreshes remain Blizzard-owned.
local DamageMeterSkin = {
    hookedWindows = setmetatable({}, { __mode = "k" }),
    hookedMeters = setmetatable({}, { __mode = "k" }),
}
NS.DamageMeterSkin = DamageMeterSkin

local Field = NS.Safety.Field
local Public = NS.Safety.Public
local HasMethod = NS.Safety.HasMethod
local Dispatch = NS.Safety.Dispatch
local Kit = NS.AdapterKit

local ROW_SPEC = {
    role = "card", shape = "continuous", radius = 4, inset = 0, listItem = true,
    allowImplicitProtected = true,
}
local SOURCE_WINDOW_SPEC = { role = "popup", radius = 8, inset = 0, allowImplicitProtected = true }
local SESSION_WINDOW_SPEC = { role = "shell", radius = 8, inset = 0, allowImplicitProtected = true }

-- attach defaults to Surface.Attach; rows pass Surface.Ensure.
local function Attach(surfaces, target, spec, attach)
    if not target or not NS.Safety.CanDecorate(target, true) then return false end
    if not (attach or NS.Surface.Attach)(target, spec) then return false end
    surfaces[target] = true
    return true
end

-- CallbackRegistry supplies the list's registration owner before the row.
-- Recycled rows skip cosmetic work entirely during combat.
local function SkinRow(state, row)
    if not state.active or NS.IsCombatLocked()
        or not NS.DB.hud.damageMeterRows then
        return false
    end
    local statusBar = Field(row, "StatusBar")
    if not statusBar then return false end

    -- Blizzard sets a row up again whenever the list is rebuilt, also in
    -- combat: every background region to full alpha, the edge shown.
    local owner = state.rowSurfaces
    local hide = NS.Cosmetics.Hide
    local background = Kit.PublicValue(Field(statusBar, "Background"))
    local edge = Kit.PublicValue(Field(statusBar, "BackgroundEdge"))
    if background then hide(background, owner) end
    if edge and edge ~= background then NS.Cosmetics.ClearAtlas(edge, owner) end
    -- Blizzard also lists the named textures in BackgroundRegions.
    local regions = Field(statusBar, "BackgroundRegions")
    if Public(regions) and type(regions) == "table" then
        for _, region in pairs(regions) do
            if Public(region) and region ~= background and region ~= edge then hide(region, owner) end
        end
    end
    -- This plate sits behind Blizzard's class-/source-colored StatusBar fill.
    -- Rows are initialized again on every meter update: a current plate is
    -- left alone.
    Attach(owner, statusBar, ROW_SPEC, NS.Surface.Ensure)
    return true
end

local function InitLists(state)
    state.scrollBoxes = Kit.WeakSet()
    state.rowSurfaces = Kit.WeakSet()
    state.skinRow = function(row) SkinRow(state, row) end
end

local Owners = Kit.NewOwners({
    surfaces = true,
    init = function(state, owner)
        state.windows = Kit.WeakSet()
        state.details = { owner = owner, surfaces = Kit.WeakSet(), buttons = Kit.WeakSet() }
        InitLists(state)
        InitLists(state.details)
    end,
})
DamageMeterSkin.owners = Owners.owners

-- The icon walk follows Apply. Only an explicit false excludes a known
-- detail button. All other buttons keep the normal native art detection.
DamageMeterSkin.iconTreeOptions = {
    buttonScope = function(owner)
        local state = DamageMeterSkin.owners[owner]
        return state and state.details
    end,
}

local function SkinWindowAction(button, owner, kind)
    if not button then return false end
    local action, reason = NS.WindowActionSkin.SyncNativeVisual(button, owner, kind)
    if action then return true end
    if reason == "owned by another adapter"
        or reason == "state texture ownership changed" then
        return false
    end
    return NS.Checkmarks.TrackButton(button, owner)
end

local function SkinMinimizeButton(window, owner, minimized)
    if type(minimized) ~= "boolean" then
        minimized = NS.Safety.Call(window, "IsMinimized") == true
    end
    return SkinWindowAction(Field(window, "MinimizeButton"), owner,
        minimized and "maximize" or "minimize")
end

local function OnWindowMinimized(window, minimized)
    for owner, state in pairs(DamageMeterSkin.owners) do
        if state.active and state.windows[window] then
            SkinMinimizeButton(window, owner, minimized)
        end
    end
end

-- Runs inside Blizzard's SetMinimized, so the repaint is its own error boundary.
local function OnWindowMinimizedHook(window, minimized)
    Dispatch(OnWindowMinimized, window, minimized)
end

-- SetMinimized is an instance method of each exact session window.
local function HookWindow(window)
    if DamageMeterSkin.hookedWindows[window]
        or not HasMethod(window, "SetMinimized") then
        return
    end
    hooksecurefunc(window, "SetMinimized", OnWindowMinimizedHook)
    DamageMeterSkin.hookedWindows[window] = true
end

local function RegisterScrollBox(state, scrollBox)
    if not scrollBox then return false end
    local old, rows = state.scrollBoxes[scrollBox], NS.DB.hud.damageMeterRows ~= false
    if old or old == false and not rows then return false end
    local event = Kit.RegisterRowCallback(scrollBox, rows and SkinRow or nil, state)
    state.scrollBoxes[scrollBox] = event
    if not event then return false end
    -- ForEachRow waits for the list view Blizzard builds on initialization.
    if not NS.IsCombatLocked() then Kit.ForEachRow(scrollBox, state.skinRow) end
    return true
end

local function SkinSourceWindow(state, sourceWindow)
    if not sourceWindow then return end
    local button = Kit.PublicValue(Field(sourceWindow, "CloseButton"))
    if not state.active then
        if button then state.buttons[button] = false end
        return
    end
    NS.Cosmetics.Hide(Field(sourceWindow, "Background"), state.surfaces)
    Attach(state.surfaces, sourceWindow, SOURCE_WINDOW_SPEC)
    if button then
        local tracked = NS.Checkmarks.buttonOwners[button]
        state.buttons[button] = (not tracked or tracked == state.owner) and SkinWindowAction(button, state.owner, "close")
    end
    RegisterScrollBox(state, Field(sourceWindow, "ScrollBox"))
end

local function SkinSessionWindow(state, window)
    if not window then return end
    local owner = state.owner
    state.windows[window] = true
    HookWindow(window)
    SkinMinimizeButton(window, owner)
    local minimize = Field(window, "MinimizeContainer")
    if state.windowsEnabled then
        NS.Cosmetics.Hide(Field(window, "Header"), state.surfaces)
        NS.Cosmetics.Hide(Field(minimize, "Background"), state.surfaces)
        Attach(state.surfaces, window, SESSION_WINDOW_SPEC)
    end

    RegisterScrollBox(state, Field(minimize, "ScrollBox"))
    if state.rowsEnabled then SkinRow(state, Field(minimize, "LocalPlayerEntry")) end
    SkinSourceWindow(state.details, Field(minimize, "SourceWindow"))
end

local function SkinAllWindows(frame, state)
    if HasMethod(frame, "ForEachSessionWindow") then
        -- Both clients iterate windowDataList without a nil check. The meter
        -- can exist before it has initialized the list. SetupSessionWindow
        -- will pick up windows created after this pass.
        if HasMethod(frame, "GetWindowDataList") and type(NS.Safety.Read(frame, "GetWindowDataList")) ~= "table" then return end
        frame:ForEachSessionWindow(function(window) SkinSessionWindow(state, window) end)
        return
    end
    local list = Field(frame, "windowDataList")
    if type(list) == "table" then
        for _, data in pairs(list) do
            SkinSessionWindow(state, Field(data, "sessionWindow"))
        end
    end
end

local function SkinEveryWindow(frame)
    for _, state in pairs(DamageMeterSkin.owners) do
        if state.active then SkinAllWindows(frame, state) end
    end
end

-- One deferred pass covers every window set up during combat.
local function SkinPendingWindows()
    local frame = DamageMeterSkin.pendingMeter
    DamageMeterSkin.pendingMeter = nil
    if frame then SkinEveryWindow(frame) end
end

-- A session window the player opens later (or one Blizzard sets up again)
-- comes from SetupSessionWindow after the skin applied; it is skinned once
-- Blizzard has finished setting it up. Combat defers the pass.
local function OnSetupSessionWindow(frame, _, windowData)
    if NS.IsCombatLocked() then
        DamageMeterSkin.pendingMeter = frame
        NS.CombatGate.RunOrDefer("damageMeter:windows", SkinPendingWindows)
        return
    end
    local window = Field(windowData, "sessionWindow")
    if not window then return end
    for _, state in pairs(DamageMeterSkin.owners) do
        if state.active then SkinSessionWindow(state, window) end
    end
end

-- Runs inside Blizzard's SetupSessionWindow, so the pass is its own error boundary.
local function OnSetupSessionWindowHook(frame, index, windowData)
    Dispatch(OnSetupSessionWindow, frame, index, windowData)
end

-- SetupSessionWindow is a method the meter frame got from its mixin. Once
-- hooked, the hook stays: after Disable no owner is active and it does nothing.
local function HookMeter(frame)
    if DamageMeterSkin.hookedMeters[frame] or not HasMethod(frame, "SetupSessionWindow") then return end
    hooksecurefunc(frame, "SetupSessionWindow", OnSetupSessionWindowHook)
    DamageMeterSkin.hookedMeters[frame] = true
end

-- Each set also owns its native colors. Restore the exact regions captured
-- during painting, even when Blizzard has since recycled or detached a row.
local function ReleasePaint(surfaces)
    for target in pairs(surfaces) do
        NS.Surface.SetVisible(target, false)
        surfaces[target] = nil
    end
    NS.Cosmetics.RestoreOwner(surfaces)
end

local function ReleaseRows(state, releaseMotion)
    for scrollBox, event in pairs(state.scrollBoxes) do
        if releaseMotion then
            Kit.UnregisterRowCallback(scrollBox, event, state)
            state.scrollBoxes[scrollBox] = nil
        elseif event and NS.Safety.Invoke(scrollBox, "UnregisterCallback", event, state) then
            -- A disabled row plate leaves the active list's motion lease intact.
            state.scrollBoxes[scrollBox] = false
        end
    end
    ReleasePaint(state.rowSurfaces)
end

local function ReleaseDetails(details)
    details.active = false
    ReleaseRows(details, true)
    ReleasePaint(details.surfaces)
    for button, owned in pairs(details.buttons) do
        if owned then
            local tracked = NS.Checkmarks.buttonOwners[button]
            if not tracked or tracked == details.owner then NS.Checkmarks.UntrackButton(button, details.owner) end
        end
        details.buttons[button] = nil
    end
end

local function ApplySettings(state, hud)
    local details = state.details
    if state.windowsEnabled and not hud.damageMeterWindows then ReleasePaint(state.surfaces) end
    if details.active and not hud.damageMeterDetails then ReleaseDetails(details) end
    if state.rowsEnabled and hud.damageMeterRows == false then
        ReleaseRows(state, false)
        if details.active then ReleaseRows(details, false) end
    end
    state.windowsEnabled = hud.damageMeterWindows
    state.rowsEnabled = hud.damageMeterRows ~= false
    state.active, details.active = true, hud.damageMeterDetails
end

function DamageMeterSkin.Apply(frame, owner)
    if not frame then return false, "missing" end
    if NS.IsCombatLocked() then return false, "combat" end
    if not NS.Safety.CanDecorate(frame, true) then return false, "protected" end
    local state = Owners.State(owner)
    ApplySettings(state, NS.DB.hud)
    HookMeter(frame)
    SkinAllWindows(frame, state)
    return true
end

function DamageMeterSkin.Disable(_, owner)
    if NS.IsCombatLocked() then return false, "combat" end
    local state = DamageMeterSkin.owners[owner]
    if not state then return true end
    state.active, state.details.active = false, false
    ReleaseRows(state, true)
    ReleaseRows(state.details, true)
    ReleasePaint(state.surfaces)
    ReleasePaint(state.details.surfaces)
    NS.WindowActionSkin.DisableOwner(owner)
    NS.Checkmarks.UntrackOwner(owner)
    NS.Cosmetics.RestoreOwner(owner)
    Owners.Forget(state)
    return true
end

return DamageMeterSkin
