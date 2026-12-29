local root = assert(arg[1], "repository root required")
-- MSUF's menu search finds the cooldown manager's new per-spell rules
-- (package cdm11-C): they lead to the spell list, where a spell's own
-- options open. Runs the client of suite_search_findability_contract.lua up
-- to its own checks. Verify English search terms against localized rows.
--   lua suite_cdm_perspell_search_contract.lua <suiteRoot> [Mainline|Forever] [locale]
arg[2], arg[3] = arg[2] or "Mainline", arg[3] or "enUS"
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_search_findability_contract.lua", [=[
local wanted = { "Show only when usable", "Show only during a spell alert", "Glow while missing", "Border color while active",
    "Bar name (Enter)", "Sound when used", "Sound when a charge returns",
    "Sound on proc", "Sound on spell replacement", "Only for this replacement",
    "Required talent or spell", "Excluded talent or spell" }
local rows = {}
for _, row in ipairs(P.SearchRows()) do
    if row.pageKey == "suite_cooldownManager" and row.label then rows[row.label] = row end
end
for _, english in ipairs(wanted) do
    local row = rows[P.Tr(english)]
    Check(row ~= nil, flavor .. ": no search row for " .. english)
    Check(row == nil or row.prepareKind == "suiteCDMSpell", flavor .. ": " .. english .. " leads to the spell list")
end
for label, key in pairs({ ["Share this place"] = "share", ["Master buff"] = "shareMaster", ["Use style from"] = "shareStyle" }) do
    local row = rows[P.Tr(label)]
    Check(row and row.prepareKind == "suiteCDMSpell" and row.prepareValue == key, flavor .. ": wrong spell target for " .. label)
    local rank = Rank(P.Tr(label), function(rec) return rec.key == "suite_cooldownManager" and rec.label == P.Tr(label) end)
    Check(rank ~= nil, flavor .. ": missing shared place search result for " .. label)
end
for query, english in pairs({ ["only when usable"] = "Show only when usable", ["spell alert"] = "Show only during a spell alert",
    ["glow while missing"] = "Glow while missing", ["charge returns"] = "Sound when a charge returns",
    ["sound on proc"] = "Sound on proc", ["spell replacement"] = "Sound on spell replacement",
    ["bar name"] = "Bar name (Enter)", ["excluded talent"] = "Excluded talent or spell",
    ["required talent"] = "Required talent or spell" }) do
    local label = P.Tr(english)
    local rank, results = Rank(query, function(rec) return rec.key == "suite_cooldownManager" and rec.label == label end)
    Check(rank ~= nil, string.format("%s: \"%s\" does not find %s (got %s)", flavor, query, english, Got(results)))
end
-- Legacy hosts rank only names. The newer search also reads the phrase
-- index, where a single group must still carry all three slots' aliases.
local replacements = P.SearchWordsFor(rows[P.Tr("Sound on spell replacement")])
for _, query in ipairs({ "spell override", "heroic strike" }) do
    Check(replacements and replacements:find(query, 1, true), "missing replacement alias: " .. query)
    if M.Search.Rank then
        local rank = Rank(query, function(rec)
            return rec.key == "suite_cooldownManager" and rec.label == P.Tr("Sound on spell replacement")
        end)
        Check(rank ~= nil, "missing replacement sound result: " .. query)
    end
end
local extra = P.SearchWordsFor(rows[P.Tr("Required talent or spell")])
local exclusion = P.SearchWordsFor(rows[P.Tr("Excluded talent or spell")])
Check(extra and extra:find("extra requirement", 1, true) and extra:find("prerequisite two", 1, true), "lost requirement aliases")
Check(exclusion and exclusion:find("third exclusion", 1, true) and exclusion:find("hide if talent", 1, true), "lost exclusion aliases")
if #failures > 0 then error("suite_cdm_perspell_search_contract failed:\n  " .. table.concat(failures, "\n  ")) end
print("suite_cdm_perspell_search_contract: ok (" .. flavor .. ")")
]=], "------------------------------------------------------------------ every uniquely named Suite row")
