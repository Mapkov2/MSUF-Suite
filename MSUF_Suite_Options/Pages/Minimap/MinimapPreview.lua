local _, P = ...
-- MinimapPreviewPaint draws the configured elements. Looks labels them on the same
-- selectable canvas. The editor adds samples, keyboard nudges and exact fields.
local Suite, S, W, M, T, Tr, HM = P.Suite, P.S, P.W, P.M, P.T, P.Tr, P.HM
local ID, PAGE = "minimap", "suite_minimap"
local PREVIEW_SECTION = "suite_minimap_preview"
local HANDLE_COLOR = { 0.30, 0.74, 1.00 }
-- The toolbar's margin; the canvas' least height and the gap above the selection bar and the fields.
local TOOL_INSET, TOOL_TOP, TOOLBAR_ROW, MIN_CANVAS, STACK_GAP = 8, 8, 22, 250, 8
local LAYER_TIP = "Front-to-back order of the selected element."
local SAMPLE_VIEWS = { { id = "default", label = "Default" }, { id = "mouseover", label = "Mouseover" },
    { id = "queued", label = "Queued" } }
local Data = P.MinimapPreviewData
local Native, ZOOM_LAYOUT = Suite.MinimapElements, Suite.MinimapZoomLayout
local TEXTS, ICONS
local ORNAMENT_EDGES = Data.ORNAMENT_EDGES
local Clamp, Tint, SetIcon = Data.Clamp, Data.Tint, Data.SetIcon
local OffsetKeys, PaintElements = Data.OffsetKeys, Data.PaintElements
local Kit, Tools = Suite.PreviewKit, P.MinimapPreviewTools
local Layers, Elements = P.MinimapPreviewLayers, P.MinimapElements

------------------------------------------------------------------ offsets
local function IndividualZoom(key)
    return key == "zoomIn" or key == "zoomOut"
end
local function ReadOffsets(key)
    if IndividualZoom(key) then
        local ix, iy, ox, oy = Native.ZoomOffsets(S.Config(ID), Native.ZoomButtons())
        if key == "zoomIn" then return ix, iy end
        return ox, oy
    end
    local xKey, yKey = OffsetKeys(key)
    if not xKey then return 0, 0 end
    return P.Get(ID, xKey), P.Get(ID, yKey)
end
local function RoundOffset(value, rule)
    local step = rule.step or 1
    return Clamp(math.floor((tonumber(value) or 0) / step + 0.5) * step, rule.min, rule.max)
end
local function WriteOffsets(key, x, y)
    if P.Combat() then return false end
    local xKey, yKey = OffsetKeys(key)
    if not xKey then return false end
    local rules = Suite.SuiteCatalog[ID].rules
    local xRule, yRule = rules[xKey], rules[yKey]
    if not xRule or not yRule then return false end
    local values = {}
    if IndividualZoom(key) then
        local c = S.Config(ID)
        if c.zoomLayout and c.zoomLayout ~= ZOOM_LAYOUT.FREE then
            -- Materialize the aligned pair before editing only one button.
            values.zoomInX, values.zoomInY, values.zoomOutX, values.zoomOutY = Native.ZoomOffsets(c, Native.ZoomButtons())
            values.zoomLayout = ZOOM_LAYOUT.FREE
        end
    end
    values[xKey], values[yKey] = RoundOffset(x, xRule), RoundOffset(y, yRule)
    return P.SetMany(ID, values) ~= false
end

------------------------------------------------------------------ selection and focus
-- The centre guides show while an element is dragged.
local function ShowGuides(ui, shown)
    for _, line in ipairs(ui.guides) do line:SetShown(shown) end
end

local function SetArrowBindings(ui, enabled)
    if M.SetPreviewArrowBindings then M.SetPreviewArrowBindings(ui.body, enabled, ui.arrowBindings) end
end

-- Tells the editor which part the preview selected (nil: the whole
-- minimap); the parts list and the inspector follow (EditorNav.SelectPart).
local function ShowPart(ui, key)
    if ui.syncing then return end
    local partKey = key and P.MinimapAdapter.PartOfHandle(key) or nil
    ui.syncing = true
    P.EditorRegistry.Module(ID).nav.SelectPart(partKey)
    ui.syncing = nil
end

-- Selects a part of the sample (a handle), or an element without one (the
-- style rim, a ring); fromShell: the editor selected it, so it is not told back.
local function SelectElement(ui, handle, key, fromShell, keepGroup)
    if not keepGroup then Tools.ClearGroup(ui) end
    key = handle and handle.previewKey or key
    ui.state.selected = key and { key = key } or nil
    ui.suspendedSelection = nil
    ui.kit:Select(handle)
    if handle and ui.chrome and ui.chrome.ShowPreviewMoveCue then ui.chrome.ShowPreviewMoveCue(ui.body, handle) end
    if not fromShell then ShowPart(ui, key) end
    ui.Paint()
end

-- Escape and the empty canvas: back to the whole minimap.
local function ClearSelection(ui)
    ui.kit:Cancel()
    Tools.ClearGroup(ui)
    ui.suspendedSelection, ui.state.selected = nil, nil
    P.NamePreviewPart(ui.body, P.EditorRegistry.Module(ID), nil)
    ui.kit:Select(nil)
    ShowPart(ui, nil)
    ui.Paint()
end

------------------------------------------------------------------ handles
-- Hover outlines the element; it shows no name tag.
local function HandleEnter(self)
    local ui = self.previewUI
    ui.hovered = self
    if self._hoverFill then self._hoverFill:Show() end
end

local function HandleLeave(self)
    local ui = self.previewUI
    if ui.hovered == self then ui.hovered = nil end
    if self._hoverFill then self._hoverFill:Hide() end
end

local function BindHandle(ui, button, key, label, section)
    button.previewUI = ui
    button.previewKey, button.previewSection = key, section
    button._key, button._label, button._color = key, label, HANDLE_COLOR
    button._previewLayerKey = key == "style" and "map" or key == "drawer" and "addons"
        or (IndividualZoom(key) or key == "zoomGroup") and "zoom" or key
    if key:match("^ornament_") then button._previewLayerKey = "ornament" end
    for _, spec in ipairs(TEXTS) do
        if key == "info" .. spec[1] then
            button._previewLayerKey = spec[1] == "Difficulty" and "difficultyText" or spec[3]
        end
    end
    button:SetScript("OnEnter", HandleEnter)
    button:SetScript("OnLeave", HandleLeave)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(button, P.Meta(PAGE, ID, "preview." .. key, "action", PREVIEW_SECTION), label, "button")
    end
end

-- A movable element is a region of the kit: its offsets are read and written
-- through the minimap settings, and a drag counts in preview units.
local function AddHandle(ui, button, key, follow)
    ui.kit:Add(key, button, function() return ReadOffsets(key) end,
        function(x, y)
            local written = Tools.WriteGroup(ui, button, x, y)
            if written ~= nil then return written end
            return WriteOffsets(key, x, y)
        end,
        { select = false, clicks = { "LeftButtonUp" },
            follow = follow or key == "zoomGroup" and function(_, dx, dy) Data.MoveZoomGroup(ui, dx, dy) end or nil,
            scale = function() return button:GetEffectiveScale() * (ui.art.scale or 1) end })
end

-- A clickable preview element that selects `key` (its part in the inspector).
local function Target(ui, key, label, section, w, h)
    local canvas = ui.canvas
    local button = CreateFrame("Button", nil, canvas)
    button:SetFrameLevel((tonumber((canvas:GetFrameLevel())) or 0) + 5)
    button:SetSize(w, h)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    local hover = button:CreateTexture(nil, "OVERLAY", nil, -1)
    hover:SetAllPoints(button)
    Tint(hover, HANDLE_COLOR[1], HANDLE_COLOR[2], HANDLE_COLOR[3], 0.18)
    hover:Hide()
    button._hoverFill = hover
    BindHandle(ui, button, key, label, section)
    if OffsetKeys(key) then
        AddHandle(ui, button, key)
    else
        -- Not movable (the style rim, the north marker): a kit handle a click selects and outlines.
        ui.kit:Add(key, button, nil, nil, { select = false, clicks = { "LeftButtonUp" } })
    end
    return button
end

------------------------------------------------------------------ zoom
local MIN_ZOOM = 0.01
local function MeasureCanvas(ui)
    ui.fitWidth, ui.fitHeight = ui.canvas:GetWidth(), ui.canvas:GetHeight()
end
local function FitZoom(ui, config)
    if not ui.fitWidth then MeasureCanvas(ui) end
    if ui.looks then return P.MinimapLooks.Fit(ui, config) end
    local room = math.max(math.min(ui.width - 160, MIN_CANVAS), math.min(ui.fitWidth * 0.62, ui.fitHeight * 0.78))
    return Clamp(ui.art:FitZoom(ui, config, room, ui.fitWidth - STACK_GAP, ui.fitHeight - STACK_GAP), MIN_ZOOM, 2.5)
end

-- Every zoom ends a part's zoom (P.PreviewToolbar.FocusPart): Fit centres the map again; a zoom set by hand (a step,
-- 1:1) keeps the view where it is and stays until Fit, so a part picked meanwhile leaves it alone.
local function SetZoom(ui, zoom, byHand)
    local state = ui.state
    local limit = (ui.looks or state.selected and state.selected.key == "map") and 5 or 2.5
    state.zoom, state.part, state.hand = Clamp(zoom or state.zoom, MIN_ZOOM, limit), nil, byHand
    -- FocusPart sets its part key only after Set has painted the requested zoom.
    state.autoFit = zoom == nil
    if not byHand then ui.art:Pan(0, 0) end
    ui.Paint()
end

-- ui.state is the Minimap's view for P.PreviewToolbar.FocusPart: the stage pans (MinimapPreviewArt Art:Pan).
local function NewState(ui)
    local state = { selected = nil, zoom = 1, autoFit = true, canvas = ui.canvas }
    function state.Fit() return FitZoom(ui, S.Config(ID)) end
    function state.Current() return state.zoom end
    function state.Set(zoom) SetZoom(ui, zoom) end
    function ui.Fit() MeasureCanvas(ui) SetZoom(ui) end
    function state.Pan(x, y) ui.art:Pan(x, y) end
    return state
end

------------------------------------------------------------------ build steps
-- The preview column: the toolbar on top (ui.top: the room it takes), then the canvas over the selection
-- bar and the fields.
local function BuildCanvas(ui, parent)
    local section = CreateFrame("Frame", nil, parent)
    ui.section = section
    ui.top = TOOL_TOP + TOOLBAR_ROW + P.PreviewToolbar.BELOW
    ui.width = math.max(300, math.floor(parent:GetWidth() or 0) - 680)
    ui.fullWidth = ui.width

    local body = CreateFrame("Frame", nil, section)
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 0, -ui.top)
    body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", 0, 0)
    body:SetClipsChildren(true)
    body.previewUI = ui
    ui.body = body

    local canvas = CreateFrame("Frame", nil, body)
    canvas:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    canvas:SetSize(ui.width, MIN_CANVAS)
    canvas:SetClipsChildren(true)
    local background = canvas:CreateTexture(nil, "BACKGROUND", nil, -8)
    background:SetAllPoints(canvas)
    Tint(background, 0.07, 0.09, 0.12, 0.97)
    ui.chrome = M.PreviewHelpers
    if ui.chrome and ui.chrome.ApplyPreviewChrome then ui.chrome.ApplyPreviewChrome(canvas, "canvas", T) end
    -- The empty canvas selects the whole minimap.
    canvas:EnableMouse(true)
    canvas:SetScript("OnMouseUp", function(_, mouse)
        if mouse == "LeftButton" and not P.Combat() then ClearSelection(ui) end
    end)
    ui.canvas = canvas
    ui.art = P.CreateMinimapPreviewArt(canvas)
    ui.map = ui.art.map
end

-- The host's arrow handler (rekey) takes every key once the kit has it, so Escape
-- is answered before it, and only while something is selected: the menu still
-- closes on it otherwise. A part's zoom goes first: Escape returns to Fit, the selection stays (8.0's editors).
local function EscapeFirst(ui)
    local opts = ui.kit.opts
    local keydown = opts.keydown
    if not keydown then return end
    opts.keydown = function(frame, key)
        if key ~= "ESCAPE" or not (ui.body._selectedHandle or ui.shell.inspectedKey) then return keydown(frame, key) end
        opts.escape()
        frame:SetPropagateKeyboardInput(false)
        return true
    end
    P.PreviewToolbar.EscapeFits(opts, ui.state)
end

local function OverlapGroup(handle)
    local key = handle._key
    if not key then return handle end
    if key:match("^ornament") then return "ornament" end
    if key == "infoWeatherIcon" then return "infoWeather" end
    return key
end

local function BindKeyboardVisibility(ui, body, chrome)
    body:SetScript("OnHide", function(self)
        ui.kit:Cancel()
        Tools.ClearGroup(ui)
        SetArrowBindings(ui, false)
        if chrome and chrome.ReleaseKeyboardCapture then
            chrome.ReleaseKeyboardCapture(self)
        else
            self:SetPropagateKeyboardInput(true)
        end
        local selected = self._selectedHandle
        if selected then selected:EnableKeyboard(false) end
    end)
    body:SetScript("OnShow", function(self)
        local selected = self._selectedHandle
        if selected and selected:IsShown() and not P.Combat() then
            selected:EnableKeyboard(true)
            SetArrowBindings(ui, true)
            if chrome and chrome.FocusKeyboardTarget then
                chrome.FocusKeyboardTarget(self, selected, false, { selectedField = "_selectedHandle" })
            end
        end
    end)
end

-- The kit host and its handle controller, then the body's hide and show: the
-- selection survives them, only the keyboard follows.
local function BuildKeyboard(ui)
    local body, chrome = ui.body, ui.chrome
    ui.host = Kit.NewHost(nil, { frame = body, paint = ui.Paint })
    ui.arrowBindings = {
        ownerName = "MSUF_SuiteMinimapPreview_NudgeOwner",
        activeName = "MSUF_SuiteMinimapPreview_ActiveNudgeBox",
        buttonPrefix = "MSUF_SuiteMinimapPreview_Nudge",
        onClick = function(_, dx, dy) return ui.kit:Arrow(dx, dy) end,
    }
    local function Pick(handle)
        if IsShiftKeyDown() and Tools.Toggle(ui, handle) then return end
        SelectElement(ui, handle)
    end
    ui.kit = P.PreviewInteraction.Handles(ui.host, {
        owner = body, threshold = 2, keep = true, rekey = true, bindings = ui.arrowBindings,
        escape = function() ClearSelection(ui) end,
        overlap = {
            label = function(handle) return handle._label end,
            groupKey = OverlapGroup,
            select = Pick,
            hover = function(handle, entering)
                if entering then HandleEnter(handle) else HandleLeave(handle) end
                P.PreviewInteraction.Outline(handle, (entering or body._selectedHandle == handle or ui.group and ui.group[handle]) and handle:IsShown())
            end,
        },
        tip = function(handle, entering)
            if entering then HandleEnter(handle) else HandleLeave(handle) end
        end,
        click = function(handle, _, moved)
            if not moved then Pick(handle) end
        end,
        drag = function(handle, phase, moved, pending)
            if phase == "press" then Tools.BeginGroup(ui, handle) end
            if phase == "start" then ShowGuides(ui, true) elseif phase ~= "press" then ShowGuides(ui, false) end
            -- The map is drawn at the stage's center (the canvas center, panned by a part's zoom) whatever its stored position.
            if handle == ui.map and (phase == "done" or phase == "cancel") then
                handle:ClearAllPoints()
                handle:SetPoint("CENTER", handle:GetParent(), "CENTER", 0, 0)
            end
            -- After the write and the moved note: the cue it shows reads that note.
            if phase == "done" or phase == "cancel" then Tools.EndGroup(ui) end
            if phase == "done" and (moved or not pending and not IsShiftKeyDown()) then
                local member = moved and ui.group and Tools.CanGroup(ui, handle)
                SelectElement(ui, handle, nil, false, member and ui.group[member])
            end
        end,
        select = function(handle)
            if handle then ui.suspendedSelection = nil end
            for _, target in ipairs(ui.handles) do
                P.PreviewInteraction.Outline(target, target == handle or ui.group and ui.group[target] or false)
            end
            if M.PreviewSelectionBar and M.PreviewSelectionBar.Refresh then M.PreviewSelectionBar.Refresh(body) end
        end,
    })
    EscapeFirst(ui)
    ui.handles, body._handleList = ui.kit.list, ui.kit.list
    BindKeyboardVisibility(ui, body, chrome)
end

-- The map itself, the thin rim target below it and the four artwork edges.
local function BuildMapTargets(ui)
    local map = ui.map
    BindHandle(ui, map, "map", "Minimap", "layout")
    AddHandle(ui, map, "map")

    -- Selectable map and border use separate hit areas; texts and icons sit above them.
    ui.style = Target(ui, "style", "Shape, border and shadow", "shape", 1, 8)
    ui.style:SetPoint("TOP", map, "BOTTOM")

    -- Four narrow hit areas follow the visible rim. The centre stays clickable
    -- as the map, while any edge opens the artwork controls directly.
    ui.ornamentEdges = {}
    for index, point in ipairs(ORNAMENT_EDGES) do
        local key = index == 1 and "ornament" or ("ornament_" .. point:lower())
        local edge = Target(ui, key, "Decorative border", "style_art", index == 1 and 1 or 16, 16)
        edge:SetPoint("CENTER", map, point)
        ui.ornamentEdges[index] = edge
    end
end

local function BuildTextTargets(ui)
    local canvasLevel = tonumber((ui.canvas:GetFrameLevel())) or 0
    ui.textItems = {}
    for _, spec in ipairs(TEXTS) do
        local name = spec[1]
        local key = "info" .. name
        local button = Target(ui, key, name, "info_" .. name:lower(), 100, 20)
        local box = button:CreateTexture(nil, "BACKGROUND")
        box:SetPoint("CENTER", button, "CENTER")
        box:SetSize(100, 19)
        local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetWordWrap(false)
        label:SetJustifyV("MIDDLE")
        -- The location field can be 220px wide while its visible zone name is
        -- only a few glyphs. Keep its click target on the rendered text so it
        -- cannot steal FPS/latency clicks, or be stolen by their wide fields.
        if name == "Location" then button:SetFrameLevel(canvasLevel + 7) end
        local icon = name == "Weather" and button:CreateTexture(nil, "ARTWORK") or nil
        local invite, clockSecond
        if name == "Clock" then
            clockSecond = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            clockSecond:SetWordWrap(false)
            clockSecond:SetJustifyV("MIDDLE")
            clockSecond:Hide()
            invite = button:CreateTexture(nil, "ARTWORK")
            invite:SetTexture("Interface\\Calendar\\EventNotification")
            invite:SetTexCoord(0.03125, 0.6484375, 0.03125, 0.8671875)
            invite:Hide()
        end
        ui.textItems[#ui.textItems + 1] = {
            spec = spec, button = button, box = box, label = label, icon = icon, invite = invite, clockSecond = clockSecond,
        }
    end
end

-- A simple open book for the "Simple book" landing icon.
local function AddBook(button)
    local book = {}
    for index = 1, 3 do book[index] = button:CreateTexture(nil, "OVERLAY") end
    book[1]:SetPoint("RIGHT", button, "CENTER", -1, 0)
    book[2]:SetPoint("LEFT", button, "CENTER", 1, 0)
    book[3]:SetPoint("CENTER", button, "CENTER")
    book[1]:SetSize(7, 13)
    book[2]:SetSize(7, 13)
    book[3]:SetSize(2, 15)
    Tint(book[1], 0.91, 0.81, 0.56, 1)
    Tint(book[2], 0.98, 0.92, 0.74, 1)
    Tint(book[3], 0.35, 0.28, 0.18, 1)
    button.previewBook = book
end

local function IconTarget(ui, spec)
    local key = spec[1]
    local button = Target(ui, key, spec[2], spec[3], 24, 24)
    local icon = button:CreateTexture(nil, "ARTWORK")
    button.previewIcon = icon
    local backdrop
    if key == "drawer" then
        icon:SetAllPoints(button)
        button.previewDrawerArt = {}
    else
        backdrop = button:CreateTexture(nil, "BACKGROUND")
        backdrop:SetAllPoints(button)
        Tint(backdrop, 0.025, 0.035, 0.045, 0.8)
        icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
        SetIcon(icon, spec[6], spec[7])
    end
    if key == "folio" then
        AddBook(button)
    elseif key == "difficulty" then
        button.previewNative = {
            background = button:CreateTexture(nil, "BACKGROUND"),
            border = button:CreateTexture(nil, "BORDER"),
            emblem = button:CreateTexture(nil, "ARTWORK"),
            glyph = button:CreateTexture(nil, "OVERLAY"),
            text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"),
        }
    end
    if (spec[3] == "elements" or key == "folio") and key ~= "difficulty" then
        button.previewNative = {
            add = button:CreateTexture(nil, "OVERLAY"),
            border = button:CreateTexture(nil, "OVERLAY"),
        }
        button.previewNative.add:SetBlendMode("ADD")
    end
    if key == "compartment" then
        button.previewNative.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    end
    if key == "externalEvent" then
        local mask = button:CreateMaskTexture(nil, "ARTWORK")
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetPoint("CENTER", button, "CENTER")
        icon:AddMaskTexture(mask)
        button.previewIconMask = mask
    end
    return { spec = spec, button = button, backdrop = backdrop }
end

local function BuildIconTargets(ui)
    ui.iconItems = {}
    for _, spec in ipairs(ICONS) do
        ui.iconItems[#ui.iconItems + 1] = IconTarget(ui, spec)
    end
    ui.zoomItems = {}
    for index, spec in ipairs({ { "zoomIn", "Zoom in" }, { "zoomOut", "Zoom out" } }) do
        local button = Target(ui, spec[1], spec[2], "behavior", 20, 20)
        button.previewIcon = button:CreateTexture(nil, "ARTWORK")
        if index == 1 then
            local back = button:CreateTexture(nil, "BACKGROUND")
            back:SetAllPoints(button)
            Tint(back, 0.035, 0.05, 0.065, 0.9)
            button.previewBackdrop = back
            button.previewSign = T.Font(button, "GameFontHighlightSmall", "+", T.colors.text)
            button.previewSign:SetPoint("CENTER", button, "CENTER")
        else
            button.previewZoomOutGlyph = Suite.MinimapStyle.CreateZoomOutGlyph(button)
        end
        ui.zoomItems[#ui.zoomItems + 1] = button
    end
    ui.zoomGroup = Target(ui, "zoomGroup", "Zoom buttons", "behavior", 14, 14)
    Data.StyleZoomGroupGrip(ui.zoomGroup)
    ui.compass = Target(ui, "compass", "Compass and rotation", "behavior", 17, 17)
    ui.compass:SetPoint("TOP", ui.map, "TOP", 0, -2)
    local north = T.Font(ui.compass, "GameFontHighlightSmall", "N", T.colors.text)
    north:SetPoint("CENTER", ui.compass, "CENTER")
end

-- The centre guides that show while an element is dragged.
local function BuildGuides(ui)
    local canvas, map = ui.canvas, ui.map
    ui.guides = {}
    for i = 1, 2 do
        local line = canvas:CreateTexture(nil, "OVERLAY")
        Tint(line, 0.65, 0.78, 0.87, 0.2)
        line:SetPoint("CENTER", map, "CENTER")
        line:Hide()
        ui.guides[i] = line
    end
    ui.guides[1]:SetSize(1, 300)
    ui.guides[2]:SetSize(500, 1)
end

local function BuildSelectionBar(ui)
    local body = ui.body
    ui.selection = M.PreviewSelectionBar.Create(body, {
        Tr = Tr,
        Theme = function() return T end,
        HandleList = function() return ui.handles end,
        HandleLabel = function(handle) return handle._label end,
        IsPlaced = function(handle) return handle.IsShown and handle:IsShown() or false end,
        -- An element without offsets (a ring, the style rim, the north marker) has no X/Y.
        IsMovable = function(_, handle) return OffsetKeys(handle._key) ~= nil end,
        ReadOffsets = function(_, handle) return ReadOffsets(handle._key) end,
        WriteOffsets = function(_, handle, x, y) return WriteOffsets(handle._key, x, y) end,
        NudgeDelta = function(_, dx, dy) return ui.kit:Nudge(dx, dy) end,
        ResetOffsets = function(_, handle)
            local xKey, yKey = OffsetKeys(handle._key)
            if not xKey then return false end
            local rules = Suite.SuiteCatalog[ID].rules
            return WriteOffsets(handle._key, rules[xKey].default, rules[yKey].default)
        end,
        OpenSettings = function(_, handle)
            local partKey = handle and P.MinimapAdapter.PartOfHandle(handle.previewKey)
            -- Asked in the preview: the view stays where it is (no zoom onto the part).
            if partKey then P.EditorRegistry.Module(ID).nav.SelectPart(partKey, { tab = "all", show = false }) end
        end,
        SelectHandle = function(_, handle)
            if not handle then return false end
            SelectElement(ui, handle)
            return true
        end,
        UpdateHint = function() end,
    })
    ui.groupHelp = T.Font(body, "GameFontHighlightSmall",
        Tr("Shift-click to select multiple elements, then drag them together."), T.colors.text)
    ui.groupHelp:SetPoint("TOPLEFT", body, "TOPLEFT", 5, 0)
    ui.groupHelp:SetPoint("TOPRIGHT", body, "TOPRIGHT", -5, 0)
    ui.groupHelp:SetJustifyH("CENTER")
    P.PreviewInteraction.DropOpenSettings(ui.selection, body, "Reset position")
    M.PreviewSelectionBar.SetShown(body, true)
end

-- The column's content height; a window too short for it scrolls the column (EditorShell.PreviewHeight).
local function ReportHeight(ui)
    local fields = ui.fieldsHeight or 0
    P.EditorShell.PreviewHeight(ui.shell, math.ceil(ui.top + ui.helpHeight + MIN_CANVAS + STACK_GAP + (ui.selection:GetHeight() or 0)
        + (fields > 0 and fields + STACK_GAP or 0) + 4))
end

-- The stack from the column's bottom up: the fields, the selection bar, the canvas (which fills the rest);
-- the body hangs under the toolbar.
local function Place(ui)
    local body, section, canvas = ui.body, ui.section, ui.canvas
    local width = math.floor(body:GetWidth() or 0)
    if width >= 260 then ui.width = width end
    local sectionWidth = math.floor(section:GetWidth() or 0)
    if sectionWidth > 0 and ui.toolbarWidth ~= sectionWidth then
        ui.toolbarWidth = sectionWidth
        ui.toolbar:Refresh()
        ui.toolbar:Layout(sectionWidth - 2 * TOOL_INSET)
    end
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 0, -ui.top)
    body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", 0, 0)
    local fields = ui.fieldsHeight or 0
    ui.fields:ClearAllPoints()
    ui.fields:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 4)
    P.PreviewInteraction.LayoutSelectionBar(ui.selection, width)
    local lift = 4 + (fields > 0 and fields + STACK_GAP or 0)
    ui.selection:ClearAllPoints()
    ui.selection:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, lift)
    ui.selection:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, lift)
    ui.helpHeight = math.max(14, (ui.looks and ui.lookHint or ui.groupHelp):GetStringHeight()) + 5
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -ui.helpHeight)
    if ui.looks then
        canvas:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT")
    else
        canvas:SetPoint("BOTTOMRIGHT", ui.selection, "TOPRIGHT", 0, 8)
    end
    ReportHeight(ui)
end

-- The shared preview toolbar (Menu/PreviewToolbar.lua): the samples as views (each only while it has
-- something to show), the layer icon while the selected element has a layer, the zoom tools.
local function BuildToolbar(ui)
    local actions = { { id = "layer", icon = "layer", tip = LAYER_TIP, shown = function() return not ui.looks and P.MinimapPreviewTools.HasLayer(ui) end,
        layer = function() return P.MinimapPreviewTools.LayerOptions(ui) end } }
    for _, action in ipairs(P.PreviewToolbar.ZoomActions({
        fit = ui.Fit,
        step = function(direction) SetZoom(ui, ui.state.zoom + direction * 0.1, true) end,
        one = function() SetZoom(ui, 1, true) end,
        percent = function() return ("%d%%"):format(math.floor(ui.state.zoom * 100 + 0.5)) end,
    })) do
        actions[#actions + 1] = action
    end
    ui.toolbar = P.PreviewToolbar.New(ui.section, {
        views = SAMPLE_VIEWS, view = function() return ui.sample end,
        viewShown = function(id) return not ui.looks and P.MinimapPreviewExtras.SampleShown(ui, id) end,
        setView = function(id) P.MinimapPreviewExtras.SetSample(ui, id) end,
        actions = actions,
        onHeight = function(height)
            ui.top = TOOL_TOP + (height > 0 and height + P.PreviewToolbar.BELOW or 0)
            Place(ui)
        end,
    })
    ui.toolbar:SetPoint("TOPLEFT", ui.section, "TOPLEFT", TOOL_INSET, -TOOL_TOP)
end

-- An initially hidden part can come back as a different element (calendar icon or date).
-- Remember the part until its visible handle can take over the preview fields.
local function KeepSelection(ui)
    local selected = ui.body._selectedHandle
    local adapter = P.MinimapAdapter
    if selected then
        if selected:IsShown() then return end
        ui.suspendedSelection = selected
        ui.kit:Select(nil)
        P.NamePreviewPart(ui.body, P.EditorRegistry.Module(ID), ui.shell.inspectedKey)
    end
    local pending = ui.suspendedSelection
    if not pending then return end
    -- A list pick starts with just a part key. Prefer the original handle on re-enable.
    local handle = type(pending) ~= "string" and pending
    local key = handle and adapter.PartOfHandle(handle.previewKey) or pending
    if key ~= ui.shell.inspectedKey then
        ui.suspendedSelection = nil
        return
    end
    if not handle or not handle:IsShown() then
        if handle and not OffsetKeys(handle.previewKey) then return end
        handle = adapter.HandleFor(ui, key)
    end
    if handle and not P.Combat() then
        ui.state.selected = { key = handle.previewKey }
        ui.kit:Select(handle)
    end
end

local function PaintSample(ui, config)
    local base = ui.state.zoom
    ui.art:Paint(config, base, ui.layerShown, ui.sample == "mouseover")
    ui.style:SetWidth(ui.art.width + (config.borderSize or 0) * base * 2)
    PaintElements(ui, config)
    P.MinimapPreviewExtras.Paint(ui, config)
end

local function Paint(ui)
    if not ui.body:IsVisible() or P.Combat() or ui.kit.drag or ui.resizing then return end
    local selected = ui.body._selectedHandle
    if selected then P.PreviewInteraction.Outline(selected, selected:IsShown()) end
    -- A sample whose element went away gives way to the default one.
    if not P.MinimapPreviewExtras.SampleShown(ui, ui.sample) then ui.sample = "default" end
    local config = S.Config(ID)
    if ui.state.autoFit then ui.state.zoom = FitZoom(ui, config) end
    PaintSample(ui, config)
    Tools.CheckGroup(ui)
    KeepSelection(ui)
    M.PreviewSelectionBar.Refresh(ui.body)
    if ui.tools then ui.tools:Refresh() end
    if ui.looks then ui.fields:Hide() end
    if ui.toolbar then ui.toolbar:Refresh() end
end

-- Refresh once after native handlers have processed an event. Only the
-- visible canvas subscribes, so the preview adds no work during gameplay.
-- The zone events and WEATHER_CHANGED are the day/night sky's weather events
-- (MSUF_Suite_Minimap/DielSky.lua).
local PREVIEW_EVENTS = {
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
    "UPDATE_PENDING_MAIL", "CALENDAR_UPDATE_PENDING_INVITES", "CRAFTINGORDERS_UPDATE_PERSONAL_ORDER_COUNTS",
    "LFG_UPDATE", "LFG_QUEUE_STATUS_UPDATE", "PLAYER_DIFFICULTY_CHANGED", "UPDATE_INSTANCE_INFO",
    "PLAYER_SPECIALIZATION_CHANGED", "MINIMAP_UPDATE_TRACKING", "MINIMAP_UPDATE_ZOOM", "CVAR_UPDATE", "WEATHER_CHANGED",
}
local TERRAIN_EVENTS = { PLAYER_ENTERING_WORLD = true, ZONE_CHANGED = true, ZONE_CHANGED_INDOORS = true, ZONE_CHANGED_NEW_AREA = true }

local function WatchRuntime(ui)
    local events = CreateFrame("Frame", nil, ui.body)
    local queued, terrainDirty = false, false
    local listener
    local function Flush()
        queued = false
        if P.RefreshMinimapPreview ~= ui.Paint or not events:IsVisible() then return end
        if terrainDirty then ui.art:RefreshTerrain() end
        terrainDirty = false
        if S.SetMinimapPreviewListener then S.SetMinimapPreviewListener(listener) end
        ui.host:Paint()
    end
    local function Request(_, event, name)
        if event == "CVAR_UPDATE" and name ~= "rotateMinimap" then return end
        if event and TERRAIN_EVENTS[event] then terrainDirty = true end
        if queued then return end
        queued = true
        C_Timer.After(0, Flush)
    end
    listener = function(key)
        if not ui.body:IsVisible() or ui.kit.drag or ui.resizing then return end
        if key then
            for _, item in ipairs(ui.textItems) do
                if item.spec[1] == key then
                    Data.PaintText(ui, S.Config(ID), item)
                    break
                end
            end
        else
            Request()
        end
    end
    local function Activate()
        MeasureCanvas(ui)
        for _, event in ipairs(PREVIEW_EVENTS) do
            if Suite.Client.SupportsEvent(event) then events:RegisterEvent(event) end
        end
        P.RefreshMinimapPreview = ui.Paint
        if S.SetMinimapPreviewListener then S.SetMinimapPreviewListener(listener) end
        ui.art:RefreshTerrain()
        ui.Paint()
    end
    events:SetScript("OnShow", Activate)
    events:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        if P.RefreshMinimapPreview ~= ui.Paint then return end
        P.RefreshMinimapPreview = nil
        if S.SetMinimapPreviewListener then S.SetMinimapPreviewListener(nil) end
    end)
    events:SetScript("OnEvent", Request)
    if events:IsVisible() then Activate() end
end

------------------------------------------------------------------ the preview column
-- The minimap preview in the editor's right column (MinimapAdapter selects
-- in it): a static canvas with selectable, draggable elements whose offsets
-- write the minimap settings. Returns { frame } for the shell.
function P.BuildMinimapPreview(ctx, parent, shell)
    TEXTS, ICONS = Data.Texts(), Data.Icons()
    Layers.Index()
    local ui = { ctx = ctx, shell = shell }
    BuildCanvas(ui, parent)
    ctx.minimapPreview, shell.minimapPreview = ui, ui
    ui.state = NewState(ui)
    -- layerShown[key]: the element is drawn; layerWanted[key]: the live minimap shows it now.
    ui.layerShown, ui.layerWanted = {}, {}
    -- An element the settings put on the minimap is drawn in full, also where the
    -- live minimap hides it for now (a mouseover button, mail without mail), so it
    -- stays visible and movable; an element that is off is never drawn.
    ui.ActiveLayer = function(key) return Elements.Active(nil, key) end
    ui.ShowLayer = function(key, wanted)
        ui.layerWanted[key] = wanted == true
        local shown = wanted == true or ui.ActiveLayer(key) == true
        ui.layerShown[key] = shown
        return shown
    end
    ui.SelectElement = function(handle, key, fromShell, keep) SelectElement(ui, handle, key, fromShell, keep) end
    ui.ClearSelection = function() ClearSelection(ui) end
    -- MinimapAdapter.Focus: key nil is the whole minimap; handles are the part's shown elements.
    ui.Focus = function(key, handles)
        if ui.body:IsVisible() then P.PreviewToolbar.FocusPart(ui.state, key, handles) end
    end
    ui.BindHandle = function(button, key, label) BindHandle(ui, button, key, label, nil) end
    ui.AddHandle = function(button, key, follow) AddHandle(ui, button, key, follow) end
    ui.Target = function(key, label, w, h) return Target(ui, key, label, nil, w, h) end
    ui.Paint = function() Paint(ui) end
    -- The preview's sample (MinimapPreviewMeta.SAMPLES; the toolbar's sample buttons switch it).
    ui.sample = "default"

    BuildKeyboard(ui)
    BuildMapTargets(ui)
    BuildTextTargets(ui)
    BuildIconTargets(ui)
    P.MinimapPreviewExtras.Build(ui)
    BuildGuides(ui)
    BuildSelectionBar(ui)
    P.MinimapPreviewFields.Build(ui)
    ui.Place = function() Place(ui) end
    BuildToolbar(ui)
    P.MinimapLooks.BuildPreview(ui)
    Place(ui)
    ui.body:HookScript("OnSizeChanged", function()
        Place(ui)
        ui.Paint()
    end)
    ui.canvas:HookScript("OnSizeChanged", function(canvas)
        if not canvas:IsVisible() or P.Combat() then return end
        -- Remember layout changes even while a manual or part zoom owns the view.
        MeasureCanvas(ui)
        if ui.state.autoFit then ui.Paint() end
    end)
    ui.tools = P.MinimapPreviewTools.Attach(ui)
    M.TrackRefresh(ctx, ui.Paint)
    WatchRuntime(ui)
    return { frame = ui.section }
end
