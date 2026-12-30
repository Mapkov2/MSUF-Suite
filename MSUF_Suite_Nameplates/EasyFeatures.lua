local _, private = ...
local NS, Style = private.NS, private.NS.NameplateStyle
local Features = {}
private.EasyFeatures = Features
local owner, generation = nil, 0
local StyleScopes, Kinds = NS.NameplateExtensions, NS.NameplateKinds
local PlateScope = private.PlateScope
local patterns, patternEvents = {}, {}
-- Per plate type: highlight order, cast tint, threat border, combined icon crop and the layers of the health colors.
local orders, colors, frameSizes, iconPlans, layers = {}, {}, {}, {}, {}
local sharedPatterns, threatNamesActive
local threatRgbCache = {}
local states = setmetatable({}, { __mode = "k" })
local casts = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })
local selected = {}
local restores = setmetatable({}, { __mode = "k" })
local threatRoles = { ThreatLost = true, ThreatWarning = true, ThreatTransition = true, TankMode = true, OtherTank = true }

local function Publish()
    Features.enabled = Features.inUse or private.TargetResource.enabled or next(restores) ~= nil
    owner.extras = Features.enabled
end

local function Writable(region)
    if not NS.Public(region) or not region or NS.Safety.IsForbidden(region) then return false end
    if region.CanBeAccessedInContext then
        local access = region:CanBeAccessedInContext()
        if not NS.Public(access) or access ~= true then return false end
    end
    return true
end

local function Mutable(state)
    if not Writable(state.uf) or not Writable(state.health) then return false end
    if NS.InCombat() then
        local protected = state.uf:IsProtected()
        if not NS.Public(protected) or protected ~= false then
            owner.pendingPlates[state.uf] = true
            return false
        end
    end
    return true
end

local function RestoreName(state)
    if state.nameColor then
        if not Writable(state.uf.name) then return false end
        state.uf.name:SetTextColor(unpack(state.nameColor))
        state.nameColor, state.nameTint = nil, nil
    end
    return true
end

local function CaptureName(state)
    local r, g, b, a = state.uf.name:GetTextColor()
    if not NS.Finite(r) or not NS.Finite(g) or not NS.Finite(b) or not NS.Finite(a) then return false end
    local saved = state.nameOriginal or {}
    saved[1], saved[2], saved[3], saved[4] = r, g, b, a
    state.nameOriginal, state.nameColor = saved, saved
    return true
end

local function CreatePattern(health)
    return health:CreateTexture(nil, "ARTWORK", nil, 5)
end

local function Pattern(state)
    local plan = state.patternPlan
    local chosen
    if plan then
        for _, kind in ipairs(orders[state.scope]) do
            local active = kind == "mouseover" and private.Mouseover.IsHovered(state.uf) or selected[kind] == state.uf
            local key = kind == "mouseover" and "hover" or kind
            if active and plan[key] then chosen = plan[key] break end
        end
    end
    if not chosen or state.covered == "pattern" then
        if state.pattern then state.pattern:Hide() end
        state.patternKind = nil
        return
    end
    if not state.pattern then
        local slanted = private.SlantedHealth
        if slanted then
            state.pattern = slanted.AcquireOverlay(state.uf, state.health, "pattern", CreatePattern)
            if not state.pattern then return end
        else
            state.pattern = CreatePattern(state.health)
        end
    end
    local texture, fill = state.pattern, state.health:GetStatusBarTexture()
    if not Writable(fill) then
        texture:Hide()
        return
    end
    if state.patternFill ~= fill then texture:SetAllPoints(fill) state.patternFill = fill end
    StyleScopes.SetHealthLayer(texture, "pattern", layers[state.scope].pattern)
    if state.patternKind ~= chosen or state.patternGeneration ~= generation then
        texture:SetTexture(chosen.texture)
        texture:SetVertexColor(1, 1, 1, 1)
        texture:SetAlpha(chosen.alpha * (state.opacity or 1))
        state.patternKind, state.patternGeneration = chosen, generation
    end
    texture:Show()
end

local function ThreatRGB(hex)
    local rgb = threatRgbCache[hex]
    if not rgb then
        local r, g, b = NS.RGB(hex)
        rgb = { r, g, b }
        threatRgbCache[hex] = rgb
    end
    return rgb[1], rgb[2], rgb[3]
end

local function PaintName(state, hex)
    if state.view.threatNameColor and hex and Writable(state.uf.name) then
        if not state.nameColor then
            CaptureName(state)
        end
        if state.nameColor and state.nameTint ~= hex then
            state.uf.name:SetTextColor(ThreatRGB(hex))
            state.nameTint = hex
        end
    else
        RestoreName(state)
    end
end

local function Threat(state, role)
    local key, view = threatRoles[role] and private.RoleKey[role], state.view
    local hex = state.prefix == "enemy" and key and view[key.enabled] ~= false and view[key.color]
    state.threatHex, state.role = hex, role
    PaintName(state, hex)
    if view.threatFrameColor and hex then
        if not state.threat then state.threat = Style.CreateBorder(state.health) end
        Style.PaintBorder(state.threat, state.health, frameSizes[state.scope], hex)
    elseif state.threat then
        Style.PaintBorder(state.threat, state.health, 0)
    end
end

-- In an order of the player's own the cast color stands in the layer of the one it covers, which is not drawn
-- meanwhile (NameplateExtensions.lua HealthLayers).
local function ShowTint(state, shown)
    if state.castTint then
        if shown then state.castTint:Show() else state.castTint:Hide() end
    end
    local covered, previous = shown and layers[state.scope].covered or nil, state.covered
    if covered == previous then return end
    state.covered = covered
    if state.enabled and (covered == "pattern" or previous == "pattern") then Pattern(state) end
    private.Threat.Cover(state.uf, covered ~= nil and covered ~= "pattern")
end

local function CastTint(state, locked)
    if not state.view.castHealthColors or state.prefix ~= "enemy" or not state.active then return ShowTint(state, false) end
    if not state.castTint then
        state.castTint = state.health:CreateTexture(nil, "ARTWORK", nil, 3)
        state.castTint:SetColorTexture(1, 1, 1, 1)
    end
    local fill = state.health:GetStatusBarTexture()
    if not Writable(fill) then return ShowTint(state, false) end
    if state.tintFill ~= fill then state.castTint:SetAllPoints(fill) state.tintFill = fill end
    StyleScopes.SetHealthLayer(state.castTint, "cast", layers[state.scope].cast)
    if NS.Public(locked) and locked == nil then
        if not NS.Public(state.unit) or type(state.unit) ~= "string" then return end
        local _, _, _, _, _, _, _, value = UnitCastingInfo(state.unit)
        locked = value
        if NS.Public(locked) and locked == nil then
            local _, _, _, _, _, _, channel = UnitChannelInfo(state.unit)
            locked = channel
        end
    end
    if NS.Public(locked) and locked == nil then
        state.active = false
        return ShowTint(state, false)
    end
    local palette = colors[state.scope]
    state.castTint:SetVertexColorFromBoolean(locked, palette.locked, palette.interruptible)
    state.castTint:SetAlpha(state.opacity or 1)
    ShowTint(state, true)
end

-- The native icon still controls visibility. Move the frame and its four edges with the visible texture.
local function BorderOwner(cast, combined)
    local border = private.castIconBorders and private.castIconBorders[cast]
    if not border or border.combined == combined then return end
    local owner = combined or border.icon
    border.combined = combined
    border.host:ClearAllPoints()
    border.host:SetAllPoints(owner)
    local size = border.borderSize
    border.borderSize, border.borderGeometrySize = nil, nil
    if border.enabled then Style.PaintBorder(border, owner, size, border.borderColor) end
end

local function RestoreIcon(state, native)
    if state.icon then state.icon:Hide() end
    if state.iconAlpha and Writable(native) then
        native:SetAlpha(state.iconAlpha)
        state.iconAlpha = nil
        BorderOwner(state.cast)
    end
end

local function PlaceIcon(state, icon, size, plan)
    local anchor, x, y = plan.anchor, plan.x, plan.y
    if state.iconWidth ~= size then
        icon:SetWidth(size)
        icon:SetHeight(size)
        state.iconWidth = size
    end
    if state.iconAnchor == anchor and state.iconX == x and state.iconY == y then return end
    state.iconAnchor, state.iconX, state.iconY = anchor, x, y
    StyleScopes.AnchorCombinedIcon(icon, state.health, state.cast, anchor, x, y)
end

local function Icon(state)
    local cast = state.cast
    local native = cast and cast.Icon
    local plan = iconPlans[state.scope]
    local inset = plan and plan.inset
    local visible = inset and Writable(native) and native:IsShown()
    if not NS.Public(visible) or visible ~= true then
        RestoreIcon(state, native)
        return
    end
    local icon = state.icon
    if not icon then
        icon = cast:CreateTexture(nil, "ARTWORK", nil, 4)
        state.icon = icon
        state.iconAnchor = nil
    end
    local healthHeight, castHeight = state.health:GetHeight(), cast:GetHeight()
    if not NS.Finite(healthHeight) or not NS.Finite(castHeight) then
        RestoreIcon(state, native)
        return
    end
    local gap = NamePlateSetupOptions.castBarToHealthBarSpacing
    local size = healthHeight + castHeight + (NS.Finite(gap) and gap or 2)
    PlaceIcon(state, icon, size, plan)
    if state.iconInset ~= inset then
        icon:SetTexCoord(inset, 1 - inset, inset, 1 - inset)
        state.iconInset = inset
    end
    local texture = native:GetTexture()
    local caps = NS.Client and NS.Client.SecretCaps
    if caps and NS.IsSecret(texture) and not NS.Client.HasSecretCaps(texture, caps.Asset) then
        texture = native:GetTextureFileID()
    end
    icon:SetTexture(texture)
    if state.iconAlpha == nil then
        local alpha = native:GetAlpha()
        if not NS.Finite(alpha) then
            icon:Hide()
            return
        end
        state.iconAlpha = alpha
    end
    native:SetAlpha(0)
    BorderOwner(cast, icon)
    icon:Show()
end

local function OnCast(cast)
    local state = Features.inUse and casts[cast]
    if not state or not state.view.castHealthColors or not state.enabled or not Mutable(state) then return end
    local shown = cast:IsShown()
    state.active = NS.Public(shown) and shown == true
    CastTint(state)
end

local function OnInterruptibility(cast, locked)
    local state = Features.inUse and casts[cast]
    if state and state.view.castHealthColors and state.enabled and Mutable(state) then CastTint(state, locked) end
end

local function OnIcon(cast)
    if not Features.inUse then return end
    local state = casts[cast]
    if state and state.enabled and (state.view.castIconCombinedHeight or state.iconAlpha) and Mutable(state) then Icon(state) end
end

local function OnCastEnd(cast)
    local state = casts[cast]
    if not state or not state.enabled then return end
    state.active = false
    if state.castTint and Writable(state.castTint) then ShowTint(state, false) end
end

local function RestoreCast(state)
    state.active = false
    ShowTint(state, false)
    if state.seam then state.seam:Hide() end
    local native = state.cast and state.cast.Icon
    RestoreIcon(state, native)
    return state.iconAlpha == nil
end

local function SamePatterns(first, second)
    if first == second then return true end
    if not first or not second then return false end
    for _, entry in ipairs(StyleScopes.Patterns) do
        local a, b = first[entry.kind], second[entry.kind]
        if (a == nil) ~= (b == nil) or a and b and (a.texture ~= b.texture or a.alpha ~= b.alpha) then return false end
    end
    return true
end

local function CompilePatterns(config)
    patterns, patternEvents = {}, {}
    for _, scope in ipairs(StyleScopes.OpacityScopes) do
        local plan = {}
        for _, entry in ipairs(StyleScopes.Patterns) do
            local key, alpha = StyleScopes.PatternSettings(config, scope, entry)
            local texture = NS.ResolveTexture(key)
            if texture then
                plan[entry.kind] = { texture = texture, alpha = alpha / 100 }
                patternEvents[entry.kind] = true
            end
        end
        if next(plan) then patterns[scope] = plan end
    end
    Features.splitEnemyPatterns = not SamePatterns(patterns.enemy, patterns.neutral)
    sharedPatterns = not Features.splitEnemyPatterns
        and SamePatterns(patterns.enemy, patterns.friendly) and SamePatterns(patterns.enemy, patterns.friendlyNpc)
    Features.hoverPatterns = patternEvents.hover
end

local function PatternPlan(uf, unit, prefix)
    if sharedPatterns then return patterns.enemy end
    local cached = private.UnitKinds[uf]
    local scope = StyleScopes.OpacityScope(StyleScopes.PlateKind(uf, unit, cached))
    return patterns[scope or prefix]
end

function Features.UpdatePatternScope(uf, unit)
    local state = states[uf]
    if not state or not state.enabled then return end
    local plan = PatternPlan(uf, unit, state.prefix)
    if plan == state.patternPlan or not Mutable(state) then return end
    state.patternPlan = plan
    Pattern(state)
end

-- Each plate type reads its own settings view. Returns whether any type uses a feature besides the patterns.
local function CompileTypes()
    local used = false
    threatNamesActive = false
    for _, scope in ipairs(Kinds.List) do
        local view = Kinds.Views[scope]
        local prefix = Kinds.Side[scope]
        iconPlans[scope] = view.castIconCombinedHeight and {
            inset = StyleScopes.CastIconInset(view[prefix .. "CastIconZoom"] or 100, true),
            anchor = view[prefix .. "CastIconRelativeAnchor"] or 1,
            x = view[prefix .. "CastIconOffsetX"] or 0, y = view[prefix .. "CastIconOffsetY"] or 0,
        } or nil
        layers[scope] = StyleScopes.HealthLayers(prefix == "enemy" and view)
        orders[scope] = StyleScopes.PatternOrder(view)
        colors[scope] = view.castHealthColors and {
            interruptible = CreateColor(NS.RGB(view.castHealthInterruptible or "4fb3ff")),
            locked = CreateColor(NS.RGB(view.castHealthLocked or "f39200")) } or nil
        -- The frame is as thick as the highlight border of the type's bar look (MSUF's shared look unless the type has its own).
        frameSizes[scope] = view.threatFrameColor and Style.BarSettings(view,
            not view.barsOverride and Style.SharedBars()).highlightBorderSize or 2
        threatNamesActive = threatNamesActive or view.threatNameColor == true
        used = used or view.castHealthColors or view.threatNameColor or view.threatFrameColor
            or view.castIconCombinedHeight or view.castSeamLine
    end
    return used
end

function Features.Configure(module)
    owner, generation = module, generation + 1
    local config = module.config
    for _, state in pairs(states) do if Mutable(state) then RestoreName(state) end end
    CompilePatterns(config)
    local used = CompileTypes()
    Features.inUse = module.active and Kinds.Skinned.any and (next(patternEvents) or used)
    private.TargetResource.Configure(module)
    if not Features.inUse then
        Features.splitEnemyPatterns, Features.hoverPatterns, threatNamesActive = false, false, false
        for uf, state in pairs(states) do if state.enabled then Features.Restore(uf) end end
    end
    Publish()
    Features.Selection("target", true)
    Features.Selection("focus", true)
end

function Features.Paint(uf, health, cast, prefix, unit, styled, role)
    local state = states[uf]
    if not Features.inUse or not styled then
        if state then Features.Restore(uf) end
    else
        if not state then state = { uf = uf, health = health } states[uf] = state end
        if Mutable(state) then
            if not NS.Public(cast) then return end
            if state.cast ~= cast and state.cast then
                if state.castDirty and not RestoreCast(state) then
                    owner.pendingPlates[uf] = true
                    return
                end
                casts[state.cast] = nil
                state.icon, state.iconWidth, state.iconInset, state.seam, state.castDirty = nil, nil, nil, nil, nil
            end
            state.prefix, state.unit, state.enabled, state.cast = prefix, unit, true, cast
            local scope = PlateScope(uf)
            state.scope, state.view = scope, Kinds.Views[scope]
            state.nameTint = nil
            state.patternPlan = PatternPlan(uf, unit, prefix)
            Pattern(state)
            Threat(state, role)
            local view = state.view
            if Writable(cast) and (view.castHealthColors or view.castIconCombinedHeight or view.castSeamLine) then
                state.castDirty = true
                casts[cast] = state
                if not hooked[cast] then
                    hooked[cast] = true
                    NS.Safety.HookScript(cast, "OnHide", OnCastEnd)
                    hooksecurefunc(cast, "HandleCastStart", OnCast)
                    hooksecurefunc(cast, "UpdateInterruptibleState", OnInterruptibility)
                    hooksecurefunc(cast, "PlayInterruptAnims", OnCastEnd)
                    hooksecurefunc(cast, "PlayFinishAnim", OnCastEnd)
                    hooksecurefunc(cast, "UpdateIconShown", OnIcon)
                end
                if view.castHealthColors then
                    OnCast(cast)
                elseif state.active and state.castTint then
                    state.active = false
                    ShowTint(state, false)
                end
                if view.castIconCombinedHeight or state.iconAlpha then Icon(state) end
                if view.castSeamLine and not state.seam then
                    state.seam = cast:CreateTexture(nil, "OVERLAY")
                    state.seam:SetPoint("TOPLEFT", cast, "TOPLEFT")
                    state.seam:SetPoint("TOPRIGHT", cast, "TOPRIGHT")
                    state.seam:SetHeight(1)
                    state.seam:SetColorTexture(0, 0, 0, 1)
                end
                if state.seam then state.seam:SetShown(view.castSeamLine == true) end
            else
                if state.castDirty then
                    if RestoreCast(state) then
                        state.castDirty = nil
                    else
                        owner.pendingPlates[uf] = true
                    end
                end
            end
        end
    end
    private.TargetResource.Attach(uf, health, styled)
end

function Features.Selection(kind, force)
    local old = selected[kind]
    local plate = Features.inUse and C_NamePlate.GetNamePlateForUnit(kind)
    local uf = Writable(plate) and plate.UnitFrame
    if not Writable(uf) then uf = nil end
    selected[kind] = uf
    if uf ~= old or force then
        if states[old] and states[old].enabled and Mutable(states[old]) then Pattern(states[old]) end
        if uf ~= old and states[uf] and states[uf].enabled and Mutable(states[uf]) then Pattern(states[uf]) end
    end
    if kind == "target" and private.TargetResource.enabled then private.TargetResource.Selection() end
end

function Features.Added()
    local boundTarget = patternEvents.target and selected.target == nil
    if boundTarget then Features.Selection("target") end
    if patternEvents.focus and selected.focus == nil then Features.Selection("focus") end
    if not boundTarget and private.TargetResource.plateEnabled and private.TargetResource.targetUF == nil then
        private.TargetResource.Selection(true)
    end
end

function Features.Hover(uf)
    local state = states[uf]
    if state and state.enabled and state.patternPlan and state.patternPlan.hover and Mutable(state) then Pattern(state) end
end

function Features.Role(uf, role)
    local state = states[uf]
    if state and state.enabled and state.role ~= role and Mutable(state) then Threat(state, role) end
end

function Features.NativeName(uf)
    if not threatNamesActive or not Features.inUse then return end
    local state = states[uf]
    if not state or not state.enabled or not state.view.threatNameColor or not state.threatHex
        or uf.UpdateNameOverride or not Mutable(state) then return end
    local name = uf.name
    if not Writable(name) then return end
    local shown = name:IsShown()
    if not NS.Public(shown) or shown ~= true then return end
    local r, g, b, a = name:GetTextColor()
    if not NS.Finite(r) or not NS.Finite(g) or not NS.Finite(b) or not NS.Finite(a) then return end
    local tr, tg, tb = ThreatRGB(state.threatHex)
    if state.nameColor and state.nameTint == state.threatHex
        and math.abs(r - tr) < .004 and math.abs(g - tg) < .004 and math.abs(b - tb) < .004 then return end
    local saved = state.nameOriginal or {}
    saved[1], saved[2], saved[3], saved[4] = r, g, b, a
    state.nameOriginal, state.nameColor = saved, saved
    name:SetTextColor(tr, tg, tb)
    state.nameTint = state.threatHex
end

function Features.Restore(uf, removed)
    local state = states[uf]
    private.TargetResource.Restore(uf, removed)
    if removed and selected.target == uf then selected.target = nil end
    if removed and selected.focus == uf then selected.focus = nil end
    if not state then return end
    if not state.enabled and not restores[uf] then return end
    state.enabled = false
    if not Mutable(state) then
        restores[uf] = true
        Publish()
        return
    end
    if state.pattern then state.pattern:Hide() end
    local castRestored, nameRestored = RestoreCast(state), RestoreName(state)
    if state.threat then Style.PaintBorder(state.threat, state.health, 0) end
    if not castRestored or not nameRestored then
        restores[uf], owner.pendingPlates[uf] = true, true
        Publish()
        return
    end
    restores[uf], state.castDirty = nil, nil
    Publish()
end

function Features.SetOpacity(uf, alpha)
    local state = states[uf]
    if not state then return end
    state.opacity = alpha
    if state.pattern and state.patternKind then state.pattern:SetAlpha(state.patternKind.alpha * alpha) end
    if state.castTint then state.castTint:SetAlpha(alpha) end
end
