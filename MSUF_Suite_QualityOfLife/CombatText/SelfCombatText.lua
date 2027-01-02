local _, P = ...
local NS, S = P.NS, P.Suite
local ID, CAPACITY = "selfCombatText", 20
local POINTS = NS.AnchorPoints
local IN_COMBAT = { inCombat = true }
-- COMBAT_TEXT_UPDATE reaches CombatText straight from the context's direct
-- frame (Runtime.lua DirectEvent): 1,061 events in 60 s of the 2026-10-07
-- raid trace, 644 of them for message types this display never paints, each
-- with a Dispatch before.
local DIRECT = { inCombat = true, direct = true, single = true }
local M = {}
local SPELL_ALERT, ABSORB = 0, 6
local StringUtil = C_StringUtil or {}
local TruncateWhenZero, WrapString = StringUtil.TruncateWhenZero, StringUtil.WrapString

-- Blizzard_CombatText/Shared/CombatText.lua on live and forever reads this
-- synchronous event immediately. Its payload is a public message type;
-- GetCurrentEventInfo's values may be secret and reach only the C text sink.
local KINDS = {
    SPELL_ACTIVE = SPELL_ALERT,
    DAMAGE = 1, SPELL_DAMAGE = 1, DAMAGE_SHIELD = 1, SPLIT_DAMAGE = 1,
    DAMAGE_CRIT = 2, SPELL_DAMAGE_CRIT = 2,
    BLOCK = 5, SPELL_BLOCK = 5, RESIST = 5, SPELL_RESIST = 5, ABSORB = ABSORB, SPELL_ABSORB = ABSORB,
    HEAL = 3, PERIODIC_HEAL = 3, HEAL_ABSORB = 3, PERIODIC_HEAL_ABSORB = 3,
    HEAL_CRIT = 4, PERIODIC_HEAL_CRIT = 4, HEAL_CRIT_ABSORB = 4,
}

-- slot.playing: Play started the slot's animation and neither OnFinished
-- nor Stop ended it. A slot reused after its message finished needs no Stop.
local function Finished(animation)
    animation.slot.playing = false
    animation.owner:Hide()
end

local function Clear(self)
    if not self.slots then return end
    for i = 1, CAPACITY do
        local slot = self.slots[i]
        slot.animation:Stop()
        slot.playing = false
        slot.frame:Hide()
    end
    self.cursor = 0
end

local function NewText(frame)
    local text = S.CreateFontString(frame, nil, "OVERLAY")
    text:SetAllPoints(frame)
    text:SetJustifyH("CENTER")
    text:SetJustifyV("MIDDLE")
    text:SetWordWrap(false)
    return text
end

-- Each slot has one string per size, normal and crit, sized once per Layout.
-- A slot reused for the other size shows the other string instead of
-- changing its font height: in the 2026-10-11 raid trace 827 paints (Paint
-- 9.95 ms self) reused slots in turn, crit or not. slot.text is the string
-- shown; the other one stays hidden.
local function Create(self)
    if self.host then return end
    local host = S.CreateFrame("Frame", nil, UIParent)
    host:SetFrameStrata("HIGH")
    host:EnableMouse(false)
    self.host, self.slots = host, {}
    for i = 1, CAPACITY do
        local frame = S.CreateFrame("Frame", nil, host)
        frame:EnableMouse(false)
        local normal, crit = NewText(frame), NewText(frame)
        crit:Hide()
        local animation = frame:CreateAnimationGroup()
        animation.owner = frame
        animation:SetLooping("NONE")
        animation:SetScript("OnFinished", Finished)
        local move = animation:CreateAnimation("Translation")
        move:SetOrder(1)
        local fade = animation:CreateAnimation("Alpha")
        fade:SetOrder(1)
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0)
        self.slots[i] = { frame = frame, text = normal, normal = normal, crit = crit, animation = animation,
            move = move, fade = fade }
        animation.slot = self.slots[i]
        frame:Hide()
    end
    host:Hide()
end

local function Layout(self)
    Clear(self)
    local c, host = self.config, self.host
    local critSize = c.fontSize * c.critScale / 100
    local changed = S.QoLTextChanged(self, c) or self.critSize ~= critSize
    local font = changed and (S.ResolveFont(c.font) or S.GlobalFontPath())
    self.critSize = critSize
    self.damageR, self.damageG, self.damageB = S.RGB(c.damageColor)
    self.healR, self.healG, self.healB = S.RGB(c.healColor)
    self.alertR, self.alertG, self.alertB = S.RGB(c.alertColor)
    host:SetSize(c.width, c.distance + self.critSize * 2)
    host:ClearAllPoints()
    local point = POINTS[c.point] or "CENTER"
    local target = c.frameAnchor
    local parent = (target or "") ~= "" and S.MoverParent(host, target, point) or UIParent
    host:SetPoint(point, parent, point, c.x, c.y)
    local upward = c.direction == 1
    for i = 1, CAPACITY do
        local slot = self.slots[i]
        slot.frame:SetSize(c.width * .65, self.critSize * 1.5)
        slot.frame:ClearAllPoints()
        -- Four narrow lanes spread bursts without inspecting values, walking
        -- active messages or changing any position during the animation.
        local x = ((i - 1) % 4 - 1.5) * c.width * .12
        slot.frame:SetPoint(upward and "BOTTOM" or "TOP", host,
            upward and "BOTTOM" or "TOP", x, 0)
        if changed then
            S.QoLStyleText(slot.normal, c, font, c.fontSize)
            S.QoLStyleText(slot.crit, c, font, self.critSize)
        end
        slot.normalKind, slot.critKind = nil, nil
        slot.move:SetOffset(0, upward and c.distance or -c.distance)
        slot.move:SetDuration(c.duration)
        slot.fade:SetStartDelay(c.duration * .6)
        slot.fade:SetDuration(c.duration * .4)
    end
    host:Show()
end

-- Each font size caches its own last kind. Alerts share the crit string.
local function Paint(self, slot, kind, value, format)
    local heal, crit = kind >= 3, kind == 2 or kind == 4 or kind == SPELL_ALERT
    local text = crit and slot.crit or slot.normal
    if slot.text ~= text then
        slot.text:Hide()
        text:Show()
        slot.text = text
    end
    local colorKey = crit and "critKind" or "normalKind"
    if slot[colorKey] ~= kind then
        if kind == SPELL_ALERT then
            text:SetTextColor(self.alertR, self.alertG, self.alertB)
        elseif heal then
            text:SetTextColor(self.healR, self.healG, self.healB)
        else
            text:SetTextColor(self.damageR, self.damageG, self.damageB)
        end
        slot[colorKey] = kind
    end
    -- No comparisons, concatenation, tonumber, arithmetic or Lua formatting
    -- on value. SetFormattedText accepts secret arguments even when tainted.
    -- The frame's own alpha is never anything but 1: the fade is an Alpha
    -- animation (no final alpha kept), which leaves it when the animation
    -- stops or finishes.
    text:SetFormattedText(format or (heal and "+%s" or "-%s"), value)
    slot.frame:Show()
end

local function CombatText(frame, event, messageType)
    local self = M
    if not self.active or self.preview or not frame.callbacks[event] then return end
    local kind = KINDS[messageType]
    if not kind then return end
    local heal = kind == 3 or kind == 4
    if kind == SPELL_ALERT then
        -- Blizzard's Spell Alerts option is independent of damage and healing.
        local enabled = C_CVar.GetCVarBool("floatingCombatTextReactives_v2")
        if not S.Public(enabled) or not enabled then return end
    elseif (heal and not self.config.showHealing) or (not heal and not self.config.showDamage) then
        return
    end
    -- This getter is meaningful only inside COMBAT_TEXT_UPDATE: never defer it.
    local first, second = self.api.GetCurrentEventInfo()
    local format
    if kind == SPELL_ALERT then
        if S.Public(first) and (type(first) ~= "string" or first == "") then return end
        format = "<%s>"
    elseif kind >= 5 then
        if S.Public(second) and second == nil then return end
        -- Blizzard's absorb event also requires positive damage. With a
        -- secret amount, the native formatters omit both the zero and sign.
        if kind == ABSORB then
            if S.Public(first) then
                if type(first) ~= "number" or first <= 0 then return end
            elseif TruncateWhenZero and WrapString and (not (NS.Client and NS.Client.SecretCaps)
                or NS.Client.HasSecretCaps(first, NS.Client.SecretCaps.Format)) then
                first = WrapString(TruncateWhenZero(first), "-", "")
                format = "%s"
            end
        end
        kind = 1
    end
    self.cursor = self.cursor % self.config.maxMessages + 1
    local slot = self.slots[self.cursor]
    if slot.playing then slot.animation:Stop() end
    if heal then Paint(self, slot, kind, second) else Paint(self, slot, kind, first, format) end
    slot.animation:Play()
    slot.playing = true
end

local function SetUnit(self, unit)
    local restricted = C_Secrets.ShouldUnitIdentityBeSecret(unit)
    if not S.Public(restricted) or restricted then return false end
    self.api.SetActiveUnit(unit)
    return true
end

local function SelectUnit(self, event)
    -- EXITING fires while the vehicle UI can still be active.
    local vehicle = event ~= "UNIT_EXITING_VEHICLE" and UnitHasVehicleUI("player")
    if not S.Public(vehicle) then return end
    local unit = vehicle and "vehicle" or "player"
    local current = self.api.GetActiveUnit()
    if not S.Public(current) then return end
    if not event then self.previousUnit = current end
    if current == unit or SetUnit(self, unit) then self.ownedUnit = unit end
end

local function UnitChanged(self, event, unit)
    if event == "PLAYER_ENTERING_WORLD" or unit == "player" then SelectUnit(self, event) end
end

local function Preview(self)
    self.preview = S.editMode == true
    if not self.preview then return end
    if self.config.showDamage then Paint(self, self.slots[1], 2, "1234") end
    if self.config.showHealing then Paint(self, self.slots[4], 3, "567") end
end

local function HideBlizzard(self)
    local frame = _G.CombatText
    if not frame then return false end
    -- live/forever CombatText.xml has no OnHide script and no protected
    -- template. Hiding it also suspends Blizzard's otherwise-idle OnUpdate.
    if not frame:IsForbidden() and not frame:IsProtected() then
        self.context:Property(frame, "IsShown", "SetShown", false)
    end
    self.context:RemoveEvent("ADDON_LOADED")
    return true
end

local function NativeLoaded(self, _, addon)
    if addon == "Blizzard_CombatText" then HideBlizzard(self) end
end

function M:Enable()
    self.api = C_CombatText
    Create(self)
    Layout(self)
    -- Suite's declared CVar ownership also recovers after a crash or when
    -- this load-on-demand addon is disabled. Later external changes win.
    self.context:CVar("enableFloatingCombatText", 0)
    if not HideBlizzard(self) then self.context:Event("ADDON_LOADED", NativeLoaded, IN_COMBAT) end
    SelectUnit(self)
    self.context:Event("COMBAT_TEXT_UPDATE", CombatText, DIRECT)
    self.context:Event("PLAYER_ENTERING_WORLD", UnitChanged, IN_COMBAT)
    self.context:Event("UNIT_ENTERED_VEHICLE", UnitChanged, IN_COMBAT, "player")
    self.context:Event("UNIT_EXITING_VEHICLE", UnitChanged, IN_COMBAT, "player")
    Preview(self)
end

function M:Refresh()
    HideBlizzard(self)
    Layout(self)
    Preview(self)
end

function M:HideEditPreview()
    Clear(self)
    self.preview = false
end

function M:Disable()
    Clear(self)
    if self.host then self.host:Hide() end
    if self.previousUnit and self.ownedUnit and self.previousUnit ~= self.ownedUnit then
        local current = self.api.GetActiveUnit()
        if S.Public(current) and current == self.ownedUnit then SetUnit(self, self.previousUnit) end
    end
    self.previousUnit, self.ownedUnit, self.preview = nil, nil, false
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "text", {
        label = "Own combat text", order = 658,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return POINTS[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "width", "fontSize", "distance", "direction" },
        sizeKeys = { "width", "fontSize", "distance" },
    })
end

S.Install(ID, M)
