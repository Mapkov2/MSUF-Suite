local _, P = ...
local S = P.Suite
local C = P.Chat
-- Compile line formatting when settings change. The AddMessage post-hook rewrites changed lines in place
-- with TransformMessages to retain access IDs, event arguments and censorship without redelivery.
-- Blizzard rebuilds its combat log and owns its timestamps. Only wake the idle fade there.
local NS = P.NS
local PublicText, Public = S.PublicText, S.Public
local HistoryRing, HistoryStore, HistoryReplay = C.HistoryRing, C.HistoryStore, C.HistoryReplay
local MessageActivity, RememberLine = C.MessageActivity, C.RememberLine
local Dispatch = S.Dispatch
local URL = "https?://[^%s|<>]+"
local NAME = "[%a\128-\255][%w\128-\255]*"
local ValidFormat = NS.ValidChatTimestampFormat
local DEFAULT_STAMP = "[%H:%M]"
local COPY_LINK = "msufline"
local URL_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
}
-- These branches feed arg1 straight to AddMessage on both clients.
local VERBATIM_EVENTS = { "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "CHAT_MSG_CURRENCY", "CHAT_MSG_SKILL" }
local CLASS_CACHE_LIMIT, ITEM_CACHE_LIMIT = 128, 256
local classTags, senderIcons, itemIcons = {}, {}, {}
local classFilter, classPack, senderIconCount, itemIconCount = false, false, 0, 0
local stampSession, stampSerial, stampLabel = nil, 0, ""
local stampLinkRegistered, urlFilter
-- Keyword highlight: at most MAX_KEYWORDS words of MAX_KEYWORD_BYTES each.
local MAX_KEYWORDS, MAX_KEYWORD_BYTES = 20, 64
local DEFAULT_HIGHLIGHT = "ffd100"
local PIPE = 124
-- Coalesce each channel's sound within SOUND_GAP seconds.
local SOUND_GAP = 1
local SOUND_GUID = 12
-- Match numeric fields, locale names, platform date formats, time zones and literal percent signs.
-- Unrecognized stamps keep the usual timestamp behavior.
local SPEC_PATTERNS = {
    a = "%a+", A = "%a+", b = "%a+", B = "%a+", p = "%a+",
    c = "[%w/ ]-%d+:%d+:%d+[%w ]-", x = "%d+[/%.%-]%d+[/%.%-]%d+", X = "%d+:%d+:%d+",
    z = ".-", Z = ".-", ["%"] = "%%",
}
-- Group chat prefixes, shortened in this order.
local CHANNELS = {
    "GUILD", "G", "PARTY", "P", "RAID", "R", "RAID_WARNING", "RW", "INSTANCE_CHAT", "I", "OFFICER", "O",
}
-- frame -> { live, ring, key, source, rendered, matches, transform }
local hooks = setmetatable({}, { __mode = "k" })
-- Short labels: linkLabels by the label of Blizzard's channel link (a world channel's from its first line
-- on), plainLabels (label, short, ...) for a label without one (the raid warning).
local members, shortcuts, linkLabels, plainLabels = {}, {}, {}, {}
-- Reused buffers of the formatting passes (the outer one splits around
-- native links, the inner one around URLs, the last one around keyword hits).
local runs, pieces, marks = {}, {}, {}
-- Compiled keywords: one case-folded pattern per word, and the color escape
-- a hit is wrapped in.
local keywords, keywordOpen = {}, "|cff" .. DEFAULT_HIGHLIGHT
-- chat event -> { kit, file, nextAt } of a channel that has a sound
local channelSounds = {}
local tools = {}
local formatGeneration = 0
local stampFormat, stampSecond, stampText = DEFAULT_STAMP, nil, ""
local stampPattern = "^%[%d+:%d+%] "
local nativeFormat, nativePrefix

------------------------------------------------------------------ keywords
-- An ASCII letter or digit. Bytes of other scripts are boundaries, so a
-- keyword also marks inside running Chinese or Korean text.
local function WordByte(byte)
    return byte and (byte >= 48 and byte <= 57 or byte >= 65 and byte <= 90 or byte >= 97 and byte <= 122)
end

-- A hit marks only as a whole word, and never right behind a "|": that byte
-- may open a color or line escape (|cffRRGGBB, |r, |n), which a keyword must
-- not cut. The same rule keeps the pass idempotent (PrintChatMessage formats
-- a line twice): a word we marked follows our own color escape, which ends in
-- a hex digit, so the second pass sees no word boundary and leaves it alone.
local function WholeWord(run, start, finish)
    local before = start > 1 and run:byte(start - 1) or nil
    return before ~= PIPE and not WordByte(before) and not WordByte(run:byte(finish + 1))
end

-- ASCII patterns avoid copying the line. The Latin and Cyrillic fold
-- preserves byte offsets, so the colored substring keeps its original case.
local function MarkWord(run, pattern, folded)
    local target = folded or run
    local start, finish = target:find(pattern, 1, folded ~= nil)
    if not start then return run end
    local count, index = 0, 1
    while start do
        if WholeWord(run, start, finish) then
            marks[count + 1] = run:sub(index, start - 1)
            marks[count + 2] = keywordOpen .. run:sub(start, finish) .. "|r"
            count, index = count + 2, finish + 1
        end
        start, finish = target:find(pattern, finish + 1, folded ~= nil)
    end
    if count == 0 then return run end
    marks[count + 1] = run:sub(index)
    return table.concat(marks, "", 1, count + 1)
end

local function Highlight(run)
    local folded
    for i = 1, #keywords do
        local word, marked = keywords[i]
        if type(word) == "table" then
            folded = folded or P.NS.InventoryRules.Fold(run)
            marked = MarkWord(run, word.literal, folded)
        else
            marked = MarkWord(run, word)
        end
        if marked ~= run then run, folded = marked, nil end
    end
    return run
end

------------------------------------------------------------------ formatting
local function ColorName(name)
    local hex = members[name]
    if hex then return "|cff" .. hex .. name .. "|r" end
end

local function ColorNames(run)
    if not tools.names then return run end
    return (run:gsub(NAME, ColorName))
end

local function MarkText(run)
    if tools.keywords then run = Highlight(run) end
    return ColorNames(run)
end

-- Marks and quotes behind an address belong to the sentence, a closing bracket only if the address did not open it.
local function LinkURL(url)
    local body, whole = url, nil
    repeat
        whole = body
        body = body:gsub("[.,!;:\"']+$", "")
        if body:find("[%)%]]$") and not (body:find("%b()$") or body:find("%b[]$")) then body = body:sub(1, -2) end
    until body == whole
    return "|Hmsufurl:" .. body .. "|h[" .. body .. "]|h" .. url:sub(#body + 1)
end

-- Plain text between native links: URLs become links, keywords and names get
-- colored outside the new links.
local function FormatRun(run, urlsOnly)
    if run == "" or not tools.links then return urlsOnly and run or MarkText(run) end
    local start, finish = run:find(URL)
    if not start then return urlsOnly and run or MarkText(run) end
    local count, index = 0, 1
    while start do
        local leading = run:sub(index, start - 1)
        pieces[count + 1] = urlsOnly and leading or MarkText(leading)
        pieces[count + 2] = LinkURL(run:sub(start, finish))
        count, index = count + 2, finish + 1
        start, finish = run:find(URL, index)
    end
    local trailing = run:sub(index)
    pieces[count + 1] = urlsOnly and trailing or MarkText(trailing)
    return table.concat(pieces, "", 1, count + 1)
end

local function ItemIcon(text, start)
    local digits = text:match("^|Hitem:(%d+)[:|]", start)
    if not digits or #digits > 10 or text:sub(start - 3, start - 1) == "|t " then return "" end
    local id = tonumber(digits)
    if id < 1 or id > 2147483647 then return "" end
    local tag = itemIcons[id]
    if tag then return tag end
    local icon = C_Item.GetItemIconByID(id)
    if not S.Finite(icon) or icon <= 0 then return "" end
    if itemIconCount == ITEM_CACHE_LIMIT then
        wipe(itemIcons)
        itemIconCount = 0
    end
    tag = "|T" .. icon .. ":0|t "
    itemIcons[id] = tag
    itemIconCount = itemIconCount + 1
    return tag
end

-- Never alters the payload of a native hyperlink, texture or atlas escape.
local function FormatPlainRuns(text, urlsOnly)
    local count, index, length = 0, 1, #text
    while index <= length do
        local start, finish = text:find("|H.-|h.-|h", index)
        local escape, escapeEnd = text:find("|[TA].-|[ta]", index)
        if escape and (not start or escape < start) then start, finish = escape, escapeEnd end
        if not start then
            count = count + 1
            runs[count] = FormatRun(text:sub(index), urlsOnly)
            break
        end
        runs[count + 1] = FormatRun(text:sub(index, start - 1), urlsOnly)
        local link = text:sub(start, finish)
        if not urlsOnly and tools.itemIcons and start ~= escape then link = ItemIcon(text, start) .. link end
        runs[count + 2] = link
        count, index = count + 2, finish + 1
    end
    return table.concat(runs, "", 1, count)
end

-- The public filter receives the body before Blizzard builds the rendered
-- line. Only ordinary chat types use this lane: notices may read the body
-- as a token. Return all remaining arguments so routing stays with Blizzard.
local function LinkMessageBody(_, event, text, ...)
    -- The Suite's spam rules match raw channel text, independent of filter order.
    if event == "CHAT_MSG_CHANNEL" and C.M.config.spamFilter then return end
    if not PublicText(text) or not text:find("http", 1, true) or text:find("[{}]") then return end
    local lineID = select(10, ...)
    if not S.Finite(lineID) or lineID <= 0 then return end
    local censored = C_ChatInfo.IsChatLineCensored(lineID)
    if not Public(censored) or censored ~= false then return end
    local linked = FormatPlainRuns(text, true)
    if linked ~= text then return false, linked, ... end
end

local function SetMessageFilters(events, filter, enabled)
    local set = enabled and ChatFrameUtil.AddMessageEventFilter or ChatFrameUtil.RemoveMessageEventFilter
    for _, event in ipairs(events) do set(event, filter) end
end

-- A world channel's "[2. Trade - City]" as its shortcut or "[2]". The list
-- names a zone channel without its zone; a community is "Name - Stream" in full.
local function ShortLabel(label)
    local number, name = label:match("^%[(%d+)%. (.+)%]$")
    local short = number and "[" .. (shortcuts[name] or shortcuts[name:gsub("%s%-%s.*", "")] or number) .. "]"
    linkLabels[label] = short
    return short
end

-- Prefix labels differ by client language. Only the line's own prefix
-- changes, never its text or the native sender link: Blizzard builds a
-- channel line as [timestamp]|Hchannel:...|h[label]|h sender: text
-- (ChatFrameOverrides.lua, live and forever), so the prefix is the label of
-- the line's first hyperlink when that is the channel link. A label without
-- a link (the raid warning) stands before the sender's link.
local function ShortChannels(text)
    local first = text:find("|H", 1, true)
    if not first then return text end
    local _, _, open, label, close = text:find("^|Hchannel:[^|]*|h()(%b[])()|h", first)
    if label then
        local short = linkLabels[label] or ShortLabel(label)
        if not short then return text end
        return text:sub(1, open - 1) .. short .. text:sub(close)
    end
    for i = 1, #plainLabels, 2 do
        local start, finish = text:find(plainLabels[i], 1, true)
        if start and finish < first then
            return text:sub(1, start - 1) .. plainLabels[i + 1] .. text:sub(finish + 1)
        end
    end
    return text
end

-- The anchored pattern of a line that starts with a Suite stamp in format.
local function StampPattern(format)
    local pattern, index = "^", 1
    while index <= #format do
        local char = format:sub(index, index)
        if char == "%" then
            pattern = pattern .. (SPEC_PATTERNS[format:sub(index + 1, index + 1)] or "%d+")
            index = index + 2
        else
            pattern = pattern .. (char:find("[%^%$%(%)%%%.%[%]%*%+%-%?]") and "%" .. char or char)
            index = index + 1
        end
    end
    return pattern .. " "
end

function C.RefreshNativeTimestamp()
    local setting = tools.stamps and PublicText(C_CVar.GetCVar("showTimestamps"))
    nativeFormat = setting and setting ~= "none" and ValidFormat(setting) and setting or nil
    stampSecond = nil
end

function C.ChatCVarChanged(_, _, name)
    name = PublicText(name)
    if name and name:lower() == "showtimestamps" then C.RefreshNativeTimestamp() end
    if not name or not C.HasWhisperMasks() then return end
    local whispers = C.MaskSetting(name)
    if whispers then C.ClosePrivateViews() end
    if whispers or name:lower() == "groupmessagemasking" then C.MasksChanged() end
end

-- Once per second at most: the Suite stamp and the prefix Blizzard writes
-- itself (ChatFrameUtil.GetTimestampFormat, TimeUtil.BetterDate) while its
-- showTimestamps setting is on. Its own stamp is replaced, not repeated.
local function RefreshStamps(now)
    stampSecond = now
    stampLabel = date(stampFormat, now)
    stampText = stampLabel .. " "
    nativePrefix = nativeFormat and TimeUtil.BetterDate(nativeFormat, now) or nil
end

-- A line that already starts with a Suite stamp keeps it: Blizzard copies
-- a window's rendered lines into a temporary whisper window through
-- AddMessage (FCF_OpenTemporaryWindow, live and forever), and a reused
-- window still has its message hook. Blizzard's own stamp can match our pattern too, and is still replaced.
-- at: when the line came, if that was earlier.
local function Stamp(text, at)
    local now = at or time()
    if now ~= stampSecond then RefreshStamps(now) end
    local _, own = text:find(stampPattern)
    local native = nativePrefix and #nativePrefix >= (own or 0) and text:find(nativePrefix, 1, true) == 1
    if not native and (own or stampLinkRegistered and text:find("|Hmsufline:", 1, true) == 1) then return text end
    if native then text = text:sub(#nativePrefix + 1) end
    if tools.copyStamp and stampSession and stampLabel ~= "" then
        stampSerial = stampSerial + 1
        return "|H" .. COPY_LINK .. ":" .. stampSession .. "-" .. stampSerial .. "|h" .. stampLabel .. "|h " .. text
    end
    return stampText .. text
end

local function Format(text, at)
    if tools.plain or tools.itemIcons and text:find("|Hitem:", 1, true) then text = FormatPlainRuns(text) end
    if tools.channels then text = ShortChannels(text) end
    if tools.stamps then text = Stamp(text, at) end
    return text
end
C.FormatLine = Format

-- These events have already been formatted by the client. Their body is the
-- final line, but SYSTEM has exact-text routing and must use the late path.
function C.FormatVerbatim(frame, _, text, ...)
    local record = hooks[frame]
    if not record or not record.live or record.wakeOnly or not PublicText(text) then return end
    local rendered = Format(text)
    if rendered ~= text and Format(rendered) == rendered then return false, rendered, ... end
end

local function RefreshMessageFilters(urls, verbatim)
    if urls ~= (urlFilter == true) then
        SetMessageFilters(URL_EVENTS, LinkMessageBody, urls)
        urlFilter = urls
    end
    if verbatim ~= (C.verbatimFilter == true) then
        SetMessageFilters(VERBATIM_EVENTS, C.FormatVerbatim, verbatim)
        C.verbatimFilter = verbatim
    end
end

local tradeskillFilter, tradeskillWindow
local function OwnTradeskills(frame, _, ...)
    if NS.ChatLocked() then return end
    if tradeskillWindow and tradeskillWindow ~= 0 then
        local id = frame and frame:GetID()
        if not S.Finite(id) or id ~= tradeskillWindow then return end
    end
    local sender = PublicText(select(12, ...))
    local player = sender and PublicText(UnitGUID("player"))
    if player and sender ~= player then return true end
end

local function RefreshTradeskillFilter(enabled)
    if enabled == (tradeskillFilter == true) then return end
    local set = enabled and ChatFrameUtil.AddMessageEventFilter or ChatFrameUtil.RemoveMessageEventFilter
    set("CHAT_MSG_TRADESKILLS", OwnTradeskills)
    tradeskillFilter = enabled
end

local function CompileChannels(config)
    for i = #plainLabels, 1, -1 do plainLabels[i] = nil end
    for label in pairs(linkLabels) do linkLabels[label] = nil end
    for name in pairs(shortcuts) do shortcuts[name] = nil end
    if not config.shortenChannels then return end
    for i = 1, #CHANNELS, 2 do
        local template = _G["CHAT_" .. CHANNELS[i] .. "_GET"]
        local bracket, short = template:match("(%[.-%])"), "[" .. CHANNELS[i + 1] .. "]"
        if bracket and template:find("|h" .. bracket .. "|h", 1, true) then
            linkLabels[bracket] = short
        elseif bracket then
            plainLabels[#plainLabels + 1] = bracket
            plainLabels[#plainLabels + 1] = short
        end
    end
    for pair in config.channelShortcuts:gmatch("[^;]+") do
        local name, short = pair:match("^%s*(.-)%s*=%s*(.-)%s*$")
        if name and short and #name > 0 and #short > 0 and #short <= 12 then shortcuts[name] = short end
    end
end

-- A word as a pattern: magic characters escaped, every letter matching both
-- cases (the lines are never lower-cased, so a miss allocates nothing).
local function FoldCase(letter)
    return "[" .. letter:lower() .. letter:upper() .. "]"
end

local function KeywordPattern(word)
    return (word:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%a", FoldCase))
end

local function AddKeyword(seen, word)
    word = word:match("^%s*(.-)%s*$")
    local key = P.NS.InventoryRules.Fold(word)
    if word == "" or #word > MAX_KEYWORD_BYTES or #keywords >= MAX_KEYWORDS or seen[key]
        or word:find("[%c|]") then
        return
    end
    seen[key] = true
    keywords[#keywords + 1] = word:find("[\128-\255]") and { literal = key } or KeywordPattern(word)
end

-- Cold path: the words of highlightWords, and the player's own name when
-- asked, as patterns, with the color escape their hits are wrapped in.
-- Returns whether any word is left to look for.
local function CompileKeywords(config)
    for i = #keywords, 1, -1 do keywords[i] = nil end
    if not config.highlightKeywords then return false end
    keywordOpen = "|cff" .. (config.highlightColor:match("^%x%x%x%x%x%x$") or DEFAULT_HIGHLIGHT)
    local seen = {}
    if config.highlightOwnName then AddKeyword(seen, PublicText(UnitName("player")) or "") end
    for word in config.highlightWords:gmatch("[^,;\r\n]+") do AddKeyword(seen, word) end
    return #keywords > 0
end

-- Blizzard's sender filter receives the original GUID alongside the decorated
-- name. Its callback only prepends an atlas and leaves the player link native.
local function DecorateSender(_, decoratedName, ...)
    local guid = select(SOUND_GUID, ...)
    if not PublicText(decoratedName) or not PublicText(guid) or guid:sub(1, 7) ~= "Player-" then return end
    local icon = senderIcons[guid]
    if not icon then
        local _, class = GetPlayerInfoByGUID(guid)
        icon = PublicText(class) and classTags[class]
        if not icon then return end
        if senderIconCount == CLASS_CACHE_LIMIT then
            wipe(senderIcons)
            senderIconCount = 0
        end
        senderIcons[guid] = icon
        senderIconCount = senderIconCount + 1
    end
    return icon .. decoratedName
end

local function RefreshClassIcons(enabled)
    enabled = enabled == true
    local pack = enabled and NS.HostBridge.ClassPack()
    if classFilter == enabled and classPack == pack then return end
    local wasEnabled = classFilter
    classFilter, classPack = enabled, pack
    wipe(senderIcons)
    senderIconCount = 0
    if enabled then
        for class in pairs(RAID_CLASS_COLORS) do
            classTags[class] = (NS.HostBridge.ClassTag(class, 12, pack) or "|A:" .. GetClassAtlas(class) .. ":12:12|a") .. " "
        end
        if not wasEnabled then ChatFrameUtil.AddSenderNameFilter(DecorateSender) end
    else
        ChatFrameUtil.RemoveSenderNameFilter(DecorateSender)
    end
end

-- Cold path: what every line needs, from the current settings.
function C.CompileMessages(config)
    formatGeneration = formatGeneration + 1
    tools.links, tools.names = config.linkURLs, config.colorMentionNames
    tools.channels, tools.stamps = config.shortenChannels, config.allTimestamps
    tools.keywords = CompileKeywords(config)
    tools.itemIcons = config.showItemIcons
    tools.plain = tools.links or tools.names or tools.keywords
    tools.format = tools.plain or tools.channels or tools.stamps or tools.itemIcons
    C.rebuiltLines = tools.format and C.HasWhisperMasks()
    tools.prepare = tools.format
    tools.history = config.saveHistory
    tools.conversations = tools.history and config.historyWhispers ~= false and config.historyConversations
    C.CompileHistory(config)
    HistoryStore = C.HistoryStore
    tools.fade = config.idleSeconds > 0
    C.CompileIdleWake(config)
    tools.unread = config.coloredUnreadTabs
    tools.any = tools.format or tools.history or tools.fade or tools.unread
    C.CompileUnread(config)
    CompileChannels(config)
    stampFormat = ValidFormat(config.timestampFormat) and config.timestampFormat or DEFAULT_STAMP
    if config.separateHeader and config.headerToolbar and not config.copyOnTimestamp and stampFormat == "%H:%M" then
        stampFormat = "|cff" .. config.tabInactiveColor .. stampFormat .. "|r"
    end
    stampPattern = StampPattern(stampFormat)
    tools.copyStamp = tools.stamps and config.copyOnTimestamp and not stampFormat:find("|", 1, true)
    C.RefreshNativeTimestamp()
end

------------------------------------------------------------------ message hook
-- TransformMessages is the only writer that keeps a window's buffer secure:
-- ScrollingMessageFrameSecureMixin runs it as an elevation barrier
-- (ScrollingMessageFrame.lua:795-824); an entry written from addon code
-- would taint every refresh that reads it. Its loop visits each stored
-- entry in storage order (CircularBuffer:TransformIf), and AddMessage pushes
-- the new line to the front, storage slot CalculateElementIndex(1). The
-- predicate counts the visits and accepts only that slot, while it still
-- holds the raw line: only the newest entry is rewritten, and every other
-- visit costs one comparison. Should another hook's line have taken the
-- slot, one more pass rewrites the entries that hold the raw text.
local function Transform(frame, record)
    record.done = false
    record.aim(frame.historyBuffer:CalculateElementIndex(1))
    frame:TransformMessages(record.newest, record.transform)
    if not record.done then frame:TransformMessages(record.matches, record.transform) end
    return true
end

-- 2026-10-25 raid trace: Suite prints paid a full history walk per line.
-- Prepare only our own delivery; the native method and all its hooks still
-- run. Only stable formatting may be shared with a hook's identical line.
-- Unstable custom formats retain the native transform path until refresh.
-- Restore the enclosing print after a nested print or a reported error.
function P.NS.PrintChatMessage(frame, text)
    local record = hooks[frame]
    if not (record and record.live and not record.wakeOnly and not record.source and tools.prepare) then
        frame:AddMessage(text)
        return
    end
    local public = PublicText(text)
    if not public then
        frame:AddMessage(text)
        return
    end
    local rendered = Format(public)
    if rendered == text then
        -- This identity result stays valid after a delivery error; a new
        -- formatter generation invalidates it. Nested prints restore it.
        local previous, generation = record.unchanged, record.unchangedGeneration
        record.unchanged, record.unchangedGeneration = public, formatGeneration
        frame:AddMessage(text)
        record.unchanged, record.unchangedGeneration = previous, generation
        return
    end
    if Format(rendered) ~= rendered then
        tools.prepare = false
        frame:AddMessage(text)
        return
    end
    local previous, generation, source = record.prepared, record.preparedGeneration, record.preparedSource
    record.prepared, record.preparedGeneration, record.preparedSource = rendered, formatGeneration, public
    Dispatch(frame.AddMessage, frame, rendered)
    record.prepared, record.preparedGeneration, record.preparedSource = previous, generation, source
end

local function MessageAdded(frame, text, r, g, b, chatTypeID)
    local record = hooks[frame]
    if not record.live or record.source then return end
    if record.wakeOnly then
        MessageActivity(frame, chatTypeID)
        return
    end
    if tools.unread then C.MessageUnread(frame, chatTypeID) end
    if tools.fade then MessageActivity(frame, chatTypeID) end
    local public = PublicText(text)
    if not public then return end
    local rendered = public
    -- A preceding hook may remove formatting, which needs the original text.
    local stale = public == record.prepared and record.preparedGeneration ~= formatGeneration
    if stale or tools.format and public ~= record.prepared
        and (public ~= record.unchanged or record.unchangedGeneration ~= formatGeneration) then
        local source = stale and record.preparedSource or public
        if tools.names and Public(chatTypeID) and chatTypeID
            and Public(ChatTypeInfo.SYSTEM.id) and chatTypeID == ChatTypeInfo.SYSTEM.id then
            source = C.ColorOnlineName(source)
        end
        rendered = Format(source)
        if rendered ~= public then
            record.source, record.rendered = public, rendered
            if Dispatch(Transform, frame, record) ~= true then rendered = public end
            record.source, record.rendered = nil, nil
        end
    end
    if record.ring then HistoryStore(record.ring, rendered, r, g, b, chatTypeID) end
    if tools.conversations then C.HistoryWhisper(rendered, chatTypeID) end
end

local function NewRecord()
    local record = {}
    -- Count down to the newest storage slot using one upvalue per visit.
    local remaining = 0
    record.aim = function(newest)
        remaining = newest
    end
    record.newest = function(text)
        remaining = remaining - 1
        if remaining ~= 0 then return false end
        return PublicText(text) == record.source
    end
    record.matches = function(text)
        return PublicText(text) == record.source
    end
    record.transform = function(_, r, g, b, ...)
        record.done = true
        RememberLine(record.rendered, select(5, ...))
        return record.rendered, r, g, b, ...
    end
    return record
end

-- Permanent tabs (not Blizzard's temporary whisper windows) save history.
local function HistoryKey(frame)
    local id = frame:GetID()
    if frame.isTemporary or not S.Finite(id) or id < 1 or id > Constants.ChatFrameConstants.MaxChatWindows then
        return
    end
    local name, title = PublicText(frame:GetName()), PublicText((GetChatWindowInfo(id)))
    return name and title and name .. ":" .. title or nil
end

-- A docked background tab is open even while visually hidden. Blizzard
-- recycles a temporary frame after clearing inUse in FCF_Close.
local function MessageWindowOpen(frame)
    local temporary = frame.isTemporary
    if not Public(temporary) then return false end
    if temporary then
        local inUse = frame.inUse
        return Public(inUse) and inUse == true
    end
    local id = frame:GetID()
    if not S.Finite(id) or id < 1 or id > Constants.ChatFrameConstants.MaxChatWindows then return false end
    local open = FCF_IsChatWindowIndexActive(id)
    return Public(open) and (open == true or open == 1)
end

function C.SuspendMessages(frame)
    C.DropPendingUnread(frame)
    local record = hooks[frame]
    if record then record.live, record.ring, record.docked = nil, nil, nil end
end

-- A temporary window is reported one frame after Blizzard opened it inside the whisper event (Suite.ChatState), so it
-- already holds its first lines: those are formatted and archived once here, as a delivered line would be. A recycled
-- window has its hook, but it slept since the window closed.
local CATCH_UP = 64
local function CatchUp(frame)
    if tools.format then C.FormatLateLines(frame, CATCH_UP) end
    if tools.conversations or tools.unread then C.HistoryCatchUp(frame, CATCH_UP, tools.unread) end
end

-- Lines Blizzard built again (History.lua) get their format back once: after docking, undocking or a masking change.
-- rebuilt: the caller knows that they were, whatever the dock looks like now.
function C.RestoreMessages(frame, rebuilt)
    local record, docked = hooks[frame], frame.isDocked and true or false
    if not (record and record.live and C.rebuiltLines) or record.wakeOnly
        or not rebuilt and record.docked == docked and record.masks == C.maskChanges then return end
    record.docked, record.masks = docked, C.maskChanges
    Dispatch(C.FormatLateLines, frame, 0)
end

-- The combat log (ChatFrame2) takes the hook only for the idle fade.
-- AddMessage keeps its hooksecurefunc post-hook: the wrapper reads as secure,
-- so the message handler's whisper tail (SetLastTellTarget, tellTimer) stays
-- secure; the hook writes only Suite state and the elevated TransformMessages.
function C.ApplyMessages(_, frame, catchUp)
    if NS.Safety.IsForbidden(frame) then return end
    local record = hooks[frame]
    local combatLog = frame == ChatFrame2
    if not (combatLog and tools.fade or not combatLog and tools.any) or not MessageWindowOpen(frame) then
        C.SuspendMessages(frame)
        return
    end
    if catchUp and not (record and record.live) then Dispatch(CatchUp, frame) end
    if not record then
        record = NewRecord()
        hooks[frame] = record
        -- Never replace the native AddMessage: post-hook its elevation barrier.
        hooksecurefunc(frame, "AddMessage", MessageAdded)
    end
    record.live, record.ring, record.wakeOnly = true, nil, combatLog
    if combatLog then return end
    C.RestoreMessages(frame)
    local key = tools.history and HistoryKey(frame)
    if not key then return end
    record.ring = HistoryRing(key)
    Dispatch(HistoryReplay, frame, record.ring)
end

function C.MessagesDisable()
    if C.noticesActive then C.ChatNotices(nil) end
    RefreshMessageFilters(false, false)
    RefreshTradeskillFilter(false)
    RefreshClassIcons(false)
    if itemIconCount > 0 then
        wipe(itemIcons)
        itemIconCount = 0
    end
    C.ClearGuildClasses()
    tools.copyStamp = false
    for _, record in pairs(hooks) do record.live, record.ring, record.docked = nil, nil, nil end
    for name in pairs(members) do members[name] = nil end
end

------------------------------------------------------------------ links and events
-- Clicked "msufurl" links come straight here: SetItemRef asks LinkUtil
-- first and stops once a handler answered, so neither the item tooltip nor
-- a shift-click insertion ever sees them. The handler cannot be removed;
-- links already in a window keep opening the copy box after Disable.
local function OpenURL(_, _, linkData)
    local url = PublicText(linkData.options)
    if url then C.ShowURL(url) end
end
LinkUtil.RegisterLinkHandler("msufurl", OpenURL)

function C.MessageRoster()
    formatGeneration = formatGeneration + 1
    for name in pairs(members) do members[name] = nil end
    if not tools.names then return end
    local raid = IsInRaid()
    local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    for i = 0, count do
        local unit = i == 0 and "player" or (raid and "raid" or "party") .. i
        local name = PublicText(UnitName(unit))
        local _, class = UnitClass(unit)
        local hex = name and C.ClassHex(class)
        if hex then members[name] = hex end
    end
end

------------------------------------------------------------------ channel sounds
-- A custom file wins over the sound kit, as the whisper sound always did.
local function PlayChannelSound(sound)
    if sound.file ~= "" then
        PlaySoundFile(sound.file, "Master")
    else
        PlaySound(sound.kit, "Master")
    end
end

-- The player's own line comes back as the same event, with the player's guid
-- among its arguments; it is no cue. A restricted guid cannot be compared, and
-- the line plays.
function C.ChannelSound(_, event, ...)
    if C.WhisperNotice and (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER") then C.WhisperNotice(event, ...) end
    local sound, now = channelSounds[event], GetTime()
    if not sound or now < sound.nextAt then return end
    local guid = select(SOUND_GUID, ...)
    if Public(guid) and guid == UnitGUID("player") then return end
    sound.nextAt = now + SOUND_GAP
    PlayChannelSound(sound)
end
function C.HasChannelSound(event) return channelSounds[event] ~= nil end

-- Cold path: only the channels with a sound listen (and keep their throttle, one for all events of a
-- channel, across a settings change); the others have no event registered.
local function RefreshSounds(self)
    local config, context = self.config, self.context
    for _, channel in ipairs(NS.ChatSoundChannels) do
        local kit, file = config[channel.kit], config[channel.file]
        for _, event in ipairs(channel.events) do
            if file ~= "" or kit > 0 then
                local sound = channelSounds[channel.events[1]] or { nextAt = 0 }
                sound.kit, sound.file = kit, file
                channelSounds[event] = sound
                C.ListenInCombat(context, event, C.ChannelSound)
            else
                channelSounds[event] = nil
                if config.whisperToast and (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER") then
                    C.ListenInCombat(context, event, C.ChannelSound)
                else
                    context:RemoveEvent(event)
                end
            end
        end
    end
end

-- SetItemRef supplies the exact source frame to LinkUtil on both clients.
-- Look up the line only when clicked, including a line replayed from history.
local function CopyTimestamp(link, _, _, context)
    if not tools.copyStamp or not PublicText(link) or not Public(context) or not context then return end
    if PublicText(context.button) ~= "LeftButton" then return end
    local frame = context.frame
    if not Public(frame) or not frame or not hooks[frame] or NS.Safety.IsForbidden(frame) then return end
    local count = frame:GetNumMessages()
    if not S.Finite(count) then return end
    local prefix = "|H" .. link .. "|h"
    for index = count, 1, -1 do
        local text = PublicText((frame:GetMessageInfo(index)))
        if text and text:find(prefix, 1, true) == 1 then
            C.ShowChatLine(text)
            return
        end
    end
end

function C.MessagesRefresh(self)
    local c, context = self.config, self.context
    C.CompileMessages(c)
    C.RefreshChatCVars()
    RefreshMessageFilters(tools.links == true, tools.format == true)
    tradeskillWindow = c.ownTradeskillsWindow
    RefreshTradeskillFilter(c.ownTradeskillsOnly == true)
    RefreshClassIcons(c.showClassIcons)
    if tools.copyStamp and not stampLinkRegistered then
        LinkUtil.RegisterLinkHandler(COPY_LINK, CopyTimestamp)
        stampSession = time() .. "-" .. math.floor(GetTime() * 1000)
        stampLinkRegistered = true
    end
    if tools.names then
        C.ListenInCombat(context, "GROUP_ROSTER_UPDATE", C.MessageRoster)
        C.ListenInCombat(context, "PLAYER_GUILD_UPDATE", C.ClearGuildClasses)
        C.WarmGuildRoster()
    else
        C.ClearGuildClasses()
        context:RemoveEvent("PLAYER_GUILD_UPDATE")
        context:RemoveEvent("GROUP_ROSTER_UPDATE")
    end
    C.MessageRoster()
    if C.noticesActive or c.rollResults or c.whisperToast then C.ChatNotices(c) end
    RefreshSounds(self)
end
