local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Cooldowns displayed as timer bars ("Display cooldowns as timer bars"):
-- a status bar beside the icon fed the icon's own native duration objects,
-- and optional charge segments (a count fill and the recharge segment).
local K = C.Const
local TrackingBars = {}
C.TrackingBars = TrackingBars
local emptyDuration
local EMPTY = C.EMPTY

-- The fill color: the entry's own (barColor, "" the bar's), the class color
-- while it is readable, else the bar's own color (the charge segments shade
-- what is stored here; a new color repaints them).
local function Paint(bar, view, entry)
    local r, g, b
    local hex = entry and (entry.ov or EMPTY).barColor
    if hex and hex ~= "" then
        r, g, b = K.HexRGB(hex)
    else
        hex = nil
        if view.barClass then r, g, b = K.ClassRGB() end
        local fill = K.BAR_RGB
        if not r then r, g, b = view.barR or fill[1], view.barG or fill[2], view.barB or fill[3] end
    end
    bar:SetStatusBarColor(r, g, b)
    bar.r, bar.g, bar.b, bar.hex, bar.segmentStyle = r, g, b, hex, nil
end

-- Only one cooldown supplies the countdown. The charge widget keeps its
-- own timer when the main cooldown clears as the first charge returns.
function TrackingBars.UpdateChargeText(icon)
    if not icon.chargeCd then return end
    local shown = icon.lastTime == true and icon.chargeSet == true and icon.cdSet ~= true
    if icon.chargeTime ~= shown then
        icon.chargeTime = shown
        icon.chargeCd:SetHideCountdownNumbers(not shown)
    end
end

function TrackingBars.StyleChargeText(icon, view)
    local cd, state = icon.chargeCd, C.state
    local text = cd:GetCountdownFontString()
    local h = icon.h or select(2, K.IconSize(view))
    local size = K.TextSize(view.cdSize, K.FONT.countdown, h) + (state.readableValues and 2 or 0)
    if text then
        S.SetStyledFont(text, state.font, size, state.fontFlags, state.fontRendering,
            state.fontShadow, state.fontShadowOpacity, state.fontShadowDistance)
        text:SetTextColor(state.cdR or 1, state.cdG or 1, state.cdB or 1)
    end
    cd:SetCountdownFormatter(icon.lastFmt)
end

-- Countdown X and Y (view.cdX/cdY) move it from its place on the icon or the timer bar.
function TrackingBars.PlaceCountdown(icon, cooldown, view)
    local text = cooldown:GetCountdownFontString()
    if not text then return end
    local x, y = view.cdX or 0, view.cdY or 0
    text:ClearAllPoints()
    if icon.durationBar then
        text:SetPoint("RIGHT", icon.timerBar, "RIGHT", x - 4, y)
    else
        text:SetPoint("CENTER", cooldown, "CENTER", x, y)
    end
end

local function PlaceCountdowns(icon, view)
    TrackingBars.PlaceCountdown(icon, icon.cd, view)
    if icon.chargeCd then TrackingBars.PlaceCountdown(icon, icon.chargeCd, view) end
end

-- Presentation of the existing cooldown entry; the native duration, event
-- routing, ownership, binding and tooltip stay with the icon owner.
function TrackingBars.Style(icon, view)
    local wanted = view.kind == K.KIND.COOLDOWN and view.cooldownDuration == true
    local bar = icon.timerBar
    if not bar and wanted then
        bar = S.CreateFrame("StatusBar", nil, icon)
        bar:SetFrameLevel(icon:GetFrameLevel())
        bar.bg = S.CreateTexture(bar, nil, "BACKGROUND")
        bar.bg:SetAllPoints(bar)
        bar.name = S.CreateFontString(icon.over, nil, "OVERLAY")
        icon.timerBar = bar
    end
    icon.durationBar = wanted
    if not bar then
        -- A plain icon keeps the native countdown until it has an X or Y, and gets the centre back after.
        local moved = (view.cdX or 0) ~= 0 or (view.cdY or 0) ~= 0
        if moved or icon.cdMoved then PlaceCountdowns(icon, view) end
        icon.cdMoved = moved or nil
        return
    end
    bar:SetShown(wanted)
    bar.name:SetShown(wanted and view.barName ~= false)
    if not wanted then
        PlaceCountdowns(icon, view)
        return
    end
    local inset, h = icon.border or 0, icon.h
    local shown = view.barIcon ~= false
    local right = view.barIconSide == K.BAR_ICON_SIDE.RIGHT
    icon.tex:SetShown(shown)
    icon.tex:ClearAllPoints()
    icon.tex:SetSize(h - inset * 2, h - inset * 2)
    icon.tex:SetPoint(right and "TOPRIGHT" or "TOPLEFT", icon, right and "TOPRIGHT" or "TOPLEFT", right and -inset or inset, -inset)
    icon.tex:SetTexCoord(K.Crop(view, h, h))
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", icon, "TOPLEFT", shown and not right and h + 2 or inset, -inset)
    bar:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", shown and right and -h - 2 or -inset, inset)
    local texture = S.ResolveTexture(view.barTexture, K.BAR_TEXTURE)
    bar:SetStatusBarTexture(texture)
    bar.texture = texture
    Paint(bar, view, icon.entry)
    bar.innerWidth, bar.innerHeight = icon.w - (shown and h + 2 or 0) - inset * 2, h - inset * 2
    -- "Show a spark" on the fill's edge (K.Spark), hidden while charge
    -- segments draw the bar (Charges).
    if bar.spark or view.barSpark then K.Spark(bar, view.barSpark == true, bar, true, bar:GetStatusBarTexture(), bar.innerHeight, K.Px()) end
    if bar.spark and bar.segmentMode then bar.spark:Hide() end
    bar.chargeSegments, bar.chargeDim = view.barChargeSegments == true, view.barChargeDim ~= false
    bar.segmentStyle = nil
    bar.bg:SetColorTexture(0, 0, 0, (view.barBgAlpha or K.BAR_BG_ALPHA) / 100)
    NS.ShapeArt.ShapeBar(bar, view.barMaterial, bar:GetStatusBarTexture(), bar.bg)
    bar.direction = view.barFill == K.BAR_FILL.FILL and Enum.StatusBarTimerDirection.ElapsedTime
        or Enum.StatusBarTimerDirection.RemainingTime
    local label = bar.name
    S.SetStyledFont(label, C.state.font, K.TextSize(nil, K.FONT.barText, h), C.state.fontFlags,
        C.state.fontRendering, C.state.fontShadow, C.state.fontShadowOpacity, C.state.fontShadowDistance)
    label:ClearAllPoints()
    label:SetPoint("LEFT", bar, "LEFT", 4, 0)
    label:SetWidth(math.max(1, icon.w - (shown and h + 2 or 0) - 48))
    label:SetWordWrap(false)
    label:SetJustifyH("LEFT")
    label:SetText(K.EntryLabel(icon.entry))
    PlaceCountdowns(icon, view)
end

-- Per-spell parts of a bar row (Icons.Apply, on a new entry or choice):
-- its name, and its color when the entry's own color changed.
function TrackingBars.Entry(icon, entry, view)
    local bar = icon.timerBar
    bar.name:SetText(K.EntryLabel(entry))
    local hex = (entry.ov or EMPTY).barColor
    if hex == "" then hex = nil end
    if bar.hex ~= hex then Paint(bar, view, entry) end
end

function TrackingBars.Duration(icon, duration)
    local bar = icon.durationBar and icon.timerBar
    if not bar then return end
    bar.duration = duration
    if bar.segmentMode then return end
    if not duration then
        if not emptyDuration then
            emptyDuration = C_DurationUtil.CreateDuration()
            emptyDuration:SetTimeFromStart(0, 0)
        end
        duration = emptyDuration
    end
    bar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, bar.direction)
end

function TrackingBars.Charges(icon, charges, duration)
    local bar = icon.durationBar and icon.timerBar
    if not bar then return end
    local maximum = charges and charges.maxCharges
    local wanted = bar.chargeSegments and S.Public(maximum) and type(maximum) == "number"
        and maximum > 1 and maximum <= 20 and maximum == math.floor(maximum)
    local current = wanted and charges.currentCharges
    local restricted = wanted and NS.Client.requiresQuantityTag and not S.Public(current)
    if not wanted or restricted then
        if bar.segmentMode then
            bar.segmentMode, bar.segmentStyle = false, nil
            if bar.spark then bar.spark:SetShown(bar.sparkOn == true) end
            bar.countFill:Hide()
            bar:GetStatusBarTexture():SetAlpha(1)
            bar.recharge:Hide()
            for _, mark in ipairs(bar.separators) do mark:Hide() end
            TrackingBars.Duration(icon, restricted and duration or bar.duration)
        elseif restricted and duration and duration ~= bar.duration then
            TrackingBars.Duration(icon, duration)
        end
        return
    end
    if not bar.recharge then
        -- Segment fills above the bar, under the countdown (K.LEVEL).
        local level = icon:GetFrameLevel() + K.LEVEL.fill
        bar.countFill = S.CreateFrame("StatusBar", nil, bar)
        bar.countFill:SetAllPoints(bar)
        bar.countFill:SetFrameLevel(level)
        bar.recharge = S.CreateFrame("StatusBar", nil, bar)
        bar.recharge:SetFrameLevel(level)
        bar.separators = {}
    end
    if bar.spark and not bar.segmentMode then bar.spark:Hide() end
    bar.segmentMode = true
    bar:GetStatusBarTexture():SetAlpha(0)
    bar.countFill:Show()
    bar.countFill:SetMinMaxValues(0, maximum)
    bar.countFill:SetValue(current)
    local recharge = bar.recharge
    if bar.segmentStyle ~= maximum then
        bar.segmentStyle = maximum
        bar.countFill:SetStatusBarTexture(bar.texture)
        bar.countFill:SetStatusBarColor(bar.r, bar.g, bar.b)
        recharge:ClearAllPoints()
        recharge:SetPoint("LEFT", bar.countFill:GetStatusBarTexture(), "RIGHT", 0, 0)
        recharge:SetSize(bar.innerWidth / maximum, bar.innerHeight)
        recharge:SetStatusBarTexture(bar.texture)
        local shade = bar.chargeDim and .5 or 1
        recharge:SetStatusBarColor(bar.r * shade, bar.g * shade, bar.b * shade)
        for n = 1, math.max(#bar.separators, maximum - 1) do
            local mark = bar.separators[n]
            if not mark then
                mark = S.CreateTexture(bar.countFill, nil, "OVERLAY")
                bar.separators[n] = mark
            end
            mark:SetShown(n < maximum)
            if n < maximum then
                mark:ClearAllPoints()
                mark:SetPoint("TOPLEFT", bar, "TOPLEFT", K.Snap(bar.innerWidth * n / maximum), 0)
                mark:SetSize(K.Px(), bar.innerHeight)
                mark:SetColorTexture(0, 0, 0, .8)
            end
        end
    end
    local active = charges.isActive
    recharge:SetShown(S.Public(active) and active == true and duration ~= nil)
    if duration then recharge:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime) end
end
