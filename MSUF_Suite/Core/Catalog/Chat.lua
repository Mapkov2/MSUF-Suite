local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_Chat")

B.Module("chat", {
    title = "Chat",
    description = "Styles Blizzard's chat windows, tabs and input line.",
    page = "suite_chat", optIn = true,
    cvars = { showTimestamps = true, chatBubbles = true, chatBubblesParty = true, chatBubblesRaid = true },
    conflicts = { "EllesmereUIChat", "ElvUI", "Glass", "Glassy", "Prat-3.0", "Chattynator", "Chatter", "DaylightUI_Chat",
        "GW2_UI", "LUI", "SpartanUI" },
    summary = "look fontSize tabFontSize tabAccent panelAlpha sidebarPanel sidebarWidth inputPanel inputAlpha"
        .. " copyMessages",
})

B.Module("chatComfort", {
    title = "Chat behavior",
    description = "Choose how Blizzard chat scrolls, colors names, shows whispers and fades messages.",
    page = "suite_chat", optIn = true, defaultEnabled = false,
    cvars = { chatMouseScroll = true, chatClassColorOverride = true, whisperMode = true },
})
B.Section("chatComfort", "chatComfort_module", "Chat behavior", {
    B.Bool("chatWheel", "Scroll chat with the mouse wheel"),
    B.Tooltip(B.Bool("chatArrows", "Scroll chat with the arrow keys"),
        "While you type, Up and Down page through chat out of combat, unless typed lines are remembered."),
    B.Bool("chatClassColors", "Color chat names by class"),
    B.Choice("whisperWindows", "Whisper windows", 1,
        { "Same as Blizzard", "Separate window", "Window and main chat" }),
    B.Bool("noChatFade", "Keep chat messages visible"),
})

-- A Suite window for whispers (Chat's Messenger*.lua). Blizzard's chat keeps
-- delivering and showing every whisper; restricted whispers stay only there.
-- Character conversations of earlier sessions come from the whisper archive
-- under Chat tools; Battle.net conversations last for the session.
B.Module("chatMessenger", {
    title = "Whisper messenger",
    description = "Whispers in their own window, one tab per conversation.",
    page = "suite_chat", optIn = true, defaultEnabled = false,
})
B.Section("chatMessenger", "chatMessenger_module", "Whisper messenger", {
    B.Bool("character", "Character whispers", true),
    B.Bool("battleNet", "Battle.net whispers", true),
    B.Bool("openOnWhisper", "Open on a new whisper", false),
    B.Tooltip(B.Bool("hideInCombat", "Hide during combat", true),
        "The messenger button keeps counting unread whispers while the window is hidden."),
    B.Bool("launcher", "Show the messenger button", true),
    B.Tooltip(B.Bool("showArchive", "Show saved character whispers", true),
        "Needs \"Archive whispers by character name\"; Battle.net whispers are never saved."),
    B.Number("maxTabs", "Open conversations", 8, 2, 12),
    B.Number("maxLines", "Lines per conversation", 100, 20, 200, 10),
    B.Font("font", "Font"),
    B.Number("fontSize", "Text size", 12, 8, 20),
    B.Color("textColor", "Text color", "ffffff"),
    B.Number("width", "Window width", 480, 380, 1000, 10),
    B.Number("height", "Window height", 360, 340, 800, 10),
})

B.AddTextStyle(function(rule)
    B.Add("chatMessenger", rule, "chatMessenger_module", "Whisper messenger")
end, "font", nil, 1)

local id = "chat"
local midnight = {
    panelColor = "0a1220", panelAlpha = 74,
    borderColor = "41627a", borderAlpha = 78, borderSize = 1,
    accentColor = "57c7df", accentAlpha = 88,
    tabActiveColor = "f4f7fb", tabInactiveColor = "aab5c2",
    tabPanel = true, tabAccent = true, sidebarPanel = true, sidebarWidth = 28,
    inputPanel = true,
    inputColor = "0a1522", inputAlpha = 86,
    padding = 4, fontSize = 0,
}
local midnightDark = {
    panelColor = "151719", panelAlpha = 82,
    borderColor = "575b58", borderAlpha = 78, borderSize = 1,
    accentColor = "b9ab86", accentAlpha = 78,
    tabActiveColor = "e9e9e4", tabInactiveColor = "b9bdb9",
    tabPanel = true, tabAccent = true, sidebarPanel = true, sidebarWidth = 28,
    inputPanel = true,
    inputColor = "111315", inputAlpha = 88,
    padding = 4, fontSize = 0,
}
local forever = {
    panelColor = "14181b", panelAlpha = 77,
    borderColor = "9f8960", borderAlpha = 85, borderSize = 1,
    accentColor = "d8b66a", accentAlpha = 92,
    tabActiveColor = "f1e3c4", tabInactiveColor = "d4dce2",
    tabPanel = true, tabAccent = true, sidebarPanel = true, sidebarWidth = 28,
    inputPanel = true,
    inputColor = "111517", inputAlpha = 88,
    padding = 4, fontSize = 0,
}

local cleanModern = {
    panelColor = "101010", panelAlpha = 82,
    borderColor = "333333", borderAlpha = 90, borderSize = 1,
    accentColor = "e6ecf2", accentAlpha = 88,
    tabActiveColor = "f5f5f5", tabInactiveColor = "bfc4c9",
    tabPanel = true, tabAccent = true, sidebarPanel = true, sidebarWidth = 28,
    inputPanel = true, inputColor = "0a0a0a", inputAlpha = 90,
    padding = 4, fontSize = 0,
}
NS.ChatLookPresets = { [1] = midnight, [2] = midnightDark, [3] = forever, [5] = cleanModern }
NS.ChatLookPresets[6] = B.ClassPreset(cleanModern, { borderColor = "border", accentColor = "accent", tabActiveColor = "label" })
-- Appended choice: existing profiles and global palettes keep their indices.
local immersive = {}
for key, value in pairs(cleanModern) do immersive[key] = value end
immersive.panelColor, immersive.panelAlpha, immersive.borderSize, immersive.sidebarPanel = "000000", 40, 0, false
immersive.inputColor, immersive.inputAlpha, immersive.panelGradient = "000000", 60, true
immersive.minimalChrome, immersive.padding = true, 0
immersive.tabHeight, immersive.tabPadding, immersive.tabGap, immersive.tabPanelGap = 20, 15, 4, 0
immersive.tabIndividualPanels = false
immersive.accentColor, immersive.accentAlpha = "dfba69", 100
immersive.tabActiveColor, immersive.tabInactiveColor = "dfba69", "d9d9d9"
immersive.font, immersive.tabFont = "__BLIZZARD_CHAT_FONT__", "__BLIZZARD_CHAT_FONT__"
immersive.fontSize, immersive.tabFontSize, immersive.fontOutline, immersive.fontRendering = 12, 12, 4, 1
immersive.fontShadow, immersive.fontShadowOpacity, immersive.fontShadowDistance = 2, 70, 1
immersive.idleSeconds, immersive.idleAlpha, immersive.idleFadeDuration = 12, 0, 0.35
immersive.messageFading, immersive.messageTimeVisible, immersive.messageFadeDuration = true, 20, 3
immersive.coloredUnreadTabs = true
NS.ChatLookPresets[7] = immersive
for index, preset in pairs(NS.ChatLookPresets) do
    preset.idleFadeIn = 0
    if index ~= 7 then
        preset.panelGradient, preset.idleFadeDuration, preset.messageFading, preset.coloredUnreadTabs = false, 0, false, false
        preset.idleSeconds, preset.idleAlpha = 0, 20
        preset.minimalChrome = false
        preset.tabHeight, preset.tabPadding, preset.tabGap, preset.tabPanelGap = 24, 0, 0, 0
        preset.tabIndividualPanels = false
        preset.font, preset.tabFont, preset.tabFontSize = "", "", 0
        preset.fontOutline, preset.fontRendering, preset.fontShadow = 1, 3, 1
        preset.fontShadowOpacity, preset.fontShadowDistance = 100, 1
    end
end
local compact = {}
for key, value in pairs(cleanModern) do compact[key] = value end
compact.headerToolbar, compact.sidebarPanel = true, false
compact.tabHeight, compact.tabPadding, compact.tabGap = 24, 8, 2
compact.inputPanel, compact.borderSize, compact.padding = true, 1, 4
compact.animateInput = true
NS.ChatLookPresets[8] = compact
for index, preset in pairs(NS.ChatLookPresets) do
    preset.headerToolbar, preset.animateInput = index == 8, index == 8
    preset.toolbarHoverOnly, preset.insetBorder, preset.separateHeader = false, false, false
end
-- Local styles append to the existing list. No channel, position, message
-- filter or chat history setting belongs to a visual preset.
local function Adventure(classic)
    local style = {}
    for key, value in pairs(forever) do style[key] = value end
    style.panelColor, style.panelAlpha = classic and "100f0d" or "21170f", classic and 75 or 78
    style.borderColor, style.borderAlpha = classic and "ad8448" or "997541", 90
    style.accentColor = classic and "ffd15d" or "efbd65"
    style.tabActiveColor, style.tabInactiveColor = style.accentColor, classic and "d8ccad" or "d6c6ab"
    style.tabPanel, style.hideTabArt, style.tabClassColor = false, true, false
    style.tabPadding, style.tabGap = classic and 10 or 6, 3
    style.sidebarPanel, style.headerToolbar, style.separateHeader = false, not classic, not classic
    style.inputColor, style.inputAlpha, style.insetBorder = style.panelColor, 92, true
    style.fontSize, style.fontRendering, style.fontShadow = 12, 1, 2
    if classic then
        style.fontSize, style.tabFontSize = 16, 16
    else
        style.panelColor, style.panelAlpha, style.inputColor = "21160e", 85, "21160e"
        style.accentColor, style.tabActiveColor, style.tabInactiveColor = "efb452", "ffca70", "c6ad89"
        style.borderColor, style.borderAlpha = "83633a", 95
        style.padding, style.tabPadding, style.tabGap = 12, 8, 5
        style.fontSize, style.tabFontSize = 15, 12
        style.allTimestamps, style.timestampFormat = true, "%H:%M"
    end
    return style
end
NS.ChatLookPresets[9], NS.ChatLookPresets[10] = Adventure(false), Adventure(true)
-- Match the flat charcoal, black edges and blue focus of the Skinning card.
-- Append the choice so previously saved local Chat presets keep their IDs.
local modernUI2010 = {}
for key, value in pairs(cleanModern) do modernUI2010[key] = value end
modernUI2010.panelColor, modernUI2010.inputColor, modernUI2010.inputAlpha = "0f0f0f", "0d0d0d", 96
modernUI2010.borderColor, modernUI2010.borderAlpha = "000000", 100
modernUI2010.accentColor, modernUI2010.accentAlpha = "1785d1", 100
modernUI2010.tabActiveColor, modernUI2010.tabInactiveColor = "ffffff", "adadad"
NS.ChatLookPresets[11] = modernUI2010
NS.ChatLookVisualKeys = {}
for key in pairs(midnight) do NS.ChatLookVisualKeys[key] = true end
NS.ChatLookVisualKeys.panelGradient = true
for key in pairs(immersive) do NS.ChatLookVisualKeys[key] = true end
for key in pairs(NS.ChatLookPresets[9]) do NS.ChatLookVisualKeys[key] = true end
NS.SuiteCatalog[id].look = {
    key = "look", presets = NS.ChatLookPresets, visualKeys = NS.ChatLookVisualKeys,
    custom = 4, global = true, byName = { modernUI2010 = 11 },
    extras = { hideTabArt = true, allTimestamps = true, timestampFormat = true },
}
local initial = NS.Client.isForever and forever or midnightDark

B.Section(id, "look", "Choose a look", {
    B.Choice("look", "Style preset", NS.Client.isForever and 3 or 2,
        { "Midnight Blue", "Midnight Dark", "MSUF Forever", "Custom", "Clean Modern", "Class Style", "Immersive", "Compact",
            "Modern RPG", "Blizzard Classic", "ModernUI2010" }),
})
B.Section(id, "window", "Chat window", {
    B.Texture("panelTexture", "Background texture"),
    B.Texture("borderTexture", "Border texture"),
    B.Bool("lockWindowSize", "Keep the main chat window at a fixed size", false),
    B.Number("windowWidth", "Locked width", 420, 200, 1200),
    B.Number("windowHeight", "Locked height", 180, 80, 800),
    B.Tooltip(B.Bool("lockWindowPosition", "Keep the main chat window at a fixed position", false),
        "While off, Blizzard's Edit Mode places the window."),
    B.Number("windowX", "Horizontal position", 12, -4000, 4000, 0.01),
    B.Number("windowY", "Vertical position", 12, -3000, 3000, 0.01),
    B.Tooltip(B.Number("idleSeconds", "Fade after inactivity (seconds)", 0, 0, 300), "0 = off."),
    B.Number("idleAlpha", "Idle panel opacity (%)", 20, 0, 100),
    B.Tooltip(B.Number("idleFadeDuration", "Idle fade duration (seconds)", 0, 0, 2, 0.05), "0 = instant."),
    B.Tooltip(B.Number("idleFadeIn", "Whole chat fade-in (seconds)", 0, 0, 2, 0.05), "0 = instant."),
    B.Tooltip(B.Bool("idleIgnoreProgress", "Loot and progress do not wake idle chat", false),
        "Those messages still appear in chat and saved history."),
    B.Bool("panelRound", "Round background corners with Suite Skin", false),
    B.Bool("panelGradient", "Fade background edges to transparent", false),
    B.Bool("minimalChrome", "Minimal chat style", false),
    B.Color("panelColor", "Background color", initial.panelColor),
    B.Number("panelAlpha", "Background opacity (%)", initial.panelAlpha, 0, 100, 5),
    B.Color("borderColor", "Border color", initial.borderColor),
    B.Number("borderAlpha", "Border opacity (%)", initial.borderAlpha, 0, 100, 5),
    B.Number("borderSize", "Border thickness", initial.borderSize, 0, 4),
    B.Bool("insetBorder", "Inner border", false),
    B.Number("padding", "Space around messages", initial.padding, 0, 16),
})
B.HeadingStyle(id, "tabs", "Tabs and accent", "header")
B.Section(id, "tabs", "Tabs and accent", {
    B.Bool("headerToolbar", "Show chat header tools", false),
    B.Bool("separateHeader", "Separate header", false),
    B.Bool("toolbarHoverOnly", "Show tools on hover or while typing", false),
    B.Bool("toolbarLocked", "Lock chat movement and resizing", true),
    B.Number("tabX", "Horizontal position", 0, -400, 400),
    B.Number("tabY", "Vertical position", 0, -300, 300),
    B.Number("tabHeight", "Tab height", 24, 18, 48),
    B.Number("tabPadding", "Space around the text", 0, 0, 24),
    B.Number("tabGap", "Space between tabs", 0, 0, 24),
    B.Number("tabPanelGap", "Tab strip distance from messages", 0, 0, 24),
    B.Bool("tabIndividualPanels", "Individual tab backgrounds and borders", false),
    B.Color("tabActiveBackground", "Active tab background", initial.panelColor),
    B.Color("tabInactiveBackground", "Inactive tab background", initial.panelColor),
    B.Number("tabActiveAlpha", "Active tab background opacity (%)", 80, 0, 100),
    B.Number("tabInactiveAlpha", "Inactive tab background opacity (%)", 50, 0, 100),
    B.Number("tabBorderSize", "Tab border thickness", 0, 0, 4),
    B.Color("tabActiveBorder", "Active tab border", initial.accentColor),
    B.Color("tabInactiveBorder", "Inactive tab border", initial.borderColor),
    B.Bool("hideTabArt", "Hide Blizzard tab backgrounds", false),
    B.Tooltip(B.Bool("hideCombatLogTab", "Hide Combat Log tab", false),
        "The Combat Log tab stays visible while selected or detached."),
    B.Bool("tabPanel", "Inside the chat window", initial.tabPanel),
    B.Bool("headerClock", "Show clock in chat header", false),
    B.Bool("headerClock24Hour", "Use 24-hour chat clock", false),
    B.Bool("headerClockLocalTime", "Use local time for chat clock", false),
    B.Bool("tabAccent", "Underline chat tabs", initial.tabAccent),
    B.Bool("coloredUnreadTabs", "Unread tabs in channel color", false),
    B.Font("tabFont", "Font and size"),
    B.Number("tabFontSize", "Font size", 0, 0, 24),
    B.Bool("tabClassColor", "Active tab in class color", false),
    B.Color("tabActiveColor", "Active tab text", initial.tabActiveColor),
    B.Color("tabInactiveColor", "Other tab text", initial.tabInactiveColor),
    B.Color("accentColor", "Accent color", initial.accentColor),
    B.Number("accentAlpha", "Accent opacity (%)", initial.accentAlpha, 0, 100, 5),
})
B.Section(id, "sidebar", "Button sidebar", {
    B.Choice("sidebarSide", "Sidebar side", 1, {"Left", "Right"}),
    B.Color("sidebarColor", "Sidebar background", initial.panelColor),
    B.Number("sidebarAlpha", "Sidebar background opacity (%)", 82, 0, 100),
    B.Number("sidebarGap", "Sidebar button spacing", 2, 0, 20),
    B.Choice("scrollButtonPlace", "Newest message button", 1, {"Sidebar", "Chat panel"}),
    B.Bool("sidebarPanel", "Use MSUF chat icons and button sidebar", initial.sidebarPanel),
    B.Bool("hideNativeButtons", "Hide Blizzard chat buttons", false),
    B.Number("sidebarWidth", "Sidebar width", initial.sidebarWidth, 20, 48),
    B.Bool("sidebarTravel", "Dungeon portals", false),
    B.Bool("sidebarGear", "Durability", false),
    B.Bool("sidebarClassColor", "Use class color for sidebar icons", false),
})
B.Section(id, "input", "Input line", {
    B.Tooltip(B.Bool("inputKeepLinksClear", "Keep chat links clickable", true),
        "Clicks pass through the inactive input to the links below it."),
    B.Bool("animateInput", "Animate the chat input", false),
    B.Tooltip(B.Bool("inputPushMessages", "Move messages above the input", false),
        "Slides chat messages up while the bottom input is open and back down when it closes."),
    B.Number("inputAnimationDuration", "Input animation duration (seconds)", 0.18, 0.05, 0.5, 0.01),
    B.Number("inputX", "Horizontal position", 0, -400, 400),
    B.Number("inputY", "Vertical position", 0, -300, 300),
    B.Bool("inputTop", "Place input above the chat panel", false),
    B.Tooltip(B.Number("inputHeight", "Input height", 0, 0, 60), "0 = Blizzard's height."),
    B.Tooltip(B.Number("inputWidth", "Input width", 0, 0, 1600), "0 = same as the chat."),
    B.Bool("inputPanel", "Show input background", initial.inputPanel),
    B.Color("inputColor", "Input background color", initial.inputColor),
    B.Number("inputAlpha", "Input opacity (%)", initial.inputAlpha, 0, 100, 5),
    B.Choice("inputShape", "Input shape", 1, { "Follow chat", "Square", "Rounded", "Slanted" }),
    B.Tooltip(B.Bool("saveInputHistory", "Remember typed lines between sessions", false),
        "The Up arrow recalls them; /script, /run and /dump lines are never saved."),
})
-- Shift-dragged sidebar icons (Chat/Sidebar.lua); labels translate their format.
-- An icon's position acts only on the MSUF sidebar, and only once it is moved.
for index = 1, 7 do
    local prefix = "sidebarButton" .. index
    local moved = B.Add(id, B.Bool(prefix .. "Moved", NS.Text("Custom position for sidebar icon %d"):format(index), false), "sidebar")
    moved.enableKey = "sidebarPanel"
    B.Add(id, B.Number(prefix .. "X", NS.Text("Sidebar icon %d X"):format(index), 0, -400, 400), "sidebar").enableKey = moved.key
    B.Add(id, B.Number(prefix .. "Y", NS.Text("Sidebar icon %d Y"):format(index), 0, -800, 800), "sidebar").enableKey = moved.key
end
B.Section(id, "text", "Message text", {
    B.Number("messageTextX", "Horizontal position", 0, -400, 400),
    B.Number("messageTextY", "Vertical position", 0, -300, 300),
    B.Bool("compactChat", "Compact chat (expand on hover)", false),
    B.Bool("messageFading", "Fade individual messages", false),
    B.Number("messageTimeVisible", "Message visibility (seconds)", 20, 5, 120),
    B.Number("messageFadeDuration", "Message fade duration (seconds)", 3, 0.1, 10, 0.1),
    B.Number("fontSize", "Font size", 0, 0, 27),
    B.Tooltip(B.Number("messageSpacing", "Message spacing", 0, 0, 12),
        "0 keeps Blizzard's spacing."),
    B.Font("font", "Font"),
})

-- Native labels keep Blizzard's original outline and shadow until explicitly styled.
local function NativeTextStyle(prefix, section, title, gate, rendering)
    local rules = {
        B.Choice(prefix .. "Outline", "Text outline", 1, { "Same as Blizzard", "Outline", "Thick outline", "None" }),
        B.Choice(prefix .. "Rendering", "Font rendering", rendering or 1, { "Smooth", "Sharp / pixel", "Slug" }),
        B.Choice(prefix .. "Shadow", "Text shadow", 1, { "Same as Blizzard", "On", "Off" }),
        B.Number(prefix .. "ShadowOpacity", "Shadow opacity (%)", 100, 20, 100, 5),
        B.Choice(prefix .. "ShadowDistance", "Shadow distance", 1, { "1", "2" }),
    }
    local enabled = { key = prefix .. "Shadow", values = { [2] = true } }
    for i, rule in ipairs(rules) do
        rule.enableKey = gate
        if i >= 4 then rule.requiresChoice = enabled end
        B.Add(id, rule, section, title)
    end
end
NativeTextStyle("font", "text", "Message text", nil, 3)
NativeTextStyle("tab", "tabs", "Tabs and accent")
local DATE_SPEC = "%%[aAbBcdHIjmMpSUwWxXyYzZ%%]"
-- Both Chat and its independent preview need text from date(), never a calendar table.
function NS.ValidChatTimestampFormat(format)
    return type(format) == "string" and #format <= 64 and format ~= "*t" and format ~= "!*t"
        and not format:gsub(DATE_SPEC, ""):find("[%%%z]")
end

-- The scrollback a window can keep: choice 1 leaves Blizzard's 128 lines
-- alone, the later choices are these limits (Chat's History.lua applies them).
NS.ChatLineLimits = { 256, 512, 1000, 2000 }
local lineChoices = { "Keep Blizzard's setting" }
for index, lines in ipairs(NS.ChatLineLimits) do lineChoices[index + 1] = NS.Text("%d lines"):format(lines) end
local tradeskillWindow = B.Number("ownTradeskillsWindow", "Crafting filter chat window", 0, 0, 12)
tradeskillWindow.hidden = true
B.Section(id, "tools", "Chat tools", {
    B.Bool("saveHistory", "Save chat history for this character and tab", false),
    B.Number("historyLines", "Saved lines per tab", 200, 20, 1000, 20),
    B.Tooltip(B.Choice("maxLines", "Lines kept per chat window", 1, lineChoices),
        "Blizzard keeps 128 lines per window."),
    B.Bool("linkURLs", "Clickable URLs with a copy box", false),
    B.Bool("allTimestamps", "Timestamp every public displayed message", false),
    B.Bool("hideNativeTimestamps", "Hide Blizzard message timestamps", false),
    B.String("timestampFormat", "Custom timestamp format", "[%H:%M]", 64),
    B.Bool("copyOnTimestamp", "Click a timestamp to copy its message", false),
    B.Bool("showClassIcons", "Show class icons next to known players", false),
    B.Bool("showItemIcons", "Show item icons next to item links", false),
    B.Bool("shortenChannels", "Abbreviate channel prefixes", false),
    B.String("channelShortcuts", "World channel shortcuts", "", 256),
    B.Bool("colorMentionNames", "Class colors for group names in message text", false),
    B.Bool("whisperToast", "Whisper alert", false),
    B.Bool("whisperBody", "Show whisper text", false),
    B.Number("whisperSeconds", "Duration (seconds)", 5, 1, 20),
    B.Number("whisperX", "Horizontal position", 0, -1200, 1200),
    B.Number("whisperY", "Vertical position", 220, -800, 800),
    B.Number("whisperSoundKit", "Whisper sound", 0, 0, 1000000),
    B.String("whisperSound", "Custom whisper sound file", "", 240),
    B.Bool("completeMessages", "Show only complete messages", false),
    B.Bool("ownTradeskillsOnly", "Show only my crafting in Tradeskills chat", false),
    tradeskillWindow,
    B.Bool("copyMessages", "Show Copy button for chat messages", false),
    B.Number("copyButtonX", "Copy button X", 0, -200, 200),
    B.Number("copyButtonY", "Copy button Y", 0, -200, 200),
})
B.Section(id, "historyRules", "What to save", {
    B.Tooltip(B.Bool("historyWhispers", "Save readable whispers", true),
        "Covers whispers in permanent tabs; turning it off keeps saved ones."),
    B.Tooltip(B.Bool("historyConversations", "Archive whispers by character name", false),
        "Covers character whispers in temporary tabs, listed in Search saved chat."),
    B.Bool("historyPublic", "Save public channels and local chat", true),
    B.Bool("historyGroup", "Save party, raid and instance chat", true),
    B.Bool("historyGuild", "Save guild and officer chat", true),
    B.Bool("historySystem", "Save system and other messages", true),
})

B.Section(id, "spamFilterRules", "Public chat spam filter", {
    B.Bool("rollResults", "Only show loot roll results in instances", false),
    B.Bool("rollDrops", "Also show dropped items", true),
    B.Tooltip(B.Bool("spamFilter", "Filter spam in public channels", false),
        "Filters readable public chat and leaves your own messages visible."),
    B.Tooltip(B.String("spamPhrases", "Blocked phrases", "", 4096),
        "Up to 32 phrases separated by semicolons, ignoring case."),
    B.Tooltip(B.Number("spamRepeatSeconds", "Hide repeats for (seconds)", 30, 0, 600),
        "Identical messages from one player in one channel; 0 keeps them."),
    B.Tooltip(B.String("spamChannels", "Channels to filter", "", 512),
        "Channel names separated by commas, without numbers or zones; empty = all public channels."),
})

-- The channels that can play a sound: the chat events of each and the
-- settings holding its sound, a sound kit ID or a custom file (the file wins).
-- Whisper keeps the settings it always had, in Chat tools; Chat's Messages.lua
-- listens only for the channels that have a sound.
NS.ChatSoundChannels = {
    { label = "Whisper", events = { "CHAT_MSG_WHISPER" }, kit = "whisperSoundKit", file = "whisperSound" },
    { label = "Battle.net whisper", events = { "CHAT_MSG_BN_WHISPER" },
      kit = "bnWhisperSoundKit", file = "bnWhisperSound" },
    { label = "Guild", events = { "CHAT_MSG_GUILD" }, kit = "guildSoundKit", file = "guildSound" },
    { label = "Officer", events = { "CHAT_MSG_OFFICER" }, kit = "officerSoundKit", file = "officerSound" },
    { label = "Party", events = { "CHAT_MSG_PARTY" }, kit = "partySoundKit", file = "partySound" },
    { label = "Party leader", events = { "CHAT_MSG_PARTY_LEADER" },
      kit = "partyLeaderSoundKit", file = "partyLeaderSound" },
    { label = "Raid", events = { "CHAT_MSG_RAID" }, kit = "raidSoundKit", file = "raidSound" },
    { label = "Raid leader", events = { "CHAT_MSG_RAID_LEADER" },
      kit = "raidLeaderSoundKit", file = "raidLeaderSound" },
    { label = "Instance", events = { "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" },
      kit = "instanceSoundKit", file = "instanceSound" },
}
local soundRules = {}
for index = 2, #NS.ChatSoundChannels do
    local channel = NS.ChatSoundChannels[index]
    local name = NS.Text(channel.label)
    soundRules[#soundRules + 1] = B.Number(channel.kit, NS.Text("%s sound"):format(name), 0, 0, 1000000)
    soundRules[#soundRules + 1] = B.String(channel.file, NS.Text("%s custom sound file"):format(name), "", 240)
end
B.Section(id, "sounds", "Channel sounds", soundRules)
B.Section(id, "highlight", "Keyword highlight", {
    B.Bool("highlightKeywords", "Highlight keywords in chat messages", false),
    B.String("highlightWords", "Words to highlight", "", 256),
    B.Bool("highlightOwnName", "Also highlight my character name", false),
    B.Color("highlightColor", "Highlight color", "ffd100"),
})
-- Where a speech bubble's text came from. Blizzard switches nearby, party
-- and raid bubbles separately (chatBubbles, chatBubblesParty,
-- chatBubblesRaid); yells, creature speech and emotes show with the nearby
-- ones. Chat's Bubbles.lua styles a bubble for the source whose chat event
-- carried its text; `edge` is that chat type's default color, the source's
-- own border.
NS.ChatBubbleSources = {
    { key = "Nearby", label = "Nearby speech", edge = "ffffff", events = { "CHAT_MSG_SAY" } },
    { key = "Yell", label = "Yells", edge = "ff4040", events = { "CHAT_MSG_YELL" } },
    { key = "Party", label = "Party members", edge = "aaaaff",
      events = { "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" } },
    { key = "Raid", label = "Raid members", edge = "ff7f00",
      events = { "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER" } },
    { key = "Creature", label = "Creatures", edge = "ffff9f",
      events = { "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_PARTY" } },
    { key = "Emote", label = "Emotes", edge = "ff8040",
      events = { "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE", "CHAT_MSG_MONSTER_EMOTE" } },
}
B.Section(id, "bubbles", "Speech bubbles", {
    B.Bool("styleBubbles", "MSUF look for bubbles outside instances", false),
    B.Bool("hideInstanceBubbles", "Turn speech bubbles off inside instances", false),
    B.Font("bubbleFont", "Bubble font"),
    B.Number("bubbleFontSize", "Bubble text size", 14, 8, 30),
    B.Color("bubbleTextColor", "Bubble text color", "ffffff"),
    B.Color("bubbleBackground", "Bubble background color", "101010"),
    B.Number("bubbleAlpha", "Bubble background opacity (%)", 80, 0, 100),
    B.Color("bubbleBorder", "Bubble border color", "575b58"),
    B.Number("bubblePadding", "Space around bubble text", 8, 0, 24),
    B.Number("bubbleMaxWidth", "Widest bubble text", 300, 80, 600),
})
NativeTextStyle("bubble", "bubbles", "Speech bubbles", "styleBubbles")
-- Per source: keep Blizzard's look or the MSUF one, either the shared look
-- above or the source's own font, size, colors, spacing and width. Labels
-- translate their format and the source name.
for _, source in ipairs(NS.ChatBubbleSources) do
    local key, label = source.key, NS.Text(source.label)
    local function Label(format) return NS.Text(format):format(label) end
    local rules = {
        B.Bool("bubbleStyle" .. key, Label("%s: MSUF bubble look"), true),
        B.Bool("bubbleOwn" .. key, Label("%s: own bubble look"), false),
        B.Font("bubbleFont" .. key, Label("%s: bubble font")),
        B.Number("bubbleSize" .. key, Label("%s: bubble text size"), 14, 8, 30),
        B.Color("bubbleText" .. key, Label("%s: bubble text color"), "ffffff"),
        B.Color("bubbleFill" .. key, Label("%s: bubble background color"), "101010"),
        B.Number("bubbleOpacity" .. key, Label("%s: bubble background opacity (%%)"), 80, 0, 100),
        B.Color("bubbleEdge" .. key, Label("%s: bubble border color"), source.edge),
        B.Number("bubblePad" .. key, Label("%s: space around bubble text"), 8, 0, 24),
        B.Number("bubbleWidth" .. key, Label("%s: widest bubble text"), 300, 80, 600),
    }
    -- The MSUF look needs the bubble styling on, the own look needs the MSUF
    -- look, and each part of it (the rules after the two switches) the own look.
    rules[1].enableKey = "styleBubbles"
    rules[2].enableKey = rules[1].key
    for index = 3, #rules do rules[index].enableKey = rules[2].key end
    for _, rule in ipairs(rules) do B.Add(id, rule, "bubbles") end
    NativeTextStyle("bubble" .. key, "bubbles", nil, rules[2].key)
end
local textRules = NS.SuiteCatalog[id].rules
textRules.timestampFormat.placeholder = "[%H:%M]"
textRules.spamChannels.placeholder = "Trade, General"
textRules.channelShortcuts.placeholder = "Trade=T; General=G"
textRules.highlightWords.placeholder = "raid, boss, tank"
for _, channel in ipairs(NS.ChatSoundChannels) do
    textRules[channel.file].placeholder = "Interface\\AddOns\\MyMedia\\notice.ogg"
end
-- Settings that act only while their switch is on stay greyed out until then
-- (the menu only; stored values never change).
textRules.windowWidth.enableKey = "lockWindowSize"
textRules.windowHeight.enableKey = "lockWindowSize"
textRules.windowX.enableKey = "lockWindowPosition"
textRules.windowY.enableKey = "lockWindowPosition"
textRules.historyLines.enableKey = "saveHistory"
textRules.timestampFormat.enableKey = "allTimestamps"
textRules.copyOnTimestamp.enableKey = "allTimestamps"
for _, key in ipairs({ "historyWhispers", "historyPublic", "historyGroup", "historyGuild", "historySystem" }) do
    textRules[key].enableKey = "saveHistory"
end
for _, key in ipairs({ "whisperBody", "whisperSeconds", "whisperX", "whisperY" }) do
    textRules[key].enableKey = "whisperToast"
end
textRules.rollDrops.enableKey = "rollResults"
textRules.sidebarTravel.enableKey = "sidebarPanel"
textRules.sidebarTravel.hidden = NS.Client.isForever -- no dungeon portals there (Chat Sidebar.lua)
textRules.sidebarGear.enableKey = "sidebarPanel"
textRules.historyConversations.enableKey = "historyWhispers"
for _, key in ipairs({ "spamRepeatSeconds", "spamChannels" }) do
    textRules[key].enableKey = "spamFilter"
end
textRules.copyButtonX.enableKey = "copyMessages"
textRules.copyButtonY.enableKey = "copyMessages"
textRules.channelShortcuts.enableKey = "shortenChannels"
-- The sidebar settings shape the MSUF sidebar only; hiding Blizzard's buttons
-- works without it. The input colors paint the MSUF input background.
for _, key in ipairs({ "sidebarSide", "sidebarColor", "sidebarAlpha", "sidebarGap", "scrollButtonPlace",
    "sidebarWidth", "sidebarClassColor" }) do
    textRules[key].enableKey = "sidebarPanel"
end
textRules.toolbarLocked.enableKey = "headerToolbar"
textRules.toolbarHoverOnly.enableKey = "headerToolbar"
textRules.separateHeader.enableKey = "headerToolbar"
textRules.inputColor.enableKey = "inputPanel"
textRules.inputAlpha.enableKey = "inputPanel"
-- The tab strip gap, and the individual tab backgrounds with their parts, need the dark tab strip.
textRules.tabPanelGap.enableKey = "tabPanel"
textRules.headerClock24Hour.enableKey = "headerClock"
textRules.headerClockLocalTime.enableKey = "headerClock"
textRules.tabIndividualPanels.enableKey = "tabPanel"
for _, key in ipairs({ "tabActiveBackground", "tabInactiveBackground", "tabActiveAlpha", "tabInactiveAlpha",
    "tabBorderSize", "tabActiveBorder", "tabInactiveBorder" }) do
    textRules[key].enableKey = "tabIndividualPanels"
end
for _, key in ipairs({ "bubbleFont", "bubbleFontSize", "bubbleTextColor", "bubbleBackground", "bubbleAlpha",
    "bubbleBorder", "bubblePadding", "bubbleMaxWidth" }) do
    textRules[key].enableKey = "styleBubbles"
end
textRules.messageTimeVisible.enableKey = "messageFading"
textRules.messageFadeDuration.enableKey = "messageFading"
for _, key in ipairs({ "highlightWords", "highlightOwnName", "highlightColor" }) do
    textRules[key].enableKey = "highlightKeywords"
end
textRules.font.defaultLabel = "MSUF global font (default)"
textRules.tabFont.defaultLabel = "MSUF global font (default)"

-- The editor runs the same literal matcher against a private sample before activation.
local PHRASE_LIMIT, MESSAGE_LIMIT = 32, 2048
local function FoldLetter(letter)
    return "[" .. letter:lower() .. letter:upper() .. "]"
end

function NS.CompileChatPhrases(source)
    local phrases, seen = {}, {}
    for entry in source:gmatch("[^;\r\n]+") do
        local phrase = entry:match("^%s*(.-)%s*$")
        local key = phrase:lower()
        if phrase ~= "" and #phrase <= MESSAGE_LIMIT and not seen[key] then
            -- Escape pattern punctuation first and fold only ASCII letters.
            -- The incoming text stays untouched, including multibyte letters.
            local pattern = phrase:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("[A-Za-z]", FoldLetter)
            phrases[#phrases + 1] = pattern
            seen[key] = true
            if #phrases == PHRASE_LIMIT then break end
        end
    end
    return phrases
end

function NS.TestChatPhrases(source, sample)
    if #sample > MESSAGE_LIMIT then return end
    for _, pattern in ipairs(NS.CompileChatPhrases(source)) do
        local first, last = sample:find(pattern)
        if first then return sample:sub(first, last) end
    end
end
