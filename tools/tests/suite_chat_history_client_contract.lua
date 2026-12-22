-- Saved chat history through the whole Chat module (chat_client.lua), on Retail and WoW Forever: a kind of line switched
-- off under "What is saved" is left out, and every other line and conversation is still saved.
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

for _, flavor in ipairs({ "Mainline", "Forever" }) do Kinds(flavor) end
print("PASS saved chat history through the whole module: " .. checks .. " checks")
