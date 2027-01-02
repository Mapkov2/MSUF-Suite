local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Event routing. Rebuilt (cold) after a resolve that changed something:
-- spell, base, category, item and equip-slot maps to the entries on shown
-- bars, plus consumer arrays so each event walks only the entries that care
-- and registers only while an array is non-empty. The For* lookups run
-- inside combat events: no allocation, callbacks are prebuilt by the caller,
-- and the two-list spell case dedupes through one reused map of call stamps
-- (a raising callback leaves no stale mark behind). A lookup that matches
-- nothing costs one or two table reads. Payload guards call the client's
-- issecretvalue directly (no Lua wrapper on hot paths).
local pairs = pairs
local SLOTS = NS.CDM.SLOTS
local K = C.Const
local COOLDOWN = K.KIND.COOLDOWN
local COOLDOWN_FAMILY, AURA_FAMILY = K.FAMILY.COOLDOWN, K.FAMILY.AURA
local issecret = _G.issecretvalue
local Ranks, EMPTY = C.Ranks, C.EMPTY

-- countedSet: the counted entries by entry, for SPELL_UPDATE_USES routing.
-- spells: cooldown entries that follow a spell, not an item or a potion category.
-- gated: entries shown only while usable (asked by the usable sweep, Effects.GateUsable).
-- byTotem/totems: totem slot entries, which follow PLAYER_TOTEM_UPDATE only.
local Index = { bySpell = {}, byBase = {}, byCategory = {}, byItem = {}, byEquip = {}, byTotem = {}, countedSet = {},
    cooldown = {}, spells = {}, gcd = {}, charged = {}, counted = {}, ranged = {}, usable = {}, proc = {}, ready = {},
    items = {}, bags = {}, aura = {}, overlay = {}, assist = {}, gated = {}, totems = {},
    fastUsable = {}, tintUsable = {}, overrideSounds = {} }
C.Index = Index

local ARRAYS = { "cooldown", "spells", "gcd", "charged", "counted", "ranged", "usable", "proc", "ready", "items", "bags", "aura", "overlay", "assist",
    "gated", "totems", "fastUsable", "tintUsable" }
local MAPS = { "bySpell", "byBase", "byCategory", "byItem", "byEquip", "byTotem" }
local pool = {}
local indexedGlobalGCD
-- entry -> stamp of the last two-list ForSpell call that reached it.
local seen, seenStamp = {}, 0

local function Release(map)
    for key, list in pairs(map) do
        for i = #list, 1, -1 do list[i] = nil end
        pool[#pool + 1] = list
        map[key] = nil
    end
end
-- An entry adds all its IDs in a row, so a repeated ID (base == tooltip, an
-- override also listed as linked) is caught by comparing with the last item.
local function Add(map, key, entry)
    if key == nil then return end
    local list = map[key]
    if not list then
        local n = #pool
        list = pool[n]
        if list then
            pool[n] = nil
        else
            list = {}
        end
        map[key] = list
    end
    if list[#list] ~= entry then list[#list + 1] = entry end
end
local function Push(list, entry) list[#list + 1] = entry end

-- Classify from the resolved spell's cost only on binding, including
-- spells with a cooldown or charges. The live answer comes from the same
-- IsSpellUsable read as the tint and "Show only when usable".
local READY_MODE = NS.CDM.READY_MODE
function Index.ResourceMode(entry, mode)
    local spell = entry.spell
    if entry.family ~= COOLDOWN_FAMILY or (entry.src ~= "s" and entry.src ~= "b")
        or entry.equipSlot or (entry.spellCategory or 0) ~= 0 or issecret(spell) or not spell then return false end
    if mode and mode ~= READY_MODE.AUTO then return mode == READY_MODE.RESOURCES end
    local costs = C_Spell.GetSpellPowerCost(spell)
    return not issecret(costs) and type(costs) == "table" and not issecret(costs[1]) and costs[1] ~= nil
end

local function PrepareRules(entry, view)
    local rules = entry.cooldownRules
    if not rules or rules.owner ~= entry then rules = { owner = entry } end
    local ov = entry.ov
    rules.view, rules.directView = view, nil
    local showGCD = ov.showGCD
    if showGCD == nil then showGCD = C.state.showGCD end
    entry.indexedShowGCD, entry.indexedGCDChoices = showGCD == true, ov
    local mode = Index.ResourceMode(entry, ov.readyMode)
    if mode ~= entry.resourceMode or rules.spell ~= entry.spell then
        entry.resourceMode, entry.resourceLow, rules.spell = mode, nil, entry.spell
        entry.resourcesAvailable = nil
    end
    rules.readyResources = mode or view and K.Pick(ov, view, "readyResources")
    rules.readyGlow = view and K.Pick(ov, view, "readyGlow")
    rules.fullChargeGlow = view and K.Pick(ov, view, "fullChargeGlow")
    rules.procGlow = view and K.Pick(ov, view, "procGlow")
    entry.cooldownRules = rules
    return rules
end

-- Settings may change between the events that share the queued index pass.
-- Publish the new rules immediately for entries the old index still holds.
function Index.SettingsChanged(slot, view)
    C.Flush.dirty.index = true
    local plan = C.plans[slot]
    if not plan then return end
    for _, entry in ipairs(plan.entries) do
        if entry.cooldownRules then PrepareRules(entry, view) end
    end
end

function Index.RefreshGlobalGCD(on)
    indexedGlobalGCD = on
    for _, entry in ipairs(Index.cooldown) do
        if entry.ov.showGCD == nil and entry.cooldownRules then entry.indexedShowGCD = on end
    end
end

local function AddCooldown(entry, view)
    local bySpell = Index.bySpell
    Push(Index.cooldown, entry)
    Add(bySpell, entry.base, entry)
    Add(bySpell, entry.override, entry)
    Add(bySpell, entry.tooltip, entry)
    local linked = entry.linked
    for i = 1, #linked do Add(bySpell, linked[i], entry) end
    -- The override may already be gone when its cooldown event arrives.
    Add(bySpell, entry.prevOverride, entry)
    -- A category of 0 is no category (plain spells), and 0 is truthy in Lua.
    local spell, category = entry.spell, entry.spellCategory
    if category == 0 then category = nil end
    Add(Index.byCategory, category, entry)
    Add(Index.byItem, entry.itemID, entry)
    Add(Index.byEquip, entry.equipSlot, entry)
    local item = entry.src == "i" or entry.src == "e" or entry.equipSlot ~= nil
    local ov = entry.ov
    local rules = entry.cooldownRules
    if not rules or rules.owner ~= entry or rules.view ~= view or entry.indexedGCDChoices ~= ov or rules.spell ~= spell then
        rules = PrepareRules(entry, view)
    end
    -- Compile the source only. The actual spell and its answers stay live.
    rules.directView = not item and not category and view and (view.usable or rules.readyResources) and view or nil
    if not item and not category then Push(Index.spells, entry) end
    if entry.indexedShowGCD then Push(Index.gcd, entry) end
    if entry.charges then Push(Index.charged, entry) end
    -- Use counts (SPELL_UPDATE_USES) only matter where spell counts show
    -- (the entry's or the bar's choice); items and potion categories show
    -- their bag count instead.
    if spell and view and not item and not category and K.Choice(ov.stackText, K.BarStacks(view, true)) then
        Push(Index.counted, entry)
        Index.countedSet[entry] = true
    end
    if entry.hasRange and view and view.range and not view.numbers then Push(Index.ranged, entry) end
    -- Equipment-slot entries have no usable query or tint state to refresh.
    -- Explicit item entries still use IsUsableItem, even with an equip slot.
    -- A saved resource condition alone has no output when its glows and
    -- tint are off. Resource mode also owns opacity, visibility and alerts.
    if (spell or category and rules.readyResources) and view and (entry.src == "i" or not (entry.equipSlot or entry.src == "e")) then
        -- Preserve the existing deadline for other entries' visibility gates.
        if rules.readyResources then Index.usableInterval = .1 end
        -- Dynamic bag and category sources also need catch-up on reveal.
        local resources = rules.readyResources and (item or category or entry.resourceMode or rules.readyGlow or rules.fullChargeGlow or ov.usableOnly)
        if view.usable and not view.numbers or resources then
            Push(Index.usable, entry)
            Push((rules.readyResources or ov.usableOnly) and Index.fastUsable or Index.tintUsable, entry)
        end
    end
    if spell and rules.procGlow then Push(Index.proc, entry) end
    -- Ready glows flip on combat edges only where one is wanted.
    if rules.readyGlow or rules.fullChargeGlow then Push(Index.ready, entry) end
    -- Item, equipment-slot (custom entries, or Blizzard's trinkets on whichever
    -- bar holds them, Essential by default) and potion-category entries follow
    -- bag contents. Healthstone categories also follow bag cooldowns so their
    -- held combat state and remaining uses update without a spell payload.
    if item or category then Push(Index.items, entry) end
    if item or entry.hideEmpty then Push(Index.bags, entry) end
    if entry.hasAura and entry.auraIDs and view and not view.cooldownDuration and not view.numbers
        and K.Pick(ov, view, "showAura") then Push(Index.overlay, entry) end
    if spell and view and view.assist then Push(Index.assist, entry) end
end

-- WoW Forever (EntryFill's C.Ranks): a cooldown event may name any rank of
-- the entry's spell, so every rank routes to it. Retail keeps the plain
-- AddCooldown, with no rank work per entry.
if Ranks.on then
    local plainAdd, Family = AddCooldown, Ranks.Family
    AddCooldown = function(entry, view)
        plainAdd(entry, view)
        local ranks = Family(entry.base)
        for i = 1, #(ranks or EMPTY) do Add(Index.bySpell, ranks[i], entry) end
    end
end

-- Rare per-spell choices route in a pass of their own, only while a choice
-- of any specialization uses one (C.routedChoices, Settings.DecodeData):
-- usability gates, spell alerts, replacement sounds and item aura overlays.
function Index.SpellEntry(entry)
    return entry.family == COOLDOWN_FAMILY and entry.base and (entry.src == "b" or entry.src == "s")
        and not entry.equipSlot and (entry.spellCategory or 0) == 0
end
local function RouteSounds(entry, ov)
    if not (ov.procSound or ov.overrideSound) or not Index.SpellEntry(entry) then return false end
    -- Bind silently, once per base. An icon-only change may be newer than
    -- the viewer's record when a settings change rebuilds the index.
    local base = entry.base
    if ov.overrideSound and ov.overrideSound ~= "" and not Index.overrideSounds[base] then
        local id = C_Spell.GetOverrideSpell(base)
        Index.overrideSounds[base] = not issecret(id) and type(id) == "number" and id > 0 and id or entry.spell
    end
    return ov.procSound and ov.procSound ~= ""
end
local function RouteChoices()
    local plans, views = C.plans, C.views
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local plan, view = plans[slot], views[slot]
        if plan and view and plan.kind == COOLDOWN then
            local entries = plan.entries
            for j = 1, #entries do
                local entry = entries[j]
                local ov, spell, src = entry.ov, entry.spell, entry.src
                if ov and src ~= "p" and entry.family == COOLDOWN_FAMILY then
                    if ov.usableOnly and spell and (src == "i" or not (entry.equipSlot or src == "e")) then
                        Push(Index.gated, entry)
                    end
                    local rules = entry.cooldownRules
                    local listen = spell and RouteSounds(entry, ov)
                    if (listen or ov.procOnly) and spell and not (rules and rules.procGlow
                        or not rules and K.Pick(ov, view, "procGlow")) then Push(Index.proc, entry) end
                    if ov.itemAura and entry.hasAura and entry.auraIDs and not view.cooldownDuration and not view.numbers
                        and not K.Pick(ov, view, "showAura") then Push(Index.overlay, entry) end
                end
            end
        end
    end
end

-- A list can skip the query maps only while each spell has a single
-- owner across the entire index, including aliases in the other list.
local function DirectCount(list)
    for i = 1, #list do
        local entry = list[i]
        if entry.src == "i" or (entry.spellCategory or 0) ~= 0 then return end
        local spell = entry.spell
        if issecret(spell) or not spell then return end
        local owners = Index.bySpell[spell]
        if not owners or owners[1] ~= entry or owners[2] then return end
    end
    return #list
end
local function ClearDirectUsable()
    Index.usable.directCount, Index.fastUsable.directCount, Index.tintUsable.directCount = nil, nil, nil
end

local function ComputeSharedFlags()
    local bySpell, byCategory = Index.bySpell, Index.byCategory
    local sharedTime, sharedGCD = false, false
    for _, list in pairs(bySpell) do
        if #list > 1 then
            sharedTime = true
            break
        end
    end
    if not sharedTime then
        for _, list in pairs(byCategory) do
            if #list > 1 then
                sharedTime = true
                break
            end
        end
    end
    if sharedTime then
        local gcd = Index.gcd
        for i = 1, #gcd do
            local entry = gcd[i]
            local cat = entry.spellCategory
            local b, o, t = entry.base, entry.override, entry.tooltip
            if (b and bySpell[b] and #bySpell[b] > 1) or (o and bySpell[o] and #bySpell[o] > 1)
                or (t and bySpell[t] and #bySpell[t] > 1)
                or (cat and cat ~= 0 and byCategory[cat] and #byCategory[cat] > 1) then
                sharedGCD = true
                break
            end
        end
    end
    Index.hasSharedTimeSpells, Index.hasSharedGCDSpells = sharedTime, sharedGCD
end

function Index.Rebuild()
    ClearDirectUsable()
    local gcd = C.state.showGCD == true
    if indexedGlobalGCD ~= gcd then Index.RefreshGlobalGCD(gcd) end
    Index.hasSharedTimeSpells, Index.hasSharedGCDSpells = false, false
    Index.usableInterval = .2
    for i = 1, #MAPS do Release(Index[MAPS[i]]) end
    for i = 1, #ARRAYS do
        local list = Index[ARRAYS[i]]
        for j = #list, 1, -1 do list[j] = nil end
    end
    for entry in pairs(seen) do seen[entry] = nil end
    C.wipe(Index.countedSet)
    C.wipe(Index.overrideSounds)
    local plans, views = C.plans, C.views
    local byBase = Index.byBase
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local plan = plans[slot]
        if plan then
            local view, entries = views[slot], plan.entries
            local cooldownBar = plan.kind == COOLDOWN
            for j = 1, #entries do
                local entry = entries[j]
                local src = entry.src
                -- Placeholders never read live state.
                if src ~= "p" then
                    -- Override updates find their entries by base spell.
                    Add(byBase, entry.base, entry)
                    if cooldownBar then
                        -- A totem slot has no spell, item or cooldown event:
                        -- its slot routes it, and nothing else does.
                        if src == "t" then
                            Add(Index.byTotem, entry.id, entry)
                            Push(Index.totems, entry)
                        elseif entry.family == COOLDOWN_FAMILY then
                            AddCooldown(entry, view)
                        end
                    elseif entry.family == AURA_FAMILY then
                        Push(Index.aura, entry)
                    end
                end
            end
            -- Buffs on another one's place (Resolve.Share) keep their events.
            if plan.guests then
                for _, entry in ipairs(plan.guests) do
                    Add(byBase, entry.base, entry)
                    Push(Index.aura, entry)
                end
            end
        end
    end
    Index.mixedUsable = Index.usableInterval == .1 and #Index.tintUsable > 0
    if C.routedChoices then RouteChoices() end
    -- Aliases and categories can converge on the same current spell. Enable
    -- within-flush snapshots only when the cold routing plan has sharing.
    ComputeSharedFlags()
    if Index.mixedUsable then
        -- Only fast and combined sweeps feed the visibility gates.
        local fast, tint = Index.fastUsable, Index.tintUsable
        local fastCount = #Index.gated == 0 and DirectCount(fast)
        local tintCount = DirectCount(tint)
        fast.directCount, tint.directCount = fastCount, tintCount
        if fastCount and tintCount then Index.usable.directCount = #Index.usable end
    elseif #Index.gated == 0 then
        Index.usable.directCount = DirectCount(Index.usable)
    end
end

-- An override can turn a normal cooldown into a resource spell in combat.
-- Rebuild the consumer lists only when the resource rule actually changes.
function Index.OverrideResources(entry)
    local rules = entry.cooldownRules
    if not rules or rules.spell == entry.spell then return end
    ClearDirectUsable()
    local previous = entry.resourceMode
    PrepareRules(entry, C.views[entry.slot])
    if previous ~= entry.resourceMode then C.Flush.dirty.index = true end
end

-- An override that arrived in combat routes its new ID without a rebuild.
-- Cooldown entries only; the next rebuild drops IDs that are gone.
function Index.AddSpell(entry, id)
    if id == nil or entry.family ~= COOLDOWN_FAMILY then return end
    local list = Index.bySpell[id]
    if list then
        if #list > 1 or list[1] ~= entry then
            ClearDirectUsable()
            Index.hasSharedTimeSpells = true
            if entry.indexedShowGCD or list[1].indexedShowGCD then Index.hasSharedGCDSpells = true end
        end
        for i = 1, #list do
            if list[i] == entry then
                return
            end
        end
    end
    Add(Index.bySpell, id, entry)
end

------------------------------------------------------------------ lookups
local function Each(list, fn)
    if not list then return 0 end
    local n = #list
    for i = 1, n do fn(list[i]) end
    return n
end

-- SPELL_UPDATE_COOLDOWN / USES / RANGE / GLOW payloads: spellID (base or
-- override) and optional baseSpellID. Each matching entry is called once.
function Index.ForSpell(spellID, baseSpellID, fn)
    local bySpell = Index.bySpell
    local a, b
    if not issecret(spellID) and spellID then a = bySpell[spellID] end
    if not issecret(baseSpellID) and baseSpellID then b = bySpell[baseSpellID] end
    if a == b then b = nil end
    if not a then a, b = b, nil end
    if not a then return 0 end
    if not b then return Each(a, fn) end
    -- Marks are this call's stamp, so nothing needs clearing afterwards and
    -- a callback that raises (the event handler is not isolated) cannot
    -- hide an entry from the next lookup.
    seenStamp = seenStamp + 1
    local mark = seenStamp
    local n = #a
    for i = 1, n do
        local entry = a[i]
        seen[entry] = mark
        fn(entry)
    end
    for i = 1, #b do
        local entry = b[i]
        if seen[entry] ~= mark then
            n = n + 1
            fn(entry)
        end
    end
    return n
end
function Index.ForBase(base, fn)
    if issecret(base) or not base then return 0 end
    return Each(Index.byBase[base], fn)
end
function Index.ForCategory(category, fn)
    if issecret(category) or not category then return 0 end
    return Each(Index.byCategory[category], fn)
end
function Index.ForItem(itemID, fn)
    if issecret(itemID) or not itemID then return 0 end
    return Each(Index.byItem[itemID], fn)
end
-- PLAYER_TOTEM_UPDATE's slot; an unreadable one reaches every totem entry.
function Index.ForTotem(slot, fn)
    if issecret(slot) or not slot then return Each(Index.totems, fn) end
    return Each(Index.byTotem[slot], fn)
end
