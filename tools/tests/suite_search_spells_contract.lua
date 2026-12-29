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

-- A result names its bar as the page does: the catalog's title, or the custom bar's own name.
do
    local translate, name = P.Tr, config.c1_name
    P.S.CooldownManagerBarEntries = function(slot) return { { key = "s101", name = "On " .. slot } } end
    P.Tr = function(text) return "<" .. text .. ">" end
    config.c1_name = ""
    Load("MSUF_Suite_Options/Menu/SearchSpells.lua", P)
    local rows = {}
    P.AppendSpellSearchRows(rows, { suite_cooldownManager = { key = "suite_cooldownManager" } })
    assert(#rows == #Suite.CDM.SLOTS)
    for index, slot in ipairs(Suite.CDM.SLOTS) do
        assert(rows[index].section == "<" .. slot.title .. ">",
            ("a spell on the bar %s reads %s"):format(slot.title, tostring(rows[index].section)))
    end
    P.Tr, config.c1_name = translate, name
    Load("MSUF_Suite_Options/Menu/SearchSpells.lua", P)
end

-- Class spell IDs stay searchable even when a plan has many ranks or localized names coincide.
do
    Load("MSUF_Suite/Core/Catalog/BuffReminders.lua", Suite)
    P.Available = function(id) return id == "buffReminders" end
    local name = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id)
        if id == 10952 or id == 588 then return "Inner Fire" end
        return name(id)
    end
    local classRules = {}
    for _, item in ipairs(Suite.BuffReminderClassReminders) do classRules[item.key] = true end
    local function Index(forever)
        Suite.Client.isForever = forever
        local rows, byRule, counts = {}, {}, {}
        P.AppendSpellSearchRows(rows, { suite_buffReminders = { key = "suite_buffReminders" } })
        for _, row in ipairs(rows) do
            local rule = row.suiteRuleKey
            if classRules[rule] then
                counts[rule] = (counts[rule] or 0) + 1
                assert(counts[rule] <= 8 and #row.keywords <= 96, "oversized reminder index for " .. rule)
                byRule[rule] = byRule[rule] or {}
                for _, word in ipairs(row.keywords) do
                    local id = tonumber(word)
                    if id then
                        assert(not byRule[rule][id], "duplicate reminder ID " .. word)
                        byRule[rule][id] = row
                    end
                end
            end
        end
        return byRule
    end
    local retail = Index(false)
    assert(retail.classShadowform[232698] and not retail.classPaladinBlessing)
    local forever = Index(true)
    local blessing = forever.classPaladinBlessing
    assert(blessing[20217] and blessing[19740] and blessing[25290] and blessing[19742],
        "missing blessing ID after the first eight casts")
    assert(blessing[19742].prepareValue == "buffReminders:classPaladinBlessing:suite_buffReminders_classReminders")
    assert(forever.classPaladinAura[465] and forever.classPaladinAura[10293], "missing explicit rank")
    local fire = forever.classInnerFire
    assert(fire[10952] and fire[10952] == fire[588], "same-name ranks need one row with both IDs")
    C_Spell.GetSpellName = name
end

-- Nameplates: the DoTs saved for the health colors, by plate type and for every specialization.
Load("MSUF_Suite/Core/NameplateExtensions.lua", Suite)
Load("MSUF_Suite/Core/Catalog/NameplateKindData.lua", Suite)
Load("MSUF_Suite/Core/NameplateKinds.lua", Suite)
Load("MSUF_Suite/Core/NameplateAuraColors.lua", Suite)
Load("MSUF_Suite/Core/NameplateAuraDisplay.lua", Suite)
UnitClass = function() return "Shaman", "SHAMAN" end
C_CooldownViewer = { GetCooldownViewerCategorySet = function() return {} end }
Suite.HostBridge.TargetDotCatalog = function() return { { id = 188389, name = "Flame Shock" }, { id = 980, name = "Agony" } } end
local plates = {}
P.S.Config = function(id) return id == "nameplates" and plates or config end
P.catalog = { nameplates = {}, cooldownManager = Suite.SuiteCatalog.cooldownManager }
P.Available = function(id) return id == "nameplates" end
local function Dots()
    local rows, found = {}, {}
    P.AppendSpellSearchRows(rows, { suite_nameplates = { key = "suite_nameplates" } })
    for _, row in ipairs(rows) do
        assert(not found[row.label], row.label .. " is listed twice")
        assert(row.prepareValue == "nameplates:" .. row.suiteRuleKey .. ":suite_nameplates_auraWorkspace")
        found[row.label] = row.suiteRuleKey
    end
    return found, #rows
end
local function Saved(...)
    local data = {}
    for i, id in ipairs({ ... }) do data[261 + i] = { { id = id } } end
    return Suite.NameplateAuraColors.Encode(data)
end
local found, count = Dots()
assert(count == 2 and found["Spell 188389"] == "enemyAuraColorsEnabled")
plates.enemyAuraColorsData, plates.neutralAuraColorsData = Saved(172, 348), Saved(589, 348, 980)
found, count = Dots()
assert(found["Spell 172"] == "enemyAuraColorsEnabled", "a DoT saved for enemy plates is not found")
assert(found["Spell 589"] == "neutralAuraColorsEnabled", "a DoT saved for neutral plates is not found")
assert(found["Spell 348"] == "enemyAuraColorsEnabled", "a DoT of another specialization is not found")
assert(found["Spell 980"] == "neutralAuraColorsEnabled", "a suggestion saved for neutral plates opens the enemy colors")
assert(count == 5 and found["Spell 188389"] == "enemyAuraColorsEnabled")

-- Every setting the rows show asks for new rows once, an equally long text too.
Load("MSUF_Suite_Options/Menu/SearchSpells.lua", P)
P.catalog.buffReminders = {}
local reminders = {}
P.S.Config = function(id) return id == "nameplates" and plates or id == "buffReminders" and reminders or config end
assert(P.SpellSearchContextChanged() == false, "the first question has nothing to compare")
local listKey = Suite.NameplateAuraDisplay.ListKey({ id = "Enemy" }, { id = "Custom1", list = "Spells" })
for _, change in ipairs({ { reminders, "spellIDs", "465" }, { reminders, "items", "6262:1" }, { config, "listsData", "STORED" }, { config, "spellsData", "choice" }, { config, "variantLists", "filled" },
    { config, "raidEssentials", false }, { config, "c1_name", "New bar" }, { config, "c1_shareContents", false },
    { config, "c1_on", true }, { config, "c1_kind", 2 }, { plates, "enemyAuraColorsData", Saved(173, 348) },
    { plates, "neutralAuraColorsData", Saved(590, 348, 980) }, { plates, listKey, "17" }, { plates, listKey, "18" },
    { P.S, "CooldownManagerBarEntries", function() end } }) do
    assert(change[1][change[2]] ~= change[3])
    change[1][change[2]] = change[3]
    assert(P.SpellSearchContextChanged() == true, change[2] .. " left the old spell rows")
    assert(P.SpellSearchContextChanged() == false, change[2] .. " builds the rows more than once")
end

-- Blizzard Cooldown Manager records (b keys) index their public spell and override IDs
-- instead of the cooldown ID, while keeping the b key as the navigation target.
do
    local function HasWord(row, word)
        for _, kw in ipairs(row.keywords or {}) do if kw == word then return true end end
        return false
    end
    local cdInfos = {
        [9991] = { spellID = 2139 },
        [9992] = { spellID = 119910, overrideSpellID = 132409, overrideTooltipSpellID = 19647 },
        [9993] = { equipSlot = 13 },
        [9994] = { spellID = secret },
    }
    P.Available = function(id) return id == "cooldownManager" end
    config.listsData = "stored"
    local reads = 0
    local function Info(id) return cdInfos[id] end
    C_CooldownViewer = setmetatable({}, { __index = function(_, name)
        assert(name == "GetCooldownViewerCooldownInfo")
        reads = reads + 1
        return Info
    end })
    -- Cold path before the runtime loads: saved b keys resolve their name and spell IDs.
    P.S.CooldownManagerBarEntries = nil
    Suite.Client.isForever, spec, group, config.c1_shareContents = false, 62, 1, false
    -- A valid cooldown ID can have no entry in the viewer yet.
    lists.specs[62] = { ess = { "b9991", "b9992", "b9994", "b9995" } }
    local rows = {}
    P.AppendSpellSearchRows(rows, { suite_cooldownManager = { key = "suite_cooldownManager" } })
    assert(reads <= #lists.specs[62].ess, "redundant viewer lookups for cold b keys: " .. reads)
    assert(#rows == 2, "cold b keys produced " .. #rows .. " rows, expected 2")
    assert(rows[1].prepareValue == "ess:b9991" and rows[1].label == "Spell 2139"
        and HasWord(rows[1], "2139") and not HasWord(rows[1], "9991"),
        "cold b9991 did not index spell ID 2139 without cooldown ID 9991")
    assert(rows[2].prepareValue == "ess:b9992" and rows[2].label == "Spell 19647"
        and HasWord(rows[2], "119910") and HasWord(rows[2], "132409") and HasWord(rows[2], "19647")
        and not HasWord(rows[2], "9992"),
        "cold b9992 did not prefer tooltip name and index base/override/tooltip spell IDs")
    -- Warm tracked and picker paths: index spell IDs and drop bare cooldown IDs (including equipment records).
    Suite.CDM.FAMILY = { COOLDOWN = 1, AURA = 2 }
    P.S.CooldownManagerBarEntries = function(slot)
        if slot == "ess" then
            return { { key = "b9991", name = "Counterspell" }, { key = "b9993", name = "Trinket" } }
        end
    end
    P.S.CooldownManagerCatalogEntries = function(family)
        if family == 1 then return { { key = "b9992", name = "Spell Lock" } } end
    end
    rows = {}
    P.AppendSpellSearchRows(rows, { suite_cooldownManager = { key = "suite_cooldownManager" } })
    assert(#rows == 3, "warm b keys produced " .. #rows .. " rows, expected 3")
    assert(rows[1].prepareValue == "ess:b9991" and HasWord(rows[1], "2139") and not HasWord(rows[1], "9991"),
        "warm tracked b9991 indexed cooldown ID instead of spell ID")
    assert(rows[2].prepareValue == "ess:b9993" and not HasWord(rows[2], "9993"),
        "equipment record b9993 leaked its cooldown ID keyword")
    assert(rows[3].prepareValue == "b9992" and HasWord(rows[3], "119910") and HasWord(rows[3], "132409")
        and HasWord(rows[3], "19647") and not HasWord(rows[3], "9992"),
        "picker b9992 did not index spell/override IDs without cooldown ID")
end
print("suite spell search specialization, cooldown ownership, saved DoTs and row changes passed")
