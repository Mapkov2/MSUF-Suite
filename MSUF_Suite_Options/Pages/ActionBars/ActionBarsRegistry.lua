local _, P = ...
-- The Action bars registry (Suite editor pattern v2): every action bar setting
-- in exactly one part and group, for the shared editor shell
-- (P.EditorRegistry, Menu/EditorRegistry.lua). ActionBarsRegistryData.lua holds
-- the parts in list order; this file holds the spec and the tables. Data only:
-- nothing here runs per frame. Hand-maintained (the first generator is retired).
--
-- Scopes (the top bar's tabs, owner design 2026-12-01): "all" = All bars, always
-- the first tab, with only the shared settings; then "bar1".."bar12" (Bar 1 ..
-- Bar 10, Stance, Pet), each with only that bar's own settings. A shared key
-- never lists on a bar tab; a bar's override of a shared value is its own
-- setting (the bar's "Show this bar" row has "Same as All bars" as its first choice). Rows as Nameplates:
-- Part row:  { key, label, listGroup, applies, parent =, locked =, client =, presence =, handles = }
--            applies: scope bits. handles: preview handle ids (ActionBarsPreviewMeta.lua).
-- Group row: { id, setting, ... } in the order size, look, colors, text, shown, then the part's own ids.
-- Setting:   { key, scope, section, flags }
--            key: a catalog rule of "actionbars"; "<module>:<rule>" for a hosted module
--            (keyAudit, autoUprank); a per-bar family "*Suffix" with scope { "bar1", bits, ... }
--            (the token replaces "*": "*Point" -> "bar3Point"; keyFor does the same).
--            scope: the tabs that list it: BITS.all for a shared key ("Applies to: All bars"),
--            bar bits for a bar's own key ("Applies to: Bar 3"; BITS.bar1 for bar 1's own keys).
--            section: the old page section (suite_actionbars_<section>), false = none.
--            flags: basics; presence (+ off/on values); geometry = x|y|width|height|size|layer
--            (preview only, never a slider); editMode (screen position: exact X/Y in the selection
--            bar, on screen MSUF Edit Mode); anchor = grid|grid+default|corner; noControl (+ keep:
--            survives a reset); editor ("overlay:<id>" opens a wide overlay); control (one row for
--            several keys; with editor "choice", "numberOff", "pickOrOff", "mirror" or "aggregate" one merged control,
--            Pages/MergedRows.lua); showWhen (the row shows only while the condition holds, MergedRows.lua);
--            a host id with a dot ("allBars.keybind") is a row the page builds itself (editor allBarsSwitch);
--            hidden; client = retail|forever; hint (code in hints).
--            Requirements (requiresChoice, enableKey, disabledBy) stay on the catalog rule, and
--            P.Gates.actionbars still disables rules of bars this client lacks.
local Tr = P.Tr
local SCOPES = { "all", "bar1", "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8", "bar9", "bar10", "bar11", "bar12" }

-- Old section ids (suite_actionbars_<id>, favourites, links, tab ids) -> "part group".
local function LegacyTable() return {
    actionbars_module = "actionBar shown",
    look = "actionBar look",
    appearance = "buttons look",
    cooldowns = "cooldowns look",
    text = "actionBar text",
    behavior = "paging bar1",
    global_visibility = "visibility shown",
    bar_visibility = "visibility shown",
    bar_paging = "paging rules",
    bar_paging_guided = "paging rules",
    bar_layout = "actionBar size",
    bar_text = "keybind text",
    bar_ornaments = "leftEndcap look",
    bar_background = "background shown",
    editor = "actionBar size",
    flyouts = "flyouts look",
    keyAudit_module = "keyAudit shown",
    key_review = "keyAudit shown",
    keyAudit_key_review = "keyAudit shown",
    shared = "visibility shown",
    layout = "actionBar size",
    visibility = "visibility shown",
    paging = "paging rules",
    suite_qualityOfLife_autoUprank_auto_uprank = "autoUprank shown",
    bar1 = "actionBar size",
    bar2 = "actionBar size",
    bar3 = "actionBar size",
    bar4 = "actionBar size",
    bar5 = "actionBar size",
    bar6 = "actionBar size",
    bar7 = "actionBar size",
    bar8 = "actionBar size",
    bar9 = "actionBar size",
    bar10 = "actionBar size",
    bar11 = "actionBar size",
    bar12 = "actionBar size",
} end
-- Settings left out, with the user-facing reason (codes and proofs: mapping.json "dropped").
local function DroppedTable()
    local D1 = "Bar 10 keeps its own independent actions and the stance and pet bars have no pages, so custom paging cannot apply to them."
    local D2 = "Blizzard's stance and pet buttons have no macro names."
    local D3 = "The stance and pet bars keep Blizzard's own buttons, whose height cannot change."
    local D4 = "Blizzard's stance and pet buttons open no spell flyouts."
    local L1 = "Retired option: profile strings always carry the action bars and an import asks before applying them; the value stays "
        .. "only for older builds."
    return {
        bar10Paging = D1, bar11Paging = D1, bar12Paging = D1,
        bar11Macro = D2, bar12Macro = D2, bar11MacroSize = D2, bar12MacroSize = D2, bar11MacroPoint = D2, bar12MacroPoint = D2, bar11MacroX = D2,
        bar12MacroX = D2, bar11MacroY = D2, bar12MacroY = D2,
        bar11HeightPercent = D3, bar12HeightPercent = D3,
        bar11FlyoutDirection = D4, bar12FlyoutDirection = D4,
        profileKeybinds = L1,
    }
end
-- Conditions a setting works under (its hint flag holds the code).
local function HintTable() return {
    AB2 = { kind = "requires", text = "Shows while Blizzard's Assisted Highlight option is on." },
    AB4 = { kind = "override", text = "Set on MSUF's Icon Skins page." },
} end

-- Short tab titles (owner): All bars, Bar 1 .. Bar 10, Stance, Pet.
local SHORT = { [11] = "Stance", [12] = "Pet" }
local function ScopeLabel(scope)
    if scope == "all" then return Tr("All bars") end
    local index = tonumber(scope:match("^bar(%d+)$"))
    if not index then return scope end
    return SHORT[index] and Tr(SHORT[index]) or Tr("Bar %d"):format(index)
end
P.ActionBarsScopeLabel = ScopeLabel

P.EditorRegistry.Register("actionbars", {
    page = "suite_actionbars",
    prefix = "suite_actionbars_",
    global = "actionBar",
    scopes = SCOPES,
    scopeLabels = ScopeLabel,
    keyFor = function(key, scope) return (key:gsub("%*", scope, 1)) end,
    listGroups = {
        { id = "global" },
        { id = "frame", title = "Frame" },
        { id = "buttons", title = "Buttons" },
        { id = "texts", title = "Text" },
        { id = "decor", title = "Background and endcaps" },
        { id = "more", title = "Other settings" },
    },
    groupTitles = { "actions", "Actions and clicks", "rules", "Page switching rules", "bar1", "Bar 1 paging", "ranks", "New spell ranks" },
    data = P.ActionBarsRegistryData,
    homes = function() return P.ActionBarsHomesData end,
    legacy = LegacyTable,
    dropped = DroppedTable,
    hints = HintTable,
    retired = { bar = "actionBar" },
    -- An old section id opens the tab that holds its group (All bars or a bar).
    sectionScope = function(sectionId) return P.ActionBarsAdapter.SectionScope(sectionId) end,
    searchTexts = { otherKinds = "Other tabs" },
})
