local _, P = ...
local S = P.Suite
-- Pooled bar rows. Styling (fonts, anchors, textures) runs only when the
-- style generation changes; painting writes content, memoizes plain values
-- and hands secret values straight to C sinks (StatusBar, FontString,
-- AbbreviateNumbers). Secrets are never compared, stored as memo or used as keys.
local D = P.DamageMeter
local M = D.M
local Public, Finite, Num = S.Public, S.Finite, D.Num
-- The client's secret test (Platform.lua) for the row paint.
local IsSecret = P.NS.IsSecret
local Client = P.NS.Client
local countOnly, perSecondType = D.countOnly, D.perSecond
local HUGE = math.huge
local TYPE, ICON, ROW_BORDER, VALUE_FORMAT = D.TYPE, D.ICON, D.ROW_BORDER, D.VALUE_FORMAT
local RATE_ONLY, PRIMARY_ONLY = VALUE_FORMAT.RATE, VALUE_FORMAT.PRIMARY
local COLUMNS, CUSTOM = VALUE_FORMAT.COLUMNS, VALUE_FORMAT.CUSTOM
local THREAT, DEATHS, Short = D.THREAT, TYPE.Deaths, D.Short
local floor, format = math.floor, string.format
local CLASS_SHEET = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local gradientDirections = {
    { "gradientLeft", "HORIZONTAL", true },
    { "gradientRight", "HORIZONTAL", false },
    { "gradientUp", "VERTICAL", false },
    { "gradientDown", "VERTICAL", true },
}
local ranks = setmetatable({}, {
    __index = function(list, index)
        local text = index .. "."
        list[index] = text
        return text
    end
})
D.ranks = ranks
local percents = setmetatable({}, {
    __index = function(list, value)
        local text = value .. "%"
        list[value] = text
        return text
    end
})
D.percents = percents
local separators = { [VALUE_FORMAT.PARENTHESES] = "%s (%s)", [VALUE_FORMAT.BAR] = "%s | %s" }
local separatorsPct = { [VALUE_FORMAT.PARENTHESES] = "%s (%s) %d%%", [VALUE_FORMAT.BAR] = "%s | %s %d%%" }
-- The values of the custom layout, in the valueOrder choices' order.
local TOTAL, RATE, PERCENT = 1, 2, 3
local customOrders = {
    { TOTAL, RATE, PERCENT }, { TOTAL, PERCENT, RATE }, { RATE, TOTAL, PERCENT },
    { RATE, PERCENT, TOTAL }, { PERCENT, TOTAL, RATE }, { PERCENT, RATE, TOTAL },
}
-- Select only the configured arguments, keeping their count exact for native text sinks.
local customArguments = {
    [1] = function(total) return total end,
    [12] = function(total, rate) return total, rate end,
    [13] = function(total, _, percent) return total, percent end,
    [21] = function(total, rate) return rate, total end,
    [31] = function(total, _, percent) return percent, total end,
    [123] = function(total, rate, percent) return total, rate, percent end,
    [132] = function(total, rate, percent) return total, percent, rate end,
    [213] = function(total, rate, percent) return rate, total, percent end,
    [231] = function(total, rate, percent) return rate, percent, total end,
    [312] = function(total, rate, percent) return percent, total, rate end,
    [321] = function(total, rate, percent) return percent, rate, total end,
}
local customPatterns = {
    { "%s", "%s %s", "%s %s %s" },
    { "%s", "%s (%s)", "%s (%s) (%s)" },
    { "%s", "%s [%s]", "%s [%s] [%s]" },
    { "%s", "%s | %s", "%s | %s | %s" },
    { "%s", "%s / %s", "%s / %s / %s" },
    { "%s", "%s - %s", "%s - %s - %s" },
}

local function NewValueColumn(row, width, size, style)
    local text = S.CreateFontString(row.valueHost or row.bar, nil, "OVERLAY")
    text:SetJustifyH("RIGHT")
    text:SetWordWrap(false)
    if width <= 0 then D.FontStyle(text, size, "values", style) end -- A hidden column gets SetText too, which needs a font.
    return text
end

local function PlaceValueColumn(text, reference, point, x, y, width, size, style)
    text:ClearAllPoints()
    text:SetWidth(width)
    text:SetPoint("RIGHT", reference, point, x, y)
    D.FontStyle(text, size, "values", style)
    text:Show()
end

local function StyleValueColumns(row, vx, vy, size)
    local style, c, win = row.menuStyle or M.style, row.menuConfig or M.config, row.win
    local meterType = win and win.meterType
    local enabled = row.kind == "list" and win and COLUMNS and style.numberFormat == COLUMNS
        and meterType ~= THREAT and meterType ~= DEATHS
    local total = row.valueText
    row.columns = enabled
    if not enabled then
        if row.rateText then
            total:SetWidth(0)
            row.rateText:Hide()
            row.percentText:Hide()
        end
        return
    end
    local totalWidth = c.totalColumnWidth or 48
    local rateWidth = not countOnly[meterType] and (c.rateColumnWidth or 44) or 0
    local percentWidth = style.percent and (c.percentColumnWidth or 34) or 0
    if not row.rateText then
        row.rateText = NewValueColumn(row, rateWidth, size, style)
        row.percentText = NewValueColumn(row, percentWidth, size, style)
    end
    local rate, percent = row.rateText, row.percentText
    local width = win.frame:GetWidth()
    local scale = Finite(width) and math.min(1, math.max(1, width - 64) / (totalWidth + rateWidth + percentWidth)) or 1
    total:SetWidth(totalWidth * scale)
    local edge, point, x, y = row.bar, "RIGHT", -3 + vx, style.baseline + vy
    if percentWidth > 0 then
        PlaceValueColumn(percent, edge, point, x, y, percentWidth * scale, size, style)
        edge, point, x, y = percent, "LEFT", -4, 0
    else
        percent:Hide()
    end
    if rateWidth > 0 then
        PlaceValueColumn(rate, edge, point, x, y, rateWidth * scale, size, style)
        edge, point, x, y = rate, "LEFT", -4, 0
    else
        rate:Hide()
    end
    total:ClearAllPoints()
    total:SetPoint("RIGHT", edge, point, x, y)
end

function D.Atlas(texture, atlas)
    if C_Texture.GetAtlasInfo(atlas) then
        texture:SetAtlas(atlas)
        return true
    end
    return false
end

function D.FontStyle(fontString, size, role, palette)
    palette = palette or M.style
    local style = role and palette.fonts[role] or palette
    S.SetStyledFont(fontString, style.font, size, style.outline, style.rendering,
        style.shadow, style.shadowOpacity, style.shadowDistance)
    fontString:SetAlpha(style.textAlpha)
end

-- kind: "list" (meter rows), "spell" (breakdown panel) or "tip" (hover breakdown).
function D.CreateRow(parent, win, kind)
    local row = S.CreateFrame("Button", nil, parent)
    row.win, row.kind = win, kind
    local bar = S.CreateFrame("StatusBar", nil, row)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    row.bar = bar
    D.CreateRowSurfaces(row)
    row.track = S.CreateTexture(bar, nil, "BACKGROUND")
    row.icon = S.CreateTexture(row.iconHost or row, nil, "ARTWORK")
    row.iconShown = true
    row.rankText = S.CreateFontString(row.nameHost or bar, nil, "OVERLAY")
    row.nameText = S.CreateFontString(row.nameHost or bar, nil, "OVERLAY")
    row.valueText = S.CreateFontString(row.valueHost or bar, nil, "OVERLAY")
    row.nameText:SetJustifyH("LEFT")
    row.valueText:SetJustifyH("RIGHT")
    row.rankText:SetWordWrap(false)
    row.nameText:SetWordWrap(false)
    row.valueText:SetWordWrap(false)
    -- A click-through window (Window.lua D.ApplyMouse) makes its new rows deaf too.
    if kind == "tip" or win.passive then row:EnableMouse(false) end
    if kind ~= "tip" then
        local highlight = S.CreateTexture(row, nil, "HIGHLIGHT")
        highlight:SetAllPoints(row)
        highlight:SetColorTexture(1, 1, 1, .08)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:EnableMouseWheel(true)
        for script, handler in pairs(kind == "list" and D.listScripts or D.spellScripts) do row:SetScript(script, handler) end
    end
    return row
end

function D.AnchorRow(row, parent, slot)
    local style, c = row.win and row.win.menuStyle or M.style, row.win and row.win.menuConfig or M.config
    local offset = -(slot - 1) * (style.barHeight + style.spacing)
    local x, y = 0, 0
    if row.kind == "list" then x, y = c.barsOffsetX, c.barsOffsetY end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", x, offset + y)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", x, offset + y)
end

function D.ClearMemo(row)
    row.rank, row.rawName, row.class, row.iconKey, row.iconZoom, row.spellID = nil, nil, nil, nil, nil, nil
    row.mA, row.mB, row.mP, row.mF = nil, nil, nil, nil
    row.percentPainted, row.heatGen, row.spellPet = nil, nil, nil
    row.mMax, row.mVal, row.full, row.mDeath = nil, nil, nil, nil
end

-- Gradient textures are allocated once per used direction, and only restyled
-- when the meter style changes. Anchoring to the fill clips them to its value.
local function StyleGradient(bar, style)
    local overlays = bar.gradientOverlays
    local fill = style.gradientEnabled and bar:GetStatusBarTexture()
    if not fill then
        if overlays then for _, texture in pairs(overlays) do texture:Hide() end end
        return
    end
    if not overlays then
        overlays = {}
        bar.gradientOverlays = overlays
    end
    for i = 1, #gradientDirections do
        local direction = gradientDirections[i]
        local key, orientation, reverse = direction[1], direction[2], direction[3]
        local texture = overlays[key]
        if style[key] then
            if not texture then
                texture = S.CreateTexture(bar, nil, "ARTWORK", nil, 1)
                texture:SetTexture(WHITE)
                texture:SetBlendMode("BLEND")
                overlays[key] = texture
            end
            texture:ClearAllPoints()
            texture:SetAllPoints(fill)
            texture:SetAlpha(style.barAlpha)
            local first, second = style.gradientClear, style.gradientTint
            if reverse then first, second = second, first end
            texture:SetGradient(orientation, first, second)
            texture:Show()
        elseif texture then
            texture:Hide()
        end
    end
end

local function RowEdges(row, key, parent)
    local holder = row[key]
    if not holder then
        holder = S.CreateFrame("Frame", nil, parent)
        holder:SetFrameLevel(parent:GetFrameLevel() + 2)
        holder:EnableMouse(false)
        holder.edges = {}
        for i = 1, 4 do holder.edges[i] = S.CreateTexture(holder, nil, "OVERLAY") end
        row[key] = holder
    end
    return holder
end
local function StyleRowBorder(row, hasIcon)
    local c, bar = row.menuConfig or M.config, row.bar
    local mode = c.rowBorderMode
    local spec = (row.menuStyle or M.style).rowBorder
    if mode ~= ROW_BORDER.NONE and not row.rimBorder then
        local holder = RowEdges(row, "fillBorder", bar)
        local level = bar:GetFrameLevel() + 2
        if holder:GetFrameLevel() ~= level then holder:SetFrameLevel(level) end
        local target = mode == ROW_BORDER.FILLED and bar:GetStatusBarTexture() or bar
        holder:ClearAllPoints()
        -- Include the reserved icon column; a displaced icon must not invert
        -- the full-row rectangle by crossing its opposite bar corner.
        holder:SetPoint("TOPLEFT", hasIcon and c.rowBorderIcon and row or target, "TOPLEFT", -spec.gap, spec.gap)
        holder:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", spec.gap, -spec.gap)
        D.PaintBorder(holder, holder.edges, holder, spec)
        holder:Show()
    elseif row.fillBorder then row.fillBorder:Hide() end
    if c.iconBorder and hasIcon and not row.iconSkinApplied then
        local holder = RowEdges(row, "iconBorder", row.iconHost or bar)
        if row.iconHost then holder:SetFrameLevel(row.iconHost:GetFrameLevel() + 1) end
        holder:ClearAllPoints()
        local iconSpec = (row.menuStyle or M.style).iconBorder
        if iconSpec.gap == 0 then holder:SetAllPoints(row.icon) else
            holder:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -iconSpec.gap, iconSpec.gap)
            holder:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", iconSpec.gap, -iconSpec.gap)
        end
        D.PaintBorder(holder, holder.edges, holder, iconSpec)
        if not row.activeIconBorder then holder:SetShown(row.iconShown) end
        return holder
    elseif row.activeIconBorder and row.iconShown then row.activeIconBorder:Hide() end
end

local function StyleRowText(row, list, left, right)
    local style, c = row.menuStyle or M.style, row.menuConfig or M.config
    local nx, ny = list and c.nameOffsetX or 0, list and c.nameOffsetY or 0
    local vx, vy = list and c.valueOffsetX or 0, list and c.valueOffsetY or 0
    local rank, name, value, bar = row.rankText, row.nameText, row.valueText, row.bar
    local showValues = not list or style.showValues
    name:SetShown(not list or style.showNames)
    if list then row.valueHost:SetShown(showValues) end
    D.FontStyle(rank, left, list and "names" or "details", style)
    D.FontStyle(name, left, list and "names" or "details", style)
    D.FontStyle(value, right, list and "values" or "details", style)
    rank:ClearAllPoints()
    name:ClearAllPoints()
    value:ClearAllPoints()
    value:SetPoint("RIGHT", bar, "RIGHT", -3 + vx, style.baseline + vy)
    StyleValueColumns(row, vx, vy, right)
    if list and style.rank then
        rank:SetPoint("LEFT", bar, "LEFT", 3 + nx, style.baseline + ny)
        rank:Show()
        name:SetPoint("LEFT", rank, "RIGHT", 2, 0)
    else
        rank:Hide()
        name:SetPoint("LEFT", bar, "LEFT", 3 + nx, style.baseline + ny)
    end
    if showValues then
        name:SetPoint("RIGHT", value, "LEFT", -6 + nx - vx, ny - vy)
    else
        name:SetPoint("RIGHT", bar, "RIGHT", -3 + nx, style.baseline + ny)
    end
end

function D.StyleRow(row)
    row.menuStyle, row.menuConfig = row.win and row.win.menuStyle, row.win and row.win.menuConfig
    local style = row.menuStyle or M.style
    row.styleGen = M.styleGen
    local tip, list = row.kind == "tip", row.kind == "list"
    local height = tip and 16 or style.barHeight
    local left, right = tip and 11 or style.leftSize, tip and 11 or style.rightSize
    local hasIcon = not list or style.iconStyle ~= ICON.NONE
    local c = row.menuConfig or M.config
    row:SetHeight(height)
    local icon, bar = row.icon, row.bar
    icon:ClearAllPoints()
    bar:ClearAllPoints()
    local size = list and c.iconSize > 0 and c.iconSize or height
    if hasIcon then
        icon:SetSize(size, size)
        icon:SetPoint("LEFT", row, "LEFT", list and c.iconOffsetX or 0, list and c.iconOffsetY or 0)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", height + 1, 0)
    else
        D.SetIconShown(row, false)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    end
    bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    local texture = not list and style.breakdownTexture or style.texture
    bar:SetStatusBarTexture(texture)
    if style.glossEnabled or row.glossActive then
        row.glossActive = P.NS.GlossMaterial.Bar(bar, style.glossEnabled, style.glossStrength, style.barAlpha)
    end
    D.StyleRowSurfaces(row)
    StyleGradient(bar, style)
    D.StyleIconSkin(row, hasIcon, size)
    row.activeIconBorder = StyleRowBorder(row, hasIcon)
    D.StyleRowSeparators(row, hasIcon)
    row.track:ClearAllPoints()
    row.track:SetAllPoints(bar)
    row.track:SetColorTexture(style.trackR, style.trackG, style.trackB, style.trackA)
    row.hasIcon = hasIcon
    StyleRowText(row, list, left, right)
    D.ClearMemo(row)
end

-- Bar and text colors follow the NeverSecret class token.
local function ValueColor(row, r, g, b)
    row.valueText:SetTextColor(r, g, b)
    if row.columns then
        row.rateText:SetTextColor(r, g, b)
        row.percentText:SetTextColor(r, g, b)
    end
end

D.ValueColor = ValueColor
-- keepFixed is valid only while these colors still belong to the list style.
-- Other tint writers must invalidate row.class or force a full repaint on return.
function D.RowColors(row, class, keepFixed)
    local style = row.menuStyle or M.style
    local r, g, b
    if style.classColors or style.leftClass or style.rightClass then
        if class ~= "" then r, g, b = S.ClassRGB(class) end
    elseif keepFixed then return end
    if style.classColors and r then
        row.bar:SetStatusBarColor(r, g, b, style.barAlpha)
    elseif not keepFixed or style.classColors then
        row.bar:SetStatusBarColor(style.barR, style.barG, style.barB, style.barAlpha)
    end
    if style.leftClass and r then
        row.nameText:SetTextColor(r, g, b)
        row.rankText:SetTextColor(r, g, b)
    elseif not keepFixed or style.leftClass then
        row.nameText:SetTextColor(style.leftR, style.leftG, style.leftB)
        row.rankText:SetTextColor(style.leftR, style.leftG, style.leftB)
    end
    if style.rightClass and r then
        ValueColor(row, r, g, b)
    elseif not keepFixed or style.rightClass then
        ValueColor(row, style.rightR, style.rightG, style.rightB)
    end
end

-- Specialization prefers the spec icon; Class (and a missing spec) uses the class sprite.
function D.UnitIcon(row, spec, class, iconStyle)
    local bySpec = iconStyle == ICON.SPEC and spec ~= 0
    local key = bySpec and spec or class
    if key == row.iconKey then return end
    row.iconKey = key
    local icon, zoom = row.icon, (row.menuStyle or M.style).zoom
    if bySpec then
        icon:SetTexture(spec)
        icon:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
        row.iconZoom = zoom
        D.SetIconShown(row, true)
        return
    end
    local coords = class ~= "" and CLASS_ICON_TCOORDS[class]
    if type(coords) ~= "table" then
        D.SetIconShown(row, false)
        return
    end
    local l, r, t, b = coords[1], coords[2], coords[3], coords[4]
    local dx, dy = (r - l) * zoom, (b - t) * zoom
    icon:SetTexture(CLASS_SHEET)
    icon:SetTexCoord(l + dx, r - dx, t + dy, b - dy)
    row.iconZoom = nil
    D.SetIconShown(row, true)
end

-- Precomputed descending bar fill ratios for 12.2 untagged combat secrets:
-- C_DamageMeter returns entries already sorted by amount, so rank preserves the
-- visual meter silhouette with zero secret touches and memoized C-sink writes.
local RANK_FILL = {}
for i = 1, 40 do
    local ratio = 0.88 ^ (i - 1)
    RANK_FILL[i] = ratio > 0.15 and ratio or 0.15
end
local function RankFill(rank)
    if type(rank) ~= "number" or rank < 1 then return 1 end
    return RANK_FILL[rank] or 0.15
end

-- Both ends of the bar must be usable. The old PTR only tagged threat.
local function UseRank(maximum, value, tagged, secretMax, secretValue)
    local caps = Client.SecretCaps
    if not caps then return not tagged and (secretMax or secretValue) end
    return (secretMax and not Client.HasSecretCaps(maximum, caps.Scalar))
        or (secretValue and not Client.HasSecretCaps(value, caps.Scalar))
end
local function SetPlainBar(row, maxValue, value, tagged, rank, secretMax, secretValue, rankOnly)
    local bar = row.bar
    row.full = nil
    if rankOnly == nil then
        if secretMax == nil then secretMax = IsSecret(maxValue) end
        if secretValue == nil then secretValue = IsSecret(value) end
        rankOnly = (secretMax or secretValue) and Client.requiresQuantityTag and UseRank(maxValue, value, tagged, secretMax, secretValue)
    end
    if rankOnly then
        maxValue, value, secretMax, secretValue = 1, RankFill(rank), false, false
    end
    if not secretMax and (type(maxValue) ~= "number" or maxValue - maxValue ~= 0) then maxValue = 0 end
    if secretMax or maxValue ~= row.mMax then
        row.mMax = not secretMax and maxValue or nil
        bar:SetMinMaxValues(0, maxValue)
    end
    if not secretValue and (type(value) ~= "number" or value - value ~= 0) then value = 0 end
    if secretValue or value ~= row.mVal then
        row.mVal = not secretValue and value or nil
        bar:SetValue(value)
    end
end

local fillInterpolation
local function SetSmoothBar(row, maxValue, value, tagged, rank, secretMax, secretValue, rankOnly)
    local bar = row.bar
    row.full = nil
    if rankOnly == nil and Client.requiresQuantityTag then
        if secretMax == nil then secretMax = IsSecret(maxValue) end
        if secretValue == nil then secretValue = IsSecret(value) end
        rankOnly = UseRank(maxValue, value, tagged, secretMax, secretValue)
    end
    if rankOnly then
        local fill = RankFill(rank)
        if row.mMax ~= 1 then
            row.mMax = 1
            bar:SetMinMaxValues(0, 1, fillInterpolation)
        end
        if row.mVal ~= fill then
            row.mVal = fill
            bar:SetValue(fill, fillInterpolation)
        end
        return
    end
    row.mMax, row.mVal = nil, nil
    bar:SetMinMaxValues(0, Num(maxValue), fillInterpolation)
    bar:SetValue(Num(value), fillInterpolation)
end

-- A preview owns its fill handler. The interpolation enum is constant.
function D.UseBarFill(smooth, target)
    if smooth then fillInterpolation = Enum.StatusBarInterpolation.ExponentialEaseOut end
    target = target or D
    target.SetBar = smooth and SetSmoothBar or SetPlainBar
end
D.SetBar = SetPlainBar

-- Only plain amounts can participate in a percentage. The caller has
-- already classified the total and checked whether a share is visible.
local function Percent(total, denominator, secretTotal)
    if secretTotal or IsSecret(denominator) then return end
    if type(denominator) == "number" and denominator > 0 and denominator < HUGE then
        return floor(total / denominator * 100 + .5)
    end
end

local function PaintValueColumns(row, meterType, total, rate, denominator, secretTotal, secretRate, showPercent)
    local percent
    if showPercent then percent = Percent(total, denominator, secretTotal) end
    if secretTotal or row.mA ~= total then
        row.valueText:SetText((row.menuStyle or D).AbbreviateInteger(total, secretTotal))
        row.mA = not secretTotal and total or nil
    end
    if not countOnly[meterType] and (secretRate or row.mB ~= rate) then
        row.rateText:SetText((row.menuStyle or D).AbbreviateRate(rate, secretRate))
        row.mB = not secretRate and rate or nil
    end
    if not row.percentPainted or row.mP ~= percent then
        row.percentText:SetText(percent and percents[percent] or "")
        row.mP, row.percentPainted = percent, true
    end
end

-- Compile the main list's text visibility and the four custom layouts.
-- Missing switches in legacy profiles mean visible. Details use their own text.
function D.BuildValuePlan(style, c)
    c = c or M.config
    style.showNames, style.showValues = c.showNames ~= false, c.showValues ~= false
    style.customValues = nil
    if style.numberFormat ~= CUSTOM then return end
    local order = customOrders[style.valueOrder] or customOrders[1]
    local patterns = customPatterns[style.valueSeparator] or customPatterns[2]
    local plans = {}
    for variant = 1, 4 do
        local showRate, showPercent = variant > 2, variant % 2 == 0
        local count, key = 0, 0
        for _, field in ipairs(order) do
            if field == TOTAL or (field == RATE and showRate) or (field == PERCENT and showPercent) then
                count, key = count + 1, key * 10 + field
            end
        end
        plans[variant] = { args = customArguments[key], pattern = patterns[count] }
    end
    style.customValues = plans
end

local function SetCustomValueText(row, meterType, total, rate, denominator, style, alwaysPercent, secretTotal, secretRate)
    local counts = countOnly[meterType]
    if counts then rate = nil end
    local percent
    if alwaysPercent or style.percent then percent = Percent(total, denominator, secretTotal) end
    local plan = style.customValues[(counts and 1 or 3) + (percent and 1 or 0)]
    if not secretTotal and (counts or not secretRate) then
        if total == row.mA and rate == row.mB and percent == row.mP and row.mF == plan then return end
        row.mA, row.mB, row.mP, row.mF = total, rate, percent, plan
    else
        row.mA, row.mB, row.mP, row.mF = nil, nil, nil, nil
    end
    local totalText = (row.menuStyle or D).AbbreviateInteger(total, secretTotal)
    local rateText
    if not counts then rateText = (row.menuStyle or D).AbbreviateRate(rate, secretRate) end
    local percentText = percent and percents[percent]
    row.valueText:SetFormattedText(plan.pattern, plan.args(totalText, rateText, percentText))
end

-- DPS/HPS lead with the rate. Keep guards and formatters paired with the
-- values, including the reversed second value. Interrupts and dispels are counts.
function D.SetValueText(row, meterType, total, perSecond, denominator, alwaysPercent, secretTotal, palette)
    local style = palette or M.style
    local fmt = style.numberFormat
    if secretTotal == nil then secretTotal = IsSecret(total) end
    -- Same finite check as Suite.Finite, after the caller or this row classified the value.
    if not secretTotal and (type(total) ~= "number" or total - total ~= 0) then total = 0 end
    local secretRate = IsSecret(perSecond)
    if not secretRate and (type(perSecond) ~= "number" or perSecond - perSecond ~= 0) then perSecond = 0 end
    if fmt == COLUMNS then
        if row.columns then return PaintValueColumns(row, meterType, total, perSecond, denominator, secretTotal, secretRate, style.percent) end
        fmt = VALUE_FORMAT.PARENTHESES
    elseif fmt == CUSTOM then
        return SetCustomValueText(row, meterType, total, perSecond, denominator, style, alwaysPercent, secretTotal, secretRate)
    end
    local numbers = row.menuStyle or D
    local a, secretA, fmtA = total, secretTotal, numbers.AbbreviateInteger
    local b, secretB, fmtB
    if not countOnly[meterType] then
        if fmt == RATE_ONLY or perSecondType[meterType] then
            if fmt ~= RATE_ONLY and fmt ~= PRIMARY_ONLY then b, secretB, fmtB = total, secretTotal, fmtA end
            a, secretA, fmtA = perSecond, secretRate, numbers.AbbreviateRate
        elseif fmt ~= PRIMARY_ONLY then
            b, secretB, fmtB = perSecond, secretRate, numbers.AbbreviateRate
        end
    end
    local percent
    if secretA or secretB then
        row.mA, row.mB, row.mP, row.mF = nil, nil, nil, nil
    else
        if alwaysPercent or style.percent then percent = Percent(total, denominator, secretTotal) end
        if a == row.mA and b == row.mB and percent == row.mP and fmt == row.mF then return end
        row.mA, row.mB, row.mP, row.mF = a, b, percent, fmt
    end
    local text, first = row.valueText, fmtA(a, secretA)
    if percent then
        if fmtB then text:SetFormattedText(separatorsPct[fmt], first, fmtB(b, secretB), percent)
        else text:SetFormattedText("%s %d%%", first, percent) end
    elseif fmtB then text:SetFormattedText(separators[fmt], first, fmtB(b, secretB))
    else text:SetText(first) end
end

-- Both regular fill paths clear full. Invalidate the previous meter's text
-- once when a pooled row switches to a death, even with its time hidden.
local function PaintDeathRow(row, win, source, showValues)
    if not row.full then
        row.full, row.mMax, row.mVal, row.mA = true, nil, nil, nil
        row.bar:SetMinMaxValues(0, 1)
        row.bar:SetValue(1)
    end
    if not showValues then return end
    local seconds = D.DeathSecond(win, source)
    if seconds ~= row.mDeath then
        row.mDeath = seconds
        row.valueText:SetText(seconds >= 0 and D.Clock(seconds) or seconds < -1 and "~" .. D.Clock(-2 - seconds) or "")
    end
end

local SetIconShown = D.SetIconShown
local function SecretSpecIcon(row, spec, zoom)
    row.iconKey = nil
    local icon = row.icon
    icon:SetTexture(spec)
    if row.iconZoom ~= zoom then
        row.iconZoom = zoom
        icon:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
    end
    SetIconShown(row, true)
end

-- Keep the hot list painter's fixed lookups local. Threat.lua owns its ranks.
local SetValueText = D.SetValueText
function D.PaintSource(row, source, index, session, win, secretMax, palette, maximum, blockedMax)
    if row.styleGen ~= M.styleGen then D.StyleRow(row) end
    local style, meterType = palette or M.style, win.meterType
    if style.showNames then
        local name = source.name
        if IsSecret(name) then
            row.rawName = nil
            if not (M.config and M.config.showRealm) then name = Ambiguate(name, "short") end
            row.nameText:SetText(name)
        elseif name ~= row.rawName then
            row.rawName = name
            row.nameText:SetText(Short(name))
        end
    end
    local class = source.classFilename
    if IsSecret(class) or type(class) ~= "string" then class = "" end
    local previous = row.class
    if class ~= previous then
        -- Restyled, total and threat pull rows need the full palette.
        row.class = class
        D.RowColors(row, class, previous and previous ~= "PULL" and not row.heat)
    end
    if row.hasIcon then
        local iconStyle = style.iconStyle
        if iconStyle ~= ICON.SPEC then
            if row.iconKey ~= class then D.UnitIcon(row, 0, class, iconStyle) end
        else
            local spec, liveSpecs = source.specIconID, M.remoteSpecs
            local secret = IsSecret(spec)
            local valid = not secret and type(spec) == "number" and spec - spec == 0
            if liveSpecs and not win.sessionID and meterType ~= THREAT then
                spec, valid = D.ResolveLiveSpec(liveSpecs, source.sourceGUID, win.sessionType, spec, valid)
            end
            if valid then
                if (spec ~= 0 and spec or class) ~= row.iconKey then D.UnitIcon(row, spec, class, ICON.SPEC) end
            elseif secret and class ~= "" and not Client.isForever then SecretSpecIcon(row, spec, style.zoom)
            elseif row.iconKey ~= class then D.UnitIcon(row, 0, class, ICON.SPEC)
            end
        end
    end
    if style.emphasis or row.marked or row.heat then D.Emphasize(row, source, session, meterType) end
    if meterType == THREAT then
        row.mDeath = nil
        return D.PaintThreatValue(row, source, session.maxAmount)
    end
    if style.rank and row.rank ~= index then
        row.rank = index
        row.rankText:SetText(ranks[index])
    end
    if meterType == DEATHS then return PaintDeathRow(row, win, source, style.showValues) end
    row.mDeath = nil
    local total = source.totalAmount
    local secretTotal, handlers = IsSecret(total), palette or D
    if secretMax == nil then maximum = session.maxAmount end
    -- A qualified maximum never qualifies the individual amount. Nil uses the full bar checks.
    local rankOnly = blockedMax
    if rankOnly == false and secretTotal then rankOnly = not Client.HasSecretCaps(total, Client.SecretCaps.Scalar) end
    if rankOnly == false and secretTotal and secretMax and handlers.SetBar == SetPlainBar then
        row.full, row.mMax, row.mVal = nil, nil, nil
        row.bar:SetMinMaxValues(0, maximum)
        row.bar:SetValue(total)
    else
        handlers.SetBar(row, maximum, total, false, index, secretMax, secretTotal, rankOnly)
    end
    if not style.showValues then return end
    if secretTotal and not perSecondType[meterType] then
        local fmt = style.numberFormat
        if fmt == PRIMARY_ONLY or (separators[fmt] and not countOnly[meterType]) then
            local numbers = row.menuStyle or D
            -- A restricted total rules out both a cached string and a percentage.
            row.mA, row.mB, row.mP, row.mF = nil, nil, nil, nil
            local first = numbers.AbbreviateInteger(total, true)
            if fmt == PRIMARY_ONLY then row.valueText:SetText(first) return end
            local rate = source.amountPerSecond
            local secret = IsSecret(rate)
            if not secret and (type(rate) ~= "number" or rate - rate ~= 0) then rate = 0 end
            row.valueText:SetFormattedText(separators[fmt], first, numbers.AbbreviateRate(rate, secret))
            return
        end
    end
    SetValueText(row, meterType, total, source.amountPerSecond, session.totalAmount, false, secretTotal, style)
end

-- Breakdown spell row; percent of the source total whenever values are plain.
function D.PaintSpell(row, spell, source, meterType, class, rank)
    if row.styleGen ~= M.styleGen or row.menuStyle ~= (row.win and row.win.menuStyle) then D.StyleRow(row) end
    if class ~= row.class then
        row.class = class
        D.RowColors(row, class)
    end
    row.rawName, row.iconKey = nil, nil
    if row.marked or row.heat then D.Emphasize(row, spell, source, D.THREAT) end
    -- Native spell details may identify the recipient, or the attacker for
    -- EnemyDamageTaken. Names may be secret in combat; keep them in a C sink.
    local details = spell.combatSpellDetails
    local unitName = details and details.unitName
    local unitLabel = (D.targetTypes[meterType] or meterType == TYPE.EnemyDamageTaken) and
        (not Public(unitName) or (type(unitName) == "string" and unitName ~= ""))
    -- Recycled rows must repaint their plain spell name when that suffix ends.
    if row.unitSpellLabel and not unitLabel then row.spellID = nil end
    row.unitSpellLabel = unitLabel
    local id = spell.spellID
    if Finite(id) then
        local changed = id ~= row.spellID or not row.spellPet -- A death recap sets the spell only for its tooltip.
        if changed then
            row.spellID = id
            local texture, zoom = C_Spell.GetSpellTexture(id), (row.menuStyle or M.style).zoom
            if texture then
                row.icon:SetTexture(texture)
                row.icon:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
                row.iconZoom = zoom
                D.SetIconShown(row, true)
            else
                D.SetIconShown(row, false)
            end
        end
        -- A pooled row can keep its spell while its pet or owner changes.
        -- Cache only readable names; a secret pet drops the previous suffix.
        local pet = spell.creatureName
        if not Public(pet) or type(pet) ~= "string" then pet = "" end
        if changed or pet ~= row.spellPet then
            row.spellPet = pet
            local name = C_Spell.GetSpellName(id)
            if not Public(name) or type(name) ~= "string" then name = "" end
            if name ~= "" and pet ~= "" then name = format("%s (%s)", name, pet) end
            row.spellName = name
            if not unitLabel then row.nameText:SetText(name) end
        end
    else
        -- Secret spell IDs never reach texture lookups (reported to raise on
        -- some clients); C_Spell.GetSpellName accepts them and returns a secret.
        row.spellID = nil
        D.SetIconShown(row, false)
        if Public(id) then row.spellName = "" else row.spellName = C_Spell.GetSpellName(id) end
        if not unitLabel then row.nameText:SetText(row.spellName) end
    end
    if unitLabel then
        local name, unit = row.spellName, D.Short(unitName)
        if Public(name) and (not name or name == "") then row.nameText:SetText(unit)
        else row.nameText:SetFormattedText("%s - %s", name, unit) end
    end
    (row.menuStyle or D).SetBar(row, source.maxAmount, spell.totalAmount, false, rank)
    D.SetValueText(row, meterType, spell.totalAmount, spell.amountPerSecond, source.totalAmount, true, nil, row.menuStyle)
end

-- EnemyDamageTaken breakdown row: one attacking unit (plain data only).
function D.PaintGroup(row, entry, maxAmount, total, duration, meterType, targetAmount)
    if row.styleGen ~= M.styleGen then D.StyleRow(row) end
    if entry.class ~= row.class then
        row.class = entry.class
        D.RowColors(row, entry.class)
    end
    row.spellID = nil
    D.UnitIcon(row, entry.spec, entry.class, ICON.SPEC)
    if entry.name ~= row.rawName then
        row.rawName = entry.name
        row.nameText:SetText(D.Short(entry.name))
    end
    D.SetBar(row, maxAmount, entry.amount)
    if targetAmount then
        -- Target hover always shows damage, even when the meter displays only DPS.
        local value = entry.amount
        local secret = IsSecret(value)
        local percent = Percent(value, total, secret)
        local amount = D.AbbreviateRate(value, secret)
        if percent then
            row.valueText:SetFormattedText("%s %d%%", amount, percent)
        else
            row.valueText:SetText(amount)
        end
        row.mA, row.mB, row.mP, row.mF = nil, nil, nil, nil
        return
    end
    D.SetValueText(row, meterType, entry.amount, duration > 0 and entry.amount / duration or 0, total, true)
end
