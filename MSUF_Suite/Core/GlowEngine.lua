local _, NS = ...
-- Shared presentation for cooldown icons, aura buttons and nameplate frames.
-- No addon loads, watchers or native objects until a consumer asks for them.
local Engine = {}
NS.GlowEngine = Engine
function Engine.LineSettings(view)
    return view.glowLines or 8, view.glowThickness or 2, view.glowSpeed or 100
end

-- 1 Blizzard alert and 2 marching ants are 6x5 flipbooks (30 frames, 1 s loop) scaled around the icon: the ants'
-- line measures 65 of a frame's 101 px and runs on the icon's edge; 3 pulses a border, 4 is a static border.
-- 5 Pixel and 6 Autocast: lines or sparks travelling around the border
-- (lap: seconds per round at 100 percent speed), a still
-- border (edge) where they cannot run: a shaped icon, a glow built without
-- them.
Engine.Styles = {
    { atlas = "UI-HUD-ActionBar-Proc-Loop-Flipbook", rows = 6, cols = 5, frames = 30, duration = 1, scale = 1.4 },
    { atlas = "rotationhelper_ants_flipbook", rows = 6, cols = 5, frames = 30, duration = 1, scale = 101 / 65 },
    { edge = 2, pulse = .6 },
    { edge = 2 },
    { edge = 2, lines = "pixel", lap = 4 },
    { edge = 2, lines = "spark", lap = 6 },
}

function Engine.FlipBook(texture, style)
    local group = texture:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local flip = group:CreateAnimation("FlipBook")
    group.flip = flip
    Engine.SetFlipBook(group, style)
    return group
end

function Engine.SetFlipBook(group, style)
    local flip = group.flip
    if group.style == style then return end
    group.style = style
    flip:SetFlipBookRows(style.rows)
    flip:SetFlipBookColumns(style.cols)
    flip:SetFlipBookFrames(style.frames)
    flip:SetFlipBookFrameWidth(0)
    flip:SetFlipBookFrameHeight(0)
    flip:SetDuration(style.duration)
end

-- Alpha bounce for the pulse style; animates the region it is created on.
function Engine.Pulse(region, duration)
    local group = region:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(.25)
    fade:SetDuration(duration)
    group.fade = fade
    return group
end

function Engine.PaintFlip(flip, animation, spec, r, g, b, w, h)
    flip:SetAtlas(spec.atlas)
    flip:SetSize(w * spec.scale, h * spec.scale)
    flip:SetDesaturated(r ~= nil)
    if r then flip:SetVertexColor(r, g, b) else flip:SetVertexColor(1, 1, 1) end
    Engine.SetFlipBook(animation, spec)
end

-- Pixel and Autocast glows (styles 5 and 6, Engine.Styles): lines or sparks that
-- travel around a rectangle's border. Four bands tile the border like a
-- pinwheel (each owns one corner) and clip what they hold. A band's row of
-- pooled textures, one spacing apart, rides a mover that one looping
-- Translation shifts by exactly that spacing, so the row reads as an
-- endless stream that turns each corner into the next band. Only these four
-- AnimationGroups move anything: no Lua runs per frame. A cooldown icon
-- (Effects.lua) makes its set with its first glow in these styles; an aura
-- button gets one in initializeFrame when its container's region set asks
-- for it (AuraGlows.lua binds the loops while its glow draws them). Both make
-- the textures as they are painted and keep them for the next paint.
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
-- Clockwise from the top left: the holder's corner a band starts at (its
-- textures count from there) and its direction of travel.
local BANDS = {
    { point = "TOPLEFT", x = 1, y = 0 },
    { point = "TOPRIGHT", x = 0, y = -1 },
    { point = "BOTTOMRIGHT", x = -1, y = 0 },
    { point = "BOTTOMLEFT", x = 0, y = 1 },
}
local function Play(set)
    for i = 1, 4 do set[i].group:Play() end
end
local function Stop(set)
    for i = 1, 4 do set[i].group:Stop() end
end

-- Icon frames use Suite's pixel layout helpers. Aura buttons and nameplates
-- keep native children, each constructed with its final parent.
local function NewFrame(widgets, parent, level)
    local create = widgets and widgets.CreateFrame or CreateFrame
    local frame = create("Frame", nil, parent)
    frame:SetFrameLevel(level)
    return frame
end

-- A set on parent (a glow's frame). Every frame sits at the glow's level: a
-- child would rise one above it, onto the texts. set:Play() and set:Stop()
-- run the four loops.
function Engine.NewLines(parent, level, widgets)
    local holder = NewFrame(widgets, parent, level)
    holder:SetAllPoints(parent)
    holder:Hide()
    local set = { frame = holder, widgets = widgets, level = level, Play = Play, Stop = Stop }
    for i = 1, 4 do
        local clip = NewFrame(widgets, holder, level)
        clip:SetClipsChildren(true)
        local mover = NewFrame(widgets, clip, level)
        mover:SetAllPoints(clip)
        local group = mover:CreateAnimationGroup()
        group:SetLooping("REPEAT")
        set[i] = { clip = clip, mover = mover, group = group, slide = group:CreateAnimation("Translation"), tex = {} }
    end
    return set
end

-- A cooldown icon's style pass moves its glow's level (Icons.lua).
function Engine.Level(set, level)
    if set.level == level then return end
    set.level = level
    set.frame:SetFrameLevel(level)
    for i = 1, 4 do
        set[i].clip:SetFrameLevel(level)
        set[i].mover:SetFrameLevel(level)
    end
end

-- One band: its clip in the holder's corner, its loop's shift, and its row
-- from one spacing (plus a texture) behind the band's start, so the shifted
-- row still covers it, to the band's end. Textures beyond the row hide.
local function PlaceBand(set, band, side, start, length, t, step, size)
    local r, g, b, px = set.r, set.g, set.b, set.px
    local blend = set.spec.lines == "spark" and "ADD" or "BLEND"
    local horizontal = side.y == 0
    local clip, mover = band.clip, band.mover
    clip:ClearAllPoints()
    clip:SetPoint(side.point, set.frame, side.point, 0, 0)
    clip:SetSize(horizontal and length or t, horizontal and t or length)
    band.slide:SetOffset(side.x * step, side.y * step)
    local textures, n = band.tex, 0
    local u = (-start) % step - step * ceil((size + step) / step)
    -- One that ends before the band even after the shift (a pixel spare for rounding) would never show.
    if u + step + size <= -px then u = u + step end
    while u < length do
        n = n + 1
        local tex = textures[n]
        if not tex then
            if set.widgets then
                tex = set.widgets.CreateTexture(mover, nil, "OVERLAY")
            else
                tex = mover:CreateTexture(nil, "OVERLAY")
            end
            textures[n] = tex
        end
        tex:ClearAllPoints()
        tex:SetPoint(side.point, mover, side.point, side.x * u, side.y * u)
        tex:SetSize(horizontal and size or t, horizontal and t or size)
        tex:SetColorTexture(r, g, b, 1)
        tex:SetBlendMode(blend)
        tex:Show()
        u = u + step
    end
    for i = n + 1, #textures do textures[i]:Hide() end
end

-- The set for a w x h rectangle (px: one physical pixel). spec.lines
-- "pixel" draws lines half a spacing long, "spark" squares twice the
-- thickness; count of them, thickness in pixels, speed in percent of
-- spec.lap seconds per round. Same input: no call.
function Engine.PaintLines(set, spec, view, r, g, b, w, h, px)
    local count, thick, speed = Engine.LineSettings(view)
    if set.spec == spec and set.count == count and set.thick == thick and set.speed == speed and set.r == r
        and set.g == g and set.b == b and set.w == w and set.h == h and set.px == px then return end
    set.spec, set.count, set.thick, set.speed, set.r, set.g, set.b, set.w, set.h, set.px =
        spec, count, thick, speed, r, g, b, w, h, px
    local spark = spec.lines == "spark"
    local t = min((spark and 2 * thick or thick) * px, w / 3, h / 3)
    local width, height = w - t, h - t
    local step = 2 * (width + height) / count
    local size = t
    if not spark then size = max(t, floor(step / 2 / px + .5) * px) end
    local duration = spec.lap / count * 100 / speed
    local start = 0
    for i = 1, 4 do
        local band, side = set[i], BANDS[i]
        local length = side.y == 0 and width or height
        band.slide:SetDuration(duration)
        PlaceBand(set, band, side, start, length, t, step, size)
        start = start + length
    end
end
