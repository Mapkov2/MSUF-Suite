-- Preview geometry contract of the damage meter page (pattern v2 items 7-10, P2 brief step 7):
-- the meter sample in the editor's preview column (DamageMeterPreviewNav.lua) on a native
-- window-shaped stand-in: every handle names its PreviewMeta entry; a click inspects its part, a
-- list click selects the part's element (shared handles keep their part, Details opens the
-- breakdown); drag, arrows and the selection bar write the move keys; size and layer are number
-- fields under the selection bar (no slider anywhere in the column); the grips write the Meta
-- keys in one step (the window keeps its top-left); the layer menu writes the layer key; Select
-- in preview lights the exact field; the timers tick only while the preview shows and a timer is
-- drawn; combat refuses writes; nothing polls while idle. Pass 3: the bars grow (the driver runs
-- while the rows show), the Sample menu (Breakdown open / Hover a bar / In a raid), Shift + corner
-- scales the window, the value columns' edge grips, every click selects (the Fight button too),
-- the layer icon and adapter.OpenLayer open the layer popup. Replaces the accordion-era
-- suite_meter_preview_editor_contract.lua (its drag/arrow/combat/lifecycle checks are kept here).
-- usage: lua suite_damage_meter_preview_geometry_contract.lua <root> [flavor] [host]
local root = assert(arg[1]):gsub("\\", "/")
local host = arg[3] or root .. "/../MidnightSimpleUnitFrames-7.0"
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { locale = "deDE" })
local env, M, world = mw.env, mw.M, mw.world
-- Client visibility includes every ancestor; the generic widget stubs only
-- model each region's own shown flag.
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end, IsAddOnLoaded = function(name) local loaded = name ~= "EllesmereUIDamageMeters" return loaded, loaded end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
local function Load(addon, namespace)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a"); file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
            assert(ok, tostring(message))
        end
    end
end
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.Config("damageMeter").enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
local c = P.S.Config("damageMeter")
do
    local config = { w1Layer = 26, barsLayer = -1, nameLayer = 1, valueLayer = 30, iconLayer = -1 }
    local D = { M = { config = config }, ShapeRow = function() end }
    local ok, err = world:LoadFile(root .. "/MSUF_Suite_DamageMeter/IconLayout.lua", "MSUF_Suite_DamageMeter",
        { Suite = P.S, DamageMeter = D })
    assert(ok, err)
    local row = env.CreateFrame("Frame", nil, env.UIParent)
    row.win, row.kind = { index = 1, menuPreview = true }, "list"
    for _, key in ipairs({ "bar", "nameHost", "valueHost", "iconHost" }) do
        row[key] = env.CreateFrame("Frame", nil, row)
    end
    D.StyleRowSurfaces(row)
    assert(row.nameHost:GetFrameLevel() < row.bar:GetFrameLevel() and row.bar:GetFrameLevel() < row.valueHost:GetFrameLevel(),
        "the sample ignored the selected window's rank on an automatic bar")
    config.w1Layer = -1
    D.StyleRowSurfaces(row)
    assert(row.bar:GetFrameLevel() < row.nameHost:GetFrameLevel(), "Auto kept a stale window rank")
end
local ui, paints = nil, 0
-- Native window-shaped sample; the real runtime's anchors are checked by
-- suite_meter_menu_preview_contract. Navigation uses the real host below.
local function Frame(kind, owner, width, height, x, y)
    local frame = env.CreateFrame(kind, nil, owner)
    frame:SetSize(width, height); frame:SetPoint("TOPLEFT", owner, "TOPLEFT", x or 0, y or 0)
    return frame
end
local inRaid = false
-- The sample kind the page asked for: "hover" draws the hover tooltip (as the runtime's HoverTip).
local function Sample(win, parent, kind)
    win.previewSample = kind
    -- Rows in raids decide the height in the raid sample and while the player is in a raid (D.RaidRows).
    local rows = (inRaid or kind == "raid") and c["w" .. win.index .. "RaidRows"] or 0
    win.raidRows = rows > 0 and rows or nil
    win.tipShown = kind == "hover" and c.hoverTooltip == true
    if win.tipShown then win.sampleTip = win.sampleTip or Frame("Frame", parent, 260, 90) end
    if win.sampleTip then win.sampleTip:SetShown(win.tipShown) end
    return win
end
P.S.DamageMeterDrawMenuPreview = function(parent, index, details, kind)
    assert(ui.ctx.wrapper:IsVisible() and M.activeKey == "suite_damageMeter", "preview painted before its owning page was shown")
    paints = paints + 1
    if parent.meterTestWindow then
        local win = parent.meterTestWindow
        win.index = index
        win.previewTimerShown, win.detailsSample = c.timer, details == true
        return Sample(win, parent, kind)
    end
    local win = { index = index, frame = Frame("Frame", parent, 260, 170), buttons = {}, rows = {}, capacity = 3, overall = false }
    win.panel = Frame("Button", win.frame, 258, 148)
    win.detailsSample = details == true
    win.sampleTimer = Frame("Frame", parent, 104, 34)
    win.previewTimerShown = c.timer
    win.header, win.body = Frame("Button", win.frame, 260, 22), Frame("Frame", win.frame, 258, 148, 1, -23)
    win.title, win.timer = win.header:CreateFontString(), win.header:CreateFontString()
    win.title:SetSize(100, 18); win.timer:SetSize(30, 18)
    for _, key in ipairs({ "settings", "reset", "session", "type", "sessionToggle" }) do win.buttons[key] = Frame("Button", win.header, 18, 18) end
    for i = 1, 3 do
        local row = Frame("Button", win.body, 258, 18, 0, -(i - 1) * 20)
        row.valueHost = Frame("Frame", row, 258, 18)
        row.nameText, row.valueText, row.rankText, row.icon =
            row:CreateFontString(), row.valueHost:CreateFontString(), row:CreateFontString(), row:CreateTexture()
        row.bar, row.track = env.CreateFrame("StatusBar", nil, row), row:CreateTexture()
        local fill = row.bar:CreateTexture()
        row.bar.GetStatusBarTexture = function() return fill end
        win.rows[i] = row
    end
    parent.meterTestWindow = win
    return Sample(win, parent, kind)
end
local build = P.BuildMeterMenuPreview
P.BuildMeterMenuPreview = function(workspace, ...)
    ui = workspace
    return build(workspace, ...)
end
-- A page built while hidden paints nothing; shown, the preview paints (in the game the watcher's
-- OnShow fires with the page; this world does not propagate OnShow, so the test wakes it).
local cold = assert(M.BuildPageEntry("suite_damageMeter", false))
M.RunEntryRefreshers(cold)
assert(paints == 0, "hidden page build painted its preview")
assert(M.SelectPage("suite_damageMeter"))
mw:RunTimers()
assert(ui and ui.meterPreview, "the page did not build its preview")
-- The first tab opens on its look page; "For all windows" shows this sample.
if P.DamageMeterLooks.Active() then P.DamageMeterLooks.Leave() end
ui.refreshPreview()
mw:RunTimers()
local Nav, Geometry, Meta = P.DamageMeterPreviewNav, P.DamageMeterPreviewGeometry, P.DamageMeterPreviewMeta
local mod = P.EditorRegistry.Modules().damageMeter
local shell = mod.nav.ui
local preview = assert(Nav.preview, "the preview column has no meter preview")
assert(preview == ui.meterPreview and shell and shell.preview and shell.preview.frame == ui.header,
    "the preview is not the shell's preview column")
local E, targets = P.MeterPreviewEditor, preview.targets
assert(paints > 0 and targets and preview.selection and #preview.layerButtons == 0, "the interactive preview did not paint")
-- 1. Every handle names its PreviewMeta entry (part, move, resize, layer).
for _, handle in ipairs(preview.handles) do
    assert(handle.metaId and Meta.HANDLES[handle.metaId], "a preview handle has no PreviewMeta id: " .. tostring(handle._label))
end
for _, target in ipairs({ targets.title, targets.timer, targets.buttons.settings, targets.buttons.session }) do
    assert(target:GetFrameLevel() > targets.header:GetFrameLevel(), "the header surface can intercept an element hit")
end
local function Part()
    local parent = mod.inspector.Part(shell)
    if shell.checklistItem then assert(shell.checklistItem.checklistParent == parent) end
    return shell.checklistItem and shell.checklistItem.key or parent.key
end

-- 2. Selection: a click in the sample selects its part in the inspector; empty canvas: the whole meter.
E.Select(preview, targets.rows[1].name)
assert(Part() == "name", "selecting the name did not inspect the Name part: " .. Part())
-- Each sample element inspects its own part (was suite_preview_quality_contract's accordion check).
for id, part in pairs({ value = "value", name = "name", barHit = "bars", timer = "headerTimer" }) do
    E.Select(preview, id == "timer" and targets.timer or targets.rows[1][id])
    assert(Part() == part, "meter " .. id .. " text opened the " .. Part() .. " part, not " .. part)
end
E.Select(preview, targets.body)
assert(Part() == "meter", "the shared tab links a window to the whole meter")
assert(Suite.Menu.FocusMeterWindow(1) and P.DamageMeterWindow.Selected() == 1, "wrong window from Edit Mode")
mw:RunTimers()
assert(Part() == "window", "the Edit Mode popup did not inspect the selected window")
E.Select(preview, targets.body)
assert(Part() == "window", "selecting the window did not inspect the Window part")
E.Select(preview, nil)
assert(Part() == "meter", "empty canvas did not inspect the whole meter")
-- A list click selects the part's element; a part sharing a handle stays the inspected part.
mod.nav.SelectPart("windowBg", { show = true })
assert(preview.viewport._selectedHandle == targets.body and Part() == "windowBg", "Background did not select the window element")
mod.nav.SelectPart("details", { show = true })
assert(preview.sample == "details" and preview.viewport._selectedHandle == targets.details and Part() == "details",
    "Details did not open the breakdown sample")
mod.nav.SelectPart("bars", { show = true })
assert(preview.sample == nil and Part() == "bars", "a row part did not close the breakdown sample")
-- Every way to the breakdown textures shows the breakdown: a search hit on either key, the part's full list.
for _, reach in ipairs({ function() return mod.nav.Reveal("breakdownTexture") end,
    function() return mod.nav.Reveal("breakdownOwnTexture") end,
    function() return mod.nav.SelectPart("details", { tab = "all" }) end }) do
    mod.nav.SelectPart("bars", { show = true })
    assert(reach() and preview.sample == "details" and preview.viewport._selectedHandle == targets.details
        and Part() == "details", "a way to Breakdown bar texture did not show the breakdown sample")
end
mod.nav.SelectPart("bars", { show = true })

-- 3. Move: drag and arrows write the handle's move keys (DamageMeterPreviewEditor, the shared kit).
local handle = targets.rows[1].name
E.Select(preview, handle)
local x, y = 100, 100
env.GetCursorPosition = function() return x, y end
preview.stage.GetEffectiveScale = function() return .5 end
c.nameOffsetX, c.nameOffsetY = 0, 0
handle:GetScript("OnMouseDown")(handle, "LeftButton")
x, y = 110, 95
handle:GetScript("OnMouseUp")(handle, "LeftButton")
assert(c.nameOffsetX == 20 and c.nameOffsetY == -10, "a scaled drag did not write the name offsets")
handle:GetScript("OnKeyDown")(handle, "RIGHT")
assert(c.nameOffsetX == 21, "an arrow did not nudge the selected element")
local deps = preview.viewport._msuf2PreviewSelectionDeps or preview.selection.deps
if deps and deps.WriteOffsets then
    assert(deps.WriteOffsets(preview.viewport, handle, 33, -8) and c.nameOffsetX == 33 and c.nameOffsetY == -8,
        "the selection bar's X / Y did not write the offsets")
end

do
    local snap = preview.snapper.Apply
    preview.snapper.Apply = function(_, dx, dy) return dx + 4, dy end
    handle:GetScript("OnMouseDown")(handle, "LeftButton")
    x = x + 10
    local before = c.nameOffsetX
    handle:GetScript("OnMouseUp")(handle, "LeftButton")
    assert(c.nameOffsetX == before + 24, "the snapped guide and committed offset disagree")
    preview.snapper.Apply = snap
end

-- 4. Exact size and layer fields under the selection bar: number fields, never sliders.
local function Walk(frame, visit, depth)
    depth = depth or 0
    if depth > 30 or not frame or not frame.GetChildren then return end
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit, depth + 1) end
end
mod.adapter.SetScope("w1")
mw:RunTimers()
E.Select(preview, targets.body)
local fields = preview.properties.fields
assert(fields.w1Width and fields.w1Height and not fields.w1Layer and preview.properties:IsShown(),
    "the window needs exact width/height and its separate layer shortcut")
assert(fields.w1Width.box:GetObjectType() == "EditBox", "the width field is not a number field")
MenuWorld.FireScript(fields.w1Width.box, "OnEditFocusGained")
fields.w1Width.box:SetText("410")
fields.w1Width.box:GetScript("OnEditFocusLost")(fields.w1Width.box)
assert(c.w1Width == 410, "the width field did not write w1Width: " .. tostring(c.w1Width))
Walk(ui.header, function(frame)
    assert(frame._msuf2ControlKind ~= "slider", "the preview column has a slider")
end)

-- 5. Resize grips (PreviewResize spec from PreviewMeta): one write per gesture, the right keys.
c.w1AnchorWindow, c.w1Width, c.w1Height, c.w1X, c.w1Y = 1, 400, 200, -100, 100
local spec = assert(Geometry.Spec(preview, targets.body), "the window has no resize spec")
assert(spec.mode == "wh" and spec.axes == "xy", "the window does not resize in width and height")
assert(spec.write(480, 260) and c.w1Width == 480 and c.w1Height == 260 and c.w1X == -20 and c.w1Y == 40,
    "the window resize did not keep its top-left (w1X += dW, w1Y -= dH)")
-- A side grip changes only its own size and offset, however the pointer drifts on the way.
do
    local pressed = env.IsMouseButtonDown
    env.IsMouseButtonDown = function() return true end
    local function Pull(point, width, height, left, top)
        c.w1Width, c.w1Height, c.w1X, c.w1Y = 300, 160, 0, 0
        E.Select(preview, targets.body)
        local grip
        for _, candidate in ipairs(preview.grips.grips) do if candidate.point == point then grip = candidate end end
        assert(grip and grip:IsShown(), "the window has no " .. point .. " grip")
        local scale = targets.body:GetEffectiveScale()
        x, y = 100, 100
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        x, y = 100 + 10 * scale, 100 - 5 * scale
        grip:GetScript("OnUpdate")(grip, .1)
        grip:GetScript("OnMouseUp")(grip, "LeftButton")
        assert(c.w1Width == width and c.w1Height == height and c.w1X == left and c.w1Y == top, ("the %s grip wrote %sx%s at %s,%s")
            :format(point, tostring(c.w1Width), tostring(c.w1Height), tostring(c.w1X), tostring(c.w1Y)))
    end
    Pull("RIGHT", 310, 160, 10, 0)
    Pull("BOTTOM", 300, 165, 0, -5)
    Pull("BOTTOMRIGHT", 310, 165, 10, -5)
    env.IsMouseButtonDown = pressed
    c.w1Width, c.w1Height, c.w1X, c.w1Y = 480, 260, -20, 40
end
spec = assert(Geometry.Spec(preview, targets.rows[1].barHit), "the bars have no resize spec")
assert(spec.axes == "y" and spec.write(nil, 24) and c.barHeight == 24, "the bar height grip did not write barHeight")
c.titleSize, c.headerFontSize = 0, 13
-- An inherited size (0 = use the header font size): its exact field says "Auto" and edits from 13.
E.Select(preview, targets.title)
preview.properties:PaintFields()
local title = preview.properties.fields.titleSize
assert(title and title.box:GetText() == P.Tr("Auto") and title.data.get() == 13,
    "the title's inherited size field does not say Auto: " .. tostring(title and title.box:GetText()))
spec = assert(Geometry.Spec(preview, targets.title), "the title has no resize spec")
assert(spec.mode == "uniform" and spec.live == "scale" and spec.read() == 13, "the title size does not read its inherited size")
assert(spec.write(19) and c.titleSize == 19, "the title grip did not write titleSize")
c.headerHeight, c.settingsSize = 20, 0
spec = assert(Geometry.Spec(preview, targets.buttons.settings), "a header button has no resize spec")
assert(select(1, spec.clamp(40)) == 20, "a header button grows past the header height")
-- An explicit button size above headerHeight is drawn as stored; the field and + stepper must read it uncapped.
do
    local prevHeight, prevIcon = c.headerHeight, c.headerIconSize
    c.headerHeight, c.headerIconSize, c.settingsSize = 22, 18, 0
    E.Select(preview, targets.buttons.settings)
    preview.properties:PaintFields()
    local btnField = assert(preview.properties.fields.settingsSize, "settingsSize field missing")
    assert(btnField.box:GetText() == P.Tr("Auto") and btnField.data.get() == 18,
        "inherited header button size did not read Auto from headerIconSize")
    MenuWorld.FireScript(btnField.box, "OnEditFocusGained")
    MenuWorld.FireScript(btnField.box, "OnEditFocusLost")
    assert(c.settingsSize == 0 and btnField.box:GetText() == P.Tr("Auto"), "blur detached the inherited size")
    MenuWorld.FireScript(btnField.box, "OnEditFocusGained")
    MenuWorld.FireScript(btnField.box, "OnTextChanged", true)
    MenuWorld.FireScript(btnField.box, "OnEditFocusLost")
    assert(c.settingsSize == 18, "typing the inherited value should store a fixed size")
    MenuWorld.FireScript(btnField.box, "OnEditFocusGained")
    btnField.box:SetText("40")
    MenuWorld.FireScript(btnField.box, "OnEditFocusLost")
    preview.properties:PaintFields()
    assert(c.settingsSize == 40 and btnField.box:GetText() == "40",
        "explicit header button size above headerHeight was capped in the field: " .. tostring(btnField.box:GetText()))
    MenuWorld.FireScript(btnField.plus, "OnClick", "LeftButton")
    preview.properties:PaintFields()
    assert(c.settingsSize == 41 and btnField.box:GetText() == "41",
        "stepping + on an explicit header button size shrank it to headerHeight + 1: " .. tostring(c.settingsSize))
    c.headerHeight, c.headerIconSize, c.settingsSize = 16, 30, 0
    preview.properties:PaintFields()
    assert(btnField.data.get() == 16, "inherited header button size lost its headerHeight cap")
    c.headerHeight, c.headerIconSize, c.settingsSize = prevHeight, prevIcon, 0
end
E.Select(preview, targets.rows[1].barHit)
assert(preview.grips and preview.grips.handle == targets.rows[1].barHit, "the grips did not follow the selection")
E.Select(preview, targets.details)
assert(preview.grips.spec == nil, "a select-only element got grips")

-- 6. Layer menu (PreviewLayerMenu) on the selected element writes its layer key.
local opened
local open = P.PreviewLayerMenu.Open
P.PreviewLayerMenu.Open = function(_, opts) opened = opts return true end
E.Select(preview, targets.rows[1].value)
Geometry.OpenLayer(preview, preview.previewToolbar.actions.layer)
assert(opened and opened.layer(opened.selected).key == "valueLayer", "the layer menu did not open on the value")
do
    local bars, value, window = c.barsLayer, c.valueLayer, "w" .. preview.selected() .. "Layer"
    local original = c[window]
    c.barsLayer, c.valueLayer, c[window] = 26, -1, 18
    local function CheckAuto(expected)
        local info = opened.layer(opened.selected)
        assert(info.auto and info.value == expected, "the preview stepped Auto from the wrong parent")
        local row
        P.LayerProvider.Rows({ Layer = function(_, entry) if entry.id == "suite.damageMeter.valueLayer" then row = entry end end })
        assert(row and row.automatic and row.value == expected and row.edit.allowAuto, "the overview lost the Auto parent")
    end
    CheckAuto(26)
    c.barsLayer = -1
    CheckAuto(18)
    c.barsLayer, c.valueLayer = 0, 0
    CheckAuto(18)
    c.barsLayer, c.valueLayer, c[window] = bars, value, original
end
opened.write(opened.selected, 7)
assert(c.valueLayer == 7, "the layer menu did not write valueLayer")
P.PreviewLayerMenu.Open = open

-- 7. Select in preview / search on a geometry key: the element and its exact field.
mod.adapter.SelectInPreview("name", "leftSize", shell)
assert(preview.viewport._selectedHandle == targets.rows[1].name and preview.focusFrame == fields.leftSize.box,
    "leftSize did not select the name and light its size field")
mod.adapter.SelectInPreview("window", "w1Y", shell)
assert(preview.screenMode and preview.viewport._selectedHandle == preview.screen.window
    and preview.focusFrame == preview.selection.axisY, "w1Y did not select the window in the Screen view")
preview.showScreen(false)
mod.adapter.SelectInPreview("bars", "barsOffsetX", shell)
assert(preview.viewport._selectedHandle == targets.rows[1].barHit and preview.focusFrame == preview.selection.axisX,
    "barsOffsetX did not light the bars' X field")

do
    local edit = preview.selection.editX
    local oldFocus, oldMark = edit.SetFocus, edit.HighlightText
    local focused, marked
    function edit:SetFocus() focused = self end
    function edit:HighlightText() marked = self end
    mod.adapter.SelectInPreview("bars", "barsOffsetX", shell)
    edit.SetFocus, edit.HighlightText = oldFocus, oldMark
    assert(focused == edit and marked == edit, "the bar X input did not accept typing from the shortcut")
end

-- Kept from the accordion-era contract: hit areas follow what is drawn; header buttons own their
-- offsets; the button group writes the shared offsets; an anchored window moves in Edit Mode.
assert(P.Set("damageMeter", "headerVisible", false))
ui.refreshPreview()
assert(not targets.header:IsShown() and not targets.title:IsShown() and not targets.timer:IsShown(),
    "a hidden header kept preview hit areas")
assert(P.Set("damageMeter", "headerVisible", true))
ui.refreshPreview()
assert(targets.header:IsShown() and targets.title:IsShown(), "a restored header lost its hit areas")
assert(P.SetMany("damageMeter", { combatTime = true, timer = true, timerAnchor = 3 }))
ui.refreshPreview()
local floating = assert(targets.floatingTimer, "the floating timer has no handle")
assert(floating:IsShown() and floating.metaId == "floatingTimer", "the docked timer lost its handle")
assert(P.Set("damageMeter", "timer", false))
ui.refreshPreview()
assert(not floating:IsShown(), "a disabled timer left a hit area")
for _, kind in ipairs({ "settings", "reset", "session", "type" }) do
    local target = targets.buttons[kind]
    local sibling = kind == "reset" and "session" or "reset"
    local beforeSibling, beforeTitle, beforeX = c[sibling .. "OffsetX"], c.titleOffsetX, c[kind .. "OffsetX"]
    E.Select(preview, target)
    x, y = 100, 100
    target:GetScript("OnMouseDown")(target, "LeftButton")
    x = x + 7
    target:GetScript("OnMouseUp")(target, "LeftButton")
    assert(c[kind .. "OffsetX"] == beforeX + 14, "a header button drag did not write its own offset: " .. kind)
    assert(c[sibling .. "OffsetX"] == beforeSibling and c.titleOffsetX == beforeTitle, "a header button drag moved a sibling")
end
do
    local group, before = preview.buttonGroup, { c.buttonsOffsetX, c.buttonsOffsetY }
    assert(group and group.metaId == "buttonGroup" and group:IsVisible(), "the button group is not a handle on the sample")
    E.Select(preview, group)
    x, y = 100, 100
    group:GetScript("OnMouseDown")(group, "LeftButton")
    x, y = 90, 105
    group:GetScript("OnMouseUp")(group, "LeftButton")
    assert(c.buttonsOffsetX == before[1] - 20 and c.buttonsOffsetY == before[2] + 10, "the button group did not write its offsets")
end
-- + Add window opens the new window's tab; Remove window asks, then removes the selected window
-- (never Window 1) and opens the window before it. Moving is MSUF's own Edit Mode button.
do
    local count, prepare, confirm = c.windowCount, P.S.DamageMeterPrepareCloseWindow, P.Confirm
    local function Button(text)
        local found
        Walk(shell.head, function(frame)
            local label = frame.GetObjectType and frame:GetObjectType() == "Button" and P.HM.GetControlLabel(frame)
            if label and label:GetText() == text then found = frame end
        end)
        return found
    end
    assert(not Button(P.Tr("Move in Edit Mode")), "the top bar still has its own Move in Edit Mode")
    local add, remove = assert(Button("+ " .. P.Tr("Add window"))), assert(Button(P.Tr("Remove window")))
    local target, accept
    P.S.DamageMeterPrepareCloseWindow = function(index)
        target = index
        return function() return P.SetMany("damageMeter", { windowCount = c.windowCount - 1 }) end
    end
    P.Confirm = function(_, _, callback) accept = callback end
    assert(P.SetMany("damageMeter", { windowCount = 1 }))
    mod.adapter.SetScope("w1")
    mw:RunTimers()
    assert(not remove:IsEnabled(), "Window 1 can be removed")
    add:GetScript("OnClick")(add, "LeftButton")
    mw:RunTimers()
    assert(c.windowCount == 2 and P.EditorRegistry.Scope(mod) == "w2", "+ Add window did not open the new window's tab")
    assert(remove:IsEnabled(), "Remove window is off on Window 2")
    remove:GetScript("OnClick")(remove, "LeftButton")
    assert(target == 2 and accept and c.windowCount == 2, "Remove window did not wait for confirmation of Window 2")
    accept()
    mw:RunTimers()
    assert(c.windowCount == 1 and P.EditorRegistry.Scope(mod) == "w1", "Remove window did not remove Window 2")
    mod.adapter.SetScope("all")
    mw:RunTimers()
    assert(not remove:IsEnabled(), "Remove window is on without a window tab")
    -- Search can reduce and restore the count without pressing the destructive Remove button.
    assert(mod.nav.Reveal("windowCount") and Part() == "meter")
    assert(mod.allSettings.Reveal(shell, "windowCount", { quiet = true }), "window count control missing")
    mod.adapter.SetScope("w1")
    local reveal, reached = mod.allSettings.Reveal
    mod.allSettings.Reveal = function(ui, key, ...)
        reached = key
        return reveal(ui, key, ...)
    end
    assert(mod.nav.Reveal("w2Width"), "a saved link to a hidden window needs a way back")
    mod.allSettings.Reveal = reveal
    assert(reached == "windowCount", "a hidden window must reveal the count control")
    mw:RunTimers()
    assert(P.EditorRegistry.Scope(mod) == "all" and Part() == "meter" and c.windowCount == 1,
        "a hidden window must lead to the count without opening it or selecting a different window")
    assert(P.SetMany("damageMeter", { windowCount = 3 }))
    mod.adapter.SetScope("w3")
    mw:RunTimers()
    assert(remove:IsEnabled(), "Remove window is off on Window 3")
    c.windowCount, target, accept = 2, nil, nil
    remove:GetScript("OnClick")(remove, "LeftButton")
    assert(not target and not accept, "a stale tab tried to remove a different window")
    P.S.DamageMeterPrepareCloseWindow, P.Confirm = prepare, confirm
    assert(P.SetMany("damageMeter", { windowCount = count }))
    mod.adapter.SetScope("w1")
end

-- 8. Motion: armed only while the preview shows, out of combat, and a timer is drawn.
c.combatTime, c.headerTimer, c.headerVisible = true, true, true
P.Refresh()
ui.refreshPreview()
mw:RunTimers()
assert(preview.motion and preview.motion.armed, "the timers do not tick while the preview shows")
-- The bars grow with no timer drawn; the Screen view draws no sample, so nothing ticks there.
c.combatTime = false
ui.refreshPreview()
mw:RunTimers()
assert(preview.motion.armed, "the sample bars do not grow while the rows show")
do
    local ticks, tick = {}, P.S.DamageMeterTickMenuPreview
    P.S.DamageMeterTickMenuPreview = function(win, seconds, elapsed) ticks[#ticks + 1] = { win, seconds, elapsed } end
    preview.motion.movers.sample(.5)
    P.S.DamageMeterTickMenuPreview = tick
    local last = ticks[1]
    assert(last and last[1] == preview.win and last[3] and last[3] > 0 and last[2] == 95 + last[3],
        "the motion driver does not advance the sample fight")
end
preview.showScreen(true)
assert(not preview.motion.armed, "the motion driver runs in the Screen view")
preview.showScreen(false)
assert(preview.motion.armed, "the motion driver did not resume with the sample")
c.combatTime = true
ui.refreshPreview()
mw:RunTimers()
ui.header:Hide()
preview.motion:Refresh()
assert(not preview.motion.armed, "the motion driver runs while the preview is hidden")
ui.header:Show()

-- 8a. The meter windows on the screen follow the shown tab (Preview.lua S.DamageMeterPreview):
-- All windows puts every window on the sample, a window tab its own window; the Screen view
-- keeps them moving; the driver's stop (the preview hides, combat starts) ends it.
do
    local calls, show, frame = {}, P.S.DamageMeterPreview, preview.motion.frame
    P.S.DamageMeterPreview = function(which)
        calls[#calls + 1] = which
        return true
    end
    -- WoW Forever: the page never touches the windows on the screen.
    local forever = flavor == "Forever"
    local function Screen(which, message)
        if forever then
            assert(#calls == 0 and not preview.screenSample, "the Forever page put the meter windows on the sample")
        else
            assert(calls[#calls] == which and (preview.screenSample or false) == which, message)
        end
    end
    mod.adapter.SetScope("all")
    if P.DamageMeterLooks.Active() then P.DamageMeterLooks.Leave() end
    mw:RunTimers()
    Screen(true, "All windows did not put every window on the sample")
    mod.adapter.SetScope("w1")
    mw:RunTimers()
    Screen(1, "Window 1 did not put its own window on the sample")
    preview.showScreen(true)
    assert(preview.motion.armed == not forever, "the Screen view moves only while the windows on the screen show the sample")
    preview.showScreen(false)
    frame:GetScript("OnHide")(frame)
    Screen(false, "hiding the preview left the windows on the sample")
    ui.refreshPreview()
    mw:RunTimers()
    Screen(1, "showing the preview again did not resume the sample")
    frame:GetScript("OnEvent")(frame, "PLAYER_REGEN_DISABLED")
    Screen(false, "combat did not end the sample on the screen")
    P.S.DamageMeterPreview = show
end

-- 8b. Samples, Shift + corner scale, value columns, every click selects, the layer popup.
do
    -- Hover a bar: the tooltip is drawn and selectable; its corners set the tooltip scale.
    c.hoverTooltip = true
    local toolbar = preview.previewToolbar
    assert(toolbar:ChooseSample("hover") and preview.sample == "hover", "the Sample menu did not pick Hover a bar")
    local tip = assert(targets.tooltip, "the hover tooltip has no handle")
    assert(tip:IsVisible() and tip.metaId == "tooltip", "the hover tooltip handle is not shown")
    E.Select(preview, tip)
    assert(Part() == "tooltip", "selecting the hover tooltip did not inspect Hover tooltip: " .. Part())
    local spec = assert(Geometry.Spec(preview, tip), "the hover tooltip has no resize spec")
    assert(spec.mode == "uniform" and spec.write(120) and c.tooltipScale == 120, "the tooltip grip did not write tooltipScale")
    assert(toolbar:ChooseSample("hover") and preview.sample == nil and not tip:IsVisible(), "Hover a bar did not turn off")
    -- E18: a part whose element is not on show names itself in the host's selection bar (SB.NamePart); the
    -- handle that takes the selection drops the name.
    local SB, bar = M.PreviewSelectionBar, preview.viewport._msuf2SelectionBar
    mod.nav.SelectPart("tooltip", { show = false })
    assert(preview.viewport._selectedHandle == nil and (not SB.NamePart or bar.partName == mod.registry.Label("tooltip")),
        "the selection bar does not name the hidden Hover tooltip part")
    mod.adapter.SetScope("w1") -- the list pick opened the tooltip's own tab; the checks below run on Window 1
    mod.adapter.SelectInPreview("tooltip", "tooltipScale", shell)
    assert(preview.sample == "hover" and preview.viewport._selectedHandle == tip and bar.partName == nil,
        "tooltipScale did not select the hover tooltip, or kept the part's name")
    -- In a raid with Rows in raids: the rows decide the window's height, so its grips size the width.
    c.w1RaidRows = 10
    toolbar:ChooseSample("raid")
    assert(preview.sample == "raid", "the Sample menu did not pick In a raid")
    assert(Geometry.Spec(preview, targets.body).axes == "x", "the raid window still resizes its height")
    E.Select(preview, targets.body)
    assert(not preview.properties.fields.w1Height.frame:IsShown(), "the raid window shows a height field")
    toolbar:ChooseSample("raid")
    -- The player in a raid: the same in every sample.
    for _, raid in ipairs({ true, false }) do
        inRaid = raid
        ui.refreshPreview()
        E.Select(preview, targets.body)
        assert(preview.sample == nil and Geometry.Spec(preview, targets.body).axes == (raid and "x" or "xy")
            and preview.properties.fields.w1Height.frame:IsShown() == not raid, "the normal sample ignores the player's raid")
    end
    c.w1RaidRows = 0
    -- Shift + a corner grip: the window's scale (no number field in the inspector any more).
    local shift = env.IsShiftKeyDown
    env.IsShiftKeyDown = function() return true end
    spec = Geometry.Spec(preview, targets.body)
    assert(spec.mode == "uniform" and spec.live == "scale" and spec.read() == c.w1Scale, "Shift did not turn the grips into the scale")
    assert(spec.write(120) and c.w1Scale == 120, "the scale grip did not write w1Scale")
    env.IsShiftKeyDown = shift
    assert(Geometry.Spec(preview, targets.body).mode == "wh", "the window grips stayed on scale without Shift")
    assert(mod.registry.PreviewEdited(mod.registry.Setting("w1Scale")), "the window scale is still an inspector field")
    -- Value columns: each column's left separator is an edge grip for its width.
    local row = preview.win.rows[1]
    row.rateText, row.percentText, row.columns = row.valueHost:CreateFontString(), row.valueHost:CreateFontString(), true
    ui.refreshPreview()
    local hits = targets.rows[1]
    assert(hits.rateColumn and hits.percentColumn and hits.rateColumn:IsVisible(), "the value columns have no handles")
    E.Select(preview, hits.rateColumn)
    assert(Part() == "value", "a value column did not inspect Values")
    spec = assert(Geometry.Spec(preview, hits.rateColumn), "a value column has no resize spec")
    assert(spec.axes == "x" and spec.write(60) and c.rateColumnWidth == 60, "the column grip did not write rateColumnWidth")
    spec = Geometry.Spec(preview, hits.value)
    assert(spec.edges and spec.edges.write(70) and c.totalColumnWidth == 70, "the total column's edge grip did not write its width")
    row.columns = false
    ui.refreshPreview()
    assert(not hits.rateColumn:IsShown(), "a column handle stayed without columns")
    -- Every click selects its element's part, the Fight button and the Current / Overall toggle
    -- too (they still do what they do in the window: the fight menu, the other fight).
    local fight, toggle, opened = P.S.DamageMeterOpenPreviewFight, P.S.DamageMeterTogglePreviewSession, {}
    P.S.DamageMeterOpenPreviewFight = function() opened.session = true end
    P.S.DamageMeterTogglePreviewSession = function() opened.sessionToggle = true end
    for kind, part in pairs({ session = "buttons", sessionToggle = "buttons" }) do
        E.Select(preview, nil)
        local button = targets.buttons[kind]
        x, y = 100, 100
        button:GetScript("OnMouseDown")(button, "LeftButton")
        button:GetScript("OnMouseUp")(button, "LeftButton")
        button:GetScript("OnClick")(button, "LeftButton")
        assert(preview.viewport._selectedHandle == button and Part() == part and opened[kind],
            "a click on the " .. kind .. " button did not select it")
    end
    P.S.DamageMeterOpenPreviewFight, P.S.DamageMeterTogglePreviewSession = fight, toggle
    -- The layer icon and the inspector's Layer chip (adapter.OpenLayer) open the layer popup.
    local open, menu = P.PreviewLayerMenu.Open, nil
    P.PreviewLayerMenu.Open = function(anchor, opts) menu = { anchor = anchor, opts = opts } return true end
    E.Select(preview, targets.rows[1].name)
    assert(mod.adapter.OpenLayer(shell, nil) and menu and menu.opts.layer(menu.opts.selected).key == "nameLayer",
        "adapter.OpenLayer did not open the layer popup")
    menu = nil
    local layer = toolbar.actions.layer
    toolbar:Refresh()
    assert(toolbar:Reason(layer) == nil, "the layer icon is disabled on an element with a layer")
    local hostOverview, invoked = M.ShowLayerOverview
    M.ShowLayerOverview = function(anchor, focus) invoked = { anchor = anchor, focus = focus.resolve() } end
    layer:GetScript("OnClick")(layer)
    M.ShowLayerOverview = hostOverview
    assert(invoked and invoked.anchor == layer and invoked.focus, "the toolbar did not focus the native layer overview")
    -- Nothing selected: the icon is disabled and says why; the Screen view hides the Sample menu.
    E.Select(preview, nil)
    toolbar:Refresh()
    assert(toolbar:Reason(layer) == "Select an element in the preview first.", "the layer icon gives no reason when disabled")
    menu = nil
    layer:GetScript("OnClick")(layer)
    assert(not menu, "a disabled layer icon opened the layer popup")
    assert(toolbar:ChooseView("screen") and preview.screenMode and not toolbar.sample:IsShown(),
        "the Screen view kept the Sample menu")
    assert(toolbar:ChooseView("window") and not preview.screenMode and toolbar.sample:IsShown(), "the Window view lost the Sample menu")
    P.PreviewLayerMenu.Open = open
end

-- 9. Combat refuses writes and releases the keyboard; no polling while idle.
local owner = preview.viewport
handle = targets.rows[1].name
E.Select(preview, handle)
owner:GetScript("OnEvent")(owner, "PLAYER_REGEN_DISABLED")
local before = c.nameOffsetX
handle:GetScript("OnKeyDown")(handle, "RIGHT")
assert(c.nameOffsetX == before, "a nudge in combat changed the settings")
owner:GetScript("OnEvent")(owner, "PLAYER_REGEN_ENABLED")
owner:GetScript("OnHide")(owner)
assert(not preview.kit.drag, "a hidden preview kept a drag")
for _, target in ipairs(preview.handles) do assert(not target:GetScript("OnUpdate"), "the preview polls while idle") end
-- 10. The selection bar (kept from the accordion-era basics view contract) under the preview: its buttons are as wide as their captions (German ones too), and the
-- bar keeps its parts inside its width and apart from each other at every width.
do
    local bar = assert(preview.selection, "the preview has no selection bar")
    local methods, Interaction = world.widgets.Methods, P.PreviewInteraction
    E.Select(preview, targets.rows[1].name)
    local function Fraction(name, low, high) return name:find(low, 1, true) and 0 or name:find(high, 1, true) and 1 or .5 end
    local function Left(region)
        if region == bar then return 0 end
        local point, relative, anchor, dx = region:GetPoint(1)
        return Left(relative) + Fraction(anchor, "LEFT", "RIGHT") * relative:GetWidth() + (dx or 0)
            - Fraction(point, "LEFT", "RIGHT") * region:GetWidth()
    end
    local function Top(region)
        if region == bar then return 0 end
        local point, relative, anchor, _, dy = region:GetPoint(1)
        return Top(relative) - (dy or 0) + Fraction(anchor, "TOP", "BOTTOM") * relative:GetHeight()
            - Fraction(point, "TOP", "BOTTOM") * region:GetHeight()
    end
    local function Apart(a, b)
        return Left(a) + a:GetWidth() <= Left(b) or Left(b) + b:GetWidth() <= Left(a)
            or Top(a) + a:GetHeight() <= Top(b) or Top(b) + b:GetHeight() <= Top(a)
    end
    -- Owner rule 2: the bar has no Open settings (DropOpenSettings); a click selects the part.
    assert(not bar.openButton or not bar.openButton:IsShown(), "the selection bar shows Open settings")
    local parts = { bar.axisX, bar.axisY, bar.resetButton }
    local function Check(width, captions)
        bar.layoutWidth = nil
        Interaction.LayoutSelectionBar(bar, width)
        for _, button in ipairs({ bar.resetButton }) do
            local label = P.HM.GetControlLabel(button)
            assert(button:GetWidth() >= (label.GetUnboundedStringWidth or label.GetStringWidth)(label) + 10,
                captions .. " caption " .. label:GetText() .. " does not fit its button at " .. width)
        end
        for index, part in ipairs(parts) do
            assert(Left(part) >= 0 and Left(part) + part:GetWidth() <= width, captions .. " bar part " .. index .. " leaves the bar at " .. width)
            assert(Top(part) >= 0 and Top(part) + part:GetHeight() <= bar:GetHeight(), captions .. " bar part " .. index .. " leaves the bar's height at " .. width)
            for other = index + 1, #parts do
                assert(Apart(part, parts[other]), captions .. " bar parts " .. index .. " and " .. other .. " overlap at " .. width)
            end
        end
    end
    local widths = { 200, 259, 260, 300, 420, 599, 600, 640, 700, 760, 900 }
    for _, width in ipairs(widths) do Check(width, "English") end
    local German = { Reset = "Zurücksetzen" }
    local texts = {}
    for _, button in ipairs({ bar.resetButton }) do
        local label = P.HM.GetControlLabel(button)
        texts[label] = label:GetText()
        label:SetText(German[label:GetText()] or label:GetText())
    end
    local unbounded = methods.GetUnboundedStringWidth
    methods.GetUnboundedStringWidth = function(label) return label.GetStringWidth(label) * 1.2 end
    for _, width in ipairs(widths) do Check(width, "German") end
    methods.GetUnboundedStringWidth = unbounded
    for label, text in pairs(texts) do label:SetText(text) end
    bar.layoutWidth = nil
    Interaction.LayoutSelectionBar(bar, preview.availableWidth)
end
-- Two-way selection (owner, 2026-12-01; bug: a click in the preview opened no part): a click on any
-- sample element opens its part in the inspector and the parts list; a list click selects the
-- part's element in the sample (the shared check, tools/tests/editor_shell_hooks.lua).
do
    local Hooks = dofile(root .. "/tools/tests/editor_shell_hooks.lua")
    local failures, panel = {}, shell.elementPanel
    local function Check(ok, message)
        if not ok then failures[#failures + 1] = message end
        return ok
    end
    local function RowOf(key)
        for _, row in ipairs(panel.rows) do if row.def.key == key then return row end end
    end
    local count = P.Get("damageMeter", "windowCount")
    assert(P.SetMany("damageMeter", { windowCount = 5 }))
    mw:RunTimers(200)
    local registry = mod.registry
    local global = registry.Part(mod.spec.global or "") or registry.Parts()[1]
    local picked, shown = Hooks.SyncCheck({ mod = mod, ui = shell, Nav = mod.nav, Registry = registry, P = P, mw = mw,
        Check = Check, scopes = registry.Scopes(), global = global, RowOf = RowOf,
        SetScope = function(scope)
            if P.EditorRegistry.Scope(mod) ~= scope then mod.adapter.SetScope(scope) end
            mw:RunTimers(200)
        end,
        Click = function(button) button:GetScript("OnClick")(button, "LeftButton") end }, Hooks.SYNC.damageMeter)
    assert(P.SetMany("damageMeter", { windowCount = count }))
    assert(#failures == 0, table.concat(failures, "\n"))
    assert(picked and picked > 0 and shown > 0, "the two-way selection checked nothing")
end
-- Walk the actual local controls, including the inherited row and the value-color shortcuts.
do
    local id = "damageMeter"
    local function Local(key)
        assert(mod.nav.Reveal(key))
        mw:RunTimers()
        local panel = assert(mod.allSettings.Current(shell))
        local row = assert(panel.rowByKey[key], "missing meter inspector row " .. key)
        assert(row.frame:IsVisible(), key .. " is hidden")
        return row.widgets
    end
    assert(P.SetMany(id, { enabled = true, outline = 2, rendering = 1, valuesFontCustom = false, valuesOutline = 6,
        valuesRendering = 3, rightClassColor = true, valueHeat = false }))
    -- The preceding navigation walk ended on window 5. Let the saved window count
    -- settle the active tab before following a new link into the inspector.
    mw:RunTimers(200)
    local controls = Local("valuesOutline")
    local outline, shadow = controls[1], controls[2]
    assert(outline:IsEnabled() and outline:GetValue() == 2, "dormant outline displayed")
    assert(shadow:IsEnabled() and shadow._msuf2SwitchKnob and not shadow:GetChecked(), "no switch in the meter inspector")
    MenuWorld.FireScript(shadow, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(P.Get(id, "valuesFontCustom") and P.Get(id, "valuesOutline") == 5 and P.Get(id, "valuesRendering") == 1)
    assert(P.Get(id, "outline") == 2 and Local("valuesShadowDistance")[1]:IsEnabled(), "shared meter was changed")
    local color = Local("rightClassColor")[1]
    assert(color.buttons and #color.buttons == 3 and color:GetValue() == "class", "color modes missing in local inspector")
    MenuWorld.FireScript(color.buttons[3], "OnClick", "LeftButton")
    mw:RunTimers()
    assert(P.Get(id, "valueHeat") and not P.Get(id, "rightClassColor"), "local color modes diverged from Global Font")
    local saved, finish = M.Widgets.OpenContextColors
    M.Widgets.OpenContextColors = function(anchor, _, targets, done)
        assert(anchor == color and #targets == 1)
        finish = done
    end
    local depth, rgb = #M.historyUndo, P.Get(id, "rightColor")
    MenuWorld.FireScript(color.buttons[1], "OnClick", "LeftButton")
    finish(true)
    assert(color:GetValue() == "heat" and P.Get(id, "valueHeat") and #M.historyUndo == depth, "picker cancel selected a fixed color")
    MenuWorld.FireScript(color.buttons[1], "OnClick", "LeftButton")
    M.Widgets.OpenContextColors = saved
    finish(false)
    mw:RunTimers()
    assert(color:GetValue() == "fixed" and not P.Get(id, "valueHeat") and not P.Get(id, "rightClassColor")
        and P.Get(id, "rightColor") == rgb and #M.historyUndo == depth + 1, "confirming the original swatch did not select it")
end
for _, message in ipairs(world.reported or {}) do
    assert(not message:find("DamageMeter%a*%.lua:"), "the meter page raised an error: " .. message)
end
print("damage meter preview geometry: handles, selection, move, fields, grips, layer, focus, motion (" .. flavor .. ")")
