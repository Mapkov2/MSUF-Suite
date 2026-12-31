local _, P = ...
local NS, S = P.NS, P.Suite
-- Zero-opacity mouseover uses a motion-only sibling. Hiding the header
-- unregisters the native buttons' range/usable checks on both clients.
local AB = P.ActionBars
local M = AB.M
local VIS = AB.ENUM.VISIBILITY

-- Run only on a motion edge or a visibility change. The native hover
-- driver covers a missed leave and finishes timed fades during combat.
-- RunAttribute scrubs userdata arguments. Only pass flags and indices
-- between snippets, and resolve the sensor handle where it is used.
local HOVER = [[
local over,reset=...
local delay=self:GetAttribute("msuf-hover-delay")
if over then
    if not self:IsShown() then
        if self:GetAttribute("msuf-hidehover-grid") then self:ChildUpdate("grid") end
        self:Show()
    end
    self:RegisterAutoHide(delay or 0.05)
elseif self:IsShown() and (reset or not delay) then
    self:UnregisterAutoHide()
    self:Hide()
end
]]
-- The same decision is used on sensor entry, exit and driver transitions.
-- Only linked mouseover bars participate. Never open a driver-hidden header.
local SHARED = [[
local reset,entered=...
local owner,source
if entered then
    owner=self:GetFrameRef("bar"..entered)
    if owner then source=owner:GetFrameRef("hoverSensor") end
else
    for i=1,12 do
        local h=self:GetFrameRef("bar"..i)
        if h and h:GetAttribute("msuf-sharehover") and h:GetAttribute("state-vis")=="fade"
            and not h:GetAttribute("forceshow") then
            local sensor=h:GetFrameRef("hoverSensor")
            if sensor and sensor:IsUnderMouse() then owner,source=h,sensor break end
        end
    end
end
for i=1,12 do
    local h=self:GetFrameRef("bar"..i)
    if h and h:GetAttribute("msuf-sharehover") and h:GetAttribute("msuf-hidehover")
        and h:GetAttribute("state-vis")=="fade" and not h:GetAttribute("forceshow") then
        h:RunAttribute("msuf-hover",source~=nil,reset)
        if source and h~=owner then h:AddToAutoHide(source) end
    end
end
]]
-- SecureHandlerEnterLeaveTemplate already verified a real pointer entry.
-- Do not veto it with a second coordinate hit test while the bar is hidden.
local MOTION = [[
local h=self:GetFrameRef("header")
if not h or h:GetAttribute("state-vis")~="fade" or h:GetAttribute("forceshow") then return end
]]
local ENTER = MOTION .. [[
if h:GetAttribute("msuf-sharehover") then
    h:GetFrameRef("hoverGroup"):RunAttribute("msuf-share",false,self:GetAttribute("msuf-index"))
elseif h:GetAttribute("msuf-hidehover") then
    h:RunAttribute("msuf-hover",true)
end
]]
local LEAVE = MOTION .. [[
if h:GetAttribute("msuf-sharehover") then
    h:GetFrameRef("hoverGroup"):RunAttribute("msuf-share")
elseif h:GetAttribute("msuf-hidehover") then
    h:RunAttribute("msuf-hover",self:IsUnderMouse())
end
]]

local pendingSync = {}
local hud = NS.HUDVisibility

local function UpdateFeedbackVisibility()
    for index = 1, 8 do
        local bar = AB.bars[index]
        if bar and bar.native and not bar.paintDormant then
            AB.nativeFeedbackVisible = true
            return
        end
    end
    AB.nativeFeedbackVisible = false
end

function AB.SetBarDormant(bar, dormant)
    local wasDormant = bar.paintDormant
    bar.paintDormant = dormant
    if wasDormant ~= dormant then
        UpdateFeedbackVisibility()
        if AB.nativeCooldownHooked then AB.SyncNativeCooldownGate() end
    end
    return wasDormant == true and not dormant
end

-- Blizzard parents its spell popup to the action button. Its keyboard
-- launcher must remain available, unlike Suite flyouts parented to UIParent.
local function SlotEligible(slot, kind, hasInfo)
    if not slot then return false end
    local has = C_ActionBar.HasAction(slot)
    if not S.Public(has) then return false end
    if has ~= true then return true end
    if not hasInfo then kind = GetActionInfo(slot) end
    return S.Public(kind) and type(kind) == "string" and kind ~= "" and kind ~= "flyout"
end

local function ZeroHover(bar, config, mode)
    return (config[bar.key.FadeAlpha] or 0) == 0 and NS.ActionBarHoverFade(config, bar.index, mode)
end

function AB.IsHoverHideEligible(bar, config, mode)
    config = config or M.config
    if not bar or not config or not ZeroHover(bar, config, mode) then
        if bar then bar.hoverHideBlockerSlot = nil end
        return false
    end
    -- A context state is resolved from Lua events, not a protected macro
    -- condition. Its header must still be revealable in combat.
    if mode == VIS.CUSTOM and NS.ActionBarHasContext(config, bar.index) then
        bar.hoverHideBlockerSlot = nil
        return false
    end
    if not bar.owned or bar.index == AB.ENUM.BAR.INDEPENDENT then return true end
    local count = AB.Count(bar, config)
    for i = 1, count do
        local rec = bar.buttons[i]
        if not rec or not SlotEligible(rec.slot) then
            bar.hoverHideBlockerSlot = rec and rec.slot or true
            return false
        end
    end
    bar.hoverHideBlockerSlot = nil
    return true
end

function AB.SyncHoverSensorLayer(bar)
    local sensor = bar and bar.hoverSensor
    if not sensor or NS.IsCombatLocked() then return end
    local header = bar.header
    if header.GetFrameStrata then
        local strata = header:GetFrameStrata()
        if strata then sensor:SetFrameStrata(strata) end
    end
    if header.GetFrameLevel then sensor:SetFrameLevel(header:GetFrameLevel() + 10) end
end

local function EnsureSensor(bar)
    local sensor = bar.hoverSensor
    if sensor then return sensor end
    sensor = S.CreateFrame("Frame", "MSUFSuiteBar" .. bar.index .. "HoverSensor", UIParent, "SecureHandlerEnterLeaveTemplate")
    sensor:SetAllPoints(bar.header)
    -- Keep receiving motion when the buttons reappear under the pointer.
    -- The empty sensor passes motion through to the buttons and never clicks.
    sensor:SetMouseClickEnabled(false)
    sensor:SetMouseMotionEnabled(true)
    sensor:SetPropagateMouseMotion(true)
    sensor:SetAttribute("msuf-index", bar.index)
    sensor:SetAttribute("_onenter", ENTER)
    sensor:SetAttribute("_onleave", LEAVE)
    bar.header:SetAttribute("msuf-hover", HOVER)
    bar.header:SetAttribute("msuf-restorevis", AB.SNIPPET.VIS)
    AB.headers[sensor] = bar
    AB.HookHover(sensor)
    SecureHandlerSetFrameRef(sensor, "header", bar.header)
    SecureHandlerSetFrameRef(bar.header, "hoverSensor", sensor)
    sensor:Hide()
    bar.hoverSensor = sensor
    return sensor
end

local function RestoreTextOverlays(bar)
    if bar.textAlpha == 1 then return end
    bar.textAlpha = 1
    for i = 1, #bar.buttons do
        local overlay = bar.buttons[i].button.TextOverlayContainer
        if overlay then overlay:SetAlpha(1) end
    end
end

local function FlyoutOwnedBy(bar)
    if not (SpellFlyout and SpellFlyout:IsShown()) then return false end
    local parent = SpellFlyout:GetParent()
    local rec = parent and AB.records[parent]
    return rec ~= nil and rec.bar == bar
end

local settleBars, settleScheduled = {}, false

local function RunSettle()
    settleScheduled = false
    if not M.active or NS.IsCombatLocked() then
        for bar in pairs(settleBars) do settleBars[bar] = nil end
        return
    end
    local sharedSettled = false
    for bar, gen in pairs(settleBars) do
        settleBars[bar] = nil
        if bar.hideHoverActive and bar.hoverHideGen == gen then
            local header = bar.header
            if header:IsShown() and header:GetAttribute("state-vis") == "fade"
                and not header:GetAttribute("forceshow")
                and not header:IsMouseOver()
                and not (bar.hoverSensor and bar.hoverSensor:IsMouseOver())
                and not sharedSettled and not FlyoutOwnedBy(bar) then
                AB.Execute(header, AB.SNIPPET.VIS)
                sharedSettled = M.config.mouseoverShowAll
            end
        end
    end
end

function AB.CancelHoverSettle(bar)
    if bar then settleBars[bar] = nil end
end

-- One-shot next-frame OOC settle catches a brush-through that left before
-- SecureHoverDriver's first tick without running any permanent OnUpdate or
-- allocating timers in combat.
function AB.ScheduleHoverSettle(bar)
    if not bar or not bar.hideHoverActive or NS.IsCombatLocked() then return end
    if bar.fade and bar.fade.seconds > 0 then return end
    settleBars[bar] = bar.hoverHideGen
    if settleScheduled then return end
    settleScheduled = true
    C_Timer.After(0, RunSettle)
end

function AB.SyncHoverHide(bar, config, mode)
    if not bar then return false end
    if NS.IsCombatLocked() then
        pendingSync[bar] = true
        return bar.hideHoverActive == true
    end
    pendingSync[bar] = nil
    config = config or M.config
    mode = mode or NS.ActionBarVisibilityMode(config, bar.index)
    local hover = M.active and NS.ActionBarHoverFade(config, bar.index, mode)
    local shared = hover and config.mouseoverShowAll
    local watch = hover and (shared or config[bar.key.FadeAlpha] == 0)
    local eligible = watch and AB.IsHoverHideEligible(bar, config, mode)
    if not watch then bar.hoverHideBlockerSlot = nil end
    if watch then
        EnsureSensor(bar)
        AB.SyncHoverSensorLayer(bar)
        if shared and not bar.hoverGroup then
            if not AB.grid:GetAttribute("msuf-share") then AB.grid:SetAttribute("msuf-share", SHARED) end
            if bar.index > 10 then SecureHandlerSetFrameRef(AB.grid, "bar" .. bar.index, bar.header) end
            SecureHandlerSetFrameRef(bar.header, "hoverGroup", AB.grid)
            bar.hoverGroup = true
        end
    end
    if bar.hoverSensor then
        -- A keyboard launcher is specific to the current page. Page changes
        -- also run in combat, when only the secure page handler can switch.
        local paged = (bar.index == 1 or bar.customPage) and (eligible or bar.hoverHideBlockerSlot)
        bar.header:SetAttribute("msuf-pagehover", paged and true or nil)
        if bar.header:GetAttribute("msuf-launcher") ~= bar.hoverHideBlockerSlot then
            bar.header:SetAttribute("msuf-launcher", bar.hoverHideBlockerSlot)
        end
        bar.header:SetAttribute("msuf-watchhover", watch or nil)
        bar.header:SetAttribute("msuf-sharehover", shared or nil)
        local seconds = config[bar.key.FadeDuration] or 0
        bar.header:SetAttribute("msuf-hover-delay", watch and seconds > 0 and seconds + 0.05 or nil)
    end
    local wasActive = bar.hideHoverActive == true
    if eligible then
        RestoreTextOverlays(bar)
        bar.hoverHideGen = (bar.hoverHideGen or 0) + 1
        bar.hideHoverActive = true
        bar.header:SetAttribute("msuf-hidehover", true)
        bar.header:SetAttribute("msuf-hidehover-grid", bar.native or nil)
        AB.Execute(bar.header, AB.SNIPPET.VIS)
        if bar.header:IsShown() and bar.header:GetAttribute("state-vis") == "fade" then
            AB.ScheduleHoverSettle(bar)
        end
        return true
    end
    if wasActive or bar.hoverSensor then
        bar.hoverHideGen = (bar.hoverHideGen or 0) + 1
        settleBars[bar] = nil
        bar.hideHoverActive = nil
        bar.header:SetAttribute("msuf-hidehover", nil)
        bar.hoverHideExiting = wasActive or nil
        AB.Execute(bar.header, AB.SNIPPET.VIS)
        bar.hoverHideExiting = nil
        bar.header:SetAttribute("msuf-hidehover-grid", bar.native and bar.hoverHideBlockerSlot and true or nil)
    end
    return false
end

function AB.StopHoverHide(bar)
    if not bar then return end
    pendingSync[bar] = nil
    settleBars[bar] = nil
    if not (bar.hideHoverActive or bar.hoverSensor) then return end
    bar.hoverHideGen = (bar.hoverHideGen or 0) + 1
    bar.hideHoverActive = nil
    bar.header:SetAttribute("msuf-hidehover", nil)
    bar.header:SetAttribute("msuf-hidehover-grid", nil)
    bar.header:SetAttribute("msuf-pagehover", nil)
    bar.header:SetAttribute("msuf-watchhover", nil)
    bar.header:SetAttribute("msuf-sharehover", nil)
    if bar.hoverSensor then bar.hoverSensor:Hide() end
end

function AB.UpdateHoverHideAlpha(bar, skipWakePaint)
    local config, keys = M.config, bar.key
    local header = bar.header
    local state = header:GetAttribute("state-vis")
    local revealed = header:IsShown() == true
    local inFade = state == "fade"
    local alpha = config[keys.Alpha] / 100
    if hud and not S.editMode then alpha = alpha * hud.Factor("actionBars", bar.hover) end
    AB.StopBarFade(bar)
    local woke = AB.SetBarDormant(bar, not revealed)
    if woke and not skipWakePaint and M.active and bar.owned then
        S.Dispatch(bar.native and AB.RefreshNativeBar or AB.Painter.PaintBar, bar)
    end
    bar.driverShown = state == "show"
    bar.inFade, bar.faded = inFade, inFade and not revealed
    RestoreTextOverlays(bar)
    if bar.alpha ~= alpha then
        bar.alpha = alpha
        header:SetAlpha(alpha)
    end
end

function AB.SlotChangedHoverHide(bar, slot, kind)
    if not M.active or not bar or bar.index > 9 then return end
    if bar.hideHoverActive then
        if SlotEligible(slot, kind, true) then return end
        AB.InvalidateHoverHide(bar)
    elseif bar.hoverHideBlockerSlot == slot then
        if not SlotEligible(slot, kind, true) then return end
        AB.InvalidateHoverHide(bar)
    end
end

function AB.InvalidateHoverHide(bar)
    if not M.active then return end
    if bar then
        if bar.index > 9 then return end
        local was = bar.hideHoverActive == true
        if NS.IsCombatLocked() then pendingSync[bar] = true return end
        if AB.SyncHoverHide(bar) ~= was then AB.UpdateAlpha(bar, true) end
        return
    end
    for index = 1, 9 do
        local candidate = AB.bars[index]
        if candidate then AB.InvalidateHoverHide(candidate) end
    end
end

function AB.FlushHoverHide()
    if not M.active or NS.IsCombatLocked() then return end
    for bar in pairs(pendingSync) do
        pendingSync[bar] = nil
        local was = bar.hideHoverActive == true
        if AB.SyncHoverHide(bar) ~= was then AB.UpdateAlpha(bar, true) end
    end
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and bar.hideHoverActive and bar.header:IsShown()
            and bar.header:GetAttribute("state-vis") == "fade" then
            AB.ScheduleHoverSettle(bar)
        end
    end
end
