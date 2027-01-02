local _, NS = ...
-- Gives every plate type its own copy of each split setting (NameplateKinds.lua). The catalog files above define a
-- setting once under its legacy name; here each plate type the setting applies to gets a rule of its own, with the
-- same label, range and default, and the references between rules (enableKey, disabledBy, the look presets) follow
-- the plate type they belong to.
local Kinds, spec = NS.NameplateKinds, NS.SuiteCatalog.nameplates
local bitsOf, Key, Bit = Kinds.BitsOf, Kinds.Key, Kinds.Bit
local KEY_FIELDS = { "enableKey", "disabledBy", "previewFontSizeOverride" }
local KEY_FIELD_SET = { enableKey = true, disabledBy = true, previewFontSizeOverride = true }

local function Applies(bits, kind) return bits % (Bit[kind] * 2) >= Bit[kind] end

local function Remap(reference, kind)
    local bits = bitsOf[reference]
    if bits and Applies(bits, kind) then return Key(kind, reference) end
    return reference
end

-- Memoize remapped requiresChoice tables per (kind, originalReq) so rules that
-- share one requiresChoice table keep sharing one remapped table after cloning.
local remappedReqs = {}
local function RemapReq(req, kind)
    local byReq = remappedReqs[kind]
    if not byReq then
        byReq = {}
        remappedReqs[kind] = byReq
    end
    local mapped = byReq[req]
    if mapped then return mapped end
    local remapped = Remap(req.key, kind)
    mapped = remapped ~= req.key and { key = remapped, values = req.values } or req
    byReq[req] = mapped
    return mapped
end

-- Kept legacy rules have their references updated in place by Follow; remember
-- their pre-Follow references only for fields that actually changed so clones
-- referencing the same base rule remap from the original legacy references.
local origRefs = {}

-- Points a rule's references at the rules of its plate type.
local function Follow(rule, kind, recordOrig)
    local saved
    for _, field in ipairs(KEY_FIELDS) do
        local current = rule[field]
        if current then
            local nextRef = Remap(current, kind)
            if nextRef ~= current then
                if recordOrig then
                    saved = saved or {}
                    saved[field] = current
                end
                rule[field] = nextRef
            end
        end
    end
    local req = rule.requiresChoice
    if req then
        local remapped = RemapReq(req, kind)
        if remapped ~= req then
            if recordOrig then
                saved = saved or {}
                saved.requiresChoice = req
            end
            rule.requiresChoice = remapped
        end
    end
    if saved then origRefs[rule] = saved end
end

-- The side's name in a label becomes the plate type's name on a copy made for another type of the side.
local KIND_NAMES = { enemy = "Enemy", neutral = "Neutral", friendly = "Friendly", friendlyNpc = "Friendly NPC" }
local function Named(text, kind, legacy)
    if type(text) ~= "string" then return text end
    local side = legacy:match("^enemy") and "Enemy" or legacy:match("^friendly") and "Friendly"
    local name = KIND_NAMES[kind]
    if not side or name == side then return text end
    text = text:gsub("%f[%a]" .. side .. "%f[%A]", name)
    return (text:gsub("%f[%a]" .. side:lower() .. "%f[%A]", name:sub(1, 1):lower() .. name:sub(2)))
end

local CLONE_METAS = {}
for _, kind in ipairs(Kinds.List) do
    CLONE_METAS[kind] = {
        __clone = true,
        __index = function(rule, field)
            if field == "key" then return rawget(rule, 1) end
            local base = rawget(rule, 2)
            if field == "label" or field == "sectionTitle" then
                return Named(base[field], kind, base.key)
            end
            if KEY_FIELD_SET[field] then
                local orig = origRefs[base]
                local ref = orig and orig[field] or base[field]
                return ref and Remap(ref, kind) or nil
            end
            if field == "requiresChoice" then
                local orig = origRefs[base]
                local req = orig and orig.requiresChoice or base.requiresChoice
                return req and RemapReq(req, kind) or nil
            end
            return base[field]
        end,
        __copy = function(rule, copy)
            local base = rawget(rule, 2)
            local inherited = NS.CopyRule(base)
            for k, v in pairs(inherited) do copy[k] = v end
            copy.key = rawget(rule, 1)
            local baseKey = base.key
            if copy.label then copy.label = Named(copy.label, kind, baseKey) end
            if copy.sectionTitle then copy.sectionTitle = Named(copy.sectionTitle, kind, baseKey) end
            local orig = origRefs[base]
            for _, field in ipairs(KEY_FIELDS) do
                local ref = orig and orig[field] or copy[field]
                if ref then copy[field] = Remap(ref, kind) end
            end
            local req = orig and orig.requiresChoice or copy.requiresChoice
            if req then copy.requiresChoice = RemapReq(req, kind) end
        end,
    }
end

local function Clone(rule, kind, key)
    return setmetatable({ key, rule }, CLONE_METAS[kind])
end

local function SplitControls()
    local controls, rules, declared = {}, {}, {}
    for _, rule in ipairs(spec.controls) do declared[rule.key] = true end
    local function Add(rule)
        assert(not rules[rule.key], "nameplates." .. rule.key .. " declared twice after the plate type split")
        controls[#controls + 1], rules[rule.key] = rule, rule
    end
    for _, rule in ipairs(spec.controls) do
        local bits = bitsOf[rule.key]
        if not bits then
            Add(rule)
        else
            local kept, cloned = nil, false
            for _, kind in ipairs(Kinds.List) do
                if Applies(bits, kind) then
                    local key = Key(kind, rule.key)
                    -- A catalog file that declares the rule of a plate type itself (aura rows) keeps its own.
                    if key == rule.key then
                        kept = kind
                    elseif not declared[key] then
                        cloned = true
                        Add(Clone(rule, kind, key))
                    end
                end
            end
            -- The copy that keeps the legacy name follows its own type after the others were cloned from it.
            if kept then
                Follow(rule, kept, cloned)
                Add(rule)
            end
        end
    end
    spec.controls, spec.rules = controls, rules
end

-- Rules that only name another plate type's rule follow the type they belong to.
local function FollowKind()
    for _, rule in ipairs(spec.controls) do
        if not rawget(rule, 2) then
            local kind = Kinds.KindOf(rule.key)
            if kind and not bitsOf[rule.key] then Follow(rule, kind, false) end
        end
    end
end

local function SplitLook()
    local look = spec.look
    local function Split(values, copy)
        for legacy, bits in pairs(bitsOf) do
            local value = values[legacy]
            if value ~= nil then
                local kept
                for _, kind in ipairs(Kinds.List) do
                    if Applies(bits, kind) then
                        local key = Key(kind, legacy)
                        if copy then values[key] = value else values[key] = true end
                        kept = kept or key == legacy
                    end
                end
                if not kept then values[legacy] = nil end
            end
        end
    end
    Split(look.visualKeys, false)
    for _, preset in pairs(look.presets) do Split(preset, true) end
end

-- Every plate type also has its own look preset (enemyLook ...): the look a setting follows is the one of its plate
-- type, and a visual setting of no type (Blizzard's CVars) follows none. The menu asks keyFor (Menu/Bridge.lua).
local function SplitLookKeys()
    local look = spec.look
    local lookKeyOf = {}
    for _, kind in ipairs(Kinds.List) do lookKeyOf[kind] = Key(kind, "look") end
    local auraToken = Kinds.AuraToken
    local sub, lower = string.sub, string.lower
    local function MatchesLegacy(kind, key, legacy)
        local bits = bitsOf[legacy]
        return bits ~= nil and Applies(bits, kind) and Key(kind, legacy) == key
    end
    -- Only a plate-owned setting can select that plate's look. Some Blizzard CVars also begin with "enemy" or "friendly".
    look.key = nil
    look.keyFor = function(key)
        if type(key) ~= "string" then return nil end
        local kind = Kinds.KindOf(key)
        if not kind then
            if Bit[key] and (MatchesLegacy(key, key, "enemy") or MatchesLegacy(key, key, "friendly")) then
                return lookKeyOf[key]
            end
            return nil
        end
        if MatchesLegacy(kind, key, key) then return lookKeyOf[kind] end
        if sub(key, 1, 4) == "aura" then
            local tok = auraToken[kind]
            if sub(key, 5, 4 + #tok) == tok then
                local rest = sub(key, 5 + #tok)
                if MatchesLegacy(kind, key, "auraEnemy" .. rest)
                    or MatchesLegacy(kind, key, "auraFriendly" .. rest) then
                    return lookKeyOf[kind]
                end
            end
            return nil
        end
        local rest = sub(key, #kind + 1)
        if rest == "" then
            if MatchesLegacy(kind, key, "enemy") or MatchesLegacy(kind, key, "friendly") then
                return lookKeyOf[kind]
            end
            return nil
        end
        local low = lower(sub(rest, 1, 1)) .. sub(rest, 2)
        if MatchesLegacy(kind, key, low)
            or MatchesLegacy(kind, key, "enemy" .. rest)
            or MatchesLegacy(kind, key, "friendly" .. rest) then
            return lookKeyOf[kind]
        end
    end
end

SplitControls()
FollowKind()
SplitLook()
SplitLookKeys()
spec.look.visualKeys.classStyle = true

-- Frame colors follow an explicit Suite palette. Blizzard plates and gameplay
-- signals (health, threat, interrupts and class colors) keep their own rules.
spec.look.extra = function(values, lookIndex, config, incoming)
    local palette = NS.DataTextLooks[lookIndex]
    for _, kind in ipairs(Kinds.List) do
        local key = Key(kind, "look")
        if (incoming and incoming[key] or config[key]) ~= Kinds.LOOK_BLIZZARD then
            values[Key(kind, "enemyBorderColor")] = palette.border
            values[Key(kind, "enemyBackdropColor")] = palette.background
        end
    end
end
