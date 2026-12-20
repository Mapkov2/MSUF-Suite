-- The minimap preview's elements: select, drag, nudge, hover, click and hide, on the real
-- options page. Written against the preview's own handle code first and kept as the parity
-- check of its move onto the Suite preview kit.
local root = assert(arg[1])
local original, ui, P = loadfile
-- What the page and the host's helpers do, in the order they do it; the helpers are the host's
-- (the fixture has none), so spies stand in while the page builds.
local order = {}
local function Log(entry) order[#order + 1] = entry end
local spies = {
    NotePreviewElementMoved = function() Log("note") end,
    ShowPreviewMoveCue = function() Log("cue") end,
    RefreshSelectedLayerButtons = function() Log("chips") end,
}
loadfile = function(path)
    local chunk = assert(original(path))
    if path:match("/Pages/Minimap/MinimapPreview%.lua$") then
        return function(addon, namespace)
            P = namespace
            local register = P.M.RegisterControlMetadata
            P.M.RegisterControlMetadata = function(widget, ...)
                if type(rawget(widget, "previewUI")) == "table" and widget.previewUI.state then ui = widget.previewUI end
                return register(widget, ...)
            end
            chunk(addon, namespace)
            local build = P.BuildMinimapPreview
            P.BuildMinimapPreview = function(...)
                local previous, create = P.M.PreviewHelpers, CreateFrame
                P.M.PreviewHelpers = spies
                CreateFrame = function(...)
                    local frame = create(...)
                    frame.RegisterForClicks = function(self, ...) self.clicksRegistered = { ... } end
                    return frame
                end
                local first, second = build(...)
                P.M.PreviewHelpers, CreateFrame = previous, create
                return first, second
            end
        end
    end
    return chunk
end
SUITE_OPTIONS_FIXTURE = true
SUITE_OPTIONS_FIXTURE_DATA_FIELDS = true
SOUNDKIT = SOUNDKIT or {}
local fixture = assert(original(root .. "/tools/tests/suite_options_menu_contract.lua"))()
SUITE_OPTIONS_FIXTURE = nil
local ctx = { key = "suite_minimap", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
fixture.SetCurrent(ctx)
-- The list's Shift-click picks parts: the part rows of a page without homes. Minimap opens its homes and its Looks
-- tab (suite_minimap_homes_contract.lua, suite_minimap_looks_contract.lua), so this checks the preview with the
-- homes off, on the Minimap tab.
fixture.optionsNS.EditorShell.Module("minimap").spec.homes = nil
fixture.optionsNS.Suite.HostBridge.GetPersistentMenuState(fixture.M, "MSUF_Suite_MinimapTab").tab = "minimap"
fixture.M.pages.suite_minimap.build(ctx)
loadfile = original
assert(ui and P, "minimap preview did not build")

local config = P.S.Config("minimap")
-- True preview: no preview-only layers to switch on first; the settings alone decide what is drawn.
assert(ui.state.layers == nil and ui.layerButtons == nil and ui.chips == nil, "the preview kept its preview-only layers")
config.infoLocation, config.infoClock = true, true
ui.body:Show()
ui.Paint()
do
    local oldTracking, oldCalendar, day = config.showTracking, config.showCalendar, config.infoCalendarDay
    config.showTracking, config.showCalendar, config.infoCalendarDay = true, true, false
    local oldT, oldC = config.trackingIcon, config.calendarIcon
    for _, key in ipairs({"trackingIcon", "calendarIcon"}) do
        local rule = P.catalog.minimap.rules[key]
        local choices = P.RuleRow("suite_minimap","minimap",rule).values
        assert(#choices==5 and not choices[1].text:find("|T",1,true))
        if key == "calendarIcon" then
            assert(choices[1].text:find("|A:ui-hud-", 1, true), "missing native calendar preview")
        end
        for index=2,5 do
            assert(choices[index].value==index and choices[index].text:find("MinimapSymbols.tga",1,true))
        end
    end
    local oldStyle = config.stylePreset
    for index=2,12 do
        assert(P.Set("minimap","stylePreset",index))
        local style=P.Suite.MinimapStylePresets[index]
        assert(config.trackingIcon==style.trackingIcon and config.calendarIcon==style.calendarIcon)
    end
    assert(P.Set("minimap","trackingIcon",1))
    assert(config.stylePreset==1 and config.calendarIcon==2, "independent icon selection")
    assert(P.Set("minimap","stylePreset",oldStyle))
    config.trackingIcon, config.calendarIcon = 3, 4
    ui.Paint()
    local count = 0
    for _, item in ipairs(ui.iconItems) do
        if item.spec[1]=="tracking" or item.spec[1]=="calendar" then
            local icon = item.button.previewIcon
            assert(icon.texture and icon.texture:find("MinimapSymbols.tga",1,true), item.spec[1])
            count = count+1
        end
    end
    assert(count==2)
    config.trackingIcon, config.calendarIcon = oldT, oldC
    config.showTracking, config.showCalendar, config.infoCalendarDay = oldTracking, oldCalendar, day
    ui.Paint()
end
local function Item(name)
    for _, item in ipairs(ui.textItems) do if item.spec[1] == name then return item.button end end
    error("no text element " .. name)
end
local location, clock = Item("Location"), Item("Clock")
assert(location:IsShown() and clock:IsShown(), "enabled texts are missing from the preview")

local cx, cy, combat, shift, ctrl = 0, 0, false, false, false
GetCursorPosition = function() return cx, cy end
InCombatLockdown = function() return combat end
IsShiftKeyDown = function() return shift end
IsControlKeyDown = function() return ctrl end
local function Script(widget, name, ...)
    local fn = widget:GetScript(name)
    return fn and fn(widget, ...)
end
local function Press(widget, dx, dy)
    cx, cy = 100, 100
    Script(widget, "OnMouseDown", "LeftButton")
    cx, cy = 100 + dx, 100 + dy
    Script(widget, "OnMouseUp", "LeftButton")
end
local function Pixels(widget, pixels) return pixels / (widget:GetEffectiveScale() * (ui.art.scale or 1)) end
local function Round(value) return math.floor(value + 0.5) end

-- Shift-click collects visible handles. A drag and arrow each write one batch.
do
    local previous, writes = P.SetMany, 0
    P.SetMany = function(id, values) writes = writes + 1; return previous(id, values) end
    local lx, ly, tx, ty = config.infoLocationX, config.infoLocationY, config.infoClockX, config.infoClockY
    Script(location, "OnClick", "LeftButton")
    shift = true
    Press(clock, 0, 0)
    Script(clock, "OnClick", "LeftButton")
    shift = false
    Press(location, 8, 4)
    local dx, dy = Round(Pixels(location, 8)), Round(Pixels(location, 4))
    assert(writes == 1 and config.infoClockX == tx + dx and config.infoLocationX == lx + dx
        and config.infoClockY == ty + dy and config.infoLocationY == ly + dy, "Shift drag must move both with one write")
    ui.kit:Nudge(1, 0)
    assert(writes == 2 and config.infoClockX == tx + dx + 1 and config.infoLocationX == lx + dx + 1)
    shift = true
    Script(clock, "OnClick", "LeftButton")
    shift = false
    ui.kit:Nudge(1, 0)
    assert(config.infoClockX == tx + dx + 1 and config.infoLocationX == lx + dx + 2, "Shift deselect")
    local panel = ui.shell.elementPanel
    local function Row(key)
        for _, row in ipairs(panel.rows) do if row.def.key == key then return row end end
        error(key)
    end
    local cr, lr = Row("clock"), Row("location")
    local keys = panel.keys
    panel.focused = true
    panel.keys = { ClearFocus = function() panel.focused = false end }
    shift = true
    Script(cr, "OnClick", "LeftButton")
    shift = false
    assert(not panel.focused, "the preview needs the arrow keys after a list Shift-click")
    panel.keys = keys
    assert(panel.model.IsMarked(ui.shell, cr.def) and panel.model.IsMarked(ui.shell, lr.def), "list multi-selection")
    local delta = config.infoLocationX - config.infoClockX
    local before = config.infoClockX
    Script(clock, "OnKeyDown", "RIGHT")
    assert(config.infoClockX == before + 1 and config.infoLocationX == before + 1 + delta)
    ui.kit:Nudge(10000, 0)
    assert(config.infoLocationX - config.infoClockX == delta and config.infoLocationX > lx + dx + 2, "group clamping")
    Script(cr, "OnClick", "LeftButton")
    assert(not ui.kit.group, "plain list click clears the group")
    P.SetMany = previous
    previous("minimap", { infoClockX = tx, infoClockY = ty, infoLocationX = lx, infoLocationY = ly })
    ui.ClearSelection()
end
-- Exercise the icon handles and their live positions before mouse-up.
do
    local oldT, oldC, oldD = config.showTracking, config.showCalendar, config.infoCalendarDay
    local tx, ax = config.buttonTrackingX, config.buttonCalendarX
    config.showTracking, config.showCalendar, config.infoCalendarDay = true, true, false
    ui.Paint()
    local tracking, calendar = P.MinimapAdapter.HandleFor(ui, "tracking"), P.MinimapAdapter.HandleFor(ui, "calendar")
    local function GetPoint(self, index) return unpack(self.points[index]) end
    tracking.GetPoint, calendar.GetPoint = GetPoint, GetPoint
    Script(tracking, "OnClick", "LeftButton")
    shift = true
    Script(calendar, "OnClick", "LeftButton")
    shift = false
    local sx, sy = tracking.points[1][4], calendar.points[1][4]
    cx, cy = 100, 100
    Script(tracking, "OnMouseDown", "LeftButton")
    cx = 114
    Script(tracking, "OnUpdate", .03)
    local delta = tracking.points[1][4] - sx
    assert(delta > 0 and math.abs(calendar.points[1][4] - sy - delta) < .001, "live button drag must move both")
    assert(tx == config.buttonTrackingX and ax == config.buttonCalendarX, "movement must wait for release")
    Script(tracking, "OnMouseUp", "LeftButton")
    assert(config.buttonTrackingX ~= tx and config.buttonTrackingX - tx == config.buttonCalendarX - ax)
    Script(tracking, "OnKeyDown", "ESCAPE")
    assert(tracking.propagateKeyboard, "selected tracking button swallowed Escape")
    Script(ui.body, "OnKeyDown", "ESCAPE")
    assert(not ui.kit.group)
    tracking.GetPoint, calendar.GetPoint = nil, nil
    config.showTracking, config.showCalendar, config.infoCalendarDay = oldT, oldC, oldD
    config.buttonTrackingX, config.buttonCalendarX = tx, ax
    ui.Paint()
end
-- The weather icon is a child of the text. Dragging either moves the same group.
do
    local old, display = config.infoWeather, config.infoWeatherDisplay
    local wx, cx0 = config.infoWeatherX, config.infoClockX
    config.infoWeather, config.infoWeatherDisplay = true, 3
    ui.Paint()
    local icon = ui.weatherIcon.handle
    assert(icon:IsShown(), "test requires both weather elements")
    Script(clock, "OnClick", "LeftButton")
    shift = true
    Script(icon, "OnClick", "LeftButton")
    shift = false
    Press(icon, 8, 0)
    assert(ui.kit.group and config.infoWeatherX ~= wx and config.infoWeatherX - wx == config.infoClockX - cx0,
        "weather icon broke the group")
    ui.ClearSelection()
    config.infoWeather, config.infoWeatherDisplay = old, display
    config.infoWeatherX, config.infoClockX = wx, cx0
    ui.Paint()
end
-- The right button held pans the view, on the empty canvas or on an element; its release ends the pan, Fit centres.
do
    local driver = ui.state.input.driver
    local held, saved = true, IsMouseButtonDown
    IsMouseButtonDown = function(button) return held and button == "RightButton" end
    local function Offset()
        local point = ui.art.stage.points[1]
        return point[4], point[5]
    end
    local scale, sx, sy = ui.canvas:GetEffectiveScale(), Offset()
    cx, cy = 100, 100
    Script(ui.canvas, "OnMouseDown", "RightButton")
    cx = 101
    Script(driver, "OnUpdate", .016)
    assert(Offset() == sx, "a right click without travel moves nothing")
    cx, cy = 140, 70
    Script(driver, "OnUpdate", .016)
    local px, py = Offset()
    assert(math.abs(px - sx - 40 / scale) < .001 and math.abs(py - sy + 30 / scale) < .001, "a right drag pans the view")
    held = false
    Script(driver, "OnUpdate", .016)
    assert(not driver:GetScript("OnUpdate"), "the release ends the pan")
    held, cx, cy = true, 100, 100
    Script(location, "OnMouseDown", "RightButton")
    cx = 120
    Script(driver, "OnUpdate", .016)
    assert(math.abs(Offset() - px - 20 / scale) < .001 and not ui.kit.drag, "a right drag on an element pans the view")
    held = false
    Script(driver, "OnUpdate", .016)
    local prior = ui.kit:Selected()
    Script(location, "OnMouseUp", "RightButton")
    Script(location, "OnClick", "RightButton")
    assert(ui.kit:Selected() == prior and not ui.kit.drag, "right-drag released as a selection")
    combat, held = true, true
    Script(ui.canvas, "OnMouseDown", "RightButton")
    assert(not driver:GetScript("OnUpdate"), "combat refuses the pan")
    combat, held = false, false
    ui.Fit()
    assert(Offset() == 0 and ui.state.x == 0, "Fit centres the view again")
    IsMouseButtonDown = saved
end
------------------------------------------------------------------ drag
assert(location:GetScript("OnKeyDown") and location:GetScript("OnMouseDown") and location:GetScript("OnMouseUp")
    and location:GetScript("OnDragStart") and location:GetScript("OnDragStop") and location:GetScript("OnClick")
    and location:GetScript("OnEnter") and location:GetScript("OnLeave"), "a movable element lacks a handle script")
local x0, y0 = config.infoLocationX, config.infoLocationY
cx, cy = 100, 100
Script(location, "OnMouseDown", "LeftButton")
assert(location.moving, "pressing an element must start moving it")
cx, cy = 115, 106
Script(location, "OnMouseUp", "LeftButton")
assert(not location.moving, "releasing must end the move")
assert(config.infoLocationX == Round(x0 + Pixels(location, 15)) and config.infoLocationY == Round(y0 + Pixels(location, 6)),
    "a drag must write the offsets moved by the cursor, in preview units")
assert(ui.body._selectedHandle == location and ui.state.selected.key == "infoLocation", "a drag must select its element")
local x1, y1 = config.infoLocationX, config.infoLocationY
Press(location, 1, 0)
assert(config.infoLocationX == x1 and config.infoLocationY == y1, "a press that barely moves must not write")
Press(location, 2, 0)
assert(config.infoLocationX ~= x1 or config.infoLocationY ~= y1, "two pixels are a drag")
x1, y1 = config.infoLocationX, config.infoLocationY
combat = true
cx, cy = 100, 100
Script(location, "OnMouseDown", "LeftButton")
cx = 140
Script(location, "OnMouseUp", "LeftButton")
combat = false
assert(config.infoLocationX == x1 and not location.moving, "combat must refuse a drag")
-- Another button than the left one starts nothing.
cx, cy = 100, 100
Script(location, "OnMouseDown", "RightButton")
assert(not location.moving, "the right button must not drag")
Script(location, "OnMouseUp", "RightButton")

------------------------------------------------------------------ keyboard
Script(location, "OnClick", "LeftButton")
assert(ui.body._selectedHandle == location and location.keyboardEnabled == true, "a click must select and give it the keyboard")
x1 = config.infoLocationX
Script(location, "OnKeyDown", "RIGHT")
assert(config.infoLocationX == x1 + 1, "an arrow nudges the selected element by 1")
shift = true
Script(location, "OnKeyDown", "RIGHT")
shift = false
assert(config.infoLocationX == x1 + 11, "Shift nudges by 10")
ctrl = true
Script(location, "OnKeyDown", "LEFT")
ctrl = false
assert(config.infoLocationX == x1 + 1, "Ctrl nudges by 10")
y1 = config.infoLocationY
Script(location, "OnKeyDown", "UP")
assert(config.infoLocationY == y1 + 1 and location.propagateKeyboard == false, "a nudged arrow must not reach the game")
-- Escape clears the selection back to the whole minimap (the real host's keys: suite_minimap_basics_view).
Script(location, "OnKeyDown", "ESCAPE")
assert(location.propagateKeyboard, "selected minimap location swallowed Escape")
Script(ui.body, "OnKeyDown", "ESCAPE")
assert(ui.body.propagateKeyboard and ui.body._selectedHandle == nil and not location.keyboardEnabled
    and ui.shell.inspectedKey == nil, "Escape does not clear the selection")
Script(location, "OnClick", "LeftButton")
assert(ui.body._selectedHandle == location, "a click selects again after Escape")
combat = true
x1 = config.infoLocationX
Script(location, "OnKeyDown", "RIGHT")
combat = false
assert(config.infoLocationX == x1, "combat must refuse a nudge")
-- The body takes the arrows too (the secure bindings land there).
Script(ui.body, "OnKeyDown", "RIGHT")
assert(config.infoLocationX == x1 + 1, "the preview body nudges the selected element")
ui.body._selectedHandle = nil
Script(location, "OnKeyDown", "RIGHT")
assert(config.infoLocationX == x1 + 1, "an arrow with nothing selected must not move an element")
Script(location, "OnClick", "LeftButton")

------------------------------------------------------------------ hover, selection, hide
-- Hover outlines the element and names nothing: no tooltip, the toolbar line keeps its instruction.
local tooltipOwner, toolbar = GameTooltip.SetOwner, ui.toolbar
local toolbarHeight = toolbar:GetHeight()
GameTooltip.SetOwner = function() error("hovering a preview element opened a name tooltip") end
Script(location, "OnEnter")
assert(ui.hovered == location and location._hoverFill:IsShown(), "hovering must remember and outline the element")
assert(toolbar:GetHeight() == toolbarHeight, "hovering added a toolbar row")
Script(location, "OnLeave")
assert(ui.hovered == nil and not location._hoverFill:IsShown(), "leaving must forget it")
GameTooltip.SetOwner = tooltipOwner
Script(clock, "OnClick", "LeftButton")
assert(ui.body._selectedHandle == clock and not location.keyboardEnabled and clock.keyboardEnabled == true,
    "selecting another element moves the keyboard to it")
config.infoClock = false
ui.Paint()
assert(not clock:IsShown() and ui.body._selectedHandle == nil, "a hidden element must not stay selected")
config.infoClock = true
ui.Paint()
-- A target without offsets selects nothing in the sample but its part in the editor.
local compass = ui.compass
Script(location, "OnClick", "LeftButton")
Script(compass, "OnClick", "LeftButton")
assert(ui.body._selectedHandle == nil and ui.state.selected.key == "compass", "a fixed target must clear the selection")
assert(ui.shell.inspectedKey == "map", "a fixed target did not select its part in the editor")
ui.body:Hide()
ui.body:Show()
-- The map itself recenters after its drag and writes the map position.
local map = ui.map
local mx, my = config.x, config.y
-- The map's screen anchor and offsets are edited together, even after selecting a text.
Script(clock, "OnClick", "LeftButton")
P.EditorRegistry.Module("minimap").nav.SelectPart("anchor", { view = true })
assert(ui.shell.inspectedKey == "anchor" and ui.body._selectedHandle == map, "Anchor must select the map for X and Y")
assert(ui.body.selectionX == mx and ui.body.selectionY == my, "Anchor did not populate map offsets")
assert(config.x == mx and config.y == my, "selecting Anchor moved the map")
Press(map, 10, 0)
assert(config.x ~= mx or config.y ~= my, "dragging the map writes its position")
assert(ui.body._selectedHandle == map, "dragging the map selects it")

------------------------------------------------------------------ clicks and order
-- Only the left button clicks a preview element: a right click selects nothing.
for _, element in ipairs(ui.handles) do
    assert(element.clicksRegistered and #element.clicksRegistered == 1 and element.clicksRegistered[1] == "LeftButtonUp",
        "a movable element takes more than the left button: " .. tostring(element._label))
end
-- Order, as the old code did it: a press moves nothing in the panels; a release stops the move, writes,
-- and only then selects the element and shows its cue (the cue reads the note that it moved). The preview
-- has no layer chips: a selection never refreshes any.
local setMany, setBindings, helpers = P.SetMany, P.M.SetPreviewArrowBindings, P.M.PreviewHelpers
P.M.PreviewHelpers = spies
P.SetMany = function(id, values) Log("write"); return setMany(id, values) end
P.M.SetPreviewArrowBindings = function(_, enabled) Log("bindings:" .. tostring(enabled)) end
local startMoving, stopMoving, keyboard = clock.StartMoving, clock.StopMovingOrSizing, clock.EnableKeyboard
clock.StartMoving = function(self) Log("startMoving"); return startMoving(self) end
clock.StopMovingOrSizing = function(self) Log("stopMoving"); return stopMoving(self) end
clock.EnableKeyboard = function(self, on) Log("keyboard:" .. tostring(on)); return keyboard(self, on) end
local function Took()
    local out = order
    order = {}
    return out
end
local function InOrder(entries, ...)
    local at = 1
    for _, want in ipairs({ ... }) do
        local found
        for i = at, #entries do
            if entries[i] == want then found = i; break end
        end
        assert(found, "'" .. want .. "' missing or out of order in: " .. table.concat(entries, " "))
        at = found + 1
    end
end
Script(ui.compass, "OnClick", "LeftButton")
Took()
cx, cy = 100, 100
Script(clock, "OnMouseDown", "LeftButton")
local pressed = Took()
InOrder(pressed, "startMoving")
for _, entry in ipairs(pressed) do
    assert(entry ~= "chips" and entry ~= "cue" and entry ~= "write" and entry:sub(1, 8) ~= "keyboard",
        "pressing an element selected it or wrote: " .. entry)
end
cx = 130
Script(clock, "OnMouseUp", "LeftButton")
local released = Took()
InOrder(released, "stopMoving", "write", "keyboard:true", "bindings:true", "cue")
InOrder(released, "note", "cue")
for _, entry in ipairs(released) do assert(entry ~= "chips", "a selection refreshed layer chips the preview no longer has") end
-- A click that did not move still selects and shows the cue, and writes nothing.
Script(clock, "OnMouseDown", "LeftButton")
Took()
Script(clock, "OnMouseUp", "LeftButton")
local clicked = Took()
InOrder(clicked, "stopMoving", "cue")
for _, entry in ipairs(clicked) do
    assert(entry ~= "write" and entry ~= "note" and entry ~= "chips", "a click wrote, noted a move or refreshed chips")
end
P.SetMany, P.M.SetPreviewArrowBindings, P.M.PreviewHelpers = setMany, setBindings, helpers
clock.StartMoving, clock.StopMovingOrSizing, clock.EnableKeyboard = nil, nil, nil
-- An initially disabled part has never had a selected handle to restore.
local nav = P.EditorRegistry.Module("minimap").nav
nav.SelectPart("map")
config.infoClock = false
ui.Paint()
nav.SelectPart("clock")
assert(not ui.body._selectedHandle and not clock:IsShown(), "a hidden clock took the selection")
config.infoClock = true
ui.Paint()
assert(ui.body._selectedHandle == clock and ui.shell.inspectedKey == "clock", "enabling the clock must restore its fields")
-- A merged part can come back as a different element in the same paint.
config.infoCalendarDay, config.showCalendar = false, false
ui.Paint()
nav.SelectPart("calendar")
config.showCalendar = true
ui.Paint()
assert(ui.body._selectedHandle and ui.body._selectedHandle.previewKey == "calendar", "calendar icon needs its own fields")
config.infoCalendarDay, config.showCalendar = true, false
ui.Paint()
assert(ui.body._selectedHandle == Item("CalendarDay"), "switching the calendar to text must update the selection")
config.styleGlow, config.styleGlowAlpha, config.styleGlowScale = true, 60, 130
ui.Paint()
nav.SelectPart("glow")
local ring = assert(ui.body._selectedHandle, "missing glow")
config.styleGlow = false
ui.Paint()
config.styleGlow = true
ui.Paint()
assert(ui.body._selectedHandle == ring, "the glow lost its size handle when enabled again")
nav.SelectPart("map")
local link = assert(ui.shell.inspector.actionChips.screenAnchor, "map size needs a shortcut to its screen anchor")
assert(link:IsShown())
Script(link, "OnClick", "LeftButton")
assert(ui.shell.inspectedKey == "anchor" and not link:IsShown() and ui.body._selectedHandle == map,
    "the shortcut should open the existing anchor grid and keep map fields active")
print("minimap preview handles: drag, threshold, combat, keyboard steps, hover, selection, hide, click buttons and order checks passed")
