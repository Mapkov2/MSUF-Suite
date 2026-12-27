-- Layout, exact fields and MSUF Colors checks of one editor module page, run by
-- suite_editor_shell_contract.lua after its own sections (same world, same page):
--   (i)   columns: at every body width MSUF's window allows (its smallest window leaves
--         612 px, its largest 1472 px) the parts list (always docked), the preview
--         and the inspector follow the selected order inside the body and never overlap; the
--         inspector keeps a readable width (320 menu units at least) and builds its panels at that
--         width (no row wider than the inspector); the preview keeps 420 px until the list
--         and the inspector are at their floors (160 and 320 menu units: the preview then takes the
--         rest, Menu/EditorShell.lua Columns);
--   (ii)  the preview column: a page that declares a taller preview (EditorShell.PreviewHeight)
--         is clipped to the column and scrolls with the mouse wheel, within its height;
--   (iii) the exact fields under the preview (Menu/PreviewFields.lua): a geometry key's field
--         is revealed and flashed, a typed value is one undo step, an unchanged one none, the
--         limits clamp, a write elsewhere repaints the box, "Auto" shows for an automatic size,
--         the reset shows the changed state and resets in one step, combat locks the field;
--   (iv)  MSUF Colors: a module whose editor owns its colors shows a note instead of its color
--         rows (each color is found once, in the editor) and "Edit in <page>" lands on a part
--         that offers the colors shortcut (:::; a homes page: a section whose heading has it).
local c = ...
local env, P, M, mod, ui, Check, ID = c.env, c.P, c.M, c.mod, c.ui, c.Check, c.ID
local Registry, Nav, mw = mod.registry, mod.nav, c.mw
local WIDTHS, HEIGHT, MIN_INSPECTOR, MIN_PREVIEW, MIN_LIST = { 1472, 1200, 1072, 996, 916, 900, 760, 612 }, 624, 320, 420, 160
-- Modules whose preview has exact fields under its selection bar (P.PreviewFields) and draws its
-- elements in this world (the Damage meter's and the Tooltips' samples need their runtime: their
-- fields are checked by suite_damage_meter_preview_geometry_contract.lua and
-- suite_tooltips_basics_view_contract.lua).
local FIELDS = { bags = true, chat = true }

------------------------------------------------------------------ rectangles
-- The world keeps anchors as data; this resolves a frame's box in body coordinates (y up).
local function Resolver(body, width, height)
    local cache = { [body] = { left = 0, right = width, top = 0, bottom = -height } }
    local function Anchor(rect, point)
        local x = point:find("LEFT") and rect.left or point:find("RIGHT") and rect.right or (rect.left + rect.right) / 2
        local y = point:find("TOP") and rect.top or point:find("BOTTOM") and rect.bottom or (rect.top + rect.bottom) / 2
        return x, y
    end
    local function Span(low, high, middle, size)
        if low and high then return low, high end
        if not size then return nil end
        if low then return low, low + size end
        if high then return high - size, high end
        if middle then return middle - size / 2, middle + size / 2 end
    end
    local Rect
    function Rect(frame, depth)
        if not frame or depth > 40 then return nil end
        if cache[frame] then return cache[frame] end
        if frame.allPoints then
            local rect = Rect(frame.allPoints == true and frame:GetParent() or frame.allPoints, depth + 1)
            cache[frame] = rect
            return rect
        end
        local h, v = {}, {}
        for _, point in ipairs(frame.points or {}) do
            local rel = Rect(point.relativeTo or frame:GetParent(), depth + 1)
            if not rel then return nil end
            local x, y = Anchor(rel, point.relativePoint or point.point)
            x, y = x + (point.x or 0), y + (point.y or 0)
            local name = point.point
            if name:find("LEFT") then h.low = x elseif name:find("RIGHT") then h.high = x else h.middle = x end
            if name:find("BOTTOM") then v.low = y elseif name:find("TOP") then v.high = y else v.middle = y end
        end
        local left, right = Span(h.low, h.high, h.middle, frame.width)
        local bottom, top = Span(v.low, v.high, v.middle, frame.height)
        if not (left and bottom) then return nil end
        local rect = { left = left, right = right, top = top, bottom = bottom }
        cache[frame] = rect
        return rect
    end
    return function(frame) return Rect(frame, 0) end
end

local function Inside(rect, width, height)
    return rect.left >= -0.5 and rect.right <= width + 0.5 and rect.top <= 0.5 and rect.bottom >= -height - 0.5
end

------------------------------------------------------------------ (i) columns
local function Walk(frame, visit, depth)
    depth = depth or 0
    if depth > 30 or not frame or not frame.GetChildren then return end
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit, depth + 1) end
end

-- The inspector's panels follow its width, and nothing in them is wider.
local function InspectorFits(width, label)
    local inspector = ui.inspector
    local own = math.floor(inspector:GetWidth() + 0.5)
    if not inspector.panelWidth then return end
    Check(inspector.panelWidth == own, ("%s: the inspector panels are %s px wide in a %d px inspector"):format(label,
        tostring(inspector.panelWidth), own))
    Walk(inspector, function(frame)
        if frame ~= inspector and frame:IsVisible() and (frame.width or 0) > own + 0.5 then
            Check(false, ("%s: a %s in the inspector is %d px wide (inspector %d)"):format(label, frame:GetObjectType(),
                frame.width, own))
        end
    end)
end

-- The frames of the three columns, left to right: the list, the preview column (when the page has a
-- preview) and the inspector.
local function ColumnFrames()
    local order = ui.columns.order
    local settingsFirst = order == "first" or order == "settingsPreviewParts" or order == "previewSettingsParts"
    local frames = settingsFirst and { ui.inspector, ui.elementPanel } or { ui.elementPanel, ui.inspector }
    local preview = (order == "first" or order == "right") and 3
        or (order == "previewPartsSettings" or order == "previewSettingsParts") and 1 or 2
    if ui.preview then table.insert(frames, preview, ui.previewColumn) end
    return frames, preview
end

local function CheckOrder(rects, count, width, label)
    for index = 1, count do
        if Check(rects[index], label .. ": a column has no place") then
            Check(Inside(rects[index], width, HEIGHT), label .. ": a column leaves the body")
        end
    end
    for a = 1, count - 1 do
        Check(rects[a] and rects[a + 1] and rects[a].right <= rects[a + 1].left + 0.5,
            ("%s: columns %d and %d overlap or stand in the wrong order"):format(label, a, a + 1))
    end
end

local function ShellColumns(width)
    local label = ("%s %d px"):format(ID, width)
    local columns = ui.columns
    local Rect = Resolver(ui.body, width, HEIGHT)
    local frames, preview = ColumnFrames()
    local rects = {}
    for index, frame in ipairs(frames) do rects[index] = Rect(frame) end
    CheckOrder(rects, #frames, width, label)
    Check(columns.inspector >= MIN_INSPECTOR, label .. ": the inspector is narrower than " .. MIN_INSPECTOR)
    if ui.preview and rects[preview] then
        local column, frame = rects[preview], Rect(ui.preview.frame)
        local room = column.right - column.left
        Check(room >= math.min(MIN_PREVIEW, width - MIN_LIST - MIN_INSPECTOR - 8),
            label .. ": the preview column is too small to use")
        Check(frame and math.abs((frame.right - frame.left) - room) < 0.5, label .. ": the preview frame does not fill its column")
    end
    Check(ui.elementPanel:IsShown(), label .. ": the list is not docked")
    InspectorFits(width, label)
end

-- Nameplates lays its editor out itself (NameplatesPreviewLayout.Apply) with the shared rules.
local function OwnColumns(width)
    local label = ("%s %d px"):format(ID, width)
    local columns = ui.columns
    if not Check(columns and columns.inspector, label .. ": the editor has no columns") then return end
    local rects = {}
    local function Add(x, w) rects[#rects + 1] = { left = x, right = x + w, bottom = 0, top = 0 } end
    Add(columns.listX or 0, columns.list)
    Add(columns.previewX, columns.preview)
    Add(columns.inspectorX, columns.inspector)
    table.sort(rects, function(a,b) return a.left < b.left end)
    CheckOrder(rects, 3, width, label)
    Check(columns.inspector >= MIN_INSPECTOR, label .. ": the inspector is narrower than " .. MIN_INSPECTOR)
    Check(columns.preview >= math.min(MIN_PREVIEW, width - MIN_LIST - MIN_INSPECTOR - 8),
        label .. ": the preview is too narrow")
    Check(ui.elementPanel:IsShown(), label .. ": the list is not docked")
end

local saved = { ui.body:GetWidth(), ui.body:GetHeight() }
-- The world keeps anchors as data: the inspector's scroll areas follow its width as their anchors
-- make them in the game (EditorInspector.lua: 1 px inside the inspector's sides).
local inspectorWidth = ui.inspector.SetWidth
ui.inspector.SetWidth = function(self, width)
    inspectorWidth(self, width)
    for _, area in ipairs({ self.clip, self.allHolder, self.allHolder and self.allHolder.clip }) do
        area:SetSize(width - 2, HEIGHT - 124)
    end
end

local view = M.EditorShell and M.EditorShell.Mount and M.GetPersistentMenuStateTable("editorView")
local initial = view and view.order
-- (ui.workspace: the Nameplates header; the CDM page marks its shell ui with workspace = true.)
local header = type(ui.workspace) == "table" and ui.workspace or ui.hudTab and P.HUDMenu.ui.head or ui
if view then Check(P.EditorShell.Layout == M.EditorShell.Layout, ID .. ": Suite bypasses the common layout") end
for _, order in ipairs(view and { "first", "center", "right", "previewPartsSettings", "previewSettingsParts", "settingsPreviewParts" } or { "center" }) do
    if view then
        local choose, open = nil, M.Widgets.OpenDropdown
        M.Widgets.OpenDropdown = function(_, items, _, callback) assert(#items == 6) choose = callback end
        local button = assert(header.layoutButton, ID .. ": no Layout action")
        button:GetScript("OnClick")(button)
        M.Widgets.OpenDropdown = open
        choose(order)
        local cols = ui.columns
        local left = order == "previewPartsSettings" or order == "previewSettingsParts"
        local partsLast = order == "settingsPreviewParts" or order == "previewSettingsParts"
        Check(view.order == order and cols.order == order and (cols.inspectorX < cols.listX) == (order == "first" or partsLast)
            and (cols.preview == 0 or (cols.previewX < cols.inspectorX) == (order == "center" or left)), ID .. ": did not switch immediately to " .. order)
    end
    for _, width in ipairs(WIDTHS) do
        ui.body:SetSize(width, HEIGHT)
        ui:Layout()
        mod.inspector.Refresh(ui, true)
        if ui.mod == mod then ShellColumns(width) else OwnColumns(width) end
    end
end
if view then view.order = initial end

-- Resize the same full list through the page's actual size handler, including a same-column control.
if ID == "chat" and P.EditorHomes.Of(mod) then
    local holder, entry = ui.inspector.allHolder, ui.ctx.entry
    local kind, part, tab = Nav.Current()
    -- Probe the host separately so losing the Suite's grid binding fails on a capable host.
    local fixture = env.CreateFrame("Frame", nil, env.UIParent)
    fixture:Hide()
    local supportsResize = M.Widgets.SettingsRows({ key = "test", refreshers = {} }, fixture, {
        width = 300, columns = 1, rows = { { id = "resize", kind = "toggle", label = "Test",
            get = function() return false end, set = function() end } },
    }).resizeCell
    local home
    local function Resize(width)
        ui.body:SetSize(width, HEIGHT)
        c.fire(ui.body, "OnSizeChanged", width, HEIGHT)
        mw:RunTimers(1000)
        local panel = assert(mod.allSettings.Current(ui))
        assert(ui.ctx.entry == entry and panel.part.home.key == home and panel.frame:IsShown())
        local frames, visible = 0, 0
        Walk(holder.content, function(frame) frames = frames + 1 end)
        for _, child in ipairs({ holder.content:GetChildren() }) do
            if child:IsShown() then visible = visible + 1 end
        end
        assert(visible == 1, "Chat resize left another full list visible")
        InspectorFits(width, "Chat " .. home)
        return panel, frames, #entry.searchWidgets, ui.inspector.panelWidth
    end
    local function CheckCaption(panel, label, checkNarrow)
        local wide = label:GetWidth()
        local h, u, w = label.GetStringHeight, label.GetUnboundedStringWidth, label.GetStringWidth
        label.GetStringHeight = function(self) return self:GetWidth() < wide and 42 or 14 end
        label.GetUnboundedStringWidth = function() return wide - 4 end
        label.GetStringWidth = label.GetUnboundedStringWidth
        assert(Resize(900) == panel and label:GetWidth() < wide)
        checkNarrow()
        assert(Resize(1310) == panel and label:GetWidth() == wide)
        label.GetStringHeight, label.GetUnboundedStringWidth, label.GetStringWidth = h, u, w
    end
    local function CheckPageHeight(field, title)
        local width, column = field:GetWidth(), ui.inspector.panelWidth
        local metrics, pageWidth, pageHeight = M.GetContentMetrics, entry.layoutWidth, entry.layoutHeight
        local function SetHeight(height)
            M.GetContentMetrics = function() return pageWidth, height end
            assert(M.PageEntryMatchesLayout(entry, entry.layoutSlot))
            mw:RunTimers(1000)
            M.GetContentMetrics = metrics
            assert(entry.layoutHeight == height and ui.ctx.entry == entry and ui.inspector.panelWidth == column)
            local point, _, _, _, y = field:GetPoint(field:GetNumPoints())
            assert(field:GetWidth() == width and field:IsVisible() and point == "TOPLEFT"
                and y <= -title:GetHeight() - 4, "page height change lost the wrapped title offset")
        end
        SetHeight(pageHeight + 2)
        SetHeight(pageHeight)
    end
    local function CheckField(panel, row)
        local field = row.widgets[1]
        local title = assert(P.HM.GetControlTitle(field))
        -- The host creates auto-height titles. The stub stores only explicit sizes.
        local getHeight, setHeight = title.GetHeight, title.SetHeight
        local fullWidth, natural, fixed = title:GetWidth(), 14
        function title:GetHeight() return fixed or (self:GetWidth() < fullWidth and 42 or natural) end
        function title:SetHeight(h) fixed = h ~= 0 and h or nil end
        local offset, rowHeight = select(5, field:GetPoint(1)), row.height
        local function CheckWrap()
            CheckCaption(panel, title, function()
                assert(title:GetHeight() >= 42 and row.height > rowHeight, "field title did not wrap")
                local point, _, _, _, y = field:GetPoint(field:GetNumPoints())
                assert(point == "TOPLEFT" and y <= -title:GetHeight() - 4, "field overlaps its title")
                CheckPageHeight(field, title)
            end)
            assert(title:GetHeight() == natural and select(5, field:GetPoint(1)) == offset and row.height == rowHeight,
                "field title did not reset at wide width: " .. row.id)
        end
        CheckWrap()
        natural = getHeight(title)
        assert(title:GetHeight() == natural, "field title kept a fixed height")
        CheckWrap()
        title.GetHeight, title.SetHeight = getHeight, setHeight
    end
    local function CheckHome(name, key)
        home = name
        assert(Nav.SelectPart(home) and Nav.Reveal(key, { quiet = true }))
        mw:RunTimers(1000)
        local first, frames, refs, wide = Resize(1310)
        local field = assert(first.rowByKey[key].widgets[1])
        local searchId = assert(field._msuf2SearchRegistryId, key .. " lacks a search identity")
        local input = name == "sounds" and assert(first.rowByKey.whisperSound.widgets[1])
        if input then
            assert(input ~= field and first.rowByKey.whisperSoundKit.widgets[1] == field,
                "Sound picker and custom input must be separate controls")
        end
        local inset = first.width - field:GetWidth()
        if supportsResize then
            CheckField(first, first.rowByKey[key])
            if input then CheckField(first, first.rowByKey.whisperSound) end
        end
        for _, width in ipairs({ 1312, 900, 1310, 900, 1310, 1310 }) do
            local panel, count, widgets, column = Resize(width)
            assert((width == 900 and column < wide) or (width ~= 900 and column == wide), "Chat column did not follow body")
            if supportsResize then
                assert(panel == first and count == frames and widgets == refs,
                    ("Chat %s resize %d retained frames %d -> %d, search references %d -> %d"):format(home, width, frames, count, refs, widgets))
                assert(panel.rowByKey[key].widgets[1] == field and field._msuf2SearchRegistryId == searchId,
                    "Chat search target changed on resize")
                if input then
                    assert(panel.rowByKey.whisperSound.widgets[1] == input, "Custom sound input changed on resize")
                    assert(input:GetWidth() == field:GetWidth(),
                        ("Custom sound input width %d, picker %d at %d"):format(input:GetWidth(), field:GetWidth(), width))
                end
            else
                field = assert(panel.rowByKey[key].widgets[1])
            end
            assert(panel.width == holder.clip:GetWidth() - 10, "Chat full list kept its old width")
            assert(field:GetWidth() == panel.width - inset,
                ("Chat field width %d, expected %d at %d"):format(field:GetWidth(), panel.width - inset, width))
            for _, group in ipairs(panel.order) do
                assert(group.frame:GetWidth() == panel.width, "Chat section kept its old width")
                for _, row in ipairs(group.shown) do
                    assert(row.frame:GetWidth() == panel.width - row.indent, "Chat row kept its old width")
                end
            end
        end
        assert(Nav.Reveal(key, { quiet = true }))
        mw:RunTimers(1000)
        assert(mod.allSettings.Current(ui).rowByKey[key].widgets[1] == field and field:IsVisible(), key .. " reveal lost its field")
    end
    CheckHome("window", "panelGradient")
    if supportsResize then
        assert(Nav.Reveal("insetBorder", { quiet = true }))
        mw:RunTimers(1000)
        local panel = Resize(1310)
        local toggle = assert(panel.rowByKey.insetBorder.widgets[1])
        local label, hit = assert(P.HM.GetControlLabel(toggle)), assert(toggle._msuf2LabelHit)
        CheckCaption(panel, label, function()
            assert(hit:GetHeight() == 48 and label:GetPoint(1) == "TOPLEFT", "wrapped toggle hit area")
        end)
        assert(hit:GetHeight() == 28 and label:GetPoint(1) == "LEFT", "wide toggle did not reset")
    end
    CheckHome("sounds", "whisperSoundKit")
    assert(Nav.SelectPart(part, { kind = kind, tab = tab }))
end

------------------------------------------------------------------ (ii) the preview column scrolls
if ui.mod == mod and ui.preview then
    ui.body:SetSize(1072, HEIGHT)
    ui:Layout()
    local declared = ui.previewContentHeight
    local Shell, column, frame = P.EditorShell, ui.previewColumn, ui.preview.frame
    local visible = ui.columns.visible
    Shell.PreviewHeight(ui, visible + 300)
    Check(frame:GetHeight() == visible + 300 and column:DoesClipChildren() and column.mouseWheelEnabled == true,
        ID .. ": a taller preview is not clipped to a scrolling column")
    local wheel = column:GetScript("OnMouseWheel")
    wheel(column, -1)
    local _, _, _, _, y = frame:GetPoint(1)
    Check(y == 40 and ui.previewOffset == 40, ID .. ": the mouse wheel did not scroll the preview")
    for _ = 1, 20 do wheel(column, -1) end
    Check(ui.previewOffset == 300, ID .. ": the preview scrolled past its end")
    Shell.PreviewHeight(ui, 0)
    Check(ui.previewOffset == 0 and not column:DoesClipChildren() and not column.mouseWheelEnabled
        and frame:GetHeight() == visible, ID .. ": a preview that fits still scrolls")
    Shell.PreviewHeight(ui, declared)
    -- Skinning and Tooltips declare their whole sample (a vertical micro bar and a toast, the stage
    -- and its fields).
    if ID == "skinning" and ui.skinPreview then
        local preview, db = ui.skinPreview, P.SkinningStore.Loaded().DB
        local stage, title, enabled = preview.stage, preview.subject, db.skins.microMenu
        db.skins.microMenu = true
        preview.SetStage("micro")
        local rule, reads = env.C_GameRules.GetGameRuleAsFloat, 0
        env.C_GameRules.GetGameRuleAsFloat = function(...)
            reads = reads + 1
            return rule(...)
        end
        preview.Layout()
        Check(reads == 1 and preview.micro.bar:IsShown(), "fitting and placing the Micro Bar ran " .. reads .. " layouts")
        db.skins.microMenu, reads = false, 0
        preview.Layout()
        Check(reads == 0 and not preview.micro.bar:IsShown(), "the disabled Micro Bar ran " .. reads .. " layouts")
        env.C_GameRules.GetGameRuleAsFloat, db.skins.microMenu = rule, enabled
        preview.SetStage(stage, title)
        preview.Layout()
    end
    if ID == "skinning" or ID == "tooltipAppearance" then
        Check((ui.previewContentHeight or 0) > 0, ID .. ": the preview does not declare its height")
    end
end
ui.inspector.SetWidth = inspectorWidth
ui.body:SetSize(saved[1] or 1500, saved[2] or 700)
ui:Layout()

------------------------------------------------------------------ (iii) exact fields
-- The part's settings the preview edits (registry geometry flags).
local function GeometryKeys(part, scope)
    local keys = {}
    for _, group in ipairs(Registry.GroupsFor(part)) do
        for _, key in ipairs(Registry.SettingsFor(part, group, scope)) do
            if Registry.PreviewEdited(Registry.Setting(key)) then keys[#keys + 1] = key end
        end
    end
    return keys
end

-- The first geometry key whose element, selected in the preview, shows an exact field for it.
local function FindField()
    for _, scope in ipairs(Registry.Scopes()) do
        c.SetScope(scope)
        for _, part in ipairs(Registry.PartsFor(scope)) do
            for _, key in ipairs(GeometryKeys(part, scope)) do
                if mod.adapter.SelectInPreview and mod.adapter.SelectInPreview(part.key, key, ui) then
                    mw:RunTimers(50)
                    local box, field = P.PreviewFields.Reveal(key)
                    if box then return field, key end
                end
            end
        end
    end
end

local function History(run)
    local count, with = 0, P.WithHistory
    P.WithHistory = function(...)
        count = count + 1
        return with(...)
    end
    run()
    P.WithHistory = with
    return count
end

local function Type(field, value)
    c.fire(field.box, "OnEditFocusGained")
    field.box:SetText(tostring(value))
    c.fire(field.box, "OnEditFocusLost")
end

local function CheckField(field, key)
    local data, box, label = field.data, field.box, ID .. " " .. key
    local before = data.get()
    Check((field.label and field.label:GetText() or "") ~= "", label .. ": the field has no label")
    -- A value inside the limits that differs from the shown one.
    local low, high = data.min or -math.huge, data.max or math.huge
    local value = math.max(low, math.min(high, before + data.step))
    if value == before then value = math.max(low, before - data.step) end
    Check(History(function() Type(field, value) end) == 1 and data.get() == value, label .. ": a typed value is not one undo step")
    Check(History(function() Type(field, value) end) == 0, label .. ": an unchanged value wrote")
    if data.max then
        Type(field, data.max + 1000)
        Check(data.get() == data.max, label .. ": the field ignores its limit")
    end
    data.set(before)
    P.Refresh()
    mw:RunTimers(50)
    Check(field.source.auto and field.source.auto(field) and box:GetText() == P.Tr("Auto") or box:GetText() == tostring(data.get()),
        label .. ": the box did not follow a write elsewhere: " .. tostring(box:GetText()))
    if field.source.changed then
        Type(field, value)
        P.Refresh()
        mw:RunTimers(50)
        Check(field.resetButton:IsShown() == field.source.changed(field), label .. ": the reset does not show the changed state")
        if field.resetButton:IsShown() then
            Check(History(function() field.resetButton:GetScript("OnClick")(field.resetButton) end) == 1
                and not field.source.changed(field), label .. ": the reset did not return the value in one step")
            mw:RunTimers(50)
            Check(not field.resetButton:IsShown(), label .. ": the reset still shows after the reset")
        end
    end
    local lockdown = env.InCombatLockdown
    env.InCombatLockdown = function() return true end
    local now = data.get()
    Check(History(function() Type(field, now + data.step) end) == 0 and data.get() == now and not data.enabled(),
        label .. ": combat did not lock the field")
    env.InCombatLockdown = lockdown
    data.set(before)
    P.Refresh()
    mw:RunTimers(50)
end

if FIELDS[ID] then
    local flashed
    local effect = P.T.PlayNeonFlash and "PlayNeonFlash" or "PlayAlpha"
    local play = P.T[effect]
    P.T[effect] = function(region, ...)
        flashed = region
        return play(region, ...)
    end
    local field, key = FindField()
    P.T[effect] = play
    if Check(field, ID .. ": no geometry key reveals an exact field under the preview") then
        Check(flashed and flashed == (effect == "PlayNeonFlash" and field.frame or field.flash), ID .. ": revealing a field did not flash it")
        CheckField(field, key)
    end
end

------------------------------------------------------------------ (iv) MSUF Colors
local colorRules = 0
for _, rule in pairs(P.catalog[ID] and P.catalog[ID].rules or {}) do
    if rule.color and not rule.hidden then colorRules = colorRules + 1 end
end
local HUD_IDS = {
    characterPanel = true, objectives = true, announcements = true, xpBar = true,
    skyriding = true, flightTimer = true, questProgress = true,
}
local sectionId = ID == "skinning" and "colors_suite_skin"
    or HUD_IDS[ID] and "colors_suite_hud" or ("colors_suite_" .. ID)
if colorRules > 0 or ID == "skinning" then
    local ctx = { key = "opt_colors", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
    local b = P.W.PageBuilder(ctx)
    local built = {}
    local lazy = b.LazyCollapsibleSection
    b.LazyCollapsibleSection = function(self, id, ...)
        local body = lazy(self, id, ...)
        built[id] = body
        return body
    end
    P.BuildColorsCategory(ctx, b)
    local body = built[sectionId]
    if Check(body, ID .. ": MSUF Colors lost section " .. sectionId) then
        P.EnsureSectionContent(body)
        if HUD_IDS[ID] then
            Walk(body, function(frame)
                local view = frame._msuf2ExactTabView
                if view and view.value == ID and view.select then view.select(ID) end
            end)
        end
        local button, colorWidget
        Walk(body, function(frame)
            if frame:GetObjectType() == "Button" and frame._msufSuitePreviewEditor == ID then button = frame end
            if frame._msuf2CommandAction and frame.GetRGB and frame:IsShown() then colorWidget = frame end
        end)
        if ID ~= "skinning" then
            Check(colorWidget ~= nil, ID .. ": MSUF Colors did not expose live synced color pickers")
        end
        if Check(button, ID .. ": MSUF Colors section has no Open preview button") then
            button:GetScript("OnClick")(button, "LeftButton")
            mw:RunTimers(200)
            local scope, partKey = Nav.Current()
            local inspector = (Nav.ui or ui).inspector
            if P.EditorHomes.Of(mod) then
                -- A homes page: it opens a section with colors, its heading's ::: (or a color row) in view.
                local panel, colors = mod.allSettings.Current(Nav.ui or ui), 0
                for _, group in ipairs(panel and panel.order or {}) do
                    local dots = group.header.colorDots
                    if dots and dots:IsVisible() then colors = colors + 1 end
                    for _, row in ipairs(group.shown or {}) do
                        local editor = row.spec.editor
                        if (editor == "homeColor" or editor == "homeSwatches") and row.frame:IsVisible() then colors = colors + 1 end
                    end
                end
                Check(colors > 0, ID .. ": Open preview did not open a section with colors: " .. tostring(partKey))
            else
                local offer = P.EditorChips.Offer(mod, inspector, Registry.Part(partKey), scope)
                Check(offer.colors, ID .. ": Open preview did not land on a part with the colors shortcut: " .. tostring(partKey))
            end
        end
    end
end

-- Leave the already visited editor and follow its real Colors link back through the host.
if ID == "chat" or ID == "actionbars" then
    local function Settle()
        mw:RunTimers(1000)
        if M.Theme.StopAllMenuAnimations then M.Theme.StopAllMenuAnimations() end
    end
    local cached = assert(Nav.ui)
    assert(M.SelectPage("opt_colors"))
    Settle()
    assert(M.ColorsSetPainterCategory and M.ColorsEnsureCategoryBuilt, ID .. ": Colors page did not bind its category controls")
    M.ColorsSetPainterCategory("suite")
    M.ColorsEnsureCategoryBuilt(sectionId)
    local section = assert(M.cache.opt_colors.sections[sectionId], sectionId)
    section._msuf2CollapsibleEntry.SetOpenImmediate(true)
    Settle()
    local link
    Walk(section, function(frame)
        if frame._msufSuitePreviewEditor == ID and frame:IsVisible() and frame:IsEnabled() then link = frame end
    end)
    assert(link and M.activeKey == "opt_colors" and not cached.inspector:IsVisible(), ID .. ": invalid Colors fixture")
    link:Click("LeftButton")
    Settle()
    assert(M.activeKey == mod.page and Nav.ui == cached and cached.inspector:IsVisible() and not link:IsVisible(),
        ID .. ": Open preview did not reopen the cached editor from Colors")
    print("ok cached Colors preview " .. ID)
end
