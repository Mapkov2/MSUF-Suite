local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Exports for the options page, MSUF Edit Mode and MSUF: bar
-- and picker rows, Blizzard's layout snapshot, previews, status, sounds,
-- the position conversions that keep a bar in place when its growth edge
-- moves, and the movers. A loaded but inactive module answers from a cold
-- settings snapshot (C.Cold). The preview export stays in Controller.lua
-- and the spec export in Events.lua, with the state they use.
local M = C.M
local ID = "cooldownManager"
local CDM = NS.CDM
local SLOTS, KEYS = CDM.SLOTS, CDM.KEYS
local EMPTY = C.EMPTY
local K = C.Const
local KIND = K.KIND
local Finite, Clamp = S.Finite, K.Clamp
local Dispatch = S.Dispatch
local Cold = C.Cold
local ceil, min, max = math.ceil, math.min, math.max
local wipe = C.wipe

------------------------------------------------------------------ bar and picker rows
local keyScratch, describe, homes = {}, {}, {}

-- A press on the suite action bars (MSUF_Suite_ActionBars calls it) lights
-- the icons of the pressed spell. Published only while that is wanted (the
-- module runs and "Show action bar presses on cooldown icons" is on), so
-- the action bars read no action on a press otherwise.
local function ActionPressed(spellID)
    if not M.active or not S.Public(spellID) or type(spellID) ~= "number" then return end
    C.Index.ForSpell(spellID, nil, C.Effects.Press)
end
function C.PressBridge()
    S.CooldownManagerActionPressed = M.active == true and C.state.pressFeedback == true and ActionPressed or nil
end

-- Why a listed entry does not show on its bar now: "cap" (past Maximum
-- icons), "totem" (an empty totem slot), "ready" (Hide icons that are
-- ready), "charges" or "empty" (no bag stock, Time: entry.empty); nil
-- while it shows.
local function HiddenBy(placed, cap, ov, view, live, desc)
    if cap ~= nil and placed >= cap then return "cap" end
    if live ~= nil and live.src == "t" and live.empty == true then return "totem" end
    local hide = ov.hideReady
    if hide == nil then hide = view.hideReady == true end
    if hide and not ov.hideCooling and not desc.blank and live ~= nil and desc.family == K.FAMILY.COOLDOWN and not live.cooling
        and (not live.resourceMode or live.resourcesAvailable) then return "ready" end
    if live ~= nil and live.empty == true then return live.charges and "charges" or "empty" end
end

-- Recheck existing, uncapped tiles without resolving the list again.
local function TileReason(slot, key)
    if NS.IsSecret(slot) or NS.IsSecret(key) then return end
    local entry = C.entries[key]
    if entry and entry.slot == slot then
        return HiddenBy(0, nil, entry.ov or EMPTY, C.views[slot], entry, entry)
    end
end

-- Keep a change pending even if the rule changes back while simulated icons still hold the old counts.
function S.CooldownManagerEmptyRules(slot)
    if NS.IsSecret(slot) or not CDM.SLOT_INDEX[slot] then return end
    local previous, stock, charges, pending
    local function Changed(peek)
        local view = C.views[slot]
        if not M.active or not view or view.kind ~= KIND.COOLDOWN then
            previous = nil
            return false
        end
        if previous ~= view or stock ~= view.hideOutOfStock or charges ~= view.hideNoCharges then
            previous, stock, charges, pending = view, view.hideOutOfStock, view.hideNoCharges, true
        end
        if pending and not C.Preview.sim and not C.Flush.behavior[slot] then
            if not peek then pending = false end
            return true
        end
        return false
    end
    return Changed, TileReason
end

-- The editor may be showing shared choices while the active specialization
-- overrides them. Report the automatic default independently of either.
function S.CooldownManagerResourceReady(key)
    local entry = C.entries[key] or C.Resolve.Describe(key, describe)
    return entry and C.Index.ResourceMode(entry) or false
end

-- The bar's keys for the current spec in display order, unlearned ones
-- included; hidden (and hiddenBy) marks what a bar rule hides in live play.
-- Entries past Maximum icons that "Send excess cooldowns to" moves to
-- another bar are not hidden: movedTo names the bar they show on.
-- Used only by additive starter setup to recognize already placed native
-- and custom auras with the same public IDs and recipient type.
local function StarterAuraKeys(entry)
    if entry.family ~= K.FAMILY.AURA or not entry.auraIDs then return end
    local prefix
    if entry.unit == "target" and entry.auraHelpful == false then prefix = "d"
    elseif entry.unit == "player" then
        prefix = "a"
    end
    if not prefix then return end
    local keys = {}
    for id in pairs(entry.auraIDs) do keys[prefix .. C.Ranks.Canon(id)] = true end
    return keys
end

-- "Share this place" in rows: a follower names the buff whose place it takes
-- (placeOf), that one its followers (guests) and the first one's icon.
local function ShareRows(rows, hosts)
    local byKey = {}
    for i = 1, #rows do byKey[rows[i].key] = rows[i] end
    for i = 1, #rows do
        local row = rows[i]
        local leader = hosts[row.key] ~= row.key and byKey[hosts[row.key]]
        if leader then
            local name = S.PublicText(row.name) or row.key
            row.placeOf = S.PublicText(leader.name) or leader.key
            leader.guests = leader.guests and leader.guests .. ", " .. name or name
            leader.guestTexture = leader.guestTexture or row.texture or K.QUESTION_ICON
        end
    end
end

function S.CooldownManagerBarEntries(slot, starterAliases, base)
    local rows = {}
    if not CDM.SLOT_INDEX[slot] then return rows end
    Cold()
    -- Use the same stored or pending talent-group copy that supplied the live lists.
    local keys = C.Resolve.Keys(slot, keyScratch, base and CDM.Codec.DecodeLists(C.listsText) or nil)
    local view = C.views[slot] or EMPTY
    local cap = view.kind == KIND.COOLDOWN and view.maxIcons
    if type(cap) ~= "number" or cap <= 0 then cap = nil end
    local moved = cap and C.Resolve.OverflowTarget(slot)
    local spells = C.Choices()
    -- Only learned entries take a place (Resolve builds nothing else).
    local placed = 0
    for i = 1, #keys do
        local key = keys[i]
        local live = C.entries[key]
        if live and live.slot ~= slot then live = nil end
        local desc = live or C.Resolve.Describe(key, describe)
        if desc then
            local ov = spells[key]
            if type(ov) ~= "table" then ov = EMPTY end
            local hiddenBy = HiddenBy(placed, cap, ov, view, live, desc)
            if desc.known ~= false and (moved or not live or not live.hidden or C.Layout.KeepGap(live, view)) then placed = placed + 1 end
            local movedTo = hiddenBy == "cap" and moved or nil
            if movedTo then hiddenBy = nil end
            local texture = ov.icon or C.DisplayRules.PotionTexture(ov, live) or desc.texture
            rows[#rows + 1] = { key = key, name = desc.name, texture = texture, known = desc.known ~= false, family = desc.family,
                unit = desc.unit, auraHelpful = desc.auraHelpful,
                hasAura = desc.hasAura == true, hidden = hiddenBy ~= nil, hiddenBy = hiddenBy, movedTo = movedTo }
            if starterAliases then rows[#rows].starterAuraKeys = StarterAuraKeys(desc) end
        end
    end
    local hosts = C.Resolve.Hosts(keys, view, spells)
    if hosts then ShareRows(rows, hosts) end
    return rows
end
-- What the popover's "Share this place" row edits: Resolve.Places under the
-- choices of the scope it shows.
function S.CooldownManagerPlaces(slot, choices)
    Cold()
    return C.Resolve.Places(C.Resolve.Keys(slot), C.views[slot] or EMPTY, choices)
end

-- Read the active Blizzard CooldownViewer layout for this specialization.
-- Order and category moves come from Catalog.Rebuild; hidden pseudo-categories
-- are absent. Include unlearned entries so a talent switch keeps its layout.
-- This only returns a copy: importing is an explicit options-page action.
function S.CooldownManagerBlizzardSnapshot()
    Cold()
    local catalog = C.Catalog
    if not catalog.Ready() then return nil, "Blizzard's cooldown list is not ready yet." end
    catalog.Rebuild()
    if not C.state.specTag or catalog.specTag ~= C.state.specTag then
        return nil, "Blizzard's cooldown list is not ready yet."
    end
    local bars = { ess = {}, uti = {}, buf = {}, bar = {}, ext = {} }
    local count = 0
    for slot, list in pairs(bars) do
        for pass = 1, 2 do
            for i = 1, #catalog.order do
                local rec = catalog.records[catalog.order[i]]
                if rec and rec.bar == slot and (catalog.TAIL[rec.category] == true) == (pass == 2) then
                    list[#list + 1] = rec.key
                    count = count + 1
                end
            end
        end
    end
    if count == 0 then return nil, "Blizzard's cooldown list is empty." end
    return bars
end

-- Picker rows of one family; slot is the bar each entry lives on now. buffBar:
-- "Add new Blizzard buff bars here" collects it (Resolve's route).
function S.CooldownManagerCatalogEntries(family)
    Cold()
    wipe(homes)
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local keys = C.Resolve.Keys(slot, keyScratch)
        for j = 1, #keys do
            if homes[keys[j]] == nil then homes[keys[j]] = slot end
        end
    end
    local rows, defaults = C.Catalog.List(family), {}
    if C.Resolve.parts.PresetLists().ess then
        for _, key in ipairs(C.Catalog.defaultByBar.bar) do defaults[key] = true end
    end
    for i = 1, #rows do
        local row = rows[i]
        row.slot, row.buffBar = homes[row.key], defaults[row.key] or C.Catalog.BAR_OF[row.category] == "bar"
    end
    return rows
end

-- Shared rows claim a single native cooldown for linked, base and override
-- spells. Inspect only the saved shared entries, and only on a detach click.
function S.CooldownManagerSharedAliases(key, target, shared, aliases)
    if not target then
        Cold()
        C.Resolve.parts.PresetLists()
    end
    local map = target and target.spellKey or C.Resolve.parts.spellKey
    local function Native(entry)
        if CDM.EntryKind(entry) ~= "s" then return end
        local id = CDM.EntryID(entry)
        return map[id] or not target and map[C.EntryFill.BaseSpell(id)]
    end
    local claim = Native(key)
    if not claim then return end
    for _, list in pairs(shared) do
        for _, entry in ipairs(list) do
            if Native(entry) == claim then aliases[entry] = true end
        end
    end
end

local function ItemOwner(key, target)
    if target then return target.alias[key] or key end
    return C.Resolve.parts.Canon(key)
end
-- Only an item stand-in can own several unlearned native records. Second result: the key is such an item or record at all.
function S.CooldownManagerItemNames(key, target)
    local consumable = C.Resolve.parts.consumable
    local native = CDM.EntryKind(key) == "b"
    if not native and not consumable[key] then return end
    if not target then Cold() end
    local records = target and target.records or C.Catalog.records
    if native then
        local rec = records[target and key or CDM.EntryID(key)]
        if not rec or not rec.spellCategory then return end
    end
    if not target then C.Resolve.parts.PresetLists() end
    local owner, names = ItemOwner(key, target)
    if owner ~= key then names = { [key] = true, [owner] = true } end
    for item in pairs(consumable) do
        if item ~= key and ItemOwner(item, target) == owner then
            names = names or { [key] = true }
            names[item] = true
        end
    end
    if consumable[owner] then
        for _, rec in pairs(records) do
            if rec.spellCategory and rec.key ~= key and ItemOwner(rec.key, target) == owner then
                names = names or { [key] = true }
                names[rec.key] = true
            end
        end
    end
    return names, true
end

-- Picker group rows (Presets.Category): per group, the entry keys of the
-- character's known spells, each once in the group's order, and the icon of
-- the first (keys.icon). A spell that Blizzard's catalog tracks gives that
-- record's key (the Defensives bar claims it the same way), any other its
-- plain spell key; plain: spell keys only, for shared groups. Known is the
-- player's or the pet's spell book, so a client without a spell (WoW
-- Forever) never gets it. Cold: one call per picker build.
local tracked, listed = {}, {}
-- Every rank of a ranked spell names the record (WoW Forever, Ranks.Claim).
local function Track(id, key) C.Ranks.Claim(tracked, id, key) end

-- Spell IDs belong to Forever's spellbook. Aura rows use the spell that
-- grants the aura as their learned-spell check when the IDs differ.
local SHAMAN_COOLDOWNS = { 8042, 8050, 8056, 17364, 16188, 16166, 8143, 8177, 16190, 370 }
local SHAMAN_BUFFS = { { 324, 324 }, { 408510, 408510 }, { 16164, 16246 }, { 408498, 408505 } }
local SHAMAN_DEBUFFS = { { 8050, 8050 }, { 8056, 8056 } }

local function KnownShamanAuras(entries, prefix)
    local fill, keys = C.EntryFill, {}
    for i = 1, #entries do
        local spell, aura = entries[i][1], entries[i][2]
        if fill.Known(spell) then
            keys[#keys + 1] = prefix .. C.Ranks.Canon(aura)
            keys.icon = keys.icon or C.Catalog.SpellTexture(aura)
        end
    end
    return keys
end

local function ShamanGroup(fill, catalog)
    local keys = {}
    wipe(listed)
    for i = 1, #SHAMAN_COOLDOWNS do
        local spell = SHAMAN_COOLDOWNS[i]
        local base = fill.KeySpell(spell)
        if fill.Known(spell) or fill.Known(base) then
            local key = tracked[spell] or tracked[base] or "s" .. base
            if not listed[key] then
                listed[key] = true
                keys[#keys + 1] = key
                keys.icon = keys.icon or catalog.SpellTexture(base)
            end
        end
    end
    return keys
end

-- A spell that an edited specialization knows by its own saved or guide catalog, never by this character's spellbook.
local function TargetKey(target, id, base, plain)
    local key = target.spellKey[id] or target.spellKey[base]
    local known = target.knownSpells[id] == true
    if key then known = target.records[key].known ~= false end
    return known and (not plain and key or "s" .. base) or nil
end

-- target: the editor context of a specialization that is not the current one.
function S.CooldownManagerGroupKeys(plain, family, currentCharacter, target)
    local _, classToken = UnitClass("player")
    local shaman = NS.Client.isForever and currentCharacter and S.Public(classToken) and classToken == "SHAMAN"
    if family == K.FAMILY.AURA then
        if not shaman then return end
        Cold()
        return {
            shamanBuffs = KnownShamanAuras(SHAMAN_BUFFS, "a"),
            shamanDebuffs = KnownShamanAuras(SHAMAN_DEBUFFS, "d"),
        }
    end
    Cold()
    local Presets, Fill, Catalog = C.Presets, C.EntryFill, C.Catalog
    wipe(tracked)
    for i = 1, (plain or target) and 0 or #Catalog.order do
        local rec = Catalog.records[Catalog.order[i]]
        if rec and rec.family == K.FAMILY.COOLDOWN then
            Track(rec.spell, rec.key)
            Track(rec.override, rec.key)
            for j = 1, #(rec.linked or EMPTY) do Track(rec.linked[j], rec.key) end
        end
    end
    local out, classID, specID = {}, select(3, UnitClass("player")), CDM.BaseSpec(C.state.specID)
    if target then classID, specID = target.classID, target.base end
    for _, name in ipairs(Presets.CATEGORY_ORDER) do
        local keys = {}
        out[name] = keys
        wipe(listed)
        local byClass, bySpec = Presets.Category(name, classID, specID)
        for pass = 1, 2 do
            local ids = pass == 1 and byClass or bySpec
            for i = 1, #ids do
                local id = ids[i]
                local base, key = Fill.KeySpell(id), nil
                if target then
                    key = TargetKey(target, id, base, plain)
                elseif Fill.Known(id) or Fill.Known(base) then
                    -- Blizzard may list the spell only as the replacement a specialization brings.
                    key = not plain and (tracked[id] or tracked[base] or tracked[Fill.OverrideOf(base)]) or "s" .. base
                end
                if key and not listed[key] then
                    listed[key] = true
                    keys[#keys + 1] = key
                    keys.icon = keys.icon or Catalog.SpellTexture(base)
                end
            end
        end
    end
    if shaman then out.shamanCooldowns = ShamanGroup(Fill, Catalog) end
    return out
end

------------------------------------------------------------------ previews, status, sounds
-- rows: a one-row bar breaks in two (the "More rows" sample).
function S.CooldownManagerRenderPreview(parent, slot, maxWidth, maxHeight, classSample, choiceKey, choiceValue, rows)
    if not CDM.SLOT_INDEX[slot] or type(parent) ~= "table" then return nil end
    Cold()
    return C.Preview.Render(parent, slot, maxWidth, maxHeight, classSample, choiceKey, choiceValue, rows)
end
function S.CooldownManagerEditorBar(slot, out)
    return C.Preview.EditorBar(slot, out)
end

function S.CooldownManagerReleasePreview(parent)
    C.Preview.Release(parent)
end
function S.CooldownManagerSimulate(on)
    return C.Preview.Simulate(on)
end
function S.CooldownManagerPreviewReady(host, slot, sample)
    if NS.IsSecret(host) or not host or NS.IsSecret(slot) or NS.IsSecret(sample) then return end
    local view = C.views[slot]
    if not view or not view.on or NS.InCombat() or not M.active then sample = nil end
    C.Pulse.Sample(host, view, C.state, sample)
end

-- Holds the drawn bar in one situation (PreviewStates.lua). focus: the spell being
-- edited; stamp: a new value plays short effects again; setting: what changed.
function S.CooldownManagerPreviewState(parent, state, focus, stamp, setting)
    C.Preview.Hold(parent, state, focus, stamp, setting)
end
-- The assisted icon as a sample on parent; nil while it is off. draft: the settings with a hovered choice.
function S.CooldownManagerPreviewAssist(parent, draft) return C.Effects.RecommendationSample(parent, draft) end
function S.CooldownManagerMultiDotReady(includePending)
    return M.active == true and C.MultiDot.enabled == true and (not C.MultiDot.pending or includePending == true)
end
-- Only the editor's example icon is painted. No live action button is touched.
function S.CooldownManagerPreviewAction(icon, slot, fields)
    if NS.IsSecret(icon) or not icon or NS.IsSecret(slot) or NS.IsSecret(fields) then return end
    local view = slot and C.views[slot]
    if not view or not fields or NS.IsCombatLocked() then
        if icon.gStyle then C.Effects.SampleGlow(icon) end
        return
    end
    icon.entry = icon.entry or {}
    icon.entry.slot = slot
    local style, r, g, b = C.Const.GlowSpec(fields, view.glowStyle, view.glowTint, view.glowR, view.glowG, view.glowB)
    if icon.gStyle ~= style or icon.gR ~= r or icon.gG ~= g or icon.gB ~= b then
        C.Effects.SampleGlow(icon, style, r, g, b)
    end
end
function S.CooldownManagerPreviewGlow(parent, slot, key, style)
    if NS.IsSecret(parent) or NS.IsSecret(slot) or NS.IsSecret(key) or NS.IsSecret(style) then return end
    C.Preview.FocusGlow(parent, slot, key, style)
end

-- Moves with every Blizzard catalog rebuild; the page's tile memo keys on it.
function S.CooldownManagerGeneration() return C.Catalog.generation end
-- WoW Forever: the first rank of id's spell family and the family's ranks,
-- first rank first (Ranks); elsewhere id and nil. The picker files a typed
-- rank under its family and finds Blizzard's entry by any rank.
function S.CooldownManagerSpellRanks(id) return C.Ranks.Canon(id), C.Ranks.Family(id) end
function S.CooldownManagerFormKey(spell) return C.DisplayRules.FormKey(spell) end

function S.CooldownManagerConsumableCatalog()
    return C.Presets.PICKER_POTIONS, C.Presets.PICKER_RACIALS
end
-- The items an entry can stand for (ov.potionItem), and whether it shows the
-- best one in the bags without a choice (item families); nil: no such choice.
function S.CooldownManagerPotionChoices(key)
    local src, id = C.EntryFill.Parse(key)
    local rec = src == "b" and C.Catalog.records[id]
    local category = src == "i" and C.Presets.STOCK[id] or rec and rec.spellCategory
    local items = category and C.Presets.CATEGORY_ITEMS[category]
    if items and #items > 1 then return items, src == "i" end
end
function S.CooldownManagerItemQuality(item) return C.DisplayRules.QualityInfo(item) end
-- The name of a totem slot (t<slot>; WoW Forever's Shaman: its element) or
-- equipment slot (e<slot>) key for the picker; nil for other keys.
function S.CooldownManagerSlotLabel(key)
    local src, id = C.EntryFill.Parse(key)
    if src == "t" then return C.EntryFill.TotemLabel(id) end
    if src == "e" then return C.EntryFill.SlotLabel(id) end
end
-- Whether the spec has an MSUF profile row (Presets.RAID_ESSENTIALS): only
-- then do its built-in bars take the Suite's spec defaults (Resolve.ListOf).
function S.CooldownManagerProfileRow(spec) return C.Presets.RaidEssentials(NS.CDM.BaseSpec(spec)) ~= nil end

function S.CooldownManagerStatus()
    if not M.active then return nil end
    local mode, reason = C.Native.Mode()
    -- Every sentence is translated on its own and the reader gets them in a
    -- row: nothing is joined before it is translated.
    local sentences = { S.Text(mode == K.BLIZZARD.INVISIBLE and "Blizzard's cooldown bars keep running invisibly."
        or "Blizzard's cooldown bars are off.") }
    if reason then sentences[#sentences + 1] = reason end
    if not C.Catalog.Ready() then sentences[#sentences + 1] = S.Text("Waiting for Blizzard's cooldown data.") end
    return table.concat(sentences, " ")
end

function S.CooldownManagerPlaySound(value)
    return C.Alerts.Play(value, true)
end
function S.CooldownManagerPreviewSpeech(text)
    return C.Alerts.Speak(text)
end

------------------------------------------------------------------ position conversions
local offsetScratch = {}
-- Size of a bar's content as the layout will draw it. Cooldown bars count
-- their shown icons; aura bars reserve every resolved entry, player
-- entries first and target-row entries (Auras.TargetRow) from a new line,
-- as Layout.PlaceAuras draws them.
local function Extent(view, plan)
    local list = plan.entries
    if plan.kind == KIND.COOLDOWN then
        local n, preview = 0, C.state.preview
        for i = 1, #list do
            local entry = list[i]
            if entry.icon and (preview or not entry.hidden or C.Layout.KeepGap(entry, view)) then n = n + 1 end
        end
        return C.Layout.Offsets(view, n, offsetScratch)
    end
    local n1, n2 = C.Layout.AuraParts(list)
    if view.centerFirst == true and C.Grid.CenterFirst(view) then return C.Layout.Offsets(view, n1 + n2, offsetScratch) end
    local w, h, sp, per, vertical = C.Layout.Metrics(view)
    -- Fixed places on one line keep target entries on that line (Layout.PlaceAuras).
    local _, ordered, split, recipients = C.Layout.FixedAuras(view, list, n1)
    if recipients then n1, n2 = n1 - recipients, n2 + recipients end
    if ordered or split then n1, n2 = n1 + n2, 0 end
    local lines = ceil(n1 / per) + ceil(n2 / per)
    if lines == 0 then return w, h end
    local along, across = w, h
    if vertical then along, across = h, w end
    local full = n1 > n2 and n1 or n2
    if full > per then full = per end
    local extent, depth = full * along + (full - 1) * sp, lines * across + (lines - 1) * sp
    if vertical then return depth, extent end
    return extent, depth
end

-- The bar's view as it would be with another growth or orientation: reads
-- fall through to the live view, which is never written, so a raising
-- Extent cannot leave the live bar changed.
local probeMeta = {}
local probe = setmetatable({}, probeMeta)
local function Probe(view, grow, vertical, axis)
    probeMeta.__index = view
    probe.grow, probe.vertical, probe.fillAxis = grow, vertical, axis
    return probe
end

-- Grow direction and orientation move the growth-edge anchor. The new x/y
-- keep the bar's center where it is now (free bars that are shown only;
-- anyAnchor: attached bars too). The controller converts the riding
-- Essential bar through this as well (SyncViewerOffset).
local function Convert(slot, grow, vertical, anyAnchor, axis)
    local keys = KEYS[slot]
    if not keys then return nil end
    local values = {}
    if grow ~= nil and keys.grow then values[keys.grow] = grow end
    if vertical ~= nil and keys.vertical then values[keys.vertical] = vertical end
    local view, bar, plan = C.views[slot], C.bars[slot], C.plans[slot]
    if not (M.active and view and bar and bar.shown and plan and (anyAnchor or C.Layout.Free(slot)) and UIParent) then return values end
    local left, bottom, w, h = bar.frame:GetRect()
    local uiW, uiH = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Finite(left) and Finite(bottom) and Finite(w) and Finite(h) and Finite(uiW) and Finite(uiH)) then return values end
    local converted = Probe(view, grow, vertical, axis)
    local nw, nh = Extent(converted, plan)
    local point = C.Layout.Point(converted)
    probeMeta.__index = nil
    local dx, dy = K.EdgeOffset(point, nw, nh)
    values[keys.x], values[keys.y] = Clamp(keys.x, left + w / 2 - uiW / 2 + dx), Clamp(keys.y, bottom + h / 2 - uiH / 2 + dy)
    return values
end
C.Convert = Convert

function S.CooldownManagerConvertGrow(slot, grow, vertical, axis)
    if grow ~= K.GROW.DOWN and grow ~= K.GROW.UP then return nil end
    return Convert(slot, grow, vertical, false, axis)
end
function S.CooldownManagerConvertFill(slot, axis)
    local view = C.views[slot]
    if not view or ((view.fillAxis or 1) > 2) == (axis > 2) then return end
    local values = Convert(slot, nil, nil, false, axis)
    if values then values[KEYS[slot].fillAxis] = axis end
    return values
end
function S.CooldownManagerConvertVertical(slot, vertical)
    return Convert(slot, nil, vertical == true)
end

-- The Essential bar riding Blizzard's bar after an attach change counts
-- its x/y from that bar: turning free it keeps its place as an offset from
-- it (zero when a rectangle is unreadable). The flag travels with the
-- values, so SyncViewerOffset finds nothing to convert on that Refresh.
-- The layout reads the attach chain from C.views, so the new anchor is set
-- on the live view for that one isolated question and always put back.
local function RideAnchor(values, anchor)
    local view = C.views.ess
    if not (M.active and view) then return end
    local old = view.anchor
    view.anchor = anchor
    local rides = Dispatch(C.Layout.RidesViewer, "ess") == true
    view.anchor = old
    values.essOnViewer = rides
    if not rides then return end
    local keys = KEYS.ess
    values[keys.x], values[keys.y] = 0, 0
    local bar = C.bars.ess
    local vx, vy = C.Layout.ViewerPoint(view)
    if not (vx and bar and bar.shown) then return end
    local left, bottom, w, h = bar.frame:GetRect()
    if not (Finite(left) and Finite(bottom) and Finite(w) and Finite(h)) then return end
    local point = C.Layout.Point(view)
    local x = point == "LEFT" and left or point == "RIGHT" and left + w or left + w / 2
    local y = point == "TOP" and bottom + h or point == "BOTTOM" and bottom or bottom + h / 2
    values[keys.x], values[keys.y] = Clamp(keys.x, x - vx), Clamp(keys.y, y - vy)
end

-- Attach changes keep the bar on screen: to Free, the x/y that hold its
-- current place; to a bar or unit frame, a zero offset from that anchor.
function S.CooldownManagerConvertAnchor(slot, anchor)
    local keys = KEYS[slot]
    if not keys or type(anchor) ~= "number" then return nil end
    local values
    if anchor == K.ANCHOR.FREE then
        values = Convert(slot, nil, nil, true) or {}
    else
        values = { [keys.x] = 0, [keys.y] = 0 }
    end
    values[keys.anchor] = anchor
    if slot == "ess" then RideAnchor(values, anchor) end
    return values
end
function S.CooldownManagerMovable(slot) return C.Layout.Movable(slot) end

------------------------------------------------------------------ Edit Mode movers
local movers = {}
local function Control(id, key)
    local rule = S.catalog[ID].rules[key]
    return { id = id, label = S.Text(rule.label), kind = "number", min = rule.min, max = rule.max,
        step = rule.step or 1, get = function() return S.Config(ID)[key] end,
        set = function(value) return S.Set(ID, key, value) end }
end
local ICON_CONTROLS, BAR_CONTROLS = { "size", "height", "spacing", "perRow" }, { "barWidth", "barHeight" }
-- A direct drag of either member of the Essential/Utility pair leaves
-- the other at its screen position. An attached child absorbs its parent's
-- movement into its own offset, so the attachment remains usable. Selected
-- together both shall move: the attached child then rides on its parent.
local PAIRED = { ess = "uti", uti = "ess" }
local function PairAxis(key, childKey, value, saved)
    local rules = S.catalog[ID].rules
    local rule, childRule = rules[key], rules[childKey]
    local start, childStart = saved[key], saved[childKey]
    local lower = max(rule.min, start + childStart - childRule.max)
    local upper = min(rule.max, start + childStart - childRule.min)
    local position = max(lower, min(upper, Clamp(key, value)))
    local snap = C.Layout.Snap
    local delta = snap(position) - snap(start)
    return position, delta == 0 and childStart or Clamp(childKey, snap(childStart) - delta)
end

local function MovePair(slot, child, x, y, request)
    local view = C.views[child]
    local layout = C.Layout
    if not (S.editMode and view and view.on and C.plans[child] and C.bars[child]) then return nil end
    local parent = layout.Parent(child)
    while parent and parent ~= slot do parent = layout.Parent(parent) end
    if not parent or not layout.Movable(child) or S.MoversGrouped(ID, slot, child) then return nil end
    local keys, childKeys = KEYS[slot], KEYS[child]
    local childX, childY
    x, childX = PairAxis(keys.x, childKeys.x, x, request.state.values)
    y, childY = PairAxis(keys.y, childKeys.y, y, request.state.values)
    if request.phase == "commit" then
        return S.CommitEditPosition(ID, { [keys.x] = x, [keys.y] = y, [childKeys.x] = childX, [childKeys.y] = childY })
    end
    return layout.DragPlace(slot, x, y) and layout.DragPlace(child, childX, childY)
end

local function Mover(i, timer)
    local def = SLOTS[i]
    local slot, keys = def.key, KEYS[def.key]
    local list = timer and BAR_CONTROLS or ICON_CONTROLS
    local controls, history = {}, {}
    for j = 1, #list do
        local key = keys[list[j]]
        if key then
            controls[#controls + 1] = Control(list[j], key)
            history[#history + 1] = key
        end
    end
    local child = PAIRED[slot]
    if child then
        local childKeys = KEYS[child]
        history[#history + 1], history[#history + 2] = childKeys.x, childKeys.y
    end
    return { timer = timer, label = def.title, order = 700 + i, xKey = keys.x, yKey = keys.y, extraControls = controls, historyKeys = history,
        openSettings = function() return NS.Menu.OpenCooldownBar(slot) end,
        move = child and function(x, y, request) return MovePair(slot, child, x, y, request) end or nil,
        anchorTarget = true,
        getFrame = function()
            local bar = C.bars[slot]
            return bar and bar.frame
        end,
        point = function()
            local view = C.views[slot]
            return view and C.Layout.Point(view) or "TOP"
        end,
        place = function(x, y) return C.Layout.DragPlace(slot, x, y) end,
        placeDefault = NS.CDM.PlaceDefault,
        isEnabled = function()
            local view = C.views[slot]
            return M.active == true and view ~= nil and view.on == true and C.plans[slot] ~= nil and C.Layout.Movable(slot)
        end }
end
local function AssistMover()
    return { label = "Assisted combat icon", order = 730, xKey = "assistIconX", yKey = "assistIconY",
        point = function() return "CENTER" end, getFrame = C.Effects.RecommendationFrame,
        place = function(x, y) return C.Effects.RecommendationPlace(x, y) end,
        isEnabled = function() return M.active == true and C.state.assistIcon == true end,
        historyKeys = { "assistIconSize" }, extraControls = { Control("size", "assistIconSize") } }
end
-- The controller asks after every Enable and Refresh; specs are built once.
local function TimerMover(i)
    local slot = SLOTS[i].key
    local view = C.views[slot]
    local config = S.Config(ID)
    local kind = view and view.kind or SLOTS[i].kind or config[KEYS[slot].kind]
    return kind == KIND.AURA_BAR or kind == KIND.COOLDOWN
        and (view and view.cooldownDuration or not view and config[KEYS[slot].cooldownDuration]) == true
end
function M:RegisterMovers()
    local changed = false
    for i = 1, #SLOTS do
        if movers[i] and movers[i].timer ~= TimerMover(i) then changed = true end
    end
    if changed then
        S.UnregisterEditElements(ID)
        wipe(movers)
    end
    for i = 1, #SLOTS do
        movers[i] = movers[i] or Mover(i, TimerMover(i))
        S.RegisterOwnedMover(ID, SLOTS[i].key, movers[i])
    end
    movers.assist = movers.assist or AssistMover()
    S.RegisterOwnedMover(ID, "assistIcon", movers.assist)
    if C.MultiDot.enabled or M.config and M.config.multiDotEnabled then
        movers.multiDot = movers.multiDot or { label = "Multi-DoT", order = 732, xKey = "multiDotX", yKey = "multiDotY",
            point = function() return "CENTER" end, getFrame = C.MultiDotDisplay.Frame, place = C.MultiDotDisplay.Place,
            isEnabled = function() return S.CooldownManagerMultiDotReady() end,
            historyKeys = { "multiDotSize" }, extraControls = { Control("size", "multiDotSize") } }
        S.RegisterOwnedMover(ID, "multiDot", movers.multiDot)
    end
    if C.state.hasPulse then
        movers.pulse = movers.pulse or { label = "Ready pulse", order = 731, xKey = "pulseX", yKey = "pulseY",
            point = function() return "CENTER" end, getFrame = C.Pulse.EditFrame, place = C.Pulse.Place,
            isEnabled = function() return M.active == true and C.state.hasPulse == true end,
            historyKeys = { "pulseSize" }, extraControls = { Control("size", "pulseSize") } }
        S.RegisterOwnedMover(ID, "readyPulse", movers.pulse)
    end
end

------------------------------------------------------------------ MSUF
-- MSUF resolves its "anchor to cooldown bars" targets through this.
NS.CooldownManager = {
    GetAnchorFrame = function(viewerName) return C.Native.AnchorFrame(viewerName) end,
}
