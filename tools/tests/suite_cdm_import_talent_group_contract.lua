local root = assert(arg[1])
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_profiles_contract.lua", [=[
-- Import into the current profile while the secondary group has no personal bars yet.
local S, ID, Codec = Suite.Suite, "cooldownManager", Suite.CDM.Codec
local target = Suite.CDM.GroupSpec(62, 2)
Suite.Client.isForever = true
S.CooldownManagerSpec = function() return target end
local config = S.Config(ID)
config.listsData = assert(Codec.EncodeLists({ specs = { [62] = { c1 = { "s9001" } } } }))
config.spellsData = assert(Codec.EncodeSpells({ s = { [62] = { b11 = { hideReady = true } } } }))
local primary = assert(P.ExportModule(ID))
config.listsData, config.spellsData = "", ""
assert(P.ImportModule(primary))
local bars = Codec.DecodeLists(config.listsData).specs[target]
assert(bars and bars.c1[1] == "s9001", "active group did not inherit the imported bar")
assert(Codec.DecodeSpells(config.spellsData).s[target].b11.hideReady, "active group did not inherit the imported choices")

-- An explicit empty spell map marks an independent group, even after removing its last entry.
config.listsData = assert(Codec.EncodeLists({ specs = { [62] = { c1 = { "s9001" } } } }))
config.spellsData = assert(Codec.EncodeSpells({ s = { [target] = {} } }))
local emptied = assert(P.ExportModule(ID))
assert(P.ImportModule(primary))
assert(P.ImportModule(emptied))
assert(not Codec.DecodeLists(config.listsData).specs[target], "import refilled an intentionally emptied group")
]=], "do\n    -- Saved before the minimap specialization step")
print("CDM talent group import passed")
