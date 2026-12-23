-- Up and Down on Blizzard's chat input with "Remember typed lines" on
-- (saveInputHistory) while no remembered line can be shown, on Retail and
-- Forever. The box follows Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua,
-- the same code in both clients. A physical key reaches the Suite first
-- (Suite.ChatState's OnKeyDown), then the box's own handler.
local root = assert(arg[1], "suite root required")
local function Eq(actual, expected, label)
    if actual ~= expected then error(label .. ": " .. tostring(actual) .. " instead of " .. tostring(expected), 2) end
end

IsAltKeyDown, GetCVarBool = function() return false end, function() return false end
IsSecureCmd = function(command) return command:lower() == "/cast" end
local S = {
    Public = function() return true end,
    PublicText = function(value) return type(value) == "string" and value ~= "" and value or nil end,
    Finite = function(value) return type(value) == "number" and value - value == 0 end,
    Text = function(text) return text end,
}

-- A session of the character: the file loads again over the saved lines.
local function Session(lines)
    MSUFSuiteChatHistory = { tabs = {}, clock = 0, input = lines }
    local C = { M = { active = true, config = { saveInputHistory = true } } }
    assert(loadfile(root .. "/MSUF_Suite_Chat/History.lua"))("MSUF_Suite_Chat",
        { Chat = C, Suite = S, NS = { ChatLocked = function() return false end } })
    local box = { text = "" }
    function box:GetText() return self.text end
    function box:SetText(text) self.text = text end
    -- Everything here is typed in Say.
    function box:GetAttribute(key) return key == "chatType" and "SAY" or nil end
    function box:SetAttribute() end
    function box:UpdateHeader() end
    function box:Type(text) self.text = self.text .. text end
    -- Enter sends the line and gives the box up (SendMessage, ClearChat).
    function box:Press(key)
        C.HistoryKey(self, key)
        if key ~= "ENTER" then return end
        self.text = ""
        C.HistoryBox("release", self)
    end
    return box, C
end

local CLIENTS = {
    Retail = { challenge = { IsChallengeModeActive = function() return false end } },
    Forever = {}, -- no Mythic+ service
}
for name, client in pairs(CLIENTS) do
    C_ChallengeMode = client.challenge

    ------------------------------------------------------------------ nothing to recall
    -- An Up without a line to show starts no walk, so Down has nothing to
    -- return to and leaves the message alone.
    for label, lines in pairs({ ["nothing saved"] = {}, ["only a secure command saved"] = { "/cast Fireball" } }) do
        local box = Session(lines)
        box:Type("hi")
        box:Press("UP")
        Eq(box.text, "hi", name .. ", " .. label .. ": Up changed the message")
        box:Type(" everyone wait for the tank")
        box:Press("DOWN")
        Eq(box.text, "hi everyone wait for the tank", name .. ", " .. label .. ": Down erased the typed message")
    end
    local box, C = Session({ "an old line" })
    C.ClearHistory()
    box:Press("UP")
    box:Type("typed after clearing")
    box:Press("DOWN")
    Eq(box.text, "typed after clearing", name .. ": Down erased the message typed after clearing the history")
    -- With a line to show the walk works as before, and ends at the draft.
    box:Press("ENTER")
    box:Type("draft")
    box:Press("UP")
    Eq(box.text, "typed after clearing", name .. ": Up did not bring the last line")
    box:Press("UP")
    Eq(box.text, "typed after clearing", name .. ": Up went past the oldest line")
    box:Press("DOWN")
    Eq(box.text, "draft", name .. ": Down did not return to the draft")
    box:Type(" of a new message")
    box:Press("DOWN")
    Eq(box.text, "draft of a new message", name .. ": Down kept the finished walk")
end
print("PASS typed chat lines: Up without a line keeps the message")
