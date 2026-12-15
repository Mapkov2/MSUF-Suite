local _, P = ...
-- The minimap's own editors inside the shared inspector (registry flag
-- editor = "<id>", MinimapAdapter.Editors): the look tiles of the style
-- preset, the icon skin status, a text's "Use this style for all texts" and
-- the overlay with the kept and hidden addon buttons. Each builder is
-- builder(env, row, spec) -> bottom y (EditorSettingRows), built once per row.
local Suite, M, T, Tr, HM = P.Suite, P.M, P.T, P.Tr, P.HM
local ID, PAGE = "minimap", "suite_minimap"
local Editors = {}
P.MinimapEditors = Editors
local function Rows() return P.EditorRegistry.Module(ID).rows end
Rows().OVERLAY_TITLES.keptButtons = "Kept and hidden buttons"

------------------------------------------------------------------ look tiles
-- { stylePreset value, label, swatch color } of the one-click minimap looks.
local STYLE_PRESETS = {
    { 8, "Midnight Blue", "57c7df" }, { 9, "Midnight Dark", "b9ab86" },
    { 7, "MSUF Forever", "d8b66a" }, { 11, "Clean Modern", "e6ecf2" },
    { 10, "Antique Map", "c9a46d" },
    { 2, "Clean", "aab5c2" },
    { 3, "Arcane", "b7a4ff" }, { 4, "Ember", "ffc078" },
    { 5, "Astral", "a7e8ff" }, { 6, "Steel", "c1d6df" },
    { 12, "Class Style", "e6ecf2" },
}
local PRESET_GAP, TILE_HEIGHT, TILE_STEP = 7, 55, 62

-- A tall preset tile: the style's border art as a swatch above its name.
local function PresetButton(body, spec, width)
    local button = T.Button(body, spec[2], width, TILE_HEIGHT)
    local label = HM.GetControlLabel(button)
    if label then
        label:ClearAllPoints()
        label:SetPoint("BOTTOM", button, "BOTTOM", 0, 5)
        label:SetJustifyH("CENTER")
    end
    local preset = Suite.MinimapStylePresets[spec[1]]
    local path = preset and Suite.MinimapStyle.paths[preset.styleTexture]
    local swatch = button:CreateTexture(nil, "ARTWORK")
    swatch:SetPoint("CENTER", button, "CENTER", -21, 10)
    swatch:SetSize(path and 24 or 16, path and 24 or 16)
    local function Symbol(key, choice, x)
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("CENTER", button, "CENTER", x, 10)
        icon:SetSize(18, 18)
        Suite.MinimapStyle.PaintButtonSymbol(icon, key, choice)
    end
    Symbol("Tracking", preset.trackingIcon, 3)
    Symbol("Calendar", preset.calendarIcon, 24)
    swatch:SetTexture(path or "Interface\\Buttons\\WHITE8X8")
    local r, g, blue = P.RGB(spec[3])
    swatch:SetVertexColor(r, g, blue, 1)
    button:SetScript("OnClick", function()
        if not P.Combat() then P.Set(ID, "stylePreset", spec[1]) end
    end)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(button,
            P.Meta(PAGE, ID, "style.preset." .. spec[1], "action", "suite_minimap_style_presets"),
            Tr("%s minimap style"):format(Tr(spec[2])), "button")
    end
    return button
end

-- The style preset's own row (its search identity), then the tiles.
function Editors.presetTiles(env, row, spec)
    local y = Rows().CatalogRow(env, row, spec) - 6
    local width = env.controlWidth - 16
    local columns = math.max(1, math.min(4, math.floor((width + PRESET_GAP) / 110)))
    local tileWidth = math.floor((width - PRESET_GAP * (columns - 1)) / columns)
    local buttons = {}
    for index, preset in ipairs(STYLE_PRESETS) do
        local button = PresetButton(row.frame, preset, tileWidth)
        button:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16 + ((index - 1) % columns) * (tileWidth + PRESET_GAP),
            y - math.floor((index - 1) / columns) * TILE_STEP)
        buttons[index], row.widgets[#row.widgets + 1] = button, button
    end
    M.TrackRefresh(env.ctx, function()
        local selected = P.Get(ID, "stylePreset")
        for index, preset in ipairs(STYLE_PRESETS) do buttons[index]:SetAlpha(selected == preset[1] and 1 or 0.58) end
    end)
    return y - math.ceil(#STYLE_PRESETS / columns) * TILE_STEP
end

------------------------------------------------------------------ icon skin
-- MSUF's Icon Skins status row (the skin, a hint and the way to the page).
-- Without the host's row the hint (H8) names where the skin is set.
function Editors.iconSkinStatus(env, row) return P.EditorSettingRows.IconSkinStatus(env, row, ID) end

------------------------------------------------------------------ text style
-- A text's font row, then the button that gives every minimap text its style.
function Editors.textStyle(env, row, spec)
    local y = Rows().CatalogRow(env, row, spec)
    local field = spec.keys[1]:match("^info(.+)Font$")
    if not field then return y end
    local button = P.Button(env.ctx, row.frame, "Use this style for all texts", 16, y - 4, env.controlWidth - 16, function()
        if P.Combat() then return end
        P.SetMany(ID, Suite.MinimapTextStyleValues(P.S.Config(ID), field))
    end, nil, P.Meta(PAGE, ID, "text.styleToAll." .. field, "action", env.sectionId))
    row.widgets[#row.widgets + 1] = button
    return y - 38
end

------------------------------------------------------------------ kept and hidden buttons
-- The overlay: collect again, arrange each button, then the kept and hidden lists.
function Editors.keptButtons(ui, holder, _, y, width)
    local ctx, S = ui.ctx, P.S
    local body = holder.frame
    local half = math.floor((width - 8) / 2)
    local collect = P.Button(ctx, body, "Collect addon buttons again", 16, y, half, function()
        if S.MinimapRescanButtons then S.MinimapRescanButtons() end
    end, function() return S.MinimapRescanButtons ~= nil and P.MinimapDrawerOpen() end,
        P.Meta(PAGE, ID, "rescan", "action", PAGE .. "_drawer_kept"), { wrap = true })
    -- A dedicated collector (Suite.MinimapButtonCollectors) owns the addon
    -- buttons while it is loaded; the runtime then opens no arrangement menu.
    local arrange = P.Button(ctx, body, "Arrange individual addon buttons", 24 + half, y, half, function()
        if S.MinimapButtonLayoutMenu then S.MinimapButtonLayoutMenu() end
    end, function() return S.MinimapButtonLayoutMenu ~= nil and P.MinimapDrawerOpen() end,
        P.Meta(PAGE, ID, "button_positions", "action", PAGE .. "_drawer_kept"), { wrap = true })
    local nextY = y - math.max(collect:GetHeight(), arrange:GetHeight()) - 12
    return P.MinimapKeptButtons(ctx, holder, nextY, width)
end
