local _, P = ...
local S = P.Suite
local C = P.Chat

-- Allocate bounded native animation groups on the settings/window path.
-- There is no Lua animation tick and no work while the group is stopped.
function C.PrepareFadeAnimations(visual, seconds, entrance)
    visual.fadeDuration, visual.fadeInDuration = seconds or 0, entrance or 0
    if visual.fadeDuration <= 0 and visual.fadeInDuration <= 0 then return end
    visual.fadeAnimations = visual.fadeAnimations or {}
    for index, part in pairs(visual.fadeParts) do
        local record = visual.fadeAnimations[index]
        if not record or record.part ~= part then
            if record then record.group:Stop() end
            record = { part = part, group = part:CreateAnimationGroup() }
            record.alpha = record.group:CreateAnimation("Alpha")
            record.alpha:SetSmoothing("IN_OUT")
            record.group:SetScript("OnFinished", function()
                if record.waking then
                    record.waking = nil
                    if record.tab then C.KeepTabVisible(C.M, visual.frame) end
                    return
                end
                record.outgoing = nil
                -- Without set-to-final-alpha, commit only while the getter
                -- still matches our value. Foreign writes take precedence.
                local current = part:GetAlpha()
                if S.Finite(current) and current == visual.fadeApplied[index] then
                    part:SetAlpha(record.target)
                    visual.fadeApplied[index] = part:GetAlpha()
                end
            end)
            visual.fadeAnimations[index] = record
        end
    end
end

function C.StopFadeAnimation(visual, index)
    local record = visual.fadeAnimations and visual.fadeAnimations[index]
    if not record then return end
    -- A message can arrive mid-fade. Sample the native curve only at that edge.
    local interrupted
    if record.outgoing and visual.fadeInDuration > 0 and record.alpha.GetSmoothProgress then
        local progress = record.alpha:GetSmoothProgress()
        if S.Finite(progress) then
            interrupted = record.start + (record.target - record.start) * progress
        end
    end
    record.group:Stop()
    record.waking, record.outgoing = nil, nil
    return interrupted
end

-- Commit the restored alpha before playback. Stopping or finishing an
-- entrance never writes over a later alpha from Blizzard or another owner.
function C.WakePart(visual, index, current, target, tab)
    local record = visual.fadeAnimations and visual.fadeAnimations[index]
    visual.fadeParts[index]:SetAlpha(target)
    if not record or (visual.fadeInDuration or 0) <= 0 or current == target then return end
    record.waking, record.tab = true, tab
    record.alpha:SetFromAlpha(current)
    record.alpha:SetToAlpha(target)
    record.alpha:SetDuration(visual.fadeInDuration)
    record.group:Play()
    return true
end

function C.FadePart(visual, index, target)
    local part = visual.fadeParts[index]
    local record = visual.fadeAnimations and visual.fadeAnimations[index]
    local current = part:GetAlpha()
    if not S.Finite(current) then return end
    if record and record.waking then C.StopFadeAnimation(visual, index) end
    if record and visual.fadeDuration > 0 and current ~= target then
        record.group:Stop()
        record.start, record.target, record.outgoing = current, target, true
        record.alpha:SetFromAlpha(current)
        record.alpha:SetToAlpha(target)
        record.alpha:SetDuration(visual.fadeDuration)
        visual.fadeApplied[index] = current
        record.group:Play()
    else
        part:SetAlpha(target)
        -- The client rounds the alpha it keeps; waking compares with its value.
        visual.fadeApplied[index] = part:GetAlpha()
    end
end
