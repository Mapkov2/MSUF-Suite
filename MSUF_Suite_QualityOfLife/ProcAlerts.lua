local _, P = ...
local NS, S = P.NS, P.Suite
local HUD = NS.HUDVisibility
local ID, MAX_CUES = "procAlerts", 6
local GLOW_SHOW, GLOW_HIDE = "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE"
local IN_COMBAT = { inCombat = true }
local SHOW_EVENTS = { GLOW_SHOW, GLOW_HIDE, "PLAYER_ENTERING_WORLD", "PLAYER_DEAD" }
local SHOW_ALL, FILTER_LIST = 1, 2
local WHITE = "Interface\\Buttons\\WHITE8x8"
local CUE_WIDTH, CUE_HEIGHT, GAP = 128, 44, 6
-- The style choice: static anchors set once per refresh, so every style costs the same per proc.
-- icon: its size ("fill": inset in the frame, the line behind it as a border; nil: none). font: the
-- name's size (nil: no name); textY puts the name under the icon. line: bottom, left or border.
-- card: the dark fill. tint: the name takes the proc colour.
local CARD = 1
local STYLES = {
    { width = CUE_WIDTH, height = CUE_HEIGHT, icon = 27, iconAt = "LEFT", iconX = 7, iconY = 1, font = 12, card = true },
    { width = CUE_HEIGHT, height = CUE_HEIGHT, icon = "fill", line = "border" },
    { width = 150, height = 24, icon = 18, iconAt = "LEFT", iconX = 6, iconY = 0, font = 11, line = "left", card = true },
    { width = 240, height = 34, icon = 24, iconAt = "LEFT", iconX = 8, iconY = 0, font = 15, justify = "CENTER", card = true },
    { width = 84, height = 80, icon = 50, iconAt = "TOP", iconX = 0, iconY = -6, font = 11, textY = -60,
        justify = "CENTER", card = true },
    { width = 200, height = 24, font = 16, justify = "CENTER", tint = true },
}
local SAMPLES = { "Interface\\Icons\\Spell_Nature_Lightning", "Interface\\Icons\\Spell_Holy_InnerFire" }
local MAX_GLOWS = 40
local Module = { cues = {}, activeBySpell = {}, spellFilter = {}, auraIDs = {}, glows = {}, glowOrder = {},
    silentSpells = {}, shown = 0 }

local function SpellID(value)
    return S.Finite(value) and value > 0 and value <= 2147483647 and math.floor(value) == value
end

local function CreateCue(host)
    local frame = S.CreateFrame("Frame", nil, host)
    frame:SetSize(CUE_WIDTH, CUE_HEIGHT)
    frame:EnableMouse(false)
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(frame)
    background:SetColorTexture(.055, .075, .1, .93)
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", 0, 0)
    line:SetHeight(2)
    local icon = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    S.PrepareIconTexture(icon, true)
    local text = frame:CreateFontString(nil, "OVERLAY")
    text:SetWordWrap(false)
    local cooldown = S.CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
    cooldown:SetAllPoints(icon)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(false)
    cooldown:Hide()
    local stacks = cooldown:CreateFontString(nil, "OVERLAY")
    stacks:SetPoint("BOTTOMRIGHT", cooldown, "BOTTOMRIGHT", 1, -1)
    local pulse = line:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(.35)
    fade:SetDuration(.44)
    fade:SetSmoothing("IN_OUT")
    frame:Hide()
    return { frame = frame, background = background, line = line, icon = icon, text = text, pulse = pulse,
        fade = fade, cooldown = cooldown, cooldowns = { cooldown }, stacks = stacks }
end

local function StyleOf(config)
    return STYLES[config.style] and config.style or CARD
end

local function StyleText(view, config, style)
    local spec = STYLES[style]
    local color = config.textColor
    if not color or color == "" then color = spec.tint and config.color or "ffffff" end
    if not S.QoLTextChanged(view, config, color) and view.stackColor == config.stackColor and view.nameSize == spec.font then
        return
    end
    view.stackColor, view.nameSize = config.stackColor, spec.font
    local font = S.ResolveFont(config.font) or S.GlobalFontPath()
    local r, g, b = S.RGB(color)
    local sr, sg, sb = S.RGB(config.stackColor)
    for _, cue in ipairs(view.cues) do
        -- The icon-only style hides the name but still assigns text.
        S.QoLStyleText(cue.stacks, config, font, 11)
        S.QoLStyleText(cue.text, config, font, spec.font or 12)
        cue.stacks:SetTextColor(sr, sg, sb)
        cue.text:SetTextColor(r, g, b)
    end
end

local function ApplyStyle(cue, style)
    if cue.style == style then return end
    cue.style = style
    local spec, frame, icon, line, text = STYLES[style], cue.frame, cue.icon, cue.line, cue.text
    frame:SetSize(spec.width, spec.height)
    icon:ClearAllPoints()
    line:ClearAllPoints()
    text:ClearAllPoints()
    cue.background:SetShown(spec.card == true)
    icon:SetShown(spec.icon ~= nil)
    text:SetShown(spec.font ~= nil)
    if spec.icon == "fill" then
        icon:SetPoint("TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", -2, 2)
    elseif spec.icon then
        icon:SetPoint(spec.iconAt, spec.iconX, spec.iconY)
        icon:SetSize(spec.icon, spec.icon)
    end
    if spec.line == "border" then
        line:SetAllPoints(frame)
    elseif spec.line == "left" then
        line:SetPoint("TOPLEFT", 0, 0)
        line:SetPoint("BOTTOMLEFT", 0, 0)
        line:SetWidth(3)
    else
        line:SetPoint("BOTTOMLEFT", 0, 0)
        line:SetPoint("BOTTOMRIGHT", 0, 0)
        line:SetHeight(2)
    end
    if not spec.font then return end
    text:SetJustifyH(spec.justify or "LEFT")
    if spec.textY then
        text:SetPoint("TOPLEFT", 4, spec.textY)
        text:SetPoint("TOPRIGHT", -4, spec.textY)
    elseif spec.icon then
        text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        text:SetPoint("RIGHT", -5, 0)
    else
        text:SetPoint("LEFT", 4, 0)
        text:SetPoint("RIGHT", -4, 0)
    end
end

local function Lay(host, cues, n, style)
    local spec = STYLES[style]
    host:SetSize(n * spec.width + (n - 1) * GAP, spec.height)
    for index = 1, n do
        local frame = cues[index].frame
        frame:ClearAllPoints()
        frame:SetPoint("LEFT", host, "LEFT", (index - 1) * (spec.width + GAP), 0)
    end
end

local function Prepare(self)
    if self.host then return end
    local host = S.CreateFrame("Frame", nil, UIParent)
    host:SetSize(CUE_WIDTH, CUE_HEIGHT)
    host:SetFrameStrata("HIGH")
    host:EnableMouse(false)
    host:Hide()
    self.host = host
    for index = 1, MAX_CUES do self.cues[index] = CreateCue(host) end
end

local function Paint(cue, config, texture, name)
    cue.icon:SetTexture(texture)
    cue.text:SetText(name)
    local r, g, b = S.RGB(config.color)
    cue.line:SetColorTexture(r, g, b, 1)
    cue.frame:Show()
    if config.pulse and not cue.pulse:IsPlaying() then
        cue.fade:SetDuration(config.pulseSpeed / 1000)
        cue.pulse:Play()
    end
end

local function WipeCue(cue)
    cue.pulse:Stop()
    cue.line:SetAlpha(1)
    cue.frame:Hide()
    cue.cooldown:Clear()
    cue.cooldown:Hide()
    cue.stacks:Hide()
    cue.spell, cue.start, cue.duration, cue.count, cue.hasAura = nil, nil, nil, nil, nil
end

local function Clear(self)
    for index = 1, self.shown do WipeCue(self.cues[index]) end
    wipe(self.activeBySpell)
    self.shown = 0
    self.host:Hide()
end

local function HUDHidden(self)
    return HUD ~= nil and not self.preview and HUD.Factor(ID) <= 0
end

local function Arrange(self)
    local n = self.shown
    if n == 0 or HUDHidden(self) then
        for index = 1, n do self.cues[index].pulse:Stop() end
        self.host:Hide()
        return
    end
    Lay(self.host, self.cues, n, self.style)
    self.host:SetAlpha(HUD and not self.preview and HUD.Factor(ID) or 1)
    self.host:Show()
end

local function Remove(self, spell)
    local position = self.activeBySpell[spell]
    if not position then return end
    self.activeBySpell[spell] = nil
    local cue = self.cues[position]
    WipeCue(cue)
    local count = self.shown
    for index = position, count - 1 do
        local nextCue = self.cues[index + 1]
        self.cues[index] = nextCue
        self.activeBySpell[nextCue.spell] = index
    end
    self.cues[count] = cue
    self.shown = count - 1
    return true
end

local function Add(self, spell, silent)
    local position = self.shown + 1
    if position > MAX_CUES then return end
    local name = S.PublicText(C_Spell.GetSpellName(spell))
    if not name or name == "" then return end
    local texture = C_Spell.GetSpellTexture(spell)
    if not S.Public(texture) or not texture then texture = WHITE end
    local cue = self.cues[position]
    cue.spell = spell
    self.activeBySpell[spell] = position
    self.shown = position
    Paint(cue, self.config, texture, name)
    if self.config.sound and not silent then
        local now = GetTime()
        if now >= (self.soundAt or 0) then
            self.soundAt = now + .35
            S.QoLWarningSound(self.config.soundChoice)
        end
    end
    return cue
end

local function Aura(self, spell)
    local id = self.auraIDs[spell] or spell
    if not (C_Secrets and C_Secrets.ShouldSpellAuraBeSecret
        and C_UnitAuras.GetPlayerAuraBySpellID and canaccesstable) then return end
    local restricted = C_Secrets.ShouldSpellAuraBeSecret(id)
    if not S.Public(restricted) or restricted ~= false then return end
    local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
    if not S.Public(aura) or type(aura) ~= "table" or not canaccesstable(aura) then return end
    local applications, expiration, duration = aura.applications, aura.expirationTime, aura.duration
    local count = S.Finite(applications) and math.min(99, applications) or nil
    if S.Finite(expiration) and S.Finite(duration) and duration > 0 and expiration > duration then
        return count, expiration - duration, duration
    end
    return count
end

local function DisplayAura(cue, count, start, duration)
    local cd = cue.cooldown
    if cue.start ~= start or cue.duration ~= duration then
        cue.start, cue.duration = start, duration
        if duration then cd:SetCooldown(start, duration) else cd:Clear() end
    end
    if cue.count ~= count then
        cue.count = count
        cue.stacks:SetShown(count ~= nil and count > 1)
        if count and count > 1 then cue.stacks:SetText(count) end
    end
    local shown = duration ~= nil or count ~= nil and count > 1
    if cue.hasAura ~= shown then
        cue.hasAura = shown
        cd:SetShown(shown)
    end
end

local function RefreshCues(self, silent)
    if self.preview then return end
    if HUDHidden(self) then
        if self.shown > 0 then Clear(self) end
        return
    end
    local moved
    local needsAura, details, threshold = self.needsAura, self.showAura, self.stackThreshold
    local all, order = self.config.mode == SHOW_ALL, self.glowOrder
    for index = 1, #order do
        local spell = order[index]
        local position = self.activeBySpell[spell]
        if (all or self.spellFilter[spell]) and (position or self.shown < MAX_CUES) then
            local count, start, duration
            if needsAura then count, start, duration = Aura(self, spell) end
            if count and threshold > count then
                if position then moved = Remove(self, spell) or moved end
            else
                local quiet = silent == true or self.silentSpells[spell] == true
                local cue = position and self.cues[position] or Add(self, spell, quiet)
                if cue then
                    self.silentSpells[spell] = nil
                    if not position then moved = true end
                    -- The timer and stacks sit on the icon: the Text style has none.
                    if details then DisplayAura(cue, count, start, duration) end
                elseif self.config.auraDetails then
                    -- A restricted name or icon may become readable later.
                    self.retryCue = true
                    if quiet then self.silentSpells[spell] = true end
                end
            end
        end
    end
    if moved then Arrange(self) end
end

local OnAura

local function WatchAuras(self)
    local watch = false
    if not self.preview and not HUDHidden(self) and (self.needsAura or self.retryCue == true) then
        local all, order = self.config.mode == SHOW_ALL, self.glowOrder
        for index = 1, #order do
            if all or self.spellFilter[order[index]] then watch = true break end
        end
    end
    if watch == self.watching then return end
    self.watching = watch
    if watch then
        self.context:Event("UNIT_AURA", OnAura, IN_COMBAT, "player")
        self.context:Event("ADDON_RESTRICTION_STATE_CHANGED", OnAura, IN_COMBAT)
    else
        self.context:RemoveEvent("UNIT_AURA")
        self.context:RemoveEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end
end

OnAura = function(self)
    if not self.retryCue then return RefreshCues(self, false) end
    self.retryCue = nil
    RefreshCues(self, false)
    WatchAuras(self)
end

local function OnGlow(self, event, spell)
    if not SpellID(spell) then return end
    if event == GLOW_HIDE then
        if not self.glows[spell] then return end
        self.glows[spell] = nil
        self.silentSpells[spell] = nil
        for index = 1, #self.glowOrder do
            if self.glowOrder[index] == spell then table.remove(self.glowOrder, index) break end
        end
        if Remove(self, spell) then Arrange(self) end
    elseif not self.glows[spell] and #self.glowOrder < MAX_GLOWS then
        self.glows[spell] = true
        self.glowOrder[#self.glowOrder + 1] = spell
    else
        return
    end
    self.retryCue = nil
    if self.glowOrder[1] then RefreshCues(self, false) end
    WatchAuras(self)
end

local function ResetGlows(self)
    self.retryCue = nil
    wipe(self.glows)
    wipe(self.glowOrder)
    wipe(self.silentSpells)
    WatchAuras(self)
    if not self.preview then Clear(self) end
end

local function RefreshFilter(self)
    wipe(self.spellFilter)
    wipe(self.auraIDs)
    for text in self.config.spells:gmatch("[^,%s]+") do
        local id = tonumber(text)
        if SpellID(id) then self.spellFilter[id] = true end
    end
    for spell, aura in self.config.auraOverrides:gmatch("(%d+):(%d+)") do
        local id, auraID = tonumber(spell), tonumber(aura)
        if SpellID(id) and SpellID(auraID) then self.auraIDs[id] = auraID end
    end
end

function Module:Refresh()
    Prepare(self)
    local config = self.config
    local style = StyleOf(config)
    self.style = style
    -- Text has no timer or stack label. A minimum still needs aura changes
    -- while a native glow is below its threshold.
    local details = config.auraDetails
    self.showAura = details and STYLES[style].icon ~= nil
    self.stackThreshold = details and config.minimumStacks or 0
    self.needsAura = self.showAura or self.stackThreshold > 0
    self.retryCue = nil
    wipe(self.silentSpells)
    -- STYLE > Shapes: each cue card clipped to the combat helpers' shape, once per refresh.
    local cues = self.cues
    local panel, icon = S.QoLShapePanel, S.QoLShapeIcon
    StyleText(self, config, style)
    for i = 1, #cues do
        local cue = cues[i]
        ApplyStyle(cue, style)
        panel("combat", cue.frame, cue.background, cue.line)
        icon("combat", cue.frame, cue.icon, cue.cooldowns)
    end
    Clear(self)
    RefreshFilter(self)
    S.PlaceHost(self.host, config)
    self.preview = S.editMode == true
    if self.preview then
        self.shown = 1
        Paint(self.cues[1], self.config, "Interface\\Icons\\Spell_Nature_Lightning", S.Text("Proc alert"))
        Arrange(self)
    elseif self.glowOrder[1] then
        RefreshCues(self, true)
    end
    WatchAuras(self)
end

function Module:Enable()
    self:Refresh()
    for index = 1, #SHOW_EVENTS do
        local event = SHOW_EVENTS[index]
        self.context:Event(event, index <= 2 and OnGlow or ResetGlows, IN_COMBAT)
    end
end

function Module:Disable()
    self.watching = false
    self.retryCue = nil
    wipe(self.glows)
    wipe(self.glowOrder)
    wipe(self.silentSpells)
    if self.host then Clear(self) end
end

-- Menu sample (Pages/QualityOfLife/QualityOfLifePreview.lua): two cues in the chosen style, the second with stacks.
function S.DrawProcAlertsPreview(parent, config, _, viewport)
    local view = parent.suiteProcAlertsPreview
    if not view then
        view = { host = S.CreateFrame("Frame", nil, parent), cues = {} }
        view.host:EnableMouse(false)
        for index = 1, #SAMPLES do view.cues[index] = CreateCue(view.host) end
        parent.suiteProcAlertsPreview = view
    end
    local style = StyleOf(config)
    StyleText(view, config, style)
    for index, cue in ipairs(view.cues) do
        ApplyStyle(cue, style)
        S.QoLShapePanel("combat", cue.frame, cue.background, cue.line)
        S.QoLShapeIcon("combat", cue.frame, cue.icon, cue.cooldowns)
        WipeCue(cue)
        Paint(cue, config, SAMPLES[index], S.Text("Proc alert"))
        if index == 2 and config.auraDetails and STYLES[style].icon then DisplayAura(cue, 3) end
    end
    Lay(view.host, view.cues, #view.cues, style)
    if viewport then
        local width, height = view.host:GetSize()
        view.host:SetScale(math.min(viewport.scale, viewport.width / width, viewport.height / height))
    end
    view.host:Show()
    return view.host
end

function Module:RegisterMovers()
    S.RegisterOwnedMover(ID, "alerts", {
        label = "Proc alerts",
        order = 610,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", point = function() return "CENTER" end,
        sizeKeys = { "scale" },
    })
end

if HUD then
    HUD.Register(ID, function()
        if not (Module.active and Module.host) then return end
        if HUDHidden(Module) then
            Clear(Module)
            WatchAuras(Module)
            return
        end
        if Module.glowOrder[1] and not Module.preview then RefreshCues(Module, true) end
        WatchAuras(Module)
        if Module.shown > 0 then Module.host:SetAlpha(Module.preview and 1 or HUD.Factor(ID)) end
    end)
end

S.Install(ID, Module)
