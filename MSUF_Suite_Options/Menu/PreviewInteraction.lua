local _, P = ...
local suite = P.Suite
local PixelLayoutRegion = suite and suite.PixelLayoutRegion or function(region) return region end
-- Selection feedback belongs to the preview, never to the saved settings.
-- Navigation previews share a small selection bar; movable previews retain
-- the host's exact X/Y bar and its existing keyboard/drag ownership.
local Interaction = {}
P.PreviewInteraction = Interaction
local T, Tr, HM = P.T, P.Tr, P.HM
local WHITE = "Interface\\Buttons\\WHITE8X8"

function Interaction.Outline(handle, selected, thickness)
    if not handle then return end
    thickness = thickness or 2
    local edges = handle._suitePreviewSelectionEdges
    if not edges and not selected then return end
    if not edges then
        edges = {}
        for index = 1, 4 do
            local edge = PixelLayoutRegion(handle:CreateTexture(nil, "OVERLAY"))
            edge:SetTexture(WHITE)
            if index <= 2 then
                local point = index == 1 and "TOP" or "BOTTOM"
                edge:SetPoint(point .. "LEFT", handle, point .. "LEFT")
                edge:SetPoint(point .. "RIGHT", handle, point .. "RIGHT")
                edge:SetHeight(2)
            else
                local point = index == 3 and "LEFT" or "RIGHT"
                edge:SetPoint("TOP" .. point, handle, "TOP" .. point)
                edge:SetPoint("BOTTOM" .. point, handle, "BOTTOM" .. point)
                edge:SetWidth(2)
            end
            edges[index] = edge
        end
        handle._suitePreviewSelectionEdges = edges
    end
    local color = T.colors.accent or T.colors.coreGlow or T.colors.text
    if edges.selected == selected and edges.r == color[1] and edges.g == color[2] and edges.b == color[3] and edges.thickness == thickness then return end
    edges.selected, edges.r, edges.g, edges.b = selected, color[1], color[2], color[3]
    edges.thickness = thickness
    for index, edge in ipairs(edges) do
        if index <= 2 then edge:SetHeight(thickness) else edge:SetWidth(thickness) end
        edge:SetColorTexture(color[1], color[2], color[3], 1)
        edge:SetShown(selected == true)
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
        enabled = function() return not entry.can or entry.can(region) end,
    })
end

function Interaction.Handles(host, opts)
    opts.moveHint = P.M.AddTooltip and MoveHint
    local helpers = P.M.PreviewHelpers or {}
    opts.steps, opts.combat = opts.steps or STEPS, opts.combat or P.Combat
    opts.dedupe = opts.dedupe or helpers.ShouldSkipDuplicateNudge
    opts.moved = opts.moved or helpers.NotePreviewElementMoved
    opts.focus = opts.focus or function(owner, region, active)
        if P.M.SetPreviewArrowBindings then P.M.SetPreviewArrowBindings(owner, active, opts.bindings) end
        if active and helpers.FocusKeyboardTarget then helpers.FocusKeyboardTarget(owner, region, false, SELECTED)
        elseif not active and helpers.ReleaseKeyboardCapture then helpers.ReleaseKeyboardCapture(owner) end
    end
    local controller = P.Suite.PreviewKit.Handles(host, opts)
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
        Interaction.Outline(target, false)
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
    -- Thickness 0 names the selection in the bar without outlining it.
    if target then Interaction.Outline(target, bar._suitePreviewThickness ~= 0, bar._suitePreviewThickness) end
end

function Interaction.Select(bar, handle, label, open, thickness)
    if not bar then return end
    if bar._suitePreviewTarget ~= handle then Interaction.Outline(bar._suitePreviewTarget, false) end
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

-- Damage Meter, Nameplates and the Tooltip preview share the same exact-offset bar. The
-- actions are as wide as their translated captions; where both do not fit side
-- by side, Open settings sits under Reset. A bar without Reset too (Nameplates: the
-- inspector resets) has no row of actions.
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

function Interaction.LayoutSelectionBar(bar, width)
    if not bar or bar.layoutWidth == width then return end
    -- A column narrower than one cluster has no size yet: the bar takes the width and keeps its layout.
    if width < AXIS_WIDTH then return bar:SetWidth(width) end
    bar.layoutWidth = width
    local fit = P.PreviewCanvas.FitToolbarButton
    local openWidth = bar.noOpen and -ACTION_GAP or fit(bar.openButton):GetWidth()
    local resetWidth = fit(bar.resetButton):GetWidth()
    local actions = resetWidth + ACTION_GAP + openWidth
    local compact = width < math.max(WIDE_MIN, AXIS_Y_END + 2 * ACTION_EDGE + actions)
    local narrow, stacked = width < 260, compact and width < 10 + actions + ACTION_EDGE
    local height = compact and (narrow and 112 or 84) or 24
    if compact and bar.noOpen and not bar.resetButton:IsShown() then height = height - AXIS_ROW end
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
    if stacked then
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
    bar.label = T.Font(bar, "GameFontHighlightSmall", "Open settings", T.colors.muted, "supporting")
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
