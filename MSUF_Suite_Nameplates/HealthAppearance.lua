local _, private = ...
local NS, S, Style = private.NS, private.Suite, private.NS.NameplateStyle
local Mode, Text, Level = private.Mode, private.Text, private.Level
local Views, Side = NS.NameplateKinds.Views, NS.NameplateKinds.Side
local LevelBadgeShown = private.Geometry.LevelBadgeShown
local Key, RoleKey, Textures, Selection = private.Key, private.RoleKey, private.Textures, private.Selection
local Border = Style.PaintBorder
local Safe, M, ShowVisual, outlineSizes

local function Color(texture, hex, alpha)
    local r, g, b = S.RGB(hex)
    texture:SetVertexColor(1, 1, 1, 1)
    texture:SetColorTexture(r, g, b, alpha or 1)
end

local function PaintMarker(texture, health, kind, enabled, size, x, y, color, anchor, variant)
    if not enabled then return ShowVisual(texture, false) end
    Style.PaintMarker(texture, kind, size, color, variant)
    if texture._msufX ~= x or texture._msufY ~= y or texture._msufAnchor ~= anchor then
        Style.PlaceMarker(texture, health, kind, x, y, anchor)
        texture._msufX, texture._msufY, texture._msufAnchor = x, y, anchor
    end
    ShowVisual(texture, true)
end

-- Roles the unit frames' NPC colors stand in for (enemyUnitFrameColors,
-- Roles.Base); focus, quest and threat keep the plates' own colors.
local UNIT_FRAME_ROLES = { Melee = true, Caster = true, Miniboss = true, Boss = true, Trivial = true,
    Neutral = true, Tapped = true }

local function RoleFillColor(health, c, prefix)
    local role = prefix == "enemy" and c.enemyRoleColors and M.roles[health]
    local keys = role and RoleKey[role]
    if not keys or c[keys.enabled] == false then return end
    if role == "Quest" and c.questReactionColors then
        return c[M.facts[health].questNeutral and "questNeutralColor" or "questHostileColor"]
    end
    local facts = UNIT_FRAME_ROLES[role] and c.enemyUnitFrameColors and M.facts[health]
    return facts and facts.npcHex or c[keys.color]
end

local function PaintFill(uf, health, visual, c, prefix)
    local hex = RoleFillColor(health, c, prefix)
    if not hex then return ShowVisual(visual.fill, false) end
    local fillTexture = health:GetStatusBarTexture()
    if not Safe(fillTexture) then return ShowVisual(visual.fill, false) end
    if visual.fillTarget ~= fillTexture then
        visual.fill:ClearAllPoints()
        visual.fill:SetAllPoints(fillTexture)
        visual.fillTarget = fillTexture
    end
    local path = Textures.HealthFill(uf)
    if visual.fillColor ~= hex or visual.fillPath ~= path then Textures.TintRole(visual, hex, path) end
    ShowVisual(visual.fill, true)
end

-- scope: the plate's type; c, bars and the side's key prefix follow from it.
local function PaintHealth(uf, health, visual, scope)
    local c, prefix = Views[scope], Side[scope]
    local bars, keys = M.barSettings[scope], Key[prefix]
    local backColor = c[keys.BackdropColor]
    local backAlpha = (c[keys.BackdropAlpha] or 100) / 100
    if visual.backColor ~= backColor or visual.backAlpha ~= backAlpha then
        Color(visual.back, backColor, backAlpha)
        visual.backColor, visual.backAlpha = backColor, backAlpha
    end
    local borderSize = outlineSizes[scope]
    local borderColor = bars[keys.BorderColor]
    if not Selection.highlights[scope] then Border(visual, health, borderSize, borderColor) end
    local customBackground = Textures.HealthBackground(scope)
    ShowVisual(visual.back, not customBackground and c[keys.BackdropEnabled] ~= false and backAlpha > 0)
    PaintFill(uf, health, visual, c, prefix)
    local facts = M.facts[health]
    local marker, quest = facts and facts.marker, facts and facts.quest
    local showElite = c[keys.EliteMarker] and marker
    if visual.elite and (showElite or visual.elite._msufShown) then
        PaintMarker(visual.elite, health, "elite", showElite,
            c[keys.EliteMarkerSize] or 14, c[keys.EliteOffsetX] or -13,
            c[keys.EliteOffsetY] or 0, c.enemyMinibossColor, c[keys.EliteMarkerAnchor], marker)
    end
    local showQuest = c[keys.QuestMarker] and quest
    if visual.quest and (showQuest or visual.quest._msufShown) then
        PaintMarker(visual.quest, health, "quest", showQuest,
            c[keys.QuestMarkerSize] or 15, c[keys.QuestOffsetX] or 0,
            c[keys.QuestOffsetY] or 17, c.enemyQuestColor, c[keys.QuestMarkerAnchor])
    end
    return borderSize, borderColor
end

-- The arrows keep clear of the level badge or number beside the bar.
local function TargetGaps(uf, unit, c, prefix)
    if c[Key[prefix].LevelEnabled] == false then return 0, 0 end
    local setup = NamePlateSetupOptions
    local badge = not NS.Client.isForever or c.levelAppearance == Mode.LEVEL_BADGE
    local classic = badge and S.Public(setup.useClassicHealthBar) and setup.useClassicHealthBar == true
    local width = classic and setup.levelIconWidth
    local rightGap = S.Finite(width) and width + 4 or classic and 19 or 0
    local leftWidth = setup.playerLevelDiffWidth
    local diffBadge = badge and LevelBadgeShown(uf, unit) == true or not badge and Level.NativeBadgeVisible(uf)
    local diffGap = diffBadge
        and (S.Finite(leftWidth) and leftWidth > 0 and leftWidth + (NS.Client.isForever and 5 or 4)
            or (NS.Client.isForever and 33 or 20)) or 0
    if not NS.Client.isForever then return rightGap, diffGap end
    local label = M.levelLabels[uf]
    local number = Safe(label) and label:IsShown()
    local nativeAnchor = not label or label._suiteLevelAnchor == 1
    return math.max(rightGap, diffGap), number and nativeAnchor and (label._suiteLevelWidth or 24) + 4 or 0
end

local function PaintTarget(uf, health, visual, scope)
    local c, prefix = Views[scope], Side[scope]
    local wantMarker = c.enemyTargetMarker and (prefix == "enemy" or c.enemyTargetHideFriendly == false)
    if not M.paintTargetResource and not wantMarker and M.targetUF ~= uf and not visual.targetShown then return end
    local unit = M.units[health]
    local target = unit and UnitIsUnit(unit, "target")
    if M.paintTargetResource then M.paintTargetResource(uf, health, target) end
    local visible = wantMarker and S.Public(target) and target == true
    if visible then M.targetUF = uf elseif M.targetUF == uf then M.targetUF = nil end
    local rightGap, leftGap
    if visible then rightGap, leftGap = TargetGaps(uf, unit, c, prefix) end
    Style.PaintTarget(visual, health, visible, M.targetConfig[scope], uf, rightGap, leftGap)
end

-- The name style of a plate type is Text.styles[scope], its castbar style Text.styles[Key[scope].Cast].
local function PaintFonts(uf, health, cast, scope)
    local nameStyle = Text.styles[scope]
    Text.Apply(uf.name, nameStyle, nameStyle.size, nil, NamePlateSetupOptions.healthBarFontHeight)
    Text.ApplyHealth(health, Text.healthStyles[scope], private.HealthNameOnly(uf))
    if cast then Text.ApplyCast(cast, Text.styles[Key[scope].Cast]) end
end

private.HealthAppearance = { RoleFillColor = RoleFillColor }
function private.HealthAppearance.RestoreFonts(uf, health, cast)
    Text.Restore(uf.name)
    Text.RestoreHealth(health)
    if cast then
        Text.RestoreCast(cast)
        private.CastTime.Restore(cast)
    end
end

function private.HealthAppearance.Bind(module, show, sizes, safe)
    M, ShowVisual, outlineSizes, Safe = module, show, sizes, safe
    return PaintHealth, PaintTarget, PaintFonts
end
