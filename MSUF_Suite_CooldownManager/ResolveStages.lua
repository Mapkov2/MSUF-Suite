local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Builds in parts (Resolve.parts). The options rows run a build's claims and
-- collection only (Keys, Describe). Share groups the buffs on one place. In combat a resolve runs in stages over
-- frames (2026-10-28 M+ trace: 56 resolves after combat catalog changes,
-- 1.78 ms each, all in one frame): the inputs and every shown bar's keys
-- first, then at most STEP keys per frame filled into shadows of the live
-- entries, then one frame that applies the shadows and switches the plans
-- (Resolve's Publish). Until it lands every reader sees the last complete
-- build. A resolve request, a catalog event, an override or a retexture
-- while it stages starts it again; past RESTARTS, and in previews, the
-- build runs at once, as out of combat.
local wipe = C.wipe
local Resolve = C.Resolve
local parts = Resolve.parts
local CDM = NS.CDM
local SLOTS = CDM.SLOTS
local Catalog, EntryFill = C.Catalog, C.EntryFill
local CopySet = C.Const.CopySet
local EMPTY = C.EMPTY

------------------------------------------------------------------ options helpers
-- Keys a bar would hold for the current spec, shown or not, unlearned
-- Blizzard entries included (the page dims them). Cold.
function Resolve.Keys(slot, out, base)
    out = out or {}
    local i = CDM.SLOT_INDEX[slot]
    if not i then
        wipe(out)
        return out
    end
    local specLists, hidden, replaced = parts.SpecData(base)
    local presets = parts.PresetLists()
    parts.Claim(specLists, presets)
    local n = parts.Collect(i, parts.KindOf(i), specLists, hidden, replaced, true, out, presets)
    -- Equipment events and staged builds must keep the live claims.
    if base then parts.Claim((parts.SpecData()), presets) end
    -- Preset-only spells the character does not know, and healthstones the
    -- client has no item for, never show (Materialize).
    local presetSpell, consumable, PresetKnown = parts.presetSpell, parts.consumable, parts.PresetKnown
    local m = 0
    for j = 1, n do
        local key = out[j]
        local _, id = EntryFill.Parse(key)
        if (not presetSpell[key] or PresetKnown(key)) and not (consumable[key] and not Catalog.ItemIcon(id)) then
            m = m + 1
            out[m] = key
        end
    end
    for j = n, m + 1, -1 do out[j] = nil end
    return out
end
-- Fills a caller-owned table with the entry fields for one key without
-- touching the live entries. Nil when the key resolves to nothing.
function Resolve.Describe(key, out)
    out = out or {}
    out.blank = nil
    if not EntryFill.Fill(out, key) then return nil end
    out.key = key
    return out
end

------------------------------------------------------------------ shared places
-- "Share this place": buffs that take turns on one place of a buff row or
-- buff bar. The leader keeps the place and supplies the default look. Its choice `share`
-- names the others. They leave the bar's entries, and the leader's group or
-- slot asks Blizzard for all their auras. A selected master takes priority
-- while active. Otherwise the aura ending first wins (AuraContainers.lua).
local KIND, FAMILY = CDM.KIND, CDM.FAMILY
local at, host = {}, {}
-- Why one container cannot pick the entry for a place, nil when it can: it
-- watches one unit ("group" buffs and "both" need more), an own "timer" row
-- (AuraTimers.lua) and a "sound" that listens to the entry's own button
-- (Alerts.lua) are not its. "none": no buff at all. The menu words them.
local function Refusal(entry, view)
    local ids, unit = entry.auraIDs, entry.unit
    if entry.family ~= FAMILY.AURA or entry.src == "p" or not (ids and next(ids)) then return "none" end
    if unit ~= "player" and unit ~= "target" then return unit == "both" and unit or "group" end
    if C.AuraTimers.Wants(entry, view) then return "timer" end
    if C.Alerts.AuraSensor(entry) then return "sound" end
end
-- host[entry]: whose place it takes, itself for a leader. The first leader
-- of the bar wins, and a buff on another one's place leads none.
local function Assign(list, view)
    wipe(at)
    wipe(host)
    for i = 1, #list do at[list[i].key] = list[i] end
    for i = 1, #list do
        local entry = list[i]
        local keys = entry.ov and entry.ov.share
        if keys and not host[entry] and not Refusal(entry, view) then
            for key in keys:gmatch("%S+") do
                local mate = at[key]
                if mate and mate ~= entry and not host[mate] and not Refusal(mate, view)
                    and mate.unit == entry.unit and mate.auraHelpful == entry.auraHelpful then
                    host[entry], host[mate] = entry, entry
                end
            end
        end
    end
end
-- Both editors include spells that a live bar would have filtered out.
local function Away(entry)
    return entry.known == false or not Resolve.ConditionsAllow(entry.ov)
end
-- The editor lists all configured guests. Its fixed aura slots still watch
-- only those that can take this place in play.
local function AddMate(leader, entry, sign)
    if C.state.preview then
        local all = leader.previewMates or {}
        leader.previewMates, all[#all + 1] = all, entry
        if Away(entry) or Away(leader) then return sign .. "-" end
    end
    local mates = leader.mates or {}
    leader.mates, mates[#mates + 1] = mates, entry
    local master = leader.ov.shareMaster
    if master == entry.key or master == leader.key and not leader.placeMaster then
        leader.placeMaster = master == entry.key and entry or leader
        sign = sign .. "!" .. master
    end
    if leader.ov.shareStyle == entry.key then
        leader.placeStyle = entry
        sign = sign .. "*"
    end
    return sign
end
-- Moves the followers of one staged bar to plan.guests and their leaders'
-- mates. They keep their entry: sounds, action-bar glows and overrides
-- still find them. regrouped: Fold counts a new grouping as a changed list.
local function Split(plan, view)
    local staging, guests, sign, n = plan.staging, plan.guests or {}, "", 0
    wipe(guests)
    wipe(host)
    for i = 1, #staging do
        local entry = staging[i]
        entry.mates, entry.placeStyle, entry.placeMaster = nil, nil, nil
        if entry.previewMates then entry.previewMates = nil end
    end
    if plan.stagingKind ~= KIND.COOLDOWN then Assign(staging, view) end
    for i = 1, #staging do
        local entry = staging[i]
        local leader = host[entry]
        if leader and leader ~= entry then
            guests[#guests + 1] = entry
            sign = AddMate(leader, entry, sign .. leader.key .. ">" .. entry.key .. " ")
        else
            n = n + 1
            staging[n] = entry
        end
    end
    -- Only after all members have been assigned do we know whether the
    -- native slot can distinguish every buff and use its own appearance.
    if #guests > 0 then
        for i = 1, n do
            local owner = staging[i]
            if owner.placeMaster and not owner.mates[2] then owner.placeStyle = nil end
        end
    end
    for i = #staging, n + 1, -1 do staging[i] = nil end
    plan.guests, plan.regrouped, plan.grouping = guests, (plan.grouping or "") ~= sign, sign
end
-- "last": no choice is left. This build gives the places back, hidden bars
-- forget theirs, and later builds skip all of it.
function Resolve.Share(plans)
    local last = C.sharedPlaces == "last"
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local plan = plans[slot]
        if plan then
            Split(plan, C.views[slot])
            if last then plan.guests = nil end
        elseif last then
            plan = parts.PlanOf(slot)
            plan.guests, plan.grouping, plan.regrouped = nil, nil, nil
        end
    end
    if last then C.sharedPlaces = nil end
end
-- The same rule on a bar's keys under `choices` for the options and
-- previews. hosts[key]: the key whose place it takes; kinds[key]: equal for
-- buffs that can share one, nil for one that cannot; refused[key]: why not.
-- away[key]: not on the bar now (not learned, its talent conditions), so in
-- play the buffs on its place have their own.
function Resolve.Places(keys, view, choices)
    local list, hosts, kinds, refused, away = {}, {}, {}, {}, {}
    for i = 1, view.kind ~= KIND.COOLDOWN and #keys or 0 do
        local key = keys[i]
        local entry = Resolve.Describe(key)
        if entry then
            local ov = choices[key]
            entry.ov = type(ov) == "table" and ov or EMPTY
            entry.unit = entry.unit and EntryFill.ChosenUnit(entry.ov.auraUnit, entry.auraHelpful) or entry.unit
            C.AuraTimers.Classify(entry)
            list[#list + 1] = entry
            refused[key] = Refusal(entry, view)
            away[key] = Away(entry) or nil
            if not refused[key] then kinds[key] = entry.unit .. (entry.auraHelpful and "+" or "-") end
        end
    end
    Assign(list, view)
    for entry, leader in pairs(host) do hosts[entry.key] = leader.key end
    return hosts, kinds, refused, away
end
-- hosts of a bar as it is now; nil while no buff of it shares a place.
function Resolve.Hosts(keys, view, choices)
    for i = 1, #keys do
        local ov = choices[keys[i]]
        if type(ov) == "table" and ov.share and ov.share ~= "" then
            local hosts, _, _, away = Resolve.Places(keys, view, choices)
            return hosts, away
        end
    end
end
-- A bar's keys without the buffs on another one's place: what it draws. Also
-- their hosts, nil while no place is shared.
function Resolve.PlaceKeys(slot, out)
    local keys = Resolve.Keys(slot, out)
    local choices, n, styles = C.Choices(), 0
    local hosts, away = Resolve.Hosts(keys, C.views[slot] or EMPTY, choices)
    if not hosts then return keys end
    for i = 1, #keys do
        local key = keys[i]
        if not hosts[key] or hosts[key] == key then
            n = n + 1
            keys[n] = key
            local source, partner, master = CDM.PlaceStyleKey(key, choices[key], hosts, away)
            if partner or source ~= key or master then
                styles = styles or {}
                styles[key] = { key = source, partner = partner, master = master }
            end
        end
    end
    for i = #keys, n + 1, -1 do keys[i] = nil end
    return keys, hosts, styles
end

------------------------------------------------------------------ combat stages
local STEP, RESTARTS = 12, 2
-- Every field a fill writes (EntryFill, Materialize, AuraTimers.Classify);
-- auraIDs goes into the live entry's own set. The contract checks the list.
local FILL = { "src", "id", "family", "category", "selfAura", "hasAura", "charges", "hasRange", "equipSlot", "itemID",
    "spellCategory", "tooltip", "linked", "unit", "hideEmpty", "override", "prevOverride", "base", "spell", "known", "texture",
    "name", "auraHelpful", "ov", "timer", "slot", "index" }
local stage = Resolve.stage
stage.refill = { base = {}, known = {}, override = {}, charges = {}, icon = {}, item = {}, name = {} }
stage.keys, stage.counts, stage.kinds, stage.shown, stage.restarts = {}, {}, {}, {}, 0
Resolve.STEP, Resolve.FILL = STEP, FILL
-- shadows and their aura sets per key, kept across builds; order: the
-- entries this build placed, live or new.
local shadows, sets, shadowOf, order = {}, {}, {}, {}

-- Both directions publish exactly FILL, including nils. Keep auraIDs
-- separate so the live set keeps its identity across a staged rebuild.
local function CopyFill(dst, src)
    dst.src, dst.id, dst.family, dst.category = src.src, src.id, src.family, src.category
    dst.selfAura, dst.hasAura, dst.charges, dst.hasRange = src.selfAura, src.hasAura, src.charges, src.hasRange
    dst.equipSlot, dst.itemID, dst.spellCategory = src.equipSlot, src.itemID, src.spellCategory
    dst.tooltip, dst.linked, dst.unit, dst.hideEmpty = src.tooltip, src.linked, src.unit, src.hideEmpty
    dst.override, dst.prevOverride, dst.base, dst.spell = src.override, src.prevOverride, src.base, src.spell
    dst.known, dst.texture, dst.name, dst.auraHelpful = src.known, src.texture, src.name, src.auraHelpful
    dst.ov, dst.timer, dst.slot, dst.index = src.ov, src.timer, src.slot, src.index
end

function stage.Shadow(live)
    local key = live.key
    local shadow = shadows[key]
    if not shadow then
        shadow = { key = key }
        shadows[key] = shadow
    end
    CopyFill(shadow, live)
    local set
    if live.auraIDs then
        set = sets[key] or {}
        sets[key] = set
    end
    shadow.auraIDs = set
    shadowOf[live] = shadow
    return shadow
end
-- The live entry already has every staged field and the same aura set.
function stage.Keep(live) shadowOf[live] = nil end

-- The landing (Publish): shadows into their live entries, new entries into
-- the map. A live entry keeps its aura set's identity.
function stage.Apply()
    local entries = C.entries
    for i = 1, #order do
        local entry = order[i]
        local shadow = shadowOf[entry]
        if shadow then
            if entry.override ~= shadow.override then C.EntryFill.SetOverride(entry, shadow.override) end
            CopyFill(entry, shadow)
            local ids, live = shadow.auraIDs, entry.auraIDs
            if ids and live then
                CopySet(live, ids)
            else
                entry.auraIDs = ids
                if ids and ids == sets[entry.key] then sets[entry.key] = nil end
            end
        end
        entries[entry.key] = entry
    end
end

-- The inputs first (presets and claims), every shown bar's keys in the
-- next frame (Collect), then the fills.
local function Begin()
    local preview, spells, specLists, hidden, replaced, presets = parts.Prepare(stage)
    stage.on, stage.stale, stage.spells, stage.i, stage.j, stage.n = true, false, spells, 0, 1, 0
    stage.preview, stage.specLists, stage.hidden, stage.replaced, stage.presets = preview, specLists, hidden, replaced, presets
    wipe(shadowOf)
    wipe(order)
end
local function Collect()
    wipe(stage.shown)
    local views = C.views
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local view = views[slot]
        if view and view.on then
            local keys, kind = stage.keys[slot] or {}, parts.KindOf(i)
            stage.keys[slot], stage.kinds[slot], stage.shown[slot] = keys, kind, true
            stage.counts[slot] = parts.Collect(i, kind, stage.specLists, stage.hidden, stage.replaced, stage.preview, keys,
                stage.presets)
        end
    end
    stage.i = 1
end
-- Fills at most STEP keys.
local function Step()
    local budget = STEP
    while stage.i <= #SLOTS do
        local slot = SLOTS[stage.i].key
        if stage.shown[slot] then
            local keys, count, plan = stage.keys[slot], stage.counts[slot], parts.PlanOf(slot)
            local staging, n, j = plan.staging, stage.n, stage.j
            while j <= count do
                if budget == 0 then
                    stage.j, stage.n = j, n
                    return
                end
                budget = budget - 1
                local entry = parts.Materialize(keys[j], slot, n + 1, false, stage.spells, stage)
                j = j + 1
                if entry then
                    n = n + 1
                    staging[n] = entry
                    order[#order + 1] = entry
                end
            end
            for k = #staging, n + 1, -1 do staging[k] = nil end
            plan.stagingKind = stage.kinds[slot]
        end
        stage.i, stage.j, stage.n = stage.i + 1, 1, 0
    end
end
-- One stage per call: nil while it stages, C.plans and whether a list
-- changed when it lands, false when the build must run at once.
function Resolve.Stage(fresh)
    if C.state.preview then return false end
    local again = stage.on and (fresh or stage.stale)
    if again and stage.restarts >= RESTARTS then return false end
    if again or not stage.on then
        stage.restarts = again and stage.restarts + 1 or 0
        Begin()
        return nil
    end
    -- The keys and the landing get frames of their own.
    if stage.i == 0 then
        Collect()
        return nil
    elseif stage.i <= #SLOTS then
        Step()
        return nil
    end
    stage.on = false
    return parts.Publish(stage.shown, stage)
end
