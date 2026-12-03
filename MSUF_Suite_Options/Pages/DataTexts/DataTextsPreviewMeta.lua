local _, P = ...
-- What the shared preview tools do with the DataTexts preview (Suite pattern v2). Data only, read
-- when the page wires Menu/PreviewResize.lua, PreviewLayerMenu.lua and PreviewMotion.lua; nothing
-- here runs at load or per frame.
--
-- handles[id]: one preview handle (the region field of the P.DataTextsPreview ui; the registry part
-- rows name the same ids in `handles`). Keys are registry templates: "*" = the bar id, "#" = the place
-- of a "Slot#" handle (Slot1..Slot12). Min and max come from the catalog rule of the key.
--   part             the registry part a click on the handle selects
--   move             what a drag or an arrow key writes: x/y keys, drag = false when only the exact
--                    fields of the selection bar (and MSUF Edit Mode, editMode) move it; reorder = the
--                    key a drag reorders instead of moving; lock = settings that freeze the position;
--                    docked = the key a vertical move writes while the bar sits below the minimap
--   resize           grips and selection bar fields: width / height / size keys, grip kind
--                    ("edge", "corner"), grow (the point that stays put; "content" = the frame keeps
--                    its place in the layout and only its content scales), field = selection bar label
--   layer            the z-order key (PreviewLayerMenu), with its Auto value
--   thickness        a line width that stays an inspector number field (no grip)
-- motion: the samples that move in the game, for the one PreviewMotion driver. The first paint stays
-- static (suite_datatexts_gallery_contract pins the compass at 90 degrees right after Refresh).
local Meta = {}
P.DataTextsPreviewMeta = Meta

Meta.handles = {
    sample = { part = "bar", region = "sample",
        move = { x = "bar*X", y = "bar*Y", drag = false, editMode = true, fields = "X Y",
            lock = { "bar*Dock~=1", "bar*MinimapDock=true" }, docked = "bar*MinimapDockGap", dockedField = "Gap" },
        -- Width is the length along the bar and Height its thickness: the axes swap on vertical bars.
        resize = { width = "bar*Width", height = "bar*Height", grip = "edge", grow = "CENTER",
            swap = "bar*Vertical=true", widthOff = "bar*FullScreen=true", fitMinimum = "bar*Layout=2",
            field = "Width Height" },
        layer = { key = "bar*Layer", auto = -1, field = "Layer" } },
    slots = { part = "places", region = "slots" },
    ["Slot#"] = { part = "place#", region = "slots[#]",
        move = { reorder = "bar*Slot#", drag = true },
        -- Width share in the Fixed width layout (the neighbours rebalance); scale from a corner.
        resize = { width = "bar*Slot#Weight", widthWhen = "bar*Layout=1", grip = "edge", neighbours = true,
            size = "bar*Slot#Scale", sizeGrip = "corner", grow = "content", field = "Width Scale" } },
    fill = { part = "background", region = "fill" },
    gradient = { part = "background", region = "gradient" },
    edges = { part = "border", region = "edges", thickness = "borderSize" },
    accent = { part = "accent", region = "accent" },
    divider = { part = "separators", region = "slots[#].divider", thickness = "separatorSize" },
    badge = { part = "bagBadge", region = "badge",
        resize = { size = "bagBadgeSize", grip = "corner", square = true, grow = "LEFT", field = "Size" } },
    -- Every place label at once: the text size is the size of the visible text.
    label = { part = "text", region = "slots[#].label",
        resize = { size = "fontSize", grip = "corner", grow = "CENTER", field = "Text size" } },
}

Meta.motion = {
    { source = "clock", moves = "minutes; seconds while Show seconds is on",
        every = "1 s with seconds, else the next minute edge", sample = "the real realm or local time (Clock time)",
        timing = "MSUF_Suite_DataTexts/DataTexts.lua:147-156 (NextClock, NextSample); Standard.lua:26 (SAMPLED)" },
    { source = "fps", moves = "the frame rate value", every = "1 s",
        timing = "MSUF_Suite_DataTexts/DataTexts.lua:153 (S.NextFPSDeadline(now, 1)); Standard.lua:28 (FPS)" },
    { source = "fpsLatency", moves = "the frame rate part of FPS / latency", every = "1 s",
        timing = "MSUF_Suite_DataTexts/DataTexts.lua:153; Standard.lua:28 (FPS)" },
    { source = "compass", moves = "the heading strip while the player turns", every = "0.05 s, only while the heading changes",
        timing = "MSUF_Suite_Modules/CompassHeading.lua:10-14 (Read), :26, :35 (0.05 s tick)" },
}
-- Samples that stay still in the preview, with the reason.
Meta.still = {
    coordinates = "the player stands still while the menu is open (runtime: 0.5 s, Standard.lua:27)",
    date = "changes once a day", latency = "event driven", progressBar = "XP changes with play, not with time",
}
