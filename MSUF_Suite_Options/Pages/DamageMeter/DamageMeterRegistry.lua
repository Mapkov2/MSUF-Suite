local _, P = ...
-- The damage meter's editor registry (pattern v2): every damageMeter setting in exactly
-- one part and group, on the shared registry (Menu/EditorRegistry.lua: row format, flags,
-- lookups). The rows are in DamageMeterRegistryData.lua; this file registers them with the
-- group titles, old section ids, Forever drops and hint texts.
-- Scopes (the top bar's tabs): "all" = All windows, always the first tab (its look page, and behind
-- "For all windows" the settings every window shares); then w1..w5 (Window 1 .. Window 5, each with
-- that window's own settings and the shared styling; P.Gates keeps the windows above windowCount off;
-- owner approval of the rebuild pictures 2026-12-16). Geometry keys (x, y, width, height, size, layer) are
-- edited in the preview only (DamageMeterPreviewMeta.lua names the handle of each); `number`
-- rows are number fields without a slider (line thickness, whole-object scale, sizes with no
-- frame, the update interval).
-- P.EditorShell.Register creates the editor parts at load with the adapter
-- (DamageMeterAdapter.lua, DamageMeterEditors.lua), so the menu search finds every setting
-- before the page opens.
local Tr = P.Tr
local ALL = P.DamageMeterWindow.ALL
local SCOPES = { ALL, "w1", "w2", "w3", "w4", "w5" }

-- The parts list's groups in order; the pinned global row has no title.
local LIST_GROUPS = {
    { id = "global" },
    { id = "window", title = "Frame" },
    { id = "titleBar", title = "Title bar" },
    { id = "bars", title = "Bars" },
    { id = "barTexts", title = "Text" },
    { id = "extras", title = "Other settings" },
}

local function GroupTitles() return {
    "data", "Windows and data",
    "meter", "Meter and fight",
    "mouse", "Mouse",
    "gradient", "Gradient and gloss",
    "format", "Value format",
} end

-- BEGIN REGISTRY TABLES
-- Old section ids (suite_damageMeter_<id>) -> "part group". preview_offset_<key> ids land on the key's part (PartOf).
local function LegacyTable() return {
    bars = "bars look",
    borders = "windowBorder look",
    button_reset = "buttons size",
    button_session = "buttons size",
    button_settings = "buttons size",
    button_target = "buttons shown",
    button_type = "buttons size",
    colors_suite_damageMeter = "bars colors",
    damageMeter_module = "meter shown",
    details = "details shown",
    detailsFont = "details text",
    general = "meter data",
    globalVisibility = "windowShown shown",
    headerFont = "header text",
    iconBorder = "iconBorder look",
    loadConditions = "windowShown shown",
    look = "meter look",
    namesFont = "name text",
    preview = "meter look",
    preview_current = "meter look",
    preview_offset_barsOffsetX = "bars size",
    preview_offset_barsOffsetY = "bars size",
    preview_offset_buttonsOffsetX = "buttons size",
    preview_offset_buttonsOffsetY = "buttons size",
    preview_offset_headerTimerOffsetX = "headerTimer size",
    preview_offset_headerTimerOffsetY = "headerTimer size",
    preview_offset_iconOffsetX = "icon size",
    preview_offset_iconOffsetY = "icon size",
    preview_offset_nameOffsetX = "name size",
    preview_offset_nameOffsetY = "name size",
    preview_offset_resetOffsetX = "buttons size",
    preview_offset_resetOffsetY = "buttons size",
    preview_offset_sessionOffsetX = "buttons size",
    preview_offset_sessionOffsetY = "buttons size",
    preview_offset_settingsOffsetX = "buttons size",
    preview_offset_settingsOffsetY = "buttons size",
    preview_offset_targetOffsetX = "buttons size",
    preview_offset_targetOffsetY = "buttons size",
    preview_offset_timerDockX = "floatingTimer size",
    preview_offset_timerDockY = "floatingTimer size",
    preview_offset_timerX = "floatingTimer size",
    preview_offset_timerY = "floatingTimer size",
    preview_offset_titleOffsetX = "title size",
    preview_offset_titleOffsetY = "title size",
    preview_offset_typeOffsetX = "buttons size",
    preview_offset_typeOffsetY = "buttons size",
    preview_offset_valueOffsetX = "value size",
    preview_offset_valueOffsetY = "value size",
    preview_offset_w1X = "window size",
    preview_offset_w1Y = "window size",
    preview_offset_w2X = "window size",
    preview_offset_w2Y = "window size",
    preview_offset_w3X = "window size",
    preview_offset_w3Y = "window size",
    preview_offset_w4X = "window size",
    preview_offset_w4Y = "window size",
    preview_offset_w5X = "window size",
    preview_offset_w5Y = "window size",
    separators = "separators shown",
    surfaces = "windowBg look",
    text = "meter text",
    timer = "headerTimer text",
    timerDock = "floatingTimer size",
    timerFont = "floatingTimer text",
    valuesFont = "value format",
    window = "header size",
    windows = "window size",
} end
-- Dropped settings: { code, user-facing reason, keys..., client = }.
local function DroppedTable() return {
    { "D1", "WoW Forever has no Mythic+ keystones, so this setting has nothing to act on there.", client = "forever",
        "mythicReset w1MythicSwap w2MythicSwap w3MythicSwap w4MythicSwap w5MythicSwap w1MythicType",
        "w2MythicType w3MythicType w4MythicType w5MythicType",
    },
    { "D2", "Only WoW Forever has a threat meter, so this setting has nothing to act on here.", client = "retail",
        "threatWarning threatWarningAt",
    },
} end
-- Conditions and notes a setting row shows (its hint field holds the code).
local function HintTable() return {
    H1 = { kind = "override", text = "While off, the icon border uses the row border's thickness and color." },
    H2 = { kind = "requires", text = "Works for damage meters in 5-player dungeons only." },
    H3 = { kind = "override", text = "Hidden windows keep their settings." },
    H4 = { kind = "override", text = "Moves and sizes with the names." },
    H5 = { kind = "requires", text = "Plays while a threat window is visible." },
} end
-- END REGISTRY TABLES

local function ScopeLabel(scope)
    if scope == ALL then return Tr("All windows") end
    return Tr("Window %d"):format(tonumber(scope:match("%d+")) or 1)
end

local Registry = P.EditorShell.Register("damageMeter", {
    page = "suite_damageMeter", prefix = "suite_damageMeter_", global = "meter",
    scopes = SCOPES, scopeLabels = ScopeLabel,
    -- Parts that became rows of another: the old part keys of links and favorites open the new one.
    retired = { timer = "headerTimer", selectors = "buttons", targetButton = "buttons", sessionToggle = "buttons", rank = "bars" },
    data = P.DamageMeterRegistryData,
    -- The data functions take the window bits, the shared bits, every bit and the All windows bit. A shared setting
    -- lists on every tab (a window tab shows the whole window, its styling applies to all windows); the meter-wide ones
    -- (look, data, when to show) only on All windows ("For all windows").
    unpack = function(bits, all) return bits.w1, bits.w2, bits.w3, bits.w4, bits.w5, all, all, bits[ALL] end,
    homes = function() return P.DamageMeterHomesData end,
    listGroups = LIST_GROUPS,
    groupTitles = GroupTitles, legacy = LegacyTable, dropped = DroppedTable, hints = HintTable,
    differText = "Windows differ", inspectorState = "MSUF_Suite_DamageMeterInspector",
    searchResolver = "MSUF_Suite.DamageMeterSearch",
    searchTexts = { otherKinds = "Other tabs" },
}, P.DamageMeterAdapter)
P.DamageMeterRegistry = Registry
Registry.KINDS = SCOPES

-- An exact hit on a conditional setting locates the selector that makes it available.
local nav = P.EditorRegistry.Module("damageMeter").nav
local reveal = nav.Reveal
nav.Reveal = function(key, options)
    local prefix = type(key) == "string" and key:match("^(w%d+)AnchorGap$")
    if key == "englishKDecimals" and not P.Get("damageMeter", "englishNumbers") then key = "englishNumbers"
    elseif prefix and P.Get("damageMeter", prefix .. "AnchorWindow") == 1 then key = prefix .. "AnchorWindow" end
    return reveal(key, options)
end
