local root = assert(arg[1], "repository root required")
-- WoW Forever: the secondary talent group starts as a copy of the primary
-- one's lists, removed spells and spell choices (CDM.SeedGroup). A write into
-- a group nobody opened yet has to keep that start:
--  * the three copy actions of the menu (one entry, a bar's list, "Copy
--    items, racials and buffs to…"), with their messages and Undo line;
--  * the first edit of the group the offline editor shows, after a profile
--    change or an Undo of the step that opened it.
-- A group that was opened, or has its own list, is never copied over, and
-- Retail's specializations get the copied entries alone. The complete cooldown
-- manager runtime and the real page files work on one Suite database.
--   lua suite_cdm_copy_opens_group_contract.lua <suiteRoot>
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
local CDM = Suite.CDM
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end
-- MSUF's codec: a stored table comes back as an independent copy.
local blobs = {}
MSUF_EncodeCompactTable = function(value, prefix) blobs[#blobs + 1] = Copy(value) return prefix .. ":" .. #blobs end
MSUF_TryDecodeCompactString = function(text) return Copy(blobs[tonumber(text:match("^MSUF3:(%d+)$"))]) end

-- A mage: three specializations on Retail, one in two talent groups on
-- WoW Forever once dual specialization is learned (Blizzard_PlayerSpells
-- Camelot ClassTalentsFrame: GetNumSpecGroups() > 1).
local group, specIDs = 1, { 62, 63, 64 }
local function Count() return Suite.Client.isForever and 1 or 3 end
GetNumSpecGroups = function() return Suite.Client.isForever and 2 or 1 end
GetNumSpecializations = Count
C_SpecializationInfo.GetActiveSpecGroup = function() return group end
C_SpecializationInfo.GetNumSpecializationsForClassID = function(id) return id == 8 and Count() or 0 end
GetSpecializationInfoForClassID = function(id, index)
    if id == 8 and index <= Count() then return specIDs[index], index == 1 and "Mage" or "Mage " .. index, "", 6000 + index end
end
C_CreatureInfo = { GetClassInfo = function(id) return id == 8 and { className = "Mage", classFile = "MAGE", classID = 8 } or nil end }
C_SpellBook.IsSpellKnown = function(id) return known[id] == true end

------------------------------------------------------------------ the options page on the same Suite
if not Suite.HostBridge.Menu2 then assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", Suite) end
-- Menu2's RunWithHistory: refused in combat, one undo step for the outermost gesture.
local steps, depth = {}, 0
MSUF2 = { Widgets = {}, Theme = { colors = {}, Font = function() return {} end }, Tr = function(text) return text end,
    RegisterHistoryProvider = function() return true end, RequestRefresh = function() end,
    RunWithHistory = function(label, _, fn)
        if InCombatLockdown() then return nil end
        if depth > 0 then return fn() end
        depth = depth + 1
        local config = S.Config(ID)
        local before = { listsData = config.listsData, spellsData = config.spellsData }
        local result = fn()
        depth = depth - 1
        if config.listsData ~= before.listsData or config.spellsData ~= before.spellsData then
            steps[#steps + 1] = { label = label, before = before }
        end
        return result
    end }
local P, menu = { LoadEditors = function() return true end }, nil
local function Load(name) assert(loadfile(root .. "/MSUF_Suite_Options/" .. name .. ".lua"))("MSUF_Suite_Options", P) end
Load("Menu/Bridge")
P.historyRegistered = true
P.W.OpenDropdown = function(_, items, _, choose) menu = { items = items, choose = choose } return true end
for _, name in ipairs({ "Data", "Lists", "Target", "Bars", "Tools" }) do Load("Pages/CooldownManager/CooldownManager" .. name) end
local Page = P.CDMPage
-- The note line and the open editors are widgets of files that are not loaded here.
local note, undo
Page.Note = function(text, run) note, undo = text, run end
Page.Fail = function(text) error("the page refused: " .. tostring(text), 2) end
Page.ClearNote = function() note, undo = nil, nil end
Page.ClosePopups, Page.SetSimulate = function() end, function() end

local PRIMARY, SECONDARY = 62, CDM.GroupSpec(62, 2)
local config = S.Config(ID)
module.config, module.context, module.active = config, S.NewContext(ID), true
specIndex = 1
module:Enable()
S.states[ID].active = true
Run()
local function Settle() module:Refresh() Run() Run(1) end
local function Do(ok, reason) assert(ok, reason) Settle() end
local function Lists() return Codec.DecodeLists(config.listsData) end
local function Spells() return Codec.DecodeSpells(config.spellsData) end
local function Stored() return { listsData = config.listsData, spellsData = config.spellsData } end
local function Same(a, b) return a.listsData == b.listsData and a.spellsData == b.spellsData end

-- What the player sees in the game: the bars' entries and one spell's glow.
local function InGame()
    local out = {}
    for i, slot in ipairs({ "ess", "uti", "c1", "c2" }) do
        local keys, plan = {}, C.plans[slot]
        for j, entry in ipairs(plan and plan.entries or {}) do keys[j] = entry.key end
        out[i] = slot .. "=" .. table.concat(keys, ",")
    end
    local entry = C.entries.b11
    out[#out + 1] = "glow=" .. tostring(entry ~= nil and entry.ov.readyGlow == true)
    return table.concat(out, " ")
end
local function Activate(which)
    group = which
    assert(Fire("ACTIVE_TALENT_GROUP_CHANGED"), "the runtime does not hear the talent group")
    Run() Run(1)
    assert(C.state.specID == CDM.GroupSpec(62, which))
end
-- The saved profile again, with the primary group active and shown.
local function Restore(saved)
    Page.targetSpec, Page.spellSpecScope = nil, true
    if group ~= 1 then Activate(1) end
    assert(S.SetMany(ID, Copy(saved)))
    Settle()
    steps, note, undo = {}, nil, nil
end
local function SetUp()
    Do(S.SetMany(ID, { listsData = "", spellsData = "", c1_on = true, c2_on = true, raidEssentials = false }))
    Page.spellSpecScope = true
    Do(Page.AddEntry("c1", "i9002"))         -- a healthstone on custom bar 1
    Do(Page.AddEntry("c2", "s9001"))         -- a spell and the first trinket on custom bar 2
    Do(Page.AddEntry("c2", "e13"))
    Do(Page.MoveEntry("b14", "ess", "b11"))  -- another order on Essential
    Do(Page.RemoveEntry("uti", "b22"))       -- one of Blizzard's spells removed
    Do(Page.SetSpellField("b11", "readyGlow", true))
    Do(Page.SetSpellField("b11", "showGCD", true))
    return Stored()
end
local COPIES = {
    { "Copy to all specs", function()
        local ok, count = Page.CopyToSpecs("c1", "i9002")
        assert(ok, count)
        note = "Copied to " .. count
    end, { c1 = { "i9002" } } },
    { "Copy to other specializations", function() assert(Page.CopyListWithUndo("c2")) end, { c2 = { "s9001", "e13" } } },
    { "Copy items, racials and buffs to", function(target)
        assert(Page.BarTool("shareExtras", "c2", {}))
        menu.choose(target)
    end, { c2 = { "e13" } } },
}
local function Text(list) return list and table.concat(list, ",") or "default" end

------------------------------------------------------------------ WoW Forever
Suite.Client.isForever = true
module:Refresh() Run()
local primary = SetUp()
local own = InGame()
assert(own == "ess=b14,b11,b12 uti=b21 c1=i9002 c2=s9001,e13 glow=true", "the primary group: " .. own)
assert(not Lists().specs[SECONDARY] and not Spells().s[SECONDARY], "the secondary group was opened already")
local function Opened(title, wanted)
    Activate(2)
    local seen = InGame()
    assert(seen == (wanted or own), title .. ": the secondary group shows " .. seen)
end
Restore(primary)
Opened("nothing written before")

for _, case in ipairs(COPIES) do
    local title, run = case[1], case[2]
    Restore(primary)
    run(SECONDARY)
    assert(note:find("^Copied to 1$") or note:find("^Copied %d entries to 1 other specializations%.$")
        or note == "Added 1 entries to Mage - Secondary.", title .. " reports " .. note)
    assert(#steps == 1, title .. " is " .. #steps .. " history steps")
    local copied, back = Stored(), undo
    assert(InGame() == own, title .. " changed the primary group")
    Settle()
    Opened(title)
    -- The other way to open it: the editor's Secondary button.
    Restore(copied)
    assert(Page.SelectSpec(SECONDARY))
    local lists, spells = Lists(), Spells()
    assert(Text(lists.specs[SECONDARY].ess) == Text(lists.specs[PRIMARY].ess) and lists.hidden[SECONDARY].b22
        and spells.s[SECONDARY].b11.readyGlow, title .. ": the editor's secondary group is no copy")
    -- The entry is stored there: it stays when the primary group loses it later.
    for slot, keys in pairs(case[3]) do
        Restore(copied)
        for _, key in ipairs(keys) do Do(Page.RemoveEntry(slot, key)) end
        Activate(2)
        assert(Text(Lists().specs[SECONDARY][slot]) == Text(Codec.DecodeLists(primary.listsData).specs[PRIMARY][slot]),
            title .. ": the secondary group lost the copied entry with the primary one")
    end
    -- The Undo line takes the whole copy back, and the group still starts as one.
    if back then
        Restore(primary)
        S.ModuleState(ID).edited = { listsData = true }
        run(SECONDARY)
        assert(P.Edited(ID, "spellsData"), title .. ": missing spell edit mark")
        assert(undo() and Same(Stored(), primary), title .. ": Undo left something of the copy behind")
        assert(P.Edited(ID, "listsData") and not P.Edited(ID, "spellsData"), title .. ": Undo changed edit marks")
        Settle()
        Opened(title .. " and Undo")
    end
end

-- A group that was opened keeps its own data, emptied or not: it gets the entry alone.
Restore(primary)
Activate(2)
for _, key in ipairs({ "s9001", "e13", "i9002" }) do Do(Page.RemoveEntry(key == "i9002" and "c1" or "c2", key)) end
Do(Page.ClearList("ess"))
Do(Page.RestoreHidden())
Do(Page.ResetSpell("b11"))
local emptied = Stored()
assert(not Lists().specs[SECONDARY] and InGame() == "ess=b11,b12,b14,b71 uti=b21,b22 c1= c2= glow=false", "emptied: " .. InGame())
Restore(emptied)
for _, case in ipairs(COPIES) do
    Restore(emptied)
    case[2](SECONDARY)
    local slots = Lists().specs[SECONDARY]
    for slot, keys in pairs(case[3]) do
        assert(Text(slots[slot]) == Text(keys), case[1] .. ": the emptied group got " .. Text(slots[slot]))
        slots[slot] = nil
    end
    assert(next(slots) == nil and not Lists().hidden[SECONDARY] and config.spellsData == emptied.spellsData,
        case[1] .. " copied the primary group over an opened one")
    -- A second time there is nothing to add, and nothing is written.
    local before, count = Stored(), #steps
    case[2](SECONDARY)
    assert(Same(Stored(), before) and #steps == count, case[1] .. " wrote without a change")
    assert(note == "Copied to 0" or note == "Your other specializations have them already."
        or note == "All entries are already there.", case[1] .. " reports " .. note)
end
-- An older save's own list without the mark of an opened group.
do
    local lists = Codec.DecodeLists(primary.listsData)
    lists.specs[SECONDARY] = { ess = { "b12", "b11" }, c2 = { "e13" } }
    local older = { listsData = assert(Codec.EncodeLists(lists)), spellsData = primary.spellsData }
    Restore(older)
    COPIES[3][2](SECONDARY)
    assert(note == "All entries are already there." and Same(Stored(), older), "an older save's entry was copied again: " .. note)
    COPIES[1][2]()
    Activate(2)
    local slots = Lists().specs[SECONDARY]
    assert(note == "Copied to 1" and Text(slots.ess) == "b12,b11" and Text(slots.c1) == "i9002" and Text(slots.c2) == "e13",
        "an older save's own lists were copied over")
end

------------------------------------------------------------------ the first edit of the group the offline editor shows
local EDITS = {
    { "a spell choice", function() return Page.SetSpellField("b12", "readyGlow", true) end, own },
    { "a choice the copy has already", function() return Page.SetSpellField("b11", "readyGlow", true) end, own },
    { "a reset spell", function() return Page.ResetSpell("b11") end, (own:gsub("glow=true", "glow=false")) },
    { "cleared choices", function() return Page.ClearSpellFields("b11", { "readyGlow", "showGCD" }) end, (own:gsub("glow=true", "glow=false")) },
    { "an added entry", function() return Page.AddEntry("c1", "i7777") end, (own:gsub("c1=i9002", "c1=i9002,i7777")) },
    { "another order", function() return Page.MoveEntry("e13", "c2", "s9001") end, (own:gsub("s9001,e13", "e13,s9001")) },
    { "a removed entry", function() return Page.RemoveEntry("c1", "i9002") end, (own:gsub("c1=i9002", "c1=")) },
}
-- Another profile became active while Secondary stays selected (only Page.SelectSpec changes the target).
local function SwitchProfile()
    Restore(primary)
    assert(Page.SelectSpec(SECONDARY))
    local other = Copy(config)
    other.listsData, other.spellsData = primary.listsData, primary.spellsData
    Suite.DB.suite.modules[ID] = other
    config = S.Config(ID)
    module.config = config
    Settle()
end
-- Undo of the step that opened the group: Menu2 restores the values before it.
local function UndoOpening()
    Restore(primary)
    assert(Page.SelectSpec(SECONDARY) and #steps == 1 and Lists().specs[SECONDARY], "the group did not open")
    assert(S.SetMany(ID, steps[1].before))
    Settle()
end
for title, arrive in pairs({ ["after a profile change"] = SwitchProfile, ["after Undo"] = UndoOpening }) do
    for _, edit in ipairs(EDITS) do
        local name = edit[1] .. " " .. title
        arrive()
        assert(Page.Spec() == SECONDARY and Page.ForeignSpec() and Same(Stored(), primary), name .. ": wrong start")
        steps = {}
        assert(Page.OwnSpellFields("b11") and Page.SpellField("b11", "readyGlow") == true, name .. ": reset disabled")
        assert(Page.HasList("c1") and Page.HiddenCount() == 1, name .. ": list actions disabled")
        Do(edit[2]())
        assert(#steps == 1, name .. " is " .. #steps .. " history steps")
        local kept = Lists()
        assert(Text(kept.specs[PRIMARY].ess) == Text(Codec.DecodeLists(primary.listsData).specs[PRIMARY].ess), name .. " changed the primary group")
        Opened(name, edit[3])
    end
    arrive()
    local ok, copied = Page.CopyListToSpecs("c1")
    assert(ok and copied == 0 and Same(Stored(), primary), "an inherited bar already exists on Primary")
    local confirm = P.Confirm
    P.Confirm = function(_, _, accept) accept() end
    Page.ApplyLook("ess", "b11")
    P.Confirm = confirm
    assert(Lists().specs[SECONDARY] and Lists().hidden[SECONDARY].b22 and Spells().s[SECONDARY].b11.readyGlow
        and Spells().s[SECONDARY].b12.showGCD, "applying a look lost the inherited group")
    assert(undo() and Same(Stored(), primary), "Undo of the look left the group open")
    -- The Undo line of a removed entry takes the opening back with it.
    arrive()
    assert(Page.RemoveWithUndo("c1", "i9002", "Healthstone") and undo() and Same(Stored(), primary),
        "Undo of the first edit left something behind")
    -- Nothing to change writes nothing; a shared choice is not the group's own.
    arrive()
    steps = {}
    assert(Page.MoveEntry("s9001", "c2", "e13") and Page.ResetSpell("b14") and #steps == 0 and Same(Stored(), primary),
        "an edit without a change opened the group")
    Page.spellSpecScope = false
    Do(Page.SetSpellField("b14", "showGCD", true))
    assert(config.listsData == primary.listsData and not Spells().s[SECONDARY], "a shared choice opened the group")
    Page.spellSpecScope = true
    Opened("a shared choice " .. title)
end

-- The group active in the game shows its own bars, not the copy: an edit there
-- changes what the player sees and nothing else.
Restore({ listsData = "", spellsData = "" })
Activate(2)
local bare = InGame()
assert(S.SetMany(ID, Copy(primary)))
Settle()
assert(InGame() == bare, "the active group was replaced")
Do(Page.AddEntry("c1", "i7777"))
assert(InGame() == (bare:gsub("c1=", "c1=i7777")), "an edit replaced the bars of the active group: " .. InGame())

------------------------------------------------------------------ Retail: plain specializations
Restore(primary)
Suite.Client.isForever = false
module:Refresh() Run()
primary = SetUp()
for _, case in ipairs(COPIES) do
    Restore(primary)
    case[2](63)
    local lists = Lists()
    assert(note == "Copied to 2" or note == "Copied 4 entries to 2 other specializations."
        or note == "Added 1 entries to Mage 2.", "Retail: " .. case[1] .. " reports " .. note)
    for slot, keys in pairs(case[3]) do assert(Text(lists.specs[63][slot]) == Text(keys), "Retail: " .. case[1] .. " missed the entries") end
    assert(not lists.specs[63].ess and not lists.hidden[63] and config.spellsData == primary.spellsData and #steps == 1,
        "Retail: " .. case[1] .. " copied more than its entries")
    for spec in pairs(lists.specs) do assert(spec < CDM.SECONDARY_SPEC, "Retail: " .. case[1] .. " wrote a talent group") end
end
-- Editing a variant's replacement bar changes only the underlying profile.
for _, spec in ipairs({ 63, PRIMARY }) do
    local function Utility(keys)
        return assert(Codec.EncodeLists({ specs = { [spec] = { uti = keys } }, replace = { [spec] = { uti = true } } }))
    end
    local base = Utility({ "s101", "s102" })
    Do(S.SetMany(ID, { listsData = base, variantLists = Utility({ "s103" }), raidEssentials = false }))
    assert(Page.SelectSpec(spec))
    local function Visible()
        local keys = {}
        for i, row in ipairs(Page.Entries("uti")) do keys[i] = row.key end
        return Text(keys)
    end
    assert(Visible() == "s103", "missing replacement before edit")
    Do(Page.WithUndo("Add", { "listsData" }, function() return Page.AddEntry("uti", "s104") end))
    assert(Text(Lists().specs[spec].uti) == "s101,s102,s104" and Visible() == "s103",
        "editing a replacement saved variant-only entries for " .. spec)
    assert(undo() and config.listsData == base, "undo failed to restore the base list")
    Settle()
    Do(Page.AddGroup("uti", { "s104", "s9001" }))
    Do(Page.MoveEntry("s9001", "uti", "s101"))
    Do(S.SetMany(ID, { variantLists = "" }))
    assert(Visible() == "s9001,s101,s102,s104", "group or move persisted variant entries for " .. spec)
end
-- A Utility replacement must not materialize unavailable items on the active Extras bar.
do
    assert(Page.SelectSpec(nil) and Page.Spec() == PRIMARY)
    local variant = assert(Codec.EncodeLists({ specs = { [PRIMARY] = { uti = { "s103" } } } }))
    local function Add(overlay, entries)
        local base = entries and assert(Codec.EncodeLists({ specs = { [PRIMARY] = { ext = entries } } })) or ""
        Do(S.SetMany(ID, { listsData = base, spellsData = "", variantLists = overlay, raidEssentials = false }))
        Do(Page.AddEntry("ext", "s9001"))
        return Text(Lists().specs[PRIMARY].ext)
    end
    local plain = Add("")
    assert(plain == "b51,b52,s9001" and Add(variant) == plain, "a Utility variant saved unavailable default items")
    local saved = { "b51", "b52", "i7788" }
    assert(Add("", saved) == Text(saved) .. ",s9001" and Add(variant, saved) == Text(saved) .. ",s9001",
        "an explicit item without an icon did not survive the edit")
    for i = 4, CDM.LIMITS.entries - 1 do saved[i] = "s" .. (300000 + i) end
    local full = Add("", saved)
    assert(full == Text(saved) .. ",s9001" and Add(variant, saved) == full, "unavailable entries changed order or occupied the final place")
    local icon = C_Item.GetItemIconByID
    C_Item.GetItemIconByID = function(id) return icon(id) or 538745 end
    local available = Add("")
    assert(available ~= plain and Add(variant) == available, "available default items changed under a Utility variant")
    C_Item.GetItemIconByID = icon
end
-- Compare the active resolver with its editing view while a catalog entry is absent.
do
    local function Keys(slot, mode)
        local keys = {}
        for i, row in ipairs(Page.Entries(slot, mode)) do keys[i] = row.key end
        return Text(keys)
    end
    local function CatalogWith(utility)
        specIndex = 2
        assert(Fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED"))
        Run(2)
        sets[1], specIndex = utility, 1
        assert(Fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED"))
        Run(2)
    end
    local base = assert(Codec.EncodeLists({ specs = { [PRIMARY] = {
        c2 = { "s101", "i7788", "b22", "s102", "s999880" }, buf = { "a999999", "a101" }, ess = { "b71" },
    } }, replace = { [PRIMARY] = { buf = true } } }))
    local utility = sets[1]
    Do(S.SetMany(ID, { listsData = base, variantLists = "", raidEssentials = false }))
    assert(Page.SelectSpec(nil) and Keys("c2") == "s101,b22,s102")
    CatalogWith({ 21 })
    assert(not C.Catalog.records[22] and infos[22] and Keys("c2") == "s101,s102")
    local function OffersExtras(slot)
        local offered = false
        Page.BarTools(slot, 0, function(_, action)
            if action == "shareExtras" then offered = true end
            return {}
        end)
        return offered
    end
    local expected = {}
    for _, def in ipairs(CDM.SLOTS) do expected[def.key] = Keys(def.key) end
    assert(expected.ess:find("b71") and not OffersExtras("ess"), "unexpected native trinket control")
    local variant = assert(Codec.EncodeLists({ specs = { [PRIMARY] = { uti = { "s103", "e14" } } } }))
    Do(S.SetMany(ID, { variantLists = variant }))
    local homes, live = C.Resolve.slotHome, C.lists
    assert(homes[14] == "uti")
    for _, def in ipairs(CDM.SLOTS) do
        assert(Keys(def.key, "base") == expected[def.key], "variant changed active base rows on " .. def.key)
        assert(C.lists == live and C.Resolve.slotHome == homes and homes[14] == "uti", "base read replaced live equipment claims")
    end
    assert(not OffersExtras("ess"), "variant made a native trinket a portable slot")
    assert(Page.BarTool("shareExtras", "buf", {}))
    menu.choose(63)
    assert(Text(Lists().specs[63].buf) == "a101", "copied an unresolved aura")
    Do(Page.AddEntry("c2", "s9001"))
    assert(Text(Lists().specs[PRIMARY].c2) == "s101,s102,i7788,b22,s999880,s9001", "missing entries changed order")
    Do(S.SetMany(ID, { variantLists = "" }))
    CatalogWith(utility)
    assert(Keys("c2") == "s101,s102,b22,s9001", "returning catalog entry changed order")
end
-- Copy portable entries from the profile, even when the variant shows another trinket.
Restore(primary)
Do(S.SetMany(ID, { variantLists = assert(Codec.EncodeLists({ specs = { [PRIMARY] = { c2 = { "e14" } } } })) }))
assert(Page.BarTool("shareExtras", "c2", {}))
menu.choose(63)
assert(Text(Lists().specs[63].c2) == "e13", "copying extras saved the variant trinket")
Do(S.SetMany(ID, { variantLists = "" }))
-- A later spell choice does not block the Undo of a list change.
Restore(primary)
assert(Page.CopyListWithUndo("c2"))
local back = undo
Do(Page.SetSpellField("b12", "readyGlow", true))
local chosen = config.spellsData
assert(back() and config.listsData == primary.listsData and config.spellsData == chosen, "Retail: the Undo of a copy was refused: " .. tostring(note))
assert(#dispatch.errors == 0, tostring(dispatch.errors[1]))
end)() end
]=], "------------------------------------------------------------------ loaded, never enabled: cold snapshot")
print("cooldown manager copy into an unopened talent group contract: ok")
