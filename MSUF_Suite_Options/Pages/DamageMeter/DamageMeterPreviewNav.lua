local _, P = ...
-- The meter preview in the editor's preview column and its adapter hooks (pattern v2):
--   Nav.Build(shell, parent) -> { frame }   the column: the shared preview toolbar
--       (Menu/PreviewToolbar.lua: Window | Screen, the Sample menu with Breakdown open / Hover a
--       bar / In a raid, the layer icon), the true sample (DamageMeterPreview.lua), the selection
--       bar and the exact size / layer fields; laid out by the column's width; its content height
--       goes to the shell (P.EditorShell.PreviewHeight), so a tall sample scrolls instead of clipping
--   A.OpenLayer(ui, anchor)         the inspector's Layer chip and the toolbar's layer icon: the
--       layer popup (Menu/PreviewLayerMenu.lua) for the selected element
--   A.CurrentPart(ui)               the part of the selected element (HANDLES[id].part; a part
--       picked in the list that shares a handle, e.g. Background on the window, stays picked; the
--       window itself opens Whole meter on All windows, which has no settings of the window's own)
--   A.Select(ui, part, show)        a list click: the part's element is selected (Details opens
--       the breakdown, row parts close it, the Screen view only for screen parts)
--   A.SelectInPreview(part, key)    "Select in preview" and search hits on geometry keys: the
--       element that edits `key` is selected and its field lights (X / Y in the selection bar,
--       size / layer under it); w<N> keys switch to window N first
--   A.Hover(ui, partKey, entering)  a list row outlines its element
--   A.GroupHandle(ui, partKey)      the parts list's Shift-click into the preview's group
-- Empty canvas selects nothing: the inspector shows the whole meter.
local Nav = {}
P.DamageMeterPreviewNav = Nav
local ID = "damageMeter"
local A, Window = P.DamageMeterAdapter, P.DamageMeterWindow
local E, Layers = P.MeterPreviewEditor, P.MeterPreviewLayers
-- The viewport's offset under preview.center (DamageMeterPreview.lua).
local VIEWPORT_TOP = 30
-- The gap above the selection bar and the footer, and below the footer.
local FOOTER_GAP = 8
local VIEWS = { { id = "window", label = "Window" }, { id = "screen", label = "Screen" } }
local SHOW_ME_H = 24
-- The sample state a part needs (Layers.Reveal keys).
local REVEAL = { details = "details", bars = "bars", icon = "bars", iconBorder = "bars", rowBorder = "bars", separators = "bars",
    name = "bars", value = "bars", buttons = "buttons", tooltip = "hover" }

local function Mod() return P.EditorRegistry.Modules()[ID] end
local function HANDLES() return P.DamageMeterPreviewMeta.HANDLES end

-- The part a handle opens on the shown tab: the window's own settings are on the window tabs, so on
-- All windows a click on the window opens Whole meter.
local function PartOf(meta)
    if meta.window and not Window.OwnTab() then return Mod().spec.global end
    return meta.part
end

-- Whether the shown tab lists the part (a part picked on another tab gives way to the handle's own).
local function OnTab(partKey)
    local mod = Mod()
    local part = mod.registry.Part(partKey)
    return part ~= nil and mod.registry.HasScope(part.applies, P.EditorRegistry.Scope(mod))
end

-- The meta ids of a part's elements: its own handles, else the one it shares.
local function Ids(part)
    if #part.handles > 0 then return part.handles end
    return part.sharedHandle and { part.sharedHandle } or {}
end

local function Visible(preview, id)
    for _, handle in ipairs(preview.handles) do
        if handle.metaId == id and handle:IsVisible() then return handle end
    end
end

-- Changes the selection for a caller that paints the parts list and the settings itself.
local function Quietly(preview, change, ...)
    preview.painting = preview.painting + 1
    change(...)
    preview.painting = preview.painting - 1
end

local function Reveal(preview, partKey, screen)
    Layers.Reveal(preview, REVEAL[partKey])
    if preview.screenMode ~= (screen == true) then Quietly(preview, preview.showScreen, screen == true) end
    preview.paint()
end

local function HandleFor(preview, part, show)
    if show then Reveal(preview, part.key, preview.screenMode and (part.key == "window" or part.key == "floatingTimer")) end
    for _, id in ipairs(Ids(part)) do
        local handle = Visible(preview, id)
        if handle then return handle end
    end
end

------------------------------------------------------------------ adapter hooks
-- The sample states (PreviewMeta): the toolbar's Sample menu; selecting Details or Hover tooltip
-- picks theirs too.
A.Samples = P.DamageMeterPreviewMeta.SAMPLES

-- MSUF's layer overview for the selected element (the inspector's Layer chip selects it first); an older
-- host gets the Suite's own layer menu.
function A.LayerOptions()
    local preview = Nav.preview
    return preview and P.DamageMeterPreviewGeometry.LayerOptions(preview) or nil
end

function A.OpenLayer(_, anchor)
    local preview = Nav.preview
    if not preview or P.Combat() then return false end
    return P.DamageMeterPreviewGeometry.OpenLayer(preview, anchor or preview.previewToolbar.actions.layer) ~= false
end

function A.CurrentPart()
    local preview = Nav.preview
    local handle = preview and preview.viewport._selectedHandle
    if not handle then return nil end
    local picked = preview.picked
    if picked and picked.handle == handle and OnTab(picked.part) then return picked.part, handle end
    local meta = HANDLES()[handle.metaId or ""]
    return meta and PartOf(meta), handle
end

-- The parts list's Shift-click into the group (Menu/PreviewGroup.lua): the part's shown element.
function A.GroupHandle(_, partKey)
    local preview, part = Nav.preview, Mod().registry.Part(partKey)
    if preview and part then return preview.kit, HandleFor(preview, part, false) end
end

function A.Select(ui, part, show)
    local preview = Nav.preview
    if not preview or P.Combat() then return false end
    P.DamageMeterLooks.Leave()
    local handle = HandleFor(preview, part, show)
    preview.picked = handle and { handle = handle, part = part.key } or nil
    if not handle then
        if preview.viewport._selectedHandle then Quietly(preview, E.Select, preview, nil) end
        P.NamePreviewPart(preview.viewport, Mod(), part.key)
        return false
    end
    ui.inspectedKey = nil
    Quietly(preview, E.Select, preview, handle)
    ui:Paint()
    return true
end

-- The meta ids whose move / resize / layer names `key` ("w*" for any window), the part's first.
local function IdsFor(key, partKey)
    local wanted, first, rest = key:gsub("^w%d+", "w*"), {}, {}
    for id, meta in pairs(HANDLES()) do
        local move, resize, layer = meta.move or {}, meta.resize or {}, meta.layer or {}
        local edges = resize.edges or {}
        local owns = move.x == wanted or move.y == wanted or resize.width == wanted or resize.height == wanted
            or resize.size == wanted or resize.scale == wanted or edges.width == wanted or layer.key == wanted
        if owns and not meta.shares then
            local list = meta.part == partKey and first or rest
            list[#list + 1] = id
        end
    end
    table.sort(first)
    table.sort(rest)
    for _, id in ipairs(rest) do first[#first + 1] = id end
    return first
end

-- The field takes the keyboard (a number box), so the exact value can be typed at once.
local function Light(frame)
    if not frame then return end
    if frame.edit then return P.PreviewFields.FocusAxis(frame) end
    if frame:GetObjectType() == "EditBox" and frame:IsVisible() and frame:IsEnabled() then
        frame:SetFocus()
        frame:HighlightText()
    end
end

-- The field of `key` on the selected element: X / Y in the selection bar, size / layer under it.
local function Field(preview, handle, key)
    local meta = HANDLES()[handle.metaId or ""]
    local move, bar = meta and meta.move, preview.selection
    local wanted = key:gsub("^w%d+", "w*")
    if move and move.x == wanted then return bar and bar.axisX end
    if move and move.y == wanted then return bar and bar.axisY end
    return P.MeterPreviewProperties.FieldFor(preview, key)
end

local function Find(preview, ids)
    for _, id in ipairs(ids) do
        local handle = Visible(preview, id)
        if handle then return handle end
    end
end

function A.SelectInPreview(partKey, key, ui)
    local preview, mod = Nav.preview, Mod()
    if not preview or P.Combat() then return mod.nav.SelectPart(partKey, { show = true }) end
    P.DamageMeterLooks.Leave()
    local index = key and tonumber(key:match("^w(%d+)%u"))
    if index and (index ~= Window.Selected() or not Window.OwnTab()) then mod.adapter.SetScope("w" .. index) end
    local ids = key and IdsFor(key, partKey) or {}
    local screen = ids[1] and HANDLES()[ids[1]].screen ~= nil
    Reveal(preview, partKey, screen)
    local handle = Find(preview, ids)
    if not handle and not screen and #ids > 0 then
        Reveal(preview, partKey, true)
        handle = Find(preview, ids)
    end
    local part = mod.registry.Part(partKey)
    handle = handle or part and HandleFor(preview, part, false)
    preview.picked = handle and { handle = handle, part = partKey } or nil
    ui = ui or mod.nav.ui
    if ui then ui.inspectedKey = not handle and partKey or nil end
    Quietly(preview, E.Select, preview, handle)
    if not handle then P.NamePreviewPart(preview.viewport, mod, partKey) end
    if ui then ui:Paint() end
    if handle and key then
        local frame = Field(preview, handle, key)
        Light(frame)
        preview.focusFrame = frame
    end
    return true
end

function A.Hover(_, partKey, entering)
    local preview, part = Nav.preview, Mod().registry.Part(partKey)
    if not (preview and part) then return end
    for _, id in ipairs(Ids(part)) do
        local handle = Visible(preview, id)
        if handle then P.PreviewInteraction.Outline(handle, entering or preview.viewport._selectedHandle == handle) end
    end
end

-- A right-click on an element: its part's All settings.
function Nav.OpenAll(preview, handle)
    local meta = HANDLES()[handle.metaId or ""]
    if not meta then return false end
    preview.picked = nil
    Quietly(preview, E.Select, preview, handle)
    return Mod().nav.SelectPart(PartOf(meta), { tab = "all" })
end

------------------------------------------------------------------ the column
-- The layer icon needs a selected element with a layer of its own.
local function LayerIconState(preview)
    local selected = preview.viewport._selectedHandle
    if not selected then return false, "Select an element in the preview first." end
    if not P.DamageMeterPreviewGeometry.LayerInfo(preview, selected) then
        return false, "The selected element has no layer of its own."
    end
    return true
end

-- The toolbar's height and the group hint's row (MeterPreviewEditor) move the sample down (the viewport hangs
-- VIEWPORT_TOP under center).
local function PlaceUnderToolbar(preview, height)
    local top = (height > 0 and height + P.PreviewToolbar.BELOW or 0) + P.PreviewGroup.ROW
    preview.toolbarTop = top
    preview.center:ClearAllPoints()
    preview.center:SetPoint("TOPLEFT", preview.ui.header, "TOPLEFT", 0, VIEWPORT_TOP - top)
end

local function BuildMeterToolbar(preview, holder)
    preview.viewZoom = P.PreviewToolbar.NewZoom(function() preview.paint() end)
    preview.viewport:SetClipsChildren(true)
    P.PreviewCanvas.BindView(preview.viewZoom, preview.viewport):Handles(preview.kit)
    local actions = { { id = "layer", icon = "layer", tip = "Front-to-back order of the selected element.",
        layer = function() return P.DamageMeterPreviewGeometry.LayerOptions(preview) end,
        state = function() return LayerIconState(preview) end } }
    for _, action in ipairs(preview.viewZoom.actions) do
        actions[#actions + 1] = action
    end
    local bar = P.PreviewToolbar.New(holder, {
        views = VIEWS,
        view = function() return preview.screenMode and "screen" or "window" end,
        setView = function(id) preview.showScreen(id == "screen") end,
        sample = { tip = "Choose what the sample shows: the breakdown, a hovered bar or the window in a raid.",
            items = P.DamageMeterPreviewMeta.SAMPLES, get = function() return preview.sample end,
            set = function(id)
                preview.sample = id
                preview.paint()
            end,
            shown = function() return preview.screenMode ~= true end },
        actions = actions,
        onHeight = function(height) PlaceUnderToolbar(preview, height) end,
    })
    bar:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    preview.previewToolbar = bar
    return bar
end

-- "Show me" under the sample (the approved picture): the toolbar's samples as chips, Normal (none) first. A chip
-- picks the sample as the toolbar's Sample menu does; both show the same choice.
local function ShowMe(preview, holder)
    local row = CreateFrame("Frame", nil, holder)
    row:SetHeight(SHOW_ME_H)
    local label = P.T.Font(row, "GameFontHighlightSmall", "Show me", P.T.colors.muted)
    label:SetPoint("LEFT", row, "TOPLEFT", 0, -SHOW_ME_H / 2)
    row.snap = P.T.Button(row, "Snap on", 84, SHOW_ME_H)
    P.HM.SkipHistoryCheckpoint(row.snap)
    local function Caption() P.SetButtonText(row.snap, P.Tr(P.PreviewSnap.Enabled() and "Snap on" or "Snap off")) end
    row.snap:SetScript("OnClick", function()
        if P.Combat() then return end
        P.PreviewSnap.SetEnabled(not P.PreviewSnap.Enabled())
        Caption()
    end)
    local chips = {}
    row.indent = math.ceil(label:GetStringWidth() or 50) + 10
    local items = { { label = "Normal" } }
    for _, sample in ipairs(P.DamageMeterPreviewMeta.SAMPLES) do items[#items + 1] = sample end
    for index, item in ipairs(items) do
        local chip = P.T.Button(row, item.label, 60, SHOW_ME_H)
        P.HM.SkipHistoryCheckpoint(chip)
        P.HM.MarkSegmentChoice(chip)
        P.PreviewCanvas.FitToolbarButton(chip)
        chip.sample = item.id
        chip:SetScript("OnClick", function()
            if P.Combat() or preview.sample == item.id then return end
            preview.sample = item.id
            preview.paint()
        end)
        chips[index] = chip
    end
    function row.Paint()
        Caption()
        for _, chip in ipairs(chips) do chip:SetActive(chip.sample == preview.sample) end
    end
    row.chips, preview.showMe, preview.showMeChips = chips, row, chips
    return row
end

-- The sample's height as laid out: the toolbar, the window (or the Screen map), the selection bar, the
-- exact fields of the selection, the footer line and Show me. The column scrolls what it cannot show.
local function ContentHeight(preview, height)
    local footer = preview.footerText ~= "" and preview.footer:GetStringHeight() or 0
    local showMe = preview.showMe:IsShown() and preview.showMe:GetHeight() + FOOTER_GAP or 0
    local controls = math.ceil((preview.toolbarTop or 0) + FOOTER_GAP + (preview.selectionHeight or 0)
        + (preview.propertiesHeight or 0) + footer + FOOTER_GAP + showMe)
    -- Report only the minimum to the shell so the frame can shrink with the column.
    local columns = preview.shell.columns
    local board = not preview.screenMode and columns and math.max(height, (columns.visible or 0) - controls) or height
    if preview.viewport:GetHeight() ~= board then preview.viewport:SetHeight(board) end
    return controls + math.ceil(height)
end

-- The chips after the label, on as many lines as the column's width needs (the next lines under the first chip).
local function FlowShowMe(row, width)
    local x, y = row.indent, 0
    for _, chip in ipairs(row.chips) do
        local w = chip:GetWidth()
        if x > row.indent and x + w > width then x, y = row.indent, y + SHOW_ME_H + 4 end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", row, "TOPLEFT", x, -y)
        x = x + w + 4
    end
    if x + row.snap:GetWidth() > width then y = y + SHOW_ME_H + 4 end
    row.snap:ClearAllPoints()
    row.snap:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -y)
    row:SetSize(width, y + SHOW_ME_H)
end

-- Show me stands under the footer; the Screen view has no samples.
local function PlaceShowMe(preview)
    local row = preview.showMe
    FlowShowMe(row, preview.availableWidth or math.max(200, math.floor(preview.ui.header:GetWidth() or 0)))
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", preview.footer, "BOTTOMLEFT", 0, -FOOTER_GAP)
    row:SetShown(preview.screenMode ~= true)
    row.Paint()
end

local function Layout(preview)
    local holder = preview.ui.header
    local width = math.max(200, math.floor(holder:GetWidth() or 0))
    if preview.availableWidth == width and preview.laidOut then return end
    preview.availableWidth, preview.laidOut = width, true
    preview.previewToolbar:Layout(width)
    preview.center:SetWidth(width)
    preview.viewport:SetWidth(width)
    preview.footer:SetWidth(width)
end

function Nav.Build(shell, parent)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(math.max(300, (parent:GetWidth() or 0) / 3), 400)
    local pui = { ctx = shell.ctx, header = holder, shell = shell }
    function pui.Focus(_, section) return Mod().nav.RevealSection(section) end
    local preview = P.BuildMeterMenuPreview(pui, Window.Selected)
    Nav.preview, preview.shell = preview, shell
    local bar = BuildMeterToolbar(preview, holder)
    ShowMe(preview, holder)
    preview.layout = Layout
    preview.onScreenMode = function() bar:Refresh() end
    preview.onSelect = function()
        bar:Refresh()
        -- A closing page drops its selection too; it paints when it shows again.
        if shell.building or not shell.elementPanel or not preview.viewport:IsVisible() then return end
        -- The element is the selection now, not a part picked in the list before it.
        shell.inspectedKey = nil
        shell:Paint()
    end
    P.LookPage.Stone(preview.viewport)
    preview.afterPaint = function(_, height)
        bar:Refresh()
        PlaceShowMe(preview)
        P.EditorShell.PreviewHeight(shell, ContentHeight(preview, height))
        P.DamageMeterPreviewGeometry.AfterPaint(preview)
    end
    P.DamageMeterPreviewGeometry.Attach(preview)
    local function Wake()
        if pui.refreshPreview then pui.refreshPreview() end
    end
    holder:SetScript("OnSizeChanged", function()
        preview.laidOut = nil
        Wake()
    end)
    -- The page's sticky top bar shows when the page does: a page built hidden paints then.
    if shell.head then shell.head:HookScript("OnShow", Wake) end
    -- Maximize and Restore show one of two copies of the page: the preview of the copy on screen is the page's.
    parent:HookScript("OnShow", function() Nav.preview = preview end)
    return { frame = holder, meter = preview }
end
