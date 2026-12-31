local _, Suite = ...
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

-- Four starting points share the same selection and live preview as the complete catalog.
local STARTS = {
    preMidnight = { 1, "Just get started" }, blizzard = { 2, "Familiar WoW layout" },
    cinematic = { 3, "More room to explore" }, wayfarer = { 4, "Classic RPG style" },
}
local HINTS = {
    modernDark = "Class colors", nexus = "Central power bar", centered = "Compact center",
    deck = "Large frames", glow = "Centered portraits", yulu = "Round portraits",
}
local LEFT, WIDTH, TOP = A.PAD, 488, 154
Gallery.PreviewX, Gallery.PreviewY, Gallery.PreviewWidth = 544, TOP, 672

local function Label(parent, size, x, y, width, height, token, text)
    local label = A.Text(parent, size, x, y, width, height, token)
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    if text then label:SetText(Text(text)) end
    return label
end

local function Tile(page, entry, choose)
    local layout = entry[1]
    local start = STARTS[layout]
    local tile = A.Tile(page, LEFT, TOP, WIDTH, 38, function() choose(layout) end)
    tile.layout, tile.start, tile.mark = layout, start or false, false
    tile.title = Label(tile, 15, 16, 0, 226, 38, "soft", entry[2])
    tile.goal = Label(tile, 16, 16, 0, 226, 38, "text", start and start[2] or HINTS[layout])
    if layout == Picker.DefaultLayout then
        tile.mark = Label(tile, 13, WIDTH - 164, 0, 148, 38, "accent", "Recommended")
        tile.mark:SetJustifyH("RIGHT")
    end
    return tile
end

local function Place(label, x, y, width, align)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", label:GetParent(), "TOPLEFT", x, -y)
    label:SetWidth(width)
    label:SetJustifyH(align)
end

local function List(window, all)
    if window.allPresets == all then return end
    window.allPresets = all
    window.showLayouts.caption:SetText(all and Text("Back to suggestions") or Text("View all %d presets"):format(#window.layoutCards))
    for i, tile in ipairs(window.layoutCards) do
        if all or tile.start then
            local top = all and (i - 1) * 41 or (tile.start[1] - 1) * 102
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", window.presetPage, "TOPLEFT", LEFT, -(TOP + top))
            tile:SetHeight(all and 38 or 92)
            Place(tile.title, 16, all and 0 or 43, all and 226 or WIDTH - 32, "LEFT")
            Place(tile.goal, all and 244 or 16, all and 0 or 11, all and 228 or tile.mark and 294 or WIDTH - 32, all and "RIGHT" or "LEFT")
            tile.goal:SetShown(not (all and tile.mark))
            if tile.mark then Place(tile.mark, WIDTH - 164, all and 0 or 11, 148, "RIGHT") end
        end
    end
end

local function Choices(window)
    local options = window.presetExtras:IsShown()
    for _, tile in ipairs(window.layoutCards) do
        tile:SetShown(not options and (window.allPresets or tile.start ~= false))
    end
    window.showLayouts:SetShown(not options)
    window.presetOptions.caption:SetText(Text(options and "Back to presets"
        or window.hasPalettes and "Preset palette & options" or "More options"))
end

local function Confirm(window, ask)
    window.directInstall:SetShown(window.canInstall and not ask)
    window.install:SetShown(window.canInstall and ask)
    window.confirmText:SetShown(window.canInstall and ask)
end

function Gallery.Back(window)
    if not window.presetExtras:IsShown() then return false end
    Gallery.SetOptions(window, false)
    return true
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
        local chip = A.Tile(page, 18 + (index - 1) * 75, 120, 60, 24, function() chooseLook(look ~= "authored" and look or nil) end)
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
    window.paletteName = A.Text(page, 14, 18, 150, WIDTH - 36, 24, "soft")
    window.paletteName:SetJustifyH("LEFT")
    window.paletteName:SetWordWrap(false)
end

local function PaintPalettes(window, layout, look)
    local shown = Picker.HasPaletteChoice(layout)
    window.colorChoice = look
    window.paletteName:SetShown(shown)
    window.paletteName:SetText(Picker.LookLabel(look))
    local profile = shown and window.presetExtras:IsShown() and window.layoutPreview.known[layout] and window.previewProfile(layout) or nil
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

function Gallery.SetOptions(window, shown)
    window.presetExtras:SetShown(shown)
    Confirm(window, false)
    Choices(window)
    if shown and window.hasPalettes then PaintPalettes(window, window.galleryLayout, window.colorChoice) end
end

local function BuildOptions(window, page, actions)
    local box = A.Box(page, LEFT, TOP, WIDTH, 460)
    window.presetExtras = box
    window.presetOptions = A.Action(page, 946, 76, 270, 32, "", function()
        Gallery.SetOptions(window, not box:IsShown())
    end)
    window.cooldowns = A.Switch(box, 18, 19, WIDTH - 36, Text("MSUF cooldowns for your spec"), actions.cooldowns)
    window.cooldownHint = A.Text(box, 13, 18, 49, WIDTH - 36, 36, "muted")
    window.cooldownHint:SetText(Text("If off, Blizzard's cooldown lists are used."))
    Palettes(window, box, actions.chooseLook)
    window.directInstall = A.Action(box, 18, 239, WIDTH - 36, 38, Text("Install now"), function()
        Confirm(window, true)
    end)
    window.confirmText = A.Text(box, 15, 18, 228, WIDTH - 36, 70)
    window.confirmText:SetText(Text("Install this preset now and skip the remaining steps?"))
    window.install = A.Action(box, 18, 302, WIDTH - 36, 40, Text("Install"), function()
        if window.install:IsVisible() and window.canInstall then actions.install(window) end
    end, "primary")
    A.Action(box, 18, 394, WIDTH - 36, 42, Text("Done"), function() Gallery.SetOptions(window, false) end)
    box:Hide()
end

function Gallery.Build(window, page, actions)
    window.layoutCards, window.chooseLayout, window.previewProfile = {}, actions.chooseLayout, actions.previewProfile
    window.presetPage = page
    Label(page, 22, LEFT, 76, WIDTH, 34, "title", "Which layout suits you?")
    window.choiceHint = A.Text(page, 14, LEFT, 111, WIDTH, 40, "soft")
    for index, entry in ipairs(Picker.Layouts) do
        local tile = Tile(page, entry, actions.chooseLayout)
        window.layoutCards[index], window[entry[1]] = tile, tile
    end
    window.showLayouts = A.Action(page, LEFT, 573, WIDTH, 41, "", function()
        List(window, not window.allPresets)
        Choices(window)
    end)
    local x, width = Gallery.PreviewX, Gallery.PreviewWidth
    window.presetTitle = Label(page, 20, x, 76, 390, 32, "title")
    window.presetText = A.Text(page, 14, x, 111, width, 40, "soft")
    window.keepFrames = A.Switch(page, x, 551, width, Text("Keep my unit and group frames"), actions.keepFrames)
    window.keepHint = A.Text(page, 13, x, 583, width, 36, "soft")
    window.frameSources = A.Segments(page, x, 550, width,
        { Text("Preset"), Text("Current"), "MSUF" }, function(index)
            actions.frameSource(index == 1 and "preset" or index == 2 and "current" or "default")
        end)
    BuildOptions(window, page, actions)
end

function Gallery.Reset(window, layout)
    List(window, not STARTS[layout])
    window.presetExtras:Hide()
end

function Gallery.Paint(window, state)
    local layout = state.layout
    if window.galleryLayout ~= layout and not STARTS[layout] then List(window, true) end
    if window.galleryLayout ~= layout or window.shownView ~= state.page then window.presetExtras:Hide() end
    window.galleryLayout, window.canInstall = layout, state.install
    window.hasPalettes = Picker.HasPaletteChoice(layout)
    for i, tile in ipairs(window.layoutCards) do
        local chosen = tile.layout == layout
        if tile.chosen ~= chosen then
            tile.chosen = chosen
            A.Style(tile, chosen)
            A.Tone(tile.title, chosen and "text" or "soft")
        end
        if chosen then
            local entry = Picker.Layouts[i]
            window.presetTitle:SetText(Text(entry[2]))
            window.presetText:SetText(Text(entry[3]))
        end
    end
    window.choiceHint:SetText(Text(layout == Picker.DefaultLayout and "The recommended preset is selected. You can continue."
        or "Preview only. Nothing is saved."))
    -- A cold preview finishes on a later frame. Only offer confirmation for the picture that has arrived.
    A.Enable(window.directInstall, window.layoutPreview.known[layout] == true)
    Confirm(window, false)
    Choices(window)
    PaintPalettes(window, layout, state.look or "authored")
    window.keepFrames:SetShown(state.frames and not state.staged)
    window.keepHint:SetText(Text(state.keepFrames and "With your current MSUF frames"
        or state.defaultFrames and "MSUF Default" or "Use the preset's unit and group frames."))
    A.SetOn(window.keepFrames, state.keepFrames)
    for _, button in ipairs(window.frameSources) do button:SetShown(state.frames and state.staged) end
    A.Choose(window.frameSources, state.keepFrames and 2 or state.defaultFrames and 3 or 1)
    A.SetOn(window.cooldowns, state.raidEssentials)
end
