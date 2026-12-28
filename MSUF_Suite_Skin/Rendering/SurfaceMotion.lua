local _, NS = ...

-- Foreign frames keep their scripts, geometry, focus and visibility. Only
-- Suite-owned fill/edge/hover textures move. MSUF's own animated controls opt
-- out through ownedArt; public clients can explicitly choose motion=true/false.
local SurfaceMotion = {}
NS.SurfaceMotion = SurfaceMotion
local Motion, Safety = NS.Motion, NS.Safety
local function IsOptionsSurface(frame)
    local suite = Safety.Field(_G, "MSUFSuite")
    local bridge = type(suite) == "table" and suite.HostBridge
    return type(bridge) == "table" and bridge.IsOptionsSurface and bridge.IsOptionsSurface(frame) == true
end
local groups = setmetatable({}, { __mode = "k" })
local clamp = NS.Clamp
local opacityMaterial = { opacity = "control" }
-- Shared read-only rest pose. A surface owns writable channels only once its
-- first gesture starts; paints and hides before that need no spring object.
local idleChannels = {}
for index = 1, 7 do idleChannels[index] = { value = index == 7 and 1 or 0, target = 0, velocity = 0 } end

local function Enabled(target)
    return not Safety.HasMethod(target, "IsEnabled") or Safety.Read(target, "IsEnabled") == true
end

-- Runs once per animated frame. ReadUnprotected answers forbidden, protection
-- and visibility in one pass; only a readable, unprotected target returns true.
-- The enabled read below reuses that pass instead of asking IsForbidden a
-- second and third time. Every answer is asked again on the next frame and
-- nothing is kept. Enabled above stays the entry check of a gesture, which has
-- no such answer yet.
local Public, IsCompositorManaged = Safety.Public, Safety.IsCompositorManaged
local ReadableMethod = Safety.ReadableMethod
local function Safe(record)
    local state = record.state
    local target = state.target
    if state.visible == false or Safety.ReadUnprotected(target, "IsVisible") ~= true
        or IsCompositorManaged(target) then return false end
    local enabled = ReadableMethod(target, "IsEnabled")
    if not enabled then return true end
    enabled = enabled(target)
    return Public(enabled) and enabled == true
end

local function Anchor(region, state, x, y, width, height, press)
    if not region then return end
    local inset = (tonumber(state.spec.inset) or 0) + press
    region:ClearAllPoints()
    region:SetPoint("BOTTOMLEFT", state.target, "BOTTOMLEFT", inset + x, inset + y)
    region:SetPoint("TOPRIGHT", state.target, "TOPRIGHT", -inset + x + width, -inset + y + height)
end

local function PaintIdle(record)
    local state = record.state
    if record.x ~= 0 or record.y ~= 0 or record.width ~= 0 or record.height ~= 0
        or record.press ~= 0 or record.inset ~= state.spec.inset then
        Anchor(state.fill, state, 0, 0, 0, 0, 0)
        Anchor(state.edge, state, 0, 0, 0, 0, 0)
        record.x, record.y, record.width, record.height, record.press = 0, 0, 0, 0, 0
        record.inset = state.spec.inset
    end
    local fillAlpha, edgeAlpha, depthAlpha = record.fillAlpha, record.edgeAlpha, record.depthAlpha
    if record.paintedFillAlpha ~= fillAlpha then
        state.fill:SetAlpha(fillAlpha)
        if state.patternActive then state.pattern:SetAlpha(state.windowSettings and state.windowSettings.opacity or fillAlpha) end
        record.paintedFillAlpha = fillAlpha
    end
    if record.paintedEdgeAlpha ~= edgeAlpha then
        state.edge:SetAlpha(edgeAlpha)
        record.paintedEdgeAlpha = edgeAlpha
    end
    if state.depth and record.paintedDepthAlpha ~= depthAlpha then
        state.depth:SetAlpha(depthAlpha)
        record.paintedDepthAlpha = depthAlpha
    end
    if state.kind == "button" and state.highlightAlpha and record.paintedHighlightAlpha ~= state.highlightAlpha then
        state.highlight:SetAlpha(state.highlightAlpha)
        record.paintedHighlightAlpha = state.highlightAlpha
    end
    local overlay = state.hoverOverlay
    if overlay and record.hoverAlpha then
        if record.paintedHoverAlpha ~= 0 then
            overlay:SetVertexColor(record.hoverR, record.hoverG, record.hoverB, 0)
            record.paintedHoverAlpha = 0
        end
        if record.hoverShown ~= false then
            overlay:Hide()
            record.hoverShown = false
        end
    end
end

local function Paint(record)
    local channels = record.channels
    if not channels then return PaintIdle(record) end
    local state = record.state
    local reveal, press = clamp(channels[7].value, 0, 1), channels[6].value
    local x, y = channels[1].value, channels[2].value
    local width, height = channels[3].value, channels[4].value
    if record.x ~= x or record.y ~= y or record.width ~= width or record.height ~= height
        or record.press ~= press or record.inset ~= state.spec.inset then
        Anchor(state.fill, state, x, y, width, height, press)
        Anchor(state.edge, state, x, y, width, height, press)
        record.x, record.y, record.width, record.height, record.press = x, y, width, height, press
        record.inset = state.spec.inset
    end
    local fillAlpha, edgeAlpha, depthAlpha = record.fillAlpha * reveal, record.edgeAlpha * reveal, record.depthAlpha * reveal
    if record.paintedFillAlpha ~= fillAlpha then
        state.fill:SetAlpha(fillAlpha)
        if state.patternActive then state.pattern:SetAlpha(state.windowSettings and state.windowSettings.opacity or fillAlpha) end
    end
    if record.paintedEdgeAlpha ~= edgeAlpha then state.edge:SetAlpha(edgeAlpha) end
    if state.depth and record.paintedDepthAlpha ~= depthAlpha then state.depth:SetAlpha(depthAlpha) end
    record.paintedFillAlpha, record.paintedEdgeAlpha, record.paintedDepthAlpha = fillAlpha, edgeAlpha, depthAlpha
    -- The overlay draws a running hover; otherwise the highlight keeps the opacity the last paint gave it.
    if state.kind == "button" and state.highlightAlpha then
        local highlightAlpha = (channels[5].value > 0 or channels[5].target > 0) and 0 or state.highlightAlpha
        if record.paintedHighlightAlpha ~= highlightAlpha then state.highlight:SetAlpha(highlightAlpha) end
        record.paintedHighlightAlpha = highlightAlpha
    end
    local overlay = state.hoverOverlay
    if overlay and record.hoverAlpha then
        local alpha = record.hoverAlpha * clamp(channels[5].value, 0, 1)
        if record.paintedHoverAlpha ~= alpha then
            overlay:SetVertexColor(record.hoverR, record.hoverG, record.hoverB, alpha)
            record.paintedHoverAlpha = alpha
        end
        local shown = alpha > 0 and state.hoverEnabled
        if record.hoverShown ~= shown then
            if shown then overlay:Show() else overlay:Hide() end
            record.hoverShown = shown
        end
    end
end

local function Record(target)
    local state = NS.Registry.GetSurface(target)
    local record = state and state.motion
    if record and record.enabled and Motion.Enabled(state.spec) and Enabled(target) then
        if not record.channels then Motion.New(state, Paint, Safe, Motion.Restore, record) end
        return record
    end
end

local function Hover(target, entered)
    local record = Record(target)
    if not record then return end
    local state = record.state
    -- The static hover hook may already have shown or hidden this texture.
    record.hoverShown = nil
    state.hovered = entered
    Motion.Set(record, 5, (entered or record.focused) and state.hoverEnabled and 1 or 0)
    Motion.Play(record, 0.12)
end
local function Enter(target) Hover(target, true) end
local function Leave(target)
    local state = NS.Registry.GetSurface(target)
    local record = state and state.motion
    if record and record.channels and not Enabled(target) then
        Motion.Clear(record)
        return
    end
    Hover(target, false)
end
local function FocusIn(target)
    local record = Record(target)
    if record then
        record.focused = true
        Hover(target, record.state.hovered)
    end
end
local function FocusOut(target)
    local record = Record(target)
    if record then
        record.focused = false
        Hover(target, record.state.hovered)
    end
end
local function Press(target)
    local record = Record(target)
    if record then
        Motion.Set(record, 6, 1)
        Motion.Play(record, 0.14)
    end
end
local function Release(target)
    local record = Record(target)
    if record then
        Motion.Set(record, 6, 0)
        Motion.Play(record, 0.14)
    end
end
local function Click(target)
    local record = Record(target)
    if not record then return end
    local checked = Safety.Read(target, "GetChecked")
    if checked == nil then Motion.Set(record, 6, 0, 1)
    elseif checked == record.checked then return
    else
        record.checked = checked
        Motion.Set(record, 7, 1, 0.8)
    end
    Motion.Play(record, 0.14)
end
local function Hide(target)
    local state = NS.Registry.GetSurface(target)
    local record = state and state.motion
    if not record then return end
    record.paintedHoverAlpha, record.hoverShown = nil, nil
    record.focused, record.state.hovered = false, false
    if record.channels then Motion.Clear(record) else Motion.Restore(record) end
    record.lastActive = nil
    record.carryX, record.carryY, record.carryWidth, record.carryHeight = 0, 0, 0, 0
end

local function Show(target)
    local state = NS.Registry.GetSurface(target)
    local record = state and state.motion
    if not record or not record.enabled then return end
    -- A control's show only refreshes the baseline Click compares against;
    -- Click asks for motion and the enabled state itself.
    if not record.window then record.checked = Safety.Read(target, "GetChecked") return end
    if not Motion.Enabled(state.spec) or not Enabled(target) then return end
    record.checked = Safety.Read(target, "GetChecked")
    if NS.IsCombatLocked() then return end
    local content = NS.ContentMotion
    if content.InstantOpening(target) or content.IsWindow(target) and not Motion.WindowEnabled() then return end
    if not record.channels then Motion.New(record.state, Paint, Safe, Motion.Restore, record) end
    -- ContentMotion loads later; native OnShow runs after the complete load graph.
    -- Resolve here and use registration, independent of the OnShow hook order.
    local fadeOnly = record.state.spec.fadeOnly
    local completeFade = not fadeOnly and content.HasOpeningFade(target)
    Motion.Set(record, 7, 1, completeFade and 1 or 0)
    if not fadeOnly then Motion.Set(record, 2, 0, -3) end
    Motion.Play(record, 0.16)
end

local function SettleMailbox()
    local frame = Safety.Field(_G, "MailFrame")
    if Safety.Read(frame, "IsVisible") == true then Show(frame) end
end

local function QueueMailboxOpening()
    NS.Registry.QueueJob(SettleMailbox)
end

local hoverHooks = { OnEnter = Enter, OnLeave = Leave }
-- Native SetEnabled can receive secret Booleans. A skin OnDisable or
-- OnEnable handler would make the client reject those state changes.
local hooks = {
    OnHide = Hide,
    OnEditFocusGained = FocusIn, OnEditFocusLost = FocusOut,
    OnClick = Click,
}
-- Controls only. Forever's SmartNavigation reads GetScript("OnMouseUp"/"OnMouseDown")
-- of every frame it scans that is not a Button or EditBox by type (Blizzard_Gamepad-
-- SmartNavigation/Utility.lua:196-206): a skin hook on a plain shell or popup Frame
-- (Game Menu, child panels) is a skin-tainted value in that secure scan.
local pressHooks = { OnMouseDown = Press, OnMouseUp = Release }

local function HookAll(target, list, owned)
    for event, callback in pairs(list) do
        if target:HasScript(event) then Safety.HookScript(target, event, callback, owned) end
    end
end

local function Bind(state)
    local target, spec = state.target, state.spec
    local kind = Safety.Read(target, "GetObjectType")
    local window = spec.role == "shell" or spec.role == "popup"
    local control = kind == "Button" or kind == "CheckButton" or kind == "EditBox"
    if spec.role == "status" or not (window or control)
        or not Safety.HasMethod(target, "HasScript") or Safety.IsNativeAction(target) then return end
    local record = { state = state, paint = Paint, reset = Motion.Restore }
    record.window = window
    record.x, record.y, record.width, record.height, record.press = 0, 0, 0, 0, 0
    record.inset = state.spec.inset
    record.checked = Safety.Read(target, "GetChecked")
    -- Hide restores these independent region alphas. Capture them before
    -- hooks can see the record, including when a page build is interrupted.
    record.fillAlpha = tonumber(Safety.Read(state.fill, "GetAlpha")) or 1
    record.edgeAlpha = tonumber(Safety.Read(state.edge, "GetAlpha")) or 1
    record.depthAlpha = tonumber(Safety.Read(state.depth, "GetAlpha")) or 1
    if not window then
        state.hoverOverlay = state.hoverOverlay or target:CreateTexture(nil, "HIGHLIGHT", nil, 0)
        Anchor(state.hoverOverlay, state, 0, 0, 0, 0, 0)
    end
    local owned = IsOptionsSurface(target)
    HookAll(target, hooks, owned)
    if target:HasScript("OnShow") then
        local onShow = window and NS.Client.isForever and target == Safety.Field(_G, "MailFrame")
            and QueueMailboxOpening or Show
        Safety.HookScript(target, "OnShow", onShow, owned)
    end
    -- Mouse hooks can opt passive tooltips into hit testing. Preserve their
    -- native input policy while retaining the owned opening animation.
    if control or Safety.Read(target, "IsMouseMotionEnabled") == true then HookAll(target, hoverHooks) end
    if control then HookAll(target, pressHooks) end
    state.motion = record
    return record
end

-- Geometry is never used until every returned component is public. Coordinates
-- are compared only within one actual parent and converted through its scale.
local function Rect(target)
    if not Safety.HasMethod(target, "GetRect") then return end
    local x, y, width, height = target:GetRect()
    if not Safety.Public(x) or not Safety.Public(y) or not Safety.Public(width)
        or not Safety.Public(height) then return end
    local scale = Safety.Read(target, "GetEffectiveScale")
    if type(x) == "number" and type(y) == "number" and type(width) == "number"
        and type(height) == "number" and type(scale) == "number" and scale > 0 then
        return x * scale, y * scale, width * scale, height * scale, scale
    end
end

local function Travel(record, previous)
    if not previous or previous == record or previous.lastActive == nil or not Safe(previous) then return end
    if Safety.Read(record.state.target, "GetParent") ~= Safety.Read(previous.state.target, "GetParent") then return end
    local x, y, width, height, scale = Rect(record.state.target)
    local oldX, oldY, oldWidth, oldHeight, oldScale = Rect(previous.state.target)
    if not x or not oldX or width <= 0 or height <= 0 then return end
    Motion.New(record.state, Paint, Safe, Motion.Restore, record)
    local ratio = oldScale / scale
    Motion.Set(record, 1, 0, (oldX - x) / scale + (previous.carryX or 0) * ratio)
    Motion.Set(record, 2, 0, (oldY - y) / scale + (previous.carryY or 0) * ratio)
    Motion.Set(record, 3, 0, (oldWidth - width) / scale + (previous.carryWidth or 0) * ratio)
    Motion.Set(record, 4, 0, (oldHeight - height) / scale + (previous.carryHeight or 0) * ratio)
    record.channels[1].velocity, record.channels[2].velocity = (previous.carryVX or 0) * ratio, (previous.carryVY or 0) * ratio
    record.channels[3].velocity, record.channels[4].velocity = (previous.carryVW or 0) * ratio, (previous.carryVH or 0) * ratio
    Motion.Play(record, 0.16)
end

local function Carry(record)
    local c = record.channels or idleChannels
    record.carryX, record.carryY = c[1].value, c[2].value
    record.carryWidth, record.carryHeight = c[3].value, c[4].value
    record.carryVX, record.carryVY = c[1].velocity, c[2].velocity
    record.carryVW, record.carryVH = c[3].velocity, c[4].velocity
    if record.channels then
        for index = 1, 4 do Motion.Set(record, index, 0, 0) end
    end
end

local function Selection(record)
    local state, spec = record.state, record.state.spec
    local key = spec.motionGroup or (spec.role == "navigation" and "navigation")
    if not key or record.lastActive == (state.active == true) then return end
    local parent = Safety.Read(state.target, "GetParent")
    if not parent or parent == UIParent then return end
    local groupsForParent = groups[parent]
    if not groupsForParent then
        groupsForParent = {}
        groups[parent] = groupsForParent
    end
    local group = groupsForParent[key]
    if not group then
        group = {}
        groupsForParent[key] = group
    end
    if state.active then
        local previous = group.selected
        if previous and previous ~= record and previous.state.active then group.pending = record
        else
            group.selected = record
            Travel(record, previous)
        end
    elseif record.lastActive then
        Carry(record)
        if group.selected == record and group.pending and group.pending.state.active then
            group.selected = group.pending
            group.pending = nil
            Travel(group.selected, record)
        end
    end
end

local function HoverPaint(record)
    local state = record.state
    if not state.hoverOverlay then return end
    local asset, scale = NS.Surface.HoverStyle(state.geometry, NS.Theme.GetMaterialOpacity(opacityMaterial))
    NS.Geometry.ConfigureShape(state.hoverOverlay, asset, state.geometry)
    record.hoverR, record.hoverG, record.hoverB, record.hoverAlpha = NS.Theme.GetColor("hover")
    record.hoverAlpha = record.hoverAlpha * scale
    state.hoverEnabled = record.hoverAlpha > 0
    if state.kind == "button" then record.paintedHighlightAlpha = Safety.Read(state.highlight, "GetAlpha") end
end

function SurfaceMotion.Refresh(state)
    local record = state.motion
    if record then
        -- The base surface reapplies static hover color and visibility before us.
        -- In the client SetVertexColor writes region alpha too: when that repaint
        -- changed the live alpha away from what we last painted, adopt the fresh
        -- base alpha while leaving an unchanged mid-reveal alpha untouched.
        local prevFill, prevEdge, prevDepth = record.paintedFillAlpha, record.paintedEdgeAlpha, record.paintedDepthAlpha
        record.paintedHoverAlpha, record.hoverShown = nil, nil
        record.paintedFillAlpha = Safety.Read(state.fill, "GetAlpha")
        record.paintedEdgeAlpha = Safety.Read(state.edge, "GetAlpha")
        record.paintedDepthAlpha = Safety.Read(state.depth, "GetAlpha")
        if record.paintedFillAlpha ~= prevFill then record.fillAlpha = tonumber(record.paintedFillAlpha) or 1 end
        if record.paintedEdgeAlpha ~= prevEdge then record.edgeAlpha = tonumber(record.paintedEdgeAlpha) or 1 end
        if record.paintedDepthAlpha ~= prevDepth then record.depthAlpha = tonumber(record.paintedDepthAlpha) or 1 end
        if state.kind == "button" then record.paintedHighlightAlpha = Safety.Read(state.highlight, "GetAlpha") end
    end
    if not Motion.Enabled(state.spec) or not Safety.CanCreateRegions(state.target) then
        if record then
            Hide(state.target)
            record.enabled = state.visible ~= false
            if state.kind ~= "button" then NS.Surface.RefreshInteractiveHover(state, state.geometry) end
        end
        return
    end
    record = record or Bind(state)
    if not record then return end
    record.enabled = true
    if state.visible == false then
        Hide(state.target)
        return
    end
    HoverPaint(record)
    Selection(record)
    record.lastActive = state.active == true
    Paint(record)
end
NS.Surface.SetMotionProvider(SurfaceMotion.Refresh)
