local _, P = ...
local NS, S = P.NS, P.Suite
local Hub = NS.HUDVisibility
local ID = "hudVisibility"
local ON_TARGET, ON_COMBAT, COMBAT_OR_TARGET = 1, 2, 3
local IN_COMBAT = { inCombat = true }
local Module = { listening = {} }
local events = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD",
    "PLAYER_TARGET_CHANGED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" }
local disabled = {}

local HealthAlpha = NS.Client and NS.Client.HealthAlpha
local function Cancel(self)
    if self.timer then self.timer:Cancel() end
    self.timer = nil
end

-- Only player health reaches this path, never a raid-wide UNIT_HEALTH stream.
-- The curve result may be secret. Its sole consumer is the native alpha setter.
local function PaintHealth(self)
    self.warning:SetAlpha((HealthAlpha or UnitHealthPercent)("player", false, self.healthCurve))
end

local function HealthMarks(host)
    local marks = S.CreateFrame("Frame", nil, host)
    marks:SetAllPoints()
    marks:EnableMouse(false)
    for _, side in ipairs({ -1, 1 }) do
        for i = 1, 3 do
            local edge = S.CreateTexture(marks, nil, "ARTWORK")
            edge:SetColorTexture(1, i == 1 and .18 or .44, .12, 1)
            edge:SetSize(i == 1 and 3 or 9, i == 1 and 30 or 3)
            edge:SetPoint("CENTER", marks, "CENTER", side * (i == 1 and 54 or 51),
                i == 1 and 0 or i == 2 and 14 or -14)
        end
    end
    return marks
end

local function ConfigureHealth(self, c)
    if not c.healthAlert then
        if self.warning then self.warning:Hide() end
        return
    end
    if not self.warning then self.warning = HealthMarks(self.host) end
    if self.threshold ~= c.healthThreshold then
        local curve = C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, 0)
        curve:AddPoint(.00000001, 1)
        curve:AddPoint(c.healthThreshold / 100, 0)
        self.healthCurve, self.threshold = curve, c.healthThreshold
    end
    PaintHealth(self)
    self.warning:Show()
end

-- One fixed position per category. Blizzard selects and times the auras.
-- Exclusions prevent the same stun appearing again in the dispel position.
local FILTERS = {
    "HARMFUL|CROWD_CONTROL",
    "HARMFUL|IMPORTANT|!CROWD_CONTROL",
    "HARMFUL|RAID_PLAYER_DISPELLABLE|!CROWD_CONTROL|!IMPORTANT",
}
local function AddSlot(container, index, filter)
    container:AddAuraSlot("priority" .. index, filter, {
        initializeFrame = function(button)
            button:SetSize(26, 26)
            button:SetPoint("CENTER", container, "CENTER", (index - 2) * 31, 0)
            button:SetMouseClickEnabled(false)
            button:SetMouseMotionEnabled(false)
            local border = S.CreateTexture(button, nil, "BACKGROUND")
            border:SetPoint("TOPLEFT", -1, 1)
            border:SetPoint("BOTTOMRIGHT", 1, -1)
            if index == 1 then
                border:SetColorTexture(1, .32, .18, 1)
            elseif index == 2 then
                border:SetColorTexture(1, .76, .35, 1)
            else
                border:SetColorTexture(.38, .82, 1, 1)
            end
            local icon = S.PrepareIconTexture(S.CreateTexture(button, nil, "ARTWORK"), true)
            icon:SetAllPoints()
            local clock = S.CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
            clock:SetAllPoints()
            clock:SetDrawBling(false)
            button:SetIcon(icon)
            button:SetDurationCooldown(clock)
        end,
    })
end

local function PrepareDebuffs(self)
    if not self.active or not self.config.priorityDebuffs or not self.host then return end
    if NS.IsCombatLocked() or NS.InCombat() then
        S.Queue(ID)
        return
    end
    if not self.container then
        if NS.Client.AuraBuildBlocked() then
            NS.Client.AfterAuraBuild(self, PrepareDebuffs)
            return
        end
        if not NS.Client.IsAddOnLoaded("Blizzard_AuraContainer") and not C_AddOns.LoadAddOn("Blizzard_AuraContainer") then return end
        local frame = CreateFrame("AuraContainer", nil, self.host, "CustomAuraContainerTemplate")
        frame:SetEnabled(false)
        NS.Client.RealAurasOnly(frame)
        frame:SetAllPoints(self.host)
        frame:SetUnit("player")
        for index, filter in ipairs(FILTERS) do AddSlot(frame, index, filter) end
        self.container = frame
    end
    self.container:SetEnabled(true)
end

local function AlertScale(self)
    local c = self.config
    local raid = c.compactRaid and IsInRaid()
    local size = S.Public(raid) and raid == true and math.min(c.alertSize, 20) or c.alertSize
    if size == self.size then return end
    if NS.IsCombatLocked() or NS.InCombat() then
        S.Queue(ID)
        return
    end
    self.size = size
    self.host:SetScale(size / 26)
end

local function ConfigureAlerts(self, c)
    NS.Client.CancelAuraBuild(self)
    if self.container and not c.priorityDebuffs then self.container:SetEnabled(false) end
    if not c.healthAlert and not c.priorityDebuffs then
        if self.anchor then self.anchor:Hide() end
        return
    end
    if not self.host then
        self.anchor = S.CreateFrame("Frame", nil, UIParent)
        self.anchor:SetSize(114, 32)
        self.anchor:EnableMouse(false)
        self.host = S.CreateFrame("Frame", nil, self.anchor)
        self.host:SetPoint("CENTER")
        self.host:SetSize(114, 32)
        self.host:EnableMouse(false)
    end
    self.anchor:ClearAllPoints()
    local parent = S.MoverParent(self.anchor, c.alertFrameAnchor, "CENTER")
    self.anchor:SetPoint("CENTER", parent, "CENTER", c.alertX, c.alertY)
    AlertScale(self)
    ConfigureHealth(self, c)
    PrepareDebuffs(self)
    self.anchor:Show()
end

local function DimLevel(c, event, taxi)
    if c.worldOnly then
        local inside = IsInInstance()
        if not S.Public(inside) or inside == true then return end
    end
    local rule = c.mode
    local combat = NS.InCombat(event)
    if (rule == ON_COMBAT or rule == COMBAT_OR_TARGET) and combat then return end
    local target = UnitExists("target")
    local clear = S.Public(target) and target == false
    if c.onTaxi or c.dimMounted and clear and not combat then
        if event ~= "PLAYER_CONTROL_LOST" and event ~= "PLAYER_CONTROL_GAINED" and event ~= "UNIT_FLAGS" then
            taxi = UnitOnTaxi("player")
        end
        if S.Public(taxi) and taxi == true then
            if c.onTaxi then return c.opacity end
        elseif S.Public(taxi) and c.dimMounted and clear and not combat then
            local mounted = IsMounted()
            if S.Public(mounted) and mounted == true then return c.mountedOpacity, true end
        end
    end
    if rule == ON_COMBAT or clear and (rule == ON_TARGET or rule == COMBAT_OR_TARGET) then return c.opacity end
end

local function ApplyLevel(self, level)
    local c = self.config
    self.dimmed = level ~= nil
    Hub.Changed(self.scopes, level and level / 100 or 1, c.hover)
    local strength = level and (c.idleMotion or 100) / 100 or 1
    if self.motion ~= strength then
        self.motion = strength
        NS.SetHealthMotionFactor(strength)
    end
end

local function Expire()
    Module.timer = nil
    if Module.active then ApplyLevel(Module, DimLevel(Module.config)) end
end

local function Listen(self, event, enabled, callback, unit)
    enabled = enabled == true or nil
    if self.listening[event] == enabled then return end
    self.listening[event] = enabled
    if enabled then
        self.context:Event(event, callback, IN_COMBAT, unit)
    else
        self.context:RemoveEvent(event)
    end
end

local function RefreshVisibility(self, event)
    local c = self.config
    if not self.scopes then return end
    local taxi
    -- Control can change before the taxi flag on both takeoff and landing.
    if (c.onTaxi or c.dimMounted) and (event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" or event == "UNIT_FLAGS") then
        taxi = UnitOnTaxi("player")
        if event ~= "UNIT_FLAGS" then self.expectedTaxi = event == "PLAYER_CONTROL_LOST" end
        if S.Public(taxi) and (taxi == true) == self.expectedTaxi then
            self.expectedTaxi = nil
        elseif event == "UNIT_FLAGS" then
            return
        end
        Listen(self, "UNIT_FLAGS", self.expectedTaxi ~= nil, RefreshVisibility, "player")
    elseif event == "PLAYER_ENTERING_WORLD" then
        self.expectedTaxi = nil
        Listen(self, "UNIT_FLAGS")
    end
    if event == "PLAYER_ENTERING_WORLD" and c.healthAlert and self.warning then PaintHealth(self) end
    local level, mounted = DimLevel(c, event, taxi)
    if not level or level >= 100 and (c.idleMotion or 100) >= 100 then
        Cancel(self)
        ApplyLevel(self)
    elseif mounted or self.dimmed or c.delay == 0 then
        Cancel(self)
        ApplyLevel(self, level)
    elseif not self.timer then
        self.timer = C_Timer.NewTimer(c.delay, Expire)
    end
end

function Module:Refresh()
    if NS.IsCombatLocked() or NS.InCombat() then
        S.Queue(ID)
        return
    end
    Cancel(self)
    local c = self.config
    self.scopes = { actionBars = c.actionBars or nil, cooldownManager = c.cooldownManager or nil,
        damageMeter = c.damageMeter or nil,
        dataTexts = c.dataTexts or nil, procAlerts = c.procAlerts or nil }
    ConfigureAlerts(self, c)
    Listen(self, "PLAYER_MOUNT_DISPLAY_CHANGED", c.dimMounted, RefreshVisibility)
    if not c.onTaxi and not c.dimMounted then
        self.expectedTaxi = nil
        Listen(self, "UNIT_FLAGS")
    end
    Listen(self, "GROUP_ROSTER_UPDATE", c.compactRaid and (c.healthAlert or c.priorityDebuffs), AlertScale)
    Listen(self, "UNIT_HEALTH", c.healthAlert, PaintHealth, "player")
    Listen(self, "UNIT_MAXHEALTH", c.healthAlert, PaintHealth, "player")
    if not self.dimmed then ApplyLevel(self) end
    RefreshVisibility(self)
end

-- Move the unscaled root only. The aura container remains owned by the alert host.
function Module:RegisterMovers()
    S.RegisterOwnedMover(ID, "alerts", {
        label = "HUD Visibility", order = 647, point = "CENTER",
        getFrame = function() return self.anchor end,
        visible = function() return self.config.healthAlert or self.config.priorityDebuffs end,
        xKey = "alertX", yKey = "alertY", sizeKeys = { "alertSize" },
    })
end

function Module:Enable()
    self:Refresh()
    for index = 1, #events do self.context:Event(events[index], RefreshVisibility, IN_COMBAT) end
end

function Module:Disable()
    Cancel(self)
    NS.Client.CancelAuraBuild(self)
    if self.container then self.container:SetEnabled(false) end
    if self.anchor then self.anchor:Hide() end
    self.dimmed, self.scopes, self.expectedTaxi = nil, nil, nil
    for event in pairs(self.listening) do self.listening[event] = nil end
    self.motion = nil
    NS.SetHealthMotionFactor(1)
    Hub.Changed(disabled, 1, false)
end

S.Install(ID, Module)
