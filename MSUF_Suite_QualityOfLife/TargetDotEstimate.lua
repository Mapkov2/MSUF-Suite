local _, P = ...
local NS, S = P.NS, P.Suite
if not NS.Client.isForever then return end
local ID = "targetDotEstimate"
local Module = { rates = {}, effects = {}, count = 0 }
local MAX_AURAS = 32
local FILTER = "HARMFUL|PLAYER"
local IN_COMBAT = { inCombat = true }
local Finite = S.Finite
local function Hide(self)
    if not self.shadeOpacity then return end
    self.shade:Hide()
    self.shadeOpacity = nil
end

local function Clear(self)
    self.count = 0
    Hide(self)
end

-- Read a single explicit total and duration. Skip mixed damage and ranges.
-- Spell power snapshots and mitigation are outside the estimate.
local function PeriodicRate(description, locale)
    if description:find("%%") or description:find("%d+%s*%-%s*%d+")
        or description:find("%d+%s*–%s*%d+") then return end
    local pattern = locale == "deDE" and "(%d[%.%d]*) [^%d%.]-schaden[^%d%.]-(%d+) Sek"
        or "(%d[,%d]*) [^%d%.]-damage over (%d+) sec"
    local first, last, amount, seconds = description:find(pattern)
    if not first and locale == "deDE" then
        pattern = "im Verlauf von (%d+) Sek%.? (%d[%.%d]*) [^%d%.]-schaden"
        first, last, seconds, amount = description:find(pattern)
    end
    if not first or description:find(pattern, last + 1) then return end
    local before = description:sub(first - 1, first - 1)
    if before == "," or before == "." then return end
    amount = tonumber((amount:gsub("[,.]", "")))
    seconds = tonumber(seconds)
    if amount and seconds and amount > 0 and seconds > 0 and seconds <= 120 then return amount / seconds, seconds end
end

local function Spell(self, id)
    local saved = self.rates[id]
    if saved ~= nil then return saved end
    if self.rateCount >= 48 then
        wipe(self.rates)
        self.rateCount = 0
    end
    local description = S.PublicText(C_Spell.GetSpellDescription(id))
    if not description or description == "" then return end
    local rate, duration = PeriodicRate(description, self.locale)
    saved = rate and { rate = rate, duration = duration } or false
    self.rates[id] = saved
    self.rateCount = self.rateCount + 1
    return saved
end

local function BindFill(self, bar, event)
    local fill, reverse, axis = bar:GetStatusBarTexture(), bar:GetReverseFill(), bar:GetOrientation()
    if not S.Public(fill) or not fill or not S.Public(reverse) or not S.Public(axis) then return false end
    if fill == self.fill and reverse == self.reverse and axis == self.axis then return true end
    if NS.InCombat(event) or not NS.Safety.CanAnchor(fill) then return false end
    -- The shade covers the health that is left and grows from its moving edge.
    self.shade:ClearAllPoints()
    self.shade:SetAllPoints(fill)
    self.shade:SetOrientation(axis)
    self.shade:SetReverseFill(not reverse)
    self.fill, self.reverse, self.axis = fill, reverse, axis
    return true
end

local shades = setmetatable({}, { __mode = "k" })
local function Prepare(self, event)
    local bar = NS.HostBridge.TargetHealthAnchor()
    if bar ~= self.bar then
        Hide(self)
        self.bar, self.fill, self.shade = nil, nil, nil
        if not bar or not NS.Safety.CanAnchor(bar) then return end
        local shade = shades[bar]
        if not shade then
            shade = S.CreateFrame("StatusBar", nil, bar)
            shade:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            -- Over the health fill, under the host's absorb bars and texts (one level up and higher).
            shade:SetFrameLevel(bar:GetFrameLevel())
            shade:GetStatusBarTexture():SetDrawLayer("OVERLAY", 1)
            shades[bar] = shade
        end
        self.bar, self.shade = bar, shade
        shade:Hide()
    end
    -- Bind while out of combat, before the first DoT can start the fight.
    if bar then BindFill(self, bar, event) end
end

local function Paint(self, event)
    local shade = self.shade
    if not shade or self.count == 0 then return end
    local restricted = C_Secrets.ShouldAurasBeSecret()
    if not S.Public(restricted) or restricted ~= false then
        Hide(self)
        return
    end
    -- Only the native status bar can divide by restricted health.
    local health = UnitHealth("target")
    local readable = S.Public(health)
    if readable and not (Finite(health) and health > 0) then
        Hide(self)
        return
    end
    local now, estimate = GetTime(), 0
    for index = 1, self.count do
        local effect = self.effects[index]
        estimate = estimate + effect.rate * math.max(0, math.min(effect.duration, effect.expires - now))
    end
    if estimate <= 0 or not BindFill(self, self.bar, event) then
        Hide(self)
        return
    end
    shade:SetMinMaxValues(0, health)
    shade:SetValue(estimate)
    local opacity, lethal = self.config.opacity / 100, readable and estimate >= health
    if self.shadeOpacity == opacity and self.lethal == lethal then return end
    if lethal then
        shade:SetStatusBarColor(.96, .46, .30, opacity)
    else
        shade:SetStatusBarColor(1, .78, .37, opacity * .67)
    end
    if not self.shadeOpacity then shade:Show() end
    self.shadeOpacity, self.lethal = opacity, lethal
end

local function AddEffect(self, aura)
    if not S.Public(aura) or type(aura) ~= "table" or not canaccesstable(aura) then return end
    local id, duration, expires = aura.spellId, aura.duration, aura.expirationTime
    if not Finite(id) or id <= 0 or not Finite(duration) or duration <= 0
        or not Finite(expires) or expires <= 0 then return end
    local info = Spell(self, id)
    if not info or math.abs(info.duration - duration) > .25 then return end
    self.count = self.count + 1
    local index = self.count
    local effect = self.effects[index]
    effect.rate, effect.duration, effect.expires = info.rate, duration, expires
end

local Update

local function SyncTargetEvents(self, wantAura, wantHealth)
    if not self.dynamicEvents then return end
    if wantAura ~= self.watchAura then
        self.watchAura = wantAura
        if wantAura then
            self.context:Event("UNIT_AURA", Update, IN_COMBAT, "target")
        else
            self.context:RemoveEvent("UNIT_AURA")
        end
    end
    if wantHealth ~= self.watchHealth then
        self.watchHealth = wantHealth
        if wantHealth then
            self.context:Event("UNIT_HEALTH", Paint, IN_COMBAT, "target")
        else
            self.context:RemoveEvent("UNIT_HEALTH")
        end
    end
end

Update = function(self, event)
    self.count = 0
    if not NS.InCombat(event) then Prepare(self, event) end
    local secret = C_Secrets.ShouldAurasBeSecret()
    local unsecret = S.Public(secret) and secret == false
    local hostile = unsecret and UnitCanAttack("player", "target")
    local readable = unsecret and S.Public(hostile) and hostile == true
    if readable then
        local auras = C_UnitAuras.GetUnitAuras("target", FILTER, MAX_AURAS)
        if S.Public(auras) and type(auras) == "table" and canaccesstable(auras) then
            for index = 1, math.min(MAX_AURAS, #auras) do AddEffect(self, auras[index]) end
        end
    end
    SyncTargetEvents(self, readable, readable and self.count > 0)
    if self.count > 0 then Paint(self, event) else Clear(self) end
end

-- Flags can make the target attackable in a running fight: a boss after its speech.
local function FlagsChanged(self, event)
    if not self.watchAura then Update(self, event) end
end

local function SpellsChanged(self)
    wipe(self.rates)
    self.rateCount = 0
    Update(self)
end

function Module:Refresh() Update(self) end

function Module:Enable()
    self.locale = GetLocale()
    self.rateCount = 0
    for index = 1, MAX_AURAS do self.effects[index] = self.effects[index] or {} end
    self.dynamicEvents = self.context.RemoveEvent ~= nil and NS.Client ~= nil
        and NS.Client.SupportsEvent ~= nil and NS.Client.SupportsEvent("ADDON_RESTRICTION_STATE_CHANGED")
    self.watchAura, self.watchHealth = nil, nil
    if self.dynamicEvents then
        self.context:Event("ADDON_RESTRICTION_STATE_CHANGED", Update, IN_COMBAT)
        self.context:Event("UNIT_FACTION", Update, IN_COMBAT, "target")
        self.context:Event("UNIT_FLAGS", FlagsChanged, IN_COMBAT, "target")
    else
        self.context:Event("UNIT_AURA", Update, IN_COMBAT, "target")
        self.context:Event("UNIT_HEALTH", Paint, IN_COMBAT, "target")
    end
    self.context:Event("PLAYER_TARGET_CHANGED", Update, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_DISABLED", Update, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", Update, IN_COMBAT)
    self.context:Event("PLAYER_ENTERING_WORLD", Update, IN_COMBAT)
    self.context:Event("SPELLS_CHANGED", SpellsChanged, IN_COMBAT)
    Update(self)
end

function Module:Disable()
    self.watchAura, self.watchHealth, self.dynamicEvents = nil, nil, nil
    Clear(self)
end

S.Install(ID, Module)
