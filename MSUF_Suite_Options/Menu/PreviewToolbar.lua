local _, P = ...
local Suite = P.Suite
local PixelLayoutRegion = Suite and Suite.PixelLayoutRegion or function(region) return region end
-- The preview toolbar every editor page shares: the one row above a preview
-- with, left to right, the view switch, the Sample menu and the page's
-- actions (on the right). Same look, spacing, order and behaviour on every
-- page:
--   views    a segmented switch, one view at a time; a view the page does not
--            offer right now hides, the switch shows with two views or more.
--            Too narrow for the row, it collapses into one button with the
--            shown view's name that lists the views as a menu.
--   sample   the Sample menu: one sample at a time (a check on the shown one;
--            choosing it again returns to the plain sample), or the page's
--            own entries; the button is lit while a sample is chosen.
--   actions  the layer icon, text buttons or a control the page builds.
-- Every control can be disabled with a reason; its tooltip then says why. A
-- toolbar locks in combat ("Available after combat") unless the page says
-- spec.combat = false. Too narrow for one row it wraps: the views, then the
-- Sample menu, the actions on the right of the last row.
-- Keyboard: a click gives the row the keys (a hidden edit box, as the parts
-- list does); Tab, Shift+Tab and the arrow keys walk the controls in the row's
-- order, Enter or Space presses the focused one, Escape or a click elsewhere
-- gives the keys back.
--
--   bar = P.PreviewToolbar.New(parent, spec)   the page anchors bar's TOPLEFT and puts the
--       preview P.PreviewToolbar.BELOW under the row
--   bar:Layout(width) -> height (0 while nothing shows; spec.onHeight(height)
--       runs when it changes), bar:Refresh() (shown, lit, enabled, captions)
--   bar:Order() -> the controls the keys reach, left to right
--   bar:ChooseView(id), bar:ChooseSample(id), bar:OpenSample(), bar:Reason(control)
--   bar.views[id], bar.viewMenu, bar.sample, bar.actions[id]   the controls
-- spec (all optional):
--   views = { { id, label, tip } }, view() -> id, setView(id), viewShown(id) -> bool
--   sample = { label ("Sample"), tip, items = { { id, label, tip, enabled() -> bool, reason } },
--       get() -> id|nil, set(id|nil), menu(menu) (the page's own entries instead of items),
--       active() -> bool (default: a sample is chosen), shown() -> bool, state() -> enabled, reason }
--   actions = { { id, icon = "layer" | label | build(parent) -> control, title (the tooltip's name, default
--       the label), tip, run(control), state() -> enabled, reason, shown() -> bool, combat = false (this
--       one works in combat), paint(control) (a built control's text, after every Refresh), passive = true
--       (a readout: the keys skip it), layer() -> PreviewLayerMenu opts | nil (the layer icon: the element
--       it opens MSUF's layer overview for; the icon needs no run) } }
--   hint: a leading region on the first row, with the zoom tools below it when space is tight.
--   combat = false (works in combat), onHeight(height)
--   P.PreviewToolbar.ZoomActions(zoom) -> the zoom tools of a canvas as actions (Fit, -, the percent
--       readout, +, 1:1); zoom = { fit(), step(direction), one(), percent() -> text, state() }
local Toolbar = {}
P.PreviewToolbar = Toolbar
local T, Tr, HM, M = P.T, P.Tr, P.HM, P.M
local ROW, ROW_GAP, SEGMENT_GAP, GROUP_GAP, ACTION_GAP = 22, 4, 2, 10, 6
local MIN_WIDTH, LABEL_INSET, ARROW, DISABLED_ALPHA = 36, 4, 12, 0.35
local COMBAT_REASON = "Available after combat"
-- The gap between the toolbar and the preview under it (the pages place it).
local BELOW = 6
local KIND_VIEW, KIND_VIEWS, KIND_SAMPLE, KIND_ACTION = "view", "views", "sample", "action"
local EMPTY = {}
Toolbar.ROW, Toolbar.ROW_GAP, Toolbar.BELOW, Toolbar.COMBAT_REASON = ROW, ROW_GAP, BELOW, COMBAT_REASON
-- Where every page puts the row in its preview column: this far from the column's left, top and right edge.
Toolbar.INSET = T.spacing.sm
local Methods = {}

------------------------------------------------------------------ controls
-- The tooltip names the control; a disabled one says why instead of its help.
local function ControlTip(control, title, body)
    if not M.AddTooltip then return end
    M.AddTooltip(control, title, function(self) return self.toolbarReason or body end, { hook = true })
end

local function ToolbarButton(bar, label, kind, arrow, combat)
    local button = T.Button(bar, label, MIN_WIDTH, ROW)
    HM.SkipHistoryCheckpoint(button)
    if bar.spec.combat == false or combat == false then HM.AllowCombatClick(button) end
    button.toolbarKind = kind
    if arrow then
        button.arrow = button:CreateTexture(nil, "OVERLAY")
        button.arrow:SetSize(10, 10)
        button.arrow:SetPoint("RIGHT", button, "RIGHT", -5, 0)
        button.hasArrow = Suite.HostBridge.MenuArrow(button.arrow, true, "nav") == true
        button.arrow:SetShown(button.hasArrow)
    end
    return button
end

-- The width the caption needs (Menu/PreviewCanvas.lua's fit), plus the menu arrow.
local function NaturalWidth(button)
    button:SetWidth(MIN_WIDTH)
    P.PreviewCanvas.FitToolbarButton(button)
    if not button.arrow then return button:GetWidth() end
    local label = HM.GetControlLabel(button)
    if label then
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", LABEL_INSET, 0)
        label:SetPoint("RIGHT", button, "RIGHT", -(LABEL_INSET + ARROW), 0)
    end
    return button:GetWidth() + ARROW
end

local function PressControl(bar, control)
    if not bar:Usable(control) then return false end
    bar:TakeKeys(control)
    local kind = control.toolbarKind
    if kind == KIND_VIEW then return bar:ChooseView(control.toolbarId) end
    if kind == KIND_VIEWS then return bar:OpenViews() end
    if kind == KIND_SAMPLE then return bar:OpenSample() end
    local action = control.toolbarAction
    if action.run then
        action.run(control)
    elseif control.Click then
        control:Click()
    end
    return true
end

local function BindControl(bar, control)
    local action = control.toolbarAction
    if control.toolbarKind == KIND_ACTION and (action.build or action.layer) then
        control:HookScript("OnClick", function(self) bar:TakeKeys(self) end)
        return control
    end
    control:SetScript("OnClick", function(self) PressControl(bar, self) end)
    return control
end

local function BuildViewSwitch(bar, views)
    bar.views, bar.viewLabels = {}, {}
    local buttons = {}
    for index, view in ipairs(views) do
        local button = ToolbarButton(bar, view.label, KIND_VIEW)
        HM.MarkSegmentChoice(button)
        button.toolbarId = view.id
        if bar.spec.quietViews then
            local highlight = button:GetHighlightTexture()
            if highlight then highlight:SetAlpha(0) end
        else ControlTip(button, view.label, view.tip) end
        bar.views[view.id], bar.viewLabels[view.id] = BindControl(bar, button), view.label
        buttons[index] = button
    end
    if #views < 2 then return end
    if P.W.AttachSelectionMotion then P.W.AttachSelectionMotion(bar, buttons, false) end
    bar.viewMenu = BindControl(bar, ToolbarButton(bar, views[1].label, KIND_VIEWS, true))
    bar.viewMenu.caption = views[1].label
    if not bar.spec.quietViews then ControlTip(bar.viewMenu, function(self) return self.caption end, nil) end
end

local function BuildToolbarAction(bar, action)
    local control
    if action.build then
        control = action.build(bar)
    elseif action.icon == "layer" then
        control = P.EditorChips.LayerIcon(bar, function(self) return self.toolbarReason or action.tip end, action.layer)
    else
        control = ToolbarButton(bar, action.label, KIND_ACTION, nil, action.combat)
        ControlTip(control, action.title or action.label, action.tip)
    end
    if not control then return nil end
    control.toolbarKind, control.toolbarAction, control.toolbarId = KIND_ACTION, action, action.id
    return BindControl(bar, control)
end

------------------------------------------------------------------ state
local function MarkShown(control, shown)
    shown = shown == true
    if control.toolbarShown == shown then return false end
    control.toolbarShown = shown
    return true
end

local function MarkReason(control, reason, dim)
    if control.toolbarReason == reason and control.toolbarEnabledSet then return end
    control.toolbarReason, control.toolbarEnabledSet = reason, true
    control:SetEnabled(reason == nil)
    if dim then control:SetAlpha(reason and DISABLED_ALPHA or 1) end
end

local function MarkLit(control, lit)
    lit = lit == true
    if control.toolbarLit == lit then return end
    control.toolbarLit = lit
    control:SetActive(lit)
end

local function MarkCaption(button, caption)
    if button.caption == caption then return false end
    button.caption = caption
    P.SetButtonText(button, Tr(caption))
    return true
end

local function CombatLock(bar, combat)
    return combat and bar.spec.combat ~= false and COMBAT_REASON or nil
end

-- A part's own state() -> enabled, reason (a missing reason disables silently).
local function OwnReason(state)
    if not state then return nil end
    local enabled, reason = state()
    if enabled ~= false then return nil end
    return reason or ""
end

local function RefreshViewSwitch(bar, combat)
    local spec, dirty, count = bar.spec, false, 0
    local current = spec.view and spec.view()
    for _, view in ipairs(spec.views or EMPTY) do
        local button = bar.views[view.id]
        local shown = not spec.viewShown or spec.viewShown(view.id) == true
        dirty = MarkShown(button, shown) or dirty
        if shown then count = count + 1 end
        MarkLit(button, current == view.id)
        MarkReason(button, CombatLock(bar, combat))
    end
    bar.viewCount = count
    if bar.viewMenu then
        dirty = MarkCaption(bar.viewMenu, bar.viewLabels[current] or bar.viewMenu.caption) or dirty
        MarkReason(bar.viewMenu, CombatLock(bar, combat))
    end
    return dirty
end

local function RefreshSampleButton(bar, combat)
    local sample, button = bar.spec.sample, bar.sample
    if not button then return false end
    local dirty = MarkShown(button, not sample.shown or sample.shown() == true)
    local lit
    if sample.active then lit = sample.active() else lit = sample.get ~= nil and sample.get() ~= nil end
    MarkLit(button, lit)
    MarkReason(button, CombatLock(bar, combat) or OwnReason(sample.state))
    return dirty
end

local function RefreshToolbarActions(bar, combat)
    local dirty = false
    for _, action in ipairs(bar.spec.actions or EMPTY) do
        local control = bar.actions[action.id]
        if control then
            dirty = MarkShown(control, not action.shown or action.shown() == true) or dirty
            local reason = CombatLock(bar, combat and action.combat ~= false) or OwnReason(action.state)
            MarkReason(control, reason, action.icon ~= nil or action.build ~= nil)
            if action.paint then action.paint(control) end
        end
    end
    return dirty
end

-- Shown, lit, enabled and captions; lays the row out again when what shows changed.
function Methods:Refresh(event)
    local combat
    if event then combat = Suite.InCombat(event) else combat = P.Combat() end
    local dirty = RefreshViewSwitch(self, combat)
    dirty = RefreshSampleButton(self, combat) or dirty
    dirty = RefreshToolbarActions(self, combat) or dirty
    if dirty or not self.laidOut then self:Layout(self.rowWidth) end
end

function Methods:Reason(control) return control and control.toolbarReason end

function Methods:Usable(control)
    return control ~= nil and control.toolbarShown == true and control:IsShown() and control.toolbarReason == nil
end

------------------------------------------------------------------ layout
local function PlaceControl(bar, control, x, y, width)
    control:ClearAllPoints()
    control:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
    if width then control:SetWidth(width) end
    control:Show()
end

local function JoinWidths(total, width)
    if width <= 0 then return total end
    if total <= 0 then return width end
    return total + GROUP_GAP + width
end

local function SegmentWidth(bar)
    if (bar.viewCount or 0) < 2 then return 0 end
    local total = -SEGMENT_GAP
    for _, view in ipairs(bar.spec.views) do
        local button = bar.views[view.id]
        if button.toolbarShown then
            button.natural = NaturalWidth(button)
            total = total + button.natural + SEGMENT_GAP
        end
    end
    return total
end

local function ActionsWidth(bar)
    local total = -ACTION_GAP
    for _, action in ipairs(bar.spec.actions or EMPTY) do
        local control = bar.actions[action.id]
        if control and control.toolbarShown then
            control.natural = control.toolbarKind == KIND_ACTION and not action.icon and not action.build
                and NaturalWidth(control) or control:GetWidth()
            total = total + control.natural + ACTION_GAP
        elseif control then
            control:Hide()
        end
    end
    return math.max(0, total)
end

-- The row cursor (bar.cursorX/Y, bar.rows): a block that does not fit starts the next row.
local function TakeRowSpace(bar, blockWidth)
    if bar.rows == 0 then
        bar.rows = 1
    elseif bar.cursorX > 0 and bar.cursorX + blockWidth > bar.rowWidth then
        bar.rows, bar.cursorX, bar.cursorY = bar.rows + 1, 0, bar.cursorY + ROW + ROW_GAP
    end
    local x = bar.cursorX
    bar.cursorX = x + blockWidth + GROUP_GAP
    return x, bar.cursorY
end

local function PlaceViewSwitch(bar, width, segment, collapsed)
    for _, view in ipairs(bar.spec.views or EMPTY) do bar.views[view.id]:Hide() end
    if bar.viewMenu then
        bar.viewMenu:Hide()
        bar.viewMenu.toolbarShown = collapsed and segment > 0
    end
    if segment <= 0 then return end
    if collapsed then
        local x, y = TakeRowSpace(bar, math.min(segment, width))
        PlaceControl(bar, bar.viewMenu, x, y, math.min(segment, width - x))
        return
    end
    local x, y = TakeRowSpace(bar, segment)
    for _, view in ipairs(bar.spec.views) do
        local button = bar.views[view.id]
        if button.toolbarShown then
            PlaceControl(bar, button, x, y, button.natural)
            x = x + button.natural + SEGMENT_GAP
        end
    end
end

local function PlaceToolbarActions(bar, width, actions)
    if actions <= 0 then return end
    local x, y = 0, 0
    if actions <= width then
        local _, rowY = TakeRowSpace(bar, actions)
        y = rowY
        x = width - actions
    end
    for _, action in ipairs(bar.spec.actions or EMPTY) do
        local control = bar.actions[action.id]
        if control and control.toolbarShown then
            local room = math.min(width, control.natural)
            if actions > width then x, y = TakeRowSpace(bar, room) end
            -- Rounded: a height a hair over ROW (the client's floats) must not lift the control a pixel.
            PlaceControl(bar, control, x, y + math.floor((ROW - control:GetHeight()) / 2 + 0.5), room)
            x = x + room + ACTION_GAP
        end
    end
end

-- Sample chips at the foot of a preview, with space for every line of buttons.
function Toolbar.LayoutChips(row, width)
    if not row.label then
        row.label = T.Font(row, "GameFontHighlightSmall", "", T.colors.muted)
        P.SetTranslatedText(row.label, Tr("Show me"))
        row.label:SetPoint("LEFT", row, "TOPLEFT", 0, -ROW / 2)
    end
    local x, y = math.ceil(row.label:GetStringWidth()) + 8, 0
    for _, button in ipairs(row.buttons) do
        if button:IsShown() then
            local w = button:GetWidth()
            if x > 0 and x + w > width then x, y = 0, y + ROW + ROW_GAP end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", row, "TOPLEFT", x, -y)
            x = x + w + ROW_GAP
        end
    end
    row:SetSize(width, y + ROW)
    return y + ROW
end

-- Lays the row out for `width`: one row while everything fits, the views
-- collapsed into their menu button before the row wraps.
function Methods:Layout(width)
    width = math.floor(width or self.rowWidth or 0)
    if width < 1 then return self.rowHeight or 0 end
    self.rowWidth, self.laidOut = width, true
    local segment = self.viewFooter and 0 or SegmentWidth(self)
    local sample = self.sample and self.sample.toolbarShown and NaturalWidth(self.sample) or 0
    local actions = ActionsWidth(self)
    local collapsed = segment > 0 and JoinWidths(JoinWidths(segment, sample), actions) > width
    if collapsed then segment = NaturalWidth(self.viewMenu) end
    self.collapsed, self.cursorX, self.cursorY, self.rows = collapsed, 0, 0, 0
    if self.spec.hint then TakeRowSpace(self, self.spec.hint:GetWidth()) end
    PlaceViewSwitch(self, width, segment, collapsed)
    if self.viewFooter then
        for _, button in ipairs(self.viewFooter.buttons) do
            button:SetShown(button.toolbarShown)
            if button.toolbarShown then NaturalWidth(button) end
        end
        self.viewFooter:SetShown(self.viewCount > 0)
        self.viewFooter:Layout()
    end
    if self.sample then
        self.sample:Hide()
        if sample > 0 then
            local x, y = TakeRowSpace(self, math.min(sample, width))
            PlaceControl(self, self.sample, x, y, math.min(sample, width - x))
        end
    end
    PlaceToolbarActions(self, width, actions)
    local rows = self.rows
    local height = rows > 0 and rows * ROW + (rows - 1) * ROW_GAP or 0
    self:SetSize(width, math.max(1, height))
    self:SetShown(height > 0)
    if self.rowHeight ~= height then
        self.rowHeight = height
        if self.spec.onHeight then self.spec.onHeight(height) end
    end
    return height
end

------------------------------------------------------------------ choices
function Methods:ChooseView(id)
    local button = self.views and self.views[id]
    if not (button and button.toolbarShown and button.toolbarReason == nil) then return false end
    self.spec.setView(id)
    self:Refresh()
    return true
end

function Methods:OpenViews()
    if not self:Usable(self.viewMenu) then return false end
    local spec = self.spec
    P.AnchoredContextMenu(self.viewMenu, function(_, menu)
        for _, view in ipairs(spec.views) do
            if self.views[view.id].toolbarShown then
                menu:CreateRadio(Tr(view.label), function() return spec.view() == view.id end,
                    function() self:ChooseView(view.id) end)
            end
        end
    end)
    return true
end

-- One sample at a time: the chosen one again returns to the plain sample.
function Methods:ChooseSample(id)
    local sample = self.spec.sample
    if not (sample and sample.set) or not self:Usable(self.sample) then return false end
    sample.set(sample.get() ~= id and id or nil)
    self:Refresh()
    return true
end

local function SampleItemTip(entry, item, reason)
    local text = reason or item.tip
    if not (text and entry.SetTooltip) then return end
    entry:SetTooltip(function(tooltip)
        tooltip:SetText(Tr(item.label))
        tooltip:AddLine(Tr(text), 1, 1, 1, true)
    end)
end

local function SampleItemEntries(bar, menu, sample)
    local items = type(sample.items) == "function" and sample.items() or sample.items or EMPTY
    for _, item in ipairs(items) do
        local entry = menu:CreateCheckbox(Tr(item.label), function() return sample.get() == item.id end,
            function() bar:ChooseSample(item.id) end)
        local enabled = not item.enabled or item.enabled() == true
        if not enabled then entry:SetEnabled(false) end
        SampleItemTip(entry, item, not enabled and item.reason or nil)
    end
end

function Methods:OpenSample()
    local sample = self.spec.sample
    if not (sample and self:Usable(self.sample)) then return false end
    P.AnchoredContextMenu(self.sample, function(_, menu)
        menu:CreateTitle(Tr(sample.label or "Sample"))
        if sample.menu then sample.menu(menu) else SampleItemEntries(self, menu, sample) end
    end)
    return true
end

------------------------------------------------------------------ keyboard
local function AddReachable(bar, order, control)
    if bar:Usable(control) then order[#order + 1] = control end
end

-- The controls the keys reach, left to right (a reused list).
function Methods:Order()
    local order = self.order
    for index = #order, 1, -1 do order[index] = nil end
    if self.collapsed then
        AddReachable(self, order, self.viewMenu)
    else
        for _, view in ipairs(self.spec.views or EMPTY) do AddReachable(self, order, self.views[view.id]) end
    end
    AddReachable(self, order, self.sample)
    for _, action in ipairs(self.spec.actions or EMPTY) do
        if not action.passive then AddReachable(self, order, self.actions[action.id]) end
    end
    return order
end

local function MoveFocusRing(bar, control)
    if bar.focused == control then return end
    if bar.focused then P.PreviewInteraction.Outline(bar.focused, false) end
    bar.focused = control
    if control then P.PreviewInteraction.Outline(control, true) end
end

local function StepFocus(bar, delta)
    local order = bar:Order()
    if #order == 0 then return end
    local index = 0
    for position, control in ipairs(order) do
        if control == bar.focused then index = position end
    end
    if index == 0 and delta < 0 then index = 1 end
    MoveFocusRing(bar, order[(index - 1 + delta) % #order + 1])
end

local KEYS = {
    OnTabPressed = function(bar) StepFocus(bar, IsShiftKeyDown() and -1 or 1) end,
    OnArrowPressed = function(bar, _, key) StepFocus(bar, (key == "LEFT" or key == "UP") and -1 or 1) end,
    OnEnterPressed = function(bar) if bar.focused then PressControl(bar, bar.focused) end end,
    OnSpacePressed = function(bar) if bar.focused then PressControl(bar, bar.focused) end end,
    OnEscapePressed = function(_, sink) sink:ClearFocus() end,
    OnTextChanged = function(_, sink) if sink:GetText() ~= "" then sink:SetText("") end end,
    OnEditFocusGained = function(_, sink) sink:RegisterEvent("GLOBAL_MOUSE_DOWN") end,
    OnEditFocusLost = function(bar, sink)
        sink:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        MoveFocusRing(bar, nil)
    end,
    -- A click outside the row gives the keys back.
    OnEvent = function(bar, sink) if not bar:IsMouseOver() then sink:ClearFocus() end end,
}

local function ToolbarKeySink(bar)
    local sink = CreateFrame("EditBox", nil, bar)
    sink:SetSize(1, 1)
    sink:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    sink:SetAutoFocus(false)
    sink:SetAlpha(0)
    for script, handler in pairs(KEYS) do
        sink:SetScript(script, function(self, ...) handler(bar, self, ...) end)
    end
    bar.keys = sink
    return sink
end

-- After a click the row has the keys, the clicked control focused.
function Methods:TakeKeys(control)
    if P.Combat() then return end
    local sink = self.keys or ToolbarKeySink(self)
    sink:SetFocus()
    MoveFocusRing(self, control)
end

------------------------------------------------------------------ build
-- A locking row hears combat start and end only while it shows; a hidden row gives the keys back.
local function ListenCombat(bar, on)
    if bar.spec.combat == false then return end
    if on then
        bar:RegisterEvent("PLAYER_REGEN_DISABLED")
        bar:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        bar:UnregisterEvent("PLAYER_REGEN_DISABLED")
        bar:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
end

local function WatchShown(bar)
    bar:SetScript("OnShow", function(self) ListenCombat(self, true) end)
    bar:SetScript("OnHide", function(self)
        ListenCombat(self, false)
        if self.keys then self.keys:ClearFocus() end
    end)
    bar:SetScript("OnEvent", function(self, event) self:Refresh(event) end)
    if bar:IsVisible() then ListenCombat(bar, true) end
end

------------------------------------------------------------------ zoom tools
local ZOOM_READOUT_WIDTH = 44

-- The percent readout between - and +: a flat button (a control the row binds) that draws its text.
local function ZoomReadout(bar)
    local readout = CreateFrame("Button", nil, bar)
    readout:SetSize(ZOOM_READOUT_WIDTH, ROW)
    readout.text = T.Font(readout, "GameFontDisableSmall", "", T.colors.muted)
    readout.text:SetPoint("CENTER", readout, "CENTER", 0, 0)
    readout:EnableMouse(false)
    return readout
end

function Toolbar.ZoomActions(zoom)
    local function Tool(id, label, title, run)
        return { id = id, label = label, title = title, run = run, state = zoom.state, combat = false }
    end
    return {
        Tool("zoomFit", "Fit", "Fit", function() zoom.fit() end),
        Tool("zoomOut", "-", "Zoom out", function() zoom.step(-1) end),
        { id = "zoomLevel", build = ZoomReadout, passive = true, combat = false,
            paint = function(control) P.SetTranslatedText(control.text, zoom.percent()) end },
        Tool("zoomIn", "+", "Zoom in", function() zoom.step(1) end),
        Tool("zoomOne", "1:1", "Real size", function() zoom.one() end),
    }
end

-- A zoom choice belongs to the open preview. Its painter supplies the fit for the current sample
-- and viewport so resize, shape changes and sample swaps update the percentage immediately.
local ZOOM_STEPS = { .25, .5, .75, 1, 1.25, 1.5, 2, 3 }
function Toolbar.NewZoom(refresh)
    local zoom = { current = 1, x = 0, y = 0 }
    function zoom:Scale(fit)
        self.fit = math.max(.01, fit)
        self.current = self.selected or self.partScale or self.fit
        return self.current
    end
    -- A zoom set by hand (a step, 1:1) stays until Fit; Fit, 1:1 or leaving a part zoom
    -- (Toolbar.FocusPart) clears pan, while manual steps scale any active pan proportionally.
    local function Select(value)
        if value ~= nil and zoom.selected == value then return end
        local previous, hadPart = zoom.current, zoom.part ~= nil
        zoom.selected, zoom.hand, zoom.part, zoom.partScale = value, value ~= nil, nil, nil
        if value == nil or value == 1 or hadPart or not previous or previous <= 0 then
            zoom.x, zoom.y = 0, 0
        else
            local ratio = value / previous
            zoom.x, zoom.y = (zoom.x or 0) * ratio, (zoom.y or 0) * ratio
        end
        refresh()
    end
    local function Step(direction)
        local first, last = 1, #ZOOM_STEPS
        if direction < 0 then first, last = last, first end
        for index = first, last, direction do
            local value = ZOOM_STEPS[index]
            if (value - zoom.current) * direction > .001 then return Select(value) end
        end
    end
    function zoom.Reset() Select(nil) end
    zoom.actions = Toolbar.ZoomActions({ fit = zoom.Reset, step = Step, one = function() Select(1) end,
        percent = function() return Tr("%d%%"):format(math.floor(zoom.current * 100 + .5)) end })
    -- Toolbar.FocusPart's view: the page sets zoom.canvas and moves its content by zoom.x, zoom.y as it paints.
    function zoom.Fit() return zoom.fit or zoom.current end
    function zoom.Current() return zoom.current end
    function zoom.Set(value) zoom.partScale, zoom.x, zoom.y = value, 0, 0 refresh() end
    function zoom.Pan(x, y) zoom.x, zoom.y = x, y refresh() end
    return zoom
end

------------------------------------------------------------------ the view onto a picked part
-- MSUF 8.0's editors' rule (MSUF_Menu2_EditorPreview.lua Focus) for every editor preview with zoom tools and a pan: a
-- part picked in the list or found by the search (EditorNav opts.view, the page's adapter.Focus) comes into view. Its
-- shown elements (handles) make one box whose larger side takes PART_SHARE of the canvas, at least PART_STEP times
-- Fit and at most PART_FILL of it (a part larger than that shows whole, below Fit); the pan brings the box's centre to
-- the canvas centre. The whole object (key nil) goes back to Fit while a part zoom is on; the same part again, a zoom
-- set by hand and a part without a shown element move nothing. No animation; nothing runs per frame.
-- view: { canvas, part (the zoomed part's key), hand (a zoom set by hand), Fit() -> zoom, Current() -> zoom,
--   Set(zoom|nil) (repaints at that zoom with no pan; nil: Fit), Pan(x, y) (canvas units; repaints) }
local PART_SHARE, PART_STEP, PART_FILL = 0.55, 1.5, 0.9

-- The handles as one box: its centre from the canvas centre and its larger side's share of the canvas.
local function PartBounds(canvas, handles)
    local cx, cy = canvas:GetCenter()
    local width, height = canvas:GetWidth() or 0, canvas:GetHeight() or 0
    if not (cx and cy and width > 0 and height > 0) then return end
    local base, left, bottom, right, top = canvas:GetEffectiveScale()
    for _, handle in ipairs(handles or EMPTY) do
        local x, y, w, h = handle:GetRect()
        if x and y and w and h then
            local k = handle:GetEffectiveScale() / base
            x, y, w, h = x * k, y * k, w * k, h * k
            left, bottom = math.min(left or x, x), math.min(bottom or y, y)
            right, top = math.max(right or x + w, x + w), math.max(top or y + h, y + h)
        end
    end
    if not left then return end
    return (left + right) / 2 - cx, (bottom + top) / 2 - cy, math.max((right - left) / width, (top - bottom) / height)
end

-- Back to Fit while a part zoom is on (the whole object, Escape, a new scope): true when one was on. Not in combat.
function Toolbar.FitPart(view)
    if not view.part or P.Combat() then return false end
    view.part = nil
    view.Set(nil)
    return true
end

-- Escape on the preview's keyboard (its kit's keydown with PreviewInteraction rekey, else its escape) ends a part's
-- zoom first.
function Toolbar.EscapeFits(opts, view)
    local keydown, escape = opts.keydown, opts.escape
    if not keydown then
        if escape then opts.escape = function() if not Toolbar.FitPart(view) then escape() end end end
        return
    end
    opts.keydown = function(frame, key)
        if key ~= "ESCAPE" or not Toolbar.FitPart(view) then return keydown(frame, key) end
        frame:SetPropagateKeyboardInput(false)
        return true
    end
end

function Toolbar.FocusPart(view, key, handles)
    if view.hand then return end
    if key == nil then return Toolbar.FitPart(view) end
    if key == view.part then return end
    local _, _, side = PartBounds(view.canvas, handles)
    if not (side and side > 0) then return end
    -- The elements grow with the zoom: the part's side at Fit.
    local fit = view.Fit()
    side = side * fit / view.Current()
    local target = math.min(ZOOM_STEPS[#ZOOM_STEPS], fit * math.min(math.max(PART_STEP, PART_SHARE / side), PART_FILL / side))
    view.Set(target)
    local x, y = PartBounds(view.canvas, handles)
    if x then view.Pan(-x, -y) end
    view.part = key
end

-- The right mouse button held on the canvas or an element and moved pans the view (view.x, view.y; view.Pan) until
-- it is released, also outside the canvas; a pan is a view set by hand (a picked part then leaves it), Fit centres
-- again. The canvas' OnUpdate runs only while the button is held, never in combat.
local PAN_TRAVEL = 3
function Toolbar.StartPan(view)
    local canvas = view.canvas
    if P.Combat() then return end
    local cx, cy = GetCursorPosition()
    local x0, y0, moved = view.x or 0, view.y or 0, false
    canvas:SetScript("OnUpdate", function()
        if P.Combat() or not IsMouseButtonDown("RightButton") then return canvas:SetScript("OnUpdate", nil) end
        local scale, x, y = canvas:GetEffectiveScale(), GetCursorPosition()
        if not moved and math.abs(x - cx) + math.abs(y - cy) < PAN_TRAVEL * scale then return end
        moved, view.hand = true, true
        view.Pan(x0 + (x - cx) / scale, y0 + (y - cy) / scale)
    end)
end

function Toolbar.New(parent, spec)
    local bar = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    for name, method in pairs(Methods) do bar[name] = method end
    bar.spec, bar.actions, bar.order, bar.rowHeight = spec, {}, {}, 0
    bar:SetSize(1, ROW)
    BuildViewSwitch(bar, spec.views or EMPTY)
    if spec.sample then
        bar.sample = BindControl(bar, ToolbarButton(bar, spec.sample.label or "Sample", KIND_SAMPLE, true))
        ControlTip(bar.sample, spec.sample.label or "Sample", spec.sample.tip)
    end
    for index = #(spec.actions or EMPTY), 1, -1 do
        local action = spec.actions[index]
        if action.moveMeta and P.MoveToolbar(action.label) then
            local function Enabled() return OwnReason(action.state) == nil end
            bar.actions[action.id] = P.BindMoveToolbar(spec.page, parent, action.label, action.run, Enabled, action.moveMeta(), action.shown)
            table.remove(spec.actions, index)
        end
    end
    for _, action in ipairs(spec.actions or EMPTY) do
        local button = BuildToolbarAction(bar, action)
        bar.actions[action.id] = button
        if button and action.moveMeta and P.M.RegisterControlMetadata then
            P.M.RegisterControlMetadata(button, action.moveMeta(), action.label, "button")
        end
    end
    WatchShown(bar)
    -- A menu zoom changes the width the captions need: the row measures its buttons again.
    P.MenuWorkspace.TrackZoomLayout(bar, function() bar:Layout() end)
    return bar
end
