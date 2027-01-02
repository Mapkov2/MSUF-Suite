local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, label)
    assert(value, label)
    checks = checks + 1
end

-- The client's securecallfunction reports an error and returns nothing.
local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2)
end
local function Reported(text)
    for index = 1, #reported do
        if reported[index]:find(text, 1, true) then return true end
    end
    return false
end

local function GeometryWrite(frame, release)
    local stopping = release and frame.receivingCombatStart
    assert(not frame.explicitProtected and not (frame.protected and (_G.combat or _G.combatEdge and not stopping)),
        "contract: protected geometry write on " .. tostring(frame.name))
    frame.geometryWrites = (frame.geometryWrites or 0) + 1
end

local function Frame(name, parent, kind)
    local frame = {
        name = name, parent = parent, kind = kind or "Frame", shown = true,
        scale = 1, width = 600, height = 500, left = 100, top = 800,
        movable = true, scripts = {}, hooks = {},
    }
    -- ContainerFrame.xml, BankFrame.xml and Blizzard_PlayerSpellsFrame.xml
    -- install native visibility handlers before addon discovery.
    if name == "PlayerSpellsFrame" or name == "BankFrame" or name == "ContainerFrameCombinedBags"
        or name and name:match("^ContainerFrame%d+$") then
        frame.scripts.OnShow, frame.scripts.OnHide = function() end, function() end
    end
    function frame:GetName() return self.name end
    function frame:GetParent() return self.parent end
    function frame:SetParent(parent) self.parent = parent end
    function frame:GetObjectType() return self.kind end
    function frame:GetWidth() return self.width end
    function frame:GetHeight() return self.height end
    function frame:GetScale() return self.scale end
    function frame:GetEffectiveScale() return self.scale end
    function frame:SetScale(value) GeometryWrite(self); self.scale = value end
    function frame:IsResizable() return self.resizable end
    function frame:IsProtected() return self.protected or false, self.explicitProtected or false end
    function frame:IsForbidden() return false end
    function frame:IsShown() return self.shown end
    function frame:IsVisible() return self.shown and (self.parent == nil or self.parent:IsVisible()) end
    function frame:SetShown(value) if value then self:Show() else self:Hide() end end
    function frame:IsMouseOver() return false end
    function frame:GetFrameLevel() return self.frameLevel or 1 end
    function frame:GetAlpha() return self.alpha or 1 end
    function frame:SetAlpha(value) self.alpha = value end
    function frame:GetLeft() return self.left end
    function frame:GetRect()
        local bottom = self.bottom
        if self.GetBottom then bottom = self:GetBottom() end
        return self:GetLeft(), bottom, self:GetWidth(), self:GetHeight()
    end
    function frame:GetTop()
        local point = self.point
        if point and point[1] == "TOPLEFT" and point[3] == "BOTTOMLEFT" then return point[5] end
        return self.top
    end
    function frame:GetNumPoints() return 1 end
    function frame:GetPoint() return self.anchorName or "CENTER", UIParent, "CENTER", 0, 0 end
    function frame:SetSize(width, height) self.width, self.height = width, height end
    function frame:SetWidth(width) self.width = width end
    function frame:SetHeight(height) self.height = height end
    function frame:SetPoint(...) GeometryWrite(self); self.point = { ... } end
    function frame:ClearAllPoints() GeometryWrite(self); self.point = nil end
    function frame:SetFrameLevel(value) self.frameLevel = value end
    function frame:GetFrameStrata()
        return self.strata or (self.parent and self.parent:GetFrameStrata()) or "MEDIUM"
    end
    function frame:SetFrameStrata(value) self.strata = value end
    function frame:SetClampedToScreen(value) self.clamped = value end
    function frame:IsClampedToScreen() return self.clamped == true end
    function frame:SetMovable(value) GeometryWrite(self, value == false); self.movable = value end
    function frame:IsMovable() return self.movable end
    function frame:RegisterForDrag() end
    function frame:EnableMouse(value) self.mouseEnabled = value end
    function frame:StartMoving() GeometryWrite(self); self.moving = true end
    function frame:StopMovingOrSizing() GeometryWrite(self, true); self.moving = false end
    function frame:RegisterForClicks() end
    function frame:SetButtonState() end
    function frame:SetNormalTexture(value) self.normalTexture = value end
    function frame:SetHighlightTexture() end
    function frame:SetPushedTexture() end
    function frame:HasScript(name)
        return name == "OnShow" or name == "OnHide" or name == "OnSizeChanged" or self:GetScript(name) ~= nil
    end
    function frame:SetScript(name, callback) self.scripts[name] = callback end
    -- Like the client: a hook on an empty script slot becomes its handler.
    function frame:GetScript(name)
        return self.scripts[name] or (self.hooks[name] and self.hooks[name][1])
    end
    function frame:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
    function frame:UnregisterEvent(event) if self.events then self.events[event] = nil end end
    function frame:HookScript(name, callback)
        self.hooks[name] = self.hooks[name] or {}
        table.insert(self.hooks[name], callback)
    end
    function frame:Show()
        self.shown = true
        for _, callback in ipairs(self.hooks.OnShow or {}) do callback(self) end
    end
    function frame:Hide()
        self.shown = false
        for _, callback in ipairs(self.hooks.OnHide or {}) do callback(self) end
    end
    function frame:CreateTexture()
        local texture = { shown = true }
        self.textures = self.textures or {}
        self.textures[#self.textures + 1] = texture
        function texture:SetAllPoints() end
        function texture:SetColorTexture(...) self.color = { ... } end
        function texture:ClearAllPoints() self.point = nil end
        function texture:SetPoint(...) self.point = { ... } end
        function texture:SetSize(width, height) self.width, self.height = width, height end
        function texture:SetHeight(height) self.height = height end
        function texture:SetRotation(angle) self.angle = angle end
        function texture:SetSnapToPixelGrid(snap) self.snap = snap end
        function texture:SetTexelSnappingBias(bias) self.bias = bias end
        function texture:Show() self.shown = true end
        function texture:Hide() self.shown = false end
        return texture
    end
    function frame:CreateLine()
        local line = {}
        self.lines = self.lines or {}
        self.lines[#self.lines + 1] = line
        function line:SetThickness(value) self.thickness = value end
        function line:Show() self.shown = true end
        function line:Hide() self.shown = false end
        function line:SetStartPoint(point, relativeTo, x, y)
            assert(type(relativeTo) == "table", "Line:SetStartPoint needs a relative region")
            self.startPoint = { point, relativeTo, x, y }
        end
        function line:SetEndPoint(point, relativeTo, x, y)
            assert(type(relativeTo) == "table", "Line:SetEndPoint needs a relative region")
            self.endPoint = { point, relativeTo, x, y }
        end
        function line:SetColorTexture(...) self.color = { ... } end
        return line
    end
    function frame:CreateFontString()
        return {
            SetPoint = function() end, SetJustifyH = function() end,
            SetText = function(self, text) self.text = text end, SetTextColor = function() end,
        }
    end
    return frame
end

UIParent = Frame("UIParent")
UIParent.width, UIParent.height = 1920, 1080
-- Every client defines Enum; this one has no ForbiddenAspect (WindowControlPolicy.CanNativeClick).
Enum = Enum or {}
Enum.ForbiddenAspect = { ScriptedInput = 1 }
GetCursorPosition = function() return _G.cursorX or 0, _G.cursorY or 0 end
InCombatLockdown = function() return _G.combat or false end
-- Retail and Forever always have this; the left button stays held unless a
-- check below releases it.
IsMouseButtonDown = function() return true end
UIPanelWindows = { CharacterFrame = { area = "left" }, MerchantFrame = { area = "left" },
    ContainerFrameCombinedBags = { area = "left" } }
HideUIPanel = function(frame) frame:Hide() end
ShowUIPanel = function(frame) frame:Show() end
-- Forever's SmartNavigation post-hooks CreateFrame and rescans the panel above
-- the parent argument in the caller's (tainted) execution; skin controls inside
-- a Blizzard window are therefore created without one and parented afterwards.
local parentedCreates = 0
local createdFrames = {}
-- 12.x secret values: anything marked here reads as secret.
local secretValues = setmetatable({}, { __mode = "k" })
issecretvalue = function(value) return secretValues[value] == true end
CreateFrame = function(kind, _, parent)
    if parent ~= nil and parent ~= UIParent then parentedCreates = parentedCreates + 1 end
    local frame = Frame(nil, parent, kind)
    createdFrames[#createdFrames + 1] = frame
    return frame
end
-- WoW Forever's SmartNavigation scans a panel it focuses or whose subtree gets
-- a new frame (Blizzard_GamepadSmartNavigation/SmartNavigation.lua:1612-1658,
-- Utility.lua:208-260) in secure code. SmartNavigation_CanFocusFrame
-- (Utility.lua:196-206) reads GetScript("OnMouseUp") and GetScript("OnMouseDown")
-- of every descendant that is not a Button or EditBox: a skin handler there is
-- a skin-tainted value in that execution (B on the Game Menu then had
-- SetPreferredGamepadInteractTarget blocked, MSUF_Suite_Skin blamed).
local function SkinHandlerSeenBySmartNavigation(panel)
    for _, frame in ipairs(createdFrames) do
        local ancestor = frame.parent
        while ancestor and ancestor ~= panel do ancestor = ancestor.parent end
        if ancestor == panel and frame.kind ~= "Button" and frame.kind ~= "EditBox"
            and (frame:GetScript("OnMouseUp") ~= nil or frame:GetScript("OnMouseDown") ~= nil) then
            return frame
        end
    end
end
local panelPositionHook, calendarEventHook
-- Blizzard's panel manager: the window it lays out holds the left slot, and
-- its pass anchors at offset / scale (FramePositionDelegate:UpdateUIPanelPositions).
local panelSlots = {}
GetUIPanel = function(slot) return panelSlots[slot] end
UpdateUIPanelPositions = function(frame)
    if frame then
        panelSlots.left = frame
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30 / frame.scale, -90 / frame.scale)
    end
    if panelPositionHook then panelPositionHook(frame) end
end
hooksecurefunc = function(name, callback, method)
    if type(name) == "table" then
        local object, key, post = name, callback, method
        local native = object[key]
        object[key] = function(...) native(...) post(...) end
        return
    end
    -- The UI scale fit hook comes with it (suite_window_controls_edges_contract.lua).
    if name == "UpdateScaleForFitForOpenPanels" then return end
    if name == "CalendarFrame_ShowEventFrame" then calendarEventHook = callback; return end
    assert(name == "UpdateUIPanelPositions")
    panelPositionHook = callback
end
local historyCalls = 0
-- Menu2 records history only while its window is shown (HostBridge.WithMenuHistory).
local menuWindow = { shown = true, IsShown = function(self) return self.shown end }
MSUF2 = { frame = menuWindow, RunWithHistory = function(_, _, fn)
    historyCalls = historyCalls + 1
    return fn()
end }

local adapterPasses = 0
local combatJobs = {}
-- Registry.QueueJob runs a job once on the next frame (Core/Registry.lua).
local queuedJobs = {}
local function QueueJob(job)
    for _, pending in ipairs(queuedJobs) do if pending == job then return end end
    queuedJobs[#queuedJobs + 1] = job
end
local function CancelJob(job)
    for index, pending in ipairs(queuedJobs) do
        if pending == job then table.remove(queuedJobs, index) return end
    end
end
local function NextFrame()
    local jobs = queuedJobs
    queuedJobs = {}
    for _, job in ipairs(jobs) do job() end
end
C_Timer = { After = function(_, callback) QueueJob(callback) end }
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
local printed = {}
local NS = {
    Print = function(message) printed[#printed + 1] = message end,
    -- The skin's locale table (Locales/Localization.lua) is ready before
    -- any of this runs; here every key reads as itself.
    L = setmetatable({}, { __index = function(_, key) return key end }),
    DB = { enabled = true, skins = { blizzardWindows = true },
        windowControls = { enabled = true, scales = {}, positions = {} } },
    Theme = { GetColor = function() return 0.2, 0.3, 0.4, 1 end, IsSolidScope = function() return false end },
    Surface = { SkinOwnedButton = function(button, spec) button.surfaceSpec = spec; return true end },
    Registry = { AddListener = function() end, QueueJob = QueueJob, CancelJob = CancelJob, NotifyListeners = function() end },
    SuiteOwnership = { OwnsWindowGeometry = function() return false end },
    BlizzardCatalog = { FindByFrame = function(name)
        if name == "CharacterFrame" or name == "InspectFrame" then return { category = "character" } end
        if name == "WorldMapFrame" then return { category = "map" } end
        if name == "CalendarFrame" or name == "CalendarViewHolidayFrame" then return { category = "calendar" } end
        if name == "MerchantFrame" then return { category = "npc" } end
        if name == "ContainerFrameCombinedBags" then return { category = "inventory" } end
    end },
    IsCombatLocked = function() return InCombatLockdown() or _G.combatEdge == true end,
    CombatGate = { RunOrDefer = function(key, callback)
        if _G.combat or _G.combatEdge then combatJobs[key] = callback; return false end
        callback()
        return true
    end },
    -- Retail until the Forever check below; Client.lua loads before Defaults.
    Client = { isForever = false, IsGamepadUI = function() return false end },
    -- Blizzard.lua's adapter registry, which always loads with this file.
    Adapters = { ApplyAll = function() adapterPasses = adapterPasses + 1 end },
}
local core = { HostBridge = {} }
core.Suite = {}
assert(loadfile(root .. "/tools/fixtures/window_caption.lua"))("MSUF_Suite", core)
core.WindowCaption.PixelFactor = function() return nil end
NS.WindowActionSkin = NS.WindowActionSkin or { Yield = function() end }
-- CaptionTitles.lua loads before the chrome; these windows have no native title container.
NS.CaptionTitles = NS.CaptionTitles or { Restore = function() end, Fit = function() end }
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", core)
NS.SuiteCore = function() return core end
local bridgeHistoryCalls, withHistory = 0, core.HostBridge.WithMenuHistory
core.HostBridge.WithMenuHistory = function(...)
    bridgeHistoryCalls = bridgeHistoryCalls + 1
    return withHistory(...)
end
-- The real guards and layout limits, not stubs.
assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Defaults.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/DefaultsLooks.lua"))("MSUF_Suite_Skin", NS)
-- Windows ask Geometry whether they take shaped corners.
Enum.UITextureSliceMode, NS.path = { Stretched = 1 }, ""
assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/Geometry.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(arg[5] or root .. "/MSUF_Suite_Skin/Rendering/WindowControlPolicy.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/WindowControlNativeArt.lua"))("MSUF_Suite_Skin", NS)
local chromeFrames = #createdFrames
assert(loadfile(arg[3] or root .. "/MSUF_Suite_Skin/Rendering/WindowControlChrome.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/WindowCaptionFrames.lua"))("MSUF_Suite_Skin", NS)
-- The frame that looks at opening windows (WindowControlChrome.lua); one frame passes.
local watcher = createdFrames[chromeFrames + 1]
local function Watch(elapsed) watcher.scripts.OnUpdate(watcher, elapsed) end
assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/WindowControlDelegate.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/WindowControlUpdates.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(arg[2] or root .. "/MSUF_Suite_Skin/Rendering/WindowControls.lua"))("MSUF_Suite_Skin", NS)

-- Managed windows minimize and restore only through the secure delegate
-- (WindowControlDelegate.lua): the client's SecureActionButtonTemplate clicks
-- Blizzard's X or opener button. The plain cell and tab handlers refuse them,
-- since ShowUIPanel/HideUIPanel from skin code run the panel manager tainted.
local plainCreateFrame = CreateFrame
CreateFrame = function(kind, name, parent, template)
    local frame = plainCreateFrame(kind, name, parent, template)
    if template == "SecureActionButtonTemplate" then
        frame.template, frame.attributes = template, {}
        function frame:SetAttribute(key, value) self.attributes[key] = value end
        function frame:GetAttribute(key) return self.attributes[key] end
    end
    return frame
end
RegisterStateDriver = function(frame) frame.stateDriver = true end
NS.CombatGate.Cancel = NS.CombatGate.Cancel or function(key) combatJobs[key] = nil end
-- Hover the cell or tab, then the client's secure click: PreClick, the
-- target's own OnClick ("type1"/"clickbutton1"), PostClick.
local function SecureClickThrough(cell)
    function cell:IsMouseOver() return true end
    for _, hook in ipairs(cell.hooks.OnEnter or {}) do hook(cell) end
    local delegate
    for _, frame in ipairs(createdFrames) do
        if frame.template == "SecureActionButtonTemplate" then delegate = frame end
    end
    if delegate and delegate.shown and delegate.owner == cell then
        if delegate.scripts.PreClick then delegate.scripts.PreClick(delegate, "LeftButton") end
        if delegate:GetAttribute("type1") == "click" then
            local target = delegate:GetAttribute("clickbutton1")
            target.scripts.OnClick(target, "LeftButton")
        end
        if delegate.scripts.PostClick then delegate.scripts.PostClick(delegate, "LeftButton") end
    end
    function cell:IsMouseOver() return false end
end

-- Safety helpers always return a value, even when they refuse to read.
local Safety = NS.Safety
Check(type(Safety.Field(nil, "x")) == "nil" and select("#", Safety.Field(nil, "x")) == 1,
    "Safety.Field returned no value for a non-table")
Check(select("#", Safety.Call(nil, "X")) >= 1 and select("#", Safety.Read(nil, "X")) >= 1,
    "Safety.Call or Safety.Read returned no value for a non-table")
local probe = { IsForbidden = function() return false end, Quiet = function() end }
Check(select("#", Safety.Call(probe, "Missing")) >= 1 and select("#", Safety.Call(probe, "Quiet")) >= 1
    and type(Safety.Call(probe, "Quiet")) == "nil", "Safety.Call returned no value")
local forbidden = { IsForbidden = function() return true end, GetName = function() return "X" end }
Check(select("#", Safety.Call(forbidden, "GetName")) == 1 and Safety.Call(forbidden, "GetName") == nil
    and not Safety.Invoke(forbidden, "GetName"), "Safety called a method on a forbidden object")
Check(select(2, Safety.Call({ Pair = function() return 1, 2 end }, "Pair")) == 2,
    "Safety.Call dropped a result")

local character = Frame("CharacterFrame", UIParent)
character.CloseButton = Frame(nil, character, "Button")
character.CloseButton.scripts.OnClick = function() HideUIPanel(character) end
-- Its native opener: CharacterMicroButtonMixin:OnClick runs ToggleCharacter.
CharacterMicroButton = Frame("CharacterMicroButton", UIParent, "Button")
function CharacterMicroButton:IsEnabled() return true end
CharacterMicroButton.scripts.OnClick = function()
    if character:IsShown() then HideUIPanel(character) else ShowUIPanel(character) end
end
-- The Character window reads back the anchor it was given, as the client does.
function character:GetPoint()
    if self.point then return unpack(self.point) end
    return "CENTER", UIParent, "CENTER", 0, 0
end
Check(NS.WindowControls.Attach(character, "blizzardWindows"), "character panel was not attached")
local state = NS.WindowControls.states[character]
Check(state and state.grip and state.minimize and state.restore and not state.move,
    "window controls missing")
Check(state.titleDrag and state.titleDrag.mouseEnabled
    and state.titleDrag.parent == character,
    "window title is not a direct mouse drag target")
Check(parentedCreates == 0,
    "window controls passed a Blizzard window to CreateFrame (SmartNavigation rescans it tainted)")
Check(SkinHandlerSeenBySmartNavigation(character) == nil,
    "a skin Frame inside a Blizzard window has a mouse handler SmartNavigation reads (FV-2)")
do
    -- Client secrets keep the underlying Lua type. Use numeric stand-ins so
    -- these assertions depend on Safety.Public, not a mismatched Lua type.
    local secret, normalScale, normalWidth = 73129, character.GetScale, character.GetWidth
    secretValues[secret] = true
    character.GetWidth = function() return secret end
    state.grip.scripts.OnMouseDown(state.grip, "LeftButton")
    Check(not state.drag and not state.grip.scripts.OnUpdate, "secret width armed a grip drag")
    character.GetWidth = normalWidth
    character.GetScale = function() return secret end
    state.grip.scripts.OnMouseDown(state.grip, "LeftButton")
    Check(not state.drag and not state.grip.scripts.OnUpdate, "secret scale armed a grip drag")
    character.GetScale = normalScale
    state.grip.scripts.OnMouseDown(state.grip, "LeftButton")
    Check(state.drag ~= nil, "a grip did not recover after public geometry returned")
    local before, historyBefore = character.geometryWrites, historyCalls
    character.GetScale = function() return secret end
    state.grip.scripts.OnUpdate(state.grip)
    Check(character.geometryWrites == before, "an active grip wrote a scale after the native scale became secret")
    state.grip.scripts.OnMouseUp(state.grip)
    Check(not state.drag and not state.grip.scripts.OnUpdate and historyCalls == historyBefore
        and NS.DB.windowControls.scales.CharacterFrame == nil, "the grip saved a secret scale or left its transient update")
    character.GetScale, secretValues[secret] = normalScale, nil
end
-- The first native pass can precede the hook installed by a custom move.
do
    Check(not panelPositionHook, "the native placement fixture already has a position hook")
    UpdateUIPanelPositions(character)
    local x, y = character.point[4], character.point[5]
    for _, left in ipairs({ 430, 480 }) do
        state.titleDrag.scripts.OnDragStart(state.titleDrag)
        character.left, character.top = left, 805
        state.titleDrag.scripts.OnDragStop(state.titleDrag)
        Check(character.point[4] == left, "the title did not detach from its native slot")
    end
    Check(NS.WindowControls.ResetLayout(), "could not reset the first move")
    NextFrame()
    Check(not NS.DB.windowControls.positions.CharacterFrame and character.point[4] == x and character.point[5] == y,
        "reset forgot the first native panel anchor")
end
-- A second panel already occupied the slot before its skin was attached.
for _, mode in ipairs({ "grip", "saved", "positions" }) do
    local panel = Frame("MerchantFrame", UIParent)
    panel.GetPoint = character.GetPoint
    UpdateUIPanelPositions(panel)
    local x, y = panel.point[4], panel.point[5]
    if mode == "saved" then NS.DB.windowControls.scales.MerchantFrame = 1.15 end
    Check(NS.WindowControls.Attach(panel, "first-scale"), "merchant panel did not attach")
    local controls = NS.WindowControls.states[panel]
    if mode ~= "saved" then
        local grip = controls.grip
        cursorX, cursorY = 500, 500
        grip.scripts.OnMouseDown(grip, "LeftButton")
        cursorX, cursorY = 620, 440
        grip.scripts.OnUpdate(grip)
        grip.scripts.OnMouseUp(grip)
    end
    Check(panel.scale == 1.15, "missing initial scale in " .. mode)
    for _, left in ipairs({ 430, 480 }) do
        controls.titleDrag.scripts.OnDragStart(controls.titleDrag)
        panel.left, panel.top = left, 805
        controls.titleDrag.scripts.OnDragStop(controls.titleDrag)
        Check(NS.DB.windowControls.positions.MerchantFrame, "the scaled panel did not move")
    end
    local reset = mode == "positions" and NS.WindowControls.ResetPositions or NS.WindowControls.ResetLayout
    Check(reset(), "could not reset the scaled panel")
    NextFrame()
    Check(panel.scale == (mode == "positions" and 1.15 or 1) and not NS.DB.windowControls.positions.MerchantFrame
        and math.abs(panel.point[4] * panel.scale - x) < .001 and math.abs(panel.point[5] * panel.scale - y) < .001,
        "reset used the scaled panel anchor after " .. mode)
    panel:Hide()
    NS.WindowControls.DisableOwner("first-scale")
    NS.DB.windowControls.scales.MerchantFrame = nil
end
UpdateUIPanelPositions(character)
-- The title strip's release net without a mouse handler: GLOBAL_MOUSE_UP,
-- registered only while the panel moves.
state.titleDrag.scripts.OnDragStart(state.titleDrag)
Check(character.moving and state.titleDrag.events and state.titleDrag.events.GLOBAL_MOUSE_UP,
    "a title drag did not watch for the mouse release")
state.titleDrag.scripts.OnEvent(state.titleDrag, "GLOBAL_MOUSE_UP", "LeftButton")
Check(not character.moving and not state.titleDrag.events.GLOBAL_MOUSE_UP,
    "a mouse release outside the title strip did not end the move")
NS.DB.windowControls.positions.CharacterFrame, historyCalls, bridgeHistoryCalls = nil, 0, 0
-- A grip press that changes nothing (a click, or A on the grip under Forever's
-- Gamepad UI, where SmartNavigation clicks it) stores no scale and no history.
state.grip.scripts.OnMouseDown(state.grip, "LeftButton")
state.grip.scripts.OnMouseUp(state.grip)
Check(historyCalls == 0 and NS.DB.windowControls.scales.CharacterFrame == nil and not state.customScale,
    "a grip press that changed nothing wrote a scale and a history entry")
Check(state.minimize.point[1] == "TOPRIGHT",
    "a bottom Close action incorrectly moved the minimize button to the footer")
cursorX, cursorY = 500, 500
state.grip.scripts.OnMouseDown(state.grip, "LeftButton")
Check(type(state.grip.scripts.OnUpdate) == "function", "drag lacks transient update")
cursorX, cursorY = 620, 440
state.grip.scripts.OnUpdate(state.grip)
state.grip.scripts.OnMouseUp(state.grip)
Check(character.scale > 1 and NS.DB.windowControls.scales.CharacterFrame == character.scale,
    "drag did not persist the panel scale")
Check(state.grip.scripts.OnUpdate == nil, "drag left a permanent update")
state.titleDrag.scripts.OnDragStart(state.titleDrag)
Check(character.moving, "title did not start dragging")
character.left, character.top = 420, 840
state.titleDrag.scripts.OnDragStop(state.titleDrag)
Check(not character.moving and NS.DB.windowControls.positions.CharacterFrame
    and NS.DB.windowControls.positions.CharacterFrame.x == math.floor(420 * character.scale + 0.5),
    "move did not persist a free position")
UpdateUIPanelPositions(character)
Check(character.point and character.point[4] ==
    NS.DB.windowControls.positions.CharacterFrame.x / character.scale,
    "Blizzard reflow replaced the saved position")
Check(historyCalls == 2, "move and scale were not committed through MSUF history")
Check(bridgeHistoryCalls == 2, "window geometry bypassed the Suite's host history boundary")
-- Releasing the title at the saved screen coordinates has no new undo step.
local previousPoint = NS.DB.windowControls.positions.CharacterFrame
state.titleDrag.scripts.OnDragStart(state.titleDrag)
character.left, character.top = 420, 840
state.titleDrag.scripts.OnDragStop(state.titleDrag)
Check(bridgeHistoryCalls == 2 and NS.DB.windowControls.positions.CharacterFrame == previousPoint,
    "returning to the same window position scanned history and replaced the saved point")
-- A fit-limited native scale can differ while rounding to the saved value.
local previousScale = NS.DB.windowControls.scales.CharacterFrame
character:SetScale(previousScale - 0.02)
state.grip.scripts.OnMouseDown(state.grip, "LeftButton")
character:SetScale(previousScale - 0.001)
state.grip.scripts.OnMouseUp(state.grip)
Check(bridgeHistoryCalls == 2 and NS.DB.windowControls.scales.CharacterFrame == previousScale,
    "releasing at an already saved scale scanned the profile history")
character:SetScale(previousScale)
-- With the menu window closed a move is stored without a record (two full profile snapshots).
menuWindow.shown = false
state.titleDrag.scripts.OnDragStart(state.titleDrag)
character.left, character.top = 400, 820
state.titleDrag.scripts.OnDragStop(state.titleDrag)
Check(historyCalls == 2 and bridgeHistoryCalls == 3
    and NS.DB.windowControls.positions.CharacterFrame.x == math.floor(400 * character.scale + 0.5),
    "a move with the menu window closed recorded history or was not stored")
menuWindow.shown = true
character:Hide()
character:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30, -90)
character:Show()
Check(character.point[4] == NS.DB.windowControls.positions.CharacterFrame.x / character.scale,
    "reopening the panel lost its saved position")
-- The plain handlers never hide or show a managed window; the delegate's
-- secure click of Blizzard's X and CharacterMicroButton does.
state.minimize.scripts.OnClick(state.minimize)
Check(character.shown and not state.restore.shown and not state.minimized,
    "the skin's own minimize hid a managed panel")
SecureClickThrough(state.minimize)
Check(not character.shown and state.restore.shown, "minimize did not leave a restore tab")
state.restore.scripts.OnClick(state.restore, "LeftButton")
Check(not character.shown and state.restore.shown, "the skin's own restore showed a managed panel")
SecureClickThrough(state.restore)
Check(character.shown and not state.restore.shown, "restore did not reopen the panel")
-- WoW Forever's Gamepad UI: its frame controls manager follows ShowUIPanel and
-- HideUIPanel in the caller's context, so the skin never drives the panel
-- manager then (SetPreferredGamepadInteractTarget stayed blocked otherwise).
-- No delegate there: a tab left from before waits, its right click dismisses it.
SecureClickThrough(state.minimize)
local panelCalls = 0
local nativeShow, nativeHide, nativeUpdate = ShowUIPanel, HideUIPanel, UpdateUIPanelPositions
ShowUIPanel = function(frame) panelCalls = panelCalls + 1; nativeShow(frame) end
HideUIPanel = function(frame) panelCalls = panelCalls + 1; nativeHide(frame) end
UpdateUIPanelPositions = function(frame) panelCalls = panelCalls + 1; nativeUpdate(frame) end
NS.Client.IsGamepadUI = function() return true end
state.restore.scripts.OnClick(state.restore, "LeftButton")
Check(not character.shown and state.restore.shown and panelCalls == 0,
    "restore drove the panel manager under the Gamepad UI")
state.restore.scripts.OnClick(state.restore, "RightButton")
Check(not state.restore.shown and not state.minimized, "the restore tab's right click did not dismiss it")
character:Show()
NS.WindowControls.Refresh()
Check(not state.minimize.shown, "the Gamepad UI kept the skin's minimize button")
state.minimize.scripts.OnClick(state.minimize)
Check(character.shown and not state.restore.shown and panelCalls == 0,
    "minimize drove the panel manager under the Gamepad UI")
NS.Client.IsGamepadUI = function() return false end
ShowUIPanel, HideUIPanel, UpdateUIPanelPositions = nativeShow, nativeHide, nativeUpdate
NS.WindowControls.Refresh()
Check(state.minimize.shown, "the minimize button did not come back without the Gamepad UI")
Check(NS.WindowControls.SetEnabled(false) and not state.grip.shown
    and not state.minimize.shown and not state.titleDrag.shown,
    "disabling controls left live buttons")
Check(NS.WindowControls.SetEnabled(true) and state.grip.shown
    and state.minimize.shown and state.titleDrag.shown, "reenabling controls failed")
Check(adapterPasses == 1, "reenabling controls did not reapply the adapters")
NS.DB.windowControls.scales.CharacterFrame = 1.11
NS.WindowControls:OnThemeChanged("profile")
NextFrame()
Check(character.scale == 1.11, "profile restore did not reapply saved scale")
NS.DB.windowControls.positions.CharacterFrame = { x = 325, y = -140 }
NS.WindowControls:OnThemeChanged("profile")
NextFrame()
Check(character.point[4] == 325 / character.scale,
    "profile restore did not reapply saved position")
NS.DB.windowControls.enabled = false
NS.WindowControls:OnThemeChanged("profile")
NextFrame()
Check(not state.grip.shown and not state.minimize.shown,
    "history restore did not hide disabled controls")
NS.DB.windowControls.enabled = true
NS.WindowControls:OnThemeChanged("profile")
NextFrame()

local merchant = Frame("MerchantFrame", UIParent)
Check(NS.WindowControls.Attach(merchant, "blizzardWindows"), "merchant did not attach")
local merchantState = NS.WindowControls.states[merchant]
merchantState.minimize.scripts.OnClick(merchantState.minimize)
Check(merchant:IsShown() and merchantState.restore:IsShown() and merchant.point[3] == "BOTTOMLEFT",
    "merchant minimize ended the native interaction")
merchantState.restore.scripts.OnClick(merchantState.restore, "LeftButton")
Check(merchant:IsShown() and not merchantState.restore:IsShown() and merchant.point[3] == "CENTER",
    "merchant restore did not return to the original anchor")
local settings = Frame("SettingsPanel")
settings.resizable = true
settings.ClosePanelButton = Frame(nil, settings, "Button")
settings.ClosePanelButton.anchorName = "TOPRIGHT"
settings.CloseButton = Frame(nil, settings, "Button")
Check(NS.WindowControls.Attach(settings, "settings")
    and NS.WindowControls.states[settings].grip
    and NS.WindowControls.states[settings].titleDrag,
    "Blizzard Settings was wrongly excluded for native resizability")
Check(NS.WindowControls.states[settings].minimize.point[2] == settings.ClosePanelButton,
    "Settings minimize was anchored beside the bottom Close action instead of the top X")
Check(not NS.WindowControls.states[settings].move,
    "the visible Move control still obscures the Blizzard window")
cursorX, cursorY = 500, 500
local settingsGrip = NS.WindowControls.states[settings].grip
settingsGrip.scripts.OnMouseDown(settingsGrip, "LeftButton")
cursorX, cursorY = 600, 450
settingsGrip.scripts.OnUpdate(settingsGrip)
settingsGrip.scripts.OnMouseUp(settingsGrip)
Check(settings.scale > 1 and NS.DB.windowControls.scales.SettingsPanel == settings.scale,
    "the Settings resize grip is visible but cannot scale the window")
local settingsTitle = NS.WindowControls.states[settings].titleDrag
settingsTitle.scripts.OnDragStart(settingsTitle)
Check(settings.moving, "dragging the Settings title did not move the window")
settings.left, settings.top = 380, 760
settingsTitle.scripts.OnDragStop(settingsTitle)
Check(not settings.moving and NS.DB.windowControls.positions.SettingsPanel
    and NS.DB.windowControls.positions.SettingsPanel.x == math.floor(380 * settings.scale + 0.5),
    "dragging the Settings title did not persist its position")
local bags = Frame("ContainerFrameCombinedBags", UIParent)
bags.CloseButton = Frame(nil, bags, "Button")
Check(not NS.WindowControls.Attach(bags, "blizzardWindows"), "bags were modified")
local protected = Frame("CharacterFrame", UIParent)
protected.CloseButton = Frame(nil, protected, "Button")
protected.protected = true
Check(not NS.WindowControls.Attach(protected, "blizzardWindows"), "protected frame was modified")
combat = true
local other = Frame("CharacterFrame", UIParent)
other.CloseButton = Frame(nil, other, "Button")
Check(NS.WindowControls.Attach(other, "combat-create"), "safe combat window lost its controls")
other:Hide()
combat = false
NS.WindowControls.DisableOwner("combat-create")
Check(NS.WindowControls.ResetScales() and character.scale == 1
    and NS.DB.windowControls.scales.CharacterFrame == nil, "reset failed")
Check(NS.WindowControls.ResetPositions()
    and NS.DB.windowControls.positions.CharacterFrame == nil
    and character.point[1] == "TOPLEFT" and character.point[4] == 30,
    "position reset did not return to Blizzard layout")

-- Forever's authored placement is a virtual default, not a saved position.
NS.Client = { isForever = true, IsGamepadUI = function() return false end }
NS.DB.theme = { look = "foreverGlass" }
NS.WindowControls:OnThemeChanged("theme", "look")
NextFrame()
Check(state.defaultPosition and character.point[4] == 0
    and NS.DB.windowControls.positions.CharacterFrame == nil,
    "Forever character default was not docked without saving a position")
Check(state.titleDrag.shown and state.titleDrag.mouseEnabled,
    "Forever character title is not available for mouse dragging")
UpdateUIPanelPositions(character)
Check(character.point[4] == 0, "Blizzard reflow displaced the Forever dock")
NS.DB.windowControls.positions.CharacterFrame = { x = 325, y = -140 }
NS.WindowControls:OnThemeChanged("profile")
NextFrame()
Check(not state.defaultPosition and character.point[4] == 325,
    "saved position did not override the Forever dock")
Check(NS.WindowControls.ResetPositions() and state.defaultPosition
    and character.point[4] == 0,
    "reset did not restore the Forever default")
NS.DB.theme.look = "midnight"
NS.WindowControls:OnThemeChanged("theme", "look")
NextFrame()
Check(not state.defaultPosition and character.point[4] == 30,
    "switching away from Forever did not restore native placement")

-- The scale drag stops itself when the button is released outside the grip
-- or the panel hides, without waiting for OnMouseUp.
local mouseDown = true
IsMouseButtonDown = function() return mouseDown end
cursorX, cursorY = 500, 500
state.grip.scripts.OnMouseDown(state.grip, "LeftButton")
cursorX, cursorY = 560, 470
state.grip.scripts.OnUpdate(state.grip)
mouseDown = false
state.grip.scripts.OnUpdate(state.grip)
Check(state.grip.scripts.OnUpdate == nil and state.drag == nil
    and NS.DB.windowControls.scales.CharacterFrame == character.scale,
    "a released mouse button did not end the scale drag")
mouseDown = true
state.grip.scripts.OnMouseDown(state.grip, "LeftButton")
character:Hide()
Check(state.grip.scripts.OnUpdate == nil and state.drag == nil,
    "hiding the panel left the scale drag running")
character:Show()
IsMouseButtonDown = function() return true end
Check(state.grip.scripts.OnMouseDown == settingsGrip.scripts.OnMouseDown
    and state.titleDrag.scripts.OnDragStart == settingsTitle.scripts.OnDragStart,
    "window controls allocate script handlers per panel")

-- A reset puts a panel back where Blizzard's last pass put it and never runs
-- that pass itself: from the skin's code ShowUIPanel, HideUIPanel and
-- UpdateUIPanelPositions run the panel manager under the skin's taint. An
-- anchor write that raises on the way is reported, the reset says it failed,
-- and the layout hook still re-places saved panels afterwards.
NS.DB.windowControls.positions.CharacterFrame = { x = 200, y = -100 }
NS.WindowControls:OnThemeChanged("profile")
NextFrame()
local nativeLayout, nativePoint = UpdateUIPanelPositions, character.SetPoint
UpdateUIPanelPositions = function() error("the reset ran Blizzard's panel layout pass") end
local failPoint = true
function character:SetPoint(...)
    if failPoint then
        failPoint = false
        error("panel anchor failed")
    end
    return nativePoint(self, ...)
end
Check(NS.WindowControls.ResetPositions() == false and Reported("panel anchor failed")
    and not Reported("panel layout pass"), "a failed native restore was reported as a successful reset")
character.SetPoint, UpdateUIPanelPositions = nativePoint, nativeLayout
NS.DB.windowControls.positions.CharacterFrame = { x = 150, y = -60 }
NS.WindowControls:OnThemeChanged("profile")
NextFrame()
UpdateUIPanelPositions(character)
Check(character.point[4] == 150 / character.scale,
    "the panel layout hook stayed suspended after a failed reset")

-- Panel passes and shows re-place the grip and title strip of every open
-- window. Focus observes both, so an unchanged anchor or level is kept.
do
    local writes = 0
    local function Track(control)
        local points = {}
        function control:ClearAllPoints() writes = writes + 1; points = {} end
        function control:SetPoint(point, relative, relativePoint, x, y)
            writes = writes + 1
            for index, entry in ipairs(points) do
                if entry[1] == point then table.remove(points, index) break end
            end
            points[#points + 1] = { point, relative, relativePoint, x, y }
            self.point = points[#points]
        end
        function control:GetNumPoints() return #points end
        function control:GetPoint(index) if points[index] then return unpack(points[index]) end end
        local setLevel = control.SetFrameLevel
        function control:SetFrameLevel(value) writes = writes + 1; setLevel(self, value) end
    end
    Track(state.grip); Track(state.titleDrag)
    NS.WindowControls.Refresh()
    writes = 0
    for _ = 1, 5 do UpdateUIPanelPositions(character) end
    NS.WindowControls.Refresh()
    print(("5 panel passes and a refresh of a placed window: %d grip and title strip writes"):format(writes))
    Check(writes == 0, "re-placing unchanged window controls rewrote their anchors or levels")
    state.grip:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    state.titleDrag:SetFrameLevel(1)
    writes = 0
    NS.WindowControls.Refresh()
    Check(writes > 0 and state.grip:GetNumPoints() == 1 and state.grip.point[1] == "BOTTOMRIGHT"
        and state.titleDrag:GetFrameLevel() > 1, "moved or relevelled window controls were not placed again")
end

-- Blizzard's panel pass runs for every open window: a caption whose window,
-- title, buttons and level stayed as they were is not laid out again.
do
    local list = Frame("AddonList", UIParent)
    local close = Frame(nil, list, "Button")
    list.CloseButton = close
    function list:GetRight() return self.left + self.width end
    function list:GetChildren() return close end
    close.left, close.top, close.width, close.height = 676, 800, 24, 24
    local listState = NS.WindowControls.Attach(list, "panel-pass") and NS.WindowControls.states[list]
    Check(listState and listState.closeCell and listState.closeCell.shown, "a caption window got no drawn X")
    local layouts, show = 0, NS.WindowControlChrome.ShowCaption
    NS.WindowControlChrome.ShowCaption = function(owner, ...)
        if owner == listState then layouts = layouts + 1 end
        return show(owner, ...)
    end
    local function Pass(expected, label)
        layouts = 0
        UpdateUIPanelPositions(list)
        Check(layouts == expected, label .. ": " .. layouts .. " caption layouts")
    end
    for _ = 1, 3 do Pass(0, "a panel pass laid out the caption of an unchanged window") end
    local oldX = listState.captionX
    close.left = close.left - 20
    Pass(1, "native X geometry changed without moving its window")
    Check(listState.captionX ~= oldX, "caption stayed at the old native X position")
    Pass(0, "the new native X geometry did not settle")
    close.frameLevel = 23
    Pass(1, "native X level changed without raising its window")
    Check(listState.closeCell:GetFrameLevel() == 25, "caption did not follow the new native X level")
    Pass(0, "the new native X level did not settle")
    local corner = Frame(nil, list, "Texture")
    corner.alpha = .8
    list.NineSlice = { TopRightCorner = corner }
    Pass(1, "a new root corner kept the previous caption art")
    Check(corner.alpha == 0, "native root corner was not faded")
    local replacement = Frame(nil, list, "Texture")
    replacement.alpha = .65
    list.NineSlice.TopRightCorner = replacement
    Pass(1, "a replacement corner kept the previous caption art")
    Check(corner.alpha == .8 and replacement.alpha == 0, "caption did not transfer its native corner fade")
    list.left = list.left + 10
    Pass(1, "a moved window kept its caption")
    Pass(0, "a moved window was laid out again on the next pass")
    local text = "Addons"
    function list:GetTitleText() return { GetText = function() return text end } end
    Pass(1, "a new title region kept the caption")
    text = "AddOns (3)"
    Pass(1, "a changed title kept the caption")
    Pass(0, "an unchanged title was laid out again")
    local title = Frame(nil, list, "FontString")
    function title:GetStringWidth() return self.textWidth end
    function title:GetText() return text end
    function list:GetTitleText() return title end
    title.textWidth = 100
    Pass(1, "a measurable title kept the text-only placement")
    Pass(0, "a measured title did not settle")
    title.textWidth = 145
    Pass(1, "different font width with unchanged text kept the old placement")
    Pass(0, "a resized title did not settle")
    list.height = list.height + 5
    Pass(1, "a height-only reflow kept the old placement")
    Pass(0, "a height-only reflow did not settle")
    local reads = 0
    function list:GetChildren() reads = reads + 1 return close end
    show(listState, listState.captionLevel)
    Check(reads == 1, "a layout read children separately for obstacles and native socket repair")
    list.frameLevel = 40
    Pass(1, "a raised window kept the caption level")
    Pass(0, "a raised window was laid out again on the next pass")
    close.shown = false
    Pass(1, "a hidden X kept its caption")
    close.shown = true
    Pass(1, "a shown X did not get its caption back")
    Check(listState.closeCell.shown and close.alpha == 0, "the caption did not come back with the X")
    NS.WindowControlChrome.ShowCaption = show
    list:Hide()
    NS.WindowControls.DisableOwner("panel-pass")
end

-- Stored scales remain stable in combat for safe panels. Protected panels
-- retain their native geometry and lose their controls outside combat.
local scaleBefore = character.scale
NS.DB.windowControls.scales.CharacterFrame = 1.25
combat = true
NS.WindowControls.Refresh()
Check(character.scale == 1.25, "a safe combat profile refresh lost its selected scale")
scaleBefore = character.scale
combat = false
character.protected = true
NS.WindowControls.Refresh()
Check(character.scale == scaleBefore and not state.grip.shown and not state.titleDrag.shown,
    "a protected panel was scaled or kept its window controls")
character.protected = false
NS.WindowControls.Refresh()
Check(character.scale == 1.25 and state.grip.shown and state.titleDrag.shown,
    "a panel that is no longer protected did not get its controls back")
character.protected = true
Check(not NS.WindowControls.Attach(character, "blizzardWindows")
    and not state.grip.shown and not state.titleDrag.shown,
    "a panel that became protected kept its grip and drag strip")
character.protected = false
Check(#reported == 1, "window controls reported unexpected errors: " .. table.concat(reported, "; "))

-- The invisible title strip takes the title area's clicks: reopening a panel
-- brings it back only while the controls are on for a skinning owner and
-- the panel can be controlled.
Check(NS.WindowControls.Attach(character, "blizzardWindows") and state.titleDrag.shown,
    "the character panel did not get its controls back")
NS.WindowControls.DisableOwner("blizzardWindows")
character:Hide()
character:Show()
Check(not state.titleDrag.shown, "reopening a released panel showed its title strip")
Check(NS.WindowControls.Attach(character, "blizzardWindows") and state.titleDrag.shown,
    "the character panel was not controllable again")
NS.DB.enabled = false
NS.WindowControls.Refresh()
character:Hide()
character:Show()
Check(not state.titleDrag.shown, "reopening a panel with skinning off showed its title strip")
NS.DB.enabled = true
NS.WindowControls.Refresh()
character.protected = true
character:Hide()
character:Show()
Check(not state.titleDrag.shown, "reopening a protected panel showed its title strip")
character.protected = false

-- Blizzard fits a checkFit panel to the screen with SetScale(1) each time it
-- opens (UIPanelUpdateScaleForFit, UIParentPanelManager.lua): the grip's
-- scale comes back before the stored position is placed with it. Turning the
-- controls off gives the panel Blizzard's scale back; turning them on, the
-- stored one.
local spells = Frame("PlayerSpellsFrame", UIParent)
local previousSpellsFlavor = NS.Client.isForever
NS.Client.isForever = false
spells.NineSlice = Frame(nil, spells)
spells.NineSlice:SetFrameLevel(5500)
Check(NS.WindowControls.Attach(spells, "blizzardWindows"), "the spellbook panel was not attached")
Check(NS.WindowControls.states[spells].grip:GetFrameLevel() == spells.NineSlice:GetFrameLevel() + 20,
    "Mainline spellbook grip stayed beneath native chrome")
NS.Client.isForever = previousSpellsFlavor
NS.DB.windowControls.scales.PlayerSpellsFrame = 0.8
NS.DB.windowControls.positions.PlayerSpellsFrame = { x = 400, y = -100 }
Check(NS.WindowControls.Refresh() and spells.scale == 0.8, "the stored spellbook scale was not applied")
spells:Hide()
spells:SetScale(1)
spells:Show()
Check(spells.scale == 0.8, "opening a checkFit panel undid the grip's scale")
Check(spells.point and spells.point[4] == 400 / 0.8, "the stored position was placed before the stored scale")
Check(NS.WindowControls.SetEnabled(false) and spells.scale == 1, "turning the controls off kept the grip's scale")
spells:Hide()
spells:Show()
Check(spells.scale == 1, "a panel without controls got the grip's scale when it opened")
Check(NS.WindowControls.SetEnabled(true) and spells.scale == 0.8, "turning the controls on lost the stored scale")
NS.WindowControls.DisableOwner("blizzardWindows")
Check(spells.scale == 1, "releasing the panel kept the grip's scale")
Check(NS.WindowControls.Attach(spells, "blizzardWindows") and spells.scale == 0.8,
    "attaching the panel again lost the stored scale")
NS.DB.windowControls.scales.PlayerSpellsFrame, NS.DB.windowControls.positions.PlayerSpellsFrame = nil, nil
NS.WindowControls.Refresh()

-- Both clients raise portrait chrome above their content: PlayerSpells sets
-- NineSlice to 5500; professions inherits the portrait level 500, above its
-- CraftingPage/BookPage at 100. Our grip must render above that chrome and
-- follow subsequent native frame-level changes without touching the pages.
do
    local previousSpellbook = _G.PlayerSpellsFrame
    for _, flavor in ipairs({ "Mainline", "Forever" }) do
    NS.Client.isForever = flavor == "Forever"
    for _, name in ipairs({ "PlayerSpellsFrame", "ProfessionsFrame" }) do
        local panel = Frame(name, UIParent)
        panel.NineSlice = Frame(nil, panel)
        panel.NineSlice:SetFrameLevel(name == "PlayerSpellsFrame" and 5500 or 500)
        local page = Frame(nil, panel)
        page:SetFrameLevel(100)
        if name == "PlayerSpellsFrame" then
            panel.SpellBookFrame = page
            -- Shared spellbook XML creates this explicitly secure button even
            -- in Camelot. Its outer portrait container is only implicitly secure.
            local secureButton = Frame(nil, page, "Button")
            secureButton.protected, secureButton.explicitProtected = true, true
            page.AssistedCombatRotationSpellFrame = { Button = secureButton }
            panel.protected, _G.PlayerSpellsFrame = true, panel
            local impostor = Frame(name, UIParent)
            impostor.protected = true
            Check(not NS.WindowControls.Attach(impostor, "foreverBooks"), "a named impostor bypassed protection")
        else
            panel.CraftingPage = page
        end
        Check(NS.WindowControls.Attach(panel, "foreverBooks"), name .. " did not attach")
        local controls = NS.WindowControls.states[panel]
        Check(controls.grip:GetFrameLevel() > panel.NineSlice:GetFrameLevel()
            and controls.titleDrag:GetFrameLevel() > panel.NineSlice:GetFrameLevel(),
            name .. " controls stayed beneath native portrait chrome/content")
        Check(controls.minimize and controls.minimize.shown and controls.minimize.point[2] == panel,
            name .. " lost an independent minimize when its X is unavailable")
        if name == "ProfessionsFrame" then
            -- Native Create button: width80, height28, BOTTOMRIGHT(-9,+7)
            -- or y13 when minimized. Calculate the grip's actual rectangle.
            local anchor = controls.grip.point
            Check(anchor[2] == panel and anchor[3] == "BOTTOMRIGHT", "profession grip uses an unexpected anchor")
            local left = anchor[4] - (anchor[1]:match("RIGHT$") and controls.grip.width or 0)
            local top = anchor[5] + (anchor[1]:match("^TOP") and 0 or controls.grip.height)
            local right, bottom = left + controls.grip.width, top - controls.grip.height
            if NS.Client.isForever then
                Check(anchor[1] == "TOPRIGHT" and right == 0 and top == 3,
                    "Forever profession grip is not docked to the lower right border")
            else
                Check(left >= 0 and top <= 0, "profession grip overlaps the right tab column or lower footer")
            end
            for _, createBottom in ipairs({ 7, 13 }) do
                Check(right <= -89 or left >= -9 or top <= createBottom or bottom >= createBottom + 28,
                    "profession grip intercepts the native Create button")
            end
        end
        panel.NineSlice:SetFrameLevel(panel.NineSlice:GetFrameLevel() + 50)
        panel:Hide()
        panel:Show()
        Check(controls.grip:GetFrameLevel() > panel.NineSlice:GetFrameLevel(),
            name .. " reopening did not refresh the grip level")
        Check(page:GetFrameLevel() == 100, name .. " controls changed the native content level")
        panel.left, panel.top = 100, 800
        cursorX, cursorY = 650, 350
        controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
        cursorX, cursorY = 760, 260
        controls.grip.scripts.OnUpdate(controls.grip)
        controls.grip.scripts.OnMouseUp(controls.grip)
        Check(panel.scale > 1 and math.abs(NS.DB.windowControls.scales[name] - panel.scale) < 0.001,
            name .. " grip did not save its scale")
        Check(panel.width == 600 and panel.height == 500 and not controls.grip.scripts.OnUpdate,
            name .. " scale changed native layout or left a running drag")
        local savedScale = panel.scale
        panel:Hide()
        panel:SetScale(1)
        panel:Show()
        Check(panel.scale == savedScale, name .. " native reopening lost the saved scale")
        if name == "PlayerSpellsFrame" then
            controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
            local beforeCombatScale, beforeCombatWrites = panel.scale, panel.geometryWrites
            combatJobs[controls.replayKey] = nil
            combat = true
            cursorX, cursorY = 900, 100
            controls.grip.scripts.OnUpdate(controls.grip)
            Check(panel.scale == beforeCombatScale and panel.geometryWrites == beforeCombatWrites
                and not controls.grip.scripts.OnUpdate, "combat did not stop the protected spellbook scale drag")
            combat = false
            Check(not combatJobs[controls.replayKey], "a motionless combat scale drag queued work")
            -- A size dragged before combat is kept, for a first and for an earlier saved size.
            for _, start in ipairs({ 1, savedScale }) do
                NS.DB.windowControls.scales[name] = start ~= 1 and start or nil
                NS.WindowControls.Refresh()
                Check(panel.scale == start, "the spellbook did not start at its stored size")
                cursorX, cursorY = 900, 100
                controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
                cursorX, cursorY = 860, 140
                controls.grip.scripts.OnUpdate(controls.grip)
                local dragged, draggedWrites = panel.scale, panel.geometryWrites
                local getScale, hiddenScale = panel.GetScale, {}
                secretValues[hiddenScale] = true
                if start ~= 1 then panel.GetScale = function() return hiddenScale end end
                combat = true
                controls.grip.scripts.OnUpdate(controls.grip)
                controls.grip.scripts.OnMouseUp(controls.grip)
                Check(dragged ~= start and panel.geometryWrites == draggedWrites and not controls.drag
                    and NS.DB.windowControls.scales[name] == dragged,
                    "combat during a spellbook scale drag lost its size or wrote protected geometry")
                combat = false
                panel.GetScale, secretValues[hiddenScale] = getScale, nil
                local replay = combatJobs[controls.replayKey]
                combatJobs[controls.replayKey] = nil
                replay()
                Check(panel.scale == dragged, "the interrupted spellbook size did not survive combat")
                Check(NS.WindowControls.SetEnabled(false) and panel.scale == 1
                    and NS.WindowControls.SetEnabled(true) and panel.scale == dragged,
                    "turning the controls off kept the interrupted spellbook size")
            end
            NS.DB.windowControls.scales[name] = savedScale
            NS.WindowControls.Refresh()
            panel:SetMovable(false)
            controls.titleDrag.scripts.OnDragStart(controls.titleDrag)
            Check(panel.moving and panel.movable, "implicit spellbook root could not move outside combat")
            -- Only the actual combat-start callback may release this drag
            -- before native lockdown. A normal drag stop below must defer.
            combatEdge, panel.receivingCombatStart = true, true
            controls.titleDrag.scripts.OnEvent(controls.titleDrag, "PLAYER_REGEN_DISABLED")
            Check(not panel.moving and not panel.movable and not controls.stopPending, "combat edge left the book attached")
            combatEdge, panel.receivingCombatStart = false, nil
            controls.titleDrag.scripts.OnDragStart(controls.titleDrag)
            local writes = panel.geometryWrites
            panel.left, panel.top = 415, 780
            local stoppedX = math.floor(panel.left * panel:GetEffectiveScale() + 0.5)
            combatEdge = true -- Suite refuses before InCombatLockdown changes.
            controls.titleDrag.scripts.OnDragStop(controls.titleDrag)
            combatEdge, combat = false, true
            panel:Hide()
            panel:Show()
            NS.WindowControls.Attach(panel, "foreverBooks")
            NS.WindowControls.Refresh()
            panel.left, panel.top = 30, 900 -- Blizzard reflowed the book during lockdown.
            Check(panel.geometryWrites == writes and panel.moving
                and combatJobs["windowControls:move:PlayerSpellsFrame"],
                "ending spellbook movement during combat wrote protected geometry instead of deferring")
            combat = false
            local pending = combatJobs["windowControls:move:PlayerSpellsFrame"]
            combatJobs["windowControls:move:PlayerSpellsFrame"] = nil
            pending()
            Check(not panel.moving and not panel.movable
                and NS.DB.windowControls.positions[name].x == stoppedX, "native combat reflow overwrote the interrupted drag")
            -- Another drag can start before the combat gate has drained its previous stop.
            local strip, key = controls.titleDrag, "windowControls:move:PlayerSpellsFrame"
            for _, movable in ipairs({ false, true }) do
                panel:SetMovable(movable)
                strip.scripts.OnDragStart(strip)
                panel.left = 415
                combatEdge = true
                strip.scripts.OnDragStop(strip)
                local late = assert(combatJobs[key])
                combatEdge = false
                strip.scripts.OnDragStart(strip)
                Check(panel.moving and not controls.stopPending and NS.DB.windowControls.positions[name].x == stoppedX,
                    "starting a second drag did not settle the interrupted position")
                local writes = panel.geometryWrites
                strip.scripts.OnDragStart(strip)
                Check(panel.geometryWrites == writes, "a duplicate drag start overwrote native movability")
                panel.left = 660
                combatJobs[key] = nil
                late()
                Check(controls.moving and panel.moving, "a delayed stop ended a newer drag")
                strip.scripts.OnDragStop(strip)
                Check(not controls.moving and panel.movable == movable
                    and NS.DB.windowControls.positions[name].x == math.floor(660 * panel:GetEffectiveScale() + 0.5),
                    "a new drag reused the interrupted position or movability")
            end
            Check(page.AssistedCombatRotationSpellFrame.Button.geometryWrites == nil,
                "spellbook controls mutated the native secure button")
        end
        NS.WindowControls.DisableOwner("foreverBooks")
        Check(panel.scale == 1 and not controls.grip.shown, name .. " owner release kept its controls")
        Check(NS.WindowControls.Attach(panel, "foreverBooks") and panel.scale == savedScale,
            name .. " reattachment lost its saved scale")
        panel.protected, panel.explicitProtected = true, true
        Check(not NS.WindowControls.Attach(panel, "foreverBooks") and not controls.grip.shown,
            name .. " retained controls after becoming protected")
        local protectedWrites = panel.geometryWrites
        UpdateUIPanelPositions()
        Check(panel.geometryWrites == protectedWrites, name .. " position replay moved an explicitly protected panel")
        panel.protected, panel.explicitProtected = false, false
        NS.DB.windowControls.scales[name] = nil
        NS.DB.windowControls.positions[name] = nil
    end
    NS.WindowControls.DisableOwner("foreverBooks")
    end
    _G.PlayerSpellsFrame = previousSpellbook
    NS.Client.isForever = false
end

-- Forever's dedicated skin reaches WindowControls through GenericWindows,
-- but its outer LFG container has no catalog entry. The three PortraitFrame
-- panes remain anchored to it and must never gain separate geometry controls.
do
    local previousForever = NS.Client.isForever
    NS.Client.isForever = false
    LFG_TITLE = "Native localized group finder"
    local owner = "blizzardWindows:forever-group-finder"
    local lfg = Frame("LFGParentFrame", UIParent)
    LFGParentFrame = lfg
    lfg.width, lfg.height, lfg.movable = 458, 535, false
    UIPanelWindows.LFGParentFrame = { area = "left", pushable = 7, whileDead = 1 }
    LFGParentFrameCloseButton = Frame("LFGParentFrameCloseButton", lfg, "Button")
    LFGParentFrameCloseButton.anchorName = "TOPRIGHT"
    LFGParentFrameCloseButton.scripts.OnClick = function() HideUIPanel(lfg) end
    -- LFDMicroButtonMixin:OnClick runs ToggleGroupFinderFrame; Forever's
    -- GetToggledFrame names the vanilla-style LFGParentFrame.
    LFDMicroButton = Frame("LFDMicroButton", UIParent, "Button")
    function LFDMicroButton:IsEnabled() return true end
    function LFDMicroButton:GetToggledFrame() return lfg end
    LFDMicroButton.scripts.OnClick = function()
        if lfg:IsShown() then HideUIPanel(lfg) else ShowUIPanel(lfg) end
    end
    Check(not NS.WindowControls.Attach(lfg, owner), "Forever LFG geometry was enabled on Retail")
    NS.Client.isForever = true
    lfg.protected = true
    Check(NS.WindowControls.Attach(lfg, owner), "the implicitly protected Forever LFG root was excluded")
    lfg.protected = false
    local lfgState = NS.WindowControls.states[lfg]
    Check(lfgState.titleDrag and lfgState.grip and lfgState.minimize and lfgState.restore,
        "Forever group finder lacks move, scale or minimize/restore controls")
    Check(lfgState.minimize.point[2] == LFGParentFrameCloseButton,
        "Forever minimize did not use the native global close button")
    for _, name in ipairs({ "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }) do
        Check(not NS.WindowControls.Attach(Frame(name, lfg), owner), "LFG child pane gained independent controls")
    end
    lfgState.titleDrag.scripts.OnDragStart(lfgState.titleDrag)
    Check(lfg.moving and lfg.movable, "Forever title drag did not temporarily make the container movable")
    lfg.left, lfg.top = 350, 820
    lfgState.titleDrag.scripts.OnDragStop(lfgState.titleDrag)
    Check(not lfg.moving and not lfg.movable and NS.DB.windowControls.positions.LFGParentFrame.x == 350,
        "Forever drag lost position or did not restore native movability")
    UpdateUIPanelPositions(lfg)
    Check(lfg.point[4] == 350, "native panel layout displaced the moved LFG container")
    cursorX, cursorY = 500, 500
    lfgState.grip.scripts.OnMouseDown(lfgState.grip, "LeftButton")
    cursorX, cursorY = 650, 400
    lfgState.grip.scripts.OnUpdate(lfgState.grip)
    lfgState.grip.scripts.OnMouseUp(lfgState.grip)
    local scale = lfg.scale
    Check(scale > 1 and NS.DB.windowControls.scales.LFGParentFrame == scale
        and lfg.width == 458 and lfg.height == 535 and not lfgState.grip.scripts.OnUpdate,
        "Forever grip did not persist scale while retaining the native pane layout")
    SecureClickThrough(lfgState.minimize)
    Check(not lfg.shown and lfgState.restore.shown, "Forever LFG window did not minimize")
    Check(lfgState.restoreLabel.text == LFG_TITLE .. "  +", "Forever restore bar exposed the internal parent name")
    SecureClickThrough(lfgState.restore)
    Check(lfg.shown and not lfgState.restore.shown and lfg.scale == scale,
        "Forever LFG window did not restore with its saved scale")
    -- The other finder cannot reopen this root. Use its geometry instead.
    local otherFinder = Frame("PVEFrame", UIParent)
    function LFDMicroButton:GetToggledFrame() return otherFinder end
    NS.WindowControls.Refresh()
    Check(lfgState.minimize.shown, "LFG lost minimize without a matching native opener")
    lfgState.minimize.scripts.OnClick(lfgState.minimize)
    Check(lfg.shown and lfgState.restore.shown and lfg.point[3] == "BOTTOMLEFT",
        "LFG ran the wrong toggle or failed to park")
    lfgState.restore.scripts.OnClick(lfgState.restore, "LeftButton")
    Check(lfg.shown and not lfgState.restore.shown and lfg.point[4] == 350 / scale,
        "LFG parking lost the saved position")
    function LFDMicroButton:GetToggledFrame() return lfg end
    NS.WindowControls.Refresh()
    Check(lfgState.minimize.shown, "LFG minimize did not come back with its own opener")
    combat = true
    lfgState.titleDrag.scripts.OnDragStart(lfgState.titleDrag)
    lfgState.grip.scripts.OnMouseDown(lfgState.grip, "LeftButton")
    Check(not lfg.moving and lfgState.grip.scripts.OnUpdate and lfg.scale == scale,
        "Forever combat title lock or scale grip changed unexpectedly")
    lfgState.grip.scripts.OnMouseUp(lfgState.grip)
    lfgState.titleDrag.scripts.OnDragStop(lfgState.titleDrag)
    combat = false
    SecureClickThrough(lfgState.minimize)
    Check(not lfg.shown and lfgState.minimized, "Forever LFG window did not minimize before combat")
    combat = true
    lfg:Show() -- Native secure code can reopen a panel during combat.
    Check(not lfgState.minimized and not lfgState.restore.shown,
        "native combat reopen left both the LFG window and its restore tab visible")
    combat = false
    NS.WindowControls.DisableOwner(owner)
    lfg:Hide()
    lfg:Show()
    Check(not lfgState.titleDrag.shown and not lfgState.grip.shown and not lfgState.minimize.shown
        and lfg.scale == 1, "disabled Forever owner left controls or custom scale active")
    Check(NS.WindowControls.Attach(lfg, owner) and lfg.scale == scale
        and NS.WindowControls.states[lfg] == lfgState, "Forever re-enable lost stored scale or duplicated controls")
    lfg.protected, lfg.explicitProtected = true, true
    NS.WindowControls.Refresh()
    Check(not lfgState.titleDrag.shown and not lfgState.grip.shown,
        "explicitly protected LFG container kept geometry controls")
    lfg.protected, lfg.explicitProtected = false, false
    NS.WindowControls.DisableOwner(owner)
    NS.Client.isForever = previousForever
end

-- WorldMap's root can use LOW while BorderFrame and QuestLog stay HIGH
-- (Blizzard_WorldMap.xml / AttachQuestLog). Own controls must follow the
-- visible border, and the grip must leave the native scrollbar arrow clear.
do
    local previousForever, previousMap = NS.Client.isForever, WorldMapFrame
    UIPanelWindows.WorldMapFrame = { area = "left", pushable = 0 }
    for _, flavor in ipairs({ "Retail", "Forever" }) do
        local forever = flavor == "Forever"
        NS.Client.isForever = forever
        local map = Frame("WorldMapFrame", UIParent)
        WorldMapFrame = map
        function map:GetPoint()
            if self.point then return unpack(self.point) end
            return "CENTER", UIParent, "CENTER", 0, 0
        end
        map.width, map.height = 1035, 534
        map:SetFrameStrata("LOW")
        map.BorderFrame = Frame(nil, map)
        map.BorderFrame:SetFrameStrata("HIGH")
        map.BorderFrame:SetFrameLevel(80)
        map.BorderFrame.NineSlice = Frame(nil, map.BorderFrame)
        map.BorderFrame.NineSlice:SetFrameLevel(180)
        map.QuestLog = Frame("QuestMapFrame", map)
        map.QuestLog:SetFrameStrata("HIGH")
        map.QuestLog:SetFrameLevel(100)
        local owner = "worldMap:" .. flavor
        NS.DB.windowControls.scales.WorldMapFrame = 1.2
        NS.DB.windowControls.positions.WorldMapFrame = { x = 160, y = -90 }
        map:Hide()
        Check(NS.WindowControls.Attach(map, owner), flavor .. " map did not attach")
        if forever then Check(map.geometryWrites == nil, "hidden Forever map received saved layout on attach") end
        map:Show()
        if forever then Check(map.geometryWrites == nil, "Forever map wrote geometry during native open") end
        NextFrame()
        Check(map.scale == 1.2 and map.point[4] == 160 / 1.2,
            flavor .. " map did not restore its saved layout after open")
        NS.DB.windowControls.scales.WorldMapFrame = nil
        NS.DB.windowControls.positions.WorldMapFrame = nil
        NS.WindowControls.Refresh()
        NextFrame()
        local controls = NS.WindowControls.states[map]
        for _, control in ipairs({ controls.grip, controls.titleDrag }) do
            Check(control:GetFrameStrata() == "HIGH"
                and control:GetFrameLevel() > map.BorderFrame.NineSlice:GetFrameLevel(),
                flavor .. " map control is behind native map/quest chrome")
        end
        Check(controls.grip.point[1] == "BOTTOMLEFT" and controls.grip.point[2] == map
            and controls.grip.point[3] == "BOTTOMRIGHT" and controls.grip.point[4] > 0
            and controls.grip.point[5] >= 0, flavor .. " map grip overlaps the native quest scrollbar or falls below the screen")
        -- Native UpdateMaximizedSize can put the root bottom at screen y=0.
        -- Resolve the vertical anchor to prove the complete grip remains visible.
        local gripBottom = controls.grip.point[5]
        if controls.grip.point[1] == "TOPLEFT" then gripBottom = gripBottom - controls.grip.height end
        Check(gripBottom >= 0 and gripBottom + controls.grip.height <= UIParent.height,
            flavor .. " maximized map grip is outside the screen")
        Check(controls.grip.clamped == true,
            flavor .. " map grip can disappear after moving the root to the right screen edge")
        Check(controls.grip.surfaceSpec and controls.grip.surfaceSpec.role == "button"
            and controls.grip.surfaceSpec.radius == 4 and not controls.grip.normalTexture,
            flavor .. " map grip kept the old unframed artwork")
        Check(controls.grip.lines and #controls.grip.lines == 2
            and controls.grip.lines[1].thickness == 1 and controls.grip.lines[2].color[4] == 0.8,
            flavor .. " map grip lacks the crisp themed corner icon")
        NS.WindowControlChrome.StyleGrip(controls.grip)
        Check(#controls.grip.lines == 2, flavor .. " map grip style duplicated its icon")
        NS.DB.windowControls.positions.WorldMapFrame = { x = UIParent.width, y = -100 }
        NS.WindowControls.Refresh()
        NextFrame()
        Check(map.point[4] + map.width + 21 <= UIParent.width,
            flavor .. " saved map position clamps its grip over the native scrollbar")
        NS.DB.windowControls.positions.WorldMapFrame = nil
        NS.WindowControls.Refresh()
        NextFrame()
        cursorX, cursorY = 500, 500
        controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
        cursorX, cursorY = 700, 400
        controls.grip.scripts.OnUpdate(controls.grip)
        controls.grip.scripts.OnMouseUp(controls.grip)
        local scale = map.scale
        Check(scale > 1 and NS.DB.windowControls.scales.WorldMapFrame == scale
            and map.BorderFrame.scale == 1 and map.QuestLog.scale == 1
            and map.width == 1035 and map.height == 534 and not controls.grip.scripts.OnUpdate,
            flavor .. " map grip did not scale the root and retain native geometry")
        map:SetScale(1) -- Native panel fit before a reopen.
        map:Hide()
        map:Show()
        if forever then Check(map.scale == 1, "Forever native show applied custom scale before returning") end
        NextFrame()
        Check(map.scale == scale and controls.grip:GetFrameStrata() == "HIGH",
            flavor .. " map reopen lost scale or control strata")
        if forever then
            NS.DB.windowControls.positions.WorldMapFrame = { x = 160, y = -90 }
            local writes = map.geometryWrites
            UpdateUIPanelPositions(map)
            UpdateUIPanelPositions(map)
            Check(map.geometryWrites == writes + 2 and map.point[4] == 30 / scale,
                "Forever panel reflow wrote over Blizzard's anchors in its own stack")
            NextFrame()
            Check(map.geometryWrites == writes + 4 and map.point[4] == 160 / scale,
                "Forever map replays only the latest native layout once per frame")
            UpdateUIPanelPositions(map)
            combatEdge = true
            writes = map.geometryWrites
            NextFrame()
            Check(map.geometryWrites == writes + 2 and map.point[4] == 160 / scale and combatJobs[controls.replayKey],
                "crossing the combat edge lost safe root placement or the deferred full map layout")
            combatEdge = false
            local replay = combatJobs[controls.replayKey]
            combatJobs[controls.replayKey] = nil
            replay()
            Check(map.geometryWrites == writes + 2 and map.point[4] == 160 / scale,
                "Forever map did not replay layout after combat")
            UpdateUIPanelPositions(map)
            map:Hide()
            writes = map.geometryWrites
            NextFrame()
            Check(map.geometryWrites == writes, "closed Forever map received a queued layout")
            map:Show()
            NextFrame()
            NS.DB.windowControls.positions.WorldMapFrame = nil
            NS.WindowControls.Refresh()
            NextFrame()
        end
        map.BorderFrame.NineSlice:SetFrameLevel(250)
        NS.WindowControls.Refresh()
        NextFrame()
        Check(controls.grip:GetFrameLevel() > 250 and controls.titleDrag:GetFrameLevel() > 250,
            flavor .. " map controls did not follow refreshed border levels")
        local previousColor = NS.Theme.GetColor
        NS.Theme.GetColor = function() return 0.9, 0.8, 0.7, 0.5 end
        NS.WindowControls:OnThemeChanged("color", "text")
        NextFrame()
        Check(controls.grip.lines[1].color[1] == 0.9 and controls.grip.lines[2].color[4] == 0.4,
            flavor .. " map grip icon retained its old palette")
        NS.Theme.GetColor = previousColor
        map:Hide()
        NS.WindowControls:OnThemeChanged("color", "text")
        NextFrame()
        map:Show()
        NextFrame()
        Check(controls.grip.lines[1].color[1] ~= 0.9 and controls.grip.lines[2].color[4] == 0.8,
            flavor .. " map opened after a colour change with its old grip icon")
        combatEdge = true
        controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
        Check(controls.grip.scripts.OnUpdate and map.scale == scale,
            flavor .. " safe map grip failed at the combat edge")
        controls.grip.scripts.OnMouseUp(controls.grip)
        combatEdge = false
        NS.WindowControls.DisableOwner(owner)
        Check(not controls.grip.shown and not controls.titleDrag.shown and map.scale == 1,
            flavor .. " map owner release left controls or custom scale")
        NS.DB.windowControls.scales.WorldMapFrame = nil
    end
    NS.Client.isForever, WorldMapFrame = previousForever, previousMap
    UIPanelWindows.WorldMapFrame = nil
end

do
    local previousForever, previousMap = NS.Client.isForever, WorldMapFrame
    local previousLeft, previousCenter, previousRight = panelSlots.left, panelSlots.center, panelSlots.right
    local panel = Frame("CharacterFrame", UIParent)
    local map = Frame("WorldMapFrame", UIParent)
    local other = Frame("OtherPanel", UIParent)
    map.GetPoint = function() return "TOPLEFT", UIParent, "TOPLEFT", 600, -90 end
    other.GetPoint = function() return "TOPLEFT", UIParent, "TOPLEFT", 800, -90 end
    panelSlots.left, panelSlots.center, panelSlots.right = panel, map, other
    WorldMapFrame, NS.Client.isForever = map, true
    NS.WindowControlPolicy.ShiftFollowers(panel, 20)
    Check(map.geometryWrites == nil and other.point[4] == 820, "Forever panel resize moved the map alongside other followers")
    NS.Client.isForever = false
    NS.WindowControlPolicy.ShiftFollowers(panel, 20)
    Check(map.point[4] == 620, "Retail lost native map follower placement")
    NS.Client.isForever, WorldMapFrame = previousForever, previousMap
    panelSlots.left, panelSlots.center, panelSlots.right = previousLeft, previousCenter, previousRight
end

-- The map gets the Windows caption too: cells on its border (above the map
-- root's strata), a drawn cell over Blizzard's size toggle, our minimize.
do
    UIPanelWindows.WorldMapFrame = { area = "left", pushable = 0 }
    local map = Frame("WorldMapFrame", UIParent)
    map.width, map.height = 1035, 534
    map:SetFrameStrata("LOW")
    local border = Frame(nil, map)
    map.BorderFrame = border
    border:SetFrameStrata("HIGH")
    local close = Frame(nil, border, "Button")
    border.CloseButton = close
    close.left, close.top, close.width, close.height = 1111, 800, 24, 24
    function close:GetEffectiveScale() return map:GetEffectiveScale() end
    local toggle = Frame(nil, border)
    toggle.MaximizeButton, toggle.MinimizeButton = Frame(nil, toggle, "Button"), Frame(nil, toggle, "Button")
    toggle.MinimizeButton.shown = false
    border.MaximizeMinimizeFrame = toggle
    -- The map's opener (MinimapZoneTextButtonMixin:OnClick runs ToggleWorldMap):
    -- without one the map offers no minimize.
    local previousCluster = MinimapCluster
    MinimapCluster = Frame("MinimapCluster", UIParent)
    MinimapCluster.ZoneTextButton = Frame(nil, MinimapCluster, "Button")
    function MinimapCluster.ZoneTextButton:IsEnabled() return true end
    -- Blizzard's art regions and the corner socket that frames its buttons.
    local function Art()
        local region = { alpha = 1 }
        function region:GetAlpha() return self.alpha end
        function region:SetAlpha(value) self.alpha = value end
        return region
    end
    local art, corner, privateArt = Art(), Art(), Art()
    local privateAlpha = {}
    secretValues[privateAlpha] = true
    privateArt.alpha = privateAlpha
    function close:GetRegions() return art, privateArt end
    map.NineSlice = { TopRightCorner = corner }
    function map:GetRight() return self.left + self.width end
    local yielded, actions = {}, NS.WindowActionSkin
    NS.WindowActionSkin = { Yield = function(button, yield) yielded[button] = yield end }
    Check(NS.WindowControls.Attach(map, "map-caption"), "the map caption did not attach")
    Check(yielded[close] and yielded[toggle.MaximizeButton] and yielded[toggle.MinimizeButton],
        "Blizzard's caption buttons kept the old action skin under the cells")
    Check(art.alpha == 0 and corner.alpha == 0 and NS.WindowControlChrome.IsFaded(close),
        "Blizzard's caption art or its corner socket shows under the cells")
    Check(rawequal(privateArt.alpha, privateAlpha) and not NS.WindowControlChrome.IsFaded(privateArt),
        "the caption overwrote an unreadable initial alpha")
    local getPrivateAlpha = privateArt.GetAlpha
    function privateArt:GetAlpha() return privateAlpha end
    privateArt:SetAlpha(.875)
    Check(privateArt.alpha == .875 and not NS.WindowControlChrome.IsFaded(privateArt),
        "a public setter argument made the caption take over a still-private alpha aspect")
    privateArt.GetAlpha = getPrivateAlpha
    privateArt:SetAlpha(.75)
    Check(privateArt.alpha == 0 and NS.WindowControlChrome.IsFaded(privateArt),
        "the caption did not fade the region once its owner supplied a public alpha")
    privateArt:SetAlpha(privateAlpha)
    Check(rawequal(privateArt.alpha, privateAlpha) and not NS.WindowControlChrome.IsFaded(privateArt),
        "a secret SetAlpha argument was overwritten by the caption")
    -- Guild, the AddOn list and Settings show Blizzard's buttons again while
    -- they open, past any alpha write: the next frame of the opening fades
    -- them again and marks the window (its opening is watched from then on);
    -- nothing of it reaches the player's chat.
    Check(watcher.shown, "the opening window is not looked at")
    close.alpha, art.alpha = 1, 1
    Watch(0.02)
    Check(close.alpha == 0 and art.alpha == 0, "Blizzard's X stayed visible after the window opened")
    local mapState = NS.WindowControls.states[map]
    local function Chatted()
        for _, message in ipairs(printed) do
            if message:find("caption check", 1, true) then return true end
        end
        return false
    end
    Check(mapState.reported == true and not Chatted(), "the opening did not mark Blizzard's X, or told the chat")
    -- Under the pointer it fades at once.
    close.alpha = 1
    for _, enter in ipairs(close.hooks.OnEnter) do enter(close) end
    Check(close.alpha == 0 and not Chatted(), "Blizzard's X stayed visible under the pointer")
    -- Back without its fade (the caption let it go) under a shown cell: faded too.
    corner.alpha = privateAlpha -- native changes can bypass the hooked setter
    NS.WindowControlChrome.HideCaption(mapState)
    Check(rawequal(privateArt.alpha, privateAlpha), "release restored a stale public alpha over a private one")
    Check(rawequal(corner.alpha, privateAlpha) and not NS.WindowControlChrome.IsFaded(corner),
        "release replaced a native alpha that became secret outside its setter")
    corner:SetAlpha(1)
    privateArt:SetAlpha(.625)
    mapState.closeCell:Show()
    Check(close.alpha == 1, "the caption did not let Blizzard's X go")
    Watch(0.02)
    Check(close.alpha == 0 and NS.WindowControlChrome.IsFaded(close), "Blizzard's X came back without its fade")
    -- Three seconds on, the opening is over: nothing looks any more.
    Watch(3)
    Check(not watcher.shown, "the look outlived the opening")
    art:SetAlpha(1)
    Check(art.alpha == 0, "an art region of Blizzard's X came back under the cells")
    local state = NS.WindowControls.states[map]
    -- The caption is laid out again once the window settled (next frame).
    close.top = 790
    NextFrame()
    Check(state.closeCell.point[5] == -10, "the caption did not follow the window's settled layout")
    close.top = 800
    NextFrame()
    Check(state.closeCell and state.closeCell.shown and state.closeCell.parent == border
        and state.toggleCell and state.toggleCell.shown and state.minimize and state.minimize.shown
        and state.minimize.parent == border and state.maximize and not state.maximize.shown,
        "the map lacks the Windows caption on its border")
    Check(toggle.alpha == 0 and close.alpha == 0, "the map shows Blizzard's caption art under the cells")
    -- Child OnShows can arrive before the panel's own OnShow. Its layout
    -- will include both size buttons and must still follow last-frame changes.
    do
        local chrome, original, saved = NS.WindowControlChrome, NS.WindowControlChrome.ShowCaption, NS.Client.isForever
        for _, forever in ipairs({ false, true }) do
            NS.Client.isForever = forever
            local buttons = Frame(nil, border)
            buttons.MaximizeButton, buttons.MinimizeButton = Frame(nil, buttons, "Button"), Frame(nil, buttons, "Button")
            buttons.MinimizeButton.shown = false
            chrome.FollowSizeToggle(state, buttons)
            local passes = 0
            chrome.ShowCaption = function(s, ...)
                if s == state then passes = passes + 1 end
                return original(s, ...)
            end
            map:Hide()
            map.shown = true
            buttons:Show()
            buttons.MaximizeButton:Show()
            map:Show()
            NextFrame()
            close.top = 793
            NextFrame()
            print(("Map reopen (%s): %d caption layouts"):format(forever and "Forever" or "Retail", passes))
            Check(passes == 2, "map size buttons duplicated the root's opening caption layout")
            if forever then Check(state.closeCell.point[5] == -7, "map lost the late caption repair") end
            close.top = 800
            chrome.ShowCaption = original
        end
        state.sizeToggle = toggle
        NS.Client.isForever = saved
        original(state, state.captionLevel)
    end
    -- A later alpha write (another skin pass) must not bring the old X back.
    close:SetAlpha(1)
    Check(close.alpha == 0, "Blizzard's X came back under the drawn cells")
    -- In combat the size toggle can read as protected: it stays faded under its cell.
    _G.combatEdge, toggle.protected = true, true
    NS.WindowControlChrome.ShowCaption(state, state.captionLevel)
    Check(state.toggleCell.shown and toggle.alpha == 0, "combat dropped the size toggle's cell")
    _G.combatEdge, toggle.protected, combatJobs["windowControls:captions"] = false, nil, nil
    NS.WindowControlChrome.ShowCaption(state, state.captionLevel)
    -- A layout read as secret in combat keeps the cells: the toggle's cell
    -- comes and goes with Blizzard's toggle, which stays faded.
    local secretWidth, mapWidth = {}, map.GetWidth
    secretValues[secretWidth] = true
    function map:GetWidth() return secretWidth end
    _G.combatEdge = true
    toggle:Hide()
    Check(not state.toggleCell.shown and state.closeCell.shown, "combat kept the cell of a hidden size toggle")
    toggle:Show()
    Check(state.toggleCell.shown and toggle.alpha == 0, "combat lost the cell of the returning size toggle")

    -- Forever also switches these buttons from inside native map opening.
    -- The deferred paint must still work while forced restrictions are active.
    local previousForever, previousTimer = NS.Client.isForever, C_Timer
    NS.Client.isForever = true
    local timers = 0
    C_Timer = { After = function(_, job) timers = timers + 1 QueueJob(job) end }
    dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
    local nativeToggle = Frame(nil, border)
    nativeToggle.MaximizeButton = Frame(nil, nativeToggle, "Button")
    nativeToggle.MinimizeButton = Frame(nil, nativeToggle, "Button")
    NS.WindowControlChrome.FollowSizeToggle(state, nativeToggle)
    nativeToggle:Hide()
    nativeToggle:Show()
    nativeToggle.MaximizeButton:Show()
    nativeToggle:Hide()
    Check(state.toggleCell.shown, "Forever repainted the caption inside a native size-toggle script")
    Check(timers == 1, "Forever did not coalesce repeated size-toggle scripts")
    NextFrame()
    Check(not state.toggleCell.shown and state.closeCell.shown, "Forever missed the settled combat visibility")
    nativeToggle:Show()
    NextFrame()
    Check(state.toggleCell.shown and nativeToggle.alpha == 0, "Forever lost the returning size toggle after settling")
    nativeToggle:Hide()
    map:Hide()
    NextFrame()
    Check(state.toggleCell.shown, "Forever repainted a caption on a closed map")
    map:Show()
    NS.Client.isForever, C_Timer = previousForever, previousTimer

    _G.combatEdge, map.GetWidth = false, mapWidth
    combatJobs[state.replayKey], combatJobs["windowControls:captions"] = nil, nil
    NS.WindowControlChrome.ShowCaption(state, state.captionLevel)
    NS.WindowControls.DisableOwner("map-caption")
    Check(privateArt.alpha == .625, "release lost a public fractional alpha after reacquiring the region")
    privateArt:SetAlpha(.375)
    Check(privateArt.alpha == .375 and not NS.WindowControlChrome.IsFaded(privateArt),
        "a later native public write was lost after releasing the previously private region")
    Check(close.alpha == 1 and toggle.alpha == 1 and not state.closeCell.shown, "releasing the map left its caption")
    close:SetAlpha(.5)
    Check(close.alpha == .5 and yielded[close] == false and yielded[toggle.MinimizeButton] == false,
        "a released X stayed under the caption's alpha guard or without its skin")
    Check(art.alpha == 1 and corner.alpha == 1 and not NS.WindowControlChrome.IsFaded(close),
        "releasing the map left Blizzard's caption art or its socket faded")
    NS.WindowActionSkin = actions
    UIPanelWindows.WorldMapFrame, MinimapCluster = nil, previousCluster
end

-- The current crafting session stays open with or without native panel registration.
do
    local opened = {}
    C_TradeSkillUI = {
        GetBaseProfessionInfo = function() return { professionID = 164 } end,
        OpenTradeSkill = function(skillLine) opened[#opened + 1] = skillLine return true end,
    }
    local professions = Frame("ProfessionsFrame", UIParent)
    _G.ProfessionsFrame = professions
    local close = Frame(nil, professions, "Button")
    professions.CloseButton, professions.CraftingPage = close, Frame(nil, professions)
    close.left, close.top, close.width, close.height = 676, 800, 24, 24
    professions.CraftingPage.selectedRecipeID = 301
    professions:HookScript("OnHide", function() professions.CraftingPage.selectedRecipeID = nil end)
    local state = NS.WindowControls.Attach(professions, "professions") and NS.WindowControls.states[professions]
    Check(state and state.minimize and state.minimize.shown, "the profession window has no minimize")
    state.minimize.scripts.OnClick(state.minimize)
    Check(professions.shown and state.park and state.restore.shown, "detached professions did not minimize")
    state.restore.scripts.OnClick(state.restore, "LeftButton")
    Check(not state.park and not state.restore.shown, "detached professions retained a restore tab")
    UIPanelWindows.ProfessionsFrame = { area = "left", pushable = 1 }
    close.scripts.OnClick = function() HideUIPanel(professions) end
    NS.WindowControls.Refresh()
    state.minimize.scripts.OnClick(state.minimize)
    Check(professions.shown and state.park and state.restore.shown, "managed professions did not minimize")
    state.restore.scripts.OnClick(state.restore, "LeftButton")
    Check(not state.park and not state.restore.shown and #opened == 0
        and professions.CraftingPage.selectedRecipeID == 301, "restore lost the open crafting session")
    UIPanelWindows.ProfessionsFrame, _G.ProfessionsFrame = nil, nil
    if watcher.shown then Watch(3) end -- the opening look of those layouts ends
    professions:Hide()
    NS.WindowControls.DisableOwner("professions")
    C_TradeSkillUI = nil
end

-- The caption is drawn once, when the window is attached, closed windows
-- too: a window first opened in combat has it already.
do
    local list = Frame("AddonList", UIParent)
    local close = Frame(nil, list, "Button")
    list.CloseButton, list.shown = close, false
    close.left, close.top, close.width, close.height = 676, 800, 24, 24
    local state = NS.WindowControls.Attach(list, "drawn-once") and NS.WindowControls.states[list]
    Check(state and state.closeCell and state.closeCell.shown and close.alpha == 0,
        "a closed window got no caption before it opened")
    NS.WindowControls.DisableOwner("drawn-once")
end

-- A window whose geometry waits for combat (protected there) still draws
-- its caption as it opens.
do
    local list = Frame("AddonList", UIParent)
    local close = Frame(nil, list, "Button")
    list.CloseButton, list.shown, close.shown = close, false, false
    close.left, close.top, close.width, close.height = 676, 800, 24, 24
    local state = NS.WindowControls.Attach(list, "combat-open") and NS.WindowControls.states[list]
    Check(state and not state.closeCell, "a window without its X got a caption")
    close.shown, list.protected, _G.combatEdge = true, true, true
    list:Show()
    Check(state.closeCell and state.closeCell.shown and close.alpha == 0,
        "a window opened in combat showed Blizzard's buttons instead of its caption")
    combatJobs[state.replayKey], combatJobs["windowControls:captions"] = nil, nil
    list.protected, _G.combatEdge = nil, false
    NS.WindowControls.DisableOwner("combat-open")
end

-- With the controls off, or its last skin gone, a window opened in combat
-- keeps Blizzard's buttons: a protected one, and the map on Forever.
for _, name in ipairs({ "AddonList", "WorldMapFrame" }) do
    local previousForever, previousWindow = NS.Client.isForever, _G[name]
    NS.Client.isForever = name == "WorldMapFrame"
    local window = Frame(name, UIParent)
    _G[name] = window
    local parent, toggle = window
    local oldPanel, oldCluster = UIPanelWindows.WorldMapFrame, MinimapCluster
    if NS.Client.isForever then
        UIPanelWindows.WorldMapFrame = { area = "left" }
        MinimapCluster = Frame("MinimapCluster", UIParent)
        MinimapCluster.ZoneTextButton = Frame(nil, MinimapCluster, "Button")
        function MinimapCluster.ZoneTextButton:IsEnabled() return true end
        window.width, window.height = 1035, 534
        window.scripts.OnShow, window.scripts.OnHide = function() end, function() end
        parent = Frame(nil, window)
        window.BorderFrame = parent
        toggle = Frame(nil, parent)
        toggle.MaximizeButton, toggle.MinimizeButton = Frame(nil, toggle, "Button"), Frame(nil, toggle, "Button")
        toggle.MinimizeButton.shown = false
        parent.MaximizeMinimizeFrame = toggle
    end
    local close = Frame(nil, parent, "Button")
    parent.CloseButton = close
    close.left, close.top, close.width, close.height = 676, 800, 24, 24
    local state = NS.WindowControls.Attach(window, "combat-off") and NS.WindowControls.states[window]
    NextFrame()
    Check(state and state.closeCell and state.closeCell.shown and close.alpha == 0, name .. " got no caption with the controls on")
    if toggle then Check(state.toggleCell and state.toggleCell.shown and toggle.alpha == 0, "missing map toggle") end
    for _, way in ipairs({ "setting", "owner" }) do
        if way == "setting" then NS.WindowControls.SetEnabled(false)
        else NS.WindowControls.SetEnabled(true); NS.WindowControls.DisableOwner("combat-off") end
        NextFrame()
        window:Hide()
        window.protected, _G.combatEdge = name == "AddonList", true
        window:Show()
        NextFrame()
        Check(not state.closeCell.shown and close.alpha == 1, name .. " drew a switched off caption in combat (" .. way .. ")")
        if toggle then Check(not state.toggleCell.shown and toggle.alpha == 1, "disabled map toggle covered native art") end
        window.protected, _G.combatEdge = nil, false
        local replay = combatJobs[state.replayKey]
        combatJobs[state.replayKey] = nil
        if replay then replay() end
        Check(not state.closeCell.shown and close.alpha == 1, name .. " drew a switched off caption after combat (" .. way .. ")")
    end
    window:Hide()
    if watcher.shown then Watch(3) end
    UIPanelWindows.WorldMapFrame, MinimapCluster = oldPanel, oldCluster
    NS.Client.isForever, _G[name] = previousForever, previousWindow
end

-- A window opening in combat gets its caption, but no look on every frame.
-- Once shown, combat keeps the caption as it is.
do
    local list = Frame("AddonList", UIParent)
    local close = Frame(nil, list, "Button")
    list.CloseButton = close
    close.left, close.top, close.width, close.height = 676, 800, 24, 24
    _G.combatEdge = true
    local state = NS.WindowControls.Attach(list, "combat-caption") and NS.WindowControls.states[list]
    Check(state and state.closeCell, "an unprotected window opened in combat lost its caption")
    Check(not watcher.shown, "a window opened in combat started a look on every frame")
    -- The window's width reads as secret (a protected window's layout in
    -- combat) and Blizzard writes the alpha of its X, now protected: the cells
    -- stay, the X stays faded, and the window is laid out again after combat.
    local secretWidth, width = {}, list.GetWidth
    secretValues[secretWidth] = true
    function list:GetWidth() return secretWidth end
    close.protected = true
    NS.WindowControlChrome.ShowCaption(state, state.captionLevel)
    close:SetAlpha(1)
    Check(state.closeCell:IsShown() and close.alpha == 0, "combat took the caption apart")
    Check(combatJobs[state.replayKey] == state.replayShow, "the caption is not laid out again after combat")
    combatJobs[state.replayKey], list.GetWidth, close.protected = nil, width, nil
    _G.combatEdge = false
    NS.WindowControls.DisableOwner("combat-caption")
end

-- The trade window keeps its fixed layout: its caption is the drawn X alone,
-- with no maximize cell after the trade partner's name.
do
    local findByFrame = NS.BlizzardCatalog.FindByFrame
    NS.BlizzardCatalog.FindByFrame = function(name)
        if name == "TradeFrame" then return { category = "npc" } end
        return findByFrame(name)
    end
    UIPanelWindows.TradeFrame = { area = "left", pushable = 1 }
    local trade = Frame("TradeFrame", UIParent)
    local close = Frame(nil, trade, "Button")
    trade.CloseButton = close
    close.left, close.top, close.width, close.height = 676, 800, 24, 24
    local state = NS.WindowControls.Attach(trade, "trade-caption") and NS.WindowControls.states[trade]
    Check(state and state.closeCell and state.closeCell.shown and close.alpha == 0,
        "the trade window lost its drawn X")
    Check(not state.maximize and not state.minimize and not state.toggleCell,
        "the trade window got a maximize or minimize cell")
    trade:Hide()
    trade:Show()
    Check(state.closeCell.shown and close.alpha == 0 and not state.maximize,
        "the trade window's caption changed as it opened again")
    NS.WindowControls.DisableOwner("trade-caption")
    Check(not state.closeCell.shown and close.alpha == 1, "releasing the trade window left its caption")
    UIPanelWindows.TradeFrame, NS.BlizzardCatalog.FindByFrame = nil, findByFrame
end

-- Inspect skips the generic window adapter. Its dedicated, load-on-demand
-- adapter must still reach the real window controls after Blizzard loads it.
local inspectLoaded
NS.Client.IsAddOnLoaded = function() return false end
EventUtil = { ContinueOnAddOnLoaded = function(addon, callback)
    Check(addon == "Blizzard_InspectUI", "Inspect waited for the wrong addon")
    inspectLoaded = callback
end }
NS.Registry = NS.Registry or { AddListener = function() end }
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/AdapterKit.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/AdapterTextColors.lua"))("MSUF_Suite_Skin", NS)
NS.GenericWindows = { IsCategoryEnabled = function() return true end }
NS.SuiteOwnership.Owns = function() return false end
NS.SuiteOwnership.Owned = function() return false end
NS.Surface = {
    Attach = function() return true end,
    Ensure = function() return true end,
    SetVisible = function() end,
}
NS.Cosmetics = {
    Fade = function() return true end,
    FadeDecoration = function() return true end,
    FadeNineSlice = function() end,
    VisitNineSlice = function() end,
    RestoreOwner = function() end,
}
NS.CharacterDetails = { Apply = function() end, Disable = function() end }
local inspectMotion
NS.MenuMotion = {
    Track = function(root, owner, contentOnly, window)
        Check(root == InspectFrame and owner == "blizzardWindows" and not contentOnly and window == true,
            "Inspect did not register as a native window")
        inspectMotion = root
    end,
    Release = function(owner, root)
        Check(root == inspectMotion and owner == "blizzardWindows", "Inspect released the wrong animation")
        inspectMotion = nil
    end,
}
NS.CombatGate = { Cancel = function() end }
NS.ControlSkin = { MarkFixedButtonSpec = function(spec) return spec end }
PanelTemplates_GetSelectedTab = function() return 1 end
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/PaperDollChrome.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/InspectPanel.lua"))("MSUF_Suite_Skin", NS)
local inspectApplied, inspectReason = NS.InspectPanel.Apply("blizzardWindows")
Check(inspectApplied and inspectReason == "waiting" and inspectLoaded,
    "Inspect did not wait for the native panel")
InspectFrame = Frame("InspectFrame", UIParent)
InspectFrame.width, InspectFrame.height = 338, 424
UIPanelWindows.InspectFrame = { area = "left", pushable = 0 }
inspectLoaded()
local inspectState = NS.WindowControls.states[InspectFrame]
Check(inspectMotion == InspectFrame, "Inspect did not register animation after load-on-demand")
Check(inspectState and inspectState.grip and inspectState.titleDrag and inspectState.minimize.shown,
    "the dedicated Inspect adapter omitted scaling or minimize")
inspectState.minimize.scripts.OnClick(inspectState.minimize)
Check(InspectFrame.shown and inspectState.restore.shown, "Inspect minimize ended the native session")
inspectState.restore.scripts.OnClick(inspectState.restore, "LeftButton")
cursorX, cursorY = 500, 500
inspectState.grip.scripts.OnMouseDown(inspectState.grip, "LeftButton")
cursorX, cursorY = 650, 400
inspectState.grip.scripts.OnUpdate(inspectState.grip)
inspectState.grip.scripts.OnMouseUp(inspectState.grip)
local inspectScale = InspectFrame.scale
Check(inspectScale > 1 and NS.DB.windowControls.scales.InspectFrame == inspectScale
    and inspectState.grip.scripts.OnUpdate == nil,
    "Inspect could not enlarge and save its scale without a permanent update")
InspectFrame:Hide()
InspectFrame:Show()
NS.InspectPanel.Apply("blizzardWindows")
Check(InspectFrame.scale == inspectScale and NS.WindowControls.states[InspectFrame] == inspectState,
    "reopening Inspect lost its scale or duplicated its controls")
NS.InspectPanel.Disable("blizzardWindows")
Check(inspectMotion == nil, "disabling the Inspect skin left its animation active")
NS.WindowControls.DisableOwner("blizzardWindows")
Check(not inspectState.grip.shown and not inspectState.titleDrag.shown,
    "disabling the Blizzard window owner left Inspect controls active")

-- Surface keeps a reference to each spec: the contract that callers own it
-- and share or rewrite it only as documented is written next to Attach.
local surfaceFile = assert(io.open(root .. "/MSUF_Suite_Skin/Rendering/Surface.lua", "rb"))
local surfaceSource = surfaceFile:read("*a")
surfaceFile:close()
Check(surfaceSource:find("A spec is caller-owned and read-only here", 1, true)
    and surfaceSource:find("Surface never writes to a spec", 1, true),
    "Surface.Attach does not document who owns a surface spec")
-- Forever 1.60.1.70291 loads PetStableFrame and LegacySystemFrame. Use the
-- real catalog: the normal geometry fixture's small stub cannot prove that
-- their load-on-demand roots ever reach WindowControls in the client.
do
    local previousCatalog, previousClient = NS.BlizzardCatalog, NS.Client
    NS.Client = { isForever = false, IsGamepadUI = function() return false end }
    assert(loadfile(arg[4] or root .. "/MSUF_Suite_Skin/Adapters/Catalog.lua"))("MSUF_Suite_Skin", NS)
    assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/CatalogGlass.lua"))("MSUF_Suite_Skin", NS)
    Check(NS.BlizzardCatalog.FindByFrame("StableFrame") ~= nil
        and not NS.BlizzardCatalog.FindByFrame("PetStableFrame")
        and not NS.BlizzardCatalog.FindByFrame("LegacySystemFrame"),
        "Forever-only windows changed the Retail catalog")
    for _, name in ipairs({ "PetStableFrame", "LegacySystemFrame" }) do
        UIPanelWindows[name] = { area = "left", pushable = 1 }
        Check(not NS.WindowControls.Attach(Frame(name, UIParent), "retail"), name .. " gained controls on Retail")
        UIPanelWindows[name] = nil
    end
    local gamepad = false
    NS.Client = { isForever = true, IsGamepadUI = function() return gamepad end }
    assert(loadfile(arg[4] or root .. "/MSUF_Suite_Skin/Adapters/Catalog.lua"))("MSUF_Suite_Skin", NS)
    assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/CatalogGlass.lua"))("MSUF_Suite_Skin", NS)
    Check(NS.BlizzardCatalog.glass.valid, "Forever catalog has an unclassified window")
    for _, name in ipairs({ "PetStableFrame", "LegacySystemFrame" }) do
        local entry = NS.BlizzardCatalog.FindByFrame(name)
        Check(entry and entry.addon == (name == "PetStableFrame" and "Blizzard_StableUI" or "Blizzard_LegacySystem"),
            name .. " is absent from its native addon catalog")
        local panel = Frame(name, UIParent)
        panel.width, panel.height = 384, 512
        if name == "LegacySystemFrame" then panel.width, panel.height = 920, 575 end
        panel.NineSlice = Frame(nil, panel)
        panel.NineSlice:SetFrameLevel(500)
        panel.CloseButton = Frame(name .. "CloseButton", panel, "Button")
        panel.CloseButton:SetFrameLevel(510)
        panel.CloseButton.anchorName = "TOPRIGHT"
        local nativeClick = function() HideUIPanel(panel) end
        panel.CloseButton.scripts.OnClick = nativeClick
        UIPanelWindows[name] = { area = "left", pushable = 1, allowOtherPanels = 1 }
        -- LegacyMicroButtonMixin:OnClick runs ToggleLegacySystemUI.
        LegacyMicroButton = Frame("LegacyMicroButton", UIParent, "Button")
        function LegacyMicroButton:IsEnabled() return true end
        LegacyMicroButton.scripts.OnClick = function()
            if panel:IsShown() then HideUIPanel(panel) else ShowUIPanel(panel) end
        end
        local owner = "contract:" .. name
        Check(NS.WindowControls.Attach(panel, owner), name .. " did not attach")
        local controls = NS.WindowControls.states[panel]
        Check(controls.titleDrag:GetFrameLevel() > 500 and controls.grip:GetFrameLevel() > 500,
            name .. " geometry controls are behind native portrait chrome")
        Check(panel.CloseButton.scripts.OnClick == nativeClick and panel.CloseButton:GetFrameLevel() == 510,
            name .. " changed the native X script or frame level")
        if name == "LegacySystemFrame" then
            Check(controls.minimize and controls.restore and controls.minimize:GetFrameLevel() > 500,
                "Legacy minimize/restore is missing or behind its portrait chrome")
            Check(controls.minimize.point[2] == panel.CloseButton, "Legacy minimize misses the native X anchor")
            controls.minimize.scripts.OnClick(controls.minimize)
            Check(panel.shown and controls.park and controls.restore.shown, "Legacy window did not minimize")
            controls.restore.scripts.OnClick(controls.restore, "LeftButton")
            Check(panel.shown and not controls.park and not controls.restore.shown, "Legacy window did not restore")
        else
            controls.minimize.scripts.OnClick(controls.minimize)
            Check(panel.shown and controls.restore.shown, "stable minimize ended its NPC session")
            controls.restore.scripts.OnClick(controls.restore, "LeftButton")
        end
        panel.NineSlice:SetFrameLevel(900)
        panel:Hide()
        panel:Show()
        Check(controls.titleDrag:GetFrameLevel() > 900 and controls.grip:GetFrameLevel() > 900
            and (not controls.minimize or controls.minimize:GetFrameLevel() > 900),
            name .. " controls did not follow native levels on reopen")
        panel.CloseButton:Hide() -- Blizzard's InitializeGamepad hides its X.
        gamepad = true
        NS.WindowControls.Refresh()
        Check(not panel.CloseButton.shown and (not controls.minimize or not controls.minimize.shown),
            name .. " forced mouse-only window buttons into Gamepad UI")
        gamepad = false
        NS.WindowControls.Refresh()
        Check(not panel.CloseButton.shown, name .. " took ownership of native close visibility")
        combatEdge = true
        controls.titleDrag.scripts.OnDragStart(controls.titleDrag)
        controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
        Check(not panel.moving and controls.grip.scripts.OnUpdate, name .. " combat title lock or scale grip failed")
        controls.grip.scripts.OnMouseUp(controls.grip)
        controls.titleDrag.scripts.OnDragStop(controls.titleDrag)
        combatEdge = false
        NS.WindowControls.DisableOwner(owner)
        Check(not controls.titleDrag.shown and not controls.grip.shown
            and (not controls.minimize or not controls.minimize.shown), name .. " left disabled controls visible")
        panel.CloseButton.scripts.OnClick(panel.CloseButton)
        Check(not panel.shown, name .. " lost its native close action")
        panel.explicitProtected = true
        Check(not NS.WindowControls.Attach(panel, owner), name .. " bypassed explicit protection")
        UIPanelWindows[name] = nil
    end
    NS.BlizzardCatalog, NS.Client = previousCatalog, previousClient
end

do
    local panel = Frame("SettingsPanel", UIParent)
    local close = Frame(nil, panel, "Button")
    close.anchorName, close.left, close.top, close.height = "TOPRIGHT", 668, 803, 26
    panel.ClosePanelButton = close
    local nativeClose = function() panel:Hide() end
    close.scripts.OnClick = nativeClose
    close.SetPoint = function() error("the caption moved Blizzard's close button") end
    local originalScale = 0.8
    panel:SetScale(originalScale)
    function close:GetEffectiveScale() return panel:GetEffectiveScale() end
    local title = { GetStringWidth = function() return 250 end, GetRight = function() return 700 end,
        GetCenter = function() return 400 end, GetJustifyH = function() return "CENTER" end }
    function panel:GetTitleText() return title end
    local neighbor = Frame(nil, panel, "Button")
    neighbor.left, neighbor.top = 592, 798
    function neighbor:GetRight() return 610 end
    function neighbor:GetBottom() return 776 end
    function neighbor:GetEffectiveScale() return panel:GetEffectiveScale() end
    function panel:GetChildren() return close, neighbor end
    Check(NS.WindowControls.Attach(panel, "caption"), "could not attach the settings caption")
    local state = NS.WindowControls.states[panel]
    Check(state.maximize and state.maximize.shown and state.minimize.shown, "caption needs minimize, maximize and native close")
    -- One row of equal cells; the X cell is the part of Blizzard's X inside
    -- the panel (this X overhangs the top edge), and Blizzard's art fades.
    local closeCell = state.closeCell
    Check(closeCell and closeCell.shown and closeCell.point[1] == "TOPRIGHT" and closeCell.point[2] == panel
        and closeCell.point[5] == -1 and close.alpha == 0, "the X cell is not inside the panel over the faded native X")
    Check(state.maximize.point[2] == closeCell and state.minimize.point[2] == state.maximize,
        "caption buttons are not in Windows order beside the native X")
    Check(state.maximize.width == 28 and state.minimize.width == 28 and closeCell.width == 28
        and state.maximize.height == 22 and closeCell.height == 22,
        "caption crossed a native neighbor or followed the native X past the top edge")
    local dash, square = state.minimize.textures, state.maximize.textures
    Check(#dash == 2 and #square == 5, "caption still relies on native Line regions")
    Check(dash[2].height == 1 and square[2].height == 1 and square[4].height == 1,
        "caption lost a horizontal one-pixel bar")
    Check(square[3].width == 1 and square[5].width == 1,
        "maximize lost a vertical one-pixel bar")
    local function SelectGlyphs(mode)
        core.Skin = { GetWindowCaptionMode = function() return mode end }
        NS.WindowControls:OnThemeChanged("windowAction", "glyphMode")
        NextFrame()
    end
    SelectGlyphs("plusMinus")
    Check(square[2].shown and square[3].shown and not square[4].shown,
        "open Blizzard window kept the maximize square when plus/minus was selected")
    SelectGlyphs("chevrons")
    Check(dash[3].shown and square[4].shown, "open Blizzard window did not update to chevrons")
    Check(dash[1].color[4] == 0 and square[1].color[4] == 0, "idle Blizzard captions picked up a backdrop")
    SelectGlyphs("windows")
    -- Glyphs sit on whole screen pixels at any scale (here 1.25 units per
    -- pixel), also where a cell itself sits between pixels: no rotated bars,
    -- no edge on part of a pixel, and no engine rounding that could drop one.
    core.WindowCaption.PixelFactor = function() return 1 end
    for _, cell in ipairs({ closeCell, state.maximize, state.minimize }) do cell.left, cell.top = 100.3, 799.6 end
    NS.WindowControls.Refresh()
    local pixel = 1 / closeCell:GetEffectiveScale()
    local function Whole(value) local steps = value / pixel return math.abs(steps - math.floor(steps + .5)) < 1e-6 end
    for _, cell in ipairs({ closeCell, state.maximize, state.minimize }) do
        for index = 2, #cell.textures do
            local bar = cell.textures[index]
            Check(not bar.shown or not bar.angle and bar.snap == false and bar.point[1] == "TOPLEFT" and bar.point[2] == cell
                and Whole(cell.left + bar.point[4]) and Whole(cell.top + bar.point[5]) and Whole(bar.width) and Whole(bar.height),
                "a caption glyph bar left the screen pixel grid, kept engine rounding or was rotated")
        end
        cell.left, cell.top = 100, 800
    end
    Check(#closeCell.textures > 9, "the X is not a pixel staircase")
    core.WindowCaption.PixelFactor = function() return nil end
    -- A pane can raise Blizzard's X far above the window root (Forever's LFG:
    -- 510 over a root at 1): the cells stay on top of it.
    close.frameLevel = 510
    NS.WindowControls.Refresh()
    Check(closeCell:GetFrameLevel() > 510 and state.maximize:GetFrameLevel() > 510
        and state.minimize:GetFrameLevel() > 510, "the caption cells sit under Blizzard's raised X")
    close.frameLevel = nil
    NS.WindowControls.Refresh()
    local fitReads, nativeExtraHeight = 0, 60
    local previousGetter, previousRegistration = GetUIPanelAttribute, UIPanelWindows.SettingsPanel
    GetUIPanelAttribute = function() error("fit entered the panel manager's initializing getter") end
    function panel:GetAttribute(key)
        if key == "UIPanelLayout-checkFitExtraWidth" or key == "UIPanelLayout-checkFitExtraHeight" then
            fitReads = fitReads + 1
        end
        if key == "UIPanelLayout-checkFitExtraHeight" then return nativeExtraHeight end
    end
    local width, getScale, before, secret = panel.GetWidth, panel.GetScale, panel.geometryWrites, 73129
    secretValues[secret] = true
    panel.GetWidth = function() return secret end
    state.maximize.scripts.OnClick(state.maximize)
    Check(not state.fit and panel.geometryWrites == before, "secret width entered fit or changed native geometry")
    panel.GetWidth = width
    panel.GetScale = function() return secret end
    state.maximize.scripts.OnClick(state.maximize)
    Check(not state.fit and panel.geometryWrites == before, "secret scale entered fit or changed native geometry")
    panel.GetScale, secretValues[secret] = getScale, nil
    state.maximize.scripts.OnClick(state.maximize)
    Check(state.fit and panel.point[1] == "CENTER" and panel.scale == (1080 - 16) / 560,
        "maximize did not fit the native window and its extra height to the screen")
    Check(fitReads == 2, "the first fit read native geometry twice")
    Check(square[9].shown, "maximized window needs the overlapping restore glyph")
    state.maximize.scripts.OnClick(state.maximize)
    Check(not state.fit and panel.scale == originalScale and not square[9].shown,
        "restore did not return the original scale and maximize glyph")
    nativeExtraHeight = nil
    UIPanelWindows.SettingsPanel = { checkFitExtraHeight = 25 }
    Check(NS.WindowControlPolicy.FitGeometry(state) == (1080 - 16) / 525,
        "fit lost the uninitialized panel's registered extra height")
    UIPanelWindows.SettingsPanel, nativeExtraHeight = previousRegistration, 60
    state.maximize.scripts.OnClick(state.maximize)
    Check(state.fit and NS.WindowControls.ResetScales() and not state.fit and panel.scale == originalScale,
        "scale reset left a transient maximize state or restored its old scale")
    state.maximize.scripts.OnClick(state.maximize)
    neighbor.GetRight = function() return 635 end
    NS.WindowControls.Refresh()
    Check(not state.fit and not state.maximize.shown and state.minimize.shown,
        "the smaller caption lost a safe minimize action or stayed maximized without Restore")
    neighbor.GetRight = function() return 664 end
    NS.WindowControls.Refresh()
    Check(not state.maximize.shown and state.minimize.shown and state.minimize.point[2] == panel and close.shown,
        "a tight title lost minimize or obscured the native X")
    Check(close.scripts.OnClick == nativeClose, "caption replaced the native close handler")
    NS.WindowControls.DisableOwner("caption")
    GetUIPanelAttribute, UIPanelWindows.SettingsPanel = previousGetter, previousRegistration
end

do
    local previousMail, previousForever = MailFrame, NS.Client.isForever
    local previousBags = ContainerFrameCombinedBags
    local mailbox = Frame("MailFrame", UIParent, "Frame")
    MailFrame, NS.Client.isForever = mailbox, true
    ContainerFrameCombinedBags = bags
    mailbox:SetSize(400, 500)
    mailbox:Hide()
    UIPanelWindows.MailFrame = { area = "left" }
    NS.BlizzardCatalog.FindByFrame = (function(find)
        return function(name) if name == "MailFrame" then return { category = "social" } end return find(name) end
    end)(NS.BlizzardCatalog.FindByFrame)
    NS.DB.windowControls.scales.MailFrame = 1.2
    NS.DB.windowControls.scales.ContainerFrameCombinedBags = 1.15
    NS.DB.windowControls.enabled = true
    Check(NS.WindowControls.Attach(mailbox, "mailbox"), "mailbox could not attach")
    Check(NS.WindowControls.Attach(bags, "mailbox"), "already open native bags could not attach")
    bags:SetScale(1)
    local writes = bags.geometryWrites
    UpdateUIPanelPositions(mailbox)
    Check(not mailbox:IsShown() and bags.geometryWrites == writes,
        "mailbox layout changed the existing bag before native MailFrame:Show")
    mailbox:SetScale(1)
    mailbox:Show()
    Check(mailbox:GetScale() == 1, "Forever mailbox scale was overwritten during native OnShow")
    NextFrame()
    Check(mailbox:GetScale() == 1.2, "the deferred mailbox layout lost its stored scale")
    NextFrame()
    Check(bags:GetScale() == 1.15, "native bag layout did not settle after the mailbox opened")
    NS.WindowControls.DisableOwner("mailbox")
    mailbox:Hide()
    NS.DB.windowControls.scales.ContainerFrameCombinedBags = nil
    ContainerFrameCombinedBags = previousBags
    MailFrame, NS.Client.isForever = previousMail, previousForever
end
do
    local name = "MSUFSuiteSpellLearningFrame"
    local learning = Frame(name, UIParent)
    learning:SetSize(390, 420)
    NS.DB.windowControls.enabled = true
    NS.DB.windowControls.scales[name] = 1.25
    local oldForever = NS.Client.isForever
    NS.Client.isForever = true
    Enum.SpellBookSpellBank, Enum.SpellBookItemType = { Player = 0 }, { Spell = 1 }
    assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/ForeverSpellLearning.lua"))("MSUF_Suite_Skin", NS)
    local book = Frame("PlayerSpellsFrame", UIParent)
    book.scale, book.left, book.width, book.top = 0.8, 750, 900, 1100
    function book:GetRight() return self.left + self.width end
    learning.book = book
    learning.close = Frame(nil, learning, "Button")
    learning.close:SetPoint("TOPRIGHT", learning, "TOPRIGHT", -10, -8)
    NS.DB.windowControls.positions[name] = { x = 68, y = -74 }
    Check(NS.WindowControls.Attach(learning, "spellLearning", NS.SpellLearning.Dock), "the owned spell-learning window was refused")
    Check(learning.point[2] == book and learning.point[3] == "TOPRIGHT", "legacy screen position detached the learning panel")
    local controls = NS.WindowControls.states[learning]
    Check(learning:GetScale() == 1.25 and controls.grip:IsShown(), "the learning window lost its saved scale or grip")
    Check(controls.minimize:IsShown() and controls.minimize.point[2] == learning.close and controls.minimize.point[3] == "LEFT",
        "the learning minimize button floated above the panel instead of beside its close button")
    cursorX, cursorY = 500, 500
    controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
    cursorX, cursorY = 550, 450
    controls.grip.scripts.OnUpdate(controls.grip)
    controls.grip.scripts.OnMouseUp(controls.grip)
    Check(learning:GetScale() > 1.25 and NS.DB.windowControls.scales[name] == learning:GetScale(),
        "the shared grip did not persist the learning window's scale")
    Check(not controls.grip.scripts.OnUpdate, "the learning grip kept updating after release")
    learning:Hide()
    learning:SetScale(1)
    learning:Show()
    Check(learning:GetScale() == NS.DB.windowControls.scales[name], "reopening lost the learning window's saved scale")
    local strip = controls.titleDrag
    local function MoveTo(left, top)
        strip.scripts.OnDragStart(strip)
        Check(learning.moving, "the docked learning panel cannot be dragged")
        learning:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, top)
        learning.left, learning.top = left / learning.scale, top / learning.scale
        strip.scripts.OnDragStop(strip)
    end
    MoveTo(1340, 850)
    local saved = NS.DB.windowControls.positions[name]
    Check(saved.relativePoint == "TOPRIGHT" and saved.x == 20 and saved.y == -30,
        "moving a scaled learning panel saved screen coordinates instead of a book offset")
    Check(not controls.dock.Capture(learning, saved) and saved.x == 20 and saved.y == -30,
        "an interrupted move converted the same book offset twice")
    local getScale = book.GetEffectiveScale
    book.IsForbidden = function() return true end
    book.GetEffectiveScale = function() error("read forbidden book scale") end
    Check(not controls.dock.Capture(learning, { x = 70, y = -30 }), "captured a forbidden book")
    book.IsForbidden = function() return false end
    book.GetEffectiveScale = getScale
    book.left, book.width = 820, 450
    UpdateUIPanelPositions(book)
    Check(learning.point[2] == book and learning.point[3] == "TOPRIGHT"
        and learning.point[4] == 20 / learning.scale and learning.point[5] == -30 / learning.scale,
        "minimizing or moving the book broke the right edge anchor")
    learning:Hide()
    NS.DB.windowControls.scales[name] = 1.2
    learning:Show()
    Check(learning.point[2] == book and learning.point[4] == 20 / 1.2, "reopen ignored the new panel scale")
    MoveTo(168, 860)
    Check(learning.point[1] == "TOPRIGHT" and learning.point[2] == book and learning.point[3] == "TOPLEFT"
        and math.abs(learning.point[4] * learning.scale + 20) < .001, "a left-side drop lost its edge or gap")
    NS.DB.windowControls.positions[name] = nil
    NS.WindowControls.Refresh()
    Check(learning.point[2] == book and learning.point[3] == "TOPRIGHT", "clearing the saved point lost automatic docking")
    NS.Client.isForever = oldForever
    NS.WindowControls.DisableOwner("spellLearning")
    learning:Hide()
end
do
    local policy = NS.WindowControlPolicy
    local panel = Frame("SecretRestoreFixture", UIParent)
    local state, secret = { frame = panel }, 73129
    local nativeSlot = panelSlots.left
    panelSlots.left, secretValues[secret] = panel, true
    panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 70, -100)
    local point, before, x = panel.point, panel.geometryWrites, secret
    function panel:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT", x, -100 end
    policy.CapturePanels({ [panel] = state })
    Check(not state.panelLayout, "the native panel snapshot captured a secret numeric offset")
    x = 70
    policy.CapturePanels({ [panel] = state })
    Check(state.panelLayout and state.panelLayout[4] == 70, "the native panel lost a readable layout")
    local getScale = panel.GetScale
    panel.GetScale = function() return secret end
    Check(not policy.RestorePanel(state) and panel.geometryWrites == before and panel.point == point,
        "an unreadable scale partially applied a native restore")
    panel.GetScale = getScale
    Check(policy.RestorePanel(state) and panel.point[4] == 70 and panel.point[5] == -100,
        "a readable native layout did not restore after a secret scale")
    panelSlots.left, secretValues[secret] = nativeSlot, nil
end
-- Blizzard_Calendar/Mainline: global X, filter immediately to its left, and
-- event views anchored to the right of the month, not separate windows.
for _, flavor in ipairs({ "Retail", "Forever" }) do
    local oldClient, oldSkin, oldWidth = NS.Client, core.Skin, UIParent.width
    local panel = Frame("CalendarFrame", UIParent)
    local close = Frame("CalendarCloseButton", panel, "Button")
    local filter = Frame(nil, panel, "DropdownButton")
    local detail = Frame("CalendarViewHolidayFrame", panel)
    local gamepad, scans = false, 0
    local function Click(button) button.scripts.OnClick(button, "LeftButton") end
    NS.Client = { isForever = flavor == "Forever", IsGamepadUI = function() return gamepad end }
    if NS.Client.isForever then UIParent.width = 1280 end
    core.Skin = { GetWindowCaptionMode = function() return "plusMinus" end }
    UIPanelWindows.CalendarFrame = { area = "doublewide", extraWidth = 20 }
    CalendarFrame, CalendarCloseButton, CalendarViewHolidayFrame = panel, close, detail
    panel.FilterButton = filter
    panel:SetSize(659, 624)
    panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 15, -80)
    function panel:GetPoint() return unpack(self.point) end
    function panel:GetRight() return self:GetLeft() + self.width end
    function panel:GetBottom() return self:GetTop() - self.height end
    function panel:GetChildren() scans = scans + 1; return close, filter, detail end
    close:SetSize(24, 24)
    close.anchorName, close.left, close.top, close.frameLevel = "TOPRIGHT", panel.left + 636, panel.top - 17, 510
    function close:GetEffectiveScale() return panel.scale end
    close.scripts.OnClick = function() panel:Hide() end
    filter:SetSize(106, 22)
    filter.left, filter.top = panel.left + 526, panel.top - 20
    detail:SetSize(320, 320)
    detail:Hide()
    CalendarFrame_ShowEventFrame = function(view)
        if panel.eventFrame then panel.eventFrame:Hide() end
        panel.eventFrame = view
        if view then view:Show() end
        if calendarEventHook then calendarEventHook(view) end
    end
    local W, owner = NS.WindowControls, "calendar-" .. flavor
    Check(W.Attach(panel, owner) and not W.Attach(detail, owner), flavor .. " calendar window ownership")
    local state = W.states[panel]
    local plus, minus = state.maximize, state.minimize
    Check(plus and plus.shown and minus and minus.shown, flavor .. " calendar lacks maximize/minimize beside its filter")
    local function CheckGrip()
        local grip = state.grip
        local point, parent, corner, x, y = unpack(grip.point)
        local left = (corner:match("RIGHT$") and panel.width or 0) + x - (point:match("RIGHT$") and grip.width or 0)
        local top = (corner:match("^TOP") and 0 or panel.height) - y - (point:match("^TOP") and 0 or grip.height)
        -- Day 42 ends at (649,620). Its last event is clickable right up to (645,617).
        Check(parent == panel and (left >= 649 or top >= 620 or left + grip.width <= 12 or top + grip.height <= 74),
            flavor .. " calendar resize grip intercepts the day grid")
        local ratio = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local screenLeft = panel:GetLeft() + left
        Check(screenLeft >= 0 and (screenLeft + grip.width) * ratio <= UIParent.width + .001
            and (panel:GetTop() - top) * ratio <= UIParent.height + .001 and panel:GetTop() - top - grip.height >= 0,
            flavor .. " calendar resize grip went off screen")
    end
    CheckGrip()
    Check(plus.point[2] == filter and plus.point[3] == "LEFT" and minus.point[2] == plus
        and filter.left - plus.width - minus.width > panel.left + 430, flavor .. " calendar buttons cover native input")
    Check(state.titleDrag.point[3] == "TOP" and state.titleDrag.point[4] < -106,
        flavor .. " calendar title drag covers month navigation")
    Check(plus.textures[3].shown and not state.settle, flavor .. " fixed calendar caption needs no opening watcher")
    local gripWrites = state.grip.geometryWrites
    Click(plus)
    Check(state.fit and panel.scale > 1 and panel.point[4] == 0 and not plus.textures[3].shown,
        flavor .. " calendar did not maximize or switch to restore")
    CalendarFrame_ShowEventFrame(detail)
    Check(state.fit and panel.point[4] == -160 and panel.scale * (panel.width + detail.width) <= UIParent.width - 16 + .001,
        flavor .. " maximized calendar clipped the event view")
    local writes = panel.geometryWrites
    CalendarFrame_ShowEventFrame(detail)
    Check(panel.geometryWrites == writes, flavor .. " refreshing an event refitted the same calendar")
    CalendarFrame_ShowEventFrame(nil)
    Check(panel.point[4] == 0, flavor .. " month did not recenter when the event closed")
    Check(not state.grip.shown and state.grip.geometryWrites == gripWrites,
        flavor .. " calendar laid out a hidden resize grip")
    local readWidth, secretWidth = detail.GetWidth, 73136
    secretValues[secretWidth] = true
    function detail:GetWidth() return secretWidth end
    CalendarFrame_ShowEventFrame(detail)
    Check(panel.point[4] == -160 and panel.scale * (panel.width + detail.width) <= UIParent.width - 16 + .001,
        flavor .. " fitted month clipped a newly opened detail with secret width")
    Click(plus)
    Click(plus)
    Check(state.fit and panel.point[4] == -160 and panel.scale * (panel.width + detail.width) <= UIParent.width - 16 + .001,
        flavor .. " maximize clipped an existing detail with secret width")
    detail.GetWidth, secretValues[secretWidth] = readWidth, nil
    CalendarFrame_ShowEventFrame(nil)
    Click(plus)
    Check(not state.fit and panel.scale == 1 and panel.point[4] == 15 and plus.textures[3].shown,
        flavor .. " calendar restore lost position, scale or plus")
    CalendarFrame_ShowEventFrame(detail)
    Click(plus)
    Check(panel.point[4] == -160, flavor .. " calendar ignored an already open event")
    -- The restored native layout may be unreadable by the time parking
    -- captures it. There will be no tab click or OnShow to recover the UI.
    for _, getter in ipairs({ "GetPoint", "GetLeft" }) do
        NextFrame()
        local read, secret = panel[getter], 73139
        secretValues[secret] = true
        if getter == "GetPoint" then
            function panel:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT", secret, -80 end
        else
            function panel:GetLeft() return secret end
        end
        Click(minus)
        NextFrame()
        Check(not state.park and not state.minimized and not state.restore.shown and not state.fit
            and panel.scale == 1 and state.grip.shown and state.titleDrag.shown and plus.shown and plus.textures[3].shown,
            flavor .. " calendar lost controls after refused minimize with secret " .. getter)
        panel[getter], secretValues[secret] = read, nil
        Click(plus)
        Check(state.fit and panel.point[4] == -160, flavor .. " calendar could not maximize again after refused minimize")
    end
    Click(minus)
    Check(state.park and state.restore.shown and panel.shown, flavor .. " calendar did not minimize")
    Click(state.restore)
    Check(not state.park and not state.fit and detail.shown and plus.textures[3].shown and state.grip.shown,
        flavor .. " calendar returned from minimize with stale size controls")
    CheckGrip()
    local oldX, oldY = cursorX, cursorY
    local function Resize(delta)
        local grip = state.grip
        cursorX, cursorY = 500, 500
        grip.scripts.OnMouseDown(grip, "LeftButton")
        cursorX, cursorY = 500 + delta, 500 - delta
        grip.scripts.OnUpdate(grip)
        grip.scripts.OnMouseUp(grip)
    end
    -- At 120% the month still fits but neither vertical margin fits the grip.
    local oldHeight, readTop, readLeft = UIParent.height, panel.GetTop, panel.GetLeft
    UIParent.width, UIParent.height = 1366, 768
    panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 15, 0)
    function panel:GetLeft()
        if self.point and self.point[3] == "TOPLEFT" then return self.point[4] end
        return readLeft(self)
    end
    function panel:GetTop()
        if self.point and self.point[3] == "TOPLEFT" then return UIParent.height / self.scale + self.point[5] end
        return readTop(self)
    end
    Resize(125)
    CheckGrip()
    Resize(7)
    Check(panel.scale == 1.2 and NS.DB.windowControls.scales.CalendarFrame == panel.scale, flavor .. " calendar did not grow")
    CheckGrip()
    W.RefreshFrame(panel)
    CheckGrip()
    -- Restoring a parked calendar does not fire OnShow. Its old bottom
    -- anchor no longer fits after the viewport shrinks while minimized.
    local function Unreadable() return secretWidth end
    local function RestoreAfterResize(position, height, ...)
        local scale = panel.scale
        NS.DB.windowControls.positions.CalendarFrame = position
        UIParent.width, UIParent.height = 1920, 1080
        if position and position.y < 0 then UIParent.width, UIParent.height = 2560, scale == 1 and 1440 or 1600 end
        W.RefreshFrame(panel)
        Check(state.grip.point[3] == "BOTTOMRIGHT" and (not position or
            panel.point[4] == position.x / scale and panel.point[5] == position.y / scale),
            flavor .. " calendar should dock below before minimizing")
        Click(minus)
        UIParent.width, UIParent.height = 1366, height or 768
        W.RefreshFrame(panel)
        NextFrame()
        Check(state.park and panel:GetTop() < 0 and state.restore.shown, flavor .. " calendar lost its minimized position")
        local getWidth, getHeight, getRight = panel.GetWidth, panel.GetHeight, panel.GetRight
        secretValues[secretWidth] = true
        for i = 1, select("#", ...) do panel[select(i, ...)] = Unreadable end
        Click(state.restore)
        Check(not state.park and panel.scale == scale and state.grip.shown, flavor .. " calendar lost its stored scale on restore")
        CheckGrip()
        Check(panel:GetBottom() >= -.001 and (panel:GetLeft() + panel.width) * scale <= UIParent.width + .001,
            flavor .. " restored calendar month extends beyond viewport")
        panel.GetWidth, panel.GetHeight, panel.GetRight, secretValues[secretWidth] = getWidth, getHeight, getRight, nil
    end
    RestoreAfterResize()
    local savedPoint = { x = 120, y = 0 }
    RestoreAfterResize(savedPoint, 768)
    RestoreAfterResize(savedPoint, 768, "GetWidth")
    local lowRightGrip = { x = 120, y = -780 }
    RestoreAfterResize(lowRightGrip, 775)
    RestoreAfterResize(lowRightGrip, 775, "GetWidth")
    -- Enough space below does not guarantee that the old right edge is visible.
    local farRight = { x = 700, y = 0 }
    RestoreAfterResize(farRight, 775)
    RestoreAfterResize(farRight, 775, "GetWidth")
    RestoreAfterResize(farRight, 775, "GetWidth", "GetRight")
    NS.DB.windowControls.positions.CalendarFrame = nil
    Resize(-132)
    Check(panel.scale == 1 and not state.grip.scripts.OnUpdate, flavor .. " calendar did not shrink or stop resizing")
    -- The old top can be below the new screen. One hidden dimension must
    -- not prevent clamping either axis or change the saved position.
    local low = { x = 700, y = -780 }
    RestoreAfterResize(low, 775)
    RestoreAfterResize(low, 775, "GetWidth")
    RestoreAfterResize(low, 775, "GetHeight")
    RestoreAfterResize(low, 775, "GetWidth", "GetHeight", "GetRight")
    Check(low.x == 700 and low.y == -780 and NS.DB.windowControls.positions.CalendarFrame == low,
        flavor .. " calendar replaced the saved position with the temporary clamp")
    NS.DB.windowControls.positions.CalendarFrame = nil
    UIParent.height = oldHeight
    panel.GetTop, panel.GetLeft = readTop, readLeft
    cursorX, cursorY, NS.DB.windowControls.scales.CalendarFrame = oldX, oldY, nil
    panel.left, panel.top = UIParent.width - panel.width, panel.height
    W.RefreshFrame(panel)
    CheckGrip()
    for _, getter in ipairs({ "GetBottom", "GetRight" }) do
        local read, secret = panel[getter], 73141
        secretValues[secret] = true
        panel[getter] = function() return secret end
        W.RefreshFrame(panel)
        CheckGrip()
        panel[getter], secretValues[secret] = read, nil
    end
    gamepad = true
    W.RefreshFrame(panel)
    Check(not plus.shown and not minus.shown, flavor .. " calendar forced mouse buttons into gamepad UI")
    gamepad = false
    W.RefreshFrame(panel)
    Check(scans == 0 and not filter.geometryWrites and not close.geometryWrites,
        flavor .. " calendar caption scanned the day grid or moved native buttons")
    Click(close)
    Check(not panel.shown, flavor .. " calendar lost its native close click")
    W.DisableOwner(owner)
    NS.Client, core.Skin, UIParent.width = oldClient, oldSkin, oldWidth
    CalendarFrame, CalendarCloseButton, CalendarViewHolidayFrame, CalendarFrame_ShowEventFrame = nil, nil, nil, nil
    UIPanelWindows.CalendarFrame, calendarEventHook = nil, nil
end

-- Blizzard's pass gives a minimized or maximized window another slot when a second
-- window opens: it comes back there, not on top of that window.
do
    local slots = { panelSlots.left, panelSlots.center }
    local panel, other = Frame("SlotWindow", UIParent), Frame("SlotNeighbor", UIParent)
    function panel:GetNumPoints() return self.point and 1 or 0 end
    function panel:GetPoint() return unpack(self.point or {}) end
    function panel:GetTop()
        local point = self.point
        if not point or point[1] == "CENTER" then return 900 end
        return (point[3] == "BOTTOMLEFT" and 0 or UIParent.height / self.scale) + point[5]
    end
    local close = Frame(nil, panel, "Button")
    panel.CloseButton, close.left, close.width, close.height = close, 676, 24, 24
    function close:GetTop() return panel:GetTop() end
    function close:GetEffectiveScale() return panel.scale end
    UIPanelWindows.SlotWindow = { area = "left", pushable = 1 }
    local findByFrame = NS.BlizzardCatalog.FindByFrame
    NS.BlizzardCatalog.FindByFrame = function() return { category = "social" } end
    local function Place(slot, x, y)
        panelSlots.left, panelSlots.center = slot == "left" and panel or other, slot == "center" and panel or nil
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / panel.scale, y / panel.scale)
        UpdateUIPanelPositions()
    end
    local function At(x, y, how)
        local point = panel.point
        Check(point[1] == "TOPLEFT" and point[3] == "TOPLEFT" and math.abs(point[4] - x) < .001 and math.abs(point[5] - y) < .001,
            ("%s: the window came back at %s, %s instead of %s, %s"):format(how, point[4], point[5], x, y))
    end
    Place("left", 16, -116)
    Check(NS.WindowControls.Attach(panel, "slots"), "a managed window was refused")
    local state = NS.WindowControls.states[panel]
    local function Click(button) button.scripts.OnClick(button, "LeftButton") end
    local function Parked() return state.park and panel.point[3] == "BOTTOMLEFT" end

    Click(state.minimize)
    Check(Parked(), "the managed window did not minimize")
    NS.WindowControls.Refresh()
    NS.WindowControls.Refresh()
    Click(state.restore)
    At(16, -116, "minimized, nothing else opened")

    Click(state.minimize)
    Place("center", 386, -116)
    Check(Parked(), "a panel pass brought a minimized window back")
    Click(state.restore)
    At(386, -116, "minimized, another window opened")

    for _, back in ipairs({ "maximize", "minimize" }) do
        Place("left", 16, -116)
        Click(state.maximize)
        Check(state.fit and panel.point[1] == "CENTER" and panel.scale > 1, "the managed window did not maximize")
        Place("center", 386, -10) -- the pass clamps y by the enlarged height
        Check(state.fit and panel.point[1] == "CENTER", "a panel pass ended the maximized size")
        Click(state[back])
        if back == "minimize" then
            Check(Parked(), "the maximized window did not minimize")
            Click(state.restore)
        end
        Check(not state.fit and panel.scale == 1, back .. " kept the maximized size")
        At(386, -116, "maximized, another window opened, " .. back)
    end

    NS.WindowControls.DisableOwner("slots")
    UIPanelWindows.SlotWindow, NS.BlizzardCatalog.FindByFrame = nil, findByFrame
    panelSlots.left, panelSlots.center = slots[1], slots[2]
end
-- SL6-4: Window grip tooltip hides on OnHide when owned and never hides foreign tooltips.
do
    local savedTip = GameTooltip
    local owner, shown = nil, false
    GameTooltip = {
        SetOwner = function(_, target) owner = target end,
        IsOwned = function(_, target) return owner == target end,
        SetText = function() end,
        Show = function() shown = true end,
        Hide = function() shown = false; owner = nil end,
    }
    NS.WindowControls.Attach(character, "gripTip")
    local state = NS.WindowControls.states[character]
    local grip = assert(state and state.grip, "grip missing for tooltip test")
    grip.scripts.OnEnter(grip)
    Check(shown and GameTooltip:IsOwned(grip), "grip OnEnter did not own tooltip")
    grip.scripts.OnHide(grip)
    Check(not shown and not GameTooltip:IsOwned(grip), "hiding grip retained its own tooltip")
    local foreign = {}
    GameTooltip:SetOwner(foreign); GameTooltip:Show()
    grip.scripts.OnLeave(grip)
    Check(shown and GameTooltip:IsOwned(foreign), "grip OnLeave hid a foreign tooltip")
    grip.scripts.OnHide(grip)
    Check(shown and GameTooltip:IsOwned(foreign), "grip OnHide hid a foreign tooltip")
    NS.WindowControls.DisableOwner("gripTip")
    GameTooltip = savedTip
end

print("Suite window controls: " .. checks .. " checks passed")
