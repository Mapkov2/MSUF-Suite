local _, P = ...
local suite, S = P.Suite, P.S
local PixelLayoutRegion = suite and suite.PixelLayoutRegion or function(region) return region end
-- Selection feedback belongs to the preview, never to the saved settings.
-- Navigation previews share a small selection bar; movable previews retain
-- the host's exact X/Y bar and its existing keyboard/drag ownership.
local Interaction = {}
P.PreviewInteraction = Interaction
local T, Tr, HM = P.T, P.Tr, P.HM
local WHITE = "Interface\\Buttons\\WHITE8X8"
local previewHosts = setmetatable({}, { __mode = "k" })

local function ResolveHost(handle)
    if not handle then return nil end
    local cached = handle._suitePreviewHost
    if cached ~= nil then return cached or nil end
    local node = handle
    for _ = 0, 12 do
        local state = previewHosts[node]
        if state then
            handle._suitePreviewHost = state
            return state
        end
        node = node:GetParent()
        if not node then break end
    end
    handle._suitePreviewHost = false
    return nil
end

local function OverFrame(frame)
    if not (frame and frame:IsVisible()) then return false end
    return frame:IsMouseOver() and true or false
end

local function OverPreview(state) return OverFrame(state and state.preview) end
local function OverInspector(state) return OverFrame(state and state.inspector) end

local function FocusInInspector(state)
    local inspector = state and state.inspector
    if not (inspector and inspector:IsVisible()) then return false end
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if suite.IsSecret(focus) then return false end
    for _ = 1, 12 do
        if not focus then return false end
        if focus == inspector then return true end
        focus = focus:GetParent()
    end
    return false
end

local function IsOpenWidget(widget)
    if not widget or widget == true then return widget == true end
    return widget:IsShown()
end

local function PopupOpen()
    local m = P.M
    local hostPopup = m and m.PreviewHelpers and m.PreviewHelpers.PreviewPopupOpen
    if hostPopup then return hostPopup() end
    return m and (IsOpenWidget(m._msuf2OpenColorPicker) or IsOpenWidget(m.activeDropdown)) or false
end

-- Before the optional dialog runtime loads the host uses Blizzard menus.
local function NativeMenuOpen(menu)
    local manager = menu and menu.GetManager and menu.GetManager()
    if not (manager and manager.IsAnyMenuOpen) then return false end
    local open = manager:IsAnyMenuOpen()
    return suite.IsSecret(open) or open == true
end

local function PopupOwnsKeys()
    return PopupOpen() or (S.IsMenuDialogOpen and S.IsMenuDialogOpen()) or NativeMenuOpen(Menu)
end

local function ApplySuppressed(state, hidden)
    hidden = hidden == true
    if not state or state.suppressed == hidden then return end
    state.suppressed = hidden
    for handle in pairs(state.handles) do
        local edges = handle._suitePreviewSelectionEdges
        if edges then
            local show = edges.selected == true and not hidden
            if edges.shown ~= show then
                edges.shown = show
                for _, edge in ipairs(edges) do edge:SetShown(show) end
            end
        end
    end
    for grips in pairs(state.grips) do
        grips:SetSuppressed(hidden)
    end
end

function Interaction.CreateEdges(handle, field, size, inset, layer)
    local edges = {}
    for index = 1, 4 do
        local edge = PixelLayoutRegion(handle:CreateTexture(nil, layer or "OVERLAY"))
        if index <= 2 then
            local point = index == 1 and "TOP" or "BOTTOM"
            edge:SetPoint(point .. "LEFT", handle, point .. "LEFT")
            edge:SetPoint(point .. "RIGHT", handle, point .. "RIGHT")
            edge:SetHeight(size)
        else
            local point = index == 3 and "LEFT" or "RIGHT"
            edge:SetPoint("TOP" .. point, handle, "TOP" .. point, 0, -(inset or 0))
            edge:SetPoint("BOTTOM" .. point, handle, "BOTTOM" .. point, 0, inset or 0)
            edge:SetWidth(size)
        end
        edges[index] = edge
    end
    handle[field] = edges
    return edges
end

-- A list row's hover shows its element in the preview: a thin outline, apart from the selection's edges.
function Interaction.HoverOutline(handle, on)
    if not (handle and handle.CreateTexture) then return end
    local edges = handle._suitePreviewHoverEdges
    if not edges and not on then return end
    edges = edges or Interaction.CreateEdges(handle, "_suitePreviewHoverEdges", 1)
    local selection = handle._suitePreviewSelectionEdges
    local show = on == true and not (selection and selection.shown)
    local color = T.colors.accent or T.colors.coreGlow or T.colors.text
    for index = 1, 4 do
        edges[index]:SetColorTexture(color[1], color[2], color[3], 0.75)
        edges[index]:SetShown(show)
    end
end

-- `color`: the accent unless given (a look page choice's own orange).
function Interaction.Outline(handle, selected, thickness, color)
    if not handle then return end
    thickness = thickness or 2
    local edges = handle._suitePreviewSelectionEdges
    if not edges and not selected then return end
    edges = edges or Interaction.CreateEdges(handle, "_suitePreviewSelectionEdges", 2)
    local state = ResolveHost(handle)
    if state and selected then
        state.handles[handle] = true
        if state.suppressed and OverPreview(state) then ApplySuppressed(state, false) end
    end
    local show = selected == true and not (state and state.suppressed)
    color = color or T.colors.accent or T.colors.coreGlow or T.colors.text
    if edges.selected == selected and edges.shown == show and edges.r == color[1] and edges.g == color[2]
        and edges.b == color[3] and edges.thickness == thickness then
        return
    end
    edges.selected, edges.shown, edges.r, edges.g, edges.b = selected, show, color[1], color[2], color[3]
    edges.thickness = thickness
    for index, edge in ipairs(edges) do
        if index <= 2 then edge:SetHeight(thickness) else edge:SetWidth(thickness) end
        edge:SetColorTexture(color[1], color[2], color[3], 1)
        edge:SetShown(show)
    end
end

-- A look page choice (Menu/LookPage.lua: tiles, the Shape row) marks itself with an outline and a tint in `color`,
-- none without one: the menu skin paints its backdrop and drops the border color. The tint sits over the skin's fill.
function Interaction.ChoiceMark(frame, color)
    Interaction.Outline(frame, color ~= nil, 1, color)
    if not (frame.choiceTint or color) then return end
    frame.choiceTint = frame.choiceTint or frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    frame.choiceTint:SetAllPoints()
    if color then frame.choiceTint:SetColorTexture(color[1], color[2], color[3], 0.22) end
    frame.choiceTint:SetShown(color ~= nil)
end

function Interaction.RegisterResizeGrips(layer, grips)
    local state = layer and ResolveHost(layer)
    if not (state and grips) then return false end
    state.grips[grips] = true
    if state.suppressed then grips:SetSuppressed(true) end
    return true
end

function Interaction.SetHighlightSuppressed(previewRoot, hidden)
    local state = previewRoot and previewHosts[previewRoot]
    if state then ApplySuppressed(state, hidden) end
end

local function HookPreviewSurface(state, frame, seen)
    if not (frame and frame.HookScript) or seen[frame] then return end
    seen[frame] = true
    state.surfaces[#state.surfaces + 1] = frame
    frame:HookScript("OnEnter", function() ApplySuppressed(state, false) end)
    frame:HookScript("OnLeave", function()
        if not OverPreview(state) and (OverInspector(state) or FocusInInspector(state)) then
            ApplySuppressed(state, true)
        end
    end)
end

function Interaction.AttachHighlightAutoHide(ctx, previewRoot, inspector, opts)
    if not (previewRoot and inspector) or previewHosts[previewRoot] then return end
    local state = { preview = previewRoot, inspector = inspector, surfaces = {}, suppressed = false,
        handles = setmetatable({}, { __mode = "k" }), grips = setmetatable({}, { __mode = "k" }) }
    previewHosts[previewRoot] = state
    inspector:EnableMouse(true)
    for _, target in ipairs({ inspector, inspector.clip, inspector.allHolder }) do
        if target and target.HookScript then
            target:HookScript("OnEnter", function() ApplySuppressed(state, true) end)
            target:HookScript("OnLeave", function() if OverPreview(state) then ApplySuppressed(state, false) end end)
        end
    end
    local seen = {}
    HookPreviewSurface(state, previewRoot, seen)
    for _, surface in ipairs(opts and opts.surfaces or {}) do HookPreviewSurface(state, surface, seen) end
    previewRoot:HookScript("OnHide", function() ApplySuppressed(state, false) end)
    if ctx then
        P.M.TrackRefresh(ctx, function()
            if state.preview and state.preview:IsVisible() and not OverPreview(state)
                and (OverInspector(state) or FocusInInspector(state) or PopupOpen()) then
                ApplySuppressed(state, true)
            end
        end)
    end
end

-- The Suite's preview kit (MSUF_Suite/Core/PreviewKit.lua) with this menu's
-- host helpers wired in: secure arrow bindings (opts.bindings), keyboard
-- capture, the duplicate-key filter and the moved cue. The kit itself names
-- none of them, so an older host without a helper just loses that helper.
-- A modifier moves ten pixels per arrow press, matching the editor movement brief.
local STEPS = { shift = 10, ctrl = 10 }
local SELECTED = { selectedField = "_selectedHandle" }
local function MoveHint(region, entry)
    P.M.AddTooltip(region, Tr("Position"), Tr("Drag to move this element."), {
        hook = true,
        enabled = function() return not entry.can or entry.can(region) end,
    })
end

-- Only a menu preview may own contrast. Never fade a gameplay widget, its
-- ancestors, or another member of the user's moving selection.
local function Contains(parent, child)
    for _ = 1, 32 do
        if not child then return false end
        if child == parent then return true end
        child = child:GetParent()
    end
    return false
end

local function Drawing(handle)
    local region = handle.previewRegion or handle.abLabel or handle.region
    if type(region) == "table" and region.SetAlpha and region.GetAlpha then return region end
    return handle
end

local function Describe(controller, other, active)
    if other.hitVisible == false then return end
    if controller.group and controller.group[active] and controller.group[other] then return end
    if active._npScope and other._npScope ~= active._npScope then return end
    if active.abMove == "canvas" then return end
    local region, selected = Drawing(other), Drawing(active)
    local surface = controller.smartSurface
    if not Contains(surface, region) or Contains(region, selected) or Contains(selected, region)
        or Contains(region, active) or Contains(active, region) then return end
    local key = other.previewKey
    if key == "map" or key == "style" or key == "plate" or key == "zoomGroup" or other.abTarget == "background" then return end
    local spec = other.spec
    if spec and (spec.prefix == "window" or spec.prefix == "tab" and active.spec and active.spec.prefix == "tab") then return end
    if other.abTarget == "button" and active.abTarget then return end
    local same = other._previewLayerKey and other._previewLayerKey == active._previewLayerKey
        or other.section and other.section == active.section or other.abTarget and other.abTarget == active.abTarget
    return region, same and 1 or .42
end

local function BeginSmart(controller, region)
    local smart = controller.opts.smart
    local surface = controller.host.frame or controller.owner
    local cfg = controller.opts.overlap
    local handles = type(cfg) == "table" and cfg.handles and cfg.handles() or controller.list
    controller.smartSurface = surface
    smart.Begin(controller, surface, region, handles, Describe)
end

function Interaction.BeginResize(grips, handle)
    local controller = handle._suitePreviewController
    local smart = P.M.PreviewHelpers and P.M.PreviewHelpers.SmartPreview
    if not smart then return end
    if controller and controller.opts.smart then
        BeginSmart(controller, handle)
        grips.smartOwner = controller
    elseif grips.opts.targets then
        grips.smartSurface, grips.smartOwner = grips.opts.layer, grips
        smart.Begin(grips, grips.opts.layer, handle, grips.opts.targets, Describe)
    end
    if grips.smartOwner then grips.smart = smart end
end

function Interaction.Handles(host, opts)
    opts.popup = PopupOwnsKeys
    opts.propagateEscape = true
    opts.navigate = HM and HM.PageNavigation and HM.Navigate
    opts.moveHint = P.M.AddTooltip and MoveHint
    local helpers = P.M.PreviewHelpers or {}
    opts.steps, opts.combat = opts.steps or STEPS, opts.combat or P.Combat
    if helpers.SmartPreview then opts.smart, opts.beginSmart = helpers.SmartPreview, BeginSmart end
    opts.dedupe = opts.dedupe or helpers.ShouldSkipDuplicateNudge
    opts.moved = opts.moved or helpers.NotePreviewElementMoved
    opts.focus = opts.focus or function(owner, region, active)
        if P.M.SetPreviewArrowBindings then P.M.SetPreviewArrowBindings(owner, active, opts.bindings) end
        if active and helpers.FocusKeyboardTarget then helpers.FocusKeyboardTarget(owner, region, false, SELECTED)
        elseif not active and helpers.ReleaseKeyboardCapture then helpers.ReleaseKeyboardCapture(owner) end
    end
    local controller
    if opts.overlap ~= false then
        local cfg = type(opts.overlap) == "table" and opts.overlap or {}
        local function Choose(picked)
            controller.pickedDrag = picked
            if cfg.select then return cfg.select(picked) end
            local entry = controller.entries[picked]
            if not entry then return end
            if cfg.prepare then cfg.prepare(picked) end
            if entry.select then controller:Select(picked) end
            if opts.click then opts.click(picked, "LeftButton", false) end
        end
        local function Pick(picked) return opts.navigate(Choose, picked) end
        opts.pick = function(region, button, probe)
            if button ~= "LeftButton" or not controller or #controller.list < 2 and not cfg.handles then return false end
            -- Some editors open actions for a row without taking keyboard focus.
            -- Their choice still identifies the row for the next press.
            local selected, picked = controller:Selected(), controller.pickedDrag
            local entry = probe and picked and controller.entries[picked]
            if not selected and entry and not entry.select and not cfg.select then selected = picked end
            return Interaction.TryOverlapPicker({
                clicked = region, handles = cfg.handles and cfg.handles() or controller.list,
                selected = selected, pickedDrag = picked,
                label = cfg.label, groupKey = cfg.groupKey,
                interactive = cfg.interactive, hover = cfg.hover, select = opts.navigate and Pick or Choose,
            }, probe)
        end
    end
    if opts.tip then
        local origTip = opts.tip
        opts.tip = function(handle, entering)
            local state = ResolveHost(handle)
            if state then
                if entering then ApplySuppressed(state, false)
                elseif not OverPreview(state) and OverInspector(state) then ApplySuppressed(state, true) end
            end
            return origTip(handle, entering)
        end
    end
    controller = P.Suite.PreviewKit.Handles(host, opts)
    -- rekey: the host's own arrow handler, which gives the keyboard back after a nudge.
    if opts.rekey and helpers.ArrowKeyDown then
        local spec = { owner = function() return controller.owner end, selectedField = "_selectedHandle",
            nudge = function(_, dx, dy) return controller:Arrow(dx, dy) end }
        opts.keydown = function(frame, key) return helpers.ArrowKeyDown(frame, key, spec) end
    end
    return controller
end

function Interaction.Refresh(bar)
    local target = bar._suitePreviewTarget
    if target and not target:IsShown() then
        if bar._suitePreviewThickness ~= 0 then Interaction.Outline(target, false) end
        bar._suitePreviewTarget, bar._suitePreviewOpen, bar._suitePreviewLabel = nil, nil, nil
        target = nil
    end
    -- The bar says nothing while nothing is selected and the page has no text of its own (bar.hint).
    local text = bar._suitePreviewLabel or bar.hint
    P.SetTranslatedText(bar.label, text and Tr(text) or "")
    bar.button:SetEnabled(target ~= nil)
    bar.button:SetAlpha(target and 1 or .45)
    bar.button:Hide()
    if not bar.ownVisibility then bar:SetShown(text ~= nil) end
    -- Thickness 0 names the selection in the bar without touching the outline (PreviewKit owns it).
    if target and bar._suitePreviewThickness ~= 0 then Interaction.Outline(target, true, bar._suitePreviewThickness) end
end

function Interaction.Select(bar, handle, label, open, thickness)
    if not bar then return end
    if bar._suitePreviewTarget ~= handle and bar._suitePreviewThickness ~= 0 then Interaction.Outline(bar._suitePreviewTarget, false) end
    bar._suitePreviewTarget, bar._suitePreviewOpen, bar._suitePreviewLabel, bar._suitePreviewThickness = handle, open, label, thickness
    Interaction.Refresh(bar)
end

function Interaction.SizeBar(bar, width)
    width = math.max(24, width)
    bar:SetSize(width, 24)
    local buttonWidth = math.min(width - 12, bar.preferredButtonWidth)
    bar.button:SetWidth(buttonWidth)
    bar.label:SetWidth(math.max(20, width - 28))
    bar.label:SetShown(width >= 68)
end

-- The wide bar puts Reset and Open settings right of the Y input (it ends at
-- AXIS_Y_END); a narrower bar gives the actions their own row.
local WIDE_MIN, AXIS_Y_END, ACTION_GAP, ACTION_EDGE, ACTION_ROW = 600, 395, 6, 8, 24
-- The host's X or Y cluster (-, title, box, +) and its left inset in the rows of a compact bar.
local AXIS_WIDTH, AXIS_INSET, AXIS_ROW = 110, 10, 28

-- MSUF's preview selection bar without its "Open settings" button: clicking an
-- element already selects its part in the editor's inspector. Reset moves into
-- the button's place (caption: the name of what it resets, "Reset position" where
-- it resets the bar's X and Y only), and the bar names every selection
-- (HM.EditorSelectionBar; box: the preview box, which keeps X/Y off for
-- deps.IsMovable on older hosts).
function Interaction.DropOpenSettings(bar, box, caption)
    local open, reset = bar and bar.openButton, bar and bar.resetButton
    if not open or bar.noOpen then return bar end
    bar.noOpen = true
    HM.EditorSelectionBar(bar, box)
    open:Hide()
    open:SetScript("OnShow", open.Hide)
    if reset then
        if caption then
            P.SetButtonText(reset, Tr(caption))
            P.PreviewCanvas.FitToolbarButton(reset)
        end
        reset:ClearAllPoints()
        reset:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -3)
    end
    return bar
end

-- Stack long translated actions. Core 8 omits Reset on the Nameplates bar
-- and older hosts hide it. Neither needs an action row.
function Interaction.LayoutSelectionBar(bar, width)
    if not bar or bar.layoutWidth == width then return end
    -- A column narrower than one cluster has no size yet: the bar takes the width and keeps its layout.
    if width < AXIS_WIDTH then return bar:SetWidth(width) end
    bar.layoutWidth = width
    local fit = P.PreviewCanvas.FitToolbarButton
    local openWidth = bar.noOpen and -ACTION_GAP or fit(bar.openButton):GetWidth()
    local resetWidth = bar.resetButton and fit(bar.resetButton):GetWidth() or 0
    local actions = resetWidth + ACTION_GAP + openWidth
    local compact = width < math.max(WIDE_MIN, AXIS_Y_END + 2 * ACTION_EDGE + actions)
    local narrow, stacked = width < 260, compact and width < 10 + actions + ACTION_EDGE
    local height = compact and (narrow and 112 or 84) or 24
    if compact and bar.noOpen and not (bar.resetButton and bar.resetButton:IsShown()) then height = height - AXIS_ROW end
    local function Place(region, x, y, point)
        region:ClearAllPoints()
        region:SetPoint(point or "TOPLEFT", bar, point or "TOPLEFT", x, y)
    end
    bar:SetSize(width, height + (stacked and ACTION_ROW or 0))
    Place(bar.swatch, 10, -8)
    Place(bar.label, 25, -3)
    bar.label:SetWidth(compact and width - 35 or 132)
    bar.label:SetHeight(18)
    -- A bar narrower than a cluster with its inset centres the cluster instead of pushing it out.
    local inset = math.min(AXIS_INSET, math.floor((width - AXIS_WIDTH) / 2))
    Place(bar.axisX, compact and inset or 163, compact and -29 or -1)
    Place(bar.axisY, compact and (narrow and inset or 132) or 285, compact and (narrow and -57 or -29) or -1)
    local actionsY = compact and (narrow and -85 or -57) or -3
    if not bar.resetButton then
        if not bar.noOpen then Place(bar.openButton, -ACTION_EDGE, actionsY, "TOPRIGHT") end
    elseif stacked then
        Place(bar.resetButton, 10, actionsY)
        Place(bar.openButton, 10, actionsY - ACTION_ROW)
    elseif compact then
        Place(bar.resetButton, 10, actionsY)
        Place(bar.openButton, -ACTION_EDGE, actionsY, "TOPRIGHT")
    elseif bar.noOpen then
        Place(bar.resetButton, -ACTION_EDGE, actionsY, "TOPRIGHT")
    else
        Place(bar.openButton, -ACTION_EDGE, actionsY, "TOPRIGHT")
        bar.resetButton:ClearAllPoints()
        bar.resetButton:SetPoint("RIGHT", bar.openButton, "LEFT", -ACTION_GAP, 0)
    end
end

-- The editor pages (pattern v2) select an element's part in the inspector on
-- click, so the bar has no "Open settings" button there: it only names the
-- selection (bar.noOpen; P.PreviewInteraction.DropOpenSettings for MSUF's bar) and
-- is shown only while it has a name or the page's own text; ownVisibility leaves
-- that to the page.
function Interaction.Bar(ctx, parent, width, help, ownVisibility)
    local bar = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    bar.ownVisibility, bar.noOpen = ownVisibility, true
    bar:EnableMouse(true)
    local chrome = P.M.PreviewHelpers
    if chrome and chrome.ApplyPreviewChrome then chrome.ApplyPreviewChrome(bar, "sidebar", T) end
    bar.label = T.Font(bar, "GameFontHighlightSmall", "Open settings", T.colors.text, T.EditorRole("editorLabel", "supporting"))
    bar.preferredButtonWidth = math.max(100, math.ceil(bar.label:GetUnboundedStringWidth() + 28))
    bar.label:SetPoint("LEFT", bar, "LEFT", 8, 0)
    bar.label:SetWordWrap(false)
    bar.button = T.Button(bar, "Open settings", bar.preferredButtonWidth, 18)
    bar.button:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    Interaction.SizeBar(bar, width)
    HM.SkipHistoryCheckpoint(bar.button)
    HM.AllowCombatClick(bar.button)
    bar.button:SetScript("OnClick", function()
        if bar._suitePreviewTarget and bar._suitePreviewTarget:IsShown() and bar._suitePreviewOpen then bar._suitePreviewOpen() end
    end)
    if P.M.AddTooltip then
        P.M.AddTooltip(bar, "Preview", help or Tr("Arrow keys move a selected element by 1 px, or 10 px with Shift or Ctrl."), { hook = true })
    end
    bar:SetScript("OnHide", function() Interaction.Outline(bar._suitePreviewTarget, false) end)
    bar:SetScript("OnShow", function() Interaction.Refresh(bar) end)
    P.M.TrackRefresh(ctx, function() if bar:IsVisible() then Interaction.Refresh(bar) end end)
    Interaction.Refresh(bar)
    return bar
end

local LAYER_TITLE_COLOR = { 0.94, 0.81, 0.47, 1 }
local LAYER_BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
function Interaction.LayerRailTitle(rail)
    local helpers = P.M.PreviewHelpers
    if helpers and helpers.ApplyPreviewLayerRail then
        helpers.ApplyPreviewLayerRail(rail)
    elseif rail.SetBackdrop then
        if suite then PixelLayoutRegion(rail, "SetBackdrop", LAYER_BACKDROP)
        else rail:SetBackdrop(LAYER_BACKDROP) end
        rail:SetBackdropColor(0.04, 0.06, 0.09, 0.96)
        rail:SetBackdropBorderColor(0.62, 0.60, 0.50, 1)
    end
    return T.Font(rail, "GameFontDisableSmall", "Preview Layers", T.colors.previewLayerTitle or LAYER_TITLE_COLOR, "card")
end

function Interaction.BindLayerClick(button, toggle, open, blocked)
    button._suiteLayerBlocked = blocked
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouse)
        local setting = blocked and blocked()
        if mouse == "RightButton" or setting then return not P.Combat() and open(setting) end
        return toggle()
    end)
    if blocked and P.M.AddTooltip then
        P.M.AddTooltip(button, "Open settings", nil, { hook = true, enabled = function() return blocked() ~= nil end })
    end
end

-- The availability callback returns the setting that keeps a layer off.
function Interaction.BuildLayerRail(owner, parent, specs, toggle, open, blocked)
    local chips = PixelLayoutRegion(CreateFrame("Frame", nil, parent, "BackdropTemplate"))
    owner.chips, owner.layerButtons = chips, {}
    local H = P.M.PreviewHelpers or {}
    local title = Interaction.LayerRailTitle(chips)
    owner.layerTitle = title
    title:SetPoint("TOPLEFT", chips, "TOPLEFT", 10, -5)
    local measure = T.Font(chips, "GameFontDisableSmall", "", T.colors.muted)
    measure:Hide()
    local opts
    if H.LayerChipButtonOpts then
        opts = H.LayerChipButtonOpts(Tr, T.colors, H.PreviewChromePalette(T), {
            IsOn = function(ui, key) return ui.layers[key] ~= false end,
            IsAvailable = function(_, key) return not (blocked and blocked(key)) end,
        })
    end
    for index, spec in ipairs(specs) do
        local key, label, button = spec[1], spec[2]
        if H.CreateLayerButton and opts then
            button = H.CreateLayerButton(chips, owner, { key = key, label = label, color = { .30, .74, 1 } }, index, 95, opts)
        else
            P.SetTranslatedText(measure, Tr(label))
            button = T.Button(chips, label, math.max(64, measure:GetUnboundedStringWidth() + 30), 20)
            button.key = key
        end
        local check = blocked and function() return blocked(key) end
        Interaction.BindLayerClick(button, function() return toggle(key, owner.layers[key] == false) end,
            function(setting) return open(spec, setting) end, check)
        HM.SkipHistoryCheckpoint(button)
        HM.SetCommandAction(button, { kind = "toggle", historyMode = "none",
            get = function() return owner.layers[key] ~= false end,
            set = function(value) return toggle(key, value == true) end })
        owner.layerButtons[index] = button
    end
end

function Interaction.LayoutLayerRail(owner, width, inline)
    local chips = owner.chips
    local left, top = 10, 25
    if inline then
        local titleWidth = math.ceil(owner.layerTitle:GetStringWidth()) + 22
        if width >= titleWidth + 180 then left, top = titleWidth, 5 end
    end
    local x, row = left, 0
    for _, button in ipairs(owner.layerButtons) do
        if not inline or button:IsShown() then
            button._suiteLayerWidth = button._suiteLayerWidth or button:GetWidth()
            local size = math.min(math.max(1, width - left - 10), button._suiteLayerWidth)
            if button:GetWidth() ~= size then
                button:SetWidth(size)
                if button.fs then
                    button.fs:SetPoint("RIGHT", button, "RIGHT", -5, 0)
                    button.fs:SetWordWrap(false)
                end
            end
            if x > left and x + size > width - 10 then x, row = left, row + 1 end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", chips, "TOPLEFT", x, -top - row * 24)
            x = x + size + 5
        end
    end
    chips:SetSize(width, top + 25 + row * 24)
end

function Interaction.RefreshLayerButton(button, on)
    if button.Refresh then return button:Refresh() end
    local blocked = button._suiteLayerBlocked and button._suiteLayerBlocked()
    local muted = blocked or not on
    button:SetAlpha(blocked and 0.58 or (muted and 0.77 or 1))
    local label = HM.GetControlLabel and HM.GetControlLabel(button)
    if label and (muted or button._suiteLayerMuted) then
        local colors = T.colors
        local color = muted and (colors.disabled or colors.dim or colors.muted) or colors.text
        if muted then
            local gray = color and color[1] and (color[1] * 0.2126 + color[2] * 0.7152 + color[3] * 0.0722) or 0.635
            label:SetTextColor(gray, gray, gray, color and color[4] or 1)
        elseif color and color[1] then
            label:SetTextColor(color[1], color[2], color[3], color[4] or 1)
        end
    end
    button._suiteLayerMuted = muted and true or nil
end

function Interaction.RefreshLayerRail(owner)
    for _, button in ipairs(owner.layerButtons) do
        Interaction.RefreshLayerButton(button, owner.layers[button.key] ~= false)
    end
end

------------------------------------------------------------------ overlap picker
local cursorAnchor
local function CursorAnchor(cx, cy)
    local uiScale = UIParent:GetEffectiveScale()
    if not (uiScale and uiScale > 0) then return nil end
    if not cursorAnchor then
        cursorAnchor = CreateFrame("Frame", nil, UIParent)
        cursorAnchor:SetSize(1, 1)
    end
    cursorAnchor:ClearAllPoints()
    cursorAnchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cx / uiScale, cy / uiScale)
    cursorAnchor:Show()
    return cursorAnchor
end

local function Available(region, interactive, detail)
    if not (region and region:IsVisible()) then return false end
    if region.hitVisible == false then return false end
    if detail then return true end
    if region.IsMouseEnabled and not region:IsMouseEnabled() then return false end
    if interactive and not interactive(region) then return false end
    return not region.IsEnabled or region:IsEnabled() ~= false
end

-- Text and badges drawn inside one shared button have no mouse handler of their own.
function Interaction.UnderGlyph(region)
    if not region or not region:IsVisible() then return false end
    local left, right, bottom, top = region:GetLeft(), region:GetRight(), region:GetBottom(), region:GetTop()
    local secret = suite.IsSecret
    if secret and (secret(left) or secret(right) or secret(bottom) or secret(top)) then return false end
    if not (left and right and bottom and top) then return false end
    if region.GetStringWidth then
        local text, measured = region:GetText(), region:GetStringWidth()
        if secret and (secret(text) or secret(measured)) then return false end
        if not text or text == "" then return false end
        local height = region:GetStringHeight()
        if secret and secret(height) then return false end
        if height and height > 0 and height < top - bottom then
            local cy = (top + bottom) / 2
            bottom, top = cy - height / 2, cy + height / 2
        end
        local width = math.min(right - left, measured or 0)
        local justify = region:GetJustifyH()
        if justify == "RIGHT" then left = right - width elseif justify == "LEFT" then right = left + width
        else left, right = (left + right - width) / 2, (left + right + width) / 2 end
    end
    local scale = region:GetEffectiveScale()
    local x, y = GetCursorPosition()
    if secret and (secret(scale) or secret(x) or secret(y)) then return false end
    if not (scale and scale > 0 and x and y) then return false end
    x, y = x / scale, y / scale
    return x >= left and x <= right and y >= bottom and y <= top
end

-- A single click surface can contain several painted controls. The caller
-- supplies the regions from its preview renderer, never their live siblings.
function Interaction.PickDetails(collect, label, open, hover)
    if P.Combat() then return false end
    local hits, fields = {}, {}
    collect(function(region, key)
        if key and not fields[region] and Interaction.UnderGlyph(region) then
            hits[#hits + 1], fields[region] = region, key
        end
    end)
    if #hits == 0 then return false end
    local function Choose(region) open(fields[region], region) end
    if #hits > 1 and Interaction.TryOverlapPicker({
        clicked = hits[1], handles = hits, details = true, hover = hover,
        label = function(region) return label(fields[region]) end,
        groupKey = function(region) return fields[region] end,
        select = Choose,
    }) then return true end
    Choose(hits[1])
    return true
end

-- Follow the same route as search, including collapsed parent sections.
function Interaction.RevealDetail(page, id, key, section)
    local bridge = P.M.SearchBridge
    if P.Combat() or not (bridge and bridge.OpenSearchTarget) then return false end
    local target = P.Meta(page, id, key, "setting", section)
    local called, opened, focused = bridge.OpenSearchTarget(page, "", nil, nil, {}, target)
    return called == true and opened == true and focused == true
end

local function HitAtCursor(region, cx, cy, interactive)
    if not (Available(region, interactive) and region.GetEffectiveScale and region.GetRect) then return false end
    local scale = region:GetEffectiveScale()
    local l, b, w, h = region:GetRect()
    if suite.IsSecret and (suite.IsSecret(scale) or suite.IsSecret(l) or suite.IsSecret(b)
        or suite.IsSecret(w) or suite.IsSecret(h)) then return false end
    if not (scale and scale > 0 and l and b and w and h and w > 0 and h > 0) then return false end
    local sl, sb = l * scale, b * scale
    return cx >= sl and cx <= sl + w * scale and cy >= sb and cy <= sb + h * scale
end

local function CollectOverlapRows(opts, cx, cy)
    local byGroup, rows, hit = {}, {}, false
    for _, handle in pairs(opts.handles or {}) do
        -- Details are text/texture regions already hit-tested against their drawn glyphs.
        if opts.details or HitAtCursor(handle, cx, cy, opts.interactive) then
            local key = opts.groupKey and opts.groupKey(handle) or handle
            local raw = opts.label and opts.label(handle) or handle._label or handle.label or handle.spec and handle.spec.label
            local text = type(raw) == "string" and raw ~= "" and Tr(raw) or nil
            if text then
                local level = handle.GetFrameLevel and handle:GetFrameLevel() or 0
                local clicked = handle == opts.clicked
                hit = hit or clicked
                local prev = byGroup[key]
                if not prev or clicked or (not prev.clicked and level > prev.level) then
                    local row = { handle = handle, key = key, label = text, level = level, clicked = clicked }
                    if prev then rows[prev.index] = row else rows[#rows + 1] = row end
                    row.index = prev and prev.index or #rows
                    byGroup[key] = row
                end
            end
        end
    end
    if not hit or #rows < 2 then return end
    table.sort(rows, function(a, b)
        if a.clicked ~= b.clicked then return a.clicked end
        if a.level ~= b.level then return a.level > b.level end
        return a.label < b.label
    end)
    return rows
end

-- Edit-Mode-style overlap picker for preview handles: when two or more distinct
-- elements sit under the cursor on a clean left-click, opens a styled picker at
-- the cursor with live hover-outlines so stacked elements stay easy to select.
function Interaction.TryOverlapPicker(opts, probe)
    if not opts or P.Combat() or IsModifierKeyDown() then return false end
    local cx, cy = GetCursorPosition()
    if suite.IsSecret and (suite.IsSecret(cx) or suite.IsSecret(cy)) then return false end
    if not (cx and cy) then return false end
    local rows = CollectOverlapRows(opts, cx, cy)
    if not rows then return false end
    if probe then
        if opts.pickedDrag and opts.pickedDrag == opts.selected then
            for _, row in ipairs(rows) do
                if row.handle == opts.pickedDrag then return true, row.handle end
            end
        end
        return true
    end
    local current = P.ProfileGuard()
    local anchor = CursorAnchor(cx, cy) or opts.anchor or opts.clicked
    if not anchor then return false end
    if S.CloseStyledContextMenu then S.CloseStyledContextMenu(anchor) end
    local hovered
    local function SetHover(handle)
        if hovered == handle then return end
        if hovered then
            if opts.hover then opts.hover(hovered, false)
            else Interaction.Outline(hovered, hovered == opts.selected) end
        end
        hovered = handle
        if hovered then
            if opts.hover then opts.hover(hovered, true) else Interaction.Outline(hovered, true) end
        end
    end
    P.AnchoredContextMenu(anchor, function(_, menu)
        menu:CreateTitle(Tr("Select"))
        for _, row in ipairs(rows) do
            local entry = menu:CreateRadio(row.label, function() return opts.selected == row.handle end, function()
                SetHover(nil)
                if not current() or not Available(row.handle, opts.interactive, opts.details) then return end
                if opts.groupKey and (opts.groupKey(row.handle) or row.handle) ~= row.key then return end
                opts.select(row.handle)
            end)
            entry:SetOnEnter(function() SetHover(row.handle) end)
            entry:SetOnLeave(function() SetHover(nil) end)
        end
    end)
    return true
end

-- Static preview targets use the same test and route as draggable handles.
function Interaction.Pick(clicked, handles, select, label, key, selected)
    if P.Combat() then return end
    if not Interaction.TryOverlapPicker({ clicked = clicked, handles = handles, selected = selected,
        select = select, label = label, groupKey = key }) then
        return select(clicked)
    end
end

function Interaction.PartLabel(id, key)
    local mod = P.EditorRegistry.Modules()[id]
    local part = mod and mod.registry and key and mod.registry.Part(key)
    if not part then return end
    local label = mod.adapter and mod.adapter.PartLabel
    return label and label(part, P.EditorRegistry.Scope(mod)) or part.label
end
