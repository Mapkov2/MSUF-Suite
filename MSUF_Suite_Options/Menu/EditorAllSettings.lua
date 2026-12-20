local _, P = ...
-- The inspector's "All settings" tab of an editor: the selected part's groups
-- in registry order (size, look, colors, text, when shown, then the part's
-- own) with the real controls (EditorSettingRows). A group's heading is the
-- parts list's (List.Heading, List.FoldHeader, List.HeadingLook), as in MSUF
-- 8.0's full list: every group of one or more setting rows folds on every part
-- (a click folds or opens it with the host's fold motion, a Shift-click all of
-- the part at once), and a group that holds only notes (the hints of settings
-- without a row) has no heading. A folded group keeps its row count and how many
-- of its settings differ from the Look. Never set, every group of a one-page
-- part is open and only the first of a big part (the one with a Basics tab,
-- EditorInspector.Split); the menu state (spec.inspectorState, default
-- "MSUF_Suite_Editor_<id>") keeps only what the player, a reveal or a
-- Shift-click set. A row whose registry `requires` names a switch above it in
-- its group sits one step (INDENT) under it. A checklist group (registry part
-- field checklist) holds the checkboxes of its items; the checkbox of the item
-- the preview selected is marked (Mark).
--
-- Cost: one panel per part, built on its first open; its rows are built when
-- their group first opens on a scope (a folded group builds none) and reused
-- for every scope that lists them. The rows' refreshers stay with the rows,
-- and the one page refresher runs only the shown panel's open rows. Nothing
-- runs per frame but a moving fold (the host's 150 ms driver).
-- P.EditorAllSettings.New(mod) returns mod.allSettings (P.NameplatesAllSettings).
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local EditorAllSettings = {}
P.EditorAllSettings = EditorAllSettings
-- GROUP_GAP: between groups, on top of a row's own room under its
-- control and the next heading's 6 units of air: more than the 6 between a rule and its first row (the rule's 2 and
-- BODY_GAP); SCROLL_ROOM: the scroll thumb's lane right of the rows, where Basics' rows end too; MARGIN: what a reveal
-- keeps above or below its row; INDENT: a dependent row's step under its switch (ElementList's child-row step).
local GROUP_GAP, BODY_GAP, SCROLL_ROOM, MARGIN, INDENT = 8, 4, 10, 8, 12
-- A group's heading: folding (one or more setting rows) or none (notes only).
-- A homes page (EditorHomes.lua) adds a title that does not fold: its open sections and captions.
local STYLE_FOLD, STYLE_NONE, STYLE_TITLE = "fold", "none", "title"
local Impl = {}

local function Holder(ui) return ui.inspector and ui.inspector.allHolder end

-- The inspector's remembered tab and open groups, per part.
function Impl.State(mod)
    local name = mod.spec.inspectorState or ("MSUF_Suite_Editor_" .. mod.id)
    local state = P.Suite.HostBridge.GetPersistentMenuState(M, name)
    state.partTab = state.partTab or {}
    state.open = state.open or {}
    return state
end

-- A folding group the player, a reveal or a Shift-click opened or closed; never set, every group of a one-page part
-- (`single`) and a big part's first group are open.
local Links, OpenFocus
local function IsOpen(open, group, index, single)
    local value = open and open[group.id]
    if value == nil and group.closed ~= nil then return not group.closed end
    if value == nil then return single or index == 1 end
    return value == true
end

local function SetOpen(mod, part, group, open)
    local state = Impl.State(mod)
    state.open[part.key] = state.open[part.key] or {}
    state.open[part.key][group.id] = open == true
end

------------------------------------------------------------------ groups
-- A group's setting rows the module shows on the current scope (adapter.RowShown; else the whole
-- plan); its notes (the hints of settings the preview edits) are no setting rows.
local function Plan(mod, group)
    local rowShown, scope, shown = mod.adapter.RowShown, P.EditorRegistry.Scope(mod), {}
    for _, spec in ipairs(group.plan or {}) do
        if not spec.note and (not rowShown or rowShown(spec, scope) ~= false) then shown[#shown + 1] = spec end
    end
    return shown
end
local function CountChanged(mod, group, plan)
    local count = 0
    for _, spec in ipairs(plan or Plan(mod, group)) do
        for _, key in ipairs(spec.keys) do
            if mod.rows.Changed(key) then count = count + 1 end
        end
    end
    return count
end

-- A folding heading's caret, its row count and, folded, how many of its settings differ from the Look. Resetting
-- stays with the rows' undo marks and the inspector's Reset (owner: one reset each).
-- A homes section's heading also carries the ::: of its colors (EditorHomesList.PaintColors), on any style.
local function PaintCount(mod, group)
    P.ElementList.PaintFold(group.header, not group.open)
    if group.registry.section and P.EditorHomesList.PaintHeader(mod, group) then return end
    local plan = Plan(mod, group)
    local rows = #plan
    local text = rows > 0 and ("(%d)"):format(rows) or ""
    local changed = group.open and 0 or CountChanged(mod, group, plan)
    if changed > 0 then text = text .. "   " .. Tr("%d changed"):format(changed) end
    group.count:SetText(text)
end

local function PaintHeader(mod, group)
    local fold, headed = group.style == STYLE_FOLD, group.registry.headed == true
    group.count:SetShown(fold or headed)
    if fold then PaintCount(mod, group)
    elseif headed then P.EditorHomesList.PaintHeader(mod, group)
    elseif group.header.homeSwitch then group.header.homeSwitch:Hide() end
    if group.registry.section then P.EditorHomesList.PaintColors(mod, group) end
end

-- A group's frame (or the links under the groups) `top` px under the panel's top.
local function Place(frame, panel, top)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", panel.frame, "TOPLEFT", 0, -top)
end

-- What follows a folding group slides with its edge (`delta`: px it stands under its laid-out place).
local function Follow(panel, group, delta)
    local after = false
    for _, other in ipairs(panel.order) do
        if after then Place(other.frame, panel, other.top + delta) end
        after = after or other == group
    end
    if panel.linkFrame then Place(panel.linkFrame, panel, panel.linkFrame.top + delta) end
end

-- A fold step (at: 0 where the group stood, 1 laid out): the group's height follows, its rows show once the fold's
-- edge has passed them, what follows slides and the scroll height follows. At rest the panel stands as laid out.
local function PaintFold(driver)
    local fold = driver.suiteAllFold
    local group, panel, holder = fold.group, fold.panel, fold.holder
    if not group then return end
    local moving = driver:GetScript("OnUpdate") ~= nil
    local height = moving and fold.from + (group.height - fold.from) * driver.channels[1].value or group.height
    group.frame:SetHeight(height)
    local edge = height - group.bodyTop + 0.01
    for _, row in ipairs(fold.rows) do row.frame:SetShown(not moving or row.top + row.height <= edge) end
    group.body:SetShown(moving or group.open)
    Follow(panel, group, height - group.height)
    if holder.current == panel then
        holder.contentHeight = panel.height + height - group.height
        P.BasicsPanel.Scroll(holder, holder.offset or 0, true)
    end
    if not moving then fold.group, fold.rows = nil, nil end
end

local function StopFold(holder)
    local fold = holder and holder.allFold
    if fold and fold.group then fold.driver:Stop() end
end

-- Opens or closes one group with Menu2's fold (W.CreateLayoutMotion + W.PlayLayoutMotion, 150 ms) from the height it
-- stands at; "Reduce menu motion" or a host without the helpers lays the panel out at once.
local function Fold(mod, ui, panel, group, open)
    local holder, W = Holder(ui), P.W
    local from, rows = group.frame:GetHeight(), group.shown
    SetOpen(mod, panel.part, group.registry, open)
    mod.allSettings.Layout(ui, panel)
    if not (W.CreateLayoutMotion and W.PlayLayoutMotion) or P.Suite.HostBridge.MenuReducedMotion() then
        if open then P.BasicsPanel.Opened(group.body) end
        return
    end
    local fold = holder.allFold
    if not fold then
        fold = { holder = holder, driver = W.CreateLayoutMotion(holder, PaintFold) }
        fold.driver.suiteAllFold, fold.driver.channels[1] = fold, { value = 0, velocity = 0, target = 1 }
        holder.allFold = fold
    end
    fold.group, fold.panel, fold.from, fold.rows = group, panel, from, open and group.shown or rows or {}
    local at = fold.driver.channels[1]
    at.value, at.velocity, at.target = 0, 0, 1
    W.PlayLayoutMotion(fold.driver)
    PaintFold(fold.driver)
end

-- Shift-click on a heading (8.0's FoldAll): folds every group of the part when one is open, else opens them all, at
-- once; the clicked heading keeps its place in the view. In combat a group without rows stays folded.
local function FoldAll(mod, ui, panel, clicked)
    local holder, open = Holder(ui), true
    for _, group in ipairs(panel.order) do
        if group.style == STYLE_FOLD and group.open then open = false end
    end
    for _, group in ipairs(panel.order) do
        if group.style == STYLE_FOLD and (not open or group.built or not P.Combat()) then
            SetOpen(mod, panel.part, group.registry, open)
        end
    end
    local at = clicked and clicked.top - (holder.offset or 0)
    mod.allSettings.Layout(ui, panel)
    P.BasicsPanel.Scroll(holder, clicked and clicked.top - at or 0)
end

local function Toggle(mod, ui, panel, group)
    if group.style ~= STYLE_FOLD then return end
    if IsShiftKeyDown() then return FoldAll(mod, ui, panel, group) end
    if P.Combat() and not group.built then return end
    Fold(mod, ui, panel, group, not group.open)
end

-- A group's fold, built the first time it folds on a scope: the caret, hover and click (List.FoldHeader)
-- and the fold tooltip.
local function Foldable(mod, ui, panel, group)
    local header = group.header
    P.ElementList.FoldHeader(header, function() Toggle(mod, ui, panel, group) end)
    if M.AddTooltip then
        M.AddTooltip(header, "Click: fold or open this section", "Shift-click: fold or open all sections", { hook = true })
    end
    group.chevron = header.fold
end

local function NewGroup(panel, registryGroup)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, panel.frame))
    frame:SetWidth(panel.width)
    local group = { registry = registryGroup, frame = frame, rows = {} }
    local header = PixelLayoutRegion(P.ElementList.Heading(frame, registryGroup.title or registryGroup.id, true))
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    -- The rule and count end where the rows' controls end, left of their reset slot: one right edge.
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -P.EditorSettingRows.RESET_SLOT, 0)
    header.title:SetJustifyH("LEFT")
    header.title:SetWordWrap(false)
    group.header, group.title, group.count = header, header.title, header.count
    group.body = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    panel.groups[registryGroup.id] = group
    return group
end

-- A homes page's rows carry their own part and group (spec.part, spec.registryGroup).
local function RowEnv(mod, ui, panel, group, spec)
    local part = spec.part or panel.part
    return { ctx = ui.ctx, ui = ui, part = part, parent = group.body, width = panel.width, scope = panel.kind, group = group,
        sectionId = mod.rows.SectionId(part, spec.registryGroup or group.registry) }
end

-- A row whose registry `requires` names a switch (a setting that is on or off) that a row above it in its group holds
-- on the scope sits one step under it; a look-alike dependency the registry does not declare stays flush.
local function Under(mod, group, spec, scope)
    local requires, rowShown = spec.record and spec.record.requires, mod.adapter.RowShown
    if not requires then return 0 end
    local above = {}
    for _, other in ipairs(group.plan) do
        if other == spec then break end
        if not rowShown or rowShown(other, scope) ~= false then
            for _, key in ipairs(other.keys) do above[key] = true end
        end
    end
    for key in requires:gmatch("([^;=]+)=") do
        local rule = above[key] and mod.rows.Rule(key)
        if rule and type(rule.default) == "boolean" then return INDENT end
    end
    return 0
end

-- A row per control and key set: one overlay button per overlay (its
-- settings follow the scope), one control per setting otherwise.
-- A homes page's column holds several parts: one overlay button each (its callback keeps its part); its own editors
-- (tiles, pickers, checkbox lists) keep the scope they were built for, so they are cached per scope.
local function CacheKey(panel, spec)
    if spec.overlay then return spec.id .. "|" .. (spec.part and spec.part.key or "") end
    local key = spec.id .. "|" .. table.concat(spec.keys, ",")
    if panel.part.home and spec.editor then key = key .. "|" .. tostring(panel.kind) end
    return key
end

-- `stale`: the group opens again or its panel shows again; a kept row repaints (a write while it was away).
local function EnsureRow(mod, ui, panel, group, spec, stale)
    local cacheKey = CacheKey(panel, spec)
    local row = group.rows[cacheKey]
    if row and (stale or not row.frame:IsShown()) then mod.rows.Refresh(row) end
    if not row then
        if P.Combat() then return nil end
        local env, indent = RowEnv(mod, ui, panel, group, spec), Under(mod, group, spec, panel.kind)
        env.width = env.width - indent
        row = mod.rows.Build(env, spec)
        row.indent = indent
        group.rows[cacheKey] = row
        -- A shared setting shown here too keeps its one search identity at home (registry Borrow).
        if spec.keys[1] and mod.registry.HomeOf(spec.keys[1]) ~= (spec.part or panel.part) then
            for _, widget in ipairs(row.widgets) do HM.ExcludeFromSearch(widget, panel.frame) end
        end
    end
    row.spec, row.keys = spec, spec.keys
    if row.repaint then row.repaint() end
    -- A note naming a setting (a section's hint) never takes the place of that setting's own row.
    for _, key in ipairs(spec.keys) do
        local other = panel.rowByKey[key]
        if not (spec.note and other and other ~= row and not other.spec.note and other.frame:IsShown()) then panel.rowByKey[key] = row end
    end
    return row
end

-- The open group's rows for the panel's scope, top to bottom.
local function LayoutRows(mod, ui, panel, group)
    local y, shown, stale = 0, {}, group.stale
    group.shown, group.stale = {}, nil
    -- adapter.RowShown(spec, scope) -> false leaves a row out (DataTexts: a place's data-specific rows).
    local rowShown = mod.adapter.RowShown
    for _, spec in ipairs(group.plan) do
        local row = (not rowShown or rowShown(spec, panel.kind) ~= false) and EnsureRow(mod, ui, panel, group, spec, stale) or nil
        if row then
            shown[row] = true
            group.shown[#group.shown + 1] = row
        end
    end
    for _, row in pairs(group.rows) do
        if not shown[row] then row.frame:Hide() end
    end
    y = P.EditorSettingRows.PlaceGroup(group, group.body, group.shown, panel.width, y)
    for _, row in ipairs(group.shown) do
        if row.indent > 0 then row.frame:SetPoint("TOPLEFT", group.body, "TOPLEFT", row.indent, -row.top) end
    end
    group.built = true
    group.body:SetHeight(math.max(1, -y))
    return -y
end

-- The heading for `style` and the body under it; only a folding heading has the caret and takes clicks.
local function PlaceHeader(mod, ui, panel, group, style)
    if group.style == style then return end
    group.style = style
    local header, fold = group.header, style == STYLE_FOLD
    if fold and not header.fold then Foldable(mod, ui, panel, group) end
    header:SetShown(style ~= STYLE_NONE)
    P.ElementList.SetFolds(header, fold)
    group.bodyTop = style == STYLE_NONE and 0 or header.baseHeight + BODY_GAP
    group.body:ClearAllPoints()
    group.body:SetPoint("TOPLEFT", group.frame, "TOPLEFT", 0, -group.bodyTop)
    group.body:SetPoint("TOPRIGHT", group.frame, "TOPRIGHT", 0, -group.bodyTop)
end

local function LayoutGroup(mod, ui, panel, group, open, style)
    PlaceHeader(mod, ui, panel, group, style)
    if open and group.open == false then group.stale = true end
    group.open = open
    PaintHeader(mod, group)
    group.body:SetShown(open)
    local height
    if open then
        height = group.bodyTop + LayoutRows(mod, ui, panel, group)
    else
        group.shown = {}
        height = group.header.baseHeight
    end
    group.height = height
    group.frame:SetHeight(height)
    return height
end

------------------------------------------------------------------ panels
-- The module's link rows of the part (adapter.BasicsLinks) under the groups of
-- a one-page part; a big part has them under Basics. Built once per panel and scope.
function Links(mod, ui, panel, single, top)
    local hook, shortcut = mod.adapter.BasicsLinks, panel.part.row.previewLink
    local scope, frames = tostring(panel.kind), panel.links or {}
    panel.links, panel.linkFrame = frames, nil
    for key, other in pairs(frames) do other:SetShown(single and key == scope) end
    if not (single and (hook or shortcut)) then return top end
    local frame = frames[scope]
    if not frame then
        frame = PixelLayoutRegion(CreateFrame("Frame", nil, panel.frame))
        frames[scope] = frame
        frame:SetWidth(panel.width)
        local room = panel.width - 32
        local y = hook and hook(ui, frame, panel.part, panel.kind, 0, room) or 0
        frame.height = -(shortcut and P.PreviewFields.Shortcut(mod, frame, panel.part, panel.kind, y, room) or y)
        frame:SetHeight(math.max(1, frame.height))
    end
    if frame.height <= 0 then return top end
    frame.top, panel.linkFrame = top, frame
    Place(frame, panel, top)
    return top + frame.height + GROUP_GAP
end

-- The panel's left edge is the holder's, as Basics' rows; its rows end where Basics' rows end.
local function NewPanel(mod, ui, holder, part)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, holder.content))
    frame:SetPoint("TOPLEFT", holder.content, "TOPLEFT", 0, 0)
    frame:SetPoint("TOPRIGHT", holder.content, "TOPRIGHT", 0, 0)
    -- Rows are built at the inspector's width (inspector WIDTH, NARROW_WIDTH in
    -- narrow windows); a new width keeps them for a switch back and builds new ones (Fit).
    local base = holder.clip:GetWidth() or 0
    if base < 200 then base = ui.inspector:GetWidth() or 0 end
    if base < 200 then base = mod.inspector.WIDTH end
    local width = math.floor(math.max(240, base - SCROLL_ROOM))
    local panel = { part = part, frame = frame, width = width, groups = {}, rowByKey = {}, order = {}, plans = {} }
    holder.panels[part.key] = panel
    return panel
end

local function Holds(group, part)
    local colors = group.registry.dotColors
    for _, list in ipairs({ group.plan or {}, colors and colors.specs or {} }) do
        for _, spec in ipairs(list) do
            if spec.part == part then return true end
        end
    end
    return false
end

-- A part of a homes page that is off while its home is on (EditorChips UpdateOffCover, inspector.lockedPart): its
-- sections dim and take no clicks (a click says why), a picker home's every section below the tiles. The tiles and a
-- section heading's switch stay live, so the part can be switched on or another picked; other parts' sections stay.
local function LockGroup(ui, panel, group)
    local part, home = ui.inspector.lockedPart, panel.part.home
    local locked = part ~= nil and home ~= nil and group.registry.id ~= "picker"
        and not home.def.sharedPart and (home.picker or Holds(group, part))
    local head = group.header.homeSwitch ~= nil and group.header.homeSwitch:IsShown()
    group.frame:SetAlpha(locked and not head and 0.38 or 1)
    group.body:SetAlpha(locked and head and 0.38 or 1)
    if locked and not group.offCover then
        group.offCover = CreateFrame("Button", nil, group.frame)
        group.offCover:SetScript("OnClick", function() ui.inspector.NotifyPartOff() end)
    end
    if group.offCover then
        group.offCover:ClearAllPoints()
        group.offCover:SetAllPoints(head and group.body or group.frame)
        group.offCover:SetShown(locked)
        group.offCover:SetFrameLevel((group.frame:GetFrameLevel() or 1) + 40)
    end
end

function Impl.LockPart(_, ui, part)
    if ui.inspector.lockedPart == part then return end
    ui.inspector.lockedPart = part
    local panel = Impl.Current(nil, ui)
    for _, group in ipairs(panel and panel.order or {}) do LockGroup(ui, panel, group) end
end

-- Whether a group shows on the scope (a note shows too) and how many setting rows it has there.
local function Counted(plan, rowShown, scope)
    local visible, rows = false, 0
    for _, spec in ipairs(plan) do
        if not rowShown or rowShown(spec, scope) ~= false then
            visible = true
            if not spec.note then rows = rows + 1 end
        end
    end
    return visible, rows
end

-- Places the panel's groups for its scope; returns its height. A moving fold ends first: the panel stands as laid out.
function Impl.Layout(mod, ui, panel)
    local holder = Holder(ui)
    StopFold(holder)
    local suiteFont = mod.rows.SuiteFont()
    panel.suiteFont = suiteFont
    local top, shown, index, any, folds, openByPart = 0, {}, 0, false, false
    panel.order = {}
    local planKey = tostring(panel.kind) .. (suiteFont and ":suite" or "")
    local plans = panel.plans[planKey] or {}
    panel.plans[planKey] = plans
    local homes = panel.part.home and P.EditorHomes.Of(mod)
    local single = not homes and not mod.inspector.Split(ui, panel.part, panel.kind)
    local groups = homes and homes.Sections(panel.part, panel.kind, suiteFont, panel.focus)
        or mod.registry.ShownGroupsFor(panel.part, panel.kind)
    for _, registryGroup in ipairs(groups) do
        local plan = registryGroup.plan or plans[registryGroup.id] or mod.rows.Plan(panel.part, registryGroup, panel.kind, suiteFont)
        plans[registryGroup.id] = plan
        local visible, rows = Counted(plan, mod.adapter.RowShown, panel.kind)
        -- A homes section with colors and no rows is its heading and ::: alone; one with its part's switch, heading and switch.
        local titled = registryGroup.caption or registryGroup.headed
            or registryGroup.dotColors and registryGroup ~= groups.headerColors
        if visible or titled then
            index = index + 1
            local group = panel.groups[registryGroup.id] or NewGroup(panel, registryGroup)
            -- A home's sections are new tables per scope: the heading's switch follows the shown scope's.
            group.plan, group.top, shown[group], group.registry = plan, top, true, registryGroup
            panel.order[#panel.order + 1] = group
            Place(group.frame, panel, top)
            local style = rows >= 1 and (registryGroup.style or STYLE_FOLD) or titled and STYLE_TITLE or STYLE_NONE
            if style == STYLE_FOLD and not openByPart then openByPart = Impl.State(mod).open end
            local open = style ~= STYLE_FOLD or IsOpen(openByPart[panel.part.key], registryGroup, index, single)
            if style == STYLE_FOLD then any, folds = any or open, true end
            top = top + LayoutGroup(mod, ui, panel, group, open, style) + GROUP_GAP
            LockGroup(ui, panel, group)
        end
    end
    for _, group in pairs(panel.groups) do
        group.frame:SetShown(shown[group] == true)
        -- A group that leaves the column (another picked tile) repaints its kept rows when it comes back.
        if not shown[group] then group.stale = true end
    end
    local view, inspector = P.HM.EditorShell, ui.inspector
    if view and view.FoldButton and inspector.tab == "all" and holder.current == panel and not single and folds and not homes then
        if not inspector.foldButton then
            inspector.foldButton = view.FoldButton(inspector, inspector.allTab, function()
                if holder.current then FoldAll(mod, ui, holder.current) end
            end)
        end
        view.FoldLabel(inspector.foldButton, any, inspector:GetWidth() - inspector.basicsTab:GetWidth() - inspector.allTab:GetWidth())
    end
    top = Links(mod, ui, panel, single, top)
    panel.height = math.max(1, top)
    panel.frame:SetHeight(panel.height)
    if holder and holder.current == panel then
        holder.contentHeight = panel.height
        P.BasicsPanel.Scroll(holder, holder.offset or 0, true)
    end
    return panel.height
end

-- Scrolls the clip so `top`..`top + height` (content offsets) shows.
local function EnsureVisible(holder, top, height)
    local visible = holder.clip:GetHeight() or 0
    local offset = holder.offset or 0
    if height + 2 * MARGIN >= visible then
        -- Align oversized rows at the top even when the previous reveal was below them.
        offset = top
    elseif top < offset then
        offset = top - MARGIN
    elseif top + height > offset + visible then
        offset = top + height - visible + MARGIN
    end
    P.BasicsPanel.Scroll(holder, offset)
end

-- A picker home's tile of `part` on the shown panel and its offset in the content: a widget of the picker row that
-- carries the part, anchored by its top to the row (EditorHomesList PickerRow, a page's adapter.PickerRow).
function Impl.Tile(mod, ui, part)
    local panel = mod.allSettings.Current(ui)
    local group = panel and panel.groups.picker
    for _, row in ipairs(group and group.frame:IsShown() and group.shown or {}) do
        for _, tile in ipairs(row.widgets) do
            local _, to, _, _, y = tile:GetPoint(1)
            if tile.part == part and to == row.frame and y and row.top then return tile, group.top + group.bodyTop + row.top - y end
        end
    end
end

-- Drops cached panels. Their controls leave the search first, so a setting's rebuilt row is its only search identity.
local function Drop(panels)
    for key, panel in pairs(panels) do
        panel.frame:Hide()
        panels[key] = nil
        for _, group in pairs(panel.groups) do
            for _, row in pairs(group.rows) do
                for _, widget in ipairs(row.widgets) do HM.ExcludeFromSearch(widget, panel.frame) end
            end
        end
    end
end

-- Shows the part's panel for a scope (built on its first open). A homes page shows the part's home (or the home a
-- reveal opened for a setting placed in another home: ui.homeShown while the part stays in focus).
function Impl.Show(mod, ui, part, kind)
    local holder, focus = Holder(ui), part
    if not holder then return nil end
    local homes = P.EditorHomes.Of(mod)
    local home = homes and homes.Shown(ui, focus)
    -- A home of another page tab shows only while a jump switches tabs (the new tab's width came first): it builds
    -- nothing at that width, the jump's part shows next.
    if home and not P.EditorHomesList.OnTab(mod, ui, home) then return holder.current end
    if home then part = home.panel end
    local panel = holder.panels[part.key]
    if not panel then
        if P.Combat() then return nil end
        local other = holder.other and holder.other.panels[part.key]
        if other then Drop({ other }) holder.other.panels[part.key] = nil end
        panel = NewPanel(mod, ui, holder, part)
    end
    local entering = holder.current ~= panel or not panel.frame:IsShown()
    if holder.current ~= panel then
        if holder.current then holder.current.frame:Hide() end
        holder.current, holder.offset = panel, 0
    end
    if panel.kind ~= kind then panel.shownSignature = nil end
    -- A homes page: a click in the preview on another part opens that part's section.
    local previewPick = homes and ui.homeFocus ~= nil and ui.homeFocus ~= focus and ui.homePick ~= focus
    local picked = entering or panel.focus ~= focus
    panel.kind, panel.focus, ui.homeFocus = kind, focus, homes and focus or nil
    panel.frame:Show()
    if entering then
        P.BasicsPanel.Opened(panel.frame)
        for _, group in pairs(panel.groups) do group.stale = true end
    end
    holder.empty:Hide()
    mod.allSettings.Layout(ui, panel)
    if previewPick then OpenFocus(mod, ui, panel, focus) end
    -- A picker home: a new pick (a tile, a preview click, a search hit) brings the picked part's tile into view.
    if picked and home and home.picker then
        local tile, top = mod.allSettings.Tile(ui, focus)
        if tile then EnsureVisible(holder, top, tile:GetHeight()) end
    end
    return panel
end

function Impl.Current(_, ui)
    local holder = Holder(ui)
    return holder and holder.current
end

-- The inspector changed width: the panels are built at one width, so the shown one builds again. The last width's
-- panels stay (a page whose tabs set their own width, like Buff Reminders, switches back without a rebuild); a
-- third width drops them, and a part's panel lives at one width only (Show).
function Impl.Fit(_, ui, width)
    local holder = Holder(ui)
    if not holder or holder.width == width then return end
    StopFold(holder)
    if holder.current then holder.current.frame:Hide() end
    local back = holder.other and holder.other.width == width and holder.other.panels
    if holder.other and not back then Drop(holder.other.panels) end
    holder.other = { width = holder.width, panels = holder.panels }
    holder.panels, holder.width, holder.current, holder.offset = back or {}, width, nil, 0
end

-- Drops every cached panel at every width.
function Impl.Discard(_, ui)
    local holder = Holder(ui)
    if not holder then return end
    StopFold(holder)
    Drop(holder.panels)
    if holder.other then Drop(holder.other.panels) end
    holder.current, holder.offset = nil, 0
end

-- The shown panel's open rows and headers, after a write.
function Impl.Refresh(mod, ui)
    local holder = Holder(ui)
    local panel = holder and holder.current
    if not panel or not holder:IsVisible() then return end
    if panel.suiteFont ~= mod.rows.SuiteFont() then return mod.allSettings.Layout(ui, panel) end
    local resize = false
    for _, group in ipairs(panel.order) do
        if group.open then
            for _, row in ipairs(group.shown) do
                local previousHeight = row.height
                mod.rows.Refresh(row)
                if row.height ~= previousHeight or row.linkHeight ~= row.placedLinkHeight then resize = true end
            end
        end
        PaintHeader(mod, group)
    end
    if resize then mod.allSettings.Layout(ui, panel) end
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

-- A homes page: the first section that holds a row of `part` opens (a folded one) and scrolls into view.
function OpenFocus(mod, ui, panel, part)
    for _, group in ipairs(panel.order) do
        for _, spec in ipairs(group.plan) do
            if spec.part == part and not spec.note then
                if group.style == STYLE_FOLD and not group.open then
                    SetOpen(mod, panel.part, group.registry, true)
                    mod.allSettings.Layout(ui, panel)
                end
                EnsureVisible(Holder(ui), group.top, math.min(group.height, group.header.baseHeight * 3))
                return group
            end
        end
    end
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
-- A homes page: the section group of the home that holds `key` (that home's panel shown first).
local function HomeTarget(mod, ui, panel, key)
    local homes = P.EditorHomes.Of(mod)
    local _, home = homes.Place(mod.registry.HomeOf(key), key)
    if home ~= panel.part.home then
        P.EditorHomesList.ShowTab(mod, ui, nil, home)
        ui.homeShown, ui.homeShownFor = home, panel.focus
        -- The inspector's title and Reset and the list's marked row follow the shown home (EditorHomes Shown).
        mod.inspector.Refresh(ui)
        if ui.elementPanel then P.ElementList.Layout(ui.elementPanel) end
        local shown = mod.allSettings.Current(ui)
        panel = shown and shown.part.home == home and shown or mod.allSettings.Show(ui, panel.focus, panel.kind) or panel
    end
    return panel, homes.GroupOf(panel.part, key, panel.kind, mod.rows.SuiteFont(), panel.focus)
end

function Impl.Reveal(mod, ui, key, opts)
    local holder, panel = Holder(ui), mod.allSettings.Current(ui)
    local part, registryGroup = mod.registry.HomeOf(key)
    if not panel or not part then return nil end
    if panel.part.home then
        panel, registryGroup = HomeTarget(mod, ui, panel, key)
        if not registryGroup then return nil end
        if registryGroup == ui.inspector.colorGroup then return nil, ui.inspector.headerPalette end
        part = panel.part
    elseif panel.part ~= part then
        if not mod.registry.InPart(key, panel.part) then return nil end
        part, registryGroup = panel.part, panel.part.groupById[registryGroup.id]
        if not registryGroup then return nil end
    end
    if P.Combat() and not (panel.groups[registryGroup.id] and panel.groups[registryGroup.id].built) then return nil end
    SetOpen(mod, part, registryGroup, true)
    mod.allSettings.Layout(ui, panel)
    local group = panel.groups[registryGroup.id]
    if not group or not group.frame:IsShown() then return nil end
    local row = FindRow(group, key)
    if not row then
        EnsureVisible(holder, group.top, group.header.baseHeight)
        return nil, group
    end
    EnsureVisible(holder, group.top + group.bodyTop + row.top, row.height)
    if not (opts and opts.quiet) or (opts and opts.beacon) then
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

local function SetResetMark(frame, on)
    if not (frame and frame.CreateTexture) then return end
    if on and not frame._msufResetMark then
        local c = T.colors.warning or T.colors.accent or T.colors.text
        local mark = frame:CreateTexture(nil, "BACKGROUND")
        mark:SetAllPoints(frame)
        mark:SetColorTexture(c[1], c[2], c[3], 0.18)
        frame._msufResetMark = mark
    end
    if frame._msufResetMark then frame._msufResetMark:SetShown(on == true) end
end

local function HasResetKey(keySet, entry)
    if not (keySet and entry and entry.keys) then return false end
    for _, key in ipairs(entry.keys) do if keySet[key] then return true end end
    return false
end

-- Show which rows, section headings and pinned colors the inspector would reset.
function Impl.HighlightReset(mod, ui, keys, basicsPanel)
    local keySet
    if keys and #keys > 0 then
        keySet = {}
        for _, key in ipairs(keys) do keySet[key] = true end
    end
    local inspector = ui.inspector
    SetResetMark(inspector.colorDots, HasResetKey(keySet, inspector.colorGroup))
    local panel = mod.allSettings.Current(ui)
    for _, group in ipairs(panel and panel.order or {}) do
        local groupHit = HasResetKey(keySet, group.registry.dotColors)
        if group.open then
            for _, row in ipairs(group.shown or {}) do
                SetResetMark(row.frame, HasResetKey(keySet, row))
            end
        elseif keySet and not groupHit then
            for _, spec in ipairs(group.plan or {}) do
                if HasResetKey(keySet, spec) then groupHit = true break end
            end
        end
        SetResetMark(group.header, groupHit)
    end
    for _, entry in ipairs(basicsPanel and basicsPanel.resetMarks or {}) do
        SetResetMark(entry.frame, HasResetKey(keySet, entry))
    end
end

-- Opens one group (a legacy section id lands here) and scrolls to it.
function Impl.RevealGroup(mod, ui, groupId)
    local holder, panel = Holder(ui), mod.allSettings.Current(ui)
    local homes = panel and panel.part.home and P.EditorHomes.Of(mod)
    local registryGroup = homes and homes.GroupOfGroup(panel.part, panel.focus, groupId, panel.kind, mod.rows.SuiteFont(), panel.focus)
        or panel and not homes and panel.part.groupById[groupId]
    if not registryGroup then return nil end
    if registryGroup == ui.inspector.colorGroup then return ui.inspector.headerPalette end
    SetOpen(mod, panel.part, registryGroup, true)
    mod.allSettings.Layout(ui, panel)
    local group = panel.groups[registryGroup.id]
    if not group or not group.frame:IsShown() then return nil end
    EnsureVisible(holder, group.top, math.min(group.height, group.header.baseHeight * 3))
    return group
end

function EditorAllSettings.New(mod)
    local allSettings = P.EditorRegistry.Bind(Impl, mod)
    mod.allSettings = allSettings
    return allSettings
end
