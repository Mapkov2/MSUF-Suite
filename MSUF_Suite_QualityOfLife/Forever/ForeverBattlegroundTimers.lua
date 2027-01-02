local _, P = ...
local NS, S = P.NS, P.Suite
if not NS.Client.isForever then return end
-- Countdown bars for bases, towers and graveyards that are being taken in
-- Alterac Valley and Arathi Basin. The map's own points say who is taking
-- one; the client runs every bar and clock, so no Lua runs while they count.
local ID = "battlegroundTimers"
local POINTS = NS.AnchorPoints
local IN_COMBAT = { inCombat = true }
local Public, Finite = S.Public, S.Finite
-- Instance ID: battleground map and seconds until a point belongs to its attacker.
local FIELDS = { [30] = { map = 1459, seconds = 301 }, [529] = { map = 1461, seconds = 61 } }
-- AreaPOI icons of a contested point: graveyard, tower, mine, lumber mill, smith, farm, stables.
local ALLIANCE, HORDE = "4a8dff", "e0483c"
local CONTESTED = {
    [4] = ALLIANCE, [9] = ALLIANCE, [17] = ALLIANCE, [22] = ALLIANCE, [27] = ALLIANCE, [32] = ALLIANCE, [37] = ALLIANCE,
    [14] = HORDE, [12] = HORDE, [19] = HORDE, [24] = HORDE, [29] = HORDE, [34] = HORDE, [39] = HORDE,
}
local ROWS, WIDTH, HEIGHT, STEP = 8, 210, 24, 27
local CARD = { width = WIDTH, height = HEIGHT, fill = { .06, .07, .09, .92 }, stripe = 3 }
local M = { rows = {}, nodes = {}, sorted = {} }

local function Sooner(a, b)
    if a.ends == b.ends then return a.name < b.name end
    return a.ends < b.ends
end

local Layout, Sample
local function Finished(clock)
    local node = clock:GetParent().node
    if not node or not M.active then return end
    node.ends = nil
    -- Edit Mode can stay open longer than its sample rows run.
    if M.editing then Sample(M) end
    S.Dispatch(Layout, M)
end

local function Row(self, index)
    local row = self.rows[index]
    if row then return row end
    local fill, stripe
    row, fill, stripe = S.QoLCard(CARD, self.host)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * STEP)
    row.fill, row.stripe = fill, stripe
    local bar = S.CreateFrame("StatusBar", nil, row)
    bar:SetPoint("TOPLEFT", 3, 0)
    bar:SetPoint("BOTTOMRIGHT")
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetFrameLevel(row:GetFrameLevel())
    local clock = S.CreateFrame("Cooldown", nil, row, "CooldownFrameTemplate")
    clock:SetAllPoints()
    clock:SetDrawSwipe(false)
    clock:SetDrawEdge(false)
    clock:SetDrawBling(false)
    clock:SetHideCountdownNumbers(false)
    clock:SetScript("OnCooldownDone", Finished)
    local name = S.CreateFontString(clock, nil, "OVERLAY")
    name:SetPoint("LEFT", row, "LEFT", 10, 0)
    name:SetPoint("RIGHT", row, "RIGHT", -48, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row.bar, row.clock, row.name = bar, clock, name
    row.duration = C_DurationUtil.CreateDuration()
    self.rows[index] = row
    self:StyleRow(row)
    return row
end

function M:StyleRow(row)
    local c, style = self.config, S.QoLStyle(self.config)
    S.QoLColor(row.fill, style.background, .92)
    local font = S.ResolveFont(c.font) or S.GlobalFontPath()
    S.QoLStyleText(row.name, c, font, 12)
    local text = c.textColor ~= "" and c.textColor or style.text
    row.name:SetTextColor(S.RGB(text))
    -- The client makes the clock's text with its first countdown.
    local time = row.clock:GetCountdownFontString()
    row.time = time
    if not time then return end
    time:ClearAllPoints()
    time:SetPoint("RIGHT", row, "RIGHT", -7, 0)
    S.QoLStyleText(time, c, font, 13)
    time:SetTextColor(S.RGB(text))
end

-- One row per running capture, soonest first. A capture that ended below the
-- Edit Mode samples had no row to report it. An unchanged row is left alone.
Layout = function(self)
    local list, count, now = self.sorted, 0, GetTime()
    for _, node in pairs(self.editing and self.samples or self.nodes) do
        if node.ends and node.ends <= now then node.ends = nil end
        if node.ends then
            count = count + 1
            list[count] = node
        end
    end
    for i = count + 1, #list do list[i] = nil end
    table.sort(list, Sooner)
    count = math.min(count, ROWS)
    for i = 1, count do
        local node, row = list[i], Row(self, i)
        if row.node ~= node or row.ends ~= node.ends then
            row.node, row.ends = node, node.ends
            row.name:SetText(node.name)
            S.QoLColor(row.stripe, node.color)
            local r, g, b = S.RGB(node.color)
            row.bar:SetStatusBarColor(r, g, b, .38)
            row.duration:SetTimeFromEnd(node.ends, node.seconds)
            row.bar:SetTimerDuration(row.duration, Enum.StatusBarInterpolation.Immediate,
                Enum.StatusBarTimerDirection.RemainingTime)
            row.clock:SetCooldown(node.ends - node.seconds, node.seconds)
            if not row.time then self:StyleRow(row) end
        end
        row:Show()
    end
    for i = count + 1, #self.rows do
        local row = self.rows[i]
        row.node, row.ends = nil, nil
        row:Hide()
    end
    self.host:SetShown(count > 0)
end

-- A point seen for the first time may have been attacked earlier: its timer
-- starts only with the seconds the client reports, never with a guess. The
-- client may report them with a later update.
local function Seen(self, field, id, name, state)
    local node = self.nodes[name]
    local first = not node
    if first then
        node = { name = name, seconds = field.seconds }
        self.nodes[name] = node
    end
    local same = node.state == state
    if same and (node.ends or not node.color) then return end
    if not same then
        node.state, node.color, node.ends = state, CONTESTED[state], nil
        if not node.color then return true end
    end
    local left = C_AreaPoiInfo.GetAreaPOISecondsLeft(id)
    if not Finite(left) or left <= 0 or left > field.seconds then left = not first and not same and field.seconds or nil end
    node.ends = left and GetTime() + left
    return not same or left ~= nil
end

local function Scan(self)
    local field = self.field
    if not field then return end
    local points = C_AreaPoiInfo.GetAreaPOIForMap(field.map)
    if not Public(points) or type(points) ~= "table" then return end
    local changed
    for i = 1, #points do
        local info = C_AreaPoiInfo.GetAreaPOIInfo(field.map, points[i])
        if Public(info) and type(info) == "table" then
            local name, state = S.PublicText(info.name), info.textureIndex
            if name and Finite(state) and Seen(self, field, points[i], name, state) then changed = true end
        end
    end
    if changed then Layout(self) end
end

local function Clear(self)
    for name in pairs(self.nodes) do self.nodes[name] = nil end
    Layout(self)
end

-- Edit Mode shows sample rows; the real captures keep their own table.
Sample = function(self)
    local now = GetTime()
    self.samples = {}
    for i = 1, 3 do
        local name = S.Text("Base %d"):format(i)
        self.samples[i] = { name = name, seconds = 60, ends = now + 14 * i, color = i == 2 and HORDE or ALLIANCE }
    end
end

local function Sync(self)
    local _, _, _, _, _, _, _, instance = GetInstanceInfo()
    local field = Public(instance) and FIELDS[instance] or nil
    if field ~= self.field then Clear(self) end
    self.field = field
    self.editing = S.editMode == true and not NS.InCombat()
    if self.editing then Sample(self) end
    if field then
        self.context:Event("AREA_POIS_UPDATED", self.scan, IN_COMBAT)
        Scan(self)
    else
        self.context:RemoveEvent("AREA_POIS_UPDATED")
    end
    Layout(self)
end

-- A new match in the same battleground starts with fresh points.
local function Entered(self)
    Clear(self)
    Sync(self)
end

function M:Refresh()
    S.PlaceHost(self.host, self.config)
    for i = 1, #self.rows do self:StyleRow(self.rows[i]) end
    Sync(self)
end

function M:Enable()
    if not self.host then
        self.host = S.CreateFrame("Frame", nil, UIParent)
        self.host:SetSize(WIDTH, STEP * 3 - 3)
        self.host:SetFrameStrata("HIGH")
        self.host:EnableMouse(false)
        self.host:Hide()
    end
    self.scan = self.context:Coalesce(.2, Scan)
    self.context:Event("PLAYER_ENTERING_WORLD", Entered, IN_COMBAT)
    self:Refresh()
end

-- Combat can close Edit Mode before the settings apply again.
function M:HideEditPreview()
    self.editing = nil
    Layout(self)
end

function M:Disable()
    self.editing, self.field = nil, nil
    Clear(self)
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "timers", {
        label = "Battleground timers", order = 649,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return POINTS[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "scale" }, sizeKeys = { "scale" },
    })
end

S.Install(ID, M)
