-- Chat preview visibility contract: what the player sees in the Chat page's preview canvas. After the first paint,
-- after Fit and after 1:1 the chat window is drawn in the canvas: its rect meets the canvas rect, it is shown, its
-- effective alpha is above 0 and it covers a sane share of the canvas. Also when the page opens while a native tab
-- or the dock is far from the window (read before Blizzard laid the dock out: the measured fit then shrank the
-- window to a dot and 1:1 put it outside the canvas until a setting change), and when no rect exists at a paint.
-- The rects come from a small anchor layout model (points, two-sided sizes, scales) over the menu world's stubs.
-- usage: lua suite_chat_preview_visibility_contract.lua <root> <flavor> <MSUF 7.0>
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", beforeCore = function(world)
    local widgets = world.widgets.Methods
    widgets.IsProtected = widgets.IsProtected or function() return false end
    for _, name in ipairs({ "SetThickness", "SetStartPoint", "SetEndPoint" }) do
        widgets[name] = widgets[name] or function(self, ...) self[name .. "Args"] = { ... } end
    end
end })
local env, M, world = mw.env, mw.M, mw.world
local methods = world.widgets.Methods
methods.GetUnboundedStringWidth = function(self) return self:GetStringWidth() end
methods.GetWrappedWidth = function(self) return self:GetStringWidth() end
methods.SetPropagateKeyboardInput = function() end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.MOVING_CHATFRAME = false
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.GetCursorPosition = function() return 100, 100 end
env.FCF_CanOpenNewWindow = function() return true end
env.FCF_IsChatWindowIndexReserved = function(index) return index <= 3 end
env.FCF_IsChatWindowIndexActive = function(index)
    local frame = env["ChatFrame" .. index]
    return frame and (frame:IsShown() or frame.isDocked)
end
env.IsBuiltinChatWindow = function(frame) return frame == env.ChatFrame1 end
env.Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name) local on = name:find("^MSUF") ~= nil return on, on end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
env.BNGetNumFriends = function() return 0, 3 end
env.C_FriendList = { GetNumOnlineFriends = function() return 2 end }
for _, name in ipairs({ "QuickJoinToastButton", "ChatFrameChannelButton", "TextToSpeechButton", "ChatFrameMenuButton" }) do
    env[name] = env.CreateFrame("Button", name, env.UIParent)
end
local function File(path, addon, ns)
    local ok, message = world:LoadFile(root .. "/" .. path, addon, ns)
    assert(ok, tostring(message))
end
local function Load(addon, ns)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a")
    file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then File(addon .. "/" .. line:gsub("\\", "/"), addon, ns) end
    end
end
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.CanOpenNativeWindow = function() return true end
File("MSUF_Suite_Modules/Runtime.lua", "MSUF_Suite_Modules", {})
File("MSUF_Suite_Modules/Surfaces.lua", "MSUF_Suite_Modules", {})
local runtime = { NS = Suite, Suite = Suite.Suite }
for _, file in ipairs({ "Shared", "HeaderClock", "InputAnimation", "Appearance", "MinimalChrome", "Unread", "Sidebar", "Positions",
    "Floating", "ToolbarGeometry", "Toolbar", "CompleteMessages", "Window", "PreviewSnapshot", "Preview" }) do
    File("MSUF_Suite_Chat/" .. file .. ".lua", "MSUF_Suite_Chat", runtime)
end
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

------------------------------------------------------------------ anchor layout model
-- Each axis from the region's points in its own units: a point at a relative region's edge or centre plus the
-- offset; two opposite points set the size, else the stored size; no point: a root's stored left/bottom, else no
-- rect. While `unresolved` is set no region has a rect (a paint before the first layout pass).
local unresolved = false
local stubWidth, stubHeight = methods.GetWidth, methods.GetHeight
local function Factor(point, low, high)
    if point:find(low, 1, true) then return 0 end
    if point:find(high, 1, true) then return 1 end
    return .5
end
local function Axis(region, x, depth)
    assert(depth < 60, "anchor cycle")
    local points = region.points or {}
    if type(region.allPoints) == "table" then
        points = { { point = "TOPLEFT", relativeTo = region.allPoints, relativePoint = "TOPLEFT", x = 0, y = 0 },
            { point = "BOTTOMRIGHT", relativeTo = region.allPoints, relativePoint = "BOTTOMRIGHT", x = 0, y = 0 } }
    end
    local stored = x and stubWidth(region) or stubHeight(region)
    if #points == 0 then return rawget(region, x and "left" or "bottom"), stored end
    local low, high, center
    local lowName, highName = x and "LEFT" or "BOTTOM", x and "RIGHT" or "TOP"
    for _, entry in ipairs(points) do
        local relative = entry.relativeTo or region:GetParent()
        if type(relative) ~= "table" then return nil end
        local rlow, rsize = Axis(relative, x, depth + 1)
        if rlow == nil or rsize == nil then return nil end
        local at = (rlow + Factor(entry.relativePoint or entry.point, lowName, highName) * rsize)
            * relative:GetEffectiveScale() / region:GetEffectiveScale() + (x and entry.x or entry.y)
        local factor = Factor(entry.point, lowName, highName)
        if factor == 0 then low = at elseif factor == 1 then high = at else center = at end
    end
    local size = low and high and high - low or stored or 0
    if low then return low, size end
    if high then return high - size, size end
    return center - size / 2, size
end
local function Rect(region)
    if unresolved then return nil end
    local left, width = Axis(region, true, 0)
    local bottom, height = Axis(region, false, 0)
    if not left or not bottom then return nil end
    return left, bottom, width, height
end
function methods:GetRect() return Rect(self) end
function methods:GetLeft() return (Rect(self)) end
function methods:GetBottom() local _, bottom = Rect(self) return bottom end
function methods:GetRight() local left, _, width = Rect(self) return left and left + width end
function methods:GetTop() local _, bottom, _, height = Rect(self) return bottom and bottom + height end
function methods:GetWidth() local _, width = Axis(self, true, 0) return width or stubWidth(self) or 0 end
function methods:GetHeight() local _, height = Axis(self, false, 0) return height or stubHeight(self) or 0 end
function methods:GetCenter()
    local left, bottom, width, height = Rect(self)
    if left then return left + width / 2, bottom + height / 2 end
end
function methods:GetEffectiveAlpha()
    local alpha, frame = self.alpha or 1, self:GetParent()
    while frame do alpha, frame = alpha * (frame.alpha or 1), frame:GetParent() end
    return alpha
end

------------------------------------------------------------------ the native chat
-- ChatFrame1 at its saved place and locked size, the dock 3 px above it with one tab per docked window, the
-- edit box under the window, and the combat log docked as the second tab.
local config = Suite.Suite.Config("chat")
config.enabled, config.lockWindowSize, config.windowWidth, config.windowHeight = true, true, 294, 157
config.padding, config.tabHeight, config.inputHeight, config.panelAlpha = 3, 18, 32, 74
rawset(env.UIParent, "left", 0)
rawset(env.UIParent, "bottom", 0)
local function Chat(index)
    local frame = env.CreateFrame("ScrollingMessageFrame", "ChatFrame" .. index, env.UIParent)
    frame:SetFont("Fonts/ARIALN.TTF", 14, "")
    frame:SetShadowColor(0, 0, 0, 1)
    frame:SetShadowOffset(1, -1)
    frame.GetInsertMode = function() return "BOTTOM" end
    frame.GetSpacing = function() return 0 end
    frame.GetID = function() return index end
    frame.isDocked = true
    frame:Show()
    env["ChatFrame" .. index] = frame
    return frame
end
local frame, log = Chat(1), Chat(2)
frame:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 5, 5)
frame:SetSize(294, 157)
log:SetAllPoints(frame)
log:Hide()
log.CombatLogQuickButtonFrame = env.CreateFrame("Frame", nil, log)
log.CombatLogQuickButtonFrame:SetHeight(24)
local dock = env.CreateFrame("Frame", "GENERAL_CHAT_DOCK", env.UIParent)
local function LayDock()
    dock:ClearAllPoints()
    dock:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 3)
    dock:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 3)
end
LayDock()
dock:SetHeight(20)
dock:Show()
dock.DOCKED_CHAT_FRAMES, dock.selected = { frame, log }, frame
env.GENERAL_CHAT_DOCK, env.SELECTED_DOCK_FRAME = dock, frame
env.SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP = "TOP"
local tabs = {}
for index, owner in ipairs(dock.DOCKED_CHAT_FRAMES) do
    local tab = env.CreateFrame("Button", owner:GetName() .. "Tab", env.UIParent)
    tab:SetSize(60, 32)
    tab.Text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tab.Text:SetFont("Fonts/FRIZQT__.TTF", 10, "")
    tab.Text:SetPoint("CENTER", tab, "CENTER", 0, -5)
    tab.Text:SetText(index == 1 and "General" or "Combat Log")
    tab:Show()
    env[owner:GetName() .. "Tab"] = tab
    tabs[index] = tab
end
local function LayTab(index)
    tabs[index]:ClearAllPoints()
    tabs[index]:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", (index - 1) * 61, -6)
end
LayTab(1)
local input = env.CreateFrame("EditBox", "ChatFrame1EditBox", frame)
input:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -5, -2)
input:SetSize(304, 32)
input.header = input:CreateFontString(nil, "OVERLAY")
input.header:SetFont("Fonts/FRIZQT__.TTF", 12, "")
frame.editBox, log.editBox = input, input

------------------------------------------------------------------ checks
local checks, failed = 0, {}
local function Check(ok, message)
    checks = checks + 1
    if not ok then failed[#failed + 1] = message end
end
local function Screen(region)
    local x, y, w, h = region:GetRect()
    if not x then return nil end
    local scale = region:GetEffectiveScale()
    return x * scale, y * scale, (x + w) * scale, (y + h) * scale
end
-- The window's drawn share of the canvas (0: outside the canvas or no rect).
local function Coverage(region, canvas)
    local l, b, r, t = Screen(region)
    local cl, cb, cr, ct = Screen(canvas)
    if not l or not cl then return 0 end
    local w, h = math.min(r, cr) - math.max(l, cl), math.min(t, ct) - math.max(b, cb)
    if w <= 0 or h <= 0 then return 0 end
    return w * h / ((cr - cl) * (ct - cb))
end
local ui
local function Sees(label)
    local sample = ui.parts.sample
    local cover = Coverage(sample, ui.canvas)
    Check(cover > 0, label .. ": the chat window lies outside the preview canvas")
    Check(sample:IsVisible(), label .. ": the chat window is not shown")
    Check(sample:GetEffectiveAlpha() > 0, label .. ": the chat window is faded out")
    Check(cover >= .25, ("%s: the chat window covers %.2f of the canvas (at least .25)"):format(label, cover))
end
local function Fit() ui.zoom.actions[1].run() mw:RunTimers() end
local function One() ui.zoom.actions[5].run() mw:RunTimers() end
local function Every(label)
    Sees(label .. ", first paint")
    Fit()
    Sees(label .. ", after Fit")
    One()
    Sees(label .. ", after 1:1")
    Fit()
end

-- (a) The page opens while the combat log's tab is still far right in the dock (the stage too wide).
tabs[2]:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", 1500, -6)
local build = P.ChatPreview.Build
P.ChatPreview.Build = function(...)
    ui = build(...)
    return ui
end
assert(M.SelectPage("suite_chat"), "the Chat page did not open")
mw:RunTimers()
P.ChatPreview.Build = build
assert(ui and ui.parts.nativeTabs[2] and ui.parts.nativeTabs[2].x > 1000, "the far native tab did not reach the snapshot")
Every("a native tab far from the dock")

-- (b) Blizzard lays the dock out (as after the runtime's re-apply) and a setting changes: the measured fit is used.
LayTab(2)
assert(P.Set("chat", "tabAccent", not config.tabAccent))
mw:RunTimers()
Sees("the dock laid out, after a setting change")
local left, right, top, bottom = Suite.Suite.ChatPreviewBounds(ui.parts, ui.stage)
Check(left and math.abs(ui.stage:GetWidth() - (right - left + 24)) < .01 and math.abs(ui.stage:GetHeight() - (top - bottom + 24)) < .01,
    ("a laid-out dock no longer uses the measured fit: stage %sx%s, bounds %s %s %s %s"):format(ui.stage:GetWidth(),
        ui.stage:GetHeight(), tostring(left), tostring(right), tostring(top), tostring(bottom)))

-- (c) A native change while the dock is far above the window (the stage too tall; the native-change listener repaints).
dock:ClearAllPoints()
dock:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 5, 1000)
dock:SetWidth(294)
ui.runtimeRefresh()
Check(ui.parts.dockY > 800, "the far dock did not reach the snapshot")
Every("the dock far from the window")
LayDock()
ui.runtimeRefresh()

-- (e) At 1:1 a native tab left of the window (the stage under 3 times the window) puts the window outside the canvas.
tabs[2]:ClearAllPoints()
tabs[2]:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", -560, -6)
ui.runtimeRefresh()
One()
Sees("a native tab left of the window, at 1:1")
Fit()
LayTab(2)
ui.runtimeRefresh()

-- (d) A paint before the first layout pass: no rect to measure; the rects exist when the player looks.
unresolved = true
ui.runtimeRefresh()
unresolved = false
Check(ui.parts.painter == nil, "a paint without rects counted as measured")
Sees("a paint without rects")

assert(#failed == 0, table.concat(failed, "\n"))
print(("Chat preview visibility %s: %d checks"):format(flavor, checks))
