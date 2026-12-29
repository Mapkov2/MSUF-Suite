local _, P = ...
-- The top bar of an editor page (pattern v2): the scope tabs on the left
-- (MSUF's scope selector; plate kinds, bars, slots), then the module's own
-- buttons on the right, in a sticky page header. The page's search lives in
-- its parts list (ElementListSearch.lua), not here.
--   TopBar.Header(ctx, builder, mod, opts) -> ui (nil on a host without the
--     selector or the builder's flow entries). opts: ui (the table to fill),
--     values ({ value, text } tabs; none without scopes), get(), set(value),
--     room(width) (px the right side needs), actions(head, ui, width) (the
--     module's buttons), meta (the selector's P.Meta, optional).
--   TopBar.Actions(ctx, head, shell, spec) builds the module's own controls at the head's right edge, one
--     home for every kind of action and the same order on every page, left to right: the buttons
--     (spec.buttons, a conditional one first), the named "More" menu (spec.more, only for overflow) and
--     the module switch (spec.switch) at the very edge. spec: page, module (the search identities),
--     buttons = { { id, label, click(), press(button) (instead of click), enabled() -> bool, role =
--     "success" | "destructive", meta (the button's P.Meta), shown() -> bool, after(button) } },
--     more = function(menu) (its entries),
--     switch = { page, shown() -> bool (the page's All tab; always when absent), meta }: the page's big module
--     switch (Menu/ModuleSwitch.lua), nil where the page has none; flow = true keeps the shown controls
--     right-aligned (a page whose row depends on the tab and has no header fit): its tab change calls
--     shell.refreshActions().
--     TopBar.Room(width, spec) is the px the row needs (opts.room of the header).
local M, T, Tr, HM, W = P.M, P.T, P.Tr, P.HM, P.W
local TopBar = {}
local shared = HM.EditorShell
P.EditorTopBar = TopBar

-- Owners with composite keys use the same lookup as their reset writer.
local function ResetValues(mod, key)
    if not mod.registry.Setting(key) then return end
    if mod.rows.ResetValues then return mod.rows.ResetValues(key) end
    return P.Get(mod.id, key), mod.rows.LookValue(key)
end

-- Never apply an old answer to a changed selection, value or preset.
local function ResetGuard(mod, keys)
    local values, defaults = {}, {}
    for _, key in ipairs(keys) do
        values[key], defaults[key] = ResetValues(mod, key)
    end
    return function(current)
        if #keys ~= #current then return false end
        for i, key in ipairs(current) do
            local value, default = ResetValues(mod, key)
            if P.Suite.IsSecret(value) or P.Suite.IsSecret(default)
                or P.Suite.IsSecret(values[key]) or P.Suite.IsSecret(defaults[key])
                or key ~= keys[i] or value ~= values[key] or default ~= defaults[key] then return false end
        end
        return true
    end
end

local function ResetLine(mod, key, label, comparison)
    local value, default, rule = ResetValues(mod, key)
    if P.Suite.IsSecret(value) or P.Suite.IsSecret(default) or default == nil then return label end
    local from, to
    if rule then from, to = P.EditorSettingRows.FormatValue(rule, value), P.EditorSettingRows.FormatValue(rule, default)
    else from, to = mod.rows.Format(key, value), mod.rows.Format(key, default) end
    if from and to and from ~= to and #from + #to <= 36 and not (from .. to):find("|", 1, true) then
        if comparison then return label .. "   " .. to .. " -> " .. from end
        return label .. "   " .. from .. " > " .. to
    end
    return label
end

-- Only index edited keys. Composite stores own their change tracking and
-- provide ResetValues, so use their registered keys and the same Changed check as Reset.
function TopBar.ListChanges(mod, model)
    local scope = P.EditorRegistry.Scope(mod) or "all"
    local state = P.catalog[mod.id] and P.S.ModuleState(mod.id)
    local keys = mod.rows.ResetValues and mod.index.owner or state and state.edited
    if type(keys) ~= "table" or not next(keys) then model.changeMap, model.changeSource = nil, nil return end
    if model.changeMap and model.changeRevision == P.dataRevision and model.changeScope == scope
        and model.changeSource == keys and model.changeIndex == mod.index then return model.changeMap end
    local changes, registry = {}, mod.registry
    for key in pairs(keys) do
        local record, bits = registry.Setting(key)
        if record and registry.HasScope(bits, scope) and not registry.Dropped(key) and mod.rows.Changed(key) then
            -- A profile from the other client can carry edits of a part this one does not list.
            local part = registry.HomeOf(key)
            local target = part and registry.Part(part.key) == part and part or nil
            if target and mod.homes then target = select(2, mod.homes.Place(part, key)) end
            if target then
                local list = changes[target] or {}
                changes[target], list[#list + 1] = list, key
            end
        end
    end
    for _, list in pairs(changes) do table.sort(list) end
    model.changeMap, model.changeRevision, model.changeScope = changes, P.dataRevision, scope
    model.changeSource, model.changeIndex = keys, mod.index
    return changes
end

-- Show the same pair as Reset, in the order baseline -> current.
function TopBar.ChangeHelp(mod, keys)
    local lines = {}
    for i = 1, math.min(3, #keys) do
        local key = keys[i]
        local name = P.EditorInspector.SettingLabel(mod, key) or Tr("Default")
        lines[i] = ResetLine(mod, key, name, true)
    end
    if #keys > 3 then lines[4] = Tr("and %d more"):format(#keys - 3) end
    return table.concat(lines, "\n")
end

function TopBar.ResetQuestion(mod, part, kind, keys, ui, settingLabel)
    local names = {}
    for _, key in ipairs(keys) do
        local name = #names < 3 and settingLabel(mod, key)
        if name then names[#names + 1] = ResetLine(mod, key, name) end
    end
    local more = #keys - #names
    if more > 0 then names[#names + 1] = Tr("and %d more"):format(more) end
    local home = P.EditorHomes.Of(mod) and P.EditorHomes.Of(mod).Shown(ui, part)
    local name = home and not home.picker and Tr(home.label) or P.EditorRegistry.DisplayLabel(mod, part, kind)
    local scope = kind and mod.search.KindLabel(kind)
    if scope and Tr(scope) ~= name then name = Tr(scope) .. " · " .. name end
    return Tr("Reset %s to defaults?"):format(name) .. "\n\n" .. table.concat(names, "\n"), ResetGuard(mod, keys)
end
-- The action row: the head's edge, the gap between controls, a button's height and its text room, and the
-- module switch's top (its 26 px track centred on the buttons).
local EDGE, ACTION_GAP, ACTION_H, ACTION_TOP, BUTTON_PAD, BUTTON_MIN = 12, 6, 24, -14, 22, 60
local SWITCH_TOP = -13
local MORE_LABEL = "More"

------------------------------------------------------------------ action buttons
local probe

-- A text's width in the menu's control font (the row is sized before its controls exist).
function TopBar.TextWidth(text)
    if not probe then
        probe = UIParent:CreateFontString(nil, "OVERLAY")
        probe:Hide()
    end
    if not (T.ApplyMenuFont and T.ApplyMenuFont(probe, nil, "control") ~= false and probe:GetFont()) then
        probe:SetFontObject("GameFontHighlightSmall")
    end
    probe:SetText(text)
    return math.ceil((probe.GetUnboundedStringWidth or probe.GetStringWidth)(probe) or 0)
end

local function ButtonWidth(label) return math.max(BUTTON_MIN, TopBar.TextWidth(Tr(label)) + BUTTON_PAD) end

-- The copy button of a page with scope tabs names the shown tab, "Copy Bar 1 to…"; the All tab (label nil) has
-- nothing of its own to copy, "Copy to…". CopyWidest(labels) is the widest caption over the tabs' translated
-- labels: the button keeps that width, so the tabs' room never changes. CopyButton(head, labels) is the green
-- button at the head's right edge.
local COPY_ONE, COPY_ANY, COPY_MIN, COPY_PAD = "Copy %s to…", "Copy to…", 120, 26
function TopBar.CopyCaption(label) return label and Tr(COPY_ONE):format(label) or Tr(COPY_ANY) end

function TopBar.CopyWidest(labels)
    local widest, most = TopBar.CopyCaption(nil), 0
    for _, label in ipairs(labels) do
        local caption = TopBar.CopyCaption(label)
        local width = TopBar.TextWidth(caption)
        if width > most then widest, most = caption, width end
    end
    return widest
end

function TopBar.CopyButton(head, labels)
    local caption = TopBar.CopyWidest(labels)
    local button = W.RoleButton and W.RoleButton(head, caption, "success", COPY_MIN, ACTION_H)
        or T.Button(head, caption, COPY_MIN, ACTION_H)
    local text = HM.GetControlLabel(button)
    if text then
        text:SetWordWrap(false)
        local measure = text.GetUnboundedStringWidth or text.GetStringWidth
        button:SetWidth(math.max(COPY_MIN, math.ceil(measure(text) or 0) + COPY_PAD))
    end
    button:SetPoint("TOPRIGHT", head, "TOPRIGHT", -EDGE, ACTION_TOP)
    return button
end

function TopBar.Room(width, spec)
    local total = EDGE
    for _, item in ipairs(spec.buttons or {}) do
        if not P.MoveToolbar(item.label) then total = total + ButtonWidth(item.label) + ACTION_GAP end
    end
    if spec.more then total = total + ButtonWidth(MORE_LABEL) + ACTION_GAP end
    if spec.switch and P.ModuleSwitch.Has(spec.switch.page) then
        total = total + P.ModuleSwitch.Width(spec.switch.page) + ACTION_GAP
    end
    return math.min(total, math.floor(width * 0.7))
end

-- One button at `x` px from the head's right edge; returns the next x. press(button) replaces click() for
-- a button that needs itself (a menu that opens at it).
local function PlaceButton(ctx, head, shell, page, item, x)
    if P.MoveToolbar(item.label) then
        shell.topActions[item.id] = P.BindMoveToolbar(page, head, item.label, item.click, item.enabled, item.meta, item.shown)
        return x
    end
    local button = P.Button(ctx, head, item.label, 0, 0, BUTTON_MIN, item.click or function() end, item.enabled,
        item.meta, { role = item.role, height = ACTION_H })
    if item.press then
        button:SetScript("OnClick", function(self) if not P.Combat() then item.press(self) end end)
    end
    P.PreviewCanvas.FitToolbarButton(button)
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", head, "TOPRIGHT", -x, ACTION_TOP)
    if item.after then item.after(button) end
    if item.shown then
        button:SetShown(item.shown() == true)
        M.TrackRefresh(ctx, function() button:SetShown(item.shown() == true) end)
    end
    shell.topActions[item.id] = button
    return x + button:GetWidth() + ACTION_GAP
end

local function MoreButton(parent, build, label)
    local more = T.Button(parent, label or MORE_LABEL, BUTTON_MIN, ACTION_H)
    P.PreviewCanvas.FitToolbarButton(more)
    HM.SkipHistoryCheckpoint(more)
    more:SetScript("OnClick", function(self)
        if not P.Combat() then P.AnchoredContextMenu(self, function(_, menu) build(menu) end) end
    end)
    return more
end

local function PlaceMore(head, shell, spec, x)
    local more = MoreButton(head, spec.more)
    if spec.searchMore then
        shell.revealMore = function(action)
            if not more:IsVisible() or P.Combat() then return end
            P.AnchoredContextMenu(more, function(_, menu) spec.more(menu, action) end, true)
            return more
        end
    end
    more:SetPoint("TOPRIGHT", head, "TOPRIGHT", -x, ACTION_TOP)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(more, P.Meta(spec.page, spec.module, "view.more", "ephemeral"), MORE_LABEL, "button")
    end
    shell.topActions.more = more
    return x + more:GetWidth() + ACTION_GAP
end

-- The module switch: the big pill at the edge with its label left of it, shown on the page's All tab only. The
-- label is as wide as its text, so the controls left of the row never lie under it; a tab change that shows or
-- hides it fits the row again.
local function PlaceSwitch(ctx, head, shell, switch, x)
    local control = P.ModuleSwitch.Bind(ctx, head, switch.page, switch.meta)
    control:ClearAllPoints()
    control:SetPoint("TOPRIGHT", head, "TOPRIGHT", -x, SWITCH_TOP)
    shell.enableSwitch, shell.topActions.switch = control, control
    local shown = switch.shown
    if shown then
        W.SetControlShown(control, shown() == true)
        M.TrackRefresh(ctx, function()
            if control:IsShown() == (shown() == true) then return end
            W.SetControlShown(control, shown() == true)
            if shell.fitHeader then shell.fitHeader() end
        end)
    end
    if not control:IsShown() then return x end
    return x + P.ModuleSwitch.Width(switch.page) + ACTION_GAP
end

-- Use the shared toolbar. Resolve the current tab at click time, and let the
-- host open its ordinary view when the selected module has no available mover.
local function BindSelection(head, spec)
    local id = spec.module
    local element = id == "chat" and "window" or id == "minimap" and "map"
    if not element and id ~= "actionbars" then return end
    P.BindMoveToolbar(spec.page, head, "Edit Mode", function()
        local key = element
        if id == "actionbars" then
            local bars = P.ActionBarsAdapter
            if bars.AllBars() or bars.BarOff(bars.Bar()) then return end
            key = "bar" .. bars.Bar()
        end
        P.OpenEditMode(id, key, true)
    end)
end

-- spec.flow: the shown controls from the edge in their order, so a control a tab hides leaves no gap.
local function FlowRow(head, shell, spec)
    local actions, x = shell.topActions, EDGE
    local switch = spec.switch
    if switch and switch.shown and actions.switch then W.SetControlShown(actions.switch, switch.shown() == true) end
    local function Place(control, width, top)
        if not (control and control:IsShown()) then return end
        control:ClearAllPoints()
        control:SetPoint("TOPRIGHT", head, "TOPRIGHT", -x, top)
        x = x + width + ACTION_GAP
    end
    if switch then Place(actions.switch, P.ModuleSwitch.Width(switch.page), SWITCH_TOP) end
    if actions.more then Place(actions.more, actions.more:GetWidth(), ACTION_TOP) end
    local buttons = spec.buttons or {}
    for index = #buttons, 1, -1 do
        local button = not P.MoveToolbar(buttons[index].label) and actions[buttons[index].id]
        if button then Place(button, button:GetWidth(), ACTION_TOP) end
    end
end

function TopBar.Actions(ctx, head, shell, spec)
    BindSelection(head, spec)
    shell.topActions = {}
    if spec.switch and not P.ModuleSwitch.Has(spec.switch.page) then spec.switch = nil end
    shell.actionSpec = spec
    local x = EDGE
    if spec.switch then x = PlaceSwitch(ctx, head, shell, spec.switch, x) end
    if spec.more then x = PlaceMore(head, shell, spec, x) end
    local buttons = spec.buttons or {}
    for index = #buttons, 1, -1 do x = PlaceButton(ctx, head, shell, spec.page, buttons[index], x) end
    if spec.flow then
        local function Flow() FlowRow(head, shell, spec) end
        shell.refreshActions = Flow
        Flow()
        M.TrackRefresh(ctx, Flow)
    end
end

-- How many tabs stand before the More button, and its width: its label's or the widest tab it may hold, so naming
-- the selected tab never moves the row.
local suffix = {}
local function OverflowAt(widths, count, room, labelWidth)
    local widest = labelWidth
    for i = count, 1, -1 do
        widest = math.max(widest, widths[i])
        suffix[i] = widest
    end
    local fit, used = 0, 0
    for k = 1, count - 1 do
        used = used + widths[k] + ACTION_GAP
        if used + suffix[k + 1] <= room then fit = k end
    end
    return fit, math.min(room, suffix[fit + 1])
end

-- The tabs stay in their order; those after the last that fits go into More tabs. Which ones depends on the order
-- and the width only, never on the selected tab. A selected tab in the overflow names the More button, selected.
local function LayoutTabs(bar)
    local widths, count, total, selected = bar.tabWidths, #bar.values, 0, bar:GetValue()
    for i = 1, count do
        widths[i] = P.MenuWorkspace.TabWidth(bar.buttons[i], BUTTON_MIN)
        total = total + widths[i] + (i > 1 and ACTION_GAP or 0)
    end
    local room = math.max(1, bar:GetWidth())
    local fit, moreWidth = count, 0
    if total > room then fit, moreWidth = OverflowAt(widths, count, room, bar.moreWidth) end
    local x, current = 0, nil
    for i, button in ipairs(bar.buttons) do
        button:SetShown(i <= fit)
        if i <= fit then
            button:ClearAllPoints()
            button:SetPoint("LEFT", bar, "LEFT", x, 0)
            button:SetWidth(math.max(1, math.min(room, widths[i])))
            x = x + button:GetWidth() + ACTION_GAP
        elseif bar.values[i].value == selected then
            current = bar.values[i]
        end
    end
    local more = bar.more
    more:SetShown(fit < count)
    P.SetButtonText(more, Tr(current and current.text or bar.moreLabel))
    more:SetActive(current ~= nil)
    if fit < count then
        more:SetWidth(moreWidth)
        more:ClearAllPoints()
        more:SetPoint("LEFT", bar, "LEFT", x, 0)
    end
    bar:SetValue(selected)
    -- The host's own squeeze layout snapped the selection fill to its tab spots; follow the tabs placed here.
    if W.RefreshSelectionMotion then W.RefreshSelectionMotion(bar, true) end
end

function TopBar.OneRow(ctx, head, opts, width, remaining)
    local selectTab = P.EditorNav.Tabs(ctx, opts.get, opts.set, opts.values, opts.currentEditor)
    local bar = W.Segment(head, "", opts.values, width, { compact = true })
    bar.tabWidths, bar.moreLabel = {}, opts.moreLabel or "More tabs"
    bar.more = MoreButton(bar, function(menu)
        for i, item in ipairs(bar.values) do
            if not bar.buttons[i]:IsShown() then
                menu:CreateButton(item.text, function() selectTab(item.value) end)
            end
        end
    end, bar.moreLabel)
    -- Reset the caption before measuring. More can be displaying a selected tab at the old zoom.
    local function MeasureMore()
        P.SetButtonText(bar.more, Tr(bar.moreLabel))
        bar.moreWidth = P.MenuWorkspace.TabWidth(bar.more, BUTTON_MIN)
    end
    MeasureMore()
    function bar:Refresh()
        self:SetValue(opts.get())
        LayoutTabs(self)
    end
    local function Fit()
        local w = head:GetWidth()
        if not w or w < 1 then w = width end
        bar:ClearAllPoints()
        bar:SetPoint("LEFT", head, "TOPLEFT", 16, bar.centerY or -27)
        bar:SetWidth(math.max(1, w - remaining(w) - 24))
        bar:Refresh()
    end
    bar.Fit = Fit
    -- The host squeezes all its choices into the bar on every size change; the row's own layout follows it.
    bar:HookScript("OnSizeChanged", LayoutTabs)
    M.BindSegment(ctx, bar, opts.get, selectTab, opts.meta)
    head:HookScript("OnSizeChanged", Fit)
    P.MenuWorkspace.TrackZoomLayout(bar, function() MeasureMore() bar:Refresh() end)
    Fit()
    return bar
end

local function RefreshScopeLabels(selector, values, getLabel, opts)
    if not (selector and values and getLabel) then return end
    if selector.RefreshLabels then selector:RefreshLabels(getLabel) return end
    local changed = false
    for i, item in ipairs(values) do
        local text = Tr(getLabel(item.value))
        if item.text ~= text then
            item.text = text
            local button = selector.buttons and selector.buttons[i]
            if button then P.SetButtonText(button, text) end
            changed = true
        end
    end
    if not changed then return end
    if opts.oneRow then LayoutTabs(selector) else selector:Refresh() end
end

local function AttachScopeRename(selector, values, opts)
    local rename, allow, buttons = opts.renameScope, opts.canRenameScope, selector and selector.buttons
    if not (rename and buttons) then return end
    local lastScope, lastAt = nil, 0
    for i, button in ipairs(buttons) do
        local scope = values[i] and values[i].value
        if scope and (not allow or allow(scope)) then
            button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local function OnClick(_, mouseButton)
                if P.Combat() then return end
                if mouseButton == "RightButton" then
                    lastScope, lastAt = nil, 0
                    rename(scope, button)
                    return
                end
                local now = GetTime()
                if lastScope == scope and now > 0 and (now - lastAt) <= 0.38 then
                    lastScope, lastAt = nil, 0
                    rename(scope, button)
                else
                    lastScope, lastAt = scope, now
                end
            end
            if button.HookScript then
                button:HookScript("OnClick", OnClick)
            else
                local prev = button:GetScript("OnClick")
                button:SetScript("OnClick", function(self, mouseButton)
                    if prev then prev(self, mouseButton) end
                    OnClick(self, mouseButton)
                end)
            end
            if M.AddTooltip then
                M.AddTooltip(button, function() return opts.getLabel and Tr(opts.getLabel(scope)) or values[i].text end,
                    "Right-click or double-click to rename", { hook = true })
            end
        end
    end
end

-- A two-panel page borrows the list's width for settings. Only move anchors during
-- a hover. The editor keeps its three-column measurements for the next detail tab.
local function ShiftPair(ui, blend)
    local c, body, settings = ui.columns, ui.body, ui.pairSettings
    local gap = c.gap or (c.previewX - c.list)
    local band = c.stacked and c.visible + gap or 0
    local sx = c.stacked and 0 or (c.preview + gap) * blend
    local px = c.stacked and 0 or (settings:GetWidth() + gap) * (1 - blend)
    local top = c.stacked and (body:GetHeight() - c.visible) * (1 - blend) or 0
    settings:ClearAllPoints()
    settings:SetPoint("TOPLEFT", body, "TOPLEFT", sx, -band * blend)
    settings:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", sx, band * (1 - blend))
    if ui.pairCanvas then return ui:pairCanvas(px, top) end
    local column = ui.previewColumn
    column:ClearAllPoints()
    column:SetPoint("TOPLEFT", body, "TOPLEFT", px, -top)
    if not c.stacked then column:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", px, 0) end
end

function TopBar.BindPair(ui, settings, canvas)
    ui.shiftPair, ui.pairSettings, ui.pairCanvas = nil, nil, nil
    if not settings or not (canvas or ui.previewColumn) then return end
    local c = ui.columns
    if not c or not c.preview or c.preview <= 0 then return end
    ui.shiftPair, ui.pairSettings, ui.pairCanvas = ShiftPair, settings, canvas
    local driver = ui.orderMotion
    local blend = 0
    if shared and shared.PairPosition then
        blend = driver and driver.order and driver.channels[1].value or shared.PairPosition(c.order)
    elseif shared and shared.PreviewFirst then
        blend = shared.PreviewFirst() and 1 or 0
    end
    ShiftPair(ui, blend)
end

local function LayoutButton(head, ui, opts)
    local function Resolve(commit)
        local editor = opts.currentEditor and opts.currentEditor() or ui
        if not editor.Layout then editor = ui.preview end
        if not editor or not editor.Layout then return end
        local overlay = editor.mod and editor.mod.overlay
        if overlay and overlay.IsOpen() then
            if not commit then return end
            overlay.Close()
        end
        return editor
    end
    return P.EditorShell.LayoutButton(head, Resolve)
end

-- Reserve the actual visible controls. When space runs out the tabs get their own line.
local function FitActions(ui, head)
    local spec, actions = ui.actionSpec, ui.topActions
    local function Fit()
        local width = head:GetWidth()
        if width < 200 or P.Combat() or not head:IsVisible() or ui.placingActions then return end
        ui.placingActions = true
        local right, line = EDGE, 0
        local function Place(button, extra)
            if not button or not button:IsShown() then return end
            local size = button:GetWidth() + (extra or 0)
            if right + size > width - EDGE then right, line = EDGE, line + 1 end
            button:ClearAllPoints()
            button:SetPoint("TOPRIGHT", head, "TOPRIGHT", -right, (extra and SWITCH_TOP or ACTION_TOP) - line * 32)
            right = right + size + ACTION_GAP
        end
        local switch = actions.switch
        if switch then
            if spec.switch.shown then W.SetControlShown(switch, spec.switch.shown() == true) end
            Place(switch, P.ModuleSwitch.LABEL_GAP + switch.text:GetWidth())
        end
        Place(actions.more)
        local buttons = spec.buttons or {}
        for i = #buttons, 1, -1 do Place(actions[buttons[i].id]) end
        Place(ui.layoutButton)
        local bar = ui.tabBar or ui.selector
        -- Keep a direct choice beside the overflow. The first tab and the selected hidden tab can both be wide.
        local need = ui.tabBar and 390 or 160
        if bar.tabWidths and #bar.values > 1 then
            local widest = bar.moreWidth
            for index = 2, #bar.buttons do
                widest = math.max(widest, P.MenuWorkspace.TabWidth(bar.buttons[index], BUTTON_MIN))
            end
            need = math.max(need, 24 + P.MenuWorkspace.TabWidth(bar.buttons[1], BUTTON_MIN) + ACTION_GAP + widest)
        end
        local tabs = line > 0 or right > width - need
        ui.actionRoom = tabs and EDGE or right
        bar.centerY = tabs and -27 - (line + 1) * 32 or -27
        bar:Fit()
        local height = 56 + (line + (tabs and 1 or 0)) * 32
        P.MenuWorkspace.SetHeaderHeight(head, height)
        ui.placingActions = nil
    end
    ui.fitHeader = Fit
    P.MenuWorkspace.TrackZoomLayout(head, Fit)
end

-- The sticky page header with the scope tabs and the module's buttons.
function TopBar.Header(ctx, builder, mod, opts)
    if not (W.ScopeOverrideBar and W.MeasureScopeOverrideBar and builder.RequestRelayoutCollapsibles
        and builder.layoutEntries) then return nil end
    local ui = opts.ui or {}
    ui.builder, ui.building = builder, true
    local width = builder.width or ctx.width or 720
    local values = opts.values or {}
    local reserve = shared and shared.LayoutButton and shared.LayoutWidth() + ACTION_GAP or 0
    local room = opts.room
    local function Remaining(w) return ui.actionRoom or (room and room(w) or 24) + reserve end
    local set = opts.set
    if #values > 0 and not opts.oneRow then set = P.EditorNav.Tabs(ctx, opts.get, set, values, opts.currentEditor) end
    local selectorOpts = { values = values, width = width, maxRight = width - Remaining(width),
        label = "", labelWidth = 0, startX = 16, getValue = opts.get, setValue = set, getText = opts.getLabel }
    local metrics = opts.compact and { bottomY = -84 } or not opts.oneRow and #values > 0 and W.MeasureScopeOverrideBar(values, selectorOpts)
        or { bottomY = -42 }
    local head = builder:Section(Tr(opts.title or "Settings"), math.max(56, math.abs(metrics.bottomY) + 14))
    if head.title then head.title:Hide() end
    ui.head, ui.headOpts = head, selectorOpts
    if opts.oneRow then
        ui.selector = TopBar.OneRow(ctx, head, opts, width, Remaining)
    elseif opts.compact then
        local selector = W.Dropdown(head, "", values, math.min(300, width - 32))
        W.MoveWidget(selector, head, 16, -42, math.min(300, width - 32))
        selector.Refresh = function(self) self:SetValue(opts.get()) end
        M.BindDropdownWidget(ctx, selector, opts.get, set, opts.meta)
        selector:Refresh()
        ui.selector = selector
    elseif #values > 0 then
        ui.selector = W.ScopeOverrideBar(ctx, head, selectorOpts)
        if M.BindSegment and opts.meta then M.BindSegment(ctx, ui.selector, opts.get, set, opts.meta) end
    end
    if opts.getLabel and ui.selector then
        M.TrackRefresh(ctx, function() RefreshScopeLabels(ui.selector, values, opts.getLabel, opts) end)
    end
    if opts.renameScope and ui.selector then AttachScopeRename(ui.selector, values, opts) end
    if opts.actions then opts.actions(head, ui, width, Remaining) end
    if reserve > 0 then
        local button = LayoutButton(head, ui, opts)
        ui.layoutButton = button
        local function Position()
            if ui.placingActions then return end
            local w = head:GetWidth()
            button:ClearAllPoints()
            local anchor = ui.addWindow or ui.copyAnchor
            if anchor then button:SetPoint("RIGHT", anchor, "LEFT", -ACTION_GAP, 0)
            else button:SetPoint("TOPRIGHT", head, "TOPRIGHT", -(room and room(w > 0 and w or width) or EDGE), ACTION_TOP) end
        end
        Position()
        if not ui.actionSpec then
            head:HookScript("OnSizeChanged", Position)
            if opts.oneRow then ui.selector:HookScript("OnSizeChanged", Position) end
        end
    end
    if ui.actionSpec and (opts.oneRow or ui.tabBar) then FitActions(ui, head) end
    if W.AttachStickyPageHeader then ui.stickyHeader = W.AttachStickyPageHeader(head, { ctx = ctx, builder = builder, gap = 8 }) end
    return ui
end
