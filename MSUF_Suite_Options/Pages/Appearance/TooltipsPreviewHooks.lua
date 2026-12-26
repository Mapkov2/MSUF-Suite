local _, P = ...
-- The Tooltips editor's preview hooks (pattern v2): the tooltip preview sits in the editor's
-- preview column, and the editor and the preview follow each other.
--   * a part selected in the list or by a search selects its element in the preview (Select;
--     a Position part shows its source with the frame as the anchor's handle), a geometry key
--     focuses the selection bar's exact field (SelectInPreview);
--   * an element selected in the preview is the inspected part (CurrentPart); the empty canvas
--     is the whole tooltip;
--   * the top bar's tab decides the sample (OnScope; All tooltips keeps the shown one); a handle's
--     settings open its part's All settings (OpenHandle); an element whose part is on another tab
--     (the card's header, the border: All tooltips) takes the tab with it (FollowScope);
--   * a part hovered in the parts list outlines its element (Hover); the resize grips, the
--     line order buttons and the toolbar follow every selection change and paint.
-- Handles map to parts through the registry's part.handles and TooltipsPreviewMeta.lua. Runs on
-- selection changes and paints only.
local ID = "tooltipAppearance"
local mod = P.EditorRegistry.Module(ID)
local registry, adapter = mod.registry, mod.adapter
local Page = P.TooltipsPage
local POSITION, ALL_SCOPE = "position", "all"

local function Global() return mod.spec.global end

-- The part a detail row's key belongs to: the lines part (a Tooltip details line, or a line another
-- module adds, named by its module switch).
local function DetailPart(key)
    if not key then return nil end
    local part = registry.PartOf("tooltipDetails:" .. key) or registry.PartOf(key .. ":enabled")
    return part and part.key or nil
end

local function SpecPart(preview, spec)
    local id = spec and spec[1]
    if not id then return nil end
    if id == "detailRow" then return DetailPart(spec[3]) end
    if id == "anchor" or id == "anchorSurface" then return POSITION end
    if id == "scale" then return Global() end
    local meta = P.TooltipsPreviewMeta.Handles()[id]
    return meta and meta.part:match("^(%S+)") or nil
end

local function HandlePart(preview, handle)
    if not handle then return nil end
    if handle == preview.anchorSurface then return POSITION end
    return SpecPart(preview, handle.spec)
end

-- The element of a part in the preview (shown or not), or nil.
local function PartHandle(preview, part)
    local word = part.handles[1]
    if not word or part.key == Global() then return nil end
    if word == "anchorSurface" then return preview.anchorSurface end
    if word ~= "detailRow" then return preview.handles[word] end
    local first
    for index in ipairs(preview.rows) do
        local key = preview.rowSettings[index]
        if DetailPart(key) == part.key and preview.detailHandles[index] then
            if key == "itemLevel" then return preview.detailHandles[index] end
            first = first or preview.detailHandles[index]
        end
    end
    return first
end

------------------------------------------------------------------ adapter hooks
function adapter.CurrentPart()
    local preview = Page.preview
    local handle = preview and preview.root:IsVisible() and preview.kit:Selected()
    if not handle then return nil end
    return HandlePart(preview, handle), handle
end

local function LinesChanged(preview, inspecting)
    local locked = inspecting and not P.TooltipDetailsEnabled() and P.Available("tooltipDetails") or false
    return preview.lockedLines ~= locked
end

-- The part's element in the preview; `scale` selects the whole tooltip's scale grip instead.
local function SelectPart(ui, part, scale, offset)
    local preview = Page.preview
    if not (preview and preview.root:IsVisible()) or P.Combat() then return false end
    Page.selecting = true
    ui.inspectedKey = part.key ~= Global() and part.key or nil
    if LinesChanged(preview, part.key == "lines") then
        preview.kit:Release()
        P.TooltipPreview.Paint(preview)
    end
    if part.key == POSITION then
        local Position = P.TooltipPositionPreview
        if offset then preview.positionSource = offset.group.id end
        Position.EnsureSource(preview, P.TooltipKinds.Current())
        Position.SelectSource(preview, preview.positionSource)
        if offset then
            -- Cursor and fixed share the default source. Never offer the other mode's axes.
            local x, y = Position.Keys(preview)
            local bound = offset.geometry == "x" and x or y
            if not bound or offset[1] ~= "tooltipDetails:" .. bound then preview.kit:Release() end
        end
    else
        local handle = scale and preview.scaleButton or PartHandle(preview, part)
        if handle and handle:IsVisible() then preview.kit:Select(handle) else preview.kit:Release() end
    end
    Page.selecting = nil
    Page.lastSelected = preview.kit:Selected()
    ui:RefreshSelection()
    P.TooltipsPreviewGrips.Refresh(preview)
    return true
end

function adapter.Select(ui, part) return SelectPart(ui, part) end

-- The Anchor part stays open and shows `source`, whose position just changed.
function Page.EditSource(source)
    Page.preview.positionSource = source
    SelectPart(mod.nav.ui, registry.Part(POSITION))
end

function adapter.GroupHandle(_, partKey)
    local preview = Page.preview
    local part = partKey and registry.Part(partKey)
    if not (preview and preview.root:IsVisible() and part) then return nil end
    return preview.kit, PartHandle(preview, part)
end

-- The scale grip can disappear while the inspector panel stays cached.
function adapter.BindPreviewLink(ui, button)
    local preview = ui.preview.preview
    preview.scaleLink = button
    button:SetShown(preview.scaleButton:IsShown())
end

-- The selection bar's edit box of a geometry kind: X or a single size (header height, icon size,
-- scale) in the first field, Y in the second. A bar's width and height have their fields under
-- the selection bar (TooltipsPreviewGrips.RefreshFields); the health text's font size has its grip.
local function FocusField(selection, kind, key)
    if P.PreviewFields.Reveal(key) then return end
    if selection.axisY:IsShown() and kind ~= "x" and kind ~= "y" then return end
    local box = kind == "y" and selection.editY or selection.editX
    if box and box:IsVisible() then box:SetFocus() end
end

-- The part's element, then the selection bar's field of the key (X, Y or the size field). The
-- whole tooltip's geometry key (its scale) selects the scale grip; a plain part click does not.
function adapter.SelectInPreview(partKey, key, ui)
    local part = registry.Part(partKey)
    ui = ui or mod.nav.ui
    local record = registry.Setting(key)
    local kind = registry.GeometryKind(record, key)
    local offset = partKey == POSITION and kind and record
    local preview = Page.preview
    local scale = part ~= nil and part.key == Global() and kind ~= nil and preview ~= nil
        and preview.scaleButton ~= nil and preview.scaleButton:IsVisible()
    if not (part and ui and SelectPart(ui, part, scale, offset)) then return false end
    if offset and preview.kit:Selected() ~= preview.anchorSurface then
        mod.allSettings.RevealGroup(ui, offset.group.id)
        return false
    end
    local selection = preview.selection
    if kind and selection and selection:IsShown() then FocusField(selection, kind, key) end
    return true
end

-- A part hovered in the parts list: its element in the preview gets the thin hover outline (the
-- whole tooltip: the frame).
function adapter.Hover(_, partKey, entering)
    local preview = Page.preview
    if not (preview and preview.root:IsVisible()) then return end
    local part = registry.Part(partKey)
    local handle = part and (part.key == Global() and preview.handles.background or PartHandle(preview, part))
    if Page.hovered and Page.hovered ~= handle and Page.hovered ~= preview.kit:Selected() then
        P.PreviewInteraction.Outline(Page.hovered, false)
    end
    Page.hovered = entering and handle or nil
    if not handle or not handle:IsVisible() or preview.kit:Selected() == handle then return end
    P.PreviewInteraction.Outline(handle, entering == true, 1)
end

-- The preview toolbar's layer shortcut (the two stacked squares, EditorChips.LayerIcon): the shared
-- layer popup for the selected element. A tooltip draws its parts in one fixed order (no setting),
-- so the popup lists the parts stacked with the selected one as fixed, and a click on one selects
-- it, also a part hidden behind another.
local function Stacked(preview)
    local shown, selected = {}, preview.kit:Selected()
    for _, handle in ipairs(preview.kit.list) do
        if handle:IsVisible() and (handle ~= preview.scaleButton or handle == selected) then shown[#shown + 1] = handle end
    end
    return shown
end

function Page.LayerOptions(preview)
    local selected = preview.kit:Selected()
    if not selected then return nil end
    return { selected = selected, candidates = function() return Stacked(preview) end,
        layer = function() return nil end, fixedReason = "Tooltip parts are drawn in a fixed order",
        label = function(handle) return P.Tr(handle.spec and handle.spec[2] or "") end,
        write = function() return false end,
        select = function(handle) preview.kit:Select(handle) end }
end

-- A line switched on shows in the sample that has it (stack size, mounts); the lines part stays inspected.
function Page.RevealLine(field)
    local preview = Page.preview
    if P.Combat() or not (preview and preview.root:IsVisible()) then return end
    Page.selecting = true
    local sample, restricted = preview.selected, preview.restricted
    P.TooltipPreview.RevealSample(preview, field, true)
    -- Changing samples already paints. A toggle on the current sample also needs its rows rebuilt now.
    if sample == preview.selected and restricted == preview.restricted then P.TooltipPreview.Paint(preview) end
    Page.selecting = nil
    Page.lastSelected = preview.kit:Selected()
    Page.ui.inspectedKey = DetailPart(field)
    Page.ui:RefreshSelection()
end

-- A kind's tab shows that kind's sample; All tooltips keeps the shown sample. The position the
-- preview edits is one the tab's tooltips use; the toolbar's tab-bound entries follow.
local function ShowScope(preview, scope)
    local Preview = P.TooltipPreview
    if not Page.following and scope ~= ALL_SCOPE and Preview.KindOf(Preview.SAMPLES[preview.selected]) ~= scope then
        Preview.SelectSample(preview, Preview.KIND_SAMPLES[scope], scope == "unit" or scope == "creature")
    end
    if P.TooltipPositionPreview.EnsureSource(preview, scope) then Preview.Paint(preview) end
    P.TooltipPreviewLayout.Place(preview)
    preview.toolbar:Refresh()
end

function adapter.OnScope(scope)
    -- EditorShell's SetScope paints the shell after this. A preview element that follows its part to All tooltips
    -- opens the shared settings there, not the looks.
    if Page.looks then Page.looks.Follow(scope, Page.following, true) end
    if not Page.preview or P.Combat() then return end
    ShowScope(Page.preview, scope)
    if scope == "unit" and not Page.following then Page.ui.inspectedKey = "lines" end
    P.TooltipKinds.Refresh()
end

-- The tab a part opens on when the shown one lacks it: the shown sample's kind when the part is
-- one of its own, else the first tab that has it (All tooltips).
function adapter.ScopeFor(part)
    local preview, Preview = Page.preview, P.TooltipPreview
    local kind = preview and Preview.KindOf(Preview.SAMPLES[preview.selected])
    if kind and registry.HasScope(part.applies, kind) then return kind end
end

------------------------------------------------------------------ the preview column
-- A click on an element whose part the shown tab lacks switches to a tab that has it; the sample stays.
local function FollowScope(preview, handle)
    local key = handle and HandlePart(preview, handle)
    local part = key and registry.Part(key)
    if not part or registry.HasScope(part.applies, P.TooltipKinds.Current()) then return end
    local scope = adapter.ScopeFor(part)
    if not scope then
        for _, candidate in ipairs(registry.Scopes()) do
            if registry.HasScope(part.applies, candidate) then
                scope = candidate
                break
            end
        end
    end
    Page.following = true
    adapter.SetScope(scope)
    Page.following = nil
end

local function Hooks(shell, host)
    -- After a paint or a selection: the list and the inspector follow a changed selection only.
    function host.Refresh(preview)
        local selected = preview.kit:Selected()
        if not Page.selecting and selected ~= Page.lastSelected then
            -- A position without offsets takes the frame's handle away; its part stays open.
            local anchor = preview.anchorSurface
            local lost = not selected and Page.lastSelected == anchor and not anchor:IsShown()
            Page.lastSelected = selected
            shell.inspectedKey = lost and POSITION or nil
            FollowScope(preview, selected)
            shell:Paint()
            if not P.Combat() and preview.root:IsVisible() and LinesChanged(preview, host.LinesInspected()) then
                return P.TooltipPreview.Paint(preview)
            end
        end
        P.TooltipsPreviewGrips.Refresh(preview)
        P.TooltipLineOrder.Refresh(preview)
        preview.toolbar:Refresh()
    end
    -- The whole tooltip is inspected on All tooltips (its scale is there): nothing selected in the
    -- preview and no part picked in the list.
    function host.WholeInspected()
        return P.TooltipKinds.Current() == ALL_SCOPE and (shell.inspectedKey == nil or shell.inspectedKey == Global())
    end
    function host.OpenHandle(spec)
        local part = SpecPart(Page.preview, spec)
        return part ~= nil and mod.nav.SelectPart(part, { tab = "all" }) ~= false
    end
    function host.LinesInspected()
        local part = mod.inspector.Part(shell)
        return part ~= nil and part.key == "lines"
    end
    function host.AnchorEditing()
        local part = mod.inspector.Part(shell)
        return part ~= nil and part.key == "position"
    end
end

-- EditorShell.Attach's preview: the column frame with the tooltip preview in it.
function Page.Preview(shell, parent, skin)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(420, 600)
    local host = { ctx = shell.ctx, header = frame, width = 420 }
    host.visibleHeight = function() return shell.previewColumn:GetHeight() end
    host.onHeight = function(height) P.EditorShell.PreviewHeight(shell, height) end
    Hooks(shell, host)
    Page.lastSelected = nil
    Page.preview = P.TooltipPreview.Build(host, skin)
    -- Maximize builds its own copy of the page: the copy that shows is the one the editor drives. The editor's body,
    -- not the preview frame: that one stays hidden while the look tab shows (TooltipsLooks.lua).
    local preview = Page.preview
    shell.body:HookScript("OnShow", function()
        Page.ui, Page.preview, Page.lastSelected = shell, preview, preview.kit:Selected()
        if not P.Combat() then ShowScope(preview, P.TooltipKinds.Current()) end
    end)
    P.TooltipsPreviewGrips.Attach(Page.preview)
    P.TooltipLineOrder.Attach(Page.preview)
    P.TooltipPreviewLayout.Place(Page.preview)
    P.TooltipsPreviewGrips.Refresh(Page.preview)
    return { frame = frame, preview = Page.preview }
end
