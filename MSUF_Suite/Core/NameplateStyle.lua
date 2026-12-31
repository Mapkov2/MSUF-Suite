local _, NS = ...
-- Presentation shared by the native skin and its options preview. Loading
-- this file creates no frames, hooks, timers or event listeners.
local Style = {}

function Style.CastFillColors(cast, locked)
    local bridge = NS.HostBridge
    local resolve = bridge and bridge.SharedCastFillColors
    local r, g, b, nr, ng, nb
    if resolve then r, g, b, nr, ng, nb = resolve() end
    if cast and cast ~= "" then r, g, b = NS.RGB(cast) end
    if locked and locked ~= "" then nr, ng, nb = NS.RGB(locked) end
    return r or 1, g or .84, b or .2, nr or .62, ng or .62, nb or .62
end

function Style.SharedCastColor()
    local r, g, b = Style.CastFillColors()
    return r, g, b
end

function Style.SharedLockedCastColor() return select(4, Style.CastFillColors()) end

function Style.SharedCastbar(look, config)
    local bridge = NS.HostBridge
    if look == 2 or not (bridge and bridge.SharedCastbarStyle) then return end
    local style = bridge.SharedCastbarStyle()
    if style and config and (config.castOutlineSize or config.castOutlineColor) then NS.NameplateCastWarning.ApplyBorder(style, config) end
    return style
end

NS.NameplateStyle = Style
-- Nameplate indicators with data available for the plate's own unit token.
-- The menu and preview share the same labels, artwork and default placement.
Style.Status = {
    { key = "StatusLeader", label = "Leader icon", player = true, side = "friendly", texture = "Interface\\GroupFrame\\UI-Group-LeaderIcon", x = -30 },
    { key = "StatusAssist", label = "Assist icon", player = true, side = "friendly", texture = "Interface\\GroupFrame\\UI-Group-AssistantIcon", x = -14 },
    { key = "StatusRace", label = "Race text", player = true, sample = "Tauren", x = 16, y = 29 },
    { key = "StatusClass", label = "Class text", player = true, sample = "Warrior", x = 16, y = 14 },
    { key = "StatusGroup", label = "Raid group", player = true, side = "friendly", sample = "4", x = 48 },
    { key = "StatusDead", label = "Dead / offline text", sample = "Dead", anchor = 5, y = 0 },
    { key = "StatusGhost", label = "Ghost text", player = true, sample = "Ghost", anchor = 5, y = -15 },
    { key = "StatusAFK", label = "AFK text", player = true, sample = "AFK", x = -30, y = 26 },
    { key = "StatusAFKTimer", label = "AFK timer", player = true, sample = "5:00", x = -30, y = 13 },
    { key = "StatusDND", label = "DND text", player = true, sample = "DND", x = -78, y = 13 },
    { key = "StatusCombat", label = "Combat icon", atlas = "UI-HUD-UnitFrame-Player-CombatIcon", x = -46 },
    { key = "StatusRez", label = "Incoming resurrection", player = true, texture = "Interface\\RaidFrame\\Raid-Icon-Rez", x = -62 },
    { key = "StatusPvP", label = "PvP flag", player = true, texture = "Interface\\TargetingFrame\\UI-PVP-Horde", x = 32 },
    { key = "StatusBossNumber", label = "Boss number", side = "enemy", sample = "1", anchor = 3, x = 0 },
}
Style.StatusByKey = {}
for _, item in ipairs(Style.Status) do Style.StatusByKey[item.key] = item end

function Style.StatusSupported(item, side)
    return (not item.side or item.side == side) and (not item.forever or NS.Client.isForever)
end

function Style.StatusAnchor(index) return NS.AnchorPoints[index] end

function Style.StatusPoint(config, prefix, item)
    local key = prefix .. item.key
    local point = NS.AnchorPoints[config[key .. "Anchor"] or item.anchor or 2] or "TOP"
    return point, config[key .. "OffsetX"] or item.x or 0, config[key .. "OffsetY"] or item.y or 9
end

-- Blizzard's array CVars store six bits per data byte after a version byte.
-- Keep one decoder for the runtime and preview; callers choose their flags.
function Style.CVarFlags(value)
    if not NS.Public(value) or type(value) ~= "string" or #value == 0 then return nil end
    local byte = value:byte(2) or 64
    if byte < 64 or byte > 127 then return nil end
    return byte - 64
end
function Style.NativeBit(cvar, index, fallback)
    local flags = Style.CVarFlags(C_CVar.GetCVar(cvar))
    if flags == nil then return fallback end
    return math.floor(flags / 2 ^ (index - 1)) % 2 == 1
end
function Style.NativeToggle(cvar, fallback)
    local value = C_CVar.GetCVar(cvar)
    if not NS.Public(value) or type(value) ~= "string" then return fallback end
    local number = tonumber(value)
    if number then return number > 0 end
    return value ~= "0"
end
-- Offset keys describe existing Blizzard regions, relative to their native
-- layout. The same descriptors drive the settings and preview handles.
Style.Elements = {
    { key = "Name", label = "Name", section = "enemy" },
    { key = "Level", label = "Level", section = "enemy" },
    { key = "HealthText", label = "Health text", section = "enemy" },
    { key = "Cast", label = "Castbar", section = "castbar" },
    { key = "CastText", label = "Spell name", section = "castbar" },
    { key = "CastTime", label = "Cast time", section = "castbar" },
    { key = "Auras", label = "Auras", section = "enemy" },
    { key = "RaidIcon", label = "Raid marker", section = "enemy" },
    { key = "Classification", label = "Blizzard elite / rare icon", section = "enemy" },
    { key = "CastIcon", label = "Blizzard spell icon", section = "castbar" },
    { key = "CastShield", label = "Blizzard interrupt shield", section = "castbar" },
    { key = "CastTarget", label = "Spell target", section = "castbar" },
    { key = "Health", label = "Health bar", section = "enemy" },
    { key = "Buffs", label = "Buffs", section = "auras" },
    { key = "ControlAura", label = "Control effect", section = "auras" },
    { key = "SoftTarget", label = "Soft target icon", section = "signals" },
}
-- control: the whole label of the group's control switch, translated as one
-- text so each language keeps its own word order.
Style.AuraGroups = {
    { key = "enemyNpc", label = "Enemy NPC", control = "Enemy NPC Crowd control",
      cvar = "nameplateEnemyNpcAuraDisplay" },
    { key = "enemyPlayer", label = "Enemy player", control = "Enemy player Loss of control",
      cvar = "nameplateEnemyPlayerAuraDisplay" },
    { key = "friendlyPlayer", label = "Friendly player", control = "Friendly player Loss of control",
      cvar = "nameplateFriendlyPlayerAuraDisplay" },
}
Style.AuraCVar = {}
for _, group in ipairs(Style.AuraGroups) do Style.AuraCVar[group.key] = group.cvar end
Style.AuraBits = { Buffs = 1, Debuffs = 2, Control = 3 }

-- The active Blizzard setup is authoritative for the preview. A profile
-- choice can be ahead of the CVar update that has reached visible plates.
function Style.NativeStyleValue(choice)
    local value = C_CVar.GetCVar("nameplateStyle")
    if NS.Public(value) then
        local number = tonumber(value)
        if number and number >= 0 and number <= 6 then return number end
    end
    if type(choice) == "number" and choice >= 2 and choice <= 8 then return choice - 2 end
    return 0
end

function Style.ClassicNativePlate(choice)
    local classic = NamePlateSetupOptions.useClassicHealthBar
    if NS.Public(classic) and type(classic) == "boolean" then return classic end
    return Style.NativeStyleValue(choice) == 6
end

-- The native badge can replace the Suite number. Its space in the native
-- layout is independent from its visibility when a skin hides it.
function Style.LevelMode(forever, classic, styled, enabled, appearance, badgeShown, namesOnly)
    if namesOnly or styled and not enabled then return end
    if forever then
        if not styled or appearance == 2 then return badgeShown ~= false and "badge" or nil end
    elseif classic then
        return "classic"
    elseif badgeShown ~= false then
        return "badge"
    elseif not styled or not enabled then
        return
    end
    return "number"
end

-- Blizzard's NamePlateConstants.NAME_PLATE_SCALES / NAME_PLATE_SCALES_CLASSIC_STYLE
-- (Gethe/wow-ui-source live 1b7e7107d1f4 and forever d3c9f5a2632e), indexed by choice 2..6 (Small..Huge).
local PLATE_SCALES = {
    [2] = { 0.75, 0.8, 0.8, 0.75 },
    [3] = { 1, 1, 1, 1 },
    [4] = { 1.25, 1.25, 1.25, 1.25 },
    [5] = { 1.4, 1.4, 1.4, 1.4 },
    [6] = { 1.6, 1.6, 1.6, 1.6 },
}
local CLASSIC_SMALL_SCALE = { 0.8, 0.8, 0.8, 0.8 }

function Style.PlateScaleData(choice, classic)
    if choice == 2 and classic then return CLASSIC_SMALL_SCALE end
    return PLATE_SCALES[choice]
end

-- The scales of a type's own nameplate size (nil while it follows Blizzard's) and their ratio to Blizzard's current one.
local function OwnSize(config, classic)
    local choice = config and config.look ~= 2 and config.plateSize
    return type(choice) == "number" and Style.PlateScaleData(choice, classic) or nil
end
function Style.HasPlateSize(config) return OwnSize(config) ~= nil end

function Style.PlateScale(config, classic, nativeH, nativeV)
    local data = OwnSize(config, classic)
    if data then return data[1], data[2], true end
    return nativeH, nativeV, false
end

function Style.NativeSizeChoice(config)
    local choice = config and config.nativeSize
    if type(choice) == "number" and PLATE_SCALES[choice] then return choice end
    local value = C_CVar.GetCVar("nameplateSize")
    local number = NS.Public(value) and tonumber(value)
    if number and PLATE_SCALES[number + 1] then return number + 1 end
    return 3
end

local function SizeRatio(data, config, classic, axis)
    return data[axis] / Style.PlateScaleData(Style.NativeSizeChoice(config), classic)[axis]
end

function Style.PlateAuraRatio(config)
    if not Style.HasPlateSize(config) then return 1 end
    local classic = Style.ClassicNativePlate(config.nativeStyle)
    return SizeRatio(OwnSize(config, classic), config, classic, 4)
end

function Style.ScaleFontSize(baseSize, config, classic, nativeFallback)
    local data = OwnSize(config, classic)
    if not data then return baseSize end
    local size = type(baseSize) == "number" and baseSize > 0 and baseSize * SizeRatio(data, config, classic, 2)
        or (nativeFallback or 12) * data[2]
    return math.max(6, math.min(64, math.floor(size + 0.5)))
end

-- The setting that ScaleFontSize draws at this size.
function Style.UnscaledFontSize(size, config, classic)
    local data = OwnSize(config, classic)
    return data and math.floor(size / SizeRatio(data, config, classic, 2) + 0.5) or size
end

-- Stable Retail geometry for portable profiles. The native clients use
-- different constants (upstream/live vs upstream/forever Camelot); offsets
-- alone cannot carry a plate's dimensions between them. Preview and runtime
-- share these bases and still use Blizzard's selected size scales.
function Style.BarWidth(classic, horizontal)
    return (classic and 152 or 230) * horizontal
end

-- A staged style belongs to the preset, before its CVars take effect.
function Style.BarDimensions(mode, choice, horizontal, vertical, stagedStyle)
    if mode ~= 2 then return end
    local style = stagedStyle or Style.NativeStyleValue(choice)
    local classic = stagedStyle == 6 or stagedStyle == nil and Style.ClassicNativePlate(choice)
    local health = not classic and (style == 0 or style == 2 or style == 3) and 20 or 10
    local cast = not classic and (style == 2 or style == 4) and 16 or 10
    return Style.BarWidth(classic, horizontal), health * vertical,
        cast * vertical, (classic and 14 or 12) * vertical
end

-- Target container inset and bar heights for one plate type (uniform barGeometry and/or per-type plateSize).
-- Returns nil inset when the plate matches Blizzard's current setup dimensions.
function Style.PlateGeometry(config, setup, nativeWidth, ignorePlateSize)
    local h, choice = setup.horizontalScale, not ignorePlateSize and config.plateSize or nil
    local custom = choice and choice > 1 and config.look ~= 2
    if not custom then
        local totalWidth, healthHeight, castHeight, iconHeight = Style.BarDimensions(2, config.nativeStyle, h, setup.verticalScale)
        return setup.insetWidth + (nativeWidth * h - totalWidth) / 2, healthHeight, castHeight, iconHeight, iconHeight, true
    end
    local classic, v = setup.useClassicHealthBar == true, setup.verticalScale
    local data = choice == 2 and classic and CLASSIC_SMALL_SCALE or PLATE_SCALES[choice]
    local targetH, targetV = data and data[1] or h, data and data[2] or v
    local borderDelta, borderHDelta
    if setup.useClassicCastBar then
        if h > 0 and targetH ~= h and NS.Finite(setup.castBarBorderWidth) then
            borderDelta = setup.castBarBorderWidth * (targetH / h - 1)
        end
        if v > 0 and targetV ~= v and NS.Finite(setup.castBarBorderHeight) then
            borderHDelta = setup.castBarBorderHeight * (targetV / v - 1)
        end
    end
    if config.barGeometry == 2 then
        local totalWidth, healthHeight, castHeight, iconHeight = Style.BarDimensions(2, config.nativeStyle, targetH, targetV)
        return (nativeWidth * h - (totalWidth - 24 * targetH)) / 2, healthHeight, castHeight, iconHeight, iconHeight, true, borderDelta, borderHDelta
    end
    if targetH ~= h or targetV ~= v then
        local ratioV = v > 0 and targetV / v or 1
        local baseInset = h > 0 and setup.insetWidth / h or 12
        return (nativeWidth * h - (nativeWidth - 2 * baseInset) * targetH) / 2,
            setup.healthBarHeight * ratioV, setup.castBarHeight * ratioV,
            setup.castIconWidth * ratioV, setup.castIconHeight * ratioV, false, borderDelta, borderHDelta
    end
    return nil, setup.healthBarHeight, setup.castBarHeight, setup.castIconWidth, setup.castIconHeight, false
end

function Style.NameOnlyExtraWidth(config, setup, nativeWidth)
    local h, choice = setup.horizontalScale, config.plateSize
    if not choice or choice <= 1 or config.look == 2 or not NS.Finite(h) or not NS.Finite(nativeWidth)
        or not NS.Public(setup.useClassicHealthBar) then return 0 end
    local classic = setup.useClassicHealthBar == true
    local data = choice == 2 and classic and CLASSIC_SMALL_SCALE or PLATE_SCALES[choice]
    if not data or data[1] <= h then return 0 end
    local base = config.barGeometry == 2 and Style.BarWidth(classic, 1) or nativeWidth
    return (base - 24) * (data[1] - h) / 2
end

function Style.CastWidth(base, health, mode, manual, delta)
    if mode == 2 then return math.max(30, health) end
    if mode == 3 then return math.max(30, manual) end
    return base + delta
end

-- The Modern artwork extends left/top by 2/3 and right/bottom by 6/6.
-- Move only the rendered corners. The selection border still anchors to
-- the unchanged native region.
function Style.FitModernHealthBackground(texture, fit)
    local left, top, right, bottom = 0, 0, 0, 0
    if fit then left, top, right, bottom = 2, -3, -6, 6 end
    texture:SetVertexOffset(1, left, top)     -- upper left
    texture:SetVertexOffset(2, left, bottom)  -- lower left
    texture:SetVertexOffset(3, right, top)    -- upper right
    texture:SetVertexOffset(4, right, bottom) -- lower right
end

-- Zero keeps the native height or icon dimensions.
function Style.CastDimensions(height, icon, castHeight, iconWidth, iconHeight)
    if type(height) == "number" and height > 0 then castHeight = height end
    if type(icon) == "number" and icon > 0 then iconWidth, iconHeight = icon, icon end
    return castHeight, iconWidth, iconHeight
end
-- The native percent-only header can be mirrored without reading its text.
function Style.MirrorHeader(enabled, mode, anchor, namesOnly)
    return enabled == true and mode == 2 and anchor == 2 and namesOnly == false
end

function Style.PlaceMirroredHeader(name, value, health, container, spacing, nx, ny, hx, hy, point, nameWidth)
    name:ClearAllPoints()
    value:ClearAllPoints()
    point(value, "BOTTOMLEFT", health, "TOPLEFT", 4 + hx, 2 + hy)
    if nameWidth then
        point(name, "BOTTOMLEFT", container, "TOPRIGHT", -4 + nx - nameWidth, spacing + ny)
    else
        point(name, "BOTTOMLEFT", value, "BOTTOMRIGHT", 2 + nx - hx, ny - hy)
    end
    point(name, "BOTTOMRIGHT", container, "TOPRIGHT", -4 + nx, spacing + ny)
end

-- Pre-geometry Mapko exports used Custom; compare the settings they actually carried.
local function UsedMapkoGeometry(plates, kind)
    local Kinds, look = NS.NameplateKinds, NS.SuiteCatalog.nameplates.look
    local selector = Kinds.Key(kind, "look")
    if plates[selector] ~= 3 then return plates[selector] == 4 end
    local geometry, level = Kinds.Key(kind, "barGeometry"), Kinds.Key(kind, "levelAppearance")
    -- These source selectors were introduced after the pre-geometry exports. Earlier
    -- migrations fill them from the host, so their values cannot identify the original look.
    local bars, saved = Kinds.Key(kind, "barsOverride"), Kinds.Key(kind, "barsOverrideSaved")
    local aggro = Kinds.Key(kind, "highlightAggroOverride")
    for key, value in pairs(look.presets[4]) do
        local owner = look.keyFor(key)
        if (owner == nil or owner == selector) and key ~= geometry and key ~= level
            and key ~= bars and key ~= saved and key ~= aggro
            and plates[key] ~= nil and plates[key] ~= value then return false end
    end
    return true
end

function Style.RepairGeometry(modules)
    local plates, Kinds = modules.nameplates, NS.NameplateKinds
    if type(plates) ~= "table" or not next(plates) then return end
    for _, kind in ipairs(Kinds.List) do
        local key = Kinds.Key(kind, "barGeometry")
        if plates[key] == nil then plates[key] = UsedMapkoGeometry(plates, kind) and 2 or 1 end
    end
end
-- Stable order: the first seven entries were already stored as preview choices.
Style.Roles = {
    { key = "Melee", label = "Melee", sample = "Mire Laborer", color = "be301d" },
    { key = "Caster", label = "Caster", sample = "Dungeoneer's Trainee", color = "00bfff" },
    { key = "Miniboss", label = "Rare / lieutenant", sample = "Rare Enemy", color = "9370db" },
    { key = "Boss", label = "Boss", sample = "Boss Enemy", color = "ff00ff" },
    { key = "Quest", label = "Quest", sample = "Quest Enemy", color = "ff7e00" },
    { key = "Tapped", label = "Tapped", sample = "Tapped Enemy", color = "6e6e6e" },
    { key = "Focus", label = "Focus", sample = "Focused Enemy", color = "ff00ff" },
    { key = "Neutral", label = "Neutral", sample = "Neutral Enemy", color = "e5db00" },
    { key = "Trivial", label = "Trivial", sample = "Minor Enemy", color = "be301d" },
    { key = "ThreatLost", label = "Threat lost / taking aggro", sample = "Loose Enemy", color = "dd6f00" },
    { key = "ThreatWarning", label = "Threat warning", sample = "Unstable Aggro", color = "ffe93a" },
    { key = "TankMode", label = "Tank safe", sample = "Tank Enemy", color = "26d9ff" },
    { key = "OtherTank", label = "Held by another tank", sample = "Offtank Enemy", color = "3fc77a" },
}
Style.RoleLabels = {}
for index, role in ipairs(Style.Roles) do Style.RoleLabels[index] = role.label end
Style.Outline = { "OUTLINE", "THICKOUTLINE", "", "OUTLINE,SLUG", "THICKOUTLINE,SLUG", "MONOCHROME,OUTLINE" }
Style.OutlineLabels = { "Outline", "Thick outline", "None", "Outline + SLUG", "Thick outline + SLUG", "Monochrome outline", "Same as MSUF" }
for _, option in ipairs({
    { "Monochrome", "MONOCHROME" }, { "Monochrome thick outline", "THICKOUTLINE,MONOCHROME" },
    { "SLUG", "SLUG" }, { "Monochrome + SLUG", "MONOCHROME,SLUG" },
    { "Monochrome outline + SLUG", "OUTLINE,MONOCHROME,SLUG" },
    { "Monochrome thick outline + SLUG", "THICKOUTLINE,MONOCHROME,SLUG" },
}) do
    local index = #Style.OutlineLabels + 1
    Style.OutlineLabels[index], Style.Outline[index] = option[1], option[2]
end
Style.AnchorLabels, Style.Anchors = { "Default" }, {}
for index, point in ipairs(NS.AnchorPoints) do
    Style.AnchorLabels[index + 1], Style.Anchors[index + 1] = NS.AnchorLabels[index], point
end
Style.TargetAtlases = {
    { "common-icon-forwardarrow", true },
    { "CovenantSanctum-Renown-Arrow", false },
    { "CovenantSanctum-Renown-DoubleArrow", false },
    { "CovenantSanctum-Renown-DoubleArrow-Hover", false },
    { "gearupdate-arrow-bullet-point", true },
    { "shop-header-arrow-hover", false },
    { "wowlabs-spectatecycling-arrowright", true },
    { "pvptalents-selectedarrow", true },
}
Style.TargetLabels = { "MSUF double arrow", "Forward arrow", "Renown arrow", "Renown double arrow",
    "Renown double arrow glow", "Bullet arrow", "Shop arrow", "Spectate arrow", "MSUF border",
    "MSUF arrow", "MSUF triple arrow", "MSUF diamond", "MSUF cross", "MSUF border + arrow", "PvP talent arrow",
    "MSUF Slim", "MSUF Bold", "MSUF Precision", "MSUF Hollow", "MSUF Brackets", "MSUF Corners", "MSUF Notch",
    "MSUF Contrast", "MSUF Split", "MSUF Crown" }
Style.MarkerLabels = { "Diamond", "MSUF arrow", "MSUF double arrow", "MSUF triple arrow" }
for i = 16, #Style.TargetLabels do
    Style.MarkerLabels[i - 11] = Style.TargetLabels[i]
end
Style.MarkerLabels[15] = "MSUF cross"
-- Keep the saved shape indices. The old Off slot now uses the default shape when enabled.
Style.HoverLabels = { "Default" }
for i, label in ipairs(Style.MarkerLabels) do Style.HoverLabels[i + 1] = label end

local TARGET_SHAPES = { [1] = "DOUBLE_ARROW", [9] = "BORDER", [10] = "ARROW", [11] = "TRIPLE_ARROW",
    [12] = "DIAMOND", [13] = "CROSS", [14] = "BORDER_ARROW" }
Style.TargetDirections = { "RIGHT", "LEFT", "UP", "DOWN" }
Style.TargetLayouts = { "SINGLE", "BOTH_IN", "BOTH_OUT" }

function Style.TargetConfig(config, barSettings, side)
    local size = config.enemyTargetMarkerSize or 16
    local r, g, b = NS.RGB(config.enemyTargetColor or "ffffff")
    local layout = Style.TargetLayouts[config.enemyTargetLayout or 2]
    local anchor = NS.AnchorPoints[config.enemyTargetAnchor or 4] or "LEFT"
    -- Keep saved pair spacing as the base for the two independent offsets.
    local x, y = config.enemyTargetOffsetX or 0, config.enemyTargetOffsetY or 0
    local gap = config.enemyTargetGap or 3
    if layout ~= "SINGLE" or anchor == "LEFT" then
        x = x - size - gap
    elseif gap ~= 3 then
        -- Other single anchors were centered on their point before adjustable spacing.
        if anchor:find("RIGHT", 1, true) then x = x + gap - 3
        elseif anchor:find("LEFT", 1, true) then x = x - gap + 3 end
        if anchor:find("TOP", 1, true) then y = y + gap - 3
        elseif anchor:find("BOTTOM", 1, true) then y = y - gap + 3 end
    end
    local height = config.enemyTargetLockRatio == false and config.enemyTargetHeight or size
    local custom = height ~= size or config.enemyTargetOutline or (config.enemyTargetOpacity or 100) ~= 100
    return {
        arrowHeight = height, shape = config.enemyTargetStyle or 1, custom = custom,
        targetLockPulse = config.enemyTargetLockPulse == true,
        outline = config.enemyTargetOutline and (config.enemyTargetOutlineColor or "000000"),
        opacity = (config.enemyTargetOpacity or 100) / 100,
        bossTarget = true, bossTargetStyle = TARGET_SHAPES[config.enemyTargetStyle or 1] or "ARROW",
        bossTargetSize = size, bossTargetLayout = layout, bossTargetAnchor = anchor,
        bossTargetDirection = Style.TargetDirections[config.enemyTargetDirection or 1],
        bossTargetX = x, bossTargetY = y,
        primaryX = x + (config.enemyTargetPrimaryOffsetX or 0), primaryY = y + (config.enemyTargetPrimaryOffsetY or 0),
        mirrorX = -x + (config.enemyTargetMirrorOffsetX or 0), mirrorY = y + (config.enemyTargetMirrorOffsetY or 0),
        bossTargetR = r, bossTargetG = g, bossTargetB = b,
        -- Append new choices without renumbering saved MSUF shape choices 9-14.
        atlas = not TARGET_SHAPES[config.enemyTargetStyle or 1]
            and Style.TargetAtlases[config.enemyTargetStyle == 15 and 8 or (config.enemyTargetStyle or 1) - 1] or nil,
        color = config.enemyTargetColor or "ffffff",
        hideBorder = config.hideTargetBorder or Style.OutlineOff(barSettings or config, side or "enemy"),
    }
end

local function TargetLevelGaps(marker, cfg, rightGap, leftGap, reanchored)
    if not marker then return end
    local paired = cfg.bossTargetLayout ~= "SINGLE"
    local anchor = cfg.bossTargetAnchor or "LEFT"
    local primary = 0
    if paired or anchor:find("LEFT", 1, true) then primary = -(leftGap or 0)
    elseif anchor:find("RIGHT", 1, true) then primary = rightGap or 0 end
    local scale = marker._scale or 1
    local x = (cfg.primaryX - (marker._leftExtent or 0)) * scale + primary
    local y = cfg.primaryY * scale
    if reanchored or marker._suiteTargetX ~= x or marker._suiteTargetY ~= y then
        marker:SetPointsOffset(x, y)
        marker._suiteTargetX, marker._suiteTargetY = x, y
    end
    local mirror = marker.mirror
    if mirror and paired then
        local mx = (cfg.mirrorX + (marker._rightExtent or 0)) * scale + (rightGap or 0)
        local my = cfg.mirrorY * scale
        if reanchored or mirror._suiteTargetX ~= mx or mirror._suiteTargetY ~= my then
            mirror:SetPointsOffset(mx, my)
            mirror._suiteTargetX, mirror._suiteTargetY = mx, my
        end
    end
end

-- The MSUF boss renderer writes only to our host, never to the native frame.
function Style.PaintTarget(visual, owner, visible, cfg, parent, rightLevelGap, leftLevelGap)
    local host = visual.targetHost
    if visual.targetPulsed and (not visible or not cfg.targetLockPulse) then
        host.lockFlash:Stop()
        visual.targetPulsed = nil
    end
    if not visible then
        if visual.targetShown ~= false and host then host:Hide() end
        visual.targetShown = false
        return
    end
    local indicator = NS.HostBridge.BossTargetIndicator()
    if not indicator then return end
    if not host then
        host = CreateFrame("Frame", nil, parent or owner)
        host:SetAllPoints(owner)
        host:EnableMouse(false)
        visual.targetHost, visual.targetBorder = host, Style.CreateBorder(host)
    end
    if visual.targetShown ~= true then
        host:Show()
        visual.targetShown = true
        if cfg.targetLockPulse then
            Style.Decor.LockTarget(host)
            visual.targetPulsed = true
        end
    end
    local previous = visual.targetConfig
    if previous == cfg then
        local marker = indicator.HasMarker(cfg) and host._msufBossTargetIndicator or nil
        TargetLevelGaps(marker, cfg, rightLevelGap, leftLevelGap)
        return marker
    end
    visual.targetConfig = cfg
    if previous and host._msufBossTargetIndicator and (previous.atlas ~= cfg.atlas
        or (previous.custom or previous.shape == 9) and not cfg.custom and (cfg.shape == 12 or cfg.shape == 13)) then
        -- Core must redraw the original lines after an outlined diamond or cross.
        host._msufBossTargetIndicator._style = nil
    end
    if not cfg.hideBorder and indicator.HasBorder(cfg) then
        Style.PaintBorder(visual.targetBorder, host, 1, cfg.color)
    elseif visual.targetBorder.borderShown then
        Style.PaintBorder(visual.targetBorder, host, 0)
    end
    local marker = indicator.Apply(host, cfg, 1)
    if not marker then return end
    marker:Show()
    local paired = cfg.bossTargetLayout ~= "SINGLE"
    local direction = paired and (cfg.bossTargetLayout == "BOTH_OUT" and "LEFT" or "RIGHT") or cfg.bossTargetDirection
    Style.Decor.TargetArt(marker, direction, cfg)
    if paired then Style.Decor.TargetArt(marker.mirror, direction == "RIGHT" and "LEFT" or "RIGHT", cfg) end
    -- Camelot's native level badge sits on the right. The base client can
    -- place its player level indicator on the left.
    TargetLevelGaps(marker, cfg, rightLevelGap, leftLevelGap, true)
    return marker
end
Style.Markers = {
    elite = { anchor = "LEFT", atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star" },
    quest = { anchor = "CENTER", atlas = "QuestNormal" },
}

-- Core media helpers are available before any optional module is loaded.
Style.ResolveFont = NS.ResolveFont

function Style.Font(key)
    if key == "" and type(_G.MSUF_GetFontPath) == "function" then
        local path = _G.MSUF_GetFontPath()
        if NS.Public(path) and type(path) == "string" then return path end
    end
    return Style.ResolveFont(key)
end

function Style.FontFlags(choice)
    if choice == 7 and type(_G.MSUF_GetFontFlags) == "function" then
        local flags = _G.MSUF_GetFontFlags()
        if NS.Public(flags) and type(flags) == "string" then return flags end
    end
    return Style.Outline[choice or 1] or "OUTLINE"
end

-- The mouseover highlight: an additive wash over the whole health bar, above
-- the role tint and below the native text.
function Style.CreateHighlight(owner)
    local texture = owner:CreateTexture(nil, "ARTWORK", nil, 7)
    texture:SetAllPoints(owner)
    texture:SetBlendMode("ADD")
    texture:Hide()
    return texture
end

function Style.PaintHighlight(texture, hex, brightness)
    local r, g, b = NS.RGB(hex)
    texture:SetColorTexture(r, g, b, (brightness or 25) / 100)
end

function Style.CreateBorder(owner)
    local visual = { edges = {}, borderShown = false }
    for i = 1, 4 do
        local edge = owner:CreateTexture(nil, "OVERLAY", nil, 7)
        edge:Hide()
        visual.edges[i] = edge
    end
    return visual
end

function Style.PaintBorder(visual, owner, size, color)
    if visual.borderSize == size and (size <= 0 or visual.borderColor == color) then return end
    local edges = visual.edges
    local slanted = visual.paintSlantedRim and visual.paintSlantedRim(visual, size, color)
    if size <= 0 or slanted then
        if visual.borderShown then
            for i = 1, 4 do edges[i]:Hide() end
            visual.borderShown = false
        end
        visual.borderSize = slanted and size or 0
        return
    end
    if visual.borderColor ~= color then
        local r, g, b = NS.RGB(color)
        for i = 1, 4 do edges[i]:SetColorTexture(r, g, b, 1) end
        visual.borderColor = color
    end
    if visual.borderGeometrySize ~= size then
        for i = 1, 4 do edges[i]:ClearAllPoints() end
        edges[1]:SetPoint("TOPLEFT", owner, "TOPLEFT", -size, size)
        edges[1]:SetPoint("TOPRIGHT", owner, "TOPRIGHT", size, size)
        edges[1]:SetHeight(size)
        edges[2]:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", -size, -size)
        edges[2]:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", size, -size)
        edges[2]:SetHeight(size)
        edges[3]:SetPoint("TOPLEFT", owner, "TOPLEFT", -size, 0)
        edges[3]:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", -size, 0)
        edges[3]:SetWidth(size)
        edges[4]:SetPoint("TOPRIGHT", owner, "TOPRIGHT", size, 0)
        edges[4]:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", size, 0)
        edges[4]:SetWidth(size)
        visual.borderGeometrySize = size
    end
    if not visual.borderShown then
        for i = 1, 4 do edges[i]:Show() end
        visual.borderShown = true
    end
    visual.borderSize = size
end

function Style.PaintCastOutline(visual, owner, size, style)
    Style.PaintBorder(visual, owner, size, "ffffff")
    if size <= 0 then return end
    local r, g, b, a = style.outlineR or 0, style.outlineG or 0, style.outlineB or 0, style.outlineA or 1
    if visual.r == r and visual.g == g and visual.b == b and visual.a == a then return end
    for _, edge in ipairs(visual.edges) do edge:SetVertexColor(r, g, b, a) end
    visual.r, visual.g, visual.b, visual.a = r, g, b, a
end

local BLIZZARD_OUTLINE, CUSTOM_OUTLINE, NO_OUTLINE = 2, 3, 4

function Style.OutlineOff(config, side)
    return config.hideHealthBarBorders == true or config[side .. "OutlineMode"] == NO_OUTLINE
end

function Style.CustomOutlineEnabled(config, side)
    return Style.OutlineSize(config[side .. "OutlineMode"], config[side .. "BorderEnabled"],
        config[side .. "BorderSize"], config.hideHealthBarBorders) > 0
end

function Style.OutlineSize(mode, enabled, size, hide)
    if hide or mode == BLIZZARD_OUTLINE or mode == NO_OUTLINE or mode ~= CUSTOM_OUTLINE and enabled == false then
        return 0
    end
    if mode == CUSTOM_OUTLINE then return math.max(1, size or 1) end
    return size or 0
end

function Style.HideNativeOutline(config, side)
    local mode = config[side .. "OutlineMode"]
    if mode and mode ~= 1 then return mode ~= BLIZZARD_OUTLINE end
    return NS.Client.isForever and config[side .. "NativeBorderEnabled"] == false
end

function Style.UsesNativeOutline(config, side)
    return config[side .. "OutlineMode"] == BLIZZARD_OUTLINE and not config.hideHealthBarBorders
end

function Style.SharedBars()
    local bridge = NS.HostBridge
    if bridge then return bridge.SharedNameplateBars() end
end

-- The bar look of one plate type (its view): the type's own settings when its bar override is on, else the
-- shared MSUF bar look laid over them. The shared table is copied, so one host read can serve every plate type.
function Style.BarSettings(view, shared)
    if view.barsOverride or not shared then return view end
    local settings = {}
    for key, value in pairs(shared) do settings[key] = value end
    if view.highlightAggroOverride then settings.highlightAggroColor = nil end
    return setmetatable(settings, { __index = view })
end
local HIGHLIGHT_KEYS = { "target", "focus", "aggro", "mouseover" }

function Style.HighlightOrder(order)
    local result, seen = {}, {}
    for digit in (order or ""):gmatch("[1-4]") do
        local key = HIGHLIGHT_KEYS[tonumber(digit)]
        if not seen[key] then result[#result + 1], seen[key] = key, true end
    end
    for _, key in ipairs(HIGHLIGHT_KEYS) do
        if not seen[key] then result[#result + 1] = key end
    end
    return result
end

function Style.AggroHighlightEnabled(config)
    local bridge = NS.HostBridge
    local read = bridge and bridge.SharedAggroBorderEnabled
    if config.highlightAggroOverride ~= true and read then
        local enabled = read()
        if type(enabled) == "boolean" then return enabled end
    end
    return config.highlightAggro == true
end

function Style.CompileHighlights(config, sample, outlineOff)
    local target = not outlineOff and (config.highlightTarget or sample == "target") and (config.selectionTargetColor or "ffffff")
    local focus = not outlineOff and (config.highlightFocus or sample == "focus") and (config.selectionFocusColor or "ff66ff")
    local aggro = not outlineOff and (sample == "aggro" or Style.AggroHighlightEnabled(config)) and (config.highlightAggroColor or "ff5252")
    local mouseover = (config.highlightMouseover or sample == "mouseover") and (config.highlightMouseoverColor or "ffffff")
    local hideTarget = not outlineOff and config.hideTargetBorder and not target and config.selectionBorder ~= 3
    if target or focus or aggro or mouseover or hideTarget then
        return { target = target, focus = focus, aggro = aggro, mouseover = mouseover, hideTarget = hideTarget,
            size = config.highlightBorderSize or 2, mouseoverSize = (config.mouseoverBorderSize or 0) > 0 and config.mouseoverBorderSize or nil,
            mouseoverHideTarget = config.mouseoverBorderHideTarget, order = config.highlightPriority and Style.HighlightOrder(config.highlightOrder) }
    end
end

function Style.HighlightColor(plan, target, focus, aggro, mouseover)
    if target and plan.mouseoverHideTarget then mouseover = false end
    if plan.order then
        for _, key in ipairs(plan.order) do
            local color = plan[key]
            if color and (key == "target" and target or key == "focus" and focus
                or key == "aggro" and aggro or key == "mouseover" and mouseover) then
                return color, not not (target and plan.target or focus and plan.focus), key == "mouseover" and plan.mouseoverSize or plan.size
            end
        end
        return
    end
    if target and plan.target then return plan.target, true, plan.size end
    if focus and plan.focus then return plan.focus, true, plan.size end
    if aggro and plan.aggro then return plan.aggro, nil, plan.size end
    if mouseover then return plan.mouseover, nil, plan.mouseoverSize or plan.size end
end

function Style.PlaceMarker(region, owner, kind, x, y, anchor)
    region:ClearAllPoints()
    region:SetPoint("CENTER", owner, Style.Anchors[anchor or 1] or Style.Markers[kind].anchor, x, y)
end

function Style.PaintMarker(texture, kind, size, color, variant)
    local atlas = kind == "elite" and variant == "boss" and "worldquest-icon-boss" or Style.Markers[kind].atlas -- elite only
    if kind == "elite" then color = variant == "elite" and "ffd45e" or "ffffff" end
    if kind == "quest" then color = "ffffff" end
    if texture._msufMarkerAtlas ~= atlas then
        texture:SetAtlas(atlas)
        texture._msufMarkerAtlas = atlas
    end
    if texture._msufMarkerSize ~= size then
        texture:SetSize(size, size)
        texture._msufMarkerSize = size
    end
    if texture._msufMarkerColor ~= color then
        local r, g, b = NS.RGB(color)
        texture:SetVertexColor(r, g, b)
        texture._msufMarkerColor = color
    end
end

-- "Elite frame around the level": the dragon Blizzard puts around an elite target's portrait (BossPortraitFrameTexture
-- in Blizzard_UnitFrame/Mainline/TargetFrame.xml, upstream/live and upstream/forever), drawn around a dark disc behind
-- the level number the way MSUF's unit frames draw it around their portrait. Its art fits Blizzard's 58 px portrait:
-- the dragon's top right corner sits x px right of and 11 px above the portrait's. Runtime and preview share it.
local LEVEL_RINGS = {
    elite = { atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold", x = 15 },
    rareelite = { atlas = "ui-hud-unitframe-target-portraiton-boss-rare-silver", x = 15 },
    rare = { atlas = "ui-hud-unitframe-target-portraiton-boss-rare-silver", x = 15 },
    worldboss = { atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged", x = 34 },
}
-- The number inside the ring, unless it is colored by difficulty: Blizzard's gold (NORMAL_FONT_COLOR). An unknown
-- level ("??", a boss) sits dark on a gold disc instead.
Style.LevelRingText = { r = 1, g = 0.82, b = 0 }
Style.LevelRingBossText = { r = 0.2, g = 0.12, b = 0.04 }

-- The ring of a unit classification, or nil: ordinary units, a restricted answer and a missing atlas draw none.
function Style.LevelRing(classification)
    local ring = NS.Public(classification) and LEVEL_RINGS[classification]
    if not ring then return nil end
    if ring.info == nil then ring.info = C_Texture.GetAtlasInfo(ring.atlas) or false end
    return ring.info and ring or nil
end

function Style.LevelRingRegions(owner)
    local disc = owner:CreateTexture(nil, "ARTWORK", nil, 6)
    disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    disc:Hide()
    local dragon = owner:CreateTexture(nil, "ARTWORK", nil, 7)
    dragon:Hide()
    return { disc = disc, dragon = dragon }
end

-- Shows the ring (Style.LevelRing) size px wide, centered on anchor, or hides it for nil; boss: the gold disc of an
-- unknown level. Lays out on a change only.
function Style.PaintLevelRing(regions, anchor, ring, size, boss)
    local disc, dragon = regions.disc, regions.dragon
    if not ring then
        disc:Hide()
        dragon:Hide()
        return
    end
    if regions.ring ~= ring or regions.size ~= size or regions.anchor ~= anchor then
        local scale = size / 58
        disc:ClearAllPoints()
        disc:SetPoint("CENTER", anchor, "CENTER")
        disc:SetSize(size, size)
        dragon:SetAtlas(ring.atlas)
        dragon:ClearAllPoints()
        dragon:SetPoint("TOPRIGHT", disc, "TOPRIGHT", ring.x * scale, 11 * scale)
        dragon:SetSize(ring.info.width * scale, ring.info.height * scale)
        regions.ring, regions.size, regions.anchor = ring, size, anchor
    end
    boss = boss == true
    if regions.boss ~= boss then
        if boss then disc:SetVertexColor(0.85, 0.68, 0.36, 1) else disc:SetVertexColor(0.08, 0.07, 0.05, 0.9) end
        regions.boss = boss
    end
    disc:Show()
    dragon:Show()
end

