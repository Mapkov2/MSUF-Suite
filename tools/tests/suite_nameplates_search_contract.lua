-- Real-host Nameplates search (plan D12): the page's search (P.NameplatesSearch)
-- and MSUF's menu search both find every setting the Nameplates registry places,
-- by its name, on its part and group, before any panel was built; a hit opens
-- once through the page navigation (P.NameplatesNav, its calls recorded) with
-- the right key and plate type; search words and old section ids still land;
-- Basics copies are never hits.
--   lua suite_nameplates_search_contract.lua <suiteRoot> [Mainline|Forever] [hostRoot]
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
local env, M, world = mw.env, mw.M, mw.world
local methods = world.widgets.Methods
methods.SetTextHeight = function(self, value) self.textHeight = value end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
methods.SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end
methods.ClearTextureSlice = function() end
methods.CreateMaskTexture = function(self) return self:CreateTexture() end
methods.AddMaskTexture = function(self, mask) self.testMask = mask end
methods.RemoveMaskTexture = function(self) self.testMask = nil end
methods.SetVertexOffset = function() end
methods.SetGradient = function(self, axis) self.gradientAxis = axis end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
-- Keep the client world's active talent group for Forever spell search.
env.C_SpecializationInfo.GetSpecialization = function() return 1 end
env.C_SpecializationInfo.GetSpecializationInfo = function()
    return flavor == "Forever" and 1482 or 71, "Fixture specialization"
end
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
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

local ID, PAGE = "nameplates", "suite_nameplates"
local Search, Host, Tr = assert(P.NameplatesSearch), assert(P.NameplatesSearchHost), P.Tr
local KINDS = Search.KINDS
local failures = {}
local function Check(condition, message)
    if not condition then failures[#failures + 1] = message end
    return condition
end
local function Finish(what)
    if #failures == 0 then return end
    error(("%s (%s): %d failures, e.g.\n  %s"):format(what, flavor, #failures,
        table.concat(failures, "\n  ", 1, math.min(12, #failures))), 2)
end

-- The page navigation recording its calls; its other functions (AttachPage,
-- Current...) stay reachable.
local calls = {}
local realNav = assert(P.NameplatesNav, "the page navigation is not loaded")
local function Record(name)
    local real = realNav[name]
    return function(...)
        calls[#calls + 1] = { name, ... }
        return real(...)
    end
end
P.NameplatesNav = setmetatable({ Reveal = Record("Reveal"), RevealSection = Record("RevealSection"),
    SelectPart = Record("SelectPart") }, { __index = realNav })
local function CurrentKind() return (P.NameplatesNav.Current()) end

------------------------------------------------------------------ (a) the page search
-- What the registry places but search leaves out has no control on any page.
local spec = P.catalog[ID]
local function Excluded(key)
    if key:find(".", 1, true) then return "MSUF setting without a control of its own" end
    local rule = spec.rules[key]
    if not rule then return "not on this client" end
    if rule.hidden then return "hidden" end
    if not spec.controlAvailable(rule) then return "unavailable" end
    if P.NameplateBarTextures.LegacyRule(key) then return "retired" end
end

local function QueryFinds(memo, text, kind, entry, part, group)
    local id = kind .. "\031" .. text
    local found = memo[id]
    if not found then
        found = {}
        for _, item in ipairs(Search.Query(text, kind).settings) do found[item.key] = item end
        memo[id] = found
    end
    local item = found[entry.key]
    return item and item.partKey == part.key and item.groupId == group.id and item.kind == kind
        and item.path[1] == Tr(Search.KindLabel(kind)) and item.path[2] == Tr(part.label)
        and item.path[3] == Tr(group.title or group.id)
end

local function CheckSource(source, name)
    Search.SetSource(source)
    local memo, checked, excluded = {}, 0, {}
    for _, kind in ipairs(KINDS) do
        for _, part in ipairs(source.PartsFor(kind)) do
            for _, group in ipairs(source.GroupsFor(part, kind)) do
                for _, key in ipairs(source.SettingsFor(part, group, kind)) do
                    local entry, reason = Search.EntryFor(key), Excluded(key)
                    -- A hidden rule with an inspector row is found by the menu search only (globalOnly).
                    if entry and entry.globalOnly then entry = nil end
                    if entry then
                        checked = checked + 1
                        local home, homeGroup = P.NameplatesRegistry.HomeOf(key)
                        Check(home and homeGroup and entry.partKey == home.key and entry.groupId == homeGroup.id,
                            name .. ": " .. key .. " left the group containing its control")
                        Check(QueryFinds(memo, entry.label, kind, entry, home, homeGroup),
                            name .. ": the page search misses " .. kind .. " " .. key .. " by \"" .. entry.label .. "\"")
                    else
                        Check(reason ~= nil, name .. ": " .. key .. " has a control but no search entry")
                        excluded[reason or "?"] = (excluded[reason or "?"] or 0) + 1
                    end
                end
            end
        end
    end
    Check(checked > 2500, name .. ": only " .. checked .. " settings on their plate types")
    return checked, excluded
end
local checked, excluded = CheckSource(Search.Source(), "active source")
Search.SetSource(nil)
Finish("page search finds every setting")

-- Translated and English names, accents, compound words.
do
    local entry = assert(Search.EntryFor("enemyCastHeight"), "no entry for the castbar height")
    local english, tr = entry.english, M.Tr
    M.Tr = function(text) if text == english then return "Zauberleistenh\195\182he" end return tr and tr(text) or text end
    Search.SetSource(nil)
    local function Has(text)
        for _, item in ipairs(Search.Query(text, "enemy").settings) do if item.key == "enemyCastHeight" then return item.tier end end
    end
    Check(Has("ZAUBERLEISTENH\195\150HE") == 1, "the translated name with an accented capital is not an exact hit")
    Check(Has("zauberleistenhohe") == 1, "the translated name typed without its accent is not an exact hit")
    Check(Has(english) == 1, "the English name is not an exact hit next to the translation")
    Check(Has("leistenhohe") == 4, "a word inside the translated compound is not found")
    Check(Has("enemyCastHeight") == 4 or Has("enemyCastHeight") == 1, "the setting key does not find its setting")
    M.Tr = tr
    Search.SetSource(nil)
    Finish("translated and English names")
end

------------------------------------------------------------------ (d) search words and no hit
local function PartHits(result)
    local set = {}
    for _, item in ipairs(result.parts) do set[item.partKey] = true end
    return set
end
do
    Check(PartHits(Search.Query("skull", "enemy")).raidIcon, "skull does not find the raid marker")
    for query, key in pairs({
        ["arrow width"] = "enemyTargetMarkerSize", ["arrow height"] = "enemyTargetHeight",
        ["focus arrows"] = "enemyFocusMarkerStyle", ["mouseover marker"] = "enemyMouseoverMarkerStyle",
        ["quest remaining"] = "enemyExtraTextQuestFormat", ["mythic points"] = "enemyExtraTextForcesFormat",
        ["important cast marker"] = "enemyCastImportantMarker", ["target spell marker"] = "enemyCastOnYouMarker",
        ["not in pull"] = "enemyFadeNotInPull",
    }) do
        local found = false
        for _, entry in ipairs(Search.Query(query, "enemy").settings) do
            if entry.key == key then found = true end
        end
        Check(found, query .. " did not find " .. key)
    end
    local kick = PartHits(Search.Query("kick", "enemy"))
    Check(kick.castShield, "kick does not find the cast shield")
    local interrupt = Search.Query("interrupt", "enemy")
    Check(PartHits(interrupt).castShield, "interrupt does not find the cast shield")
    local inGroup = false
    for _, item in ipairs(interrupt.settings) do
        if item.partKey == "cast" and item.groupId == "interrupt" then inGroup = true end
    end
    Check(inGroup, "interrupt does not find the castbar's Interrupt settings")
    local hp = PartHits(Search.Query("hp", "friendly"))
    Check(hp.health and hp.healthText, "hp does not find the health bar and health text")
    local none = Search.Query("zzqxv", "enemy")
    Check(#none.parts == 0 and #none.settings == 0 and #none.otherKinds == 0, "a query that names nothing found something")
    local empty = Search.Query("   ", "enemy")
    Check(#empty.parts + #empty.settings + #empty.otherKinds == 0, "an empty query found something")
    -- Other plate types: the friendly castbar from the enemy tab.
    local other = Search.Query("castbar height", "enemy")
    local friendly
    for _, item in ipairs(other.otherKinds) do if item.key == "friendlyCastHeight" then friendly = item end end
    Check(friendly and friendly.kind == "friendly", "the friendly castbar height is not under the other plate types")
    Check(Search.Query("castbar height", "enemy", 1).settings[2] == nil, "the result limit was ignored")
    Finish("search words")
end

------------------------------------------------------------------ (b) MSUF's menu search
P.InvalidateSearch()
local api = M.Search._CoreAPI
local function Ready()
    api.GetSearchRecords()
    local ready = false
    if api.WhenIndexReady then assert(api.WhenIndexReady(function() ready = true end)) else ready = true end
    for _ = 1, 1000 do
        if ready then break end
        mw:RunTimers(1000)
    end
    assert(ready, "the search index did not settle")
    return api.GetSearchRecords()
end
assert(not M.cache[PAGE], "the Nameplates page was built before the search")
local records, bySetting = {}, {}
local function RecordFor(entry)
    if entry.host then return records[entry.sectionId .. "\031" .. entry.label] end
    return bySetting["msufsuite.nameplates." .. entry.key]
end
local function Matches(rec, entry)
    local target = rec.exactTarget or {}
    if rec.key ~= PAGE or target.sectionId ~= entry.sectionId then return false end
    if entry.host then return rec.label == entry.label end
    return target.settingKey == "msufsuite.nameplates." .. entry.key
end
for _, rec in ipairs(Ready()) do
    local target = rec.exactTarget
    if rec.key == PAGE and target then
        if target.settingKey then
            Check(not bySetting[target.settingKey], "two search records for " .. target.settingKey)
            bySetting[target.settingKey] = rec
        elseif target.sectionId then
            records[target.sectionId .. "\031" .. tostring(rec.label)] = rec
        end
    end
end
Check(not M.cache[PAGE], "the menu search built the Nameplates page")
local stages, hosted = { 0, 0, 0, 0 }, 0
for _, entry in ipairs(Search.Entries()) do
    local rec = RecordFor(entry)
    if entry.host then hosted = hosted + 1 end
    if Check(rec and Matches(rec, entry), "MSUF's search has no record for " .. entry.key .. " on " .. entry.sectionId) then
        local kind = entry.kindList[1]
        local queries = { entry.label, entry.info.label .. " " .. entry.label,
            Tr(Search.KindLabel(kind)) .. " " .. entry.info.label .. " " .. entry.label,
            Tr(Search.KindLabel(kind)) .. " " .. entry.info.label .. " " .. entry.groupInfo.title .. " " .. entry.label }
        local stage
        for index, query in ipairs(queries) do
            for _, result in ipairs(api.SearchPages(query)) do
                if Matches(result, entry) then stage = index break end
            end
            if stage then break end
        end
        if Check(stage, "MSUF's search misses " .. entry.key .. " by \"" .. entry.label .. "\" and its path") then
            stages[stage] = stages[stage] + 1
        end
    end
end
Check(hosted > 0, "MSUF's own nameplate settings have no rows with the page navigation")
Finish("MSUF's search finds every setting")

-- Search words reach MSUF's search too; nothing for a word nothing has.
do
    local raid = false
    for _, result in ipairs(api.SearchPages("skull")) do
        local group = result.key == PAGE and Search.GroupFor((result.exactTarget or {}).sectionId or "")
        if group and group.partKey == "raidIcon" then raid = true end
    end
    Check(raid, "MSUF's search does not find the raid marker by skull")
    for _, result in ipairs(api.SearchPages("zzqxv")) do Check(result.key ~= PAGE, "zzqxv found a Nameplates row") end
    Finish("search words in MSUF's search")
end

local Open = (M.Search._RoutingAPI or api).OpenSearchTarget

------------------------------------------------------------------ (c) a hit opens through the navigation
local function Revealed(name)
    for _, call in ipairs(calls) do
        if call[1] == name then return call end
    end
end
-- Every row, Fonts- and Bars-owned settings too: the page shows them (plan D8).
-- While MSUF's shared font is in use the page has no row for the Suite's own
-- text settings (font = "suite"): their hits open MSUF's Fonts page instead.
local function FontsPage(entry)
    local record = P.NameplatesRegistry.Setting(entry.key)
    if not (record and record.font == "suite" and not P.NameplatesSettingRows.SuiteFont()) then return nil end
    return (P.NameplateFonts.TargetForSetting("msufsuite.nameplates." .. entry.key))
end
local opened, onFonts = 0, 0
for index, entry in ipairs(Search.Entries()) do
    local rec = RecordFor(entry)
    local fonts = rec and FontsPage(entry)
    if fonts then
        calls = {}
        Open(rec.key, rec.label, rec.label, rec.anchor, rec.route, rec.exactTarget)
        if Check(M.activeKey == fonts and #calls == 0, "opening " .. entry.key .. " did not open MSUF's " .. fonts .. " page ("
            .. tostring(M.activeKey) .. ", " .. #calls .. " navigation calls)") then onFonts = onFonts + 1 end
    elseif rec then
        local want = Search.KindFor(entry, CurrentKind())
        calls = {}
        Open(rec.key, rec.label, rec.label, rec.anchor, rec.route, rec.exactTarget)
        local call, count = Revealed("Reveal"), 0
        for _, made in ipairs(calls) do if made[1] == "Reveal" then count = count + 1 end end
        if Check(call and M.activeKey == PAGE, "opening " .. entry.key .. " did not reach the navigation ("
            .. tostring(M.activeKey) .. ")") then
            opened = opened + 1
            Check(count == 1 and call[2] == entry.key and call[3] and call[3].kind == want,
                ("opening %s revealed %s on %s (%d calls), want %s on %s"):format(entry.key, tostring(call[2]),
                    tostring(call[3] and call[3].kind), count, entry.key, tostring(want)))
        end
        if index % 50 == 0 then mw:RunTimers(1000) end
    end
end
mw:RunTimers(1000)
-- MSUF asks for a hit's section again while it scrolls to it and prepares the
-- found row: the hit still reveals once.
do
    local rec = assert(RecordFor(assert(Search.EntryFor("enemyCastHeight"))), "no record for the castbar height")
    calls = {}
    Open(rec.key, rec.label, rec.label, rec.anchor, rec.route, rec.exactTarget)
    mw:RunTimers(1000)
    local opens = #calls
    Check(opens == 1 and calls[1][1] == "Reveal", ("one castbar height hit made %d navigation calls"):format(opens))
end
-- The page's search box opens through the same navigation.
calls = {}
local first = Search.Query("castbar height", "enemy").settings[1]
Check(Search.Open(first) and Revealed("Reveal") and Revealed("Reveal")[2] == "enemyCastHeight"
    and Revealed("Reveal")[3].kind == "enemy", "the page search did not open the castbar height")
calls = {}
Check(Search.Open(Search.Query("skull", "enemy").parts[1]) and Revealed("SelectPart")
    and Revealed("SelectPart")[2] == "raidIcon" and Revealed("SelectPart")[3].tab == nil, "a part result did not open its part like a list click")
Finish("a hit opens through the navigation")

------------------------------------------------------------------ (e) old section ids
local LEGACY = { "castbar", "enemyPower", "auraWorkspace", "enemyVisibility", "auraSpellEmphasis", "platePersonalDisplay",
    "platePvpMarkers", "plateHealthDisplay", "enemyBasics", "neutralBasics", "enemyStyle", "neutralStyle",
    "enemyText", "enemyMarkers", "neutralMarkers", "classResources", "friendlyBasics", "friendlyNpcBasics", "friendlyStyle",
    "friendlyNpcStyle", "friendlyText", "friendlyCast", "friendlyMarkers", "friendlyNpcMarkers", "enemyRange",
    "enemyOpacity", "neutralRange", "neutralOpacity", "friendlyRange", "friendlyOpacity", "friendlyNpcRange",
    "friendlyNpcOpacity", "more", "preview_enemy", "preview_friendly", "preview_current", "preview_neutral" }
local source = Search.Source()
for _, id in ipairs(LEGACY) do
    local part, group = source.LegacySection("suite_nameplates_" .. id)
    Check(part and group and source.SettingsFor(part, group, "enemy") ~= nil, "old section " .. id .. " has no part")
end
local offsetPart = source.LegacySection("suite_nameplates_status_offset_enemyRaidIconOffsetX")
Check(offsetPart and offsetPart.key == "raidIcon", "an old status offset id does not reach its part")
for _, id in ipairs(LEGACY) do
    calls = {}
    local handled = Host.ResolveSection("suite_nameplates_" .. id)
    Check(handled and Revealed("RevealSection") and Revealed("RevealSection")[2] == "suite_nameplates_" .. id,
        "old section " .. id .. " did not reach the navigation")
end
calls = {}
Check(Host.ResolveSection("suite_nameplates_status_offset_enemyRaidIconOffsetX") and Revealed("Reveal")
    and Revealed("Reveal")[2] == "enemyRaidIconOffsetX", "an old status offset did not reveal its setting")
calls = {}
Check(Host.ResolveSection("suite_nameplates_cast") and Revealed("SelectPart") and Revealed("SelectPart")[2] == "cast",
    "a part section did not select its part")
calls = {}
Check(Host.ResolveSection("suite_nameplates_cast_colors") and Revealed("Reveal")
    and Search.EntryFor(Revealed("Reveal")[2]).sectionId == "suite_nameplates_cast_colors", "a group section did not open the group")
Check(not Host.ResolveSection("suite_nameplates_unknownThing"), "an unknown section was taken")
-- Saved favourites and links reach the page through MSUF's own routing (ids
-- the accordion page never builds; its own sections still answer for themselves).
for _, target in ipairs({ { sectionId = "suite_nameplates_preview_enemy", call = "RevealSection" },
    { sectionId = "suite_nameplates_status_offset_enemyRaidIconOffsetX", call = "Reveal" } }) do
    local call = target.call
    target.pageKey, target.call, calls = PAGE, nil, {}
    Open(PAGE, "", nil, nil, { accordion = { [PAGE .. ":" .. target.sectionId] = true } }, target)
    Check(Revealed(call), "a saved link to " .. target.sectionId .. " did not reach the navigation")
end
mw:RunTimers(1000)
Finish("old section ids")

------------------------------------------------------------------ (f) Basics copies are never hits
do
    local Workspace, Elements = P.NameplatesWorkspace, P.NameplatesElements
    assert(M.SelectPage(PAGE))
    mw:RunTimers(1000)
    local preview = Workspace.ui and Workspace.ui.preview
    local inspector = preview and preview.inspector
    if inspector then
        inspector:ClearAllPoints()
        inspector:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 0, 0)
        inspector:SetSize(280, 480)
        inspector:Show()
        local copies = 0
        for _, key in ipairs({ "health", "cast", "name", "raidIcon", "castShield" }) do
            Elements.Inspect(preview, Elements.BY_KEY[key], true)
            P.NameplatesInspector.ShowTab(preview, "basics")
            local function Walk(frame, depth)
                if depth > 30 or not frame or not frame.GetChildren then return end
                if frame._msuf2ControlKind then
                    copies = copies + 1
                    Check(not (M.RuntimeControlCatalog.FindByWidget and M.RuntimeControlCatalog.FindByWidget(frame)),
                        "a Basics copy in the " .. key .. " inspector owns a search record")
                end
                for _, child in ipairs({ frame:GetChildren() }) do Walk(child, depth + 1) end
            end
            Walk(inspector.current, 0)
        end
        -- A homes page has no Basics view at all: no copies there.
        if P.EditorHomes.Of(P.EditorShell.Module("nameplates")) then
            Check(copies == 0, "a homes page shows Basics copies")
        else
            Check(copies > 5, "the inspector showed no Basics rows")
        end
    end
    -- The rows name each setting once.
    local seen = {}
    for _, row in ipairs(P.SearchRows()) do
        if row.pageKey == PAGE and row.settingKey then
            Check(not seen[row.settingKey], "two search rows for " .. row.settingKey)
            seen[row.settingKey] = true
        end
    end
    -- All settings rows (the inspector's allHolder) are the page's controls;
    -- only the Basics view (its clip) holds copies.
    local basics = inspector and inspector.clip
    local function InBasics(region)
        while region and region ~= basics do region = region.GetParent and region:GetParent() or nil end
        return basics ~= nil and region == basics
    end
    P.InvalidateSearch()
    for _, rec in ipairs(Ready()) do
        local setting = rec.key == PAGE and rec.exactTarget and rec.exactTarget.settingKey
        if setting then
            local _, widget = M.RuntimeControlCatalog.FindBySettingKey(setting, PAGE)
            Check(not InBasics(rec.anchor) and not InBasics(widget), "search lands on the Basics copy of " .. setting)
        end
    end
    for _, query in ipairs({ "size", "color", "font", "health" }) do
        local result, keys = Search.Query(query, "enemy"), {}
        for _, item in ipairs(result.settings) do
            Check(not keys[item.key], "the page search lists " .. item.key .. " twice for " .. query)
            Check(Search.GroupFor(item.sectionId), "the page search lists " .. item.key .. " outside its group")
            keys[item.key] = true
        end
    end
    Finish("Basics copies")
end

local skipped = {}
for reason, count in pairs(excluded) do skipped[#skipped + 1] = reason .. " " .. count end
table.sort(skipped)
print(("ok Nameplates search (%s): %d settings on their plate types, %d menu rows by name (%d with part, %d with type, %d with group), "
    .. "%d opened through the navigation, %d on MSUF's Fonts page; without a control: %s"):format(flavor, checked,
    stages[1], stages[2], stages[3], stages[4], opened, onFonts, table.concat(skipped, ", ")))
