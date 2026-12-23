-- A line brought back with Up goes to the chat it was typed for ("Remember
-- typed lines", saveInputHistory), on Retail and Forever. The box follows
-- Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua, the same code in both
-- clients: ParseText takes "/w Bob " or "/g " out of the text while the player
-- types and keeps it as the box's chatType and target attributes.
local root = assert(arg[1], "suite root required")
local function Eq(actual, expected, label)
    if actual ~= expected then error(label .. ": " .. tostring(actual) .. " instead of " .. tostring(expected), 2) end
end

------------------------------------------------------------------ client
local COMMANDS = { ["/s"] = "SAY", ["/y"] = "YELL", ["/e"] = "EMOTE", ["/p"] = "PARTY", ["/raid"] = "RAID",
    ["/rw"] = "RAID_WARNING", ["/i"] = "INSTANCE_CHAT", ["/g"] = "GUILD", ["/o"] = "OFFICER", ["/cw"] = "WHISPER",
    ["/w"] = "SMART_WHISPER", ["/r"] = "REPLY" }
local STICKY = { SAY = true, PARTY = true, RAID = true, INSTANCE_CHAT = true, GUILD = true, OFFICER = true,
    WHISPER = true, BN_WHISPER = true, CHANNEL = true }
local TARGET = { WHISPER = "tellTarget", BN_WHISPER = "tellTarget", CHANNEL = "channelTarget" }
Constants = { ChatFrameConstants = { MaxChatChannels = 20 } }
IsAltKeyDown, GetCVarBool = function() return false end, function() return false end
IsSecureCmd = function(command) return command:lower() == "/cast" end
-- The joined channels by number, named without their zone.
local joined
GetChannelName = function(number)
    assert(type(number) == "number", "a channel looked up by its name")
    if not joined[number] then return 0 end
    return number, joined[number] .. " - Dornogal"
end
C_ChatInfo = { GetChannelShortcut = function(number) return assert(joined[number], "not in this channel") end }

-- A restricted name (chat lockdown): no text operation takes it, and addon
-- code may not pass it on (SetAttribute: AllowedWhenUntainted).
local SECRET = {}
-- A Battle.net friend's name, which only this session resolves. The name list
-- puts it into the box (ChatFrameEditBoxMixin:OnLoad).
local FRIEND = "|Kq7|k"

local Box = {}
Box.__index = Box
function Box:GetText() return self.text end
function Box:GetAttribute(key) return self.attributes[key] end
function Box:SetAttribute(key, value)
    assert(value ~= SECRET, "addon code passed on a restricted value")
    self.attributes[key] = value
end
function Box:GetChannelTarget()
    local target = self.attributes.channelTarget
    return target and (GetChannelName(target)) or 0
end
function Box:Destination()
    local kind = self.attributes.chatType
    local key = TARGET[kind]
    return key and kind .. " " .. tostring(self.attributes[key]) or kind
end
function Box:UpdateHeader() self.header = self:Destination() end
function Box:Switch(kind, target, text)
    self.attributes.chatType = kind
    if target then self.attributes[TARGET[kind]] = target end
    self:SetText(text)
    self:UpdateHeader()
end
function Box:SetText(text)
    self.text = text
    self:ParseText()
end
function Box:ExtractTellTarget(msg)
    if not msg:find(self.nameEnd) then return end
    local target = msg
    while target:find(self.nameEnd) do target = target:match("(.+)%s+[^%s]*") end
    return target, msg:sub(#target + 2)
end
function Box:ParseText(send)
    local text = self.text
    if text:sub(1, 1) ~= "/" or not (send or text:find("%s")) then return end
    local command = text:match("^(/%S*)")
    local msg = text:sub(#command + 2):match("^%s*(.*)$")
    local kind, number = COMMANDS[command:lower()], tonumber(command:match("^/(%d+)$"))
    if number and joined[number] then
        self:Switch("CHANNEL", number, msg)
    elseif kind == "WHISPER" or kind == "SMART_WHISPER" then
        local target, rest = self:ExtractTellTarget(msg)
        if target then self:Switch("WHISPER", target, rest) end
    elseif kind == "REPLY" then
        self:Switch("WHISPER", self.lastTell, msg)
    elseif kind then
        self:Switch(kind, nil, msg)
    elseif send then
        self.ran = text
        self:ClearChat()
    end
end
function Box:ClearChat()
    self.attributes.chatType, self.text = self.stickyType, ""
    self.C.HistoryBox("hide", self)
end
-- The Suite sees a physical key first (Suite.ChatState's OnKeyDown).
function Box:Press(key, times)
    for _ = 1, times or 1 do self.C.HistoryKey(self, key) end
    if key ~= "ENTER" then return end
    self.sent, self.ran = nil, nil
    self:ParseText(true)
    if self.text:find("%S") then self.sent = self:Destination() .. ": " .. self.text end
    if STICKY[self.attributes.chatType] then self.stickyType = self.attributes.chatType end
    self:ClearChat()
end
function Box:Type(text)
    for char in text:gmatch(".") do
        self.text = self.text .. char
        self:ParseText()
    end
end
function Box:Say(text)
    self:Type(text)
    self:Press("ENTER")
    return self.sent
end

local S = {
    Public = function(value) return value ~= SECRET end,
    PublicText = function(value) return type(value) == "string" and value ~= "" and value or nil end,
    Finite = function(value) return type(value) == "number" and value - value == 0 end,
    Text = function(text) return text end,
}
local client
-- A login: the box starts in Say, the lines come from the saved file.
local function Login(lines, channels)
    MSUFSuiteChatHistory = { tabs = {}, clock = 0, input = lines or {} }
    joined = channels or { "General", "Trade" }
    local C = { M = { active = true, config = { saveInputHistory = true } } }
    assert(loadfile(root .. "/MSUF_Suite_Chat/History.lua"))("MSUF_Suite_Chat",
        { Chat = C, Suite = S, NS = { ChatLocked = function() return false end } })
    return setmetatable({ C = C, text = "", attributes = { chatType = "SAY" }, stickyType = "SAY", header = "SAY",
        nameEnd = client.nameEnd, lastTell = "Cato" }, Box), MSUFSuiteChatHistory.input
end

local CLIENTS = {
    Retail = { challenge = { IsChallengeModeActive = function() return false end }, nameEnd = "%s", name = "Bob-Blackrock" },
    -- No Mythic+ service, and a character has a surname (RegionalUniqueNamesEnabled).
    Forever = { nameEnd = "[%s-](%S+)%s", name = "Bob Stormborn" },
}
for label, entry in pairs(CLIENTS) do
    client, C_ChallengeMode = entry, entry.challenge

    ------------------------------------------------------------------ every chat, both sessions
    local typed = { "/w " .. client.name .. " my bid is 40k", "/o kick him tonight", "/p ready", "/raid ready", "/rw move out",
        "/i hello", "/g hello", "/2 WTS sword", "/y over here", "/e waves", "/r on my way", "/s hello there" }
    local box, lines = Login()
    local sent = {}
    for index, line in ipairs(typed) do sent[index] = assert(box:Say(line), label .. ": " .. line .. " was not sent") end
    Eq(sent[1], "WHISPER " .. client.name .. ": my bid is 40k", label .. ": the client model")
    for session = 1, 2 do
        for index = 1, #typed do
            local saved = {}
            for i, line in ipairs(lines) do saved[i] = line end
            box = Login(saved)
            -- The first session's box is left in guild chat, a new one starts in Say.
            if session == 1 then box.attributes.chatType, box.stickyType = "GUILD", "GUILD" end
            box:Press("UP", #typed - index + 1)
            Eq(box.text, sent[index]:match(": (.*)$"), label .. ": the text brought back for " .. typed[index])
            Eq(box.header, sent[index]:match("^(.-): "), label .. ": the header does not show the chat of " .. typed[index])
            box:Press("ENTER")
            Eq(box.sent, sent[index], label .. ": Up and Enter sent " .. typed[index] .. " to another chat")
        end
    end

    ------------------------------------------------------------------ one text in two chats
    box, lines = Login()
    box:Say("/g ready")
    box:Say("ready")
    box:Say("/p ready")
    Eq(#lines, 2, label .. ": a repeat is one line, the same text in another chat is a second")

    ------------------------------------------------------------------ no way back
    -- The text of such a line alone would end up in the chat the box has now.
    box, lines = Login()
    box:Say("/s in public")
    box:Switch("BN_WHISPER", FRIEND, "")
    box:Say("my door code is 1234")
    Eq(box.sent, "BN_WHISPER " .. FRIEND .. ": my door code is 1234", label .. ": the Battle.net whisper of the model")
    box.attributes.chatType, box.attributes.tellTarget = "WHISPER", SECRET
    box:Say("a reply in chat lockdown")
    Eq(#lines, 1, label .. ": a line without a way back to its chat was saved")
    box.attributes.chatType, box.attributes.tellTarget = "SAY", nil
    box:Press("UP")
    Eq(box.text, "in public", label .. ": the line before the private ones is not offered")

    ------------------------------------------------------------------ channels
    box, lines = Login()
    box:Say("/2 WTS sword")
    box = Login(lines, { "General", "LookingForGroup", "Trade" })
    box:Press("UP")
    box:Press("ENTER")
    Eq(box.sent, "CHANNEL 3: WTS sword", label .. ": a line for Trade followed the old number")
    box = Login({ "/s before", lines[1] }, { "General", [3] = "LookingForGroup" })
    box:Press("UP")
    Eq(box.text, "before", label .. ": a line for a channel the player is not in was offered")
    box:Press("ENTER")
    Eq(box.sent, "SAY: before", label .. ": the line behind the channel's")

    ------------------------------------------------------------------ back to the draft
    box, lines = Login()
    for _, line in ipairs({ "/r my bid is 40k", "/g hello", "/2 WTS sword" }) do box:Say(line) end
    for _, chat in ipairs({ { "SAY" }, { "WHISPER", client.name }, { "BN_WHISPER", FRIEND }, { "CHANNEL", 1 } }) do
        box = Login(lines)
        box:Switch(chat[1], chat[2], "")
        box:Type("a new line")
        local before = box:Destination()
        box:Press("UP", 3)
        Eq(box:Destination(), "WHISPER Cato", label .. ": the third line back")
        box:Press("DOWN", 3)
        Eq(box.text, "a new line", label .. ": Down did not return to the draft")
        Eq(box:Destination(), before, label .. ": the draft came back in another chat")
        Eq(box.header, before, label .. ": the header does not show the draft's chat")
    end

    ------------------------------------------------------------------ lines without a chat of their own
    -- A slash command, and a line saved by an older version without its
    -- command, leave the box in the chat of the draft.
    box, lines = Login({ "/dance", "saved without a command" })
    box:Say("/g hello")
    box:Type("/p ")
    box:Press("UP", 2)
    Eq(box.text .. " to " .. box.header, "saved without a command to PARTY", label .. ": a line without a command")
    box:Press("UP")
    Eq(box.text .. " to " .. box.header, "/dance to PARTY", label .. ": a slash command took over the last line's chat")
    box = Login({ "/w " .. client.name .. " hi" })
    box:Press("UP")
    Eq(box.text .. " to " .. box.header, "hi to WHISPER " .. client.name, label .. ": an old line that kept its command")
    box, lines = Login()
    box:Say("/dance")
    Eq(lines[1], "/dance", label .. ": a slash command is saved as typed")

    ------------------------------------------------------------------ a restricted draft target
    box = Login({ "/g hello" })
    box.attributes.chatType, box.attributes.tellTarget = "WHISPER", SECRET
    box:Type("a reply")
    box:Press("UP")
    Eq(box.text, "a reply", label .. ": a draft that cannot be given back was replaced")
    -- The same name left over from an earlier reply does not stop the recall.
    box.attributes.chatType = "SAY"
    box:Press("UP")
    Eq(box.text .. " to " .. box.header, "hello to GUILD", label .. ": a stale restricted target blocked the recall")
    box:Press("DOWN")
    Eq(box.text .. " to " .. box.header, "a reply to SAY", label .. ": the draft after a stale restricted target")
end
print("PASS typed chat lines: Up brings a line back with its chat and target")
