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

local sub, upper = string.sub, string.upper
-- The stored key of a split setting for a plate type: the setting's legacy name without its side prefix, behind
-- the type's name.
function Kinds.Key(kind, legacy)
    local memo = keys[kind]
    local key = memo[legacy]
    if key then return key end
    if sub(legacy, 1, 9) == "auraEnemy" then
        key = "aura" .. AURA_TOKEN[kind] .. sub(legacy, 10)
    elseif sub(legacy, 1, 12) == "auraFriendly" then
        key = "aura" .. AURA_TOKEN[kind] .. sub(legacy, 13)
    else
        local rest = legacy
        if sub(rest, 1, 5) == "enemy" then
            rest = sub(rest, 6)
        elseif sub(rest, 1, 8) == "friendly" then
            rest = sub(rest, 9)
        end
        if rest ~= "" then
            key = kind .. upper(sub(rest, 1, 1)) .. sub(rest, 2)
        else
            key = kind
        end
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

local KIND_LIST = Kinds.List
local KIND_COUNT = #KIND_LIST
local KIND_BITS, KIND_TWO_BITS = {}, {}
for i = 1, KIND_COUNT do
    local bit = Kinds.Bit[KIND_LIST[i]]
    KIND_BITS[i], KIND_TWO_BITS[i] = bit, bit + bit
end

-- Calls fn(legacy, kind, key) for every split setting and every plate type it applies to.
function Kinds.Each(fn)
    local Key = Kinds.Key
    for legacy, bits in pairs(bitsOf) do
        for i = 1, KIND_COUNT do
            if bits % KIND_TWO_BITS[i] >= KIND_BITS[i] then
                local kind = KIND_LIST[i]
                fn(legacy, kind, Key(kind, legacy))
            end
        end
    end
end

Kinds.Views = {}
local viewList = {}
for i = 1, KIND_COUNT do
    local view = {}
    Kinds.Views[KIND_LIST[i]] = view
    viewList[i] = view
end
-- Per plate type: whether it draws with the skin (its look is not Blizzard's); any: some type does.
Kinds.Skinned = { any = false }

-- Per type, the (legacy name, stored key) pairs whose view value is not the stored value under the same name. Built
-- once: by the first Resolve, or before it by the Suite Options login preload (NameplatesRegistry.BuildIndexes).
local plans, planList
function Kinds.BuildPlans()
    if plans then return end
    plans, planList = {}, {}
    for i = 1, KIND_COUNT do
        local plan = {}
        plans[KIND_LIST[i]] = plan
        planList[i] = plan
    end
    Kinds.Each(function(legacy, kind, key)
        if key ~= legacy then
            local plan = plans[kind]
            plan[#plan + 1], plan[#plan + 2] = legacy, key
        end
    end)
end

-- A dense list remembers the keys from the last snapshot without another full hash table.
-- Iteration order can change. If a key moves or drops off the end, check the new config
-- before clearing it from the views. The legacy overrides are applied after this pass.
local resolvedKeys = {}
local function RemoveMissing(config, key)
    if config[key] ~= nil then return end
    for i = 1, KIND_COUNT do viewList[i][key] = nil end
end

-- Refresh and the preview refill the same tables so plates can keep their view references.
function Kinds.Resolve(config)
    if not plans then Kinds.BuildPlans() end
    local skinned, any, lookBlizzard = Kinds.Skinned, false, Kinds.LOOK_BLIZZARD
    local v1, v2, v3, v4 = viewList[1], viewList[2], viewList[3], viewList[4]
    local previous, count = resolvedKeys, 0
    local oldCount = #previous
    if KIND_COUNT == 4 then
        for key, value in pairs(config) do
            count = count + 1
            local old = previous[count]
            if old ~= key then
                if old ~= nil and config[old] == nil then
                    v1[old] = nil
                    v2[old] = nil
                    v3[old] = nil
                    v4[old] = nil
                end
                previous[count] = key
            end
            v1[key] = value
            v2[key] = value
            v3[key] = value
            v4[key] = value
        end
        for i = count + 1, oldCount do
            local old = previous[i]
            if config[old] == nil then
                v1[old] = nil
                v2[old] = nil
                v3[old] = nil
                v4[old] = nil
            end
            previous[i] = nil
        end
    else
        for key, value in pairs(config) do
            count = count + 1
            local old = previous[count]
            if old ~= key then
                if old ~= nil then RemoveMissing(config, old) end
                previous[count] = key
            end
            for i = 1, KIND_COUNT do viewList[i][key] = value end
        end
        for i = count + 1, oldCount do
            RemoveMissing(config, previous[i])
            previous[i] = nil
        end
    end
    for i = 1, KIND_COUNT do
        local view, plan = viewList[i], planList[i]
        local n = #plan
        for j = 1, n, 2 do view[plan[j]] = config[plan[j + 1]] end
        local styled = view.look ~= lookBlizzard
        skinned[KIND_LIST[i]], any = styled, any or styled
    end
    skinned.any = any
    skinned.hostile = skinned.enemy or skinned.neutral
end
