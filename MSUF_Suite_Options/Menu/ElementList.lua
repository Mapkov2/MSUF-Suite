local _, P = ...
-- The element list beside an interactive preview (the Nameplates page's list,
-- generic): every element of the sample in its group, with the preview square
-- (shows or hides the element in the preview only) and the presence switch
-- (- takes the element off, + puts it back; a real profile write). Elements
-- that are off gather under a closed group of their own. A row click shows
-- and selects the element; a right-click opens its settings, only where the
-- model says that differs from a left click (model.RightClickDiffers). The
-- search field under the heading (model.SEARCH; Menu/ElementListSearch.lua)
-- turns the list into the matching parts, each with its matching settings.
--
-- The owner (`ui`) is the preview: ui:LayerOn(key) / ui:LayerActive(key) say
-- whether a layer is switched on and shown in the sample. List.Build adds
-- ui.elementPanel (the frame; its fields stay readable) and ui.layerButtons
-- (the preview squares, which the owner refreshes while it paints).
--
-- model: the owner's data and rules, all functions take (ui, def) unless noted.
--   GROUPS { id, title }, LIST { key, group, locked?, presence?, parent? } (presence:
--   the element has a switch, even when Presence finds none now); optional
--   HEADER_LAYERS[groupId] = layer key
--   (a preview square on that group's header) and GROUP_BUTTONS[groupId] =
--   { label, open(ui, button), available(ui) } (a button under the group
--   while one of its elements is selected). Optional SEARCH = mod.search.List()
--   (EditorSearch): the search field under the heading and its result list (the
--   results use the list's own row of a part, found by def.key = the part's key).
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
-- model.OPTIONS (optional; every option is off unless the page turns it on,
-- so the Damage Meter, Minimap and Tooltips lists keep their behaviour;
-- Menu/ElementListOptions.lua builds them):
--   switches  a visible on/off switch per row instead of -/+ (rows without a
--             presence key have none; locked rows show a lock)
--   global    pins the whole object first (texts.global; model.SelectGlobal(ui);
--             selected while model.Current(ui) returns nothing)
--   dimOff    rows that are off stay in place, dimmed (no "off" group); the
--             group header counts on/total; the inspector says why a part
--             that is on does not show (the row's tooltip names it too)
--   filter    "All | On" in the heading, a two-part switch
--   fold      a click on a group's header folds its rows, as MSUF's sidebar
--             categories (caret on the right; the count stays); per page in
--             the menu state (model.FOLD_STATE); the selected element's
--             group opens and its row scrolls into view (List.Reveal); the
--             keys skip folded rows and step on from a folded selection
--   indent    child rows (def.parent) indent under their parent
--   keyboard  Up/Down move the selection, Space switches, Enter calls
--             model.Enter(ui, def) (a hidden edit box holds the keys)
--   noEye     pattern v2: no preview squares (rows and HEADER_LAYERS); the
--             row's switch is the one truth of what shows, so the model's
--             Layer* functions are not needed and rows never read "Hidden"
--   rowHeight the row height (default 22)
--   model.Hover(ui, def, entering) runs while the pointer is over a row;
--   List.Link(panel, def) marks the row of what the preview hovers.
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
local ROW, HEADER, TITLE, PAD, SQUARE, SEARCH, INDENT = 22, 24, 28, 6, 12, 24, 12
-- The gap between the list's scrolling area and the panel's bottom edge (the search footer sits in it).
List.BOTTOM = 4
local GRAY = { 0.6, 0.6, 0.6 }
local NONE = {}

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
    hover:SetColorTexture(1, 1, 1, 0.05)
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
    row.baseHeight = options.rowHeight or ROW
    row:SetHeight(row.baseHeight)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.def, row.label = def, label
    List.RowMarks(row)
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
    row.text = T.Font(row, "GameFontHighlightSmall", label, T.colors.text)
    local leftInset = row.eye and PAD - 3 + row.eye:GetWidth() + 4 or PAD + 2
    row.labelLeft = leftInset + row.indent
    row.labelInset = row.labelLeft + 8
    row.rightControl = right
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    row.text:SetNonSpaceWrap(true)
    row.text:SetMaxLines(2)
    row:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if not P.Combat() and RightClickDiffers(panel, def) then
                model.OpenLayer(ui, def.key)
            end
            return
        end
        if panel.query then return List.PickPart(panel, row) end
        model.Inspect(ui, def, true)
        List.FocusKeys(panel)
    end)
    BindRowHover(panel, row, def)
    List.ReleaseKeys(panel, row)
    if M.AddTooltip then
        -- The right click, where it differs from a left click, and the setting that keeps the element off (RowState).
        M.AddTooltip(row, function() return Tr(row.label) end, function(self)
            if self.lock and self.lock:IsShown() then return self.reason or Tr("This part cannot be switched off.") end
            local help = RightClickDiffers(panel, def) and Tr(texts.rowHelp) or nil
            if not self.reason then return help or "" end
            return help and help .. "\n\n" .. self.reason or self.reason
        end, { hook = true })
    end
    return row
end

-- toggle: the off group's disclosure (left arrow); fold: a group that folds
-- its rows (options.fold, the caret on the right, List.FoldHeader).
-- A group header reads as MSUF's accordion header, not as one more row: a
-- quiet band with a baseline, the title in the accordion title color, the
-- count and the fold caret on the right.
local function HeaderBand(header)
    local colors = T.colors
    local band = header:CreateTexture(nil, "BACKGROUND")
    band:SetPoint("TOPLEFT", header, "TOPLEFT", 1, -2)
    band:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -1, 1)
    local tone = colors.borderSoft or colors.muted
    band:SetColorTexture(tone[1], tone[2], tone[3], 0.16)
    local line = header:CreateTexture(nil, "BORDER")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 1, 0)
    line:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -1, 0)
    line:SetColorTexture(tone[1], tone[2], tone[3], 0.55)
    header.band, header.line = band, line
end

local function CountHelp(header)
    if (header.count:GetText() or ""):find("/", 1, true) then return Tr("Enabled parts out of all parts in this group.") end
end

local function HeaderTipTitle(header)
    if header.fold then return header.folded and Tr("Expand") or Tr("Collapse") end
    return Tr("Enabled parts")
end

local function Header(content, title, toggle, fold)
    local header = CreateFrame((toggle or fold) and "Button" or "Frame", nil, content)
    header:SetHeight(HEADER)
    local titleColor = T.colors.title or T.colors.accent or T.colors.text
    header.title = T.Font(header, "GameFontNormalSmall", title, titleColor, "accordion")
    HeaderBand(header)
    local left = PAD
    if toggle then
        -- A disclosure arrow, like the menu's own collapsible sections.
        header.arrow = header:CreateTexture(nil, "ARTWORK")
        header.arrow:SetSize(10, 10)
        header.arrow:SetPoint("LEFT", header, "LEFT", PAD, -2)
        left = PAD + 14
        header:SetScript("OnClick", function(self, button)
            toggle(self, button)
            HM.PlayMenuClickSound()
        end)
        HM.SkipHistoryCheckpoint(header)
    end
    header.title:SetPoint("LEFT", header, "LEFT", left, -2)
    header.count = T.Font(header, "GameFontDisableSmall", "", T.colors.muted)
    if M.AddTooltip then
        header:EnableMouse(true)
        M.AddTooltip(header, HeaderTipTitle, CountHelp, {
            hook = true, enabled = function(self) return self.fold ~= nil or CountHelp(self) ~= nil end,
        })
    end
    if fold then
        List.FoldHeader(header, fold)
    else
        header.count:SetPoint("RIGHT", header, "RIGHT", -PAD, -2)
    end
    header.title:SetPoint("RIGHT", header.count, "LEFT", -6, 0)
    header.labelInset = left + PAD + 6 + (header.fold and header.fold:GetWidth() + 6 or 0)
    header.title:SetJustifyH("LEFT")
    header.title:SetWordWrap(true)
    header.title:SetNonSpaceWrap(true)
    header.title:SetMaxLines(2)
    header.baseHeight = HEADER
    return header
end

function List.PaintSelection(panel, row, selected, active)
    active = active and panel.wholeOn ~= false
    local accent = Accent()
    row.selected:SetColorTexture(accent[1], accent[2], accent[3], selected and 0.14 or 0)
    local color = not active and T.colors.muted or selected and accent or T.colors.text
    row.text:SetTextColor(color[1], color[2], color[3], 1)
    row.text:SetAlpha(active and 1 or 0.88)
    List.FocusRing(panel, row, selected)
end

-- The switch side of a row: -/+ (default) or the always-visible switch.
local function PaintControls(panel, row, presenceKey, on, rule, active, other)
    local ui, model, def = panel.ui, panel.model, row.def
    if row.switch then
        row.switch:SetShown(presenceKey ~= nil)
        if presenceKey then
            local locked = model.Locked(ui, def, presenceKey, on, rule)
            List.PaintSwitch(row.switch, on == true, locked == nil)
            row.switch.reason = type(locked) == "string" and locked or nil
        end
    elseif row.action then
        -- "+" only where this switch alone keeps it off: a write behind another
        -- setting would change nothing visible and lose its way back.
        row.action:SetShown(presenceKey ~= nil and not def.locked and (active or not on and not other))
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
        return panel.model.PresenceLabel(ui, row.def) or ""
    end
    return ""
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
    row.reason = blocker and model.ReasonText(blocker) or nil
    P.SetTranslatedText(row.status, StatusText(panel, row, presenceKey, active))
    List.PaintSelection(panel, row, model.Current(ui) == def, active)
    if row.eye then row.eye:Refresh() end
    return active
end
List.RowState = RowState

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
    local label, status = row.text, row.status
    local control = row.rightControl
    if control and not control:IsShown() then control = nil end
    local controlWidth = control and PAD + control:GetWidth() + (row.lock and 5 or 0) or 0
    local space = math.max(1, width - row.labelInset - controlWidth)
    local measure = label.GetUnboundedStringWidth or label.GetStringWidth
    local nameWidth, valueWidth = measure(label), measure(status)
    local stacked = valueWidth > 0 and nameWidth + valueWidth + 4 > space
    local valueSpace = stacked and space or math.min(space, valueWidth + 3)
    local nameSpace = stacked and space or math.max(1, space - (valueWidth > 0 and valueSpace + 4 or 0))
    local nameHeight = WrappedHeight(label, nameSpace)
    local valueHeight = valueWidth > 0 and WrappedHeight(status, valueSpace) or 0
    local height = math.max(row.baseHeight, 6 + (stacked and nameHeight + valueHeight or math.max(nameHeight, valueHeight)))
    label:ClearAllPoints()
    status:ClearAllPoints()
    label:SetJustifyV("TOP")
    status:SetJustifyV("TOP")
    label:SetPoint("TOPLEFT", row, "TOPLEFT", row.labelLeft, stacked and -3 or (nameHeight - height) / 2)
    status:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4 - controlWidth,
        stacked and -3 - nameHeight or (valueHeight - height) / 2)
    label:SetHeight(nameHeight)
    status:SetHeight(math.max(1, valueHeight))
    row:SetHeight(height)
end

function List.Place(region, content, y, width)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    region:SetWidth(width)
    region:Show()
    if region.labelLeft then
        PlaceValue(region, width)
    elseif region.baseHeight then
        local label = region.title or region.text
        local measure = label.GetUnboundedStringWidth or label.GetStringWidth
        local trailing = region.count
        local free = math.max(1, width - region.labelInset - (trailing and trailing:GetStringWidth() or 0))
        label:SetWidth(free)
        local height = region.baseHeight
        if measure(label) > free + 1 then
            local size = label.GetFont and select(2, label:GetFont())
            height = math.max(height, math.ceil((tonumber(size) or height - 6) * 2.5) + 6)
        end
        region:SetHeight(height)
        label:SetHeight(math.max(1, height - 6))
    end
    region.listY = y
    return y + region:GetHeight()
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

-- options.dimOff: every row in place (the On filter hides the off ones). A
-- folded group (options.fold) still counts its rows. row.slot: the rows the
-- keys reach before this one (the keys step from a row left out there).
local function CollectRows(panel, group, folded)
    local ui, model = panel.ui, panel.model
    local on, total = 0, 0
    for _, row in ipairs(panel.groupRows[group.id]) do
        row.slot = #panel.order
        if model.Applies(ui, row.def) then
            total = total + 1
            local active = RowState(panel, row)
            if active then on = on + 1 end
            if not folded and (active or not panel.onlyOn) then
                Listed(panel, row)
            else
                row:Hide()
            end
        else
            row:Hide()
        end
    end
    return on, total, panel.onlyOn and on or total
end

-- Default: the rows that are on in place, the rest collected in `off`.
local function SplitRows(panel, group, off, folded)
    local ui, model = panel.ui, panel.model
    local shown, total = 0, 0
    for _, row in ipairs(panel.groupRows[group.id]) do
        row.slot = #panel.order
        if model.Applies(ui, row.def) then
            total = total + 1
            if not RowState(panel, row) and not row.def.locked then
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
    return shown, total, total
end

-- One group: its header, its rows and the group's button while one of its
-- elements is selected. Returns the next y and how many rows are on.
local function LayoutGroup(panel, group, y, width, off)
    local model = panel.model
    local header = panel.headers[group.id]
    local button = panel.positions[group.id]
    local firstRow = #panel.order + 1
    local folded = List.Folded(panel, group.id)
    local on, total, listed
    if panel.options.dimOff then
        on, total, listed = CollectRows(panel, group, folded)
    else
        on, total, listed = SplitRows(panel, group, off, folded)
    end
    if button then
        local selected = model.Current(panel.ui)
        button:SetShown(not folded and total > 0 and selected ~= nil and selected.group == group.id
            and model.GROUP_BUTTONS[group.id].available(panel.ui))
    end
    if total == 0 or listed == 0 then
        header:Hide()
        return y, on
    end
    header.count:SetText(total > 1 and (on .. "/" .. total) or "")
    y = List.Place(header, panel.content, y, width)
    if header.fold then List.PaintFold(header, folded) end
    for i = firstRow, #panel.order do
        y = List.Place(panel.order[i], panel.content, y, width)
    end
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
    local open = panel.offOpen
    header.count:SetText(#off)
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

-- Lays the rows out for the sample shown: the rows that are on in their
-- groups, the rest under the off group (or in place, options.dimOff). While
-- the search field holds text (panel.query), the matching parts and settings
-- take the list's place (List.LayoutResults).
function List.Layout(panel)
    local width = panel.clip:GetWidth()
    if not width or width < 1 then return end
    ClearOrder(panel)
    local off, onCount = panel.offRows, 0
    for index = #off, 1, -1 do off[index] = nil end
    List.FollowSelection(panel)
    if panel.query then return List.LayoutResults(panel, width) end
    List.LeaveResults(panel)
    local y = List.LayoutGlobal(panel, width)
    for _, group in ipairs(panel.model.GROUPS) do
        local on
        y, on = LayoutGroup(panel, group, y, width, off)
        onCount = onCount + on
    end
    y = LayoutOff(panel, off, y, width)
    if panel.texts.summary and panel.summary:IsShown() then
        P.SetTranslatedText(panel.summary, Tr(panel.texts.summary):format(onCount))
    end
    panel.contentHeight = y
    List.Scroll(panel, panel.offset or 0, true)
    if panel.followRow then List.ShowFollowed(panel) end
end

-- The clipped, scrolling area of a panel, `top` px under its top edge (the parts list; the page search's results).
function List.BuildClip(panel, top)
    P.BasicsPanel.AttachScroll(panel)
    panel.clip:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -top)
    panel.clip:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, List.BOTTOM)
end

-- The panel's frame: chrome, heading, count and the clipped, scrolling area.
local function BuildFrame(panel)
    local options, texts = panel.options, panel.texts
    P.BasicsPanel.Surface(panel)
    panel.title = T.Font(panel, "GameFontNormal", texts.title or "Elements", T.colors.text, "card")
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + 2, -8)
    panel.summary = T.Font(panel, "GameFontDisableSmall", "", T.colors.muted)
    panel.summary:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - 2, -10)
    local top = TITLE
    if options.filter then
        panel.summary:Hide()
        List.BuildFilter(panel)
    end
    if panel.model.SEARCH then
        List.BuildSearch(panel, TITLE, SEARCH)
        top = TITLE + SEARCH + 6
    end
    if options.keyboard then List.BuildKeys(panel) end
    if options.fold then List.BuildFold(panel) end
    List.BuildClip(panel, top)
end

-- A group's header, and its own button where the model has one.
local function BuildGroup(panel, group)
    local ui, buttons = panel.ui, panel.model.GROUP_BUTTONS
    local fold = panel.options.fold and function() List.ToggleFold(panel, group.id) end
    panel.headers[group.id] = Header(panel.content, group.title, nil, fold)
    panel.groupRows[group.id] = {}
    local spec = buttons and buttons[group.id]
    if not spec then return end
    local button = T.Button(panel.content, spec.label, 100, ROW)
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

-- Builds the list in `parent` for the preview `ui`; see the top of this file
-- for the model, its options and the texts.
function List.Build(parent, ui, model, texts)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    ui.elementPanel = panel
    panel.ui, panel.model, panel.texts = ui, model, texts
    panel.options = model.OPTIONS or NONE
    panel.order, panel.offRows = {}, {}
    BuildFrame(panel)
    panel.headers, panel.groupRows, panel.rows, panel.rowByKey = {}, {}, {}, {}
    panel.positions = {}
    ui.layerButtons = {}
    for _, group in ipairs(model.GROUPS) do BuildGroup(panel, group) end
    for _, def in ipairs(model.LIST) do
        local row = Row(panel, def)
        panel.rows[#panel.rows + 1], panel.rowByKey[def.key] = row, row
        local list = panel.groupRows[def.group]
        list[#list + 1] = row
        if row.eye then ui.layerButtons[#ui.layerButtons + 1] = row.eye end
    end
    BuildExtras(panel)
    return panel
end
