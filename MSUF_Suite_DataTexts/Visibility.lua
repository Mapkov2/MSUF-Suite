local _, P = ...
local NS, S = P.NS, P.Suite
local Finite = S.Finite
local VISIBILITY = NS.DataTextVisibility
-- When a DataTexts bar shows (DataTexts.lua owns the bars). The visibility
-- mode, the load conditions and the Edit Mode reveal run as state drivers, so
-- combat visibility needs no Lua handler. Zone and housing events re-evaluate the
-- conditions the client cannot (instance, housing). An injured-only bar fades
-- through a health curve and lets the pointer through at full health.
local Visibility = {}
P.DataTextBarVisibility = Visibility
local ID = "dataTexts"
local HUD = NS.HUDVisibility
local healthCurve

local HealthAlpha = NS.Client and NS.Client.HealthAlpha
local function Clear(t)
    for key in pairs(t) do t[key] = nil end
end

local function InInstance()
    local inside = IsInInstance()
    return inside == true or inside == 1
end

local function InHousing()
    return C_Housing.IsInsideHouseOrPlot() == true
end

------------------------------------------------------------------ health gate
-- Full health maps to 0 (hidden), anything less to 1 (shown). Retail and
-- WoW Forever both have UnitHealthPercent with curve support.
local function ReadHealthAlpha()
    if not healthCurve then
        healthCurve = C_CurveUtil.CreateCurve()
        healthCurve:SetType(Enum.LuaCurveType.Step)
        healthCurve:AddPoint(0, 1)
        healthCurve:AddPoint(1, 0)
    end
    local alpha = (HealthAlpha or UnitHealthPercent)("player", false, healthCurve)
    -- Secret alpha goes to SetAlpha unchanged and keeps the pointer enabled.
    return alpha, not Finite(alpha) or alpha > 0
end

-- Whether a bar and its places take the pointer. An invisible bar must not
-- catch clicks, tooltips or the wheel; only audio places take the wheel.
local function SetBarMouse(bar, enabled)
    if bar.mouseEnabled == enabled then
        if bar.frameMouse ~= enabled and not (bar.visibilityDriver and NS.IsCombatLocked()) then
            bar.frameMouse = enabled
            bar.frame:EnableMouse(enabled)
        end
        return
    end
    bar.mouseEnabled = enabled
    if not (bar.visibilityDriver and NS.IsCombatLocked()) then
        bar.frameMouse = enabled
        bar.frame:EnableMouse(enabled)
    end
    bar.badge:EnableMouse(enabled)
    for i = 1, #bar.slots do
        local button = bar.slots[i]
        button:EnableMouse(enabled)
        button:EnableMouseWheel(enabled and button.extra ~= nil and button.extra.kind == "audio")
    end
    if not enabled then P.DataTextBars.ReleasePointer(bar) end
end

-- The bars shown only below full health, listed by Visibility.Apply (none
-- in Edit Mode): player health events repaint these alone.
local healthBars = {}

local function GateHealth(bar, alpha, enabled)
    bar.visual:SetAlpha(alpha)
    if bar.mouseEnabled ~= enabled then
        SetBarMouse(bar, enabled)
        return true
    end
end

local function RefreshHealthAlpha(config, bar, active)
    if not bar or not bar.visual then return end
    if not active or S.editMode or not config[bar.injuredKey] then
        bar.visual:SetAlpha(1)
        SetBarMouse(bar, true)
        return
    end
    healthBars[#healthBars + 1] = bar
    GateHealth(bar, ReadHealthAlpha())
    if bar.frameMouse ~= bar.mouseEnabled then SetBarMouse(bar, bar.mouseEnabled) end
end

Visibility.healthBars, Visibility.ReadHealthAlpha, Visibility.GateHealthBar = healthBars, ReadHealthAlpha, GateHealth

function Visibility.Release()
    Clear(healthBars)
end

------------------------------------------------------------------ state drivers
-- "Out of combat" and "In combat" are state drivers as well: the client
-- decides combat, and PLAYER_REGEN_DISABLED fires before lockdown starts.
local function MacroVisibility(c, bar)
    local rules, n = {}, 0
    local mode = c[bar.visibilityKey]
    local decided = NS.DataTextDecidedConditions[mode]
    local injured = c[bar.injuredKey] == true and NS.DataTextInjuryConditions
    for _, condition in ipairs(NS.DataTextLoadConditions) do
        local suffix, macro = condition[1], condition[3]
        if macro and c[bar.prefix .. "LoadCond" .. suffix] == true and not (decided and decided[suffix])
            and not (injured and injured[suffix]) then
            n = n + 1
            rules[n] = macro
        end
    end
    if n == 0 and mode ~= VISIBILITY.OUT_OF_COMBAT and mode ~= VISIBILITY.IN_COMBAT then return nil end
    if mode == VISIBILITY.OUT_OF_COMBAT then
        table.insert(rules, 1, "[combat] hide")
    elseif mode == VISIBILITY.IN_COMBAT then
        table.insert(rules, 1, "[nocombat] hide")
    end
    rules[#rules + 1] = "show"
    return table.concat(rules, "; ")
end

-- Visibility macros depend on settings only: they are built when a bar is
-- refreshed, and Visibility.Apply (zone and housing events) reads the cached
-- strings. Edit Mode reveals bars out of combat.
local EDIT_PREFIX = "[nocombat] show; "
local BLOCKED, BLOCKED_EDIT = "hide", EDIT_PREFIX .. "hide"
function Visibility.Cache(c, bar)
    local expression = MacroVisibility(c, bar)
    bar.visibilityMacro = expression
    bar.visibilityEditMacro = expression and EDIT_PREFIX .. expression
end

-- Returns false when combat keeps the driver for after combat (queued).
local function SetDriver(bar, expression)
    if bar.visibilityDriver == expression then return true end
    if NS.IsCombatLocked() then
        S.Queue(ID)
        return false
    end
    if bar.visibilityDriver then UnregisterStateDriver(bar.frame, "visibility") end
    bar.visibilityDriver = nil
    if expression then
        RegisterStateDriver(bar.frame, "visibility", expression)
        bar.visibilityDriver = expression
    end
    return true
end
Visibility.SetDriver = SetDriver

-- Whether an enabled bar can show in combat. Without a driver the bar stays shown or hidden as it is.
function Visibility.AppearsInCombat(bar)
    local driver = bar.visibilityDriver
    if not driver then return bar.frame:IsShown() end
    return driver ~= BLOCKED and not driver:find("[combat] hide", 1, true)
end

local function CanHideVisual(bar)
    local visual = bar.visual
    if not visual then return false end
    local protected = visual.IsProtected and visual:IsProtected()
    if not S.Public(protected) or protected == true then return false end
    return true
end

function Visibility.PaintAlpha(config, bar)
    local shown = S.editMode or config[bar.visibilityKey] ~= VISIBILITY.MOUSEOVER or bar.hover
    local alpha = shown and 1 or 0
    if HUD and shown and not S.editMode then alpha = HUD.Factor("dataTexts", bar.hover) end
    local visible = alpha > 0
    if CanHideVisual(bar) then
        bar.visual:SetShown(visible)
        bar.frame:SetAlpha(visible and alpha or 1)
        if not visible and bar.publicVisible ~= false then P.DataTextBars.DetachPointer(bar) end
    else
        if bar.visual and not bar.visual:IsShown() and not NS.IsCombatLocked() then bar.visual:Show() end
        bar.frame:SetAlpha(alpha)
    end
    local changed = bar.publicVisible ~= visible
    bar.publicVisible = visible
    return changed
end

if HUD then
    HUD.Register("dataTexts", function()
        local module = P.DataTexts
        if not module.active then return end
        local changed
        for _, bar in pairs(module.bars) do
            if Visibility.PaintAlpha(module.config, bar) then changed = true end
        end
        if changed then module:Rebind() end
    end)
end

-- Shows, hides and fades every bar of the module for its settings, the
-- current zone and Edit Mode; the caller rebinds the sources afterwards.
function Visibility.Apply(module)
    local c = module.config
    module.styling = true
    Clear(healthBars)
    for i, bar in pairs(module.bars) do
        local mode = c[bar.visibilityKey]
        if bar.lastHoverMode ~= mode then bar.lastHoverMode, bar.hover = mode, false end
        local enabled = module.presentIDs[i] and c[bar.enabledKey] == true
        local blocked = enabled and (c[bar.instanceKey] and InInstance()
            or c[bar.housingKey] and InHousing())
        local expression
        if enabled then
            expression = S.editMode and bar.visibilityEditMacro or bar.visibilityMacro
            if expression and blocked then expression = S.editMode and BLOCKED_EDIT or BLOCKED end
        end
        if SetDriver(bar, expression) and not expression then
            bar.frame:SetShown(enabled and (S.editMode or not blocked))
        end
        Visibility.PaintAlpha(c, bar)
        RefreshHealthAlpha(c, bar, enabled and not blocked)
    end
    module.styling = false
end
