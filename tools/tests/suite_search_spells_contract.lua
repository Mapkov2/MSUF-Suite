-- Spell search before the cooldown runtime loads must use the same numeric
-- specialization and custom bar sharing choices as the runtime.
local root = assert(arg[1])
local secret = {}
local spec, group = 62, 1
C_SpecializationInfo = {
    GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function(index) assert(index == 1); return spec end,
    GetActiveSpecGroup = function() return group end,
}
C_Spell = { GetSpellName = function(id) return "Spell " .. id end }
local lists = {
    specs = { [62] = { ess = { "s101" }, c1 = { "s102" } }, [63] = { ess = { "s103" } },
        [50062] = { ess = { "s104" } } },
    shared = { c1 = { "s105" } },
}
MSUF_TryDecodeCompactString = function(text) assert(text == "stored"); return lists end
local function Load(file, namespace) assert(loadfile(root .. "/" .. file))("MSUF_Suite", namespace) end
local function Identity(value) return value end
local Suite = {
    Client = { isForever = false, modernEquipment = true }, Defaults = {}, Text = Identity,
    HostBridge = { RegisterSearchTargetResolver = function() end },
    Public = function(value) return value ~= secret end,
}
Load("MSUF_Suite/Core/SuiteCatalog.lua", Suite)
Load("MSUF_Suite/Core/Catalog/DataTexts.lua", Suite)
Load("MSUF_Suite/Core/Catalog/CooldownManager.lua", Suite)
Load("MSUF_Suite/Core/Catalog/CooldownManagerData.lua", Suite)
local config = { listsData = "stored", c1_name = "My bar" }
local P = { Suite = Suite, Tr = Identity, catalog = Suite.SuiteCatalog,
    S = { Config = function() return config end }, QoLOwners = { PageFor = function() end },
    Available = function(id) return id == "cooldownManager" end }
Load("MSUF_Suite_Options/Menu/SearchSpells.lua", P)
local function Check(...)
    local rows, expected = {}, { ... }
    P.AppendSpellSearchRows(rows, { suite_cooldownManager = { key = "suite_cooldownManager" } })
    assert(#rows == #expected, ("expected %d spell results, found %d"):format(#expected, #rows))
    for i, target in ipairs(expected) do
        assert(rows[i].prepareValue == target, "expected " .. target .. ", found " .. tostring(rows[i].prepareValue))
        if target:sub(1, 3) == "c1:" then assert(rows[i].section == "My bar") end
    end
end
Check("ess:s101", "c1:s102")
config.c1_shareContents = true
Check("ess:s101", "c1:s105")
spec = 63
Check("ess:s103", "c1:s105")
spec = 64
Check("c1:s105")
spec = secret
Check("c1:s105")
Suite.Client.isForever, spec = true, 62
assert(not P.SpellSearchContextChanged())
group = 2
assert(P.SpellSearchContextChanged())
Check("ess:s104", "c1:s105")
group = 1
Check("ess:s101", "c1:s105")
P.S.CooldownManagerBarEntries = function(slot)
    if slot == "c1" then return { { key = "s106", name = "Live" } } end
end
Check("c1:s106")
print("suite spell search specialization and bar ownership passed")
