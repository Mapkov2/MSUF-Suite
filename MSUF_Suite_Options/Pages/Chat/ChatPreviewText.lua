local _, P = ...
-- The Chat preview's sample lines and live texts, as the game draws them
-- (pattern v2 item 7, true preview). A preview-only replica of the line
-- tools of MSUF_Suite_Chat/Messages.lua: nothing here calls the runtime's
-- message hooks or touches a live chat frame. Three lines, oldest first:
--   a system line (a friend comes online, in the SYSTEM chat color),
--   a guild line (a URL and an item link: clickable URL, item icon),
--   a party line (a group name or a keyword in the text: name colors,
--   keyword highlight),
-- each with the timestamp the game would write (the Suite's "Timestamp every
-- public displayed message" format, else Blizzard's own showTimestamps), a
-- class icon before the sender (Show class icons) and the short channel
-- prefix (Abbreviate channel prefixes). Also the header clock's text
-- (HeaderClock.lua C.ClockText) and the unread tab marker (Unread.lua).
local Text, ID = {}, "chat"
P.ChatPreviewText = Text
local Tr = P.Tr
local DATE_SPEC = "%%[aAbBcdHIjmMpSUwWxXyYzZ%%]"
local DEFAULT_STAMP, DEFAULT_HIGHLIGHT = "[%H:%M]", "ffd100"
local ITEM_ID, ITEM_ICON = 6948, "Interface\\Icons\\INV_Misc_Rune_01"
local URL = "https://www.example.com/msuf"
-- Chat type colors when the client has no ChatTypeInfo (Blizzard's defaults).
local FALLBACK = { SYSTEM = { 1, 1, 0 }, GUILD = { .25, 1, .25 }, PARTY = { .667, .667, 1 }, WHISPER = { 1, .5, 1 } }
-- Sample senders and their classes (fixed: the preview shows no real player).
local SENDERS = { guild = { "Mapko", "MAGE" }, party = { "Kaelith", "PRIEST" }, mention = { "Lyria", "HUNTER" },
    trade = { "Corvin", "WARLOCK" }, reply = { "Kazzara", "DRUID" }, whisper = { "Thrynn", "HUNTER" } }
-- Group prefixes as Messages.lua's CHANNELS shortens them.
local CHANNELS = { GUILD = { "CHAT_GUILD_GET", "[Guild]", "[G]" }, PARTY = { "CHAT_PARTY_GET", "[Party]", "[P]" } }

local function Plain(value)
    if type(value) ~= "string" or P.Suite.IsSecret(value) then return nil end
    return value
end

local function Hex(r, g, b)
    return ("%02x%02x%02x"):format(math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5))
end

-- The color a chat type's lines are drawn in now (the Skin may have changed it).
local function TypeHex(chatType)
    local info = ChatTypeInfo[chatType]
    local Finite = P.Suite.Finite
    if info and Finite(info.r) and Finite(info.g) and Finite(info.b) then return Hex(info.r, info.g, info.b) end
    local color = FALLBACK[chatType]
    return Hex(color[1], color[2], color[3])
end

local function ClassHex(class)
    local color, Finite = RAID_CLASS_COLORS[class], P.Suite.Finite
    if color and Finite(color.r) and Finite(color.g) and Finite(color.b) then return Hex(color.r, color.g, color.b) end
    return "c8c8c8"
end

local function Paint(hex, text) return "|cff" .. hex .. text .. "|r" end
-- A piece with its own color inside a line of `base` color (no color stack needed).
local function Inner(base, piece) return "|r" .. piece .. "|cff" .. base end

local function ValidFormat(format)
    return type(format) == "string" and #format <= 64 and not format:gsub(DATE_SPEC, ""):find("%", 1, true)
end

-- What starts a line: the Suite stamp replaces Blizzard's own one.
function Text.Stamp(c)
    if c.allTimestamps then
        return date(ValidFormat(c.timestampFormat) and c.timestampFormat or DEFAULT_STAMP) .. " "
    end
    if c.hideNativeTimestamps then return "" end
    local cvar = c.previewTimestamp or Plain(C_CVar.GetCVar("showTimestamps"))
    if not cvar or cvar == "none" or cvar == "0" or cvar == "1" or not ValidFormat(cvar) then return "" end
    return Plain(TimeUtil.BetterDate(cvar, time())) or date(cvar)
end

local function Prefix(c, chatType)
    local entry = CHANNELS[chatType]
    local template = Plain(_G[entry[1]])
    local label = template and template:match("(%[.-%])") or entry[2]
    return c.shortenChannels and entry[3] or label
end

-- The world channel's label, shortened as Messages.lua's ShortLabel does.
local function TradeLabel(c)
    local label = Tr("[4. Trade]")
    local short, channel = label:match("^%[(%d+)%. (.+)%]$")
    if not c.shortenChannels or not short then return label end
    for pair in c.channelShortcuts:gmatch("[^;]+") do
        local name, shortcut = pair:match("^%s*(.-)%s*=%s*(.-)%s*$")
        if name == channel and #shortcut > 0 and #shortcut <= 12 then short = shortcut end
    end
    return "[" .. short .. "]"
end

local function ClassIcon(c, class)
    if not c.showClassIcons then return "" end
    local bridge = P.Suite.HostBridge
    local tag = bridge.ClassTag(class, 12, bridge.ClassPack())
    if tag then return tag .. " " end
    local atlas = Plain(GetClassAtlas(class))
    return atlas and "|A:" .. atlas .. ":12:12|a " or ""
end

local function Sender(c, who)
    local entry = SENDERS[who]
    return ClassIcon(c, entry[2]) .. Paint(ClassHex(entry[2]), "[" .. entry[1] .. "]")
end

local function ItemLink(c)
    local name = Plain(C_Item.GetItemNameByID(ITEM_ID)) or Tr("Hearthstone")
    local link = Paint("ffffff", "[" .. name .. "]")
    return c.showItemIcons and "|T" .. ITEM_ICON .. ":0|t " .. link or link
end

-- The word the party line mentions: a keyword (highlight color; a stand-in
-- word while the list is empty, so the color shows), else a group member's
-- name (class color while "Class colors for group names" is on).
local function Mention(c, base)
    if c.highlightKeywords then
        local word = Plain(c.highlightWords) and c.highlightWords:match("[^,;\r\n]+")
        word = word and word:match("^%s*(.-)%s*$")
        if (not word or word == "") and c.highlightOwnName then word = Plain(UnitName("player")) end
        if not word or word == "" then word = Tr("keyword") end
        if not word:find("[%c|]") then
            local hex = Plain(c.highlightColor) and c.highlightColor:match("^%x%x%x%x%x%x$") or DEFAULT_HIGHLIGHT
            return Inner(base, Paint(hex, word))
        end
    end
    local entry = SENDERS.mention
    return c.colorMentionNames and Inner(base, Paint(ClassHex(entry[2]), entry[1])) or entry[1]
end

-- The sample lines (oldest first), joined by "\n" for the runtime painter.
function Text.Lines(c)
    local stamp = Text.Stamp(c)
    local muted = c.allTimestamps and c.separateHeader and c.headerToolbar and not c.copyOnTimestamp
        and c.timestampFormat == "%H:%M" and Paint(c.tabInactiveColor, stamp)
    local system, guild, party, tell = TypeHex("SYSTEM"), TypeHex("GUILD"), TypeHex("PARTY"), TypeHex("WHISPER")
    -- What starts a line of `base` color: its time, then the channel.
    local function Start(base, label) return (muted and Inner(base, muted) or stamp) .. (label and label .. " " or "") end
    local online = Plain(ERR_FRIEND_ONLINE_SS)
    local name = SENDERS.mention[1]
    local label = c.colorMentionNames and Inner(system, Paint(ClassHex(SENDERS.mention[2]), name)) or name
    online = online and online:format(name, label) or Tr("%s has come online."):format("[" .. label .. "]")
    local url = c.linkURLs and "|Hmsufurl:" .. URL .. "|h[" .. URL .. "]|h" or URL
    local guildBody = Paint(guild, Tr("Guide is up at %s, bring %s."):format(url, Inner(guild, ItemLink(c))))
    local partyBody = Paint(party, Tr("Ready when you are, %s."):format(Mention(c, party)))
    local lines = {
        Paint(system, Start(system) .. online),
        Paint(guild, Start(guild, Prefix(c, "GUILD"))) .. Sender(c, "guild") .. Paint(guild, ": ") .. guildBody,
        Paint(party, Start(party, Prefix(c, "PARTY"))) .. Sender(c, "party") .. Paint(party, ": ") .. partyBody,
    }
    local trade = Paint("ff9999", Start("ff9999", TradeLabel(c))) .. Sender(c, "trade")
        .. Paint("ff9999", ": " .. Tr("LF 2 for Karazhan, whisper me"))
    local whisper = Paint(tell, Start(tell) .. Tr("%s whispers: Do you have a spare flask?"):format(Inner(tell, Sender(c, "whisper"))))
    local group = Paint(guild, Start(guild, Prefix(c, "GUILD"))) .. Sender(c, "reply") .. Paint(guild, ": " .. Tr("gz %s!"):format("Mapko"))
    local history = { trade, group, lines[3], whisper, group, trade, lines[3], whisper, group }
    for _, line in ipairs(lines) do history[#history + 1] = line end
    return table.concat(history, "\n")
end

------------------------------------------------------------------ clock and unread tab
-- The header clock now (C.ClockText): realm time unless "Use local time".
function Text.Clock(c)
    local hour, minute
    if not c.headerClockLocalTime then hour, minute = GetGameTime() end
    if not P.Suite.Finite(hour) or not P.Suite.Finite(minute) then
        hour, minute = tonumber(date("%H")), tonumber(date("%M"))
    end
    if c.headerClock24Hour then return ("%02d:%02d"):format(hour, minute) end
    local format = Plain(hour < 12 and TIME_TWELVEHOURAM or TIME_TWELVEHOURPM)
        or (hour < 12 and "%d:%02d AM" or "%d:%02d PM")
    return format:format(hour % 12 == 0 and 12 or hour % 12, minute)
end

-- The unread marker of the first tab that is not selected (Unread.lua's
-- line: 2 px under the tab's top edge, inset 5 px), in the party color.
function Text.Unread(parts, c)
    local target
    parts.unreadMarks = parts.unreadMarks or {}
    for index, tab in ipairs(parts.tabs) do
        local native = parts.nativeTabs and parts.nativeTabs[index]
        local selected = native and native.selected or not native and index == 1
        if tab:IsShown() and not selected and not target then target = tab end
        if parts.unreadMarks[tab] then parts.unreadMarks[tab]:Hide() end
    end
    if not (c.coloredUnreadTabs and target) then return nil end
    local line = parts.unreadMarks[target]
    if not line then
        line = target:CreateTexture(nil, "OVERLAY")
        line:SetPoint("TOPLEFT", target, "TOPLEFT", 5, -2)
        line:SetPoint("TOPRIGHT", target, "TOPRIGHT", -5, -2)
        line:SetHeight(2)
        parts.unreadMarks[target] = line
    end
    local info, Finite = ChatTypeInfo.PARTY, P.Suite.Finite
    local color = info and Finite(info.r) and Finite(info.g) and Finite(info.b) and { info.r, info.g, info.b } or FALLBACK.PARTY
    line:SetColorTexture(color[1], color[2], color[3], 1)
    line:Show()
    return line
end

-- A clock tick must leave the motion driver's unread visibility alone.
function Text.ApplyClock(parts, c)
    local clock = parts.visual and parts.visual.headerClock
    if clock and c.headerClock then
        local text = Text.Clock(c)
        if clock:GetText() ~= text then clock:SetText(text) end
    end
end

-- A full paint can change which tabs are visible or selected.
function Text.Apply(ui, c)
    local parts = ui.parts
    Text.ApplyClock(parts, c)
    parts.unreadLine = Text.Unread(parts, c)
end

-- The messenger's sample conversation line (whisper color, as Blizzard draws a whisper).
function Text.Whisper()
    local hex = TypeHex("WHISPER")
    return Paint(hex, "[Kaelith]: " .. Tr("Ready when you are, %s."):format(Plain(UnitName("player")) or "Mapko"))
end
