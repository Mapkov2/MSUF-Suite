-- Threat is a meter of WoW Forever only (Core/Catalog/DamageMeter.lua). A Forever profile and a Forever module string
-- imported on Retail: a Threat window shows its default meter there and a Threat pick keeps the selected meter, not
-- the last meter Retail has. Each client runs its own real core.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local encodings = {}
Enum, C_EncodingUtil = { CompressionMethod = { Deflate = 1 } }, {}
for _, key in ipairs({ "SerializeCBOR", "DeserializeCBOR", "EncodeBase64", "DecodeBase64", "CompressString", "DecompressString" }) do
    C_EncodingUtil[key] = function() end
end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end

local function Core(forever)
    local Suite = {}
    GameEvent = forever and { RegisterCamelotEvents = function() end } or nil
    securecallfunction = function(callback, ...) return callback(...) end
    MSUF_NS, WOW_PROJECT_ID, WOW_PROJECT_MAINLINE, SlashCmdList = {}, 1, 1, {}
    InCombatLockdown = function() return false end
    Minimap = { SetMaskTexture = function() end }
    C_AddOns = { DoesAddOnExist = function() return false end, IsAddOnLoaded = function() return false end }
    C_CVar = { GetCVar = function() return nil end }
    MSUF_EncodeCompactTable = function(value, prefix)
        encodings[#encodings + 1] = Copy(value)
        return prefix .. ":" .. #encodings
    end
    MSUF_TryDecodeCompactString = function(text) return Copy(encodings[tonumber(text:match("^MSUF3:(%d+)$"))]) end
    MSUF_GlobalDB, MSUF_ActiveProfile = { profiles = { Default = {} } }, "Default"
    Support.Load(root, "MSUF_Suite", Suite, "Core/ProfileVariants.lua")
    assert(Suite.Client.isForever == forever, "the fixture loaded the other client")
    assert(Suite.Database.Initialize(nil))
    Suite.Suite.Normalize(Suite.DB)
    return Suite
end

local PICKS = { "RoleTank", "RoleHealer", "RoleDamager", "CombatType", "WipeType" }
local Forever = Core(true)
local threat = Forever.DamageMeterThreatType + 1
local config = Forever.DB.suite.modules.damageMeter
config.w1Type, config.w2Type = 6, threat
for _, pick in ipairs(PICKS) do config["w1" .. pick] = threat + 1 end
config.w2CombatType = 4
local whole, module = assert(Forever.ProfileIO.ExportProfile()), assert(Forever.ProfileIO.ExportModule("damageMeter"))

local function Check(Suite, text, c)
    local forever = Suite.Client.isForever
    local rules, labels = Suite.SuiteCatalog.damageMeter.rules, Suite.DamageMeterTypeLabels
    local want = forever and threat or rules.w2Type.default
    assert(c.w2Type == want, ("%s: the Threat window shows %s instead of %s"):format(text, tostring(labels[c.w2Type]), labels[want]))
    for _, pick in ipairs(PICKS) do
        local key = "w1" .. pick
        want = forever and threat + 1 or 1
        assert(c[key] == want, ("%s: %s is %s instead of %s"):format(text, rules[key].label, tostring(rules[key].choices[c[key]]),
            rules[key].choices[want]))
    end
    assert(c.w1Type == 6 and c.w2CombatType == 4, text .. ": a meter both clients have changed")
end
for _, forever in ipairs({ true, false }) do
    local Suite = Core(forever)
    local client = forever and "Forever" or "Retail"
    local function Modules(text)
        local settings = select(2, assert(Suite.ProfileIO.PrepareModuleProfile(text)))
        return settings
    end
    Check(Suite, client .. ", profile", assert(Suite.ProfileIO.PrepareProfile(whole)).suite.modules.damageMeter)
    Check(Suite, client .. ", module string", Modules(module))
    -- Saved settings of the other client, as a copied SavedVariables file has them.
    local saved = { suite = { schema = 1, revision = Suite.Suite.MigrationRevision, modules = { damageMeter = Copy(config) } } }
    Suite.Suite.Normalize(saved)
    Check(Suite, client .. ", saved profile", saved.suite.modules.damageMeter)
end
print("suite_damage_meter_client_import_contract: OK (Threat windows and picks on both clients, profile, module string and saved settings)")
