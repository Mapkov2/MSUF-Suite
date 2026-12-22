local _, P = ...
-- Element list options and presence controls for list rows and picker tiles.
-- model.OPTIONS (optional; every option is off unless the page turns it on; Menu/ElementListOptions.lua builds them):
--   switches  replace -/+ with a switch on rows with a presence key (locked rows show a lock)
--   global    pins the whole object first (texts.global; model.SelectGlobal(ui);
--             selected while model.Current(ui) returns nothing)
--   dimOff    rows that are off stay in place, dimmed (no "off" group); the
--             group header counts on/total; the inspector says why a part
--             that is on does not show (the row's tooltip names it too)
--   filter    "All | On" in the heading, a two-part switch
--   fold      a click on a group's header folds its rows, as MSUF's sidebar
--             categories (the caret left of the title; the count stays); per page in
--             the menu state (model.FOLD_STATE); the selected element's
--             group opens and its row scrolls into view (List.Reveal); the
--             keys skip folded rows and step on from a folded selection
--   indent    child rows (def.parent) indent under their parent
--   keyboard  Up/Down move the selection, Space switches, Enter calls
--             model.Enter(ui, def) (a hidden edit box holds the keys)
--   noEye     pattern v2: no preview squares (rows and HEADER_LAYERS); the
--             row's switch is the one truth of what shows, so the model's
--             Layer* functions are not needed and rows never read "Hidden"
--   model.Hover(ui, def, entering) runs while the pointer is over a row;
--   List.Link(panel, def) marks the row of what the preview hovers.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local PixelLayoutLeaf = P.Suite.PixelLayoutLeaf or PixelLayoutRegion
local List = P.ElementList
local PAD = 6
local SWITCH_W, SWITCH_H, KNOB_SIZE, KNOB_PAD = 30, T.controlHeights.switchList, 12, 2
-- The filter's track holds its two parts a pixel inside: the parts are mini buttons. FILTER_TOP centres the track
local FILTER_W, FILTER_H, FILTER_PAD, FILTER_TOP = 26, T.controlHeights.buttonMini + 2, 8, -3
local SWITCH_BG_ON = { 0.020, 0.090, 0.135, 0.96 }
local SWITCH_BG_OFF = { 0.085, 0.105, 0.145, 0.96 }
local SWITCH_EDGE_ON = { 0.160, 0.560, 0.760, 0.86 }
local SWITCH_EDGE_OFF = { 0.250, 0.310, 0.420, 0.90 }
local SWITCH_KNOB_ON = { 0.380, 0.760, 0.900, 1.00 }
local SWITCH_KNOB_OFF = { 0.720, 0.780, 0.900, 1.00 }
local ACCENT_BG_ON, ACCENT_EDGE_ON, ACCENT_KNOB_ON = { 0, 0, 0, 0.96 }, { 0, 0, 0, 0.86 }, { 0, 0, 0, 1.00 }
local SKIN_BG_OFF, SKIN_EDGE_OFF = { 0, 0, 0, 0.96 }, { 0, 0, 0, 0.90 }
-- How long the pointer may be off the list before it gives the keys back.
local KEYS_RELEASE_DELAY = 0.15
-- A closed padlock in flat shapes (MSUF's zoom lock): body, two posts, bow.
local LOCK_RECTS = { { 10, 7, 0, -3 }, { 2, 5, -3, 2 }, { 2, 5, 3, 2 }, { 8, 2, 0, 4 } }
local NONE = {}
local Accent = List.Accent

local function SwitchMedia()
    local media = T.media
    local track = media and (media.switchTrack or media.superellipse) or nil
    local knob = media and (media.switchKnob or media.sliderThumb or media.superellipse) or nil
    return track, knob
end

local function PreparePillTexture(tex, path)
    if not path then return false end
    tex:SetTexture(path)
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetSnapToPixelGrid(false)
    tex:SetTexelSnappingBias(0)
    return true
end

local HostBridge = P.Suite.HostBridge
local function SwitchColors(on, enabled)
    local colors = T.colors
    if not enabled then
        return colors.disabledSurface or SWITCH_BG_OFF, colors.disabledEdge or SWITCH_EDGE_OFF,
            colors.disabled or SWITCH_KNOB_OFF
    end
    local hostNS = HostBridge.Namespace()
    local skin = hostNS and hostNS.MenuSkin
    if skin and skin.IsActive and skin.IsActive() then
        if on then
            return colors.checkActive or SWITCH_BG_ON, colors.checkActiveEdge or SWITCH_EDGE_ON,
                colors.title or SWITCH_KNOB_ON
        end
        local bg = colors.checkInactive or SWITCH_BG_OFF
        local br = colors.checkInactiveEdge or SWITCH_EDGE_OFF
        SKIN_BG_OFF[1], SKIN_BG_OFF[2], SKIN_BG_OFF[3], SKIN_BG_OFF[4] =
            math.max(bg[1] or 0, 0.09), math.max(bg[2] or 0, 0.10), math.max(bg[3] or 0, 0.12), math.max(bg[4] or 1, 0.92)
        SKIN_EDGE_OFF[1], SKIN_EDGE_OFF[2], SKIN_EDGE_OFF[3], SKIN_EDGE_OFF[4] =
            math.max(br[1] or 0, 0.28), math.max(br[2] or 0, 0.30), math.max(br[3] or 0, 0.34), math.max(br[4] or 1, 0.88)
        return SKIN_BG_OFF, SKIN_EDGE_OFF, colors.muted or SWITCH_KNOB_OFF
    end
    if not on then return SWITCH_BG_OFF, SWITCH_EDGE_OFF, SWITCH_KNOB_OFF end
    if T.MenuAccentActive and T.MenuAccentActive() then
        local a = Accent()
        ACCENT_BG_ON[1], ACCENT_BG_ON[2], ACCENT_BG_ON[3] = a[1] * 0.16, a[2] * 0.16, a[3] * 0.16
        ACCENT_EDGE_ON[1], ACCENT_EDGE_ON[2], ACCENT_EDGE_ON[3] = a[1] * 0.78, a[2] * 0.78, a[3] * 0.78
        ACCENT_KNOB_ON[1] = math.min(a[1] + (1 - a[1]) * 0.35, 1)
        ACCENT_KNOB_ON[2] = math.min(a[2] + (1 - a[2]) * 0.35, 1)
        ACCENT_KNOB_ON[3] = math.min(a[3] + (1 - a[3]) * 0.35, 1)
        return ACCENT_BG_ON, ACCENT_EDGE_ON, ACCENT_KNOB_ON
    end
    return SWITCH_BG_ON, SWITCH_EDGE_ON, SWITCH_KNOB_ON
end

local function OnSwitchEnter(self)
    self.hovered = true
    List.PaintSwitch(self, self.on, self.enabled, true)
end
local function OnSwitchLeave(self)
    self.hovered = nil
    List.PaintSwitch(self, self.on, self.enabled, true)
end

-- The same presence action on a list switch or a corner tick.
function List.Switch(panel, row, def, tick)
    local texts = panel.texts
    local switch = PixelLayoutLeaf(CreateFrame("Button", nil, row))
    if tick then
        switch.tick = true
        switch:SetSize(23, 23)
        switch:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -4)
        switch.edge, switch.track, switch.knob = T.MenuCheck(switch)
        switch.edge:SetPoint("CENTER", switch, "CENTER")
    else
        switch.edge = PixelLayoutLeaf(switch:CreateTexture(nil, "BACKGROUND", nil, 0))
        switch.edge:SetAllPoints(switch)
        switch.track = PixelLayoutLeaf(switch:CreateTexture(nil, "BACKGROUND", nil, 1))
        switch.track:SetPoint("TOPLEFT", switch, "TOPLEFT", 1, -1)
        switch.track:SetPoint("BOTTOMRIGHT", switch, "BOTTOMRIGHT", -1, 1)
        switch.knob = PixelLayoutLeaf(switch:CreateTexture(nil, "ARTWORK", nil, 1))
        local trackTex, knobTex = SwitchMedia()
        switch:SetSize(SWITCH_W, SWITCH_H)
        switch:SetPoint("RIGHT", row, "RIGHT", -PAD, 0)
        switch.knob:SetSize(KNOB_SIZE, KNOB_SIZE)
        switch.hasPill = PreparePillTexture(switch.edge, trackTex) and PreparePillTexture(switch.track, trackTex)
        switch.hasKnob = PreparePillTexture(switch.knob, knobTex)
    end
    HM.SkipHistoryCheckpoint(switch)
    -- The setting's search hit is its row in All settings, not this copy.
    HM.ExcludeFromSearch(switch, panel)
    switch:SetScript("OnClick", function()
        if List.TogglePresence(panel, def) then HM.PlayMenuClickSound() end
    end)
    switch:HookScript("OnEnter", OnSwitchEnter)
    switch:HookScript("OnLeave", OnSwitchLeave)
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
            return self.reason and (tick and self.reason or Tr(help) .. "\n\n" .. self.reason) or Tr(help)
        end, { hook = true })
    end
    return switch
end

function List.PaintSwitch(switch, on, enabled, force)
    on, enabled = on == true, enabled ~= false
    if not force and switch.on == on and switch.enabled == enabled then return end
    switch.on, switch.enabled = on, enabled
    switch:SetEnabled(enabled)
    if switch.tick then return T.PaintMenuCheck(switch.edge, switch.track, switch.knob, on, false, enabled) end
    local bg, br, kb = SwitchColors(on, enabled)
    local mul = enabled and switch.hovered and 1.10 or 1
    local alpha = enabled and 1 or 0.58
    if switch.hasPill then
        switch.edge:SetVertexColor(math.min(br[1] * mul, 1), math.min(br[2] * mul, 1), math.min(br[3] * mul, 1), (br[4] or 1) * alpha)
        switch.track:SetVertexColor(math.min(bg[1] * mul, 1), math.min(bg[2] * mul, 1), math.min(bg[3] * mul, 1), (bg[4] or 1) * alpha)
    else
        switch.edge:SetColorTexture(br[1], br[2], br[3], (br[4] or 1) * alpha)
        switch.track:SetColorTexture(bg[1], bg[2], bg[3], (bg[4] or 1) * alpha)
    end
    switch.knob:ClearAllPoints()
    switch.knob:SetPoint(on and "RIGHT" or "LEFT", switch, on and "RIGHT" or "LEFT", on and -KNOB_PAD or KNOB_PAD, 0)
    if switch.hasKnob then
        switch.knob:SetVertexColor(kb[1], kb[2], kb[3], (kb[4] or 1) * alpha)
    else
        switch.knob:SetColorTexture(kb[1], kb[2], kb[3], (kb[4] or 1) * alpha)
    end
end

-- A part that cannot leave the plate (the health bar).
function List.Lock(row, leading)
    local lock = PixelLayoutRegion(CreateFrame("Frame", nil, row))
    lock:SetSize(SWITCH_H, SWITCH_H)
    if leading then lock:SetPoint("LEFT", row, "LEFT", 0, 0)
    else lock:SetPoint("RIGHT", row, "RIGHT", -PAD - 7, 0) end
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
    row.baseHeight = List.ROW
    row:SetHeight(row.baseHeight)
    row.global, row.label = true, texts.global
    List.RowMarks(row)
    -- No marker in front (8.0's pinned row): its switch and its name's tone carry the state.
    row.text = T.Font(row, "GameFontNormal", "", T.colors.text, "body")
    P.SetTranslatedText(row.text, Tr(texts.shortGlobal or texts.global))
    row.text:SetPoint("LEFT", row, "LEFT", List.ROW_LEFT, 0)
    -- The whole object's own switch (the module's), where the model has one: the parts list's switch is its one.
    local def = model.GLOBAL
    if options.switches and def and List.ControlKind(model, def) == "switch" then row.switch = List.Switch(panel, row, def) end
    row.text:SetPoint("RIGHT", row.switch or row, row.switch and "LEFT" or "RIGHT", row.switch and -4 or -PAD, 0)
    row.labelInset = List.ROW_LEFT + PAD + (row.switch and row.switch:GetWidth() + 4 or 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    row.text:SetNonSpaceWrap(true)
    row.text:SetMaxLines(2)
    row:SetScript("OnClick", function()
        if P.Combat() then return end
        HM.PlayMenuClickSound()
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
    row.readable = row.switch and key and row.switch.enabled
    List.PaintSelection(panel, row, selected, active)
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

-- The row the preview hovers (or none). A model may map the part to its row (model.LinkDef: a homes list's home).
function List.Link(panel, def)
    local map = panel and def and panel.model.LinkDef
    if map then def = map(panel.ui, def) end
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

-- The chosen part is the menu's active pill: its text keeps 4.5:1 on its fill for every accent (the host's
-- EnforceTextContrast); a light accent under the menu's text read white on white.
local function PaintFilter(panel)
    local fill, x = T.colors.pillActive or Accent(), 1
    for _, button in ipairs(panel.filterButtons) do
        local chosen = (button.onlyOn == true) == (panel.onlyOn == true)
        button.fill:SetColorTexture(fill[1], fill[2], fill[3], chosen and (fill[4] or 1) or 0)
        local color = chosen and (T.colors.pillTextActive or T.colors.text) or T.colors.muted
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
        HM.PlayMenuClickSound()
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
    holder:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD - 2, FILTER_TOP)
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
    P.BasicsPanel.Fold(panel, panel.headers[id], not List.Folded(panel, id), List.Layout)
end

------------------------------------------------------------------ group heading
-- MSUF 8.0's unit editor list heading (MSUF_Menu2_EditorShellPanels.lua HeadingFrame, SetFolds, PaintHeading): 6 units
-- of air, the 22-unit heading and 2 units over the next row; the 10x10 caret left of the title; a 1-unit rule under
-- both (the accent at alpha 0.55 on a folding group, borderSoft at 0.65 otherwise); the on/total count kept at the
-- right end, muted (8.0 has none). Panel-relative the caret sits 8 units in, the title 20, a row's name 14 (8.0's).
local AIR, HEADING, GAP, CARET, TITLE = 6, T.editorType and 34 or 22, 2, 7, 19

-- A group heading's parts (the parts list's Header, the inspector's full list, EditorAllSettings): title, count and
-- rule; List.HeadingLook places them. `button`: the heading takes clicks (a fold or a toggle).
function List.Heading(content, title, button)
    local header = CreateFrame(button and "Button" or "Frame", nil, content)
    header.baseHeight = AIR + HEADING + GAP
    header:SetHeight(header.baseHeight)
    header.title = T.Font(header, "GameFontNormalSmall", title, T.colors.title or T.colors.accent or T.colors.text,
        T.EditorRole("editorLabel", "accordion"))
    header.count = T.Font(header, "GameFontDisableSmall", "", T.colors.muted)
    header.line = header:CreateTexture(nil, "BORDER")
    header.line:SetHeight(1)
    return header
end

-- A fold on a group header (options.fold): the caret, the header's hover, the header is the switch.
function List.FoldHeader(header, toggle)
    header.fold = PixelLayoutRegion(header:CreateTexture(nil, "OVERLAY"))
    header.fold:SetSize(10, 10)
    header.hover = header:CreateTexture(nil, "HIGHLIGHT")
    header.hover:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -AIR)
    header.hover:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, GAP)
    header.hover:SetColorTexture(1, 1, 1, 0.06)
    header:SetScript("OnClick", function(self, button)
        toggle(self, button)
        HM.PlayMenuClickSound()
    end)
    HM.SkipHistoryCheckpoint(header)
end

-- A header text in a tone that holds through a skin change (the host tracks it), where the host can.
local function Tint(text, color, role)
    if T.StyleFontString then return T.StyleFontString(text, color, 1, role) end
    text:SetTextColor(color[1], color[2], color[3], 1)
end

-- Menu2's section caret (8.0's: accent while open, accent2 while folded), or the same caret texture where the host has
-- none (P.FoldArrow); the title of the folded group (`id`) that holds the selected part lights, as 8.0's PaintHeading
-- (a heading without a parts list, `panel` nil, has no selected part).
function List.PaintFold(header, folded, panel, id)
    header.folded = folded
    if not HostBridge.MenuArrow(header.fold, not folded, "section") then P.FoldArrow(header.fold, not folded) end
    local def = folded and panel and panel.model.Current(panel.ui)
    local lit = def and def.group == id or nil
    if header.lit == lit then return end
    header.lit = lit
    Tint(header.title, lit and Accent() or T.colors.title or Accent(), "accordion")
end

-- Places a header's parts (ElementList Header): the caret (a fold's, or the off group's arrow) left of the title. A fold
-- whose caret is hidden (List.SetFolds) is drawn as a heading that does not fold. titleX: where the title starts.
function List.HeadingLook(header)
    -- The heading's middle sits under the air, 8.0's title and caret one unit above it.
    local fold = header.fold and header.fold:IsShown() and header.fold
    local caret, y = fold or header.arrow, (GAP - AIR) / 2 + 1
    local tone = fold and Accent() or T.colors.borderSoft or T.colors.muted
    local title = caret and TITLE or CARET
    header.labelInset, header.titleX = title + 2 * PAD, title
    header.line:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, GAP)
    header.line:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, GAP)
    header.line:SetColorTexture(tone[1], tone[2], tone[3], fold and 0.55 or 0.65)
    if caret then caret:SetPoint("LEFT", header, "LEFT", CARET, y) end
    header.title:SetPoint("LEFT", header, "LEFT", title, y)
    header.count:SetPoint("RIGHT", header, "RIGHT", -PAD, y)
    header.title:SetPoint("RIGHT", header.count, "LEFT", -6, 0)
    Tint(header.count, T.colors.muted, "card")
end

-- A fold heading that folds on one scope and not on another (EditorAllSettings: a group of one row): without the fold it
-- has no caret, hover or click (a heading that never folded has no List.FoldHeader parts).
function List.SetFolds(header, folds)
    if header.fold then
        header.fold:SetShown(folds)
        header.hover:SetShown(folds)
    end
    header:EnableMouse(folds)
    List.HeadingLook(header)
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
    if not (panel and def) then return end
    -- A flat list (a homes page's) has no group to open: it only scrolls.
    local opened = false
    if panel.options.fold then
        panel.foldFollow = def
        local closed = Closed(panel)
        opened = closed[def.group]
        closed[def.group] = nil
    end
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
    if not (row and row.def) then return false end
    local action = row.def.locked and panel.positions[row.def.key]
    if action and action:IsVisible() and action:IsEnabled() then
        action:Click()
        return true
    end
    return List.TogglePresence(panel, row.def)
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
local PaintDragHandle
function List.FocusRing(panel, row, selected)
    if PaintDragHandle then PaintDragHandle(panel, row) end
    if not panel.keys or not (row.focusRing or selected and panel.focused) then return end
    row.focusRing = true
    P.PreviewInteraction.Outline(row, selected and panel.focused == true, 1)
end

------------------------------------------------------------------ mouse drag reorder
local GRIP_OFFSETS = { { -11, 4 }, { -7, 4 }, { -11, 0 }, { -7, 0 }, { -11, -4 }, { -7, -4 } }

local function CanDragRow(panel, def)
    local model = panel.model
    if not (model and model.MovePart) or panel.query or P.Combat() then return false end
    return not model.CanDrag or model.CanDrag(panel.ui, def) == true
end

function List.DragHelp(panel, def)
    return CanDragRow(panel, def) and Tr("Drag up or down to reorder.") or nil
end

local function CreateDragHandle(row)
    local handle = PixelLayoutRegion(CreateFrame("Frame", nil, row))
    handle:SetAllPoints(row)
    handle:EnableMouse(false)
    handle.dots = {}
    local baseX = math.max(13, row.labelLeft or 25)
    for i, off in ipairs(GRIP_OFFSETS) do
        local dot = PixelLayoutLeaf(handle:CreateTexture(nil, "ARTWORK"))
        dot:SetSize(2, 2)
        dot:SetPoint("LEFT", handle, "LEFT", baseX + off[1], off[2])
        handle.dots[i] = dot
    end
    row.dragHandle = handle
    return handle
end

PaintDragHandle = function(panel, row)
    if not (panel.model and panel.model.MovePart and row and row.def) then return end
    local show = CanDragRow(panel, row.def)
    local handle = row.dragHandle or (show and CreateDragHandle(row) or nil)
    if not handle then return end
    handle:SetShown(show)
    if not show then return end
    local color = row._dragHover and Accent() or T.colors.muted or T.colors.text
    local alpha = row._dragHover and 0.95 or 0.45
    for _, dot in ipairs(handle.dots) do dot:SetColorTexture(color[1], color[2], color[3], alpha) end
end

local function EnsureDragUI(panel)
    if panel.dragUI then return panel.dragUI end
    local marker = CreateFrame("Frame", nil, panel.clip)
    marker:SetHeight(2)
    marker:SetFrameLevel(panel.content:GetFrameLevel() + 20)
    marker:EnableMouse(false)
    marker.line = marker:CreateTexture(nil, "OVERLAY")
    marker.line:SetAllPoints(marker)
    marker.cap = marker:CreateTexture(nil, "OVERLAY")
    marker.cap:SetSize(4, 4)
    marker.cap:SetPoint("LEFT", marker, "LEFT", 0, 0)
    marker:Hide()
    local ghost = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    ghost:SetFrameStrata("TOOLTIP")
    ghost:EnableMouse(false)
    ghost.bg = ghost:CreateTexture(nil, "BACKGROUND")
    ghost.bg:SetAllPoints(ghost)
    ghost.edge = {}
    for i = 1, 4 do ghost.edge[i] = ghost:CreateTexture(nil, "BORDER") end
    ghost.edge[1]:SetPoint("TOPLEFT") ghost.edge[1]:SetPoint("TOPRIGHT") ghost.edge[1]:SetHeight(1)
    ghost.edge[2]:SetPoint("BOTTOMLEFT") ghost.edge[2]:SetPoint("BOTTOMRIGHT") ghost.edge[2]:SetHeight(1)
    ghost.edge[3]:SetPoint("TOPLEFT") ghost.edge[3]:SetPoint("BOTTOMLEFT") ghost.edge[3]:SetWidth(1)
    ghost.edge[4]:SetPoint("TOPRIGHT") ghost.edge[4]:SetPoint("BOTTOMRIGHT") ghost.edge[4]:SetWidth(1)
    ghost.text = T.Font(ghost, "GameFontNormal", "", T.colors.text, "body")
    ghost.text:SetPoint("LEFT", ghost, "LEFT", 10, 0)
    ghost.text:SetPoint("RIGHT", ghost, "RIGHT", -10, 0)
    ghost.text:SetJustifyH("LEFT")
    ghost.text:SetWordWrap(false)
    ghost:Hide()
    panel.dragUI = { marker = marker, ghost = ghost }
    return panel.dragUI
end

local function PaintDragChrome(ui)
    local a, bg = Accent(), T.colors.surface or T.colors.background or { 0.08, 0.1, 0.14, 0.94 }
    ui.marker.line:SetColorTexture(a[1], a[2], a[3], 0.95)
    ui.marker.cap:SetColorTexture(a[1], a[2], a[3], 1)
    ui.ghost.bg:SetColorTexture(bg[1], bg[2], bg[3], 0.94)
    for _, edge in ipairs(ui.ghost.edge) do edge:SetColorTexture(a[1], a[2], a[3], 0.85) end
end

local function EndDrag(panel, commit)
    local drag = panel and panel.drag
    if not drag then return end
    panel.drag = nil
    local ui = panel.dragUI
    if ui then
        ui.ghost:SetScript("OnUpdate", nil)
        ui.marker:Hide()
        ui.ghost:Hide()
    end
    drag.row:SetAlpha(1)
    if commit and drag.guard() and not panel.query and drag.to and drag.to ~= drag.from then
        local target = drag.siblings[drag.to]
        if target and target.def then panel.model.MovePart(panel.ui, drag.def, target.def) end
    end
end

local function PlaceDropMarker(ui, drag, y)
    local before = 0
    for _, sibling in ipairs(drag.siblings) do
        local top, bottom = sibling:GetTop(), sibling:GetBottom()
        if top and bottom and (top + bottom) * 0.5 > y then before = before + 1 end
    end
    local from = drag.from
    if before == from - 1 or before == from then
        drag.to = from
        ui.marker:Hide()
        return
    end
    local edge
    if before < from then drag.to, edge = before + 1, "TOP"
    else drag.to, edge = before, "BOTTOM" end
    local target = drag.siblings[drag.to]
    ui.marker:ClearAllPoints()
    ui.marker:SetPoint(edge .. "LEFT", target, edge .. "LEFT", 6, 0)
    ui.marker:SetPoint(edge .. "RIGHT", target, edge .. "RIGHT", -6, 0)
    ui.marker:Show()
end

local function UpdateDrag(panel)
    local drag = panel.drag
    if not drag then return end
    if panel.query or not drag.guard() then return EndDrag(panel, false) end
    if not IsMouseButtonDown("LeftButton") then
        return EndDrag(panel, true)
    end
    local scale = panel.clip:GetEffectiveScale() or 1
    if scale <= 0 then scale = 1 end
    local _, cy = GetCursorPosition()
    if type(cy) ~= "number" then return end
    local y = cy / scale
    local ui = panel.dragUI
    local clipTop, clipBottom = panel.clip:GetTop(), panel.clip:GetBottom()
    if clipTop and clipBottom then
        local clamped = math.max(clipBottom, math.min(clipTop, y))
        ui.ghost:SetWidth(math.max(40, (panel.clip:GetWidth() or 180) - 8))
        ui.ghost:ClearAllPoints()
        ui.ghost:SetPoint("CENTER", panel.clip, "BOTTOM", 0, clamped - clipBottom)
    end
    PlaceDropMarker(ui, drag, y)
end

local function StartDrag(panel, row, def)
    if panel.drag or not CanDragRow(panel, def) then return end
    local siblings, from = {}, nil
    for _, candidate in ipairs(panel.order) do
        if candidate.def and candidate.def.group == def.group and candidate:IsShown()
            and CanDragRow(panel, candidate.def) then
            siblings[#siblings + 1] = candidate
            if candidate == row then from = #siblings end
        end
    end
    if not from or #siblings < 2 then return end
    local ui = EnsureDragUI(panel)
    PaintDragChrome(ui)
    panel.drag = { row = row, def = def, siblings = siblings, from = from, to = from, guard = P.ProfileGuard() }
    row:SetAlpha(0.45)
    ui.ghost:SetHeight(math.max(22, row:GetHeight() or 24))
    ui.ghost.text:SetText(row.text and row.text:GetText() or Tr(row.label or ""))
    ui.ghost:Show()
    ui.ghost:SetScript("OnUpdate", function() UpdateDrag(panel) end)
    UpdateDrag(panel)
end

function List.BindDrag(panel, row, def)
    if not (panel.model and panel.model.MovePart and row.RegisterForDrag) then return end
    if not panel._dragHideHooked then
        panel._dragHideHooked = true
        panel:HookScript("OnHide", function() EndDrag(panel, false) end)
    end
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function() StartDrag(panel, row, def) end)
    row:SetScript("OnDragStop", function() EndDrag(panel, true) end)
    row:HookScript("OnEnter", function() row._dragHover = true PaintDragHandle(panel, row) end)
    row:HookScript("OnLeave", function() row._dragHover = nil PaintDragHandle(panel, row) end)
    row:HookScript("OnHide", function()
        if panel.drag and panel.drag.row == row then EndDrag(panel, false) end
    end)
    PaintDragHandle(panel, row)
end
