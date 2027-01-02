local _, private = ...
local NS = private.NS
local SAME_GEOMETRY, Key = private.Mode.SAME_GEOMETRY, private.Key
local Safety, Public, IsSecret, Finite = NS.Safety, NS.Public, NS.IsSecret, NS.Finite
local G = {}
private.Geometry = G
-- Blizzard reuses the plate and its regions after the active layout has been restored.
local geometryRecords, offsetRecords = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
-- Every anchor the Suite writes on a plate snaps to physical pixels (PixelUtil).
local Point = PixelUtil.SetPoint
G.Point = Point
local is1202 = NS.Client.requiresQuantityTag == true
local Accessible = is1202 and private.CanAccess or function(region) return region and not Safety.IsForbidden(region) end

-- Restricted nameplate regions cannot be measured, even outside combat.
-- SetPointsOffset changes their displacement without reading/replacing native
-- anchors. We store only our own offsets, never GetPoint/GetRect results.
local function Offset(state, region, x, y, force)
    local old = state.offsets[region]
    if x == 0 and y == 0 and not old then return end
    if not force and old and old[1] == x and old[2] == y then return end
    if not Accessible(region) then return end
    region:SetPointsOffset(x, y)
    if x == 0 and y == 0 then
        state.offsets[region] = nil
    else
        old = old or offsetRecords[region] or {}
        old[1], old[2], offsetRecords[region] = x, y, old
        state.offsets[region] = old
    end
end

-- Slots 1..count hold the native Point arguments in rollback order.
-- XML points survive UpdateAnchors. Keep just one copy of each until restored.
-- For dependent anchors, apply the compensation as soon as the slot is live.
local function SaveLink(links, region, point, owner, relative, x, y, dx, dy, fixed)
    if dx == 0 and dy == 0 then return end
    if fixed then
        if links.hasFixed then
            for i = 1, links.count do
                local old = links[i]
                if old.nativeFixed and old[1] == region and old[2] == point then return end
            end
        else
            links.hasFixed = true
        end
    end
    local i = links.count + 1
    local link = links[i]
    if link then
        link[1] = region
        link[2] = point
        link[3] = owner
        link[4] = relative
        link[5] = x
        link[6] = y
    else
        link = { region, point, owner, relative, x, y }
        links[i] = link
    end
    link.nativeFixed = fixed
    links.count = i
    if dx then Point(region, point, owner, relative, x - dx, y - dy) end
end
G.SaveLink = SaveLink

local function Link(state, region, point, owner, relative, x, y, dx, dy)
    if dx == 0 and dy == 0 or not Accessible(region) or not owner then return end
    SaveLink(state.links, region, point, owner, relative, x, y, dx, dy)
end

G.Accessible, G.Offset, G.Link = Accessible, Offset, Link

-- Both clients place the level badge beside the bar. Forever's display policy can precede its Show.
function G.LevelBadgeShown(uf, unit, combat)
    local badge = uf.PlayerLevelDiffFrame
    if combat then
        if not G.CombatWritable(badge, true) then return nil end
    elseif not Public(badge) or badge and Safety.IsForbidden(badge) then
        return nil
    end
    if not badge then return false end
    if not NS.Client.isForever then
        local shown = badge:IsShown()
        if Public(shown) then return shown end
        return nil
    end
    if not unit then return false end
    local object = UnitIsGameObject(unit)
    if not Public(object) then return nil end
    if object then return false end
    local friend, player = UnitIsFriend("player", unit), UnitIsPlayer(unit)
    if not Public(friend) or not Public(player) then return nil end
    if friend and player then
        return not C_CVar.GetCVarBool("nameplateShowOnlyNameForFriendlyPlayerUnits")
    end
    return true
end

local Writable = private.CanAccessContext
G.Writable = Writable

local spareAuraRows = setmetatable({}, { __mode = "k" })

-- Empty native rows must already carry the configured layout when Blizzard
-- adds its first icon. Reuse the cleared table after a successful restore.
-- A refused restore keeps the original values until the row is writable.
local function ReleaseAuraRow(state, frame, saved)
    saved.scale, saved.alpha, saved.layer, saved.plan = nil, nil, nil, nil
    saved.appliedScale, saved.appliedAlpha, saved.appliedLayer = nil, nil, nil
    state.auraStyles[frame], spareAuraRows[frame] = nil, saved
end

local function ReleaseEmptyAuraList(state)
    if state.auraStyles and not next(state.auraStyles) then
        state.spareAuraStyles, state.auraStyles = state.auraStyles, nil
    end
end

local function HasAuraProperties(saved)
    return saved.scale or saved.alpha or saved.layer
end

function G.RestoreAuraStyles(state, writable)
    local complete = true
    writable = writable or Writable
    for frame, saved in pairs(state.auraStyles) do
        if not HasAuraProperties(saved) or writable(frame) then
            if saved.scale then frame:SetScale(saved.scale) end
            if saved.alpha then frame:SetAlpha(saved.alpha) end
            if saved.layer then frame:SetFrameLevel(saved.layer) end
            ReleaseAuraRow(state, frame, saved)
        else
            complete = false
        end
    end
    ReleaseEmptyAuraList(state)
    return complete
end

local function AuraProperty(frame, saved, field, applied, value, get, set, relative)
    local original = saved[field]
    if value == nil then
        if original then set(frame, original) end
        saved[field], saved[applied] = nil, nil
        return true
    end
    if not original then
        original = get(frame)
        if not Finite(original) then return false end
        saved[field] = original
    end
    local result = relative and original + value or original * value
    if saved[applied] ~= result then
        set(frame, result)
        saved[applied] = result
    end
    return true
end

local function StyleAuraRow(state, frame, style, writable)
    if not Public(frame) then return false end
    if not frame then return true end
    local previous = state.auraStyles and state.auraStyles[frame]
    if not style and not previous or style and previous and previous.plan == style then return true end
    if not style and not HasAuraProperties(previous) then
        ReleaseAuraRow(state, frame, previous)
        return true
    end
    if not writable(frame) then return false end
    if not previous then
        previous = spareAuraRows[frame] or {}
        if not state.auraStyles then
            state.auraStyles, state.spareAuraStyles = state.spareAuraStyles or {}, nil
        end
        state.auraStyles[frame], spareAuraRows[frame] = previous, nil
    end
    local scale = AuraProperty(frame, previous, "scale", "appliedScale", style and style.scale, frame.GetScale, frame.SetScale)
    local alpha = AuraProperty(frame, previous, "alpha", "appliedAlpha", style and style.alpha, frame.GetAlpha, frame.SetAlpha)
    local layer = AuraProperty(frame, previous, "layer", "appliedLayer", style and style.layer, frame.GetFrameLevel, frame.SetFrameLevel, true)
    local complete = scale and alpha and layer
    if style then previous.plan = complete and style or nil else ReleaseAuraRow(state, frame, previous) end
    return complete
end

-- The scale, alpha and layer a plate type's settings view sets on the native aura rows (nil when none differs).
function G.AuraStyles(config, prefix)
    local model = NS.NameplateAuraDisplay
    local scope = model.Scope(prefix)
    local styles, ratio = nil, NS.NameplateStyle.PlateAuraRatio(config)
    for _, row in ipairs(model.NativeRows) do
        local key = model.Prefix(scope, row)
        local scale, alpha = config[key .. "Scale"] or 100, config[key .. "Alpha"] or 100
        local layer = config[key .. "Layer"] or 0
        local total = (scale / 100) * ratio
        if math.abs(total - 1) > 0.001 or alpha ~= 100 or layer ~= 0 then
            styles = styles or {}
            styles[row.key] = { scale = math.abs(total - 1) > 0.001 and total or nil,
                alpha = alpha ~= 100 and alpha / 100 or nil, layer = layer ~= 0 and layer or nil }
        end
    end
    return styles
end

function G.ApplyAuraStyles(state, uf, styles, writable)
    writable = writable or Writable
    local auras = uf.AurasFrame
    if not writable(auras) then return false end
    if not styles then return not state.auraStyles or G.RestoreAuraStyles(state, writable) end
    local complete = true
    for _, row in ipairs(NS.NameplateAuraDisplay.NativeRows) do
        local style = styles and styles[row.key]
        if not StyleAuraRow(state, auras[row.frame], style, writable) then complete = false end
        if row.playerFrame and not StyleAuraRow(state, auras[row.playerFrame], style, writable) then complete = false end
    end
    ReleaseEmptyAuraList(state)
    return complete
end

local function NameAnchorWritable(label)
    if not Writable(label) then return false end
    local check = label.IsAnchoringRestricted
    if not Public(check) then return false end
    if not check then return true end
    local restricted = check(label)
    return Public(restricted) and restricted == false
end

-- A plate can keep one empty restore record between native bindings. The
-- extents and frame owners themselves always come from the new layout.
local spareNamePoints = setmetatable({}, { __mode = "k" })

local function ForgetNameAnchor(state, uf, saved)
    if saved.native and not saved.restoring then
        saved.owner = nil
        saved.right = nil
        spareNamePoints[uf] = saved
    end
    state.nameAnchor = nil
end

function G.NativeAnchorsReset(state, uf)
    state.header = nil
    if state.nameAnchor then ForgetNameAnchor(state, uf, state.nameAnchor) end
end

function G.RestoreNameAnchor(state, uf)
    local saved = state.nameAnchor
    if not saved then return true end
    local label = uf.name
    local shape = saved.native
    local writable = shape and Writable or NameAnchorWritable
    if not writable(label) then
        return false
    end
    -- A frame hook can rebind this plate during the writes. Its old snapshot
    -- stays readable until the last write, and the new record stays owned.
    local restoring = saved.restoring
    saved.restoring = true
    label:ClearAllPoints()
    if shape then
        label:SetPoint(shape[1], saved.owner, shape[2], shape[3], saved.y)
        if shape[4] then label:SetPoint(shape[4], saved.right, shape[5], shape[6], shape[7]) end
    else
        for _, point in ipairs(saved.points) do label:SetPoint(unpack(point)) end
    end
    label:SetJustifyH(saved.justify)
    saved.restoring = restoring
    if state.nameAnchor == saved then ForgetNameAnchor(state, uf, saved) end
    return true
end

local function SetNameSpan(label, point, owner, relative, x, y, width)
    local edge = point:match("^TOP") or point:match("^BOTTOM") or ""
    local left = x
    if point:match("RIGHT$") then left = x - width
    elseif not point:match("LEFT$") then
        left = x - width / 2
    end
    label:SetPoint(edge .. "LEFT", owner, relative, left, y)
    label:SetPoint(edge .. "RIGHT", owner, relative, left + width, y)
end

local function WriteNameAnchor(label, owner, plan, width)
    local anchor = plan.nameAnchor
    label:ClearAllPoints()
    if width then
        SetNameSpan(label, anchor, owner, anchor, plan.Name[1], plan.Name[2], width)
    else
        Point(label, anchor, owner, anchor, plan.Name[1], plan.Name[2])
    end
    label:SetJustifyH(anchor:find("LEFT", 1, true) and "LEFT" or anchor:find("RIGHT", 1, true) and "RIGHT" or "CENTER")
    return true
end

function G.ApplyNameAnchor(state, uf, plan, width)
    local anchor, label, owner = plan.nameAnchor, uf.name, uf.HealthBarsContainer.healthBar
    if not anchor or private.HealthNameOnly(uf) or not NameAnchorWritable(label) or not Accessible(owner) then return end
    local points, justify = {}, label:GetJustifyH()
    if not Public(justify) then return end
    local count = label:GetNumPoints()
    if not Finite(count) then return end
    for index = 1, count do
        local point, relative, relativePoint, x, y = label:GetPoint(index)
        if not Public(point) or not Public(relative) or not Public(relativePoint)
            or not Finite(x) or not Finite(y) then return end
        points[index] = { point, relative, relativePoint, x, y }
    end
    state.nameAnchor = { points = points, justify = justify }
    return WriteNameAnchor(label, owner, plan, width)
end

-- Blizzard's point names, horizontal offsets and the second vertical offset
-- are constant for each anchor style. Only the live owners and first y vary.
local INSIDE_NAME = { "LEFT", "LEFT", 4, "RIGHT", "RIGHT", -4, 0 }
local ABOVE_NAME = { "BOTTOMLEFT", "TOPLEFT", 4, "BOTTOMRIGHT", "TOPRIGHT", -4, 2 }
local INSIDE_BAR = { "LEFT", "LEFT", 4, "RIGHT", "LEFT", -2, 0 }
local CENTER_ABOVE = { "BOTTOM", "TOP", 0 }
local ABOVE_CONTAINER = { "BOTTOMLEFT", "TOPLEFT", 0, "RIGHT", "RIGHT", 0, 0 }
local ABOVE_TEXT = { "BOTTOMLEFT", "TOPLEFT", 0, "RIGHT", "LEFT", -2, 0 }

local function NamePoints(uf, shape, owner, right, y)
    local saved = spareNamePoints[uf] or {}
    spareNamePoints[uf] = nil
    saved.native = shape
    saved.owner = owner
    saved.right = right
    saved.y = y
    return saved
end

-- Reconstruct Blizzard_NamePlateUnitFrame:UpdateAnchors without measuring the label.
local function NativeNamePoints(uf, setup, badgeShown)
    local container = uf.HealthBarsContainer
    local health = container and container.healthBar
    local healthText = health and health.Text
    if not Public(healthText) or not healthText or Safety.IsForbidden(healthText) then return end
    local style, spacing = setup.unitNameAnchorStyle, setup.healthBarToNameAboveSpacing
    if uf.showOnlyName then
        if style == 1 then return NamePoints(uf, INSIDE_NAME, container, container, 0) end
        return NamePoints(uf, ABOVE_NAME, container, container, 2)
    end
    if style == 1 then return NamePoints(uf, INSIDE_BAR, container, healthText, 0) end
    if not Finite(spacing) then return end
    if style == 3 then return NamePoints(uf, CENTER_ABOVE, container, nil, spacing) end
    if style ~= 2 then return end
    local inside = setup.healthTextInsideBarWhenNameAboveHealthBar
    if not Public(inside) then return end
    if inside then return NamePoints(uf, ABOVE_CONTAINER, container, container, spacing) end
    return NamePoints(uf, ABOVE_TEXT, container, healthText, spacing)
end

-- GetPoint is restricted during combat. Save the native shape just rebuilt
-- by UpdateAnchors and use the same manual placement as the ordinary path.
function G.CombatNameAnchor(state, uf, setup, plan, width)
    local label = uf.name
    if not NameAnchorWritable(label) then return end
    local justify = label:GetJustifyH()
    if not Public(justify) or type(justify) ~= "string" then return end
    local points = NativeNamePoints(uf, setup)
    if not points then return end
    points.centered, points.justify, points.width = nil, justify, width
    state.nameAnchor = points
    Offset(state, label, 0, 0, true)
    return WriteNameAnchor(label, uf.HealthBarsContainer.healthBar, plan, width)
end

function G.LimitNativeName(uf, setup, badgeShown, plan, width)
    local label, points = uf.name, NativeNamePoints(uf, setup, badgeShown)
    if not points then return end
    local justify = label:GetJustifyH()
    if not Public(justify) or type(justify) ~= "string" then return end
    local healthText = uf.HealthBarsContainer.healthBar.Text
    local shape = points.native
    local point, owner, relative, x, y = shape[1], points.owner, shape[2], shape[3], points.y
    if shape[4] and justify == "RIGHT" and points.right ~= healthText then
        point, owner, relative, x, y = shape[4], points.right, shape[5], shape[6], shape[7]
    end
    if points.right == points.owner and justify == "CENTER" then
        point, relative, x = setup.unitNameAnchorStyle == 1 and "CENTER" or "BOTTOM",
            setup.unitNameAnchorStyle == 1 and "CENTER" or "TOP", 0
    end
    if not Public(owner) or not Accessible(owner) then return end
    -- Keep a static edge. HP text can change width during the fight.
    label:ClearAllPoints()
    SetNameSpan(label, point, owner, relative, x + plan.Name[1], y + plan.Name[2], width)
    points.centered = nil
    points.justify = justify
    return points
end

local function CombatWritableBase(region, optional, point)
    -- IsForbidden rejects secret regions before inspecting the object.
    if Safety.IsForbidden(region) then return false end
    if not region then return optional == true end
    local accessible = region:CanBeAccessedInContext()
    if IsSecret(accessible) or accessible ~= true then return false end
    local protected = region:IsProtected()
    return not IsSecret(protected) and protected == false and (not point or Finite(region:GetEffectiveScale()))
end
local function CombatWritable122(region, optional, point)
    -- CanAccessPublic rejects secret, missing and forbidden regions before any access.
    if not private.CanAccessPublic(region) then return optional == true and not IsSecret(region) and not region end
    local protected = region:IsProtected()
    return not IsSecret(protected) and protected == false and (not point or Finite(region:GetEffectiveScale()))
end
local CombatWritable = is1202 and CombatWritable122 or CombatWritableBase
G.CombatWritable = CombatWritable
function G.CombatPointWritable(region) return CombatWritable(region, false, true) end

function G.CombatControlAuras(uf)
    local auras = uf.AurasFrame
    return CombatWritable(auras, true) and (not auras or CombatWritable(auras.CrowdControlListFrame, true, true)
        and CombatWritable(auras.LossOfControlFrame, true, true))
end

function G.CenterName(uf, setup, healthHeight, offsetY, badgeShown, geometry, width, extra)
    local label = uf.name
    local spacing, gap = setup.castBarToHealthBarSpacing, setup.healthBarToNameAboveSpacing
    local castHeight = geometry and geometry.castHeight or setup.castBarHeight
    local iconHeight = geometry and geometry.iconHeight or setup.castIconHeight
    local inside = setup.spellNameInsideCastBar
    if not Public(inside) or not Public(setup.unitNameAnchorStyle)
        or not Finite(castHeight) or not inside and not Finite(iconHeight) or not Finite(healthHeight)
        or not Finite(spacing) or not Finite(gap) then return end
    local justify = label:GetJustifyH()
    if not Public(justify) or type(justify) ~= "string" then return end
    local points = NativeNamePoints(uf, setup, badgeShown)
    if not points then return end
    local y = castHeight + (inside and 0 or iconHeight) + spacing + healthHeight + (uf.showOnlyName and 2 or gap) + offsetY
    -- AcquireUnitFrame stretches uf across the world-positioned plate. Its
    -- center is stable when either bar or the level badge moves sideways.
    label:ClearAllPoints()
    if width then
        SetNameSpan(label, "BOTTOM", uf, "BOTTOM", 0, y, width)
    else
        local pad = extra or 0
        label:SetPoint("BOTTOMLEFT", uf, "BOTTOMLEFT", 4 - pad, y)
        label:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -4 + pad, y)
    end
    label:SetJustifyH("CENTER")
    points.centered = true
    points.justify = justify
    return points
end

-- With the health text suppressed it must no longer reserve the right edge
-- of the name. Keep Blizzard's alignment and the user's manual offsets.
function G.FitNameOnly(uf, setup, x, y, badgeShown, manual, width, extra)
    local label, bar = uf.name, uf.HealthBarsContainer
    local original = label:GetJustifyH()
    local style = setup.unitNameAnchorStyle
    if not Public(original) or not Public(style) or not Finite(setup.healthBarToNameAboveSpacing) then return end
    if original ~= "LEFT" and original ~= "CENTER" and original ~= "RIGHT" then return end
    local points = NativeNamePoints(uf, setup, badgeShown)
    if not points then return end
    local edge, relative, justify = "", "", original
    if manual and not private.HealthNameOnly(uf) then
        bar = bar.healthBar
        edge = manual:match("^TOP") or manual:match("^BOTTOM") or ""
        relative = edge
        justify = manual:match("LEFT$") or manual:match("RIGHT$") or "CENTER"
    elseif style ~= 1 then
        edge, relative = "BOTTOM", "TOP"
        y = y + (uf.showOnlyName and 2 or setup.healthBarToNameAboveSpacing)
    end
    label:ClearAllPoints()
    if width then
        local side = justify ~= "CENTER" and justify or ""
        local point, target = edge .. side, relative .. side
        SetNameSpan(label, point ~= "" and point or "CENTER", bar, target ~= "" and target or "CENTER", x, y, width)
    else
        local pad = extra or 0
        local leftPad = justify == "CENTER" and pad or justify == "RIGHT" and 2 * pad or 0
        local rightPad = justify == "CENTER" and pad or justify == "LEFT" and 2 * pad or 0
        label:SetPoint(edge .. "LEFT", bar, relative .. "LEFT", x - leftPad, y)
        label:SetPoint(edge .. "RIGHT", bar, relative .. "RIGHT", x + rightPad, y)
    end
    label:SetJustifyH(justify)
    points.centered = nil
    points.justify = original
    return points
end

-- The plate width constants carry different names on Retail
-- (NAMEPLATE_WIDTH, CLASSIC_NAMEPLATE_WIDTH) and on Forever (Camelot's
-- NAME_PLATE_WIDTH, CLASSIC_NAME_PLATE_WIDTH).
local function NativeWidth(classic)
    local constants = NamePlateConstants
    if classic then return constants.CLASSIC_NAMEPLATE_WIDTH or constants.CLASSIC_NAME_PLATE_WIDTH end
    return constants.NAMEPLATE_WIDTH or constants.NAME_PLATE_WIDTH
end

G.NativeWidth = NativeWidth
local function UniformWidth(config, scale)
    if config.barGeometry == SAME_GEOMETRY then
        local style = NS.NameplateStyle
        return style.BarWidth(style.ClassicNativePlate(config.nativeStyle), scale)
    end
end

function G.NameWidthWithinPlate(width, uf, setup, config, centered, delta, healthFontSize)
    local scale, inset, classic = setup.horizontalScale, setup.insetWidth, setup.useClassicHealthBar
    if not Finite(scale) or not Finite(inset) or not Public(classic) then return end
    local targetH = NS.NameplateStyle.PlateScale(config, classic == true, scale, setup.verticalScale)
    local targetInset = targetH == scale and inset or 12 * targetH
    local size = Finite(setup.verticalScale) and UniformWidth(config, targetH) or nil
    if not size then
        local native = NativeWidth(classic)
        if not Finite(native) then return end
        size = native * targetH
    end
    local available = size - 2 * targetInset - 8 + delta
    -- Neither client's badge consumes bar width: its XML relative point is TOPRIGHT,
    -- while the native reserve applies only to RIGHT (UpdateAnchors).
    local style, mode, showOnly = setup.unitNameAnchorStyle, config.enemyTextMode, uf.showOnlyName
    if not Public(showOnly) then return end
    local inside = setup.healthTextInsideBarWhenNameAboveHealthBar
    if style == 2 and not Public(inside) then return end
    if not showOnly and mode ~= 5 and (style == 1 and not centered or style == 2 and not inside) then
        -- Budget the neighboring HP column from the public text mode/size.
        -- The native word or number width can itself be restricted.
        local glyphs = mode == 2 and 5 or mode == 3 and 9 or 15
        available = available - glyphs * healthFontSize * .75 - 2
    end
    if available > 0 then return math.min(width, available) end
end

-- Matching the health bar includes its own width delta and any classic insets.
function G.CastWidthDelta(uf, setup, config, plan)
    local style, scale = NS.NameplateStyle, setup.horizontalScale
    if not Finite(scale) or not Finite(setup.insetWidth) or not Finite(setup.verticalScale)
        or not Public(setup.useClassicHealthBar) then return end
    local classic, plateSize = setup.useClassicHealthBar == true, config.plateSize
    local targetH = plateSize and plateSize > 1 and style.PlateScale(config, classic, scale, setup.verticalScale) or scale
    local targetInset = targetH == scale and setup.insetWidth or 12 * targetH
    local total = UniformWidth(config, targetH)
    local nativeWidth = NativeWidth(classic)
    if not Finite(nativeWidth) then return end
    local inner = (total or nativeWidth * targetH) - 2 * targetInset
    local base = inner - (setup.useClassicCastBar and 24.25 * scale or 0)
    local health = inner - (classic and 24.25 * scale or 0) + plan.width
    return style.CastWidth(base, health, plan.castWidthMode, plan.castManualWidth, 0) - base
end

function G.RestoreIconZoom(state)
    local zoom = state.iconZoom
    if not zoom then return true end
    local icon = zoom.icon
    if not Writable(icon) then return false end
    icon:SetTexCoord(unpack(zoom.coords))
    state.iconZoom = nil
    return true
end
local castIconBorders = setmetatable({}, { __mode = "k" })
local function SyncCastIconBorder(cast)
    if not Public(cast) or not cast then return end
    local border = castIconBorders[cast]
    if not border or not border.enabled or Safety.IsForbidden(cast) then return end
    local shown = Writable(border.icon) and border.icon:IsShown()
    border.host:SetShown(Public(shown) and shown == true)
end
function G.HideCastIconBorder(state)
    local border = state.castIconBorder
    if border then
        border.enabled = false
        border.host:Hide()
    end
    state.castIconStyle = nil
end
local function GetCastIconBorder(cast, icon)
    local border = castIconBorders[cast]
    if not border then
        local host = CreateFrame("Frame", nil, cast)
        host:SetAllPoints(icon)
        border = NS.NameplateStyle.CreateBorder(host)
        border.host, border.icon = host, icon
        castIconBorders[cast] = border
        private.castIconBorders = castIconBorders
        hooksecurefunc(cast, "UpdateIconShown", SyncCastIconBorder)
    end
    return border
end

function G.CastIconZoom(state, cast, percent)
    if not percent then return G.RestoreIconZoom(state) end
    if not Public(cast) or not cast or Safety.IsForbidden(cast) then return false end
    local icon = cast.Icon
    if not Writable(icon) then return false end
    if state.iconZoom and state.iconZoom.icon ~= icon and not G.RestoreIconZoom(state) then return false end
    local zoom = state.iconZoom
    if not zoom then
        local coords = { icon:GetTexCoord() }
        if #coords ~= 8 then return false end
        for _, value in ipairs(coords) do if not NS.Finite(value) then return false end end
        zoom = { icon = icon, coords = coords }
        state.iconZoom = zoom
    end
    if zoom.percent == percent then return true end
    local c, scale = zoom.coords, 100 / percent
    local x, y = (c[1] + c[3] + c[5] + c[7]) / 4, (c[2] + c[4] + c[6] + c[8]) / 4
    icon:SetTexCoord(x + (c[1] - x) * scale, y + (c[2] - y) * scale, x + (c[3] - x) * scale, y + (c[4] - y) * scale,
        x + (c[5] - x) * scale, y + (c[6] - y) * scale, x + (c[7] - x) * scale, y + (c[8] - y) * scale)
    zoom.percent = percent
    return true
end

function G.CastIconStyle(state, uf, plan)
    local cast = uf.CastBarsContainer and uf.CastBarsContainer.castBar
    if not G.CastIconZoom(state, cast, plan.iconZoom) then return false end
    if plan.iconBorder then
        if not Public(cast) or not cast or Safety.IsForbidden(cast) then return false end
        local icon = cast.Icon
        if not Writable(icon) then return false end
        local border = GetCastIconBorder(cast, icon)
        if state.castIconBorder and state.castIconBorder ~= border then G.HideCastIconBorder(state) end
        state.castIconBorder = border
        NS.NameplateStyle.PaintBorder(border, border.combined or icon, plan.iconBorder, plan.iconBorderColor)
        border.enabled = true
        SyncCastIconBorder(cast)
    elseif state.castIconBorder then
        G.HideCastIconBorder(state)
    end
    state.castIconStyle, state.styledCast = plan.castIconStyle, plan.castIconStyle and cast or nil
    return true
end

-- Rebuild the native castbar edges with the configured width and position.
-- Its parent anchors the health bar and keeps its own size.
local function CastWidth(state, cast, container, setup, plan, delta)
    local links, half = state.links, delta / 2
    local x, y = plan.Cast[1], plan.Cast[2]
    if setup.useClassicCastBar then
        local h, baseY = setup.horizontalScale, .5 * setup.verticalScale
        SaveLink(links, cast, "TOPLEFT", container, "TOPLEFT", 20.75 * h, baseY, half - x, -y)
        SaveLink(links, cast, "BOTTOMRIGHT", container, "BOTTOMRIGHT", -3.5 * h, baseY, -half - x, -y)
    elseif setup.spellNameInsideCastBar then
        SaveLink(links, cast, "TOPLEFT", container, "TOPLEFT", 0, 0, half - x, -y)
        SaveLink(links, cast, "BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0, -half - x, -y)
    else
        local iconX, iconY = plan.CastIcon[1], plan.CastIcon[2]
        SaveLink(links, cast, "LEFT", container, "BOTTOMLEFT", 0, 0, half - x, -y)
        SaveLink(links, cast, "RIGHT", container, "BOTTOMRIGHT", 0, 0, -half - x, -y)
        SaveLink(links, cast.Icon, "BOTTOMLEFT", container, "BOTTOMLEFT", 0, 0, half - iconX, -iconY)
        SaveLink(links, cast, "BOTTOM", cast.Icon, "TOP", 0, 0, iconX - half - x, iconY - y)
    end
end

-- The child may follow the icon or the bar as Blizzard changes styles.
-- Keep both translations on the settings plan. Zero plans share the same offsets.
function G.PrepareCastOffsets(plan)
    if plan.zeroCast then return end
    local bar, text, time, icon = plan.Cast, plan.CastText, plan.CastTime, plan.CastIcon
    local shield, target = plan.CastShield, plan.CastTarget
    icon.barX, icon.barY = icon[1] - bar[1], icon[2] - bar[2]
    text.barX, text.barY = text[1] - bar[1], text[2] - bar[2]
    text.iconX, text.iconY = text[1] - icon[1], text[2] - icon[2]
    time.barX, time.barY = time[1] - bar[1], time[2] - bar[2]
    shield.barX, shield.barY = shield[1] - bar[1], shield[2] - bar[2]
    shield.iconX, shield.iconY = shield[1] - icon[1], shield[2] - icon[2]
    target.barX, target.barY = target[1] - bar[1], target[2] - bar[2]
end

function G.CastOffsets(state, uf, plan, setup, force, delta, castTimes)
    if plan.zeroCast and delta == 0 and not next(state.offsets) then return true end
    local container = uf.CastBarsContainer
    local cast = container and container.castBar
    local customWidth = delta ~= 0
    local classic, inside = setup.useClassicCastBar == true, setup.spellNameInsideCastBar == true
    if customWidth and (not Accessible(container) or not Accessible(cast)
        or not classic and not inside and not Accessible(cast.Icon)) then return false end
    if not cast then return true end
    local bar, text, time, icon = plan.Cast, plan.CastText, plan.CastTime, plan.CastIcon
    local shield, target = plan.CastShield, plan.CastTarget
    Offset(state, cast, customWidth and 0 or bar[1], customWidth and 0 or bar[2], force)
    Offset(state, cast.Border, classic and bar[1] or 0, classic and bar[2] or 0, force)
    if classic or inside then
        -- Classic's icon follows Border; Modern-inside follows the bar.
        Offset(state, cast.Icon, icon.barX or 0, icon.barY or 0, force)
    elseif customWidth then
        Offset(state, cast.Icon, 0, 0, force)
    else
        Offset(state, cast.Icon, icon[1], icon[2], force)
        Link(state, cast, "BOTTOM", cast.Icon, "TOP", 0, 0, icon[1], icon[2])
    end
    if customWidth then CastWidth(state, cast, container, setup, plan, delta) end
    Offset(state, cast.Text, classic and text.barX or text.iconX or 0, classic and text.barY or text.iconY or 0, force)
    local castTime = castTimes[cast]
    Offset(state, castTime and castTime.label, time.barX or 0, time.barY or 0, force)
    Offset(state, cast.BorderShield, classic and shield.barX or shield.iconX or 0,
        classic and shield.barY or shield.iconY or 0, force)
    Offset(state, cast.CastTargetNameText, target.barX or 0, target.barY or 0, force)
    if not classic then
        Link(state, cast.CastTargetNameText, "LEFT", cast.Text, "RIGHT", 2, 0, text.barX or 0, text.barY or 0)
    end
    return true
end
function G.SetupFinite(setup)
    return Finite(setup.insetWidth) and Finite(setup.castBarToHealthBarSpacing) and Finite(setup.healthBarHeight)
        and Finite(setup.castBarHeight) and Finite(setup.castIconWidth) and Finite(setup.castIconHeight)
        and Finite(setup.horizontalScale) and Finite(setup.verticalScale)
end
local function Ready(uf, setup)
    local container, health = uf.CastBarsContainer, uf.HealthBarsContainer
    if not Accessible(container) or not Accessible(health) then return end
    local cast = container.castBar
    if not Accessible(cast) or not Accessible(cast.Icon) or not G.SetupFinite(setup) then return end
    return container, health, cast
end
local function CastSize(container, cast, setup, height, iconWidth, iconHeight, old, force, totalHeight)
    local inside = setup.spellNameInsideCastBar
    local previousHeight = old and old.castHeight or setup.castBarHeight
    local previousIconHeight = old and old.iconHeight or setup.castIconHeight
    if force or height + (inside and 0 or iconHeight) ~= previousHeight + (inside and 0 or previousIconHeight) then
        container:SetHeight(totalHeight or height + (inside and 0 or iconHeight))
    end
    if force or height ~= previousHeight then cast:SetHeight(height) end
    if force or iconWidth ~= (old and old.iconWidth or setup.castIconWidth) or iconHeight ~= previousIconHeight then
        cast.Icon:SetSize(iconWidth, iconHeight)
    end
end

local function CastBorderSize(cast, setup, width, height, prepared)
    if not Public(setup.useClassicCastBar) or not setup.useClassicCastBar then return true end
    local border = cast.Border
    if not border or NS.Safety.IsForbidden(border) or not NS.Finite(setup.castBarBorderWidth)
        or not NS.Finite(setup.castBarBorderHeight) then return false end
    if prepared and prepared.borderW then border:SetSize(prepared.borderW, prepared.borderH)
    else border:SetSize(setup.castBarBorderWidth + width, setup.castBarBorderHeight + height) end
    return true
end
function G.Restore(state, uf, setup)
    local old = state.geometry
    if not old then return true end
    local container, health, cast = Ready(uf, setup)
    if not container then return false end
    if old.borderWidth and not CastBorderSize(cast, setup, 0, 0) then return false end
    if old.inset then
        G.Point(container, "BOTTOMLEFT", uf, "BOTTOMLEFT", setup.insetWidth, 0)
        G.Point(container, "BOTTOMRIGHT", uf, "BOTTOMRIGHT", -setup.insetWidth, 0)
        G.Point(health, "BOTTOMRIGHT", container, "TOPRIGHT", 0, setup.castBarToHealthBarSpacing)
        health:SetHeight(setup.healthBarHeight)
    end
    CastSize(container, cast, setup, setup.castBarHeight, setup.castIconWidth, setup.castIconHeight, old)
    state.geometry = nil
    return true
end
function G.NameOnlyExtra(config, setup)
    if not config or not NS.NameplateStyle.HasPlateSize(config) or not Public(setup.useClassicHealthBar) then return 0 end
    return NS.NameplateStyle.NameOnlyExtraWidth(config, setup, NativeWidth(setup.useClassicHealthBar == true))
end
function G.BarTarget(setup, config, customSize, width, height, icon)
    local style = NS.NameplateStyle
    local left, hp, ch, iw, ih, _, dw, dh = nil, setup.healthBarHeight, setup.castBarHeight, setup.castIconWidth, setup.castIconHeight
    if config.barGeometry == SAME_GEOMETRY or customSize then
        local nativeWidth = NativeWidth(setup.useClassicHealthBar == true)
        if not Finite(nativeWidth) then return end
        left, hp, ch, iw, ih, _, dw, dh = style.PlateGeometry(config, setup, nativeWidth, not customSize)
    end
    ch, iw, ih = style.CastDimensions(height, icon, ch, iw, ih)
    local border = setup.useClassicCastBar and (width ~= 0 or height ~= 0) or dw or dh
    return hp, left, ch, iw, ih, border and (width + (dw or 0)) or nil, dh
end
function G.Apply(state, uf, setup, config, force, prefix, width, nameOnly)
    local keys, old = Key[prefix], state.geometry
    local height, icon = config[keys.CastHeight] or 0, config[keys.CastIconSize] or 0
    width = width or config[keys.CastWidthDelta] or 0
    local customSize = not nameOnly and config.plateSize and config.plateSize > 1 and config.look ~= 2
    local customCast = height ~= 0 or icon ~= 0 or setup.useClassicCastBar and width ~= 0
    if config.barGeometry ~= SAME_GEOMETRY and not customSize and (not customCast or old and old.inset ~= nil) then
        if not G.Restore(state, uf, setup) then return end
        if not customCast then return setup.healthBarHeight end
        old = nil
    end
    local container, health, cast = Ready(uf, setup)
    if not container then return end
    local hp, left, ch, iw, ih, border, dh = G.BarTarget(setup, config, customSize, width, height, icon)
    if not hp then return end
    if not left and (not customCast or old and old.inset ~= nil) then
        if not G.Restore(state, uf, setup) then return end
        if not customCast then return setup.healthBarHeight end
    end
    return G.WriteBars(state, uf, setup, container, health, cast, force, left, hp, ch, iw, ih, border, height, dh)
end
function G.WriteBars(state, uf, setup, container, health, cast, force, inset, healthHeight, castHeight,
    iconWidth, iconHeight, borderWidth, height, borderHDelta, prepared)
    local old = state.geometry
    if force or not old or old.inset ~= inset or old.healthHeight ~= healthHeight
        or old.castHeight ~= castHeight or old.iconWidth ~= iconWidth or old.iconHeight ~= iconHeight
        or old.borderWidth ~= borderWidth then
        if (borderWidth or old and old.borderWidth)
            and (force or not old or old.borderWidth ~= borderWidth or old.castHeight ~= castHeight) then
            local borderHeight = not prepared and borderWidth and (height == 0 and borderHDelta or castHeight - setup.castBarHeight) or 0
            if not CastBorderSize(cast, setup, borderWidth or 0, borderHeight, prepared) then return end
        end
        if inset then
            G.Point(container, "BOTTOMLEFT", uf, "BOTTOMLEFT", inset, 0)
            G.Point(container, "BOTTOMRIGHT", uf, "BOTTOMRIGHT", prepared and prepared.right or -inset, 0)
            G.Point(health, "BOTTOMRIGHT", container, "TOPRIGHT", 0, setup.castBarToHealthBarSpacing)
            if force or not old or old.inset == nil or old.healthHeight ~= healthHeight then health:SetHeight(healthHeight) end
        end
        CastSize(container, cast, setup, castHeight, iconWidth, iconHeight, old, force, prepared and prepared.total)
        old = old or geometryRecords[uf] or {}
        geometryRecords[uf] = old
        old.inset, old.healthHeight, old.castHeight = inset, healthHeight, castHeight
        old.iconWidth, old.iconHeight, old.borderWidth = iconWidth, iconHeight, borderWidth
        state.geometry = old
    end
    return healthHeight
end
