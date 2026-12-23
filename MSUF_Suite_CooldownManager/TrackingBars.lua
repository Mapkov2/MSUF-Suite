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
local INTERPOLATION = Enum.StatusBarInterpolation
local FROM, TO = { "LEFT", "RIGHT", "BOTTOM", "TOP" }, { "RIGHT", "LEFT", "TOP", "BOTTOM" }
function TrackingBars.Axis(bar, view)
    local axis = view.fillAxis or 1
    bar.barSmooth = view.barSmooth == true
    bar.ease = bar.barSmooth and INTERPOLATION.ExponentialEaseOut or INTERPOLATION.Immediate
    if bar.fillAxis == axis then return end
    if bar.fillAxis or axis ~= 1 then
        bar:SetOrientation(axis > 2 and "VERTICAL" or "HORIZONTAL")
        bar:SetReverseFill(axis == 2 or axis == 4)
    end
    bar.fillAxis = axis
end
function TrackingBars.Mark(mark, bar, w, h, fraction, px)
    local axis = bar.fillAxis or 1
    if axis == 2 or axis == 4 then fraction = 1 - fraction end
    local v = axis > 2
    mark:ClearAllPoints()
    mark:SetPoint("TOPLEFT", bar, "TOPLEFT", v and 0 or K.Snap(w * fraction), v and -K.Snap(h * (1 - fraction)) or 0)
    mark:SetSize(v and w or px, v and px or h)
end
function TrackingBars.Spark(holder, on, parent, own, bar, thickness, px)
    K.Spark(holder, on, parent, own, bar:GetStatusBarTexture(), thickness, px)
    if not on or not holder.spark or bar.fillAxis == 1 then return end
    local spark = holder.spark
    spark:ClearAllPoints()
    spark:SetPoint("CENTER", bar:GetStatusBarTexture(), TO[bar.fillAxis], 0, 0)
    if bar.fillAxis > 2 then spark:SetSize(thickness, 2 * px) end
end
local function PlaceBar(icon, bar, view, inset)
    local vertical = (view.fillAxis or 1) > 2
    local h = vertical and icon.w or icon.h
    local shown, right = view.barIcon ~= false, view.barIconSide == K.BAR_ICON_SIDE.RIGHT
    local lead = shown and (h + 2) or 0
    local point = vertical and (right and "BOTTOMLEFT" or "TOPLEFT") or (right and "TOPRIGHT" or "TOPLEFT")
    icon.tex:SetShown(shown)
    icon.tex:ClearAllPoints()
    icon.tex:SetSize(h - inset * 2, h - inset * 2)
    icon.tex:SetPoint(point, icon, point, right and not vertical and -inset or inset, vertical and right and inset or -inset)
    icon.tex:SetTexCoord(K.Crop(view, h, h))
    bar:ClearAllPoints()
    local a, b = right and 0 or lead, right and lead or 0
    bar:SetPoint("TOPLEFT", icon, "TOPLEFT", vertical and inset or inset + a, vertical and -inset - a or -inset)
    bar:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", vertical and -inset or -inset - b, vertical and inset + b or inset)
    bar.innerWidth = icon.w - (vertical and 0 or lead) - inset * 2
    bar.innerHeight = icon.h - (vertical and lead or 0) - inset * 2
    TrackingBars.Axis(bar, view)
    return h, shown
end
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
    local h = icon.durationBar and (view.fillAxis or 1) > 2 and icon.w or icon.h or select(2, K.IconSize(view))
    local size = K.TextSize(view.cdSize, K.FONT.countdown, h)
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
    if icon.durationBar and (view.fillAxis or 1) > 2 then
        text:SetPoint("CENTER", icon.timerBar, "CENTER", x, y)
    elseif icon.durationBar then
        text:SetPoint("RIGHT", icon.timerBar, "RIGHT", x - 4, y)
    else
        text:SetPoint("CENTER", cooldown, "CENTER", x, y)
    end
end

local function PlaceCountdowns(icon, view)
    TrackingBars.PlaceCountdown(icon, icon.cd, view)
    if icon.chargeCd then TrackingBars.PlaceCountdown(icon, icon.chargeCd, view) end
end

-- The look and place of the charge segments on the bar as it is now. The
-- count and a running recharge stay (a count can be secret: never replayed).
local function PlaceSegments(bar)
    local recharge, maximum, axis = bar.recharge, bar.segmentMode, bar.fillAxis or 1
    bar.segmentStyle = maximum
    bar:GetStatusBarTexture():SetAlpha(0)
    bar.countFill:SetStatusBarTexture(bar.texture)
    bar.countFill:SetStatusBarColor(bar.r, bar.g, bar.b)
    recharge:ClearAllPoints()
    TrackingBars.Axis(bar.countFill, bar)
    TrackingBars.Axis(recharge, bar)
    recharge:SetPoint(FROM[axis], bar.countFill:GetStatusBarTexture(), TO[axis], 0, 0)
    recharge:SetSize(axis > 2 and bar.innerWidth or bar.innerWidth / maximum,
        axis > 2 and bar.innerHeight / maximum or bar.innerHeight)
    recharge:SetStatusBarTexture(bar.texture)
    -- Both pieces share one full-track mask. Their internal boundary stays straight.
    if bar.segmentMaterial or bar.segmentTrack then
        if not bar.segmentTrack then
            bar.segmentTrack = bar.countFill:CreateTexture()
            bar.segmentTrack:SetAllPoints(bar)
        end
        NS.ShapeArt.ShapeBar(bar.countFill, bar.segmentMaterial, bar.segmentTrack,
            bar.countFill:GetStatusBarTexture(), recharge:GetStatusBarTexture())
    end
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
            TrackingBars.Mark(mark, bar, bar.innerWidth, bar.innerHeight, n / maximum, K.Px())
            mark:SetColorTexture(0, 0, 0, .8)
        end
    end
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
    if not bar then
        -- A plain icon keeps the native countdown until it has an X or Y, and gets the centre back after.
        local moved = (view.cdX or 0) ~= 0 or (view.cdY or 0) ~= 0
        if moved or icon.cdMoved then PlaceCountdowns(icon, view) end
        icon.cdMoved = moved or nil
        return
    end
    bar:SetShown(wanted)
    bar.name:SetShown(wanted and view.barName ~= false and (view.fillAxis or 1) <= 2)
    if not wanted then
        PlaceCountdowns(icon, view)
        return
    end
    local h, shown = PlaceBar(icon, bar, view, icon.border or 0)
    local texture = S.ResolveTexture(view.barTexture, K.BAR_TEXTURE)
    bar:SetStatusBarTexture(texture)
    bar.texture = texture
    Paint(bar, view, icon.entry)

    -- "Show a spark" on the fill's edge (K.Spark), hidden while charge
    -- segments draw the bar (Charges).
    if bar.spark or view.barSpark then TrackingBars.Spark(bar, view.barSpark == true, bar, true, bar, h - 2 * (icon.border or 0), K.Px()) end
    if bar.spark and bar.segmentMode then bar.spark:Hide() end
    bar.chargeSegments, bar.chargeDim = view.barChargeSegments == true, view.barChargeDim ~= false
    bar.emptyTimer = nil
    bar.bg:SetColorTexture(0, 0, 0, (view.barBgAlpha or K.BAR_BG_ALPHA) / 100)
    bar.segmentMaterial = view.barMaterial
    NS.ShapeArt.ShapeBar(bar, view.barMaterial, bar:GetStatusBarTexture(), bar.bg)
    bar.direction = view.barFill == K.BAR_FILL.FILL and Enum.StatusBarTimerDirection.ElapsedTime
        or Enum.StatusBarTimerDirection.RemainingTime
    if bar.segmentMode then PlaceSegments(bar) end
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
    if not duration and bar.emptyTimer then return end
    bar.emptyTimer = not duration
    if not duration then
        if not emptyDuration then
            emptyDuration = C_DurationUtil.CreateDuration()
            emptyDuration:SetTimeFromStart(0, 0)
        end
        duration = emptyDuration
    end
    bar:SetTimerDuration(duration, bar.ease, bar.direction)
end

local function SingleTimer(icon, bar, duration)
    if not bar.segmentMode then
        if duration and duration ~= bar.duration then TrackingBars.Duration(icon, duration) end
        return
    end
    bar.segmentMode, bar.segmentStyle, bar.emptyTimer = false, nil, nil
    if bar.spark then bar.spark:SetShown(bar.sparkOn == true) end
    bar.countFill:Hide()
    bar:GetStatusBarTexture():SetAlpha(1)
    bar.recharge:Hide()
    for _, mark in ipairs(bar.separators) do mark:Hide() end
    TrackingBars.Duration(icon, duration or bar.duration)
end

-- An icon can return from the pool as an item or totem, even if its bar
-- was hidden at release. Those paths never request charge segments.
function TrackingBars.Recycle(icon)
    local bar = icon.timerBar
    icon.mainDuration, bar.duration, bar.emptyTimer = nil, nil, nil
    if bar.segmentMode then SingleTimer(icon, bar) end
end

local function SegmentStyle(icon, bar, maximum)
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
    bar.segmentMode = maximum
    bar.countFill:Show()
    bar.countFill:SetMinMaxValues(0, maximum)
    bar.lastValue, bar.rechargeOn = nil, nil
    PlaceSegments(bar)
end

function TrackingBars.Charges(icon, charges, duration, maximum)
    local bar = icon.durationBar and icon.timerBar
    if not bar then return end
    if not bar.chargeSegments then return SingleTimer(icon, bar) end
    -- Live timing already validated the limit and only supplies an active recharge.
    local live = maximum ~= nil
    if not live then
        maximum = charges and charges.maxCharges
        if not S.Public(maximum) or type(maximum) ~= "number" then return SingleTimer(icon, bar) end
    end
    if not (maximum > 1 and maximum <= 20 and maximum == math.floor(maximum)) then
        return SingleTimer(icon, bar)
    end
    local current = charges.currentCharges
    local plain = S.Public(current)
    -- A charge is a bar value only when the producer supplied Scalar.
    local caps = NS.Client.SecretCaps
    if plain and type(current) ~= "number" or not plain and NS.Client.requiresQuantityTag
        and not (caps and NS.Client.HasSecretCaps(current, caps.Scalar)) then
        return SingleTimer(icon, bar, duration)
    end
    if bar.segmentStyle ~= maximum then SegmentStyle(icon, bar, maximum) end
    if not plain or bar.lastValue ~= current then
        bar.countFill:SetValue(current, bar.ease)
        bar.lastValue = plain and current or nil
    end
    local shown = duration ~= nil
    if shown and not live then
        local active = charges.isActive
        shown = S.Public(active) and active == true
    end
    if bar.rechargeOn ~= shown then
        bar.rechargeOn = shown
        bar.recharge:SetShown(shown)
    end
    if shown then bar.recharge:SetTimerDuration(duration, bar.ease, Enum.StatusBarTimerDirection.ElapsedTime) end
end

-- All bindings use native timer interpolation, never a Lua animation per bar.
local timerOptions = {}
function TrackingBars.BindAura(rec, part)
    local opts, button = timerOptions, part.button
    opts.interpolation = part.bar.ease
    if rec.stackFill then
        part.appMax = rec.lk.smax
        opts.maxApplications, opts.direction = part.appMax, nil
        button:SetApplicationBar(part.bar, opts)
    elseif not part.external then
        local dir = Enum.StatusBarTimerDirection
        opts.direction, opts.maxApplications = rec.fill == K.BAR_FILL.FILL and dir.ElapsedTime or dir.RemainingTime, nil
        button:SetDurationBar(part.bar, opts)
    end
end

function TrackingBars.PlaceAura(rec, part, lk, b, icon)
    local bar, bg, bw, v = part.bar, part.bg, lk.bw, lk.tall
    local left, size = lk.side == K.BAR_ICON_SIDE.LEFT, v and lk.w or lk.h
    local point = v and (left and "TOPLEFT" or "BOTTOMLEFT") or (left and "TOPLEFT" or "TOPRIGHT")
    icon:SetPoint(point, b, point, (left or v) and bw or -bw, v and not left and bw or -bw)
    icon:SetSize(size - 2 * bw, size - 2 * bw)
    icon:SetShown(lk.icon)
    bg:ClearAllPoints()
    bg:SetPoint("TOPLEFT", b, "TOPLEFT", bw, -bw)
    bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -bw, bw)
    bg:SetTexture(lk.tex)
    bg:SetVertexColor(lk.fr * .25, lk.fg * .25, lk.fb * .25, lk.bgA)
    local a, z = lk.icon and left and size or bw, lk.icon and not left and size or bw
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", b, "TOPLEFT", v and bw or a, v and -a or -bw)
    bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", v and -bw or -z, v and z or bw)
    TrackingBars.Axis(bar, rec.view or EMPTY)
    bar:SetStatusBarTexture(lk.tex)
    bar:SetStatusBarColor(lk.fr, lk.fg, lk.fb, 1)
    return bar, bg, size - 2 * bw
end
