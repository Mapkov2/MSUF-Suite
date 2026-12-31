local _, Suite = ...
-- What the setup pages share - title, dock and the bar with the buttons - and the pages for the UI scale, the
-- review and the end. The other pages have their own files.
local Pages = {}
Suite.InstallerPages = Pages
local Text, A, Picker = Suite.Text, Suite.InstallerAppearance, Suite.InstallerProfiles
local DOCK_LEFT, SIDE_LEFT, SIDE_WIDTH = A.RAIL + A.PAD, 908, 308
Pages.MIN_SCALE, Pages.MAX_SCALE = 0.3, 1.15
Pages.SCALES = { { "Pixel perfect" }, { "Small", 0.6 }, { "Medium", 0.7 }, { "Large", 0.8 } }

local function Percent(scale, exact) return (exact and "%.2f%%" or "%.0f%%"):format(scale * 100) end

------------------------------------------------------------------ shared parts
-- actions: back, close, next and fullScreen.
function Pages.BuildFrame(window, actions)
    local chrome = A.Page(window)
    window.chrome = chrome
    A.Fill(chrome, A.RAIL, A.DOCK, A.STAGE_WIDTH - 1, A.FOOT - A.DOCK, "panel2")
    A.Fill(chrome, A.RAIL, A.DOCK, A.STAGE_WIDTH - 1, 1, "borderSoft")
    A.Fill(chrome, A.RAIL, A.HEAD, 1, A.FOOT - A.HEAD, "borderSoft")
    window.dockTitle = A.Text(chrome, 20, DOCK_LEFT, A.DOCK + 16, 424, 26)
    window.dockTitle:SetWordWrap(false)
    window.dockText = A.Text(chrome, 14, DOCK_LEFT, A.DOCK + 46, 424, 70, "soft")
    window.rail = A.Page(window)
    window.title = A.Text(window.rail, 22, A.PAD, 84, A.CONTENT, 28)
    window.title:SetWordWrap(false)
    window.body = A.Text(window.rail, 13, A.PAD, 114, A.CONTENT, 30, "soft")
    A.Fill(window, 1, A.FOOT, A.WIDTH - 2, 1, "borderSoft")
    window.close = A.Action(window, A.PAD, 652, 200, 36, "", actions.close, "flat")
    window.status = A.Text(window, 13, 236, A.FOOT + 1, 352, A.HEIGHT - A.FOOT - 2, "soft")
    window.status:SetJustifyV("MIDDLE")
    window.next = A.Action(window, 1016, 652, 200, 36, "", actions.next, "primary")
    window.back = A.Action(window, 900, 652, 104, 36, Text("Back"), actions.back)
    window.fullScreen = A.Action(window, 748, 652, 140, 36, Text("Full screen"), actions.fullScreen)
end

function Pages.Status(window, text, danger)
    A.Tone(window.status, danger and "danger" or "soft")
    window.status:SetText(text or "")
end

function Pages.Dock(window, title, text)
    window.dockTitle:SetText(title)
    window.dockText:SetText(text)
end

------------------------------------------------------------------ UI scale
local function ScaleTile(page, index, choose)
    local preset = Pages.SCALES[index]
    local tile = A.Tile(page, A.PAD + ((index - 1) % 2) * 200, 190 + math.floor((index - 1) / 2) * 92, 192, 84,
        function() choose(index, preset[2]) end)
    -- A unit frame as wide as the scale makes it.
    tile.sample = {}
    for part, spec in ipairs({ { "accent", 0, 16 }, { "changed", 17, 4 }, { "muted", 23, 8 } }) do
        local fill = A.Fill(tile, 0, 0, 1, 1, spec[1], "ARTWORK")
        fill.top, fill.height, fill.share = spec[2], spec[3], part == 1 and 1 or part == 2 and .84 or .6
        tile.sample[part] = fill
    end
    tile.name = A.Text(tile, 13, 10, 58, 116, 20, "soft")
    tile.name:SetWordWrap(false)
    tile.name:SetText(Text(preset[1]))
    tile.value = A.Text(tile, 13, 126, 58, 56, 20)
    tile.value:SetJustifyH("RIGHT")
    return tile
end

local function PaintSample(tile, scale)
    for _, fill in ipairs(tile.sample) do
        fill:ClearAllPoints()
        fill:SetPoint("TOPLEFT", tile, "TOPLEFT", 12, -(14 + fill.top * scale * 1.2))
        fill:SetSize(168 * scale * fill.share, math.max(1, fill.height * scale * 1.2))
    end
    tile.value:SetText(Percent(scale))
end

-- actions: toggleScale(), chooseScale(index, scale), dragScale(value, done).
function Pages.BuildScale(window, page, state)
    local function Toggle()
        state.useScale = not state.useScale
        Suite.Installer.Refresh()
    end
    local function Choose(index, scale)
        state.scale, state.scalePreset = scale or 1, index == 1 and "pixel" or "custom"
        Suite.Installer.Refresh()
    end
    window.scaleToggle = A.Switch(page, A.PAD, 148, A.CONTENT, Text("Change the UI scale"), Toggle)
    window.presets = {}
    for index = 1, #Pages.SCALES do window.presets[index] = ScaleTile(page, index, Choose) end
    window.scaleName = A.Text(page, 15, A.PAD, 390, 240, 20)
    window.scaleName:SetText(Text("Fine-tune"))
    window.scaleLabel = A.Text(page, 15, 296, 390, 120, 20)
    window.scaleLabel:SetJustifyH("RIGHT")
    -- While the thumb is held only the number follows; the preview is drawn when it is let go.
    local held = false
    local slider = A.ScaleSlider(page, A.PAD - 8, 414, A.CONTENT + 16, Pages.MIN_SCALE, Pages.MAX_SCALE, 1, function(value)
        if window.scaleQuiet then return end
        -- The second click of a double-click on the page before: the thumb goes back.
        if not A.Answers() then return Suite.Installer.Refresh() end
        state.scale, state.scalePreset = math.floor(value * 100 + .5) / 100, "custom"
        Pages.PaintScaleValue(window, state)
        if not held then Suite.Installer.Refresh() end
    end)
    slider:HookScript("OnMouseDown", function() held = true end)
    slider:HookScript("OnMouseUp", function()
        held = false
        Suite.Installer.Refresh()
    end)
    window.scaleSlider = slider
    window.scaleFacts = {}
    for index, name in ipairs({ "Your screen", "UI scale now" }) do
        local y = 480 + (index - 1) * 36
        A.Fill(page, A.PAD, y, A.CONTENT, 1, "borderSoft")
        A.Text(page, 14, A.PAD, y + 9, 220, 20, "soft"):SetText(Text(name))
        local value = A.Text(page, 14, 244, y + 9, 172, 20)
        value:SetJustifyH("RIGHT")
        window.scaleFacts[index] = value
    end
end

function Pages.ScaleText(state)
    if not state.useScale then return Text("Off") end
    return Percent(state.scale, state.scalePreset == "pixel")
end

function Pages.UpdateScaleText(window, state, index, step, review)
    local text = Pages.ScaleText(state)
    if index then window.steps[index].detail:SetText(text) end
    if review then
        for _, row in ipairs(window.review) do
            if row.target == step and row:IsShown() then row.detail:SetText(text) end
        end
    end
end

function Pages.PaintScaleValue(window, state) window.scaleLabel:SetText(Percent(state.scale, state.scalePreset == "pixel")) end

-- pixel: the scale at which one unit is one pixel of this screen.
function Pages.PaintScale(window, state, pixel)
    A.SetOn(window.scaleToggle, state.useScale)
    for index, tile in ipairs(window.presets) do
        local chosen = state.useScale and (state.scalePreset == "pixel" and index == 1
            or state.scalePreset == "custom" and state.scale == Pages.SCALES[index][2])
        PaintSample(tile, Pages.SCALES[index][2] or pixel)
        A.Style(tile, chosen)
        A.Enable(tile, state.useScale)
        A.Tone(tile.name, chosen and "text" or "soft")
    end
    window.scaleQuiet = true
    window.scaleSlider:SetValue(state.scale)
    window.scaleQuiet = false
    A.Enable(window.scaleSlider, state.useScale)
    window.scaleName:SetAlpha(state.useScale and 1 or .4)
    window.scaleLabel:SetAlpha(state.useScale and 1 or .4)
    Pages.PaintScaleValue(window, state)
    local now = Suite.InstallerPreviewModel.Viewport()
    window.scaleFacts[1]:SetText(("%d x %d"):format(now.physicalWidth, now.physicalHeight))
    window.scaleFacts[2]:SetText(Percent(now.scale))
    if state.useScale then
        return Text("UI scale: %s"):format(Pages.ScaleText(state)),
            Text("It is %s now. Install sets it to %s for the whole interface."):format(Percent(now.scale), Pages.ScaleText(state))
    end
    local preview = window.layoutPreview
    if preview.loading then return Text("UI scale"), "" end
    local target = preview.viewport.scale
    if target ~= now.scale then return Text("UI scale: %s"):format(Percent(target)), "" end
    return Text("The UI scale stays as it is"), Text("Install leaves it at %s. Turn on the switch to choose another size."):format(Percent(now.scale))
end

------------------------------------------------------------------ review
local function ReviewRow(page, index, open)
    local row = A.Tile(page, A.PAD, 146 + (index - 1) * 66, A.CONTENT, 66, function(self) open(self.target, self.options) end, "flat")
    A.Fill(row, 0, 0, A.CONTENT, 1, "borderSoft")
    row.title = A.Text(row, 13, 0, 14, 110, 36, "muted")
    row.detail = A.Text(row, 14, 116, 13, 200, 48)
    row.caption = A.Text(row, 13, 322, 14, 70, 18, "accent")
    row.caption:SetJustifyH("RIGHT")
    row.caption:SetText(Text("Adjust"))
    return row
end

local function ProfileBox(page, y)
    local box = A.Box(page, SIDE_LEFT, y, SIDE_WIDTH, 40)
    box.edge = A.Fill(box, 0, 0, 3, 40, "accent", "ARTWORK")
    box.name = A.Text(box, 14, 14, 0, 170, 40)
    box.name:SetJustifyV("MIDDLE")
    box.name:SetWordWrap(false)
    box.state = A.Text(box, 13, 176, 0, 120, 40, "soft")
    box.state:SetJustifyV("MIDDLE")
    box.state:SetJustifyH("RIGHT")
    return box
end

-- open(page): goes to the step a row belongs to.
function Pages.BuildReview(window, page, open)
    local function Adjust(target, options)
        open(target)
        if options then Suite.InstallerGallery.SetOptions(window, true) end
    end
    window.review = {}
    for index = 1, 6 do window.review[index] = ReviewRow(page, index, Adjust) end
    window.reviewEnd = A.Fill(page, A.PAD, 146, A.CONTENT, 1, "borderSoft")
    window.targets = { ProfileBox(page, A.DOCK + 16), ProfileBox(page, A.DOCK + 64) }
end

-- rows: { title, detail, target page or nil }; plan: name, created and previous of the profile Install writes.
function Pages.PaintReview(window, rows, plan)
    for index, row in ipairs(window.review) do
        local entry = rows[index]
        row:SetShown(entry ~= nil)
        if entry then
            row.title:SetText(entry[1])
            row.detail:SetText(entry[2])
            row.target, row.options = entry[3], entry[4] == true
            row:SetEnabled(entry[3] ~= nil)
            row.caption:SetShown(entry[3] ~= nil)
        end
    end
    window.reviewEnd:ClearAllPoints()
    window.reviewEnd:SetPoint("TOPLEFT", window.pages[6], "TOPLEFT", A.PAD, -(146 + #rows * 66))
    local target, kept = window.targets[1], window.targets[2]
    target.name:SetText(plan.name)
    target.state:SetText(Text(plan.created and "New, in use" or "Suite part replaced"))
    kept:SetShown(plan.created)
    kept.name:SetText(plan.previous)
    kept.state:SetText(Text("Unchanged"))
    kept.edge:SetColorTexture(A.RGB("idle"))
end

------------------------------------------------------------------ the end
function Pages.BuildDone(window, page)
    window.done = {}
    for index = 1, 2 do
        local card = A.Box(page, A.PAD, 146 + (index - 1) * 92, A.CONTENT, 84)
        card.title = A.Text(card, 15, 16, 14, A.CONTENT - 32, 20)
        card.detail = A.Text(card, 13, 16, 38, A.CONTENT - 32, 40, "soft")
        window.done[index] = card
    end
end

-- name: the profile in use now; undo: how to get back, "" when nothing was replaced.
function Pages.PaintDone(window, name, undo)
    window.done[1].title:SetText(Text("Active profile: %s"):format(name))
    window.done[1].detail:SetText(undo)
    window.done[2].title:SetText(Text("Everything can be changed later"))
    window.done[2].detail:SetText(Text("Start Suite Setup again from the Dashboard or with /msufsuite."))
    window.night.title:SetText(Text("Your interface is ready"))
    window.night.text:SetText(Text("Reload the interface to finish."))
    return Text("Suite Setup complete"), Text("One reload is left. It takes a few seconds.")
end

-- The preset a review or a step tab names, with its palette.
function Pages.PresetText(layout, look)
    local name = Text(Picker.LayoutName(layout))
    return look and name .. "\n" .. Picker.LookLabel(look) or name
end
