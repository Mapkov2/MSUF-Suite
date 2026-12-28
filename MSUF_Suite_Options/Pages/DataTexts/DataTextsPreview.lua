local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Suite, S, M, T, Tr, HM = P.Suite, P.S, P.M, P.T, P.Tr, P.HM
local Data = P.DataTextsPreviewData
local Compass = Suite.Compass
local Preview = {}
P.DataTextsPreview = Preview
local ID, PAGE = "dataTexts", "suite_dataTexts"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local EMPTY_CONFIG = {}
local BADGE = "Interface\\AddOns\\MSUF_Suite_DataTexts\\Media\\BagMedallion.tga"
local OUTLINES, ALIGN = { "OUTLINE", "THICKOUTLINE", "", "MONOCHROME,OUTLINE" }, { "LEFT", "CENTER", "RIGHT" }
local DOCK = Suite.DataTextDock
local DOCK_POINTS = { [DOCK.TOP] = "TOP", [DOCK.BOTTOM] = "BOTTOM", [DOCK.LEFT] = "LEFT", [DOCK.RIGHT] = "RIGHT" }
-- Insets and minimum viewport height, before adding the selection fields.
local VIEW_INSET, TOOL_TOP, VIEW_BOTTOM, MIN_VIEW = 12, P.PreviewToolbar.INSET, 39, 180
-- The first toolbar row's height before the toolbar says its own.
local TOOLBAR_ROW = 22
local ZOOM_STEPS = { .2, .35, .5, .65, .85, 1, 1.25, 1.5, 2, 3, 4 }
local EDGE_POINTS = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
    { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }

local function Edges(parent, layer)
    local edges = {}
    for i, points in ipairs(EDGE_POINTS) do
        local edge = parent:CreateTexture(nil, layer or "OVERLAY")
        edge:SetPoint(points[1], parent, points[1])
        edge:SetPoint(points[2], parent, points[2])
        edges[i] = edge
    end
    return edges
end

local function Border(edges, color, size, shown, alpha)
    local r, g, b = P.RGB(color)
    for i, edge in ipairs(edges) do
        edge:SetColorTexture(r, g, b, alpha or 1)
        if i <= 2 then edge:SetHeight(size) else edge:SetWidth(size) end
        edge:SetShown(shown)
    end
end

local function Metadata(ui, button, key, label)
    if ui.options.interactive == false or not M.RegisterControlMetadata then return end
    local identity = "bar" .. ui.bar .. key
    if button.previewMetadataKey == identity then return end
    button.previewMetadataKey = identity
    M.RegisterControlMetadata(button, P.Meta(PAGE, ID, identity, "ephemeral", PAGE .. "_bar" .. ui.bar),
        label, "button")
end

local function Selection(ui)
    local selected = ui.options.selectedSlot
    if type(selected) == "function" then return selected() end
    return ui.selectedSlot or selected
end

local function Highlight(ui, button)
    local selected = ui.options.interactive ~= false and Selection(ui) == button.slot
    local thickness = 2 * ui.pixel / math.max(.01, (ui.fit or 1) * (button.slotScale or 1))
    P.PreviewInteraction.Outline(button, selected and ui.host:IsVisible(), thickness)
    button.hover:SetShown(button.hovered and not selected)
end

local function ReadConfig(ui)
    local config = ui.options.config
    if config == nil then return S.Config(ID) end
    if type(config) == "function" then config = config() end
    return type(config) == "table" and config or EMPTY_CONFIG
end

local function MarkDrop(ui, target)
    local drag = ui.drag
    if not drag or drag.target == target then return end
    drag.target = target
    local marker = ui.dropMarker
    if not target then
        if marker then marker:Hide() end
        return
    end
    if not marker then
        local overlay = CreateFrame("Frame", nil, ui.sample)
        overlay:SetAllPoints(ui.sample)
        overlay:SetFrameLevel(ui.sample:GetFrameLevel() + 2)
        marker = overlay:CreateTexture(nil, "OVERLAY")
        ui.dropMarker = marker
    end
    local color = T.colors.accent or T.colors.text
    marker:SetColorTexture(color[1], color[2], color[3], 1)
    local thickness = 3 * ui.pixel / ui.fit
    local after = drag.source.slot < target.slot
    marker:ClearAllPoints()
    if ui.vertical then
        local edge = after and "BOTTOM" or "TOP"
        marker:SetPoint("LEFT", target, edge .. "LEFT")
        marker:SetPoint("RIGHT", target, edge .. "RIGHT")
        marker:SetHeight(thickness)
    else
        local edge = after and "RIGHT" or "LEFT"
        marker:SetPoint("TOP", target, "TOP" .. edge)
        marker:SetPoint("BOTTOM", target, "BOTTOM" .. edge)
        marker:SetWidth(thickness)
    end
    marker:Show()
end

local function CancelDrag(ui)
    local drag = ui.drag
    if not drag then return end
    MarkDrop(ui, nil)
    drag.source:SetAlpha(1)
    ui.drag = nil
end

local function StartDrag(button)
    local ui = button.dragPreview
    if ui.disposed or ui.drag or not button:IsVisible() or not ui.entries or #ui.entries < 2 or P.Combat() then return end
    ui.drag = { source = button, current = P.ProfileGuard() }
    button.skipDragClick = true
    button:SetAlpha(.55)
end

local function DropTarget(ui, source)
    local surface = ui.viewport or ui.host
    if not surface:IsVisible() or not surface:IsMouseOver() then return end
    for _, entry in ipairs(ui.entries) do
        local button = entry.button
        if button ~= source and button:IsVisible() and button:IsMouseOver() then return button end
    end
end

local function DragCurrent(ui, drag)
    if not drag.current() or ui.rawConfig ~= ReadConfig(ui) then return false end
    for _, button in ipairs(ui.slots) do
        if ui.config[button.dataKey] ~= button.dataChoice then return false end
    end
    -- Places past the last button were empty when the drag began (EnsureSlots); the place list has them all.
    for slot = #ui.slots + 1, Suite.DataTextSlotLimit do
        if Suite.DataTextSourceKeys[ui.config["bar" .. ui.bar .. "Slot" .. slot]] then return false end
    end
    return true
end

local function StopDrag(button)
    local ui = button.dragPreview
    local drag = ui.drag
    if not drag or drag.source ~= button then return end
    local target = DragCurrent(ui, drag) and DropTarget(ui, button)
    CancelDrag(ui)
    if target then ui.options.onMove(button.slot, target.slot) end
end

-- Both the numbered place list and the canvas move the same complete slot.
function Preview.BindSlotDrag(ui, button, highlight)
    button.skipDragClick = false
    if ui.options.onMove then
        button.dragPreview = ui
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnDragStart", StartDrag)
        button:SetScript("OnDragStop", StopDrag)
        button:SetScript("OnMouseDown", function(_, key) if key == "LeftButton" then button.skipDragClick = false end end)
    end
    button:SetScript("OnEnter", function()
        if highlight then button.hovered = true highlight(ui, button) end
        if ui.drag and ui.drag.source ~= button then MarkDrop(ui, button) end
    end)
    button:SetScript("OnLeave", function()
        if highlight then button.hovered = nil highlight(ui, button) end
        if ui.drag and ui.drag.target == button then MarkDrop(ui, nil) end
    end)
end
Preview.CancelDrag = CancelDrag

local function NewSlot(ui, index)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, ui.sample))
    button.slot, button.dataProgress = index, false
    button.fill = button:CreateTexture(nil, "BACKGROUND")
    button.fill:SetAllPoints(button)
    button.hover = button:CreateTexture(nil, "HIGHLIGHT")
    button.hover:SetAllPoints(button)
    button.hover:SetColorTexture(.34, .78, .87, .12)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetWordWrap(false)
    button.label:SetTextColor(1, 1, 1)
    button.divider = ui.sample:CreateTexture(nil, "ARTWORK")
    HM.SkipHistoryCheckpoint(button)
    HM.AllowCombatClick(button)
    button:EnableMouse(ui.options.interactive ~= false)
    if ui.options.interactive == false then return button end
    Preview.BindSlotDrag(ui, button, Highlight)
    button:SetScript("OnClick", function()
        if button.skipDragClick then
            button.skipDragClick = false
            return
        end
        if ui.disposed then return end
        P.PreviewInteraction.Pick(button, ui.slots, function(target)
            if ui.disposed then return end
            ui.selectedSlot = target.slot
            if ui.options.onSelect then ui.options.onSelect(target.slot) end
            ui:Refresh()
        end, function(target)
            return Suite.DataTextSources[target.dataChoice]
        end, function(target) return target.dataKey end, ui.slots[Selection(ui)])
    end)
    return button
end

-- thickness: the bar's height, which its shape's corners must fit (STYLE > Shapes).
local function PaintBackdrop(ui, style, inset, thickness)
    local fade = style.backgroundEnabled and style.backgroundGradient
    ui.fill:SetTexture(Suite.ResolveTexture(style.backgroundTexture) or WHITE)
    local r, g, b = P.RGB(style.backgroundColor)
    ui.fill:SetVertexColor(r, g, b, style.backgroundOpacity / 100)
    ui.fill:SetShown(style.backgroundEnabled and not fade)
    ui.gradient:SetShown(fade == true)
    if fade then
        local fr, fg, fb = P.RGB(style.backgroundFadeColor)
        local opacity = style.backgroundOpacity / 100
        ui.gradient:SetGradient("VERTICAL", CreateColor(fr, fg, fb, opacity), CreateColor(r, g, b, opacity))
    end
    local shaped = Suite.ShapeDataTextStrip(ui, ui.sample, thickness, style, ui.fill, ui.gradient, ui.accent)
    Border(ui.edges, style.borderColor, style.borderSize * ui.pixel, style.borderEnabled and not shaped, .85)
    ui.accent:SetShown(style.accentEnabled)
    ui.accent:ClearAllPoints()
    local top = style.accentPosition == Suite.DataTextAccentPosition.TOP
    local point = top and "TOP" or "BOTTOM"
    ui.accent:SetPoint(point .. "LEFT", ui.sample, point .. "LEFT", top and inset or 0, 0)
    ui.accent:SetPoint(point .. "RIGHT", ui.sample, point .. "RIGHT")
    ui.accent:SetHeight(ui.pixel)
    local ar, ag, ab = P.RGB(style.accentColor)
    ui.accent:SetColorTexture(ar, ag, ab, .9)
    ui.badge:SetShown(style.bagBadge)
    ui.badge:SetSize(style.bagBadgeSize, style.bagBadgeSize)
    ui.badge:ClearAllPoints()
    ui.badge:SetPoint("LEFT", ui.sample, "LEFT", Data.Snap(4, ui.pixel), 0)
end

-- Keep the dense place array used by hit testing and dragging. Grow only to the last occupied place.
local function EnsureSlots(ui, config, prefix)
    for last = ui.maxSlots, #ui.slots + 1, -1 do
        if Suite.DataTextSourceKeys[config[prefix .. last]] then
            for slot = #ui.slots + 1, last do
                local button = NewSlot(ui, slot)
                ui.slots[slot] = button
                if ui.viewport then ui.view.input:Button(button) end
            end
            return
        end
    end
end

local function Entries(ui, config, style)
    local entries, prefix = {}, "bar" .. ui.bar .. "Slot"
    local vertical = config["bar" .. ui.bar .. "Vertical"]
    local font = Suite.ResolveFont(style.font) or Suite.GlobalFontPath()
    EnsureSlots(ui, config, prefix)
    for slot, button in ipairs(ui.slots) do
        local block = prefix .. slot
        local choice = config[block]
        button.dataKey, button.dataChoice = block, choice
        local source = choice and not config[block .. "Hidden"] and Suite.DataTextSourceKeys[choice]
        local compass = source == "compass"
        -- Only Compass.LayoutSlot stores this field; widget stand-ins answer any key.
        if not compass and rawget(button, "dataCompass") then Compass.ClearSlot(button) end
        button:SetShown(source ~= nil and source ~= false)
        button.divider:Hide()
        if source then
            P.StylePreviewFont(button.label, font, style.fontSize, OUTLINES[style.textOutline] or "OUTLINE",
                style.fontRendering, style.fontShadow, style.fontShadowOpacity, style.fontShadowDistance)
            button.label:SetJustifyH(ALIGN[style.textAlign] or "CENTER")
            if not compass then button.label:SetText(Data.Text(source, style, config, block)) end
            local progress = source == "progressBar"
            if progress then Suite.PrepareDataTextProgress(button, button.CreateTexture)
            elseif button.dataProgress then Suite.PaintDataTextProgress(button) end
            local textWidth = compass and (vertical and Compass.fallbackWidth or Compass.slotWidth)
                or progress and Suite.DataTextProgressWidth
                or button.label:GetUnboundedStringWidth() + P.DataTextsPreviewIcons.Width(source)
            entries[#entries + 1] = { button = button, block = block, textWidth = textWidth, progress = progress, source = source,
                compass = compass, placement = config[block .. "Placement"], weight = config[block .. "Weight"],
                limit = source == "broker" and config[block .. "MaxWidth"] or nil }
            Metadata(ui, button, "Slot" .. slot .. ".preview", Tr("Choose data for place %d"):format(slot))
        end
    end
    return entries
end

local function PaintSlot(ui, entry, config, style, ordinal, count, vertical, width, height)
    local button, block, pixel = entry.button, entry.block, ui.pixel
    local scale = (config[block .. "Scale"] or 100) / 100
    local left = Data.Snap(entry.offset, pixel)
    local right = Data.Snap(entry.offset + entry.length, pixel)
    button.slotScale = scale
    button:SetScale(scale)
    button:ClearAllPoints()
    if vertical then
        button:SetPoint("TOP", ui.sample, "TOP", 0, -left / scale)
        button:SetSize(width / scale, math.max(1, right - left) / scale)
    else
        button:SetPoint("LEFT", ui.sample, "LEFT", left / scale, 0)
        button:SetSize(math.max(1, right - left) / scale, height / scale)
    end
    local available = vertical and width / scale or (right - left) / scale
    local padding = math.max(0, math.min(Suite.DataTextPlacePadding(config[block .. "Padding"], style), (available - 4) / 2))
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", button, "LEFT", padding, 0)
    button.label:SetPoint("RIGHT", button, "RIGHT", -padding, 0)
    P.DataTextsPreviewIcons.Paint(button, entry.source, config[block .. "IconColor"], padding)
    if entry.progress then
        Suite.LayoutDataTextProgress(button, available, padding, pixel / scale)
        Suite.PaintDataTextProgress(button, .32, .42)
    elseif entry.compass then
        Compass.LayoutSlot(button, available, button:GetHeight(), padding, pixel / scale, style.accentColor)
        Compass.PaintSlot(button, 90, CreateFrame, button.CreateTexture)
    end
    local r, g, b = P.RGB(config[block .. "Background"] or "101010")
    button.fill:SetColorTexture(r, g, b, (config[block .. "Alpha"] or 0) / 100)
    Suite.ShapeDataTextBlock(button, ui.barShape, button.fill)
    Highlight(ui, button)
    local divider = button.divider
    divider:SetShown(style.separatorEnabled and ordinal < count)
    divider:ClearAllPoints()
    local size = style.separatorSize or 1
    local edge = (math.floor(right / pixel + .5) + math.floor((math.floor(style.gap / pixel + .5) - size) / 2)) * pixel
    local length = math.max(pixel, math.max(6, (vertical and width or height) - 2 * style.padding) * style.separatorLength / 100)
    if vertical then
        divider:SetPoint("TOP", ui.sample, "TOP", 0, -edge)
        divider:SetSize(length, size * pixel)
    else
        divider:SetPoint("LEFT", ui.sample, "LEFT", edge, 0)
        divider:SetSize(size * pixel, length)
    end
    local sr, sg, sb = P.RGB(style.separatorColor)
    divider:SetColorTexture(sr, sg, sb, .8)
end
local function ValueColor(style)
    local classHex = Data.PlayerClassHex()
    if not classHex then return end
    for switch, key in pairs(Suite.DataTextClassColors) do if style[switch] then style[key] = classHex end end
end
-- The selected element: a place is outlined; a bar-wide part outlines the bar.
local PART_NAMES = { bar = "Whole data bar", background = "Background", border = "Border", accent = "Accent line",
    separators = "Separators", bagBadge = "Bag medallion", text = "Text", places = "Places" }
local function RefreshSelection(ui)
    if ui.overviewActive then ui.selection:Hide() return end
    local target = ui.slots[Selection(ui)]
    if target and target:IsShown() and ui.options.onSelect then
        P.PreviewInteraction.Select(ui.selection, target, "Data texts", ui.openSelected, 2 * ui.pixel / math.max(.01, ui.fit * (target.slotScale or 1)))
        return
    end
    local part = ui.options.selectedPart and ui.options.selectedPart()
    local name = PART_NAMES[part]
    P.PreviewInteraction.Select(ui.selection, name and ui.sample:IsShown() and ui.sample or nil, name, nil, 2 * ui.pixel / math.max(.01, ui.fit))
end

-- The part under the cursor on the bar (not on a place): the bag medallion, the accent line, a
-- separator, the border, else the background (a bar without one: the whole bar).
local function Under(region, x, y, pad)
    if not (region and region:IsShown()) then return false end
    local left, bottom, width, height = P.PreviewResize.ScreenRect(region)
    if not left then return false end
    return x >= left - pad and x <= left + width + pad and y >= bottom - pad and y <= bottom + height + pad
end

local function ElementAt(ui)
    local x, y = GetCursorPosition()
    local pad = 4
    if Under(ui.badge, x, y, 0) then return "bagBadge" end
    if Under(ui.accent, x, y, pad) then return "accent" end
    for _, button in ipairs(ui.slots) do
        if button:IsShown() and Under(button.divider, x, y, pad) then return "separators" end
    end
    for _, edge in ipairs(ui.edges) do
        if Under(edge, x, y, pad) then return "border" end
    end
    if ui.fill:IsShown() or ui.gradient:IsShown() then return "background" end
    return "bar"
end

-- Clicks on the bar select its elements; empty space selects the whole bar. A drag still pans.
local function BindElementClicks(ui)
    local sample, viewport, pick = ui.sample, ui.viewport, ui.options.onElement
    if not (pick and viewport) then return end
    sample:EnableMouse(true)
    sample:RegisterForDrag("LeftButton")
    for _, script in ipairs({ "OnDragStart", "OnDragStop" }) do
        sample:SetScript(script, function()
            ui.panned = true
            viewport:GetScript(script)(viewport)
        end)
    end
    viewport:HookScript("OnDragStart", function() ui.panned = true end)
    local function Up(frame, button)
        local panned = ui.panned
        ui.panned = nil
        if button ~= "LeftButton" or panned or ui.disposed or ui.drag then return end
        pick(frame == sample and ElementAt(ui) or "bar")
    end
    sample:SetScript("OnMouseUp", Up)
    viewport:SetScript("OnMouseUp", Up)
end

local function PlaceCamera(ui, x, y)
    local maxX = math.max(0, (ui.sampleWidth * ui.fit - ui.viewWidth) / 2)
    local maxY = math.max(0, (ui.sampleHeight * ui.fit - ui.viewHeight) / 2)
    -- A magnified horizontal bar can also move vertically and vice versa.
    if ui.zoom and ui.zoom > ui.fitZoom then
        if maxX == 0 then maxX = (ui.viewWidth - ui.sampleWidth * ui.fit) / 2 end
        if maxY == 0 then maxY = (ui.viewHeight - ui.sampleHeight * ui.fit) / 2 end
    end
    x = math.max(-maxX, math.min(maxX, x))
    y = math.max(-maxY, math.min(maxY, y))
    ui.canPan = maxX > 0 or maxY > 0
    ui.view.x, ui.view.y = x, y
    local offset = ui.overviewActive and ui.layoutOverview and ui.layoutOverview(ui) or 0
    if not ui.stageMoved and ui.panX == x and ui.panY == y and ui.stageOffset == offset then return end
    ui.panX, ui.panY, ui.stageMoved, ui.stageOffset = x, y, false, offset
    ui.stage:ClearAllPoints()
    ui.stage:SetPoint("CENTER", ui.viewport, "CENTER", x, y + offset)
end

local function UpdateZoom(ui)
    local native = UIParent:GetEffectiveScale() / ui.viewport:GetEffectiveScale()
    ui.viewWidth = math.max(1, ui.width - 2 * VIEW_INSET - 16)
    ui.viewHeight = math.max(1, ui.height - ui.viewTop - VIEW_BOTTOM - (ui.footer or 0) - 12)
    local cap = 1
    if ui.overviewActive and not ui.vertical then cap = math.max(1, math.min(2, 48 / (native * ui.sampleHeight))) end
    local height = ui.overviewActive and math.max(1, ui.viewHeight - 116 - (ui.toolExtra or 0)) or ui.viewHeight
    local fitZoom = math.min(cap, ui.viewWidth / (ui.sampleWidth * native), height / (ui.sampleHeight * native))
    ui.fitZoom = fitZoom
    local zoom = ui.zoom or fitZoom
    local scale = zoom * native
    if ui.fit ~= scale then
        ui.fit = scale
        ui.sample:SetScale(scale)
    end
    if ui.viewZoom ~= zoom then
        ui.viewZoom = zoom
        ui.toolbar:Refresh()
    end
end
Preview.UpdateZoom = UpdateZoom
local function RevealSlot(ui, slot)
    for _, entry in ipairs(ui.entries) do
        if entry.button.slot == slot then
            local length = ui.vertical and ui.sampleHeight or ui.sampleWidth
            local center = (entry.offset + entry.length / 2 - length / 2) * ui.fit
            local half = entry.length * ui.fit / 2
            if ui.vertical then
                if math.abs(ui.panY - center) + half > ui.viewHeight / 2 then PlaceCamera(ui, ui.panX, center) end
            elseif math.abs(ui.panX + center) + half > ui.viewWidth / 2 then
                PlaceCamera(ui, -center, ui.panY)
            end
            return
        end
    end
end

-- The stage moves natively while held. Only the release resolves and clamps
-- the new position, so panning never repaints or polls the sample.
local function StopPan(ui, commit)
    local startX, startY = ui.panStartX, ui.panStartY
    if not startX then return end
    ui.panStartX, ui.panStartY = nil, nil
    ui.stage:StopMovingOrSizing()
    ui.stage:SetUserPlaced(false)
    local x, y = ui.panX, ui.panY
    if commit then
        ui.view.hand = true
        local cursorX, cursorY = GetCursorPosition()
        local scale = ui.viewport:GetEffectiveScale()
        x, y = x + (cursorX - startX) / scale, y + (cursorY - startY) / scale
    end
    PlaceCamera(ui, x, y)
end

local function SetZoom(ui, zoom)
    if not zoom then ui.view.hand, ui.view.part = nil, nil end
    if not ui.viewZoom or ui.zoom == zoom and (zoom or ui.panX == 0 and ui.panY == 0) then return end
    CancelDrag(ui)
    StopPan(ui, false)
    local previous = ui.fit
    ui.zoom, ui.view.part, ui.view.hand = zoom, nil, zoom ~= nil
    UpdateZoom(ui)
    local ratio = zoom and ui.fit / previous or 0
    PlaceCamera(ui, ui.panX * ratio, ui.panY * ratio)
    RefreshSelection(ui)
end

local function StepZoom(ui, direction)
    local current = ui.viewZoom
    if not current then return end
    if direction > 0 then
        for _, zoom in ipairs(ZOOM_STEPS) do
            if zoom > current + .001 then return SetZoom(ui, zoom) end
        end
    else
        for i = #ZOOM_STEPS, 1, -1 do
            if ZOOM_STEPS[i] < current - .001 then return SetZoom(ui, ZOOM_STEPS[i]) end
        end
    end
end

local function PlaceSample(ui, config, prefix)
    local point, x, y = "CENTER", 0, 8
    if ui.options.compact then
        point = DOCK_POINTS[config[prefix .. "Dock"]] or Suite.DataTextPoints[config[prefix .. "Point"]] or point
        x = point:find("LEFT", 1, true) and 12 or point:find("RIGHT", 1, true) and -12 or 0
        y = point:find("TOP", 1, true) and -8 or point:find("BOTTOM", 1, true) and 8 or 0
        x, y = x / ui.fit, y / ui.fit
    end
    ui.sample:ClearAllPoints()
    ui.sample:SetPoint(point, ui.host, point, x, y)
end

-- Hidden bars show the reason from the page.
local function PaintNote(ui)
    local text = ui.options.note and ui.options.note()
    ui.note:SetText(text or "")
    ui.note:SetShown(text ~= nil)
end

local function HideBar(ui)
    for _, button in ipairs(ui.slots) do button:Hide() end
    ui.sample:Hide()
    ui.entries = nil
    PaintNote(ui)
    P.PreviewInteraction.Select(ui.selection, nil)
end

local function DrawBar(ui, config, prefix, bar, viewport)
    local style = Suite.DataTextEffectiveStyle(config, bar)
    style.uiShape = config.uiShape
    local vertical = config[prefix .. "Vertical"] == true
    ui.vertical = vertical
    if vertical then style.bagBadge = false end
    ValueColor(style)
    ui.liveStyle = style
    ui.pixel = S.PixelUnit and S.PixelUnit() or 1
    local entries = Entries(ui, config, style)
    local span = viewport and (vertical and viewport.height or viewport.width)
        or (vertical and UIParent:GetHeight() or UIParent:GetWidth())
    local width, height, inset = Data.Layout(entries, config, bar, style, ui.pixel, span)
    local badge = style.bagBadge and style.bagBadgeSize or 0
    ui.sample:SetSize(width, height)
    ui.entries = entries
    if ui.setup then
        ui.fit = 1
    elseif ui.viewport then
        ui.sampleWidth, ui.sampleHeight = math.max(1, width), math.max(1, height, badge)
        UpdateZoom(ui)
        PlaceCamera(ui, ui.panX, ui.panY)
        local selected = Selection(ui)
        if ui.revealedBar ~= bar or ui.revealedSlot ~= selected then
            ui.revealedBar, ui.revealedSlot = bar, selected
            RevealSlot(ui, selected)
        end
    else
        local availableHeight = ui.height - (ui.options.compact and 16 or 86)
        local fit = math.min(1, (ui.width - 24) / math.max(1, width), availableHeight / math.max(1, height, badge))
        ui.fit = math.max(.01, fit)
        ui.sample:SetScale(ui.fit)
        PlaceSample(ui, config, prefix)
    end
    ui.sample:Show()
    PaintBackdrop(ui, style, inset, config[prefix .. "Height"])
    for i, entry in ipairs(entries) do PaintSlot(ui, entry, config, style, i, #entries, vertical, width, height) end
end

local function Paint(ui)
    CancelDrag(ui)
    StopPan(ui, false)
    if ui.disposed or not ui.host:IsVisible() then return end
    local bar = ui.barId
    if type(bar) == "function" then bar = bar() end
    if ui.options.scopeInfo then ui.options.scopeInfo(ui, bar) end
    if not bar then return HideBar(ui) end
    ui.note:Hide()
    ui.bar = bar
    ui.rawConfig = ui.options.config ~= nil and ReadConfig(ui) or P.PreviewConfig(ID, ui.host, Paint, ui)
    local config, prefix = ui.config, "bar" .. bar
    if config.enabled == false or not config[prefix .. "Enabled"] then return HideBar(ui) end
    DrawBar(ui, config, prefix, bar)
    RefreshSelection(ui)
end

-- The viewport sits under the toolbar and above the selection bar row and the fields.
local function PlaceViewport(ui)
    ui.viewport:ClearAllPoints()
    ui.viewport:SetPoint("TOPLEFT", ui.host, "TOPLEFT", VIEW_INSET, -ui.viewTop)
    ui.viewport:SetPoint("BOTTOMRIGHT", ui.host, "BOTTOMRIGHT", -VIEW_INSET, VIEW_BOTTOM + (ui.footer or 0))
end

-- Room for toolbar, viewport, selection and fields.
local function ReportHeight(ui)
    local report = ui.options.onContent
    if report then report(ui.viewTop + MIN_VIEW + 12 + VIEW_BOTTOM + (ui.footer or 0)) end
end

local function BuildViewport(ui, chrome)
    local viewport = CreateFrame("Frame", nil, ui.host, "BackdropTemplate")
    ui.viewTop = TOOL_TOP + (ui.options.scopeHeight or 0) + TOOLBAR_ROW + P.PreviewToolbar.BELOW
    ui.viewport = viewport
    PlaceViewport(ui)
    viewport:SetClipsChildren(true)
    viewport:EnableMouse(true)
    if chrome and chrome.ApplyPreviewChrome then
        chrome.ApplyPreviewChrome(viewport, "canvas", T)
    else
        local backdrop = viewport:CreateTexture(nil, "BACKGROUND")
        backdrop:SetAllPoints(viewport)
        backdrop:SetColorTexture(.07, .09, .12, .96)
    end
    local guide = viewport:CreateTexture(nil, "BACKGROUND", nil, -1)
    guide:SetColorTexture(.65, .78, .87, .16)
    guide:SetPoint("TOP", viewport, "TOP", 0, -6)
    guide:SetPoint("BOTTOM", viewport, "BOTTOM", 0, 6)
    guide:SetWidth(1)
    local stage = CreateFrame("Frame", nil, viewport)
    stage:SetSize(1, 1)
    stage:SetMovable(true)
    ui.stage, ui.stageMoved = stage, true
    ui.panX, ui.panY = 0, 0
    viewport:RegisterForDrag("LeftButton")
    viewport:SetScript("OnDragStart", function()
        if ui.canPan and not ui.drag and not ui.panStartX then
            ui.panStartX, ui.panStartY = GetCursorPosition()
            ui.stageMoved = true
            stage:StartMoving()
        end
    end)
    viewport:SetScript("OnDragStop", function() StopPan(ui, true) end)
end

-- Keep the real-size action in Help on the overview.
local function BuildToolbar(ui)
    local zoom = P.PreviewToolbar.ZoomActions({
        fit = function() SetZoom(ui) end, one = function() SetZoom(ui, 1) end,
        step = function(direction) StepZoom(ui, direction) end,
        percent = function() return ("%d%%"):format(math.floor((ui.viewZoom or 1) * 100 + .5)) end })
    local function Detail() return not ui.overviewActive end
    zoom[3].shown, zoom[5].shown = Detail, Detail
    local help = { id = "help", label = "?", title = "Preview", tip = "Click a bar to change it or use Fit to see the whole bar.",
        shown = function() return ui.overviewActive end,
        run = function(button)
            P.ContextMenu(button, function(_, menu)
                menu:CreateButton(Tr("Real size"), zoom[5].run)
            end)
        end }
    ui.toolbar = P.PreviewToolbar.New(ui.host, {
        actions = { zoom[2], zoom[3], zoom[4], zoom[1], zoom[5], help },
        onHeight = function(height)
            ui.viewTop = TOOL_TOP + (ui.options.scopeHeight or 0) + (height > 0 and height + P.PreviewToolbar.BELOW or 0)
            PlaceViewport(ui)
            ui.revealedBar = nil
            ReportHeight(ui)
            ui:Refresh()
        end,
    })
    ui.toolbar:SetPoint("TOPLEFT", ui.host, "TOPLEFT", TOOL_TOP, -TOOL_TOP)
    -- The view onto a place picked in the list or found by the search (P.PreviewToolbar.FocusPart, DataTextsShell
    -- Adapter.Focus); the zoom tools and the wheel end it (SetZoom).
    local view = { canvas = ui.viewport, x = 0, y = 0 }
    function view.Step(direction) StepZoom(ui, direction) end
    function view.Fit() return ui.fitZoom end
    function view.Current() return ui.viewZoom end
    function view.Set(zoom)
        SetZoom(ui, zoom)
        view.hand = nil
        PlaceCamera(ui, 0, 0)
    end
    function view.Pan(x, y) if ui.viewZoom then PlaceCamera(ui, x, y) end end
    ui.view = view
end

local function Backdrop(ui, sample)
    ui.sample = sample
    ui.fill = sample:CreateTexture(nil, "BACKGROUND")
    ui.fill:SetAllPoints(sample)
    ui.gradient = sample:CreateTexture(nil, "BACKGROUND")
    ui.gradient:SetTexture(WHITE)
    ui.gradient:SetAllPoints(sample)
    ui.edges = Edges(sample, "BORDER")
    ui.accent = sample:CreateTexture(nil, "ARTWORK")
    ui.badge = sample:CreateTexture(nil, "OVERLAY")
    ui.badge:SetTexture(BADGE)
end

Preview.Backdrop, Preview.PaintBackdrop = Backdrop, PaintBackdrop
Preview.ValueColor, Preview.Outlines = ValueColor, OUTLINES

local function MakeCanvas(ui)
    local parent = ui.stage or ui.host
    local sample = CreateFrame("Frame", nil, parent)
    sample:SetPoint("CENTER", parent, "CENTER", 0, ui.viewport and 0 or (ui.options.compact and 0 or 8))
    Backdrop(ui, sample)
end

function Preview.PaintSetup(ui, config, bar, viewport)
    if not ui.sample then MakeCanvas(ui) end
    ui.bar, ui.config = bar, config
    DrawBar(ui, config, "bar" .. bar, bar, viewport)
end

local function LayoutWidth(ui)
    local width = ui.width
    local selectionWidth = math.max(24, width - 24)
    ui.selection:SetWidth(selectionWidth)
    local labelWidth = selectionWidth - ui.selection.button:GetWidth()
    ui.selection.label:SetWidth(math.max(20, labelWidth - 28))
    ui.selection.label:SetShown(labelWidth >= 68)
end

local function Lifecycle(ui)
    function ui:Refresh() Paint(self) end
    function ui:SetBar(bar)
        self.selectedSlot = nil
        self.barId = bar
        self:Refresh()
    end
    function ui:SetSelectedSlot(slot)
        self.selectedSlot = slot
        self:Refresh()
    end
    -- Move the selection and viewport above the exact fields.
    function ui:SetFooter(height)
        if self.footer == height or not self.viewport then return end
        self.footer = height
        self.selection:SetPoint("BOTTOMLEFT", self.host, "BOTTOMLEFT", 12, 8 + height)
        PlaceViewport(self)
        ReportHeight(self)
        self.revealedBar = nil
        self:Refresh()
    end
    function ui:Dispose()
        CancelDrag(self)
        StopPan(self, false)
        self.disposed = true
        self.host:Hide()
    end
    ui.host:SetScript("OnShow", function() ui:Refresh() end)
    ui.host:SetScript("OnSizeChanged", function(_, width, height)
        ui.width, ui.height, ui.revealedBar = width, height, nil
        LayoutWidth(ui)
        if ui.toolbar then
            ui.toolbar:Refresh()
            ui.toolbar:Layout(width - 2 * TOOL_TOP)
        end
        ui:Refresh()
    end)
    ui.host:SetScript("OnHide", function()
        CancelDrag(ui)
        StopPan(ui, false)
        for _, button in ipairs(ui.slots) do button.hovered = nil end
    end)
    M.TrackRefresh(ui.ctx, function() ui:Refresh() end)
end

local function ConfigView(ui)
    return setmetatable({}, { __index = function(_, key)
        local value = ui.rawConfig and ui.rawConfig[key]
        if value ~= nil then return value end
        local rule = P.catalog[ID].rules[key]
        return rule and rule.default
    end })
end

function Preview.Build(ctx, parent, barId, options)
    options = options or {}
    local width, height = options.width or 640, options.height or 180
    local host = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    local x, y = options.x or 16, options.y or -16
    host:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    host:SetSize(width, height)
    host:SetClipsChildren(true)
    local ui = { host = host, frame = host, barId = barId, options = options, ctx = ctx, slots = {}, pixel = 1,
        width = width, height = height, bottomY = (options.y or -16) - height, maxSlots = Suite.DataTextSlotLimit }
    ui.config = ConfigView(ui)
    local chrome = M.PreviewHelpers
    local zoomable = not options.compact and options.interactive ~= false
    if chrome and chrome.ApplyPreviewChrome then chrome.ApplyPreviewChrome(host, zoomable and "outer" or "canvas", T) end
    if zoomable then
        BuildViewport(ui, chrome)
        BuildToolbar(ui)
    end
    ui.note = T.Font(ui.viewport or host, "GameFontDisableSmall", "", T.colors.muted)
    ui.note:SetPoint("LEFT", ui.viewport or host, "LEFT", 16, 0)
    ui.note:SetPoint("RIGHT", ui.viewport or host, "RIGHT", -16, 0)
    ui.note:SetJustifyH("CENTER")
    ui.note:Hide()
    ui.openSelected = function() ui.options.onSelect(Selection(ui)) end
    local hint = options.onElement and "Click a part to change it"
        or options.onMove and "Click a data text to edit it. Drag to reorder."
        or "Sample values. Click a data text to edit it."
    ui.selection = P.PreviewInteraction.Bar(ctx, host, width - 24, hint)
    ui.selection:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 12, 8)
    ui.selection:SetShown(not options.compact and options.interactive ~= false)
    MakeCanvas(ui)
    BindElementClicks(ui)
    if ui.view then
        local input = P.PreviewCanvas.BindView(ui.view, ui.viewport, {
            nativeLeft = true, busy = function() return ui.drag or ui.panStartX end,
            scroll = P.PreviewCanvas.MenuScroll,
        })
        input:Surface(ui.sample)
    end
    Lifecycle(ui)
    ui:Refresh()
    return ui
end
