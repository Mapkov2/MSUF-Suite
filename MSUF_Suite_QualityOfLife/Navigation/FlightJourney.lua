local _, P = ...
local S, Flight = P.Suite, P.FlightTimerData
local Journey = {}
P.FlightJourney = Journey

-- Travel presets share the flight timer's binding, status bar and landing action.
Journey.looks = {
    [3] = { panel = "21170f", panelAlpha = .94, track = "4c3a28", trackAlpha = 1, fill = "cf9d49",
        text = "fff0cf", time = "ffcf75", spark = "fff1bc", border = "946e39", trim = "dcb873", muted = "d4c2a2" },
    [4] = { panel = "0b0b0b", panelAlpha = .96, track = "303d42", trackAlpha = 1, fill = "418cc1",
        text = "fff0cb", time = "ffcd66", spark = "ffdc82", border = "a4773c", trim = "e9c78c", muted = "c1cfd1" },
}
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
        host.stops = {}
    end
    S.QoLStyleText(host.nextStop, c, font, c.fontSize)
    host.status:SetTextColor(S.RGB(look.muted))
    host.route:SetTextColor(S.RGB(look.muted))
    host.nextStop:SetTextColor(S.RGB(look.time))
    host.landText:SetTextColor(S.RGB(look.time))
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
    Journey.Stops(self)
end

function Journey.Cancel(self)
    if self.stopPending then
        self.context:Cancel(Advance)
        self.stopPending = nil
    end
end

function Journey.Clear(self)
    Journey.Cancel(self)
    local host = self.host
    if not host or not host.nextStop then return end
    host.nextStop:Hide()
    for _, icon in ipairs(host.stops) do icon:Hide() end
    host.landFill:SetColorTexture(.16, .19, .23, .9)
end

-- Fractions come from the relative durations of known legs. A route with
-- missing timing data gets its list of stops without invented arrival times.
function Journey.Stops(self, sample)
    Journey.Cancel(self)
    local host, c, route = self.host, self.config, self.current
    local names = route and route.names
    local count, lastX, nextName = 0, 0
    local width = c.width - 36
    if names and c.showStops and #names > 2 then
        local times, total = self.legTimes, self.legTotal
        if total then
            local elapsed = sample and sample * total or (GetTime() - self.departed) * total / self.barLength
            for i = 1, #times do
                local x = math.floor(width * times[i] / total + .5)
                if x - lastX >= 14 and width - x >= 14 then
                    count, lastX = count + 1, x
                    local icon = host.stops[count]
                    if not icon then
                        icon = S.CreateTexture(host.bar, nil, "ARTWORK", nil, 2)
                        host.stops[count] = icon
                    end
                    Marker(icon, c.displayStyle == 4, 12)
                    icon:ClearAllPoints()
                    icon:SetPoint("CENTER", host.bar, "LEFT", x, 0)
                    icon:SetVertexColor(1, .84, .45, times[i] <= elapsed and .54 or 1)
                    icon:Show()
                end
                if not nextName and times[i] > elapsed then
                    nextName = names[i + 1]
                    if not sample then
                        self.stopPending = true
                        self.context:After(math.max(.05, (times[i] - elapsed) * self.barLength / total), Advance)
                    end
                end
            end
            nextName = S.Text("Next stop (%s)"):format(nextName or route.destination)
        elseif not self.earlyLanding then
            nextName = table.concat(names, " > ", 2, #names - 1)
        end
    end
    for i = count + 1, #host.stops do host.stops[i]:Hide() end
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

function Journey.Arrange(self, sample)
    local host, c = self.host, self.config
    local width, size = c.width - 32, c.fontSize
    local clock = math.ceil(size * 6.5)
    local stacked = width < size * 19
    local line = math.ceil(size * 1.9)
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
    self.legTimes, self.legTotal = nil, nil
    if c.showStops and self.current and #self.current.names > 2 then
        if sample then
            self.legTimes, self.legTotal = SAMPLE_TIMES, 1
        elseif self.barLength and self.departed and not self.earlyLanding then
            self.legTimes, self.legTotal = Flight.LegTimes(self, self.current)
        end
    end
    Journey.Stops(self, sample)
end
