-- Every Suite setting the menu search finds has German and English everyday words
-- (tools/search_words/setting_words.<locale>.tsv): players rarely know a setting's official name.
-- A setting without them is printed as "no search words<TAB>id<TAB>place > name (kind)"; core's
-- tools/search_words/new_settings.py turns these lines into the list to fill in.
--   lua suite_search_words_contract.lua <suiteRoot> [Mainline|Forever] [hostRoot]
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local host = (arg[3] or (root .. "/../MidnightSimpleUnitFrames-8.0")):gsub("\\", "/"):gsub("/$", "")
local S = dofile(root .. "/tools/tests/suite_search_world.lua")(root, host, flavor, "enUS", true)

local lists = {}
for _, locale in ipairs({ "deDE", "enUS" }) do
    local ids = {}
    for line in io.lines(root .. "/tools/search_words/setting_words." .. locale .. ".tsv") do
        for id in (line:match("^([^\t#]+)\t") or ""):gmatch("[^,]+") do ids[id] = true end
    end
    lists[#lists + 1] = ids
end
local missing, seen, count = {}, {}, 0
for _, row in ipairs(S.P.SearchRows()) do
    local id = row.settingKey or row.controlId
    -- Pages, sections and answers are found by their name and text.
    if id and row.kind ~= "page" and row.kind ~= "section" and row.kind ~= "faq" and not seen[id] then
        seen[id], count = true, count + 1
        for _, ids in ipairs(lists) do
            if not (ids[id] or row.controlId and ids[row.controlId]) then
                local place = row.section or row.hint
                missing[#missing + 1] = id .. "\t" .. (place and place .. " > " or "") .. row.label .. " (" .. row.kind .. ")"
                break
            end
        end
    end
end
table.sort(missing)
for _, line in ipairs(missing) do print("no search words\t" .. line) end
print(string.format("suite search words (%s): %d settings, %d without words", flavor, count, #missing))
assert(count > 3000, "the search lost its Suite settings: " .. count)
assert(#missing == 0, "settings without search words: run core's tools/search_words/new_settings.py")

-- Cover the original rank API and the list-based index independently.
local function CheckHost(locale, modern)
    local rank = modern and { lists = {} } or {}
    local P = { searchRank = rank, Suite = { HostBridge = { EffectiveLocale = function() return locale end } } }
    local env = setmetatable({ MSUF = { LOCALE = locale } }, { __index = _G })
    local chunk = assert(loadfile(root .. "/MSUF_Suite_Options/Menu/SearchWords.lua"))
    setfenv(chunk, env)("MSUF_Suite_Options", P)
    local function get(id) return P.SearchWordsFor({settingKey=id}) end
    if modern then
        assert(#rank.lists == 2 and not get("msufsuite.actionbars.look"))
    else
        local first = assert(get("msufsuite.actionbars.look"), "legacy Rank lost setting words")
        assert(get("msufsuite.minimap.stylePreset"), "second key of a shared word list lost its words")
        for line in io.lines(root .. "/tools/search_words/setting_words." .. locale .. ".tsv") do
            local ids, words = line:match("^([^\t#]+)\t(.+)")
            if ids then
                for id in ids:gmatch("[^,]+") do
                    local actual = assert(get(id), id)
                    for word in words:gmatch("[a-z0-9]+") do
                        assert(actual:find(word,1,true), id .. " lost " .. word)
                    end
                end
            end
        end
        assert(get("msufsuite.actionbars.look") == first and not get("not-a-setting"))
    end
end
for _, language in ipairs({"deDE", "enUS"}) do CheckHost(language, false) CheckHost(language, true) end
