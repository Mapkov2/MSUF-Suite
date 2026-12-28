local _, NS = ...

-- Reuse the bounded motion clock; only owned fill and border colors blend.
local Palette = { epoch = 0 }
NS.PaletteMotion = Palette
local Motion, Safety, Theme = NS.Motion, NS.Safety, NS.Theme
local palettePolicy = { motion = true }

local function Visible(state)
    return state.visible ~= false and Safety.ReadUnprotected(state.target, "IsVisible") == true
end

local function Safe(record)
    return Visible(record.state)
end

local function NewColors()
    return { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
end

local function Paint(record)
    local t, current = record.channels[1].value, record.current
    for index = 1, 12 do
        current[index] = record.from[index] + (record.to[index] - record.from[index]) * t
    end
    current.colorFrom = Theme.ReuseColor(current.colorFrom, current[1], current[2], current[3], current[4])
    current.colorTo = Theme.ReuseColor(current.colorTo, current[5], current[6], current[7], current[8])
    local state = record.state
    local motion = state.motion
    state.fill:SetVertexColor(1, 1, 1, 1)
    state.fill:SetGradient(record.direction, current.colorFrom, current.colorTo)
    -- The corners carry the opacity from here on: the next reveal must not write it into the region alpha as well.
    if motion then motion.fillAlpha, motion.paintedFillAlpha = 1, 1 end
    if state.patternActive and not state.windowSettings then
        state.pattern:SetVertexColor(1, 1, 1, 1)
        state.pattern:SetGradient(record.direction, current.colorFrom, current.colorTo)
    end
    -- Record the installed gradient so non-shaded repaints (e.g. solidSurfaces)
    -- replace the per-corner alpha instead of leaving this gradient behind.
    state.gradientFrom = current.colorFrom
    state.edge:SetVertexColor(current[9], current[10], current[11], current[12])
end

local function Reset(record)
    Motion.Set(record, 1, 1, 1)
    Motion.Restore(record)
end

local function Enabled(state)
    return Motion.Enabled(state.spec) or state.spec.paletteMotion == true and Motion.Enabled()
end

local function ReadTarget(record, state, material, compare, f1, f2, f3, f4, t1, t2, t3, t4, dir, e1, e2, e3, e4)
    local values, getColor = record.to, Theme.GetColorTable
    if f1 == nil then
        local spec, theme = state.spec, NS.DB.theme
        local first = getColor(material.from)
        local solid = theme.solidSurfaces == true and Theme.IsSolidScope(state.solidScope)
        local kind = material.opacity
        local opacity = solid and 1 or (kind == "shell" and theme.shellOpacity or kind == "control" and theme.controlOpacity or theme.panelOpacity)
        local fillScale = spec.fillAlphaScale
        if fillScale ~= nil then opacity = opacity * (tonumber(fillScale) or 1) end
        f1, f2, f3, f4 = first[1], first[2], first[3], first[4]
        if theme.gradient then
            local last, strength = getColor(material.to), theme.gradientStrength or 1
            t1, t2, t3, t4 = f1 + (last[1] - f1) * strength, f2 + (last[2] - f2) * strength,
                f3 + (last[3] - f3) * strength, f4 + (last[4] - f4) * strength
        else
            t1, t2, t3, t4 = f1, f2, f3, f4
        end
        if spec.opaqueFill == true or solid then f4, t4 = 1, 1 else f4, t4 = f4 * opacity, t4 * opacity end
        dir = theme.gradientDirection or "VERTICAL"
    end
    if e1 == nil then
        local edgeColor, borderOpacity = NS.Surface.GetEdgePaint(state, material)
        local edge = getColor(edgeColor)
        e1, e2, e3, e4 = edge[1], edge[2], edge[3], edge[4] * borderOpacity
    end
    local changed = compare and (values[1] ~= f1 or values[2] ~= f2 or values[3] ~= f3 or values[4] ~= f4
        or values[5] ~= t1 or values[6] ~= t2 or values[7] ~= t3 or values[8] ~= t4
        or values[9] ~= e1 or values[10] ~= e2 or values[11] ~= e3 or values[12] ~= e4)
    -- Split the displayed colors from the destination only for a real fade.
    if changed and values == record.current and Enabled(state) and Visible(state) then
        values = NewColors()
        record.state, record.palette, record.to = state, true, values
    end
    values[1], values[2], values[3], values[4] = f1, f2, f3, f4
    values[5], values[6], values[7], values[8] = t1, t2, t3, t4
    values[9], values[10], values[11], values[12] = e1, e2, e3, e4
    return changed, dir
end

local function Painted(state, material, f1, f2, f3, f4, t1, t2, t3, t4, dir, e1, e2, e3, e4)
    local record = state.paletteMotion
    if not record then
        if not Enabled(state) then return end
        -- Keep only the last painted colors until a palette change actually
        -- animates. Cold menu construction needs no spring or channel tables.
        local colors = NewColors()
        record = { current = colors, to = colors, epoch = Palette.epoch,
            policy = state.spec.paletteMotion == true and palettePolicy or nil }
        state.paletteMotion = record
        ReadTarget(record, state, material, false, f1, f2, f3, f4, t1, t2, t3, t4, dir, e1, e2, e3, e4)
        return
    end
    if record.current == record.to and record.epoch == Palette.epoch then
        ReadTarget(record, state, material, false, f1, f2, f3, f4, t1, t2, t3, t4, dir, e1, e2, e3, e4)
        return
    end
    local firstTransition = record.current == record.to
    local targetChanged, direction = ReadTarget(record, state, material, firstTransition or record.index,
        f1, f2, f3, f4, t1, t2, t3, t4, dir, e1, e2, e3, e4)
    local current, target = record.current, record.to
    if current == target then
        record.epoch = Palette.epoch
        return
    end
    record.direction = direction
    local animate = firstTransition
    if not firstTransition and record.epoch ~= Palette.epoch and Enabled(state) then
        for index = 1, 12 do
            if current[index] ~= target[index] then
                animate = Safe(record)
                break
            end
        end
    end
    record.epoch = Palette.epoch
    if animate then
        Motion.New(state, Paint, Safe, Reset, record)
        local from = record.from or NewColors()
        record.from = from
        for index = 1, 12 do from[index] = current[index] end
        Motion.Set(record, 1, 1, 0)
        Motion.Play(record, 0.12)
    elseif record.index and not targetChanged then
        Paint(record)
    elseif record.index then
        Motion.Stop(record)
    else
        for index = 1, 12 do current[index] = target[index] end
    end
end

local function Changed(_, domain, key)
    if domain == "profile" or domain == "theme" and (key == "preset" or key == "look" or key == "colors") then
        Palette.epoch = Palette.epoch + 1
    end
end
NS.Registry.AddListener(Palette, Changed)
NS.Surface.SetPaletteMotionProvider(Painted)
