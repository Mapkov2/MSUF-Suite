-- Offline only. Compare the actual Core 8 search provider and the Chat editor's
-- placements without depending on Lua table iteration order.
local root, host, flavor = assert(arg[1]), assert(arg[2]), assert(arg[3])
local world = dofile(root .. "/tools/tests/suite_search_world.lua")(root, host, flavor, "enUS", true)
local function Row(...)
    local fields = {}
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if value == nil then value = "" end
        assert(type(value) ~= "table" and type(value) ~= "function", "expected a scalar route")
        fields[i] = tostring(value):gsub("\\", "\\\\"):gsub("\t", "\\t"):gsub("\r", "\\r"):gsub("\n", "\\n")
    end
    io.write(table.concat(fields, "\t"), "\n")
end

local rows = world.P.SearchRows()
assert(#rows > 0, "missing Suite search provider")
for _, row in ipairs(rows) do
    Row("search", row.settingKey, row.suiteModuleId, row.suiteRuleKey, row.pageKey,
        row.sectionId, row.controlId, row.prepareKind, row.prepareValue, row.foldKey, row.label)
end

local P = { Suite = { Client = { isForever = flavor == "Forever" } } }
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Chat/ChatHomesData.lua"))("MSUF_Suite_Options", P)
local data = assert(P.ChatHomesData)
for index, home in ipairs(data.homes) do
    Row("chat-home", home.key, home.tab, index, table.concat(home.sections, "|"), table.concat(home.parts, "|"))
end
for part, sections in pairs(data.rules) do
    for section, keys in pairs(sections) do
        local index = 0
        for key in keys:gmatch("%S+") do
            index = index + 1
            Row("chat-setting", key, part, section, index)
        end
    end
end
