-- Chat message tools: formatting through the native transform, saved
-- history per character, the combat log left alone, the msufurl link
-- handler and the idle fade in combat. The client model follows Blizzard's
-- source on Retail and Forever: ChatFrame2 is the combat log (COMBATLOG),
-- the voice transcription window has its own event handler, chat frames
-- hold 128 lines and BackFillMessage adds behind the oldest one.
local root = assert(arg[1])
local strict = arg[2] and assert(loadfile(arg[2]))()
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local function eq(a, b, label) assert(a == b, (label or "value") .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end

local combat = false
local function NotInGuild() return false end
IsInGuild = NotInGuild
ChatTypeInfo = { SYSTEM = { id = 1 } }
FCF_IsChatWindowIndexActive = function() return true end
local messageFilters = {}
ChatFrameUtil = {
    AddMessageEventFilter = function(event, filter)
        assert(not messageFilters[event], "a body filter registered twice")
        messageFilters[event] = filter
    end,
    RemoveMessageEventFilter = function(event, filter)
        eq(messageFilters[event], filter, "body filter ownership")
        messageFilters[event] = nil
    end,
}
local censoredID
C_ChatInfo = { IsChatLineCensored = function(id) return id == censoredID end }
-- Blizzard's general dock (FloatingChatFrame.xml) exists at login on both
-- clients; nothing is selected in it here.
GENERAL_CHAT_DOCK = {}
local NS = { Safety = { IsForbidden = function() return false end }, IsCombatLocked = function() return combat end,
    RootDB = {}, ChatState = dofile(root .. "/tools/tests/suite_test_support.lua").ChatStateMock() }
-- The windows here are permanent; their input lines are followed.
NS.ChatState.IsPermanentBox = function(box) return box.window ~= nil and not box.window.isTemporary end
-- A host without a custom class pack falls back to native class atlases.
NS.HostBridge = { ClassPack = function() return nil end, ClassTag = function() return nil end }
local S = {
    Public = function(v) return v ~= "secret" end,
    Finite = function(v) return type(v) == "number" and v == v and v > -math.huge and v < math.huge end,
    Text = function(v) return v end,
    ClassRGB = function() return 1, .5, 0 end,
    Dispatch = function(callback, ...) return callback(...) end,
}
S.PublicText = function(v) return v ~= "secret" and type(v) == "string" and v ~= "" and v or nil end
S.Queue = function() error("chat message tools queued the module for combat end") end
local config, catalogNS = Support.CatalogDefaults(root, "chat")
NS.ChatSoundChannels = catalogNS.ChatSoundChannels
NS.ValidChatTimestampFormat = catalogNS.ValidChatTimestampFormat
config.saveHistory, config.historyLines, config.linkURLs, config.colorMentionNames = true, 20, true, true
local events = {}
local context = { removed = {}, combat = {} }
function context:Event(event, callback, options)
    events[event], self.combat[event] = callback, Support.InCombatOption(options) or nil
end
function context:RemoveEvent(event) events[event], self.combat[event] = nil, nil end
local copied
local C
local function LoadChat(saved)
    MSUFSuiteChatHistory = saved
    local handlers = {}
    LinkUtil = { RegisterLinkHandler = function(kind, handler)
        assert(not handlers[kind], "a link handler was registered twice in one session")
        handlers[kind] = handler
    end, IsLinkHandlerRegistered = function(kind) return handlers[kind] ~= nil end }
    assert(loadfile(root .. "/MSUF_Suite/Core/InventoryRules.lua"))("MSUF_Suite", NS)
    local private = { NS = NS, Suite = S }
    local toc = Support.TocFiles(root, "MSUF_Suite_Chat")
    local position = {}
    for i, file in ipairs(toc) do position[file] = i end
    local files = { "Shared.lua", "Appearance.lua", "MinimalChrome.lua", "FadeAnimation.lua", "Unread.lua", "History.lua", "Fade.lua", "Messages.lua" }
    for i = 2, #files do
        assert(position[files[i - 1]] < position[files[i]], files[i] .. " loads before " .. files[i - 1])
    end
    for _, file in ipairs(files) do assert(loadfile(root .. "/MSUF_Suite_Chat/" .. file))("MSUF_Suite_Chat", private) end
    local chat = private.Chat
    chat.ShowURL = function(url) copied = url end
    local module = chat.M
    -- The shipped context timers (MSUF_Suite_Modules/Timers.lua) on the stub.
    module.config, module.active = config, true
    NS.Dispatch = S.Dispatch
    module.context = Support.ModuleTimers(root, S, NS)("chat", module, context)
    return chat, module, handlers
end
-- Blizzard's global strings and the chat constants are read once per compile.
local strings = { CHAT_GUILD_GET = "|Hchannel:GUILD|h[Guild]|h %s: ", CHAT_PARTY_GET = "|Hchannel:PARTY|h[Party]|h %s: ",
    CHAT_RAID_GET = "[Raid] %s: ", CHAT_RAID_WARNING_GET = "[Raid Warning] %s: ",
    CHAT_INSTANCE_CHAT_GET = "[Instance] %s: ", CHAT_OFFICER_GET = "[Officer] %s: " }
local stringReads = 0
setmetatable(_G, { __index = function(_, key)
    if strings[key] then
        stringReads = stringReads + 1
        return strings[key]
    end
end })
UnitName = function(unit) return unit == "party1" and "Mapko" or "Other" end
UnitClass = function() return "Mage", "MAGE" end
IsInRaid = function() return false end
GetNumSubgroupMembers = function() return 1 end
GetChatWindowInfo = function(id) return id == 1 and "General" or "Other" end
Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
CHAT_FRAME_FADE_OUT_TIME = 2.0
local nativeStamp, cvarReads = "none", 0
C_CVar = { GetCVar = function(key)
    assert(key == "showTimestamps")
    cvarReads = cvarReads + 1
    return nativeStamp
end }
local clock = 1000
time = function() return clock end
local dates = { ["%H:%M"] = "12:34", ["%H:%M "] = "12:34 ", ["%I:%M "] = "12:34 ",
    ["%I:%M %p"] = "12:34 PM", ["%I:%M %p "] = "12:34 PM " }
date = function(format)
    if format:find("%Q", 1, true) or format:sub(-1) == "%" then error("invalid date format") end
    return dates[format] or "[12:34]"
end
TimeUtil = { BetterDate = function(format) return date(format) end }
local now = 0
GetTime = function() return now end
-- The context timers' waits (C_Timer.After cannot be cancelled).
local timers = {}
C_Timer = { After = function(delay, callback)
    timers[#timers + 1] = { callback = callback, delay = delay, due = now + delay }
end }
local function RunTimers(untilTime)
    now = untilTime
    local ran = true
    while ran do
        ran = false
        for i, timer in ipairs(timers) do
            if not timer.cancelled and timer.due <= now then
                table.remove(timers, i)
                timer.callback()
                ran = true
                break
            end
        end
    end
end
local securePostHooks = {}
hooksecurefunc = function(frame, method, callback)
    assert(type(frame) ~= "string", "unexpected global hook " .. tostring(frame))
    eq(method, "AddMessage", "only the native message post-hook")
    frame.securePostHooks = frame.securePostHooks or {}
    frame.securePostHooks[#frame.securePostHooks + 1] = callback
    securePostHooks[frame] = true
end

-- Blizzard reparents the input to UIParent. The idle fade follows its focus through
-- Suite.ChatState's box reports (Blizzard's EventRegistry triggers), never
-- through a script hook.
local boxReport
local function EditBox(window)
    local box = { alpha = 1, window = window }
    function box:GetAlpha() return self.alpha end
    function box:SetAlpha(alpha) self.alpha = alpha end
    function box:GetEffectiveAlpha() return self.alpha end
    function box:HasFocus() return self.focused == true end
    function box:HookScript(script) error("the idle fade hooked the input line's " .. script) end
    -- ChatFrame.OnEditBoxFocusGained/Lost fire first in Blizzard's handlers.
    function box:SetFocus()
        self.focused = true
        if boxReport then boxReport("focus", self) end
    end
    function box:ClearFocus()
        self.focused = false
        if boxReport then boxReport("release", self) end
    end
    return box
end

local function Frame(id, name)
    local frame = { lines = {}, payloads = {}, scripts = {}, alpha = 1, id = id, name = name or ("ChatFrame" .. id) }
    function frame:GetName() return self.name end
    function frame:GetID() return self.id end
    function frame:GetMaxLines() return 128 end
    function frame:GetNumMessages() return #self.lines end
    function frame:AddMessage(text, ...)
        self.lines[#self.lines + 1] = text
        self.payloads[#self.lines] = { n = select("#", ...), ... }
        for _, callback in ipairs(self.securePostHooks or {}) do callback(self, text, ...) end
    end
    -- Blizzard's BackFillMessage pushes behind the oldest line, never past MaxLines.
    function frame:BackFillMessage(text, ...)
        if #self.lines >= 128 then return end
        table.insert(self.lines, 1, text)
        table.insert(self.payloads, 1, { n = select("#", ...), ... })
        self.backfilled = (self.backfilled or 0) + 1
    end
    function frame:TransformMessages(predicate, transform)
        self.transforms = (self.transforms or 0) + 1
        for index, text in ipairs(self.lines) do
            local payload = self.payloads[index]
            if predicate(text, unpack(payload, 1, payload.n)) then
                local values = { transform(text, unpack(payload, 1, payload.n)) }
                self.lines[index] = values[1]
                for i = 1, payload.n do payload[i] = values[i + 1] end
            end
        end
    end
    -- These windows never wrap their 128 lines, so storage order is the
    -- display order and the newest line (index 1, the front) is stored last.
    frame.historyBuffer = { CalculateElementIndex = function(_, index) return #frame.lines - index + 1 end }
    function frame:HookScript(script) error("chat message tools hooked the " .. script .. " script") end
    function frame:GetAlpha() return self.alpha end
    function frame:SetAlpha(alpha) self.alpha = alpha end
    frame.editBox = EditBox(frame)
    return frame
end
ChatFrame2 = Frame(2)

local saved
local M, handlers
C, M, handlers = LoadChat(nil)
C.MessagesRefresh(M)
assert(handlers.msufurl, "URL clicks did not register Blizzard's link handler")
do
    local body = "visit https://example.org/20%20."
    local event = "CHAT_MSG_SAY"
    local filter = assert(messageFilters[event], "ordinary chat never got the pre-insert URL filter")
    assert(not messageFilters.CHAT_MSG_SYSTEM and not messageFilters.CHAT_MSG_CHANNEL_NOTICE,
        "filter registered on a token-bearing event")
    local metadata = { [1] = "Player", [7] = 0, [10] = 31, [13] = false }
    local discard, linked, sender, _, _, _, _, _, channel, _, _, lineID, _, _, mobile =
        filter(nil, event, body, unpack(metadata, 1, 13))
    eq(discard, false, "URL filter discarded a line")
    eq(sender, "Player", "sender changed")
    eq(channel, 0, "channel changed")
    eq(lineID, 31, "line identity changed")
    eq(mobile, false, "trailing metadata changed")
    eq(linked, "visit |Hmsufurl:https://example.org/20%20|h[https://example.org/20%20]|h.")
    eq(filter(nil, event, linked, unpack(metadata, 1, 13)), nil, "an existing link was rewritten")
    config.spamFilter = true
    eq(messageFilters.CHAT_MSG_CHANNEL(nil, "CHAT_MSG_CHANNEL", body, unpack(metadata, 1, 13)), nil,
        "the URL filter changed raw text needed by spam matching")
    config.spamFilter = false
    censoredID = 31
    eq(filter(nil, event, body, unpack(metadata, 1, 13)), nil, "censored body was modified")
    censoredID = nil
    eq(filter(nil, event, "secret", unpack(metadata, 1, 13)), nil, "secret body was modified")
    eq(filter(nil, event, body), nil, "an unidentified line was transformed before native censoring")
    local frame = Frame(6)
    C.ApplyMessages(M, frame)
    frame:AddMessage("Player: " .. linked, 1, 1, 1, 1, 2, 3, event)
    eq(frame.transforms, nil, "a preformatted URL still scanned the native buffer")
    config.allTimestamps = true
    C.MessagesRefresh(M)
    local loot = assert(messageFilters.CHAT_MSG_LOOT)
    local _, stamped, kept = loot(frame, "CHAT_MSG_LOOT", "You receive loot.", "sender")
    eq(stamped, "[12:34] You receive loot.")
    eq(kept, "sender")
    frame:AddMessage(stamped, 1, 1, 1)
    eq(frame.transforms, nil, "verbatim loot formatting scanned the native buffer")
    config.allTimestamps = false
    C.MessagesRefresh(M)
end
assert(events.GROUP_ROSTER_UPDATE and not events.CHAT_MSG_WHISPER,
    "message events did not follow the enabled tools")
-- Chat is a geometry module: these text and sound listeners must also run
-- in combat (the context's allowCombat).
assert(context.combat.GROUP_ROSTER_UPDATE == true, "the group name colors wait for the end of combat")
do
    local kit = config.whisperSoundKit
    config.whisperSoundKit = 12867
    C.MessagesRefresh(M)
    assert(events.CHAT_MSG_WHISPER and context.combat.CHAT_MSG_WHISPER == true,
        "the whisper sound waits for the end of combat")
    config.whisperSoundKit = kit
    C.MessagesRefresh(M)
end
C.MessageRoster()
-- The rendered line of one message: a window's message hook rewrites what it
-- is handed through the window's own TransformMessages, so the window's
-- newest stored line is the result (a temporary window keeps no history).
local formatWindow
local function Rendered(text)
    if not formatWindow then
        formatWindow = Frame(9)
        formatWindow.isTemporary = true; formatWindow.inUse = true
        C.ApplyMessages(M, formatWindow)
    end
    formatWindow:AddMessage(text)
    return formatWindow.lines[#formatWindow.lines]
end
do
    local prior, priorText = ChatTypeInfo, ERR_FRIEND_ONLINE_SS
    ChatTypeInfo, ERR_FRIEND_ONLINE_SS = { SYSTEM = { id = 21 } }, "|Hplayer:%s|h[%s]|h ist jetzt online."
    local requests = 0
    C_GuildInfo = { GuildRoster = function() requests = requests + 1 end }
    IsInGuild = function() return true end
    GetNumGuildMembers = function() return 0 end
    C.MessagesRefresh(M)
    C.MessagesRefresh(M)
    eq(requests, 1, "cold guild roster requested more than once")
    local reads, names = 0, { "Lýria-Realm", "Bob-One", "Bob-Two", "Hidden-Realm" }
    GetNumGuildMembers = function() return #names end
    GetGuildRosterInfo = function(index)
        reads = reads + 1
        return names[index], nil, nil, nil, nil, nil, nil, nil, true, nil, index == 4 and "secret" or "HUNTER"
    end
    local window = Frame(9)
    window.isTemporary, window.inUse = true, true
    C.ApplyMessages(M, window)
    local function Line(text, id)
        window:AddMessage(text, 1, 1, 1, id)
        return window.lines[#window.lines]
    end
    local online = ERR_FRIEND_ONLINE_SS:format("Lýria-Realm", "Lýria")
    local colored = ERR_FRIEND_ONLINE_SS:format("Lýria-Realm", "|cffff8000Lýria|r")
    eq(Line(online, 22), online)
    eq(Line(online, "secret"), online)
    eq(Line(online .. " extra", 21), online .. " extra")
    eq(reads, 0)
    eq(Line(online, 21), colored)
    eq(Line(colored, 21), colored)
    for _, name in ipairs({ "Bob", "Hidden", "Unknown" }) do
        local raw = ERR_FRIEND_ONLINE_SS:format(name, name)
        eq(Line(raw, 21), raw)
    end
    eq(reads, #names, "repeated guild roster walk")
    config.allTimestamps = true
    C.MessagesRefresh(M)
    eq(Line(online, 21), "[12:34] " .. colored)
    config.allTimestamps, config.colorMentionNames = false, false
    C.MessagesRefresh(M)
    eq(Line(online, 21), online)
    config.colorMentionNames = true
    C.MessagesRefresh(M)
    names[1] = "Other-Realm"
    events.PLAYER_GUILD_UPDATE()
    eq(Line(online, 21), online)
    C_GuildInfo, IsInGuild, GetNumGuildMembers, GetGuildRosterInfo = nil, NotInGuild, nil, nil
    ChatTypeInfo, ERR_FRIEND_ONLINE_SS = prior, priorText
end
local formatted = Rendered("Mapko https://example.org/Mapko. |Hspell:123|h[Mapko]|h")
assert(formatted:find("|cffff8000Mapko|r", 1, true), "public mention colored")
assert(formatted:find("|Hmsufurl:https://example.org/Mapko|h", 1, true), "URL preserved as copy link")
assert(formatted:find("|Hspell:123|h[Mapko]|h", 1, true), "native hyperlink not changed")
eq(Rendered("secret"), "secret", "a restricted message was rewritten")
-- SetItemRef asks LinkUtil first and stops when the handler answers.
eq(handlers.msufurl("msufurl:https://example.org/x", "[x]", { type = "msufurl", options = "https://example.org/x" }), nil,
    "the URL handler must answer as handled")
eq(copied, "https://example.org/x", "clicking a URL did not open its copy box")
-- An address keeps the bracket it opened itself; the sentence keeps its own brackets, quotes and marks.
do
    local function Copies(text, url, tail)
        eq(Rendered(text), text:gsub("https.*", function() return "|Hmsufurl:" .. url .. "|h[" .. url .. "]|h" .. tail end), text)
        handlers.msufurl(nil, nil, { options = url })
        eq(copied, url, "copy box")
    end
    local wiki = "https://example.org/wiki/Sword_(item)"
    Copies("see " .. wiki, wiki, "")
    Copies("(see " .. wiki .. ").", wiki, ").")
    Copies("(" .. wiki .. "?x=1)", wiki .. "?x=1", ")")
    Copies("(https://example.org/a)", "https://example.org/a", ")")
    Copies("[https://example.org/a],", "https://example.org/a", "],")
    Copies("\"https://example.org/a\"!", "https://example.org/a", "\"!")
    Copies("'https://example.org/a[1]'", "https://example.org/a[1]", "'")
end
config.allTimestamps, config.timestampFormat = true, "%Q"
C.CompileMessages(config)
assert(Rendered("hello"):find("[12:34]", 1, true), "invalid timestamp falls back")
config.timestampFormat = "%"
C.CompileMessages(config)
assert(Rendered("hello"):find("[12:34]", 1, true))
-- Blizzard's own stamp (showTimestamps) is replaced, not repeated.
config.timestampFormat = "[%H:%M]"
nativeStamp = "%H:%M "
C.CompileMessages(config)
eq(Rendered("12:34 hello"), "[12:34] hello", "Blizzard's own timestamp was kept next to the Suite stamp")
do
    local readCount, previous = cvarReads, clock
    clock = previous + 1
    eq(Rendered("12:34 one second later"), "[12:34] one second later", "native format changed on a clock tick")
    eq(cvarReads, readCount, "the timestamp clock re-read an unchanged CVar")
    clock = previous
end
-- Also when Blizzard's stamp fits the Suite's own pattern; a line with the Suite's longer stamp stays as it is.
for _, case in ipairs({ { "%H:%M", "%I:%M %p ", "12:34 PM hello", "12:34 hello" },
    { "%H:%M", "%H:%M ", "12:34 hello", "12:34 hello" },
    { "%I:%M %p", "%I:%M ", "12:34 hello", "12:34 PM hello" } }) do
    config.timestampFormat, nativeStamp = case[1], case[2]
    C.CompileMessages(config)
    eq(Rendered(case[3]), case[4], "Blizzard's " .. case[2] .. "stamp next to the Suite's " .. case[1])
    eq(Rendered(case[4]), case[4], "a stamped line handed in again")
end
config.timestampFormat = "[%H:%M]"
-- Blizzard reuses a closed temporary whisper window and copies the source
-- window's rendered lines into it through AddMessage
-- (FCF_OpenTemporaryWindow): a line that already starts with a Suite stamp,
-- also one from an earlier minute, is not stamped again.
nativeStamp = "none"
C.CompileMessages(config)
local whisper = "|Hplayer:Bob|h[Bob]|h whispers: hello"
local stamped = Rendered(whisper)
eq(stamped, "[12:34] " .. whisper, "a whisper line was not stamped")
eq(Rendered(stamped), stamped, "a copied whisper line got a second timestamp")
eq(Rendered("[09:05] " .. whisper), "[09:05] " .. whisper, "a copied line from an earlier minute got a second timestamp")
eq(Rendered("[Raid Warning] Bob: pull"), "[12:34] [Raid Warning] Bob: pull", "a bracketed prefix was taken for a stamp")
do
    -- Every format the setting accepts, with the client's own date():
    -- this runtime's %c, %x and %X, and macOS's %c.
    local stubDate = date
    date = function(format, when) return os.date(format, when or clock) end
    local preview = { Suite = catalogNS }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Chat/ChatPreviewText.lua"))("MSUF_Suite_EditorContent", preview)
    local fallback = date("[%H:%M]")
    for _, case in ipairs({ { "*t", fallback }, { "!*t", fallback }, { "*t\000x", fallback }, { "!*t\000x", fallback },
        { "prefix\000suffix", fallback }, { "[*t]", "[*t]" }, { "*t!", "*t!" }, { " *t", " *t" } }) do
        local format, expected = case[1], case[2]
        config.timestampFormat = format
        C.CompileMessages(config)
        eq(Rendered(whisper), expected .. " " .. whisper, "message timestamp " .. format)
        eq(preview.ChatPreviewText.Stamp(config), expected .. " ", "preview timestamp " .. format)
        eq(config.timestampFormat, format, "saved timestamp format")
    end
    for _, format in ipairs({ "[%H:%M]", "%H:%M:%S", "[%I:%M %p]", "<%a %d.%m.>", "[%c]", "%x %X",
        "(%Y-%m-%d)", "%B %j %%", "[%H:%M %z]" }) do
        config.timestampFormat = format
        C.CompileMessages(config)
        local line = Rendered(whisper)
        assert(line ~= whisper and line:sub(-#whisper) == whisper, "the format " .. format .. " did not stamp")
        eq(Rendered(line), line, "a copied line got a second timestamp in the format " .. format)
        assert(Rendered("[Raid Warning] Bob: pull") ~= "[Raid Warning] Bob: pull",
            "the format " .. format .. " took a bracketed prefix for a stamp")
    end
    date = function() return "[Thu Jan  1 01:16:40 1970]" end
    config.timestampFormat = "[%c]"
    C.CompileMessages(config)
    eq(Rendered("[Thu Jan  1 01:16:40 1970] " .. whisper), "[Thu Jan  1 01:16:40 1970] " .. whisper,
        "a copied line stamped with macOS's %c got a second timestamp")
    date = stubDate
    config.timestampFormat = "[%H:%M]"
    nativeStamp = "%H:%M "
    C.CompileMessages(config)
end
-- Per line, settings were compiled: no global string, and the native
-- setting at most once per second.
config.shortenChannels, config.channelShortcuts = true, "General=Gen"
C.CompileMessages(config)
stringReads, cvarReads = 0, 0
for _ = 1, 20 do Rendered("|Hchannel:GUILD|h[Guild]|h Mapko: hi [2. General] and [Guild]") end
eq(stringReads, 0, "a line read Blizzard's channel labels")
assert(cvarReads <= 1, "a line read the native timestamp setting")
local shortened = Rendered("|Hchannel:GUILD|h[Guild]|h Mapko: hi")
assert(shortened:find("|Hchannel:GUILD|h[G]|h ", 1, true), "a group channel prefix was not shortened")
shortened = Rendered("|Hchannel:channel:2|h[2. General]|h |Hplayer:Mapko|h[Mapko]|h: hi")
assert(shortened:find("|Hchannel:channel:2|h[Gen]|h |Hplayer:Mapko|h[Mapko]|h: hi", 1, true),
    "a world channel shortcut was not applied")
shortened = Rendered("|Hchannel:channel:5|h[5. Newcomers]|h |Hplayer:Mapko|h[Mapko]|h: hi")
assert(shortened:find("|Hchannel:channel:5|h[5]|h", 1, true), "a world channel without a shortcut kept its name")
-- The client writes a zone channel with its zone, which changes as the player travels ([arg4] in ChatFrameOverrides,
-- "General - Ironforge" in ChatFrameUtil.lua); the field's own example names it without. A community is "Name - Stream".
do
    local example = catalogNS.SuiteCatalog.chat.rules.channelShortcuts.placeholder
    local function Prefix(label)
        return Rendered("|Hchannel:channel:2|h" .. label .. "|h |Hplayer:Bob|h[Bob]|h: Trade - City"):match("|h(%b[])|h")
    end
    for _, case in ipairs({ { example, "[2. Trade - City]", "[T]" }, { example, "[1. General - Elwynn Forest]", "[G]" },
        { example, "[1. General - Stormwind City]", "[G]" }, { example, "[3. LocalDefense - Elwynn Forest]", "[3]" },
        { example, "[4. LookingForGroup]", "[4]" }, { "Trade=Tr", "[2. Trade - City]", "[Tr]" }, { "", "[2. Trade - City]", "[2]" },
        { "Raiders=R; Raiders - Loot=L", "[5. Raiders - Loot]", "[L]" },
        { "Raiders=R; Raiders - Loot=L", "[6. Raiders - Talk - Two]", "[R]" } }) do
        config.channelShortcuts = case[1]
        C.CompileMessages(config)
        stringReads = 0
        for _ = 1, 2 do eq(Prefix(case[2]), case[3], "shortcuts '" .. case[1] .. "' for " .. case[2]) end
        eq(stringReads, 0, "a line read Blizzard's channel labels")
    end
    config.channelShortcuts = "General=Gen"
    C.CompileMessages(config)
end
-- Only the line's own prefix is shortened, never its text (ChatFrameOverrides:
-- [timestamp]|Hchannel:...|h[label]|h sender: text; the raid warning's label
-- has no link and stands before the sender's).
shortened = Rendered("|Hchannel:GUILD|h[Guild]|h |Hplayer:Mapko|h[Mapko]|h: meet at [Party], [Guild] or [2. General]")
assert(shortened:find("|Hchannel:GUILD|h[G]|h |Hplayer:Mapko|h[Mapko]|h: meet at [Party], [Guild] or [2. General]", 1, true),
    "shortening the guild prefix also rewrote the message text: " .. shortened)
shortened = Rendered("|Hchannel:channel:2|h[2. General]|h |Hplayer:Bob|h[Bob]|h: selling [1. General] stuff")
assert(shortened:find("|Hchannel:channel:2|h[Gen]|h |Hplayer:Bob|h[Bob]|h: selling [1. General] stuff", 1, true),
    "shortening a world channel prefix also rewrote the message text: " .. shortened)
shortened = Rendered("12:34 [Raid Warning] |Hplayer:Bob|h[Bob]|h: pull at [Raid Warning] and [Raid]")
eq(shortened, "[12:34] [RW] |Hplayer:Bob|h[Bob]|h: pull at [Raid Warning] and [Raid]",
    "the raid warning prefix was not shortened alone")
eq(Rendered("12:34 [Party] is no prefix here"), "[12:34] [Party] is no prefix here", "a line without links was shortened")
eq(Rendered("|Hplayer:Bob|h[Bob]|h: join |Hchannel:GUILD|h[Guild]|h"), "[12:34] |Hplayer:Bob|h[Bob]|h: join |Hchannel:GUILD|h[Guild]|h",
    "a channel link after the sender's was shortened")
config.allTimestamps, config.shortenChannels, nativeStamp = false, false, "none"
C.MessagesRefresh(M)

local a, b = Frame(1), Frame(3)
local nativeAdd = a.AddMessage
C.ApplyMessages(M, a)
C.ApplyMessages(M, b)
saved = assert(MSUFSuiteChatHistory, "the per-character history table was not created")
eq(a.AddMessage, nativeAdd, "native method retained")
for i = 1, 25 do a:AddMessage("line " .. i, 1, 1, 1) end
b:AddMessage("other tab")
eq(#a.lines, 25, "delivery intact")
C.ApplyMessages(M, a)
eq(#a.lines, 25, "empty-at-login history not replayed after later capture")
local history = saved.tabs["ChatFrame1:General"]
eq(history.count, 20, "bounded ring")
eq(saved.tabs["ChatFrame3:Other"].count, 1, "separate permanent tab")
-- The combat log takes no text tools and keeps no history; the voice
-- transcription window (its own event handler) gets every tool.
local combatLog = ChatFrame2
C.ApplyMessages(M, combatLog)
assert(not securePostHooks[combatLog], "the combat log got the message hook without the idle fade")
combatLog:AddMessage("Mapko hits https://example.org for 5")
eq(combatLog.transforms, nil, "a combat log line was transformed")
local voice = Frame(4)
voice.customEventHandler = function() return false end
C.ApplyMessages(M, voice)
voice:AddMessage("Mapko: see https://example.org/voice")
assert(voice.lines[1]:find("|Hmsufurl:https://example.org/voice|h", 1, true),
    "the voice transcription window lost its message tools")
assert(saved.tabs["ChatFrame4:Other"] and saved.tabs["ChatFrame4:Other"].count == 1,
    "the voice transcription window kept no history")
for key in pairs(saved.tabs) do
    assert(not key:find("ChatFrame2", 1, true), "history was kept for the combat log")
end
C.MessagesDisable()

-- A new session of the same character: lines replay behind the session's.
local restored = Frame(1)
C, M, handlers = LoadChat(saved)
C.MessagesRefresh(M)
restored:AddMessage("session start")
C.ApplyMessages(M, restored)
eq(#restored.lines, 21, "restored bounded history")
eq(restored.lines[1], "line 6", "oldest kept restored first")
eq(restored.lines[20], "line 25", "latest restored last")
eq(restored.lines[21], "session start", "saved lines must sit behind the session's own lines")
eq(history.count, 20, "replay does not save duplicates")
C.ApplyMessages(M, restored)
eq(#restored.lines, 21, "repeat refresh does not replay")
eq(#restored.securePostHooks, 1, "refresh installed a second post-hook")
-- Native transforms keep censorship/event metadata and access IDs intact.
local opaque = setmetatable({}, { __index = function() error("native private event arguments inspected") end })
local formatter = function() end
restored:AddMessage("Mapko https://example.org/test", .2, .3, .4, 7, 53, 54, "CHAT_MSG_WHISPER", opaque, formatter)
local latest = #restored.lines
assert(restored.lines[latest]:find("|Hmsufurl:https://example.org/test|h", 1, true), "native formatting lost URL")
local payload = restored.payloads[latest]
eq(payload[1], .2, "red"); eq(payload[2], .3, "green"); eq(payload[3], .4, "blue")
eq(payload[4], 7, "type ID"); eq(payload[5], 53, "access ID"); eq(payload[6], 54, "line ID")
eq(payload[7], "CHAT_MSG_WHISPER", "native event"); eq(payload[8], opaque, "private argument identity")
eq(payload[9], formatter, "censorship formatter identity")
local beforeResize = #restored.lines
config.historyLines = 40
C.ApplyMessages(M, restored)
eq(history.count, 20, "grow retains saved lines"); eq(history.limit, 40, "grown capacity")
restored:AddMessage("after grow")
eq(history.count, 21, "grown ring accepts new line")
config.historyLines = 20
C.ApplyMessages(M, restored)
eq(history.count, 20, "shrink retains newest lines"); eq(history.limit, 20, "shrunk capacity")
eq(#restored.lines, beforeResize + 1, "capacity change does not replay current-session lines")
-- Battle.net names only resolve in the session that received them.
restored:AddMessage("|HBNplayer:|Kq12|k:5:9:BN_WHISPER:|Kq12|k|h[|Kq12|k]|h: hi, |Kq13|k")
local kept = history.lines[(history.next - 2) % history.limit + 1].text
eq(kept, "[Battle.net friend]: hi, Battle.net friend", "a saved line kept a session-bound Battle.net name or link")
-- Restricted chat text is neither parsed nor saved; a history-only line
-- reads no unit or tab information and never transforms the buffer.
GetChatWindowInfo = function() error("per-message native tab read") end
local count = history.count
restored:AddMessage("secret")
eq(history.count, count, "restricted payload not saved")
config.linkURLs, config.colorMentionNames = false, false
C.CompileMessages(config)
local transforms = restored.transforms
restored:AddMessage("history only")
eq(restored.transforms, transforms, "history-only capture does not scan or transform the native buffer")
local temporary = Frame(5)
temporary.isTemporary = true; temporary.inUse = true
C.ApplyMessages(M, temporary)
temporary:AddMessage("temporary whisper")
eq(saved.tabs["ChatFrame5:Other"], nil, "temporary conversations excluded")
GetChatWindowInfo = function(id) return id == 1 and "General" or "Other" end
C.MessagesDisable()
local beforeDisabled = history.next
restored:AddMessage("disabled delivery")
eq(history.next, beforeDisabled, "disabled module does not record")
C.MessagesRefresh(M)
C.ApplyMessages(M, restored)
eq(#restored.securePostHooks, 1, "re-enable duplicated post-hook")
local afterEnable = #restored.lines
C.ApplyMessages(M, restored)
eq(#restored.lines, afterEnable, "re-enable replayed existing live history")

-- Idle fade: one timer per idle period, direct alpha that also works in
-- combat, wake on new lines and on Blizzard's mouse-over fade-in.
config.idleSeconds, config.idleAlpha = 5, 20
C.MessagesRefresh(M)
C.ApplyMessages(M, restored)
local tab = Frame(0, "ChatFrame1Tab")
tab.alpha = 0.8
_G.ChatFrame1Tab = tab
restored.editBox.alpha = 0.35
local visual = { frame = restored }
M.visuals[restored] = visual
for i = #timers, 1, -1 do timers[i] = nil end
C.ApplyInactivity(M, visual)
boxReport = function(kind, box) C.FadeInput(kind, box) end
-- Window.lua holds the tab regions; this fixture styles no tab.
C.TabFollowsFrame, C.KeepTabVisible = function() end, function() end
eq(#timers, 1, "arming the fade did not start one countdown")
for i = 1, 30 do now = i * 0.1; restored:AddMessage("busy " .. i) end
eq(#timers, 1, "every line started its own timer")
RunTimers(now + 5)
eq(restored.alpha, .2, "idle fade")
eq(tab.alpha, .2, "the tab did not fade with its window")
assert(math.abs(restored.editBox:GetEffectiveAlpha() - .2 * 0.35) < 1e-9, "the input line did not fade with its window")
combat = true
restored:AddMessage("party message in combat")
eq(restored.alpha, 1, "a line in combat did not wake the faded window")
eq(tab.alpha, 0.8, "waking did not give the tab its alpha back")
eq(restored.editBox.alpha, 0.35, "waking changed the input line's own alpha")
RunTimers(now + 5)
eq(restored.alpha, .2, "the fade did not run in combat")
-- Typing wakes the faded window and holds the fade, also in combat; the
-- countdown starts again once the input line loses the focus.
restored.editBox:SetFocus()
eq(restored.alpha, 1, "starting to type did not wake the faded window")
eq(tab.alpha, 0.8, "starting to type did not give the tab its alpha back")
RunTimers(now + 30)
eq(restored.alpha, 1, "the window faded while the player typed")
restored:AddMessage("a line while typing")
RunTimers(now + 30)
eq(restored.alpha, 1, "the window faded while the player typed after a new line")
restored.editBox:ClearFocus()
RunTimers(now + 4)
eq(restored.alpha, 1, "the window faded before its countdown after typing")
RunTimers(now + 1)
eq(restored.alpha, .2, "the countdown did not start again after typing")
restored:AddMessage("wake after typing")
eq(restored.alpha, 1, "a line did not wake the window after typing")
RunTimers(now + 5)
-- Blizzard's fade-in on mouse-over wakes the window and holds the fade.
C.HoverStarted(restored) -- Suite.ChatState: hasBeenFaded turned true
eq(restored.alpha, 1, "mouse-over did not wake the window")
eq(tab.alpha, .2, "waking on mouse-over fought Blizzard's own tab fade-in")
tab.alpha = 1 -- Blizzard's fade-in animation reached mouseOverAlpha
RunTimers(now + 30)
eq(restored.alpha, 1, "the window faded under the pointer")
tab.alpha = 0.8 -- Blizzard's fade-out animation reached noMouseAlpha
C.HoverEnded(restored) -- Suite.ChatState: hasBeenFaded cleared
RunTimers(now + 5)
eq(restored.alpha, .2, "the countdown did not start again after the pointer left")
-- Blizzard changes the input line's own alpha: the fade never touches it.
restored.editBox.alpha = 1
restored:AddMessage("wake")
eq(restored.editBox.alpha, 1, "waking overwrote Blizzard's own input alpha")
combat = false
RunTimers(now + 5)
config.idleSeconds = 0
C.ApplyInactivity(M, visual)
eq(restored.alpha, 1, "off restores after timer already finished")
eq(tab.alpha, 0.8, "off did not restore the tab")

-- The combat log's lines wake its idle fade, and do nothing else.
do
    config.idleSeconds = 5
    C.MessagesRefresh(M)
    local logVisual = { frame = combatLog }
    M.visuals[combatLog] = logVisual
    _G.ChatFrame2Tab = Frame(0, "ChatFrame2Tab")
    C.ApplyMessages(M, combatLog)
    C.ApplyInactivity(M, logVisual)
    assert(securePostHooks[combatLog], "the combat log's lines do not wake its idle fade")
    RunTimers(now + 5)
    eq(combatLog.alpha, .2, "the combat log did not fade")
    local count = #combatLog.lines
    combatLog:AddMessage("Mapko hits https://example.org for 5")
    eq(combatLog.alpha, 1, "a combat log line did not wake the faded combat log")
    eq(combatLog.transforms, nil, "a combat log line was transformed for the fade")
    eq(#combatLog.lines, count + 1, "a combat log line was not delivered")
    for key in pairs(saved.tabs) do
        assert(not key:find("ChatFrame2", 1, true), "the fade made the combat log keep history")
    end
    config.idleSeconds = 0
    C.ApplyInactivity(M, logVisual)
    M.visuals[combatLog] = nil
end

-- History-only and fade hot path: no allocation once the ring is full.
config.idleSeconds = 5
C.MessagesRefresh(M)
C.ApplyMessages(M, restored)
C.ApplyInactivity(M, visual)
local texts = {}
for i = 1, 200 do texts[i] = "steady " .. i end
for i = 1, 40 do restored:AddMessage(texts[i]) end
restored.lines, restored.payloads = {}, {}
local function Quiet(frame, text) frame.securePostHooks[1](frame, text, 1, 1, 1) end
collectgarbage("collect")
collectgarbage("stop")
local before = collectgarbage("count")
for i = 41, 200 do Quiet(restored, texts[i]) end
local grown = collectgarbage("count") - before
collectgarbage("restart")
assert(grown < 1, "the history and fade path allocated per line (" .. grown .. " KB)")

-- A full window wraps: Blizzard's CircularBuffer (CircularBuffer.lua)
-- behind ScrollingMessageFrame's AddMessage and TransformMessages
-- (ScrollingMessageFrame.lua). AddMessage pushes to the front, TransformIf
-- visits every stored entry in storage order. Only the newest entry may be
-- rewritten, and a formatted line costs the hook a fixed budget.
do
    local EMPTY = {}
    local function NativeWindow(id, maxLines)
        local buffer = { elements = {}, head = 0, max = maxLines }
        function buffer:CalculateElementIndex(index)
            local globalIndex = self.head - index + 1
            if globalIndex == 0 then return self.max end
            return (globalIndex - 1) % self.max + 1
        end
        local window = { id = id, historyBuffer = buffer, transforms = 0 }
        function window:GetName() return "ChatFrame" .. self.id end
        function window:GetID() return self.id end
        function window:GetMaxLines() return buffer.max end
        function window:GetNumMessages() return #buffer.elements end
        function window:BackFillMessage() error("an empty saved ring replayed lines") end
        function window:AddMessage(text, r, g, b, ...)
            buffer.head = buffer.head + 1
            local insert = buffer.head
            local count = select("#", ...)
            buffer.elements[insert] = { message = text, r = r, g = g, b = b,
                extraData = count > 0 and { n = count, ... } or nil }
            buffer.head = insert % buffer.max
            for _, callback in ipairs(self.securePostHooks or EMPTY) do callback(self, text, r, g, b, ...) end
        end
        function window:TransformMessages(predicate, transform)
            self.transforms = self.transforms + 1
            for i, entry in ipairs(buffer.elements) do
                local extra = entry.extraData or EMPTY
                if predicate(entry.message, entry.r, entry.g, entry.b, unpack(extra, 1, extra.n or 0)) then
                    local values = { transform(entry.message, entry.r, entry.g, entry.b, unpack(extra, 1, extra.n or 0)) }
                    buffer.elements[i] = { message = values[1], r = values[2], g = values[3], b = values[4] }
                end
            end
        end
        -- Display order: 1 is the newest line.
        function window:Line(index) return buffer.elements[buffer:CalculateElementIndex(index)].message end
        return window
    end
    config.allTimestamps, config.saveHistory, config.idleSeconds = true, false, 0
    C.MessagesRefresh(M)
    local window = NativeWindow(6, 128)
    window:AddMessage("hello", 1, 1, 1)
    C.ApplyMessages(M, window)
    for i = 1, 126 do window:AddMessage("line " .. i, 1, 1, 1) end
    window:AddMessage("hello", 1, 1, 1)
    eq(window:Line(1), "[12:34] hello", "the newest line was not stamped")
    eq(window:Line(128), "hello", "an older line with the same text was rewritten")
    eq(window:Line(2), "[12:34] line 126", "the line before the newest lost its stamp")
    for i = 127, 140 do window:AddMessage("line " .. i, 1, 1, 1) end
    eq(window:Line(1), "[12:34] line 140", "the newest line of a wrapped window was not stamped")
    for index = 1, 128 do
        assert(window:Line(index):find("[12:34] ", 1, true) == 1, "a line of the wrapped window was not stamped once")
    end
    -- Another hook that adds its own line first: the raw line is found anyway.
    local echoing = false
    table.insert(window.securePostHooks, 1, function(frame, text)
        if echoing or text ~= "ping" then return end
        echoing = true
        frame:AddMessage("pong", 1, 1, 1)
        echoing = false
    end)
    window:AddMessage("ping", 1, 1, 1)
    eq(window:Line(1), "[12:34] pong", "the other hook's line was not stamped")
    eq(window:Line(2), "[12:34] ping", "a line pushed past the front by another hook was not stamped")
    table.remove(window.securePostHooks, 1)
    -- Budget: Lua VM instructions of one stamped line in a full window,
    -- this window model included (GC and hooks aside, deterministic on Lua
    -- 5.1). Counting down to the newest storage slot reduced the current
    -- cost from 3575 to 3445 instructions. Allow roughly 2% headroom.
    local CHAT_LINE_BUDGET = 3510
    local count = 0
    local function Instructions(fn)
        count = 0
        debug.sethook(function() count = count + 1 end, "", 1)
        fn()
        debug.sethook()
        return count
    end
    local used = Instructions(function() window:AddMessage("budget line", 1, 1, 1) end)
    eq(window:Line(1), "[12:34] budget line", "the budget line was not stamped")
    print("chat stamped line in a full 128-line window: " .. used .. " instructions")
    assert(used <= CHAT_LINE_BUDGET, "a stamped line cost " .. used .. " instructions (budget " .. CHAT_LINE_BUDGET .. ")")
    config.allTimestamps, config.saveHistory, config.idleSeconds = false, true, 5
    C.MessagesRefresh(M)
end

C.ClearHistory()
eq(history.count, 0, "clear saved content")
restored:AddMessage("after clear")
eq(saved.tabs["ChatFrame1:General"].count, 1, "clear did not detach old ring")
-- Another character has its own saved variables: nothing replays and the
-- first character's table stays untouched.
local otherSaved
local otherChat, other = LoadChat(otherSaved)
otherChat.MessagesRefresh(other)
local otherFrame = Frame(1)
otherChat.ApplyMessages(other, otherFrame)
eq(#otherFrame.lines, 0, "another character replayed the previous character history")
otherFrame:AddMessage("character B")
eq(MSUFSuiteChatHistory.tabs["ChatFrame1:General"].count, 1, "another character saved under wrong identity")
eq(saved.tabs["ChatFrame1:General"].count, 1, "another character altered previous history")
-- The public delivery type reaches the unread observer even when the text
-- cannot be inspected. Neither the formatter nor history sees that text.
ChatTypeInfo = { GUILD = { id = 4, r = 0.2, g = 1, b = 0.2 } }
config.coloredUnreadTabs = true
otherChat.MessagesRefresh(other)
otherChat.ApplyMessages(other, otherFrame)
local deliveredFrame, deliveredType
otherChat.MessageUnread = function(frame, kind) deliveredFrame, deliveredType = frame, kind end
local otherCount = MSUFSuiteChatHistory.tabs["ChatFrame1:General"].count
otherFrame:AddMessage("secret", 1, 1, 1, 4)
eq(deliveredFrame, otherFrame, "unread observer lost the native destination")
eq(deliveredType, 4, "unread observer did not receive the fifth AddMessage argument")
eq(MSUFSuiteChatHistory.tabs["ChatFrame1:General"].count, otherCount, "unread capture saved restricted text")
otherChat.MessagesDisable()
deliveredFrame = nil
otherFrame:AddMessage("secret", 1, 1, 1, 4)
eq(deliveredFrame, nil, "disabled unread observer still processed delivery")
-- History is per character: the Chat TOC declares the table, and the
-- account-wide Suite database never holds chat lines.
local tocFile = assert(io.open(root .. "/MSUF_Suite_Chat/MSUF_Suite_Chat_Mainline.toc", "rb"))
local tocText = tocFile:read("*a")
tocFile:close()
assert(tocText:gsub("\r", ""):find("\n## SavedVariablesPerCharacter: MSUFSuiteChatHistory\n", 1, true),
    "the Chat TOC does not keep history per character")
eq(next(NS.RootDB), nil, "chat lines reached the account-wide Suite database")

-- Enhancements are opt-in; native chat keeps its links and exact source frame.
do
    wipe = function(target) for key in pairs(target) do target[key] = nil end end
    local senderFilter, lookups, itemLookups = nil, 0, 0
    local message, picked = "|cffffffff|Hitem:42:0|h[Item]|h|r", nil
    local guid = "Player-1-123"
    if strict then
        strict.Install()
        local public, finite, text = S.Public, S.Finite, S.PublicText
        S.Public = function(value) return not strict.IsSecret(value) and public(value) end
        S.PublicText = function(value) return not strict.IsSecret(value) and text(value) or nil end
        S.Finite = function(value) return not strict.IsSecret(value) and finite(value) end
    end
    local hidden = strict and strict.New("string") or "secret"
    ChatFrameUtil.AddSenderNameFilter = function(fn)
        assert(not senderFilter, "duplicate native sender filter")
        senderFilter = fn
    end
    ChatFrameUtil.RemoveSenderNameFilter = function(fn)
        eq(fn, senderFilter, "wrong native sender filter released")
        senderFilter = nil
    end
    RAID_CLASS_COLORS = { MAGE = {} }
    GetClassAtlas = function(class) return "classicon-" .. class end
    GetPlayerInfoByGUID = function(value)
        eq(value, guid, "only readable player GUIDs go to the class API")
        lookups = lookups + 1
        return "Mage", "MAGE"
    end
    C_Item = { GetItemIconByID = function(id)
        eq(id, 42, "lookup uses the item ID")
        itemLookups = itemLookups + 1
        return 123456
    end }
    local chat, module, handlers = LoadChat(nil)
    chat.ShowChatLine = function(text) picked = text end
    local window = Frame(1)
    function window:GetMessageInfo(index) return self.lines[index] end
    config.coloredUnreadTabs, config.saveHistory = false, false
    config.allTimestamps, config.copyOnTimestamp, config.showClassIcons, config.showItemIcons = true, true, true, true
    chat.MessagesRefresh(module)
    chat.ApplyMessages(module, window)
    local function Decorate(name, id)
        return senderFilter("CHAT_MSG_CHANNEL", name, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, id)
    end
    local stopWatch = strict and strict.Watch(root .. "/MSUF_Suite_Chat/Messages.lua", { strict = true })
    eq(Decorate("Mage", hidden), nil, "restricted GUID reached the filter")
    eq(Decorate(hidden, guid), nil, "restricted sender reached the filter")
    eq(Decorate("Mage", guid), "|A:classicon-MAGE:12:12|a Mage", "class icon markup")
    eq(Decorate("Mage", guid), "|A:classicon-MAGE:12:12|a Mage", "class icon reused")
    eq(lookups, 1, "repeated GUID looked up a second time")
    window:AddMessage(message, 1, 1, 1)
    local line = window.lines[1]
    assert(line:find("|T123456:0|t ", 1, true) and line:find("|Hitem:42:0|h[Item]|h", 1, true), "item icon or native link missing")
    local link = assert(line:match("^|H(msufline:[^|]+)|h%[12:34%]|h "), "clickable timestamp missing")
    eq(itemLookups, 1, "single item icon lookup")
    window:AddMessage(line, 1, 1, 1)
    eq(window.lines[2], line, "Blizzard's temporary-window copy received duplicated icons or timestamps")
    eq(itemLookups, 1, "existing item icon repeated the lookup")
    window:AddMessage(message, 1, 1, 1)
    eq(itemLookups, 1, "the same item link bypassed the icon cache")
    window:AddMessage("|Hitem:99999999999999999999|h[Invalid]|h", 1, 1, 1)
    eq(itemLookups, 1, "an invalid item link queried the native API")
    window:AddMessage(hidden, 1, 1, 1)
    if strict then assert(strict.IsSecret(window.lines[5]), "restricted text was decorated")
    else eq(window.lines[5], hidden, "restricted text was decorated") end
    handlers.msufline(hidden, nil, nil, { button = "LeftButton", frame = window })
    handlers.msufline(link, nil, nil, { button = hidden, frame = window })
    eq(picked, nil, "restricted click data opened a copy window")
    handlers.msufline(link, nil, nil, { button = "RightButton", frame = window })
    eq(picked, nil, "right click copied a message")
    handlers.msufline(link, nil, nil, { button = "LeftButton", frame = window })
    eq(picked, line, "timestamp lookup did not use the native source frame")
    config.timestampFormat, nativeStamp = "%H:%M", "%H:%M "
    chat.MessagesRefresh(module)
    window:AddMessage("12:34 hello", 1, 1, 1)
    line = window.lines[#window.lines]
    handlers.msufline(assert(line:match("^|H(msufline:[^|]+)|h12:34|h hello$"), "Blizzard's equal stamp was not clickable: " .. line),
        nil, nil, { button = "LeftButton", frame = window })
    eq(picked, line, "the replaced stamp did not copy its line")
    window:AddMessage(line, 1, 1, 1)
    eq(window.lines[#window.lines], line, "a copied clickable line got a second timestamp")
    config.timestampFormat, nativeStamp = "[%H:%M]", "none"
    chat.MessagesRefresh(module)
    chat.MessagesDisable()
    eq(senderFilter, nil, "disabled chat left its native sender filter registered")
    picked = nil
    handlers.msufline(link, nil, nil, { button = "LeftButton", frame = window })
    eq(picked, nil, "disabled chat still opened a timestamp copy window")
    if stopWatch then
        local violations = stopWatch()
        assert(#violations == 0, table.concat(violations, "\n"))
    end
end


-- Optional quiet progress: the native type ID controls only the idle wake.
-- Text, metadata, saved history, whispers and unread delivery remain intact.
do
    local ids = { LOOT = 28, MONEY = 30, COMBAT_XP_GAIN = 35, COMBAT_FACTION_CHANGE = 37, SKILL = 27 }
    ChatTypeInfo = { GUILD = { id = 4 }, WHISPER = { id = 7 }, BN_WHISPER = { id = 52 } }
    for name, id in pairs(ids) do ChatTypeInfo[name] = { id = id } end
    config.idleSeconds, config.idleAlpha, config.idleFadeDuration = 5, 20, 0
    config.idleIgnoreProgress, config.coloredUnreadTabs, config.saveHistory = false, true, true
    config.allTimestamps, config.copyOnTimestamp = false, false
    config.linkURLs, config.colorMentionNames, config.showClassIcons, config.showItemIcons = false, false, false, false
    config.historyConversations, config.highlightKeywords, config.shortenChannels = false, false, false
    local chat, module = LoadChat(nil)
    local window = Frame(1)
    local visual = { frame = window }
    module.visuals[window] = visual
    _G.ChatFrame1Tab = Frame(0, "ChatFrame1Tab")
    chat.TabFollowsFrame, chat.KeepTabVisible = function() end, function() end
    local unread = {}
    chat.MessageUnread = function(frame, id) unread[#unread + 1] = { frame, id } end
    chat.MessagesRefresh(module)
    chat.ApplyMessages(module, window)
    for index = #timers, 1, -1 do timers[index] = nil end
    chat.ApplyInactivity(module, visual)
    RunTimers(now + 5)
    eq(window.alpha, .2, "quiet progress fixture did not fade")
    window:AddMessage("loot with the option off", 1, 1, 1, ids.LOOT)
    eq(window.alpha, 1, "disabled quiet progress changed the default wake")
    config.idleIgnoreProgress = true
    chat.MessagesRefresh(module)
    RunTimers(now + 5)
    eq(window.alpha, .2)
    local saved = assert(MSUFSuiteChatHistory.tabs["ChatFrame1:General"])
    local kept = saved.count
    local args = setmetatable({}, { __index = function() error("private event metadata inspected") end })
    for name, id in pairs(ids) do
        local message = "native " .. name
        local delivered = #window.lines
        local queued = #timers
        window:AddMessage(message, .2, .3, .4, id, 123, 456, "CHAT_MSG_" .. name, args)
        eq(window.alpha, .2, name .. " woke the idle window")
        eq(#timers, queued, name .. " scheduled an extra timer")
        eq(#window.lines, delivered + 1, name .. " was discarded")
        eq(window.lines[#window.lines], message, name .. " text changed")
        local payload = window.payloads[#window.payloads]
        eq(payload[4], id, name .. " type changed")
        eq(payload[5], 123, name .. " access ID changed")
        eq(payload[6], 456, name .. " line ID changed")
        eq(payload[8], args, name .. " event args changed")
        kept = kept + 1
        eq(saved.count, kept, name .. " left saved history")
        eq(unread[#unread][1], window, name .. " changed unread destination")
        eq(unread[#unread][2], id, name .. " bypassed unread handling")
    end
    -- A quiet line also cannot extend an already running idle deadline.
    chat.ChatActivity(window)
    local deadline, queued = now + 5, #timers
    now = now + 2
    window:AddMessage("no deadline reset", 1, 1, 1, ids.MONEY)
    eq(#timers, queued, "quiet line added a timer to the active countdown")
    RunTimers(deadline)
    eq(window.alpha, .2, "quiet line postponed the existing idle deadline")
    for _, id in ipairs({ 7, 52, 1, 9999 }) do
        window:AddMessage("wake normal category", 1, 1, 1, id)
        eq(window.alpha, 1, "whisper/system/unknown category failed to wake chat")
        eq(unread[#unread][2], id, "whisper lost its unread alert")
        RunTimers(now + 5)
    end
    window:AddMessage("untyped addon line")
    eq(window.alpha, 1, "untyped addon line failed to wake chat")
    RunTimers(now + 5)
    local secretID = strict and strict.New("number") or "secret"
    window:AddMessage("restricted type", 1, 1, 1, secretID)
    eq(window.alpha, 1, "restricted type failed to wake conservatively")
    config.idleIgnoreProgress = false
    chat.MessagesRefresh(module)
    RunTimers(now + 5)
    window:AddMessage("loot after disabling", 1, 1, 1, ids.LOOT)
    eq(window.alpha, 1, "disabling quiet progress retained the ID filter")
    chat.MessagesDisable()
    chat.FadeDisable()
end

do
    local chat, module = LoadChat(nil)
    local locked = false
    NS.ChatLocked = function() return locked end
    UnitGUID = function() return "Player-1-1" end
    config.ownTradeskillsOnly = true
    chat.MessagesRefresh(module)
    local filter = assert(messageFilters.CHAT_MSG_TRADESKILLS, "Tradeskills filter was not installed")
    local function Filter(guid, index)
        local frame = { GetID = function() return index end }
        return filter(frame, "CHAT_MSG_TRADESKILLS", "Made something", "Sender",
            nil, nil, nil, nil, nil, nil, nil, nil, nil, guid)
    end
    eq(Filter("Player-1-2"), true, "another crafter's message remained visible")
    eq(Filter("Player-1-1"), nil, "the player's crafting was hidden")
    eq(Filter("secret"), nil, "restricted crafting was hidden")
    config.ownTradeskillsWindow = 2
    chat.MessagesRefresh(module)
    eq(Filter("Player-1-2", 1), nil, "the filter hid crafting in another chat window")
    eq(Filter("Player-1-2", 2), true, "the selected chat window did not filter crafting")
    locked = true
    eq(Filter("Player-1-2", 2), nil, "the filter acted during chat lockdown")
    config.ownTradeskillsOnly = false
    chat.MessagesRefresh(module)
    eq(messageFilters.CHAT_MSG_TRADESKILLS, nil, "disabling kept the crafting filter")
    chat.MessagesDisable()
end

-- A tab renamed away and back finds its own ring again, whose lines the window still shows.
do
    local priorInfo, title = GetChatWindowInfo, "A"
    GetChatWindowInfo = function() return title end
    config.saveHistory, config.allTimestamps = true, false
    local chat, module = LoadChat(nil)
    local window = Frame(4)
    local function Rename(name)
        title = name
        chat.MessagesRefresh(module)
        chat.ApplyMessages(module, window)
    end
    Rename("A")
    window:AddMessage("one")
    window:AddMessage("two")
    Rename("B")
    window:AddMessage("between")
    Rename("A")
    eq(table.concat(window.lines, ","), "one,two,between", "a tab renamed back repeated its lines")
    window:AddMessage("after")
    local tabs = MSUFSuiteChatHistory.tabs
    eq(tabs["ChatFrame4:A"].count, 3, "the renamed tab's own ring")
    eq(tabs["ChatFrame4:B"].count, 1, "the other title's ring")
    chat.MessagesDisable()
    GetChatWindowInfo = priorInfo
end

-- "Only roll results": Blizzard asks its filters in the order they were added, and the first one that rewrites a line
-- hands the rewritten text on. The roll filter must see the raw line, whichever option came first.
do
    local prior, ordered = ChatFrameUtil, {}
    ChatFrameUtil = {
        AddMessageEventFilter = function(event, filter)
            ordered[event] = ordered[event] or {}
            table.insert(ordered[event], filter)
        end,
        RemoveMessageEventFilter = function(event, filter)
            for index, known in ipairs(ordered[event]) do
                if known == filter then table.remove(ordered[event], index) return end
            end
            error("a filter was removed twice from " .. event)
        end,
    }
    LOOT_ROLL_NEED_SELF, LOOT_ROLL_YOU_WON = "You have selected Need for: %s", "You won: %s"
    IsInInstance = function() return true, "party" end
    config.saveHistory, config.allTimestamps, config.rollResults = false, false, false
    local chat, module = LoadChat(nil)
    assert(loadfile(root .. "/MSUF_Suite_Chat/Notices.lua"))("MSUF_Suite_Chat", { NS = NS, Suite = S, Chat = chat })
    local window = Frame(1)
    local function Loot(text)
        for _, filter in ipairs(ordered.CHAT_MSG_LOOT or {}) do
            local discard, changed = filter(window, "CHAT_MSG_LOOT", text)
            if discard then return end
            if discard == false and changed then text = changed end
        end
        return text
    end
    for _, step in ipairs({ { "both at login", true, true }, { "results only", true, false }, { "stamps second", true, true },
        { "stamps only", false, true }, { "results second", true, true } }) do
        config.rollResults, config.allTimestamps = step[2], step[3]
        chat.MessagesRefresh(module)
        chat.ApplyMessages(module, window)
        local stamp = step[3] and "[12:34] " or ""
        eq(Loot("You have selected Need for: [Gem]"), not step[2] and stamp .. "You have selected Need for: [Gem]" or nil, step[1])
        eq(Loot("You won: [Gem]"), stamp .. "You won: [Gem]", step[1] .. ", the result")
    end
    chat.MessagesDisable()
    eq(#ordered.CHAT_MSG_LOOT, 0, "a disabled chat kept a loot filter")
    config.rollResults, ChatFrameUtil = false, prior
end

-- Whispers in their own tab (whisperMode popout): Blizzard opens or recycles a window and fires the event into it
-- at once, a frame before Suite.ChatState reports it (FloatingChatFrame.lua). Real Controller, Floating and timers.
do
    local function noop() end
    local function Never() return false end
    config.saveHistory, config.historyWhispers, config.historyConversations, config.historyLines = true, true, true, 200
    config.allTimestamps, config.idleSeconds, config.coloredUnreadTabs, config.inputKeepLinksClear = true, 0, true, false
    ChatTypeInfo = { SYSTEM = { id = 1 }, WHISPER = { id = 7 }, WHISPER_INFORM = { id = 8 } }
    NS.InCombat = function() return combat end
    S.Queue, S.Install, context.Property, context.RestoreProperty = noop, noop, noop, noop
    local chat, module = LoadChat(nil)
    chat.ApplyWindow, chat.ReleaseWindow = noop, noop
    local private = { NS = NS, Suite = S, Chat = chat }
    for _, file in ipairs({ "Floating.lua", "Controller.lua" }) do
        assert(loadfile(root .. "/MSUF_Suite_Chat/" .. file))("MSUF_Suite_Chat", private)
    end
    for _, name in ipairs({ "SpamFilterRefresh", "BubblesRefresh", "NoteNativeWindowPosition", "ApplyClockSettings",
        "DockGeometry", "RefreshClocks", "UpdateWindowMoverBounds", "CheckWindowPosition" }) do chat[name] = noop end
    chat.SyncStoredFontSizes, chat.UpdateFloatingMoverBounds = Never, Never
    local function Window(id)
        local frame = Frame(id)
        function frame:GetMessageInfo(index)
            return self.lines[index], unpack(self.payloads[index], 1, self.payloads[index].n)
        end
        _G["ChatFrame" .. id] = frame
        return frame
    end
    local marked = 0
    chat.MessageUnread = function(frame, kind)
        if frame.isTemporary and kind == 7 then marked = marked + 1 end
    end
    local main = Window(1)
    DEFAULT_CHAT_FRAME, CHAT_FRAMES = main, { "ChatFrame1", "ChatFrame11" }
    local tab
    local function Text(id) return "|Hplayer:Ally:" .. id .. ":WHISPER:ALLY|h[Ally]|h whispers: line " .. id end
    local function Whisper(frame, id) frame:AddMessage(Text(id), 1, .5, 1, 7, 100, id, "CHAT_MSG_WHISPER") end
    local function Open(id)
        tab = tab or Window(11)
        tab.lines, tab.payloads, tab.inUse, tab.isTemporary = {}, {}, true, true
        Whisper(tab, id)
    end
    local function NextFrame()
        NS.ChatState.Report("windows")
        RunTimers(now)
    end
    local function Close()
        tab.inUse = false
        NextFrame()
    end
    local archived = 0
    local function Check(id, stamped, label)
        eq(tab.lines[#tab.lines], (stamped and "[12:34] " or "") .. Text(id), label .. ", the line")
        archived = archived + 1
        local ring = MSUFSuiteChatHistory.whispers
        eq(ring.count, archived, label .. ", archived lines")
        assert(ring.lines[archived].text:find(":" .. id .. ":WHISPER", 1, true), label .. " was archived out of order")
    end
    module:Enable()
    RunTimers(now)
    Open(101)
    NextFrame()
    Check(101, true, "the first whisper of a new window")
    eq(marked, 1, "the first whisper of a new tab should mark it once")
    Whisper(tab, 102)
    Check(102, true, "the next whisper")
    NextFrame()
    eq(tab.lines[1], "[12:34] " .. Text(101), "a later window report stamped the line again")
    Close()
    Open(103)
    NextFrame()
    Check(103, true, "the first whisper of a recycled window")
    Close()
    config.allTimestamps = false
    module:Refresh()
    RunTimers(now)
    Open(104)
    NextFrame()
    Check(104, false, "the first whisper with the archive alone")
    Close()
    Whisper(main, 105) -- popout_and_inline
    Open(105)
    NextFrame()
    Check(105, false, "a whisper shown in two windows")
    config.allTimestamps = true
    module:Refresh()
    RunTimers(now)
    Close()
    combat = true
    Open(106)
    NextFrame()
    Check(106, true, "the first whisper of a window opened in combat")
    Whisper(tab, 107)
    Check(107, true, "the next whisper in combat")
    combat = false
    chat.MessagesDisable()
end

print("chat messages PASS")
