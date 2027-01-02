local _, NS = ...
local Style = NS.NameplateStyle

-- Optional decoration. Geometry follows native anchors; health never enters Lua.
local Decor = {}
Style.Decor = Decor

-- Blizzard's dim texture covers the entire health bar. It must not fill a transparent area on either side of the moving edge.
function Decor.DimAlpha(config, scope)
    local mode = config.selectionDim
    if mode == 3 then return 0 end
    local strength = mode == 2 and (config.selectionDimPercent or 50) / 100 or 1
    local health, background = config[scope .. "FadeHealth"] or 100, config[scope .. "FadeHealthBackground"] or 100
    return strength * (math.min(health, background) / 100)
end

function Decor.LockTarget(host)
    if not host.lockFlash then
        local group = host:CreateAnimationGroup()
        local alpha = group:CreateAnimation("Alpha")
        alpha:SetFromAlpha(.2)
        alpha:SetToAlpha(1)
        alpha:SetDuration(.14)
        local snap = group:CreateAnimation("Scale")
        snap:SetScaleFrom(1.09, 1)
        snap:SetScaleTo(1, 1)
        snap:SetDuration(.14)
        snap:SetSmoothing("OUT")
        host.lockFlash = group
    end
    host.lockFlash:Play()
end

local DECOR_MEDIA = "Interface\\AddOns\\MSUF_Suite\\Media\\Nameplates\\"
-- Styles 1-15 are saved target choices. Additional masks are shared with focus and hover.
local ANGLE = { RIGHT = 0, LEFT = math.pi, UP = math.pi / 2, DOWN = -math.pi / 2 }
local shapes = {
    DECOR_MEDIA .. "Focus.tga", DECOR_MEDIA .. "Chevron.tga", DECOR_MEDIA .. "ChevronDouble.tga", DECOR_MEDIA .. "ChevronTriple.tga",
    DECOR_MEDIA .. "MarkerSlim.tga", DECOR_MEDIA .. "MarkerBold.tga", DECOR_MEDIA .. "MarkerPrecision.tga",
    DECOR_MEDIA .. "MarkerHollow.tga", DECOR_MEDIA .. "MarkerBrackets.tga", DECOR_MEDIA .. "MarkerCorners.tga",
    DECOR_MEDIA .. "MarkerNotch.tga", DECOR_MEDIA .. "MarkerContrast.tga", DECOR_MEDIA .. "MarkerSplit.tga",
    DECOR_MEDIA .. "MarkerCrown.tga", DECOR_MEDIA .. "MarkerCross.tga",
}
local targetShapes = { [1] = 3, [10] = 2, [11] = 4, [14] = 2 }
for i = 16, #Style.TargetLabels do targetShapes[i] = i - 11 end

function Decor.MarkerChoices(rules)
    local targets, hover = { [12] = shapes[1], [13] = shapes[15] }, {}
    for value, index in pairs(targetShapes) do targets[value] = shapes[index] end
    for i, path in ipairs(shapes) do hover[i + 1] = path end
    rules.enemyTargetStyle.choiceIcons = targets
    rules.enemyFocusMarkerStyle.choiceIcons = shapes
    rules.mouseoverMarkerStyle.choiceIcons = hover
    rules.enemyCastImportantMarker.choiceIcons = hover
    rules.enemyCastOnYouMarker.choiceIcons = hover
end

function Decor.FocusArt(view)
    return shapes[view.enemyFocusMarkerStyle or 1], ANGLE[Style.TargetDirections[view.enemyFocusMarkerDirection or 1]]
end

local function Artwork(texture, atlas, path, angle)
    if atlas then
        texture:SetAtlas(atlas[1])
    else
        texture:SetTexture(path)
        texture:SetTexCoord(0, 1, 0, 1)
    end
    texture:SetRotation(angle)
end

local MARKER_POINTS = {
    -- The cast timer starts four pixels outside the right edge. Keep its markers inside.
    CAST_RIGHT = { "RIGHT", "RIGHT", -1, 0, math.pi },
    { "RIGHT", "LEFT", -1, 0, 0 }, { "LEFT", "RIGHT", 1, 0, math.pi },
    { "BOTTOM", "TOP", 0, 1, -math.pi / 2 }, { "TOP", "BOTTOM", 0, -1, math.pi / 2 },
}

function Decor.PlaceMarker(icon, owner, position, size, offset, diamond)
    local side = MARKER_POINTS[position]
    local distance = (offset or 0) + 3
    icon:ClearAllPoints()
    icon:SetPoint(side[1], owner, side[2], side[3] * distance, side[4] * distance)
    icon:SetSize(size, size)
    icon:SetRotation(diamond and 0 or side[5])
end

function Decor.HoverMarker(icon, health, view)
    if not view then
        if icon then icon:Hide() end
        return icon
    end
    if not icon then icon = health:CreateTexture(nil, "OVERLAY", nil, 7) end
    if icon._markerView ~= view then
        local shape = (view.mouseoverMarkerStyle or 1) - 1
        if shape == 0 then shape = 1 end
        Decor.PlaceMarker(icon, health, view.mouseoverMarkerPosition or 1, view.mouseoverMarkerSize or 14, nil, shape == 1)
        icon:SetTexture(shapes[shape])
        icon:SetVertexColor(NS.RGB(view.mouseoverMarkerColor or "ffffff"))
        icon._markerView = view
    end
    icon:Show()
    return icon
end

local OFFSETS = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }
local function Outline(frame, config, atlas, path, angle, alpha)
    local edges = frame._suiteOutline
    if not config.outline or not (atlas or path) then
        if edges then for i = 1, 4 do edges[i]:Hide() end end
        return
    end
    if not edges then
        edges = {}
        frame._suiteOutline = edges
        for i, offset in ipairs(OFFSETS) do
            local edge = frame:CreateTexture(nil, "ARTWORK")
            edge:SetPoint("TOPLEFT", frame, "TOPLEFT", offset[1], offset[2])
            edge:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", offset[1], offset[2])
            edges[i] = edge
        end
    end
    local r, g, b = NS.RGB(config.outline)
    for i = 1, 4 do
        local edge = edges[i]
        Artwork(edge, atlas, path, angle)
        edge:SetVertexColor(r, g, b, alpha)
        edge:Show()
    end
end

function Decor.TargetArt(frame, direction, cfg)
    if not frame then return end
    local size, height, choice = cfg.bossTargetSize, cfg.arrowHeight, cfg.shape
    local path = shapes[targetShapes[choice]]
    local alpha = cfg.opacity
    if not path and not cfg.atlas and cfg.custom then
        path = shapes[choice == 12 and 1 or 15]
    end
    if height ~= size or frame._suiteHeight and frame._suiteHeight ~= height then frame:SetSize(size, height) end
    frame._suiteHeight = height
    local angle = ANGLE[direction] or 0
    if cfg.atlas and not cfg.atlas[2] then angle = angle + math.pi end
    if frame._suiteOutline or cfg.outline then Outline(frame, cfg, cfg.atlas, path, angle, alpha) end
    local icon = frame._suiteAtlas
    if not (cfg.atlas or path) then
        if icon then icon:Hide() end
        return
    end
    if not icon then
        icon = frame:CreateTexture(nil, "OVERLAY")
        icon:SetAllPoints(frame)
        frame._suiteAtlas = icon
    end
    Artwork(icon, cfg.atlas, path, angle)
    icon:SetVertexColor(cfg.bossTargetR, cfg.bossTargetG, cfg.bossTargetB)
    if alpha ~= 1 or frame._suiteOpacity then icon:SetAlpha(alpha) end
    frame._suiteOpacity = alpha ~= 1 and alpha or nil
    icon:Show()
    for _, line in ipairs(frame.lines) do line:Hide() end
end

-- Opacity of the static effects: each has a firm inner and a faint outer ring.
local SHADOW_ALPHA, SHADOW_SOFT_ALPHA, GLOW_ALPHA, GLOW_SOFT_ALPHA = 0.35, 0.12, 0.25, 0.1
local THRESHOLD_WIDTH = 1

local function Joined(c, prefix)
    if NS.Client.isForever and c.barGeometry ~= 2 or c[prefix .. "CastWidthMode"] == 3 then return false end
    for _, suffix in ipairs({ "HealthWidthDelta", "HealthOffsetX", "HealthOffsetY",
        "CastWidthDelta", "CastOffsetX", "CastOffsetY", "CastIconOffsetX", "CastIconOffsetY" }) do
        if (c[prefix .. suffix] or 0) ~= 0 then return false end
    end
    return true
end

function Decor.Plan(c, prefix)
    local enabled = c.look ~= 2 and c[prefix] ~= false
    local framed = enabled and not Style.OutlineOff(c, prefix)
    local borderSize = Style.OutlineSize(c[prefix .. "OutlineMode"], c[prefix .. "BorderEnabled"],
        c[prefix .. "BorderSize"], not framed)
    local p = {
        joined = Joined(c, prefix),
        border = borderSize > 0 and c[prefix .. "BorderStyle"] == 2,
        borderSize = borderSize, borderColor = c[prefix .. "BorderColor"] or "000000",
        shadow = framed and c[prefix .. "ShadowEnabled"] == true,
        glow = enabled and c[prefix .. "GlowEnabled"] and not c.hideHealthBarBorders and ((c[prefix .. "GlowMode"] or 1) + 1) or 1,
        glowColor = c[prefix .. "GlowColor"] or "ffffff", effectSize = c[prefix .. "EffectSize"] or 4,
        outer = framed and c[prefix .. "OuterFrame"] == true,
        outerSize = c[prefix .. "OuterFrameSize"] or 1, outerColor = c[prefix .. "OuterFrameColor"] or "000000",
        threshold = enabled and prefix == "enemy" and c.enemyThresholdEnabled == true,
        percent = (c.enemyThresholdPercent or 20) / 100, thresholdColor = c.enemyThresholdColor or "ffffff",
        thresholdWidth = c.enemyThresholdWidth or THRESHOLD_WIDTH,
        focus = enabled and prefix == "enemy" and c.enemyFocusMarker == true,
        focusShape = c.enemyFocusMarkerStyle or 1,
        focusDirection = c.enemyFocusMarkerDirection or 1,
        focusSize = c.enemyFocusMarkerSize or 12, focusColor = c.enemyFocusMarkerColor or "ff66ff",
        focusX = c.enemyFocusMarkerX or -56, focusY = c.enemyFocusMarkerY or 0,
    }
    if p.glow ~= 1 then
        p.glowStyle = c[prefix .. "GlowStyle"] or 1
        if p.glowStyle >= 6 then
            p.lines, p.thick, p.speed = c[prefix .. "GlowLines"], c[prefix .. "GlowThickness"], c[prefix .. "GlowSpeed"]
        end
    end
    p.active = p.border or p.shadow or p.glow ~= 1 or p.outer or p.threshold or p.focus
    return p
end

function Decor.TargetScale(c, fallback)
    return c.targetScaleEnabled and (c.targetScalePercent or 120) / 100 or fallback or 1
end

local function Shown(region, on)
    if region._npDecorShown == on or NS.Safety.IsForbidden(region) then return end
    region._npDecorShown = on
    region:SetShown(on)
end

local function Ring(state, key, owner)
    local ring = state[key]
    if ring then return ring end
    local host = CreateFrame("Frame", nil, state.health)
    ring = { host = host, border = Style.CreateBorder(host) }
    state[key] = ring
    return ring
end

local function AnchorRing(ring, first, last, inset)
    local host = ring.host
    if ring.first == first and ring.last == last and ring.inset == inset then return end
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", first, "TOPLEFT", -inset, inset)
    host:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", inset, -inset)
    ring.first, ring.last, ring.inset = first, last, inset
end

local function PaintRing(state, key, first, last, inset, size, color, alpha, on)
    local ring = state[key]
    if not on and not ring then return end
    ring = ring or Ring(state, key)
    if on or ring.first == nil then
        AnchorRing(ring, first, last, inset)
        if ring.size ~= size or ring.color ~= color then
            Style.PaintBorder(ring.border, ring.host, size, color)
            ring.size, ring.color = size, color
        end
        if ring.alpha ~= alpha then
            ring.host:SetAlpha(alpha)
            ring.alpha = alpha
        end
    end
    Shown(ring.host, on)
end

-- A separate whole-bar layer above the health colors. The pattern still follows the moving fill.
function Decor.CreateMouseTexture(owner)
    local texture = owner:CreateTexture(nil, "OVERLAY", nil, -2)
    texture:SetAllPoints(owner)
    texture:Hide()
    return texture
end

-- The picker's module default is a native bar texture, also available before SharedMedia loads.
function Decor.MouseTexturePath(view, resolve)
    if not view.mouseoverTextureEnabled then return end
    local key = view.mouseoverTexture
    return key and key ~= "" and resolve(key) or "Interface\\TargetingFrame\\UI-StatusBar"
end

function Decor.PaintMouseTexture(texture, path, color, alpha)
    if texture._npPath ~= path then texture:SetTexture(path) texture._npPath = path end
    if texture._npColor ~= color then
        local r, g, b = NS.RGB(color)
        texture:SetVertexColor(r, g, b, 1)
        texture._npColor = color
    end
    if texture._npAlpha ~= alpha then texture:SetAlpha(alpha) texture._npAlpha = alpha end
    texture:Show()
end

-- Each enclosure owns its child. No call into the load-on-demand cooldown manager,
-- no reparenting, and only the selected style creates textures or animation groups.
local Engine = NS.GlowEngine
local function StopEffect(fx)
    if fx.anim then
        fx.anim:Stop()
        fx.anim = nil
    end
end

local function ResizeEffect(host, w, h)
    local fx = host.effect
    if not fx.visible or NS.Safety.IsForbidden(host) then return end
    local spec = fx.spec
    if not (spec.lines or spec.atlas) then return end
    if not NS.Finite(w) or not NS.Finite(h) or w <= 0 or h <= 0 then
        StopEffect(fx)
        if fx.lines then fx.lines.frame:Hide() end
        if fx.flip then fx.flip:Hide() end
        return
    end
    if fx.anim and fx.width == w and fx.height == h then return end
    StopEffect(fx)
    fx.width, fx.height = w, h
    local r, g, b = NS.RGB(fx.color)
    if spec.lines then
        local level, scale, pixel = host:GetFrameLevel(), host:GetEffectiveScale(), PixelUtil.GetPixelToUIUnitFactor()
        if not NS.Finite(level) or not NS.Finite(scale) or scale <= 0 or not NS.Finite(pixel) or pixel <= 0 then
            if fx.lines then fx.lines.frame:Hide() end
            return
        end
        local lines = fx.lines
        if not lines then
            lines = Engine.NewLines(host, level)
            fx.lines = lines
        else
            Engine.Level(lines, level)
        end
        Engine.PaintLines(lines, spec, fx, r, g, b, w, h, pixel / scale)
        lines.frame:Show()
        fx.anim = lines
    else
        if not fx.flip then
            fx.flip = host:CreateTexture(nil, "OVERLAY")
            fx.flip:SetPoint("CENTER", host, "CENTER")
            fx.flipAnim = Engine.FlipBook(fx.flip, spec)
        end
        Engine.PaintFlip(fx.flip, fx.flipAnim, spec, r, g, b, w, h)
        fx.flip:Show()
        fx.anim = fx.flipAnim
    end
    fx.anim:Play()
end

local function ShowEffect(host)
    local fx = host.effect
    fx.visible = true
    local spec = fx.spec
    if spec.lines or spec.atlas then
        ResizeEffect(host, host:GetWidth(), host:GetHeight())
    elseif spec.pulse then
        if not fx.pulse then fx.pulse = Engine.Pulse(host, spec.pulse) end
        fx.pulse.fade:SetFromAlpha(fx.alpha)
        fx.pulse.fade:SetToAlpha(.25 * fx.alpha)
        fx.anim = fx.pulse
        fx.anim:Play()
    end
end

local function HideEffect(host)
    local fx = host.effect
    fx.visible = false
    StopEffect(fx)
end

local function Effect(state)
    local host = CreateFrame("Frame", nil, state.health)
    host:Hide()
    local fx = { host = host }
    state.effect, host.effect = fx, fx
    host:SetScript("OnHide", HideEffect)
    host:SetScript("OnShow", ShowEffect)
    host:SetScript("OnSizeChanged", ResizeEffect)
    return fx
end

-- Style 1 preserves the original two rings. The remaining choices share the CDM numbering after this offset.
local function PaintGlow(state, last, style, color, size, alpha, count, thick, speed)
    local fx = state.effect
    if not style and not fx and not state.glow then return false end
    if not style or style == 1 then
        if fx then Shown(fx.host, false) end
        local on = style == 1
        PaintRing(state, "glow", state.health, last, 1, size, color, alpha, on)
        PaintRing(state, "glowSoft", state.health, last, size + 1, 2, color, alpha * (GLOW_SOFT_ALPHA / GLOW_ALPHA), on)
        return on
    end
    if state.glow then
        Shown(state.glow.host, false)
        Shown(state.glowSoft.host, false)
    end
    fx = fx or Effect(state)
    local spec = Engine.Styles[style - 1]
    local host = fx.host
    if fx.spec ~= spec or fx.color ~= color or fx.size ~= size or fx.alpha ~= alpha or fx.last ~= last
        or fx.glowLines ~= count or fx.glowThickness ~= thick or fx.glowSpeed ~= speed then
        local visible = fx.visible
        HideEffect(host)
        if fx.flip and not spec.atlas then fx.flip:Hide() end
        if fx.lines and not spec.lines then fx.lines.frame:Hide() end
        if fx.border and (spec.atlas or spec.lines) then Style.PaintBorder(fx.border, host, 0) end
        fx.spec, fx.color, fx.size, fx.alpha = spec, color, size, alpha
        fx.glowLines, fx.glowThickness, fx.glowSpeed = count, thick, speed
        AnchorRing(fx, state.health, last, spec.lines and size or spec.atlas and size - 1 or 1)
        host:SetAlpha(alpha)
        if not spec.atlas and not spec.lines then
            if not fx.border then fx.border = Style.CreateBorder(host) end
            Style.PaintBorder(fx.border, host, size, color)
        end
        if visible then ShowEffect(host) end
    end
    Shown(host, true)
    return false
end

-- The pointer owns a separate glow. Leaving never clears a target or focus effect.
function Decor.MouseGlow(state, health, view)
    if not view or view.mouseoverGlowAlpha == 0 then
        if state and state.effect then Shown(state.effect.host, false) end
        if state and state.glow then
            Shown(state.glow.host, false)
            Shown(state.glowSoft.host, false)
        end
        return state
    end
    state = state or { health = health }
    PaintGlow(state, health, view.mouseoverGlowStyle or 1, view.mouseoverGlowColor or "ffffff", view.mouseoverGlowSize or 4,
        (view.mouseoverGlowAlpha or 25) / 100, view.mouseoverGlowLines, view.mouseoverGlowThickness, view.mouseoverGlowSpeed)
    return state
end

local RINGS = { "shadow", "shadowSoft", "glow", "glowSoft", "double", "outer" }
local function Effects(state, p, last, target, focus, visible)
    if not visible then
        if state.fxVisible == false then return end
        state.fxVisible = false
        if state.effect then Shown(state.effect.host, false) end
        for i = 1, #RINGS do
            local ring = state[RINGS[i]]
            if ring then Shown(ring.host, false) end
        end
        return
    end
    local glow = p.glow == 2 or p.glow == 3 and target or p.glow == 4 and focus
    -- Same plan, edge and glow: only a cast show or hide can have moved the visibility.
    if state.fxPlan == p and state.fxLast == last and state.fxGlow == glow then
        if state.fxVisible == true then return end
        state.fxVisible = true
        if state.effect and glow and p.glowStyle ~= 1 then Shown(state.effect.host, true) end
        local on = state.fxOn
        for i = 1, #RINGS do
            local ring = on[i] and state[RINGS[i]]
            if ring then Shown(ring.host, true) end
        end
        return
    end
    local size = p.effectSize
    PaintRing(state, "shadow", state.health, last, size, 2, "000000", SHADOW_ALPHA, p.shadow)
    PaintRing(state, "shadowSoft", state.health, last, size + 2, 2, "000000", SHADOW_SOFT_ALPHA, p.shadow)
    local soft = PaintGlow(state, last, glow and p.glowStyle, p.glowColor, size,
        p.glowStyle == 1 and GLOW_ALPHA or 1, p.lines, p.thick, p.speed)
    PaintRing(state, "double", state.health, state.health, p.borderSize + 2, 1,
        p.borderColor, 1, p.border and p.borderSize > 0)
    PaintRing(state, "outer", state.health, last, 1, p.outerSize, p.outerColor, 1, p.outer)
    local on = state.fxOn or {}
    on[1], on[2], on[3], on[4], on[5], on[6] = p.shadow, p.shadow, soft, soft, p.border and p.borderSize > 0, p.outer
    state.fxOn, state.fxPlan, state.fxLast, state.fxGlow, state.fxVisible = on, p, last, glow, true
end

local function Threshold(state, p)
    local line = state.threshold
    if not p.threshold then
        if state.thresholdHost then Shown(state.thresholdHost, false) end
        if line then Shown(line, false) end
        return
    end
    if not line then
        local host = CreateFrame("Frame", nil, state.health)
        host:SetPoint("TOPLEFT", state.health, "TOPLEFT", 0, 0)
        host:SetPoint("BOTTOMRIGHT", state.health, "BOTTOMRIGHT", 0, 0)
        local marker = CreateFrame("StatusBar", nil, host)
        marker:SetAllPoints(host)
        marker:SetMinMaxValues(0, 1)
        marker:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        marker:SetAlpha(0)
        line = host:CreateTexture(nil, "OVERLAY")
        line:SetPoint("TOP", marker:GetStatusBarTexture(), "TOPRIGHT", 0, 0)
        line:SetPoint("BOTTOM", marker:GetStatusBarTexture(), "BOTTOMRIGHT", 0, 0)
        state.threshold, state.thresholdBar, state.thresholdHost = line, marker, host
    end
    Shown(state.thresholdHost, true)
    if state.thresholdWidth ~= p.thresholdWidth then
        line:SetWidth(p.thresholdWidth)
        state.thresholdWidth = p.thresholdWidth
    end
    if state.percent ~= p.percent then
        state.thresholdBar:SetValue(p.percent)
        state.percent = p.percent
    end
    if state.thresholdColor ~= p.thresholdColor then
        line:SetColorTexture(NS.RGB(p.thresholdColor))
        state.thresholdColor = p.thresholdColor
    end
    Shown(line, true)
end

local function FocusMarker(state, p, focus)
    local marker = state.focusMarker
    if not p.focus then
        if marker then Shown(marker, false) end
        return
    end
    if not marker then
        marker = state.health:CreateTexture(nil, "OVERLAY", nil, 7)
        state.focusMarker = marker
    end
    if state.focusShape ~= p.focusShape then
        marker:SetTexture(shapes[p.focusShape])
        state.focusShape = p.focusShape
    end
    if state.focusDirection ~= p.focusDirection then
        if state.focusDirection or p.focusDirection ~= 1 then marker:SetRotation(ANGLE[Style.TargetDirections[p.focusDirection]]) end
        state.focusDirection = p.focusDirection
    end
    if state.focusX ~= p.focusX or state.focusY ~= p.focusY then
        marker:ClearAllPoints()
        marker:SetPoint("CENTER", state.health, "LEFT", p.focusX, p.focusY)
        state.focusX, state.focusY = p.focusX, p.focusY
    end
    if state.focusSize ~= p.focusSize then
        marker:SetSize(p.focusSize, p.focusSize)
        state.focusSize = p.focusSize
    end
    if state.focusColor ~= p.focusColor then
        marker:SetVertexColor(NS.RGB(p.focusColor))
        state.focusColor = p.focusColor
    end
    Shown(marker, focus)
end

local function PaintEnclosures(state, p, target, focus, castShown)
    if not state.single then
        state.single = { parent = state.parent, health = state.health }
        state.combined = { parent = state.parent, health = state.health }
    end
    local joined = p.outer and p.joined and not state.separate and not Style.ClassicNativePlate()
    local combined = joined and castShown and state.cast ~= nil
    Effects(state.single, p, state.health, target, focus, not combined)
    if joined and state.cast then
        Effects(state.combined, p, state.cast, target, focus, combined)
    else
        Decor.Hide(state.combined)
    end
    if p.outer and not joined and state.cast then
        if not state.castOnly then state.castOnly = { parent = state.parent, health = state.cast } end
        Effects(state.castOnly, p, state.cast, target, focus, castShown)
    else
        Decor.Hide(state.castOnly)
    end
end

function Decor.PaintCast(state, p, target, focus, castShown)
    PaintEnclosures(state, p, target, focus, castShown)
end

function Decor.Paint(state, p, target, focus, castShown)
    PaintEnclosures(state, p, target, focus, castShown)
    Threshold(state, p)
    FocusMarker(state, p, focus)
end

function Decor.Hide(state)
    if not state then return end
    state.fxPlan, state.fxVisible = nil, false
    if state.effect then Shown(state.effect.host, false) end
    if state.single then Decor.Hide(state.single) end
    if state.combined then Decor.Hide(state.combined) end
    if state.castOnly then Decor.Hide(state.castOnly) end
    for i = 1, #RINGS do
        local ring = state[RINGS[i]]
        if ring then Shown(ring.host, false) end
    end
    if state.thresholdHost then Shown(state.thresholdHost, false) end
    if state.threshold then Shown(state.threshold, false) end
    if state.focusMarker then Shown(state.focusMarker, false) end
end
