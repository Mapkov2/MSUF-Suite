local _, P = ...
-- Tooltips editor registry data (pattern v2). First generated from the suite2 tooltips mapping;
-- hand-maintained since the scope tabs (that generator is retired: edit this file). Format:
-- TooltipsRegistry.lua and Menu/EditorRegistry.lua.
-- Data only: each function runs once, on the first registry lookup, and returns rows in list
-- order: a part row, then that part's group rows. Scopes (the top bar's tabs): "all" = All
-- tooltips, always the first tab, holds only what every tooltip shares (SH = B.all); then one tab
-- per tooltip kind (B.item, B.spell, B.unit, B.creature, B.quest, B.loot) with only that kind's
-- own settings. A setting several kinds share (the unit and enemy unit tooltip) lists on each of
-- their tabs; a key is in this data exactly once.
-- Lines (the lines MSUF adds to a tooltip) are one ordered list per kind: every line setting
-- carries editor = "lines" and control = "lines" (TooltipsLines.lua draws them as one row, a
-- checkbox per line, its place from the saved order). `label` is the line's name; on / off the
-- values of a line that shows while its setting is off (the hide rules); needs "key=value" the
-- line another line must allow first.
local Data = {}
P.TooltipsRegistryData = Data
local DETAILS = "suite_qualityOfLife_tooltipDetails_tooltip_details"
local VISIBILITY = "suite_qualityOfLife_tooltipVisibility_tooltip_visibility"
local IDS = "suite_qualityOfLife_tooltipIDs_tooltip_ids"
local MODULE = "suite_tooltips_tooltipAppearance_module"
local LAYOUT, BUILDER, UNITS = "suite_skin_tooltip_layout", "suite_skin_tooltip_builder", "suite_skin_unit_tooltips"
local SOURCES = "suite_skin_tooltip_source_positions"
local CARD = "skin:theme.tooltipLayout."
Data[#Data + 1] = function(B, ALL)
    local SH, I, S, U, C, Q, L = B.all, B.item, B.spell, B.unit, B.creature, B.quest, B.loot
    return {
        { "tooltip", "Whole tooltip", "global", ALL, previewLink = "tooltipVisibility:scale", handles = "scale" },
        { "size",
            { "tooltipVisibility:scale", SH, LAYOUT, geometry = "size" },
        },
        { "look",
            { CARD .. "*Style", { "item", I, "spell", S, "unit", U + C, "quest", Q, "loot", L }, "suite_skin_tooltips", basics = true,
                control = "kindStyle" },
            { CARD .. "lootSurface", L, LAYOUT, basics = true },
            { "itemTooltipStyle", SH, MODULE, basics = true, control = "preset", editor = "layoutPreset" },
            { "uiShape", SH, MODULE },
            { CARD .. "preset", SH, false, noControl = true, control = "preset" },
            { CARD .. "presetBase", SH, false, noControl = true, control = "preset" },
            { CARD .. "palette", SH, BUILDER, basics = true, shared = "title header background" },
            -- Legacy flags share their type's style control and search hit.
            { CARD .. "item", I, false, noControl = true },
            { CARD .. "spell", S, false, noControl = true },
            { "tooltipLayout", SH, false, noControl = true },
            { "configured", SH, false, noControl = true },
        },
        { "shown",
            { "enabled", SH, MODULE, basics = true },
            { "tooltipDetails:enabled", SH, DETAILS, basics = true, shared = "lines position border" },
            { "tooltipIDs:idModifier", SH, MODULE, basics = true, shared = "lines" },
        },
        { "header", "Header", "header", ALL, handles = "header" },
        { "size",
            { CARD .. "height", ALL, LAYOUT, geometry = "height" },
        },
        { "look",
            { CARD .. "headerTexture", ALL, BUILDER, basics = true },
            { CARD .. "cardSurface", ALL, LAYOUT, basics = true },
        },
        { "colors",
            { CARD .. "headerColor", ALL, BUILDER, basics = true },
            { CARD .. "accentColor", ALL, BUILDER, basics = true, requires = CARD .. "palette=true" },
        },
        { "shown",
            { CARD .. "rule", ALL, BUILDER, basics = true },
        },
        { "title", "Title", "header", ALL, locked = true, handles = "title" },
        { "size",
            { CARD .. "x", ALL, "suite_tooltips_preview", geometry = "x" },
            { CARD .. "y", ALL, "suite_tooltips_preview", geometry = "y" },
        },
        { "colors",
            { CARD .. "tint", ALL, BUILDER, basics = true },
            { CARD .. "titleColor", ALL, BUILDER, basics = true, requires = CARD .. "palette=true" },
        },
        { "icon", "Icon", "header", I + S, handles = "icon" },
        { "size",
            { CARD .. "iconSize", I + S, LAYOUT, geometry = "size" },
        },
        { "shown",
            { CARD .. "icon", I + S, BUILDER, basics = true, presence = true, gate = CARD .. "@Style=custom" },
            { "tooltipVisibility:itemHeaderIcon", I, VISIBILITY, basics = true, presence = true, gate = CARD .. "@Style=suite",
                requires = "tooltipVisibility:enabled=true", hint = "T3" },
        },
        { "meta", "Item level and type", "header", I + S + L, handles = "data" },
        { "text",
            { CARD .. "level", I + L, BUILDER, basics = true },
            { CARD .. "kind", I + S + L, BUILDER, basics = true },
        },
    }
end
-- The lines, in the order the preview draws them (a kind's list is this list without the lines
-- it lacks). Then the settings that belong to a line.
Data[#Data + 1] = function(B)
    local I, S, U, C, Q = B.item, B.spell, B.unit, B.creature, B.quest
    local RETAIL = { client = "retail" }
    local function Line(key, bits, label, section, flags)
        local record = { key, bits, section, editor = "lines", control = "lines", label = label }
        for flag, value in pairs(flags or {}) do record[flag] = value end
        return record
    end
    local function Detail(field, bits, label, flags) return Line("tooltipDetails:" .. field, bits, label, DETAILS, flags) end
    local function Hide(field, bits, label) return Detail(field, bits, label, { on = false, off = true }) end
    return {
        { "lines", "Lines", "header", I + S + U + C + Q, handles = "detailRow" },
        { "lines",
            Detail("itemLevel", U, "Item level"),
            Detail("spec", U, "Specialization", { needs = "tooltipDetails:itemLevel=true" }),
            Detail("target", U + C, "Target"),
            Hide("hideGuild", U, "Guild"),
            Detail("guildRank", U, "Guild rank", { needs = "tooltipDetails:hideGuild=false" }),
            Line("tooltipMPlusScore:enabled", U, "Mythic+ score", "suite_qualityOfLife_tooltipMPlusScore_mplus_score", RETAIL),
            Detail("unitMount", U, "Mount"),
            Detail("hideRealm", U, "Realm", { on = false, off = true, client = "retail" }),
            Detail("unitTargeters", U + C, "Who targets it", { off = 1 }),
            Detail("unitLocation", U, "Zone"),
            Detail("unitThreatPercent", C, "Threat"),
            Detail("unitFaction", U, "Faction", { needs = "tooltipDetails:hideFaction=false" }),
            Detail("titles", U, "Unit titles"),
            Hide("hideFaction", U, "Faction line"),
            Hide("hidePvP", U, "PvP"),
            Detail("unitIdentityIcons", U, "Class/PvP icons"),
            Detail("unitCombatStatus", U + C, "Combat icon"),
            Detail("unitMountOwned", U, "Mount collection"),
            Detail("unitClassification", C, "Classification"),
            Detail("unitThreatStatus", C, "Threat status"),
            Detail("mythicForces", C, "Forces", RETAIL),
            Detail("maxStack", I, "Maximum stack"),
            Detail("ownedMount", S, "Mount collection"),
            Detail("iconID", I + S, "Icon ID"),
            Line("tooltipIDs:enabled", I + S + C + Q, "Tooltip IDs", IDS),
            Line("itemCounts:enabled", I, "Item counts", "suite_qualityOfLife_itemCounts_item_counts"),
            Line("auctionPriceTooltip:enabled", I, "Auction price", "suite_qualityOfLife_auctionPriceTooltip_auction_price_tooltip",
                { client = "forever" }),
            Line("gatheringTooltips:enabled", Q, "Gathering skill", "suite_qualityOfLife_gatheringTooltips_gathering_tooltips",
                { client = "forever" }),
            -- The saved order of the reorderable lines: the buttons beside those lines write it.
            { "tooltipDetails:*ContentOrder", { "unit", U, "creature", C, "item", I }, "suite_tooltip_content_order",
                editor = "lines", control = "lines" },
        },
        { "options",
            { "tooltipDetails:inspectHovered", U, DETAILS, requires = "tooltipDetails:itemLevel=true", hint = "T5" },
            { "tooltipDetails:selfTarget", U + C, DETAILS, basics = true, requires = "tooltipDetails:target=true" },
            { "tooltipClassColors:enabled", U, "suite_qualityOfLife_tooltipClassColors_class_colors", basics = true },
            { "tooltipIDs:showQuestCurrency", Q, IDS, basics = true },
            { "tooltipIDs:showAccountCurrency", Q, IDS },
            { "tooltipIDs:showSpellIcon", S, IDS, basics = true },
            { "tooltipIDs:showTempEnchant", I, IDS, basics = true },
            { "tooltipSpellCopy:enabled", S, "suite_qualityOfLife_tooltipSpellCopy_copy_spell_id" },
            { "tooltipSpellCopy:copyKey", S, "suite_qualityOfLife_tooltipSpellCopy_copy_spell_id", client = "retail" },
            { "itemCounts:byLocation", I, "suite_qualityOfLife_itemCounts_item_counts", basics = true },
            { "gatheringTooltips:lockboxSkill", Q, "suite_qualityOfLife_gatheringTooltips_gathering_tooltips", basics = true,
                client = "forever" },
            { "gatheringTooltips:skillColors", Q, "suite_qualityOfLife_gatheringTooltips_gathering_tooltips", basics = true,
                client = "forever" },
            { "gatheringTooltips:worldTooltips", Q, "suite_qualityOfLife_gatheringTooltips_gathering_tooltips", basics = true,
                client = "forever" },
            { "gatheringTooltips:minimapTooltips", Q, "suite_qualityOfLife_gatheringTooltips_gathering_tooltips", basics = true,
                client = "forever" },
        },
    }
end
local function TextGroup(prefix, bits, format)
    local key = CARD .. prefix
    local shadow = key .. "Rendering=1|2;" .. key .. "Shadow=2"
    local group = { "text",
        { key .. "Font", bits, UNITS, basics = true },
        { key .. "Outline", bits, UNITS },
        { key .. "Rendering", bits, UNITS },
        { key .. "Shadow", bits, UNITS },
        { key .. "ShadowOpacity", bits, UNITS, requires = shadow },
        { key .. "ShadowDistance", bits, UNITS, requires = shadow },
    }
    if format then table.insert(group, 2, format) end
    return group
end
-- The unit tooltip's bars (one card setting set shared by the unit and the enemy unit tooltip).
Data[#Data + 1] = function(B)
    local UB = B.unit + B.creature
    return {
        { "health", "Health bar", "bars", UB, presence = CARD .. "unitHealth", handles = "health" },
        { "size",
            { CARD .. "unitHealthX", UB, false, geometry = "x" },
            { CARD .. "unitHealthY", UB, false, geometry = "y" },
            { CARD .. "unitHealthWidth", UB, UNITS, geometry = "width" },
            { CARD .. "unitHealthHeight", UB, UNITS, geometry = "height" },
            { CARD .. "unitBarsFit", UB, UNITS, basics = true, shared = "power" },
        },
        { "look",
            { CARD .. "unitHealth", UB, UNITS, basics = true, presence = true, on = "show", off = "hide", control = "healthMode" },
            { CARD .. "unitHealthTexture", UB, UNITS, basics = true },
            { CARD .. "unitHealthBackground", UB, UNITS },
        },
        { "colors",
            { CARD .. "unitHealthColor", UB, UNITS, basics = true },
            { CARD .. "unitHealthBackgroundColor", UB, UNITS },
        },
        { "shown",
            { "tooltipDetails:hideHealth", UB, DETAILS, requires = CARD .. "unitHealth=native", hint = "T1" },
        },
        { "healthText", "Health text", "bars", UB, parent = "health", presence = CARD .. "unitHealthTextFormat", handles = "healthText" },
        { "size",
            { CARD .. "unitHealthTextX", UB, false, geometry = "x" },
            { CARD .. "unitHealthTextY", UB, false, geometry = "y" },
            { CARD .. "unitHealthTextSize", UB, UNITS, geometry = "size" },
        },
        { "colors",
            { CARD .. "unitHealthTextColor", UB, UNITS, basics = true },
        },
        TextGroup("unitHealthText", UB,
            { CARD .. "unitHealthTextFormat", UB, UNITS, basics = true, presence = true, on = "value", off = "off", control = "healthTextFormat" }),
        { "power", "Resource bar", "bars", UB, presence = CARD .. "unitPower", handles = "power" },
        { "size",
            { CARD .. "unitPowerX", UB, false, geometry = "x" },
            { CARD .. "unitPowerY", UB, false, geometry = "y" },
            { CARD .. "unitPowerWidth", UB, UNITS, geometry = "width" },
            { CARD .. "unitPowerHeight", UB, UNITS, geometry = "height" },
        },
        { "look",
            { CARD .. "unitPowerTexture", UB, UNITS, basics = true },
            { CARD .. "unitPowerBackground", UB, UNITS },
        },
        { "colors",
            { CARD .. "unitPowerColor", UB, UNITS, basics = true },
            { CARD .. "unitPowerBackgroundColor", UB, UNITS },
        },
        { "text",
            { CARD .. "unitValueText", UB, UNITS, basics = true, shared = "healthText powerText" },
        },
        -- The part's switch is its only control (no second "Resource bar" row with the same key).
        { "shown",
            { CARD .. "unitPower", UB, UNITS, presence = true, noControl = true },
        },
        { "powerText", "Power text", "bars", UB, parent = "power", handles = "powerText" },
        { "size",
            { CARD .. "unitPowerTextX", UB, false, geometry = "x" },
            { CARD .. "unitPowerTextY", UB, false, geometry = "y" },
            { CARD .. "unitPowerTextSize", UB, UNITS, geometry = "size" },
        },
        { "colors", { CARD .. "unitPowerTextColor", UB, UNITS, basics = true } },
        TextGroup("unitPowerText", UB),
    }
end
-- The frame (what every tooltip shares), its Anchor (the default position on All tooltips, one group per
-- source on the tabs whose tooltips that source places) and its Visibility (when tooltips show).
Data[#Data + 1] = function(B, ALL)
    local SH, I, S, U, C, Q, L = B.all, B.item, B.spell, B.unit, B.creature, B.quest, B.loot
    local PREVIEW = "suite_tooltips_preview"
    -- A source's group: its position choice, its offsets (the preview edits them), its corner and its extra settings.
    local function Source(id, bits, ...)
        local prefix = "tooltipDetails:" .. id
        local group = { id,
            { prefix .. "Anchor", bits, SOURCES, basics = true, requires = "tooltipDetails:enabled=true", hint = "T2" },
            { prefix .. "X", bits, PREVIEW, geometry = "x", searchGroup = true },
            { prefix .. "Y", bits, PREVIEW, geometry = "y", searchGroup = true },
            { prefix .. "Direction", bits, PREVIEW, basics = true, anchor = "corner", control = id .. "Point",
                requires = prefix .. "Anchor=3|4" },
            { prefix .. "CursorPoint", bits, PREVIEW, control = id .. "Point" } }
        for index = 1, select("#", ...) do group[#group + 1] = (select(index, ...)) end
        return group
    end
    local BOTH = U + C
    return {
        { "border", "Border", "frame", ALL, handles = "border" },
        { "look",
            { CARD .. "borderMode", ALL, BUILDER, basics = true },
            { CARD .. "borderWidth", ALL, BUILDER, basics = true, number = true },
        },
        { "colors",
            { CARD .. "borderColor", ALL, BUILDER, basics = true },
            { "tooltipDetails:borderColor", ALL, DETAILS, basics = true, requires = "tooltipDetails:enabled=true", hint = "T2" },
        },
        { "background", "Background", "frame", ALL, locked = true, handles = "background" },
        { "look",
            { CARD .. "backgroundTexture", ALL, BUILDER, basics = true },
        },
        { "colors",
            { CARD .. "fillColor", ALL, BUILDER, basics = true, requires = CARD .. "palette=true" },
            { CARD .. "paletteGradient", ALL, BUILDER, basics = true, requires = CARD .. "palette=true" },
            { CARD .. "endColor", ALL, BUILDER, requires = CARD .. "paletteGradient=true" },
            { CARD .. "paletteDirection", ALL, BUILDER, requires = CARD .. "paletteGradient=true" },
        },
        { "position", "Anchor", "frame", ALL, handles = "anchorSurface" },
        { "default",
            { "tooltipDetails:anchor", SH, LAYOUT, basics = true, requires = "tooltipDetails:enabled=true", hint = "T2" },
            { "tooltipDetails:cursorX", SH, PREVIEW, geometry = "x" },
            { "tooltipDetails:cursorY", SH, PREVIEW, geometry = "y" },
            { "tooltipDetails:growth", SH, LAYOUT, basics = true, anchor = "corner", label = "Anchor point", control = "defaultPoint",
                searchWords = "Fixed corner / growth direction", requires = "tooltipDetails:anchor=2|3" },
            { "tooltipDetails:cursorPoint", SH, LAYOUT, control = "defaultPoint" },
            { "tooltipDetails:plainAnchor", SH, DETAILS, basics = true, requires = "tooltipDetails:anchor=2|3" },
            { "tooltipDetails:fixedX", SH, PREVIEW, geometry = "x", editMode = true },
            { "tooltipDetails:fixedY", SH, PREVIEW, geometry = "y", editMode = true },
        },
        Source("worldUnit", BOTH),
        Source("worldObject", Q),
        Source("unitFrame", BOTH,
            { "tooltipDetails:unitFrameSide", BOTH, PREVIEW, basics = true, requires = "tooltipDetails:unitFrameAnchor=5" },
            { "general.unitTooltipAnchor", BOTH, UNITS, requires = "tooltipDetails:enabled=false", hint = "T4" },
            { "general.unitTooltipProvider", BOTH, UNITS, basics = true },
            { "general.unitTooltipMode", BOTH, UNITS, basics = true },
            { "general.unitTooltipModifier", BOTH, UNITS, requires = "general.unitTooltipMode=COMBAT_MODIFIER|MODIFIER", hint = "T6" }),
        Source("uiElement", I + S + Q + L,
            { "tooltipDetails:uiElementSide", I + S + Q + L, PREVIEW, basics = true, requires = "tooltipDetails:uiElementAnchor=5" }),
        { "visibility", "Visibility", "frame", SH + I + S + U + C },
        { "shown",
            { "tooltipVisibility:enabled", SH, VISIBILITY, basics = true, shared = "icon" },
            { "tooltipVisibility:show*", { "Items", I, "Spells", S, "Units", U + C }, VISIBILITY, basics = true,
                control = "showKind", requires = "tooltipVisibility:enabled=true", hint = "T3" },
            { "tooltipVisibility:revealModifier", SH + I + S + U + C, VISIBILITY, hint = "T6" },
        },
    }
end
