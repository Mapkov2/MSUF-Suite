local _, P = ...
local List, T = P.ElementList, P.T
local PAD, SUB = List.PAD, List.SUB

-- Read wrapped glyph height after assigning the drawable width. Center-anchored native status text clips at narrow widths.
local function WrappedHeight(font, width)
    font:SetWidth(math.max(1, width))
    local height = font:GetStringHeight()
    if type(height) == "number" and height > 0 then return math.ceil(height) + 3 end
    local size = font.GetFont and select(2, font:GetFont())
    local measure = font.GetUnboundedStringWidth or font.GetStringWidth
    return math.ceil((tonumber(size) or 12) * (measure(font) > width and 2.5 or 1.3)) + 3
end

local function PlaceValue(row, width)
    local label, status, control = row.text, row.status, row.rightControl
    if control and not control:IsShown() then control = nil end
    local controlWidth = control and PAD + control:GetWidth() + (row.lock and 5 or 0) or 0
    if row.switchLock and row.switchLock:IsShown() then controlWidth = controlWidth + row.switchLock:GetWidth() + 3 end
    local statusText = row._lastStatusText
    if statusText == nil then statusText = status:GetText() or "" end
    local fontKey = label._msuf2AppliedFontKey
    if row._placeW == width and row._placeCtrlW == controlWidth and row._placeLabel == row.label
        and row._placeStatus == statusText and row._placeBaseH == row.baseHeight
        and row._placeInset == row.labelInset and row._placeLeft == row.labelLeft and row._placeFontKey == fontKey then
        return
    end
    row._placeW, row._placeCtrlW, row._placeLabel, row._placeStatus = width, controlWidth, row.label, statusText
    row._placeBaseH, row._placeInset, row._placeLeft, row._placeFontKey = row.baseHeight, row.labelInset, row.labelLeft, fontKey
    local space, measure = math.max(1, width - row.labelInset - controlWidth), label.GetUnboundedStringWidth or label.GetStringWidth
    local nameWidth, valueWidth = measure(label), statusText ~= "" and measure(status) or 0
    local stacked = valueWidth > 0 and nameWidth + valueWidth + 4 > space
        and (not row.sub or valueWidth + 7 > space / 2)
    local valueSpace = stacked and space or math.min(space, valueWidth + 3)
    local nameSpace = stacked and space or math.max(1, space - (valueWidth > 0 and valueSpace + 4 or 0))
    local nameHeight = WrappedHeight(label, nameSpace)
    local valueHeight = valueWidth > 0 and WrappedHeight(status, valueSpace) or 0
    if row.sub then P.EditorHomesList.PlaceSubtitle(row, space, width) end
    local subHeight = row.sub and math.max(SUB, math.ceil(row.sub:GetStringHeight() or 0)) or 0
    local pad = row.def and row.def.quiet and not T.editorType and 8 or 0
    local height = math.max(row.baseHeight, 6 + subHeight + (stacked and nameHeight + valueHeight or math.max(nameHeight, valueHeight))) + pad * 2
    label:ClearAllPoints()
    status:ClearAllPoints()
    label:SetJustifyV("TOP") status:SetJustifyV("TOP")
    label:SetPoint("TOPLEFT", row, "TOPLEFT", row.labelLeft, (row.sub or stacked) and -3 - pad or (nameHeight - height) / 2)
    if row.hasDot then
        row.dot:ClearAllPoints()
        row.dot:SetPoint("LEFT", label, "LEFT", math.ceil(math.min(nameWidth, nameSpace)) + 5, 0)
    end
    if row.sub then row.sub:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, 0) end
    local valueY = stacked and -3 - nameHeight - subHeight or row.sub and -3 - pad or (valueHeight - height) / 2
    status:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8 - controlWidth, valueY)
    label:SetHeight(nameHeight)
    status:SetHeight(math.max(1, valueHeight))
    row:SetHeight(height)
    row._placeH = height
end

function List.Place(region, content, y, width)
    if region._placeContent ~= content or region.listY ~= y then
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        region._placeContent = content
    end
    if region._placeRegionW ~= width then region:SetWidth(width) region._placeRegionW = width end
    if not region:IsShown() then region:Show() end
    if region.labelLeft then
        PlaceValue(region, width)
    elseif region.baseHeight then
        local label = region.title or region.text
        local fontKey = label._msuf2AppliedFontKey
        if region._hdrW ~= width or region._hdrFont ~= fontKey or region._hdrCount ~= region._lastCountText
            or region._hdrLabel ~= region.label or region._hdrBaseH ~= region.baseHeight or region._hdrInset ~= region.labelInset then
            region._hdrW, region._hdrFont, region._hdrCount, region._hdrLabel = width, fontKey, region._lastCountText, region.label
            region._hdrBaseH, region._hdrInset = region.baseHeight, region.labelInset
            local measure, trailing = label.GetUnboundedStringWidth or label.GetStringWidth, region.count
            local free = math.max(1, width - region.labelInset - (trailing and trailing:GetStringWidth() or 0))
            label:SetWidth(free)
            local height, natural = region.baseHeight, measure(label)
            if region.fitCaption then region:fitCaption(free, natural) end
            if natural > free + 1 then
                local size = label.GetFont and select(2, label:GetFont())
                height = math.max(height, math.ceil((tonumber(size) or height - 6) * 2.5) + 6)
            end
            region:SetHeight(height)
            label:SetHeight(math.max(1, height - 6))
            region._placeH = height
        end
    end
    region.listY = y
    return y + (region._placeH or region:GetHeight())
end
