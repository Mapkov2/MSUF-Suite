local _, P = ...
local NS, S = P.NS, P.Suite
local ID = "durabilityAlert"
local POINTS = NS.AnchorPoints
local M = {}
local pending

local LABEL = S.Text("Low durability")
local PREVIEW = S.Text("Preview %d%%"):format(25)

local CARD = { width = 250, height = 62, fill = { .06, .07, .09, .92 }, edge = 1, line = { .7, .25, .22, .9 } }

local function Create(self)
    if self.host then return end

    local host, panel, edges = S.QoLCard(CARD)

    local title = S.CreateFontString(host, nil, "OVERLAY")
    title:SetPoint("TOPLEFT", host, "TOPLEFT", 8, -8)
    title:SetPoint("TOPRIGHT", host, "TOPRIGHT", -8, -8)
    title:SetJustifyH("CENTER")
    title:SetWordWrap(false)

    local value = S.CreateFontString(host, nil, "OVERLAY")
    value:SetJustifyH("CENTER")

    host:Hide()
    self.host, self.panel, self.edges, self.title, self.value = host, panel, edges, title, value
end

local function Place(self)
    local c = self.config
    local style, border = S.PaintQoLCard(ID, c, self.panel, self.edges)
    local font = S.ResolveFont(c.font) or S.GlobalFontPath()
    S.QoLStyleText(self.title, c, font, 14)
    S.QoLStyleText(self.value, c, font, 22)
    self.title:SetTextColor(S.RGB(c.textColor))
    self.value:SetTextColor(S.RGB(c.valueColor))
    self.title:SetText(LABEL)
    S.QoLShapeCard("hud", self.host, self.panel, nil, self.edges, style.border, border)
    if self.valueOnly ~= c.valueOnly then
        self.valueOnly = c.valueOnly
        self.title:SetShown(not c.valueOnly)
        self.value:ClearAllPoints()
        if c.valueOnly then
            self.value:SetPoint("CENTER", self.host, "CENTER")
        else
            self.value:SetPoint("BOTTOMLEFT", self.host, "BOTTOMLEFT", 8, 7)
            self.value:SetPoint("BOTTOMRIGHT", self.host, "BOTTOMRIGHT", -8, 7)
        end
    end
    self.host:SetSize(c.width, c.height)
    S.PlaceHost(self.host, c)
end

-- Compare the actual fraction to the threshold, but only repaint a changed
-- integer. The preview never replaces the last equipment sample.
local function Paint(self, preview)
    local value
    if preview then
        value = PREVIEW
    elseif self.lowest and self.lowest < self.config.threshold / 100 then
        value = math.floor(self.lowest * 100)
    end
    local previous = self.displayed
    if previous == value then return end
    if not value then
        self.host:Hide()
    else
        if preview then
            self.value:SetText(PREVIEW)
        else
            self.value:SetFormattedText("%d%%", value)
        end
        if not previous then
            if not preview and self.config.sound then S.QoLWarningSound() end
            self.host:Show()
        end
    end
    self.displayed = value
end

local function Sample()
    local lowest = S.ReadInfoSource("durability")
    M.lowest = S.Finite(lowest) and lowest >= 0 and lowest or nil
    Paint(M, S.editMode)
end

local function Settled()
    pending = nil
    if M.active and not NS.InCombat() then Sample() end
end

local function Cancel()
    if pending then
        pending:Cancel()
        pending = nil
    end
end

local function Watch(host)
    host:RegisterEvent("PLAYER_REGEN_DISABLED")
    host:RegisterEvent("PLAYER_ENTERING_WORLD")
    host:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
    host:RegisterEvent("UPDATE_INVENTORY_ALERTS")
    host:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
end

-- The card owns its event script. Only combat end can wake it in combat.
local function OnEvent(host, event)
    if event == "PLAYER_REGEN_DISABLED" then
        host:UnregisterAllEvents()
        host:RegisterEvent("PLAYER_REGEN_ENABLED")
        Cancel()
        if M.displayed == PREVIEW then Paint(M, false) end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        host:UnregisterEvent(event)
        Watch(host)
    end
    -- One wait per burst, past the shared reader's 50 ms cache. The data
    -- scheduler can cancel the native wait even on 12.1.0.
    if not pending then pending = S.ScheduleDataTick(ID, .06, Settled) end
end

function M:Enable()
    Create(self)
    Place(self)
    self.host:SetScript("OnEvent", OnEvent)
    if NS.InCombat() then
        self.host:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    Watch(self.host)
    -- Events while disabled may have superseded another display's sample.
    S.InvalidateSharedData("durability")
    Sample()
end

function M:OnEditModeChanged(active)
    Paint(self, active and not NS.InCombat())
end

function M:Refresh()
    if NS.InCombat() then
        if self.displayed == PREVIEW then Paint(self, false) end
        return
    end
    Place(self)
    if self.displayed and not self.host:IsShown() then self.displayed = nil end
    Paint(self, S.editMode)
end

function M:Disable()
    Cancel()
    self.lowest, self.displayed = nil, nil
    if self.host then
        self.host:UnregisterAllEvents()
        self.host:Hide()
    end
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "warning", {
        label = "Low durability warning", order = 635,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return POINTS[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "width", "height", "scale" },
        sizeKeys = { "width", "height", "scale" },
    })
end

S.Install(ID, M)
