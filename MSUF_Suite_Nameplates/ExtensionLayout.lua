local _, P = ...
local NS, S = P.NS, P.Suite
local L = {}
P.ExtensionLayout = L
local Point, views = P.Geometry.Point, NS.NameplateKinds.Views
local IsSecret, IsForbidden = NS.IsSecret, NS.Safety.IsForbidden

local HealthAlpha = NS.Client and NS.Client.HealthAlpha
local function Safe(region)
    return not IsSecret(region) and region and not IsForbidden(region)
end

function L.Mutable(state, region)
    if not Safe(region) then return false end
    if NS.IsCombatLocked() then
        local protected = region:IsProtected()
        if IsSecret(protected) or protected ~= false then
            state.owner.pendingPlates[state.uf] = true
            return false
        end
        if region ~= state.uf then
            local ownerProtected = state.uf:IsProtected()
            if IsSecret(ownerProtected) or ownerProtected ~= false then
                state.owner.pendingPlates[state.uf] = true
                return false
            end
        end
    end
    return true
end

-- The layout preflight has no writes. Read the owner's combat protection
-- once here and keep the fresh guards by the individual native edits.
local function ProtectedPartMutable(state, region)
    local protected = region:IsProtected()
    if not NS.IsSecret(protected) and protected == false then return true end
    state.owner.pendingPlates[state.uf] = true
    return false
end

local function PartMutable(state, region)
    return not Safe(region) or ProtectedPartMutable(state, region)
end

local function LayoutMutable(state)
    local uf, cast = state.uf, state.cast
    if not Safe(uf) then return false end
    if not NS.IsCombatLocked() then return true end
    return ProtectedPartMutable(state, uf) and PartMutable(state, uf.name) and PartMutable(state, uf.RaidTargetFrame)
        and (not Safe(cast) or ProtectedPartMutable(state, cast)
            and PartMutable(state, cast.Icon) and PartMutable(state, cast.Text))
end

local healthCurves, healthCurveCount = {}, 0

local function HealthCurve(alpha)
    local cached = healthCurves[alpha]
    if cached then return cached end
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, alpha)
    curve:AddPoint(1, 0)
    if healthCurveCount >= 32 then healthCurves, healthCurveCount = {}, 0 end
    healthCurves[alpha], healthCurveCount = curve, healthCurveCount + 1
    return curve
end

local function InjuredAlpha(state, alpha, inRange, outMultiplier)
    if state.healthAlphaValue ~= alpha then
        state.healthAlphaValue, state.healthAlphaCurve = alpha, HealthCurve(alpha)
        state.healthRangeCurve, state.healthRangeMultiplier = nil, nil
    end
    local injured = (HealthAlpha or UnitHealthPercent)(state.unit, false, state.healthAlphaCurve)
    if NS.IsSecret(inRange) and outMultiplier ~= 1 then
        if state.healthRangeMultiplier ~= outMultiplier then
            state.healthRangeMultiplier = outMultiplier
            state.healthRangeCurve = HealthCurve(alpha * outMultiplier)
        end
        local outOfRange = (HealthAlpha or UnitHealthPercent)(state.unit, false, state.healthRangeCurve)
        state.uf:SetAlphaFromBoolean(inRange, injured, outOfRange)
        state.alpha = nil
    elseif not NS.IsSecret(injured) then
        if state.alpha ~= injured then state.uf:SetAlpha(injured) state.alpha = injured end
    else
        state.uf:SetAlpha(injured)
        state.alpha = nil
    end
end

-- Blizzard writes the same alpha: CompactUnitFrame_UpdateCenterStatusIcon sets it back to 1 when the unit's flags,
-- phase or summons change. Raid and party frames share that function, so only faded plates are looked up.
local faded, nativeHooked = setmetatable({}, { __mode = "k" }), false
local function OnNativeAlpha(uf)
    if IsSecret(uf) or not uf then return end
    local state = faded[uf]
    if not state or not state.owner.active then return end
    if state.unit then
        if state.owner.activeUnits[state.unit] ~= uf then return end
    else
        -- Modes publishes this predicate only while a plate type is disabled.
        local suppressed = P.IsSkinSuppressed
        if not suppressed or not suppressed(uf) then return end
    end
    state.alpha = nil
    -- A switched-off plate type (Modes.lua) has no visible state and stays at 0 there.
    if P.CanAccessPublic(uf) then P.Extensions.ApplyAlpha(state) else state.owner.pendingPlates[uf] = true end
end

-- Alpha and scale are captured only when first changed. Blizzard's native
-- distance/selection alpha lives on the outer nameplate and still applies.
function L.Alpha(state, alpha, inRange, outMultiplier, injured)
    local uf = state.uf
    local opaqueRange = NS.IsSecret(inRange)
    if alpha == 1 and state.baseAlpha == nil and not opaqueRange and not injured then return end
    if not Safe(uf) then return end
    if state.baseAlpha == nil then
        local native = uf:GetAlpha()
        if not S.Finite(native) then return end
        state.baseAlpha, faded[uf] = native, state
        if not nativeHooked then
            nativeHooked = true
            hooksecurefunc("CompactUnitFrame_UpdateCenterStatusIcon", OnNativeAlpha)
        end
    end
    local value = state.baseAlpha * alpha
    if injured and value > 0 then
        InjuredAlpha(state, value, inRange, outMultiplier)
        return
    end
    if opaqueRange then
        uf:SetAlphaFromBoolean(inRange, value, value * outMultiplier)
        state.alpha = nil
        return
    end
    if state.alpha ~= value then uf:SetAlpha(value) state.alpha = value end
    if alpha == 1 then state.baseAlpha, state.alpha, faded[uf] = nil, nil, nil end
end

-- No threat reads. Only a public, idle, attackable NPC qualifies, and an
-- opaque target/focus comparison must never hide a selected plate.
local function IdleNPC(state, checkedSelection)
    if state.kind ~= "enemyNpc" and state.kind ~= "neutralNpc" then return false end
    local unit = state.unit
    local fighting = UnitAffectingCombat(unit)
    if IsSecret(fighting) or fighting ~= false then return false end
    local attackable = UnitCanAttack("player", unit)
    if IsSecret(attackable) or attackable ~= true then return false end
    if checkedSelection then return true end
    local target = UnitIsUnit(unit, "target")
    if IsSecret(target) or target ~= false then return false end
    local focus = UnitIsUnit(unit, "focus")
    return not IsSecret(focus) and focus == false
end

-- Only selected plates and those with a public negative answer can be classified.
-- Reuse these two reads for the first paint. UNIT_FLAGS and combat changes invalidate idle.
function L.ReadSelection(state, plan, scope, inCombat)
    local fade = plan.opacity and plan.opacity[scope]
    local pull = fade and fade.pull and (state.kind == "enemyNpc" or state.kind == "neutralNpc")
    if not pull then
        local target = plan.range and UnitIsUnit(state.unit, "target")
        local focus = plan[scope].focusScale ~= 1 and UnitIsUnit(state.unit, "focus")
        return plan.range and not IsSecret(target) and target == true, plan[scope].focusScale ~= 1 and not IsSecret(focus) and focus == true
    end
    local target = UnitIsUnit(state.unit, "target")
    local focus = UnitIsUnit(state.unit, "focus")
    local knownTarget, knownFocus = not IsSecret(target), not IsSecret(focus)
    state.idle = nil
    if inCombat then
        state.idle = knownTarget and target == false and knownFocus and focus == false and IdleNPC(state, true)
    end
    return knownTarget and target == true, knownFocus and focus == true
end

function L.PlateOpacity(state, inCombat, selected)
    local opacity = state.visible and state.opacity or 0
    local fade = state.plateFade
    if fade and not inCombat then
        opacity = opacity * fade.ooc
    elseif fade and fade.pull and opacity > 0 and not selected and not state.focus then
        if state.idle == nil then state.idle = IdleNPC(state) end
        if state.idle then opacity = opacity * fade.pull end
    end
    local rangeValue
    local scope = state.interaction
    if opacity > 0 and selected and scope and scope.range then
        rangeValue = state.rangeValue
        if not IsSecret(rangeValue) then
            local range = state.range or 3
            opacity = opacity * (range == 2 and scope.rangeAlpha or range == 3 and scope.rangeUnknownAlpha or 1)
        end
    end
    L.Alpha(state, opacity, rangeValue, scope and scope.rangeAlpha or 1, state.injured)
end

local PREDICTION = { "totalAbsorb", "totalAbsorbOverlay",
    "myHealAbsorb", "myHealAbsorbLeftShadow", "myHealAbsorbRightShadow", "overAbsorbGlow", "overHealAbsorbGlow" }

local function Layer(records, region, alpha, hidden)
    if not Safe(region) then return end
    local record = records[region]
    if not record and alpha == 1 then return end
    local check = region.CanBeAccessedInContext
    if not NS.Public(check) then return end
    if check then
        local accessible = check(region)
        if not NS.Public(accessible) or accessible ~= true then return end
    end
    if not record then
        local base = hidden and hidden.background or region:GetAlpha()
        if not S.Finite(base) then return end
        record = { base = base }
        records[region] = record
    end
    local value = record.base * alpha
    if record.value ~= value then
        if hidden then hidden.background = value else region:SetAlpha(value) end
    end
    record.value = value
    if alpha == 1 then records[region] = nil end
end

function L.IncomingHeals(records, health, alpha)
    Layer(records, health.myHealPrediction, alpha)
    Layer(records, health.otherHealPrediction, alpha)
end

function L.FadeText(state, label)
    local fade = state.layerFade
    if not fade or fade.text == 1 then return end
    local records = state.layers or {}
    Layer(records, label, fade.text)
    if next(records) then state.layers = records end
end

-- The Suite owns this fill. Its alpha is a public per-kind setting, independent of the plate's visibility.
function L.TrailOpacity(bar, alpha)
    if bar.active and bar.trailAlpha ~= alpha then
        bar.trailFill:SetAlpha(alpha)
        bar.trailAlpha = alpha
    end
end

local function RestoreLayers(state)
    local records = state.layers
    if records then
        local hidden = P.Selection.hiddenBackground
        for region in pairs(records) do Layer(records, region, 1, hidden and hidden[region]) end
        if not next(records) then state.layers = nil end
    end
    P.Mouseover.SetOpacity(state.uf, state.health, state.prefix)
    P.AuraColors.SetOpacity(state.uf, 1)
    P.Threat.SetOpacity(state.uf, 1)
    local visual = state.owner.visuals and state.owner.visuals[state.health]
    if visual and visual.gradient then NS.NameplateStyle.Gradient.SetAlpha(visual.gradient, 1) end
    local bar = P.Power.EnemyBar(state.uf)
    if bar and bar.powerGradient then NS.NameplateStyle.Gradient.SetAlpha(bar.powerGradient, 1) end
    P.EasyFeatures.SetOpacity(state.uf, 1)
    if state.changeBar then L.TrailOpacity(state.changeBar, 1) end
    state.layerFade, state.layerFill = nil, nil
end

function L.Layers(state, fade, force, hideHeals)
    state.plateFade = fade
    if fade and fade.wholeOnly then fade = nil end
    local applyHide = hideHeals and L.Mutable(state, state.health)
    if not fade then
        if state.layerFade or not hideHeals and state.layers then RestoreLayers(state) end
        if applyHide then
            local records = state.layers or {}
            L.IncomingHeals(records, state.health, 0)
            state.layers = next(records) and records or nil
        end
        return
    end
    if not force and state.layerFade == fade then return end
    local records, health, uf = state.layers or {}, state.health, state.uf
    local visual = state.owner.visuals and state.owner.visuals[health]
    local fill = health:GetStatusBarTexture()
    if state.layerFill and state.layerFill ~= fill then Layer(records, state.layerFill, 1) end
    state.layerFill = fill
    Layer(records, fill, fade.health)
    if state.changeBar then L.TrailOpacity(state.changeBar, fade.health) end
    local background, hidden = health.bgTexture, P.Selection.hiddenBackground
    if not NS.IsSecret(background) then Layer(records, background, fade.background, hidden and hidden[background]) end
    if visual then
        Layer(records, visual.fill, fade.health)
        Layer(records, visual.back, fade.background)
        if visual.gradient then NS.NameplateStyle.Gradient.SetAlpha(visual.gradient, fade.health) end
    end
    if not hideHeals or applyHide then L.IncomingHeals(records, health, applyHide and 0 or fade.prediction) end
    for _, key in ipairs(PREDICTION) do Layer(records, health[key], fade.prediction) end
    if state.labels then
        for _, label in pairs(state.labels) do Layer(records, label, fade.text) end
    end
    local bar = P.Power.EnemyBar(uf)
    if bar then
        Layer(records, bar:GetStatusBarTexture(), fade.power)
        if bar.powerGradient then NS.NameplateStyle.Gradient.SetAlpha(bar.powerGradient, fade.power) end
        Layer(records, bar.enemyPowerBackground, fade.powerBackground)
        Layer(records, bar.enemyPowerLoss and bar.enemyPowerLoss.bar, fade.power)
    end
    P.AuraColors.SetOpacity(uf, fade.health)
    P.Threat.SetOpacity(uf, fade.health)
    P.EasyFeatures.SetOpacity(uf, fade.health)
    state.layers, state.layerFade = next(records) and records or nil, fade
end

function L.Scale(state, scale)
    local uf = state.uf
    if scale == 1 and state.baseScale == nil then return end
    if not L.Mutable(state, uf) then return end
    if state.baseScale == nil then
        local native = uf:GetScale()
        if not S.Finite(native) then return end
        state.baseScale = native
    end
    local value = state.baseScale * scale
    if state.scale ~= value then uf:SetScale(value) state.scale = value end
    if scale == 1 then state.baseScale, state.scale = nil, nil end
end

local function WritableName(state, name)
    if P.CanAccessContext(name) and L.Mutable(state, name) then return true end
    state.owner.pendingPlates[state.uf] = true
    return false
end

function L.Name(state, force)
    local uf, side = state.uf, state.plan[state.scope]
    if not side then return end
    local alpha = state.casting == true and (side.nameCast == 3 and 0 or side.nameCast == 2 and side.nameAlpha) or 1
    local fade = state.layerFade
    if fade then
        if not L.RestoreName(state) or not WritableName(state, uf.name) then return end
        P.Mouseover.SetOpacity(state.uf, state.health, state.prefix, fade.text, fade.powerText, alpha, force)
        return
    end
    if alpha == 1 then
        if state.nameAlphaRegion then L.RestoreName(state) end
        return
    end
    local name = uf.name
    if not WritableName(state, name) then return end
    if state.nameAlphaRegion and state.nameAlphaRegion ~= name and not L.RestoreName(state) then return end
    if state.owner.friendlyNames and state.owner.friendlyNames[name] ~= nil then return end
    if state.baseNameAlpha == nil then
        local native = name:GetAlpha()
        if not S.Finite(native) then return end
        state.baseNameAlpha, state.nameAlphaRegion = native, name
    end
    local value = state.baseNameAlpha * alpha
    if state.nameAlpha ~= value then name:SetAlpha(value) state.nameAlpha = value end
end

function L.RestoreName(state)
    local name = state.nameAlphaRegion
    if not name then return true end
    if not WritableName(state, name) then return false end
    name:SetAlpha(state.baseNameAlpha)
    state.nameAlphaRegion, state.baseNameAlpha, state.nameAlpha = nil, nil, nil
    return true
end

local function Foreground(state, enabled)
    if not enabled and state.baseCastLevel == nil then return end
    local cast = state.cast
    if not L.Mutable(state, cast) then return end
    if enabled then
        if state.baseCastLevel == nil then
            local level = cast:GetFrameLevel()
            if not S.Finite(level) then return end
            state.baseCastLevel = level
        end
        local level = state.uf:GetFrameLevel()
        if S.Finite(level) then cast:SetFrameLevel(math.max(state.baseCastLevel, level) + 10) end
    elseif state.baseCastLevel ~= nil then
        cast:SetFrameLevel(state.baseCastLevel)
        state.baseCastLevel = nil
    end
end

local function NativeRaid(state)
    local uf, region = state.uf, state.uf.RaidTargetFrame
    if not Safe(region) or NS.IsSecret(uf.showOnlyName) then return false end
    -- Forever's Camelot/Blizzard_NamePlateLevelFrame.xml anchors the badge on
    -- the right. Retail's template is on the left. Use its edge directly:
    -- even reading the badge's anchor or width can fail on restricted plates.
    local left = uf.HealthBarsContainer
    if not NS.Client.isForever and not uf.showOnlyName and Safe(uf.PlayerLevelDiffFrame) then
        local shown = uf.PlayerLevelDiffFrame:IsShown()
        if NS.IsSecret(shown) then return false end
        if shown then left = uf.PlayerLevelDiffFrame end
    end
    region:ClearAllPoints()
    if uf.showOnlyName then
        Point(region, "BOTTOM", uf.name, "TOP", 0, 10)
    else
        Point(region, "RIGHT", left, "LEFT", 0, 0)
    end
    return true
end

local function Raid(state, choice)
    if choice == 1 then
        if state.raidMoved and NativeRaid(state) then
            state.raidMoved = nil
            P.Layout.Reapply(state.uf, state.prefix)
        end
        return
    end
    local uf, region = state.uf, state.uf.RaidTargetFrame
    if not Safe(region) then return end
    local c, prefix = views[state.scope], state.prefix
    if not c then return end
    local x, y = c[prefix .. "RaidIconOffsetX"] or 0, c[prefix .. "RaidIconOffsetY"] or 0
    region:ClearAllPoints()
    if choice == 2 then
        Point(region, "RIGHT", uf.name, "LEFT", x - 3, y)
    elseif choice == 3 then
        Point(region, "LEFT", uf.name, "RIGHT", x + 3, y)
    elseif choice == 4 then
        Point(region, "BOTTOM", uf.name, "TOP", x, y + 3)
    else
        Point(region, "CENTER", state.health, "CENTER", x, y)
    end
    state.raidMoved, P.Layout.movedParts[uf] = true, state
end

local function NativeIcon(state)
    local cast, setup = state.cast, NamePlateSetupOptions
    if not P.CanAccessContext(cast) or not P.CanAccessContext(cast.Icon) or NS.IsSecret(setup.useClassicCastBar)
        or NS.IsSecret(setup.spellNameInsideCastBar) or not setup.useClassicCastBar and not P.CanAccessContext(cast.Text) then return false end
    if setup.useClassicCastBar and not S.Finite(setup.horizontalScale) then return false end
    cast.Icon:ClearAllPoints()
    if setup.useClassicCastBar then
        Point(cast.Icon, "CENTER", cast.Border, "LEFT", 11.5 * setup.horizontalScale, 0)
    elseif setup.spellNameInsideCastBar then
        Point(cast.Icon, "LEFT", cast, "LEFT", 0, 0)
    else
        Point(cast.Icon, "BOTTOMLEFT", state.uf.CastBarsContainer, "BOTTOMLEFT", 0, 0)
        cast:ClearAllPoints()
        Point(cast, "BOTTOM", cast.Icon, "TOP", 0, 0)
        Point(cast, "LEFT", state.uf.CastBarsContainer, "BOTTOMLEFT", 0, 0)
        Point(cast, "RIGHT", state.uf.CastBarsContainer, "BOTTOMRIGHT", 0, 0)
    end
    if not setup.useClassicCastBar then
        cast.Text:ClearAllPoints()
        Point(cast.Text, "LEFT", cast.Icon, "RIGHT", 2, 0)
    end
    return true
end

local function Icon(state, choice)
    if choice == 1 then
        if state.iconMoved then
            if not NativeIcon(state) then return false end
            state.iconMoved = nil
            P.Layout.Reapply(state.uf, state.prefix)
        end
        return
    end
    local cast, setup = state.cast, NamePlateSetupOptions
    if not cast then return end
    if not P.CanAccessContext(cast) or not P.CanAccessContext(cast.Icon) or NS.IsSecret(setup.useClassicCastBar)
        or NS.IsSecret(setup.spellNameInsideCastBar) or NS.IsSecret(setup.useClassicHealthBar)
        or not setup.useClassicCastBar and not P.CanAccessContext(cast.Text) then return false end
    local c, prefix = views[state.scope], state.prefix
    if not c then return end
    local x, y = c[prefix .. "CastIconOffsetX"] or 0, c[prefix .. "CastIconOffsetY"] or 0
    local rowWidth, rowHeight
    if not setup.useClassicCastBar and not setup.spellNameInsideCastBar then
        -- Break the native cast -> icon link before making icon -> cast.
        -- Its original bottom lies one public icon height above the container.
        local cx, cy = c[prefix .. "CastOffsetX"] or 0, c[prefix .. "CastOffsetY"] or 0
        local delta, width, height = P.Layout.CastWidthDelta(state.uf, c, prefix)
        width, height = width or setup.castIconWidth, height or setup.castIconHeight
        if not S.Finite(width) or not S.Finite(height) then return end
        local half = delta / 2
        rowWidth, rowHeight = width, height
        cast:ClearAllPoints()
        Point(cast, "BOTTOMLEFT", state.uf.CastBarsContainer, "BOTTOMLEFT", cx - half, cy + height)
        Point(cast, "BOTTOMRIGHT", state.uf.CastBarsContainer, "BOTTOMRIGHT", cx + half, cy + height)
    end
    cast.Icon:ClearAllPoints()
    local target = choice > 3 and state.health or cast
    local right = choice == 3 or choice == 5
    Point(cast.Icon, right and "LEFT" or "RIGHT", target, right and "RIGHT" or "LEFT", x + (right and 3 or -3), y)
    if not setup.useClassicCastBar then
        cast.Text:ClearAllPoints()
        local tx, ty = 2 + (c[prefix .. "CastTextOffsetX"] or 0), c[prefix .. "CastTextOffsetY"] or 0
        if rowHeight then
            -- The native text origin is the center of the old icon row below the progress bar.
            Point(cast.Text, "LEFT", cast, "BOTTOMLEFT", tx + rowWidth, ty - rowHeight / 2)
        else
            Point(cast.Text, "LEFT", cast, "LEFT", tx, ty)
        end
    end
    state.iconMoved, P.Layout.movedParts[state.uf] = true, state
end

-- A layout pass (Layout.lua) works on Blizzard's own anchors, where the castbar hangs on its icon. Hand a moved icon
-- back for it; L.Anchors moves the icon and the raid marker again after the pass.
function L.Release(state)
    if state.iconMoved and not NativeIcon(state) then return false end
    state.iconMoved, state.layoutPlan, P.Layout.movedParts[state.uf] = nil, nil, nil
    return true
end

function L.Anchors(state, force)
    if state.layoutPlan == state.plan and not force then return end
    if not LayoutMutable(state) then return end
    local side = state.plan[state.scope]
    if not side then return end
    Foreground(state, side.foreground)
    -- A marker that returns to Blizzard's place lays the plate out again, which hands a moved icon back: the icon comes last.
    local iconLast = side.raidAnchor == 1 and side.iconAnchor ~= 1
    if iconLast then Raid(state, 1) end
    local placed = Icon(state, side.iconAnchor)
    if not iconLast then Raid(state, side.raidAnchor) end
    if placed == false then
        state.layoutPlan = nil
        if not P.CanAccessContext(state.cast) or Safe(state.cast.Icon) then state.owner.pendingPlates[state.uf] = true end
        return
    end
    state.layoutPlan = state.plan
end

local function PublicAnchors(anchors)
    if NS.IsSecret(anchors) or type(anchors) ~= "table" or not canaccesstable(anchors) then return false end
    for _, point in ipairs(anchors) do
        if NS.IsSecret(point) or type(point) ~= "table" or not canaccesstable(point) then return false end
        if NS.IsSecret(point.point) or NS.IsSecret(point.relativeTo) or NS.IsSecret(point.relativePoint)
            or NS.IsSecret(point.offsetX) or NS.IsSecret(point.offsetY) then return false end
    end
    return true
end

-- Above-bar styles tie the upper left corner to the name. Keep the native
-- padding and room above the bar even if the label moves below or beside it.
local function BarPoints(state, anchors)
    local top, bottom, name = anchors[1], anchors[2], state.uf.name
    if #anchors ~= 2 or not top or not bottom or not Safe(name)
        or top.relativeTo ~= name or top.point ~= "TOPLEFT" or top.relativePoint ~= "TOPLEFT"
        or bottom.relativeTo ~= state.health or bottom.point ~= "BOTTOMRIGHT" or bottom.relativePoint ~= "BOTTOMRIGHT" then return end
    local setup = NamePlateSetupOptions
    local height, spacing = setup.healthBarFontHeight, setup.healthBarToNameAboveSpacing
    local points = state.barPoints
    if not points then
        points = { { point = "TOPLEFT", relativePoint = "TOPLEFT" } }
        state.barPoints = points
    end
    points[1].relativeTo, points[1].offsetX = state.health, top.offsetX
    points[1].offsetY = S.Finite(height) and S.Finite(spacing) and math.max(0, height + spacing) or 0
    points[2] = bottom
    return points
end

function L.HitTest(state, hidden, force)
    local plate, plan = state.plate, state.plan
    if not Safe(plate) or not plate.CanChangeHitTestPoints then return true end
    local scope = state.interaction
    local clear = hidden or scope and scope.clickThrough
    local mode = clear and "clear" or scope and scope.clickbox and "custom" or scope and scope.movedName and "bar" or "native"
    if not force and state.hitMode == mode and state.hitPlan == plan then return true end
    if mode == "native" and not state.hitOriginal then return true end
    local allowed = plate:CanChangeHitTestPoints()
    if NS.IsSecret(allowed) or allowed ~= true then
        state.owner.pendingPlates[state.uf] = true
        return false
    end
    local original = state.hitOriginal
    if not original then
        local anchors = plate:GetHitTestPoints()
        if not PublicAnchors(anchors) then return false end
        state.hitOriginal = anchors
    end
    if clear then
        -- Native UpdateHitTestArea uses this same operation for name-only
        -- and widget-only plates on both supported clients.
        plate:ClearAllHitTestPoints()
    elseif mode == "custom" then
        local points = state.hitPoints
        if not points then
            points = { { point = "TOPLEFT", relativePoint = "CENTER" }, { point = "BOTTOMRIGHT", relativePoint = "CENTER" } }
            state.hitPoints = points
        end
        points[1].relativeTo, points[2].relativeTo = state.health, state.health
        points[1].offsetX, points[1].offsetY = -scope.clickWidth / 2, scope.clickHeight / 2
        points[2].offsetX, points[2].offsetY = scope.clickWidth / 2, -scope.clickHeight / 2
        plate:SetHitTestPoints(points)
    else
        local points = mode == "bar" and BarPoints(state, state.hitOriginal)
        if points then
            plate:SetHitTestPoints(points)
        else
            if original then plate:SetHitTestPoints(original) end
            state.hitOriginal = nil
        end
    end
    state.hitMode, state.hitPlan = mode, plan
    return true
end

function L.NativeHitTest(state)
    state.hitOriginal, state.hitMode, state.hitPlan = nil, nil, nil
end

-- releasing: Skin RestorePlate restores the plate's base layout right after, so no layout pass of its own runs here.
function L.Restore(state, releasing)
    -- Stop the shared hook even if the native frame can only be restored after combat.
    if state.baseAlpha ~= nil then
        faded[state.uf] = nil
        if not P.CanAccessContext(state.uf) then return false end
    end
    L.Layers(state)
    L.Alpha(state, 1)
    state.healthAlphaValue, state.healthAlphaCurve, state.healthRangeCurve = nil, nil, nil
    if state.changeBar and state.changeBar.active and not L.Mutable(state, state.changeBar) then return false end
    if state.nameAlphaRegion and not L.RestoreName(state) then return false end
    if state.baseScale ~= nil or state.baseCastLevel ~= nil or state.iconMoved or state.raidMoved then
        if not LayoutMutable(state) then return false end
        L.Scale(state, 1)
        Foreground(state, false)
        if state.iconMoved and not NativeIcon(state) then return false end
        if state.raidMoved and not NativeRaid(state) then return false end
        if (state.iconMoved or state.raidMoved) and not releasing then
            if state.owner.active then
                P.Layout.Reapply(state.uf, state.prefix)
            else
                P.Layout.Restore(state.uf)
            end
        end
        state.iconMoved, state.raidMoved = nil, nil
    elseif state.labels or state.executeVisual or state.interruptVisual or state.focusLabel
        or state.rangeLabel or state.classIcon or state.factionIcon or state.unitMarker then
        if not L.Mutable(state, state.uf) then return false end
    elseif not Safe(state.uf) then
        return false
    end
    state.layoutPlan = nil
    if state.hitOriginal then
        if not Safe(state.plate) then return false end
        -- Blizzard replaces hit-test points on assignment. Restoring a
        -- released frame's anchors would steal the next occupant's clicks.
        local current = state.plate.UnitFrame
        if NS.IsSecret(current) then return false end
        if current ~= state.uf then
            L.NativeHitTest(state)
            return true
        end
        local allowed = state.plate:CanChangeHitTestPoints()
        if NS.IsSecret(allowed) or allowed ~= true then return false end
        state.plate:SetHitTestPoints(state.hitOriginal)
    end
    L.NativeHitTest(state)
    return true
end
