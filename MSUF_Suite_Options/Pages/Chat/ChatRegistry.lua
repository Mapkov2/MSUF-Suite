local _, P = ...
-- The Chat page's editor registry (pattern v2): every setting the Chat page
-- shows in exactly one part and group. Five catalog modules share the page
-- (chat, chatComfort, chatMessenger, keywordAlerts, guildChatPrivacy), so keys
-- of the other four are "<module>:<rule>"; Blizzard CVars are "cvar:<name>"
-- and the MSUF Skin theme value is "skin:theme.<key>". ChatRegistryData.lua
-- holds the rows (started from suite2/chat/mapping.json, kept by hand now).
-- Register builds nothing; the indexes build on the first lookup. The page has
-- no scopes (no plate kinds or bars): every row uses ALL. The adapter
-- (ChatEditor.lua, loaded before this file) handles the other modules' keys.
-- The general chat features (behavior, history, sounds, keyword notices, spam,
-- crafting, guild privacy) sit first under General as switchable parts.
local Data = P.ChatRegistryData

-- Old section ids (suite_chat_<id>, favourites, links, former QoL cards) -> "part group".
local function LegacyTable()
    local legacy = {
        bubbles = "bubbles shown",
        chatComfort_module = "behavior comfort",
        chatMessenger_module = "messenger shown",
        chat_module = "chat shown",
        comfortVisibility = "behavior comfort",
        highlight = "highlight words",
        historyRules = "history history",
        idleVisibility = "opacity shown",
        input = "input size",
        keywordAlerts_module = "keywordAlerts keywords",
        look = "chat look",
        messageVisibility = "messages shown",
        preview = "window size",
        sidebar = "sidebar size",
        sounds = "sounds sounds",
        spamFilterRules = "spam spam",
        suite_qualityOfLife_dailyComfort_daily_comfort = "behavior comfort",
        suite_qualityOfLife_guildChatPrivacy_guild_privacy = "guildPrivacy guildPrivacy",
        tabs = "tabs size",
        text = "messages text",
        tools = "messages shown",
        window = "window size",
        -- Parts and groups of the page before the nesting pass (links, favourites, search actions).
        history_save = "history history", history_scrollback = "history history", spam_content = "spam spam",
        crafting_content = "crafting crafting", sounds_whispers = "sounds sounds", sounds_group = "sounds sounds",
        sounds_guild = "sounds sounds", keywordAlerts_channels = "keywordAlerts keywords",
        keywordAlerts_notice = "keywordAlerts keywords", behavior_behavior = "behavior comfort",
        guildPrivacy_behavior = "guildPrivacy guildPrivacy", bubbles_look = "bubbles shown",
    }
    for _, source in ipairs(Data.SOURCES) do
        for _, group in ipairs({ "look", "colors", "text" }) do
            legacy["bubble" .. source .. "_" .. group] = "bubbles own" .. source
        end
    end
    for index = 1, 5 do legacy["sidebarIcon" .. index .. "_size"] = "sidebar size" end
    return legacy
end
-- Dropped settings: { code, user-facing reason, keys..., client = } (proof in suite2/chat/mapping.json).
local function DroppedTable() return {
    { "D1", "Guild chat privacy is available only in Retail", client = "forever",
        "guildChatPrivacy:enabled guildChatPrivacy:revealClick guildChatPrivacy:communities",
    },
} end
-- Conditions a setting works under (its hint field holds the code).
local function HintTable() return {
    H1 = { kind = "requires", text = "Hidden while the background opacity is 0." },
    H4 = { kind = "override", text = "Only header tools on the tab row replace the Copy button in docked windows." },
    H5 = { kind = "requires", text = "Turn on \"Inside the chat window\" to show tab backgrounds." },
    H7 = { kind = "requires", text = "Used only while the input animation or the message push is on." },
    H8 = { kind = "requires",
        text = "Works only at \"Border thickness\" 0 with \"Background texture\" \"Module default\"." },
} end

local function ListGroups() return {
    { id = "general", title = "General" },
    { id = "window", title = "Frame" },
    { id = "header", title = "Header" },
    { id = "text", title = "Text" },
    { id = "buttons", title = "Buttons" },
    { id = "windows", title = "Other windows" },
} end

local function GroupTitles() return {
    "mouse", "Mouse", "words", "Words", "animation", "Animation", "conversations", "Conversations",
    "history", "History and scrollback", "spam", "Spam filter", "crafting", "Crafting chat filter",
    "keywords", "Chat keyword notices", "comfort", "Chat behavior", "guildPrivacy", "Guild chat privacy cover",
    "sounds", "Channel sounds", "sources", "Show speech bubbles for",
    "ownNearby", "Nearby speech: own look", "ownYell", "Yells: own look", "ownParty", "Party members: own look",
    "ownRaid", "Raid members: own look", "ownCreature", "Creatures: own look", "ownEmote", "Emotes: own look",
} end

-- Rows of the four other catalog modules get their module's row builder
-- (ChatEditor: editor id = the module id); settings whose row also carries the
-- old page's actions get that action row's editor (link rows, ChatEditor).
local HOSTS = { cvar = true, skin = true }
local ACTIONS = { lockWindowPosition = "windowMoveRow", animateInput = "inputAnimationRow",
    saveHistory = "historyRow" }
-- A part for one client only lists nowhere on the other (it has no settings there).
local function Prepare(row, client)
    if type(row[2]) == "string" then
        if row.client and row.client ~= client then row[4] = 0 end
        return row
    end
    for i = 2, #row do
        local record = row[i]
        local module = record[1]:match("^(%a+):")
        if module and not HOSTS[module] and not record.editor and not record.noControl then record.editor = module end
        if ACTIONS[record[1]] and not record.editor then record.editor = ACTIONS[record[1]] end
    end
    return row
end

local function Rows(BITS, ALL)
    local client = P.Suite.Client.isForever and "forever" or "retail"
    local rows = {}
    for _, chunk in ipairs(Data) do
        for _, row in ipairs(chunk(BITS, ALL)) do rows[#rows + 1] = Prepare(row, client) end
    end
    return rows
end

local registerer = P.EditorShell or P.EditorRegistry
local _, mod = registerer.Register("chat", {
    page = "suite_chat", prefix = "suite_chat_", global = "chat",
    listGroups = ListGroups(), groupTitles = GroupTitles(), data = { Rows },
    legacy = LegacyTable, dropped = DroppedTable, hints = HintTable,
    homes = function() return P.ChatHomesData end,
    -- The other catalog modules this page shows: MSUF's search takes their rows from this registry.
    feeds = { "chatComfort", "chatMessenger", "keywordAlerts", "guildChatPrivacy" },
    -- Parts of the former page (menu state, favourites) -> the part that holds their settings now.
    retired = { sidebarIcon1 = "sidebar", sidebarIcon2 = "sidebar", sidebarIcon3 = "sidebar", sidebarIcon4 = "sidebar",
        sidebarIcon5 = "sidebar", bubbleNearby = "bubbles", bubbleYell = "bubbles", bubbleParty = "bubbles",
        bubbleRaid = "bubbles", bubbleCreature = "bubbles", bubbleEmote = "bubbles", features = "behavior" },
}, P.ChatEditor.adapter)
if mod then P.ChatEditor.Install(mod) end
