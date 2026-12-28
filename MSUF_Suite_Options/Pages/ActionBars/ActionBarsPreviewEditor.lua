local _, P = ...
-- The action bar preview in the editor shell's preview column: the true preview
-- (ActionBarsPreview.lua) sized to the column, its clicks selecting parts and
-- the shell's "Select in preview" selecting handles (ActionBarsPreviewMeta.lua),
-- the drags and resize grips (ActionBarsPreviewDrag.lua) on the selected
-- handle and the shared motion driver (Menu/PreviewMotion.lua) for the samples
-- that move in the game (ActionBarsPreviewMotion.lua). A click selects the
-- element's part on the tab that holds its settings. Nothing runs per frame
-- while idle: the column repaints on size changes and writes, the grips and
-- the driver arm only while needed.
local M = P.M
local ID = "actionbars"
local Preview, Meta, Adapter, Drag = P.ActionBarPreview, P.ActionBarsPreviewMeta, P.ActionBarsAdapter, P.ActionBarsPreviewDrag
local Motion = P.ActionBarsPreviewMotion
local PAD = 8
-- The preview's least height (the bar, its selection bar and a margin): a column shorter than that,
-- with the fields under it, scrolls (EditorShell.PreviewHeight) instead of clipping the preview.
local MIN_HOST = 240

local function Module() return P.EditorRegistry.Module(ID) end
local function PreviewUi() return Adapter.preview end

-- The handle a setting key moves, sizes or layers ("*KeybindX" on any bar -> "key").
local FIELDS = { "move", "size", "width", "height", "layer" }
function Adapter.HandleOf(partKey, key)
    local template = type(key) == "string" and key:gsub("^bar%d+", "*") or nil
    if template then
        for handle, info in pairs(Meta.handles) do
            for _, field in ipairs(FIELDS) do
                for word in (info[field] or ""):gmatch("%S+") do
                    if word == template and info.part == partKey then return handle, field end
                end
            end
        end
    end
    local registry = Module().registry
    local part = registry.Part(partKey)
    local parent = part and part.parent and registry.Part(part.parent)
    return part and part.handles[1] or parent and parent.handles[1] or "canvas"
end

------------------------------------------------------------------ grips
local function Grips(ui)
    if ui.grips then return ui.grips end
    ui.grips = P.PreviewResize.New({ layer = ui.host,
        spec = function(region) return Drag.SizeSpec(ui, region and region.abHandle, region) end,
        begin = function()
            ui.frozen = true
            Motion.Fade(ui)
        end,
        finish = function()
            ui.frozen = nil
            ui.Paint()
        end })
    return ui.grips
end

-- Outlines the handle's region and puts the grips on it (the region names its handle).
local function Show(ui, handle, focus)
    local region = Preview.Region(ui, handle)
    ui.selectedHandle = handle
    if region then
        region.abHandle = handle
        Preview.Select(ui, handle, region, false)
    end
    Grips(ui):Attach(region)
    Drag.Focus(ui, handle, region)
    P.ActionBarsPreviewFields.Show(ui, handle, Adapter.Bar(), focus)
    Motion.Fade(ui)
    return region
end

------------------------------------------------------------------ selection
-- A list click or a search hit: the part's element shows selected in the preview.
function Adapter.Select(_, part)
    local ui = PreviewUi()
    if not ui then return nil end
    local flyouts = part.key == "flyouts"
    if ui.flyoutSample ~= flyouts then
        ui.flyoutSample = flyouts
        ui.Paint()
    end
    local handle = ui.clicked
    if not (handle and Meta.handles[handle] and Meta.handles[handle].part == part.key) then handle = Adapter.HandleOf(part.key) end
    ui.clicked = nil
    Show(ui, handle)
    return nil
end

-- The view onto a list pick or a search hit (EditorNav opts.view): the part's drawn handles; part nil: the whole bar.
function Adapter.Focus(_, part)
    local ui = PreviewUi()
    if not (ui and ui.host:IsVisible()) then return end
    local regions = {}
    for handle, info in pairs(Meta.handles) do
        local region = part and info.part == part.key and Preview.Region(ui, handle)
        if region then regions[#regions + 1] = region end
    end
    P.PreviewToolbar.FocusPart(ui.zoom, part and part.key, regions)
end

-- "Select in preview" and geometry search hits: the element that key edits.
function Adapter.SelectInPreview(partKey, key)
    local ui = PreviewUi()
    if not ui or P.Combat() then return false end
    Show(ui, Adapter.HandleOf(partKey, key), key)
    return true
end

-- A part row under the pointer marks the element a click on it selects (the shared thin hover outline:
-- the preview has no hover look of its own); leaving clears the marked region, even if it hid since.
function Adapter.Hover(_, partKey, entering)
    local ui = PreviewUi()
    if not ui then return end
    if ui.hoverRegion then P.PreviewInteraction.HoverOutline(ui.hoverRegion, false) end
    local part = entering == true and ui.host:IsVisible() and Module().registry.Part(partKey)
    ui.hoverRegion = part and Preview.Region(ui, Adapter.HandleOf(part.key)) or nil
    if ui.hoverRegion then P.PreviewInteraction.HoverOutline(ui.hoverRegion, true) end
end

function Adapter.GroupHandle(_, partKey)
    local ui = PreviewUi()
    if not (ui and ui.handleKit) then return nil end
    local handle = Adapter.HandleOf(partKey)
    return ui.handleKit, Preview.Region(ui, handle == "canvas" and "button" or handle)
end

-- Only sibling bar tabs borrow a selection. The shared page has its own
-- location. A preview click already aimed at another scope always wins.
function Adapter.FramePlace(shell, from, to)
    local mod, preview = Module(), PreviewUi()
    local holder = shell.inspector and shell.inspector.allHolder
    local places = shell.barPlaces or {}
    shell.barPlaces = places
    if from and from ~= "all" and shell.inspector then
        local part = mod.inspector.Part(shell)
        local offset = holder and holder.offset
        if P.Suite.IsSecret(offset) then offset = nil end
        local home = shell.homeShownFor == part and shell.homeShown or nil
        places[from] = { key = part.key, handle = preview and preview.selectedHandle, offset = offset, home = home }
    end
    if from == "all" or to == "all" then
        shell.homeShown, shell.homeShownFor, shell.homePick = nil, nil, nil
    end
    if to == "all" then return end
    local place = places[to]
    local part = place and mod.registry.Part(place.key)
    if preview and preview.clicked then return end
    if part and mod.registry.HasScope(part.applies, to) then
        shell.inspectedKey = part.key
        shell.homeShown, shell.homeShownFor, shell.homePick = place.home, place.home and part, part
        if preview then preview.clicked = place.handle end
        return place.offset
    end
end

-- A tab switch (EditorShell SetScope): the preview draws the new bar (All
-- bars keeps the last one), and the grips, drags and exact fields bind the
-- keys of the new tab; the top bar's buttons follow.
function Adapter.OnScope(scope)
    Adapter.Bar()
    -- A part the new tab does not hold (a shared part on a bar tab) gives way to the whole bar
    -- (the shell drops the inspected part itself after this hook).
    local shell, registry = Module().nav and Module().nav.ui, Module().registry
    if shell and shell.copyPopup then
        shell.copyPopup.Hide()
        P.HideQuestion("copy-bars")
    end
    local part = shell and shell.inspectedKey and registry.Part(shell.inspectedKey)
    local dropped = part and scope and not registry.HasScope(part.applies, scope)
    local ui = PreviewUi()
    if not ui then return end
    if dropped or not ui.selectedHandle then ui.selectedHandle = "canvas" end
    -- A dropped Flyouts part takes its open sample along.
    if dropped then ui.flyoutSample = false end
    ui.Paint()
    if ui.selectedHandle then Show(ui, ui.selectedHandle) end
    -- Copy and Reset belong to a bar tab (the top bar's shown() runs on refreshes only).
    local barTab = not Adapter.AllBars()
    if ui.shell and ui.shell.copy then
        ui.shell.copy:SetEnabled(barTab and not P.Combat())
        ui.shell.copy:SetShown(barTab)
        Adapter.PaintCopy(ui.shell.copy)
    end
    if ui.shell and ui.shell.reset then
        ui.shell.reset:SetShown(barTab)
        Adapter.PaintReset(ui.shell.reset)
    end
    -- The two bar-only actions change the room left for Layout and the tab selector.
    if ui.shell and ui.shell.fitHeader then ui.shell.fitHeader() end
end

------------------------------------------------------------------ paint and motion
-- The spell alert sample pulses like the game's looping alert (an engine
-- AnimationGroup, no Lua per frame); the cooldown and recharge samples and the
-- mouseover fade follow every paint (ActionBarsPreviewMotion.lua). The shared
-- driver plays them only while the preview shows and out of combat (Meta.motion).
local pulses = setmetatable({}, { __mode = "k" })
local function Animate(ui)
    local motion, alert = ui.motion, nil
    if not motion then return end
    for _, tile in ipairs(ui.tiles) do
        if not alert and tile:IsShown() and tile.alert and tile.alert:IsShown() then alert = tile.alert end
    end
    if alert and not pulses[alert] and alert.CreateAnimationGroup then pulses[alert] = P.PreviewMotion.Pulse(alert, .45, 1, .6) end
    motion:Group("glow", alert and pulses[alert] or nil)
    Motion.Samples(ui)
    Motion.Fade(ui)
    motion:Refresh()
end

-- On a bar's tab a small screen in the corner shows every bar that is on in its place, the edited one in the accent color.
local MAP_WIDTH = 104
local function BuildMap(ui)
    local map = CreateFrame("Frame", nil, ui.host)
    map:SetPoint("TOPRIGHT", ui.host, "TOPRIGHT", -2, -2)
    map:SetFrameLevel(ui.host:GetFrameLevel() + 40)
    map:EnableMouse(false)
    local edge, screen = map:CreateTexture(nil, "BACKGROUND"), map:CreateTexture(nil, "BORDER")
    edge:SetAllPoints(map)
    edge:SetColorTexture(.55, .62, .72, .9)
    screen:SetPoint("TOPLEFT", map, "TOPLEFT", 1, -1)
    screen:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -1, 1)
    screen:SetColorTexture(.03, .04, .06, 1)
    map.bars = {}
    for index = 1, P.Suite.ActionBarCount do
        map.bars[index] = { index = index, overview = ui, mark = map:CreateTexture(nil, "ARTWORK") }
    end
    ui.barMap = map
    return map
end
local function PaintMap(ui)
    local map, width, height = ui.barMap, UIParent:GetWidth(), UIParent:GetHeight()
    if Adapter.AllBars() or not ui.host:IsVisible() or not (width > 0 and height > 0) then
        if map then map:Hide() end
        return
    end
    map = map or BuildMap(ui)
    local config, edited, unit = P.PreviewConfig(ID), Adapter.Bar(), MAP_WIDTH / width
    map:SetSize(MAP_WIDTH, height * unit)
    for index, bar in ipairs(map.bars) do
        local shown = Adapter.Available(index) and (index == edited or not Adapter.BarOff(index, config))
        if shown then P.ActionBarsLooks.Measure(bar, config) elseif bar.screenBox then bar.screenBox.on = false end
        bar.mark:SetShown(shown)
    end
    P.Suite.FitActionBars(map.bars, width, height, 5)
    for index, bar in ipairs(map.bars) do
        local box, mark = bar.screenBox, bar.mark
        if box and box.on then
            local color = index == edited and P.T.colors.accent or P.T.colors.muted
            mark:SetColorTexture(color[1], color[2], color[3], index == edited and 1 or .4)
            mark:SetDrawLayer("ARTWORK", index == edited and 1 or 0)
            mark:ClearAllPoints()
            mark:SetPoint("BOTTOMLEFT", map, "BOTTOMLEFT", box.left * unit, box.bottom * unit)
            mark:SetSize(math.max(2, box.w * unit), math.max(2, box.h * unit))
        end
    end
    map:Show()
end

-- A grip gesture resizes the region itself; the preview repaints once on release.
local function Freeze(ui)
    local paint = ui.Paint
    ui.motion = P.PreviewMotion.New(ui.host, { fps = 10 })
    ui.Paint = function()
        if ui.frozen then return end
        Motion.Release(ui)
        paint()
        PaintMap(ui)
        Drag.Sync(ui)
        Animate(ui)
    end
end

-- Use the reserved hint line above the scene picker. A jump reveals the owning row without changing its value.
local function SampleNote(ui)
    local note = CreateFrame("Frame", nil, ui.host)
    ui.sampleNote = note
    note:SetPoint("BOTTOMLEFT", ui.host, "BOTTOMLEFT", 4, 0)
    note:SetPoint("BOTTOMRIGHT", ui.host, "BOTTOMRIGHT", -4, 0)
    note:SetHeight(38)
    local label = P.T.Font(note, "GameFontHighlightSmall", "", P.T.colors.text)
    local button = P.T.Button(note, "Show setting", 140, 22, { history = false })
    button:SetPoint("RIGHT", note, "RIGHT", -2, 0)
    note.label, note.button = label, button
    label:SetPoint("LEFT", note, "LEFT", 2, 0)
    label:SetPoint("RIGHT", button, "LEFT", -8, 0)
    label:SetJustifyH("RIGHT")
    label:SetWordWrap(true)
    label:SetMaxLines(2)
    button:SetScript("OnClick", function()
        if note.key and note:IsVisible() and not P.Combat() then Module().nav.Reveal(note.key) end
    end)
    note:Hide()
    function ui.UpdateSampleNote(bar, config)
        local key, reason, off = Preview.SampleBlocker(bar, config, ui.sampleState)
        if key == note.key then return end
        note.key = key
        note:SetShown(key ~= nil)
        if key then
            local message = off and P.Tr("%s is off"):format(P.Tr(reason)) or P.Tr(reason)
            if not key:match("^bar%d") then message = P.Tr("All bars") .. "  ·  " .. message end
            P.SetTranslatedText(label, message)
        end
    end
end

------------------------------------------------------------------ the column
local function Fit(ui, column)
    local width, height = math.floor(column:GetWidth() or 0), math.floor(column:GetHeight() or 0)
    if width < 100 or height < 100 then return end
    local resized = ui.width ~= width - 2 * PAD
    ui.width = width - 2 * PAD
    if resized and ui.selectedHandle and ui.host:IsVisible() and not P.Combat() then
        P.ActionBarsPreviewFields.Show(ui, ui.selectedHandle, Adapter.Bar(), nil, true)
    end
    local fields = ui.fieldsHeight > 0 and ui.fieldsHeight + PAD or 0
    ui.zoomBar:Layout(ui.width)
    local top = PAD + ui.zoomBar.rowHeight + P.PreviewToolbar.BELOW + P.PreviewGroup.ROW
    local scenes = ui.showAs:Layout(math.max(1, ui.width - 86 - ui.snap:GetWidth())) + PAD
    ui.showAs:ClearAllPoints()
    ui.showAs:SetPoint("BOTTOMLEFT", column, "BOTTOMLEFT", PAD + 76, PAD + fields)
    ui.snap:SetPoint("BOTTOMRIGHT", column, "BOTTOMRIGHT", -PAD, PAD + fields)
    ui.height = math.max(MIN_HOST, height - top - PAD - fields - scenes)
    ui.host:SetPoint("TOPLEFT", column, "TOPLEFT", PAD, -top)
    P.EditorShell.PreviewHeight(ui.shell, MIN_HOST + top + PAD + fields + scenes)
    ui.host:SetSize(ui.width, ui.height)
    P.PreviewInteraction.SizeBar(ui.selection, ui.width)
    ui.Paint()
end

-- The fields under the preview changed their height: the preview takes what is left of the column.
local function FieldsChanged(ui, column)
    Fit(ui, column)
end

-- The preview column of the shell (spec.preview): returns { frame, ui }.
function P.ActionBarsPreviewHost(ctx, shell, parent)
    local column = CreateFrame("Frame", nil, parent)
    column:SetSize(420, 320)
    -- Toolbars manage their own visibility during layout. Switch the whole single-bar view together.
    local single = CreateFrame("Frame", nil, column)
    single:SetAllPoints(column)
    Preview.Build(ctx, single, -PAD, 400, 300, Adapter.Bar)
    local ui = ctx._msufSuiteActionBarPreview
    ui.single, ui.column = single, column
    ui.host:ClearAllPoints()
    ui.host:SetPoint("TOPLEFT", column, "TOPLEFT", PAD, -PAD)
    Adapter.preview, ui.shell = ui, shell
    -- Maximize builds its own copy of the page: the copy that shows is the one the adapter drives.
    column:HookScript("OnShow", function() Adapter.preview = ui end)
    ui.zoom = P.PreviewToolbar.NewZoom(function() ui.Paint() end)
    ui.zoomBar = P.PreviewToolbar.New(single, { actions = ui.zoom.actions })
    ui.zoomBar:SetPoint("TOPLEFT", column, "TOPLEFT", PAD, -PAD)
    ui.snap = P.PreviewSnap.Button(single)
    SampleNote(ui)
    ui.sampleBar = Adapter.Bar()
    ui.showAs = P.PreviewToolbar.New(single, {
        views = { { id = "default", label = "Default" }, { id = "normal", label = "Normal" },
            { id = "cooldown", label = "On cooldown" }, { id = "range", label = "Out of range" },
            { id = "alert", label = "Spell alert" }, { id = "pressed", label = "Pressed" } },
        view = function() return ui.sampleState or "default" end,
        viewShown = function(id) return Preview.SampleSupported(ui.sampleBar, id) end,
        setView = function(id)
            if P.Combat() then return end
            ui.explicitDefault = id == "default"
            ui.sampleState = id ~= "default" and id or nil
            ui.Paint()
        end,
    })
    local caption = P.T.Font(ui.showAs, "GameFontHighlightSmall", "Show it as", P.T.colors.muted)
    caption:SetPoint("RIGHT", ui.showAs, "LEFT", -6, 0)
    ui.showAs:Refresh()
    local clip = CreateFrame("Frame", nil, ui.host)
    clip:SetPoint("TOPLEFT", ui.host, "TOPLEFT")
    clip:SetPoint("BOTTOMRIGHT", ui.host, "BOTTOMRIGHT", 0, 40)
    clip:SetClipsChildren(true)
    ui.canvas:SetParent(clip)
    clip:SetScript("OnMouseUp", function(_, key)
        if key == "LeftButton" and not P.Combat() then Preview.Select(ui, "canvas", nil, true) end
    end)
    local input = P.PreviewCanvas.BindView(ui.zoom, clip)
    input:Button(ui.backdrop, true)
    -- A click selects the element's part, on the tab that holds its settings.
    ui.onSelect = function(handle)
        local info = Meta.handles[handle]
        local part = info and info.part or Module().spec.global
        ui.clicked = handle
        Module().nav.SelectPart(part, { show = true, kind = Adapter.ScopeFor(part) })
    end
    Drag.Attach(ui)
    input:Handles(ui.handleKit)
    ui.groupHint = P.PreviewGroup.Hint(ui.host, true)
    P.PreviewToolbar.EscapeFits(ui.handleKit.opts, ui.zoom)
    Motion.Attach(ui)
    Freeze(ui)
    P.ActionBarsPreviewFields.Build(ctx, ui, single)
    ui.onFields = function() FieldsChanged(ui, column) end
    column:SetScript("OnSizeChanged", function() Fit(ui, column) end)
    M.TrackRefresh(ctx, function() if ui.selectedHandle and column:IsVisible() then Show(ui, ui.selectedHandle) end end)
    return { frame = column, ui = ui }
end
