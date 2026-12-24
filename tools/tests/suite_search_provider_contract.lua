-- Suite pages and settings in MSUF's menu search (MSUF_Suite_Options/Menu/Search.lua).
--
-- Boots the sibling Classic MSUF checkout's real core, Options and search layer
-- (its tools/tests/client_world.lua), optionally substituting Retail's search
-- provider hook, then loads MSUF_Suite and MSUF_Suite_Options into
-- the same client and runs real searches. Checks that the provider registers
-- through M.RegisterSearchProvider without collecting at load, that every Suite
-- page answers its own name and its aliases (Register.lua puts them only into
-- M.ALIASES), that a setting of a never-opened page is found with its exact
-- target, that hidden rules, per-instance duplicates and modules whose addon is
-- not installed stay out, and that "minimap" reads apart from MSUF's own icon.
-- A module that is off keeps its page, FAQ answers and enable switch; its
-- supported details remain discoverable without enabling it, on the Classic host and on the Main host (which
-- refreshes only when the provider registers again).
-- An MSUF build without the hook gets no rows and no error.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local classic = root .. "/../MidnightSimpleUnitFrames-7.0"
local searchHost = (arg[3] or classic):gsub("\\", "/"):gsub("/$", "")

local function Check(condition, message)
    if not condition then error("suite_search_provider_contract: " .. message, 2) end
    return condition
end

local function Read(path)
    local file = assert(io.open(path, "rb"), "cannot open " .. path)
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end

------------------------------------------------------------------ source contract
local toc = Read(root .. "/MSUF_Suite_Options/MSUF_Suite_Options_Mainline.toc")
local registerAt = toc:find("\nMenu\\Register.lua\n", 1, true)
local actionsAt = toc:find("\nMenu\\SearchActions.lua\n", 1, true)
local searchAt = toc:find("\nMenu\\Search.lua\n", 1, true)
Check(registerAt and actionsAt and searchAt and registerAt < actionsAt and actionsAt < searchAt,
    "Suite search must load after page registration and the action inventory")
local source = Read(root .. "/MSUF_Suite_Options/Menu/Search.lua")
Check(source:find('if type(M.RegisterSearchProvider) ~= "function" then return end', 1, true),
    "the provider must register only where the MSUF menu has the hook")
Check(not source:find("pcall", 1, true), "no pcall in addon code")

------------------------------------------------------------------ host without the hook
do
    local P = { Suite = {}, M = {}, Tr = function(text) return text end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/Search.lua"))("MSUF_Suite_Options", P)
    Check(P.SearchRows == nil and P.searchRegistered == nil, "a menu without the hook got a provider")
end

------------------------------------------------------------------ one client, both addons
local World = assert(loadfile(classic .. "/tools/tests/client_world.lua"),
    "the Classic MSUF checkout is required next to the Suite (" .. classic .. ")")()
-- arg 2 (optional): "Forever" boots the WoW Forever client instead of Retail.
local flavor = arg[2] or "Mainline"
assert(flavor == "Mainline" or flavor == "Forever", "the Suite supports Retail and WoW Forever only")
local world = World.New(classic, flavor)
if searchHost ~= classic then
    -- Exercise the shipped Retail search engine with its matching index and data.
    -- The shared 7.0 client still supplies the widget routing and rendering its own pages require.
    local searchDir = searchHost .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/"
    local manifest = Read(searchDir .. "MSUF_Menu2_Search.xml")
    local files, loadFile = {}, world.LoadFile
    for name in manifest:gmatch('<Script%s+file="([^"]+)"') do files[name] = true end
    function world:LoadFile(path, addon, namespace)
        local name = addon == "MidnightSimpleUnitFrames_Options" and path:match("/Search/(MSUF_Menu2_Search_[%w_]+%.lua)$")
        if name then
            if not files[name] then return true end
            if not name:match("_Routing%.lua$") and not name:match("_Render%.lua$") and not name:match("_API%.lua$") then
                path = searchDir .. name
            end
        end
        return loadFile(self, path, addon, namespace)
    end
end
world:Boot()
local failure = world:FirstFailure()
Check(failure == nil, "MSUF did not boot: " .. tostring(failure and failure.file) .. " "
    .. tostring(failure and failure.message))
local env = world.env
-- The shared Forever fixture supplies only GetActiveSpecGroup. Its
-- client also exposes GetSpecialization (no current spec in this scenario).
env.C_SpecializationInfo.GetSpecialization = env.C_SpecializationInfo.GetSpecialization or function() return 0 end
-- Native visibility includes hidden ancestors. The shared fixture only
-- checks the widget itself, hiding warm search regressions across categories.
world.widgets.Methods.IsVisible = function(frame)
    while frame do
        if frame.IsShown and not frame:IsShown() then return false end
        frame = frame.GetParent and frame:GetParent()
    end
    return true
end
world.core.MSUF2.frame = { IsShown = function() return true end }
-- EditBox:SetTextInsets (the editor top bar's search field); the shared widget fixture lacks it.
world.widgets.Methods.SetTextInsets = world.widgets.Methods.SetTextInsets or function() end
-- The editor's Parts and Basics panels use the same native scroll frame as the host.
local scrollMethods = world.widgets.Methods
scrollMethods.SetScrollChild = scrollMethods.SetScrollChild or function(self, child) self.scrollChild = child end
scrollMethods.GetScrollChild = scrollMethods.GetScrollChild or function(self) return self.scrollChild end
scrollMethods.GetVerticalScroll = scrollMethods.GetVerticalScroll or function(self) return self.verticalScroll or 0 end
scrollMethods.SetVerticalScroll = scrollMethods.SetVerticalScroll or function(self, offset)
    if self.verticalScroll == offset then return end
    self.verticalScroll = offset
    local changed = self:GetScript("OnVerticalScroll")
    if changed then changed(self, offset) end
end
env.InCombatLockdown = function() return false end
env.UnitAffectingCombat = function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
local getCVar = env.C_CVar.GetCVar
env.C_CVar.GetCVar = function(name) if name == "combinedBags" then return "1" end return getCVar(name) end
local missing, disabled = {}, {}
local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
env.C_AddOns = {
    GetAddOnMetadata = function() return nil end,
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil and not missing[name] end,
    GetAddOnEnableState = function(name) return disabled[name] and 0 or 2 end,
    LoadAddOn = function(name)
        local support = dofile(root .. "/tools/tests/suite_test_support.lua")
        if support.LoadLocaleAddon(root, name, env) then loaded[name] = true; return true end
        return false, "MISSING"
    end,
    GetNumAddOns = function() return 0 end,
}
local function LoadAddOn(addon, namespace)
    for line in Read(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc"):gmatch("[^\n]+") do
        line = line:match("^%s*(.-)%s*$")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
            Check(ok, addon .. "/" .. line .. ": " .. tostring(message))
        end
    end
    loaded[addon] = true
end
LoadAddOn("MSUF_Suite", {})
local Suite = env.MSUFSuite
Check(Suite.Database.Initialize(nil), "Suite test profile did not initialize")
for _, id in ipairs(Suite.SuiteOrder) do Suite.Suite.Config(id).enabled = true end
Suite.Skin.enabled = true
local P = {}
local collectors,collectionCalls={},{}
local beginSuite, contextSuite, beginBars
local nativeRegister=world.core.MSUF2.RegisterSearchProvider
world.core.MSUF2.RegisterSearchProvider=function(name,collect,contextChanged,begin)
    if name:match("^MSUF_Suite") then
        local source=collect
        collect=function()
            collectionCalls[name]=(collectionCalls[name] or 0)+1
            return source()
        end
        collectors[name]=collect
        if name == "MSUF_Suite" then beginSuite, contextSuite = begin, contextChanged end
        if name == "MSUF_Suite.DataTexts.01" then beginBars = begin end
        if begin then
            local start = begin
            begin = function()
                collectionCalls[name] = (collectionCalls[name] or 0) + 1
                return start()
            end
        end
    end
    return nativeRegister(name,collect,contextChanged,begin)
end
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, LoadAddOn)
LoadAddOn("MSUF_Suite_Options", P)
Check(world.core.MSUF2.Search._CoreAPI.GetSearchProviderCache() == nil, "Suite rows were collected at load instead of on the first search")
-- Missing native editors leave the host's own search index usable on both synchronous and sliced paths.
do
    local actual, denied = env.C_AddOns.LoadAddOn, 0
    local chat, messages = env.DEFAULT_CHAT_FRAME, {}
    env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) messages[#messages + 1] = text end }
    env.C_AddOns.LoadAddOn = function(name, ...)
        if name == "MSUF_Suite_EditorContent" then denied = denied + 1 return false, "MISSING" end
        return actual(name, ...)
    end
    Check(#collectors.MSUF_Suite() == 0 and denied == 1, "an unavailable editor must contribute no Suite search rows")
    Check(#P.SearchRows() == 0, "direct Suite search touched missing editor helpers")
    if beginSuite then
        local rows, done = beginSuite()(function() return false end)
        Check(done and #rows == 0, "an unavailable editor stalled the cooperative host search")
    end
    local search = world.core.MSUF2.Search._CoreAPI
    local rows = search.GetSearchRecords()
    if search.WhenIndexReady and #rows == 0 then
        local ready = false
        Check(search.WhenIndexReady(function() ready = true end), "host search did not start")
        for _ = 1, 1000 do
            if ready then break end
            world.widgets:RunTimers(1000)
        end
        Check(ready, "optional editor failure prevented Core search from finishing")
        rows = search.GetSearchRecords()
    end
    local coreResult
    for _, row in ipairs(rows) do
        if row.key == "uf_player" and row.kind == "page" then coreResult = true break end
    end
    Check(coreResult, "optional editor failure suppressed Core search results")
    Check(#messages == 1 and messages[1]:find("MSUF_Suite_EditorContent", 1, true), "missing companion diagnostics repeated")
    env.DEFAULT_CHAT_FRAME = chat
    env.C_AddOns.LoadAddOn = actual
    Check(contextSuite(), "the restored native editor did not invalidate the empty Suite partition")
    local append = assert(P.AppendEditorSearchRows)
    P.AppendEditorSearchRows = nil
    Check(#collectors.MSUF_Suite() == 0 and #P.SearchRows() == 0,
        "an incomplete editor companion must leave the external Suite partition empty")
    P.AppendEditorSearchRows = append
    P.InvalidateSearch()
end
for _, feature in ipairs(P.QualityOfLifeSearchFeatures or {}) do
    Suite.Suite.Config(feature.id)[feature.switch] = true
end

-- Old hosts collect synchronously. A newer host may drop a partial build and
-- restart with changed configuration; siblings must never see partial shards.
do
    Check(type(beginSuite) == "function", "Suite has no cooperative provider")
    local base = collectors.MSUF_Suite()
    local firstBar = collectors["MSUF_Suite.DataTexts.01"]
    local bars, step = firstBar(), beginSuite()
    local function AlwaysDue() return true end
    for i = 1, 8 do
        local rows, done = step(AlwaysDue)
        Check(not rows and not done and firstBar() == bars, "partial build published a shard")
    end
    step = nil
    local config = Suite.Suite.Config("chat")
    local saved = config.enabled
    config.enabled = not saved
    Check(contextSuite(), "external module change was missed during a partial build")
    config.enabled = saved
    step = beginSuite()
    local polls, batches, done = 0, 0
    local function Due()
        polls = polls + 1
        return polls % 23 == 0
    end
    local rows
    repeat
        rows, done = step(Due)
        batches = batches + 1
        Check(done or not rows and firstBar() == bars, "incomplete replacement escaped the provider")
    until done or batches > 5000
    Check(done and batches > 1 and #rows == #base and #firstBar() == #bars, "cooperative provider lost rows")
    for i, row in ipairs(rows) do
        local previous = base[i]
        Check(not previous.searchResultData and not row.searchResultData, "legacy host retained duplicate editor metadata")
        Check(row.pageKey == previous.pageKey and row.kind == previous.kind and row.label == previous.label
            and row.controlId == previous.controlId and row.settingKey == previous.settingKey,
            "cooperative and synchronous rows differ at " .. i)
    end
    -- A suspended host can abandon the generation between the base and its siblings.
    -- The next generation and synchronous readers must not inherit that partition.
    local previous = firstBar()
    local function NeverDue() return false end
    local scratch = {}
    local built, complete = beginSuite()(NeverDue, scratch)
    Check(complete and #built == #base and firstBar() == previous, "a cooperative build replaced a legacy snapshot")
    Check(type(beginBars) == "function", "missing cooperative bar provider")
    local take = beginBars()
    local fresh, finished = take(NeverDue, scratch)
    Check(finished and #fresh == #previous and (#fresh == 0 or fresh ~= previous), "the sibling read a different generation")
    Check(#take(NeverDue, {}) == 0, "missing base returned stale bars")
    local append = P.AppendEditorSearchRows
    P.AppendEditorSearchRows = nil
    Check(#collectors.MSUF_Suite() == 0 and #firstBar() == 0, "unavailable editor leaked a previous partition")
    P.AppendEditorSearchRows = append
    Check(#collectors.MSUF_Suite() == #base, "base failed to restore after unavailability")
    -- Extra slots are generated from the bar templates. Check every configured
    -- bar's generated controls, including colors which have no setting key.
    local dataTexts = Suite.Suite.Config("dataTexts")
    local dataRows = {}
    for name, collect in pairs(collectors) do
        if name:match("^MSUF_Suite%.DataTexts%.") then
            for _, row in ipairs(collect()) do
                if row.suiteRuleKey then dataRows[row.suiteRuleKey] = true end
            end
        end
    end
    for _, bar in ipairs(Suite.DataTextBarIDs(dataTexts)) do
        for place = 7, Suite.DataTextSlotLimit do
            local slot = "bar" .. bar .. "Slot" .. place
            for _, field in ipairs(Suite.DataTextSlotSuffixes) do
                if field ~= "MenuLabel" and field ~= "Hidden" and field ~= "LabelMode" then
                    Check(dataRows[slot .. field], "search lost a generated data-text control: " .. slot .. field)
                end
            end
        end
    end
    Check(not contextSuite(), "unchanged first post-build context started another build")
end

-- QoL sorts its descriptors at first search. Mixed switches of one module
-- must retain their individual identities across sorts, removals and reuse.
do
    local all, seen, left, right = P.QualityOfLifeSearchFeatures, {}
    for _, feature in ipairs(all) do
        local same = seen[feature.id]
        if same and same.switch ~= feature.switch then left, right = same, feature break end
        seen[feature.id] = feature
    end
    Check(left and right, "expected distinct switches of one module")
    local config = Suite.Suite.Config(left.id)
    local a, b = config[left.switch], config[right.switch]
    config[left.switch], config[right.switch] = false, true
    P.QualityOfLifeSearchFeatures = {left, right}
    contextSuite()
    P.QualityOfLifeSearchFeatures = {right, left}
    Check(not contextSuite(), "sorting the same switches invalidated the complete index")
    config[left.switch], config[right.switch] = true, false
    Check(contextSuite(), "opposite changes to two switches of one module were lost")
    P.QualityOfLifeSearchFeatures = {left}
    Check(contextSuite(), "removing one switch did not invalidate its rows")
    P.QualityOfLifeSearchFeatures = {right}
    Check(contextSuite(), "replacing a switch without changing length was missed")
    P.QualityOfLifeSearchFeatures = {}
    Check(contextSuite() and not contextSuite(), "empty feature list did not settle")
    P.QualityOfLifeSearchFeatures = all
    config[left.switch], config[right.switch] = a, b
    contextSuite()
end

-- Disabling a module/feature keeps its supported settings and enable switch
-- discoverable without changing configuration (cold or visited page).
do
    local chat = Suite.Suite.Config("chat")
    chat.enabled = false
    Check(P.SearchRowAvailable("suite_chat", "msufsuite.chat.enabled", {
        kind = "toggle", suiteModuleId = "chat",
    }), "a disabled module's enable switch disappeared from cold search")
    Check(P.SearchRowAvailable("suite_chat", "msufsuite.chat.enabled", { kind = "toggle" }),
        "a disabled module's enable switch disappeared from visited-page search")
    Check(P.SearchRowAvailable("suite_chat", "msufsuite.chat.fontSize", { kind = "slider" }),
        "a disabled module lost its detail settings")
    -- Shapes never turns on (settings only): its settings are found without "Off".
    local found, inactive = P.SearchRowAvailable("suite_shapes", "msufsuite.shapes.roundness", { kind = "slider" })
    Check(found and not inactive, "a Shapes setting is marked Off")
    P.ForgetAvailability()
    local page, switch, detail
    for _, row in ipairs(P.SearchRows()) do
        if row.pageKey == "suite_chat" then
            if row.kind == "page" then
                page = row
            elseif row.settingKey == "msufsuite.chat.enabled" then
                switch = row
            elseif row.suiteModuleId == "chat" then
                detail = detail or row
                Check(row.section and row.section:find(P.Tr("Off"), 1, true), "disabled detail lacks Off context")
            end
        end
    end
    Check(page and switch and detail, "disabled chat lost its page, switch or details")
    chat.enabled = true

    local protection = Suite.Suite.Config("releaseProtection")
    protection.enabled = false
    Check(P.SearchRowAvailable("suite_qualityOfLife", "msufsuite.releaseProtection.enabled", { kind = "toggle" })
        and P.SearchRowAvailable("suite_qualityOfLife", "msufsuite.releaseProtection.modifier", { kind = "dropdown" }),
        "disabled release protection must remain searchable through its enable switch")
    protection.enabled = true

    local checkedFeature = false
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures or {}) do
        if feature.switch ~= "enabled" then
            local config = Suite.Suite.Config(feature.id)
            config[feature.switch] = false
            Check(P.SearchRowAvailable("suite_qualityOfLife",
                "msufsuite." .. feature.id .. "." .. feature.switch, { kind = "toggle" }),
                "a disabled QoL feature's switch disappeared from visited-page search")
            config[feature.switch] = true
            checkedFeature = true
            break
        end
    end
    Check(checkedFeature, "the QoL fixture had no independent feature switch")

    -- Skinning switched off keeps its page and the switch that turns it on.
    local skinBeforeSearch, skinLoadedBefore = env.MapkoSkin, loaded.MSUF_Suite_Skin
    Suite.Skin.enabled = false
    Check(P.SearchRowAvailable("suite_skin", "msufsuite.skin.enabled", { kind = "toggle" })
        and P.SearchRowAvailable("suite_skin", nil, { kind = "page" })
        and P.SearchRowAvailable("suite_skin", "msufsuite.skin.font.path", { kind = "textinput" }),
        "Skinning that is off lost its page, switch or details")
    -- Pattern v2: the editor registry feeds the rows (Skinning's parts and
    -- settings, no catalog identity); old section ids land through its legacy table.
    local skinSwitch
    for _, row in ipairs(P.SearchRows()) do
        if row.settingKey == "msufsuite.skin.enabled" then skinSwitch = row end
    end
    Check(skinSwitch, "Skinning that is off lost its cold enable switch")
    local coldSections, registry = {}, P.EditorRegistry.Get("skinning")
    for _, row in ipairs(P.SkinSearchRows()) do
        if row.kind == "section" then coldSections[row.sectionId] = true end
    end
    for _, suffix in ipairs({ "basic", "material", "shape", "fonts", "icons", "window_controls",
        "windows", "coverage" }) do
        Check(registry and registry.LegacySection("suite_skin_" .. suffix), "unloaded Skin lost its real section: " .. suffix)
    end
    Check(coldSections.suite_hud_characterPanel_equipment,
        "unloaded Skin lost its Character and equipment route under HUD")
    Check(loaded.MSUF_Suite_Skin == skinLoadedBefore and env.MapkoSkin == skinBeforeSearch, "cold search loaded the Skin engine")
    Suite.Skin.enabled = true

    -- A module this client cannot run (its AddOn is off in Blizzard's list)
    -- offers neither its page nor its switch.
    disabled.MSUF_Suite_Chat = true
    P.ForgetAvailability()
    Check(not P.SearchRowAvailable("suite_chat", "msufsuite.chat.enabled", { kind = "toggle" })
        and P.SearchRowAvailable("suite_chat", nil, { kind = "page" }),
        "Chat styling must disappear while independent keyword tools retain the page")
    disabled.MSUF_Suite_Chat = nil
    P.ForgetAvailability()
    -- The Macros page is gone (2026-12-19); consumable macros are a Quality of Life feature.
    disabled.MSUF_Suite_QualityOfLife = true
    P.ForgetAvailability()
    Check(not P.SearchRowAvailable("suite_qualityOfLife", "msufsuite.macroBuilder.enabled", { kind = "toggle" }),
        "the consumable macros switch stayed usable with Quality of Life disabled")
    for _, row in ipairs(P.SearchRows()) do
        Check(row.pageKey ~= "suite_macros", "cold search still offers the removed Macros page")
    end
    disabled.MSUF_Suite_QualityOfLife = nil
    P.ForgetAvailability()
end

local M = world.core.MSUF2
local hostSearch = M.Search._CoreAPI
local api = setmetatable({}, { __index = hostSearch })
-- The current host indexes in slices. Drive those slices as the open menu does.
function api.GetSearchRecords()
    local rows = hostSearch.GetSearchRecords()
    if not hostSearch.WhenIndexReady or #rows > 0 or env.InCombatLockdown() then return rows end
    local ready
    if not hostSearch.WhenIndexReady(function() ready = true end) then return rows end
    for _ = 1, 1000 do
        if ready then return hostSearch.GetSearchRecords() end
        world.widgets:RunTimers(1000)
    end
    error("search index did not complete")
end
function api.SearchPages(query)
    api.GetSearchRecords()
    return hostSearch.SearchPages(query)
end
do
    local config = Suite.Suite.Config("dataTexts")
    local original = Suite.CopyValue(config)
    local spec = Suite.SuiteCatalog.dataTexts
    local controlCount = #spec.controls
    Check(not P.SearchRowAvailable("suite_dataTexts", "msufsuite.dataTexts.bar4Name", {kind="textinput"}),
        "an unconfigured bar retained a visited-page search setting")
    for key, value in pairs(Suite.DataTextBarCreationValues(config, 13)) do config[key] = value end
    Suite.Suite.Normalize(Suite.DB)
    config.bar13Name = "Raid Analysis"
    -- Place 12 holds data (a bar lists its places with data and the next free one); the bar has its
    -- own style, so its own style keys are its settings.
    config.bar13Slot12, config.bar13StyleOverride = Suite.DataTextSourceIndex.clock, true
    local found, stale, action, hideSwitch
    local directActions = { duplicate = "Duplicate bar" }
    local deleteBars
    local actionId = P.Meta("suite_dataTexts", "dataTexts", "bar13.manage", "action", "suite_dataTexts_bar13").controlId
    -- The editor shell (pattern v2): a setting routes to its part and group; the bar is the
    -- setting key's scope. A bar with its own style finds its own style keys (bar13FontSize) on
    -- its tab; the shared keys stay on All bars (P3, owner 2026-12-01).
    local expectedTargets = {
        bar13Name = "suite_dataTexts_bar_look",
        bar13Width = "suite_dataTexts_bar_size",
        bar13Visibility = "suite_dataTexts_visibility_shown",
        bar13LoadCondHideInCombat = "suite_dataTexts_visibility_shown",
        bar13Slot1 = "suite_dataTexts_place1_data",
        bar13Slot12 = "suite_dataTexts_place12_data",
        bar13Slot12Scale = "suite_dataTexts_place12_size",
        bar13FontSize = "suite_dataTexts_text_text",
        bar13BackgroundOpacity = "suite_dataTexts_background_colors",
    }
    for _, row in ipairs(P.SearchRows()) do
        if row.controlId == actionId then action = row end
        if row.controlId == P.Meta("suite_dataTexts", "dataTexts", "action.deleteBars", "action").controlId then
            deleteBars = row
        end
        if row.settingKey == "msufsuite.dataTexts.bar13Enabled" then hideSwitch = row end
        for key, label in pairs(directActions) do
            local wanted = P.Meta("suite_dataTexts", "dataTexts", "bar13." .. key, "action", "suite_dataTexts_bar13").controlId
            if row.controlId == wanted then
                Check(row.label == P.Tr(label) and row.sectionId == "suite_dataTexts_bar13", "direct bar action has wrong label or route")
                directActions[key] = nil
            end
        end
        Check(not (row.controlId and row.sectionId == "suite_dataTexts_bar4"), "cold actions indexed an unconfigured bar")
        if row.settingKey == "msufsuite.dataTexts.bar13Name" then found = row end
        if row.settingKey == "msufsuite.dataTexts.bar4Name" then stale = row end
        local ruleKey = row.settingKey and row.settingKey:match("^msufsuite%.dataTexts%.(.+)$")
        if ruleKey and expectedTargets[ruleKey] then
            Check(row.sectionId == expectedTargets[ruleKey], "DataTexts rule routed to the wrong editor section: " .. ruleKey)
            expectedTargets[ruleKey] = nil
        end
    end
    Check(found and not stale, "cold search did not match the dynamically configured bar inventory")
    Check(action and action.sectionId == "suite_dataTexts_bar13", "cold search omitted the exact dynamic manage action")
    Check(action.label == P.Tr("Apply preset to this bar") and next(directActions) == nil,
        "configured bar preset and duplicate actions must open from their exact result")
    local removeAlias
    for _, word in ipairs(deleteBars and deleteBars.keywords or {}) do
        if word == "Remove bar" then removeAlias = true end
    end
    Check(deleteBars and deleteBars.label == P.Tr("Delete bars") and removeAlias,
        "Remove bar must open the top bar's Delete bars picker")
    local hideAlias = false
    for _, word in ipairs(hideSwitch and hideSwitch.keywords or {}) do if word == "Hide bar" then hideAlias = true end end
    Check(hideAlias, "Hide bar search no longer resolves to its enable switch")
    for _, word in ipairs(action.keywords) do Check(word ~= "Hide bar", "Hide bar still points to the preset action") end
    Check(next(expectedTargets) == nil, "DataTexts cold search omitted an editor rule: " .. tostring(next(expectedTargets)))
    local named = false
    for _, keyword in ipairs(found.keywords) do if keyword == "Raid Analysis" then named = true end end
    Check(named, "configured bar name is missing from its setting search words")
    for key, value in pairs(Suite.DataTextBarRemovalValues(config, 13)) do config[key] = value end
    Check(not P.SearchRowAvailable("suite_dataTexts", found.settingKey, {providerRow=found}),
        "a removed bar remained available through an already cached search row")
    Check(not P.SearchRowAvailable("suite_dataTexts", nil, {providerRow=action}), "removed bar retained its cached action")
    Check(not P.SearchRowAvailable("suite_dataTexts", nil, {kind="button",sectionId="suite_dataTexts_bar13"}), "removed bar retained a visited action")
    Check(#spec.controls == controlCount, "dynamic bar search permanently grew the global control list")
    Suite.DB.suite.modules.dataTexts = original
end
Check(P.searchRegistered == true, "the Suite provider did not register")

local function Search(query) return api.SearchPages(query) end
do
    local chat = P.EditorRegistry.Module("chat")
    local target
    for _, result in ipairs(Search("Tabs inside chat frame")) do
        if result.exactTarget and result.exactTarget.settingKey == "msufsuite.chat.tabPanel" then
            target = result.exactTarget
            break
        end
    end
    assert(target, "missing Chat tab panel search target")
    local function KeepsCheckbox(hit)
        local _, focus = chat.searchHost.ResolveTarget(chat.page, hit)
        focus = focus or hit
        return focus.settingKey == hit.settingKey and focus.controlId == hit.controlId
            and focus.controlPath == hit.controlPath and focus.identityKey == hit.identityKey
    end
    local warm = P.Meta(chat.page, "chat", "tabPanel", "setting", target.sectionId)
    Check(KeepsCheckbox(target) and KeepsCheckbox(warm),
        "Boxes stole the separate Tabs inside chat frame checkbox under Place and size")
    local map = P.EditorRegistry.Module("minimap")
    local clock = P.Meta(map.page, "minimap", "infoClockSource", "setting", map.search.EntryFor("infoClockSource").sectionId)
    local _, tile = map.searchHost.ResolveTarget(map.page, clock)
    Check(tile and tile.suiteRevealKey == "infoClockSource" and not tile.controlId and not tile.settingKey,
        "clock source tiles kept a nonexistent dropdown target")
end
do
    local expected = { ["action.auraSpec"] = "dropdown", ["action.auraSuggestion"] = "dropdown",
        ["action.auraCustom"] = "textinput", ["action.auraSample"] = "dropdown" }
    local found = {}
    for _, row in ipairs(P.SearchRows()) do
        for key, kind in pairs(expected) do
            local meta = P.Meta("suite_nameplates", "nameplates", key, "action", "suite_nameplates_auraWorkspace")
            if row.controlId == meta.controlId then
                Check(row.kind == kind and row.sectionId == meta.sectionId, "DoT search lost its real control: " .. key)
                found[key] = true
            end
        end
    end
    for key in pairs(expected) do Check(found[key], "cold search omitted the DoT editor control: " .. key) end
end
Check(Suite.SuiteCatalog.partyEffects == nil, "retired Celebrations remains in the catalog")
for _, query in ipairs({ "Celebrations", "When you or your pet cast Bloodlust", "Bloodlust" }) do
    for _, record in ipairs(Search(query)) do
        local key = record.exactTarget and record.exactTarget.settingKey
        Check(not key or not key:find("msufsuite.partyEffects.", 1, true), "search exposed retired Celebrations")
    end
end
local function CheckReleaseSearch(stage)
    for _, query in ipairs({ "release", "release protection", "freilassen", "releasen schutz", "geist freilassen", "release-schutz" }) do
        local found
        for index, record in ipairs(Search(query)) do
            if index <= 6 and record.key == "suite_qualityOfLife" and record.exactTarget
                and record.exactTarget.settingKey == "msufsuite.releaseProtection.enabled" then
                found = record
                break
            end
        end
        Check(found and (not found.provided
            or found.exactTarget.sectionId == "suite_qualityOfLife_releaseProtection_release_protection"),
            stage .. " search did not find the exact release protection switch: " .. query)
    end
end
local function CheckGlimmerSearch(stage)
    local first
    for _, query in ipairs({ "Glimmer", "Questhelp", "Questhelper", "Funkeln", "Questobjekte", "Sammelobjekte" }) do
        local found
        for index, record in ipairs(Search(query)) do
            if record.exactTarget and record.exactTarget.settingKey == "msufsuite.glimmer.enabled" then
                Check(flavor == "Forever", stage .. " exposed Glimmer in Retail")
                if index <= 6 and record.key == "suite_qualityOfLife" then found = record end
            end
        end
        if flavor == "Forever" then Check(found, stage .. " missed Glimmer: " .. query) end
        first = first or found
    end
    return first
end
local function CheckDeathSearch(stage)
    local first
    for _, query in ipairs({ "death announcer", "death announce", "death announcements", "death alert",
        "Todesmelder", "Todesansage", "Todesmeldungen" }) do
        local found
        for index, record in ipairs(Search(query)) do
            if index <= 6 and record.key == P.QoLView.GetFeaturePage(P.QoLView.FindFeature("groupDeathAlert")) and record.exactTarget
                and record.exactTarget.settingKey == "msufsuite.groupDeathAlert.enabled" then
                found = record
                break
            end
        end
        Check(found and (not found.provided
            or found.exactTarget.sectionId == "suite_qualityOfLife_groupDeathAlert_group_death_alert"),
            stage .. " search did not find the exact death announcer switch: " .. query)
        first = first or found
    end
    return first
end
local function Line(rec)
    return string.format("%s [%s] %s", tostring(rec.label), tostring(rec.kind), tostring(rec.hint))
end
local shown = {}
local function Show(query, count)
    local results = Search(query)
    local lines = {}
    for i = 1, math.min(count or 3, #results) do lines[#lines + 1] = "    " .. i .. ". " .. Line(results[i]) end
    shown[#shown + 1] = "  '" .. query .. "':\n" .. table.concat(lines, "\n")
    return results
end

------------------------------------------------------------------ pages by name and alias
local catalog = world.env.MSUFSuite.SuiteCatalog
local PAGE_QUERIES = {
    { "minimap", "suite_minimap" }, { "nameplate", "suite_nameplates" }, { "nameplates", "suite_nameplates" },
    { "cooldown manager", "suite_cooldownManager" }, { "cdm", "suite_cooldownManager" },
    { "buff reminders", "suite_buffReminders" }, { "buff reminder", "suite_buffReminders" },
    { "chat", "suite_chat" }, { "bags", "suite_bags" }, { "action bars", "suite_actionbars" },
    { "action bar", "suite_actionbars" }, { "damage meter", "suite_damageMeter" }, { "meter", "suite_damageMeter" },
    { "data text", "suite_dataTexts" }, { "data texts", "suite_dataTexts" }, { "skinning", "suite_skin" },
    { "skin", "suite_skin" }, { "quality of life", "suite_qualityOfLife" }, { "qol", "suite_qualityOfLife" },
    -- Words only the provider knows (no title or alias holds them).
    { "hotbar", "suite_actionbars" }, { "name plates", "suite_nameplates" }, { "dps meter", "suite_damageMeter" },
}
-- "skin" is also the start of MSUF 7.0's own Icon Skins controls ("Skin", "Skin Alpha (%)"), and the
-- host ranks its exact control label above any provider page (provider keywords only add haystack
-- text). Those host rows may come first; the Suite page is the first result of any other page.
local HOST_LABELS = { skin = { key = "icon_skins", prefix = "Skin" } }
for _, case in ipairs(PAGE_QUERIES) do
    local results, at = Show(case[1]), 1
    local host = HOST_LABELS[case[1]]
    while host and results[at] and results[at].key == host.key
        and tostring(results[at].label):sub(1, #host.prefix) == host.prefix do at = at + 1 end
    local first = results[at]
    Check(first and first.key == case[2], "'" .. case[1] .. "' opens " .. tostring(first and first.key)
        .. " first, not " .. case[2])
end
for _, query in ipairs({ "mythic plus", "mythic+", "m+", "m+ mythic plus" }) do
    local results = Search(query)
    local timer
    for i = 1, math.min(6, #results) do
        local rec = results[i]
        if rec.key == "suite_hud" and rec.label == "Mythic+ settings" then timer = rec end
    end
    if flavor == "Mainline" then
        Check(timer and timer.route and timer.route.accordion["suite_hud:suite_hud_objectives_content"],
            "'" .. query .. "' did not put the timer section in the search palette")
        Check(timer.hint:find("^MSUF Suite > "),
            "'" .. query .. "' did not identify the Suite in its result breadcrumbs")
    else
        Check(not timer, "'" .. query .. "' exposed Retail-only HUD options")
    end
end
Check(api.GetSearchProviderCache().skipped == 0, "the host skipped Suite rows as malformed")
CheckReleaseSearch("unopened page")
CheckDeathSearch("unopened page")
CheckGlimmerSearch("unopened page")

-- Every alias of every page is a search word of that page (Register.lua only
-- fills M.ALIASES). Quality of Life aliases name features of both clients;
-- its features' own switch rows carry their words instead.
local pageRecords = {}
for _, rec in ipairs(api.GetSearchRecords()) do
    if rec.kind == "page" then pageRecords[rec.key] = rec end
end
local normalize = M.Search.Text.NormalizeSearchText
for _, page in ipairs(P.pages) do
    local rec = Check(pageRecords[page.key], "no page record for " .. page.key)
    for _, alias in ipairs(page.key ~= "suite_qualityOfLife" and page.aliases or {}) do
        Check((" " .. rec.haystack .. " "):find(" " .. normalize(alias) .. " ", 1, true),
            "alias '" .. alias .. "' is not a search word of " .. page.key)
    end
end

-- A disabled module of a shared page stays findable through its own switch
-- (through the host cache, after a controller setter); its settings leave.
do
    for _, id in ipairs({"announcements", "afkScreen"}) do
        Check(Suite.Suite.Set(id, "enabled", false), "could not disable HUD sibling: " .. id)
    end
    for _, case in ipairs({ {"announcements", "announcements"}, {"afk screen", "afkScreen"} }) do
        local switch
        for _, row in ipairs(Search(case[1])) do
            if row.key == "suite_hud" and row.exactTarget
                and row.exactTarget.settingKey == "msufsuite." .. case[2] .. ".enabled" then switch = row end
        end
        Check(switch, "a disabled HUD module lost its enable switch in search: " .. case[1])
    end
    local activeSibling
    for _, row in ipairs(api.GetSearchRecords()) do
        local key = row.exactTarget and row.exactTarget.settingKey
        if key == "msufsuite.objectives.width" then activeSibling = row end
        if key == "msufsuite.announcements.zone" then
            Check(P.SearchRowAvailable(row.key, key, row), "disabled HUD detail became unavailable")
        end
    end
    Check(activeSibling, "active HUD sibling disappeared")
    for _, id in ipairs({"announcements", "afkScreen"}) do
        Check(Suite.Suite.Set(id, "enabled", true), "could not reenable HUD sibling: " .. id)
    end
end

-- The page-name query opens the Suite page. The icon query names the Core
-- control shown in Miscellaneous; older hosts expose its own icon help.
local minimap = Search("minimap")
Check(minimap[1].kind == "page" and minimap[1].hint:find("^MSUF Suite > "),
    "the Suite Minimap page result does not say it is the Suite's: " .. Line(minimap[1]))
local msufIcon = false
for _, rec in ipairs(Search("minimap icon")) do
    if rec.key == "opt_misc" and rec.label:lower():find("minimap icon", 1, true) then
        msufIcon = not rec.exactTarget or rec.exactTarget.settingKey == "general.showMinimapIcon"
        if msufIcon then break end
    end
end
Check(msufIcon, "'minimap icon' lost MSUF's own minimap icon result")
Check(Show("enable minimap", 4)[1] ~= nil, "'enable minimap' found nothing")
local suiteFaq = false
for _, rec in ipairs(Search("enable minimap")) do
    if rec.kind == "faq" and rec.key == "suite_minimap" then suiteFaq = true end
end
Check(suiteFaq, "'enable minimap' answers only with MSUF's minimap icon help")
-- The FAQ answers how to turn the module on, so it stays while the module is off.
Check(Suite.Suite.Set("minimap", "enabled", false), "could not switch the Suite minimap off")
suiteFaq = false
for _, rec in ipairs(Search("enable minimap")) do
    if rec.kind == "faq" and rec.key == "suite_minimap" then suiteFaq = true end
end
Check(suiteFaq, "'enable minimap' lost the Suite answer while the Suite minimap is off")
Check(Suite.Suite.Set("minimap", "enabled", true), "could not switch the Suite minimap on")
Show("suite", 3)
Show("modules", 5)

------------------------------------------------------------------ settings of unopened pages
local size = Show("minimap size")[1]
Check(size and size.key == "suite_minimap" and size.kind == "slider" and size.provided
    and size.exactTarget and size.exactTarget.settingKey == "msufsuite.minimap.size",
    "'minimap size' does not lead to the Suite control: " .. tostring(size and Line(size)))
-- Pattern v2: the Minimap editor's breadcrumb names the page, the part and the
-- part's group that hold the setting (the editor registry places each key).
local minimapRegistry = P.EditorRegistry.Get("minimap")
local function EditorPlace(key)
    local part, group = minimapRegistry.PartOf(key)
    Check(part and group, "the Minimap editor does not place " .. key)
    return part, group
end
local sizePart, sizeGroup = EditorPlace("size")
Check(size.hint:find("> Minimap > " .. M.Tr(minimapRegistry.Label(sizePart)) .. " > " .. M.Tr(sizeGroup.title), 1, true)
    and size.exactTarget.sectionId == minimapRegistry.SectionId(sizePart, sizeGroup),
    "the setting breadcrumb lost its page, part or group: " .. size.hint)
local border = Show("minimap border color")[1]
-- Classic MSUF routes a color row to its part and group; Main MSUF anchors on
-- the breadcrumb (owner rule: a color lands on the part's color shortcut).
local borderPart, borderGroup = EditorPlace("borderColor")
Check(border and border.key == "suite_minimap" and border.kind == "color" and (border.exactTarget
    and border.exactTarget.sectionId == minimapRegistry.SectionId(borderPart, borderGroup)
    or border.exactTarget == nil and border.anchorFallback == M.Tr(minimapRegistry.Label(borderPart)) .. " > " .. M.Tr(borderGroup.title)),
    "a Suite color must lead to its part's color shortcut")

-- Hidden rules stay out.
for _, rec in ipairs(Search("blizzard layout imported")) do
    Check(not (rec.provided and rec.label == "Blizzard layout imported"), "a hidden rule became a search row")
end

-- The scoped editor owns an independent physical size and breadcrumb for each
-- available action bar. Keep each bar selectable exactly once from cold search.
local buttonSizes = {}
for _, rec in ipairs(Search("button size")) do
    if rec.provided and rec.key == "suite_actionbars" and rec.label == "Button size" then
        local target = rec.exactTarget or rec.providerRow
        local key = target and target.settingKey
        local index = key and tonumber(key:match("^msufsuite%.actionbars%.bar(%d+)Size$"))
        Check(index and index >= 1 and index <= Suite.ActionBarCount and not buttonSizes[index],
            "ambiguous or duplicate action-bar Button size: " .. tostring(key))
        Check(target.sectionId == "suite_actionbars_actionBar_size", "Button size lost its editor group: " .. key)
        buttonSizes[index] = true
    end
end
for index = 1, Suite.ActionBarCount do
    Check(buttonSizes[index], "the action bar's Button size disappeared from search: " .. index)
end

------------------------------------------------------------------ installed modules only
local rows = P.SearchRows()
do
    -- Every switch result switches from the list (owner, search rebuild 2026-12-18), never another kind.
    local battle, switches, other = nil, 0, nil
    for _, row in ipairs(rows) do
        if row.searchSwitch then
            Check(row.kind == "toggle", "non-switch result exposed a write")
            switches = switches + 1
            if row.suiteModuleId == "battleRes" and row.suiteQoLFeature then battle = row end
            if not other and row.suiteSwitchModule and row:searchSwitch() ~= nil then other = row end
        elseif row.kind == "toggle" and row.settingKey and row.settingKey:match("^msufsuite%.") then
            local id, key = row.settingKey:match("^msufsuite%.([^.]+)%.(.+)$")
            local rule = P.catalog[id] and P.catalog[id].rules[key]
            Check(not (rule and type(rule.default) == "boolean" and not rule.choices), "switch result without On/Off: " .. row.settingKey)
        end
    end
    Check(switches > 500, "too few switch results switch from the list: " .. switches)
    Check(other, "no editor switch result reads its state")
    if other then
        local id, key = other.suiteSwitchModule, other.suiteSwitchKey
        local was = other:searchSwitch()
        Check(other:searchSwitch(not was) == not was and (P.Get(id, key) == true) ~= was, "rule switch did not write " .. key)
        Check(other:searchSwitch(was) == was, "rule switch did not restore " .. key)
    end
    if flavor == "Forever" then
        Check(not battle, "Retail combat res switch exposed on Forever")
    else
        Check(battle, "missing combat res switch")
        local was = P.Get("battleRes", "enabled")
        Check(battle:searchSwitch() == was and P.Get("battleRes", "enabled") == was, "reading the switch wrote a setting")
        local original = P.Combat
        P.Combat = function() return true end
        battle:searchSwitch(not was)
        Check(P.Get("battleRes", "enabled") == was, "switch ignored the combat edge")
        P.Combat = original
        Check(battle:searchSwitch(not was) == not was, "switch failed to change combat res")
        Check(battle:searchSwitch(was) == was, "switch failed to restore combat res")
    end
end
do
    local specialization
    for _, row in ipairs(rows) do
        Check(row.suiteModuleId ~= "mapQuickSwitch", "search still exposes the retired QoL module")
        if row.settingKey == "msufsuite.minimap.specButton" then specialization = row end
    end
    if flavor == "Forever" then
        Check(not specialization, "Forever search exposed Retail specialization settings")
    else
        local part, group = minimapRegistry.PartOf("specButton")
        Check(specialization and specialization.pageKey == "suite_minimap" and part and part.key == "specialization"
            and specialization.sectionId == minimapRegistry.SectionId(part, group),
            "specialization search must target the exact Minimap editor part")
    end
end
local expectedQolRows, expectedQolPages, expectedQolCount, expectedCategories = {}, {}, 0, {}
for _, feature in ipairs(Check(P.QualityOfLifeSearchFeatures,
    "the Quality of Life page did not publish its feature search inventory")) do
    local sectionId = "suite_qualityOfLife_" .. feature.id .. "_" .. feature.sections[1]
    Check(not expectedQolRows[sectionId] and not (P.Available(feature.id) and expectedQolRows[sectionId] == false),
        "duplicate Quality of Life feature inventory: " .. sectionId)
    if P.Available(feature.id) then
        expectedQolRows[sectionId] = "msufsuite." .. feature.id .. "." .. feature.switch
        expectedQolPages[sectionId] = P.QoLView.GetFeaturePage(feature)
        expectedQolCount = expectedQolCount + 1
        if expectedQolPages[sectionId] == "suite_qualityOfLife" then
            expectedCategories["suite_qualityOfLife_category_" .. feature.category] = true
        end
    end
end
Check(expectedQolRows.suite_qualityOfLife_macroBuilder_macro_builder == "msufsuite.macroBuilder.enabled",
    "consumable macros are missing from the Quality of Life search inventory")
local directQolRows, directQolCount, categoryRows = {}, 0, {}
for _, row in ipairs(rows) do
    if row.qolFeatureId then
        directQolCount = directQolCount + 1
        Check(row.kind == "toggle" and row.sectionId and not directQolRows[row.sectionId]
            and row.settingKey == expectedQolRows[row.sectionId] and row.pageKey == expectedQolPages[row.sectionId],
            "Quality of Life feature search has no unique exact toggle target: " .. tostring(row.sectionId))
        directQolRows[row.sectionId] = row
    elseif row.pageKey == "suite_qualityOfLife" and row.kind == "section"
        and type(row.sectionId) == "string"
        and row.sectionId:find("^suite_qualityOfLife_category_") then
        Check(not categoryRows[row.sectionId], "duplicate Quality of Life category search row")
        categoryRows[row.sectionId] = row
    end
end
Check(directQolCount == expectedQolCount, "search omitted Quality of Life feature switches: " .. directQolCount)
for sectionId in pairs(expectedQolRows) do
    Check(directQolRows[sectionId], "search omitted Quality of Life feature: " .. sectionId)
end
local categoryCount = 0
for _ in pairs(categoryRows) do categoryCount = categoryCount + 1 end
local expectedCategoryCount = 0
for sectionId in pairs(expectedCategories) do
    expectedCategoryCount = expectedCategoryCount + 1
    Check(categoryRows[sectionId], "search omitted an available Quality of Life category: " .. sectionId)
end
Check(categoryCount == expectedCategoryCount, "search kept a Quality of Life category without features: " .. categoryCount)
for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
    local sectionId = "suite_qualityOfLife_" .. feature.id .. "_" .. feature.sections[1]
    local expectedKey = expectedQolRows[sectionId]
    local exact
    for _, rec in ipairs(api.GetSearchRecords()) do
        if rec.provided and rec.key == expectedQolPages[sectionId] and rec.exactTarget
            and rec.exactTarget.settingKey == expectedKey
            and rec.exactTarget.sectionId == sectionId then
            exact = rec
            break
        end
    end
    if expectedKey then
        Check(exact, "indexed Quality of Life search target lost its stable feature route: " .. sectionId)
    else
        Check(not exact, "unavailable Quality of Life feature entered the index: " .. sectionId)
    end
end
local chatRows = 0
for _, row in ipairs(rows) do
    if row.pageKey == "suite_chat" and row.kind ~= "page" and row.kind ~= "faq" then chatRows = chatRows + 1 end
end
Check(chatRows > 0, "the chat page has no rows")
missing.MSUF_Suite_Chat = true
for _, row in ipairs(P.SearchRows()) do
    Check(row.suiteModuleId ~= "chat", "rows of a module that is not installed")
end
missing.MSUF_Suite_Chat = nil

-- Exercise the actual host cache through controller setters, addon availability
-- and profile activation. Calling the predicate alone cannot catch stale rows.
-- No page has been visited yet, so both hosts index provider rows only.
local function FindSetting(key)
    for _, record in ipairs(api.GetSearchRecords()) do
        if record.settingKey == key or record.exactTarget and record.exactTarget.settingKey == key then
            return record
        end
    end
end
-- Pattern v2: a setting routes to its editor part and group (<prefix><part>_<group>),
-- which the editor registry of its page tab places.
local function EditorSection(id, key)
    local registry = P.EditorRegistry.Get(id)
    if not registry then return nil end
    local part, group = registry.PartOf(key)
    return part and group and registry.SectionId(part, group)
end
do
    local style = FindSetting("msufsuite.characterPanel.mode")
    local styleSection = EditorSection("characterPanel", "mode")
    Check(style and style.key == "suite_hud" and style.exactTarget and styleSection
        and styleSection:find("^suite_hud_characterPanel_") and style.exactTarget.sectionId == styleSection,
        "Character Panel style must route to its exact control inside HUD")
    local toggle = FindSetting("msufsuite.characterPanel.enabled")
    local toggleSection = EditorSection("characterPanel", "enabled")
    Check(toggle and toggle.key == "suite_hud" and toggle.exactTarget and toggleSection
        and toggleSection:find("^suite_hud_characterPanel_") and toggle.exactTarget.sectionId == toggleSection,
        "Character Panel enable switch must route to its HUD feature card")
end
do
    local switches, byModule = {}, {}
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
        switches["msufsuite." .. feature.id .. "." .. feature.switch] = true
    end
    local function Identity(record)
        return table.concat({ record.key or "", record.kind or "", record.label or "",
            record.settingKey or record.exactTarget and record.exactTarget.settingKey or "",
            record.exactTarget and record.exactTarget.controlId or "", record.sectionId or "" }, "|")
    end
    for _, record in ipairs(api.GetSearchRecords()) do
        local row = record.providerRow or {}
        local key = record.settingKey or record.exactTarget and record.exactTarget.settingKey
        local id, field
        if key then id, field = key:match("^msufsuite%.([^.]+)%.(.+)$") end
        id = row.suiteModuleId or id
        if id and catalog[id] and record.kind ~= "page" and field ~= "enabled"
            and not row.suiteModuleSwitch and not switches[key] then
            byModule[id] = byModule[id] or {}
            byModule[id][#byModule[id] + 1] = Identity(record)
        end
    end
    local checked = 0
    for _, id in ipairs(Suite.SuiteOrder) do
        local details = byModule[id]
        if P.catalog[id].settingsOnly then
            Check(not FindSetting("msufsuite." .. id .. ".enabled"), "settings-only module gained a switch: " .. id)
            if id == "shapes" then
                for _, key in ipairs({ "family", "roundness", "slant", "lean", "windowsShape", "controlsShape", "aurasShape" }) do
                    local name = "msufsuite.shapes." .. key
                    local result = FindSetting(name)
                    local frames = Suite.HostBridge.FrameShapes()
                    if key == "aurasShape" and not (frames and frames.Label and frames.Label("auras")) then
                        Check(not result, "Aura shape without a host control")
                    else
                        local found, inactive = P.SearchRowAvailable("suite_shapes", name, result)
                        Check(result and result.key == "suite_shapes" and found and not inactive,
                            "missing or inactive Shapes control: " .. name)
                    end
                end
            end
        elseif details then
            local hadMaster = FindSetting("msufsuite." .. id .. ".enabled")
            Check(Suite.Suite.Set(id, "enabled", false), "could not disable " .. id)
            local indexed = {}
            for _, record in ipairs(api.GetSearchRecords()) do indexed[Identity(record)] = true end
            for _, identity in ipairs(details) do
                Check(indexed[identity], "disabled module lost a cold detail: " .. id .. " " .. identity)
            end
            if id == "nameplates" then
                -- Each plate kind's switch is its own toggle: the editor places it on that
                -- kind's tab (registry scope bits) and routes it to its part and group.
                local registry = P.EditorRegistry.Get("nameplates")
                for scope, key in pairs(Suite.NameplateExtensions.SkinKeys) do
                    local record = FindSetting("msufsuite.nameplates." .. key)
                    local _, bits = registry.Setting(key)
                    Check(record and record.kind == "toggle" and record.exactTarget
                        and record.exactTarget.sectionId == EditorSection("nameplates", key)
                        and registry.HasScope(bits, scope),
                        "disabled Nameplates lost its " .. scope .. " switch")
                end
            elseif hadMaster then
                Check(FindSetting("msufsuite." .. id .. ".enabled"), "disabled module lost its switch: " .. id)
            else
                local featureSwitches = 0
                for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
                    if feature.id == id then
                        local record = FindSetting("msufsuite." .. id .. "." .. feature.switch)
                        Check(record and record.kind == "toggle"
                            and (record.providerRow == nil or record.providerRow.suiteModuleSwitch),
                            "disabled aggregate module lost its feature switch: " .. id)
                        featureSwitches = featureSwitches + 1
                    end
                end
                Check(featureSwitches > 0, "module has neither a master nor a real feature switch: " .. id)
            end
            Check(Suite.Suite.Set(id, "enabled", true), "could not reenable " .. id)
            indexed = {}
            for _, record in ipairs(api.GetSearchRecords()) do indexed[Identity(record)] = true end
            for _, identity in ipairs(details) do
                Check(indexed[identity], "reenabled module lost a cold detail: " .. id .. " " .. identity)
            end
            checked = checked + 1
        end
    end
    Check(checked >= 20, "module filtering fixture covered too few available modules: " .. checked)
    Check(FindSetting("msufsuite.chat.fontSize"), "chat fixture has no font setting")
    disabled.MSUF_Suite_Chat = true
    P.Refresh()
    Check(not FindSetting("msufsuite.chat.fontSize"), "disabled addon retained cached details")
    disabled.MSUF_Suite_Chat = nil
    P.Refresh()
    Check(FindSetting("msufsuite.chat.fontSize"), "available addon did not regain its details")

    local original = Suite.Database.GetActiveProfileName()
    Check(Suite.Database.Create("Search disabled module", true), "could not create test profile")
    Suite.Database.GetProfile("Search disabled module").suite.modules.chat.enabled = false
    Check(Suite.Database.Activate("Search disabled module"), "could not activate test profile")
    Check(FindSetting("msufsuite.chat.fontSize"), "disabled profile lost supported module details")
    Check(FindSetting("msufsuite.chat.enabled"), "profile activation hid the module switch")
    Check(Suite.Database.Activate(original), "could not restore test profile")
    Check(FindSetting("msufsuite.chat.fontSize"), "profile restoration did not rebuild search")
    local config = Suite.Suite.Config("dataTexts")
    local saved = Suite.CopyValue(config)
    local count = #catalog.dataTexts.controls
    local hadPage = M.cache and M.cache.suite_dataTexts
    for _,id in ipairs(Suite.DataTextBarIDs(config)) do
        Check(Suite.Suite.SetMany("dataTexts",Suite.DataTextBarRemovalValues(config,id)), "could not clear configured bar inventory")
    end
    local ids = {400000}
    for id=13,31 do ids[#ids+1]=id end
    for _, id in ipairs(ids) do
        Check(Suite.Suite.SetMany("dataTexts", Suite.DataTextBarCreationValues(config,id)), "could not configure dynamic search bar")
    end
    Check(Suite.Suite.Set("dataTexts", "bar400000Name", "Raid Analysis"), "could not name high-ID bar")
    Check(#Suite.DataTextBarIDs(config)==20,"dynamic fixture must have exactly twenty configured bars")
    local dynamicRows=P.SearchRows()
    local providerNames={}
    for name in pairs(collectors) do providerNames[#providerNames+1]=name end
    table.sort(providerNames)
    Check(#providerNames==19 and collectors["MSUF_Suite.Controls.1"] and collectors["MSUF_Suite.Controls.2"],
        "provider partition cardinality must remain fixed for 256 bars and control overflow")
    local total,maxGroup,baseRows=0,0,0
    local perBar={}
    for _,row in ipairs(dynamicRows) do
        local bar=row.pageKey=="suite_dataTexts" and ((row.suiteRuleKey or ""):match("^bar(%d+)") or (row.sectionId or ""):match("^suite_dataTexts_bar(%d+)$"))
        if bar then perBar[bar]=(perBar[bar] or 0)+1 end
    end
    local maxPerBar=0
    for _,count in pairs(perBar) do maxPerBar=math.max(maxPerBar,count) end
    Check(Suite.DataTextBarLimit==256 and maxPerBar*16<=4000,"bounded sixteen-bar partition cannot fit maximum structural inventory")
    for _,name in ipairs(providerNames) do
        local part=collectors[name]()
        Check(#part<=4000,"provider partition exceeded the unchanged host limit: "..name)
        total=total+#part;maxGroup=math.max(maxGroup,#part)
        if name=="MSUF_Suite" then baseRows=#part end
    end
    Check(total==#dynamicRows,"provider partitions lost or duplicated Suite rows")
    print("suite search dynamic coverage: "..#dynamicRows.." rows / 20 configured bars; "..#providerNames
        .." fixed providers, base "..baseRows..", max part "..maxGroup..", max per bar "..maxPerBar)
    Search("data texts") -- Warm actual host context predicates after the profile/configuration changes.
    for name in pairs(collectors) do collectionCalls[name]=0 end
    P.InvalidateSearch()
    Check(FindSetting("msufsuite.dataTexts.bar400000Name"), "high-ID bar missing from host cache")
    for name in pairs(collectors) do Check(collectionCalls[name]==1,"host failed to collect the fresh complete provider partition: "..name) end
    Check(api.GetSearchProviderCache().skipped==0 and FindSetting("msufsuite.actionTracker.rows"), "dynamic inventory truncated later Suite modules")
    local named
    for _, record in ipairs(Search("Raid Analysis")) do
        if record.key=="suite_dataTexts" and record.route and record.route.accordion["suite_dataTexts:suite_dataTexts_bar400000"] then named=record end
    end
    Check(named, "named high-ID bar missing from actual query")
    Search("Raid");Search("Raid Analysis");Search("data text")
    for name in pairs(collectors) do Check(collectionCalls[name]==1,"query recollected rows without configuration invalidation: "..name) end
    Check((M.cache and M.cache.suite_dataTexts)==hadPage and #catalog.dataTexts.controls==count, "search built UI or grew global controls")
    Check(Suite.Suite.SetMany("dataTexts",Suite.DataTextBarRemovalValues(config,400000)), "could not remove high-ID bar")
    Check(not FindSetting("msufsuite.dataTexts.bar400000Name"), "removed high-ID bar retained host rows")
    Check(Suite.Database.Create("Search empty bars",true), "could not create dynamic test profile")
    local other=Suite.Database.GetProfile("Search empty bars").suite.modules.dataTexts
    other.barIds="0"
    for _,id in ipairs(Suite.DataTextBarIDs(other)) do other["bar"..id.."Enabled"]=false end
    Check(Suite.Database.Activate("Search empty bars"), "could not switch dynamic test profile")
    Check(not FindSetting("msufsuite.dataTexts.bar13Name"), "profile switch retained old configured bars")
    Check(Suite.Database.Activate(original) and FindSetting("msufsuite.dataTexts.bar13Name"), "profile switch failed to restore dynamic rows")
    Suite.DB.suite.modules.dataTexts=saved
    P.Refresh()
end

-- Search navigation must open a cold QoL page, select its category/tab, and
-- build the exact setting widget before resolving it. The client-world harness
-- omits a few native Widget methods and window chrome; supply only those API
-- surfaces for this route test.
do
    world.widgets.Methods.EnableKeyboard = function(self, enabled) self._keyboardEnabled = enabled end
    world.widgets.Methods.SetPropagateKeyboardInput = function(self, propagate) self._propagateKeyboard = propagate end
    local createFrame = env.CreateFrame
    local focusedEdit, highlightedEdit
    env.CreateFrame = function(kind, ...)
        local frame = createFrame(kind, ...)
        local createFontString = frame.CreateFontString
        if createFontString then
            frame.CreateFontString = function(self, ...)
                local text = createFontString(self, ...)
                text.GetUnboundedStringWidth = text.GetUnboundedStringWidth or function(region)
                    return region:GetStringWidth()
                end
                return text
            end
        end
        if kind == "Button" then
            frame.Click = frame.Click or function(self, button)
                local handler = self:GetScript("OnClick")
                if handler then return handler(self, button or "LeftButton") end
            end
        elseif kind == "CheckButton" then
            frame.SetChecked = function(self, value) self._checked = value end
            frame.GetChecked = function(self) return self._checked end
        elseif kind == "Slider" then
            frame.SetValueStep = frame.SetValueStep or function() end
            frame.SetMinMaxValues = function(self, lo, hi) self._min, self._max = lo, hi end
            frame.GetMinMaxValues = function(self) return self._min or 0, self._max or 1 end
            frame.SetValue = function(self, value) self._value = value end
            frame.GetValue = function(self) return self._value or 0 end
        elseif kind == "EditBox" then
            frame.SetAutoFocus = frame.SetAutoFocus or function() end
            frame.SetNumeric = frame.SetNumeric or function() end
            frame.SetMaxLetters = frame.SetMaxLetters or function(self, value) self._maxLetters=value end
            -- Mail position search selects and highlights the host's numeric axis input.
            frame.SetFocus = function(self) focusedEdit = self end
            frame.HasFocus = function(self) return focusedEdit == self end
            frame.ClearFocus = function(self) if focusedEdit == self then focusedEdit = nil end end
            frame.HighlightText = function(self) highlightedEdit = self end
        end
        return frame
    end
    -- The lightweight client world omits the window chrome. Give the real registered panels
    -- their fixed host and run their post-show callbacks when native page navigation selects them.
    local headerHost = env.CreateFrame("Frame", nil, env.UIParent)
    local activeHeaders = {}
    M.SetActivePageHeader = M.SetActivePageHeader or function(entry)
        for _, record in ipairs(activeHeaders) do record:Deactivate() end
        activeHeaders = {}
        local top = 0
        for _, record in ipairs(entry and entry.pageHeaders or {}) do
            if record:Activate(headerHost, top) then
                activeHeaders[#activeHeaders + 1] = record
                top = top + record.hostHeight
            end
        end
    end
    M.RunStickyHeaderActivation = M.RunStickyHeaderActivation or function()
        for _, record in ipairs(activeHeaders) do
            if record.active and record.onActivate then record.onActivate(record) end
        end
    end
    M.SetTitle, M.UpdateNav = function() end, function() end
    M.scrollChild = env.CreateFrame("Frame", nil, env.UIParent)
    M.frame = env.CreateFrame("Frame", nil, env.UIParent)
    M.frame:Show()

    if searchHost == classic then
        -- The DoT editor is built only after its nested view is selected.
        local dotPage = "suite_nameplates"
        -- The live plate samples need native rendering APIs. The real page, its
        -- editor (parts, inspector, selection), the aura workspace, DoT panel and
        -- all four widgets run here; only the painted sample plates stay out.
        local preview, requested = P.BuildNameplatesPreview, {}
        P.BuildNameplatesPreview = function(ctx, builder, sections)
            local editor = P.NameplatesEditor.Create(ctx, builder, sections)
            function editor:EnsureSample(side) requested[side] = true end
            P.BuildNameplatesAuraSamples(editor)
            return editor
        end
        for _, query in ipairs({ "DoTs by specialization", "Add a DoT from MSUF", "Custom aura ID", "Preview DoT state" }) do
            local match
            for _, result in ipairs(Search(query)) do
                if result.key == dotPage and result.label == P.Tr(query) then match = result; break end
            end
            Check(match and match.exactTarget, "missing DoT editor search result: " .. query)
            P.NameplatesWorkspace.Open("friendly")
            local selected, anchored, exact = api.OpenSearchTarget(match.key, query, match.label,
                match.anchor, match.route, match.exactTarget)
            world.widgets:RunTimers(80)
            local _, widget = M.RuntimeControlCatalog.ResolveExactTarget(dotPage, match.exactTarget)
            local dots = P.EditorRegistry.Modules().nameplates
            local owner = dots.registry.PartOf("enemyAuraColorsData")
            local overlay = dots.overlay.Current()
            Check(selected and anchored and exact and widget and widget:IsVisible()
                and P.NameplatesWorkspace.Kind() == "enemy" and select(2, dots.nav.Current()) == owner.key
                and overlay and overlay.overlay == "dotColors" and dots.overlay.frame:IsVisible(),
                "DoT search did not reveal its control in enemy DoT colors: " .. query)
        end
        Check(requested.friendly and requested.enemy, "DoT search did not request both sample sides")
        P.BuildNameplatesPreview = preview
        local page, setting = "suite_minimap", "msufsuite.minimap.showMail"
        local minimap = P.EditorRegistry.Modules().minimap
        local mailPart, mailGroup = minimap.registry.HomeOf("showMail")
        local mailSection = minimap.registry.SectionId(mailPart, mailGroup)
        local function OpenMail(query)
            local row = Check(api.SearchPages(query)[1], "no result for " .. query)
            local target = row.exactTarget
            Check(row.key == page and target and target.settingKey == setting and target.sectionId == mailSection,
                query .. " did not rank the Mail indicator toggle first")
            local previous = Suite.Suite.Config("minimap").showMail
            local selected, anchored, exact = api.OpenSearchTarget(row.key, query, row.label, row.anchor, row.route, target)
            world.widgets:RunTimers(80)
            local item = minimap.registry.PartOf("showMail")
            local tile = minimap.allSettings.Tile(minimap.nav.ui, item)
            Check(tile and tile.part == item and tile:IsVisible(), "Mail search missed the visible picker tile")
            local widget = tile.tick
            Check(selected and anchored and exact and item.key == "mail" and not item.checklistParent
                and select(2, minimap.nav.Current()) == item.key and widget and widget:IsVisible()
                and widget.on == previous,
                "the Mail result did not open the Mail indicator and reveal its toggle")
            Check(Suite.Suite.Config("minimap").showMail == previous, "search changed the Mail toggle")
        end
        Check(M.cache[page] == nil, "the Mail route must also work from an unvisited page")
        OpenMail("Mail indicator")
        Check(M.cache[page]._msuf2ResolveMissingSection("suite_minimap_dungeon"),
            "could not open the group finder section")
        OpenMail("Mail indicator")

        for _, offset in ipairs({ "Mail horizontal position", "Mail vertical position" }) do
            focusedEdit, highlightedEdit = nil, nil
            local row = Check(api.SearchPages(offset)[1], "missing Minimap position result")
            local selected, anchored, exact =
                api.OpenSearchTarget(row.key, offset, row.label, row.anchor, row.route, row.exactTarget)
            world.widgets:RunTimers(80)
            Check(row.key == page and selected and anchored and exact, offset .. " did not open its preview editor")
            Check(focusedEdit and focusedEdit == highlightedEdit and focusedEdit:IsVisible(),
                offset .. " did not select the visible numeric input")
        end
    end

    if M.InvalidateSearchProvider then
        local config=Suite.Suite.Config("dataTexts")
        local saved=Suite.CopyValue(config)
        Check(Suite.Suite.SetMany("dataTexts",Suite.DataTextBarCreationValues(config,400000)), "could not configure action route bar")
        local wanted=P.Meta("suite_dataTexts","dataTexts","bar400000.manage","action","suite_dataTexts_bar400000").controlId
        local target
        for _, record in ipairs(api.GetSearchRecords()) do
            if record.exactTarget and record.exactTarget.controlId==wanted then target=record;break end
        end
        Check(target, "cold high-ID manage action has no exact host target")
        local selected,anchored,exact=api.OpenSearchTarget(target.key,target.label,target.anchorFallback or target.label,target.anchor,target.route,target.exactTarget)
        world.widgets:RunTimers(80)
        Check(selected and anchored and exact and M.activeKey=="suite_dataTexts", "dynamic action failed to focus its real control")
        Check(config.bar400000Enabled==true, "search changed the managed bar")
        local beforeIDs = config.barIds
        Check(Suite.Suite.Set("dataTexts", "bar400001Enabled", true), "could not enable non-list dynamic bar")
        P.Refresh()
        world.widgets:RunTimers(80)
        Check(config.barIds == beforeIDs, "non-list bar fixture changed its saved ID list")
        local dataPage = M.cache.suite_dataTexts
        local navigation = Check(dataPage.pageHeaders and dataPage.pageHeaders[1],
            "DataTexts bar navigation is not registered in the fixed page header")
        local mod = P.EditorRegistry.Modules().dataTexts
        local shell = mod.nav.ui
        Check(#dataPage.pageHeaders == 1 and navigation.section == shell.head and shell.selector
            and shell.topActions.more:GetParent() == shell.head,
            "DataTexts bar selection and management must share one fixed header")
        Check(P.EditorRegistry.Scope(mod) == "bar400000" and P.DataTextPage.selectedBar == 400000,
            "search selected a different DataText bar")
        local editor = Check(dataPage._msuf2ResolveMissingSection("suite_dataTexts_bar400000"),
            "the managed DataText bar has no registered editor section")
        local headerHost = env.CreateFrame("Frame", nil, env.UIParent)
        local originalHost, wasActive = navigation.section:GetParent(), navigation.active
        Check(navigation:Activate(headerHost), "DataTexts navigation could not activate in the header host")
        local _, relativeTo, _, _, top = navigation.section:GetPoint(1)
        Check(relativeTo == headerHost and top == -navigation.headerTopInset
            and navigation.hostHeight == navigation.headerTopInset + shell.head:GetHeight() + navigation.stickyGap,
            "DataTexts fixed navigation overlaps its scrolling body")
        local function Inside(frame, ancestor)
            while frame do
                if frame == ancestor then return true end
                frame = frame:GetParent()
            end
            return false
        end
        Check(Inside(editor, dataPage.wrapper) and not Inside(editor, shell.head),
            "the DataText editor left its independent scrolling page body")
        navigation:Deactivate()
        Check(navigation.section:GetParent() == dataPage.wrapper and not navigation.section:IsShown(),
            "leaving DataTexts stranded its navigation in the shared header host")
        if wasActive then navigation:Activate(originalHost) end
        local detail = Check(dataPage._msuf2ResolveMissingSection("suite_dataTexts_bar400001_slot12_details"),
            "a newly enabled non-list bar did not refresh its exact detail target")
        Check(P.EditorRegistry.Scope(mod) == "bar400001" and mod.nav.ui.inspectedKey == "place12"
            and Inside(detail, mod.nav.ui.inspector), "dynamic slot detail opened the wrong bar or place")
        local panel = Check(mod.allSettings.Current(mod.nav.ui), "dynamic slot has no settings panel")
        local gap
        for index = 2, #panel.order do
            local earlier, later = panel.order[index - 1], panel.order[index]
            local space = later.top - earlier.top - earlier.height
            Check(space > 0 and (not gap or space == gap), "DataText setting groups overlap or use inconsistent spacing")
            gap = space
        end
        local removeId = P.Meta("suite_dataTexts", "dataTexts", "bar400000.remove", "action").controlId
        local removal = { pageKey = "suite_dataTexts", sectionId = "suite_dataTexts_bar400000", controlId = removeId }
        local found, focused, exact = api.OpenSearchTarget("suite_dataTexts", "Remove bar", nil, nil, nil, removal)
        world.widgets:RunTimers(80)
        local button = mod.nav.ui.topActions.more
        Check(found and focused and exact and P.EditorRegistry.Scope(mod) == "bar400000" and button:IsShown()
            and config.bar400000Enabled, "saved removal search did not focus the selected bar's Delete bars button")
        local picker, openPicker = nil, P.OpenDeletePicker
        P.OpenDeletePicker = function(...)
            picker = openPicker(...)
            return picker
        end
        local previous, remove = P.AnchoredContextMenu
        P.AnchoredContextMenu = function(anchor, populate)
            Check(anchor == button, "wrong anchor for DataTexts actions")
            local menu = {}
            function menu:CreateCheckbox() end
            function menu:CreateButton(label, click)
                if label == P.Tr("Delete bars") then remove = click end
                return {}
            end
            populate(anchor, menu)
        end
        button:GetScript("OnClick")(button, "LeftButton")
        P.AnchoredContextMenu = previous
        assert(remove, "Delete bars missing from More")()
        P.OpenDeletePicker = openPicker
        Check(picker and picker:IsShown() and picker.anchor == button and config.bar400000Enabled,
            "Delete bars did not open its picker without changing the configured bar")
        picker:Hide()
        Suite.DB.suite.modules.dataTexts=saved;P.Refresh()
    end
    -- Navigation runs through the host's routing and rendering. The harness
    -- loads only Main's IndexQuery into the Classic menu, so opening targets is
    -- checked against the Classic host; the index checks below run on both.
    if searchHost == classic then
        if flavor == "Mainline" then
            for _, case in ipairs({
                { label = "Mythic+ settings", sectionId = "suite_hud_objectives_content",
                    settingKey = "msufsuite.objectives.showMythicPlus" },
            }) do
                local target
                -- Native warm search merges provider keywords into the actual
                -- widget and adopts its label. The setting identity survives.
                for i, record in ipairs(Search(case.label)) do
                    if i <= 6 and record.key == "suite_hud" and record.exactTarget
                        and record.exactTarget.settingKey == case.settingKey then
                        target = record
                        break
                    end
                end
                Check(target, "Mythic+ HUD setting disappeared after its page was built")
                local selected, anchored = api.OpenSearchTarget(target.key, target.label,
                    target.anchorFallback or target.label, target.anchor, target.route, target.exactTarget)
                world.widgets:RunTimers(80)
                -- The HUD page is one editor per tab (Pages/HUD/HUDPage.lua; replaces the accordion checks): the
                -- hit shows the feature's tab and selects the setting's part there.
                local id = case.settingKey:match("^msufsuite%.(%a+)%.")
                local hudUi, mod = P.HUDMenu and P.HUDMenu.ui, P.EditorRegistry.Modules()[id]
                local function Landed()
                    local _, partKey = mod.nav.Current()
                    return hudUi and hudUi.selected == id and partKey == mod.registry.PartOf("showMythicPlus").key
                end
                Check(selected and anchored and M.activeKey == "suite_hud" and Landed(),
                    "Mythic+ search did not open its HUD tab and part: " .. id)
                P.HUDMenu.Choose(hudUi, "announcements")
                api.OpenSearchTarget(target.key, target.label,
                    target.anchorFallback or target.label, target.anchor, target.route, target.exactTarget)
                world.widgets:RunTimers(80)
                Check(Landed(), "Mythic+ shortcut kept another HUD tab shown: " .. id)
            end
        end

        local function RouteExact(settingKey, expectedTab, expectedSection)
            local moduleId = settingKey:match("^msufsuite%.([^.]+)%.")
            local feature = P.QoLView.FindFeature(moduleId)
            local expectedPage = feature and P.QoLView.GetFeaturePage(feature) or "suite_qualityOfLife"
            local target
            for _, record in ipairs(api.GetSearchRecords()) do
                if record.key == expectedPage
                    and record.exactTarget and record.exactTarget.settingKey == settingKey then
                    target = record
                    break
                end
            end
            Check(target, "no exact Quality of Life search record: " .. settingKey)
            local selected, anchored, exact = api.OpenSearchTarget(target.key, target.label,
                target.anchorFallback or target.label, target.anchor, target.route, target.exactTarget)
            world.widgets:RunTimers(80)
            local entry = M.cache and M.cache[expectedPage]
            local _, widget = M.RuntimeControlCatalog.FindBySettingKey(settingKey, expectedPage, target.exactTarget)
            Check(selected and anchored and exact and widget and widget:IsVisible(),
                "Quality of Life search did not focus exact setting: " .. settingKey)
            if expectedPage == "suite_tooltips" then
                local mod = P.EditorRegistry.Modules().tooltipAppearance
                local key = settingKey:gsub("^msufsuite%.", ""):gsub("%.", ":", 1)
                local part, group = mod.registry.HomeOf(key)
                local scope, shown = mod.nav.Current()
                Check(scope == expectedTab and part and group and shown == part.key
                    and mod.hostState.landed and mod.hostState.landed.shown == mod.registry.SectionId(part, group),
                    "tooltip search left its owning scope or part hidden: " .. settingKey)
                return
            end
            local feature = entry and entry.qualityOfLifeFeatureRows[expectedSection or target.exactTarget.sectionId]
            local view = entry and entry.qualityOfLifeView
            local category = feature and view and view.panels[feature.category]
            Check(feature and feature.details and feature.tab == expectedTab
                and feature.row:GetParent():IsShown() and feature.details:IsShown(),
                "Quality of Life search did not reveal the correct feature tab: " .. settingKey)
            Check(category and category.frame:IsShown() and view.selected == feature.category,
                "Quality of Life search left its category hidden: " .. settingKey)
        end

        Check(M.cache.suite_qualityOfLife == nil, "Quality of Life page unexpectedly warm before exact search")
        local deathTarget = CheckDeathSearch("before opening result")
        local deathConfig = Suite.Suite.Config("groupDeathAlert")
        local savedDeathEnabled = deathConfig.enabled
        deathConfig.enabled = false
        P.Refresh()
        deathTarget = CheckDeathSearch("disabled module")
        local selected, anchored, exact = api.OpenSearchTarget(deathTarget.key, deathTarget.label,
            deathTarget.anchorFallback or deathTarget.label, deathTarget.anchor, deathTarget.route, deathTarget.exactTarget)
        world.widgets:RunTimers(80)
        Check(selected and anchored and exact and deathConfig.enabled == false,
            "death announcer result did not navigate without enabling its module")
        RouteExact("msufsuite.groupDeathAlert.enabled", "groupCombat")
        RouteExact("msufsuite.groupDeathAlert.screen", "groupCombat", "suite_qualityOfLife_groupDeathAlert_group_death_alert")
        CheckDeathSearch("visited disabled page")
        deathConfig.enabled = savedDeathEnabled
        P.Refresh()
        RouteExact("msufsuite.releaseProtection.enabled", "groupRaid")
        RouteExact("msufsuite.releaseProtection.modifier", "groupRaid", "suite_qualityOfLife_releaseProtection_release_protection")
        RouteExact("msufsuite.actionTracker.rows", "combatInformation")
        for _, key in ipairs({ "textOnly", "valueOnly", "backgroundOpacity", "borderOpacity" }) do
            RouteExact("msufsuite.durabilityAlert." .. key, "gear", "suite_qualityOfLife_durabilityAlert_durability_warning")
        end
        RouteExact("msufsuite.qol.junkReport", "merchants")
        if flavor == "Mainline" then
            RouteExact("msufsuite.tooltipDetails.unitMount", "unit")
            RouteExact("msufsuite.tooltipDetails.unitMountOwned", "unit")
        end
        -- Edit Mode must scroll to the feature's settings card below the list,
        -- rather than the parent category header. Exercise the real host routing.
        do
            local previousScroll, previousHeight = M.scrollFrame, M.scrollChild.GetHeight
            local offset
            M.scrollFrame = env.CreateFrame("ScrollFrame", nil, env.UIParent)
            M.scrollFrame:SetHeight(400)
            M.scrollFrame.SetVerticalScroll = function(_, value) offset = value end
            M.scrollChild.GetHeight = function() return 2400 end
            for _, case in ipairs({
                { "combatStatsHUD", "secondary_stats", "combatInformation" },
                { "durabilityAlert", "durability_warning", "gear" },
                { "actionTracker", "action_tracker", "combatInformation" },
            }) do
                local pageKey = P.QoLView.GetFeaturePage(P.QoLView.FindFeature(case[1]))
                -- Changing viewport metrics can replace an inactive page's
                -- cached layout. Resolve that layout before fixing geometry.
                Check(Suite.Menu.Open(pageKey), "Edit Mode fixture could not open destination: " .. pageKey)
                world.widgets:RunTimers(80)
                local entry = M.cache[pageKey]
                local previousTop = entry.wrapper.GetTop
                entry.wrapper.GetTop = function() return 1200 end
                local sectionId = "suite_qualityOfLife_" .. case[1] .. "_" .. case[2]
                local details = entry._msuf2ResolveMissingSection(sectionId)
                local previousDetailTop = details.GetTop
                details.GetTop = function() return 700 end
                local feature = entry.qualityOfLifeFeatureRows[sectionId]
                local view = entry.qualityOfLifeView
                local category = view.panels[feature.category]
                local section = P.HM.GetSectionEntry(details)
                section.SetOpenByUser(false)
                world.widgets:RunTimers(80)
                Check(not section.open, "Edit Mode routing fixture left details open: " .. case[1])
                offset = nil
                Check(Suite.Menu.FocusQualityOfLifeModule(case[1]), "Edit Mode detail route failed: " .. case[1])
                world.widgets:RunTimers(80)
                Check(offset == 456 and category.frame:IsShown() and P.HM.GetSectionEntry(details).open and details:IsShown()
                    and feature.tab == case[3] and feature.row:GetParent():IsShown(),
                    "Edit Mode did not scroll directly to its visible settings card: " .. case[1]
                        .. " offset=" .. tostring(offset) .. " selected=" .. tostring(P.HM.GetSectionEntry(details).open)
                        .. " details=" .. tostring(details:IsShown()) .. " tab=" .. tostring(feature.tab))
                Check(M.cache[pageKey] == entry, "Edit Mode warm focus rebuilt the destination page: " .. case[1])
                Check(Suite.Menu.FocusQualityOfLifeModule(case[1]), "Edit Mode repeat focus failed: " .. case[1])
                world.widgets:RunTimers(80)
                Check(M.cache[pageKey] == entry and offset == 456 and P.HM.GetSectionEntry(details).open,
                    "Edit Mode repeat focus changed the page or scroll target: " .. case[1])
                details.GetTop = previousDetailTop
                entry.wrapper.GetTop = previousTop
            end
            M.scrollFrame, M.scrollChild.GetHeight = previousScroll, previousHeight
        end
        -- Restoring viewport metrics may select different cached layouts;
        -- warm the controls used by the following availability assertions.
        RouteExact("msufsuite.qol.junkReport", "merchants")
        RouteExact("msufsuite.actionTracker.rows", "combatInformation")
        CheckReleaseSearch("visited page")
        CheckDeathSearch("visited page")
        if flavor == "Forever" then
            local glimmer = Suite.Suite.Config("glimmer")
            local enabled = glimmer.enabled
            glimmer.enabled = false
            P.Refresh()
            local target = CheckGlimmerSearch("disabled module")
            local selected, anchored, exact = api.OpenSearchTarget(target.key, target.label,
                target.anchorFallback or target.label, target.anchor, target.route, target.exactTarget)
            world.widgets:RunTimers(80)
            Check(selected and anchored and exact and glimmer.enabled == false,
                "Glimmer search changed the disabled feature instead of opening it")
            RouteExact("msufsuite.glimmer.questSparkle", "travel", "suite_qualityOfLife_glimmer_glimmer_objects")
            RouteExact("msufsuite.glimmer.style", "travel", "suite_qualityOfLife_glimmer_glimmer_objects")
            CheckGlimmerSearch("visited disabled page")
            glimmer.enabled = enabled
            P.Refresh()
        else
            CheckGlimmerSearch("visited Retail page")
        end
        for _, settingKey in ipairs({ "msufsuite.actionTracker.rows", "msufsuite.qol.junkReport" }) do
            local moduleId = settingKey:match("^msufsuite%.([^.]+)%.")
            local feature = P.QoLView.FindFeature(moduleId)
            local expectedPage = feature and P.QoLView.GetFeaturePage(feature) or "suite_qualityOfLife"
            local matches = 0
            for _, record in ipairs(api.GetSearchRecords()) do
                if record.key == expectedPage and record.exactTarget
                    and record.exactTarget.settingKey == settingKey then
                    matches = matches + 1
                end
            end
            Check(matches == 1, "opened Quality of Life setting has duplicate search rows: " .. settingKey)
        end
    end
    for _, case in ipairs({
        { "action tracker", "msufsuite.actionTracker.enabled" },
        { "keystone command", "msufsuite.mythicKeyShare.enabled" },
        { "loot history", "msufsuite.loot.manageHistory" },
    }) do
        local moduleId = case[2]:match("^msufsuite%.([^.]+)%.")
        if P.Available(moduleId) then
            local first = Search(case[1])[1]
            local feature = P.QoLView.FindFeature(moduleId)
            local expectedPage = feature and P.QoLView.GetFeaturePage(feature) or "suite_qualityOfLife"
            Check(first and first.key == expectedPage and first.exactTarget
                and first.exactTarget.settingKey == case[2],
                "Quality of Life search did not put the feature first: " .. case[1])
        else
            Check(not FindSetting(case[2]), "unavailable client feature remained searchable: " .. case[1])
        end
    end
    if M.RegisterSearchAvailability then
        Check(Suite.Suite.Set("qol", "autoJunk", false), "could not disable visited QoL subfeature")
        Check(FindSetting("msufsuite.qol.junkReport"), "disabled feature lost its supported detail")
        Check(FindSetting("msufsuite.qol.autoJunk") and FindSetting("msufsuite.qol.guildRepair"),
            "disabling one subfeature hid its switch or another feature in the same module")
        Check(Suite.Suite.Set("qol", "autoJunk", true), "could not reenable visited QoL subfeature")
        Check(FindSetting("msufsuite.qol.junkReport"), "reenabled subfeature did not return")
        local activeRows = FindSetting("msufsuite.actionTracker.rows")
        Check(activeRows and activeRows.anchor, "warm fixture did not build the actual action-tracker control")
        Check(Suite.Suite.Set("actionTracker", "enabled", false), "could not disable visited feature")
        local inactiveRows = FindSetting("msufsuite.actionTracker.rows")
        Check(inactiveRows and inactiveRows.anchor == activeRows.anchor
            and inactiveRows.hint:find(P.Tr("Off"), 1, true), "warm disabled setting lost its control or Off context")
        Check(FindSetting("msufsuite.actionTracker.enabled"), "visited disabled feature lost its switch")
        Check(Suite.Suite.Set("actionTracker", "enabled", true), "could not reenable visited feature")
        local restoredRows = FindSetting("msufsuite.actionTracker.rows")
        Check(restoredRows and restoredRows.hint == activeRows.hint, "reenabled visited setting retained its Off context")

        -- The visited Repair/Sell junk rows own separate switches; there is
        -- no qol.enabled widget. Both survive when their backing module is off.
        Check(Suite.Suite.Set("qol", "enabled", false), "could not disable visited aggregate module")
        Check(FindSetting("msufsuite.qol.junkReport"), "disabled feature lost its supported detail")
        local featureSwitches = 0
        for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
            if feature.id == "qol" then
                local settingKey = "msufsuite.qol." .. feature.switch
                local record = FindSetting(settingKey)
                Check(record, "visited disabled aggregate lost its feature switch: " .. feature.switch)
                local _, widget = M.RuntimeControlCatalog.FindBySettingKey(
                    settingKey, "suite_qualityOfLife", record.exactTarget)
                Check(widget, "aggregate search switch has no real visited widget: " .. feature.switch)
                featureSwitches = featureSwitches + 1
            end
        end
        Check(featureSwitches > 0, "visited aggregate fixture exercised no feature switches")
        Check(Suite.Suite.Set("qol", "enabled", true), "could not reenable visited aggregate module")
        Check(FindSetting("msufsuite.qol.junkReport"), "visited reenabled aggregate detail did not return")
    end
    -- Options owns graphics recovery even with every QoL AddOn disabled.
    -- Resolve actual cold/warm targets through the host, without applying CVars.
    do
        local savedDisabled, writes = {}, 0
        for name, value in pairs(disabled) do savedDisabled[name] = value end
        local originalSet = env.C_CVar.SetCVar
        env.C_CVar.SetCVar = function(...)
            writes = writes + 1
            return originalSet(...)
        end
        for _, addonOff in ipairs({ false, true }) do
            local legacyTarget
            for _, entry in pairs(Suite.SuiteCatalog) do
                if entry.page == "suite_qualityOfLife" then disabled[entry.addon] = addonOff end
            end
            M.InvalidatePage("suite_qualityOfLife")
            P.Refresh()
            for stage = 1, 2 do
                for _, query in ipairs({ "optimize fps", "FPS verbessern", "graphics",
                    "Restore previous graphics settings" }) do
                    local action = query == "Restore previous graphics settings" and "restore" or "apply"
                    local wanted = P.Meta("suite_qualityOfLife", "graphicsPerformance", action, "action",
                        "suite_qualityOfLife_graphics_performance").controlId
                    local target
                    for _, record in ipairs(Search(query)) do
                        if (record.exactTarget and record.exactTarget.controlId == wanted)
                            or (not M.InvalidateSearchProvider and record.key == "suite_qualityOfLife"
                                and record.label == (action == "apply" and "Apply graphics preset" or "Restore previous graphics settings")) then
                            target = record
                            break
                        end
                    end
                    Check(target, "graphics query missing: " .. query)
                    if not M.InvalidateSearchProvider and not addonOff and stage == 1 and query == "optimize fps" then
                        legacyTarget = target
                    end
                    -- Old IndexQuery carries the cold accordion route but no
                    -- action control IDs or warm accordion routes. Its warm
                    -- coverage is aliases and real controls, not exact routing.
                    if M.InvalidateSearchProvider or (stage == 1 and query == "optimize fps") then
                        local selected, anchored, exact = api.OpenSearchTarget(target.key, target.label,
                            target.anchorFallback or target.label, target.anchor, target.route, target.exactTarget)
                        world.widgets:RunTimers(80)
                        local page = M.cache.suite_qualityOfLife
                        local section = page and page.sections and page.sections.suite_qualityOfLife_graphics_performance
                        Check(selected and (not M.InvalidateSearchProvider or (anchored and exact))
                            and section and section._msuf2CollapsibleEntry.open,
                            "graphics target failed route: " .. query .. " addonOff=" .. tostring(addonOff))
                        section._msuf2CollapsibleEntry.open = false
                        section._msuf2CollapsibleEntry.builder:RelayoutCollapsibles()
                    end
                    local _, widget = M.RuntimeControlCatalog.ResolveExactTarget("suite_qualityOfLife", { controlId = wanted })
                    Check(widget, "graphics result has no real action control: " .. query)
                end
            end
            if legacyTarget then
                local entry = M.cache.suite_qualityOfLife
                local view = entry.qualityOfLifeView
                Check(view:SelectCategory("character"), "legacy graphics fixture could not leave Interface")
                Check(legacyTarget.exactTarget, "legacy graphics provider dropped the exact target")
                api.OpenSearchTarget(legacyTarget.key, legacyTarget.label, nil, nil, legacyTarget.route, legacyTarget.exactTarget)
                world.widgets:RunTimers(80)
                local section = entry.sections.suite_qualityOfLife_graphics_performance
                Check(M.cache.suite_qualityOfLife == entry and view.selected == "interface"
                    and section._msuf2CollapsibleEntry.open, "warm legacy graphics search did not reveal Interface")
            end
        end
        Check(writes == 0, "graphics search applied CVars")
        env.C_CVar.SetCVar = originalSet
        for name in pairs(disabled) do disabled[name] = nil end
        for name, value in pairs(savedDisabled) do disabled[name] = value end
        M.InvalidatePage("suite_qualityOfLife")
        P.Refresh()
    end

end

-- The Retail hook isolates a broken optional provider from the menu search.
if searchHost ~= classic then
    local calls = 0
    M.RegisterSearchProvider("broken-test", function()
        calls = calls + 1
        error("expected provider failure")
    end)
    Check(#api.GetSearchRecords() > 0 and calls == 1,
        "a failing search provider broke the index")
    Check(#api.GetSearchRecords() > 0 and calls == 1,
        "a failing search provider was repeatedly called")
    M.RegisterSearchProvider("broken-test", nil)
end

-- Use the shipped German translations while retaining every English term.
-- Only the translation delegate changes; provider, host cache and query engine are real.
do
    local german={}
    local localeEnv={MSUF_NS={LOCALE="deDE",RegisterLocale=function() return german end}}
    setmetatable(localeEnv,{__index=env});localeEnv._G=localeEnv
    local chunk=assert(loadfile(root.."/MSUF_Suite/Locales/deDE.lua"))
    setfenv(chunk,localeEnv);chunk()
    local nativeTr=M.Tr
    M.Tr=function(text) return german[text] or nativeTr(text) end
    P.InvalidateSearch()
    for _, case in ipairs({
        {"Datenleisten","suite_dataTexts"},{"data texts","suite_dataTexts"},
        {"Schadensmesser","suite_damageMeter"},{"damage meter","suite_damageMeter"},
        {"Questtracker","suite_hud"},{"quest tracker","suite_hud"},
        {"empfangene Buffs","suite_cooldownManager"},{"cooldown manager","suite_cooldownManager"},
    }) do
        local found
        for _, record in ipairs(Search(case[1])) do if record.key==case[2] then found=record;break end end
        Check(found,"bilingual page query missed its exact owner: "..case[1])
    end
    for _,case in ipairs({{"Dungeonportale","dungeonPortals"},{"Ergänzungen zum Charakterfenster","characterExtras"}}) do
        local found
        for _,record in ipairs(Search(case[1])) do
            if record.exactTarget and record.exactTarget.settingKey=="msufsuite."..case[2]..".enabled" then found=record;break end
        end
        Check((found ~= nil) == (P.Available(case[2]) == true),
            "German feature alias did not follow client availability: "..case[1])
    end
    local seen={}
    local hasCharacterAlias = false
    for _,row in ipairs(P.SearchRows()) do
        if row.settingKey == "msufsuite.characterExtras.enabled" then
            for _, word in ipairs(row.keywords or {}) do
                if word:lower() == "charakterfenster" then hasCharacterAlias = true end
            end
        end
        if row.controlId then seen[row.controlId]=row end
        if row.settingKey=="msufsuite.tooltipDetails.unitMount" then
            -- One result per setting: the Tooltips editor's row, named as its Lines list shows it.
            Check(row.label==german["Mount"], "mount label did not use shipped translation")
            local english=false
            for _,word in ipairs(row.keywords) do if word=="Currently ridden mount in unit tooltips (out of combat)" then english=true end end
            Check(english,"translated mount row lost the English query words")
        end
    end
    Check(hasCharacterAlias == (P.Available("characterExtras") == true),
        "the German character-window alias did not follow feature availability")
    for _,case in ipairs({
        {"chat","clearHistory","suite_chat_tools","Clear saved chat history"},
        {"dataTexts","chooseSeasonStages","suite_dataTexts_sources","Choose observed seasonal stages"},
    }) do
        local id=P.Meta(P.catalog[case[1]].page,case[1],case[2],"action",case[3]).controlId
        Check(seen[id] and seen[id].label==german[case[4]],"new action has no translated exact target: "..case[2])
    end
    M.Tr=nativeTr
    P.InvalidateSearch()
    -- The German words come from the German pack, not from the English word
    -- lists: an English client does not match them.
    for _, case in ipairs({{"Schadensmesser","suite_damageMeter"},{"empfangene Buffs","suite_cooldownManager"},
        {"Datenleisten","suite_dataTexts"},{"Infoleiste","suite_dataTexts"}}) do
        for _, record in ipairs(Search(case[1])) do
            Check(record.key~=case[2],"an English client matched the German word "..case[1])
        end
    end
end

-- Every shipped locale exercises the combined Core/Suite query path, including
-- the actual optional-page examples, conversational input, and translated FAQ.
do
    local locales = { "enUS", "enGB", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
    local questions = {
        enUS="where are my bags", enGB="where are my bags", deDE="wo sind meine taschen",
        esES="dónde están mis bolsas", esMX="dónde están mis bolsas", frFR="où sont mes sacs",
        itIT="dove sono le mie borse", ptBR="onde estão minhas bolsas", ruRU="где мои сумки",
        koKR="가방 설정은 어디에 있나요", zhCN="背包设置在哪里", zhTW="背包設定在哪裡",
    }
    local faq = {
        {"suite_minimap", "The Suite Minimap page styles the minimap itself: size, shape, border, zoom, buttons and info texts. MSUF's own minimap icon is under Miscellaneous."},
        {"suite_nameplates", "The Suite Nameplates page styles Blizzard's enemy and friendly nameplates. MSUF's aura filters only decide whether nameplate-only auras show on MSUF frames."},
        {"suite_cooldownManager", "The Suite Cooldown manager page (CDM) shows Blizzard's tracked cooldowns and buffs as bars you arrange and style freely."},
    }
    local pageModules = { suite_bags="bags", suite_cooldownManager="cooldownManager", suite_minimap="minimap", suite_nameplates="nameplates" }
    local originalTr, originalLocale = M.Tr, world.core.LOCALE
    local enabled = {}
    for _, id in ipairs({"bags", "cooldownManager", "minimap", "nameplates"}) do
        enabled[id] = Suite.Suite.Config(id).enabled
        Suite.Suite.Config(id).enabled = true
    end
    local function ContainsOwner(query, page)
        for _, row in ipairs(Search(query)) do if row.key == page then return true end end
        return false
    end
    for _, locale in ipairs(locales) do
        local translations = {}
        local localeEnv = { MSUF_NS = { LOCALE=locale, RegisterLocale=function() return translations end } }
        setmetatable(localeEnv, {__index=env}); localeEnv._G=localeEnv
        local chunk = assert(loadfile(classic .. "/MidnightSimpleUnitFrames/Locales/" .. locale .. ".lua"))
        setfenv(chunk,localeEnv); chunk()
        if locale ~= "enUS" and locale ~= "enGB" then
            chunk = assert(loadfile(root .. "/MSUF_Suite/Locales/" .. locale .. ".lua"))
            setfenv(chunk,localeEnv); chunk()
        end
        M.Tr=function(text) return translations[text] or text end
        world.core.LOCALE=locale
        P.InvalidateSearch()
        local exampleCatalog = M.SearchData.SEARCH_EXAMPLES
        local examples
        if exampleCatalog then
            examples = assert(exampleCatalog[locale])
        else
            -- 6.22 predates search suggestions. Exercise both optional destinations using
            -- the captions actually rendered on its localized pages, on and off.
            examples = {}
            for _, page in ipairs(P.pages) do
                if page.key == "suite_bags" or page.key == "suite_cooldownManager" then
                    local caption = M.Tr(page.label)
                    examples[#examples + 1] = { caption, caption, page.key }
                end
            end
            Check(#examples == 2, "legacy host lost an optional page search caption")
        end
        for _, example in ipairs(examples) do
            local page = example[3]
            if page == "suite_bags" or page == "suite_cooldownManager" then
                Check(ContainsOwner(example[2], page) == P.Available(pageModules[page]),
                    locale .. ": Suite example disagrees with client availability for " .. page .. ": " .. example[2])
            end
        end
        -- The newer host adds conversation queries to its native search examples.
        if searchHost == classic then
            Check(ContainsOwner(questions[locale], "suite_bags") == P.Available("bags"),
                locale .. ": natural Suite question disagrees with bags availability: " .. questions[locale])
        end
        local answers = {}
        for _, row in ipairs(api.GetSearchRecords()) do
            if row.kind == "faq" and row.answer then answers[row.key .. "\031" .. row.answer] = true end
        end
        for _, entry in ipairs(faq) do
            local translated = translations[entry[2]] or entry[2]
            Check((answers[entry[1] .. "\031" .. translated] == true) == P.Available(pageModules[entry[1]]),
                locale .. ": translated Suite FAQ disagrees with client availability: " .. entry[1])
            if locale ~= "enUS" and locale ~= "enGB" then
                Check(translated ~= entry[2], locale .. ": Suite FAQ fell back to English: " .. entry[1])
            end
        end
        Suite.Suite.Config("bags").enabled=false
        Suite.Suite.Config("cooldownManager").enabled=false
        P.InvalidateSearch()
        -- Off modules keep their supported details discoverable.
        for _, example in ipairs(examples) do
            local page = example[3]
            if page == "suite_bags" or page == "suite_cooldownManager" then
                for _, row in ipairs(Search(example[2])) do
                    local key = row.exactTarget and row.exactTarget.settingKey or ""
                    Check(P.SearchRowAvailable(row.key, key, row),
                        locale .. ": a Suite module that is off kept a detail in an example query: " .. example[2])
                end
                -- MSUF folds Latin letters only, so the Cyrillic page title
                -- "Сумки" cannot answer "сумки" once no detail row matches.
                if page == "suite_bags" and locale ~= "ruRU" then
                    Check(ContainsOwner(example[2], page) == P.Available("bags"),
                        locale .. ": bags that are off lost their page for their own name: " .. example[2])
                end
            end
        end
        for _, row in ipairs(Search(questions[locale])) do
            local key = row.exactTarget and row.exactTarget.settingKey or ""
            Check(P.SearchRowAvailable(row.key, key, row),
                locale .. ": bags that are off kept a detail in the natural question")
        end
        Suite.Suite.Config("bags").enabled=true
        Suite.Suite.Config("cooldownManager").enabled=true
        P.InvalidateSearch()
        print(locale .. ": combined Suite examples, natural query, 3 FAQ translations and disabled modules OK")
    end
    M.Tr, world.core.LOCALE = originalTr, originalLocale
    for id, value in pairs(enabled) do Suite.Suite.Config(id).enabled=value end
    P.InvalidateSearch()
end

-- With every Suite module off, search keeps supported settings discoverable
-- along with pages, FAQ answers, switches and Quality of Life categories.
-- Skinning maintenance and graphics recovery need no owning module AddOn. With
-- their AddOns off it keeps these four Suite actions. The Main host
-- cannot filter widgets of pages already visited (it has no availability
-- hook), so the visited-cache checks need that hook.
local MAINTENANCE_LABELS = { [M.Tr("Save setup as\226\128\166")] = true, [M.Tr("Restore chat colors")] = true }
local GRAPHICS_LABELS = { [M.Tr("Apply graphics preset")] = true, [M.Tr("Restore previous graphics settings")] = true }
local function MaintenanceRows(rows)
    local found = 0
    for _, row in ipairs(rows) do
        if row.suiteAlways then
            Check(row.kind == "button" and ((row.pageKey == "suite_skin" and MAINTENANCE_LABELS[row.label])
                or (row.pageKey == "suite_qualityOfLife" and GRAPHICS_LABELS[row.label])),
                "an always-found Suite row is not a maintenance or graphics action: " .. tostring(row.label))
            found = found + 1
        end
    end
    return found
end
do
    local savedEnabled, savedDisabled, skinEnabled = {}, {}, Suite.Skin.enabled
    for _, id in ipairs(Suite.SuiteOrder) do
        savedEnabled[id] = Suite.Suite.Config(id).enabled
        Suite.Suite.Config(id).enabled = false
    end
    for name, value in pairs(disabled) do savedDisabled[name] = value end
    disabled.MSUF_Suite_Skin = true
    Suite.Skin.enabled = false
    P.Refresh()
    local offRows = P.SearchRows()
    Check(#offRows > 0, "modules that are off lost their pages and switches")
    Check(MaintenanceRows(offRows) == 4, "maintenance or graphics action is missing without its module AddOn")
    local details = 0
    for _, row in ipairs(offRows) do
        if row.kind ~= "page" and row.kind ~= "faq" and not row.suiteAlways then
            details = details + 1
            Check(P.SearchRowAvailable(row.pageKey, row.settingKey, row), "disabled supported row was unavailable")
        end
    end
    Check(details > 500, "disabled modules lost their detail inventory")
    if M.RegisterSearchAvailability then
        Check(FindSetting("msufsuite.chat.fontSize"), "disabled module lost its cached detail")
    end
    for _, id in ipairs(Suite.SuiteOrder) do
        Check(Suite.Suite.Config(id).enabled == false, "search enabled a module: " .. id)
    end
    Check(#Search("target width") > 0, "Suite-off search lost Core settings")
    for id, value in pairs(savedEnabled) do Suite.Suite.Config(id).enabled = value end
    Suite.Skin.enabled = skinEnabled
    for name in pairs(disabled) do disabled[name] = nil end
    for name, value in pairs(savedDisabled) do disabled[name] = value end
    P.Refresh()
    Check(FindSetting("msufsuite.chat.fontSize"), "reenabled Suite failed to restore cached settings")

    -- Blizzard's current-character AddOn switch also gates loaded provider rows.
    for _, id in ipairs(Suite.SuiteOrder) do disabled[catalog[id].addon] = true end
    disabled.MSUF_Suite_Skin = true
    local addonOffRows = P.SearchRows()
    Check(MaintenanceRows(addonOffRows) == 4, "AddOn-off search lost its maintenance actions")
    local developmentPage, shapesPage, nativeAuraSection
    for _, row in ipairs(addonOffRows) do
        if row.pageKey == "suite_devMode" and row.kind == "page" then developmentPage = true
        -- STYLE > Shapes needs no module AddOn: its settings live in the core and shape MSUF's frames too.
        elseif row.pageKey == "suite_shapes" and row.kind == "page" then shapesPage = true
        elseif row.pageKey == "auras3_styling" then
            Check(not nativeAuraSection and row.kind == "section" and not row.settingKey
                and row.sectionId == "aura_style_blizzardPlayer_blizzard_aura_frames",
                "AddOn-off player auras retained an optional module control")
            nativeAuraSection = row
        else Check(row.suiteAlways, "disabled AddOn still provided a module row") end
    end
    Check(developmentPage, "AddOn-off search lost the core Dev Mode page")
    Check(shapesPage, "AddOn-off search lost the Shapes page")
    Check((nativeAuraSection ~= nil) == P.PlayerAurasPage.registered,
        "AddOn-off search lost the host's Blizzard player aura visibility section")
    if M.RegisterSearchAvailability then
        Search("suite")
        local maintenance = 0
        for _, row in ipairs(api.GetSearchRecords()) do
            local always = row.providerRow and row.providerRow.suiteAlways
            if always then maintenance = maintenance + 1 end
            local core = row.kind == "page" and (row.key == "suite_devMode" or row.key == "suite_shapes")
            Check(not row.key:match("^suite_") or always or core,
                "AddOn-off cache retained " .. row.kind .. " on " .. row.key)
        end
        Check(maintenance == 4, "search does not find maintenance and graphics actions without their module AddOns")
    end
    for name in pairs(disabled) do disabled[name] = nil end
    for name, value in pairs(savedDisabled) do disabled[name] = value end
    P.Refresh()
    Check(FindSetting("msufsuite.chat.fontSize"), "restored AddOn state did not restore Suite search")

    local before = 0
    for _, count in pairs(collectionCalls) do before = before + count end
    env.InCombatLockdown = function() return true end
    -- The hosts do no search work in combat; the Suite needs no gate of its own.
    Check(#Search("minimap") == 0 and (not M.RegisterSearchAvailability or #api.GetSearchRecords() == 0),
        "combat performed search work")
    local after = 0
    for _, count in pairs(collectionCalls) do after = after + count end
    Check(after == before, "combat invoked a Suite provider")
    env.InCombatLockdown = function() return false end
end

print("suite_search_provider_contract: ok (" .. #rows .. " rows; every page by name and alias)")
print(table.concat(shown, "\n"))
