-- Exercise the actual editor on both hosts with resolved anchors.
-- The menu contract's fixed-size widgets cannot detect children escaping the
-- fixed preview into the settings viewport.
function wipe(t) for key in pairs(t) do t[key] = nil end return t end
local root = assert(arg[1], "Suite root required")
C_GameRules = { IsGameRuleActive = function() return false end }
Enum = { GameRule = { PlayerNameplateDifficultyIcon = 1 } }
local nextFrame = {}
C_Timer = { After = function(_, callback) nextFrame[#nextFrame + 1] = callback end }
GetTime = function() return 0 end
local function RunNextFrame()
    local pending = nextFrame
    nextFrame = {}
    for _, callback in ipairs(pending) do callback() end
end
local unpack = unpack
local function Noop() end
local function Click(button, mouse)
    button.scripts.OnClick(button, mouse or "LeftButton")
end
local function Axis(point, axis)
    if point:find(axis == 1 and "LEFT" or "BOTTOM", 1, true) then return 0 end
    if point:find(axis == 1 and "RIGHT" or "TOP", 1, true) then return 1 end
    return 0.5
end
local Rect
local function Resolve(frame, axis)
    local scale = frame:GetEffectiveScale()
    local size = (frame[axis == 1 and "width" or "height"] or 0) * scale
    if #frame.points == 0 then return 0, size end
    local low, high, first, firstRatio
    for _, p in ipairs(frame.points) do
        local parent = p[2] or frame.parent
        local a, b = Resolve(parent, axis)
        local target = a + (b - a) * Axis(p[3] or p[1], axis) + (p[axis + 3] or 0) * scale
        local ratio = Axis(p[1], axis)
        if ratio == 0 then low = target elseif ratio == 1 then high = target end
        first, firstRatio = first or target, firstRatio or ratio
    end
    if low and high then return low, high end
    local start = (low or high and high - size) or first - size * firstRatio
    return start, start + size
end
Rect = function(frame)
    local left, right = Resolve(frame, 1)
    local bottom, top = Resolve(frame, 2)
    return left, bottom, right, top
end
local Frame
Frame = function(parent)
    local f = { parent = parent, points = {}, scripts = {}, children = {}, shown = true, width = 100, height = 20 }
    if parent then parent.children[#parent.children + 1] = f end
    function f:GetChildren() return unpack(self.children) end
    function f:GetObjectType() return self.kind or "Frame" end
    function f:GetNumPoints() return #self.points end
    function f:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function f:ClearAllPoints() self.points = {} end
    function f:SetSize(w, h) self.width, self.height = w, h end
    function f:SetWidth(w) self.width = w end
    function f:SetHeight(h) self.height = h end
    function f:SetClipsChildren(value) self.clipsChildren = value end
    function f:DoesClipChildren() return self.clipsChildren == true end
    function f:GetWidth() local a, b = Resolve(self, 1); return (b - a) / self:GetEffectiveScale() end
    function f:GetHeight() local a, b = Resolve(self, 2); return (b - a) / self:GetEffectiveScale() end
    function f:GetRect()
        local x, y, right, top = Rect(self)
        local scale = self:GetEffectiveScale()
        return x / scale, y / scale, (right - x) / scale, (top - y) / scale
    end
    function f:GetCenter()
        local x, y, width, height = self:GetRect()
        return x + width / 2, y + height / 2
    end
    function f:SetText(t) self.text = t end
    function f:SetFormattedText(format, ...) self:SetText(string.format(format, ...)) end
    function f:SetEnabled(enabled) self.enabled = enabled end
    function f:ClearFocus() self.focused = false end
    function f:SetFocus() self.focused = true end
    function f:HasFocus() return self.focused == true end
    function f:GetText() return self.text or "" end
    function f:GetStringWidth() return #self:GetText() * (self.charWidth or 6) end
    function f:GetStringHeight() return 14 * math.max(1, math.ceil(self:GetStringWidth() / math.max(1, self:GetWidth()))) end
    f.GetUnboundedStringWidth = f.GetStringWidth
    function f:SetWordWrap(wrap) self.wordWrap = wrap end
    function f:EnableMouseWheel(enabled) self.mouseWheel = enabled end
    function f:SetMinMaxValues(low, high)
        self.low, self.high = low, high
        if self.value then self:SetValue(self.value) end
    end
    function f:GetMinMaxValues() return self.low, self.high end
    function f:GetValue() return self.value end
    function f:SetValue(value)
        value = math.min(self.high, math.max(self.low, value))
        if value == self.value then return end
        self.value = value
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
    end
    function f:SetScript(key, fn) self.scripts[key] = fn end
    function f:GetScript(key) return self.scripts[key] end
    function f:HookScript(key, fn)
        local previous = self.scripts[key]
        self.scripts[key] = function(...) if previous then previous(...) end; fn(...) end
    end
    function f:GetParent() return self.parent end
    function f:SetParent(parent) self.parent = parent end
    function f:SetAlpha(value) self.alpha = value end
    function f:GetAlpha() return self.alpha or 1 end
    function f:SetScrollChild(child)
        self.scrollChild = child
        self:SetVerticalScroll(self:GetVerticalScroll())
    end
    function f:GetScrollChild() return self.scrollChild end
    function f:GetVerticalScroll() return self.verticalScroll or 0 end
    function f:SetVerticalScroll(offset)
        self.verticalScroll = offset
        if self.scrollChild then
            self.scrollChild:ClearAllPoints()
            self.scrollChild:SetPoint("TOPLEFT", self, "TOPLEFT", 0, offset)
        end
        if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self, offset) end
    end
    function f:GetPoint(i) return unpack(self.points[i or 1] or {}) end
    function f:SetShown(shown) self.shown = shown == true end
    function f:Show()
        local changed = not self.shown
        self.shown = true
        if changed and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function f:Hide()
        local changed = self.shown
        self.shown = false
        if changed and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function f:IsShown() return self.shown end
    function f:IsVisible()
        local frame = self
        while frame do
            if not frame.shown then return false end
            frame = frame.parent
        end
        return true
    end
    -- Event registration, as the client keeps it per frame.
    f.events = {}
    function f:RegisterEvent(event) self.events[event] = true end
    function f:UnregisterEvent(event) self.events[event] = nil end
    function f:UnregisterAllEvents() self.events = {} end
    function f:SetScale(scale) self.scale = scale end
    function f:GetEffectiveScale()
        return (self.scale or 1) * (self.parent and self.parent:GetEffectiveScale() or 1)
    end
    function f:GetFrameLevel() return self.frameLevel or 1 end
    function f:SetFrameLevel(level) self.frameLevel = level end
    function f:CreateTexture() return Frame(self) end
    function f:CreateFontString() return Frame(self) end
    return setmetatable(f, { __index = function(_, key)
        if key:match("^Set") or key:match("^Enable") or key:match("^Register") then return Noop end
    end })
end

local function RenderedNameCenter(sample)
    local left = sample.name:GetRect()
    local _, centerY = sample.name:GetCenter()
    local width = sample.nameText:GetWidth()
    local text = math.min(width, sample.nameText:GetStringWidth())
    local justify = sample.nameText.justify
    local inset = justify == "CENTER" and (width - text) / 2 or justify == "RIGHT" and width - text or 0
    return left + inset + text / 2, centerY
end

local function CheckCastClock(layout)
    local sample = { castProgress = Frame(), castTime = Frame(), castTimeText = Frame() }
    local bar, text = sample.castProgress, sample.castTimeText
    bar:SetMinMaxValues(0, 100)
    -- The preview's one motion driver ticks the cast (Layout.TickCast); the
    -- castbar carries no OnUpdate of its own.
    assert(layout.PaintCastTime and layout.TickCast, "cast preview has no running clock")
    layout.PaintCastTime(sample, true, false)
    assert(not bar:GetScript("OnUpdate"), "the castbar runs its own OnUpdate")
    assert(bar:GetValue() == 0 and text:GetText() == "3.0s", "cast did not start at full time")
    layout.TickCast(sample, 0.75)
    assert(bar:GetValue() == 25 and text:GetText() == "2.3s", "fill and countdown did not advance together")
    layout.PaintCastTime(sample, true, true)
    assert(bar:GetValue() == 25 and text:GetText() == "0.8s/3.0s", "format repaint reset or desynchronized the cast")
    layout.TickCast(sample, 2.3)
    assert(bar:GetValue() == 100 and text:GetText() == "3.0s/3.0s", "cast did not hold at completion")
    layout.TickCast(sample, 0.5)
    assert(bar:GetValue() > 0 and bar:GetValue() < 10, "cast did not loop")
    layout.PaintCastTime(sample, false, false)
    assert(not bar:GetScript("OnUpdate") and bar:GetValue() == 65, "layout example did not return to a static fill")
    sample = { static = true, castProgress = Frame(), castTimeText = Frame() }
    sample.castProgress:SetMinMaxValues(0, 100)
    sample.castProgress:SetValue(57)
    layout.PaintCastTime(sample, false, false)
    assert(sample.castProgress:GetValue() == 57 and not sample.castProgress:GetScript("OnUpdate"),
        "comparison plate changed its static fill or installed a timer")
end

local function CheckCenteredNameEdits(P, config, s, m, Render, namesOnly, nameAnchor)
    local get, setMany, rules = P.Get, P.SetMany, P.catalog.nameplates.rules
    P.Get = function(_, key) return config[key] end
    local writes, written = 0
    P.SetMany = function(_, changes)
        writes, written = writes + 1, changes
        for key, value in pairs(changes) do config[key] = value end
        return true
    end
    local read, write
    local editor = setmetatable({ host = { Request = Noop },
        kit = { Add = function(_, _, _, reader, writer) read, write = reader, writer end } }, { __index = P.NameplatesEditor })
    s.cell:SetScale(1.4)
    s.bar:SetSize(144, 20)
    s.bar:SetPoint("CENTER", s.cell, "CENTER", -12, -8)
    s.nameText:SetText("Preview name")
    m.namesOnly, m.nameAnchor, m.barWidth, m.horizontal = namesOnly, nameAnchor, 144, 1
    for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        local prefix = (scope == "enemy" or scope == "neutral") and "enemy" or "friendly"
        local keyX, keyY, center = scope .. "NameOffsetX", scope .. "NameOffsetY", scope .. "CenterName"
        rules[keyX], rules[keyY] = { min = -2048, max = 2048 }, { min = -2048, max = 2048 }
        config[keyX], config[keyY], config[center] = -37, -13, true
        s.prefix, m.scope, m.nameOnlyScope = prefix, scope, namesOnly and scope ~= "friendly" and scope or nil
        editor.sampleKind, editor.scope = prefix, scope
        editor:Bind(s.name, prefix .. ".Name", "Name", prefix .. "NameOffsetX", prefix .. "NameOffsetY", "text")
        Render()
        local x, y = read()
        assert(x == 0 and y == -13, scope .. " centered position exposed a dormant horizontal offset")
        assert(write(x, y + 6) and config[keyX] == -37 and config[keyY] == -7 and config[center],
            scope .. " vertical move left Auto center or overwrote its dormant horizontal offset")
        Render()
        local beforeX, beforeY = RenderedNameCenter(s)
        local beforeWrites = writes
        assert(write(x + 13, y + 6) and writes == beforeWrites + 1 and written[center] == false,
            scope .. " moving sideways did not exit Auto center in the same position write")
        for key in pairs(written) do
            assert(key == center or key == keyX or key == keyY, scope .. " changed another setting when moving the name")
        end
        local freeX, freeY = read()
        assert(freeX == config[keyX] and freeY == config[keyY], scope .. " still read a centered X while its repaint was pending")
        Render()
        local afterX, afterY = RenderedNameCenter(s)
        assert(math.abs(afterX - beforeX - 13) <= .5 and math.abs(afterY - beforeY) <= .5,
            scope .. " switching off Auto center shifted the name beyond the requested move")
        rules[keyX], rules[keyY] = nil, nil
    end
    P.Get, P.SetMany = get, setMany
end

local function CheckCenteredNames(P)
    local config = { enemyLook = 3, neutralLook = 3, friendlyLook = 3, friendlyNpcLook = 3, enemy = true, friendly = true, enemyCenterName = true, friendlyNpcCenterName = true,
        enemyNameOffsetY = -3, neutralNameOffsetY = -3, friendlyNameOffsetY = -3, friendlyNpcNameOffsetY = -3 }
    local previousConfig = P.S.Config
    P.S.Config = function() return config end
    local saved = P.Suite.NameplateText
    local anchor = "RIGHT"
    P.Suite.NameplateText = { Shared = Noop, ResolveSize = function() return 12 end, NameAnchor = function() return anchor end }
    local style = P.Suite.NameplateStyle
    local mirror, place = style.MirrorHeader, style.PlaceMirroredHeader
    style.MirrorHeader = function() return true end
    style.PlaceMirroredHeader = function() error("mirrored header replaced the centered name") end
    local cell = Frame()
    local s = { prefix = "enemy", cell = cell, bar = Frame(cell), name = Frame(cell), nameText = Frame(cell) }
    function s.nameText:SetJustifyH(value) self.justify = value end
    local m = { scope = "enemy", vertical = 1, nativeBarHeight = 20, heightDelta = 6, nameSpacing = 4,
        availableNameWidth = 65, nameAnchor = 1 }
    local function Render()
        m.styled = not (m.npcWorldName or m.skinDisabled) and config[m.scope .. "Look"] ~= 2 and config[s.prefix]
        P.NameplatesPreviewLayout.RenderName(s, m, function(_, fallback) return fallback end,
            function(_, frame, point, anchor, relative, x, y, key)
                frame:SetPoint(point, anchor, relative, x + (config[m.scope .. key .. "OffsetX"] or 0),
                    y + (config[m.scope .. key .. "OffsetY"] or 0))
            end)
    end
    for _, namesOnly in ipairs({ false, true }) do
        m.namesOnly, m.nameOnlyScope = namesOnly, namesOnly and "enemy" or nil
        Render()
        local point = s.name.points[1]
        assert(m.centerName and point[2] == cell and point[4] == 0 and point[5] == 13 and s.nameText.justify == "CENTER",
            "configured name lost the unit center to a manual anchor")
        anchor = nil
        P.NameplatesPreviewDecor.PaintMirroredHeader(s, m)
        anchor = "RIGHT"
    end
    m.scope, m.namesOnly, m.nameOnlyScope = "neutral", false, nil
    Render()
    assert(not m.centerName and s.name.points[1][2] == s.bar and s.nameText.justify == "RIGHT",
        "neutral scope inherited the enemy centering setting")
    m.scope, s.prefix = "friendlyNpc", "friendly"
    Render()
    assert(m.centerName and s.name.points[1][2] == cell)
    m.npcWorldName = true
    Render()
    assert(not m.centerName and s.name.points[1][1] == "CENTER", "world name entered the plate layout")
    m.npcWorldName, m.skinDisabled = false, true
    Render()
    assert(not m.centerName, "disabled skin entered the centered layout")
    m.skinDisabled, config.friendlyNpcLook = false, 2
    Render()
    assert(not m.centerName, "Blizzard look entered the centered layout")
    config.friendlyNpcLook = 3
    style.MirrorHeader, style.PlaceMirroredHeader = mirror, place
    CheckCenteredNameEdits(P, config, s, m, Render, true, 2)
    -- Full health bars: Blizzard's three name places, a chosen name anchor and a mirrored header.
    s.healthText = Frame(cell)
    s.value = Frame(s.healthText)
    s.value:SetText("53%")
    local function RenderHeader()
        Render()
        P.NameplatesPreviewDecor.PaintMirroredHeader(s, m)
    end
    for _, case in ipairs({ { 1 }, { 2 }, { 3 }, { 2, "RIGHT" }, { 1, "TOPLEFT" }, { 2, nil, true } }) do
        anchor = case[2]
        for _, scope in ipairs({ "enemy", "neutral" }) do
            config[scope .. "MirrorHeader"], config[scope .. "TextMode"] = case[3], 2
            config[scope .. "HealthTextOffsetX"], config[scope .. "HealthTextOffsetY"] = 5, 0
        end
        CheckCenteredNameEdits(P, config, s, m, RenderHeader, false, case[1])
        assert(not case[3] or P.NameplatesPreviewDecor.HeaderMirrored({ prefix = "enemy" }, { scope = "enemy", styled = true, nameAnchor = 2, namesOnly = false }),
            "the mirrored header was not part of the check")
    end
    P.S.Config = previousConfig
    P.Suite.NameplateText = saved
end

local function LoadFixedHeaderAPI(host, M, W, T)
    local dir = root .. "/../" .. host .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/"
    local path = dir .. "MSUF_Menu2_Widgets_PreviewDock.lua"
    local file = io.open(path, "rb")
    if file then
        file:close()
        M.Widgets, M.Theme = W, T
        W.RegisterSearchObject = Noop
        T.ReducedMotionEnabled = function() return true end
        assert(loadfile(path))("MSUF", { MSUF2 = M, Require = function() return function(region) return region end end })
        return
    end
    path = dir .. "MSUF_Menu2_Widgets.lua"
    file = assert(io.open(path, "rb"))
    local source = file:read("*a"); file:close()
    local first = assert(source:find("function W.AttachStickyPageHeader(", 1, true))
    local last = assert(source:find("function M.CloseFixedPreviewExpander(", first, true))
    -- Load the production header/expander functions with only their lexical
    -- theme/registration dependencies supplied by the geometry fixture.
    local prelude = [[
        local M, W, T, Tr = ...
        local max, min = math.max, math.min
        local RegisterSearchObject = function() end
        local PixelLayoutRegion = function(region) return region end
    ]]
    assert(loadstring(prelude .. source:sub(first, last - 1), "@" .. path))(M, W, T, function(v) return v end)
end
CreateFrame = function(kind, _, parent)
    local frame = Frame(parent)
    frame.kind = kind
    return frame
end
local cursorX, cursorY, controlDown, pointerHeld = 0, 0, false, true
local altDown = false
function GetCursorPosition() return cursorX, cursorY end
function IsControlKeyDown() return controlDown end
function IsAltKeyDown() return altDown end
function IsModifierKeyDown() return controlDown or altDown end
PixelUtil = { GetPixelToUIUnitFactor = function() return 0.5 end }
function IsMouseButtonDown() return pointerHeld end
IsInInstance = function() return false, "none" end
local function CheckInside(child, parent, message)
    local l, b, r, t = Rect(child)
    local pl, pb, pr, pt = Rect(parent)
    assert(l >= pl and b >= pb and r <= pr and t <= pt, message)
end
local function CheckAbove(upper, lower, gap, message)
    local _, ub = Rect(upper)
    local _, _, _, lt = Rect(lower)
    assert(ub >= lt + gap, message)
end
local function CheckSeparate(first, second, message)
    local l, b, r, t = Rect(first)
    local sl, sb, sr, st = Rect(second)
    assert(r <= sl or sr <= l or t <= sb or st <= b, message)
end
local function CheckButtonLabel(button, expected)
    local label = button._msuf2Label
    assert(label:GetText() == expected, "unexpected button caption: " .. label:GetText())
    assert(label.wordWrap == false, "button label can wrap: " .. expected)
    assert(label:GetWidth() >= label:GetUnboundedStringWidth(), "button label clips: " .. expected)
    CheckInside(label, button, "button label escaped its frame: " .. expected)
end

local function CheckActivation(ui, fixed)
    local layout, passes = ui.LayoutElements, 0
    function ui:LayoutElements()
        passes = passes + 1
        return layout(self)
    end
    fixed.onActivate()
    assert(passes == 0, "opening the dock synchronously laid out the parts list " .. passes .. " times")
    ui.body.scripts.OnSizeChanged(ui.body)
    ui.body.scripts.OnSizeChanged(ui.body)
    RunNextFrame()
    assert(passes == 1, "the settled dock must lay out the parts list once, got " .. passes)
    for _, gesture in ipairs({ "panning", "dragging" }) do
        ui.body.scripts.OnSizeChanged(ui.body)
        ui[gesture] = true
        passes = 0
        RunNextFrame()
        ui[gesture] = nil
        assert(passes == 1, "resize was lost when " .. gesture .. " began before the queued paint")
    end
    ui.LayoutElements = layout
end

local function CheckWindowResize(P, window, ui)
    local resize = assert(window:GetScript("OnSizeChanged"), "the active editor did not hook its host window")
    local layout = P.NameplatesPreviewLayout
    local fit, calls = layout.FitHeight, 0
    layout.FitHeight = function(active)
        assert(active == ui, "a window resize reached another editor")
        calls = calls + 1
        return fit(active)
    end
    -- The host keeps its animation state table on the window until the last resize.
    window._msuf2WindowLayoutAnim = {}
    resize(window)
    assert(calls == 0, "a window animation relaid out the editor mid-transition")
    window._msuf2WindowLayoutAnim = nil
    resize(window)
    assert(calls == 1, "the settled window size did not refit the visible editor")
    layout.FitHeight = fit
end

for _, host in ipairs({ "_repo_backups/6.22", "MidnightSimpleUnitFrames-7.0" }) do
    local shared = { Fallbacks = { Identity = function(v) return v end } }
    assert(loadfile(root .. "/../" .. host
        .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_PreviewHelpers.lua"))("MSUF", {
            MSUF2 = shared, UF = { Clamp01 = function(value, fallback) return value or fallback end },
        })
    for _, useShared in ipairs({ true, false }) do
        local M, W, T = {}, {}, { colors = { muted = { .6, .6, .6 }, text = { 1, 1, 1 }, accent = { .3, .74, 1 } } }
        -- The layout tokens of Menu/Bridge.lua that the loaded menu files read.
        T.spacing, T.indent = { hairline = 1, optical = 2, xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32 }, 16
        T.controlHeights = { button = 24, buttonCompact = 22, buttonMini = 20, input = 26, inputCompact = 20, tab = 24, switchList = 16 }
        function T.PlayAlpha(frame, _, target, _, done)
            frame:SetAlpha(target)
            if done then done() end
        end
        function M.AddTooltip(widget, _, body) widget.tooltipText = body end
        M.PreviewHelpers = useShared and {
            FlowLayerChips = shared.PreviewHelpers.FlowLayerChips,
            CreateLayerButton = shared.PreviewHelpers.CreateLayerButton,
        } or {}
        T.EditorRole = function(_, fallback) return fallback end
        T.Font = function(parent, _, text) local f = Frame(parent); f:SetText(text); return f end
        T.Button = function(parent, text, width, height)
            local f = Frame(parent)
            f:SetSize(width, height)
            local label = T.Font(f, nil, text)
            label:SetHeight(14)
            label:SetPoint("LEFT", f, "LEFT", 12, 0)
            label:SetPoint("RIGHT", f, "RIGHT", -12, 0)
            f._msuf2Label = label
            return f
        end
        M.TrackRefresh = Noop
        -- The inspector's part switch: a host switch bound to its presence.
        W.SwitchAt = function(parent)
            local switch = Frame(parent)
            function switch:SetChecked(on) self.checked = on == true end
            function switch:GetChecked() return self.checked == true end
            return switch
        end
        M.BindBoolWidget = function(_, widget, get, set) widget.bound = { get = get, set = set } end
        M.SetMenuStateValue = function(field, value) M[field] = value end
        M.PreviewSelectionBar = {
            Create = function(body, options)
                body.selectionOptions = options
                local bar = Frame(body); bar:SetHeight(24); body.selection = bar
                -- The host bar's parts, which the page lays out for its column's width.
                for _, part in ipairs({ "openButton", "resetButton", "swatch", "label", "axisX", "axisY" }) do bar[part] = Frame(bar) end
                return bar
            end,
            SetShown = function(body, shown) body.selection:SetShown(shown) end,
            Refresh = Noop,
        }
        function W.SettingsRows(_, parent, options)
            local widgets, controls, y = {}, {}, options.y
            for _, row in ipairs(options.rows) do
                local widget = Frame(parent)
                widget:SetSize(options.width, 30)
                widget:SetPoint("TOPLEFT", parent, "TOPLEFT", options.x, y)
                widget.setting = row
                if row.id then controls[row.id] = widget end
                widgets[#widgets + 1], y = widget, y - 36
            end
            return { list = widgets, controls = controls, bottomY = y }
        end
        LoadFixedHeaderAPI(host, M, W, T)
        local wrapper, headerHost = Frame(), Frame()
        wrapper:SetSize(941, 900)
        headerHost:SetSize(941, 600)
        local ctx = { key = "suite_nameplates", wrapper = wrapper, entry = {} }
        local builder = { y = -12, width = 913 }
        function builder:Section(title, height)
            local section = Frame(wrapper)
            section:SetSize(self.width, height)
            section:SetPoint("TOPLEFT", wrapper, "TOPLEFT", 12, self.y)
            section.title = T.Font(section, nil, title)
            self.y = self.y - height - 12
            return section
        end
        local styleProvider = { AnchorPoints = {}, AnchorLabels = {} }
        assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("MSUF_Suite", styleProvider)
        assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("MSUF_Suite", styleProvider)
        local style = {
            LevelMode = styleProvider.NameplateStyle.LevelMode, SetSlantedSample = Noop,
            Roles = styleProvider.NameplateStyle.Roles, StatusByKey = styleProvider.NameplateStyle.StatusByKey,
            OutlineSize = styleProvider.NameplateStyle.OutlineSize,
            AggroHighlightEnabled = styleProvider.NameplateStyle.AggroHighlightEnabled,
            OutlineOff = styleProvider.NameplateStyle.OutlineOff,
            CompileHighlights = styleProvider.NameplateStyle.CompileHighlights,
            HighlightColor = styleProvider.NameplateStyle.HighlightColor,
            BarSettings = styleProvider.NameplateStyle.BarSettings,
            SharedBars = styleProvider.NameplateStyle.SharedBars,
            MirrorHeader = styleProvider.NameplateStyle.MirrorHeader,
            PlaceMirroredHeader = styleProvider.NameplateStyle.PlaceMirroredHeader,
            CreateBorder = function() return {} end, PaintBorder = Noop,
            NativeBit = function() return false end, NativeToggle = function() return false end,
            ClassicNativePlate = function() return false end,
            AuraCVar = {}, AuraBits = {},
        }
        local values, writes = {}, 0
        for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
            values[scope .. "BarsOverride"] = false
        end
        -- The Suite's preview kit, from the shipped file, on the core namespace it needs.
        local core = { IsSecret = function() return false end, Number = function(v) return type(v) == "number" end,
            InCombat = function() return false end }
        assert(loadfile(root .. "/MSUF_Suite/Core/PreviewKit.lua"))("MSUF_Suite", core)
        local opened, menuActions, menuChecked, menuDisabled
        local inspectorGrids = {}
        local function Menu(label)
            local entry = { label = label }
            local function Add(_, text, isSelected, setSelected)
                local child = Menu(text)
                -- A submenu may repeat a label (the Focus type); the first entry wins.
                if menuActions[text] then return child end
                if type(isSelected) == "function" and setSelected then
                    menuActions[text], menuChecked[text] = setSelected, isSelected
                elseif isSelected then
                    menuActions[text] = isSelected
                end
                return child
            end
            entry.CreateButton, entry.CreateCheckbox, entry.CreateRadio = Add, Add, Add
            entry.CreateDivider, entry.CreateTitle = Noop, Noop
            function entry:SetEnabled(enabled) menuDisabled[self.label] = enabled == false or nil end
            return entry
        end
        local P = { M = M, W = W, T = T, Tr = function(v) return v end,
            -- This sparse frame world has no physical screen metrics (Register.lua's fallback).
            EditorPreviewUnits = function() return 420 end,
            Get = function(_, key) if values[key] ~= nil then return values[key] end; return 1 end,
            Set = function(_, key, value) values[key] = value; writes = writes + 1 end,
            -- One write (one undo step) for every key of a two-key switch.
            SetMany = function(_, changes)
                for key, value in pairs(changes) do values[key] = value end
                writes = writes + 1
                return true
            end,
            Combat = function() return false end,
            Available = function(id) return id == "nameplates" end,
            Edited = function() return false end, -- This layout fixture starts with an empty options edit history.
            SetTranslatedText = function(label, text) label:SetText(text) end,
            SetButtonText = function(button, text) button._msuf2Label:SetText(text) end,
            -- Menu/Bridge.lua's texture marks (the menu fonts have no such glyphs).
            FoldArrow = function(arrow, open) arrow:SetRotation(open and math.pi * 0.5 or 0) return arrow end,
            ArrowIcon = function(button) return button:CreateTexture() end,
            ResetIcon = function(parent, size)
                local icon = parent:CreateTexture()
                icon:SetSize(size, size)
                return icon
            end,
            -- Menu/Bridge.lua's control identity (a one-page part's link rows ask for it).
            Meta = function(_, id, key, classification, sectionId)
                return { settingKey = "msufsuite." .. id .. "." .. key, classification = classification, sectionId = sectionId }
            end,
            Button = function(_, parent, label, x, y, width, onClick)
                local button = T.Button(parent, label, width or 180, 26)
                button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
                button:SetScript("OnClick", onClick)
                return button
            end,
            Text = function(parent, text, x, y, width)
                local label = T.Font(parent, nil, text)
                label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
                label:SetWidth(width or 100)
                return label
            end,
            -- NameplateText: MSUF's shared font in use (no Suite font rows), no text size overrides.
            Suite = { DB = {}, PixelLayoutRegion = function(region) return region end, NameplateStyle = style, AnchorPoints = {}, AnchorLabels = {}, Client = {}, Public = function() return true end,
                Dispatch = function(fn, ...) return fn(...) end,
                NameplateText = { UsesSharedFont = function() return true end, SizeOverrides = {} },
                PreviewKit = core.PreviewKit, NameplateExtensions = { SkinEnabled = function() return true end,
                    CustomNameOnly = function() return false end,
                    SkinKeys = { enemy = "enemy", neutral = "neutralSkinEnabled", friendly = "friendly", friendlyNpc = "friendlyNpcSkinEnabled" } } },
            S = { Config = function() return values end },
            NameplatesEditorMarkers = { TargetActive = function() return false end },
            NameplatesSize = { Build = function(ui, _, parent) ui.sizeBar = Frame(parent); ui.sizeBar:SetHeight(0) end, HealthScope = function(_, side) return side end, Keys = Noop,
                ResetValues = Noop },
            NameplatesWorkspace = { Label = function(kind) return kind end, Refresh = Noop, Kind = Noop },
            MenuWorkspace = { TrackZoomLayout = Noop },
            NameplatesStatus = { IsOffset = function() return false end, Item = function() return nil end },
            NameplateFonts = { UsesSharedFont = function() return true end, HostTypography = function() return false end, TurnsOnItself = function() return false end,
                HostRows = function() return nil end },
            OpenNameplateSetting = function(key) opened = key return true end,
            OpenNameplateStatusSection = function(side) opened = side .. ".status" end,
            OpenNameplateStatusItem = Noop, NameplateStatusTarget = Noop,
            OpenNameplateCastDetail = function(side, tab) opened = side .. "." .. tab return true end,
            AnchoredContextMenu = function(button, populate)
                menuActions, menuChecked, menuDisabled = {}, {}, {}
                populate(button, Menu())
            end,
            -- The section rows, as Menu/Controls.lua builds them (identity included).
            RuleRows = function(_, _, rules)
                local rows = {}
                for _, rule in ipairs(rules) do
                    rows[#rows + 1] = { id = rule.key, label = rule.key, controlId = "menu2." .. rule.key,
                        settingKey = "msufsuite.nameplates." .. rule.key, sectionId = "suite_nameplates_enemyText" }
                end
                return { rows = rows, pending = rules, strings = {} }
            end,
            RuleGrid = function(_, parent, _, _, rules, y, _, _, _, columns, built)
                local entries = {}
                for _, rule in ipairs(rules) do
                    local widget = Frame(parent)
                    widget:SetSize(200, 30)
                    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
                    entries[#entries + 1] = { rule = rule, widget = widget }
                    y = y - 36
                end
                inspectorGrids[#inspectorGrids + 1] = { built = built, entries = entries, columns = columns }
                return y, entries
            end,
        }
        for _, name in ipairs({ "NameplateExtensions", "Catalog/NameplateKindData", "NameplateKinds", "NameplateAuraDisplay" }) do
            assert(loadfile(root .. "/MSUF_Suite/Core/" .. name .. ".lua"))("MSUF_Suite", P.Suite)
        end
        local bridge = {}
        assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", bridge)
        assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", bridge)
        bridge.HostBridge.MenuAction = function(menu, name) return type(menu[name]) == "function" end
        assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenuPages.lua"))("MSUF_Suite", bridge)
        if host == "MidnightSimpleUnitFrames-7.0" then
            M.Theme = T
            local protocol = root .. "/../" .. host .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_HostProtocol.lua"
            assert(loadfile(protocol))("MSUF", { MSUF2 = M })
        end
        assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeChoice.lua"))("MSUF_Suite", bridge)
        M.Widgets = M.Widgets or W
        M.Widgets.PlayMenuClickSound = Noop
        P.HM = bridge.HostBridge.Menu2(M)
        assert(P.HM.mode == (host == "MidnightSimpleUnitFrames-7.0" and "host" or "legacy"))
        M.frame = Frame()
        P.Suite.HostBridge = bridge.HostBridge
        P.PreviewConfig = function(id) return P.S.Config(id) end
        assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewState.lua"))("Options", P)
        assert(loadfile(arg[2] or root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewLayout.lua"))("Options", P)
        CheckCastClock(P.NameplatesPreviewLayout)
        assert(loadfile(arg[4] or root .. "/MSUF_Suite_Options/Menu/PreviewInteraction.lua"))("Options", P)
        IsShiftKeyDown = IsShiftKeyDown or function() return false end
        assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewGroup.lua"))("Options", P)
        assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewSnap.lua"))("Options", P)
        for _, file in ipairs({ "PreviewResize", "PreviewLayerMenu", "PreviewMotion" }) do
            assert(loadfile(root .. "/MSUF_Suite_Options/Menu/" .. file .. ".lua"))("Options", P)
        end
        assert(loadfile(arg[3] or root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesEditorLayers.lua"))("Options", P)
        P.catalog = { nameplates = { rules = {} } }
        P.RuleEnabled = function() return true end
        for _, file in ipairs({ "BasicsView", "BasicsPanel", "ElementList", "ElementListLayout", "ElementListOptions", "ElementListSearch",
            "ElementInspector", "PreviewFields", "EditorRegistry", "EditorSettingRows", "EditorAllSettings", "EditorHomes", "EditorHomesList", "EditorChips",
            "EditorInspector", "EditorOverlay", "EditorNav", "EditorSearch", "EditorSearchHost", "EditorTopBar",
            "EditorShell" }) do
            assert(loadfile(root .. "/MSUF_Suite_Options/Menu/" .. file .. ".lua"))("Options", P)
        end
        local function LoadPages(files)
            for _, file in ipairs(files) do
                assert(loadfile(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_Options/Pages", file) .. ".lua"))("Options", P)
            end
        end
        -- In the TOC's order: the parts registry, the inspector's rows and
        -- overlays before the inspector, the top bar and navigation last.
        LoadPages({ "MergedRows", "NameplatesRegistryData", "NameplatesRegistryData2", "NameplatesRegistryData3", "NameplatesRegistry",
            "NameplatesElements", "NameplatesElementPanel", "NameplatesLayoutTemplates",
            "NameplatesSettingRows", "NameplatesSettingEditors", "NameplatesAllSettings", "NameplatesOverlay",
            "NameplatesInspector", "NameplatesEditorGhosts", "NameplatesEditorTools",
            "NameplatesEditorGeometry" })
        -- This layout fixture checks the parts list of a page without homes (the homes list:
        -- suite_nameplates_homes_contract.lua).
        P.EditorShell.Module("nameplates").spec.homes = nil
        -- A one-page part (owner rule 4) builds its special rows here; they need
        -- the host and the catalog (suite_nameplates_inspector covers them), so
        -- this layout fixture gives each one its label only.
        for name in pairs(P.NameplatesSettingRows.EDITORS) do
            P.NameplatesSettingRows.EDITORS[name] = function(env, row)
                row.label = P.Text(row.frame, name, 16, -2, env.controlWidth)
                return -20
            end
        end
        assert(loadfile(arg[5] or root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesEditor.lua"))("Options", P)
        assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewCanvas.lua"))("Options", P)
        assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewToolbar.lua"))("Options", P)
        assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesMultiPreview.lua"))("Options", P)
        assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewDecor.lua"))("Options", P)
        LoadPages({ "NameplatesPreviewExtras", "NameplatesPreviewMotion", "NameplatesTopBar", "NameplatesNav", "NameplatesSearch" })
        -- This fixture checks which setting the editor asks for; how
        -- NameplatesNav routes these entry points has its own contracts
        -- (suite_nameplates_inspector, suite_nameplates_shell).
        P.OpenNameplateSetting = function(key) opened = key return true end
        P.OpenNameplateStatusSection = function(side) opened = side .. ".status" end
        P.OpenNameplateStatusItem, P.NameplateStatusTarget = Noop, Noop
        P.OpenNameplateCastDetail = function(side, tab) opened = side .. "." .. tab return true end
        CheckCenteredNames(P)
        local ui = P.NameplatesEditor.Create(ctx, builder, {})
        P.NameplatesWorkspace.Kind = function() return ui.scope or ui.sampleKind or "enemy" end
        -- NameplatesPreview installs the sample bar after Editor.Create, before the first tab selection.
        P.Help, M.RegisterControlMetadata = Noop, Noop
        P.NameplatesAuraDraft = { Enabled = function(scope) return scope == "enemy" end }
        LoadPages({ "NameplatesAuraColors" })
        P.BuildNameplatesAuraSamples(ui)
        P.NameplatesNav.AttachPage(ctx, ui)
        local sample = { cell = Frame(ui.stage), bar = Frame(ui.stage), cast = Frame(ui.stage), progress = Frame(ui.stage) }
        P.NameplatesPreviewDecor.Build(ui, sample)
        local body, section = ui.body, ui.body.parent
        local panel = assert(ui.elementPanel, "the preview has no element panel")
        -- Pattern v2: the parts list has no preview squares (the switch is the
        -- one truth). The preview-only layer state they drove stays with the
        -- canvas tools (Hide/Show); a stand-in chip on the part's row (the
        -- Status icons one on its group header) drives the same Layers calls
        -- the squares did, so the layer rules keep their checks here.
        for _, row in ipairs(panel.rows) do assert(not row.eye, "the parts list still has a preview square") end
        local Layers, standIns = P.NameplatesEditorLayers, {}
        local function StandIn(key)
            local parent = key == "status" and panel.headers.icons or nil
            for _, row in ipairs(panel.rows) do if row.def.key == key then parent = row end end
            assert(parent, "missing layer " .. key)
            local chip = CreateFrame("Button", nil, parent)
            chip.layerKey = key
            P.PreviewInteraction.BindLayerClick(chip, function() return Layers.Toggle(ui, key) end, function(setting)
                return P.NameplatesElementPanel.Model.OpenLayer(ui, key, setting)
            end, function() return Layers.Blocked(ui, key) end)
            P.HM.SetCommandAction(chip, { kind = "toggle", historyMode = "none",
                get = function() return Layers.Blocked(ui, key) == nil and ui:LayerOn(key) end,
                set = function(desired)
                    if Layers.Blocked(ui, key) then return false end
                    Layers.SetShown(ui, key, desired == true)
                    ui:Paint()
                    return ui:LayerOn(key) == (desired == true)
                end })
            return chip
        end
        local function Layer(key)
            for _, button in ipairs(ui.layerButtons) do if button.layerKey == key then return button end end
            standIns[key] = standIns[key] or StandIn(key)
            return standIns[key]
        end
        -- No layer square on any row or group header: the old Status icons
        -- header switch is gone with the row squares (the guides button
        -- stays a layer button of the canvas tools).
        assert(panel.headers.icons, "the parts list lost its Status icons group")
        for _, button in ipairs(ui.layerButtons) do
            local parent = button:GetParent()
            for _, row in ipairs(panel.rows) do
                assert(parent ~= row, "a parts list row still has a preview square: " .. tostring(button.layerKey))
            end
            for id, header in pairs(panel.headers) do
                assert(parent ~= header, "the " .. id .. " group header still has a preview square")
            end
        end
        local status = Layer("status")
        assert(panel.title:GetText() == "Parts", "the parts list lost its heading")
        local function Row(key)
            for _, row in ipairs(panel.rows) do if row.def.key == key then return row end end
            error("missing element row " .. key)
        end
        local function CheckPanels(width)
            local columns = P.NameplatesPreviewLayout.Columns(width + 32)
            assert(panel:IsShown() and columns.list > 0, "the parts list left the editor at width " .. width)
            assert(ui.inspector:IsShown(), "the inspector left the editor at width " .. width)
            for _, column in ipairs({ panel, ui.inspector }) do
                if column:IsShown() then
                    CheckInside(column, body, "preview column escaped the preview at width " .. width)
                    for _, region in ipairs({ ui.canvas, ui.tools, ui.selection }) do
                        CheckSeparate(column, region, "preview column overlaps the center at width " .. width)
                    end
                end
            end
        end
        values.enemyLook, values.enemyRaidIcon, ui.sampleKind = 4, true, "enemy"
        values.enemyGlowMode, values.enemyGlowEnabled = 2, true
        values.enemy, values.enemyPowerEnabled = true, true
        values.enemyNpcAuraMode, values.enemyNpcDebuffs = 2, true
        local beforeToggles = writes
        for _, key in ipairs(chips and { "glow", "enemyPower", "auras" } or {}) do
            local button = Layer(key)
            button.scripts.OnClick(button, "LeftButton")
            assert(not ui:LayerOn(key) and writes == beforeToggles, key .. " chip wrote settings instead of hiding the layer")
            button.scripts.OnClick(button, "LeftButton")
            assert(ui:LayerActive(key) and writes == beforeToggles, key .. " chip did not restore the preview")
        end
        if chips then
            local power = Layer("enemyPower")._msuf2CommandAction
            assert(power.set(false) and not power.get() and power.set(true) and power.get() and writes == beforeToggles,
                "power search commands did not toggle preview visibility independently")
            values.enemyPowerEnabled = false
            assert(not power.get() and not power.set(true) and not values.enemyPowerEnabled and writes == beforeToggles,
                "power search command enabled a disabled live feature")
            values.enemyGlowEnabled = false
            local glow = Layer("glow")
            glow.scripts.OnClick(glow, "LeftButton")
            assert(not ui:LayerActive("glow") and opened == "enemyGlowEnabled" and writes == beforeToggles,
                "disabled glow layer did not open its setting")
            values.enemyGlowEnabled = true
        end
        for _, button in ipairs(ui.layerButtons or {}) do
            assert(button.layerKey ~= "fillTexture", "retired texture chip remains")
            assert(not button.settingsLink, "right chevron remains on layer " .. button.layerKey)
        end
        ui.sampleKind = "friendly"
        local before = writes
        for _, key in ipairs(chips and { "focusMarker", "threshold" } or {}) do
            local button = Layer(key)
            button.scripts.OnClick(button, "LeftButton")
        end
        assert(writes == before, "unavailable friendly sample changed enemy settings")
        -- NPC world names have no movable or adjustable nameplate elements.
        values.friendlyNPCs, ui.friendlyElite = 4, true
        for _, key in ipairs({ "level", "target", "name", "targetScale", "raidIcon" }) do
            if chips then
                local button = Layer(key)
                button.scripts.OnClick(button, "LeftButton")
            end
            assert(not ui:LayerAvailable(key), "NPC world-name layer remained editable: " .. key)
        end
        assert(writes == before, "NPC world-name layer chips changed nameplate settings")
        -- The true preview has no captions, so no Guides switch; no Ghost either.
        assert(not ui.guidesButton and not ui.ghostButton and not ui.raidPalette, "the toolbar kept Guides, Ghost or the raid strip")
        for _, entry in ipairs(ui.zoomControls) do
            local caption = P.HM.GetControlLabel(entry[1]):GetText()
            assert(caption ~= "Guides" and caption ~= "Ghost", "the toolbar kept " .. caption)
        end
        local function Upvalue(fn, name)
            for index = 1, 60 do
                local key, value = debug.getupvalue(fn, index)
                if key == name then return value end
                if not key then break end
            end
            error("missing editor helper " .. name)
        end
        local handle = { previewUI = ui }
        assert(not Upvalue(P.NameplatesEditor.Bind, "Write")(ui, handle, 20, 30),
            "NPC world-name nudge wrote nameplate offsets")
        assert(not Upvalue(P.NameplatesEditor.Bind, "CanEdit")(handle), "NPC world name remained selectable")
        handle.IsVisible = function() return true end
        handle.IsShown = handle.IsVisible
        assert(not ui.body.selectionOptions.IsPlaced(handle), "NPC world name remained in the element picker")
        local savedSelect = ui.kit.Select
        ui.kit.Select = function(_, selected) assert(selected == nil, "NPC world name accepted a picker selection") end
        ui:Select(handle)
        ui.kit.Select = savedSelect
        assert(ui.body.selectionOptions.ResetOffsets == false, "the preview requested a duplicate position reset")
        assert(ui:ResetHandle(handle) == false and writes == before, "NPC world-name reset changed nameplate offsets")
        values.friendlyNPCs, ui.friendlyElite = 1, false
        assert(Upvalue(P.NameplatesEditor.Bind, "CanEdit")(handle), "switching back did not restore nameplate interaction")
        ui.sampleKind = "enemy"
        -- Combat start drops the selection only while the preview shows: with
        -- the menu closed the event stays unregistered, and no pull repaints.
        assert(not body.events.PLAYER_REGEN_DISABLED == not body:IsVisible(),
            "combat start registration does not follow the preview's visibility")
        body:Hide()
        assert(not body.events.PLAYER_REGEN_DISABLED, "a hidden preview still repaints on every combat start")
        body:Show()
        assert(body.events.PLAYER_REGEN_DISABLED, "a preview shown again does not end its drag on combat start")
        -- A hidden preview is not painted; showing it again asks for the next frame's paint.
        ui.host.flush()
        local fixed = assert(ctx.entry.pageHeaders[1], "preview was not registered in the fixed header")
        local expander = assert(fixed.previewExpander)
        assert(builder.y == 0, "fixed preview still consumes scrolling content height")
        assert(section:GetHeight() == 162, "compact preview kept the expanded 416px reservation")
        assert(not ui.elementPanel:IsShown() and not ui.inspector:IsShown() and not ui.previewToolbar:IsShown(),
            "compact preview retained expanded controls")
        assert(ui.fitMode and ui.zoom > 0 and ui.zoom <= 1 and ui.stage.scale == 1, "the compact strip did not show the plate 1:1")
        CheckInside(ui.canvas, body, "compact canvas escaped its body")
        fixed:Activate(headerHost, 0)
        M.SetFixedPreviewExpandedPreference(false)
        -- Pinned ownership checks can hide the body before the page wrapper
        -- shows. Compact activation must recover without opening the expander.
        body:Hide()
        CheckActivation(ui, fixed)
        assert(body:IsVisible() and ui.canvas:IsVisible() and ui.stage:IsVisible(),
            "compact activation left the renderer hidden until Expand")
        assert(body:GetFrameLevel() > section:GetFrameLevel(),
            "compact renderer stayed beneath its docked section")
        assert(section:GetParent() == headerHost and expander.expanded and not ui.compact,
            "the page did not open as the editor in its fixed host")
        assert(not expander.button:IsShown() and not ui.hint:IsShown(), "the editor kept the Expand button or the hint row")
        CheckWindowResize(P, M.frame, ui)
        local anchorY = select(4, Rect(section))
        wrapper:SetPoint("TOPLEFT", headerHost, "TOPLEFT", 0, -300)
        assert(select(4, Rect(section)) == anchorY, "scrolling the settings moved the preview")
        M.SetFixedPreviewExpandedPreference(true)
        fixed.onActivate()
        ui:Edit("anchor")
        assert(ui.fitMode and ui.zoom > 0 and ui.stage.scale == ui.zoom, "the expanded editor did not fit the selected plate")
        do
            local canvas, stage = ui.canvas, ui.stage
            local width, height, scale = canvas.GetWidth, canvas.GetHeight, stage.SetScale
            local zoom = ui.zoom
            stage.SetScale = function() error("fit applied an unfinished viewport") end
            canvas.GetWidth = function() return 1 end
            P.NameplatesPreviewLayout.UpdateViewport(ui)
            canvas.GetWidth = width
            canvas.GetHeight = function() return 1 end
            P.NameplatesPreviewLayout.UpdateViewport(ui)
            canvas.GetHeight, stage.SetScale = height, scale
            assert(ui.zoom == zoom, "unfinished viewport overwrote the current zoom")
            P.NameplatesPreviewLayout.UpdateViewport(ui)
            assert(stage.scale == ui.zoom and ui.zoom > 0, "fit did not resume")
        end
        assert(expander.expanded and section:GetHeight() == 624 and not ui.compact,
            "the editor did not keep its fixed header open")
        -- Parts that are off stay in place, dimmed: there is no "Not on the plate" group.
        assert(not panel.offHeader, "the parts list kept the Not on the plate group")
        assert(not chips or Layer("castTarget"):GetParent():IsShown() and Layer("enemyPower"):GetParent():IsShown()
            and Layer("status"):IsVisible() == panel:IsShown(), "editable parts are hidden behind a context filter")
        assert(panel:IsShown() and not ui.dock, "the parts list is not always docked")
        local beforeSampleTools = writes
        assert(ui.auraSamplesBar:IsShown(), "initial Enemy preview lost its DoT samples")
        ui:ShowSample("enemy", "neutral", true)
        assert(not ui.auraSamplesBar:IsShown(), "deferred Neutral preview kept the Enemy DoT samples")
        ui:ShowSample("enemy", "enemy")
        assert(ui.auraSamplesBar:IsShown(), "returning to Enemy lost its DoT samples")
        ui:Edit("anchor")
        ui.aggroSample = false
        -- The sample switches moved off the canvas into the Compare all menu.
        assert(not ui.sampleButtons and not ui.targetStateButton, "the canvas still carries sample chips")
        local function PreviewMenu()
            Click(ui.previewToolbar.sample)
            assert(not menuChecked["Compare all"], "Compare all is back in the Sample menu")
        end
        local function MenuToggle(label)
            PreviewMenu()
            assert(menuActions[label], "the Sample menu has no " .. label)()
        end
        -- The default sample is not the target (the plain border shows): Target makes it the target.
        PreviewMenu()
        assert(menuChecked.Target() == false, "the default sample is the target")
        MenuToggle("Target")
        assert(ui.targetSample == true, "Target did not make the sample the target")
        PreviewMenu()
        assert(menuChecked.Target() == true, "the menu does not show Target as on")
        MenuToggle("Focus")
        assert(ui.focusSample == true, "Focus did not make the sample the focus")
        MenuToggle("Focus")
        assert(ui.focusSample == false, "Focus did not take the focus away")
        -- The new states: Mouseover, Out of combat (and Interrupted while interrupt feedback is on).
        MenuToggle("Mouseover")
        assert(ui.mouseoverSample == true and P.NameplatesPreviewState.Get(ui, "mouseover"), "Mouseover did not change the sample")
        MenuToggle("Mouseover")
        MenuToggle("Out of combat")
        assert(ui.opacitySample == true, "Out of combat did not change the sample")
        MenuToggle("Out of combat")
        assert(not menuActions.Interrupted, "Interrupted is offered without interrupt feedback")
        MenuToggle("Casting")
        assert(ui.castingSample == false and not ui.uninterruptible, "Casting did not stop the sample cast")
        MenuToggle("Uninterruptible")
        assert(ui.castingSample and ui.uninterruptible, "Uninterruptible did not start a guarded cast")
        MenuToggle("Aggro")
        assert(ui.aggroSample == true, "Aggro did not change the sample")
        MenuToggle("Quest")
        assert(ui.questSample and not ui.enemyPlayer, "Quest did not choose the quest NPC")
        -- The raid mark is a submenu ("Raid mark >": none or one of the eight
        -- marks, each with a tooltip); the default sample shows the skull.
        PreviewMenu()
        assert(menuChecked["No raid mark"]() == false and ui:LayerActive("raidIcon"), "the default sample hid the raid mark")
        menuActions["No raid mark"]()
        assert(ui.raidMarked == false and not ui:LayerActive("raidIcon"), "No raid mark kept the mark in the sample")
        PreviewMenu()
        local star = assert(menuActions["|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:14:14|t Star"],
            "the raid mark submenu has no star")
        star()
        assert(ui.raidMarked and ui.raidIndex == 1 and ui:LayerActive("raidIcon"), "a raid mark from the submenu did not show")
        MenuToggle("Player")
        assert(ui.enemyPlayer and not ui.questSample, "Type did not replace the quest NPC with the player sample")
        MenuToggle("Boss with aggro")
        assert(ui.sampleScenario.label == "Boss with aggro" and ui.previewRole == 4 and ui.targetSample and ui.aggroSample
            and ui.raidMarked and not ui.enemyPlayer and not ui.castingSample, "the boss scenario did not apply together")
        MenuToggle("Custom")
        assert(not ui.sampleScenario and writes == beforeSampleTools, "sample controls wrote to the profile")
        -- The All nameplates preview: no Sample menu there; the kind tabs (not a toolbar button) lead back.
        ui.groupPreviewEnabled = true
        ui.previewToolbar:Refresh()
        assert(not ui.previewToolbar.sample:IsShown() and not ui.previewToolbar.actions.single,
            "the All nameplates preview kept the Sample menu or the old Single preview button")
        ui.groupPreviewEnabled = nil
        ui.previewToolbar:Refresh()
        -- Clear the custom example before checking the other entry points below.
        ui:ShowSample("friendly", "friendly")
        ui:ShowSample("enemy", "enemy")
        ui:Edit("anchor")
        assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreview.lua"))("Options", P)
        -- No caption above the plate: the sample paints its name only.
        local RenderSampleName = Upvalue(P.NameplatesPreview.Render, "RenderSampleName")
        local nameSample = { prefix = "enemy", state = { target = true }, name = Frame(), nameText = Frame() }
        RenderSampleName({ LayerOn = function() return true end }, nameSample,
            { scope = "enemy", descriptor = { label = "Caster", sample = "Example caster" } })
        assert(nameSample.nameText:GetText() == "Example caster" and not nameSample.title, "the sample kept a caption")

        local RenderVisibility = Upvalue(P.NameplatesPreview.Render, "RenderVisibility")
        local RenderCastAndAuras = Upvalue(P.NameplatesPreview.Render, "RenderCastAndAuras")
        local castSample = { prefix = "enemy", state = { cast = true }, cell = Frame(ui.stage),
            bar = Frame(), cast = Frame(), buffs = Frame(), auras = Frame(), control = Frame(), softTarget = Frame() }
        castSample.softIcon = Frame(castSample.softTarget)
        castSample.castProgress = Frame(castSample.cast)
        castSample.castProgress:SetMinMaxValues(0, 100)
        castSample.castTime, castSample.castName = Frame(castSample.castProgress), Frame(castSample.castProgress)
        castSample.castTimeText = Frame(castSample.castTime)
        local metrics = { scope = "enemy", castX = 0, nativeBarHeight = 20, castSpacing = 2, iconWidth = 14, iconHeight = 14,
            nameAnchor = 1, controlGap = 0, styled = true }
        castSample.metrics = metrics
        local previousCVar, previousLook = C_CVar, values.enemyLook
        local previousConstants, previousPadding = NamePlateConstants, GetCVarNumberOrDefault
        local nativeCast = "0"
        C_CVar = { GetCVar = function(key) return key == "nameplateShowCastBars" and nativeCast or nil end }
        NamePlateConstants, GetCVarNumberOrDefault = {}, function() return 0 end
        values.enemyLook, ui.castingSample = 2, nil
        ui.sampleCells = { enemy = castSample.cell }
        local function RenderCast()
            P.NameplatesPreviewState.Resolve()
            metrics.view = P.NameplatesPreviewState.View(metrics.scope)
            RenderVisibility(ui, castSample, metrics)
            RenderCastAndAuras(ui, castSample, metrics)
        end
        ui.renderers[#ui.renderers + 1] = RenderCast
        ui.layers.castTime = false
        ui:Paint()
        assert(not castSample.cast:IsShown(), "default sample ignored the hidden Blizzard castbar")
        MenuToggle("Casting")
        assert(metrics.castDemo and castSample.cast:IsShown() and castSample.castTime:IsShown() and writes == beforeSampleTools,
            "Casting did not reveal a demo and countdown through the preview layers without changing settings")
        local progress = castSample.castProgress
        assert(castSample.animateCast and not progress:GetScript("OnUpdate"), "the renderer did not hand the demo clock to the driver")
        P.NameplatesPreviewLayout.TickCast(castSample, 1.5)
        assert(progress:GetValue() == 50 and castSample.castTimeText:GetText() == "1.5s", "rendered demo lost synchronization")
        nativeCast = "1"
        ui:Paint()
        assert(not metrics.castDemo and castSample.cast:IsShown() and not castSample.castTime:IsShown(),
            "an ordinary visible cast continued to override Blizzard's settings")
        nativeCast = "0"
        ui:Paint()
        assert(not castSample.cast:IsShown(), "expired demo override outlived a change to the native castbar setting")
        MenuToggle("Casting")
        MenuToggle("Casting")
        assert(not castSample.cast:IsShown() and not castSample.animateCast, "Casting did not stop the explicit demonstration")
        ui.castSample, ui.interruptedSample = "Cast", true
        ui:Paint()
        assert(castSample.cast:IsShown() and progress:GetValue() == 65 and not castSample.animateCast,
            "the interrupted layout sample started an ordinary cast loop")
        -- Editing a castbar part keeps the cast playing (no freeze).
        ui.castSample, ui.interruptedSample, ui.castingSample = "CastText", nil, nil
        ui:Paint()
        assert(castSample.cast:IsShown() and castSample.animateCast, "editing the castbar froze the cast")
        ui.castSample, ui.interruptedSample, ui.castingSample = nil, nil, false
        metrics.namesOnly = true
        ui:Paint()
        PreviewMenu()
        assert(menuDisabled.Casting and menuDisabled.Uninterruptible and not P.NameplatesEditorTools.ToggleSample(ui, "castingSample"),
            "names-only sample offered a cast it cannot display")
        ui.renderers[#ui.renderers] = nil
        C_CVar, values.enemyLook, ui.sampleCells, ui.castingSample, ui.layers.castTime = previousCVar, previousLook, nil, nil, nil
        NamePlateConstants, GetCVarNumberOrDefault = previousConstants, previousPadding
        ui:Paint()
        local RenderTarget = Upvalue(P.NameplatesPreview.Render, "RenderTarget")
        local targetSample = { level = Frame(), state = { target = true } }
        local targeted
        P.NameplatesEditorMarkers.PaintTarget = function(_, shown) targeted = shown end
        local statusKeys = { "level", "classification", "raidIcon", "target", "eliteMarker", "questMarker",
            "focusMarker", "threshold", "softTarget", "threatFlash", "threatHighlight" }
        status = status or { scripts = { OnClick = function(_, mouse)
            if mouse == "RightButton" then return P.NameplatesEditorLayers.Focus(ui, "markers", "status") end
            P.NameplatesEditorLayers.Toggle(ui, "status")
        end } }
        status.scripts.OnClick(status, "LeftButton")
        for _, key in ipairs(statusKeys) do
            assert(not ui:LayerOn(key), "Status icons toggle missed " .. key)
        end
        RenderTarget(ui, targetSample, {})
        assert(not targeted, "target arrows remained visible with Status icons disabled")
        assert(ui:LayerOn("cast") and ui:LayerOn("name"), "Status icons toggle hid other elements")
        status.scripts.OnClick(status, "LeftButton")
        for _, key in ipairs(statusKeys) do assert(ui:LayerOn(key), "Status icons toggle did not restore " .. key) end
        RenderTarget(ui, targetSample, {})
        assert(targeted, "Status icons toggle did not restore the target arrows")
        local beforeStatus = writes
        status.scripts.OnClick(status, "RightButton")
        assert(opened == "enemy.status" and writes == beforeStatus, "Status icons right-click did not open its settings")

        P.PreviewNameplateStatus("RaidIcon")
        assert(ui.statusSample == "RaidIcon", "previewing a status icon stopped selecting it")
        ui.aggroSample = false
        P.PreviewNameplateStatus("Aggro")
        assert(ui.aggroSample and not ui.statusSample and writes == beforeStatus, "Aggro isolated the status sample or changed settings")
        -- A row is offered while it is placed (the list itself folds into the Part picker on narrow pages).
        local function Offered(key)
            local part = P.NameplatesRegistry.Part(key)
            local owner = part.checklistParent or part
            local def = P.NameplatesElements.BY_KEY[owner.key]
            if not (def and P.NameplatesElements.Applies(ui, def)) then return false end
            P.ElementList.Reveal(ui.elementPanel, def)
            return Row(owner.key):IsShown()
        end
        assert(Offered("name") and Offered("castTarget"), "Aggro changed which parts are offered")
        P.PreviewNameplateStatus("RaidIcon")
        values.enemyHighlightAggro, values.enemyHighlightAggroOverride = true, true
        -- The Aggro border row resolves the plate's state from the selected part.
        Click(Row("aggroBorder"))
        assert(P.NameplatesPreviewState.Get(ui, "aggro") and ui.stateOverride and ui.stateOverride.aggro
            and ui.statusSample == "RaidIcon", "the Aggro border must combine with the selected raid marker")
        if chips then
            Click(Layer("aggroBorder"))
            assert(P.NameplatesPreviewState.Get(ui, "aggro") and not ui:LayerOn("aggroBorder") and writes == beforeStatus,
                "the Aggro border eye changed the sample scenario or wrote the profile")
        end
        local beforeLink = writes
        P.NameplatesEditorLayers.Focus(ui, "castbar", "castTarget")
        assert(opened == "enemyCastSpellTarget" and writes == beforeLink, "the castbar target opened the wrong setting")
        ui.sampleKind = "friendly"
        ui:Paint()
        assert(not Offered("enemyPower") and not Offered("aggroBorder") and Offered("castTarget"),
            "friendly scope shows enemy controls or misses its own layers")
        P.NameplatesEditorLayers.Focus(ui, "castbar", "castTarget")
        assert(opened == "friendly.spell" and writes == beforeLink, "friendly cast link jumped to enemy settings")
        ui.sampleKind = "enemy"
        ui:Edit("anchor")
        -- The plate switch writes the profile and moves the row; a choice
        -- comes back with the mode it had; a locked switch writes nothing.
        local rules = P.catalog.nameplates.rules
        rules.enemyNameVisible = { key = "enemyNameVisible", default = true, label = "Show name" }
        rules.enemyCastEnabled = { key = "enemyCastEnabled", default = 2, choices = { "Keep", "Show", "Hide" }, label = "Castbar" }
        values.enemyNameVisible, values.enemyCastEnabled = true, 1
        ui:Paint()
        local nameRow, castRow = Row("name"), Row("cast")
        assert(nameRow.switch:IsShown() and nameRow.switch.on == true and not nameRow.action, "name has no plate switch")
        local beforePlate = writes
        local nameY = select(5, nameRow:GetPoint(1))
        nameRow.switch.scripts.OnClick(nameRow.switch)
        assert(values.enemyNameVisible == false and writes == beforePlate + 1, "the switch did not take the name off the plate")
        assert(nameRow.switch.on == false and select(5, nameRow:GetPoint(1)) == nameY,
            "the name did not stay in place, switched off")
        nameRow.switch.scripts.OnClick(nameRow.switch)
        assert(values.enemyNameVisible == true and nameRow.switch.on == true, "the switch did not put the name back")
        local visibility = P.NameplatesRegistry.Setting("enemyCastEnabled")
        assert(not castRow.switch:IsShown() and P.NameplatesRegistry.RowId(visibility, "enemyCastEnabled") == "enemyCastEnabled",
            "without homes, the three-way castbar visibility choice needs its own row")
        local elementPanel = P.NameplatesElementPanel
        assert(elementPanel.SetPresence(ui, castRow.def, false) and values.enemyCastEnabled == 3,
            "castbar presence could not hide the castbar")
        assert(elementPanel.SetPresence(ui, castRow.def, true) and values.enemyCastEnabled == 1,
            "restoring castbar presence lost its prior visibility choice")
        P.RuleEnabled = function() return false, "Locked for this look." end
        assert(P.NameplatesElements.Locked(ui, castRow.def) == "Locked for this look.", "a locked switch has no reason")
        local beforeLocked = writes
        assert(not elementPanel.SetPresence(ui, castRow.def, false)
            and values.enemyCastEnabled == 1 and writes == beforeLocked, "locked castbar presence wrote the profile")
        P.RuleEnabled = function() return true end
        assert(Row("health").lock and not Row("health").switch, "the health bar offered to leave the plate")
        -- Every plate kind owns its outline settings. Editing enemy leaves the other kinds intact.
        for key, suffix in pairs({ glow = "GlowEnabled", shadow = "ShadowEnabled", outerFrame = "OuterFrame" }) do
            local enemy, neutral = "enemy" .. suffix, "neutral" .. suffix
            values[enemy], values[neutral] = true, true
            rules[enemy], rules[neutral] = { key = enemy, default = true }, { key = neutral, default = true }
            ui:Paint()
            local action = Row(key).switch
            Click(action)
            assert(values[enemy] == false and values[neutral] == true, "Remove affected the wrong " .. key .. " setting")
            Click(action)
            assert(values[enemy] == true and values[neutral] == true, "Add did not restore the enemy " .. key .. " setting")
            rules[enemy], rules[neutral] = nil, nil
        end
        Click(Row("auras"))
        assert(not panel.positions.auras and not panel.positions.icons,
            "a position menu came back next to the element rows")
        -- The shared aura text placement is a row of its own now. It shows on
        -- the custom aura groups, so it is on the plate with one of them.
        values.auraEnemyCustom1Visible = true
        Click(Row("auraCountdown"))
        assert(ui.sharedAuraText == true and ui.auraSample == "CustomOneTime",
            "the shared aura countdown row did not edit the shared placement")
        -- The list names parts as the registry does (one name in list, inspector and preview).
        assert(Row("auraStacks").label == "Aura stacks", "docked list lost the shared aura stacks row")
        values.auraEnemyCustom1Visible = nil
        nameRow.scripts.OnClick(nameRow, "LeftButton")
        assert(ui.inspectedKey == "name", "a row click did not inspect its element")
        local selectionTools = assert(ui.selectedTools)
        local beforeSelectedActions = writes
        -- No name chip: the part's name is its list row and the inspector's title.
        assert(selectionTools:IsVisible() and not selectionTools.title and ui.inspector.title:GetText() == "Name",
            "the selection toolbar did not show the inspected name's tools, or kept a name chip")
        -- No Settings or Open settings (owner rule 2): the click that selected
        -- the element already shows its part in the inspector; Layer is the
        -- two stacked squares (rule 6), no caption.
        assert(not selectionTools.settings and selectionTools.layer and selectionTools.layer.text ~= "Layer",
            "the selected element's tools kept a Settings button or a text Layer button")
        for _, button in ipairs(selectionTools.buttons) do
            local label = P.HM.GetControlLabel(button)
            local text = label and label:GetText() or ""
            assert(not text:find("[Ss]ettings"), "the selected element's tools lead to the settings: " .. text)
        end
        assert(not selectionTools.eye and not selectionTools.plate,
            "the selected toolbar repeats the docked list's actions or kept the preview-only Hide")
        if nameRow.eye then
            Click(nameRow.eye)
            assert(not ui:LayerOn("name") and values.enemyNameVisible and writes == beforeSelectedActions,
                "the list's square changed the profile")
            Click(nameRow.eye)
            assert(ui:LayerOn("name") and values.enemyNameVisible and writes == beforeSelectedActions,
                "the list's square did not restore the sample")
        end
        Click(nameRow.switch)
        assert(values.enemyNameVisible == false and writes == beforeSelectedActions + 1 and selectionTools:IsVisible()
            and nameRow.switch.on == false, "the list's switch did not stay after removing the name")
        Click(nameRow.switch)
        assert(values.enemyNameVisible and writes == beforeSelectedActions + 2
            and nameRow.switch.on == true, "the list's switch did not put the name back")
        ui.kit.opts.escape()
        assert(ui.inspectedKey == nil and not selectionTools:IsShown(), "Escape kept the inspected element or its toolbar")
        rules.enemyNameVisible, rules.enemyCastEnabled = nil, nil
        if host == "MidnightSimpleUnitFrames-7.0" then
            local click = expander.button:GetScript("OnClick")
            click()
            assert(ui.compact and section:GetHeight() == 162 and not section:DoesClipChildren())
            RunNextFrame()
            assert(not ui.compact and section:GetHeight() == 624 and not section:DoesClipChildren(),
                "a compact command left the page without its editor")
            assert(select(4, Rect(section)) == anchorY, "toggling the preview moved the fixed header")
        end
        for _, width in ipairs({ 604, 728, 868, 1068, 1368, 1568, 604 }) do
            section:SetWidth(width + 32)
            fixed.originalWidth = width + 32
            expander:Open()
            body.scripts.OnSizeChanged(body)
            local fit = ui.zoomControls[1][1]
            -- The selected handle is the name's: the inspector shows its part.
            handle._label, handle._key = "Enemy Name", "enemy.Name"
            for _, fontScale in ipairs({ 1, 1.35 }) do
                body._selectedHandle = nil
                ui:RefreshSelection()
                fit._msuf2Label.charWidth = 6 * fontScale
                local fitCaption = fontScale > 1 and "Einpassen" or "Fit"
                fit._msuf2Label:SetText(fitCaption)
                body._selectedHandle = handle
                ui:RefreshSelection()
                assert(panel:IsShown(), "the parts list left the editor after resizing")
                for _, button in ipairs(ui.layerButtons) do
                    if button.fs then button.fs.charWidth = 6 * fontScale end
                end
                local label = chips and Layer("health").fs
                if label then label:SetText(fontScale > 1 and "Langer lokalisierter Lebensbalken" or "Blizzard health") end
                ui:Paint()
                CheckButtonLabel(fit, fitCaption)
                CheckPanels(width)
                CheckInside(ui.canvas, body, "canvas escaped preview at width " .. width)
                CheckAbove(ui.tools, ui.selection, 5, "zoom tools overlap selection")
                CheckAbove(ui.canvas, ui.tools, 4, "canvas overlaps toolbar")
                assert(ui.canvas:GetHeight() > 80, ("canvas was %.0f at width %d, font scale %.2f (tools %.0f)")
                    :format(ui.canvas:GetHeight(), width, fontScale, ui.tools:GetHeight()))
                assert(not ui.contextButton, "preview still has the outdoor/dungeon switch")
                CheckInside(selectionTools, ui.canvas, "selection toolbar clips")
                -- The shared preview toolbar heads the preview column: above the canvas, as wide.
                local toolbar = ui.previewToolbar
                CheckAbove(toolbar, ui.canvas, 4, "the preview toolbar overlaps the canvas")
                CheckSeparate(selectionTools, toolbar, "selection toolbar overlaps the preview toolbar")
                assert(math.abs(toolbar:GetWidth() - ui.canvas:GetWidth()) < .5, "the preview toolbar is not as wide as the canvas")
                CheckInside(toolbar.sample, toolbar, "the Sample menu left the preview toolbar")
                local previous
                for _, entry in ipairs(ui.zoomControls) do
                    local control = entry[1]
                    CheckInside(control, ui.tools, "zoom control clips")
                    if previous then CheckSeparate(previous, control, "zoom controls overlap") end
                    previous = control
                end
                if panel:IsShown() then
                    local pl, _, pr = Rect(panel)
                    for _, row in ipairs(panel.rows) do
                        if row:IsVisible() then
                            local l, _, r = Rect(row)
                            assert(l >= pl and r <= pr, "element row escapes its panel: " .. row.def.key)
                        end
                    end
                    local clip = panel.clip
                    assert(panel.contentHeight > clip:GetHeight(), "the element list should scroll at the expanded height")
                    panel.offset = 0
                    clip.scripts.OnMouseWheel(clip, -1)
                    assert(panel.offset > 0, "the wheel did not scroll the element list")
                    for _ = 1, 100 do clip.scripts.OnMouseWheel(clip, -1) end
                    assert(math.abs(panel.offset - (panel.contentHeight - clip:GetHeight())) < .01,
                        "the element list scrolled past its end")
                    clip.scripts.OnMouseWheel(clip, 100)
                    assert(panel.offset == 0, "the element list scrolled above its start")
                end
                if ui.inspector:IsShown() then
                    assert(ui.inspector.title:GetText() == "Name", "the inspector does not show the selected part")
                    local link = ui.inspector.allSettings
                    if link and link:IsShown() then CheckInside(link, ui.inspector, "the inspector's all settings link clips") end
                end
                if ui.backgroundButton and ui.backgroundButton:IsShown() then
                    CheckInside(ui.backgroundButton, ui.previewToolbar, "the background picker left the preview toolbar")
                end
            end
            body._selectedHandle = nil
            assert(panel.find and panel.find.box:GetParent() == panel, "the search field is missing from the parts list")
            if ui.inspector:IsShown() then
                rules.enemyNameVisible = { key = "enemyNameVisible", default = true, label = "Show name" }
                rules.enemyNameSize = { key = "enemyNameSize", default = 0, label = "Name size" }
                -- A plain Basics setting of the name, so its Basics build a grid row.
                rules.enemyCenterName = { key = "enemyCenterName", default = false, label = "Center name" }
                Click(nameRow)
                local inspector = ui.inspector
                assert(not inspector.plate and not inspector.settings and not inspector.reset and not inspector.templates,
                    "the inspector repeats actions already on the list or selection toolbar")
                -- The name's page (owner rule 4: Basics only on a big part, else its
                -- All settings): its text size is edited in the preview (owner
                -- rule), so the page shows the one geometry line / row with "Select
                -- in preview" and no size slider; its switch is the parts list's alone.
                for _, grid in ipairs(inspectorGrids) do
                    for _, entry in ipairs(grid.entries) do
                        assert(entry.rule.key ~= "enemyNameSize", "the name's size is still a slider")
                    end
                end
                assert(inspector.switch == nil, "the header still has a switch: the parts list's is the part's one")
                if inspector.basicsTab:IsShown() then
                    -- Basics rows are built once without their search identity.
                    local basicsPanel = inspector.current
                    local geometryKeys = basicsPanel and basicsPanel.geometryKeys or {}
                    local hasSize = false
                    for _, key in ipairs(geometryKeys) do if key == "enemyNameSize" then hasSize = true end end
                    assert(basicsPanel and basicsPanel.geometryLine and hasSize and basicsPanel.geometryButton,
                        "the inspector did not show the name's geometry line")
                    -- The name panel's own grid (its rows sit inside that panel).
                    local function Inside(frame, ancestor)
                        while frame do
                            if frame == ancestor then return true end
                            frame = frame:GetParent()
                        end
                        return false
                    end
                    local grid
                    for _, candidate in ipairs(inspectorGrids) do
                        local first = candidate.entries[1]
                        if first and Inside(first.widget, basicsPanel) then grid = candidate end
                    end
                    assert(grid and grid.built and #grid.built.rows > 0, "the name's Basics built no grid of their own")
                    local centered = false
                    for _, entry in ipairs(grid.entries) do
                        if entry.rule.key == "enemyCenterName" then centered = true end
                    end
                    assert(centered, "the name's Basics lost its Center name row")
                    for _, row in ipairs(grid.built.rows) do
                        assert(row.catalog == false and not row.controlId and not row.settingKey and not row.sectionId,
                            "an inspector row kept the section's search identity: " .. row.id)
                    end
                    for _, entry in ipairs(grid.entries) do
                        assert(entry.widget._msuf2ControlPartOf == inspector, "an inspector control joined the search catalog")
                    end
                    assert(inspector.current and inspector.current:IsShown() and inspector.contentHeight > 0
                        and not inspector.empty:IsShown(), "the name's basics are not on show")
                else
                    local page = P.NameplatesAllSettings.Current(ui)
                    assert(page and page.part.key == "name" and inspector.allHolder:IsShown(), "the name's one page is not on show")
                    -- The name's size is edited in the preview only (owner 2026-12-01): no row in the inspector.
                    local size = page.rowByKey.enemyNameSize
                    assert(not size or size.spec.note, "the inspector shows a row for the name's size")
                    assert(page.rowByKey.enemyCenterName, "the name's page lost its Center name row")
                end
                local built = #inspectorGrids
                Click(nameRow)
                assert(#inspectorGrids == built, "the inspector rebuilt the same basics")
                body._selectedHandle = nil
                ui.kit.opts.escape()
                assert(inspector.title:GetText() == "Whole nameplate", "an empty selection does not show the whole nameplate")
                rules.enemyNameVisible, rules.enemyNameSize, rules.enemyCenterName = nil, nil, nil
            end
            expander:Close()
            CheckInside(ui.canvas, body, "collapse retained expanded canvas anchors")
            assert(not ui.selection:IsShown() and not ui.tools:IsShown() and not ui.elementPanel:IsShown()
                and not ui.inspector:IsShown(), "collapse retained interactive controls over the settings")
            RunNextFrame()
            M.SetFixedPreviewExpandedPreference(false)
            fixed:Deactivate()
            headerHost:SetFrameLevel(headerHost:GetFrameLevel() + 7)
            fixed:Activate(headerHost, 0)
            body:Hide()
            fixed.onActivate()
            assert(not ui.compact and expander.expanded and body:IsVisible() and ui.stage:IsVisible(),
                "cached activation did not restore the editor")
            assert(body:GetFrameLevel() > section:GetFrameLevel(),
                "cached compact renderer did not follow its new header level")
            M.SetFixedPreviewExpandedPreference(true)
        end
        fixed:Deactivate()
        assert(not section:IsShown() and not expander.expanded, "leaving the page retained its fixed preview")
        fixed:Activate(headerHost, 0)
        fixed.onActivate()
        assert(section:IsShown() and not ui.compact and section:GetParent() == headerHost,
            "returning to the page did not restore the editor")
        expander:Open()
        body.scripts.OnSizeChanged(body)
        local function SampleHandle(parent, id, x, y, w, h, scale)
            local widget = Frame(parent)
            widget:SetSize(w, h)
            widget:SetScale(scale or 1)
            widget:SetPoint("CENTER", parent, "CENTER", x, y)
            ui:Bind(widget, id, id, "x", "y", "test")
            return widget
        end
        local hp = SampleHandle(ui.stage, "enemy.Health", -35, 10, 100, 20)
        local cast = SampleHandle(ui.stage, "enemy.Cast", 260, -180, 80, 36, 1.25)
        local idleSide = Frame(ui.stage)
        idleSide:Hide()
        local hidden = SampleHandle(idleSide, "friendly.Health", 900, 1200, 100, 20)
        assert(hidden:IsShown() and not body.selectionOptions.IsPlaced(hidden), "Tab can select a hidden-side layer")
        ui:Select(hidden)
        assert(not body._selectedHandle, "an invisible frame was selected")
        ui:Select(hp)
        assert(body._selectedHandle == hp and body.selectionOptions.IsPlaced(hp), "visible health handle could not be selected")

        ui.sampleCells = { enemy = ui.stage }
        ui.stage.previewCastAllowed = true
        P.catalog.nameplates.rules.enemyCastEnabled = { key = "enemyCastEnabled", choices = { "Keep", "Show", "Hide" } }
        values.enemyCastEnabled, ui.castingSample = 3, false
        cast:Hide()
        ui:Paint()
        -- A part that is off is not drawn: no ghost, no dashed box.
        assert(not cast.previewGhost and not ui.ghostButton, "the preview drew a ghost of an off part")
        values.enemyCastEnabled = 2
        ui.castSample, ui.castingSample = nil, false
        cast:Show()
        ui:Paint()
        ui:Select(cast)
        cast:Hide()
        ui:Paint()
        assert(not body._selectedHandle and ui.inspectedKey == "cast", "hiding the cast lost the inspected element")
        cast:Show()
        ui:Paint()
        assert(body._selectedHandle == cast, "showing the cast did not restore its exact selected handle")

        local fit = ui.zoomControls[1][1]
        local actual = ui.zoomControls[2][1]
        local zoomIn = ui.zoomControls[4][1]
        actual.scripts.OnClick(actual)
        ui.panX, ui.panY = 58, -27
        ui:Paint()
        zoomIn.scripts.OnClick(zoomIn)
        assert(ui.zoom == 1.25, "zoom control did not use Unit Frame steps")
        local canvasX, canvasY = ui.canvas:GetCenter()
        local function CheckStage(x, y)
            local sx, sy = ui.stage:GetCenter()
            assert(math.abs(sx * ui.zoom - canvasX - x) < .01 and math.abs(sy * ui.zoom - canvasY - y) < .01,
                "stage position drifted after zoom")
        end
        CheckStage(58, -27)
        local forwarded = 0
        M.ForwardMenuScrollWheel = function(delta) forwarded = forwarded + delta end
        hp.scripts.OnMouseWheel(hp, 1)
        assert(forwarded == 1 and ui.zoom == 1.25, "ordinary wheel failed to scroll the page")
        controlDown = true
        ui.canvas.scripts.OnMouseWheel(ui.canvas, 1)
        assert(ui.zoom == 1.50 and forwarded == 1, "Ctrl+wheel did not zoom")
        cursorX, cursorY, pointerHeld = 100, 60, true
        hp.scripts.OnMouseDown(hp, "LeftButton")
        local input = ui.view.input
        assert(input.button and not ui.kit.drag, "Ctrl+drag hit the element rather than the canvas")
        cursorX, cursorY = 120, 50
        input.driver.scripts.OnUpdate(input.driver)
        hp.scripts.OnMouseUp(hp, "LeftButton")
        hp.scripts.OnClick(hp, "LeftButton")
        assert(not input.button and not input.driver.scripts.OnUpdate, "canvas pan was not released")
        CheckStage(78, -37)
        controlDown = false

        P.catalog = { nameplates = { rules = { x = { min = -1000, max = 1000 }, y = { min = -1000, max = 1000 } } } }
        local oldWrites = writes
        P.SetMany = function(_, offsets) values.x, values.y = offsets.x, offsets.y; writes = writes + 1 end
        hp.scripts.OnMouseDown(hp, "LeftButton")
        assert(not ui.dragging, "a click started moving the plate")
        local heldX, heldY = cursorX, cursorY
        cursorX = cursorX + 1
        hp.scripts.OnUpdate(hp)
        assert(not ui.dragging and writes == oldWrites, "pointer jitter started a drag")
        cursorX, cursorY = heldX + 18, heldY + 9
        hp.scripts.OnUpdate(hp)
        assert(ui.dragging == hp and writes == oldWrites, "drag wrote settings before release")
        local draggedPoints = hp.points
        hp.scripts.OnUpdate(hp)
        assert(hp.points == draggedPoints, "an unchanged pointer frame reanchored the preview handle")
        hp.scripts.OnMouseUp(hp, "LeftButton")
        hp.scripts.OnClick(hp, "LeftButton")
        assert(writes == oldWrites + 1 and values.x == 13 and values.y == 7 and not ui.dragging, "drag committed the wrong offset")
        RunNextFrame()

        fit.scripts.OnClick(fit)
        assert(ui.fitMode and ui.zoom < 1 and ui.panX == 0 and ui.panY == 0, "Fit did not reset and scale the painted footprint")
        local beforeX, beforeY, beforeZoom = ui.viewX, ui.viewY, ui.zoom
        assert(body.selectionOptions.WriteOffsets(body, hp, values.x + 5, values.y))
        RunNextFrame()
        assert(not ui.fitMode and ui.viewX == beforeX and ui.viewY == beforeY and ui.zoom == beforeZoom,
            "moving an element let Fit recenter the viewport")
        fit.scripts.OnClick(fit)
        local function CheckFit()
            local left, bottom, right, top = Rect(hp)
            for _, region in ipairs({ cast }) do
                if region:IsVisible() then
                    local l, b, r, t = Rect(region)
                    left, bottom, right, top = math.min(left, l), math.min(bottom, b), math.max(right, r), math.max(top, t)
                end
            end
            local x, y, r, t = Rect(ui.canvas)
            assert(left >= x + 19.99 and right <= r - 19.99 and bottom >= y + ui.fitBottom + 19.99 and top <= t - ui.fitTop - 19.99,
                "Fit clipped a visible element")
            assert(math.abs((left + right - x - r) / 2) < .01, "Fit did not center the visible elements horizontally")
            assert(math.abs((bottom + top - y - t + ui.fitTop - ui.fitBottom) / 2) < .01,
                "Fit did not center within the usable viewport")
        end
        CheckFit()
        local previousWidth = ui.canvas:GetWidth()
        ui.canvas:SetWidth(704)
        fit.scripts.OnClick(fit)
        for _, scale in ipairs({ .8, 1.18, 1 }) do
            ui.canvas:SetScale(scale)
            ui.canvas:SetWidth(scale == 1 and previousWidth or 267 / scale)
            if ui.canvas.scripts.OnSizeChanged then ui.canvas.scripts.OnSizeChanged(ui.canvas) end
            local left, _, right = Rect(ui.canvas)
            for _, handle in ipairs({ hp, cast }) do
                local x, _, r = Rect(handle)
                assert(x >= left and r <= right, "Fit clipped the resized sample at scale " .. scale)
            end
        end
        CheckFit()
        local selectedInset = ui.fitTop
        ui:Select(nil)
        assert(ui.fitTop < selectedInset and ui.fitMode, "Fit did not release the selected-element toolbar inset")
        CheckFit()
        ui:Select(hp)
        assert(ui.fitTop == selectedInset and ui.fitMode, "Fit did not reserve the selected-element toolbar inset")
        CheckFit()
        local withCast = ui.zoom
        cast:Hide()
        ui:Paint()
        CheckFit()
        assert(ui.zoom > withCast, "Fit did not respond to a hidden layer")
        actual.scripts.OnClick(actual)
        assert(ui.zoom == 1 and not ui.fitMode, "1:1 did not exit Fit")
        CheckStage(0, 0)
        print("ok " .. host .. (useShared and " shared preview helpers" or " legacy preview helpers"))
    end
end
