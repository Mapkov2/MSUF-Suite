local _, P = ...
-- The Bags preview in the editor shell's preview column (pattern v2): the
-- shared toolbar (Bags | Bank, Menu/PreviewToolbar.lua) on top, the true sample
-- (BagsPreview.lua) below it and the selection bar's fields under the sample.
-- A click selects the part of what was clicked (a slot's item level text
-- Item level, its count Stack count...), empty space the whole bag window;
-- the part the inspector shows is outlined; a geometry key's "Select in
-- preview" (BagsAdapter.SelectInPreview) switches to the sample that draws it
-- and selects its handle (P.BagsPreviewMeta names handles and keys); a text
-- size's handle is a frame over the drawn text (BagsPreviewFields.TextProxy).
-- Nothing runs per frame: paints follow setting writes (K.Watch), the sample
-- switch and selection changes; BagsPreviewMotion plays the live samples.
local ID = "bags"
-- TOP_PAD: the toolbar's inset, as on every page (left, top and right); MARGIN: the fields' under the sample.
local GAP, MARGIN, TOP_PAD = 4, 12, P.PreviewToolbar.INSET
-- Height kept for the selection bar (three rows) and the footer line.
local FIELDS_RESERVE, FOOTER = 3 * 26, 28
local STONE = "Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\dark_stone.blp"
local VIEWS, NO_VIEWS ={ { id = "bags", label = "Bags" }, { id = "bank", label = "Bank" } }, {}
local Pane = {}
P.BagsPreviewPane = Pane

local function Module() return P.EditorRegistry.Module(ID) end

-- Whether this client has a bank sample (the bank part has settings here).
local function HasBank()
    return #P.SectionRules(ID, "bank", function(rule) return not rule.hidden end) > 0
end

local function SlotRegion(preview, slot, field)
    local details = preview.details[slot]
    local region = slot[field] or details and details[field]
    if not (slot:IsShown() and region and region:IsShown()) then return nil end
    if region.GetText and (region:GetText() or "") == "" then return nil end
    return region
end

-- A slot that draws a detail: the slot clicked last when it does, else the
-- first one (lowest key) of the drawn sample's slots.
local function DetailSlot(preview, field)
    local last = preview.lastSlot
    local region = last and SlotRegion(preview, last, field)
    if region then return last, region end
    local lists = { preview.slots, preview.nativeBackpack and preview.nativeBackpack.slots,
        preview.nativeBank and preview.nativeBank.slots }
    for index = 1, 3 do
        local best, bestKey, bestRegion
        for key, slot in pairs(lists[index] or {}) do
            local found = SlotRegion(preview, slot, field)
            if found and (bestKey == nil or key < bestKey) then best, bestKey, bestRegion = slot, key, found end
        end
        if best then return best, bestRegion end
    end
end

-- The shown entry of a list (its field) with the lowest numeric key in first..last.
local function FirstShown(list, field, first, last)
    local best, bestKey
    for key, entry in pairs(list) do
        local frame = field and type(entry) == "table" and entry[field] or entry
        if type(key) == "number" and key >= (first or 1) and key <= (last or math.huge) and type(frame) == "table"
            and frame.IsShown and frame:IsShown() and (bestKey == nil or key < bestKey) then
            best, bestKey = frame, key
        end
    end
    return best
end

-- The drawn frame of a preview handle (BagsPreviewMeta.handles[id].frame), or
-- nil; a text size's handle is the proxy over that text (hover: the text itself, the proxy stays the selection's).
local function HandleFrame(view, id, hover)
    local handle, preview = P.BagsPreviewMeta.handles[id], view.preview
    if not handle or not preview then return nil end
    local path = handle.frame
    local field = path:match("^slot%.(.+)$")
    if field then
        local slot, region = DetailSlot(preview, field)
        if slot and handle.resize and handle.resize.size and handle.resize.size.text then
            if hover then return region end
            return P.BagsPreviewFields.TextProxy(view, region, handle)
        end
        return slot
    end
    -- "name", "a.b", "list[*]", "list[*].field" or "list[6..9]": a list's first shown entry.
    local base, range, field2 = path:match("^(.-)%[(.-)%]%.?(.*)$")
    local value = preview
    for name in (base or path):gmatch("[^%.]+") do
        value = type(value) == "table" and value[name] or nil
    end
    if type(value) ~= "table" then return nil end
    if value.IsShown then return value:IsShown() and value or nil end
    local first, last = (range or ""):match("^(%d+)%.%.(%d+)$")
    return FirstShown(value, field2 ~= "" and field2 or nil, tonumber(first), tonumber(last))
end

-- The handle of a part with several texts (keystone) that a selection means:
-- the one whose size is key, else the text clicked last (BagsPreview.lua Slot).
local function Preferred(view, handles, key)
    local meta, field = P.BagsPreviewMeta.handles, view.preview and view.preview.lastField
    for _, id in ipairs(handles) do
        local size = meta[id] and meta[id].resize and meta[id].resize.size
        if key and size and size.key == key or not key and id == field then return id end
    end
end

-- The first drawn handle of a part in the current sample (the bank sample's
-- window is the Bank part's handle in every bank view).
local function PartFrame(view, partKey, key, hover)
    if partKey == "bank" and view.selected == "bank" and view.preview then return view.preview.window end
    local part = Module().registry.Part(partKey)
    local preferred = part and Preferred(view, part.handles, key)
    local frame = preferred and HandleFrame(view, preferred, hover)
    if frame then return frame end
    for _, id in ipairs(part and part.handles or {}) do
        local frame = HandleFrame(view, id, hover)
        if frame then return frame end
    end
end

-- A part row under the pointer (BagsAdapter.Hover): the sample's own hover outline (BagsPreview.lua RefreshGuide)
-- on the part's drawn element; leaving clears it and the guide goes back to the selection.
local function Hover(view, partKey, entering)
    local preview = view.preview
    local frame = entering == true and view.frame:IsVisible() and PartFrame(view, partKey, nil, true) or nil
    if entering == true and not (frame and frame:IsVisible()) or preview.hovered == frame then return end
    preview.hovered = frame
    preview.RefreshGuide(preview)
end

local function Outline(view, frame)
    local preview = view.preview
    if not preview then return end
    if view.textProxy and frame ~= view.textProxy then view.textProxy:Hide() end
    preview.clicked = frame
    preview.RefreshGuide(preview)
    if view.grips and not view.resizing then view.grips:Attach(frame) end
end

local function SetSample(view, sample)
    if view.selected == sample then return end
    if view.tabs and sample == "bank" then view.showcase = nil end
    view.selected = sample
    view:View()
    view.toolbar:Refresh()
    if view.refreshPreview then view.refreshPreview() end
    if view.onSample then view.onSample(sample) end
end

local BANK_KEYS = { bankWindowScale = true, bankWindowX = true, bankWindowY = true, bankWindowMoved = true }
-- The Bank tab's parts: only the bank sample shows them.
local BANK_PARTS = { bank = true, bankItems = true, bankTransfer = true }
-- Parts the bank sample draws too (its slots' item level and count use the same sizes).
local ON_BANK = { items = true, search = true, buttons = true, itemLevel = true, itemCount = true }

local function ShowExample(view, mode)
    local marks = mode ~= nil and mode ~= "looks"
    view.animate:SetShown(mode == "looks")
    view.snap:SetShown(mode ~= nil)
    view.showMe:SetShown(marks)
    for _, chip in ipairs(view.chips) do
        chip:SetShown(marks)
        chip:SetActive(chip.mode == mode)
    end
    if view.showcase == mode then return end
    view.showcase = mode
    if view.refreshPreview then view.refreshPreview() end
end

-- Selects a part's handle (and the sample that draws it), shows its exact
-- values in the selection bar and focuses the field of key.
local function Select(view, partKey, key)
    if BANK_PARTS[partKey] or BANK_KEYS[key] then
        if HasBank() then SetSample(view, "bank") end
    elseif view.selected == "bank" and not ON_BANK[partKey] then
        SetSample(view, "bags")
    end
    if view.selectedPart ~= partKey then view:View() end
    view.selectedPart, view.selectedKey = partKey, key
    if view.tabs then
        local part = partKey and Module().registry.Part(partKey)
        local home = part and Module().homes.HomeOf(part)
        local mode
        if not partKey then mode = "looks"
        elseif view.selected == "bags" and home and home.key == "marks" then
            mode = view.showcase and view.showcase ~= "looks" and view.showcase or "bags"
        end
        ShowExample(view, mode)
    end
    Outline(view, PartFrame(view, partKey, key))
    P.BagsPreviewFields.Show(view, partKey, key)
    return true
end

-- A click in the sample: the part of what was clicked (empty canvas: the window).
local function Focus(view, partKey)
    if not Module().registry.Part(partKey) then partKey = "window" end
    Module().nav.SelectPart(partKey)
end

-- The pane follows the column: the sample scales into its width and the
-- height left under the toolbar and above the selection bar (never above
-- its own size, BagsPreview.lua Geometry). The bar's room only grows (the
-- tallest bar seen), so selecting another part never rescales the sample.
local function Fit(view)
    local preview = view.preview
    local width, height = math.floor(view.frame:GetWidth() or 0), math.floor(view.frame:GetHeight() or 0)
    if not preview or width < 100 then return end
    if view.toolbarWidth ~= width then
        view.toolbarWidth = width
        view.toolbar:Refresh()
        view.toolbar:Layout(width - 2 * TOP_PAD)
    end
    local inner = math.max(1, width - 2 * MARGIN)
    local reserve = view.fieldsReserve or FIELDS_RESERVE
    local budget = height > 0 and math.max(1, height - view.top - GAP - reserve - FOOTER - MARGIN) or nil
    if preview.width == inner and preview.maxHeight == budget then return end
    preview.width, preview.maxHeight = inner, budget
    preview.stage:SetSize(width, (budget or 304) + FOOTER)
    preview.stage:SetClipsChildren(true)
    if view.refreshPreview then view.refreshPreview() end
end

-- The sample hangs below the toolbar; the fields sit at the column's bottom.
local function Reflow(view)
    local stage = view.preview and view.preview.stage
    if not stage then return end
    stage:ClearAllPoints()
    stage:SetPoint("TOPLEFT", view.frame, "TOPLEFT", 0, -view.top)
    view.fieldsReserve = math.max(view.fieldsReserve or FIELDS_RESERVE, math.ceil(view.fieldsBar:GetHeight() or 0))
    Fit(view)
end

-- The toolbar (Bags | Bank: the bank view only where this client has a bank sample); the sample moves
-- down by the row's height.
local function BuildBar(view)
    local hasBank = HasBank()
    view.zoom = P.PreviewToolbar.NewZoom(function()
        if view.preview then view.preview.paintedWidth = nil end
        if view.refreshPreview then view.refreshPreview() end
        view.toolbar:Refresh()
    end)
    view.toolbar = P.PreviewToolbar.New(view.frame, {
        actions = view.zoom.actions, hint = view.hint,
        views = view.tabs and NO_VIEWS or VIEWS, view = function() return view.selected end,
        viewShown = function(id) return id == "bags" or hasBank end,
        setView = function(id) SetSample(view, id) end,
        onHeight = function(height)
            view.top = TOP_PAD + (height > 0 and height + P.PreviewToolbar.BELOW or 0)
            Reflow(view)
        end,
    })
    view.toolbar:SetPoint("TOPLEFT", view.frame, "TOPLEFT", TOP_PAD, -TOP_PAD)
end

local function ExampleTools(view)
    local function Button(label, click)
        local button = P.T.Button(view.frame, label, 64, 26, { tab = true, noSearch = true })
        P.HM.SkipHistoryCheckpoint(button)
        P.PreviewCanvas.FitToolbarButton(button)
        button:SetScript("OnClick", function(self) if not P.Combat() then click(self) end end)
        button:Hide()
        return button
    end
    local snap = P.PreviewSnap
    local function Caption() P.SetButtonText(view.snap, P.Tr(snap.Enabled() and "Snap on" or "Snap off")) end
    view.snap = Button("Snap off", function() snap.SetEnabled(not snap.Enabled()) Caption() end)
    view.snap:SetPoint("BOTTOMRIGHT", view.fieldsBar, "TOPRIGHT", 0, 10)
    view.snap:HookScript("OnShow", Caption)
    Caption()
    view.animate = Button("Animate", function() P.BagsPreviewMotion.Replay(view) end)
    P.M.AddTooltip(view.animate, P.Tr("Animate"), P.Tr("Replay the bag opening with your current motion settings."))
    P.M.AddTooltip(view.snap, P.Tr("Snap"), P.Tr("Snap text sizes to their default while resizing or hold Alt to resize freely."))
    view.animate:SetPoint("RIGHT", view.snap, "LEFT", -8, 0)
    view.showMe = P.T.Font(view.frame, "GameFontHighlightSmall", "Show me", P.T.colors.muted)
    view.showMe:SetPoint("BOTTOMLEFT", view.fieldsBar, "TOPLEFT", 0, 16)
    view.showMe:Hide()
    local previous = view.showMe
    view.chips = {}
    for i, example in ipairs({ { "bags", "Bags" }, { "search", "While searching" },
        { "new", "New items" }, { "full", "Full bags" } }) do
        local chip = Button(example[2], function(self) ShowExample(view, self.mode) end)
        chip.mode = example[1]
        chip:SetPoint("LEFT", previous, "RIGHT", 6, 0)
        view.chips[i], previous = chip, chip
    end
end

-- Empty space in the pane selects the whole bag window (pattern v2 item 7).
local function Backdrop(view)
    local button = CreateFrame("Button", nil, view.frame)
    button:SetAllPoints(view.frame)
    button:SetFrameLevel(view.frame:GetFrameLevel())
    P.HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function() Focus(view, "window") end)
    view.backdrop = button
end

-- The shell's preview column (EditorShell.Attach spec.preview). tabs: the page's tabs pick the sample
-- (view:SetSample), so the toolbar has no Bags | Bank switch; view.onSample(sample) hears every change.
function Pane.New(shell, parent, tabs)
    local frame = CreateFrame("Frame", nil, parent)
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    local view = { shell = shell, ctx = shell.ctx, frame = frame, header = frame, width = 560, top = TOP_PAD,
        selected = "bags", tabs = tabs }
    function view:Focus(partKey) Focus(self, partKey) end
    function view:BindCanvas(stage)
        stage:SetScript("OnMouseUp", function(_, key)
            if key == "LeftButton" and not P.Combat() then self:Focus("window") end
        end)
        P.PreviewCanvas.BindView(self.zoom, stage):Button(self.backdrop, true)
    end
    function view:Select(partKey, key) return Select(self, partKey, key) end
    function view:Hover(partKey, entering) Hover(self, partKey, entering) end
    -- A home highlights its handle within the whole sample, even for a single item mark.
    function view:View()
        if self.zoom.hand and self.frame:IsVisible() and not P.Combat() then self.zoom.Reset() end
    end
    function view:SetSample(sample) SetSample(self, sample) end
    function view:Painted()
        if self.selectedPart then Outline(self, PartFrame(self, self.selectedPart, self.selectedKey)) end
        self.toolbar:Refresh()
        P.BagsPreviewMotion.Painted(self)
    end
    function view:Reflow() Reflow(self) end
    -- The stone the samples stand on (as Skinning's looks), so the bag window reads as one box on the page.
    view.stone = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    view.stone:SetAllPoints(frame)
    view.stone:SetTexture(STONE)
    view.stone:SetVertexColor(.65, .65, .65)
    Backdrop(view)
    if tabs then
        view.hint = P.T.Font(frame, "GameFontNormal", "Click a part to change it", P.T.colors.text,
            P.T.EditorRole("editorSection", "body"))
        view.hint:SetPoint("LEFT", frame, "TOPLEFT", TOP_PAD + 4, -TOP_PAD - P.PreviewToolbar.ROW / 2)
    end
    BuildBar(view)
    local fields = CreateFrame("Frame", nil, frame)
    fields:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", MARGIN, MARGIN)
    fields:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -MARGIN, MARGIN)
    fields:SetHeight(1)
    view.fieldsBar = fields
    if tabs then
        ExampleTools(view)
        local box = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        box:SetPoint("TOPLEFT", view.hint, "TOPLEFT", -8, 6)
        box:SetPoint("BOTTOMRIGHT", view.hint, "BOTTOMRIGHT", 8, -6)
        box:SetColorTexture(.04, .06, .07, .94)
        view.hintBox = box
    end
    view.preview = P.BuildBagsMenuPreview(view)
    P.BagsPreviewFields.Grips(view)
    view.motion = P.PreviewMotion.New(frame)
    local function Resize()
        if not frame:IsVisible() or P.Combat() then return end
        if view.toolbarWidth ~= math.floor(frame:GetWidth()) then view.fieldsReserve = nil end
        if view.fieldPart then P.BagsPreviewFields.Show(view, view.fieldPart) end
        Fit(view)
    end
    frame:SetScript("OnSizeChanged", Resize)
    P.BagsAdapter.preview = view
    -- Maximize builds its own copy of the page: the copy that shows is the one the adapter drives.
    frame:HookScript("OnShow", function()
        P.BagsAdapter.preview = view
        Resize()
    end)
    return view
end
