local root = assert(arg[1])
local originalLoad = loadfile
loadfile = function(path)
    if path:find("MSUF_Suite_CooldownManager/Time.lua", 1, true) then
        GetInventoryItemCooldown = function() return 0, 0, 1 end
    end
    return originalLoad(path)
end
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
local selected = os.getenv("TRINKET_CASE") or "all"
local config = S.Config(ID)
Info(72, nil, 7, { equipSlot = 14 })
sets[7][2] = 72
GetInventoryItemCooldown = function() return 0, 0, 1 end
module.config, module.context, module.active = config, S.NewContext(ID), true
module:Enable()
Run()
config.raidEssentials, config.ess_maxIcons = false, 1
local spec = C.state.specID
local options = { Suite = Suite, S = S, T = {}, M = {}, catalog = Suite.SuiteCatalog,
    Gates = {}, SearchPreparers = {}, Tr = function(text) return text end,
    Combat = function() return combat == true end, Refresh = function() end,
    WithHistory = function(_, _, callback) return callback() end,
    Get = function(id, key) return S.Config(id)[key] end, Set = S.Set, SetMany = S.SetMany }
function options.Edited(id, key)
    local state = S.ModuleState(id)
    return state and state.edited and state.edited[key] == true or false
end
local className, classFile, classID = UnitClass("player")
C_CreatureInfo = { GetClassInfo = function(id)
    if id == classID then return { classID = id, className = className, classFile = classFile } end
end }
C_SpecializationInfo.GetNumSpecializationsForClassID = function(id) return id == classID and #SPEC_IDS or 0 end
GetSpecializationInfoForClassID = function(id, index)
    assert(id == classID)
    return C_SpecializationInfo.GetSpecializationInfo(index)
end
for _, name in ipairs({ "CooldownManagerData", "CooldownManagerLists", "CooldownManagerTarget", "CooldownManagerBars" }) do
    assert(loadfile(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_Options/Pages", name) .. ".lua"))("MSUF_Suite_Options", options)
end
local Page = options.CDMPage
Page.CommitFocus, Page.ClosePopups = function() end, function() end
local function Settle() module:Refresh(); Run() end
local function Edit(list, strict, slot)
    config.listsData = assert(Codec.EncodeLists({ specs = { [spec] = { [slot or "ess"] = list } },
        replace = { [spec] = { ess = strict } } }))
    Settle()
end
local function Has(key)
    for _, value in ipairs(C.Resolve.Keys("ess")) do if value == key then return true end end
    return false
end
assert(S.CooldownManagerSetPreview(true, function() end))
local stage = CreateFrame("Frame")
if selected == "all" or selected == "preview" then
    Edit({ "b11", "b13", "e13", "e14" }, true)
    local holder = assert(S.CooldownManagerRenderPreview(stage, "ess", 600, 200))
    assert(holder.count == 4 and holder.keys[3] == "e13" and holder.keys[4] == "e14",
        "the menu preview must expose both trinkets beyond the live cap")
    for i = 1, holder.count do assert(holder.keys[i] ~= false, "sample icons must not replace tracked equipment") end
    local layout = holder.layoutView
    S.CooldownManagerRenderPreview(stage, "ess", 600, 200)
    assert(holder.layoutView == layout and C.views.ess.maxIcons == 1 and config.ess_maxIcons == 1,
        "full editor layout must preserve the live cap and reuse its view")
    local visible = 0
    for _, entry in ipairs(C.plans.ess.entries) do if entry.icon and entry.icon.shown then visible = visible + 1 end end
    assert(visible == 1, "the live preview bar must still respect its icon cap")
    Edit({}, true)
    holder = S.CooldownManagerRenderPreview(stage, "ess", 600, 200)
    assert(holder.count == 3 and holder.keys[1] == false, "a genuinely empty bar keeps layout samples")
    assert(Page.AddEntry("ess", "e13", 1))
    Settle()
    holder = S.CooldownManagerRenderPreview(stage, "ess", 600, 200)
    assert(holder.count == 1 and holder.keys[1] == "e13" and holder.keys[2] == nil,
        "adding a trinket must immediately replace every sample")
    for i = 2, #holder.icons do assert(not holder.icons[i].shown, "old sample icon remained over a trinket") end
end
if selected == "all" or selected == "aliases" then
    for _, item in ipairs({ { "e13", "b71" }, { "e14", "b72" } }) do
        local key, native = item[1], item[2]
        Edit(nil)
        assert(Page.AddEntry("ess", key, 1))
        Settle()
        assert(Has(key) and not Has(native), "adding an equipment slot must replace its duplicate Blizzard record")
        local before = config.listsData
        assert(Page.RemoveWithUndo("ess", key, key))
        Settle()
        assert(not Has(key) and not Has(native), "removing a trinket must remove both stored identities")
        Page.RunUndo()
        Settle()
        assert(config.listsData == before and Has(key), "Undo must restore the exact tracked trinket")
        assert(Page.RemoveEntry("ess", key))
        Settle()
        assert(not Has(key) and not Has(native), "removing again must not resurrect the native item")
        Fire("PLAYER_EQUIPMENT_CHANGED", tonumber(key:sub(2)))
        Run()
        assert(not Has(key) and not Has(native), "an equipment refresh must preserve removal")
        assert(Page.AddEntry("ess", key, 1))
        Settle()
        assert(Has(key) and not Has(native), "the removed trinket must remain available to add again")
        assert(Page.AddEntry("ess", native, 1))
        Settle()
        assert(Has(native) and not Has(key), "adding the native record must also replace an existing equipment slot")
        assert(Page.AddEntry("ess", key, 1))
        Settle()
        assert(Has(key) and not Has(native), "switching back to a slot must remain deduplicated")
        Edit({ native, key }, true)
        assert(Page.RemoveEntry("ess", native))
        Settle()
        assert(not Has(key) and not Has(native), "legacy duplicate lists must be removable from either icon")
    end
    config.c1_on = true
    Edit({ "e13" }, nil, "c1")
    assert(Page.RemoveEntry("c1", "e13"))
    Settle()
    local hidden = Page.ListsView().hidden[spec] or {}
    assert(not hidden.e13 and not hidden.b71 and Has("b71"), "custom-bar removal must retain the native fallback")
end
if selected == "all" or selected == "removal" then
    Edit({ "b71", "e13" }, false)
    assert(Page.RemoveEntry("ess", "e13"))
    Settle()
    assert(not Has("e13") and not Has("b71"), "removing a legacy slot must also remove its native trinket")
end
if selected == "all" or selected == "move" then
    config.c1_on = true
    Edit({ "b11", "b71", "e13", "b12" }, true)
    assert(Page.MoveEntry("e13", "ess", "b71", 1))
    Settle()
    assert(table.concat(C.Resolve.Keys("ess"), ",") == "b11,e13,b12",
        "reordering a legacy slot must preserve the alias's insertion point and deduplicate")
    assert(Page.MoveEntry("e13", "c1", nil, 1))
    Settle()
    assert(not Has("e13") and not Has("b71") and table.concat(C.Resolve.Keys("c1"), ",") == "e13",
        "moving the slot must not leave its native identity on the old bar")
end
if selected == "all" or selected == "future" then
    Edit(nil)
    assert(Page.AddEntry("ess", "e13", 1))
    Settle()
    assert(Page.RemoveEntry("ess", "e13"))
    Settle()
    Info(99, nil, 7, { equipSlot = 13 })
    sets[7] = { 99, 72 }
    Fire("PLAYER_EQUIPMENT_CHANGED", 13)
    Run()
    assert(C.Catalog.records[99] and not Has("b99"),
        "a new native cooldown ID must not revive a removed equipment slot")
end
if selected == "all" or selected == "foreign" then
    local profile = Suite.Database.GetActiveProfileName()
    local saved = {
        { key = "b99", name = "Later trinket", texture = 4444, family = 1, slot = "ess", known = true, equipSlot = 13 },
        { key = "b31", name = "Trinket buff", texture = 4444, family = 2, slot = "buf", known = true, equipSlot = 13 },
    }
    saved.defaults, saved.knownSpells = { ess = { "b99" }, buf = { "b31" } }, {}
    Suite.RootDB.cdmEditorCatalog = Suite.RootDB.cdmEditorCatalog or {}
    Suite.RootDB.cdmEditorCatalog[profile] = { [266] = saved }
    config.listsData = assert(Codec.EncodeLists({ hidden = { [266] = { e13 = true } } }))
    local context = S.CooldownManagerEditorContext(266, 9)
    for _, row in ipairs(context.bars.ess) do
        assert(row.key ~= "b99", "a foreign spec must honor a removed slot even when its native record is new")
    end
    local buff = false
    for _, row in ipairs(context.bars.buf) do if row.key == "b31" then buff = true end end
    assert(buff, "hiding a cooldown slot must preserve its separate buff entry")
end
if selected == "all" or selected == "utility" then
    -- WoW Forever's default Utility holds spells that Blizzard's list lacks.
    config.raidEssentials, C.Presets.UTILITY[spec], known[475] = true, { 475 }, true
    local function OnUtility()
        for _, value in ipairs(C.Resolve.Keys("uti")) do if value == "s475" then return true end end
        return false
    end
    Edit(nil)
    assert(OnUtility(), "the fixture's default Utility spell must show")
    assert(Page.RemoveWithUndo("uti", "s475"), "a default Utility spell must be removable")
    Settle()
    assert(not OnUtility(), "a removed default Utility spell must stay off the bar")
    Page.RunUndo()
    Settle()
    assert(OnUtility() and config.listsData == "", "Undo must bring the default Utility spell back")
    Edit({ "b11", "s475" }, nil, "uti")
    assert(Page.RemoveEntry("uti", "s475"))
    Settle()
    assert(not OnUtility() and not Page.ListsView().hidden[spec], "a listed spell only leaves its list")
    -- Overflow shows the icon on Utility while Essential's own list holds it.
    config.ess_overflow, config.uti_on, config.uti_maxIcons = Suite.CDM.OVERFLOW.OFF + Suite.CDM.SLOT_INDEX.uti, true, 0
    assert(S.CooldownManagerSetPreview(true, function() end, function() end))
    Edit({ "b11", "s9001" }, true)
    local live, drawn, stored = { items = {}, keys = {}, tiles = {} }, false, config.listsData
    assert(S.CooldownManagerEditorBar("uti", live))
    for i = 1, live.count do drawn = drawn or live.keys[i] == "s9001" end
    assert(drawn and Page.WhereIs("s9001") == "ess", "the fixture's listed spell must overflow to Utility")
    assert(not Page.RemoveWithUndo("uti", "s9001") and config.listsData == stored,
        "a spell another bar lists must not be hidden from the bar it overflows to")
    -- So for every destination and for Blizzard's records, trinket slots and healthstones.
    local OFF, INDEX = Suite.CDM.OVERFLOW.OFF, Suite.CDM.SLOT_INDEX
    local function Drawn(slot, key)
        if S.CooldownManagerEditorBar(slot, live) then
            for i = 1, live.count do if live.keys[i] == key then return true end end
        end
        return false
    end
    local function Route(from, to, list)
        for _, slot in ipairs({ "ess", "uti" }) do config[slot .. "_maxIcons"], config[slot .. "_overflow"] = 0, OFF end
        config[to .. "_on"], config[from .. "_maxIcons"], config[from .. "_overflow"] = true, 1, OFF + INDEX[to]
        Edit(list, nil, from)
    end
    Info(80, 6262, 5, { spellCategoryID = 1711 })
    local potions = sets[5]
    sets[5], bagCounts[5512], C.Flush.dirty.catalog = { 51, 52, 80 }, 3, true
    for _, case in ipairs({ { "uti", "ess", "s9001" }, { "uti", "ess", "b12" }, { "ess", "uti", "b12" }, { "ess", "uti", "e13" },
        { "ess", "def", "s9001" }, { "ess", "ext", "s9001" }, { "uti", "ess", "b80", "i5512" } }) do
        local from, to, key = case[1], case[2], case[3]
        Route(from, to, { "b11", case[4] or key })
        stored = config.listsData
        assert(Drawn(to, key), "the fixture's listed entry must overflow: " .. from .. " " .. to .. " " .. key)
        assert(not Page.RemoveWithUndo(to, key) and config.listsData == stored,
            "an entry another bar lists must not be hidden from the bar it overflows to: " .. from .. " > " .. to .. " " .. key)
    end
    sets[5], infos[80], bagCounts[5512], C.Flush.dirty.catalog = potions, nil, nil, true
    -- An entry of a default list really leaves both bars.
    Route("ess", "uti", nil)
    local spare = C.plans.uti.entries[#C.plans.uti.entries].key
    assert(Drawn("uti", spare) and not Page.WhereIs(spare))
    assert(Page.RemoveWithUndo("uti", spare), "an overflowed default entry must be removable: " .. spare)
    Settle()
    assert(not Drawn("uti", spare) and not Drawn("ess", spare), "a removed default entry must stay away: " .. spare)
    for _, slot in ipairs({ "ess", "uti" }) do config[slot .. "_maxIcons"], config[slot .. "_overflow"] = 0, OFF end
    -- A bar switched to buffs keeps its list but releases the spell to Utility.
    config.ess_overflow, config.c1_on, config.c1_kind = Suite.CDM.OVERFLOW.OFF, true, Suite.CDM.KIND.AURA_ICON
    Edit({ "s475" }, nil, "c1")
    assert(OnUtility() and Page.WhereIs("s475") == "c1", "a buff bar's list must not claim the spell")
    assert(Page.RemoveEntry("uti", "s475"), "a spell only a buff bar lists must be removable from Utility")
    Settle()
    assert(not OnUtility(), "the released spell must stay off Utility")
    config.c1_on, config.c1_kind = false, Suite.CDM.KIND.COOLDOWN
    config.raidEssentials, C.Presets.UTILITY[spec], known[475] = false, nil, nil
end
S.CooldownManagerReleasePreview(stage)
S.CooldownManagerSetPreview(false)
Run()
module.active = false
module:Disable()
print("suite_cdm_trinket_contract: " .. selected .. " passed")
end)() end
]=], "------------------------------------------------------------------ enable: capture")
loadfile = originalLoad
