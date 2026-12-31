local _, P = ...
local S = P.Suite
local C = P.Chat
local config, toast, patterns

-- Compile only Blizzard's intermediate roll messages. Anything unknown passes.
local function AddPattern(list, key)
    local format = _G["LOOT_ROLL_" .. key]
    if type(format) ~= "string" then return end
    local text = format:gsub("%%%d+%$[sd]", "\001"):gsub("%%[sd]", "\001")
    text = text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("\001", ".-")
    list[#list + 1] = "^" .. text .. "$"
end

local function Matches(list, text)
    for i = 1, #list do
        if text:find(list[i]) then return true end
    end
end

local function RollFilter(_, _, text)
    if not S.PublicText(text) then return false end
    local _, kind = IsInInstance()
    if kind ~= "party" and kind ~= "raid" then return false end
    if Matches(patterns.result, text) then return false end
    return Matches(patterns.step, text) or not config.rollDrops and Matches(patterns.drop, text) or false
end

local function InstallRollFilter()
    patterns = { step = {}, drop = {}, result = {} }
    for _, key in ipairs({ "NEED", "GREED", "DISENCHANT", "TRANSMOG", "PASSED" }) do
        AddPattern(patterns.step, key)
        AddPattern(patterns.step, key .. "_SELF")
    end
    for _, key in ipairs({ "PASSED_AUTO", "PASSED_SELF_AUTO", "PASSED_AUTO_FEMALE", "ROLLED_NEED", "ROLLED_NEED_ROLE_BONUS",
        "ROLLED_GREED", "ROLLED_DE", "ROLLED_TRANSMOG", "LOST_ROLL", "NEED_SELF_OFF_SPEC" }) do AddPattern(patterns.step, key) end
    for _, key in ipairs({ "ALL_PASSED", "WON", "YOU_WON" }) do AddPattern(patterns.result, key) end
    AddPattern(patterns.drop, "STARTED")
    ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_LOOT", RollFilter)
    -- Filters run in the order they were added, and the patterns only fit a line that is not formatted yet.
    if C.verbatimFilter then
        ChatFrameUtil.RemoveMessageEventFilter("CHAT_MSG_LOOT", C.FormatVerbatim)
        ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_LOOT", C.FormatVerbatim)
    end
end

local function CreateToast()
    local frame = S.CreateFrame("Frame", nil, UIParent)
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("HIGH")
    S.ApplyHUDLayer(frame, config.whisperLayer)
    local bg = C.Fill(frame, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.045, .04, .08, .94)
    local edge = C.Fill(frame, "ARTWORK")
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    edge:SetColorTexture(.85, .45, 1, 1)
    frame.sender = S.CreateFontString(frame, nil, "OVERLAY", "GameFontNormal")
    frame.sender:SetPoint("TOPLEFT", 13, -10)
    frame.sender:SetSize(304, 16)
    frame.sender:SetTextColor(1, .6, 1)
    frame.body = S.CreateFontString(frame, nil, "OVERLAY", "GameFontHighlight")
    frame.body:SetPoint("TOPLEFT", 13, -30)
    frame.body:SetSize(304, 34)
    frame.body:SetMaxLines(2)
    frame.fade = frame:CreateAnimationGroup()
    frame.alpha = frame.fade:CreateAnimation("Alpha")
    frame.alpha:SetFromAlpha(1)
    frame.alpha:SetToAlpha(0)
    frame.alpha:SetDuration(.3)
    frame.fade:SetScript("OnFinished", function() frame:Hide() end)
    return frame
end

-- The labels take a secret or protected text unread; only an absent one is missing.
local function Present(value)
    return not S.Public(value) or S.PublicText(value) ~= nil
end

-- Blizzard's streamer switches, which hide these texts in its chat windows (a client without them answers nil). Its
-- own check caches the switches in a table its chat reads, so the alert never calls it.
local function WhisperNotice(event, message, sender)
    if not Present(sender) then return end
    local battleNet = event == "CHAT_MSG_BN_WHISPER"
    local body = config.whisperBody and Present(message)
    if (battleNet or body) and GetCVarBool("streamerMode") and GetCVarBool("streamerNameMasking") then
        if battleNet and (GetCVarBool("battleTagNameMasking") or GetCVarBool("realIDNameMasking")) then
            sender = S.Text("Battle.net whisper")
        end
        if body and GetCVarBool("whisperMessageMasking") then body = false end
    end
    toast = toast or CreateToast()
    toast.fade:Stop()
    toast:SetSize(330, body and 72 or 36)
    toast:ClearAllPoints()
    toast:SetPoint("CENTER", UIParent, "CENTER", config.whisperX, config.whisperY)
    toast.sender:SetText(sender)
    if not body then message = "" end
    toast.body:SetText(message)
    toast.alpha:SetStartDelay(config.whisperSeconds)
    toast.withBody, toast.seconds, toast.x, toast.y = config.whisperBody, config.whisperSeconds, config.whisperX, config.whisperY
    toast:Show()
    toast.fade:Play()
end

function C.HideWhisperNotice()
    if toast then toast.fade:Stop() toast:Hide() end
end

function C.ChatNotices(c)
    C.noticesActive = c and (c.rollResults or c.whisperToast)
    config = c
    if toast and c then S.ApplyHUDLayer(toast, c.whisperLayer) end
    C.WhisperNotice = c and c.whisperToast and WhisperNotice or nil
    -- A refresh that leaves the alert's settings alone, like one queued in combat, does not cut it short.
    if toast and not (C.WhisperNotice and toast.withBody == c.whisperBody and toast.seconds == c.whisperSeconds
        and toast.x == c.whisperX and toast.y == c.whisperY) then C.HideWhisperNotice() end
    if c and c.rollResults then
        if not patterns then InstallRollFilter() end
    elseif patterns then
        ChatFrameUtil.RemoveMessageEventFilter("CHAT_MSG_LOOT", RollFilter)
        patterns = nil
    end
end
