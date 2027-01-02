local _, private = ...
local NS, Geometry = private.NS, private.Geometry
local Mode, Key = private.Mode, private.Key
local Public, Finite = NS.Public, NS.Finite
local Point, Offset, Accessible = Geometry.Point, Geometry.Offset, Geometry.Accessible
local CombatWritable, PointWritable = Geometry.CombatWritable, Geometry.CombatPointWritable
local CanAccess = private.CanAccessContext
local Parts, module = {}
private.PlateAnchors = Parts

function Parts.Bind(owner) module = owner end
local function Defer(uf) module.pendingPlates[uf] = true end

-- Only the horizontal points originate in XML. UpdateAnchors sets the
-- vertical point again, so keep its restore record for one rebuild only.
local function AuraAnchor(state, region, point, owner, relative, x, y, dx, dy, fixed, anchor, bar)
    if not anchor and dx == 0 and dy == 0 then return true end
    if not CanAccess(region) or not Public(owner) or not owner then return false end
    Geometry.SaveLink(state.links, region, point, owner, relative, x, y, nil, nil, fixed)
    if anchor then Point(region, point, bar, anchor, dx, dy)
    else Point(region, point, owner, relative, x + dx, y + dy) end
    return true
end

-- The native level frames and the Suite's own level number. The badge is
-- evaluated once per layout pass: Blizzard's name anchor and the control
-- aura reservation below depend on it too.
function Parts.Level(state, uf, prefix, plan, setup, config, force)
    local level = plan.Level
    local classic = Public(setup.useClassicHealthBar) and setup.useClassicHealthBar == true
    local namesOnly = private.HealthNameOnly(uf)
    namesOnly = Public(namesOnly) and namesOnly == true
    local badgeShown = Geometry.LevelBadgeShown(uf, uf.unit)
    local mode = NS.NameplateStyle.LevelMode(NS.Client.isForever, classic, true,
        config[Key[prefix].LevelEnabled], config.levelAppearance, badgeShown, namesOnly)
    local classicLevel = mode == "classic"
    Offset(state, uf.LevelFrame, classicLevel and level[1] or 0, classicLevel and level[2] or 0, force)
    local moveBadge = badgeShown == true and mode == "badge"
    Offset(state, uf.PlayerLevelDiffFrame, moveBadge and level[1] or 0, moveBadge and level[2] or 0, force)
    local ownLevel = mode == "number"
    Offset(state, module.levelLabels[uf], ownLevel and level[1] or 0, ownLevel and level[2] or 0, force)
    return badgeShown
end

local CONTROL_REGIONS = { "CrowdControlListFrame", "LossOfControlFrame" }
-- UpdateControlAnchors follows the shown level frame itself, including its
-- Classic inset. A hidden badge no longer needs room in the portable layout.
function Parts.Control(state, uf, plan, config)
    local control, container, auraFrame = plan.ControlAura, uf.HealthBarsContainer, uf.AurasFrame
    if not Public(auraFrame) then return Defer(uf) end
    if not auraFrame then return true end
    local badge = uf.PlayerLevelDiffFrame
    if not Public(badge) or badge and not Accessible(badge) then return Defer(uf) end
    local shown = badge and badge:IsShown()
    if not Public(shown) then return Defer(uf) end
    local owner = shown and badge or container
    local hide = shown and config.barGeometry == Mode.SAME_GEOMETRY and not private.Level.NativeBadgeVisible(uf)
    local anchor = control.anchor
    if not anchor and not hide and control[1] == 0 and control[2] == 0 then return true end
    if not CanAccess(auraFrame) or not CanAccess(container) then return Defer(uf) end
    local bar = anchor and container.healthBar
    if anchor and not CanAccess(bar) then return Defer(uf) end
    -- Older Retail only declares these points in XML. A recycled plate
    -- cannot rely on UpdateAnchors to rebuild them as Forever and 12.2 do.
    local rebuild = uf.UpdateControlAnchors
    if not Public(rebuild) then return Defer(uf) end
    local fixed = not NS.Client.isForever and not rebuild
    if fixed then owner = container end
    for _, key in ipairs(CONTROL_REGIONS) do
        local region = auraFrame[key]
        if CanAccess(region) then
            Geometry.SaveLink(state.links, region, "LEFT", owner, "RIGHT", 5, 0, nil, nil, fixed)
            if anchor then
                -- Players have one 30x30 LossOfControlFrame instead of a list.
                local single = key == "LossOfControlFrame"
                Point(region, "LEFT", bar, anchor, control[1] + (single and control.singleX or 0), control[2] + (single and control.singleY or 0))
            else
                Point(region, "LEFT", hide and container or owner, "RIGHT", 5 + control[1], control[2])
            end
        else
            return Defer(uf)
        end
    end
    return true
end

-- Resolve the native padding before moving either axis of the debuffs.
-- Above the health bar the name itself owns their vertical point.
function Parts.Rows(state, uf, plan, setup)
    local auras, buff, name, frame = plan.Auras, plan.Buffs, plan.Name, uf.AurasFrame
    if not Public(frame) then return Defer(uf) end
    if not frame then return true end
    local above = setup.unitNameAnchorStyle ~= 1
    local centered = state.nameAnchor and state.nameAnchor.centered
    local dx = auras[1] - (above and not centered and name[1] or 0)
    local dy = auras[2] - (above and name[2] or 0)
    local padding
    if auras.anchor or dx ~= 0 or dy ~= 0 then
        padding = GetCVarNumberOrDefault(NamePlateConstants.DEBUFF_PADDING_CVAR)
        if not Finite(padding) then return Defer(uf) end
    end
    if not padding and auras[1] == 0 and auras[2] == 0 and not plan.moveBuffs then return true end
    if not CanAccess(frame) then return Defer(uf) end
    local container, debuffs = uf.HealthBarsContainer, frame.DebuffListFrame
    local bar
    if auras.anchor or buff.anchor then
        if not CanAccess(container) then return Defer(uf) end
        bar = container.healthBar
        if not CanAccess(bar) then return Defer(uf) end
    end
    local ready = AuraAnchor(state, debuffs, "LEFT", container, "LEFT", 0, 0, auras[1], auras[2], true, auras.anchor, bar)
    if padding then
        local owner = above and uf.name or container and container.healthBar
        if auras.anchor then dx, dy = auras[1], auras[2] end
        if not AuraAnchor(state, debuffs, "BOTTOM", owner, "TOP", 0, padding, dx, dy, false, auras.anchor, bar) then ready = false end
    end
    if not AuraAnchor(state, frame.BuffListFrame, "RIGHT", uf.ClassificationFrame, "LEFT", -5, 0, buff[1], buff[2], true, buff.anchor, bar) then
        ready = false
    end
    if not ready then Defer(uf) end
    return ready
end

function Parts.Offsets(state, uf, plan, force, anchored, locked)
    local name, raid = plan.Name, plan.RaidIcon
    local namesOnly = private.HealthNameOnly(uf) == true
    if not locked or plan.moveHealth then Offset(state, uf.HealthBarsContainer, plan.Health[1], plan.Health[2], force) end
    if not anchored and (not locked or plan.moveName) then Offset(state, uf.name, name[1], name[2], force) end
    if not locked or plan.moveSoft then Offset(state, uf.SoftTargetFrame, plan.SoftTarget[1], plan.SoftTarget[2], force) end
    if not locked or plan.moveRaid or namesOnly and plan.moveName then
        local centered = state.nameAnchor and state.nameAnchor.centered
        Offset(state, uf.RaidTargetFrame, raid[1] - (namesOnly and not centered and name[1] or 0),
            raid[2] - (namesOnly and name[2] or 0), force)
    end
    if not locked or plan.moveClass then
        Offset(state, uf.ClassificationFrame and uf.ClassificationFrame.classificationIndicator,
            plan.Classification[1] - raid[1], plan.Classification[2] - raid[2], force)
    end
end

local function HasOffset(part)
    return part[1] ~= 0 or part[2] ~= 0
end

-- Compile once per settings view. Cast-only and HP-text-only plates can
-- skip the entire group, including region access and protection checks.
local grids = {}
Parts.grids = grids
local function NativeRows(plan, config, scope)
    local model, grid = NS.NameplateAuraDisplay
    local kind = model.Scope(scope)
    for _, row in ipairs(model.NativeRows) do
        local key = model.Prefix(kind, row)
        local layout = model.NativeLayout(config, key, row)
        if layout then
            local part = plan[row.element]
            part.anchor = layout.anchor
            if row.playerFrame then part.singleX, part.singleY = 30 * layout.x, 30 * layout.y end
            if layout.adjust then
                grid = grid or {}
                grid[row.key] = layout
            end
        end
    end
    grids[scope] = config.look ~= Mode.LOOK_BLIZZARD and config[plan.side] and grid or nil
end

-- Compute the bar geometry once per settings view. Blizzard reuses the setup
-- table and can replace individual values before the next CVAR_UPDATE.
local Style, HasSecret = NS.NameplateStyle, NS.HasSecretValues
local function BuildBars(plan, config, side)
    local s = NamePlateSetupOptions
    if not (NS.Client.requiresQuantityTag and HasSecret and plan.castLayout and config[side])
        or not Public(s) or not s or not Public(s.useClassicHealthBar) or not Public(s.useClassicCastBar)
        or not Public(s.spellNameInsideCastBar) or not NamePlateConstants then return end
    if not Geometry.SetupFinite(s) then return end
    local width = Geometry.NativeWidth(s.useClassicHealthBar == true)
    if not Finite(width) then return end
    local delta = plan.castWidth
    if plan.castWidthMode then delta = Geometry.CastWidthDelta(nil, s, config, plan) end
    if not Finite(delta) then return end
    local keys = Key[side]
    local height, icon = config[keys.CastHeight] or 0, config[keys.CastIconSize] or 0
    local same = config.barGeometry == Mode.SAME_GEOMETRY
    local custom = config.plateSize and config.plateSize > 1 and config.look ~= Mode.LOOK_BLIZZARD
    local classic = s.useClassicCastBar
    if classic and (not Finite(s.castBarBorderWidth) or not Finite(s.castBarBorderHeight)) then return end
    local bars = {
        h = s.horizontalScale, v = s.verticalScale, inset = s.insetWidth, gap = s.castBarToHealthBarSpacing,
        hp = s.healthBarHeight, ch = s.castBarHeight, iw = s.castIconWidth, ih = s.castIconHeight, width = width,
        healthClassic = s.useClassicHealthBar, classic = classic, inside = s.spellNameInsideCastBar,
        bw = classic and s.castBarBorderWidth, bh = classic and s.castBarBorderHeight,
        nativeStyle = same and Style.NativeStyleValue(config.nativeStyle),
        height = height, icon = icon, delta = delta, size = config.plateSize, mode = config.barGeometry, look = config.look,
    }
    local function Target(sized)
        local health, left, cast, w, y, border, dh = Geometry.BarTarget(s, config, sized, delta, height, icon)
        if not health or not left and height == 0 and icon == 0 and not border then return end
        local values = { inset = left, right = left and -left, hp = health, ch = cast, iw = w, ih = y,
            total = cast + (s.spellNameInsideCastBar and 0 or y), border = border, borderHeight = dh }
        if classic and border then
            values.borderW = s.castBarBorderWidth + border
            values.borderH = s.castBarBorderHeight + (height == 0 and dh or cast - s.castBarHeight)
        end
        if plan.resizeHealth then
            values.healthX, values.healthHeight = -plan.width, health + plan.height
        end
        return values
    end
    bars.normal = Target(custom)
    if custom then bars.nameOnly = Target(false) else bars.nameOnly = bars.normal end
    return bars
end

-- Compare the exact public inputs, never a table identity or a cached right
-- to touch a region. A matching tuple is finite by construction.
local function Matches(b, config, side, s)
    local h, v, inset, gap = s.horizontalScale, s.verticalScale, s.insetWidth, s.castBarToHealthBarSpacing
    local hp, ch, iw, ih = s.healthBarHeight, s.castBarHeight, s.castIconWidth, s.castIconHeight
    if HasSecret(h, v, inset, gap) or HasSecret(hp, ch, iw, ih)
        or h ~= b.h or v ~= b.v or inset ~= b.inset or gap ~= b.gap
        or hp ~= b.hp or ch ~= b.ch or iw ~= b.iw or ih ~= b.ih then return false end
    local classic, health, inside = s.useClassicCastBar, s.useClassicHealthBar, s.spellNameInsideCastBar
    if HasSecret(classic, health, inside) or classic ~= b.classic or health ~= b.healthClassic or inside ~= b.inside then return false end
    if classic then
        local bw, bh = s.castBarBorderWidth, s.castBarBorderHeight
        if HasSecret(bw, bh) or bw ~= b.bw or bh ~= b.bh then return false end
    end
    local width, keys = Geometry.NativeWidth(health == true), Key[side]
    return Public(width) and width == b.width and config.barGeometry == b.mode and config.plateSize == b.size
        and config.look == b.look and (config[keys.CastHeight] or 0) == b.height and (config[keys.CastIconSize] or 0) == b.icon
        and (not b.nativeStyle or Style.NativeStyleValue(config.nativeStyle) == b.nativeStyle)
end

-- Only containers need pixel anchors for an unshifted, fixed-width cast.
-- Resolve every write target at this binding, never retain access in the plan.
function Parts.CombatCast(uf, sizesOnly, classic)
    if not CombatWritable(uf) then return end
    local container, health = uf.CastBarsContainer, uf.HealthBarsContainer
    if not PointWritable(container) or not PointWritable(health) then return end
    local cast = container.castBar
    if not CombatWritable(cast, false, not sizesOnly) or not CombatWritable(cast.Icon, false, not sizesOnly) then return end
    if sizesOnly then
        if classic and not CombatWritable(cast.Border, true) then return end
    else
        if not CombatWritable(cast.Text, true) or not CombatWritable(cast.Border, true)
            or not CombatWritable(cast.BorderShield, true) or not CombatWritable(cast.CastTargetNameText, true, true) then return end
        local timer = module.castTimes[cast]
        if timer and not CombatWritable(timer.label, true) then return end
    end
    return container, health, cast
end

function Parts.ApplyBars(state, uf, setup, config, plan, nameOnly, force, checkAtWrite)
    local b = plan.bars
    if b then
        local target = b.normal
        if nameOnly then target = b.nameOnly end
        if target and (target.inset or not state.geometry) then
            if Matches(b, config, plan.side, setup) then
                local container, health, cast
                if checkAtWrite then
                    -- Already observed, bars only. No callback between preflight and write.
                    container, health, cast = Parts.CombatCast(uf, true, b.classic)
                    if not container then return nil, b.delta end
                else
                    container, health = uf.CastBarsContainer, uf.HealthBarsContainer
                    if not Accessible(container) or not Accessible(health) then return nil, b.delta end
                    cast = container.castBar
                    if not Accessible(cast) or not Accessible(cast.Icon) then return nil, b.delta end
                end
                return Geometry.WriteBars(state, uf, setup, container, health, cast, force, target.inset, target.hp,
                    target.ch, target.iw, target.ih, target.border, b.height, target.borderHeight, target), b.delta, target
            end
            plan.staleBars = true
        end
    end
    if checkAtWrite and not Parts.CombatCast(uf, true, setup.useClassicCastBar) then return end
    local delta = plan.castWidth
    if plan.castWidthMode then delta = Geometry.CastWidthDelta(uf, setup, config, plan) end
    if delta ~= nil then return Geometry.Apply(state, uf, setup, config, force, plan.side, delta, nameOnly), delta end
end

function Parts.PrepareBars(plan, config)
    plan.bars = BuildBars(plan, config, plan.side)
    plan.staleBars = NS.Client.requiresQuantityTag and HasSecret and plan.castLayout and not plan.bars or nil
end

-- CVars can change without a new options plan, including a Modern-to-Modern
-- switch with the same scale. Only the derived bar geometry needs refreshing.
function Parts.NativeSizeChanged(plans)
    if not NS.Client.requiresQuantityTag or not HasSecret then return end
    if NS.IsCombatLocked() then return end
    for scope, plan in pairs(plans) do
        if plan.castLayout then Parts.PrepareBars(plan, NS.NameplateKinds.Views[scope]) end
    end
end

function Parts.Plan(plan, config, side, scope)
    plan.side = side
    -- Capture shifts after the font baseline, before size/style also enable cast layout.
    -- Width changes and offsets from the previous unit still require the regular pass.
    plan.zeroCast = not plan.castLayout
    Geometry.PrepareCastOffsets(plan)
    plan.castWidth = config[Key[side].CastWidthDelta] or 0
    local widthMode = config[side .. "CastWidthMode"] or 1
    plan.castWidthMode = widthMode ~= 1 and widthMode or nil
    plan.sizesOnly = NS.Client.requiresQuantityTag and plan.zeroCast and not plan.castWidthMode and plan.castWidth == 0
    plan.castManualWidth = config[side .. "CastManualWidth"] or 160
    local zoom = config[side .. "CastIconZoom"] or 100
    plan.iconZoom = zoom > 100 and zoom or nil
    plan.iconBorder = config[side .. "CastIconBorder"] and (config[side .. "CastIconBorderSize"] or 1) or nil
    plan.iconBorderColor = config[side .. "CastIconBorderColor"] or "000000"
    plan.castIconStyle = plan.iconZoom or plan.iconBorder
    plan.castLayout = plan.castLayout or config.barGeometry == Mode.SAME_GEOMETRY or plan.sized
        or plan.castWidthMode or plan.castWidth ~= 0 or (config[Key[side].CastHeight] or 0) > 0
        or (config[Key[side].CastIconSize] or 0) > 0
    plan.resizeHealth = plan.width ~= 0 or plan.height ~= 0
    plan.healthOnly = not plan.castLayout and plan.resizeHealth
    plan.active = plan.active or plan.castLayout or plan.healthOnly or plan.castIconStyle
    Parts.PrepareBars(plan, config)
    NativeRows(plan, config, scope)
    plan.moveHealth, plan.moveSoft = HasOffset(plan.Health), HasOffset(plan.SoftTarget)
    plan.moveHealthText = HasOffset(plan.HealthText)
    plan.moveLevel = HasOffset(plan.Level)
    plan.moveName = HasOffset(plan.Name)
    plan.moveRaid = HasOffset(plan.RaidIcon)
    plan.moveClass = plan.Classification[1] ~= plan.RaidIcon[1] or plan.Classification[2] ~= plan.RaidIcon[2]
    plan.moveOffsets = plan.moveHealth or plan.moveSoft or plan.moveName or plan.moveRaid or plan.moveClass
    plan.moveControl = plan.ControlAura.anchor ~= nil or HasOffset(plan.ControlAura)
    plan.moveDebuffs = plan.Auras.anchor ~= nil or HasOffset(plan.Auras)
    plan.moveBuffs = plan.Buffs.anchor ~= nil or HasOffset(plan.Buffs)
    plan.active = plan.active or plan.moveControl or plan.moveDebuffs or plan.moveBuffs
    plan.mirror = side == "enemy" and config.enemyMirrorHeader == true
    plan.parts = plan.moveOffsets or plan.moveLevel or plan.moveControl or plan.moveDebuffs or plan.moveBuffs
        or plan.auraStyles or plan.mirror or plan.nameAnchor
end

local function OffsetsReady(uf, plan, anchored)
    if plan.moveHealth and not CombatWritable(uf.HealthBarsContainer) then return false end
    if not anchored and plan.moveName and not CombatWritable(uf.name) then return false end
    if plan.moveSoft and not CombatWritable(uf.SoftTargetFrame) then return false end
    if (plan.moveRaid or plan.moveName and private.HealthNameOnly(uf)) and not CombatWritable(uf.RaidTargetFrame, true) then return false end
    if plan.moveClass then
        local frame = uf.ClassificationFrame
        if not CombatWritable(frame, true) or frame and not CombatWritable(frame.classificationIndicator, true) then return false end
    end
    return true
end

local function RowsReady(uf, plan, setup)
    local frame = uf.AurasFrame
    if Public(frame) and not frame and not (plan.moveDebuffs or plan.moveBuffs) then return true end
    if not CombatWritable(frame) then return false end
    if (plan.Auras.anchor or plan.Buffs.anchor)
        and (not CombatWritable(uf.HealthBarsContainer) or not CombatWritable(uf.HealthBarsContainer.healthBar)) then return false end
    if plan.moveBuffs and (not PointWritable(frame.BuffListFrame) or not CombatWritable(uf.ClassificationFrame)) then return false end
    if plan.moveDebuffs or plan.moveName and setup.unitNameAnchorStyle ~= 1 then
        local container = uf.HealthBarsContainer
        if not PointWritable(frame.DebuffListFrame) or not CombatWritable(container) then return false end
        if setup.unitNameAnchorStyle == 1 then return CombatWritable(container.healthBar) end
        return CombatWritable(uf.name)
    end
    return true
end

-- Each group owns different points. A blocked group retries independently.
-- Mark it before invoking frame methods, which can re-enter UpdateAnchors.
function Parts.Combat(state, uf, plan, setup, config, lean, headerReady)
    local anchored = state.nameAnchor or state.header
    local nameReady = headerReady and (not plan.centerName or anchored)
    local ready = true
    if plan.moveOffsets and not state.offsetsDone then
        if (not plan.moveName or nameReady) and OffsetsReady(uf, plan, anchored) then
            state.offsetsDone = true
            Parts.Offsets(state, uf, plan, true, anchored, true)
        else
            ready = false
        end
    end
    if lean then return ready end
    if plan.moveLevel and not state.levelDone then
        if Public(setup.useClassicHealthBar) and CombatWritable(uf.LevelFrame, true)
            and CombatWritable(uf.PlayerLevelDiffFrame, true) and CombatWritable(module.levelLabels[uf], true) then
            state.levelDone = true
            Parts.Level(state, uf, plan.side, plan, setup, config, true)
        else
            ready = false
        end
    end
    -- A row following the name may only subtract a displacement that was applied.
    local followsName = plan.moveName and setup.unitNameAnchorStyle ~= 1
    if (plan.moveBuffs or plan.moveDebuffs or followsName) and not state.rowsDone then
        if (not followsName or nameReady and (anchored or state.offsetsDone)) and RowsReady(uf, plan, setup) then
            state.rowsDone = true
            if not Parts.Rows(state, uf, plan, setup) then state.rowsDone, ready = nil, false end
        else
            ready = false
        end
    end
    if plan.moveControl and not state.controlDone then
        if CombatWritable(uf.HealthBarsContainer) and CombatWritable(uf.PlayerLevelDiffFrame, true)
            and (not plan.ControlAura.anchor or CombatWritable(uf.HealthBarsContainer.healthBar)) and Geometry.CombatControlAuras(uf) then
            state.controlDone = true
            if not Parts.Control(state, uf, plan, config) then state.controlDone, ready = nil, false end
        else
            ready = false
        end
    end
    if plan.auraStyles and state.appliedStyle ~= plan.auraStyles or not plan.auraStyles and state.auraStyles then
        if Geometry.ApplyAuraStyles(state, uf, plan.auraStyles, CombatWritable) then
            state.appliedStyle = plan.auraStyles
        else
            ready = false
        end
    end
    return ready
end

-- Once the new binding owns the plate, dropping native geometry records
-- needs no frame access beyond the binding check. Every new write preflights.
function Parts.OnlyNative(state, uf)
    local unit = uf.unit
    return Public(unit) and type(unit) == "string" and module.activeUnits[unit] == uf
        and state.links.count == 0 and not next(state.offsets) and not state.auraStyles
        and not state.iconZoom and not state.castIconBorder and not state.combatCastWriting
end

-- Only records that survive a native SetUnit need a rollback on the next binding.
function Parts.CanRelease(state, uf)
    -- The combat check rejects forbidden frames before their first field read.
    if not CombatWritable(uf) then return false end
    local unit = uf.unit
    if not Public(unit) or type(unit) ~= "string" or module.activeUnits[unit] ~= uf then return false end
    if state.iconZoom or state.castIconBorder then
        local container = uf.CastBarsContainer
        if not CombatWritable(container) or not CombatWritable(container.castBar) then return false end
        if state.iconZoom and not CombatWritable(state.iconZoom.icon) then return false end
        if state.castIconBorder and not CombatWritable(state.castIconBorder.host) then return false end
    end
    for region in next, state.offsets do
        if not CombatWritable(region) then return false end
    end
    -- Fixed XML rows already pass the stronger point check before their styles.
    local links, row, other = state.links
    if links.hasFixed then
        for i = 1, links.count do
            local link = links[i]
            if link.nativeFixed then
                if not row and not CombatWritable(uf.AurasFrame) then return false end
                local region = link[1]
                if not PointWritable(region) or not CombatWritable(link[3]) then return false end
                row, other = region, row
            end
        end
    end
    if state.auraStyles then
        if not row and not CombatWritable(uf.AurasFrame) then return false end
        for frame in next, state.auraStyles do
            if frame ~= row and frame ~= other and not CombatWritable(frame) then return false end
        end
    end
    return true
end
