local _, Suite = ...
-- The first choice of the setup: ten presets as pictures around the live scene of the chosen one, the palettes
-- of Modern Dark and what the preset does to the frames and cooldowns.
local Gallery = {}
Suite.InstallerGallery = Gallery
local Text, A, Picker = Suite.Text, Suite.InstallerAppearance, Suite.InstallerProfiles
-- One picture per preset and client, rendered from the presets themselves: four columns of 512 x 288 pixels.
local MEDIA = "Interface\\AddOns\\MSUF_Suite\\Media\\"
local PICTURES = Suite.Client.isForever and MEDIA .. "SetupPresetsForever.blp" or MEDIA .. "SetupPresetsRetail.blp"
local SHEET_WIDTH, SHEET_HEIGHT, CELL_WIDTH, CELL_HEIGHT, COLUMNS = 2048, 1024, 512, 288, 4
local COLOR_KEYS = { "bgColor", "borderColor", "barColor", "leftColor" }

-- The whole picture of a preset; ratio: cut to this width per height, keeping the lower part with the bars.
function Gallery.Picture(texture, layout, ratio)
    local index = 1
    for i, entry in ipairs(Picker.Layouts) do if entry[1] == layout then index = i end end
    local left, top = ((index - 1) % COLUMNS) * CELL_WIDTH, math.floor((index - 1) / COLUMNS) * CELL_HEIGHT
    local cut = ratio and math.max(0, CELL_HEIGHT - CELL_WIDTH / ratio) or 0
    texture:SetTexture(PICTURES)
    texture:SetTexCoord((left + 1) / SHEET_WIDTH, (left + CELL_WIDTH - 1) / SHEET_WIDTH,
        (top + 1 + cut) / SHEET_HEIGHT, (top + CELL_HEIGHT - 1) / SHEET_HEIGHT)
end

-- Four larger pictures beside the scene, six below it.
local function Spot(index)
    if index <= 4 then
        return 652 + ((index - 1) % 2) * 288, A.HEAD + 12 + math.floor((index - 1) / 2) * 180, 276, 167
    end
    return A.PAD + (index - 5) * 200.8, 435, 188, 132
end

local function Tile(page, index, entry, choose)
    local layout, x, y, width, height = entry[1], Spot(index)
    local tile = A.Tile(page, x, y, width, height, function() choose(layout) end)
    tile.layout = layout
    tile.picture = tile:CreateTexture(nil, "ARTWORK")
    tile.picture:SetPoint("TOPLEFT", tile, "TOPLEFT", 3, -3)
    tile.picture:SetSize(width - 6, height - 29)
    Gallery.Picture(tile.picture, layout, (width - 6) / (height - 29))
    tile.title = A.Text(tile, 14, 10, height - 26, width - 20, 26, "soft")
    tile.title:SetJustifyV("MIDDLE")
    tile.title:SetWordWrap(false)
    tile.title:SetText(Text(entry[2]))
    if layout == Picker.DefaultLayout then
        tile.mark = A.Text(tile, 12, width / 2, height - 26, width / 2 - 10, 26, "accent")
        tile.mark:SetJustifyV("MIDDLE")
        tile.mark:SetJustifyH("RIGHT")
        tile.mark:SetText(Text("Recommended"))
    end
    return tile
end

-- Only a temporary module-sized palette is restyled. Previewing never
-- activates profiles, loads the meter runtime or writes the saved settings.
local function PaletteColors(profile, look)
    local config = profile and profile.suite.modules.damageMeter
    if not config then return nil end
    local colors = { bgColor = config.bgColor, barColor = config.barColor,
        borderColor = config.borderColor, leftColor = config.leftColor, bgAlpha = config.bgAlpha }
    if look ~= "authored" then Suite.SuiteLooks.ApplyToConfig("damageMeter", colors, look) end
    return colors
end

local function Palettes(window, page, chooseLook)
    window.colors = {}
    for index, choice in ipairs(Picker.Palettes) do
        local look = choice[1]
        local chip = A.Tile(page, 220 + (index - 1) * 66, 590, 60, 24, function() chooseLook(look ~= "authored" and look or nil) end)
        chip.look, chip.swatches = look, {}
        for slot = 1, 4 do
            local swatch = chip:CreateTexture(nil, "ARTWORK")
            swatch:SetPoint("TOPLEFT", chip, "TOPLEFT", 4 + (slot - 1) * 13, -4)
            swatch:SetSize(13, 16)
            chip.swatches[slot] = swatch
        end
        chip:HookScript("OnEnter", function() window.paletteName:SetText(Text(choice[2])) end)
        chip:HookScript("OnLeave", function() window.paletteName:SetText(Picker.LookLabel(window.colorChoice)) end)
        window.colors[index] = chip
    end
    -- Right below the chips; the line of the preset is shorter while they show.
    window.paletteName = A.Text(page, 13, 482, 615, 134, 18, "soft")
    window.paletteName:SetJustifyH("RIGHT")
    window.paletteName:SetWordWrap(false)
end

local function PaintPalettes(window, layout, look)
    local shown = Picker.HasPaletteChoice(layout)
    window.colorChoice = look
    window.paletteName:SetShown(shown)
    window.presetText:SetWidth(shown and 446 or 616)
    window.paletteName:SetText(Picker.LookLabel(look))
    local profile = shown and window.layoutPreview.known[layout] and window.previewProfile(layout) or nil
    for _, chip in ipairs(window.colors) do
        chip:SetShown(shown)
        A.Style(chip, chip.look == look)
        local colors = profile and PaletteColors(profile, chip.look)
        for index, swatch in ipairs(chip.swatches) do
            swatch:SetShown(colors ~= nil)
            if colors then swatch:SetColorTexture(Suite.RGB(colors[COLOR_KEYS[index]])) end
        end
    end
end

-- actions: chooseLayout(layout), chooseLook(look), keepFrames(), frameSource(source), cooldowns(), previewProfile(layout).
function Gallery.Build(window, page, actions)
    window.layoutCards, window.chooseLayout, window.previewProfile = {}, actions.chooseLayout, actions.previewProfile
    for index, entry in ipairs(Picker.Layouts) do
        local tile = Tile(page, index, entry, actions.chooseLayout)
        window.layoutCards[index], window[entry[1]] = tile, tile
    end
    A.Fill(page, 1, 579, A.WIDTH - 2, 61, "panel2")
    A.Fill(page, 1, 579, A.WIDTH - 2, 1, "borderSoft")
    window.presetTitle = A.Text(page, 20, A.PAD, 589, 190, 26)
    window.presetTitle:SetWordWrap(false)
    window.presetText = A.Text(page, 13, A.PAD, 615, 616, 18, "soft")
    window.presetText:SetWordWrap(false)
    Palettes(window, page, actions.chooseLook)
    window.keepFrames = A.Switch(page, 652, 585, 270, Text("Keep my unit and group frames"), actions.keepFrames)
    window.keepHint = A.Text(page, 12, 652, 613, 270, 16, "muted")
    window.keepHint:SetText(Text("If off, the preset's frames are used."))
    window.cooldowns = A.Switch(page, 946, 585, 270, Text("MSUF cooldowns for your spec"), actions.cooldowns)
    window.cooldownHint = A.Text(page, 12, 946, 613, 270, 16, "muted")
    window.cooldownHint:SetText(Text("If off, Blizzard's cooldown lists are used."))
    -- A setup opened from the dashboard can also start from MSUF's own frames.
    window.frameSources = A.Segments(page, 652, 594, 276,
        { Text("Preset"), Text("Current"), "MSUF" }, function(index)
            actions.frameSource(index == 1 and "preset" or index == 2 and "current" or "default")
        end)
end

-- state: layout, look, keepFrames, defaultFrames, raidEssentials, staged (three frame sources instead of one switch),
-- frames (whether the frames are a choice here at all).
function Gallery.Paint(window, state)
    for _, tile in ipairs(window.layoutCards) do
        local chosen = tile.layout == state.layout
        tile.chosen = chosen
        A.Style(tile, chosen)
        A.Tone(tile.title, chosen and "text" or "soft")
    end
    for _, entry in ipairs(Picker.Layouts) do
        if entry[1] == state.layout then
            window.presetTitle:SetText(Text(entry[2]))
            window.presetText:SetText(Text(entry[3]))
        end
    end
    PaintPalettes(window, state.layout, state.look or "authored")
    local single = state.frames and not state.staged
    window.keepFrames:SetShown(single)
    window.keepHint:SetShown(single)
    A.SetOn(window.keepFrames, state.keepFrames)
    for _, button in ipairs(window.frameSources) do button:SetShown(state.frames and state.staged) end
    A.Choose(window.frameSources, state.keepFrames and 2 or state.defaultFrames and 3 or 1)
    -- WoW Forever has no spec cooldown profiles.
    window.cooldowns:SetShown(not Suite.Client.isForever)
    window.cooldownHint:SetShown(not Suite.Client.isForever)
    A.SetOn(window.cooldowns, state.raidEssentials)
end
