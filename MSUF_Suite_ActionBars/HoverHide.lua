local _, P = ...
local NS, S = P.NS, P.Suite
-- Secure mouseover hiding for eligible Retail native action bars (bars 1-8).
-- An unprotected alpha-0.01 bar stays visible to WoW's C++ renderer and keeps
-- Blizzard's action range/usable watchers active. A bare sibling sensor under
-- UIParent catches pointer entry in restricted code while the bar header itself
-- stays truly hidden (:Hide()), repairing its native button grid before reveal
-- and releasing AutoHide on every driver transition.
local AB = P.ActionBars
local M = AB.M
local VIS = AB.ENUM.VISIBILITY
local max, floor = math.max, math.floor

local AUTOHIDE_DELAY = 0.05
local HOVER_ENTER = [[
local h=self:GetFrameRef("header")
if not h or not h:GetAttribute("msuf-hidehover")
    or h:GetAttribute("state-vis")~="fade" or h:GetAttribute("forceshow")
    or not h:IsUnderMouse() then return end
h:ChildUpdate("grid")
h:Show()
h:RegisterAutoHide(]] .. AUTOHIDE_DELAY .. [[)
]]
local HOVER_LEAVE = [[
local h=self:GetFrameRef("header")
if not h or not h:GetAttribute("msuf-hidehover")
    or h:GetAttribute("state-vis")~="fade" or h:GetAttribute("forceshow")
    or not h:IsShown() or h:IsUnderMouse() or self:IsUnderMouse() then return end
h:UnregisterAutoHide()
h:Hide()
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

local function SlotInfoEligible(slot, kind, id, sub)
    if not S.Public(kind) or type(kind) ~= "string" or kind == "" then return false end
    if kind == "flyout" then return false end
    if kind == "macro" then
        if not S.Public(id) or not S.Finite(id) or not S.Public(sub) then return false end
        if AB.IsFlyoutSlot(slot) then return false end
        if sub == "spell" or sub == "item" then return true end
        local _, _, body = GetMacroInfo(id)
        local text = S.PublicText(body)
        if not text then return false end
        local flyouts = AB.Flyouts
        if text:sub(1, #flyouts.MARKER) == flyouts.MARKER or flyouts.flyoutOfMacro[id] ~= nil then return false end
    end
    return true
end

local function SlotEligible(slot, kind, id, sub, hasInfo)
    if not slot then return false end
    local has = C_ActionBar.HasAction(slot)
    if not S.Public(has) then return false end
    if has ~= true then return true end
    if not hasInfo then kind, id, sub = GetActionInfo(slot) end
    return SlotInfoEligible(slot, kind, id, sub)
end

local function MainBarCustomHasPage(config, page)
    local text = config.bar1Paging
    if type(text) ~= "string" or not text:find("%S") then return false end
    local parsed = NS.ActionBarPaging(config, 1)
    if not parsed or not parsed.pages then return false end
    for i = 1, #parsed.pages do
        if parsed.pages[i] == page then return true end
    end
    return false
end

local function MainBarPageReachable(config, page)
    if page == 1 then return true end
    if page >= 2 and page <= 6 then return not AB.ReservedPage(config, page) end
    if page >= 7 and page <= 9 and not config.disableFormPaging then return true end
    if page == 10 and not config.disableFormPaging and not config.disableMoonkinPaging then return true end
    if page == 11 and not config.disableSkyridingPaging then return true end
    return MainBarCustomHasPage(config, page)
end

local function MainBarOwnsSlot(bar, config, slot)
    if not slot or slot < 1 or slot > 132 then return false end
    local page = floor((slot - 1) / 12) + 1
    local ordinal = (slot - 1) % 12 + 1
    if ordinal > AB.Count(bar, config) then return false end
    return MainBarPageReachable(config, page)
end

local function ConfigEligible(bar, config, mode)
    if NS.Client.isForever or not bar or not bar.native or bar.customPage then return false end
    if bar.index < 1 or bar.index > 8 then return false end
    config = config or M.config
    if not config or config.mouseoverShowAll then return false end
    local keys = bar.key
    mode = mode or NS.ActionBarVisibilityMode(config, bar.index)
    if mode ~= VIS.MOUSEOVER and mode ~= VIS.MOUSEOVER_OR_COMBAT then return false end
    return (config[keys.FadeAlpha] or 0) == 0 and (config[keys.FadeDuration] or 0) == 0
end

function AB.IsHoverHideEligible(bar, config, mode)
    config = config or M.config
    if not ConfigEligible(bar, config, mode) then
        if bar then bar.hoverHideBlockerSlot = nil end
        return false
    end
    local count = AB.Count(bar, config)
    if bar.index == 1 then
        for page = 1, 11 do
            if MainBarPageReachable(config, page) then
                local base = (page - 1) * 12
                for i = 1, count do
                    local slot = base + i
                    if not SlotEligible(slot) then
                        bar.hoverHideBlockerSlot = slot
                        return false
                    end
                end
            end
        end
        for i = 1, count do
            local rec = bar.buttons[i]
            if not rec then
                bar.hoverHideBlockerSlot = true
                return false
            end
            if not MainBarOwnsSlot(bar, config, rec.slot) and not SlotEligible(rec.slot) then
                bar.hoverHideBlockerSlot = rec.slot
                return false
            end
        end
        bar.hoverHideBlockerSlot = nil
        return true
    end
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
    if header.GetFrameLevel then sensor:SetFrameLevel(max(0, header:GetFrameLevel() - 1)) end
end

local function EnsureSensor(bar)
    local sensor = bar.hoverSensor
    if sensor then return sensor end
    sensor = S.CreateFrame("Frame", "MSUFSuiteBar" .. bar.index .. "HoverSensor", UIParent, "SecureHandlerEnterLeaveTemplate")
    sensor:SetAllPoints(bar.header)
    AB.SyncHoverSensorLayer(bar)
    if sensor.SetMouseClickEnabled then sensor:SetMouseClickEnabled(false) else sensor:EnableMouse(false) end
    if sensor.SetMouseMotionEnabled then sensor:SetMouseMotionEnabled(true) else sensor:EnableMouseMotion(true) end
    sensor:SetAttribute("_onenter", HOVER_ENTER)
    sensor:SetAttribute("_onleave", HOVER_LEAVE)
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
    for bar, gen in pairs(settleBars) do
        settleBars[bar] = nil
        if bar.hideHoverActive and bar.hoverHideGen == gen then
            local header = bar.header
            if header:IsShown() and header:GetAttribute("state-vis") == "fade"
                and not header:GetAttribute("forceshow")
                and not header:IsMouseOver()
                and not (bar.hoverSensor and bar.hoverSensor:IsMouseOver())
                and not FlyoutOwnedBy(bar) then
                AB.Execute(header, AB.SNIPPET.VIS)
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
    settleBars[bar] = bar.hoverHideGen
    if settleScheduled then return end
    settleScheduled = true
    C_Timer.After(0, RunSettle)
end

function AB.SyncHoverHide(bar, config, mode)
    if not bar or bar.index < 1 or bar.index > 8 then return false end
    if NS.IsCombatLocked() then
        pendingSync[bar] = true
        return bar.hideHoverActive == true
    end
    pendingSync[bar] = nil
    local eligible = M.active == true and AB.IsHoverHideEligible(bar, config, mode)
    local wasActive = bar.hideHoverActive == true
    if eligible then
        EnsureSensor(bar)
        AB.SyncHoverSensorLayer(bar)
        RestoreTextOverlays(bar)
        bar.hoverHideGen = (bar.hoverHideGen or 0) + 1
        bar.hideHoverActive = true
        bar.header:SetAttribute("msuf-hidehover", true)
        bar.header:SetAttribute("msuf-hidehover-grid", true)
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
        bar.header:SetAttribute("msuf-hidehover-grid", nil)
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
    if woke and not skipWakePaint and M.active then S.Dispatch(AB.RefreshNativeBar, bar) end
    bar.driverShown = state == "show"
    bar.inFade, bar.faded = inFade, inFade and not revealed
    RestoreTextOverlays(bar)
    if bar.alpha ~= alpha then
        bar.alpha = alpha
        header:SetAlpha(alpha)
    end
end

function AB.SlotChangedHoverHide(bar, slot, kind, id, sub)
    if not M.active or not bar or bar.index < 1 or bar.index > 8 then return end
    if bar.hideHoverActive then
        if SlotEligible(slot, kind, id, sub, true) then return end
        AB.InvalidateHoverHide(bar)
    elseif bar.hoverHideBlockerSlot == slot then
        if not SlotEligible(slot, kind, id, sub, true) then return end
        AB.InvalidateHoverHide(bar)
    end
end

-- Inactive bar 1 pages (unreserved manual pages 2-6 and form/skyriding pages
-- 7-11) may be absent from slotMap or still mapped to a disabled bar (e.g.
-- bar 2 set to Never frees page 6). Keep bar 1's HoverHide state in sync in O(1).
function AB.SlotChangedMainBarHoverHide(slot, kind, id, sub, hasInfo)
    if not M.active then return end
    local bar = AB.bars[1]
    if not bar or not bar.native then return end
    if not bar.hideHoverActive and bar.hoverHideBlockerSlot ~= slot then return end
    if not MainBarOwnsSlot(bar, M.config, slot) then return end
    if bar.hideHoverActive then
        if SlotEligible(slot, kind, id, sub, hasInfo) then return end
        AB.InvalidateHoverHide(bar)
    else
        if not SlotEligible(slot, kind, id, sub, hasInfo) then return end
        AB.InvalidateHoverHide(bar)
    end
end

function AB.InvalidateHoverHide(bar)
    if not M.active then return end
    if bar then
        if bar.index < 1 or bar.index > 8 then return end
        local was = bar.hideHoverActive == true
        if NS.IsCombatLocked() then pendingSync[bar] = true return end
        if AB.SyncHoverHide(bar) ~= was then AB.UpdateAlpha(bar, true) end
        return
    end
    for index = 1, 8 do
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
    for index = 1, 8 do
        local bar = AB.bars[index]
        if bar and bar.hideHoverActive and bar.header:IsShown()
            and bar.header:GetAttribute("state-vis") == "fade" then
            AB.ScheduleHoverSettle(bar)
        end
    end
end
