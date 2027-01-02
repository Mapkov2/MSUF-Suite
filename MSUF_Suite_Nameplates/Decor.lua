local _, private = ...
local NS = private.NS
local IsSecret = NS.IsSecret
local Draw = NS.NameplateStyle.Decor
local Decor = {}
private.Decor = Decor
local Kinds = NS.NameplateKinds
local module, targetState
-- The decoration plan of each plate type (Configure).
local plans = {}
local states = setmetatable({}, { __mode = "k" })
local byCast = setmetatable({}, { __mode = "k" })

local function Safe(frame)
    return not IsSecret(frame) and frame and not NS.Safety.IsForbidden(frame)
end

local function Blocked(uf, health)
    if not NS.InCombat() then return false end
    local protected = uf:IsProtected()
    if IsSecret(protected) or protected then return true end
    protected = health:IsProtected()
    return IsSecret(protected) or protected
end

local function CastShown(cast)
    if not Safe(cast) then return false end
    local shown = cast:IsShown()
    return NS.Public(shown) and shown == true
end

local function Identity(unit, other)
    if IsSecret(unit) or not unit then return false end
    local same = UnitIsUnit(unit, other)
    return NS.Public(same) and same == true
end

local function CastVisibility(cast)
    local state = byCast[cast]
    if not state or not module.active or not state.plan then return end
    local p = state.plan
    if not p.outer then return end
    if Blocked(state.parent, state.health) then
        module.pendingPlates[state.parent] = true
        return
    end
    Draw.PaintCast(state, p, state.target, state.focus, CastShown(cast))
end

function Decor.Configure(owner)
    module = owner
    Decor.inUse = false
    for _, scope in ipairs(Kinds.List) do
        plans[scope] = Draw.Plan(owner.barSettings[scope], Kinds.Side[scope])
        Decor.inUse = Decor.inUse or plans[scope].active
    end
    if not Decor.inUse then Decor.Disable() end
end

-- The plate driver can paint the new target before PLAYER_TARGET_CHANGED.
-- Release the previous glow before its owner is replaced in either order.
local function ClearTarget()
    local old = targetState
    targetState = nil
    old.target = false
    if not Safe(old.health) or not Safe(old.parent) then return end
    if Blocked(old.parent, old.health) then
        module.pendingPlates[old.parent] = true
        return
    end
    Draw.PaintCast(old, old.plan, false, old.focus, CastShown(old.cast))
end

function Decor.Paint(uf, health, cast, scope, unit)
    local p = plans[scope]
    if not p or not p.active then return Decor.Restore(health) end
    if not Safe(uf) or not Safe(health) then return end
    local state = states[health]
    if Blocked(uf, health) then
        module.pendingPlates[uf] = true
        return
    end
    if not state then
        state = { parent = uf, health = health }
        states[health] = state
    end
    state.cast = Safe(cast) and cast or nil
    if state.cast and p.outer and not byCast[cast] then
        byCast[cast] = state
        cast:HookScript("OnShow", CastVisibility)
        NS.Safety.HookScript(cast, "OnHide", CastVisibility)
    end
    state.plan = p
    state.target = p.glow == 3 and Identity(unit, "target") or false
    state.focus = (p.focus or p.glow == 4) and Identity(unit, "focus") or false
    state.separate = module.pendingPlates[uf] ~= nil
    state.unit = unit
    if state.target then
        if targetState and targetState ~= state then ClearTarget() end
        targetState = state
    elseif targetState == state then
        targetState = nil
    end
    Draw.Paint(state, p, state.target, state.focus, CastShown(state.cast))
end

function Decor.TargetChanged(uf)
    if targetState and (IsSecret(uf) or targetState.parent ~= uf) then ClearTarget() end
end

function Decor.Restore(health)
    if IsSecret(health) then return end
    local state = states[health]
    Draw.Hide(state)
    if state then state.plan = nil end
    if targetState == state then targetState = nil end
end

function Decor.Disable()
    for _, state in pairs(states) do
        Draw.Hide(state)
        state.plan = nil
    end
    targetState = nil
    Decor.inUse = false
end
