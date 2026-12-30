local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Cooldown icon frames: one pool per bar keyed by entry key. Styling runs
-- only when the bar's style generation moved; per-entry parts (swipe mode,
-- threshold formatter, bling, texture) are memoized on the icon, so a
-- repeated sync with unchanged inputs writes nothing. Icons are plain
-- frames under our own bar frames, never secure, so every setter used by
-- the time and effect layers stays legal in combat.
local K = C.Const
local KIND, SWIPE = K.KIND, K.SWIPE
local Icons = {}
C.Icons = Icons
local EMPTY = C.EMPTY
local TotemCoverage = C.TotemCoverage or EMPTY
local pools = {}
local syncGen = 0
local FONT, TextSize = K.FONT, K.TextSize
local SWIPE_ALPHA = K.SWIPE_ALPHA
local issecret, GetTotemInfo = NS.IsSecret, GetTotemInfo

local CreateIcon, NewCooldown, PingTarget = C.IconFrames.Create, C.IconFrames.Cooldown, C.IconFrames.PingTarget
local TextLevel, PlaceCountLevel, DETAIL = C.IconFrames.TextLevel, C.IconFrames.PlaceCountLevel, C.IconFrames.TEXT_DETAIL
-- MSUF's icon shape (icon.shape, nil when square): one mask over the icon
-- art, the swipes and the press flash, set by the decoration, which makes the
-- flash and the charge swipe of a shaped icon first (so none is made later in
-- combat). While an icon has a shape the glows paint rings (Effects.Shapes);
-- the decoration repaints the icon's glow (StyleDecorated: Effects.Reshaped).
local shaped = setmetatable({}, { __mode = "k" }) -- icons with a shape (their glows paint rings)
local function Shape(icon, shape)
    local cooldowns = icon.cooldowns
    if not cooldowns then
        cooldowns = {}
        icon.cooldowns = cooldowns
    end
    cooldowns[1], cooldowns[2] = icon.cd, icon.chargeCd
    local pulse = icon.pressPulse
    local drawn = NS.HostBridge.ApplyIconShape(icon, shape, icon.tex, cooldowns, icon.tex, pulse and pulse:GetParent())
    drawn = drawn ~= K.SQUARE and drawn or nil
    if drawn == icon.shape then return end
    icon.shape = drawn
    if drawn then K.RingArt(drawn) end
    shaped[icon] = drawn and true or nil
    C.Effects.Shapes(next(shaped) ~= nil)
end

-- The recharge swipe and edge have their own settings.
function Icons.StyleCharge(icon)
    local cooldown, entry = icon.chargeCd, icon.entry
    if not cooldown then return end
    local view = entry and C.views[entry.slot] or EMPTY
    local ov = entry and entry.ov or EMPTY
    cooldown:SetDrawSwipe(not view.numbers and K.Pick(ov, view, "chargeSwipe") == true)
    local edge = ov.chargeEdge
    if edge == nil then edge = view.chargeEdge end
    cooldown:SetDrawEdge(not view.numbers and edge ~= false)
    local r, g, b = K.SwipeRGB(view)
    cooldown:SetSwipeColor(r, g, b, (view.swipeAlpha or SWIPE_ALPHA) / 100)
end

local PlaceSwipe = C.IconFrames.PlaceSwipe

function Icons.ChargeCooldown(icon)
    local cooldown = icon.chargeCd
    if cooldown then return cooldown end
    cooldown = NewCooldown(icon, not icon.masqued and icon.cd.cdInset)
    cooldown:SetDrawSwipe(false)
    cooldown:SetDrawEdge(true)
    cooldown:SetDrawBling(false)
    icon.lastChargeBling = false
    local view = icon.styleView or (icon.entry and C.views[icon.entry.slot]) or EMPTY
    cooldown:SetFrameLevel(TextLevel(icon, icon.sample, view, view.cdLayer, DETAIL.charge)
        or icon:GetFrameLevel() + K.LEVEL.charge)
    icon.chargeCd, icon.chargeTime = cooldown, nil
    Icons.StyleCharge(icon)
    C.TrackingBars.StyleChargeText(icon, view)
    C.TrackingBars.PlaceCountdown(icon, cooldown, view)
    C.TrackingBars.UpdateChargeText(icon)
    return cooldown
end

------------------------------------------------------------------ styling
local function Font(fontString, size, r, g, b)
    local state = C.state
    S.SetStyledFont(fontString, state.font, size, state.fontFlags, state.fontRendering,
        state.fontShadow, state.fontShadowOpacity, state.fontShadowDistance)
    fontString:SetTextColor(r or 1, g or 1, b or 1)
end

local function PlaceText(fontString, icon, pos, inset, x, y)
    if not K.POINTS[pos] then pos = 9 end
    local point = K.POINTS[pos]
    fontString:ClearAllPoints()
    fontString:SetPoint(point, icon, point, K.POINT_X[pos] * inset + (x or 0), K.POINT_Y[pos] * inset + (y or 0))
    fontString:SetJustifyH(K.JUSTIFY[pos])
end

local function KeyBadge(icon, view)
    local key = icon.keyText
    local shown = key and not view.numbers and view.keybind == true and view.keybindBadge == true and icon.lastKey ~= "" and icon.lastKey ~= nil
    local bg, border = icon.keyBackground, icon.keyBorder
    if shown and not bg then
        border = S.CreateTexture(icon.over, nil, "BACKGROUND", nil, -1)
        bg = S.CreateTexture(icon.over, nil, "BACKGROUND", nil, 0)
        icon.keyBackground, icon.keyBorder = bg, border
    end
    if not bg then return end
    bg:SetShown(shown == true)
    border:SetShown(shown == true)
    if not shown then return end
    local pad = K.Pixels(view.keybindPadding or 2)
    local edge = K.Pixels(1)
    bg:ClearAllPoints()
    bg:SetPoint("TOPLEFT", key, "TOPLEFT", -pad, pad)
    bg:SetPoint("BOTTOMRIGHT", key, "BOTTOMRIGHT", pad, -pad)
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", bg, "TOPLEFT", -edge, edge)
    border:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", edge, -edge)
    local r, g, b = K.HexRGB(view.keybindBackground or "101010")
    bg:SetColorTexture(r, g, b, .9)
    r, g, b = K.HexRGB(view.keybindBorder or "808080")
    border:SetColorTexture(r, g, b, 1)
end

Icons.KeyBadge = KeyBadge
local function StyleKey(icon, view)
    local key = icon.keyText
    if not key then return end
    local state = C.state
    local size = TextSize(view.keybindSize, FONT.keybind, icon.durationBar and (view.fillAxis or 1) > 2 and icon.w or icon.h or 36)
    Font(key, size, state.keyR, state.keyG, state.keyB)
    PlaceText(key, icon, view.keybindPos or 3, K.Pixels(1) + (icon.border or 0))
    key:SetShown(view.keybind == true and not view.numbers)
    KeyBadge(icon, view)
end

-- Countdown, charge/stack text and which of the two is on top, per entry
-- (per-spell choices over the bar's switches; the preview's sample icons
-- carry no choices). Memoized: a repeated pass writes nothing. A hidden
-- count is cleared here and never written while hidden (icon.stackOn,
-- read by Time). Countdown on top lifts the swipe, which draws the
-- countdown, above the text frame.
local function Texts(icon, view, ov)
    local time = K.Choice(ov.timeText, K.BarTime(view))
    if icon.lastTime ~= time then
        icon.lastTime = time
        icon.cd:SetHideCountdownNumbers(not time)
        C.TrackingBars.UpdateChargeText(icon)
    end
    local stack = K.Choice(ov.stackText, K.BarStacks(view, true))
    icon.stackOn = stack
    if not stack and icon.countOff ~= true then
        icon.countOff, icon.lastCount = true, nil
        icon.count:SetText("")
    end
    local top = K.Choice(ov.textTop, K.BarStacksTop(view))
    local base = icon:GetFrameLevel()
    if icon.lastTop ~= top or icon.textBaseLevel ~= base then
        icon.lastTop, icon.textBaseLevel = top, base
        icon.cd:SetFrameLevel(TextLevel(icon, icon.sample, view, view.cdLayer, top and DETAIL.under or DETAIL.over)
            or base + (top and K.LEVEL.countdown or K.LEVEL.top))
    end
end

-- The border texture of an icon or timer row (view.borderArt), else solid edges `border` wide.
local function StyleBorder(icon, art, border, w, h, r, g, b)
    K.PlaceEdges(icon.edges, icon, art and 0 or border, r, g, b, 1)
    local surface = icon.borderSurface
    if not (art or surface) then return end
    if not surface then
        surface = { owner = icon, anchor = icon.tex, over = icon.over }
        icon.borderSurface = surface
    end
    NS.ShapeArt.PaintBorder(surface, art, w, h, K.Px(), r, g, b, 1)
end

-- Full style pass; callers gate it on view.styleGen (the preview calls it directly).
local function StylePlain(icon, view, width, height, framed)
    local state = C.state
    local w, h = K.IconSize(view)
    if width and height then w, h = width, height end
    icon.w, icon.h = w, h
    icon.durationBar = view.kind == KIND.COOLDOWN and view.cooldownDuration == true
    if icon.quality then
        local size = math.min(w, h) * .5
        icon.quality:SetSize(size, size)
    end
    icon:SetSize(w, h)
    local level = icon:GetFrameLevel()
    if icon.chargeCd then
        icon.chargeCd:SetFrameLevel(TextLevel(icon, icon.sample, view, view.cdLayer, DETAIL.charge) or level + K.LEVEL.charge)
    end
    if icon.glow then icon.glow:SetFrameLevel(level + K.LEVEL.glow) end
    if icon.glow and icon.glow.lines then C.GlowLines.Level(icon.glow.lines, level + K.LEVEL.glow) end
    if icon.ants then icon.ants:SetFrameLevel(level + K.LEVEL.assist) end
    icon.over:SetFrameLevel(level + K.LEVEL.text)
    -- Masque places the art and draws the border of the icons it takes over.
    local masqued = icon.masqued
    local art = not masqued and view.borderArt or nil
    local border = masqued and 0 or K.Pixels(art and select(2, NS.ShapeArt.FitBorder(art, w, h, K.Px())) or K.BorderWidth(view))
    icon.border, framed = border, framed or art
    local r, g, b = view.borderR or 0, view.borderG or 0, view.borderB or 0
    if view.borderClass then
        local cr, cg, cb = K.ClassRGB()
        if cr then r, g, b = cr, cg, cb end
    end
    StyleBorder(icon, art, border, w, h, r, g, b)
    local tex = icon.tex
    tex:SetShown(not view.numbers)
    if not masqued then
        local inset = framed and border or 0
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", icon, "TOPLEFT", inset, -inset)
        tex:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -inset, inset)
        tex:SetTexCoord(K.Crop(view, w - 2 * inset, h - 2 * inset))
        local swipeInset = (framed or view.kind == KIND.COOLDOWN and view.cooldownDuration) and 0 or border
        PlaceSwipe(icon.cd, icon, tex, swipeInset)
        if icon.chargeCd then PlaceSwipe(icon.chargeCd, icon, tex, swipeInset) end
    else
        C.Masque.Size(icon, pools[view.key], w, h)
        icon.cd.cdInset = nil
        -- Masque owns only the primary cooldown. The charge follows its texture.
        if icon.chargeCd then PlaceSwipe(icon.chargeCd, icon, tex, 0) end
    end
    local cooldown = icon.cd
    r, g, b = K.SwipeRGB(view)
    cooldown:SetSwipeColor(r, g, b, (view.swipeAlpha or SWIPE_ALPHA) / 100)
    cooldown:SetDrawEdge(not view.numbers and view.edge == true)
    -- Fonts before Texts: it clears a hidden count, and a new icon's count
    -- may take no text before its first font.
    local text = cooldown:GetCountdownFontString()
    if icon.durationBar and (view.fillAxis or 1) > 2 then h = w end
    if text then Font(text, TextSize(view.cdSize, FONT.countdown, h), state.cdR, state.cdG, state.cdB) end
    Font(icon.count, TextSize(view.stackSize, FONT.stacks, h), state.stackR, state.stackG, state.stackB)
    local entry = icon.entry
    icon.textBaseLevel = nil -- a new countdown layer places the swipe again
    Texts(icon, view, entry and entry.ov or EMPTY)
    -- Live buff icons (AuraButtons Style) place the count from the art inside the border; buff-bar
    -- views reach this path only as menu samples, which must show the live position.
    local countInset = K.Pixels(1) + ((K.AURA_KINDS[view.kind] and framed) and 2 or 1) * border
    PlaceText(icon.count, icon, view.stackPos or 9, countInset, view.stackX, view.stackY)
    PlaceCountLevel(icon, view)
    StyleKey(icon, view)
    if icon.chargeCd then C.TrackingBars.StyleChargeText(icon, view) end
    C.TrackingBars.Style(icon, view)
    icon.styleGen, icon.styleView = view.styleGen, view
    if icon.glow or icon.ants or view.kickMark then C.Effects.Refit(icon) end
end

-- A shaped icon's square edges: the plain style keeps placing icon.edges (its
-- code stays Suite main's), so they go to a set on a hidden holder while the
-- shape's rings show; the icon's own set, hidden, comes back when it is
-- square again, and the plain style that follows places it.
local function SinkEdges(icon, shaped)
    local own = icon.ownEdges
    if shaped and not own then
        icon.ownEdges = icon.edges
        K.PlaceEdges(icon.edges, icon, 0)
        if not icon.edgeSink then
            local sink = S.CreateFrame("Frame", nil, icon)
            sink:Hide()
            icon.edgeSink, icon.sunkEdges = sink, K.NewEdges(sink, 7)
        end
        icon.edges = icon.sunkEdges
    elseif own and not shaped then
        icon.edges, icon.ownEdges = own, nil
    end
end

-- MSUF's skin and shape on an icon (view.decor, K.Decor): skin layers are
-- textures of the icon frame around its texture (a timer bar's square icon
-- too), under the swipe and texts, drawn at the bar's size on every row (the
-- aura overlay above an icon is styled for the bar: AuraButtons.lua); a
-- shape masks the icon and its swipes and draws rings of its shape.
local decorated = setmetatable({}, { __mode = "k" }) -- icons MSUF draws on
-- A shaped icon's charge swipe is made by its decoration (out of combat, so
-- the mask takes it). When the shape goes, one Suite main would not have (the
-- decoration made it, nothing drew a charge on it, its spell has no charges)
-- is parked, so the plain paths cost what they cost on main; a new shape
-- takes it back.
local function ShapeCharge(icon)
    if icon.chargeCd then return end
    local parked = icon.parkedChargeCd
    if parked then
        icon.chargeCd, icon.parkedChargeCd = parked, nil
        parked:SetFrameLevel(icon:GetFrameLevel() + K.LEVEL.charge)
        Icons.StyleCharge(icon)
    else
        Icons.ChargeCooldown(icon)
    end
    icon.chargeSet, icon.shapeCharge = false, true
end
local function ParkCharge(icon)
    local cooldown = icon.chargeCd
    if not (cooldown and icon.shapeCharge) then return end
    icon.shapeCharge = nil
    if icon.chargeSet ~= false or (icon.entry and icon.entry.charges) then return end
    icon.chargeCd, icon.parkedChargeCd = nil, cooldown
end
-- Returns whether the icon lost its shape (Effects.Reshaped follows then).
local function Decorate(icon, view, decor)
    local skin, shape, tex = decor and decor.skin or nil, decor and decor.shape or nil, icon.tex
    if skin or icon.skinned then
        local w, h = K.IconSize(view)
        if view.kind == KIND.COOLDOWN and view.cooldownDuration then
            if (view.fillAxis or 1) > 2 then h = w else w = h end
        end
        icon.skinned = NS.HostBridge.PaintIconSkin(icon, skin, w, h, tex) or nil
    end
    if shape then
        ShapeCharge(icon)
        C.Effects.PreparePulse(icon)
    end
    local had = icon.shape
    if shape or had then Shape(icon, shape or K.SQUARE) end
    local lost = had ~= nil and icon.shape == nil
    if lost then
        ParkCharge(icon)
        C.Effects.ParkPulse(icon)
    end
    SinkEdges(icon, icon.shape ~= nil)
    if icon.shape or icon.rings then
        local r, g, b = view.borderR or 0, view.borderG or 0, view.borderB or 0
        if view.borderClass then
            local cr, cg, cb = K.ClassRGB()
            if cr then r, g, b = cr, cg, cb end
        end
        icon.rings = icon.rings or {}
        K.PlaceRings(icon.rings, icon, tex, not (icon.masqued or skin or view.borderArt) and icon.shape, math.floor(K.BorderWidth(view)), r, g, b)
    end
    icon.decorated = (icon.skinned or icon.shape) and true or nil
    icon.decorRef, icon.decorGen = decor, view.styleGen
    decorated[icon] = icon.decorated
    return lost
end

-- The style while MSUF decorates a bar or an icon still shows a decoration
-- (Icons.Decorations): the decoration when the look changed (a new style
-- generation or view: settings, scale, a new icon), never when a relayout
-- only gives an icon another row's size (also in combat: the layers, the mask
-- and the rings follow its texture natively), then the plain style, a skinned
-- bar's through its border-0 view (K.Decor: the skin draws the border).
local deferred = setmetatable({}, { __mode = "k" }) -- icons whose decoration waits for the combat end
local function StyleDecorated(icon, view, width, height)
    local decor = view.decor
    local fresh = (decor or icon.decorated) and (icon.styleGen ~= view.styleGen or icon.styleView ~= view)
    -- A decorated icon's look change in combat (a pixel grid change: same
    -- view and decoration, decorated since the bar's last settings change:
    -- decor.gen) asks MSUF nothing then: its decoration follows at the combat
    -- end (Icons.CombatEnded). A new icon, a pooled one another bar takes, or
    -- one its bar takes back after a settings change is a new button: it
    -- takes its bar's current look at once, as does an icon whose bar's
    -- decoration went (decorRef: a settings change that takes it off).
    if fresh and icon.decorated and icon.styleView == view and icon.decorRef == decor
        and (icon.decorGen or -1) >= (decor and decor.gen or 0) and NS.IsCombatLocked() then
        fresh, deferred[icon] = false, true
    end
    local lost = fresh and Decorate(icon, view, decor)
    StylePlain(icon, decor and decor.view or view, width, height, icon.shape)
    icon.styleGen, icon.styleView = view.styleGen, view
    -- The glow follows a new decoration at the icon's new size (a shape, the
    -- pixel grid) or a shape that went: a shaped icon's glow is made and
    -- painted now.
    if fresh and (icon.shape or lost or (icon.glow and icon.glow.ringsOn)) then C.Effects.Reshaped(icon, view) end
end

-- The combat end: the decorations a look change in combat deferred.
function Icons.CombatEnded()
    for icon in pairs(deferred) do
        deferred[icon] = nil
        local view = icon.styleView
        if view then
            local lost = Decorate(icon, view, view.decor)
            if icon.shape or lost or (icon.glow and icon.glow.ringsOn) then C.Effects.Reshaped(icon, view) end
        end
    end
end

-- The settings read: whether any bar has a skin or a shape. Without one,
-- every icon still showing a decoration (a pooled one too) drops it now, so
-- every icon style is the plain one.
local decoratedMode = false
function Icons.Decorations(any)
    if not any then
        for icon in pairs(decorated) do
            local view = icon.styleView or EMPTY
            local lost = Decorate(icon, view, false)
            if lost or (icon.glow and icon.glow.ringsOn) then C.Effects.Reshaped(icon, view) end
        end
    end
    local mode = (any or next(decorated)) and true or false
    if mode ~= decoratedMode then
        decoratedMode = mode
        Icons.StyleIcon = mode and StyleDecorated or StylePlain
    end
end
Icons.StyleIcon = StylePlain
-- A menu trial can be the only shaped or skinned icon in the entire
-- module. Its painter must also remove that decoration on cancel.
Icons.StyleSampleDecoration = StyleDecorated

-- A style pass styles an icon at the size its row takes: later rows of a
-- cooldown bar may have their own (Layout.Footprint by the icon's place),
-- so the layout neither restyles it nor leaves it at the first row's size.
local function Restyle(icon, view)
    local index, layout = icon.layIndex, C.Layout
    if index and layout.MixedRows(view) then
        Icons.StyleIcon(icon, view, layout.Footprint(view, index))
    else
        Icons.StyleIcon(icon, view)
    end
end

------------------------------------------------------------------ threshold formatter
-- The shared formatter for an explicit warning cutoff and color.
function Icons.Formatter(seconds, r, g, b)
    if type(seconds) ~= "number" or seconds <= 0 then return nil end
    return K.CountdownFormatter(seconds, r, g, b)
end

------------------------------------------------------------------ per-entry parts
function Icons.SetTexture(icon, texture)
    if icon.lastTex == texture then return end
    icon.lastTex = texture
    icon.tex:SetTexture(texture)
end

-- Slot presence and texture can be protected independently. Only public
-- textures enter the memo, and a custom icon wins.
function Icons.TotemTexture(entry, have, texture)
    local icon, ov = entry.icon, entry.ov or EMPTY
    if not icon then return end
    if TotemCoverage.Update and ov.totemCoverage then TotemCoverage.Update(icon) end
    if ov.icon or (not issecret(have) and have == false) then texture = ov.icon or entry.texture end
    if issecret(texture) then
        icon.lastTex = nil
        icon.tex:SetTexture(texture)
        return
    end
    if not texture or texture == 0 then texture = entry.texture end
    Icons.SetTexture(icon, texture or K.QUESTION_ICON)
end
function Icons.Texture(entry)
    local icon = entry.icon
    if not icon then return end
    if entry.src == "t" then
        local have, _, _, _, texture = GetTotemInfo(entry.id)
        return Icons.TotemTexture(entry, have, texture)
    end
    local ov = entry.ov or EMPTY
    Icons.SetTexture(icon, ov.icon or entry.categoryTexture or entry.texture or K.QUESTION_ICON)
end

-- Just one timer can flash. The live charge limit can change on an
-- override, and a displayed GCD is not a spell becoming ready.
function Icons.Bling(icon, charged, gcd)
    local main = icon.bling and not charged and not gcd
    if icon.lastBling ~= main then
        icon.lastBling = main
        icon.cd:SetDrawBling(main)
    end
    local recharge = icon.bling and charged == true
    if icon.chargeCd and icon.lastChargeBling ~= recharge then
        icon.lastChargeBling = recharge
        icon.chargeCd:SetDrawBling(recharge)
    end
end

-- Swipe mode, bling, threshold formatter and the texts depend on the
-- entry's spell choices; memoized per (entry, choices, generations).
function Icons.Apply(entry, sample)
    local icon = entry.icon
    local view = sample or icon and C.views[entry.slot]
    if not view then return end
    local ov = entry.ov or EMPTY
    if icon.esEntry == entry and icon.esOv == ov and icon.esStyle == view.styleGen and icon.esBehavior == view.behaviorGen then return end
    icon.esEntry, icon.esOv, icon.esStyle, icon.esBehavior = entry, ov, view.styleGen, view.behaviorGen
    if entry.src == "t" and TotemCoverage.Sync then TotemCoverage.Sync(icon, entry) end
    if icon.durationBar then C.TrackingBars.Entry(icon, entry, view) end
    Texts(icon, view, ov)
    if icon.afterCast and icon.afterCast.seconds ~= ov.activeSeconds then C.DisplayRules.Clear(icon) end
    if view.itemQuality or view.itemCountRest or icon.quality or icon.hideStock then C.DisplayRules.Item(icon, entry, view) end
    Icons.StyleCharge(icon)
    local cooldown = icon.cd
    -- What counts down while it is up runs reversed and Reversed flips it (AuraButtons ApplyEntry): a totem slot, a buff on the canvas.
    local up = entry.src == "t" or entry.canvas and (K.AURA_KINDS[view.kind] or entry.sampleKey and entry.sampleKey:sub(1, 1) == "t")
    local swipe = (view.numbers or view.cooldownDuration) and SWIPE.HIDDEN or ov.swipe or SWIPE.NORMAL
    if up and swipe ~= SWIPE.HIDDEN then swipe = swipe == SWIPE.REVERSED and SWIPE.NORMAL or SWIPE.REVERSED end
    if icon.lastSwipe ~= swipe then
        icon.lastSwipe = swipe
        cooldown:SetReverse(swipe == SWIPE.REVERSED)
        cooldown:SetDrawSwipe(swipe ~= SWIPE.HIDDEN)
    end
    local enabled = view.bling == true and not view.numbers
    icon.bling = enabled and (view.flashStyle or 1) == 1 and (view.readyTrigger or 1) == 1
    icon.customFlash = enabled and not icon.bling
    if (icon.readyFlash or icon.readyBling) and not icon.customFlash then C.Pulse.StopFlash(icon) end
    Icons.Bling(icon, entry.charges)
    local formatter = K.Countdown(ov)
    if icon.lastFmt ~= formatter then
        icon.lastFmt = formatter
        cooldown:SetCountdownFormatter(formatter)
        if icon.chargeCd then icon.chargeCd:SetCountdownFormatter(formatter) end
    end
end

local function ApplyKey(icon, text)
    text = text or ""
    if icon.lastKey == text then return end
    icon.lastKey = text
    local key = icon.keyText
    if not key then
        if text == "" then return end
        key = S.CreateFontString(icon.over, nil, "OVERLAY")
        key:SetWordWrap(false)
        icon.keyText = key
        -- A FontString needs a font before its first SetText.
        local entry = icon.entry
        StyleKey(icon, icon.styleView or entry and C.views[entry.slot] or EMPTY)
    end
    key:SetText(text)
    local entry = icon.entry
    KeyBadge(icon, icon.styleView or entry and C.views[entry.slot] or EMPTY)
end

function Icons.SetKeybind(entry, text)
    entry.keyText = text
    local icon = entry.icon
    if icon then ApplyKey(icon, text) end
end

-- Mouse motion and ping handling leave clicks passing through.
local function SetMouse(icon, on, visible)
    if icon.cdmExit and icon.layShown == false then on, visible = false, false end
    if not on and visible and icon.entry.src == "t" and TotemCoverage.WantsHover then on = TotemCoverage.WantsHover(icon) end
    if icon.mouse == on then return end
    if icon.mouse and not on then C.IconFrames.Leave(icon) end
    icon.mouse = on
    icon:EnableMouseMotion(on)
end
local function SetPing(icon, on)
    on = on == true and not (icon.cdmExit and icon.layShown == false) and PingTarget(icon.entry) ~= nil
    if icon.ping == on then return end
    icon.ping = on
    icon:SetAttribute("ping-receiver", on)
end
-- A bar hidden by its visibility rule is only transparent: its icons must
-- not keep catching the cursor over the frames and the world below.
local function MouseWanted(view, bar)
    return not view.followCursor and view.tooltips == true and not (bar and bar.hidden)
end

------------------------------------------------------------------ pools
local function Pool(slotKey)
    local pool = pools[slotKey]
    if not pool then
        pool = { byKey = {}, free = {} }
        pools[slotKey] = pool
    end
    return pool
end

local function Acquire(pool, bar)
    local free = pool.free
    local icon = free[#free]
    if icon then free[#free] = nil else icon = C.Frames.GridRegion(CreateIcon(C.Visibility.Visual(bar), true)) end
    icon:Show()
    return icon
end

-- Returns an icon to its bar's pool. Points stay with the layout layer.
local function Recycle(pool, icon)
    if icon.readyFlash or icon.readyBling then C.Pulse.StopFlash(icon) end
    if icon.afterCast or icon.quality or icon.hideStock or icon.waking then C.DisplayRules.Recycle(icon) end
    if icon.totemPulseClock then C.TotemPulse.Release(icon) end
    if icon.entry and icon.entry.src == "t" and TotemCoverage.Retire then TotemCoverage.Retire(icon) end
    local entry = icon.entry
    if icon.masqued then C.Masque.Remove(pool, icon) end
    -- Its aura overlay goes off with it at once (combat too), so a rebound
    -- icon never shows the old aura; the layout memo goes as well, so an
    -- icon rebound within the same flush is placed and reported again.
    C.Auras.OverlayShown(entry, false, icon)
    C.Layout.Forget(icon)
    if icon.cdmAppearance then icon.cdmAppearance:Stop() end
    if icon.cdmExit then icon.cdmExit:Stop() end
    local fx = C.Effects
    fx.ResetIcon(icon)
    if entry and entry.icon == icon then
        entry.icon = nil
        fx.Detach(entry)
    end
    icon.entry, icon.sim = nil, nil
    -- The quality mark, the totem coverage and the charge rule go with the entry: the same one coming back sets them anew.
    icon.esEntry, icon.curveEntry = nil, nil
    if icon.timerBar then C.TrackingBars.Recycle(icon) end
    -- Time memos (item cooldown, real-swipe flag, totem state) belong to the old entry.
    icon.itemStart, icon.itemLock, icon.cdReal, icon.totemKnown = nil, nil, nil, nil
    if icon.cdSet ~= false then
        icon.cdSet = false
        icon.cd:Clear()
    end
    if icon.chargeCd and icon.chargeSet ~= false then
        icon.chargeSet = false
        icon.chargeCd:Clear()
    end
    if icon.countOff ~= true then
        icon.countOff = true
        icon.count:SetText("")
    end
    ApplyKey(icon, nil)
    SetMouse(icon, false)
    SetPing(icon, false)
    icon:Hide()
    pool.free[#pool.free + 1] = icon
end

local function Bind(icon, entry)
    icon.entry = entry
    entry.icon = icon
    ApplyKey(icon, entry.keyText)
end

-- Ensures one icon per entry of a cooldown plan, releases icons of entries
-- that left, restyles on generation change. Newly bound icons get their
-- live state at once so a sync never shows a stale icon.
function Icons.Sync(slotKey)
    local plan, view = C.plans[slotKey], C.views[slotKey]
    if not plan or plan.kind ~= KIND.COOLDOWN or not view then
        Icons.Release(slotKey)
        return
    end
    local bar = C.bars[slotKey]
    if not (bar and bar.frame) then bar = C.Layout.EnsureBar(slotKey) end
    if not (bar and bar.frame) then return end
    local pool = Pool(slotKey)
    local masqued = (view.masque or pool.group) and C.Masque.Update(slotKey, pool, view)
    syncGen = syncGen + 1
    local byKey, entries = pool.byKey, plan.entries
    local time, fx = C.Time, C.Effects
    local mouse = MouseWanted(view, bar)
    local ping = not bar.hidden
    local recount = false
    for i = 1, #entries do
        local entry = entries[i]
        local icon = byKey[entry.key]
        if not icon then
            icon = Acquire(pool, bar)
            byKey[entry.key] = icon
            if masqued then C.Masque.Join(pool, icon) end
        end
        icon.mark = syncGen
        local fresh = icon.entry ~= entry or entry.icon ~= icon
        if fresh then Bind(icon, entry) end
        if entry.charges and not icon.chargeCd then Icons.ChargeCooldown(icon) end
        if icon.styleGen ~= view.styleGen or icon.styleView ~= view then Restyle(icon, view) end
        Icons.Texture(entry)
        Icons.Apply(entry)
        SetMouse(icon, mouse, ping)
        SetPing(icon, ping)
        if fresh then
            -- Bag counts were not followed while nothing showed one: read
            -- them again, once per pass.
            if not recount and (entry.src == "i" or (entry.spellCategory or 0) ~= 0) then
                recount = true
                time.BagsChanged()
            end
            local _, painted = time.Refresh(entry, "full")
            if not painted then fx.Update(entry) end
        end
    end
    for key, icon in pairs(byKey) do
        if icon.mark ~= syncGen then
            byKey[key] = nil
            Recycle(pool, icon)
        end
    end
    -- Routing is built before icons. Seed an enabled kick layer only after
    -- this owner has attached and styled every acquired icon.
    if pool.masqueDirty then Icons.MasqueFinish(slotKey) end
    if view.kickMark then C.KickMark.Rebuild() end
    C.Visibility.SyncVisual(slotKey)
end

-- Restyles a bar's icons after a style or tooltip change (memoized).
function Icons.Style(slotKey)
    local pool, view = pools[slotKey], C.views[slotKey]
    if not pool or not view then return end
    local mouse = MouseWanted(view, C.bars[slotKey])
    local bar = C.bars[slotKey]
    local ping = not (bar and bar.hidden)
    for _, icon in pairs(pool.byKey) do
        if icon.styleGen ~= view.styleGen or icon.styleView ~= view then Restyle(icon, view) end
        if icon.entry then Icons.Apply(icon.entry) end
        SetMouse(icon, mouse, ping)
        SetPing(icon, ping)
    end
    if pool.masqueDirty then Icons.MasqueFinish(slotKey) end
    C.Visibility.SyncVisual(slotKey)
end

-- Transparent bars give up hover and ping targets.
function Icons.SetBarMouse(slotKey, on)
    local pool, view = pools[slotKey], C.views[slotKey]
    if not pool then return end
    local visible = on == true and view ~= nil
    for _, icon in pairs(pool.byKey) do
        local totem = icon.entry and icon.entry.src == "t"
        local coverageHover = totem and TotemCoverage.WantsHover and TotemCoverage.WantsHover(icon)
        if coverageHover then TotemCoverage.Update(icon) end
        SetMouse(icon, visible and not view.followCursor and view.tooltips == true, visible)
        SetPing(icon, visible)
        if icon.effectGate then C.Effects.GlowGate(icon) end
        local kick = icon.kickGlow and icon.kickGlow.proxy
        if kick and kick.effectGate then C.Effects.GlowGate(kick) end
    end
end

function Icons.Release(slotKey)
    local pool = pools[slotKey]
    if not pool then return end
    for key, icon in pairs(pool.byKey) do
        pool.byKey[key] = nil
        Recycle(pool, icon)
    end
end

function Icons.ReleaseAll()
    for slotKey in pairs(pools) do Icons.Release(slotKey) end
    -- Bag events stop with the module: counts are read again next time.
    C.Time.BagsChanged()
end

-- Diagnostics: live icons of a bar.
function C.Diagnostics.IconCount(slotKey)
    local pool, count = pools[slotKey], 0
    if pool then
        for _ in pairs(pool.byKey) do
            count = count + 1
        end
    end
    return count
end

------------------------------------------------------------------ options preview
-- Standalone icons live outside the pools; the preview styles and fills them.
function Icons.MasqueFinish(slot)
    local pool = pools[slot]
    if pool and pool.masqueDirty then
        pool.masqueDirty = nil
        if pool.group then pool.group:ReSkin() end
    end
end

function Icons.NewIconFade(icon, fromAlpha, toAlpha)
    local group = icon:CreateAnimationGroup()
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(fromAlpha)
    alpha:SetToAlpha(toAlpha)
    alpha:SetDuration(.18)
    return group
end

function Icons.ShowLayoutIcon(icon, view, bar, animate)
    if icon.cdmExit then
        icon.cdmExit:Stop()
        local ping = not bar.hidden
        SetMouse(icon, MouseWanted(view, bar), ping)
        SetPing(icon, ping)
    end
    if animate and not (icon.alphaCurve or icon.chargeAlphaCurve or (icon.lowAlpha or 1) < 1) then
        local group = icon.cdmAppearance
        if not group then
            group = Icons.NewIconFade(icon, 0, 1)
            icon.cdmAppearance = group
        end
        group:Stop()
        group:Play()
    end
end

local function FinishLayoutExit(exit)
    local icon = exit.icon
    if icon.layShown == false then icon:Hide() end
end

function Icons.FadeLayoutIcon(icon)
    icon.layShown = false
    if icon.cdmAppearance then icon.cdmAppearance:Stop() end
    if icon.alphaCurve or icon.chargeAlphaCurve or (icon.lowAlpha or 1) < 1 then return icon:Hide() end
    -- Only an icon that stays painted while it fades gives up its hit area; its return (cdmExit) brings it back.
    SetMouse(icon, false, false)
    SetPing(icon, false)
    local exit = icon.cdmExit
    if not exit then
        exit = Icons.NewIconFade(icon, 1, 0)
        icon.cdmExit, exit.icon = exit, icon
        exit:SetScript("OnFinished", FinishLayoutExit)
        exit:SetScript("OnStop", FinishLayoutExit)
    end
    exit:Play()
end

-- Menu samples (Preview.lua) sit in the menu, not on MSUF's layer scale (TextLevel).
function Icons.CreateStandalone(parent)
    local icon = CreateIcon(parent)
    icon.sample = true
    return icon
end
