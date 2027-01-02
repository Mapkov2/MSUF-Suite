local _, NS = ...
local S = MSUFSuite.Suite
local CharacterHeader = S.CharacterHeader
local Window, ModelControls, TabOverflow, GroupLayout = NS.Window, NS.ModelControls, NS.TabOverflow, NS.GroupLayout
local Stats = NS.Stats
local View = {}
View.__index = View
NS.View = View

local WIDTH, HEIGHT = CharacterHeader.Width, 552
local HEADER, TABS, FOOTER, PAD = CharacterHeader.Height, 39, 28, 12
local CAPTION_WIDTH, CELL = CharacterHeader.CaptionWidth, Window.CaptionCell
local BODY_W, BODY_H = WIDTH - 2 * PAD, HEIGHT - HEADER - TABS - FOOTER - 2 * PAD
local RAIL_W = 202
local DOLL_W = BODY_W - PAD - RAIL_W
local SLOT_W, SLOT_H, SLOT_STEP, INSET, ICON = 215, 38, 42, 8, 30
local WEAPON_Y, GROUP_HEADER, GROUP_GAP = 353, GroupLayout.HeaderHeight, GroupLayout.Gap
local BODY_Y, MODEL_X = HEADER + TABS + PAD, SLOT_W + INSET + 7
local MODEL_W, MODEL_H = DOLL_W - 2 * MODEL_X, WEAPON_Y - 2 * INSET
local WIDE_SLOT_W = (DOLL_W - 2 * INSET - GROUP_GAP) / 2
local BG, PANEL, RAISED = { .078, .098, .118 }, { .110, .137, .165 }, { .145, .176, .208 }
local LINE, SLOT, MODEL = { .224, .263, .294 }, { .137, .169, .196 }, { .125, .157, .184 }
local TEXT, MUTED, GOLD = { .941, .922, .886 }, { .682, .714, .733 }, { .922, .784, .553 }
local GOLD_LINE, GOLD_LOW = { .663, .525, .337 }, { .227, .200, .157 }
local HOVER = { .922, .784, .553, .10 }
local GROUP_EMPTY = {}
local TOKENS = {
    [BG] = "ink", [PANEL] = "surface", [RAISED] = "raised", [LINE] = "borderSoft",
    [SLOT] = "buttonFill", [MODEL] = "input", [TEXT] = "text", [MUTED] = "muted",
    [GOLD] = "accentBright", [GOLD_LINE] = "accent", [GOLD_LOW] = "active", [HOVER] = "hover",
}
local SHELL = { role = "shell", ownedArt = true }
-- STYLE > Shapes: the Character panel's own Square keeps the Skin's window corners off its shell.
local SQUARE_SHELL = { role = "shell", ownedArt = true, shape = "square" }
-- The view over Blizzard's Character window shows the artwork chosen for that window.
local WINDOW_SHELL = { role = "shell", ownedArt = true, artWindow = "CharacterFrame" }
local SQUARE_WINDOW_SHELL = { role = "shell", ownedArt = true, shape = "square", artWindow = "CharacterFrame" }
local PANEL_STYLE = { role = "panel", ownedArt = true, keepGlassFill = false }
local CARD = { role = "card", ownedArt = true, keepGlassFill = false }
local CONTROL = { role = "button", activeRole = "navigationActive", useControlShape = true, ownedArt = true }
local NAVIGATION = { role = "navigation", activeRole = "navigationActive", useControlShape = true, ownedArt = true, motion = true }
local CreateFrame, CreateTexture, CreateFontString = S.CreateFrame, S.CreateTexture, S.CreateFontString
local ceil, max, min = math.ceil, math.max, math.min
local ApplySurface, ClickLabel, Fill, Font,
    Place, Rule, Surface, Text,
    Tint, TrackSurface, Visible, WindowTooltip = NS.BindViewWidgets(CONTROL, HOVER, LINE, PANEL_STYLE, RAISED, TEXT)
local function Header(view)
    local frame = view.frame
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER - 1)
    view.headerFill = Fill(view, header, "BACKGROUND", PANEL)
    view.headerRule = Rule(view, header, "TOP", GOLD_LINE)

    if not view.embedded and (not view.nativeRoot or view.nativeLayout) then
        local drag = CreateFrame("Button", nil, header)
        drag:SetPoint("TOPLEFT")
        drag:SetPoint("BOTTOMRIGHT", -CAPTION_WIDTH, 0)
        drag:RegisterForDrag("LeftButton")
        Window.BindTitleDrag(view, drag)
    end

    view.header = CharacterHeader.Create(header, view.callbacks)
    view.header.frame:SetPoint("TOPLEFT")
    if not view.nativeRoot or view.nativeLayout then
        Window.CreateCaption(view, header, not view.nativeLayout and view.callbacks.close or nil, WindowTooltip, TEXT, PANEL)
    end
end

local function NewTab(view)
    local tab = Window.CreateChild(view, "Button", view.tabBar)
    tab.view = view
    tab.label = Font(view, tab, 12, MUTED, "CENTER")
    tab.label:SetPoint("LEFT", 5, 1)
    tab.label:SetPoint("RIGHT", -5, 1)
    tab.underline = Rule(view, tab, "BOTTOM", GOLD)
    TrackSurface(view, tab, nil, nil, NAVIGATION, Fill(view, tab, "HIGHLIGHT", HOVER, 1))
    tab:SetScript("OnClick", TabOverflow.Click)
    if view.nativeLayout then tab:HookScript("OnEnter", NS.Routing.HoverGearTab) end
    return tab
end

local tabLayout = { height = TABS, pad = PAD, new = NewTab, place = Place, text = Text, visible = Visible }

local function RefreshFonts(view)
    local readable = S.ReadableValues and S.ReadableValues() or false
    local appearance = rawget(NS.Host, "Skin")
    local override = view.skin and appearance and rawget(appearance, "GetOverrideFont")
    local path = override and override() or S.GlobalFontPath()
    if view.fontRevision == S.FontRevision and view.readableValues == readable and view.fontPath == path then return false end
    view.fontRevision, view.fontPath, view.readableValues = S.FontRevision, path, readable
    for font, size in pairs(view.fonts) do S.SetFont(font, view.fontPath, size, "") end
    local extra = readable and 2 or 0
    for font, size in pairs(view.valueFonts) do S.SetFont(font, view.fontPath, size + extra, "") end
    return true
end

local function RefreshPalette(view, skin)
    local palette, changed = view.palette, view.changedTints
    wipe(changed)
    for fallback, token in pairs(TOKENS) do
        local r, g, b, a
        if skin then r, g, b, a = skin:GetColor(token) end
        if fallback == HOVER then a = HOVER[4] end
        local old = palette[fallback]
        if not r then
            if old then palette[fallback], changed[fallback] = nil, true end
        elseif not old or old[1] ~= r or old[2] ~= g or old[3] ~= b or old[4] ~= a then
            palette[fallback], changed[fallback] = { r, g, b, a }, true
        end
    end
    if not next(changed) then return end
    for region, fallback in pairs(view.textureTints) do
        if changed[fallback] then Tint(view, region, fallback) end
    end
    for region, fallback in pairs(view.textTints) do
        if changed[fallback] then Tint(view, region, fallback, true) end
    end
end

function View:RefreshAppearance(skin, headerConfig)
    if skin and not skin:IsEnabled() then skin = nil end
    local Shape, shell = NS.Host.Shape, self.surfaces[self.frame]
    local trial = self.embedded and headerConfig and headerConfig.uiShape
    local explicit = trial and trial ~= 1 or not trial and Shape.IsExplicit("character")
    local square = explicit and Shape.Family("character", trial) == "square"
    local style = self.nativeLayout and (square and SQUARE_WINDOW_SHELL or WINDOW_SHELL) or square and SQUARE_SHELL or SHELL
    -- A changed shell style is themed again below, like a surface the skin has not themed yet.
    if shell.style ~= style then shell.style, shell.themed = style, false end
    Window.RefreshGlass(self, skin)
    RefreshPalette(self, skin)
    Window.PaintCaption(self.window)
    if self.skin ~= skin then
        if self.skin then self.skin:ReleaseAll() end
        self.skin = skin
        -- Authored window: share Basic's opening fade without discovering its children.
        if not self.embedded and skin and skin.RegisterMenu then skin:RegisterMenu(self.frame, true) end
        -- Skin the window shell first so nested panels see its filled glass ancestor.
        ApplySurface(self, self.frame, shell)
        for frame, record in pairs(self.surfaces) do
            if frame ~= self.frame then ApplySurface(self, frame, record) end
        end
    elseif skin then
        if not shell.themed then ApplySurface(self, self.frame, shell) end
        if not skin.IsCurrent or not skin:IsCurrent() then skin:RefreshAll() end
        for frame, record in pairs(self.surfaces) do
            if not record.themed then ApplySurface(self, frame, record) end
        end
    end
    Window.SyncGlass(self, true)
    Window.RefreshRoundedChrome(self, trial)
    Window.RefreshOutline(self, headerConfig)
    local reflow, barHeight = RefreshFonts(self), self.reputationHeight
    if reflow and self.tabs then self:SetTabs(self.tabs, self.tab, true) end
    self:ApplyHeaderSettings(headerConfig)
    if reflow or barHeight ~= self.reputationHeight then GroupLayout.Refresh(self) end
end

local function ActiveTab(view, tab, active)
    if tab.selected == active then return end
    tab.selected = active
    Tint(view, tab.label, active and GOLD or MUTED, true)
    local themed = view.surfaces[tab].themed
    tab.underline:SetShown(active and not themed)
    if themed then view.skin:SetActive(tab, active) end
end

function View:SetTabs(tabs, selected, forceLayout)
    local fontChanged = RefreshFonts(self)
    if self.tabs ~= tabs or fontChanged or forceLayout or TabOverflow.SelectionMovesTab(self, tabs, selected) then
        if self.nativeLayout then NS.Routing.ReleaseGearClick() end
        self.tabs = tabs
        TabOverflow.Layout(self, tabs, selected, tabLayout)
    end
    local moreActive = false
    for i = 1, #tabs do
        local tab = self.tabButtons[i]
        local active = tab.id == selected
        if active and not tab.panelShown then moreActive = true end
        ActiveTab(self, tab, active)
    end
    if self.moreTab then ActiveTab(self, self.moreTab, moreActive) end
    self.tab = selected
end

local function PaintModel(view)
    local model, unit = view.model, view.unit
    if not unit then
        if model.unit then model:ClearModel() end
        model.unit, model.identity, model.ready = nil, nil, nil
        Visible(model, false)
        return
    end
    if model.unit ~= unit or model.identity ~= view.identity or not model.ready then
        if not ModelControls.CanBindUnit(unit) then Visible(model, false) return end
        model.unit, model.identity = unit, view.identity
        Visible(model, true)
        model.ready = model:SetUnit(unit) == true
        if model.ready then ModelControls.Apply(view) else model:ClearModel() end
    end
    Visible(model, model.ready == true)
end

function View:ApplyHeaderSettings(config)
    if config then self.headerConfig = config end
    GroupLayout.SetReputationStyle(self, self.headerConfig, self.palette[GOLD] or GOLD)
    local reserve = self.nativeRoot and not self.nativeLayout and 0 or CAPTION_WIDTH
    self.header:Settings(self.headerConfig, self.skin, self.frame:GetWidth() - 2, reserve, self.previewLayers, self.fontPath)
    self.header:Paint(self.headerData, self:IsMinimized())
end

function View:SetHeader(name, subtitle, average, unit, identity, data)
    local header = data or self.headerData
    if not data then header.class = subtitle end
    header.name, header.itemLevel = name, average
    header.portrait, header.identity = unit, identity
    self.unit, self.identity, self.headerData = unit, identity, header
    self.header:Paint(header, self:IsMinimized())
end

function View:RefreshModel()
    if not self.model or not self.frame:IsShown() or self:IsMinimized()
        or not self.gear.panelShown or not self.modelHost.panelShown then return end
    if self.model.ready and self.model.unit == self.unit and self.model.identity == self.identity then
        if not ModelControls.CanBindUnit(self.unit) then return end
        self.model:RefreshUnit()
        ModelControls.Apply(self)
    else PaintModel(self) end
end

local function GearClick(button, mouse)
    button.view.callbacks.slot(button.slot, button, mouse)
end

local function GearEnter(button)
    button.view.callbacks.enter(button, button.slot)
end

local function GearLeave(button)
    button.view.callbacks.leave(button)
end

local function GearDrag(button)
    button.view.callbacks.drag(button.slot)
end

local function GearDrop(button)
    button.view.callbacks.drop(button.slot)
end

local function NewSlot(view)
    local native = view.nativeLayout ~= nil
    local button, fill = Surface(view, view.plate, SLOT, "Button", CONTROL)
    button.view, button.fill = view, fill
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    if native then button:SetHitRectInsets(5 + ICON, 0, 0, 0) end
    if view.callbacks.drag then button:RegisterForDrag("LeftButton") end
    button:SetScript("OnClick", GearClick)
    button:SetScript("OnEnter", GearEnter)
    button:SetScript("OnLeave", GearLeave)
    button:SetScript("OnDragStart", view.callbacks.drag and GearDrag or nil)
    button:SetScript("OnReceiveDrag", view.callbacks.drop and GearDrop or nil)
    local rim = CreateTexture(button, nil, "ARTWORK")
    rim:SetPoint("LEFT", 5, 0)
    rim:SetSize(ICON, ICON)
    button.rim = rim
    button.icon = S.PrepareIconTexture(CreateTexture(button, nil, "ARTWORK", nil, 1), true)
    button.icon:SetPoint("TOPLEFT", rim, "TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", rim, "BOTTOMRIGHT", -1, 1)
    button.level = Font(view, button, 12, GOLD, "RIGHT", true)
    button.level:SetWidth(34)
    button.label = Font(view, button, 10, MUTED)
    button.label:SetPoint("TOPLEFT", 42, -4)
    button.label:SetPoint("TOPRIGHT", -47, -4)
    button.name = Font(view, button, 12, TEXT)
    GroupLayout.Wrap(button.name)
    button.name:SetMaxLines(2)
    button.name:SetPoint("TOPLEFT", 42, -14)
    button.name:SetPoint("BOTTOMRIGHT", -47, 2)
    button.marker = CreateTexture(button, nil, "OVERLAY")
    button.marker:SetPoint("TOPLEFT", 1, -1)
    button.marker:SetPoint("BOTTOMLEFT", 1, 1)
    button.marker:SetWidth(2)
    Tint(view, button.marker, GOLD)
    return button
end

local function PaintSlot(button, item, selected)
    button.slot = item.slot
    Text(button.label, item.label)
    Text(button.name, item.name or "—")
    Text(button.level, item.level or (item.link and button.view.readableValues and "?" or "—"))
    NS.Gear.PaintSlotSockets(button, item.audit)
    if button.texture ~= item.icon then
        button.texture = item.icon
        button.icon:SetTexture(item.icon)
    end
    if button.quality ~= item.quality or not button.qualitySet then
        button.quality, button.qualitySet = item.quality, true
        local color = item.quality and ITEM_QUALITY_COLORS[item.quality]
        if color then
            button.view.textureTints[button.rim] = nil
            button.view.textTints[button.level] = nil
            button.rim:SetColorTexture(color.r, color.g, color.b)
            button.level:SetTextColor(color.r, color.g, color.b)
        else
            Tint(button.view, button.rim, LINE)
            Tint(button.view, button.level, MUTED, true)
        end
    end
    if button.selected ~= selected then
        button.selected = selected
        local view = button.view
        Tint(view, button.fill, selected and GOLD_LOW or SLOT)
        if view.surfaces[button].themed then view.skin:SetActive(button, selected) end
    end
    Visible(button.marker, item.marked == true)
    Visible(button, true)
end

local function PaintSlots(view, buttons, items, startX, startY, width, stepX, stepY, selected)
    for i = 1, #items do
        local item = items[i]
        local button = buttons[i]
        if not button then
            button = NewSlot(view)
            buttons[i] = button
        end
        if view.gearArtLevel and button.nativeLevel ~= view.gearArtLevel then
            button.nativeLevel = view.gearArtLevel
            button:SetFrameLevel(view.frame:GetFrameLevel() + view.gearArtLevel)
        end
        Place(button, startX + (i - 1) * stepX, startY + (i - 1) * stepY, width, SLOT_H)
        PaintSlot(button, item, item.slot == selected)
    end
    for i = #items + 1, #buttons do Visible(buttons[i], false) end
end

local function GroupClick(button, mouse)
    if button.factionID then return NS.OpenReputationMenu(button) end
    if button.action then button.view.callbacks.group(button.action, button, mouse) end
end

local function NewCard(list)
    local card = Surface(list.view, list.canvas, PANEL, nil, CARD)
    local title = Window.CreateAction(list.view, card, GroupClick)
    title:SetPoint("TOPLEFT", 7, -1)
    title:SetPoint("TOPRIGHT", -7, -1)
    title:SetHeight(GROUP_HEADER - 1)
    title:EnableMouse(false)
    Fill(list.view, title, "HIGHLIGHT", HOVER, 1)
    title.label = Font(list.view, title, 12, GOLD)
    GroupLayout.Wrap(title.label)
    title.label:SetMaxLines(2)
    title.sign = Font(list.view, title, 12, GOLD, "CENTER")
    title.sign:SetPoint("RIGHT", -3, 0)
    card.title, card.rows = title, {}
    return card
end

local function NewValueRow(list, card)
    local row = Window.CreateAction(list.view, card, GroupClick)
    row:EnableMouse(false)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Stats.BindTooltip(row)
    Fill(list.view, row, "HIGHLIGHT", HOVER, 1)
    local size = GroupLayout.ValueSize
    row.left = Font(list.view, row, size, MUTED)
    row.right = Font(list.view, row, size, TEXT, "RIGHT", true)
    GroupLayout.Wrap(row.left)
    GroupLayout.Wrap(row.right)
    Rule(list.view, row, "TOP", LINE)
    return row
end

local function PaintTrackedReputation(row)
    local view = row.view
    local tracked = row.trackedFactionID ~= nil and row.trackedFactionID == view.trackedReputation
    if tracked and not row.trackedAccent then
        row.trackedTint = Fill(view, row, "BACKGROUND", GOLD, 1)
        row.trackedTint:SetAlpha(.10)
        local accent = CreateTexture(row, nil, "ARTWORK")
        accent:SetPoint("TOPLEFT", 1, -3)
        accent:SetPoint("BOTTOMLEFT", 1, 3)
        accent:SetWidth(2)
        Tint(view, accent, GOLD)
        row.trackedAccent = accent
    end
    if row.trackedAccent then
        Visible(row.trackedAccent, tracked)
        Visible(row.trackedTint, tracked)
    end
end

local function UpdateTrackedRows(list)
    if not list then return end
    for _, card in ipairs(list.cards) do
        if not card.panelShown then break end
        for _, row in ipairs(card.rows) do
            if not row.panelShown then break end
            PaintTrackedReputation(row)
        end
    end
end

function View:SetTrackedReputation(factionID)
    if self.trackedReputation == factionID then return end
    self.trackedReputation = factionID
    UpdateTrackedRows(self.report)
    UpdateTrackedRows(self.combatReport)
end

local function PaintCard(list, card, index, offset)
    local group, geometry = list.groups[index], list.rowLayouts[index]
    local title = card.title
    if title.action ~= group.action then
        title.action = group.action
        title:EnableMouse(group.action ~= nil)
    end
    local depth = min(3, group.depth or 0)
    if title.depth ~= depth then
        title.depth = depth
        title.label:ClearAllPoints()
        title.label:SetPoint("LEFT", 3 + depth * 8, 0)
        title.label:SetPoint("RIGHT", -19, 0)
    end
    Text(title.label, group.title)
    local collapsible = group.action ~= nil and (type(group.action) ~= "table" or group.action.group ~= nil)
    Text(title.sign, collapsible and (group.collapsed and "+" or "-") or "")

    local top = offset - card.panelY
    local position = group.layout
    local above, below = position and position.rowUp or 0, position and position.rowDown or 0
    local count = geometry.limit or #group.rows
    local first = GroupLayout.FirstRow(geometry, count, top - below)
    local bottom, used = top + list.height + above, 0
    for i = first, count do
        local bounds = geometry[i]
        if bounds.top >= bottom then break end
        used = used + 1
        local row = card.rows[used]
        if not row then
            row = NewValueRow(list, card)
            card.rows[used] = row
        end
        local values = group.rows[i]
        Stats.UpdateTooltip(row, values)
        if row.action ~= values.action or row.factionID ~= values.factionID or row.factionName ~= values.factionName then
            if row.action ~= values.action then Tint(list.view, row.right, values.action and GOLD or TEXT, true) end
            row.action, row.factionID, row.factionName = values.action, values.factionID, values.factionName
        end
        row.trackedFactionID = values.trackedFactionID or values.factionID
        if row.trackedFactionID or row.trackedAccent then PaintTrackedReputation(row) end
        local movement = values.layout
        local x, y = list.rowInset, bounds.top
        if movement then x, y = x + movement.x, y - movement.y end
        Place(row, x, y, list.rowWidth, bounds.height)
        GroupLayout.PositionValueText(row, row.textLift or 0, bounds.split)
        if values.reputationFill ~= nil or row.reputationProgress ~= nil then
            GroupLayout.PaintReputationBar(row, values.reputationFill, values.reputationReaction)
        end
        Text(row.left, values.label)
        if values.displayFormat then
            -- Only the native formatter consumes display-only stat values.
            row.right.panelText = nil
            row.right:SetFormattedText(values.displayFormat, values.value, values.displayExtra)
        else
            Text(row.right, list.view.readableValues and values.value == "—" and "?" or values.value)
        end
        Visible(row, true)
    end
    for i = used + 1, #card.rows do Visible(card.rows[i], false) end
    return first
end

local function PaintList(list, offset)
    local preview = list.preview
    if preview then
        if preview.definition then
            preview:ContentChanging()
        else
            list.previewDefinition, preview = nil, nil
        end
    end
    local groups = list.groups
    local used = 0
    local bottom = offset + list.height
    for i = GroupLayout.FirstCard(list, offset), #groups do
        local y, height, position = list.offsets[i], list.heights[i], groups[i].layout
        if y >= bottom + list.above then break end
        local top, endY = y, y + height
        if position then
            y = y - position.y
            top, endY = y - position.rowUp, y + height + position.rowDown
        end
        if top < bottom and endY > offset then
            used = used + 1
            local card = list.cards[used]
            if not card then
                card = NewCard(list)
                list.cards[used] = card
            end
            local x = list.cardInset + ((i - 1) % list.columns) * (list.cardWidth + GROUP_GAP)
                + (position and position.x or 0)
            Place(card, x, y, list.cardWidth, height)
            local firstRow = PaintCard(list, card, i, offset)
            if preview then card.previewCardIndex, card.previewFirstRow = i, firstRow end
            Visible(card, true)
        end
    end
    for i = used + 1, #list.cards do Visible(list.cards[i], false) end
    local more = groups[#groups]
    if more and more.statisticsMore and list == list.view.report and list.view.tab == "statistics" then
        local tail = list.offsets[#groups]
        if tail and (tail < bottom or offset > 0 and tail < bottom + 160) then
            NS.Statistics.RequestMore(list.view, bottom + list.height)
        end
    end
    if preview then
        list.previewDefinition, list.previewOffset = preview.definition, offset
        preview:ContentChanged()
    end
end

function View:VisitReport(visitor)
    local list = self.report
    local offset = list.previewOffset
    local bottom = offset + list.height
    for _, card in ipairs(list.cards) do
        if not card.panelShown then break end
        local index = card.previewCardIndex
        if card.panelY + 1 < bottom and card.panelY + GROUP_HEADER > offset then
            visitor("card", card.title, index, nil, card, list.canvas)
        end
        for i, row in ipairs(card.rows) do
            if not row.panelShown then break end
            local top = card.panelY + row.panelY
            if top < bottom and top + row.panelHeight > offset then
                local rowIndex = card.previewFirstRow + i - 1
                row.previewRowIndex = rowIndex
                visitor("row", row, index, rowIndex, row, list.canvas)
            end
        end
    end
end

local function NewList(view, parent, width, height, columns)
    -- Inspect can first open under lockdown. Use Suite's scrolling frames from the start.
    local inspect = not view.nativeRoot and not view.embedded and view.callbacks.frameName ~= nil
    return GroupLayout.NewList(view, parent, width, height, columns, PaintList, false, inspect)
end

local function CloseDetails(button)
    button.view.callbacks.slot(nil)
end

local SET_STYLE = {
    width = RAIL_W, height = BODY_H, gap = PAD, muted = MUTED, accent = GOLD_LINE, selected = GOLD_LOW, text = TEXT, title = GOLD,
    Panel = function(view, parent) return Surface(view, parent, PANEL, nil, CARD) end,
    Row = function(view, parent) return Surface(view, parent, RAISED, "Button", CONTROL) end,
    Input = function(view, parent) return Surface(view, parent, MODEL, "EditBox", CARD) end,
    Button = ClickLabel, Font = Font, Texture = CreateTexture, Fill = Fill, Tint = Tint, Place = Place, Text = Text, Visible = Visible,
}

local function GearBody(view)
    view.gear = CreateFrame("Frame", nil, view.body)
    view.gear:SetAllPoints()
    view.plate = Surface(view, view.gear, BG)
    view.plate:SetPoint("TOPLEFT")
    view.plate:SetSize(DOLL_W, BODY_H)
    if view.nativeLayout then view.gearMask = Fill(view, view.plate, "BACKGROUND", BG) end
    view.modelHost = Surface(view, view.plate, MODEL)
    view.modelHost:SetPoint("TOPLEFT", MODEL_X, -INSET)
    view.modelHost:SetSize(MODEL_W, MODEL_H)
    if not view.nativeLayout then
        view.model = CreateFrame("PlayerModel", nil, view.modelHost)
        view.model:SetPoint("TOPLEFT", 3, -28)
        view.model:SetPoint("BOTTOMRIGHT", -3, 3)
        view.model:SetScript("OnHide", function(model) model.ready = nil end)
    end
    ModelControls.Attach(view, ClickLabel)

    local divider = CreateTexture(view.plate, nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", INSET, -WEAPON_Y + 5)
    divider:SetPoint("TOPRIGHT", -INSET, -WEAPON_Y + 5)
    divider:SetHeight(1)
    Tint(view, divider, LINE)

    local rail = CreateFrame("Frame", nil, view.gear)
    rail:SetPoint("TOPRIGHT")
    rail:SetSize(RAIL_W, BODY_H)
    view.rail = NewList(view, rail, RAIL_W, BODY_H - 32, 1)
    NS.GearSetsView.AttachRailTabs(view, rail, SET_STYLE)
    view.dismiss = ClickLabel(view, rail, NS.Text("Close"), CloseDetails)
    view.dismiss.view = view
    view.dismiss:SetPoint("BOTTOMLEFT")
    view.dismiss:SetSize(82, 24)
end

local function HideCurrency(view)
    if view.currencyControls then NS.CurrencyControls.Hide(view) end
    if view.currencyReport then Visible(view.currencyReport.scroll, false) end
end

function View:ShowGear(left, right, weapons, groups, selectedSlot, detailGroups, withModel, combat)
    local classic = self.characterView == "classic" and self.nativeLayout ~= nil and withModel == true
    if self.nativeLayout then Window.ApplyNativeGearMode(self, right, withModel, GearClick, GearEnter, GearLeave) end
    local reset = self.contentTab ~= self.tab or self.detailSlot ~= selectedSlot
    self.contentTab, self.detailSlot = self.tab, selectedSlot
    Visible(self.reportCover or self.report.scroll, false)
    HideCurrency(self)
    if self.combatReport then Visible(self.combatReport.canvas, false) end
    Visible(self.gear, true)
    Visible(self.modelHost, withModel == true)
    Window.SyncGlass(self)
    if self.model and withModel and self.frame:IsShown() then PaintModel(self) end
    local columnWidth = withModel and SLOT_W or WIDE_SLOT_W
    local weaponWidth = (DOLL_W - 2 * INSET - (#weapons - 1) * GROUP_GAP) / max(1, #weapons)
    PaintSlots(self, self.left, left, INSET, INSET, columnWidth, 0, SLOT_STEP, selectedSlot)
    PaintSlots(self, self.right, right, DOLL_W - INSET - columnWidth, INSET, columnWidth, 0, SLOT_STEP, selectedSlot)
    PaintSlots(self, self.weapons, weapons, INSET, WEAPON_Y, weaponWidth, weaponWidth + GROUP_GAP, 0, selectedSlot)
    Visible(self.plate, not classic)
    local detailsShown = selectedSlot ~= nil and detailGroups ~= nil and #detailGroups > 0
    local railTabs = self.ownRail == true and withModel == true and not detailsShown and not combat
    NS.GearSetsView.UpdateRailTabs(self, railTabs, self.setManager ~= nil or self.previewEquipment == true, SET_STYLE)
    local railGroups = detailsShown and detailGroups or groups or GROUP_EMPTY
    self:ShowRailGroups(railGroups, reset, combat)
    Visible(self.dismiss, detailsShown)
    Text(self.hint, self.gearHint)
end

local function SearchGroups(view, groups, state, rail)
    if view.setManager then
        NS.ReputationSearch.Hide(view)
        return groups
    end
    state.groups, state.rail = groups or GROUP_EMPTY, rail
    return NS.ReputationSearch.Show(view, state, SET_STYLE)
end

function View:ShowRailGroups(groups, reset, combat)
    if self.tabSearch and not combat then groups = SearchGroups(self, groups, self.tabSearch, true) end
    local fixed = combat and not (self.rail.track and not self.nativeRoot)
    self.combatRail = GroupLayout.ShowList(self.rail, self.combatRail, groups, reset, fixed, Visible, SET_STYLE)
end

function View:RefreshInspectSummary(groups, relayout)
    local rail = self.rail
    if relayout then return GroupLayout.Paint(rail, groups, false) end
    rail.groups = groups
    PaintList(rail, rail.offset or NS.Number(rail.scroll:GetVerticalScroll()) or 0)
end

local function ShowReport(view)
    view.contentTab, view.detailSlot = view.tab, nil
    if view.gear then Visible(view.gear, false) end
    if view.reportCover then Visible(view.reportCover, true) end
    Window.SyncGlass(view)
    Text(view.hint, "")
end

function View:ShowGroups(groups, combat, search, resetScroll)
    local reset = resetScroll or self.contentTab ~= self.tab
    search = search or self.tabSearch
    if search and not combat then groups = SearchGroups(self, groups, search, false) end
    HideCurrency(self)
    ShowReport(self)
    -- Forever's hosted report owns its scrollbar. The cached rows can still be
    -- scrolled in combat without running faction queries or native scroll scripts.
    local fixed = combat and not (self.report.track and (self.tab == "reputation" or self.tab == "compare"))
    self.combatReport = GroupLayout.ShowList(self.report, self.combatReport, groups or GROUP_EMPTY, reset, fixed, Visible, SET_STYLE)
end

function View:ShowCurrency(state, combat, reset)
    if combat then NS.CurrencyControls.Hide(self) else NS.CurrencyControls.Show(self, state, SET_STYLE) end
    local list = self.currencyReport
    if not list then
        local report = self.report
        local inset = NS.CurrencyControls.Height
        list = GroupLayout.NewList(self, report.parent, self.bodyWidth, report.height - inset, report.columns, PaintList, false, true)
        list.scroll:ClearAllPoints()
        list.scroll:SetPoint("TOPLEFT", 0, -inset)
        self.currencyReport = list
    end
    reset = reset or self.contentTab ~= self.tab
    Visible(self.report.scroll, false)
    NS.GearSetsView.Hide(self, SET_STYLE)
    if self.combatReport then Visible(self.combatReport.canvas, false) end
    ShowReport(self)
    local groups = state.groups or GROUP_EMPTY
    if not combat or list.groups ~= groups or reset then GroupLayout.Paint(list, groups, reset) end
    Visible(list.scroll, true)
end

function View:ReflowText()
    self.header:Paint(self.headerData, self:IsMinimized())
    GroupLayout.Refresh(self)
end

function View:FitScreen()
    if not self.nativeLayout then
        if self.nativeRoot then Window.FitHosted(self.window, self.nativeRoot) else Window.Fit(self.window) end
    end
    Window.RefreshOutline(self, self.headerConfig)
    self:ReflowText()
end

function View:ApplyWindowPreferences(preferences)
    if not self.nativeRoot then Window.ApplyPreferences(self.window, preferences) end
end

function View:IsMinimized()
    return self.window.minimized == true
end

function View:SetMinimized(minimized, tab, silent)
    if self.nativeRoot or not Window.SetMinimized(self.window, minimized) then return end
    self.body:SetShown(not minimized)
    self.tabBar:SetShown(not minimized)
    self.footer:SetShown(not minimized)
    self:ApplyHeaderSettings()
    if not silent then self.callbacks.minimized(minimized, tab) end
end

function View:SetContextAction(label)
    Window.SetContextAction(self, label, Visible, Text)
end

function View:CancelWindowGestures()
    Window.CancelGestures(self.window)
end

function View.NativeLayout(gear)
    return Window.NativeLayout(gear, WIDTH, HEIGHT, {
        left = PAD + INSET + 5, right = PAD + DOLL_W - INSET - SLOT_W + 5,
        alternateRight = PAD + DOLL_W - INSET - WIDE_SLOT_W + 5,
        close = { x = WIDTH - 1 - (CELL.width + CELL.height) / 2, y = 2, size = CELL.height },
        top = BODY_Y + INSET, slotHeight = SLOT_H, slotSize = ICON, slotStep = SLOT_STEP,
        weaponTop = BODY_Y + WEAPON_Y, weaponSpan = DOLL_W - 2 * INSET, weaponGap = GROUP_GAP,
        model = { x = PAD + MODEL_X + 3, y = BODY_Y + INSET + 28, width = MODEL_W - 6, height = MODEL_H - 31 },
        ammo = { x = WIDTH - PAD - ICON, y = BODY_Y + BODY_H - ICON },
    })
end

function View.New(callbacks, parent, nativeRoot, nativeLayout)
    local width = nativeLayout and nativeLayout.width or nativeRoot and 464 or WIDTH
    local height = nativeLayout and nativeLayout.height or HEIGHT
    local frame = CreateFrame("Frame", not nativeRoot and callbacks.frameName or nil, nativeRoot and UIParent or parent or UIParent)
    local view = setmetatable({
        frame = frame, callbacks = callbacks, fonts = {}, valueFonts = {}, tabButtons = {}, left = {}, right = {}, weapons = {},
        fontRevision = S.FontRevision, fontPath = S.GlobalFontPath(),
        readableValues = S.ReadableValues and S.ReadableValues() or false,
        palette = {}, changedTints = {}, textTints = {}, textureTints = {}, surfaces = {},
        headerConfig = {}, headerData = {}, embedded = parent ~= nil, nativeRoot = nativeRoot,
        nativeLayout = nativeLayout, bodyWidth = width - 2 * PAD,
    }, View)
    frame:Hide()
    frame:SetSize(width, height)
    if not nativeRoot then frame:SetPoint(parent and "TOPLEFT" or "CENTER") end
    if not parent then frame:SetFrameStrata(nativeLayout and nativeLayout.strata or nativeRoot and "MEDIUM" or "DIALOG") end
    if nativeLayout then frame:SetFrameLevel((nativeLayout.rootLevel or 0) + nativeLayout.artLevel) end
    if not parent and not nativeRoot then
        frame:SetClampedToScreen(true)
        frame:SetMovable(true)
    end
    frame:EnableMouse(not nativeRoot)
    view.window = Window.New(frame, width, height, HEADER)
    -- The opaque cover of Blizzard's window, below the shell the skin paints.
    if nativeLayout then view.artMask = Fill(view, frame, "BACKGROUND", BG, 1, -8) end
    local border = Fill(view, frame, "BACKGROUND", LINE)
    local fill = Fill(view, frame, "BORDER", BG, 1)
    TrackSurface(view, frame, border, fill, nativeLayout and WINDOW_SHELL or SHELL)
    Header(view)
    view:ApplyHeaderSettings()

    local bar = CreateFrame("Frame", nil, frame)
    view.tabBar = bar
    bar:SetPoint("TOPLEFT", 1, -HEADER)
    bar:SetPoint("TOPRIGHT", -1, -HEADER)
    bar:SetHeight(TABS)
    view.tabFill = Fill(view, bar, "BACKGROUND", PANEL)
    Rule(view, bar, "BOTTOM", LINE)

    view.body = CreateFrame("Frame", nil, frame)
    view.body:SetPoint("TOPLEFT", PAD, -BODY_Y)
    view.body:SetSize(view.bodyWidth, BODY_H)
    if not nativeRoot or nativeLayout then GearBody(view) end
    local reportParent = Window.ReportParent(view)
    if view.reportCover then view.reportMask = Fill(view, reportParent, "BACKGROUND", BG) end
    view.report = NewList(view, reportParent, view.bodyWidth, BODY_H, nativeRoot and not nativeLayout and 1 or 2)

    local footer = CreateFrame("Frame", nil, frame)
    view.footer = footer
    footer:SetPoint("BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", -1, 1)
    footer:SetHeight(FOOTER - 1)
    Rule(view, footer, "TOP", LINE)
    view.hint = Font(view, footer, 11, MUTED, "RIGHT")
    view.hint:SetPoint("LEFT", 10, 0)
    view.hint:SetPoint("RIGHT", -25, 0)
    view.contextAction, view.contextLabel = ClickLabel(view, footer, "", callbacks.contextAction)
    view.contextAction.view = view
    view.contextAction:SetHeight(22)
    view.contextAction:SetPoint("LEFT", 8, 0)
    Visible(view.contextAction, false)
    view.gearHint = NS.Text("Click an item for details")
    if not nativeRoot or nativeLayout then Window.CreateGrip(view, WindowTooltip, function(texture) Tint(view, texture, MUTED) end) end
    if nativeLayout then Window.HostNativeView(view) elseif not parent then view:FitScreen() end
    return view
end
