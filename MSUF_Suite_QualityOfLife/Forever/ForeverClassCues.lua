local _, P = ...
local NS, S = P.NS, P.Suite
if not NS.Client.isForever then return end
-- Two class cues on the same small card: the Mage's Ignite on the target and
-- the Druid's energy after the next shift into Cat Form.
local POINTS = NS.AnchorPoints
local IN_COMBAT = { inCombat = true }
local Public, Finite = S.Public, S.Finite
local WIDTH, HEIGHT = 190, 42

local function Host()
    local host = S.CreateFrame("Frame", nil, UIParent)
    host:SetSize(WIDTH, HEIGHT)
    host:SetFrameStrata("HIGH")
    host:EnableMouse(false)
    return host
end

local function Card(frame, spell, accent)
    local card = { accent = accent }
    card.fill = frame:CreateTexture(nil, "BACKGROUND")
    card.fill:SetAllPoints()
    local stripe = frame:CreateTexture(nil, "BORDER")
    stripe:SetPoint("TOPLEFT")
    stripe:SetPoint("BOTTOMLEFT")
    stripe:SetWidth(3)
    S.QoLColor(stripe, accent)
    card.icon = S.PrepareIconTexture(frame:CreateTexture(nil, "ARTWORK"), true)
    card.icon:SetSize(34, 34)
    card.icon:SetPoint("LEFT", 7, 0)
    card.icon:SetTexture(C_Spell.GetSpellTexture(spell))
    card.title = frame:CreateFontString(nil, "OVERLAY")
    card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 8, -2)
    card.value = frame:CreateFontString(nil, "OVERLAY")
    card.value:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
    return card
end

local function Style(card, detail, config)
    local style, font = S.QoLStyle(config), S.ResolveFont(config.font) or S.GlobalFontPath()
    if card then
        S.QoLColor(card.fill, style.background, .92)
        S.QoLStyleText(card.title, config, font, 12)
        S.QoLStyleText(card.value, config, font, 18)
        local text = config.textColor ~= "" and config.textColor or style.text
        card.title:SetTextColor(S.RGB(text))
        card.value:SetTextColor(S.RGB(text))
    end
    S.QoLStyleText(detail, config, font, 11)
    detail:SetTextColor(S.RGB(style.muted))
end

local function Detail(frame)
    local detail = S.CreateFontString(frame, nil, "OVERLAY")
    detail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 49, 6)
    return detail
end

local function MoverSpec(self, label, order)
    return {
        label = label, order = order,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return POINTS[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "scale" }, sizeKeys = { "scale" },
    }
end

------------------------------------------------------------------ Ignite
-- The client's aura container owns the card, icon, bar and clock, so they
-- also work while auras are restricted. The damage of a tick shows only
-- while the client lets addons read the aura.
local IGNITE, TICKS, FILTER = 412538, 2, "HARMFUL|PLAYER"
local Ignite = {}

local function ReadTick(self)
    local aura = C_UnitAuras.GetAuraDataBySpellName("target", self.name, FILTER)
    local tick
    self.instance = nil
    if Public(aura) and type(aura) == "table" and canaccesstable(aura) then
        self.instance = Finite(aura.auraInstanceID) and aura.auraInstanceID or nil
        local total = Public(aura.points) and type(aura.points) == "table" and aura.points[1]
        if Finite(total) and total > 0 then tick = math.floor(total / TICKS + .5) end
    end
    if self.tick == tick then return end
    self.tick = tick
    self.detail:SetText(tick and S.Text("%s per tick"):format(BreakUpLargeNumbers(tick)) or "")
end

local function Listed(ids, instance)
    if not Public(ids) or type(ids) ~= "table" then return false end
    for i = 1, #ids do
        if Public(ids[i]) and ids[i] == instance then return true end
    end
    return false
end

-- Most aura events of a fight name other effects: they read nothing.
local function NamesIgnite(self, info)
    if not Public(info) or type(info) ~= "table" or info.isFullUpdate then return true end
    local added = info.addedAuras
    if Public(added) and type(added) == "table" then
        for i = 1, #added do
            local id = Public(added[i]) and added[i].spellId
            if Public(id) and id == IGNITE then return true end
        end
    end
    return self.instance ~= nil and (Listed(info.updatedAuraInstanceIDs, self.instance)
        or Listed(info.removedAuraInstanceIDs, self.instance))
end

local function AuraChanged(self, _, _, info)
    if NamesIgnite(self, info) then ReadTick(self) end
end

local function WatchTick(self)
    local secret = C_Secrets.ShouldAurasBeSecret()
    if Public(secret) and secret == false then
        self.context:Event("UNIT_AURA", AuraChanged, IN_COMBAT, "target")
        ReadTick(self)
    else
        self.context:RemoveEvent("UNIT_AURA")
        self.instance, self.tick = nil, nil
        self.detail:SetText("")
    end
end

-- The event comes before a restriction starts: look again on the next frame.
local function RestrictionChanged(self) self.context:After(0, WatchTick) end

-- A new target under the same unit token sends no aura event.
local function TargetChanged(self)
    if self.container then self.container:UpdateAllAuras() end
    WatchTick(self)
end

local function FillButton(self, button)
    button:SetAllPoints(self.host)
    button:SetMouseClickEnabled(false)
    button:SetMouseMotionEnabled(false)
    local card = Card(button, IGNITE, "ff7a2e")
    card.title:SetText(self.name)
    local bar = CreateFrame("StatusBar", nil, button)
    bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 3, 0)
    bar:SetPoint("BOTTOMRIGHT")
    bar:SetHeight(3)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(1, .48, .18)
    self.live = card
    Style(card, self.detail, self.config)
    button:SetIcon(card.icon)
    button:SetDurationBar(bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
    local up = Enum.NumericRuleFormatRounding.Up
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:SetBreakpoints({ { threshold = 0, format = "%.1f", rounding = up, step = .1 } })
    button:SetDurationText(card.value, { textFormatter = formatter })
end

local function BuildIgnite(self)
    if self.container or not self.active then return end
    if NS.IsCombatLocked() then
        S.Queue("igniteTracker")
        return
    end
    if NS.Client.AuraBuildBlocked() then
        NS.Client.AfterAuraBuild(self, BuildIgnite)
        return
    end
    local container = CreateFrame("AuraContainer", nil, self.host, "CustomAuraContainerTemplate")
    NS.Client.RealAurasOnly(container)
    container:SetAllPoints(self.host)
    container:SetUnit("target")
    container:AddAuraSlot("ignite", FILTER, {
        candidateFilters = { includeSpellIDs = { [IGNITE] = true } },
        initializeFrame = function(button) FillButton(self, button) end,
    })
    self.container = container
end

function Ignite:Refresh()
    if NS.IsCombatLocked() then
        S.Queue("igniteTracker")
        return
    end
    BuildIgnite(self)
    if self.container then self.container:SetEnabled(true) end
    S.PlaceHost(self.host, self.config)
    Style(self.live, self.detail, self.config)
    Style(self.sampleCard, self.detail, self.config)
    self.sample:SetShown(S.editMode == true)
end

-- The sample lies over the real card, which stays live: combat can close Edit
-- Mode before the settings apply again.
function Ignite:HideEditPreview() self.sample:Hide() end

function Ignite:Enable()
    self.name = C_Spell.GetSpellName(IGNITE) or "Ignite"
    if not self.host then
        self.host = Host()
        self.sample = S.CreateFrame("Frame", nil, self.host)
        self.sample:SetAllPoints()
        self.sample:SetFrameLevel(self.host:GetFrameLevel() + 8)
        self.sampleCard = Card(self.sample, IGNITE, "ff7a2e")
        self.sampleCard.title:SetText(self.name)
        self.sampleCard.value:SetText("3.4")
        local top = S.CreateFrame("Frame", nil, self.host)
        top:SetAllPoints()
        top:SetFrameLevel(self.host:GetFrameLevel() + 10)
        self.detail = Detail(top)
    end
    self:Refresh()
    self.host:Show()
    self.context:Event("PLAYER_TARGET_CHANGED", TargetChanged, IN_COMBAT)
    self.context:Event("ADDON_RESTRICTION_STATE_CHANGED", RestrictionChanged, IN_COMBAT)
    self.context:Event("PLAYER_ENTERING_WORLD", TargetChanged, IN_COMBAT)
    TargetChanged(self)
end

-- The controller stops a module only outside combat lockdown (S.Apply).
function Ignite:Disable()
    NS.Client.CancelAuraBuild(self)
    self.instance, self.tick = nil, nil
    if not self.host then return end
    self.detail:SetText("")
    if self.container then self.container:SetEnabled(false) end
    self.sample:Hide()
    self.host:Hide()
end

function Ignite:RegisterMovers()
    S.RegisterOwnedMover("igniteTracker", "cue", MoverSpec(self, "Ignite tracker", 651))
end
S.Install("igniteTracker", Ignite)

------------------------------------------------------------------ powershift
-- Furor (client text, 1.60.1): Cat Form restores 20% per rank of the energy
-- held when last in Cat Form, plus 2 per rank for each second spent outside
-- Bear Form, up to 20 per rank: after ten seconds it is always the limit.
-- Energy and mana can be secret, so Blizzard's curves do all the sums. Each
-- energy change in Cat Form reads the result for 0 to 10 seconds away once.
local CAT, CAT_FORM, BEAR_FORM, DIRE_BEAR_FORM = 768, 1, 5, 8
local FUROR, FULL = 17056, 10
local MANA, ENERGY = Enum.PowerType.Mana, Enum.PowerType.Energy
local Shift = {}

local function Table(value) return Public(value) and type(value) == "table" and value or nil end

-- Furor's node in the talent tree, looked up once: the tree never changes.
local furorNode
local function FindFuror(config)
    local info = Table(C_Traits.GetConfigInfo(config))
    local tree = info and Table(info.treeIDs) and info.treeIDs[1]
    local nodes = Finite(tree) and Table(C_Traits.GetTreeNodes(tree))
    for i = 1, nodes and #nodes or 0 do
        local node = Table(C_Traits.GetNodeInfo(config, nodes[i]))
        local entries = node and Table(node.entryIDs)
        for j = 1, entries and #entries or 0 do
            local entry = Table(C_Traits.GetEntryInfo(config, entries[j]))
            local definition = entry and Finite(entry.definitionID) and Table(C_Traits.GetDefinitionInfo(entry.definitionID))
            local spell = definition and definition.spellID
            if Finite(spell) and spell == FUROR then return nodes[i] end
        end
    end
end

-- The learned rank; nil while the client has no talents to read.
local function Rank()
    local group = C_SpecializationInfo.GetActiveSpecGroup()
    local config = Finite(group) and C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group)
    if not Finite(config) or config <= 0 then return end
    furorNode = furorNode or FindFuror(config)
    local node = furorNode and Table(C_Traits.GetNodeInfo(config, furorNode))
    return node and Finite(node.currentRank) and node.currentRank or nil
end

local function CatCost()
    local costs = Table(C_Spell.GetSpellPowerCost(CAT))
    for i = 1, costs and #costs or 0 do
        local entry = costs[i]
        if Public(entry.type) and entry.type == MANA and Finite(entry.cost) and entry.cost > 0 then return entry.cost end
    end
end

-- Held energy to the energy after a shift, one curve per second away; mana to
-- the number of shifts it pays for.
local function EnergyCurves(rank)
    local curves, cap = {}, 20 * rank
    for seconds = 0, FULL do
        local gained = 2 * rank * seconds
        local curve = C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Linear)
        curve:AddPoint(0, gained)
        if gained > 0 and gained < cap then curve:AddPoint(1 - gained / cap, cap) end
        curve:AddPoint(1, cap)
        curves[seconds] = curve
    end
    return curves
end
local function ShiftCurve()
    local cost, maximum = CatCost(), UnitPowerMax("player", MANA)
    if not cost or not Finite(maximum) or maximum < cost then return end
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    for shifts = 0, math.floor(maximum / cost) do
        curve:AddPoint(math.max(0, shifts * cost / maximum - 1e-5), shifts)
    end
    return curve
end

local Tick
local function Paint(self)
    if not self.shown then return end
    local away = self.away + (self.since and GetTime() - self.since or 0)
    local seconds = math.min(FULL, math.floor(away))
    local cap = 20 * self.rank
    local energy
    if self.known then energy = self.energy[seconds] elseif seconds == FULL then energy = cap end
    if self.painted ~= seconds then
        self.painted = seconds
        if Public(energy) and energy == nil then
            -- Not in Cat Form since the login: what was held is unknown.
            self.card.value:SetText(seconds > 0 and "+" .. 2 * self.rank * seconds or "?")
        else
            self.card.value:SetFormattedText("%d", energy)
        end
    end
    -- Energy grows only outside Cat and Bear Form and only up to the limit.
    local grows = self.since ~= nil and seconds < FULL and not (Finite(energy) and energy >= cap)
    if grows ~= (self.ticking == true) then
        self.ticking = grows
        if grows then self.context:Ticker(.5, Tick) else self.context:Cancel(Tick) end
    end
end
Tick = function(self) Paint(self) end

local function PaintShifts(self)
    if not self.shown then return end
    if self.shiftCurve then
        self.detail:SetFormattedText(S.Text("Shifts left: %d"), UnitPowerPercent("player", MANA, false, self.shiftCurve))
    else
        self.detail:SetText("")
    end
end

local function ReadEnergy(self)
    local energy, curves = self.energy, self.curves
    for seconds = 0, FULL do
        energy[seconds] = UnitPowerPercent("player", ENERGY, false, curves[seconds])
    end
    self.known, self.painted = true, nil
end

local function PowerChanged(self, _, _, token)
    if not Public(token) then return end
    if token == "MANA" then
        PaintShifts(self)
    elseif token == "ENERGY" and self.form == CAT_FORM then
        ReadEnergy(self)
        Paint(self)
    end
end

local function FormChanged(self)
    local form = GetShapeshiftFormID()
    if not Public(form) then return end
    if form == self.form and self.formRead then return end
    local now = GetTime()
    if self.since then self.away = self.away + now - self.since end
    if form == CAT_FORM then
        self.away = 0
        ReadEnergy(self)
    end
    self.form, self.formRead = form, true
    local pauses = form == CAT_FORM or form == BEAR_FORM or form == DIRE_BEAR_FORM
    self.since = not pauses and now or nil
    Paint(self)
end

local function Visibility(self, event)
    local editing = S.editMode == true and not NS.InCombat(event)
    local shown = editing or self.rank > 0 and (not self.config.combatOnly or NS.InCombat(event)) or false
    self.host:SetShown(shown)
    self.shown = shown
    if shown then
        Paint(self)
        PaintShifts(self)
    elseif self.ticking then
        self.ticking = nil
        self.context:Cancel(Tick)
    end
end

-- Login, a new talent or level, or more mana. Without Furor only this stays.
local function Learned(self)
    local rank = Rank() or self.rank
    if rank ~= self.rank then
        self.rank, self.curves = rank, rank > 0 and EnergyCurves(rank) or nil
        self.known, self.painted = nil, nil
        if rank > 0 and self.form == CAT_FORM then ReadEnergy(self) end
    end
    if rank > 0 then
        self.shiftCurve = ShiftCurve()
        self.context:Event("UPDATE_SHAPESHIFT_FORM", FormChanged, IN_COMBAT)
        self.context:Event("UNIT_POWER_UPDATE", PowerChanged, IN_COMBAT, "player")
        FormChanged(self)
    else
        self.context:RemoveEvent("UPDATE_SHAPESHIFT_FORM")
        self.context:RemoveEvent("UNIT_POWER_UPDATE")
        self.formRead, self.since, self.away = nil, nil, 0
    end
    Visibility(self)
end

function Shift:Refresh()
    S.PlaceHost(self.host, self.config)
    Style(self.card, self.detail, self.config)
    Visibility(self)
end

function Shift:Enable()
    if not self.host then
        self.host = Host()
        self.card = Card(self.host, CAT, "ffd24a")
        self.card.title:SetText(S.Text("Energy after shifting"))
        self.detail = Detail(self.host)
    end
    self.away, self.since, self.formRead, self.rank = 0, nil, nil, 0
    self.energy, self.known, self.painted = self.energy or {}, nil, nil
    local learned = self.context:Coalesce(.5, Learned)
    self.context:Event("SPELLS_CHANGED", learned, IN_COMBAT)
    self.context:Event("TRAIT_CONFIG_UPDATED", learned, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_DISABLED", Visibility, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", Visibility, IN_COMBAT)
    self.context:Event("UNIT_MAXPOWER", learned, IN_COMBAT, "player")
    self:Refresh()
    Learned(self)
end

function Shift:Disable()
    self.ticking, self.shown = nil, nil
    if self.host then self.host:Hide() end
end

function Shift:RegisterMovers()
    S.RegisterOwnedMover("powershiftPreview", "cue", MoverSpec(self, "Powershift preview", 652))
end
S.Install("powershiftPreview", Shift)
