local _, Suite = ...
local Hub = {}
Suite.HUDVisibility = Hub
local listeners, scopes, alpha, hoverReveal = {}, {}, 1, false

-- For Suite-owned surfaces only. A second gain extends the deadline without
-- restarting the entrance. Interrupt an exit at its current opacity.
local function Finished(group)
    local frame, done = group.surface, group.done
    group.done = nil
    frame:SetAlpha(group.target)
    if done then done(frame) end
end

function Hub.Fade(frame, target, seconds, done)
    local group = frame.suiteActivityFade
    local from = frame:GetAlpha()
    local playing = group and group:IsPlaying()
    if not playing and from == target then
        if done then done(frame) end
        return
    end
    local animate = seconds and seconds > 0 and not Suite.HostBridge.MenuReducedMotion()
    if playing then
        if animate and target == group.target then return end
        if animate then from = group.start + (group.target - group.start) * group.opacity:GetSmoothProgress() end
        group.done = nil
        group:Stop()
    end
    if not animate or from == target then
        frame:SetAlpha(target)
        if done then done(frame) end
        return
    end
    if not group then
        group = frame:CreateAnimationGroup()
        group.surface, group.opacity = frame, group:CreateAnimation("Alpha")
        group.opacity:SetSmoothing("IN_OUT")
        group:SetScript("OnFinished", Finished)
        frame.suiteActivityFade = group
    end
    group.start, group.target, group.done = from, target, done
    group.opacity:SetFromAlpha(from)
    group.opacity:SetToAlpha(target)
    group.opacity:SetDuration(seconds * math.abs(target - from))
    frame:SetAlpha(1)
    group:Play()
end

function Hub.Register(scope, repaint)
    listeners[scope] = repaint
end

function Hub.Factor(scope, hovered)
    if not scopes[scope] or hovered and hoverReveal then return 1 end
    return alpha
end

-- Editing depends on possible dimming, even while a target keeps the HUD bright.
local ALWAYS = 4
function Hub.CanDim(scope, requireHover)
    if not scopes[scope] or requireHover and not hoverReveal then return false end
    local c = Suite.Suite.Config("hudVisibility")
    return (c.mode ~= ALWAYS or c.onTaxi) and c.opacity < 100
        or c.dimMounted and c.mountedOpacity < 100
end

-- The owner publishes a fresh scope table after settings changes and
-- reuses that immutable selection on its state transitions.
function Hub.Changed(newScopes, newAlpha, newHover)
    if newScopes == scopes and newAlpha == alpha and newHover == hoverReveal then return end
    local oldScopes, oldAlpha, oldHover = scopes, alpha, hoverReveal
    scopes, alpha, hoverReveal = newScopes, newAlpha, newHover
    for key, paint in pairs(listeners) do
        if oldScopes[key] ~= scopes[key] or scopes[key] and (alpha ~= oldAlpha or hoverReveal ~= oldHover) then
            Suite.Dispatch(paint)
        end
    end
end
