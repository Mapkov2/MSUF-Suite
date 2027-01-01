local root = assert(arg[1], "repository root required")
local h = dofile(root .. "/tools/tests/suite_buff_reminders_contract.lua")
local m, P = h.module, h.namespace
local class, known, combat = "PRIEST", {}, false
local focus, pet = {}, { family = 15 }
local restricted, secret, reads = false, { secret = true }, 0
P.NS.IsCombatLocked = function() return combat end
P.NS.InCombat = P.NS.IsCombatLocked
P.NS.Client.isForever = true
UnitClass = function() return class, class end
UnitExists = function(unit) return unit == "player" or unit == "focus" and focus.exists == true or unit == "pet" and pet.exists == true end
UnitIsDeadOrGhost = function(unit) return unit == "focus" and focus.dead == true or unit == "pet" and pet.dead == true end
UnitIsVisible = function() return true end
UnitIsConnected = function() return focus.connected ~= false end
UnitCanAssist = function(_, unit) return unit == "focus" and focus.friendly end
UnitCreatureFamily = function(unit) assert(unit == "pet"); return "Demon", pet.family end
C_Secrets.ShouldAurasBeSecret = function() return restricted end
C_SpellBook.IsSpellKnown = function(id) return known[id] == true end
C_UnitAuras.GetUnitAuraBySpellID = function(unit, id)
    reads = reads + 1
    if unit == "focus" and id == 6346 then return focus.aura end
    if unit == "pet" and id == 25228 then return pet.aura end
    error("unrelated UnitAura query: " .. unit .. "/" .. id)
end
SecureActionButton_ShouldUseOnKeyDown = function() return false end
local function Start(fearWard, soulLink)
    m.config = { classFearWard = fearWard, classSoulLink = soulLink, size = 38,
        spellIDs = "", items = "", mainHandItem = "", offHandItem = "",
        spacing = 5, columns = 6, borderColor = "e8b855", point = 1, x = 0, y = 0 }
    m.active = true
    m:Enable()
end
local function Entry(id)
    for i, entry in ipairs(m.list.entries) do
        if entry.id == id then return entry, m.view.buttons[i] end
    end
end
local function Change(event, unit, info)
    local f = m.targeting.frame
    assert(f and f.events[event] and (f.events[event] == true or f.events[event] == unit), "unexpected watched event")
    f:OnEvent(event, unit, info)
end
local function Click(button, expectedType, expectedUnit, expectedSpell)
    button:PreClick("LeftButton", false)
    local attrs = button.attributes
    assert(attrs["*type1"] == expectedType, "unexpected secure action arm")
    if expectedType then
        assert(attrs.unit == expectedUnit and (attrs["*spell1"] == expectedSpell
            or attrs["*spell1"] == C_Spell.GetSpellName(expectedSpell)), "wrong secure spell or unit")
    end
    button:PostClick("LeftButton")
    assert(attrs["*type1"] == nil, "secure action stayed armed")
end

known[6346] = true
Start(false, false)
assert(not Entry(6346) and not m.targeting.frame and reads == 0, "opt-out did work")
m:Disable()
known[6346] = false
Start(true, false)
assert(not Entry(6346) and not m.targeting.frame and reads == 0, "unlearned Fear Ward did work")
known[6346] = true
h.fire("SPELLS_CHANGED")
h.runSpellTick()
local ward, wardButton = Entry(6346)
local frame = assert(m.targeting.frame, "known enabled Ward did not start watching")
assert(ward and ward.present == nil and not wardButton.shown, "absent focus reported missing")
assert(frame.events.UNIT_AURA == "focus" and frame.events.PLAYER_FOCUS_CHANGED
    and not frame.events.GROUP_ROSTER_UPDATE and not h.events.UNIT_AURA, "Ward is not focus-only")
focus.exists, focus.friendly = true, true
Change("PLAYER_FOCUS_CHANGED")
assert(ward.present == false and wardButton.shown, "living friendly focus missing Ward remained hidden")
Click(wardButton, "spell", "focus", 6346)
focus.friendly = false
Click(wardButton, nil)
Change("UNIT_FLAGS", "focus")
assert(not wardButton.shown, "invalid focus retained a clickable reminder")
focus.friendly = secret
Change("PLAYER_FOCUS_CHANGED")
assert(not wardButton.shown, "unreadable focus was treated as friendly")
focus.friendly = true
focus.aura = { spellId = 6346, auraInstanceID = 45, sourceUnit = "party1" }
Change("PLAYER_FOCUS_CHANGED")
assert(ward.present and not wardButton.shown, "another priest's Ward was not counted")
local before = reads
Change("UNIT_AURA", "focus", { addedAuras = { { spellId = 77, name = "Unrelated" } } })
assert(reads == before, "unrelated focus aura triggered a fresh lookup")
focus.aura = nil
Change("UNIT_AURA", "focus", { removedAuraInstanceIDs = { 45 } })
assert(wardButton.shown, "exact aura instance removal was ignored")
restricted = true
Change("UNIT_AURA", "focus", { isFullUpdate = true })
assert(ward.present == nil and not wardButton.shown, "restricted focus aura was treated as missing")
restricted = false
focus.dead = true
Change("UNIT_FLAGS", "focus")
assert(not wardButton.shown, "dead focus was eligible")
focus.dead = false
Change("UNIT_FLAGS", "focus")
assert(wardButton.shown, "resurrected focus was not refreshed")
h.fire("PLAYER_REGEN_DISABLED")
assert(next(frame.events) == nil, "target unit events survived suspension")
combat, focus.aura = true, { auraInstanceID = 46 }
Click(wardButton, nil)
combat = false
h.fire("PLAYER_REGEN_ENABLED")
assert(frame.events.UNIT_AURA == "focus" and not wardButton.shown, "resume did not read newly buffed focus")
m.config.classFearWard = false
m:Refresh()
assert(not Entry(6346) and next(frame.events) == nil, "opt-out did not release watcher")
m:Disable()

class, known = "WARLOCK", { [19028] = true }
Start(false, true)
local link, linkButton = Entry(19028)
assert(link and not linkButton.shown and frame.events.UNIT_AURA == "pet"
    and frame.events.UNIT_PET == "player" and not frame.events.PLAYER_FOCUS_CHANGED, "Soul Link watcher used the wrong unit")
pet.exists, pet.family = true, 29
Change("UNIT_PET", "player")
assert(not linkButton.shown, "unsupported demon made Soul Link actionable")
pet.family = 15
Change("UNIT_PET", "player")
assert(linkButton.shown, "summoned Imp without Soul Link was not detected")
Click(linkButton, "spell", "player", 19028)
pet.aura = { spellId = 25228, auraInstanceID = 50 }
Change("UNIT_AURA", "pet", { addedAuras = { pet.aura } })
assert(link.present and not linkButton.shown, "pet-side Soul Link did not suppress reminder")
pet.dead, pet.aura = true, nil
Change("UNIT_FLAGS", "pet")
assert(not linkButton.shown, "dead pet was eligible")
pet.dead = false
Change("UNIT_PET", "player")
assert(linkButton.shown, "replacement demon was not detected")
m:Disable()
assert(next(frame.events) == nil, "disable retained target listeners")

P.NS.Client.isForever = false
Start(true, true)
assert(not Entry(19028) and next(frame.events) == nil, "Forever Soul Link watcher leaked into Retail")
m:Disable()
print("Suite Buff Reminders: designated friendly focus, supported demon, targeted deltas and guarded manual casts passed")
