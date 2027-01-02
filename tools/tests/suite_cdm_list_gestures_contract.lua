-- What a gesture on the Cooldown Manager's Spells list reports is what the bars show afterwards. Real runtime
-- (suite_cooldown_manager_contract.lua's world, a Mage) and the real page files on one database, on both clients.
local root = assert(arg[1], "suite root required")
local support = dofile(root .. "/tools/tests/suite_bh3_state_support.lua")

local CHECKS = [=[
do (function()
    local CDM = Suite.CDM
    for _, keys in pairs(CDM.KEYS) do keys.workProbe = nil end
    local function Copy(value)
        if type(value) ~= "table" then return value end
        local out = {}
        for key, item in pairs(value) do out[key] = Copy(item) end
        return out
    end
    local blobs = {}
    MSUF_EncodeCompactTable = function(value, prefix) blobs[#blobs + 1] = Copy(value) return prefix .. ":" .. #blobs end
    MSUF_TryDecodeCompactString = function(text) return Copy(blobs[tonumber(text:match("^MSUF3:(%d+)$"))]) end
    MSUF2 = { Widgets = {}, Theme = { colors = {} }, Tr = function(text) return text end, RequestRefresh = function() end,
        RegisterHistoryProvider = function() return true end, RunWithHistory = function(_, _, callback) return callback() end }
    if not Suite.HostBridge.Menu2 then assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", Suite) end
    local P = { LoadEditors = function() return true end }
    local function Load(name) assert(loadfile(root .. "/MSUF_Suite_Options/" .. name .. ".lua"))("MSUF_Suite_Options", P) end
    Load("Menu/Bridge")
    P.historyRegistered = true
    for _, name in ipairs({ "Data", "Lists", "Bars", "Tools" }) do Load("Pages/CooldownManager/CooldownManager" .. name) end
    local Page = P.CDMPage
    -- CooldownManagerTarget.lua is not loaded: the page edits the player's own specialization.
    Page.TargetContext, Page.ForeignSpec = function() end, function() return false end
    Page.Note, Page.ClearNote, Page.ClosePopups, Page.CommitFocus = function() end, function() end, function() end, function() end
    Page.Fail = function(text) error("the page refused: " .. tostring(text), 2) end

    -- Fire Mage. The guide's own procs of this specialization have names, so the Buffs bar shows them.
    for _, id in ipairs({ 133, 383637, 468655, 1244092 }) do names[id] = "Spell " .. id end
    infos[42] = nil
    Info(42, 402, 3, { selfAura = true, hasAura = true })
    sets[3], names[402] = { 41, 42 }, "Second buff bar"
    local config, spec = S.Config(ID), nil
    specIndex, module.config, module.context, module.active = 1, config, S.NewContext(ID), true
    module:Enable()
    S.states[ID].active = true
    Run()
    specIndex = 2
    config.raidEssentials = true
    Fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
    local function Settle() module:Refresh() Run() Run(1) end
    Settle()
    spec = assert(Page.Spec())
    local function Set(values) assert(S.SetMany(ID, values)) Settle() end
    local function Store(lists) Set({ listsData = lists and assert(Codec.EncodeLists(lists)) or "" }) end
    -- The bar in the game; the page must list the same.
    local function Bar(slot)
        local game, page = {}, {}
        for i, entry in ipairs(C.plans[slot] and C.plans[slot].entries or {}) do game[i] = entry.key end
        for i, row in ipairs(Page.Entries(slot) or {}) do if row.known then page[#page + 1] = row.key end end
        assert(table.concat(game, " ") == table.concat(page, " "), slot .. ": the page and the game disagree")
        return table.concat(game, " ")
    end
    local function Has(slot, key) return (" " .. Bar(slot) .. " "):find(" " .. key .. " ", 1, true) ~= nil end
    local function Remove(slot, key, label)
        assert(Has(slot, key), label .. ": fixture, " .. key .. " is not on " .. Bar(slot))
        local ok, reason = Page.RemoveEntry(slot, key)
        Settle()
        assert(ok, label .. ": " .. key .. " cannot be removed: " .. tostring(reason))
        assert(not Has(slot, key), label .. ": removed " .. key .. " is still on the bar")
    end
--CASES
end)() end
]=]

local CASES = {}
-- The Suite's own procs on the Buffs bar are defaults like Blizzard's buffs, whether the bar has no list, one on top of
-- the defaults ("Copy to all specializations") or one that the removal empties.
CASES[#CASES + 1] = [=[
    if not Suite.Client.isForever then
        for _, lists in ipairs({ false, { buf = { "a1244092", "a133", inherit = true } }, { buf = { "a1244092" } } }) do
            Store(lists and { v = 1, specs = { [spec] = lists } } or nil)
            local label = lists and (lists.buf.inherit and "inheriting list" or "last entry of a list") or "no list"
            Remove("buf", "a1244092", label)
            assert(Has("buf", "a383637") and Has("buf", "b31"), label .. ": the other defaults left: " .. Bar("buf"))
            assert(Page.AddEntry("buf", "a1244092", CDM.FAMILY.AURA))
            Settle()
            assert(Has("buf", "a1244092"), label .. ": a removed proc cannot be added again")
        end
        -- A list of the player's own is complete: a removal only leaves it.
        Store({ v = 1, specs = { [spec] = { buf = { "a133", "a1244092" } } } })
        Remove("buf", "a133", "own list")
        assert(Page.HiddenCount() == 0, "an entry the player added counts as a removed default")
        Store()
    end
]=]
-- "Add new Blizzard buff bars here" fills a bar without listing its entries. One the player removes stays away, also when
-- the bar's own list held it; a Blizzard buff of another row still goes back to its own bar.
CASES[#CASES + 1] = [=[
    Set({ c1_on = true, c1_kind = CDM.KIND.AURA_BAR, bar_on = false })
    assert(Page.BarTool("autoBuffs", "c1", {}))
    Settle()
    assert(Bar("c1") == "b41 b42", "fixture: the bar collects " .. Bar("c1"))
    Remove("c1", "b41", "collected")
    assert(Page.AddEntry("c1", "b31", CDM.FAMILY.AURA))
    Settle()
    assert(Has("c1", "b42") and Has("c1", "b31") and not Has("buf", "b31"), "fixture: the bar's own list " .. Bar("c1"))
    Remove("c1", "b42", "collected and listed")
    Remove("c1", "b31", "another row's buff")
    assert(Has("buf", "b31"), "a listed buff did not go back to its own bar")
    assert(Page.RestoreHidden())
    Settle()
    assert(Bar("c1") == "b41 b42", "the removed buff bars cannot be shown again: " .. Bar("c1"))
    -- The same while another specialization is active: the page reads the offline editor (CooldownManagerTarget.lua).
    local entries, catalog, foreign, target = Page.Entries, Page.Catalog, Page.ForeignSpec, Page.TargetContext
    local function Context() return assert(S.CooldownManagerEditorContext(spec, 8)) end
    local function Keys(slot)
        local keys = {}
        for i, row in ipairs(Context().bars[slot]) do keys[i] = row.key end
        return table.concat(keys, " ")
    end
    Page.ForeignSpec, Page.TargetContext = function() return true end, Context
    Page.Entries = function(slot) return Context().bars[slot] end
    Page.Catalog = function(family)
        local rows, context = {}, Context()
        for _, key in ipairs(context.order) do
            if context.records[key].family == family then rows[#rows + 1] = context.records[key] end
        end
        return rows
    end
    assert(Page.RemoveEntry("c1", "b41"), "another specialization: a collected buff bar cannot be removed")
    assert(Keys("c1") == "b42", "another specialization: the removed buff bar is still there: " .. Keys("c1"))
    assert(Page.AddEntry("c1", "b31", CDM.FAMILY.AURA) and Page.RemoveEntry("c1", "b42") and Page.RemoveEntry("c1", "b31"))
    assert(Keys("c1") == "" and (" " .. Keys("buf") .. " "):find(" b31 ", 1, true),
        "another specialization: the listed ones are wrong: " .. Keys("c1") .. ", Buffs " .. Keys("buf"))
    Page.Entries, Page.Catalog, Page.ForeignSpec, Page.TargetContext = entries, catalog, foreign, target
    Set({ listsData = "", c1_on = false, bar_on = true })
]=]
-- An import leaves out what the player's own bars hold: only lists in effect hold something. Sharing sets a bar's own list
-- aside and a bar of buffs shows no cooldowns, so their spells are on Essential and stay there.
CASES[#CASES + 1] = [=[
    for _, raid in ipairs({ true, false }) do
        for _, aside in ipairs({ false, { c1_shareContents = true }, { c1_kind = CDM.KIND.AURA_ICON } }) do
            Set({ listsData = "", raidEssentials = raid, c1_on = true, c1_kind = CDM.KIND.COOLDOWN, c1_shareContents = false })
            assert(Page.MoveEntry("b11", "c1", nil, CDM.FAMILY.COOLDOWN))
            Settle()
            assert(Bar("c1") == "b11", "fixture: the moved spell is on " .. tostring(C.entries.b11 and C.entries.b11.slot))
            if aside then Set(aside) end
            local home = aside and "ess" or "c1"
            assert(Has(home, "b11"), "fixture: the spell did not go to " .. home)
            assert(Page.ImportBlizzard(aside and aside.c1_kind and assert(S.CooldownManagerBlizzardSnapshot())))
            Settle()
            assert(Has(home, "b11"), "the import took a spell off every bar, it was on " .. home)
        end
    end
    Set({ listsData = "", raidEssentials = true, c1_on = false, c1_kind = CDM.KIND.COOLDOWN, c1_shareContents = false })
]=]
-- The bar that collects Blizzard's buff bars gets what the built-in Buff bars would show by default, whether that one is on
-- and the spec defaults fill it or not. Entries of a list keep their place. The editor of another specialization agrees.
CASES[#CASES + 1] = [=[
    -- The guide shows b32, one of Blizzard's buff icons, as a bar.
    local guide = C.GuideProfiles[CDM.BaseSpec(spec)]
    guide.moves = guide.moves or {}
    local function Guide(category)
        guide.moves[32] = category
        for _, known in ipairs({ false, true }) do
            infos[32].isKnown = known
            Fire("SPELLS_CHANGED")
            Settle()
        end
    end
    Guide(3)
    local function Collected(label, c1, bar)
        Settle()
        assert(Bar("c1") == c1 and Bar("bar") == bar, label .. ": collected " .. Bar("c1") .. ", Buff bars " .. Bar("bar"))
        local editor = assert(S.CooldownManagerEditorContext(spec, 8)).bars
        for _, slot in ipairs({ "c1", "bar", "buf" }) do
            local keys = {}
            for i, row in ipairs(editor[slot]) do keys[i] = row.key end
            assert(table.concat(keys, " ") == Bar(slot), label .. ": the editor shows " .. table.concat(keys, " ") .. " on " .. slot)
        end
    end
    for _, raid in ipairs({ true, false }) do
        local all = raid and "b32 b41 b42" or "b41 b42"
        local where = raid and ", spec defaults" or ", Blizzard's layout"
        Set({ listsData = "", raidEssentials = raid, bar_on = true, c1_on = true, c1_kind = CDM.KIND.AURA_BAR })
        Collected("before" .. where, "", all)
        assert(Page.BarTool("autoBuffs", "c1", {}))
        Collected("on" .. where, all, "")
        Set({ bar_on = false })
        Collected("Buff bars off" .. where, all, "")
        Set({ bar_on = true })
        Info(43, 403, 3, { selfAura = true, hasAura = true })
        sets[3], names[403] = { 41, 42, 43 }, "Third buff bar"
        Fire("SPELLS_CHANGED")
        Collected("learned later" .. where, raid and "b32 b41 b42 b43" or "b41 b42 b43", "")
        infos[43], sets[3] = nil, { 41, 42 }
        Fire("SPELLS_CHANGED")
        assert(Page.MoveEntry("b42", "bar", nil, CDM.FAMILY.AURA))
        Collected("placed by hand" .. where, raid and "b32 b41" or "b41", "b42")
        assert(Page.AddEntry("c1", "a133", CDM.FAMILY.AURA))
        Settle()
        for key in all:gmatch("%S+") do if key ~= "b42" then Remove("c1", key, "collected default" .. where) end end
        assert(Bar("c1") == "a133" and Bar("bar") == "b42", "the removed buff bars moved" .. where)
        assert(Page.BarTool("autoBuffs", "c1", {}) and Page.RestoreHidden())
        Settle()
        assert(Bar("c1") == "a133", "the bar still collects" .. where)
    end
    Guide(nil)
    Set({ listsData = "", raidEssentials = true, c1_on = false, c1_kind = CDM.KIND.COOLDOWN })
]=]

-- A default need not have an explicit source list. The runtime and offline
-- editor must both yield it to the new bar without changing the preset.
CASES[#CASES + 1] = [=[
    for _, fixture in ipairs({ { "ess", "b11", CDM.KIND.COOLDOWN }, { "buf", "b31", CDM.KIND.AURA_ICON } }) do
        local from, key, kind = unpack(fixture)
        Set({ listsData = "", c1_on = false, c1_name = "", raidEssentials = false })
        assert(Has(from, key), "fixture: missing " .. key .. " from " .. Bar(from))
        Page.selected = from
        assert(Page.DetachEntry(from, key, key))
        Settle()
        assert(config.c1_kind == kind and Bar("c1") == key and not Has(from, key), "detached default stayed on its old bar or vanished")
        local editor = assert(S.CooldownManagerEditorContext(spec, 8)).bars
        assert(#editor.c1 == 1 and editor.c1[1].key == key, "offline editor lost the detached icon")
        for _, row in ipairs(editor[from]) do assert(row.key ~= key, "offline editor duplicated a detached default") end
        local slots = Codec.DecodeLists(config.listsData).specs[spec]
        assert(not slots[from], "detach froze the source defaults")
    end
]=]

-- A duplicate is an entry of its own with the same spell: options, lists, the offline editor, a specialization change,
-- a Blizzard import and a removal keep the two apart.
CASES[#CASES + 1] = [=[
    known[133] = true
    Fire("SPELLS_CHANGED")
    for _, fixture in ipairs({ { "ess", "b11" }, { "buf", "b31" }, { "ess", "s133" } }) do
        local slot, key = unpack(fixture)
        local copy = key:sub(1, 1) .. "0" .. key:sub(2)
        Set({ listsData = "", spellsData = "", raidEssentials = false })
        Page.selected = slot
        if not Has(slot, key) then assert(Page.AddEntry(slot, key)) Settle() end
        assert(Page.SetSpellField(key, "glowStyle", 2))
        assert(Page.DuplicateEntry(slot, key))
        Settle()
        local function Pair(first, second) return (" " .. Bar(slot) .. " "):find(" " .. first .. " " .. second .. " ", 1, true) ~= nil end
        assert(Pair(key, copy), "the duplicate is not beside its original: " .. Bar(slot))
        local one, two = C.entries[key], C.entries[copy]
        assert(one ~= two and one.id == two.id and one.spell == two.spell and one.src == two.src and one.texture == two.texture,
            copy .. " is another spell")
        assert(Page.SetSpellField(copy, "glowStyle", 3))
        Settle()
        assert(Page.SpellField(key, "glowStyle") == 2 and two.ov.glowStyle == 3 and one.ov.glowStyle == 2, "the duplicate shares its options")
        local editor = {}
        for i, row in ipairs(assert(S.CooldownManagerEditorContext(spec, 8)).bars[slot]) do editor[i] = row.key end
        assert((" " .. table.concat(editor, " ") .. " "):find(" " .. key .. " " .. copy .. " ", 1, true),
            "the offline editor shows " .. table.concat(editor, " "))
        -- Saved, loaded and encoded again.
        local lists = Codec.DecodeLists(config.listsData)
        Store(lists)
        assert(Pair(key, copy), "the duplicate did not survive saving")
        -- Another specialization neither shows it nor reuses its name.
        specIndex = 1
        Fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
        Settle()
        assert(Page.Spec() ~= spec and not Has(slot, copy), "the duplicate follows into another specialization")
        if slot == "ess" then
            assert(Page.AddEntry(slot, "s133") and Page.DuplicateEntry(slot, "s133"))
            Settle()
            assert(Has(slot, key == "s133" and "s00133" or "s0133"), "a duplicate elsewhere takes its own name: " .. Bar(slot))
        end
        specIndex = 2
        Fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
        Settle()
        assert(Pair(key, copy) and Page.SpellField(copy, "glowStyle") == 3, "the duplicate is lost after a specialization change")
        -- Each is removed alone, and nothing brings the duplicate back.
        Remove(slot, key, "original")
        assert(Has(slot, copy), "removing the original took its duplicate")
        local hidden = Page.HiddenCount()
        Remove(slot, copy, "duplicate")
        assert(Page.HiddenCount() == hidden and not Page.SpellFields(copy), "a removed duplicate leaves something behind")
    end
    for _, key in ipairs({ "e13", "t1", "x1" }) do assert(not Page.CanDuplicate("ess", key), key .. " has one place only") end
    Set({ listsData = "", spellsData = "", raidEssentials = false })
    assert(Page.DuplicateEntry("ess", "b11"))
    Settle()
    assert(Page.ImportBlizzard())
    Settle()
    assert(Has("ess", "b11") and not Has("ess", "b011"), "an import replaces the bar with Blizzard's own list: " .. Bar("ess"))
    known[133] = nil
    Fire("SPELLS_CHANGED")
    Set({ listsData = "", spellsData = "", raidEssentials = true })
]=]

-- What a duplicate must not do: play the sounds twice, hide beside a shared original, outlive its bar, claim a shared
-- place again, show a question mark for another specialization, or push another specialization out of the saved data.
CASES[#CASES + 1] = [=[
    local function Reset(values)
        values = values or {}
        values.listsData, values.spellsData, values.raidEssentials = "", "", false
        Set(values)
        Page.selected = "ess"
    end
    Reset()
    assert(Page.SetSpellField("b11", "sound", "kit:1") and Page.SetSpellField("b11", "tts", true) and Page.SetSpellField("b11", "glowStyle", 2))
    assert(Page.DuplicateEntry("ess", "b11"))
    Settle()
    local own = Page.SpellFields("b011")
    assert(own.glowStyle == 2 and own.sound == nil and own.tts == nil and Page.SpellField("b11", "sound") == "kit:1", "a duplicate plays the sounds twice")

    -- Another specialization's editor: the saved record, also when the game no longer answers for it.
    assert(S.CooldownManagerRememberCatalog, "fixture")()
    local info = infos[11]
    infos[11] = nil
    local context = assert(S.CooldownManagerEditorContext(spec, 9))
    local record, copy = context.records.b11, context.records.b011
    assert(copy.key == "b011" and copy.texture == record.texture and copy.name == record.name and copy.spell == record.spell
        and copy.family == record.family and not copy.unavailable, "the duplicate lost the record's icon and name")
    infos[11] = info

    -- Blizzard's list, a cleared list and a deleted bar take a duplicate's options along; Undo data holds both.
    assert(Page.ImportBlizzard())
    Settle()
    assert(not Page.SpellFields("b011") and Page.SpellField("b11", "glowStyle") == 2, "an import leaves a duplicate's options")
    assert(Page.DuplicateEntry("ess", "b11") and Page.SpellFields("b011") and Page.ClearList("ess"))
    Settle()
    assert(not Page.SpellFields("b011"), "a cleared list leaves a duplicate's options")
    Set({ c1_on = true, c1_kind = CDM.KIND.COOLDOWN, c1_shareContents = false })
    assert(Page.DuplicateEntry("ess", "b11") and Page.MoveEntry("b011", "c1", nil, CDM.FAMILY.COOLDOWN))
    Settle()
    assert(Has("c1", "b011") and Has("ess", "b11") and Page.SpellFields("b011"), "fixture: the moved duplicate")
    assert(Page.DeleteBar("c1"))
    Settle()
    assert(not Page.SpellFields("b011") and Page.SpellField("b11", "glowStyle") == 2, "a deleted bar leaves a duplicate's options")

    -- A shared place names the duplicate: gone with it, so the next one of that name starts on its own.
    Reset()
    assert(Page.DuplicateEntry("buf", "b31"))
    Settle()
    assert(Page.SetSpellField("b32", "share", "b031 b31") and Page.SetSpellField("b32", "shareStyle", "b031"))
    assert(Page.RemoveEntry("buf", "b031"))
    assert(Page.SpellField("b32", "share") == "b31" and Page.SpellField("b32", "shareStyle") == nil, "a shared place still names the duplicate")

    -- A shared group claims the record of its spell, not the duplicate on another bar. It takes no duplicate itself.
    Reset({ c1_on = true, c1_kind = CDM.KIND.COOLDOWN, c1_shareContents = true })
    assert(Page.AddEntry("ess", "s101") and Page.DuplicateEntry("ess", "s101"))
    Settle()
    assert(Has("ess", "s101") and Has("ess", "s0101"), "fixture: " .. Bar("ess"))
    assert(not Page.MoveEntry("s0101", "c1", nil, CDM.FAMILY.COOLDOWN), "a shared group takes a duplicate")
    assert(Page.MoveEntry("s101", "c1", nil, CDM.FAMILY.COOLDOWN))
    Settle()
    assert(Has("c1", "s101") and Has("ess", "s0101") and not Has("ess", "s101"), "the shared spell hides its duplicate: " .. Bar("ess"))
    context = assert(S.CooldownManagerEditorContext(spec, 9))
    local found
    for _, row in ipairs(context.bars.ess) do found = found or row.key == "s0101" end
    assert(found, "the offline editor hides the duplicate")
    Reset({ c1_on = false, c1_shareContents = false })

    for _, key in ipairs({ "i5512" }) do assert(not Page.CanDuplicate("ess", key), key .. " is a healthstone by any name") end
    Set({ variantLists = assert(Codec.EncodeLists({ v = 1, specs = { [spec] = { ess = { "b11" } } } })) })
    assert(not Page.CanDuplicate("ess", "b11") and Page.CanDuplicate("buf", "b31"), "a bar that a variant fills takes no duplicate")
    Set({ variantLists = "" })
    assert(not Page.DuplicateEntry("ess", "s999999"), "an entry that is not on the bar")

    -- 64 specializations fill the saved data. One more is refused instead of pushing another out.
    local lists, spells = { v = 1, specs = {} }, { v = 2, e = {}, s = {} }
    for i = 1, CDM.LIMITS.specs do lists.specs[9000 + i], spells.s[9000 + i] = { ess = { "b11" } }, { b11 = { glowStyle = 2 } } end
    Set({ listsData = assert(Codec.EncodeLists(lists)) })
    local before = config.listsData
    local ok, why = Page.DuplicateEntry("ess", "b11")
    assert(not ok and why == "Too many entries" and config.listsData == before, "a list of another specialization was dropped")
    Set({ listsData = "", spellsData = assert(Codec.EncodeSpells(spells)) })
    before, Page.spellSpecScope = config.spellsData, true
    ok, why = Page.SetSpellField("b11", "glowStyle", 3)
    Page.spellSpecScope = false
    assert(not ok and why == "Too many entries" and config.spellsData == before, "options of another specialization were dropped")
    Set({ listsData = "", spellsData = "", raidEssentials = true })
]=]

local globals = {}
for key, value in pairs(_G) do globals[key] = value end
for _, client in ipairs({ { "Mainline", 120200 }, { "Forever", 16002 } }) do
    for key in pairs(_G) do if globals[key] == nil then _G[key] = nil end end
    for key, value in pairs(globals) do _G[key] = value end
    GetBuildInfo = function() return "", "", "", client[2] end
    local body = CHECKS:gsub("%-%-CASES\n", function() return table.concat(CASES) end)
    support.Run("suite_cooldown_manager_contract.lua", body, "------------------------------------------------------------------ enable: capture")
    print(client[1] .. ": list gestures and bars agree")
end
