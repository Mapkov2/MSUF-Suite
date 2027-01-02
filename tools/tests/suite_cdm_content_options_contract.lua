local root = assert(arg[1], "repository root required")
-- Cooldown manager content on the options page (package cdm11-D):
--  * The spell picker's group rows (Interrupts, Crowd control, Movement,
--    Battle resurrection, Dispels, Major offensive cooldowns): only groups
--    the character knows spells of, first in the list, how many each adds,
--    found by search, one history entry per click, spells already on the bar
--    not added twice, spells of other bars moving here, a full bar taking
--    none, buff bars without them, shared groups asking for spell keys only.
--  * The haste buff row (Bloodlust and its look-alikes) on buff bars: one
--    row, found by any source's name, one pick, no row on a client that
--    knows no source.
--  * The ready pulse rules: the bar's switch among the cooldown effects,
--    the General settings greyed until a bar pulses.
-- Runs on the options contract's harness up to its picker checks.
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_options_contract.lua", [=[
do (function()
local checks, failures = 0, {}
local function Check(value, message)
    checks = checks + 1
    if not value then failures[#failures + 1] = message end
end
local groupCalls, plainAsked, liveAsked, targetAsked = 0, nil, nil, nil
local fixture = {
    interrupts = { "s2139", icon = 1101 },
    crowdcontrol = { "b4", "s118", icon = 1102 },
    movement = {}, battlerez = {}, dispels = {},
    offensive = { "s190319", icon = 1103 },
}
S.CooldownManagerGroupKeys = function(plain, _, live, target)
    groupCalls, plainAsked, liveAsked, targetAsked = groupCalls + 1, plain, live, target
    return fixture
end
local function Rows(pick)
    local out = {}
    for _, row in ipairs(pick.rows) do if row.shown and row.item then out[#out + 1] = row end end
    return out
end
local function Row(pick, key)
    for _, row in ipairs(Rows(pick)) do if row.item.key == key then return row end end
end
local function Search(pick, text)
    pick.search:SetText(text)
    Fire(pick.search, "OnTextChanged", true)
    local keys = {}
    for _, row in ipairs(Rows(pick)) do keys[#keys + 1] = row.item.key end
    return table.concat(keys, ",")
end
picker.set("ess")
M.RequestRefresh()
Check(Page.picker == nil or not Page.picker.shown, "the picker starts closed")
Fire(grid.plus, "OnClick", "LeftButton")
local pick = assert(Page.picker)
Check(pick.shown, "the picker opens")
local calls = groupCalls
Check(calls >= 1 and not plainAsked, "a cooldown bar asks for the groups, with Blizzard's entries allowed")

------------------------------------------------------------------ group rows
local rows = Rows(pick)
Check(rows[1].item.kind == "header" and rows[1].item.text == "Add a group of spells", "the groups come first")
Check(rows[2].item.key == "interrupts" and rows[3].item.key == "crowdcontrol" and rows[4].item.key == "offensive"
    and rows[5].item.kind == "header" and rows[5].item.text == "Blizzard cooldowns",
    "only groups with known spells have rows, in the runtime's order")
Check(rows[2].item.kind == "group" and rows[2].text.text == "Interrupts" and rows[3].text.text == "Crowd control spells"
    and rows[4].text.text == "Major offensive cooldowns", "the groups' names")
Check(rows[2].status.text == "Adds 1" and rows[3].status.text == "Adds 2" and rows[4].status.text == "Adds 1",
    "each row says how many spells it adds")
Check(rows[2].icon.texture == 1101, "a row shows the group's first spell")
Check(Keys("ess") == "b1,b2,b3" and Keys("uti") == "b4,b5,b6", "the fixture's bars before the picks")

-- An individual pick updates every affected group, including those hidden by search.
do
    local saved, slots, info = Config().listsData, GetNumTotemSlots, GetTotemInfo
    fixture.movement, fixture.dispels = { "b5" }, { "b5", "b6" }
    fixture.battlerez = { "s133" }
    GetNumTotemSlots = function() return 4 end
    GetTotemInfo = function() return false, "", 0, 0, 0 end
    Page.RebuildPicker()
    local before, writes = groupCalls, historyWrites
    Search(pick, "blink")
    combat = true
    Fire(Row(pick, "b5"), "OnClick")
    combat = false
    Check(historyWrites == writes and Config().listsData == saved, "combat refused the move")
    Fire(Row(pick, "b5"), "OnClick")
    Check(pick.query == "blink" and Row(pick, "b5").status.text == "On this bar", "the move kept the search")
    Search(pick, "")
    local movement = Row(pick, "movement")
    Check(movement.status.text == "On this bar" and movement.item.count == 0 and movement.item.slot == "ess",
        "moving Blink completed Movement before reopening")
    Check(Row(pick, "dispels").status.text == "Adds 1" and Row(pick, "crowdcontrol").status.text == "Adds 2",
        "only groups containing Blink changed")
    pick.scroll:SetVerticalScroll(24)
    Fire(Row(pick, "t1"), "OnClick")
    Check(Row(pick, "totems").status.text == "Adds 3" and pick.scroll:GetVerticalScroll() == 24,
        "an individual totem reduces the missing slots without scrolling")
    Check(groupCalls == before and historyWrites == writes + 2, "one write per move without rebuilding the catalog")
    pick.idBox:SetText("Fireball")
    Fire(pick.idBox, "OnTextChanged", true)
    local stable, group = Row(pick, "crowdcontrol"), Row(pick, "battlerez")
    local points, labelPoints, paints = stable.points, group.text.points, 0
    local setAlpha = stable.SetAlpha
    stable.SetAlpha = function(self, alpha)
        paints = paints + 1
        setAlpha(self, alpha)
    end
    Fire(pick.addA, "OnClick")
    stable.SetAlpha = nil
    Check(group.status.text == "On this bar" and group.alpha == 0.45 and Page.WhereIs("s133") == "ess",
        "a typed spell also updates its group")
    Check(paints == 0 and stable.points == points and group.text.points == labelPoints,
        "a typed spell leaves the other groups and all row anchors alone")
    -- An independent list edit can complete the group while its row is still open.
    assert(Page.AddEntry("ess", "b6", 1))
    local note, pageNote, previous = pick.note.text, Page.note, historyWrites
    Fire(Row(pick, "dispels"), "OnClick")
    Check(historyWrites == previous and pick.note.text == note and Page.note == pageNote,
        "a successful group request with zero additions must not announce an addition")
    Check(Row(pick, "dispels").status.text == "On this bar", "an already completed group reflects the list")
    -- A filtered Forever spellbook entry can share a key with a hidden group.
    local forever, groups = Suite.Client.isForever, GetNumSpecGroups
    Suite.Client.isForever, GetNumSpecGroups = true, function() return 1 end
    Config().listsData = assert(CDM.Codec.EncodeLists({ specs = { [62] = { ess = { "b1" } } }, hidden = { [62] = { s133 = true } } }))
    Page.RebuildPicker()
    local hidden = Row(pick, "battlerez").item
    Search(pick, "fireball")
    local spell = assert(Row(pick, "s133"))
    assert(spell.status.text == "Removed" and not Row(pick, "battlerez"))
    pick.idBox:SetText("133")
    Fire(pick.idBox, "OnTextChanged", true)
    local anchors, previousWrites = spell.points, historyWrites
    combat = true
    Fire(pick.addA, "OnClick")
    combat = false
    Check(historyWrites == previousWrites and hidden.count == 1 and spell.status.text == "Removed", "combat refused the typed pick")
    Fire(pick.addA, "OnClick")
    Check(pick.query == "fireball" and spell.points == anchors and spell.status.text == "On this bar" and spell.alpha == 0.45,
        "a typed spell updates its visible spellbook row in place")
    Check(hidden.count == 0 and hidden.slot == "ess" and historyWrites == previousWrites + 1, "the hidden group changed in one write")
    Search(pick, "")
    Check(Row(pick, "battlerez").status.text == "On this bar", "clearing the search shows the updated group")
    Suite.Client.isForever, GetNumSpecGroups = forever, groups
    GetNumTotemSlots, GetTotemInfo, Config().listsData = slots, info, saved
    fixture.movement, fixture.dispels, fixture.battlerez = {}, {}, {}
    Page.RebuildPicker()
end

-- Utility can gain an unclaimed native spell when a preset becomes an explicit list.
do
    local saved, get, original = Config().listsData, S.CooldownManagerBarEntries, fixture.offensive
    local catalog = { defaultByBar = { uti = HOME.uti }, order = { 7 }, TAIL = {},
        records = { [7] = { key = "b7", bar = "uti", category = 1, family = 1, known = true, spell = 365350 } } }
    local engine = { state = { specID = 62 }, views = { uti = { on = true }, ess = { on = true } },
        EMPTY = {}, wipe = table.wipe, Catalog = catalog, Const = { FAMILY = CDM.FAMILY, OVERFLOW = { OFF = 0 } },
        Presets = { CONSUMABLES = {}, ClaimTargetDots = function() end },
        Ranks = { List = function() end, Settle = function() end },
        EntryFill = { Parse = function(k) return CDM.EntryKind(k), CDM.EntryID(k) end,
            FamilyOf = function() return CDM.FAMILY.COOLDOWN end, BaseSpell = function(id) return id end } }
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Resolve.lua"))("Suite", { NS = { CDM = CDM }, CDM = engine })
    local resolve, presets = engine.Resolve.parts, { ess = { "b7" } }
    local function UtilityKeys()
        engine.lists = Lists()
        local spec, hidden, replaced = resolve.SpecData()
        local keys = {}
        resolve.Claim(spec, presets)
        resolve.Collect(CDM.SLOT_INDEX.uti, CDM.KIND.COOLDOWN, spec, hidden, replaced, true, keys, presets)
        return keys
    end
    S.CooldownManagerBarEntries = function(slot)
        local rows = get(slot)
        if slot == "uti" then
            for _, row in ipairs(rows) do if row.key == "b7" then return rows end end
            for _, key in ipairs(UtilityKeys()) do
                if key == "b7" then
                    rows[#rows + 1] = { key = key, family = 1, known = true, name = "Arcane Surge", texture = 107 }
                end
            end
        end
        return rows
    end
    fixture.offensive = { "b7" }
    local function UtilityPick(label, typed, mode)
        local inherited, claimed, explicit = mode == "inherit", mode == "claimed", mode == "explicit"
        local essential = claimed and { "b1", "b2", "b3", "b7" } or { "b1", "b2", "b3" }
        local uti = (inherited or explicit) and { "s118", inherit = inherited } or nil
        Config().listsData = assert(CDM.Codec.EncodeLists({specs = { [62] = { ess = essential, uti = uti } },
            replace = { [62] = { ess = true } }}))
        Page.ClosePopups()
        picker.set("uti")
        M.RequestRefresh()
        Fire(grid.plus, "OnClick", "LeftButton")
        assert(Page.selected == "uti" and Row(pick, "offensive").status.text == (explicit and "On this bar" or "Adds 1"))
        if inherited then assert(Lists().specs[62].uti.inherit) end
        local target = Row(pick, "b1")
        if typed then
            pick.idBox:SetText("Fireball")
            Fire(pick.idBox, "OnTextChanged", true)
            target = pick.addA
        end
        local stable = typed and assert(Row(pick, "b4"))
        local points, labelPoints = stable and stable.points, stable and stable.text.points
        local builds, writes = groupCalls, historyWrites
        Fire(target, "OnClick", "LeftButton")
        if typed then
            Check(stable.points == points and stable.text.points == labelPoints, label .. " must leave Frost Nova untouched")
        end
        local list = assert(Lists().specs[62].uti)
        local owner = claimed and "ess" or explicit and "uti" or nil
        assert(not list.inherit and Page.WhereIs("b7") == owner, label .. " stored membership")
        assert(historyWrites == writes + 1 and groupCalls == builds)
        local warm = Row(pick, "offensive").status.text
        Page.RebuildPicker()
        local rebuilt = Row(pick, "offensive").status.text
        assert(rebuilt == (claimed and "Adds 1" or "On this bar"), label .. " resolver control")
        Check(warm == rebuilt, label .. " must match the resolved group without reopening")
    end
    UtilityPick("utility first", false)
    UtilityPick("utility typed", true)
    UtilityPick("utility inherited", false, "inherit")
    UtilityPick("utility claimed elsewhere", true, "claimed")
    UtilityPick("utility explicit", false, "explicit")
    S.CooldownManagerBarEntries, Config().listsData, fixture.offensive = get, saved, original
    Page.ClosePopups()
    picker.set("ess")
    M.RequestRefresh()
    Fire(grid.plus, "OnClick", "LeftButton")
end

-- One click: one history entry, the unlisted spells join, a spell of another bar moves.
local writes, encoded = historyWrites, encodes
Fire(Row(pick, "crowdcontrol"), "OnClick")
Check(historyWrites == writes + 1 and encodes == encoded + 1, "a group is one history entry through the codec")
Check(Keys("ess") == "b1,b2,b3,b4,s118" and Keys("uti") == "b5,b6", "the group's spells joined the bar, one left Utility")
Check(table.concat(Lists().specs[62].ess, ",") == "b1,b2,b3,b4,s118", "explicit list keeps the bar's order first")
Check(pick.shown and pick.note.text == "Added Crowd control spells." and Page.note == pick.note.text, "the picker names the group and stays open")
local done = Row(pick, "crowdcontrol")
Check(done.status.text == "On this bar" and done.alpha == 0.45, "the picked group greys in place")
Check(Row(pick, "interrupts").status.text == "Adds 1" and Row(pick, "b4").status.text == "On this bar",
    "the other rows follow: Frost Nova is on this bar now")
Fire(done, "OnClick")
Check(historyWrites == writes + 1, "a group that is all on the bar writes nothing")
-- A spell the bar holds already is not added again.
fixture.offensive = { "b1", "s190319" }
Page.RebuildPicker()
Check(Row(pick, "offensive").status.text == "Adds 1", "a listed spell is not counted")
writes = historyWrites
Fire(Row(pick, "offensive"), "OnClick")
Check(historyWrites == writes + 1 and Keys("ess") == "b1,b2,b3,b4,s118,s190319", "the listed spell kept its place, the other joined")
local list = Lists().specs[62].ess
local seen = {}
for _, key in ipairs(list) do
    Check(not seen[key], "the list holds " .. key .. " twice")
    seen[key] = true
end

------------------------------------------------------------------ search
Check(Search(pick, "interrupt") == "interrupts", "the interrupts row is found by name")
local found = Rows(pick)
Check(#found == 2 and found[1].item.kind == "header" and found[2].item.key == "interrupts", "search keeps the group header with its row")
Check(Search(pick, "major") == "offensive", "found by a word of its name")
Check(Search(pick, "zzz") == "" and pick.empty.shown, "nothing matches")
Search(pick, "")

------------------------------------------------------------------ add it to the page: refusals
-- Bad keys, a wrong bar family and a full bar change nothing.
writes = historyWrites
local ok, why = Page.AddGroup("ess", { "zzz" })
Check(ok == false and why == "Invalid spell or item." and historyWrites == writes, "a malformed key is refused whole")
ok, why = Page.AddGroup("buf", { "s118" })
Check(ok == false and why == "That bar shows buffs." and historyWrites == writes, "a buff bar takes no cooldown group")
local limit = CDM.LIMITS.entries
CDM.LIMITS.entries = #Lists().specs[62].ess
fixture.movement = { "s1953" }
ok, why = Page.AddGroup("ess", { "s1953", "s212653" })
Check(ok == false and why == "This bar is full." and historyWrites == writes and Keys("ess") == "b1,b2,b3,b4,s118,s190319",
    "a full bar takes none of the group")
CDM.LIMITS.entries = limit
ok, why = Page.AddGroup("ess", { "s1953", "s212653" })
Check(ok == true and why == 2 and historyWrites == writes + 1, "two new spells: true and 2")
ok, why = Page.AddGroup("ess", { "s1953" })
Check(ok == true and why == 0 and historyWrites == writes + 1, "nothing new: true and 0, no entry")
combat = true
ok = Page.AddGroup("ess", { "s5" })
Check(ok == false, "no edit in combat")
combat = false
fixture.movement = {}

------------------------------------------------------------------ an edited specialization of another class
-- Its groups come from its own catalog; this character's spells never reach its lists.
local function Offline(spec)
    Page.ClosePopups()
    assert(Page.SelectSpec(spec))
    Fire(grid.plus, "OnClick", "LeftButton")
    return Row(Page.picker, "interrupts")
end
local getContext, context = S.CooldownManagerEditorContext, { bars = {}, order = {}, records = {} }
S.CooldownManagerEditorContext = function(spec) context.spec = spec; return context end
Offline(266)
Check(targetAsked == context and context.spec == 266 and liveAsked == false, "the edited Warlock was offered this Mage's spells")
S.CooldownManagerEditorContext = nil
Check(Offline(266) == nil, "without the Warlock's catalog no group may be offered")
S.CooldownManagerEditorContext = getContext
Check(Offline(nil) and targetAsked == nil and liveAsked == true, "this character's groups are back")

------------------------------------------------------------------ shared groups and buff bars
picker.set("c2")
Config().c2_kind, Config().c2_shareContents = 1, true
Page.RebuildPicker()
Check(plainAsked == true, "a shared group asks for spell keys only")
Config().c2_shareContents = false
Page.RebuildPicker()
Check(not plainAsked, "an unshared custom bar takes Blizzard's entries")
local before = groupCalls
picker.set("buf")
Page.RebuildPicker()
for _, row in ipairs(Rows(pick)) do Check(row.item.kind ~= "group", "a buff bar lists no spell group") end
Check(groupCalls == before, "a buff bar does not ask for the groups")

------------------------------------------------------------------ the haste buff row
local sources = { [2825] = { "Bloodlust", 1200 }, [32182] = { "Heroism", 1201 }, [80353] = { "Time Warp", 1202 } }
for id, spell in pairs(sources) do SPELLS[id] = spell end
Page.RebuildPicker()
rows = Rows(pick)
local haste = Row(pick, CDM.HASTE_KEY)
Check(haste and haste.item.kind == "entry" and haste.item.family == 2 and haste.text.text == "Bloodlust (any source)"
    and haste.icon.texture == 1200, "the buff picker offers the haste buff once, named for the group")
local at
for i, row in ipairs(rows) do if row == haste then at = i end end
Check(at and at > 1 and rows[at - 1].item.kind == "header" and rows[at - 1].item.text == "Received buffs (any caster)"
    and rows[at + 1].item.key == "a10060", "it leads the received buffs")
Check(Search(pick, "heroism") == CDM.HASTE_KEY and Search(pick, "time warp") == CDM.HASTE_KEY and Search(pick, "bloodlust") == CDM.HASTE_KEY,
    "found by the name of any source")
Search(pick, "")
Check(Page.Identity(CDM.HASTE_KEY) == "Bloodlust (any source)", "the page names the entry, not a spell number")
writes = historyWrites
Fire(Row(pick, CDM.HASTE_KEY), "OnClick")
Check(historyWrites == writes + 1 and Page.WhereIs(CDM.HASTE_KEY) == "buf" and Keys("buf"):find(CDM.HASTE_KEY, 1, true),
    "one pick adds it to the buff bar")
Fire(Row(pick, CDM.HASTE_KEY), "OnClick")
Check(historyWrites == writes + 1, "picking it again writes nothing")
-- A client that knows none of the sources (WoW Forever) has no row.
for id in pairs(sources) do SPELLS[id] = nil end
Page.RebuildPicker()
Check(not Row(pick, CDM.HASTE_KEY), "no source known: no row")
Config().listsData = assert(CDM.Codec.EncodeLists(CDM.CleanLists(nil)))
S.CooldownManagerGroupKeys = nil
picker.set("ess")
Page.RebuildPicker()
Check(Rows(pick)[1].item.text == "Blizzard cooldowns", "without the runtime's groups the picker is as before")
pick:Hide()

-- A click in the pooled popover splits the icon out as one reversible edit.
do (function()
    local cfg, old = Config(), {}
    for key in pairs(Suite.SuiteCatalog[ID].rules) do old[key] = cfg[key] end
    for i = 1, 6 do cfg["c" .. i .. "_on"], cfg["c" .. i .. "_name"] = false, "" end
    cfg.c1_on, cfg.c1_x, cfg.c1_y = true, 0, 0
    cfg.c2_shareContents = true -- stale flag on an otherwise unused destination
    cfg.ess_size, cfg.ess_followCursor, cfg.ess_overflow = 51, true, CDM.OVERFLOW.OFF + CDM.SLOT_INDEX.uti
    cfg.listsData = assert(CDM.Codec.EncodeLists({ specs = { [62] = { ess = { "b1", "b2", "b3" } }, [63] = { ess = { "b2" } } } }))
    cfg.spellsData = assert(CDM.Codec.EncodeSpells({ e = { b2 = { readyGlow = true } }, s = { [62] = { b2 = { showGCD = false } } } }))
    Page.Select("ess")
    M.RequestRefresh()
    local function Open()
        local tile = assert(grid.byKey.b2)
        assert(Page.TogglePopover(tile))
        local pop = Page.popover
        assert(pop.detach and pop.detach:IsShown(), "the spell popover has no direct Detach action")
        return pop
    end
    local pop = Open()
    local original, choices, previous = cfg.listsData, cfg.spellsData, historyWrites
    combat = true
    Fire(pop.detach, "OnClick")
    combat = false
    Check(historyWrites == previous and pop.shown and not cfg.c2_on, "detach changed a bar in combat")
    local recording, flush, flushed = Suite.ProfileVariants.IsRecording, Page.FlushPopoverInputs, false
    Suite.ProfileVariants.IsRecording = function() return true end
    Page.FlushPopoverInputs = function() flushed = true return true end
    Fire(pop.detach, "OnClick")
    Suite.ProfileVariants.IsRecording, Page.FlushPopoverInputs = recording, flush
    Check(not flushed and historyWrites == previous and pop.shown and not cfg.c2_on and cfg.listsData == original,
        "recording a variant must refuse detach before any list, layout or input write")
    local encode = MSUF_EncodeCompactTable
    MSUF_EncodeCompactTable = function() return nil end
    Fire(pop.detach, "OnClick")
    MSUF_EncodeCompactTable = encode
    Check(historyWrites == previous and pop.shown and not cfg.c2_on and cfg.listsData == original, "a failed encode left a new bar")
    Fire(pop.detach, "OnClick")
    Check(historyWrites == previous + 1 and not pop.shown and Page.selected == "c2" and Page.undo, "one click must select the new bar with Undo")
    Check(cfg.c2_shareContents == false, "an unused slot's stale sharing flag masked the new specialization list")
    Check(cfg.c2_on and cfg.c2_kind == 1 and cfg.c2_size == 51 and cfg.c2_anchor == CDM.ANCHOR.FREE and cfg.c2_y ~= cfg.c1_y
        and not cfg.c2_followCursor and cfg.c2_overflow == CDM.OVERFLOW.OFF, "the detached icon needs its own free position and the source look")
    Check(Keys("ess") == "b1,b3" and Keys("c2") == "b2" and cfg.spellsData == choices and Lists().specs[63].ess[1] == "b2",
        "detach lost overrides, changed another spec, duplicated the entry or changed its neighbors")
    Page.RunUndo()
    Check(cfg.c2_shareContents == true, "Undo lost the destination's original sharing flag")
    Check(historyWrites == previous + 2 and cfg.listsData == original and cfg.spellsData == choices and Page.selected == "ess"
        and not cfg.c2_on and cfg.c2_name == "" and cfg.c2_size == old.c2_size, "Undo did not put the icon and the bar slot back")
    cfg.c2_name = "Parked"
    for i = 3, 6 do cfg["c" .. i .. "_on"] = true end
    pop = Open()
    Fire(pop.detach, "OnClick")
    Check(historyWrites == previous + 2 and pop.shown and cfg.c2_name == "Parked" and not cfg.c2_on and cfg.listsData == original,
        "detach silently overwrote a disabled named bar")
    cfg.c2_on = true
    Fire(pop.detach, "OnClick")
    Check(historyWrites == previous + 2 and cfg.listsData == original and pop.shown, "the custom bar limit must be atomic")
    pop:Hide()
    for key, value in pairs(old) do cfg[key] = value end
    Page.ClearNote()
    M.RequestRefresh()
end)() end

-- A replacement list can claim an icon after it leaves the source. Neither
-- that conflict nor a full specialization map may change any stored data.
do (function()
    local cfg, old = Config(), {}
    for key in pairs(Suite.SuiteCatalog[ID].rules) do old[key] = cfg[key] end
    for i = 1, 6 do cfg["c" .. i .. "_on"], cfg["c" .. i .. "_name"] = false, "" end
    local function Refused(key, expected)
        local text, variant, previous = cfg.listsData, cfg.variantLists, historyWrites
        local moved, why = Page.DetachEntry("ess", key, key)
        Check(not moved and why == expected and historyWrites == previous and not cfg.c1_on and cfg.listsData == text
            and cfg.variantLists == variant, "detach must refuse without writing: " .. expected)
    end
    cfg.listsData = assert(CDM.Codec.EncodeLists({ specs = { [62] = { ess = { "s133", "s122" } } } }))
    for _, slot in ipairs({ "ess", "uti" }) do
        cfg.variantLists = assert(CDM.Codec.EncodeLists({ specs = { [62] = { [slot] = { "s133" } } } }))
        Refused("s133", "This bar's contents are controlled by a profile variant.")
    end
    cfg.variantLists = ""
    local maps = {}
    for i = 1, CDM.LIMITS.specs do maps[1000 + i] = { ess = { "s133" } } end
    cfg.listsData = assert(CDM.Codec.EncodeLists({ specs = maps }))
    Refused("b1", "Too many entries")
    maps[1001], maps[62] = nil, { ess = { "b1", "b2" } }
    cfg.listsData = assert(CDM.Codec.EncodeLists({ specs = maps }))
    local full = cfg.listsData
    assert(Page.DetachEntry("ess", "b1", "b1"))
    Check(Lists().specs[62].c1[1] == "b1" and Lists().specs[1002].ess[1] == "s133", "an existing spec still fits at capacity")
    Page.RunUndo()
    Check(cfg.listsData == full and not cfg.c1_on, "Undo lost an original map at the spec limit")

    local oldSpec, oldTarget, oldSpells = Page.Spec, Page.targetSpec, cfg.spellsData
    local secondary = CDM.GroupSpec(62, 2)
    Page.targetSpec, Page.Spec = secondary, function() return secondary end
    local choices = { [62] = { s133 = { tts = true } } }
    for i = 2, CDM.LIMITS.specs do choices[1000 + i] = { s122 = { tts = true } } end
    cfg.spellsData = assert(CDM.Codec.EncodeSpells({ s = choices }))
    cfg.listsData = assert(CDM.Codec.EncodeLists({ specs = { [62] = { ess = { "s133" } } } }))
    local packed = cfg.spellsData
    Refused("s133", "Too many entries")
    Check(cfg.spellsData == packed, "the first detach in a second talent group truncated another specialization")
    local routes = { [62] = "bar" }
    for i = 2, CDM.LIMITS.specs do routes[1000 + i] = "bar" end
    cfg.spellsData = ""
    cfg.listsData = assert(CDM.Codec.EncodeLists({ specs = { [62] = { ess = { "s133" } } }, autoBars = routes }))
    Refused("s133", "Too many entries")
    Page.Spec, Page.targetSpec, cfg.spellsData = oldSpec, oldTarget, oldSpells

    -- Shared first, ordinary second. The ordinary list and its hidden
    -- choice must still be there if the player later turns sharing off.
    cfg.c1_on, cfg.c1_shareContents, cfg.c2_on, cfg.c2_shareContents = true, true, true, false
    cfg.c1_kind, cfg.c2_kind = 1, 1
    cfg.c2_shareContents = true
    cfg.listsData = assert(CDM.Codec.EncodeLists({ shared = { c1 = { "s133", "s122" }, c2 = { "s133" } } }))
    local duplicate, writes = cfg.listsData, historyWrites
    local moved, why = Page.DetachEntry("c1", "s133", "Fireball")
    Check(not moved and why == "Remove the duplicate from the other shared bar first." and writes == historyWrites
        and cfg.listsData == duplicate and not cfg.c3_on, "a competing shared list must not leave the detached bar empty")
    cfg.c2_shareContents = false
    cfg.c1_kind = 2
    cfg.listsData = assert(CDM.Codec.EncodeLists({ shared = { c1 = { "s133" } }, specs = { [62] = { ess = { "s133", "s122" } } } }))
    local mixed = cfg.listsData
    assert(Page.DetachEntry("ess", "s133", "Fireball"))
    Check(Lists().shared.c1[1] == "s133" and Lists().specs[62].c3[1] == "s133", "detach changed an unrelated aura bar")
    Page.RunUndo()
    Check(cfg.listsData == mixed and not cfg.c3_on, "Undo lost an unrelated aura list")
    cfg.c1_kind = 1
    cfg.variantLists = assert(CDM.Codec.EncodeLists({ specs = { [62] = { c1 = { "s122" } } } }))
    local variant = cfg.variantLists
    cfg.listsData = assert(CDM.Codec.EncodeLists({ shared = { c1 = { "s133", "s122" } },
        specs = { [62] = { c2 = { "s133" } } }, hidden = { [62] = { s133 = true } } }))
    local original = cfg.listsData
    assert(Page.DetachEntry("c1", "s133", "Fireball"))
    local lists = Lists()
    Check(cfg.c3_shareContents and table.concat(lists.shared.c1) == "s122" and table.concat(lists.shared.c3) == "s133",
        "detach failed to transfer only the selected shared icon")
    Check(lists.specs[62] and lists.specs[62].c2[1] == "s133" and lists.hidden[62] and lists.hidden[62].s133,
        "moving a shared entry erased its underlying list or hidden choice")
    Page.RunUndo()
    Check(cfg.listsData == original and cfg.variantLists == variant and not cfg.c3_on, "Undo lost the ordinary, shared or variant list")
    for key, value in pairs(old) do cfg[key] = value end
    Page.Select("ess")
end)() end

------------------------------------------------------------------ a healthstone's two names
-- The item and Blizzard's learned record are one entry; every edit reaches it under the name the bar shows (real resolver).
do (function()
    local record = { id = 80, key = "b80", family = 1, spell = 6262, spellCategory = 1711, known = true, bar = "ext", category = 5 }
    local fill = { Known = function() return false end, KeySpell = function(id) return id end,
        BaseSpell = function(id) return (id == 296718 or id == 396718) and 196718 or id end,
        AutoBar = function() end, FamilyOf = function() return 1 end, Parse = function(key) return CDM.EntryKind(key), CDM.EntryID(key) end }
    local coldReads = 0
    local C = { EMPTY = {}, M = {}, state = { specID = 62, raidEssentials = false }, entries = {}, views = {},
        Cold = function() coldReads = coldReads + 1 end,
        Const = { KIND = CDM.KIND, FAMILY = CDM.FAMILY, OVERFLOW = CDM.OVERFLOW, CopySet = function() end,
            SPELL_CATEGORY = { HEALTHSTONE = 1711, DEMONIC_HEALTHSTONE = 2566, HEALTH_POTION = 30, COMBAT_POTION = 4 } },
        Catalog = { records = { [80] = record }, order = { 80 }, content = 1, defaultByBar = {}, byBar = {}, TAIL = {},
            ItemIcon = function() return 123 end },
        wipe = function(t) for key in pairs(t) do t[key] = nil end end,
        Ranks = { Index = function(map, _, rows, order) for _, id in ipairs(order) do map[rows[id].spell] = rows[id].key end end,
            List = function() end, Settle = function() end },
        EntryFill = fill }
    local api = { Public = Page.Public }
    for _, name in ipairs({ "Presets", "Resolve", "ResolveStages", "Exports" }) do
        assert(loadfile(root .. "/MSUF_Suite_CooldownManager/" .. name .. ".lua"))("CDM", { NS = Suite, Suite = api, CDM = C })
    end
    local bars, names = S.CooldownManagerBarEntries, S.CooldownManagerItemNames
    S.CooldownManagerItemNames = api.CooldownManagerItemNames
    S.CooldownManagerBarEntries = function(slot)
        C.lists = Lists()
        for _, info in ipairs(CDM.SLOTS) do
            C.views[info.key] = { on = true, kind = info.kind or 1, shareContents = Config()[CDM.KEYS[info.key].shareContents] }
        end
        local rows = {}
        for i, key in ipairs(C.Resolve.Keys(slot, {})) do rows[i] = { key = key, name = key, known = true, family = 1, texture = 123 } end
        return rows
    end
    local function Stored(slot, shared)
        local slots = shared and Lists().shared or Lists().specs[62] or {}
        return table.concat(slots[slot] or {}, ",")
    end
    local function Shown(slot)
        local rows = {}
        for i, row in ipairs(S.CooldownManagerBarEntries(slot)) do rows[i] = row.key end
        return table.concat(rows, ",")
    end
    local function Start(shared)
        Config().c1_kind, Config().c1_shareContents, Config().c2_kind = 1, shared, 1
        Config().listsData = ""
        for _, key in ipairs({ "s133", "i5512", "s122" }) do assert(Page.AddEntry("c1", key, 1)) end
    end
    for _, known in ipairs({ true, false }) do
        record.known, C.Catalog.content = known, C.Catalog.content + 1
        local shown, title = known and "b80" or "i5512", known and "learned: " or "unlearned: "
        for _, shared in ipairs({ false, true }) do
            Start(shared)
            Check(Stored("c1", shared) == "s133,i5512,s122" and Shown("c1") == "s133," .. shown .. ",s122", title .. "the item keeps its place: "
                .. Stored("c1", shared) .. " shows " .. Shown("c1"))
            Check(Page.MoveEntry(shown, "c1", "s133", 1) and Stored("c1", shared) == "i5512,s133,s122", title .. "reorder: " .. Stored("c1", shared))
            Check(Page.MoveEntry("s122", "c1", shown, 1) and Stored("c1", shared) == "s122,i5512,s133", title .. "drop before it: " .. Stored("c1", shared))
            local config = Config()
            local wasOn, oldName, text = config.c2_on, config.c2_name, config.listsData
            config.c2_on, config.c2_name = false, ""
            assert(Page.DetachEntry("c1", shown, shown))
            Check(Page.selected == "c2" and config.c2_shareContents == shared and Stored("c2", shared) == "i5512"
                and Shown("c2") == shown and Shown("c1") == "s122,s133", title .. "detach changed the item's identity or sharing scope")
            Page.RunUndo()
            Check(config.listsData == text and not config.c2_on, title .. "detach undo did not restore the item's exact original list")
            config.c2_on, config.c2_name = wasOn, oldName
            local before = historyWrites
            local gone, why = Page.RemoveEntry("c1", shown)
            Check(gone and historyWrites == before + 1 and Stored("c1", shared) == "s122,s133" and Shown("c1") == "s122,s133",
                title .. "the added healthstone cannot be removed: " .. tostring(why))
        end
        Start(false)
        Check(Page.MoveEntry(shown, "c2", nil, 1) and Stored("c1") == "s133,s122" and Stored("c2") == "i5512", title .. "move: " .. Stored("c2"))
    end
    local cfg, oldAliases = Config(), S.CooldownManagerSharedAliases
    local oldText, oldName, oldOn, wasShared = cfg.listsData, cfg.c2_name, cfg.c2_on, cfg.c1_shareContents
    S.CooldownManagerSharedAliases = api.CooldownManagerSharedAliases
    C.Catalog.records[81] = { id = 81, key = "b81", spell = 196718, known = true, family = 1, category = 5, bar = "uti" }
    C.Catalog.order[2], C.Catalog.content = 81, C.Catalog.content + 1
    cfg.c2_name, cfg.c2_on, cfg.c1_shareContents = "", false, true
    cfg.listsData = assert(CDM.Codec.EncodeLists({ shared = { c1 = { "s396718", "s133", "s296718", "s196718" } } }))
    local original = cfg.listsData
    Check(Shown("c1") == "s396718,s133", "native aliases should appear as one icon")
    assert(Page.DetachEntry("c1", "s396718", "Linked spell"))
    Check(Shown("c1") == "s133" and Shown("c2") == "s396718" and Stored("c2", true) == "s396718,s296718,s196718",
        "the old shared bar still owns the detached icon through a base or override alias")
    Page.RunUndo()
    Check(cfg.listsData == original, "alias detach Undo changed the original order")
    cfg.listsData, cfg.c2_name, cfg.c2_on, cfg.c1_shareContents = oldText, oldName, oldOn, wasShared
    S.CooldownManagerSharedAliases = oldAliases
    local target = { alias = { i5512 = "b80" }, records = { b80 = { key = "b80", spellCategory = 1711 } } }
    local scans = 0
    target.records.b81 = { key = "b81" }
    target.records.b82 = setmetatable({ key = "b82" }, { __index = function() scans = scans + 1 end })
    coldReads = 0
    for _, key in ipairs({ "s133", "e13", "i9999" }) do
        Check(not api.CooldownManagerItemNames(key) and not api.CooldownManagerItemNames(key, target), key .. " has no item aliases")
    end
    Check(coldReads == 0, "unrelated keys loaded a cold snapshot")
    Check(not api.CooldownManagerItemNames("b81", target), "a record without a category has no alias")
    local native = api.CooldownManagerItemNames("i5512", target)
    Check(native and native.i5512 and native.b80, "the item includes its learned record")
    local offline = api.CooldownManagerItemNames("b80", target)
    Check(offline and offline.b80 and offline.i5512 and not offline.i224464 and not api.CooldownManagerItemNames("s133", target),
        "an edited specialization pairs them by its own catalog")
    Check(scans == 0, "unrelated keys or learned consumables scanned the catalog")
    target.alias = { b80 = "i5512", b81 = "i5512" }
    target.records.b81.spellCategory = 1711
    local fallback = api.CooldownManagerItemNames("b80", target)
    Check(fallback and fallback.i5512 and fallback.b80 and fallback.b81, "the stand-in includes both unlearned records")
    S.CooldownManagerBarEntries, S.CooldownManagerItemNames = bars, names
    Config().listsData, Config().c1_shareContents = "", false
end)() end

------------------------------------------------------------------ the ready pulse rules
local function Section(id)
    for _, spec in ipairs(Page.SECTIONS) do
        if spec.id == id then return table.concat(spec.suffixes, ",") .. "," end
    end
    return ""
end
Check(Section("effects"):find("assist,kickMark,bling,readyPulse,", 1, true), "the pulse switch follows the flash among the cooldown effects")
Check(Page.Relevant("ess", "readyPulse") and Page.Relevant("c1", "readyPulse") and Page.Relevant("buf", "readyPulse")
    and Page.Relevant("bar", "readyPulse"), "all bar families can pulse")
Config().c1_kind = 2
Check(Page.Relevant("c1", "readyPulse") and not Page.Relevant("c1", "readyTrigger"), "a buff bar keeps effects without charge settings")
Config().c1_kind = 1
local rule = Suite.SuiteCatalog[ID].rules
Check(rule[CDM.KEYS.c1.readyPulse].tooltip and rule[CDM.KEYS.c1.readyPulse].tooltip:find("hidden", 1, true),
    "the switch says it pulses for a hidden bar too")
local function Why(key)
    local enabled, reason = P.RuleEnabled(ID, rule[key], Page.KeyFn, true)
    return enabled, reason
end
for _, key in ipairs({ "pulseCombat", "pulseSize", "pulseY", "pulseHold" }) do
    local enabled, reason = Why(key)
    Check(enabled == false and reason:find("Pulse ready cooldowns in the screen center", 1, true),
        key .. " is greyed while no bar pulses, with its reason: " .. tostring(reason))
end
local oldOn, oldKind = Config().c3_on, Config().c3_kind
Config().c3_readyPulse, Config().c3_on = true, false
Check(not Why("pulseSize"), "a saved pulse on a disabled bar stays inactive")
Config().c3_on, Config().c3_kind = true, 2
Check(Why("pulseSize"), "a buff bar can pulse on gain")
Config().c3_kind = 1
for _, key in ipairs({ "pulseCombat", "pulseSize", "pulseY", "pulseHold" }) do
    Check(Why(key) == true, key .. " is editable once a bar pulses")
end
Config().c3_readyPulse = false
M.RequestRefresh()
Check(Control("pulseSize").enabled == false and Control("pulseHold").enabled == false, "the General controls grey with the rule")
Config().c3_readyPulse = true
M.RequestRefresh()
Check(Control("pulseSize").enabled == true and Control("pulseCombat").enabled == true, "and wake when a bar pulses")
Config().c3_readyPulse, Config().c3_on, Config().c3_kind = false, oldOn, oldKind
M.RequestRefresh()
Check(Control("readyPulse").meta.sectionId == PAGE .. "_effects"
    and Control("pulseSize").meta.sectionId == PAGE .. "_cooldownManager_module", "the switch sits in Cooldown effects, the rest in Basics")
if #failures > 0 then error("suite_cdm_content_options_contract failed:\n  " .. table.concat(failures, "\n  ")) end
print("suite_cdm_content_options_contract: " .. checks .. " checks passed")
end)() end
]=], "-- Picker: filter, claim from another bar, keep open, custom IDs.")
