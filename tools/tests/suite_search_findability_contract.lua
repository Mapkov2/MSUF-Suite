-- Suite options are found in MSUF's menu search by the name a player sees.
--
-- Boots the sibling Classic MSUF checkout's real core, Options and search layer
-- (its tools/tests/client_world.lua) and loads MSUF_Suite and MSUF_Suite_Options
-- into the same client, like suite_search_provider_contract.lua. Then:
--   * every Suite row whose shown name no other search record shares is in the
--     first six results (the dropdown shows six) when that name is typed;
--   * controls that once had no row are found by name: the chat timestamps, the
--     addon-button arrangement, the potion map, the bag gold reset, the action bar
--     switches and the cooldown manager's per-spell options;
--   * exact names the host's control boost used to bury stay on top (a section,
--     an FAQ question), and labels the parser rewrites ("global cooldown",
--     "interrupt is ready") are still found;
--   * rows of controls a client never builds stay out (WoW Forever: the Mainline
--     consumables of Buff Reminders, the Mythic+ run history).
--   lua suite_search_findability_contract.lua <suiteRoot> [Mainline|Forever] [locale] [hostRoot]
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local classic = arg[4] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local flavor = arg[2] or "Mainline"
local locale = arg[3] or "enUS"
assert(flavor == "Mainline" or flavor == "Forever", "the Suite supports Retail and WoW Forever only")

local failures = {}
local function Check(condition, message)
    if not condition then failures[#failures + 1] = message end
    return condition
end

local function Read(path)
    local file = assert(io.open(path, "rb"), "cannot open " .. path)
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end

------------------------------------------------------------------ one client, both addons
local World = assert(loadfile(classic .. "/tools/tests/client_world.lua"),
    "the Classic MSUF checkout is required next to the Suite (" .. classic .. ")")()
local world = World.New(classic, flavor, { locale = locale })
world:Boot()
local failure = world:FirstFailure()
assert(failure == nil, "MSUF did not boot: " .. tostring(failure and failure.file) .. " " .. tostring(failure and failure.message))
assert(world.core.FinalizeLocale() == locale, "requested locale was not selected")
local env = world.env
-- Forever's CharacterFrame and PaperDollFrame query both functions.
-- The shared client fixture supplies only the active talent group there.
if flavor == "Forever" then
    local specs = env.C_SpecializationInfo
    specs.GetSpecialization = function() return 1 end
    specs.GetSpecializationInfo = function(index)
        assert(index == 1)
        return 1482, "Fixture specialization"
    end
end
-- Native slider methods used by the menu's independent sample controls.
local sliderMethods = getmetatable(env.UIParent).__index
sliderMethods.EnableKeyboard = sliderMethods.EnableKeyboard or function(self, enabled) self.keyboardEnabled = enabled end
sliderMethods.SetPropagateKeyboardInput = sliderMethods.SetPropagateKeyboardInput
    or function(self, propagate) self.propagateKeyboardInput = propagate end
function sliderMethods:SetObeyStepOnDrag(value) self.obeyStep = value end
function sliderMethods:SetThumbTexture(path)
    self.thumbTexture = self.thumbTexture or self:CreateTexture()
    self.thumbTexture:SetTexture(path)
end
function sliderMethods:GetThumbTexture() return self.thumbTexture end
function sliderMethods:SetScrollChild(child) self.scrollChild = child end
function sliderMethods:GetScrollChild() return self.scrollChild end
function sliderMethods:SetVerticalScroll(offset) self.scrollOffset = offset end
function sliderMethods:GetVerticalScroll() return self.scrollOffset or 0 end
local M = world.core.MSUF2
M.frame = { IsShown = function() return true end }
env.InCombatLockdown = function() return false end
env.UnitAffectingCombat = function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
-- The Bags module needs Blizzard's combined bags.
local getCVar = env.C_CVar.GetCVar
env.C_CVar.GetCVar = function(name) if name == "combinedBags" then return "1" end return getCVar(name) end
local loaded ={ MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
env.C_AddOns = {
    GetAddOnMetadata = function() return nil end,
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end,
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
            assert(ok, addon .. "/" .. line .. ": " .. tostring(message))
        end
    end
    loaded[addon] = true
end
LoadAddOn("MSUF_Suite", {})
local Suite = env.MSUFSuite
assert(Suite.Database.Initialize(nil), "Suite test profile did not initialize")
for _, id in ipairs(Suite.SuiteOrder) do Suite.Suite.Config(id).enabled = true end
local P = {}
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, LoadAddOn)
LoadAddOn("MSUF_Suite_Options", P)
for _, feature in ipairs(P.QualityOfLifeSearchFeatures or {}) do
    Suite.Suite.Config(feature.id)[feature.switch] = true
end
P.InvalidateSearch()
local api = M.Search._CoreAPI
local function ReadySearchRecords()
    api.GetSearchRecords()
    if api.WhenIndexReady then
        local ready = false
        assert(api.WhenIndexReady(function() ready = true end), "search readiness refused")
        for _ = 1, 1000 do
            if ready then break end
            world.widgets:RunTimers(1000)
        end
        assert(ready, "asynchronous search index did not complete")
    end
    return api.GetSearchRecords()
end
local PALETTE = 6
flavor = flavor .. " " .. locale -- Include the language in every failure.

local function Rank(query, wanted)
    ReadySearchRecords()
    local rows = api.SearchPages(query)
    for i = 1, #rows do
        if wanted(rows[i]) then return i, rows end
    end
    return nil, rows
end
local function Got(rows)
    local got = {}
    for i = 1, math.min(4, #rows) do got[#got + 1] = tostring(rows[i].key) .. ":" .. tostring(rows[i].label) end
    return table.concat(got, ", ")
end

-- The 8.0 global and page searches must agree on an independently worded request, even
-- before opening the editor. Verify translated option lists beyond the free-text budget too.
if arg[5] == "conversation" then
    local sources, finish = {}, P.FinishSearchRow
    function P.FinishSearchRow(row)
        finish(row)
        local words = P.SearchWordsFor(row)
        if words and not row.settingKey then sources[(row.sectionId or "") .. "|" .. (row.searchSourceLabel or row.label)] = words end
    end
    local questions = {
        enUS = "how do I make my minimap bigger", enGB = "how do I make my minimap bigger",
        deDE = "wie mache ich meine Minikarte größer", frFR = "comment agrandir ma minicarte",
        esES = "cómo puedo agrandar el minimapa", esMX = "cómo hago el minimapa más grande",
        itIT = "come posso ingrandire la minimappa", ptBR = "como posso aumentar o minimapa",
        ruRU = "как мне увеличить миникарту", koKR = "미니맵을 더 크게 하려면 어떻게 해요",
        zhCN = "怎么把小地图调大一点", zhTW = "要怎麼把小地圖調大一點",
    }
    local query, mod = assert(questions[locale]), assert(P.EditorRegistry.Module("minimap"))
    local scope = assert(mod.search.EntryFor("size")).kindList[1]
    local first = mod.search.Query(query, scope).settings[1]
    assert(first and first.key == "size", flavor .. ": local minimap question missed")
    assert(Rank(query, function(row) return row.exactTarget and row.exactTarget.settingKey == "msufsuite.minimap.size" end) == 1,
        flavor .. ": global minimap question missed")
    if locale == "deDE" then
        local border = mod.search.Query("wie ändere ich die Rahmenfarbe", scope).settings[1]
        assert(border and border.key == "borderColor", "general border color lost to the outer border")
    end
    if locale == "enUS" or locale == "deDE" then
        local rename = P.Meta("suite_chat", "chat", "renameTab", "action", "suite_chat_tabs_look").controlId
        for _, term in ipairs({ "retitle", "Rename chat tab", P.Tr("Rename chat tab") }) do
            local rank = Rank(term, function(row)
                return row.exactTarget and row.exactTarget.controlId == rename
            end)
            assert(rank and rank <= PALETTE, flavor .. ": chat tab rename missing for " .. term)
        end
        local restore = P.Meta("suite_qualityOfLife", "graphicsPerformance", "restore", "action",
            "suite_qualityOfLife_graphics_performance").controlId
        local function Graphics(row) return row.exactTarget and row.exactTarget.controlId == restore end
        -- Multiple features support rollback. Naming graphics must disambiguate the action.
        assert(Rank("rollback", Graphics), flavor .. ": restore graphics missing for rollback")
        for _, term in ipairs({ "graphics rollback", "undo video" }) do
            assert(Rank(term, Graphics) == 1, flavor .. ": restore graphics missed for " .. term)
        end
        for _, name in ipairs({
            "|QoL", "suite_qualityOfLife_actionTracker_action_tracker|Action tracker Colors",
            "suite_qualityOfLife_navigation_navigation_basics|Light beam color",
            "suite_nameplates_plate_text|Default font color",
            "suite_skin_frame_basic|Restore chat colors",
            "suite_tooltips_healthText_text|Health text",
        }) do assert(sources[name], flavor .. ": missing player words for " .. name) end
        local _, cursor = Rank("gcd ring", function() return true end)
        assert(not cursor[1].noOpen and cursor[1].exactTarget and cursor[1].exactTarget.settingKey == "msufsuite.cursorEffects.enabled",
            flavor .. ": GCD ring did not open the cursor highlight switch")
        for _, query in ipairs({ "raidprogress", "progressstand" }) do
            local _, hits = Rank(query, function() return true end)
            local hit = assert(hits[1], query)
            if Suite.Client.isForever then
                assert(hit.noOpen and not hit.exactTarget and hit.answer == P.Tr("Character profile links are available only in Retail"), query)
            else
                assert(hit.exactTarget and hit.exactTarget.settingKey == "msufsuite.chatProfileLinks.enabled", query)
            end
        end
        -- Opening a search hit refreshes the preview while the search box loses focus.
        -- Hosts without the optional keyboard-focus API can still inspect the pointer.
        local preview, inspector, leave = {}, {}
        function preview:HookScript(event, fn) if event == "OnLeave" then leave = fn end end
        function preview:IsVisible() return true end
        function preview:IsMouseOver() return false end
        function inspector:EnableMouse() end
        inspector.IsVisible, inspector.IsMouseOver = preview.IsVisible, preview.IsMouseOver
        P.PreviewInteraction.AttachHighlightAutoHide(nil, preview, inspector)
        local focus = env.GetCurrentKeyBoardFocus
        env.GetCurrentKeyBoardFocus = false -- shadow the fixture fallback
        leave()
        env.GetCurrentKeyBoardFocus = focus

        for _, pair in ipairs({
            { "How do I make my minimap square?", "minimap.shape" },
            { "Minikarte eckig machen", "minimap.shape" },
            { "Taschen zusammenfassen?", "bags.inventoryView" },
            { "last casts", "actionTracker.enabled" },
            { "questhelper", Suite.Client.isForever and "glimmer.enabled" or "quests.enabled" },
            { "cooldown text is red when nearly ready", "cooldownManager.thresholdSeconds" },
            { "cooldown warning color", "cooldownManager.thresholdColor" },
            { "Why does the cooldown text turn red?", "cooldownManager.thresholdSeconds" },
            { "Why do my cooldown numbers turn red?", "cooldownManager.thresholdSeconds" },
            { "is there a way to make chat fade slower?", "chat.messageFadeDuration" },
            { "why do chat messages fade away so fast", "chat.messageFadeDuration" },
            { "can my chat messages stay longer?", "chat.messageTimeVisible" },
            { "my chat messages disappear too quickly", "chat.messageTimeVisible" },
            { "Chat später ausblenden", "chat.messageTimeVisible" },
            { "chat ausblenddauer", "chat.messageFadeDuration" },
            { "where can I change how transparent the map is?", "minimap.mapOpacity" },
            { "Minikarte durchsichtig machen", "minimap.mapOpacity" },
            { "my bags open at the left edge can i move them", "bags.windowX" },
            { "Taschen verschieben", "bags.windowX" },
            { "chat timestamps wo einstellen", "chat.timestampFormat" },
            { "cd numbers on icons", "cooldownManager.ess_cdText" },
            { "Minikarte drehen lassen?", "minimap.rotate" },
            { "How can I hide the bag search bar?", "bags.hideSearchBar" },
        }) do
            local _, hits = Rank(pair[1], function() return true end)
            local first = hits[1]
            assert(first and first.exactTarget and first.exactTarget.settingKey == "msufsuite." .. pair[2],
                "wrong destination for " .. pair[1])
        end
    end
    for _, request in ipairs({ "Chatkanäle farbig einstellen", "hide my name above my character" }) do
        local position = Rank(request, function(row) return row.faq and row.noOpen and row.answer and not row.exactTarget end)
        assert(position == 1, flavor .. ": native help navigates to unrelated settings for " .. request)
    end
    local label = assert(mod.search.EntryFor("borderColor")).label
    local typo = label:gsub("^.[\128-\191]*", "", 1)
    local found = false
    for _, hit in ipairs(mod.search.Query(typo, mod.search.EntryFor("borderColor").kindList[1]).settings) do
        if hit.key == "borderColor" then found = true break end
    end
    assert(found, flavor .. ": translated caption with one missing character: " .. label)
    local choices = 0
    for _, rec in ipairs(ReadySearchRecords()) do
        if rec.exactTarget and rec.exactTarget.settingKey == "msufsuite.dataTexts.bar1Slot1" then
            for _, option in ipairs(P.catalog.dataTexts.rules.bar1Slot1.choices) do
                local word = M.Search.Text.NormalizeSearchText(P.Tr(option))
                assert(rec.haystack:find(word, 1, true), flavor .. ": missing DataTexts choice " .. option)
                choices = choices + 1
            end
        end
    end
    assert(choices > 30, flavor .. ": large dropdown unavailable")
    local nativeBags = {
        deDE = "Wo sind meine Taschen?", esES = "¿Dónde están las bolsas?", esMX = "¿Dónde encuentro las bolsas?",
        frFR = "Où sont les sacs ?", itIT = "Dove sono le borse?", ptBR = "Onde ficam as bolsas?",
        ruRU = "Где находятся сумки?", koKR = "가방 설정은 어디에 있나요?",
        zhCN = "背包在哪里？", zhTW = "背包在哪裡？",
    }
    if nativeBags[locale] then
        local question, seen = nativeBags[locale], {}
        local results = api.SearchPages(question)
        for i = 1, math.min(PALETTE, #results) do
            local target = results[i].exactTarget
            if target and target.settingKey then seen[target.settingKey] = true end
        end
        assert(seen["msufsuite.bags.inventoryView"] and seen["msufsuite.bags.sortMode"]
            and seen["msufsuite.bags.showFreeSlots"], question .. " missing bag settings")
    end
    if locale == "enUS" or locale == "enGB" then
        -- Broad questions offer different controls. Specific requests retain
        -- the exact destination checked above, even after a topic search.
        local scale, pages, count = api.SearchPages("Where is the scale?"), {}, 0
        for i = 1, math.min(PALETTE, #scale) do
            local row = scale[i]
            assert(row.kind ~= "button", "a spell or action displaced a scale setting")
            if row.exactTarget and row.labelNorm:find("scale", 1, true) and not pages[row.key] then
                pages[row.key], count = true, count + 1
            end
        end
        assert(count >= 3, "scale results should cover different menu pages")
        for question, wanted in pairs({
            ["Where is HP?"] = { "player.showHP", "player.healthBarColor", "msufsuite.nameplates.enemyHealthTextVisible" },
            ["Where are my bags?"] = { "msufsuite.bags.inventoryView", "msufsuite.bags.sortMode", "msufsuite.bags.showFreeSlots" },
            ["Where is the minimap?"] = { "msufsuite.minimap.size", "msufsuite.minimap.shape", "msufsuite.minimap.drawerButtonSize" },
            ["Where can I find CDM?"] = { "msufsuite.cooldownManager.ess_size", "msufsuite.cooldownManager.ess_readyGlow" },
        }) do
            local found, results = {}, api.SearchPages(question)
            for i = 1, math.min(PALETTE, #results) do
                local row = results[i]
                local key = row.exactTarget and row.exactTarget.settingKey
                assert(key and not found[key] and not row.noOpen, question .. " needs distinct destinations")
                found[key] = true
            end
            for _, key in ipairs(wanted) do assert(found[key], question .. " missing " .. key) end
        end
    end
    -- Guided answers copy both static controls and provider rows. All navigation
    -- and ranking fields must survive even when inherited from a page descriptor.
    if locale == "deDE" then
        local source = {}
        for _, row in ipairs(ReadySearchRecords()) do
            if row.exactTarget then source[row.exactTarget] = row end
        end
        for _, query in ipairs({ "aggro", "spell ready pulse", "action bar colors", "group cooldowns" }) do
            local lead = api.SearchPages(query)[1]
            local original = lead and source[lead.exactTarget]
            -- Forever returns an ordinary result for group cooldowns.
            local guided = query ~= "group cooldowns" or not world.client.isForever
            assert(original and (lead.exactQueryHit == true) == guided, "unexpected result type for " .. query)
            for _, key in ipairs({ "title", "titleNorm", "group", "groupNorm", "provided", "tokenLimit" }) do
                assert(lead[key] == original[key], "guided result lost " .. key .. " for " .. query)
            end
        end
    end
    print("PASS 8.0 conversational Suite search " .. flavor)
    return
end

------------------------------------------------------------------ every uniquely named Suite row
local rows = P.SearchRows()
-- Both Suite boxes rank against the shown page. Count actual settings reached by
-- common names and one-letter edits so additions cannot hide a prior success.
local function CheckSuitePageFindability()
    local minimap = P.EditorRegistry.Module("minimap")
    local bags = P.EditorRegistry.Module("bags")
    local probes = {
        { "border color", minimap, "borderColor" },       -- direct
        { "edge color", minimap, "borderColor" },         -- player terminology
        { "map scale", minimap, "size" },
        { "broder color", minimap, "borderColor" },       -- adjacent transposition
        { "boder color", minimap, "borderColor" },        -- omitted letter
        { "bordar color", minimap, "borderColor" },       -- replaced letter
        { "minmimap size", minimap, "size" },             -- extra letter
        { "inventory presentation", bags, "windowPresentation" },
    }
    local menus = {
        { "actionbars", "text shadow", "fontShadow" }, { "chat", "chat sytle", "minimalChrome" },
        { "damageMeter", "text rendering", "rendering" }, { "dataTexts", "text pading", "padding" },
        { "skinning", "color palete", "skin:theme.preset" }, { "tooltipAppearance", "tip size", "tooltipVisibility:scale" },
        { "nameplates", "plate scale", "nativeSize" }, { "objectives", "tracker widht", "width" },
        { "characterPanel", "panel sytle", "mode" }, { "announcements", "backgrund opacity", "backgroundOpacity" },
        { "questProgress", "quest notice widht", "width" },
        { "xpBar", "bar heigth", "height" },
        { "afkScreen", "enabel module", "enabled" }, { "planningTools", "weekly progres", "weekly" },
        { "hudVisibility", "dimmed opactiy", "opacity" }, { "lootToastFilter", "minimum item qulity", "minQuality" },
    }
    if P.Suite.Client.isForever then
        menus[#menus + 1] = { "flightTimer", "flight stpos", "showStops" }
    else
        menus[#menus + 1] = { "skyriding", "bar heigth", "barHeight" }
    end
    for _, probe in ipairs(menus) do
        local mod = assert(P.EditorRegistry.Module(probe[1]), probe[1])
        probes[#probes + 1] = { probe[2], mod, probe[3] }
    end
    local score = 0
    for _, probe in ipairs(probes) do
        local query, mod, key = unpack(probe)
        local entry = assert(mod.search.EntryFor(key), mod.id .. "." .. key)
        local found, hits = false, mod.search.Query(query, entry.kindList[1])
        for _, hit in ipairs(hits.settings) do
            if hit.key == key then found = true break end
        end
        if found then score = score + 1 end
        Check(found, flavor .. ": Suite page search missed " .. mod.id .. "." .. key .. " for " .. query)
    end
    for _, mod in ipairs({ minimap, bags }) do
        local hits = mod.search.Query("border", mod.registry.Scopes()[1])
        Check(#hits.settings > 0, flavor .. ": border did not reach " .. mod.id)
        for _, hit in ipairs(hits.settings) do
            Check(mod.search.EntryFor(hit.key) ~= nil, flavor .. ": another page leaked into " .. mod.id)
        end
    end
    local exact = minimap.search.Query(P.Tr("Border color"), "all").settings[1]
    Check(exact and exact.key == "borderColor" and exact.tier == 1, flavor .. ": typo matching outranked the exact visible setting")
    print(("Suite local search findability %s %d/%d"):format(flavor, score, #probes))
end
CheckSuitePageFindability()

local Normalize = M.Search.Text.NormalizeSearchText
local byName = {}
for _, rec in ipairs(ReadySearchRecords()) do
    local name = Normalize(rec.label or "")
    byName[name] = (byName[name] or 0) + 1
end
local tested, missed = 0, {}
for _, row in ipairs(rows) do
    local name = row.label and Normalize(row.label) or ""
    if name ~= "" and byName[name] == 1 then
        local query = row.label
        if M.Search.Text.CharCount(name) < 2 then
            local spec = assert(P.catalog[row.suiteModuleId], "single-character setting has no module")
            query = P.Tr(spec.title) .. " " .. row.label
        end
        tested = tested + 1
        local rank = Rank(query, function(rec)
            local target = rec.exactTarget or {}
            return rec.key == row.pageKey and rec.label == row.label
                and target.controlId == row.controlId and target.settingKey == row.settingKey
        end)
        if not rank or rank > PALETTE then
            missed[#missed + 1] = string.format("%s \"%s\" (%s)", row.pageKey, row.label, rank and ("rank " .. rank) or "not found")
        end
    end
end
Check(tested > 800, flavor .. ": only " .. tested .. " uniquely named Suite rows")
if #missed > 0 then
    Check(false, flavor .. ": " .. #missed .. " uniquely named Suite options miss the first " .. PALETTE
        .. " results for their own name, e.g. " .. table.concat(missed, "; ", 1, math.min(8, #missed)))
end

------------------------------------------------------------------ named cases
local function HasRow(pageKey, label)
    label = P.Tr(label)
    for _, row in ipairs(rows) do
        if row.pageKey == pageKey and row.label == label then return true end
    end
    return false
end
local function Expect(query, pageKey, label, limit)
    if Normalize(query) == Normalize(label) then query = P.Tr(label) end
    if not Check(HasRow(pageKey, label), flavor .. ": no search row for " .. pageKey .. " \"" .. label .. "\"") then return end
    label = P.Tr(label)
    local rank, results = Rank(query, function(rec) return rec.key == pageKey and rec.label == label end)
    Check(rank and rank <= limit, string.format("%s: \"%s\" ranks %s \"%s\" at %s, want <= %d (got %s)",
        flavor, query, pageKey, label, tostring(rank), limit, Got(results)))
end
Expect("Timestamps (Blizzard setting)", "suite_chat", "Timestamps (Blizzard setting)", 1)
Expect("Guild login messages", "suite_chat", "Guild login messages", 1)
Expect("Blizzard color for system messages", "suite_chat", "Blizzard color for system messages", 1)
Expect("arrange addon buttons", "suite_minimap", "Arrange individual addon buttons", 1)
Expect("Add this map to the potion maps", "suite_buffReminders", "Add this map to the potion maps", 1)
Expect("Clear saved character gold", "suite_bags", "Clear saved character gold", PALETTE)
Expect("pet bar", "suite_actionbars", "Pet bar", 1)
Expect("stance bar", "suite_actionbars", "Stance bar", 1)
Expect("sound when ready", "suite_cooldownManager", "Sound when ready", 1)
Expect("Say the name when ready", "suite_cooldownManager", "Say the name when ready", 1)
Expect("Spoken text (Enter)", "suite_cooldownManager", "Spoken text (Enter)", 1)
Expect("Detach", "suite_cooldownManager", "Detach", 1)
Expect("Copy to all specs", "suite_cooldownManager", "Copy to all specs", 1)
-- "When to show" is the exact name of several settings (Damage meter windows, Minimap texts): every
-- exact hit ranks before any partial hit. Buff Reminders' dropdown is "Where to show" (UX12 SO-34).
do
    local label = P.Tr("When to show")
    local _, results = Rank(label, function() return false end)
    local exact, late = 0, nil
    for index, rec in ipairs(results) do
        if rec.label == label then
            exact = exact + 1
            if exact ~= index then late = late or index end
        end
    end
    Check(exact >= 2 and not late, string.format("%s: an exact \"When to show\" hit ranks after a partial hit (at %s, %d exact)",
        flavor, tostring(late), exact))
end
Expect("Where are the nameplate settings?", "suite_nameplates", "Where are the nameplate settings?", 1)
Expect("Where is the Cooldown Manager?", "suite_cooldownManager", "Where is the Cooldown Manager?", 2)
local combatPage = P.QoLView.GetFeaturePage(P.QoLView.FindFeature("cursorEffects"))
if HasRow(combatPage, "Global cooldown") then
    Expect("Global cooldown", combatPage, "Global cooldown", 1)
end
local interruptLabel = "Mark interruptible casts while your interrupt is ready"
if HasRow(combatPage, interruptLabel) then Expect(interruptLabel, combatPage, interruptLabel, 1) end

-- Familiar feature names must resolve to the feature switch, including English
-- names in translated clients and aliases of client-specific helpers.
local featureAliases = {
    { "glimmer", { "glimmer", "glimmern", "Questhelp", "questhelper", "questobjekte", "questgegenstände", "questgegenstaende", "sammelobjekte", "funkeln",
        "quest sparkle", "quest sparkles", "loot sparkle", "loot sparkles", "quest glow", "gathering",
        "erz", "erze", "kräuter", "kraeuter", "herbs", P.Tr("Quest item sparkle"), P.Tr("Quest objects"),
        P.Tr("Ore"), P.Tr("Herbs"), P.Tr("Sparkles") },
        { erz = "ore", erze = "ore", ["kräuter"] = "herb", kraeuter = "herb", herbs = "herb", questobjekte = "quest",
            [P.Tr("Ore")] = "ore", [P.Tr("Herbs")] = "herb",
            [P.Tr("Quest objects")] = "quest", [P.Tr("Quest item sparkle")] = "questSparkle",
            [P.Tr("Sparkles")] = "style" } },
    { "groupDeathAlert", { "death announcer", "death announce", "death announcements", "death alert",
        "Todesmelder", "Todesansage", "Todesmeldungen" } },
    { "battleRes", { "combat resurrection", "brez", "kampfwiederbelebung" } },
    { "groupBloodlust", { "bloodlust timer", "heroism timer", "exhaustion timer", "kampfrausch timer" } },
    { "cursorEffects", { "cursor ring", "gcd ring" } },
    { "actionTracker", { "cast history", "spell history", "last casts", "zauberverlauf" } },
    { "enemyCastStack", { "enemy casts", "cast list" } },
    { "xpBar", { "exp bar", "erfahrungsleiste" } },
    { "targetDistance", { "range finder", "zielreichweite" } },
    { "flightTimer", { "taxi timer", "flight path timer" } },
    { "chatProfileLinks", { "raider io", "raiderio", "warcraft logs", "warcraftlogs", "wcl",
        "applicant profiles", "group finder profile links", "right click raider io", "right click warcraft logs",
        "bewerber profile", "bewerber rechtsklick", "gruppensuche profile", "rechtsklick links",
        "raiderio bewerber", "warcraft logs rechtsklick", "lfg profile links",
        "raid progress", "raidprogress", "raid fortschritt", "raidfortschritt", "progressstand", "bewerber fortschritt" },
        { ["raider io"] = "raiderIO", raiderio = "raiderIO", ["warcraft logs"] = "warcraftLogs",
            warcraftlogs = "warcraftLogs", wcl = "warcraftLogs", ["raid progress"] = "raidProgress" } },
}
-- A bare service or raid-progress query may lead directly to its switch on the
-- same feature. General feature aliases must still find the feature enable switch.
local function AliasTarget(case, query, record)
    local page = P.QoLView.GetFeaturePage(P.QoLView.FindFeature(case[1]))
    if record.key ~= page or not record.exactTarget then return false end
    local prefix = "msufsuite." .. case[1] .. "."
    local service = case[3] and case[3][query]
    local setting = record.exactTarget.settingKey
    return setting == prefix .. "enabled" or (service ~= nil and setting == prefix .. service)
end
local function CheckFeatureAliases(stage)
    if locale == "deDE" then
        local rank = Rank("sammelobjekte", function(row)
            return row.key == "suite_hud" and row.label == P.Tr("Collectibles")
        end)
        Check(rank and rank <= PALETTE, flavor .. " " .. stage .. ": Glimmer hid the Collectibles HUD section")
    end
    for _, case in ipairs(featureAliases) do
        for _, query in ipairs(case[2]) do
            local rank, results = Rank(query, function(rec) return AliasTarget(case, query, rec) end)
            if P.Available(case[1]) then
                Check(rank and rank <= PALETTE, flavor .. " " .. stage .. ": feature alias missed its target: "
                    .. query .. " -> " .. Got(results))
            else
                Check(not rank, flavor .. " " .. stage .. ": feature alias exposed an unavailable switch: " .. query)
            end
        end
    end
end
-- A player can describe the feature without knowing its label. Keep nearby
-- controls distinguishable, and index only switches that this client owns.
local naturalFeatures = { "groupDeathAlert", "battleRes", "groupBloodlust", "cursorEffects", "actionTracker" }
local naturalQueries = {
    enUS = {
        "Notify me about player deaths in the group",
        "When can we brez",
        "When can we lust",
        "Find my mouse pointer",
        "Which spells did I just cast",
    },
    deDE = {
        "Sag mir Bescheid wenn jemand aus der Gruppe tot ist",
        "Wann können wir wieder rezzen",
        "Wann geht Kampfrausch wieder",
        "Mauszeiger finden",
        "Was ich zuletzt gecastet oder gewirkt habe",
    },
    esES = {
        "¿Quién ha muerto en mi grupo?",
        "Cuándo podemos usar brez",
        "Cuándo podemos tirar BL",
        "Encontrar el puntero del ratón",
        "Qué hechizos acabo de lanzar",
    },
    esMX = {
        "¿Quién se murió en mi grupo?",
        "Cuándo hay brez",
        "Cuándo tiramos lust",
        "Encontrar mi puntero del mouse",
        "Cuáles hechizos acabo de lanzar",
    },
    frFR = {
        "Notification des morts de joueurs dans le groupe",
        "Quand est-ce qu'on peut brez",
        "On peut BL quand",
        "Trouver le pointeur de ma souris",
        "Quels sorts est-ce que je viens de lancer",
    },
    itIT = {
        "Notifica delle morti dei giocatori nel gruppo",
        "Quando possiamo fare brez",
        "Quando si può fare lust",
        "Trova il puntatore del mio mouse",
        "Quali incantesimi ho appena lanciato",
    },
    ptBR = {
        "Notificar sobre mortes de jogadores no grupo",
        "Quando dá pra dar brez",
        "Quando podemos dar lust",
        "Encontrar o ponteiro do meu mouse",
        "Quais feitiços eu acabei de lançar",
    },
    ruRU = {
        "Уведомлять о смертях игроков в группе",
        "Когда будет батлрес",
        "Когда можно прожать БЛ или геру",
        "Найти курсор мыши на экране",
        "Какие заклинания я только что применил",
    },
    koKR = {
        "파티 및 공격대 플레이어 사망 알림",
        "전투 부활 언제 쓸 수 있어",
        "블러드 웅심 언제 쓸 수 있어",
        "마우스 포인터 찾기",
        "방금 내가 쓴 스킬이나 주문이 뭐였지",
    },
    zhCN = {
        "团队成员死亡通知",
        "什么时候能战复",
        "什么时候能开嗜血",
        "找到我的鼠标指针",
        "我刚刚施放了哪些法术",
    },
    zhTW = {
        "團隊成員死亡通知",
        "什麼時候可以戰復",
        "什麼時候能開嗜血",
        "找出我的滑鼠游標",
        "我剛才施放了哪些法術",
    },
}
naturalQueries.enGB = naturalQueries.enUS
local function CheckNaturalQueries()
    local queries = assert(naturalQueries[locale], "missing natural query corpus for " .. locale)
    for i, id in ipairs(naturalFeatures) do
        local query, key = queries[i], "msufsuite." .. id .. ".enabled"
        local rank, results = Rank(query, function(rec) return rec.exactTarget and rec.exactTarget.settingKey == key end)
        Check(P.Available(id) and rank == 1 or not P.Available(id) and not rank,
            flavor .. ": " .. query .. " -> " .. Got(results))
    end
end
-- New word orders must still establish the subject and the player's intent.
-- An enemy, a different requested setting, or an explicit exclusion must not
-- acquire one of the five exact feature promotions.
local compoundCases = {
    zhCN = { "提醒我队友阵亡", "我的技能施放顺序", "不要提醒我队友阵亡", "敌人的技能施放顺序" },
    zhTW = { "提醒我隊友陣亡", "我的技能施放順序", "不要提醒我隊友陣亡", "敵人的技能施放順序" },
    koKR = { "사망한 파티원을 알려줘", "내 최근 주문 기록", "파티원 사망 알림 제외", "적의 최근 주문 기록" },
}
local compounds = compoundCases[locale]
if compounds then
    for i, query in ipairs(compounds) do
        local setting = "msufsuite." .. naturalFeatures[i % 2 == 1 and 1 or 5] .. ".enabled"
        local rank, results = Rank(query, function(rec)
            return rec.exactQueryHit and rec.exactTarget and rec.exactTarget.settingKey == setting
        end)
        Check(i <= 2 and rank == 1 or i > 2 and not rank, flavor .. ": " .. query .. " -> " .. Got(results))
    end
end
CheckFeatureAliases("cold enabled")
CheckNaturalQueries()
for _, case in ipairs(featureAliases) do Suite.Suite.Config(case[1]).enabled = false end
P.Refresh()
CheckFeatureAliases("cold disabled")
CheckNaturalQueries()

local nativeTasks = {
    ["enUS"] = { "I want to make my minimap bigger", "I want to make my bags bigger", "make my chat font bigger", "make my chat tab font bigger" },
    ["enGB"] = { "I want to make my minimap bigger", "I want to make my bags bigger", "make my chat font bigger", "make my chat tab font bigger" },
    ["deDE"] = { "ich möchte die Minikarte größer machen", "ich möchte meine Taschen größer machen", "die Schrift im Chat größer machen", "ich möchte die Schrift der Chat Tabs größer machen" },
    ["esES"] = { "quiero agrandar el minimapa", "quiero agrandar las bolsas", "quiero agrandar la fuente del chat", "quiero agrandar la fuente de las pestañas del chat" },
    ["esMX"] = { "quiero agrandar el minimapa", "quiero agrandar las bolsas", "quiero agrandar la fuente del chat", "quiero agrandar la fuente de las pestañas del chat" },
    ["frFR"] = { "je veux agrandir la minicarte", "je veux agrandir les sacs", "je veux agrandir la police du chat", "je veux agrandir la police des onglets du chat" },
    ["itIT"] = { "voglio ingrandire la minimappa", "voglio ingrandire le borse", "voglio ingrandire il carattere della chat", "voglio ingrandire il carattere delle schede della chat" },
    ["ptBR"] = { "quero aumentar o tamanho do minimapa", "quero aumentar as bolsas", "quero aumentar a fonte do chat", "quero aumentar a fonte das abas do chat" },
    ["ruRU"] = { "хочу увеличить миникарту", "хочу увеличить сумки", "хочу увеличить шрифт чата", "хочу увеличить шрифт вкладок чата" },
    ["koKR"] = { "미니맵을 더 크게 하고 싶어요", "가방을 더 크게 하고 싶어요", "채팅 글꼴을 더 크게 하고 싶어요", "채팅 탭 글꼴 크기를 크게 하고 싶어요" },
    ["zhCN"] = { "我想把小地图放大", "我想把背包放大", "我想把聊天字体调大", "我想把聊天标签字体放大" },
    ["zhTW"] = { "我想把小地圖放大", "我想把背包放大", "我想把聊天字型調大", "我想把聊天標籤字型放大" },
}
local nativeSettings = { "msufsuite.minimap.size", "msufsuite.bags.windowScale", "msufsuite.chat.fontSize", "msufsuite.chat.tabFontSize" }
for _, enabled in ipairs({ true, false }) do
    for _, id in ipairs({ "minimap", "bags", "chat" }) do Suite.Suite.Config(id).enabled = enabled end
    P.InvalidateSearch()
    for i, query in ipairs(nativeTasks[locale]) do
        local rank, results = Rank(query, function(rec)
            return rec.exactTarget and rec.exactTarget.settingKey == nativeSettings[i]
        end)
        Check(rank and rank <= PALETTE, flavor .. ": native Suite task missed its control: " .. query .. " -> " .. Got(results))
    end
    Check(Suite.Suite.Config("minimap").enabled == enabled and Suite.Suite.Config("bags").enabled == enabled
        and Suite.Suite.Config("chat").enabled == enabled, flavor .. ": searching changed a module's state")
end

------------------------------------------------------------------ only controls this client builds
local modern = P.Requires.modernEquipment and P.Requires.modernEquipment()
for _, row in ipairs(rows) do
    if row.suiteRuleKey == "autoFlask" then
        Check(modern, flavor .. ": a Buff Reminders consumable rule is searchable where the page never builds it")
    end
    Check(row.suiteModuleId ~= "runSummary", flavor .. ": the retired run summary is still searchable")
end

-- Supply the native Widget methods omitted by the client-world fixture, as in
-- the provider contract, then build the real QoL page and its feature details.
local createFrame = env.CreateFrame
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
        frame.SetMaxLetters = frame.SetMaxLetters or function(self, value) self._maxLetters = value end
        frame.HasFocus = frame.HasFocus or function() return false end
        -- The editor pages' search boxes (Menu/EditorTopBar.lua, ElementList.lua) pad their text.
        frame.SetTextInsets = frame.SetTextInsets or function(self, ...) self._textInsets = { ... } end
    end
    return frame
end
M.SetActivePageHeader = M.SetActivePageHeader or function() end
M.RunStickyHeaderActivation = M.RunStickyHeaderActivation or function() end
M.SetTitle, M.UpdateNav = function() end, function() end
M.scrollChild = env.CreateFrame("Frame", nil, env.UIParent)
M.frame = env.CreateFrame("Frame", nil, env.UIParent)
M.frame:Show()
-- The returned typo result runs the same native setting landing as a correctly spelled hit.
do
    Check(M.SelectPage("suite_qualityOfLife"), flavor .. ": could not open QoL for local findability")
    world.widgets:RunTimers(80)
    local popup
    for _, frame in ipairs(world.widgets.frames) do
        if frame.texts and frame.texts.title == "Quality of Life" and frame.model and frame.model.SEARCH then popup = frame break end
    end
    local search = popup and popup.model.SEARCH
    local hit
    for _, group in ipairs(search and search.Units("hide tutorail prompts") or {}) do
        for _, result in ipairs(group.settings) do
            if result.key == "hideTutorials" and result.record.section.module == "dailyComfort" then hit = result break end
        end
    end
    if Check(hit, flavor .. ": local QoL typo lost its stored setting") then
        local opened = search.Open(hit)
        world.widgets:RunTimers(80)
        local page = M.cache.suite_qualityOfLife
        local record = page.qualityOfLifeFeatureRows[hit.partKey]
        local target = M.cache.suite_qualityOfLife.wrapper._msuf2SearchHighlight
        local widget = target and target.allPoints
        Check(opened and record and record.details and record.details:IsShown() and widget
                and P.HM.GetSearchTargetPrepare(widget),
            flavor .. ": the local QoL spelling result missed its native section/control")
    end
end

for _, case in ipairs(featureAliases) do
    if P.Available(case[1]) then
        local settingKey = "msufsuite." .. case[1] .. ".enabled"
        local target
        for _, record in ipairs(ReadySearchRecords()) do
            if record.key == P.QoLView.GetFeaturePage(P.QoLView.FindFeature(case[1])) and record.exactTarget
                and record.exactTarget.settingKey == settingKey then target = record; break end
        end
        if Check(target, flavor .. ": missing feature route: " .. settingKey) then
            local selected, anchored, exact = api.OpenSearchTarget(target.key, target.label,
                target.anchorFallback or target.label, target.anchor, target.route, target.exactTarget)
            world.widgets:RunTimers(80)
            local page = M.cache[target.key]
            local editor = page and not page.qualityOfLifeFeatureRows and P.EditorRegistry.Modules()[case[1]]
            if editor then
                -- An editor page (pattern v2) shows the feature's part in its inspector.
                -- The editor shows the feature's tab and part; MSUF anchors no control of its own there.
                local _, partKey = editor.nav.Current()
                Check(selected and M.activeKey == target.key and editor.nav.ui ~= nil and partKey ~= nil,
                    flavor .. ": feature route did not reveal its editor part: " .. settingKey)
            else
                local feature = page and page.qualityOfLifeFeatureRows[target.exactTarget.sectionId]
                local view = page and page.qualityOfLifeView
                local category = feature and view and view.panels[feature.category]
                Check(selected and anchored and exact and feature and feature.details and feature.details:IsShown()
                    and category and category.frame:IsShown() and view.selected == feature.category,
                    flavor .. ": feature route did not reveal its settings: " .. settingKey)
            end
            Check(Suite.Suite.Config(case[1]).enabled == false, flavor .. ": search enabled a feature: " .. settingKey)
        end
        if case[1] == "groupDeathAlert" then CheckFeatureAliases("page visited disabled") end
    end
end
CheckFeatureAliases("details visited disabled")
-- Service and progress queries may choose a real widget after the page has been
-- visited; it must reveal the same feature and leave its enable switch off.
for _, case in ipairs(featureAliases) do
    if case[3] and P.Available(case[1]) then
        for query in pairs(case[3]) do
            local rank, results = Rank(query, function(rec) return AliasTarget(case, query, rec) end)
            local target = rank and results[rank]
            if Check(target, flavor .. ": missing service route: " .. query) then
                local selected, anchored, exact = api.OpenSearchTarget(target.key, target.label,
                    target.anchorFallback or target.label, target.anchor, target.route, target.exactTarget)
                world.widgets:RunTimers(80)
                local page = M.cache[target.key]
                local group = P.QoLView.FindFeature(case[1])
                local sectionId = "suite_qualityOfLife_" .. case[1] .. "_" .. group.sections[1]
                local feature = page and page.qualityOfLifeFeatureRows[sectionId]
                local view = page and page.qualityOfLifeView
                local category = feature and view and view.panels[feature.category]
                Check(selected and anchored and exact and feature and feature.details and feature.details:IsShown()
                    and category and category.frame:IsShown() and view.selected == feature.category,
                    flavor .. ": literal control route did not reveal its feature settings: " .. query)
                local runtime = M.RuntimeControlCatalog.Get(target.exactTarget.controlId)
                local prepare = runtime and runtime.widget and P.HM.GetSearchTargetPrepare(runtime.widget)
                Check(type(prepare) == "function" and prepare(runtime.widget, target.exactTarget) == true,
                    flavor .. ": service preparation did not report success: " .. query)
                Check(Suite.Suite.Config(case[1]).enabled == false, flavor .. ": service search enabled a feature: " .. query)
            end
        end
    end
end

-- The new control itself must remain reachable even when a short progress
-- query ranks the feature enable switch ahead of the individual setting.
if P.Available("chatProfileLinks") then
    local target
    for _, record in ipairs(ReadySearchRecords()) do
        if record.key == "suite_qualityOfLife" and record.exactTarget
            and record.exactTarget.settingKey == "msufsuite.chatProfileLinks.raidProgress" then target = record; break end
    end
    if Check(target, flavor .. ": missing applicant raid-progress control") then
        local config = Suite.Suite.Config("chatProfileLinks")
        local previous = config.raidProgress
        local selected, anchored, exact = api.OpenSearchTarget(target.key, target.label,
            target.anchorFallback or target.label, target.anchor, target.route, target.exactTarget)
        world.widgets:RunTimers(80)
        local page = M.cache.suite_qualityOfLife
        local feature = page and page.qualityOfLifeFeatureRows["suite_qualityOfLife_chatProfileLinks_profile_links"]
        local view = page and page.qualityOfLifeView
        local category = feature and view and view.panels[feature.category]
        Check(selected and anchored and exact and feature and feature.details and feature.details:IsShown()
            and category and category.frame:IsShown() and view.selected == feature.category, flavor .. ": raid-progress control route failed")
        local runtime = M.RuntimeControlCatalog.Get(target.exactTarget.controlId)
        local prepare = runtime and runtime.widget and P.HM.GetSearchTargetPrepare(runtime.widget)
        Check(type(prepare) == "function" and prepare(runtime.widget, target.exactTarget) == true,
            flavor .. ": raid-progress preparation did not report success")
        Check(config.enabled == false and config.raidProgress == previous, flavor .. ": raid-progress search changed a setting")
    end
end

if #failures > 0 then
    error("suite_search_findability_contract failed:\n  " .. table.concat(failures, "\n  "))
end
print(string.format("suite_search_findability_contract: ok (%s, %d uniquely named Suite options in the first %d)",
    flavor, tested, PALETTE))
