local _, P = ...
-- The 3x3 anchor grid control (AnchorGrid.lua chooses the rows). One holder
-- frame speaks Menu2's dropdown protocol and is bound with the host's
-- dropdown binder: a click is refused in combat, picking the current value
-- writes nothing, a change is one undo step, and the title and search record
-- are a dropdown's. Nine 30x30 cells sit 4 apart, each a tile with a round
-- disc and a dot toward its point; extra options are host segment chips
-- beside the grid (rows 1 and 3) or under it. All work is cold: a value,
-- enable, hover or palette change repaints only the cells whose look
-- changed, and nothing runs per frame.
local Suite, M, W, T, HM, Tr = P.Suite, P.M, P.W, P.T, P.HM, P.Tr
local Grid = P.AnchorGrid
local PixelLayoutRegion = Suite.PixelLayoutRegion
local LABELS = Suite.AnchorLabels
local CIRCLE = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\Circle.tga"
local CELL, STEP, GRID, SIDE_X, CHIP_H, CHIP_MIN, TITLE_H = 30, 34, 98, 110, 22, 56, 20
-- Dot offsets from a cell's centre, by point (NS.AnchorPoints order).
local DOT = { { -6, 6 }, { 0, 6 }, { 6, 6 }, { -6, 0 }, { 0, 0 }, { 6, 0 }, { -6, -6 }, { 0, -6 }, { 6, -6 } }
local REASON_R, REASON_G, REASON_B = 1, 0.82, 0.35

-- Per state: edge, fill, rim token and alpha, dot token, alpha and size. The
-- tokens are read at paint time, so a skin palette change repaints them.
local STYLE = {
    normal = { "pillEdge", "pillBase", "pillEdge", 0.55, "muted", 0.90, 4 },
    hover = { "pillEdgeHover", "pillHover", "pillEdgeHover", 0.65, "text", 1, 4 },
    selected = { "pillEdgeActive", "pillActive", "pillEdgeActive", 0.90, "title", 1, 6 },
    selectedHover = { "pillEdgeActive", "pillActive", "pillEdgeActive", 1, "title", 1, 6, lift = 1.08 },
    disabled = { "disabledEdge", "disabledSurface", "disabledEdge", 0.60, "disabled", 0.70, 4, grey = true },
    disabledSelected = { "disabled", "disabledSurface", "disabled", 0.80, "disabled", 1, 6, grey = true },
}
-- Older menus without a token use its nearest relative.
local NEAREST = { pillEdge = "border", pillBase = "panel2", pillHover = "panel2", pillActive = "accent",
    pillEdgeHover = "accent", pillEdgeActive = "accent", coreShadow = "bg", coreHot = "accent", title = "text",
    muted = "text", disabled = "muted", disabledEdge = "border", disabledSurface = "panel" }
local WHITE = { 1, 1, 1, 1 }
local function Color(name)
    local colors = T.colors
    return colors[name] or colors[NEAREST[name]] or WHITE
end

-- Raised by a palette change: visible grids repaint now, hidden ones on show.
local epoch = 0
local live = setmetatable({}, { __mode = "k" })

------------------------------------------------------------------ paint
local function PaintCell(cell, state)
    local style = STYLE[state]
    local edge, fill, rim, dot, disc = Color(style[1]), Color(style[2]), Color(style[3]), Color(style[5]),
        Color("coreShadow")
    local lift = style.lift or 1
    cell.edge:SetColorTexture(edge[1], edge[2], edge[3], 1)
    cell.fill:SetColorTexture(math.min(1, fill[1] * lift), math.min(1, fill[2] * lift), math.min(1, fill[3] * lift), 1)
    cell.rim:SetVertexColor(rim[1], rim[2], rim[3], style[4])
    if style.grey then
        local grey = disc[1] * 0.2126 + disc[2] * 0.7152 + disc[3] * 0.0722
        cell.disc:SetVertexColor(grey, grey, grey, 1)
    else
        cell.disc:SetVertexColor(disc[1], disc[2], disc[3], 1)
    end
    cell.dot:SetVertexColor(dot[1], dot[2], dot[3], style[6])
    if cell.dotSize ~= style[7] then
        cell.dotSize = style[7]
        cell.dot:SetSize(style[7], style[7])
    end
    cell.state, cell.epoch = state, epoch
end

-- A point this rule does not offer: a faint disc, no tile, no mouse.
local function PaintGhost(cell)
    local rim, disc = Color("pillEdge"), Color("coreShadow")
    cell.edge:Hide()
    cell.fill:Hide()
    cell.dot:Hide()
    cell.rim:SetVertexColor(rim[1], rim[2], rim[3], 0.20)
    cell.disc:SetVertexColor(disc[1], disc[2], disc[3], 0.35)
    cell.epoch = epoch
end

local function CellState(holder, cell)
    local selected = cell.value == holder.value
    if not holder.enabled or holder.gated[cell.value] then return selected and "disabledSelected" or "disabled" end
    if holder.hover == cell then return selected and "selectedHover" or "hover" end
    return selected and "selected" or "normal"
end

local function Touch(holder, cell)
    if not cell.value then
        if cell.epoch ~= epoch then PaintGhost(cell) end
        return
    end
    local state = CellState(holder, cell)
    if cell.state ~= state or cell.epoch ~= epoch then PaintCell(cell, state) end
    local on = holder.enabled and not holder.gated[cell.value]
    cell.on = on
end

local function PaintValue(holder)
    local value = holder.value
    local text = holder.textOf[value] or value ~= nil and tostring(value) or ""
    if holder.shownText ~= text then
        holder.shownText = text
        P.SetTranslatedText(holder.valueText, text)
    end
    if holder.paintedEnabled ~= holder.enabled or holder.paintedEpoch ~= epoch then
        local color = Color(holder.enabled and "coreHot" or "disabled")
        holder.valueText:SetTextColor(color[1], color[2], color[3], 1)
    end
end

-- Repaints what changed since the last paint: at most the old and the new
-- cell for a new value, every cell for an enable or palette change.
local function Refresh(holder)
    for point = 1, #holder.cells do Touch(holder, holder.cells[point]) end
    for _, chip in ipairs(holder.chips) do
        local active, on = chip.value == holder.value, holder.enabled and not holder.gated[chip.value]
        if chip.on ~= on then
            -- The painter reads chip:IsEnabled(), which answers chip.on.
            chip.on = on
            chip:RefreshVisual()
        end
        if chip.active ~= active then
            chip.active = active
            chip:SetActive(active)
        end
    end
    PaintValue(holder)
    holder.paintedValue, holder.paintedEnabled, holder.paintedEpoch = holder.value, holder.enabled, epoch
end

local function RepaintIfStale(holder)
    if holder.paintedEpoch ~= epoch then Refresh(holder) end
end

function Grid.Bump()
    epoch = epoch + 1
    for holder in pairs(live) do
        if holder:IsVisible() then Refresh(holder) end
    end
end

------------------------------------------------------------------ protocol
-- Per-choice gates (P.ChoiceGates) come from a values function.
local function ReadGates(holder)
    local values, changed = holder.valuesFn(), false
    for index = 1, #(values or {}) do
        local item = values[index]
        local off = item.disabled == true or nil
        if holder.gated[item.value] ~= off then holder.gated[item.value], changed = off, true end
    end
    return changed
end

local function SetValue(self, value)
    self.value = value
    local gates = self.valuesFn ~= nil and ReadGates(self)
    if not gates and self.paintedValue == value and self.paintedEnabled == self.enabled
        and self.paintedEpoch == epoch then return end
    Refresh(self)
end

local function ReadValues(holder)
    holder.textOf, holder.gated = {}, {}
    for _, item in ipairs(holder.values) do
        holder.textOf[item.value] = item.text
        holder.gated[item.value] = item.disabled == true or nil
    end
end

local function SetValues(self, values)
    self.values = values or {}
    ReadValues(self)
    local meta = HM.GetControlSearchMeta(self)
    if meta and M.RegisterSearchWidget then
        meta.values = self.values
        M.RegisterSearchWidget(self, meta)
    end
    self.paintedEpoch = nil
    self:SetValue(self.value)
end

local function SetEnabled(self, enabled)
    enabled = enabled and true or false
    if self.enabled == enabled then return end
    self.enabled = enabled
    Refresh(self)
end

local function GetValue(self) return self.value end
-- The point's name for a value, as a dropdown's TextFor (the host's undo step names the pick with it).
local function TextFor(self, value) return self.textOf[value] and Tr(self.textOf[value]) end
local function ChoiceEnabled(button) return button.on == true end
local function IsEnabled(self) return self.enabled end
local function Height(self) return self.rowHeight end
local function RefreshPreview(self)
    self.paintedEpoch = nil
    self:SetValue(self.value)
end
local function SetOnValueChanged(self, fn)
    self.onChoice = fn
    HM.SetChoiceHandler(self, fn)
end

local function Install(holder, row)
    holder.values = Grid.Values(row) or {}
    holder.valuesFn = type(row.values) ~= "table" and row.values or nil
    holder.enabled, holder.cells, holder.chips = true, {}, {}
    ReadValues(holder)
    holder.SetValue, holder.SetValues, holder.SetEnabled, holder.IsEnabled = SetValue, SetValues, SetEnabled, IsEnabled
    holder.GetValue, holder.Height, holder.RefreshPreview = GetValue, Height, RefreshPreview
    holder.SetOnValueChanged, holder.TextFor = SetOnValueChanged, TextFor
end

------------------------------------------------------------------ input
-- The bound handler (M.BindDropdown) refuses combat, skips the current value,
-- records the undo step, writes and repaints.
local function Choose(button)
    local holder, value = button.holder, button.value
    if value ~= nil and holder.enabled and not holder.gated[value] and holder.onChoice then holder.onChoice(value) end
end

-- Why a cell or chip refuses: the host's gate reason, else its choice gate.
local function ChoiceReason(holder, value)
    return not holder.enabled and W.DisabledReasonText(holder)
        or holder.gated[value] and Tr("Unavailable with the current settings.") or nil
end

-- The host's tooltip anchor and colours (MSUF_Menu2_Support.lua AddTooltip).
local function ShowTip(button, title, reason)
    local tip = GameTooltip
    if not tip or Suite.Safety.IsForbidden(tip) then return end
    tip:SetOwner(button, "ANCHOR_RIGHT")
    tip:SetText(title, 1, 1, 1, 1, true)
    local note = button.holder.row.anchorNote
    if note then tip:AddLine(Tr(note), 0.80, 0.86, 1.00, true) end
    if reason then tip:AddLine(reason, REASON_R, REASON_G, REASON_B, true) end
    tip:Show()
end

-- Hides only a tooltip this button owns (W.HideDisabledReason).
local function HideTip(button)
    if GameTooltip then Suite.Safety.HideOwnedTooltip(button) end
end

local function CellEnter(cell)
    local holder = cell.holder
    holder.hover = cell
    Touch(holder, cell)
    ShowTip(cell, Tr(LABELS[cell.point]), ChoiceReason(holder, cell.value))
end

local function CellLeave(cell)
    local holder = cell.holder
    if holder.hover == cell then holder.hover = nil end
    Touch(holder, cell)
    HideTip(cell)
end

local function CellHide(cell)
    local holder = cell.holder
    if holder.hover == cell then
        holder.hover = nil
        Touch(holder, cell)
    end
    HideTip(cell)
end

-- A chip names itself; it speaks up only to say why it refuses.
local function ChipEnter(chip)
    local reason = ChoiceReason(chip.holder, chip.value)
    if reason then ShowTip(chip, chip.choiceText, reason) end
end

------------------------------------------------------------------ build
local function Disc(cell, sublevel, size, dx, dy)
    local texture = PixelLayoutRegion(cell:CreateTexture(nil, "ARTWORK", nil, sublevel), true)
    texture:SetTexture(CIRCLE)
    texture:SetSnapToPixelGrid(false)
    texture:SetTexelSnappingBias(0)
    texture:SetSize(size, size)
    texture:SetPoint("CENTER", cell, "CENTER", dx, dy)
    return texture
end

local function NewCell(holder, point)
    local cell = PixelLayoutRegion(CreateFrame("Button", nil, holder))
    cell:SetSize(CELL, CELL)
    cell:SetPoint("TOPLEFT", holder, "TOPLEFT", (point - 1) % 3 * STEP, -math.floor((point - 1) / 3) * STEP)
    cell.edge = PixelLayoutRegion(cell:CreateTexture(nil, "BACKGROUND", nil, 0))
    cell.edge:SetAllPoints(cell)
    cell.fill = PixelLayoutRegion(cell:CreateTexture(nil, "BACKGROUND", nil, 1))
    cell.fill:SetPoint("TOPLEFT", cell, "TOPLEFT", 1, -1)
    cell.fill:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -1, 1)
    cell.rim, cell.disc = Disc(cell, 0, 26, 0, 0), Disc(cell, 1, 24, 0, 0)
    cell.dot, cell.dotSize = Disc(cell, 2, 4, DOT[point][1], DOT[point][2]), 4
    -- A point the resolved choices do not list is a ghost cell.
    local value = holder.map.valueAt[point]
    cell.holder, cell.point, cell.value = holder, point, holder.textOf[value] ~= nil and value or nil
    HM.ExcludeFromSearch(cell, holder)
    cell:RegisterForClicks("LeftButtonUp")
    -- The button itself stays enabled, so a disabled cell still shows why on
    -- hover; IsEnabled answers for the cell (the Forever pad asks it).
    cell.IsEnabled = ChoiceEnabled
    cell:EnableMouseWheel(false)
    -- The Forever pad navigator skips a frame without the mouse.
    cell:EnableMouse(cell.value ~= nil)
    cell:SetScript("OnEnter", CellEnter)
    cell:SetScript("OnLeave", CellLeave)
    cell:SetScript("OnHide", CellHide)
    cell:SetScript("OnClick", Choose)
    return cell
end

-- Parts first, text after: a part's label never becomes a search record.
local function NewChip(holder, value)
    local chip = T.Button(holder, "", CHIP_MIN, CHIP_H, { history = false })
    HM.MarkSegmentChoice(chip)
    HM.ExcludeFromSearch(chip, holder)
    chip.holder, chip.value, chip.choiceText = holder, value, holder.textOf[value] or tostring(value)
    chip:SetText(chip.choiceText, true)
    -- Like a cell, the button stays enabled so it keeps its reason tooltip
    -- (a disabled button gets no OnEnter, and it hides the holder's); Choose
    -- refuses the click and the Forever pad asks IsEnabled.
    chip.IsEnabled = ChoiceEnabled
    chip:SetScript("OnClick", Choose)
    chip:HookScript("OnEnter", ChipEnter)
    chip:HookScript("OnLeave", HideTip)
    chip:HookScript("OnHide", HideTip)
    return chip
end

local function TextWidth(fontString)
    local measure = fontString.GetUnboundedStringWidth or fontString.GetStringWidth
    return math.ceil(tonumber(measure(fontString)) or 0)
end

-- The widest choice decides the layout, so a new value never moves anything.
local function Measure(holder)
    local value, widest = holder.valueText, 0
    for _, item in ipairs(holder.values) do
        P.SetTranslatedText(value, item.text or "")
        widest = math.max(widest, TextWidth(value))
    end
    holder.shownText = nil
    holder.valueW, holder.titleW, holder.chipW = widest, TextWidth(holder.title), 0
    for _, chip in ipairs(holder.chips) do
        local label = HM.GetControlLabel(chip)
        chip.fitWidth = T.MeasureTabWidth(chip.choiceText, CHIP_MIN, label)
        holder.chipW = math.max(holder.chipW, chip.fitWidth)
    end
end

-- Chips that do not fit beside the grid flow under it, 8 apart.
local function FlowChips(holder, width, cursor)
    local x, top = 0, cursor - 6
    for _, chip in ipairs(holder.chips) do
        if x > 0 and x + chip.fitWidth > width then x, top = 0, top - CHIP_H - 6 end
        chip:SetSize(chip.fitWidth, CHIP_H)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", holder, "TOPLEFT", x, top)
        x = x + chip.fitWidth + 8
    end
    return top - CHIP_H
end

-- The value reads beside the title, else beside grid row 2, else under the
-- grid; one chip lines up with row 1, two with rows 1 and 3.
local function Layout(holder)
    local width = math.floor((holder:GetWidth() or 0) + 0.5)
    if holder.laidWidth == width then return end
    holder.laidWidth = width
    local side, cursor, value = width - SIDE_X, -GRID, holder.valueText
    value:ClearAllPoints()
    if holder.titleW + 8 + holder.valueW <= width then
        value:SetPoint("LEFT", holder.title, "LEFT", holder.titleW + 8, 0)
    elseif holder.valueW <= side then
        value:SetPoint("LEFT", holder, "TOPLEFT", SIDE_X, -(STEP + CELL / 2))
    else
        value:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, cursor - 6)
        cursor = cursor - 20
    end
    if holder.chips[1] and holder.chipW <= side then
        for index, chip in ipairs(holder.chips) do
            chip:SetSize(chip.fitWidth, CHIP_H)
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", holder, "TOPLEFT", SIDE_X, index == 1 and -4 or -(2 * STEP + 4))
        end
    elseif holder.chips[1] then
        cursor = FlowChips(holder, width, cursor)
    end
    holder.rowHeight = TITLE_H - cursor + 2
    if math.abs((holder:GetHeight() or 0) + cursor) > 0.5 then holder:SetHeight(-cursor) end
end

-- Menu zoom changes the text widths.
local function Remeasure(holder)
    Measure(holder)
    holder.laidWidth = nil
    Layout(holder)
    PaintValue(holder)
end

local function Build(holder)
    for point = 1, #LABELS do holder.cells[point] = NewCell(holder, point) end
    for _, value in ipairs(holder.map.extras) do
        if holder.textOf[value] ~= nil then holder.chips[#holder.chips + 1] = NewChip(holder, value) end
    end
    local value = T.Font(holder, "GameFontHighlightSmall", "", Color("coreHot"), "control")
    value:SetJustifyH("LEFT")
    value:SetWordWrap(false)
    holder.valueText = value
end

local function Bind(ctx, holder, row, set)
    M.BindDropdownWidget(ctx, holder, row.get, set, row)
    local schema = M.ControlSchema
    if schema and schema.Custom then
        schema.Custom(holder, { id = row.controlId or row.id, kind = "dropdown", scope = ctx.key,
            applyDomain = "settingsRows", meta = row, setting = row.setting, settingPath = row.settingKey,
            get = row.get, set = set, write = row.write, customSetReason = row.customSetReason })
    end
end

-- Builds, places and binds one anchor row at (x, y) of `parent`, cellW wide
-- (the order of Menu2's W.Dropdown and its grid builder). Returns the holder.
function Grid.New(ctx, parent, row, set, x, y, cellW)
    local title = T.Font(parent, "GameFontHighlightSmall", "", T.colors.text, "control")
    P.SetTranslatedText(title, row.label or "")
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    local holder = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    holder:SetSize(cellW, GRID)
    holder.title, holder.row, holder.map = title, row, row.anchorGrid
    HM.AdoptChoiceControl(holder, title, row.label)
    Install(holder, row)
    W.RegisterSearchObject(holder, row.label, "dropdown", { anchor = title, values = holder.values })
    Build(holder)
    P.StyleMenuControl(holder)
    T.ApplyMenuFont(holder.valueText, nil, P.SettingFontRole())
    Measure(holder)
    Layout(holder)
    W.MoveWidget(holder, parent, x, y, cellW, "LEFT")
    Layout(holder)
    Bind(ctx, holder, row, set)
    holder:SetValue(row.get())
    holder:HookScript("OnSizeChanged", Layout)
    holder:HookScript("OnShow", RepaintIfStale)
    T.TrackZoomTabLayout(holder, Remeasure)
    Suite.HostBridge.WatchMenuAppearance(Grid, Grid.Bump)
    live[holder] = true
    return holder
end
