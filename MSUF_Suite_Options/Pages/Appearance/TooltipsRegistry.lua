local _, P = ...
-- The Tooltips editor registry (pattern v2): every setting of the Tooltips page in exactly
-- one part and group. TooltipsRegistryData.lua holds the parts in list order (hand-maintained);
-- this file registers them with P.EditorRegistry. Data only: the indexes build on the first
-- lookup, nothing runs per frame.
--
-- Keys (CONSISTENCY section 10): a bare key is a rule of the catalog module tooltipAppearance;
-- "<module>:<rule>" is a rule of another catalog module (tooltipDetails, tooltipVisibility,
-- tooltipIDs, itemCounts, tooltipSpellCopy, tooltipMPlusScore, tooltipClassColors,
-- auctionPriceTooltip, gatheringTooltips); "skin:theme.tooltipLayout.<field>" is a card field
-- (stored in tooltipAppearance.tooltipLayout, written through the skin Kit.Change history);
-- "general.<key>" is an MSUF host setting (HostBridge.UnitFrameTooltipAPI). The page adapter
-- reads and writes each namespace (TooltipsAdapter.lua).
-- Scopes (the top bar's tabs): "all" = All tooltips, always first, with only what every tooltip
-- shares (the module switches, the look, the frame, the default position); then the tooltip
-- kinds with their own settings and the frame (the shared header, title, background and border:
-- a kind's tab finds them too); "creature" is the Enemy unit kind (it shares unitStyle).
-- Families: "skin:theme.tooltipLayout.*Style" (the kind's style: Use preset, Suite style or the
-- Tooltip builder), "tooltipVisibility:show*" (when the kind shows), "tooltipDetails:*ContentOrder"
-- (the kind's line order, kept with the lines list). A gate's "@" is the inspected kind's style
-- token (creature -> unit).
-- Geometry (owner rule, integrator size override): x / y / size / width / height keys are
-- edited in the preview only (drag, grips, the selection bar); number = a number field
-- without a slider (line thickness). editMode: also moved by MSUF Edit Mode.
local ALL = "all"
local KINDS = { ALL, "item", "spell", "unit", "creature", "quest", "loot" }
local KIND_LABELS = { [ALL] = "All tooltips", item = "Items", spell = "Spells", unit = "Units", creature = "Enemies",
    quest = "Quests", loot = "Loot" }
-- Parts that were folded into others (old part keys of links, favourites and saved state).
local RETIRED = { data = "meta", scale = "tooltip", rule = "header", anchor = "position", worldUnit = "position",
    worldObject = "position", unitFrame = "position", uiElement = "position" }
for key in ("titles hideRealm hideFaction unitFaction hideGuild guildRank hidePvP unitIdentityIcons unitCombatStatus " ..
    "itemLevel spec unitLocation unitMount unitMountOwned target unitTargeters unitClassification unitThreatStatus " ..
    "unitThreatPercent mythicForces maxStack iconID ownedMount tooltipIDs itemCounts tooltipMPlusScore " ..
    "auctionPriceTooltip gatheringTooltips"):gmatch("%S+") do
    RETIRED[key] = "lines"
end

local function GroupTitles() return {
    "lines", "Show and order", "options", "Line options",
    "default", "Default position", "worldUnit", "Units in the world", "worldObject", "Objects in the world",
    "unitFrame", "Unit frames", "uiElement", "Buttons and windows",
} end

local LIST_GROUPS = {
    { id = "global" },
    { id = "frame", title = "Frame" },
    { id = "header", title = "Text" },
    { id = "bars", title = "Bars" },
}

-- BEGIN REGISTRY TABLES
-- Old section ids, favourites and links -> "part group" (key-level targets win through PartOf).
local function LegacyTable() return {
    content_order = "lines lines",
    ["opt_misc:misc_tooltips"] = "position unitFrame",
    preview = "title size",
    suite_qualityOfLife_auctionPriceTooltip_auction_price_tooltip = "lines lines",
    suite_qualityOfLife_category_opt_misc = "tooltip shown",
    suite_qualityOfLife_category_tooltips = "tooltip shown",
    suite_qualityOfLife_gatheringTooltips_gathering_tooltips = "lines lines",
    suite_qualityOfLife_itemCounts_item_counts = "lines lines",
    suite_qualityOfLife_tooltipClassColors_class_colors = "lines options",
    suite_qualityOfLife_tooltipDetails_tooltip_details = "position default",
    suite_qualityOfLife_tooltipIDs_tooltip_ids = "lines lines",
    suite_qualityOfLife_tooltipMPlusScore_mplus_score = "lines lines",
    suite_qualityOfLife_tooltipSpellCopy_copy_spell_id = "lines options",
    suite_qualityOfLife_tooltipVisibility_tooltip_visibility = "visibility shown",
    suite_skin_tooltip_builder = "border look",
    suite_skin_tooltip_layout = "header size",
    suite_skin_tooltip_source_positions = "position default",
    suite_skin_tooltips = "tooltip look",
    suite_skin_unit_tooltips = "position unitFrame",
    suite_tooltip_content_order = "lines lines",
    suite_tooltips_preview = "title size",
    suite_tooltips_tooltipAppearance_module = "tooltip look",
    tooltipAppearance_module = "tooltip look",
    tooltip_builder = "border look",
    tooltip_layout = "header size",
    tooltip_source_positions = "position default",
    tooltips = "tooltip look",
    unit_tooltips = "position unitFrame",
} end
-- Dropped settings: { code, user-facing reason, keys... } (MAPPING.md 2.3 has the proof).
local function DroppedTable() return {
    { "D1", "World units have no 'At UI element' position, so this side is never used.",
        "tooltipDetails:worldUnitSide",
    },
    { "D1", "World objects have no 'At UI element' position, so this side is never used.",
        "tooltipDetails:worldObjectSide",
    },
    { "L1", "Retired switch, kept only so imported profiles stay readable. No control.",
        "tooltipVisibility:inCombat tooltipVisibility:inInstances",
    },
} end
-- Conditions a setting works under, and why a mapped setting has no control (hint codes).
local function HintTable() return {
    T1 = { kind = "requires", text = "Works only while the Health bar uses Blizzard's bar." },
    -- Rows of another module's switch: the shared RequiresText reads only this page's catalog.
    T2 = { kind = "requires", text = "Works only while \"Tooltip details and anchor\" is on." },
    T3 = { kind = "requires", text = "Works only while \"Tooltip visibility\" is on." },
    T4 = { kind = "requires", text = "Works only while \"Tooltip details and anchor\" is off." },
    T5 = { kind = "cost", text = "Asks the server for each hovered player's gear, in combat too; nearby only." },
    T6 = { kind = "requires", text = "Works only while a choice above asks for a held key." },
} end
-- END REGISTRY TABLES

-- The Tooltips page owns the old Quality of Life tooltip feature links (QoLOwners routes those
-- features here). A feature of the other client (Mythic+ score on Forever, Auction price and
-- Gathering skill on Retail) has no line on this client: its link lands where the Tooltips
-- category link lands, the whole tooltip's When shown group.
local CLIENT_FEATURES = {
    suite_qualityOfLife_tooltipMPlusScore_mplus_score = "retail",
    suite_qualityOfLife_auctionPriceTooltip_auction_price_tooltip = "forever",
    suite_qualityOfLife_gatheringTooltips_gathering_tooltips = "forever",
}
local FALLBACK = "tooltip shown"
local function ClientLegacy()
    local legacy, client = LegacyTable(), P.Suite.Client.isForever and "forever" or "retail"
    for id, only in pairs(CLIENT_FEATURES) do
        if only ~= client then legacy[id] = FALLBACK end
    end
    return legacy
end

-- EditorShell.Register also makes the editor parts at load (rows, search, the MSUF sidebar
-- feed); TooltipsAdapter.lua then adds the key kinds and the page its preview hooks.
local Registry = P.EditorShell.Register("tooltipAppearance", {
    page = "suite_tooltips", prefix = "suite_tooltips_", global = "tooltip",
    scopes = KINDS, scopeLabels = KIND_LABELS, retired = RETIRED,
    data = P.TooltipsRegistryData, listGroups = LIST_GROUPS,
    groupTitles = GroupTitles, legacy = ClientLegacy, dropped = DroppedTable, hints = HintTable,
    inspectorState = "MSUF_Suite_TooltipsInspector", searchResolver = "MSUF_Suite.TooltipsSearch",
    searchTexts = { otherKinds = "Other tooltip types" },
    homes = function() return P.TooltipsHomesData end,
})
P.TooltipsRegistry = Registry
Registry.KINDS = KINDS
