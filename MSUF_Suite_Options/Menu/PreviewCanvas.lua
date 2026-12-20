local _, P = ...
local suite = P.Suite
local PixelLayoutRegion = suite and suite.PixelLayoutRegion or function(region) return region end
local K = {}
P.PreviewCanvas = K

-- One input owner per viewport. Wheel steps reuse the toolbar's zoom model. Panning only
-- moves the painted stage, never the settings, sample renderer or layout. The driver is
-- separate from the canvas and its handles, which can run their own animations and drags.
local Input = {}
Input.__index = Input
local TRAVEL = 3

local function Position(input, x, y)
    local scale = input.scale
    input.stage:SetPoint(input.point, input.parent, input.relative, input.left + x / scale, input.top + y / scale)
end

-- Record the unpanned anchor at layout time. Offsets are in viewport units, including
-- when the stage has a scale of its own. A repaint or resize keeps the same camera.
function K.Anchor(view, stage, point, parent, relative, left, top, scale)
    local input = view and view.input
    if not input then return stage:SetPoint(point, parent, relative, left, top) end
    input.stage, input.point, input.parent, input.relative = stage, point, parent, relative
    input.left, input.top, input.scale = left, top, scale or 1
    Position(input, view.x, view.y)
end

function Input:Reposition()
    if not self.stage then return end
    self.stage:ClearAllPoints()
    Position(self, self.view.x, self.view.y)
end

local function Limit(input, x, y)
    if not input.limitX then return x, y end
    return math.max(-input.limitX, math.min(input.limitX, x)), math.max(input.minY, math.min(input.maxY, y))
end

-- Cache a scene's bounds at layout time. Repaint and drag apply the same limits.
function Input:Bounds(limitX, minY, maxY)
    self.limitX, self.minY, self.maxY = limitX, minY, maxY
    local view = self.view
    view.x, view.y = Limit(self, view.x, view.y)
end

function Input:Move(x, y)
    if not self.stage then return false end
    local view = self.view
    x, y = Limit(self, x, y)
    if view.x ~= x or view.y ~= y then
        view.x, view.y = x, y
        self:Reposition()
    end
    return true
end

local function Blocked(input)
    return P.Combat() or input.kit and input.kit.drag or input.busy and input.busy()
end

local function Update(input)
    local x, y = GetCursorPosition()
    if not x or not y or x == input.lastX and y == input.lastY then return end
    input.lastX, input.lastY = x, y
    local scale = input.view.canvas:GetEffectiveScale()
    if not scale or scale <= 0 then return end
    local dx, dy = (x - input.cx) / scale, (y - input.cy) / scale
    if not input.moved and math.abs(dx) + math.abs(dy) < TRAVEL then return end
    input.moved = true
    local view = input.view
    local oldX, oldY = view.x, view.y
    view.Pan(input.x + dx, input.y + dy)
    if oldX ~= view.x or oldY ~= view.y then view.hand = true end
end

function Input:Stop(finish)
    if not self.button then return end
    if finish and not Blocked(self) then Update(self) else self.moved = true end
    self.driver:SetScript("OnUpdate", nil)
    if self.moved then self.skip = self.button end
    self.button = nil
end

local function Tick(driver)
    local input = driver.input
    if Blocked(input) then return input:Stop(false) end
    if not IsMouseButtonDown(input.button) then return input:Stop(true) end
    Update(input)
end

local function Down(frame, button, ...)
    local target = frame._suiteViewTarget
    local input = target.input
    if input.button then return end
    if input.press then input.press(frame) end
    input.skip, input.source = nil, nil
    local ctrl = button == "LeftButton" and IsControlKeyDown()
    if Blocked(input) or (button ~= "RightButton" and button ~= "MiddleButton" and not ctrl
        and not (target.background and button == "LeftButton")) then
        if target.down then return target.down(frame, button, ...) end
        return
    end
    input.source = frame
    local x, y = GetCursorPosition()
    if not x or not y then return end
    input.button, input.moved = button, false
    input.cx, input.cy, input.lastX, input.lastY = x, y, x, y
    input.x, input.y = input.view.x or 0, input.view.y or 0
    if ctrl and not target.background or button == "MiddleButton" then input.skip = button end
    input.driver:SetScript("OnUpdate", Tick)
end

local function Consumed(input, frame, button)
    if input.source ~= frame then return false end
    if input.button == button then input:Stop(true) end
    return input.skip == button
end

local function Up(frame, button, ...)
    local target = frame._suiteViewTarget
    local input = target.input
    if Consumed(input, frame, button) then return end
    if target.background and button == "LeftButton" and input.kit and input.kit.group then
        if IsShiftKeyDown() then input.skip = button return end
        input.kit:Ungroup()
    end
    if target.up then return target.up(frame, button, ...) end
end

local function Click(frame, button, ...)
    local target = frame._suiteViewTarget
    if not Consumed(target.input, frame, button) then return target.click(frame, button, ...) end
end

local function Drag(frame, ...)
    local target = frame._suiteViewTarget
    if not target.input.button then return target.drag(frame, ...) end
end

-- A normal wheel still belongs to the nearest scrolling column, or to the host menu.
function K.Scroll(canvas, delta)
    local parent = canvas and canvas:GetParent()
    while parent do
        local wheel = parent:GetScript("OnMouseWheel")
        if wheel and not parent._suiteViewTarget and (not parent.IsMouseWheelEnabled or parent:IsMouseWheelEnabled()) then
            return wheel(parent, delta)
        end
        parent = parent:GetParent()
    end
    return K.MenuScroll(delta)
end

function K.MenuScroll(delta)
    return P.M.ForwardMenuScrollWheel(delta)
end

local function Wheel(frame, delta)
    local input = frame._suiteViewTarget.input
    if not IsControlKeyDown() then
        if input.scroll then return input.scroll(delta) end
        return K.Scroll(input.view.canvas, delta)
    end
    if delta ~= 0 and not input.button and not Blocked(input) then input.view.Step(delta > 0 and 1 or -1) end
end

function Input:Wheel(frame)
    frame._suiteViewTarget = frame._suiteViewTarget or { input = self }
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", Wheel)
end

local function Bind(input, frame, background, button)
    if frame._suiteViewTarget and frame:GetScript("OnMouseDown") == Down then return end
    local target = { input = input, background = background, down = frame:GetScript("OnMouseDown"),
        up = frame:GetScript("OnMouseUp"), drag = frame:GetScript("OnDragStart") }
    frame._suiteViewTarget = target
    input:Wheel(frame)
    frame:SetScript("OnMouseDown", Down)
    frame:SetScript("OnMouseUp", Up)
    if target.drag then frame:SetScript("OnDragStart", Drag) end
    if button then
        target.click = frame:GetScript("OnClick")
        if target.click then frame:SetScript("OnClick", Click) end
    end
end

function Input:Surface(frame, background)
    Bind(self, frame, background, false)
end

function Input:Button(frame, background)
    Bind(self, frame, background, true)
end

function Input:Handles(kit)
    self.kit, kit.viewInput = kit, self
    for _, region in ipairs(kit.list) do self:Button(region) end
end

function K.BindView(view, canvas, options)
    local input = setmetatable(options or {}, Input)
    view.canvas, view.input, input.view = canvas, input, view
    local driver = CreateFrame("Frame", nil, canvas)
    driver.input, input.driver = input, driver
    driver:SetSize(1, 1)
    driver:SetScript("OnHide", function() input:Stop(false) end)
    canvas:EnableMouse(true)
    Bind(input, canvas, not input.nativeLeft, input.buttonCanvas)
    return input
end

-- Several samples can share one origin without moving the toolbar or the clip.
function Input:Origin(point)
    local origin = self.driver
    K.Anchor(self.view, origin, point, self.view.canvas, point, 0, 0)
    return origin
end

-- These scenes already fit their own contents. Zoom that complete drawing as one layer
-- so the runtime painter, selection row, guides and sample controls keep their own scale.
function K.ZoomStage(ui, canvas, stage, actions)
    local function Scale()
        local scale = ui.zoom:Scale(1)
        stage:SetScale(scale)
        stage:ClearAllPoints()
        K.Anchor(ui.zoom, stage, "CENTER", canvas, "CENTER", 0, 0, scale)
        if ui.toolbar then ui.toolbar:Refresh() end
    end
    ui.zoom = P.PreviewToolbar.NewZoom(Scale)
    K.BindView(ui.zoom, canvas, { buttonCanvas = canvas:IsObjectType("Button") })
    Scale()
    for _, action in ipairs(actions or {}) do ui.zoom.actions[#ui.zoom.actions + 1] = action end
    return ui.zoom.actions
end

function K.Text(parent, text, x, y, width)
    return P.Text(parent, text, x, y, width, P.T.colors.text)
end
function K.Button(parent, x, y, width, height, open)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetSize(width, height)
    if open then button:SetScript("OnClick", open) end
    P.HM.SkipHistoryCheckpoint(button)
    return button
end
function K.FitToolbarButton(button)
    local label = P.HM.GetControlLabel(button)
    if label then
        local measure = label.GetUnboundedStringWidth or label.GetStringWidth
        button:SetWidth(math.max(button:GetWidth(), math.ceil(measure(label)) + 10))
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", 4, 0)
        label:SetPoint("RIGHT", button, "RIGHT", -4, 0)
        label:SetJustifyH("CENTER")
        label:SetWordWrap(false)
    end
    return button
end

function K.Jump(ui, region, parent, section)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    button:SetAllPoints(region)
    button:SetFrameLevel(parent:GetFrameLevel() + 6)
    button:SetScript("OnClick", function() ui:Focus(section) end)
    button:SetScript("OnEnter", function() P.PreviewInteraction.Outline(button, true) end)
    button:SetScript("OnLeave", function() P.PreviewInteraction.Outline(button, false) end)
    P.HM.SkipHistoryCheckpoint(button)
    return button
end
-- No snapshots, closures or tables are allocated by a warm refresh.
function K.Changed(state, config, rules)
    local changed = false
    for key in pairs(rules) do
        if state[key] ~= config[key] then state[key], changed = config[key], true end
    end
    return changed
end
local failedLoads = {}
function K.Runtime(addon, export)
    if P.S[export] then return true end
    if P.Combat() or failedLoads[addon] then return false end
    C_AddOns.LoadAddOn(addon)
    if not P.S[export] then failedLoads[addon] = true end
    return P.S[export] ~= nil
end
function K.Watch(ui, paint)
    local events = CreateFrame("Frame", nil, ui.header)
    local queued, pending = false, false
    local function Refresh()
        if ui.header:IsVisible() and ui.ctx.wrapper:IsVisible() then
            pending = false
            paint()
            return true
        end
        return false
    end
    local function Replay()
        queued = false
        if not pending then return end
        pending = false
        Refresh()
    end
    local function Request()
        if Refresh() then return end
        if not ui.header:IsShown() or not ui.ctx.wrapper:IsShown() then return end
        if not ui.header:IsVisible() and not ui.ctx.wrapper:IsVisible() then return end
        -- Detached owners can become visible in different layout callbacks.
        -- Retry once after that transition; Replay never schedules more work.
        pending = true
        if queued then return end
        queued = true
        C_Timer.After(0, Replay)
    end
    local function Activate()
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        Request()
    end
    events:SetScript("OnShow", Activate)
    events:SetScript("OnHide", function()
        pending = false
        events:UnregisterAllEvents()
    end)
    events:SetScript("OnEvent", Request)
    ui.ctx.wrapper:HookScript("OnShow", Request)
    ui.ctx.wrapper:HookScript("OnHide", function() pending = false end)
    ui.refreshPreview = Request
    P.M.TrackRefresh(ui.ctx, Request)
    if events:IsVisible() then Activate() end
end
