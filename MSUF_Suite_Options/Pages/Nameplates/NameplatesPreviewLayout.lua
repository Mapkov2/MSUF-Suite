local _, P = ...
local M, W, SB = P.M, P.W, P.M.PreviewSelectionBar
local Public = P.Suite.Public
-- A setting of the plate type a sample draws as (m: the sample's metrics).
local Get = P.NameplatesPreviewState.Value
local Layout = {}
P.NameplatesPreviewLayout = Layout

local TOOL_HEIGHT, TOOL_GAP, PAGE_PAD, COLUMN_GAP = 20, 6, 16, 12
local EXPANDED_HEIGHT, MIN_HEIGHT, BODY_TOP, BODY_BOTTOM, LABEL_INSET = 600, 420, 12, 12, 8
local ZOOM_STEPS = { 0.35, 0.50, 0.75, 1, 1.25, 1.50, 2, 3, 4 }
local FIT_PADDING, FIT_MAX, CENTERED_NAME_WIDTH = 20, 3, 170

local function CenteredWidth(m)
    return m.namesOnly and m.customPlateSize and m.horizontal > 1 and math.floor(CENTERED_NAME_WIDTH * m.horizontal + 0.5)
        or CENTERED_NAME_WIDTH
end
local function ManualNamePlacement(m, anchor)
    if m.namesOnly and not m.nameOnlyScope then
        local width = CenteredWidth(m)
        if m.nameAnchor == 1 then return "CENTER", "CENTER", 0, 0, width, "CENTER" end
        return "BOTTOM", "TOP", 0, 2, width, "CENTER"
    elseif anchor then
        local justify = anchor:find("LEFT", 1, true) and "LEFT" or anchor:find("RIGHT", 1, true) and "RIGHT" or "CENTER"
        return anchor, anchor, 0, 0, m.availableNameWidth, justify
    elseif m.nameAnchor == 3 then
        local width = m.barWidth - 8 + (m.classic and m.classicInset or 0)
        return "BOTTOM", "TOP", m.classic and 8.625 * m.horizontal or 0, m.nameSpacing, width, "CENTER"
    elseif m.nameAnchor == 2 then
        local width = m.insideWhenAbove and m.barWidth or m.availableNameWidth
        return "BOTTOMLEFT", "TOPLEFT", 0, m.nameSpacing, width, m.aboveJustify or "LEFT"
    end
    return "LEFT", "LEFT", 4, 0, m.availableNameWidth, "LEFT"
end

-- UpdateAnchors sets both edges against the container when the health
-- value stays inside the bar. The badge then sits outside this text span.
function Layout.NativeHeader(m, setup)
    local fallback = m.forever and "CENTER" or "LEFT"
    m.insideWhenAbove = setup("healthTextInsideBarWhenNameAboveHealthBar", m.forever == true)
    local justify = setup("nameJustificationWhenAboveHealthBar", fallback)
    m.aboveJustify = (justify == "LEFT" or justify == "CENTER" or justify == "RIGHT") and justify or fallback
end

-- Measure the editor's own formatted value after its font has been applied.
-- Native text starts 4 in from the right and leaves 2 before the name.
function Layout.NameRoom(s, m)
    if m.namesOnly or m.nameAnchor == 3 or m.nameAnchor == 2 and m.insideWhenAbove then return m.barWidth end
    local width = s.value:GetStringWidth()
    if not Public(width) or not width then width = 0 end
    return math.max(1, m.barWidth - (m.nameAnchor == 1 and 10 or 6) - width)
end

local function NameAnchor(m, prefix)
    if not m.styled or m.namesOnly and not m.nameOnlyScope then return end
    return P.Suite.NameplateText.NameAnchor(m.view, prefix)
end

function Layout.RenderName(s, m, SetupNumber, Place)
    local prefix, name, bar = s.prefix, s.name, s.bar
    name:EnableMouse(not m.npcWorldName and not s.static)
    local Text, view, baseFont = P.Suite.NameplateText, m.view, m.classic and 10 or m.forever and 14 or 12
    m.centerName = m.styled and Get(m, m.scope .. "CenterName")
    local shared = not (m.npcWorldName or m.skinDisabled) and Text.Shared(view)
    m.textBaseline = m.styled and shared and shared.fontBaselineOffset or 0
    local textOn = shared or Get(m, prefix .. "TextEnabled")
    local rawSize = textOn and Text.ResolveSize(view, prefix .. "NameSize", shared) or 0
    local size = m.customPlateSize and P.Suite.NameplateStyle.ScaleFontSize(rawSize, view, m.classic, baseFont) or rawSize
    local anchor = not m.centerName and NameAnchor(m, prefix)
    name:SetHeight(not (m.npcWorldName or m.skinDisabled) and (textOn or m.customPlateSize) and size > 0 and size
        or (m.customPlateSize and baseFont * m.vertical or SetupNumber("healthBarFontHeight", baseFont * m.vertical)))
    name:ClearAllPoints()
    name.previewCenterNameKey, name.previewCenteredNameSample, name.previewCenteredNameMetrics = nil, nil, nil
    local width, justify = CenteredWidth(m), m.nameAnchor == 3 and "CENTER" or "LEFT"
    if m.npcWorldName then
        name:SetPoint("CENTER", s.cell, "CENTER", 0, 0)
        if m.namesOnly and not m.nameOnlyScope then justify = "CENTER" end
    elseif m.centerName then
        local spacing = m.namesOnly and not m.nameOnlyScope and 2 or m.nameSpacing
        local baseY = -4 + m.nativeBarHeight / 2 + m.heightDelta + spacing + m.textBaseline
        name:SetPoint("BOTTOM", s.cell, "CENTER", 0, baseY + Get(m, prefix .. "NameOffsetY"))
        justify = "CENTER"
        if not s.static then
            name.previewCenterNameKey = m.scope .. "CenterName"
            name.previewCenteredNameSample, name.previewCenteredNameMetrics, name.previewCenteredNameBaseY = s, m, baseY
        end
    else
        local point, relative, x, y, manualWidth, manualJustify = ManualNamePlacement(m, anchor)
        Place(s, name, point, bar, relative, x, y, "Name")
        width, justify = manualWidth, manualJustify
    end
    name:SetWidth(width)
    s.nameText:SetWidth(width)
    s.nameText:SetJustifyH(justify)
end

local function AxisAnchor(point, low, high)
    if point:find(low, 1, true) then return -.5 end
    if point:find(high, 1, true) then return .5 end
    return 0
end

-- Auto center deliberately ignores the saved X offset. When a user moves
-- sideways, convert from the centered text position to the manual anchor so
-- exiting auto center keeps the dragged text at the same place.
function Layout.ManualNameOffsets(name, x, y)
    local s, m = name.previewCenteredNameSample, name.previewCenteredNameMetrics
    local cellX, cellY = s.cell:GetCenter()
    local barX, barY = s.bar:GetCenter()
    local barWidth, barHeight = s.bar:GetWidth(), s.bar:GetHeight()
    local nameHeight, stringWidth = name:GetHeight(), s.nameText:GetStringWidth()
    if not (Public(cellX) and Public(cellY) and Public(barX) and Public(barY) and Public(barWidth) and Public(barHeight)
        and Public(nameHeight) and Public(stringWidth) and cellX and cellY and barX and barY and barWidth and barHeight
        and nameHeight and stringWidth) then return end
    local anchor = NameAnchor(m, s.prefix)
    local point, relative, baseX, baseY, width, justify = ManualNamePlacement(m, anchor)
    -- Without auto center a mirrored header fills the room between the health value and the bar's right edge.
    local mirrored = P.NameplatesPreviewDecor.HeaderMirrored(s, m)
    if mirrored then
        point, relative, baseX, justify = "BOTTOMRIGHT", "TOPRIGHT", -4, "RIGHT"
        width = math.max(1, barWidth - 10 - s.value:GetStringWidth())
    end
    local textCenter = (width - math.min(stringWidth, width)) * AxisAnchor(justify, "LEFT", "RIGHT")
    local manualX = barX + barWidth * AxisAnchor(relative, "LEFT", "RIGHT") + baseX
        - width * AxisAnchor(point, "LEFT", "RIGHT") + textCenter
    local manualY = barY + barHeight * AxisAnchor(relative, "BOTTOM", "TOP") + baseY + (m.textBaseline or 0)
        - nameHeight * AxisAnchor(point, "BOTTOM", "TOP")
    return cellX + x - manualX, cellY + name.previewCenteredNameBaseY + y + nameHeight / 2 - manualY
end

-- Native base point of the health value on the health bar, from
-- Blizzard_NamePlateUnitFrame:UpdateAnchors (live and forever): AboveHealthBar
-- puts it above the bar unless Forever keeps it inside. Layout.lua only offsets
-- the native text, so the preview starts at the same point as the live plate.
function Layout.HealthTextAnchor(nameAnchor, insideWhenAbove, classicBar)
    if nameAnchor == 2 and insideWhenAbove ~= true then return "BOTTOMRIGHT", "TOPRIGHT", -4, 2 end
    return "RIGHT", "RIGHT", -4, nameAnchor == 3 and classicBar == true and -.5 or 0
end

function Layout.PlaceHealthText(s, m, SetupOption, Place)
    local point, relative, x, y = Layout.HealthTextAnchor(m.nameAnchor, m.insideWhenAbove, SetupOption("useClassicHealthBar", m.classic))
    s.value:SetJustifyH("RIGHT")
    s.value:SetJustifyV(point == "BOTTOMRIGHT" and "BOTTOM" or "MIDDLE")
    Place(s, s.healthText, point, s.bar, relative, x, y, "HealthText")
end

-- Live plates show Blizzard's TextStatusBar value, abbreviated by
-- AbbreviateLargeNumbers (capNumericDisplay). The sample calls it too, so its
-- spacing, suffix and locale match; one string per sample percent.
local SAMPLE_MAX_HEALTH, sampleHealthText = 3500000, {}
function Layout.HealthValue(percent)
    local text = sampleHealthText[percent]
    if not text then
        local value = math.floor(SAMPLE_MAX_HEALTH * percent / 100)
        text = AbbreviateLargeNumbers(value) or tostring(value)
        sampleHealthText[percent] = text
    end
    return text
end

function Layout.StyleButton(button)
    local label = P.HM.GetControlLabel(button)
    if not label then return end
    label:ClearAllPoints()
    label:SetPoint("LEFT", button, "LEFT", LABEL_INSET, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -LABEL_INSET, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetMaxLines(1)
end

local function TextWidth(label)
    local measure = label and (label.GetUnboundedStringWidth or label.GetStringWidth)
    return measure and math.ceil(measure(label)) or 0
end

function Layout.FitButton(button, available, minimum)
    local label = P.HM.GetControlLabel(button)
    local textWidth = TextWidth(label)
    local padding = 2 * LABEL_INSET + 4
    local width = math.min(available, math.max(minimum, textWidth + padding))
    if label and textWidth > 0 then
        local scale = math.min(1, math.max(1, width - padding) / textWidth)
        if scale ~= (button.nameplateLabelScale or 1) then
            label:SetScale(scale)
            button.nameplateLabelScale = scale
        end
    end
    button:SetWidth(width)
    return width
end

local function PlaceTool(control, tools, point, x, y)
    control:ClearAllPoints()
    control:SetPoint(point, tools, point, x, y)
end

function Layout.Tools(ui)
    local tools, width = ui.tools, ui.centerWidth or ui.body:GetWidth()
    if not width or width < 1 then return end
    local controls = ui.zoomControls
    -- Without homes the editor still has the separate, wrapping zoom row.
    if not ui.mod.spec.homes and not ui.groupPreviewEnabled then
        local x, y = 0, 0
        for _, entry in ipairs(controls) do
            local size = Layout.FitButton(entry[1], width, entry[2])
            if x + size > width then x, y = 0, y - TOOL_HEIGHT - TOOL_GAP end
            PlaceTool(entry[1], tools, "TOPLEFT", x, y)
            x = x + size + TOOL_GAP
        end
        tools:SetHeight(TOOL_HEIGHT - y)
        ui.zoomRoom = 0
        return
    end
    local right = 12
    for _, index in ipairs({ 6, 1, 4, 3 }) do
        local entry = controls[index]
        local size = Layout.FitButton(entry[1], width, entry[2])
        PlaceTool(entry[1], tools, "TOPRIGHT", -right, -12)
        right = right + size + TOOL_GAP
    end
    ui.zoomRoom = right
    if ui.partHint then
        local below = width - right < 235
        ui.partHint:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 12, below and -38 or -12)
        ui.partHint:SetWidth(math.max(1, width - (below and 0 or right) - 24))
        if ui.selectedTools then ui.selectedTools:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 8, below and -76 or -38) end
    end
    local all = ui.groupPreviewEnabled == true
    ui.overviewSnap:SetShown(all)
    ui.animateButton:SetShown(all)
    local snap = all and ui.overviewSnap or ui.snapButton
    Layout.FitButton(snap, width, 78)
    PlaceTool(snap, tools, "BOTTOMRIGHT", -12, 12)
    if all then
        Layout.FitButton(ui.animateButton, width, 68)
        PlaceTool(ui.animateButton, tools, "BOTTOMRIGHT", -18 - snap:GetWidth(), 12)
    end
end

-- The sample cast: a 3 s loop with a short hold at the end. The preview's
-- motion driver (NameplatesPreviewMotion.lua, one throttled OnUpdate while
-- the preview shows and something moves) calls Layout.TickCast; the castbar
-- itself has no script. The fill and the countdown move together, the text
-- changes only when its tenths do.
local CAST_DURATION, CAST_END_HOLD = 3, 0.35

local function PaintCastReadout(sample, elapsed)
    local time = sample.castTimeElapsed and elapsed or CAST_DURATION - elapsed
    local tenths = math.floor(time * 10 + 0.5)
    if sample.castTime:IsShown() and sample.castTenths ~= tenths then
        sample.castTenths = tenths
        local format = sample.castTimeElapsed and "%.1fs/%.1fs" or "%.1fs"
        sample.castTimeText:SetFormattedText(format, tenths / 10, CAST_DURATION)
    end
end

function Layout.TickCast(sample, delta)
    sample.castElapsed = ((sample.castElapsed or 0) + delta) % (CAST_DURATION + CAST_END_HOLD)
    local elapsed = math.min(sample.castElapsed, CAST_DURATION)
    sample.castProgress:SetValue(elapsed * 100 / CAST_DURATION)
    PaintCastReadout(sample, elapsed)
end

-- animate: the cast loops (the driver ticks it); else a still example fill.
function Layout.PaintCastTime(sample, animate, showElapsed)
    local wasAnimated = sample.animateCast
    if sample.castTimeElapsed ~= showElapsed then sample.castTenths = nil end
    sample.animateCast, sample.castTimeElapsed = animate, showElapsed
    if animate then
        if not wasAnimated then sample.castElapsed, sample.castTenths = 0, nil end
        Layout.TickCast(sample, 0)
    else
        if wasAnimated then sample.castProgress:SetValue(65) end
        sample.castTimeText:SetText(showElapsed and "1.3s/2.0s" or "2.3s")
    end
end

-- Blizzard scales the icons of an aura row, never the list they sit in (NamePlateAurasMixin:RefreshList): the aura icon size
-- must not move the row. Runs after the sample's aura filter has chosen the icons.
function Layout.SizeAuraIcons(s)
    for _, row in ipairs({ s.auras, s.buffs, s.control }) do
        local scale, count = row.iconScale, 0
        local grid = row.nativeGrid
        local stride = grid and grid.stride or 12
        local step = 24 + (grid and grid.gap or 0)
        for _, slot in ipairs(row.icons) do
            slot.edge:SetScale(scale)
            slot.icon:SetScale(scale)
            if slot.stack then slot.stack:SetScale(scale) end
            -- Restore hidden slots too. Switching from a player to an NPC
            -- can reveal a second control icon without rebuilding the row.
            if grid or row.wasGrid then
                local corner = grid and grid.corner or (row == s.buffs and "RIGHT" or "LEFT")
                local dx = grid and grid.dx or (row == s.buffs and -1 or 1)
                slot.edge:ClearAllPoints()
                slot.edge:SetPoint(corner, row, corner, count % stride * step * dx, math.floor(count / stride) * step * (grid and grid.dy or 1))
            end
            if slot.edge:IsShown() then count = count + 1 end
        end
        row.wasGrid = not not grid
        if count > 0 then
            row:SetSize(((math.min(stride, count) - 1) * step + 22) * scale, (math.floor((count - 1) / stride) * step + 22) * scale)
        end
    end
end

function Layout.PrioritizeHandles(s)
    if s.static then return end
    -- Overlapping text and icons should win a click over the bar they decorate.
    local barLevel = s.bar:GetFrameLevel()
    s.name:SetFrameLevel(barLevel + 1)
    s.healthText:SetFrameLevel(barLevel + 2)
    if s.identityHandle then s.identityHandle:SetFrameLevel(barLevel + 3) end
    local castLevel = s.castProgress:GetFrameLevel()
    s.castName:SetFrameLevel(castLevel + 1)
    s.castTime:SetFrameLevel(castLevel + 2)
    s.castTarget:SetFrameLevel(castLevel + 3)
    s.castIcon:SetFrameLevel(castLevel + 4)
    s.shield:SetFrameLevel(castLevel + 4)
end

local function LayoutSelectedTools(bar, width)
    if not bar or not bar:IsShown() then return 0 end
    local limit = width - 12
    if limit < 20 then return 0 end
    local x, y, widest = 0, 0, 0
    for _, button in ipairs(bar.buttons) do
        if button:IsShown() then
            local size = Layout.FitButton(button, limit, 20)
            if x + size > limit then x, y = 0, y + TOOL_HEIGHT + 3 end
            PlaceTool(button, bar, "TOPLEFT", 6 + x, -3 - y)
            widest = math.max(widest, x + size)
            x = x + size + 4
        end
    end
    if widest == 0 then
        bar:SetSize(1, 1)
        return 0
    end
    bar:SetSize(widest + 12, y + TOOL_HEIGHT + 6)
    return bar:GetHeight() + 6
end

-- The selected part's tools sit top left on the canvas (the Sample menu and
-- the background picker are in the preview toolbar above it). The bottom
-- keeps a small margin (no hint or caption on the canvas).
local BOTTOM_ROOM = 8
function Layout.Samples(ui)
    Layout.Tools(ui)
    local width, height = ui.canvas:GetWidth(), ui.canvas:GetHeight()
    if not width or width <= 24 or not height or height <= 0 then return end
    local homes = ui.mod.spec.homes
    local top = homes and (width - ui.zoomRoom < 235 and 76 or 38) or 8
    ui.fitTop = top + LayoutSelectedTools(ui.selectedTools, math.max(60, width - 16 - (homes and 0 or ui.zoomRoom)))
    ui.fitBottom = BOTTOM_ROOM
end

function Layout.Columns(pageWidth, frame)
    return P.EditorShell.Columns(pageWidth - 2 * PAGE_PAD, true, COLUMN_GAP, frame)
end
Layout.PAGE_PAD = PAGE_PAD

local function PlaceColumn(frame, body, x, bottom, width)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", body, "TOPLEFT", x, 0)
    frame:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", x, bottom)
    frame:SetWidth(width)
end

-- The preview column stacks up from the body's bottom edge: selection bar,
-- tools, then the canvas takes the remaining height.
local function PlacePreview(self, left, width)
    local body, canvas, tools = self.body, self.canvas, self.tools
    tools:ClearAllPoints()
    if self.selection then
        self.selection:ClearAllPoints()
        self.sizeBar:ClearAllPoints()
        self.sizeBar:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", left, 4)
        self.selection:SetPoint("BOTTOMLEFT", self.sizeBar, "TOPLEFT", 0, 3)
        P.PreviewInteraction.LayoutSelectionBar(self.selection, width)
        canvas:SetPoint("BOTTOMLEFT", self.selection, "TOPLEFT", 0, 5)
    else
        canvas:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", left, 4)
    end
    if self.mod.spec.homes then
        tools:SetAllPoints(canvas)
    else
        tools:SetPoint("BOTTOMLEFT", self.selection or body, self.selection and "TOPLEFT" or "BOTTOMLEFT",
            self.selection and 0 or left, 5)
        tools:SetWidth(width)
        canvas:SetPoint("BOTTOMLEFT", tools, "TOPLEFT", 0, 4)
    end
    canvas:SetWidth(width)
end

-- The shared preview toolbar (Menu/PreviewToolbar.lua) heads the canvas; in
-- the compact strip it shows nothing. Returns the room it takes above the canvas.
local function PlaceToolbar(self, x, width)
    local bar = self.previewToolbar
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -self.previewTop)
    bar:Refresh()
    local height = bar:Layout(width)
    if height > 0 and self.mod.spec.homes and not self.showSampleTools then
        bar:Hide()
        return 0
    end
    return height > 0 and height + P.PreviewToolbar.BELOW or 0
end

-- The canvas follows the toolbar at the top and the tool stack at the bottom.
-- Move only their anchors while hovering. Keep the samples, zoom and selection intact.
local function ShiftPreview(self, left)
    if self.selection then
        self.sizeBar:ClearAllPoints()
        self.sizeBar:SetPoint("BOTTOMLEFT", self.body, "BOTTOMLEFT", left, 4)
    end
    self.previewToolbar:ClearAllPoints()
    self.previewToolbar:SetPoint("TOPLEFT", self.body, "TOPLEFT", left, 0)
    self.canvas:ClearAllPoints()
    self.canvas:SetPoint("TOPLEFT", self.body, "TOPLEFT", left, -self.canvasTop)
    if not self.mod.spec.homes then self.canvas:SetPoint("BOTTOMLEFT", self.tools, "TOPLEFT", 0, 4)
    elseif self.selection then self.canvas:SetPoint("BOTTOMLEFT", self.selection, "TOPLEFT", 0, 5)
    else self.canvas:SetPoint("BOTTOMLEFT", self.body, "BOTTOMLEFT", left, 4) end
end

local function ShiftLooksCanvas(self, left, top)
    local body, canvas = self.body, self.canvas
    self.previewToolbar:ClearAllPoints()
    self.previewToolbar:SetPoint("TOPLEFT", body, "TOPLEFT", left, -top)
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", body, "TOPLEFT", left, self.previewTop - self.canvasTop - top)
    canvas:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", left, self.previewTop - top + 4)
end

function Layout.Apply(self, geometryOnly)
    if self.personalPreviewEnabled then return P.NameplatesPersonal.Layout(self) end
    local body, canvas, tools = self.body, self.canvas, self.tools
    -- Docking can reset child levels without resizing. Keep the zoom buttons above the canvas before reusing geometry.
    local level = canvas:GetFrameLevel() + 30
    if tools:GetFrameLevel() ~= level then tools:SetFrameLevel(level) end
    local editing = not self.compact and not self.groupPreviewEnabled
    local width = body:GetWidth() or 0
    local overlayOpen = P.NameplatesOverlay.IsOpen() == true
    local compact = self.compact == true
    local combat = P.Combat() == true
    local units = P.EditorPreviewUnits(body)
    local height = body:GetHeight()
    if geometryOnly and self._lastGeomHeight == height and self._lastGeomWidth == width and self._lastGeomEditing == editing
        and self._lastGeomOverlay == overlayOpen and self._lastGeomCompact == compact
        and self._lastGeomCombat == combat and self._lastGeomUnits == units then
        return
    end
    P.EditorShell.ResetLayoutMotion(self)
    P.EditorTopBar.BindPair(self)
    self.shiftPreview, self.layoutBottom = editing and ShiftPreview or nil, 4
    self._lastGeomWidth, self._lastGeomEditing = width, editing
    self._lastGeomOverlay, self._lastGeomCompact = overlayOpen, compact
    self._lastGeomCombat, self._lastGeomUnits = combat, units
    local columns = Layout.Columns(width + 2 * PAGE_PAD, body)
    self._lastGeomHeight, self.previewTop = height, 0
    local bottom = 4
    if self.stackPreview and not compact then
        -- The pinned section cannot scroll. Split its actual height between the editor and the canvas.
        columns = P.EditorShell.StackedColumns(body, width, math.floor(height / 2))
        self.previewTop = height - columns.visible
        self.shiftPreview = nil
        bottom = columns.visible + columns.gap
    end
    self.columns = columns
    -- All nameplates: the look column (NameplatesLooks) stands in for the parts list and the settings.
    local looks = self.groupPreviewEnabled and not compact and P.NameplatesLooks.Page(self) or nil
    local looksPreviewX = looks and select(3, looks:Place(columns, 0, columns.stacked and bottom or 0)) or nil
    if self.looksPage then self.looksPage.frame:SetShown(looks ~= nil) end
    self.overlayColumn = looks and looks.frame
    local previewWidth = (editing or looks) and columns.preview or width
    self.centerWidth = previewWidth
    self.inspector:SetShown(editing and not overlayOpen)
    canvas:ClearAllPoints()
    local left = editing and columns.previewX or looksPreviewX or 0
    self.canvasTop = self.previewTop + PlaceToolbar(self, left, previewWidth) + (editing and P.PreviewGroup.ROW or 0)
    canvas:SetPoint("TOPLEFT", body, "TOPLEFT", left, -self.canvasTop)
    self.tools:SetShown(editing or looks ~= nil)
    self.snapButton:SetShown(editing)
    if self.groupHint then self.groupHint:SetShown(editing) end
    if SB then SB.SetShown(body, editing) end
    if not editing then
        self.elementPanel:Hide()
        self.fitTop, self.fitBottom = 0, 0
        if self.selectedTools then self.selectedTools:Hide() end
        if looks then
            canvas:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", left, 4)
            canvas:SetWidth(previewWidth)
            P.EditorTopBar.BindPair(self, looks.frame, ShiftLooksCanvas)
            Layout.Tools(self)
        else
            canvas:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 8)
        end
        return
    end
    P.EditorShell.PlaceList(self, columns, bottom)
    PlaceColumn(self.inspector, body, columns.inspectorX, bottom, columns.inspector)
    PlacePreview(self, columns.previewX, columns.preview)
    if geometryOnly then return end
    self:LayoutElements()
    P.NameplatesInspector.Refresh(self)
    Layout.Samples(self)
end

-- Canvas offsets are in unscaled canvas units; SetPoint offsets are local
-- to the scaled stage. Keep zoom from multiplying a user's pan. The compact
-- strip always shows the plate 1:1 and centered; zoom and pan wait for the
-- expanded editor.
local function PositionStage(ui, x, y)
    local stage, zoom = ui.stage, ui.zoom
    if ui.compact then zoom, x, y = 1, 0, 0 end
    stage:SetScale(zoom)
    stage:ClearAllPoints()
    stage:SetPoint("CENTER", ui.canvas, "CENTER", x / zoom, y / zoom)
    ui.viewX, ui.viewY = x, y
    if ui.view then ui.view.x, ui.view.y = x, y end
end

local function FitBounds(ui)
    local stage = ui.stage
    local centerX, centerY = stage:GetCenter()
    local stageScale = stage:GetEffectiveScale()
    if not (Public(centerX) and Public(centerY) and Public(stageScale) and centerX and centerY and stageScale > 0) then return end
    local left, right, bottom, top
    local sample = ui.sampleKind == "friendly" and ui.samplesByPrefix and ui.samplesByPrefix.friendly
    local peers = sample and sample.peers
    local count = #ui.handles
    for i = 1, count + (peers and #peers or 0) do
        local handle = ui.handles[i] or peers[i - count]
        local visible = handle:IsVisible()
        if Public(visible) and visible then
            local x, y, w, h = handle:GetRect()
            local scale = handle:GetEffectiveScale()
            if Public(x) and Public(y) and Public(w) and Public(h) and Public(scale) and x and w > 0 and h > 0 then
                scale = scale / stageScale
                left = math.min(left or math.huge, x * scale - centerX)
                bottom = math.min(bottom or math.huge, y * scale - centerY)
                right = math.max(right or -math.huge, (x + w) * scale - centerX)
                top = math.max(top or -math.huge, (y + h) * scale - centerY)
            end
        end
    end
    return left, bottom, right, top
end

function Layout.UpdateViewport(ui)
    local x, y = ui.panX, ui.panY
    if ui.fitMode then
        local topInset = ui.fitTop or 0
        local bottomInset = ui.fitBottom or 0
        local width = ui.canvas:GetWidth() - 2 * FIT_PADDING
        local height = ui.canvas:GetHeight() - 2 * FIT_PADDING - topInset - bottomInset
        -- The dock can be a single pixel during activation. Let its size callback fit the real viewport.
        if width < 1 or height < 1 then return end
        local left, bottom, right, top = FitBounds(ui)
        if left and (right <= left or top <= bottom) then return end
        ui.zoom = left and math.min(FIT_MAX, width / (right - left), height / (top - bottom)) or 1
        ui.fitZoom = ui.zoom
        if left then
            x, y = -(left + right) * ui.zoom / 2, -(bottom + top) * ui.zoom / 2 + (bottomInset - topInset) / 2
        end
    end
    PositionStage(ui, x, y)
    if ui.zoomLabel then ui.zoomLabel:SetText(string.format("%d%%", math.floor(ui.zoom * 100 + .5))) end
end

function Layout.Fit(ui)
    if ui.kit.drag or ui.view and ui.view.input and ui.view.input.button then return end
    ui.fitMode, ui.panX, ui.panY = true, 0, 0
    if ui.view then ui.view.part, ui.view.hand = nil, nil end
    Layout.UpdateViewport(ui)
end

-- The view onto a part picked in the list or found by the search (P.PreviewToolbar.FocusPart, NameplatesNav
-- A.Focus): Fit is the fit mode's zoom; a part's zoom leaves fit mode; Fit and a zoom set by hand end it.
function Layout.View(ui)
    if ui.view then return ui.view end
    local view = { canvas = ui.canvas, x = ui.viewX, y = ui.viewY }
    function view.Step(delta) Layout.StepZoom(ui, delta) end
    function view.Fit() return ui.fitZoom or ui.zoom end
    function view.Current() return ui.zoom end
    function view.Set(zoom)
        if not zoom then return Layout.Fit(ui) end
        ui.fitMode, ui.zoom, ui.panX, ui.panY = nil, zoom, 0, 0
        Layout.UpdateViewport(ui)
    end
    function view.Pan(x, y)
        ui.fitMode, ui.panX, ui.panY = nil, x, y
        PositionStage(ui, x, y)
    end
    ui.view = view
    return view
end

function Layout.KeepViewport(ui)
    if not ui.fitMode then return end
    -- Re-fitting after an edit can center the very element that was moved.
    ui.fitMode, ui.panX, ui.panY = nil, ui.viewX, ui.viewY
end

function Layout.SetZoom(ui, zoom)
    if ui.kit.drag or ui.view and ui.view.input and ui.view.input.button then return end
    ui.fitMode, ui.zoom = nil, zoom
    if ui.view then ui.view.part, ui.view.hand = nil, true end
    Layout.UpdateViewport(ui)
end

function Layout.StepZoom(ui, direction)
    if direction == 0 then return end
    local first, last, step = 1, #ZOOM_STEPS, 1
    if direction < 0 then first, last, step = last, first, -1 end
    for index = first, last, step do
        local zoom = ZOOM_STEPS[index]
        if (zoom - ui.zoom) * step > .001 then return Layout.SetZoom(ui, zoom) end
    end
end

function Layout.StopPan(ui)
    if ui.view and ui.view.input then ui.view.input:Stop(false) end
end

-- A click on the empty canvas selects the whole nameplate (plan D6) and
-- gives the keys back from the parts list.
function Layout.ClickCanvas(ui)
    P.ElementList.Blur(ui.elementPanel)
    if ui.kit.drag or ui.compact or ui.groupPreviewEnabled or P.Combat() then return end
    P.NameplatesElements.SelectGlobal(ui)
end

function Layout.BindViewportInput(ui)
    local canvas = ui.canvas
    canvas:SetScript("OnMouseUp", function(_, key)
        if key == "LeftButton" then Layout.ClickCanvas(ui) end
    end)
    local input = P.PreviewCanvas.BindView(Layout.View(ui), canvas, {
        scroll = P.PreviewCanvas.MenuScroll,
        press = function() P.ElementList.Blur(ui.elementPanel) end,
    })
    input:Handles(ui.kit)
    for _, entry in ipairs(ui.zoomControls) do
        if entry[1] ~= ui.zoomLabel then input:Wheel(entry[1]) end
    end
    if ui.backgroundButton then input:Wheel(ui.backgroundButton) end
    -- The dock can finish sizing the canvas after the sample has painted.
    -- Keep the host's scene crop in sync as the dock grows from its initial strip.
    canvas:HookScript("OnSizeChanged", function()
        if ui.compact or ui.painting or not canvas:IsVisible() or P.Combat() then return end
        if ui.groupPreviewEnabled then P.NameplatesMultiPreview.Fit(ui)
        elseif ui.fitMode then Layout.UpdateViewport(ui) end
    end)
end

-- The editor fills the page's visible height: the expander's preferred size
-- becomes the room the menu's header host leaves. A probe asks for more than
-- fits; the host's shortfall says how much does (no shortfall: the menu's
-- geometry is still settling, the last size stays).
local PROBE = 4000
function Layout.FitHeight(ui)
    local expander = ui.expander
    if not (expander and expander.GetPreferredExpansionShortfall) or expander.disposed then return false end
    local saved = expander.preferredExpandedSectionHeight
    expander.preferredExpandedSectionHeight = PROBE
    local shortfall = tonumber(expander:GetPreferredExpansionShortfall()) or 0
    expander.preferredExpandedSectionHeight = saved
    if shortfall <= 0 then return false end
    local height = math.max(MIN_HEIGHT + BODY_TOP + BODY_BOTTOM, math.floor(PROBE - shortfall))
    if height == saved then return false end
    expander.preferredExpandedSectionHeight = height
    expander.preferredExpandedHeight = height - BODY_TOP - BODY_BOTTOM
    if expander.expanded then expander:Relayout("NAMEPLATES_FILL") end
    return true
end

-- The page is the editor: the expander stays open while the page shows,
-- whatever the menu's Expand/Compact preference says for other previews.
local function OpenEditor(ui, retry)
    local expander = ui.expander
    if not expander or expander.disposed then return false end
    local resized = Layout.FitHeight(ui)
    if expander.expanded then return resized end
    if expander:Open("NAMEPLATES_EDITOR") then return true end
    -- A page that does not own its section yet refuses; once it settles, again.
    if not retry then
        local section = ui.body:GetParent()
        C_Timer.After(0, function() if section:IsVisible() then OpenEditor(ui, true) end end)
    end
    return false
end

-- A window resize changes the room; the shown editor follows it.
local function WatchWindow(ui)
    Layout.active = ui
    local window = M.frame
    if not window or not window.HookScript or window._msufSuiteNameplatesFill then return end
    window._msufSuiteNameplatesFill = true
    window:HookScript("OnSizeChanged", function()
        local active = Layout.active
        if active and not P.HM.IsWindowLayoutAnimating(window) and active.body:IsVisible() then Layout.FitHeight(active) end
    end)
end

-- The fixed section keeps only the editor: its title strip, the old hint
-- row and the Expand/Compact button go.
local function StripChrome(ui, section, toolbar, expander)
    if section.title then section.title:Hide() end
    local divider = rawget(toolbar, "divider")
    if divider then divider:Hide() end
    ui.hint:Hide()
    if expander and expander.button then expander.button:Hide() end
end

local function Activate(ui, section, record)
    local body = ui.body
    record.onActivate = function()
        -- Ownership settling can hide the body before the wrapper shows.
        body:SetFrameLevel(section:GetFrameLevel() + 2)
        body:Show()
        if not ui.host.active then ui.host:Activate() end
        WatchWindow(ui)
        local layoutDone = OpenEditor(ui)
        if ui.expander and ui.expander.expanded and not layoutDone then ui.expander:Relayout("NAMEPLATES_PREVIEW") end
        body.Refresh()
    end
end

function Layout.Attach(ui, section, toolbar, record)
    local body, ctx = ui.body, ui.ctx
    local function Refresh()
        if not body:IsVisible() or (ctx and ctx.key and M.activeKey and M.activeKey ~= ctx.key) then return end
        if not ui.host.active then ui.host:Activate() end
        -- Dock callbacks share one preview paint after the host settles its geometry.
        ui:Layout(true)
        ui.pendingDockLayout = true
        ui.host:Request("layout")
    end
    body.Refresh = Refresh
    function body:ApplyCompactPreviewPresentation(compact)
        compact = compact == true
        -- Settings links and header resizing reapply the current presentation.
        -- Keep the selected element and its X/Y input during a reflow.
        local changed = ui.compact ~= compact
        if changed then
            ui:CancelDrag(true)
            ui:Select(nil)
            ui.compact = compact
        end
        -- Leaving the page compacts the editor just before hiding it; drop the paint
        -- when the section is no longer visible (or when leaving this page).
        if not section:IsVisible() or not body:IsVisible() or (ctx and ctx.key and M.activeKey and M.activeKey ~= ctx.key) then
            ui.host:Deactivate()
            return
        end
        if changed or not ui.pendingDockLayout or ui._lastGeomWidth ~= (body:GetWidth() or 0) then
            Refresh()
        end
        -- Only leaving the page closes the editor; anything else reopens it.
        if compact and section:IsVisible() then
            C_Timer.After(0, function() if section:IsVisible() then OpenEditor(ui) end end)
        end
    end
    -- Use the same page ownership lifecycle as UF/GF. The fixed section owns
    -- the header anchor; scrolling only moves the settings wrapper below it.
    if W.AttachPinnedPreview then
        W.AttachPinnedPreview(section, body, { stateKey = "nameplatePreview",
            pageKey = ctx.key, wrapper = ctx.wrapper })
    end
    local expander
    if W.AttachFixedPreviewExpander then
        expander = W.AttachFixedPreviewExpander(section, toolbar, body, {
            pageKey = ctx.key, wrapper = ctx.wrapper, horizontalInset = PAGE_PAD,
            compactHeight = 116, compactTop = -38,
            expandedHeight = EXPANDED_HEIGHT, expandedTop = -BODY_TOP,
            expandedSectionHeight = EXPANDED_HEIGHT + BODY_TOP + BODY_BOTTOM,
            refreshPreview = Refresh,
        })
    end
    ui.expander = expander
    StripChrome(ui, section, toolbar, expander)
    -- FixedPreviewSection reserves the compact height on construction. The
    -- expander registers controls but does not initialize their presentation.
    body:ApplyCompactPreviewPresentation(expander ~= nil)
    body:SetScript("OnSizeChanged", Refresh)
    body:SetScript("OnShow", Refresh)
    local function DeactivateHost() ui.host:Deactivate() end
    section:HookScript("OnHide", DeactivateHost)
    if ctx.wrapper then ctx.wrapper:HookScript("OnHide", DeactivateHost) end
    P.PreviewToolbar.EscapeFits(ui.kit.opts, Layout.View(ui))
    if ctx.AddResizeCallback then
        ctx:AddResizeCallback(function() if section:IsVisible() then Layout.FitHeight(ui) end end)
    end
    if record then Activate(ui, section, record) end
end
