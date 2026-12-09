local _, P = ...
-- The element list's options (Menu/ElementList.lua, model.OPTIONS) that a
-- page turns on: the presence switch and the lock of a row, the pinned row of
-- the whole object, the "All | On" filter, the folding groups, the keys of the
-- list and the row the preview hovers. The parts list of every editor page
-- (EditorShell, Nameplates) uses them all.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local List = P.ElementList
local ROW, PAD, SQUARE = 22, 6, 12
local SWITCH_W, SWITCH_H, FILTER_W, FILTER_H, FILTER_PAD = 26, 14, 26, 18, 8
-- How long the pointer may be off the list before it gives the keys back.
local KEYS_RELEASE_DELAY = 0.15
-- A closed padlock in flat shapes (MSUF's zoom lock): body, two posts, bow.
local LOCK_RECTS = { { 10, 7, 0, -3 }, { 2, 5, -3, 2 }, { 2, 5, 3, 2 }, { 8, 2, 0, 4 } }
local NONE = {}
local Accent = List.Accent

-- The presence switch (options.switches): the element's own setting, always
-- visible. A track with a knob; the accent fill means on.
function List.Switch(panel, row, def)
    local texts = panel.texts
    local switch = PixelLayoutRegion(CreateFrame("Button", nil, row))
    switch:SetSize(SWITCH_W, SWITCH_H)
    switch:SetPoint("RIGHT", row, "RIGHT", -PAD, 0)
    switch.track = PixelLayoutRegion(switch:CreateTexture(nil, "BACKGROUND"))
    switch.track:SetAllPoints(switch)
    switch.knob = PixelLayoutRegion(switch:CreateTexture(nil, "ARTWORK"))
    switch.knob:SetSize(SWITCH_H - 4, SWITCH_H - 4)
    HM.SkipHistoryCheckpoint(switch)
    -- The setting's search hit is its row in All settings, not this copy.
    HM.ExcludeFromSearch(switch, panel)
    switch:SetScript("OnClick", function() List.TogglePresence(panel, def) end)
    HM.SetCommandAction(switch, { kind = "toggle", historyMode = "none",
        get = function() return select(2, panel.model.Presence(panel.ui, def)) == true end,
        set = function(desired)
            local _, on = panel.model.Presence(panel.ui, def)
            if on == (desired == true) then return true end
            return List.TogglePresence(panel, def) == true
        end })
    if M.AddTooltip then
        local globalHelp = def == panel.model.GLOBAL and texts.globalPresenceHelp
        local title, help = globalHelp and texts.global or texts.presenceTitle, globalHelp or texts.presenceHelp
        M.AddTooltip(switch, title, function(self)
            return self.reason and Tr(help) .. "\n\n" .. self.reason or Tr(help)
        end, { hook = true })
    end
    return switch
end

function List.PaintSwitch(switch, on, enabled)
    if switch.on == on and switch.enabled == enabled then return end
    switch.on, switch.enabled = on, enabled
    local accent = Accent()
    if on then
        switch.track:SetColorTexture(accent[1], accent[2], accent[3], enabled and 0.9 or 0.4)
    else
        switch.track:SetColorTexture(0.30, 0.32, 0.36, enabled and 1 or 0.5)
    end
    switch.knob:ClearAllPoints()
    switch.knob:SetPoint(on and "RIGHT" or "LEFT", switch, on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    switch.knob:SetColorTexture(1, 1, 1, enabled and 1 or 0.6)
    switch:SetEnabled(enabled)
end

-- A part that cannot leave the plate (the health bar).
function List.Lock(row)
    local lock = PixelLayoutRegion(CreateFrame("Frame", nil, row))
    lock:SetSize(SWITCH_H + 2, SWITCH_H + 2)
    lock:SetPoint("RIGHT", row, "RIGHT", -PAD - 5, 0)
    local color = T.colors.muted or T.colors.text
    for _, rect in ipairs(LOCK_RECTS) do
        local part = PixelLayoutRegion(lock:CreateTexture(nil, "ARTWORK"))
        part:SetSize(rect[1], rect[2])
        part:SetPoint("CENTER", lock, "CENTER", rect[3], rect[4])
        part:SetColorTexture(color[1], color[2], color[3], 0.85)
    end
    return lock
end

-- The pinned row of the whole object (options.global; its name follows the scope: model.Label(model.GLOBAL)).
function List.GlobalRow(panel)
    local ui, model, texts, options = panel.ui, panel.model, panel.texts, panel.options
    local row = PixelLayoutRegion(CreateFrame("Button", nil, panel.content))
    row.baseHeight = options.rowHeight or ROW
    row:SetHeight(row.baseHeight)
    row.global, row.label = true, texts.global
    List.RowMarks(row)
    local swatch = PixelLayoutRegion(row:CreateTexture(nil, "ARTWORK"))
    swatch:SetSize(SQUARE, SQUARE)
    swatch:SetPoint("LEFT", row, "LEFT", PAD, 0)
    local accent = Accent()
    swatch:SetColorTexture(accent[1], accent[2], accent[3], 1)
    row.swatch = swatch
    row.text = T.Font(row, "GameFontHighlightSmall", "", T.colors.text)
    P.SetTranslatedText(row.text, Tr(texts.shortGlobal or texts.global))
    row.text:SetPoint("LEFT", swatch, "RIGHT", 7, 0)
    -- The whole object's own switch (the module's), where the model has one: the parts list's switch is its one.
    local def = model.GLOBAL
    if options.switches and def and List.ControlKind(model, def) == "switch" then row.switch = List.Switch(panel, row, def) end
    row.text:SetPoint("RIGHT", row.switch or row, row.switch and "LEFT" or "RIGHT", row.switch and -4 or -PAD, 0)
    row.labelInset = PAD + SQUARE + 7 + PAD + (row.switch and row.switch:GetWidth() + 4 or 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    row.text:SetNonSpaceWrap(true)
    row.text:SetMaxLines(2)
    row:SetScript("OnClick", function()
        if P.Combat() then return end
        if panel.query then return List.PickPart(panel, row) end
        model.SelectGlobal(ui)
        List.FocusKeys(panel)
    end)
    List.ReleaseKeys(panel, row)
    if M.AddTooltip and texts.globalHelp then M.AddTooltip(row, texts.global, texts.globalHelp, { hook = true }) end
    return row
end

-- The pinned row's name, selection and switch painted for the scope shown (the list and the search results).
function List.PaintGlobal(panel)
    local row = panel.globalRow
    local def, handle = panel.model.Current(panel.ui)
    local selected = def == nil and handle == nil
    local key, on
    List.Rename(panel, row)
    if row.switch then
        key, on = panel.model.Presence(panel.ui, panel.model.GLOBAL)
        row.switch:SetShown(key ~= nil)
        if key then
            local locked = panel.model.Locked(panel.ui, panel.model.GLOBAL)
            List.PaintSwitch(row.switch, on == true, locked == nil)
            row.switch.reason = type(locked) == "string" and locked or nil
        end
    end
    local active = not key or on == true
    panel.wholeOn = active
    List.PaintSelection(panel, row, selected, active)
    local color = active and Accent() or T.colors.muted
    row.swatch:SetColorTexture(color[1], color[2], color[3], 1)
    return active
end

-- The pinned row goes first; it is selected while nothing else is.
function List.LayoutGlobal(panel, width)
    local row = panel.globalRow
    if not row then return 0 end
    List.PaintGlobal(panel)
    local y = List.Place(row, panel.content, 0, width)
    panel.order[#panel.order + 1] = row
    return y + 2
end

-- The row the preview hovers (or none).
function List.Link(panel, def)
    if not panel or panel.linkedDef == def then return end
    panel.linkedDef = def
    for _, row in ipairs(panel.rows) do row.linked:SetShown(def ~= nil and row.def == def) end
end

-- The presence switch of a part's row (the pinned row for the whole object `global`), its row scrolled into view
-- and its group open: where a search hit on the part's own switch lands. nil without such a row.
function List.RevealSwitch(panel, partKey, global)
    if global and global.key == partKey then return panel.globalRow and panel.globalRow.switch or nil end
    if List.BuildRest(panel) then List.Layout(panel) end
    for _, row in ipairs(panel.rows) do
        if row.def.key == partKey and row.switch then
            List.Reveal(panel, row.def)
            return row.switch
        end
    end
end

-- "All | On" (options.filter): a two-part switch in the heading, each part as
-- wide as its word; the chosen part carries the accent. On lists only what
-- is on. texts.filterAll / texts.filterOn: { title, help } of its tooltips.
local FILTERS = { { "All", false, "filterAll" }, { "On", true, "filterOn" } }

local function PaintFilter(panel)
    local accent, x = Accent(), 1
    for _, button in ipairs(panel.filterButtons) do
        local chosen = (button.onlyOn == true) == (panel.onlyOn == true)
        button.fill:SetColorTexture(accent[1], accent[2], accent[3], chosen and 0.85 or 0)
        local color = chosen and T.colors.text or T.colors.muted
        button.text:SetTextColor(color[1], color[2], color[3], 1)
        local width = math.max(FILTER_W, math.ceil(button.text:GetStringWidth() or 0) + 2 * FILTER_PAD)
        button:SetWidth(width)
        button:SetPoint("LEFT", panel.filter, "LEFT", x, 0)
        x = x + width
    end
    panel.filter:SetWidth(x + 1)
end

local function FilterPart(panel, holder, spec)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, holder))
    button:SetHeight(FILTER_H - 2)
    button.onlyOn = spec[2]
    button.fill = button:CreateTexture(nil, "ARTWORK")
    button.fill:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    button.fill:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(button.fill)
    hover:SetColorTexture(1, 1, 1, 0.08)
    button.text = T.Font(button, "GameFontHighlightSmall", spec[1], T.colors.text)
    button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function()
        panel.onlyOn = spec[2] or nil
        panel.offset = 0
        PaintFilter(panel)
        List.Layout(panel)
    end)
    local tip = panel.texts[spec[3]] or NONE
    if M.AddTooltip and tip[1] then M.AddTooltip(button, tip[1], tip[2], { hook = true }) end
    panel.model.Register(button, "filter." .. spec[1]:lower(), tip[1] or spec[1])
    return button
end

function List.BuildFilter(panel)
    local holder = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
    holder:SetHeight(FILTER_H)
    holder:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - 2, -6)
    local track = holder:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(holder)
    track:SetColorTexture(0.30, 0.32, 0.36, 0.55)
    panel.filter, panel.filterButtons = holder, {}
    for index, spec in ipairs(FILTERS) do panel.filterButtons[index] = FilterPart(panel, holder, spec) end
    panel.filterAll, panel.filterOn = panel.filterButtons[1], panel.filterButtons[2]
    PaintFilter(panel)
    -- The menu's font or scale may have changed while the list was away.
    panel:HookScript("OnShow", function() PaintFilter(panel) end)
end

------------------------------------------------------------------ fold
-- options.fold: the closed groups per page (model.FOLD_STATE) in the menu
-- state. The table is fetched once, when the list is built: every layout
-- (each preview paint) reads it.
function List.BuildFold(panel)
    local state = P.Suite.HostBridge.GetPersistentMenuState(M, panel.model.FOLD_STATE or "MSUF_Suite_ElementList")
    state.closed = state.closed or {}
    panel.foldState, panel.foldClosed = state, state.closed
end

local function Closed(panel) return panel.foldClosed end

-- Whether a group's rows are folded away now.
function List.Folded(panel, id)
    return panel.options.fold == true and Closed(panel)[id] == true
end

function List.ToggleFold(panel, id)
    Closed(panel)[id] = not List.Folded(panel, id) or nil
    List.Layout(panel)
    if not List.Folded(panel, id) then P.BasicsPanel.Opened(panel.content) end
end

-- MSUF's sidebar fold on a group header: the caret on the right (right:
-- closed, up: open), the on/total count beside it; the header is the switch.
function List.FoldHeader(header, toggle)
    header.fold = PixelLayoutRegion(header:CreateTexture(nil, "OVERLAY"))
    header.fold:SetSize(10, 10)
    header.fold:SetPoint("RIGHT", header, "RIGHT", -6, -2)
    header.count:SetPoint("RIGHT", header.fold, "LEFT", -6, 0)
    local hover = header:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(header)
    hover:SetColorTexture(1, 1, 1, 0.04)
    header:SetScript("OnClick", function(self, button)
        toggle(self, button)
        HM.PlayMenuClickSound()
    end)
    HM.SkipHistoryCheckpoint(header)
end

-- MSUF's caret, or the same caret texture where the host has none (P.FoldArrow).
function List.PaintFold(header, folded)
    header.folded = folded
    P.FoldArrow(header.fold, not folded)
end

local function RowOf(panel, def)
    for _, row in ipairs(panel.rows) do
        if row.def == def then return row end
    end
end

-- The selected element's group opens when the selection moves to it (a row,
-- the preview, the search); a group the player folds while its element stays
-- selected stays folded. The layout builds its row and the rows above it (a
-- queued row has no height yet), then the row scrolls into view
-- (List.ShowFollowed).
function List.FollowSelection(panel)
    if not panel.options.fold then return end
    local def = panel.model.Current(panel.ui)
    if def == panel.foldFollow then return end
    panel.foldFollow = def
    panel.followDef = def
    local closed = Closed(panel)
    if def and def.group and closed[def.group] then closed[def.group] = nil end
end

-- Opens the group of `def` and scrolls its row into view (a jump that
-- selects the element it already had: NameplatesNav.SelectPart).
function List.Reveal(panel, def)
    if not (panel and def and panel.options.fold) then return end
    panel.foldFollow = def
    local closed = Closed(panel)
    local opened = closed[def.group]
    closed[def.group] = nil
    if List.BuildRest(panel) or opened then List.Layout(panel) end
    for _, row in ipairs(panel.rows) do
        if row.def == def and row:IsShown() then List.EnsureVisible(panel, row) end
    end
end

-- The keys of the list (options.keyboard) go to a hidden edit box, so the
-- arrows reach the list and not the bindings or the preview while it has them.
-- It gives them back (movement and binds work again) when a click lands elsewhere, on Escape, on the first
-- typed character (not Space, which switches the row) and a moment after the pointer left the list.
local function Activate(panel, row)
    if not row or P.Combat() then return end
    if row.global then panel.model.SelectGlobal(panel.ui) else panel.model.Inspect(panel.ui, row.def, true) end
end

local function EnsureVisible(panel, row)
    local visible = panel.clip:GetHeight() or 0
    local top, height = row.listY or 0, row:GetHeight() or 0
    local offset = panel.offset or 0
    if top < offset then offset = top elseif top + height > offset + visible then offset = top + height - visible end
    if offset ~= panel.offset then List.Scroll(panel, offset) end
end
List.EnsureVisible = EnsureVisible

-- The end of List.Layout: a row the selection moved to (the preview, a key,
-- a group that opened for it) scrolls into view, only when it is out of view.
function List.ShowFollowed(panel)
    local row = RowOf(panel, panel.followDef)
    panel.followDef = nil
    if row and row:IsShown() and (panel.clip:GetHeight() or 0) >= (row:GetHeight() or 0) then EnsureVisible(panel, row) end
end

-- The selected element's index in the keys' order and its row; a row its
-- folded group (or the On filter) leaves out has no index, only its row.
local function CurrentRow(panel)
    local def, handle = panel.model.Current(panel.ui)
    for index, row in ipairs(panel.order) do
        if row.global and def == nil and handle == nil or row.def ~= nil and row.def == def then return index, row end
    end
    if def ~= nil then return nil, RowOf(panel, def) end
end

-- Up/Down from the selected row. A row that is left out steps from the gap
-- it leaves (row.slot: the rows listed before it): Down to the next row
-- shown, Up to the previous one.
function List.Step(panel, delta)
    local order = panel.order
    if #order == 0 then return end
    local index, current = CurrentRow(panel)
    local row
    if index then
        row = order[math.max(1, math.min(#order, index + delta))]
    elseif current and current.slot then
        -- From a gap: Down takes the first row after it, Up the last row
        -- before it; at either end of the list the selection stays.
        row = order[delta > 0 and current.slot + 1 or current.slot]
        if not row then return end
    else
        row = order[delta > 0 and 1 or #order]
    end
    Activate(panel, row)
    -- Activating repaints the list: the row keeps its place.
    EnsureVisible(panel, row)
end

function List.ToggleCurrent(panel)
    local _, row = CurrentRow(panel)
    if row and row.def then return List.TogglePresence(panel, row.def) end
    return false
end

local function SetFocused(panel, focused)
    panel.focused = focused or nil
    List.Layout(panel)
end

function List.BuildKeys(panel)
    local sink = CreateFrame("EditBox", nil, panel)
    sink:SetSize(1, 1)
    sink:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    sink:SetAutoFocus(false)
    sink:SetAlpha(0)
    if sink.SetAltArrowKeyMode then sink:SetAltArrowKeyMode(false) end
    sink:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" then List.Step(panel, -1) elseif key == "DOWN" then List.Step(panel, 1) end
    end)
    sink:SetScript("OnSpacePressed", function() List.ToggleCurrent(panel) end)
    sink:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        local _, row = CurrentRow(panel)
        if panel.model.Enter then panel.model.Enter(panel.ui, row and row.def) end
    end)
    sink:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    sink:SetScript("OnChar", function(self, text) if text ~= " " then self:ClearFocus() end end)
    sink:SetScript("OnTextChanged", function(self) if self:GetText() ~= "" then self:SetText("") end end)
    -- A click anywhere else gives the keys back.
    sink:SetScript("OnEvent", function(self)
        if not (panel.IsMouseOver and panel:IsMouseOver()) then self:ClearFocus() end
    end)
    sink:SetScript("OnEditFocusGained", function(self)
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
        -- The keys step through every row: the queued ones build first (SetFocused lays them out).
        List.BuildRest(panel)
        SetFocused(panel, true)
    end)
    sink:SetScript("OnEditFocusLost", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        SetFocused(panel, false)
    end)
    panel.keys = sink
    panel:HookScript("OnHide", function() List.Blur(panel) end)
end

-- A row of the list gives the keys back once the pointer is off the whole list (after OnLeave, so a move from
-- one row to the next keeps them).
function List.ReleaseKeys(panel, row)
    if not panel.options.keyboard then return end
    row:HookScript("OnLeave", function()
        P.MenuTimer.After(KEYS_RELEASE_DELAY, function()
            if panel.focused and not panel:IsMouseOver() then List.Blur(panel) end
        end)
    end)
end

-- Gives the keys back (a click on the preview, the panel hiding).
function List.Blur(panel)
    if panel and panel.keys and panel.focused then panel.keys:ClearFocus() end
end

-- The keyboard focus: a thin ring on the selected row while the list has the keys.
function List.FocusRing(panel, row, selected)
    if not panel.keys or not (row.focusRing or selected and panel.focused) then return end
    row.focusRing = true
    P.PreviewInteraction.Outline(row, selected and panel.focused == true, 1)
end
