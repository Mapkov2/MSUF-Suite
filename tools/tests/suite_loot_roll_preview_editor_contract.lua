-- The loot roll preview editor over the real painter, the real move kit, the
-- real preview driver and the real QoL preview, with the current preview UX
-- (owner 2026-12-01): a true preview (no caption, no preview-only layers), a
-- click selects (no navigation), drag and arrows move, grips and the fields
-- under the X/Y bar size, the countdown runs live only while shown and out of
-- combat; hover sync and lifecycle.
local root = assert(arg[1], "repository root required")
local created = 0
-- Keyboard input calls are restricted in combat lockdown (EnableKeyboard is a
-- protected function, SetPropagateKeyboardInput has restrictions): any such
-- call while `lockdown` is set fails the contract.
local lockdown = false
local function Unlocked(name) assert(not lockdown, name .. " called during combat lockdown") end

local Widget
local function Fire(widget, script, ...)
    if widget.scripts[script] then widget.scripts[script](widget, ...) end
    for _, hook in ipairs(widget.hooks[script] or {}) do hook(widget, ...) end
end

local function FireHide(widget)
    Fire(widget, "OnHide")
    for _, child in ipairs(widget.children) do
        if child.shown then FireHide(child) end
    end
end

local everyWidget = {}
Widget = function(parent, kind)
    created = created + 1
    local w = { parent = parent, kind = kind or "Frame", shown = true, scripts = {}, hooks = {}, points = {},
        children = {}, width = 0, height = 0, scale = 1, text = "" }
    if parent then parent.children[#parent.children + 1] = w end
    everyWidget[#everyWidget + 1] = w
    function w:GetParent() return self.parent end
    function w:SetScript(event, callback) self.scripts[event] = callback end
    function w:GetScript(event) return self.scripts[event] end
    function w:HookScript(event, callback)
        self.hooks[event] = self.hooks[event] or {}
        table.insert(self.hooks[event], callback)
    end
    function w:ClearAllPoints() self.points = {} end
    function w:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function w:SetAllPoints(region) self.allPoints = region end
    function w:SetSize(width, height) self.width, self.height = width, height end
    function w:SetWidth(width) self.width = width end
    function w:SetHeight(height) self.height = height end
    function w:GetWidth() return self.width end
    function w:GetHeight() return self.height end
    function w:SetScale(scale) self.scale = scale end
    function w:GetScale() return self.scale end
    function w:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
    function w:SetFrameStrata() end
    function w:SetFrameLevel(level) self.level = level end
    function w:GetFrameLevel() return self.level or (self.parent and self.parent:GetFrameLevel() + 1 or 0) end
    function w:EnableMouse(mouse) self.mouse = mouse end
    function w:EnableMouseWheel(enabled) self.wheel = enabled end
    function w:RegisterForClicks(...) self.clicks = { ... } end
    function w:EnableKeyboard(enabled) Unlocked("EnableKeyboard") self.keyboard = enabled end
    function w:SetPropagateKeyboardInput(value) Unlocked("SetPropagateKeyboardInput") self.propagate = value end
    function w:SetMovable(value) self.movable = value end
    function w:RegisterForDrag() self.nativeDrag = true end
    function w:GetNumPoints() return #self.points end
    function w:GetPoint(index) return unpack(self.points[index or 1]) end
    function w:IsObjectType(kind) return self.kind == kind end
    function w:SetParent(parent) self.parent = parent end
    function w:SetEnabled(enabled) self.enabled = enabled end
    -- Frame:SetShown uses the native visibility operation even when a mixin names a method Show.
    function w:SetShown(shown)
        if self.shown == not not shown then return end
        local visible = self:IsVisible()
        self.shown = not not shown
        if self.shown then Fire(self, "OnShow") elseif visible then FireHide(self) end
    end
    function w:Show()
        local was = self.shown
        self.shown = true
        if not was then Fire(self, "OnShow") end
    end
    function w:Hide()
        local visible = self:IsVisible()
        self.shown = false
        if visible then FireHide(self) end
    end
    function w:IsShown() return self.shown end
    function w:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function w:SetText(text) self.text = text end
    function w:GetText() return self.text end
    function w:GetStringWidth() return #tostring(self.text or "") * 6 end
    function w:GetUnboundedStringWidth() return #tostring(self.text or "") * 6 end
    function w:GetStringHeight() return 16 end
    function w:GetFont() return "Fonts\FRIZQT__.TTF", self.fontSize or 12 end
    function w:CreateTexture() return Widget(self, "Texture") end
    function w:CreateFontString() return Widget(self, "FontString") end
    function w:SetClipsChildren() end
    function w:RegisterEvent() end
    function w:UnregisterAllEvents() end
    function w:UnregisterEvent() end
    function w:GetStatusBarTexture() self.barFill = self.barFill or Widget(self, "Texture") return self.barFill end
    for _, name in ipairs({ "SetValue", "SetTexCoord", "SetColorTexture", "SetTexture", "SetAtlas", "SetAlpha",
        "SetJustifyH", "SetWordWrap", "SetTextColor", "SetStatusBarColor", "SetStatusBarTexture", "SetMinMaxValues",
        "SetOrientation" }) do
        w[name] = function(self, value) self["value" .. name] = value end
    end
    return w
end

UIParent = Widget()
CreateFrame = function(kind, _, parent) return Widget(parent, kind) end
local now = 100
GetTime = function() return now end
ITEM_QUALITY_COLORS = { [3] = { r = 0, g = .44, b = .87 }, [4] = { r = .64, g = .21, b = .93 } }
CLASS_ICON_TCOORDS = { MAGE = { 0, .25, 0, .25 } }
GameTooltip = Widget()
function GameTooltip:IsOwned() return false end
local cursorX, cursorY, mouseDown, focus = 0, 0, false, nil
GetCursorPosition = function() return cursorX, cursorY end
IsMouseButtonDown = function() return mouseDown end
IsControlKeyDown = function() return false end
IsShiftKeyDown, IsAltKeyDown, IsModifierKeyDown = IsControlKeyDown, IsControlKeyDown, IsControlKeyDown
GetCurrentKeyBoardFocus = function() return focus end
InCombatLockdown = function() return lockdown end
wipe = function(list) for key in pairs(list) do list[key] = nil end return list end

-- The real loot roll catalog: rules, offset elements and defaults.
local catalog, B = { SuiteCatalog = {}, Text = function(text) return text end, AnchorLabels = { "Center" } }, {}
local function Rule(key, label, default, minimum, maximum)
    return { key = key, label = label, default = default, min = minimum, max = maximum }
end
B.Number = Rule
function B.Bool(key, label, default) return Rule(key, label, default == true) end
function B.Choice(key, label, default) return Rule(key, label, default) end
function B.Font(key, label) return Rule(key, label, "") end
function B.Tooltip(rule, text) rule.tooltip = text return rule end
function B.Module(id) catalog.SuiteCatalog[id] = { rules = {} } end
function B.Add(id, rule) catalog.SuiteCatalog[id].rules[rule.key] = rule end
function B.Section(id, _, _, list) for _, rule in ipairs(list) do B.Add(id, rule) end end
catalog.CatalogBuild = { ForAddon = function() return B end }
catalog.AddQoLVisualStyle = function(id) B.Add(id, Rule("look", "MSUF style", 1)) end
catalog.AddQoLTextStyle = function() end
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/LootRolls.lua"))("MSUF_Suite", catalog)
local rules = catalog.SuiteCatalog.lootRolls.rules
local config = {}
for key, rule in pairs(rules) do config[key] = rule.default end
for _, element in ipairs(catalog.LootRollElements) do
    local x, y = rules[element.xKey], rules[element.yKey]
    assert(x.hidden and y.hidden and x.default == 0 and y.default == 0 and x.min == -200 and y.max == 200,
        "offset rules must be hidden, start at 0 and stay in range: " .. element.id)
    local size = rules[element.sizeKey]
    assert(size and not size.hidden and size.lootElement == element.id and size.default == 0 and size.min == 0
        and size.max == element.maxSize, "size rule must start automatic and belong to its element: " .. element.id)
end
local function Snapshot()
    local copy = {}
    for key, value in pairs(config) do copy[key] = value end
    return copy
end
local function Same(a, b)
    for key, value in pairs(a) do if b[key] ~= value then return false end end
    for key, value in pairs(b) do if a[key] ~= value then return false end end
    return true
end

local function RGB() return .1, .1, .1 end
local Suite = {
    Public = function() return true end,
    Finite = function(value) return type(value) == "number" and value == value end,
    Text = function(text) return text end,
    CreateFrame = function(_, _, parent) return Widget(parent, "Frame") end,
    CreateTexture = function(parent) return Widget(parent, "Texture") end,
    CreateFontString = function(parent) return Widget(parent, "FontString") end,
    ResolveFont = function() return "Fonts\\FRIZQT__.TTF" end,
    GlobalFontPath = function() return "Fonts\\FRIZQT__.TTF" end,
    RGB = RGB, QoLStyle = function() return {} end, QoLStyleText = function(region, _, _, size) region.fontSize = size end,
    QoLColor = function() end, PlaceEdges = function() end, Install = function() end,
    Config = function(id) assert(id == "lootRolls") return config end,
    Client = { isForever = false }, GlossMaterial = { Available = function() return true end },
    IsSecret = function() return false end, Number = function(value) return type(value) == "number" end,
    LootRollElements = catalog.LootRollElements,
}
assert(loadfile(root .. "/MSUF_Suite/Core/PreviewKit.lua"))("MSUF_Suite", Suite)
dofile(root .. "/tools/tests/suite_test_support.lua").IconSampling(root, Suite)
dofile(root .. "/tools/tests/suite_test_support.lua").QoLSquareShapes(Suite)
local qol = { NS = { AnchorPoints = { "CENTER" }, AnchorLabels = {} }, Suite = Suite, LootRollData = {} }
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Loot/LootRollList.lua"))("MSUF_Suite_QualityOfLife", qol)
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Loot/LootRollView.lua"))("MSUF_Suite_QualityOfLife", qol)
local loadedRuntime = false
C_AddOns = { LoadAddOn = function(name)
    assert(name == "MSUF_Suite_QualityOfLife" and not loadedRuntime)
    loadedRuntime = true
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Loot/LootRolls.lua"))("MSUF_Suite_QualityOfLife", qol)
end }

local combat, opened, tooltips, writes, profile = false, nil, {}, 0, 1
-- The host's X/Y bar, recorded: its deps are the preview's whole contract.
local barDeps
local SelectionBar = {
    Create = function(box, deps)
        barDeps = deps
        local bar = Widget(box)
        for _, key in ipairs({ "swatch", "label", "axisX", "axisY", "openButton", "resetButton" }) do bar[key] = Widget(bar) end
        bar.editX, bar.editY = Widget(bar, "EditBox"), Widget(bar, "EditBox")
        return bar
    end,
    Refresh = function() end,
    CycleHandle = function(box, backwards)
        local list, selected = barDeps.HandleList(), box._selectedHandle
        local index = 0
        for position, target in ipairs(list) do if target == selected then index = position end end
        index = backwards and (index <= 1 and #list or index - 1) or (index >= #list and 1 or index + 1)
        return barDeps.SelectHandle(nil, list[index])
    end,
}
local P = {
    S = Suite, PreviewConfig = Suite.Config, Suite = Suite, Gates = {}, Tr = function(text) return text end,
    Combat = function() return combat end,
    T = { colors = { accent = { 1, .8, .2 }, border = { .1, .1, .1 }, text = { 1, 1, 1 }, muted = { .6, .6, .6 } },
        -- Menu/Bridge.lua's scale and indent step (PreviewFields reads them).
        spacing = { hairline = 1, optical = 2, xs = 4, sm = 8, md = 12, lg = 16 }, indent = 16,
        Font = function(parent, _, text) local label = Widget(parent, "FontString") label.text = text return label end,
        Button = function(parent, label, width, height)
            local button = Widget(parent, "Button")
            button.label, button.width, button.height = label, width, height
            return button
        end },
    Text = function(parent, text) local label = Widget(parent, "FontString") label.text = text return label end,
    SetTranslatedText = function(label, text) label.text = text end,
    SetButtonText = function(button, text) button.label = text end,
    HM = { SkipHistoryCheckpoint = function(widget) widget.noHistory = true end,
        GetControlLabel = function() return nil end,
        SetCommandAction = function(widget, spec) widget.command = spec end,
        SetSearchTargetPrepare = function(widget, prepare) widget.prepare = prepare end,
        EditorSelectionBar = function(bar) bar.namesAnySelection = true end },
    -- The real setting rows, recorded: one control per rule, as W.SettingsRows makes them.
    RuleGrid = function(ctx, parent, page, id, list, y, width, _, section, _, _, editWhileOff)
        assert(ctx and page == "suite_qualityOfLife" and id == "lootRolls" and section and editWhileOff == true)
        local entries = {}
        for index, rule in ipairs(list) do
            local control = Widget(parent, "Slider")
            control.rule = rule
            entries[index] = { rule = rule, widget = control }
        end
        return y - 58 * #list, entries
    end,
    SetMany = function(id, values)
        assert(id == "lootRolls" and not combat, "profile write in combat")
        writes = writes + 1
        for key, value in pairs(values) do config[key] = value end
        return true
    end,
    ProfileGuard = function()
        local token = profile
        return function() return profile == token end
    end,
    M = { AddTooltip = function(widget, title, text) tooltips[widget] = { title, text } end,
        PreviewSelectionBar = SelectionBar,
        RegisterSearchWidget = function(widget, meta) widget.searchMeta = meta end,
        TrackRefresh = function(ctx, callback) ctx.refresh[#ctx.refresh + 1] = callback end,
        SearchBridge = { OpenSearchTarget = function(page, _, _, _, _, exact)
            assert(page == "suite_qualityOfLife")
            opened = exact.settingKey
            return true, true, true
        end } },
    Get = function(id, key) assert(id == "lootRolls") return config[key] end,
    Set = function(id, key, value)
        assert(id == "lootRolls" and not combat, "profile write in combat")
        writes = writes + 1
        config[key] = value
        return true
    end,
    -- The number fields under the X/Y bar (Menu/PreviewFields.lua on EditorSettingRows.NumberField), recorded.
    EditorSettingRows = { NumberField = function(_, row, data)
        row.box = Widget(row.frame, "EditBox")
        row.box.data = data
        function row.box:HasFocus() return false end
        return -26
    end, Changed = function() return false end, ResetButton = function(frame) return Widget(frame, "Button") end },
    -- The shared grips (Menu/PreviewResize.lua), recorded: the attached handle and its spec.
    PreviewResize = { New = function(opts)
        return { opts = opts,
            Attach = function(self, handle)
                self.handle, self.spec = handle, handle and opts.spec(handle) or nil
                return self.spec ~= nil
            end,
            Hide = function(self) self.handle, self.spec = nil, nil end }
    end },
    QoLView = { FindFeature = function(id) return { id = id } end,
        GetFeaturePage = function() return "suite_qualityOfLife" end,
        FeatureSectionId = function() return "suite_qualityOfLife_lootRolls" end },
    Meta = function(_, id, key) return { settingKey = "msufsuite." .. id .. "." .. key } end,
    catalog = catalog.SuiteCatalog,
    XPBarPreviewEditor = { Bind = function() error("XP editor bound to the loot preview") end },
}
for _, file in ipairs({ "Menu/PreviewCanvas.lua", "Menu/PreviewInteraction.lua", "Menu/PreviewGroup.lua", "Menu/PreviewMotion.lua",
    "Menu/PreviewFields.lua", "Pages/QualityOfLife/QoLPreviewFields.lua", "Pages/Loot/LootRollPreviewMove.lua",
    "Pages/Loot/LootRollPreviewProperties.lua", "Pages/Loot/LootRollPreviewEditor.lua", "Pages/QualityOfLife/QualityOfLifePreview.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Options/" .. file))("MSUF_Suite_Options", P)
end


local function Click(widget, mouse)
    return widget.scripts.OnClick(widget, mouse or "LeftButton")
end
local editor
local function Kit() return editor.kit end
local function Selects(target, message)
    opened = nil
    assert(target:IsShown(), message .. ": target hidden")
    Click(target)
    assert(Kit():Selected() == target and opened == nil, message .. ": a click did not select or navigated")
end

local before = Snapshot()
local ctx, page = { refresh = {} }, Widget(UIParent)
local bottom = P.BuildQoLIndicatorPreview(ctx, page, "lootRolls", 720, -42)
local ui = assert(ctx.qolIndicatorPreviews.lootRolls)
local view
editor, view = assert(ui.lootEditor, "loot preview has no editor"), assert(ui.stage.suiteLootRollPreview)
assert(view.viewCount == 3 and #editor.rows == 3, "sample rows did not get targets")
assert(not editor.chips and not editor.layerButtons and not editor.layers, "a preview-only layer rail is back")
for _, widget in ipairs(everyWidget) do
    local text = tostring(widget.text or "")
    assert(not text:find("Interactive preview", 1, true) and not text:find("Sample values", 1, true)
        and not text:find("Click an element", 1, true), "the preview still has a caption: " .. text)
end
assert(ui.stage.points[1][5] == -42 - 34, "the stage does not start under the test toolbar")
assert(editor.bar.noOpen and not editor.bar.openButton:IsShown(), "the X/Y bar still offers Open settings")
assert(editor.bar.resetButton.label == "Reset position", "the X/Y bar's reset does not say it resets the position (N9)")
assert(bottom < -42 - ui.height - editor.bar:GetHeight(), "the fields overlap the stage or the bar")
local test = assert(ui.testButton, "40-player test button is missing from the loot roll menu")
assert(test.enabled and not config.enabled and not ui.stage.suiteLootRollListTest,
    "sample list must load lazily and work without enabling loot rolls")
Click(test)
local sample = assert(ui.stage.suiteLootRollListTest).rollListPanel
assert(sample.frame:IsVisible() and not view.host:IsVisible() and test.label == "End loot roll test")
assert(sample.players.total == 40 and sample.players.range:GetText() == "6/40" and not sample.players.share)
for _ = 1, 8 do Click(sample.players.next) end
assert(sample.players.range:GetText() == "40/40" and not sample.players.next.enabled, "sample is scrollable to player 40")
Click(test)
assert(view.host:IsVisible() and not sample.frame:IsShown() and test.label == "Test loot rolls")
Click(test)
assert(sample.players.range:GetText() == "6/40" and sample == ui.stage.suiteLootRollListTest.rollListPanel,
    "the test reuses the panel and starts at the first participant")
ui.stage:Hide()
assert(not sample.frame:IsShown() and not ui.lootTest, "leaving the menu must stop the test")
ui.stage:Show()
assert(view.host:IsVisible() and writes == 0 and not config.enabled, "test changed the profile or the opt-in state")
Click(test)
combat, lockdown = true, true
Fire(ui.stage, "OnEvent", "PLAYER_REGEN_DISABLED")
assert(not test.enabled and not sample.frame:IsShown(), "combat must close the test and disable its button")
combat, lockdown = false, false
Fire(ui.stage, "OnEvent", "PLAYER_REGEN_ENABLED")
assert(test.enabled and view.host:IsVisible(), "leaving combat must restore the ordinary preview and its test button")

-- Every painted element is a target: a click selects it (no navigation, no
-- caption tooltip) and its size fields follow; the rows select the window.
local first, last = editor.rows[1], editor.rows[3]
local function SizeShown()
    local shown
    for id, body in pairs(editor.sizeViews) do
        if body:IsShown() then
            assert(not shown, "two size sets shown at once")
            shown = id
        end
    end
    return shown
end
assert(SizeShown() == "rows", "the size fields do not start on the window")
Selects(first.rows, "row background")
assert(SizeShown() == "rows" and editor.grips.spec and editor.grips.spec.mode == "wh", "the rows lack window grips")
Selects(first.icon, "item icon")
assert(SizeShown() == "icon" and editor.grips.spec.mode == "uniform", "the icon lacks its size")
Selects(first.name, "item name")
Selects(first.details, "item details")
Selects(first.timer, "countdown bar")
Selects(first.remaining, "countdown seconds")
assert(SizeShown() == "remaining", "the remaining time lacks its size")
assert(not first.result:IsShown(), "an open roll showed a result target")
Selects(last.result, "result text")
assert(not last.timer:IsShown() and not last.buttons[1]:IsShown(), "finished roll kept roll targets")
local counted = 0
for slot, action in ipairs(view.rows[1].actions) do
    local shown = action.button:IsShown()
    assert(first.buttons[slot]:IsShown() == shown, "button target does not follow its button")
    if shown then
        Selects(first.buttons[slot], "roll button")
        if action.count:IsShown() then
            counted = counted + 1
            Selects(first.counts[slot], "roll count")
            assert(SizeShown() == "buttons" and first.counts[slot]:GetFrameLevel() > first.buttons[slot]:GetFrameLevel())
        end
    end
end
assert(counted == 3, "sample Need, Greed and Pass counts lack targets")
assert(first.buttons[5]:GetFrameLevel() > first.rows:GetFrameLevel(), "targets are stacked wrongly")
assert(tooltips[first.name] == nil and tooltips[first.rows] == nil, "a target still shows a caption tooltip")
assert(Same(before, config), "a click wrote to the profile")
editor.kit:Release()

-- Only what is on: the painter's own switches decide; nothing preview-only.
local row = view.rows[1]
config.showCounts = false
ui.Paint()
assert(not row.actions[1].count:IsShown() and not first.counts[1]:IsShown(), "hidden roll counts kept a target")
config.showItemLevel, config.showBind = false, false
ui.Paint()
assert(not first.details:IsShown(), "empty details kept a target")
config.showCounts, config.showItemLevel, config.showBind = true, true, true
ui.Paint()
assert(first.counts[1]:IsShown() and first.details:IsShown() and Same(before, config))

-- Hover outlines the element; leaving clears it.
Fire(first.name, "OnEnter")
assert(first.name._suitePreviewSelectionEdges.selected, "hover did not outline")
first.icon:Hide()
Fire(first.name, "OnLeave")
assert(not first.name._suitePreviewSelectionEdges.selected, "hover outline stayed")
ui.Paint()

-- Warm paints allocate nothing; fewer rows drop their targets.
local warm = created
ui.Paint()
ui.Paint()
assert(created == warm, "warm paint created frames")
config.maxRows = 2
ui.Paint()
assert(view.viewCount == 2 and not last.rows:IsShown() and not last.result:IsShown(), "unpainted row kept targets")
config.maxRows = 6
ui.Paint()
assert(last.rows:IsShown() and last.result:IsShown())

-- Moving: a drag follows in every row and writes once, on release.
local rows = view.rows
local function NameAt(index) return rows[index].name.points[1][4], rows[index].name.points[1][5] end
local start = {}
for index = 1, 3 do start[index] = { NameAt(index) } end
local writesBefore = writes
cursorX, cursorY, mouseDown = 100, 100, true
Fire(first.name, "OnMouseDown", "LeftButton")
assert(editor.kit:Selected() == first.name and editor.claim, "press did not select and claim the name")
assert(ui.stage.keyboard == true, "selection did not take the arrow and Tab keys")
cursorX, cursorY = 112, 93
Fire(first.name, "OnUpdate")
for index = 1, 3 do
    local x, y = NameAt(index)
    assert(x == start[index][1] + 12 and y == start[index][2] - 7, "row " .. index .. " name did not follow the drag")
end
assert(writes == writesBefore and config.nameOffsetX == 0, "a drag wrote before release")
assert(rows[2].name.points[1][4] and editor.rows[2].name._suitePreviewSelectionEdges.selected,
    "the selected element is not outlined in every row")
mouseDown = false
Fire(first.name, "OnMouseUp", "LeftButton")
opened = nil
Click(first.name)
assert(writes == writesBefore + 1 and config.nameOffsetX == 12 and config.nameOffsetY == -7, "release did not write once")
assert(opened == nil and editor.claim == nil, "a finished drag navigated or kept its claim")
assert(NameAt(2) == start[2][1] + 12, "the repaint lost the moved name")
assert(editor.kit:Arrow(1, 0) and config.nameOffsetX == 13 and config.nameOffsetY == -7, "arrow did not nudge")
-- A drag into another profile than its own never commits.
cursorX, cursorY, mouseDown = 0, 0, true
Fire(first.icon, "OnMouseDown", "LeftButton")
cursorX = 20
Fire(first.icon, "OnUpdate")
profile = profile + 1
mouseDown = false
Fire(first.icon, "OnMouseUp", "LeftButton")
assert(config.iconOffsetX == 0 and editor.claim == nil, "a drag committed into a profile it did not begin in")

-- The X/Y bar: one entry per element, clamped writes, reset, no stray commit.
assert(editor.bar and barDeps and not barDeps.OpenSettings, "no X/Y bar, or it still opens settings")
local names = {}
for index, target in ipairs(barDeps.HandleList()) do names[index] = target._label end
assert(table.concat(names, ",") == "Icon,Name,Details,Result,Remaining time,Timer bar,Buttons", table.concat(names, ","))
assert(barDeps.WriteOffsets(ui.stage, first.details, 999, -4) and config.detailsOffsetX == 200
    and config.detailsOffsetY == -4, "bar write was not clamped to the rule")
assert(barDeps.ResetOffsets(ui.stage, first.details) and config.detailsOffsetX == 0 and config.detailsOffsetY == 0)
assert(barDeps.WriteOffsets(ui.stage, first.rows, 4, 4) == false and not barDeps.IsPlaced(first.rows), "rows moved")
assert(editor.bar.namesAnySelection, "the bar does not name the selected rows, which have no X/Y")
assert(barDeps.ReadOffsets(ui.stage, first.name) == 13)
editor.kit:Select(first.name)
local typedFor
function editor.bar.editX:ClearFocus()
    typedFor = editor.kit:Selected()
    focus = nil
end
focus = editor.bar.editX
editor.kit:Select(first.icon)
assert(typedFor == first.name and editor.kit:Selected() == first.icon, "typed X/Y text went to the new selection")
assert(ui.stage.scripts.OnKeyDown(ui.stage, "TAB") and editor.kit:Selected().element.id == "name", "Tab did not cycle")
assert(not ui.stage.scripts.OnKeyDown(ui.stage, "ESCAPE") and ui.stage.propagate and editor.kit:Selected() == nil,
    "Escape must release the loot selection and reach the settings window")
barDeps.ResetOffsets(ui.stage, first.name)
assert(config.nameOffsetX == 0 and Same(before, config), "offsets did not return to the defaults")

-- Sizes: grips and exact fields, never a grid row (owner rule 3).
local Properties = P.LootRollPreviewProperties
local gridKeys, all = {}, {}
for _, rule in pairs(rules) do all[#all + 1] = rule end
for _, rule in ipairs(Properties.GridRules(all)) do gridKeys[rule.key] = true end
for _, key in ipairs({ "nameSize", "buttonsSize", "width", "rowHeight", "fontSize" }) do
    assert(not gridKeys[key], key .. " is still a grid row")
    assert(editor.sizeBoxes[key] and editor.sizeBoxes[key].searchMeta.settingKey == "msufsuite.lootRolls." .. key,
        key .. " has no searchable exact field")
end
assert(gridKeys.rowGap and gridKeys.showCounts and gridKeys.look, "the settings grid lost its own rules")
editor.kit:Select(first.name)
local nameSpec = editor.grips.spec
assert(nameSpec.read() == 12, "an automatic name size must start from the drawn font size")
assert(nameSpec.clamp(99) == 30 and nameSpec.write(18) and config.nameSize == 18, "the name grip did not write in range")
ui.Paint()
assert(view.rows[1].name.fontSize == 18 and view.rows[3].name.fontSize == 18, "the name size did not reach the preview")
assert(editor.sizeBoxes.nameSize.data.get() == 18, "the exact field does not read the size")
editor.sizeBoxes.nameSize.data.set(0)
editor.kit:Select(first.rows)
local window = editor.grips.spec
local w, h, limit = window.clamp(700, 61)
assert(w == 600 and h == 61 and limit and window.write(w, h) and config.width == 600 and config.rowHeight == 61,
    "the window grips did not write width and row height")
config.width, config.rowHeight = 380, 58
ui.Paint()
editor.kit:Release()
assert(editor.sizeBoxes.timerSize.prepare() and editor.kit:Selected() == first.timer and SizeShown() == "timer",
    "search did not select the found element and show its size")
editor.kit:Release()
assert(Same(before, config), "sizes did not return to the defaults")

-- Live countdown: one driver, only while shown and out of combat.
local motion = assert(editor.motion, "no preview driver")
assert(motion.armed and motion.frame.scripts.OnUpdate, "the countdown does not run")
for _, widget in ipairs(everyWidget) do
    assert(widget.scripts.OnUpdate == nil or widget == motion.frame, "a preview frame kept an OnUpdate script outside a drag")
end
now = now + 5
motion.frame.scripts.OnUpdate(motion.frame, .2)
local remaining = view.rows[1].remaining:GetText()
now = now + 3
motion.frame.scripts.OnUpdate(motion.frame, .2)
assert(tonumber(view.rows[1].remaining:GetText()) == tonumber(remaining) - 3, "the countdown did not tick down")
now = now + 60
motion.frame.scripts.OnUpdate(motion.frame, .2)
assert(tonumber(view.rows[1].remaining:GetText()) == 42, "the finished countdown did not start again")

-- Combat: the edge event (before the lockdown) drops the drag, the selection,
-- the keys and the driver; during the lockdown nothing shows and no keyboard call runs.
cursorX, cursorY, mouseDown = 0, 0, true
Fire(first.remaining, "OnMouseDown", "LeftButton")
cursorX = 30
Fire(first.remaining, "OnUpdate")
writesBefore = writes
combat = true
ui.stage.scripts.OnEvent(ui.stage, "PLAYER_REGEN_DISABLED")
for _, hook in ipairs(ui.stage.hooks.OnEvent) do hook(ui.stage, "PLAYER_REGEN_DISABLED") end
Fire(motion.frame, "OnEvent", "PLAYER_REGEN_DISABLED")
assert(editor.kit:Selected() == nil and editor.kit.drag == nil and editor.claim == nil and ui.stage.keyboard == false,
    "the combat edge kept the selection, drag or keys")
assert(not motion.armed and motion.frame.scripts.OnUpdate == nil, "the countdown ran in combat")
assert(not first.name:IsShown() and not first.buttons[1]:IsShown() and writes == writesBefore, "targets shown in combat")
assert(editor.grips.spec == nil, "grips shown in combat")
lockdown, mouseDown = true, false
ui.Paint()
assert(not editor.kit:Arrow(1, 0) and barDeps.SelectHandle(nil, first.name) == false, "moved in combat")
page:Hide()
page:Show()
ui.Paint()
lockdown, combat = false, false
ui.Paint()
assert(first.name:IsShown() and config.remainingOffsetX == 0, "targets did not return after combat")
assert(motion.armed, "the countdown did not resume after combat")

-- A hidden page never selects, moves or animates.
page:Hide()
opened = nil
Click(first.name)
assert(opened == nil and not motion.armed, "hidden preview navigated or animated")
assert(Same(before, config) and loadedRuntime and not config.enabled)
for _, widget in ipairs(everyWidget) do
    assert(widget.scripts.OnUpdate == nil, "a preview frame kept an OnUpdate script")
end
print("loot roll preview editor: true preview, selecting targets, sizes, moving, live countdown and lifecycle OK")
