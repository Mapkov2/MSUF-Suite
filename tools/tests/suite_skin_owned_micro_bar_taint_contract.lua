-- The owned Micro Bar never runs Blizzard code that writes MicroMenu or Edit
-- Mode fields (SetOverrideScale, ResetMicroMenuPosition, Layout, Edit Mode's
-- UpdateSystem) and writes no MicroMenu field itself: Blizzard reads those
-- fields again in combat (vehicle exit), so a value written from addon code
-- would taint that secure pass. It scales the menu with the widget method,
-- keeps that scale through Blizzard's own UpdateScale, yields to Blizzard's
-- overrides, and hands the menu back to its container the way Blizzard's
-- layout places it. Real OwnedMicroBarLayout, OwnedMicroBarVisibility,
-- OwnedMicroBarEditMode, OwnedMicroBar, Safety and AdapterKit.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end
local secret, secretActive = 73129, false
issecretvalue = function(value) return secretActive and value == secret end

securecallfunction = function(callback, ...) return callback(...) end
function hooksecurefunc(target, method, callback)
    if type(target) == "string" then target, method, callback = _G, target, method end
    local original = target[method]
    assert(type(original) == "function", "hook target missing: " .. tostring(method))
    target[method] = function(...)
        original(...)
        callback(...)
    end
end

-- While `blizzard` is set, the test plays Blizzard's own code; everything
-- else that writes a MicroMenu field or calls a field-writing method is the
-- skin's and a violation.
local blizzard = false
local violations = {}
local function Violation(what)
    if not blizzard then violations[#violations + 1] = what end
end
local function Clean(step)
    Check(#violations == 0, step .. " ran Blizzard field writes from addon code: " .. table.concat(violations, ", "))
end

local widgets = setmetatable({}, { __mode = "k" })
local function State(widget) return widgets[widget] end
local function Widget(name, parent, methods)
    methods = methods or {}
    local widget = methods
    widgets[widget] = { name = name, parent = parent, scale = 1, points = {}, shown = true,
        width = 10, height = 10, alpha = 1 }
    local function Own() return widgets[widget] end
    function methods:GetName() return Own().name end
    function methods:GetObjectType() return "Frame" end
    function methods:IsForbidden() return false end
    function methods:IsProtected() return false, false end
    function methods:GetParent() return Own().parent end
    function methods:SetParent(newParent) Own().parent = newParent end
    function methods:SetScale(scale) Own().scale = scale end
    function methods:GetScale() return Own().scale end
    function methods:GetEffectiveScale() return Own().scale end
    function methods:ClearAllPoints() Own().points = {} end
    function methods:SetPoint(...) local p = Own().points; p[#p + 1] = { ... } end
    function methods:GetNumPoints() return #Own().points end
    function methods:GetPoint(index) return unpack(Own().points[index or 1] or {}) end
    function methods:SetSize(width, height) Own().width, Own().height = width, height end
    function methods:GetWidth() return Own().width end
    function methods:GetHeight() return Own().height end
    function methods:GetCenter() return 500, 100 end
    function methods:IsShown() return Own().shown end
    function methods:Show() Own().shown = true end
    function methods:Hide() Own().shown = false end
    function methods:SetShown(shown) Own().shown = shown == true end
    function methods:SetAlpha(alpha) Own().alpha = alpha end
    function methods:GetAlpha() return Own().alpha end
    function methods:GetFrameLevel() return 1 end
    function methods:GetFrameStrata() return "MEDIUM" end
    function methods:GetWindow() return nil end
    function methods:CreateTexture() return Widget() end
    function methods:CreateMaskTexture() return Widget() end
    function methods:CreateFontString() return Widget() end
    function methods:SetScript(script, handler) Own()[script] = handler end
    function methods:HookScript() end
    function methods:GetScaledRect() return 0, 0, 10, 10 end
    return setmetatable(widget, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return Noop end
    end })
end

UIParent = Widget("UIParent")
local createdFrames = {}
CreateFrame = function(_, name, parent)
    local frame = Widget(name, parent)
    createdFrames[#createdFrames + 1] = frame
    return frame
end
FrameUtil = { SetParentMaintainRenderLayering = function(frame, parent) frame:SetParent(parent) end }
SetPortraitTexture, RegisterStateDriver, UnregisterStateDriver = Noop, Noop, Noop
IsInInstance = function() return false end
C_Housing = { IsInsideHouseOrPlot = function() return false end }
local ruleFactor = 0
C_GameRules = { GetGameRuleAsFloat = function() return ruleFactor end }
Enum = { GameRule = { MicrobarScale = 7 }, LuaCurveType = { Step = 1 } }
EditModeSystemMixin = { IsInDefaultPosition = function() return true end }
MicroMenuPositionEnum = { BottomLeft = 1, BottomRight = 2, TopLeft = 3, TopRight = 4 }
local systemUpdates = 0
EditModeManagerFrame = { UpdateSystem = function()
    Violation("EditModeManagerFrame:UpdateSystem")
    systemUpdates = systemUpdates + 1
end }
GridLayoutUtil = {
    CreateStandardGridLayout = function() return {} end,
    CreateVerticalGridLayout = function() return {} end,
    ApplyGridLayout = function(children)
        for _, child in ipairs(children) do child:ClearAllPoints(); child:SetPoint("TOPLEFT") end
    end,
}
AnchorUtil = { CreateAnchor = function() return {} end }
HelpOpenWebTicketButton = Widget("HelpOpenWebTicketButton")

------------------------------------------------------------------ Blizzard's menu
local container = Widget("MicroMenuContainer", UIParent)
function container:GetPosition() return MicroMenuPositionEnum.BottomRight end
function container:Layout() Violation("MicroMenuContainer:Layout") end
MicroMenuContainer = container
-- MicroMenu's Blizzard fields live behind the table, so every write of one
-- passes __newindex; methods hooked by hooksecurefunc are stored as usual.
local fields = {
    numButtons = 2, stride = 2, isHorizontal = true, layoutFramesGoingRight = true,
    layoutFramesGoingUp = false, childXPadding = 0, childYPadding = 0, normalScale = 1,
}
local menuMethods = {}
local menu = Widget("MicroMenu", container, menuMethods)
local buttons = { Widget("CharacterMicroButton", menu), Widget("QuestLogMicroButton", menu) }
buttons[1].layoutIndex, buttons[2].layoutIndex = 1, 2
function menuMethods:GetChildren() return buttons[1], buttons[2] end
function menuMethods:GetLayoutChildren() return buttons end
function menuMethods:UpdateScale()
    local useScale = fields.overrideScale or fields.normalScale
    local factor = C_GameRules.GetGameRuleAsFloat(Enum.GameRule.MicrobarScale)
    self:SetScale(factor ~= 0 and useScale * factor or useScale)
end
function menuMethods:SetOverrideScale(scale)
    Violation("SetOverrideScale")
    self.overrideScale = scale
    self:UpdateScale()
end
function menuMethods:ClearOverrideScale() Violation("ClearOverrideScale"); self:SetOverrideScale(nil) end
function menuMethods:SetNormalScale(scale)
    Violation("SetNormalScale")
    self.normalScale = scale
    self:UpdateScale()
end
function menuMethods:Layout()
    Violation("MicroMenu:Layout")
    self.oldGridSettings = {}
end
function menuMethods:MarkDirty() Violation("MarkDirty"); self.dirty = true end
function menuMethods:AnchorToMenuContainer(position)
    if self:GetParent() ~= MicroMenuContainer then return end
    local point = ({ "BOTTOMLEFT", "BOTTOMRIGHT", "TOPLEFT", "TOPRIGHT" })[position]
    self:ClearAllPoints()
    self:SetPoint(point, MicroMenuContainer, point, 0, 0)
end
function menuMethods:ResetMicroMenuPosition()
    Violation("ResetMicroMenuPosition")
    self:SetParent(MicroMenuContainer)
    self.stride = self.numButtons
    self:ClearOverrideScale()
    EditModeManagerFrame:UpdateSystem(MicroMenuContainer, true)
end
function menuMethods:OverrideMicroMenuPosition(parent, anchor, anchorTo, relAnchor, x, y)
    Violation("OverrideMicroMenuPosition")
    self:SetOverrideScale(0.85)
    self:SetParent(parent)
    self.isHorizontal = true
    self:ClearAllPoints()
    self:SetPoint(anchor, anchorTo, relAnchor, x, y)
end
setmetatable(menu, {
    __index = function(_, key)
        local value = fields[key]
        if value ~= nil then return value end
        if type(key) == "string" and key:match("^%u") then return Noop end
    end,
    __newindex = function(table, key, value)
        if type(value) == "function" then
            rawset(table, key, value)
            return
        end
        Violation("MicroMenu." .. tostring(key) .. " =")
        fields[key] = value
    end,
})
MicroMenu = menu
-- Blizzard's own calls into its menu (vehicle enter/exit, Edit Mode).
local function AsBlizzard(callback, ...)
    blizzard = true
    callback(...)
    blizzard = false
end

------------------------------------------------------------------ skin
local reapplies = 0
local combat = false
local settings = {
    layoutMode = "owned", scale = 0.8, buttonsPerLine = 13, spacing = 0, padding = 4,
    orientation = "horizontal", growth = "RIGHT_DOWN", barMaterial = "modern", iconStyle = "line",
    visibility = "always", locked = true, layoutPoint = "BOTTOM", layoutRelativePoint = "BOTTOM",
    layoutX = 0, layoutY = 0, buttonSize = 30,
}
local NS = {
    MicroMenuVisual = { HealthGate = function() end, FollowBarAlpha = function() end },
    -- The skin's locale table (Locales/Localization.lua) is ready before
    -- any of this runs; here every key reads as itself.
    L = setmetatable({}, { __index = function(_, key) return key end }),
    Client = { isForever = false, SupportsEvent = function() return true end },
    IsCombatLocked = function() return combat end,
    DB = { icons = { microMenu = settings }, skins = {} },
    Defaults = { icons = { microMenu = settings } },
    MicroMenuMaxButtonsPerLine = 13,
    MicroMenuLoadConditions = {},
    Clamp = function(value, minimum, maximum)
        value = tonumber(value) or minimum
        return math.max(minimum, math.min(maximum, value))
    end,
    Surface = { Attach = function() return {} end, SetVisible = Noop },
    Theme = { GetColor = function() return 1, 1, 1, 1 end },
    CombatGate = { RunOrDefer = function(_, callback) callback(); return true end },
}
NS.MicroMenuSkin = {
    RefreshButtonStates = function() return true end,
    RefreshActive = function()
        reapplies = reapplies + 1
        return NS.OwnedMicroBar.Apply(MicroMenu, settings)
    end,
}
NS.MicroMenuSkin.RefreshNativeReset = NS.MicroMenuSkin.RefreshActive
-- The host bridge's getters read MSUF's globals at call time, as in the client.
local suiteCore = {}
dofile(root .. "/tools/tests/suite_test_support.lua").HostBridgeGetters(root, suiteCore)
NS.SuiteCore = NS.SuiteCore or function() return suiteCore end
for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "Adapters/AdapterKit.lua", "Adapters/OwnedMicroBarLayout.lua",
    "Adapters/OwnedMicroBarVisibility.lua", "Adapters/OwnedMicroBarEditMode.lua", "Adapters/OwnedMicroBar.lua" }) do
    local path = file == "Adapters/OwnedMicroBarLayout.lua" and arg[2] or root .. "/MSUF_Suite_Skin/" .. file
    assert(loadfile(path))("MSUF_Suite_Skin", NS)
end
local Owned = NS.OwnedMicroBar

local target, mode = Owned.Apply(menu, settings)
local bar = Owned.GetFrames()
Check(mode == "owned" and target == bar and State(menu).parent == bar, "the owned bar did not take the menu")
Check(math.abs(State(menu).scale - 0.8) < 1e-9, "the owned scale was not set on the menu")
Clean("taking the menu")
do
    local getCenter, help = buttons[1].GetCenter, State(HelpOpenWebTicketButton)
    local pointsBefore = #help.points
    secretActive = true
    buttons[1].GetCenter = function() return secret, 100 end
    NS.OwnedMicroBarLayout.AnchorCompanions(menu, settings, true, bar)
    Check(#help.points == pointsBefore, "a secret horizontal center moved the ticket button")
    buttons[1].GetCenter = function() return 500, secret end
    NS.OwnedMicroBarLayout.AnchorCompanions(menu, settings, false, bar)
    Check(#help.points == pointsBefore, "a secret vertical center moved the ticket button")
    buttons[1].GetCenter, secretActive = getCenter, false
    NS.OwnedMicroBarLayout.AnchorCompanions(menu, settings, true, bar)
    Check(#help.points == pointsBefore + 1, "the ticket button did not recover after centers became readable")
end
-- The game rule factor Blizzard's UpdateScale applies stays part of it.
ruleFactor = 1.25
Owned.Apply(menu, settings)
Check(math.abs(State(menu).scale - 1.0) < 1e-9, "the owned scale dropped the game rule factor")
ruleFactor = 0
Owned.Apply(menu, settings)
Clean("placing the bar again")

-- Edit Mode applies Blizzard's own Micro Menu size: the owned scale stays.
AsBlizzard(function() fields.normalScale = 1.3; menu:UpdateScale() end)
Check(math.abs(State(menu).scale - 0.8) < 1e-9, "a native UpdateScale replaced the owned scale")
Clean("keeping the owned scale")

-- A vehicle takes the menu with Blizzard's override scale: the bar yields.
local overrideBar = Widget("OverrideActionBar", UIParent)
AsBlizzard(menu.OverrideMicroMenuPosition, menu, overrideBar, "BOTTOM", overrideBar, "BOTTOM", 0, 0)
Check(State(menu).parent == overrideBar and math.abs(State(menu).scale - 0.85) < 1e-9,
    "the owned bar fought Blizzard's vehicle override")
Clean("yielding to a vehicle")
-- Leaving the vehicle runs Blizzard's reset; the bar takes the menu again.
AsBlizzard(menu.ResetMicroMenuPosition, menu)
Check(State(menu).parent == bar and math.abs(State(menu).scale - 0.8) < 1e-9,
    "the owned bar did not take the menu back after the vehicle")
Clean("taking the menu back")

-- Disable hands the menu back like Blizzard's reset would leave it, without
-- running that reset: container parent, container anchor, Blizzard's scale.
fields.normalScale = 1.1
local updates = systemUpdates
Owned.Disable(menu)
local point = State(menu).points[1]
Check(State(menu).parent == container, "disable did not hand the menu back to its container")
Check(point and point[1] == "BOTTOMRIGHT" and point[2] == container,
    "the handed-back menu was not anchored in its container")
Check(math.abs(State(menu).scale - 1.1) < 1e-9, "the handed-back menu kept the owned scale")
Check(systemUpdates == updates, "handing the menu back ran Edit Mode's UpdateSystem")
Clean("handing the menu back")

-- A full-screen flow leaves MicroMenu on UIParent: the bar takes it from
-- there without a reset, and hands it back to the container.
State(menu).parent = UIParent
Owned.Apply(menu, settings)
Check(State(menu).parent == bar, "the bar did not take a menu Blizzard left on UIParent")
Owned.Disable(menu)
Check(State(menu).parent == container, "a menu taken from UIParent was not handed back to its container")
Clean("taking the menu from UIParent")

-- In combat a vehicle takes the menu, and the bar can take it back only once
-- combat ends: until then the empty shell is invisible, through the vehicle
-- exit (Blizzard's reset puts the menu in its container) as well.
Owned.Apply(menu, settings)
local pending = {}
local runOrDefer = NS.CombatGate.RunOrDefer
NS.CombatGate.RunOrDefer = function(key, callback)
    if not combat then return runOrDefer(key, callback) end
    pending[key] = callback
    return false
end
combat = true
AsBlizzard(menu.OverrideMicroMenuPosition, menu, overrideBar, "BOTTOM", overrideBar, "BOTTOM", 0, 0)
Check(State(menu).parent == overrideBar and State(bar).alpha == 0 and Owned.suspended,
    "the empty Micro Bar shell stayed visible while a vehicle held the menu in combat")
AsBlizzard(menu.ResetMicroMenuPosition, menu)
Check(State(menu).parent == container and State(bar).alpha == 0,
    "the empty Micro Bar shell came back before the bar could take the menu again")
combat = false
local reapply = next(pending) and pending[next(pending)]
Check(reapply ~= nil, "the bar did not wait for the end of combat to take the menu back")
pending = {}
if reapply then reapply() end
NS.CombatGate.RunOrDefer = runOrDefer
Check(State(menu).parent == bar and State(bar).alpha == 1 and not Owned.suspended,
    "the bar did not take the menu back with its shell after combat")
Clean("yielding to a vehicle in combat")
Owned.Disable(menu)

-- WoW Forever's Gamepad UI: on INPUT_DEVICE_INTERFACE_TRANSITION Blizzard
-- hides MicroMenu itself (MainActionBar_InitializeGamepad); the shell goes
-- with it a frame later instead of staying behind empty, and comes back when
-- Blizzard shows the menu for mouse and keyboard again.
local onEvent
for _, frame in ipairs(createdFrames) do
    if State(frame).OnEvent then onEvent = function(...) State(frame).OnEvent(frame, ...) end end
end
local nextFrame = {}
C_Timer = { After = function(seconds, callback)
    Check(seconds == 0 and type(callback) == "function", "the Micro Bar waited on something but a frame")
    nextFrame[#nextFrame + 1] = callback
end }
local function RunNextFrame()
    local jobs = nextFrame
    nextFrame = {}
    for index = 1, #jobs do jobs[index]() end
end
Owned.Apply(menu, settings)
Check(onEvent and State(bar).shown and State(menu).parent == bar, "the owned bar was not shown with the menu")
AsBlizzard(menu.Hide, menu)
onEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
RunNextFrame()
Check(not State(bar).shown and State(menu).parent == bar,
    "an empty Micro Bar shell stayed on screen while Blizzard hid the menu")
AsBlizzard(menu.Show, menu)
onEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
RunNextFrame()
Check(State(bar).shown and State(menu).parent == bar, "the Micro Bar did not come back with the menu")
Clean("following Blizzard's own hide and show")
Owned.Disable(menu)

-- MSUF Edit Mode always offers the Micro Bar: in Blizzard's layout the menu
-- itself is the element, and the first edit hands it to the owned bar on the
-- spot it has, without a trip to the layout engine setting. Undo hands it back.
local element
local hostMover = false
MSUF_EditModeAPI = {
    RegisterElement = function(_, registered) element = registered; return true end,
    RefreshOwner = Noop,
    GetElementCapabilities = function(owner, id)
        Check(owner == "MSUF.Blizzard" and id == "micromenu", "asked the host for another mover")
        return { available = hostMover }
    end,
}
NS.DB.skins.microMenu = true
NS.MicroMenuSkin.active = true
NS.MicroMenuSkin.SetOption = function(key, value)
    settings[key] = value
    local base = NS.DB.theme and NS.DB.theme.classColorBase
    if key == "layoutMode" and value ~= "blizzard"
        and (settings.preset == "blizzard" or base and base.microPreset == "blizzard") then
        settings.preset = "custom"
        if base then base.microPreset = "" end
    end
    return NS.MicroMenuSkin.RefreshActive()
end
menuMethods.GetCenter = function() return 900, 40 end -- scale 1.1, the screen's center is 500, 100
settings.layoutMode, settings.preset, settings.positionPreset = "blizzard", "blizzard", "bottomCenter"
settings.visibility = "never"
Owned.Apply(menu, settings)
local function Native(step)
    Check(settings.layoutMode == "blizzard" and settings.preset == "blizzard" and settings.layoutPoint == "BOTTOM"
        and settings.layoutX == 0 and settings.layoutY == 0 and settings.positionPreset == "bottomCenter"
        and settings.spacing == 0 and State(menu).parent == container, step)
end
Check(element and element.isEnabled() and element.getFrame() == menu,
    "MSUF Edit Mode has no mover for the Micro Bar in Blizzard's layout")
element.onSessionChanged(true)
local before = element.captureState()
Check(element.movePosition({ state = before, deltaX = 0, deltaY = 0, phase = "preview" }), "a click on the mover failed")
Native("a click on the mover took the menu from Blizzard")
Check(element.movePosition({ state = before, deltaX = 30, deltaY = 10, phase = "preview" })
    and State(menu).parent == bar and element.getFrame() == bar and element.isEnabled(),
    "dragging the Micro Bar did not hand the menu to the owned bar")
local function At(x, y)
    local placed = State(bar).points[1]
    return #State(bar).points == 1 and placed[1] == "CENTER" and placed[2] == UIParent and placed[3] == "CENTER"
        and math.abs(placed[4] - x) < 1e-6 and math.abs(placed[5] - y) < 1e-6
end
Check(At(490 + 30, -56 + 10), "the dragged bar did not start at the menu's own spot")
Check(State(bar).shown, "Never visibility hid the bar that was just dragged")
Check(element.movePosition({ state = before, deltaX = 40, deltaY = 12, phase = "commit" })
    and settings.layoutMode == "owned" and settings.preset == "custom" and settings.positionPreset == "custom"
    and settings.layoutX == 530 and settings.layoutY == -44 and At(530, -44), "the drop did not save the position")
local after = element.captureState()
Check(element.restoreState(before), "undo of the first move failed")
Native("undo did not hand the menu back to Blizzard's layout")
Check(element.restoreState(after) and State(menu).parent == bar and At(530, -44) and State(bar).shown
    and settings.preset == "custom", "redo did not give the bar its menu and position again")
Check(element.restoreState(before), "undo after redo failed")
Check(not element.resetPosition(), "reset claimed to move a menu Blizzard places")
Native("reset wrote a position while Blizzard places the menu")
Check(element.extraControls[2].set(5) and settings.spacing == 5 and State(menu).parent == bar and At(490, -56)
    and State(bar).shown, "a popup control had no effect in Blizzard's layout or left the bar hidden")
Check(element.restoreState(before), "undo of a popup control failed")
Native("undo of a popup control did not hand the menu back")
NS.DB.theme = NS.DB.theme or {}
NS.DB.theme.classColorBase = { microPreset = "blizzard" }
settings.preset = "custom"
local classedBefore = element.captureState()
Check(element.movePosition({ state = classedBefore, deltaX = 40, deltaY = 12, phase = "commit" })
    and settings.layoutMode == "owned" and NS.DB.theme.classColorBase.microPreset == "",
    "taking over a classed Blizzard layout kept the waiting Blizzard style")
Check(element.restoreState(classedBefore) and settings.layoutMode == "blizzard" and settings.preset == "custom"
    and NS.DB.theme.classColorBase.microPreset == "blizzard",
    "undo of a Blizzard layout takeover lost the waiting Blizzard style")
settings.preset, NS.DB.theme.classColorBase = "blizzard", nil
combat = true
Check(not element.movePosition({ state = before, deltaX = 40, deltaY = 12, phase = "commit" })
    and not element.restoreState(after), "the menu changed hands in combat")
combat = false
Native("a refused move changed the settings")
hostMover = true
Check(not element.isEnabled() and not element.getFrame(), "the Micro Menu got a second mover beside MSUF's own")
hostMover = false
AsBlizzard(menu.OverrideMicroMenuPosition, menu, overrideBar, "BOTTOM", overrideBar, "BOTTOM", 0, 0)
Check(not element.isEnabled(), "a vehicle's menu got a mover")
AsBlizzard(menu.ResetMicroMenuPosition, menu)
AsBlizzard(menu.Hide, menu)
Check(not element.isEnabled(), "a menu Blizzard hid got a mover")
AsBlizzard(menu.Show, menu)
NS.MicroMenuSkin.active = false
Check(not element.isEnabled() and element.restoreState(before), "a switched-off Micro Bar skin kept its mover or broke discard")
element.onSessionChanged(false)
Clean("moving the menu from Blizzard's layout")

-- Retail 12.1.7 moved the queue eye from MicroMenu:Layout to its own
-- UpdateDefaultAnchor, which only Edit Mode's passes call. The bar places the
-- eye by that same rule whenever it takes the menu or hands it back, without
-- the eye's Edit Mode setters, which write Edit Mode fields.
do
    fields.UpdateQueueStatusAnchors = false
    MicroMenuPositionEnum = nil
    FrameUtilQuadrantEnum = { BottomLeft = 1, BottomRight = 2, TopLeft = 3, TopRight = 4 }
    FrameUtil.GetScreenQuadrant = function() return FrameUtilQuadrantEnum.BottomRight end
    local eye, default, placed = Widget("QueueStatusButton", UIParent), true, 0
    QueueStatusButton, QueueStatusFrame = eye, Widget("QueueStatusFrame", UIParent)
    eye.UpdatePosition = false
    eye.ClearAllPointsBase, eye.SetPointBase = eye.ClearAllPoints, eye.SetPoint
    function eye:ClearAllPoints() Violation("QueueStatusButton:ClearAllPoints"); self:ClearAllPointsBase() end
    function eye:SetPoint(...) Violation("QueueStatusButton:SetPoint"); self:SetPointBase(...) end
    function eye:IsInDefaultPosition() return default end
    -- QueueStatusFrameOverrides.lua (Mainline) for a menu at the bottom right.
    function eye:UpdateDefaultAnchor()
        placed = placed + 1
        if not self:IsInDefaultPosition() then return end
        local horizontal, scale = MicroMenu.isHorizontal, self:GetScale()
        self:ClearAllPoints()
        if MicroMenu:GetParent() ~= MicroMenuContainer then
            local corner = horizontal and "BOTTOMLEFT" or "TOPRIGHT"
            self:SetPoint(corner, MicroMenuContainer, corner, 0, 0)
        elseif horizontal then
            self:SetPoint("BOTTOMRIGHT", MicroMenu, "BOTTOMLEFT", -15 / scale, 12 / scale)
        else
            self:SetPoint("BOTTOMRIGHT", MicroMenu, "TOPRIGHT", 0, 18 / scale)
        end
    end
    local function EditModePass() AsBlizzard(eye.UpdateDefaultAnchor, eye) end
    EditModeManagerFrame.UpdateSystem = EditModePass
    local function EyeAt(relative, relativePoint, step)
        local at = State(eye).points
        Check(#at == 1 and at[1][2] == relative and at[1][3] == relativePoint,
            step .. ": the queue eye is at " .. tostring(at[1] and State(at[1][2]).name) .. " " .. tostring(at[1] and at[1][3]))
    end

    settings.layoutMode = "blizzard"
    Owned.Apply(menu, settings)
    EditModePass()
    EyeAt(menu, "BOTTOMLEFT", "Blizzard's layout")
    settings.layoutMode = "owned"
    Owned.Apply(menu, settings)
    EyeAt(container, "BOTTOMLEFT", "taking the menu")
    EditModePass()
    EyeAt(container, "BOTTOMLEFT", "an Edit Mode pass with the bar on")
    AsBlizzard(menu.OverrideMicroMenuPosition, menu, overrideBar, "BOTTOM", overrideBar, "BOTTOM", 0, 0)
    AsBlizzard(menu.ResetMicroMenuPosition, menu)
    Check(State(menu).parent == bar, "the bar did not take the menu back after the vehicle")
    EyeAt(container, "BOTTOMLEFT", "leaving a vehicle with the bar on")
    settings.layoutMode = "blizzard"
    Owned.Apply(menu, settings)
    Check(State(menu).parent == container, "Blizzard's layout did not get the menu")
    EyeAt(menu, "BOTTOMLEFT", "handing the menu back")

    -- Edit Mode's orientation decides the eye's corner, not the owned bar's,
    -- and the ticket button's hook does not place the eye again.
    fields.isHorizontal = false
    settings.layoutMode = "owned"
    Owned.Apply(menu, settings)
    EyeAt(container, "TOPRIGHT", "a vertical Blizzard menu")
    placed = 0
    AsBlizzard(menu.UpdateHelpTicketButtonAnchor, menu)
    Check(placed == 0, "anchoring the ticket button placed the queue eye again")
    fields.isHorizontal = true

    -- The player's own spot and a frame that holds the eye keep it, and WoW
    -- Forever's eye belongs to the minimap.
    local function Untouched(step)
        eye:ClearAllPointsBase()
        Owned.Apply(menu, settings)
        Check(#State(eye).points == 0, step)
    end
    default = false
    Untouched("the bar moved an eye the player placed in Edit Mode")
    default = true
    State(eye).parent = Widget("MSUFSuiteMinimap", UIParent)
    Untouched("the bar took the eye from the frame that holds it")
    State(eye).parent, NS.Client.isForever = UIParent, true
    Untouched("the bar moved WoW Forever's eye off the minimap")
    NS.Client.isForever = false
    Owned.Disable(menu)
    Clean("placing the queue eye")
end

-- Engine Harmony: mouseover on Retail hides the owned bar via a sibling secure
-- hover sensor (zero C++ rendering while unhovered) without touching MicroMenu;
-- Forever falls back to alpha 0 and signals MicroMenuVisual to hide its overlays.
do
    local sensorFrame
    local origCreateFrame = CreateFrame
    local function RunSnippet(frame, snippet)
        assert(setfenv(assert(loadstring(snippet)), { self = frame }))()
    end
    CreateFrame = function(kind, name, parent, template)
        local frame = origCreateFrame(kind, name, parent, template)
        if name == "MapkoSkinMicroBarHoverSensor" then
            sensorFrame = frame
            local own = State(frame)
            own.attrs, own.refs = {}, {}
            function frame:SetAttribute(k, v) own.attrs[k] = v end
            function frame:GetAttribute(k) return own.attrs[k] end
            function frame:SetFrameRef(k, target)
                local proxy = {
                    Show = function() target:Show() end,
                    Hide = function() target:Hide() end,
                    IsShown = function() return target:IsShown() end,
                    IsUnderMouse = function() return State(target).underMouse == true end,
                    RegisterAutoHide = function(_, delay) State(target).autoHide = delay end,
                    AddToAutoHide = function(_, other) State(target).autoHidePeer = other end,
                    UnregisterAutoHide = function() State(target).autoHide = nil State(target).autoHidePeer = nil end,
                }
                own.refs[k] = proxy
            end
            function frame:GetFrameRef(k) return own.refs[k] end
            function frame:Execute(snippet) RunSnippet(frame, snippet) end
        end
        return frame
    end
    local followCalls = {}
    local origFollow = NS.MicroMenuVisual.FollowBarAlpha
    NS.MicroMenuVisual.FollowBarAlpha = function(follow, hidden)
        followCalls[#followCalls + 1] = { follow = follow, hidden = hidden }
    end

    settings.layoutMode, settings.visibility = "owned", "mouseover"
    Owned.Apply(menu, settings)
    Check(sensorFrame ~= nil and State(sensorFrame).shown and not State(bar).shown and State(bar).alpha == 1,
        "Retail mouseover Micro Bar did not hide bar behind its secure hover sensor")
    State(bar).underMouse = true
    RunSnippet(sensorFrame, State(sensorFrame).attrs._onenter)
    Check(State(bar).shown and State(bar).autoHide == 0.12 and State(bar).autoHidePeer == sensorFrame,
        "hovering the Micro Bar sensor did not reveal the bar with auto-hide")
    State(bar).underMouse = false
    RunSnippet(sensorFrame, State(sensorFrame).attrs._onleave)
    Check(not State(bar).shown, "leaving the Micro Bar sensor did not hide the bar")
    Owned.Disable(menu)
    Check(not State(sensorFrame).shown and State(bar).autoHide == nil,
        "disabling the Micro Bar left its hover sensor armed")

    -- Forever keeps the alpha fallback and passes hidden=true so MicroMenuVisual hides overlays.
    NS.Client.isForever = true
    followCalls = {}
    Owned.Apply(menu, settings)
    Check(not State(sensorFrame).shown and State(bar).shown and State(bar).alpha == 0,
        "Forever mouseover Micro Bar did not use alpha fallback")
    local lastFollow = followCalls[#followCalls]
    Check(lastFollow and lastFollow.follow == true and lastFollow.hidden == true,
        "Forever mouseover fallback did not signal MicroMenuVisual to hide overlays")
    -- Combat override while Forever mouseover overlays are hidden must restore overlays immediately.
    combat = true
    AsBlizzard(menu.OverrideMicroMenuPosition, menu, overrideBar, "BOTTOM", overrideBar, "BOTTOM", 0, 0)
    lastFollow = followCalls[#followCalls]
    Check(lastFollow and lastFollow.follow == false and lastFollow.hidden == false,
        "combat vehicle override left MicroMenuVisual overlays hidden")
    combat = false
    AsBlizzard(menu.ResetMicroMenuPosition, menu)
    Owned.Disable(menu)
    NS.Client.isForever = false
    NS.MicroMenuVisual.FollowBarAlpha = origFollow
    CreateFrame = origCreateFrame
    settings.visibility = "always"
    Clean("mouseover hover sensor")
end

-- No Blizzard field changed through the skin.
Check(fields.stride == 2 and fields.overrideScale == nil and fields.oldGridSettings == nil
    and fields.dirty == nil and fields.isHorizontal == true, "a MicroMenu field changed")
local source = assert(io.open(root .. "/MSUF_Suite_Skin/Adapters/OwnedMicroBar.lua", "rb")):read("*a")
Check(not source:find(":SetOverrideScale(", 1, true) and not source:find(":ResetMicroMenuPosition(", 1, true)
    and not source:find(":ClearOverrideScale(", 1, true), "the owned bar still calls Blizzard's field-writing methods")

print("Suite skin owned Micro Bar taint: " .. checks .. " checks passed")
