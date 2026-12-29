local _, P = ...
local K, Tr = P.PreviewCanvas, P.Tr
local E, Layers = P.MeterPreviewEditor, P.MeterPreviewLayers
local function Properties(handle, size, layer, fallback)
    handle.sizeSetting, handle.layerSetting, handle.defaultSizeSetting = size or false, layer or false, fallback or false
end

-- The header buttons' handles: the group first (the Header buttons part selects it before any
-- single button), then each button; the Current / Overall toggle is selectable and a click
-- still switches the sample's fight, as in the window.
local function ButtonTargets(ui, preview, win, targets)
    local sections = { settings = "general", reset = "damageMeter_module", session = "meter_meter", type = "meter_meter",
        target = "button_target" }
    targets.buttons = {}
    E.ButtonGroup(preview, win)
    local buttonLabels = { settings = "Window settings", reset = "Clear combat data", session = "Fight", type = "Meter", target = "Filter damage by target" }
    local buttonKeys = { settings = "windowCount", reset = "action.reset_data", session = "w1Session", type = "w1Type", target = "targetSelector" }
    for key, button in pairs(win.buttons) do
        button:SetFrameLevel(win.header:GetFrameLevel() + 8)
        local section = "suite_damageMeter_" .. (sections[key] or "window")
        local target = K.Jump(ui, button, win.header, section)
        target:SetFrameLevel(win.header:GetFrameLevel() + 9)
        targets.buttons[key], target.metaId = target, key
        if key == "sessionToggle" then
            local toggle = function() P.S.DamageMeterTogglePreviewSession(win, ui.refreshPreview) end
            button:SetScript("OnClick", toggle)
            E.Handle(preview, target, button, "window", "Current / Overall toggle", "buttons", section, "headerSessionShortcuts")
            target.openSample = toggle
        else
            button:SetScript("OnClick", function() ui:Focus(section) end)
            E.Handle(preview, target, button, key .. "Offset", buttonLabels[key], "buttons", section, buttonKeys[key])
            Properties(target, key .. "Size", nil, "headerIconSize")
            if key == "session" then
                target.openSample = function(owner) P.S.DamageMeterOpenPreviewFight(win, owner, ui.refreshPreview) end
            end
        end
        P.HM.SkipHistoryCheckpoint(button)
    end
end

-- A row's handles: the bar, its texts and icon (rows come with the sample's players: "In a raid"
-- adds rows after the first paint).
local function RowTargets(ui, preview, targets, i, row)
    row:SetScript("OnClick", function() ui:Focus("suite_damageMeter_bars") end)
    targets.rows[i] = { barHit = K.Jump(ui, row, row, "suite_damageMeter_bars"),
        name = K.Jump(ui, row.nameText, row, "suite_damageMeter_namesFont"),
        value = K.Jump(ui, row.valueText, row, "suite_damageMeter_valuesFont"),
        icon = K.Jump(ui, row.icon, row, "suite_damageMeter_bars") }
    local hits = targets.rows[i]
    hits.barHit:SetFrameLevel(row:GetFrameLevel() + 1)
    hits.barHit.metaId, hits.name.metaId, hits.value.metaId, hits.icon.metaId = "barHit", "name", "value", "icon"
    E.Handle(preview, hits.barHit, row, "barsOffset", "Bars", "bars", "suite_damageMeter_bars", "barHeight")
    E.Handle(preview, hits.name, row.nameText, "nameOffset", "Name", "name", "suite_damageMeter_namesFont", "leftSize")
    E.Handle(preview, hits.value, row.valueText, "valueOffset", "Value", "value", "suite_damageMeter_valuesFont", "rightSize")
    E.Handle(preview, hits.icon, row.icon, "iconOffset", "Bar icons", "icon", "suite_damageMeter_bars", "iconStyle")
    hits.value.previewRow = row
    Properties(hits.barHit, "barHeight", "barsLayer")
    Properties(hits.name, "leftSize", "nameLayer")
    Properties(hits.value, "rightSize", "valueLayer")
    Properties(hits.icon, "iconSize", "iconLayer", "barHeight")
    if row.rankText then
        hits.rank = K.Jump(ui, row.rankText, row, "suite_damageMeter_namesFont")
        E.Handle(preview, hits.rank, row.rankText, "nameOffset", "Show rank numbers", "name", "suite_damageMeter_namesFont", "rank")
        Properties(hits.rank, "leftSize", "nameLayer")
        hits.rank.metaId = "rank"
    end
    P.HM.SkipHistoryCheckpoint(row)
end

-- The value columns' handles (number format Columns): built once the runtime made the columns.
local COLUMNS = { { "rateColumn", "rateText", "Per second column width", "rateColumnWidth" },
    { "percentColumn", "percentText", "Percent column width", "percentColumnWidth" } }
local function ColumnTargets(ui, preview, hits, row)
    if hits.rateColumn or not row.rateText then return end
    for _, column in ipairs(COLUMNS) do
        local id, region = column[1], row[column[2]]
        local handle = K.Jump(ui, region, row, "suite_damageMeter_valuesFont")
        E.Handle(preview, handle, region, "valueOffset", column[3], "value", "suite_damageMeter_valuesFont", column[4])
        handle.metaId, handle.previewRow, hits[id] = id, row, handle
    end
end

local function Hits(ui, win)
    local preview = ui.meterPreview
    local targets = {}
    targets.body = K.Jump(ui, win.body, win.body, "suite_damageMeter_windows")
    targets.body:SetFrameLevel(win.body:GetFrameLevel())
    targets.header = K.Jump(ui, win.header, win.header, "suite_damageMeter_window")
    targets.header:SetFrameLevel(win.header:GetFrameLevel())
    targets.title = K.Jump(ui, win.title, win.header, "suite_damageMeter_window")
    targets.timer = K.Jump(ui, win.timer, win.header, "suite_damageMeter_timer")
    E.Handle(preview, targets.body, win.body, "window", "Window", "window", "suite_damageMeter_windows", "w1Width")
    E.Handle(preview, targets.header, win.header, "window", "Header", "header", "suite_damageMeter_window", "headerHeight")
    E.Handle(preview, targets.title, win.title, "titleOffset", "Title", "title", "suite_damageMeter_window", "titleSize")
    E.Handle(preview, targets.timer, win.timer, "headerTimerOffset", "Combat timer", "timer", "suite_damageMeter_timer", "headerTimerSize")
    targets.timer.settingsKey = "combatTime"
    targets.body.metaId, targets.header.metaId, targets.title.metaId, targets.timer.metaId = "body", "header", "title", "timer"
    targets.body.widthSetting, targets.body.heightSetting, targets.body.layerSetting = "windowWidth", "windowHeight", "windowLayer"
    Properties(targets.header, "headerHeight")
    Properties(targets.title, "titleSize", nil, "headerFontSize")
    Properties(targets.timer, "headerTimerSize", nil, "headerFontSize")
    ButtonTargets(ui, preview, win, targets)
    targets.rows = {}
    return targets
end

local function ExtraTargets(preview, win)
    local targets = preview.targets
    for i, row in ipairs(win.rows) do
        if not targets.rows[i] then RowTargets(preview.ui, preview, targets, i, row) end
        ColumnTargets(preview.ui, preview, targets.rows[i], row)
    end
    if win.sampleTip and not targets.tooltip then
        local handle = K.Jump(preview.ui, win.sampleTip, win.sampleTip, "suite_damageMeter_detailsFont")
        E.Handle(preview, handle, win.sampleTip, "window", "Hover tooltip", "tooltip", "suite_damageMeter_detailsFont", "tooltipScale")
        targets.tooltip, handle.metaId = handle, "tooltip"
    end
    if win.panel and not preview.targets.details then
        local handle = K.Jump(preview.ui, win.panel, win.panel, "suite_damageMeter_detailsFont")
        E.Handle(preview, handle, win.panel, "window", "Details", "details", "suite_damageMeter_detailsFont", "detailsFontCustom")
        preview.targets.details, handle.metaId = handle, "details"
    end
    if not win.sampleTimer or preview.targets.floatingTimer then return end
    local handle = K.Jump(preview.ui, win.sampleTimer, preview.stage, "suite_damageMeter_timer")
    E.Handle(preview, handle, win.sampleTimer, "timerDock", "Floating timer", "floatingTimer", "suite_damageMeter_timer", "timerSize")
    handle.settingsKey = "combatTime"
    handle.sizeSetting = "timerSize"
    preview.targets.floatingTimer, handle.metaId = handle, "floatingTimer"
end

-- A screen marker: the placed window or timer as a plain silhouette in its own colors at its
-- screen place (no caption; the selection outline and drag stay). `label` names it for the
-- selection bar and the inspector only.
local function Silhouette(preview, parent, label, prefix, layer, section, key)
    local pos = CreateFrame("Frame", nil, parent)
    local button = CreateFrame("Button", nil, parent)
    pos:SetSize(122, 22)
    button.fill = button:CreateTexture(nil, "BACKGROUND")
    button.fill:SetAllPoints(button)
    E.Handle(preview, button, pos, prefix, label, layer, "suite_damageMeter_" .. section, key)
    button.position = pos
    return button
end

local function PaintSilhouette(marker, color, alpha)
    local r, g, b = P.Suite.RGB(color)
    marker.fill:SetColorTexture(r or .1, g or .1, b or .1, math.max(.35, alpha or 1))
end

-- Screen placement uses the live window's bottom-right origin and scale,
-- and the free timer's screen-center origin. The styling sample stays fitted.
local function PositionMarker(marker, map, point, x, y, scale, widthHint, heightHint)
    local width, height = map:GetWidth(), map:GetHeight()
    local markerWidth, markerHeight = math.min(width, widthHint), math.min(height, heightHint)
    marker.position:SetSize(markerWidth, markerHeight)
    local halfW, halfH = markerWidth / 2, markerHeight / 2
    local minX, maxX, minY, maxY = halfW, width - halfW, halfH, height - halfH
    if point == "BOTTOMRIGHT" then minX, maxX, minY, maxY = halfW * 2, width, 0, height - halfH * 2 end
    local placedX, placedY = math.max(minX, math.min(maxX, x)), math.max(minY, math.min(maxY, y))
    marker.positionScale = scale
    marker.clampedX, marker.clampedY = (placedX - x) / scale, (placedY - y) / scale
    marker.position:ClearAllPoints()
    marker.position:SetPoint(point, map, "BOTTOMLEFT", placedX, placedY)
end

local function PaintScreen(preview, win)
    local screen, c = preview.screen, win.menuConfig or P.S.Config("damageMeter")
    local width, height = math.max(1, UIParent:GetWidth()), math.max(1, UIParent:GetHeight())
    local scale = math.min(preview.availableWidth / width, 220 / height)
    local fit = scale
    if preview.viewZoom then scale = preview.viewZoom:Scale(fit) end
    screen:SetSize(width * scale, height * scale)
    K.Anchor(preview.viewZoom, screen, "TOP", preview.viewport, "TOP", 0, 0)
    local marker, timer = screen.window, screen.timer
    local x, y = E.PlacedKeys(preview, marker, c)
    marker:SetShown(x ~= nil)
    if x then
        if win.resolveScreenOffsets then win:resolveScreenOffsets() end
        local zoom = win.previewZoom or 1
        local windowScale = scale * zoom
        local offsetX, offsetY = win.previewX or c[x], win.previewY or c[y]
        PositionMarker(marker, screen, "BOTTOMRIGHT", (width + offsetX * zoom) * scale, offsetY * windowScale,
            scale * (win.previewOffsetScale or zoom),
            math.max(84, win.frame:GetWidth() * windowScale), math.max(22, win.frame:GetHeight() * windowScale))
        PaintSilhouette(marker, c.bgColor, c.bgAlpha / 100)
    end
    local timerShown = c.combatTime and c.timer and c.timerAnchor == 1
    timer:SetShown(timerShown)
    if timerShown then
        local box = win.sampleTimer
        PositionMarker(timer, screen, "CENTER", (width / 2 + c.timerX) * scale, (height / 2 + c.timerY) * scale, scale,
            math.max(24, (box and box:GetWidth() or 122) * scale), math.max(12, (box and box:GetHeight() or 22) * scale))
        PaintSilhouette(timer, c.timerBackground, c.timerBackgroundAlpha / 100)
    end
    return height * fit
end

-- The Screen view: the placed window and the free timer as silhouettes on a screen map. The
-- shared preview toolbar's "Window | Screen" switch (DamageMeterPreviewNav.lua) switches it.
local function PlacementControls(preview)
    local screen = P.T.Panel(preview.viewport, nil, P.T.colors.panel2, P.T.colors.borderSoft)
    screen:SetPoint("TOP", preview.viewport, "TOP")
    screen:Hide()
    preview.screen = screen
    screen.window = Silhouette(preview, screen, "Window", "screenWindow", "window", "windows", "w1Width")
    screen.window.metaId = "screenWindow"
    screen.timer = Silhouette(preview, screen, "Floating timer", "screenTimer", "floatingTimer", "timer", "timerSize")
    screen.timer.settingsKey, screen.timer.metaId = "combatTime", "screenTimer"
    preview.showScreen = function(enabled, handle)
        enabled = enabled == true
        if preview.screenMode ~= enabled then
            E.Select(preview, nil)
            preview.screenMode = enabled
            if preview.onScreenMode then preview.onScreenMode(enabled) end
            if preview.viewZoom then preview.viewZoom.Reset() else preview.paint() end
        end
        if handle and handle:IsVisible() then E.Select(preview, handle) end
    end
end

-- The stage shows the window at its own scale (its Window scale), so the
-- preview grows and shrinks with it, down to what the viewport holds.
local function Fit(preview, win)
    local native = UIParent:GetEffectiveScale() / preview.ui.header:GetEffectiveScale()
    local zoom = win.previewZoom or 1
    local w, h = win.previewWidth or win.frame:GetWidth(), win.previewHeight or win.frame:GetHeight()
    if not win.previewHeight and P.Get("damageMeter", "headerOutside") then h = h + P.Get("damageMeter", "headerHeight") end
    local fit = math.min(preview.availableWidth / (w * native * zoom), 250 / (h * native * zoom))
    fit = preview.viewZoom and preview.viewZoom:Scale(fit) or math.min(1, fit)
    local scale, height = native * fit * zoom, h * native * fit * zoom
    if preview.scale ~= scale or preview.height ~= height or preview.width ~= w then
        preview.scale, preview.height, preview.width = scale, height, w
        preview.stage:SetScale(scale)
        preview.stage:SetSize(w, h)
    end
    K.Anchor(preview.viewZoom, preview.stage, "CENTER", preview.viewport, "CENTER", 0, 0, scale)
    preview.zoom = fit * zoom
end

-- Under the viewport: the selection bar, the exact size and layer fields of the selection
-- (DamageMeterPreviewProperties.lua), then the footer.
local function Stack(preview)
    local below = (preview.selectionHeight or 0)
    local fields = preview.properties
    if fields then
        fields:ClearAllPoints()
        fields:SetPoint("TOPLEFT", preview.viewport, "BOTTOMLEFT", 0, -8 - below)
        below = below + (preview.propertiesHeight or 0)
    end
    preview.footer:ClearAllPoints()
    preview.footer:SetPoint("TOPLEFT", preview.viewport, "BOTTOMLEFT", 0, -8 - below)
end

local function ClearFooter(preview)
    if preview.footerText ~= "" then
        preview.footerText = ""
        preview.footer:SetText("")
    end
end

local function Paint(preview)
    local ui = preview.ui
    if not K.Runtime("MSUF_Suite_DamageMeter", "DamageMeterDrawMenuPreview") then
        preview.footerText = "unavailable"
        P.SetTranslatedText(preview.footer, Tr("Preview is available outside combat."))
        return
    end
    preview.painting = preview.painting + 1
    if preview.layout then preview.layout(preview) end
    local draft = P.PreviewChoice("damageMeter", preview.viewport, Paint, preview)
    local win = P.S.DamageMeterDrawMenuPreview(preview.stage, preview.selected(), preview.sample == "details", preview.sample,
        draft and draft.config, draft and draft.key)
    preview.win = win
    if not preview.targets then preview.targets = Hits(ui, win) end
    ExtraTargets(preview, win)
    Fit(preview, win)
    E.PlaceButtonGroup(preview, win)
    Layers.Paint(preview, win)
    local screenMode = preview.screenMode == true
    preview.stage:SetShown(not screenMode)
    preview.screen:SetShown(screenMode)
    local height = screenMode and PaintScreen(preview, win) or preview.height
    E.Refresh(preview)
    ClearFooter(preview)
    Stack(preview)
    preview.painting = preview.painting - 1
    if preview.afterPaint then preview.afterPaint(preview, height) end
end

-- The meter sample in `holder` (the editor's preview column). pui: { ctx, header = holder,
-- Focus(section) }; K.Watch gives it refreshPreview. Returns the preview.
function P.BuildMeterMenuPreview(pui, selected)
    local width = math.max(200, math.floor(pui.header:GetWidth() or 0))
    local center = CreateFrame("Frame", nil, pui.header)
    center:SetPoint("TOPLEFT", pui.header, "TOPLEFT", 0, 0)
    center:SetSize(width, 1)
    local viewport = CreateFrame("Frame", nil, pui.header)
    viewport:SetPoint("TOPLEFT", center, "TOPLEFT", 0, -30)
    viewport:SetSize(width, 250)
    local stage = CreateFrame("Frame", nil, viewport)
    stage:SetClipsChildren(true)
    stage:SetPoint("CENTER", viewport, "CENTER")
    stage:SetSize(width, 100)
    local footer = K.Text(pui.header, "", 0, -290, width)
    local preview = { stage = stage, viewport = viewport, footer = footer, center = center,
        ui = pui, selected = selected, availableWidth = width, layerButtons = {}, painting = 0 }
    pui.meterPreview = preview
    preview.paint = function() if viewport:IsVisible() then Paint(preview) end end
    Layers.Build(preview)
    E.Build(preview)
    PlacementControls(preview)
    K.Watch(pui, function() Paint(preview) end)
    return preview
end
