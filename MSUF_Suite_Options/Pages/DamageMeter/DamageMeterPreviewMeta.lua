local _, P = ...
-- What the damage meter preview edits and animates (pattern v2 items 8-10), as data for the
-- shared preview tools: Menu/PreviewResize.lua (grips), Menu/PreviewLayerMenu.lua (z-order) and
-- Menu/PreviewMotion.lua (live samples). Nothing here runs or draws; the page wires it.
--
-- HANDLES[id]: one entry per preview handle (DamageMeterPreview.lua: targets.body, .header,
-- .title, .timer, .buttons[kind], .rows[i].barHit/.icon/.name/.rank/.value, .details,
-- .floatingTimer, .sessionToggle, preview.buttonGroup, preview.screen.window/.timer).
--   part     the registry part the handle selects (DamageMeterRegistryData.lua)
--   window   the handle's keys ("w*") are the selected window's own: they are edited on its tab,
--            not on All windows (where a click on the window opens Whole meter instead)
--   move     { x = key, y = key }: what a drag, the arrow keys and the selection bar's X/Y write
--   resize   what the grips and the selection bar's size fields write:
--              mode  "wh" (width and/or height; axes "x" | "y" | "xy") or "uniform" (one value,
--                    corner grips keep the shape)
--              width / height / size   the setting keys; "w*" keys belong to the selected window
--              inherit  a key whose value is drawn while the size is 0 ("0 = use ...")
--              cap      the drawn size is at most this key's value (the runtime clamps to it)
--              live     "size" (SetSize while dragging) or "scale" (SetScale: text)
--              grow     { fx, fy }: the point that stays fixed, as fractions of the handle
--                       (0 / .5 / 1); growBy names the setting whose choice picks it (GROW)
--              writes   extra keys one resize writes in the same step, and how
--              scale    (wh) the whole-object scale Shift + a corner grip edits instead (uniform)
--              edges    (uniform) a width the edge grip edits beside the corners' size, while
--                       `when` holds (PreviewResize spec.edges)
--            min/max come from the catalog rule of each key (P.catalog.damageMeter.rules[key]).
--   layer    { key, base, auto }: the MSUF layer (0..30, -1 = Auto); base = what the runtime adds
--            it to, auto = the level Auto draws at (runtime file:line)
--   screen   "BOTTOMRIGHT" | "CENTER": drawn only in the Screen view, in screen coordinates
--            measured from that point of UIParent; editMode: MSUF Edit Mode moves it too
--   when     the setting values the handle exists under (otherwise it is not drawn)
--   shares   the handle whose keys this one writes; selectOnly: selection only, no geometry
-- Keys with "w*" resolve to the selected window (P.MeterWindows.KeyFn).
local Meta = {}
P.DamageMeterPreviewMeta = Meta

local TEXT = "scale"
Meta.HANDLES = {
    body = { part = "window", window = true,
        resize = { mode = "wh", axes = "xy", width = "w*Width", height = "w*Height", live = "size", grow = { 0, 1 },
            scale = "w*Scale",
            writes = "w*X += dW, w*Y -= dH while w*AnchorWindow = 1 (the game's grip keeps the top-left: "
                .. "D.GripDown Window.lua:740-745, D.SaveGeometry :704-721); w*Height is ignored while Rows in raids "
                .. "applies (in a raid and in its sample: width only)" },
        layer = { key = "w*Layer", base = "window frame (S.ApplyOwnedLayer Controller.lua:658-664)", auto = -1 } },
    screenWindow = { part = "window", window = true, screen = "BOTTOMRIGHT", editMode = true, when = "w*AnchorWindow=1",
        move = { x = "w*X", y = "w*Y" } },
    header = { part = "header", when = "headerVisible=true",
        resize = { mode = "wh", axes = "y", height = "headerHeight", live = "size", grow = { .5, 1 }, growBy = "headerOutside" } },
    title = { part = "title", when = "headerVisible=true showTitle=true", move = { x = "titleOffsetX", y = "titleOffsetY" },
        resize = { mode = "uniform", size = "titleSize", inherit = "headerFontSize", live = TEXT, grow = { 0, .5 } } },
    timer = { part = "headerTimer", when = "headerVisible=true combatTime=true headerTimer=true w*HideHeaderTimer=false",
        move = { x = "headerTimerOffsetX", y = "headerTimerOffsetY" },
        resize = { mode = "uniform", size = "headerTimerSize", inherit = "headerFontSize", live = TEXT, grow = { 1, .5 } } },
    buttonGroup = { part = "buttons", when = "headerVisible=true", move = { x = "buttonsOffsetX", y = "buttonsOffsetY" },
        resize = { mode = "uniform", size = "headerIconSize", cap = "headerHeight", live = "size", grow = { 1, .5 } } },
    sessionToggle = { part = "buttons", selectOnly = true, shares = "buttonGroup",
        when = "headerVisible=true headerSessionShortcuts=true (not on a threat window)" },
    barHit = { part = "bars", move = { x = "barsOffsetX", y = "barsOffsetY" },
        resize = { mode = "wh", axes = "y", height = "barHeight", live = "size", grow = { .5, 1 } },
        layer = { key = "barsLayer", base = "row (IconLayout.lua:31)", auto = "row + 1" } },
    icon = { part = "icon", when = "iconStyle~=1", move = { x = "iconOffsetX", y = "iconOffsetY" },
        resize = { mode = "uniform", size = "iconSize", inherit = "barHeight", live = "size", grow = { 0, .5 } },
        layer = { key = "iconLayer", base = "row (IconLayout.lua:34)", auto = "bar + 2" } },
    name = { part = "name", when = "showNames=true", move = { x = "nameOffsetX", y = "nameOffsetY" },
        resize = { mode = "uniform", size = "leftSize", live = TEXT, grow = { 0, .5 } },
        layer = { key = "nameLayer", base = "row (IconLayout.lua:32)", auto = "bar + 4" } },
    rank = { part = "bars", shares = "name", when = "rank=true" },
    value = { part = "value", when = "showValues=true", move = { x = "valueOffsetX", y = "valueOffsetY" },
        resize = { mode = "uniform", size = "rightSize", live = TEXT, grow = { 1, .5 },
            edges = { width = "totalColumnWidth", when = "numberFormat = Columns (row.columns, Rows.lua StyleValueColumns)" } },
        layer = { key = "valueLayer", base = "row (IconLayout.lua:33)", auto = "bar + 4" } },
    -- The value columns right of the total (Columns format): the edge grip on each column's
    -- left separator sets its width; a drag moves the values as one.
    rateColumn = { part = "value", when = "numberFormat = Columns, a rate type",
        resize = { mode = "wh", axes = "x", width = "rateColumnWidth", live = "size", grow = { 1, .5 } } },
    percentColumn = { part = "value", when = "numberFormat = Columns, Show percent",
        resize = { mode = "wh", axes = "x", width = "percentColumnWidth", live = "size", grow = { 1, .5 } } },
    tooltip = { part = "tooltip", when = "sample = hover (Hover a bar), hoverTooltip=true",
        resize = { mode = "uniform", size = "tooltipScale", live = "scale", grow = { 0, 0 }, growBy = "tooltipAnchor" } },
    details = { part = "details", selectOnly = true, when = "sample = details (Breakdown open)" },
    floatingTimer = { part = "floatingTimer", when = "combatTime=true timer=true (docked: timerAnchor~=1)",
        move = { x = "timerDockX", y = "timerDockY" },
        resize = { mode = "uniform", size = "timerSize", live = "size", grow = { .5, 0 }, growBy = "timerAnchor" } },
    screenTimer = { part = "floatingTimer", screen = "CENTER", editMode = true, when = "combatTime=true timer=true timerAnchor=1",
        move = { x = "timerX", y = "timerY" },
        resize = { mode = "uniform", size = "timerSize", live = "size", grow = { .5, .5 } } },
}
for _, kind in ipairs({ "settings", "reset", "session", "type", "target" }) do
    Meta.HANDLES[kind] = { part = "buttons", when = "headerVisible=true", move = { x = kind .. "OffsetX", y = kind .. "OffsetY" },
        resize = { mode = "uniform", size = kind .. "Size", inherit = "headerIconSize", cap = "headerHeight", live = "size",
            grow = { 1, .5 } } }
end
Meta.HANDLES.rank.move = Meta.HANDLES.name.move
Meta.HANDLES.rank.resize = Meta.HANDLES.name.resize
Meta.HANDLES.rank.layer = Meta.HANDLES.name.layer
Meta.HANDLES.rateColumn.move = Meta.HANDLES.value.move
Meta.HANDLES.percentColumn.move = Meta.HANDLES.value.move

-- The fixed point of a resize picked by a choice setting: GROW[setting][value] = { fx, fy }.
Meta.GROW = {
    -- Inside the window the header hangs from the window's top; above it, it stands on it (Window.lua:362-364).
    headerOutside = { [false] = { .5, 1 }, [true] = { .5, 0 } },
    -- Docked corners keep the edge that touches the window; free stays centred above it (TimerStyle.lua:75-79).
    timerAnchor = { { .5, 0 }, { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } },
    -- The hover tooltip keeps the side that touches its row or window (D.PositionTip, CombatDetails.lua).
    tooltipAnchor = { { 0, 0 }, { .5, .5 }, { 1, 1 }, { 0, 1 } },
}

-- Samples that animate in the game, for the preview's one motion driver (PreviewMotion). Each
-- runs only while the preview is visible, out of combat, and while its part is drawn.
-- what: the regions that change; source: the runtime timing it copies; step: seconds per tick.
Meta.MOTION = {
    { id = "headerTimer", handle = "timer", when = "combatTime=true headerTimer=true w*HideHeaderTimer=false; Current fight only (not Overall)",
        what = "win.timer text +1 s (D.SetTimerText, MSUF_Suite_DamageMeter/Window.lua:433-439)",
        source = "D.ClockTick / D.SyncClock, MSUF_Suite_DamageMeter/Controller.lua:231-245 (whole seconds)", step = 1,
        today = "static 95 s, MSUF_Suite_DamageMeter/Preview.lua:100" },
    { id = "floatingTimer", handle = "floatingTimer", when = "combatTime=true timer=true",
        what = "sampleTimer text +1 s, tenths with timerDecimals; dimmed out of combat with timerDesaturate",
        source = "D.TimerTick / D.UpdateTimer, MSUF_Suite_DamageMeter/Timer.lua:14-16,37-80 (dim :68, tenths :73-78); "
            .. "D.timerJob Coalesce(.1), Controller.lua:608", step = "0.1 with timerDecimals, else 1",
        today = "static D.CombatClock(95), MSUF_Suite_DamageMeter/TimerStyle.lua:84" },
    { id = "bars", handle = "barHit", when = "always (the sample rows)",
        what = "row.bar values and row.valueText: the sample amounts grow and the order may swap",
        source = "paint cadence refreshRate in combat, MSUF_Suite_DamageMeter/Controller.lua:198, D.RequestPaint :253-261; "
            .. "rows through D.PaintSource, MSUF_Suite_DamageMeter/Rows.lua:555", step = "refreshRate (0.2..2 s)",
        smooth = "smoothFill: the client eases the bar (Enum.StatusBarInterpolation), Rows.lua:416-432; no Lua tick",
        today = "S.DamageMeterTickMenuPreview(win, seconds, elapsed) repaints the sample rows once per refreshRate" },
}

-- Sample states the preview can show: the toolbar's Sample menu (one at a time); selecting the
-- part also picks its sample (Details: the breakdown, Hover tooltip: the hover).
Meta.SAMPLES = {
    { id = "details", label = "Breakdown open", part = "details", today = "the breakdown replaces the rows" },
    { id = "hover", label = "Hover a bar", part = "tooltip",
      today = "the hover tooltip of the top player (D.ShowTip look), while Hover tooltip is on" },
    { id = "raid", label = "In a raid", part = "window",
      today = "the window as in a raid: Rows in raids decides its rows (D.RaidRows), more sample players" },
}
