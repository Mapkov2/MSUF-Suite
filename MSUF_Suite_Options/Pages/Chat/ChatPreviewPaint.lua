local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Paint, ID = {}, "chat"
P.ChatPreviewPaint = Paint

-- The sample lines as the game draws them (ChatPreviewText.lua).
local function SampleText(config) return P.ChatPreviewText.Lines(config or P.PreviewConfig(ID)) end

local function Font(owner, template, text)
    local label = owner:CreateFontString(nil, "OVERLAY", template)
    label:SetText(P.Tr(text))
    return label
end

-- The sample regions the runtime's preview painter (MSUF_Suite_Chat/Preview.lua) draws on, on any stage: the
-- page's preview and the look cards' small pictures. tabs: the tab labels; lines: how many message lines.
function Paint.NewParts(stage, tabs, lines)
    local sample = CreateFrame("Frame", nil, stage)
    sample:SetSize(420, 180)
    local parts = { sample = sample, settings = {}, tabs = {}, icons = {}, width = 420 }
    parts.tabGroup = CreateFrame("Frame", nil, stage)
    for index, label in ipairs(tabs) do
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
    for index = 1, lines do
        local line = Font(parts.textClip, "GameFontHighlightSmall", "")
        line:SetJustifyH("LEFT")
        parts.messageLines[index] = line
    end
    parts.lines = parts.messageLines[1]
    parts.lines:SetPoint("BOTTOMLEFT", sample, "BOTTOMLEFT", 0, 0)
    parts.sidebar = CreateFrame("Frame", nil, stage)
    for index = 1, 7 do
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
    return parts
end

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
    local parts = Paint.NewParts(ui.stage, { "General", "Guild", "Trade" }, 12)
    ui.parts, ui.ctx.chatPreview = parts, parts
    parts.text = SampleText()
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
    -- Keep the canvas stable during size edits and avoid empty space in tall, narrow columns.
    local available = ui.fitHeight and math.min(ui.fitHeight, ui.width) or 216
    local fit = math.min(2, math.max(1, ui.width - 24) / width, available / height)
    local tools = 0
    if ui.looksShown then fit, tools, available = ui.layoutLooks(ui, fit, width, height, available) end
    local scale = ui.zoom and ui.zoom:Scale(fit) or math.min(1, fit)
    local bodyHeight = (ui.fitHeight or ui.looksShown) and available or math.max(1, math.min(available, height * scale))
    ui.canvasHeight = bodyHeight + tools
    ui.viewport:SetHeight(ui.canvasHeight)
    ui.stageWidth, ui.stageHeight, ui.stageScale = width, height, scale
    local zoom = ui.zoom
    if zoom and zoom.input then
        local limitX = math.max(0, (width * scale + ui.width) / 2 - 24)
        local limitY = math.max(0, (height * scale + bodyHeight) / 2 - 24)
        zoom.input:Bounds(limitX, -limitY, limitY)
    end
    ui.stage:SetScale(scale)
    ui.stage:ClearAllPoints()
    local center = ui.looksShown and ui.canvas or ui.viewport
    P.PreviewCanvas.Anchor(zoom, ui.stage, "CENTER", center, "CENTER", 0, 0, scale)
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

local function PaintChoice(ui)
    Paint.Refresh(ui)
    if ui.motion then P.ChatPreviewMotion.Refresh(ui) end
end

function Paint.Refresh(ui)
    local parts = ui.parts
    if not parts.sample:IsVisible() then return end
    local config = P.PreviewConfig(ID, parts.sample, PaintChoice, ui)
    local changed = P.PreviewCanvas.Changed(parts.settings, config, P.catalog[ID].rules)
        or parts.previewTimestamp ~= config.previewTimestamp
    parts.previewTimestamp = config.previewTimestamp
    local font, shapes = P.Suite.GlobalFontPath(), P.Suite.Shape.Revision()
    local ready = P.PreviewCanvas.Runtime("MSUF_Suite_Chat", "ChatStylePreviewFonts")
    local painter = P.S.ChatPaintMenuPreview -- Optional until the Chat runtime finishes loading.
    local nativeChanged = ready and P.S.ChatPreviewSnapshot(parts)
    if ready then P.S.ChatWatchPreview(ui.viewport, ui.runtimeRefresh, parts.source) end
    local z = ui.zoom
    local zs = z and (z.selected or z.partScale) or false
    local zx, zy = z and z.x or 0, z and z.y or 0
    if not changed and not nativeChanged and (not z or not z.input or z.input.stage == ui.stage)
        and parts.fontPath == font and parts.fontReady == ready and parts.viewWidth == ui.width
        and parts.painter == painter and parts.fitHeight == ui.fitHeight and parts.shapes == shapes
        and parts.zoomScale == zs and parts.zoomX == zx and parts.zoomY == zy then
        return
    end
    parts.fontPath, parts.fontReady, parts.viewWidth, parts.shapes = font, ready, ui.width, shapes
    parts.painter, parts.fitHeight, parts.zoomScale, parts.zoomX, parts.zoomY = painter, ui.fitHeight, zs, zx, zy
    local width = config.lockWindowSize and config.windowWidth or parts.nativeWidth or 420
    local height = config.lockWindowSize and config.windowHeight or parts.nativeHeight or 180
    local side = config.sidebarPanel and config.sidebarWidth or 0
    local top = config.tabHeight + config.tabPanelGap + (config.inputTop and math.max(26, config.inputHeight) or 0) + 12
    if ready then top = top + P.S.ChatHeaderLift(config) end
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
    parts.text = SampleText(config)
    Paint.EnsureTabs(ui)
    if ready then P.S.ChatStylePreviewFonts(parts, parts.fonts, config) end
    if painter then
        painter(parts, config)
        P.ChatPreviewText.Apply(ui, config)
        -- No laid-out sample to measure yet: not done, so the next show or resize paints and fits again.
        local fitted = P.S.ChatFitPreview(ui)
        if not fitted then parts.painter = nil end
        if fitted and Visible(ui, totalWidth, totalHeight) then return end
        -- Not visibly in the canvas: the window alone, so the player always sees the window.
        Place(ui, totalWidth, totalHeight, x, -top)
    end
    Paint.Fit(ui, totalWidth, totalHeight)
end
