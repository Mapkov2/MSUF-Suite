local _, NS = ...
-- The four plate types (enemy, neutral, friendly, friendly NPC) and the settings each one owns. A plate type keeps
-- a full set of its own settings; nothing is shared between types except what Blizzard offers for all nameplates at
-- once (CVars) and the settings of the MSUF host.
--
-- Names. A setting that applies to a type is stored under that type's name in front of the setting's base name:
-- enemyBorderSize, neutralBorderSize, friendlyBorderSize, friendlyNpcBorderSize. The enemy and friendly copies keep
-- the names the settings had before the split. Aura rows put the type in the middle: auraEnemyCustom1Size,
-- auraNeutralCustom1Size, auraFriendlyCustom1Size, auraFriendlyNpcCustom1Size.
--
-- Views. The runtime and the preview read the settings of one plate type through its view: a flat table that holds
-- every stored setting and, under the name the setting had before the split (its legacy name), that type's own
-- value. A view is filled once when the settings load or change (Kinds.Resolve); a plate looks its view up by its
-- type and reads it like the module config.
--
-- Looks. The look preset is one of those settings: every plate type stores its own (enemyLook, neutralLook,
-- friendlyLook, friendlyNpcLook), and view.look is the look of that type. Kinds.Skinned says which types draw with
-- the skin at all (a look other than Blizzard's), for the code that works on the whole module.
local Kinds = {}
NS.NameplateKinds = Kinds
local X = NS.NameplateExtensions

Kinds.List = X.OpacityScopes
Kinds.ENEMY, Kinds.NEUTRAL, Kinds.FRIENDLY, Kinds.FRIENDLY_NPC = "enemy", "neutral", "friendly", "friendlyNpc"
Kinds.Bit = { enemy = 1, neutral = 2, friendly = 4, friendlyNpc = 8 }
Kinds.ALL = 15
-- The side whose keys a type's plates are drawn with (a prefix of the side settings: enemy*, friendly*).
Kinds.Side = { enemy = "enemy", neutral = "enemy", friendly = "friendly", friendlyNpc = "friendly" }
-- The plate type of a unit kind (NameplateExtensions Kinds).
Kinds.OfUnit = {}
for _, unit in ipairs(X.Kinds) do Kinds.OfUnit[unit.key] = X.OpacityScope(unit.key) end
local AURA_TOKEN = { enemy = "Enemy", neutral = "Neutral", friendly = "Friendly", friendlyNpc = "FriendlyNpc" }
Kinds.AuraToken = AURA_TOKEN
-- The choice of the look setting that leaves a plate type to Blizzard's own nameplates.
Kinds.LOOK_BLIZZARD = 2

local keys = {}
for _, kind in ipairs(Kinds.List) do keys[kind] = {} end

-- The stored key of a split setting for a plate type: the setting's legacy name without its side prefix, behind
-- the type's name.
function Kinds.Key(kind, legacy)
    local memo = keys[kind]
    local key = memo[legacy]
    if key then return key end
    local rest = legacy:match("^auraEnemy(.*)$") or legacy:match("^auraFriendly(.*)$")
    if rest then
        key = "aura" .. AURA_TOKEN[kind] .. rest
    else
        rest = legacy:gsub("^enemy", ""):gsub("^friendly", "")
        key = kind .. rest:gsub("^%l", string.upper)
    end
    memo[legacy] = key
    return key
end

-- The plate type a stored key is named after (the longest type name first: friendlyNpc before friendly), or nil for
-- a module-wide setting. Aura rows name the type after "aura" (auraNeutralCustom1Size).
local BY_LENGTH = { "friendlyNpc", "friendly", "neutral", "enemy" }
local owners = {}
local function Prefixed(key, name, from)
    return key:sub(from, from + #name - 1) == name and key:sub(from + #name, from + #name):match("%u") ~= nil
end
function Kinds.KindOf(key)
    local owner = owners[key]
    if owner == nil then
        owner = false
        for _, kind in ipairs(BY_LENGTH) do
            if Prefixed(key, kind, 1) then
                owner = kind
                break
            end
        end
        if not owner and key:sub(1, 4) == "aura" then
            for _, kind in ipairs(BY_LENGTH) do
                if Prefixed(key, AURA_TOKEN[kind], 5) then
                    owner = kind
                    break
                end
            end
        end
        owners[key] = owner
    end
    return owner or nil
end

-- Split settings by legacy name: the plate types (bit sum) each one applies to.
local bitsOf = {}
Kinds.BitsOf = bitsOf
for _, group in ipairs(NS.NameplateKindData) do
    for legacy in group[2]:gmatch("%S+") do bitsOf[legacy] = group[1] end
end

-- Calls fn(legacy, kind, key) for every split setting and every plate type it applies to.
function Kinds.Each(fn)
    for legacy, bits in pairs(bitsOf) do
        for _, kind in ipairs(Kinds.List) do
            if bits % (Kinds.Bit[kind] * 2) >= Kinds.Bit[kind] then fn(legacy, kind, Kinds.Key(kind, legacy)) end
        end
    end
end

Kinds.Views = {}
for _, kind in ipairs(Kinds.List) do Kinds.Views[kind] = {} end
-- Per plate type: whether it draws with the skin (its look is not Blizzard's); any: some type does.
Kinds.Skinned = { any = false }

-- Per type, the (legacy name, stored key) pairs whose view value is not the stored value under the same name. Built
-- once: by the first Resolve, or before it by the Suite Options login preload (NameplatesRegistry.BuildIndexes).
local plans
function Kinds.BuildPlans()
    if plans then return end
    plans = {}
    for _, kind in ipairs(Kinds.List) do plans[kind] = {} end
    Kinds.Each(function(legacy, kind, key)
        if key ~= legacy then
            local plan = plans[kind]
            plan[#plan + 1], plan[#plan + 2] = legacy, key
        end
    end)
end

-- Fills the views from the stored settings. Event-driven: the module's Refresh and the preview call it after the
-- settings loaded or changed; the view tables keep their identity, so a plate may keep a reference.
function Kinds.Resolve(config)
    if not plans then Kinds.BuildPlans() end
    local skinned, any = Kinds.Skinned, false
    for kind, view in pairs(Kinds.Views) do
        -- A sparse replacement profile can omit a value the old profile supplied.
        for key in pairs(view) do
            if config[key] == nil then view[key] = nil end
        end
        for key, value in pairs(config) do view[key] = value end
        local plan = plans[kind]
        for i = 1, #plan, 2 do view[plan[i]] = config[plan[i + 1]] end
        local styled = view.look ~= Kinds.LOOK_BLIZZARD
        skinned[kind], any = styled, any or styled
    end
    skinned.any = any
    skinned.hostile = skinned.enemy or skinned.neutral
end
