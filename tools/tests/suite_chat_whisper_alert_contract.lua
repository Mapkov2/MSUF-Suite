-- A whisper alert on the screen lasts as long as "Duration" says. A chat refresh with the alert's settings as they
-- were, above all the one the module queued in combat and gets when the fight ends, neither hides it nor starts its
-- time again. Switching the alert off, changing its settings, turning the chat off and a changed streamer mask still
-- take it off the screen at once. The whole Chat runtime runs; Blizzard's focus of the input is what queues the refresh.
local root = assert(arg[1])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local checks = 0
local function Check(ok, message) checks = checks + 1 assert(ok, message) end

local function Run(client)
    arg = { root, client, nil, "geometry" }
    local F = dofile(root .. "/tools/tests/suite_chat_contract.lua")
    local S, M, input = F.Suite, F.module, ChatFrame1EditBox
    F.NS.Client = { isForever = client == "Forever" }
    for key, value in pairs((Support.CatalogDefaults(root, "chat", nil, F.NS.Client))) do M.config[key] = value end
    M.config.whisperToast = true
    GetTime, UnitGUID, PlaySound = function() return 100 end, function() return "Player-1-Me" end, function() end
    -- Simulate a host with streamer masking. Its effective setting changes before CVAR_UPDATE.
    local maskWhispers = false
    GetCVarBool = function() return false end
    ChatFrameUtil = { IsMaskingEnabled = function(name) return maskWhispers and name == "whisperMessageMasking" end,
        GetMaskedMessageDisplayText = function(_, message) return message end,
        AddMessageEventFilter = function() end, RemoveMessageEventFilter = function() end }
    ChatFrame1.fixtureRect, input.fixtureRect = { 5, 5, 294, 157 }, { 2, 6, 300, 32 }

    -- The alert is the only frame with an animation of its own here; its fade counts how often it starts and stops.
    local toast, plays, stops = nil, 0, 0
    local create = CreateFrame
    CreateFrame = function(...)
        local frame = create(...)
        local label = frame.CreateFontString
        function frame:CreateFontString(...)
            local text = label(self, ...)
            text.SetSize = function(region, width, height) region.width, region.height = width, height end
            return text
        end
        function frame:CreateAnimationGroup()
            toast = self
            local group = { SetScript = function() end, Play = function() plays = plays + 1 end,
                Stop = function() stops = stops + 1 end }
            function group.CreateAnimation()
                return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end,
                    SetStartDelay = function() end }
            end
            return group
        end
        return frame
    end
    local queued = false
    S.Queue = function(id) queued = queued or id == "chat" end

    local function Whisper()
        F.context.callbacks.CHAT_MSG_WHISPER(M, "CHAT_MSG_WHISPER", "are you free?", "Friend-Home", "", "", "Friend", "", 0, 0,
            "", 0, 7, "Player-1-X")
        Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
        Check(toast and toast:IsShown(), client .. ": the whisper showed no alert")
        plays, stops = 0, 0
    end
    local function Refresh()
        M:Refresh()
        F.flush()
        Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
    end
    local function Stays(where)
        Check(toast:IsShown() and stops == 0, client .. ": the alert vanished " .. where)
        Check(plays == 0, client .. ": the alert started again " .. where)
    end
    local function Gone(where)
        Check(not toast:IsShown() and stops == 1, client .. ": the alert stayed " .. where)
    end

    M:Enable()
    F.flush()
    Whisper()

    -- The player uses the chat input in the fight; Core/Suite.lua runs the queued refresh once combat ends.
    F.combat(true)
    F.state.Report("box", "focus", input)
    F.flush()
    F.state.Report("box", "release", input)
    F.flush()
    Whisper()
    F.combat(false)
    Check(queued, client .. ": the fixture queued no refresh in combat")
    Refresh()
    Stays("when combat ended")

    -- Another setting of the chat leaves it alone, and so does another profile with the same alert.
    M.config.rollResults, M.config.panelAlpha = true, 50
    Refresh()
    Stays("with another setting")
    local config = M.config
    M.config = setmetatable({}, { __index = config })
    Refresh()
    Stays("with the profile")
    M.config, config.rollResults = config, false
    Refresh()
    Stays("with the roll results off")

    for key, value in pairs({ whisperBody = true, whisperSeconds = 9, whisperX = 40, whisperY = -40 }) do
        Whisper()
        local before = config[key]
        config[key] = value
        Refresh()
        Gone("with another " .. key)
        config[key] = before
        Refresh()
    end

    Whisper()
    config.whisperToast = false
    Refresh()
    Gone("after it was switched off")
    config.whisperToast = true
    Refresh()

    -- The mask may cover what the alert shows; its settings are the same as before.
    Whisper()
    maskWhispers = true
    F.context.callbacks.CVAR_UPDATE(M, "CVAR_UPDATE", "whisperMessageMasking", "1")
    Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
    Gone("when a streamer mask changed")
    maskWhispers = false

    Whisper()
    M:Disable()
    Gone("after the chat was turned off")
    CreateFrame = create
end

for _, client in ipairs({ "Mainline", "Forever" }) do Run(client) end
print("suite_chat_whisper_alert_contract: " .. checks .. " checks ok")
