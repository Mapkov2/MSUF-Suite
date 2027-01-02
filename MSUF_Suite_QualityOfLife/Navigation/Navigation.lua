local _, Private = ...
local NS, Suite, Navigation = Private.NS, Private.Suite, Private.Navigation
local Finite, Public = Suite.Finite, Suite.Public
local Readout, Mode = Navigation.Readout, Navigation.Mode
local Module = { geometry = true, model = {}, screen = { age = 0 }, moving = false, settled = false, quiet = 0,
    running = false, visible = false, camera = {} }
Module.addons = { Blizzard_QuestNavigation = true, Blizzard_WorldMap = true, TomTom = true,
    RXPGuides = true, APR = true, ["APR-Core"] = true, Mapzeroth = true, ["Mapzeroth-Rebuild"] = true,
    DugisGuideViewerZ = true, SilverDragon = true }
local ART = { "Icon", "Arrow", "DistanceText", "IconBorder" }
local SAMPLE_INTERVAL, HIDDEN_INTERVAL, ARROW_INTERVAL = .1, .25, 1 / 30
-- The pace of a marker shown on screen while the client reports the player
-- moving (owner decision 2026-11-15; Pace).
local MOVING_SAMPLE_INTERVAL = 1
local PROJECTION_SETTLE = .5
-- At the arrow's pace a tick is a sample once this long has passed since the
-- last one: just under SAMPLE_INTERVAL, so the third tick counts whatever the
-- clock (in milliseconds) rounds to.
local ARROW_SAMPLE = .095
local SCREEN_SAMPLES = 10
-- Just under a second: the tenth 0.1 s sample (the fourth of a hidden
-- marker) is the safeguard, whatever the summed waits round to.
local SETTLE_SECONDS = .95
local STATE_EVENTS = { "SUPER_TRACKING_CHANGED", "USER_WAYPOINT_UPDATED", "QUEST_LOG_UPDATE",
    "NAVIGATION_FRAME_CREATED", "NAVIGATION_FRAME_DESTROYED", "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ADDON_LOADED",
    "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }
if Navigation.RefreshSleepingBag then
    STATE_EVENTS[#STATE_EVENTS + 1] = "QUEST_ACCEPTED"
    STATE_EVENTS[#STATE_EVENTS + 1] = "QUEST_TURNED_IN"
end
-- The events that start or end a pause (Pause), and the ones that stay
-- registered through it: the two that can end it, and a map pin the player
-- places meanwhile, which fires once and is followed when the pause ends.
local GATE = { PLAYER_REGEN_DISABLED = true, PLAYER_REGEN_ENABLED = true, PLAYER_ENTERING_WORLD = true }
local STAYS = { PLAYER_REGEN_ENABLED = true, PLAYER_ENTERING_WORLD = true, USER_WAYPOINT_UPDATED = true }
local Tick, EndWake, StateChanged

local function RestoreArt(self)
    if not self.native or not self.ownsArt then return end
    local protected = self.native:IsProtected()
    if not Suite.Public(protected) or protected == true then
        self.restorePending = true
        return
    end
    for _, key in ipairs(ART) do
        local region = (self.publicArt or self.native)[key]
        if region then self.context:RestoreProperty(region, "SetAlpha") end
    end
    self.ownsArt, self.restorePending = false, false
    if not self.distanceBound then self.publicArt = nil end
end
-- Whether the native art can be taken over, without touching it.
local function Ownable(self)
    if self.ownsArt then return true end
    if not self.native then return false end
    local protected = self.native:IsProtected()
    return Suite.Public(protected) and not protected
end
-- Blizzard's marker stays unprotected in the open world, so a destination
-- that appears in combat (a reload, a new guide step) is taken over too.
local function OwnArt(self)
    if self.ownsArt then
        self.restorePending = false
        return true
    end
    if not Ownable(self) then return false end
    self.ownsArt = true
    for _, key in ipairs(ART) do
        local region = (self.publicArt or self.native)[key]
        if not region or NS.Safety.IsForbidden(region) then
            RestoreArt(self)
            return false
        end
        self.context:UnprotectedProperty(region, "GetAlpha", "SetAlpha", 0)
        local alpha = region:GetAlpha()
        if not Suite.Finite(alpha) or alpha ~= 0 then
            RestoreArt(self)
            return false
        end
    end
    return true
end
-- No sampling and no marker. The native art stays as it is: a marker that
-- was taken over stays hidden. Accepted trade for a pause: a destination the
-- Suite does not follow that becomes current meanwhile gets Blizzard's marker
-- back only when the pause ends.
local function Halt(self)
    self.running = false
    if self.waking then
        self.waking = nil
        self.context:Cancel(EndWake)
    end
    if self.interval then
        self.interval = nil
        self.context:Cancel(Tick)
    end
    if self.view then Navigation.Hide(self.view) end
    self.settled = false
    self.model.valid, self.model.mode = false, nil
end
local function Stop(self)
    Halt(self)
    RestoreArt(self)
    Navigation.ReleaseDistance(self)
end
local function Proximity(self, distance)
    local near = distance <= self.config.soundDistance
    if self.model.near == near then return end
    if self.model.near ~= nil and (near and self.config.soundNear or not near and self.config.soundLeave) then
        local now = GetTime()
        if not self.lastSound or now - self.lastSound > 2 then
            Navigation.Play(self.config)
            self.lastSound = now
        end
    end
    self.model.near = near
end
local function ReadPosition(self)
    local valid = C_Navigation.HasValidScreenPosition()
    if not Public(valid) or valid ~= true then return false end
    local distance = C_Navigation.GetDistance()
    if not Finite(distance) or distance <= 0 then return false end
    local clamped, state = C_Navigation.WasClampedToScreen(), C_Navigation.GetTargetState()
    if not Public(clamped) or not Public(state) then return false end
    local model, config, states = self.model, self.config, Enum.NavigationState
    model.valid, model.distance, model.clamped = true, distance, clamped == true
    model.occluded = state == states.Occluded
    -- A placed, measured destination decides. Forever reports Invalid for one
    -- while Blizzard's own in-game navigation option is off (live, 2026-11-10).
    if state == states.Disabled then return false end
    -- The speed is the travel time's and a standing player's (Paint, Settle).
    -- While the client reports the player moving and no travel time shows,
    -- nothing reads it, so it is not asked for; the position above always is.
    local speed
    if config.showETA or not self.moving then
        speed = GetUnitSpeed("player")
        if not Finite(speed) then speed = 0 end
    end
    model.speed = speed
    Readout(model, config, distance, speed or 0)
    Proximity(self, distance)
    model.mode = Mode(model, config)
    if not config.showInCombat and NS.InCombat() then model.mode = nil end
    return true
end
-- The parent's centre, size and scales change with the UI scale, the window
-- size or the parent itself. Those are announced (UI_SCALE_CHANGED,
-- DISPLAY_SIZE_CHANGED, Module:Refresh), and the geometry is read then. Every
-- SCREEN_SAMPLES samples it is read again as a safeguard for a change nothing
-- announced. Accepted trade: an unannounced change is used after at most
-- SCREEN_SAMPLES samples that place the direction arrow (about a second at 10
-- frames per second or more, longer below). Samples that place nothing (the
-- marker on screen, hidden or stopped) do not count, and while unannounced
-- unreadable geometry lasts less than that it no longer hides the marker.
-- A read that finds the geometry it already holds keeps what the last
-- placement computed from it (Position): the safeguard read of a standing
-- player's arrow then costs the reads alone.
local function ReadScreen(self)
    local screen, host = self.screen, self.host
    local parent = host:GetParent()
    local centerX, centerY = parent:GetCenter()
    local sourceScale, scale = UIParent:GetEffectiveScale(), parent:GetEffectiveScale()
    local width, height = parent:GetSize()
    if not Finite(centerX) or not Finite(centerY) or not Finite(sourceScale) or not Finite(scale)
        or scale <= 0 or not Finite(width) or not Finite(height) or width <= 0 or height <= 0 then
        screen.valid = false
        return false
    end
    local radiusX, radiusY = math.min(500, width * .38), math.min(230, height * .3)
    if screen.parent ~= parent or screen.centerX ~= centerX or screen.centerY ~= centerY
        or screen.sourceScale ~= sourceScale or screen.scale ~= scale
        or screen.radiusX ~= radiusX or screen.radiusY ~= radiusY then
        screen.parent, screen.centerX, screen.centerY = parent, centerX, centerY
        screen.sourceScale, screen.scale = sourceScale, scale
        screen.radiusX, screen.radiusY = radiusX, radiusY
        self.projectionX = nil
    end
    screen.valid, screen.age = true, 0
    return true
end
-- The second result says that the marker's place on screen may have changed
-- (a new anchor, or parent geometry that was read anew): whether the pointer
-- is over the marker must then be asked after this, not before.
local function Position(self, sample)
    local model, config, host = self.model, self.config, self.host
    if not model.clamped then
        if self.screenAnchored then self.anchor = nil self.screenAnchored = false end
        if self.anchor ~= self.projection then
            host:ClearAllPoints()
            host:SetPoint("CENTER", self.projection, "CENTER")
            self.anchor = self.projection
            return true, true
        end
        return true, false
    end
    local screen = self.screen
    if sample then screen.age = screen.age + 1 end
    if (not screen.valid or screen.age >= SCREEN_SAMPLES) and not ReadScreen(self) then return false end
    local x, y = self.projection:GetCenter()
    if not Finite(x) or not Finite(y) then return false end
    -- Same projection centre, same parent geometry and still anchored: the
    -- angle and the anchor are already what this would compute. Config changes
    -- arrive through Module:Refresh, which drops the anchor.
    if self.screenAnchored and x == self.projectionX and y == self.projectionY then return true, false end
    -- ReadScreen (and Module:Refresh) drop projectionX when the geometry changed.
    local moved = self.projectionX == nil
    local x0, y0 = x, y
    local sourceScale, scale, centerX, centerY = screen.sourceScale, screen.scale, screen.centerX, screen.centerY
    local radiusX, radiusY = screen.radiusX, screen.radiusY
    x, y = (x * sourceScale - centerX * scale) / scale, (y * sourceScale - centerY * scale) / scale
    local divisor = math.sqrt(x * x / (radiusX * radiusX) + y * y / (radiusY * radiusY))
    if divisor == 0 then return false end
    model.angle = -math.atan2(x, y)
    x, y = x / divisor + config.navigatorX, y / divisor + config.navigatorY
    if config.dynamicOffset then y = y * .9 end
    if not self.screenAnchored or math.abs(x - (self.anchorX or 0)) >= .25 or math.abs(y - (self.anchorY or 0)) >= .25 then
        host:ClearAllPoints()
        host:SetPoint("CENTER", screen.parent, "CENTER", x, y)
        self.anchorX, self.anchorY, self.screenAnchored = x, y, true
        moved = true
    end
    self.projectionX, self.projectionY = x0, y0
    return true, moved
end
local function Lost(self)
    self.model.valid, self.model.mode = false, nil
    Navigation.Hide(self.view)
    RestoreArt(self)
end
-- A completed sample of a player who is not moving stays true until the
-- projection moves, the pointer changes the hover fade or an event arrives.
-- x and y are the projection centre when this tick has read it already.
local function Settle(self, x, y)
    if not x then
        x, y = self.projection:GetCenter()
        if not Finite(x) or not Finite(y) then return end
    end
    self.sampleX, self.sampleY, self.settled, self.quiet = x, y, true, 0
end
-- Places and paints what ReadPosition found. A marker that cannot show is not
-- placed. The native art is taken over only once the marker is placed, so an
-- unreadable position writes no native alpha. x and y are what this tick has
-- read already (Still); a placed arrow's centre is Position's. A hovered that
-- is given comes from Resample, which has placed the marker already and asked
-- for the pointer where the marker now is: neither is done again.
local function Show(self, x, y, hovered)
    if not Ownable(self) then
        Navigation.Hide(self.view)
        return
    end
    if hovered == nil and not Position(self, true) then
        Lost(self)
        return
    end
    if not OwnArt(self) then
        Navigation.Hide(self.view)
        return
    end
    local model, config, view = self.model, self.config, self.view
    if hovered == nil then
        hovered = config.fadeOnHover and view.root:IsMouseOver()
        hovered = Public(hovered) and hovered == true
    end
    model.hovered = hovered
    Navigation.Paint(view, model, config)
    if not self.moving and model.speed == 0 then
        if model.clamped then x, y = self.projectionX, self.projectionY end
        Settle(self, x, y)
    end
end
-- A full sample: an event, a refresh, and every tick of a marker that is not
-- settled (a moving player's, a hidden one that cannot show).
local function Paint(self)
    self.settled = false
    if not self.supported or not ReadPosition(self) then
        Lost(self)
        return
    end
    return Show(self)
end

-- The sample of a settled marker (Tick). Settled says that the marker shows
-- what the model holds: every change from outside (an event, a refresh, the
-- screen, the driver frame) ends it, and the next tick is a full sample. So
-- the position is read as always, and only a read that differs from the model
-- in what the marker shows is placed and painted again: the mode, the
-- readout, the distance (the scale by distance), the line of sight, the hover
-- fade, on or off screen. An unchanged arrow is still placed, because the
-- camera or the parent geometry may have moved it (Position holds what it
-- placed last), and nothing else is written.
local function Resample(self, x, y, hovered)
    local model = self.model
    local mode, stamp, distance, occluded = model.mode, model.readoutStamp, model.distance, model.occluded
    local clamped, faded = model.clamped, model.hovered
    self.settled = false
    if not self.supported or not ReadPosition(self) then
        Lost(self)
        return
    end
    if not Ownable(self) then
        Navigation.Hide(self.view)
        return
    end
    -- Placed before the pointer is asked for, as a full sample does (Show):
    -- what Still read holds only while the marker stays where it was.
    local placed, moved = Position(self, true)
    if not placed then
        Lost(self)
        return
    end
    if hovered == nil or moved then
        hovered = self.config.fadeOnHover and self.view.root:IsMouseOver()
        hovered = Public(hovered) and hovered == true
    end
    if hovered ~= faded or model.mode ~= mode or model.readoutStamp ~= stamp or model.distance ~= distance
        or model.occluded ~= occluded or model.clamped ~= clamped then
        return Show(self, x, y, hovered)
    end
    if clamped then
        if mode == Navigation.DIRECTION then Navigation.Turn(self.view, model.angle) end
        x, y = self.projectionX, self.projectionY
    end
    if not self.moving and model.speed == 0 then Settle(self, x, y) end
end

-- Without the native art the marker stays hidden (Paint): a turning arrow
-- must not show it again between two samples.
local function UpdateArrow(self)
    if not self.supported or not self.model.valid or self.model.mode ~= Navigation.DIRECTION
        or not self.ownsArt then return end
    if Position(self) then Navigation.Turn(self.view, self.model.angle) end
end

-- Whether a due sample of a settled marker can be skipped: the projection is
-- where the last sample saw it and the pointer did not change the hover fade.
-- What it read goes to the sample that follows (Resample), which reads
-- neither again: the centre, and whether the pointer is over the marker.
local function Still(self)
    local x, y = self.projection:GetCenter()
    if not Finite(x) or not Finite(y) then return false end
    local still = x == self.sampleX and y == self.sampleY
    if not self.config.fadeOnHover then return still, x, y, false end
    local hovered = self.view.root:IsMouseOver()
    if not Public(hovered) then return false, x, y, false end
    hovered = hovered == true
    return still and hovered == self.model.hovered, x, y, hovered
end

-- How often the marker needs attention follows from what it shows: the arrow
-- of an off-screen destination turns every ARROW_INTERVAL, a marker on screen
-- is sampled every SAMPLE_INTERVAL and a hidden one every HIDDEN_INTERVAL. One
-- Only movement, travel or an active camera input keeps a ticker running.
-- After an input or a new projection, allow the client to settle briefly.
-- Accepted trades: a change of pace makes one client ticker object (the frame
-- script made none; a destination that flickers across the screen edge makes
-- one per sample). And off screen a sample falls on a tick of the arrow's
-- ticker: where 1/30 s is not a whole number of frames the marker is sampled
-- and placed up to a sixth less often than by the frame script (at 100
-- frames per second 8.3 samples and 25 placements a second, not 10 and 30);
-- at 30 frames per second and below the cadence is the frame script's.
-- While the client reports the player moving (the movement events), a marker
-- shown on screen is sampled every MOVING_SAMPLE_INTERVAL: it hangs on
-- Blizzard's projection frame (Position), which the client moves with the
-- world, so it stays on its destination between two samples. Accepted trade
-- (owner decision 2026-11-15, a tenth of the walking samples): what a sample
-- decides shows up to a second late while walking: the distance and the
-- travel time, the hover fade, the proximity sound, and the change to the
-- arrow, the card or hidden. Camera input keeps the arrow cadence.
local function CameraActive(self)
    if next(self.camera) then return true end
    local mouse = IsMouselooking and IsMouselooking()
    return Public(mouse) and mouse == true
end

local function CameraStickMoving()
    local state = C_GamePad.GetDeviceMappedState()
    if not Public(state) or not state then return false end
    local count, sticks = state.stickCount, state.sticks
    if not Finite(count) or not Public(sticks) or not sticks then return false end
    for i = 1, count do
        if C_GamePad.StickIndexToConfigName(i - 1) == "Camera" then
            local stick = sticks[i]
            return Public(stick) and stick and Finite(stick.len) and stick.len > 0
        end
    end
    return false
end

local function Pace(self)
    if self.distanceBound then return end
    local mode = self.model.mode
    self.paced = mode
    local active = self.running and self.visible
    local interval = active and (self.moving or self.traveling or self.waking
        or CameraActive(self))
        and (mode == Navigation.DIRECTION and ARROW_INTERVAL
            or mode and (self.moving and MOVING_SAMPLE_INTERVAL or SAMPLE_INTERVAL) or HIDDEN_INTERVAL) or nil
    if interval == self.interval then return end
    self.interval = interval
    if not interval then
        self.context:Cancel(Tick)
        return
    end
    self.wait = mode and SAMPLE_INTERVAL or HIDDEN_INTERVAL
    if interval == ARROW_INTERVAL then self.sampledAt = GetTime() end
    self.context:Ticker(interval, Tick)
end

-- One tick. At the arrow's pace a tick turns the arrow until ARROW_SAMPLE has
-- passed since the last sample (two turns, then a sample, at 30 frames per
-- second or more); at the other paces every tick is a sample. A sample places
-- and paints the marker itself. A settled marker skips its samples while
-- nothing it reads can have changed, for at most SETTLE_SECONDS of sample
-- intervals; the sample after that also reads the parent geometry again.
-- A settled marker's sample reads the position and writes only what changed
-- (Resample): the 2026-11-15 standing trace painted an unchanged marker in
-- full once a second and read the pointer and the centre twice in one tick.
-- Accepted trade: a change that neither moves the projection nor comes from
-- the player's own movement, the pointer or an event (the distance on a
-- transport that moves straight along the line of sight) shows after ten
-- sample ticks: a second, and up to a third more where a frame is not a
-- whole part of the interval (twice as long at 5 frames per second). The
-- ticks are counted, not timed, so a settled marker never reads the clock.
Tick = function(self)
    if self.interval == ARROW_INTERVAL then
        local now = GetTime()
        if now - self.sampledAt < ARROW_SAMPLE then
            UpdateArrow(self)
            return
        end
        self.sampledAt = now
    end
    -- A modal above the passive stick observer can consume the release.
    if self.camera.GamePad and not CameraStickMoving() then
        self.camera.GamePad = nil
        Paint(self)
        Pace(self)
        Navigation.RefreshMapInput(self, true)
        return
    end
    if not self.settled then
        Paint(self)
    else
        local quiet = self.quiet + self.wait
        if quiet < SETTLE_SECONDS then
            local still, x, y, hovered = Still(self)
            if still then
                self.quiet = quiet
                return
            end
            Resample(self, x, y, hovered)
        else
            self.screen.age = SCREEN_SAMPLES
            Resample(self)
        end
    end
    if self.model.mode ~= self.paced then Pace(self) end
end

-- Callback-driven on the secure navigation client. Never sample its frame.
local function PaintDistance(self)
    local model, config, distance = self.model, self.config, self.publicDistance
    if not distance or distance <= 0 then return Lost(self) end
    model.valid, model.distance, model.clamped, model.occluded = true, distance, false, false
    -- A previous sample at rest must never send Show through the legacy GetCenter path.
    model.speed = nil
    local speed = config.showETA and GetUnitSpeed("player")
    Readout(model, config, distance, Finite(speed) and speed or 0)
    Proximity(self, distance)
    model.mode = Mode(model, config)
    if not config.showInCombat and NS.InCombat() then model.mode = nil end
    Show(self)
end

local function Repaint(self)
    if not self.running or not self.visible or self.paused then return end
    if self.distanceBound then return PaintDistance(self) end
    Paint(self)
    Pace(self)
end

local function RequestSample(self)
    if self.running and self.visible and not self.paused then self.repaint:Request() end
end

EndWake = function(self)
    self.waking = nil
    Repaint(self)
end

local function Pulse(self)
    if self.distanceBound then return end
    if not self.running or not self.visible or self.paused then return end
    self.waking = true
    self.context:After(PROJECTION_SETTLE, EndWake)
    Pace(self)
end

local function CameraInput(self, control, active)
    if not self.active or self.paused or (self.camera[control] == true) == active then return end
    self.camera[control] = active and true or nil
    if active then Pace(self) else Pulse(self) end
    Navigation.RefreshMapInput(self, true)
end

-- The stock bindings call these functions even when the player only turns
-- the camera. Post-hooks observe the gesture without taking mouse input.
local CAMERA_INPUTS = { "CameraOrSelectOrMove", "TurnOrAction", "TurnLeft", "TurnRight",
    "PitchUp", "PitchDown", "MoveViewIn", "MoveViewOut", "Mouselook" }
local CAMERA_STEPS = { CameraZoomIn = "MoveViewIn", CameraZoomOut = "MoveViewOut",
    NextView = false, PrevView = false, SetView = false, ResetView = false, FlipCameraYaw = false, CenterCamera = false }
local function HookCamera(self)
    for _, input in ipairs(CAMERA_INPUTS) do
        local start, stop = input .. "Start", input .. "Stop"
        if type(_G[start]) == "function" and type(_G[stop]) == "function" then
            hooksecurefunc(start, function() Suite.Dispatch(CameraInput, self, input, true) end)
            hooksecurefunc(stop, function() Suite.Dispatch(CameraInput, self, input, false) end)
        end
    end
    for name, control in pairs(CAMERA_STEPS) do
        if type(_G[name]) == "function" then
            hooksecurefunc(name, function()
                if control and self.camera[control] then
                    self.camera[control] = nil
                    if self.active and not self.paused then Suite.Dispatch(Navigation.RefreshMapInput, self, true) end
                end
                if self.active then Suite.Dispatch(Pulse, self) end
            end)
        end
    end
end

-- The driver frame was shown or hidden (with its parent: the interface, or
-- the world frame for "Show navigation when the interface is hidden").
local function Visible(self, visible)
    self.visible, self.settled = visible, false
    Pace(self)
    if visible and not self.interval then RequestSample(self) end
end
local function NativeFrame()
    local native = _G.SuperTrackedFrame
    if not native or NS.Safety.IsForbidden(native) then return end
    return native
end
local function Native(self)
    local marker = NativeFrame()
    if not C_Navigation.GetFrame then return Navigation.BindDistance(self, marker) end
    local frame = C_Navigation.GetFrame()
    if not Suite.Public(frame) or not frame or NS.Safety.IsForbidden(frame) then return false end
    if not marker then return false end
    if self.native ~= marker then RestoreArt(self) self.native = marker end
    self.projection = frame
    return true
end

local function RefreshSource(self)
    if not self.active or self.paused then return end
    if self.pendingPin then self.pendingPin = nil Navigation.ObservePin(self) end
    if self.restorePending and not NS.IsCombatLocked() then RestoreArt(self) end
    if Navigation.quests then Navigation.AdvanceQuests() end
    if Navigation.RefreshSleepingBag then Navigation.RefreshSleepingBag() end
    Navigation.RefreshTaxi(self)
    local identity, projection = self.model.identity, self.projection
    local source = self.model.source
    self.supported = Navigation.ReadSource(self.model, self.config)
    if self.distanceBound and not self.freshDistance and (identity ~= self.model.identity or source ~= self.model.source) then
        self.publicDistance = nil
    end
    self.awaitingSource, self.freshDistance = nil, nil
    if not self.supported or not Native(self) then
        Stop(self)
        return
    end
    self.running = true
    if self.distanceBound then return PaintDistance(self) end
    Paint(self)
    Pace(self)
    -- The engine can retain a readable position from the previous target
    -- until the new projection has made it through a render frame.
    if not self.interval and (not self.model.valid or identity ~= self.model.identity or projection ~= self.projection) then
        Pulse(self)
    end
end

local function Arrived(self, _, isWaypoint)
    if Suite.Public(isWaypoint) and isWaypoint == false and Navigation.tracking == Enum.SuperTrackingType.UserWaypoint then
        if self.config.autoNext or Navigation.travel then Navigation.QueueNext(self) end
        if Navigation.IsSelectedPoint(C_Map.GetUserWaypoint()) and not Navigation.travel and not self.nextPoint then
            Navigation.reached = Navigation.generation
        end
    end
    self.refresh:Request()
end

-- The UI scale or the window size changed: the next placement reads the
-- parent geometry again, and the next sample runs.
local function ScreenChanged(self)
    self.screen.valid, self.settled = false, false
    if not self.interval then RequestSample(self) end
end

local function PublicArrival(self, isWaypoint)
    if self.active then Arrived(self, nil, isWaypoint) end
end

local function Listen(self)
    for _, event in ipairs(STATE_EVENTS) do self.context:Event(event, StateChanged, true) end
    self.context:Event("UI_SCALE_CHANGED", ScreenChanged, true)
    self.context:Event("DISPLAY_SIZE_CHANGED", ScreenChanged, true)
    -- SuperTrackedFrame exposes secure registration only. Its handle's
    -- Unregister indexes the forbidden registry (CallbackRegistry.lua:150).
    -- Subscribe once for the UI session. PublicArrival checks module activity.
    if self.arrivalSubscribed then return end
    local frame = not C_Navigation.GetFrame and NativeFrame()
    if frame and frame.AddDestinationReachedCallback and frame:AddDestinationReachedCallback(PublicArrival, self) then
        self.arrivalSubscribed = true
    else
        self.context:Event("NAVIGATION_DESTINATION_REACHED", Arrived, true)
    end
end

-- Combat inside an instance pauses navigation altogether (owner decision
-- 2026-11-11): the marker is hidden, nothing samples and no ticker runs.
-- The events of a fight are not heard: only the two that end the pause stay
-- registered, and with them what the player does on purpose and what fires
-- once at most (a map pin placed, a route stop reached, the flight map,
-- STAYS). So a fight runs no code of this module. The open world keeps
-- "Show navigation in combat".
local function InstanceCombat(event)
    return NS.InCombat(event) and IsInInstance() == true
end

local function Pause(self)
    self.paused = true
    for control in pairs(self.camera) do self.camera[control] = nil end
    for _, event in ipairs(STATE_EVENTS) do
        if not STAYS[event] then self.context:RemoveEvent(event) end
    end
    self.context:RemoveEvent("UI_SCALE_CHANGED")
    self.context:RemoveEvent("DISPLAY_SIZE_CHANGED")
    self.context:RemoveEvent("UNIT_FLAGS")
    Navigation.PauseMap(self)
    Navigation.PauseGuides(self)
    if self.distanceBound then Stop(self) else Halt(self) end
end

-- The movement events were not heard: the next sample reads the speed, and
-- the screen geometry is read again.
local function Travel(self)
    local taxi = UnitOnTaxi("player")
    local vehicle = UnitInVehicle("player")
    self.traveling = (Public(taxi) and taxi == true) or (Public(vehicle) and vehicle == true)
end

local function ReadMovement(self)
    local moving = IsPlayerMoving()
    self.moving = Public(moving) and moving == true
    Travel(self)
end

-- Control can be lost before the taxi flag changes. The flight changes what
-- the next sample reads, not the destination.
local function TakeOff(self)
    Travel(self)
    if not self.traveling then return end
    self.context:RemoveEvent("UNIT_FLAGS")
    self.settled = false
    Navigation.RefreshMapInput(self, true)
    if self.running then Pace(self) end
end

local function Resume(self, event)
    self.paused = false
    ReadMovement(self)
    self.screen.valid = false
    Listen(self)
    Navigation.ResumeMap(self, event)
    Navigation.RefreshGuides(self)
end

-- Whether a pause consumed the event.
local function Gate(self, event)
    local pause = InstanceCombat(event)
    if pause and not self.paused then Pause(self) end
    if not pause and self.paused then Resume(self, event) end
    return pause
end

StateChanged = function(self, event, unit)
    if GATE[event] and Gate(self, event) then return end
    -- The player's own movement changes what the next sample reads, not the
    -- destination: the source is not read again (a map pin or a quest costs
    -- client tables on every read). Stopping takes one final visual sample.
    if event == "PLAYER_STARTED_MOVING" or event == "PLAYER_STOPPED_MOVING" then
        self.moving, self.settled = event == "PLAYER_STARTED_MOVING", false
        Navigation.RefreshMapInput(self, true)
        if self.running then
            Pace(self)
            if not self.interval then RequestSample(self) end
        end
        if not self.model.incomplete and not self.restorePending then return end
    end
    if event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
        if not Public(unit) or unit ~= "player" then return end
        Travel(self)
        Navigation.RefreshMapInput(self, true)
    elseif event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" or event == "PLAYER_ENTERING_WORLD" then
        ReadMovement(self)
        if event == "PLAYER_CONTROL_LOST" and not self.traveling then
            self.context:Event("UNIT_FLAGS", TakeOff, true, "player")
        else
            self.context:RemoveEvent("UNIT_FLAGS")
        end
        Navigation.RefreshMapInput(self, true)
    end
    if event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS"
        or event == "PLAYER_ENTERING_WORLD" then Navigation.RefreshMap(self) end
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then Navigation.RefreshMapInput(self, nil, event) end
    if event == "ADDON_LOADED" then Navigation.RefreshGuides(self) end
    if event == "USER_WAYPOINT_UPDATED" then self.pendingPin = true end
    if self.distanceBound and (event == "SUPER_TRACKING_CHANGED" or event == "USER_WAYPOINT_UPDATED") then
        self.awaitingSource, self.freshDistance = true, nil
    end
    self.refresh:Request()
end

function Module:Enable()
    if not self.view then
        self.host = Suite.CreateFrame("Frame", nil, UIParent)
        self.host:SetSize(1, 1)
        self.view = Navigation.NewView(self.host)
        self.view.root:SetPoint("CENTER", self.host, "CENTER")
        self.view.root:SetFrameStrata("BACKGROUND")
        self.driver = Suite.CreateFrame("Frame")
        self.driver:SetFrameStrata("BACKGROUND")
        self.driver:SetScript("OnShow", function() Visible(self, true) end)
        self.driver:SetScript("OnHide", function() Visible(self, false) end)
        if self.driver.EnableGamePadStick and C_GamePad.GetDeviceMappedState then
            self.driver:SetScript("OnGamePadStick", function(_, stick, x, y)
                if Public(stick) and stick == "Camera" and Finite(x) and Finite(y) then
                    CameraInput(self, "GamePad", x ~= 0 or y ~= 0)
                end
                return true
            end)
        end
        self.view.root:SetScript("OnEnter", function() if self.config.fadeOnHover then RequestSample(self) end end)
        self.view.root:SetScript("OnLeave", function() if self.config.fadeOnHover then RequestSample(self) end end)
        self.view.root:SetScript("OnMouseUp", function(_, button)
            if button == "RightButton" and self.active and self.config.rightClickClear then Navigation.Clear() end
        end)
        HookCamera(self)
    end
    C_AddOns.LoadAddOn("Blizzard_QuestNavigation")
    self.refresh = self.context:Coalesce(0, RefreshSource)
    self.repaint = self.context:Coalesce(0, Repaint)
    self.paused = false
    ReadMovement(self)
    if self.driver.EnableGamePadStick and C_GamePad.GetDeviceMappedState then
        self.driver:EnableGamePadStick(true)
    end
    Listen(self)
    Navigation.owner = self
    Navigation.RegisterCommand()
    Navigation.EnableLinks()
    Navigation.EnableMap(self)
    Navigation.EnableTaxi(self)
    -- Enabled in the middle of instanced combat (a reload): start paused.
    if InstanceCombat() then Pause(self) end
    Navigation.RefreshGuides(self)
    self:Refresh()
end

function Module:Refresh()
    if not self.view then return end
    Suite.ToolListWindow.Refresh(self)
    self.model.rounded, self.anchor = nil, nil
    if not self.distanceBound then self.host:SetParent(self.config.showWithHiddenUI and WorldFrame or UIParent) end
    self.screenAnchored, self.screen.valid, self.projectionX = false, false, nil
    self.driver:SetParent(self.config.showWithHiddenUI and WorldFrame or UIParent)
    self.visible = self.driver:IsVisible() == true
    Navigation.Style(self.view, self.config)
    if self.view.root.EnableMouseMotion then self.view.root:EnableMouseMotion(self.config.fadeOnHover) end
    Navigation.RefreshMap(self)
    Navigation.RefreshGuides(self)
    self.settled = false
    RefreshSource(self)
end

function Module:Disable()
    -- Release cancels the queued advances, but the module is reused on enable.
    self.nextPoint, self.nextGeneration, self.nextTravelGeneration = nil, nil, nil
    Suite.ToolListWindow.Close(self)
    Navigation.SetQuests(nil)
    self.paused = false
    for control in pairs(self.camera) do self.camera[control] = nil end
    if self.driver.EnableGamePadStick then self.driver:EnableGamePadStick(false) end
    Stop(self)
    Navigation.DisableMap(self)
    Navigation.DisableTaxi(self)
    Navigation.DisableGuides(self)
    if Navigation.DisableSleepingBag then Navigation.DisableSleepingBag() end
    Navigation.owner = nil
    Navigation.UnregisterCommand()
end

Suite.Install("navigation", Module)
