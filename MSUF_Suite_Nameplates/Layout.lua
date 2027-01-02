local _, private = ...
local NS = private.NS
local Public, Finite, Safety = NS.Public, NS.Finite, NS.Safety
local Mode, Key = private.Mode, private.Key
local Layout = {}
private.Layout = Layout
local Geometry, Parts = private.Geometry, private.PlateAnchors
local Point, Offset, Link, Accessible = Geometry.Point, Geometry.Offset, Geometry.Link, Geometry.Accessible
local CastOffsets, Writable = Geometry.CastOffsets, Geometry.Writable
local states = setmetatable({}, { __mode = "k" })
local spareStates = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })
local healthRecords = setmetatable({}, { __mode = "k" }) -- a pooled plate keeps its health size record (HealthSize)
-- The layout plan and the name width limit of each plate type, by type (enemy, neutral, friendly, friendlyNpc).
local plans, generation, module, anyActive = {}, 0, nil, false
local nameLimits = {}
local plainPlates = {} -- names-only friendly players (FriendlyNames.plain, bound by Skin): Blizzard hides their auras and castbar
local movedParts = setmetatable({}, { __mode = "k" }) -- plates whose spell icon or raid marker ExtensionLayout moved: its state
Layout.movedParts = movedParts
local elements, X = NS.NameplateStyle.Elements, NS.NameplateExtensions
local Kinds, PlateScope = NS.NameplateKinds, private.PlateScope

local function Defer(uf) module.pendingPlates[uf] = true end
local function AcquireState(uf)
    local state = spareStates[uf]
    if state then
        spareStates[uf] = nil
        return state
    end
    return { offsets = {}, links = { count = 0 } }
end
local function RestoreLinks(state, uf, recycled)
    local links, moved = state.links, movedParts[uf]
    -- A moved spell icon hangs on the castbar, the links below hang the castbar on the icon: the icon goes back first.
    if moved and not recycled and not private.ExtensionLayout.Release(moved) then
        state.generation = nil
        Defer(uf)
        return false
    end
    links.restoring = true
    for i = links.count, 1, -1 do
        local link = links[i]
        local restore = not recycled or link.nativeFixed
        if not restore or Accessible(link[1]) then
            local region, owner = link[1], link[3]
            local last = links.count
            if i < last then
                -- Keep denied links in their original order for the next rollback.
                for j = i, last - 1 do links[j] = links[j + 1] end
                links[last] = link
            end
            links.count = last - 1
            link[1], link[3] = nil, nil
            if restore then
                Point(region, link[2], owner, link[4], link[5], link[6])
                if not links.restoring then
                    -- A nested UpdateAnchors took over the stack. Only an unbound
                    -- release may finish cleaning up the remaining offsets.
                    if recycled == nil or states[uf] ~= state then return false end
                    local unit = uf.unit
                    return Public(unit) and (unit == nil or type(unit) == "string" and module.activeUnits[unit] ~= uf)
                end
            end
        else
            Defer(uf)
        end
    end
    links.restoring = nil
    if links.count == 0 then links.hasFixed = nil end
    return true
end

-- Blizzard anchors the health container to the cast container. Widen from
-- the left so the native level badge (anchored at the right) stays attached;
-- the health bar, text, skin and hit-test anchors follow that container.
local function HealthSize(state, uf, setup, width, height, force, baseHeight)
    local previous = state.healthSize
    if not previous and width == 0 and height == 0 then return end
    local container, cast = uf.HealthBarsContainer, uf.CastBarsContainer
    local spacing, nativeHeight = setup.castBarToHealthBarSpacing, baseHeight or setup.healthBarHeight
    if not Accessible(container) or not cast or not Finite(spacing) or not Finite(nativeHeight) then
        Defer(uf)
        return
    end
    if not force and previous and previous[1] == width and previous[2] == height
        and previous[3] == spacing and previous[4] == nativeHeight then return end
    Point(container, "BOTTOMLEFT", cast, "TOPLEFT", -width, spacing)
    container:SetHeight(nativeHeight + height)
    local size = (width ~= 0 or height ~= 0) and (previous or healthRecords[uf] or {}) or nil
    if size then size[1], size[2], size[3], size[4], healthRecords[uf] = width, height, spacing, nativeHeight, size end
    state.healthSize = size
end

local function RestoreHealthSize(state, uf)
    local previous = state.healthSize
    if not previous then return end
    local container, cast = uf.HealthBarsContainer, uf.CastBarsContainer
    local setup = NamePlateSetupOptions
    local spacing = setup.castBarToHealthBarSpacing or previous[3]
    local height = setup.healthBarHeight or previous[4]
    if not Accessible(container) or not cast or not Finite(spacing) or not Finite(height) then
        Defer(uf)
        return
    end
    Point(container, "BOTTOMLEFT", cast, "TOPLEFT", 0, spacing)
    container:SetHeight(height)
    state.healthSize = nil
end

-- Native UpdateAnchors on upstream/ptr and upstream/forever rebuilds these
-- points from public setup constants. Capture those constants, never restricted
-- GetPoint/GetWidth results, so turning the optional mirror off is reversible.
local function RestoreHeader(state, uf)
    local h = state.header
    if not h then return true end
    if not Accessible(h.name) or not Accessible(h.value) then
        Defer(uf)
        return false
    end
    h.name:ClearAllPoints()
    h.value:ClearAllPoints()
    h.name:SetJustifyH(h.justify)
    if h.inside then
        Point(h.value, "RIGHT", h.health.RightText, "LEFT", 2, 0)
    else
        Point(h.value, "BOTTOMRIGHT", h.health.RightText, "BOTTOMLEFT", 2, 0)
    end
    Point(h.name, "BOTTOMLEFT", h.container, "TOPLEFT", 0, h.spacing)
    if h.inside then
        Point(h.name, "RIGHT", h.container, "RIGHT", 0, 0)
    else
        Point(h.name, "RIGHT", h.health.Text, "LEFT", -2, 0)
    end
    state.offsets[h.name], state.offsets[h.value] = nil, nil
    state.header = nil
    return true
end

local function MirrorHeader(state, uf, prefix, plan, setup, config, nameWidth)
    local style = NS.NameplateStyle
    if prefix ~= "enemy" or not style.MirrorHeader(config.enemyMirrorHeader,
        config.enemyTextMode, setup.unitNameAnchorStyle, uf.showOnlyName) then return false end
    local container, name = uf.HealthBarsContainer, uf.name
    local health = container and container.healthBar
    -- TextStatusBar's percent-only mode displays TextString (= Text). The
    -- LeftText/RightText regions are hidden and only own the native chain.
    local value = health and health.Text
    local spacing = setup.healthBarToNameAboveSpacing
    if not Accessible(container) or not Accessible(health) or not Accessible(name)
        or not Accessible(value) or not Finite(spacing) then
        Defer(uf)
        return nil
    end
    local inside, justify = setup.healthTextInsideBarWhenNameAboveHealthBar, setup.nameJustificationWhenAboveHealthBar
    if not Public(inside) or not Public(justify) then
        Defer(uf)
        return nil
    end
    local header = state.headerRecord or {}
    header.name, header.value, header.health, header.container = name, value, health, container
    header.inside, header.justify, header.spacing = inside, justify or "LEFT", spacing
    state.headerRecord, state.header = header, header
    name:SetPointsOffset(0, 0)
    value:SetPointsOffset(0, 0)
    state.offsets[name], state.offsets[value] = nil, nil
    style.PlaceMirroredHeader(name, value, health, container, spacing,
        plan.Name[1], plan.Name[2], plan.HealthText[1], plan.HealthText[2], Point, nameWidth)
    name:SetJustifyH("RIGHT")
    return true
end

local function RestoreNameAnchor(state, uf)
    if Geometry.RestoreNameAnchor(state, uf) then return true end
    Defer(uf)
    return false
end

local function PlaceNativeName(state, uf, plan, setup, baseHeight, badgeShown, center, nativeReset, width, config)
    if Writable(uf.name) then
        local offset = width and state.offsets[uf.name]
        if offset then Offset(state, uf.name, 0, 0, true) end
        local extra = config and Geometry.NameOnlyExtra(config, setup) or 0
        local anchor
        if center then
            local size = not nativeReset and state.healthSize
            local height = size and size[4] + size[2] or baseHeight
            local geometry = not nativeReset and state.geometry
            anchor = Geometry.CenterName(uf, setup, height, plan.Name[2], badgeShown, geometry, width, extra)
        elseif plan.fitName and private.FriendlyNames.IsNameOnly(uf)
            or Public(uf.showOnlyName) and uf.showOnlyName == true and extra > 0 then
            anchor = Geometry.FitNameOnly(uf, setup, plan.Name[1], plan.Name[2], badgeShown, plan.nameAnchor, width, extra)
        elseif width then
            anchor = Geometry.LimitNativeName(uf, setup, badgeShown, plan, width)
        end
        if anchor then
            if not width then Offset(state, uf.name, 0, 0, true) end
            anchor.generation, anchor.width = generation, width
            state.nameAnchor = anchor
            return true
        end
        if offset then Offset(state, uf.name, offset[1], offset[2], true) end
    end
    Defer(uf)
    return nil, true
end

local function AnchorName(state, uf, plan, center, setup, height, badgeShown, width, config)
    if center or plan.fitName and private.FriendlyNames.IsNameOnly(uf)
        or Public(uf.showOnlyName) and uf.showOnlyName == true and Geometry.NameOnlyExtra(config, setup) > 0 then
        return PlaceNativeName(state, uf, plan, setup, height, badgeShown, center, nil, width, config)
    elseif plan.nameAnchor then
        Offset(state, uf.name, 0, 0, true)
        return Geometry.ApplyNameAnchor(state, uf, plan, width)
    end
end

-- Cold-layout handoff: after the final cast geometry write, notify Textures.OnLayout once.
local function Settle(uf)
    local textures = private.Textures
    if textures and textures.inUse then textures.OnLayout(uf) end
end

local function ResetParts(state)
    state.partsStarted, state.partsDone, state.offsetsDone, state.levelDone = nil, nil, nil, nil
    state.rowsDone, state.controlDone = nil, nil
end

-- During lockdown a retired frame has no owner. The next binding can
-- restore its surviving XML points, styles and offsets after preflight.
local function Restore(uf, recycled)
    local state = states[uf]
    if not state then return end
    if NS.IsCombatLocked() or Safety.IsForbidden(uf) then
        Defer(uf)
        -- OnRemoved supplies a boolean. False means ClearUnit is still to
        -- come. Ordinary visible rollbacks omit the argument altogether.
        if recycled ~= nil then
            state.retired, state.nameWidthGeneration, state.generation = true, nil, nil
            return
        end
        if not state.retired or not Parts.CanRelease(state, uf) then return end
    end
    if state.retired then recycled = true end
    if recycled then
        -- ApplyFrameOptions and UpdateAnchors rebuild these sizes, anchors
        -- and justification before the pooled frame represents a new unit.
        state.geometry, state.healthSize = nil, nil
        Geometry.NativeAnchorsReset(state, uf)
    elseif not RestoreNameAnchor(state, uf) or not RestoreHeader(state, uf) then
        return true
    end
    state.nameWidthGeneration = nil
    if not RestoreLinks(state, uf, recycled) then return end
    if not recycled then RestoreHealthSize(state, uf) end
    if state.auraStyles and not Geometry.RestoreAuraStyles(state) then Defer(uf) end
    if state.iconZoom and not Geometry.RestoreIconZoom(state) then Defer(uf) end
    if state.castIconBorder then Geometry.HideCastIconBorder(state) end
    if state.geometry and not Geometry.Restore(state, uf, NamePlateSetupOptions) then Defer(uf) end
    for region in pairs(state.offsets) do
        if Accessible(region) then
            region:SetPointsOffset(0, 0)
            state.offsets[region] = nil
        else
            Defer(uf)
        end
    end
    if not next(state.offsets) and state.links.count == 0 and not state.healthSize and not state.geometry
        and not state.iconZoom and not (state.auraStyles and next(state.auraStyles)) then
        local offsets, links, auraList = state.offsets, state.links, state.spareAuraStyles
        for key in pairs(state) do state[key] = nil end
        state.offsets, state.links, state.spareAuraStyles = offsets, links, auraList
        state.recycled = recycled
        states[uf], spareStates[uf] = nil, state
    end
    return true
end

function Layout.Restore(uf, recycled)
    if Restore(uf, recycled) then Settle(uf) end
end

local function OnAnchors(uf)
    local textures = private.Textures
    if textures and textures.inUse then textures.OnAnchors(uf) end
    local state, forbidden = states[uf], Safety.IsForbidden(uf)
    movedParts[uf] = nil -- Blizzard placed every part again.
    local locked = forbidden or NS.IsCombatLocked()
    if not state and not locked and module.active then
        local spare = spareStates[uf]
        if spare and spare.recycled then
            -- A completed native release has no layout to invalidate. SetUnit
            -- can rebuild the same frame three times before the next binding.
            local unit = uf.unit
            if Public(unit) and type(unit) == "string" and module.activeUnits[unit] ~= uf then
                if not private.IsSkinSuppressed or not private.IsSkinSuppressed(uf) then private.Extensions.OnAnchors(uf) end
                return
            end
        end
    end
    if state then
        -- UpdateAnchors rebuilds dynamic links, including Forever's CC
        -- badge reservation. Restore only fixed XML links before applying
        -- saved offsets again; rebuilt anchors belong to Blizzard.
        local links, retained = state.links, 0
        links.restoring = nil
        if links.hasFixed then
            for index = 1, links.count do
                local link = links[index]
                if link.nativeFixed then
                    retained = retained + 1
                    links[index], links[retained] = links[retained], link
                end
            end
            links.hasFixed = retained > 0
        end
        -- Keep the slots, never the regions or their owners from the last binding.
        for index = retained + 1, links.count do
            local link = links[index]
            link[1] = nil
            link[3] = nil
        end
        links.count = retained
        if retained > 0 and not locked and not RestoreLinks(state, uf) then return end
        Geometry.NativeAnchorsReset(state, uf) -- Blizzard rebuilt the anchors and justification.
        state.nameWidthGeneration, state.healthTextApplied, state.generation = nil, nil, nil
        state.nativeReset, state.combatCastApplied = true, nil
        if state.partsStarted then ResetParts(state) end
    end
    local active = not forbidden and module.active
        and (not private.IsSkinSuppressed or not private.IsSkinSuppressed(uf))
    if locked then
        if not forbidden and (state or anyActive) then Defer(uf) end
    elseif not active then
        return Layout.Restore(uf)
    end
    if active then
        -- Resolve once so the side and the settings view use the same binding.
        local scope = PlateScope(uf)
        local prefix = Kinds.Side[scope]
        if prefix then
            -- Blizzard can rebuild a recycled frame several times during SetUnit.
            -- OnAdded paints the settled frame once, after native setup.
            local unit = uf.unit
            if Public(unit) and type(unit) == "string" and module.activeUnits[unit] == uf then
                Layout.Reapply(uf, prefix, scope)
            end
        elseif not locked then
            return
        end
    end
    private.Extensions.OnAnchors(uf)
end

-- The CVar registry can retain an unhooked UpdateAnchors from the first SetUnit.
-- Reconcile only observed plates once the native callbacks for that change have run.
local function ReapplyPadding()
    if not module.active then return end
    for _, uf in pairs(module.activeUnits) do
        if hooked[uf] and (not private.IsSkinSuppressed or not private.IsSkinSuppressed(uf)) then OnAnchors(uf) end
    end
end

function Layout.OnCVarUpdate(owner, event, key)
    if not Public(key) or type(key) ~= "string" then return end
    if key:lower() ~= "nameplatedebuffpadding" then return private.CVars.OnUpdate(owner, event, key) end
    if not owner.active or not next(owner.activeUnits) then return end
    owner.context:Coalesce(0, ReapplyPadding):Request()
end

function Layout.Observe(uf)
    if hooked[uf] then return end
    hooksecurefunc(uf, "UpdateAnchors", OnAnchors)
    hooked[uf] = true
end

-- The name follows the health text when Blizzard anchors it there.
-- NamePlateConstants.NAME_ANCHOR_STYLES (Blizzard_NamePlateConstants.lua).
local INSIDE_BAR, ABOVE_BAR = 1, 2
local function NameLinkPoint(uf, setup)
    local anchor, showOnly = setup.unitNameAnchorStyle, uf.showOnlyName
    if not Public(showOnly) or showOnly then return end
    local inside = setup.healthTextInsideBarWhenNameAboveHealthBar
    if anchor == INSIDE_BAR or anchor == ABOVE_BAR and Public(inside) and not inside then return "RIGHT", "LEFT" end
end

local function NameLink(state, uf, plan, setup, badgeShown)
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    if not health then return end
    local point, relative = NameLinkPoint(uf, setup)
    local value = plan.HealthText
    if point then Link(state, uf.name, point, health.Text, relative, -2, 0, value[1], value[2]) end
end

local CombatWritable = Geometry.CombatWritable

local function ConfiguredNameWidth(uf, limit, setup, config, centered, delta)
    if not limit then return end
    local override = uf.UpdateNameOverride
    if not Public(override) or override then return end
    return Geometry.NameWidthWithinPlate(limit.pixels, uf, setup, config, centered, delta, limit.healthSize)
end

local function NativeNameLayout(state, uf, plan, config, castApplied, limit, locked)
    if not Public(uf.unit) or not uf.unit or module.activeUnits[uf.unit] ~= uf then return state end
    local anchor = state and state.nameAnchor
    local center = plan.centerName
    local nameOnly = plan.fitName and private.FriendlyNames.IsNameOnly(uf)
        or Public(uf.showOnlyName) and uf.showOnlyName == true and Geometry.NameOnlyExtra(config, NamePlateSetupOptions) > 0
    local setup = NamePlateSetupOptions
    if locked and not center and not nameOnly then
        if plan.nameAnchor then return state end
        if plan.mirror and Public(setup.unitNameAnchorStyle) and Public(uf.showOnlyName)
            and NS.NameplateStyle.MirrorHeader(config.enemyMirrorHeader, config.enemyTextMode,
                setup.unitNameAnchorStyle, uf.showOnlyName) then return state end
    end
    local widthChanged = limit and (not state or state.nameWidthGeneration ~= generation)
    local wanted = center or nameOnly or limit
    if wanted and anchor and not widthChanged and not castApplied and anchor.generation == generation
        and (limit or not anchor.width) and (anchor.centered == true) == (center == true) then return state end
    if not wanted and not (anchor and anchor.native) then return state end
    if state and state.header and limit then return state end
    local writable = locked and CombatWritable or Writable
    if not Public(uf.showOnlyName) or not Public(setup.unitNameAnchorStyle)
        or not writable(uf) or not writable(uf.name) then
        Defer(uf)
        return state
    end
    if anchor and not RestoreNameAnchor(state, uf) then return state end
    state = state or AcquireState(uf)
    states[uf] = state
    local pending
    if wanted then
        local badge = Geometry.LevelBadgeShown(uf, uf.unit)
        local delta = state.healthSize and state.healthSize[1] or 0
        local width = ConfiguredNameWidth(uf, limit, setup, config, center, delta)
        local castCurrent = state.combatCastApplied and not state.combatCastWriting
        local geometry = castCurrent and state.geometry
        if center or nameOnly or width then
            local _, deferred = PlaceNativeName(state, uf, plan, setup, geometry and geometry.healthHeight or setup.healthBarHeight,
                badge, center, state.nativeReset and not castCurrent, width, config)
            pending = deferred
            Layout.Observe(uf)
        end
    end
    state.nameWidthGeneration = generation
    state.nameWidthDeferred = pending or nil
    return state
end

-- Native acquisition/rebuild can happen during lockdown. Place the ordinary
-- HP text on writable plates now so it matches plates laid out before combat.
-- The post-combat replay remains responsible for any refused writes.
local function ApplyCombatHealthText(state, uf, plan, config)
    local x, y = plan.HealthText[1], plan.HealthText[2]
    if state and (state.healthTextApplied or state.header) then return end
    if not CombatWritable(uf) then return end
    local namesOnly, setup = private.HealthNameOnly(uf), NamePlateSetupOptions
    if not Public(namesOnly) or namesOnly ~= false or not Public(setup.unitNameAnchorStyle) then return end
    if plan.mirror and not (state and state.nameAnchor) and NS.NameplateStyle.MirrorHeader(config.enemyMirrorHeader,
        config.enemyTextMode, setup.unitNameAnchorStyle, namesOnly) then return end

    local container = uf.HealthBarsContainer
    if not CombatWritable(container) then return end
    local health = container.healthBar
    if not CombatWritable(health) then return end
    local label = health.LeftText
    if not Public(label) then return end
    label = label or health.Text
    if not CombatWritable(label) then return end

    local point, relative
    if not state or not state.nameAnchor then point, relative = NameLinkPoint(uf, setup) end
    if point then
        local name = uf.name
        -- PixelUtil snaps the compensating name anchor using this scale.
        if not CombatWritable(name) or not CombatWritable(health.Text)
            or not Finite(name:GetEffectiveScale()) then return end
    end
    state = state or AcquireState(uf)
    states[uf] = state
    Offset(state, label, x, y, true)
    if point then Link(state, uf.name, point, health.Text, relative, -2, 0, x, y) end
    state.healthTextApplied = true
    Layout.Observe(uf)
end

local function PlaceNameAndOffsets(state, uf, prefix, plan, setup, config, height, badge, width, force)
    local anchored, pending
    if plan.centerName or plan.fitName or plan.nameAnchor
        or uf.showOnlyName == true and NS.NameplateStyle.HasPlateSize(config) then
        anchored, pending = AnchorName(state, uf, plan, plan.centerName, setup, height, badge, width, config)
    end
    if not anchored and width and not NS.NameplateStyle.MirrorHeader(config.enemyMirrorHeader,
        config.enemyTextMode, setup.unitNameAnchorStyle, uf.showOnlyName) then
        anchored, pending = PlaceNativeName(state, uf, plan, setup, height, badge, false, nil, width)
    end
    Parts.Offsets(state, uf, plan, force, anchored)
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    local label = health and (health.LeftText or health.Text)
    Offset(state, label, plan.HealthText[1], plan.HealthText[2], force)
    state.healthTextApplied = state.offsets[label] ~= nil
    if not anchored then
        local mirrored = MirrorHeader(state, uf, prefix, plan, setup, config, width)
        if mirrored == nil then return end
        if not mirrored then NameLink(state, uf, plan, setup, badge) end
    end
    return true, pending
end

local function ApplyAuraStyles(state, uf, styles)
    state.auraPending = not Geometry.ApplyAuraStyles(state, uf, styles) or nil
    if state.auraPending then Defer(uf) end
end

local function BarDimensions(uf, setup, config, plan)
    local delta = plan.castWidth
    if plan.castWidthMode then delta = Geometry.CastWidthDelta(uf, setup, config, plan) end
    return plan.width, plan.height, delta
end

-- Restore cast geometry after a cold acquisition or native rebuild in combat.
local function ApplyCombatCast(state, uf, prefix, plan, config)
    if not plan.castLayout or state and (state.combatCastWriting or state.combatCastApplied or state.scope and not state.nativeReset)
        or movedParts[uf] and movedParts[uf].iconMoved then return end
    local unit, setup = uf.unit, NamePlateSetupOptions
    if not Public(unit) or type(unit) ~= "string" or module.activeUnits[unit] ~= uf then return end
    if not Public(setup.useClassicCastBar) or not Public(setup.useClassicHealthBar)
        or not Public(setup.spellNameInsideCastBar) then return end
    local cast = Geometry.CombatCast(uf)
    if not cast then return end
    local castTime = module.castTimes[cast]
    local label = castTime and castTime.label
    if label and not CombatWritable(label) then return end
    local badge
    if NS.Client.isForever and config.barGeometry == Mode.SAME_GEOMETRY then
        badge = Geometry.LevelBadgeShown(uf, unit, true)
        if badge == nil or badge and (not Finite(setup.playerLevelDiffWidth) or not Geometry.CombatControlAuras(uf)) then return end
    end
    local width, height, delta = BarDimensions(uf, setup, config, plan)
    if delta == nil then return end
    if not state then state = AcquireState(uf) states[uf] = state end
    state.combatCastApplied = true
    state.combatCastWriting = true
    Layout.Observe(uf)
    local nameOnly
    if config.plateSize and config.plateSize > 1 then
        local nativeOnly = private.HealthNameOnly(uf)
        nameOnly = Public(nativeOnly) and nativeOnly == true or plan.fitName and private.FriendlyNames.IsNameOnly(uf) or nil
    end
    local baseHeight = Geometry.Apply(state, uf, setup, config, true, prefix, delta, nameOnly)
    if baseHeight and state.combatCastApplied then
        HealthSize(state, uf, setup, width, height, true, baseHeight)
        if badge and not plan.moveControl then Parts.Control(state, uf, plan, config) end
        if CastOffsets(state, uf, plan, setup, true, delta, module.castTimes) then state.castWidth = delta end
    elseif not baseHeight then
        state.combatCastApplied = nil
    end
    state.combatCastWriting = nil
    return baseHeight ~= nil
end

local function CombatHealthSize(state, uf, plan)
    if state and (state.combatCastApplied or state.scope and not state.nativeReset) then return end
    local unit, setup = uf.unit, NamePlateSetupOptions
    if not Public(unit) or type(unit) ~= "string" or module.activeUnits[unit] ~= uf
        or not CombatWritable(uf) or not Geometry.CombatPointWritable(uf.HealthBarsContainer)
        or not CombatWritable(uf.CastBarsContainer) or not Finite(setup.castBarToHealthBarSpacing)
        or not Finite(setup.healthBarHeight) then return end
    state = state or AcquireState(uf)
    states[uf], state.combatCastApplied = state, true
    Layout.Observe(uf)
    HealthSize(state, uf, setup, plan.width, plan.height, true, setup.healthBarHeight)
    return true
end

local function CombatHeader(state, uf, prefix, plan, setup, config, limit)
    if state.nameAnchor or state.header or plan.centerName or private.HealthNameOnly(uf) then return true end
    local mirror = plan.mirror and NS.NameplateStyle.MirrorHeader(config.enemyMirrorHeader,
        config.enemyTextMode, setup.unitNameAnchorStyle, uf.showOnlyName)
    if not (plan.nameAnchor or mirror) then return true end
    local container = uf.HealthBarsContainer
    if not CombatWritable(container) or not Geometry.CombatPointWritable(uf.name) then return end
    local health = container.healthBar
    if not CombatWritable(health) or not Geometry.CombatPointWritable(health.Text) then return end
    local delta = state.healthSize and state.healthSize[1] or 0
    local width = ConfiguredNameWidth(uf, limit, setup, config, false, delta)
    if plan.nameAnchor then return Geometry.CombatNameAnchor(state, uf, setup, plan, width) end
    return MirrorHeader(state, uf, prefix, plan, setup, config, width)
end

local function CombatParts(state, uf, prefix, plan, config, limit)
    if state and (state.partsDone or state.scope and not state.nativeReset) then return state end
    local unit, setup = uf.unit, NamePlateSetupOptions
    if not Public(unit) or type(unit) ~= "string" or module.activeUnits[unit] ~= uf
        or not CombatWritable(uf) or not Public(uf.showOnlyName) or not Public(setup.unitNameAnchorStyle) then return state end
    state = state or AcquireState(uf)
    states[uf], state.partsStarted, state.partsDone = state, true, true
    Layout.Observe(uf)
    local lean = plainPlates[uf] and uf.showOnlyName == true
    local ready = not (plan.nameAnchor or plan.mirror) or CombatHeader(state, uf, prefix, plan, setup, config, limit)
    if ready and (state.header or plan.nameAnchor and state.nameAnchor) then state.nameWidthGeneration = generation end
    if not Parts.Combat(state, uf, plan, setup, config, lean, ready) or not ready then state.partsDone = nil end
    return state
end

local function ApplyCombatLayout(state, uf, prefix, plan, config, limit)
    local castApplied = ApplyCombatCast(state, uf, prefix, plan, config)
    if plan.healthOnly then castApplied = CombatHealthSize(state, uf, plan) end
    state = states[uf]
    local anchor = state and state.nameAnchor
    local widthChanged = limit and (not state or state.nameWidthGeneration ~= generation)
    if (plan.centerName or plan.fitName or widthChanged
        or plan.sized and Public(uf.showOnlyName) and uf.showOnlyName == true -- a larger name needs its wider span
        or anchor and anchor.native and not plan.nameAnchor and (not anchor.width or castApplied or not limit))
        and not Safety.IsForbidden(uf) then
        state = NativeNameLayout(state, uf, plan, config, castApplied, limit, true)
    end
    if plan.parts then state = CombatParts(state, uf, prefix, plan, config, limit) end
    if plan.moveHealthText then ApplyCombatHealthText(state, uf, plan, config) end
    return castApplied
end

local function LimitNameOnly(state, uf, plan, config, limit, locked)
    if state and state.nameLimitOnly and state.nameWidthGeneration == generation then
        if not state.nameWidthDeferred or locked then return end
        state.nameWidthGeneration = nil
    end
    local restored
    if state and not state.nameLimitOnly then
        restored = Restore(uf)
        if states[uf] then return restored end
        state = nil
    end
    state = NativeNameLayout(state, uf, plan, config, false, limit, locked)
    if state then state.nameLimitOnly = true end
    return restored
end

local function LayUnchanged(state, uf, scope, plan, force, locked)
    if not (state and state.generation == generation and state.scope == scope and not force) then return false end
    if state.castIconStyle then
        local cast = uf.CastBarsContainer and uf.CastBarsContainer.castBar
        if not Public(cast) or state.styledCast ~= cast then return false end
    end
    local nativeOnly, showOnly = private.HealthNameOnly(uf), uf.showOnlyName
    if not Public(nativeOnly) or not Public(showOnly) then return false end
    local lean = plainPlates[uf] and showOnly == true or nil
    if state.lean ~= lean then return false end
    local nameOnly = lean or nativeOnly == true or plan.fitName and private.FriendlyNames.IsNameOnly(uf) or nil
    if state.nameOnly ~= nameOnly then return false end
    if state.auraPending then if locked then Defer(uf) else ApplyAuraStyles(state, uf, plan.auraStyles) end end
    return true
end

local function Lay(uf, prefix, force, scope)
    scope = type(scope) == "string" and scope or PlateScope(uf)
    local plan, state, config = plans[scope], states[uf], scope and Kinds.Views[scope]
    local limit = nameLimits[scope]
    local enabled = plan and (plan.active or limit) and config.look ~= Mode.LOOK_BLIZZARD and config[prefix]
    if not enabled then return state and Restore(uf) end
    local locked, forbidden = NS.IsCombatLocked(), Safety.IsForbidden(uf)
    if forbidden then return Defer(uf) end
    if state and state.retired then
        Restore(uf)
        state = states[uf]
        if state then return Defer(uf) end
    end
    if not plan.active then
        if force and state then state.nameWidthGeneration = nil end
        return LimitNameOnly(state, uf, plan, config, limit, locked)
    end
    if state and state.generation == generation and LayUnchanged(state, uf, scope, plan, force, locked) then return end
    if locked then
        Defer(uf)
        return ApplyCombatLayout(state, uf, prefix, plan, config, limit)
    end
    local lean, nativeOnly = plainPlates[uf], private.HealthNameOnly(uf)
    local nameOnly = lean or Public(nativeOnly) and nativeOnly == true
        or plan.fitName and private.FriendlyNames.IsNameOnly(uf) or nil
    local setup = NamePlateSetupOptions
    if not Public(setup.useClassicCastBar) or not Public(setup.useClassicHealthBar)
        or not Public(setup.spellNameInsideCastBar) or not Public(setup.unitNameAnchorStyle)
        or not Public(uf.showOnlyName) then return end
    lean = lean and uf.showOnlyName == true or nil
    state = state or AcquireState(uf)
    states[uf], state.nameLimitOnly = state, nil
    force = force or state.nativeReset or movedParts[uf] ~= nil -- a part that was moved has lost its offset
    if state.nameAnchor and not RestoreNameAnchor(state, uf) then return end
    if not RestoreHeader(state, uf) then return end
    if (state.links.count > 0 or movedParts[uf]) and not RestoreLinks(state, uf) then return end
    local prevInset, prevHeight = state.geometry and state.geometry.inset,
        state.geometry and state.geometry.healthHeight or setup.healthBarHeight
    local width, height, delta = BarDimensions(uf, setup, config, plan)
    if delta == nil then return Defer(uf) end
    state.castWidth = delta
    local baseHeight = Geometry.Apply(state, uf, setup, config, force, prefix, delta, nameOnly)
    if not baseHeight then return Defer(uf) or true end
    HealthSize(state, uf, setup, width, height,
        force or prevHeight ~= baseHeight or prevInset ~= (state.geometry and state.geometry.inset), baseHeight)
    local badgeShown = lean and Geometry.LevelBadgeShown(uf, uf.unit)
    if not lean then badgeShown = Parts.Level(state, uf, prefix, plan, setup, config, force) end
    local nameWidth = ConfiguredNameWidth(uf, limit, setup, config, plan.centerName, width)
    local placed, namePending = PlaceNameAndOffsets(state, uf, prefix, plan, setup, config, baseHeight,
        badgeShown, nameWidth, force)
    if not placed then return true end
    state.nameWidthGeneration = generation
    if not lean then
        Parts.Rows(state, uf, plan, setup)
        Parts.Control(state, uf, plan, config)
        if plan.auraStyles or state.auraStyles or state.auraPending then ApplyAuraStyles(state, uf, plan.auraStyles) end
        if not CastOffsets(state, uf, plan, setup, force, delta, module.castTimes)
            or (plan.castIconStyle or state.castIconStyle) and not Geometry.CastIconStyle(state, uf, plan) then return Defer(uf) or true end
    end
    state.generation, state.scope, state.lean, state.nameOnly = not namePending and generation or nil, scope, lean, nameOnly
    state.nativeReset, state.combatCastApplied, state.appliedStyle = nil, nil, nil
    if state.partsStarted then ResetParts(state) end
    Layout.Observe(uf)
    return true
end
function Layout.Apply(uf, prefix, scope)
    if Lay(uf, prefix, false, scope) then Settle(uf) end
end
function Layout.Reapply(uf, prefix, scope)
    if Lay(uf, prefix, true, scope) then Settle(uf) end
end
function Layout.NameLimits()
    nameLimits = private.NameText.limits or {}
    generation = generation + 1
end
function Layout.InvalidateName(uf)
    local state = states[uf]
    if state then state.generation, state.nameWidthGeneration = nil, nil end
end
function Layout.CastWidthDelta(uf, config, prefix)
    local state = states[uf]
    local geometry = state and state.geometry
    return state and state.castWidth or config[prefix .. "CastWidthDelta"] or 0,
        geometry and geometry.iconWidth, geometry and geometry.iconHeight
end
function Layout.Bind(owner, plain)
    module, plainPlates = owner, plain or plainPlates
    Parts.Bind(owner)
end
function Layout.RestoreAll()
    for uf in pairs(states) do Layout.Restore(uf) end
end
local NAME_ONLY = { enemy = "enemyPlateNameOnly", neutral = "neutralPlateNameOnly" }
local BASELINE_SHIFTED = { Name = true, HealthText = true, CastText = true, CastTime = true, CastTarget = true }
local function Plan(config, scope, side, baseline)
    local auraStyles = Geometry.AuraStyles(config, side)
    local anchor = NS.NameplateText.NameAnchor(config, side)
    local centerName = config[Key[scope].CenterName]
        and not (scope == "friendlyNpc" and config.friendlyNPCs == Mode.NPC_NAMES_ONLY)
    local sized = NS.NameplateStyle.HasPlateSize(config)
    local fitName = private.FriendlyNames
        and (config[NAME_ONLY[scope]] or scope == "friendlyNpc" and X.CustomNameOnly(config, scope))
    local plan = { auraStyles = auraStyles, nameAnchor = anchor, centerName = centerName, fitName = fitName, sized = sized,
        width = config[Key[side].HealthWidthDelta] or 0, height = config[Key[side].HealthHeightDelta] or 0,
        active = centerName or fitName or auraStyles ~= nil or anchor ~= nil or config.barGeometry == Mode.SAME_GEOMETRY
            or sized or side == "enemy" and config.enemyMirrorHeader == true }
    for i = 1, #elements do
        local element = elements[i]
        local key = side .. element.key .. "Offset"
        local x, y = config[key .. "X"] or 0, config[key .. "Y"] or 0
        if BASELINE_SHIFTED[element.key] then y = y + baseline end
        plan.active = plan.active or x ~= 0 or y ~= 0
        if element.section == "castbar" then
            plan.castLayout = plan.castLayout or x ~= 0 or y ~= 0
            if element.key ~= "Cast" then
                x, y = x + (config[side .. "CastOffsetX"] or 0), y + (config[side .. "CastOffsetY"] or 0)
            end
        end
        plan[element.key] = { x, y }
    end
    plan.castWidth = config[Key[side].CastWidthDelta] or 0
    local widthMode = config[side .. "CastWidthMode"] or 1
    plan.castWidthMode = widthMode ~= 1 and widthMode or nil
    plan.castManualWidth = config[side .. "CastManualWidth"] or 160
    local zoom = config[side .. "CastIconZoom"] or 100
    plan.iconZoom = zoom > 100 and zoom or nil
    plan.iconBorder = config[side .. "CastIconBorder"] and (config[side .. "CastIconBorderSize"] or 1) or nil
    plan.iconBorderColor = config[side .. "CastIconBorderColor"] or "000000"
    plan.castIconStyle = plan.iconZoom or plan.iconBorder
    plan.castLayout = plan.castLayout or config.barGeometry == Mode.SAME_GEOMETRY or sized
        or plan.castWidthMode or plan.castWidth ~= 0 or (config[Key[side].CastHeight] or 0) > 0
        or (config[Key[side].CastIconSize] or 0) > 0
    plan.healthOnly = not plan.castLayout and (plan.width ~= 0 or plan.height ~= 0)
    plan.active = plan.active or plan.castLayout or plan.healthOnly or plan.castIconStyle
    Parts.Plan(plan, config, side)
    return plan
end

-- Every plate type lays out from its own settings view; the text baseline comes from the type's shared typography.
function Layout.Configure(_, sharedBy)
    generation, anyActive, Layout.nativeBase = generation + 1, false, nil
    for _, scope in ipairs(Kinds.List) do
        local config = Kinds.Views[scope]
        local shared
        if sharedBy then shared = sharedBy[scope] else shared = NS.NameplateText.Shared(config) end
        local plan = Plan(config, scope, Kinds.Side[scope], shared and shared.fontBaselineOffset or 0)
        plans[scope] = plan
        if plan.active then anyActive = true end
        if plan.sized then Layout.nativeBase = private.CVars.NativeBase(config) end
    end
end
