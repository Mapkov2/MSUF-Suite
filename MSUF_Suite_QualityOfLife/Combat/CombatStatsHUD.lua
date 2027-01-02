local _, P = ...
local NS, S = P.NS, P.Suite
local IN_COMBAT = { inCombat = true }
local M = {}
local ID = "combatStatsHUD"
-- look 6 is Class Style, whose shared palette is QoLVisualStyles[5]; look 5 is Custom.
local CUSTOM_LOOK, CLASS_LOOK, CLASS_PALETTE = 5, 6, 5
-- fps: 1 hidden, 2 below the stats, 3 on its own.
local FPS_HIDDEN, FPS_BELOW, FPS_ALONE = 1, 2, 3
-- valueFormat: percentages, combat ratings, or both on two lines; labelStyle:
-- short or full stat names (MSUF_Suite/Core/Catalog/QualityOfLifeHUD.lua).
local RATINGS, BOTH, FULL_NAMES = 2, 3, 2
local FIELDS = {
    { key = "showCrit", label = "CRIT", full = "Critical strike", read = function() return S.ReadCrit() end },
    { key = "showHaste", label = "HASTE", full = "Haste", rating = "CR_HASTE_MELEE", read = function() return S.ReadHaste() end },
    { key = "showMastery", label = "MASTERY", full = "Mastery", rating = "CR_MASTERY", read = function() return S.ReadMastery() end },
    { key = "showVersatility", label = "VERS", full = "Versatility", rating = "CR_VERSATILITY_DAMAGE_DONE",
        read = function() return S.ReadVersatility() end },
    -- Each extra stat has its own switch and color.
    { key = "showLeech", color = "leechColor", label = "LEECH", full = "Leech", rating = "CR_LIFESTEAL",
        read = function() return S.ReadPercent(S.ReadLeech) end },
    { key = "showAvoidance", color = "avoidanceColor", label = "AVOID", full = "Avoidance", rating = "CR_AVOIDANCE",
        read = function() return S.ReadPercent(GetAvoidance) end },
    { key = "showSpeed", color = "speedColor", label = "SPD", full = "Speed", rating = "CR_SPEED",
        read = function() return S.ReadPercent(GetSpeed) end },
}
-- The text size (fontSize) is the value's. The stat names are LABEL_STEP
-- smaller, but not below MIN_LABEL; the FPS readout is FPS_STEP smaller.
local LABEL_STEP, MIN_LABEL, FPS_STEP = 5, 8, 1

local function Enabled(c, field)
    return c[field.key] == true
end

local function ReadRating(rating)
    if S.Finite(rating) then
        local value = GetCombatRating(rating)
        if S.Finite(value) then return value end
    end
end

local function PaintValue(field, mode, value, rating)
    local vKey = mode ~= RATINGS and (S.Finite(value) and math.floor(value * 10 + .5) or false) or nil
    local rKey = mode ~= 1 and (S.Finite(rating) and math.floor(rating + .5) or false) or nil
    if field.lastMode == mode and field.lastV == vKey and field.lastR == rKey then return end
    field.lastMode, field.lastV, field.lastR = mode, vKey, rKey
    local text
    if mode == RATINGS then
        text = rKey and string.format("%.0f", rKey) or "--"
    elseif mode == BOTH then
        text = (vKey and string.format("%.1f%%", vKey / 10) or "--") .. "\n" .. (rKey and string.format("%.0f", rKey) or "--")
    else
        text = vKey and string.format("%.1f%%", vKey / 10) or "--"
    end
    if field.lastText ~= text then
        field.lastText = text
        field.value:SetText(text)
    end
end

local function Create(self)
    if self.host then return end
    local host = S.CreateFrame("Frame", nil, UIParent)
    host:SetFrameStrata("MEDIUM")
    host:SetSize(300, 42)
    host:EnableMouse(false)
    local bg = S.CreateTexture(host, nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.06, .08, .1, .92)
    local border = S.CreateTexture(host, nil, "BORDER")
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetPoint("BOTTOMLEFT", 0, 0)
    border:SetWidth(2)
    border:SetColorTexture(.85, .68, .36, 1)
    local fields = {}
    for i = 1, #FIELDS do
        local field = { label = S.CreateFontString(host, nil, "OVERLAY"), value = S.CreateFontString(host, nil, "OVERLAY") }
        fields[i] = field
    end
    host:Hide()
    self.host, self.bg, self.border, self.fields = host, bg, border, fields
end

-- The FPS key binding overrides the profile choice for this session only,
-- so it also works in combat and never writes a setting.
local function FPSPlacement(self)
    local wanted = self.fpsSession
    if wanted == nil then wanted = self.config.fps ~= FPS_HIDDEN end
    if not self.active or not (wanted or S.editMode) then return nil end
    if self.config.fps == FPS_BELOW then return FPS_BELOW end
    return FPS_ALONE
end

local function StyleFPS(self)
    local c = self.config
    S.SetStyledFont(self.fpsText, S.ResolveFont(c.fpsFont), c.fontSize - FPS_STEP, NS.PrefixedTextArgs(c, "fps"))
    self.fpsText:SetTextColor(S.RGB(c.fpsColor))
end

local function PaintFPS(self)
    local value = GetFramerate()
    local key = S.Finite(value) and math.floor(value + .5) or false
    if key == self.lastFPS then return end
    self.lastFPS = key
    self.fpsText:SetText(key and string.format(self.fpsFormat, key) or self.fpsUnknown)
end

-- Cold: placement and the sampling ticker follow the settings, the session
-- toggle and Edit Mode, never a stat repaint.
local function UpdateFPS(self)
    -- A new FPS choice replaces the session override, also one made while the module was off.
    if self.fpsChoice ~= self.config.fps then self.fpsChoice, self.fpsSession = self.config.fps, nil end
    local placement = FPSPlacement(self)
    if not placement then
        if self.fpsHost and self.fpsHost.suiteAnchorParent then S.MoverParent(self.fpsHost) end
        self.context:Cancel(PaintFPS)
        if self.fpsHost then self.fpsHost:Hide() end
        return
    end
    if not self.fpsHost then
        self.fpsHost = S.CreateFrame("Frame", nil, UIParent)
        self.fpsHost:SetSize(110, 24)
        S.ApplyHUDLayer(self.fpsHost, self.config.fpsLayer)
        self.fpsText = S.CreateFontString(self.fpsHost, nil, "OVERLAY")
        self.fpsText:SetAllPoints(self.fpsHost)
        StyleFPS(self)
        self.fpsFormat, self.fpsUnknown = S.Text("%.0f FPS"), S.Text("-- FPS")
    end
    self.fpsHost:ClearAllPoints()
    if placement == FPS_BELOW then
        if self.fpsHost.suiteAnchorParent then S.MoverParent(self.fpsHost) end
        self.fpsHost:SetPoint("TOP", self.host, "BOTTOM", 0, -4)
    else
        local target = self.config.fpsFrameAnchor
        local parent = (target or "") ~= "" and S.MoverParent(self.fpsHost, target, "CENTER") or UIParent
        self.fpsHost:SetPoint("CENTER", parent, "CENTER", self.config.fpsX, self.config.fpsY)
    end
    self.fpsHost:SetScale(self.config.scale / 100)
    self.fpsHost:Show()
    PaintFPS(self)
    self.context:Ticker(1, PaintFPS)
end

function S.ToggleCombatStatsFPS()
    if not M.active then
        S.Print(S.Text("Turn on Secondary stats in the MSUF Suite options to use the FPS readout."))
        return
    end
    M.fpsSession = FPSPlacement(M) == nil
    UpdateFPS(M)
end

local function Colors(self)
    local c = self.config
    local muted, accent
    if c.look ~= CUSTOM_LOOK then
        local style = S.QoLPalette(c.look == CLASS_LOOK and CLASS_PALETTE or c.look)
        muted, accent = style.muted, style.accent
    end
    muted = c.labelColor ~= "" and c.labelColor or muted
    accent = c.textColor ~= "" and c.textColor or accent
    for i, field in ipairs(self.fields) do
        if muted then field.label:SetTextColor(S.RGB(muted)) else field.label:SetTextColor(.68, .74, .79) end
        local own = FIELDS[i].color
        if own then
            field.value:SetTextColor(S.RGB(c[own]))
        elseif accent then
            field.value:SetTextColor(S.RGB(accent))
        else
            field.value:SetTextColor(1, .87, .56)
        end
    end
end

local function Layout(self)
    local c = self.config
    local host = self.host
    host:SetSize(c.width, c.valueFormat == BOTH and 58 or 42)
    S.PlaceHost(host, c)
    if self.fpsText then StyleFPS(self) end
    self.bg:SetColorTexture(S.RGB(c.backgroundColor))
    self.bg:SetAlpha(c.opacity / 100)
    self.border:SetColorTexture(S.RGB(c.accentColor))
    S.QoLShapePanel("hud", host, self.bg, self.border)
    Colors(self)
    local active = {}
    self.activeFields = active
    self.valueMode = c.valueFormat == RATINGS and RATINGS or c.valueFormat == BOTH and BOTH or 1
    for i = 1, #FIELDS do
        local definition, field = FIELDS[i], self.fields[i]
        if Enabled(c, definition) then
            field.read, field.rating, field.index = definition.read, definition.rating and _G[definition.rating], i
            active[#active + 1] = field
        end
    end
    local count = #active
    local visible = 0
    local changed = S.QoLTextChanged(self, c)
    local font = changed and (S.ResolveFont(c.font) or S.GlobalFontPath())
    local labelSize = math.max(MIN_LABEL, c.fontSize - LABEL_STEP)
    for i = 1, #FIELDS do
        local field, definition = self.fields[i], FIELDS[i]
        local shown = Enabled(c, definition)
        if changed then
            S.QoLStyleText(field.label, c, font, labelSize)
            S.QoLStyleText(field.value, c, font, c.fontSize)
        end
        field.label:SetText(S.Text(c.labelStyle == FULL_NAMES and definition.full or definition.label))
        field.label:SetShown(shown)
        field.value:SetShown(shown)
        if shown then
            visible = visible + 1
            local x = (visible - .5) * c.width / count
            field.label:ClearAllPoints()
            field.label:SetPoint("TOP", host, "TOPLEFT", x, -5)
            field.value:ClearAllPoints()
            field.value:SetPoint("BOTTOM", host, "BOTTOMLEFT", x, 5)
        else
            PaintValue(field, self.valueMode)
        end
    end
end

-- PLAYER_REGEN_DISABLED arrives before the combat lockdown starts.
local function Wanted(self, event)
    return #self.activeFields > 0 and (S.editMode or not self.config.combatOnly or NS.InCombat(event))
end

local function Update(self, event)
    if not self.active or not self.host then return end
    local visible = Wanted(self, event)
    self.host:SetShown(visible)
    if not visible then return end
    local mode = self.valueMode
    if S.editMode then
        for _, field in ipairs(self.activeFields) do
            local i = field.index
            PaintValue(field, mode, 12.3 + i, 500 + i * 100)
        end
        return
    end
    local fields = self.activeFields
    if mode == RATINGS then
        for i = 1, #fields do
            local field = fields[i]
            local constant = field.rating
            -- Crit selects its rating from the winning percentage.
            if constant == nil then
                local _, dynamicRating = field.read()
                constant = dynamicRating
            end
            PaintValue(field, mode, nil, ReadRating(constant))
        end
    elseif mode == BOTH then
        for i = 1, #fields do
            local field = fields[i]
            local value, dynamicRating = field.read()
            PaintValue(field, mode, value, ReadRating(field.rating or dynamicRating))
        end
    else
        for i = 1, #fields do
            local field = fields[i]
            PaintValue(field, mode, field.read())
        end
    end
end

-- Stat events request one repaint per short window (self.statsJob).
local STATS_DELAY = .05
local function Repaint(self)
    Update(self)
end

local STAT_EVENTS = {
    "COMBAT_RATING_UPDATE", "MASTERY_UPDATE",
    "PLAYER_EQUIPMENT_CHANGED", "PLAYER_DAMAGE_DONE_MODS",
    "PLAYER_SPECIALIZATION_CHANGED",
    "UNIT_STATS", "UNIT_SPELL_HASTE", "UNIT_AURA",
}

local function SyncListeners(self, event)
    local want = Wanted(self, event)
    if want == self.listening then return end
    self.listening = want
    for i = 1, #STAT_EVENTS do
        local name = STAT_EVENTS[i]
        local unit = name:sub(1, 5) == "UNIT_" and "player" or nil
        if want then
            self.context:Event(name, self.statsJob, IN_COMBAT, unit)
        else
            self.context:RemoveEvent(name)
        end
    end
end

local function OnGate(self, event)
    SyncListeners(self, event)
    Update(self, event)
end

function M:Enable()
    self.statsJob = self.context:Coalesce(STATS_DELAY, Repaint)
    Create(self)
    Layout(self)
    self.context:Event("PLAYER_ENTERING_WORLD", OnGate, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_DISABLED", OnGate, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", OnGate, IN_COMBAT)
    SyncListeners(self)
    Update(self)
    UpdateFPS(self)
end

function M:Refresh()
    Layout(self)
    SyncListeners(self)
    Update(self)
    UpdateFPS(self)
end

-- The context's Release stops the repaint and the FPS ticker.
function M:Disable()
    if self.fpsHost then self.fpsHost:Hide() end
    self.listening = nil
    if self.host then self.host:Hide() end
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "fps", {
        label = "FPS", order = 646, getFrame = function() return self.fpsHost end,
        xKey = "fpsX", yKey = "fpsY", point = function() return "CENTER" end,
        visible = function() return FPSPlacement(self) == FPS_ALONE end, sizeKeys = { "scale" },
    })
    S.RegisterOwnedMover(ID, "combat", {
        label = "Secondary stats", order = 645,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return NS.AnchorPoints[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "width", "scale" }, sizeKeys = { "width", "scale" },
    })
end

S.Install(ID, M)
