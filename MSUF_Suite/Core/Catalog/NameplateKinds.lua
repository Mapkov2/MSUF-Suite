local _, NS = ...
-- Gives every plate type its own copy of each split setting (NameplateKinds.lua). The catalog files above define a
-- setting once under its legacy name; here each plate type the setting applies to gets a rule of its own, with the
-- same label, range and default, and the references between rules (enableKey, disabledBy, the look presets) follow
-- the plate type they belong to.
local Kinds, spec = NS.NameplateKinds, NS.SuiteCatalog.nameplates
local Derive = NS.CatalogBuild.Derive
local bitsOf, Key, Bit = Kinds.BitsOf, Kinds.Key, Kinds.Bit
local KEY_FIELDS = { "enableKey", "disabledBy", "previewFontSizeOverride" }

local function Applies(bits, kind) return bits % (Bit[kind] * 2) >= Bit[kind] end

local function Remap(reference, kind)
    local bits = bitsOf[reference]
    if bits and Applies(bits, kind) then return Key(kind, reference) end
    return reference
end

-- Points a rule's references at the rules of its plate type.
local function Follow(rule, kind)
    for _, field in ipairs(KEY_FIELDS) do
        if rule[field] then rule[field] = Remap(rule[field], kind) end
    end
    local req = rule.requiresChoice
    if req then
        local remapped = Remap(req.key, kind)
        if remapped ~= req.key then rule.requiresChoice = { key = remapped, values = req.values } end
    end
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

local function Clone(rule, kind, key)
    local clone = Derive(rule, key)
    local label = Named(rule.label, kind, rule.key)
    if label ~= rule.label then clone.label = label end
    local sectionTitle = Named(rule.sectionTitle, kind, rule.key)
    if sectionTitle ~= rule.sectionTitle then clone.sectionTitle = sectionTitle end
    for _, field in ipairs(KEY_FIELDS) do
        if rule[field] then clone[field] = Remap(rule[field], kind) end
    end
    local req = rule.requiresChoice
    if req then clone.requiresChoice = { key = Remap(req.key, kind), values = req.values } end
    return clone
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
            local kept
            for _, kind in ipairs(Kinds.List) do
                if Applies(bits, kind) then
                    local key = Key(kind, rule.key)
                    -- A catalog file that declares the rule of a plate type itself (aura rows) keeps its own.
                    if key == rule.key then
                        kept = kind
                    elseif not declared[key] then
                        Add(Clone(rule, kind, key))
                    end
                end
            end
            -- The copy that keeps the legacy name follows its own type after the others were cloned from it.
            if kept then
                Follow(rule, kept)
                Add(rule)
            end
        end
    end
    spec.controls, spec.rules = controls, rules
end

-- Rules that only name another plate type's rule follow the type they belong to.
local function FollowKind()
    for _, rule in ipairs(spec.controls) do
        local kind = Kinds.KindOf(rule.key)
        if kind and not bitsOf[rule.key] then Follow(rule, kind) end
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
    local byKey = {}
    Kinds.Each(function(_, kind, stored) byKey[stored] = Key(kind, "look") end)
    -- Only a plate-owned setting can select that plate's look. Some Blizzard CVars also begin with "enemy" or "friendly".
    look.key = nil
    look.keyFor = function(key) return byKey[key] end
end

SplitControls()
FollowKind()
SplitLook()
SplitLookKeys()

-- Frame colors follow an explicit Suite palette. Blizzard plates and gameplay
-- signals (health, threat, interrupts and class colors) keep their own rules.
spec.look.extra = function(values, lookIndex, config)
    local palette = NS.DataTextLooks[lookIndex]
    for _, kind in ipairs(Kinds.List) do
        if config[Key(kind, "look")] ~= Kinds.LOOK_BLIZZARD then
            values[Key(kind, "enemyBorderColor")] = palette.border
            values[Key(kind, "enemyBackdropColor")] = palette.background
        end
    end
end
