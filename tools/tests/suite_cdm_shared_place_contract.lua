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
C.Resolve.ConditionsAllow = allow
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
Build({ a101 = { share = "a102 a103" } })
C.spells = CDM.CleanSpells({ e = {} })
C.sharedPlaces = "last"
local _, changed = C.Resolve.Build()
assert(changed and Keys(plan.entries) == "a101 a102 a103 d589 a104" and not plan.guests and not C.entries.a101.mates,
    "a cleared choice kept the shared place")
assert(C.sharedPlaces == nil, "builds without a choice still group places")
gen = plan.gen
C.Resolve.Build()
assert(plan.gen == gen, "the bar kept moving after the last choice")
-- A bar that was off meanwhile forgets its shared place too.
Build({ a101 = { share = "a102 a103" } })
C.views.buf.on = false
C.sharedPlaces, C.spells = "last", CDM.CleanSpells({ e = {} })
C.Resolve.Build()
C.views.buf.on = true
C.Resolve.Build()
C.Index.Rebuild()
local count = 0
for _, entry in ipairs(C.Index.aura) do if entry.key == "a102" then count = count + 1 end end
assert(count == 1 and not C.plans.buf.guests, "a bar that was off kept its old followers")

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
