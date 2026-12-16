-- Real-host contract of the Nameplates registry (NameplatesRegistry.lua):
-- every nameplate setting of this client sits in exactly one part and group
-- or is dropped with a reason, the global part stays at 25 rows, groups keep
-- their order and are never empty, the page's host settings are mapped, and
-- every section id the page builds today still lands on a part and group.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env, world = mw.env, mw.world
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name)
        local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil
        return loaded, loaded
    end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
local function Load(addon, namespace)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a")
    file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
            assert(ok, tostring(message))
        end
    end
end
env.C_CVar.GetCVar = function() return "1" end
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.Config("nameplates").enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

local R = assert(P.NameplatesRegistry, "the registry did not load")
local ID, Elements = "nameplates", P.NameplatesElements
local rules = P.catalog[ID].rules
local client = Suite.Client.isForever and "forever" or "retail"
local KINDS = R.KINDS
local BITS = { enemy = 1, neutral = 2, friendly = 4, friendlyNpc = 8 }
local function Has(bits, kind) return bits % (BITS[kind] * 2) >= BITS[kind] end

-- Every key the data lists, counted over all parts, groups and family members.
local listed, records = {}, {}
for _, part in ipairs(R.Parts()) do
    for _, group in ipairs(part.groups) do
        for _, record in ipairs(group.records) do
            local scope = record[2]
            if type(scope) == "table" then
                for member = 1, #scope, 2 do
                    local key = record[1]:gsub("%*", scope[member], 1)
                    listed[key], records[key] = (listed[key] or 0) + 1, record
                end
            else
                listed[record[1]], records[record[1]] = (listed[record[1]] or 0) + 1, record
            end
        end
    end
end
assert(#R.Duplicates() == 0, "settings listed twice: " .. table.concat(R.Duplicates(), ", "))

-- Every catalog rule of the module on this client: mapped once, or dropped with a reason.
-- A rule kept for the other client (record.client) keeps its home; it may be dropped here.
local mapped, droppedCount = 0, 0
for key in pairs(rules) do
    local reason = R.Dropped(key)
    if listed[key] then
        assert(listed[key] == 1, key .. " is mapped more than once")
        local part, group = R.PartOf(key)
        assert(part and group and group.part == part, key .. " has no part and group")
        local here = not records[key].client or records[key].client == client
        assert(not (here and reason), key .. " is mapped and dropped")
        if here then mapped = mapped + 1 end
    else
        assert(reason and reason ~= "", key .. " is neither mapped nor dropped with a reason")
        droppedCount = droppedCount + 1
    end
end
-- And nothing else: a listed key is a catalog rule here, a host setting or another client's rule.
for key, record in pairs(records) do
    if not key:find(".", 1, true) and not rules[key] then
        assert(record.client and record.client ~= client, "the registry lists " .. key .. ", which the catalog lacks")
    end
end

-- The host settings the page edits today are mapped.
local function Mapped(key, source)
    assert(listed[key] == 1 or R.Dropped(key), source .. " edits " .. key .. ", which the registry does not map")
end
local editors = {}
for _, record in pairs(records) do if record.editor then editors[record.editor] = true end end
local hostRows = P.NameplateFonts.HostRows()
for _, row in ipairs(hostRows or {}) do
    assert(editors[row.id], "NameplateFonts.HostRows row " .. row.id .. " has no registry editor")
end
-- The player and NPC name colors of MSUF's Fonts page are rows of the Name part too.
for _, row in ipairs(P.NameplateFonts.NameColorRows() or {}) do
    assert(editors[row.id], "NameplateFonts.NameColorRows row " .. row.id .. " has no registry editor")
    assert(P.NameplatesSettingRows.EDITORS[row.id], "NameplateFonts.NameColorRows row " .. row.id .. " has no row builder")
end
for _, key in ipairs(Suite.NameplateHostSettings.Keys("nameplates")) do Mapped("nameplates." .. key, "NameplatesHostOptions") end
for _, key in ipairs({ "nameplates.fontColorR", "nameplates.fontColorG", "nameplates.fontColorB",
    "colors.npc.color.friendly", "general.kickReadyShowNameplates" }) do Mapped(key, "NameplateFonts") end
local npcColor = P.NameplateFonts.FriendlyNPCColorTarget()
if npcColor then
    Mapped(npcColor.settingKey, "NameplateFonts.FriendlyNPCColorTarget")
    local M, apply = mw.M, P.S.Apply
    local r, g, b = npcColor.get()
    P.S.Apply = function() end -- the registry fixture has no live nameplates
    assert(M.SyncExternalHistoryState())
    local steps = #M.historyUndo
    assert(npcColor.set(.2, .4, .6) and #M.historyUndo == steps + 1, "friendly NPC color bypassed history")
    assert(M.Undo())
    local x, y, z = npcColor.get()
    assert(x == r and y == g and z == b, "Undo did not restore the friendly NPC color")
    P.S.Apply = apply
end
for _, key in ipairs(P.NameplateBarTextures.BarDetailKeys()) do Mapped(key, "NameplateBarTextures") end
for key in pairs(rules) do
    if P.NameplateBarTextures.LegacyRule(key) then Mapped(key, "NameplateBarTextures (legacy)") end
end
local function Upvalue(fn, wanted)
    for index = 1, 60 do
        local name, value = debug.getupvalue(fn, index)
        if not name then return nil end
        if name == wanted then return value end
    end
end
-- NameplatesDirectSettings' decorator: later pages wrap P.RuleRow again
-- (TooltipsAdapter's BaseRuleRow), so follow the chain to the wrapper that
-- holds the tables.
local directRow = P.RuleRow
while directRow and not Upvalue(directRow, "switches") do
    directRow = Upvalue(directRow, "BaseRuleRow") or Upvalue(directRow, "RuleRow")
end
assert(directRow, "P.RuleRow no longer reaches NameplatesDirectSettings")
local prepare = Upvalue(directRow, "PrepareDependent")
if prepare then prepare() end
for _, name in ipairs({ "switches", "modes", "dependent" }) do
    local keys = Upvalue(directRow, name)
    assert(type(keys) == "table", "NameplatesDirectSettings no longer has its " .. name .. " table")
    for key in pairs(keys) do Mapped(key, "NameplatesDirectSettings") end
end

-- Parts: list keys, group order, no empty group, the global part's limits.
local listKeys, fixed = { plate = true }, {}
for _, def in ipairs(Elements.LIST) do listKeys[def.key] = true end
for index, id in ipairs(R.GROUP_ORDER) do fixed[id] = index end
assert(R.Parts()[1].key == "plate", "Whole nameplate is not the first part")
for _, part in ipairs(R.Parts()) do
    assert(listKeys[part.key], part.key .. " is not a NameplatesElements part")
    assert(R.Part(part.key) == part, part.key .. " does not resolve")
    assert(not part.parent or R.Part(part.parent), part.key .. " has an unknown parent")
    local last, own = 0, false
    for _, group in ipairs(part.groups) do
        local rank = fixed[group.id]
        assert(group.title, part.key .. "." .. group.id .. " has no title")
        if rank then
            assert(not own and rank > last, part.key .. " breaks the group order at " .. group.id)
            last = rank
        else
            own = true
        end
        -- A group of the other client's settings only (levelAppearance, enemyRarityIcon) is that client's.
        local used, otherClient = false, true
        for _, record in ipairs(group.records) do
            if not record.client or record.client == client then otherClient = false end
        end
        for _, kind in ipairs(KINDS) do
            if Has(part.applies, kind) and #R.SettingsFor(part, group, kind) > 0 then used = true end
        end
        assert(used or otherClient, part.key .. "." .. group.id .. " is empty on every plate type")
    end
    for _, kind in ipairs(KINDS) do
        local groups = R.GroupsFor(part, kind)
        assert(Has(part.applies, kind) == (#groups > 0), part.key .. " applies to " .. kind .. " without settings there")
        for _, group in ipairs(groups) do
            assert(#R.SettingsFor(part, group, kind) > 0, part.key .. "." .. group.id .. " is empty on " .. kind)
        end
    end
end
for _, kind in ipairs(KINDS) do
    local rows, basics = R.Count("plate", kind), 0
    assert(rows <= 25 and R.Count("plate", kind, true) <= 25, "Whole nameplate has more than 25 rows on " .. kind)
    assert(#R.GroupsFor("plate", kind) <= 4, "Whole nameplate has more than 4 groups on " .. kind)
    for _, group in ipairs(R.GroupsFor("plate", kind)) do
        for _, key in ipairs(R.SettingsFor("plate", group, kind)) do
            if records[key].basics then basics = basics + 1 end
        end
    end
    assert(basics <= 8, "Whole nameplate has more than 8 basics on " .. kind)
    assert(#R.PartsFor(kind) > 0 and R.PartsFor(kind)[1].key == "plate", "the " .. kind .. " parts do not start with the plate")
end
assert(R.Part("roleFill") == R.Part("health"), "the retired Role fill part does not lead to Health bar")

-- Applies matches the page's rule today, except where the drops removed a part from a plate type.
assert(P.NameplateSearchTarget(rules.auraEnemyDebuffScale), "the page sections did not build")
local DROPPED_FROM = { ExtraTextForces = "neutral friendly friendlyNpc", ExtraTextGuild = "neutral friendlyNpc",
    ExtraTextThreat = "friendly friendlyNpc", ExtraTextTankThreat = "friendly friendlyNpc" }
for _, kind in ipairs(KINDS) do
    local side = (kind == "enemy" or kind == "neutral") and "enemy" or "friendly"
    local ui = { sampleKind = side, scope = kind, friendlyElite = kind == "friendlyNpc" }
    for _, def in ipairs(Elements.LIST) do
        local part = def.key ~= "roleFill" and R.Part(def.key)
        local dropped = DROPPED_FROM[def.key] and (" " .. DROPPED_FROM[def.key] .. " "):find(" " .. kind .. " ", 1, true)
        if part and not dropped then
            assert(not not Elements.Applies(ui, def) == Has(part.applies, kind),
                def.key .. " applies differently on " .. kind .. " than the page does today")
        end
    end
end

-- Every section id the page builds today (np2 sections.md) lands on a part and group.
local SECTIONS = { "castbar", "enemyPower", "auraWorkspace", "enemyVisibility", "auraSpellEmphasis", "platePersonalDisplay",
    "platePvpMarkers", "plateHealthDisplay", "plateNpcMarkers", "enemyBasics", "neutralBasics", "enemyStyle", "neutralStyle",
    "enemyText", "enemyMarkers", "neutralMarkers", "classResources", "friendlyBasics", "friendlyNpcBasics", "friendlyStyle",
    "friendlyNpcStyle", "friendlyText", "friendlyCast", "friendlyMarkers", "friendlyNpcMarkers", "enemyRange", "enemyOpacity",
    "neutralRange", "neutralOpacity", "friendlyRange", "friendlyOpacity", "friendlyNpcRange", "friendlyNpcOpacity", "more",
    "preview_enemy", "preview_friendly", "preview_current" }
local function Lands(sectionId)
    local part, group = R.LegacySection(sectionId)
    assert(part and group and part.groupById[group.id] == group, sectionId .. " does not land on a part and group")
end
for _, id in ipairs(SECTIONS) do Lands("suite_nameplates_" .. id) end
for _, spec in ipairs(P.NameplateSections or {}) do Lands("suite_nameplates_" .. spec.key) end
for key, rule in pairs(rules) do
    local section = P.NameplateSearchTarget(rule)
    if section and not R.Dropped(key) then Lands(section) end
end

-- Lookups are indexed: the same table comes back for the same question.
local sizes = R.SettingsFor("health", "size", "enemy")
assert(R.PartsFor("enemy") == R.PartsFor("enemy") and R.SettingsFor("health", "size", "enemy") == sizes,
    "registry lookups rebuild their lists")
print(("ok Nameplates registry (%s): %d mapped, %d dropped, %d parts, %d host font rows, plate rows %d/%d/%d/%d"):format(flavor,
    mapped, droppedCount, #R.Parts(), #(hostRows or {}), R.Count("plate", "enemy"), R.Count("plate", "neutral"),
    R.Count("plate", "friendly"), R.Count("plate", "friendlyNpc")))
