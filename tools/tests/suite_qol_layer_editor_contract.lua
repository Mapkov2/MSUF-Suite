-- The shared Quality of Life layer editor (MSUF_Suite_Options/Pages/
-- QoLLayerEditor.lua) for battle resurrection and the minimal loot window:
-- battle resurrection keeps its rail (it toggles <key>Shown) and edits each
-- layer's exact X/Y and the display's screen position in searchable fields
-- under it (no grid row); the loot window
-- has the current preview UX (owner 2026-12-01): no rail, the profile decides
-- what is drawn, a click selects the layer and its settings tab follows, sizes
-- are grips and fields under the X/Y bar (never a grid row). Targets cover the
-- runtime's regions with the background behind, a drag writes clamped offsets
-- and moves the drawing live, a fixed layer only selects, release hands the
-- stage back; the page lists layer sections after the feature's own, and
-- search routes a layer setting to its layer.
local root = assert(arg[1], "repository root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

local Widget = {}
Widget.__index = Widget
local function New(parent)
    return setmetatable({ parent = parent, shown = true, level = parent and parent.level + 1 or 1, scale = 1 }, Widget)
end
function Widget:GetParent() return self.parent end
function Widget:SetFrameLevel(level) self.level = level end
function Widget:GetFrameLevel() return self.level end
function Widget:Hide() self.shown = false end
function Widget:Show() self.shown = true end
function Widget:SetShown(value) self.shown = value == true end
function Widget:IsShown() return self.shown end
function Widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Widget:SetParent(parent) self.parent = parent end
function Widget:SetScript(event, callback)
    self.scripts = self.scripts or {}
    self.scripts[event] = callback
end
function Widget:HookScript(event, callback)
    local previous = self.scripts and self.scripts[event]
    self:SetScript(event, function(...)
        if previous then previous(...) end
        callback(...)
    end)
end
function Widget:ClearFocus() self.scripts.OnEditFocusLost(self) end
function Widget:ClearAllPoints() self.all = nil end
function Widget:SetAllPoints(region) self.all = region end
function Widget:SetPoint() end
function Widget:SetWidth(width) self.width = width end
function Widget:SetSize(width, height) self.width = width self:SetHeight(height) end
function Widget:RegisterEvent() end
function Widget:UnregisterEvent() end
function Widget:SetHeight(height)
    if self.height == height then return end
    self.height = height
    if self.scripts and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self) end
end
function Widget:GetHeight() return self.height or 20 end
function Widget:SetBackdrop() end
function Widget:SetBackdropColor() end
function Widget:SetJustifyH() end
function Widget:SetWordWrap() end
function Widget:SetBackdropBorderColor() end
function Widget:GetEffectiveScale() return self.scale end
function Widget:GetScale() return self.scale end
function Widget:SetScale(scale) self.scale = scale end
function Widget:GetCenter() return 100, 100 end
function Widget:GetWidth() return 120 end
function Widget:GetRect() return 60, 80, 80, 40 end
function Widget:GetStringHeight() return 14 end
CreateFrame = function(_, _, parent) return New(parent) end

------------------------------------------------------------------ catalog
local catalogNS = { Client = { isForever = false }, Text = function(text) return text end }
for _, file in ipairs({ "Presets", "SuiteCatalog", "Catalog/QualityOfLife", "Catalog/QualityOfLifeIndicators", "Catalog/LootWindow" }) do
    assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))("MSUF_Suite", catalogNS)
end
local catalog = catalogNS.SuiteCatalog
local profile = { lootWindow = {}, battleRes = {} }
for id, values in pairs(profile) do
    for key, rule in pairs(catalog[id].rules) do values[key] = rule.default end
end

------------------------------------------------------------------ menu stubs
local moved, hidden, writes, sets = {}, {}, {}, {}
local controllers = {}
local combat, profileEpoch = false, 0
local P = { catalog = catalog, T = { colors = { border = { 0, 0, 0, 1 }, text = { 1, 1, 1 } } }, HM = {}, M = {} }
-- Menu/Bridge.lua's scale and indent step (PreviewFields reads them).
P.T.spacing, P.T.indent = { hairline = 1, optical = 2, xs = 4, sm = 8, md = 12, lg = 16 }, 16
P.T.Font = function(parent) return New(parent) end
P.EditorTargets = {}
P.Tr = function(text) return text end
P.W = { SwitchAt = function(panel, name) return New(panel) end }
P.M.BindBoolWidget = function(_, toggle, get, set) toggle.get, toggle.set = get, set end
P.RuleEnabled = function() return not combat end
P.GateControls = function() end
P.S = {
    MoveLootWindowPreviewLayer = function(_, key, x, y) moved[#moved + 1] = { "lootWindow", key, x, y } end,
    MoveBattleResPreviewLayer = function(_, key, x, y) moved[#moved + 1] = { "battleRes", key, x, y } end,
    HideLootWindowPreview = function(stage) hidden[#hidden + 1] = stage end,
    HideBattleResPreview = function(stage) hidden[#hidden + 1] = stage end,
    Config = function(id) return profile[id] end,
}
P.HM.SkipHistoryCheckpoint = function() end
P.HM.SetSearchTargetPrepare = function(widget, prepare) widget.prepare = prepare end
P.M.RegisterSearchWidget = function(widget, meta) widget.searchMeta = meta end
P.Meta = function(_, id, key) return { settingKey = "msufsuite." .. id .. "." .. key } end
P.QoLView = {
    FindFeature = function(id) return { id = id, reveal = function() return true end } end,
    GetFeaturePage = function() return "suite_qualityOfLife" end,
    FeatureSectionId = function() return "section" end,
}
-- The number fields under the X/Y bar (Menu/PreviewFields.lua on EditorSettingRows.NumberField), recorded.
P.EditorSettingRows = { NumberField = function(_, row, data)
    row.box = New(row.frame)
    row.box.data = data
    return -26
end, Changed = function() return false end, ResetButton = function(frame) return New(frame) end }
-- What the shared fields draw besides the number field (Menu/PreviewFields.lua): marks, reset, flash.
Widget.CreateTexture = Widget.CreateTexture or function(self) return New(self) end
Widget.HasFocus = Widget.HasFocus or function() return false end
for _, name in ipairs({ "SetColorTexture", "SetAlpha", "SetText", "SetWordWrap" }) do Widget[name] = Widget[name] or function() end end
P.Suite, P.M.TrackRefresh, P.M.AddTooltip = {}, function() end, function() end
P.T.colors.accent = { 1, 1, 1 }
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewFields.lua"))("MSUF_Suite_Options", P)
-- The shared grips (Menu/PreviewResize.lua), recorded: the attached handle and its spec.
P.PreviewResize = { New = function(opts)
    return { opts = opts,
        Attach = function(self, handle)
            self.handle, self.spec = handle, handle and opts.spec(handle) or nil
            return self.spec ~= nil
        end,
        Hide = function(self) self.hidden = true self.handle, self.spec = nil, nil end }
end }
P.Combat = function() return combat end
P.ProfileGuard = function()
    local epoch = profileEpoch
    return function() return epoch == profileEpoch and not combat end
end
P.Get = function(id, key) return profile[id][key] end
P.Set = function(id, key, value)
    sets[#sets + 1] = { id, key, value }
    profile[id][key] = value
    return true
end
P.SetMany = function(id, values)
    writes[#writes + 1] = values
    for key, value in pairs(values) do profile[id][key] = value end
    return true
end
P.Text = function(parent) return New(parent) end
P.SectionRules = function(id, section, filter)
    local rules = {}
    for _, rule in pairs(catalog[id].rules) do
        if rule.section == section and (not filter or filter(rule)) then rules[#rules + 1] = rule end
    end
    return rules
end
P.RuleRow = function(_, id, rule)
    return {
        get = function() return P.Get(id, rule.key) end,
        set = function(value) P.Set(id, rule.key, value) end,
    }
end
local grids = {}
P.RuleGrid = function(_, panel, page, id, rules, top, _, _, _, _, built)
    rules = built and built.pending or rules
    local shown, entries = {}, {}
    for _, rule in ipairs(rules) do
        if not rule.hidden then
            shown[#shown + 1] = rule
            entries[#entries + 1] = { rule = rule, widget = New(panel) }
        end
    end
    grids[#grids + 1] = { id = id, rules = shown, page = page }
    return top - 40 * #shown, entries
end
local strips = {}
P.MenuWorkspace = {
    WrappingTabs = function(picker, values, choose)
        local row = New(picker.header)
        row:SetHeight(26)
        strips[#strips + 1] = { picker = picker, values = values, choose = choose }
        return row, choose
    end,
}
P.M.PreviewSelectionBar = {
    Create = function(stage, deps)
        stage.deps = deps
        local bar = New(stage)
        bar.editX, bar.editY = New(bar), New(bar)
        return bar
    end,
    Refresh = function(stage) stage.refreshed = true end,
}
P.PreviewInteraction = {
    Outline = function(handle, on) if handle then handle.outlined = on end end,
    DropOpenSettings = function(bar) bar.noOpen = true return bar end,
    LayoutSelectionBar = function(bar, width) bar:SetWidth(width) end,
    BuildLayerRail = function(owner, _, specs, toggle, open)
        owner.chips, owner.layerButtons, owner.toggle, owner.open = New(), {}, toggle, open
        for index, spec in ipairs(specs) do owner.layerButtons[index] = { key = spec[1] } end
    end,
    LayoutLayerRail = function() end,
    RefreshLayerRail = function(owner) owner.refreshed = (owner.refreshed or 0) + 1 end,
    Handles = function(_, opts)
        local controller = { entries = {} }
        function controller:Add(key, target, read, write, info)
            local entry = { target = target, read = read, write = write, info = info }
            self.entries[key], self.entries[target] = entry, entry
        end
        function controller:Select(target)
            self.selected = target
            opts.select(target)
        end
        function controller:Nudge(dx, dy)
            local entry = self.entries[self.selected]
            local x, y = entry.read()
            return entry.write(x + dx, y + dy)
        end
        function controller:Selected() return self.selected end
        function controller:Release()
            self.released = true
            self:Select(nil)
        end
        controllers[#controllers + 1] = controller
        return controller
    end,
}
P.Suite = P.Suite or {}
P.Suite.HostBridge = { RegisterSearchTargetResolver = function() end }
P.Suite.FontRendering = { SLUG = 3 }
P.RuleRows = function(page, id, rules)
    local built = { pending = {}, rows = {} }
    for _, rule in ipairs(rules) do
        if not rule.hidden then
            built.pending[#built.pending + 1] = rule
            built.rows[#built.rows + 1] = P.RuleRow(page, id, rule)
        end
    end
    return built
end
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewGroup.lua"))("MSUF_Suite_Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/DropdownPreview.lua"))("MSUF_Suite_Options", P)
for _, file in ipairs({ "QoLPreviewColumns", "QoLPreviewFields", "QoLLayerEditor", "BattleResEditor", "LootWindowFeedPreview", "LootWindowEditor" }) do
    assert(loadfile(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_Options/Pages", file) .. ".lua"))("MSUF_Suite_Options", P)
end

------------------------------------------------------------------ loot window editor
local editor = P.LootWindowEditor
Check(editor.view == "suiteLootWindowPreview" and P.BattleResEditor.view == "suiteBattleResPreview",
    "each editor must name its runtime view")
Check(P.QoLLayerSection("lootWindow", "loot_window_icon")[1] == "icon" and not P.QoLLayerSection("lootWindow", "loot_feed")
    and P.QoLLayerSection("battleRes", "battle_res_timer"), "layer sections are not recognized")
local stage = New()
local ui = { stage = stage, targets = {}, width = 300, height = 190, ctx = {}, paints = 0 }
ui.Paint = function()
    ui.paints = ui.paints + 1
    ui.drawConfig = editor.PreviewConfig(ui, profile.lootWindow)
end
ui.OpenTarget = function(key) ui.opened = key end
local railBottom = editor.BuildRail(ui, New(), -20, 300)
Check(ui.offsetBar and railBottom < -48 and ui.offsetBar.width == 300, "the loot preview must reserve space for the host X/Y bar")
Check(not ui.chips and not ui.layerButtons and not ui.previewLayers and ui.offsetBar.noOpen,
    "the loot preview must have no layer rail and no Open settings button")
local IN_PREVIEW = { width = true, rowHeight = true, iconSize = true, nameSize = true, subtitleSize = true, countSize = true }
for key in pairs(IN_PREVIEW) do
    Check(ui.sizeBoxes[key] and ui.sizeBoxes[key].searchMeta.settingKey == "msufsuite.lootWindow." .. key
        and ui.sizeBoxes[key].prepare, key .. " needs one searchable exact field under the preview")
end
Check(ui.sizeShown == "window" and ui.sizeViews.window.shown and not ui.sizeViews.icon.shown,
    "the window's sizes must show first, one set at a time")
local controls, resized = {}, {}
Check(editor.BuildSettings ~= nil, "the loot editor must organize settings into submenus")
local bottom = editor.BuildSettings(ui, New(), -100, 300, "suite_qualityOfLife", "section", function(entries, prepare)
    for _, entry in ipairs(entries) do
        controls[entry.rule.key] = { widget = entry.widget, label = entry.rule.label, prepare = prepare }
    end
end, function() return -38 end, function(position) resized[#resized + 1] = position end)
Check(bottom < -100 and #grids == 10 and #strips == 2, "the loot editor must build one group per submenu")
for _, grid in ipairs(grids) do
    for _, rule in ipairs(grid.rules) do
        Check(not rule.key:match("[XY]$"), "an X/Y rule is visible below the preview: " .. rule.key)
        Check(not IN_PREVIEW[rule.key], "a size the preview edits is still a grid row: " .. rule.key)
    end
end
local general, settings = strips[1], strips[2]
Check(settings.picker.selected == "general" and general.picker.selected == "appearance"
    and #settings.values == 5 and #general.values == 3, "General and its appearance submenu must open first")
Check(controls.look.widget:IsVisible() and not controls.feedFadeOut.widget:IsVisible(), "only the active submenu should be visible")
controls.feedFadeOut.prepare()
Check(general.picker.selected == "feed" and controls.feedFadeOut.widget:IsVisible() and not controls.look.widget:IsVisible(),
    "search must reveal the feed submenu")
controls.fadeIn.prepare()
Check(general.picker.selected == "window" and controls.fadeIn.widget:IsVisible(), "window settings must have their own submenu")
controls.nameQuality.prepare()
Check(settings.picker.selected == "name" and controls.nameQuality.widget:IsVisible() and not controls.fadeIn.widget:IsVisible()
    and #resized > 0 and resized[#resized] > bottom, "a layer tab must expose and size only its own settings")
for _, layer in ipairs(editor.layers) do
    local control = controls[layer[1] .. "Shown"]
    Check(control.widget.set ~= nil and control.label == layer[2], "each element needs its own named live visibility switch")
end
controls.iconShown.widget.set(false)
Check(profile.lootWindow.iconShown == false and not editor.PreviewConfig(ui, profile.lootWindow).iconShown,
    "the switch in settings must change the saved visibility")
Check(editor.PreviewConfig(ui, profile.lootWindow) == profile.lootWindow and #sets == 1,
    "the preview draws exactly the profile: no preview-only visibility")
controls.iconShown.widget.set(true)

-- Targets cover the drawing: background behind, the element layers above.
local host = New()
local view = { panel = New(host), bounds = {}, host = host, shownCount = 3 }
for _, key in ipairs({ "icon", "name", "subtitle", "count" }) do view.bounds[key] = New(host) end
view.bounds.count.shown = false
stage.suiteLootWindowPreview = view
editor.Bind(ui, host, view, editor.PreviewConfig(ui, profile.lootWindow))
local moves = controllers[1].entries
profile.lootWindow.window = false
editor.Bind(ui, host, view, profile.lootWindow)
Check(not host.shown and not ui.windowTarget.shown, "with Blizzard's loot window kept the preview drew the window")
profile.lootWindow.window = true
host:Show()
editor.Bind(ui, host, view, profile.lootWindow)
Check(ui.windowTarget and ui.windowTarget.shown and ui.windowTarget.all == host and moves.window and moves.window.write == nil
    and ui.windowTarget.level < ui.targets.background.level, "the window's empty space must select the whole window")
-- A click selects: its settings tab follows, its fields show, the grips attach.
ui.moves:Select(ui.targets.background)
Check(settings.picker.selected == "general" and general.picker.selected == "appearance"
    and controls.backgroundShown.widget:IsVisible() and ui.sizeShown == "window", "selecting the background must reveal Appearance")
ui.moves:Select(ui.windowTarget)
Check(general.picker.selected == "window" and ui.grips.spec and ui.grips.spec.mode == "wh",
    "selecting the window must reveal its settings and its width and row height grips")
local windowSpec = ui.grips.spec
local width, height = windowSpec.read()
local w2, h2 = windowSpec.clamp(width + 21, height + 3 * 4 + 1)
Check(w2 == profile.lootWindow.width + 20 and h2 == height + 12 and windowSpec.write(w2, h2)
    and profile.lootWindow.rowHeight == 36 and profile.lootWindow.width == 260, "the window grips must write width and row height")
ui.moves:Select(ui.targets.subtitle)
Check(settings.picker.selected == "subtitle" and ui.sizeShown == "subtitle" and ui.grips.spec.mode == "uniform",
    "selecting an element must show its tab, its size field and its grips")
Check(ui.grips.spec.read() == profile.lootWindow.subtitleSize and ui.grips.spec.clamp(99) == 20
    and ui.grips.spec.write(12) and profile.lootWindow.subtitleSize == 12, "an element grip must edit its size in range")
ui.sizeBoxes.iconSize.prepare()
Check(ui.moves:Selected() == ui.targets.icon and ui.sizeShown == "icon" and settings.picker.selected == "icon",
    "search must select the found size's element")
ui.moves:Select(nil)
Check(ui.targets.background.all == view.panel and ui.targets.icon.all == view.bounds.icon and not ui.targets.count.shown,
    "targets must cover the painted regions")
Check(ui.targets.background.level < ui.targets.icon.level and ui.targets.icon.level < ui.targets.count.level,
    "the background must lie behind the elements")
Check(moves.background.write == nil and moves.background.info.follow == nil, "the fixed background must only select")
Check(ui.layers.background == false and ui.layers.subtitle == true, "the layer state does not reflect the profile")
moves.icon.info.follow(nil, 6, -3)
Check(moved[1][1] == "lootWindow" and moved[1][2] == "icon" and moved[1][3] == 6 and moved[1][4] == -3,
    "a drag must move the drawing live")
Check(moves.icon.write(500.4, -2.6) and profile.lootWindow.iconX == 120 and profile.lootWindow.iconY == -3,
    "a drag must write clamped, rounded offsets")
-- Writes so far: the window grip above and this drag.
Check(moves.icon.write(500, -3) == false and #writes == 2, "an unchanged position must not write")
local deps = stage.deps
ui.moves:Select(ui.targets.icon)
local x, y = deps.ReadOffsets(stage, ui.targets.icon)
Check(ui.moves:Selected() == ui.targets.icon and deps.IsPlaced(ui.targets.icon) and x == 120 and y == -3,
    "the preview bar must follow a selected layer and read its stored offsets")
Check(not deps.IsPlaced(ui.targets.background) and not deps.IsPlaced(ui.targets.count),
    "fixed and hidden layers must not expose editable coordinates")
Check(deps.WriteOffsets(stage, ui.targets.icon, 11, -7) and deps.NudgeDelta(stage, 1, -1)
    and profile.lootWindow.iconX == 12 and profile.lootWindow.iconY == -8, "exact fields and nudge must move the same layer")
local dx, dy = deps.DefaultOffsets(stage, ui.targets.icon)
Check(dx == 0 and dy == 0, "reset must use the layer defaults")
local input = ui.offsetBar.editX
input.scripts.OnEditFocusGained(input)
profileEpoch = profileEpoch + 1
Check(not deps.WriteOffsets(stage, ui.targets.icon, 30, 20), "an edit begun on an old profile must not write")
ui.moves:Select(ui.targets.subtitle)
Check(ui.offsetEdit == nil and ui.moves:Selected() == ui.targets.subtitle, "switching layers must clear the old input focus")
combat = true
Check(not deps.WriteOffsets(stage, ui.targets.subtitle, 10, 10), "combat must refuse exact position changes")
combat = false
editor.Release(ui)
Check(controllers[1].released and hidden[1] == stage and ui.grips.hidden, "release must hand the stage back")


------------------------------------------------------------------ loot feed in the preview
-- LootWindowFeedPreview.lua: while the feed is on, sample loot arrives, expires
-- and loops through one throttled driver (the real Menu/PreviewMotion.lua),
-- drawing only when the listed entries change; combat and a hidden stage stop it.
local now = 0
GetTime = function() return now end
local feedDraws, trial = {}, nil
P.PreviewConfig = function(id) return trial or P.S.Config(id) end
P.S.LootFeedPreviewSamples = function() return { { name = "a" }, { name = "b" }, { name = "c" } } end
P.S.DrawLootFeedPreview = function(feedStage, config, entries, mode)
    feedDraws[#feedDraws + 1] = { count = #entries, mode = mode, config = config }
    feedStage.feedHost = feedStage.feedHost or New(feedStage)
    return feedStage.feedHost
end
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewMotion.lua"))("MSUF_Suite_Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Loot/LootWindowFeedPreview.lua"))("MSUF_Suite_Options", P)
local feedUI = { stage = New(), width = 400, height = 190, viewport = { scale = 1 },
    moves = P.PreviewInteraction.Handles(nil, { select = function() end }) }
profile.lootWindow.feed, profile.lootWindow.feedSeconds, profile.lootWindow.feedFadeOut = true, 6, .25
P.LootWindowFeedPreview.Paint(feedUI, { host = New(feedUI.stage) })
local motion = feedUI.feedMotion
Check(#feedDraws == 1 and feedDraws[1].mode == "layout" and feedDraws[1].count == 1 and motion and motion.armed
    and feedUI.feedTarget and feedUI.moves.entries.feed and feedUI.moves.entries.feed.write == nil,
    "the feed must draw its first sample loot, run its driver and select without moving")
local function Tick(at)
    now = at
    motion.frame.scripts.OnUpdate(motion.frame, .2)
end
Tick(1)
Check(#feedDraws == 2 and feedDraws[2].mode == "step" and feedDraws[2].count == 2, "the next loot did not arrive")
Tick(1.05)
Check(#feedDraws == 2, "an unchanged feed must not draw again")
Tick(7)
Check(feedDraws[#feedDraws].count == 1, "expired loot stayed in the feed")
Tick(8)
Check(feedDraws[#feedDraws].count == 0, "the feed did not empty")
Tick(9.4)
Check(feedDraws[#feedDraws].count == 1, "the feed loop did not start again")
for _, growth in ipairs({ 1, 2 }) do
    trial = setmetatable({ feedGrowth = growth }, { __index = profile.lootWindow })
    P.LootWindowFeedPreview.Paint(feedUI, { host = New(feedUI.stage) })
    Check(feedDraws[#feedDraws].config == trial and feedDraws[#feedDraws].count == 1, "loot feed ignored hover or lost the loop")
end
Tick(10.3)
Check(feedDraws[#feedDraws].config == trial and feedDraws[#feedDraws].count == 2, "feed step reset the hover")
trial = nil
P.LootWindowFeedPreview.Paint(feedUI, { host = New(feedUI.stage) })
Check(feedDraws[#feedDraws].config == profile.lootWindow, "feed did not restore on cancel")
combat = true
motion.frame.scripts.OnEvent(motion.frame, "PLAYER_REGEN_DISABLED")
Check(not motion.armed and motion.frame.scripts.OnUpdate == nil, "the feed animated in combat")
combat = false
motion.frame.scripts.OnEvent(motion.frame, "PLAYER_REGEN_ENABLED")
Check(motion.armed, "the feed did not resume after combat")
profile.lootWindow.feed = false
local draws = #feedDraws
P.LootWindowFeedPreview.Paint(feedUI, { host = New(feedUI.stage) })
Tick(10)
Check(#feedDraws == draws and not motion.armed and not feedUI.feedTarget.shown, "a feed that is off must not draw")
profile.lootWindow.feed = true

------------------------------------------------------------------ battle resurrection parity
local battleUI = { stage = New(), targets = {}, width = 300, height = 190, ctx = {}, Paint = function() end }
P.BattleResEditor.BuildRail(battleUI, New(), -20, 300)
Check(battleUI.selectedLayer == "background" and not battleUI.offsetBar, "battle resurrection must retain its existing editor")
-- UX11: each layer's X/Y is a pair of searchable fields under the rail (QoLPreviewFields), never a grid row.
for _, layer in ipairs(catalog.battleRes.layers) do
    for _, axis in ipairs({ "X", "Y" }) do
        local key = layer[1] .. axis
        local box = battleUI.sizeBoxes and battleUI.sizeBoxes[key]
        Check(box and box.searchMeta.settingKey == "msufsuite.battleRes." .. key and box.prepare,
            key .. " needs one searchable exact field under the battle resurrection preview")
        Check(box and box.data.min == catalog.battleRes.rules[key].min and box.data.max == catalog.battleRes.rules[key].max,
            key .. " field must keep the rule's range")
        Check(catalog.battleRes.rules[key].searchSection == layer[2] and not catalog.battleRes.rules[key].hidden,
            key .. " must stay searchable under its layer's name")
    end
end
Check(battleUI.sizeShown == "background" and battleUI.sizeViews.background.shown and not battleUI.sizeViews.timer.shown,
    "the selected layer's X/Y fields must show, one layer at a time")
local battleRules = {}
P.BattleResEditor.BuildProperties(battleUI, New(), -100, 300, "suite_qualityOfLife", "section", function(entries)
    for _, entry in ipairs(entries) do battleRules[entry.rule.key] = entry.rule end
end)
for key in pairs(battleRules) do
    Check(not key:match("^%l+[XY]$"), "a battle resurrection layer offset is still a grid row: " .. key)
end
for _, key in ipairs({ "count", "maximum", "timer" }) do
    local rule = battleRules[key .. "Point"]
    Check(rule and rule.section == "battle_res_" .. key and rule.default == 1
        and rule.choices[1] == "Default position" and #rule.choices == #catalogNS.AnchorLabels + 1
        and rule.choices[6] == "Center", key .. " must offer the default and nine anchor points in its layer settings")
end
local battleHost = New()
local battleView = { panel = New(battleHost), borderBounds = New(battleHost), icon = New(battleHost), title = New(battleHost),
    count = New(battleHost), maximum = New(battleHost), cooldown = New(battleHost), time = New(battleHost) }
P.BattleResEditor.Bind(battleUI, battleHost, battleView, profile.battleRes)
local battleMoves = controllers[#controllers].entries
Check(battleUI.targets.timer.all == battleView.cooldown and battleUI.targets.border.all == battleView.borderBounds,
    "battle resurrection regions changed")
Check(battleUI.targets.border.level < battleUI.targets.icon.level and battleMoves.background.write ~= nil,
    "battle resurrection layers must keep their order and stay movable")
battleMoves.title.info.follow(nil, 2, 1)
Check(moved[2][1] == "battleRes" and moved[2][2] == "title", "battle resurrection drags must reach its runtime")
Check(battleMoves.timer.write(500.4, -500) and profile.battleRes.timerX == 160 and profile.battleRes.timerY == -120,
    "a battle resurrection drag must write clamped, rounded offsets")
Check(battleUI.targets.timer.scripts.OnKeyDown ~= nil, "a selected battle resurrection layer must take the arrow keys")
battleUI.moves:Select(battleUI.targets.title)
Check(battleUI.selectedLayer == "title" and battleUI.sizeShown == "title", "a click on a layer must show its X/Y fields")
local timerY = battleUI.sizeBoxes.timerY
Check(timerY.prepare() and battleUI.moves:Selected() == battleUI.targets.timer and battleUI.selectedLayer == "timer"
    and battleUI.sizeShown == "timer" and battleUI.layerPanels.timer.shown, "a search hit must select its layer and show its field")
local before = #sets
Check(timerY.data.set(40) and profile.battleRes.timerY == 40 and #sets == before + 1 and sets[#sets][2] == "timerY",
    "the exact field must write its offset through the setting's own write")
-- UX11: the display's screen position is an always shown pair of fields under the layer fields, not a row.
local screen = battleUI.screenFields
for _, key in ipairs({ "x", "y" }) do
    local box, rule = screen and screen.sizeBoxes[key], catalog.battleRes.rules[key]
    Check(box and box.searchMeta.settingKey == "msufsuite.battleRes." .. key and box.prepare and box.prepare()
        and box.data.min == rule.min and box.data.max == rule.max and not rule.hidden,
        "the battle resurrection screen " .. key .. " needs one searchable field in its rule's range")
end
Check(screen.sizeShown == "screen" and screen.sizeViews.screen.shown and battleUI.sizeShown == "timer",
    "the screen fields must show beside the selected layer's fields")
local main = P.QoLPreviewFields.Without(P.SectionRules("battleRes", "battle_res"), battleUI.inFields)
local mainKeys = {}
for _, rule in ipairs(main) do mainKeys[rule.key] = true end
Check(mainKeys.scale and mainKeys.point and not mainKeys.x and not mainKeys.y,
    "the screen position must leave the feature's grid while its fields edit it")
before = #sets
Check(screen.sizeBoxes.y.data.set(-3000) and profile.battleRes.y == -3000 and #sets == before + 1 and sets[#sets][2] == "y",
    "the screen field must write through the setting's own write")

------------------------------------------------------------------ page wiring
local function Read(path)
    local file = assert(io.open(root .. "/" .. path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end
local page = Read("MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLifeCatalog.lua")
Check(page:find('{ id = "lootWindow", title = "Minimal loot window", switch = "enabled", sections = { "loot_window", "loot_feed" }',
    1, true) and page:find("loot.quickLoot lootWindow lootRolls", 1, true), "the loot window is not on the Loot page")
Check(page:find("spec and spec.layers", 1, true) and not page:find("P.catalog.battleRes.layers", 1, true),
    "the page must list every layer editor's sections")
local details = Read("MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLife.lua")
Check(details:find("if P.QoLLayerSection(group.id, section.key) then break end", 1, true),
    "the feature grid must leave layer sections to the editor")
Check(details:find("or preview and P.QoLPreviewFields.Without(section.rules, preview.inFields)", 1, true)
    and details:find("BuildSettingRows(ctx, details, group, sectionId, y, width, sections, keywords, preview)", 1, true),
    "the feature grid must leave the keys the preview's fields edit to them")
local preview = Read("MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLifePreview.lua")
Check(preview:find('lootWindow = "DrawLootWindowPreview"', 1, true) and preview:find("ui.stage[ui.editor.view]", 1, true),
    "the preview must draw the loot window and bind any editor to its own view")
local toc = Read("MSUF_Suite_EditorContent/MSUF_Suite_EditorContent_Mainline.toc")
local order = {}
for line in toc:gmatch("[^\r\n]+") do line = line:gsub("^%.%.\\MSUF_Suite_Options\\", ""); order[line] = #order + 1 order[#order + 1] = line end
Check(order["Pages\\QualityOfLife\\QoLLayerEditor.lua"] < order["Pages\\BattleResEditor.lua"]
    and order["Pages\\Loot\\LootWindowEditor.lua"] < order["Pages\\QualityOfLife\\QualityOfLifePreview.lua"], "editor load order broken")

-- Search opens a layer setting on its layer.
local routing = { catalog = catalog, M = {}, OwnedTools = {}, QoLLayerSection = P.QoLLayerSection,
    Suite = { HostBridge = { RegisterSearchTargetResolver = function() end } } }
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/ToolRouting.lua"))("MSUF_Suite_Options", routing)
local target = { controlId = "c", settingKey = "msufsuite.lootWindow.iconSize", sectionId = "suite_qualityOfLife_lootWindow_x" }
local resolved, copy = routing.ResolveToolSearchTarget("suite_qualityOfLife", target)
Check(resolved == "suite_qualityOfLife" and copy ~= target and copy.controlId == nil and copy.sectionId == target.sectionId,
    "a loot window layer setting must open through its layer")
print("suite_qol_layer_editor_contract: ok (" .. checks .. " checks)")
