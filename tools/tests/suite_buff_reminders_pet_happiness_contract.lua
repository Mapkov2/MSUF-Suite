local root = assert(arg[1], "repository root required")
local secret = {}
local class, exists, dead, hunter, happiness = "HUNTER", true, false, true, 2
local locked, petReads, petBars, moodReads, updates, deathReads = false, 0, 0, 0, 0, 0
function UnitExists(unit) assert(unit == "pet"); petReads = petReads + 1; return exists end
function UnitIsDeadOrGhost(unit) assert(unit == "pet"); deathReads = deathReads + 1; return dead end
function UnitHealth(unit) assert(unit == "pet"); return secret end
function HasPetUI() return true, hunter end
function GetPetActionInfo() petBars = petBars + 1 end
NUM_PET_ACTION_SLOTS = 10
C_PetInfo = { GetPetHappiness = function() moodReads = moodReads + 1; return happiness end }

local events, R = {}, { WantsSacrifice = function() end, WantsForeverTracking = function() end }
function R.PlayerClass() return class end
function R.Listen(_, event, callback, unit) events[event] = { callback, unit } end
local NS = { Client = { isForever = true }, IsCombatLocked = function() return locked end }
function R.PlaceNote() end
function R.StyleNote() end
function R.Default() return 12 end
function R.CanRemindAlly() return false end
local label = { SetText = function(self, text) self.text = text end,
    SetShown = function(self, shown) self.shown = shown end }
local S = { Public = function(value) return value ~= secret end, Text = function(text) return text end,
    CreateFontString = function() return label end }
assert(loadfile(root .. "/MSUF_Suite_BuffReminders/Special.lua"))("BuffReminders", {
    NS = NS, Suite = S, BuffReminders = R,
})
local m = { config = {}, listen = {}, notices = {}, active = true, view = {},
    context = { RemoveEvent = function(_, event) events[event] = nil end },
    Update = function(_, mode) assert(mode == "visual"); updates = updates + 1 end,
}
local function Sync()
    R.SyncSpecialEvents(m, function(module, event, unit)
        assert(event == "UNIT_PET" and unit == "player")
        R.PetChanged(module)
    end)
end
local function Event(event, unit)
    if events[event] then events[event][1](m, event, unit) end
end

Sync()
R.ReadPet(m)
assert(not events.UNIT_HAPPINESS and not events.UNIT_PET and petReads == 0 and moodReads == 0,
    "disabled option watched or read the pet")
m.config.foreverPetHappiness = true
for _, unsupported in ipairs({ "WARLOCK", secret }) do
    class = unsupported
    Sync()
    R.ReadPet(m)
    assert(not events.UNIT_HAPPINESS and not events.UNIT_PET and moodReads == 0, "non-Hunter subscribed")
end
class, NS.Client.isForever = "HUNTER", false
Sync()
R.ReadPet(m)
assert(not events.UNIT_HAPPINESS and not events.UNIT_PET and moodReads == 0, "Retail subscribed")
NS.Client.isForever = true
Sync()
assert(events.UNIT_HAPPINESS and events.UNIT_PET and events.UNIT_PET[2] == "player", "missing own-pet events")
assert(events.UNIT_HEALTH and events.UNIT_HEALTH[2] == "pet", "death guard must be pet-filtered")
assert(not events.PET_BAR_UPDATE and not events.PET_UI_UPDATE, "happiness-only tracked pet-bar events")
R.ReadPet(m)
assert(m.notices.petUnhappy and moodReads == 1 and petBars == 0, "neutral pet not detected or scanned its bar")
R.SpecialText(m, true)
assert(label.shown and label.text == "Your pet is not happy. Feed it.", "notice text not shown")
m.notices.petPassive, m.notices.soulstoneMissing = true, true
R.SpecialText(m, true)
assert(label.text == "Pet is set to passive.\nYour pet is not happy. Feed it.", "notice order or ally gate changed")
m.notices.petPassive, m.notices.soulstoneMissing = nil, nil
R.SpecialText(m, false)
assert(not label.shown, "notice remained visible while hidden")

happiness = 1
Event("UNIT_HAPPINESS", "pet")
assert(m.notices.petUnhappy and updates == 0, "same notice repainted on a change from neutral to mad")
happiness = 3
local reads = moodReads
Event("UNIT_HAPPINESS", "party1pet")
Event("UNIT_HAPPINESS", secret)
assert(m.notices.petUnhappy and moodReads == reads and updates == 0, "foreign or secret unit triggered a read")
Event("UNIT_HAPPINESS", "pet")
assert(not m.notices.petUnhappy and updates == 1, "feeding should clear the notice")

for _, unknown in ipairs({ 0, 4, secret, false }) do
    happiness = unknown
    Event("UNIT_HAPPINESS", "pet")
    assert(not m.notices.petUnhappy and updates == 1, "unknown happiness warned")
end
happiness = 2
reads = moodReads
hunter = false
Event("UNIT_HAPPINESS", "pet")
hunter, dead = secret, false
Event("UNIT_HAPPINESS", "pet")
hunter, dead = true, true
Event("UNIT_HAPPINESS", "pet")
dead, exists = secret, true
Event("UNIT_HAPPINESS", "pet")
dead, exists = false, secret
Event("UNIT_HAPPINESS", "pet")
assert(not m.notices.petUnhappy and moodReads == reads, "invalid pet reached the happiness API")
exists = true
R.ReadPet(m, true)
assert(moodReads == reads, "unrelated pet bar refresh read happiness")
m.stock = {}
Event("UNIT_PET", "player")
assert(m.notices.petUnhappy and moodReads == reads + 1, "new own pet did not refresh happiness")
reads = moodReads
Event("UNIT_HEALTH", "pet")
assert(m.notices.petUnhappy and moodReads == reads, "an ordinary health change reread happiness")
dead = secret
Event("UNIT_HEALTH", "pet")
assert(m.notices.petUnhappy and moodReads == reads, "an unknown death state cleared the notice")
dead = true
Event("UNIT_HEALTH", "pet")
assert(not m.notices.petUnhappy and moodReads == reads, "death with no other event left the notice")
dead = false
Event("UNIT_HEALTH", "pet")
assert(m.notices.petUnhappy and moodReads == reads + 1, "reviving with no other event did not restore the notice")
petReads, deathReads = 0, 0
Event("UNIT_HEALTH", "pet")
assert(petReads == 0 and deathReads == 1, "a health change must cost one death query")
exists = false
Event("UNIT_PET", "player")
assert(not m.notices.petUnhappy, "removed pet left stale notice")

locked, exists = true, true
reads = moodReads
Event("UNIT_HAPPINESS", "pet")
assert(moodReads == reads, "read happiness during combat")
m.listen.suspended = true
Sync()
assert(not events.UNIT_HAPPINESS and not events.UNIT_PET and not events.UNIT_HEALTH, "combat suspend retained listeners")
locked, m.listen.suspended = false, false
Sync()
R.ReadPet(m)
assert(m.notices.petUnhappy, "out-of-combat refresh did not recover")
m.config.foreverPetHappiness = false
Sync()
assert(not m.notices.petUnhappy and not events.UNIT_HAPPINESS and not events.UNIT_PET and not events.UNIT_HEALTH,
    "disabling left a stale cue or listeners")
print("PASS suite_buff_reminders_pet_happiness_contract")
