local _, NS = ...
local Style = NS.NameplateStyle
local Art = NS.ShapeArt

Style.SlantedDirections = { "DEFAULT", "RIGHT_DOWN", "RIGHT_UP", "LEFT_DOWN", "LEFT_UP", "BOTH_DOWN", "BOTH_UP" }

function Style.SlantedSettings(config)
    local bridge = NS.HostBridge
    -- Each plate type owns its slant. Only direction, power and hover follow the shared style.
    local _, direction, power, hover = nil, nil, true, true
    if bridge then _, direction, power, hover = bridge.SharedSlantedBars() end
    local selected = Style.SlantedDirections[config.slantedDirection]
    if Art.IsCoreSlant(selected) then direction = selected end
    return config.look ~= 2 and config.enemySlantedHealth == true, Art.IsCoreSlant(direction) and direction or nil,
        power, hover
end

local function RoundedSettings(target)
    local bridge = NS.HostBridge
    if not bridge or not bridge.SharedRoundedBars then return end
    local mask, edge, power, hover, cast = bridge.SharedRoundedBars(target)
    if not mask or not edge then return end
    return Art.RoundedMaterial(mask, edge), power, hover, cast
end

function Style.RoundedSettings(config)
    if config.look == 2 or config.roundedHealth ~= true then return false end
    local material, power, hover = RoundedSettings("health")
    return material ~= nil, material, power, hover
end

-- STYLE > Shapes' bar material for a plate type with neither of its own shapes; nil: square.
function Style.FollowedMaterial(config)
    if config.look == 2 or config.roundedHealth == true or config.enemySlantedHealth == true then return nil end
    local _, material = Art.Follow("nameplates", config.previewShape)
    return material
end

function Style.NameplateShapeSettings(config)
    local enabled, material, power, hover = Style.RoundedSettings(config)
    if enabled then return enabled, material, power, hover end
    enabled, material, power, hover = Style.SlantedSettings(config)
    local followed = not enabled and Style.FollowedMaterial(config)
    if followed then return true, followed, true, true end
    return enabled, material, power, hover
end

function Style.RoundedCastMaterial()
    local material, _, _, cast = RoundedSettings("cast")
    if cast then return material end
end

function Style.CastShape(style, config)
    if style.slanted then
        local _, direction = Style.SlantedSettings(config)
        style.slantedDirection = direction
    else
        local material = Style.RoundedCastMaterial() or Style.FollowedMaterial(config)
        if material then style.slanted, style.slantedDirection = true, material end
    end
end

-- As on unit-frame castbars, build wider shaped outlines from concentric edges.
function Style.CastRims(owner, state, count, material, overlay)
    if count == state.rimCount and material == state.rimMaterial then return end
    local rims = state.rims
    if not rims then
        if count == 0 then return end
        rims = {}
        state.rims = rims
    end
    if material ~= state.rimMaterial and count > 0 then
        for i = 1, #rims do Art.SetRimMedia(rims[i], material) end
        state.rimMaterial = material
    end
    for i = (state.rimCount or 0) + 1, count do
        local rim = rims[i]
        if not rim then
            rim = Art.CreateRim(owner, overlay and "OVERLAY" or "ARTWORK", overlay and 7 or 5, material)
            rims[i] = rim
            if i > 1 then
                local pad = i - 1
                rim:ClearAllPoints()
                rim:SetPoint("TOPLEFT", owner, "TOPLEFT", -pad, pad)
                rim:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", pad, -pad)
            end
        end
        rim:Show()
    end
    for i = count + 1, state.rimCount or 0 do rims[i]:Hide() end
    state.rimCount = count
end

function Style.TintCastRims(state, color)
    for i = 1, state.rimCount do
        state.rims[i]:SetVertexColor(color.outlineR or 0, color.outlineG or 0, color.outlineB or 0, color.outlineA or 1)
    end
end

Style.SetShapeMaskMedia, Style.CreateShapeMask = Art.SetMaskMedia, Art.CreateMask
Style.SetShapeRimMedia, Style.CreateShapeRim = Art.SetRimMedia, Art.CreateRim
Style.FitShapeFillMask = Art.FitFillMask

function Style.PaintSlantedRim(visual, size, color)
    local shown = size > 0
    local rim = visual.slantRim
    if shown then
        if visual.slantColor ~= color then
            rim:SetVertexColor(NS.RGB(color))
            visual.slantColor = color
        end
        visual.borderColor = color
    end
    rim:SetShown(shown)
    return shown
end

function Style.ReplaceSlantedMask(texture, previous, mask)
    if previous == mask then return mask end
    if previous then texture:RemoveMaskTexture(previous) end
    if mask then texture:AddMaskTexture(mask) end
    return mask
end

-- The preview owns its regions, so it can apply the mask without the native texture lease.
function Style.SetShapeSample(owner, visual, enabled, fill, pattern, direction, ...)
    enabled = enabled == true
    local toggled = Art.ApplyBar(owner, visual, enabled, fill, pattern, direction, ...)
    if enabled then Art.FitFillMask(visual, owner, fill) end
    if not toggled then return end
    visual.paintSlantedRim = enabled and Style.PaintSlantedRim or nil
    visual.borderColor, visual.borderSize, visual.slantShown = nil, nil, nil
end
