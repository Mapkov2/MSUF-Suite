-- Measure Options execution through the existing Suite/Menu2 fixture.
-- Bytecode compilation and the client's LoadAddOn native cost are separate.
local root = assert(arg[1]):gsub("\\", "/")
arg[1] = root
local baseline, originalLoad = os.getenv("SUITE_A7_BASELINE"), loadfile
if baseline then
    loadfile = function(path)
        local relative = path:sub(1, #root + 1) == root .. "/" and path:sub(#root + 2)
        local candidate = relative and baseline .. "/" .. relative
        local file = candidate and io.open(candidate, "rb")
        if file then file:close(); return originalLoad(candidate) end
        return originalLoad(path)
    end
end
local file = assert(io.open(root .. "/tools/tests/suite_options_menu_contract.lua", "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
-- Compile the actual chunks before the measured ADDON_LOADED/Attach action.
-- This isolates the removable execution work from parsing all Options files.
local chunks = {}
local toc = assert(io.open(root .. "/MSUF_Suite_Options/MSUF_Suite_Options_Mainline.toc", "rb"))
for line in toc:lines() do
    line = line:gsub("\r", ""):match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" then
        local path = root .. "/MSUF_Suite_Options/" .. line:gsub("\\", "/")
        chunks[#chunks + 1] = assert(loadfile(path))
    end
end
toc:close()
source = source:gsub('local function LoadTOC%(addon, ns%)', [[local function LoadTOC(addon, ns)
    if addon == "MSUF_Suite_Options" then
        for _, chunk in ipairs(A7_CHUNKS) do chunk(addon, ns) end
        return
    end]], 1)
source = source:gsub('assert%(Suite.Menu.Attach%(%), "suite menu did not attach"%)', [[
    A7_BEGIN()
    assert(Suite.Menu.Attach(), "suite menu did not attach")
    A7_END()
]], 1)
local run = assert(loadstring(source, "@options-load-world"))
SUITE_OPTIONS_FIXTURE, A7_CHUNKS = true, chunks
-- A companion can finish loading after a single page or focus provider was left out of its TOC.
-- Omit that real chunk for first use. Bound repeated loader calls so a recursive forwarder fails promptly.
local function CheckPartialEditor(P, declarations, pass)
    local filename = pass == 1 and "/Pages/Chat/Chat.lua" or "/Pages/QualityOfLife/QualityOfLife.lua"
    local owner = pass == 1 and declarations.suite_chat or P.Suite.Menu
    local method = pass == 1 and "build" or "FocusQualityOfLifeModule"
    local cold, load, restore = owner[method], loadfile
    loadfile = function(path)
        if path:sub(-#filename) == filename then
            return function(addon, namespace)
                restore = function() assert(load(path))(addon, namespace) end
            end
        end
        return load(path)
    end
    local sections = P.NameplateSections
    loadfile = load
    assert(restore and cold == owner[method], "partial companion unexpectedly installed " .. method)
    local loadEditors, calls = P.LoadEditors, 0
    P.LoadEditors = function()
        calls = calls + 1
        assert(calls == 1, method .. " recursed into its own cold forwarder")
        return loadEditors()
    end
    local chat, messages = DEFAULT_CHAT_FRAME, {}
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) messages[#messages + 1] = text end }
    assert(cold() == false, "missing editor implementation did not refuse " .. method)
    calls = 0
    assert(cold() == false and #messages == 1 and messages[1]:find(method, 1, true),
        "repeated missing editor action did not report its owner once")
    DEFAULT_CHAT_FRAME = chat
    P.LoadEditors = loadEditors
    restore()
    local supplied = owner[method]
    assert(type(supplied) == "function" and supplied ~= cold, "reloading the omitted provider did not install " .. method)
    -- A caller can keep the original function after its owner loads. Preserve arguments and all results.
    owner[method] = function(a, b) return b, a end
    local first, second = cold("first", "second")
    assert(first == "second" and second == "first", "restored editor forwarder lost arguments or results")
    owner[method] = supplied
    return sections
end

local vm, kb, calls, before, native = 0, 0, 0, 0, {}
for pass = 1, 2 do
    A7_BEGIN = function()
        if pass == 1 then
            collectgarbage("collect")
            collectgarbage("stop")
            before = collectgarbage("count")
            debug.sethook(function() vm = vm + 1 end, "", 1)
        else
            native[C_AddOns.LoadAddOn], native[C_AddOns.IsAddOnLoaded] = true, true
            native[CreateFrame], native[issecretvalue], native[InCombatLockdown] = true, true, true
            native[table.sort] = true
            debug.sethook(function(event)
                if event == "call" and native[debug.getinfo(2, "f").func] then calls = calls + 1 end
            end, "c")
        end
    end
    A7_END = function()
        debug.sethook()
        if pass == 1 then kb = collectgarbage("count") - before; collectgarbage("restart") end
    end
    local world = run()
    local P = world.optionsNS
    assert(not C_AddOns.IsAddOnLoaded("MSUF_Suite_EditorContent"), "hidden editors loaded during a bare attach")
    -- A cold search, focus or delayed preload may reach the loader after combat started.
    local combat = P.Combat
    P.Combat = function() return true end
    P.PreloadEditors()
    assert(not P.LoadEditors(true) and not P.LoadEditorSearchRows(), "cold editor request crossed combat")
    assert(not C_AddOns.IsAddOnLoaded("MSUF_Suite_EditorContent"), "editor content loaded in combat")
    P.Combat = combat
    local declarations, realized = {}, {}
    for _, spec in ipairs(P.pages) do
        assert(world.M.pages[spec.key], "cold navigation missed " .. spec.key)
        declarations[spec.key] = spec
    end
    local register = P.RegisterPage
    P.RegisterPage = function(actual)
        local stub = assert(declarations[actual.key], "editor added an undeclared navigation page")
        assert(not realized[actual.key], "editor registered a page twice")
        realized[actual.key] = true
        for _, name in ipairs({ "title", "label", "nav", "navOrder", "reset" }) do
            assert(stub[name] == actual[name], actual.key .. " changed " .. name .. " on first use")
        end
        for _, name in ipairs({ "aliases", "icon" }) do
            local prior, supplied = stub[name] or {}, actual[name] or {}
            assert(#prior == #supplied, actual.key .. " changed " .. name .. " count")
            for i = 1, #prior do assert(prior[i] == supplied[i], actual.key .. " changed " .. name) end
        end
        local prior, supplied = stub.resetTargets or {}, actual.resetTargets or {}
        assert(#prior == #supplied, actual.key .. " changed its reset target count")
        for i = 1, #prior do
            assert(prior[i].key == supplied[i].key and prior[i].title == supplied[i].title
                and prior[i].ownerPage == supplied[i].ownerPage, actual.key .. " changed its reset route")
        end
        register(actual)
    end
    local sections = CheckPartialEditor(P, declarations, pass)
    assert(C_AddOns.IsAddOnLoaded("MSUF_Suite_EditorContent"), "first editor access did not load the real addon")
    for key in pairs(declarations) do assert(realized[key], "first use omitted " .. key) end
    P.RegisterPage = register
    -- Unvisited pages keep the hooks their owner attached, but do not allocate
    -- every per-module method wrapper. One lookup binds only that method.
    local registry = assert(P.EditorRegistry.Get("actionbars"))
    assert(rawget(registry, "PartOf") == nil, "attached an unused editor method during load")
    local lookup = assert(registry.PartOf)
    assert(lookup == rawget(registry, "PartOf") and registry.PartOf == lookup and rawget(registry, "ItemOf") == nil,
        "an editor lookup rebound its method or built unrelated methods")
    local owner = {}
    local example = P.EditorRegistry.Bind({ Echo = function(mod, ...) return mod, ... end }, owner)
    local actual, one, two = example.Echo("first", "second")
    assert(actual == owner and one == "first" and two == "second" and example.Unknown == nil,
        "binding a method changed its receiver, results or missing fields")
    assert(#sections == 0, "hidden nameplate sections were allocated during Options attach")
    local rule = assert(P.catalog.nameplates.rules.auraEnemyDebuffScale)
    local sectionId, part, exact = P.NameplateSearchTarget(rule)
    assert(sectionId == "suite_nameplates_auras_size" and part == "Debuffs" and exact == false,
        "cold aura search missed the Enemy debuff size editor")
    local sectionCount = #sections
    assert(sectionCount > 0 and P.NameplateSections == sections, "lazy nameplate sections changed their shared identity")
    P.NameplateSearchTarget(rule)
    assert(#sections == sectionCount, "cold nameplate search appended duplicate sections")
    local summaryCache
    for index = 1, 10 do
        local name, value = debug.getupvalue(P.SummaryPriority, index)
        if name == "SUMMARY_KEYS" then summaryCache = value break end
    end
    assert(summaryCache, "summary cache was not found")
    for _, value in pairs(summaryCache) do
        assert(type(value) ~= "table", "hidden summary ranks were compiled during load")
    end
    -- Deferred rank compilation has exactly the same values and override rules.
    for id, spec in pairs(P.catalog) do
        local rank = 0
        for key in (spec.summary or ""):gmatch("%S+") do
            rank = rank + 1
            assert(P.SummaryPriority(id, key) == rank, "summary rank changed: " .. id .. "." .. key)
        end
    end
    P.RegisterSummary("A7Probe", "first second")
    assert(P.SummaryPriority("A7Probe", "second") == 2)
    P.RegisterSummary("A7Probe", "second first")
    assert(P.SummaryPriority("A7Probe", "second") == 1)
    assert(P.SummaryPriority("A7Probe", "absent") == nil)
    assert(#P.QualityOfLifeCategories > 0 and #P.QualityOfLifeSearchFeatures > 0,
        "cold navigation/search identities disappeared")
    if P.SortQualityOfLifeCategories then
        assert(not P.qualityOfLifeSorted, "hidden QoL categories were sorted during load")
        -- A translation that moves two features: the order must follow it, not the English titles.
        world.L["Pet status warning"], world.L["Character sheet additions (Retail)"] = "!Pet status", "~Character sheet"
        P.SortQualityOfLifeCategories()
        local less, compared = P.QoLTitleLess, 0
        P.QoLTitleLess = function(a, b)
            compared = compared + 1
            return less(a, b)
        end
        P.SortQualityOfLifeCategories()
        P.QoLTitleLess = less
        assert(compared == 0, "a page build sorted the QoL features again in the same session")
    end
    -- The cached sort titles keep the order a translation per comparison gives: compare the whole list.
    local function TranslatedLess(a, b)
        local left, right = P.Tr(a.title), P.Tr(b.title)
        return left == right and a.title < b.title or left < right
    end
    local function Ordered(list)
        local expected = {}
        for index, feature in ipairs(list) do expected[index] = feature end
        table.sort(expected, TranslatedLess)
        for index, feature in ipairs(expected) do
            assert(list[index] == feature and (index == 1 or TranslatedLess(expected[index - 1], feature)),
                "visible QoL order changed")
        end
    end
    Ordered(P.QualityOfLifeSearchFeatures)
    for _, view in ipairs(P.QoLView.GetCategories()) do Ordered(view.features) end
    local categoryOrder = { "character", "lootMerchants", "questsProfessions", "groups", "travel", "interface" }
    assert(#P.QualityOfLifeCategories == #categoryOrder, "QoL primary categories changed")
    for index, category in ipairs(P.QualityOfLifeCategories) do
        assert(category.id == categoryOrder[index], "QoL primary categories lost their stable order")
        Ordered(category.features)
        for _, subgroup in ipairs(category.subgroups) do Ordered(subgroup.features) end
    end
    Ordered(P.QoLView.GameplayCategory.features)
    for _, subgroup in ipairs(P.QoLView.GameplayCategory.subgroups) do Ordered(subgroup.features) end
end
print(string.format("BUDGET options-attach-execution vm=%d kb=%.3f native=%d", vm, kb, calls))
if not os.getenv("SUITE_A7_MEASURE_ONLY") then
    -- Thirteen opt-in planning/inventory/everyday entries and their cold menu routes:
    -- same-run baseline 37260 VM / 379.287 KiB / 8 native; new 38273 / 389.034 / 8.
    -- This allows 12 KiB for the new reachable controls; execution/native limits stay fixed.
    -- The eager-summary mutation remains above this ceiling (395.358 KiB).
    assert(vm < 54000 and kb < 392 and calls < 10, "Options load execution budget exceeded")
end
print("RECEIPT all catalog summary ranks and overrides; cold QoL category/feature identities present")
SUITE_OPTIONS_FIXTURE, A7_CHUNKS, A7_BEGIN, A7_END = nil, nil, nil, nil
