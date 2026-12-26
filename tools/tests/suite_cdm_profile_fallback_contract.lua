local root = assert(arg[1], "repository root required")
-- "Use MSUF cooldown profiles by specialization" (raidEssentials) is on by
-- default. In this Retail fixture a foreign spec ID has no profile row.
-- suite_cdm_forever_ranks_contract.lua covers the actual Forever client.
-- Without a row Essential followed Blizzard's layout while Utility and both
-- buff rows held Blizzard's stock defaults, so a spell the player moved
-- from Essential to Utility in Blizzard's settings showed on neither bar.
-- A specialization without a row follows Blizzard's layout on every
-- built-in bar, in the runtime (Resolve) and in the other-spec editor
-- (Editor); specializations with a row keep their bars exactly.
local W = dofile(root .. "/tools/tests/cdm_data_world.lua")(root)
local C, NS = W.C, W.NS
local CDM = NS.CDM
local Catalog, Resolve = C.Catalog, C.Resolve
local checks = 0
local function Check(value, message)
    checks = checks + 1
    assert(value, message)
end
local function Info(id, category, extra)
    local info = { cooldownID = id, spellID = 50000 + id, linkedSpellIDs = {}, selfAura = false, hasAura = false, charges = false,
        isKnown = true, isInvisible = false, flags = 0, category = category }
    for key, value in pairs(extra or {}) do info[key] = value end
    W.infos[id] = info
end
W.sets[0], W.sets[1], W.sets[2], W.sets[3] = { 101, 102, 103 }, { 111, 112 }, { 201, 202 }, { 301 }
for _, id in ipairs({ 101, 102, 103 }) do Info(id, 0) end
for _, id in ipairs({ 111, 112 }) do Info(id, 1) end
for _, id in ipairs({ 201, 202 }) do Info(id, 2, { hasAura = true, selfAura = true }) end
Info(301, 3, { hasAura = true, selfAura = true })
-- The player's Blizzard layout (save format 5, spec tag 83): 102 moved
-- from Essential to Utility, the buff 201 moved to the bars.
W.layouts.moved = { [1] = 5, [2] = { [83] = 7 }, [3] = { [83] = { [7] = { [1] = {}, [2] = { [1] = { 102 }, [3] = { 201 } } } } } }
W.layoutBlob = "1|moved"
W.Views()
C.lists = CDM.CleanLists(nil)

local function Plan(slot)
    local plan, out = C.plans[slot], {}
    for i, entry in ipairs(plan and plan.entries or {}) do out[i] = entry.key end
    return table.concat(out, ",")
end
local function Bars(spec, raid)
    C.state.specID, C.state.raidEssentials = spec, raid
    Catalog.Rebuild()
    Resolve.Build()
    return { ess = Plan("ess"), uti = Plan("uti"), buf = Plan("buf"), bar = Plan("bar") }
end

------------------------------------------------------------------ Foreign ID on Retail
local FOREVER = 1484
Check(C.Presets.RaidEssentials(FOREVER) == nil, "the fixture needs a specialization without a profile row")
local on = Bars(FOREVER, nil)
Check(on.uti == "b102,b111,b112", "a spell moved to Utility in Blizzard's layout did not show there: " .. on.uti)
Check(on.ess == "b101,b103", "Essential lost Blizzard's layout: " .. on.ess)
Check(on.buf == "b202" and on.bar == "b201,b301", "the buff rows did not follow Blizzard's layout: " .. on.buf .. " / " .. on.bar)
Check(table.concat(Resolve.Keys("uti"), ",") == on.uti, "the options rows differ from the runtime Utility bar")
-- The profile option changes nothing without a row: off shows the same.
local off = Bars(FOREVER, false)
for _, slot in ipairs({ "ess", "uti", "buf", "bar" }) do
    Check(off[slot] == on[slot], slot .. " differs between the profile option on and off without a profile row")
end

------------------------------------------------------------------ Retail rows
-- Fire's two guide effects precede the native defaults. The saved
-- Blizzard layout still controls the bars with raid presets disabled.
local retail = Bars(63, nil)
Check(retail.uti == "b111,b112" and retail.ess == "b101,b102,b103", "a Retail profile row changed: " .. retail.ess .. " / " .. retail.uti)
Check(retail.buf == "a383637,d468655,a1244092,b201,b202" and retail.bar == "b301", "Retail buff defaults changed: " .. retail.buf .. " / " .. retail.bar)
local retailOff = Bars(63, false)
Check(retailOff.uti == "b102,b111,b112" and retailOff.ess == "b101,b103", "Retail with the profile option off left Blizzard's layout")

------------------------------------------------------------------ other-spec editor
-- The editor previews a specialization from what the options page saved
-- while it was active (Editor.Remember); its bars match the runtime's.
NS.RootDB = {}
NS.Database.GetActiveProfileName = function() return "Default" end
NS.InCombat = function() return false end
W.S.ClassRGB = function() return 1, 1, 1 end
assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Editor.lua"))("MSUF_Suite_CooldownManager", W.P)
local config = { listsData = "", spellsData = "", raidEssentials = true }
for _, def in ipairs(CDM.SLOTS) do config[CDM.KEYS[def.key].on] = def.builtin == true end
local function EditorBars(spec, raid)
    Bars(spec, raid)
    C.Editor.Remember()
    config.raidEssentials = raid ~= false
    local context = C.Editor.Context(spec, W.classID, config)
    local out = {}
    for _, slot in ipairs({ "ess", "uti", "buf", "bar" }) do
        local keys = {}
        for i, row in ipairs(context.bars[slot]) do keys[i] = row.key end
        out[slot] = table.concat(keys, ",")
    end
    return out
end
local editor = EditorBars(FOREVER, nil)
Check(editor.uti == "b102,b111,b112" and editor.ess == "b101,b103",
    "the editor kept stock Utility for a specialization without a profile row: " .. editor.ess .. " / " .. editor.uti)
Check(editor.buf == "b202" and editor.bar == "b201,b301", "the editor's buff rows left Blizzard's layout")
local editorRetail = EditorBars(63, nil)
Check(editorRetail.uti == "b111,b112", "the editor changed a Retail profile row: " .. editorRetail.uti)

-- Blizzard's potion, healthstone and trinket records hold no spell, only a
-- spell category or an equipment slot. They keep their name and icon for a
-- specialization seen before (its snapshot) and for one never opened here.
do
    W.sets[5] = { 198700 }
    Info(198700, 5, { spellCategoryID = 4 })
    for id, slot in pairs({ [198697] = 13, [198704] = 14 }) do Info(id, 8, { equipSlot = slot, hasAura = true }) end
    for _, id in ipairs({ 198700, 198697, 198704 }) do W.infos[id].spellID = nil end
    local function Rows(spec, slot)
        local rows = {}
        for _, row in ipairs(C.Editor.Context(spec, W.classID, config).bars[slot]) do rows[row.key] = row end
        return rows
    end
    local function Shows(row, name, texture, what)
        Check(row and row.name == name and row.texture == texture and not row.unavailable,
            what .. " shows " .. tostring(row and row.name) .. " with the icon " .. tostring(row and row.texture))
    end
    local ICON, SLOT = C.Const.CATEGORY_ICONS[4], select(2, C_PaperDollInfo.GetInventorySlotInfoForInvSlot(13))
    Bars(63, nil)
    C.Editor.Remember()
    Bars(64, nil)
    Shows(Rows(63, "ext").b198700, "Combat potion", ICON, "the potion of a specialization seen before")
    Shows(Rows(62, "ext").b198700, "Combat potion", ICON, "the potion of a specialization never opened")
    local buffs = Rows(62, "buf")
    Shows(buffs.b198697, "Trinket slot 1", SLOT, "the first trinket's buff")
    Shows(buffs.b198704, "Trinket slot 2", SLOT, "the second trinket's buff")
    config.listsData = assert(CDM.Codec.EncodeLists(CDM.CleanLists({ specs = { [71] = { ess = { "e13", "x1" } } } })))
    local own = Rows(71, "ess")
    Shows(own.e13, "Trinket slot 1", SLOT, "a trinket slot")
    Check(own.x1.name == "Empty space", "an empty space is named " .. own.x1.name)
    config.listsData, W.sets[5] = "", nil
end

-- Blizzard's Essential trinket records name their slot on a specialization never opened here too: they
-- join Essential and give way to the trinket slot a list moves or hides.
do
    for id, slot in pairs({ [198603] = 13, [198604] = 14 }) do
        Info(id, Enum.CooldownViewerCategory.EquipSlotEssential, { equipSlot = slot })
        W.infos[id].spellID = nil
    end
    local function Essential(raid, lists)
        config.raidEssentials = raid
        config.listsData = lists and assert(CDM.Codec.EncodeLists(CDM.CleanLists(lists))) or ""
        C.Catalog.generation = C.Catalog.generation + 1
        local keys = {}
        for _, row in ipairs(C.Editor.Context(62, W.classID, config).bars.ess) do keys[row.key] = true end
        return keys
    end
    local rows = Essential(true)
    Check(rows.b198603 and rows.b198604, "the editor dropped Blizzard's trinket records of a specialization never opened")
    rows = Essential(false, { specs = { [62] = { uti = { "e13" } } }, hidden = { [62] = { e14 = true } } })
    Check(not rows.b198603 and not rows.b198604, "the editor doubled a trinket slot that a list moved or hid")
    config.listsData, config.raidEssentials = "", true
end

------------------------------------------------------------------ options rule
-- The Lists page asks the runtime the same question (Exports.lua).
W.S.Finite = W.S.Finite or function(v) return type(v) == "number" end
W.S.Dispatch = W.S.Dispatch or function(fn, ...) return fn(...) end
assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Exports.lua"))("MSUF_Suite_CooldownManager", W.P)
Check(W.S.CooldownManagerProfileRow(FOREVER) == false and W.S.CooldownManagerProfileRow(63) == true,
    "the options page's profile-row answer differs from Presets.RAID_ESSENTIALS")

print("CDM profile fallback: " .. checks .. " checks passed")
