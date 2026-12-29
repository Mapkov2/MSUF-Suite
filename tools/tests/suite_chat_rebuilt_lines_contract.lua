-- Lines Blizzard builds again keep the Suite's format and their own time, through the whole Chat module (chat_client.lua).
-- Retail ends every docking and undocking of a window, and every change of a masking setting, in
-- ChatFrameUtil.RefreshMaskedChatFrame: each whisper, party and raid line with event arguments gets the bare text of its
-- MessageFormatter, masked or not. WoW Forever has no such pass. A conversation moved into its own window is copied line by
-- line and then docked (FCF_OpenTemporaryWindow).
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local Client = dofile(root .. "/tools/tests/chat_client.lua")
local checks = 0
local TYPES = { SYSTEM = { id = 1 }, PARTY = { id = 2 }, GUILD = { id = 5 }, WHISPER = { id = 7 }, WHISPER_INFORM = { id = 8 } }
local REBUILT = { CHAT_MSG_PARTY = true, CHAT_MSG_WHISPER = true }

local function Run(flavor)
    local client = Client.New(root, flavor)
    local env = client.env
    local clock, combat, masked, native = 14 * 3600, false, false, "none"
    env.time = function() return clock end
    env.date = function(format, at)
        return (format:gsub("%%H", ("%02d"):format(at / 3600)):gsub("%%M", ("%02d"):format(at % 3600 / 60)))
    end
    env.TimeUtil = { BetterDate = env.date }
    env.C_CVar = setmetatable({ GetCVar = function(name) return name == "showTimestamps" and native or "0" end },
        { __index = env.C_CVar })
    env.InCombatLockdown = function() return combat end
    env.UnitAffectingCombat = env.InCombatLockdown
    env.ChatTypeInfo = TYPES
    if flavor == "Mainline" then
        env.ChatFrameUtil.GetMaskedMessageDisplayText = function(_, text) return text end
        env.ChatFrameUtil.IsMaskingEnabled = function() return masked end
    else
        env.ChatFrameUtil.GetMaskedMessageDisplayText, env.ChatFrameUtil.IsMaskingEnabled = false, false
    end
    -- Suite.ChatState follows the dock on an owned OnUpdate frame.
    local create, updated = env.CreateFrame, {}
    env.CreateFrame = function(...)
        local frame = create(...)
        updated[#updated + 1] = frame
        return frame
    end
    local now, held = 1000, false
    env.GetTime = function() return now end
    env.IsMouseButtonDown = function() return held end
    local function Update()
        now = now + .05
        for _, frame in ipairs(updated) do
            local update = frame:IsShown() and frame:GetScript("OnUpdate")
            if update then update(frame, .05) end
        end
    end
    local function Wait(seconds)
        for _ = 1, seconds / .05 + .5 do
            Update()
            client:Fire("NEXT_FRAME")
        end
    end
    local function NextFrames() Wait(.15) end

    local passes = 0
    local function Window(id, title)
        local frame = client:Window(id, title)
        frame.historyBuffer = { CalculateElementIndex = function(_, index) return #frame.lines - index + 1 end }
        frame.IsMouseOver = function() return true end
        return frame
    end
    local function Rebuild(frame)
        if flavor == "Forever" then return end
        for _, line in ipairs(frame.lines) do
            if REBUILT[line[8]] and line[9] then line[1] = line[10]() end
        end
    end
    local function Dock(frame, docked)
        local frames = env.GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES
        for index = #frames, 1, -1 do if frames[index] == frame then table.remove(frames, index) end end
        if docked then frames[#frames + 1] = frame end
        frame.isDocked = docked and 1 or nil
        Rebuild(frame)
    end
    local function Click(action)
        client:Fire("GLOBAL_MOUSE_DOWN")
        action()
        client:Fire("GLOBAL_MOUSE_UP")
        NextFrames()
    end
    local function Deliver(frame, kind, body)
        local came = clock
        local function MessageFormatter()
            return (native ~= "none" and env.date(native, came) or "") .. "|Hchannel:" .. kind .. "|h[" .. kind .. "]|h Ann: "
                .. (masked and "***" or body)
        end
        frame:AddMessage(MessageFormatter(), 1, 1, 1, TYPES[kind].id, 11, 12, "CHAT_MSG_" .. kind, { body }, MessageFormatter)
    end
    local function Expect(frame, wanted, when)
        local shown = {}
        for index, line in ipairs(frame.lines) do shown[index] = line[1]:gsub("|H.-|h(.-)|h", "%1") end
        shown = table.concat(shown, "\n")
        checks = checks + 1
        assert(#client.reported == 0, flavor .. ", " .. when .. ": " .. tostring(client.reported[1]))
        assert(shown == table.concat(wanted, "\n"), flavor .. ", " .. when .. ":\n" .. shown)
    end

    local general, group = Window(1, "General"), Window(4, "Group")
    client:Set("chat", "shortenChannels", true)
    client:Set("chat", "enabled", true)
    Deliver(group, "PARTY", "before the timestamps")
    client:Set("chat", "allTimestamps", true)
    local transform = group.TransformMessages
    function group:TransformMessages(...)
        passes = passes + 1
        return transform(self, ...)
    end
    NextFrames()
    for _, kind in ipairs({ "PARTY", "WHISPER", "GUILD" }) do Deliver(group, kind, "at two") end
    local lines = { "[PARTY] Ann: before the timestamps", "[14:00] [PARTY] Ann: at two", "[14:00] [WHISPER] Ann: at two",
        "[14:00] [GUILD] Ann: at two" }
    Expect(group, lines, "delivered")

    clock = 16 * 3600
    Click(function() Dock(group, false) end)
    Expect(group, lines, "undocked two hours later")
    Deliver(group, "PARTY", "at four")
    lines[5] = "[16:00] [PARTY] Ann: at four"
    passes = 0
    client:Fire("UPDATE_CHAT_WINDOWS")
    NextFrames()
    Expect(group, lines, "after another window report")
    assert(passes == 0, flavor .. ": a window report without a rebuild went through the lines " .. passes .. " times")

    -- A tab dragged away from the dock and dropped back on it: Blizzard built its lines twice, and the dock looks as before.
    -- However long the tab was held before and during the drag, and whether the release is reported before the drop or after.
    Click(function() Dock(group, true) end)
    Wait(1)
    for _, before in ipairs({ .1, .6, 1.5 }) do
        for _, during in ipairs({ .05, 1 }) do
            for _, order in ipairs({ "release first", "drop first" }) do
                local function Drop()
                    Dock(group, true)
                    env.MOVING_CHATFRAME = nil
                end
                held = true
                client:Fire("GLOBAL_MOUSE_DOWN")
                Wait(before)
                Dock(group, false)
                env.MOVING_CHATFRAME = group
                -- The shortest drag ends before the report of the undocked window arrives.
                if during == 1 then Wait(during) else Update() end
                held = false
                if order == "drop first" then Drop() end
                client:Fire("GLOBAL_MOUSE_UP")
                if order == "release first" then Drop() end
                Wait(2)
                Expect(group, lines, ("a tab held %.1f s, dragged %.2f s and dropped on the dock, %s"):format(before, during, order))
            end
        end
    end
    passes = 0
    client:Fire("UPDATE_CHAT_WINDOWS")
    Wait(2)
    assert(passes == 0, flavor .. ": a window report after a drag went through the lines " .. passes .. " times")
    Click(function() Dock(group, false) end)

    -- Lines that kept their text keep the stamp format they came with, the others get today's with their own time.
    client:Set("chat", "timestampFormat", "%H.%M")
    combat = true
    Click(function() Dock(group, true) end)
    if flavor == "Mainline" then
        lines[2], lines[3], lines[5] = "14.00 [PARTY] Ann: at two", "14.00 [WHISPER] Ann: at two", "16.00 [PARTY] Ann: at four"
    end
    Expect(group, lines, "docked again in combat with another timestamp format")
    combat = false

    -- A masked text stays masked.
    if flavor == "Mainline" then
        for _, setting in ipairs({ "whisperMessageMasking", "groupMessageMasking" }) do
            masked = not masked
            Rebuild(group)
            client:Fire("CVAR_UPDATE", setting, "1")
            local body = masked and "***" or nil
            Expect(group, { "[PARTY] Ann: " .. (body or "before the timestamps"), "14.00 [PARTY] Ann: " .. (body or "at two"),
                "14.00 [WHISPER] Ann: " .. (body or "at two"), "[14:00] [GUILD] Ann: at two",
                "16.00 [PARTY] Ann: " .. (body or "at four") }, setting .. (masked and " on" or " off"))
        end
    end

    -- A whisper from four, moved into its own window at six: Blizzard copies the shown line, then docks the window. A window
    -- event in between must not leave the copy bare.
    for index, event in ipairs({ false, "UPDATE_CHAT_WINDOWS" }) do
        clock = 16 * 3600
        Deliver(general, "WHISPER", "in General " .. index)
        clock = 18 * 3600
        local own = Window(10 + index)
        own.isTemporary, own.inUse = true, true
        Click(function()
            own:AddMessage(general:GetMessageInfo(general:GetNumMessages()))
            Dock(own, true)
            if event then client:Fire(event) end
        end)
        Expect(own, { "16.00 [WHISPER] Ann: in General " .. index }, "moved into its own window" .. (event and " with " .. event or ""))
    end

    -- Blizzard's own timestamp of a line built again is replaced, not repeated.
    native = "%H:%M "
    client:Fire("CVAR_UPDATE", "showTimestamps", native)
    local loot = Window(5, "Loot")
    client:Fire("UPDATE_CHAT_WINDOWS")
    Deliver(loot, "PARTY", "with both timestamps")
    clock = 20 * 3600
    Click(function() Dock(loot, false) end)
    Expect(loot, { "18.00 [PARTY] Ann: with both timestamps" }, "undocked with Blizzard's timestamps on")
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do Run(flavor) end
print("Chat lines Blizzard builds again: " .. checks .. " checks passed")
