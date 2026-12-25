local _, P = ...
local S = P.Suite
local LAYOUT, PLACEMENT = P.NS.DataTextLayout, P.NS.DataTextPlacement
local Geometry = {}
local ProgressWidth, LayoutProgress = P.NS.DataTextProgressWidth, P.NS.LayoutDataTextProgress
local Compass = P.NS.Compass
P.DataTextGeometry = Geometry
local floor, ceil = math.floor, math.ceil
local Snap, Color = P.Appearance.Snap, P.Appearance.Color
local layoutSlots, layoutWidths, layoutLeft = {}, {}, {}

-- The broker width limit of a place, or nil.
local function BrokerLimit(button)
    local extra = button.extra
    return extra and extra.kind == "broker" and extra.maxWidth or nil
end

local function ReadSlotSettings(config, bar, button, index)
    local key = bar.prefix .. "Slot" .. (button.slot or index)
    button.layoutScale = (config[key .. "Scale"] or 100) / 100
    button.layoutPadding = P.NS.DataTextPlacePadding(config[key .. "Padding"], bar.style)
    button.layoutWeight = config[key .. "Weight"] or 100
    button.layoutPlacement = config[key .. "Placement"]
end

-- The text and font have one writer (DataTexts.lua). A text update
-- invalidates its own slot; a style refresh invalidates every slot.
local function TextWidth(button)
    local width = button.layoutTextWidth
    if width == nil then
        width = ceil(button.label:GetUnboundedStringWidth())
        button.layoutTextWidth = width
    end
    return width
end
Geometry.TextWidth = TextWidth

-- Fixed bars divide their width by the configured shares. Fit mode uses
-- the current text widths and may grow the bar.
local function SlotWidths(bar, count, config)
    local style, widths = bar.style, layoutWidths
    local pixel = bar.pixelUnit or 1
    local fit = config[bar.layoutKey] == LAYOUT.FIT
    local configuredWidth = bar.length or Snap(config[bar.widthKey], pixel)
    local inset = not bar.vertical and style.bagBadge and Snap(style.bagBadgeSize + 8, pixel) or 0
    local gaps = (count - 1) * Snap(style.gap, pixel)
    local total = 0
    for i = 1, count do
        local button = layoutSlots[i]
        if fit then
            local textWidth = button.source == "compass" and (bar.vertical and Compass.fallbackWidth or Compass.slotWidth)
                or button.source == "progressBar" and ProgressWidth or TextWidth(button)
            local scale = button.layoutScale
            local iconWidth = button.extra and P.DataTextSources.IconWidth(button) or 0
            local padding = iconWidth > 0 and (button.extra.padding or 0)
                or Snap(button.layoutPadding, pixel / scale)
            -- Text, icon and inset measurements are local to the scaled slot.
            -- Round its demand up in bar pixels before distributing space.
            local demand = (textWidth + iconWidth + 2 * padding) * scale
            widths[i] = ceil(math.max(44, demand) / pixel) * pixel
        else
            widths[i] = button.layoutWeight
        end
        total = total + widths[i]
    end
    local needed = configuredWidth
    if fit and not config[bar.prefix .. "FullScreen"] then
        needed = Snap(math.min(900, math.max(configuredWidth, total + gaps + inset)), pixel)
    end
    bar.layoutLength = needed
    if bar.vertical then
        bar.frame:SetHeight(needed)
    elseif bar.frame:GetWidth() ~= needed then
        bar.frame:SetWidth(needed)
    end
    local ratio = math.max(0, needed - inset - gaps) / math.max(1, total)
    for i = 1, count do
        widths[i] = widths[i] * ratio
        local limit = BrokerLimit(layoutSlots[i])
        if limit then widths[i] = math.min(widths[i], limit) end
    end
end

-- A centered slot splits the bar into two disjoint regions. Other slots
-- retain their order on either side; the first fill slot uses spare space
-- in its region. Broker limits remain absolute after every redistribution.
local function Segment(first, last, left, right, gap)
    if first > last then return end
    local total, fill = 0, nil
    for i = first, last do
        total = total + layoutWidths[i]
        if not fill and layoutSlots[i].layoutPlacement == PLACEMENT.FILL then fill = i end
    end
    local available = math.max(0, right - left - (last - first) * gap)
    if total > available then
        local ratio = available / math.max(1, total)
        for i = first, last do layoutWidths[i] = layoutWidths[i] * ratio end
    elseif fill then
        local width = layoutWidths[fill] + available - total
        local limit = BrokerLimit(layoutSlots[fill])
        layoutWidths[fill] = limit and math.min(width, limit) or width
    end
    for i = first, last do
        layoutLeft[i] = left
        left = left + layoutWidths[i] + gap
    end
end

local function PlaceDivider(bar, index, x, height)
    local style = bar.style
    local divider = bar.dividers[index]
    if not divider then
        divider = S.CreateTexture(bar.visual, nil, "ARTWORK")
        bar.dividers[index] = divider
        Color(divider, style.separatorColor, .8)
    end
    divider:ClearAllPoints()
    local pixel = bar.pixelUnit or 1
    local size = style.separatorSize or 1
    local edge = (floor(x / pixel + 0.5) + floor((floor(style.gap / pixel + 0.5) - size) / 2)) * pixel
    local length = math.max(pixel, Snap(math.max(6, height - 2 * Snap(style.padding, pixel)) * style.separatorLength / 100, pixel))
    if bar.vertical then
        divider:SetPoint("TOP", bar.frame, "TOP", 0, -edge)
        divider:SetSize(length, size * pixel)
    else
        divider:SetPoint("LEFT", bar.frame, "LEFT", edge, 0)
        divider:SetSize(size * pixel, length)
    end
    divider:Show()
end

local function PlaceSlot(bar, button, index, config, extra, valueChanged)
    local style, pixel = bar.style, bar.pixelUnit or 1
    local width = layoutWidths[index]
    local height = Snap(config[bar.heightKey], pixel)
    local left, right = Snap(layoutLeft[index], pixel), Snap(layoutLeft[index] + width, pixel)
    -- A new text width can still snap to the same placement. Supplemental
    -- icons, compass and progress have their own layout work on this path.
    if valueChanged and button.layoutLeft == left and button.layoutRight == right and button.layoutHeight == height
        and not button.extra and button.source ~= "compass" and button.source ~= "progressBar" then return right, height end
    button.layoutLeft, button.layoutRight, button.layoutHeight = left, right, height
    local scale = button.layoutScale
    button:ClearAllPoints()
    if bar.vertical then
        button:SetPoint("TOP", bar.frame, "TOP", 0, -left / scale)
        button:SetSize(height / scale, math.max(0, right - left) / scale)
    else
        button:SetPoint("LEFT", bar.frame, "LEFT", left / scale, 0)
        button:SetSize(math.max(0, right - left) / scale, height / scale)
    end
    local labelSpan = (bar.vertical and height or right - left) / scale
    local inset = Snap(math.max(0, math.min(button.layoutPadding, floor((labelSpan - 4) / 2))), pixel / scale)
    button.labelInset = inset
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", button, "LEFT", inset, 0)
    button.label:SetPoint("RIGHT", button, "RIGHT", -inset, 0)
    if button.source == "progressBar" then
        LayoutProgress(button, (bar.vertical and height or right - left) / scale, inset, pixel / scale)
    elseif button.source == "compass" then
        Compass.LayoutSlot(button, button:GetWidth(), button:GetHeight(), inset, pixel / scale, style.accentColor)
    end
    extra.Paint(button, true)
    return right, height
end

-- Auto-layout bars relayout on value changes, so this allocates nothing.
-- Every frame it moves is an ordinary frame: layout is allowed in combat.
function Geometry.Layout(bar, config, extra, valueChanged)
    local style, slots, widths = bar.style, layoutSlots, layoutWidths
    local pixel = bar.pixelUnit or 1
    local count = 0
    for i = 1, #bar.slots do
        local button = bar.slots[i]
        if button.source then
            count = count + 1
            if not valueChanged or not button.layoutScale then ReadSlotSettings(config, bar, button, i) end
            slots[count] = button
        end
    end
    for _, divider in pairs(bar.dividers) do divider:Hide() end
    if count == 0 then return end
    SlotWidths(bar, count, config)
    local start = not bar.vertical and style.bagBadge and Snap(style.bagBadgeSize + 8, pixel) or 0
    local length = bar.layoutLength or bar.length or bar.frame:GetWidth()
    local gap = Snap(style.gap, pixel)
    local center
    for i = 1, count do
        if slots[i].layoutPlacement == PLACEMENT.CENTER then
            center = i
            break
        end
    end
    if center then
        widths[center] = math.min(widths[center], math.max(0, length - 2 * start))
        local left = (length - widths[center]) / 2
        layoutLeft[center] = left
        Segment(1, center - 1, start, left - gap, gap)
        Segment(center + 1, count, left + widths[center] + gap, length, gap)
    else
        Segment(1, count, start, length, gap)
    end
    for i = 1, count do
        local right, height = PlaceSlot(bar, slots[i], i, config, extra, valueChanged)
        if i < count and style.separatorEnabled then PlaceDivider(bar, i, right, height) end
    end
end
