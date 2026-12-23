-- Whisper messenger: which character a conversation belongs to, on both clients. A whisper, New, the player's own line
-- and the saved conversations of one character share one tab, and a reply goes to the name as Blizzard spelled it.
--   Retail: "Name-Realm". A typed name without a realm is on the player's realm, and no name holds a blank.
--   WoW Forever: every character is "First Last" (Blizzard_FrameXMLUtil/Camelot/NameUtil.lua), unique in its region.
--   The client also takes "First-Last" (Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua, ExtractTellTarget).
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local checks = 0
local function Equal(actual, wanted, message)
    checks = checks + 1
    assert(actual == wanted, message .. ": " .. tostring(actual) .. ", expected " .. tostring(wanted))
end

date, ChatFrameUtil = os.date, {}
GetNormalizedRealmName = function() return "Home" end
GetPlayerInfoByGUID = function() end
ChatTypeInfo = { WHISPER = { id = 5 }, WHISPER_INFORM = { id = 6 } }
local target
C_ChatInfo = {
    IsChatLineCensored = function() return false end,
    SendChatMessage = function(_, _, _, name) target = name end,
}
local function Finite(value) return type(value) == "number" and value - value == 0 end
local function PublicText(value) return type(value) == "string" and value ~= "" and value or nil end

-- The real messenger with its window replaced by its visibility. saved: { peer, text } of earlier sessions.
local function Messenger(flavor, saved)
    local m = { refused = 0, lineID = 0 }
    local module, listeners, handlers, shown = nil, {}, nil, false
    local S = {
        Text = function(text) return text end, Public = function() return true end,
        Finite = Finite, PublicText = PublicText, Print = function() m.refused = m.refused + 1 end,
        AskText = function(_, question) m.question = question end,
        Install = function(_, installed) module = installed end,
    }
    local NS = {
        Client = { isForever = flavor == "Forever" },
        InCombat = function() return false end, ChatLocked = function() return false end,
    }
    assert(loadfile(root .. "/MSUF_Suite/Core/InventoryRules.lua"))("MSUF_Suite", NS)
    local config = { saveHistory = true, historyLines = 40, historyConversations = true }
    local P = { NS = NS, Suite = S, Chat = { M = { config = config }, ClassHex = function() end } }
    MSUFSuiteChatHistory = nil
    for _, name in ipairs({ "Copy", "History", "MessengerData" }) do
        assert(loadfile(root .. "/MSUF_Suite_Chat/" .. name .. ".lua"))("MSUF_Suite_Chat", P)
    end
    local D = P.Messenger
    D.Window = {
        SetHandlers = function(all) handlers = all end,
        Apply = function() end, Refresh = function() end, FocusInput = function() end,
        IsShown = function() return shown end,
        Show = function()
            shown = true
            D.Seed(D.selected)
        end,
    }
    assert(loadfile(root .. "/MSUF_Suite_Chat/Messenger.lua"))("MSUF_Suite_Chat", P)
    P.Chat.CompileHistory(config)
    for index, row in ipairs(saved or {}) do
        P.Chat.HistoryWhisper(("|Hplayer:%s:%d:WHISPER:X|h[X]|h: %s"):format(row[1], 900 + index, row[2]), 5)
    end
    module.context = {
        Event = function(_, event, callback) listeners[event] = callback end,
        RemoveEvent = function(_, event) listeners[event] = nil end,
    }
    module.config = { character = true, showArchive = true, maxTabs = 8, maxLines = 40 }
    module.active = true
    module:Enable()

    function m:Whisper(name, own)
        self.lineID = self.lineID + 1
        local event = own and "CHAT_MSG_WHISPER_INFORM" or "CHAT_MSG_WHISPER"
        listeners[event](module, event, "line", name, "", "", "", "", 0, 0, "", 0, self.lineID, nil)
    end
    -- New, a name and Enter.
    function m:New(typed)
        handlers.ask()
        self.question.callback(typed)
    end
    -- Each open conversation with its number of lines.
    function m:Tabs()
        local tabs = {}
        for index, tab in ipairs(D.tabs) do tabs[index] = tab.label .. " " .. #tab.lines end
        return table.concat(tabs, ", ")
    end
    function m:Reply()
        target = nil
        module:Send("answer")
        return target
    end
    m.D = D
    return m
end

local function Refused(m, flavor, names)
    for _, typed in ipairs(names) do
        local tabs, before = m:Tabs(), m.refused
        m:New(typed)
        Equal(m:Tabs(), tabs, flavor .. ", conversations after typing '" .. typed .. "'")
        Equal(m.refused, before + 1, flavor .. ", the player was told that '" .. typed .. "' is no name")
    end
end

local LONG = ("x"):rep(97)
do
    local m = Messenger("Forever")
    m:Whisper("Ally Surname")
    m:Whisper("Ally Surname-Home")
    m:Whisper("Ally Surname", true)
    Equal(m:Tabs(), "Ally Surname 3", "Forever, a whisper, one that names the realm and the answer")
    Equal(m.D.nativeOnly, 0, "Forever, whispers called restricted")
    m:Whisper("Ally Other")
    Equal(m:Tabs(), "Ally Surname 3, Ally Other 1", "Forever, another character with the same first name")
    for _, typed in ipairs({ "Ally Surname", " ally surname ", "Ally-Surname", "Ally Surname-Home" }) do
        m:New(typed)
        Equal(m.D.selected.label, "Ally Surname", "Forever, the conversation New opens for '" .. typed .. "'")
        Equal(m:Reply(), "Ally Surname-Home", "Forever, the reply after New '" .. typed .. "'")
    end
    m:New("Berta-Second")
    Equal(m.D.selected.label, "Berta Second", "Forever, a new conversation typed as First-Last")
    Equal(m:Reply(), "Berta-Second", "Forever, its first line goes to the typed name")
    m:Whisper("Berta Second", true)
    m:Whisper("Berta Second")
    Equal(m:Tabs(), "Ally Surname 3, Ally Other 1, Berta Second 2", "Forever, both lines with the typed character")
    Equal(m:Reply(), "Berta Second", "Forever, the reply after the first answer")
    -- 12 letters is the client's limit for each part (Blizzard_CharacterCreate.xml).
    local cyrillic = ("\208\150"):rep(12) .. " " .. ("\208\149"):rep(12)
    m:Whisper(cyrillic .. "-Home")
    Equal(m.D.tabs[4].label, cyrillic, "Forever, the longest name")
    Refused(m, "Forever", { "Ally-Surname hello", "Ally-Surname-Home hello", "Ally--Surname",
        "Ally Surname-Home-X", "Ally Surname hello", "Ally  Surname", "|cffff0000Ally Surname", "Ally\tSurname", "  ", LONG })

    m:Whisper("Éva Müller-Home")
    m:New("éva-müller")
    Equal(m:Reply(), "Éva Müller-Home", "Forever, preserve the native name after an accented lookup")

    m = Messenger("Forever", { { "Old Friend-Home", "one" }, { "Someone Else", "two" }, { "Old Friend", "three" } })
    m.D.RestoreRecent(4)
    Equal(m:Tabs(), "Old Friend 2, Someone Else 1", "Forever, saved conversations")
    m = Messenger("Forever", { { "Old Friend-Home", "one" } })
    m:New("Old Friend")
    Equal(m:Tabs(), "Old Friend 1", "Forever, a saved conversation opened by its name")
end

do
    local m = Messenger("Mainline")
    m:Whisper("Ally-Home")
    m:Whisper("ally-home", true)
    m:Whisper("Ally-Other")
    Equal(m:Tabs(), "Ally 2, Ally-Other 1", "Retail, the same name on two realms")
    m:New("ally")
    Equal(m:Reply(), "Ally-Home", "Retail, a typed name without a realm")
    m:New("Ally-Other")
    Equal(m:Reply(), "Ally-Other", "Retail, a typed name with its realm")
    m:New("Newcomer")
    Equal(m:Reply(), "Newcomer-Home", "Retail, a new conversation")
    Refused(m, "Retail", { "Ally Surname", "Ally Surname-Home", "|cffff0000Ally", "Ally\tHome", "-", LONG })

    m = Messenger("Mainline", { { "Old-Home", "one" }, { "Old-Other", "two" }, { "Old-Home", "three" } })
    m.D.RestoreRecent(4)
    Equal(m:Tabs(), "Old 2, Old-Other 1", "Retail, saved conversations")
end
print("PASS whisper messenger names on Retail and WoW Forever: " .. checks .. " checks")
