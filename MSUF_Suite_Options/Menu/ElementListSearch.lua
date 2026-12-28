local _, P = ...
-- The search of the parts list (Menu/ElementList.lua, model.SEARCH = mod.search.List(), EditorSearch.lua): one
-- field directly under the heading, Ctrl+F focuses it from the page. Typing turns the list into the matching
-- parts: each as a bold row with its normal switch and under it, indented, the settings that match (the match in
-- the accent color, the setting's current value muted on the right; colors show ":::"). A count line says how
-- many; the current scope's hits come first, the other scopes' (or tabs') after a muted line. Up/Down move the
-- highlighted row, Enter or a click opens it: the part is selected (preview and inspector) and the setting is
-- revealed there, through the module's navigation. Escape or the x clears the field and brings the list back; the
-- field gives the keys back when it loses focus or a click lands elsewhere. A group of the list shows its first
-- hits (GROUP_ROWS rows); the rest is one muted row, "<Group> > N more", that opens in place.
-- The part rows are the list's own rows (so the switch, the hover link and the selection stay the list's); the
-- settings, the "more" rows and the lines are pooled here.
-- An accordion page can host this field above a results popup and supply sections through model.SEARCH.
local T, Tr, HM = P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local List = P.ElementList
local PAD, MAX_LETTERS = 6, 120
local HINT, COUNT, EMPTY = "Search this page", "%d parts \194\183 %d settings", "No setting matches."
local MORE = "%s \226\128\186 %d more"
local KEYS = "Up/Down choose \194\183 Enter open \194\183 Esc clear"
local SEARCH_ICON, ICON_SIZE, INSET_LEFT, INSET_RIGHT = "Interface\\Common\\UI-Searchbox-Icon", 12, 22, 22
local PART, SETTING, MORE_ROW, LINE = "part", "setting", "more", "line"
local SETTING_HEIGHT, MORE_HEIGHT, LINE_HEIGHT, SETTING_INDENT, UNIT_GAP = 24, 22, 20, 18, 4
-- The panel's bottom edge keeps the list clear of its footer (the keys) while results show.
local FOOTER_HEIGHT = 18
local GROUP_ROWS = 8
local GLOBAL_GROUP, NO_GROUP = "\031global", "\031none"
local NO_HOST = {}

local function Muted(parent) return T.Font(parent, "GameFontNormalSmall", "", T.colors.muted, "card") end

------------------------------------------------------------------ marks
-- `text` with the query's words in the accent color. Folding keeps the byte length, so the words are found in the
-- folded text and cut out of the original.
local function Mark(find, text)
    local folded, spans = List.Fold(text), {}
    for _, word in ipairs(find.words) do
        local from = 1
        while true do
            local first, last = folded:find(word, from, true)
            if not first then break end
            spans[#spans + 1] = { first, last }
            from = last + 1
        end
    end
    if #spans == 0 then return text end
    table.sort(spans, function(a, b) return a[1] < b[1] end)
    local out, at = {}, 1
    for _, span in ipairs(spans) do
        if span[2] >= at then
            local first = math.max(span[1], at)
            out[#out + 1] = text:sub(at, first - 1) .. find.color .. text:sub(first, span[2]) .. "|r"
            at = span[2] + 1
        end
    end
    out[#out + 1] = text:sub(at)
    return table.concat(out)
end

-- The marked text of an entry (a unit or a hit), kept while its text stays the same.
local function Marked(find, entry, text)
    if entry.markFor ~= text then entry.markFor, entry.markup = text, Mark(find, text) end
    return entry.markup
end

-- The marker of the keyboard row: a thin accent frame with a faint fill, on the row.
local function Cursor(row, on)
    if not row.cursor and not on then return end
    if not row.cursor then
        local frame = CreateFrame("Frame", nil, row)
        frame:SetAllPoints(row)
        local fill = frame:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints(frame)
        local accent = List.Accent()
        fill:SetColorTexture(accent[1], accent[2], accent[3], 0.10)
        row.cursor = frame
    end
    row.cursor:SetShown(on)
    if on then P.PreviewInteraction.Outline(row.cursor, true, 1) end
end

------------------------------------------------------------------ view
local function ByRank(a, b)
    if a.groupTier ~= b.groupTier then return a.groupTier < b.groupTier end
    if a.groupIndex ~= b.groupIndex then return a.groupIndex < b.groupIndex end
    if a.tier ~= b.tier then return a.tier < b.tier end
    return a.seq < b.seq
end

-- Gives every unit its group (the list's group; an other-scope section groups by its tab) and sorts the units:
-- the group with the best hit first, a group's units by rank, so the budget keeps the best of each group.
local function Arrange(panel, units)
    local model = panel.model
    local global = model.GLOBAL and model.GLOBAL.key
    local index, titles, best = {}, {}, {}
    local fallback = Tr(panel.texts.title or "Parts")
    for position, group in ipairs(model.GROUPS) do index[group.id], titles[group.id] = position, Tr(group.title) end
    for _, unit in ipairs(units) do
        local id = unit.other and (unit.tab or tostring(unit.kind)) or unit.partKey == global and GLOBAL_GROUP
            or unit.group or NO_GROUP
        if unit.other then index[id] = index[id] or unit.seq end
        unit.group, unit.key = id, (unit.other and "o:" or "h:") .. id
        unit.title = unit.other and id or titles[id] or fallback
        unit.groupIndex = index[id] or (id == GLOBAL_GROUP and 0 or #model.GROUPS + 1)
        unit.hits, unit.weight = math.max(1, #unit.settings), 1 + #unit.settings
        best[id] = math.min(best[id] or unit.tier, unit.tier)
    end
    for _, unit in ipairs(units) do unit.groupTier = best[unit.group] end
    table.sort(units, ByRank)
end

-- Keep the results for this text and scope until the provider reports a change.
local function View(panel)
    local find, api = panel.find, panel.model.SEARCH
    local scope = api.Scope()
    local view = find.view
    if view and view.scope == scope and (not api.Current or api.Current(view.revision)) then return view end
    local here, other = api.Units(find.raw)
    Arrange(panel, here)
    Arrange(panel, other)
    view = { scope = scope, here = here, other = other, revision = api.revision }
    find.view = view
    return view
end

-- The list's own row of a unit's part (the pinned row for the whole object), nil when the list has none for it.
local function RealRow(panel, unit)
    if unit.other then return nil end
    local model = panel.model
    if panel.globalRow and model.GLOBAL and unit.partKey == model.GLOBAL.key then return panel.globalRow end
    local row = panel.rowByKey[unit.partKey]
    if row and model.Applies(panel.ui, row.def) then return row end
end

local function UnitOn(panel, unit)
    local row = RealRow(panel, unit)
    if row then return panel.model.On(panel.ui, row.def or panel.model.GLOBAL) == true end
    local on = panel.model.SEARCH.On
    return not on or on(unit)
end

local function Visible(panel, unit) return not panel.onlyOn or UnitOn(panel, unit) end

local function Totals(panel, units)
    local parts, settings = 0, 0
    for _, unit in ipairs(units) do
        if Visible(panel, unit) then parts, settings = parts + 1, settings + #unit.settings end
    end
    return parts, settings
end

------------------------------------------------------------------ rows
-- Lays the results (or the list) out again; a panel that is no parts list brings its own layout.
local function Relayout(panel)
    local layout = panel.relayout or List.Layout
    layout(panel)
end

local function Clear(panel)
    panel.find.box:SetText("")
    panel.find.box:ClearFocus()
end

local function Activate(panel, row)
    local find, api = panel.find, panel.model.SEARCH
    find.cursor = row.target
    if row.kind == MORE_ROW then
        find.open[row.target] = true
        Relayout(panel)
        return
    end
    if P.Combat() then return end
    local hit = row.kind == PART and row.target.hit or row.target
    if find.closeOnOpen then
        if api.Open(hit) then Clear(panel) end
    else
        find.box:ClearFocus()
        if api.Open(hit) ~= false and panel.query then P.EditorChips.FlashWidget(row) end
    end
end

-- A click on one of the list's own part rows while results show.
function List.PickPart(panel, row) Activate(panel, row) end

local function Bind(panel, row)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(row)
    hover:SetColorTexture(1, 1, 1, 0.05)
    HM.SkipHistoryCheckpoint(row)
    row:SetScript("OnClick", function() Activate(panel, row) end)
end

local function NewRow(panel, kind, height)
    local row = PixelLayoutRegion(CreateFrame("Button", nil, panel.content))
    row:SetHeight(height)
    row.kind = kind
    Bind(panel, row)
    return row
end

local function NewSetting(panel)
    local row = NewRow(panel, SETTING, SETTING_HEIGHT)
    -- Use the same wrapping and stacked values as the normal parts list.
    row.baseHeight, row.labelLeft = SETTING_HEIGHT, PAD + 2 + SETTING_INDENT
    row.labelInset = row.labelLeft + PAD + 2
    row.status = Muted(row)
    row.status:SetJustifyH("RIGHT")
    row.status:SetWordWrap(true)
    row.status:SetNonSpaceWrap(true)
    row.text = T.Font(row, "GameFontHighlightSmall", "", T.colors.text)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(true)
    row.text:SetNonSpaceWrap(true)
    return row
end

-- The bold name of a part row: on the list's own rows next to their regular one (shown only while results show).
local function Heading(row, limit, side)
    local heading = row.heading
    if heading then return heading end
    heading = T.Font(row, "GameFontNormalSmall", "", T.colors.text, "accordion")
    -- A row's symbol (EditorHomesList) stays before its name.
    heading:SetPoint("LEFT", row, "LEFT", row.symbol and row.labelLeft or List.ROW_LEFT, 0)
    heading:SetPoint("RIGHT", limit, side, -4, 0)
    heading:SetJustifyH("LEFT")
    heading:SetWordWrap(false)
    row.heading = heading
    return heading
end

local function HeadingLimit(row)
    if row.status then return row.status, "LEFT" end
    if row.switch then return row.switch, "LEFT" end
    return row, "RIGHT"
end

-- A part without a row of the list (another scope's, one the list leaves out): name and the tab it is on.
local function NewPart(panel)
    local row = NewRow(panel, PART, List.ROW)
    row.status = Muted(row)
    row.status:SetPoint("RIGHT", row, "RIGHT", -PAD - 2, 0)
    row.status:SetJustifyH("RIGHT")
    row.status:SetWordWrap(false)
    Heading(row, row.status, "LEFT")
    return row
end

local function NewMore(panel)
    local row = NewRow(panel, MORE_ROW, MORE_HEIGHT)
    row.text = Muted(row)
    row.text:SetPoint("LEFT", row, "LEFT", PAD + 2 + SETTING_INDENT, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -PAD, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    return row
end

local function NewLine(panel)
    local line = Muted(panel.content)
    line:SetJustifyH("LEFT")
    line:SetWordWrap(false)
    return line
end

local BUILDERS = { [PART] = NewPart, [SETTING] = NewSetting, [MORE_ROW] = NewMore, [LINE] = NewLine }

-- The next pooled row of a kind (made on first use).
local function Pooled(panel, kind)
    local find = panel.find
    local pool = find.pool[kind]
    local index = find.used[kind] + 1
    find.used[kind] = index
    local row = pool[index]
    if not row then
        row = BUILDERS[kind](panel)
        pool[index] = row
    end
    return row
end

local function Record(find, row) find.order[#find.order + 1] = row end

local function Line(panel, text, y, width)
    local line = Pooled(panel, LINE)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", panel.content, "TOPLEFT", PAD + 2, -y - 3)
    line:SetWidth(width - 2 * PAD)
    P.SetTranslatedText(line, text)
    line:Show()
    return y + LINE_HEIGHT
end

-- The list's own row of a part, painted as it is in the list and named in the bold heading.
local function PaintReal(panel, row, unit)
    local find, active = panel.find, nil
    if row == panel.globalRow then active = List.PaintGlobal(panel) else active = List.RowState(panel, row) end
    if not find.realSet[row] then
        find.realSet[row] = true
        find.real[#find.real + 1] = row
    end
    row.text:Hide()
    local heading = Heading(row, HeadingLimit(row))
    active = row.readable or active and panel.wholeOn ~= false
    local label = Tr(row.label)
    P.SetTranslatedText(heading, active and Marked(find, unit, label) or label)
    -- The selected hit as the selected row: the row's fill (RowState), the name in its own tone.
    local color = active and T.colors.text or T.colors.muted
    heading:SetTextColor(color[1], color[2], color[3], 1)
    heading:Show()
end

local function ResultLabel(find, widget, hit, label, active)
    local color = active and T.colors.text or T.colors.muted
    P.SetTranslatedText(widget, active and Marked(find, hit, label) or label)
    widget:SetTextColor(color[1], color[2], color[3], 1)
end

local function PaintPooled(panel, row, unit, active)
    ResultLabel(panel.find, row.heading, unit, unit.label or "", active)
    P.SetTranslatedText(row.status, unit.tab or "")
end

local function PartRow(panel, unit, active)
    local real = RealRow(panel, unit)
    local row = real or Pooled(panel, PART)
    row.kind, row.target = PART, unit
    if real then PaintReal(panel, row, unit) else PaintPooled(panel, row, unit, active) end
    return row
end

local function SettingRow(panel, hit, active)
    local find = panel.find
    local row = Pooled(panel, SETTING)
    row.target = hit
    local text, on = panel.model.SEARCH.Value(hit)
    ResultLabel(find, row.text, hit, hit.label, active and on ~= false)
    row.label = row.text:GetText()
    P.SetTranslatedText(row.status, text or "")
    return row
end

-- A unit: its part row, then its settings. The row the keys start on is the first setting when only settings match.
local function PlaceUnit(panel, unit, y, width, settings)
    local find = panel.find
    local active = UnitOn(panel, unit)
    local partRow = PartRow(panel, unit, active)
    y = List.Place(partRow, panel.content, y, width)
    Record(find, partRow)
    local first
    for index = 1, settings do
        local row = SettingRow(panel, unit.settings[index], active)
        y = List.Place(row, panel.content, y, width)
        Record(find, row)
        first = first or row
    end
    if not find.first then
        local partFirst = unit.partHit and (unit.hit.tier or 5) <= (first and unit.settings[1].tier or 5)
        find.first = (partFirst or not first) and partRow or first
    end
    return y + UNIT_GAP
end

-- The muted row that closes a group: its hits beyond the budget.
local function More(panel, key, title, hidden, y, width)
    if not hidden or hidden == 0 then return y end
    local row = Pooled(panel, MORE_ROW)
    row.target = key
    P.SetTranslatedText(row.text, Tr(MORE):format(title, hidden))
    y = List.Place(row, panel.content, y, width)
    Record(panel.find, row)
    return y + UNIT_GAP
end

-- One section (the shown scope's units, or the other scopes'): each group up to GROUP_ROWS rows unless opened.
local function Section(panel, units, y, width)
    local find = panel.find
    local key, title, used, hidden
    for _, unit in ipairs(units) do
        if Visible(panel, unit) then
            if unit.key ~= key then
                y = More(panel, key, title, hidden, y, width)
                key, title, used, hidden = unit.key, unit.title, 0, 0
            end
            local room = find.open[key] and unit.weight or GROUP_ROWS - used
            if room >= unit.weight or room >= 2 then
                local shown = math.min(#unit.settings, room - 1)
                used = used + 1 + shown
                hidden = hidden + #unit.settings - shown
                y = PlaceUnit(panel, unit, y, width, shown)
            else
                hidden = hidden + unit.hits
            end
        end
    end
    return More(panel, key, title, hidden, y, width)
end

------------------------------------------------------------------ layout
-- The list's own rows, headers and buttons give way to the results.
local function EnterResults(panel)
    local find = panel.find
    if find.active then return end
    find.active = true
    find.footer:Show()
    for _, row in ipairs(panel.rows) do row:Hide() end
    for _, header in pairs(panel.headers) do header:Hide() end
    for _, button in pairs(panel.positions) do button:Hide() end
    if panel.offHeader then panel.offHeader:Hide() end
    if panel.globalRow then panel.globalRow:Hide() end
end

local function SearchEverywhere(panel)
    local M = P.M
    local field = M and M.nav and M.nav.searchBox
    local query = panel.find and panel.find.box and panel.find.box:GetText() or ""
    if not field or query == "" or P.Combat() then return false end
    Clear(panel)
    field:SetText(query)
    field:SetFocus()
    return true
end

local function EverywhereButton(panel)
    local find = panel.find
    if not find.everywhere then
        local button = T.Button(panel.content, "Search all settings", 132, 22, { noSearch = true })
        HM.SkipHistoryCheckpoint(button)
        HM.ExcludeFromSearch(button, panel)
        button:SetScript("OnClick", function() SearchEverywhere(panel) end)
        if T.FitButtonWidth then T.FitButtonWidth(button, 96, 168) end
        button:Hide()
        find.everywhere = button
    end
    return find.everywhere
end

-- Enter and the arrows act on the results in order: none is left behind, nor the button to search everywhere.
local function DropResults(find)
    if find.everywhere then find.everywhere:Hide() end
    for index = #find.order, 1, -1 do find.order[index] = nil end
    find.first, find.cursorIndex = nil, nil
end

local function Begin(panel)
    local find = panel.find
    EnterResults(panel)
    for _, row in ipairs(find.real) do row:Hide() end
    for kind, pool in pairs(find.pool) do
        for _, row in ipairs(pool) do row:Hide() end
        find.used[kind] = 0
    end
    DropResults(find)
end

local function PaintCursor(panel)
    local find = panel.find
    find.cursorIndex = nil
    for index, row in ipairs(find.order) do
        local on = row.target == find.cursor
        if on then find.cursorIndex = index end
        Cursor(row, on)
    end
end

-- The result list for the typed text, in place of the list (List.Layout calls it while panel.query is set).
function List.LayoutResults(panel, width)
    if panel.model.SEARCH.Current and P.Combat() then return end
    local find = panel.find
    Begin(panel)
    local keys = math.max(FOOTER_HEIGHT, math.ceil(find.footer:GetStringHeight() or 0) + PAD)
    panel.clip:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, List.BOTTOM + keys)
    local view = View(panel)
    local hereParts, hereSettings = Totals(panel, view.here)
    local otherParts, otherSettings = Totals(panel, view.other)
    local y = 0
    local api = panel.model.SEARCH
    if hereParts + otherParts == 0 then
        y = Line(panel, Tr(api.empty or EMPTY), y, width)
        if P.M.nav and P.M.nav.searchBox then
            local button = EverywhereButton(panel)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", panel.content, "TOPLEFT", PAD, -(y + 4))
            button:Show()
            y = y + 30
        end
    else
        y = Line(panel, Tr(api.count or COUNT, true):format(hereParts + otherParts, hereSettings + otherSettings), y, width)
        y = Section(panel, view.here, y, width)
        if otherParts > 0 then
            y = Line(panel, Tr(api.other), y, width)
            y = Section(panel, view.other, y, width)
        end
    end
    panel.contentHeight = y
    List.Scroll(panel, panel.offset or 0, true)
    find.cursor = find.cursor or find.first and find.first.target
    PaintCursor(panel)
    if not find.cursorIndex and find.first then
        find.cursor = find.first.target
        PaintCursor(panel)
    end
end

-- The list shows again: the rows are the list's own once more.
function List.LeaveResults(panel)
    local find = panel.find
    if not (find and find.active) then return end
    find.active = false
    find.footer:Hide()
    DropResults(find)
    panel.clip:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, List.BOTTOM)
    for _, pool in pairs(find.pool) do
        for _, row in ipairs(pool) do
            row:Hide()
            if row.cursor then row.cursor:Hide() end
        end
    end
    for _, row in ipairs(find.real) do
        row.text:Show()
        if row.heading then row.heading:Hide() end
        if row.cursor then row.cursor:Hide() end
        find.realSet[row] = nil
    end
    for index = #find.real, 1, -1 do find.real[index] = nil end
end

------------------------------------------------------------------ the field
local function Step(panel, delta)
    local find = panel.find
    local count = #find.order
    if count == 0 then return end
    local row = find.order[((find.cursorIndex or 1) - 1 + delta) % count + 1]
    find.cursor = row.target
    PaintCursor(panel)
    List.EnsureVisible(panel, row)
end

-- The typed text changed: a new query, or the list back when it is empty.
local function Apply(panel)
    local find = panel.find
    local text = find.box:GetText() or ""
    find.hint:SetShown(text == "" and not find.focused)
    find.clear:SetShown(text ~= "")
    local raw = text:match("^%s*(.-)%s*$")
    local query = List.Fold(raw)
    query = query ~= "" and query or nil
    if query == panel.query then return end
    local scope = panel.model.SEARCH.Scope
    if not panel.query and not find.closeOnOpen then
        find.beforeOffset, find.beforeScope = panel.offset or 0, scope and scope()
    end
    panel.query, find.raw, find.view, find.cursor, find.open = query, raw, nil, nil, {}
    find.words = {}
    for word in (query or ""):gmatch("[^%s%p]+") do find.words[#find.words + 1] = word end
    List.Scroll(panel, 0)
    if not query then panel.foldFollow = nil end
    Relayout(panel)
    if not query and find.beforeOffset then
        if not scope or find.beforeScope == scope() then List.Scroll(panel, find.beforeOffset) end
        find.beforeOffset, find.beforeScope = nil, nil
    end
end

-- A jump needs the normal rows before scrolling, even if OnTextChanged has not run yet.
function List.ClearSearch(panel)
    Clear(panel)
    if panel.query then Apply(panel) end
end

-- Ctrl+F: the field takes the keys.
function List.Find(panel)
    if P.Combat() then return end
    panel.find.box:SetFocus()
end

-- Ctrl+F focuses the field while the page shows. The watcher passes every other key on; it hides in combat,
-- where it may not change that. It hears the combat events only while `owner` shows.
local function WatchKeys(panel, owner)
    local watcher = CreateFrame("Frame", nil, owner)
    if not (watcher.EnableKeyboard and watcher.SetPropagateKeyboardInput) then return end
    watcher:EnableKeyboard(true)
    watcher:SetPropagateKeyboardInput(true)
    watcher:SetScript("OnKeyDown", function(self, key)
        if P.Combat() then return end
        local find = key == "F" and IsControlKeyDown()
        self:SetPropagateKeyboardInput(not find)
        if not find then return end
        List.Find(panel)
        C_Timer.After(0, function() if not P.Combat() then self:SetPropagateKeyboardInput(true) end end)
    end)
    watcher:SetScript("OnEvent", function(self, event)
        self:SetShown(event == "PLAYER_REGEN_ENABLED")
        if event == "PLAYER_REGEN_DISABLED" then panel.find.box:ClearFocus() end
    end)
    local function Shown()
        watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        watcher:SetShown(not P.Combat())
    end
    owner:HookScript("OnShow", Shown)
    owner:HookScript("OnHide", function() watcher:UnregisterAllEvents() end)
    if owner:IsVisible() then Shown() end
end

-- A popup's results close on a click outside the field and the results.
local function WatchClicks(panel, box)
    panel:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    panel:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
    panel:SetScript("OnEvent", function(self)
        if not (self:IsMouseOver() or box:IsMouseOver()) then Clear(panel) end
    end)
end

-- `owner` is the frame that holds the field: hiding it gives the keys back.
local function BindKeys(panel, box, owner)
    if box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(false) end
    box:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" then Step(panel, -1) elseif key == "DOWN" then Step(panel, 1) end
    end)
    box:SetScript("OnEnterPressed", function()
        local find = panel.find
        local row = find.cursorIndex and find.order[find.cursorIndex]
        if row then Activate(panel, row)
        elseif not SearchEverywhere(panel) then box:ClearFocus() end
    end)
    box:SetScript("OnEscapePressed", function() Clear(panel) end)
    box:SetScript("OnTextChanged", function() Apply(panel) end)
    -- A click anywhere else gives the keys back; so does the list hiding.
    box:SetScript("OnEvent", function(self) if not self:IsMouseOver() then self:ClearFocus() end end)
    local function BindFocus(script, handler)
        if box:GetScript(script) then box:HookScript(script, handler) else box:SetScript(script, handler) end
    end
    BindFocus("OnEditFocusGained", function(self)
        panel.find.focused = true
        panel.find.hint:Hide()
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
    end)
    BindFocus("OnEditFocusLost", function(self)
        panel.find.focused = nil
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        panel.find.hint:SetShown((self:GetText() or "") == "")
    end)
    owner:HookScript("OnHide", function()
        if panel.find.closeOnOpen then Clear(panel) else box:ClearFocus() end
    end)
end

-- The field with its magnifier, placeholder and x, `inset` px from both sides of `owner`.
local function BuildBox(panel, owner, top, height, inset)
    local box = PixelLayoutRegion(CreateFrame("EditBox", nil, owner, "InputBoxTemplate"))
    box:SetPoint("TOPLEFT", owner, "TOPLEFT", inset, -top)
    box:SetPoint("TOPRIGHT", owner, "TOPRIGHT", -inset, -top)
    box:SetHeight(height)
    box:SetAutoFocus(false)
    box:SetMaxLetters(MAX_LETTERS)
    if T.SkinEditBox then T.SkinEditBox(box) end
    box:SetTextInsets(INSET_LEFT, INSET_RIGHT, 0, 0)
    HM.ExcludeFromSearch(box, owner)
    local muted = T.colors.muted
    local icon = box:CreateTexture(nil, "OVERLAY")
    icon:SetTexture(SEARCH_ICON)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("LEFT", box, "LEFT", PAD, 0)
    icon:SetVertexColor(muted[1], muted[2], muted[3], 0.9)
    local hint = Muted(box)
    P.SetTranslatedText(hint, Tr(panel.model.SEARCH.hint or HINT))
    hint:SetPoint("LEFT", box, "LEFT", INSET_LEFT, 0)
    hint:SetPoint("RIGHT", box, "RIGHT", -INSET_RIGHT, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    local clear = T.SearchClearButton and T.SearchClearButton(box)
    if not clear then
        clear = PixelLayoutRegion(CreateFrame("Button", nil, box))
        clear:SetSize(INSET_RIGHT - 2, height)
        clear:SetPoint("RIGHT", box, "RIGHT", -1, 0)
        T.Font(clear, "GameFontHighlight", "X", T.colors.text, "body"):SetPoint("CENTER")
    end
    HM.ExcludeFromSearch(clear, owner)
    if P.M.AddTooltip then P.M.AddTooltip(clear, Tr("Clear search"), nil, { hook = true }) end
    HM.SkipHistoryCheckpoint(clear)
    clear:SetScript("OnClick", function() Clear(panel) end)
    clear:Hide()
    return box, hint, clear
end

-- Builds the field `top` px under the top edge of the panel, `height` high (ElementList.BuildFrame). host (a page
-- without a parts list, PageSearch.Attach): parent (the frame that holds the field: the page's top strip; the panel
-- is its popup of results), inset (px on both sides), popup (the results close on a click outside and on opening).
function List.BuildSearch(panel, top, height, host)
    host = host or NO_HOST
    local owner = host.parent or panel
    local box, hint, clear = BuildBox(panel, owner, top, height, host.inset or PAD + 2)
    local footer = Muted(panel)
    footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD + 2, PAD)
    footer:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -PAD - 2, PAD)
    footer:SetJustifyH("LEFT")
    footer:SetWordWrap(true)
    P.SetTranslatedText(footer, Tr(KEYS, true))
    footer:Hide()
    local accent = List.Accent()
    panel.find = { box = box, hint = hint, clear = clear, footer = footer, open = {}, words = {}, order = {}, real = {},
        realSet = {},
        pool = { [PART] = {}, [SETTING] = {}, [MORE_ROW] = {}, [LINE] = {} },
        used = { [PART] = 0, [SETTING] = 0, [MORE_ROW] = 0, [LINE] = 0 },
        color = ("|cff%02x%02x%02x"):format(math.floor(accent[1] * 255 + 0.5), math.floor(accent[2] * 255 + 0.5),
            math.floor(accent[3] * 255 + 0.5)), closeOnOpen = host.popup }
    BindKeys(panel, box, owner)
    if host.popup then WatchClicks(panel, box) end
    WatchKeys(panel, owner)
end
