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

-- Card order of the approved picture; MSUF Forever stands in the fourth row.
local CARDS = { 2, 1, 5, 6, 7, 8, 9, 10, 3 }
local MINI_W, MINI_H, SAMPLE_W, SAMPLE_H, SAMPLE_X, SAMPLE_Y = 420, 150, 380, 62, 20, -38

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
    parts.sample:SetPoint("TOPLEFT", mini, "TOPLEFT", SAMPLE_X, SAMPLE_Y)
    parts.sample:SetSize(SAMPLE_W, SAMPLE_H)
    for _, line in ipairs(parts.messageLines) do line:SetWidth(SAMPLE_W) end
    parts.width = SAMPLE_W
    mini.parts = parts
    frame.chatMini = mini
    return mini
end

-- The saved settings with the card's values over them.
local function CardConfig(values)
    local config = setmetatable({}, { __index = P.S.Config(ID) })
    for key, value in pairs(values or {}) do config[key] = value end
    return config
end

function Looks.Paint(_, frame, values)
    if not (K.Runtime("MSUF_Suite_Chat", "ChatStylePreviewFonts") and P.S.ChatPaintMenuPreview) then return end
    local mini = frame.chatMini or BuildMini(frame)
    local parts, c = mini.parts, CardConfig(values)
    -- A picture never plays the input animation: it is drawn at rest.
    parts.inputAnimationEnabled, parts.inputAnimationDuration = c.animateInput, c.inputAnimationDuration
    parts.pushMessagesEnabled = c.inputPushMessages == true and not c.inputTop
    parts.text = P.ChatPreviewText.Lines(c)
    P.S.ChatStylePreviewFonts(parts, parts.fonts, c)
    P.S.ChatPaintMenuPreview(parts, c)
    local width, height = frame:GetWidth() or 0, frame:GetHeight() or 0
    if width > 0 and height > 0 then mini:SetScale(math.min(width / MINI_W, height / MINI_H, 1)) end
end

------------------------------------------------------------------ handy extras
-- A chip on another catalog module's switch (Chat behavior, the whisper messenger): ticked while that module and
-- the switch are on; turning it on also turns the module on, in one undo step.
local function ModuleChip(module, key, name)
    return { name = name,
        available = function() return P.Available(module) == true end,
        get = function() return P.Get(module, "enabled") == true and P.Get(module, key) == true end,
        set = function(on)
            if not on then return P.Set(module, key, false) end
            if key == "enabled" then return P.Set(module, key, true) end
            return P.SetMany(module, { enabled = true, [key] = true })
        end }
end

function Looks.Extras()
    return { kind = "chips", title = "Handy extras", items = {
        ModuleChip("chatComfort", "chatClassColors", "Class colors in names"),
        { key = "shortenChannels", name = "Short channel names" },
        { key = "allTimestamps", name = "Time before messages" },
        { key = "linkURLs", name = "Links you can copy" },
        { key = "copyMessages", name = "Copy button" },
        { key = "saveHistory", name = "Chat history after login" },
        { key = "spamFilter", name = "Spam filter" },
        ModuleChip("chatComfort", "chatArrows", "Arrow keys scroll"),
        ModuleChip("chatMessenger", "enabled", "Whisper windows"),
    } }
end

-- The LookPage spec of the tab (LOOKS-SEAM.md).
function Looks.Spec()
    return { id = ID, page = "suite_chat", scope = "Chat", columns = 3,
        title = "Pick a look for the chat", caption = "Window, tabs and colors. Channels, tabs and size stay.",
        looks = Looks.Cards(), keys = Looks.Keys, values = Looks.Values, paint = Looks.Paint, rows = { Looks.Extras() } }
end
