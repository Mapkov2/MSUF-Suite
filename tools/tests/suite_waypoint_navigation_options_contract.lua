local root = assert(arg[1])
C_Navigation = {}
SUITE_OPTIONS_FIXTURE = true
local fixture = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
SUITE_OPTIONS_FIXTURE = nil
local P, M = fixture.optionsNS, fixture.M
local lastView
P.supportsDropdownPreview = true
M.Widgets.BindDropdownPreview = function(widget, paint) widget.trial = paint end
fixture.S.Navigation = { Sample = function(model, _, scene, distance)
    model.scene, model.distance = scene, distance
end, Turn = function(view, angle) view.angle = angle end }
fixture.S.DrawNavigationPreview = function(parent, settings, model)
    local view = rawget(parent, "testNavigationView")
    if not view then
        view = { root = fixture.Widget("Frame"), card = fixture.Widget("Frame"),
            beam = fixture.Widget("Frame"), distance = fixture.Widget("Frame"), pulseGroup = fixture.Widget("AnimationGroup") }
        function view.pulseGroup:IsPlaying() return self.playing == true end
        view.root.SetScale = function(self, scale) self.testScale = scale end
        view.root.GetScale = function(self) return self.testScale end
        parent.testNavigationView = view
    end
    view.arrow = model.scene == 3 and settings.navigatorStyle ~= 3
    view.beamOn = model.scene == 1 and settings.beam
    view.pulses = view.beamOn and settings.beamPulse
    view.scale = model.scene ~= 4 and .5 or nil
    view.root:SetShown(model.scene ~= 4)
    lastView = view
    return view
end
-- The size fields under the preview are edit boxes (QoLPreviewFields.lua).
local boxes, create = {}, CreateFrame
CreateFrame = function(kind, ...)
    local frame = create(kind, ...)
    if kind == "EditBox" then boxes[#boxes + 1] = frame end
    return frame
end
local ctx = { key = "suite_qualityOfLife", width = 850, refreshers = {}, widgets = {}, sections = {},
    pageItems = {}, entry = { sections = {} } }
fixture.SetCurrent(ctx)
M.pages.suite_qualityOfLife.build(ctx)
local group = assert(P.QoLView.FindFeature("navigation"))
local section = P.QoLView.FeatureSectionId(group)
local resolver = assert(P.HM.GetMissingSectionResolver(ctx.entry))
assert(resolver(section), "navigation settings are not discoverable")
local config = fixture.S.Config("navigation")
assert(config.enabled == false, "opening the preview enabled live navigation")
CreateFrame = create
local count, slider = 0, {}
for _, widget in ipairs(ctx.widgets) do
    local key = widget.meta and widget.meta.settingKey
    if key and key:find("msufsuite.navigation.", 1, true) then count = count + 1 end
    if key then slider[key] = true end
end
assert(count > 15, "navigation controls were not registered for search: " .. count)
-- Owner rule 3: sizes and the direction offset are edited in the preview, never in a tab.
local fields = {}
for _, box in ipairs(boxes) do
    local key = box.searchMeta and box.searchMeta.settingKey
    if key then fields[key] = box end
end
for _, key in ipairs({ "markerSize", "beamHeight", "cardWidth", "fontSize", "navigatorX", "navigatorY" }) do
    assert(not slider["msufsuite.navigation." .. key], key .. " is still a tab control")
    assert(fields["msufsuite.navigation." .. key], key .. " has no exact field under the preview")
end
local size = fields["msufsuite.navigation.markerSize"]
-- A real edit takes focus first. A delayed blur without that session must do nothing.
size.scripts.OnEditFocusGained(size)
size:SetText("42")
size.scripts.OnTextChanged(size, true)
size.scripts.OnEditFocusLost(size)
assert(config.markerSize == 42 and config.enabled == false, "editing the disabled preview changed activation")
assert(fixture.registeredControls["menu2.suite_qualityOfLife.navigation.action.colors.enabled"], "navigation colors are unreachable")
local stageWidth = assert(ctx.navigationPreview.width)
local expectedScale = .5 * math.min(.85, stageWidth / 800 * 1.25)
assert(lastView and math.abs(lastView.root:GetScale() - expectedScale) < .0001, "preview discarded the painter's distance scale")
-- Owner rule 7: the sample choice lives in the toolbar; every sample draws a marker.
assert(not fixture.registeredControls["menu2.suite_qualityOfLife.navigation.preview.4"], "the empty sample is still offered")
local function ChooseView(index)
    local button = assert(fixture.registeredControls["menu2.suite_qualityOfLife.navigation.preview." .. index])
    button:GetScript("OnClick")(button, "LeftButton")
end
ChooseView(3)
assert(lastView.root:IsShown() and config.enabled == false, "the off-screen sample hid the marker")
ChooseView(1)
assert(lastView.root:IsShown() and config.enabled == false, "preview recovery enabled live navigation")
-- A click selects an element (no navigation): its fields show and its grips size it.
local ui = assert(ctx.navigationPreview, "the navigation preview is not reachable")
do
    local picker
    for _, widget in ipairs(ctx.widgets) do
        if widget.meta and widget.meta.settingKey == "msufsuite.navigation.navigator" then picker = widget end
    end
    local initial = config.navigatorStyle
    local pulse = lastView.pulseGroup
    assert(ui.motion.groups.beam == pulse and pulse:IsPlaying(), "the far sample did not start its pulse")
    for _, value in ipairs({ 2, 3, 2 }) do
        picker.trial(value)
        assert(ui.sample.scene == 3 and ui.direction:IsShown(), "direction style did not show an off-screen sample")
        assert((ui.motion.movers.turn ~= nil) == (value == 2) and ui.motion.armed == (value == 2),
            "only a visible direction arrow should run the mover")
        assert(not ui.motion.groups.beam and not pulse:IsPlaying(), "the off-screen sample kept the hidden pulse")
        assert(ui.scene == 1 and config.navigatorStyle == initial, "direction hover changed the selected scene or setting")
    end
    picker.trial(nil)
    assert(ui.motion.groups.beam == pulse and pulse:IsPlaying(), "leaving the dropdown did not restore the pulse")
    assert(ui.sample.scene == 1 and not ui.direction:IsShown() and not ui.motion.movers.turn, "direction style did not restore the far sample")
end
local card
ChooseView(2)
local cardSpec
for _, region in ipairs(ui.handles.list) do
    if region.previewKey == "card" then card = region end
end
assert(card and card:IsShown(), "the destination card has no target")
ui.handles:Select(card)
assert(ui.sizeShown == "card" and ui.sizeViews.card:IsShown() and not ui.sizeViews.symbol:IsShown(),
    "selecting the card did not show its width field")
cardSpec = ui.grips.opts.spec(card)
assert(cardSpec and cardSpec.mode == "wh" and cardSpec.axes == "x", "the card has no width grips")
local width = cardSpec.clamp(333, nil)
assert(width == 330 and cardSpec.write(width, nil) and config.cardWidth == 330, "the card grip did not write its width")
-- Off-screen: the direction display moves by drag and arrow keys, the arrow turns live.
ChooseView(3)
assert(ui.scene == 3 and ui.direction:IsShown(), "the off-screen sample has no movable direction display")
ui.handles:Select(ui.direction)
assert(ui.sizeShown == "direction" and ui.handles:Nudge(10, -4) and config.navigatorX == 10 and config.navigatorY == -4,
    "the direction display did not move by keys")
assert(ui.motion and ui.motion.movers.turn and ui.motion.movers.turn(.1, ui.motion) and lastView.angle,
    "the off-screen arrow does not turn")
ChooseView(1)
assert(not ui.direction:IsShown() and not ui.motion.movers.turn, "the far sample kept the direction display")

-- "Import waypoints" asks for one /way command per line: the box it opens has to take several lines.
-- Pasting works as in the client: a single-line box (Blizzard's generic input box) keeps no line break.
do
    local S, points, printed, box = fixture.S, {}, nil, nil
    S.Print = function(text) printed = text end
    local suite = setmetatable({ instances = {}, WaypointPoints = function() return points end,
        ToolListWindow = { Refresh = function() end, Edit = function(owner, spec)
            box = { multiline = spec.multiline, accept = function(text) return spec.onSave(owner, text) end }
        end } }, { __index = function(_, key) return S[key] or P.Suite[key] end })
    local navigation = setmetatable({ RefreshMap = function() end,
        owner = { active = true, config = config, refresh = { Request = function() end } } }, { __index = S.Navigation })
    EventRegistry.TriggerEvent = EventRegistry.TriggerEvent or function() end
    C_Map = C_Map or {}
    C_Map.GetBestMapForUnit = function() return 84 end
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Navigation/NavigationTargets.lua"))("MSUF_Suite_QualityOfLife",
        { NS = P.Suite, Suite = suite, Navigation = navigation })
    local askText, runtime, status = P.AskText, S.Navigation, S.Status
    P.AskText = function(_, _, accept) box = { accept = accept } end
    S.Navigation, S.Status = navigation, function() return "Active" end
    local button = assert(fixture.registeredControls["menu2.suite_qualityOfLife.navigation.action.3"])
    local function Paste(text)
        box = nil
        button:GetScript("OnClick")(button, "LeftButton")
        return assert(box, "Import waypoints opened no box").accept(box.multiline and text or (text:gsub("[\r\n]+", " ")))
    end
    Paste("/way #84 10 20 One\n/way #84 40 50 Two\n/way #84 60 70 Three")
    assert(#points == 3 and points[3].name == "Three" and printed == "Imported 3 waypoints.",
        "a pasted list of three waypoints became " .. #points .. ", the first named " .. tostring(points[1] and points[1].name))
    -- A wrong line keeps the box open with the reason and saves nothing.
    local ok, why = Paste("/way #84 10 20 Four\nno place")
    assert(ok == false and why == "Invalid waypoint on line 2." and #points == 3, "a wrong line was not refused in the box")
    P.AskText, S.Navigation, S.Status = askText, runtime, status
end

print("PASS navigation settings: real menu builds the preview, its exact fields and searchable controls without enabling navigation")

