local _, private = ...
local Selection, Absorbs = private.Selection, private.Absorbs
local NS, Slant = private.NS, private.SlantedHealth
local Style = NS.NameplateStyle
local Kinds, PlateScope = NS.NameplateKinds, private.PlateScope
local Views = Kinds.Views
local Textures = {}
private.Textures = Textures

local focusHealth, findFocus
-- Every change of a plate type's look takes a new generation number; a plate is current while it was painted
-- under its type's number (painted[uf]).
local generation, restoreFrame = 0, nil
local function NewGeneration(look)
    generation = generation + 1
    look.generation = generation
end
-- What the module paints on the plates of each plate type (Configure): the health fill, background and focus fill,
-- the castbar fill, background and style, and the cast colors.
local looks = {}
for _, scope in ipairs(Kinds.List) do
    looks[scope] = {
        colors = { standard = { 1, .84, .2 }, uninterruptable = { .62, .62, .62 }, interrupted = { 1, .25, .25 } },
        revision = 0,
    }
    NewGeneration(looks[scope])
end
local healthStates = setmetatable({}, { __mode = "k" })
local castStates = setmetatable({}, { __mode = "k" })
-- Release plates untextured and reuse their empty state by frame or castbar.
-- The replay previously allocated 320 B of state tables per added plate.
local spareHealth = setmetatable({}, { __mode = "k" })
local spareCast = setmetatable({}, { __mode = "k" })
local castHooks = setmetatable({}, { __mode = "k" })
local backgroundHooks = setmetatable({}, { __mode = "k" })
local painted = setmetatable({}, { __mode = "k" })
local deferred = setmetatable({}, { __mode = "k" })
local Defer
local listening = false
local visuals
function Textures.Bind(plateVisuals) visuals = plateVisuals end
local function SettingsChanged(previous, current)
    if not previous or not current then return previous ~= current end
    for key, value in pairs(current) do
        if value ~= rawget(previous, key) then return true end
    end
    for key in pairs(previous) do
        if rawget(current, key) == nil then return true end
    end
    return false
end

function Textures.SharedCastbar(config, previous)
    local current = private.CastSettings.Read(config)
    if SettingsChanged(previous, current) then return current end
    return previous
end

local function RefreshNameplates()
    private.Suite.Apply("nameplates")
    private.Suite.MenuChanged()
end

-- True while a plate type shows MSUF's shared bar look (its own bar override is off).
local function SharedLook()
    for _, scope in ipairs(Kinds.List) do
        if Kinds.Skinned[scope] and not Views[scope].barsOverride then return true end
    end
    return false
end

-- MSUF's shared bar look, read once, or nil while no plate type shows it.
function Textures.SharedBars()
    if SharedLook() then return Style.SharedBars() end
end

-- True when the castbar style of a plate type is no longer the one its plates paint.
function Textures.CastbarChanged(module)
    for _, scope in ipairs(Kinds.List) do
        if Textures.SharedCastbar(Views[scope], module.castbarStyle[scope]) ~= module.castbarStyle[scope] then
            return true
        end
    end
    return false
end

local function SharedBarsChanged(module)
    if not SharedLook() then return false end
    local shared = Style.SharedBars()
    for _, scope in ipairs(Kinds.List) do
        local view = Views[scope]
        if not view.barsOverride then
            local previous, current = module.barSettings[scope], Style.BarSettings(view, shared)
            if previous ~= current and (previous == view or current == view or SettingsChanged(previous, current)) then return true end
        end
    end
    return module:AggroHighlightSettingChanged()
end
local function ApplySharedBars(module)
    if not module.active then return end
    local names = private.FriendlyNames
    if names and names.friendlyPaletteEnabled then names.RefreshFriendlyPalette(true) end
    if Kinds.Skinned.any and (Absorbs and Absorbs.SharedChanged() or SharedBarsChanged(module)) then return RefreshNameplates() end
    if private.Roles.ReadNPCColors() then module:RefreshTextColors(true) end
end
local function ApplySharedCastbar(module)
    if module.active and Textures.CastbarChanged(module) then RefreshNameplates() end
end

local function ApplySharedShape(module)
    if module.active and (Slant.SharedChanged() or Textures.CastbarChanged(module)) then
        RefreshNameplates()
    end
end

function Textures.ObserveHostStyles(module)
    local bridge = NS.HostBridge
    if not bridge then return end
    if bridge.ObserveSharedNameplateBars then
        module.barsJob = module.context:Coalesce(0, ApplySharedBars)
        bridge.ObserveSharedNameplateBars(function()
            if module.active and (private.FriendlyNames.friendlyPaletteEnabled or private.Roles.npcColors
                or Kinds.Skinned.any and (SharedLook() or Absorbs and Absorbs.shared)) then
                module.barsJob:Request()
            end
        end)
    end
    if Slant and bridge.ObserveSharedNameplateShape then
        module.barShapeJob = module.context:Coalesce(0, ApplySharedShape)
        bridge.ObserveSharedNameplateShape(function()
            if module.active then module.barShapeJob:Request() end
        end)
    end
    if bridge.ObserveSharedCastbarStyle then
        module.castbarJob = module.context:Coalesce(0, ApplySharedCastbar)
        bridge.ObserveSharedCastbarStyle(function()
            if module.active and Kinds.Skinned.any then module.castbarJob:Request() end
        end)
    end
end
local function TintFocusVisual(health, path)
    local visual = visuals and private.Suite.Public(health) and visuals[health]
    if visual then visual.focusFill = path end
end

-- The focus health fill of a plate's type.
local function FocusPath(uf)
    local look = uf and looks[PlateScope(uf)]
    return look and look.focus
end

local Accessible, ApplyCastBarColor, ApplyHealth, CAST_BACKGROUND,
    CLASSIC_CAST_FILL, ColorObjects, SetAsset, Writable = private.BindPlateTextureRegions(healthStates, spareHealth)
local function RecolorCastFill(cast, state)
    local color, value = ApplyCastBarColor(cast, state)
    local fill = cast:GetStatusBarTexture()
    if not Writable(fill) then return false end
    if not state.colorRevision then fill:ClearTextureSlice() end
    if color then
        fill:SetVertexColor(color[1], color[2], color[3], 1)
    else
        local normal, locked = ColorObjects(state.look)
        fill:SetVertexColorFromBoolean(value, locked, normal)
    end
    state.colorRevision = state.look.revision
    return true
end

local function RefreshCastShape(cast, state)
    return not state.slanted or not private.CastOutline or private.CastOutline.RefreshShape(cast)
end

-- The cast fill asset the module keeps on a castbar, if any.
local function CastAsset(state)
    return state.enabled and state.look.castFill or nil
end

local function PaintCastFill(cast, state)
    local kind = cast.barType
    if state.usesColorFill or NS.Public(kind) and kind == "empowered" then return RefreshCastShape(cast, state) end
    -- The public asset can be set on the bar without accessing its old texture.
    local asset = state.look.castFill
    local ok = cast:SetStatusBarTexture(asset)
    if not NS.Public(ok) or ok == false then
        ApplyCastBarColor(cast, state)
        state.colorOnly = true
        return false
    end
    state.fill = asset
    state.colorOnly = nil
    state.colorRevision = nil
    return RecolorCastFill(cast, state) and RefreshCastShape(cast, state)
end

local function AfterCastFill(cast, full)
    local state = castStates[cast]
    if not state then return end
    state.fill, state.colorOnly = nil, nil
    state.full = not NS.Public(full) or full == true
    if not state.full then state.usesColorFill, state.notInterruptible, state.interrupted = nil, nil, nil end
    local uf = state.owner
    if not painted[uf] then return end
    if CastAsset(state) then
        if not Writable(cast) or not PaintCastFill(cast, state) then Defer(uf, false) else state.fresh = true end
    elseif not RefreshCastShape(cast, state) then
        Defer(uf, false)
    end
end

-- Any later fill write, Blizzard's or another addon's, makes the painted fill stale again.
local function AfterTextureSet(cast)
    local state = castStates[cast]
    if state then state.fresh = nil end
end

local function AfterCastColorFill(cast)
    local state = castStates[cast]
    if not state then return end
    state.fill, state.colorOnly, state.usesColorFill = nil, nil, true
    if painted[state.owner] and not RefreshCastShape(cast, state) then Defer(state.owner, false) end
end

local function AfterCastEvent(cast, event)
    local state = castStates[cast]
    -- The fill this event's UpdateBarFillTexture painted is still the bar's: no second paint.
    if not state or state.fresh or not CastAsset(state) or not painted[state.owner] then return end
    if not NS.Public(event) or (event ~= "UNIT_SPELLCAST_START" and event ~= "UNIT_SPELLCAST_CHANNEL_START") then return end
    -- Reassert the asset after Blizzard's event handler finishes the cast setup.
    if not Writable(cast) then return end
    local shown = cast:IsShown()
    if not NS.Public(shown) or not shown then return end
    if not PaintCastFill(cast, state) then Defer(state.owner, false) end
end

local function AfterInterrupt(cast)
    local state = castStates[cast]
    if not state or not state.enabled then return end
    state.interrupted = true
    if not (state.fill or state.colorOnly) then return end
    if not Writable(cast) then
        Defer(state.owner, false)
        return
    end
    if state.colorOnly then
        ApplyCastBarColor(cast, state)
    elseif not RecolorCastFill(cast, state) then
        Defer(state.owner, false)
    end
end

local function AfterFinish(cast)
    local state = castStates[cast]
    -- Nameplate bars have no playCastFX, so the finish leaves the fill the completion just painted as it is.
    if not state or state.fresh or not state.full or not CastAsset(state) or not painted[state.owner] then return end
    -- Keep the selected texture and cast color after the native finish setup.
    if not Writable(cast) or not PaintCastFill(cast, state) then Defer(state.owner, false) end
end

local function RestoreCastFill(cast, state)
    local classic, kind = cast.classicStyleCastBar, cast.barType
    if not NS.Public(classic) then return false end
    if state.colorOnly and not state.fill and not classic then
        -- The native atlas never changed, and Modern uses white for every type.
        cast:SetStatusBarColor(1, 1, 1, 1)
        state.colorOnly = nil
        return true
    end
    -- The next native update restores restricted cast art using its original type.
    if not NS.Public(kind) then
        state.fill, state.colorOnly = nil, nil
        return true
    end
    local info = CastingBarTypeInfo[kind or "standard"]
    local asset = classic and CLASSIC_CAST_FILL or info and (state.full and info.full or info.filling)
    if not asset or asset == "" then
        state.fill, state.colorOnly = nil, nil
        return true
    end
    local fill
    if state.fill then
        if not Writable(cast:GetStatusBarTexture()) then return false end
        local ok = cast:SetStatusBarTexture(asset)
        if not NS.Public(ok) or ok == false then return false end
        fill = cast:GetStatusBarTexture()
        if not Writable(fill) then return false end
    end
    local color = classic and info and (state.full and info.classicFullColor or info.classicFillColor)
    local r, g, b = 1, 1, 1
    if color then r, g, b = color:GetRGB() end
    if color or not classic then
        cast:SetStatusBarColor(r, g, b, 1)
        if fill then fill:SetVertexColor(r, g, b, 1) end
    end
    state.fill, state.colorOnly = nil, nil
    return true
end

local function ApplyCastBackground(cast, state)
    local back = cast.Background
    if not NS.Public(back) then return false end
    if not back then
        state.backApplied, state.backPending = nil, nil
        return true
    end
    if not Writable(back) then return false end
    local path, jundies, style = state.back, state.darkBack, state.backStyle
    if path then
        if not SetAsset(back, path) then return false end
        back:SetTexCoord(0, 1, 0, 1)
        if style then
            back:SetVertexColor(style.backgroundR, style.backgroundG, style.backgroundB, style.backgroundA)
        elseif jundies then
            back:SetVertexColor(0, 0, 0, .5)
        else
            back:SetVertexColor(.16, .16, .16, 1)
        end
    elseif style then
        back:SetVertexColor(1, 1, 1, 1)
        back:SetColorTexture(style.backgroundR, style.backgroundG, style.backgroundB, style.backgroundA)
    else
        local classic = cast.classicStyleCastBar
        if not NS.Public(classic) then return false end
        back:SetVertexColor(1, 1, 1, 1)
        if classic then
            back:SetColorTexture(0, 0, 0, .5)
        else
            back:SetAtlas(CAST_BACKGROUND)
        end
    end
    state.backApplied, state.backPending = (path or style) and true or nil, nil
    return true
end

-- The client passes the castbar itself to its OnShow script, never a secret.
local function OnCastBackgroundShown(cast)
    local state = castStates[cast]
    local uf = state and state.owner
    if not uf or not state.backPending or not painted[uf] then return end
    if Writable(cast) then
        local visible = cast:IsVisible()
        if NS.Public(visible) and visible == false then return end
        if ApplyCastBackground(cast, state) then return end
    end
    if painted[uf] and state.owner == uf then
        painted[uf] = 0
        Defer(uf, false)
    end
end

local function UpdateCastBackground(cast, state, path, dark, style, reset)
    local changed = state.back ~= path or state.darkBack ~= dark or state.backStyle ~= style
    state.back, state.darkBack, state.backStyle = path, dark, style
    if not (path or style) then
        state.backPending = nil
        return not state.backApplied or ApplyCastBackground(cast, state)
    end
    if not (changed or reset or state.backPending) then return true end
    state.backPending = true
    local visible = cast:IsVisible()
    if not NS.Public(visible) or visible then return ApplyCastBackground(cast, state) end
    local protected = cast:IsProtected()
    if not NS.Public(protected) or protected then return ApplyCastBackground(cast, state) end
    if not backgroundHooks[cast] then
        cast:HookScript("OnShow", OnCastBackgroundShown)
        backgroundHooks[cast] = true
    end
    return true
end

-- look: the plate type's look, or nil to give the castbar back to Blizzard.
local function ApplyCast(uf, cast, reset, look, deferSpark)
    if not NS.Public(cast) then return false end
    local state = castStates[cast]
    local useFill, castBack, style, dark
    if look then useFill, castBack, style, dark = look.castFill, look.castBack, look.style, look.castBack and look.dark end
    if not cast or not state and not (useFill or castBack or style) then return true end
    local slanted = style and style.slanted == true
    if state then state.enabled, state.slanted, state.look = useFill ~= nil, slanted, look end
    if not Writable(cast) then return false end
    if not state then
        state = spareCast[cast]
        if state then spareCast[cast] = nil else state = {} end
        castStates[cast] = state
    end
    state.enabled, state.slanted, state.look = useFill ~= nil, slanted, look
    local complete, known = true, not (castBack or state.backApplied or style and style.backgroundR ~= nil)
    if (useFill or slanted) and not castHooks[cast] then
        hooksecurefunc(cast, "UpdateBarFillTexture", AfterCastFill)
        hooksecurefunc(cast, "SetColorFill", AfterCastColorFill)
        hooksecurefunc(cast, "PlayInterruptAnims", AfterInterrupt)
        hooksecurefunc(cast, "PlayFinishAnim", AfterFinish)
        cast:HookScript("OnEvent", AfterCastEvent)
        hooksecurefunc(cast, "SetStatusBarTexture", AfterTextureSet)
        castHooks[cast], known = true, nil
    end
    state.owner = uf
    if castHooks[cast] then
        if useFill and (state.colorOnly or state.fill ~= useFill or state.colorRevision ~= look.revision) then
            local shown = cast:IsShown()
            if NS.Public(shown) and shown then
                if not state.colorOnly and state.fill == useFill then
                    complete, known = RecolorCastFill(cast, state), nil
                else
                    complete, known = PaintCastFill(cast, state), nil
                end
            end
        elseif not useFill and (state.fill or state.colorOnly) then
            complete, known = RestoreCastFill(cast, state), nil
        end
    end
    local backgroundStyle = style and style.backgroundR ~= nil and style or nil
    if not UpdateCastBackground(cast, state, castBack, dark, backgroundStyle, reset) then complete = false end
    if style or state.style then
        local appearance = private.CastAppearance
        if appearance then
            if style then
                if not appearance.Apply(cast, style, reset, deferSpark and not state.style, known) then complete = false end
            elseif not appearance.Restore(cast, known) then
                complete = false
            end
        end
        local textStyle = private.CastTextStyle
        if textStyle then
            if style and (style.shortenName or style.showPushback) then
                state.textStyle = true
                if not textStyle.Apply(cast, style, reset) then complete = false end
            elseif state.textStyle then
                if textStyle.Restore(cast) then state.textStyle = nil else complete = false end
            end
        end
        local glowStyle = private.CastGlowStyle
        if glowStyle then
            if style and style.glow == true then
                state.glowStyle = true
                if not glowStyle.Apply(cast, style, reset) then complete = false end
            elseif state.glowStyle then
                if glowStyle.Restore(cast) then state.glowStyle = nil else complete = false end
            end
        end
        state.style = style or not complete and state.style or nil
    end
    if not (useFill or state.fill or state.colorOnly or state.back or state.backStyle or state.backApplied or state.style) then
        castStates[cast] = nil
        -- Nothing of the finished cycle (owner, cast kind, interrupt) may reach the next plate.
        for key in next, state do state[key] = nil end
        spareCast[cast] = state
    end
    return complete
end

local function Resolve(previousKey, previousPath, key)
    if not key or key == "" then return end
    if key == previousKey and previousPath then return previousPath end
    return NS.ResolveTexture(key)
end

local function SetCastRGB(color, r, g, b)
    if color[1] == r and color[2] == g and color[3] == b then return false end
    color[1], color[2], color[3] = r, g, b
    return true
end

local function ReadCastColors(look)
    local r, g, b, nr, ng, nb = NS.NameplateStyle.CastFillColors(look.colorOverride, look.lockedOverride)
    local style, colors = look.style, look.colors
    local normal = SetCastRGB(colors.standard, r, g, b)
    local locked = SetCastRGB(colors.uninterruptable, nr, ng, nb)
    local interrupt = SetCastRGB(colors.interrupted, style and style.interruptR or 1,
        style and style.interruptG or .25, style and style.interruptB or .25)
    if not normal and not locked and not interrupt then return false end
    look.revision = look.revision + 1
    look.object, look.lockedObject = nil, nil
    NewGeneration(look)
    return true
end

-- The cast fill asset and color objects a castbar's look paints on it (nil: the module leaves the castbar alone).
function Textures.CastFill(cast)
    local state = castStates[cast]
    return state and CastAsset(state)
end

function Textures.CastFillColorObjects(cast)
    local state = castStates[cast]
    if state and state.look then return ColorObjects(state.look) end
end

function Textures.RefreshCastColors()
    local changed = false
    for _, scope in ipairs(Kinds.List) do
        local look = looks[scope]
        if look.castFill and ReadCastColors(look) then changed = true end
    end
    if not changed then return end
    for uf in pairs(painted) do Textures.Apply(uf) end
end

local EMPTY = {}

-- Reads what one plate type's plates get from its bar settings and castbar style; true when that changed.
local function ConfigureLook(look, config, style, scope)
    local fillKey, backKey = config.nativeHealthFillTexture, config.nativeHealthBackgroundTexture
    local castKey, castBackKey = config.nativeCastFillTexture, config.nativeCastBackgroundTexture
    local focusKey = config.nativeFocusHealthFillTexture
    local fill = Resolve(look.fillKey, look.fill, fillKey)
    -- A native outline keeps Blizzard's backdrop, which the background texture would replace.
    local back = not Style.UsesNativeOutline(config, Kinds.Side[scope])
        and Resolve(look.backKey, look.back, backKey) or nil
    local castFill = Resolve(look.castKey, look.castFill, castKey)
    local castBack = Resolve(look.castBackKey, look.castBack, castBackKey)
    if style then
        castFill = castFill or style.fill
        castBack = castBack or style.background
    end
    local focus = Resolve(look.focusKey, look.focus, focusKey)
    local dark = config.look == 1 and castBackKey == "Solid" or nil
    local changed = fill ~= look.fill or back ~= look.back or castFill ~= look.castFill or castBack ~= look.castBack
        or focus ~= look.focus or dark ~= look.dark or style ~= look.style
    look.fillKey, look.backKey, look.castKey, look.castBackKey, look.focusKey = fillKey, backKey, castKey, castBackKey, focusKey
    look.fill, look.back, look.castFill, look.castBack, look.focus = fill, back, castFill, castBack, focus
    look.dark, look.style = dark, style
    look.finishLayout = style and style.showSpark ~= false or Slant and Slant.plans[scope].enabled
    look.colorOverride, look.lockedOverride = config.nativeCastFillColor, config.nativeCastLockedColor
    if castFill then ReadCastColors(look) end
    look.base = (fill or back or castFill or castBack or style or Absorbs and Absorbs.used[scope]
        or Slant and Slant.plans[scope].enabled) and true or false
    return changed
end

-- settings, styles: the bar settings and the castbar style of each plate type (Skin.lua Refresh).
function Textures.Configure(settings, styles)
    local hadTextures, absorbChanged = Textures.inUse, Absorbs and Absorbs.Configure(settings)
    local shapeChanged = Slant and Slant.Configure(settings)
    local anyBase, anyFocus = false, false
    for _, scope in ipairs(Kinds.List) do
        local look = looks[scope]
        if ConfigureLook(look, Kinds.Skinned[scope] and settings[scope] or EMPTY, styles[scope], scope) or absorbChanged or shapeChanged then
            NewGeneration(look)
        end
        anyBase, anyFocus = anyBase or look.base, anyFocus or look.focus ~= nil
    end
    Textures.inUse, Textures.focusFill = anyBase or anyFocus, anyFocus
    return hadTextures and not Textures.inUse
end

function Textures.HealthBackground(scope)
    local look = looks[scope]
    return look and look.back
end
function Textures.HasHealthBackground(uf)
    local state = uf and healthStates[uf]
    return state and state.back ~= nil
end
local function FillOf(uf, look)
    if not look then return end
    if uf == Textures.focusUF and look.focus then return look.focus end
    return look.fill
end
function Textures.ScopeHealthFill(scope)
    local look = looks[scope]
    return look and look.fill
end
function Textures.HealthFill(uf)
    return FillOf(uf, looks[PlateScope(uf)])
end

function Textures.SetFocus(uf)
    local previous = Textures.focusUF
    if previous == uf then
        TintFocusVisual(focusHealth, FocusPath(uf))
        return previous
    end
    TintFocusVisual(focusHealth, nil)
    Textures.focusUF = uf
    focusHealth = uf and uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    TintFocusVisual(focusHealth, FocusPath(uf))
    -- A focus change invalidates only these two plates. Keep their other
    -- texture state so applying the new fill cannot rewrite the castbar.
    if previous and painted[previous] then painted[previous] = -1 end
    if uf and painted[uf] then painted[uf] = -1 end
    return previous
end

local function FindFocus()
    local plate = C_NamePlate.GetNamePlateForUnit("focus")
    local current = Writable(plate) and plate.UnitFrame or nil
    if not Writable(current) then current = nil end
    Textures.SetFocus(current)
    local exists = not current and UnitExists("focus")
    findFocus = NS.Public(exists) and exists == true
end

function Textures.PrepareFocus()
    if Textures.focusFill then FindFocus() else Textures.SetFocus(nil) end
end

local function RefreshFocus(module, uf, setRole, paint)
    if not Writable(uf) then return end
    local bars = uf.HealthBarsContainer
    local health = NS.Public(bars) and bars and bars.healthBar
    local unit = NS.Public(health) and health and module.units[health]
    if unit then
        setRole(uf, unit)
        paint(uf)
    elseif Textures.focusFill and (not private.SkinAllowed or private.SkinAllowed(uf)) then
        Textures.Apply(uf)
    end
end

function Textures.RefreshFocus(module, current, setRole, paint)
    local previous = module.focusUF
    local previousTexture = Textures.focusFill and Textures.SetFocus(current)
    local exists = Textures.focusFill and not current and UnitExists("focus")
    findFocus = NS.Public(exists) and exists == true
    RefreshFocus(module, previous, setRole, paint)
    if current ~= previous then RefreshFocus(module, current, setRole, paint) end
    if previousTexture and previousTexture ~= previous and previousTexture ~= current then
        RefreshFocus(module, previousTexture, setRole, paint)
    end
end

function Textures.Paint(uf, paint)
    local finishSpark = Textures.Apply(uf, nil, true)
    paint(uf)
    if finishSpark then Textures.OnLayout(uf, true) end
    if uf ~= Textures.focusUF then return end
    -- The initial presentation pass may have allocated the role texture.
    -- Update it once when the focus nameplate first gets a visual.
    local visual = NS.Public(focusHealth) and visuals[focusHealth]
    local focus = FocusPath(uf)
    if visual and visual.focusFill ~= focus then
        visual.focusFill = focus
        if visual.fillColor then Textures.TintRole(visual, visual.fillColor, focus) end
    end
end

function Textures.PaintAdded(uf, paint)
    if findFocus then FindFocus() end
    Textures.Paint(uf, paint)
end

-- look: the plate type's look, or nil to give the plate back to Blizzard.
local function Apply(uf, reset, look, background, deferSpark)
    local hBars, cBars = uf.HealthBarsContainer, uf.CastBarsContainer
    local health = NS.Public(hBars) and hBars and hBars.healthBar or nil
    local cast = NS.Public(cBars) and cBars and cBars.castBar or nil
    local absorbDone = not Absorbs or Absorbs.Apply(uf, health, look ~= nil, Writable)
    local fill = FillOf(uf, look)
    if fill then
        -- Names-only hides the fill. Background ownership still feeds Selection.
        local namesOnly = private.HealthNameOnly(uf)
        if NS.Public(namesOnly) and namesOnly == true then fill = nil end
    end
    local state = healthStates[uf]
    background = look and background or nil
    local backChanged = reset or (state and state.back or nil) ~= background
    local healthDone = ApplyHealth(uf, health, reset, fill, background)
    -- Attach the shape after the texture and its native slice have been updated.
    local shapeDone = not Slant or Slant.Apply(uf, health, look ~= nil, Writable, backChanged, visuals)
    local castDone
    -- On both clients native name-only mode suppresses the casting bar.
    -- UpdateShowOnlyName updates the child before rebuilding the anchors;
    -- the observed rebuild acquires or releases its skin in the same call.
    local nativeNameOnly = uf.showOnlyName
    if look and not (NS.Public(nativeNameOnly) and nativeNameOnly == true) then
        castDone = ApplyCast(uf, cast, reset, look, deferSpark)
    else
        castDone = ApplyCast(uf, cast)
    end
    return healthDone and castDone and absorbDone and shapeDone
end
local function DrainDeferred()
    if NS.InCombat() or NS.IsCombatLocked() then return end
    if restoreFrame then restoreFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    listening = false
    for uf, restore in pairs(deferred) do
        if restore or not Textures.inUse then
            Textures.Restore(uf)
        else
            local look = looks[PlateScope(uf)]
            Textures.Apply(uf, not look or painted[uf] ~= look.generation)
        end
    end
end
local function FlushDeferred()
    if NS.IsCombatLocked() then return end
    if NS.InCombat() then
        NS.CombatGate.RunOrDefer("nameplates:textures", DrainDeferred)
        return
    end
    DrainDeferred()
end

Defer = function(uf, restore)
    if not (NS.InCombat() or NS.IsCombatLocked()) then return end
    deferred[uf] = restore
    if listening then return end
    if not restoreFrame then
        restoreFrame = CreateFrame("Frame")
        restoreFrame:SetScript("OnEvent", FlushDeferred)
    end
    restoreFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    listening = true
end

-- A region first allocated after the texture lease can owe a mask.
function Textures.RetryShape(uf)
    painted[uf] = 0
    if deferred[uf] ~= true then Defer(uf, false) end
end

function Textures.Apply(uf, reset, paintedWithLayout)
    -- Plate entry points supply a public unit frame. A stable generation
    -- costs a table lookup on presentation events and touches no region.
    local version = painted[uf]
    local look = looks[PlateScope(uf)]
    if look and version == look.generation and not reset and deferred[uf] == nil then return end
    local useTextures = look and (look.base or look.focus and uf == Textures.focusUF)
        and (not private.SkinAllowed or private.SkinAllowed(uf)) or false
    if not useTextures and not version then return end
    if not NS.Public(uf) or not uf or NS.Safety.IsForbidden(uf) then return end
    local background = look and look.back
    if not Accessible(uf) then
        if version then painted[uf] = 0 end
        Defer(uf, false)
        return
    end
    if not version then private.Layout.Observe(uf) end
    painted[uf] = 0
    -- This paint answers the plate's own earlier deferral. One made while it
    -- runs (DeferCast: a cast height the client withheld in combat) is new,
    -- stays with this plate and survives a complete paint. A paint of another
    -- plate inside this one touches only that plate's key.
    local owed = deferred[uf]
    deferred[uf] = nil
    -- Paint owns the final layout boundary of a new lease. Only a Spark that can be sized or a slanted shape waits for it.
    local deferSpark = paintedWithLayout and not version and useTextures and look.finishLayout
    if Apply(uf, reset or version == 0, useTextures and look or nil, background, deferSpark) then
        painted[uf] = useTextures and look.generation or nil
    else
        Defer(uf, false)
        -- Outside combat nothing new is kept: the earlier deferral stands.
        if deferred[uf] == nil then deferred[uf] = owed end
    end
    return deferSpark
end

-- FlushDeferred retries denied cast layouts or paints after combat.
-- Outside combat, the next layout or cast event retries instead.
function Textures.DeferCast(cast)
    if not NS.IsCombatLocked() then return end
    local state = castStates[cast]
    local uf = state and state.owner
    if not uf then return end
    Defer(uf, false)
end

-- The cold-layout handoff (Layout.lua Settle): the plate's geometry is final
-- after a layout pass of the Suite. The styled castbar samples its height once.
function Textures.OnLayout(uf, finishSpark)
    if not NS.Public(uf) or not uf or not painted[uf] then return end
    if Slant then Slant.OnLayout(uf) end
    local cBars = uf.CastBarsContainer
    local cast = NS.Public(cBars) and cBars and cBars.castBar
    local state = NS.Public(cast) and cast and castStates[cast]
    local appearance = private.CastAppearance
    if not state or not state.style or not appearance then return end
    if appearance.OnLayout(cast, finishSpark) == false and finishSpark and painted[uf] then
        painted[uf] = 0
        if deferred[uf] ~= true then Defer(uf, false) end
    end
end

function Textures.Restore(uf, recycled)
    if not NS.Public(uf) or not uf then return end
    if uf == Textures.focusUF then
        Textures.SetFocus(nil)
        findFocus = Textures.focusFill
    end
    if not painted[uf] and deferred[uf] == nil then return end
    painted[uf], deferred[uf] = nil, nil
    if NS.Safety.IsForbidden(uf) then return end
    local state = recycled and healthStates[uf]
    if state then
        -- Both clients replace this asset in UpdateAnchors during acquire.
        -- The background still owes its tint, geometry and texture.
        state.fill = nil
        if not state.back then healthStates[uf], spareHealth[uf] = nil, state end
    end
    if not Accessible(uf) or not Apply(uf) then Defer(uf, true) end
end

function Textures.OnAnchors(uf)
    if painted[uf] then Textures.Apply(uf, true) end
end

local roleRgbCache = {}
function Textures.TintRole(visual, hex, path)
    local fill = visual.fill
    local rgb = roleRgbCache[hex]
    if not rgb then
        local r, g, b = private.Suite.RGB(hex)
        rgb = { r, g, b }
        roleRgbCache[hex] = rgb
    end
    if path then
        if visual.fillPath ~= path then fill:SetTexture(path) end
        fill:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
    else
        if visual.fillPath ~= nil then fill:SetVertexColor(1, 1, 1, 1) end
        fill:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
    end
    visual.fillColor, visual.fillPath = hex, path
end

function Textures.RestoreAll()
    for uf in pairs(painted) do Textures.Restore(uf) end
    for uf, restore in pairs(deferred) do
        if not restore then deferred[uf] = nil end
    end
    if listening and not next(deferred) then
        restoreFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
        listening = false
    end
end
