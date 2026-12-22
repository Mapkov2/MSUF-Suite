-- Saved chat history through the whole Chat module (chat_client.lua), on Retail and WoW Forever:
--   1. a kind of line switched off under "What is saved" is left out, and every other line and conversation is saved;
--   2. private lines restored from the last session leave the window once Blizzard's streamer options hide whispers, or
--      once recording or the module is switched off. Nothing else does, and no other line goes.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local Client = dofile(root .. "/tools/tests/chat_client.lua")
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
end

-- The setting of each kind, a line of it and the chat type id Blizzard hands to AddMessage with it.
local WHISPER = "|Hplayer:Friend-Realm:%d:WHISPER:FRIEND-REALM|h[Friend]|h whispers: hello"
local KINDS = {
    { key = "historySystem", id = 1, text = "Quest completed: part %d" },
    { key = "historyGroup", id = 2, text = "[Party] Tank: pull %d" },
    { key = "historyGuild", id = 5, text = "[Guild] Mate: raid %d" },
    { key = "historyWhispers", id = 7, text = WHISPER },
    { key = "historyPublic", id = 73, text = "[2. Trade] Seller: gem %d" },
}
local TYPES = {
    SYSTEM = { id = 1 }, PARTY = { id = 2 }, GUILD = { id = 5 }, WHISPER = { id = 7 }, WHISPER_INFORM = { id = 8 },
    CHANNEL2 = { id = 73 },
}

local function Holds(ring, text)
    for index = 1, ring.count do
        if ring.lines[index].text == text then return true end
    end
    return false
end

-- Nothing off first, then each kind alone.
local function Kinds(flavor)
    local client = Client.New(root, flavor)
    client.env.ChatTypeInfo = TYPES
    local frame = client:Window(1, "General")
    client:Set("chat", "saveHistory", true)
    client:Set("chat", "historyConversations", true)
    client:Set("chat", "enabled", true)
    local saved = client.env.MSUFSuiteChatHistory
    local ring = saved.tabs["ChatFrame1:General"]
    for number = 0, #KINDS do
        local off = number > 0 and KINDS[number].key
        local label = flavor .. ", " .. (off or "nothing") .. " off: "
        if off then client:Set("chat", off, false) end
        for _, kind in ipairs(KINDS) do frame:AddMessage(kind.text:format(100 + number), 1, 1, 1, kind.id) end
        Check(#client.reported == 0, label .. #client.reported .. " chat lines raised, first " .. tostring(client.reported[1]))
        for _, kind in ipairs(KINDS) do
            local text = kind.text:format(100 + number)
            Check(Holds(ring, text) == (kind.key ~= off), label .. text .. (kind.key == off and " was saved" or " is missing"))
        end
        Check(Holds(saved.whispers, WHISPER:format(100 + number)) == (off ~= "historyWhispers"),
            label .. "the conversation with the whisper's sender differs")
        if off then
            -- A chat type the client withholds cannot be told apart from the kind that is off.
            frame:AddMessage("withheld type " .. number, 1, 1, 1, client.Secret("number"))
            Check(not Holds(ring, "withheld type " .. number), label .. "a line of an unknown kind was saved")
            client:Set("chat", off, true)
        end
    end
    Check(#client.reported == 0, flavor .. ": " .. tostring(client.reported[1]))
end

-- What a session finds saved: a whisper, a line of an older version (no kind was kept) and two other kinds.
local function LastSession()
    return { used = 1, limit = 200, count = 4, next = 5, lines = {
        { text = "saved guild line", private = false }, { text = "saved whisper", private = true },
        { text = "saved line of an older version" }, { text = "saved party line", private = false },
    } }
end
local OPEN = "saved guild line|saved party line|this session|another addon"
local ALL = "saved guild line|saved whisper|saved line of an older version|saved party line|this session|another addon"

local function Restored(flavor)
    local client = Client.New(root, flavor)
    local env, options = client.env, {}
    env.ChatTypeInfo = TYPES
    env.MSUFSuiteChatHistory = { clock = 1, tabs = {} }
    -- Blizzard_SharedXML/NameMaskingUtil.lua: the player's own BattleTag has a switch of its own, every other option
    -- needs both streamer switches.
    env.ChatFrameUtil.GetMaskedMessageDisplayText = function(_, text) return text end
    env.ChatFrameUtil.IsMaskingEnabled = function(name)
        if name == "playerBattleTagNameMasking" then return options[name] == "1" end
        return options.streamerMode == "1" and options.streamerNameMasking == "1" and options[name] == "1"
    end
    local function Option(name, value)
        options[name] = value
        client:Fire("CVAR_UPDATE", name, value)
    end
    local frame = client:Window(1, "First")
    -- Each title has its own saved lines, which come back once per session: a rename stands for the next login.
    local function Login(title)
        env.MSUFSuiteChatHistory.tabs["ChatFrame1:" .. title] = LastSession()
        for index = #frame.lines, 1, -1 do frame.lines[index] = nil end
        frame:AddMessage("this session", 1, 1, 1, 5)
        frame:AddMessage("another addon", 1, 1, 1, nil, nil, nil, nil, nil, nil, client.Secret("string"))
        client.titles[1] = title
        client:Fire("UPDATE_CHAT_WINDOWS")
    end
    local function Expect(wanted, when)
        local shown = {}
        for index, line in ipairs(frame.lines) do shown[index] = line[1] end
        shown = table.concat(shown, "|")
        Check(#client.reported == 0, flavor .. ", " .. when .. ": " .. #client.reported .. " errors, first "
            .. tostring(client.reported[1]))
        Check(shown == wanted, flavor .. ", " .. when .. ", shown: " .. shown)
    end
    client:Set("chat", "saveHistory", true)
    client:Set("chat", "enabled", true)

    Login("Options that hide no whisper")
    Expect(ALL, "after the login")
    Option("streamerMode", "1")
    Option("streamerNameMasking", "1")
    Option("playerBattleTagNameMasking", "1")
    Option("streamerMode", "0")
    Option("whisperMessageMasking", "1")
    Expect(ALL, "with options that hide no whisper")
    Option("streamerMode", "1")
    Expect(OPEN, "with streamer mode hiding whispers")
    Login("Hidden from the start")
    Expect(OPEN, "logging in with whispers hidden")
    Option("streamerMode", "0")

    Login("Recording off")
    Expect(ALL, "before recording was switched off")
    client:Set("chat", "saveHistory", false)
    Expect(OPEN, "with recording switched off")
    client:Set("chat", "saveHistory", true)

    Login("Module off")
    Expect(ALL, "before the module was switched off")
    client:Set("chat", "enabled", false)
    Expect(OPEN, "with the module switched off")
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    Kinds(flavor)
    Restored(flavor)
end
print("PASS saved chat history through the whole module: " .. checks .. " checks")
