local _, NS = ...

local forever = (rawget(NS, "Client") or {}).isForever == true
local Surface = {}
NS.Surface = Surface
local OnPainted = function() end
function Surface.SetMotionProvider(callback) OnPainted = callback end
local OnPalettePainted = function() end
function Surface.SetPaletteMotionProvider(callback) OnPalettePainted = callback end

local BlizzardYellow, Theme, Registry = NS.BlizzardYellow, NS.Theme, NS.Registry
local Safety, Geometry = NS.Safety, NS.Geometry
local tonumber, type, unpack, max = tonumber, type, unpack, math.max

-- Blizzard's special highlight must remain on HIGHLIGHT so it renders above
-- the normal button edge. Text safety comes from the outline asset's fully
-- transparent center, not from burying the highlight below other regions.
local BUTTON_HIGHLIGHT_LAYER, BUTTON_HIGHLIGHT_SUBLEVEL = "HIGHLIGHT", 0
-- Full-surface pressed/disabled fills must remain behind Blizzard's ARTWORK
-- labels, ratings and semantic icons. Native button atlases can live on
-- ARTWORK because their centers are transparent; our material fills cannot.
local BUTTON_PUSHED_LAYER, BUTTON_PUSHED_SUBLEVEL = "BACKGROUND", -5
local BUTTON_DISABLED_LAYER, BUTTON_DISABLED_SUBLEVEL = "BACKGROUND", -4

-- The shell material counts as glass below this combined alpha.
local GLASS_COMPOSITING_ALPHA_CUTOFF = 0.94
-- Parent levels searched for an enclosing filled surface.
local MAX_ANCESTOR_DEPTH = 12

local structuralRoles = { shell = true, panel = true, card = true, popup = true }

local ConfigureShape = NS.Geometry.ConfigureShape

local glassFromKey, glassToKey, glassFromTable, glassToTable
local glassFromAlpha, glassToAlpha, glassOpacity, glassResult = nil, nil, nil, false

-- Owned regions are created on the target, so the target must accept them.
local function CanPaint(target, spec)
    return Safety.CanCreateRegions(target, spec and spec.allowImplicitProtected)
end

local function CanRefreshState(state)
    return state ~= nil and Safety.CanCreateRegions(state.target, state.spec and state.spec.allowImplicitProtected)
end

local function AnchorTexture(texture, target, inset, fresh)
    if not fresh then texture:ClearAllPoints() end
    inset = type(inset) == "number" and inset or tonumber(inset) or 0
    texture:SetPoint("TOPLEFT", target, "TOPLEFT", inset, -inset)
    texture:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", -inset, inset)
end

local function SetVertexColor(texture, colorKey, alphaScale)
    local r, g, b, a = Theme.GetColor(colorKey)
    texture:SetVertexColor(r, g, b, a * (alphaScale or 1))
end

local function ResolveFill(material, spec, alphaScale, solidScope)
    local theme, source = NS.DB.theme, material.from
    if spec.resolveFill then
        local r, g, b, a, tr, tg, tb, ta, gradient, direction = spec.resolveFill(spec, alphaScale)
        if r ~= nil then return r, g, b, a, tr, tg, tb, ta, gradient, direction end
        if spec.appearanceToken == "dropdown" then
            source = theme.dropdownColorSource
            alphaScale = (alphaScale or 1) * theme.dropdownOpacity
        end
    end
    local from = Theme.GetColorTable(source)
    local solid = theme.solidSurfaces == true and Theme.IsSolidScope(solidScope)
    local kind = material.opacity
    local opacity = solid and 1 or (kind == "shell" and theme.shellOpacity
        or kind == "control" and theme.controlOpacity or theme.panelOpacity) or Theme.GetMaterialOpacity(material)
    local fillScale = spec.fillAlphaScale
    if fillScale ~= nil then opacity = opacity * (tonumber(fillScale) or 1) end
    if alphaScale ~= nil then opacity = opacity * alphaScale end
    local opaque = spec.opaqueFill == true or (solid and alphaScale == nil)
    local r, g, b, a = from[1], from[2], from[3], solid and source ~= "dropdown" and 1 or from[4]
    local fromA = opaque and 1 or a * opacity
    if theme.gradient ~= true then
        return r, g, b, fromA, r, g, b, fromA, false, theme.gradientDirection or "VERTICAL"
    end
    local to = Theme.GetColorTable(material.to)
    local toA = source == "dropdown" and a or solid and 1 or to[4]
    local strength = theme.gradientStrength or 1
    return r, g, b, fromA,
        r + (to[1] - r) * strength, g + (to[2] - g) * strength, b + (to[3] - b) * strength,
        opaque and 1 or (a + (toA - a) * strength) * opacity,
        true, theme.gradientDirection or "VERTICAL"
end

function Surface.PrepareFill(material, spec)
    return { ResolveFill(material, spec, nil, spec and spec.solidScope or "windows") }
end

local function ApplyFill(texture, material, state, alphaScale, prepared)
    local r, g, b, fromA, toR, toG, toB, toA, shaded, direction
    if prepared then
        r, g, b, fromA, toR, toG, toB, toA, shaded, direction = unpack(prepared)
        material = nil
    else
        local spec = state.spec
        r, g, b, fromA, toR, toG, toB, toA, shaded, direction = ResolveFill(material, spec, alphaScale, state.solidScope)
        if spec.resolveFill then material = spec.appearanceToken == "dropdown" and "dropdown" or nil end
    end
    if shaded or state.gradientFrom then
        texture:SetVertexColor(1, 1, 1, 1)
        -- Replace the previous per-corner colors even when the shade is turned off.
        local reuse = Theme.ReuseColor
        state.gradientFrom = reuse(state.gradientFrom, r, g, b, fromA, material, 1)
        local finish = state.gradientFrom
        if shaded then
            state.gradientTo = reuse(state.gradientTo, toR, toG, toB, toA, material, 2)
            finish = state.gradientTo
        end
        texture:SetGradient(direction, state.gradientFrom, finish)
    else
        texture:SetVertexColor(r, g, b, fromA)
    end
    return r, g, b, fromA, toR, toG, toB, toA, direction
end

Surface.PaintFill = ApplyFill

local function RoleForState(state)
    if state.active and state.spec.activeRole then return state.spec.activeRole end
    return state.spec.role or "panel"
end

local function IsStructural(state)
    if state.kind == "button" or state.spec.listItem == true then return false end
    return structuralRoles[RoleForState(state)] == true
end

local function RefreshDepth(state, geometry, material, suppressFill)
    if state.preparedShell then state.preparedDepth = nil end
    if state.kind == "button" or state.spec.listItem == true or state.spec.fillVisible == false
        or state.spec.depth == false or suppressFill or not IsStructural(state) or not geometry.hoverEdge
        or geometry.border == 0 and state.spec.appearanceToken == "dropdown" then
        if state.depth then state.depth:Hide() end
        return
    end
    local db = NS.DB
    local rawAmount = db and db.theme and db.theme.materialDepth
    if rawAmount == nil then rawAmount = NS.Defaults.theme.materialDepth end
    local amount = type(rawAmount) == "number" and rawAmount or tonumber(rawAmount) or 0
    if amount <= 0 then
        if state.depth then state.depth:Hide() end
        return
    end
    if not state.depth then
        state.depth = state.target:CreateTexture(nil, "BACKGROUND", nil, -6)
        AnchorTexture(state.depth, state.target, (tonumber(state.spec.inset) or 0) + 1)
    end
    ConfigureShape(state.depth, geometry.hoverEdge, geometry)
    SetVertexColor(state.depth, "background", amount * Theme.GetMaterialOpacity(material, state.solidScope))
    if state.preparedShell then
        state.preparedDepth = state.visible ~= false
        state.depth:Hide()
    elseif state.visible == false then
        state.depth:Hide()
    else
        state.depth:Show()
    end
end

function Surface.UsesGlassCompositing(solidScope)
    -- Looks and color palettes are independently selectable. Resolve the
    -- actual shell material instead of coupling compositing to either name:
    -- a Glass look with another palette and an opaque look with a translucent
    -- palette must both retain the same single-base-fill behavior.
    if Theme.IsSolidScope(solidScope) then return false end
    local db = NS.DB
    local theme = db and db.theme
    if theme and glassFromTable then
        local colors = theme.colors
        local opacity = theme.shellOpacity
        if colors and colors[glassFromKey] == glassFromTable and colors[glassToKey] == glassToTable
            and glassFromTable[4] == glassFromAlpha and glassToTable[4] == glassToAlpha
            and opacity == glassOpacity then
            return glassResult
        end
    end
    local material = Theme.GetMaterial("shell")
    if type(material) ~= "table" then return false end
    local from = Theme.GetColorTable(material.from)
    local to = Theme.GetColorTable(material.to)
    local fromAlpha = type(from) == "table" and tonumber(from[4]) or nil
    local toAlpha = type(to) == "table" and tonumber(to[4]) or nil
    local opacity = tonumber(Theme.GetMaterialOpacity(material))
    if not fromAlpha or not toAlpha or not opacity then return false end
    local result = max(fromAlpha, toAlpha) * opacity < GLASS_COMPOSITING_ALPHA_CUTOFF
    if theme and material.opacity == "shell"
        and not NS.MicroColorSources[material.from] and not NS.MicroColorSources[material.to]
        and theme.colors and theme.colors[material.from] == from and theme.colors[material.to] == to
        and theme.shellOpacity == opacity then
        glassFromKey, glassToKey = material.from, material.to
        glassFromTable, glassToTable = from, to
        glassFromAlpha, glassToAlpha = from[4], to[4]
        glassOpacity, glassResult = opacity, result
    end
    return result
end

local function HasFilledStructuralSurfaceAncestor(state)
    local current = state.target
    for _ = 1, MAX_ANCESTOR_DEPTH do
        -- A secret parent is not a public registry key.
        current = Safety.Read(current, "GetParent")
        if not current then return false end
        local ancestor = Registry.GetSurface(current)
        -- A flattened ancestor already has another filled ancestor. Thus the
        -- first visible structural fill establishes the same composited base.
        if ancestor and not ancestor.preparedShell and ancestor.visible ~= false and ancestor.spec.fillVisible ~= false and IsStructural(ancestor) then
            return true
        end
    end
    return false
end

local function IsPaintCurrent(state)
    return not state.stale and state.paintGeneration == state.tokens.paint
        and (not NS.DB.theme.solidSurfaces or state.solidScope == NS.ResolveSolidScope(state.target, state.spec))
        and (state.filledGlassAncestor == nil or state.filledGlassAncestor == HasFilledStructuralSurfaceAncestor(state))
end

local function AddToken(tokens, key)
    if not key then return end
    for index = 1, #tokens do
        if tokens[index] == key then return end
    end
    tokens[#tokens + 1] = key
end

local function AddMaterialTokens(tokens, role)
    local material = Theme.GetMaterial(role)
    AddToken(tokens, material.from)
    AddToken(tokens, material.to)
    AddToken(tokens, material.border)
end

-- Token sets depend only on static material names and surface flags; share
-- fixed token lists and one paint generation per material signature.
local sharedTokensByRole = {}

local function SurfaceTokens(state)
    local spec = state.spec
    local role = spec.role or "panel"
    local activeKey = spec.activeRole or false
    local appearanceKey = spec.appearanceToken or false
    local isButton = state.kind == "button"
    local hasHover = not isButton and state.hoverOverlay ~= nil
    local hasDepth = IsStructural(state)
    local flags = (spec.selectionEdge and 1 or 0) + (isButton and 2 or 0)
        + (hasHover and 4 or 0) + (hasDepth and 8 or 0) + (spec.resolveFill and 16 or 0)
    local byActive = sharedTokensByRole[role]
    if not byActive then
        byActive = {}
        sharedTokensByRole[role] = byActive
    end
    local byAppearance = byActive[activeKey]
    if not byAppearance then
        byAppearance = {}
        byActive[activeKey] = byAppearance
    end
    local byFlags = byAppearance[appearanceKey]
    if not byFlags then
        byFlags = {}
        byAppearance[appearanceKey] = byFlags
    end
    local tokens = byFlags[flags]
    if not tokens then
        tokens = { customFill = spec.resolveFill ~= nil }
        AddMaterialTokens(tokens, role)
        if appearanceKey then AddToken(tokens, appearanceKey) end
        if activeKey then AddMaterialTokens(tokens, activeKey) end
        if spec.selectionEdge then AddToken(tokens, "title") end
        if isButton then
            AddToken(tokens, "hover")
            AddToken(tokens, "pressed")
            AddToken(tokens, "ink")
        elseif hasHover then
            AddToken(tokens, "hover")
        end
        if hasDepth then AddToken(tokens, "background") end
        byFlags[flags] = tokens
    end
    state.tokens = tokens
    return tokens
end

local controlOpacityMaterial = { opacity = "control" }

-- Hover asset and alpha scale for the configured hover style.
local function HoverStyle(geometry, scale)
    local db = NS.DB
    local theme = db and db.theme or NS.Defaults.theme
    local hoverStyle = theme.hoverStyle or NS.Defaults.theme.hoverStyle
    local asset = geometry.fill
    local intensity = theme.hoverIntensity
    scale = scale * (type(intensity) == "number" and intensity or tonumber(intensity) or 1)
    if hoverStyle == "outline" then
        asset = geometry.hoverEdge
    elseif hoverStyle == "softFill" then
        scale = scale * 0.28
    elseif hoverStyle == "off" then
        scale = 0
    end
    return asset, scale
end
Surface.HoverStyle = HoverStyle

local function RefreshButtonState(state, geometry)
    local forceShape = state.spec.ownedArt ~= true
    local visible = state.visible ~= false
    if not forceShape and state.btnPaintGen == state.tokens.paint
        and state.btnPaintVis == visible and state.btnPaintGeo == geometry then
        return
    end
    local visibleScale = not visible and 0 or Theme.GetMaterialOpacity(controlOpacityMaterial)
    local hoverAsset, hoverScale = HoverStyle(geometry, visibleScale)
    -- Blizzard can rewrite textures installed in native button slots.
    -- Callers declaring ownedArt build and retain their own button slots.
    ConfigureShape(state.highlight, hoverAsset, geometry, forceShape)
    ConfigureShape(state.pushed, geometry.fill, geometry, forceShape)
    ConfigureShape(state.disabled, geometry.fill, geometry, forceShape)
    local hover = Theme.GetColorTable("hover")
    state.highlightAlpha = hover[4] * hoverScale
    state.highlight:SetVertexColor(hover[1], hover[2], hover[3], state.highlightAlpha)
    local pressed = Theme.GetColorTable("pressed")
    state.pushed:SetVertexColor(pressed[1], pressed[2], pressed[3], pressed[4] * visibleScale)
    local disabled = Theme.GetColorTable("ink")
    -- PanelTemplates_SelectTab disables the selected button. Its selection
    -- material already supplies the contrast. A locked tab remains tinted.
    local dim = state.spec.panelTab and state.active and 0 or 0.62
    state.disabled:SetVertexColor(disabled[1], disabled[2], disabled[3], disabled[4] * (dim * visibleScale))
    state.btnPaintGen, state.btnPaintVis, state.btnPaintGeo = state.tokens.paint, visible, geometry
end

local function RefreshInteractiveHover(state, geometry)
    local overlay = state.hoverOverlay
    if not overlay then return end
    if state.kind == "button" then overlay:Hide() return end
    local asset, scale = HoverStyle(geometry, Theme.GetMaterialOpacity(controlOpacityMaterial))
    ConfigureShape(overlay, asset, geometry)
    SetVertexColor(overlay, "hover", scale)
    state.hoverEnabled = scale > 0
    if state.visible and state.hovered and state.hoverEnabled then overlay:Show() else overlay:Hide() end
end
Surface.RefreshInteractiveHover = RefreshInteractiveHover

-- Shared by every interactive surface; the state comes from the Registry.
local function OnHoverEnter(button)
    local state = NS.Registry.GetSurface(button)
    if not state or not state.hoverOverlay then return end
    state.hovered = true
    if state.visible and state.hoverEnabled and state.kind ~= "button" then
        state.hoverOverlay:Show()
    end
end

local function OnHoverLeave(button)
    local state = NS.Registry.GetSurface(button)
    if not state or not state.hoverOverlay then return end
    state.hovered = false
    state.hoverOverlay:Hide()
end

-- HookScript cannot be undone, so each button is hooked at most once.
local hoverHooked = setmetatable({}, { __mode = "k" })

local function EnsureInteractiveHover(target, state)
    if state.spec.interactive == false then return end
    local role = state.spec.role
    local interactive = state.spec.interactive or state.spec.listItem
        or role == "button" or role == "navigation"
    if not interactive or state.hoverOverlay or state.kind == "button"
        or type(target.HookScript) ~= "function"
        or NS.Safety.Read(target, "GetObjectType") ~= "Button"
        or not CanPaint(target) or NS.Safety.IsNativeAction(target) then
        return
    end
    local overlay = target:CreateTexture(nil, BUTTON_HIGHLIGHT_LAYER, nil, BUTTON_HIGHLIGHT_SUBLEVEL)
    AnchorTexture(overlay, target, state.spec.inset, true)
    overlay:Hide()
    state.hoverOverlay = overlay
    if not hoverHooked[target] then
        hoverHooked[target] = true
        target:HookScript("OnEnter", OnHoverEnter)
        target:HookScript("OnLeave", OnHoverLeave)
    end
end

-- Tabs mirror Blizzard's own selection. A false IsSelected() result leaves
-- the requested state in place; only the isSelected field can clear it.
local function ReadNativeSelected(target)
    local selected = target.isSelected
    if not NS.Safety.Public(selected) then return end
    if selected == nil then selected = NS.Safety.Read(target, "IsSelected") or nil end
    return selected
end

-- A selected tab uses its own contrast even with decorative borders off.
function Surface.GetEdgePaint(state, material)
    if state.active and state.spec.selectionEdge then return "title", 0.86 end
    return material.border, NS.Theme.GetBorderOpacity()
end

-- Fill, edge and depth visibility after a paint; a prepared shell records it.
local function ShowLayers(state, edgeAsset, hideFill)
    if state.preparedShell then
        state.preparedEdge = state.visible ~= false and edgeAsset or nil
        state.preparedFill = state.visible ~= false and state.spec.fillVisible ~= false and not hideFill
        state.fill:Hide()
    elseif state.visible == false then
        state.fill:Hide()
        state.edge:Hide()
        if state.depth then state.depth:Hide() end
    elseif state.spec.fillVisible == false or hideFill then
        -- Dense Blizzard lists should read as one continuous panel, not a
        -- stack of boxed cards. Keep the normal row transparent; button
        -- highlight/pushed textures and an explicit active state still supply
        -- interaction and selection feedback.
        state.fill:Hide()
    else
        state.fill:Show()
    end
end

-- Only SetActive/SetVisible can reuse their immediately preceding guard.
local function RefreshState(state, checked, keepButtonPaint)
    if not checked and not CanRefreshState(state) then return false end
    if state.syncNativeSelected then
        local selected = ReadNativeSelected(state.target)
        if selected ~= nil then
            state.active = selected == true
        end
    end
    local spec, kind = state.spec, state.kind
    -- A panel can change ancestors between paints. Only mixed scopes need a fresh walk.
    if kind == "button" or spec.listItem then
        state.solidScope = NS.DB.theme.solidSurfaces and NS.ResolveSolidScope(state.target, spec) or spec.solidScope
    elseif not state.solidScope or (NS.DB.theme.solidSurfaces and not Theme.IsAllSolidSurfaces()) then
        state.solidScope = NS.ResolveSolidScope(state.target, spec)
    end
    local geometry = Geometry.Resolve(spec)
    state.geometry = geometry
    local role = state.active and spec.activeRole or spec.role or "panel"
    local material = Theme.GetMaterial(role)
    local hideIdleListFill = spec.listItem == true and state.active ~= true
    -- Square chrome at a window's edge (a title band) would cut into rounded corners.
    local hideSquareChrome = spec.hideWhenRounded == true and geometry.roundWindows
    local filledGlassAncestor
    local flattens = spec.keepGlassFill == false or (spec.keepGlassFill == nil and role == "panel")
    if flattens and spec.listItem ~= true and Surface.UsesGlassCompositing(state.solidScope) then
        filledGlassAncestor = HasFilledStructuralSurfaceAncestor(state)
    end
    local suppressNestedGlassFill = filledGlassAncestor
    local tintLayer = suppressNestedGlassFill and forever
        and spec.keepGlassFill ~= false and not spec.opaqueFill
    if tintLayer then suppressNestedGlassFill = false end
    ConfigureShape(state.fill, geometry.fill, geometry)
    local f1, f2, f3, f4, t1, t2, t3, t4, dir = ApplyFill(state.fill, material, state, tintLayer and 0.32 or nil)
    local edgeAsset = geometry.edge
    if state.active and (spec.activeEdge or spec.selectionEdge) or not edgeAsset and spec.forceEdge then edgeAsset = geometry.hoverEdge end
    local e1, e2, e3, e4
    if edgeAsset then
        ConfigureShape(state.edge, edgeAsset, geometry)
        local color, opacity = Surface.GetEdgePaint(state, material)
        local edge = Theme.GetColorTable(color)
        e1, e2, e3, e4 = edge[1], edge[2], edge[3], edge[4] * opacity
        state.edge:SetVertexColor(e1, e2, e3, e4)
        if state.preparedShell then state.edge:Hide() elseif state.visible ~= false then state.edge:Show() end
    elseif state.visible ~= false or state.preparedShell then
        state.edge:Hide()
    end

    RefreshDepth(state, geometry, material, suppressNestedGlassFill or tintLayer or hideSquareChrome)
    if kind == "button" and not keepButtonPaint then RefreshButtonState(state, geometry) end
    if state.hoverOverlay then RefreshInteractiveHover(state, geometry) end
    ShowLayers(state, edgeAsset, hideIdleListFill or suppressNestedGlassFill or hideSquareChrome)
    local windowArt = Geometry.WindowArtwork(state)
    if windowArt or state.pattern or spec.appearanceToken == "dropdown" and NS.DB.theme.dropdownTexture ~= ""
        or NS.DB.theme.solidSurfaces and NS.DB.theme.solidTexture ~= "" then
        Geometry.PaintPattern(state, material, IsStructural(state), windowArt)
    end
    state.filledGlassAncestor = filledGlassAncestor -- nil is independent, false must notice a later parent.
    local overlay = state.hoverOverlay
    OnPainted(state)
    if not overlay and state.hoverOverlay and state.kind ~= "button" then
        Registry.RegisterSurface(state.target, state, SurfaceTokens(state), true)
    end
    state.paintGeneration, state.stale = state.tokens.paint, nil
    OnPalettePainted(state, material, f1, f2, f3, f4, t1, t2, t3, t4, dir, e1, e2, e3, e4)
    local observers = Registry.surfaceObservers
    if observers then
        local root = spec.parentShell and Safety.Read(state.target, "GetParent") or state.target
        if observers[root] then observers[root](state, root) end
    end
    return true
end

-- deferRefresh: the caller (SkinOwnedButton) registers and paints the
-- surface itself once it is a button, so neither happens here.
local function AttachNow(target, spec, deferRefresh, prepareShell)
    local state = NS.Registry.GetSurface(target)
    -- An ownedArt control has no Blizzard-gold text (PublicAPI.lua).
    if not (spec or state and state.spec or {}).ownedArt then BlizzardYellow.TrackFrame(target) end
    if state then
        if state.preparedShell then
            state.preparedShell, state.preparedFill, state.preparedEdge, state.preparedDepth = nil, nil, nil, nil
        end
        state.spec, state.solidScope = spec or state.spec, nil
        if state.pendingVisible then
            NS.CombatGate.Cancel(state.pendingVisible)
            state.pendingVisible = nil
        end
        state.visible = true
        if not deferRefresh and state.kind ~= "button" then EnsureInteractiveHover(target, state) end
        if state.inset ~= state.spec.inset then
            state.inset = state.spec.inset
            AnchorTexture(state.fill, target, state.inset)
            AnchorTexture(state.edge, target, state.inset)
            if state.hoverOverlay then AnchorTexture(state.hoverOverlay, target, state.inset) end
        end
        if not deferRefresh then
            Registry.RegisterSurface(target, state, SurfaceTokens(state), true)
            state.refresh(state, true)
        end
        return state
    end

    local fill = target:CreateTexture(nil, "BACKGROUND", nil, -7)
    local edge = target:CreateTexture(nil, "BORDER", nil, 7)
    AnchorTexture(fill, target, spec and spec.inset, true)
    AnchorTexture(edge, target, spec and spec.inset, true)

    state = {
        target = target, spec = spec or {}, inset = spec and spec.inset,
        fill = fill, edge = edge, visible = true, refresh = RefreshState, preparedShell = prepareShell,
    }
    if not deferRefresh then
        EnsureInteractiveHover(target, state)
        Registry.RegisterSurface(target, state, SurfaceTokens(state), true)
        state.refresh(state, true)
    end
    return state
end

-- A spec is caller-owned and read-only here. Surface never writes to a spec.
-- Refresh reads it again. After changing a shared spec in place, WindowActionSkin
-- and ControlSkin must immediately reattach every surface that uses it.
function Surface.Attach(target, spec, checked)
    if not target then
        return nil, "invalid target"
    end
    if not checked and not CanPaint(target, spec) then
        return nil, "protected target"
    end
    if not NS.Safety.ReadableMethod(target, "CreateTexture") then return nil, "invalid target" end
    -- CanPaint rejects protected targets in combat. Unprotected cosmetics
    -- must also paint on a window's first combat opening.
    return AttachNow(target, spec)
end

-- Attach for hooks that run per row initialization or per native update
-- (scrolling lists, stat and slot updates): a surface that shows this exact
-- spec, visible and painted for the current generation, is left alone.
-- Callers that rewrite a spec table in place call Attach instead.
function Surface.Ensure(target, spec, prepareShell, refreshText)
    local state = target and NS.Registry.GetSurface(target)
    if prepareShell then
        -- Never hide an already-adopted surface. Only this root's first cold
        -- material is prepared, and a refresh cannot show its layers yet.
        if state then return state.preparedShell and state.spec == spec and state or nil end
        if not target or NS.IsCombatLocked() or not CanPaint(target, spec) or type(target.CreateTexture) ~= "function" then return end
        return AttachNow(target, spec, false, true)
    end
    if state and state.spec == spec and state.visible ~= false and not state.syncNativeSelected
        and not state.pendingVisible and IsPaintCurrent(state)
        and (not NS.IsCombatLocked() or CanRefreshState(state)) then
        if refreshText and not spec.ownedArt then BlizzardYellow.TrackFrame(target) end
        if state.preparedShell then
            if not CanPaint(target, spec) then return end
            state.preparedShell = nil
            if state.preparedFill then state.fill:Show() end
            if state.preparedFill and state.patternActive then state.pattern:Show() end
            if state.preparedEdge then state.edge:Show() end
            if state.preparedDepth then state.depth:Show() end
            state.preparedFill, state.preparedEdge, state.preparedDepth = nil, nil, nil
        end
        return state
    end
    return Surface.Attach(target, spec)
end

-- A native tab hook has just supplied the live selection. Other callers
-- cannot bypass a button that still needs a native selection read.
function Surface.IsWarm(target, spec, active, nativeTab)
    local state = Registry.GetSurface(target)
    return state ~= nil and state.kind == "button" and state.spec == spec and state.visible == true
        and state.filledGlassAncestor == nil and IsPaintCurrent(state) and (state.active == true) == active
        and (nativeTab or not state.syncNativeSelected) and not state.pendingVisible and not state.pendingActive
end

local function AddButtonStateTextures(button, state)
    if state.kind == "button" then
        return
    end
    state.kind = "button"
    state.highlight = button:CreateTexture(nil, BUTTON_HIGHLIGHT_LAYER, nil, BUTTON_HIGHLIGHT_SUBLEVEL)
    state.pushed = button:CreateTexture(nil, BUTTON_PUSHED_LAYER, nil, BUTTON_PUSHED_SUBLEVEL)
    state.disabled = button:CreateTexture(nil, BUTTON_DISABLED_LAYER, nil, BUTTON_DISABLED_SUBLEVEL)
    AnchorTexture(state.highlight, button, state.spec.inset, true)
    AnchorTexture(state.pushed, button, state.spec.inset, true)
    AnchorTexture(state.disabled, button, state.spec.inset, true)
    button:SetHighlightTexture(state.highlight, "BLEND")
    state.highlight:SetDrawLayer(BUTTON_HIGHLIGHT_LAYER, BUTTON_HIGHLIGHT_SUBLEVEL)
    state.pushed:SetDrawLayer(BUTTON_PUSHED_LAYER, BUTTON_PUSHED_SUBLEVEL)
    state.disabled:SetDrawLayer(BUTTON_DISABLED_LAYER, BUTTON_DISABLED_SUBLEVEL)
    button:SetPushedTexture(state.pushed)
    if button.SetDisabledTexture then
        button:SetDisabledTexture(state.disabled)
    end
end

local function SupportsButtonStateTextures(button)
    return type(button.CreateTexture) == "function"
        and type(button.SetHighlightTexture) == "function"
        and type(button.SetPushedTexture) == "function"
end

local function RepairLayer(texture, layer, sublevel)
    if not texture then return end
    local current, order = NS.Safety.Call(texture, "GetDrawLayer")
    if NS.Safety.Public(current) and NS.Safety.Public(order) and current == layer and order == sublevel then return end
    texture:SetDrawLayer(layer, sublevel)
end

-- Rebinding on a native tab can change the layer of just one owned texture.
function Surface.RepairOwnedTabLayers(state)
    RepairLayer(state.highlight, BUTTON_HIGHLIGHT_LAYER, BUTTON_HIGHLIGHT_SUBLEVEL)
    RepairLayer(state.pushed, BUTTON_PUSHED_LAYER, BUTTON_PUSHED_SUBLEVEL)
    RepairLayer(state.disabled, BUTTON_DISABLED_LAYER, BUTTON_DISABLED_SUBLEVEL)
end

function Surface.EnsureOwnedButtonHighlightLayer(button)
    local state = NS.Registry.GetSurface(button)
    if not state or state.kind ~= "button" or not state.highlight then
        return false
    end
    state.highlight:SetDrawLayer(BUTTON_HIGHLIGHT_LAYER, BUTTON_HIGHLIGHT_SUBLEVEL)
    if state.pushed then
        state.pushed:SetDrawLayer(BUTTON_PUSHED_LAYER, BUTTON_PUSHED_SUBLEVEL)
    end
    if state.disabled then
        state.disabled:SetDrawLayer(BUTTON_DISABLED_LAYER, BUTTON_DISABLED_SUBLEVEL)
    end
    return true
end

-- ControlSkin supplies the final selection state before painting, instead of
-- repainting once for attach, again for active, and again for visibility.
-- Existing two-argument callers retain their current selection/sync behavior.
local function SetButtonPresentation(state, active, syncNativeSelected)
    if active ~= nil then
        if state.pendingActive then
            NS.CombatGate.Cancel(state.pendingActive)
            state.pendingActive = nil
        end
        state.active = active == true
    end
    if syncNativeSelected ~= nil then state.syncNativeSelected = syncNativeSelected == true end
end

function Surface.SkinOwnedButton(button, spec, active, syncNativeSelected, nativeSelection, checked)
    if not button then return nil, "invalid button" end
    if not checked and not CanPaint(button, spec) then return nil, "protected button" end
    if not SupportsButtonStateTextures(button) then return nil, "invalid button" end
    spec = spec or {}
    local state = NS.Registry.GetSurface(button)
    if state and state.kind == "button" then
        if not spec.ownedArt then BlizzardYellow.TrackFrame(button) end
        -- TabSystemMixin broadcasts selection to every sibling. Only the marked
        -- PlayerSpells tabs reuse material here; ControlSkin still repairs live art.
        if nativeSelection and state.spec == spec and state.active == active and state.visible
            and IsPaintCurrent(state) and state.syncNativeSelected == syncNativeSelected
            and not state.pendingVisible and not state.pendingActive then
            local selected = button.isSelected
            if NS.Safety.Public(selected) and selected == active then return state end
        end
        state.spec = spec
        if state.pendingVisible then
            NS.CombatGate.Cancel(state.pendingVisible)
            state.pendingVisible = nil
        end
        state.visible = true
    else
        state = AttachNow(button, spec, true)
        AddButtonStateTextures(button, state)
    end
    SetButtonPresentation(state, active, syncNativeSelected)
    Registry.RegisterSurface(button, state, SurfaceTokens(state), true)
    state.refresh(state, true)
    return state
end

-- Public selection changes repaint even if already selected. Only warm fixed buttons
-- can reuse all three state textures. Deferred paints must check again.
function Surface.SetActive(target, active, repaint, keepButtonPaint)
    local state = Registry.GetSurface(target)
    if not state then
        return false
    end
    local spec = state.spec
    if not Safety.CanCreateRegions(state.target, spec and spec.allowImplicitProtected) then
        if not NS.IsCombatLocked() then return false, "protected" end
        local key = "surface-active:" .. tostring(target)
        state.pendingActive = key
        local _, reason = NS.CombatGate.RunOrDefer(key, function()
            state.pendingActive = nil
            Surface.SetActive(target, active, repaint)
        end)
        return false, reason
    end
    if state.pendingActive then
        NS.CombatGate.Cancel(state.pendingActive)
        state.pendingActive = nil
    end
    active = active == true
    -- Selection hooks run per row initialization and per native refresh: a
    -- surface that shows this state, painted for the current generation,
    -- is left alone (Surface.Ensure's rule).
    if not repaint and state.active == active and IsPaintCurrent(state)
        and state.visible ~= false and not state.syncNativeSelected then
        return true
    end
    state.active = active
    state.refresh(state, true, keepButtonPaint)
    return true
end

function Surface.SetVisible(target, visible)
    local state = Registry.GetSurface(target)
    if not state then
        return false
    end
    if not Safety.CanCreateRegions(state.target, state.spec and state.spec.allowImplicitProtected) then
        if not NS.IsCombatLocked() then return false, "protected" end
        local key = "surface-visible:" .. tostring(target)
        state.pendingVisible = key
        local _, reason = NS.CombatGate.RunOrDefer(key, function()
            state.pendingVisible = nil
            Surface.SetVisible(target, visible)
        end)
        return false, reason
    end
    if state.pendingVisible then
        NS.CombatGate.Cancel(state.pendingVisible)
        state.pendingVisible = nil
    end
    -- Repeated public reconciliation often requests the visibility that the
    -- preceding paint already established. Explicit Refresh/Attach still
    -- repair native resets and in-place spec changes.
    if state.visible == (visible == true) and IsPaintCurrent(state)
        and not state.syncNativeSelected then return true end
    state.visible = visible == true
    state.refresh(state, true)
    return true
end

function Surface.SetNativeStateSync(target, enabled)
    local state = NS.Registry.GetSurface(target)
    if not state then
        return false
    end
    state.syncNativeSelected = enabled == true
    return true
end

function Surface.Refresh(target)
    local state = NS.Registry.GetSurface(target)
    if state and (not NS.IsCombatLocked() or CanRefreshState(state)) then
        state.refresh(state)
        return true
    end
    return false
end

-- Override the owned visible edge until the next repaint. Passing no color restores the theme.
function Surface.TintEdge(target, r, g, b)
    local public = NS.Safety.Public
    if not (public(target) and public(r) and public(g) and public(b)) then return false end
    local state = NS.Registry.GetSurface(target)
    if not state then
        local tooltips = NS.SuiteCore().Tooltips
        return tooltips ~= nil and tooltips.TooltipChrome.TintEdge(target, r, g, b)
    end
    if not state.edge:IsShown() then return false end
    if r == nil then
        local material = NS.Theme.GetMaterial(RoleForState(state))
        SetVertexColor(state.edge, material.border, NS.Theme.GetBorderOpacity())
    else
        local _, _, _, alpha = state.edge:GetVertexColor()
        state.edge:SetVertexColor(r, g, b, alpha)
    end
    return true
end

NS.Registry.AddListener(Surface, Registry.InvalidateMaterials)
Surface.Invalidate = Registry.InvalidateMaterials
