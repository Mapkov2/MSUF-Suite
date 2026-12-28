local _, P = ...
-- The Looks tab of the Chat page (Menu/LookPage.lua): the look cards and the "Handy extras" chips. A card writes
-- the look choice and its preset's values (the catalog look's visualKeys), exactly what choosing it in the old
-- "Style preset" list wrote. Its picture is a small chat window painted by the runtime's own preview painter
-- (MSUF_Suite_Chat/Preview.lua S.ChatPaintMenuPreview) on regions made like the page preview's
-- (ChatPreviewPaint.NewParts). The chat has its own "Blizzard Classic" look, so no setup preset is read.
-- Cold path only: the pictures paint while the tab shows, after a write.
local K = P.PreviewCanvas
local ID = "chat"
local Looks = {}
P.ChatLooks = Looks

-- Card order of the approved picture; additional looks are available in More.
local CARDS = { 2, 1, 5, 6, 7, 8, 9, 10, 3, 11 }
local MINI_W, MINI_H, SAMPLE_W = 222, 130, 184

local function Look() return P.catalog[ID].look end

local keys
function Looks.Keys()
    if not keys then
        local look = Look()
        keys = { look.key }
        for key in pairs(look.visualKeys) do
            if key ~= look.key and P.LookKeyOf(look, key) == look.key then keys[#keys + 1] = key end
        end
        table.sort(keys)
    end
    return keys
end

-- What a card writes: the look choice and the preset's values of the look's own settings (nil: no such preset).
function Looks.Values(choice)
    local look = Look()
    local preset = look.presets[choice]
    if not preset then return nil end
    local values = { [look.key] = choice }
    for key, value in pairs(preset) do
        if P.LookKeyOf(look, key) == look.key then values[key] = value end
    end
    return values
end

function Looks.Cards()
    local choices, cards = P.catalog[ID].rules[Look().key].choices, {}
    for index, choice in ipairs(CARDS) do cards[index] = { key = choice, name = choices[choice] } end
    return cards
end

------------------------------------------------------------------ card pictures
local function BuildMini(frame)
    local mini = CreateFrame("Frame", nil, frame)
    mini:SetSize(MINI_W, MINI_H)
    mini:SetPoint("CENTER")
    local parts = P.ChatPreviewPaint.NewParts(mini, { "General", "Guild", "Trade" }, 4)
    for _, icon in ipairs(parts.icons) do
        icon:EnableMouse(false)
        icon:SetScale(.5)
    end
    for _, line in ipairs(parts.messageLines) do
        line:SetWidth(SAMPLE_W)
        line:SetWordWrap(false)
    end
    parts.width = SAMPLE_W
    mini.parts = parts
    frame.chatMini = mini
    return mini
end

-- The saved settings with the card's values over them.
local function CardConfig(values)
    local config = setmetatable({}, { __index = P.S.Config(ID) })
    for key, value in pairs(values or {}) do config[key] = value end
    -- Keep the look's toolbar, sidebar and tab spacing. The narrow card wraps tools above the tabs.
    config.separateHeader, config.headerClock, config.copyMessages = false, false, false
    config.sidebarWidth, config.sidebarGap = 16, 8
    config.fontSize, config.tabFontSize, config.messageSpacing = 13, 11, 0
    config.tabHeight, config.tabPanelGap, config.padding = 20, 2, 5
    config.inputHeight, config.inputTop, config.inputX, config.inputY = 21, false, 0, 0
    config.inputWidth, config.messageTextX, config.messageTextY = 0, 0, 0
    config.tabX, config.tabY = 0, 0
    config.tabGap, config.tabPadding = math.min(4, config.tabGap or 0), math.min(8, config.tabPadding or 0)
    return config
end

local MESSAGES = table.concat({
    "|cffff9999[4. Trade] |cff689fffCorvin: |cffff9999LF2M Kara|r",
    "|cff40ff40[Guild] |cff40c7ebJainara: |cff40ff40Guide is up|r",
    "|cffaaaaff[Party] |cffff80bfSylvia: |cffaaaaffReady to go|r",
    "|cffff80ffThrynn whispers: Spare flask?|r",
}, "\n")
local TOOLBAR_MESSAGES = MESSAGES:match("^[^\n]+\n(.+)")

function Looks.Paint(_, frame, values)
    if not (K.Runtime("MSUF_Suite_Chat", "ChatStylePreviewFonts") and P.S.ChatPaintMenuPreview) then return end
    local mini = frame.chatMini or BuildMini(frame)
    local parts, c = mini.parts, CardConfig(values)
    local x = (MINI_W - SAMPLE_W) / 2 + (c.sidebarPanel and (c.sidebarSide == 2 and -8 or 8) or 0)
    parts.sample:ClearAllPoints()
    parts.sample:SetPoint("TOPLEFT", mini, "TOPLEFT", x, c.headerToolbar and -50 or -31)
    parts.sample:SetSize(SAMPLE_W, c.headerToolbar and 51 or 70)
    -- A picture never plays the input animation: it is drawn at rest.
    parts.inputAnimationEnabled, parts.inputAnimationDuration = c.animateInput, c.inputAnimationDuration
    parts.pushMessagesEnabled = c.inputPushMessages == true and not c.inputTop
    parts.text = c.headerToolbar and TOOLBAR_MESSAGES or MESSAGES
    P.S.ChatStylePreviewFonts(parts, parts.fonts, c)
    P.S.ChatPaintMenuPreview(parts, c)
    -- Don't let the player's detached icons escape the card or cover the text.
    if parts.sidebar:IsShown() then
        for i, icon in ipairs(parts.icons) do
            if i <= 4 then
                icon:ClearAllPoints()
                icon:SetPoint("TOP", parts.sidebar, "TOP", 0, -6 - (i - 1) * 32)
            else
                icon:Hide()
            end
        end
    end
    local width, height = frame:GetWidth() or 0, frame:GetHeight() or 0
    if width > 0 and height > 0 then mini:SetScale(math.min(width / MINI_W, height / MINI_H, 1.5)) end
end

------------------------------------------------------------------ handy extras
-- Extras keep the chosen look, even when a preset supplies a starting value for the switch.
local function RestoresOtherSettings(key)
    local function Active(other) return key ~= other and P.Get("chatComfort", other) == true end
    return Active("chatWheel") or Active("chatClassColors") or Active("chatArrows") or Active("noChatFade")
        or P.Get("chatComfort", "whisperWindows") ~= 1
end
local function Chip(key, name, module)
    local item = { key = key, name = name }
    if module then
        item.available = function() return P.Available(module) == true end
        if key == "chatArrows" then item.blocked = P.ChatRows.ArrowBlockReason end
        item.get = function()
            return P.Get(module, "enabled") == true and P.Get(module, key) == true and not (item.blocked and item.blocked())
        end
    end
    function item.set(on)
        local label = P.SwitchStepLabel(name, on)
        if module == "chatComfort" and on and not P.Get(module, "enabled") and RestoresOtherSettings(key) then
            return P.Confirm("chat-restore-behavior", P.Tr("Enable Chat behavior with all its saved settings?"), function()
                if P.Combat() or not item.available() or item.blocked and item.blocked() then return end
                P.SetMany(module, { enabled = true, [key] = true }, label)
            end)
        end
        if module and on and key ~= "enabled" then return P.SetMany(module, { enabled = true, [key] = true }, label) end
        return P.SetSingle(module or ID, key, on, label)
    end
    return item
end

function Looks.Extras()
    return { kind = "chips", title = "Handy extras", items = {
        Chip("chatClassColors", "Class colors in names", "chatComfort"),
        Chip("shortenChannels", "Short channel names"),
        Chip("allTimestamps", "Time before messages"),
        Chip("linkURLs", "Links you can copy"),
        Chip("copyMessages", "Copy button"),
        Chip("saveHistory", "Chat history after login"),
        Chip("spamFilter", "Spam filter"),
        Chip("chatArrows", "Arrow keys scroll", "chatComfort"),
        Chip("enabled", "Whisper windows", "chatMessenger"),
    } }
end

-- The LookPage spec of the tab (LOOKS-SEAM.md).
function Looks.Spec()
    return { id = ID, page = "suite_chat", scope = "Chat", columns = 3, extraKey = "allTimestamps",
        stone = true, boldCards = true, before = "Before", moreCards = true, primaryCards = 9, minCardWidth = 176, cardHeight = 146,
        title = "Pick a look for the chat", caption = "Window, tabs and colors. Channels, tabs and size stay.",
        looks = Looks.Cards(), keys = Looks.Keys, values = Looks.Values, paint = Looks.Paint, rows = { Looks.Extras(), P.ShapeRow(ID) } }
end
