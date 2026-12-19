local _, P = ...
local Page, S, M, Tr = P.CDMPage, P.S, P.M, P.Tr
local CDM, ID = P.Suite.CDM, Page.ID
local floor, max, min = math.floor, math.max, math.min
local RESET_MIN, RESET_MAX = 130, 280

-- Keep the existing bar chips: besides changing the selection these are
-- drop targets for both the live bars and the spell list.
local function Choices()
    local items = { { value = "all", text = Tr("All bars") } }
    for _, info in ipairs(CDM.SLOTS) do
        if Page.Listed(info.key) then items[#items + 1] = { value = info.key, text = Page.BarName(info.key), translate = false } end
    end
    return items
end
local function Choose(button)
    local ui = Page.ui
    if not P.Combat() then
        P.W.OpenDropdown(button, Choices(), ui.scope, function(slot)
            if slot == "all" then P.HM.Navigate(ui.ShowLooks) else P.HM.Navigate(Page.Select, slot) end
        end)
    end
end

function Page.BuildTabs(head, ui, width)
    ui.strip = CreateFrame("Frame", nil, head)
    ui.strip:SetPoint("TOPLEFT", head, "TOPLEFT", 12, -14)
    ui.strip:SetSize(width - 24, 28)
    ui.chips = {}
    ui.allTab = Page.Button(ui.strip, "All bars", 76, 26, function() P.HM.Navigate(ui.ShowLooks) end)
    P.HM.MarkSegmentChoice(ui.allTab)
    for _, info in ipairs(CDM.SLOTS) do
        local chip = Page.NewTab(ui, info.key)
        ui.chips[info.key], chip.tab = chip, true
    end
    ui.addChip = Page.NewTab(ui, nil)
    ui.addChip.add = true
    ui.choose = Page.Button(ui.strip, "", 146, 26, Choose)
    Page.Chevron(ui.choose)
    ui.choose:SetPoint("TOPLEFT")
    ui.copy = Page.Button(head, "Copy...", 88, 26, function(button) Page.OpenBarMenu(button, Page.selected) end)
    ui.more = Page.Button(head, "More", 72, 26, function(button)
        P.ContextMenu(button, function(_, menu)
            menu:CreateButton(Tr("Specialization"), ui.openSpecialization)
        end)
    end)
    ui.more:SetPoint("TOPRIGHT", head, "TOPRIGHT", -12, -14)
    -- The module switch (Menu/ModuleSwitch.lua) stands at the edge on All bars, More left of it (PaintTabs).
    if P.ModuleSwitch.Has(Page.PAGE) then
        ui.enableSwitch = P.ModuleSwitch.Bind(ui.ctx, head, Page.PAGE,
            P.Meta(Page.PAGE, ID, "enabled", "setting", Page.PREVIEW_SECTION))
        ui.enableSwitch:SetPoint("TOPRIGHT", head, "TOPRIGHT", -12, -13)
    end
    ui.copy:SetPoint("RIGHT", ui.more, "LEFT", -6, 0)
    ui.resetBar = Page.Button(head, "", 130, 26, function()
        if not P.Combat() then Page.AskResetBar(Page.selected) end
    end)
    ui.resetBar:SetPoint("RIGHT", ui.copy, "LEFT", -6, 0)
    P.T.SkinDangerButton(ui.resetBar)
    P.PreviewCanvas.FitToolbarButton(ui.resetBar)
    M.RegisterControlMetadata(ui.choose, P.Meta(Page.PAGE, ID, "editor.selected", "ephemeral", Page.PREVIEW_SECTION), "Bar to edit", "dropdown")
    M.RegisterControlMetadata(ui.copy, P.Meta(Page.PAGE, ID, "editor.actions", "action", Page.PREVIEW_SECTION), "Bar actions", "button")
    M.RegisterControlMetadata(ui.resetBar, P.Meta(Page.PAGE, ID, "editor.reset", "action", Page.PREVIEW_SECTION), "Reset this bar", "button")
    head:HookScript("OnSizeChanged", function() if ui.looks and head:IsVisible() then Page.PaintTabs(ui) end end)
    -- A menu zoom changes the captions' widths: the tabs measure again.
    P.MenuWorkspace.TrackZoomLayout(head, function() if ui.looks and head:IsVisible() then Page.PaintTabs(ui, true) end end)
end

function Page.PaintTabs(ui, remeasure)
    local all = ui.scope == "all"
    local title = all and Tr("All bars") or Page.ShortName(Page.selected)
    if ui.listTitle ~= title then
        local panel = ui.elementPanel
        ui.listTitle = title
        Page.SetRaw(panel.title, title)
        if panel.find then Page.SetRaw(panel.find.hint, Tr("Find in %s"):format(all and title or Page.ShortName(Page.selected))) end
    end
    -- "Reset <bar>" fits its caption (a long name truncates at RESET_MAX); the tabs' room shrinks by what it grew.
    local resetWidth = RESET_MIN
    if not all then
        local caption = Tr("Reset %s"):format(Page.ShortName(Page.selected))
        Page.ButtonText(ui.resetBar, caption)
        resetWidth = min(RESET_MAX, max(RESET_MIN, P.EditorTopBar.TextWidth(caption) + 24))
        ui.resetBar:SetWidth(resetWidth)
    end
    local switch = ui.enableSwitch
    if switch then
        P.W.SetControlShown(switch, all)
        ui.more:ClearAllPoints()
        if all then ui.more:SetPoint("RIGHT", switch.text, "LEFT", -6, 0)
        else ui.more:SetPoint("TOPRIGHT", ui.head, "TOPRIGHT", -12, -14) end
    end
    local headW = ui.head:GetWidth() or 0
    ui.tabsHeadWidth = headW
    local room = all and 208 + (switch and P.ModuleSwitch.Width(Page.PAGE) + 6 or 0) or 304 + resetWidth
    local width = max(120, headW - room)
    local x = Page.PlaceTab(ui, ui.allTab, Tr("All bars"), 0, 0, 9999, remeasure)
    ui.allTab:SetActive(all)
    for _, info in ipairs(CDM.SLOTS) do
        local key, chip = info.key, ui.chips[info.key]
        if Page.Listed(key) then
            x = Page.PlaceTab(ui, chip, Page.ShortName(key), x, 0, 9999, remeasure)
            chip:SetActive(ui.scope == key)
            chip:SetAlpha(Page.IsOn(key) and 1 or .6)
        end
    end
    local free = Page.FreeCustom() ~= nil
    local compact = x + (free and 38 or 0) > width
    ui.allTab:SetShown(not compact)
    for slot, chip in pairs(ui.chips) do chip:SetShown(not compact and Page.Listed(slot)) end
    ui.choose:SetShown(compact)
    if compact then
        Page.ButtonText(ui.choose, all and Tr("All bars") or Page.ShortName(Page.selected))
        ui.choose:SetWidth(min(width - 40, 200))
        x = ui.choose:GetWidth() + 6
    end
    ui.addChip:SetShown(free)
    if free then
        Page.ButtonText(ui.addChip, "+")
        ui.addChip:SetWidth(32)
        ui.addChip:ClearAllPoints()
        ui.addChip:SetPoint("TOPLEFT", ui.strip, "TOPLEFT", x, 0)
    end
    -- The sticky header repositions Menu layout again after a resize.
    ui.copyAnchor = all and ui.more or ui.resetBar
    ui.copy:SetShown(not all)
    ui.resetBar:SetShown(not all)
    if ui.layoutButton then
        ui.layoutButton:ClearAllPoints()
        ui.layoutButton:SetPoint("RIGHT", ui.copyAnchor, "LEFT", -6, 0)
    end
end

local function Release(button)
    if button.rendered and S.CooldownManagerReleasePreview then S.CooldownManagerReleasePreview(button) end
    button.rendered = nil
    button:Hide()
end
function Page.ReleaseOverview(ui)
    for _, button in pairs(ui.overview) do Release(button) end
end
local order = { "buf", "bar", "ess", "uti", "def", "ext", "c1", "c2", "c3", "c4", "c5", "c6" }
local function OverviewBar(ui, slot)
    local button = CreateFrame("Button", nil, ui.overviewGroup)
    button.label = Page.Label(button, "GameFontHighlightSmall")
    button.label:SetPoint("TOP", button, "TOP", 0, 0)
    button.label:SetJustifyH("CENTER")
    button:SetScript("OnClick", function() if not P.Combat() then P.HM.Navigate(Page.Select, slot) end end)
    P.HM.SkipHistoryCheckpoint(button)
    ui.overview[slot] = button
    return button
end
local function Overview(ui, width, height)
    if not ui.overviewGroup then
        ui.overviewGroup = CreateFrame("Frame", nil, ui.canvas)
        ui.overviewGroup:SetPoint("CENTER")
    end
    ui.overviewGroup:SetSize(width, height)
    ui.overviewGroup:SetScale(ui.zoom:Scale(1))
    ui.zoomBar:Refresh()
    local count, large = 0, 0
    for i, slot in ipairs(order) do
        if Page.IsOn(slot) then
            count = count + 1
            if i <= 4 then large = large + 1 end
        end
    end
    local cols = width > 350 and 2 or 1
    local lines = large + math.ceil((count - large) / cols)
    local h = min(94, floor(height / max(1, lines)))
    local top = floor((height - lines * h) / 2)
    local index = 0
    local render = S.CooldownManagerRenderPreview
    for i, slot in ipairs(order) do
        local button = ui.overview[slot]
        if Page.IsOn(slot) then
            button = button or OverviewBar(ui, slot)
            local w = i <= 4 and width or floor(width / cols)
            local row = i <= 4 and index or large + floor((index - large) / cols)
            local x = i <= 4 and 0 or (index - large) % cols * w
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", ui.overviewGroup, "TOPLEFT", x, -top - row * h)
            button:SetSize(w, h)
            button.label:ClearAllPoints()
            button.label:SetPoint("TOP", button, "TOP", 0, 0)
            button.label:SetWidth(w - 8)
            Page.SetRaw(button.label, Page.ShortName(slot))
            button:Show()
            local beside = i <= 4 and w >= 490
            local bar = render and render(button, slot, w - (beside and 188 or 12), max(8, h - (beside and 8 or 22)), Page.TargetContext())
            if bar then
                bar:ClearAllPoints()
                bar:SetPoint("CENTER", button, "CENTER", 0, beside and 0 or -8 / max(.1, bar:GetScale()))
                if beside then
                    button.label:ClearAllPoints()
                    button.label:SetWidth(84)
                    button.label:SetPoint("RIGHT", bar, "LEFT", -8, 0)
                end
                button.rendered = true
            end
            index = index + 1
        elseif button then Release(button) end
    end
end

-- The fields follow the selected part: the Stacks and Cooldown number parts edit their text's X and Y (label: the
-- field bar's name), every other part the bar's.
local BAR_FIELDS = { "size", "x", "y" }
local TEXT_FIELDS = { stacks = { "stackX", "stackY", label = "Stacks" }, number = { "cdX", "cdY", label = "Countdown" } }
local function FieldSuffixes(ui) return TEXT_FIELDS[ui.inspectedKey] or BAR_FIELDS end
-- Size and the text offsets are always editable; the bar's X and Y only while it moves freely.
local function FieldOn(slot, suffix) return suffix ~= "x" and suffix ~= "y" or Page.Movable(slot) end
local function Geometry(ui, width)
    local bar, slot = ui.geometry, Page.selected
    local kind, suffixes = Page.Kind(slot), FieldSuffixes(ui)
    if ui.fieldSlot == slot and ui.fieldWidth == width and ui.fieldKind == kind and ui.fieldSuffixes == suffixes then return ui.fieldHeight end
    local keys = CDM.KEYS[slot]
    local ids = {}
    for _, suffix in ipairs(suffixes) do
        local key = keys[suffix]
        if key and Page.Relevant(slot, suffix) then
            ids[#ids + 1] = key
            if not bar.fields[key] then
                bar:Field(key, P.PreviewFields.Rule(ID, key, {
                    label = Tr(suffix == "size" and "Size" or suffix:sub(-1):upper()),
                    enabled = function()
                        return Page.selected == slot and FieldOn(slot, suffix) and P.RuleEnabled(ID, P.catalog[ID].rules[key])
                    end,
                }))
            end
        end
    end
    ui.fieldSlot, ui.fieldWidth, ui.fieldKind, ui.fieldSuffixes = slot, width, kind, suffixes
    local wide = width >= 650
    ui.resetFields:SetShown(wide)
    ui.fieldLabel:SetShown(wide)
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", ui.previewBody, "BOTTOMLEFT", wide and 106 or 4, 6)
    ui.fieldHeight = bar:ShowFields(ids, wide and width - 192 or width)
    return ui.fieldHeight
end
local function ResetFields()
    if P.Combat() then return end
    local keys = {}
    for _, suffix in ipairs(FieldSuffixes(Page.ui)) do
        if Page.Relevant(Page.selected, suffix) and FieldOn(Page.selected, suffix) then
            local key = Page.Key(suffix)
            if P.RuleEnabled(ID, P.catalog[ID].rules[key]) then keys[#keys + 1] = key end
        end
    end
    if #keys > 0 then P.ResetRules(ID, nil, nil, keys) end
end

function Page.ColumnTools(ui, body)
    ui.overview = {}
    ui.zoom = P.PreviewToolbar.NewZoom(function()
        if ui.live and body:IsVisible() and not P.Combat() then ui.PaintPreview() end
    end)
    local help = "Click an icon for spell options, or drag it to reorder or move it to another bar."
    ui.zoom.actions[#ui.zoom.actions + 1] = { id = "help", label = "?", title = "Bar preview", tip = help,
        run = function(button) Page.ShowTip(button, Tr("Bar preview"), Tr(help)) end }
    ui.zoomBar = P.PreviewToolbar.New(body, { actions = ui.zoom.actions })
    ui.geometry = P.PreviewFields.New(ui.ctx, body, { columns = function(width)
        return width >= 450 and 3 or P.PreviewFields.Columns(width)
    end })
    ui.fieldLabel = Page.Label(ui.geometry, "GameFontHighlight")
    ui.fieldLabel:SetPoint("RIGHT", ui.geometry, "LEFT", -6, 0)
    ui.fieldLabel:SetWidth(94)
    ui.resetFields = Page.Button(ui.geometry, "Reset", 80, 26, ResetFields)
    ui.resetFields:SetPoint("LEFT", ui.geometry, "RIGHT", 6, 0)
    ui.hint = P.T.Font(body, "GameFontHighlight", "", P.T.colors.text, P.T.EditorRole("editorSection"))
    ui.hint:SetJustifyH("LEFT")
    ui.hint:SetWordWrap(false)
    ui.hint:SetPoint("TOPLEFT", body, "TOPLEFT", 8, -12)
    ui.simulate:ClearAllPoints()
    Page.ButtonText(ui.simulate, Tr("Animate"))
    ui.targets = CreateFrame("Frame", nil, body, "BackdropTemplate")
    ui.targets:SetPoint("TOPRIGHT", body, "TOPRIGHT", -6, -38)
    ui.targets:SetSize(ui.width, 162)
    ui.targets:SetFrameLevel(body:GetFrameLevel() + 80)
    ui.targets:EnableMouse(true)
    P.T.ApplyBackdrop(ui.targets, P.T.colors.panel, P.T.colors.border)
    ui.targets:Hide()
    ui.openSpecialization = function()
        if P.Combat() then return end
        if not ui.classPicker then
            ui.width = max(240, min(520, (body:GetWidth() or 0) - 12))
            ui.targets:SetWidth(ui.width)
            Page.BuildTargetPicker(ui, ui.targets)
        end
        ui.targets:SetHeight(Page.PaintTargetPicker(ui))
        ui.targets:SetShown(not ui.targets:IsShown())
    end
end

-- "Show it as": the drawn cooldown bar held in one sample state by the
-- runtime's own paths (S.CooldownManagerPreviewState). Menu state only:
-- nothing is saved and the live bars keep their real state. Animate sits
-- on the canvas beside them; turning it on lets the samples play.
local SHOW_AS = { { "ready", "Ready" }, { "cooldown", "On cooldown" }, { "alert", "Spell alert" }, { "range", "Out of range" } }
local function LayShowAs(ui, room)
    local bar = ui.showAs
    local x, y = math.ceil(bar.caption:GetStringWidth() or 0) + 8, 0
    for _, chip in ipairs(bar.chips) do
        local width = P.MenuWorkspace.TabWidth(chip, 48)
        if x > 0 and x + width > room then x, y = 0, y + 26 end
        chip:SetWidth(width)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
        x = x + width + 4
    end
    -- Animate owns the bottom right corner. Lift the chips if their last row needs that space.
    local lift = x + ui.snap:GetWidth() + 6 + ui.simulate:GetWidth() > room and ui.simulate:GetHeight() + 4 or 0
    bar.room = room
    bar:SetSize(room, y + 22)
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", ui.canvas, "BOTTOMLEFT", 8, 8 + lift)
    bar.inset = 8 + lift + bar:GetHeight()
end
local function ShowAs(ui, state)
    if P.Combat() then return end
    ui.sampleState = state
    if Page.simulating then Page.SetSimulate(false) else ui.PaintPreview() end
end
function Page.BuildShowAs(ui)
    local canvas = ui.canvas
    local bar = CreateFrame("Frame", nil, ui.previewBody)
    bar:SetFrameLevel(canvas:GetFrameLevel() + 40)
    bar:SetSize(1, 22)
    bar.caption = Page.Label(bar, "GameFontDisableSmall", "Show it as", "muted")
    bar.caption:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -5)
    bar.chips = {}
    for i, info in ipairs(SHOW_AS) do
        local chip = Page.Button(bar, info[2], 64, 22, function() ShowAs(ui, info[1]) end)
        P.HM.MarkSegmentChoice(chip)
        chip.state = info[1]
        bar.chips[i] = chip
    end
    ui.showAs, ui.sampleState = bar, "ready"
    ui.simulate:SetFrameLevel(canvas:GetFrameLevel() + 40)
    ui.snap = P.PreviewSnap.Button(ui.previewBody)
    ui.snap:SetFrameLevel(canvas:GetFrameLevel() + 40)
    ui.snap:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -8, 8)
    ui.simulate:SetPoint("RIGHT", ui.snap, "LEFT", -6, 0)
    -- A menu zoom changes the captions' widths: a laid out row measures again.
    P.MenuWorkspace.TrackZoomLayout(bar, function()
        if not bar:IsVisible() or P.Combat() then return end
        local inset = bar.inset
        LayShowAs(ui, max(1, floor(canvas:GetWidth()) - 16))
        if inset ~= bar.inset then ui.PaintPreview() end
    end)
end

-- After each render: the held state (none while Animate plays) and the lit chip.
function Page.PaintShowAs(ui, frame)
    local bar = ui.showAs
    local state = not Page.simulating and ui.sampleState or nil
    if S.CooldownManagerPreviewState then S.CooldownManagerPreviewState(ui.stage, state) end
    local shown = frame ~= nil and ui.scope ~= "all" and Page.Kind(Page.selected) == CDM.KIND.COOLDOWN
    bar:SetShown(shown)
    if not shown then return end
    if bar.state == state then return end
    bar.state = state
    for _, chip in ipairs(bar.chips) do chip:SetActive(chip.state == state) end
end

function Page.PaintColumn(ui)
    local all = ui.scope == "all"
    local bw, bh = ui.previewBody:GetWidth() or 0, ui.previewBody:GetHeight() or 0
    local frame = ui.preview and ui.preview.frame
    local fw, fh = frame and frame:GetWidth() or 0, frame and frame:GetHeight() or 0
    ui.previewW, ui.previewH = bw > 0 and bw or fw, bh > 0 and bh or fh
    ui.canvasW, ui.canvasH = ui.canvas:GetWidth() or 0, ui.canvas:GetHeight() or 0
    local w = max(180, floor(ui.previewW or 0) - 12)
    if ui.targets:IsShown() then Page.PaintTargetPicker(ui) end
    local narrow = w < 580
    ui.hint:SetWidth(narrow and w or w - 300)
    ui.zoomBar:SetPoint("TOPLEFT", ui.previewBody, "TOPLEFT", 6, narrow and -36 or -6)
    Page.SetRaw(ui.hint, Tr(all and "Click a bar to change only that one" or "Click a part to change it"))
    ui.geometry:SetShown(not all)
    local label = FieldSuffixes(ui).label
    if not all then Page.SetRaw(ui.fieldLabel, label and Tr(label) or Page.ShortName(Page.selected)) end
    local footer = all and 0 or Geometry(ui, w)
    local bottom = 40 + footer
    local top = (narrow and 42 or 14) + ui.zoomBar:Layout(w)
    ui.canvasTop, ui.canvasBottom = top, bottom
    ui.canvas:SetPoint("TOPLEFT", ui.previewBody, "TOPLEFT", 6, -top)
    ui.canvas:SetPoint("BOTTOMRIGHT", ui.previewBody, "BOTTOMRIGHT", -6, bottom)
    ui.status:SetWidth(w)
    ui.status:Hide()
    if ui.showingAll ~= all then
        ui.showingAll = all
        if all then
            Page.PaintPreviewIcons(ui, nil, false)
            ui.handle:Hide()
            ui.message:Hide()
            ui.showAs:Hide()
            if S.CooldownManagerReleasePreview then S.CooldownManagerReleasePreview(ui.stage) end
        else
            Page.ReleaseOverview(ui)
        end
    end
    if all then
        Overview(ui, w, max(80, (ui.previewH or 0) - bottom - top))
        ui.simulate:SetEnabled(not Page.ForeignSpec() and S.CooldownManagerSimulate ~= nil and Page.Running())
        ui.simulate:SetActive(Page.simulating == true)
        return true
    end
    -- Measure wrapped rows before the runtime fits the spells.
    ui.bottomInset = 8 + ui.simulate:GetHeight()
    if Page.Kind(Page.selected) == CDM.KIND.COOLDOWN then
        local canvasW = ui.canvas:GetWidth() or 0
        local room = max(1, floor((canvasW > 0 and canvasW or w) - 16))
        if ui.showAs.room ~= room then LayShowAs(ui, room) end
        ui.bottomInset = max(ui.bottomInset, ui.showAs.inset)
    end
    if ui.grid then ui.grid:Refresh() end
end
