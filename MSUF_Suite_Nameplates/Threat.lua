local _, private = ...
local NS = private.NS
local IsSecret = NS.IsSecret or function(value) return not NS.Public(value) end
local LOOK_BLIZZARD = private.Mode.LOOK_BLIZZARD
local Kinds, PlateConfig = NS.NameplateKinds, private.PlateConfig
local Threat = {}
private.Threat = Threat

local owner, hooked
local flashes = setmetatable({}, { __mode = "k" })
local highlights = setmetatable({}, { __mode = "k" })

local Safe = private.CanAccess

local function Eligible(uf, config)
    return owner and owner.active and config and config.look ~= LOOK_BLIZZARD and config.enemy
        and Safe(uf) and NS.Public(uf.isFriend) and uf.isFriend == false
        and (not private.IsSkinSuppressed or not private.IsSkinSuppressed(uf))
end

local rgbCache = {}
local function Color(region, hex)
    if not Safe(region) then return false end
    local rgb = rgbCache[hex]
    if not rgb then
        local r, g, b = NS.RGB(hex)
        rgb = { r, g, b }
        rgbCache[hex] = rgb
    end
    region:SetVertexColor(rgb[1], rgb[2], rgb[3])
    return true
end

-- Blizzard may tint these textures with values addon code cannot read; such
-- a color is not remembered, and the texture keeps Blizzard's tint.
local function Original(region)
    if not Safe(region) then return nil end
    local r, g, b, a = region:GetVertexColor()
    if not NS.Finite(r) or not NS.Finite(g) or not NS.Finite(b) or not NS.Finite(a) then return nil end
    return { r, g, b, a }
end

local function RestoreFlash(uf)
    local original = flashes[uf]
    if not original then return end
    local region = uf.aggroFlash
    if Safe(region) then
        region:SetVertexColor(original[1], original[2], original[3], original[4])
        flashes[uf] = nil
    end
end

local function RestoreHighlight(uf)
    if not highlights[uf] then return end
    local color = Original(uf.aggroHighlight)
    local base, additive = uf.aggroHighlightBase, uf.aggroHighlightAdditive
    if color and Safe(base) and Safe(additive) then
        base:SetVertexColor(color[1], color[2], color[3])
        additive:SetVertexColor(color[1], color[2], color[3])
        highlights[uf] = nil
    end
end

local function TintHighlight(uf, config)
    if Color(uf.aggroHighlightBase, config.threatHighlightColor)
        and Color(uf.aggroHighlightAdditive, config.threatHighlightColor) then
        highlights[uf] = config.threatHighlightColor
    end
end

-- Our health overlays follow the native filled region. Neither a look change nor
-- a Blizzard threat CVar is needed. A transparent base leaves the selected look intact.
local bars = setmetatable({}, { __mode = "k" })
local plans = {}
local function FillColor(hex)
    if not hex then return CreateColor(0, 0, 0, 0) end
    local r, g, b = NS.RGB(hex)
    return CreateColor(r, g, b, 1)
end

local function ConfigureBars()
    Threat.healthEvents = false
    for _, scope in ipairs(Kinds.List) do
        local c = Kinds.Views[scope]
        plans[c] = nil
        if Kinds.Side[scope] == "enemy" and (c.enemyBaseFillEnabled or c.enemyAggroFillEnabled or c.enemyAggroPulse) then
            local base = FillColor(c.enemyBaseFillEnabled and c.enemyBaseFillColor)
            local plan = { base = base, normal = c.enemyBaseFillEnabled, pulse = c.enemyAggroPulse,
                tint = c.enemyAggroFillEnabled and FillColor(c.enemyAggroFillColor) or base,
                track = c.enemyAggroFillEnabled or c.enemyAggroPulse }
            if plan.pulse then
                plan.white, plan.black = CreateColor(1, 1, 1, 1), CreateColor(0, 0, 0, 1)
            end
            plans[c] = plan
            if plan.track then Threat.healthEvents = true end
        end
    end
end

local function StopPulse(state)
    if not state.pulse or state.pulsing == false then return end
    state.animation:Stop()
    state.pulse:Hide()
    state.pulsing = false
end

local function ClearBar(state)
    if not state or not state.plan then return end
    if state.fill then state.fill:Hide() end
    StopPulse(state)
    state.plan, state.unit, state.aggro, state.fillShown = nil, nil, nil, false
end

local function NewFill(health) return health:CreateTexture(nil, "OVERLAY", nil, -3) end
local function NewPulse(health) return health:CreateTexture(nil, "OVERLAY", nil, -1) end

local function AddPulse(state, pulse)
    pulse:SetColorTexture(1, 1, 1, 1)
    pulse:SetBlendMode("ADD")
    local group = pulse:CreateAnimationGroup()
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0)
    alpha:SetToAlpha(.45 * (state.opacity or 1))
    alpha:SetDuration(.45)
    group:SetLooping("BOUNCE")
    state.pulse, state.animation, state.alpha = pulse, group, alpha
end

local function BindLayers(uf, state, target)
    local health = state.health
    local combat = NS.InCombat()
    local writable = private.Geometry.CombatWritable
    if not NS.Public(target) or not Safe(target) or target.CanBeAccessedInContext and not private.Geometry.Writable(target)
        or combat and not (writable(uf) and writable(health)) then
        return false
    end
    local acquire = private.SlantedHealth.AcquireOverlay
    if state.paint then
        local fill = acquire(uf, health, "aggroFill", NewFill)
        if not fill then return false end
        if state.fill ~= fill and state.opacity then fill:SetAlpha(state.opacity) end
        state.fill = fill
        if state.fillTarget ~= target then
            fill:ClearAllPoints()
            fill:SetAllPoints(target)
            state.fillTarget = target
        end
    end
    if state.flash then
        local pulse = acquire(uf, health, "aggroPulse", NewPulse)
        if not pulse then return false end
        if not state.pulse then AddPulse(state, pulse) end
        if state.pulseTarget ~= target then
            pulse:ClearAllPoints()
            pulse:SetAllPoints(target)
            state.pulseTarget = target
        end
    end
    return true
end

-- isTanking has the same meaning for tanks and non-tanks. Restricted values
-- go straight to the native color selector, never into Lua comparisons or caches.
local function UpdateBar(state)
    local plan, aggro = state.plan, false
    if state.track then
        aggro = UnitDetailedThreatSituation("player", state.unit)
        local caps = NS.Client and NS.Client.SecretCaps
        if IsSecret(aggro) then
            if caps and not NS.Client.HasSecretCaps(aggro, caps.Toggle) then aggro = private.Selection.ReadAggro(state.unit) end
        elseif aggro == nil then
            aggro = private.Selection.ReadAggro(state.unit)
        end
    end
    local restricted = IsSecret(aggro)
    if not restricted and state.aggro == aggro then return end
    state.aggro = nil
    if not restricted then state.aggro = aggro end
    if state.paint then state.fill:SetVertexColorFromBoolean(aggro, plan.tint, plan.base) end
    if not state.flash then return end
    if not restricted and not aggro then return StopPulse(state) end
    -- Black contributes nothing to ADD even while the engine animates alpha.
    state.pulse:SetVertexColorFromBoolean(aggro, plan.white, plan.black)
    if not state.pulsing then
        state.pulse:Show()
        if not state.animation:IsPlaying() then state.animation:Play() end
        state.pulsing = true
    end
end

local function ApplyBar(uf, config, unit, health, onlyName)
    local state, plan = bars[uf], plans[config]
    local kind = private.UnitKinds[uf]
    local npc = kind == "enemyNpc" or kind == "neutralNpc"
    if not plan or onlyName or not NS.Public(unit) or type(unit) ~= "string" or not Safe(health)
        or not (npc or kind == "enemyPlayer" and plan.normal) then
        return ClearBar(state)
    end
    local track, flash = npc and plan.track, npc and plan.pulse
    local paint = plan.normal or npc and config.enemyAggroFillEnabled
    local target = health:GetStatusBarTexture()
    local publicTarget = NS.Public(target) and Safe(target)
        and (not target.CanBeAccessedInContext or private.Geometry.Writable(target))
    if publicTarget and state and state.health == health and state.unit == unit and state.plan == plan
        and state.track == track and state.flash == flash and state.paint == paint
        and (not paint or state.fillTarget == target) and (not flash or state.pulseTarget == target) then
        local path = paint and private.Textures.HealthFill(uf) or nil
        local needWrite = paint and (state.path ~= path or not state.painted or not state.fillShown) or state.aggro == nil
        local writable = private.Geometry.CombatWritable
        if not needWrite or not (NS.InCombat() and not (writable(uf) and writable(health))) then
            local acquire = private.SlantedHealth.AcquireOverlay
            if paint and not acquire(uf, health, "aggroFill", NewFill)
                or flash and not acquire(uf, health, "aggroPulse", NewPulse) then
                if NS.InCombat() then owner.pendingPlates[uf] = true end
                return ClearBar(state)
            end
            if paint then
                if state.path ~= path or not state.painted then
                    if path then state.fill:SetTexture(path) else state.fill:SetColorTexture(1, 1, 1, 1) end
                    state.path, state.painted = path, true
                end
                if not state.fillShown then
                    state.fill:Show()
                    state.fillShown = true
                end
            end
            if state.aggro == nil then UpdateBar(state) end
            return
        end
    end
    if not state or state.health ~= health then
        ClearBar(state)
        state = { health = health }
        bars[uf] = state
    end
    state.unit, state.plan, state.aggro = unit, plan, nil
    state.track, state.flash, state.paint = track, flash, paint
    if not BindLayers(uf, state, target) then
        if NS.InCombat() then owner.pendingPlates[uf] = true end
        return ClearBar(state)
    end
    if paint then
        local fill, path = state.fill, private.Textures.HealthFill(uf)
        if state.path ~= path or not state.painted then
            if path then fill:SetTexture(path) else fill:SetColorTexture(1, 1, 1, 1) end
            state.path, state.painted = path, true
        end
        if not state.fillShown then
            fill:Show()
            state.fillShown = true
        end
    elseif state.fill and state.fillShown then
        state.fill:Hide()
        state.fillShown = false
    end
    if not flash then StopPulse(state) end
    UpdateBar(state)
end

function Threat.HealthChanged(uf, unit)
    local state = bars[uf]
    if state and state.plan and state.track and state.unit == unit then UpdateBar(state) end
end

function Threat.SetOpacity(uf, opacity)
    local state = bars[uf]
    if not state or state.opacity == opacity then return end
    state.opacity = opacity
    if state.fill then state.fill:SetAlpha(opacity) end
    if state.alpha then state.alpha:SetToAlpha(.45 * opacity) end
end

function Threat.Apply(uf, config, unit, health, onlyName)
    if not Safe(uf) then return end
    config = config or PlateConfig(uf)
    if plans[config] or bars[uf] then ApplyBar(uf, config, unit, health, onlyName) end
    if not (config and (config.threatFlashColorEnabled or config.threatHighlightColorEnabled))
        and not flashes[uf] and not highlights[uf] then return end
    local eligible = Eligible(uf, config)
    if eligible and config.threatFlashColorEnabled then
        if not flashes[uf] then flashes[uf] = Original(uf.aggroFlash) end
        local original = flashes[uf]
        if original and original.applied ~= config.threatFlashColor
            and Color(uf.aggroFlash, config.threatFlashColor) then
            original.applied = config.threatFlashColor
        end
    else
        RestoreFlash(uf)
    end
    if eligible and config.threatHighlightColorEnabled then
        if highlights[uf] ~= config.threatHighlightColor then TintHighlight(uf, config) end
    else
        RestoreHighlight(uf)
    end
end

local function TintsAny()
    local flash, highlight = false, false
    for _, scope in ipairs(Kinds.List) do
        local config = Kinds.Views[scope]
        if Kinds.Side[scope] == "enemy" and Kinds.Skinned[scope] and config.enemy then
            flash = flash or config.threatFlashColorEnabled == true
            highlight = highlight or config.threatHighlightColorEnabled == true
        end
    end
    return flash, highlight
end

function Threat.Refresh()
    ConfigureBars()
    local flash, highlight = TintsAny()
    Threat.inUse = next(plans) ~= nil or flash or highlight
        or next(bars) ~= nil or next(flashes) ~= nil or next(highlights) ~= nil
    if hooked or not owner or not owner.active or not highlight then return end
    -- Skin.lua's plate hooks also reach the unit frames that already exist.
    private.HookPlates("UpdateAggroHighlight", function(uf)
        local config = PlateConfig(uf)
        if Eligible(uf, config) and config.threatHighlightColorEnabled then TintHighlight(uf, config) end
    end)
    hooked = true
end

function Threat.Enable(module)
    owner = module
    Threat.Refresh()
end

function Threat.Restore(uf)
    if not uf or IsSecret(uf) then return end
    if not Safe(uf) then return end
    ClearBar(bars[uf])
    if not flashes[uf] and not highlights[uf] then return end
    RestoreFlash(uf)
    RestoreHighlight(uf)
end

function Threat.Disable()
    for uf in pairs(bars) do Threat.Restore(uf) end
    for uf in pairs(flashes) do Threat.Restore(uf) end
    for uf in pairs(highlights) do Threat.Restore(uf) end
    Threat.inUse = false
    owner = nil
end
