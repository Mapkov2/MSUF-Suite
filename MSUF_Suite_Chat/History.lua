local _, P = ...
local S = P.Suite
local C = P.Chat
-- Saved chat history (saveHistory), kept per character in the
-- SavedVariablesPerCharacter table MSUFSuiteChatHistory: one ring of the
-- newest lines for each permanent chat tab, keyed by window and tab title.
-- At most MAX_TABS rings stay; once more tabs need one, the ring used least
-- recently (a renamed or deleted tab) is dropped. A ring replays once per
-- session through BackFillMessage, so saved lines sit behind every line
-- this session added. Battle.net names (|K escapes) only resolve in the
-- session that received them: a saved line keeps such a link's text without
-- the link and shows a placeholder for the name.
-- The same file also keeps the lines typed into the chat input boxes
-- (saveInputHistory) and the scrollback limit of a window (maxLines).
local M = C.M
local NS = P.NS
local MAX_TABS = 16
local MAX_TEXT = 8192
local COPY_TIMESTAMP = "msufline"
local COPY_STAMP = "^|H" .. COPY_TIMESTAMP .. ":[^|]+|h(.-)|h"
local PublicText, Finite, IsSecret = S.PublicText, S.Finite, NS.IsSecret
local CATEGORY_TYPES = {
    historyWhispers = { WHISPER = true, SMART_WHISPER = true, WHISPER_INFORM = true, BN_WHISPER = true,
        BN_WHISPER_INFORM = true, BN_WHISPER_PLAYER_OFFLINE = true, AFK = true, DND = true },
    historyGroup = { PARTY = true, PARTY_LEADER = true, RAID = true, RAID_LEADER = true,
        RAID_WARNING = true, INSTANCE_CHAT = true, INSTANCE_CHAT_LEADER = true },
    historyGuild = { GUILD = true, OFFICER = true, GUILD_DISCORD = true, GUILD_ACHIEVEMENT = true,
        GUILD_ITEM_LOOTED = true, GUILD_MOTD = true },
    historyPublic = { CHANNEL = true, CHANNEL_JOIN = true, CHANNEL_LEAVE = true, CHANNEL_LIST = true,
        CHANNEL_NOTICE = true, CHANNEL_NOTICE_USER = true, SAY = true, YELL = true, EMOTE = true, TEXT_EMOTE = true },
}
local whisperTypes, allowedTypes, privateTypes = {}, {}, {}
local allowSystem, whisperRing
local RECENT_IDS = 2048
local seen, recent = {}, {}
C.whisperSequence = 0
-- gsub replacement text: a translated "%" must stay a percent sign.
local BATTLE_NET = S.Text("Battle.net friend"):gsub("%%", "%%%%")
local store

-- Saved variables arrive after the addon's files ran, so the table is opened
-- on first use (the module enables after its addon finished loading).
local function Store()
    if store then return store end
    local saved = _G.MSUFSuiteChatHistory
    if type(saved) ~= "table" or type(saved.tabs) ~= "table" or not Finite(saved.clock) then
        saved = { tabs = {}, clock = 0 }
        _G.MSUFSuiteChatHistory = saved
    end
    store = saved
    return saved
end

-- Native chat sizes are per character, independent of the current
-- profile. Preserve their original values across a UI reload.
local function ChatFontSizes()
    local saved = Store()
    if type(saved.fontSizes) ~= "table" then saved.fontSizes = {} end
    return saved.fontSizes
end

-- Blizzard's tab menu stores a window's text size per character
-- (FCF_SetChatWindowFontSize writes SetChatWindowSize, live and forever) and
-- sends no event. A Suite size is kept in that store too, so Blizzard shows
-- it after a reload. A stored size that leaves it outside
-- UPDATE_CHAT_WINDOWS (Blizzard loading or resetting its windows: adopt is
-- false) is the player's choice in that menu and becomes the Suite size.
-- Only the store's own C write runs here, never an FCF_ function.
-- A fresh context can have captured the previous session's Suite override.
-- Its initial size stays distinct from later Suite edits and native menu choices.
local heldSizes, reloadedSizes = {}, {}

-- Size 0 or a stopping module: each window's size goes back as the context
-- restores it (its saved original), the store with it.
function C.ReleaseStoredFontSizes(self)
    if NS.InCombat() then return end
    local saved = store or MSUFSuiteChatHistory
    saved = type(saved) == "table" and saved.fontSizes
    if type(saved) ~= "table" then return end
    for id = 1, Constants.ChatFrameConstants.MaxChatWindows do
        if heldSizes[id] or Finite(saved[id]) then
            local frame = C.ChatWindow(id)
            local _, size = frame:GetFont()
            local owned, _, original = self.context:UpdateTupleBefore(frame, "SetFont", 2, size)
            if Finite(saved[id]) and (not owned or original == reloadedSizes[id]) then
                -- The store holds 0 for a size never picked; Blizzard shows its default for it.
                original = saved[id] > 0 and saved[id] or CHAT_FRAME_DEFAULT_FONT_SIZE
                if owned then
                    self.context:UpdateTupleBefore(frame, "SetFont", 2, original, true)
                else
                    local path, _, flags = frame:GetFont()
                    frame:SetFont(path, original, flags)
                end
            end
            if Finite(original) then SetChatWindowSize(id, original) end
            heldSizes[id], saved[id], reloadedSizes[id] = nil, nil, nil
        end
    end
end

function C.SyncStoredFontSizes(self, adopt)
    local size = self.config.fontSize
    if NS.InCombat() then return false end
    if size <= 0 then
        C.ReleaseStoredFontSizes(self)
        return false
    end
    local saved = ChatFontSizes()
    for id = 1, Constants.ChatFrameConstants.MaxChatWindows do
        local _, stored = GetChatWindowInfo(id)
        if not heldSizes[id] and Finite(saved[id]) and Finite(stored) then reloadedSizes[id] = stored end
        if Finite(stored) and stored ~= size then
            if heldSizes[id] and stored ~= heldSizes[id] then
                saved[id], reloadedSizes[id] = stored, nil
                if adopt and heldSizes[id] == size then return S.Set("chat", "fontSize", stored) end
            elseif not Finite(saved[id]) then
                saved[id] = stored
            end
            SetChatWindowSize(id, size)
        end
        heldSizes[id] = size
    end
    return false
end

local function LineLimit()
    local config = M.active ~= false and M.config or S.Config("chat")
    local value = config.historyLines
    return Finite(value) and math.max(20, math.min(1000, math.floor(value))) or 200
end

-- A viewer can limit its scan without resizing the shared character archive.
-- The second result tells the writer whether it can reuse the ring as is.
local function ReadCount(ring, limit)
    local lines, count, nextIndex, size = ring.lines, ring.count, ring.next, ring.limit
    if size == limit and type(lines) == "table" and Finite(count) and count >= 0 and count <= limit
        and count % 1 == 0 and Finite(nextIndex) and nextIndex >= 1 and nextIndex <= limit
        and nextIndex % 1 == 0 then
        return count, true
    end
    if Finite(size) and size >= 1 and size <= 1000 and size % 1 == 0 and type(lines) == "table"
        and Finite(count) and Finite(nextIndex) and nextIndex % 1 == 0 then
        return math.min(limit, size, math.max(0, math.floor(count)))
    end
    return 0
end

-- Keep the newest lines when the configured size changed or the saved ring needs repair.
local function Fit(ring, limit)
    local count, fits = ReadCount(ring, limit)
    if fits then return end
    local lines, nextIndex, size = ring.lines, ring.next, ring.limit
    local rows, kept = {}, 0
    for offset = count, 1, -1 do
        local row = lines[(nextIndex - offset - 1) % size + 1]
        if type(row) == "table" and PublicText(row.text) then
            kept = kept + 1
            rows[kept] = row
        end
    end
    ring.lines, ring.count, ring.limit, ring.next = rows, kept, limit, kept % limit + 1
end

local function DropLeastRecent(tabs)
    while true do
        local count, oldestKey, oldest = 0, nil, nil
        for key, ring in pairs(tabs) do
            count = count + 1
            local used = type(ring) == "table" and Finite(ring.used) and ring.used or 0
            if not oldest or used < oldest then oldestKey, oldest = key, used end
        end
        if count <= MAX_TABS then return end
        tabs[oldestKey] = nil
    end
end

-- The ring of one tab, sized to the current setting. Cold path: Window.lua
-- resolves it when a window is styled; the message hook only writes to it.
function C.HistoryRing(key)
    local saved = Store()
    local ring = saved.tabs[key]
    local created = type(ring) ~= "table"
    if created then
        ring = { lines = {}, count = 0, next = 1, limit = LineLimit() }
        saved.tabs[key] = ring
    end
    saved.clock = saved.clock + 1
    ring.used = saved.clock
    if created then DropLeastRecent(saved.tabs) end
    Fit(ring, LineLimit())
    return ring
end

local function Category(name)
    if name:match("^CHANNEL%d+$") then return "historyPublic" end
    for key, types in pairs(CATEGORY_TYPES) do
        if types[name] then return key end
    end
    return "historySystem"
end

-- A link whose target holds a |K escape gives up the link, keeping its text.
local function Unlink(target, label)
    if target:find("|K", 1, true) then return label end
end

local function Keepable(text)
    if not text:find("|K", 1, true) then return text end
    text = text:gsub("|H(.-)|h(.-)|h", Unlink)
    return (text:gsub("|K.-|k", BATTLE_NET))
end

-- Per added line: one row write. Rows are reused once the ring is full.
local function StoreLine(ring, text, r, g, b, chatTypeID)
    if #text > MAX_TEXT then return end
    local index, lines = ring.next, ring.lines
    local row = lines[index]
    if type(row) ~= "table" then
        row = {}
        lines[index] = row
    end
    row.text = Keepable(text)
    -- Native links can be removed from a line before it is saved. Remember its category.
    row.private = not Finite(chatTypeID) or privateTypes[chatTypeID] == true
    row.r, row.g, row.b = Finite(r) and r or 1, Finite(g) and g or 1, Finite(b) and b or 1
    ring.next = index % ring.limit + 1
    if ring.count < ring.limit then ring.count = ring.count + 1 end
end

local function StoreFilteredLine(ring, text, r, g, b, chatTypeID)
    if IsSecret(chatTypeID) then return end
    local allowed = allowedTypes[chatTypeID]
    if allowed == false or allowed == nil and not allowSystem then return end
    return StoreLine(ring, text, r, g, b, chatTypeID)
end

C.HistoryStore = StoreLine

-- Backfills have no event formatter for Blizzard to re-mask later. Only mark our own
-- private rows, after the ten native chat arguments. Never inspect another row's text.
local privateFrames, replayMarker = {}, {}
local function IsPrivateReplay(_, _, _, _, _, _, _, _, _, _, marker)
    return not IsSecret(marker) and marker == replayMarker
end

function C.ClearPrivateReplays(maskedOnly)
    for frame in pairs(privateFrames) do
        if not maskedOnly or C.MaskWhispers(frame) then
            S.Dispatch(frame.RemoveMessagesByPredicate, frame, IsPrivateReplay)
            privateFrames[frame] = nil
        end
    end
end

-- Native message delivery passes ChatTypeInfo[type].id after Blizzard's
-- filtering. Compile the choices once; the default needs no ID inspection.
function C.CompileHistory(config)
    whisperRing = nil
    for id in pairs(whisperTypes) do whisperTypes[id] = nil end
    for id in pairs(allowedTypes) do allowedTypes[id] = nil end
    C.HistoryStore = StoreLine
    if not config.saveHistory then return C.ClearPrivateReplays() end
    for id in pairs(privateTypes) do privateTypes[id] = nil end
    for name in pairs(CATEGORY_TYPES.historyWhispers) do
        local info = ChatTypeInfo[name]
        if info and Finite(info.id) then privateTypes[info.id] = true end
    end
    allowSystem = config.historySystem ~= false
    local filterTypes = not allowSystem
    for key in pairs(CATEGORY_TYPES) do
        if config[key] == false then filterTypes = true end
    end
    local conversations = config.historyWhispers ~= false and config.historyConversations
    if filterTypes then
        C.HistoryStore = StoreFilteredLine
        for name, info in pairs(ChatTypeInfo) do
            if Finite(info.id) then allowedTypes[info.id] = config[Category(name)] ~= false end
        end
    end
    if not conversations then return end
    for _, name in ipairs({ "WHISPER", "WHISPER_INFORM" }) do
        local info = ChatTypeInfo[name]
        if info and Finite(info.id) then whisperTypes[info.id] = true end
    end
    local saved = Store()
    if type(saved.whispers) ~= "table" then saved.whispers = {} end
    whisperRing = saved.whispers
    Fit(whisperRing, LineLimit())
end

-- Retail and Forever use the same line ID when whisper delivery reaches
-- more than one frame or native pop-outs copy earlier lines into a new tab.
-- The native character hyperlink holds the peer in both directions; BNet
-- identity is session-bound and is never used as an archive key.
function C.HistoryWhisper(text, chatTypeID)
    if not whisperRing or not Finite(chatTypeID) or not whisperTypes[chatTypeID] or #text > MAX_TEXT then return end
    local peer, lineID = text:match("|Hplayer:([^:|%c]+):(%d+):")
    if not peer or #peer > 160 or lineID == "0" or seen[lineID] then return end
    local nextRecent = C.whisperSequence % RECENT_IDS + 1
    local old = recent[nextRecent]
    if old then seen[old] = nil end
    recent[nextRecent], seen[lineID] = lineID, true
    C.whisperSequence = C.whisperSequence + 1
    local index = whisperRing.next
    StoreLine(whisperRing, text)
    whisperRing.lines[index].peer = peer
end

-- The newest lines a whisper window received before its message hook ran, oldest first.
function C.HistoryCatchUp(frame, limit, unread)
    local count = frame:GetNumMessages()
    if not Finite(count) then return end
    for index = math.max(1, count - limit + 1), count do
        local text, _, _, _, chatTypeID = frame:GetMessageInfo(index)
        if unread and Finite(chatTypeID) and (chatTypeID == ChatTypeInfo.WHISPER.id
            or ChatTypeInfo.BN_WHISPER and chatTypeID == ChatTypeInfo.BN_WHISPER.id) then
            C.MessageUnread(frame, chatTypeID)
        end
        text = PublicText(text)
        if text then C.HistoryWhisper(text, chatTypeID) end
    end
end

------------------------------------------------------------------ lines Blizzard builds again
-- Retail writes the whisper and group lines of a window anew from their events when the window is docked or undocked
-- and when a masking setting changes, masked or not (ChatFrameUtil.RefreshMaskedChatFrame); a conversation moved into
-- its own window is copied and then docked. Such a line keeps its event arguments. They lead to the text the Suite
-- wrote for it and to the time it came, and an entry goes with its line.
local lineTexts, lineTimes = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
C.maskChanges = 0

-- C.rebuiltLines: the client can build lines again and the Suite formats them (C.CompileMessages).
function C.RememberLine(text, eventArgs)
    if not C.rebuiltLines or not S.Public(eventArgs) or type(eventArgs) ~= "table" then return end
    lineTexts[eventArgs], lineTimes[eventArgs] = text, lineTimes[eventArgs] or time()
end

local function KnownLine(eventArgs)
    if S.Public(eventArgs) and eventArgs then return lineTexts[eventArgs], lineTimes[eventArgs] end
end

-- One pass over a window's lines: the known ones that lost their text and up to `unknown` ones the message hook never
-- saw. A known line gets the stamp of its own time.
local unknownLines = 0
local function LateLine(text, ...)
    local written, at = KnownLine((select(8, ...)))
    if not written then unknownLines = unknownLines - 1 end
    local public = (written or unknownLines >= 0) and PublicText(text)
    if not public or public == written then return false end
    local rendered = C.FormatLine(public, at)
    return rendered ~= public and C.FormatLine(rendered, at) == rendered
end

local function LateFormat(text, ...)
    local _, at = KnownLine((select(8, ...)))
    text = C.FormatLine(text, at)
    C.RememberLine(text, select(8, ...))
    return text, ...
end

function C.FormatLateLines(frame, unknown)
    if unknown == 0 and not next(lineTexts) then return end
    unknownLines = unknown
    frame:TransformMessages(LateLine, LateFormat)
end

-- Blizzard's own handler of the setting may still run; the window pass comes on the next frame.
function C.MasksChanged()
    if not M.active then return end
    C.maskChanges = C.maskChanges + 1
    M.windowUpdates:Add("full")
end

-- Display only. The session account ID and the character reply target never change.
local MASK_SETTINGS = {
    streamermodechatunchanged = true, streamermodedockedchat = true,
    streamermode = true, streamernamemasking = true, realidnamemasking = true,
    battletagnamemasking = true, playerbattletagnamemasking = true, whispermessagemasking = true,
}
function C.MaskSetting(name)
    return PublicText(name) and MASK_SETTINGS[name:lower()]
end

function C.WhisperLabel(name, id)
    if not ChatFrameUtil.GetWhisperDisplayName then return name end
    if not Finite(id) or not name then return end
    return PublicText(ChatFrameUtil.GetWhisperDisplayName("BN_WHISPER", name, id))
end

function C.WhisperBody(kind, body, guid)
    if not ChatFrameUtil.GetMaskedMessageDisplayText then return body end
    -- Do not let the native Lua helper compare a restricted sender or player GUID.
    local sender = PublicText(guid)
    if sender and not PublicText(UnitGUID("player")) then sender = nil end
    return PublicText(ChatFrameUtil.GetMaskedMessageDisplayText(kind, body, sender)) or ""
end

function C.HasWhisperMasks()
    return ChatFrameUtil.GetMaskedMessageDisplayText and ChatFrameUtil.IsMaskingEnabled
end

-- Options can open saved chat without enabling Chat, whose context only routes events while active.
local viewListener, listening
function C.RefreshChatCVars()
    local config = M.active and M.config
    local private = M.historyOpen or M.copyOpen or config and (config.whisperToast or config.saveHistory)
    local wanted = config and (config.allTimestamps or C.rebuiltLines) or private and C.HasWhisperMasks()
    if not config and wanted then
        if listening then return end
        if not viewListener then
            viewListener = S.CreateFrame("Frame")
            viewListener:SetScript("OnEvent", C.ChatCVarChanged)
        end
        viewListener:RegisterEvent("CVAR_UPDATE")
        listening = true
        return
    end
    if listening then
        viewListener:UnregisterEvent("CVAR_UPDATE")
        listening = nil
    end
    if not config then return end
    if wanted then
        C.ListenInCombat(M.context, "CVAR_UPDATE", C.ChatCVarChanged)
    else
        M.context:RemoveEvent("CVAR_UPDATE")
    end
end

local function MaskWhispers(frame)
    local enabled = C.HasWhisperMasks()
    if not enabled then return false end
    -- The client decides which chat windows the streamer setting exempts.
    -- The browser and messenger never inherit an exemption.
    return enabled("whisperMessageMasking", frame) or enabled("realIDNameMasking", frame)
        or enabled("battleTagNameMasking", frame)
end
C.MaskWhispers = MaskWhispers

-- Older saved lines without a category can contain plain text whispers with no link.
local function ArchiveText(row, masked)
    local text = type(row) == "table" and PublicText(row.text)
    if not text or #text > MAX_TEXT then return end
    if masked and row.private ~= false then return end
    return text
end

-- Newest first, each saved line goes behind the lines already shown, as far
-- as the window has room (a full window takes no back-filled line). Once per ring: a tab
-- renamed back to an earlier title gets its ring again, with lines this session already shows.
local replayed = setmetatable({}, { __mode = "k" })
function C.HistoryReplay(frame, ring)
    if replayed[ring] then return end
    replayed[ring] = true
    local room = frame:GetMaxLines() - frame:GetNumMessages()
    local lines, size, newest = ring.lines, ring.limit, ring.next - 1
    local masked = MaskWhispers(frame)
    local keepStamp = LinkUtil.IsLinkHandlerRegistered(COPY_TIMESTAMP) == true
    for offset = 1, math.min(ring.count, room) do
        local row = lines[(newest - offset) % size + 1]
        local text = ArchiveText(row, masked)
        if text then
            -- A stamp saved before reload can have no handler in this session.
            -- Replay only its label so Blizzard never sees it as an item link.
            if not keepStamp then text = text:gsub(COPY_STAMP, "%1", 1) end
            local r = Finite(row.r) and row.r or 1
            local g, b = Finite(row.g) and row.g or 1, Finite(row.b) and row.b or 1
            if row.private ~= false and C.HasWhisperMasks() then
                frame:BackFillMessage(text, r, g, b, nil, nil, nil, nil, nil, nil, replayMarker)
                privateFrames[frame] = true
            else
                frame:BackFillMessage(text, r, g, b)
            end
        end
    end
end

-- Lines kept per window (maxLines). Choice 1 leaves Blizzard's limit alone;
-- a later choice owns it through the context, which hands it back on Disable.
-- Blizzard's SetMaxLines keeps the newest lines the buffer holds
-- (CircularBufferMixin:SetMaxNumElements), and Window.lua sets the limit
-- before a window's ring replays, so the replay finds the larger room. The
-- combat log keeps the limit Blizzard_CombatLog gives it.
function C.ApplyLineLimit(self, frame)
    if frame == ChatFrame2 then return end
    local lines = NS.ChatLineLimits[self.config.maxLines - 1]
    if lines then
        self.context:Property(frame, "GetMaxLines", "SetMaxLines", lines)
    else
        self.context:RestoreProperty(frame, "SetMaxLines")
    end
end

------------------------------------------------------------------ typed lines
-- The lines typed into the permanent chat input boxes, newest last, at most
-- INPUT_LINES for the character. Nothing is fed into or hooked on Blizzard's
-- own box history: AddHistoryLine from Suite code plants addon text in it,
-- and a method hook on the box runs inside ParseText and SendText. A line
-- is read when Enter goes down (Suite.ChatState's OnKeyDown, physical input
-- only) and Up/Down bring the saved lines back. The box text is then the
-- Suite's: recall stays off while chat is locked down (encounters, Mythic+,
-- PvP and forced restrictions refuse such a send) and never offers secure
-- commands (/cast, /target, /ping), which refuse addon text. Alt+Up/Down
-- stays Blizzard's own history. Plain Up/Down reach OnKeyDown only with the
-- box's alt-arrow mode off; the context hands the native mode back.
local INPUT_LINES, MAX_INPUT_BYTES = 50, 1280
-- Lines that run code or print values stay out of the file.
local KEPT_OUT = { script = true, run = true, dump = true }
-- Blizzard takes "/g " or "/w Bob " out of the box while the player types and
-- keeps it as the box's chat type and target attributes (ParseText). A line is
-- therefore saved as "/<chat type> <target><line break><text>", and both
-- attributes come back with it. TARGETS names the one a chat's target is in.
local TARGETS = { WHISPER = "tellTarget", BN_WHISPER = "tellTarget", CHANNEL = "channelTarget" }
local recall = setmetatable({}, { __mode = "k" })

local function InputLines()
    local saved = Store()
    if type(saved.input) ~= "table" then saved.input = {} end
    return saved.input
end

local function SecureCommand(command)
    local check = IsSecureCmd
    return not check or check("/" .. command) == true
end

local function JoinedChannel(name)
    for number = 1, Constants.ChatFrameConstants.MaxChatChannels do
        if GetChannelName(number) > 0 and C_ChatInfo.GetChannelShortcut(number) == name then return number end
    end
end

-- The text of a typed or saved line, with the chat type and target of a saved
-- one, or nil for a line that is not kept or offered. A slash command and the
-- lines of older versions have no chat; a channel the player left leads nowhere.
local function Typed(text)
    local line = PublicText(text)
    if not line or #line > MAX_INPUT_BYTES or not line:find("%S") then return end
    local kind, target, message = line:match("^/(%S+) ?([^\n]*)\n(.*)$")
    if kind == "CHANNEL" then target = JoinedChannel(target) end
    if kind and not target then return end
    line = message or line
    local command = line:match("^%s*/(%S+)")
    if command and (KEPT_OUT[command:lower()] or SecureCommand(command)) then return end
    return line, kind, target
end

-- The line as it is saved. One without a way back stays out, because its text
-- alone would reach another chat: a Battle.net friend's name only resolves in
-- this session, and a restricted name is not readable.
local function Addressed(box, text)
    if text:sub(1, 1) == "/" then return text end
    local kind, target = PublicText(box:GetAttribute("chatType"))
    if kind == "WHISPER" then
        target = PublicText(box:GetAttribute("tellTarget"))
    elseif kind == "CHANNEL" then
        -- By name: later the number can belong to another channel.
        local number = box:GetChannelTarget()
        target = Finite(number) and number > 0 and PublicText(C_ChatInfo.GetChannelShortcut(number))
    elseif kind and kind ~= "BN_WHISPER" then
        return "/" .. kind .. "\n" .. text
    end
    return target and "/" .. kind .. " " .. target .. "\n" .. text
end

local function RecallLocked()
    if NS.ChatLocked() or GetCVarBool("addonChatRestrictionsForced") then return true end
    local mythic = C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive
    return mythic ~= nil and mythic() == true
end

-- Blizzard's name list under the box takes Enter and the arrow keys itself.
local function ChoosingName(box)
    local autocomplete = AutoCompleteBox
    return autocomplete and autocomplete:IsShown() and autocomplete.parent == box
end

local function Record(box)
    if ChoosingName(box) then return end
    local line, lines = Typed(box:GetText()), InputLines()
    line = line and Addressed(box, line)
    if not line or #line > MAX_INPUT_BYTES or lines[#lines] == line then return end
    lines[#lines + 1] = line
    if #lines > INPUT_LINES then table.remove(lines, 1) end
end

-- Up walks back from the draft, Down forward to it again. A walk starts only
-- with a line to show: without one the text stays the player's own.
local function Recall(box, older)
    local lines, state = InputLines(), recall[box]
    if not (state or older) then return end
    local step = older and 1 or -1
    local index = (state and state.index or 0) + step
    while index > 0 and index <= #lines and not Typed(lines[#lines - index + 1]) do index = index + step end
    if index > #lines then return end
    if not state then
        local draft = box:GetText()
        local kind = box:GetAttribute("chatType")
        local target = S.Public(kind) and TARGETS[kind] and box:GetAttribute(TARGETS[kind])
        if not (S.Public(draft) and S.Public(kind) and S.Public(target)) then return end
        if type(draft) ~= "string" then draft = "" end
        -- SetText hands the draft back as addon text, which a secure command refuses.
        local command = draft:match("^%s*/(%S+)")
        if command and SecureCommand(command) then return end
        state = { index = 0, draft = draft, kind = kind, target = target }
        recall[box] = state
    end
    state.index = math.max(0, index)
    local text, kind, target = Typed(lines[#lines - index + 1])
    -- The draft and a line without a chat go where the draft did.
    if not kind then kind, target = state.kind, state.target end
    box:SetAttribute("chatType", kind)
    if TARGETS[kind] then box:SetAttribute(TARGETS[kind], target) end
    box:UpdateHeader()
    box:SetText(text or state.draft)
    if index <= 0 then recall[box] = nil end
end

-- Suite.ChatState key callback for the permanent boxes.
function C.HistoryKey(box, key)
    if not (M.active and M.config.saveInputHistory) then return end
    if key == "ENTER" or key == "NUMPADENTER" then
        recall[box] = nil
        Record(box)
    elseif (key == "UP" or key == "DOWN") and not (IsAltKeyDown() or ChoosingName(box) or RecallLocked()) then
        Recall(box, key == "UP")
    end
end

-- Suite.ChatState box callback: a released or hidden box starts a new walk.
function C.HistoryBox(kind, box)
    if kind == "release" or kind == "hide" then recall[box] = nil end
end

-- Cold path, per styled window (Window.lua).
function C.ApplyInputHistory(self, frame)
    local box = frame.editBox
    if not box or not P.NS.ChatState.IsPermanentBox(box) then return end
    if self.config.saveInputHistory then
        self.context:Property(box, "GetAltArrowKeyMode", "SetAltArrowKeyMode", false)
    else
        self.context:RestoreProperty(box, "SetAltArrowKeyMode")
        recall[box] = nil
    end
end

-- Empties this character's rings in place, so styled windows keep writing
-- to the rings they already hold.
function C.ClearHistory()
    local saved = Store()
    saved.input = nil
    if type(saved.whispers) == "table" then
        saved.whispers.lines, saved.whispers.count, saved.whispers.next = {}, 0, 1
    end
    local tabs = saved.tabs
    for key, ring in pairs(tabs) do
        if type(ring) == "table" then
            ring.lines, ring.count, ring.next = {}, 0, 1
        else
            tabs[key] = nil
        end
    end
end

-- The options page's "Clear saved chat history" button.
function M:ClearHistory()
    C.ClearHistory()
    C.HistoryCleared()
end

-- Explicitly requested snapshot; no search index or copy is maintained per message.
function C.HistorySnapshot()
    local rows, tabs = {}, {}
    for key, ring in pairs(Store().tabs) do
        if #tabs >= MAX_TABS then break end
        if PublicText(key) and type(ring) == "table" then tabs[#tabs + 1] = { key = key, ring = ring } end
    end
    table.sort(tabs, function(a, b) return a.key < b.key end)
    local stamp, masked = S.Text("Saved message"), MaskWhispers()
    for _, tab in ipairs(tabs) do
        local ring = tab.ring
        for offset = 1, ReadCount(ring, LineLimit()) do
            local row = ring.lines[(ring.next - offset - 1) % ring.limit + 1]
            local saved = ArchiveText(row, masked)
            if saved then
                local text = C.PlainChatMessage(saved)
                rows[#rows + 1] = { key = tab.key .. ":" .. offset, label = text, text = text,
                    detail = tab.key .. " - " .. stamp .. "\n" .. text, search = tab.key .. " " .. text }
            end
        end
    end
    return rows
end


-- Build conversation groups when their tab opens. The transcript never
-- enters a Blizzard buffer; the normal tab history replays independently.
function C.WhisperSnapshot()
    local ring = Store().whispers
    local contacts = {}
    if MaskWhispers() or type(ring) ~= "table" then return contacts end
    local peers = {}
    for offset = 1, ReadCount(ring, LineLimit()) do
        local row = ring.lines[(ring.next - offset - 1) % ring.limit + 1]
        if type(row) == "table" and PublicText(row.text) and #row.text <= MAX_TEXT and PublicText(row.peer) then
            local contact = peers[row.peer]
            if not contact then
                contact = { peer = row.peer, lines = {} }
                peers[row.peer] = contact
                contacts[#contacts + 1] = contact
            end
            local lines = contact.lines
            lines[#lines + 1] = C.PlainChatMessage(row.text)
        end
    end
    return contacts
end

-- One archived conversation for the whisper messenger (Messenger*.lua),
-- oldest first: the newest `limit` lines whose peer passes matches, each
-- with its visible text. Only this session's IDs can match live deliveries.
function C.WhisperLines(matches, limit)
    local ring, rows = Store().whispers, {}
    if MaskWhispers() or type(ring) ~= "table" or not Finite(limit) or limit < 1 then return rows end
    local nextOrder = C.whisperSequence + 1
    for offset = 1, ReadCount(ring, LineLimit()) do
        if #rows >= limit then break end
        local row = ring.lines[(ring.next - offset - 1) % ring.limit + 1]
        if type(row) == "table" and PublicText(row.text) and #row.text <= MAX_TEXT and PublicText(row.peer)
            and matches(row.peer) then
            -- The ring holds the newest writes, even after a resize or wrap.
            local order = nextOrder - offset
            local id = order > 0 and row.text:match("|Hplayer:[^:|%c]+:(%d+):") or nil
            rows[#rows + 1] = { text = C.PlainChatMessage(row.text), id = id, order = order }
        end
    end
    local count = #rows
    for index = 1, math.floor(count / 2) do
        rows[index], rows[count - index + 1] = rows[count - index + 1], rows[index]
    end
    return rows
end
