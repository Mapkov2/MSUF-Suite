-- Profile strings through MSUF's real profile workbench (State/
-- MSUF_ProfileWorkbench.lua: review, "Keep positions", commit, history) with
-- the Suite's provider (Core/ProfileWorkbenchBridge.lua).
--
--   lua tools/tests/suite_profile_workbench_host_contract.lua <Suite root> <MSUF root>
--
-- The workbench reviews every value of a provider snapshot as its own
-- change, and MSUF 7 calls the provider's Restore with true as the second
-- argument (the history passes a reason text). An import's action bars are one
-- reviewed value, keep keys such as X and Y under "Keep positions", are
-- offered one frame after the commit and never by a history step; Retail
-- and WoW Forever keep their own cooldown manager and action bars
-- (Core/ProfileClients.lua).
local suiteRoot, root = assert(arg[1], "Suite root required"), assert(arg[2], "MSUF 7.0 root required")
-- The host's offline codec is part of the supported host setup: a checkout without it fails here.
local emulator = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local function ClientWorld(flavor)
    local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
        beforeCore = function(world)
            local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
            MW.InstallNativeUnitInputs(world)
        end })
    local env, core = mw.env, mw.core
    -- MSUF's offline C_EncodingUtil: the real profile codec runs.
    local Emulator = emulator()
    env.C_EncodingUtil = Emulator.New()
    env.Enum.CompressionMethod = Emulator.CompressionMethod
    env.Enum.CompressionLevel = Emulator.CompressionLevel
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name) return name == "MidnightSimpleUnitFrames", name == "MidnightSimpleUnitFrames" end,
        DoesAddOnExist = function() return false end,
        GetAddOnEnableState = function() return 2 end,
        LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    env.UnitGUID = function(unit) return unit == "player" and "Player-1-00000001" or nil end
    local Suite = {}
    local Support = assert(loadfile(suiteRoot .. "/tools/tests/suite_test_support.lua"))()
    for _, file in ipairs(Support.TocFiles(suiteRoot, "MSUF_Suite", "Mainline")) do
        if file:match("%.lua$") then
            local ok, why = mw.world:LoadFile(suiteRoot .. "/MSUF_Suite/" .. file, "MSUF_Suite", Suite)
            assert(ok, file .. ": " .. tostring(why))
        end
        if file == "Core/ProfileVariants.lua" then break end
    end
    assert(Suite.Database.Initialize(nil))
    Suite.Suite.Normalize(Suite.DB)
    assert(Suite.Client.isForever == (flavor == "Forever"), "wrong client for transfer")
    return Suite, mw
end
local Suite, world = ClientWorld("Mainline")
local env, core = world.env, world.core
local W = core.ProfileWorkbench
local P, CDM = Suite.SuiteProfiles, "cooldownManager"
local encode, decode = Suite.ProfileIO.StorageCodec()
-- Next-frame callbacks wait here; NextFrame runs them.
local queue = {}
env.C_Timer = setmetatable({ After = function(_, callback) queue[#queue + 1] = callback end }, { __index = env.C_Timer })
local function NextFrame()
    local due = queue
    queue = {}
    for _, callback in ipairs(due) do callback() end
end
local asked = 0
local live = { keys = { X = "ACTIONBUTTON5", Y = "ACTIONBUTTON6", Q = "ACTIONBUTTON1" }, slots = { [1] = 133 },
    class = "MAGE", spec = 63, label = "Fire" }
Suite.ActionBarSnapshots = {
    ProfileSetup = function() return Suite.CopyValue(live) end,
    AskProfileSetup = function() asked = asked + 1 return true end,
}
local function Cooldowns() return Suite.DB.suite.modules[CDM] end
local function OfferRows(review)
    local rows = 0
    for _, change in ipairs(review.changes) do
        for _, key in ipairs(change.path) do
            if tostring(key):find("ctionBar") then rows = rows + 1 break end
        end
    end
    return rows
end

-- A Retail string: one reviewed value for its action bars; "Keep positions"
-- keeps the X and Y keys; the offer follows the commit a frame later.
Cooldowns().listsData = "R1-lists"
local retail = assert(P.Export())
Cooldowns().listsData = "R-local"
local review = assert(W.ReviewImport(retail))
assert(OfferRows(review) == 1, "the action bars are " .. OfferRows(review) .. " reviewed values, not one")
W.Preserve(review, "positions", true)
assert(W.CommitReview(review))
assert(asked == 0 and Suite.RootDB.actionBarOffer == nil, "the action bars were offered before the commit ended")
NextFrame()
local offer = Suite.RootDB.actionBarOffer
assert(asked == 1 and offer and offer.setup.keys.X == "ACTIONBUTTON5" and offer.setup.keys.Y == "ACTIONBUTTON6"
    and offer.setup.slots[1] == 133, "the committed import lost its action bars or the X and Y keys")
assert(Cooldowns().listsData == "R1-lists", "the review did not import the cooldown manager")
Suite.RootDB.actionBarOffer = nil

-- Unticked, the import offers nothing.
Cooldowns().listsData = "R-local"
review = assert(W.ReviewImport(retail))
for _, change in ipairs(review.changes) do
    for _, key in ipairs(change.path) do
        if key == "importedActionBars" then change.selected = false end
    end
end
assert(W.CommitReview(review))
NextFrame()
assert(asked == 1 and Suite.RootDB.actionBarOffer == nil and Cooldowns().listsData == "R1-lists",
    "an unticked offer was offered or the import failed")

-- A WoW Forever string on Retail: Retail's parked part comes back, WoW
-- Forever's cooldown manager and action bars are parked, and the exporter's
-- key bindings alone are offered (its spells are the other game's).
Suite.Client.isForever = true
Cooldowns().listsData = "F2-lists"
Cooldowns().clientParked = encode({ v = 1, client = "retail", revision = Suite.Suite.MigrationRevision,
    settings = { listsData = "R9-lists" } })
live = { keys = { E = "ACTIONBUTTON3" }, slots = { [2] = 5143 }, class = "MAGE", group = 1 }
local forever = assert(P.Export())
Suite.Client.isForever = false
Cooldowns().listsData, Cooldowns().clientParked = "R-local", ""
review = assert(W.ReviewImport(forever))
assert(OfferRows(review) == 1, "the other client's key bindings are not one reviewed value")
assert(W.CommitReview(review))
NextFrame()
local parked = decode(Cooldowns().clientParked)
assert(Cooldowns().listsData == "R9-lists", "Retail did not get its parked cooldown manager back")
assert(parked and parked.client == "forever" and parked.settings.listsData == "F2-lists",
    "Retail did not park WoW Forever's cooldown manager")
local bars = decode(Suite.DB.suite.modules.actionbars.parkedSetup)
assert(bars and bars.client == "forever" and bars.setup.slots[2] == 5143, "Retail did not park WoW Forever's action bars")
offer = Suite.RootDB.actionBarOffer
assert(asked == 2 and offer and offer.client == "retail" and offer.setup.keys.E == "ACTIONBUTTON3"
    and offer.setup.slots == nil and offer.setup.class == nil,
    "the WoW Forever exporter's key bindings were not offered alone on Retail")
Suite.RootDB.actionBarOffer = nil

-- A history step restores without offering. (The direct writes above
-- bypass the history: undo steps back to its own cursor.)
assert(core.History.Undo())
NextFrame()
assert(Cooldowns().listsData ~= "R9-lists" and asked == 2 and Suite.RootDB.actionBarOffer == nil,
    "undo did not step back or it offered action bars")

-- A nameplate string and a restore point through the host: Blizzard's values, the text MSUF
-- itself keeps and a skin profile whose store changed since. MSUF 7 commits its old text over the import.
do
    local plates, native = { nameplateDebuffPadding = "3" }, env.C_CVar
    env.C_CVar = setmetatable({ SetCVar = function(key, value) plates[key] = tostring(value) end,
        GetCVar = function(key) return plates[key] or native.GetCVar(key) end }, { __index = native })
    local skin, epoch = { accent = 1 }, 0
    P.WorkbenchSkinEngine = function()
        return { Database = { GetHistoryEpoch = function() return epoch end, GetActiveProfileName = function() return "Default" end,
            SetProfile = function(_, profile) skin = profile return true end, SetActiveProfile = function() return true end } }
    end
    P.WorkbenchSkinSnapshot = function() return Suite.CopyValue(skin) end
    local keepsText = core.NameplateSettings.Stage ~= nil
    local function Change(size, padding)
        env.MSUF_DB.nameplates, plates.nameplateDebuffPadding = { fontOverride = true, fontSize = size }, padding
    end
    local function Has(size, padding)
        return plates.nameplateDebuffPadding == padding and (not keepsText
            or env.MSUF_DB.nameplates.fontSize == size and Suite.DB.nameplateShared.nameplates.fontSize == size)
    end
    local function Import(code, keep)
        local plateReview = assert(W.ReviewImport(code))
        for _, change in ipairs(plateReview.changes) do change.selected = change.path[#change.path] ~= keep end
        assert(W.CommitReview(plateReview))
    end
    -- A missing look must not become an independently selectable empty change.
    local db = Suite.DB.suite
    local global, records, enabled = db.globalLook, db.moduleLooks, db.modules.nameplates.enabled
    db.globalLook, db.moduleLooks = nil, nil
    local activate = assert(Suite.ProfileIO.EncodeNameplateProfile({ enabled = true }, nil, nil, { nameplateSections = { layout = true } }))
    for _, active in ipairs({ false, true }) do
        db.modules.nameplates.enabled = active
        local full = assert(P.ExportModule("nameplates"))
        for _, code in ipairs({ activate, full }) do
            local staged = assert(W.ReviewImport(code))
            for _, change in ipairs(staged.changes) do
                assert(change.path[3] ~= "moduleLooks", "an empty look change can displace a restore point")
            end
        end
    end
    db.globalLook, db.moduleLooks, db.modules.nameplates.enabled = global, records, enabled
    Change(35, "8")
    local wide = assert(P.ExportModule("nameplates"))
    Change(23, "3")
    local text = assert(P.ExportModule("nameplates"))
    local saved, id = W.Checkpoint("Nameplates")
    assert(saved)
    Import(wide)
    assert(plates.nameplateDebuffPadding == "8", "the reviewed import skipped Blizzard's nameplate settings")
    assert(Has(35, "8"), "the host's commit dropped the reviewed nameplate font")
    Import(text)
    assert(Has(23, "3"), "a second reviewed import was not applied")
    assert(core.History.Undo() and Has(35, "8"), "undo did not bring the nameplate settings back")
    assert(core.History.Redo() and Has(23, "3"), "redo lost the imported nameplate settings")
    Import(wide, "fontSize")
    assert(Has(23, "8"), "an unticked nameplate font was imported or the rest was not")
    Change(39, "9")
    skin, epoch = { accent = 2 }, 1
    assert(W.Restore(id) and plates.nameplateDebuffPadding == "3" and env.MSUF_DB.nameplates.fontSize == 23,
        "the restore point skipped nameplate settings")
    assert(skin.accent == 1, "the restore point did not bring its skin profile back")

    local initial = Suite.DB.suite.modules.nameplates
    local enabled, pulse = initial.enemyBaseFillEnabled, initial.neutralAggroPulse
    local color, width = initial.enemyBaseFillColor, initial.enemyHealthWidthDelta
    local changes = { enemyBaseFillEnabled = not enabled, neutralAggroPulse = not pulse,
        enemyBaseFillColor = color == "1a2b3c" and "aabbcc" or "1a2b3c", enemyHealthWidthDelta = width == 27 and 28 or 27 }
    local function CheckSection(base, flash, rgb, size)
        local current = Suite.DB.suite.modules.nameplates
        assert(current.enemyBaseFillEnabled == base and current.neutralAggroPulse == flash, "wrong reviewed health color switches")
        assert(current.enemyBaseFillColor == rgb and current.enemyHealthWidthDelta == size, "wrong reviewed color or width")
    end
    for _, group in ipairs({ "colors", "layout" }) do
        Import(assert(Suite.ProfileIO.EncodeNameplateProfile(changes, nil, nil, { nameplateSections = { [group] = true } })))
        if group == "colors" then CheckSection(not enabled, not pulse, changes.enemyBaseFillColor, width)
        else CheckSection(enabled, pulse, color, changes.enemyHealthWidthDelta) end
        assert(core.History.Undo())
        CheckSection(enabled, pulse, color, width)
    end
    P.WorkbenchSkinEngine, P.WorkbenchSkinSnapshot, env.C_CVar = function() end, function() end, native
end

-- What an MSUF profile variant sets of the cooldown manager belongs to its
-- client: a WoW Forever bundle brings Retail's parked fields back into the
-- variant of the same name and parks its own, through MSUF's own variant
-- validation.
local Variants = core.ProfileVariants
local function SetDungeon(color)
    assert(Variants.Replace(env.MSUF_DB, { version = 1, entries = { { name = "Dungeon", conditions = { context = "party" },
        patch = { { path = { "suiteModules", CDM, "cdColor" }, value = color, remove = false },
            { path = { "general", "darkMode" }, value = true, remove = false } } } } }))
end
local function DungeonFields()
    local fields, others = {}, 0
    for _, entry in ipairs(env.MSUF_DB.profileVariants.entries) do
        for _, field in ipairs(entry.name == "Dungeon" and entry.patch or {}) do
            if field.path[1] == "suiteModules" and field.path[2] == CDM then fields[field.path[3]] = field.value
            else others = others + 1 end
        end
    end
    return fields, others
end
Suite.Client.isForever = true
SetDungeon("0000ff")
Cooldowns().clientParked = encode({ v = 1, client = "retail", revision = Suite.Suite.MigrationRevision,
    settings = { listsData = "R9-lists" }, variants = { Dungeon = { { key = "cdColor", value = "ff0000" } } } })
local foreverVariants = assert(P.Export())
Suite.Client.isForever = false
SetDungeon("123456")
review = assert(W.ReviewImport(foreverVariants))
assert(W.CommitReview(review))
NextFrame()
local dungeon, others = DungeonFields()
assert(dungeon.cdColor == "ff0000" and others == 1, "the variant did not get Retail's cooldown manager field back")
parked = decode(Cooldowns().clientParked)
assert(parked.client == "forever" and parked.variants and parked.variants.Dungeon[1].key == "cdColor"
    and parked.variants.Dungeon[1].value == "0000ff", "WoW Forever's variant field was not parked")
print("suite_profile_workbench_host_contract: review, keep positions, untick, cross-client import, undo and profile variants passed")

-- A user continues to edit both games between transfers. A review into an
-- existing profile keeps its local lists. A new profile recovers the copy
-- that came back with the bundle. Shared layout follows the last export.
local function Edit(client, id, size)
    local db = client.host.env.MSUF_DB
    local target = db.auras3.perUnit.target
    target.overrideBlacklist = true
    target.blacklist = { spells = {}, buffs = { spells = { [id] = true } }, debuffs = { spells = {} } }
    db.gf_party.ciSlotTL, db.gf_party.ciCustomTL = "custom", { spells = id }
    db.auras3.shared.iconSize = size
    client.suite.DB.suite.modules.playerAuras.iconWidth = size + 8
end
local function Receive(client, text)
    local bench = client.host.core.ProfileWorkbench
    local review = assert(bench.ReviewImport(text))
    assert(bench.CommitReview(review))
end
local function Inspect(client, spell, size)
    local db = client.host.env.MSUF_DB
    local spells = db.auras3.perUnit.target.blacklist.buffs.spells
    assert(spells[spell] and db.gf_party.ciCustomTL.spells == spell, "a returning bundle replaced newer local spell selections")
    assert(db.auras3.shared.iconSize == size and client.suite.DB.suite.modules.playerAuras.iconWidth == size + 8,
        "an updated shared aura layout did not travel")
end
local retail, forever = {}, {}
retail.suite, retail.host = ClientWorld("Mainline")
forever.suite, forever.host = ClientWorld("Forever")
Edit(retail, "774", 32)
Edit(forever, "139", 35)
Receive(forever, assert(retail.suite.SuiteProfiles.Export()))
Inspect(forever, "139", 32)
Edit(retail, "1459", 36)
Edit(forever, "33076", 40)
Receive(retail, assert(forever.suite.SuiteProfiles.Export()))
Inspect(retail, "1459", 40)
Edit(retail, "48108", 42)
Edit(forever, "1243", 39)
Receive(forever, assert(retail.suite.SuiteProfiles.Export()))
Inspect(forever, "1243", 42)
local copy = assert(forever.suite.SuiteProfiles.Export())
assert(retail.suite.SuiteProfiles.Import("Fresh", copy))
Inspect(retail, "48108", 42)
assert(forever.suite.SuiteProfiles.Import("Fresh", assert(retail.suite.SuiteProfiles.Export())))
Inspect(forever, "1243", 42)
print("suite_profile_workbench_host_contract: reviewed local aura edits and new profiles survived both directions")
