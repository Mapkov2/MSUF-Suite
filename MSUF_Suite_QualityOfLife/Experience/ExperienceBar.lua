local _, P = ...
local NS, S = P.NS, P.Suite
local IN_COMBAT = { inCombat = true }
local M = {}
local Native = P.NativeExperienceBar
local Tracked = P.ExperienceTrack
local Pet = P.PetExperienceBar
local Text, BarLayout = P.ExperienceBarText, NS.ExperienceBarLayout
local Optimizer = P.ExperienceOptimizer
local SessionReady
local ID = "xpBar"
local SEGMENT_COUNT = 20
local SESSION_MAX_AGE = 604800
local POINTS = NS.AnchorPoints
local MSUF_BAR = NS.MSUFMedia.barTexture
local RGB = S.RGB
local floor, max, min = math.floor, math.max, math.min
-- XP and rested fills stay distinct within each palette.
local LOOKS = {
    { panel = "0a1220", track = "102033", border = "41627a", accent = "57c7df",
        text = "f4f7fb", muted = "aab5c2", rested = "558bdd" },
    { panel = "151719", track = "202326", border = "575b58", accent = "b9ab86",
        text = "e9e9e4", muted = "b9bdb9", rested = "777d70" },
    { panel = "14181b", track = "20272a", border = "9f8960", accent = "d8b66a",
        text = "f4f3eb", muted = "d4dce2", rested = "668db8" },
    [5] = { panel = "101010", track = "191919", border = "333333", accent = "e6ecf2",
        text = "f5f5f5", muted = "bfc4c9", rested = "9eabb8" },
    [6] = { panel = "101010", track = "191919", border = "333333", accent = "e6ecf2",
        text = "f5f5f5", muted = "bfc4c9", rested = "8a9daf" },
}
local TEXT = {
    experience = S.Text("Experience"),
    level = S.Text("Level"),
    currentXP = S.Text("Current XP"),
    remaining = S.Text("Remaining"),
    restedXP = S.Text("Rested XP"),
    restedUntil = S.Text("Rested until"),
    nextLevel = S.Text("Next level or later"),
    sessionXP = S.Text("Session XP"),
    sessionTime = S.Text("Session time"),
    perHour = S.Text("XP per hour"),
    timeToLevel = S.Text("Time to level"),
    levelTime = S.Text("Time played this level"),
    levelUps = S.Text("Levels this session"),
    noProgress = S.Text("No experience progress is available."),
    unavailable = S.Text("XP unavailable"),
    unavailableDetails = S.Text("Experience data is currently unavailable"),
    maxLevel = S.Text("Max level"),
    preview = S.Text("Experience bar preview"),
    levelValue = S.Text("Level %d"),
    progress = S.Text("Progress"),
    nothing = S.Text("Nothing to track"),
}

local function Paint(texture, hex, alpha)
    local r, g, b = RGB(hex)
    texture:SetColorTexture(r, g, b, alpha)
end

local function Tint(texture, hex, alpha)
    local r, g, b = RGB(hex)
    texture:SetVertexColor(r, g, b, alpha)
end

local Finite = S.Finite

local function Clock()
    local value = GetServerTime()
    return Finite(value) and floor(value) or 0
end

local function XP()
    local level, current, maximum = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
    if not Finite(level) or not Finite(current) or not Finite(maximum)
        or level < 1 or current < 0 or maximum < 0 then
        return nil
    end
    return level, current, maximum
end

local function Rested()
    local value = GetXPExhaustion()
    if S.Public(value) and value == nil then return 0, true end
    if Finite(value) then return max(0, value), true end
    return 0, false
end

local Exact, Duration = Text.Exact, Text.Duration

local function ValidSession(saved, level, now)
    return type(saved) == "table" and Finite(saved.started) and saved.started > 0
        and saved.started <= now and now - saved.started < SESSION_MAX_AGE
        and Finite(saved.gained) and saved.gained >= 0
        and Finite(saved.lastLevel) and saved.lastLevel >= 1 and saved.lastLevel <= level
        and Finite(saved.lastXP) and saved.lastXP >= 0
        and Finite(saved.lastMax) and saved.lastMax >= 0
        and (saved.lastMax == 0 or saved.lastXP <= saved.lastMax)
        and Finite(saved.levelUps) and saved.levelUps >= 0
end

local function CharacterKey()
    local guid = UnitGUID("player")
    return S.Public(guid) and type(guid) == "string" and guid ~= "" and guid or nil
end

-- Update the existing record only when the XP baseline changes.
local function Save(self)
    local root, key, session = NS.RootDB, CharacterKey(), self.session
    if not root or not key or not session then return end
    if type(root.suiteXP) ~= "table" then root.suiteXP = {} end
    local saved = root.suiteXP[key]
    if type(saved) ~= "table" then
        saved = {}
        root.suiteXP[key] = saved
    end
    saved.generation = root.xpSessionGeneration
    saved.started, saved.gained, saved.levelUps = session.started, session.gained, session.levelUps
    saved.lastLevel, saved.lastXP, saved.lastMax = session.lastLevel, session.lastXP, session.lastMax
end

local function NewSession(level, current, maximum)
    return { started = Clock(), gained = 0, levelUps = 0, lastLevel = level, lastXP = current, lastMax = maximum }
end

local function QueueSession(self)
    if not self.session and self.sessionAttempts > 0 then
        self.sessionAttempts = self.sessionAttempts - 1
        self.sessionJob:Request()
    end
end

local function InitializeSession(self, level, current, maximum)
    if self.session then return end
    local key = NS.loginKind and CharacterKey()
    if not key then
        QueueSession(self)
        return
    end
    local root, now = NS.RootDB, Clock()
    local saved = root and key and type(root.suiteXP) == "table" and root.suiteXP[key]
    if NS.loginKind == "reload" and ValidSession(saved, level, now) and saved.generation == root.xpSessionGeneration then
        self.session = {
            started = saved.started, gained = saved.gained, levelUps = saved.levelUps,
            lastLevel = saved.lastLevel, lastXP = saved.lastXP, lastMax = saved.lastMax,
        }
    else
        self.session = NewSession(level, current, maximum)
    end
    Save(self)
    self.sessionJob:Cancel()
end

local function Track(self, level, current, maximum)
    local session = self.session
    if not session then return end
    local delta = 0
    if level == session.lastLevel then
        -- XP rolled over before PLAYER_LEVEL_UP: retain the old baseline.
        if current <= session.lastXP and (current < session.lastXP or maximum == session.lastMax) then return end
        delta = current - session.lastXP
    elseif level > session.lastLevel then
        -- Multiple unseen level-ups cannot be reconstructed safely.
        if level == session.lastLevel + 1 then
            delta = max(0, session.lastMax - session.lastXP) + current
        end
        session.levelUps = session.levelUps + (level - session.lastLevel)
    end
    local optimizer = self.optimizer
    if optimizer and optimizer.afk == false then optimizer.gained = optimizer.gained + delta end
    session.gained = session.gained + delta
    session.lastLevel, session.lastXP, session.lastMax = level, current, maximum
    Save(self)
    return delta > 0
end

local function Rate(self)
    local session = self.session
    local now = Clock()
    local elapsed = max(0, now - (session and session.started or now))
    if self.optimizer then
        local active = Optimizer.Rate(self.optimizer)
        if active then return active, elapsed, true end
    end
    if not session or session.gained <= 0 or now == 0 then return nil, elapsed end
    return Text.HourlyRate(session.gained, elapsed), elapsed
end

local function AddSessionLines(self, current, maximum, refreshRates)
    local rate, elapsed, active = Rate(self)
    if refreshRates then Text.PaintRates(self, current, maximum, rate) end
    local remaining = max(0, maximum - current)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(TEXT.sessionXP, "+" .. Exact(self.session.gained), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(TEXT.sessionTime, Duration(elapsed), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(active and Optimizer.rateLabel or TEXT.perHour,
        rate and Exact(rate) or "--", 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(TEXT.timeToLevel, rate and rate > 0 and Duration(remaining * 3600 / rate) or "--",
        1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(TEXT.levelUps, tostring(self.session.levelUps), 1, 1, 1, 1, 1, 1)
end

local function LevelTime(self, level)
    if self.playedLevel ~= level or not self.playedAt then return nil end
    return self.playedSeconds + floor(max(0, GetTime() - self.playedAt))
end

-- Reputation or honor (the track setting): the standing and what is left.
local function TrackedTooltip(self)
    local label, current, maximum, _, name, capped = Tracked.Read(self.source)
    GameTooltip:SetOwner(self.host, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(name or TEXT.progress, 0.3, 0.85, 0.95)
    if label then
        GameTooltip:AddLine(label, 1, 1, 1)
        if not capped then
            GameTooltip:AddDoubleLine(TEXT.progress, Exact(current) .. " / " .. Exact(maximum), 1, 1, 1, 1, 1, 1)
            GameTooltip:AddDoubleLine(TEXT.remaining, Exact(max(0, maximum - current)), 1, 1, 1, 1, 1, 1)
        end
    else
        GameTooltip:AddLine(TEXT.nothing, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function Tooltip(self, refreshRates)
    if not self.host or not self.host:IsShown() then return end
    if self.source and self.source ~= Tracked.XP then return TrackedTooltip(self) end
    local level, current, maximum = XP()
    GameTooltip:SetOwner(self.host, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(TEXT.experience, 0.3, 0.85, 0.95)
    if level and maximum > 0 then
        local remaining = max(0, maximum - current)
        GameTooltip:AddDoubleLine(TEXT.level, tostring(level), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(TEXT.currentXP, Exact(current) .. " / " .. Exact(maximum), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(TEXT.remaining, Exact(remaining), 1, 1, 1, 1, 1, 1)
        local rested, restedReadable = Rested()
        GameTooltip:AddDoubleLine(TEXT.restedXP, Exact(rested), 1, 1, 1, 0.45, 0.7, 1)
        if rested > 0 then
            GameTooltip:AddDoubleLine(TEXT.restedUntil, current + rested < maximum
                and Exact(current + rested) .. " / " .. Exact(maximum) or TEXT.nextLevel,
                1, 1, 1, 0.65, 0.82, 1)
        end
        if self.session then AddSessionLines(self, current, maximum, refreshRates) end
        if self.optimizer then Optimizer.Tooltip(self.optimizer, GameTooltip, restedReadable and rested, maximum) end
        if self.playedActive then
            -- The row's sample: the tooltip and the row always show one value.
            GameTooltip:AddDoubleLine(TEXT.levelTime,
                Duration(self.playedShownLevel == level and self.playedShown or nil), 1, 1, 1, 1, 1, 1)
        end
    else
        GameTooltip:AddLine(TEXT.noProgress, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function RefreshTooltip(self)
    if GameTooltip:IsOwned(self.host) then Tooltip(self) end
end

local function PaintLevelTime(self)
    local level = self.playedActive
    local seconds = LevelTime(self, level)
    self.playedShown, self.playedShownLevel = seconds, level
    Text.PaintLevelTime(self, seconds)
end

-- The tooltip can be the bar's only while the pointer is over the host
-- (hovered: the host's own OnEnter/OnLeave/OnHide). Only then is the shared
-- tooltip asked whether it still belongs to the bar; it is redrawn whole.
local function RefreshLevelTime(self)
    PaintLevelTime(self)
    if self.hovered and GameTooltip:IsOwned(self.host) then Tooltip(self) end
end

local function SampleLevelTime(self)
    if self.hostVisible and self.playedActive then RefreshLevelTime(self) end
end

local function TimePlayed(self, _, _, seconds)
    if not Finite(seconds) or seconds < 0 then return end
    local requestedLevel = self.playedPending
    self.playedPending = nil
    local level = self.playedActive
    local currentLevel = UnitLevel("player")
    if not level or not Finite(currentLevel) or currentLevel ~= level
        or (requestedLevel and requestedLevel ~= level) then return end
    -- A reply can be in flight when the player levels. A clock started by
    -- the level-up event bounds how much time could have been played here.
    if self.playedFromLevelUp then
        if self.playedLevel > level then return end
        local elapsed = LevelTime(self, level)
        if elapsed and seconds > elapsed + 2 then return end
    end
    self.playedLevel, self.playedSeconds, self.playedAt = level, seconds, GetTime()
    self.playedFromLevelUp = nil
    RefreshLevelTime(self)
end

local function SyncLevelTime(self, level)
    if not level then
        if self.playedActive then
            self.playedActive, self.playedPending = nil, nil
            self.playedShown, self.playedShownLevel = nil, nil
            self.context:RemoveEvent("TIME_PLAYED_MSG")
            self.context:RemoveEvent("ZONE_CHANGED_NEW_AREA")
        end
        return
    end
    if not self.playedActive then
        self.context:Event("TIME_PLAYED_MSG", TimePlayed, IN_COMBAT)
        self.context:Event("ZONE_CHANGED_NEW_AREA", SampleLevelTime, IN_COMBAT)
    end
    self.playedActive = level
    PaintLevelTime(self)
    if (not self.playedLevel or self.playedLevel < level) and not self.playedPending then
        -- Blizzard displays the normal /played chat lines for this request.
        self.playedPending = level
        RequestTimePlayed()
    end
end

local function HostEnter()
    M.hovered = true
    if M.playedActive then PaintLevelTime(M) end
    Tooltip(M, true)
end

local function HostLeave(host)
    M.hovered = nil
    if M.gainOnly then BarLayout.Reveal(M) end
    if GameTooltip:IsOwned(host) then GameTooltip:Hide() end
end

local function SyncReputationPlacement()
    if S.SyncReputationBarPlacement then S.SyncReputationBarPlacement() end
end

-- SetShown can run before PaintProgressValues switches to the new level.
-- Sample here only when the current baseline still belongs to this level.
local function HostShow()
    local self = M
    self.hostVisible = true
    SyncReputationPlacement()
    local showingRates = self.source == Tracked.XP and self.session and (self.config.showRate or self.config.showETA)
    if showingRates then
        local level, current, maximum = XP()
        if level and maximum > 0 then Text.PaintRates(self, current, maximum, (Rate(self))) end
        if level and level == self.playedActive then PaintLevelTime(self) end
    elseif self.playedActive then
        local level = UnitLevel("player")
        if Finite(level) and level == self.playedActive then PaintLevelTime(self) end
    end
end

local function HostHide(host)
    local self = M
    BarLayout.StopGain(self)
    self.hostVisible = false
    if self.gainOnly then BarLayout.ResetVisibility(self, true) end
    SyncReputationPlacement()
    if self.hovered then HostLeave(host) end
end

local function Create(self)
    if self.host then return end
    local host = S.CreateFrame("Frame", nil, self.previewParent or UIParent)
    if not self.previewParent then host:AddRoleset("statusBars") end
    if not self.previewParent then host:SetFrameStrata("MEDIUM") end
    host:EnableMouse(not self.previewParent)
    if not self.previewParent then
        host:SetScript("OnEnter", HostEnter)
        host:SetScript("OnLeave", HostLeave)
        host:SetScript("OnShow", HostShow)
        host:SetScript("OnHide", HostHide)
        self.hostVisible = host:IsVisible()
    end
    local visual = BarLayout.CreateVisual(host)
    local panel = S.CreateTexture(visual, nil, "BACKGROUND")
    panel:SetAllPoints(host)
    local bar = S.CreateFrame("Frame", nil, visual)
    bar:SetPoint("TOPLEFT")
    local background = S.CreateTexture(bar, nil, "BACKGROUND")
    background:SetAllPoints()
    local rested = S.CreateTexture(bar, nil, "ARTWORK", nil, 1)
    local fill = S.CreateTexture(bar, nil, "ARTWORK", nil, 2)
    fill:SetPoint("LEFT")
    local restedMarker = S.CreateTexture(bar, nil, "OVERLAY", nil, 3)
    -- 20-part divider rhythm stays crisp at every user-selected width.
    local segments = {}
    for index = 1, SEGMENT_COUNT - 1 do
        local divider = S.CreateTexture(bar, nil, "OVERLAY", nil, 1)
        divider:SetColorTexture(1, 1, 1, 0.28)
        segments[index] = divider
    end
    local edges = {}
    for index = 1, 4 do edges[index] = S.CreateTexture(visual, nil, "OVERLAY", nil, 2) end
    local detailRule = S.CreateTexture(visual, nil, "OVERLAY", nil, 1)
    detailRule:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -2)
    detailRule:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -2)
    self.host, self.visual, self.bar, self.panel, self.background = host, visual, bar, panel, background
    self.fill, self.rested, self.restedMarker, self.segments = fill, rested, restedMarker, segments
    self.edges, self.detailRule = edges, detailRule
    Text.Create(self)
end

-- The Custom style (4) is built from the bar's own color settings; it keeps
-- one table, refilled only when those colors change.
-- look (MSUF_Suite/Core/Catalog/QualityOfLifeIndicators.lua): Midnight Blue,
-- Midnight Dark, MSUF Forever, Custom, Clean Modern, Class Style; the
-- default is Midnight Dark on Retail and MSUF Forever on Forever.
local MIDNIGHT_DARK, MSUF_FOREVER, CUSTOM, CLASS_STYLE = 2, 3, 4, 6
local custom = {}
local function CustomLook(c)
    local key = c.customFill .. c.customRested .. c.customPanel .. c.customBorder
        .. (c.separateTextColor and c.customText or "")
    if custom.key ~= key then
        custom.key = key
        custom.panel, custom.track, custom.border = c.customPanel, c.customPanel, c.customBorder
        custom.accent, custom.rested = c.customFill, c.customRested
        custom.text, custom.muted = c.separateTextColor and c.customText or c.customBorder,
            c.separateTextColor and c.customText or c.customBorder
    end
    return custom
end

local function ApplyLook(self)
    local c = self.config
    local index = (LOOKS[c.look] or c.look == CUSTOM) and c.look
        or (NS.Client.isForever and MSUF_FOREVER or MIDNIGHT_DARK)
    local classRevision = index == CLASS_STYLE and NS.SuiteLooks and NS.SuiteLooks.classRevision or 0
    local look = index == CUSTOM and CustomLook(c) or LOOKS[index]
    local customKey = index == CUSTOM and look.key or nil
    if self.appliedLook == index and self.appliedClassRevision == classRevision
        and self.appliedCustom == customKey then return end
    local shared = index ~= CUSTOM and NS.ChatLookPresets and NS.ChatLookPresets[index]
    local panel = shared and shared.panelColor or look.panel
    local border = shared and shared.borderColor or look.border
    local accent = shared and shared.accentColor or look.accent
    local text = shared and shared.tabActiveColor or look.text
    local muted = shared and shared.tabInactiveColor or look.muted
    local pr, pg, pb = RGB(panel)
    NS.PaintHUDBackground(self.panel, self.panelPath, pr, pg, pb, c.panelOpacity / 100)
    Tint(self.background, look.track, c.trackOpacity / 100)
    self.accent, self.fillAlpha, self.fillColor = accent, BarLayout.Opacity(index, accent, .98, .42), nil
    Tint(self.fill, accent, self.fillAlpha)
    Tint(self.rested, look.rested, BarLayout.Opacity(index, look.rested, .78, .24))
    Paint(self.restedMarker, look.rested, 1)
    Paint(self.edges[1], index == CUSTOM and border or accent, 0.88)
    for edge = 2, 4 do Paint(self.edges[edge], border, 0.86) end
    Paint(self.detailRule, border, 0.48)
    for _, divider in ipairs(self.segments) do Paint(divider, text, 0.34) end
    local textR, textG, textB = RGB(text)
    local mutedR, mutedG, mutedB = RGB(muted)
    Text.Color(self, textR, textG, textB, mutedR, mutedG, mutedB)
    self.appliedLook, self.appliedClassRevision, self.appliedCustom = index, classRevision, customKey
    self.dividerColor, self.borderColor = text, border
end

-- Geometry and style: settings, scale and Edit Mode changes only.
local function Layout(self)
    Create(self)
    BarLayout.StopGain(self)
    if not self.previewParent then
        local restored = S.ApplyOwnedLayer(self.host, self.config.layer)
        S.ApplyOwnedChildLayer(self.bar, self.visual, self.config.layer, 1, restored)
    end
    local c, host, bar = self.config, self.host, self.bar
    host:SetSize(c.width, c.height + NS.ExperienceBarLayout.BottomPadding(c))
    if not self.previewParent then S.PlaceHost(host, c, "BOTTOM") end
    bar:SetSize(c.width, c.height)
    local framed, segmented = (c.displayStyle or 1) == 1, c.displayStyle == 3
    Text.Layout(self)
    self.panel:SetShown(framed)
    self.detailRule:SetShown(framed)
    local outline = framed and self.visual or bar
    NS.PaintGlowBorder(self, bar, outline, not self.previewParent and (c.borderSize or 1) > 0, true)
    for index, edge in ipairs(self.edges) do
        edge:ClearAllPoints()
        local first = index == 2 and "BOTTOMLEFT" or index == 4 and "TOPRIGHT" or "TOPLEFT"
        local last = index == 1 and "TOPRIGHT" or "BOTTOMRIGHT"
        if index == 3 then last = "BOTTOMLEFT" end
        edge:SetPoint(first, outline, first)
        edge:SetPoint(last, outline, last)
    end
    local inherited = S.ResolveTexture(framed and "MSUF Lucent" or "Solid", MSUF_BAR)
    local texture = S.ResolveTexture(c.barTexture, inherited)
    if self.appliedTexture ~= texture then
        self.fill:SetTexture(texture)
        self.rested:SetTexture(texture)
        self.appliedTexture, self.appliedLook = texture, nil
    end
    P.UpdateExperienceBackground(self, c)
    ApplyLook(self)
    local effectiveScale = bar:GetEffectiveScale()
    local pixel = Finite(effectiveScale) and effectiveScale > 0 and 1 / effectiveScale or 1
    self.pixel = pixel
    local outlinePixel = pixel * (c.borderSize or 1)
    self.edges[1]:SetHeight(outlinePixel)
    self.edges[2]:SetHeight(outlinePixel)
    self.edges[3]:SetWidth(outlinePixel)
    self.edges[4]:SetWidth(outlinePixel)
    self.detailRule:SetHeight(pixel)
    for index, divider in ipairs(self.segments) do
        divider:ClearAllPoints()
        local x = floor((c.width * index / SEGMENT_COUNT) / pixel + 0.5) * pixel
        divider:SetPoint("LEFT", bar, "LEFT", x, 0)
        divider:SetSize(segmented and pixel * 2 or pixel, c.height)
        -- Empty cells keep their divisions too, even when the first filled
        -- separator sits underneath the level label.
        Paint(divider, self.dividerColor, .34)
        divider:SetShown(segmented or c.showSegments == true)
    end
    P.ShapeExperienceBar(self, framed)
end

local function HideProgress(self, levelText, percentText, detailsText)
    BarLayout.StopGain(self)
    self.fill:Hide()
    self.rested:Hide()
    self.restedMarker:Hide()
    Text.Message(self, levelText, percentText, detailsText)
end

-- Read once per level. The effective maximum can also change without a level
-- change (party sync, Timewalking, a new cap): world entry and Refresh clear
-- the cache (cappedLevel).
local function AtEffectiveMaxLevel(self, level)
    if self.cappedLevel ~= level then
        local result = GameRulesUtil.IsPlayerAtEffectiveMaxLevel()
        self.cappedLevel, self.capped = level, S.Public(result) and result == true
    end
    return self.capped
end

local function PaintRested(self, fraction, maximum, capped, sampleRested)
    local c, pixel = self.config, self.pixel
    local rested = c.showRested and (sampleRested or Rested()) or 0
    local restedFraction = max(0, min(1 - fraction, rested / maximum))
    self.rested:ClearAllPoints()
    self.rested:SetPoint("LEFT", self.bar, "LEFT", c.width * fraction, 0)
    self.rested:SetSize(max(0.01, c.width * restedFraction), c.height)
    self.rested:SetShown(restedFraction > 0)
    local restedEnd = fraction + restedFraction
    self.restedMarker:ClearAllPoints()
    self.restedMarker:SetPoint("CENTER", self.bar, "LEFT", c.width * restedEnd, 0)
    self.restedMarker:SetSize(pixel * 2, c.height + pixel * 4)
    self.restedMarker:SetShown(not self.singleRow and restedFraction > 0 and restedEnd > 0.01 and restedEnd < 0.99 and not capped)
    self.restedPercent = self.singleRow and rested / maximum * 100 or nil
    return restedFraction
end

-- Reputation or honor (the track setting) on the same bar, filled in the
-- source's color. Nothing rested or timed belongs to them.
local function ShowProgress(view, label, current, maximum, color, name, capped)
    local c = view.config
    local fraction = max(0, min(1, current / maximum))
    if view.fillColor ~= color then
        Tint(view.fill, color, 0.98)
        view.fillColor = color
    end
    view.fill:SetSize(max(0.01, c.width * fraction), c.height)
    view.fill:SetShown(fraction > 0)
    view.rested:Hide()
    view.restedMarker:Hide()
    Text.PaintProgress(view, label, current, maximum, name, capped, fraction)
end

local function PaintTracked(self, source)
    BarLayout.StopGain(self)
    local host = self.host
    local label, current, maximum, color, name, capped = Tracked.Read(source)
    if not label then
        HideProgress(self, TEXT.nothing, "", "")
        host:SetShown(S.editMode == true)
        return
    end
    host:Show()
    ShowProgress(self, label, current, maximum, color, name, capped)
    -- An open tooltip follows the new values.
    if GameTooltip:IsOwned(host) then Tooltip(self) end
end

-- Values only: XP, rested and rate changes never move the bar or its dividers.
local function PaintProgressValues(self, level, current, maximum, gained)
    local c, host = self.config, self.host
    local capped = level and (maximum <= 0 or AtEffectiveMaxLevel(self, level))
    local source = Tracked.Source(c.track, capped)
    self.source = source
    if c.showOnGain or self.gainOnly then BarLayout.Activity(self, source == Tracked.XP and level and not capped, gained) end
    local optimizing = c.foreverOptimizer and NS.Client.isForever and NS.loginKind
        and source == Tracked.XP and not capped and level
    if optimizing or self.optimizer then Optimizer.Sync(self, optimizing) end
    if self.questStripShown and not self.optimizer then Optimizer.Paint(self) end
    local playedLevel = c.showLevelTime and NS.loginKind and source == Tracked.XP and not capped and level
    if self.playedActive and not playedLevel then SyncLevelTime(self) end
    if source ~= Tracked.XP then return PaintTracked(self, source) end
    if self.fillColor then
        Tint(self.fill, self.accent, self.fillAlpha)
        self.fillColor = nil
    end
    if not level then
        HideProgress(self, TEXT.unavailable, "", TEXT.unavailableDetails)
        host:SetShown(S.editMode == true)
        return
    end
    host:SetShown(S.editMode or not (c.hideAtMax and capped))
    if maximum <= 0 then
        HideProgress(self, TEXT.levelValue:format(level), TEXT.maxLevel, S.editMode and TEXT.preview or "")
        return
    end
    local fraction = max(0, min(1, current / maximum))
    self.fill:SetSize(max(0.01, c.width * fraction), c.height)
    self.fill:SetShown(fraction > 0)
    local rested = PaintRested(self, fraction, maximum, capped)
    if self.singleRow or c.displayStyle == 2 then
        BarLayout.Gain(self, level, maximum, fraction, rested, gained and self.hostVisible and not S.editMode and not capped)
    end
    if self.optimizer then Optimizer.Paint(self, fraction, maximum, self.optimizer.questXP) end
    local rate = (c.showRate or c.showETA) and Rate(self) or nil
    Text.PaintXP(self, level, current, maximum, self.session and self.session.gained or 0, rate, fraction)
    if playedLevel then
        SyncLevelTime(self, playedLevel)
    elseif c.showLevelTime then
        Text.HideLevelTime(self)
    end
    -- An open tooltip follows the new values.
    if GameTooltip:IsOwned(host) then Tooltip(self) end
end

local function PaintValues(self)
    PaintProgressValues(self, XP())
end

local function Render(self)
    Layout(self)
    Pet.Refresh(self)
    local level, current, maximum = XP()
    if level and self.trackEvents and not self.trackEvents.PLAYER_XP_UPDATE then Track(self, level, current, maximum) end
    PaintProgressValues(self, level, current, maximum)
    SyncReputationPlacement()
end

-- The events the track setting and the shown source need (ExperienceTrack.lua).
local XPChanged
local function SyncTrack(self)
    Tracked.SyncEvents(self, self.source, XPChanged)
end

local function CheckSession(self, track)
    if self.session and not track then return end
    local level, current, maximum = XP()
    if not level then
        QueueSession(self)
    else
        InitializeSession(self, level, current, maximum)
        if self.session then Track(self, level, current, maximum) end
    end
end

SessionReady = function(self)
    CheckSession(self)
    PaintValues(self)
    SyncTrack(self)
end

-- Only experience events change the session here.
XPChanged = function(self, event, unit)
    if event == "PLAYER_XP_UPDATE" and unit and unit ~= "player" then return end
    if event == "PLAYER_LEVEL_UP" and self.playedActive and Finite(unit) and unit >= self.playedActive
        and (not self.playedFromLevelUp or unit ~= self.playedLevel) then
        self.playedLevel, self.playedSeconds, self.playedAt = unit, 0, GetTime()
        self.playedFromLevelUp = true
    end
    local level, current, maximum, gained = XP()
    if level then
        if not self.session and NS.loginKind then InitializeSession(self, level, current, maximum) end
        if self.session and (event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP") then
            gained = Track(self, level, current, maximum)
        end
    end
    PaintProgressValues(self, level, current, maximum, gained)
    SyncTrack(self)
end

local function EnterWorld(self)
    Native.Sync(self, true)
    self.sessionAttempts = 5
    CheckSession(self)
    self.cappedLevel = nil
    Render(self)
    if self.optimizer then Optimizer.WorldChanged(self) end
    SyncTrack(self)
end

function M:Enable()
    self.optimizerPaint, self.optimizerTooltip = PaintValues, RefreshTooltip
    self.sessionJob = self.context:Coalesce(.2, SessionReady)
    self.sessionAttempts = 5
    Create(self)
    self.trackEvents = nil
    local context = self.context
    context:Event("PLAYER_ENTERING_WORLD", EnterWorld, IN_COMBAT)
    context:Event("ADDON_LOADED", Native.AddonLoaded, IN_COMBAT)
    CheckSession(self, true)
    Native.Sync(self, true)
    Render(self)
    SyncTrack(self)
end

function M:Refresh()
    self.sessionAttempts = 5
    CheckSession(self)
    Native.Sync(self, true)
    self.cappedLevel = nil
    Render(self)
    SyncTrack(self)
end

function M:Disable()
    Pet.Disable(self)
    self.sessionAttempts = 0
    self.sessionJob:Cancel()
    Native.Sync(self, false)
    if self.optimizer then Optimizer.Stop(self) end
    if self.questStripShown then Optimizer.Paint(self) end
    SyncLevelTime(self)
    if self.host then
        self.host:Hide()
        HostLeave(self.host)
    end
end

-- Edit Mode may end just as combat defers the regular refresh.
function M:HideEditPreview()
    if self.petSample then self.petXP.host:Hide() end
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "experience", {
        label = "Experience bar", order = 630, getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        quickPosition = true, onPreviewMove = SyncReputationPlacement,
        point = function() return POINTS[self.config.point] or "BOTTOM" end,
        historyKeys = { "width", "height", "scale" },
        sizeKeys = { "width", "height", "scale" },
    })
    Pet.RegisterMover(self)
end

-- The menu sample shares the renderer without reading XP, tracking sessions or changing the live bar.
function S.DrawExperienceBarPreview(parent, config, sample, viewport)
    local view = parent.suiteXPPreview
    if not view then
        view = { previewParent = parent }
        parent.suiteXPPreview = view
    end
    view.config = config
    Layout(view)
    local source, level = Tracked.PreviewSource(sample.track or config.track), 42
    if sample.maxLevel then HideProgress(view, TEXT.levelValue:format(level), TEXT.maxLevel, "")
    elseif source ~= Tracked.XP then
        ShowProgress(view, Tracked.Sample(source, sample.xp))
    else
        if view.fillColor then
            Tint(view.fill, view.accent, view.fillAlpha)
            view.fillColor = nil
        end
        local fraction = sample.xp / 100
        view.fill:SetSize(max(.01, config.width * fraction), config.height)
        view.fill:SetShown(fraction > 0)
        PaintRested(view, fraction, 100, false, sample.rested)
        Text.PaintXP(view, level, sample.xp * 1000, 100000, 12000, 24000, fraction)
        Text.PaintLevelTime(view, 3465)
    end
    if config.foreverOptimizer and NS.Client.isForever and source == Tracked.XP and not sample.maxLevel then
        Optimizer.Paint(view, sample.xp / 100, 100, 12)
    elseif view.questStripShown then
        Optimizer.Paint(view)
    end
    Pet.Preview(view, sample)
    local dx, dy = 0, 0
    if viewport then
        local width, height
        width, height, dx, dy = Text.PreviewBounds(view)
        local scale = viewport.fixedScale or viewport.scale * min(1, max(1, viewport.width - 16) / (width * viewport.scale),
            max(1, viewport.height - 16) / (height * viewport.scale))
        if view.host:GetScale() ~= scale then
            view.host:SetScale(scale)
            Layout(view)
            if source == Tracked.XP and not sample.maxLevel then
                PaintRested(view, sample.xp / 100, 100, false, sample.rested)
                if view.questStripShown then Optimizer.Paint(view, sample.xp / 100, 100, 12) end
            end
        end
    end
    return view.host, config.width, config.height + NS.ExperienceBarLayout.BottomPadding(config), dx, dy
end

function S.ResetXPSession()
    if not M.active then return false end
    local level, current, maximum = XP()
    if not level then return false end
    M.session = NewSession(level, current, maximum)
    if M.optimizer then Optimizer.ResetRate(M.optimizer) end
    Save(M)
    PaintValues(M)
    return true
end

function S.ExperienceBarPlacement()
    if M.active and M.hostVisible and M.textLayoutRevision then
        return M.host, Text.VerticalOverflow(M)
    end
end

S.Install(ID, M)
