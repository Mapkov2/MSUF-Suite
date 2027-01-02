local _, P = ...
local NS, S = P.NS, P.Suite
local X, L, T, E = NS.NameplateExtensions, P.ExtensionLayout, P.ExtensionText, P.ExtensionEffects
local Side, Skinned, Markers = NS.NameplateKinds.Side, NS.NameplateKinds.Skinned, P.UnitMarkers
local Extensions = { inUse = false }
P.Extensions = Extensions
local M, plan, context, hasFocus, targetState, focusState, hideEnemies, opacityCombat
local states, restores = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local castStates, subscribed = setmetatable({}, { __mode = "k" }), {}
local nativeRange, registeredSpell, RangeEvent = C_Spell.EnableSpellRangeCheck
local restoreFrame, hooked, metadataJob, allMetadata, ExpireInterrupts
local IN_COMBAT, RANGE_OWNER = { inCombat = true }, "MSUF_Suite_NameplateExtensions"

local function Safe(region) return not NS.IsSecret(region) and region and not NS.Safety.IsForbidden(region) end
local function PublicUnit(unit) return not NS.IsSecret(unit) and type(unit) == "string" end
local function Same(unit, other) local same = UnitIsUnit(unit, other) return not NS.IsSecret(same) and same == true end
local function Is(value, expected) return not NS.IsSecret(value) and value == expected end

local function FocusPresent()
    local exists = UnitExists("focus")
    if NS.IsSecret(exists) then return nil end
    if exists ~= true then return false end
    local hostile = UnitCanAttack("player", "focus")
    if NS.IsSecret(hostile) then return nil end
    return hostile == true
end

local function EnemyHidden(load, event)
    local usesCombat = load.enemyHideInCombat or load.enemyHideOutOfCombat or load.enemyHideOutOfCombatNoTarget
    local combat = usesCombat and NS.InCombat(event)
    if load.enemyHideInCombat and combat or load.enemyHideOutOfCombat and not combat then return true end
    if (load.enemyHideNoTarget or load.enemyHideOutOfCombatNoTarget and not combat)
        and Is(UnitExists("target"), false) then return true end
    if load.enemyHideInGroup or load.enemyHideSolo then
        local grouped = IsInGroup()
        if load.enemyHideInGroup and Is(grouped, true) or load.enemyHideSolo and Is(grouped, false) then return true end
    end
    if load.enemyHideInInstance and Is(IsInInstance(), true) then return true end
    if load.enemyHideInVehicle and (Is(UnitHasVehicleUI("player"), true) or Is(UnitInVehicle("player"), true)) then return true end
    if load.enemyHideMounted and Is(IsMounted(), true) or load.enemyHideResting and Is(IsResting(), true)
        or load.enemyHideStealthed and Is(IsStealthed(), true) then return true end
    return load.enemyHideInHousing == true and C_Housing and C_Housing.IsInsideHouseOrPlot
        and Is(C_Housing.IsInsideHouseOrPlot(), true) or false
end

local function ReadEnemyLoad(event)
    local hidden = plan.enemyLoad ~= nil and EnemyHidden(plan.enemyLoad, event)
    if hidden == hideEnemies then return false end
    hideEnemies = hidden
    return true
end

local function ReadContext(event)
    context, hasFocus = nil, nil
    if not plan.enabled then return end
    if plan.contextEnabled then local _, instanceType = IsInInstance() context = X.Context(instanceType) end
    if plan.focusReminder then hasFocus = FocusPresent() end
    local combat = plan.opacityCombat and NS.InCombat(event)
    local opacityChanged = combat ~= opacityCombat
    opacityCombat = combat
    return ReadEnemyLoad(event) or opacityChanged
end

local function RangeSubscription()
    local scope = targetState and targetState.interaction
    local spell = nativeRange and plan.range and targetState and targetState.visible and scope and scope.range
        and targetState.rangeSpell or nil
    if spell == registeredSpell then return end
    local previous = registeredSpell
    registeredSpell = spell
    if previous then S.SetNativeSpellRange(RANGE_OWNER, previous, false) end
    if spell then
        if not previous then M.context:Event("SPELL_RANGE_CHECK_UPDATE", RangeEvent, IN_COMBAT) end
        S.SetNativeSpellRange(RANGE_OWNER, spell, true)
    else
        M.context:RemoveEvent("SPELL_RANGE_CHECK_UPDATE")
    end
end

local function SeedRange(state)
    if state ~= targetState then
        state.range, state.rangeValue, state.rangeSeed, state.rangeSpell = nil, nil, nil, nil
        return
    end
    local scope = state.interaction
    local spell = scope and scope.range and scope.rangeSpell or 0
    if spell == state.rangeSeed then return end
    state.rangeSeed = spell
    local value
    if spell > 0 then
        local override = C_Spell.GetOverrideSpell(spell)
        if not NS.IsSecret(override) and type(override) == "number" and override > 0 then spell = override end
        value = C_Spell.IsSpellInRange(spell, state.unit)
    end
    state.range, state.rangeValue, state.rangeSpell = X.Range(value), value, spell > 0 and spell or nil
end

local function ReseedTarget()
    local state = targetState
    if not state or not Safe(state.uf) or not Same(state.unit, "target") then return end
    state.rangeSeed = nil
    SeedRange(state)
end

local function ApplyAlpha(state) L.PlateOpacity(state, opacityCombat, state == targetState) end

local function PlateLayers(state, force)
    if plan.opacity or state.plateFade or state.layers or plan.hideIncomingHeals then
        local scope = state.scope
        L.Layers(state, plan.opacity and plan.opacity[scope], force, plan[scope].hideIncomingHeals)
    end
end

local function Presentation(state, applying)
    local wasVisible = state.visible
    local visible, opacity, scale, placed = X.Visibility(plan, state.kind, context, state.casting)
    local enemy = plan.enemyLoad and X.IsEnemy(state.kind)
    local loadHidden = enemy and hideEnemies
    if loadHidden then visible = false end
    -- Blizzard holds the click area back in combat: hiding by place waits for it, load conditions do not, and a cast leaves it alone,
    -- because an area it took away could not come back in the fight.
    if not (L.HitTest(state, loadHidden or not placed) or placed or loadHidden) then visible = wasVisible ~= false end
    state.visible = visible
    if wasVisible and not visible then T.SuspendTooltip(state) end
    state.opacity, state.injured = opacity, enemy and plan.enemyLoad.enemyShowWhenInjured
    if plan.markers or state.unitMarker then Markers.Paint(state, plan.markers) end
    ApplyAlpha(state)
    local side = plan[state.scope]
    if state.focus then scale = scale * side.focusScale end
    if state.casting then scale = scale * side.castScale end
    L.Scale(state, scale)
    L.Name(state)
    if L.Mutable(state, state.uf) then
        if visible and state.tooltipSuspended then T.Apply(state, "TOOLTIP_DATA_UPDATE") end
        E.Reminder(state, plan.focusReminder and hasFocus == false
            and (state.relevant or state.casting == true and state.kind == "enemyNpc"))
        E.Range(state, state == targetState)
        if not applying and wasVisible ~= nil and wasVisible ~= visible then E.HealthVisuals(state) end
    end
    if state == targetState then RangeSubscription() end
end

local function ArmInterrupts()
    local earliest
    for _, state in pairs(states) do
        local at = state.interruptUntil
        if at and (not earliest or at < earliest) then earliest = at end
    end
    if earliest then
        M.context:After(math.max(0, earliest - GetTime()), ExpireInterrupts)
    else
        M.context:Cancel(ExpireInterrupts)
    end
end
ExpireInterrupts = function()
    local now = GetTime()
    for _, state in pairs(states) do
        if state.interruptUntil and state.interruptUntil <= now then
            if L.Mutable(state, state.uf) then E.EndInterrupt(state) else state.interruptUntil, state.interruptExpired = nil, true end
        end
    end
    ArmInterrupts()
end

local function Retire(state, releasing)
    if not L.Restore(state, releasing) then
        T.Unwatch(state)
        return false
    end
    T.Hide(state)
    T.Invalidate(state)
    E.Hide(state)
    if state.unitMarker then Markers.Release(state) end
    state.unit, state.plan, state.casting, state.castID, state.interruptExpired = nil, nil, nil, nil, nil
    state.watchesCast, state.castPresentation = nil, nil
    state.focus, state.relevant, state.range, state.rangeValue, state.visible = nil, nil, nil, nil, nil
    state.rangeSeed, state.rangeSpell, state.interaction = nil, nil, nil
    state.opacity, state.injured = nil, nil
    if targetState == state then targetState = nil RangeSubscription() end
    if focusState == state then focusState = nil end
    return true
end
local function FlushRestores()
    for state in pairs(restores) do if Retire(state) then restores[state] = nil end end
    if restoreFrame and not next(restores) then restoreFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    Extensions.inUse = plan and plan.enabled or next(restores) ~= nil
end
local function RestoreEvent() NS.Dispatch(FlushRestores) end
local function ArmRestores()
    if not restoreFrame then restoreFrame = S.CreateFrame("Frame") restoreFrame:SetScript("OnEvent", RestoreEvent) end
    restoreFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    Extensions.inUse = true
end
function Extensions.Restore(uf, releasing)
    local state = states[uf]
    if not state or not state.unit then return end
    if targetState == state then targetState = nil RangeSubscription() end
    if focusState == state then focusState = nil end
    if Retire(state, releasing) then
        restores[state] = nil
    else
        if Safe(uf) then E.Suspend(state) end
        restores[state] = true
        ArmRestores()
    end
end

function Extensions.BeforeNameFilter(uf)
    local state = states[uf]
    if state then
        L.RestoreName(state)
        E.HideIdentity(state)
    end
end

function Extensions.ResumeName(uf)
    local state = states[uf]
    if state and state.unit and M.activeUnits[state.unit] == uf and not restores[state] then
        L.Name(state)
        if plan.identity and L.Mutable(state, uf) then E.Identity(state) end
    end
end

local function CastPresent(unit)
    local duration = UnitCastingDuration(unit)
    if NS.IsSecret(duration) then return nil end
    if duration ~= nil then return true end
    duration = UnitChannelDuration(unit)
    if NS.IsSecret(duration) then return nil end
    return duration ~= nil
end
local function NativeCastShown(cast)
    local state = castStates[cast]
    if not state or not state.castPresentation or state.cast ~= cast or restores[state]
        or not state.unit or not M.active or not Extensions.usesCasts or not Safe(state.uf) then return end
    local casting = CastPresent(state.unit)
    if casting ~= state.casting then state.casting = casting Presentation(state) end
end
local function NativeCastHidden(cast)
    local state = castStates[cast]
    if not state or state.casting == false or not state.castPresentation or state.cast ~= cast or restores[state]
        or not state.unit or not M.active or not Extensions.usesCasts or not Safe(state.uf) then return end
    state.casting = false
    Presentation(state)
end

local function ObserveCast(state, changedBar)
    local kind, side = state.kind, plan[state.scope]
    if state.interruptExpired or state.interruptVisual and state.interruptVisual.active and not (state.interruptUntil and side.interrupt) then
        local timed = state.interruptUntil
        E.EndInterrupt(state)
        state.interruptExpired = nil
        if timed then ArmInterrupts() end
    end
    local rule = plan.kinds[kind]
    local pres = Extensions.usesCasts and (side.nameCast > 1 or side.castScale ~= 1
        or plan.focusReminder and kind == "enemyNpc" or plan.contextEnabled and rule and rule.castVisibility > 1)
    if not pres and not (Extensions.usesCasts and side.interrupt) then
        state.watchesCast, state.castPresentation, state.casting, state.castID = nil, nil, nil, nil
        return
    end
    state.watchesCast = true
    if not pres then
        state.castPresentation, state.casting = nil, nil
        return
    end
    if not state.castPresentation or changedBar then state.casting = CastPresent(state.unit) end
    state.castPresentation = true
    local cast = state.cast
    if not cast then return end
    local previous = castStates[cast]
    castStates[cast] = state
    if previous then return end
    cast:HookScript("OnShow", NativeCastShown)
    NS.Safety.HookScript(cast, "OnHide", NativeCastHidden)
end
local function PresentIfLive(state)
    if not state or not state.unit or restores[state] or not Safe(state.uf) then return end
    if not plan.pull or plan.range or plan.focusScaled then return Presentation(state) end
    if opacityCombat and state.plateFade and state.plateFade.pull then ApplyAlpha(state) end
end

-- Every plan has its own entries, so a new plan, plate type or display starts the texts, anchors and click area over.
local function SetInteraction(state, focused)
    local prev = focusState
    state.focus = focused
    if focused or prev == state then focusState = focused and state or nil end
    if focused and prev and prev ~= state then
        prev.focus, prev.idle = false, nil
        PresentIfLive(prev)
    end
    local entry = plan.interaction[state.scope]
    if entry ~= state.interaction then
        state.interaction, state.hitPlan, state.layoutPlan = entry, nil, nil
        state.plate = (not entry.nativeClicks or state.hitOriginal) and C_NamePlate.GetNamePlateForUnit(state.unit) -- none: click area untouched
        T.Invalidate(state)
    end
end

function Extensions.Apply(uf, health, cast, prefix, unit, styled, kind)
    if not M.active or not plan or not plan.enabled or not styled or not PublicUnit(unit)
        or plan.questTextOnly and not P.FriendlyNames.KeepsQuestText(uf) then
        Extensions.Restore(uf)
        return
    end
    if plan.onlyMoved then
        local entry = plan.interaction[X.OpacityScope(kind or P.UnitKinds[uf]) or prefix]
        if not (entry and entry.movedName) then
            if states[uf] then Extensions.Restore(uf) end
            return
        end
        local current = states[uf]
        if current and current.unit == unit and current.hitPlan == plan and current.interaction == entry
            and not restores[current] and Safe(health) and current.health == health then return end
    end
    if not Safe(uf) or not Safe(health) then return end
    if plan.identityOnly then
        local player = kind or P.UnitKinds[uf]
        if plan[prefix].identity == 1 or player and player ~= "friendlyName" and player ~= "friendlyPlayer" and player ~= "enemyPlayer" then
            if states[uf] then Extensions.Restore(uf) end
            return
        end
    end
    local state = states[uf]
    if state and state.unit and (state.unit ~= unit or restores[state]) then
        Extensions.Restore(uf)
        if restores[state] then return end
    end
    if not state then state = { uf = uf, health = health, owner = M } states[uf] = state end
    local mutable = L.Mutable(state, uf)
    state.unit = unit
    local previousCast = state.cast
    state.health, state.cast, state.prefix, state.plan = health, Safe(cast) and cast or nil, prefix, plan
    P.Layout.Observe(uf)
    state.kind = kind or plan.promotes and X.PlateKind(uf, unit, P.UnitKinds[uf]) or P.UnitKinds[uf] or X.UnitKind(uf, unit)
    local scope = X.OpacityScope(state.kind) or prefix
    if scope ~= state.scope then state.layoutPlan, state.scope = nil, scope end
    ObserveCast(state, state.cast ~= previousCast)
    local targeted, focused = L.ReadSelection(state, plan, scope, opacityCombat)
    SetInteraction(state, focused)
    if targeted then
        local prev = targetState
        targetState = state
        if prev and prev ~= state then
            prev.idle = nil
            if plan.range and prev.unit and not restores[prev] then SeedRange(prev) end
            PresentIfLive(prev)
        end
    elseif targetState == state then
        targetState = nil
    end
    state.relevant = E.Relevant(state)
    if plan.range then SeedRange(state) end
    if plan.castLayout or state.baseCastLevel ~= nil or state.iconMoved or state.raidMoved then L.Anchors(state) end
    -- E.Suspend hid the texts of a frame that left in combat. Every plate type shows them again, before the layers read their alpha.
    if state.suspended and mutable then E.Resume(state) end
    PlateLayers(state, true)
    Presentation(state, true)
    if mutable then
        local names = P.FriendlyNames
        T.Apply(state)
        if names.nameOnlyEnabled and names.IsNameOnly(uf) then E.HideBar(state) else E.HealthVisuals(state) end
        if plan.identity or state.classIcon or state.factionIcon then E.Identity(state) end
    end
end

function Extensions.RefreshRole(uf)
    if not plan.focusReminder then return end
    local state = states[uf]
    if not state or not state.unit or restores[state] then return end
    local relevant = E.Relevant(state)
    if relevant == state.relevant then return end
    state.relevant = relevant
    if L.Mutable(state, uf) then E.Reminder(state, hasFocus == false and (relevant or state.casting == true)) end
end

function Extensions.RepaintLayers(uf)
    local state = states[uf]
    if not state or not state.unit or restores[state] or not state.layerFade then return end
    if not Safe(uf) or not Safe(state.health) then return end
    PlateLayers(state, true)
    L.Name(state, true)
end
local function UpdateKind(uf, unit, event)
    local state = states[uf]
    if not state or restores[state] or state.unit ~= unit then return end
    local kind = X.PlateKind(uf, unit, P.UnitKinds[uf])
    if kind == state.kind then
        if event ~= "UNIT_FLAGS" or not opacityCombat or not state.plateFade or not state.plateFade.pull then return end
        state.idle = nil
        return ApplyAlpha(state)
    end
    state.idle = nil
    state.kind, state.scope = kind, X.OpacityScope(kind) or state.prefix
    state.relevant = E.Relevant(state)
    ObserveCast(state)
    local side, wasVisible = plan[state.scope], state.visible
    SetInteraction(state, (side.focusScale ~= 1 or plan.pull) and M.focusUF == uf)
    if plan.range and state == targetState then SeedRange(state) end
    if plan.castLayout or state.baseCastLevel ~= nil or state.iconMoved or state.raidMoved then L.Anchors(state) end
    PlateLayers(state)
    Presentation(state)
    if not L.Mutable(state, uf) then return end
    if wasVisible and state.visible then E.HealthVisuals(state, true) end
    T.Apply(state)
end
local function NeutralEvent(module, event, unit)
    module.unitEvents(module, event, unit)
    if not PublicUnit(unit) then return end
    local uf = module.activeUnits[unit]
    if not Safe(uf) or P.IsSkinSuppressed and P.IsSkinSuppressed(uf) then return end
    local features = P.EasyFeatures
    if features and features.splitEnemyPatterns then features.UpdatePatternScope(uf, unit) end
    if plan.promotes and P.PlatePrefix(uf) == "enemy" then UpdateKind(uf, unit, event) end
end
function Extensions.NeutralHandler()
    local features = P.EasyFeatures
    if plan.promotes or features and features.splitEnemyPatterns then return NeutralEvent end
end

local function DataEvent(_, event, unit, powerToken)
    if not M.active or not plan.enabled or NS.IsSecret(unit) or type(unit) ~= "string" then return end
    local uf = M.activeUnits[unit]
    local state = uf and states[uf]
    if not state or restores[state] or state.unit ~= unit or not Safe(uf) then return end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if state.injured and state.visible then ApplyAlpha(state) end
        local trail = plan.smoothHealth and state.changeBar
        if trail and trail.active and not state.suspended then E.UpdateHealthChange(state, event) end
        if plan.execute and event == "UNIT_HEALTH" and (state.executeVisual or state.plan[state.scope].executeCurve)
            and L.Mutable(state, uf) then E.Execute(state) end
        return
    end
    local scope = state.interaction
    if event ~= "UNIT_NAME_UPDATE" and not (scope and scope.textRoutes[event]) then
        if state.metadataReady and state.textPlan == scope
            or not plan.neutralQuestText and (not scope or #scope.slots == 0 and not scope.titleSlot) then return end
    end
    if not L.Mutable(state, uf) then return end
    if event == "UNIT_NAME_UPDATE" then
        state.metadataReady = nil
        if plan.identity then E.Identity(state) end
    end
    T.Apply(state, event, powerToken)
end

local function TargetEvent(module, event, unit)
    module:OnAggroTargetChanged(unit)
    if Extensions.unitEvents and Extensions.unitEvents[event] then DataEvent(module, event, unit) end
end

local needsNameData, nameEventUnits
local function BoundUnit(module, unit)
    if not PublicUnit(unit) then return end
    if unit == "target" then
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        local uf = Safe(plate) and Is(plate:CanBeAccessedInContext(), true) and plate.UnitFrame
        unit = Safe(uf) and Is(uf:CanBeAccessedInContext(), true) and uf.unit
        if not PublicUnit(unit) or module.activeUnits[unit] ~= uf then return end
    end
    return unit
end

local function NameEvent(module, event, unit)
    unit = BoundUnit(module, unit)
    if not unit then return end
    local uf = module.activeUnits[unit]
    if uf and P.FriendlyNames.managedNames then P.FriendlyNames.RepairMissing(uf, unit) end
    if needsNameData then DataEvent(module, event, unit) end
end

function Extensions.RefreshMarkers(module, event, unit)
    if plan.markers then Markers.Refresh(plan.markers, event, BoundUnit(module, unit), states, module.activeUnits, restores, Presentation) end
end

function Extensions.OnUnit(_, event, unit, powerToken)
    if event == "UNIT_NAME_UPDATE" or Extensions.unitEvents and Extensions.unitEvents[event] then DataEvent(M, event, unit, powerToken) end
end

local function MetadataPass()
    if not M.active then return end
    local full = allMetadata
    if full then for _, state in pairs(states) do T.pendingMetadata[state] = true end allMetadata = nil end
    for state in pairs(T.pendingMetadata) do
        T.pendingMetadata[state] = nil
        if state.unit and M.activeUnits[state.unit] == state.uf and not restores[state] and L.Mutable(state, state.uf) then
            if full then state.metadataReady = nil T.Apply(state) else T.Apply(state, "TOOLTIP_DATA_UPDATE") end
        end
    end
end

function Extensions.OnMetadata() if metadataJob then allMetadata = true metadataJob:Request() end end
function Extensions.OnQuestMetadata() if metadataJob and T.QueueQuests() then metadataJob:Request() end end

local function TooltipChanged(_, event, id)
    if not metadataJob then return end
    if event == "UNIT_PHASE" then
        if not PublicUnit(id) then return end
        if id ~= "player" then
            local token = BoundUnit(M, id)
            if token and T.QueueUnit(states[M.activeUnits[token]]) then metadataJob:Request() end
            return
        end
    end
    if event ~= "TOOLTIP_DATA_UPDATE" then id = nil end
    if T.QueueTooltips(id) then metadataJob:Request() end
end

RangeEvent = function(_, _, spell, inRange, checksRange)
    local state = targetState
    if NS.IsSecret(spell) or spell ~= registeredSpell or not state or not state.unit then return end
    if not Safe(state.uf) or not Same(state.unit, "target") then return end
    local checked = not NS.IsSecret(checksRange) and checksRange == true
    local caps = NS.Client and NS.Client.SecretCaps
    if checked and caps and NS.IsSecret(inRange) and not NS.Client.HasSecretCaps(inRange, caps.Toggle) then
        inRange = C_Spell.IsSpellInRange(spell, state.unit)
    end
    local range = checked and X.Range(inRange) or 3
    if state.range ~= range or checked and NS.IsSecret(inRange) or NS.IsSecret(state.rangeValue) then
        state.range, state.rangeValue = range, nil
        if checked then state.rangeValue = inRange end
        ApplyAlpha(state)
        if state.interaction.rangeText and L.Mutable(state, state.uf) then E.Range(state, true) end
    end
end

local START = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_EMPOWER_START = true }
local STOP = { UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true, UNIT_SPELLCAST_EMPOWER_STOP = true }

function Extensions.OnCast(_, event, unit, _, _, fourth, fifth, sixth)
    if not Extensions.usesCasts or not (START[event] or STOP[event]) or not PublicUnit(unit) then return end
    local uf = M.activeUnits[unit]
    local state = uf and states[uf]
    if not state or not state.watchesCast or restores[state] or state.unit ~= unit or not Safe(uf) then return end
    local interrupt, wasCasting = plan[state.scope].interrupt, state.casting
    if START[event] then
        if state.castPresentation then state.casting = true end
        state.castID = not NS.IsSecret(fourth) and fourth or nil
        if interrupt and (state.interruptUntil or state.interruptExpired or state.interruptVisual and state.interruptVisual.active) then
            E.EndInterrupt(state)
            state.interruptExpired = nil
        end
    else
        local castID, interrupter = fourth, nil
        if event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            castID, interrupter = fifth, fourth
        elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
            castID, interrupter = sixth, fifth
        end
        if not NS.IsSecret(castID) and castID ~= nil and state.castID ~= nil and castID ~= state.castID then return end
        if state.castPresentation then state.casting = false end
        local interrupted = interrupt and (event == "UNIT_SPELLCAST_INTERRUPTED"
            or not NS.IsSecret(interrupter) and type(interrupter) == "string" and interrupter ~= ""
            or event == "UNIT_SPELLCAST_EMPOWER_STOP" and not NS.IsSecret(fourth) and fourth == false)
        if interrupted and L.Mutable(state, uf) then E.Interrupt(state, interrupter) ArmInterrupts() end
    end
    if state.castPresentation and state.casting ~= wasCasting then Presentation(state) end
end

local function PlateState(token)
    local plate = C_NamePlate.GetNamePlateForUnit(token)
    local uf = Safe(plate) and plate.UnitFrame
    local state = Safe(uf) and states[uf]
    if state and state.unit and not restores[state] then return state end
end

function Extensions.OnSelection(kind)
    if not plan or not plan.enabled or not M.active then return end
    local loadChanged = plan.enemyLoad ~= nil and ReadEnemyLoad()
    local oldFocus = hasFocus
    if plan.focusReminder then hasFocus = FocusPresent() else hasFocus = nil end
    local reminderChanged = plan.focusReminder and hasFocus ~= oldFocus
    local prevTarget, newTarget, prevFocus, newFocus = targetState, targetState, focusState, focusState
    if (plan.range or plan.pull) and kind ~= "focus" then
        newTarget = PlateState("target")
        if newTarget ~= prevTarget then
            targetState = newTarget
            if prevTarget then prevTarget.idle = nil end
            if plan.range and prevTarget and prevTarget.unit and not restores[prevTarget] then SeedRange(prevTarget) end
            if plan.range and newTarget then SeedRange(newTarget) end
        end
    end
    if (plan.focusScaled or plan.pull) and kind ~= "target" then
        newFocus = PlateState("focus")
        if newFocus and not plan.pull and plan[newFocus.scope].focusScale == 1 then newFocus = nil end
        if newFocus ~= prevFocus then
            focusState = newFocus
            if prevFocus then prevFocus.focus, prevFocus.idle = false, nil end
            if newFocus then newFocus.focus = true end
        end
    end
    local tChanged, fChanged = prevTarget ~= newTarget, prevFocus ~= newFocus
    if loadChanged or reminderChanged then
        for _, state in pairs(states) do
            if state.unit and not restores[state] and Safe(state.uf)
                and (tChanged and (state == prevTarget or state == newTarget)
                    or fChanged and (state == prevFocus or state == newFocus)
                    or loadChanged and X.IsEnemy(state.kind) or reminderChanged and state.kind == "enemyNpc") then
                Presentation(state)
            end
        end
    else
        if tChanged then PresentIfLive(prevTarget) PresentIfLive(newTarget) end
        if fChanged then
            if prevFocus ~= prevTarget and prevFocus ~= newTarget then PresentIfLive(prevFocus) end
            if newFocus ~= prevTarget and newFocus ~= newTarget then PresentIfLive(newFocus) end
        end
    end
    if plan.range then RangeSubscription() end
end

function Extensions.OnContext(changed, event)
    if not plan or not plan.enabled or not M.active then return end
    local oldContext, oldFocus = context, hasFocus
    local loadChanged = ReadContext(event)
    if event == "PLAYER_ENTERING_WORLD" then ReseedTarget() end
    local markersChanged = plan.markers and Markers.Context(plan.markers)
    if event == "GROUP_ROSTER_UPDATE" then Extensions.RefreshMarkers(M, event) end
    if changed == false and not loadChanged and not markersChanged and oldContext == context and oldFocus == hasFocus then return end
    for _, state in pairs(states) do
        if state.unit and not restores[state] and Safe(state.uf) then
            state.metadataReady, state.idle = nil, nil
            state.relevant = E.Relevant(state)
            Presentation(state)
            if L.Mutable(state, state.uf) then T.Apply(state) end
        end
    end
end

function Extensions.RangeSpellChanged()
    local bridge = NS.HostBridge
    if bridge and bridge.NameplateRangeSpell then
        for _, entry in pairs(plan.interaction) do
            if entry.rangeAuto then entry.rangeSpell = bridge.NameplateRangeSpell(entry.friendly) end
        end
    end
    if not targetState then return end
    ReseedTarget()
    if targetState and Safe(targetState.uf) then Presentation(targetState) end
end

local function RefreshCombatLoad(loadChanged, combatChanged)
    if not loadChanged and not combatChanged then return end
    for _, state in pairs(states) do
        if state.unit and not restores[state] and Safe(state.uf) then
            if combatChanged then state.idle = nil end
            if loadChanged and X.IsEnemy(state.kind) then
                Presentation(state)
            elseif combatChanged and state.plateFade then
                ApplyAlpha(state)
            end
        end
    end
end

function Extensions.OnCombatEnded()
    FlushRestores()
    if not plan or not plan.enabled or not M.active then return end
    local loadChanged = plan.enemyLoad ~= nil and ReadEnemyLoad("PLAYER_REGEN_ENABLED")
    local combatChanged = plan.opacityCombat and opacityCombat == true
    if combatChanged then opacityCombat = false end
    RefreshCombatLoad(loadChanged, combatChanged)
    if plan.neutralQuestText then Extensions.OnQuestMetadata() end
end

local function NativeAnchors(uf)
    local state = states[uf]
    if not state or restores[state] or not state.unit or not M.active or not plan.enabled then return end
    -- Native anchors can resize the name span without changing the unit or its text.
    if state.classIcon and state.classIcon.shown and M.activeUnits[state.unit] == uf and L.Mutable(state, uf) then
        E.Identity(state)
    end
    if not plan.castLayout and not state.raidMoved and not state.iconMoved and state.baseCastLevel == nil then return end
    state.raidMoved, state.iconMoved, state.layoutPlan = nil, nil, nil
    L.Anchors(state, true)
end
Extensions.OnAnchors, Extensions.ApplyAlpha = NativeAnchors, ApplyAlpha

local function NativeHitTest(uf)
    if P.SkinScopes.OnHitTest(uf) then return end
    local state = states[uf]
    if not state or not state.unit then return end
    L.NativeHitTest(state)
    if not restores[state] and M.active and plan.enabled and L.Mutable(state, uf) then Presentation(state) end
end

local function Subscribe(event, callback, wanted, unit)
    if wanted then
        local units = unit or event:sub(1, 5) == "UNIT_" and S.NameplateUnits or nil
        M.context:Event(event, callback, IN_COMBAT, units)
        subscribed[event] = true
    elseif subscribed[event] then
        M.context:RemoveEvent(event)
        subscribed[event] = nil
    end
end

local function EnemyLoadEvent(_, event, unit)
    if not M.active then return end
    if (event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE") and (not PublicUnit(unit) or unit ~= "player") then return end
    local changed = ReadEnemyLoad(event)
    local combatChanged = event == "PLAYER_REGEN_DISABLED" and plan.opacityCombat and not opacityCombat
    if combatChanged then opacityCombat = true end
    RefreshCombatLoad(changed, combatChanged)
end

local LOAD_EVENTS = {
    { "PLAYER_REGEN_DISABLED", "enemyHideInCombat", "enemyHideOutOfCombat", "enemyHideOutOfCombatNoTarget" },
    { "UNIT_ENTERED_VEHICLE", "enemyHideInVehicle" },
    { "UNIT_EXITED_VEHICLE", "enemyHideInVehicle" },
    { "UPDATE_VEHICLE_ACTIONBAR", "enemyHideInVehicle" },
    { "PLAYER_MOUNT_DISPLAY_CHANGED", "enemyHideMounted" },
    { "PLAYER_UPDATE_RESTING", "enemyHideResting" },
    { "UPDATE_STEALTH", "enemyHideStealthed" },
    { "HOUSE_PLOT_ENTERED", "enemyHideInHousing" },
    { "HOUSE_PLOT_EXITED", "enemyHideInHousing" },
}

local function SubscribeEnemyLoad(load, fadeCombat)
    for _, entry in ipairs(LOAD_EVENTS) do
        local event, first, second, third = unpack(entry)
        local needed = event == "PLAYER_REGEN_DISABLED" and fadeCombat or load and (load[first] or load[second] or load[third])
        local unit = first == "enemyHideInVehicle" and event:sub(1, 5) == "UNIT_" and "player" or nil
        Subscribe(event, EnemyLoadEvent, needed, unit)
    end
end

local function Subscriptions()
    local sources, enabled = plan.sources, plan.enabled and M.active
    local load = enabled and plan.enemyLoad
    local injured = load and load.enemyShowWhenInjured
    SubscribeEnemyLoad(load, enabled and plan.opacityCombat)
    Subscribe("UNIT_HEALTH", DataEvent, enabled and (plan.execute or injured or plan.smoothHealth))
    Subscribe("UNIT_MAXHEALTH", DataEvent, injured or enabled and plan.smoothHealth)
    local aggro = M.active and P.Selection.aggroEnabled
    Subscribe("UNIT_TARGET", aggro and TargetEvent or DataEvent, aggro or enabled and (sources[2] or sources[7]))
    needsNameData = enabled and (sources[2] or sources[3] or sources[4] or sources[5] or plan.identity or plan.neutralQuestText)
    local managed = M.active and P.FriendlyNames.managedNames
    -- The router retains the first native unit filter until unregistration.
    -- Both consumers share this stable filter when a setting changes.
    if (managed or needsNameData) and not nameEventUnits then
        nameEventUnits = { unpack(S.NameplateUnits) }
        nameEventUnits[#nameEventUnits + 1] = "target"
        nameEventUnits[#nameEventUnits + 1] = "player"
    end
    Subscribe("UNIT_NAME_UPDATE", NameEvent, managed or needsNameData, nameEventUnits)
    if Markers then Markers.Events(Subscribe, Extensions.RefreshMarkers, enabled and plan.markers) end
    Subscribe("UNIT_POWER_UPDATE", DataEvent, enabled and sources[8])
    P.Power.SetExtraTextEvents(enabled and sources[8])
    Subscribe("UNIT_ABSORB_AMOUNT_CHANGED", DataEvent, enabled and sources[9])
    Subscribe("UPDATE_SHAPESHIFT_FORM", Extensions.RangeSpellChanged, enabled and plan.range)
    Extensions.usesQuestText = enabled and (sources[3] or plan.neutralQuestText)
    local metadata = enabled and (Extensions.usesQuestText or sources[4] or sources[5] or sources[10])
    local tooltip = enabled and (Extensions.usesQuestText or sources[5])
    T.ConfigureSparse(tooltip and M.context, MetadataPass)
    Subscribe("TOOLTIP_DATA_UPDATE", TooltipChanged, tooltip)
    Subscribe("UNIT_PHASE", TooltipChanged, tooltip, nameEventUnits)
    Subscribe("QUEST_ACCEPTED", TooltipChanged, enabled and sources[5])
    Subscribe("QUEST_REMOVED", TooltipChanged, enabled and sources[5])
    Subscribe("QUEST_TURNED_IN", TooltipChanged, enabled and sources[5])
    Subscribe("CHALLENGE_MODE_START", Extensions.OnMetadata, metadata and sources[10])
    Subscribe("CHALLENGE_MODE_COMPLETED", Extensions.OnMetadata, metadata and sources[10])
    Subscribe("PLAYER_GUILD_UPDATE", Extensions.OnMetadata, metadata and sources[4])
    Extensions.usesMetadata = metadata or false
    if metadata then
        metadataJob = metadataJob or M.context:Coalesce(.5, MetadataPass)
    elseif metadataJob then
        metadataJob:Cancel()
        metadataJob, allMetadata = nil, nil
    end
end

local function NeedsCasts()
    local c = M.config
    if not plan.enabled or not (c.enemy or c.friendly) then return false end
    if plan.interrupt or plan.focusReminder and c.enemy or plan.castScaled then return true end
    for _, scope in ipairs(X.OpacityScopes) do
        if c[Side[scope]] and plan[scope].nameCast > 1 then return true end
    end
    if plan.contextEnabled then
        for _, kind in pairs(plan.kinds) do if kind.castVisibility > 1 then return true end end
    end
    return false
end

function Extensions.Configure(module)
    M = module
    local hadInterrupt = plan and plan.enabled and plan.interrupt
    plan = X.Plan(module.config, P.Layout.MovesName)
    if Markers then Markers.Extend(plan, module.config) end
    if plan.markers then plan.identityOnly = false end
    if plan.movedNames then
        plan.onlyMoved = not plan.enabled
        plan.enabled, plan.identityOnly, plan.questTextOnly = true, false, false
    end
    plan.enabled = plan.enabled and Skinned.any
    if plan.enabled and plan.range then
        for _, scope in pairs(plan.interaction) do
            if scope.range and scope.rangeSpell > 0 then
                local exists = C_Spell.DoesSpellExist(scope.rangeSpell)
                if NS.IsSecret(exists) or exists ~= true then scope.rangeSpell = 0 end
            end
        end
    end
    Extensions.unitEvents = plan.enabled and T.Configure(plan.interaction) or nil
    ReadContext()
    E.Configure(plan)
    if hadInterrupt and not (plan.enabled and plan.interrupt) then
        M.context:Cancel(ExpireInterrupts)
        for _, state in pairs(states) do
            if state.interruptUntil or state.interruptExpired then
                E.EndInterrupt(state)
                state.interruptExpired = nil
            end
        end
    end
    Extensions.inUse, Extensions.names = plan.enabled or next(restores) ~= nil, plan.enabled and plan.names and Skinned.friendly
    Extensions.usesRange, Extensions.objectives = plan.enabled and plan.range, plan.markers and plan.markers.objectives
    Extensions.usesCasts, Extensions.nameCasts = NeedsCasts(), Extensions.names and plan.nameCasts
    if not hooked and (P.IsSkinSuppressed or plan.enabled and (plan.contextEnabled or plan.enemyLoad or plan.clickbox))
        and type(NamePlateUnitFrameMixin.UpdateHitTestArea) == "function" then
        hooked = true
        P.HookPlates("UpdateHitTestArea", NativeHitTest)
    end
    Subscriptions()
    for uf, state in pairs(states) do
        if not plan.enabled or state.kind == "friendlyName" and not Extensions.names then Extensions.Restore(uf) end
    end
    if not plan.enabled then Extensions.inUse = next(restores) ~= nil end
    if not plan.range and not plan.pull then targetState = nil end
    if not plan.focusScaled and not plan.pull then focusState = nil end
    RangeSubscription()
end

function Extensions.Disable()
    if not M then return end
    plan.enabled, plan.range, Extensions.names, Extensions.nameCasts = false, false, nil, nil
    Extensions.usesRange, Extensions.usesCasts, Extensions.unitEvents, Extensions.objectives = nil, nil, nil, nil
    Subscriptions()
    for uf in pairs(states) do Extensions.Restore(uf) end
    targetState, focusState = nil, nil
    RangeSubscription()
    M.context:Cancel(ExpireInterrupts)
    if metadataJob then metadataJob:Cancel() metadataJob = nil end
    Extensions.inUse = next(restores) ~= nil
end

function Extensions.Bind(module) M = module end
