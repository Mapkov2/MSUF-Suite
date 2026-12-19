local _, P = ...
local Editor = {}
P.CharacterPanelEditor = Editor

local S, M, T, HM, Interaction = P.S, P.M, P.T, P.HM, P.PreviewInteraction
local Header, Model, Canvas = S.CharacterHeader, P.Suite.CharacterTabs, P.PreviewCanvas
local ID, PAGE = "characterPanel", "suite_hud"
local FIELD, TAB = "field", "tab"
local OWN, INSPECT = "own", "inspect"
local PREVIEW_TOP, GAP, TAB_HEIGHT = 66, 4, 25
local MODE_HEIGHT, ADD_WIDTH, ARROW_HEIGHT = 28, 32, 25
-- The preview follows the settings without layer overrides.
local TRUE_PREVIEW = {}

function Editor.FieldSection(id)
    return PAGE .. "_" .. ID .. "_" .. id
end

function Editor.ResetOrder()
    local rules = P.catalog[ID].rules
    P.ResetRules(ID, { rules.headerOrder, rules.tabOrder, rules.inspectTabOrder })
end

local function Module() return P.EditorRegistry.Modules()[ID] end

-- Selects a part in the Character Panel tab's inspector (owner rule 2: a click on an element selects its part).
local function SelectPart(part)
    local mod = Module()
    if P.Combat() or not (mod and mod.nav and mod.registry and part and mod.registry.Part(part)) then return false end
    local record = mod.registry.Part(part)
    if record.checklistParent then
        local keys = mod.registry.PresenceFor(record, P.EditorRegistry.Scope(mod))
        if keys[1] then return mod.nav.Reveal(keys[1], { quiet = true }) ~= false end
    end
    return mod.nav.SelectPart(part) ~= false
end

-- A click on a header field selects its part in the Character Panel tab's inspector (a setting: that
-- setting), else opens it through MSUF's exact-setting search.
local function OpenField(_, field, setting)
    if P.Combat() then return end
    if not setting and SelectPart(field.id) then return end
    local key = setting or field.prefix .. "Size"
    local mod = Module()
    if mod and mod.nav and mod.nav.Reveal(key, { quiet = true }) then return end
    P.Suite.HostBridge.OpenExactMenuSetting(M, PAGE, Editor.FieldSection(field.id), "msufsuite." .. ID .. "." .. key)
end

local function TabKind(ui)
    return ui.mode == OWN and TAB or "inspectTab"
end

local function TabKey(ui)
    return ui.mode == OWN and "tabOrder" or "inspectTabOrder"
end

local function PositionTab(handle)
    return handle.group == TAB and handle.spec.custom and handle.ui.mode == OWN and handle.ui.positionMode == true
end

local function ReadPosition(handle, config)
    if PositionTab(handle) then return Model.Position(Model.Find(config, handle.spec.id)) end
    if handle.group == TAB then return 0, 0 end
    return config[handle.xKey] or 0, config[handle.yKey] or 0
end

local function DrawnOffsets(handle)
    if PositionTab(handle) then return Model.Position(handle.spec) end
    if handle.group == TAB then return 0, 0 end
    return handle.x - handle.baseX, handle.baseY - handle.y
end

local function Neighbors(ui, handle)
    if not handle or handle.group ~= TAB then return end
    for index, entry in ipairs(ui.order) do
        if entry == handle.spec then return ui.order[index - 1], ui.order[index + 1] end
    end
end

local function RefreshSelection(ui)
    local handle = ui.direct and ui.direct:Selected() or ui.kit:Selected()
    if handle and ui.partMarker then ui.partMarker:Hide() end
    local before, after = Neighbors(ui, handle)
    local enabled = handle and handle:IsVisible() and not P.Combat()
    local position = handle and (handle.group == FIELD or (ui.mode == OWN and ui.positionMode and handle.spec.custom)) or false
    ui.earlier:SetEnabled(enabled and (position or before ~= nil) or false)
    ui.later:SetEnabled(enabled and (position or after ~= nil) or false)
    if ui.grips then ui.grips.Sync(ui, handle) end
end

local function MoveTab(ui, handle, target, config)
    if not target then return false end
    local order = Header.Move(config, TabKind(ui), handle.spec.id, target.id)
    local key = TabKey(ui)
    if not order or order == config[key] then return false end
    return P.Set(ID, key, order) ~= false
end

local function DropTarget(handle, dx, dy)
    local ui = handle.ui
    local x = handle.layoutX + handle.layoutWidth / 2 + dx
    local y = handle.layoutY - TAB_HEIGHT / 2 + dy
    for _, entry in ipairs(ui.order) do
        local other = ui.tabs[entry.id]
        if other ~= handle and x >= other.layoutX and x <= other.layoutX + other.layoutWidth
            and y <= other.layoutY and y >= other.layoutY - TAB_HEIGHT then
            return other
        end
    end
end

local function CurrentDrag(handle, config)
    local claim, ui = handle.claim, handle.ui
    if not claim or not claim.current() or claim.config ~= config or claim.mode ~= ui.mode
        or claim.positionMode ~= ui.positionMode then return false end
    if handle.group == TAB then
        return claim.order == Header.Order(config, TabKind(ui))
    end
    local x, y = ReadPosition(handle, config)
    return x == claim.savedX and y == claim.savedY
end

local function WriteTabPosition(handle, config, x, y)
    x, y = Model.ClampPosition(TAB, x, y)
    local oldX, oldY = ReadPosition(handle, config)
    if x == oldX and y == oldY then return false end
    local tabs = Model.Copy(config)
    for _, tab in ipairs(tabs) do
        if tab.id == handle.spec.id then
            tab.x, tab.y = x, y
            local encoded = Model.Encode(tabs)
            return encoded ~= nil and P.Set(ID, "customTabs", encoded) ~= false
        end
    end
    return false
end

local function WritePosition(handle, x, y, dragged)
    local ui, config = handle.ui, S.Config(ID)
    if P.Combat() or not handle:IsVisible() or (dragged and not CurrentDrag(handle, config)) then return false end
    if handle.group == TAB then
        if PositionTab(handle) then return WriteTabPosition(handle, config, x, y) end
        if dragged then
            local target = DropTarget(handle, x, y)
            return MoveTab(ui, handle, target and target.spec, config)
        end
        local before, after = Neighbors(ui, handle)
        local delta = x ~= 0 and x or -y
        return MoveTab(ui, handle, delta < 0 and before or (delta > 0 and after), config)
    end
    x, y = Header.DragOffsets(ui.header, handle.spec.id, math.floor(x + .5), math.floor(y + .5))
    local oldX, oldY = ReadPosition(handle, config)
    if x == oldX and y == oldY then return false end
    return P.SetMany(ID, { [handle.xKey] = x, [handle.yKey] = y }) ~= false
end

local function PaintOutline(handle, hovering)
    if not handle then return end
    local ui = handle.ui
    Interaction.Outline(handle, handle:IsVisible() and (hovering or ui.kit:Selected() == handle or ui.drop == handle))
end

local function SetDrop(ui, target)
    if ui.drop == target then return end
    local previous = ui.drop
    ui.drop = target
    PaintOutline(previous)
    PaintOutline(target)
end

local function DrawDrag(handle, dx, dy)
    local claim = handle.claim
    if not claim then return end
    if handle.group == FIELD then
        local x, y = Header.DragOffsets(handle.ui.header, handle.spec.id, claim.x + dx, claim.y + dy)
        dx, dy = x - claim.x, y - claim.y
    elseif claim.positionMode and handle.spec.custom then
        local x, y = Model.ClampPosition(TAB, claim.x + dx, claim.y + dy)
        local scale = handle.ui.scale
        dx, dy = (x - claim.x) * scale, (y - claim.y) * scale
    else
        SetDrop(handle.ui, DropTarget(handle, dx, dy))
    end
    if claim.drawX == dx and claim.drawY == dy then return end
    claim.drawX, claim.drawY = dx, dy
    handle:ClearAllPoints()
    handle:SetPoint("TOPLEFT", claim.parent, "TOPLEFT", claim.left + dx, claim.top + dy)
end

local function DragPhase(handle, phase)
    local ui, claim = handle.ui, handle.claim
    if phase == "press" then
        local config = S.Config(ID)
        local savedX, savedY = ReadPosition(handle, config)
        local x, y = DrawnOffsets(handle)
        local parent = handle.group == FIELD and ui.header.frame or ui.host
        local left, top = handle.x, handle.y and -handle.y
        if handle.group == TAB then left, top = handle.layoutX, handle.layoutY end
        handle.cancelled = nil
        handle.claim = { current = P.ProfileGuard(), config = config, mode = ui.mode,
            order = ui.order, positionMode = ui.positionMode,
            x = x, y = y, parent = parent, left = left, top = top,
            savedX = savedX, savedY = savedY, drawX = 0, drawY = 0, level = handle:GetFrameLevel() }
    elseif phase == "start" and claim then
        handle:SetFrameLevel(claim.level + 8)
    elseif phase == "stop" or phase == "cancel" then
        if claim then
            DrawDrag(handle, 0, 0)
            handle:SetFrameLevel(claim.level)
        end
        SetDrop(ui)
        if phase == "cancel" then handle.claim, handle.cancelled = nil, true end
    elseif phase == "done" then
        handle.claim = nil
    end
end

local function Bind(ui, button, group, spec)
    button.ui, button.group, button.spec = ui, group, spec
    if group == FIELD then button.xKey, button.yKey = spec.prefix .. "X", spec.prefix .. "Y" end
    ui.kit:Add(button, button, function() return DrawnOffsets(button) end,
        function(x, y, dragged) return WritePosition(button, x, y, dragged) end,
        { follow = DrawDrag, scale = function()
            local scale = button:GetEffectiveScale()
            return PositionTab(button) and scale * ui.scale or scale
        end })
    HM.SkipHistoryCheckpoint(button)
end

local function RecycleTabs(ui, config)
    local definitions = Model.Get(config)
    if ui.customDefinitions == definitions then return end
    ui.customDefinitions = definitions
    for id, button in pairs(ui.tabs) do
        if button.spec.custom and not Model.Find(config, id) then
            ui.tabs[id] = nil
            button:Hide()
            ui.freeTabs[#ui.freeTabs + 1] = button
        end
    end
end

local function EnsureTab(ui, spec)
    local button = ui.tabs[spec.id]
    if not button then
        button = spec.custom and table.remove(ui.freeTabs) or nil
        if not button then
            button = T.Button(ui.host, spec.label, 64, TAB_HEIGHT)
            Bind(ui, button, TAB, spec)
        end
        ui.tabs[spec.id] = button
    elseif button.spec == spec then
        return button
    end
    button.spec, button.cancelled = spec, nil
    P.SetButtonText(button, spec.label)
    return button
end

local function Sample()
    local class, spec, guild = P.Suite.Text("Priest"), P.Suite.Text("Holy"), P.Suite.Text("Example guild")
    return {
        [OWN] = { portrait = "player", name = "Mapko", level = 23, class = class,
            specialization = spec, guild = guild, zone = P.Suite.Text("Example zone"), itemLevel = "12" },
        [INSPECT] = { portrait = "player", name = "Alyra", level = 26, class = class,
            specialization = spec, guild = guild, itemLevel = "19" },
    }
end

local function LayoutTabs(ui, width, top, shown)
    local order, fontRevision = ui.order, S.FontRevision
    local scale = ui.host:GetEffectiveScale()
    local add = shown and (ui.mode == OWN or #ui.hiddenTabs > 0)
    if ui.tabOrder == order and ui.tabWidth == width and ui.tabTop == top and ui.addVisible == add
        and ui.tabFontRevision == fontRevision and ui.tabScale == scale and ui.tabsVisible == shown then return ui.tabRailHeight end
    ui.tabScale = scale
    ui.addVisible = add
    ui.tabOrder, ui.tabWidth, ui.tabTop, ui.tabFontRevision, ui.tabsVisible = order, width, top, fontRevision, shown
    local hasCustom = shown and ui.mode == OWN and #ui.customDefinitions > 0
    local bounds = Model.PositionBounds.tab
    local inset = hasCustom and bounds.x * ui.scale or 0
    local reachY = hasCustom and bounds.y * ui.scale or 0
    local right, step = width - inset, TAB_HEIGHT + GAP + 2 * reachY
    local x, row = inset, 0
    local painted = ui.shownTabs
    wipe(painted)
    if shown then
        for _, entry in ipairs(order) do
            local button = EnsureTab(ui, entry)
            painted[entry.id] = true
            local limit = entry.custom and 180 or right - inset
            local buttonWidth = math.min(right - inset, limit, P.MenuWorkspace.TabWidth(button, 57))
            if x > inset and x + buttonWidth > right then x, row = inset, row + 1 end
            local dx, dy = Model.Position(entry)
            button.layoutX = x + dx * ui.scale
            button.layoutY = -top - reachY - row * step + dy * ui.scale
            button.layoutWidth = buttonWidth
            button:ClearAllPoints()
            button:SetSize(buttonWidth, TAB_HEIGHT)
            button:SetPoint("TOPLEFT", ui.host, "TOPLEFT", button.layoutX, button.layoutY)
            x = x + buttonWidth + GAP
        end
    end
    if add then
        if x > inset and x + ADD_WIDTH > right then x, row = inset, row + 1 end
        ui.addTab:ClearAllPoints()
        ui.addTab:SetPoint("TOPLEFT", ui.host, "TOPLEFT", x, -top - reachY - row * step)
    end
    ui.addTab:SetShown(add)
    for id, button in pairs(ui.tabs) do button:SetShown(painted[id] == true) end
    ui.tabRailHeight = shown and top + (row + 1) * step or top
    return ui.tabRailHeight
end

local function LayoutHeader(ui, width, positionVisible, actionsVisible)
    if ui.previewWidth == width and ui.positionVisible == positionVisible and ui.actionsVisible == actionsVisible then return end
    ui.previewWidth, ui.positionVisible, ui.actionsVisible = width, positionVisible, actionsVisible
    ui.scale = math.min(1, width / Header.PreviewWidth)
    ui.header.frame:SetScale(ui.scale)
    ui.headerCanvas:SetSize(width, Header.Height * ui.scale)
    local modes = ui.scopeOwned and 0 or 2
    local columns = math.max(1, modes + (positionVisible and 1 or 0) + (actionsVisible and 1 or 0))
    local buttonWidth = math.min(152, math.floor((width - (columns - 1) * GAP) / columns))
    ui.ownButton:SetWidth(buttonWidth)
    ui.inspectButton:SetWidth(buttonWidth)
    ui.ownButton:SetShown(not ui.scopeOwned)
    ui.inspectButton:SetShown(not ui.scopeOwned)
    ui.positionButton:SetWidth(buttonWidth)
    ui.positionButton:SetShown(positionVisible)
    ui.addContent:Hide()
    ui.tabActions:SetShown(actionsVisible)
    if actionsVisible then
        ui.tabActions:SetWidth(buttonWidth)
        ui.tabActions:ClearAllPoints()
        local left = positionVisible and ui.positionButton or not ui.scopeOwned and ui.inspectButton
        if left then ui.tabActions:SetPoint("TOPLEFT", left, "TOPRIGHT", GAP, 0) else ui.tabActions:SetPoint("TOPLEFT") end
    end
    if ui.scopeOwned then
        ui.positionButton:ClearAllPoints()
        ui.positionButton:SetPoint("TOPLEFT")
    end
end

-- The earlier / later arrows and the position read-out sit under the preview.
local function PlaceArrows(ui, top)
    if ui.arrowTop == top then return end
    ui.arrowTop = top
    ui.earlier:ClearAllPoints()
    ui.earlier:SetPoint("TOPLEFT", ui.host, "TOPLEFT", 0, -top)
end

local Refresh

local function UpdateHeight(ui, height)
    if height == ui.height then return end
    ui.height = height
    ui.host:SetHeight(height)
    ui.heightChanged(ui.top + height)
end

local function SelectPreviewTab(ui, id)
    if id == ui.selectedTabs[ui.mode] or not Header.TabVisible(S.Config(ID), TabKind(ui), id) then return end
    ui.selectedTabs[ui.mode] = id
    ui.custom:Cancel()
    Refresh(ui)
end

local function ShowEditor(ui, shown, width)
    if ui.editorShown == shown then return end
    ui.editorShown = shown
    ui.headerCanvas:SetShown(shown)
    if not shown then
        P.SetButtonText(ui.addTab, P.Tr("Add tab"))
        ui.kit:Release()
        LayoutTabs(ui, width, 0, false)
        ui.custom:Refresh(width, 0, nil, false)
    end
end

local function SharedToolbar(ui, width, showAdd, showPosition, custom)
    ui.toolbarAdd, ui.toolbarPosition, ui.toolbarCustom = showAdd, showPosition, custom
    if not ui.sharedToolbar then
        for _, button in ipairs(ui.toolbar) do button:Hide() end
        local function Action(id, label, shown, enabled, reason)
            return { id = id, label = label, shown = shown, state = enabled and function() return enabled(), reason end,
                run = function(button) ui[id]:GetScript("OnClick")(button) end }
        end
        local position = Action("positionButton", "Position X/Y", function() return ui.toolbarPosition end)
        position.tip = "Drag to position elements or switch back to reorder."
        position.paint = function(button) button:SetActive(ui.positionMode == true) end
        ui.sharedToolbar = P.PreviewToolbar.New(ui.host, { actions = {
            Action("addTab", "Add tab", function() return ui.toolbarAdd end,
                function() return ui.canAdd end, "All tabs are visible and the custom tab limit has been reached."),
            position, Action("addContent", "Add content", function() return ui.toolbarCustom end),
            Action("tabActions", "Tab actions", nil, function() return ui.canEdit end, "At least one tab must stay visible."),
        } })
        ui.sharedToolbar:SetPoint("TOPLEFT")
        ui.fullCanvas:ClearAllPoints()
        ui.fullCanvas:SetPoint("TOPLEFT", ui.sharedToolbar, "BOTTOMLEFT", 0, -P.PreviewToolbar.BELOW - P.PreviewGroup.ROW)
        ui.fullCanvas:SetPoint("TOPRIGHT", ui.sharedToolbar, "BOTTOMRIGHT", 0, -P.PreviewToolbar.BELOW - P.PreviewGroup.ROW)
    end
    ui.sharedToolbar:Refresh()
    if ui.sharedToolbar.rowWidth ~= width then ui.sharedToolbar:Layout(width) end
    return ui.sharedToolbar.rowHeight + P.PreviewToolbar.BELOW + P.PreviewGroup.ROW
end

local function LayoutFullToolbar(ui, width, own, custom)
    local showPosition = own and #ui.customDefinitions > 0
    local showAdd = own or #ui.hiddenTabs > 0
    if ui.scopeOwned then return SharedToolbar(ui, width, showAdd, showPosition, custom) end
    if ui.toolbarWidth == width and ui.toolbarCustom == custom and ui.toolbarAdd == showAdd
        and ui.toolbarPosition == showPosition then return ui.toolbarHeight end
    ui.toolbarWidth, ui.toolbarCustom, ui.toolbarPosition, ui.toolbarAdd = width, custom, showPosition, showAdd
    local modes = not ui.scopeOwned
    local visible = { modes, modes, showAdd, showPosition, custom, true }
    local count = 0
    for _, shown in ipairs(visible) do if shown then count = count + 1 end end
    local columns = math.min(count, width >= 840 and 6 or width >= 420 and 3 or 2)
    local buttonWidth = math.min(152, math.floor((width - (columns - 1) * GAP) / columns))
    local slot = 0
    for index, button in ipairs(ui.toolbar) do
        local shown = visible[index]
        button:SetShown(shown)
        if shown then
            button:SetWidth(buttonWidth)
            button:ClearAllPoints()
            local x = (slot % columns) * (buttonWidth + GAP)
            button:SetPoint("TOPLEFT", ui.host, "TOPLEFT", x, -math.floor(slot / columns) * MODE_HEIGHT)
            slot = slot + 1
        end
    end
    ui.toolbarHeight = math.ceil(count / columns) * MODE_HEIGHT + P.PreviewGroup.ROW
    ui.fullCanvas:ClearAllPoints()
    ui.fullCanvas:SetPoint("TOPLEFT", 0, -ui.toolbarHeight)
    ui.fullCanvas:SetPoint("TOPRIGHT", 0, -ui.toolbarHeight)
    return ui.toolbarHeight
end

local function UpdateTabControls(ui)
    local unlocked = not P.Combat()
    local own = ui.mode == OWN
    local canAdd = unlocked and (#ui.hiddenTabs > 0 or (own and #ui.customDefinitions < Model.TabLimit))
    local canEdit = unlocked and (own or #ui.order > 1)
    if ui.canAdd ~= canAdd then
        ui.canAdd = canAdd
        ui.addTab:SetEnabled(canAdd)
    end
    if ui.canEdit ~= canEdit then
        ui.canEdit = canEdit
        ui.tabActions:SetEnabled(canEdit)
    end
end

local function TabClaim(ui, anchor)
    local config, kind = S.Config(ID), TabKind(ui)
    return { config = config, kind = kind, anchor = anchor, current = P.ProfileGuard(),
        order = ui.order, selected = ui.selectedTabs[ui.mode] }
end

local function CurrentTabs(ui, claim)
    return not P.Combat() and claim.current() and claim.config == S.Config(ID) and claim.kind == TabKind(ui)
        and claim.anchor:IsVisible() and Header.Order(claim.config, claim.kind) == claim.order
        and ui.selectedTabs[ui.mode] == claim.selected
end

local function AddTab(ui, anchor)
    if not ui.canAdd then return end
    local claim = TabClaim(ui, anchor)
    ui.custom:Add(anchor, ui.hiddenTabs, function(id)
        if not CurrentTabs(ui, claim) then return end
        local patch = Header.SetTabVisible(claim.config, claim.kind, id, true)
        if patch and P.SetMany(ID, patch) then SelectPreviewTab(ui, id) end
    end)
end

local function OpenTabActions(ui, anchor)
    if not ui.canEdit then return end
    if ui.mode == OWN and ui.customSelected then return ui.custom:OpenTabActions(anchor) end
    local claim = TabClaim(ui, anchor)
    P.ContextMenu(anchor, function(_, menu)
        if claim.kind == TAB then
            if claim.selected ~= "reputation" then
                P.CharacterCustomTabs.SearchOption(menu, claim.config, claim.selected, function() return CurrentTabs(ui, claim) end)
            end
            menu:CreateButton(P.Tr("Key bindings"), function()
                if CurrentTabs(ui, claim) then P.CharacterPanelBindings.Open(ui.ctx, claim.selected) end
            end)
            if Header.HomeTab(claim.config, TAB) == claim.selected then
                menu:CreateTitle(P.Tr("Character start tab"))
            else
                menu:CreateButton(P.Tr("Use as character start tab"), function()
                    if not CurrentTabs(ui, claim) then return end
                    local patch = Header.SetHomeTab(claim.config, claim.selected)
                    if patch then P.SetMany(ID, patch) end
                end)
            end
        end
        if #claim.order > 1 then
            menu:CreateButton(P.Tr("Hide tab"), function()
                if not CurrentTabs(ui, claim) then return end
                local patch = Header.SetTabVisible(claim.config, claim.kind, claim.selected, false)
                if patch then P.SetMany(ID, patch) end
            end)
        end
    end)
end

-- The tab's part: a custom tab is the one "customTab" part, a built-in tab its own.
local function TabPart(id)
    return Model.Find(S.Config(ID), id) and "customTab" or id
end

local function BuildFullPreview(ui)
    local function Select(id)
        SelectPreviewTab(ui, id)
        SelectPart(TabPart(id))
    end
    ui.preview = S.CharacterPanelPreview.New(ui.fullCanvas, ui.sample, Select)
    ui.direct = P.CharacterPreviewHandles.Create(ui, ui.preview, Select, function(field) OpenField(ui, field) end,
        function() Refresh(ui) end, function() RefreshSelection(ui) end)
    if ui.preview.view.frame and ui.preview.view.frame.HookScript then P.CharacterPreviewHandles.BindWindowClick(ui, ui.preview.view, SelectPart) end
    P.CharacterPanelGrips.Attach(ui, function() Refresh(ui) end, function(height)
        ui.fieldsHeight = height
        if ui.arrowTop then UpdateHeight(ui, ui.arrowTop + ARROW_HEIGHT + GAP + height) end
    end)
end

local function PaintFullPreview(ui, config, width, resize)
    if not ui.preview and Canvas.Runtime("MSUF_Suite_CharacterPanel", "CharacterPanelPreview") then BuildFullPreview(ui) end
    local preview = ui.preview
    ShowEditor(ui, not preview, width)
    if not preview then return false end
    local tab, own = ui.selectedTabs[ui.mode], ui.mode == OWN
    local custom = own and Model.Find(config, tab)
    local customID = custom and tab or nil
    if ui.attachedCustom ~= customID or ui.attachedOwn ~= own then ui.custom:DetachPreview() end
    ui.attachedCustom, ui.attachedOwn = customID, own
    local toolbarHeight = LayoutFullToolbar(ui, width, own, customID ~= nil)
    local height
    if resize then
        height = preview:Resize(width)
    else
        height = preview:Paint(config, ui.mode, ui.order, tab, TRUE_PREVIEW, width)
        P.CharacterPreviewHandles.BindContent(ui, preview.view)
    end
    if ui.fullHeight ~= height then
        ui.fullHeight = height
        ui.fullCanvas:SetHeight(height)
    end
    ui.direct:Refresh(ui.order, own and ui.positionMode == true)
    if own and not resize then ui.custom:AttachPreview(preview, customID, ui.positionMode, ui.contentPosition) end
    local arrowTop = toolbarHeight + height + GAP
    PlaceArrows(ui, arrowTop)
    if ui.grips then ui.grips.geo:SetValuesWidth(width) end
    RefreshSelection(ui)
    UpdateHeight(ui, arrowTop + ARROW_HEIGHT + GAP + (ui.fieldsHeight or 0))
    return true
end

Refresh = function(ui, openingWidth)
    if not openingWidth and not ui.host:IsVisible() then return end
    local width = math.floor(openingWidth or ui.host:GetWidth())
    if width < 24 then return end
    ui.width = width
    local config, sample = S.Config(ID), ui.sample[ui.mode]
    local kind = TabKind(ui)
    ui.order, ui.hiddenTabs = Header.Order(config, kind), Header.HiddenTabs(config, kind)
    local selected = ui.selectedTabs[ui.mode]
    if not Header.TabVisible(config, kind, selected) then
        selected = Header.HomeTab(config, kind)
        ui.selectedTabs[ui.mode] = selected
    end
    if ui.mode == OWN then ui.customSelected = Model.Find(config, selected) and selected or nil end
    RecycleTabs(ui, config)
    UpdateTabControls(ui)
    if PaintFullPreview(ui, config, width) then return end
    local ownTabs = ui.mode == OWN
    LayoutHeader(ui, width, ownTabs and #ui.customDefinitions > 0, not (ownTabs and ui.customSelected))
    ui.header:Render(config, sample, nil, Header.PreviewWidth, 0, TRUE_PREVIEW)
    local railHeight = LayoutTabs(ui, width, MODE_HEIGHT + Header.Height * ui.scale + GAP, true)
    RefreshSelection(ui)
    PlaceArrows(ui, railHeight + GAP)
    local height = railHeight + GAP + ARROW_HEIGHT + GAP
    height = ui.custom:Refresh(width, height, ui.customSelected, ownTabs, ui.positionMode, ui.scale)
    UpdateHeight(ui, height)
end

local function ChooseMode(ui, mode)
    if ui.mode == mode or P.Combat() then return end
    ui.kit:Release()
    if ui.direct then ui.direct:Release() end
    ui.custom:Cancel()
    ui.mode = mode
    ui.ownButton:SetAlpha(mode == OWN and 1 or .65)
    ui.inspectButton:SetAlpha(mode == INSPECT and 1 or .65)
    Refresh(ui)
    if ui.editorShown and mode == OWN and ui.customSelected then ui.kit:Select(ui.tabs[ui.customSelected]) end
end

local function Repaint(ui)
    if ui.direct then ui.direct:Cancel() end
    if ui.kit.drag then ui.kit:Cancel() else Refresh(ui) end
end

local function ModeButton(ui, mode, label)
    local button = T.Button(ui.host, label, 152, MODE_HEIGHT - GAP)
    button:SetAlpha(ui.mode == mode and 1 or .65)
    HM.SkipHistoryCheckpoint(button)
    -- On the HUD page the Character Panel tab's scope (top bar) owns the mode: route through it so both agree.
    button:SetScript("OnClick", function()
        local mod = P.EditorRegistry.Modules()[ID]
        if mod and mod.adapter and mod.adapter.SetScope and not P.Combat() then
            mod.adapter.SetScope(mode)
            if ui.mode ~= mode then ChooseMode(ui, mode) end
        else
            ChooseMode(ui, mode)
        end
    end)
    return button
end

local function PositionButton(ui)
    local button = T.Button(ui.host, "Position X/Y", 152, MODE_HEIGHT - GAP)
    button:SetAlpha(.65)
    HM.SkipHistoryCheckpoint(button)
    M.AddTooltip(button, "Position X/Y", "Drag to position elements or switch back to reorder.", { hook = true })
    ui.custom.togglePosition = function()
        if P.Combat() or ui.mode ~= OWN then return end
        ui.kit:Cancel()
        if ui.direct then ui.direct:Release() end
        ui.positionMode = not ui.positionMode
        button:SetAlpha(ui.positionMode and 1 or .65)
        ui.custom:RefreshPositionMode(Refresh, ui)
    end
    button:SetScript("OnClick", ui.custom.togglePosition)
    return button
end

local function Arrow(ui, label, direction)
    local button = T.Button(ui.host, label, 26, 25)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function()
        local controls = ui.direct or ui.kit
        controls:Nudge(direction, 0)
    end)
    M.AddTooltip(button, direction < 0 and "Move earlier" or "Move later", nil, { hook = true })
    return button
end

local function ClickHandle(ui, handle, moved)
    if moved or handle.cancelled or P.Combat() then return end
    if handle.group == FIELD then OpenField(ui, handle.spec) return end
    SelectPreviewTab(ui, handle.spec.id)
end

local function CreateStage(ui)
    local host = ui.host
    ui.fullCanvas = CreateFrame("Frame", nil, host)
    ui.fullCanvas:SetPoint("TOPLEFT", 0, -MODE_HEIGHT)
    ui.fullCanvas:SetPoint("TOPRIGHT", 0, -MODE_HEIGHT)
    ui.headerCanvas = CreateFrame("Frame", nil, host)
    ui.headerCanvas:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -MODE_HEIGHT)
    ui.header = Header.Create(ui.headerCanvas, { field = function() end })
    ui.header.frame:SetPoint("TOPLEFT")
    local previewHost = P.Suite.PreviewKit.NewHost(nil, { frame = host, paint = function() Refresh(ui) end })
    ui.kit = Interaction.Handles(previewHost, {
        overlap = { prepare = function(handle) handle.cancelled = nil end },
        pixels = true, threshold = 4, manualDrag = true,
        pointerHeld = function() return IsMouseButtonDown("LeftButton") end,
        click = function(handle, _, moved) ClickHandle(ui, handle, moved) end,
        tip = PaintOutline, drag = DragPhase,
        mark = function(handle) PaintOutline(handle) end,
        select = function() RefreshSelection(ui) end,
    })
    for _, field in ipairs(Header.Fields) do Bind(ui, ui.header.buttons[field.id], FIELD, field) end
    for _, spec in ipairs(Header.Tabs) do EnsureTab(ui, spec) end
    for _, spec in ipairs(Header.InspectTabs) do EnsureTab(ui, spec) end
    ui.addTab = T.Button(host, "+", ADD_WIDTH, TAB_HEIGHT)
    HM.SkipHistoryCheckpoint(ui.addTab)
    M.AddTooltip(ui.addTab, "Add tab", nil, { hook = true })
    ui.addTab:SetScript("OnClick", function(button) AddTab(ui, button) end)
end

-- The earlier / later arrows and, while custom content moves, its X / Y.
local function CreateArrows(ui)
    local host = ui.host
    ui.earlier = Arrow(ui, "<", -1)
    ui.earlier:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    ui.later = Arrow(ui, ">", 1)
    ui.later:SetPoint("TOPLEFT", ui.earlier, "TOPRIGHT", GAP, 0)
    ui.readout = T.Font(host, "GameFontHighlightSmall", "", T.colors.muted, "supporting")
    ui.readout:SetPoint("LEFT", ui.later, "RIGHT", 8, 0)
    ui.readout:SetPoint("RIGHT", host, "RIGHT", -2, 0)
    ui.readout:SetWordWrap(false)
end

local function CreateToolbar(ui)
    local host = ui.host
    ui.ownButton = ModeButton(ui, OWN, "Own character")
    ui.inspectButton = ModeButton(ui, INSPECT, "Inspect")
    ui.positionButton = PositionButton(ui)
    ui.addContent = T.Button(host, "Add content", 152, MODE_HEIGHT - GAP)
    ui.tabActions = T.Button(host, "Tab actions", 152, MODE_HEIGHT - GAP)
    HM.SkipHistoryCheckpoint(ui.addContent)
    HM.SkipHistoryCheckpoint(ui.tabActions)
    ui.addContent:SetScript("OnClick", function(button) ui.custom:OpenContent(button) end)
    ui.tabActions:SetScript("OnClick", function(button) OpenTabActions(ui, button) end)
    ui.ownButton:SetPoint("TOPLEFT")
    ui.inspectButton:SetPoint("TOPLEFT", ui.ownButton, "TOPRIGHT", GAP, 0)
    ui.positionButton:SetPoint("TOPLEFT", ui.inspectButton, "TOPRIGHT", GAP, 0)
    ui.toolbar = { ui.ownButton, ui.inspectButton, ui.addTab, ui.positionButton, ui.addContent, ui.tabActions }
end

-- The element of a part in the full preview ("Select in preview", a search hit on its geometry key): a
-- header field selects its handle (grips and exact values follow), a tab shows and selects that tab.
local function Focus(ui, part, key)
    local direct = ui.direct
    if not (direct and part) or P.Combat() then return false end
    if ui.partMarker then ui.partMarker:Hide() end
    direct.kit:Select(nil)
    local view = ui.preview.view
    if part == "panel" then return P.CharacterPreviewHandles.MarkRegion(ui, view.frame) end
    if part == "outline" then
        local region = view.roundedOutline and view.roundedOutline:IsVisible() and view.roundedOutline or view.outline
        return P.CharacterPreviewHandles.MarkRegion(ui, region)
    end
    if part == "header" then return P.CharacterPreviewHandles.MarkRegion(ui, view.header.frame) end
    if part == "tabs" then return P.CharacterPreviewHandles.MarkRegion(ui, view.tabBar) end
    if part == "reputationBars" then
        SelectPreviewTab(ui, "reputation")
        return P.CharacterPreviewHandles.MarkRegion(ui, P.CharacterPreviewHandles.ReputationTrack(view))
    end
    for _, field in ipairs(Header.Fields) do
        if field.id == part then
            direct:SelectField(part)
            if key and ui.grips then ui.grips.geo.values:FocusField(key) end
            return direct:Selected() ~= nil
        end
    end
    if part == "customTab" then
        part = ui.customSelected or (ui.customDefinitions[1] and ui.customDefinitions[1].id)
    end
    if part and Header.TabVisible(S.Config(ID), TabKind(ui), part) then
        SelectPreviewTab(ui, part)
        direct:SelectTab(part)
        return direct:Selected() ~= nil
    end
    return false
end

-- The HUD owns the scope switch and supplies its opening width before native frame events.
function Editor.Build(ctx, parent, heightChanged, opts)
    local host = CreateFrame("Frame", nil, parent)
    host:Hide()
    local top = opts and opts.scopeOwned and GAP or PREVIEW_TOP
    host:SetPoint("TOPLEFT", 16, -top)
    host:SetPoint("TOPRIGHT", -16, -top)
    host:SetHeight(1)
    local ui = { ctx = ctx, host = host, heightChanged = heightChanged, top = top, tabs = {}, shownTabs = {}, freeTabs = {},
        sample = Sample(), mode = OWN, selectedTabs = {}, scopeOwned = opts and opts.scopeOwned == true or nil }
    CreateStage(ui)
    CreateArrows(ui)
    ui.custom = P.CharacterCustomTabs.Create(ui, function(id)
        local changed = ui.customSelected ~= id
        ui.customSelected, ui.selectedTabs[OWN] = id, id
        Refresh(ui)
        if changed then
            if ui.direct and id then ui.direct:SelectTab(id)
            elseif not ui.direct then ui.kit:Select(ui.tabs[id]) end
        end
    end)
    CreateToolbar(ui)
    ui.contentPosition = function(x, y)
        P.SetTranslatedText(ui.readout, x ~= nil and P.Tr("Position: X %d, Y %d"):format(x, y) or "")
        if x == nil then RefreshSelection(ui) end
    end
    if opts and opts.initialWidth then Refresh(ui, opts.initialWidth) end
    host:SetScript("OnShow", function()
        if not ui.width or not ui.direct then return Refresh(ui) end
        ui.direct:Refresh(ui.order, ui.mode == OWN and ui.positionMode == true)
        RefreshSelection(ui)
    end)
    P.MenuWorkspace.TrackZoomLayout(host, function()
        if host:IsVisible() and not P.Combat() then Repaint(ui) end
    end)
    host:SetScript("OnHide", function()
        ui.width = nil
        if ui.partMarker then ui.partMarker:Hide() end
        ui.kit:Release()
        ui.custom:Cancel()
        if ui.direct then ui.direct:Release() end
        if ui.preview then
            ui.custom:DetachPreview()
            ui.preview:Hide()
        end
    end)
    host:SetScript("OnSizeChanged", function(_, width)
        width = math.floor(width)
        if not host:IsVisible() or width < 24 or ui.width == width then return end
        if not ui.preview then return Repaint(ui) end
        ui.width = width
        ui.custom:Cancel()
        ui.direct:Cancel()
        PaintFullPreview(ui, S.Config(ID), width, true)
    end)
    M.TrackRefresh(ctx, function() Repaint(ui) end)
    host.ChooseMode = function(_, mode) ChooseMode(ui, mode) end
    host.Focus = function(_, part, key) return Focus(ui, part, key) end
    return host
end
