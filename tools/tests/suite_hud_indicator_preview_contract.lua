-- The HUD page's Experience bar / Skyriding previews (Pages/HUD/HUDIndicatorPreview.lua) and the Character
-- Panel's grips (Pages/CharacterPanel/CharacterPanelGrips.lua) on Pages/HUD/HUDPreviewGeometry.lua, in a small
-- frame world with fake runtime painters (pattern v2, owner rules 2, 3, 6, 7):
--   no captions or sample sliders in the preview (the Sample menu holds the sample values, view only);
--   a click on an element selects its exact part in the tab's inspector; empty space the whole display;
--   grips resize the setting the meta names, starting from the drawn size where 0 inherits;
--   the selection row shows the selected element's exact values;
--   the experience bar's layer opens the shared layer popup; "Select in preview" focuses the element;
--   a selected Character Panel header field gets its size grip and its X / Y / size fields.
-- usage: lua suite_hud_indicator_preview_contract.lua <suite root>
local root = assert(arg[1], "usage: suite_hud_indicator_preview_contract.lua <suite root>")
local failures = {}
local function Check(ok, message) if not ok then failures[#failures + 1] = message end return ok end

------------------------------------------------------------------ frame world
local Widget
local function Base(kind, parent)
    local w = { kind = kind, parent = parent, shown = true, scale = 1, scripts = {}, events = {}, points = {},
        width = 10, height = 10, level = parent and parent.level and parent.level + 1 or 1 }
    return w
end
local Methods = {}
function Methods:IsObjectType(kind) return self.kind == kind end
function Methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Methods:ClearAllPoints() self.points = {} end
function Methods:SetAllPoints(region) self.points = { { "ALL", region } } end
function Methods:GetNumPoints() return #self.points end
function Methods:GetPoint(index) return unpack(self.points[index or 1] or {}) end
function Methods:SetSize(width, height) self.width, self.height = width, height end
function Methods:SetWidth(width) self.width = width end
function Methods:SetHeight(height) self.height = height end
function Methods:GetWidth() return self.width end
function Methods:GetHeight() return self.height end
function Methods:GetRect() return 0, 0, self.width, self.height end
function Methods:GetFrameLevel() return self.level end
function Methods:SetFrameLevel(level) self.level = level end
function Methods:SetEnabled(enabled) self.enabled = enabled end
function Methods:IsEnabled() return self.enabled ~= false end
function Methods:SetActive(active) self.active = active end
function Methods:SetFocus() self.focused = true end
function Methods:HighlightText() self.highlighted = true end
function Methods:ClearFocus() self.focused = false end
function Methods:SetAlpha(value) self.alpha = value end
function Methods:Show() self.shown = true end
function Methods:Hide() self.shown = false if self.scripts.OnHide then self.scripts.OnHide(self) end end
function Methods:SetShown(value) if value then Methods.Show(self) else Methods.Hide(self) end end
function Methods:IsShown() return self.shown end
function Methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Methods:SetScript(key, callback) self.scripts[key] = callback end
function Methods:GetScript(key) return self.scripts[key] end
function Methods:HookScript(key, callback)
    local old = self.scripts[key]
    self.scripts[key] = function(...) if old then old(...) end return callback(...) end
end
function Methods:RegisterEvent(event) self.events[event] = true end
function Methods:UnregisterAllEvents() self.events = {} end
function Methods:SetScale(scale) self.scale = scale end
function Methods:GetScale() return self.scale end
function Methods:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
function Methods:CreateTexture() return Widget("Texture", self) end
function Methods:CreateFontString() return Widget("FontString", self) end
function Methods:SetText(text) self.text = text end
function Methods:GetText() return self.text or "" end
function Methods:GetStringWidth() return #(self.text or "") * 6 end
function Methods:GetFont() return "font", self.fontSize or 12 end
function Methods:SetWordWrap(enabled) self.wordWrap = enabled end
function Methods:GetStringHeight()
    local lines = self.wordWrap and math.ceil(self:GetStringWidth() / math.max(1, self:GetWidth())) or 1
    return math.max(1, lines) * select(2, self:GetFont())
end
function Methods:HasFocus() return self.focused == true end
function Methods:Click() if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end end
local NOOP = { "SetClipsChildren", "EnableMouse", "EnableMouseWheel", "RegisterForClicks", "SetColorTexture", "SetJustifyH",
    "SetTextColor", "SetHitRectInsets", "SetAutoFocus", "SetMaxLetters", "ClearFocus", "SetDrawLayer", "SetMaxLines",
    "SetNonSpaceWrap" }
for _, name in ipairs(NOOP) do Methods[name] = function() end end
Widget = function(kind, parent) return setmetatable(Base(kind, parent), { __index = Methods }) end
UIParent = Widget("Frame")
function IsModifierKeyDown() return false end
-- Scripted Click() leaves the cursor outside the synthetic rectangles at (0, 0).
-- The overlap case moves it onto two explicitly positioned targets.
UIParent:SetSize(1920, 1080)
function GetCursorPosition() return 960, 540 end
CreateFrame = function(kind, _, parent) return Widget(kind, parent) end
GetTime = function() return 0 end

------------------------------------------------------------------ the addon's namespace
local configs = {
    xpBar = { width = 400, height = 18, scale = 100, layer = -1, levelTextSize = 0, levelTextX = 6, levelTextY = 0 },
    skyriding = { width = 300, scale = 100, barHeight = 10, speedHeight = 0, vigorHeight = 14, windHeight = 0,
        showSpeed = true, showVigor = true, showSecondWind = true, showWhirlingSurge = true,
        fontSize = 15, speedTextX = 0, speedTextY = 0, vigorDisplay = 1, surgeAutoSize = true, surgeSize = 28 },
    characterPanel = { headerNameSize = 16, headerNameX = 4, headerNameY = -2 },
}
local function Rule(min, max, step) return { min = min, max = max, step = step, label = "rule" } end
local catalog = {
    xpBar = { title = "Experience bar", rules = { width = Rule(220, 800, 5), height = Rule(8, 40), layer = Rule(-1, 30),
        x = Rule(-4000, 4000), y = Rule(-3000, 3000), scale = Rule(50, 200, 5) } },
    skyriding = { title = "Skyriding HUD", rules = { width = Rule(180, 480), fontSize = Rule(10, 24), speedHeight = Rule(0, 32),
        vigorHeight = Rule(0, 32), windHeight = Rule(0, 32), surgeSize = Rule(16, 48), speedTextX = Rule(-100, 100),
        speedTextY = Rule(-100, 100), x = Rule(-4000, 4000), y = Rule(-3000, 3000), barHeight = Rule(6, 18) } },
    characterPanel = { title = "Character Panel", rules = {} },
}
local NS = {}
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/ExperienceBarLayout.lua"))("MSUF_Suite", NS)
for _, spec in ipairs(NS.ExperienceBarLayout.Texts) do
    for _, suffix in ipairs({ "X", "Y" }) do catalog.xpBar.rules[spec.prefix .. suffix] = Rule(-200, 200) end
    catalog.xpBar.rules[spec.prefix .. "Size"] = Rule(0, 40)
end
for _, prefix in ipairs({ "headerPortrait", "headerName", "headerLevel", "headerClass", "headerSpecialization", "headerGuild",
    "headerZone", "headerItemLevel" }) do
    for _, suffix in ipairs({ "X", "Y" }) do catalog.characterPanel.rules[prefix .. suffix] = Rule(-300, 300) end
    catalog.characterPanel.rules[prefix .. "Size"] = Rule(8, 40)
end
catalog.characterPanel.rules.reputationBarHeight = Rule(2, 8)
catalog.characterPanel.rules.headerOrder, catalog.characterPanel.rules.tabOrder = Rule(), Rule()
catalog.characterPanel.rules.inspectTabOrder = Rule()

local writes, selected, menus, layerOpens, refreshers = {}, {}, {}, {}, {}
local combat = false
local P = { catalog = catalog, Tr = function(text) return text end, Combat = function() return combat end }
P.S = { Config = function(id) return configs[id] end }
P.PreviewConfig = P.S.Config
P.PreviewChoice = function(id)
    if id == "xpBar" and P.PreviewConfig(id) ~= configs[id] then return { key = "track" } end
end
P.ProfileGuard = function()
    local profile = configs
    return function() return profile == configs end
end
P.Suite = { AnchorPoints = NS.AnchorPoints, PixelLayoutRegion = function(region) return region end, ExperienceBarLayout = NS.ExperienceBarLayout,
    Client = { isForever = false } }
P.T = { PlayAlpha = function(f) f.played = true end, colors = { text = { 1, 1, 1 }, muted = { .7, .7, .7 }, accent = { 1, .8, .2 } },
    -- The layout tokens of Menu/Bridge.lua that the loaded menu files read.
    spacing = { hairline = 1, optical = 2, xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32 }, indent = 16,
    controlHeights = { button = 24, buttonCompact = 22, buttonMini = 20, input = 26, inputCompact = 20, tab = 24 },
    Button = function(parent, text) local button = Widget("Button", parent) button.text = text return button end,
    Font = function(parent, _, text) local label = Widget("FontString", parent) label.text = text return label end }
P.HM = { GetControlLabel = function(button) return button._msuf2Label end, SkipHistoryCheckpoint = function() end, AllowCombatClick = function() end,
    MarkSegmentChoice = function() end }
P.W = {}
P.SetButtonText = function(button, text) button.text = text end
P.M = { AddTooltip = function() end, TrackRefresh = function(_, callback) refreshers[#refreshers + 1] = callback end }
P.ResetIcon = function(parent) return Widget("Texture", parent) end
P.Text = function(parent, text) local label = Widget("FontString", parent) label.text = text label.caption = true return label end
P.SetTranslatedText = function(label, text) label.text = text end
P.Get = function(id, key) return configs[id][key] end
P.SetMany = function(id, values)
    writes[#writes + 1] = { id = id, values = values }
    for key, value in pairs(values) do configs[id][key] = value end
    return true
end
P.Set = function(id, key, value) return P.SetMany(id, { [key] = value }) end
P.RuleEnabled = function() return true end
P.ContextMenu = function(owner, generator)
    local menu = { entries = {} }
    function menu:CreateTitle(text) self.entries[#self.entries + 1] = { title = text } end
    function menu:CreateRadio(text, get, set)
        local entry = { text = text, get = get, set = set }
        function entry:SetOnEnter(callback) self.enter = callback end
        function entry:SetOnLeave(callback) self.leave = callback end
        self.entries[#self.entries + 1] = entry
        return entry
    end
    generator(owner, menu)
    menus[#menus + 1] = menu
end
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewInteraction.lua"))("MSUF_Suite_Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewGroup.lua"))("MSUF_Suite_Options", P)
P.PreviewInteraction.Outline = function(region, on) region.outlined = on end
P.AnchoredContextMenu = P.ContextMenu
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewCanvas.lua"))("Options", P)
P.PreviewCanvas.Runtime = function() return true end
P.PreviewLayerMenu = { Open = function(anchor, opts) layerOpens[#layerOpens + 1] = { anchor = anchor, opts = opts } return true end }
-- The grips' controller is Menu/PreviewResize.lua's; its gesture has its own contract. Here: what it is given.
P.PreviewResize = { Fraction = function() return 0, 1 end, New = function(opts)
    local controller = { opts = opts }
    function controller:Attach(handle) self.handle = handle return handle ~= nil end
    function controller:Hide() self.handle = nil end
    function controller:Cancel() end
    return controller
end }
-- The one animation driver (Menu/PreviewMotion.lua has its own contract): which movers a preview tracks.
local drivers = {}
P.PreviewMotion = { New = function(parent, opts)
    local driver = { parent = parent, opts = opts, movers = {}, refreshes = 0 }
    function driver:Track(key, tick) self.movers[key] = tick end
    function driver:Untrack(key) self.movers[key] = nil end
    function driver:Refresh() self.refreshes = self.refreshes + 1 return next(self.movers) ~= nil end
    drivers[#drivers + 1] = driver
    return driver
end }
local function Module(id, parts)
    return { id = id, nav = { SelectPart = function(part) selected[#selected + 1] = id .. ":" .. tostring(part) return true end },
        registry = { Part = function(key) return parts[key] and { key = key, label = parts[key] } or nil end } }
end
local modules = {
    xpBar = Module("xpBar", { animation = "Animation", whole = "Whole experience bar", level = "Level text", percent = "Percentage" }),
    skyriding = Module("skyriding", { skyriding = "Skyriding HUD", skySpeed = "Speed bar", skyVigor = "Vigor",
        skyWind = "Second Wind", skySurge = "Whirling Surge", skyText = "Text" }),
    characterPanel = Module("characterPanel", { name = "Name" }),
}
P.EditorRegistry = { Modules = function() return modules end, Catalog = function(mod) return catalog[mod.id] end }
P.Edited = function() return false end

-- Fake runtime painters: the regions the real ones make (MSUF_Suite_QualityOfLife ExperienceBar / Skyriding).
local draws = 0
P.S.DrawExperienceBarPreview = function(stage, config, sample)
    draws = draws + 1
    local view = stage.suiteXPPreview or { host = Widget("Frame", stage) }
    if not view.panel then
        for _, name in ipairs({ "panel", "background", "fill", "rested", "restedMarker", "questXPStrip" }) do
            view[name] = Widget("Texture", view.host)
        end
        view.segments, view.edges = { Widget("Texture", view.host) }, { Widget("Texture", view.host) }
    end
    view.track = sample.track or config.track
    stage.suiteXPPreview = view
    view.host:SetSize(config.width, config.height)
    return view.host, config.width, config.height, 0, 0
end
P.S.DrawSkyridingPreview = function(stage, config)
    draws = draws + 1
    local view = stage.suiteFlightPreview
    if not view then
        local host = Widget("Frame", stage)
        view = { host = host, title = Widget("FontString", host), state = Widget("FontString", host),
            speed = Widget("StatusBar", host), speedValue = Widget("FontString", host), vigor = Widget("Frame", host),
            wind = Widget("Frame", host), surge = Widget("Frame", host) }
        stage.suiteFlightPreview = view
    end
    view.painted = config.vigorDisplay
    view.title:SetShown(config.displayStyle ~= 2)
    view.speed:SetShown(config.showSpeed ~= false)
    view.speedValue:SetShown(config.showSpeed ~= false)
    view.host:SetSize(config.width, 120)
    view.surge:SetShown(true)
    return view.host, config.width, 120
end
-- The experience bar's text handles (XPBarPreviewEditor.lua): one per layout text, as the kit selects them.
local editors = {}
P.XPBarPreviewEditor = {
    Build = function(ui, _, _, _, opts)
        Check(opts and opts.hud, "the HUD tab built the experience bar editor with its selection bar and text panel")
        local editor = { ui = ui, kit = { list = {} } }
        function editor.kit:Select(handle)
            editor.selected = handle
            if ui.picked then ui.picked(handle) end
        end
        ui.xpEditor, editors[#editors + 1] = editor, editor
    end,
    Bind = function(ui)
        local editor = ui.xpEditor
        if #editor.kit.list > 0 then return end
        for _, spec in ipairs(NS.ExperienceBarLayout.Texts) do
            local handle = Widget("Button", ui.stage)
            handle.spec, handle.region = spec, Widget("FontString", ui.stage)
            handle.region.fontSize = 11
            editor.kit.list[#editor.kit.list + 1] = handle
        end
    end,
}

local Load = function(path) assert(loadfile(root .. "/" .. path))("MSUF_Suite_Options", P) end
P.Suite.HostBridge = { MenuArrow = function() return true end }
P.PreviewCanvas.FitToolbarButton = function(button) button:SetWidth(math.max(36, #button:GetText() * 6 + 12)) end
P.AnchoredContextMenu = P.ContextMenu
P.MenuWorkspace = P.MenuWorkspace or { TrackZoomLayout = function() end }
Load("MSUF_Suite_Options/Menu/PreviewToolbar.lua")
Load("MSUF_Suite_Options/Menu/EditorSettingRows.lua")
Load("MSUF_Suite_Options/Menu/PreviewFields.lua")
Load("MSUF_Suite_Options/Pages/HUD/HUDPreviewMeta.lua")
Load("MSUF_Suite_Options/Pages/ExperienceBar/XPBarPreviewMeta.lua")
Load("MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelPreviewMeta.lua")
Load("MSUF_Suite_Options/Pages/HUD/HUDPreviewGeometry.lua")
Load("MSUF_Suite_Options/Pages/HUD/HUDIndicatorPreview.lua")
Load("MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelGrips.lua")

------------------------------------------------------------------ helpers
local function Captions(all)
    local found = {}
    for _, widget in ipairs(all) do
        if widget.caption and widget.text and widget.text ~= "" and widget:IsVisible() then found[#found + 1] = widget.text end
    end
    return found
end
local made = {}
local create = CreateFrame
CreateFrame = function(kind, name, parent, ...)
    local frame = create(kind, name, parent, ...)
    made[#made + 1] = frame
    return frame
end
local text = P.Text
P.Text = function(...) local label = text(...) made[#made + 1] = label return label end
local button = P.T.Button
P.T.Button = function(...) local b = button(...) made[#made + 1] = b return b end

------------------------------------------------------------------ experience bar
local holder = Widget("Frame", UIParent)
local xp = P.HUDIndicatorPreview.Build({}, holder, "xpBar", 520)
Check(xp and draws > 0, "the experience bar preview did not paint")
local buttons = {}
for _, widget in ipairs(made) do if widget.kind == "Button" and widget.text then buttons[#buttons + 1] = widget.text end end
-- The sample, animation, four views, view menu, size reset and the five zoom tools.
Check(#buttons == 13 and xp.resetSize and xp.toolbar.sample and xp.toolbar.actions.animation and xp.toolbar.viewMenu
    and xp.toolbar.actions.zoomFit and xp.toolbar.actions.zoomOne and xp.toolbar.actions.zoomLevel
    and xp.toolbar.viewFooter and #xp.toolbar.viewFooter.buttons == 4,
    "missing preview actions or sample footer, buttons " .. #buttons)
do
    local before, writesBefore = draws, #writes
    local ctrl = IsControlKeyDown
    IsControlKeyDown = function() return true end
    xp.stage:GetScript("OnMouseWheel")(xp.stage, 1)
    Check(xp.layer:GetScale() > 1 and #writes == writesBefore and draws == before, "the XP camera repainted or edited the sample")
    xp.toolbar.actions.zoomFit:Click()
    Check(xp.layer:GetScale() == 1, "Fit left XP zoomed")
    IsControlKeyDown = ctrl
end
do
    local before, written = draws, #writes
    Check(xp.toolbar:ChooseView("reputation") and xp.sample.track == 2, "missing Reputation chip")
    local old = P.PreviewConfig
    local draft = setmetatable({ track = 1 }, { __index = configs.xpBar })
    P.PreviewConfig = function(id) return id == "xpBar" and draft or old(id) end
    for _, track in ipairs({ 1, 3 }) do
        draft.track = track
        xp.Paint()
        Check(xp.layer.suiteXPPreview.track == track and xp.sample.track == 2, "reputation sample masked a track trial")
    end
    P.PreviewConfig = old
    xp.Paint()
    Check(xp.layer.suiteXPPreview.track == 2, "XP trial lost the reputation sample")
    xp.sampleButton:Click()
    for _, entry in ipairs(menus[#menus].entries) do
        if entry.text == "50%" then entry.set() end
    end
    Check(xp.sample.track == nil and xp.sample.xp == xp.base.xp and xp.sample.rested == 50
        and xp.toolbar.spec.view() == "rested" and xp.toolbar:ChooseView("rested") and xp.sample.rested == 50
        and #writes == written, "Rested XP did not replace Reputation and keep the selected percentage")
    Check(xp.toolbar:ChooseView("maxLevel") and xp.sample.xp == 100 and xp.sample.rested == 0, "missing Max level chip")
    Check(xp.toolbar:ChooseView("leveling") and xp.sample.rested == 0 and xp.base.rested == 0 and draws > before,
        "Show me Leveling did not draw the sample without rested XP")
    Check(xp.toolbar:ChooseView("rested") and xp.sample.rested == 25 and #writes == written,
        "Show me Rested did not bring the rested sample back, or it saved a setting")
    -- With Reputation tracked the bar ignores rested XP: Leveling | Rested hide, and come back with Experience.
    configs.xpBar.track = 2
    xp.Paint()
    Check(not xp.toolbar.views.rested.toolbarShown and not xp.toolbar:ChooseView("leveling"),
        "Leveling | Rested stay offered while Reputation is tracked")
    for _, track in ipairs({ 2, 3 }) do
        configs.xpBar.track = track
        xp.Paint()
        xp.sampleButton:Click()
        local rested, progress
        for _, entry in ipairs(menus[#menus].entries) do
            if entry.title == "Rested XP" or entry.text == "50%" then rested = true end
            if entry.text == "90%" then progress = true end
        end
        Check(progress and not rested, "Sample offered inactive Rested XP for track " .. track)
    end
    configs.xpBar.track = 1
    xp.Paint()
    Check(xp.toolbar.views.rested.toolbarShown, "Leveling | Rested did not come back with Experience")
    configs.xpBar.track = nil
end
do
    local support = dofile(root .. "/tools/tests/suite_test_support.lua")
    assert(loadfile(root .. "/MSUF_Suite/Core/HUDVisibility.lua"))("MSUF_Suite", P.Suite)
    local reduced = false
    P.Suite.HostBridge.MenuReducedMotion = function() return reduced end
    local timer, before = nil, #writes
    P.MenuTimer = { NewTimer = function(seconds, run)
        timer = { seconds = seconds, run = run, Cancel = function(self) self.cancelled = true end }
        return timer
    end }
    local function Mock(host)
        host.GetAlpha = function(self) return self.alpha or 1 end
        host.CreateAnimationGroup = support.AlphaGroup
        return host
    end
    local c, host = configs.xpBar, Mock(xp.host)
    c.fadeIn, c.fadeOut, c.displaySeconds = .25, .6, 4
    local play = xp.toolbar.actions.animation
    play:Click()
    local first, group = timer, assert(host.suiteActivityFade)
    assert(selected[#selected] == "xpBar:animation" and group.opacity.duration == .25)
    assert(first.seconds == 4)
    c.displaySeconds = 6
    play:Click()
    assert(first.cancelled and timer.seconds == 6)
    group:Finish()
    timer.run()
    assert(group.opacity.to == 0 and group.opacity.duration == .6)
    group:Finish()
    timer.run()
    group:Finish()
    assert(host.alpha == 1 and #writes == before)
    play:Click()
    xp.stage:Hide()
    assert(timer.cancelled and not group:IsPlaying() and host.alpha == 1)
    xp.stage:Show()
    local loot = { id = "lootToastFilter", display = Mock(Widget("Frame", holder)) }
    configs.lootToastFilter = { displaySeconds = 3, fadeIn = .15, fadeOut = .35 }
    local action = P.HUDIndicatorPreview.ActivityActions(loot)[1]
    action.run()
    assert(loot.display.suiteActivityFade.opacity.duration == .15 and timer.seconds == 3)
    P.HUDIndicatorPreview.StopActivity(loot)
    reduced = true
    action.run()
    assert(timer.cancelled and loot.display.alpha == 1 and #writes == before)
    assert(not P.HUDIndicatorPreview.ActivityActions({ id = "skyriding" }))
end
Check(#Captions(made) == 0, "the preview prints captions: " .. table.concat(Captions(made), " | "))
for _, widget in ipairs(made) do Check(widget.kind ~= "Slider", "the preview still has a sample slider") end
-- The Sample menu sets the sample (nothing is written) and repaints.
local before, writesBefore = draws, #writes
xp.sampleButton:Click()
local menu = menus[#menus]
local picked
for _, entry in ipairs(menu and menu.entries or {}) do if entry.text == "90%" and not picked then picked = entry end end
Check(picked ~= nil, "the Sample menu does not offer the experience values")
if picked then picked.set() end
Check(xp.sample.xp == 90 and draws > before and #writes == writesBefore, "the Sample menu did not change only the sample")
-- A click on the bar selects the whole bar's part; its grips resize width and height in setting units.
local bar = xp.geo.buttons.displayStyle
Check(bar and bar:IsShown(), "the bar has no hit target")
bar:Click()
Check(selected[#selected] == "xpBar:whole", "a click on the bar did not select its part: " .. tostring(selected[#selected]))
local spec = xp.geo.grips.opts.spec(bar)
Check(spec and spec.mode == "wh" and spec.axes == "xy", "the bar's grips are not width and height")
if spec then
    local w, h = spec.read()
    Check(w == 400 and h == 18, "the bar's grips start from the wrong size")
    Check(spec.text(w, h) == "W 400 - H 18", "the bar's label lost an axis or its separator")
    Check(spec.text(w, nil) == "W 400" and spec.text(nil, h) == "H 18", "one axis added a separator or the other value")
    Check(spec.text(nil, nil) == "", "the empty size label is not blank")
    spec.write(453, 21)
    Check(configs.xpBar.width == 455 and configs.xpBar.height == 21, "the bar's grips did not write rounded, clamped sizes")
end
Check(#xp.geo.values.visibleFields >= 4 and xp.geo.values.visibleFields[1].frame:IsShown(), "the selection row has no exact values for the bar")
-- A text: the kit's handle is adopted; automatic size (0) starts from the drawn font size.
local level = editors[1].kit.list[1]
do
    local cursor = GetCursorPosition
    GetCursorPosition = function() return 1510, 80 end
    for _, hit in ipairs({ bar, level }) do
        hit.GetRect = function() return 1500, 70, 30, 30 end
        hit.GetEffectiveScale = function() return 1 end
        hit.IsMouseEnabled = function() return true end
    end
    local before = #menus
    bar:Click()
    local rows = menus[#menus].entries
    Check(#menus == before + 1 and #rows == 3 and rows[3].text == "Level text", "bar must expose covered XP text")
    if #menus > before and rows[3] then
        rows[3].enter()
        Check(level.outlined, "hover must identify the covered XP text")
        rows[3].leave()
        Check(not level.outlined, "leaving the row must restore the XP text outline")
        rows[3].set()
    end
    Check(editors[1].selected == level and selected[#selected] == "xpBar:level", "covered XP text must open its own inspector")
    for _, hit in ipairs({ bar, level }) do hit.GetRect, hit.GetEffectiveScale, hit.IsMouseEnabled = nil, nil, nil end
    GetCursorPosition = cursor
end
editors[1].kit:Select(level)
Check(xp.geo.selected == "level", "selecting a text did not move the geometry selection to it")
spec = xp.geo.grips.opts.spec(level)
Check(spec and spec.mode == "uniform" and spec.read() == 11, "an automatic text size did not start from the drawn size")
-- Selecting the bar again releases the text.
bar:Click()
Check(editors[1].selected == nil and xp.geo.selected == "displayStyle", "the bar and a text were selected together")
-- The layer popup (owner rule 6) lists the bar with its MSUF layer.
xp.OpenLayer(bar)
local open = layerOpens[#layerOpens]
Check(open and open.opts.selected == bar and open.opts.layer(bar).value == -1, "the layer popup did not open for the bar")
if open then open.opts.write(bar, 3) end
Check(configs.xpBar.layer == 3, "the layer popup did not write the layer")
-- Select in preview: a text size focuses that text.
Check(xp.Focus("percentTextSize") and editors[1].selected == editors[1].kit.list[3], "Focus did not select the percentage text")

------------------------------------------------------------------ skyriding
local sky = P.HUDIndicatorPreview.Build({}, Widget("Frame", UIParent), "skyriding", 520)
do
    local config, bar = configs.skyriding, sky.geo.values
    local function FocusFont(part, expected)
        local field = bar.fields.fontSize
        if field then field.box.focused = false end
        local found = sky.Focus("fontSize", part)
        local box = bar:BoxFor("fontSize")
        Check(found and sky.geo.selected == expected and box and box:HasFocus(),
            "shared font size did not focus on " .. expected)
    end
    config.displayStyle, config.showSpeed = 2, false
    sky.Paint()
    sky.stage:Click()
    local font = bar.fields.fontSize
    Check(bar:BoxFor("fontSize") and font.source.label == "Font size" and bar:BoxFor("width")
        and bar:BoxFor("x") and bar:BoxFor("y"), "the Minimal background needs X, Y, width and Font size")
    sky.host:SetScale(1.5)
    local grip = sky.geo.grips.opts.spec(sky.geo.buttons.host)
    Check(grip and grip.axes == "x" and grip.read() == config.width * 1.5, "the background lost its scaled width grip")
    sky.host:SetScale(1)
    sky.geo.buttons.vigor:Click()
    FocusFont("skyText", "host")
    if font then
        P.W.SetControlEnabled = function(widget, on) widget:SetEnabled(on) end
        Load("MSUF_Suite_Options/Menu/EditorChips.lua")
        local size, width = config.fontSize, config.width
        font.plus:Click()
        Check(config.fontSize == size + 1 and config.width == width, "the background did not edit the shared font size")
        combat = true
        font.plus:Click()
        Check(config.fontSize == size + 1, "the shared size changed in combat")
        combat = false
        font.minus:Click()
        Check(config.fontSize == size, "the shared size stayed locked after combat")
    end
    config.showSpeed = true
    sky.Paint()
    FocusFont("skySpeed", "speedText")
    config.displayStyle = 1
    sky.Paint()
    FocusFont("skyText", "title")
    FocusFont(nil, "title")
    Check(bar.fields.fontSize == font, "the title did not reuse the background's font field")
end
local speed = sky.geo.buttons.speed
Check(speed and speed:IsShown(), "the speed bar has no hit target")
speed:Click()
Check(selected[#selected] == "skyriding:skySpeed", "a click on the speed bar did not select its part")
spec = sky.geo.grips.opts.spec(speed)
local inherited = spec and select(2, spec.read())
Check(spec and spec.axes == "y" and inherited == 10, "an inherited bar height did not start from barHeight")
if spec then spec.write(nil, 17) end
Check(configs.skyriding.speedHeight == 17, "the speed bar's grip did not write its own height")
Check(sky.geo.grips.opts.spec(sky.geo.buttons.surge) == nil, "the surge grip shows while its size is automatic")
configs.skyriding.vigorDisplay = 2
Check(sky.geo.grips.opts.spec(sky.geo.buttons.vigor) == nil, "the vigor grip shows on the gems")
sky.geo.buttons.title:Click()
Check(selected[#selected] == "skyriding:skyText", "a click on the title did not select the Text part")
sky.stage:Click()
Check(selected[#selected] == "skyriding:skyriding", "empty space did not select the whole display")
Check(sky.Focus("speedTextX") and sky.geo.selected == "speedText", "Focus did not select the speed text")
local speedFields = sky.geo.values.visibleFields
Check(#speedFields == 3 and speedFields[1].id == "speedTextX" and speedFields[2].id == "speedTextY"
    and speedFields[3].id == "fontSize", "speed text needs X, Y and the shared font size")
Check(sky.selectionLabel:GetText():find("Shared text style", 1, true), "the speed label hides that font size is shared")
-- Live sample: one driver on the stage; a tick recharges Vigor and moves the speed, nothing is written.
Check(#drivers == 1 and drivers[1].parent == sky.stage and drivers[1].refreshes > 0, "the Skyriding sample has no driver")
local mover = drivers[1] and drivers[1].movers.sample
writesBefore, before = #writes, draws
local first = sky.sample.vigor
Check(mover and mover(1) == true and sky.sample.vigor ~= first and draws > before and #writes == writesBefore,
    "the live sample did not animate Vigor without writing")
Check(drivers[1] and drivers[1].opts.fps == 10, "the live sample is not throttled")

do
    local draft, paint = {}, P.PreviewConfig
    for key, value in pairs(configs.skyriding) do draft[key] = value end
    P.PreviewConfig = function(id) return id == "skyriding" and draft or paint(id) end
    for _, key in ipairs({ "showSpeed", "showVigor" }) do
        draft.showSpeed, draft.showVigor = false, false
        sky.Paint()
        Check(not drivers[1].movers.sample, "static Wind and Surge kept the sample moving")
        local count = drivers[1].refreshes
        draft[key] = true
        sky.Paint()
        Check(drivers[1].movers.sample == mover and drivers[1].refreshes > count, key .. " alone did not resume the sample")
    end
    draft.showSpeed = true
    for _, value in ipairs({ 1, 2 }) do
        draft.vigorDisplay = value
        sky.Paint()
        mover(.2)
        Check(sky.layer.suiteFlightPreview.painted == value and configs.skyriding.vigorDisplay == 2,
            "a live sample tick overwrote the hovered vigor display")
    end
    draft.showSpeed, draft.showVigor = false, false
    sky.Paint()
    Check(not drivers[1].movers.sample, "static dropdown preview kept the mover")
    P.PreviewConfig = paint
    sky.Paint()
    Check(#drivers == 1 and drivers[1].movers.sample == mover, "cancelling the dropdown did not restore the mover")
    mover(.2)
    Check(sky.layer.suiteFlightPreview.painted == 2, "cancelling the vigor display left a trial in the animation")
end

------------------------------------------------------------------ Character Panel header field
local cp = { host = Widget("Frame", UIParent), readout = Widget("FontString", UIParent) }
local repaints = 0
P.CharacterPanelGrips.Attach(cp, function() repaints = repaints + 1 end)
local field = Widget("Button", cp.host)
field.group, field.spec = "field", { id = "name", prefix = "headerName" }
cp.grips.Sync(cp, field)
local geo = cp.grips.geo
Check(geo.selected == "name" and geo.grips.handle == field, "a selected header field did not get its grips")
spec = geo.grips.opts.spec(field)
Check(spec and spec.mode == "uniform" and spec.read() == 16, "the header field's grip is not its font size")
if spec then spec.write(19.6) end
Check(configs.characterPanel.headerNameSize == 20, "the header field's grip did not write the size")
local shown = 0
for _, f in ipairs(geo.values.visibleFields) do if f.frame:IsShown() then shown = shown + 1 end end
Check(shown == 3, "the selection row does not show X, Y and size of the field (" .. shown .. ")")
cp.grips.Sync(cp, nil)
Check(geo.selected == nil and geo.grips.handle == nil, "a cleared selection kept the grips")

if #failures > 0 then
    for _, line in ipairs(failures) do print("FAIL " .. line) end
    os.exit(1)
end
print("ok hud indicator preview: experience bar, skyriding, character panel grips")
