local _, P = ...
-- The inspector's "All settings" tab of an editor: the selected part's groups
-- in registry order (size, look, colors, text, when shown, then the part's
-- own) with the real controls (EditorSettingRows). Only a big part (the one
-- with a Basics tab, EditorInspector.Split) folds its groups: the first is
-- open until the user opens others, a closed group shows a one-line summary,
-- and open groups are remembered per part in the menu state
-- (spec.inspectorState, default "MSUF_Suite_Editor_<id>"). A one-page part
-- never folds (owner, 2026-12-01): its groups are plain titles, or no title
-- at all when it has one group; the inspector header's Reset covers them. A group
-- that holds only notes (the hints of settings without a row) is no group for
-- that count and shows no "(0)". A checklist group (registry part field
-- checklist) holds the checkboxes of its items; the checkbox of the item the
-- preview selected is marked (Mark).
--
-- Cost: one panel per part, built on its first open; its rows are built when
-- their group first opens on a scope and reused for every scope that lists
-- them. The rows' refreshers stay with the rows, and the one page refresher
-- runs only the shown panel's open rows. Nothing runs per frame.
-- P.EditorAllSettings.New(mod) returns mod.allSettings (P.NameplatesAllSettings).
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local EditorAllSettings = {}
P.EditorAllSettings = EditorAllSettings
local HEADER, LABEL, SUMMARY, GROUP_GAP, BODY_GAP, EDGE = 26, 20, 18, 6, 4, 8
local FOLD_INDENT = 20
-- A group's header: folding (a big part), a plain title (a one-page part with
-- several groups) or none (a one-page part's only group).
local STYLE_FOLD, STYLE_LABEL, STYLE_NONE = "fold", "label", "none"
local Impl = {}

-- The inspector's remembered tab and open groups, per part.
function Impl.State(mod)
    local name = mod.spec.inspectorState or ("MSUF_Suite_Editor_" .. mod.id)
    local state = P.Suite.HostBridge.GetPersistentMenuState(M, name)
    state.partTab = state.partTab or {}
    state.open = state.open or {}
    return state
end

-- A folding group the player has opened, or the big part's first group.
local Links
local function IsOpen(mod, part, group, index)
    local open = Impl.State(mod).open[part.key]
    local value = open and open[group.id]
    if value == nil then return index == 1 end
    return value == true
end

local function SetOpen(mod, part, group, open)
    local state = Impl.State(mod)
    state.open[part.key] = state.open[part.key] or {}
    state.open[part.key][group.id] = open == true
end

------------------------------------------------------------------ summaries
-- A group's setting rows the module shows on the current scope (adapter.RowShown; else the whole
-- plan); its notes (the hints of settings the preview edits) are no setting rows.
local function Plan(mod, group)
    local rowShown, scope, shown = mod.adapter.RowShown, P.EditorRegistry.Scope(mod), {}
    for _, spec in ipairs(group.plan or {}) do
        if not spec.note and (not rowShown or rowShown(spec, scope) ~= false) then shown[#shown + 1] = spec end
    end
    return shown
end

-- Two or three current values, for a closed group.
local function Summary(mod, group)
    local parts, plan = {}, Plan(mod, group)
    local scope = P.EditorRegistry.Scope(mod)
    for _, spec in ipairs(plan) do
        local key, item = spec.keys[1], spec.checklist
        local rule = not spec.overlay and not spec.editor and mod.rows.Rule(key)
        if item then
            local _, on, mixed = mod.rows.Presence(item, scope)
            local state = mixed and "Mixed" or on and "On" or "Off"
            parts[#parts + 1] = Tr(mod.registry.Label(item, scope) or item.label) .. " " .. Tr(state)
        elseif rule and not rule.color then
            local label = rule.short or rule.label
            parts[#parts + 1] = Tr(label) .. " " .. mod.rows.Format(key)
        end
        if #parts == 3 then break end
    end
    if #parts == 0 then return #plan > 0 and Tr("%d settings"):format(#plan) or "" end
    return table.concat(parts, " \194\183 ")
end

------------------------------------------------------------------ groups
local function CountChanged(mod, group)
    local count = 0
    for _, spec in ipairs(Plan(mod, group)) do
        for _, key in ipairs(spec.keys) do
            if mod.rows.Changed(key) then count = count + 1 end
        end
    end
    return count
end

-- Only a folding header has the caret and the row count; a closed one also
-- says how many of its settings differ from the Look. Resetting stays with
-- the rows' undo marks and the inspector's Reset (owner: one reset each).
local function PaintHeader(mod, group)
    local fold = group.style == STYLE_FOLD
    group.chevron:SetShown(fold)
    group.count:SetShown(fold)
    if not fold then return end
    P.FoldArrow(group.chevron, group.open)
    local rows = #Plan(mod, group)
    local text = rows > 0 and ("(%d)"):format(rows) or ""
    local changed = group.open and 0 or CountChanged(mod, group)
    if changed > 0 then text = text .. "   " .. Tr("%d changed"):format(changed) end
    group.count:SetText(text)
end

local function NewGroup(mod, ui, panel, registryGroup)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, panel.frame))
    frame:SetWidth(panel.width)
    local group = { registry = registryGroup, frame = frame, rows = {} }
    local header = PixelLayoutRegion(CreateFrame("Button", nil, frame))
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    header:SetHeight(HEADER)
    HM.SkipHistoryCheckpoint(header)
    local line = header:CreateTexture(nil, "BACKGROUND")
    local soft = T.colors.borderSoft or T.colors.muted
    line:SetColorTexture(soft[1], soft[2], soft[3], 0.6)
    line:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    line:SetHeight(1)
    -- MSUF's fold caret (the sidebar's texture: the fonts have no triangles).
    group.chevron = PixelLayoutRegion(header:CreateTexture(nil, "OVERLAY"))
    group.chevron:SetSize(10, 10)
    group.chevron:SetPoint("LEFT", header, "LEFT", 5, 0)
    group.title = T.Font(header, "GameFontNormal", registryGroup.title or registryGroup.id, T.colors.text, "card")
    group.count = T.Font(header, "GameFontDisableSmall", "", T.colors.muted)
    group.count:SetPoint("LEFT", group.title, "RIGHT", 6, 0)
    header:SetScript("OnClick", function()
        if P.Combat() and not group.built then return end
        SetOpen(mod, panel.part, registryGroup, not group.open)
        mod.allSettings.Layout(ui, panel)
        if group.open then P.BasicsPanel.Opened(group.body) end
        HM.PlayMenuClickSound()
    end)
    group.header = header
    group.summary = T.Font(frame, "GameFontDisableSmall", "", T.colors.muted)
    group.summary:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 20, -3)
    group.summary:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -4, -3)
    group.summary:SetJustifyH("LEFT")
    group.summary:SetWordWrap(false)
    group.body = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    panel.groups[registryGroup.id] = group
    return group
end

local function RowEnv(mod, ui, panel, group)
    return { ctx = ui.ctx, ui = ui, part = panel.part, parent = group.body, width = panel.width, scope = panel.kind,
        sectionId = mod.rows.SectionId(panel.part, group.registry) }
end

-- A row per control and key set: one overlay button per overlay (its
-- settings follow the scope), one control per setting otherwise.
local function EnsureRow(mod, ui, panel, group, spec)
    local cacheKey = spec.overlay and spec.id or spec.id .. "|" .. table.concat(spec.keys, ",")
    local row = group.rows[cacheKey]
    if not row then
        if P.Combat() then return nil end
        row = mod.rows.Build(RowEnv(mod, ui, panel, group), spec)
        group.rows[cacheKey] = row
    end
    row.spec, row.keys = spec, spec.keys
    for _, key in ipairs(spec.keys) do panel.rowByKey[key] = row end
    return row
end

-- The open group's rows for the panel's scope, top to bottom.
local function LayoutRows(mod, ui, panel, group)
    local y, shown = 0, {}
    group.shown = {}
    -- adapter.RowShown(spec, scope) -> false leaves a row out (DataTexts: a place's data-specific rows).
    local rowShown = mod.adapter.RowShown
    for _, spec in ipairs(group.plan) do
        local row = (not rowShown or rowShown(spec, panel.kind) ~= false) and EnsureRow(mod, ui, panel, group, spec) or nil
        if row then
            shown[row] = true
            group.shown[#group.shown + 1] = row
        end
    end
    for _, row in pairs(group.rows) do
        if not shown[row] then row.frame:Hide() end
    end
    y = P.EditorSettingRows.PlaceGroup(group, group.body, group.shown, panel.width, y)
    group.built = true
    group.body:SetHeight(math.max(1, -y))
    return -y
end

-- The header for `style` and the body under it; only a folding header takes clicks.
local function PlaceHeader(group, style)
    if group.style == style then return end
    group.style = style
    local header, height = group.header, style == STYLE_FOLD and HEADER or LABEL
    header:SetShown(style ~= STYLE_NONE)
    header:EnableMouse(style == STYLE_FOLD)
    header:SetHeight(height)
    group.title:ClearAllPoints()
    group.title:SetPoint("LEFT", header, "LEFT", style == STYLE_FOLD and FOLD_INDENT or 0, 0)
    group.bodyTop = style == STYLE_NONE and 0 or height + BODY_GAP
    group.body:ClearAllPoints()
    group.body:SetPoint("TOPLEFT", group.frame, "TOPLEFT", 0, -group.bodyTop)
    group.body:SetPoint("TOPRIGHT", group.frame, "TOPRIGHT", 0, -group.bodyTop)
end

local function LayoutGroup(mod, ui, panel, group, open, style)
    PlaceHeader(group, style)
    group.open = open
    PaintHeader(mod, group)
    group.body:SetShown(open)
    group.summary:SetShown(not open)
    local height
    if open then
        height = group.bodyTop + LayoutRows(mod, ui, panel, group)
    else
        group.shown = {}
        group.summary:SetText(Summary(mod, group))
        height = HEADER + SUMMARY
    end
    group.height = height
    group.frame:SetHeight(height)
    return height
end

------------------------------------------------------------------ panels
local function Holder(ui) return ui.inspector and ui.inspector.allHolder end

-- The module's link rows of the part (adapter.BasicsLinks) under the groups of
-- a one-page part; a big part has them under Basics. Built once per panel and scope.
function Links(mod, ui, panel, single, y)
    local hook = mod.adapter.BasicsLinks
    local scope, frames = tostring(panel.kind), panel.links or {}
    panel.links = frames
    for key, other in pairs(frames) do other:SetShown(single and key == scope) end
    if not (hook and single) then return y end
    local frame = frames[scope]
    if not frame then
        frame = PixelLayoutRegion(CreateFrame("Frame", nil, panel.frame))
        frames[scope] = frame
        frame:SetWidth(panel.width)
        frame.height = -((hook(ui, frame, panel.part, panel.kind, 0, panel.width - 32)) or 0)
        frame:SetHeight(math.max(1, frame.height))
    end
    if frame.height <= 0 then return y end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", panel.frame, "TOPLEFT", 0, y)
    return y - frame.height - GROUP_GAP
end

local function NewPanel(mod, ui, holder, part)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, holder.content))
    frame:SetPoint("TOPLEFT", holder.content, "TOPLEFT", EDGE, 0)
    frame:SetPoint("TOPRIGHT", holder.content, "TOPRIGHT", -EDGE, 0)
    -- Rows are built at the inspector's width (inspector WIDTH, NARROW_WIDTH in
    -- narrow windows); a new width drops the panels (Discard).
    local base = holder.clip:GetWidth() or 0
    if base < 200 then base = ui.inspector:GetWidth() or 0 end
    if base < 200 then base = mod.inspector.WIDTH end
    local width = math.floor(math.max(240, base - 2 * EDGE - 10))
    local panel = { part = part, frame = frame, width = width, groups = {}, rowByKey = {}, order = {}, plans = {} }
    holder.panels[part.key] = panel
    return panel
end

-- Only visible rows occupy space. Note-only groups still show the note and do not count as a settings group.
local function VisibleGroup(plan, rowShown, scope)
    local notes = false
    for _, spec in ipairs(plan) do
        if not rowShown or rowShown(spec, scope) ~= false then
            if not spec.note then return true, true end
            notes = true
        end
    end
    return notes, false
end

-- Places the panel's groups for its scope; returns its height.
function Impl.Layout(mod, ui, panel)
    local holder = Holder(ui)
    local suiteFont = mod.rows.SuiteFont()
    panel.suiteFont = suiteFont
    local y, shown = 0, {}
    panel.order = {}
    local planKey = tostring(panel.kind) .. (suiteFont and ":suite" or "")
    local plans = panel.plans[planKey] or {}
    panel.plans[planKey] = plans
    local single = not mod.inspector.Split(ui, panel.part, panel.kind)
    local filled, settingsGroups, counted = {}, {}, 0
    for _, registryGroup in ipairs(mod.registry.GroupsFor(panel.part, panel.kind)) do
        local plan = plans[registryGroup.id] or mod.rows.Plan(panel.part, registryGroup, panel.kind, suiteFont)
        plans[registryGroup.id] = plan
        local visible, settings = VisibleGroup(plan, mod.adapter.RowShown, panel.kind)
        if visible then filled[#filled + 1] = registryGroup end
        if settings then settingsGroups[registryGroup.id], counted = true, counted + 1 end
    end
    local style = not single and STYLE_FOLD or (counted > 1 and STYLE_LABEL or STYLE_NONE)
    for index, registryGroup in ipairs(filled) do
        local group = panel.groups[registryGroup.id] or NewGroup(mod, ui, panel, registryGroup)
        group.plan, shown[group] = plans[registryGroup.id], true
        panel.order[#panel.order + 1] = group
        group.frame:ClearAllPoints()
        group.frame:SetPoint("TOPLEFT", panel.frame, "TOPLEFT", 0, y)
        group.frame:SetPoint("TOPRIGHT", panel.frame, "TOPRIGHT", 0, y)
        group.top = -y
        local header = settingsGroups[registryGroup.id] and style or STYLE_NONE
        local open = header ~= STYLE_FOLD or IsOpen(mod, panel.part, registryGroup, index)
        y = y - LayoutGroup(mod, ui, panel, group, open, header) - GROUP_GAP
    end
    for _, group in pairs(panel.groups) do group.frame:SetShown(shown[group] == true) end
    y = Links(mod, ui, panel, single, y)
    panel.height = math.max(1, -y)
    panel.frame:SetHeight(panel.height)
    if holder and holder.current == panel then
        holder.contentHeight = panel.height
        P.BasicsPanel.Scroll(holder, holder.offset or 0, true)
    end
    return panel.height
end

-- Shows the part's panel for a scope (built on its first open).
function Impl.Show(mod, ui, part, kind)
    local holder = Holder(ui)
    if not holder then return nil end
    local panel = holder.panels[part.key]
    if not panel then
        if P.Combat() then return nil end
        panel = NewPanel(mod, ui, holder, part)
    end
    local entering = holder.current ~= panel or not panel.frame:IsShown()
    if holder.current ~= panel then
        if holder.current then holder.current.frame:Hide() end
        holder.current, holder.offset = panel, 0
    end
    panel.kind = kind
    panel.frame:Show()
    if entering then P.BasicsPanel.Opened(panel.frame) end
    holder.empty:Hide()
    mod.allSettings.Layout(ui, panel)
    return panel
end

function Impl.Current(_, ui)
    local holder = Holder(ui)
    return holder and holder.current
end

-- Drops every cached panel (the inspector changed width; the inspector
-- builds the shown one again). Their controls leave the search first, so a
-- setting's rebuilt row is its only search identity.
function Impl.Discard(_, ui)
    local holder = Holder(ui)
    if not holder then return end
    for _, panel in pairs(holder.panels) do
        panel.frame:Hide()
        for _, group in pairs(panel.groups) do
            for _, row in pairs(group.rows) do
                for _, widget in ipairs(row.widgets) do HM.ExcludeFromSearch(widget, panel.frame) end
            end
        end
    end
    holder.panels, holder.current, holder.offset = {}, nil, 0
end

-- The shown panel's open rows, headers and summaries, after a write.
function Impl.Refresh(mod, ui)
    local holder = Holder(ui)
    local panel = holder and holder.current
    if not panel or not holder:IsVisible() then return end
    if panel.suiteFont ~= mod.rows.SuiteFont() then return mod.allSettings.Layout(ui, panel) end
    for _, group in ipairs(panel.order) do
        if group.open then
            for _, row in ipairs(group.shown) do mod.rows.Refresh(row) end
        else
            group.summary:SetText(Summary(mod, group))
        end
        PaintHeader(mod, group)
    end
end

-- The inspector's All settings area: a scrolling clip below its tabs.
function Impl.Attach(mod, ui, inspector)
    local holder = PixelLayoutRegion(CreateFrame("Frame", nil, inspector))
    inspector.allHolder = holder
    P.BasicsPanel.Attach(holder, Tr("Select a part to see its settings."))
    holder.clip:SetAllPoints(holder)
    M.TrackRefresh(ui.ctx, function() mod.allSettings.Refresh(ui) end)
    holder:Hide()
    return holder
end

------------------------------------------------------------------ reveal
local function FindRow(group, key)
    for _, row in ipairs(group.shown or {}) do
        for _, candidate in ipairs(row.keys) do
            if candidate == key then return row end
        end
    end
end

-- Scrolls the clip so `top`..`top + height` (content offsets) shows.
local function EnsureVisible(holder, top, height)
    local visible = holder.clip:GetHeight() or 0
    local offset = holder.offset or 0
    if top < offset then
        offset = top - EDGE
    elseif top + height > offset + visible then
        offset = top + height - visible + EDGE
    end
    P.BasicsPanel.Scroll(holder, offset)
end

-- A shown row's offset from the top of the panel's scrolling content.
function Impl.Offset(mod, ui, row)
    local panel = mod.allSettings.Current(ui)
    for _, group in ipairs(panel and panel.order or {}) do
        for _, shown in ipairs(group.shown or {}) do
            if shown == row then return group.top + group.bodyTop + row.top end
        end
    end
end

-- Opens the group that holds `key` on the shown panel, scrolls its row into
-- view and returns the row (an overlay setting returns its overlay's row).
function Impl.Reveal(mod, ui, key, opts)
    local holder, panel = Holder(ui), mod.allSettings.Current(ui)
    local part, registryGroup = mod.registry.HomeOf(key)
    if not panel or not part or panel.part ~= part then return nil end
    if P.Combat() and not (panel.groups[registryGroup.id] and panel.groups[registryGroup.id].built) then return nil end
    SetOpen(mod, part, registryGroup, true)
    mod.allSettings.Layout(ui, panel)
    local group = panel.groups[registryGroup.id]
    if not group or not group.frame:IsShown() then return nil end
    local row = FindRow(group, key)
    if not row then
        EnsureVisible(holder, group.top, HEADER)
        return nil, group
    end
    EnsureVisible(holder, group.top + group.bodyTop + row.top, row.height)
    if not (opts and opts.quiet) then
        mod.rows.Flash(row)
        if not (opts and opts.focus == false) then mod.rows.Focus(row) end
    end
    return row, group
end

-- Marks the checkbox row of a checklist item's switch (the preview selected the item): its group opens, the
-- row scrolls into view, pulses and keeps a quiet fill. nil (or a key without a row) clears the mark.
function Impl.Mark(mod, ui, key)
    local holder = Holder(ui)
    if not holder then return end
    mod.rows.Mark(holder.marked, false)
    holder.marked = key and mod.allSettings.Reveal(ui, key, { focus = false }) or nil
    mod.rows.Mark(holder.marked, true)
end

function Impl.Marked(_, ui)
    local holder = Holder(ui)
    return holder ~= nil and holder.marked ~= nil
end

-- Opens one group (a legacy section id lands here) and scrolls to it.
function Impl.RevealGroup(mod, ui, groupId)
    local holder, panel = Holder(ui), mod.allSettings.Current(ui)
    local registryGroup = panel and panel.part.groupById[groupId]
    if not registryGroup then return nil end
    SetOpen(mod, panel.part, registryGroup, true)
    mod.allSettings.Layout(ui, panel)
    local group = panel.groups[groupId]
    if not group or not group.frame:IsShown() then return nil end
    EnsureVisible(holder, group.top, math.min(group.height, HEADER * 3))
    return group
end

function EditorAllSettings.New(mod)
    local allSettings = P.EditorRegistry.Bind(Impl, mod)
    mod.allSettings = allSettings
    return allSettings
end
