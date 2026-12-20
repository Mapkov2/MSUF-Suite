-- Contract of the shared preview toolbar (MSUF_Suite_Options/Menu/PreviewToolbar.lua) on MSUF 7.0's
-- real Menu2 widgets: the row's order (views | Sample | actions on the right) and spacing at a wide
-- width, the view switch collapsing into its menu button before the row wraps, the wrap at a narrow
-- width (every control inside the row, the height follows the rows), a view the page does not offer,
-- the Sample menu (one sample at a time, the check on the shown one, tooltips, a disabled entry with
-- its reason), disabled controls with their reason, the combat lock (also on PLAYER_REGEN_DISABLED
-- before InCombatLockdown is true) and a toolbar that works in combat, the keyboard order (Tab,
-- Shift+Tab, arrows, Enter) and a row with nothing to show.
-- usage: lua suite_preview_toolbar_contract.lua <root> [flavor] [host]
local root = assert(arg[1]):gsub("\\", "/")
local host = arg[3] or root .. "/../MidnightSimpleUnitFrames-7.0"
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { locale = "enUS" })
local env, world = mw.env, mw.world
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
local combat, shift = false, false
env.InCombatLockdown = function() return combat end
env.UnitAffectingCombat = function() return combat end
env.IsShiftKeyDown = function() return shift end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown = function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end, IsAddOnLoaded = function() return true, true end,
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
assert(env.MSUFSuite.Database.Initialize(nil))
local P = {}
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
local Toolbar = assert(P.PreviewToolbar, "Menu/PreviewToolbar.lua is not loaded")
local ROW, ROW_GAP = Toolbar.ROW, Toolbar.ROW_GAP

------------------------------------------------------------------ fixtures
-- The context menus the toolbar opens, per owner: entries with their check, action, state and tooltip.
local menus = {}
local function Menu()
    local menu = { entries = {} }
    local function Add(kind)
        return function(self, text, isSelected, action)
            local entry = { kind = kind, text = text, checked = isSelected, action = action, enabled = true }
            function entry:SetEnabled(enabled) self.enabled = enabled ~= false end
            function entry:SetTooltip(fill) self.tooltip = fill end
            self.entries[#self.entries + 1] = entry
            return entry
        end
    end
    menu.CreateCheckbox, menu.CreateRadio, menu.CreateButton = Add("checkbox"), Add("radio"), Add("button")
    function menu:CreateTitle(text) self.title = text end
    return menu
end
P.AnchoredContextMenu = function(owner, generator)
    local menu = Menu()
    generator(owner, menu)
    menus[owner] = menu
end
local function Entry(owner, text)
    for _, entry in ipairs(assert(menus[owner], "no menu was opened").entries) do
        if entry.text == text then return entry end
    end
    error("the menu has no entry " .. text)
end

local parent = env.CreateFrame("Frame", nil, env.UIParent)
parent:SetSize(900, 300)
local state = { view = "window", heights = {}, runs = 0, layerOk = true, raidOk = false }
local REASON = "Select an element in the preview first."
local spec = {
    views = { { id = "window", label = "Window" }, { id = "screen", label = "Screen" },
        { id = "chat", label = "Chat window", tip = "Shows the chat window." } },
    view = function() return state.view end,
    setView = function(id) state.view = id end,
    viewShown = function(id) return state.hidden ~= id end,
    sample = { tip = "Choose what the sample shows.",
        items = { { id = "details", label = "Breakdown open", tip = "Shows the breakdown." },
            { id = "hover", label = "Hover a bar" },
            { id = "raid", label = "In a raid", enabled = function() return state.raidOk end, reason = "Not in this view." } },
        get = function() return state.sample end, set = function(id) state.sample = id end },
    actions = { { id = "layer", icon = "layer", tip = "Front-to-back order of the selected element.",
        run = function() state.runs = state.runs + 1 end,
        state = function()
            if state.layerOk then return true end
            return false, REASON
        end } },
    onHeight = function(height) state.heights[#state.heights + 1] = height end,
}
do
    local create, highlight = P.T.Button, parent:CreateTexture()
    P.T.Button = function(...)
        local button = create(...)
        function button:GetHighlightTexture() return highlight end
        function button:SetHighlightTexture(value) assert(value, "quiet view cleared the highlight texture") end
        return button
    end
    Toolbar.New(parent, { views = { spec.views[1] }, quietViews = true, view = spec.view, setView = spec.setView })
    P.T.Button = create
    assert(highlight:GetAlpha() == 0, "quiet view still highlights on hover")
end
local bar = Toolbar.New(parent, spec)
bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
local layer = assert(bar.actions.layer, "the layer action was not built")

-- A control's box in the row (x, y from the row's top-left; y grows down).
local function Box(control)
    local point, relative, _, x, y = control:GetPoint(1)
    assert(point == "TOPLEFT" and relative == bar, "a toolbar control is not placed in the row")
    return x, -y, x + control:GetWidth(), -y + control:GetHeight()
end
local function Shown()
    local list = {}
    for _, control in ipairs({ bar.views.window, bar.views.screen, bar.views.chat, bar.viewMenu, bar.sample, layer }) do
        if control:IsShown() then list[#list + 1] = control end
    end
    return list
end
local function CheckRow(width, label)
    local shown = Shown()
    for index, control in ipairs(shown) do
        local left, top, right, bottom = Box(control)
        assert(left >= 0 and right <= width + .01 and top >= 0 and bottom <= bar.rowHeight + .01,
            label .. ": a control leaves the row")
        for other = index + 1, #shown do
            local l, t, r, b = Box(shown[other])
            assert(r <= left or right <= l or b <= top or bottom <= t, label .. ": two controls overlap")
        end
    end
    local rows = math.floor((bar.rowHeight + ROW_GAP) / (ROW + ROW_GAP) + .5)
    assert(bar.rowHeight == rows * ROW + (rows - 1) * ROW_GAP, label .. ": the row height does not follow its rows")
    return rows
end

------------------------------------------------------------------ 1. wide: one row, in order
bar:Refresh()
assert(bar:Layout(600) == ROW and bar:IsShown(), "a wide toolbar is not one row")
assert(state.heights[#state.heights] == ROW, "onHeight did not report the row's height")
CheckRow(600, "wide")
assert(not bar.viewMenu:IsShown() and bar.views.window:IsShown() and bar.views.chat:IsShown(),
    "a wide toolbar collapsed its view switch")
local _, _, chatRight = Box(bar.views.chat)
local sampleLeft, _, sampleRight = Box(bar.sample)
local layerLeft, _, layerRight = Box(layer)
assert(select(3, Box(bar.views.window)) < Box(bar.views.screen) and select(3, Box(bar.views.screen)) < Box(bar.views.chat),
    "the views are not in their order")
assert(sampleLeft >= chatRight + 8 and layerLeft > sampleRight, "the Sample menu does not follow the views")
assert(math.abs(layerRight - 600) < .01, "the actions are not on the right")
assert(bar.views.window.toolbarLit and not bar.views.screen.toolbarLit, "the shown view is not lit")

------------------------------------------------------------------ 2. narrower: the views collapse first
local segment = select(3, Box(bar.views.chat)) - Box(bar.views.window)
local collapseWidth = math.floor(segment + (sampleRight - sampleLeft) + (layerRight - layerLeft) + 10)
assert(bar:Layout(collapseWidth) == ROW, "the toolbar wrapped before its views collapsed")
CheckRow(collapseWidth, "collapsed")
assert(bar.collapsed and bar.viewMenu:IsShown() and not bar.views.window:IsShown() and not bar.views.chat:IsShown(),
    "a narrow toolbar kept the segmented views")
assert(bar.viewMenu.caption == "Window" and bar.sample:IsShown(), "the view menu does not name the shown view")
assert(bar:OpenViews(), "the view menu did not open")
assert(#menus[bar.viewMenu].entries == 3 and Entry(bar.viewMenu, "Window").checked(), "the view menu lacks the views")
Entry(bar.viewMenu, "Screen").action()
assert(state.view == "screen" and bar.viewMenu.caption == "Screen", "a view from the menu was not shown")
spec.setView("window")
bar:Refresh()

------------------------------------------------------------------ 3. narrow: the row wraps
local before = #state.heights
assert(bar:Layout(90) > ROW, "a narrow toolbar did not wrap")
assert(CheckRow(90, "narrow") >= 2 and bar.sample:IsShown() and layer:IsShown(), "the wrapped row lost a control")
assert(#state.heights > before and state.heights[#state.heights] == bar.rowHeight, "onHeight missed the wrap")
assert(bar:Layout(600) == ROW and not bar.collapsed, "the toolbar did not return to one row")

------------------------------------------------------------------ 4. a view the page does not offer
state.hidden = "chat"
bar:Refresh()
assert(not bar.views.chat:IsShown() and bar.views.screen:IsShown(), "a view the page does not offer still shows")
CheckRow(600, "two views")
local single = Toolbar.New(parent, { views = { spec.views[1] }, view = spec.view, setView = spec.setView })
single:Refresh()
assert(single:Layout(400) == 0 and not single:IsShown(), "a toolbar with one view and nothing else shows")
state.hidden = nil
bar:Refresh()

------------------------------------------------------------------ 5. the Sample menu: one at a time
assert(bar:OpenSample() and menus[bar.sample].title == "Sample", "the Sample menu did not open")
local details, hover = Entry(bar.sample, "Breakdown open"), Entry(bar.sample, "Hover a bar")
assert(details.kind == "checkbox" and not details.checked() and not hover.checked(), "a sample shows by default")
details.action()
assert(state.sample == "details" and details.checked() and not hover.checked(), "a sample was not chosen alone")
assert(bar.sample.toolbarLit, "the Sample button is not lit while a sample shows")
hover.action()
assert(state.sample == "hover" and hover.checked() and not details.checked(), "two samples show at once")
assert(bar:ChooseSample("hover") and state.sample == nil and not bar.sample.toolbarLit,
    "choosing the shown sample again did not return to the plain sample")
assert(details.tooltip and not hover.tooltip, "a sample's tooltip is missing")
local raid = Entry(bar.sample, "In a raid")
assert(raid.enabled == false and raid.tooltip, "a disabled sample does not say why")
local tip = { lines = {} }
function tip:SetText(text) self.title = text end
function tip:AddLine(text) self.lines[#self.lines + 1] = text end
raid.tooltip(tip)
assert(tip.title == "In a raid" and tip.lines[1] == "Not in this view.", "a disabled sample's tooltip lacks its reason")

------------------------------------------------------------------ 6. a disabled action says why
state.layerOk = false
bar:Refresh()
assert(bar:Reason(layer) == REASON and not layer:IsEnabled(), "a disabled action has no reason")
layer:GetScript("OnClick")(layer, "LeftButton")
assert(state.runs == 0, "a disabled action ran")
state.layerOk = true
bar:Refresh()
assert(bar:Reason(layer) == nil and layer:IsEnabled(), "the action stayed disabled")
layer:GetScript("OnClick")(layer, "LeftButton")
assert(state.runs == 1, "the action did not run")

------------------------------------------------------------------ 7. combat
local lock = Toolbar.COMBAT_REASON
bar:GetScript("OnEvent")(bar, "PLAYER_REGEN_DISABLED")
for _, control in ipairs({ bar.views.window, bar.views.screen, bar.sample, layer }) do
    assert(bar:Reason(control) == lock, "combat start did not lock the toolbar before InCombatLockdown")
end
assert(not bar:ChooseView("screen") and state.view == "window", "a view switched in combat")
assert(not bar:ChooseSample("details") and state.sample == nil and not bar:OpenSample(), "a sample changed in combat")
assert(#bar:Order() == 0, "locked controls are in the keyboard order")
bar:GetScript("OnEvent")(bar, "PLAYER_REGEN_ENABLED")
assert(bar:Reason(bar.sample) == nil and bar:ChooseView("screen") and state.view == "screen", "combat end did not unlock")
spec.setView("window")
combat = true
local free = Toolbar.New(parent, { combat = false, views = { { id = "window", label = "Window" }, { id = "screen", label = "Screen" } },
    view = spec.view, setView = spec.setView })
free:Refresh()
free:Layout(300)
assert(free:Reason(free.views.screen) == nil and free:ChooseView("screen") and state.view == "screen",
    "a toolbar that works in combat was locked")
combat = false
spec.setView("window")
bar:Refresh()

------------------------------------------------------------------ 8. keyboard order
local order = bar:Order()
local expected = { bar.views.window, bar.views.screen, bar.views.chat, bar.sample, layer }
assert(#order == #expected, "the keyboard order misses a control")
for index, control in ipairs(expected) do assert(order[index] == control, "the keyboard order is not the row's order") end
bar.views.screen:GetScript("OnClick")(bar.views.screen, "LeftButton")
local keys = assert(bar.keys, "a click did not give the toolbar the keys")
assert(state.view == "screen" and bar.focused == bar.views.screen, "the clicked control is not focused")
keys:GetScript("OnTabPressed")(keys)
assert(bar.focused == bar.views.chat, "Tab did not move to the next control")
shift = true
keys:GetScript("OnTabPressed")(keys)
shift = false
assert(bar.focused == bar.views.screen, "Shift+Tab did not move back")
keys:GetScript("OnArrowPressed")(keys, "RIGHT")
keys:GetScript("OnArrowPressed")(keys, "RIGHT")
assert(bar.focused == bar.sample, "the arrow keys do not walk the row")
menus[bar.sample] = nil
keys:GetScript("OnEnterPressed")(keys)
assert(menus[bar.sample], "Enter did not press the focused control")
keys:GetScript("OnArrowPressed")(keys, "RIGHT")
keys:GetScript("OnArrowPressed")(keys, "RIGHT")
assert(bar.focused == bar.views.window, "the keys do not wrap around the row")
keys:GetScript("OnEditFocusLost")(keys)
assert(bar.focused == nil, "giving the keys back kept the focus ring")
bar:Layout(150)
assert(bar.collapsed and bar:Order()[1] == bar.viewMenu, "the collapsed view menu is not first in the keyboard order")

------------------------------------------------------------------ 9. a row without views (Nameplates)
local plain = Toolbar.New(parent, { sample = { menu = function(menu) menu:CreateCheckbox("Target", function() return false end,
    function() end) end }, actions = { { id = "back", label = "Single preview", run = function() end,
    shown = function() return state.compare == true end } } })
plain:Refresh()
assert(plain:Layout(300) == ROW and plain.sample:IsShown() and not plain.actions.back:IsShown(),
    "a toolbar without views lost its Sample menu or shows a hidden action")
assert(plain:OpenSample() and Entry(plain.sample, "Target"), "the page's own Sample entries are missing")
state.compare = true
plain:Refresh()
assert(plain.actions.back:IsShown() and select(3, plain.actions.back:GetPoint(1)) == "TOPLEFT", "a shown action is not placed")

------------------------------------------------------------------ 10. the zoom tools (NewZoom)
-- Fit always refits, also while the zoom is on Fit (owner: Fit on an empty preview did nothing); 1:1 twice repaints once.
do
    local paints = 0
    local zoom = Toolbar.NewZoom(function() paints = paints + 1 end)
    local function Run(id) for _, action in ipairs(zoom.actions) do if action.id == id then action.run() end end end
    Run("zoomFit")
    Run("zoomFit")
    assert(paints == 2, "Fit on Fit did not refit the preview")
    Run("zoomOne")
    Run("zoomOne")
    assert(paints == 3 and zoom.hand, "1:1 on 1:1 repainted again or is no zoom set by hand")
    Run("zoomFit")
    assert(paints == 4 and not zoom.hand and zoom.x == 0 and zoom.y == 0, "Fit did not end the zoom set by hand")
end
-- The camera owns the press through release, including a release between frames.
-- A moving camera must never repaint the sample, commit an edit or swallow the next click.
do
    local canvas = env.CreateFrame("Frame", nil, parent)
    local stage = env.CreateFrame("Frame", nil, canvas)
    local handle = env.CreateFrame("Button", nil, stage)
    local clicks, pans, presses, clears, wheel, paints = 0, 0, 0, 0, 0, 0
    local x, y, ctrl, held = 100, 100, false, nil
    env.IsControlKeyDown = function() return ctrl end
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function(button) return button == held end
    local zoom
    local function Paint()
        paints = paints + 1
        local scale = zoom:Scale(.75)
        stage:SetScale(scale)
        stage:ClearAllPoints()
        P.PreviewCanvas.Anchor(zoom, stage, "CENTER", canvas, "CENTER", 4, -2, scale)
    end
    local function Fire(frame, key, button) return assert(frame:GetScript(key), key)(frame, button) end
    handle:SetScript("OnMouseDown", function() presses = presses + 1 end)
    handle:SetScript("OnClick", function() clicks = clicks + 1 end)
    handle:SetScript("OnDragStart", function() presses = presses + 1 end)
    local group = { list = { handle }, group = {}, Ungroup = function(self) clears = clears + 1 self.group = nil end }
    zoom = Toolbar.NewZoom(Paint)
    local input = P.PreviewCanvas.BindView(zoom, canvas, { scroll = function(delta) wheel = wheel + delta end })
    input:Handles(group)
    local driver = input.driver
    local setPoint = stage.SetPoint
    stage.SetPoint = function(self, ...) pans = pans + 1 setPoint(self, ...) end
    Paint()
    Fire(handle, "OnMouseWheel", -2)
    assert(wheel == -2 and paints == 1, "plain wheel left the scroll owner")
    ctrl = true
    Fire(handle, "OnMouseWheel", 2)
    Fire(canvas, "OnMouseWheel", 1)
    assert(zoom.current == 1.25 and paints == 3 and wheel == -2, "Ctrl-wheel skipped a toolbar step or scrolled")
    ctrl, held = false, "RightButton"
    Fire(handle, "OnMouseDown", held)
    Fire(driver, "OnUpdate")
    x = x + 1
    Fire(driver, "OnUpdate")
    Fire(handle, "OnMouseUp", held)
    Fire(handle, "OnClick", held)
    assert(clicks == 1 and not driver:GetScript("OnUpdate"), "stationary context click lost")
    local before = pans
    Fire(handle, "OnMouseDown", held)
    local scale = canvas:GetEffectiveScale()
    x, y = x + 20 * scale, y - 10 * scale
    Fire(driver, "OnUpdate")
    for i = 1, 200 do Fire(driver, "OnUpdate") end
    Fire(handle, "OnMouseUp", held)
    Fire(handle, "OnClick", held)
    local _, _, _, dx, dy = stage:GetPoint(1)
    assert(math.abs(dx - 20) < .001 and math.abs(dy + 10) < .001, "scaled stage did not follow the cursor")
    assert(clicks == 1 and pans == before + 1 and paints == 3 and clears == 0, "drag clicked, cleared, polled or repainted")
    ctrl, held = true, "LeftButton"
    Fire(handle, "OnMouseDown", held)
    Fire(handle, "OnDragStart", held)
    x = x - 12 * scale
    Fire(handle, "OnMouseUp", held)
    Fire(handle, "OnClick", held)
    assert(presses == 0 and clicks == 1 and math.abs(zoom.x - 8) < .001, "Ctrl-drag wrote an element or lost the final delta")
    ctrl = false
    Fire(handle, "OnMouseDown", held)
    Fire(handle, "OnClick", held)
    assert(presses == 1 and clicks == 2, "camera swallowed the next ordinary click")
    Fire(canvas, "OnMouseDown", held)
    y = y + 6 * scale
    Fire(canvas, "OnMouseUp", held)
    assert(clears == 0 and group.group, "pan lost the group")
    local shift = env.IsShiftKeyDown
    env.IsShiftKeyDown = function() return true end
    Fire(canvas, "OnMouseDown", held)
    Fire(canvas, "OnMouseUp", held)
    env.IsShiftKeyDown = shift
    assert(clears == 0 and group.group, "missed Shift-click cleared the group")
    ctrl = true
    Fire(canvas, "OnMouseWheel", -1)
    assert(zoom.current == 1 and math.abs(zoom.x - 6.4) < .001, "wheel through 100% reset pan")
    ctrl = false
    Fire(canvas, "OnMouseDown", held)
    Fire(canvas, "OnMouseUp", held)
    assert(clears == 1, "empty click did not clear the group")
    for _, stop in ipairs({ "hide", "combat", "outside" }) do
        held = "RightButton"
        Fire(canvas, "OnMouseDown", held)
        assert(driver:GetScript("OnUpdate"))
        if stop == "hide" then Fire(driver, "OnHide")
        elseif stop == "combat" then combat = true Fire(driver, "OnUpdate") combat = false
        else held = nil Fire(driver, "OnUpdate") end
        assert(not input.button and not driver:GetScript("OnUpdate"), "pan survived " .. stop)
    end
    input:Bounds(12, -6, 8)
    zoom.Pan(100, -100)
    assert(zoom.x == 12 and zoom.y == -6, "drag and layout disagree about camera limits")
    zoom.Reset()
    assert(zoom.x == 0 and zoom.y == 0 and not zoom.hand and zoom.current == .75, "Fit left a camera offset")
end
print("preview toolbar contract passed (" .. flavor .. ")")
