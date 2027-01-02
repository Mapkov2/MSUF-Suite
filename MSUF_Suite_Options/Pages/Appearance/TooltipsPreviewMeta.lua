local _, P = ...
-- What the Tooltips preview's handles edit, for the shared preview tools (pattern v2, phase 2):
-- Menu/PreviewResize.lua (grips), Menu/PreviewLayerMenu.lua (z-order) and Menu/PreviewMotion.lua
-- (live samples). Data only, built on the first ask; nothing here runs per frame.
--
-- handles[<preview handle id>] (ids as AppearanceTooltipPreview.lua builds them: preview.handles[id],
-- the kit keys anchorSurface / scale, the detail rows of AppearanceTooltipPositions.lua):
--   part      the registry part (TooltipsRegistryData.lua)
--   move      { x = key, y = key } the drag writes (registry key format), or keys = "<resolver>"
--   resize    { [axis] = key, ... } (axis size | width | height; size = font size or icon size too)
--   grow      the point that stays put while the grip resizes (the element's own anchor)
--   range     where min/max come from: "card" = ItemTooltipCard.Range(field)
--             (MSUF_Suite_Tooltips/TooltipCardSettings.lua:7-17,282), "rule" = the catalog rule's min/max
--   order     line order: Move earlier / later in the selection bar (no z-order on tooltips)
--   movable   when the handle may move or resize (today's Movable, AppearanceTooltipPreview.lua:217-226)
--   writer    today's write path (one undo step each)
-- No tooltip setting is a z-order layer: layer = nil everywhere (PreviewLayerMenu has nothing to list).
local Meta = {}
P.TooltipsPreviewMeta = Meta
local CARD = "skin:theme.tooltipLayout."

local function CardHandles() return {
    title = { part = "title", move = { x = CARD .. "x", y = CARD .. "y" }, range = "card",
        movable = "custom card shown (the kind's style is custom; not on Loot)",
        writer = "card.SetOffsets via Kit.Change 'theme.tooltipLayout.position' (AppearanceTooltipPreview.lua:298-300)" },
    header = { part = "header", resize = { height = CARD .. "height" }, grow = "TOP", range = "card",
        movable = "custom card shown", writer = "card.Set('height') via Kit.Change (AppearanceTooltipPreview.lua:291-297)" },
    icon = { part = "icon", resize = { size = CARD .. "iconSize" }, grow = "LEFT", range = "card",
        movable = "custom card shown and the icon on (Items, Spells)",
        writer = "card.Set('iconSize') via Kit.Change (AppearanceTooltipPreview.lua:291-297)" },
    data = { part = "meta" }, rule = { part = "header" }, border = { part = "border" }, background = { part = "background" },
    -- The bars: drag moves them, the shared resize grips size them (width in percent of the frame,
    -- grows on both sides; height grows down; no width grip while unitBarsFit).
    health = { part = "health", move = { x = CARD .. "unitHealthX", y = CARD .. "unitHealthY" }, range = "card",
        resize = { width = CARD .. "unitHealthWidth", height = CARD .. "unitHealthHeight" },
        grow = "TOP", growWidth = "CENTER", lockWidth = CARD .. "unitBarsFit",
        movable = "Health bar shows (unitHealth = show)",
        writer = "card.SetUnitBarOffsets / SetUnitBarSize via Kit.Change (TooltipsPreviewGrips.lua BarSpec)" },
    power = { part = "power", move = { x = CARD .. "unitPowerX", y = CARD .. "unitPowerY" }, range = "card",
        resize = { width = CARD .. "unitPowerWidth", height = CARD .. "unitPowerHeight" },
        grow = "TOP", growWidth = "CENTER", lockWidth = CARD .. "unitBarsFit",
        movable = "Resource bar on (unitPower = true)",
        writer = "card.SetUnitBarOffsets / SetUnitBarSize via Kit.Change (TooltipsPreviewGrips.lua BarSpec)" },
    powerText = { part = "powerText", move = { x = CARD .. "unitPowerTextX", y = CARD .. "unitPowerTextY" },
        resize = { size = CARD .. "unitPowerTextSize" }, grow = "justify", range = "card", minSize = 6,
        movable = "Resource bar and its text show", writer = "card.SetUnitBarOffsets and TooltipsPreviewGrips" },
    healthText = { part = "healthText", move = { x = CARD .. "unitHealthTextX", y = CARD .. "unitHealthTextY" },
        resize = { size = CARD .. "unitHealthTextSize" }, grow = "justify", range = "card", minSize = 6,
        movable = "Health bar and its text show",
        writer = "card.SetUnitBarOffsets 'unitHealthText' (AppearanceTooltipPreview.lua:286-288); the font size is "
            .. "new on the canvas (today the Health text menu, AppearanceTooltips.lua:177; 0 = Default)" },
} end

local function PlacementHandles() return {
    -- The whole tooltip: the shared grips on the frame's corners scale it (the panel sample of MSUF unit
    -- frames is never scaled).
    scale = { part = "tooltip", resize = { size = "tooltipVisibility:scale" }, grow = "CENTER", range = "rule",
        movable = "Tooltip visibility on and not the MSUF unit-frame panel sample",
        writer = "TooltipPositionPreview.WriteScale (TooltipsPreviewGrips.lua ScaleSpec)" },
    -- The frame itself while a Position part is selected: the mode decides the keys.
    anchorSurface = { part = "position", range = "rule",
        move = { keys = "TooltipPositionPreview.Keys (AppearanceTooltipPositions.lua:182-187)",
            cursor = { "tooltipDetails:cursorX", "tooltipDetails:cursorY" },
            fixed = { "tooltipDetails:fixedX", "tooltipDetails:fixedY" },
            source = { "tooltipDetails:<source>X", "tooltipDetails:<source>Y" } },
        editMode = "fixedX fixedY (TooltipDetails.lua Edit Mode mover)",
        movable = "the mode places the tooltip (cursor, fixed corner, at UI element; TooltipPositionPreview.CanMove)",
        writer = "TooltipPositionPreview.Write / Drag (AppearanceTooltipPositions.lua:208-218,280-299)" },
    -- Lines: the game places them; only their order moves (MSUF_Suite/Core/TooltipContent.lua groups).
    -- Every line is an entry of the lines part (preview.rowSettings[row] is its setting key).
    detailRow = { part = "lines", order = "tooltipDetails:*ContentOrder",
        orderToken = "unit (Units) | creature (Enemy unit) | item (Items)",
        writer = "Pages/TooltipContentOrder.lua Move earlier / Move later (also the arrows of TooltipsLines.lua)" },
    detailPart = { part = "lines" },
} end

-- The samples (AppearanceTooltipPreview.lua SAMPLES :15-38) and the motion plan. Nothing in the
-- tooltip runtime animates continuously: the bars repaint on unit events, the card paints per
-- build, the comparison settles once, the cursor follow is the client's. So no sample arms
-- PreviewMotion in v1; the one candidate is listed for the owner.
local function Samples() return {
    list = {
        { id = 1, kind = "item", label = "Items" }, { id = 2, kind = "spell", label = "Spells" },
        { id = 3, kind = "unit", label = "Units" }, { id = 4, kind = "quest", label = "Quests" },
        { id = 5, kind = "loot", label = "Loot" }, { id = 6, kind = "creature", label = "Enemy unit" },
        { id = 7, kind = "item", label = "Consumables", client = "retail" },
        { id = 8, kind = "spell", label = "Mount", client = "retail" },
        { id = 9, kind = "unit", label = "Mounted", client = "retail" },
    },
    states = { "normal", "restricted" },
    motion = {},
    motionCandidates = {
        { samples = "Units, Enemy unit", moves = "health bar value and the health text count",
          source = "MSUF_Suite_Tooltips/UnitTooltipVitals.lua:245-250 (UNIT_HEALTH, UNIT_MAXHEALTH), :370-388 (Update)",
          timing = "event-driven (no timer in the game); a preview tick would be ~2 Hz", decision = "off in v1" },
    },
} end

function Meta.Handles()
    local handles = Meta.handles
    if handles then return handles end
    handles = CardHandles()
    for id, spec in pairs(PlacementHandles()) do handles[id] = spec end
    Meta.handles = handles
    return handles
end

function Meta.Samples()
    Meta.samples = Meta.samples or Samples()
    return Meta.samples
end
