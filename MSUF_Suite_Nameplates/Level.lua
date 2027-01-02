local _, private = ...
local NS, S = private.NS, private.Suite
local Style = NS.NameplateStyle
local LOOK_BLIZZARD, LEVEL_BADGE = private.Mode.LOOK_BLIZZARD, private.Mode.LEVEL_BADGE
local Key, PlateConfig = private.Key, private.PlateConfig
local LevelBadgeShown = private.Geometry.LevelBadgeShown
-- The level number the Suite draws beside the health bar, and the alpha it
-- applies to Blizzard's own level frames while that number replaces them.
local Level = {}
private.Level = Level
local M, levelCap
local WHITE = { r = 1, g = 1, b = 1 }

function Level.Bind(module) M = module end

local Safe = private.CanAccess
local IsSecret = NS.IsSecret or function(value) return not S.Public(value) end

local function Protected(frame, accessible)
    if not accessible then
        if IsSecret(frame) then return true end
        if not frame then return false end
        if not Safe(frame) then return true end
    end
    local protected = frame:IsProtected()
    if not S.Public(protected) then return true end
    return protected == true
end

function Level.Hide(uf)
    local label = M.levelLabels[uf]
    if Safe(label) and label._suiteLevelShown ~= false then
        label:Hide()
        label._suiteLevelShown = false
        if label._suiteLevelRing then Style.PaintLevelRing(label._suiteLevelRing) end
    end
end

-- uf: the plate the frame belongs to; a write combat holds back applies
-- that plate again at the end of combat (Skin.lua OnCombatEnded).
local function NativeAlpha(uf, frame, hide, locked, peer)
    if not Safe(frame) then return locked end
    local previous = M.nativeLevelAlphas[frame]
    local alpha
    if hide then
        alpha = frame:GetAlpha()
        if not S.Finite(alpha) then return locked end
        if alpha == 0 then return locked end
    elseif previous == nil then
        return locked
    end
    if locked == nil then
        -- Safe already accepted this exact frame. The peer still needs its
        -- own access check, including when its alpha will not change.
        locked = NS.IsCombatLocked() and (Protected(uf) or Protected(uf.HealthBarsContainer)
            or Protected(frame, true) or Protected(peer)) or false
    end
    if locked then
        M.pendingPlates[uf] = true
        return true
    end
    if hide then
        M.nativeLevelAlphas[frame] = previous or alpha
        frame:SetAlpha(0)
    else
        frame:SetAlpha(previous)
        M.nativeLevelAlphas[frame] = nil
    end
    return false
end

function Level.PaintNative(uf, prefix, maximum, config)
    config = config or (prefix and PlateConfig(uf))
    local styled = config and config.look ~= LOOK_BLIZZARD and config[prefix]
    local forever = NS.Client.isForever
    local off = styled and (maximum or config[Key[prefix].LevelEnabled] == false)
    local hideLegacy = off or forever and styled
    -- Hiding the badge always hides the legacy frame too. If neither needs
    -- hiding and there is no saved alpha, avoid touching either native frame.
    if not hideLegacy and not next(M.nativeLevelAlphas) then return end
    local hide = off or forever and styled and config.levelAppearance ~= LEVEL_BADGE
    local badge, legacy = uf.PlayerLevelDiffFrame, uf.LevelFrame
    local wantBadge = not IsSecret(badge) and badge ~= nil and (hide or M.nativeLevelAlphas[badge] ~= nil)
    local wantLegacy = not IsSecret(legacy) and legacy ~= nil and (hideLegacy or M.nativeLevelAlphas[legacy] ~= nil)
    if not wantBadge and not wantLegacy then return end
    -- Keep the native fallback if any part of the handoff is protected.
    local locked
    if wantBadge then locked = NativeAlpha(uf, badge, hide, locked, legacy) end
    -- Camelot already draws its own badge in Classic style. Keep its legacy
    -- LevelFrame out of the Suite look so the level is never duplicated.
    if wantLegacy then NativeAlpha(uf, legacy, hideLegacy, locked, badge) end
end

function Level.RestoreNative()
    if not next(M.nativeLevelAlphas) then return end
    if NS.IsCombatLocked() then
        if not M.nativeLevelRestoreFrame then
            local frame = CreateFrame("Frame")
            frame:SetScript("OnEvent", function(self)
                if NS.IsCombatLocked() then return end
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                if not M.active then Level.RestoreNative() end
            end)
            M.nativeLevelRestoreFrame = frame
        end
        M.nativeLevelRestoreFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    for frame, alpha in pairs(M.nativeLevelAlphas) do
        if Safe(frame) then frame:SetAlpha(alpha) end
        M.nativeLevelAlphas[frame] = nil
    end
end

-- A new plate can keep its native badge until the post-combat repaint.
local function NativeHidden(frame)
    if not frame then return true end
    if not Safe(frame) then return false end
    local alpha = frame:GetAlpha()
    if not S.Finite(alpha) then return false end
    return alpha == 0
end

function Level.NativeBadgeVisible(uf)
    local badge = uf.PlayerLevelDiffFrame
    if not Safe(badge) then return false end
    local shown = badge:IsShown()
    if not S.Public(shown) then return not NativeHidden(badge) end
    return shown == true and not NativeHidden(badge)
end

local function ShowsNumber(uf, prefix, unit, config)
    if not prefix or not unit or config.look == LOOK_BLIZZARD or not config[prefix]
        or not config[Key[prefix].LevelEnabled] then return false end
    local setup = NamePlateSetupOptions
    local classic = S.Public(setup.useClassicHealthBar) and setup.useClassicHealthBar == true
    local namesOnly = private.HealthNameOnly(uf)
    namesOnly = S.Public(namesOnly) and namesOnly == true
    local forever = NS.Client.isForever
    local badge
    if not forever and not classic then badge = LevelBadgeShown(uf, unit) end
    local mode = NS.NameplateStyle.LevelMode(forever, classic, true, true, config.levelAppearance, badge, namesOnly)
    return mode == "number" and (not forever or NativeHidden(uf.PlayerLevelDiffFrame) and NativeHidden(uf.LevelFrame))
end

-- New regions on a plate wait for the end of combat while its frames are protected (Retail: always in combat).
local function Creatable(uf)
    local container = uf.HealthBarsContainer
    if not Safe(uf) or NS.IsCombatLocked() and (not NS.Client.isForever or Protected(uf) or Protected(container)) then
        M.pendingPlates[uf] = true
        return false
    end
    return Safe(container)
end

local function Label(uf)
    local label = M.levelLabels[uf]
    if label then return label end
    if not Creatable(uf) then return end
    label = uf:CreateFontString(nil, "OVERLAY", "SystemFont_NamePlateLevel")
    label:SetPoint("RIGHT", uf.HealthBarsContainer, "LEFT", -4, 0)
    label:SetWidth(24)
    label:SetJustifyH("RIGHT")
    label._suiteLevelAnchor, label._suiteLevelJustify = 1, "RIGHT"
    label:SetTextColor(WHITE.r, WHITE.g, WHITE.b)
    label._suiteLevelColor, label._suiteLevelShown = WHITE, true
    M.levelLabels[uf] = label
    return label
end

-- "Color the level by difficulty": the color Blizzard's target frame gives
-- an attackable unit's level, its content difficulty for the player
-- (TargetFrameMixin:CheckLevel, upstream/live and forever). It also follows
-- level scaling. Other units, and a restricted answer, keep white. Read on a
-- plate paint and on UNIT_LEVEL; the player's own level up repaints every
-- plate (Skin.lua FULL_CONTEXT).
local function DifficultyColor(unit)
    local attackable = UnitCanAttack("player", unit)
    if not S.Public(attackable) or attackable ~= true then return WHITE end
    local difficulty = C_PlayerInfo.GetContentDifficultyCreatureForPlayer(unit)
    if not S.Public(difficulty) or difficulty == nil then return WHITE end
    return GetDifficultyColor(difficulty)
end

local function Anchor(uf, label, prefix, config)
    local choice = config[Key[prefix].LevelAnchor] or 1
    if label._suiteLevelAnchor == choice then return end
    if NS.IsCombatLocked() and (Protected(uf) or Protected(label)) then
        M.pendingPlates[uf] = true
        return
    end
    local point = NS.NameplateStyle.Anchors[choice]
    label:ClearAllPoints()
    if point then
        label:SetPoint("CENTER", uf.HealthBarsContainer.healthBar, point)
    else
        label:SetPoint("RIGHT", uf.HealthBarsContainer, "LEFT", -4, 0)
    end
    label._suiteLevelAnchor, label._suiteLevelCentered = choice, point ~= nil
end

-- "Elite frame around the level" (Style.LevelRing). The classification is read with the level: on a plate paint,
-- UNIT_LEVEL and UNIT_CLASSIFICATION_CHANGED (Skin.lua), never on a health update.
local function PaintRing(uf, label, prefix, unit, config, unknown)
    local ring = config[Key[prefix].LevelElite] and Style.LevelRing(UnitClassification(unit)) or nil
    local regions = label._suiteLevelRing
    if not regions then
        if not ring or not Creatable(uf) then return nil end
        regions = Style.LevelRingRegions(uf)
        label._suiteLevelRing = regions
    end
    Style.PaintLevelRing(regions, label, ring, label._suiteLevelWidth or 24, unknown)
    return ring
end

local function AtLevelCap(prefix, unit, config)
    if not prefix or not config[prefix] or config.look == LOOK_BLIZZARD or not unit then return false end
    if not levelCap then
        local cap = GetMaxLevelForPlayerExpansion()
        if not S.Finite(cap) or cap <= 0 then cap = GetMaxPlayerLevel() end
        if not S.Finite(cap) or cap <= 0 then return false end
        levelCap = cap
    end
    local level = UnitLevel(unit)
    return S.Finite(level) and level == levelCap
end

function Level.Paint(uf, prefix, unit, config)
    config = config or (prefix and PlateConfig(uf))
    local maximum = config and config.nameplateHideMaxLevel and AtLevelCap(prefix, unit, config)
    Level.PaintNative(uf, prefix, maximum, config)
    if maximum or not ShowsNumber(uf, prefix, unit, config) then
        Level.Hide(uf)
        return
    end
    local label = Label(uf)
    if not label then return end
    if not Safe(label) then
        M.pendingPlates[uf] = true
        return
    end
    Anchor(uf, label, prefix, config)
    local customHeight = config[Key[prefix].LevelSize]
    local baseHeight = S.Finite(customHeight) and customHeight > 0 and customHeight or 0
    local classic = S.Public(NamePlateSetupOptions.useClassicHealthBar) and NamePlateSetupOptions.useClassicHealthBar == true
    local height = Style.ScaleFontSize(baseHeight, config, classic, 10)
    if not S.Finite(height) or height <= 0 then height = NamePlateSetupOptions.levelFontHeight or 10 end
    local scope = private.PlateScope(uf)
    local previous = label._suiteLabelStyle
    local valid = S.Finite(height)
    local styled = valid and private.Text.Label(label, scope, height)
    if valid and (label._suiteLevelHeight ~= height or previous and not styled) then
        if not styled then label:SetTextHeight(height) end
        local width = math.max(24, height * 2)
        label:SetWidth(width)
        label._suiteLevelWidth = width
        label._suiteLevelHeight = height
    end
    local value, unknown
    if NS.Client.isForever then value = UnitEffectiveLevel(unit) else value = UnitLevel(unit) end
    if S.Public(value) and type(value) == "number" and value <= 0 then
        -- Friendly quest objects and level-zero helpers have no level to display.
        if prefix ~= "enemy" or value == 0 then
            Level.Hide(uf)
            return
        end
        value, unknown = "??", true
        -- Forever can report an unknown effective level for an ordinary high-level enemy.
        if NS.Client.isForever then
            local rawLevel = UnitLevel(unit)
            if S.Finite(rawLevel) and rawLevel > 0 then value, unknown = rawLevel, false end
        end
    end
    -- SetText accepts secret text in the engine; never compare or format a
    -- secret level in addon Lua.
    if S.Public(value) then
        if label._suiteLevelText ~= value then
            label:SetText(value)
            label._suiteLevelText = value
        end
    else
        label:SetText(value)
        label._suiteLevelText = nil
    end
    local ring = PaintRing(uf, label, prefix, unit, config, unknown)
    -- The ring sits on the number's middle, so a ringed number is centered like an anchored one.
    local justify = (ring or label._suiteLevelCentered) and "CENTER" or "RIGHT"
    if label._suiteLevelJustify ~= justify then
        label:SetJustifyH(justify)
        label._suiteLevelJustify = justify
    end
    local color = private.Text.styles[scope].levelColor or ring and unknown and Style.LevelRingBossText
        or prefix == "enemy" and config.enemyLevelColor and DifficultyColor(unit)
        or ring and Style.LevelRingText or WHITE
    if label._suiteLevelColor ~= color then
        label:SetTextColor(color.r, color.g, color.b)
        label._suiteLevelColor = color
    end
    if label._suiteLevelShown ~= true then
        label:Show()
        label._suiteLevelShown = true
    end
end
