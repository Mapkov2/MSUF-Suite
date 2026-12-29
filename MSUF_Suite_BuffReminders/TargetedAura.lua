local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders
local Public = S.Public
-- Succubus and Incubus share the same family. Unlike a summoned demon,
-- a temporary Infernal, Doomguard or dominated pet does not qualify.
local LINK_FAMILIES = { [15] = true, [16] = true, [17] = true, [23] = true }
local UNIT_EVENTS = { "UNIT_AURA", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_PHASE", "UNIT_TARGETABLE_CHANGED" }

local function Present(entry)
    local unit = entry.auraUnit
    local exists = UnitExists(unit)
    if not Public(exists) or exists ~= true or R.AurasRestricted() then return nil end
    local dead, visible = UnitIsDeadOrGhost(unit), UnitIsVisible(unit)
    if not (Public(dead) and Public(visible) and dead == false and visible == true) then return nil end
    if unit == "focus" then
        local friendly, connected = UnitCanAssist("player", unit), UnitIsConnected(unit)
        if not (Public(friendly) and Public(connected) and friendly == true and connected == true) then return nil end
    else
        local _, family = UnitCreatureFamily(unit)
        if not Public(family) or not LINK_FAMILIES[family] then return nil end
    end
    local aura = C_UnitAuras.GetUnitAuraBySpellID(unit, entry.aura)
    if not Public(aura) then return nil end
    if not aura then return false end
    local instanceID = aura.auraInstanceID
    return true, Public(instanceID) and type(instanceID) == "number" and instanceID or nil
end

-- Keep the unconfigured path on the original reader: player aura changes
-- never touch the designated unit. Its own events and full refreshes own the cache.
local function CachedAura(entry)
    if entry.auraUnit then return entry.present, entry.auraInstanceID end
    return R.AuraPresent(entry)
end

function R.RefreshTargetedAura(self)
    local entry = self.targeting.entry
    if entry then entry.present, entry.auraInstanceID = Present(entry) end
end

local function OnTargetedEvent(frame, event, unit, updateInfo)
    local self = frame.reminders
    local entry = self.targeting.entry
    if not entry or not self.active or self.listen.suspended or NS.InCombat() then return end
    local expected = event == "UNIT_PET" and "player" or entry.auraUnit
    if event ~= "PLAYER_FOCUS_CHANGED" and (not Public(unit) or unit ~= expected) then return end
    if event == "UNIT_AURA" and not R.AuraChangeAffects(entry, updateInfo) then return end
    local before = entry.present
    entry.present, entry.auraInstanceID = Present(entry)
    if before ~= entry.present then self:Update("visual") end
end

function R.StopTargetedAura(self)
    local frame = self.targeting.frame
    if frame and frame.watchedUnit then
        frame:UnregisterAllEvents()
        frame.watchedUnit = nil
    end
end

function R.ResumeTargetedAura(self)
    local entry = self.targeting.entry
    if not entry or self.listen.suspended or NS.InCombat() then return end
    local frame = self.targeting.frame
    if not frame then
        frame = CreateFrame("Frame")
        self.targeting.frame, frame.reminders = frame, self
        frame:SetScript("OnEvent", OnTargetedEvent)
    end
    local unit, supports = entry.auraUnit, NS.Client.SupportsEvent
    if frame.watchedUnit == unit then return end
    R.StopTargetedAura(self)
    frame.watchedUnit = unit
    for _, event in ipairs(UNIT_EVENTS) do
        if supports(event) then frame:RegisterUnitEvent(event, unit) end
    end
    if unit == "focus" then
        if supports("PLAYER_FOCUS_CHANGED") then frame:RegisterEvent("PLAYER_FOCUS_CHANGED") end
    elseif supports("UNIT_PET") then
        frame:RegisterUnitEvent("UNIT_PET", "player")
    end
end

function R.SyncTargetedAura(self, entries)
    if NS.Client.isForever and entries then
        for _, entry in ipairs(entries) do
            if entry.auraUnit then
                self.targeting.entry = entry
                R.ResumeTargetedAura(self)
                return CachedAura
            end
        end
    end
    self.targeting.entry = nil
    R.StopTargetedAura(self)
end

-- Let the Blizzard out-of-combat action template cast on the bound unit only
-- after a fresh read confirms that unit still needs the buff. Never retarget.
function R.PrepareTargetedAuraClick(self, button, mouseButton, down)
    local entry = button.entry
    if not entry or not entry.auraUnit then return false end
    if mouseButton == "LeftButton" and not NS.InCombat()
        and (down == true) == SecureActionButton_ShouldUseOnKeyDown(button) then
        local cast = self.active and not S.editMode and self.view.allowed and not entry.dismissed
            and self.targeting.entry == entry and Present(entry) == false
        button:SetAttribute("*type1", cast and "spell" or nil)
    end
    return true
end

function R.FinishTargetedAuraClick(button, mouseButton)
    if mouseButton == "LeftButton" and button.entry and button.entry.auraUnit and not NS.InCombat() then
        button:SetAttribute("*type1", nil)
    end
end
