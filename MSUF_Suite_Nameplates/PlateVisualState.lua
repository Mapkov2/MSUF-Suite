local _, private = ...
local NS, S = private.NS, private.Suite
local Style, Kinds = NS.NameplateStyle, NS.NameplateKinds
local Key, Roles, Names = private.Key, private.Roles, private.FriendlyNames
local Gradient, Textures = Style.Gradient, private.Textures
local Views, Side, LOOK_BLIZZARD = Kinds.Views, Kinds.Side, private.Mode.LOOK_BLIZZARD
local PlateScope, UnitKinds, UnitKind = private.PlateScope, private.UnitKinds, NS.NameplateExtensions.UnitKind
local M

local Safe = private.CanAccess

local RestorePlateFonts = private.HealthAppearance.RestoreFonts

-- The color overlay follows Blizzard's filled StatusBar texture. No health,
-- cast progress or aura value is read or cached by this module.
local function Visual(bar, markerOwner)
    local visual = M.visuals[bar]
    if visual then return visual end
    visual = Style.CreateBorder(bar)
    visual.back = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    visual.back:SetAllPoints(bar)
    visual.back:Hide()
    -- Blizzard may reapply its StatusBar texture after plate setup. A higher
    -- sublayer keeps the role tint visible without repainting health ticks.
    visual.fill = bar:CreateTexture(nil, "ARTWORK", nil, 3)
    visual.fill:Hide()
    visual.elite = markerOwner:CreateTexture(nil, "OVERLAY", nil, 7)
    visual.elite:Hide()
    visual.quest = markerOwner:CreateTexture(nil, "OVERLAY", nil, 7)
    visual.quest:Hide()
    M.visuals[bar] = visual
    if not private.SlantedHealth.BindVisual(bar, visual) then Textures.RetryShape(markerOwner) end
    return visual
end

local function ShowVisual(texture, shown)
    if (texture._msufShown == true) == shown then return end
    texture:SetShown(shown)
    texture._msufShown = shown
end

local function HideVisual(visual)
    if not visual then return end
    ShowVisual(visual.back, false)
    ShowVisual(visual.fill, false)
    if visual.gradient then Gradient.Paint(nil, visual.gradient) end
    Style.PaintTarget(visual, nil, false)
    ShowVisual(visual.elite, false)
    ShowVisual(visual.quest, false)
    Style.PaintBorder(visual, nil, 0)
end
-- The unit facts of one plate (its health bar), reused while the plate lives:
-- marker, quest, kind (the type role) and the threat-independent part of the
-- color role (Roles.Base). Plate setup, faction, level, classification and
-- power display changes read them; flags re-read only the base role; threat
-- events reuse everything and only evaluate the threat rules (Roles.Get).
local function Facts(health)
    local facts = M.facts[health]
    if not facts then
        facts = {}
        M.facts[health] = facts
    end
    facts.marker, facts.quest, facts.kind, facts.colored, facts.wantsQuest = nil, nil, nil, false, false
    facts.eligible = false
    return facts
end

local function ReadFacts(uf, unit, facts, scope)
    local prefix, config = scope and Side[scope], scope and Views[scope]
    local typeOnName = Names.typeColorInUse and prefix == "enemy"
    if not prefix or (config.look == LOOK_BLIZZARD or not config[prefix]) and not typeOnName then return end
    if not S.Public(unit) or type(unit) ~= "string" then return end
    local focus = UnitIsUnit(unit, "focus")
    local isFocus = S.Public(focus) and focus == true
    if isFocus then M.focusUF = uf end
    local kind = UnitKinds[uf]
    if kind ~= "enemyNpc" and kind ~= "neutralNpc" and kind ~= "friendlyNpc" then return end
    local color = prefix == "enemy" and config.look ~= LOOK_BLIZZARD and config.enemyRoleColors and Roles.allowedFor[scope]
    local keys = Key[prefix]
    local elite, quest = config[keys.EliteMarker], config[keys.QuestMarker]
    if not color and not elite and not quest and not typeOnName then return end
    local classification = UnitClassification(unit)
    if not S.Public(classification) then classification = false end
    local marker, level
    if elite then marker, level = Roles.Marker(unit, classification) facts.marker = marker end
    facts.wantsQuest = quest or color and config.enemyQuestColors and config.enemyQuestEnabled ~= false
    if facts.wantsQuest then facts.quest = Roles.Quest(unit) end
    if (color or typeOnName) and M.active then facts.kind = Roles.Classify(unit, classification, level) end
    if color and M.active then
        facts.colored = true
        Roles.Base(facts, unit, uf, kind, scope, isFocus)
    end
end

-- Unit metadata is refreshed on identity/threat/quest events, never health ticks.
local function SetRole(uf, unit, kind)
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    if not Safe(health) then return end
    UnitKinds[uf] = kind or UnitKind(uf, unit)
    M.units[health] = unit
    local scope = PlateScope(uf)
    local facts = Facts(health)
    ReadFacts(uf, unit, facts, scope)
    M.roles[health] = facts.colored and Roles.Get(facts, unit, uf) or nil
end

function private.BindPlateVisualState(valueM)
    M = valueM
    return Safe, RestorePlateFonts, Visual, ShowVisual,
        HideVisual, Facts, SetRole
end
