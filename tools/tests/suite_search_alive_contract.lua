-- The Suite's half of a search that stays alive while the menu is open and costs nothing in combat.
--
-- 1. A Suite switch result shows the saved state, flips it through the page's own row (P.RuleRow, the
--    control the page paints) as one history step and asks the menu to repaint the page; its undo snapshot
--    takes the click back; a change made on the page shows on the result's switch at the next paint. A
--    folded switch (several bars or plates) offers no switch: it only opens the place (rule agreed with
--    core, API-NOTES). On means what the result's name says, also for a "Hide ..." rule named by its line.
-- 2. A value-only write (a switch, a slider) keeps the Suite rows: no provider invalidation, the same
--    records. A change of what exists (a module turned on or off) or of text the rows show (a data bar's
--    name, a place's source) invalidates. The folded check needs core's engine (skipped without Search.Rank).
-- 3. In combat and with the menu closed, nothing the Suite feeds into the search runs: no provider row
--    build, no switch state read, no action, no context check. The only Suite search call allowed is the
--    write signal itself marking the rows for the next build (P.SearchValuesWritten, P.InvalidateSearch).
--    The provider files register no events, timers or OnUpdate scripts.
--   lua suite_search_alive_contract.lua <suiteRoot> [Mainline|Forever] [hostRoot]
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local host = (arg[3] or (root .. "/../MidnightSimpleUnitFrames-8.0")):gsub("\\", "/"):gsub("/$", "")
local S = dofile(root .. "/tools/tests/suite_search_world.lua")(root, host, flavor, "enUS", true)
local P, M, api, env, world = S.P, S.M, S.api, S.env, S.world
local Search = M.Search

local failures = {}
local function Check(condition, message)
    if not condition then failures[#failures + 1] = flavor .. ": " .. message end
    return condition
end
local function Drain()
    for _ = 1, 3000 do
        if #world.widgets.timers == 0 then return end
        world.widgets:RunTimers(1000)
    end
end

local records = S.Ready()
Drain()
Check(#records > 0, "the index has no records")

local invalidations = 0
local invalidate = M.InvalidateSearchProvider
M.InvalidateSearchProvider = function(name, ...)
    if name == "MSUF_Suite" then invalidations = invalidations + 1 end
    return invalidate(name, ...)
end
local repaints = 0
local requestRefresh = M.RequestRefresh
M.RequestRefresh = function(ctx, reason, ...)
    if reason == "suite" then repaints = repaints + 1 end
    return requestRefresh(ctx, reason, ...)
end

-- An unfolded Suite rule switch found by its own name, and a folded one.
local PREFERRED = { chat = 1, minimap = 2, tooltipAppearance = 3, bags = 4 }
local single, singleQuery, folded, foldedQuery
local candidates = {}
for _, rec in ipairs(records) do
    local row = rawget(rec, "providerRow")
    if row and row.suiteSwitchModule and rec.kind == "toggle" then candidates[#candidates + 1] = rec end
end
table.sort(candidates, function(a, b)
    local pa = PREFERRED[a.providerRow.suiteSwitchModule] or 99
    local pb = PREFERRED[b.providerRow.suiteSwitchModule] or 99
    if pa ~= pb then return pa < pb end
    return tostring(a.label) < tostring(b.label)
end)
for _, rec in ipairs(candidates) do
    if single and folded then break end
    local query = rec.label
    for _, result in ipairs(api.SearchPages(query)) do
        local row = rawget(result, "providerRow")
        if row and row.searchSwitch and result.kind == "toggle" then
            if rawget(result, "foldMembers") then
                if not folded then folded, foldedQuery = result, query end
            elseif not single and row.suiteSwitchModule then
                single, singleQuery = result, query
            end
        end
    end
end
Check(single, "no unfolded Suite switch among the results")
-- Folded results come with core's engine (Search.Rank, core-01..04); a host without it has none to check.
if Search.Rank then Check(folded, "no folded Suite switch among the results")
else print("suite_search_alive_contract " .. flavor .. ": host has no Search.Rank, folded switch check skipped") end

local parent = env.CreateFrame("Frame", nil, env.UIParent)
local function Click(button) button:GetScript("OnClick")(button) end
if single then
    local row = single.providerRow
    local id, key = row.suiteSwitchModule, row.suiteSwitchKey
    local before = P.Get(id, key) == true
    Check(Search.PaintSwitch(parent, single, singleQuery) > 0, "Suite switch offered no on/off: " .. single.label)
    local button = parent._msuf2SearchSwitch
    Check(button and button._current == before, "switch shows a state other than the saved one")
    M.searchResults, M.searchResultsQuery = { single }, singleQuery
    invalidations, repaints = 0, 0
    local kept = api.GetSearchRecords()
    -- The click is a page write: one history step, whose Suite snapshot gives the old value back.
    local steps, runWithHistory = 0, M.RunWithHistory
    M.RunWithHistory = function(...) steps = steps + 1 return runWithHistory(...) end
    local snapshot = P.CaptureHistoryState()
    Click(button)
    M.RunWithHistory = runWithHistory
    Check(steps == 1, "the result switch made " .. steps .. " history steps, not one")
    Check((P.Get(id, key) == true) == not before, "result switch did not write " .. id .. "." .. key)
    Check(button._current == not before, "result switch did not show the new state")
    Check(repaints > 0, "result switch did not ask the menu to repaint the page")
    Check(row.suiteSwitchRow and row.suiteSwitchRow.get() == not before,
        "the page's own row does not read the value the switch wrote")
    Drain()
    Check(invalidations == 0, "a switch write invalidated the Suite rows (" .. invalidations .. ")")
    Check(api.GetSearchRecords() == kept and #kept > 0, "a switch write rebuilt or emptied the records")
    -- Undo restores this snapshot (MSUF's Undo hands it back to P.RestoreHistoryState); the stub client cannot
    -- re-apply all of MSUF's frames, so the Suite's half runs alone. A restore may rebuild (it replaces the
    -- whole Suite state), so it is not counted.
    Check(P.RestoreHistoryState(snapshot), "the Suite refused its undo snapshot")
    Drain()
    Search.PaintSwitch(parent, single, singleQuery)
    Check((P.Get(id, key) == true) == before and button._current == before, "Undo did not give back " .. id .. "." .. key)
    -- A write on the page shows on the result at its next paint.
    invalidations = 0
    P.Set(id, key, not before)
    Search.PaintSwitch(parent, single, singleQuery)
    Check(button._current == not before, "the result switch did not follow a page write")
    P.Set(id, key, before)
    Check(invalidations == 0, "a page write invalidated the Suite rows")
end

-- A slider write changes a value only.
invalidations = 0
local size = P.Get("chat", "fontSize")
if type(size) == "number" then
    P.Set("chat", "fontSize", size + 1)
    P.Set("chat", "fontSize", size)
    Check(invalidations == 0, "a slider write invalidated the Suite rows")
end
-- A module switch changes what exists (rows of a module that is off read "Off > ...").
invalidations = 0
local enabled = P.Get("chat", "enabled") == true
P.Set("chat", "enabled", not enabled)
Check(invalidations > 0, "turning a module off did not invalidate the Suite rows")
P.Set("chat", "enabled", enabled)
Drain()
records = S.Ready()
Drain()

-- Skinning styles Blizzard's damage meter only while the Suite's own is off: both searches follow that switch.
do
    local key, meterOn = "skin:skins.damageMeter", P.Get("damageMeter", "enabled")
    local skinning = P.EditorRegistry.Module("skinning")
    local function Listed(on)
        P.Set("damageMeter", "enabled", on)
        Drain()
        Check(P.S.OwnsBlizzardSurface("damageMeter") == on, "the fixture's damage meter did not follow its switch")
        local menu, page = false, false
        for _, rec in ipairs(S.Ready()) do
            local row = rawget(rec, "providerRow")
            menu = menu or row and row.settingKey == "msufsuite.skin.skins.damageMeter" or false
        end
        for _, scope in ipairs(skinning.registry.Scopes()) do
            for _, hit in ipairs(skinning.search.Query("Style Blizzard damage meter", scope).settings) do page = page or hit.key == key end
        end
        return menu, page
    end
    for _, on in ipairs({ true, false, true }) do
        local menu, page = Listed(on)
        Check(menu == not on, "menu search " .. (menu and "lists" or "misses") .. " Blizzard's meter, Suite meter on: " .. tostring(on))
        Check(page == not on, "page search " .. (page and "lists" or "misses") .. " Blizzard's meter, Suite meter on: " .. tostring(on))
    end
    P.Set("damageMeter", "enabled", meterOn)
    Drain()
    records = S.Ready()
    Drain()
end

-- A data bar's name and its places' sources are in its rows' text: changing one rebuilds the rows.
local function Shows(text)
    local count = 0
    for _, rec in ipairs(records) do
        for _, field in ipairs({ "label", "section", "hint" }) do
            local value = rawget(rec, field)
            if type(value) == "string" and value:find(text, 1, true) then count = count + 1 break end
        end
    end
    return count
end
local bar = P.Available("dataTexts") and P.Suite.DataTextBarIDs(P.S.Config("dataTexts"))[1]
if bar then
    local nameKey, slotKey = "bar" .. bar .. "Name", "bar" .. bar .. "Slot1"
    local name, source = P.Get("dataTexts", nameKey), P.Get("dataTexts", slotKey)
    invalidations = 0
    P.Set("dataTexts", nameKey, "Zeta Probe")
    Check(invalidations > 0, "renaming a data bar kept the rows with its old name")
    Drain()
    records = S.Ready()
    Drain()
    Check(Shows("Zeta Probe") > 0, "no row shows the data bar's new name")
    P.Set("dataTexts", nameKey, name or "")
    invalidations = 0
    P.Set("dataTexts", slotKey, source == 2 and 3 or 2)
    Check(invalidations > 0, "changing a place's source kept the rows with the old source")
    P.Set("dataTexts", slotKey, source)
    Drain()
    records = S.Ready()
    Drain()
else
    Check(not P.Available("dataTexts"), "Data Bars are on but have no bar")
end

-- On and Off mean what the result's name says. A "Hide the ... line" rule is shown under the line's own name, so its
-- switch and its text in the page's search read and write the opposite; a name that stands for a choice of several
-- settings has no switch, and no On or Off either.
local function Result(id, key, query)
    for _, result in ipairs(api.SearchPages(query)) do
        local row = rawget(result, "providerRow")
        if row and row.settingKey == "msufsuite." .. id .. "." .. key then return result end
    end
end
local function PageText(modId, key, query)
    local search = P.EditorRegistry.Module(modId).search
    for _, scope in ipairs(P.EditorRegistry.Module(modId).registry.Scopes()) do
        for _, hit in ipairs(search.Query(query, scope).settings) do
            if hit.key == key then return search.List().Value(hit) end
        end
    end
    return "no result"
end
for query, key in pairs({ Guild = "hideGuild", Realm = flavor == "Mainline" and "hideRealm" or nil, PvP = "hidePvP",
    ["Faction line"] = "hideFaction", ["Unit titles"] = "titles" }) do
    local result, lineKey = Result("tooltipDetails", key, query), "tooltipDetails:" .. key
    if Check(result, "no result for the tooltip line " .. query) then
        local before, shown = P.Get("tooltipDetails", key), P.TooltipsAdapter.LineOn(lineKey)
        Check(Search.PaintSwitch(parent, result, query) > 0, query .. " offers no switch")
        local button = parent._msuf2SearchSwitch
        Check(button._current == shown, query .. " reads " .. tostring(button._current) .. " while the line's state is "
            .. tostring(shown))
        Check(PageText("tooltipAppearance", lineKey, query) == (shown and "On" or "Off"), query .. " is wrong in the page's search")
        M.searchResults, M.searchResultsQuery = { result }, query
        Click(button)
        Check(P.TooltipsAdapter.LineOn(lineKey) == not shown and button._current == not shown,
            "a click on " .. query .. " did not turn the line " .. (shown and "off" or "on"))
        P.Set("tooltipDetails", key, before)
    end
end
for query, setting in pairs({ ["In raids"] = "objectives.hideInRaid", ["Background texture"] = "chat.panelGradient",
    ["Bar 1 page in forms and stances"] = "actionbars.disableFormPaging" }) do
    local id, key = setting:match("^(.-)%.(.+)$")
    local result = Result(id, key, query)
    if Check(result, "no result for " .. query) then
        Check(Search.PaintSwitch(parent, result, query) == 0, query .. " offers one setting's switch for the whole choice")
        Check(PageText(id, key, query) == nil, query .. " shows one setting's state for the whole choice")
    end
end

if folded then
    local before = {}
    for _, member in ipairs(folded.foldMembers) do
        local row = rawget(member, "providerRow")
        if row and row.suiteSwitchModule then before[#before + 1] = { row, P.Get(row.suiteSwitchModule, row.suiteSwitchKey) } end
    end
    Check(Search.PaintSwitch(parent, folded, foldedQuery) == 0, "folded switch offered one copy's switch: " .. folded.label)
    for _, entry in ipairs(before) do
        Check(P.Get(entry[1].suiteSwitchModule, entry[1].suiteSwitchKey) == entry[2], "painting a folded switch wrote a copy")
    end
end

-- Calls into the Suite's search files while combat runs and while the menu is closed.
local SEARCH_FILES = { "Menu/Search.lua", "Menu/SearchActions.lua", "Menu/SearchProvider.lua", "Menu/SearchSpells.lua",
    "Menu/SearchWords.lua", "Menu/EditorSearch.lua", "Menu/EditorSearchHost.lua", "NameplatesSearch.lua",
    "NameplatesSearchHost.lua", "Shell/Search.lua" }
local function IsSearchFile(source)
    for _, name in ipairs(SEARCH_FILES) do
        if source:sub(-#name) == name then return true end
    end
    return false
end
local SIGNAL = { [P.SearchValuesWritten] = true, [P.InvalidateSearch] = true }
local function CountCalls(work)
    local calls, signals, seen = 0, 0, {}
    debug.sethook(function()
        local info = debug.getinfo(2, "Sf")
        if info and info.source and IsSearchFile(info.source) then
            if SIGNAL[info.func] then signals = signals + 1
            else
                calls = calls + 1
                seen[info.short_src .. ":" .. tostring(info.linedefined)] = true
            end
        end
    end, "c")
    work()
    debug.sethook()
    local where = {}
    for name in pairs(seen) do where[#where + 1] = name end
    table.sort(where)
    return calls, signals, table.concat(where, ", ")
end
local function Activity(menuOpen)
    -- The player types, the list repaints and clicks a switch, the page writes, frames pass. With the
    -- menu closed there is no list: only writes from elsewhere and frames.
    api.SearchPages("chat font size")
    if single and menuOpen then
        Search.PaintSwitch(parent, single, singleQuery)
        M.searchResults, M.searchResultsQuery = { single }, singleQuery
        if parent._msuf2SearchSwitch then Click(parent._msuf2SearchSwitch) end
    end
    P.Refresh()
    for _ = 1, 50 do world.widgets:RunTimers(16) end
    world:FireEvent("UNIT_HEALTH", "player")
    world:FireEvent("UNIT_AURA", "player")
    world:FireEvent("PLAYER_TARGET_CHANGED")
end

local inCombat, affecting = env.InCombatLockdown, env.UnitAffectingCombat
env.InCombatLockdown = function() return true end
env.UnitAffectingCombat = function() return true end
world:FireEvent("PLAYER_REGEN_DISABLED")
local calls, signals, where = CountCalls(function() Activity(true) end)
print(string.format("combat, menu open: %d Suite search calls, %d write signals", calls, signals))
Check(calls == 0, "combat ran Suite search code: " .. where)
env.InCombatLockdown, env.UnitAffectingCombat = inCombat, affecting
world:FireEvent("PLAYER_REGEN_ENABLED")
Drain()

local frame = M.frame
local shown = frame.IsShown
frame.IsShown = function() return false end
calls, signals, where = CountCalls(function() Activity(false) end)
print(string.format("menu closed: %d Suite search calls, %d write signals", calls, signals))
Check(calls == 0, "a closed menu ran Suite search code: " .. where)
frame.IsShown = shown
Drain()

-- No event, timer or frame script in the provider files (the parts list's find field lives elsewhere).
for _, path in ipairs({ "MSUF_Suite_Options/Menu/Search.lua", "MSUF_Suite_Options/Menu/SearchActions.lua",
    "MSUF_Suite_Options/Menu/SearchProvider.lua", "MSUF_Suite_Options/Menu/SearchSpells.lua",
    "MSUF_Suite_Options/Menu/SearchWords.lua", "MSUF_Suite_Options/Menu/EditorSearchHost.lua",
    "MSUF_Suite_Options/Pages/Nameplates/NameplatesSearchHost.lua" }) do
    local file = io.open(root .. "/" .. path, "rb")
    if Check(file, "missing " .. path) then
        local text = file:read("*a")
        file:close()
        for _, word in ipairs({ "RegisterEvent", "RegisterUnitEvent", "OnUpdate", "NewTicker", "PLAYER_REGEN" }) do
            Check(not text:find(word, 1, true), path .. " uses " .. word)
        end
    end
end

M.InvalidateSearchProvider, M.RequestRefresh = invalidate, requestRefresh
if #failures > 0 then error(table.concat(failures, "\n")) end
print("suite_search_alive_contract " .. flavor .. ": ok (" .. tostring(single and single.label) .. "; folded "
    .. tostring(folded and folded.label) .. ")")
