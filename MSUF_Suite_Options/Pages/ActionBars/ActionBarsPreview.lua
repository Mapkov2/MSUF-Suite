local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Suite, S, M, HM = P.Suite, P.S, P.M, P.HM
local Preview = P.ActionBarPreview
local ID, PAGE = "actionbars", "suite_actionbars"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local RING = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\Halo"
local OUTLINES = { "OUTLINE", "THICKOUTLINE", "" }
local PROC_GLOW, ASSIST = Suite.ActionBarEnum.PROC_GLOW, Suite.ActionBarEnum.ASSIST_STYLE
local Flyouts = Suite.ActionBarFlyouts
-- A click selects a preview handle and its part. SECTIONS keeps the legacy search ids.
local SECTIONS = { canvas = "bar_layout", button = "appearance", key = "bar_text", name = "bar_text", count = "bar_text",
    cooldown = "bar_text", background = "bar_background", LeftEndcap = "bar_ornaments", RightEndcap = "bar_ornaments",
    flyout = "flyouts", assist = "appearance", glow = "appearance", range = "cooldowns", arrows = "behavior" }
-- The sample spell alert: Blizzard's alert frame is 1.4x its button and the
-- pixel glow 2 pixels wide on the bars (Paint.lua). The arrows are the bars'
-- own (Decorations.lua): 17x14 buttons in a 17x34 frame, 4 pixels off bar 1.
local ALERT_ATLAS, ALERT_SCALE, PIXEL_GLOW = "UI-HUD-RotationHelper-ProcAltGlow", 1.4, 2
local PAGE_ARROW = { width = 17, height = 14, frameHeight = 34, gap = 4,
    atlases = { "ui-hud-actionbar-pageuparrow-up", "ui-hud-actionbar-pagedownarrow-up" } }
local FLYOUT_POINTS = {
    UP = { "BOTTOMLEFT", "TOPLEFT", 0, 1 },
    DOWN = { "TOPLEFT", "BOTTOMLEFT", 0, -1 },
    LEFT = { "TOPRIGHT", "TOPLEFT", -1, 0 },
    RIGHT = { "TOPLEFT", "TOPRIGHT", 1, 0 },
}
local FLYOUT_DIRECTIONS = { [2] = "UP", [3] = "DOWN", [4] = "LEFT", [5] = "RIGHT" }
local FLYOUT_ICONS, FLYOUT_COUNTS, FLYOUT_GAP = { "Interface\\Icons\\INV_Misc_Food_15", "Interface\\Icons\\INV_Potion_54" }, { 7, 18 }, 4
local GROUP_KEYS = { "Keybind", "Count", "Macro", "Cooldown" }
local GROUP_LOWER = { Keybind = "keybind", Count = "count", Macro = "macro", Cooldown = "cooldown" }
local function Edges(parent, layer)
    local edges = {}
    for i = 1, 4 do edges[i] = parent:CreateTexture(nil, layer or "OVERLAY") end
    return edges
end
local BORDER_SPECS = { { "TOPLEFT", "TOPRIGHT", "SetHeight" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
    { "TOPLEFT", "BOTTOMLEFT", "SetWidth" }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" } }
local function Border(edges, target, size, color, shown)
    if not (shown and size > 0) then
        if edges._shown == false then return end
        edges._shown = false
        for i = 1, 4 do edges[i]:SetShown(false) end
        return
    end
    local r, g, b = P.RGB(color)
    local sameGeom = edges._target == target and edges._size == size
    if edges._shown and sameGeom and edges._r == r and edges._g == g and edges._b == b then return end
    local recolor = edges._r ~= r or edges._g ~= g or edges._b ~= b
    edges._shown, edges._target, edges._size, edges._r, edges._g, edges._b = true, target, size, r, g, b
    for i = 1, 4 do
        local e, spec = edges[i], BORDER_SPECS[i]
        e:SetShown(true)
        if recolor then e:SetColorTexture(r, g, b, 1) end
        if not sameGeom then
            e:ClearAllPoints()
            e:SetPoint(spec[1], target, spec[1])
            e:SetPoint(spec[2], target, spec[2])
            e[spec[3]](e, size)
        end
    end
end
-- Outlines a handle's region; `open` selects its part in the editor (the
-- shell's ui.onSelect, ActionBarsPreviewEditor.lua). The selection bar names no part.
function Preview.Select(ui, handle, region, open)
    region = region or Preview.Region(ui, handle)
    local function Open()
        if ui.onSelect then return ui.onSelect(handle, region) end
    end
    if region then P.PreviewInteraction.Select(ui.selection, region, nil, Open, ui.drag and ui.drag.entries and ui.drag.entries[region] and 0 or nil) end
    if open then Open() end
end
local function Target(ui, button, handle, key)
    button:SetScript("OnClick", function()
        Preview.Select(ui, ui.flyoutTile == button and "flyout" or handle, button, true)
    end)
    HM.SkipHistoryCheckpoint(button)
    HM.AllowCombatClick(button)
    -- The pointer over the bar reveals a mouseover bar (Preview.Pointer, ActionBarsPreviewMotion.lua).
    button:HookScript("OnEnter", ui.pointer)
    button:HookScript("OnLeave", ui.pointer)
    if key and M.RegisterControlMetadata then
        M.RegisterControlMetadata(button, P.Meta(PAGE, ID, "preview." .. key, "ephemeral",
            "suite_actionbars_" .. SECTIONS[handle]), "Preview", "button")
    end
end
-- A text's click area is the text itself, shown only while the text draws.
local function TextHit(ui, tile, label, handle, key)
    local hit = CreateFrame("Button", nil, tile.text)
    hit:SetAllPoints(label)
    Target(ui, hit, handle, key)
    return hit
end
local function NewCooldown(tile)
    local cooldown = CreateFrame("Cooldown", nil, tile, "CooldownFrameTemplate")
    cooldown:SetAllPoints(tile.icon)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:EnableMouse(false)
    return cooldown
end
local function NewTile(ui, ordinal)
    local tile = PixelLayoutRegion(CreateFrame("Button", nil, ui.canvas))
    tile.mediaBorder = false
    tile.ordinal = ordinal
    tile.fill = tile:CreateTexture(nil, "BACKGROUND")
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.mask = tile:CreateMaskTexture()
    tile.mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    tile.mask:SetAllPoints(tile.icon)
    tile.edges = Edges(tile)
    tile.art = tile:CreateTexture(nil, "OVERLAY")
    tile.cooldown, tile.chargeCooldown = NewCooldown(tile), NewCooldown(tile)
    tile.cooldowns = { tile.cooldown, tile.chargeCooldown }
    -- Blizzard's recharge draws the moving edge and no swipe (ActionButtonTemplate.xml chargeCooldown).
    tile.chargeCooldown:SetDrawSwipe(false)
    tile.chargeCooldown:SetDrawEdge(true)
    tile.text = CreateFrame("Button", nil, tile)
    tile.text:SetAllPoints(tile)
    tile.text:SetFrameLevel(tile.cooldown:GetFrameLevel() + 1)
    tile.text:EnableMouse(false)
    -- The sample spell alert sits with the text, above the cooldown swipe.
    -- New textures show: the first style pass (glowing) hides them all.
    tile.alert = tile.text:CreateTexture(nil, "ARTWORK")
    tile.alert:SetAtlas(ALERT_ATLAS)
    tile.glowEdges = Edges(tile.text, "ARTWORK")
    tile.glowRing = tile.text:CreateTexture(nil, "ARTWORK")
    tile.glowing, tile.glowHit, tile.rangeHit, tile.previewUi = true, false, false, ui
    -- Gameplay text can be secret. Use native setters that accept it directly.
    tile.key = tile.text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tile.count = tile.text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tile.name = tile.text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tile.key:SetWordWrap(false)
    tile.count:SetWordWrap(false)
    tile.name:SetWordWrap(false)
    tile.textHit = TextHit(ui, tile, tile.key, "key", "key" .. ordinal)
    tile.nameHit = TextHit(ui, tile, tile.name, "name")
    tile.countHit = TextHit(ui, tile, tile.count, "count")
    -- The countdown texts exist once the cooldown frames made them (TextHits).
    tile.cooldownHit, tile.rechargeHit = false, false
    Target(ui, tile, "button", "button" .. ordinal)
    return tile
end
local function Font(label, config, prefix, group, default, x, y, size, color, shown, owner, look)
    local style = look.fonts[group]
    P.StylePreviewFont(label, style.path, math.max(6, size), style.outline,
        config.fontRendering, config.fontShadow, config.fontShadowOpacity, config.fontShadowDistance)
    local point = Suite.AnchorPoints[(config[prefix .. group .. "Point"] or 1) - 1]
    if point then x, y = 0, 0 else point = default end
    label:ClearAllPoints()
    label:SetPoint(point, owner, point, x + config[prefix .. group .. "X"], y + config[prefix .. group .. "Y"])
    label:SetTextColor(P.RGB(color))
    label:SetShown(shown)
end
local function StyleCountdown(cooldown, tile, c, p, size, nativeFont, look)
    local text = cooldown and cooldown:GetCountdownFontString()
    if not text then return end
    local fontSize = math.max(6, c[p .. "CooldownSize"] - nativeFont)
    if c[p .. "CooldownAutoSize"] then fontSize = math.min(fontSize, math.max(6, math.floor(math.min(size, tile:GetHeight()) * .42))) end
    Font(text, c, p, "Cooldown", "CENTER", 0, 0, fontSize, c.cooldownColor, c.cooldownNumbers, tile, look)
end
-- `border`: the border the tile draws (none under an icon skin, as on the
-- bars: Style.lua's StyleTexts gets AB.style.border).
local function StyleText(tile, c, p, bar, size, border, look)
    local nativeFont = bar >= 11 and 2 or 0
    -- "Range warning on" Keybind or Icon and keybind colors the key of an
    -- out-of-range button (RangeText.lua AB.RangeKey).
    local keyColor = tile.tint == "rangeColor" and c.rangeIndicator ~= 1 and c.rangeColor or c.keybindColor
    Font(tile.key, c, p, "Keybind", "TOPRIGHT", -1 - border, -2 - border,
        c[p .. "KeybindSize"] - nativeFont, keyColor, c[p .. "Keybind"], tile, look)
    Font(tile.count, c, p, "Count", "BOTTOMRIGHT", -1 - border, 2 + border,
        c[p .. "CountSize"], c.countColor, true, tile, look)
    Font(tile.name, c, p, "Macro", "BOTTOM", 0, 2 + border,
        c[p .. "MacroSize"], c.macroColor, bar <= 10 and c[p .. "Macro"], tile, look)
    tile.key:SetWidth(math.max(1, size - 2))
    tile.name:SetWidth(math.max(1, size - 2))
    StyleCountdown(tile.cooldown, tile, c, p, size, nativeFont, look)
    StyleCountdown(tile.chargeCooldown, tile, c, p, size, nativeFont, look)
    tile.cooldown:SetHideCountdownNumbers(not c.cooldownNumbers)
    tile.chargeCooldown:SetHideCountdownNumbers(not (c.cooldownNumbers and c.rechargeNumbers))
    -- The recharge's ready flash follows "Flash when cooldown ends" (Style.lua StyleAnimations).
    tile.chargeCooldown:SetDrawBling(c.cooldownReadyFlash == true)
    tile.cooldown:SetSwipeColor(look.swipeR, look.swipeG, look.swipeB, look.swipeA)
end
-- A color setting that can follow the player's class: the border and the
-- highlights (the bars' AB.BuildStyle).
function Preview.ClassColor(enabled, fallback)
    if not enabled then return fallback end
    local _, class = UnitClass("player")
    local palette = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local color = not Suite.IsSecret(class) and class and palette and palette[class]
    if not color then return fallback end
    return string.format("%02x%02x%02x", color.r * 255, color.g * 255, color.b * 255)
end
-- The button shape as the bars resolve it (AB.ResolveShape, Decorations.lua):
-- MSUF's shape with its ring art, or on an older host the Suite's own circle.
local function TileShape(c, roundButtons)
    local shape = roundButtons and "CIRCLE" or Suite.ActionBarButtonShape(c.buttonShape)
    if shape == "RECTANGLE" then return shape, nil, false end
    local ring, fill = Suite.HostBridge.IconShapeArt(shape)
    local legacy = not ring and shape == "CIRCLE"
    if legacy then ring, fill = RING, CIRCLE elseif not ring then shape = "RECTANGLE" end
    return shape, ring, legacy, fill
end
local function ShapeTile(tile, shape, legacy)
    local circle = legacy == true
    if circle ~= (tile.masked == true) then
        local method = circle and "AddMaskTexture" or "RemoveMaskTexture"
        tile.icon[method](tile.icon, tile.mask)
        tile.fill[method](tile.fill, tile.mask)
        tile.masked = circle
    end
    local round = shape ~= "RECTANGLE"
    if not legacy and (round or tile.shaped) then
        tile.cooldowns = tile.cooldowns or { tile.cooldown, tile.chargeCooldown }
        Suite.HostBridge.ApplyIconShape(tile, shape, tile.icon, tile.cooldowns, tile.icon, tile.fill)
        tile.shaped = round or nil
    end
    if not round or legacy then
        tile.cooldown:SetSwipeTexture(circle and CIRCLE or WHITE)
        tile.chargeCooldown:SetSwipeTexture(circle and CIRCLE or WHITE)
    end
end
-- The shape, the icon skin and the glow color every tile of one preview pass shows.
local form = { fonts = { Keybind = {}, Count = {}, Macro = {}, Cooldown = {} } }
local function TileForm(c, roundButtons)
    form.shape, form.ring, form.legacy, form.fill = TileShape(c, roundButtons)
    form.skin = Suite.HostBridge.IconSkinLook(c.iconSkin, form.shape)
    form.mediaBorder = Suite.ResolveActionBarMediaBorder(c.mediaBorder)
    form.glow = Preview.ClassColor(c.interactionClassColor, c.interactionColor)
    form.swipeR, form.swipeG, form.swipeB = P.RGB(c.swipeColor)
    form.swipeA = c.swipeAlpha / 100
    form.slotR, form.slotG, form.slotB = P.RGB(c.slotColor)
    form.slotA = c.slotAlpha / 100
    local basePath, baseOutline = Suite.ResolveFont(c.font), OUTLINES[c.fontOutline] or ""
    for i = 1, 4 do
        local group = GROUP_KEYS[i]
        local kind, slot = GROUP_LOWER[group], form.fonts[group]
        if c[kind .. "FontOverride"] then
            local chosen = c[kind .. "Font"]
            slot.path = chosen and chosen ~= "" and Suite.ResolveFont(chosen) or basePath
            slot.outline = OUTLINES[c[kind .. "FontOutline"]] or baseOutline
        else
            slot.path, slot.outline = basePath, baseOutline
        end
    end
    return form
end
-- The icon tint of an action button: the usability or range color its bar
-- paints now, else the usable color. Stance and pet buttons keep Blizzard's.
local function IconTint(tile, c, bar)
    if bar > 10 then return 1, 1, 1 end
    -- "Range warning on: Keybind" leaves the icon in its usability color.
    if tile.tint == "rangeColor" and c.rangeIndicator == 2 then return P.RGB(c.usableColor) end
    return P.RGB(c[tile.tint or "usableColor"])
end
-- The spell alert glow of a sample button (ActionBarsPreviewData.lua), drawn
-- as the bars do (Paint.lua SetGlow): Blizzard's alert art around the button,
-- or a border in the highlight color, the ring of a shaped button.
-- A click on a sample state (the glowing button, the out-of-range tint)
-- selects that state's part; the button's texts stay clickable above it.
local function StateHit(tile, field, handle, shown)
    local hit = rawget(tile, field)
    if shown and not hit then
        hit = CreateFrame("Button", nil, tile)
        hit:SetAllPoints(tile)
        Target(tile.previewUi, hit, handle)
        tile[field] = hit
    end
    if hit then hit:SetShown(shown) end
end
local function Glow(tile, c, look, size, height)
    StateHit(tile, "glowHit", "glow", tile.glow == true)
    if not (tile.glow or tile.glowing) then return end
    tile.glowing = tile.glow
    local mode = tile.glow and c.procGlow
    local pixel, round = mode == PROC_GLOW.PIXEL, look.shape ~= "RECTANGLE"
    tile.alert:SetShown(mode == PROC_GLOW.BLIZZARD)
    tile.alert:ClearAllPoints()
    tile.alert:SetPoint("CENTER", tile, "CENTER")
    tile.alert:SetSize(size * ALERT_SCALE, height * ALERT_SCALE)
    Border(tile.glowEdges, tile, PIXEL_GLOW, look.glow, pixel and not round)
    tile.glowRing:SetShown(pixel and round)
    if pixel and round then
        tile.glowRing:SetTexture(look.ring)
        tile.glowRing:SetVertexColor(P.RGB(look.glow))
        tile.glowRing:ClearAllPoints()
        tile.glowRing:SetPoint("CENTER", tile, "CENTER")
        tile.glowRing:SetSize(size, size)
    end
end
local function StyleTile(tile, c, p, bar, size, height, color, look)
    local shape, ring, legacy = look.shape, look.ring, look.legacy
    local round = shape ~= "RECTANGLE"
    -- MSUF's icon skin as the bars draw it (Style.lua, Decorations.lua), in
    -- place of the border, the frame art and a shaped button's ring.
    local skin = look.skin
    local border, zoom = (skin or look.mediaBorder) and 0 or c.borderSize, c.iconZoom / 100
    tile.icon:ClearAllPoints()
    tile.icon:SetPoint("TOPLEFT", border, -border)
    tile.icon:SetPoint("BOTTOMRIGHT", -border, border)
    local x, y = zoom, zoom
    if size > height then y = .5 - (1 - zoom * 2) * math.max(1, height - border * 2) / math.max(1, size - border * 2) / 2 end
    tile.icon:SetTexCoord(x, 1 - x, y, 1 - y)
    tile.icon:SetVertexColor(IconTint(tile, c, bar))
    if tile.pressed or tile.press or tile.pressEdges then Preview.Press(tile, c, bar, look.glow, Edges, Border) end
    StateHit(tile, "rangeHit", "range", bar <= 10 and c.rangeColoring == true and tile.tint == "rangeColor")
    tile.fill:SetAllPoints(tile.icon)
    tile.fill:SetColorTexture(look.slotR, look.slotG, look.slotB, look.slotA)
    ShapeTile(tile, shape, legacy)
    local fancy = round or (c.borderArt == Suite.ActionBarEnum.BORDER_ART.BLIZZARD and not skin)
    Border(tile.edges, tile, border, color, not fancy)
    if look.mediaBorder or tile.mediaBorder then
        tile.mediaBorder = tile.mediaBorder or {}
        Suite.PaintActionBarMediaBorder(tile.mediaBorder, tile, look.mediaBorder, c, P.RGB(color))
    end
    if skin or tile.skinned then tile.skinned = Suite.HostBridge.PaintIconSkin(tile, skin, size, height) or nil end
    tile.art:SetShown(fancy and border > 0 and not skin)
    if fancy then
        if round then tile.art:SetTexture(ring) else tile.art:SetAtlas("UI-HUD-ActionBar-IconFrame") end
        tile.art:SetVertexColor(P.RGB(color))
        tile.art:ClearAllPoints()
        tile.art:SetPoint("CENTER")
        local extent = (size + c.borderExpansion * 2) * c.borderScale / 100
        tile.art:SetSize(extent, extent * height / size)
    end
    StyleText(tile, c, p, bar, size, border, look)
    Glow(tile, c, look, size, height)
end
local function Endcap(ui, c, p, side, color)
    local style = c[p .. side .. "Endcap"]
    local cap = ui.caps[side]
    cap:SetShown(style ~= Suite.ActionBarEnum.ENDCAP.NONE)
    local size, direction = c[p .. side .. "EndcapSize"], side == "Left" and -1 or 1
    cap:SetSize(size, size)
    cap:ClearAllPoints()
    cap:SetPoint("CENTER", ui.canvas, side == "Left" and "LEFT" or "RIGHT",
        direction * size * .6 + c[p .. side .. "EndcapX"], c[p .. side .. "EndcapY"])
    if style == Suite.ActionBarEnum.ENDCAP.WAYFARER then
        Suite.PaintWayfarerActionBarEndcap(cap, side, size)
        return
    end
    if style == Suite.ActionBarEnum.ENDCAP.BLIZZARD then
        Suite.PaintBlizzardActionBarEndcap(cap, side, size)
        return
    end
    local diamond = style == Suite.ActionBarEnum.ENDCAP.DIAMOND
    for i, piece in ipairs(cap.pieces) do
        piece:SetShown(i <= (diamond and 2 or 4))
        piece:ClearAllPoints()
        piece:SetColorTexture(P.RGB(color))
        if diamond then
            piece:SetSize(size * .55, i == 1 and size * .55 or size * .3)
            piece:SetPoint("CENTER")
            piece:SetRotation(math.pi / 4)
            if i == 2 then piece:SetColorTexture(.08, .08, .08, 1) end
        else
            piece:SetSize(size * .55, math.max(1, size / 10))
            piece:SetPoint("CENTER", direction * math.floor((i - 1) / 2) * size * .28,
                i % 2 == 0 and -size * .16 or size * .16)
            piece:SetRotation(direction * (i % 2 == 0 and math.pi / 4 or -math.pi / 4))
        end
    end
end
local function Background(ui, c, p, width, height, color)
    local pad = c[p .. "BackgroundPadding"]
    local px, py = c[p .. "BackgroundPaddingX"], c[p .. "BackgroundPaddingY"]
    px, py = px < 0 and pad or px, py < 0 and pad or py
    local back = ui.background
    back:SetShown(c[p .. "Background"])
    back:ClearAllPoints()
    back:SetPoint("CENTER", ui.canvas, "CENTER", c[p .. "BackgroundX"], c[p .. "BackgroundY"])
    back:SetSize(width + px * 2, height + py * 2)
    local r, g, b = P.RGB(c[p .. "BackgroundColor"])
    local shape = Suite.ActionBarBackgroundShape(c[p .. "BackgroundBorder"], c[p .. "BackgroundShape"])
    local alpha = c[p .. "BackgroundAlpha"] / 100
    if shape ~= 1 or ui.roundedPanel then
        ui.roundedPanel = Suite.Skin.PaintBarFill(back.fill, shape, ui.roundedPanel, r, g, b, alpha)
    else
        back.fill:SetColorTexture(r, g, b, alpha)
    end
    Border(back.edges, back, c[p .. "BackgroundBorder"], color, true)
end
-- Bar 1's page arrows (Preview.PageArrowSide): two stacked arrows beside the
-- bar, centered on it. The canvas owns them, so they scale with the bar.
local function NewArrows(ui, canvas)
    local arrows = CreateFrame("Button", nil, canvas)
    Target(ui, arrows, "arrows")
    arrows:SetSize(PAGE_ARROW.width, PAGE_ARROW.frameHeight)
    for i, atlas in ipairs(PAGE_ARROW.atlases) do
        local arrow = arrows:CreateTexture(nil, "ARTWORK")
        arrow:SetAtlas(atlas)
        arrow:SetSize(PAGE_ARROW.width, PAGE_ARROW.height)
        arrow:SetPoint(i == 1 and "TOP" or "BOTTOM")
    end
    return arrows
end
local function PageArrows(ui, side)
    ui.arrows:SetShown(side ~= nil)
    if not side then return end
    local left = side == "LEFT"
    ui.arrows:ClearAllPoints()
    ui.arrows:SetPoint(left and "RIGHT" or "LEFT", ui.canvas, left and "LEFT" or "RIGHT",
        left and -PAGE_ARROW.gap or PAGE_ARROW.gap, 0)
end
local function NewFlyout(ui, canvas)
    local sample = CreateFrame("Frame", nil, canvas)
    sample:SetAllPoints(canvas)
    sample.entries = {}
    sample.arrow = sample:CreateTexture(nil, "OVERLAY", nil, 5)
    for i, asset in ipairs(FLYOUT_ICONS) do
        local entry = CreateFrame("Button", nil, sample)
        Target(ui, entry, "flyout")
        entry.icon = entry:CreateTexture(nil, "ARTWORK")
        entry.icon:SetTexture(asset)
        entry.edges = Edges(entry)
        entry.count = entry:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        entry.count:SetPoint("BOTTOMRIGHT", -2, 2)
        entry.count:SetText(FLYOUT_COUNTS[i])
        sample.entries[i] = entry
    end
    return sample
end
local function FlyoutSample(ui, c, p, bar, shown, columns, rows, size)
    if bar > Suite.ActionBarEnum.BAR.LAST_ACTION or not ui.flyoutSample then return end
    local liveDirection, ordinal
    if S.ActionBarPreviewFlyout then liveDirection, ordinal = S.ActionBarPreviewFlyout(bar) end
    local tile = ordinal and ui.tiles[ordinal]
    if not tile and c.flyoutArrow == false and ui.flyoutBar == bar then
        tile = ui.flyoutTile
    end
    tile = tile or ui.displayed[shown] or ui.tiles[1]
    if not tile.filled then
        tile.icon:SetTexture(134062)
        tile.icon:Show()
        tile.filled = true
    end
    local direction = FLYOUT_DIRECTIONS[c[p .. "FlyoutDirection"]] or liveDirection
    if not FLYOUT_POINTS[direction] then direction = columns >= rows and "UP" or "RIGHT" end
    local entrySize = math.floor(math.max(16, math.min(80, size)) * (c.flyoutButtonScale or 100) / 100 + .5)
    return tile, direction, math.max(16, entrySize)
end

local function PaintFlyout(ui, tile, direction, size, c, color)
    local sample = ui.flyout
    if not tile then
        if sample then sample:Hide() end
        return
    end
    if not sample then
        sample = NewFlyout(ui, ui.canvas)
        ui.flyout = sample
    end
    sample:SetFrameLevel(tile.text:GetFrameLevel() + 1)
    sample:Show()
    sample.arrow:SetShown(c.flyoutArrow ~= false)
    if c.flyoutArrow ~= false then
        Flyouts.StyleArrow(sample.arrow, c.flyoutArrowStyle, c.flyoutArrowSize or 14)
        Flyouts.PositionArrow(sample.arrow, tile, direction)
    end
    local layout = FLYOUT_POINTS[direction]
    local edge, zoom = math.max(c.borderSize or 1, 1), c.iconZoom / 100
    local font = c.countFontOverride and c.countFont ~= "" and c.countFont or c.font
    local outline = c.countFontOverride and c.countFontOutline or c.fontOutline
    local fontSize = math.max(8, math.min(18, math.floor(size * .32 + .5)))
    for i, entry in ipairs(sample.entries) do
        local offset = FLYOUT_GAP + (i - 1) * (size + FLYOUT_GAP)
        entry:ClearAllPoints()
        entry:SetPoint(layout[1], tile, layout[2], layout[3] * offset, layout[4] * offset)
        entry:SetSize(size, size)
        entry.icon:SetPoint("TOPLEFT", edge, -edge)
        entry.icon:SetPoint("BOTTOMRIGHT", -edge, edge)
        entry.icon:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
        Border(entry.edges, entry, edge, color, true)
        P.StylePreviewFont(entry.count, Suite.ResolveFont(font), fontSize, OUTLINES[outline] or "",
            c.fontRendering, c.fontShadow, c.fontShadowOpacity, c.fontShadowDistance)
        entry.count:SetTextColor(P.RGB(c.countColor))
        entry.count:SetShown(c.flyoutStackCounts ~= false)
    end
end

-- Outside the open flyout sample, a launcher on the bar still wears its arrow,
-- as on the bars (FlyoutFrames.lua): the first marker the runtime reports.
local function LauncherArrow(ui, c, bar, sampleShown)
    local direction, ordinal
    if not sampleShown and c.flyoutArrow ~= false and bar <= Suite.ActionBarEnum.BAR.LAST_ACTION and S.ActionBarPreviewFlyout then
        direction, ordinal = S.ActionBarPreviewFlyout(bar)
    end
    local tile = ordinal and ui.tiles[ordinal]
    local arrow, hit = ui.launcherArrow, ui.launcherHit
    if not (tile and tile:IsShown() and FLYOUT_POINTS[direction]) then
        if arrow then
            arrow:Hide()
            hit:Hide()
        end
        return
    end
    if not arrow then
        arrow = ui.canvas:CreateTexture(nil, "OVERLAY", nil, 5)
        -- The arrow's own click area, above the button's texts, selects the flyout settings.
        hit = CreateFrame("Button", nil, ui.canvas)
        hit:SetAllPoints(arrow)
        Target(ui, hit, "flyoutArrow")
        ui.launcherArrow, ui.launcherHit = arrow, hit
    end
    Flyouts.StyleArrow(arrow, c.flyoutArrowStyle, c.flyoutArrowSize or 14)
    Flyouts.PositionArrow(arrow, tile, direction)
    hit:SetFrameLevel(tile.text:GetFrameLevel() + 1)
    arrow:Show()
    hit:Show()
end

-- The rotation recommendation on its sample button (Preview.Sample), drawn as
-- Decorations.lua LayoutAssist: the button plus twice the expansion, offset,
-- a ring in the shape's art and a fill over the icon. Retail only.
local function PaintAssist(ui, tile, c, look, size, height)
    local holder = ui.assist
    if not tile then
        if holder then holder:Hide() end
        return
    end
    if not holder then
        holder = CreateFrame("Button", nil, ui.canvas)
        Target(ui, holder, "assist")
        holder.ring = holder:CreateTexture(nil, "OVERLAY")
        holder.fill = holder:CreateTexture(nil, "ARTWORK")
        holder.ring:SetAllPoints(holder)
        ui.assist = holder
    end
    local style, expansion, alpha = c.assistStyle, c.assistExpansion * 2, c.assistAlpha / 100
    holder:SetFrameLevel(tile.text:GetFrameLevel())
    holder:ClearAllPoints()
    holder:SetSize(size + expansion, height + expansion)
    holder:SetPoint("CENTER", tile, "CENTER", c.assistX, c.assistY)
    if look.shape ~= "RECTANGLE" and look.ring then holder.ring:SetTexture(look.ring)
    else holder.ring:SetAtlas("UI-HUD-ActionBar-IconFrame") end
    holder.fill:ClearAllPoints()
    holder.fill:SetAllPoints(tile.icon)
    holder.fill:SetTexture(look.shape ~= "RECTANGLE" and look.fill or WHITE)
    local r, g, b = P.RGB(c.assistColor)
    holder.ring:SetVertexColor(r, g, b, alpha)
    holder.fill:SetVertexColor(r, g, b, alpha * .35)
    holder.ring:SetShown(style == ASSIST.RING or style == ASSIST.RING_AND_FILL)
    holder.fill:SetShown(style == ASSIST.FILL or style == ASSIST.RING_AND_FILL)
    holder:Show()
end

-- Text click areas follow the texts the tile draws.
local function TextHits(ui, tile, c, p, bar, shown)
    tile.textHit:SetShown(shown and c[p .. "Keybind"] == true)
    tile.nameHit:SetShown(shown and bar <= 10 and c[p .. "Macro"] == true)
    tile.countHit:SetShown(shown)
    local countdown = tile.cooldown:GetCountdownFontString()
    if countdown and not tile.cooldownHit then tile.cooldownHit = TextHit(ui, tile, countdown, "cooldown") end
    if tile.cooldownHit then tile.cooldownHit:SetShown(shown and c.cooldownNumbers == true) end
    -- Recharge numbers are countdown text too (the same Countdown part and keys).
    local recharge = tile.chargeCooldown:GetCountdownFontString()
    if recharge and not tile.rechargeHit then tile.rechargeHit = TextHit(ui, tile, recharge, "cooldown") end
    if tile.rechargeHit then tile.rechargeHit:SetShown(shown and c.cooldownNumbers == true and c.rechargeNumbers == true) end
end

-- A bar that is off (Never, also through the shared rules) or that this
-- client lacks draws nothing: no ghost and no caption.
local function BarDrawn(bar, c)
    if S.ActionBarAvailable and not S.ActionBarAvailable(bar) then return false end
    return Suite.ActionBarVisibilityMode(c, bar) ~= Suite.ActionBarEnum.VISIBILITY.NEVER
end

local function FlyoutBounds(left, right, bottom, top, x, y, size, height, entry, direction)
    local length = #FLYOUT_ICONS * (entry + FLYOUT_GAP) + 4
    if direction == "UP" then
        return left, math.max(right, x + entry + 4), bottom, math.max(top, y + length)
    elseif direction == "DOWN" then
        return left, math.max(right, x + entry + 4), math.min(bottom, y - height - length), top
    elseif direction == "LEFT" then
        return math.min(left, x - length), right, math.min(bottom, y - entry - 4), top
    end
    return left, math.max(right, x + size + length), math.min(bottom, y - entry - 4), top
end

-- Fit the whole decorated bar, including asymmetric offsets, inside the
-- canvas. Large padding or endcaps must not overlap the header controls.
local function Bounds(c, p, width, height, size, buttonHeight, arrowSide)
    local edge = math.max(0, ((size + c.borderExpansion * 2) * c.borderScale / 100 - size) / 2)
    local padX, padY = edge, edge
    for i = 1, 4 do
        local group = GROUP_KEYS[i]
        local shown = group == "Count" or group == "Cooldown" and c.cooldownNumbers
            or (group == "Keybind" or group == "Macro") and c[p .. group]
        if shown then
            local overhang = math.max(0, c[p .. group .. "Size"] - size)
            padX = math.max(padX, math.abs(c[p .. group .. "X"]) + overhang)
            padY = math.max(padY, math.abs(c[p .. group .. "Y"]) + math.max(0, c[p .. group .. "Size"] - buttonHeight))
        end
    end
    local left, right, bottom, top = -width / 2 - padX, width / 2 + padX, -height / 2 - padY, height / 2 + padY
    if c[p .. "Background"] then
        local pad, px, py = c[p .. "BackgroundPadding"], c[p .. "BackgroundPaddingX"], c[p .. "BackgroundPaddingY"]
        px, py = px < 0 and pad or px, py < 0 and pad or py
        local x, y = c[p .. "BackgroundX"], c[p .. "BackgroundY"]
        left, right = math.min(left, x - width / 2 - px), math.max(right, x + width / 2 + px)
        bottom, top = math.min(bottom, y - height / 2 - py), math.max(top, y + height / 2 + py)
    end
    for _, side in ipairs({ "Left", "Right" }) do
        if c[p .. side .. "Endcap"] ~= 1 then
            local cap = c[p .. side .. "EndcapSize"]
            local direction = side == "Left" and -1 or 1
            local x = direction * (width / 2 + cap * .6) + c[p .. side .. "EndcapX"]
            local y = c[p .. side .. "EndcapY"]
            left, right = math.min(left, x - cap / 2), math.max(right, x + cap / 2)
            bottom, top = math.min(bottom, y - cap / 2), math.max(top, y + cap / 2)
        end
    end
    if arrowSide then
        local reach = PAGE_ARROW.gap + PAGE_ARROW.width
        if arrowSide == "LEFT" then left = math.min(left, -width / 2 - reach) else right = math.max(right, width / 2 + reach) end
        bottom, top = math.min(bottom, -PAGE_ARROW.frameHeight / 2), math.max(top, PAGE_ARROW.frameHeight / 2)
    end
    return left - 4, right + 4, bottom - 4, top + 4
end

-- The region a handle draws (the first shown tile for tile handles), for a
-- selection made outside the preview (the shell's "Select in preview").
local TILE_REGIONS = { button = false, key = "textHit", name = "nameHit", count = "countHit", cooldown = "cooldownHit" }
local SAMPLE_REGIONS = { glow = "glow", range = "tint" }
-- The shown button that runs the sample cooldown or recharge (Preview.Sample), or nil.
local function SampleButton(ui, field)
    for _, tile in ipairs(ui.tiles) do
        if tile[field] and tile:IsShown() then return tile end
    end
end
function Preview.CooldownSample(ui) return SampleButton(ui, "cooldownSample") end
function Preview.RechargeSample(ui) return SampleButton(ui, "rechargeSample") end
function Preview.Region(ui, handle)
    local field = TILE_REGIONS[handle]
    if field ~= nil then
        -- The countdown and the count show on their sample buttons for sure.
        local tile = handle == "cooldown" and Preview.CooldownSample(ui)
            or handle == "count" and Preview.RechargeSample(ui) or ui.displayed[1]
        if not (tile and tile:IsShown()) then return nil end
        return field and tile[field] or tile
    end
    if SAMPLE_REGIONS[handle] then
        for _, tile in ipairs(ui.tiles) do
            if tile:IsShown() and tile[SAMPLE_REGIONS[handle]] and (handle ~= "range" or tile.tint == "rangeColor") then return tile end
        end
        return nil
    end
    local region = handle == "canvas" and ui.canvas or handle == "LeftEndcap" and ui.caps.Left
        or handle == "RightEndcap" and ui.caps.Right or handle == "flyoutArrow" and (ui.flyoutTile or ui.flyout)
        or ui[handle]
    return region and region:IsShown() and region or nil
end

-- Reads the bar's buttons and lists the ones the preview displays, in order;
-- returns how many (Preview.Sample picks the sample buttons among them).
local function ReadTiles(ui, bar, count, c)
    local shown, empty = 0, c["bar" .. bar .. "ShowEmpty"]
    for i = 1, count do
        local tile = ui.tiles[i]
        Preview.Read(tile, bar, i, c)
        if tile.filled or empty then
            shown = shown + 1
            ui.displayed[shown] = tile
        end
    end
    return shown
end

-- Match the live bar's root-pixel steps before fitting the sample to the menu.
-- Keep the result across paints for cooldowns, charges and action updates.
local function ButtonMetrics(ui, size, gap, percent)
    local m = ui.buttonMetrics
    if m and m.size == size and m.gap == gap and m.percent == percent then
        return m
    end
    m = { size = size, gap = gap, percent = percent, width = size, spacing = gap, height = size * percent / 100 }
    local factor, scale = PixelUtil.GetPixelToUIUnitFactor(), UIParent:GetEffectiveScale()
    if Suite.Finite(factor) and factor > 0 and Suite.Finite(scale) and scale > 0 then
        local pixel = factor / scale
        m.width = math.floor(size / pixel + .5) * pixel
        m.spacing = math.floor(gap / pixel + .5) * pixel
        m.height = math.floor(m.height / pixel + .5) * pixel
        ui.buttonMetrics = m
    end
    return m
end

local function LayoutTiles(ui, m, slots, columns, rows, r, vertical, start)
    if m.slots == slots and m.rowLimit == r and m.vertical == vertical and m.start == start then return end
    m.slots, m.rowLimit, m.vertical, m.start = slots, r, vertical, start
    local dx, dy = m.width + m.spacing, m.height + m.spacing
    for i = 1, slots do
        local tile = ui.tiles[i]
        local col, row = Suite.ActionBarCell(i - 1, columns, rows, r, vertical, start)
        tile:SetSize(m.width, m.height)
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", col * dx, -row * dy)
        -- A shared grid edge stays closed when the menu fits the sample at a fractional scale.
        tile:SetPoint("BOTTOMRIGHT", ui.canvas, "TOPLEFT", (col + 1) * dx - m.spacing, -(row + 1) * dy + m.spacing)
    end
end

-- The bar's opacity in the preview, never below 10 percent so the bar stays editable.
function Preview.BarAlpha(c, p) return math.max(.1, c[p .. "Alpha"] / 100) end

local function Paint(ui)
    if not ui.host:IsVisible() then return end
    local bar, c = ui.selected(), S.Config(ID)
    local p = "bar" .. bar
    local count = c[p .. "Buttons"]
    local shown = ReadTiles(ui, bar, count, c)
    local gridCount = bar == Suite.ActionBarEnum.BAR.STANCE and shown or count
    local percent = bar <= Suite.ActionBarEnum.BAR.LAST_ACTION and not c[p .. "RoundButtons"]
        and c.buttonShape == Suite.ActionBarEnum.BUTTON_SHAPE.SQUARE
        and c[p .. "HeightPercent"] or 100
    local metrics = ButtonMetrics(ui, c[p .. "Size"], c[p .. "Spacing"], percent)
    local size, gap, buttonHeight = metrics.width, metrics.spacing, metrics.height
    local columns, rows, r = Suite.ActionBarGrid(gridCount, c[p .. "Rows"], c[p .. "Vertical"])
    local width, height = columns * size + (columns - 1) * gap, rows * buttonHeight + (rows - 1) * gap
    local arrowSide = Preview.PageArrowSide(bar, c)
    local left, right, bottom, top = Bounds(c, p, width, height, size, buttonHeight, arrowSide)
    if ui.showAs and ui.sampleBar ~= bar then
        ui.sampleBar = bar
        if not Preview.SampleSupported(bar, ui.sampleState) then ui.sampleState = nil end
        ui.showAs:Refresh()
    end
    Preview.Sample(ui.displayed, shown, bar, c, ui.sampleState)
    local flyoutTile, direction, entrySize = FlyoutSample(ui, c, p, bar, shown, columns, rows, size)
    ui.flyoutTile, ui.flyoutBar = flyoutTile, bar
    if flyoutTile then
        local col, row = Suite.ActionBarCell(flyoutTile.ordinal - 1, columns, rows, r, c[p .. "Vertical"], c[p .. "Start"])
        local x, y = col * (size + gap) - width / 2, height / 2 - row * (buttonHeight + gap)
        left, right, bottom, top = FlyoutBounds(left, right, bottom, top, x, y, size, buttonHeight, entrySize, direction)
    end
    local fit = math.min(2, ui.width / (right - left), (ui.height - 44) / (top - bottom))
    fit = ui.zoom and ui.zoom:Scale(fit) or math.min(1, fit)
    ui.canvas:SetSize(width, height)
    ui.canvas:SetScale(fit)
    ui.canvas:ClearAllPoints()
    -- Native anchors scale these local offsets together with the canvas; the pan (host units) is the view onto a part.
    local panX, panY = ui.zoom and ui.zoom.x or 0, ui.zoom and ui.zoom.y or 0
    ui.canvas:SetPoint("CENTER", ui.host, "CENTER", panX / fit - (left + right) / 2, (2 + panY) / fit - (top + bottom) / 2)
    ui.canvas:SetAlpha(Preview.BarAlpha(c, p))
    PageArrows(ui, arrowSide)
    local color = Preview.ClassColor(c.borderClassColor, c.borderColor)
    Background(ui, c, p, width, height, color)
    local look = TileForm(c, c[p .. "RoundButtons"])
    LayoutTiles(ui, metrics, gridCount, columns, rows, r, c[p .. "Vertical"], c[p .. "Start"])
    local assistTile
    for i, tile in ipairs(ui.tiles) do
        local shown = i <= count
        if shown then
            StyleTile(tile, c, p, bar, size, buttonHeight, color, look)
            shown = tile.filled or c[p .. "ShowEmpty"]
        end
        tile:SetShown(shown)
        TextHits(ui, tile, c, p, bar, shown)
        if shown and tile.assist then assistTile = tile end
    end
    Endcap(ui, c, p, "Left", color)
    Endcap(ui, c, p, "Right", color)
    PaintFlyout(ui, flyoutTile, direction, entrySize, c, color)
    PaintAssist(ui, assistTile, c, look, size, buttonHeight)
    LauncherArrow(ui, c, bar, flyoutTile ~= nil)
    ui.canvas:SetShown(BarDrawn(bar, c))
    if ui.zoomBar then ui.zoomBar:Refresh() end
    -- All bars draws the bar shown last: the selection bar says which one.
    ui.selection.hint = P.ActionBarsAdapter.AllBars() and P.Tr("Shows %s"):format(P.Tr(Suite.ActionBarTitles[bar])) or nil
    P.PreviewInteraction.Refresh(ui.selection)
end

function Preview.Build(ctx, parent, y, width, height, selected)
    local host = CreateFrame("Frame", nil, parent)
    host:SetPoint("TOPLEFT", 16, y)
    host:SetSize(width, height)
    host:SetClipsChildren(true)
    local ui = { ctx = ctx, host = host, width = width, height = height, selected = selected, tiles = {}, displayed = {}, caps = {} }
    ui.pointer = function() Preview.Pointer(ui) end
    ctx._msufSuiteActionBarPreview = ui
    -- Empty space selects the whole bar (the canvas handle).
    ui.backdrop = CreateFrame("Button", nil, host)
    ui.backdrop:SetAllPoints(host)
    ui.backdrop:SetFrameLevel(host:GetFrameLevel())
    ui.canvas = CreateFrame("Frame", nil, host)
    ui.canvas:SetPoint("CENTER", host, "CENTER", 0, 2)
    Target(ui, ui.backdrop, "canvas")
    ui.backdrop:SetScript("OnClick", function() Preview.Select(ui, "canvas", nil, true) end)
    ui.arrows = NewArrows(ui, ui.canvas)
    ui.background = PixelLayoutRegion(CreateFrame("Button", nil, ui.canvas))
    ui.background.fill = ui.background:CreateTexture(nil, "BACKGROUND")
    ui.background.fill:SetAllPoints()
    ui.background.edges = Edges(ui.background)
    Target(ui, ui.background, "background", "background")
    for i = 1, 12 do ui.tiles[i] = NewTile(ui, i) end
    for _, side in ipairs({ "Left", "Right" }) do
        local cap = PixelLayoutRegion(CreateFrame("Button", nil, ui.canvas))
        cap.pieces = {}
        for i = 1, 4 do cap.pieces[i] = cap:CreateTexture(nil, "ARTWORK") end
        ui.caps[side] = cap
        Target(ui, cap, side .. "Endcap", side .. "Endcap")
    end
    ui.selection = P.PreviewInteraction.Bar(ctx, host, width)
    ui.selection:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
    ui.Paint = function() Paint(ui) end
    M.TrackRefresh(ctx, function() if ui.kit.active or host:IsVisible() then ui.Paint() end end)
    Preview.Watch(ui)
    ui.Paint()
    return height
end
