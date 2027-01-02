local _, P = ...
-- Speech bubbles and the whisper messenger in the Chat preview (pattern v2:
-- every element that is on is in the preview, its sizes edited by grips).
-- Two more views beside the chat window, picked in the shared preview toolbar
-- (Menu/PreviewToolbar.lua: Chat window | Speech bubbles | Whisper messenger;
-- a view's button shows only while it is on, the switch only with two views)
-- or by selecting one of their parts. Preview-only replicas of the runtime looks:
--   bubbles   MSUF_Suite_Chat/Bubbles.lua Paint: every source with the MSUF
--             look, in its own look or the shared one (font, text size and
--             color, fill and opacity, 1 px edge, padding; the text wraps at
--             its width)
--   messenger MSUF_Suite_Chat/MessengerWindow.lua: the window at its width
--             and height with heading, conversation list, text size and the
--             reply line
-- A click on a bubble selects the Speech bubbles part, on the messenger the
-- Whisper messenger part; empty canvas selects the view's own part.
local Extras, ID, MESSENGER = {}, "chat", "chatMessenger"
P.ChatPreviewExtras = Extras
local Tr = P.Tr
local GAP, FIT = 10, 216
local VIEWS = { { id = "chat", label = "Chat window" }, { id = "bubbles", label = "Speech bubbles" },
    { id = "messenger", label = "Whisper messenger" } }
local PART = { chat = "chat", bubbles = "bubbles", messenger = "messenger" }
local SHARED = { font = "bubbleFont", size = "bubbleFontSize", text = "bubbleTextColor", fill = "bubbleBackground",
    opacity = "bubbleAlpha", edge = "bubbleBorder", pad = "bubblePadding", width = "bubbleMaxWidth" }
local OWN = { font = "bubbleFont", size = "bubbleSize", text = "bubbleText", fill = "bubbleFill",
    opacity = "bubbleOpacity", edge = "bubbleEdge", pad = "bubblePad", width = "bubbleWidth" }
-- MessengerWindow.lua: list width, header, input height, padding, tab height.
local LIST, HEADER, INPUT, PAD, TAB = 140, 58, 24, 12, 20

local function Get(key) return P.PreviewValue(ID, key) end

function Extras.Sources() return P.Suite.ChatBubbleSources end
-- A bubble handle covers its text box; its text is this FontString (font grips, size fields).
Extras.fontRegions = setmetatable({}, { __mode = "k" })

-- The view a part lives in.
function Extras.ViewOf(partKey)
    if partKey == "bubbles" then return "bubbles" end
    if partKey == "messenger" then return "messenger" end
    return "chat"
end

-- Whether a view has something to show (only what is on).
function Extras.Available(view)
    if view == "bubbles" then
        if not Get("styleBubbles") then return false end
        for _, source in ipairs(Extras.Sources()) do
            if Get("bubbleStyle" .. source.key) then return true end
        end
        return false
    end
    if view == "messenger" then return P.Available(MESSENGER) == true and P.Get(MESSENGER, "enabled") == true end
    return true
end

-- A source's look value: its own while "own bubble look" is on, else the shared one.
function Extras.Look(source, part)
    if Get("bubbleOwn" .. source.key) then return Get(OWN[part] .. source.key), OWN[part] .. source.key end
    return Get(SHARED[part]), SHARED[part]
end

local function Fill(owner, layer)
    local texture = owner:CreateTexture(nil, layer)
    texture:SetColorTexture(1, 1, 1, 1)
    return texture
end

local function Tint(texture, hex, alpha)
    local r, g, b = P.Suite.RGB(hex)
    texture:SetColorTexture(r, g, b, alpha or 1)
end

local function Edges(owner, around)
    local edges = {}
    for index = 1, 4 do
        local edge = Fill(owner, "BORDER")
        local side = ({ "TOP", "BOTTOM", "LEFT", "RIGHT" })[index]
        if index <= 2 then
            edge:SetPoint(side .. "LEFT", around, side .. "LEFT")
            edge:SetPoint(side .. "RIGHT", around, side .. "RIGHT")
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side, around, "TOP" .. side)
            edge:SetPoint("BOTTOM" .. side, around, "BOTTOM" .. side)
            edge:SetWidth(1)
        end
        edges[index] = edge
    end
    return edges
end

------------------------------------------------------------------ bubbles
local function NewBubble(ui, stage, source)
    local bubble = { source = source, box = CreateFrame("Frame", nil, stage) }
    bubble.fill = Fill(bubble.box, "BACKGROUND")
    bubble.edges = Edges(bubble.box, bubble.fill)
    bubble.body = CreateFrame("Frame", nil, bubble.box)
    bubble.text = bubble.body:CreateFontString(nil, "OVERLAY", "ChatBubbleFont")
    bubble.nativeFont = P.Suite.PublicText(bubble.text:GetFont())
    bubble.text:SetPoint("TOPLEFT", bubble.body, "TOPLEFT", 0, 0)
    bubble.text:SetJustifyH("LEFT")
    -- Longer than the widest bubble text, so the width shows how the text wraps.
    bubble.text:SetText(Tr("Meet me at the bank, the raid starts in ten minutes. Bring flasks, food and repair before the first pull."))
    bubble.handle = ui.addHandle(ui, bubble.body, { id = "bubble" .. source.key, control = "bubbleWidth" .. source.key,
        section = "bubbles", label = source.label }, 3)
    Extras.fontRegions[bubble.handle] = bubble.text
    return bubble
end

local BUBBLE_OUTLINES = { false, "OUTLINE", "THICKOUTLINE", "" }
local function PaintBubble(bubble, y, c)
    local source = bubble.source
    local font = P.Suite.ResolveChatFont(Extras.Look(source, "font")) or bubble.nativeFont or P.Suite.GlobalFontPath()
    local text, width = bubble.text, Extras.Look(source, "width")
    local prefix = Get("bubbleOwn" .. source.key) and ("bubble" .. source.key) or "bubble"
    P.S.SetStyledFont(text, font, Extras.Look(source, "size"), BUBBLE_OUTLINES[Get(prefix .. "Outline")] or "",
        Get(prefix .. "Rendering"), Get(prefix .. "Shadow") == 2, Get(prefix .. "ShadowOpacity"), Get(prefix .. "ShadowDistance"))
    local r, g, b = P.Suite.RGB(Extras.Look(source, "text"))
    text:SetTextColor(r, g, b, 1)
    text:SetWidth(width)
    local natural = text:GetUnboundedStringWidth()
    local shown = math.max(1, math.min(width, math.ceil(natural)))
    text:SetWidth(shown)
    local height = math.max(1, math.ceil(text:GetStringHeight() or 14))
    local pad = Extras.Look(source, "pad")
    bubble.body:SetSize(shown, height)
    bubble.box:SetSize(shown + 2 * pad, height + 2 * pad)
    bubble.box:ClearAllPoints()
    bubble.box:SetPoint("TOPLEFT", bubble.box:GetParent(), "TOPLEFT", GAP, -y)
    bubble.body:ClearAllPoints()
    bubble.body:SetPoint("TOPLEFT", bubble.box, "TOPLEFT", pad, -pad)
    bubble.fill:ClearAllPoints()
    bubble.fill:SetPoint("TOPLEFT", bubble.body, "TOPLEFT", -pad, pad)
    bubble.fill:SetPoint("BOTTOMRIGHT", bubble.body, "BOTTOMRIGHT", pad, -pad)
    local fill, alpha, edge = Extras.Look(source, "fill"), Extras.Look(source, "opacity") / 100, Extras.Look(source, "edge")
    if P.PreviewCanvas.Runtime("MSUF_Suite_Chat", "ChatPaintPreviewBubble") then
        P.S.ChatPaintPreviewBubble(bubble.fill, bubble.edges, c, fill, alpha, edge)
    else
        Tint(bubble.fill, fill, alpha)
        for _, line in ipairs(bubble.edges) do Tint(line, edge, 1) end
    end
    return shown + 2 * pad, height + 2 * pad
end

local function PaintBubbles(ui, view)
    local c = P.PreviewConfig(ID, view.stage, Extras.Refresh, ui)
    view.bubbles = view.bubbles or {}
    local y, wide = GAP, 0
    local sample = ui.bubbleSample and not Extras.Available("bubbles")
    for index, source in ipairs(Extras.Sources()) do
        local bubble = view.bubbles[index] or NewBubble(ui, view.stage, source)
        view.bubbles[index] = bubble
        local on = Get("styleBubbles") and Get("bubbleStyle" .. source.key) == true
        local shown = on or sample and index == 1
        bubble.box:SetShown(shown)
        bubble.handle:SetShown(on and ui.view == "bubbles")
        if shown then
            local width, height = PaintBubble(bubble, y, c)
            y, wide = y + height + GAP, math.max(wide, width)
        end
    end
    return wide + 2 * GAP, y
end

------------------------------------------------------------------ messenger
local function Label(owner, text, size)
    local label = owner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetFont(P.Suite.GlobalFontPath(), size or 12, "")
    label:SetText(text)
    label:SetJustifyH("LEFT")
    return label
end

local function BuildMessenger(ui, view)
    local frame = CreateFrame("Frame", nil, view.stage)
    frame:SetPoint("TOPLEFT", view.stage, "TOPLEFT", GAP, -GAP)
    local m = { frame = frame, fill = Fill(frame, "BACKGROUND") }
    m.fill:SetAllPoints(frame)
    m.fill:SetColorTexture(.035, .049, .068, .99)
    for _, edge in ipairs(Edges(frame, frame)) do edge:SetColorTexture(.25, .36, .49, .85) end
    m.heading = Label(frame, "", 14)
    P.SetTranslatedText(m.heading, Tr("Whispers"))
    m.heading:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -14)
    m.tabs = {}
    for index, name in ipairs({ "Kaelith", "Lyria" }) do
        local tab = CreateFrame("Frame", nil, frame)
        tab:SetSize(LIST, TAB)
        tab:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -HEADER - 6 - (index - 1) * (TAB + 2))
        tab.fill = Fill(tab, "BACKGROUND")
        tab.fill:SetAllPoints(tab)
        local marker = Fill(tab, "ARTWORK")
        marker:SetPoint("TOPLEFT")
        marker:SetPoint("BOTTOMLEFT")
        marker:SetWidth(2)
        Tint(marker, "57c7df", index == 1 and 1 or 0)
        Label(tab, name, 12):SetPoint("LEFT", tab, "LEFT", 8, 0)
        m.tabs[index] = tab
    end
    m.text = Label(frame, "")
    m.text:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + LIST + PAD, -HEADER - 6)
    m.input = Fill(frame, "ARTWORK")
    m.input:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + LIST + PAD, PAD)
    m.input:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, PAD)
    m.input:SetHeight(INPUT)
    Tint(m.input, "1a222b", .92)
    m.handle = ui.addHandle(ui, frame, { id = "messenger", control = "chatMessenger:width", section = "messenger",
        label = "Whisper messenger" }, 3)
    m.textHandle = ui.addHandle(ui, m.text, { id = "messengerText", control = "chatMessenger:fontSize",
        section = "messenger", label = "Whisper messenger" }, 4)
    view.messenger = m
    return m
end

local function PaintMessenger(ui, view)
    local m = view.messenger or BuildMessenger(ui, view)
    local width, height = P.Get(MESSENGER, "width"), P.Get(MESSENGER, "height")
    m.frame:SetSize(width, height)
    local c = P.PreviewConfig(ID, view.stage, Extras.Refresh, ui)
    local ready = P.PreviewCanvas.Runtime("MSUF_Suite_Chat", "ChatPaintPreviewMessengerTab")
    for index, tab in ipairs(m.tabs) do
        local hex = index == 1 and "2a3a4a" or "1a222b"
        if ready then P.S.ChatPaintPreviewMessengerTab(tab.fill, TAB, c, hex, 92) else Tint(tab.fill, hex, .92) end
    end
    local settings = P.PreviewConfig(MESSENGER, view.stage, Extras.Refresh, ui)
    P.S.SetStyledFont(m.text, P.S.ResolveFont(settings.font), settings.fontSize, P.Suite.PrefixedTextArgs(settings, "font"))
    m.text:SetTextColor(P.Suite.RGB(settings.textColor))
    m.text:SetWidth(math.max(1, width - LIST - 3 * PAD))
    P.SetTranslatedText(m.text, P.ChatPreviewText.Whisper())
    m.handle:SetShown(ui.view == "messenger")
    m.textHandle:SetShown(ui.view == "messenger")
    m.textHandle:ClearAllPoints()
    m.textHandle:SetAllPoints(m.text)
    return width + 2 * GAP, height + 2 * GAP
end

------------------------------------------------------------------ views
local function Stage(ui)
    local view = { stage = CreateFrame("Frame", nil, ui.canvas) }
    view.stage:SetPoint("TOP", ui.viewport, "TOP", 0, 0)
    view.stage:Hide()
    return view
end

-- Fits a view's stage into the canvas (as the chat window's stage).
local function Fit(ui, view, width, height)
    local available = ui.fitHeight or FIT
    local fit = math.min(2, (ui.width - 24) / math.max(1, width), available / math.max(1, height))
    local scale = ui.zoom:Scale(fit)
    local viewHeight = math.max(40, math.min(available, height * scale))
    ui.viewport:SetHeight(viewHeight)
    if ui.zoom.input then
        -- Top anchor. Keep a strip of the sample reachable while allowing free pans on both axes.
        ui.zoom.input:Bounds(math.max(0, (width * scale + ui.width) / 2 - 24), 24 - viewHeight, math.max(0, height * scale - 24))
    end
    view.stage:SetScale(scale)
    view.stage:SetSize(width, height)
    view.stage:ClearAllPoints()
    P.PreviewCanvas.Anchor(ui.zoom, view.stage, "TOP", ui.viewport, "TOP", 0, 0, scale)
end

-- The canvas sits under the toolbar while it shows.
local function PlaceViewport(ui, height)
    ui.viewport:ClearAllPoints()
    local top = (height > 0 and -8 - height - P.PreviewToolbar.BELOW or -8) - P.PreviewGroup.ROW
    ui.viewport:SetPoint("TOPLEFT", ui.header, "TOPLEFT", 8, top)
end

local function PaintToolbar(ui)
    local bar = ui.previewToolbar
    if bar.rowWidth ~= ui.width then bar:Layout(ui.width) end
    bar:Refresh()
end

function Extras.Build(ui)
    ui.view, ui.views = "chat", { bubbles = Stage(ui), messenger = Stage(ui) }
    ui.zoom = P.PreviewToolbar.NewZoom(function() if ui.runtimeRefresh then ui.runtimeRefresh() end end)
    -- The view onto a picked part (ChatEditorPreview A.Focus) pans inside the clipping canvas; Escape ends it first.
    P.PreviewToolbar.EscapeFits(ui.kit.opts, ui.zoom)
    local bar = P.PreviewToolbar.New(ui.header, {
        quietViews = true, actions = ui.zoom.actions, views = VIEWS, view = function() return ui.view end, viewShown = Extras.Available,
        setView = function(view) Extras.Show(ui, view, true) end,
        onHeight = function(height) PlaceViewport(ui, height) end,
    })
    bar:SetPoint("TOPLEFT", ui.header, "TOPLEFT", 8, -8)
    ui.previewToolbar = bar
end

-- The handles of a view that is not shown take no clicks and no selection.
local function HideHandles(view)
    for _, bubble in ipairs(view.bubbles or {}) do bubble.handle:Hide() end
    if view.messenger then
        view.messenger.handle:Hide()
        view.messenger.textHandle:Hide()
    end
end

-- The dedicated tab also shows a read-only sample while bubble styling is off.
local function CanShow(ui, view)
    return view == "bubbles" and ui.bubbleSample or Extras.Available(view)
end

-- Paints the shown view (after every chat repaint); the others stay as they were.
function Extras.Refresh(ui)
    if not ui.views then return end
    if not CanShow(ui, ui.view) then
        -- Its feature was turned off: back to the chat window, painted at once.
        ui.view = "chat"
        P.ChatPreview.Select(ui, nil, true)
        ui.repaintChat = true
    end
    for key, view in pairs(ui.views) do
        view.stage:SetShown(ui.view == key)
        if ui.view == key then
            local width, height
            if key == "bubbles" then width, height = PaintBubbles(ui, view) else width, height = PaintMessenger(ui, view) end
            Fit(ui, view, width, height)
        else
            HideHandles(view)
        end
    end
    ui.stage:SetShown(ui.view == "chat")
    if ui.view == "chat" and ui.canvasHeight then ui.viewport:SetHeight(ui.canvasHeight) end
    PaintToolbar(ui)
    if ui.repaintChat and ui.runtimeRefresh and not ui.repaintingChat then
        ui.repaintChat, ui.repaintingChat = nil, true
        -- A part's zoom ended with its view: Fit repaints.
        if not P.PreviewToolbar.FitPart(ui.zoom) then ui.runtimeRefresh() end
        ui.repaintingChat = nil
    end
end

-- Switches the view; select: also select the view's own part (toolbar click).
function Extras.Show(ui, view, select)
    if P.Combat() or not CanShow(ui, view) then return false end
    local changed = ui.view ~= view
    ui.view = view
    if changed then
        -- Another view ends a part's zoom (its pan belongs to the view it was picked in).
        P.PreviewToolbar.FitPart(ui.zoom)
        P.ChatPreview.Select(ui, nil, true)
        Extras.Refresh(ui)
        -- The chat window skipped its paints while hidden: paint it now.
        if view == "chat" and ui.runtimeRefresh then ui.runtimeRefresh() end
        -- The chat window's live samples pause while another view shows.
        P.ChatPreviewMotion.Refresh(ui)
    end
    if select and ui.onView then ui.onView(PART[view]) end
    return true
end

-- The part an empty canvas click selects in the shown view.
function Extras.ViewPart(ui) return PART[ui.view or "chat"] end
