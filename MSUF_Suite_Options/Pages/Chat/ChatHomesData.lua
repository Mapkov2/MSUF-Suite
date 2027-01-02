local _, P = ...
-- Where every Chat page setting lives (homes format: Menu/EditorHomes.lua). Data only. Keys are the
-- registry's (ChatRegistryData.lua): bare = module chat, "<module>:<rule>", "cvar:<name>", "skin:<path>".
-- Settings the preview edits (X/Y, width, height, text size) and noControl rows need no rule.
-- A section "<home key>/<Section>" places those keys in another home (the behavior part is split by
-- what a player asks: reading under Messages, typing under Input line, name colors under Names and links).
local OWN = { "Nearby", "Nearby speech", "Yell", "Yells", "Party", "Party members", "Raid", "Raid members",
    "Creature", "Creatures", "Emote", "Emotes" }

local bubbleSections = { "+Show", "+Show bubbles for", "+Look", "~Own look per source" }
local bubbleSwitches, bubbleRules = {}, {
    ["Show"] = "styleBubbles hideInstanceBubbles",
    ["Show bubbles for"] = "bubbleStyleNearby bubbleStyleYell bubbleStyleParty bubbleStyleRaid bubbleStyleCreature"
        .. " bubbleStyleEmote",
    ["Look"] = "bubbleFont bubbleOutline bubbleRendering bubbleShadow bubbleShadowOpacity bubbleShadowDistance"
        .. " bubbleTextColor bubbleBackground bubbleAlpha bubbleBorder bubblePadding",
}
for index = 1, #OWN, 2 do
    local key, title = OWN[index], OWN[index + 1]
    bubbleSections[#bubbleSections + 1] = title
    bubbleSwitches[title] = "bubbleOwn" .. key
    bubbleRules[title] = ("bubbleOwn%s bubbleFont%s bubble%sOutline bubble%sRendering bubble%sShadow bubble%sShadowOpacity"
        .. " bubble%sShadowDistance bubbleText%s bubbleFill%s bubbleOpacity%s bubbleEdge%s bubblePad%s"):gsub("%%s", key)
end

-- Match HasTabStyle even when the optional Chat runtime is not loaded.
local nativeTabReason
local function UnderlineBlocked()
    if P.Get("chat", "hideTabArt") or P.Get("chat", "tabPanel")
        and (P.Get("chat", "panelAlpha") > 0 or P.Get("chat", "minimalChrome")) then return end
    nativeTabReason = nativeTabReason or P.Tr("Turn on \"%s\" to change this."):format(P.Tr(P.catalog.chat.rules.hideTabArt.label))
    return nativeTabReason, "hideTabArt"
end

local function TabPicture(button, width, values)
    local half = math.floor((width - 10) / 2)
    for index, name in ipairs({ "General", "Guild" }) do
        local x = 5 + (index - 1) * half
        local text = P.T.Font(button, "GameFontHighlightSmall", name, index == 1 and P.T.colors.text or P.T.colors.muted)
        text:SetPoint("TOPLEFT", button, "TOPLEFT", x, -18)
        text:SetSize(half, 16)
        text:SetWordWrap(false)
        text:SetJustifyH("CENTER")
        if values.tabIndividualPanels or values.tabAccent and index == 1 then
            local mark = button:CreateTexture(nil, "ARTWORK")
            mark:SetPoint("TOPLEFT", button, "TOPLEFT", x, values.tabAccent and -35 or -11)
            mark:SetSize(half - 2, values.tabAccent and 2 or 28)
            if values.tabAccent then mark:SetColorTexture(.85, .72, .42, 1)
            else mark:SetColorTexture(.5, .55, .58, index == 1 and .45 or .2) end
        end
    end
end

local Data = {
    tabs = { "chat", "Chat", "whispers", "Whisper windows", "bubbles", "Speech bubbles" },
    homes = {
        { key = "window", label = "Window", sub = "Background, border, fading, size", tab = "chat",
            parts = { "chat", "window", "opacity" },
            sections = { "+Background", "+Border", "Fade when idle", "Size and place", "Style" } },
        { key = "messages", label = "Messages", sub = "Font, space, fading", tab = "chat",
            parts = { "messages", "behavior" },
            sections = { "+Font", "Space", "Fading", "Scrolling", "Whispers", "What shows" } },
        { key = "time", label = "Time", sub = "Format, click to copy", tab = "chat", switch = "timestamps", parts = { "timestamps" },
            sections = { "+Format", "Click to copy" }, switches = { ["Click to copy"] = "copyOnTimestamp" } },
        { key = "names", label = "Names and links", sub = "Class colors, icons, channels", tab = "chat",
            parts = { "links" }, sections = { "+Class colors", "+Icons", "Channel names", "Links" },
            switches = { ["Channel names"] = "shortenChannels", ["Links"] = "linkURLs" } },
        { key = "words", label = "Highlighted words", sub = "Your name, your words, sound", tab = "chat",
            switch = "highlight", parts = { "highlight", "keywordAlerts" },
            sections = { "+Highlight", "Notice and sound" }, switches = { ["Notice and sound"] = "keywordAlerts:enabled" } },
        { key = "tabs", label = "Tabs", sub = "Colors, underline, background", tab = "chat",
            parts = { "tabs", "tabBackgrounds", "tabAccent" },
            sections = { "+Style", "+Colors", "+Place and size", "Font", "Header", "Gradient", "Accent line", "Border",
                "Tab boxes", "Underline", "More" },
            switches = { ["Tab boxes"] = "tabIndividualPanels", ["Underline"] = "tabAccent" },
            switchBlockers = { ["Underline"] = UnderlineBlocked },
            styles = { ["Style"] = "tiles" } },
        { key = "input", label = "Input line", sub = "Place, background, history", tab = "chat", parts = { "input" },
            sections = { "+Place", "+Background", "Typing", "Animation" }, switches = { ["Animation"] = "animateInput" } },
        { key = "buttons", label = "Sidebar and buttons", sub = "Default buttons, copy, clock, tools", tab = "chat",
            listSwitch = "sidebar", parts = { "sidebar", "copy", "clock", "toolbar" },
            sections = { "+Default buttons", "+Side buttons", "Copy button", "Clock", "Header tools" },
            switches = { ["Copy button"] = "copyMessages", ["Clock"] = "headerClock", ["Header tools"] = "headerToolbar" } },
        { key = "history", label = "History", sub = "What is saved, how much", tab = "chat", switch = "history",
            parts = { "history" }, sections = { "+How much", "+What is saved" } },
        { key = "filters", label = "Filters", sub = "Spam, crafting orders", tab = "chat", listSwitch = "spam", parts = { "spam", "crafting" },
            sections = { "+Loot rolls", "Spam", "Crafting chat" },
            switches = { ["Loot rolls"] = "rollResults", ["Spam"] = "spamFilter", ["Crafting chat"] = "ownTradeskillsOnly" } },
        { key = "sounds", label = "Sounds", sub = "Per channel", tab = "chat", parts = { "sounds" },
            sections = { "+Whispers", "Whisper alert", "Group", "Guild" } },
        { key = "guildCover", label = "Guild chat cover", sub = "Hides it while you stream", tab = "chat",
            switch = "guildPrivacy", parts = { "guildPrivacy" }, sections = { "+Cover" } },
        { key = "whispers", label = "Whisper windows", sub = "When it shows, conversations", tab = "whispers",
            switch = "messenger", parts = { "messenger" }, sections = { "+When it shows", "+Conversations", "+Font" } },
        { key = "bubbles", label = "Speech bubbles", sub = "Look, sources, own looks", tab = "bubbles",
            switch = "bubbles", parts = { "bubbles" }, sections = bubbleSections, switches = bubbleSwitches },
    },
    rules = {
        chat = {
            ["Style"] = "look minimalChrome uiShape enabled",
            ["buttons/Default buttons"] = "hideNativeButtons",
        },
        window = {
            ["Background"] = "panelGradient panelTexture panelColor panelAlpha panelRound",
            ["Border"] = "borderTexture borderSize insetBorder borderColor borderAlpha",
            ["Size and place"] = "lockWindowSize lockWindowPosition padding",
        },
        opacity = { ["Fade when idle"] = "idleSeconds idleAlpha idleFadeDuration idleFadeIn idleIgnoreProgress" },
        messages = {
            ["Font"] = "font fontOutline fontRendering fontShadow fontShadowDistance fontShadowOpacity",
            ["Space"] = "messageSpacing",
            ["Fading"] = "compactChat messageFading messageTimeVisible messageFadeDuration",
            ["What shows"] = "completeMessages cvar:guildMemberNotify skin:theme.nativeSystemChatColor skin:color.blizzardYellow",
        },
        behavior = {
            ["Fading"] = "chatComfort:noChatFade",
            ["Scrolling"] = "chatComfort:enabled chatComfort:chatWheel",
            ["Whispers"] = "chatComfort:whisperWindows",
            ["input/Typing"] = "chatComfort:chatArrows",
            ["names/Class colors"] = "chatComfort:chatClassColors",
        },
        timestamps = {
            ["Format"] = "cvar:showTimestamps allTimestamps timestampFormat hideNativeTimestamps",
            ["Click to copy"] = "copyOnTimestamp",
        },
        links = {
            ["Class colors"] = "colorMentionNames",
            ["Icons"] = "showClassIcons showItemIcons",
            ["Channel names"] = "shortenChannels channelShortcuts",
            ["Links"] = "linkURLs",
        },
        highlight = { ["Highlight"] = "highlightKeywords highlightWords highlightOwnName highlightColor" },
        keywordAlerts = {
            ["Notice and sound"] = "keywordAlerts:enabled keywordAlerts:words keywordAlerts:phraseOptions keywordAlerts:party keywordAlerts:raid"
                .. " keywordAlerts:guild keywordAlerts:say keywordAlerts:channels keywordAlerts:cooldown keywordAlerts:sound",
        },
        tabs = {
            ["Header"] = "headerOpacity headerColor",
            ["Gradient"] = "headerGradient headerTint headerDirection",
            ["Accent line"] = "headerLine headerAccentColor",
            ["Border"] = "headerBorderSize headerBorderColor",
            ["Style"] = "hideTabArt hideCombatLogTab",
            ["More"] = "tabPanelGap",
            ["Colors"] = "tabActiveColor tabInactiveColor tabClassColor coloredUnreadTabs",
            ["Place and size"] = "tabPanel tabPadding tabGap",
            ["Font"] = "tabFont tabOutline tabRendering tabShadow tabShadowOpacity tabShadowDistance",
        },
        tabBackgrounds = {
            ["Tab boxes"] = "tabBorderSize tabActiveBackground tabInactiveBackground tabActiveAlpha"
                .. " tabInactiveAlpha tabActiveBorder tabInactiveBorder",
        },
        tabAccent = { ["Colors"] = "accentColor", ["Underline"] = "accentAlpha" },
        input = {
            ["Place"] = "inputTop",
            ["Background"] = "inputPanel inputAlpha inputColor inputShape",
            ["Typing"] = "inputKeepLinksClear saveInputHistory",
            ["Animation"] = "animateInput inputPushMessages inputAnimationDuration",
        },
        sidebar = {
            ["Side buttons"] = "sidebarPanel sidebarSide sidebarGap scrollButtonPlace sidebarColor sidebarAlpha"
                .. " sidebarClassColor sidebarTravel sidebarGear",
        },
        copy = { ["Copy button"] = "copyMessages" },
        clock = { ["Clock"] = "headerClock headerClock24Hour headerClockLocalTime" },
        toolbar = { ["Header tools"] = "headerToolbar separateHeader toolbarHoverOnly toolbarLocked" },
        history = {
            ["How much"] = "saveHistory historyLines maxLines",
            ["What is saved"] = "historyWhispers historyConversations historyPublic historyGroup historyGuild historySystem",
        },
        spam = { ["Loot rolls"] = "rollResults rollDrops", ["Spam"] = "spamFilter spamPhrases spamRepeatSeconds spamChannels" },
        crafting = { ["Crafting chat"] = "ownTradeskillsOnly ownTradeskillsWindow" },
        sounds = {
            ["Whisper alert"] = "whisperToast whisperBody whisperSeconds whisperX whisperY",
            ["Whispers"] = "whisperSoundKit whisperSound bnWhisperSoundKit bnWhisperSound",
            ["Group"] = "partySoundKit partySound partyLeaderSoundKit partyLeaderSound raidSoundKit raidSound"
                .. " raidLeaderSoundKit raidLeaderSound instanceSoundKit instanceSound",
            ["Guild"] = "guildSoundKit guildSound officerSoundKit officerSound",
        },
        guildPrivacy = { ["Cover"] = "guildChatPrivacy:enabled guildChatPrivacy:revealClick guildChatPrivacy:communities" },
        messenger = {
            ["Font"] = "chatMessenger:font chatMessenger:fontOutline chatMessenger:fontRendering chatMessenger:fontShadow"
                .. " chatMessenger:fontShadowDistance chatMessenger:fontShadowOpacity chatMessenger:textColor",
            ["When it shows"] = "chatMessenger:enabled chatMessenger:openOnWhisper chatMessenger:hideInCombat"
                .. " chatMessenger:launcher",
            ["Conversations"] = "chatMessenger:character chatMessenger:battleNet chatMessenger:showArchive"
                .. " chatMessenger:maxTabs chatMessenger:maxLines",
        },
        bubbles = bubbleRules,
    },
    -- Tab style tiles: combinations of the existing switches. Their keys live in tabs/Style (the switches of the
    -- Underline and Tab boxes sections show them too). Tab boxes draw only inside the chat frame (hint H5).
    tiles = {
        ["tabs/Style"] = {
            { paint = TabPicture, height = 72, scope = "Chat, Tabs", label = "Underline", blocked = UnderlineBlocked,
                set = { tabAccent = true, tabIndividualPanels = false } },
            { paint = TabPicture, height = 72, scope = "Chat, Tabs", label = "Boxes",
                set = { tabAccent = false, tabIndividualPanels = true, tabPanel = true } },
            { paint = TabPicture, height = 72, scope = "Chat, Tabs", label = "Plain", set = { tabAccent = false, tabIndividualPanels = false } },
        },
    },
}
-- Guild chat cover is Retail only (ChatRegistry.lua drops its part on Forever): no home for it there.
if P.Suite.Client.isForever then
    for index, home in ipairs(Data.homes) do
        if home.key == "guildCover" then table.remove(Data.homes, index) break end
    end
    Data.rules.guildPrivacy = nil
end
P.ChatHomesData = Data
