local _, P = ...
if not P.NS.Client.isForever then return end
local S, Flight = P.Suite, P.FlightTimerData
local Journey = {}
P.FlightJourney = Journey

-- The panel and the empty track are independent layers. Tint a white texture
-- for a solid color too, so switching media never retains the old tint.
local WHITE = "Interface\\Buttons\\WHITE8X8"
function Journey.Paint(region, texture, color, opacity)
    region:SetTexture(S.ResolveTexture(texture, WHITE))
    local r, g, b = S.RGB(color)
    region:SetVertexColor(r, g, b, opacity / 100)
end

function Journey.Panel(self, look)
    local c, host = self.config, self.host
    local opacity = c.backgroundOpacity < 0 and look.panelAlpha or c.backgroundOpacity
    Journey.Paint(host.background, c.backgroundTexture, c.backgroundColor ~= "" and c.backgroundColor or look.panel, opacity)
    if host.sheen then
        host.sheen:SetShown(look.sheen ~= nil and opacity > 0)
        if look.sheen and opacity > 0 then
            local strength = look.sheen * opacity / look.panelAlpha
            host.sheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, strength))
        end
    end
    local mask
    self.panelShape, mask = S.QoLShapePanel("hud", host, host.background, host.sheen)
    P.NS.PaintSurfaceGradient(host, host.background, c, opacity / 100, mask)
end

-- A square preset can have a contrasting top trim. An explicit color paints
-- every side. Shaped HUD panels use the same one- or two-pixel outline.
function Journey.Frame(self)
    local host, c, look = self.host, self.config, self.look
    local size = c.borderSize < 0 and (look.border and 1 or 0) or c.borderSize
    if size == 0 or c.borderOpacity == 0 then
        if host.edges then
            S.QoLSwapLines(host.edges, nil)
            S.PlaceEdges(host.edges, host, 0)
        end
        return
    end
    if not host.edges then
        host.edges = {}
        for i = 1, 4 do host.edges[i] = S.CreateTexture(host, nil, "BORDER") end
    end
    local scale = host:GetEffectiveScale()
    local width = S.Finite(scale) and scale > 0 and size / scale or size
    local r, g, b = S.RGB(c.borderColor ~= "" and c.borderColor or look.border or "9f8960")
    local alpha = c.borderOpacity / 100
    S.PlaceEdges(host.edges, host, width, r, g, b, alpha)
    S.QoLSwapLines(host.edges, S.QoLRing(host, self.panelShape, host.edges, size), r, g, b, alpha)
    if look.trim and c.borderColor == "" then
        r, g, b = S.RGB(look.trim)
        host.edges[1]:SetColorTexture(r, g, b, c.borderOpacity == 86 and .88 or alpha)
    end
end

local TAXI = "Interface\\TaxiFrame\\UI-Taxi-Icon-White"
local GEM = "Interface\\AddOns\\MSUF_Suite\\Media\\WayfarerCompass.tga"

local function Marker(icon, classic, size)
    if classic then
        icon:SetTexture(TAXI)
        icon:SetTexCoord(0, 1, 0, 1)
    else
        icon:SetTexture(GEM)
        icon:SetTexCoord(.465, .535, 0, 1)
    end
    icon:SetSize(size, size)
end

function Journey.Style(self, font)
    local host, c, look = self.host, self.config, self.journey
    if not host.nextStop then
        host.nextStop = S.CreateFontString(host, nil, "OVERLAY")
        host.nextStop:SetJustifyH("RIGHT")
        host.nextStop:SetWordWrap(true)
        host.nextStop:SetMaxLines(2)
        host.stops, host.stopPins = {}, {}
    end
    S.QoLStyleText(host.nextStop, c, font, c.fontSize)
    local detail = c.secondaryTextColor ~= "" and c.secondaryTextColor or look.time
    host.nextStop:SetTextColor(S.RGB(detail))
    host.landText:SetTextColor(S.RGB(detail))
    host.landFill:SetColorTexture(0, 0, 0, 0)
    Marker(host.bar.spark, c.displayStyle == 4, 18)
    if c.displayStyle == 3 then
        -- Keep the two small wing tips around the moving amber centre.
        host.bar.spark:SetTexCoord(.375, .625, 0, 1)
        host.bar.spark:SetSize(36, 14)
    end
    host.bar.spark:SetBlendMode("BLEND")
end

local SAMPLE_TIMES = { .38 }
local function Advance(self)
    if not self.active or not self.paintedVisible or not self.journey then return end
    self.stopPending = nil
    Journey.Arrange(self)
end

function Journey.Cancel(self)
    if self.stopPending then
        self.context:Cancel(Advance)
        self.stopPending = nil
    end
end

function Journey.Clear(self)
    Journey.Cancel(self)
    self.plannedStop = nil
    local host = self.host
    if not host or not host.nextStop then return end
    host.nextStop:Hide()
    for i, icon in ipairs(host.stops) do
        icon:Hide()
        host.stopPins[i]:Hide()
    end
    host.landFill:SetColorTexture(.16, .19, .23, .9)
end

-- The itinerary and the flight symbols use the same leg indices.
-- Only the existing landing button can send a request. The selection lives
-- on this flight and never enters a profile or the reload snapshot.
local function NextLeg(self)
    if not self.legTotal then return end
    local elapsed = (GetTime() - self.departed) * self.legTotal / self.barLength
    for i, t in ipairs(self.legTimes) do
        if t > elapsed then return i, elapsed end
    end
    return nil, elapsed
end

local function Selectable(self, i, nextLeg)
    if not self.active or not self.paintedTaxi or not self.paintedVisible or not self.journey
        or S.editMode or self.earlyLanding or not self.config.showStops or not nextLeg or i < nextLeg then
        return false
    end
    local route = self.current
    return route and route.legs and i < route.segments and route.legs[i] and route.legs[i].reachable == true or false
end

local function Choose(self, i)
    if not self.active or not self.journey or not self.paintedVisible or S.editMode then return end
    if self.plannedStop == i then
        self.plannedStop = nil
    elseif Selectable(self, i, NextLeg(self)) then
        self.plannedStop = i
    end
    Journey.Arrange(self)
end

function Journey.CanLand(self)
    local i = self.plannedStop
    -- Keep the original one-click control on the plain card and flights
    -- without leg estimates. On a timed journey even the shortcut only
    -- preselects a stop, so a late click cannot commit the following one.
    if not self.journey or not self.legTotal then return not i end
    -- A click can beat the scheduled redraw at a leg boundary.
    local nextLeg = NextLeg(self)
    if not i and nextLeg then
        Choose(self, nextLeg)
        return false
    end
    if i and nextLeg == i and self.confirmStop == i and Selectable(self, i, nextLeg) then
        -- A learned full-route duration can place a marker on the other
        -- side of a measured stop. Do not send conflicting predictions.
        local landing = Flight.EarlyLandingRoute(self)
        if not landing or #landing.names == i + 1 then return true end
        self.plannedStop = nil
    end
    Journey.Arrange(self)
    return false
end

-- Only the existing flight symbol receives mouse input. Hover and selection
-- reuse the footer, and the original landing action remains the sole confirmation.
local function Pin(self, i, x, spacing, passed)
    local host = self.host
    local icon, pin = host.stops[i], host.stopPins[i]
    if not icon then
        icon = S.CreateTexture(host.bar, nil, "ARTWORK", nil, 2)
        pin = S.CreateFrame("Button", nil, host.bar)
        host.stops[i], host.stopPins[i] = icon, pin
        pin:SetScript("OnClick", function() Choose(self, i) end)
        pin:SetScript("OnEnter", function()
            if Selectable(self, i, self.nextLeg) and self.plannedStop ~= i then
                host.nextStop:SetText(self.current.names[i + 1])
            end
        end)
        pin:SetScript("OnLeave", function()
            host.nextStop:SetText(self.footerText or "")
        end)
    end
    local selected = self.plannedStop == i
    Marker(icon, self.config.displayStyle == 4, math.min(spacing, selected and 18 or 12))
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", host.bar, "LEFT", x, 0)
    icon:SetVertexColor(1, selected and 1 or .84, selected and .85 or .45, passed and .54 or 1)
    icon:Show()
    pin:ClearAllPoints()
    pin:SetSize(spacing, 20)
    pin:SetPoint("CENTER", host.bar, "LEFT", x, 0)
    local enabled = Selectable(self, i, self.nextLeg)
    pin:SetEnabled(enabled)
    pin:EnableMouse(enabled)
    pin:Show()
end

-- Fractions come from the relative durations of known legs. A route with
-- missing timing data gets its list of stops without invented arrival times.
local function Stops(self, sample)
    Journey.Cancel(self)
    local host, c, route = self.host, self.config, self.current
    local names = route and route.names
    local count, lastX, nextName = 0, 0
    local width = c.width - 36
    if names and c.showStops and #names > 2 then
        local times, total = self.legTimes, self.legTotal
        if total then
            local elapsed = sample and sample * total or self.elapsedLegTime
            -- Leave room for every subsequent symbol, even on a short leg.
            -- Only visual spacing is clamped. Deadlines still use the real estimates.
            local spacing = math.min(18, width / (#times + 1))
            for i = 1, #times do
                local x = math.floor(width * times[i] / total + .5)
                local limit = width - (#times - i + 1) * spacing
                lastX = math.max(lastX + spacing, math.min(x, limit))
                count = i
                Pin(self, i, lastX, spacing, times[i] <= elapsed)
                if not nextName and times[i] > elapsed then
                    nextName = names[i + 1]
                    if not sample then
                        self.stopPending = true
                        self.context:After(math.max(.05, (times[i] - elapsed) * self.barLength / total), Advance)
                    end
                end
            end
            if self.plannedStop then
                nextName = S.Text("Planned stop: %s"):format(names[self.plannedStop + 1])
            else
                nextName = S.Text("Next stop (%s)"):format(nextName or route.destination)
            end
        elseif not self.earlyLanding then
            nextName = table.concat(names, " > ", 2, #names - 1)
        end
    end
    for i = count + 1, #host.stops do
        host.stops[i]:Hide()
        host.stopPins[i]:Hide()
    end
    self.footerText = nextName
    host.nextStop:SetText(nextName or "")
    host.nextStop:SetShown(nextName ~= nil)
    host.route:SetText(names and names[1] or "")
    host.route:SetShown(names ~= nil)
    -- Localized names use two bounded rows when the footer is narrow.
    -- Reflow only at layout or a real change of leg.
    local body, top = c.width - 32, self.footerTop
    local stacked = nextName and body < c.fontSize * 26
    host.route:SetWidth(nextName and not stacked and math.floor(body * .35) or body)
    local height = names and host.route:GetStringHeight() or 0
    if nextName then
        local down = stacked and height + 3 or 0
        host.nextStop:ClearAllPoints()
        host.nextStop:SetWidth(stacked and body or math.floor(body * .63))
        host.nextStop:SetPoint("TOPRIGHT", -16, -top - down)
        height = math.max(height, down + host.nextStop:GetStringHeight())
    end
    host:SetSize(c.width, top + height + 11)
end

local function Place(label, point, x, top, width)
    label:ClearAllPoints()
    label:SetPoint(point, x, -top)
    label:SetWidth(width)
end

local function Prepare(self, sample)
    local host, c = self.host, self.config
    self.legTimes, self.legTotal, self.nextLeg, self.confirmStop = nil, nil, nil, nil
    if c.showStops and self.current and #self.current.names > 2 then
        if sample then
            self.legTimes, self.legTotal = SAMPLE_TIMES, 1
        elseif self.barLength and self.departed and not self.earlyLanding then
            self.legTimes, self.legTotal = Flight.LegTimes(self, self.current)
            self.nextLeg, self.elapsedLegTime = NextLeg(self)
        end
    end
    if self.plannedStop and not Selectable(self, self.plannedStop, self.nextLeg) then self.plannedStop = nil end
    if self.plannedStop and self.plannedStop == self.nextLeg then self.confirmStop = self.plannedStop end
    local enabled = self.paintedTaxi and not S.editMode and not self.earlyLanding
    if enabled and self.legTotal then
        enabled = self.nextLeg and Selectable(self, self.nextLeg, self.nextLeg)
            and (not self.plannedStop or self.confirmStop ~= nil)
    end
    host.land:SetEnabled(enabled == true)
    host.landText:SetAlpha(enabled and 1 or .45)
    if self.earlyLanding then
        host.landText:SetText(S.Text("Landing requested"))
    elseif self.plannedStop then
        host.landText:SetText(S.Text("Land now"))
    else
        host.landText:SetText(S.Text("Land at next stop"))
    end
end

function Journey.Arrange(self, sample)
    local host, c = self.host, self.config
    Prepare(self, sample)
    local width, size = c.width - 32, c.fontSize
    local clock = math.max(math.ceil(size * 6.5), self.timerSize * 4)
    local stacked = width < math.ceil(size * 12.5) + clock
    local line = math.max(math.ceil(size * 1.9), math.ceil(self.timerSize * 1.15))
    local y = 10
    host.title:SetWordWrap(true)
    host.title:SetMaxLines(2)
    Place(host.title, "TOPLEFT", 16, y, stacked and width or width - clock - 6)
    local heading = math.max(line, host.title:GetStringHeight())
    if stacked then y = y + heading + 3 end
    Place(host.time, "TOPRIGHT", -16, y, stacked and width or clock)
    y = y + (stacked and line or heading) + 4
    host.status:Show()
    host.land:Show()
    Place(host.status, "TOPLEFT", 16, y, stacked and width or math.floor(width * .43))
    local statusHeight = host.status:GetStringHeight()
    if stacked then y = y + statusHeight + 4 end
    Place(host.land, "TOPRIGHT", -12, y - 3, stacked and width + 8 or math.floor(width * .56))
    host.landText:SetJustifyH("RIGHT")
    local buttonHeight = host.landText:GetStringHeight() + 6
    host.land:SetHeight(buttonHeight)
    y = y + math.max(stacked and 0 or statusHeight, buttonHeight) + 10
    host.bar:ClearAllPoints()
    host.bar:SetPoint("TOPLEFT", 18, -y)
    host.bar:SetPoint("TOPRIGHT", -18, -y)
    y = y + c.barHeight + 10
    host.route:SetWordWrap(true)
    Place(host.route, "TOPLEFT", 16, y, width)
    self.footerTop = y
    Stops(self, sample)
end
