local _, private = ...
local NS, Geometry = private.NS, private.Geometry
local Mode, Key = private.Mode, private.Key
local Public, Finite = NS.Public, NS.Finite
local Point, Offset, Accessible = Geometry.Point, Geometry.Offset, Geometry.Accessible
local CombatWritable, PointWritable = Geometry.CombatWritable, Geometry.CombatPointWritable
local Parts, module = {}
private.PlateAnchors = Parts

function Parts.Bind(owner) module = owner end
local function Defer(uf) module.pendingPlates[uf] = true end

-- Only the horizontal points originate in XML. UpdateAnchors sets the
-- vertical point again, so keep its restore record for one rebuild only.
local function AuraAnchor(state, region, point, owner, relative, x, y, dx, dy, fixed)
    if dx == 0 and dy == 0 then return true end
    if not Public(region) or not Accessible(region) or not Public(owner) or not owner then return false end
    Geometry.SaveLink(state.links, region, point, owner, relative, x, y, nil, nil, fixed)
    Point(region, point, owner, relative, x + dx, y + dy)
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
    if not hide and control[1] == 0 and control[2] == 0 then return true end
    for _, key in ipairs(CONTROL_REGIONS) do
        local region = auraFrame[key]
        if Public(region) and Accessible(region) then
            Geometry.SaveLink(state.links, region, "LEFT", owner, "RIGHT", 5, 0)
            Point(region, "LEFT", hide and container or owner, "RIGHT", 5 + control[1], control[2])
        else
            Defer(uf)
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
    if dx ~= 0 or dy ~= 0 then
        padding = GetCVarNumberOrDefault(NamePlateConstants.DEBUFF_PADDING_CVAR)
        if not Finite(padding) then return Defer(uf) end
    end
    local container, debuffs = uf.HealthBarsContainer, frame.DebuffListFrame
    local ready = AuraAnchor(state, debuffs, "LEFT", container, "LEFT", 0, 0, auras[1], auras[2], true)
    if padding then
        local owner = above and uf.name or container and container.healthBar
        if not AuraAnchor(state, debuffs, "BOTTOM", owner, "TOP", 0, padding, dx, dy) then ready = false end
    end
    if not AuraAnchor(state, frame.BuffListFrame, "RIGHT", uf.ClassificationFrame, "LEFT", -5, 0, buff[1], buff[2], true) then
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
function Parts.Plan(plan, config, side)
    plan.side = side
    plan.moveHealth, plan.moveSoft = HasOffset(plan.Health), HasOffset(plan.SoftTarget)
    plan.moveHealthText = HasOffset(plan.HealthText)
    plan.moveLevel = HasOffset(plan.Level)
    plan.moveName = HasOffset(plan.Name)
    plan.moveRaid = HasOffset(plan.RaidIcon)
    plan.moveClass = plan.Classification[1] ~= plan.RaidIcon[1] or plan.Classification[2] ~= plan.RaidIcon[2]
    plan.moveOffsets = plan.moveHealth or plan.moveSoft or plan.moveName or plan.moveRaid or plan.moveClass
    plan.moveControl = HasOffset(plan.ControlAura)
    plan.moveDebuffs, plan.moveBuffs = HasOffset(plan.Auras), HasOffset(plan.Buffs)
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
            and Geometry.CombatControlAuras(uf) then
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

-- Only records that survive a native SetUnit need a rollback on the next
-- binding. No writes on the retired plate or on a protected destination.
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
    -- No writes during preflight. The two fixed XML rows (buffs and
    -- debuffs) already pass the stronger point check before their styles.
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
