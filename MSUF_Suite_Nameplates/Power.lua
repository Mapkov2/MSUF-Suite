local _, private = ...
local NS = private.NS
local LOOK_BLIZZARD = private.Mode.LOOK_BLIZZARD
local Style, Kinds = NS.NameplateStyle, NS.NameplateKinds
local PlateScope, PlateConfig = private.PlateScope, private.PlateConfig
local Power = {}
private.Power = Power

local owner
local Accessible = private.CanAccess

function Power.Enable(module)
    owner = module
end

-- Enemy power is a separate, owned row. It shares the native health bar's
-- visibility and anchors to the space Blizzard already reserves for casts.
local Enemy = Style.EnemyPower
local enemyBars = setmetatable({}, { __mode = "k" })
local pendingEnemyHide = setmetatable({}, { __mode = "k" })
-- The plan of each plate type that shows the row (enemy and neutral plates; the others never do).
local enemyPlans = {}
local POWER_SCOPES = { "enemy", "neutral" }
local MAX_POWER_EVENT = "UNIT_MAXPOWER"
local POWER_EVENT = "UNIT_POWER_UPDATE"
local ENEMY_POWER_EVENTS = { inCombat = true }
local extraTextEvents
local enemyTextRevision = 0

local function WritePowerText(bar, unit, value)
    local label = bar.enemyPowerText
    local max, percent, format = Enemy.TextValue(bar.enemyPowerTextMode)
    if percent then
        local pct = UnitPowerPercent(unit, bar.enemyPowerType, false, CurveConstants.ScaleTo100)
        if NS.Finite(pct) then
            if bar.enemyPowerTextValue == pct then return end
            bar.enemyPowerTextValue = pct
        else
            bar.enemyPowerTextValue = nil
        end
        label:SetFormattedText(format, pct)
    elseif max then
        local maximum = bar.enemyPowerMaximum
        if maximum == nil then maximum = UnitPowerMax(unit, bar.enemyPowerType) end
        if NS.Finite(value) and NS.Finite(maximum) then
            if bar.enemyPowerTextValue == value and bar.enemyPowerTextMax == maximum then return end
            bar.enemyPowerTextValue, bar.enemyPowerTextMax = value, maximum
        else
            bar.enemyPowerTextValue, bar.enemyPowerTextMax = nil, nil
        end
        label:SetFormattedText(format, value, maximum)
    else
        if NS.Finite(value) then
            if bar.enemyPowerTextValue == value then return end
            bar.enemyPowerTextValue = value
        else
            bar.enemyPowerTextValue = nil
        end
        label:SetFormattedText(format, value)
    end
end

local function WriteEnemyPower(bar, unit, interpolation)
    local value = UnitPower(unit, bar.enemyPowerType)
    if bar.enemyPowerChunked then
        if interpolation then Enemy.SnapshotLoss(bar, value) else Enemy.StopLoss(bar) end
        interpolation = nil
    end
    Enemy.SetValue(bar, value, interpolation)
    if bar.enemyPowerTextMode then WritePowerText(bar, unit, value) end
end

local function StopEnemyUpdates(bar)
    if not bar.enemyPowerListening then return end
    bar:UnregisterEvent(POWER_EVENT)
    bar.enemyPowerListening = nil
end

local function StartEnemyUpdates(bar)
    local unit = bar.enemyPowerUnit
    if not unit or bar.enemyPowerListening then return end
    bar.enemyPowerValue = nil
    WriteEnemyPower(bar, unit)
    bar:RegisterUnitEvent(POWER_EVENT, unit)
    bar.enemyPowerListening = true
end

local function OnEnemyPowerShown(bar)
    bar.enemyPowerVisible = true
    StartEnemyUpdates(bar)
end

local function OnEnemyPowerHidden(bar)
    bar.enemyPowerVisible = nil
    StopEnemyUpdates(bar)
    if bar.enemyPowerLoss then Enemy.StopLoss(bar) end
end

local function OnEnemyPowerChanged(bar, _, unit, token)
    if not bar.enemyPowerListening or not NS.Public(unit) or unit ~= bar.enemyPowerUnit then return end
    local displayed = bar.enemyPowerToken
    if displayed and NS.Public(token) and token ~= displayed then return end
    WriteEnemyPower(bar, unit, bar.enemyPowerSmooth or bar.enemyPowerChunked)
end

local function ReleaseEnemyBar(bar, uf)
    if not bar or not bar.enemyPowerUnit then return end
    StopEnemyUpdates(bar)
    bar.enemyPowerUnit, bar.enemyPowerMaximum = nil, nil
    bar.enemyPowerValue, bar.enemyPowerTextValue, bar.enemyPowerTextMax = nil, nil, nil
    if bar.enemyPowerLoss then Enemy.StopLoss(bar) end
    if bar.powerGradient then Style.Gradient.SetAlpha(bar.powerGradient, 1) end
    -- Out of combat, truly hide the released row so the engine skips its regions.
    -- In combat, alpha 0 retires it safely without protected Show/Hide churn, and
    -- FlushPending hides still-unused rows once combat ends.
    if not NS.InCombat() and Accessible(bar) then
        pendingEnemyHide[bar] = nil
        if bar.enemyPowerShown then
            bar:Hide()
            bar.enemyPowerShown = nil
            bar.enemyPowerVisible = nil
        end
        bar:SetAlpha(1)
    else
        bar:SetAlpha(0)
        pendingEnemyHide[bar] = true
    end
    if bar.enemyPowerTextMode then private.Mouseover.PowerChanged(uf, bar.enemyPowerText) end
end

function Power.FlushPending()
    if NS.InCombat() or not next(pendingEnemyHide) then return end
    for bar in pairs(pendingEnemyHide) do
        pendingEnemyHide[bar] = nil
        if not bar.enemyPowerUnit and Accessible(bar) then
            if bar.enemyPowerShown then
                bar:Hide()
                bar.enemyPowerShown = nil
                bar.enemyPowerVisible = nil
            end
            bar:SetAlpha(1)
        end
    end
end

function Power.RestoreEnemy(uf)
    local state = enemyBars[uf]
    if not state then return end
    ReleaseEnemyBar(state.bar, uf)
    state.unit, state.plan = nil, nil
end

local function AnchorAllowed(frame, combat)
    if not Accessible(frame) then return false end
    local protected = frame:IsProtected()
    if not NS.Public(protected) or combat and protected then return false end
    local restricted = frame:IsAnchoringRestricted()
    return NS.Public(restricted) and type(restricted) == "boolean"
end

-- The bar is a child of health. Both reference regions are under the same
-- native unit frame, so their anchor-family restriction does not prohibit
-- an anchor within that family. A bound row can refresh its resource in
-- combat without changing any protected geometry.
local function CanAttach(uf, health, bottom, bar, combat)
    return AnchorAllowed(uf, combat) and AnchorAllowed(health, combat) and AnchorAllowed(bottom, combat)
        and (not bar or AnchorAllowed(bar, combat))
end

local function CreateEnemyBar(health)
    local bar = Enemy.Create(health)
    bar:SetScript("OnShow", OnEnemyPowerShown)
    bar:SetScript("OnHide", OnEnemyPowerHidden)
    bar:SetScript("OnEvent", OnEnemyPowerChanged)
    return bar
end

local function PaintEnemyBar(bar, plan)
    local color = plan.byType and PowerBarColor[bar.enemyPowerToken]
    if color then
        Enemy.Paint(bar, plan, color.r, color.g, color.b)
    else
        Enemy.Paint(bar, plan)
    end
    bar.enemyPowerSmooth = plan.interpolation
end

local function SetEnemyMaximum(bar, maxPower)
    if not NS.Public(maxPower) then
        bar.enemyPowerMaximum = nil
        bar:SetMinMaxValues(0, maxPower)
        if bar.enemyPowerLoss then Enemy.LossRange(bar, maxPower) end
    elseif bar.enemyPowerMaximum ~= maxPower then
        bar.enemyPowerMaximum = maxPower
        bar:SetMinMaxValues(0, maxPower)
        if bar.enemyPowerLoss then Enemy.LossRange(bar, maxPower) end
    end
end

local function RefreshEnemyResource(state, health, unit, source, uf)
    if state.unit ~= unit or state.source ~= source then ReleaseEnemyBar(state.bar, uf) end
    local powerType, token = Enemy.Resource(source)
    local maxPower = UnitPowerMax(unit, powerType)
    state.unit, state.source = unit, source
    if NS.Public(maxPower) and (type(maxPower) ~= "number" or maxPower <= 0) then
        ReleaseEnemyBar(state.bar, uf)
        return
    end
    local displayedType = powerType
    if displayedType == nil then
        displayedType, token = UnitPowerType(unit)
        if not NS.Public(token) or type(token) ~= "string" then token = nil end
    end
    if UnitHasPowerType and NS.Public(displayedType) and type(displayedType) == "number" then
        local hasPower = UnitHasPowerType(unit, displayedType)
        if NS.Public(hasPower) and hasPower == false then
            ReleaseEnemyBar(state.bar, uf)
            return
        end
    end
    local bar = state.bar
    if not bar then
        bar = CreateEnemyBar(health)
        state.bar = bar
    end
    bar.enemyPowerType = powerType
    bar.enemyPowerToken = token
    SetEnemyMaximum(bar, maxPower)
    return bar, maxPower
end

local function AttachEnemyBar(bar, unit, uf, scope, refreshResource)
    bar.enemyPowerUnit = unit
    pendingEnemyHide[bar] = nil
    bar:SetAlpha(1)
    if not bar.enemyPowerShown then
        bar.enemyPowerShown = true
        bar:Show()
    elseif bar.enemyPowerVisible then
        StartEnemyUpdates(bar)
    end
    if refreshResource and bar.enemyPowerTextMode then private.Mouseover.PowerChanged(uf, bar.enemyPowerText, scope) end
end

function Power.ApplyEnemy(uf, health, prefix, unit, refreshResource, scope)
    local state = enemyBars[uf]
    local names = private.FriendlyNames
    scope = scope or PlateScope(uf)
    local plan = enemyPlans[scope]
    if prefix ~= "enemy" or not unit or not plan or names and names.nameOnlyEnabled and names.IsNameOnly(uf) then
        if state and state.unit then Power.RestoreEnemy(uf) end
        return
    end
    local c = scope and Kinds.Views[scope] or PlateConfig(uf)
    if state and state.unit == unit and state.plan == plan and state.textRevision == enemyTextRevision and state.textScope == scope
        and not refreshResource then return end
    local bottom = uf.CastBarsContainer
    local bar = state and state.bar
    local previous = bar and bar.enemyPowerPlan
    local move = Enemy.GeometryChanged(previous, plan)
    local combat = NS.InCombat()
    local needShow = bar ~= nil and not bar.enemyPowerShown
    local layoutLocked = combat and (move or Enemy.Height(previous) ~= Enemy.Height(plan) or previous.border ~= plan.border
        or previous.slanted ~= plan.slanted or previous.slantedDirection ~= plan.slantedDirection)
    if not CanAttach(uf, health, bottom, bar, layoutLocked) or (needShow and not AnchorAllowed(bar, combat)) then
        Power.RestoreEnemy(uf)
        if combat then owner.pendingPlates[uf] = true end
        return
    end
    if not state then
        state = {}
        enemyBars[uf] = state
    end
    local refresh = refreshResource or state.unit ~= unit or state.source ~= plan.source
    local maximum
    if refresh then bar, maximum = RefreshEnemyResource(state, health, unit, plan.source, uf) end
    state.plan = plan
    if not bar or not refresh and not bar.enemyPowerUnit then return end
    if move then Enemy.Place(bar, health, bottom, plan) end
    local wasSmooth = bar.enemyPowerSmooth
    PaintEnemyBar(bar, plan)
    if plan.chunked or bar.enemyPowerLoss then
        if plan.chunked and not bar.enemyPowerLoss and combat and not AnchorAllowed(bar, true) then
            state.plan = nil
            owner.pendingPlates[uf] = true
        else
            if not refresh and plan.chunked and not bar.enemyPowerLoss then
                maximum = bar.enemyPowerMaximum or UnitPowerMax(unit, bar.enemyPowerType)
            end
            Enemy.PaintLoss(bar, plan, maximum)
            bar.enemyPowerChunked = plan.chunked
        end
    end
    local changedText = state.textRevision ~= enemyTextRevision or state.textScope ~= scope
    if changedText and combat and c.enemyPowerTextVisible and not AnchorAllowed(bar, true) then
        owner.pendingPlates[uf] = true
        changedText = false
    end
    if changedText then
        state.textRevision, state.textScope = enemyTextRevision, scope
        local font = c.enemyPowerTextVisible and NS.GlobalFontPath()
        local label = Enemy.PaintText(bar, c, font)
        bar.enemyPowerTextMode = label and (c.enemyPowerTextMode or 1) or nil
        bar.enemyPowerTextValue, bar.enemyPowerTextMax = nil, nil
    end
    if not bar.enemyPowerUnit then
        AttachEnemyBar(bar, unit, uf, scope, refreshResource)
    elseif bar.enemyPowerListening and (refresh or changedText or wasSmooth and not bar.enemyPowerSmooth) then
        WriteEnemyPower(bar, unit)
    end
end

function Power.EnemyBar(uf)
    local state = enemyBars[uf]
    local bar = state and state.bar
    if bar and bar.enemyPowerUnit then return bar end
end

function Power.TextRegion(uf)
    local state = enemyBars[uf]
    local bar = state and state.bar
    if bar and bar.enemyPowerUnit and bar.enemyPowerTextMode then return bar.enemyPowerText end
end

function Power.EnemyResourceChanged(uf, unit)
    local container = uf.HealthBarsContainer
    Power.ApplyEnemy(uf, container and container.healthBar, private.PlatePrefix(uf), unit, true)
    if private.Extensions.inUse then private.Extensions.RepaintLayers(uf) end
end

local function OnEnemyMaximumChanged(module, event, unit)
    if not NS.Public(unit) then return end
    if Power.enemyEnabled then
        local uf = module.activeUnits[unit]
        local isSuppressed = private.IsSkinSuppressed
        if Accessible(uf) and not (isSuppressed and isSuppressed(uf)) then
            NS.Dispatch(Power.EnemyResourceChanged, uf, unit)
        end
    end
    if extraTextEvents then private.Extensions.OnUnit(module, event, unit) end
end

function Power.SetExtraTextEvents(wanted)
    extraTextEvents = wanted == true
    if not owner then return end
    if extraTextEvents or Power.enemyEnabled then
        owner.context:Event(MAX_POWER_EVENT, OnEnemyMaximumChanged, ENEMY_POWER_EVENTS, private.Suite.NameplateUnits)
    else
        owner.context:RemoveEvent(MAX_POWER_EVENT)
    end
end

local function DisableEnemy()
    if not Power.enemyEnabled then return end
    Power.enemyEnabled = false
    for scope in pairs(enemyPlans) do enemyPlans[scope] = nil end
    Power.SetExtraTextEvents(extraTextEvents)
    for uf in pairs(enemyBars) do Power.RestoreEnemy(uf) end
end

-- Every plate type has its own row: its plan comes from its settings view and, unless the type keeps its own bar
-- look, from MSUF's shared bar look.
function Power.ConfigureEnemy()
    if not owner then return end
    local text, enabled = enemyTextRevision ~= 0, false
    for _, scope in ipairs(POWER_SCOPES) do
        local view = Kinds.Views[scope]
        local plan = Enemy.Plan(Style.BarSettings(view, not view.barsOverride and Style.SharedBars()), enemyPlans[scope])
        enemyPlans[scope] = plan.enabled and plan or nil
        enabled = enabled or plan.enabled
        text = text or view.enemyPowerTextVisible == true
    end
    if text then enemyTextRevision = enemyTextRevision + 1 end
    if not enabled then
        DisableEnemy()
        return
    end
    if not Power.enemyEnabled then
        Power.enemyEnabled = true
        Power.SetExtraTextEvents(extraTextEvents)
    end
end

function Power.Disable()
    if not owner then return end
    DisableEnemy()
    owner = nil
end
