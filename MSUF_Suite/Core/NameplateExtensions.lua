local _, NS = ...
-- Shared settings and presentation contracts. This file has no runtime
-- subscriptions, timers or frames. Unknown unit facts stay unknown.
local X = {}
NS.NameplateExtensions = X

X.Kinds = {
    { key = "enemyNpc", label = "Enemy NPC" },
    { key = "enemyPlayer", label = "Enemy player" },
    { key = "neutralNpc", label = "Neutral" },
    { key = "friendlyNpc", label = "Friendly NPC" },
    { key = "friendlyPlayer", label = "Friendly player" },
}
X.Contexts = {
    { key = "World", label = "Open world" },
    { key = "Dungeon", label = "Dungeon" },
    { key = "Raid", label = "Raid" },
    { key = "PvP", label = "Battleground or arena" },
}
X.EnemyConditions = {
    { key = "enemyHideInHousing", label = "Housing", client = "retail" },
    { key = "enemyHideInCombat", label = "In combat" },
    { key = "enemyHideInGroup", label = "In group" },
    { key = "enemyHideInInstance", label = "In instance" },
    { key = "enemyHideInVehicle", label = "In vehicle" },
    { key = "enemyHideMounted", label = "Mounted" },
    { key = "enemyHideNoTarget", label = "No target", replacedByHealth = true },
    { key = "enemyHideOutOfCombat", label = "Out of combat", replacedByHealth = true },
    { key = "enemyHideOutOfCombatNoTarget", label = "Out of combat and no target", replacedByHealth = true },
    { key = "enemyHideResting", label = "Resting" },
    { key = "enemyHideSolo", label = "Solo" },
    { key = "enemyHideStealthed", label = "Stealthed" },
    { key = "enemyShowWhenInjured", label = "Show only below 100% health" },
}

function X.EnemyConditionActive(config, rule)
    return config[rule.key] == true and (rule.client ~= "retail" or not NS.Client.isForever)
        and (not rule.replacedByHealth or config.enemyShowWhenInjured ~= true)
end

local function EnemyLoad(config)
    if config.enemy ~= true then return end
    local rules
    for _, rule in ipairs(X.EnemyConditions) do
        if X.EnemyConditionActive(config, rule) then
            rules = rules or {}
            rules[rule.key] = true
        end
    end
    return rules
end

function X.IsEnemy(kind)
    return kind == "enemyNpc" or kind == "enemyPlayer"
end

X.OpacityScopes = { "enemy", "neutral", "friendly", "friendlyNpc" }
X.NPC_PLATE_NAME_ONLY = 5
X.NEUTRAL_BARS_ATTACKABLE, X.NEUTRAL_NAMES_ATTACKABLE = 2, 3

function X.NeutralNameSplit(config)
    local mode = config.neutralNameOnlyMode
    if config.neutralPlateNameOnly == true and (mode == X.NEUTRAL_BARS_ATTACKABLE or mode == X.NEUTRAL_NAMES_ATTACKABLE) then return mode end
end

function X.CustomNameOnly(config, scope, attackable)
    if scope == "friendlyNpc" then return config.friendlyNPCs == X.NPC_PLATE_NAME_ONLY end
    if scope == "neutral" then
        if config.neutralPlateNameOnly ~= true then return false end
        local mode = X.NeutralNameSplit(config)
        return not mode or not NS.IsSecret(attackable) and type(attackable) == "boolean"
            and attackable == (mode == X.NEUTRAL_NAMES_ATTACKABLE)
    end
    return scope == "enemy" and config.enemyPlateNameOnly == true
end

function X.NameOnlyNPCColor(config, scope, npcType)
    if scope == "friendlyNpc" then
        local r, g, b = NS.HostBridge.NPCNameColor("friendly")
        if NS.Finite(r) and NS.Finite(g) and NS.Finite(b) then
            local custom = r ~= 0 or g ~= 1 or b ~= 0
                or NS.HostBridge.HasFriendlyNPCColor()
            return r, g, b, custom == true
        end
        return 0, 1, 0 -- Core's default friendly reaction on hosts without the palette provider.
    end
    local role = scope == "neutral" and "Neutral" or npcType
    local hex = role and NS.HostBridge.NameplateRoleHex(config, role, scope)
    if hex then return NS.RGB(hex) end
end
X.SkinKeys = { enemy = "enemySkinEnabled", neutral = "neutralSkinEnabled",
    friendly = "friendlySkinEnabled", friendlyNpc = "friendlyNpcSkinEnabled" }
X.ContextKeys = { enemy = "enemyContextEnabled", neutral = "neutralContextEnabled",
    friendly = "friendlyContextEnabled", friendlyNpc = "friendlyNpcContextEnabled" }
X.ContextFields = { "CastVisibility", "Scale", "Opacity" }
for _, context in ipairs(X.Contexts) do X.ContextFields[#X.ContextFields + 1] = context.key .. "Visible" end

function X.SkinEnabled(config, scope)
    return config[X.SkinKeys[scope]] ~= false
end

X.InteractionFields = { "ClickboxEnabled", "ClickboxWidth", "ClickboxHeight", "RangeEnabled", "RangeSpell",
    "RangeAlpha", "RangeUnknownAlpha", "RangeText" }

X.Patterns = {
    { kind = "target", field = "TargetPattern", label = "Target" },
    { kind = "focus", field = "FocusPattern", label = "Focus" },
    { kind = "hover", field = "HoverPattern", label = "Mouseover" },
}

-- A pointer passing over an already selected plate should still change its pattern.
-- An explicit highlight order applies to both patterns and borders.
local DEFAULT_PATTERN_ORDER = { "mouseover", "target", "focus" }
function X.PatternOrder(view)
    if view.highlightPriority then return NS.NameplateStyle.HighlightOrder(view.highlightOrder) end
    return DEFAULT_PATTERN_ORDER
end

function X.PatternSettings(config, scope, pattern, resolve)
    local key = scope .. pattern.field
    local hover = pattern.kind == "hover"
    if hover and not config[key .. "Enabled"] then return end
    local texture = resolve(config[key .. "Texture"])
    if hover and not texture then texture = "Interface\\TargetingFrame\\UI-StatusBar" end
    return texture, config[key .. "Alpha"] or 35
end

-- What recolors a hostile health bar, highest first: the topmost active color shows, and the pattern of the target,
-- focus or mouseover while no active color stands above it. A saved order holds the digits of this list.
X.HealthColors = {
    { key = "aggro", label = "Aggro", color = "enemyAggroFillColor" },
    { key = "base", label = "Base color", color = "enemyBaseFillColor" },
    { key = "pattern", label = "Pattern" },
    { key = "cast", label = "Casting", color = "castHealthInterruptible" },
}
-- The layers their textures are made on, and the mouseover highlight's: ARTWORK 0-7, then OVERLAY -8 and up as 8 and up.
local LAYERS = { aggro = 13, base = 13, hover = 7, pattern = 5, cast = 3 }
local drawnLayers = setmetatable({}, { __mode = "k" })

function X.HealthOrder(saved)
    local order, seen = {}, {}
    for digit in ((saved or "") .. "1234"):gmatch("[1-4]") do
        if not seen[digit] then order[#order + 1], seen[digit] = X.HealthColors[tonumber(digit)].key, true end
    end
    return order
end

-- The order of a plate type with its DoT colors in it: always right below the base color, or the aggro color without
-- one, and on top without both. The preview reads it; HealthLayers draws it.
function X.ViewHealthOrder(view)
    local order, place = X.HealthOrder(view.enemyHealthColorPriority and view.enemyHealthColorOrder or nil), 1
    local fill = view.enemyBaseFillEnabled and "base" or view.enemyAggroFillEnabled and "aggro"
    for i, key in ipairs(order) do if key == fill then place = i + 1 end end
    table.insert(order, place, "dots")
    return order
end

-- The layers of the player's own order. Between the role tint (3) and the bar's gradient (14) ten are free, and the eight
-- DoT colors need eight (AuraColors.lua). The pattern and each fill get one, from the top down; whatever falls below a
-- base color is never seen. The cast color is opaque and its state is known: it takes the layer of the next one below
-- it (covered), which is not drawn meanwhile. When something stands above the DoT colors, the additive mouseover
-- highlight joins the gloss (15), or it would vanish below.
function X.HealthLayers(view)
    if not view or not view.enemyHealthColorPriority then return LAYERS end
    local fills = { aggro = view.enemyAggroFillEnabled, base = view.enemyBaseFillEnabled }
    local layers, free, previous = { cast = LAYERS.cast, hover = LAYERS.hover }, 13, nil
    for _, key in ipairs(X.ViewHealthOrder(view)) do
        if key == "dots" then
            layers.dots, free = math.min(free, 12), 4
        elseif key == "pattern" or fills[key] and not layers.dots then
            -- The base color right below the aggro color shares its texture.
            if fills[key] and fills[previous] then free = free + 1 end
            layers[key], free = free, free - 1
            if previous == "cast" then layers.cast, layers.covered = layers[key], key end
        end
        if not layers.dots and (key == "pattern" or key == "cast") then layers.hover = 15 end
        if key == "cast" or layers[key] then previous = key end
    end
    return layers
end

function X.DrawLayer(layer)
    if layer < 8 then return "ARTWORK", layer end
    return "OVERLAY", layer - 16
end

-- Without an own order this writes nothing.
function X.SetHealthLayer(texture, key, layer)
    if (drawnLayers[texture] or LAYERS[key]) == layer then return end
    drawnLayers[texture] = layer
    texture:SetDrawLayer(X.DrawLayer(layer))
end

function X.OpacityScope(kind)
    if X.IsEnemy(kind) then return "enemy" end
    if kind == "neutralNpc" then return "neutral" end
    if kind == "friendlyPlayer" then return "friendly" end
    if kind == "friendlyNpc" or kind == "friendlyName" then return kind end
end

function X.ContextKind(config, kind)
    if kind == "neutralNpc" and config.neutralContextEnabled == nil and not config.neutralNpcContextOverride then
        return "enemyNpc"
    end
    return kind
end

function X.ContextEnabled(config, kind)
    kind = X.ContextKind(config, kind)
    local key = X.ContextKeys[X.OpacityScope(kind)]
    if key and config[key] ~= nil then return config[key] == true end
    if kind == "neutralNpc" then return config.neutralNpcContextOverride == true end
    return config.plateContextEnabled == true
end

function X.SeparateContexts(config, carried, currentPartial)
    -- Only full or legacy profiles inherit enemy values when the neutral switch is absent.
    if config.neutralContextEnabled == nil and not currentPartial then
        local kind = X.ContextKind(config, "neutralNpc")
        config.neutralContextEnabled = X.ContextEnabled(config, "neutralNpc")
        -- A partial import owns only successors of supplied settings, including a shared false.
        if carried and (config.neutralNpcContextOverride or carried.enemyContextEnabled or carried.plateContextEnabled) then
            carried.neutralContextEnabled = true
        end
        if kind == "enemyNpc" and config.neutralContextEnabled then
            for _, field in ipairs(X.ContextFields) do
                local neutral, enemy = "neutralNpc" .. field, "enemyNpc" .. field
                config[neutral] = config[enemy]
                if carried then carried[neutral] = carried[enemy] end
            end
        end
    end
    for _, scope in ipairs(X.OpacityScopes) do
        local key = X.ContextKeys[scope]
        if config[key] == nil then
            config[key] = config.plateContextEnabled == true
            if carried then carried[key] = carried.plateContextEnabled end
        end
    end
end

-- The indices match the data readers in ExtensionText.lua and the old source IDs.
X.TextIndicators = {
    [2] = { element = "ExtraTextTarget", label = "Unit target", anchor = 1, y = 0 },
    [3] = { element = "ExtraTextQuest", label = "Quest objective progress", anchor = 1, y = 12 },
    [4] = { element = "ExtraTextGuild", label = "Guild name", anchor = 1, y = 24 },
    [5] = { element = "ExtraTextTitle", label = "NPC title", anchor = 2, y = 0 },
    [6] = { element = "ExtraTextThreat", label = "Threat percentage", anchor = 5, y = 0, layer = 5 },
    [7] = { element = "ExtraTextTankThreat", label = "Threat difference to current tank", anchor = 5, y = -12 },
    [8] = { element = "ExtraTextResource", label = "Current / maximum resource", anchor = 2, y = -12 },
    [9] = { element = "ExtraTextAbsorb", label = "Absorb amount", anchor = 4, y = 0 },
    [10] = { element = "ExtraTextForces", label = "Mythic+ enemy forces", anchor = 4, y = -12 },
}
X.FirstTextSource, X.LastTextSource, X.NPCTitleSource = 2, 10, 5
X.NPCSubtitlePoint = { "TOP", "name", "BOTTOM", 0, -2 }

function X.TextKey(scope, source)
    return scope .. X.TextIndicators[source].element
end

local TEXT_FORMATS = {
    [3] = { label = "Quest progress format", choices = { "Quest objective", "Remaining" }, samples = { "2/8", "6" } },
    [10] = { label = "Enemy forces format", choices = { "Percentage", "Points", "Points and percentage" },
        samples = { "+1.25%", "+5", "+5 (1.25%)" }, scope = "enemy" },
}

function X.TextFormat(scope, source)
    local format = TEXT_FORMATS[source]
    if format and (not format.scope or format.scope == scope) then return format end
end

X.TextAnchors = { "Above name", "Below health bar", "Inside health bar", "Left of health bar", "Right of health bar" }
X.TextPoints = {
    { "BOTTOM", "name", "TOP", 0, 2 }, { "TOP", "health", "BOTTOM", 0, -2 },
    { "CENTER", "health", "CENTER", 0, 0 }, { "RIGHT", "health", "LEFT", -4, 0 },
    { "LEFT", "health", "RIGHT", 4, 0 },
}
-- The former Threat % indicator could be centered on any point of the bar.
X.TextHealthAnchorStart = #X.TextPoints
for i, point in ipairs(NS.AnchorPoints) do
    X.TextAnchors[#X.TextAnchors + 1] = NS.AnchorLabels[i]
    X.TextPoints[#X.TextPoints + 1] = { "CENTER", "health", point, 0, 0 }
end
X.RaidAnchors = { "Blizzard anchor", "Left of name", "Right of name", "Above name", "Inside health bar" }
X.CastIconAnchors = { "Blizzard anchor", "Left of castbar", "Right of castbar", "Left of health bar", "Right of health bar" }
X.IdentityIcons = { "Off", "Class icon", "Faction icon", "Class and faction icons", "Rondo Colored Border", "Rondo WoW Icon Border" }

-- A name-only plate may keep the class, never the faction badge.
function X.NameIdentity(mode)
    if mode == 3 then return 1 end
    return mode == 4 and 2 or mode
end

-- Keep the offset relative to the rendered text, even within a wide name span.
function X.IdentityOffset(label, right, x)
    if not label.GetJustifyH or not label.GetStringWidth or not label.GetWidth then return x end
    local align = label:GetJustifyH()
    if NS.IsSecret(align) or not align or align == (right and "RIGHT" or "LEFT") then return x end
    local span, text = label:GetWidth(), label:GetStringWidth()
    if not NS.Finite(span) or not NS.Finite(text) or text <= 0 or text >= span then return x end
    local inset = span - text
    if align == "CENTER" then inset = inset * .5 end
    return x + (right and -inset or inset)
end

-- Unit frames own the atlas and both Rondo packs. Missing media or a
-- non-playable class leaves the native class atlas in place.
function X.ClassArt(class, mode)
    if mode ~= 5 and mode ~= 6 then return end
    return NS.HostBridge.ClassVisual(class, mode == 5 and "RONDO_COLOR" or "RONDO_WOW")
end

function X.PaintClassArt(icon, art)
    icon:SetTexture(art.texture)
    icon:SetTexCoord(art.left, art.right, art.top, art.bottom)
end
X.RangeLabels = { "In range", "Out of range", "Range unknown" }
-- The optional range text inherits the color of its original Blizzard font object.
function X.RangeTextRGB()
    local font = _G.GameFontNormalSmall
    if NS.Public(font) and font and font.GetTextColor then
        local r, g, b, a = font:GetTextColor()
        if NS.NameplateText.FiniteColor(r, g, b, a) then return r, g, b end
    end
    return 1, .82, 0
end

function X.RoleLabel(role)
    if not role then return nil end
    if role == "ThreatTransition" then return "Orange threat warning" end
    for _, entry in ipairs(NS.NameplateStyle.Roles) do
        if entry.key == role then return entry.label end
    end
end

local function Number(value, default, minimum, maximum)
    if not NS.Finite(value) then return default end
    return math.max(minimum, math.min(maximum, value))
end
X.Number = Number

local reactionKinds = { "enemyNpc", "enemyNpc", "enemyNpc", "neutralNpc", "friendlyNpc", "friendlyNpc", "friendlyNpc", "friendlyNpc" }

function X.Kind(friend, player, reaction, fighting)
    if NS.IsSecret(player) or type(player) ~= "boolean" then return end
    if not player and not NS.IsSecret(reaction) and type(reaction) == "number" then
        if reaction == 4 and not NS.IsSecret(fighting) and fighting == true then return "enemyNpc" end
        if reactionKinds[reaction] then return reactionKinds[reaction] end
    end
    if NS.IsSecret(friend) or type(friend) ~= "boolean" then return end
    if player then return friend and "friendlyPlayer" or "enemyPlayer" end
    return friend and "friendlyNpc" or "enemyNpc"
end

-- Blizzard's isFriend is also true for some reaction-4 NPCs, and its
-- isPlayer includes UnitTreatAsPlayerForDisplay. Neither selects an NPC palette.
function X.UnitKind(frame, unit, alternateUnit)
    if NS.IsSecret(unit) or type(unit) ~= "string" then return X.Kind(frame.isFriend, frame.isPlayer) end
    local player = UnitIsPlayer(unit)
    if not NS.IsSecret(player) and player == false then
        local reaction = UnitReaction(unit, "player")
        if alternateUnit and not NS.IsSecret(reaction) and reaction == nil then reaction = UnitReaction(alternateUnit, "player") end
        if not NS.IsSecret(reaction) then
            local kind = reactionKinds[reaction]
            if kind then return kind end
        end
    end
    return X.Kind(frame.isFriend, player)
end

function X.PlateKind(frame, unit, kind)
    kind = kind or X.UnitKind(frame, unit)
    -- Context rules can promote an engaged neutral to Enemy. Its display
    -- setting and color still belong to the underlying NPC reaction.
    if kind == "neutralNpc" and not NS.IsSecret(unit) and type(unit) == "string" then
        local fighting = UnitAffectingCombat(unit)
        if not NS.IsSecret(fighting) and fighting == true then return "enemyNpc" end
    end
    return kind
end

-- The health bar size of a unit kind's plates: its plate type's own deltas. config holds the stored settings (the
-- settings table or a plate type's view).
function X.HealthDimensions(config, side, kind)
    local Key, scope = NS.NameplateKinds.Key, X.OpacityScope(kind) or side
    return config[Key(scope, side .. "HealthWidthDelta")] or 0, config[Key(scope, side .. "HealthHeightDelta")] or 0
end

-- Combined icons span both bars by default. An explicit side follows its bar, including the player's offsets.
function X.AnchorCombinedIcon(icon, health, cast, anchor, x, y)
    icon:ClearAllPoints()
    if anchor == 1 then
        icon:SetPoint("TOPRIGHT", health, "TOPLEFT", -2, 0)
        icon:SetPoint("BOTTOMRIGHT", cast, "BOTTOMLEFT", -2, 0)
    else
        local right, useHealth = anchor == 3 or anchor == 5, anchor > 3
        local corner = useHealth and "TOP" or "BOTTOM"
        icon:SetPoint(corner .. (right and "LEFT" or "RIGHT"), useHealth and health or cast,
            corner .. (right and "RIGHT" or "LEFT"), x + (right and 3 or -3), y)
    end
end

-- Zoom from the original tile trim for a combined icon, or the full image for the native preview.
function X.CastIconInset(zoom, combined)
    local trim = combined and .08 or 0
    return trim + (.5 - trim) * (1 - 100 / zoom)
end

function X.Context(instanceType)
    if NS.IsSecret(instanceType) then return end
    if instanceType == "none" then return "World" end
    if instanceType == "party" or instanceType == "scenario" then return "Dungeon" end
    if instanceType == "raid" then return "Raid" end
    if instanceType == "pvp" or instanceType == "arena" then return "PvP" end
end

function X.Range(value)
    if NS.IsSecret(value) then return 3 end
    if value == true then return 1 end
    if value == false then return 2 end
    return 3
end

function X.ReadOpacity(c, scope)
    local key = scope .. "Fade"
    local health = Number(c[key .. "Health"], 100, 0, 100) / 100
    local background = Number(c[key .. "HealthBackground"], 100, 0, 100) / 100
    local power = Number(c[key .. "Power"], 100, 0, 100) / 100
    local powerBackground = Number(c[key .. "PowerBackground"], 100, 0, 100) / 100
    local ooc = c[key .. "OutOfCombat"] == true and Number(c[key .. "OutOfCombatAlpha"], 50, 0, 100) / 100 or 1
    local pull = (scope == "enemy" or scope == "neutral") and c[key .. "NotInPull"] == true
        and Number(c[key .. "NotInPullAlpha"], 35, 10, 100) / 100 or 1
    if health == 1 and background == 1 and power == 1 and powerBackground == 1 and ooc == 1 and pull == 1 then return end
    local text = c[key .. "KeepText"] == true
    return { health = health, background = background, power = power, powerBackground = powerBackground, ooc = ooc,
        wholeOnly = health == 1 and background == 1 and power == 1 and powerBackground == 1,
        text = text and 1 or math.min(health, background), powerText = text and 1 or power,
        prediction = c[key .. "KeepPrediction"] == true and 1 or health, pull = pull < 1 and pull or nil }
end

local function AddOpacity(plan, c)
    for _, scope in ipairs(X.OpacityScopes) do
        local side = (scope == "enemy" or scope == "neutral") and "enemy" or "friendly"
        local fade = c[side] and X.ReadOpacity(c, scope)
        if fade then
            plan.opacity = plan.opacity or {}
            plan.opacity[scope] = fade
            plan.pull = plan.pull or fade.pull ~= nil
            plan.opacityCombat = plan.opacityCombat or fade.ooc ~= 1 or plan.pull
        end
    end
end

function X.ScaleFactor(percent)
    return Number(percent, 110, 50, 200) / 100
end

-- What the extensions apply to the plates of one plate type; the identity icons belong to the player types.
local function ScopePlan(c, scope)
    local Kinds = NS.NameplateKinds
    local Key, prefix = Kinds.Key, Kinds.Side[scope]
    local function Own(name) return c[Key(scope, name)] end
    local function Side(name) return c[Key(scope, prefix .. name)] end
    local players = scope == "enemy" or scope == "friendly"
    local function Player(name, default, low, high)
        return players and Number(c[prefix .. name], default, low, high) or default
    end
    local executeAlpha = Number(Own("executePulseAlpha"), 60, 0, 100) / 100
    return {
        nameCast = Number(Side("NameDuringCast"), 1, 1, 3),
        nameAlpha = Number(Side("NameCastAlpha"), 35, 0, 100) / 100,
        raidAnchor = Number(Side("RaidRelativeAnchor"), 1, 1, #X.RaidAnchors),
        iconAnchor = Number(Side("CastIconRelativeAnchor"), 1, 1, #X.CastIconAnchors),
        foreground = Side("CastForeground") == true,
        smoothHealth = Own("healthChange") == 2,
        identity = Player("IdentityIcons", 1, 1, #X.IdentityIcons),
        identityRight = players and c[prefix .. "IdentityIconRight"] == true,
        identitySize = Player("IdentityIconSize", 14, 8, 40),
        identityX = Player("IdentityIconX", -3, -2048, 2048),
        identityY = Player("IdentityIconY", 0, -2048, 2048),
        hideIncomingHeals = Own("nameplateHideIncomingHeals") == true,
        interrupt = Own("interruptFeedbackEnabled") == true,
        interruptShared = Own("interruptFeedbackShared") ~= false,
        interruptDuration = Number(Own("interruptFeedbackDuration"), 1.2, .1, 5),
        interruptColor = Own("interruptFeedbackColor") or "ff5050", interruptFlash = Own("interruptFeedbackFlash") == true,
        interruptWho = Own("interruptFeedbackWho") ~= false,
        interruptTextColor = Own("interruptTextColor") or "ffffff",
        execute = Own("executePulseEnabled") == true and executeAlpha > 0, executeAt = Number(Own("executePulsePercent"), 20, 1, 99) / 100,
        executeColor = Own("executePulseColor") or "ff3030", executeAlpha = executeAlpha,
        focusScale = Own("focusScaleEnabled") and X.ScaleFactor(Own("focusScalePercent")) or 1,
        castScale = Own("castingScaleEnabled") and X.ScaleFactor(Own("castingScalePercent")) or 1,
    }
end

local function TextIndicators(c, plan, scope, entry)
    for source = X.FirstTextSource, X.LastTextSource do
        local key = X.TextKey(scope, source)
        if c[key] then
            local item = X.TextIndicators[source]
            local format = X.TextFormat(scope, source)
            local slot = {
                source = source,
                format = format and Number(c[key .. "Format"], 1, 1, #format.choices),
                anchor = Number(c[key .. "Anchor"], item.anchor, 1, #X.TextAnchors),
                x = Number(c[key .. "X"], 0, -2048, 2048),
                y = Number(c[key .. "Y"], item.y, -2048, 2048),
                size = Number(c[key .. "Size"], 10, 6, 48), color = c[key .. "Color"] or "ffffff",
                unknown = c[key .. "Unknown"] == true,
                layer = item.layer and Number(c[key .. "Layer"], item.layer, 0, 30),
            }
            entry.slots[#entry.slots + 1] = slot
            if source == 3 then entry.questSlot = slot end
            if source == X.NPCTitleSource then entry.titleSlot = slot end
            entry.sources[source] = true
            plan.sources[source] = true
        end
    end
end

local function Interaction(c, plan, movesName)
    for _, scope in ipairs(X.OpacityScopes) do
        local friendly = scope == "friendly" or scope == "friendlyNpc"
        local entry = {
            friendly = friendly, slots = {}, sources = {},
            movedName = movesName and movesName(scope),
            clickbox = c[scope .. "ClickboxEnabled"] == true, clickThrough = c[scope .. "PlateClickThrough"] == true,
            clickWidth = Number(c[scope .. "ClickboxWidth"], 140, 20, 500),
            clickHeight = Number(c[scope .. "ClickboxHeight"], 40, 5, 200),
            range = c[scope .. "RangeEnabled"] == true,
            rangeSpell = Number(c[scope .. "RangeSpell"], 0, 0, 10000000),
            rangeAuto = c[scope .. "RangeAuto"] == true,
            rangeAlpha = Number(c[scope .. "RangeAlpha"], 40, 0, 100) / 100,
            rangeUnknownAlpha = Number(c[scope .. "RangeUnknownAlpha"], 100, 0, 100) / 100,
            rangeText = c[scope .. "RangeText"] == true,
            rangeTextColor = c[scope .. "RangeTextColor"] or "",
        }
        if entry.rangeAuto and NS.HostBridge then
            entry.rangeSpell = NS.HostBridge.NameplateRangeSpell(friendly)
        end
        TextIndicators(c, plan, scope, entry)
        plan.interaction[scope] = entry
        plan.range = plan.range or entry.range
        plan.movedNames = plan.movedNames or entry.movedName
        plan.clickbox = plan.clickbox or entry.clickbox or entry.clickThrough or entry.movedName
        local active = entry.range or entry.clickbox or entry.clickThrough or #entry.slots > 0
        plan.scoped = plan.scoped or active
        plan.hostileScoped = plan.hostileScoped or not friendly and active
    end
end

-- The settings of every plate type are read once: plan[scope] holds a plate type's, and the plan's flags say whether
-- any type uses a feature (the events it needs).
local function AddScopes(c, plan)
    for _, scope in ipairs(X.OpacityScopes) do
        local entry = ScopePlan(c, scope)
        plan[scope] = entry
        plan.hideIncomingHeals = plan.hideIncomingHeals or entry.hideIncomingHeals
        plan.interrupt = plan.interrupt or entry.interrupt
        plan.execute = plan.execute or entry.execute
        plan.focusScaled = plan.focusScaled or entry.focusScale ~= 1
        plan.castScaled = plan.castScaled or entry.castScale ~= 1
        plan.identity = plan.identity or entry.identity > 1
        plan.smoothHealth = plan.smoothHealth or entry.smoothHealth
        plan.castLayout = plan.castLayout or entry.nameCast > 1 or entry.raidAnchor > 1 or entry.iconAnchor > 1 or entry.foreground
    end
end

-- A friendly player Blizzard shows as a name only ("friendlyName") takes the rules of its whole plate and of its name.
-- The class icon and group arrow follow the name. Bar decorations stay off.
local function AddNames(c, plan)
    local rule, side, own = plan.kinds.friendlyPlayer, plan.friendly, plan.interaction.friendly
    local fade = plan.opacity and plan.opacity.friendly
    if fade and fade.ooc == 1 and fade.text == 1 then fade = nil end
    local casts = side.nameCast > 1 or side.castScale ~= 1 or rule.castVisibility > 1
    local identity = X.NameIdentity(side.identity)
    local wanted = c.nameplateGroupPointer or identity > 1 or fade or casts or side.focusScale ~= 1 or own.clickbox or own.range or rule.alpha ~= 1 or rule.scale ~= 1
    for _, context in ipairs(X.Contexts) do wanted = wanted or rule[context.key] == false end
    if not wanted or not c.friendly then return end
    plan.names, plan.nameCasts, plan.kinds.friendlyName = true, casts, rule
    plan.friendlyName = { nameCast = side.nameCast, nameAlpha = side.nameAlpha, focusScale = side.focusScale, castScale = side.castScale,
        raidAnchor = 1, iconAnchor = 1, identity = identity, identitySize = side.identitySize,
        identityRight = side.identityRight, identityX = side.identityX, identityY = side.identityY }
    local entry = { slots = {}, sources = {} }
    for key, value in pairs(own) do if entry[key] == nil then entry[key] = value end end
    entry.rangeText, entry.questSlot, entry.titleSlot = false, nil, nil
    entry.nativeClicks = not own.clickbox -- Blizzard itself takes the click area away from a plate that shows only its name
    plan.interaction.friendlyName = entry
    if fade then
        plan.opacity.friendlyName = { ooc = fade.ooc, text = fade.text, powerText = 1, health = 1, background = 1,
            power = 1, powerBackground = 1, prediction = 1 }
    end
end

function X.Plan(c, movesName)
    local plan = {
        interaction = {}, sources = {}, kinds = {}, enemyLoad = EnemyLoad(c),
        hideIncomingHeals = false, interrupt = false, execute = false, focusScaled = false, castScaled = false,
        focusReminder = c.focusReminderEnabled == true, focusColor = c.focusReminderColor or "ffb833",
    }
    AddScopes(c, plan)
    for _, kind in ipairs(X.Kinds) do
        local entry = { alpha = 1, scale = 1, castVisibility = 1 }
        if X.ContextKind(c, kind.key) ~= kind.key then
            entry = plan.kinds.enemyNpc
        elseif X.ContextEnabled(c, kind.key) then
            plan.contextEnabled = true
            entry.alpha = Number(c[kind.key .. "Opacity"], 100, 0, 100) / 100
            entry.scale = Number(c[kind.key .. "Scale"], 100, 50, 200) / 100
            entry.castVisibility = Number(c[kind.key .. "CastVisibility"], 1, 1, 3)
            for _, context in ipairs(X.Contexts) do entry[context.key] = c[kind.key .. context.key .. "Visible"] ~= false end
        end
        plan.kinds[kind.key] = entry
    end
    Interaction(c, plan, movesName)
    AddOpacity(plan, c)
    AddNames(c, plan)
    plan.neutralContext = X.ContextKind(c, "neutralNpc") == "neutralNpc"
        and (X.ContextEnabled(c, "neutralNpc") or X.ContextEnabled(c, "enemyNpc"))
    -- The plate kind can differ from the unit's: context rules promote an engaged neutral to enemy (PlateKind).
    local opacity = plan.opacity
    plan.promotes = (plan.neutralContext or plan.enemyLoad or plan.hostileScoped
        or plan.neutral.execute or plan.enemy.execute or plan.neutral.smoothHealth or plan.enemy.smoothHealth
        or opacity and (opacity.enemy or opacity.neutral)) and true or false
    plan.enabled = plan.contextEnabled or plan.opacity ~= nil or plan.enemyLoad ~= nil or plan.interrupt or plan.focusReminder
        or plan.execute or plan.focusScaled or plan.castScaled or plan.scoped or plan.hideIncomingHeals
        or plan.castLayout or plan.smoothHealth
    plan.neutralQuestText = X.NeutralNameSplit(c) == X.NEUTRAL_BARS_ATTACKABLE
    plan.identityOnly = plan.identity and not plan.enabled and not plan.neutralQuestText
    plan.enabled = plan.enabled or plan.identity
    plan.questTextOnly = plan.neutralQuestText and not plan.enabled
    plan.enabled = plan.enabled or plan.neutralQuestText
    return plan
end

-- The last result tells whether the plate's place shows it, whatever the casting rule says.
function X.Visibility(plan, kind, context, casting)
    local entry = plan.kinds[kind]
    if not entry or not plan.contextEnabled then return true, 1, 1, true end
    -- An unknown context/cast does not satisfy a hide rule.
    local placed = not entry.hidden and entry[context] ~= false
    if casting ~= nil and entry.castVisibility > 1 then
        return placed and (entry.castVisibility == 2 and casting or entry.castVisibility == 3 and not casting),
            entry.alpha, entry.scale, placed
    end
    return placed, entry.alpha, entry.scale, placed
end

-- No enemy school-lockout duration or per-unit spell line-of-sight query
-- exists in the current Retail/Forever Unit and Spell API contracts.
function X.Capability(key)
    if key == "lockout" then
        return false, "The event reports who interrupted but gives no enemy school-lockout duration."
    elseif key == "lineOfSight" then
        return false, "Spell range and camera occlusion do not report spell line of sight for a unit."
    elseif key == "forces" then
        return true, "Enemy forces require an active Mythic+ run and native per-unit criteria values."
    end
    return true
end
