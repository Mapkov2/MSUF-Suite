local _, P = ...
local ID, Tr = "nameplates", P.Tr
local Layers = P.NameplatesEditorLayers
local X = P.Suite.NameplateExtensions
local function State() return P.NameplatesPreviewState end
local Templates = {}
P.NameplatesLayoutTemplates = Templates

-- side: the legacy-name side of the plate type's settings (State.SettingKey gives the type's own key).
local SCOPES = {
    enemy = { label = "Enemy", side = "enemy", auras = { "enemyNpc", "enemyPlayer" } },
    neutral = { label = "Neutral", side = "enemy" },
    friendly = { label = "Friendly", side = "friendly", auras = { "friendlyPlayer" } },
    friendlyNpc = { label = "Friendly NPC", side = "friendly" },
}

local classic = { label = "Classic", description = "Reset the layout elements to their MSUF defaults." }
local minimal = { label = "Minimal", description = "A slimmer plate with name and debuffs.",
    npcDescription = "A slimmer health bar.",
    height = -4, name = true, healthText = false, level = false, castTime = false, glow = false,
    power = false, debuffs = true, buffs = false, control = false }
local tank = { label = "Tank", description = "A taller health bar with a frame glow and tank threat colors.",
    height = 4, glow = true, roleColors = true, tankMode = true, threatFrame = true }
local interrupter = { label = "Interrupter", description = "Larger castbar and spell icon when shown, with cast time enabled.",
    castTime = true, castHeight = 14, castIcon = 14, debuffs = false, buffs = false, control = true }
local pvp = { label = "PvP", description = "Buffs and level.",
    enemyDescription = "Buffs, level, and the enemy resource bar.", level = true, power = true, buffs = true }

local candies = { label = "Candies", look = 1, description = "Applies the full Candies look with NPC and threat colors." }

local ALL_TEMPLATES = { classic, minimal, tank, interrupter, pvp }
local NPC_TEMPLATES = { classic, minimal }
local CUSTOM_AURAS, SHOW_AURAS = 2, 2

-- name: a setting's legacy name or a stored key; it is written for the plate type scopeKey.
local function Setting(values, scopeKey, name, value)
    local spec = P.catalog[ID]
    local key = State().SettingKey(scopeKey, name)
    local rule = key and spec.rules[key]
    if not rule or not spec.controlAvailable(rule) then return end
    if value == nil then value = rule.default end
    if P.Get(ID, key) ~= value then values[key] = value end
end

-- The aura groups are Blizzard's (one per group, not per plate type): only the enemy and friendly tabs write them.
local function Auras(values, scopeKey, scope, template)
    for _, kind in ipairs(scope.auras) do
        Setting(values, scopeKey, kind .. "AuraMode", template ~= classic and CUSTOM_AURAS or nil)
        Setting(values, scopeKey, kind .. "Debuffs", template.debuffs)
        Setting(values, scopeKey, kind .. "Buffs", template.buffs)
        Setting(values, scopeKey, kind .. "Control", template.control)
    end
end

local function SideElements(values, ui, scopeKey, scope, template)
    local side = scope.side
    Setting(values, scopeKey, side .. "NameVisible", template.name)
    Setting(values, scopeKey, side .. "HealthTextVisible", template.healthText)
    Setting(values, scopeKey, side .. "LevelEnabled", template.level)
    Setting(values, scopeKey, side .. "CastTimeEnabled", template.castTime)
    Setting(values, scopeKey, side .. "CastHeight", template.castHeight)
    Setting(values, scopeKey, side .. "CastIconSize", template.castIcon)
    Setting(values, scopeKey, Layers.DecorSetting(ui, "glow"), template.glow)
    if side == "enemy" then
        Setting(values, scopeKey, "enemyPowerEnabled", template.power)
        if template.roleColors ~= nil then Setting(values, scopeKey, "enemyRoleColors", template.roleColors) end
        if template.tankMode ~= nil then Setting(values, scopeKey, "enemyTankMode", template.tankMode) end
        if template.threatFrame ~= nil then Setting(values, scopeKey, "threatFrameColor", template.threatFrame) end
    end
    Auras(values, scopeKey, scope, template)
end

local function Values(ui, scopeKey, scope, template)
    local values = {}
    Setting(values, scopeKey, scope.side .. "HealthHeightDelta", template.height)
    if scope.auras then
        SideElements(values, ui, scopeKey, scope, template)
    elseif scopeKey == "friendlyNpc" then
        Setting(values, scopeKey, "friendlyNpcDebuffs", template.debuffs and SHOW_AURAS or nil)
    end
    return values
end

local function CanApply(ui, scopeKey)
    return not P.Combat() and ui.scope == scopeKey and not Layers.NPCWorldNames(ui)
        and P.Get(ID, "enabled") and P.NameplatesPreviewState.Setting(scopeKey, "look") ~= 2 and P.Get(ID, X.SkinKeys[scopeKey])
        and P.Available(ID)
end

function Templates.Available(ui)
    return SCOPES[ui.scope] ~= nil and CanApply(ui, ui.scope) == true
end

local function Feedback(key, style, label)
    if not P.M.ShowStatusFeedback then return end
    local text = Tr(key)
    if label then text = text:format(label) end
    P.M.ShowStatusFeedback(text, style, 2)
end

local function Confirm(ui, scopeKey, scope, template)
    if not CanApply(ui, scopeKey) then return end
    local label = Tr(template.label)
    local prompt = Tr("Apply the %s layout to %s nameplates?"):format(label, Tr(scope.label))
    if scope.auras then prompt = prompt .. "\n\n" .. Tr("Some settings also affect plate types that inherit from this one.") end
    P.Confirm("nameplates.layoutTemplate", prompt, function()
        if not CanApply(ui, scopeKey) then return end
        -- A complete look uses the same scoped write and undo as the Look dropdown.
        if template.look then
            if P.Set(ID, State().SettingKey(scopeKey, "look"), template.look) then Feedback("Applied the %s layout.", "ok", label) end
            return
        end
        local values = Values(ui, scopeKey, scope, template)
        if not next(values) then return Feedback("This layout is already applied.", "ok") end
        if P.SetMany(ID, values) then Feedback("Applied the %s layout.", "ok", label) end
    end)
end

function Templates.Open(ui, anchor)
    local scopeKey = ui.scope
    local scope = SCOPES[scopeKey]
    if not scope or not CanApply(ui, scopeKey) then return end
    return P.AnchoredContextMenu(anchor, function(_, menu)
        menu:CreateTitle(Tr("Layout templates"))
        local function Add(item)
            local row = menu:CreateButton(Tr(item.label), function() Confirm(ui, scopeKey, scope, item) end)
            local description = scopeKey == "enemy" and item.enemyDescription
                or not scope.auras and item.npcDescription or item.description
            if row and row.SetTooltip then row:SetTooltip(function(tip) if not P.Combat() then tip:SetText(Tr(description)) end end) end
        end
        if scope.side == "enemy" then Add(candies) end
        for _, template in ipairs(scope.auras and ALL_TEMPLATES or NPC_TEMPLATES) do Add(template) end
    end)
end

