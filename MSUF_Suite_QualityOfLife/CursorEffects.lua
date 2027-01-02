local _, P = ...
local NS, S = P.NS, P.Suite
local IsSecret, Finite = NS.IsSecret, S.Finite
local IN_COMBAT = { inCombat = true }

-- A highlight that follows the mouse pointer so it is easy to find; MSUF's
-- combat crosshair owns the screen center. The global cooldown and the
-- current cast use native swipes animated from duration objects.
local M = {}
-- Forever's spell data uses TEST Scorch for the GCD. Both clients expose
-- isActive and a native duration object even when the time fields are secret.
local GCD_SPELL = NS.Client.isForever and 29515 or 61304
local TRAIL_COUNT = 5
local MEDIA = "Interface\\AddOns\\MSUF_Suite\\Media\\Cursor"
local MASK = { MEDIA .. "Segments", MEDIA .. "Thin", MEDIA .. "Dots" }
local DISC, STROKE = MEDIA .. "Disc", MEDIA .. "Stroke"
local ARCS = { MEDIA .. "Arc1", MEDIA .. "Arc" }
for level = 3, 10 do ARCS[level] = MEDIA .. "Arc" .. level end
local INSIDE, OUTSIDE = 2, 3
local SHOW_IN_COMBAT, SHOW_OUT_OF_COMBAT = 2, 3
local RIBBON, POOL_SIZE = 2, 16
local SAMPLE = 1 / 60

local function NativeCooldown(parent)
    local cooldown = S.CreateFrame("Cooldown", nil, parent, "CooldownFrameTemplate")
    -- CooldownFrameTemplate stretches to its parent. Each view owns its anchors.
    cooldown:ClearAllPoints()
    cooldown:SetDrawBling(false)
    cooldown:SetDrawEdge(false)
    cooldown:SetHideCountdownNumbers(true)
    cooldown:EnableMouse(false)
    cooldown:Hide()
    return cooldown
end

local function Mask(parent)
    local texture = S.CreateTexture(parent, nil, "OVERLAY")
    texture:SetPoint("CENTER", parent, "CENTER")
    texture:Hide()
    return texture
end

-- Live and sample own separate regions. Only the live view registers events.
local function CreateView(self, parent)
    local trail = S.CreateFrame("Frame", nil, parent)
    trail:SetAllPoints(parent)
    trail:EnableMouse(false)
    trail:Hide()
    local host = S.CreateFrame("Frame", nil, parent)
    host:EnableMouse(false)
    host:Hide()
    self.host, self.trailHost, self.trail = host, trail, {}
    self.trailX, self.trailY = {}, {}
    self.ring, self.dot = Mask(host), Mask(host)
    self.gcd, self.cast = NativeCooldown(host), NativeCooldown(host)
    self.gcd:SetPoint("CENTER", host, "CENTER")
    self.cast:SetPoint("CENTER", host, "CENTER")
    self.trailShown, self.following = false, false
end

local function Create(self)
    if self.host then return end
    CreateView(self, UIParent)
    self.host:SetFrameStrata("TOOLTIP")
    self.trailHost:SetFrameStrata("HIGH")
    local free = S.CreateFrame("Frame", "MSUFSuiteCursorGCD", UIParent)
    free:SetFrameStrata("HIGH")
    free:EnableMouse(false)
    free:Hide()
    self.gcdHost = free
    self.gcdFree = NativeCooldown(free)
    self.gcdFree:SetAllPoints(free)
end

-- Each line covers one interval of the pointer path. The client fades it
-- independently, including while the pointer is stationary.
local function NewStroke(parent)
    local line = parent:CreateLine(nil, "OVERLAY")
    line:SetTexture(STROKE)
    line:Hide()
    local group = line:CreateAnimationGroup()
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    group:SetScript("OnFinished", function() line:Hide() end)
    return { line = line, group = group, fade = fade }
end

local function ResetTrail(self)
    self.tailX, self.tailY, self.head, self.sampleTime = nil, nil, 0, 0
    self.trailElapsed, self.trailIdle, self.trailLastX, self.trailLastY = 0, 0, nil, nil
    for i = 1, #self.trail do
        self.trail[i]:Hide()
        self.trailX[i], self.trailY[i] = nil, nil
    end
    if self.strokes then
        for i = 1, #self.strokes do
            local part = self.strokes[i]
            part.group:Stop()
            part.line:Hide()
        end
    end
end

local function PaintTrail(self, c, r, g, b)
    ResetTrail(self)
    self.ribbon = c.trailStyle == RIBBON
    self.trailHost:SetAlpha(c.opacity * (c.trailOpacity or 100) / 10000)
    if not c.showTrail then return end
    if self.ribbon then
        r, g, b = S.RGB(c.trailColor)
        self.strokes = self.strokes or {}
        for i = 1, POOL_SIZE do
            local part = self.strokes[i] or NewStroke(self.trailHost)
            self.strokes[i] = part
            part.line:SetThickness(c.trailWidth)
            part.line:SetVertexColor(r, g, b)
            part.fade:SetDuration(c.trailDuration * .001)
        end
    else
        if c.trailDotColor ~= "" then r, g, b = S.RGB(c.trailDotColor) end
        self.trailInterval = c.trailDotSpacing / 100 / 30
        for i = 1, TRAIL_COUNT do
            local dot = self.trail[i] or S.CreateTexture(self.trailHost, nil, "OVERLAY")
            self.trail[i] = dot
            local size = c.trailDotSize > 0 and c.trailDotSize * 8 / (7 + i) or math.max(2, c.size / (7 + i))
            dot:SetTexture(DISC)
            dot:SetVertexColor(r, g, b, (TRAIL_COUNT + 1 - i) / (TRAIL_COUNT + 4))
            dot:SetSize(size, size)
            dot:Hide()
        end
    end
end

-- Match the painted edges (including the dark rim), not the transparent
-- bounds of the masks baked in build_cursor_media.py. Both swipes and the
-- mask share the moving host's center, even with no visible ring.
local function FitSwipes(self, c)
    local outside = not c.gcdDetached and c.gcdOutside == true
    local rim = (c.ringShape == 3 and .066 or .049) + .048
    local inner = self.hasRing and 1.12 * (.865 - rim - .05 * (c.ringThickness - 2)) or 1
    local outer = self.hasRing and 1.12 * (.865 + rim) or 1
    local size = c.gcdCursorSize
    if size > 0 then
        size = size / ((outside or c.gcdStyle == 2) and .945 or .91)
    elseif outside then
        local level = c.gcdThickness
        local stroke = level <= 4 and .105 * level or .42 + .035 * (level - 4)
        size = c.size * outer / (.945 - stroke)
    else
        size = c.size * inner / (c.gcdStyle == 2 and .945 or .91)
    end
    self.gcd:SetSize(size, size)
    local cast = (c.castSize > 0 and c.castSize or c.size * inner) / (c.castStyle == 2 and .945 or .91)
    self.cast:SetSize(cast, cast)
    self.radius = math.max(c.size * 1.12, c.gcdDetached and 0 or size, cast) * .5 + 2
    self.outside = outside
end

local function PaintGCD(frame, c, outside)
    local r, g, b = S.RGB(c.gcdColor or "f5c45e")
    local arc = outside or c.gcdStyle == 2
    frame:SetSwipeTexture(arc and ARCS[c.gcdThickness] or DISC, r, g, b, arc and 1 or .75)
end

local function PaintCast(frame, c)
    local r, g, b = S.RGB(c.castColor)
    frame:SetSwipeTexture(c.castStyle == 2 and ARCS[c.castThickness] or DISC, r, g, b, c.castOpacity / 100)
    frame:SetDrawEdge(c.castSpark == true)
    if c.castSpark then frame:SetEdgeScale(c.castEdgeScale / 100) end
end

local function Edges(self, c)
    if not self.hasRing or not c.contrastRing then
        if self.outer then
            self.outer:Hide()
            self.inner:Hide()
        end
        return
    end
    if not self.outer then
        self.outer, self.inner = Mask(self.host), Mask(self.host)
        self.outer:SetDrawLayer("ARTWORK", 0)
        self.inner:SetDrawLayer("ARTWORK", 1)
        self.outer:SetVertexColor(0, 0, 0)
        self.inner:SetVertexColor(1, 1, 1)
    end
    -- Each successive column moves the inner radius inward by 5% of the mask.
    local inner = c.size * 1.12 * (.768 - .05 * (c.ringThickness - 2)) / .89
    for i = 1, 2 do
        local edge = i == 1 and self.outer or self.inner
        local size = i == 1 and c.size * 1.12 + 3 or inner
        edge:SetTexture(MASK[c.ringShape])
        edge:SetTexCoord(0, 1 / 16, 0, 1)
        edge:SetSize(size, size)
        edge:SetAlpha(c.ringOpacity / 100)
    end
end

local function Static(self, ring, dot)
    self.ring:SetShown(ring)
    self.dot:SetShown(dot)
    if self.outer then
        local edges = ring and self.config.contrastRing == true
        self.outer:SetShown(edges)
        self.inner:SetShown(edges)
    end
end

local function Draw(self)
    local c = self.config
    local r, g, b = S.RGB(c.color)
    self.hasRing = MASK[c.ringShape] ~= nil
    Edges(self, c)
    self.idleLimit = self == M and (c.idleDelay or 0) > 0 and c.idleDelay or nil
    self.idle, self.asleep, self.ringShown = 0, false, nil
    if self.hasRing then
        self.ring:SetTexture(MASK[c.ringShape])
        local right = c.ringThickness / 16
        self.ring:SetTexCoord(right - 1 / 16, right, 0, 1)
    end
    self.ring:SetVertexColor(r, g, b, c.ringOpacity / 100)
    self.ring:SetSize(c.size * 1.12, c.size * 1.12)
    self.host:SetSize(c.size + 8, c.size + 8)
    self.host:SetAlpha(c.opacity / 100)
    FitSwipes(self, c)
    PaintGCD(self.gcd, c, self.outside)
    self.gcd:SetAlpha(c.gcdCursorOpacity / 100)
    PaintCast(self.cast, c)
    PaintTrail(self, c, r, g, b)
    if c.dotColor ~= "" then r, g, b = S.RGB(c.dotColor) end
    self.dot:SetTexture(c.dotStyle == 2 and ARCS[c.dotThickness] or DISC)
    self.dot:SetVertexColor(r, g, b, c.dotOpacity / 100)
    self.dot:SetSize(c.dotSize, c.dotSize)
    if not self.gcdHost then return end
    PaintGCD(self.gcdFree, c)
    local point = NS.AnchorPoints[c.gcdPoint] or "CENTER"
    self.gcdHost:ClearAllPoints()
    local target = c.showGCD and c.gcdDetached and c.gcdFrameAnchor
    local parent = (target or "") ~= "" and S.MoverParent(self.gcdHost, target, point) or UIParent
    self.gcdHost:SetPoint(point, parent, point, c.gcdX, c.gcdY)
    self.gcdHost:SetSize(c.gcdSize, c.gcdSize)
    self.gcdHost:SetAlpha(c.gcdOpacity / 100)
end

local function Stroke(self, x, y, elapsed, px, py)
    self.sampleTime = self.sampleTime + elapsed
    if self.sampleTime < SAMPLE then return end
    self.sampleTime = self.sampleTime % SAMPLE
    self.tailX, self.tailY = x, y
    local dx, dy = x - px, y - py
    if dx * dx + dy * dy > 400 * 400 then return end
    self.head = self.head % POOL_SIZE + 1
    local part = self.strokes[self.head]
    part.group:Stop()
    part.line:SetStartPoint("BOTTOMLEFT", self.trailHost, px, py)
    part.line:SetEndPoint("BOTTOMLEFT", self.trailHost, x, y)
    part.line:Show()
    part.group:Play()
end

local function ReadScale(self)
    local scale = UIParent:GetEffectiveScale()
    self.cursorScale = Finite(scale) and scale > 0 and 1 / scale or nil
    return self.cursorScale
end

local function MoveTrail(self, x, y)
    local oldX, oldY = x, y
    for i = 1, TRAIL_COUNT do
        local dot = self.trail[i]
        local nextX, nextY = self.trailX[i], self.trailY[i]
        self.trailX[i], self.trailY[i] = oldX, oldY
        if nextX ~= oldX or nextY ~= oldY then
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", self.trailHost, "BOTTOMLEFT", oldX, oldY)
            if not nextX then dot:Show() end
        end
        oldX, oldY = nextX or x, nextY or y
    end
end

-- The one intentional per-frame surface of the Quality of Life helpers: a
-- pointer highlight must follow the pointer. It runs only while something
-- is shown, moves nothing while the pointer rests and lets the trail settle.
local function Position(self, x, y, relative, elapsed)
    if x ~= self.x or y ~= self.y then
        if self.idleLimit then
            self.idle = 0
            if self.asleep then
                self.asleep = false
                Static(self, self.ringShown, self.dotShown)
            end
        end
        self.x, self.y = x, y
        self.host:ClearAllPoints()
        self.host:SetPoint("CENTER", relative, "BOTTOMLEFT", x, y)
    elseif self.idleLimit and not self.asleep then
        self.idle = self.idle + elapsed
        if self.idle >= self.idleLimit then
            self.asleep = true
            Static(self, false, false)
        end
    end
    if not self.trailShown then return end
    if self.ribbon then
        -- The last sampled tip may still lag behind an already stationary pointer.
        local px, py = self.tailX, self.tailY
        if x == px and y == py then return end
        if not px or elapsed > .1 then
            self.tailX, self.tailY = x, y
        else
            Stroke(self, x, y, elapsed, px, py)
        end
        return
    end
    self.trailElapsed = self.trailElapsed + elapsed
    if self.trailElapsed < self.trailInterval then return end
    self.trailElapsed = 0
    if x == self.trailLastX and y == self.trailLastY then
        if self.trailIdle >= TRAIL_COUNT then return end
        self.trailIdle = self.trailIdle + 1
    else
        self.trailIdle = 0
    end
    self.trailLastX, self.trailLastY = x, y
    MoveTrail(self, x, y)
end

local function FollowUpdate(_, elapsed)
    local self = M
    local x, y = GetCursorPosition()
    local scale = self.cursorScale or ReadScale(self)
    if not scale or not Finite(x) or not Finite(y) then return end
    Position(self, x * scale, y * scale, UIParent, elapsed)
end

-- One rule for the whole highlight: combat and location.
local function ScaleChanged(self)
    local previous = self.cursorScale
    if ReadScale(self) ~= previous and self.following then
        ResetTrail(self)
        FollowUpdate(nil, 0)
    end
end

local function SetTrailShown(self, shown)
    if self.trailShown == shown then return end
    self.trailShown = shown
    self.trailHost:SetShown(shown)
    ResetTrail(self)
end

local function SetFollowing(self, shown)
    if self.following == shown then return end
    self.following = shown
    self.host:SetShown(shown)
    self.host:SetScript("OnUpdate", shown and FollowUpdate or nil)
    if shown then FollowUpdate(nil, 0) end
end

-- Each part (pointer, global cooldown, cast) can also keep to combat or to
-- the time outside it.
local function When(self, choice)
    if choice == SHOW_IN_COMBAT then return self.inCombat == true end
    if choice == SHOW_OUT_OF_COMBAT then return self.inCombat ~= true end
    return true
end

local function NeedsCombat(c)
    return c.combatOnly or c.ringWhen ~= 1 or c.gcdWhen ~= 1 or c.castWhen ~= 1
end

local function UpdateGCD(self)
    if not self.canGCD then
        self.gcdActive = false
        return
    end
    local duration = C_Spell.GetSpellCooldownDuration(GCD_SPELL)
    if IsSecret(duration) or not duration then
        self.gcdActive = false
        return
    end
    local cooldown = C_Spell.GetSpellCooldown(GCD_SPELL)
    if IsSecret(cooldown) then
        self.gcdActive = false
        return
    end
    local active = cooldown and cooldown.isActive
    self.gcdActive = not cooldown or not IsSecret(active) and active == true
    if self.gcdActive then
        local target = self.config.gcdDetached and self.gcdFree or self.gcd
        target:SetCooldownFromDurationObject(duration, true)
    end
end

local function UpdateCast(self)
    if not self.canCast then
        self.casting = false
        return
    end
    local duration = UnitCastingDuration("player")
    if not IsSecret(duration) and duration then
        self.casting = true
    else
        duration = UnitChannelDuration("player")
        self.casting = not IsSecret(duration) and duration ~= nil
    end
    if self.casting then self.cast:SetCooldownFromDurationObject(duration, true) end
end

-- The inner swipe yields to a cast. An outer arc can remain visible.
local function Active(self)
    local c = self.config
    local pointer = not self.previewPad and self.canPoint and (not c.cameraHoldOnly or self.cameraHeld == true)
    local ring = pointer and self.hasRing
    local dot = pointer and c.showDot == true
    local cast = self.casting and not self.previewPad
    local gcdOn = self.gcdActive
    local gcd = gcdOn and not c.gcdDetached and (not cast or self.outside) and not self.previewPad
    local free = gcdOn and c.gcdDetached == true
    SetTrailShown(self, pointer and c.showTrail == true)
    if self.ringShown ~= ring or self.dotShown ~= dot then
        self.ringShown, self.dotShown = ring, dot
        if ring or dot then self.idle, self.asleep = 0, false end
        Static(self, ring, dot)
    end
    self.cast:SetShown(cast)
    self.gcd:SetShown(gcd)
    self.gcdFree:SetShown(free)
    self.gcdHost:SetShown(free or S.editMode == true and c.showGCD and c.gcdDetached == true)
    SetFollowing(self, ring or dot or cast or gcd or self.trailShown)
end

local function OnCast(self)
    UpdateCast(self)
    UpdateGCD(self)
    Active(self)
end

local function OnGCD(self)
    UpdateGCD(self)
    Active(self)
end

local function CooldownDone(frame)
    if not M.active then return end
    if frame and frame ~= (M.config.gcdDetached and M.gcdFree or M.gcd) then return end
    M.gcdActive = false
    Active(M)
end

-- Turning the camera means holding a mouse button that went down on the 3D
-- world rather than on a frame (GLOBAL_MOUSE_DOWN/UP, any button press).
local CAMERA_BUTTONS = { LeftButton = "cameraLeft", RightButton = "cameraRight" }
local function Pulse(self, button)
    local x, y = GetCursorPosition()
    local scale = self.cursorScale
    if not scale or not Finite(x) or not Finite(y) then return end
    local key = button == "LeftButton" and "pulseLeft" or "pulseRight"
    local frame = self[key]
    if not frame then
        frame = S.CreateFrame("Frame", nil, UIParent)
        frame:SetFrameStrata("TOOLTIP")
        frame:EnableMouse(false)
        frame.icon = Mask(frame)
        frame.icon:SetTexture(ARCS[3])
        frame.icon:SetAllPoints(frame)
        frame.icon:Show()
        local group = frame:CreateAnimationGroup()
        local fade = group:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0)
        fade:SetDuration(.27)
        group:SetScript("OnFinished", function() frame:Hide() end)
        frame.group, self[key] = group, frame
    end
    frame.group:Stop()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * scale, y * scale)
    frame:SetSize(self.config.size * .7, self.config.size * .7)
    frame.icon:SetVertexColor(S.RGB(self.config[key]))
    frame:Show()
    frame.group:Play()
end

local function StopPulses(self)
    if self.pulseLeft then
        self.pulseLeft.group:Stop()
        self.pulseLeft:Hide()
    end
    if self.pulseRight then
        self.pulseRight.group:Stop()
        self.pulseRight:Hide()
    end
end

local function OnMouse(self, event, button)
    if not S.Public(button) then return end
    local key = CAMERA_BUTTONS[button]
    if not key then return end
    if event == "GLOBAL_MOUSE_DOWN" then
        local foci = GetMouseFoci()
        local top = S.Public(foci) and foci and foci[1]
        local world = S.Public(top) and (top == nil or top == WorldFrame)
        local choice = self.config.clickPulse
        if self.canPoint and not self.previewPad and (world or not self.config.pulseWorld and not self.config.cameraHoldOnly)
            and (choice == 4 or choice == (button == "LeftButton" and 2 or 3)) then
            Pulse(self, button)
        end
        if not self.config.cameraHoldOnly then return end
        self[key] = world
    else
        self[key] = false
    end
    local held = self.cameraLeft == true or self.cameraRight == true
    if held ~= self.cameraHeld then
        self.cameraHeld = held
        Active(self)
    end
end

-- PLAYER_REGEN_DISABLED arrives before the combat lockdown starts.
local function ContextChanged(self, event)
    -- Refresh, zone changes and combat transitions own these visibility rules.
    local c = self.config
    self.inCombat = NS.InCombat(event)
    local visible = not c.combatOnly or self.inCombat == true
    if c.zone ~= 1 then
        local inside = IsInInstance()
        inside = S.Public(inside) and inside == true
        if c.zone == INSIDE and not inside or c.zone == OUTSIDE and inside then visible = false end
    end
    self.canPoint = visible and When(self, c.ringWhen)
    self.canCast = visible and c.showCast and When(self, c.castWhen)
    self.canGCD = visible and c.showGCD and When(self, c.gcdWhen)
    OnCast(self)
end

local CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_EMPOWER_START",
    "UNIT_SPELLCAST_EMPOWER_STOP", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_EMPOWER_UPDATE",
}
-- The global cooldown starts with the cast: at UNIT_SPELLCAST_SUCCEEDED for
-- an instant spell, at the start for a cast-time, channeled or empowered one.
-- With the cast display on, its cast events read the global cooldown too.
local GCD_EVENTS = { "UNIT_SPELLCAST_SUCCEEDED" }
local GCD_START_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_EMPOWER_START",
}
local COMBAT_EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
local MOUSE_EVENTS = { "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP" }
local ZONE_EVENTS = { "ZONE_CHANGED_NEW_AREA" }
local SCALE_EVENTS = { "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }

local function EnterWorld(self, event)
    ScaleChanged(self)
    ContextChanged(self, event)
end

local function Listen(self, events, wanted, callback, unit)
    for i = 1, #events do
        if wanted then
            self.context:Event(events[i], callback, IN_COMBAT, unit)
        else
            self.context:RemoveEvent(events[i])
        end
    end
end

local function SyncEvents(self)
    local c = self.config
    Listen(self, CAST_EVENTS, c.showCast, OnCast, "player")
    if not c.showCast then Listen(self, GCD_START_EVENTS, c.showGCD, OnGCD, "player") end
    Listen(self, GCD_EVENTS, c.showGCD, OnGCD, "player")
    Listen(self, COMBAT_EVENTS, NeedsCombat(c), ContextChanged)
    Listen(self, ZONE_EVENTS, c.zone ~= 1, ContextChanged)
    Listen(self, SCALE_EVENTS, true, ScaleChanged)
    self.context:Event("PLAYER_ENTERING_WORLD", EnterWorld, IN_COMBAT)
    Listen(self, MOUSE_EVENTS, c.cameraHoldOnly, OnMouse)
    if not c.cameraHoldOnly then
        if (c.clickPulse or 1) > 1 then self.context:Event("GLOBAL_MOUSE_DOWN", OnMouse, IN_COMBAT) end
        self.cameraLeft, self.cameraRight, self.cameraHeld = false, false, false
    end
    StopPulses(self)
end

-- The detached circle shows a sample swipe while MSUF Edit Mode places it.
local function EditSample(self)
    if S.editMode and self.config.showGCD and self.config.gcdDetached then
        self.gcdFree:SetCooldown(GetTime(), 3600)
        self.gcdFree:Show()
    end
end

function M:RegisterMovers()
    S.RegisterOwnedMover("cursorEffects", "gcd", {
        label = "Global cooldown circle", order = 649,
        getFrame = function() return self.gcdHost end,
        xKey = "gcdX", yKey = "gcdY", pointKey = "gcdPoint",
        point = function() return NS.AnchorPoints[self.config.gcdPoint] or "CENTER" end,
        visible = function() return self.config.showGCD and self.config.gcdDetached == true end,
        quickPosition = true, sizeKeys = { "gcdSize" },
    })
end

function M:HideEditPreview()
    self.gcdFree:Clear()
    self.gcdHost:Hide()
end

function M:Enable()
    Create(self)
    ReadScale(self)
    Draw(self)
    SyncEvents(self)
    self.gcd:SetScript("OnCooldownDone", CooldownDone)
    self.gcdFree:SetScript("OnCooldownDone", CooldownDone)
    ContextChanged(self)
    EditSample(self)
end

function M:Refresh()
    ScaleChanged(self)
    Draw(self)
    SyncEvents(self)
    ContextChanged(self)
    EditSample(self)
end

function M:Disable()
    StopPulses(self)
    SetFollowing(self, false)
    SetTrailShown(self, false)
    self.dotShown = false
    self.cast:Hide()
    self.gcd:Hide()
    self.dot:Hide()
    self.gcdFree:Hide()
    self.gcdHost:Hide()
    self.gcdActive, self.casting = false, false
    self.cameraLeft, self.cameraRight, self.cameraHeld = false, false, false
end

-- The preview has no spell listeners and never writes to the live cooldowns.
-- A stopped sample shows the selected style even when the module is disabled.
local function Sample(view, cast, playing)
    local frame = cast and view.cast or view.config.gcdDetached and view.gcdFree or view.gcd
    local seconds = cast and 2 or 1.5
    view.cast:Hide()
    view.gcd:Hide()
    view.gcdFree:Hide()
    frame:Resume()
    frame:SetCooldown(GetTime() - (playing and 0 or seconds * .36), seconds)
    if not playing then frame:Pause() end
    frame:Show()
end

local function Rest(view)
    local c = view.config
    ResetTrail(view)
    Position(view, view.width / 2, view.height / 2, view.pad, 0)
    view.cast:Hide()
    view.gcd:Hide()
    view.gcdFree:Hide()
    if c.showGCD or c.showCast then
        Sample(view, not c.showGCD or c.showCast and view.sample and view.sample.group == "cast", false)
    end
end

local function PreviewMove(pad, elapsed)
    local view = pad.view
    local mx, my = GetCursorPosition()
    local left, bottom = pad:GetLeft(), pad:GetBottom()
    if not Finite(mx) or not Finite(my) or not Finite(left) or not Finite(bottom) then return end
    local x, y = mx * view.cursorScale - left, my * view.cursorScale - bottom
    local r = view.radius
    Position(view, math.max(r, math.min(view.width - r, x)),
        math.max(r, math.min(view.height - r, y)), pad, elapsed)
end

local function PreviewEnter(pad)
    local scale = pad:GetEffectiveScale()
    if not Finite(scale) or scale <= 0 then return end
    local view = pad.view
    M.previewPad = pad
    if M.active and M.host then Active(M) end
    view.cursorScale = 1 / scale
    ResetTrail(view)
    PreviewMove(pad, 0)
    pad:SetScript("OnUpdate", PreviewMove)
end

local function PreviewStop(pad, hidden)
    pad:SetScript("OnUpdate", nil)
    if M.previewPad == pad then
        M.previewPad = nil
        if M.active and M.host then Active(M) end
    end
    if not hidden then return Rest(pad.view) end
    ResetTrail(pad.view)
    pad.view.cast:Hide()
    pad.view.gcd:Hide()
    pad.view.gcdFree:Hide()
end

local function PreviewCanvas(stage)
    local pad = S.CreateFrame("Button", nil, stage)
    local view = { pad = pad }
    pad.view = view
    local bg = S.CreateTexture(pad, nil, "BACKGROUND")
    bg:SetAllPoints(pad)
    bg:SetColorTexture(.045, .063, .09, .84)
    CreateView(view, pad)
    view.gcdFree = NativeCooldown(pad)
    view.gcdFree:SetPoint("RIGHT", pad, "RIGHT", -8, 0)
    pad:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pad:SetScript("OnEnter", PreviewEnter)
    pad:SetScript("OnLeave", function(p) PreviewStop(p, false) end)
    pad:SetScript("OnHide", function(p) PreviewStop(p, true) end)
    pad:SetScript("OnClick", function(p, button) Sample(p.view, button == "RightButton", true) end)
    stage.suiteCursorPreview = view
    return view
end

-- Show the current trail while editing it outside the pad, using the same pooled regions.
local function TrailSample(view)
    local x, y = view.width / 2 - view.radius, view.height / 2
    local span = view.ribbon and 72 or 72 * view.config.trailDotSpacing / 100
    local length = math.max(0, math.min(span, x - 4))
    if view.ribbon then
        local line = view.strokes[1].line
        line:SetStartPoint("BOTTOMLEFT", view.trailHost, x - length, y - 16)
        line:SetEndPoint("BOTTOMLEFT", view.trailHost, x, y)
        line:Show()
    else
        for i = 1, TRAIL_COUNT do
            local dot, t = view.trail[i], i / TRAIL_COUNT
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", view.trailHost, "BOTTOMLEFT", x - length * t, y - 16 * t)
            dot:Show()
        end
    end
end

function S.DrawCursorPreview(stage, config, sample, viewport)
    local view = stage.suiteCursorPreview or PreviewCanvas(stage)
    view.config, view.sample = config, sample
    Draw(view)
    local height = math.max(144, view.radius * 2)
    local scale = math.max(.01, math.min(viewport.scale, viewport.height / height, viewport.width / (config.gcdDetached and 340 or 240)))
    view.width, view.height = viewport.width / scale, viewport.height / scale
    view.pad:SetScale(scale)
    view.pad:SetSize(view.width, view.height)
    PaintGCD(view.gcdFree, config)
    view.gcdFree:SetSize(config.gcdSize, config.gcdSize)
    view.gcdFree:SetAlpha(config.gcdOpacity / 100)
    view.host:Show()
    Static(view, view.hasRing, config.showDot == true)
    SetTrailShown(view, config.showTrail == true)
    Rest(view)
    if M.previewPad == view.pad then
        PreviewEnter(view.pad)
    elseif sample and (sample.trialTrail or sample.group == "trail") and config.showTrail then
        TrailSample(view)
    end
    return view.pad
end

S.Install("cursorEffects", M)
