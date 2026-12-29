local _, P = ...
-- Cursor deltas follow Blizzard_SharedXML/InputUtil.lua on upstream/live
-- and upstream/forever: pixels divided by the preview's effective scale.
local E, ID = {}, "damageMeter"
P.MeterPreviewEditor = E
local M, HM, Tr = P.M, P.HM, P.Tr
local Properties, Window = P.MeterPreviewProperties, P.DamageMeterWindow
local DRAG_THRESHOLD = 2
-- The button group lies under the single buttons; selected, it rises above them to be dragged.
local GROUP_RISE = 8
local TEXT_ANCHORS = { leftSize = "LEFT", rightSize = "RIGHT", rank = "LEFT", titleSize = "LEFT", headerTimerSize = "RIGHT" }
local HIT_ORDER = { window = 0, header = 1, bars = 2, name = 4, value = 4, title = 5, timer = 5, floatingTimer = 5, details = 7,
    buttons = 6, icon = 6, tooltip = 9 }

local function Anchor(handle, force)
    local region, anchor = handle.previewRegion, handle.textAnchor
    if not anchor then
        if force then
            handle:ClearAllPoints()
            handle:SetAllPoints(region)
        end
        return
    end
    -- In value columns the total is a column: its handle spans the column (its edge is a grip).
    local row = handle.previewRow
    local width = row and row.columns == true and math.max(8, region:GetWidth())
        or math.max(8, math.min(region:GetWidth(), region:GetStringWidth()))
    local height = math.max(8, region:GetHeight())
    if not force and handle.hitWidth == width and handle.hitHeight == height then return end
    handle.hitWidth, handle.hitHeight = width, height
    handle:ClearAllPoints()
    handle:SetPoint(anchor, region, anchor, 0, 0)
    handle:SetSize(width, height)
end

-- A right-click or "Settings" on an element: its part's All settings in the inspector
-- (DamageMeterPreviewNav.lua).
function E.Open(preview, handle)
    local nav = P.DamageMeterPreviewNav
    if not (handle and nav) then return false end
    return nav.OpenAll(preview, handle) == true
end

-- The keys of the X and Y a handle's element stands at (nil: not placed now).
function E.PlacedKeys(preview, handle, config)
    local prefix = handle and handle.offsetPrefix
    if not prefix then return end
    if prefix == "screenWindow" then
        prefix = "w" .. preview.selected()
        local c = config or P.S.Config(ID)
        if c[prefix .. "AnchorWindow"] ~= 1 or preview.selected() > c.windowCount then return end
    elseif prefix == "screenTimer" then
        if P.Get(ID, "timerAnchor") ~= 1 then return end
        prefix = "timer"
    elseif prefix == "timerDock" and P.Get(ID, "timerAnchor") == 1 then
        return
    end
    return prefix .. "X", prefix .. "Y"
end

-- The keys a drag, the arrow keys and the selection bar write: a window's own place is edited on its
-- tab, not on All windows (its silhouette in the Screen view stays, PlacedKeys).
function E.Keys(preview, handle)
    local meta = handle and P.DamageMeterPreviewMeta.HANDLES[handle.metaId or ""]
    if meta and meta.window and not Window.OwnTab() then return nil end
    return E.PlacedKeys(preview, handle)
end
local Keys = E.Keys

local function Scale(preview, handle)
    if handle.positionScale then return handle.positionScale * preview.viewport:GetEffectiveScale() end
    return preview.stage:GetEffectiveScale()
end

local function DragCurrent(token, preview, handle)
    local x, y = Keys(preview, handle)
    return x and token.window == preview.selected() and token.current() and token.config == P.S.Config(ID)
        and token.key == x and token.scale == Scale(preview, handle) and token.x == P.Get(ID, x) and token.y == P.Get(ID, y)
end

local function UnclampDrag(value, original, correction, scale)
    if correction == 0 then return value end
    -- A fractional share added to a large offset can lose a few bits at exactly two pixels.
    if math.abs(value - original) * scale + 1e-6 < DRAG_THRESHOLD then return original end
    return value + correction
end

local function OffsetValues(preview, handle, x, y, token, values)
    if preview.inCombat or P.Combat() or not preview.viewport:IsVisible() or not handle:IsVisible() then return false end
    local xKey, yKey = Keys(preview, handle)
    if not xKey then return false end
    local rules = P.catalog[ID].rules
    local xr, yr = rules[xKey], rules[yKey]
    if token then
        x = UnclampDrag(x, token.x, token.clampedX, token.scale)
        y = UnclampDrag(y, token.y, token.clampedY, token.scale)
    end
    x = math.max(xr.min, math.min(xr.max, math.floor(x + .5)))
    y = math.max(yr.min, math.min(yr.max, math.floor(y + .5)))
    values[xKey], values[yKey] = x, y
    return true
end

-- dragged: the commit of a drag, which must still belong to the window, profile
-- and settings it began under. Arrows and the X/Y fields carry no such claim.
local function Write(preview, handle, x, y, dragged)
    local token = handle.dragToken
    if dragged and not (token and DragCurrent(token, preview, handle)) then return false end
    local values = {}
    return OffsetValues(preview, handle, x, y, dragged and token, values) and P.SetMany(ID, values) ~= false
end

local function Read(preview, handle)
    local xKey, yKey = Keys(preview, handle)
    if not xKey then return 0, 0 end
    return P.Get(ID, xKey), P.Get(ID, yKey)
end

-- What a selection changes besides the keyboard, which the kit hands over.
local function Selected(preview, handle, previous)
    local owner = preview.viewport
    local chrome = M.PreviewHelpers
    if chrome and chrome.RefreshSelectedLayerButtons then chrome.RefreshSelectedLayerButtons(preview, handle) end
    local group = preview.buttonGroup
    if group and group.restLevel then group:SetFrameLevel(group.restLevel + (handle == group and GROUP_RISE or 0)) end
    for _, target in ipairs(preview.handles) do
        P.PreviewInteraction.Outline(target, (target == handle or preview.kit:Grouped(target)) and target:IsVisible())
    end
    local previousSelectionHeight = preview.selectionHeight
    if M.PreviewSelectionBar then M.PreviewSelectionBar.Refresh(owner) end
    if preview.selection then preview.selection:SetShown(not handle or Keys(preview, handle) ~= nil) end
    P.PreviewInteraction.LayoutSelectionBar(preview.selection, preview.availableWidth)
    preview.selectionHeight = preview.selection and preview.selection:IsShown() and preview.selection:GetHeight() + 8 or 0
    local previousHeight = preview.propertiesHeight
    Properties.Refresh(preview)
    local geometry = P.DamageMeterPreviewGeometry
    if geometry then geometry.Refresh(preview) end
    -- The parts list and the settings follow a new selection, but not inside a paint or for a caller that paints them
    -- itself (DamageMeterPreviewNav.lua): painting counts both.
    if preview.painting == 0 and handle ~= previous and preview.onSelect then preview.onSelect(preview) end
    local selectionChanged = previousSelectionHeight ~= preview.selectionHeight
    if (previousHeight ~= preview.propertiesHeight or selectionChanged) and preview.ui.refreshPreview then preview.ui.refreshPreview() end
end

function E.Select(preview, handle)
    preview.kit:Select(handle)
end

-- Only a catalog clamp moves the projected origin beyond normal zoom rounding.
-- Add that displacement in saved units to the map edge correction.
local function ProjectionClamp(saved, projected, base, zoom)
    if math.floor(saved * base / zoom + .5) == projected then return 0 end
    return projected * zoom / base - saved
end

local function DragOrigin(preview, handle, token)
    token.clampedX, token.clampedY = handle.clampedX or 0, handle.clampedY or 0
    local win = preview.win
    local base = handle.offsetPrefix == "screenWindow" and win.previewOffsetScale
    if base and base > win.previewZoom then
        token.clampedX = token.clampedX + ProjectionClamp(token.x, win.previewX, base, win.previewZoom)
        token.clampedY = token.clampedY + ProjectionClamp(token.y, win.previewY, base, win.previewZoom)
    end
end

-- A drag that starts selects its element and remembers which window and
-- profile it began under; when it ends the handle goes back on its region.
local function Dragged(preview, handle, phase, moved, pending)
    if phase == "press" then
        -- Before the drag exists, as the old code did; the claim first, so the
        -- repaint a selection asks for finds it.
        local x, y = Read(preview, handle)
        handle.dragToken = { window = preview.selected(), config = P.S.Config(ID), current = P.ProfileGuard(), x = x, y = y,
            key = Keys(preview, handle), scale = Scale(preview, handle) }
        DragOrigin(preview, handle, handle.dragToken)
        if not pending then E.Select(preview, handle) end
        return
    end
    if phase == "start" then preview.snapper:Begin(handle) end
    if phase == "done" or phase == "cancel" then preview.snapper:End() end
    if phase == "done" and moved and pending then E.Select(preview, handle) end
    if phase == "done" or phase == "cancel" then handle.dragToken = nil end
    if phase == "stop" or phase == "cancel" then Anchor(handle, true) end
end

local function Follow(handle, dx, dy)
    local token = handle.dragToken
    if not token then return end
    local ratio = token.scale / handle:GetEffectiveScale()
    local region, point = handle.previewRegion, handle.textAnchor
    handle:ClearAllPoints()
    if point then
        handle:SetPoint(point, region, point, dx * ratio, dy * ratio)
    else
        handle:SetPoint("TOPLEFT", region, "TOPLEFT", dx * ratio, dy * ratio)
        handle:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", dx * ratio, dy * ratio)
    end
end

function E.Handle(preview, handle, region, prefix, label, layer, section, controlKey)
    handle.meterPreview, handle.previewRegion = preview, region
    handle.offsetPrefix, handle._label, handle._previewLayerKey = prefix ~= "window" and prefix or nil, label, layer
    handle.canMove = handle.offsetPrefix ~= nil
    handle.positionScale, handle.clampedX, handle.clampedY = false, 0, 0
    handle.previewSection = section
    handle.controlKey = controlKey
    handle.settingsKey = false
    handle.sizeSetting, handle.widthSetting, handle.heightSetting, handle.layerSetting, handle.defaultSizeSetting = false, false, false, false, false
    handle.textAnchor = TEXT_ANCHORS[controlKey]
    local priority = HIT_ORDER[layer]
    local top, base = P.S.OwnedElementLevel(30, 31) or 1120, P.S.OwnedElementLevel(0, 0) or 0
    handle:SetFrameLevel(preview.viewport:GetFrameLevel() + top - base + 32 + priority)
    Anchor(handle, true)
    preview.kit:Add(handle, handle, function() return Read(preview, handle) end,
        handle.canMove and function(x, y, dragged) return Write(preview, handle, x, y, dragged) end or nil,
        { select = false, follow = handle.canMove and Follow or nil, scale = function() return Scale(preview, handle) end,
            can = function() return handle:IsVisible() and Keys(preview, handle) ~= nil end })
    HM.SkipHistoryCheckpoint(handle)
end

-- The header buttons' group, in the sample: the slots the buttons stand in, counted from the
-- header's right edge as the window lays them out (Window.lua PositionHeaderText and
-- D.StyleHeader). A drag writes buttonsOffsetX/Y; its size is the shared headerIconSize.
function E.ButtonGroup(preview, win)
    local position = CreateFrame("Frame", nil, win.header)
    local group = P.PreviewCanvas.Jump(preview.ui, position, win.header, "suite_damageMeter_window")
    group.position = position
    E.Handle(preview, group, position, "buttonsOffset", "Header buttons", "buttons", "suite_damageMeter_window", "headerIconSize")
    group.restLevel, group.metaId = group:GetFrameLevel() - 3, "buttonGroup"
    group:SetFrameLevel(group.restLevel)
    preview.buttonGroup = group
    return group
end

function E.PlaceButtonGroup(preview, win)
    local group = preview.buttonGroup
    if not group then return end
    local c = win.menuConfig or P.S.Config(ID)
    local size, count = math.min(c.headerIconSize, c.headerHeight), 0
    for key, button in pairs(win.buttons) do
        if key ~= "sessionToggle" and button.configuredShown ~= false then count = count + 1 end
    end
    local toggle = win.buttons.sessionToggle
    local width = count * (size + 2) + (toggle and toggle.configuredShown and 12 or 0)
    local position = group.position
    position:ClearAllPoints()
    position:SetPoint("RIGHT", win.header, "RIGHT", -3 + c.buttonsOffsetX, c.buttonsOffsetY)
    position:SetSize(math.max(size, width - 2), size)
end

local function SelectionBar(preview)
    if not M.PreviewSelectionBar then return end
    local owner = preview.viewport
    owner._selectedHandle = false
    preview.selection = M.PreviewSelectionBar.Create(owner, {
        Tr = Tr, Theme = function() return P.T end,
        HandleList = function() return preview.handles end,
        HandleLabel = function(handle) return handle._label end,
        IsPlaced = function(handle) return handle:IsVisible() end,
        ReadOffsets = function(_, handle)
            return Read(preview, handle)
        end,
        WriteOffsets = function(_, handle, x, y) return Write(preview, handle, x, y) end,
        NudgeDelta = function(_, dx, dy) return preview.kit:Nudge(dx, dy) end,
        ResetOffsets = function(_, handle)
            local xKey, yKey = Keys(preview, handle)
            if not xKey then return false end
            local rules = P.catalog[ID].rules
            return Write(preview, handle, rules[xKey].default, rules[yKey].default)
        end,
        OpenSettings = function(_, handle) return E.Open(preview, handle) end,
        SelectHandle = function(_, handle)
            E.Select(preview, handle)
            return true
        end,
        UpdateHint = function() end,
    })
    P.PreviewInteraction.DropOpenSettings(preview.selection, nil, "Reset position")
    preview.selection:SetParent(owner:GetParent())
    preview.selection:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -8)
end

local function MeterMember(preview, handle)
    if not (handle and handle.canMove and handle:IsVisible()) then return end
    local xKey, yKey = Keys(preview, handle)
    if not xKey then return nil end
    for _, each in ipairs(preview.handles or {}) do
        if each.canMove and each:IsVisible() then
            local ex, ey = Keys(preview, each)
            if ex == xKey and ey == yKey then return each end
        end
    end
    return handle
end

-- The overlays are separate handles, but the window positions these parts relative to their group.
local OUTER = {
    nameOffset = "barsOffset", valueOffset = "barsOffset", iconOffset = "barsOffset",
    settingsOffset = "buttonsOffset", resetOffset = "buttonsOffset", sessionOffset = "buttonsOffset",
    typeOffset = "buttonsOffset", targetOffset = "buttonsOffset",
}
-- Capture includes drawn points only for mouse drags. A follower has no press
-- token of its own, so use its checked starting pair and its own map scale.
local function WriteGroup(preview, move, dx, dy)
    local values = {}
    for _, item in ipairs(move) do
        if item.mx ~= 0 or item.my ~= 0 then
            local handle, token = item.region
            if item.points and handle.positionScale then
                token = handle.dragToken
                if token then
                    if not DragCurrent(token, preview, handle) then return false end
                else
                    token = item
                    token.scale = Scale(preview, handle)
                    DragOrigin(preview, handle, token)
                end
            end
            -- Test the drawn displacement against the drag threshold before rounding each marker.
            local ix, iy = dx * item.ratio, dy * item.ratio
            if not token then ix, iy = math.floor(ix + .5), math.floor(iy + .5) end
            local x, y = item.x + ix * item.mx, item.y + iy * item.my
            if not OffsetValues(preview, handle, x, y, token, values) then return false end
        end
    end
    return next(values) ~= nil and P.SetMany(ID, values) ~= false
end

local function MeterGroup(preview)
    return P.PreviewGroup.Options(ID, {
        member = function(handle) return MeterMember(preview, handle) end,
        write = function(move, dx, dy) return WriteGroup(preview, move, dx, dy) end,
        rides = function(handle, set)
            local outer = OUTER[handle.offsetPrefix]
            if not outer then return false end
            for member in pairs(set) do if member.offsetPrefix == outer then return true end end
            return false
        end,
        limits = function(handle)
            local xKey, yKey = Keys(preview, handle)
            return P.catalog[ID].rules[xKey], P.catalog[ID].rules[yKey]
        end,
    })
end

function E.Build(preview)
    local owner = preview.viewport
    owner.meterPreview = preview
    preview.host = P.Suite.PreviewKit.NewHost(nil, { frame = owner })
    preview.arrowBindings = { ownerName = "MSUF_SuiteMeterPreview_NudgeOwner", activeName = "MSUF_SuiteMeterPreview_ActiveNudgeBox",
        buttonPrefix = "MSUF_SuiteMeterPreview_Nudge", onClick = function(_, dx, dy) return preview.kit:Arrow(dx, dy) end }
    preview.snapper = P.PreviewSnap.New({ layer = owner,
        targets = function(handle) return P.PreviewSnap.Targets(handle, preview.handles, owner) end })
    preview.kit = P.PreviewInteraction.Handles(preview.host, {
        snap = function(_, dx, dy, scale) return preview.snapper:Apply(dx, dy, scale) end,
        owner = owner, threshold = DRAG_THRESHOLD, pixels = true, rekey = true, bindings = preview.arrowBindings,
        combat = function() return preview.inCombat or P.Combat() end,
        -- Every element placed by its own X and Y joins a Shift-click group (Menu/PreviewGroup.lua).
        group = MeterGroup(preview),
        overlap = {
            label = function(handle) return handle._label end,
            groupKey = function(handle) return handle.metaId or handle end,
            select = function(handle) E.Open(preview, handle) end,
            hover = function(handle, entering)
                local marked = entering or owner._selectedHandle == handle or preview.kit:Grouped(handle)
                P.PreviewInteraction.Outline(handle, marked and handle:IsVisible())
            end,
        },
        tip = function(handle, entering)
            P.PreviewInteraction.Outline(handle, entering or owner._selectedHandle == handle or preview.kit:Grouped(handle))
            -- Mouseover-only header buttons show while the pointer is anywhere over the sample.
            local frame = preview.win and preview.win.frame
            P.MeterPreviewLayers.Hover(preview, entering or frame ~= nil and frame.IsMouseOver ~= nil and frame:IsMouseOver())
        end,
        -- Every click selects its element's part; the Fight button and the Current / Overall
        -- toggle also do what they do in the window (open the fight menu, switch the fight).
        click = function(handle, button, moved)
            if handle.openSample and button == "LeftButton" then
                E.Select(preview, handle)
                if not moved and not preview.inCombat and not P.Combat() then handle.openSample(handle) end
            elseif button == "RightButton" then
                E.Open(preview, handle)
            else
                E.Select(preview, handle)
            end
        end,
        drag = function(handle, phase, moved, pending) Dragged(preview, handle, phase, moved, pending) end,
        select = function(handle, previous) Selected(preview, handle, previous) end,
    })
    preview.handles = preview.kit.list
    P.PreviewGroup.Hint(owner, true)
    owner:SetScript("OnHide", function()
        owner:UnregisterAllEvents()
        E.Suspend(preview)
    end)
    owner:SetScript("OnShow", function()
        preview.inCombat = P.Combat()
        owner:RegisterEvent("PLAYER_REGEN_DISABLED")
        owner:RegisterEvent("PLAYER_REGEN_ENABLED")
        E.Select(preview, owner._selectedHandle)
    end)
    if owner:IsVisible() then
        owner:RegisterEvent("PLAYER_REGEN_DISABLED")
        owner:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    owner:SetScript("OnEvent", function(_, event)
        preview.inCombat = event == "PLAYER_REGEN_DISABLED"
        if preview.inCombat then E.Suspend(preview) else E.Refresh(preview) end
    end)
    SelectionBar(preview)
    Properties.Build(preview)
end

function E.Suspend(preview)
    preview.kit:Cancel()
    if preview.grips then preview.grips:Cancel() end
    for _, handle in ipairs(preview.handles) do handle:EnableKeyboard(false) end
    preview.kit.opts.focus(preview.viewport, nil, false)
    Properties.Refresh(preview)
end

-- After the live sample repainted its rows (growing values): the text handles follow their
-- text's width; nothing else is touched (not during a resize gesture, which places its handle).
function E.Anchors(preview)
    if preview.grips and preview.grips.active then return end
    for _, handle in ipairs(preview.handles) do
        if handle.textAnchor and handle:IsVisible() and not (preview.kit.drag and preview.kit.drag.entry.region == handle) then
            Anchor(handle)
        end
    end
end

function E.Refresh(preview)
    local drag = preview.kit.drag
    local active = drag and drag.entry.region
    if active and not (active.dragToken and DragCurrent(active.dragToken, preview, active) and active:IsVisible()) then
        preview.kit:Cancel()
        active = nil
    end
    for _, handle in ipairs(preview.handles) do
        if handle ~= active then Anchor(handle) end
    end
    local selected = preview.viewport._selectedHandle
    if selected and preview.win and preview.win.menuConfig and not selected:IsVisible() then return end
    E.Select(preview, selected and selected:IsVisible() and selected or nil)
end
