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
