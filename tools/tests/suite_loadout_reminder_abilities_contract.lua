local root = assert(arg[1])
local fixture = dofile(root .. "/tools/tests/comfort_fixture.lua").New(root, false)
local S = fixture.S
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", fixture.NS)
dofile(root .. "/tools/tests/suite_test_support.lua").QoLStyleFixture(root, S)
local platform, layers = dofile(root .. "/tools/tests/suite_test_support.lua").LayerPlatform(root)
S.ApplyHUDLayer = platform.ApplyHUDLayer
local zone, guid, reads, learned = 101, "Player-1-0001", 0, false
GetInstanceInfo = function() return "Dungeon", "party", 1, "", 5, false, false, zone end
UnitGUID = function() return guid end
C_Spell = { GetSpellName = function(id) return id == 1000 and "Utility" or nil end,
    GetSpellIDForSpellIdentifier = function(name) return name == "Utility" and 1000 or nil end }
C_SpellBook = { IsSpellKnown = function(id) assert(id == 1000); reads = reads + 1; return learned end }
S.LoadoutSnapshot = function() return 12, "Build", 1, "Loot" end
local placed, refreshes = nil, 0
S.PlaceHost, S.QoLWarningSound = function(host) placed = host end, function() end
S.RefreshMoverAnchors = function(id)
    assert(id == "loadoutReminder" and placed and fixture.modules[id].host == placed, "unplaced anchor published")
    refreshes = refreshes + 1
end
S.PaintQoLCard = function() return {} end
S.QoLCard = function()
    local host, background, border = fixture.Frame(), fixture.Frame(), fixture.Frame()
    function host:GetFrameStrata() return self.strata or "HIGH" end
    function host:GetFrameLevel() return self.level or 1 end
    function host:SetFrameStrata(value) self.strata = value end
    function host:SetFrameLevel(value) self.level = value end
    border.SetColorTexture = function() end
    return host, background, border
end
S.CreateFontString = function()
    local label = fixture.Frame()
    label.SetJustifyH, label.SetWordWrap, label.SetMaxLines = function() end, function() end, function() end
    return label
end
function S.SetMany(id, values)
    for key, value in pairs(values) do fixture.modules[id].config[key] = value end
    return true
end
fixture:Load("MSUF_Suite_QualityOfLife/LoadoutReminder.lua")
local m = fixture:Start("loadoutReminder", { duration = 8, surfaceLayer = 30 })
m.context.After, m.context.Cancel = function() end, function() end
assert(m:SetDungeonAbilities("Utility, 1000"))
if layers and layers.ApplyHUDLayer then
    assert(m.host:GetFrameLevel() == layers.ElementLevel(30, 0) and m.host:GetFrameStrata() == "MEDIUM",
        "the first reminder appeared at its original placement")
end
assert(m.detail.text == "Missing abilities: Utility" and reads == 1, "the reminder must report the missing ability only once")
learned = true
m:Test()
assert(m.detail.text == "Build  |  Loot: Loot", "a learned ability must clear the warning")
learned = false
local openedZone, openedGuid, openedConfig = m:DungeonAbilityContext()
zone = 102
assert(not m:SetDungeonAbilities("Utility", openedZone, openedGuid, openedConfig), "an old prompt must not change a different dungeon")
local before = reads
m:Test()
assert(reads == before and not m.detail.text:find("Missing", 1, true), "another dungeon must not inherit the rule")
zone, guid = 101, "Player-1-0002"
m:Test()
assert(reads == before, "another character must not inherit the rule")
zone = 103
local rules = m.config.dungeonAbilities
assert(m:SetDungeonAbilities("0") and m.config.dungeonAbilities == rules,
    "clearing a dungeon without a rule erased the other character's rules")
assert(m:SetDungeonAbilities("1000"))
zone, guid = 101, "Player-1-0001"
m:Test()
assert(m.detail.text == "Missing abilities: Utility", "saving another character erased this character's rules")
zone, guid = 103, "Player-1-0002"
assert(m:SetDungeonAbilities("0") and m.config.dungeonAbilities == rules, "clearing an alt removed the main's rules")
zone, guid = 102, "Player-1-0001"
assert(m:SetDungeonAbilities("1000") and m:SetDungeonAbilities("0") and m.config.dungeonAbilities == rules,
    "clearing one dungeon must keep the character's other rules")
zone, before = 101, reads
fixture:Combat(true)
assert(not m:SetDungeonAbilities("0"))
m:Test()
assert(reads == before, "the ability check must stay out of combat")
fixture:Combat(false)
assert(m:SetDungeonAbilities("0") and m.config.dungeonAbilities == "")
assert(refreshes == 1, "the reminder must publish its anchor exactly once on creation")

-- Inside the dungeon only the player's own specialization re-checks the rule.
IsInInstance = function() return true, "party" end
m.config.onInstanceEntry, learned = true, true
assert(m:SetDungeonAbilities("Utility"))
m:Refresh()
fixture:Emit(m, "PLAYER_ENTERING_WORLD")
assert(m.host:IsShown(), "entering the dungeon showed no reminder")
m.host:Hide()
fixture:Emit(m, "PLAYER_SPECIALIZATION_CHANGED", "party1")
assert(not m.host:IsShown(), "a party member's new specialization showed the reminder again")
learned = false
fixture:Emit(m, "PLAYER_SPECIALIZATION_CHANGED", "player")
assert(m.host:IsShown() and m.detail.text == "Missing abilities: Utility", "the own new specialization was not checked")

-- The controller starts a module with Enable alone: the reminder of an earlier session takes the
-- place, size and font the settings hold now, and an open Edit Mode shows its sample.
S.PlaceHost = function(host, config) host.place = config.x .. "/" .. config.scale end
S.SetFont = function(label) label.fontRevision = S.FontRevision end
S.FontRevision = 2
local function Restart(config)
    m.active = false
    m:Disable()
    m.active, m.config = true, config
    m:Enable()
end
Restart({ duration = 8, onReadyCheck = true, x = 500, scale = 150 })
assert(not m.host:IsShown(), "a start showed the reminder without an event")
fixture:Emit(m, "READY_CHECK")
assert(m.host:IsShown() and m.host.place == "500/150", "the reminder kept its old place after off and on")
assert(m.title.fontRevision == 2 and m.detail.fontRevision == 2, "the reminder kept its old font after off and on")
S.editMode = true
Restart({ duration = 8, onReadyCheck = true, x = 20, scale = 100 })
assert(m.host:IsShown() and m.host.place == "20/100" and m.title.text == "Current loadout",
    "switching the reminder on in Edit Mode showed no sample")
print("suite_loadout_reminder_abilities_contract: ok")
