local _, P = ...
local K, Tr, Interaction = P.PreviewCanvas, P.Tr, P.PreviewInteraction
-- The Skinning preview: one sample window drawn with the real skin surfaces,
-- or, for the selected part, the Micro Bar, the Battle.net toast or the
-- Blizzard damage meter alone (preview.stage; the editor sets it with
-- preview.SetStage(stage, title): the window's title names the window the
-- part is about). It shows what is on and nothing else (pattern v2 true
-- preview): no setting captions, name tags, layer rail or corner samples; the
-- minimize and maximize cells only on the Blizzard windows tab (preview.scope)
-- while Blizzard window controls are on; the three window action cells only on
-- the Style tab; no window while Skinning is off. The toolbar above the stage
-- (Sample menu) and the exact fields under it are SkinningPreviewGrips.lua's.
-- SkinningPreviewGrips resolves stacked targets and owns glyph drags.
local STAGE_PAD, STAGE_MAX = 8, 580
local DEFAULT_TITLE = "Character and equipment"
local OFF_NOTES = { window = "Skinning is off", micro = "The Micro Bar skin is off", lossOfControl = "Disabled",
    toast = "The Battle.net toast is off", meter = "The Blizzard damage meter skin is off",
    questList = "The world map skin is off", spells = "Spells to Learn is off", addonLook = "This addon skin is off" }

local function Jump(ctx, section, key)
    if not section then return end
    local sectionId = "suite_skin_" .. section
    local bridge = P.Suite.HostBridge
    if key and bridge.OpenExactMenuSetting(P.M, "suite_skin", sectionId, "msufsuite.skin." .. key) then return end
    local ui = ctx.suiteWorkspace
    if ui then ui:Focus(sectionId) end
end

-- The selected handle keeps the shared selection outline; nothing is saved.
-- frame: the clicked element of a handle with several frames (a button cell).
local function Select(preview, id, frame)
    frame = frame or id and preview.handles[id]
    local previous = preview.selectedFrame
    if previous and previous ~= frame then Interaction.Outline(previous, false) end
    preview.selected, preview.selectedFrame = id, frame
    if frame then Interaction.Outline(frame, true) end
end

-- A clickable element: left click selects it and opens its settings; the
-- optional action (a sample state) runs on the other button.
local function Handle(preview, frame, id, section, key, action, actionOnLeft)
    preview.handles[id] = preview.handles[id] or frame
    frame.skinHandle = id
    preview.pickTargets[#preview.pickTargets + 1] = frame
    local function Open(mouseButton)
        Select(preview, id, frame)
        if preview.OnSelect(id, key, frame, mouseButton) then return end
        return Jump(preview.ctx, section, key)
    end
    preview.links[frame] = Open
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnClick", function(_, mouseButton)
        local rightClick = mouseButton == "RightButton"
        if action and rightClick ~= (actionOnLeft == true) then return action() end
        if rightClick and preview.OnContext(id, frame) then return end
        if mouseButton == "LeftButton" then return P.SkinningPreviewGrips.Pick(preview, frame) end
        return Open(mouseButton)
    end)
    if preview.viewZoom then preview.viewZoom.input:Button(frame) end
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

local function Box(preview, skin, parent, x, y, w, h, role, menu)
    local frame = K.Button(parent, x, y, w, h)
    local button = role == "buttonPrimary" or role == "button"
    -- The sample window is replayed explicitly (preview.ReplayWindow / ReplayMenu).
    local spec = { role = role, ownedArt = true, motion = role ~= "shell", useControlShape = button }
    if menu then spec.appearanceToken, spec.radius, spec.resolveFill, spec.solidScope = "dropdown", 6, skin.DropdownFill, "popups" end
    local attach = button and skin.Surface.SkinOwnedButton or skin.Surface.Attach
    local state = attach(frame, spec, false)
    VisibleRefresh(preview, frame, state)
    return frame
end
-- Sample content (a character window), never the name of a setting.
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

-- Where the skin draws a window action glyph in its cell (WindowActionSkin.lua
-- GlyphLayout: the size fits the cell, the offset stays inside it): the glyph
-- frame the editor's grips and drag use follows it.
local function PlaceGlyph(skin, record)
    local glyph, cell = record.glyph, record.cell
    if record.moving then return end
    local settings = skin.WindowActionSkin.ResolveSettings(record.kind)
    local width, height = cell:GetWidth(), cell:GetHeight()
    local size = tonumber(record.kind == "close" and settings.closeGlyphSize or settings.glyphSize) or 12
    size = math.min(math.floor(size + 0.5), math.min(width, height) / 1.04)
    local roomX, roomY = (width - size * 1.04) / 2, (height - size * 1.04) / 2
    local x = math.max(-roomX, math.min(math.floor((tonumber(settings.glyphOffsetX) or 0) + 0.5), roomX))
    local y = math.max(-roomY, math.min(math.floor((tonumber(settings.glyphOffsetY) or 0) + 0.5), roomY))
    glyph:SetSize(math.max(1, size), math.max(1, size))
    glyph:ClearAllPoints()
    glyph:SetPoint("CENTER", cell, "CENTER", x, y)
end

-- A window button cell as the game paints it: WoW Forever's caption art, on
-- Retail the native button's glyph (PaintCaption's nativeLook). Native art
-- shows while the skin keeps Blizzard's style.
local ACTION_IDS = { minimize = "actionMinimize", maximize = "actionMaximize", close = "actionClose" }
local function SampleAction(preview, skin, parent, x, kind)
    local cell = K.Button(parent, x, 0, 24, 24)
    local hide = preview.forever and kind == "minimize" and "UIPanelHideButtonNoScripts"
    local template = kind == "close" and "UIPanelCloseButtonNoScripts" or hide
    local native = CreateFrame("Button", nil, cell, template or nil)
    native:SetAllPoints(cell)
    native:SetFrameLevel(cell:GetFrameLevel() + 1)
    native:EnableMouse(false)
    native:Hide()
    if not template then
        native:SetNormalTexture(kind == "minimize" and "Interface\\Buttons\\UI-Panel-SmallerButton-Up"
            or "Interface\\Buttons\\UI-Panel-BiggerButton-Up")
    end
    local glyph = CreateFrame("Button", nil, cell)
    glyph:SetFrameLevel(cell:GetFrameLevel() + 3)
    local record = { cell = cell, kind = kind, glyph = glyph, id = ACTION_IDS[kind] }
    local nativeLook = preview.forever and false or "caption"
    local function Paint()
        local state = record.down and "pushed" or record.hover and "highlight" or "normal"
        local custom = skin.WindowActionSkin.PaintCaption(cell, record.kind, state, nativeLook)
        native:SetShown(not custom)
        glyph:SetShown(custom == true)
        PlaceGlyph(skin, record)
    end
    local close = kind == "close"
    Handle(preview, cell, record.id, "icons", close and "icons.windowActions.closeStyle" or "icons.windowActions.glyphMode")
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
    Handle(preview, button, "item", "icons", "theme.iconBorderStyle")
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

local function PreviewFont(skin, selection)
    local config, typography = skin.DB.typography, skin.Typography
    if config and config.enabled and typography then
        return typography.GetSelectionPath(selection or typography.GetSelection())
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
    list:SetPoint("TOPLEFT", 4, -6)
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
            row:EnableMouse(true)
            row:SetScript("OnMouseUp", function(_, button)
                if button == "RightButton" and preview.OnContext("nav", parent) then return end
                if button == "LeftButton" then P.SkinningPreviewGrips.Pick(preview, parent) end
            end)
        end
        P.SetTranslatedText(row.skinPreviewLabel, Tr(item.label))
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(list, bar, view)
    -- The scroll bar's own buttons take the click: it still selects the list.
    local track = type(bar.Track) == "table" and bar.Track or nil
    for _, child in pairs({ bar, bar.Back or false, bar.Forward or false, track or false, track and track.Thumb or false }) do
        if type(child) == "table" and child.HookScript then
            child:HookScript("OnMouseUp", function() P.SkinningPreviewGrips.Pick(preview, parent) end)
        end
    end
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

-- What the game draws: the Skinning master switch with Blizzard or Suite
-- windows, and (MSUF_Suite_Skin/Rendering/WindowControls.lua Enabled) the
-- minimize and maximize cells of Blizzard window controls.
local function SkinShown(skin)
    local db = skin.DB
    return db.enabled ~= false and (db.blizzardWindowsEnabled ~= false or P.Suite.Skin.enabled ~= false)
end

local function WindowControlsShown(skin)
    local db = skin.DB
    local controls, skins = db.windowControls, db.skins
    return db.enabled ~= false and db.blizzardWindowsEnabled ~= false and controls ~= nil and controls.enabled ~= false
        and skins ~= nil and skins.blizzardWindows ~= false
end

-- The stage on screen: the sample window, or one sample alone (its own switch decides).
local function ApplyPresence(preview, skin)
    local window = preview.stage == "window"
    local shown
    if window then shown = SkinShown(skin) else shown = preview.samples.Shown(preview, skin) end
    preview.shell:SetShown(window and shown and not preview.closed)
    preview.offNote:SetShown(not shown)
    local styleBar = preview.actionBar ~= nil and preview.scope == "style"
    local controls = window and preview.scope ~= "style" and WindowControlsShown(skin)
    preview.handles.minimize:SetShown(controls)
    preview.handles.maximize:SetShown(controls)
    preview.handles.close:SetShown(window and shown and not styleBar)
    if preview.actionBar then preview.actionBar:SetShown(window and shown and styleBar) end
end

local function RefreshInteraction(preview, skin)
    if not preview.menu then return end
    if preview.demo == "dropdown" and not preview.menuOpen then preview.demo = nil end
    local theme = skin.DB.theme
    local showMenu = preview.menuOpen == true and preview.panel:IsShown()
    preview.menu:SetShown(showMenu)
    preview.dropdownVeil:SetShown(showMenu and theme.dropdownDimming ~= false)
    preview.focusVeil:SetShown(not preview.focused and theme.windowFocusDimming ~= false)
    if preview.captions then
        for _, record in ipairs(preview.captions) do record.paint() end
    end
    if preview.toolbar then preview.toolbar:Refresh() end
end

local function Element(preview, skin, parent, role, id, section, key, action, actionOnLeft)
    local frame = Box(preview, skin, parent, 0, 0, 1, 1, role, id == "menu")
    Handle(preview, frame, id, section, key, action, actionOnLeft)
    return frame
end

local MENU_ROWS = { "Statistics", "Currency", "Skills" }
local function BuildDropdown(preview, skin)
    local shell, panel = preview.shell, preview.panel
    local level = panel:GetFrameLevel() + 5
    preview.dropdownVeil = FillVeil(shell, level + 1)
    preview.focusVeil = FillVeil(panel, level)
    preview.menu = Element(preview, skin, shell, "popup", "menu", "shape", "theme.dropdownStyle", function()
        preview.menuOpen = false
        RefreshInteraction(preview, skin)
    end)
    preview.menu:SetFrameLevel(level + 3)
    for index, text in ipairs(MENU_ROWS) do
        Label(preview, preview.menu, text, 10, -6 - (index - 1) * 17, 8, index == 1 and "accent" or nil)
    end
end

-- A field with a checked box, an expand icon and a dropdown arrow: what Checkboxes, arrows and fields colors.
local CONTROL_ICONS = { { "Interface\\Buttons\\UI-CheckBox-Check", 14, 6, "checkmark" },
    { "Interface\\Buttons\\UI-PlusButton-Up", 12, -24, "blizzardExpand" },
    { "Interface\\Buttons\\Arrow-Down-Up", 12, -6, "blizzardArrow" } }
local function BuildControls(preview, skin, panel)
    local field = Element(preview, skin, panel, "input", "controlsSample", "shape", "color.input")
    preview.controlIcons = {}
    for index, icon in ipairs(CONTROL_ICONS) do
        local texture = field:CreateTexture(nil, "OVERLAY")
        texture:SetSize(icon[2], icon[2])
        texture:SetPoint(icon[3] > 0 and "LEFT" or "RIGHT", field, icon[3] > 0 and "LEFT" or "RIGHT", icon[3], 0)
        texture:SetTexture(icon[1])
        preview.controlIcons[index] = { texture = texture, token = icon[4] }
    end
    Label(preview, field, "Search", 26, -5, 44)
    preview.controls = field
end

local function PaintControls(preview, skin)
    for _, icon in ipairs(preview.controlIcons) do icon.texture:SetVertexColor(skin.Theme.GetColor(icon.token)) end
end

local function Contents(preview, skin)
    local shell = preview.shell
    local panel = Element(preview, skin, shell, "panel", "panel", "material", "theme.materialDepth")
    preview.panel = panel
    local nav = Element(preview, skin, panel, "card", "nav", "shape", "theme.smoothScrolling")
    if preview.forever and skin.ScrollMotion then BuildScroll(preview, skin, nav)
    else
        for index = 1, 3 do Label(preview, nav, SCROLL_ROWS[index], 8, -8 - (index - 1) * 22, 8, index == 1 and "accent" or nil) end
    end
    local search = Element(preview, skin, panel, "button", "search", "shape", "theme.dropdownDimming", function()
        preview.menuOpen = not preview.menuOpen
        RefreshInteraction(preview, skin)
        if preview.menuOpen and skin.ContentMotion then skin.ContentMotion.Play(preview.menu, preview, {}) end
    end)
    Label(preview, search, MENU_ROWS[1], 8, -5, 8)
    local card = Element(preview, skin, panel, "card", "card", "shape", "theme.readableValues")
    Label(preview, card, "Equipment", 8, -6, 42, "title")
    SampleValue(preview, card)
    SampleIcon(preview, skin, card)
    local font = Element(preview, skin, panel, "button", "fontSample", "fonts", "font.face")
    Label(preview, font, "Skills", 8, -5, 8)
    local hover = Element(preview, skin, panel, "buttonPrimary", "hoverSample", "shape", "theme.hoverStyle")
    Label(preview, hover, "Reputation", 8, -5, 8, "accent")
    preview.nav, preview.search, preview.card, preview.fontSample, preview.hoverSample = nav, search, card, font, hover
    BuildControls(preview, skin, panel)
    BuildDropdown(preview, skin)
end
local function Refresh(preview, skin)
    if not preview.section:IsVisible() or P.Combat() then return end
    ApplyPresence(preview, skin)
    RefreshInteraction(preview, skin)
    for _, frame in ipairs(preview.surfaces) do skin.Surface.Refresh(frame) end
    for _, cell in ipairs(preview.titleButtons) do P.S.WindowCaption.Paint(cell) end
    if preview.item and skin.IconSkin then skin.IconSkin.Repaint(preview.item) end
    PaintControls(preview, skin)
    preview.samples.Paint(preview, skin)
    if preview.grip then P.S.WindowGrip.PaintSample(preview.grip) end
    local font = PreviewFont(skin, preview.sampleFont)
    for _, row in ipairs(preview.labels) do
        if row.addonFont and preview.nativeAddonFont then PaintLabel(row, skin, nil) else PaintLabel(row, skin, font) end
    end
end
-- The sample's state: minimized collapses it to its title bar, maximized
-- widens it (the grip hides then).
local function ApplyState(preview)
    if preview.shellHeight then preview.shell:SetHeight(preview.minimized and 35 or preview.shellHeight) end
    preview.panel:SetShown(not preview.minimized and not preview.showMerchant)
    -- The merchant has a fixed size: its grip would resize the next tab's sample.
    if preview.grip then preview.grip:SetShown(not preview.minimized and not preview.wide and not preview.showMerchant) end
end

-- A change ends what the last dimming switch showed (preview.demo), and the picked sample when its state is gone.
local function RevealSample(preview, part)
    if part == "controls" or part == "item" or preview.demo == "dropdown" then preview.menuOpen = false end
    preview.focused, preview.demo = preview.focused or preview.demo == "inactive", nil
    preview.closed, preview.minimized = false, false
    if preview.sample == "minimized" or preview.sample == "dropdown" and not preview.menuOpen then preview.sample = "active" preview.Layout() end
    ApplyState(preview)
end

local ITEM_BORDER_SETTINGS = {
    iconBorder = true, iconBorderStyle = true, iconBorderThickness = true,
    iconBorderPadding = true, iconBorderOpacity = true,
}

-- Sample states for the editor shell's Sample menu (old footer and right-click demos).
local SAMPLES = {
    { id = "active", label = "Active window" }, { id = "inactive", label = "Inactive window" },
    { id = "dropdown", label = "Open dropdown" }, { id = "minimized", label = "Minimized" },
    { id = "maximized", label = "Maximized" },
}

-- The sample window in state `id`; a replay shows "active" without changing the picked sample.
local function Restate(preview, id)
    preview.closed, preview.minimized, preview.wide = false, id == "minimized", id == "maximized"
    preview.menuOpen, preview.focused = id == "dropdown", id ~= "inactive"
    preview.demo, preview.testGripWidth, preview.testGripHeight = nil, nil, nil
    ApplyState(preview)
    preview.Layout()
    preview.Paint()
end

local function AddReplays(preview, skin)
    local function Replay(window)
        if not preview.section:IsVisible() or P.Combat() then return end
        Restate(preview, "active")
        if skin.ContentMotion then
            skin.ContentMotion.StopOwner(preview, preview.shell)
            skin.ContentMotion.Play(preview.shell, preview, {}, window)
        end
    end
    preview.ReplayMenu = function() Replay(false) end
    preview.ReplayWindow = function() Replay(true) end
    preview.Samples = SAMPLES
    preview.SetSample = function(id)
        if not preview.section:IsVisible() or P.Combat() then return end
        preview.sample = id
        Restate(preview, id)
        if id == "dropdown" and skin.ContentMotion then skin.ContentMotion.Play(preview.menu, preview, {}) end
    end
end

local function AddTitleButtons(preview, skin)
    local caption = P.S.WindowCaption
    local function TitleButton(x, kind, section, key, action)
        local cell = K.Button(preview.shell, 0, 0, 24, 24)
        cell:ClearAllPoints()
        cell:SetPoint("TOPRIGHT", preview.shell, "TOPRIGHT", x, -6)
        Handle(preview, cell, kind, section, key, action)
        caption.Dress(cell, kind, function() return skin.Theme.GetColor("text") end)
        preview.titleButtons[#preview.titleButtons + 1] = cell
        return cell
    end
    TitleButton(-64, "minimize", "window_controls", "windowControls.enabled", function()
        preview.minimized, preview.menuOpen = not preview.minimized, false
        ApplyState(preview)
        RefreshInteraction(preview, skin)
    end)
    preview.maximize = TitleButton(-38, "maximize", "window_controls", "windowControls.enabled", function()
        preview.wide, preview.testGripWidth, preview.testGripHeight = not preview.wide, nil, nil
        ApplyState(preview)
        preview.Layout()
    end)
    TitleButton(-10, "close", "icons", "icons.windowActions.closeStyle", function()
        preview.menuOpen, preview.closed = false, true
        RefreshInteraction(preview, skin)
        preview.shell:Hide()
    end)
end

-- The skin paints Blizzard's own window buttons (WindowActionSkin): on Style,
-- three cells sit right in the sample window's title bar on both clients.
local function AddActionSamples(preview, skin)
    local bar = CreateFrame("Frame", nil, preview.shell)
    bar:SetSize(82, 24)
    bar:SetPoint("TOPRIGHT", preview.shell, "TOPRIGHT", -8, -6)
    bar:SetFrameLevel(preview.shell:GetFrameLevel() + 3)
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
    local baseHeight = width < 270 and 256 or 206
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

-- Dragging the grip resizes the sample (preview only); a click selects it.
local function BindGripGesture(preview, grip)
    local function WhilePressed()
        if IsMouseButtonDown("LeftButton") and not P.Combat() then TestGripDrag(preview)
        else StopGripDrag(preview, grip) end
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or P.Combat() then return end
        local scale = preview.canvas:GetEffectiveScale()
        if scale <= 0 then return end
        local x, y = GetCursorPosition()
        preview.gripDrag = { x = x, y = y, width = preview.shell:GetWidth(),
            height = preview.shell:GetHeight(), scale = scale }
        grip:SetScript("OnUpdate", WhilePressed)
    end)
    grip:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            if not P.Combat() and grip:IsMouseOver() then preview.OnContext("grip", grip) end
            return
        end
        local drag = preview.gripDrag
        if button ~= "LeftButton" or not drag then return end
        TestGripDrag(preview)
        StopGripDrag(preview, grip)
        if drag.moved or P.Combat() or not grip:IsMouseOver() then return end
        P.SkinningPreviewGrips.Pick(preview, grip)
    end)
    grip:SetScript("OnHide", function() StopGripDrag(preview, grip) end)
end

local function AddGrip(preview, skin)
    local renderer, chrome = P.S.WindowGrip, skin.WindowControlChrome
    if not chrome or not chrome.SetGripStyle then return end
    local grip = K.Button(preview.shell, 0, 0, 20, 20)
    grip:ClearAllPoints()
    grip:SetPoint("BOTTOMRIGHT", preview.shell, "BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(preview.panel:GetFrameLevel() + 6)
    preview.handles.grip, grip.skinHandle = grip, "grip"
    preview.pickTargets[#preview.pickTargets + 1] = grip
    preview.links[grip] = function()
        Select(preview, "grip")
        if preview.OnSelect("grip", "windowControls.gripStyle") then return end
        return Jump(preview.ctx, "icons", "windowControls.gripStyle")
    end
    BindGripGesture(preview, grip)
    renderer.Sample(grip)
    preview.grip = grip
end

local function LayoutWindow(preview, width)
    local shell, panel = preview.shell, preview.panel
    local shellWidth, height = SampleSize(width, preview.wide and width or preview.testGripWidth, preview.testGripHeight)
    local stacked = shellWidth < 270
    local left = stacked and shellWidth - 36 or math.floor(math.min(164, (shellWidth - 20) * .34))
    local x, y = stacked and 8 or left + 16, stacked and -62 or -8
    local room = shellWidth - x - 28
    preview.shellHeight, preview.shellWidth = height, shellWidth
    Place(shell, preview.canvas, 0, 0, shellWidth, preview.minimized and 35 or height)
    Stretch(panel, shell, 10, -36, 10, height - 46)
    Place(preview.nav, panel, 8, -8, left, stacked and 48 or 120)
    Place(preview.search, panel, x, y, room, 24)
    Place(preview.card, panel, x, y - 30, room, 45)
    local half = math.floor((room - 6) / 2)
    Place(preview.fontSample, panel, x, y - 83, half, 28)
    Place(preview.hoverSample, panel, x + half + 6, y - 83, room - half - 6, 28)
    Place(preview.controls, panel, x, y - 117, room, 24)
    Place(preview.menu, shell, x + 10, y - 63, room, 62)
    if preview.maximize then P.S.WindowCaption.SetKind(preview.maximize, preview.wide and "restore" or "maximize") end
end

local function Layout(preview, fallbackWidth)
    local section = preview.section
    if not section:IsShown() then return end
    local actual = section:GetWidth()
    local room = (actual and actual > 100 and actual or fallbackWidth) - 32
    local width = math.min(1000, math.max(120, room))
    local naturalWidth, microHeight = preview.samples.NaturalWidth(preview)
    local fit = math.min(1.5, width / (naturalWidth or STAGE_MAX))
    local scale = preview.viewZoom and preview.viewZoom:Scale(fit) or 1
    local stageWidth = math.max(120, math.min(STAGE_MAX, width / scale))
    local merchant = preview.looksActive and preview.stage == "window" and preview.sample == "active" and stageWidth >= 480
    if merchant and (not section:IsVisible() or P.Combat()) then return end
    local merchantChanged = merchant ~= preview.showMerchant
    preview.lastWidth, preview.showMerchant, preview.inLayout = actual, merchant, true
    if preview.toolbar then
        if merchantChanged or preview.lastZoom ~= scale then
            preview.lastZoom = scale
            preview.toolbar:Refresh()
        end
        local span = math.floor(math.min(width, room) + 16)
        if not merchantChanged or preview.toolbar.rowWidth ~= span then preview.toolbar:Layout(span) end
    end
    preview.inLayout = nil
    local top, left = preview.stageTop, 16
    if preview.looksHint then preview.looksHint:SetShown(merchant or false) end
    if merchant then
        preview.columnHeight = preview.column:GetHeight() or 0
        top = math.max(top + math.max(22, math.ceil(preview.looksHint:GetStringHeight() or 0)), (preview.columnHeight - 460 * scale) / 2)
        left = math.max(16, (room + 32 - stageWidth * scale) / 2)
    end
    preview.canvas:SetScale(scale)
    K.Anchor(preview.viewZoom, preview.canvas, "TOPLEFT", section, "TOPLEFT", left / scale, -top / scale, scale)
    preview.canvas:SetSize(stageWidth, 1)
    if preview.laidOutWidth and preview.laidOutWidth ~= stageWidth then
        preview.testGripWidth, preview.testGripHeight = nil, nil
        if preview.gripDrag then StopGripDrag(preview, preview.grip) end
    end
    local testWidth, testHeight = preview.testGripWidth, preview.testGripHeight
    if merchantChanged then
        if preview.looksHint then P.SkinningLooks.MerchantState(preview, merchant) end
        ApplyState(preview)
        preview.title:ClearAllPoints()
        preview.title:SetPoint("TOPLEFT", preview.shell, "TOPLEFT", merchant and 92 or 8, -10)
        preview.title:SetPoint("TOPRIGHT", preview.shell, "TOPRIGHT", -92, -10)
        preview.title:SetJustifyH(merchant and "CENTER" or "LEFT")
        P.SetTranslatedText(preview.title, Tr(merchant and "Merchant" or preview.subject))
    end
    if merchantChanged or preview.laidOutWidth ~= stageWidth or preview.laidOutWide ~= preview.wide or preview.laidOutTop ~= top
        or preview.laidOutTestWidth ~= testWidth or preview.laidOutTestHeight ~= testHeight then
        preview.laidOutWidth, preview.laidOutWide, preview.laidOutTop = stageWidth, preview.wide, top
        preview.laidOutTestWidth, preview.laidOutTestHeight = testWidth, testHeight
        if merchant then P.SkinningLooks.LayoutMerchant(preview, stageWidth) else LayoutWindow(preview, stageWidth) end
    end
    local bottom = top + scale * preview.samples.Layout(preview, 0, stageWidth, microHeight)
    if preview.stage == "window" then
        bottom = top + (preview.shellHeight + (merchant and 46 or 0)) * scale
    end
    preview.offNote:ClearAllPoints()
    preview.offNote:SetPoint("TOPLEFT", section, "TOPLEFT", 16, -top)
    if preview.colorSample then bottom = P.SkinColorFocus.Position(preview, bottom) end
    if preview.PlaceFields then bottom = bottom + preview.PlaceFields(bottom) end
    local height, ui = bottom + 8, preview.ctx.suiteWorkspace
    -- The editor's preview column (SkinningEditor.lua) scrolls a sample taller than itself.
    if preview.onHeight then preview.onHeight(height)
    elseif ui then P.MenuWorkspace.FitHeader(ui, height)
    elseif preview.header:GetHeight() ~= height then
        P.HM.SetFixedPreviewHeight(preview.header, height)
        preview.header:SetHeight(height)
    end
end
-- What a change shows: the window comes back, and the state its part needs.
local function OnThemeChanged(owner, skin, domain, key)
    if domain == "windowAction" then
        RevealSample(owner)
    elseif key == "hoverStyle" or key == "hoverIntensity" or key == "hover" then
        RevealSample(owner, "controls")
        owner.hoverLocked = true
        owner.hoverSample:LockHighlight()
    elseif ITEM_BORDER_SETTINGS[key] then
        RevealSample(owner, "item")
    elseif domain == "appearance" or domain == "geometry" or domain == "theme" or domain == "color"
        or domain == "typography" or domain == "profile" then
        RevealSample(owner, key == "controlShape" and "controls" or "content")
        if key == "popup" or key == "dropdown" or skin.DropdownOptions[key] then owner.menuOpen, owner.demo = true, "dropdown" end
        owner.hoverLocked = nil
        owner.hoverSample:UnlockHighlight()
    elseif domain == "motion" and key == "windowAnimations" then
        skin.Registry.QueueJob(owner.ReplayWindow)
    elseif domain == "motion" or domain == "readability" then -- readability sends only readableValues
        RevealSample(owner)
        if key == "dropdownDimming" and not owner.menuOpen then owner.menuOpen, owner.demo = true, "dropdown"
        elseif key == "windowFocusDimming" and owner.focused then owner.focused, owner.demo = false, "inactive"
        elseif (key == "menuAnimations" or key == "reduceMotion") and skin.ContentMotion then
            skin.ContentMotion.StopOwner(owner, owner.shell)
            skin.ContentMotion.Play(owner.shell, owner, {})
        end
    end
end
local function TrackPreview(preview, skin)
    local section, ctx = preview.section, preview.ctx
    local function Paint() Refresh(preview, skin) end
    preview.Paint = Paint
    local function OnChanged(owner, domain, key)
        if not section:IsVisible() or P.Combat() then return end
        if domain == "appearance" and skin.DropdownOptions[key] and owner.menu:IsVisible() then return end
        OnThemeChanged(owner, skin, domain, key)
        Paint()
        -- Repaint action surfaces after listeners have invalidated cached geometry.
        if domain == "profile" or domain == "geometry" or domain == "theme" and key ~= "gradient" then
            skin.Registry.QueueJob(Paint)
        end
    end
    local function OnShow()
        skin.Registry.AddListener(preview, OnChanged)
        preview.Layout()
        Paint()
    end
    P.M.TrackRefresh(ctx, Paint)
    section:HookScript("OnShow", OnShow)
    section:HookScript("OnHide", function() skin.Registry.RemoveListener(preview) end)
    if section:IsVisible() then OnShow() end
end

-- What the editor tells the preview: the tab (scope), the stage and the sample window's title, and the
-- toolbar's height (the stage starts under it).
local function AddStageApi(preview, skin)
    local function Repaint()
        preview.Layout()
        preview.Paint()
    end
    preview.SetScope = function(scope)
        if preview.scope == scope then return end
        preview.scope = scope
        Repaint()
    end
    preview.SetStage = function(stage, title)
        title = title or DEFAULT_TITLE
        if preview.stage == stage and preview.subject == title then return end
        preview.stage, preview.subject = stage, title
        preview.samples.Build(preview, skin)
        P.SetTranslatedText(preview.title, Tr(title))
        P.SetTranslatedText(preview.offNote, Tr(OFF_NOTES[stage]))
        if preview.onStage then preview.onStage() end
        Repaint()
    end
    -- A checklist row used: the window it names.
    preview.SetSubject = function(title)
        preview.subject = title
        P.SetTranslatedText(preview.title, Tr(title))
    end
    preview.SetToolbarHeight = function(height)
        local top = (height > 0 and height + P.PreviewToolbar.BELOW or 0) + STAGE_PAD
        if preview.stageTop == top then return end
        preview.stageTop = top
        if not preview.inLayout then preview.Layout() end
    end
end

-- The sample in `header` (the editor's preview column, or a page's fixed
-- preview section); width(section) is the width it lays out for.
function P.BuildSkinPreview(ctx, header, skin, width)
    local section = CreateFrame("Frame", nil, header)
    section:SetAllPoints(header)
    local preview = { ctx = ctx, header = header, section = section, labels = {}, surfaces = {}, links = {}, titleButtons = {},
        captions = {}, handles = { stage = section }, focused = true, sample = "active", stage = "window", scope = "style",
        stageTop = STAGE_PAD, subject = DEFAULT_TITLE }
    preview.canvas = CreateFrame("Frame", nil, section)
    preview.forever = skin.Client and skin.Client.isForever
    ctx.skinPreview = preview
    preview.Layout = function() Layout(preview, width(section)) end
    preview.Select = function(id, frame) Select(preview, id, frame) end
    -- A handle of a sample built elsewhere (SkinningPreviewSamples.lua), and a surface for it.
    preview.pickTargets = {}
    preview.AddHandle = function(frame, id) Handle(preview, frame, id) end
    preview.Box = function(parent, x, y, width, height, role) return Box(preview, skin, parent, x, y, width, height, role) end
    preview.Label = function(frame, text, x, y, right, token) return Label(preview, frame, text, x, y, right, token) end
    -- The editor shell replaces it (returns true once it selected the part).
    preview.OnSelect = function() return false end
    preview.OnContext = preview.OnSelect
    -- Empty stage space selects the stage (the whole skin).
    section:EnableMouse(true)
    preview.links[section] = function()
        Select(preview, "stage")
        return preview.OnSelect("stage")
    end
    section:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then preview.OnContext("stage", section)
        elseif button == "LeftButton" then preview.links[section](button) end
    end)
    preview.shell = Element(preview, skin, preview.canvas, "shell", "shell", "shape", "geometry.family")
    preview.title = Label(preview, preview.shell, DEFAULT_TITLE, 8, -10, 92, "title")
    preview.offNote = section:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    preview.offNote:SetPoint("TOPLEFT", section, "TOPLEFT", 16, -STAGE_PAD)
    preview.offNote:SetJustifyH("LEFT")
    P.SetTranslatedText(preview.offNote, Tr("Skinning is off"))
    preview.offNote:Hide()
    Contents(preview, skin)
    AddReplays(preview, skin)
    AddTitleButtons(preview, skin)
    AddGrip(preview, skin)
    if skin.WindowActionSkin and skin.WindowActionSkin.PaintCaption then AddActionSamples(preview, skin) end
    preview.samples = P.SkinningPreviewSamples
    AddStageApi(preview, skin)
    ApplyState(preview)
    section:HookScript("OnSizeChanged", function(_, width)
        if preview.lastWidth == width and (not preview.showMerchant or preview.columnHeight == preview.column:GetHeight()) then return end
        preview.Layout()
    end)
    TrackPreview(preview, skin)
    if skin.WindowMotion then skin.WindowMotion.WatchPreview(preview.shell, preview) end
    return preview
end

-- The sample in a page's fixed preview section (contracts build it this way).
function P.BuildSkinMenuPreview(ctx, b, skin)
    if not P.W.FixedPreviewSection then return end
    local header, toolbar = P.W.FixedPreviewSection(ctx, b, { title = Tr("Skin preview"), height = 62 })
    if not header then return end
    P.BuildSkinPreview(ctx, header, skin, function(section) return P.HM.GetSectionWidth(section) or b.width or 720 end)
    return header, toolbar
end
