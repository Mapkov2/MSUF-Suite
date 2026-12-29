local root = assert(arg[1])
-- "Share this place": buffs that take turns on one place of a buff row. The
-- build (Resolve.Share) keeps the owner and takes the others off the bar's
-- list; the owner's container slot asks Blizzard for all their auras; the
-- others keep their own sounds and their routing.
local W = dofile(root .. "/tools/tests/cdm_data_world.lua")(root)
local C, CDM = W.C, W.NS.CDM
W.NS.Client.isForever = arg[2] == "Forever"
W.Views()
C_Spell.IsSpellHarmful = function(id) return id == 589 end
-- A sound that only the buff's own aura button can hear (Alerts.lua).
C.Alerts = { AuraSensor = function(entry) return entry.ov ~= nil and entry.ov.sound == "kit:1234" end }
C.state.specID = 63
C.lists = CDM.CleanLists({ specs = { [63] = { buf = { "a101", "a102", "a103", "d589", "a104" } } } })
local function Keys(list)
    local keys = {}
    for i = 1, #list do keys[i] = list[i].key end
    return table.concat(keys, " ")
end
local function Build(choices)
    C.spells = CDM.CleanSpells({ e = choices or {} })
    C.sharedPlaces = true
    local _, changed = C.Resolve.Build()
    C.Index.Rebuild()
    return changed, C.plans.buf
end

-- The stored choice: entry keys, at most SHARE_MAX, "" is an explicit nobody.
local valid = CDM.SPELL_FIELDS.share
assert(valid("a102 b77") and valid("") and not valid("a102 nonsense") and not valid(5) and not valid("a1 a2 a3 a4 a5"),
    "the share choice accepts entry keys only")

local _, plan = Build()
assert(Keys(plan.entries) == "a101 a102 a103 d589 a104", "without a choice every buff keeps its place")
local gen = plan.gen
assert(not Build() and plan.gen == gen, "an unchanged build moved the bar")

local style = assert(CDM.SPELL_FIELDS.shareStyle, "shared places need a style source")
assert(style("") and style("a102") and not style("a102 a103") and not style(false))
local master = assert(CDM.SPELL_FIELDS.shareMaster, "a shared place needs an optional master buff")
assert(master("") and master("a101") and not master("a102 a103") and not master(false))
local priority = { a101 = { share = "a102 a103", shareMaster = "a101", shareStyle = "a102" } }
Build(priority)
assert(C.entries.a101.placeMaster == C.entries.a101 and C.entries.a101.placeStyle == C.entries.a102, "style chose the master")
priority.a101.shareMaster = "a103"
assert(Build(priority) and C.entries.a101.placeMaster == C.entries.a103, "changing only priority did not sync the bar")
assert(not Build(priority), "unchanged priority moved the place")
priority.a101.shareMaster = "a104"
assert(Build(priority) and not C.entries.a101.placeMaster, "a buff outside the place took priority")
local styled = { a101 = { share = "a102 a103", shareStyle = "a102", auraGlow = false },
    a102 = { auraGlow = true, glowColor = "ff1100" } }
Build(styled)
assert(C.entries.a101.placeStyle == C.entries.a102 and C.entries.a101.ov.auraGlow == false, "style replaced the owner's choices")
gen = plan.gen
assert(not Build(styled) and plan.gen == gen, "same style moved the bar")
styled.a101.shareStyle = "a104"
Build(styled)
assert(not C.entries.a101.placeStyle, "an unrelated buff supplied a style")
styled.a101.shareStyle, styled.a101.share = "a102", "a103"
Build(styled)
assert(not C.entries.a101.placeStyle, "a removed buff still supplied a style")
Build()
assert(not C.entries.a101.placeStyle)

-- a102 is still named after it left the list; a debuff cannot take a buff's place.
Build({ a101 = { share = "a103 d589" } })
assert(Keys(plan.entries) == "a101 a102 d589 a104" and Keys(plan.guests) == "a103", "the follower did not leave its place")
assert(Keys(C.entries.a101.mates) == "a103" and plan.gen > gen, "the owner does not know its follower")
assert(C.entries.a103 and C.entries.a103.slot == "buf", "the follower lost its entry")
local routed = false
for _, entry in ipairs(C.Index.aura) do routed = routed or entry == C.entries.a103 end
assert(routed, "the follower lost its event routing")

-- Same visible list, another grouping: the containers must sync again.
gen = plan.gen
assert(Build({ a102 = { share = "a103" } }), "a regrouped bar must report a change")
assert(Keys(plan.entries) == "a101 a102 d589 a104" and plan.gen > gen, "a regrouped bar kept its generation")
assert(not C.entries.a101.mates and Keys(C.entries.a102.mates) == "a103", "the old owner kept its follower")
gen = plan.gen
assert(not Build({ a102 = { share = "a103" } }) and plan.gen == gen, "an unchanged grouping moved the bar")

-- The first owner of the bar wins and its followers lead nobody.
Build({ a101 = { share = "a102" }, a102 = { share = "a103" }, a104 = { share = "a102" } })
assert(Keys(plan.entries) == "a101 a103 d589 a104" and Keys(C.entries.a101.mates) == "a102", "a buff sits on two places")
-- An owner that is not on the bar gives everyone their own place.
Build({ a999 = { share = "a101 a102" } })
assert(Keys(plan.entries) == "a101 a102 a103 d589 a104", "an absent owner took places")

-- The options read the same rule.
local choices = { a101 = { share = "a103 d589" } }
Build(choices)
local keys = C.Resolve.Keys("buf")
local hosts, kinds, refused, away = C.Resolve.Places(keys, C.views.buf, choices)
assert(not next(refused) and not next(away), "a buff that can share has a reason against it")
-- An owner its talent conditions keep off the bar is away: the build and the menu agree.
local allow = C.Resolve.ConditionsAllow
C.Resolve.ConditionsAllow = function(ov) return not (ov and ov.requireSpell1) end
choices = { a101 = { share = "a103", requireSpell1 = 77 } }
Build(choices)
assert(Keys(plan.entries) == "a102 a103 d589 a104" and #plan.guests == 0, "an owner that is off kept its follower")
hosts, kinds, refused, away = C.Resolve.Places(keys, C.views.buf, choices)
assert(hosts.a103 == "a101" and away.a101 and not away.a103, "the menu does not know that the owner is off")
choices = { a101 = { share = "a102 a103", shareStyle = "a103", shareMaster = "a103" }, a103 = { requireSpell1 = 77 } }
Build(choices)
local _, _, sources = C.Resolve.PlaceKeys("buf")
assert(not C.entries.a101.placeStyle and not sources and Keys(plan.guests) == "a102", "an unavailable talent still supplies the style")
C.state.preview = true
Build(choices)
assert(not C.entries.a101.placeMaster, "an unavailable master took priority in Edit Mode")
assert(C.entries.a103 and not C.entries.a101.placeStyle, "Edit Mode borrowed the style of a talent that is off")
C.state.preview = false
C.Resolve.ConditionsAllow = allow
Build(choices)
assert(C.entries.a101.placeMaster == C.entries.a103, "the returning master lost priority")
assert(C.entries.a101.placeStyle == C.entries.a103, "a returning talent lost its selected style")
choices = { a101 = { share = "a103 d589" } }
Build(choices)
hosts, kinds, refused, away = C.Resolve.Places(keys, C.views.buf, choices)
assert(hosts.a103 == "a101" and hosts.a101 == "a101" and not hosts.d589 and not hosts.a102, "options and build disagree")
assert(kinds.a101 == kinds.a102 and kinds.d589 and kinds.d589 ~= kinds.a101, "buffs and debuffs look alike to the menu")
assert(table.concat(C.Resolve.PlaceKeys("buf"), " ") == "a101 a102 d589 a104", "the preview draws the follower twice")
-- One container has to pick: no buff on two units, no sound of its own button. The menu gets the reason.
choices = { a101 = { auraUnit = 4 }, a102 = { auraUnit = 5 }, a103 = { sound = "kit:1234" } }
hosts, kinds, refused = C.Resolve.Places(keys, C.views.buf, choices)
assert(refused.a101 == "both" and refused.a102 == "group" and refused.a103 == "sound" and not refused.a104 and kinds.a104
    and not (kinds.a101 or kinds.a102 or kinds.a103), "the menu cannot say why a buff does not fit")
Build({ a101 = { share = "a102 a103" }, a102 = { auraUnit = 4 } })
assert(C.entries.a102.unit == "both" and Keys(plan.guests) == "a103", "a buff on player and target took one place of both")
Build({ a101 = { share = "a102 a103" }, a103 = { sound = "kit:1234" } })
assert(Keys(plan.guests) == "a102", "a buff lost the button its sound listens to")

-- An override turns a tracked buff into a debuff: the next build gives it a place of its own.
W.sets[2], W.infos[11] = { 11 }, { cooldownID = 11, spellID = 111, linkedSpellIDs = {}, selfAura = true, hasAura = true, isKnown = true }
C.Catalog.Rebuild()
local dirty = { resolve = false }
C.Flush = { dirty = dirty }
local shared = { a101 = { share = "b11" } }
Build(shared)
assert(Keys(plan.guests) == "b11", "a tracked buff cannot share a place")
C.Catalog.OnOverride(111, 777)
assert(not dirty.resolve and C.entries.b11.override == 777, "an override that stays a buff asked for a build")
C.Catalog.OnOverride(111, 589)
assert(C.entries.b11.auraHelpful == false and dirty.resolve == true, "a follower that became a debuff kept the buff's place")
Build(shared)
assert(#plan.guests == 0 and not C.entries.a101.mates, "a debuff shares a buff's place")
C.Catalog.OnOverride(111, nil)
W.sets[2], W.infos[11] = nil, nil
C.Catalog.Rebuild()

-- The last choice gone: the places come back, and later builds skip the work.
Build({ a101 = { share = "a102 a103", shareStyle = "a102" } })
C.spells = CDM.CleanSpells({ e = {} })
C.sharedPlaces = "last"
local _, changed = C.Resolve.Build()
assert(changed and Keys(plan.entries) == "a101 a102 a103 d589 a104" and not plan.guests and not C.entries.a101.mates,
    "a cleared choice kept the shared place")
assert(C.sharedPlaces == nil and not C.entries.a101.placeStyle, "builds without a choice still group or style places")
gen = plan.gen
C.Resolve.Build()
assert(plan.gen == gen, "the bar kept moving after the last choice")
-- A bar that was off meanwhile forgets its shared place too.
Build({ a101 = { share = "a102 a103", shareStyle = "a102" } })
C.views.buf.on = false
C.sharedPlaces, C.spells = "last", CDM.CleanSpells({ e = {} })
C.Resolve.Build()
C.views.buf.on = true
C.Resolve.Build()
C.Index.Rebuild()
local count = 0
for _, entry in ipairs(C.Index.aura) do if entry.key == "a102" then count = count + 1 end end
assert(count == 1 and not C.plans.buf.guests and not C.entries.a101.placeStyle, "a bar that was off kept its old followers")

-- The native side, on the aura contract's sealed-container fakes. It reads the client from the environment.
if arg[2] == "Forever" then
    local getenv = os.getenv
    os.getenv = function(name) return name == "MSUF_TEST_FOREVER" and "1" or getenv(name) end
end
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_auras_contract.lua", [=[
do (function()
    C.views.c6 = View("c6", 2)
    local first = Aura("c6", "b201", "b", "player", Set(201, 202))
    local second = Aura("c6", "b301", "b", "player", Set(301))
    local other = Aura("c6", "b401", "b", "player", Set(401))
    first.mates = { second }
    local plan = Plan("c6", 2, { first, other })
    plan.guests = { second }
    A.Sync("c6")
    local state = R[Live("c6", "player")]
    local place = (state.groups and state.groups.g1) or state.slots.s1
    local ids = place.cand.includeSpellIDs
    assert(ids[201] and ids[202] and ids[301] and not ids[401], "one place must ask for every buff on it")
    assert(place.max == nil or place.max == 1, "a shared place shows one buff at a time")
    assert(not first.auraIDs[301], "the owner's own aura list was changed")
    assert(place.filter == "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", "own buffs stay own buffs")
    local writes = tally.writes
    A.Sync("c6")
    assert(tally.writes == writes, "an unchanged shared place writes nothing")
    -- A custom buff from any caster opens the filter; Lifebloom never does.
    second.src = "a"
    A.Sync("c6")
    assert(place.filter == "HELPFUL|INCLUDE_NAME_PLATE_ONLY", "a buff from any caster cannot show on the shared place")
    first.auraIDs[33763] = true
    A.Sync("c6")
    assert(place.filter == "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", "Lifebloom took other players' buffs")
    first.auraIDs[33763], second.src = nil, "b"
    first.mates, plan.guests = nil, {}
    A.Sync("c6")
    assert(place.cand.includeSpellIDs[201] and not place.cand.includeSpellIDs[301], "the place kept a buff that left it")

    -- The display uses the normal native button. Feed the master sensor the
    -- show/hide edges from its independent native slot, including in combat.
    local function Handoff(fixed, unit)
        local view = View("c6", fixed and 2 or 3)
        view.keepSlots, view.centerFirst, view.showMissing = fixed, false, false
        C.views.c6 = view
        first.unit, second.unit = unit, unit
        first.auraHelpful, second.auraHelpful = true, true
        first.mates, first.placeMaster = { second }, first
        Plan("c6", view.kind, { first }).guests = { second }
        A.Sync("c6")
        local rec = C.AuraContainers.live.c6.aura[unit]
        local frame, watch = rec.frame, assert(rec.masterFrame, "missing native master slot")
        local k = rec.keys[1]
        local display = (fixed and R[frame].slots or R[frame].groups)[k]
        local slot = R[watch].slots[k]
        local ids = slot.cand.includeSpellIDs
        assert(rec.fixed == fixed and R[watch].enabled and R[watch].unit == unit and slot.filter == display.filter)
        assert(ids[201] and ids[202] and not ids[301] and display.cand.includeSpellIDs[301], "wrong master identity or fallback")
        local sensor = R[slot.buttons[1]].kids[1]
        local scripts = R[sensor].scripts
        local calls = fixed and "SlotCandidates" or "GroupCandidates"
        local before, made = LogCount(frame, calls, k), tally.made
        local function Edge(event) scripts[event](sensor) end
        local function Visible(now, aEnd, bEnd)
            local allowed = display.cand.includeSpellIDs
            local a = allowed[201] and aEnd > now
            local b = allowed[301] and bEnd > now
            if a and (not b or aEnd < bEnd) then return 201, aEnd - now end
            if b then return 301, bEnd - now end
        end
        COMBAT, ACCESS = true, false
        Edge("OnShow")
        local selected = display.cand.includeSpellIDs
        assert(selected[201] and selected[202] and not selected[301], "shorter B displaced active A")
        assert(Visible(4, 10, 7) == 201, "the buff ending at 7 displaced the 10-second master")
        Edge("OnShow")
        assert(LogCount(frame, calls, k) == before + 1, "an unchanged master rebuilt the place")
        Edge("OnHide")
        assert(display.cand.includeSpellIDs[301] and display.cand.includeSpellIDs[201], "B cannot take over when A expires")
        local active, remaining = Visible(10, 10, 14)
        assert(active == 301 and remaining == 4 and not Visible(14, 10, 14), "B restarted or outlived its native duration")
        Edge("OnShow")
        assert(not display.cand.includeSpellIDs[301] and tally.made == made, "A did not take back its place without new frames")
        assert(Visible(11, 21, 14) == 201, "a refreshed master did not regain priority")
        COMBAT, ACCESS = false, true
        A.Sync("c6")
        assert(LogCount(frame, calls, k) == before + 3 and not display.cand.includeSpellIDs[301], "sync dropped master priority")
        if unit == "target" then
            local prior = R[watch].updates
            A.TargetChanged()
            assert(R[watch].updates == prior + 1, "the master still watches the old target")
        end
        first.placeMaster = second
        A.Sync("c6")
        assert(slot.cand.includeSpellIDs[301] and not slot.cand.includeSpellIDs[201], "a new master kept the old IDs")
        Edge("OnHide")
        Edge("OnShow")
        assert(display.cand.includeSpellIDs[301] and not display.cand.includeSpellIDs[201], "a guest cannot be master")
        first.placeMaster = nil
        A.Sync("c6")
        assert(not R[watch].enabled and display.cand.includeSpellIDs[201] and display.cand.includeSpellIDs[301], "reset lost legacy sharing")
        Edge("OnHide")
        Edge("OnShow")
        assert(display.cand.includeSpellIDs[201], "stale sensor changed an ordinary place")
        first.placeMaster = first
        A.Sync("c6")
        assert(display.cand.includeSpellIDs[301], "a stale show left the inactive master pinned")
        A.SetBarMouse("c6", false)
        assert(not R[watch].shown, "a hidden bar kept tracking priority")
        A.SetBarMouse("c6", true)
        assert(R[watch].shown, "a visible bar lost priority")
        assert(rec.masterFrame == watch and R[watch].enabled and R[watch].adds == 1, "master slot not reused")
        A.Release("c6")
        assert(not R[watch].enabled, "a retired bar still tracks the master")
    end
    assert(not C.AuraContainers.live.c6.aura.player.masterFrame, "unconfigured places paid for master sensors")
    A.Release("c6")
    Handoff(true, "player")
    Handoff(false, "target")
    -- A lasts ten seconds. B is already up and has four seconds left when A
    -- ends. Inspect the active native binding and the glow on that same button.
    local function GlowHandoff(fixed, borrow, reverse)
        local view = View("c6", fixed and 2 or 3)
        view.keepSlots, view.centerFirst, view.showMissing, view.auraGlow = fixed, false, false, reverse
        C.views.c6 = view
        first.unit, second.unit = "player", "player"
        local master, backup = reverse and second or first, reverse and first or second
        first.mates, first.placeMaster, first.placeStyle = { second }, master, borrow and second or nil
        master.ov, backup.ov = { auraGlow = false }, { auraGlow = true }
        if reverse then backup.ov.auraGlow = nil end -- inherits the bar's glow
        Plan("c6", view.kind, { first }).guests = { second }
        A.Sync("c6")
        local rec = C.AuraContainers.live.c6.aura.player
        local native = R[rec.frame]
        local slot = R[rec.masterFrame].slots[rec.keys[1]]
        local sensor = R[slot.buttons[1]].kids[1]
        local function Check(now, aEnd, expected, lit)
            local found
            for _, part in ipairs(rec.parts) do
                local key = rec.keys[part.pos]
                local group = (fixed and native.slots or native.groups)[key]
                local ids = group.cand.includeSpellIDs
                if group.enabled and group.max ~= 0 and ids then
                    local current = aEnd > now and ids[master.id] and master or now < 14 and ids[backup.id] and backup
                    if current then
                        local bind = R[part.button].bind
                        assert(not found and current == expected and bind.icon == part.icon, "wrong or duplicate buff at " .. now)
                        assert(fixed and bind.cooldown or not fixed and bind.bar, "the native timer was lost")
                        found = part
                    end
                end
            end
            assert((found ~= nil) == (expected ~= nil), "missing or stale buff at " .. now)
            if found then
                assert((found.gOn == true) == lit, "active glow belongs to the wrong buff at " .. now)
                assert(not found.glow or R[found.glow.frame].shown == lit, "glow frame and switch disagree")
            end
        end
        local made = tally.made
        COMBAT, ACCESS, AURAS_SECRET = true, false, true
        R[sensor].scripts.OnShow(sensor)
        Check(9, 10, master, false)
        R[sensor].scripts.OnHide(sensor)
        Check(10, 10, backup, true)
        R[sensor].scripts.OnShow(sensor)
        Check(11, 21, master, false)
        R[sensor].scripts.OnHide(sensor)
        Check(12, 10, backup, true)
        Check(14, 10, nil)
        R[sensor].scripts.OnShow(sensor)
        Check(15, 25, master, false)
        COMBAT, ACCESS, AURAS_SECRET = false, true, false
        assert(made == tally.made, "a handoff built new frames")
        A.Sync("c6")
        Check(15, 25, master, false)
        master.ov.auraGlow = true
        A.Sync("c6")
        Check(15, 25, master, true)
        backup.ov.auraGlow = false
        A.Sync("c6")
        Check(9, 10, master, true)
        R[sensor].scripts.OnHide(sensor)
        Check(10, 10, backup, false)
        master.ov.auraGlow, backup.ov.auraGlow = false, true
        A.Sync("c6")
        Check(10, 10, backup, true)
        R[sensor].scripts.OnShow(sensor)
        Check(15, 25, master, false)
        assert(made == tally.made, "toggling the glow leaked a second pair")
        first.placeMaster = nil
        A.Sync("c6")
        rec = C.AuraContainers.live.c6.aura.player
        native = R[rec.frame]
        local shared = (first.placeStyle or first) == backup
        Check(15, 25, master, shared)
        R[sensor].scripts.OnHide(sensor)
        Check(10, 10, backup, shared)
        A.Release("c6")
        first.ov, second.ov, first.placeStyle = C.EMPTY, C.EMPTY, nil
    end
    GlowHandoff(true, true, false)
    GlowHandoff(false, false, false)
    GlowHandoff(true, false, true)
    GlowHandoff(false, true, true)
    -- Stack thresholds live on sealed children. Their separate native slots
    -- must follow the displayed buff, even when the other one has more stacks.
    local function StackHandoff(fixed)
        local view = View("c6", 3)
        view.keepSlots, view.centerFirst, view.showMissing = fixed, false, false
        view.barStacks, view.barStackColorAt, view.barStackMax = true, 3, 8
        C.views.c6 = view
        first.unit, second.unit = "player", "player"
        first.ov, first.placeMaster = { stackGlow = 2 }, first
        Plan("c6", 3, { first }).guests = { second }
        A.Sync("c6")
        local rec = C.AuraContainers.live.c6.aura.player
        local monitor = R[rec.masterFrame].slots[rec.keys[1]]
        local sensor = R[monitor.buttons[1]].kids[1]
        local function Check(isMaster)
            local seen = 0
            for _, part in ipairs(rec.parts) do
                if rec.act[part.pos] and part.color then
                    seen = seen + 1
                    local color = R[part.color.frame].slots.color.cand.includeSpellIDs
                    local glow = R[part.stackSensor.frame].slots.stack.cand.includeSpellIDs
                    assert(color[201] and glow[201] and not color[301] == isMaster and not glow[301] == isMaster,
                        "stack color or glow is bound to the wrong shared buff")
                end
            end
            assert(seen == 1, "a stack bar must show a single shared place")
        end
        COMBAT, ACCESS, AURAS_SECRET = true, false, true
        Check(false)
        R[sensor].scripts.OnShow(sensor)
        Check(true)
        R[sensor].scripts.OnHide(sensor)
        Check(false)
        COMBAT, ACCESS, AURAS_SECRET = false, true, false
        first.ov, first.placeMaster = C.EMPTY, nil
        A.Sync("c6")
        A.Release("c6")
    end
    StackHandoff(false)
    StackHandoff(true)
    first.unit, second.unit, first.placeMaster = "player", "player", nil
    C.views.c6 = View("c6", 2)
    plan = Plan("c6", 2, { first, other })
    -- The follower's own sound plays for its own auras only.
    first.mates, plan.guests = { second }, { second }
    second.ov = { sound = "file:777" }
    C.state.muteSounds, C.state.soundQuietUntil = false, 0
    C.Alerts.SyncAuraSounds()
    local _, have = C.Alerts.Registrations()
    local spells = {}
    for key in pairs(have) do if key:find("file:777", 1, true) then spells[#spells + 1] = key:match("^player\031(%d+)") end end
    assert(#spells == 1 and spells[1] == "301", "the follower's sound follows the wrong aura: " .. table.concat(spells, ","))
    A.Release("c6")
    -- On a compact buff bar the aura stays the owner's. Only the paint is borrowed.
    local view = View("c6", 3)
    C.views.c6, C.lookChoices = view, true
    view.keepSlots, view.centerFirst, view.barName, view.showMissing = false, false, true, false
    first.ov, second.ov = { share = "b301", shareStyle = "b301", barText = "Owner" }, { barText = "Style", barColor = "11ff55", auraGlow = true }
    first.placeStyle = second
    Plan("c6", 3, { first }).guests = { second }
    A.Sync("c6")
    local rec = C.AuraContainers.live.c6.aura.player
    local part = rec.parts[1]
    assert(rec.entry[part.pos] == first and rec.ids[part.pos][201] and rec.ids[part.pos][301], "a shared bar changed tracking")
    assert(part.labelText == "Style" and part.fillHex == "11ff55" and part.gOn, "a shared bar kept the owner's style")
    local changes, made = tally.writes, tally.made
    A.Sync("c6")
    assert(tally.writes == changes and tally.made == made, "an unchanged styled bar allocates widgets or repaints")
    A.Release("c6")
end)()
end
]=])
-- The whole module: a stored choice reaches the bar, its container and back.
setmetatable(_G, nil) -- the aura fixture guards its own globals
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
Info(33, 303, 2, { selfAura = true, hasAura = true })
Info(34, 304, 2, { selfAura = true, hasAura = true })
sets[2] = { 31, 33, 34 }
local CDM, config = Suite.CDM, S.Config(ID)
module.config, module.context, module.active = config, S.NewContext(ID), true
module:Enable()
Run()
local function Choose(choices)
    config.spellsData = CDM.Codec.EncodeSpells({ e = choices })
    module:Refresh()
    Run()
    local keys = {}
    for i, entry in ipairs(C.plans.buf.entries) do keys[i] = entry.key end
    return table.concat(keys, " ")
end
assert(Choose({}) == "b31 b33 b34" and not C.sharedPlaces, "nobody shares a place by default")
assert(Choose({ b31 = { share = "b33" } }) == "b31 b34" and C.sharedPlaces == true, "the stored choice did not reach the bar")
local rec = C.AuraContainers.live.buf.aura.player
local places = 0
for k in ipairs(rec.keys) do
    if rec.on[k] then
        places = places + 1
        if rec.ids[k][C.entries.b31.spell] then assert(rec.ids[k][C.entries.b33.spell], "the place asks for one buff only") end
    end
end
assert(places == 2, "the bar draws " .. places .. " places for three buffs, two of them on one")
Widget.InitSlots(true)
config.buf_keepSlots, config.buf_showIconBorder = true, true
local function SharedButton()
    local record = C.AuraContainers.live.buf.aura.player
    for _, part in ipairs(record.parts) do
        if record.entry[part.pos] == C.entries.b31 and record.on[part.pos] then
            assert(record.ids[part.pos][C.entries.b33.spell], "style changed the tracking IDs")
            return part, record
        end
    end
    error("missing shared button")
end
local options = { b31 = { share = "b33", auraGlow = false, timeText = 3, stackText = 3, missingGlow = true },
    b33 = { auraGlow = true, glowStyle = 3, glowColor = "ff1100", timeText = 2, stackText = 2, activeBorder = "1144ee", stackGlow = 4 } }
assert(Choose(options) == "b31 b34" and not SharedButton().gOn, "default appearance changed")
options.b31.shareStyle = "b33"
assert(Choose(options) == "b31 b34")
local button, record = SharedButton()
assert(button.gOn and button.durOn and button.countOn and button.stack and button.borderHex == "1144ee", "the chosen style did not reach the shared button")
options.b31.shareMaster = "b31"
assert(Choose(options) == "b31 b34" and C.entries.b31.placeMaster == C.entries.b31 and record.masterFrame, "stored master lost")
assert(SharedButton() == button and button.gOn, "priority changed the style or replaced the button")
local sample = CreateFrame("Frame", nil, UIParent)
local pair = C.Preview.Render(sample, "buf", 400, 200)
assert(not pair.fakes[1].ov.auraGlow and pair.fakes[1].ov.glowColor == "ff1100", "the preview lit A with B's switch")
C.Preview.Release(sample)
options.b31.shareMaster = nil
Choose(options)
assert(not C.entries.b31.placeMaster and not record.masterEnabled, "priority survived clearing the setting")
local missing = assert(C.Diagnostics.MissingGlow(C.Layout.Cell("buf", C.entries.b31.index)), "the owner's missing glow was turned off")
assert(missing.st == 3 and missing.r == 1 and missing.b == 0, "the missing glow did not use the chosen style")
local preview = CreateFrame("Frame", nil, UIParent)
local drawn = C.Preview.Render(preview, "buf", 400, 200)
assert(drawn.keys[1] == "b31" and drawn.fakes[1].ov.auraGlow and drawn.fakes[1].ov.glowColor == "ff1100", "the sample lost the place or its style")
local fields = drawn.fakes[1].ov
assert(fields.missingGlow and C.Preview.Render(preview, "buf", 400, 200).fakes[1].ov == fields, "an unchanged preview rebuilt the choices or lost the owner's settings")
local trial = { slot = "buf", key = "b33", fields = { glowStyle = 4, missingGlow = false } }
C.Preview.Render(preview, "buf", 400, 200, nil, "spellPreview", trial)
assert(drawn.fakes[1].ov.glowStyle == 4 and drawn.fakes[1].ov.missingGlow, "hovering the style source changed the wrong settings")
assert(C.Preview.Render(preview, "buf", 400, 200).fakes[1].ov.glowStyle == 3, "the trial style stuck")
C.Preview.Release(preview)
C.Auras.Sync("buf")
local same, after = SharedButton()
assert(after == record and same == button, "same style rebuilt the place")
options.b33.auraGlow, options.b31.auraGlow = false, true
Choose(options)
assert(not SharedButton().gOn, "an explicit off did not override the owner")
options.b33 = nil
Choose(options)
assert(not SharedButton().gOn, "an unconfigured style source inherited the owner's glow")
options.b31.shareStyle = ""
Choose(options)
assert(SharedButton().gOn and not SharedButton().durOn, "owner appearance not restored")
-- The menu's canvas shows a situation of a follower on the place it takes.
assert(Choose({ b33 = { share = "b34" } }) == "b31 b33")
local stage = CreateFrame("Frame", nil, UIParent)
local canvas = C.Preview.Render(stage, "buf", 400, 200)
assert(table.concat(canvas.keys, " ") == "b31 b33", "the canvas draws the follower twice")
C.Preview.Hold(stage, "missing", "b34", 1)
assert(canvas.marks[2] == true and not canvas.marks[1], "a follower's sample marked another buff")
C.Preview.Release(stage)
-- An explicit nobody is no choice: nothing groups for it.
Choose({})
config.spellsData = CDM.Codec.EncodeSpells({ e = {}, s = { [62] = { b31 = { share = "" } } } })
module:Refresh()
Run()
assert(C.sharedPlaces == nil, "an explicit nobody keeps the grouping on")
assert(Choose({ b31 = { share = "b33" } }) == "b31 b34" and C.sharedPlaces == true)
assert(Choose({}) == "b31 b33 b34" and C.sharedPlaces == nil, "the last choice did not give the places back")
assert(C.Diagnostics.SettingWork.barStacks.resolve, "Stacks as fill decides which buffs can share: it needs a build")
module.active = false; module:Disable(); module.context:Release(); Run(5)
end)() end
]=], "------------------------------------------------------------------ enable: capture")
print("suite_cdm_shared_place_contract: ok " .. (arg[2] or "Mainline"))
