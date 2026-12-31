local _, P = ...
local NS, S = P.NS, P.Suite
local Appearance = P.Appearance
local GoldLedger = P.GoldLedger
local Gold = NS.GoldLedger
local Standard = P.DataTextStandard
local Extra = P.DataTextSources
local Actions = P.DataTextActions
local Compass, CompassSlots = NS.Compass, P.DataTextCompass
local Visibility = P.DataTextBarVisibility
local healthBars, ReadHealthAlpha, GateHealth = Visibility.healthBars, Visibility.ReadHealthAlpha, Visibility.GateHealthBar
local M = P.DataTexts
local Bars, BarKeys = P.DataTextBars, P.DataTextBarKeys
local ID = "dataTexts"
local IN_COMBAT = { inCombat = true }
local OUTLINES = { "OUTLINE", "THICKOUTLINE", "", "MONOCHROME,OUTLINE" }
local ALIGN = { "LEFT", "CENTER", "RIGHT" }
local Snap, ApplyColor = Appearance.Snap, Appearance.Color
local PrepareProgress, PaintProgress = NS.PrepareDataTextProgress, NS.PaintDataTextProgress
local SOURCES, SAMPLED, INTERVAL = Standard.SOURCES, Standard.SAMPLED, Standard.INTERVAL
local READER, EVENT_SOURCES = Standard.READER, Standard.EVENT_SOURCES
local SAMPLES, SampleText = Standard.SAMPLES, Standard.SampleText
local FPS, TELEMETRY, LATENCY_KEYS = Standard.FPS, Standard.TELEMETRY, Standard.LATENCY_KEYS
local NO_VALUE = P.NO_VALUE
local Finite = S.Finite
local VISIBILITY, LAYOUT, DOCK, CLOCK = NS.DataTextVisibility, NS.DataTextLayout, NS.DataTextDock, NS.DataTextClockSource
-- Rebind alternates between two active-source sets and reuses its event set.
local activeSetA, activeSetB, wantedEvents = {}, {}, {}
local targets, targetPool = {}, {}
-- Unit events the places read for the player only; group members' spec
-- swaps (PLAYER_SPECIALIZATION_CHANGED carries their unit) never arrive.
local PLAYER_UNIT_EVENTS = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true, PLAYER_SPECIALIZATION_CHANGED = true,
    UNIT_STATS = true, UNIT_SPELL_HASTE = true }
local function Clear(t)
    for key in pairs(t) do t[key] = nil end
end

local function RecycleTargets(active)
    for key, list in pairs(targets) do
        if not active or not active[key] then
            Clear(list)
            targets[key] = nil
            targetPool[#targetPool + 1] = list
        end
    end
end

local function BindTarget(active, key, button)
    local list = targets[key]
    if not list then
        list = table.remove(targetPool) or {}
        targets[key] = list
    end
    list[#list + 1] = button
    active[key] = true
end

local function Format(key)
    if Extra.Has(key) then return Extra.Format(key, M.config) end
    return Standard.Format(key)
end

local function Visible(bar)
    if not bar.frame:IsVisible() then return false end
    if S.editMode then return true end
    if bar.publicVisible == false then return false end
    if M.config[bar.visibilityKey] == VISIBILITY.MOUSEOVER then return bar.hover == true end
    return bar.frame:GetAlpha() > 0
end


local function Layout(bar, valueChanged)
    P.DataTextGeometry.Layout(bar, M.config, Extra, valueChanged)
end

local function PaintSlot(bar, button, key, label, value, severity, alternate, rested)
    if button == bar.badge then
        button.text = bar.display(label, value, severity, bar.style, key, alternate)
        return false
    end
    local text, display = bar.display(label, value, severity, button.slotStyle or bar.style,
        button.extra and button.extra.kind or key, alternate)
    local changed = button.display ~= display
    local previousWidth = button.layoutTextWidth
    if changed then
        button.layoutTextWidth = nil
        button.label:SetText(display)
        button.text, button.display = text, display
    end
    if key == "progressBar" then
        PaintProgress(button, alternate, rested)
        return false -- The progress place has a stable width in Fit mode.
    end
    if button.extra then
        Extra.Paint(button)
    elseif changed and previousWidth and not M.paused and M.config[bar.layoutKey] == LAYOUT.FIT then
        return P.DataTextGeometry.TextWidth(button) ~= previousWidth
    end
    return changed
end

-- force repaints unchanged values: a bar that just became visible still
-- shows whatever it displayed before it was hidden.
-- A sampled rate (Standard.SAMPLES: frame rate, latency) is compared by the
-- whole numbers it shows and its severity, before any text exists: a reading
-- that finds both unchanged builds no string. The 2026-11-15 standing trace
-- formatted and compared the text of every tick.
function M:UpdateSource(key, force, refresh)
    local list = targets[key]
    if not list or key == "compass" then return end
    local record, sample = self.values[key], SAMPLES[key]
    -- One call site: a sample returns its two numbers and severity into
    -- label, value, severity; they become texts only past the gate.
    local label, value, severity, alternate, rested = (sample or Format)(key, refresh)
    if sample then
        if not record then
            record = {}
            self.values[key] = record
        elseif not force and record.first == label and record.second == value
            and record.severity == severity then
            return
        end
        record.first, record.second = label, value
        label, value = SampleText(key, label, value)
    elseif not record then
        record = {}
        self.values[key] = record
    elseif not force and record.label == label and record.value == value
        and record.severity == severity and record.alternate == alternate and record.rested == rested then
        return
    end
    record.label, record.value, record.severity = label, value, severity
    record.alternate, record.rested = alternate, rested
    local relayout
    for i = 1, #list do
        local button = list[i]
        local bar = button.bar
        if relayout and relayout ~= bar then
            Layout(relayout, true)
            relayout = nil
        end
        if PaintSlot(bar, button, key, label, value, severity, alternate, rested)
            and self.config[bar.layoutKey] == LAYOUT.FIT then
            if self.paused then bar.fpsLayoutDirty = true else relayout = bar end
        end
    end
    if relayout then Layout(relayout, true) end
end

local function NextClock()
    local computer = M.config.clockSource == CLOCK.LOCAL
    return S.NextMinute(not computer, computer)
end

local function NextSample(key, now)
    if FPS[key] then return S.NextFPSDeadline(now, 1) end
    if key == "clock" then return now + (M.config.clockSeconds and 1 or NextClock()) end
    return now + (key == "date" and S.NextMidnight() or INTERVAL[key])
end

local TickDataTexts
function M:Schedule()
    if self.timer then
        self.timer:Cancel()
        self.timer = nil
    end
    local now, soonest = GetTime(), nil
    for key in pairs(self.activeSources or {}) do
        if SAMPLED[key] then
            local due = self.due[key] or now
            if not soonest or due < soonest then soonest = due end
        end
    end
    if soonest then self.timer = S.ScheduleDataTick("datatexts", math.max(.05, soonest - now), TickDataTexts) end
end

-- Samples what is due and arms the timer for the soonest deadline in the same
-- pass over the active sources: every sampled one has a deadline once it was
-- looked at, so nothing is left for Schedule to find.
function M:Tick()
    self.timer = nil
    local active, due = self.activeSources, self.due
    if not active then return end
    local now, soonest = GetTime(), nil
    for key in pairs(active) do
        if SAMPLED[key] then
            local at = due[key] or 0
            if at <= now + .001 then
                self:UpdateSource(key, nil, FPS[key] and "fps" or nil)
                at = NextSample(key, now)
                due[key] = at
            end
            if not soonest or at < soonest then soonest = at end
        end
    end
    -- The delay is relative to a clock read after sampling and painting:
    -- ScheduleDataTick adds it to a fresh GetTime() of its own.
    if soonest then
        self.timer = S.ScheduleDataTick("datatexts", math.max(.05, soonest - GetTime()), TickDataTexts)
    end
end

TickDataTexts = function() M:Tick() end

-- Preserve the shared FPS and latency samples so the Minimap and DataTexts
-- can reuse the same client read.
local invalidated, invalidationMark = {}, 0
local function Invalidate(key)
    if TELEMETRY[key] then return end
    local raw = READER[key] or key
    if invalidated[raw] ~= invalidationMark then
        S.InvalidateSharedData(raw)
        invalidated[raw] = invalidationMark
    end
end

local function EnteredWorld(self)
    invalidationMark = invalidationMark + 1
    for key in pairs(self.activeSources or {}) do Invalidate(key) end
    for key in pairs(self.activeSources or {}) do
        if key ~= "fps" then self:UpdateSource(key, nil, "latency") end
    end
end

-- Only FPS stays live while combat pauses the other sources.
local function OnBarHealth(self, _, unit)
    if unit ~= "player" or #healthBars == 0 then return end
    local alpha, enabled = ReadHealthAlpha()
    local changed
    for i = 1, #healthBars do
        local bar = healthBars[i]
        local hovered = bar.hover
        if GateHealth(bar, alpha, enabled) and (bar.hasFPS or not self.paused and (hovered or bar.hasCompass or bar.hasCoordinates)) then
            changed = true
        end
    end
    if changed then self:Rebind() end
end

local function SyncCombatHealth(self)
    for i = 1, #healthBars do
        if Visibility.AppearsInCombat(healthBars[i]) then
            self.context:Event("UNIT_HEALTH", OnBarHealth, IN_COMBAT, "player")
            self.context:Event("UNIT_MAXHEALTH", OnBarHealth, IN_COMBAT, "player")
            self.events.UNIT_HEALTH, self.events.UNIT_MAXHEALTH = OnBarHealth, OnBarHealth
            return
        end
    end
end

local function OnEvent(self, event, unit, ...)
    if event == "PLAYER_XP_UPDATE" and unit and unit ~= "player" then return end
    Extra.Changed(self, event, unit, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        if self.config.trackAltGold then GoldLedger.Capture() end
        self:UpdateVisibility()
        EnteredWorld(self)
        return
    end
    if event == "PLAYER_MONEY" and self.config.trackAltGold then GoldLedger.Capture() end
    if event == "ZONE_CHANGED_NEW_AREA" or event == "HOUSE_PLOT_ENTERED"
        or event == "HOUSE_PLOT_EXITED" then
        self:UpdateVisibility()
    end
    local keys = EVENT_SOURCES[event]
    local active = self.activeSources
    if not keys or not active then return end
    invalidationMark = invalidationMark + 1
    for i = 1, #keys do
        if active[keys[i]] then Invalidate(keys[i]) end
    end
    for i = 1, #keys do
        local key = keys[i]
        if active[key] then
            self:UpdateSource(key, nil, "latency")
            if key == "coordinates" then
                self.due[key] = GetTime() + INTERVAL.coordinates
                self:Schedule()
            end
        end
    end
end

-- Latency refreshes before its tooltip; FPS uses the visible bar's deadline.
function M:SampleTelemetry()
    local active = self.activeSources
    if not active or self.paused then return end
    for i = 1, #LATENCY_KEYS do
        local key = LATENCY_KEYS[i]
        if active[key] then self:UpdateSource(key, nil, "latency") end
    end
end

local function WantBarEvents(self)
    local c = self.config
    for _, i in ipairs(self.barIDs) do
        local keys = BarKeys(i)
        local enabled, housing = c[keys.enabled], c[keys.housing]
        if enabled and (c[keys.instance] or housing) then
            wantedEvents.PLAYER_ENTERING_WORLD = true
            wantedEvents.ZONE_CHANGED_NEW_AREA = true
        end
        if enabled and housing then
            wantedEvents.HOUSE_PLOT_ENTERED = true
            wantedEvents.HOUSE_PLOT_EXITED = true
        end
    end
end

function M:RemoveSourceEvent(event)
    if not self.events[event] then return end
    self.context:RemoveEvent(event)
    self.events[event] = nil
end

local function SyncEvents(self, active)
    Clear(wantedEvents)
    Extra.WantedEvents(active, wantedEvents)
    for event, keys in pairs(EVENT_SOURCES) do
        for i = 1, #keys do
            if active[keys[i]] then
                wantedEvents[event] = true
                break
            end
        end
    end
    if next(active) or self.config.trackAltGold then wantedEvents.PLAYER_ENTERING_WORLD = true end
    if self.config.trackAltGold then
        wantedEvents.PLAYER_MONEY = true
    end
    WantBarEvents(self)
    if #healthBars > 0 then
        wantedEvents.UNIT_HEALTH, wantedEvents.UNIT_MAXHEALTH = true, true
    end
    for event in pairs(self.events) do
        if not wantedEvents[event] then self:RemoveSourceEvent(event) end
    end
    for event in pairs(wantedEvents) do
        local handler = (event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH") and OnBarHealth or OnEvent
        if self.events[event] ~= handler then
            self.context:Event(event, handler, IN_COMBAT, PLAYER_UNIT_EVENTS[event] and "player" or nil)
            self.events[event] = handler
        end
    end
end

local function PaintToday(self)
    self:UpdateSource("todayGold")
end

local function BindBar(self, active, bar)
    if not Visible(bar) then return end
    local fpsVisible
    if bar.hasFPS and bar.mouseEnabled ~= false then
        local alpha = (not bar.visual or bar.visual:IsVisible()) and bar.frame:GetEffectiveAlpha() or 0
        fpsVisible = Finite(alpha) and alpha > 0
    end
    if not self.paused then
        if bar.fpsLayoutDirty then
            bar.fpsLayoutDirty = nil
            Layout(bar, true)
        end
        if bar.badge:IsShown() then BindTarget(active, "bags", bar.badge) end
    end
    for i = 1, #bar.slots do
        local button = bar.slots[i]
        local key = button.source
        if FPS[key] then
            if fpsVisible and button:IsShown() then BindTarget(active, key, button) end
        elseif key and not self.paused
            and (key ~= "compass" and key ~= "coordinates" or bar.mouseEnabled ~= false) then
            BindTarget(active, key, button)
        end
    end
end

-- Retain deadlines for sources that remain visible after a visibility change.
-- During combat the same timer services only the FPS places.
function M:Rebind(resample)
    if not self.active or self.styling then return end
    local previous = self.activeSources
    local active = previous == activeSetA and activeSetB or activeSetA
    Clear(active)
    for _, list in pairs(targets) do Clear(list) end
    for _, bar in pairs(self.bars) do
        if not self.paused or bar.hasFPS then BindBar(self, active, bar) end
    end
    RecycleTargets(active)
    self.activeSources = active
    if not self.paused then
        CompassSlots.Bind(targets.compass)
        Gold.WatchToday(self, active.todayGold and PaintToday or nil)
        Extra.PruneConfigured(self, SOURCES)
        Extra.Rebind(self, resample)
        SyncEvents(self, active)
    end
    if resample then
        invalidationMark = invalidationMark + 1
        for key in pairs(active) do Invalidate(key) end
    end
    local now, sampledChanged, marked = GetTime(), false, resample
    for key in pairs(active) do
        local wasActive = previous and previous[key]
        if not wasActive and not resample and not self.paused then
            if not marked then invalidationMark, marked = invalidationMark + 1, true end
            Invalidate(key)
        end
        local refresh
        if FPS[key] then
            if wasActive then refresh = key == "fpsLatency" and resample and not self.paused and "latency" or "cached"
            elseif self.paused then
                refresh = "fps"
            end
        end
        self:UpdateSource(key, true, refresh)
        if SAMPLED[key] and not wasActive then
            self.due[key] = NextSample(key, now)
            sampledChanged = true
        end
    end
    for key in pairs(previous or (not self.paused and self.values) or active) do
        if not active[key] then
            if not self.paused or FPS[key] then self.values[key] = nil end
            if SAMPLED[key] then
                self.due[key] = nil
                sampledChanged = true
            end
        end
    end
    if sampledChanged then self:Schedule() end
end

-- Bar visibility (modes, load conditions, health gate): Visibility.lua.
function M:UpdateVisibility(resample)
    if self.paused then return end
    Visibility.Apply(self)
    self:Rebind(resample)
end

local function StyleSlot(button, style, font)
    -- PaintSlot skips unchanged degrees, so keep the label that matches its cache.
    if not button.dataCompass or button.dataCompass.degrees == nil then button.label:SetText(NO_VALUE) end
    S.SetStyledFont(button.label, font, style.fontSize, OUTLINES[style.textOutline] or "OUTLINE",
        style.fontRendering, style.fontShadow, style.fontShadowOpacity, style.fontShadowDistance)
    button.label:SetJustifyH(ALIGN[style.textAlign] or "CENTER")
    button.label:SetTextColor(1, 1, 1)
end

-- The screen edge each docked bar snaps to.
local DOCK_POINTS = { [DOCK.TOP] = "TOP", [DOCK.BOTTOM] = "BOTTOM", [DOCK.LEFT] = "LEFT", [DOCK.RIGHT] = "RIGHT" }
local function PlaceBar(bar, c, mapAnchor)
    local prefix, frame = bar.prefix, bar.frame
    local pixel = S.PixelUnit() or 1
    bar.pixelUnit = pixel
    frame:ClearAllPoints()
    local point = NS.DataTextPoints[c[prefix .. "Point"]] or "BOTTOM"
    local dock = c[prefix .. "Dock"] or DOCK.FREE
    if dock ~= DOCK.FREE then point = DOCK_POINTS[dock] end
    frame:SetPoint(point, UIParent, point, Snap(c[prefix .. "X"], pixel), Snap(c[prefix .. "Y"], pixel))
    bar.vertical = c[prefix .. "Vertical"] == true
    local span = bar.vertical and UIParent:GetHeight() or UIParent:GetWidth()
    bar.length = Snap(c[prefix .. "FullScreen"] and span or c[bar.widthKey], pixel)
    local thickness = Snap(c[bar.heightKey], pixel)
    frame:SetSize(bar.vertical and thickness or bar.length, bar.vertical and bar.length or thickness)
    if mapAnchor then
        frame:ClearAllPoints()
        frame:SetPoint("TOPRIGHT", mapAnchor, "BOTTOMRIGHT", 0, -c[prefix .. "MinimapDockGap"])
    elseif dock ~= DOCK.FREE then
        frame:ClearAllPoints()
        frame:SetPoint(point, UIParent, point, 0, 0)
    end
end

local function BarStyle(c, index, vertical)
    local style = NS.DataTextEffectiveStyle(c, index)
    local _, class = UnitClass("player")
    style.classHex = S.Public(class) and S.ClassHex(class) or nil
    if style.classHex then
        for switch, key in pairs(NS.DataTextClassColors) do
            if style[switch] then style[key] = style.classHex end
        end
    end
    style.display = (style.sourceIcons or style.fpsAccent) and NS.DecoratedDataText or NS.FormatDataText
    if vertical then style.bagBadge = false end
    return style
end

-- One place of a bar: its source (a built-in key or a bound additional
-- source), its scale, wheel and background.
local function RefreshSlot(button, c, index, slot, style, font)
    local block = "bar" .. index .. "Slot" .. slot
    -- A hidden place runs as an empty one; its data stays saved.
    local choice = c[block .. "Hidden"] and NS.DataTextSourceIndex.none or c[block]
    local key = NS.DataTextSourceKeys[choice]
    if key ~= "compass" and button.dataCompass then Compass.ClearSlot(button) end
    button.extra = nil
    button.source, button.sourceIndex = SOURCES[key] and key or nil, choice
    if Extra.kinds[key] then
        key = Extra.Bind(button, c, index, slot, key)
        SOURCES[key] = true
    end
    button:SetScale((c[block .. "Scale"] or 100) / 100)
    button:EnableMouseWheel(button.bar.mouseEnabled ~= false and button.extra ~= nil
        and button.extra.kind == "audio")
    local alpha = c[block .. "Alpha"] or 0
    if alpha > 0 and not button.blockFill then
        button.blockFill = S.CreateTexture(button, nil, "BACKGROUND")
        button.blockFill:SetAllPoints(button)
    end
    if button.blockFill then
        ApplyColor(button.blockFill, c[block .. "Background"] or "101010", alpha / 100)
        button.blockFill:SetShown(alpha > 0)
    end
    NS.ShapeDataTextBlock(button, button.bar.barShape, button.blockFill)
    Extra.Paint(button)
    if key == "progressBar" then
        PrepareProgress(button, S.CreateTexture)
    elseif button.dataProgress then
        PaintProgress(button)
    end
    local slotStyle = NS.DataTextSlotStyle(style, c, block, style.classHex, button.slotStyle)
    button.slotStyle = slotStyle ~= style and slotStyle or nil
    button.text, button.display, button.layoutTextWidth = nil, nil, nil
    button:SetShown(button.source ~= nil)
    if button.source then StyleSlot(button, style, font) end
end

local function RefreshBar(index, mapAnchor)
    local c = M.config
    local bar = Bars.Create(index)
    Bars.EnsureSlots(bar, c)
    local frame, layer = bar.frame, c[bar.prefix .. "Layer"]
    -- An automatic full-screen strip sits underneath floating DataText bars.
    local strata = (layer == nil or layer <= 0) and c[bar.prefix .. "FullScreen"] and "LOW" or "MEDIUM"
    if frame:GetFrameStrata() ~= strata then frame:SetFrameStrata(strata) end
    local restored = S.ApplyOwnedLayer(frame, layer)
    S.ApplyOwnedChildLayer(bar.visual, frame, layer, 1, restored)
    S.ApplyOwnedChildLayer(bar.badge, frame, layer, 2, restored)
    PlaceBar(bar, c, mapAnchor)
    bar.style = BarStyle(c, index, bar.vertical)
    bar.display = bar.style.display
    Appearance.Paint(bar, c[bar.heightKey])
    local style = bar.style
    local font = S.ResolveFont(style.font) or S.GlobalFontPath()
    bar.hasCompass, bar.hasCoordinates, bar.hasFPS, bar.fpsLayoutDirty = nil, nil, nil, nil
    for slot = 1, #bar.slots do
        local button = bar.slots[slot]
        S.ApplyOwnedChildLayer(button, frame, layer, 2, restored)
        RefreshSlot(button, c, index, slot, style, font)
        if button.source == "compass" then bar.hasCompass = true end
        if button.source == "coordinates" then bar.hasCoordinates = true end
        if FPS[button.source] then bar.hasFPS = true end
    end
    Bars.SetVisibilityCallbacks(bar, not M.paused or bar.hasFPS)
    Layout(bar)
    Visibility.Cache(c, bar)
end

-- Paints a place no event reaches. Its source is read once per pass, for all places that share it.
-- The FPS tick runs on in combat, but it leaves the latency beside the FPS as it is.
local function PrimePlace(self, bar, button)
    local key, extra = button.source, button.extra
    if not key or key == "compass" or key == "fps" then return end
    if not extra then
        Invalidate(key)
    elseif invalidated[extra.kind] ~= invalidationMark then
        invalidated[extra.kind] = invalidationMark
        Extra.Prime(self, extra.kind)
    end
    return PaintSlot(bar, button, key, Format(key))
end

-- A driver or the pointer can show a hidden bar after sampling pauses: it
-- takes its values as combat starts. A combat reload primes only bars that can show in combat.
local function PrimeCombatBars(self, initialSnapshot)
    local c = self.config
    invalidationMark = invalidationMark + 1
    for _, bar in pairs(self.bars) do
        if c[bar.enabledKey] and Visibility.AppearsInCombat(bar) and (initialSnapshot or not Visible(bar)) then
            if bar.badge:IsShown() then PrimePlace(self, bar, bar.badge) end
            local relayout
            for _, button in ipairs(bar.slots) do
                if PrimePlace(self, bar, button) then relayout = true end
            end
            if relayout and c[bar.layoutKey] == LAYOUT.FIT then Layout(bar, true) end
        end
    end
end

local function ApplyMapDock() S.Apply(ID) end

local function RefreshBars(self)
    local dock = S.MinimapDock
    local anchor = dock.Anchor()
    local tail, wantsMap = anchor, false
    for _, i in ipairs(self.barIDs) do
        local keys = BarKeys(i)
        if self.config[keys.enabled] then
            if self.config[keys.prefix .. "MinimapDock"] then
                RefreshBar(i, tail)
                if tail then tail = self.bars[i].frame end
                wantsMap = true
            else
                RefreshBar(i)
            end
        end
    end
    if self.wantsMap ~= wantsMap then
        if wantsMap then self.context:Callback(dock.mapChanged, ApplyMapDock)
        elseif self.wantsMap then
            self.context:RemoveCallback(dock.mapChanged)
        end
        self.wantsMap = wantsMap
    end
    dock.SetFooter(tail ~= anchor and tail or nil)
end

local function RefreshLayout(self)
    self.uiWidth, self.uiHeight, self.uiPixel = UIParent:GetWidth(), UIParent:GetHeight(), S.PixelUnit()
    Standard.Configure(self.config)
    self.styling = true
    Clear(self.values)
    Bars.ResetKeys()
    NS.SuiteCatalog.dataTexts.prepareConfig(self.config)
    self.barIDs = NS.DataTextBarIDs(self.config)
    Clear(self.presentIDs)
    for _, i in ipairs(self.barIDs) do self.presentIDs[i] = true end
    for i, bar in pairs(self.bars) do
        if not self.presentIDs[i] then
            Visibility.SetDriver(bar, nil)
            bar.frame:Hide()
            bar.visual:SetAlpha(1)
            for slot = 1, #bar.slots do Bars.HideTooltip(bar.slots[slot]) end
            self.bars[i] = nil
            self.pool[#self.pool + 1] = bar
        end
    end
    RefreshBars(self)
    self.styling = false
end

function M:Refresh(resample)
    if self.paused or NS.InCombat() then
        if self.editVisible and not S.editMode and not NS.IsCombatLocked() then
            self.editVisible = nil
            Visibility.Apply(self)
            -- Edit Mode closed by the start of a fight: the bars paused before it, without a health gate to follow.
            if self.paused then
                SyncCombatHealth(self)
                self:Rebind()
            end
        end
        -- The before-lockdown startup already laid out its first snapshot.
        if not NS.startingBeforeLockdown then self.refreshAfterCombat = true end
        return
    end
    -- Hover content describes the old binding and position.
    local hovered = Actions.hovered
    if hovered then Bars.HideTooltip(hovered) end
    Actions.ClosePopup()
    if self.config.trackAltGold then GoldLedger.Capture() end
    RefreshLayout(self)
    self.editVisible = S.editMode
    self:UpdateVisibility(resample)
    -- A clock whose seconds or time source changed reschedules at once,
    -- not at the old source's minute boundary.
    local seconds, source = self.config.clockSeconds == true, self.config.clockSource
    if self.clockSeconds ~= nil and (self.clockSeconds ~= seconds or self.clockSource ~= source) then
        self.due.clock = nil
        self:Schedule()
    end
    self.clockSeconds, self.clockSource = seconds, source
    -- Every source can change while its secure overlay still holds the pointer.
    if not Extra.PrepareHearths() then Actions.Refresh() end
    P.DataTextCombatMenu.Sync(self)
end

local function RefreshSurface(module, resample)
    module:Refresh(resample)
    module:RegisterMovers()
end

local function ScaleChanged(module)
    if NS.IsCombatLocked() then
        S.Queue(ID)
    else
        RefreshSurface(module)
    end
end

local function BindSurfaceEvents(self)
    self.context:Event("UI_SCALE_CHANGED", ScaleChanged)
    self.context:Event("DISPLAY_SIZE_CHANGED", ScaleChanged)
end
local function Pause(self)
    if NS.CombatGate then NS.CombatGate.Cancel("dataTexts:resume") end
    self.paused = true
    local hovered = Actions.hovered
    if hovered then Bars.HideTooltip(hovered) end
    Actions.Release()
    PrimeCombatBars(self)
    P.DataTextCombatMenu.Sync(self)
    self.context:CancelTimers()
    for event in pairs(self.events) do self.context:RemoveEvent(event) self.events[event] = nil end
    SyncCombatHealth(self)
    self.context:RemoveEvent("UI_SCALE_CHANGED")
    self.context:RemoveEvent("DISPLAY_SIZE_CHANGED")
    Extra.Disable(true)
    CompassSlots.Bind()
    for _, bar in pairs(self.bars) do Bars.SetVisibilityCallbacks(bar, bar.hasFPS) end
    self:Rebind()
end

local Resume
local function FinishResume()
    if M.active and M.paused and not NS.InCombat() then Resume(M) end
end

Resume = function(self)
    if not self.paused or NS.IsCombatLocked() then return end
    if NS.InCombat() and NS.CombatGate then
        NS.CombatGate.RunOrDefer("dataTexts:resume", FinishResume)
        return
    end
    self.paused = nil
    BindSurfaceEvents(self)
    if self.refreshAfterCombat or self.uiWidth ~= UIParent:GetWidth() or self.uiHeight ~= UIParent:GetHeight()
        or self.uiPixel ~= S.PixelUnit() then
        self.refreshAfterCombat = nil
        RefreshSurface(self, true)
    else
        for _, bar in pairs(self.bars) do Bars.SetVisibilityCallbacks(bar, true) end
        if self.config.trackAltGold then GoldLedger.Capture() end
        self:UpdateVisibility(true)
        Extra.HearthsMayHaveChanged()
        P.DataTextCombatMenu.Sync(self)
    end
    Extra.ResumeBrokers(self)
    Actions.Resume()
end

function M:Enable()
    self.context:Event("PLAYER_REGEN_DISABLED", Pause, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", Resume, IN_COMBAT)
    if NS.InCombat() then
        self.paused = true
        if NS.startingBeforeLockdown and not NS.IsCombatLocked() then
            RefreshLayout(self)
            Visibility.Apply(self)
            SyncCombatHealth(self)
            self:Rebind()
            Extra.PrepareHearths(self)
            PrimeCombatBars(self, true)
            P.DataTextCombatMenu.Sync(self)
            self.clockSeconds, self.clockSource = self.config.clockSeconds == true, self.config.clockSource
        else
            self.refreshAfterCombat = true
        end
    else
        BindSurfaceEvents(self)
        self:Refresh()
    end
end

function M:Disable()
    if NS.CombatGate then NS.CombatGate.Cancel("dataTexts:resume") end
    if self.wantsMap then
        self.wantsMap = nil
        S.MinimapDock.SetFooter(nil)
    end
    self:SetDeleteHover()
    self.paused, self.refreshAfterCombat = nil, nil
    local hovered = Actions.hovered
    if hovered then
        Actions.hovered = nil
        Bars.HideTooltip(hovered)
    end
    Gold.WatchToday(self, nil)
    Visibility.Release()
    Actions.Disable()
    P.DataTextCombatMenu.Disable()
    Extra.Disable()
    CompassSlots.Bind()
    if self.timer then
        self.timer:Cancel()
        self.timer = nil
    end
    for event in pairs(self.events) do
        self.context:RemoveEvent(event)
        self.events[event] = nil
    end
    RecycleTargets()
    self.activeSources = nil
    Clear(self.values)
    Clear(self.due)
    for _, bar in pairs(self.bars) do
        Visibility.SetDriver(bar, nil)
        bar.frame:Hide()
        bar.visual:SetAlpha(1)
    end
end

-- The bars' MSUF Edit Mode movers (Movers.lua); the shared Edit Mode runtime
-- calls this method too.
function M:RegisterMovers()
    P.DataTextMovers.Register(self)
end

S.Install(ID, M)
