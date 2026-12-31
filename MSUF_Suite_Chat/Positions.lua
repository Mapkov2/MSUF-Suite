local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.Chat

-- Start at the visible corner after native layout or screen clamping. Saved
-- offsets remain the undo state; geometry is only the origin of this gesture.
function C.CaptureWindowPosition(values, frame)
    frame = frame or C.M.positionFrame
    if not frame or NS.Safety.IsForbidden(frame) then return end
    local left, bottom, scale = frame:GetLeft(), frame:GetBottom(), frame:GetEffectiveScale()
    local uiLeft, uiBottom, uiScale = UIParent:GetLeft(), UIParent:GetBottom(), UIParent:GetEffectiveScale()
    if not (S.Finite(left) and S.Finite(bottom) and S.Finite(scale) and scale > 0
        and S.Finite(uiLeft) and S.Finite(uiBottom) and S.Finite(uiScale) and uiScale > 0) then return end
    values.windowX = left - uiLeft * uiScale / scale
    values.windowY = bottom - uiBottom * uiScale / scale
end

-- Native Edit Mode can re-anchor the primary window after our refresh.
-- Coalesce a layout burst after it finishes; never fight a mover drag or
-- write Blizzard's saved layout/position-manager fields. Suite.ChatState
-- asks again after Blizzard's chat window updates, dock layouts, drags and
-- Edit Mode exit (C.CheckWindowPosition): a SetPoint hook on the window
-- would run inside FCF_RestorePositionAndDimensions and FCF_DockUpdate.
local pendingContext
local function CanHoldWindow()
    local m = C.M
    return m.active and m.context and not S.editMode
        and not EditModeManagerFrame:IsShown() and not m.toolbarGesture and not NS.ChatState.IsMoving()
end

-- The native strip sits outside the chat background. Keep its buttons
-- accessible when pinning a window close to the left screen edge.
local function PinnedX(self, frame)
    local c = self.config
    local x = c.windowX or 12
    if self.preview or c.hideNativeButtons or c.headerToolbar or (c.sidebarPanel and c.panelAlpha > 0) then return x end
    local strip = frame.buttonFrame
    if not strip or frame.buttonSide ~= "left" or NS.Safety.IsForbidden(strip) then return x end
    local width = strip:GetWidth()
    -- Background inset, anchor gap and the wider hit area of the buttons.
    if S.Finite(width) and width > 0 then return math.max(x, width + 10) end
    return x
end

local function WindowInsets(c, frame)
    local left, right = c.padding or 0, c.padding or 0
    if c.sidebarPanel and c.panelAlpha > 0 then
        if c.sidebarSide == 2 then right = right + c.sidebarWidth else left = left + c.sidebarWidth end
        return left, right, C.SidebarTop(c, frame)
    end
    return left, right, C.HeaderTop(c, frame)
end

-- SetPoint offsets use the window's scale. Bound only the live position so a
-- larger display can use the original profile coordinates again.
local function PinnedPosition(self, frame, width, height)
    local c = self.config
    local x, y = PinnedX(self, frame), c.windowY or 12
    if self.preview then return x, y end
    local sw, sh = UIParent:GetSize()
    local scale, root = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (S.Finite(sw) and sw > 0 and S.Finite(sh) and sh > 0
        and S.Finite(width) and width > 0 and S.Finite(height) and height > 0
        and S.Finite(scale) and scale > 0 and S.Finite(root) and root > 0) then return x, y end
    local left, right, top = WindowInsets(c, frame)
    local ratio = root / scale
    if x < 0 then x = left end
    if y < 0 then y = c.padding or 0 end
    return math.max(0, math.min(x, sw * ratio - width - right)),
        math.max(0, math.min(y, sh * ratio - height - top))
end

local function WindowAtPosition(frame, x, y)
    local point, relative, relativePoint, px, py = frame:GetPoint(1)
    local count = frame:GetNumPoints()
    return S.Public(point) and S.Public(relative) and S.Public(relativePoint)
        and S.Finite(px) and S.Finite(py) and S.Finite(count) and count == 1
        and point == "BOTTOMLEFT" and relative == UIParent and relativePoint == "BOTTOMLEFT"
        and math.abs(px - x) < .01 and math.abs(py - y) < .01
end

-- Blizzard stretches every docked tab across ChatFrame1. Only resize that
-- one owner (or a floating window), never the selected tab's two anchors.
-- The context retains the user's unlocked height for conditional restoration.
function C.UpdateCompactHeight(visual, expanded)
    local m, frame = C.M, visual.frame
    if not m.active or m.toolbarGesture or NS.ChatState.IsMoving() then return end
    local docked = frame.isDocked
    if not S.Public(docked) then return end
    local main = ChatFrame1
    local primary = frame == main or docked
    if primary then
        local selected = C.DockSelection() or main
        if frame ~= selected then return end
        frame = main
    end
    local owner = m.visuals[frame]
    if not owner or NS.Safety.IsForbidden(frame) then return end
    local locked = primary and m.config.lockWindowSize
    expanded = expanded or visual.frame == ChatFrame2 or S.editMode or EditModeManagerFrame:IsShown()
    if expanded and not owner.compactHeight then return end
    if C.LayoutLocked() then
        S.Queue("chat")
        return
    end
    local context = m.context
    local full = locked and (m.config.windowHeight or 180)
    if expanded then
        owner.compactHeight = nil
        if locked then
            context:Property(frame, "GetHeight", "SetHeight", full)
        else
            context:RestoreProperty(frame, "SetHeight")
        end
        if primary then C.FitSidebar() end
        return
    end
    local current = frame:GetHeight()
    if not S.Finite(current) or current <= 0 then return end
    if not locked and owner.compactHeight then
        if math.abs(current - owner.compactHeight) < .01 then return end
        -- A native resize replaced our value. Adopt it as the next restore base.
        context:RestoreProperty(frame, "SetHeight")
    end
    full = full or current
    local height = math.min(full, math.max(64, math.min(112, math.floor(full * .5 + .5))))
    -- The window or its dock can open before Blizzard's saved height is checked.
    owner.compactHeight, owner.smallHeight, owner.fullHeight = height, height, full
    if math.abs(current - height) < .01 then return end
    context:Property(frame, "GetHeight", "SetHeight", height)
    if primary then C.FitSidebar() end
end

function C.WindowGeometryChanged(frame)
    local m = C.M
    if not frame or NS.Safety.IsForbidden(frame) then return false end
    local c = m.config
    if frame == m.positionFrame then
        local width, height = frame:GetSize()
        if c.lockWindowPosition and not WindowAtPosition(frame, PinnedPosition(m, frame, width, height)) then return true end
        local visual = m.visuals[frame]
        local expected = visual and visual.compactHeight or c.windowHeight or 180
        if c.lockWindowSize and S.Finite(width) and S.Finite(height)
            and (math.abs(width - (c.windowWidth or 420)) >= .01 or math.abs(height - expected) >= .01) then
            return true
        end
    end
    return C.InputGeometryChanged(frame)
end

-- Native window notifications can refresh the paint before the deferred
-- position check runs. Mark that foreign anchor before it is overwritten;
-- an ordinary settings/mover commit must keep its original restore base.
function C.NoteNativeWindowPosition()
    local m = C.M
    local frame = m.positionFrame
    if CanHoldWindow() and m.config.lockWindowPosition and frame and not NS.Safety.IsForbidden(frame)
        and not WindowAtPosition(frame, PinnedPosition(m, frame, frame:GetSize())) then
        m.nativePositionContext = m.context
    end
end

local function RecoverWindowPosition()
    local context = pendingContext
    pendingContext = nil
    local m = C.M
    if not CanHoldWindow() or m.context ~= context then
        if m.nativePositionContext == context then m.nativePositionContext = nil end
        return
    end
    if NS.InCombat() then
        S.Queue("chat")
        return
    end
    -- The primary may have changed since an input-only callback scheduled
    -- this drain. Capture the foreign base at the last safe moment too.
    C.NoteNativeWindowPosition()
    local repaired = false
    local primary = m.positionFrame
    local visual = primary and m.visuals[primary]
    if visual and C.WindowGeometryChanged(primary) then
        C.ApplyWindowGeometry(m, visual, primary)
        repaired = true
    end
    for frame, visual in pairs(m.visuals) do
        if frame ~= primary and C.WindowGeometryChanged(frame) then
            C.ApplyWindowGeometry(m, visual, frame)
            repaired = true
        end
    end
    m.nativePositionContext = nil
    if repaired then NS.ChatState.GeometryRepaired() end
end

local function WindowAnchorChanged(frame)
    local m = C.M
    if not CanHoldWindow() or m.positionApplying or pendingContext then return end
    if not C.WindowGeometryChanged(frame) then return end
    C.NoteNativeWindowPosition()
    if NS.InCombat() then
        S.Queue("chat")
        return
    end
    pendingContext = m.context
    C_Timer.After(0, RecoverWindowPosition)
end

function C.CheckWindowPosition() WindowAnchorChanged(C.M.positionFrame) end
function C.CheckWindowGeometry(frame)
    if frame then
        WindowAnchorChanged(frame)
    else
        for window in pairs(C.M.visuals) do WindowAnchorChanged(window) end
    end
end

function C.ApplyWindowPosition(self, visual, frame, primary)
    if not primary then return end
    local c, context = self.config, self.context
    if not self.preview then
        if C.LayoutLocked() then
            S.Queue("chat")
            return
        end
        self.positionFrame = frame
        if c.lockWindowPosition or S.editMode then
            -- Blizzard clamps its oversized Selection, leaving a dead margin.
            -- MSUF already bounds its own mover; native policy returns on release.
            context:Property(frame, "IsClampedToScreen", "SetClampedToScreen", false)
        else
            context:RestoreProperty(frame, "SetClampedToScreen")
        end
    end
    if c.lockWindowPosition then
        if not self.preview and C.LayoutLocked() then
            S.Queue("chat")
            return
        end
        local x, y = PinnedPosition(self, frame, frame:GetSize())
        self.positionApplying = true
        if self.nativePositionContext == context and not S.editMode and not WindowAtPosition(frame, x, y) then
            context:RestorePoints(frame)
        end
        self.nativePositionContext = nil
        context:Anchor(frame, "BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
        self.positionApplying = nil
        visual.positionLocked = true
    elseif visual.positionLocked then
        self.positionApplying = true
        context:RestorePoints(frame)
        self.positionApplying = nil
        visual.positionLocked = nil
    end
end

function C.GetWindowMoverFrame() return C.M.moverFrame or ChatFrame1 end

function C.UpdateWindowMoverBounds(self)
    local frame, c = self.positionFrame, self.config
    if not frame or not self.visuals or not self.visuals[frame] or not (S.editMode or self.moverFrame) then return end
    local bounds = self.moverFrame
    if not bounds then
        bounds = S.CreateFrame("Frame", nil, UIParent)
        bounds:EnableMouse(false)
        bounds:SetAlpha(0)
        self.moverFrame = bounds
    end
    local left, right, top = WindowInsets(c, frame)
    local scale, uiScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not S.Finite(scale) or not S.Finite(uiScale) or scale <= 0 or uiScale <= 0 then return end
    bounds:SetScale(scale / uiScale)
    bounds:ClearAllPoints()
    bounds:SetPoint("TOPLEFT", frame, "TOPLEFT", -left, top)
    bounds:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", right, -(c.padding or 0))
    bounds:Show()
end

function C.PlaceWindowPosition(x, y)
    local self, frame = C.M, C.M.positionFrame or ChatFrame1
    if not self.active or not frame or NS.IsCombatLocked() or NS.Safety.IsForbidden(frame) then return false end
    self.context:Property(frame, "IsClampedToScreen", "SetClampedToScreen", false)
    self.positionApplying = true
    self.context:Anchor(frame, "BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    self.positionApplying = nil
    local visual = self.visuals[frame]
    if visual then visual.positionLocked = true end
    return true
end

-- Keep each client's native anchor and its stretch width. Restoration is
-- conditional on ownership, so a fresh Blizzard layout becomes the new base.
local widths = setmetatable({}, { __mode = "k" })
function C.OffsetNative(self, region, x, y)
    if not self.preview and C.LayoutLocked() then
        S.Queue("chat")
        return
    end
    local context = self.context
    context:RestorePoints(region)
    if widths[region] then
        context:RestoreProperty(region, "SetWidth")
        widths[region] = nil
    end
    if x == 0 and y == 0 then return end
    local point, relative, relativePoint, bx, by = region:GetPoint(1)
    if not S.Public(point) or not S.Public(relative) or not S.Public(relativePoint)
        or not S.Finite(bx) or not S.Finite(by) then return end
    local stretched, width = region:GetNumPoints() > 1
    if stretched then
        width = region:GetWidth()
        if not S.Finite(width) then return end
    end
    context:Anchor(region, point, relative, relativePoint, bx + x, by + y)
    if stretched then
        context:Property(region, "GetWidth", "SetWidth", width)
        widths[region] = true
    end
end

-- The first dynamic tab is centered again by FCFDock_UpdateTabs. Measure
-- its extent from the scroll child so scrolling the row never wakes us.
local leadBounds, leadChild
local function DockLeadChanged()
    local tab = C.M.alignedDockLead
    if not tab or NS.Safety.IsForbidden(tab) then return end
    local point, parent, edge = tab:GetPoint(1)
    if S.Public(point) and S.Public(parent) and S.Public(edge)
        and point == "LEFT" and parent == leadChild and edge == "LEFT" then
        NS.ChatState.RequestLayout()
    end
end

function C.TrackDockLead(tab, child)
    local previous = C.M.alignedDockLead
    if previous == tab and leadChild == child then return end
    if leadBounds then
        leadBounds:SetScript("OnSizeChanged", nil)
        leadBounds:ClearAllPoints()
    end
    if previous and previous ~= tab then C.M.context:RestorePoints(previous) end
    C.M.alignedDockLead, leadChild = tab, child
    if not tab then return end
    leadBounds = leadBounds or S.CreateFrame("Frame", nil, UIParent)
    leadBounds:SetPoint("BOTTOMLEFT", child, "BOTTOMLEFT")
    leadBounds:SetPoint("TOPRIGHT", tab, "TOPRIGHT")
    leadBounds:SetScript("OnSizeChanged", DockLeadChanged)
end

function C.PositionTabs(self)
    local c = self.config
    if not self.preview and C.LayoutLocked() then
        S.Queue("chat")
        return
    end
    for frame, visual in pairs(self.visuals) do
        if not frame.isDocked and visual.tab then
            C.OffsetNative(self, visual.tab, c.tabX or 0, c.tabY or 0)
        end
    end
end

-- The native layout anchors its first visible line to the window; every
-- subsequent line follows that line. Preserve clipping and native hyperlinks.
local positioned = setmetatable({}, { __mode = "k" })
function C.PositionMessages(self, frame)
    local previous = positioned[frame]
    local x, y = self.config.messageTextX or 0, self.config.messageTextY or 0
    y = y + C.MessageInputOffset(self, frame)
    if not previous and x == 0 and y == 0 then return end
    if not self.preview and NS.InCombat() then
        S.Queue("chat")
        return
    end
    local line = frame.visibleLines and frame.visibleLines[1]
    if previous and previous ~= line then self.context:RestorePoints(previous) end
    if not line or x == 0 and y == 0 then
        if previous then self.context:RestorePoints(previous) end
        positioned[frame] = nil
        return
    end
    local point, relative, relativePoint, bx, by = line:GetPoint(1)
    if not S.Public(point) or not S.Public(relative) or not S.Public(relativePoint)
        or not S.Finite(bx) or not S.Finite(by) then return end
    if relative ~= frame or relativePoint ~= point or point ~= "TOPLEFT" and point ~= "BOTTOMLEFT" then return end
    if previous ~= line or bx ~= x or by ~= y then
        self.context:RestorePoints(line)
        self.context:Anchor(line, point, frame, point, x, y)
    end
    positioned[frame] = line
end

function C.ReleaseMessagePosition(self, frame)
    local line = positioned[frame]
    if line then self.context:RestorePoints(line) positioned[frame] = nil end
end
