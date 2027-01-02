local _, private = ...
local NS, Style = private.NS, private.NS.NameplateStyle
local Writable, Mutable = private.CastAppearance.Accessible, private.CastAppearance.Mutable
local Public = NS.Public
local IsSecret = NS.IsSecret or function(value) return not Public(value) end
local Outline = {}
private.CastOutline = Outline

local states = setmetatable({}, { __mode = "k" })
local baseColors = setmetatable({}, { __mode = "k" })
local warning = { outlineR = 1, outlineG = .22, outlineB = .13, outlineA = 1 }
local warningColor

-- Keep native Show/Hide and retain the alpha that a rebuild wants to use.
local function NativeAlpha(state, key, region, hide, reset)
    local saved = state[key]
    if hide == (saved ~= nil) and not (hide and reset) then return true end
    if not IsSecret(region) and not region then return saved == nil end
    if not Writable(region) then return false end
    if hide then
        local alpha = region:GetAlpha()
        if not NS.Finite(alpha) then return false end
        if alpha ~= 0 then region:SetAlpha(0) end
        if alpha ~= 0 or saved == nil then state[key] = alpha end
    else
        region:SetAlpha(saved)
        state[key] = nil
    end
    return true
end

local function BaseColor(settings, visible)
    local color = baseColors[settings]
    local r, g, b = settings.outlineR or 0, settings.outlineG or 0, settings.outlineB or 0
    local a = visible and (settings.outlineA or 1) or 0
    if not color or color.r ~= r or color.g ~= g or color.b ~= b or color.a ~= a then
        color = CreateColor(r, g, b, a)
        baseColors[settings] = color
    end
    return color
end

local function PaintSecret(state, targeted, normal)
    if state.slanted then
        for i = 1, state.rimCount do state.rims[i]:SetVertexColorFromBoolean(targeted, warningColor, normal) end
    else
        for i = 1, 4 do state.visual.edges[i]:SetVertexColorFromBoolean(targeted, warningColor, normal) end
    end
end

local function BooleanColor(state, targeted)
    state.booleanColor = BaseColor(state.settings, state.width > 0)
    warningColor = warningColor or CreateColor(warning.outlineR, warning.outlineG, warning.outlineB, warning.outlineA)
    PaintSecret(state, targeted, state.booleanColor)
end

local function PaintRim(cast, state, size, targeted, known, active)
    local count = size > 0 and math.max(1, state.settings.outlineSize or 0) or 0
    Style.CastRims(cast, state, count, state.slantedDirection)
    if size == 0 then return end
    if known then
        Style.TintCastRims(state, active and warning or state.settings)
    else
        BooleanColor(state, targeted)
    end
end

local function PaintEdges(cast, state, targeted, known)
    local active, width, visual = known and targeted == true, state.width, state.visual
    if known then
        state.lastTarget, state.booleanColor = active, nil
    else
        state.lastTarget = nil
    end
    local size = width > 0 and width or ((active or not known) and state.warningWidth or 0)
    if state.slanted then return PaintRim(cast, state, size, targeted, known, active) end
    if size == 0 then
        if visual then Style.PaintBorder(visual, cast, 0) end
        return
    end
    if not visual then
        visual = Style.CreateBorder(cast)
        state.visual = visual
        -- The independent native important-cast and interrupt art draws above this edge.
        for i = 1, 4 do visual.edges[i]:SetDrawLayer("ARTWORK", 5) end
    end
    if known then
        Style.PaintCastOutline(visual, cast, size, active and warning or state.settings)
    else
        Style.PaintBorder(visual, cast, size, "ffffff")
        BooleanColor(state, targeted)
        visual.r, visual.g, visual.b, visual.a = nil, nil, nil, nil
    end
end

-- When PlayerIsSpellTarget is opaque, leave Blizzard's own indicator visible.
local function TargetState(state, targeted)
    local known = not IsSecret(targeted)
    local caps = NS.Client and NS.Client.SecretCaps
    if caps and state.targetRegion then
        local useNative = not known and not NS.Client.HasSecretCaps(targeted, caps.Toggle)
        local wantHide = not useNative
        if wantHide ~= (state.targetAlpha ~= nil)
            and not NativeAlpha(state, "targetAlpha", state.targetRegion, wantHide) then
            return false, true, true
        end
        if useNative then return false, true end
    end
    return targeted, known
end
-- The native setters run at cast start and when Blizzard updates a highlight.
-- A stop can leave a castbar visible for its fade or interrupt feedback.
local function MarkerSignal(icon, cast, signal)
    local casting, channeling = cast.casting, cast.channeling
    if not ((Public(casting) and casting == true) or (Public(channeling) and channeling == true)) then
        icon:SetAlpha(0)
    elseif not NS.IsSecret(signal) then
        icon:SetAlpha(signal == true and 1 or 0)
    else
        local caps = NS.Client.SecretCaps
        if caps and not NS.Client.HasSecretCaps(signal, caps.Toggle) then
            icon:SetAlpha(0)
        else
            icon:SetAlphaFromBoolean(signal, 1, 0)
        end
    end
end

local function OnImportantChanged(cast, important)
    local state = states[cast]
    if not state or not state.importantActive then return end
    if not Mutable(cast) then return private.Textures.DeferCast(cast) end
    MarkerSignal(state.importantIcon, cast, important)
end

local function OnMarkerStop(cast)
    local state = states[cast]
    if not state or not (state.importantActive or state.onYouActive) then return end
    if not Mutable(cast) then return private.Textures.DeferCast(cast) end
    if state.importantActive then state.importantIcon:SetAlpha(0) end
    if state.onYouActive then state.onYouIcon:SetAlpha(0) end
end

local function OnTargetChanged(cast, targeted)
    local state = states[cast]
    if not state or not (state.targetActive or state.onYouActive) then return end
    if not Mutable(cast) then
        private.Textures.DeferCast(cast)
        return
    end
    if state.onYouActive then
        MarkerSignal(state.onYouIcon, cast, targeted)
        if not state.targetActive then return end
    end
    local known, pending
    targeted, known, pending = TargetState(state, targeted)
    if pending then return private.Textures.DeferCast(cast) end
    if known and state.lastTarget == (targeted == true) then return end
    if not known and state.booleanColor then
        PaintSecret(state, targeted, state.booleanColor)
    else
        PaintEdges(cast, state, targeted, known)
    end
end

local function HookTarget(cast, state)
    if state.targetHooked then return end
    hooksecurefunc(cast, "SetIsHighlightedCastTarget", OnTargetChanged)
    state.targetHooked = true
end

local function PaintMarkers(cast, state, settings, knownProtected)
    local important = settings and settings.importantMarker
    local onYou = settings and settings.onYouMarker
    if important or onYou then
        local protected = knownProtected
        if protected == nil then
            local value = cast:IsProtected()
            protected = not Public(value) or value ~= false
        end
        if protected then important, onYou = nil, nil end
    end
    local warning = NS.NameplateCastWarning
    if important then
        if not state.importantHooked then
            hooksecurefunc(cast, "SetIsHighlightedImportantCast", OnImportantChanged)
            state.importantHooked = true
        end
        if settings ~= state.settings or not state.importantActive then
            state.importantIcon = warning.PlaceMarker(state.importantIcon, cast, important,
                settings.importantColor, settings.importantSize, settings.importantPosition)
        end
        MarkerSignal(state.importantIcon, cast, cast:GetIsHighlightedImportantCast())
    elseif state.importantActive then
        state.importantIcon:SetAlpha(0)
    end
    if onYou then
        HookTarget(cast, state)
        if settings ~= state.settings or not state.onYouActive then
            state.onYouIcon = warning.PlaceMarker(state.onYouIcon, cast, onYou, settings.onYouColor,
                settings.onYouSize, settings.onYouPosition, settings.importantPosition, settings.importantSize)
        end
        MarkerSignal(state.onYouIcon, cast, cast:GetIsHighlightedCastTarget())
    elseif state.onYouActive then
        state.onYouIcon:SetAlpha(0)
    end
    state.importantActive, state.onYouActive = important, onYou
    if (important or onYou) and not state.stopHooked then
        hooksecurefunc(cast, "PlayFinishAnim", OnMarkerStop)
        hooksecurefunc(cast, "PlayInterruptAnims", OnMarkerStop)
        state.stopHooked = true
    end
end

local function PaintNativeTarget(cast, state, replace, reset, knownProtected, resolveInTargetState)
    if not replace then
        if not state.targetRegion then return true end
        if not NativeAlpha(state, "targetAlpha", state.targetRegion, false) then return false end
        state.targetRegion = nil
        return true
    end
    if state.targetRegion then
        if resolveInTargetState and state.targetAlpha == nil then return true end
        return NativeAlpha(state, "targetAlpha", state.targetRegion, true, reset)
    end
    local region = cast.CastTargetIndicator
    if IsSecret(region) or not region or not cast.GetIsHighlightedCastTarget or not cast.SetIsHighlightedCastTarget then
        return true
    end
    -- A castbar that can become unwritable in combat must keep its native warning.
    local protected = knownProtected
    if protected == nil then
        local value = cast:IsProtected()
        protected = not Public(value) or value ~= false
    end
    if protected then return true end
    if not resolveInTargetState and not NativeAlpha(state, "targetAlpha", region, true) then return false end
    state.targetRegion = region
    if not state.targetHooked then HookTarget(cast, state) end
    return true
end

local function SetShape(cast, state, enabled, direction)
    local slant = private.SlantedHealth
    if not slant or not (enabled or state.castMask) then return true end
    if not slant.MaskCast(cast, state, enabled, Writable, nil, direction) then return false end
    state.slantedDirection = direction
    if enabled ~= state.slanted then
        if enabled and state.visual then Style.PaintBorder(state.visual, cast, 0) end
        if not enabled and state.rims then Style.CastRims(cast, state, 0) end
        state.slanted = enabled
    end
    return true
end

function Outline.RefreshShape(cast)
    local state = Public(cast) and states[cast]
    if not state or not state.slanted then return true end
    if not Writable(cast) then return false end
    return private.SlantedHealth.MaskCast(cast, state, true, Writable, Mutable, state.slantedDirection)
end

function Outline.Paint(cast, settings, reset, knownProtected)
    local width = settings and settings.outlineSize
    local replace = settings and settings.targetHighlight == true
    local slanted = settings and settings.slanted == true or false
    local markers = settings and (settings.importantMarker or settings.onYouMarker)
    local state = states[cast]
    if not state then
        if width == nil and not replace and not slanted and not markers then return true end
        state = {}
        states[cast] = state
    end
    local shapeDone = not (slanted or state.castMask)
        or SetShape(cast, state, slanted, settings and settings.slantedDirection)
    -- On capability clients TargetState below already chooses the owner.
    -- Leave an untouched indicator alone until the cast signal is known.
    -- Explicit Off still hides it, and reset still resamples owned alpha.
    local resolve = replace and not settings.outlineOff and NS.Client and NS.Client.SecretCaps
    local targetDone = PaintNativeTarget(cast, state, replace, reset, knownProtected, resolve)
    if markers or state.importantActive or state.onYouActive then PaintMarkers(cast, state, settings, knownProtected) end
    state.targetActive = replace and state.targetRegion ~= nil and not settings.outlineOff
    state.settings, state.width = settings, width or 0
    if state.width > 0 or state.targetActive then
        local scale = cast:GetEffectiveScale()
        local size = state.width > 0 and state.width or 1
        if NS.Finite(scale) and scale > 0 then size = PixelUtil.GetNearestPixelSize(size, scale, 1) end
        if state.width > 0 then state.width = size else state.warningWidth = size end
    end
    local applied, known, pending
    if state.targetActive then
        applied, known, pending = TargetState(state, cast:GetIsHighlightedCastTarget())
    else
        known = true
    end
    if not pending then PaintEdges(cast, state, applied, known) end
    local borderDone = NativeAlpha(state, "borderAlpha", cast.Border, width ~= nil or state.slanted == true, reset)
    return borderDone and targetDone and shapeDone and not pending
end

-- Every plate release comes here. Without a shape or a marker only the own
-- edges and two native alphas are left to give back, in the order of Paint.
function Outline.Restore(cast)
    local state = states[cast]
    if not state then return true end
    if state.castMask or state.importantActive or state.onYouActive then return Outline.Paint(cast) end
    local visual, target, alpha = state.visual, state.targetRegion, state.targetAlpha
    local targetDone, borderDone = true, true
    if target and alpha then
        targetDone = Writable(target)
        if targetDone then
            target:SetAlpha(alpha)
            state.targetAlpha = nil
        end
    end
    if targetDone then state.targetRegion = nil end
    state.targetActive, state.settings, state.width = nil, nil, 0
    state.lastTarget, state.booleanColor = false, nil
    if visual and visual.borderSize ~= 0 then Style.PaintBorder(visual, cast, 0) end
    alpha = state.borderAlpha
    if alpha then
        local border = cast.Border
        borderDone = Writable(border)
        if borderDone then
            border:SetAlpha(alpha)
            state.borderAlpha = nil
        end
    end
    return borderDone and targetDone
end
