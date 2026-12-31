local _, P = ...
-- What the shared preview tools (Menu/PreviewResize.lua, PreviewLayerMenu.lua,
-- PreviewMotion.lua) edit and animate on the action bar preview
-- (ActionBarsPreview.lua). Data only, read when a tool attaches.
--
-- handles: preview handle id (the part rows' `handles` in ActionBarsRegistryData.lua)
--   part     the registry part a click selects
--   region   the ui field that draws it: "canvas", "tiles[i]" (every shown tile), "tiles[i].<field>",
--            "sample.<n>" (the sample tile Preview.Sample picks: 2 range, 3 glow, 4 assist), or a ui field
--   move     the X and Y keys a drag writes (deltas divided by the frozen canvas scale: Paint refits
--            the canvas every pass, so the fit stays fixed while a drag runs)
--   size, width, height   the keys a grip writes; layer: the z-order key
--   grow     the point that stays put while the element grows ("point:<key>": the 3x3 anchor the
--            key holds, Default = the text's default point in brackets)
--   range    where the grip's limits come from ("catalog" = the rule's min/max/step)
--   when     the condition under which the element is drawn and its grips apply
--   click    false: selected from the list only (the region is a state on another handle's tile)
-- A gesture edits only keys of the open tab (ActionBarsPreviewDrag.lua): a bar's own keys on its bar
-- tab, shared keys (assist*, flyout*) on All bars.
-- Keys with "*" are per-bar templates: "*" is the selected bar ("*X" on bar 3 = "bar3X").
local Meta = {}
P.ActionBarsPreviewMeta = Meta

Meta.handles = {
    canvas = { part = "actionBar", region = "canvas", move = "*X *Y", layer = "*Layer", editMode = true,
        grow = "point:*Point", range = "catalog",
        note = "The preview shows one bar, not the screen: dragging any button of the bar (or arrows with the bar "
            .. "selected) moves the bar's screen X/Y by the drag; the preview centers it again. Exact values in the "
            .. "selection bar; on screen the bar moves in MSUF Edit Mode. Layer Auto or 1-30; the Layer shortcut opens "
            .. "the layer popup (Adapter.OpenLayer). A click on empty canvas selects this handle." },
    button = { part = "buttons", region = "tiles[i]", size = "*Size", height = "*HeightPercent",
        grow = "point:*Point", range = "catalog",
        when = "*HeightPercent: buttonShape = Square (1) and bars 1-10 (catalog requiresChoice)",
        note = "Corner grip on the first shown tile writes the button size of every tile; the bottom grip "
            .. "writes the height percent. The bar grows away from its screen anchor." },
    key = { part = "keybind", region = "tiles[i].key", move = "*KeybindX *KeybindY", size = "*KeybindSize",
        grow = "point:*KeybindPoint [TOPRIGHT]", range = "catalog", when = "*Keybind on",
        note = "Size is the font size; stance and pet tiles draw it 2 smaller (the native font)." },
    name = { part = "macro", region = "tiles[i].name", move = "*MacroX *MacroY", size = "*MacroSize",
        grow = "point:*MacroPoint [BOTTOM]", range = "catalog", when = "*Macro on, bars 1-10" },
    count = { part = "count", region = "tiles[i].count", move = "*CountX *CountY", size = "*CountSize",
        grow = "point:*CountPoint [BOTTOMRIGHT]", range = "catalog", when = "an action with a count" },
    cooldown = { part = "cooldownText", region = "tiles[i].cooldown countdown", move = "*CooldownX *CooldownY",
        size = "*CooldownSize", grow = "point:*CooldownPoint [CENTER]", range = "catalog",
        when = "cooldownNumbers on and a cooldown running (the motion sample keeps one running)",
        note = "Write the size through P.Set: it turns *CooldownAutoSize off (Menu/Bridge.lua), and auto "
            .. "size caps the drawn size at 42 percent of the button." },
    background = { part = "background", region = "background", move = "*BackgroundX *BackgroundY",
        size = "*BackgroundPadding", width = "*BackgroundPaddingX", height = "*BackgroundPaddingY",
        grow = "CENTER", range = "catalog", when = "*Background on",
        note = "Side grips write one axis (*BackgroundPaddingX/Y); corners both. Equal axes collapse into the "
            .. "shared padding with both axes back to -1 (= shared)." },
    LeftEndcap = { part = "leftEndcap", region = "caps.Left", move = "*LeftEndcapX *LeftEndcapY",
        size = "*LeftEndcapSize", grow = "CENTER", range = "catalog", when = "*LeftEndcap not None (1)",
        note = "The cap's center sits 0.6 x size left of the bar, so growing also moves it outward." },
    RightEndcap = { part = "rightEndcap", region = "caps.Right", move = "*RightEndcapX *RightEndcapY",
        size = "*RightEndcapSize", grow = "CENTER", range = "catalog", when = "*RightEndcap not None (1)",
        note = "The cap's center sits 0.6 x size right of the bar." },
    assist = { part = "assist", region = "sample.4 assist", move = "assistX assistY", size = "assistExpansion",
        grow = "CENTER", range = "catalog", when = "Retail, bars 1-10, assistStyle Ring/Fill/Ring and fill (2-4)",
        note = "The ring is the button plus 2 x expansion on both axes (Decorations.lua LayoutAssist)." },
    flyout = { part = "flyouts", region = "flyout", size = "flyoutButtonScale", grow = "launcher edge",
        range = "catalog", when = "bars 1-10; the open flyout sample while the Flyouts part is selected",
        note = "Entries grow from the launcher tile in the flyout direction (*FlyoutDirection)." },
    flyoutArrow = { part = "flyouts", region = "flyout.arrow and launcherArrow", size = "flyoutArrowSize",
        grow = "launcher edge", range = "catalog", when = "flyoutArrow on and a flyout launcher on the bar" },
    glow = { part = "procGlow", region = "sample.3 alert", when = "procGlow not None (3), bars 1-10",
        note = "A click on the glowing sample button selects the glow (its texts stay clickable above it)." },
    range = { part = "usable", region = "sample.2 icon tint", when = "rangeColoring on, bars 1-10",
        note = "A click on the out-of-range sample button selects Range and usability." },
    arrows = { part = "pageArrows", region = "arrows", when = "bar 1 and pageArrows on",
        note = "Fixed 17 x 34 art; the side is a choice (pageArrowSide), not a drag." },
}

-- Samples that move in the game, and where the runtime times them. PreviewMotion
-- plays them while the preview shows and nothing is in combat
-- (ActionBarsPreviewMotion.lua); MSUF's reduced motion snaps them (still
-- swipes, an instant fade). "native": an engine animation, no per-frame Lua.
Meta.motion = {
    { sample = "glow", what = "Blizzard spell alert flipbook on sample tile 3 (procGlow = Blizzard glow)",
        runtime = "MSUF_Suite_ActionBars/Paint.lua:405-415 ShowAlert: ActionButtonSpellAlertTemplate, ProcStartAnim:Play()",
        driver = "native: create the same template on the tile and play ProcStartAnim; it loops by itself" },
    { sample = "cooldown", what = "a running cooldown on the first button with an action when no live slot has one: "
            .. "swipe in the swipe color and opacity, countdown",
        runtime = "MSUF_Suite_ActionBars/Style.lua StyleCooldowns: swipe color, no edge, no bling",
        driver = "native Cooldown loop (PreviewMotion:Cooldown, 9 s, restarted from OnCooldownDone, no polling)" },
    { sample = "recharge", what = "a two-charge spell on the last other button of bars 1-10 when no live recharge runs: "
            .. "count 1, the recharge edge (no swipe), recharge numbers, ready flash",
        runtime = "Blizzard_ActionBar ActionButtonTemplate.xml chargeCooldown (drawSwipe false); "
            .. "MSUF_Suite_ActionBars/Style.lua StyleCooldowns (rechargeNumbers) and StyleAnimations (bling)",
        driver = "native chargeCooldown loop (PreviewMotion:Cooldown, 12 s), as the cooldown sample" },
    { sample = "fade", what = "mouseover fade: the bar rests at *FadeAlpha (shown as a ghost of at least 25 percent) "
            .. "and ramps to *Alpha over *FadeDuration while the pointer is over the bar (Visibility 4, 5 or Custom with "
            .. "mouseover); shown while one of its elements is selected or dragged",
        runtime = "MSUF_Suite_ActionBars/Visibility.lua PrepareFade/StartFade, UpdateAlpha",
        driver = "native Alpha AnimationGroup on the canvas, started from the preview buttons' OnEnter/OnLeave" },
}
-- Drawn still in the game as well: pixel glow (Paint.lua:426-436), the assist
-- ring (Decorations.lua:459-500), endcaps, background and page arrows.
Meta.static = "glow(pixel) assist LeftEndcap RightEndcap background arrows"
