-- F02 through actual CDM events, spec layout persistence and Suite SetMany, and the page reset's Undo after the
-- runtime wrote its own bookkeeping into the fresh settings.
local root = assert(arg[1])
local file = assert(io.open(root .. "/tools/tests/suite_cooldown_manager_contract.lua", "rb"))
local source = file:read("*a"); file:close()
source = source:sub(1, assert(source:find("------------------------------------------------------------------ enable: capture", 1, true)) - 1)
local checks = [=[
assert(loadfile(root .. "/MSUF_Suite/Core/ProfileVariants.lua"))("MSUF_Suite", Suite)
local config = S.Config(ID)
module.config, module.context = config, S.NewContext(ID)
C_AddOns = { DoesAddOnExist = function() return true end, GetAddOnEnableState = function() return 2 end,
    IsAddOnLoaded = function(name) return name == "MSUF_Suite" or name == "MSUF_Suite_Modules" or name == ADDON end }
UnitGUID = function() return "Player-1-1" end
S.started = true
assert(S.Set(ID, "enabled", true))
S.Apply(ID)
local function Settle() Run(); Run() end
local function Spec(index)
    specIndex = index
    assert(Fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED"))
    Settle()
end
Settle()
local options = { Suite = Suite, S = S, T = {}, M = {}, W = {}, catalog = Suite.SuiteCatalog,
    Gates = {}, SearchPreparers = {}, Tr = function(text) return text end,
    Combat = function() return false end, Refresh = function() end,
    WithHistory = function(_, _, callback) return callback() end }
function options.Edited(id, key)
    local state = S.ModuleState(id)
    return state and state.edited and state.edited[key] == true or false
end
options.Get = function(id, key) return S.Config(id)[key] end
options.SetMany, options.Set = S.SetMany, S.Set
for _, name in ipairs({ "CooldownManagerData", "CooldownManagerLists", "CooldownManagerBars" }) do
    assert(loadfile(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_Options/Pages", name) .. ".lua"))("MSUF_Suite_Options", options)
end
local Page = options.CDMPage
Page.CommitFocus, Page.ClosePopups = function() end, function() end
assert(S.SetMany(ID, { c1_on = true, c1_name = "Previous", c1_x = 913, c1_y = 117, c1_size = 72,
    c2_x = 312, c2_y = 34 }))
Settle()
Spec(1)
assert(S.SetMany(ID, { c1_x = 0, c1_y = 0, c1_size = 36 }))
Settle()
local before = config.positionsData
assert(Codec.DecodePositions(before).specs[63].c1.x == 913)
assert(Page.DeleteBar("c1"))
Settle()
local cleaned = Codec.DecodePositions(config.positionsData)
assert(not cleaned.specs[63].c1 and cleaned.specs[63].c2.x == 312,
    "F02: runtime deletion must clear only the slot's saved layouts")
assert(Page.AddBar(1) and Page.selected == "c1")
Settle()
local freshX, freshY = config.c1_x, config.c1_y
Spec(2)
assert(config.c1_x == freshX and config.c1_y == freshY and config.c1_size == 36,
    "F02: a real specialization event revived deleted geometry")
Spec(1)
-- The existing stale-Undo guard deliberately rejects layout writes after a
-- spec switch. A separate deletion Undo restores its entire layout snapshot.
assert(S.SetMany(ID, { positionsData = before, c1_name = "Previous" }))
Settle()
assert(Page.DeleteBar("c1") and Page.undo)
Settle()
Page.RunUndo()
Settle()
assert(config.positionsData == before and config.c1_name == "Previous",
    "F02: Undo did not restore the other specialization's saved geometry")
Spec(2)
assert(config.c1_x == 913 and config.c1_y == 117 and config.c1_size == 72,
    "F02: restored layout did not return on a real specialization event")
-- An older build deleted a bar but left its layouts: off and unnamed, the
-- slot is "fresh", yet a new bar there must not recover them in another spec.
Spec(1)
assert(S.SetMany(ID, { c1_on = false, c1_name = "", positionsData = before }))
Settle()
assert(Page.AddBar(1) and Page.selected == "c1")
Settle()
assert(not Codec.DecodePositions(config.positionsData).specs[63].c1,
    "F02: a fresh slot kept the layouts an older build left behind")
local legacyX, legacyY = config.c1_x, config.c1_y
Spec(2)
assert(config.c1_x == legacyX and config.c1_y == legacyY,
    "F02: a new bar jumped to an old bar's geometry after a specialization switch")
-- Bars the other specialization attached to a deleted bar take its place there;
-- a new bar in the slot must not get them.
local FREE = Suite.CDM.ANCHOR.FREE
local linked = FREE + Suite.CDM.SLOT_INDEX.c1
assert(S.SetMany(ID, { c1_on = true, c1_name = "Parent", c1_anchor = FREE, c1_x = 210, c1_y = -90,
    c2_on = true, c2_name = "Child", c2_anchor = linked, c2_x = 23, c2_y = -14, c2_size = 41,
    c3_on = true, c3_name = "Second", c3_anchor = linked, c3_x = 0, c3_y = 0 }))
Settle()
Spec(1)
assert(S.SetMany(ID, { c2_anchor = FREE, c2_x = 500, c2_size = 30, c3_anchor = FREE }))
Settle()
local attached = config.positionsData
assert(Page.DeleteBar("c1"))
Settle()
Page.RunUndo()
Settle()
assert(config.positionsData == attached and Codec.DecodePositions(attached).specs[63].c2.anchor == linked,
    "F02: Undo did not restore the other specialization's attachment")
assert(Page.DeleteBar("c1"))
Settle()
assert(Page.AddBar(1) and Page.selected == "c1")
Settle()
Spec(2)
assert(config.c2_anchor == FREE and config.c3_anchor == FREE,
    "F02: another specialization's bars follow the new bar in a deleted bar's slot")
assert(config.c2_x == 210 and config.c2_y == -90 and config.c3_x == 210 and config.c3_y == -138 and config.c2_size == 41,
    "F02: a released bar did not take the deleted bar's place")
-- A page reset hands the runtime fresh settings: a frame later it writes the active specialization's layout and, on
-- Forever (its factory was never captured), the Essential bar's place. Undo takes all of it back; an edit made since stays.
local factory = Suite.Presets.PageDefaults().cooldownManager
options.SetMany = function(id, values, ...)
    local ok, reason = S.SetMany(id, values, ...)
    local state = ok and S.ModuleState(id)
    if state then
        state.edited = state.edited or {}
        for key in pairs(values) do state.edited[key] = true end
    end
    return ok, reason
end
for _, captured in ipairs({ true, false }) do
    factory.captured, factory.specPositions = captured, true
    assert(options.SetMany(ID, { ess_size = 55, ess_x = 123, ess_y = -45, specPositions = true }))
    Settle()
    Spec(1)
    Spec(2)
    local old, moved = {}, 0
    for key in pairs(Suite.SuiteCatalog[ID].rules) do old[key] = S.Config(ID)[key] end
    local function Reset()
        assert(Page.ResetModule() and Page.undo, "the page reset offers no Undo")
        local fresh = S.Config(ID)
        assert(fresh.ess_size ~= 55 and fresh.positionsData == factory.positionsData)
        Settle()
        assert(fresh.positionsData ~= factory.positionsData and fresh.captured, "fixture: the runtime wrote no bookkeeping")
    end
    Reset()
    Page.RunUndo()
    assert(not Page.noteError, "Undo after a page reset: " .. tostring(Page.note))
    Settle()
    for key, value in pairs(old) do
        assert(S.Config(ID)[key] == value, ("Undo after a page reset left %s at %s"):format(key, tostring(S.Config(ID)[key])))
        moved = moved + 1
    end
    assert(moved > 900)
    for key, value in pairs({ ess_x = 77, uti_size = 41 }) do
        Reset()
        assert(options.SetMany(ID, { [key] = value }))
        Page.RunUndo()
        assert(Page.noteError and S.Config(ID)[key] == value and S.Config(ID).ess_size ~= 55, "Undo overwrote a newer " .. key)
        assert(options.SetMany(ID, old))
        Settle()
    end
end
module.active = false
module:Disable()
module.context:Release()
Run(5)
print("PKG2 F02 PASS: delete, reuse, real spec round trip and Undo restoring saved layouts, page reset and Undo")
]=]
assert(loadstring(source .. "\n" .. checks, "@cdm-runtime-layout-world"))()
