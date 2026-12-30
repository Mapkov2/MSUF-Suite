local _, NS = ...

-- Clean-room visual layer for Blizzard's native Micro Buttons. The native
-- Button objects remain the click, tooltip and secure-state owners; MSKIN only
-- paints already-created textures above their suppressed ornamental atlases.
local MicroMenuVisual = {}
NS.MicroMenuVisual = MicroMenuVisual

local Safety = NS.Safety
local HasMethod = Safety.HasMethod
local ConfigureShape = NS.Geometry.ConfigureShape

local MEDIA = NS.path .. "Media\\MicroMenu\\"
local ICON_ATLASES = {
    line = MEDIA .. "MapkoSkinMicroGlyphsAtlas.png",
    bold = MEDIA .. "MapkoSkinMicroGlyphsBoldAtlas.png",
}
local FOREVER_PLATE = MEDIA .. "ForeverMicroPlate.tga"
local MIDNIGHT_PLATE = MEDIA .. "MidnightMicroPlate.tga"
local ICON_SLOTS = 16

-- The bold glyph style sits on a plate made for the authored bar materials.
local PLATE_TEXTURES = {
    forever = FOREVER_PLATE,
    modern = MIDNIGHT_PLATE,
    midnightDark = MIDNIGHT_PLATE,
}

-- Atlas cell per button. A client shows each cell once: Retail's combined
-- PlayerSpells button and Forever's Spellbook share the book, Legacy (Forever)
-- and Achievements (Retail) the trophy, and Forever's Talents has its own
-- talent tree (13), apart from the Adventure Guide's compass (9).
local ICON_CELLS = {
    CharacterMicroButton = 0,
    ProfessionMicroButton = 1,
    PlayerSpellsMicroButton = 2,
    SpellbookMicroButton = 2,
    TalentMicroButton = 13,
    LegacyMicroButton = 3,
    AchievementMicroButton = 3,
    QuestLogMicroButton = 4,
    HousingMicroButton = 5,
    GuildMicroButton = 6,
    LFDMicroButton = 7,
    CollectionsMicroButton = 8,
    EJMicroButton = 9,
    HelpMicroButton = 10,
    StoreMicroButton = 11,
    MainMenuMicroButton = 12,
}

-- Blizzard keeps the icon art in the button's Normal atlas and paints the
-- button background separately. These names are only for the menu preview.
local BLIZZARD_ICON_NAMES = {
    ProfessionMicroButton = "Professions",
    PlayerSpellsMicroButton = "SpecTalents",
    SpellbookMicroButton = "SpellbookAbilities",
    TalentMicroButton = "SpecTalents",
    LegacyMicroButton = "Legacy",
    AchievementMicroButton = "Achievements",
    QuestLogMicroButton = "Questlog",
    HousingMicroButton = "Housing",
    GuildMicroButton = "GuildCommunities",
    LFDMicroButton = "Groupfinder",
    CollectionsMicroButton = "Collections",
    EJMicroButton = "AdventureGuide",
    HelpMicroButton = "GameMenu",
    StoreMicroButton = "Shop",
    MainMenuMicroButton = "GameMenu",
}

-- These icon styles keep Blizzard's own artwork and need no overlay.
local NATIVE_ICON_STYLES = { blizzard = true, blizzardIcons = true }

local NATIVE_STATE_TEXTURES = {
    { key = "normal", getter = "GetNormalTexture" },
    { key = "highlight", getter = "GetHighlightTexture" },
    { key = "pushed", getter = "GetPushedTexture" },
    { key = "disabled", getter = "GetDisabledTexture" },
}

local VISUAL_STATES = {
    normal = "normal",
    hover = "hover",
    highlight = "hover",
    pressed = "pressed",
    pushed = "pressed",
    disabled = "disabled",
}

local HOVER_FILL_ALPHA = { softFill = 0.24, solidFill = 0.72 }

-- The game menu button's latency bar is borrowed by MicroMenuPerformance.lua.
local Performance = NS.MicroMenuPerformance
local PERFORMANCE_BUTTON = Performance.BUTTON
local PERFORMANCE_BAR = Performance.BAR
local ApplyPerformanceRegion = Performance.Apply
local RestorePerformanceRegion = Performance.Restore
local Clamp = NS.Clamp

local states = setmetatable({}, { __mode = "k" })

local function CanCreate(button)
    return Safety.CanCreateRegions(button, true)
end

local function GeometrySpec(settings, spec)
    spec = spec or {}
    spec.role = "microButton"
    spec.radius = tonumber(settings.radius) or 6
    spec.border = tonumber(settings.buttonBorder) or 0
    spec.pillHeight = Clamp(settings.buttonSize, 20, 32)
    spec.slice = true
    if settings.shape == "global" or settings.shape == nil then
        spec.useControlShape = true
        spec.shape = nil
    else
        spec.useControlShape = nil
        spec.shape = settings.shape
    end
    return spec
end

-- Each visual state keeps its own gradient colors, so switching between
-- normal, hover and pressed reuses them instead of making new ones.
local FILL_COLOR_KEYS = { hover = "fillHover", pressed = "fillPressed", disabled = "fillDisabled" }
local EDGE_COLOR_KEYS = { hover = "edgeHover", pressed = "edgePressed", disabled = "edgeDisabled" }
local iconColors = {}

-- Every overlay color goes into the gradient corners: SetVertexColor would write the region alpha
-- ApplyGate owns and tint each gradient painted after it.
local function PaintFlat(texture, state, cacheKey, r, g, b, a)
    local color = NS.Theme.ReuseColor(state[cacheKey], r, g, b, a)
    state[cacheKey] = color
    texture:SetGradient("VERTICAL", color, color)
end

local function ApplySolid(texture, colorKey, alphaScale, state, cacheKey)
    local r, g, b, a = NS.Theme.GetColor(colorKey)
    PaintFlat(texture, state, cacheKey, r, g, b, (tonumber(a) or 1) * (tonumber(alphaScale) or 1))
end

local function ApplyMaterial(texture, material, state)
    local from = NS.Theme.GetColorTable(material.from)
    local to = NS.Theme.GetColorTable(material.to)
    local opacity = NS.Theme.GetMaterialOpacity(material, "popups")
    local solid = NS.Theme.IsSolidScope("popups")
    local fromA = solid and 1 or from[4]
    local targetA = solid and 1 or to[4]
    local strength = NS.DB.theme.gradientStrength or 1
    local toR = from[1] + (to[1] - from[1]) * strength
    local toG = from[2] + (to[2] - from[2]) * strength
    local toB = from[3] + (to[3] - from[3]) * strength
    local toA = fromA + (targetA - fromA) * strength
    if NS.DB.theme.gradient then
        state.materialFrom = NS.Theme.ReuseColor(state.materialFrom, from[1], from[2], from[3], fromA * opacity)
        state.materialTo = NS.Theme.ReuseColor(state.materialTo, toR, toG, toB, toA * opacity)
        texture:SetGradient(NS.DB.theme.gradientDirection or "VERTICAL",
            state.materialFrom, state.materialTo)
    else
        PaintFlat(texture, state, "materialFrom", from[1], from[2], from[3], fromA * opacity)
    end
end

local function AnchorSquare(texture, button, size)
    texture:ClearAllPoints()
    texture:SetPoint("CENTER", button, "CENTER", 0, 0)
    texture:SetSize(size, size)
end

-- Native state masks: a transparent mask per native state texture hides
-- Blizzard's art under the overlay without changing that texture itself.

local function ConfigureNativeStateMask(state, binding)
    local mask = binding.mask
    local pointsOk = Safety.Invoke(mask, "SetAllPoints", state.button)
    local textureOk = Safety.Invoke(mask, "SetColorTexture", 0, 0, 0, 0)
    if not textureOk then
        textureOk = Safety.Invoke(mask, "SetTexture", "Interface\\Buttons\\WHITE8X8")
            and Safety.Invoke(mask, "SetVertexColor", 1, 1, 1, 0)
    end
    local hideOk = Safety.Invoke(mask, "Hide")
    binding.shown = false
    binding.ready = pointsOk and textureOk and hideOk
    return binding.ready
end

local function EnsureNativeStateMasks(state)
    if state.masksPrepared then return true end
    state.nativeMasks = state.nativeMasks or {}
    local button = state.button
    local success = true
    for index = 1, #NATIVE_STATE_TEXTURES do
        local key = NATIVE_STATE_TEXTURES[index].key
        local binding = state.nativeMasks[key]
        if not binding then
            -- CanCreate is checked first: indexing CreateMaskTexture on a
            -- compositor frame is itself reported.
            if CanCreate(button) and type(button.CreateMaskTexture) == "function" then
                binding = {
                    mask = button:CreateMaskTexture(nil, "OVERLAY", nil, -4),
                    applied = false,
                    ready = false,
                    shown = false,
                }
                state.nativeMasks[key] = binding
            else
                success = false
            end
        end
        if binding and not binding.ready
            and not ConfigureNativeStateMask(state, binding) then
            success = false
        end
    end
    state.masksPrepared = success
    return success
end

local function ApplyNativeStateMask(state, spec)
    local binding = state.nativeMasks and state.nativeMasks[spec.key]
    if not binding or not binding.ready then return false end
    local getter = Safety.GetMethod(state.button, spec.getter)
    if not getter then return false end
    local target = getter(state.button)

    if binding.applied and binding.target ~= target then
        if not binding.target
            or not Safety.Invoke(binding.target, "RemoveMaskTexture", binding.mask) then
            return false
        end
        binding.applied = false
        binding.target = nil
        if not Safety.Invoke(binding.mask, "Hide") then return false end
        binding.shown = false
    end
    if not target then return true end
    if not binding.applied then
        if not Safety.Invoke(target, "AddMaskTexture", binding.mask) then return false end
        binding.target = target
        binding.applied = true
    end
    if binding.shown then return true end
    if not Safety.Invoke(binding.mask, "Show") then return false end
    binding.shown = true
    return true
end

local function ApplyNativeStateMasks(state)
    local success = EnsureNativeStateMasks(state)
    for index = 1, #NATIVE_STATE_TEXTURES do
        success = ApplyNativeStateMask(state, NATIVE_STATE_TEXTURES[index]) and success
    end
    return success
end

local function RestoreNativeStateMasks(state)
    if not state or not state.nativeMasks then return true end
    local success = true
    for index = 1, #NATIVE_STATE_TEXTURES do
        local binding = state.nativeMasks[NATIVE_STATE_TEXTURES[index].key]
        if binding then
            if binding.applied then
                if binding.target
                    and Safety.Invoke(binding.target, "RemoveMaskTexture", binding.mask) then
                    binding.applied = false
                    binding.target = nil
                else
                    success = false
                end
            end
            if not binding.applied then
                if Safety.Invoke(binding.mask, "Hide") then
                    binding.shown = false
                else
                    success = false
                end
            end
        end
    end
    return success
end

local function ApplyIconSource(texture, buttonName, iconStyle)
    if iconStyle == "blizzardIcons" and BLIZZARD_ICON_NAMES[buttonName] then
        texture:SetAtlas("UI-HUD-MicroMenu-" .. BLIZZARD_ICON_NAMES[buttonName] .. "-Up")
        return
    end
    local cell = ICON_CELLS[buttonName] or ICON_CELLS.HelpMicroButton
    texture:SetTexture(ICON_ATLASES[iconStyle] or ICON_ATLASES.line)
    texture:SetTexCoord(cell / ICON_SLOTS, (cell + 1) / ICON_SLOTS, 0, 1)
end

-- The overlay paints its own disabled opacity, so it ignores the alpha
-- Blizzard gives a disabled button. It follows the AFK fade and a bar hidden
-- by alpha. Only our four textures change: never toggle the protected button,
-- its parent or its visibility driver. New buttons read the same state.
local core = NS.SuiteCore()
local followsBar, barMouseHidden, healthActive, healthAlpha = false, false, false, 1
local disabledStates = setmetatable({}, { __mode = "k" })

-- The button's native disabled alpha must not multiply our configured dim.
-- Only disabled overlays need the curve result passed to their own textures.
local function ApplyGate(state, alpha)
    state.plate:SetAlpha(alpha)
    state.fill:SetAlpha(alpha)
    state.edge:SetAlpha(alpha)
    state.icon:SetAlpha(alpha)
end

local function SyncStateAlpha(state)
    local follow = followsBar or core.afkCoverVisible or (healthActive and state.currentState ~= "disabled")
    Safety.Invoke(state.plate, "SetIgnoreParentAlpha", not follow)
    Safety.Invoke(state.fill, "SetIgnoreParentAlpha", not follow)
    Safety.Invoke(state.edge, "SetIgnoreParentAlpha", not follow)
    Safety.Invoke(state.icon, "SetIgnoreParentAlpha", not follow)
end

local function SyncParentAlpha()
    for _, state in pairs(states) do SyncStateAlpha(state) end
end

function MicroMenuVisual.HealthGate(active, alpha)
    if not active and not healthActive then return end
    local changed = active ~= healthActive
    healthActive, healthAlpha = active, alpha
    if changed then SyncParentAlpha() end
    for state in pairs(disabledStates) do ApplyGate(state, alpha) end
end

if not NS.migrationOnly then
    core.afkCoverListeners = core.afkCoverListeners or {}
    core.afkCoverListeners.microBar = SyncParentAlpha
end

local function ApplyOverlayVisibility(state)
    local shown = state.visible and not barMouseHidden
    state.fill:SetShown(shown and state.showFill == true)
    state.edge:SetShown(shown and state.showEdge == true)
    state.plate:SetShown(shown and state.showPlate == true)
    state.icon:SetShown(shown)
end

-- OwnedMicroBarVisibility.lua: follow while the bar's alpha may hide it.
-- When mouseover keeps the bar at alpha 0 (Forever or load-gated fallback),
-- truly hide our own overlay textures so C++ skips rendering them.
function MicroMenuVisual.FollowBarAlpha(follow, hidden)
    local hide = hidden == true
    local changedFollow = followsBar ~= follow
    local changedHide = barMouseHidden ~= hide
    if not changedFollow and not changedHide then return end
    followsBar, barMouseHidden = follow, hide
    if changedFollow then SyncParentAlpha() end
    if changedHide then
        for _, state in pairs(states) do ApplyOverlayVisibility(state) end
    end
end

local function PrepareOverlayRegion(region)
    Safety.Invoke(region, "SetIgnoreParentAlpha", not (core.afkCoverVisible or followsBar or healthActive))
    Safety.Invoke(region, "SetIgnoreParentScale", false)
    region:Hide()
    return region
end

local function EnsureState(button, buttonName, iconStyle)
    local state = states[button]
    if state then
        if (buttonName and buttonName ~= state.buttonName)
            or (iconStyle and iconStyle ~= state.iconStyle) then
            state.buttonName = buttonName or state.buttonName
            state.iconStyle = iconStyle or state.iconStyle
            ApplyIconSource(state.icon, state.buttonName, state.iconStyle)
        end
        state.masksReady = EnsureNativeStateMasks(state)
        return state
    end
    if not CanCreate(button) or type(button.CreateTexture) ~= "function" then
        return nil
    end

    state = {
        button = button,
        buttonName = buttonName,
        iconStyle = iconStyle,
        plate = PrepareOverlayRegion(button:CreateTexture(nil, "OVERLAY", nil, -8)),
        fill = PrepareOverlayRegion(button:CreateTexture(nil, "OVERLAY", nil, -7)),
        edge = PrepareOverlayRegion(button:CreateTexture(nil, "OVERLAY", nil, -6)),
        icon = PrepareOverlayRegion(button:CreateTexture(nil, "OVERLAY", nil, -5)),
        nativeMasks = {},
        visible = false,
    }
    state.plate:SetTexture(FOREVER_PLATE)
    ApplyIconSource(state.icon, buttonName, iconStyle)
    states[button] = state
    state.masksReady = EnsureNativeStateMasks(state)
    return state
end

-- Sizes and anchors the overlay; returns the button size.
local function LayoutOverlay(state, settings)
    local visualSize = Clamp(settings.buttonSize, 20, 32)
    local iconSize = Clamp(settings.iconSize, 10, visualSize - 4)
    if state.buttonName == PERFORMANCE_BUTTON and Safety.Field(state.button, PERFORMANCE_BAR) then
        -- Leave room beside the glyph for the performance bar.
        iconSize = math.min(iconSize, math.max(10, visualSize - 10))
    end
    AnchorSquare(state.fill, state.button, visualSize)
    AnchorSquare(state.edge, state.button, visualSize)
    AnchorSquare(state.icon, state.button, iconSize)
    AnchorSquare(state.plate, state.button, visualSize + 2)
    return visualSize
end

local function PaintBorderEdge(state, geometry, asset, material)
    ConfigureShape(state.edge, asset, geometry)
    local r, g, b, a = NS.Theme.GetColor(material.border)
    PaintFlat(state.edge, state, "edgeNormal", r, g, b, a * NS.Theme.GetBorderOpacity())
end

local function PaintSolidEdge(state, geometry, asset, colorKey, alphaScale)
    ConfigureShape(state.edge, asset, geometry)
    ApplySolid(state.edge, colorKey, alphaScale, state, EDGE_COLOR_KEYS[colorKey])
end

local function PaintHoverLayers(state, settings, geometry, material)
    local hoverStyle = settings.hoverStyle or "outline"
    local showFill = settings.buttonBackground == true
    local showEdge = geometry.edge ~= nil
    local fillAlpha = HOVER_FILL_ALPHA[hoverStyle]
    if fillAlpha then
        ApplySolid(state.fill, "hover", fillAlpha, state, FILL_COLOR_KEYS.hover)
        showFill = true
    else
        ApplyMaterial(state.fill, material, state)
    end
    if hoverStyle == "outline" or fillAlpha then
        showEdge = geometry.hoverEdge ~= nil
        if showEdge then
            PaintSolidEdge(state, geometry, geometry.hoverEdge, "hover", NS.Theme.GetBorderOpacity())
        end
    elseif hoverStyle == "iconOnly" or hoverStyle == "off" then
        showEdge = geometry.edge ~= nil and settings.buttonBorder ~= 0
        if geometry.edge then PaintBorderEdge(state, geometry, geometry.edge, material) end
    end
    return showFill, showEdge
end

-- Paints fill and edge for one visual state; returns whether each shows.
local function PaintStateLayers(state, settings, geometry, stateName)
    local material = NS.Theme.GetMaterial("microButton")
    ConfigureShape(state.fill, geometry.fill, geometry)
    if stateName == "hover" then
        return PaintHoverLayers(state, settings, geometry, material)
    elseif stateName == "pressed" then
        ApplySolid(state.fill, "pressed", 0.52, state, FILL_COLOR_KEYS.pressed)
        if geometry.hoverEdge then
            PaintSolidEdge(state, geometry, geometry.hoverEdge, "pressed", NS.Theme.GetBorderOpacity())
        end
        return true, geometry.hoverEdge ~= nil
    elseif stateName == "disabled" then
        ApplySolid(state.fill, "disabled", 0.18, state, FILL_COLOR_KEYS.disabled)
        if geometry.edge then
            PaintSolidEdge(state, geometry, geometry.edge, "disabled", NS.Theme.GetBorderOpacity() * 0.62)
        end
        return settings.buttonBackground == true, geometry.edge ~= nil
    end
    ApplyMaterial(state.fill, material, state)
    if geometry.edge then PaintBorderEdge(state, geometry, geometry.edge, material) end
    return settings.buttonBackground == true, geometry.edge ~= nil
end

local function PaintPlate(state, settings)
    local material = settings.barMaterial
    local decorated = settings.iconStyle == "bold" and PLATE_TEXTURES[material] ~= nil
    local neutral = material == "midnightDark"
    if material == "modern" then
        local r, g, b = NS.Theme.GetColor("microBarBorder")
        neutral = math.max(r, g, b) - math.min(r, g, b) <= 0.06
    end
    if decorated and (state.plateMaterial ~= material or state.plateNeutral ~= neutral) then
        state.plate:SetTexture(PLATE_TEXTURES[material])
        state.plate:SetDesaturated(neutral)
        if material == "midnightDark" then
            PaintFlat(state.plate, state, "plateColor", 0.84, 0.85, 0.82, 1)
        else
            PaintFlat(state.plate, state, "plateColor", 1, 1, 1, 1)
        end
        state.plateMaterial = material
        state.plateNeutral = neutral
    end
    state.showPlate = decorated
    state.plate:SetShown(state.visible and (state.isPreview or not barMouseHidden) and decorated)
end

-- Preview buttons use the same material below Surface's fill.
function MicroMenuVisual.PaintPreviewPlate(item, settings, size)
    if not item.plate then
        item.plate = item.frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        item.plate:SetPoint("CENTER")
    end
    item.visible = true
    item.isPreview = true
    item.plate:SetSize(size + 2, size + 2)
    PaintPlate(item, settings)
end

-- Overlay paint memo. A native state hook (SetNormal, SetPushed, enable,
-- hover; UpdateMicroButtons walks every button, often several times in one
-- frame) keeps the overlay paint while everything it was made from is
-- unchanged: the visual state, the settings table and the values
-- PAINT_SETTINGS lists, the button's name and performance bar, and the
-- skin's look (theme, colours, geometry, profile: every Registry
-- notification starts a new generation). The overlay regions are this
-- file's own and sit at fixed sizes on the button's centre, so no native
-- call and no button size changes them; HideOverlay forgets the paint. What
-- Blizzard's state calls do rewrite (the state texture a mask sits on, the
-- borrowed performance bar) is checked again on every repaint.
local PAINT_SETTINGS = {
    "buttonSize", "iconSize", "radius", "buttonBorder", "shape", "hoverStyle", "buttonBackground",
    "barMaterial", "iconStyle", "tint", "normalOpacity", "hoverOpacity", "pressedOpacity", "disabledOpacity",
}
local paintGeneration = 0

local function NextPaintGeneration()
    paintGeneration = paintGeneration + 1
end
NS.Registry.AddListener(MicroMenuVisual, NextPaintGeneration)

-- LayoutOverlay's test for the bar beside the glyph.
local function HasPerformanceBar(state)
    if state.buttonName ~= PERFORMANCE_BUTTON then return false end
    return Safety.Field(state.button, PERFORMANCE_BAR) and true or false
end

local function PaintCurrent(state, settings, stateName)
    local paint = state.paint
    if not paint or not paint.current or paint.stateName ~= stateName or paint.settings ~= settings
        or paint.generation ~= paintGeneration or paint.buttonName ~= state.buttonName
        or paint.performanceBar ~= HasPerformanceBar(state) then
        return false
    end
    local values = paint.values
    for index = 1, #PAINT_SETTINGS do
        if values[index] ~= settings[PAINT_SETTINGS[index]] then return false end
    end
    return true
end

-- Reuses the button's memo table: state hooks repaint without allocating.
local function RememberPaint(state, settings, stateName, visualSize)
    local paint = state.paint
    if not paint then
        paint = { values = {} }
        state.paint = paint
    end
    paint.current, paint.stateName, paint.settings = true, stateName, settings
    paint.generation, paint.buttonName = paintGeneration, state.buttonName
    paint.performanceBar, paint.visualSize = HasPerformanceBar(state), visualSize
    local values = paint.values
    for index = 1, #PAINT_SETTINGS do
        values[index] = settings[PAINT_SETTINGS[index]]
    end
end

-- Lays out and paints the overlay layers; returns the button size.
local function PaintOverlay(state, settings, stateName)
    local visualSize = LayoutOverlay(state, settings)
    state.geometrySpec = GeometrySpec(settings, state.geometrySpec)
    local geometry = NS.Geometry.Resolve(state.geometrySpec, state.geometry)
    state.geometry = geometry
    local showFill, showEdge = PaintStateLayers(state, settings, geometry, stateName)

    local r, g, b, a = NS.MicroMenuSkin.GetIconColor(stateName, nil)
    PaintFlat(state.icon, iconColors, stateName, r, g, b, a)
    state.icon:SetDesaturated(false)
    state.showFill, state.showEdge = showFill, showEdge
    PaintPlate(state, settings)
    ApplyOverlayVisibility(state)
    return visualSize
end

-- Paints the overlay for a clean (line or bold) icon style. stateOnly: a
-- native state hook, which keeps a current paint (see PAINT_SETTINGS).
local function RefreshState(state, settings, stateName, stateOnly)
    stateName = VISUAL_STATES[stateName] or "normal"
    if stateName == "hover" and settings.hoverStyle == "off" then
        stateName = "normal"
    end
    local visualSize
    if stateOnly and PaintCurrent(state, settings, stateName) then
        visualSize = state.paint.visualSize
    else
        visualSize = PaintOverlay(state, settings, stateName)
        RememberPaint(state, settings, stateName, visualSize)
    end
    local performanceOk = ApplyPerformanceRegion(state, visualSize)
    local masksOk = ApplyNativeStateMasks(state)
    local previous = state.currentState
    if previous == stateName then return performanceOk and masksOk end
    local wasDisabled = previous == "disabled"
    state.currentState = stateName
    if wasDisabled ~= (stateName == "disabled") then
        disabledStates[state] = stateName == "disabled" or nil
        if healthActive then
            SyncStateAlpha(state)
            if wasDisabled then ApplyGate(state, 1) else ApplyGate(state, healthAlpha) end
        end
    end
    return performanceOk and masksOk
end

local function HideOverlay(state)
    if state.paint then state.paint.current = false end
    state.visible, state.showFill, state.showEdge, state.showPlate = false, false, false, false
    state.fill:Hide()
    state.edge:Hide()
    state.plate:Hide()
    state.icon:Hide()
end

function MicroMenuVisual.Prepare(button, buttonName, settings)
    if not button or not settings then return false end
    local nativeStyle = NATIVE_ICON_STYLES[settings.iconStyle] == true
    local state = EnsureState(button, buttonName,
        nativeStyle and "line" or settings.iconStyle)
    if not state then return false end
    if nativeStyle then
        -- Preallocate only. Native art remains entirely visible in Blizzard
        -- mode, while a later clean-style switch needs no CreateTexture or
        -- CreateMaskTexture call below an already-owned MicroMenu root.
        HideOverlay(state)
        return state.masksReady
    end
    -- Attach while Blizzard's native MicroMenu is still under its original
    -- parent. RefreshState only confirms these existing bindings after the
    -- OwnedMicroBar move makes the native hierarchy implicit-protected.
    state.masksReady = ApplyNativeStateMasks(state)
    return state.masksReady
end

-- stateOnly: a native state hook repaints (MicroMenu.lua ApplyCleanButton).
function MicroMenuVisual.Apply(button, buttonName, settings, stateName, stateOnly)
    if not button or not settings then return false, "invalid" end
    if NATIVE_ICON_STYLES[settings.iconStyle] then
        MicroMenuVisual.Restore(button)
        return false, "native"
    end
    local state = EnsureState(button, buttonName, settings.iconStyle)
    if not state then return false, "unavailable" end
    state.visible = true
    return RefreshState(state, settings, stateName, stateOnly), "applied"
end

function MicroMenuVisual.Refresh(button, settings, stateName)
    local state = states[button]
    if not state or not state.visible then return false, "inactive" end
    if NATIVE_ICON_STYLES[settings.iconStyle] then
        MicroMenuVisual.Restore(button)
        return false, "native"
    end
    return RefreshState(state, settings, stateName), "refreshed"
end

function MicroMenuVisual.Restore(button)
    local state = states[button]
    if not state then return true end
    local success = RestoreNativeStateMasks(state)
    success = RestorePerformanceRegion(state) and success
    HideOverlay(state)
    state.currentState = nil
    if disabledStates[state] then
        disabledStates[state] = nil
        if healthActive then
            ApplyGate(state, 1)
            SyncStateAlpha(state)
        end
    end
    return success
end

function MicroMenuVisual.GetState(button)
    return states[button]
end

function MicroMenuVisual.ApplyIcon(texture, buttonName, iconStyle)
    if not texture or ICON_CELLS[buttonName] == nil then return false end
    ApplyIconSource(texture, buttonName, iconStyle)
    return true
end
