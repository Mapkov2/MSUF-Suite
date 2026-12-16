local _, P = ...
-- The minimal loot window preview's element editor (Pages/QoLLayerEditor.lua)
-- with the current preview UX (owner 2026-12-01): a true preview without a
-- layer rail (each layer's own switch decides what is drawn); a click selects
-- an element and its settings tab follows; a drag or the arrow keys move it in
-- every row; the grips and the fields under the X/Y bar size it
-- (QoLPreviewFields.lua). The whole window (its empty space or the background)
-- takes the width and row height. The loot feed draws beside it with its own
-- entries fading in and out (LootWindowFeedPreview.lua).
local S, Tr = P.S, P.Tr
local ID = "lootWindow"
local Fields = P.QoLPreviewFields
local APPEARANCE = {
    look = true, scale = true, font = true, fontOutline = true, fontRendering = true,
    fontShadow = true, fontShadowOpacity = true, fontShadowDistance = true,
}
-- Sizes the preview edits (grips and fields), never a grid row.
local IN_PREVIEW = { width = true, rowHeight = true, iconSize = true, nameSize = true, subtitleSize = true,
    countSize = true }
local SIZES = { icon = "iconSize", name = "nameSize", subtitle = "subtitleSize", count = "countSize" }

local function Region(view, key)
    if key == "background" then return view.panel end
    return view.bounds and view.bounds[key]
end

local function Rule(key) return P.catalog[ID].rules[key] end

-- The whole window: width, and the row height through the drawn height.
local function WindowSpec(view)
    local width, height = Rule("width"), Rule("rowHeight")
    local spec = { mode = "wh", axes = "xy", grow = { 0, 1 } }
    local function Rows() return math.max(1, view.shownCount or 1) end
    function spec.read()
        spec.extra = (view.host:GetHeight() or 0) - Rows() * P.Get(ID, "rowHeight")
        return P.Get(ID, "width"), Rows() * P.Get(ID, "rowHeight") + spec.extra
    end
    function spec.clamp(a, b)
        local w, limitA = Fields.Clamp(a, width)
        local h, limitB = Fields.Clamp(((b or 0) - (spec.extra or 0)) / Rows(), height)
        spec.rowHeight = h
        return w, h * Rows() + (spec.extra or 0), limitA or limitB, false
    end
    function spec.text(a)
        return ("%s %d - %s %d"):format(Tr(width.label), a or 0, Tr(height.label), spec.rowHeight or 0)
    end
    function spec.write(a) return P.SetMany(ID, { width = a, rowHeight = spec.rowHeight }) end
    return spec
end

-- The fields of a selection: the window, its background and the feed (same
-- rows) share width and row height; an element has its own size.
local function SetFor(layer)
    if layer == "background" or layer == "window" or layer == "feed" then return "window" end
    return SIZES[layer] and layer or nil
end

local function GripSpec(ui, handle)
    local feed = handle and handle.layer == "feed"
    local view = feed and ui.stage.suiteLootFeedPreview or ui.stage.suiteLootWindowPreview
    local set = handle and view and not P.Combat() and SetFor(handle.layer)
    if not set then return nil end
    local key = feed and "feed" or set
    ui.gripSpecs = ui.gripSpecs or {}
    local spec = ui.gripSpecs[key]
    if not spec then
        spec = set == "window" and WindowSpec(view) or Fields.Uniform(ID, SIZES[set], handle.label)
        ui.gripSpecs[key] = spec
    end
    return spec
end

local function AttachGrips(ui)
    local grips = ui.grips
    if not grips or grips.active then return end
    local selected = ui.moves and ui.moves:Selected()
    grips:Attach(selected and selected:IsShown() and not P.Combat() and selected or nil)
end

-- The window's empty space selects the whole window (below every layer).
local function WindowTarget(ui, host)
    local target = ui.windowTarget
    if not target then
        target = CreateFrame("Button", nil, host)
        target.layer, target.label, target.level = "window", "Loot window", host:GetFrameLevel()
        target:SetFrameLevel(target.level)
        P.HM.SkipHistoryCheckpoint(target)
        ui.moves:Add("window", target, function() return 0, 0 end, nil, {})
        ui.windowTarget = target
        target:SetAllPoints(host)
    end
    target:SetShown(host:IsShown() and not P.Combat())
end

local function Selected(ui, handle)
    Fields.Show(ui, handle and SetFor(handle.layer) or ui.sizeShown)
    AttachGrips(ui)
end

local function Bound(ui, host, view)
    -- Only what is on: with Blizzard's loot window kept, only the feed draws.
    if S.Config(ID).window == false then host:Hide() end
    WindowTarget(ui, host)

    AttachGrips(ui)
    P.LootWindowFeedPreview.Paint(ui, view)
end

local function Extras(ui, parent, y, width)
    ui.stage.lootWindowUI = ui
    local group = P.QoLView.FindFeature(ID)
    local function Prepare(set)
        return function()
            if P.Combat() or (group and group.reveal and group.reveal(true) == nil) then return false end
            local target = set == "window" and ui.windowTarget or ui.targets[set]
            if target and target:IsShown() and ui.moves then ui.moves:Select(target) end
            Fields.Show(ui, set)
            return true
        end
    end
    local sets = { { key = "window", keys = { "width", "rowHeight" } } }
    for _, layer in ipairs(P.catalog[ID].layers) do
        if SIZES[layer[1]] then sets[#sets + 1] = { key = layer[1], keys = { SIZES[layer[1]] } } end
    end
    y = Fields.Build(ui, { ctx = ui.ctx, id = ID, page = P.QoLView.GetFeaturePage(group),
        section = P.QoLView.FeatureSectionId(group), parent = parent, y = y, width = width, sets = sets, prepare = Prepare })
    ui.grips = P.PreviewResize.New({ layer = ui.stage,
        spec = function(handle) return GripSpec(ui, handle) end,
        begin = function() ui.resizing = true end,
        finish = function()
            ui.resizing = nil
            ui.Paint()
        end })
    Fields.Show(ui, "window")
    return y
end

local editor = P.QoLLayerEditor(ID, {
    view = "suiteLootWindowPreview", region = Region, behind = 1, initial = "icon", offsets = true, rail = false,
    extras = Extras, selected = Selected, bound = Bound,
    move = function(view, key, x, y) S.MoveLootWindowPreviewLayer(view, key, x, y) end,
    hide = function(stage)
        local ui = stage.lootWindowUI
        if ui and ui.grips then ui.grips:Hide() end
        P.LootWindowFeedPreview.Release(stage)
        S.HideLootWindowPreview(stage)
    end,
})
P.LootWindowEditor = editor

local function Panel(parent, width)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetWidth(width + 32)
    return panel
end

local function Tabs(ctx, parent, page, width, y, values, panels, onHeight)
    local picker = { ctx = ctx, header = parent, width = width + 32, selected = values[1].value,
        spec = { page = page, module = ID } }
    local row, choose
    local lastTop, lastBottom
    local function Layout()
        local top = y - row:GetHeight() - 10
        if top ~= lastTop then
            lastTop = top
            for _, panel in pairs(panels) do
                panel:ClearAllPoints()
                panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, top)
            end
        end
        local bottom = top - panels[picker.selected]:GetHeight()
        if bottom ~= lastBottom then
            lastBottom = bottom
            onHeight(bottom)
        end
        return bottom
    end
    local function ShowSelected()
        for key, panel in pairs(panels) do panel:SetShown(picker.selected == key) end
    end
    row, choose = P.MenuWorkspace.WrappingTabs(picker, values, function(key)
        picker.selected = key
        ShowSelected()
        Layout()
        return true
    end)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    row:HookScript("OnSizeChanged", Layout)
    for _, panel in pairs(panels) do panel:HookScript("OnSizeChanged", Layout) end
    ShowSelected()
    Layout()
    return function(key) if key ~= picker.selected then choose(key) end end, Layout
end

local function Caption(panel, label, width, y)
    local title = P.Text(panel, label, 16, y, width, P.T.colors.text, "editorSection")
    return y - math.max(16, math.ceil(title:GetStringHeight() or 16)) - 8
end

local function Visibility(workspace, panel, rule, caption, y, prepare)
    local ctx, page, section = workspace.ctx, workspace.page, workspace.section
    local row = P.RuleRow(page, ID, rule, nil, section)
    local nextY = Caption(panel, caption, workspace.width - 64, y)
    local toggle = P.W.SwitchAt(panel, Tr(rule.label), workspace.width - 36, y, 0, "HIDDEN")
    P.M.BindBoolWidget(ctx, toggle, row.get, function(value)
        if P.RuleEnabled(ID, rule, nil, false, true) then row.set(value) end
    end, row)
    local entries = { { rule = rule, widget = toggle } }
    P.GateControls(ctx, ID, entries, nil, true)
    workspace.register(entries, prepare)
    return nextY - 4
end

local function Grid(workspace, panel, rules, y, prepare, resized)
    local bottom, entries = P.QoLColumns.RuleGrid(workspace.ctx, panel, workspace.page, ID, rules, y, workspace.width, workspace.section, resized)
    workspace.register(entries, prepare)
    return bottom
end

local function LayerPanel(workspace, panel, layer, y, caption, prepare, appearance)
    y = Visibility(workspace, panel, layer.rules[1], caption, y, prepare)
    local rules = {}
    for index = 2, #layer.rules do
        if not IN_PREVIEW[layer.rules[index].key] then rules[#rules + 1] = layer.rules[index] end
    end
    if appearance and #rules > 0 then y = Caption(panel, "Appearance", workspace.width, y - 6) end
    return Grid(workspace, panel, rules, y, prepare)
end

local function BuildGeneral(workspace, general, showGeneral)
    local width = workspace.width
    local style, window, feed = Panel(general, width), Panel(general, width), Panel(general, width)
    local select
    local function Prepare(key)
        return function()
            showGeneral()
            select(key)
        end
    end
    local prepareStyle = Prepare("appearance")
    local styleRules = P.SectionRules(ID, "loot_window", function(rule) return APPEARANCE[rule.key] end)
    local windowRules = P.SectionRules(ID, "loot_window", function(rule)
        return not APPEARANCE[rule.key] and not IN_PREVIEW[rule.key]
    end)
    local background = Panel(style, width)
    local backgroundEnd = LayerPanel(workspace, background, editor.layers[1], 0, "Background", prepareStyle)
    background:SetHeight(-backgroundEnd)
    local function PlaceBackground(bottom)
        background:ClearAllPoints()
        background:SetPoint("TOPLEFT", style, "TOPLEFT", 0, bottom - 10)
        style:SetHeight(-bottom + 10 - backgroundEnd)
    end
    PlaceBackground(Grid(workspace, style, styleRules, 0, prepareStyle, PlaceBackground))
    window:SetHeight(-Grid(workspace, window, windowRules, 0, Prepare("window")))
    feed:SetHeight(-Grid(workspace, feed, P.SectionRules(ID, "loot_feed"), 0, Prepare("feed")))
    select = Tabs(workspace.ctx, general, workspace.page, width, 0, {
        { value = "appearance", text = Tr("Appearance") },
        { value = "window", text = Tr("Loot window") },
        { value = "feed", text = Tr("Loot feed") },
    }, { appearance = style, window = window, feed = feed }, function(bottom) general:SetHeight(-bottom) end)
    return select
end

function editor.BuildSettings(ui, parent, y, width, page, section, register, buildFooter, resize)
    local workspace = { ctx = ui.ctx, page = page, section = section, width = width, register = register }
    local values, panels = { { value = "general", text = Tr("General") } }, { general = Panel(parent, width) }
    local select
    local general = BuildGeneral(workspace, panels.general, function() select("general") end)
    for _, layer in ipairs(editor.layers) do
        if not layer.fixed then
            local key = layer[1]
            local panel = Panel(parent, width)
            local prepare = function() select(key) end
            values[#values + 1] = { value = key, text = Tr(layer[2]) }
            panels[key] = panel
            panel:SetHeight(-LayerPanel(workspace, panel, layer, 0, "Visibility", prepare, true))
        end
    end
    local footer = Panel(parent, width)
    local footerBottom = buildFooter(footer)
    footer:SetHeight(-footerBottom)
    local layout, onResize
    select, layout = Tabs(ui.ctx, parent, page, width, y, values, panels, function(bottom)
        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, bottom - 8)
        if onResize then onResize(bottom - 8 + footerBottom) end
    end)
    panels.general:HookScript("OnSizeChanged", layout)
    ui.openLayerSettings = function(key)
        if key == "background" or key == "window" or key == "feed" then
            general(key == "background" and "appearance" or key)
            select("general")


        else
            select(key)
        end
    end
    onResize = resize
    return layout() - 8 + footerBottom
end
