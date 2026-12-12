local root = assert(arg[1], "repository root required")
-- MSUF's menu search finds the cooldown manager's new looks (package
-- cdm11-B): Pixel and Autocast's lines, the swipe colors, the countdown's
-- tenths and urgent stage, and the timer bar spark. Runs the client of
-- suite_search_findability_contract.lua up to its own checks, in English
-- (the new strings are translated after the merge).
--   lua suite_cdm_look_search_contract.lua <suiteRoot> [Mainline|Forever] [locale]
arg[2], arg[3] = arg[2] or "Mainline", arg[3] or "enUS"
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_search_findability_contract.lua", [=[
local wanted = { "Glow lines", "Glow thickness", "Glow speed (%)", "Class-colored swipe", "Show a spark",
    "Show tenths below (seconds)", "Urgent warning below (seconds)" }
local rows = {}
for _, row in ipairs(P.SearchRows()) do
    if row.pageKey == "suite_cooldownManager" and row.label then rows[row.label] = row end
end
for _, english in ipairs(wanted) do
    Check(rows[P.Tr(english)], flavor .. ": no search row for " .. english)
end
-- A bar's X and Y have no row on the page (UX12 SO-31): their search hit says where they are set.
-- The assisted icon's X and Y likewise (R2-1).
for english, help in pairs({ ["Horizontal position"] = "Set in Edit Mode: drag the bar or type X and Y in its popup.",
    ["Vertical position"] = "Set in Edit Mode: drag the bar or type X and Y in its popup.",
    ["Assisted icon X"] = "Set in Edit Mode: drag the icon or type X and Y in its popup.",
    ["Assisted icon Y"] = "Set in Edit Mode: drag the icon or type X and Y in its popup." }) do
    local row = rows[P.Tr(english)]
    Check(row and row.help == P.Tr(help), flavor .. ": the " .. english .. " search hit does not say where it is set")
end
for query, english in pairs({ ["glow lines"] = "Glow lines", ["spark"] = "Show a spark", ["tenths"] = "Show tenths below (seconds)",
    ["urgent warning"] = "Urgent warning below (seconds)", ["colored swipe"] = "Class-colored swipe" }) do
    local label = P.Tr(english)
    local rank, results = Rank(query, function(rec) return rec.key == "suite_cooldownManager" and rec.label == label end)
    Check(rank ~= nil, string.format("%s: \"%s\" does not find %s (got %s)", flavor, query, english, Got(results)))
end
if #failures > 0 then error("suite_cdm_look_search_contract failed:\n  " .. table.concat(failures, "\n  ")) end
print("suite_cdm_look_search_contract: ok (" .. flavor .. ")")
]=], "------------------------------------------------------------------ every uniquely named Suite row")
