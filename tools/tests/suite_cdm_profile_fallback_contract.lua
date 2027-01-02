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
Info(111, 1, { spellID = 2139 })
Info(112, 1, { spellID = 1953 })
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
do
    local function Position(spec, id)
        for i, spell in ipairs(C.Presets.RaidEssentials(spec)) do if spell == id then return i end end
        return math.huge
    end
    Check(Position(65, 20473) == 1, "Holy Shock should lead Holy Paladin")
    for _, spell in ipairs({ 2050, 34861, 33076 }) do
        Check(Position(257, spell) <= 6, "Holy Priest healing priority missing " .. spell)
    end
    Check(Position(1467, 360995) == math.huge and Position(1467, 355913) == math.huge,
        "Devastation still spends Essential slots on off-healing")
end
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

-- A full native catalog stays browsable. Selecting the MSUF preset should
-- not put every entry on screen or copy the surplus into another spec.
do
    local oldBuffs, oldUtility = W.sets[2], W.sets[1]
    W.sets[2], W.sets[1] = { 6213, 6477, 35689, 161645, 100030, 114660 }, { 112, 111 }
    for i = 1, 24 do
        W.sets[2][6 + i], W.sets[1][2 + i] = 9000 + i, 8000 + i
        Info(8000 + i, 1)
    end
    for _, id in ipairs(W.sets[2]) do Info(id, 2, { hasAura = true, selfAura = true }) end
    local live = Bars(63, true)
    Check(live.uti == "b111,b112", "Utility appended the stock catalog: " .. live.uti)
    Check(live.buf:find("a383637", 1, true) and live.buf:find("a1244092", 1, true) and live.buf:find("d468655", 1, true),
        "six native effects crowded out Fire's active procs: " .. live.buf)
    Check(live.buf:find("b161645", 1, true) and not live.buf:find("b9024", 1, true), "Fire selection lost: " .. live.buf)
    Check(live.buf:find("b161645,b100030,b35689,a383637,", 1, true) == 1, "Fiery Rush was buried behind filler: " .. live.buf)
    local other = EditorBars(63, true)
    Check(other.buf == live.buf and other.uti == live.uti, "remembered Fire preset differs from live")
    local stock = Bars(63, false)
    Check(stock.uti:find("b8024", 1, true) and stock.buf:find("b9024", 1, true), "MSUF filtering changed Blizzard mode")
    C.lists = CDM.CleanLists({ specs = { [63] = { uti = { "b8024" }, buf = { "b9024" } } },
        replace = { [63] = { uti = true, buf = true } } })
    local custom = Bars(63, true)
    Check(custom.uti == "b8024" and custom.buf == "b9024", "user lists lost to the recommendations")
    C.lists = CDM.CleanLists(nil)
    W.sets[2], W.sets[1] = oldBuffs, oldUtility
end

-- Two DoTs already belong to the separate target row. Neither the DoTs
-- nor a full first line may crowd out another proc.
do
    local oldBuffs, oldEquip = W.sets[2], W.sets[8]
    W.sets[2] = { 71357, 71512, 1686, 71567, 91905, 91924, 1419, 1520, 9024 }
    for _, id in ipairs(W.sets[2]) do Info(id, 2, { hasAura = true, selfAura = true }) end
    W.sets[8] = { 198697 }
    Info(198697, 8, { equipSlot = 13, hasAura = true })
    local target = C.views.c3
    local oldKind, oldOn = target.kind, target.on
    target.kind, target.on = C.views.buf.kind, true
    C.lists = CDM.CleanLists({ specs = { [103] = { c3 = { "b91905", "b91924" } } } })
    local live = Bars(103, true)
    Check(Plan("c3") == "b91905,b91924" and not live.buf:find("b919", 1, true), "Feral DoTs lost their target row")
    Check(live.buf:find("b1419", 1, true) and live.buf:find("b1520", 1, true) and not live.buf:find("b198697", 1, true),
        "Feral lost Clearcasting or Sudden Ambush, or added a trinket: " .. live.buf)
    target.kind, target.on = oldKind, oldOn
    C.lists = CDM.CleanLists(nil)
    W.sets[2], W.sets[8] = oldBuffs, oldEquip
end

-- Group and personal variants have one icon, including on an unvisited
-- specialization and a saved catalog where the group entry is absent.
do
    local oldBuffs, oldGroup = W.sets[2], W.sets[4]
    W.sets[2], W.sets[4] = { 196333, 110483 }, { 198756 }
    Info(196333, 2, { spellID = 200025, hasAura = true })
    Info(110483, 2, { spellID = 53576, hasAura = true })
    Info(198756, 4, { spellID = 200025, hasAura = true })
    local fresh = C.Editor.Context(65, 2, config).bars.buf
    Check(#fresh == 2 and fresh[2].key == "b198756", "unvisited Holy Paladin did not recognize GroupBuff")
    local live = Bars(65, true)
    Check(live.buf == "b110483,b198756" and C.entries.b198756.unit == "group", "Beacon lost its recipient: " .. live.buf)
    Check(EditorBars(65, true).buf == live.buf, "remembered Beacon no longer matches runtime")
    W.infos[198756].isKnown = false
    Check(EditorBars(65, true).buf == "b110483,b196333", "an unlearned group entry blocked personal Beacon")
    W.infos[196333].isKnown = false
    Check(EditorBars(65, true).buf == "b110483", "an unlearned personal Beacon was selected")
    W.infos[196333].isKnown = true
    W.sets[4] = nil
    Check(EditorBars(65, true).buf == "b110483,b196333" and Plan("buf") == "b110483,b196333", "personal Beacon fallback lost")
    W.sets[2], W.sets[4] = oldBuffs, oldGroup
end

-- A native linked spell supersedes the synthetic proc on both paths.
do
    local oldBuffs = W.sets[2]
    W.sets[2] = { 31334, 108726 }
    Info(31334, 2, { spellID = 457058, linkedSpellIDs = { 457280 }, hasAura = true })
    Info(108726, 2, { spellID = 1248774, linkedSpellIDs = { 1248775 }, hasAura = true, flags = 2 })
    local other = EditorBars(259, true)
    Check(other.buf == "b31334,b108726,a1249810" and other.buf == Plan("buf"), "linked Unshakeable Drive doubled: " .. other.buf)
    W.infos[108726].isKnown = false
    Check(EditorBars(259, true).buf == "b31334,a1249810,a1248775" and Plan("buf") == "b31334,a1249810,a1248775",
        "unlearned native entry displaced the Unshakeable Drive aura")
    W.sets[2] = { 31334 }
    Check(Bars(259, true).buf == "b31334,a1249810,a1248775", "missing Unshakeable Drive fallback")
    W.sets[2] = oldBuffs
end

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
    Check(not buffs.b198697 and not buffs.b198704, "the editor added trinket procs to MSUF buffs")
    config.raidEssentials = false
    buffs = Rows(62, "buf")
    Shows(buffs.b198697, "Trinket slot 1", SLOT, "the first trinket's buff")
    Shows(buffs.b198704, "Trinket slot 2", SLOT, "the second trinket's buff")
    config.raidEssentials = true
    config.listsData = assert(CDM.Codec.EncodeLists(CDM.CleanLists({ specs = { [71] = { ess = { "e13", "x1" } } } })))
    local own = Rows(71, "ess")
    Shows(own.e13, "Trinket slot 1", SLOT, "a trinket slot")
    Check(own.x1.name == "Empty space", "an empty space is named " .. own.x1.name)
    config.listsData, W.sets[5] = "", nil
end

-- Trinkets stay available in Blizzard mode and explicit lists, including
-- on a specialization never opened here.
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
    Check(not rows.b198603 and not rows.b198604, "the editor appended trinkets to the MSUF preset")
    rows = Essential(false)
    Check(rows.b198603 and rows.b198604, "the editor dropped Blizzard's trinket records of a specialization never opened")
    rows = Essential(false, { specs = { [62] = { uti = { "e13" } } }, hidden = { [62] = { e14 = true } } })
    Check(not rows.b198603 and not rows.b198604, "the editor doubled a trinket slot that a list moved or hid")
    config.listsData, config.raidEssentials = "", true
    W.sets[7], W.sets[8] = { 198603, 198604 }, { 198697, 198704 }
    local preset = Bars(63, true)
    Check(not (preset.ess .. preset.uti .. preset.buf):find("b198", 1, true), "automatic equipment in the live preset")
    local stock = Bars(63, false)
    Check(stock.ess:find("b198603", 1, true) and stock.buf:find("b198704", 1, true), "Blizzard trinkets missing")
    C.lists = CDM.CleanLists({ specs = { [63] = { ess = { "b198603" }, buf = { "b198704" } } },
        replace = { [63] = { ess = true, buf = true } } })
    local manual = Bars(63, true)
    Check(manual.ess == "b198603" and manual.buf == "b198704", "explicitly tracked trinkets missing")
    C.lists, W.sets[7], W.sets[8] = CDM.CleanLists(nil), nil, nil
end

------------------------------------------------------------------ options rule
-- The Lists page asks the runtime the same question (Exports.lua).
W.S.Finite = W.S.Finite or function(v) return type(v) == "number" end
W.S.Dispatch = W.S.Dispatch or function(fn, ...) return fn(...) end
assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Exports.lua"))("MSUF_Suite_CooldownManager", W.P)
Check(W.S.CooldownManagerProfileRow(FOREVER) == false and W.S.CooldownManagerProfileRow(63) == true,
    "the options page's profile-row answer differs from Presets.RAID_ESSENTIALS")

print("CDM profile fallback: " .. checks .. " checks passed")
