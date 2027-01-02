local _, P = ...
local NS, S = P.NS, P.Suite
if not NS.Client.isForever then return end
local Flight, Journey = P.FlightTimerData, P.FlightJourney
local IN_COMBAT = { inCombat = true }
local ID, M = "flightTimer", { routes = {}, nodes = {} }
-- A chosen destination belongs to the next takeoff only this long; a choice
-- the flight master refused never starts a flight.
local REQUEST_WINDOW = 5
local LANDING_ESTIMATE_GRACE = 10
-- displayStyle (MSUF_Suite/Core/Catalog/QualityOfLifeDetails.lua): the card,
-- one slim Timer bar or a travel card with a timed route.
local BAR = 2
-- The Timer bar's spacing: text and bar insets, the padding above and below,
-- the gap between the text and the bar, and the fill the Edit Mode preview
-- shows.
local TEXT_INSET, BAR_INSET, BAR_PAD, BAR_GAP, PREVIEW_FILL = 10, 4, 7, 5, .6
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
-- The route line under a node's tooltip (setting routePreview).
local function AddRoute(self, index)
    local node = S.Finite(index) and self.nodes[index]
    local route = node and node.reachable and self.active and self.config.routePreview and self.routes[index]
    if route and not NS.Safety.IsForbidden(GameTooltip) then
        local estimate, approximate = Flight.Estimate(self, route)
        local line = route.key
        if estimate then
            line = string.format("%s (%s%d:%02d)", line, approximate and "~" or "",
                math.floor(estimate / 60), math.floor(estimate % 60))
            local clock = self.config.arrivalClock
            if clock == 2 then
                line = line .. " · " .. S.Text("Arrival ~%s"):format(date("%H:%M", time() + math.floor(estimate)))
            elseif clock == 3 then
                local h, m = GetGameTime()
                if S.Finite(h) and S.Finite(m) then
                    local minutes = (h * 60 + m + math.floor(estimate / 60)) % 1440
                    line = line .. " · " .. S.Text("Arrival ~%s"):format(("%02d:%02d"):format(math.floor(minutes / 60), minutes % 60))
                end
            end
        end
        GameTooltip:AddLine(line, 1, .85, .4, true)
        GameTooltip:Show()
    end
end

-- A FlightMapFrame node (Blizzard_FlightMap, FM_FlightPathDataProvider.lua
-- OnMouseEnter) fills the shared tooltip and then shows it, so the tooltip's
-- OnShow is where the line joins it: its owner is the pin, its slotIndex the
-- number TakeTaxiNode takes. Only a reachable node leads anywhere. A TaxiFrame
-- node does the same with its ID, unless its global handler is hooked (Enable).
local FLIGHT_PIN = "FlightMap_FlightPointPinTemplate"
local function NodeShown(self, tooltip)
    if not self.mapOpen or not self.active or not self.config.routePreview then return end
    local owner = tooltip:GetOwner()
    if not owner or NS.Safety.IsForbidden(owner) then return end
    if not TaxiNodeOnButtonEnter and owner:GetParent() == TaxiRouteMap then
        local index = owner:GetID()
        if S.Finite(index) then AddRoute(self, index) end
        return
    end
    if owner.pinTemplate ~= FLIGHT_PIN or owner.isMapLayerTransition then return end
    local data = owner.taxiNodeData
    if type(data) == "table" and data.state == Enum.FlightPathState.Reachable and S.Finite(data.slotIndex) then
        AddRoute(self, data.slotIndex)
    end
end

local LABELS = { "title", "route", "time", "status", "landText" }

local function Create(self, parent)
    if self.host then return end
    local host = S.CreateFrame("Frame", nil, parent or UIParent)
    host.background = S.CreateTexture(host, nil, "BACKGROUND")
    host.background:SetAllPoints()
    host.title = S.CreateFontString(host, nil, "OVERLAY")
    host.title:SetJustifyH("LEFT")
    host.title:SetWordWrap(true)
    host.title:SetMaxLines(2)
    host.route = S.CreateFontString(host, nil, "OVERLAY")
    host.route:SetJustifyH("LEFT")
    host.route:SetWordWrap(true)
    host.route:SetMaxLines(2)
    host.time = S.CreateFontString(host, nil, "OVERLAY")
    host.time:SetJustifyH("LEFT")
    host.time:SetWordWrap(false)
    host.status = S.CreateFontString(host, nil, "OVERLAY")
    host.status:SetJustifyH("LEFT")
    host.status:SetWordWrap(true)
    host.land = S.CreateFrame("Button", nil, host)
    local fill = S.CreateTexture(host.land, nil, "BACKGROUND")
    host.landFill = fill
    fill:SetAllPoints()
    fill:SetColorTexture(.16, .19, .23, .9)
    local highlight = S.CreateTexture(host.land, nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, .08)
    host.landText = S.CreateFontString(host.land, nil, "OVERLAY")
    host.landText:SetPoint("LEFT", 6, 0)
    host.landText:SetPoint("RIGHT", -6, 0)
    host.landText:SetJustifyH("CENTER")
    host.landText:SetWordWrap(true)
    host.land:SetScript("OnClick", function()
        local taxi = UnitOnTaxi("player")
        if self.active and not self.earlyLanding and not S.editMode and S.Public(taxi) and taxi
            and Journey.CanLand(self) then
            TaxiRequestEarlyLanding()
        end
    end)
    self.duration = C_DurationUtil.CreateDuration()
    self.binding = C_DurationUtil.CreateDurationTextBinding()
    self.binding:SetFontString(host.time)
    self.binding:SetEnabled(false)
    -- The client's seconds formatter writes the units in the player's language.
    local formatter = C_StringUtil.CreateSecondsFormatter()
    formatter:SetDesiredUnitCount(2)
    formatter:SetMinInterval(Enum.SecondsFormatterInterval.Seconds)
    formatter:SetDefaultAbbreviation(Enum.SecondsFormatterAbbreviation.OneLetter)
    self.formatter = formatter
    -- The countdown's formatter of the chosen layout (Layout).
    self.countdownFormatter = formatter
    self.binding:SetFormatter(formatter)
    self.binding:SetExpiredText(S.Text("Arriving"))
    self.binding:SetUpdateInterval(1)
    self.host = host
end

-- The Timer bar, made the first time it is chosen: a StatusBar the client
-- fills from the countdown's own duration (StatusBar:SetTimerDuration, Retail
-- and Forever), so no Lua runs while it fills; a dark track behind it and a
-- spark on the fill's edge, anchored to the fill texture so the client moves
-- it with the fill.
local function CreateBar(self)
    local host = self.host
    if host.bar then return end
    local bar = S.CreateFrame("StatusBar", nil, host)
    bar.track = S.CreateTexture(bar, nil, "BACKGROUND")
    bar.track:SetAllPoints()
    bar.spark = S.CreateTexture(bar, nil, "OVERLAY")
    bar.spark:SetTexture(SPARK)
    bar.spark:SetBlendMode("ADD")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    -- The optional glass sheen is clipped to the same shape as the panel.
    host.sheen = S.CreateTexture(host, nil, "BACKGROUND", nil, 1)
    host.sheen:SetAllPoints()
    host.sheen:SetColorTexture(1, 1, 1, 1)
    host.bar = bar
    self.barDuration = C_DurationUtil.CreateDuration()
    -- A new bar has no fill yet: the next update paints it (PaintBar).
    self.barKey = false
end

-- The Timer bar shows the time left as a clock (1:42), with the breakpoint
-- the battle resurrection timer and the cooldown manager's countdowns use.
local function ClockFormatter(self, approximate)
    local key = approximate and "approximateClockFormatter" or "clockFormatter"
    if self[key] then return self[key] end
    local down = Enum.NumericRuleFormatRounding.Down
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:SetBreakpoints({ { threshold = 0, format = approximate and "~%d:%02d" or "%d:%02d", rounding = down,
        components = { { div = 60, rounding = down }, { mod = 60, rounding = down } } } })
    self[key] = formatter
    return formatter
end

local function SetCountdownFormatter(self, approximate)
    local formatter = self.barStyle and ClockFormatter(self, approximate) or self.formatter
    if self.countdownFormatter == formatter then return end
    self.countdownFormatter = formatter
    self.binding:SetFormatter(formatter)
    return true
end

-- Texture, look, height and spark of the Timer bar. A running fill keeps
-- its timer; the spark shows while the fill moves or holds the preview. The
-- clock and text are styled independently of the fill.
local function StyleBar(self)
    local c, bar, look = self.config, self.host.bar, self.look
    Journey.Paint(bar.track, c.trackTexture, c.trackColor ~= "" and c.trackColor or look.track,
        c.trackOpacity < 0 and look.trackAlpha or c.trackOpacity)
    bar.spark:SetVertexColor(S.RGB(c.sparkColor ~= "" and c.sparkColor or look.spark))
    local inherited = S.ResolveTexture("MSUF Lucent", NS.MSUFMedia.barTexture)
    bar:SetStatusBarTexture(S.ResolveTexture(c.barTexture, inherited))
    local fill = self.journey and (c.journeyBarColor ~= "" and c.journeyBarColor or look.fill) or c.barColor
    local r, g, b = S.RGB(fill)
    bar:SetStatusBarColor(r, g, b, c.barOpacity / 100)
    bar:SetHeight(c.barHeight)
    S.QoLShapeBar("hud", bar, bar:GetStatusBarTexture(), bar.track)
    bar.spark:ClearAllPoints()
    bar.spark:SetPoint("CENTER", bar:GetStatusBarTexture(), "RIGHT", 0, 0)
    bar.spark:SetSize(math.max(8, c.barHeight * 2.5), math.max(10, c.barHeight * 3))
    bar.spark:SetShown(c.barSpark == true and self.barMoving == true)
end

-- The fill of the Timer bar: the countdown's span from takeoff to arrival
-- (finish, length), run by the client; otherwise a still value (the Edit Mode
-- sample, else empty), as the dungeon cast stack shows an untimed cast. It is
-- written again only when it changed.
local function PaintBar(self, finish, length, sample)
    local bar = self.barStyle and self.host.bar
    if not bar then return end
    local key = finish or sample or 0
    if self.barKey == key and self.barLength == length then return end
    self.barKey, self.barLength = key, length
    if finish then
        self.barDuration:SetTimeFromEnd(finish, length)
        bar:SetTimerDuration(self.barDuration, Enum.StatusBarInterpolation.Immediate,
            Enum.StatusBarTimerDirection.ElapsedTime)
    else
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(sample or 0)
    end
    self.barMoving = (finish or sample) ~= nil
    bar.spark:SetShown(self.config.barSpark == true and self.barMoving)
end

-- Where the display stands. In the experience bar's place (slot: its host,
-- S.ExperienceBarSlot) it takes that bar's scale and is anchored to its
-- corners, so it follows the bar's position and size; the bar draws nothing
-- meanwhile (S.CoverExperienceBar) and is handed back with slot nil.
-- Otherwise it stands at its own position and scale. Both functions come
-- from ExperienceBarSlot.lua, which this addon loads before this file.
local function Place(self, slot)
    local c, host = self.config, self.host
    if (slot ~= nil) ~= (self.slot ~= nil) then S.CoverExperienceBar(slot ~= nil) end
    self.slot = slot
    host:ClearAllPoints()
    if slot then
        if host.suiteAnchorParent then S.MoverParent(host) end
        host:SetScale(slot:GetScale())
        host:SetPoint("TOPLEFT", slot, "TOPLEFT")
        host:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT")
    else
        host:SetScale(c.scale / 100)
        local target = self.active and c.frameAnchor
        local parent = (target or "") ~= "" and S.MoverParent(host, target, "CENTER") or UIParent
        host:SetPoint("CENTER", parent, "CENTER", c.x, c.y)
    end
end

-- The experience bar to stand in for: only the Timer bar takes its place,
-- only while flying (replaceXPBar) and never in Edit Mode, where the display
-- is placed on its own. Nil without a shown MSUF experience bar.
local function Slot(self, visible, taxi)
    if not (visible and taxi and self.config.displayStyle == BAR and self.config.replaceXPBar) or S.editMode then return nil end
    return S.ExperienceBarSlot(S.ExperienceSlotChanged)
end

local function StyleText(self)
    local c, host, look = self.config, self.host, self.look
    local font = S.ResolveFont(c.font) or S.GlobalFontPath()
    local color
    if c.classColor then
        local _, class = UnitClass("player")
        color = S.Public(class) and RAID_CLASS_COLORS[class]
    end
    self.timerFont = font
    self.timerSize = c.timerFontSize > 0 and math.max(8, c.timerFontSize) or NS.FlightTimerAuto(c, "timerFontSize")
    for i = 1, #LABELS do
        local label = host[LABELS[i]]
        local size = label == host.time and self.timerSize or c.fontSize
        if self.journey and label == host.title then size = math.floor(c.fontSize * 1.48) end
        S.QoLStyleText(label, c, font, size)
        local primary = label == host.title or label == host.time
        if color and (primary or not self.barStyle and c.secondaryTextColor == "") then
            label:SetTextColor(color.r, color.g, color.b)
        elseif primary then
            local chosen = label == host.title and c.textColor or c.timerColor
            label:SetTextColor(S.RGB(chosen ~= "" and chosen or label == host.title and look.text or look.time))
        elseif not self.barStyle or self.journey and label ~= host.landText then
            label:SetTextColor(S.RGB(c.secondaryTextColor ~= "" and c.secondaryTextColor or look.muted))
        end
    end
    return font
end

-- Font/style choices are applied only on Enable and Refresh; taxi events
-- arrange the text only when the displayed route or flight state changes.
local function StyleDisplay(self)
    local c, host = self.config, self.host
    local look = NS.FlightTimerLook(c)
    local journey = look.fill and look
    if self.journey and not journey then
        Journey.Clear(self)
        host.bar.spark:SetTexture(SPARK)
        host.bar.spark:SetTexCoord(0, 1, 0, 1)
        host.bar.spark:SetBlendMode("ADD")
        host.landText:SetJustifyH("CENTER")
        host.route:SetWordWrap(true)
    end
    self.look, self.journey = look, journey
    local bar = c.displayStyle == BAR or journey ~= nil
    if bar then CreateBar(self) end
    self.barStyle = bar
    Journey.Panel(self, look)
    local font = StyleText(self)
    -- The bar's one line: the destination, cut where the time begins.
    host.title:SetWordWrap(not bar)
    host.title:SetMaxLines(bar and 1 or 2)
    host.time:SetJustifyH(bar and "RIGHT" or "LEFT")
    host.landText:SetText(S.Text("Land at next stop"))
    if bar then
        host.bar:Show()
        StyleBar(self)
        if journey then Journey.Style(self, font) end
    elseif host.bar then
        host.bar:Hide()
    end
end

local function Layout(self)
    Place(self, self.slot)
    StyleDisplay(self)
end

-- Leave room for the destination and an approximate clock. A short XP slot
-- can constrain an enlarged clock. Returning to the free bar restores its
-- configured size without touching the profile or the countdown binding.
local function FitClock(self, height)
    local c = self.config
    if c.timerFontSize <= 0 then return end
    local width, size = c.width, c.timerFontSize
    if self.slot then width = self.slot:GetWidth() end
    if S.Finite(width) then size = math.min(size, (width - 2 * TEXT_INSET - 6 - 3 * c.fontSize) / 4) end
    if height then size = math.min(size, height - c.barHeight - 3) end
    size = math.max(8, math.floor(size))
    if size == self.timerSize then return end
    self.timerSize = size
    S.QoLStyleText(self.host.time, c, self.timerFont, size)
end

-- The Timer bar: the destination at the left and the time at the right on
-- one line, the bar across the width below them. Heights come from the font
-- size, not from measured text; in the experience bar's slot (whose corners
-- size the display) the line and the bar are centered in its height.
local function ArrangeBar(self)
    local c, host = self.config, self.host
    host.route:Hide()
    host.status:Hide()
    host.land:Hide()
    local height = self.slot and self.slot:GetHeight()
    if not S.Finite(height) then height = nil end
    FitClock(self, height)
    local line = math.max(c.fontSize, self.timerSize)
    local gap = height and math.max(1, math.min(BAR_GAP, height - line - c.barHeight - 2)) or BAR_GAP
    local content = line + gap + c.barHeight
    height = height or content + BAR_PAD * 2
    if not self.slot then host:SetSize(c.width, height) end
    local top = math.max(1, math.floor((height - content) / 2))
    host.time:ClearAllPoints()
    host.time:SetWidth(0)
    local clockOffset = math.floor((line - self.timerSize) / 2)
    host.time:SetPoint("TOPRIGHT", -TEXT_INSET, -top - clockOffset)
    host.title:ClearAllPoints()
    host.title:SetWidth(0)
    local offset = math.floor((line - c.fontSize) / 2)
    host.title:SetPoint("TOPLEFT", TEXT_INSET, -top - offset)
    host.title:SetPoint("TOPRIGHT", host.time, "TOPLEFT", -6, clockOffset - offset)
    host.bar:ClearAllPoints()
    host.bar:SetPoint("TOPLEFT", BAR_INSET, -(top + line + gap))
    host.bar:SetPoint("TOPRIGHT", -BAR_INSET, -(top + line + gap))
end

-- Only real intermediate stops get a second route line. Reserve measured text
-- heights before the timer/footer so large fonts and narrow widths cannot overlap.
local function Arrange(self, sample)
    Journey.Frame(self)
    if self.journey then return Journey.Arrange(self, sample) end
    if self.barStyle then return ArrangeBar(self) end
    local c, host, route = self.config, self.host, self.current
    host.status:Show()
    host.land:Show()
    host.title:ClearAllPoints()
    host.title:SetPoint("TOPLEFT", 10, -8)
    host.title:SetWidth(c.width - 20)
    local y = 8 + host.title:GetStringHeight() + 6
    local stops = c.showStops and (route and #route.names > 2 or S.editMode and not route)
    host.route:SetShown(stops == true)
    if stops then
        host.route:ClearAllPoints()
        host.route:SetPoint("TOPLEFT", 10, -y)
        host.route:SetWidth(c.width - 20)
        y = y + host.route:GetStringHeight() + 6
    end
    host.time:ClearAllPoints()
    host.time:SetPoint("TOPLEFT", 10, -y)
    host.time:SetWidth(c.width - 20)
    y = y + (c.timerFontSize > 0 and self.timerSize or math.ceil(c.fontSize * 1.5)) + 4
    host.status:ClearAllPoints()
    host.status:SetPoint("TOPLEFT", 10, -y)
    host.status:SetWidth(c.width - 20)
    y = y + host.status:GetStringHeight() + 8
    host.land:ClearAllPoints()
    host.land:SetPoint("TOPLEFT", 10, -y)
    host.land:SetWidth(c.width - 20)
    local height = host.landText:GetStringHeight() + 10
    host.land:SetSize(c.width - 20, height)
    host:SetSize(c.width, y + height + 8)
end

-- The options canvas owns this display. It uses the game's layouts without taking an
-- experience-bar slot, starting a countdown or requesting a landing.
function S.DrawFlightTimerPreview(parent, config, route, learning, slot)
    local sample = parent.suiteFlightTimerSample
    if not sample then
        sample = {}
        parent.suiteFlightTimerSample = sample
        Create(sample, parent)
        sample.host.land:EnableMouse(false)
        sample.host.land:SetScript("OnClick", nil)
    end
    sample.config, sample.current, sample.previewSeconds = config, route, nil
    sample.slot = slot
    StyleDisplay(sample)
    local host = sample.host
    host.title:SetText(sample.barStyle and route.destination or route.names[1] .. " > " .. route.destination)
    host.route:SetText(table.concat(route.names, " > ", 2, #route.names - 1))
    host.time:SetText(learning and "0:42" or "1:42")
    host.status:SetText(S.Text(learning and "Learning flight time" or "Remaining time"))
    host.land:SetEnabled(false)
    host.landText:SetAlpha(.45)
    PaintBar(sample, nil, nil, not learning and PREVIEW_FILL or nil)
    Arrange(sample, not learning and PREVIEW_FILL or nil)
    host:SetShown(not config.hideDisplay)
    return host
end

-- Sample clock only. The live journey, landing button and XP-bar owner are
-- never involved in a fitting-room flight.
function S.TickFlightTimerPreview(parent, elapsed)
    local sample = parent.suiteFlightTimerSample
    local seconds = 102 - math.floor(elapsed) % 102
    if seconds == sample.previewSeconds then return end
    sample.previewSeconds = seconds
    sample.host.time:SetFormattedText("%d:%02d", math.floor(seconds / 60), seconds % 60)
    PaintBar(sample, nil, nil, 1 - seconds / 255)
end

local function Elapsed(self)
    if not self.active or not self.departed or not self.paintedVisible then return end
    local seconds = math.max(0, math.floor(GetTime() - self.departed))
    if seconds == self.elapsedSecond then return end
    self.elapsedSecond = seconds
    self.host.time:SetFormattedText("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function StopElapsed(self)
    if self.elapsedTicker then
        self.elapsedTicker:Cancel()
        self.elapsedTicker = nil
    end
    if self.elapsedClock then
        self.elapsedClock = nil
        self.binding:SetEnabled(false)
        -- The countdown's own format again.
        self.binding:SetFormatter(self.countdownFormatter)
    end
    self.elapsedSecond = nil
end

-- The elapsed time of a flight without an estimate. Where the client can
-- write the clock (S.ElapsedClock) the binding that shows the countdown shows
-- the time since departure instead, and nothing runs per second; otherwise a
-- 1 s ticker paints it. (From an hour on the client's clock reads h:mm:ss
-- where the ticker's reads minutes; no flight lasts that long.)
local function StartElapsed(self)
    local format = S.ElapsedClock()
    if not format then
        Elapsed(self)
        self.elapsedTicker = self.context:Ticker(1, Elapsed)
        return
    end
    self.elapsedClock = true
    self.binding:SetTextFormat("{}", format)
    self.duration:SetTimeFromStart(self.departed, S.CLOCK_SPAN)
    self.binding:SetDuration(self.duration)
    self.binding:SetEnabled(true)
    self.binding:UpdateFontString()
end

local function ApproximateTimeExpired(self)
    self:TaxiState()
end

local function StopCountdown(self)
    if not self.countdownStart then return end
    if self.countdownApproximate then self.context:Cancel(ApproximateTimeExpired) end
    self.countdownStart, self.countdownDuration, self.countdownApproximate = nil, nil, nil
    self.binding:SetEnabled(false)
end

local function StartCountdown(self, finish, estimate, remaining)
    local approximate = remaining ~= nil
    local reformat = SetCountdownFormatter(self, approximate)
    if self.countdownStart ~= self.departed or self.countdownDuration ~= estimate
        or self.countdownApproximate ~= approximate then
        StopCountdown(self)
        self.duration:SetTimeFromEnd(finish, estimate)
        self.binding:SetDuration(self.duration)
        self.binding:SetEnabled(true)
        self.countdownStart, self.countdownDuration, self.countdownApproximate = self.departed, estimate, approximate
        if approximate then self.context:After(remaining, ApproximateTimeExpired) end
        reformat = true
    end
    if reformat then self.binding:UpdateFontString() end
end

-- UNIT_FLAGS and the control events fire for much more than flights; the
-- display is drawn again only when what it shows changed (force: settings).
local function Update(self, taxi, force)
    if not self.active then return end
    local visible = not self.config.hideDisplay and (taxi or S.editMode)
    if not force and visible == self.paintedVisible and taxi == self.paintedTaxi
        and self.current == self.paintedRoute and self.departed == self.paintedDeparted then
        return
    end
    self.paintedVisible, self.paintedTaxi = visible, taxi
    self.paintedRoute, self.paintedDeparted = self.current, self.departed
    Place(self, Slot(self, visible, taxi))
    self.host:SetShown(visible)
    self.host.land:SetEnabled(taxi and not self.earlyLanding and not S.editMode)
    self.host.landText:SetAlpha(taxi and not self.earlyLanding and not S.editMode and 1 or .45)
    StopElapsed(self)
    if not visible then
        self.plannedStop = nil
        Journey.Cancel(self)
        StopCountdown(self)
        SetCountdownFormatter(self)
        PaintBar(self)
        return
    end
    local route = self.current
    -- The Timer bar names only the destination.
    local title = route and (self.barStyle and route.destination or route.names[1] .. " > " .. route.destination)
        or S.Text(S.editMode and "Flight route preview" or self.earlyLanding and "Land at next stop" or "Flight route unavailable")
    self.host.title:SetText(title)
    self.host.route:SetText(route and #route.names > 2 and table.concat(route.names, " > ", 2, #route.names - 1)
        or S.editMode and S.Text("Select a destination at the flight master.") or "")
    local estimate, approximate = Flight.Estimate(self, route)
    local finish = estimate and self.departed and self.departed + estimate
    local remaining = approximate == true and finish and finish - GetTime() or nil
    if finish and (not remaining or remaining > 0) then
        StartCountdown(self, finish, estimate, remaining)
        PaintBar(self, finish, estimate)
        self.host.status:SetText(S.Text((self.earlyLanding or approximate) and "Estimated time" or "Remaining time"))
    else
        StopCountdown(self)
        SetCountdownFormatter(self)
        PaintBar(self, nil, nil, S.editMode and not taxi and PREVIEW_FILL or nil)
        local learning = route and not estimate and not self.earlyLanding and not self.resumed
        self.host.status:SetText(S.Text(learning and "Learning flight time" or "Elapsed time"))
        if taxi and self.departed then
            StartElapsed(self)
        else
            self.host.time:SetText("0:00")
            self.host.status:SetText(S.Text("Estimated time"))
        end
    end
    Arrange(self, S.editMode and not taxi and PREVIEW_FILL or nil)
end

-- The experience bar showed or hid (ExperienceBarSlot.lua): a shown Timer
-- bar that may stand in for it places itself again, and hands back a bar that
-- hid (the level cap, switched off).
function S.ExperienceSlotChanged()
    local self = M
    if self.active and self.host and self.paintedVisible and self.config.displayStyle == BAR and self.config.replaceXPBar then
        Update(self, self.paintedTaxi, true)
    end
end

local function ExpireLandingEstimate(self)
    -- If the taxi is still flying, the original landing guess may have
    -- missed the server's cutoff. Fall back to elapsed time.
    self.current, self.landingDeadline = nil, nil
    self:TaxiState()
end

local function Forget(self)
    self.plannedStop, self.interrupted = nil, nil
    if self.landingDeadline then self.context:Cancel(ExpireLandingEstimate) end
    if self.onTaxi or self.resume then self.context:RemoveEvent("PLAYER_LOGOUT") end
    self.departed, self.current, self.earlyLanding, self.requested, self.onTaxi = nil, nil, nil, nil, nil
    self.resume, self.resumed, self.landingDeadline = nil, nil, nil
end

local function WatchFlags(self)
    self.context:Event("UNIT_FLAGS", self.TaxiState, nil, "player")
end

local function ExpireRequest(self)
    if self.resume then
        self:TaxiState()
        if self.resume then
            self.resume = nil
            self.context:RemoveEvent("PLAYER_LOGOUT")
            self:TaxiState()
        end
    end
    -- A matching control loss already started the trip. The taxi flag may lag.
    if self.departed then return end
    if self.requested then
        Forget(self)
        Update(self, false)
    end
    if not self.mapOpen then self.context:RemoveEvent("UNIT_FLAGS") end
end

local function BeginFlight(self)
    self.onTaxi = true
    self.context:Cancel(ExpireRequest)
    self.context:Event("PLAYER_LOGOUT", Flight.Save, IN_COMBAT)
    WatchFlags(self)
end

local function MapOpened(self, _, system)
    self.mapOpen = true
    WatchFlags(self)
    Flight.ReadRoutes(self, system)
end

local function MapClosed(self)
    self.mapOpen = nil
    -- A taxi selection can close the map and change UNIT_FLAGS before the
    -- TakeTaxiNode post-hook runs. Keep observing until that call returns.
    if not self.onTaxi and not self.requested then self.context:After(0, ExpireRequest) end
end

local function Fresh(self, now)
    return self.requested ~= nil and now - self.requested <= REQUEST_WINDOW
end

-- Only a whole journey on a known route teaches its time.
local function Land(self, now)
    local elapsed = now - self.departed
    if self.current and self.onTaxi and not self.earlyLanding and not self.resumed and not self.interrupted and elapsed > 3 then
        local times = self.timings
        if not times[self.current.key] then
            local count = 0
            for _ in pairs(times) do count = count + 1 end
            if count >= 200 then
                for key in pairs(times) do
                    times[key] = nil
                    break
                end
            end
        end
        times[self.current.key] = elapsed
    end
    Forget(self)
end

-- Control can be lost before the taxi flag appears. Sample the flag once per
-- event and read the clock only when starting or ending a flight.
function M:TaxiState(event)
    if self.departed and event == "PLAYER_ENTERING_WORLD" then self.interrupted = true end
    local taxi = UnitOnTaxi("player")
    if not S.Public(taxi) then
        if not event then Update(self, false, true) end
        return
    end
    if taxi then
        if self.onTaxi and event then return end
        if not self.departed then
            if self.resume and not NS.loginKind then
                Update(self, false, not event)
                return
            end
            local now = GetTime()
            if not Flight.Restore(self, now) then
                if not Fresh(self, now) then self.current = nil end
                self.departed = now
            elseif self.landingDeadline then
                self.context:After(self.landingDeadline - now, ExpireLandingEstimate)
            end
        end
        if not self.onTaxi then BeginFlight(self) end
    elseif self.departed then
        -- Control lost after a choice ends only with the taxi flag or control again.
        if self.onTaxi or event == "PLAYER_CONTROL_GAINED" then
            Land(self, GetTime())
            self.context:Cancel(ExpireRequest)
            if not self.mapOpen then self.context:RemoveEvent("UNIT_FLAGS") end
        end
    elseif event == "PLAYER_CONTROL_LOST" and self.requested then
        local now = GetTime()
        if Fresh(self, now) then self.departed = now end
    end
    -- A direct call follows a configuration or button-state change.
    Update(self, taxi == true, not event)
end

local function Takeoff(self, index)
    local taxi = UnitOnTaxi("player")
    taxi = S.Public(taxi) and taxi == true
    local now = GetTime()
    -- A flag event inside TakeTaxiNode may have observed takeoff already.
    local observed = taxi and self.onTaxi and not self.current and self.departed
    Forget(self)
    self.current = S.Finite(index) and self.routes[index] or nil
    if taxi then
        self.departed = observed and now - observed <= REQUEST_WINDOW and observed or now
        BeginFlight(self)
    else
        WatchFlags(self)
        self.requested = now
        self.context:After(REQUEST_WINDOW, ExpireRequest)
    end
    Update(self, taxi)
end

-- Learned times are runtime state of the active profile (S.ModuleState),
-- never exported or offered as settings.
local function ModuleState()
    local state = S.ModuleState(ID)
    if type(state.timings) ~= "table" then state.timings = {} end
    return state
end

function M:Enable()
    self.state = ModuleState()
    self.timings = self.state.timings
    self.resume = Flight.TakeSnapshot(self.state)
    if self.resume then
        self.context:Event("PLAYER_LOGOUT", Flight.Save, IN_COMBAT)
        WatchFlags(self)
        self.context:After(REQUEST_WINDOW, ExpireRequest)
    end
    if not self.hooked then
        hooksecurefunc("TakeTaxiNode", function(index)
            if self.active then Takeoff(self, index) end
        end)
        hooksecurefunc(C_SummonInfo, "ConfirmSummon", function()
            if self.onTaxi then self.interrupted = true end
        end)
        hooksecurefunc("TaxiRequestEarlyLanding", function()
            if not self.active or self.earlyLanding then return end
            local taxi = UnitOnTaxi("player")
            if S.Public(taxi) and taxi then
                local landing = self.departed and Flight.EarlyLandingRoute(self)
                if landing and landing ~= self.current and S.Finite(landing.estimate) then
                    self.landingDeadline = self.departed + landing.estimate + LANDING_ESTIMATE_GRACE
                    self.context:After(math.max(0, self.landingDeadline - GetTime()), ExpireLandingEstimate)
                end
                self.earlyLanding, self.plannedStop = true, nil
                self.current = landing
                self:TaxiState()
            end
        end)
        -- Forever 1.60.2 replaced the global with a method of each button.
        if TaxiNodeOnButtonEnter then
            hooksecurefunc("TaxiNodeOnButtonEnter", function(button) AddRoute(self, button:GetID()) end)
        end
        GameTooltip:HookScript("OnShow", function(tooltip) NodeShown(self, tooltip) end)
        self.hooked = true
    end
    self.context:Event("TAXIMAP_OPENED", MapOpened, IN_COMBAT)
    self.context:Event("TAXIMAP_CLOSED", MapClosed, IN_COMBAT)
    self.context:Event("PLAYER_CONTROL_LOST", self.TaxiState, IN_COMBAT)
    self.context:Event("PLAYER_CONTROL_GAINED", self.TaxiState, IN_COMBAT)
    self.context:Event("PLAYER_ENTERING_WORLD", self.TaxiState, IN_COMBAT)
    Create(self)
    Layout(self)
    self:TaxiState()
end
-- The controller registers the movers after Enable and Refresh (S.RefreshEditMover).
function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "flight", { label = "Flight route timer", order = 651, getFrame = function() return self.host end,
        xKey = "x", yKey = "y", sizeKeys = { "width", "scale" }, point = function() return "CENTER" end })
end
function M:Refresh()
    local state = ModuleState()
    -- A profile switch mid-flight must not teach the new profile this trip.
    if self.state ~= state or self.timings ~= state.timings then Forget(self) end
    self.state, self.timings = state, state.timings
    Create(self)
    Layout(self)
    self:TaxiState()
end
function M:Disable()
    Journey.Cancel(self)
    StopElapsed(self)
    Forget(self)
    self.mapOpen = nil
    self.context:Cancel(ExpireRequest)
    self.context:RemoveEvent("UNIT_FLAGS")
    wipe(self.routes)
    self.paintedVisible = nil
    if self.host then
        StopCountdown(self)
        -- The experience bar comes back.
        Place(self, nil)
        self.host:Hide()
    end
end
S.Install(ID, M)
