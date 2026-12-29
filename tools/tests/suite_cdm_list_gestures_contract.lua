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
