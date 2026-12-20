local _, NS = ...

-- Reuse the bounded motion clock; only owned fill and border colors blend.
local Palette = { epoch = 0 }
NS.PaletteMotion = Palette
local Motion, Safety, Theme = NS.Motion, NS.Safety, NS.Theme
local palettePolicy = { motion = true }

local function Safe(record)
    local state = record.state
    return state.visible ~= false and Safety.ReadUnprotected(state.target, "IsVisible") == true
end

local function Paint(record)
    local t, current = record.channels[1].value, record.current
    for index = 1, 12 do
        current[index] = record.from[index] + (record.to[index] - record.from[index]) * t
    end
    record.colorFrom = Theme.ReuseColor(record.colorFrom, current[1], current[2], current[3], current[4])
    record.colorTo = Theme.ReuseColor(record.colorTo, current[5], current[6], current[7], current[8])
    local state = record.state
    state.fill:SetVertexColor(1, 1, 1, 1)
    state.fill:SetGradient(record.direction, record.colorFrom, record.colorTo)
    if state.patternActive then
        state.pattern:SetVertexColor(1, 1, 1, 1)
        state.pattern:SetGradient(record.direction, record.colorFrom, record.colorTo)
    end
    -- Record the installed gradient so non-shaded repaints (e.g. solidSurfaces)
    -- replace the per-corner alpha instead of leaving this gradient behind.
    state.gradientFrom = record.colorFrom
    state.edge:SetVertexColor(current[9], current[10], current[11], current[12])
end

local function Reset(record)
    Motion.Set(record, 1, 1, 1)
    Motion.Restore(record)
end

local function ReadTarget(record, material)
    local state, values = record.state, record.to
    local spec = state.spec
    local theme = NS.DB.theme
    local getColor = Theme.GetColorTable
    local first = getColor(material.from)
    local opacity = Theme.GetMaterialOpacity(material, state.solidScope)
    local fillScale = spec.fillAlphaScale
    if fillScale ~= nil then opacity = opacity * (tonumber(fillScale) or 1) end
    local edgeColor, borderOpacity = NS.Surface.GetEdgePaint(state, material)
    local edge = getColor(edgeColor)
    local f1, f2, f3, f4 = first[1], first[2], first[3], first[4]
    local t1, t2, t3, t4
    if theme.gradient then
        local last = getColor(material.to)
        local strength = theme.gradientStrength or 1
        t1 = f1 + (last[1] - f1) * strength
        t2 = f2 + (last[2] - f2) * strength
        t3 = f3 + (last[3] - f3) * strength
        t4 = f4 + (last[4] - f4) * strength
    else
        t1, t2, t3, t4 = f1, f2, f3, f4
    end
    if spec.opaqueFill == true or Theme.IsSolidScope(state.solidScope) then
        f4, t4 = 1, 1
    else
        f4, t4 = f4 * opacity, t4 * opacity
    end
    local e1, e2, e3, e4 = edge[1], edge[2], edge[3], edge[4] * borderOpacity
    local changed = values[1] ~= f1 or values[2] ~= f2 or values[3] ~= f3 or values[4] ~= f4
        or values[5] ~= t1 or values[6] ~= t2 or values[7] ~= t3 or values[8] ~= t4
        or values[9] ~= e1 or values[10] ~= e2 or values[11] ~= e3 or values[12] ~= e4
    values[1], values[2], values[3], values[4] = f1, f2, f3, f4
    values[5], values[6], values[7], values[8] = t1, t2, t3, t4
    values[9], values[10], values[11], values[12] = e1, e2, e3, e4
    record.direction = theme.gradientDirection or "VERTICAL"
    return changed
end

local function Enabled(state)
    return Motion.Enabled(state.spec) or state.spec.paletteMotion == true and Motion.Enabled()
end

local function Painted(state, material)
    local record = state.paletteMotion
    if not record then
        if not Enabled(state) then return end
        -- Keep only the last painted colors until a palette change actually
        -- animates. Cold menu construction needs no spring or channel tables.
        record = { state = state, to = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, palette = true }
        record.current = record.to
        record.policy = state.spec.paletteMotion == true and palettePolicy or nil
        state.paletteMotion = record
        ReadTarget(record, material)
        record.epoch = Palette.epoch
        return
    end
    -- Between palette changes, a direct paint is already displaying its target.
    -- The first transition needs both the displayed colors and a new destination.
    if record.current == record.to then
        if record.epoch == Palette.epoch then
            ReadTarget(record, material)
            return
        end
        record.to = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    end
    local targetChanged = ReadTarget(record, material)
    local changed = false
    for index = 1, 12 do changed = changed or record.current[index] ~= record.to[index] end
    local animate = changed and record.epoch ~= Palette.epoch and Enabled(state) and Safe(record)
    record.epoch = Palette.epoch
    if animate then
        Motion.New(state, Paint, Safe, Reset, record)
        record.from = record.from or {}
        for index = 1, 12 do record.from[index] = record.current[index] end
        Motion.Set(record, 1, 1, 0)
        Motion.Play(record, 0.12)
    elseif record.index and not targetChanged then
        Paint(record)
    elseif record.index then
        Motion.Stop(record)
    else
        for index = 1, 12 do record.current[index] = record.to[index] end
    end
end

local function Changed(_, domain, key)
    if domain == "profile" or domain == "theme" and (key == "preset" or key == "look" or key == "colors") then
        Palette.epoch = Palette.epoch + 1
    end
end
NS.Registry.AddListener(Palette, Changed)
NS.Surface.SetPaletteMotionProvider(Painted)
