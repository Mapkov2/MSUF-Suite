local _, P = ...
-- Parts list next to the preview. Switches write the profile, eyes affect the sample.
-- Left click selects, right click opens settings, Shift toggles a movable selection
-- on models with ToggleSelection, IsMarked and SelectionHelp.
-- The preview (ui) exposes ui:LayerOn(key) for enabled state and ui:LayerActive(key) for visibility.
-- List.Build adds ui.elementPanel (the frame with readable fields) and ui.layerButtons
-- (the preview squares refreshed by the owner on paint).
-- Layout builds visible rows first. panel.queue builds the rest over subsequent frames.
-- Search, jumps and keyboard navigation can call List.BuildRest to build all rows immediately.
--
-- model: the owner's data and rules, all functions take (ui, def) unless noted.
--   GROUPS { id, title }, LIST { key, group, locked?, presence?, parent? }.
--   Optional HEADER_LAYERS[groupId] = layer key, GROUP_BUTTONS[groupId] =
--   { label, open(ui, button), available(ui, button), always?, style(button)? }.
--   SEARCH = mod.search.List() reuses each part's row by def.key (ElementListSearch).
--   Applies, Presence (key, on, rule), On (active, hiddenBy), Blocker, Locked,
--   Current(ui), Inspect(ui, def, show), SetPresence(ui, def, on),
--   ReasonText(blocker) -- what keeps an element off. A row's paint reads
--   Presence once and passes its key, on, rule to On and Locked after def (a
--   nil key: they read Presence themselves). Optional Control(def):
--   "switch", "lock" or nil, the row's control with options.switches
--   (default: def.locked shows a lock, def.presence a switch).
--   Optional Label(def): the row's name (default: the layer's label), read
--   again on every layout (a name that follows the data, "Place 2 · Clock").
--   Optional RightClickDiffers(ui, def) -> bool: whether a right click does more than a left
--   click (default: it does); the row's hint (texts.rowHelp) and the click ask it when used.
--   Optional GLOBAL = { key, part, presence }: the pinned row gets the part's switch when
--   presence is set (options.switches; the model's Presence/Locked/SetPresence take this def).
--   Layer(key) -> { label, color }, LayerBlocked(ui, key) (the setting that
--   keeps the layer off), LayerToggle(ui, key), LayerSet(ui, key, shown),
--   OpenLayer(ui, key, setting) (settings of the layer or of that setting),
--   Register(widget, id, label) (search and command identity).
-- model.OPTIONS (optional, all off unless the page turns them on): the list of them is in Menu/ElementListOptions.lua.
-- panel.foldState is the page's menu state (options.fold).
-- texts (English; translated here): title, rowHelp, eyeHelp, presenceTitle,
--   presenceHelp, offTitle (the group of elements that are off), summary
--   ("%d ..." with the count shown), followed (a row whose switch is not
--   this owner's), global (the pinned row), globalHelp, filterAll and
--   filterOn ({ title, help } of the filter's two parts).
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
-- Every region joins MSUF's pixel-perfect layout.
local PixelLayoutRegion = P.Suite.PixelLayoutRegion
local List = {}
P.ElementList = List
-- Every list draws MSUF 8.0's unit editor list (MSUF_Menu2_EditorShellPanels.lua): 24-unit rows, their names LEFT units
-- in, the 30-unit group heading of List.HeadingLook (Menu/ElementListOptions.lua).
local ROW, HEADER, TITLE, PAD, SQUARE, SEARCH, INDENT, LEFT, SUB = 24, 30, 28, 6, 12, 24, 12, 13, 14
List.ROW, List.ROW_LEFT = ROW, LEFT
-- The gap between the list's scrolling area and the panel's bottom edge (the search footer sits in it).
List.BOTTOM = 4
local GRAY = { 0.6, 0.6, 0.6 }
local NONE = {}
local ROWS_PER_FRAME = 25
local function Accent() return T.colors.accent or T.colors.coreGlow or T.colors.text end
List.Accent = Accent
-- A row's name: the model's Label(def), else the layer's label, the def's or its key.
local function RowLabel(model, def)
    local own = model.Label
    local label = own and own(def)
    if label then return label end
    local layerOf = model.Layer
    local layer = layerOf and layerOf(def.key)
    return layer and layer.label or def.label or def.key
end
-- A row's name again after its model Label changed (a name that follows the data or the scope).
function List.Rename(panel, row)
    local def = row.def or panel.model.GLOBAL
    local label = def and RowLabel(panel.model, def)
    if not label or label == row.label then return end
    row.label = label
    P.SetTranslatedText(row.text, Tr(row.global and panel.texts.shortGlobal or label))
end
-- The preview square: filled while the element is on in the preview.
local function Eye(panel, parent, key)
    local ui, model, texts = panel.ui, panel.model, panel.texts
    local layer = model.Layer(key)
    local color = layer and layer.color or GRAY
    local eye = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    eye:SetSize(SQUARE + 6, SQUARE + 6)
    local frame = eye:CreateTexture(nil, "BORDER")
    frame:SetPoint("CENTER")
    frame:SetSize(SQUARE, SQUARE)
    frame:SetColorTexture(color[1], color[2], color[3], 1)
    local hollow = eye:CreateTexture(nil, "ARTWORK")
    hollow:SetPoint("CENTER")
    hollow:SetSize(SQUARE - 2, SQUARE - 2)
    hollow:SetColorTexture(0.05, 0.06, 0.08, 1)
    eye.layerKey, eye.hollow = key, hollow
    function eye:Refresh()
        local blocked = model.LayerBlocked(ui, key)
        self.hollow:SetShown(not ui:LayerOn(key))
        self:SetAlpha(blocked and 0.45 or (ui:LayerActive(key) and 1 or 0.7))
    end
    P.PreviewInteraction.BindLayerClick(eye, function() return model.LayerToggle(ui, key) end, function(setting)
        if P.Combat() then return end
        return model.OpenLayer(ui, key, setting)
    end, function() return model.LayerBlocked(ui, key) end)
    HM.SetCommandAction(eye, { kind = "toggle", historyMode = "none",
        get = function() return model.LayerBlocked(ui, key) == nil and ui:LayerOn(key) end,
        set = function(desired)
            if model.LayerBlocked(ui, key) or P.Combat() then return false end
            model.LayerSet(ui, key, desired == true)
            return ui:LayerOn(key) == (desired == true)
        end })
    local label = RowLabel(model, { key = key })
    if M.AddTooltip then M.AddTooltip(eye, label, texts.eyeHelp, { hook = true }) end
    model.Register(eye, "layer." .. key, Tr("%s preview layer"):format(Tr(label)))
    return eye
end
function List.TogglePresence(panel, def)
    local ui, model = panel.ui, panel.model
    if P.Combat() then return false end
    local key, on = model.Presence(ui, def)
    if not key or model.Locked(ui, def) ~= nil then return false end
    return model.SetPresence(ui, def, not on)
end

local function ActionButton(panel, row, def)
    local texts = panel.texts
    local button = T.Button(row, "-", 18, 18)
    button:SetPoint("RIGHT", row, "RIGHT", -PAD, 0)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function()
        local key, on = panel.model.Presence(panel.ui, def)
        if key then panel.model.SetPresence(panel.ui, def, not on) end
    end)
    if M.AddTooltip then M.AddTooltip(button, texts.presenceTitle, texts.presenceHelp, { hook = true }) end
    return button
end

-- The keyboard holder takes the list's keys after a row click.
function List.FocusKeys(panel)
    local sink = panel.keys
    if sink and not P.Combat() then sink:SetFocus() end
end

function List.RowMarks(row)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(row)
    hover:SetColorTexture(1, 1, 1, 0.06)
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints(row)
    -- The preview's hover marks its row (List.Link).
    row.linked = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.linked:SetAllPoints(row)
    row.linked:SetColorTexture(1, 1, 1, 0.07)
    row.linked:Hide()
end

local function BindRowHover(panel, row, def)
    local model = panel.model
    if not model.Hover then return end
    row:HookScript("OnEnter", function() model.Hover(panel.ui, def, true) end)
    row:HookScript("OnLeave", function() model.Hover(panel.ui, def, false) end)
end

function List.ControlKind(model, def)
    if model.Control then return model.Control(def) end
    return def.locked and "lock" or def.presence and "switch" or nil
end

local function RowControls(panel, row, def)
    if not panel.options.switches then
        row.action = ActionButton(panel, row, def)
        return row.action
    end
    local kind = List.ControlKind(panel.model, def)
    if kind == "lock" then
        row.lock = List.Lock(row)
    elseif kind == "switch" then
        row.switch = List.Switch(panel, row, def)
    end
    return row.action or row.switch or row.lock
end

-- Asked by the right click and the row's tooltip only, never by a paint.
local function RightClickDiffers(panel, def)
    local differs = panel.model.RightClickDiffers
    return differs == nil or differs(panel.ui, def) == true
end

local function Row(panel, def)
    local ui, model, texts, options = panel.ui, panel.model, panel.texts, panel.options
    local label = RowLabel(model, def)
    local row = PixelLayoutRegion(CreateFrame("Button", nil, panel.content))
    row.baseHeight = T.editorType and (def.rowHeight or (def.quiet and 52 or 42)) or ROW
    row:SetHeight(row.baseHeight)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.def, row.label = def, label
    List.RowMarks(row)
    -- A row built while the preview hovers its element carries the mark (List.Link).
    if panel.linkedDef == def then row.linked:Show() end
    row.indent = options.indent and def.parent and INDENT or 0
    if not options.noEye then
        row.eye = Eye(panel, row, def.key)
        row.eye:SetPoint("LEFT", row, "LEFT", PAD - 3 + row.indent, 0)
    end
    local right = RowControls(panel, row, def)
    row.status = T.Font(row, "GameFontDisableSmall", "", T.colors.muted)
    row.status:SetJustifyH("RIGHT")
    row.status:SetWordWrap(true)
    row.status:SetNonSpaceWrap(true)
    row.status:SetMaxLines(2)
    row.text = T.Font(row, "GameFontNormal", label, T.colors.text, T.EditorRole("editorLabel", options.titleRole or "body"))
    local leftInset = row.eye and PAD - 3 + row.eye:GetWidth() + 4 or LEFT
    row.labelLeft = leftInset + row.indent
    row.labelInset = row.labelLeft + 8
    row.rightControl = right
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    row.text:SetNonSpaceWrap(true)
    row.text:SetMaxLines(2)
    List.RowDetail(row, def, ROW, SUB)
    row:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if not P.Combat() and RightClickDiffers(panel, def) then
                HM.PlayMenuClickSound()
                model.OpenLayer(ui, def.key)
            end
            return
        end
        HM.PlayMenuClickSound()
        if panel.query then return List.PickPart(panel, row) end
        if model.ToggleSelection and IsShiftKeyDown() and model.ToggleSelection(ui, def) then
            List.Blur(panel) -- Give the arrow keys to the selection in the preview.
            return
        end
        model.Inspect(ui, def, true)
        List.FocusKeys(panel)
    end)
    BindRowHover(panel, row, def)
    List.ReleaseKeys(panel, row)
    List.BindDrag(panel, row, def)
    if M.AddTooltip and (model.ChangeHelp or row.detail or not def.quiet) then
        M.AddTooltip(row, function() return Tr(row.label) end, function(self)
            if self.lock and self.lock:IsShown() then return self.reason or Tr("This part cannot be switched off.") end
            local help = RightClickDiffers(panel, def) and Tr(texts.rowHelp) or nil
            if self.detail then help = help and self.detail .. "\n" .. help or self.detail end
            if self.changedKeys then
                local changes = model.ChangeHelp(self.changedKeys)
                help = help and changes .. "\n\n" .. help or changes
            end
            local drag = List.DragHelp(panel, def)
            if drag then help = help and (help .. "\n" .. drag) or drag end
            local hint = model.SelectionHelp and model.SelectionHelp(ui, def)
            if hint then help = help and (help .. "\n" .. hint) or hint end
            if not self.reason then return help or "" end
            return help and help .. "\n\n" .. self.reason or self.reason
        end, { hook = true })
    end
    return row
end

-- toggle: the off group's disclosure (arrow); fold: a group that folds its rows (options.fold, List.FoldHeader). The
-- title in the accordion title color, the caret, the rule under them and the count: List.HeadingLook.

local function CountHelp(header)
    if (header.count:GetText() or ""):find("/", 1, true) then return Tr("Enabled parts out of all parts in this group.") end
end

local function HeaderTipTitle(header)
    if header.fold then return header.folded and Tr("Expand") or Tr("Collapse") end
    return Tr("Enabled parts")
end

local function Header(content, title, toggle, fold)
    local header = List.Heading(content, title, toggle or fold)
    if toggle then
        -- A disclosure arrow, like the menu's own collapsible sections.
        header.arrow = header:CreateTexture(nil, "ARTWORK")
        header.arrow:SetSize(10, 10)
        header:SetScript("OnClick", function(self, button)
            toggle(self, button)
            HM.PlayMenuClickSound()
        end)
        HM.SkipHistoryCheckpoint(header)
    end
    if M.AddTooltip then
        header:EnableMouse(true)
        M.AddTooltip(header, HeaderTipTitle, CountHelp, {
            hook = true, enabled = function(self) return self.fold ~= nil or CountHelp(self) ~= nil end,
        })
    end
    if fold then List.FoldHeader(header, fold) end
    List.HeadingLook(header)
    header.title:SetJustifyH("LEFT")
    header.title:SetWordWrap(true)
    header.title:SetNonSpaceWrap(true)
    header.title:SetMaxLines(2)
    return header
end

function List.PaintSelection(panel, row, selected, active)
    selected, active = selected == true, (active and panel.wholeOn ~= false) and true or false
    local accent = Accent()
    local ar, ag, ab, aa = accent[1], accent[2], accent[3], selected and 0.28 or 0
    if row._selR ~= ar or row._selG ~= ag or row._selB ~= ab or row._selA ~= aa then
        row._selR, row._selG, row._selB, row._selA = ar, ag, ab, aa
        row.selected:SetColorTexture(ar, ag, ab, aa)
        List.SelectionStripe(row, ar, ag, ab, selected)
    end
    local readable = active or row.readable
    local color, hostNS = readable and T.colors.text or T.colors.muted, P.Suite.HostBridge.Namespace()
    local cr, cg, cb, alpha = color[1], color[2], color[3], readable and 1 or row.def and row.def.quiet and 0.65 or 0.88
    local menuSkin = hostNS and hostNS.MenuSkin
    local skinGen = menuSkin and menuSkin.GetAppearanceGen and menuSkin.GetAppearanceGen()
    if (menuSkin and skinGen == nil) or row._txtR ~= cr or row._txtG ~= cg or row._txtB ~= cb or row._txtSkinGen ~= skinGen then
        row._txtR, row._txtG, row._txtB, row._txtSkinGen = cr, cg, cb, skinGen
        row.text:SetTextColor(cr, cg, cb, 1)
    end
    if row._txtA ~= alpha then row._txtA = alpha row.text:SetAlpha(alpha) end
    if row.symbol and row._symbolOn ~= active then row._symbolOn = active row.symbol:SetAlpha(active and 1 or 0.45) end
    List.FocusRing(panel, row, selected)
end

-- The switch side of a row: -/+ (default) or the always-visible switch.
local function PaintControls(panel, row, presenceKey, on, rule, active, other)
    local ui, model, def = panel.ui, panel.model, row.def
    if row.switch then
        local showSwitch = presenceKey ~= nil
        if row.switch:IsShown() ~= showSwitch then row.switch:SetShown(showSwitch) end
        if presenceKey then
            local locked = model.Locked(ui, def, presenceKey, on, rule)
            List.PaintSwitch(row.switch, on == true, locked == nil)
            row.switch.reason = type(locked) == "string" and locked or nil
        end
        local blocked = showSwitch and row.switch.reason ~= nil
        if blocked and not row.switchLock then
            row.switchLock = List.Lock(row)
            row.switchLock:ClearAllPoints()
            row.switchLock:SetPoint("RIGHT", row.switch, "LEFT", -3, 0)
        end
        if row.switchLock and row.switchLock:IsShown() ~= blocked then row.switchLock:SetShown(blocked) end
    elseif row.action then
        -- "+" only where this switch alone keeps it off: a write behind another
        -- setting would change nothing visible and lose its way back.
        local showAction = presenceKey ~= nil and not def.locked and (active or not on and not other)
        if row.action:IsShown() ~= showAction then row.action:SetShown(showAction) end
        if presenceKey then
            P.SetButtonText(row.action, on and "-" or "+")
            row.action:SetEnabled(model.Locked(ui, def, presenceKey, on, rule) == nil)
        end
    end
end

-- The status word on the right of a row: Hidden (the preview square), Not in
-- sample or the followed text (a switch that is not this owner's). A row held
-- off by another setting says nothing here: it is dimmed, and its tooltip and
-- the inspector (when selected) name the setting.
local function StatusText(panel, row, presenceKey, active)
    local ui, texts, key = panel.ui, panel.texts, row.def.key
    if row.eye and not ui:LayerOn(key) then return Tr("Hidden") end
    if row.eye and active and not ui:LayerActive(key) then return Tr("Not in sample") end
    if presenceKey == nil and (row.switch or row.action and row.def.presence) and panel.model.PresenceLabel then
        return panel.model.PresenceLabel(ui, row.def)
    end
    return ""
end

local function MarkChanges(row, keys)
    row.changedKeys = keys
    if (keys ~= nil) == (row.hasDot == true) then return end
    if not row.dot then
        row.dot = row:CreateTexture(nil, "OVERLAY")
        row.dot:SetSize(6, 6)
        row.dot:SetColorTexture(1, 0.79, 0.23, 1)
    end
    row.hasDot = keys ~= nil
    row.dot:SetShown(row.hasDot)
    row.labelInset = row.labelInset + (row.hasDot and 11 or -11)
end

-- A row is on only while the element shows (model.On). Returns whether it is on.
local function RowState(panel, row)
    local ui, model = panel.ui, panel.model
    local def = row.def
    List.Rename(panel, row)
    local presenceKey, on, rule = model.Presence(ui, def)
    local active, hiddenBy = model.On(ui, def, presenceKey, on, rule)
    local other = presenceKey ~= nil and not on and model.Blocker(ui, def)
    if other == presenceKey then other = nil end
    PaintControls(panel, row, presenceKey, on, rule, active, other)
    local blocker = not active and (other or hiddenBy ~= presenceKey and (hiddenBy or true))
    row.reason = blocker and model.ReasonText(blocker) or presenceKey and row.switch and row.switch.reason or nil
    row.readable = not blocker and not def.dim and presenceKey and row.switch and row.switch.enabled
    local nextStatus, shared = StatusText(panel, row, presenceKey, active)
    nextStatus = nextStatus or ""
    if shared then nextStatus = nextStatus .. " ›" end
    if shared or row.shared then
        local color = shared and Accent() or T.colors.muted
        row.status:SetTextColor(color[1], color[2], color[3], 1)
        row.shared = shared
    end
    if model.Changes then MarkChanges(row, panel.changes and panel.changes[def.home or def.part]) end
    if row._lastStatusText ~= nextStatus then row._lastStatusText = nextStatus P.SetTranslatedText(row.status, nextStatus) end
    local marked = model.IsMarked and model.IsMarked(ui, def)
    List.PaintSelection(panel, row, model.Current(ui) == def or marked, active)
    if row.eye then row.eye:Refresh() end
    return active
end
List.RowState = RowState

-- Whether a part is on: its row's paint, or the model's answer for a row still queued.
local function Active(panel, row, def)
    if row then return RowState(panel, row) end
    return (panel.model.On(panel.ui, def))
end

-- A row joins the panel's lookups. The last one ends the queue and puts the rows in the model's order, as one
-- build of them all left them.
local function BuildRow(panel, def)
    local row = Row(panel, def)
    local rows, byKey, list = panel.rows, panel.rowByKey, panel.model.LIST
    rows[#rows + 1], byKey[def.key] = row, row
    if row.eye then panel.ui.layerButtons[#panel.ui.layerButtons + 1] = row.eye end
    if #rows == #list then
        panel.queue:Hide()
        for index, each in ipairs(list) do rows[index] = byKey[each.key] end
    end
    return row
end

-- Builds up to `limit` of the rows still queued, in the model's order. Returns how many it built.
local function BuildQueued(panel, limit)
    local built = 0
    for _, def in ipairs(panel.model.LIST) do
        if built >= limit then break end
        if not panel.rowByKey[def.key] then
            BuildRow(panel, def)
            built = built + 1
        end
    end
    return built
end

-- Every row still queued, built now (a layout follows: the caller's). True when it built any.
function List.BuildRest(panel)
    return panel.queue:IsShown() and BuildQueued(panel, math.huge) > 0
end

-- The queue's frame (a child of the list: it pauses while the page is away); the frame that ends it lays the
-- whole list out.
local function NextRows(queue)
    if P.Combat() then return end
    -- A frame shown in the click may update within that frame: the queue starts with the next one.
    if GetTime() == queue.since then return end
    local panel = queue:GetParent()
    if BuildQueued(panel, ROWS_PER_FRAME) == 0 then queue:Hide() end
    if not queue:IsShown() then List.Layout(panel) end
end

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

-- Lower case for the search, the accented Latin and Cyrillic capitals too
-- (string.lower folds ASCII only).
function List.Fold(text)
    text = text:lower():gsub("\195([\128-\158])", function(c)
        local byte = c:byte()
        if byte ~= 151 then return "\195" .. string.char(byte + 32) end
    end)
    text = text:gsub("\208\129", "\209\145"):gsub("\208([\144-\175])", function(c)
        local byte = c:byte()
        if byte < 160 then return "\208" .. string.char(byte + 32) end
        return "\209" .. string.char(byte - 32)
    end)
    return text
end

function List.Scroll(panel, offset, keepMotion) P.BasicsPanel.Scroll(panel, offset, keepMotion) end

local function Listed(panel, row)
    local order = panel.order
    order[#order + 1] = row
end

-- A part in an open group takes its room in the view (panel.room, List.Layout): its group's header above the first
-- one, then at least a row. A queued part builds its row while room is left; past that its place stays a gap.
local function TakeRoom(panel, row, def, first)
    if first then panel.room = panel.room - HEADER end
    -- The followed row scrolls into view after the layout: the rows that can show below it build too.
    if def == panel.followDef then panel.room = panel.view end
    if not row and panel.room > 0 then row = BuildRow(panel, def) end
    panel.room = panel.room - ROW
    return row
end

-- options.dimOff: every row in place (the On filter hides the off ones). A
-- folded group (options.fold) still counts its rows. row.slot: the rows the
-- keys reach before this one (the keys step from a row left out there). A queued part (none under the On filter:
-- List.Layout builds them all) is listed whatever its state: its room comes first, then its paint or the model's count.
local function CollectRows(panel, group, folded)
    local ui, model = panel.ui, panel.model
    local on, total, gaps, shown = 0, 0, 0, 0
    for _, def in ipairs(panel.groupDefs[group.id]) do
        local applies = model.Applies(ui, def)
        local open = applies and not folded
        local row = panel.rowByKey[def.key]
        if open then
            row = TakeRoom(panel, row, def, shown == 0)
            shown = shown + 1
        end
        local active = applies and Active(panel, row, def)
        if applies then total = total + 1 end
        if active then on = on + 1 end
        if row then row.slot = #panel.order end
        if not (open and (active or not panel.onlyOn)) then
            if row then row:Hide() end
        elseif row then
            Listed(panel, row)
        else
            gaps = gaps + 1
        end
    end
    return on, total, panel.onlyOn and on or total, gaps
end

-- Default: the rows that are on in place, the rest collected in `off` (each
-- row builds with its group's first layout: only the dimOff list waits).
local function SplitRows(panel, group, off, folded)
    local ui, model = panel.ui, panel.model
    local shown, total = 0, 0
    for _, def in ipairs(panel.groupDefs[group.id]) do
        local row = panel.rowByKey[def.key] or BuildRow(panel, def)
        row.slot = #panel.order
        if model.Applies(ui, def) then
            total = total + 1
            if not RowState(panel, row) and not def.locked then
                off[#off + 1] = row
            elseif folded then
                shown = shown + 1
                row:Hide()
            else
                shown = shown + 1
                Listed(panel, row)
            end
        else
            row:Hide()
        end
    end
    return shown, total, total, 0
end

-- One group: its header, its rows and the group's button while one of its
-- elements is selected. Returns the next y and how many rows are on.
local function LayoutGroup(panel, group, y, width, off)
    local model = panel.model
    local header = panel.headers[group.id]
    local button = panel.positions[group.id]
    local firstRow = #panel.order + 1
    local folded = List.Folded(panel, group.id)
    local on, total, listed, gaps
    if panel.options.dimOff then
        on, total, listed, gaps = CollectRows(panel, group, folded)
    else
        on, total, listed, gaps = SplitRows(panel, group, off, folded)
    end
    if button then
        local spec, selected = model.GROUP_BUTTONS[group.id], model.Current(panel.ui)
        button:SetShown(not folded and total > 0 and (spec.always or selected and selected.group == group.id)
            and spec.available(panel.ui, button))
    end
    if total == 0 or listed == 0 then
        header:Hide()
        return y, on
    end
    -- group.bare: no heading (a homes page's list); group.caption: a heading without a count.
    local countText = total > 1 and not group.caption and (on .. "/" .. total) or ""
    if header._lastCountText ~= countText then header._lastCountText = countText header.count:SetText(countText) end
    if group.bare then header:Hide() else y = List.Place(header, panel.content, y, width) end
    if header.fold then List.PaintFold(header, folded, panel, group.id) end
    for i = firstRow, #panel.order do
        y = List.Place(panel.order[i], panel.content, y, width)
    end
    -- The queued rows (below the view): one row high each until the queue lays the list out.
    y = y + gaps * ROW
    if button and button:IsShown() then y = List.Place(button, panel.content, y, width) end
    if on == 0 and not panel.options.dimOff then y = y + 4 end
    return y, on
end

-- The elements that are off, under their own group: closed by default so the list stays short.
local function LayoutOff(panel, off, y, width)
    local header = panel.offHeader
    if not header then return y end
    header:SetShown(#off > 0)
    if #off == 0 then return y end
    local open, countText = panel.offOpen, tostring(#off)
    if header._lastCountText ~= countText then header._lastCountText = countText header.count:SetText(countText) end
    y = List.Place(header, panel.content, y + 6, width)
    local arrow = header.arrow
    if arrow then arrow:SetShown(P.Suite.HostBridge.MenuArrow(arrow, open, "nav") == true) end
    for _, row in ipairs(off) do
        row.slot = #panel.order
        if open then
            y = List.Place(row, panel.content, y, width)
            Listed(panel, row)
        else
            row:Hide()
        end
    end
    return y
end

local function ClearOrder(panel)
    local order = panel.order
    for index = #order, 1, -1 do order[index] = nil end
end

-- The room (px) this layout builds rows in, from `y` (under the pinned row): to the view's bottom edge (rows and headers
-- count their least height, so a row past it cannot show), or unbounded up to the followed row (then panel.view). All
-- rows build for the On filter (it lists a part by its state) and for a clip lower than one row (no settled height).
local function Window(panel, y)
    local seen = panel.clip:GetHeight() or 0
    if panel.onlyOn or seen < ROW then List.BuildRest(panel) end
    panel.view = seen
    panel.room = panel.followDef and math.huge or (panel.offset or 0) + seen - y
end

-- Lays the rows out for the sample shown (or search results while panel.query holds text).
function List.Layout(panel)
    local width = panel.clip:GetWidth() or 0
    if width < 1 then width = (panel:GetWidth() or 0) - 2 end
    if width < 1 then return end
    panel.laidClipWidth = width
    ClearOrder(panel)
    local off, onCount = panel.offRows, 0
    for index = #off, 1, -1 do off[index] = nil end
    List.FollowSelection(panel)
    panel.changes = not panel.query and panel.model.Changes and panel.model.Changes() or nil
    if panel.model.BackLink then panel.model.BackLink(panel) end
    if panel.query then
        -- The results show the list's own rows (by def.key): the queued ones build first.
        List.BuildRest(panel)
        return List.LayoutResults(panel, width)
    end
    List.LeaveResults(panel)
    local y = List.LayoutGlobal(panel, width)
    Window(panel, y)
    for _, group in ipairs(panel.model.GROUPS) do
        local on
        y, on = LayoutGroup(panel, group, y, width, off)
        onCount = onCount + on
    end
    y = LayoutOff(panel, off, y, width)
    -- model.Title(ui) (a homes page): the heading names the shown tab, the search field "Find in" it, no count.
    local title = panel.model.Title and panel.model.Title(panel.ui)
    if title and panel.titleShown ~= title then
        panel.titleShown = title
        P.SetTranslatedText(panel.title, title)
        if panel.find then P.SetTranslatedText(panel.find.hint, Tr("Find in %s"):format(title)) end
        panel.summary:Hide()
    elseif panel.texts.summary and panel.summary:IsShown() then
        P.SetTranslatedText(panel.summary, Tr(panel.texts.summary):format(onCount))
    end
    panel.contentHeight = y
    List.Scroll(panel, panel.offset or 0, true)
    if panel.followDef then List.ShowFollowed(panel) end
end

-- The clipped, scrolling area of a panel, `top` px under its top edge.
function List.BuildClip(panel, top)
    P.BasicsPanel.AttachScroll(panel)
    panel.clip:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -top)
    panel.clip:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, List.BOTTOM)
    panel.clip:HookScript("OnSizeChanged", function(clip)
        if panel:IsVisible() and (clip:GetWidth() or 0) >= 1 and panel.laidClipWidth ~= clip:GetWidth() then (panel.relayout or List.Layout)(panel) end
    end)
end

-- The panel's frame: chrome, heading, count and the clipped, scrolling area.
local function BuildFrame(panel)
    local options, texts = panel.options, panel.texts
    P.BasicsPanel.Surface(panel)
    panel.title = T.Font(panel, "GameFontNormal", texts.title or "Elements", T.colors.text, T.EditorRole("editorTitle", "card"))
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + 2, -8)
    -- A long tab name (a homes page's title) ends at the column's edge, not over the inspector.
    panel.title:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - 2, -8)
    panel.title:SetJustifyH("LEFT")
    panel.title:SetWordWrap(false)
    panel.summary = T.Font(panel, "GameFontDisableSmall", "", T.colors.muted)
    panel.summary:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - 2, -10)
    local titleHeight = T.editorType and 42 or TITLE
    local top = titleHeight
    if options.filter then
        panel.summary:Hide()
        List.BuildFilter(panel)
    end
    if panel.model.SEARCH then
        List.BuildSearch(panel, titleHeight, SEARCH)
        top = titleHeight + SEARCH + 6
    end
    if options.keyboard then List.BuildKeys(panel) end
    if options.fold then List.BuildFold(panel) end
    List.BuildClip(panel, top)
end

local function FitCaption(header, free, natural)
    local start = math.ceil(natural) + 8
    header.line:SetShown(start < free)
    if start < free then
        header.line:SetPoint("LEFT", header.title, "LEFT", start, 0)
        header.line:SetWidth(free - start)
    end
end

-- Section labels are passive. The muted explanation for dimmed homes keeps its own style.
local function StyleSection(header, title)
    local color, locale = Accent(), GetLocale()
    header:EnableMouse(false)
    header.baseHeight, header.labelInset, header.fitCaption = 24, 16, FitCaption
    header.title:ClearAllPoints()
    header.title:SetPoint("LEFT", header, "LEFT", 8, 0)
    T.ApplyMenuFont(header.title, nil, "control")
    -- Core shortens some English settings labels (e.g. Indicators to Icons).
    if locale == "enUS" or locale == "enGB" then P.SetTranslatedText(header.title, title) end
    header.title:SetTextColor(color[1], color[2], color[3], 1)
    header.line:ClearAllPoints()
    header.line:SetHeight(2)
    header.line:SetColorTexture(color[1], color[2], color[3], 0.22)
end

-- A group's header, and its own button where the model has one.
local function BuildGroup(panel, group)
    local ui, buttons = panel.ui, panel.model.GROUP_BUTTONS
    local fold = panel.options.fold and function() List.ToggleFold(panel, group.id) end
    panel.headers[group.id] = Header(panel.content, group.title, nil, fold)
    if group.section then
        StyleSection(panel.headers[group.id], group.title)
    elseif group.caption then
        local title, muted = panel.headers[group.id].title, T.colors.muted
        T.ApplyMenuFont(title, nil, "body")
        title:SetTextColor(muted[1], muted[2], muted[3], 1)
    end
    panel.groupDefs[group.id] = {}
    local spec = buttons and buttons[group.id]
    if not spec then return end
    local button = T.Button(panel.content, spec.label, 100, 22)
    if spec.style then spec.style(button) end
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function() spec.open(ui, button) end)
    panel.model.Register(button, "position." .. group.id, spec.label)
    panel.positions[group.id] = button
end

local function BuildExtras(panel)
    local ui, model, texts, options = panel.ui, panel.model, panel.texts, panel.options
    if not options.dimOff then
        panel.offHeader = Header(panel.content, texts.offTitle, function()
            panel.offOpen = not panel.offOpen
            List.Layout(panel)
        end)
    end
    if options.global then panel.globalRow = List.GlobalRow(panel) end
    -- A group's header can carry a layer's preview square of its own.
    for _, group in ipairs(model.GROUPS) do
        local key = not options.noEye and model.HEADER_LAYERS and model.HEADER_LAYERS[group.id]
        if key then
            local header = panel.headers[group.id]
            local eye = Eye(panel, header, key)
            eye:SetPoint("RIGHT", header.count, "LEFT", -4, 0)
            ui.layerButtons[#ui.layerButtons + 1] = eye
        end
    end
end

-- Builds the list in `parent` for the preview `ui`.
function List.Build(parent, ui, model, texts)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    ui.elementPanel = panel
    panel.ui, panel.model, panel.texts = ui, model, texts
    panel.options = model.OPTIONS or NONE
    panel.order, panel.offRows = {}, {}
    BuildFrame(panel)
    panel.headers, panel.groupDefs, panel.rows, panel.rowByKey = {}, {}, {}, {}
    panel.positions = {}
    ui.layerButtons = {}
    for _, group in ipairs(model.GROUPS) do BuildGroup(panel, group) end
    for _, def in ipairs(model.LIST) do
        local defs = panel.groupDefs[def.group]
        defs[#defs + 1] = def
    end
    BuildExtras(panel)
    -- The rows wait for the layouts and this queue (see the top of this file).
    local queue = CreateFrame("Frame", nil, panel)
    queue.since = GetTime()
    queue:SetScript("OnUpdate", NextRows)
    queue:SetScript("OnShow", function(self) self.since = GetTime() end)
    queue:SetShown(#model.LIST > 0)
    panel.queue = queue
    return panel
end
