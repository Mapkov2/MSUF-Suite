local root = assert(arg[1], "Suite root required")
local install = arg[2] or root
local file = assert(io.open(root .. "/tools/tests/suite_skin_motion_contract.lua", "rb"))
local source = file:read("*a")
file:close()
local stop = assert(source:find('local parent = Target("Frame", UIParent)', 1, true))
arg[2] = "Forever"
local fixture = assert(loadstring(source:sub(1, stop - 1) .. [[
return { skin = NS, Target = Target, Texture = Texture }
]], "@forever_preview_fixture"))()
local skin, frames = fixture.skin, {}

local function Frame(kind, parent)
    local frame = fixture.Target(kind, parent)
    function frame:SetWidth(width) self.width = width end
    function frame:SetHeight(height) self.height = height end
    function frame:GetWidth() return self.width end
    function frame:GetHeight() return self.allPoints and self.allPoints:GetHeight() or self.height end
    function frame:SetSize(width, height) self.width, self.height = width, height end
    function frame:SetPoint(point, relative, relativePoint, x, y)
        if type(relative) == "number" then x, y, relative = relative, relativePoint, self.parent end
        self.points = self.points or {}
        self.points[point] = { relative = relative, x = x or 0, y = y or 0 }
    end
    function frame:ClearAllPoints() self.points = {} end
    function frame:SetEnabled(enabled) self.enabled = enabled end
    function frame:SetAlpha(alpha) self.alpha = alpha end
    function frame:GetFrameLevel() return self.level or 1 end
    function frame:IsMouseOver() return true end
    function frame:SetFrameLevel(level) self.level = level end
    function frame:SetShown(shown) if shown then self:Show() else self:Hide() end end
    function frame:GetLeft() return 0 end
    function frame:GetTop() return 0 end
    function frame:SetAllPoints(relative) self.allPoints = relative end
    function frame:SetScale(scale) self.scale = scale end
    function frame:EnableMouse() end
    function frame:RegisterForClicks(...) self.clicks = { ... } end
    function frame:LockHighlight() self.highlightLocked = true end
    function frame:UnlockHighlight() self.highlightLocked = false end
    function frame:CreateTexture()
        local texture = fixture.Texture()
        function texture:SetAllPoints() end
        function texture:SetTexture(path) self.texture = path end
        function texture:SetColorTexture(...) self.color = { ... } end
        function texture:SetGradient(direction, from, to) self.gradient = { direction, from, to } end
        function texture:SetShown(shown) if shown then self:Show() else self:Hide() end end
        function texture:SetWidth(width) self.width = width end
        function texture:SetHeight(height) self.height = height end
        function texture:SetSize(width, height) self.width, self.height = width, height end
        frame.art = frame.art or {}
        frame.art[#frame.art + 1] = texture
        return texture
    end
    function frame:CreateLine()
        local line = self:CreateTexture()
        function line:SetStartPoint(...) self.start = { ... } end
        function line:SetEndPoint(...) self.finish = { ... } end
        function line:SetThickness(value) self.thickness = value end
        return line
    end
    function frame:CreateFontString()
        local label = Frame("FontString", self)
        function label:SetJustifyH() end
        function label:SetWordWrap() end
        function label:SetText(text) self.text = text end
        function label:SetTextColor(...) self.color = { ... } end
        function label:GetFont() return self.font or "Native.ttf", self.size or 10, "" end
        function label:SetFont(path, size) self.font, self.size = path, size return true end
        function label:GetStringHeight() return 28 end
        function label:GetUnboundedStringWidth() return #(self.text or "") * 6 end
        return label
    end
    function frame:SetDataProvider(entries) self.initializer(Frame("Frame", self), entries[1]) end
    frames[#frames + 1] = frame
    return frame
end

CreateFrame = function(kind, _, parent) return Frame(kind, parent) end
CreateScrollBoxListLinearView = function()
    return { SetElementExtent = function() end, SetElementInitializer = function(self, _, fn) self.init = fn end }
end
ScrollUtil = { InitScrollBoxListWithScrollBar = function(list, _, view) list.initializer = view.init end }
CreateDataProvider = function(data) return data end
local tracked
skin.ScrollMotion = { Track = function(_, _, preview) tracked = preview end }
for _, path in ipairs({ "../MSUF_Suite/Appearance/Cosmetics.lua", "Rendering/IconSkin.lua" }) do
    assert(loadfile(install .. "/MSUF_Suite_Skin/" .. path))("MSUF_Suite_Skin", skin)
end
skin.Typography = { GetSelection = function() return "font" end,
    GetSelectionPath = function() return "Alternate.ttf" end }
local core = { Suite = {}, Skin = {
    GetWindowCaptionMode = function() return skin.DB.icons.windowActions.glyphMode end,
    GetWindowGripStyle = function() return skin.DB.windowControls.gripStyle end,
    GetWindowGripColor = function() return 1, 1, 1 end,
}, AppearancePrimitives = { IsCombatLocked = function() return false end } }
local target
core.HostBridge = { OpenExactMenuSetting = function(_, page, section, key)
    target = { page, section, key }
    return true
end }
PixelUtil = { GetPixelToUIUnitFactor = function() return 1 end }
assert(loadfile(install .. "/MSUF_Suite/Core/WindowCaption.lua"))("MSUF_Suite", core)
assert(loadfile(install .. "/MSUF_Suite/Core/WindowGrip.lua"))("MSUF_Suite", core)
local cursorX, cursorY, pressed = 100, 100, false
GetCursorPosition = function() return cursorX, cursorY end
IsMouseButtonDown = function() return pressed end
skin.SuiteCore = function() return core end
local queueJob = skin.Registry.QueueJob
function skin.Registry.QueueJob(job)
    if job == core.WindowGrip.Refresh then return job() end
    return queueJob(job)
end
for _, path in ipairs({ "WindowControlNativeArt.lua", "WindowControlChrome.lua" }) do
    assert(loadfile(install .. "/MSUF_Suite_Skin/Rendering/" .. path))("MSUF_Suite_Skin", skin)
end
assert(not skin.WindowControlChrome.SetGripStyle("invalid"), "invalid artwork should be refused")
local P = { Suite = core, S = core.Suite, Tr = function(value) return value end, Combat = function() return false end,
    HM = { GetSectionWidth = function() return 340 end, SkipHistoryCheckpoint = function() end,
        GetControlLabel = function(button) return button.fs end,
        AllowCombatClick = function() end, SetCommandAction = function() end, SetFixedPreviewHeight = function() end },
    M = { TrackRefresh = function() end }, W = {}, T = { colors = { text = { 1, 1, 1, 1 } } } }
function P.T.Font(parent, _, text)
    local label = parent:CreateFontString()
    label:SetText(text)
    return label
end
function P.T.Button(parent, text, width, height)
    assert(text ~= "Open settings", "the preview still creates an Open settings button")
    local button = Frame("Button", parent)
    button:SetSize(width, height)
    return button
end
function P.Text(parent, text)
    local label = parent:CreateFontString()
    label:SetText(text)
    return label
end
function P.SetTranslatedText(label, text) label:SetText(text) end
function P.RegisterSummary() end
function P.Refresh() end
function P.WithHistory(_, _, change) return change() end
function P.W.FixedPreviewSection()
    local section = Frame("Frame")
    return section, Frame("Frame", section)
end
for _, path in ipairs({ "Menu/PreviewCanvas.lua", "Menu/PreviewInteraction.lua", "Pages/Appearance/AppearancePreview.lua" }) do
    assert(loadfile(install .. "/MSUF_Suite_Options/" .. path))("MSUF_Suite_Options", P)
end
assert(loadfile(install .. "/MSUF_Suite_Options/Pages/Appearance/AppearanceKit.lua"))("MSUF_Suite_Options", P)
local ctx = {}
P.BuildSkinMenuPreview(ctx, { width = 340 }, skin)
local preview = ctx.skinPreview
local buttons, captions = {}, {}
for _, frame in ipairs(frames) do
    if frame.kind == "FontString" and frame.parent:GetScript("OnClick") then buttons[frame.text] = frame.parent end
    if frame.caption then captions[frame.caption.kind] = frame end
end
assert(tracked and preview.panel:IsShown() and not preview.menu:IsShown())
local grip = assert(preview.grip)
assert(skin.DB.windowControls.gripStyle == "automatic", "fresh profiles must use their windows' own artwork")
assert(not preview.gripChoices[1].button:IsShown())
local live = Frame("Button")
live:SetSize(20, 20)
local originalGrip = live:CreateTexture()
originalGrip:SetAlpha(.6)
core.WindowGrip.Bind(live, { originalGrip })
assert(originalGrip:GetAlpha() == .6 and #live.art == 1, "automatic modified the existing artwork")
grip:Fire("OnMouseDown", "LeftButton")
grip:Fire("OnMouseUp", "LeftButton")
assert(preview.gripChoices[1].button:IsShown() and preview.gripChoices[4].button:IsShown(), "click must open all four grip choices")
preview.gripChoices[3].button:Fire("OnClick", "LeftButton")
assert(skin.DB.windowControls.gripStyle == "angles" and originalGrip:GetAlpha() == 0)
assert(#live.art == 7 and live.art[7]:IsShown() and grip.art[7]:IsShown(), "live and preview grips did not switch together")
preview.gripChoices[4].button:Fire("OnClick", "LeftButton")
assert(skin.DB.windowControls.gripStyle == "diagonals" and live.art[9]:IsShown() and not live.art[7]:IsShown())
preview.gripChoices[2].button:Fire("OnClick", "LeftButton")
assert(skin.DB.windowControls.gripStyle == "classic" and live.art[10]:IsShown() and not live.art[9]:IsShown())
preview.gripChoices[1].button:Fire("OnClick", "LeftButton")
assert(skin.DB.windowControls.gripStyle == "automatic" and originalGrip:GetAlpha() == .6 and not live.art[10]:IsShown())
skin.DB.windowControls.gripStyle = "diagonals"
skin.Registry.NotifyListeners("profile")
assert(live.art[9]:IsShown() and originalGrip:GetAlpha() == 0, "switching profiles kept the previous grip")
assert(skin.WindowControlChrome.SetGripStyle("automatic"))
local oldWidth, oldHeight = preview.shell:GetWidth(), preview.shell:GetHeight()
grip:Fire("OnMouseDown", "LeftButton")
cursorX, cursorY, pressed = 125, 60, true
grip:Fire("OnUpdate")
assert(preview.shell:GetWidth() > oldWidth and preview.shell:GetHeight() > oldHeight, "drag must grow the sample")
cursorX, cursorY = 90, 130
grip:Fire("OnUpdate")
assert(preview.shell:GetWidth() < oldWidth and preview.shell:GetHeight() < oldHeight, "drag must shrink the sample")
pressed = false
grip:Fire("OnMouseUp", "LeftButton")
assert(not grip:GetScript("OnUpdate") and preview.gripChoices[1].button:IsShown(), "drag release toggled the chooser")
assert(skin.DB.windowControls.gripStyle == "automatic", "testing the corner changed the style")
grip:Fire("OnMouseDown", "LeftButton")
grip:Hide()
assert(not preview.gripDrag and not grip:GetScript("OnUpdate"), "closing the sample left its drag active")
grip:Show()
local shell = skin.Registry.GetSurface(preview.shell)
local initialOpacity = select(4, shell.fill:GetVertexColor())
skin.Theme.SetAppearance("shellOpacity", .4)
assert(select(4, shell.fill:GetVertexColor()) < initialOpacity, "live shell opacity waited for global refresh")
local panel = skin.Registry.GetSurface(preview.panel)
local control = skin.Registry.GetSurface(preview.hoverSample)
local function CheckOpacity(key, texture, value)
    local before = select(4, texture:GetVertexColor())
    skin.Theme.SetAppearance(key, value)
    assert(select(4, texture:GetVertexColor()) < before, key .. " did not update the visible example")
end
CheckOpacity("panelOpacity", panel.fill, .42)
CheckOpacity("controlOpacity", control.fill, .43)
CheckOpacity("borderOpacity", shell.edge, .08)
skin.Theme.SetAppearance("materialDepth", .6)
assert(shell.depth and shell.depth:IsShown(), "surface depth did not update live")
skin.Theme.SetGradient(true)
skin.Theme.SetAppearance("gradientDirection", "HORIZONTAL")
skin.Theme.SetAppearance("gradientStrength", 0.5)
assert(shell.fill.gradient[1] == "HORIZONTAL" and shell.fill.gradient[2] ~= shell.fill.gradient[3], "shading was not applied live")
skin.Theme.SetGradient(false)
assert(shell.fill.gradient[2] == shell.fill.gradient[3], "the last gradient was retained after disabling shading")
for _, name in ipairs({ "Window opacity", "Content opacity", "Controls opacity", "Outline opacity" }) do
    assert(not buttons[name], "removed opacity shortcut rendered in the preview: " .. name)
end
local function OpensSetting(sample, section, setting, mouseButton)
    target = nil
    sample:Fire("OnClick", mouseButton or "LeftButton")
    assert(target and target[1] == "suite_skin" and target[2] == "suite_skin_" .. section
        and target[3] == "msufsuite.skin." .. setting, "preview did not open " .. setting)
end
OpensSetting(preview.hoverSample, "shape", "theme.hoverStyle")
OpensSetting(preview.panel, "material", "theme.materialDepth")
OpensSetting(preview.shell, "shape", "geometry.family")
assert(preview.cornerSamples, "the corner samples are missing")
local windowCorners, buttonCorners = unpack(preview.cornerSamples)
OpensSetting(windowCorners.button, "shape", "geometry.family")
OpensSetting(buttonCorners.button, "shape", "geometry.controlShape")
local previousFamily, previousButton, previousRadius = skin.DB.geometry.family, skin.DB.geometry.controlShape, skin.DB.geometry.radius
assert(skin.Theme.SetGeometry("family", "round"))
assert(skin.Theme.SetGeometry("controlShape", "pill"))
assert(skin.Theme.SetGeometry("radius", 8))
assert(windowCorners.edge.texture:match("round_r8_edge1%.png$"), "the window sample did not follow the window geometry")
assert(buttonCorners.edge.texture:match("pill_h24_edge1%.png$"), "the button sample did not follow the button shape")
assert(windowCorners.edge:IsShown() and select(4, windowCorners.edge:GetVertexColor()) >= .75, "the corner outline is too faint")
assert(skin.Theme.SetGeometry("controlShape", "squircle"))
assert(buttonCorners.fill.texture:match("squircle_r8_fill%.png$"), "the button sample did not pick up the radius after leaving Pill")
assert(skin.Theme.SetGeometry("family", previousFamily))
assert(skin.Theme.SetGeometry("controlShape", previousButton))
assert(skin.Theme.SetGeometry("radius", previousRadius))
OpensSetting(preview.nav, "shape", "theme.smoothScrolling")
OpensSetting(preview.card, "shape", "theme.readableValues")
OpensSetting(preview.item, "icons", "theme.iconBorderStyle")
OpensSetting(preview.fontSample, "fonts", "font.face")
OpensSetting(buttons.Menu, "shape", "theme.dropdownDimming")
OpensSetting(buttons.Focus, "shape", "theme.windowFocusDimming")
OpensSetting(buttons.Preview, "shape", "theme.menuAnimations")
OpensSetting(buttons["Preview window animation"], "shape", "theme.windowAnimations", "RightButton")
assert(not preview.menu:IsShown() and not preview.focusVeil:IsShown(), "opening settings changed the preview state")
local layerButtons = {}
for _, button in ipairs(preview.layerButtons) do layerButtons[button.key] = button end
OpensSetting(layerButtons.controls, "shape", "theme.hoverStyle", "RightButton")
assert(preview.hoverSample:IsVisible())
layerButtons.controls:Fire("OnClick", "LeftButton")
assert(not preview.hoverSample:IsVisible())
layerButtons.controls:Fire("OnClick", "LeftButton")
assert(preview.hoverSample:IsVisible() and preview.layers.controls)
layerButtons.item:Fire("OnClick", "LeftButton")
assert(not preview.item:IsVisible() and preview.card:IsVisible())
layerButtons.item:Fire("OnClick", "LeftButton")
assert(preview.item:IsVisible())
layerButtons.content:Fire("OnClick", "LeftButton")
layerButtons.controls:Fire("OnClick", "LeftButton")
skin.Theme.SetAppearance("hoverIntensity", 0.6)
assert(preview.hoverSample:IsVisible() and preview.hoverSample.highlightLocked,
    "the hover slider left its preview hidden")
skin.Theme.SetAppearance("hoverIntensity", 0.2)
local lowHover = select(4, control.highlight:GetVertexColor())
skin.Theme.SetAppearance("hoverIntensity", 0.9)
assert(select(4, control.highlight:GetVertexColor()) > lowHover, "the hover sample did not follow slider values")
layerButtons.item:Fire("OnClick", "LeftButton")
skin.Theme.SetAppearance("iconBorderStyle", "quality")
local item = skin.IconSkin.GetState(preview.item)
assert(preview.item:IsVisible() and item.lines[1].color[1] == .64, "the item quality sample did not update")
for _, opacity in ipairs({ .15, .40, .85 }) do
    skin.Theme.SetAppearance("iconBorderOpacity", opacity)
    assert(item.lines[1].color[4] == opacity, "an icon opacity drag step did not repaint")
end

local function CheckLayout(width)
    preview.section:SetWidth(width)
    preview.section:Fire("OnSizeChanged", width)
    local function Top(frame) return -frame.points.TOPLEFT.y end
    local function Bottom(frame) return Top(frame) + frame:GetHeight() end
    local stage = preview.shell
    local footer, chips = preview.footer, preview.chips
    local windowSample, buttonSample = windowCorners.button, buttonCorners.button
    local tabDividerBottom = 8 + 24 + 26 + 3 + 1
    assert(Top(stage) > tabDividerBottom, "preview overlaps the tabs")
    if width >= 712 then
        assert(stage.points.TOPLEFT.x + stage:GetWidth() < footer.points.TOPLEFT.x)
        assert(buttonSample.points.TOPLEFT.x + buttonSample:GetWidth() < footer.points.TOPLEFT.x)
    else assert(Bottom(buttonSample) < Top(footer)) end
    assert(Bottom(stage) < Top(windowSample) and Bottom(buttonSample) < preview.section:GetHeight())
    if width - 32 < 320 then
        assert(Bottom(windowSample) < Top(buttonSample), "corner samples overlap at narrow widths")
    else
        assert(Top(windowSample) == Top(buttonSample)
            and windowSample.points.TOPLEFT.x + windowSample:GetWidth() < buttonSample.points.TOPLEFT.x)
    end
    assert(Top(chips) == Bottom(footer) + 6)
    assert(Bottom(chips) < preview.section:GetHeight(), "layer bar exceeds its section")
    assert(stage.points.TOPLEFT.x + stage:GetWidth() <= width, "the sample window exceeds its section")
    assert(chips.points.TOPLEFT.x + chips:GetWidth() <= width)
    for _, button in ipairs(preview.layerButtons) do
        assert(button.points.TOPLEFT.x + button:GetWidth() <= chips:GetWidth() - 10)
    end
end
CheckLayout(280)
assert(preview.nav.points.TOPLEFT.x == preview.card.points.TOPLEFT.x and preview.actionBar.points.TOPLEFT.y < -26)
CheckLayout(940)
assert(preview.nav.points.TOPLEFT.x < preview.card.points.TOPLEFT.x and preview.actionBar.points.TOPLEFT.y == -1)
CheckLayout(340)
assert(preview.dropdownVeil:GetFrameLevel() > buttons.Menu:GetFrameLevel()
    and preview.dropdownVeil:GetFrameLevel() < preview.menu:GetFrameLevel(), "dropdown shade is outside its visual layer")
buttons.Menu:Fire("OnClick", "RightButton")
assert(preview.menu:IsShown() and preview.dropdownVeil:IsShown())
skin.Theme.SetAppearance("dropdownDimming", false)
assert(preview.menu:IsShown() and not preview.dropdownVeil:IsShown())
skin.Theme.SetAppearance("materialDepth", .8)
assert(preview.menu:IsShown(), "a material change dismissed the active dropdown preview")
buttons.Focus:Fire("OnClick", "RightButton")
assert(preview.focusVeil:IsShown())
OpensSetting(captions.minimize, "window_controls", "windowControls.enabled")
assert(preview.panel:IsShown())
captions.minimize:Fire("OnClick", "RightButton")
assert(not preview.panel:IsShown() and not preview.menu:IsShown() and preview.shell:GetHeight() == 35)
buttons.Preview:Fire("OnClick", "RightButton")
assert(preview.panel:IsShown() and preview.shell:GetHeight() == preview.shellHeight)
OpensSetting(captions.maximize, "window_controls", "windowControls.enabled")
captions.maximize:Fire("OnClick", "RightButton")
assert(captions.maximize.caption.kind == "restore")
OpensSetting(captions.close, "icons", "icons.windowActions.closeStyle")
assert(preview.shell:IsShown())
captions.close:Fire("OnClick", "RightButton")
assert(not preview.shell:IsShown())
buttons["Preview window animation"]:Fire("OnClick", "LeftButton")
assert(preview.shell:IsShown() and preview.panel:IsShown())
local opening = assert(skin.ContentMotion.records[preview.shell], "window preview did not start an opening fade")
assert(opening.window and skin.ContentMotion.active[opening], "window preview used the menu animation setting")
assert(skin.Theme.SetAppearance("windowAnimations", "off"))
buttons["Preview window animation"]:Fire("OnClick", "LeftButton")
assert(not skin.ContentMotion.active[opening], "window preview ignored the Off setting")
assert(skin.Theme.SetAppearance("windowAnimations", "subtle"))
local value
for _, row in ipairs(preview.labels) do if row.value then value = row.region end end
local _, original = value:GetFont()
local nativeRefresh, readabilityDomain = skin.Registry.QueueRefresh
skin.Registry.QueueRefresh = function() error("readability requested a full surface refresh") end
local listener = {}
skin.Registry.AddListener(listener, function(_, domain, key)
    if key == "readableValues" then readabilityDomain = domain end
end)
assert(skin.Theme.SetAppearance("readableValues", true))
assert(readabilityDomain == "readability", "readability requested a motion setting change")
local _, size = value:GetFont()
assert(size == original + 2)
assert(skin.Theme.SetAppearance("readableValues", false))
assert(select(2, value:GetFont()) == original, "turning readability off kept the larger sample font")
skin.Registry.RemoveListener(listener)
skin.Registry.QueueRefresh = nativeRefresh
skin.DB.typography.enabled = true
skin.Registry.NotifyListeners("typography", "enabled")
assert(value:GetFont() == "Alternate.ttf", "a font change did not repaint the sample")
skin.DB.typography.enabled = false
skin.Registry.NotifyListeners("typography", "enabled")
assert(value:GetFont() == "Native.ttf", "the native sample font did not come back")
layerButtons.actions:Fire("OnClick", "LeftButton")
assert(not preview.actionBar:IsShown())
skin.WindowActionSkin.SetOption("style", "soft")
assert(preview.actionBar:IsVisible(), "a window action setting left the action samples hidden")
assert(not skin.Registry.GetSurface(captions.close), "the flat caption picked up the action button surface")
assert(skin.Registry.GetSurface(preview.captions[1].cell).fill:IsShown(), "Soft action surface was not demonstrated")
skin.WindowActionSkin.SetOption("surfaceShape", "round")
skin.WindowActionSkin.SetOption("surfaceRadius", 8)
assert(skin.Registry.GetSurface(preview.captions[1].cell).geometry.radius == 8, "action radius did not update live")
-- Run the preview's profile listener before the action renderer, as Registry
-- iteration can do. The queued paint must pick up the renderer's invalidation.
local oldAfter, queued = C_Timer.After, {}
C_Timer.After = function(_, fn) queued[#queued + 1] = fn end
skin.DB.icons.windowActions.surfaceRadius = 12
skin.Registry.listeners[preview](preview, "profile")
skin.Registry.listeners[skin.WindowActionSkin](skin.WindowActionSkin, "profile")
for _, fn in ipairs(queued) do fn() end
C_Timer.After = oldAfter
assert(skin.Registry.GetSurface(preview.captions[1].cell).geometry.radius == 12,
    "the preview kept the last profile's action radius")
skin.WindowActionSkin.SetOption("style", "native")
skin.WindowActionSkin.SetOption("glyphMode", "plusMinus")
assert(captions.minimize.caption.glyphMode == "plusMinus" and captions.maximize.caption.glyphMode == "plusMinus")
assert(not captions.maximize.caption.bars[3]:IsShown(), "the square glyph remained after switching to a plus")
skin.WindowActionSkin.SetOption("glyphMode", "chevrons")
assert(captions.minimize.caption.bars[3]:IsShown() and captions.maximize.caption.bars[3]:IsShown())
assert(captions.maximize.caption.fill.color[4] == 0, "the unhovered caption is no longer flat")
OpensSetting(preview.captions[1].cell, "icons", "icons.windowActions.glyphMode")
OpensSetting(preview.captions[3].cell, "icons", "icons.windowActions.closeStyle")
preview.section:Hide()
assert(not skin.Registry.listeners[preview], "a hidden preview retained its settings listener")
preview.section:Show()
assert(skin.Registry.listeners[preview], "the preview stopped listening after reopening")
print("Forever skin preview: grip click, drag, artwork, corner samples, materials, exact settings, dimming and captions passed")
