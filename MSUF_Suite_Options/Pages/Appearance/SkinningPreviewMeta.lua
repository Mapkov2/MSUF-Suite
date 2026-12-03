local _, P = ...
-- Preview metadata of the Skinning page for the shared preview tools
-- (Menu/PreviewResize.lua; SkinningPreviewGrips.lua wires them). Data only.
-- handles: AppearancePreview.lua's preview.handles[id] (the registry's part
-- rows name the same ids). Per handle: part; client (only there); frame (the
-- preview field when it differs from the id); glyph (a window button cell: the
-- grips and the drag sit on its glyph frame); moves = { x =, y = } (dragged
-- and nudged with the arrow keys, clamped to min/max and to the cell) and
-- resizes = { { key =, axis = "size" | "width", live, tag, min, max, step,
-- horizontal } } (the first size is the corner grips; a "width" resize is the
-- edge grips beside it, only on a horizontal bar). The ranges fall back to
-- these numbers when the setting's row has none; tag picks the value tag
-- (ratio and percent: a scale, font: a text size, else "Size"). A handle without moves or resizes only selects its part.
-- A click on a handle whose part the tab lacks opens the tab's whole row instead (SkinningEditor ClickTarget).
-- A part's stage (registry row) is what the preview draws: window (the sample window), micro, toast or meter alone.
-- samples are preview.Samples; motion lists what animates and its runtime.
local WA = "skin:icons.windowActions."
local MICRO = "skin:icons.microMenu."
local RANGES = "MSUF_Suite_Skin/Core/Defaults.lua:560-566 (NS.WindowActionRanges)"
local GLYPH_MOVES = { x = WA .. "glyphOffsetX", y = WA .. "glyphOffsetY", min = -4, max = 4, step = 1,
    within = "cell", source = RANGES }
local GLYPH_SIZE = { { key = WA .. "glyphSize", axis = "size", min = 8, max = 18, step = 1, source = RANGES } }
P.SkinningPreviewMeta = {
    handles = {
        stage = { part = "skin", frame = "section" },
        shell = { part = "window" },
        panel = { part = "material" },
        nav = { part = "lists" },
        search = { part = "menus" },
        menu = { part = "menus" },
        card = { part = "text" },
        item = { part = "itemIcons" },
        fontSample = { part = "fonts" },
        hoverSample = { part = "buttons" },
        grip = { part = "grip" },
        controlsSample = { part = "controls" },
        -- The window controls (Blizzard windows tab: Move, resize and minimize) sit on the tab's whole row.
        minimize = { part = "skin" },
        maximize = { part = "skin" },
        close = { part = "titleButtons" },
        -- Blizzard's window buttons as the skin paints them (preview.captions[i].cell).
        actionMinimize = { part = "titleButtons", glyph = true, moves = GLYPH_MOVES, resizes = GLYPH_SIZE },
        actionMaximize = { part = "titleButtons", glyph = true, moves = GLYPH_MOVES, resizes = GLYPH_SIZE },
        actionClose = { part = "titleButtons", glyph = true, moves = GLYPH_MOVES,
            resizes = { { key = WA .. "closeGlyphSize", axis = "size", min = 6, max = 18, step = 1, source = RANGES } } },
        -- The Micro Bar sample (SkinningPreviewSamples.lua; painter MicroMenuVisual.lua + OwnedMicroBar.lua ApplyShell).
        microBar = { part = "microBar", moves = { x = MICRO .. "layoutX", y = MICRO .. "layoutY" }, resizes = {
            { key = MICRO .. "scale", axis = "size", live = "scale", tag = "ratio", min = 0.5, max = 1.5, step = 0.05 },
            { key = MICRO .. "layoutWidth", axis = "width", min = 0, max = 800, step = 1, horizontal = true } } },
        microButton = { part = "microButtons", resizes = { { key = MICRO .. "buttonSize", axis = "size", min = 20, max = 32, step = 1 } } },
        microIcon = { part = "microIcons", resizes = { { key = MICRO .. "iconSize", axis = "size", min = 10, max = 28, step = 1 } } },
        -- The Battle.net toast sample (MSUF_Suite_QualityOfLife/BattleNetToast.lua PaintPreview).
        toast = { part = "bnetToast", moves = { x = "bnetToast:x", y = "bnetToast:y" }, resizes = {
            { key = "bnetToast:scale", axis = "size", live = "scale", tag = "percent", min = 50, max = 200, step = 5 } } },
        toastText = { part = "bnetToast",
            resizes = { { key = "bnetToast:fontSize", axis = "size", tag = "font", min = 9, max = 16, step = 1 } } },
        -- The Blizzard damage meter sample (SkinningPreviewSamples.lua BuildMeter).
        questList = { part = "worldMap" },
        spells = { part = "spellLearning" },
        addonLook = { part = "addons" }, -- The selected addon's window (SkinningEditor.ClickTarget).
        meterWindow = { part = "damageMeter" },
        meterRows = { part = "damageMeter" },
        meterDetails = { part = "damageMeter" },
    },
    -- preview.SetSample(id); "active" is the default.
    samples = { "active", "inactive", "dropdown", "minimized", "maximized" },
    -- Everything animates through engine AnimationGroups or the skin's own
    -- clock, which stop themselves: no PreviewMotion driver is needed.
    motion = {
        { id = "windowOpen", handle = "shell", what = "the sample window fades in",
            when = "Window frame selected, Window animations changed, Replay opening", call = "ReplayWindow",
            runtime = "MSUF_Suite_Skin/Rendering/ContentMotion.lua:141 (Content.Play; AnimationGroup :172)" },
        { id = "menuOpen", handle = "menu", what = "the dropdown fades in",
            when = "Open dropdown sample, Menu animations or Reduced motion changed", call = "ReplayMenu",
            runtime = "MSUF_Suite_Skin/Rendering/ContentMotion.lua:141 (Content.Play; AnimationGroup :172)" },
        { id = "hover", handle = "hoverSample search fontSample", what = "button surfaces spring to the hover tint",
            when = "pointer over the sample", call = false,
            runtime = "MSUF_Suite_Skin/Rendering/Motion.lua:31-78 (shared clock, cleared at :63; gate :20-23)" },
        { id = "scroll", handle = "nav", client = "forever", what = "smooth scrolling and the edge bounce",
            when = "mouse wheel over the list", call = false,
            runtime = "MSUF_Suite_Skin/Rendering/ScrollMotion.lua:687 (Track; AnimationGroups :75, :342)" },
    },
}
