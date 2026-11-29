local _, P = ...
local K, Tr, Interaction = P.PreviewCanvas, P.Tr, P.PreviewInteraction
local STAGE_TOP = 74
local CORNER_SAMPLE_SCALE = 1.5
local CORNER_SAMPLE_HEIGHT = 32 * CORNER_SAMPLE_SCALE
local CORNER_SAMPLE_GAP = 8
local CORNER_CONTROL_HEIGHT = 24
local function Jump(ctx, section, key)
    local sectionId = "suite_skin_" .. section
    local bridge = P.Suite.HostBridge
    if key and bridge and bridge.OpenExactMenuSetting
        and bridge.OpenExactMenuSetting(P.M, "suite_skin", sectionId, "msufsuite.skin." .. key) then return end
    local ui = ctx.suiteWorkspace
    if ui then ui:Focus(sectionId) end
end

local function Link(preview, frame, label, section, key, action, actionOnLeft)
    local function Open() return Jump(preview.ctx, section, key) end
    preview.links[frame] = Open
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnClick", function(_, mouseButton)
        local rightClick = mouseButton == "RightButton"
        if action and rightClick ~= (actionOnLeft == true) then return action() end
        return Open()
    end)
    if P.M.AddTooltip then
        local hint
        if actionOnLeft then hint = Tr("Right-click to open its settings.")
        elseif action then hint = Tr("Click for settings. Right-click to try it in the preview.")
        else hint = Tr("Click an element to open its settings.") end
        P.M.AddTooltip(frame, Tr(label), hint, { hook = true })
    end
end

local function Place(frame, parent, x, y, width, height)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    frame:SetSize(width, height)
end

local function Stretch(frame, parent, left, top, right, height)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", left, top)
    frame:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -right, top)
    frame:SetHeight(height)
end
local function VisibleRefresh(preview, frame, state)
    if not state or state.target ~= frame then return end
    local refresh = state.refresh
    state.refresh = function(value)
        if frame:IsVisible() then refresh(value) end
    end
    frame:HookScript("OnShow", function() state.refresh(state) end)
    preview.surfaces[#preview.surfaces + 1] = frame
end

local function Box(preview, skin, parent, x, y, w, h, role)
    local frame = K.Button(parent, x, y, w, h)
    local button = role == "buttonPrimary" or role == "button"
    -- The sample window is replayed explicitly by the two preview buttons.
    local spec = { role = role, ownedArt = true, motion = role ~= "shell", useControlShape = button }
    local state
    if button then
        state = skin.Surface.SkinOwnedButton(frame, spec, false)
    else state = skin.Surface.Attach(frame, spec) end
    VisibleRefresh(preview, frame, state)
    return frame
end
local function Label(preview, frame, text, x, y, right, token)
    local template = token == "title" and "GameFontNormal" or "GameFontHighlightSmall"
    local label = frame:CreateFontString(nil, "OVERLAY", template)
    label:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
    label:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -right, y)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    P.SetTranslatedText(label, Tr(text))
    local fontObject = token == "title" and GameFontNormal or GameFontHighlightSmall
    preview.labels[#preview.labels + 1] = { region = label, token = token or "text", fontObject = fontObject }
    return label
end

local function SampleAction(preview, skin, parent, x, kind)
    local cell = K.Button(parent, x, 0, 24, 24)
    local template = kind == "close" and "UIPanelCloseButtonNoScripts" or kind == "minimize" and "UIPanelHideButtonNoScripts"
    local native = CreateFrame("Button", nil, cell, template or nil)
    native:SetAllPoints(cell)
    native:SetFrameLevel(cell:GetFrameLevel() + 1)
    native:EnableMouse(false)
    native:Hide()
    if not template then native:SetNormalTexture("Interface\\Buttons\\UI-Panel-BiggerButton-Up") end
    local record = { cell = cell, kind = kind }
    local function Paint()
        local state = record.down and "pushed" or record.hover and "highlight" or "normal"
        local custom = skin.WindowActionSkin.PaintCaption(cell, record.kind, state)
        native:SetShown(not custom)
    end
    local close = kind == "close"
    Link(preview, cell, close and "Close X style" or "Maximize/minimize symbols", "icons",
        close and "icons.windowActions.closeStyle" or "icons.windowActions.glyphMode")
    record.paint = Paint
    cell:HookScript("OnEnter", function() record.hover = true Paint() end)
    cell:HookScript("OnLeave", function() record.hover, record.down = nil, nil Paint() end)
    cell:HookScript("OnMouseDown", function() record.down = true Paint() end)
    cell:HookScript("OnMouseUp", function() record.down = nil Paint() end)
    preview.captions[#preview.captions + 1] = record
    return record
end

local function SampleIcon(preview, skin, parent)
    local button = K.Button(parent, 0, 0, 26, 26)
    button:ClearAllPoints()
    button:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
    Link(preview, button, "Item icon border", "icons", "theme.iconBorderStyle")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(135274)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints(icon)
    border:SetColorTexture(1, 1, 1, 1)
    border:SetVertexColor(.64, .21, .93, 1)
    if skin.IconSkin then skin.IconSkin.Apply(button, preview, { icon = icon, nativeBorder = border }) end
    preview.item = button
end

local function SampleValue(preview, card)
    local value = Label(preview, card, "Item level", 8, -25, 42)
    P.SetTranslatedText(value, Tr("Item level") .. "  42")
    preview.labels[#preview.labels].value = true
end

local function PreviewFont(skin)
    local config, typography = skin.DB.typography, skin.Typography
    if config and config.enabled and typography then
        return typography.GetSelectionPath(typography.GetSelection())
    end
end

local function PaintLabel(row, skin, font)
    local region = row.region
    local r, g, b = skin.Theme.GetColor(row.token)
    if row.r ~= r or row.g ~= g or row.b ~= b then
        row.r, row.g, row.b = r, g, b
        region:SetTextColor(r, g, b)
    end
    local larger = row.value and skin.DB.theme.readableValues == true
    if row.font == font and row.larger == larger then return end
    if not row.originalFont then row.originalFont, row.size, row.flags = region:GetFont() end
    if not row.originalFont then return end
    local nativeFont = row.fontObject and row.fontObject:GetFont() or row.originalFont
    local size = larger and row.size + 2 or row.size
    if region:SetFont(font or nativeFont, size, row.flags) == false then
        region:SetFont(nativeFont, size, row.flags)
    end
    row.font, row.larger = font, larger
end

local SCROLL_ROWS = { "Equipment", "Reputation", "Skills", "Currency", "Statistics", "Character and equipment" }
local function BuildScroll(preview, skin, parent)
    local list = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    list:SetPoint("TOPLEFT", 4, -25)
    list:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -19, 6)
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 3, 0)
    bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 3, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(22)
    view:SetElementInitializer("Frame", function(row, item)
        if not row.skinPreviewLabel then
            row.skinPreviewLabel = Label(preview, row, item.label, 2, -3, 4)
            PaintLabel(preview.labels[#preview.labels], skin, PreviewFont(skin))
        end
        P.SetTranslatedText(row.skinPreviewLabel, Tr(item.label))
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(list, bar, view)
    local data = {}
    for i, label in ipairs(SCROLL_ROWS) do data[i] = { label = label } end
    list:SetDataProvider(CreateDataProvider(data))
    skin.ScrollMotion.Track(list, preview, true)
end

local function FillVeil(parent, level)
    local shade = CreateFrame("Frame", nil, parent)
    shade:SetAllPoints(parent)
    shade:SetFrameLevel(level)
    shade:EnableMouse(false)
    local fill = shade:CreateTexture(nil, "OVERLAY")
    fill:SetAllPoints(shade)
    fill:SetColorTexture(0, 0, 0, .42)
    shade:Hide()
    return shade
end

local function RefreshInteraction(preview, skin)
    if not preview.menu then return end
    local theme = skin.DB.theme
    local showMenu = preview.menuOpen == true and preview.panel:IsShown() and preview.layers.controls
    preview.menu:SetShown(showMenu)
    preview.dropdownVeil:SetShown(showMenu and theme.dropdownDimming ~= false)
    preview.focusVeil:SetShown(not preview.focused and theme.windowFocusDimming ~= false)
    if preview.captions then
        for _, record in ipairs(preview.captions) do record.paint() end
    end
end

local function Element(preview, skin, parent, role, label, section, key, action, actionOnLeft)
    local frame = Box(preview, skin, parent, 0, 0, 1, 1, role)
    Link(preview, frame, label, section, key, action, actionOnLeft)
    return frame
end

local function CaptionLabel(preview, frame, label, token, y, right)
    Label(preview, frame, label, 8, y or -5, right or 8, token)
end

local function CornerSample(preview, label, key, useControlShape)
    local button = K.Button(preview.section, 0, 0, 1, CORNER_SAMPLE_HEIGHT)
    Link(preview, button, label, "shape", key)
    local caption = Label(preview, button, label, 12, -17, 12)
    caption:SetJustifyH("CENTER")

    local swatch = CreateFrame("Frame", nil, button)
    -- Enlarge the actual nine-slice corners while keeping the label at menu scale.
    swatch:SetScale(CORNER_SAMPLE_SCALE)
    if useControlShape then
        swatch:SetPoint("LEFT", button, "LEFT")
        swatch:SetPoint("RIGHT", button, "RIGHT")
        swatch:SetHeight(CORNER_CONTROL_HEIGHT)
    else
        swatch:SetAllPoints(button)
    end
    local fill = swatch:CreateTexture(nil, "BACKGROUND")
    local edge = swatch:CreateTexture(nil, "BORDER")
    fill:SetAllPoints(swatch)
    edge:SetAllPoints(swatch)
    return { button = button, fill = fill, edge = edge,
        spec = { role = useControlShape and "button" or "shell", useControlShape = useControlShape,
            border = 1, pillHeight = CORNER_CONTROL_HEIGHT } }
end

local function PaintCorners(preview, skin)
    local color = P.T.colors.text
    for _, sample in ipairs(preview.cornerSamples) do
        local geometry = skin.Geometry.Resolve(sample.spec, sample.geometry)
        sample.geometry = geometry
        skin.Geometry.ConfigureShape(sample.fill, geometry.fill, geometry)
        skin.Geometry.ConfigureShape(sample.edge, geometry.edge, geometry)
        sample.fill:SetVertexColor(color[1], color[2], color[3], .10)
        sample.edge:SetVertexColor(color[1], color[2], color[3], .78)
    end
end

local function BuildDropdown(preview, skin)
    local shell, panel = preview.shell, preview.panel
    local level = panel:GetFrameLevel() + 5
    preview.dropdownVeil = FillVeil(shell, level + 1)
    preview.focusVeil = FillVeil(panel, level)
    preview.menu = Element(preview, skin, shell, "popup", "Dim background for dropdowns", "shape", "theme.dropdownDimming")
    preview.menu:SetFrameLevel(level + 3)
    CaptionLabel(preview, preview.menu, "Dim background for dropdowns", "title")
    local close = K.Button(preview.menu, 6, -30, 70, 24, function()
        preview.menuOpen = false
        RefreshInteraction(preview, skin)
    end)
    CaptionLabel(preview, close, "Close")
end

local function Contents(preview, skin)
    local shell = preview.shell
    local panel = Element(preview, skin, shell, "panel", "Glass and surfaces", "material", "theme.materialDepth")
    preview.panel = panel
    local nav = Element(preview, skin, panel, "card", "Scroll behavior", "shape", "theme.smoothScrolling")
    CaptionLabel(preview, nav, "Scroll", "accent")
    if preview.forever and skin.ScrollMotion then BuildScroll(preview, skin, nav)
    else
        CaptionLabel(preview, nav, "Bags and bank", nil, -44)
        CaptionLabel(preview, nav, "Group Finder and PvE", nil, -73)
    end
    local search = Element(preview, skin, panel, "button", "Dim background for dropdowns", "shape", "theme.dropdownDimming", function()
        preview.menuOpen = not preview.menuOpen
        RefreshInteraction(preview, skin)
        if preview.menuOpen and skin.ContentMotion then skin.ContentMotion.Play(preview.menu, preview, {}) end
    end)
    CaptionLabel(preview, search, "Menu")
    local card = Element(preview, skin, panel, "card", "Readable values and status symbols", "shape", "theme.readableValues")
    CaptionLabel(preview, card, "Equipment", "title", -6, 42)
    SampleValue(preview, card)
    SampleIcon(preview, skin, card)
    local font = Element(preview, skin, panel, "button", "Fonts", "fonts", "font.face")
    CaptionLabel(preview, font, "Fonts")
    local hover = Element(preview, skin, panel, "buttonPrimary", "Hover highlight", "shape", "theme.hoverStyle")
    CaptionLabel(preview, hover, "Hover highlight", "accent")
    preview.nav, preview.search, preview.card, preview.fontSample, preview.hoverSample = nav, search, card, font, hover
    BuildDropdown(preview, skin)
end
local function Refresh(preview, skin)
    if not preview.section:IsVisible() or P.Combat() then return end
    RefreshInteraction(preview, skin)
    Interaction.RefreshLayerRail(preview)
    PaintCorners(preview, skin)
    for _, frame in ipairs(preview.surfaces) do skin.Surface.Refresh(frame) end
    for _, cell in ipairs(preview.titleButtons) do P.S.WindowCaption.Paint(cell) end
    if preview.gripChoices and preview.chooseGrip then
        local style = skin.DB.windowControls.gripStyle
        for _, choice in ipairs(preview.gripChoices) do Interaction.Outline(choice.button, choice.style == style) end
    end
    if preview.item and skin.IconSkin then skin.IconSkin.Repaint(preview.item) end
    local font = PreviewFont(skin)
    for _, row in ipairs(preview.labels) do
        PaintLabel(row, skin, font)
    end
end

local LAYERS = {
    { "content", "Equipment" }, { "controls", "Buttons" }, { "item", "Item icon border" },
    { "actions", "Window action style" },
}

local function SetLayers(preview)
    local layers = preview.layers
    if preview.shellHeight then preview.shell:SetHeight(preview.minimized and 35 or preview.shellHeight) end
    preview.panel:SetShown(layers.content and not preview.minimized)
    preview.search:SetShown(layers.controls)
    preview.fontSample:SetShown(layers.controls)
    preview.hoverSample:SetShown(layers.controls)
    preview.item:SetShown(layers.item)
    if preview.actionBar then preview.actionBar:SetShown(layers.actions) end
    if preview.grip then preview.grip:SetShown(not preview.minimized and not preview.wide) end
end

local function RevealSample(preview, layer)
    preview.shell:Show()
    if layer then
        preview.minimized = false
        preview.layers.content = true
        preview.layers[layer] = true
        if layer == "controls" or layer == "item" then preview.menuOpen = false end
    end
    SetLayers(preview)
end

local ITEM_BORDER_SETTINGS = {
    iconBorder = true, iconBorderStyle = true, iconBorderThickness = true,
    iconBorderPadding = true, iconBorderOpacity = true,
}

local function AddWindowDemo(preview, skin)
    local function Replay(window)
        if not preview.section:IsVisible() or P.Combat() then return end
        preview.shell:Show()
        preview.minimized, preview.wide, preview.menuOpen = false, false, false
        preview.testGripWidth, preview.testGripHeight = nil, nil
        preview.focused = true
        SetLayers(preview)
        preview.Layout()
        preview.Paint()
        if skin.ContentMotion then
            skin.ContentMotion.StopOwner(preview, preview.shell)
            skin.ContentMotion.Play(preview.shell, preview, {}, window)
        end
    end
    preview.reopen = Element(preview, skin, preview.footer, "button", "Menu animations", "shape",
        "theme.menuAnimations", function() Replay(false) end)
    CaptionLabel(preview, preview.reopen, "Preview")
    preview.ReplayWindow = function() Replay(true) end
    preview.windowReplay = Element(preview, skin, preview.footer, "button", "Window animations", "shape",
        "theme.windowAnimations", preview.ReplayWindow, true)
    CaptionLabel(preview, preview.windowReplay, "Preview window animation")
    preview.focus = Element(preview, skin, preview.footer, "button", "Dim inactive windows", "shape", "theme.windowFocusDimming", function()
        preview.focused = not preview.focused
        RefreshInteraction(preview, skin)
    end)
    CaptionLabel(preview, preview.focus, "Focus")
    local caption = P.S.WindowCaption
    local function TitleButton(x, kind, label, action)
        local cell = K.Button(preview.shell, 0, 0, 24, 24)
        cell:ClearAllPoints()
        cell:SetPoint("TOPRIGHT", preview.shell, "TOPRIGHT", x, -6)
        if kind == "close" then
            Link(preview, cell, label, "icons", "icons.windowActions.closeStyle", action)
        else
            Link(preview, cell, label, "window_controls", "windowControls.enabled", action)
        end
        caption.Dress(cell, kind, function() return skin.Theme.GetColor("text") end)
        preview.titleButtons[#preview.titleButtons + 1] = cell
        return cell
    end
    TitleButton(-64, "minimize", "Minimize window", function()
        preview.minimized = not preview.minimized
        preview.menuOpen = false
        SetLayers(preview)
        RefreshInteraction(preview, skin)
    end)
    preview.maximize = TitleButton(-38, "maximize", "Maximize window", function()
        preview.wide = not preview.wide
        preview.testGripWidth, preview.testGripHeight = nil, nil
        SetLayers(preview)
        preview.Layout()
    end)
    TitleButton(-10, "close", "Close", function()
        preview.menuOpen = false
        RefreshInteraction(preview, skin)
        preview.shell:Hide()
    end)
end

local function AddActionSamples(preview, skin)
    local bar = CreateFrame("Frame", nil, preview.footer)
    preview.actionBar = bar
    SampleAction(preview, skin, bar, 0, "minimize")
    SampleAction(preview, skin, bar, 29, "maximize")
    SampleAction(preview, skin, bar, 58, "close")
end

local function StopGripDrag(preview, grip)
    grip:SetScript("OnUpdate", nil)
    preview.gripDrag = nil
end

local function SampleSize(stageWidth, width, height)
    width = math.min(stageWidth, math.max(238, width or math.floor(stageWidth * .85)))
    local baseHeight = width < 270 and 228 or 182
    return width, math.max(baseHeight - 10, math.min(baseHeight + 54, height or baseHeight))
end

local function TestGripDrag(preview)
    local drag = preview.gripDrag
    if not drag or P.Combat() then return end
    local x, y = GetCursorPosition()
    local dx, dy = x - drag.x, drag.y - y
    if not drag.moved then
        if math.max(math.abs(dx), math.abs(dy)) < 4 then return end
        drag.moved = true
    end
    local width, height = SampleSize(preview.laidOutWidth,
        math.floor(drag.width + dx / drag.scale + .5), math.floor(drag.height + dy / drag.scale + .5))
    if preview.testGripWidth == width and preview.testGripHeight == height then return end
    preview.testGripWidth, preview.testGripHeight = width, height
    preview.Layout()
end

local function BindGripGesture(preview, grip)
    local function WhilePressed()
        if IsMouseButtonDown("LeftButton") and not P.Combat() then TestGripDrag(preview)
        else StopGripDrag(preview, grip) end
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or P.Combat() then return end
        local scale = preview.section:GetEffectiveScale()
        if scale <= 0 then return end
        local x, y = GetCursorPosition()
        preview.gripDrag = { x = x, y = y, width = preview.shell:GetWidth(),
            height = preview.shell:GetHeight(), scale = scale }
        grip:SetScript("OnUpdate", WhilePressed)
    end)
    grip:SetScript("OnMouseUp", function(_, button)
        local drag = preview.gripDrag
        if button ~= "LeftButton" or not drag then return end
        TestGripDrag(preview)
        StopGripDrag(preview, grip)
        if drag.moved or P.Combat() or not grip:IsMouseOver() then return end
        preview.chooseGrip = not preview.chooseGrip
        preview.Layout()
        preview.Paint()
    end)
    grip:SetScript("OnHide", function() StopGripDrag(preview, grip) end)
end

local function AddGripDemo(preview, skin)
    local renderer, kit, chrome = P.S.WindowGrip, P.SkinPageKit, skin.WindowControlChrome
    if not renderer or not kit or not chrome or not chrome.SetGripStyle then return end
    local grip = K.Button(preview.shell, 0, 0, 20, 20)
    grip:ClearAllPoints()
    grip:SetPoint("BOTTOMRIGHT", preview.shell, "BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(preview.panel:GetFrameLevel() + 6)
    BindGripGesture(preview, grip)
    renderer.Sample(grip)
    if P.M.AddTooltip then
        P.M.AddTooltip(grip, Tr("Resize grip style"), Tr("Click to choose a style. Drag to resize the preview."), { hook = true })
    end
    preview.grip, preview.gripChoices = grip, {}
    for index, style in ipairs(renderer.Choices) do
        local option = Box(preview, skin, preview.section, 0, 0, 120, 26, "button")
        Label(preview, option, kit.GripLabels[style], 8, -6, 26)
        local glyph = CreateFrame("Frame", nil, option)
        glyph:SetSize(20, 20)
        glyph:SetPoint("RIGHT", option, "RIGHT", -4, 0)
        renderer.Sample(option, style, glyph)
        option:SetScript("OnClick", function() kit.SetGripStyle(skin, style) end)
        option:Hide()
        preview.gripChoices[index] = { button = option, style = style }
    end
end

local function LayoutGripChoices(preview, width, y)
    local choices = preview.gripChoices
    if not choices then return y end
    local columns = width >= 560 and 4 or width >= 256 and 2 or 1
    local cellWidth = math.min(142, math.floor((width - (columns - 1) * 6) / columns))
    for index, choice in ipairs(choices) do
        choice.button:SetShown(preview.chooseGrip == true)
        if preview.chooseGrip then
            local row, col = math.floor((index - 1) / columns), (index - 1) % columns
            Place(choice.button, preview.section, 16 + col * (cellWidth + 6), y - row * 30, cellWidth, 26)
        end
    end
    return preview.chooseGrip and y - math.ceil(#choices / columns) * 30 - 4 or y
end

local function LayoutWindow(preview, width)
    local shell, panel = preview.shell, preview.panel
    local shellWidth, height = SampleSize(width, preview.wide and width or preview.testGripWidth, preview.testGripHeight)
    local stacked = shellWidth < 270
    local left = stacked and shellWidth - 36 or math.floor(math.min(164, (shellWidth - 20) * .34))
    local x, y = stacked and 8 or left + 16, stacked and -62 or -8
    local room = shellWidth - x - 28
    preview.shellHeight = height
    Place(shell, preview.section, 16, -STAGE_TOP, shellWidth, preview.minimized and 35 or height)
    Stretch(panel, shell, 10, -36, 10, height - 46)
    Place(preview.nav, panel, 8, -8, left, stacked and 48 or 120)
    Place(preview.search, panel, x, y, room, 24)
    Place(preview.card, panel, x, y - 30, room, 45)
    local half = math.floor((room - 6) / 2)
    Place(preview.fontSample, panel, x, y - 83, half, 28)
    Place(preview.hoverSample, panel, x + half + 6, y - 83, room - half - 6, 28)
    Place(preview.menu, shell, x + 10, y - 63, room, 62)
    if preview.maximize then P.S.WindowCaption.SetKind(preview.maximize, preview.wide and "restore" or "maximize") end
end

local function LayoutCorners(preview, width, y)
    local pairWidth = math.min(width, 440)
    local stacked = pairWidth < 320
    local firstWidth = stacked and pairWidth or math.floor((pairWidth - CORNER_SAMPLE_GAP) / 2)
    local secondWidth = stacked and pairWidth or pairWidth - firstWidth - CORNER_SAMPLE_GAP
    Place(preview.cornerSamples[1].button, preview.section, 16, y, firstWidth, CORNER_SAMPLE_HEIGHT)
    local x = stacked and 16 or 16 + firstWidth + CORNER_SAMPLE_GAP
    local secondY = stacked and y - CORNER_SAMPLE_HEIGHT - CORNER_SAMPLE_GAP or y
    Place(preview.cornerSamples[2].button, preview.section, x, secondY, secondWidth, CORNER_SAMPLE_HEIGHT)
    return secondY - CORNER_SAMPLE_HEIGHT
end

local function Layout(preview, fallbackWidth)
    local section = preview.section
    if not section:IsShown() then return end
    local actual = section:GetWidth()
    local width = math.min(1000, math.max(120, (actual and actual > 100 and actual or fallbackWidth) - 32))
    local sidebar = width >= 680
    local controlsWidth = sidebar and math.floor(width * .37) or width
    local stageWidth = sidebar and width - controlsWidth - 12 or width
    if preview.laidOutWidth and preview.laidOutWidth ~= stageWidth then
        preview.testGripWidth, preview.testGripHeight = nil, nil
        if preview.gripDrag then StopGripDrag(preview, preview.grip) end
    end
    local testWidth, testHeight = preview.testGripWidth, preview.testGripHeight
    if preview.laidOutWidth ~= stageWidth or preview.laidOutWide ~= preview.wide
        or preview.laidOutTestWidth ~= testWidth or preview.laidOutTestHeight ~= testHeight then
        preview.laidOutWidth, preview.laidOutWide = stageWidth, preview.wide
        preview.laidOutTestWidth, preview.laidOutTestHeight = testWidth, testHeight
        LayoutWindow(preview, stageWidth)
    end
    local x = sidebar and 16 + stageWidth + 12 or 16
    local footerHeight = preview.actionBar and controlsWidth < 290 and 55 or 26
    local belowWindow = -STAGE_TOP - preview.shellHeight - CORNER_SAMPLE_GAP
    belowWindow = LayoutGripChoices(preview, stageWidth, belowWindow)
    local cornersBottom = LayoutCorners(preview, stageWidth, belowWindow)
    local footerY = sidebar and -STAGE_TOP or cornersBottom - CORNER_SAMPLE_GAP
    Place(preview.footer, section, x, footerY, controlsWidth, footerHeight + 32)
    local available = controlsWidth - (preview.actionBar and footerHeight == 26 and 92 or 0)
    local buttonWidth = math.floor(math.min(116, (available - 6) / 2))
    Place(preview.reopen, preview.footer, 0, 0, buttonWidth, 26)
    Place(preview.focus, preview.footer, buttonWidth + 6, 0, buttonWidth, 26)
    if preview.actionBar then
        local below = footerHeight > 26
        Place(preview.actionBar, preview.footer, below and 0 or controlsWidth - 82, below and -30 or -1, 82, 24)
    end
    Place(preview.windowReplay, preview.footer, 0, -footerHeight - 6, math.min(260, controlsWidth), 26)
    local y = footerY - 38 - footerHeight
    preview.chips:SetPoint("TOPLEFT", section, "TOPLEFT", x, y)
    Interaction.LayoutLayerRail(preview, controlsWidth)
    local height = math.max(-cornersBottom, -y + preview.chips:GetHeight()) + 8
    local ui = preview.ctx.suiteWorkspace
    if ui then P.MenuWorkspace.FitHeader(ui, height)
    elseif preview.header:GetHeight() ~= height then
        P.HM.SetFixedPreviewHeight(preview.header, height)
        preview.header:SetHeight(height)
    end
end

local function BuildControls(preview, skin)
    local section = preview.section
    local specs = {}
    for _, spec in ipairs(LAYERS) do
        if spec[1] ~= "actions" or preview.actionBar then specs[#specs + 1] = spec end
    end
    local targets = { content = preview.panel, controls = preview.hoverSample, item = preview.item,
        actions = preview.captions[3] and preview.captions[3].cell }
    Interaction.BuildLayerRail(preview, section, specs, function(key, enabled)
        preview.layers[key] = enabled
        SetLayers(preview)
        preview.Paint()
        return true
    end, function(spec)
        local open = preview.links[targets[spec[1]]]
        if open then return open() end
    end, function(key)
        if key == "item" and skin.DB.theme.iconBorderStyle == "off" then return "theme.iconBorderStyle" end
    end)
    if P.M.AddTooltip then
        for index, button in ipairs(preview.layerButtons) do
            P.M.AddTooltip(button, Tr(specs[index][2]), Tr("Right-click to open its settings."), { hook = true,
                enabled = function() return not button._suiteLayerBlocked or not button._suiteLayerBlocked() end })
        end
    end
end

local function TrackPreview(preview, skin)
    local section, ctx = preview.section, preview.ctx
    local function Paint() Refresh(preview, skin) end
    preview.Paint = Paint
    local function OnThemeChanged(owner, domain, key)
        if not section:IsVisible() or P.Combat() then return end
        if domain == "windowAction" then
            owner.layers.actions = true
            SetLayers(owner)
            if key == "glyphMode" then RevealSample(owner) end
        elseif key == "hoverStyle" or key == "hoverIntensity" or key == "hover" then
            RevealSample(owner, "controls")
            owner.hoverSample:LockHighlight()
        elseif domain == "readability" then
            RevealSample(owner, "content")
        elseif ITEM_BORDER_SETTINGS[key] then
            RevealSample(owner, "item")
        elseif domain == "appearance" or domain == "geometry" or domain == "theme" or domain == "color"
            or domain == "typography" or domain == "profile" then
            RevealSample(owner, key == "controlShape" and "controls" or "content")
            owner.hoverSample:UnlockHighlight()
        elseif domain == "motion" then
            if key == "dropdownDimming" then
                RevealSample(owner, "controls")
                owner.menuOpen = true
            elseif key == "windowFocusDimming" then
                RevealSample(owner, "content")
                owner.focused = false
            elseif key == "windowAnimations" then
                skin.Registry.QueueJob(owner.ReplayWindow)
            elseif key == "menuAnimations" or key == "reduceMotion" then
                RevealSample(owner, "content")
                if skin.ContentMotion then
                    skin.ContentMotion.StopOwner(owner, owner.shell)
                    skin.ContentMotion.Play(owner.shell, owner, {})
                end
            else
                RevealSample(owner, "content")
            end
        end
        Paint()
        -- Theme listeners run in arbitrary order. Repaint action surfaces
        -- once the renderer has invalidated their cached geometry.
        if domain == "profile" or domain == "geometry" or domain == "theme" and key ~= "gradient" then
            skin.Registry.QueueJob(Paint)
        end
    end
    local function OnShow()
        skin.Registry.AddListener(preview, OnThemeChanged)
        preview.Layout()
        Paint()
    end
    P.M.TrackRefresh(ctx, Paint)
    section:HookScript("OnShow", OnShow)
    section:HookScript("OnHide", function() skin.Registry.RemoveListener(preview) end)
    if section:IsVisible() then OnShow() end
end

function P.BuildSkinMenuPreview(ctx, b, skin)
    if not P.W.FixedPreviewSection then return end
    local header, toolbar = P.W.FixedPreviewSection(ctx, b, { title = Tr("Skin preview"), height = 62 })
    if not header then return end
    local section = CreateFrame("Frame", nil, header)
    section:SetAllPoints(header)
    local preview = { ctx = ctx, header = header, section = section, labels = {}, surfaces = {}, links = {}, titleButtons = {},
        captions = {}, layers = { content = true, controls = true, item = true, actions = true }, focused = true }
    preview.forever = skin.Client and skin.Client.isForever
    ctx.skinPreview = preview
    preview.footer = CreateFrame("Frame", nil, section)
    preview.Layout = function() Layout(preview, P.HM.GetSectionWidth(section) or b.width or 720) end
    preview.shell = Element(preview, skin, section, "shell", "Window corners", "shape", "geometry.family")
    CaptionLabel(preview, preview.shell, "Window shell", "title", -10, 92)
    preview.cornerSamples = {
        CornerSample(preview, "Window corners", "geometry.family", false),
        CornerSample(preview, "Button corners", "geometry.controlShape", true),
    }
    Contents(preview, skin)
    AddWindowDemo(preview, skin)
    AddGripDemo(preview, skin)
    if preview.forever and skin.WindowActionSkin and skin.WindowActionSkin.PaintCaption then
        AddActionSamples(preview, skin)
    end
    BuildControls(preview, skin)
    SetLayers(preview)
    section:HookScript("OnSizeChanged", function(_, width)
        if preview.lastWidth == width then return end
        preview.lastWidth = width
        preview.Layout()
    end)
    TrackPreview(preview, skin)
    if skin.WindowMotion then skin.WindowMotion.WatchPreview(preview.shell, preview) end
    return header, toolbar
end
