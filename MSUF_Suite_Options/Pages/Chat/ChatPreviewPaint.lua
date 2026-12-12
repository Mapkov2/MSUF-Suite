local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Paint, ID = {}, "chat"
P.ChatPreviewPaint = Paint

-- The sample lines as the game draws them (ChatPreviewText.lua).
local function SampleText() return P.ChatPreviewText.Lines(P.S.Config(ID)) end

function Paint.Build(ui)
    function Paint.EnsureTabs(ui)
        local parts = ui.parts
        for index = #parts.tabs + 1, parts.nativeTabCount or 2 do
            local tab = CreateFrame("Frame", nil, parts.tabGroup)
            tab.Text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            tab.Text:SetText(P.Tr("General"))
            parts.tabs[index] = tab
            ui.addHandle(ui, tab, ui.targets.tab.spec, 5)
        end
    end
    local function Font(owner, template, text)
        local label = owner:CreateFontString(nil, "OVERLAY", template)
        label:SetText(P.Tr(text))
        return label
    end

    local sample = CreateFrame("Frame", nil, ui.stage)
    sample:SetSize(420, 180)
    local parts = { sample = sample, settings = {}, tabs = {}, icons = {}, width = 420 }
    ui.parts, ui.ctx.chatPreview = parts, parts
    parts.tabGroup = CreateFrame("Frame", nil, ui.stage)
    for index, label in ipairs({ "General", "Party" }) do
        local tab = CreateFrame("Frame", nil, parts.tabGroup)
        tab.Text = Font(tab, "GameFontNormalSmall", label)
        tab.Text:SetPoint("CENTER")
        parts.tabs[index] = tab
    end
    parts.label, parts.otherTab = parts.tabs[1].Text, parts.tabs[2].Text
    parts.textClip = CreateFrame("Frame", nil, sample)
    parts.textClip:SetAllPoints(sample)
    parts.textClip:SetClipsChildren(true)
    parts.messageLines = {}
    for index = 1, 3 do
        local line = Font(parts.textClip, "GameFontHighlightSmall", "")
        line:SetJustifyH("LEFT")
        parts.messageLines[index] = line
    end
    parts.lines = parts.messageLines[1]
    parts.lines:SetPoint("BOTTOMLEFT", sample, "BOTTOMLEFT", 0, 0)
    parts.text = SampleText()
    parts.sidebar = CreateFrame("Frame", nil, ui.stage)
    for index = 1, 5 do
        local icon = PixelLayoutRegion(CreateFrame("Button", nil, parts.sidebar))
        icon:SetSize(24, 24)
        parts.icons[index] = icon
    end
    parts.input = CreateFrame("Frame", nil, sample)
    parts.prompt = Font(parts.input, "GameFontHighlightSmall", "Say:")
    parts.prompt:SetPoint("LEFT", 15, 0)
    parts.copy = PixelLayoutRegion(CreateFrame("Button", nil, sample))
    parts.copy:SetSize(46, 19)
    parts.copy.label = Font(parts.copy, "GameFontNormalSmall", "Copy")
    parts.copy.label:SetPoint("CENTER")
    local fonts = {}
    fonts.tab, fonts.tabSize, fonts.tabFlags = parts.label:GetFont()
    fonts.message, fonts.messageSize, fonts.messageFlags = parts.lines:GetFont()
    local _, _, _, alpha = parts.lines:GetShadowColor()
    fonts.shadowAlpha, fonts.shadowX = alpha or 0, parts.lines:GetShadowOffset() or 1
    parts.fonts = fonts
end

-- Anchor the hit to its own line so it follows the shared text offset.
-- Its rectangle is clipped to the painted area inside the chat window.
function Paint.AnchorMessage(handle)
    local line, sample = handle.region, handle:GetParent()
    local _, _, _, alpha = line:GetTextColor()
    local x, y, width, height = line:GetRect()
    local sx, sy, sw, sh = sample:GetRect()
    local visible, Finite = false, P.Suite.Finite
    if line:IsShown() and Finite(alpha) and alpha > 0
        and Finite(x) and Finite(y) and Finite(width) and Finite(height)
        and Finite(sx) and Finite(sy) and Finite(sw) and Finite(sh) then
        local wrapped, textHeight = line:GetWrappedWidth(), line:GetStringHeight()
        if Finite(wrapped) and Finite(textHeight) then
            local left, top = math.max(x, sx), math.min(y + height, sy + sh)
            local right = math.min(x + math.min(width, wrapped), sx + sw)
            local bottom = math.max(y + height - math.min(height, textHeight), sy)
            if right > left and top > bottom then
                handle:ClearAllPoints()
                handle:SetPoint("TOPLEFT", line, "TOPLEFT", left - x, top - y - height)
                handle:SetSize(right - left, top - bottom)
                visible = true
            end
        end
    end
    -- Keep an inert selection target for exact X/Y search even if all text is clipped.
    handle.hitVisible = visible
    handle:EnableMouse(visible)
end

-- Paint at the native font size. Zoom the complete measured window, including its tabs, input and sidebar.
function Paint.Fit(ui, width, height)
    local available = ui.fitHeight or 216
    local fit = math.min(2, math.max(1, ui.width - 24) / width, available / height)
    local scale = ui.zoom and ui.zoom:Scale(fit) or math.min(1, fit)
    ui.stage:SetScale(scale)
    -- The view onto a picked part moves the stage by the zoom's pan (canvas units, the canvas clips it).
    local zoom = ui.zoom
    ui.stage:ClearAllPoints()
    ui.stage:SetPoint("CENTER", ui.viewport, "CENTER", (zoom and zoom.x or 0) / scale, (zoom and zoom.y or 0) / scale)
    ui.canvasHeight = math.max(1, math.min(available, height * scale))
    ui.viewport:SetHeight(ui.canvasHeight)
end

-- The window alone on the stage: its size with the tab, input and sidebar room, the window at its place in it.
local function Place(ui, width, height, x, y)
    ui.stage:SetSize(width, height)
    ui.parts.sample:ClearAllPoints()
    ui.parts.sample:SetPoint("TOPLEFT", ui.stage, "TOPLEFT", x, y)
end

-- After the measured fit: is the window visibly in the canvas? Not when a measured part lies far from the window
-- (the stage over 3 times the window alone: a native tab or dock read before Blizzard laid it out), when a rect is
-- missing, or when less than half the window (or of the canvas, for a larger window) is inside the canvas.
-- The layout is judged without the zoom's pan: a picked part's pan moves the view, not the layout.
local function Visible(ui, width, height)
    local Finite, sample, canvas, zoom = P.Suite.Finite, ui.parts.sample, ui.canvas, ui.zoom
    if ui.stage:GetWidth() > 3 * width or ui.stage:GetHeight() > 3 * height then return false end
    local x, y, w, h = sample:GetRect()
    local cx, cy, cw, ch = canvas:GetRect()
    local scale = sample:GetEffectiveScale() / canvas:GetEffectiveScale()
    if not (Finite(x) and Finite(y) and Finite(w) and Finite(h) and Finite(cx) and Finite(cy) and Finite(cw)
        and Finite(ch) and Finite(scale)) then return false end
    x, y, w, h = x * scale - (zoom and zoom.x or 0), y * scale - (zoom and zoom.y or 0), w * scale, h * scale
    return math.min(x + w, cx + cw) - math.max(x, cx) >= math.min(w, cw) / 2
        and math.min(y + h, cy + ch) - math.max(y, cy) >= math.min(h, ch) / 2
end

function Paint.Refresh(ui)
    local parts = ui.parts
    if not parts.sample:IsVisible() then ui.diagPath = "sample not visible" return end
    local config = P.S.Config(ID)
    local changed = P.PreviewCanvas.Changed(parts.settings, config, P.catalog[ID].rules)
    local font = P.Suite.GlobalFontPath()
    local ready = P.PreviewCanvas.Runtime("MSUF_Suite_Chat", "ChatStylePreviewFonts")
    local painter = P.S.ChatPaintMenuPreview -- Optional until the Chat runtime finishes loading.
    local nativeChanged = ready and P.S.ChatPreviewSnapshot(parts)
    if ready then P.S.ChatWatchPreview(ui.viewport, ui.runtimeRefresh, parts.source) end
    if not changed and not nativeChanged and parts.fontPath == font and parts.fontReady == ready and parts.viewWidth == ui.width
        and parts.painter == painter and parts.fitHeight == ui.fitHeight and parts.zoomScale == (ui.zoom and ui.zoom.selected) then
        ui.diagPath = "cached"
        return
    end
    parts.fontPath, parts.fontReady, parts.viewWidth = font, ready, ui.width
    parts.painter, parts.fitHeight, parts.zoomScale = painter, ui.fitHeight, ui.zoom and ui.zoom.selected
    local width = config.lockWindowSize and config.windowWidth or parts.nativeWidth or 420
    local height = config.lockWindowSize and config.windowHeight or parts.nativeHeight or 180
    local side = config.sidebarPanel and config.sidebarWidth or 0
    local top = config.tabHeight + config.tabPanelGap + (config.inputTop and math.max(26, config.inputHeight) or 0) + 12
    local bottom = config.inputTop and 12 or math.max(26, config.inputHeight) + 12
    local nativeScale = parts.nativeScale or 1
    local totalWidth = width * nativeScale + side + 2 * config.padding
    local totalHeight = (height + top + bottom) * nativeScale
    local x = (config.padding + (config.sidebarSide == 1 and side or 0)) / nativeScale
    parts.sample:SetScale(nativeScale)
    Place(ui, totalWidth, totalHeight, x, -top)
    parts.sample:SetSize(width, height)
    for _, line in ipairs(parts.messageLines) do line:SetWidth(width) end
    parts.width = width
    parts.text = SampleText()
    Paint.EnsureTabs(ui)
    if ready then P.S.ChatStylePreviewFonts(parts, parts.fonts, config) end
    if painter then
        painter(parts, config)
        P.ChatPreviewText.Apply(ui, config)
        -- No laid-out sample to measure yet: not done, so the next show or resize paints and fits again.
        local fitted = P.S.ChatFitPreview(ui)
        if not fitted then parts.painter = nil end
        if fitted and Visible(ui, totalWidth, totalHeight) then ui.diagPath = "fitted" return end
        -- Not visibly in the canvas: the window alone, so the player always sees the window.
        Place(ui, totalWidth, totalHeight, x, -top)
    end
    ui.diagPath = ("%s %.0fx%.0f"):format(painter and (parts.painter and "fallback" or "unmeasured") or "no painter", totalWidth, totalHeight)
    Paint.Fit(ui, totalWidth, totalHeight)
end

-- shortcut: on-screen diagnosis of the empty chat preview on the owner's client (2026-12-11), remove with its three
-- callers (ChatPreview.lua Refresh, ChatEditorPreview.lua canvas click) once the cause is fixed.
local function Num(value) return type(value) == "number" and ("%.2f"):format(value) or tostring(value) end
local function Ask(region, method)
    if region[method] then return region[method](region) end
end
local function State(name, region)
    if not region then return name .. " none" end
    local x, y, w, h = Ask(region, "GetRect")
    return ("%s shown %s/%s alpha %s/%s scale %s/%s rect %s,%s %sx%s"):format(name, tostring(Ask(region, "IsShown")),
        tostring(Ask(region, "IsVisible")), Num(Ask(region, "GetAlpha")), Num(Ask(region, "GetEffectiveAlpha")),
        Num(Ask(region, "GetScale")), Num(Ask(region, "GetEffectiveScale")), Num(x), Num(y), Num(w), Num(h))
end
function Paint.Diag(ui, why)
    local text, parts, zoom, live = ui.diag, ui.parts, ui.zoom or {}, ui.liveState
    if not text then
        local holder = CreateFrame("Frame", nil, ui.header)
        holder:SetAllPoints(ui.header)
        holder:SetFrameLevel(ui.header:GetFrameLevel() + 60)
        text = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 8, 8)
        text:SetJustifyH("LEFT")
        text:SetTextColor(1, .85, .2)
        ui.diag, ui.diagCount = text, 0
    end
    ui.diagCount = ui.diagCount + 1
    text:SetWidth(math.max(200, ui.width - 16))
    text:SetText(table.concat({
        ("diag #%d %s | paint: %s | view %s combat %s/%s gate %s/%s"):format(ui.diagCount, why, tostring(ui.diagPath), tostring(ui.view),
            tostring(ui.inCombat), tostring(P.Combat()), tostring(ui.header:IsVisible()), tostring(ui.ctx.wrapper:IsVisible())),
        ("width %s fitHeight %s canvasHeight %s zoom %s fit %s selected %s part %s pan %s,%s"):format(Num(ui.width), Num(ui.fitHeight),
            Num(ui.canvasHeight), Num(zoom.current), Num(zoom.fit), tostring(zoom.selected), tostring(zoom.part), Num(zoom.x), Num(zoom.y)),
        State("sample", parts.sample), State("stage", ui.stage), State("canvas", ui.canvas), State("viewport", ui.viewport),
        State("header", ui.header), State("textClip", parts.textClip), State("panel", parts.visual and parts.visual.panel),
        ("native scale %s size %sx%s dock %s,%s scale %s tabs %s | painter %s ready %s | live %s"):format(Num(parts.nativeScale),
            Num(parts.nativeWidth), Num(parts.nativeHeight), Num(parts.dockX), Num(parts.dockY), Num(parts.dockScale),
            tostring(parts.nativeTabCount), tostring(parts.painter ~= nil), tostring(parts.fontReady),
            live and ("idle %s lines %s chrome %s"):format(Num(live.idle), Num(live.lines), Num(live.chrome)) or "none"),
    }, "\n"))
end
