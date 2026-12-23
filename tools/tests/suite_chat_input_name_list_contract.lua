-- Up and Down in Blizzard's name list under the chat input, with "Remember
-- typed lines" on (saveInputHistory), on Retail and Forever. The list is the
-- same code in both clients (Blizzard_AutoComplete/AutoComplete.lua): it turns
-- the box's alt-arrow mode off, so a plain arrow moves its selection
-- (AutoComplete_IncrementSelection) and is reported to the Suite as well,
-- which sees the key first (Suite.ChatState's OnKeyDown).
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

local function Session(lines)
    MSUFSuiteChatHistory = { tabs = {}, clock = 0, input = lines }
    local C = { M = { active = true, config = { saveInputHistory = true } } }
    assert(loadfile(root .. "/MSUF_Suite_Chat/History.lua"))("MSUF_Suite_Chat",
        { Chat = C, Suite = S, NS = { ChatLocked = function() return false end } })
    AutoCompleteBox = { selected = 0, IsShown = function(self) return self.names ~= nil end }
    local list, box = AutoCompleteBox, { text = "" }
    function box:GetText() return self.text end
    function box:SetText(text) self.text = text end
    function box:GetAttribute(key) return key == "chatType" and "SAY" or nil end
    function box:SetAttribute() end
    function box:UpdateHeader() end
    -- "/w Al" typed: the first of the matching names is selected.
    function box:Suggest(text, ...)
        self.text = text
        list.parent, list.names, list.selected = self, { ... }, 1
    end
    function box:Press(key)
        C.HistoryKey(self, key)
        if not (list:IsShown() and list.parent == self) then return end
        if key == "ENTER" then
            self.text, list.names = "/w " .. list.names[list.selected] .. " ", nil
        else
            list.selected = (list.selected - 1 + (key == "UP" and -1 or 1)) % #list.names + 1
        end
    end
    return box, list
end

local CLIENTS = {
    Retail = { challenge = { IsChallengeModeActive = function() return false end } },
    Forever = {}, -- no Mythic+ service
}
for name, client in pairs(CLIENTS) do
    C_ChallengeMode = client.challenge

    ------------------------------------------------------------------ choosing a name
    local box, list = Session({ "an older line", "hello all" })
    box:Suggest("/w Al", "Aldor", "Alena", "Alrik")
    box:Press("UP")
    Eq(box.text, "/w Al", name .. ": Up in the name list replaced the typed whisper")
    Eq(list.selected, 3, name .. ": Up did not move the selection in the name list")
    box:Press("DOWN")
    box:Press("DOWN")
    Eq(box.text, "/w Al", name .. ": Down in the name list replaced the typed whisper")
    box:Press("ENTER")
    Eq(box.text, "/w Alena ", name .. ": Enter did not take the selected name")
    Eq(#MSUFSuiteChatHistory.input, 2, name .. ": choosing a name was remembered as a typed line")
    -- The arrows in the list began no walk that Down could end.
    box.text = "/w Alena see you at eight"
    box:Press("DOWN")
    Eq(box.text, "/w Alena see you at eight", name .. ": the name list left a walk behind")
    -- Without the list the arrows recall again, with a whisper in the box too.
    box:Press("UP")
    Eq(box.text, "hello all", name .. ": Up without the name list did not recall")

    ------------------------------------------------------------------ in the middle of a walk
    box:Suggest("/w Al", "Aldor", "Alena")
    box:Press("UP")
    box:Press("DOWN")
    Eq(box.text, "/w Al", name .. ": an arrow in the name list went on with the walk")
    list.names = nil
    box:Press("UP")
    Eq(box.text, "an older line", name .. ": the name list moved the walk")

    ------------------------------------------------------------------ the list of another box
    box = Session({ "hello all" })
    list = AutoCompleteBox
    list.parent, list.names = {}, { "Aldor", "Alena" }
    box:Press("UP")
    Eq(box.text, "hello all", name .. ": the name list of another box blocked the recall")
end
print("PASS typed chat lines: the arrows in Blizzard's name list leave the text alone")
