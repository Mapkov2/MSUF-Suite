local _, P = ...

local View, Positions = {}, P.Suite.TooltipPositions
P.TooltipPositionPreview = View
local Tr = P.Tr
local ID, SECTION = "tooltipDetails", "suite_skin_tooltip_source_positions"
local DEFAULT_SOURCE = "default"
-- The old Position by source section id (favourites, links): the registry's legacy table places it.
P.TooltipSourcesSection = SECTION

local function NewDetailHandle(preview, open, name, level)
    local handle = CreateFrame("Button", nil, preview.body)
    handle:SetFrameLevel(preview.stage:GetFrameLevel() + level)
    handle.spec = { "detailRow", "Details" }
    handle.open = function() return open(preview, handle.spec) end
    handle:Hide()
    preview.kit:Add(name, handle)
    P.HM.SkipHistoryCheckpoint(handle)
    return handle
end

function View.BuildDetailHandles(preview, open)
    preview.detailHandles = {}
    for i = 4, #preview.rows do
        local row = preview.rows[i]
        local handle = NewDetailHandle(preview, open, "detailRow" .. i, 36)
        handle:SetPoint("TOPLEFT", row[1], "TOPLEFT")
        handle:SetPoint("TOPRIGHT", row[2], "TOPRIGHT")
        handle:SetHeight(19)
        preview.detailHandles[i] = handle
    end
    -- The second element of a shared row: the class icon at the end of the Unit status row.
    preview.partHandle = NewDetailHandle(preview, open, "detailPart", 37)
    preview.partHandle:SetSize(16, 19)
end

-- The label of a detail row's key: its entry in the lines list (a Tooltip details line, or the
-- line another module adds: its module switch), else the Tooltip details rule.
local function RowLabel(key)
    if not key then return nil end
    local registry = P.EditorRegistry.Get("tooltipAppearance")
    local record = registry.Setting(ID .. ":" .. key) or registry.Setting(key .. ":enabled")
    if record and record.label then return record.label, key end
    local rule = P.catalog[ID].rules[key]
    if rule then return rule.label end
end

local function PaintDetailHandle(handle, key, visible)
    local label, module = RowLabel(key)
    if label then handle.spec[2], handle.spec[3], handle.spec.module = label, key, module end
    handle:SetShown(visible and label ~= nil)
end

function View.PaintDetailHandles(preview, visible)
    local shared
    for i = 4, #preview.rows do
        PaintDetailHandle(preview.detailHandles[i], preview.rowSettings[i], visible)
        shared = shared or preview.rowAlias[i] and i
    end
    local part = preview.partHandle
    if not (shared and visible) then return part:Hide() end
    part:ClearAllPoints()
    part:SetPoint("TOPRIGHT", preview.rows[shared][2], "TOPRIGHT")
    PaintDetailHandle(part, preview.rowAlias[shared], true)
end

-- The sources whose position the shown tab edits (the groups of the position part): the default
-- position on All tooltips, else the kind's own sources, in the registry's order.
function View.SourcesOf(scope)
    local registry, list = P.EditorRegistry.Get("tooltipAppearance"), {}
    local _, defaultBits = registry.Setting(ID .. ":anchor")
    if registry.HasScope(defaultBits, scope) then list[1] = DEFAULT_SOURCE end
    for _, source in ipairs(Positions.sources) do
        local _, bits = registry.Setting(ID .. ":" .. source.mode)
        if registry.HasScope(bits, scope) then list[#list + 1] = source.id end
    end
    return list
end

function View.SourceLabel(source)
    return source == DEFAULT_SOURCE and "Default position" or Positions.byID[source].label
end

-- The source a Position setting key belongs to ("tooltipDetails:unitFrameAnchor" -> "unitFrame"), or nil.
function View.SourceOfKey(key)
    if key == ID .. ":anchor" then return DEFAULT_SOURCE end
    local id = key:match("^" .. ID .. ":(%a+)Anchor$")
    return id and Positions.byID[id] and id or nil
end

-- A tab whose sources lack the shown one edits its first source (true when it changed).
function View.EnsureSource(preview, scope)
    local sources = View.SourcesOf(scope)
    for _, source in ipairs(sources) do
        if source == preview.positionSource then return false end
    end
    preview.positionSource = sources[1]
    return true
end

local anchorPrefixes = { [2] = "cursor", [3] = "fixed" }
local corners = {
    { "BOTTOMRIGHT", -1, 1 }, { "BOTTOMLEFT", 1, 1 },
    { "TOPRIGHT", -1, -1 }, { "TOPLEFT", 1, -1 },
}

-- The key an "Anchor point" row edits now: the cursor's corner while its position is Cursor, else its own key.
local cursorKeys = { growth = { mode = "anchor", cursor = 2, key = "cursorPoint" } }
for _, source in ipairs(Positions.sources) do
    cursorKeys[source.direction] = { mode = source.mode, cursor = 3, key = source.point }
end
function View.PointKey(key)
    local point = cursorKeys[key]
    return point and P.Get(ID, point.mode) == point.cursor and point.key or key
end

function View.Mode(preview, read)
    read = read or P.Get
    local global = P.TooltipAnchorMode(read)
    if not P.Available(ID) or not P.Get(ID, "enabled") then return end
    local source = Positions.byID[preview.positionSource]
    local mode = source and read(ID, source.mode)
    if not mode or mode <= 1 then return global end
    if mode > 2 then return mode - 1, source end
end

function View.Keys(preview)
    local source = preview.anchorSource
    if source then return source.x, source.y end
    local prefix = anchorPrefixes[preview.anchorMode]
    if prefix then return prefix .. "X", prefix .. "Y" end
end

function View.Read(preview)
    local x, y = View.Keys(preview)
    if x then return P.Get(ID, x), P.Get(ID, y) end
    return 0, 0
end

function View.IsAnchor(preview, handle)
    return handle ~= nil and handle == preview.anchorSurface
end

function View.CanMove(preview)
    return preview.anchorMode ~= nil and (preview.positionSource == "default" or preview.anchorSource ~= nil)
end

function View.Clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, math.floor(value + .5)))
end
local Clamp = View.Clamp

function View.Write(preview, x, y)
    local mode, source = View.Mode(preview)
    if P.Combat() or not preview.root:IsVisible() or not View.CanMove(preview)
        or preview.anchorMode ~= mode or preview.anchorSource ~= source
        or not (P.Suite.Finite(x) and P.Suite.Finite(y)) then return false end
    local xKey, yKey = View.Keys(preview)
    if not xKey then return false end
    local rules = P.catalog[ID].rules
    return P.SetMany(ID, { [xKey] = Clamp(x, rules[xKey].min, rules[xKey].max),
        [yKey] = Clamp(y, rules[yKey].min, rules[yKey].max) })
end

local function Projection(preview)
    local x, y = View.Keys(preview)
    local rules = P.catalog[ID].rules
    local source = preview.anchorSource
    local corner = preview.anchorMode == 3 and (corners[P.PreviewValue(ID, source and source.direction or "growth")] or corners[1])
    local padding = preview.anchorMode == 4 and 44 or 24
    local scale = preview.displayScale or 1
    local roomX = math.max(1, preview.stage:GetWidth() - preview.frame:GetWidth() * scale - padding)
    local roomY = math.max(1, preview.stage:GetHeight() - (preview.frame:GetHeight() + (preview.footerHeight or 0)) * scale - padding)
    local divisor = corner and 1 or 2
    return roomX / (rules[x].max * divisor), roomY / (rules[y].max * divisor), corner
end

-- The tooltip corner at the cursor and the signs its offsets carry (positive = away from the cursor).
local function CursorCorner(preview)
    local source = preview.anchorSource
    return corners[P.PreviewValue(ID, source and source.point or "cursorPoint")] or corners[2]
end

local function ParentSide(preview)
    return Positions.sides[P.PreviewValue(ID, preview.anchorSource.side)] or Positions.sides[1]
end

-- MSUF's own unit-frame tooltip anchor (host setting unitTooltipAnchor), which places unit-frame
-- tooltips while Tooltip details is off: shown while the Unit frames position part is inspected.
local function HostAnchor(preview)
    if preview.positionSource ~= "unitFrame" or P.TooltipDetailsEnabled() or not P.TooltipPreview.AnchorEditing(preview) then
        return nil
    end
    if preview.sampleField == "unitTooltipAnchor" then return preview.sampleValue end
    local host = P.Suite.HostBridge.UnitFrameTooltipAPI()
    return host and host.GetUnitFrameTooltipSetting("unitTooltipAnchor") or nil
end

-- The cursor of the cursor modes: the tooltip's `point` sits at the cursor plus the offsets, so the marker
-- stays put while the offsets move the frame.
local function PlaceCursor(preview, shown, point, dx, dy)
    local cursor = preview.cursorMarker
    if not cursor and not shown then return end
    if not cursor then
        cursor = preview.stage:CreateTexture(nil, "OVERLAY")
        cursor:SetSize(20, 20)
        cursor:SetTexture("Interface\\CURSOR\\Point")
        preview.cursorMarker = cursor
    end
    cursor:SetShown(shown)
    if not shown then return end
    cursor:ClearAllPoints()
    cursor:SetPoint("TOPLEFT", preview.frame, point, -dx, -dy)
end

local function PlaceUnanchored(preview, frame, scale, footer)
    local host = HostAnchor(preview)
    PlaceCursor(preview, host == "CURSOR", "BOTTOMLEFT", 0, 0)
    if host and host ~= "CURSOR" then
        -- MSUF's fixed position and Blizzard's default both sit in a screen corner.
        P.PreviewCanvas.Anchor(preview.viewZoom, frame, "BOTTOMRIGHT", preview.stage, "BOTTOMRIGHT", -12 / scale, (12 + footer) / scale, scale)
        return
    end
    P.PreviewCanvas.Anchor(preview.viewZoom, frame, "CENTER", preview.stage, "CENTER", 0, footer / (2 * scale), scale)
end

function View.Place(preview, x, y)
    local frame, marker = preview.frame, preview.positionReference
    frame:ClearAllPoints()
    local scale = preview.displayScale or 1
    local footer = (preview.footerHeight or 0) * scale
    marker:SetShown(preview.anchorMode == 4)
    if not preview.anchorMode then return PlaceUnanchored(preview, frame, scale, footer) end
    local sx, sy, corner = Projection(preview)
    if x == nil then x, y = View.Read(preview) end
    local cursor = preview.anchorMode == 2 and CursorCorner(preview)
    if cursor then x, y = x * cursor[2], y * cursor[3] end
    PlaceCursor(preview, cursor ~= false, cursor and cursor[1], x * sx, y * sy)
    if corner then
        P.PreviewCanvas.Anchor(preview.viewZoom, frame, corner[1], preview.stage, corner[1],
            corner[2] * (12 + math.abs(x) * sx) / scale,
            (corner[3] * (12 + math.abs(y) * sy) + (corner[3] == 1 and footer or 0)) / scale, scale)
    elseif preview.anchorMode == 4 then
        local side = ParentSide(preview)
        marker:ClearAllPoints()
        P.PreviewCanvas.Anchor(preview.viewZoom, marker, side[1], preview.stage, side[1],
            side[1] == "LEFT" and 20 or side[1] == "RIGHT" and -20 or 0,
            side[1] == "BOTTOM" and 20 + footer or side[1] == "TOP" and -20 or footer / 2)
        local dx, dy = side[1] == "RIGHT" and -x or x, side[1] == "TOP" and -y or y
        frame:SetPoint(side[1], marker, side[2], dx * sx / scale, dy * sy / scale)
    else
        P.PreviewCanvas.Anchor(preview.viewZoom, frame, "CENTER", preview.stage, "CENTER", x * sx / scale, (y * sy + footer / 2) / scale, scale)
    end
end

-- The whole tooltip's scale in percent (100 while Tooltip visibility is off).
function View.Scale()
    if not P.Available("tooltipVisibility") or not P.Get("tooltipVisibility", "enabled") then return 100 end
    return P.Get("tooltipVisibility", "scale")
end

function View.ClampScale(value)
    local rule = P.catalog.tooltipVisibility.rules.scale
    return Clamp(value, rule.min, rule.max)
end

function View.WriteScale(preview, value)
    if P.Combat() or not preview.root:IsVisible() or not P.Available("tooltipVisibility")
        or not P.Get("tooltipVisibility", "enabled") or not P.Suite.Finite(value) then return false end
    return P.Set("tooltipVisibility", "scale", View.ClampScale(value))
end

-- The offsets after a move of (dx, dy) on the canvas, or of that many units (`units`).
function View.Drag(preview, dx, dy, units)
    local x, y = View.Read(preview)
    local sx, sy, corner = Projection(preview)
    if units then sx, sy = 1, 1 end
    local xKey, yKey = View.Keys(preview)
    local rules = P.catalog[ID].rules
    if corner then
        local signX, signY = x == 0 and corner[2] or (x < 0 and -1 or 1), y == 0 and corner[3] or (y < 0 and -1 or 1)
        x = signX * Clamp(math.abs(x) + dx * corner[2] / sx, 0, rules[xKey].max)
        y = signY * Clamp(math.abs(y) + dy * corner[3] / sy, 0, rules[yKey].max)
    else
        if preview.anchorMode == 4 then
            local side = ParentSide(preview)
            if side[1] == "RIGHT" then dx = -dx end
            if side[1] == "TOP" then dy = -dy end
        elseif preview.anchorMode == 2 then
            local cursor = CursorCorner(preview)
            dx, dy = dx * cursor[2], dy * cursor[3]
        end
        x = Clamp(x + dx / sx, rules[xKey].min, rules[xKey].max)
        y = Clamp(y + dy / sy, rules[yKey].min, rules[yKey].max)
    end
    return x, y
end

local function TrackInput(preview, input)
    if not input then return end
    input:HookScript("OnEditFocusGained", function()
        preview.axisProfile, preview.axisDatabase = P.ProfileGuard(), preview.skin.DB
        preview.axisMode = preview.anchorMode
    end)
    input:HookScript("OnHide", function() preview.axisProfile, preview.axisDatabase, preview.axisMode = nil, nil, nil end)
end

function View.BuildSelection(preview, movable, read, write, barPrefix, sizeField)
    local M = P.M
    if not M.PreviewSelectionBar then return end
    local selection = M.PreviewSelectionBar.Create(preview.stage, {
        Tr = Tr, Theme = function() return P.T end,
        HandleList = function() return preview.kit.list end,
        HandleLabel = function(handle)
            local size = sizeField(handle)
            return size == "height" and "Header height" or size == "iconSize" and "Icon size" or handle.spec[2]
        end,
        IsPlaced = function(handle) return movable(preview, handle) end,
        ReadOffsets = function(_, handle) return read(preview, handle) end,
        WriteOffsets = function(_, handle, x, y, reason)
            if reason == "PREVIEW_EXACT_OFFSET" and not (preview.axisProfile and preview.axisProfile()
                and preview.axisDatabase == preview.skin.DB
                and (not View.IsAnchor(preview, handle) or preview.axisMode == View.Mode(preview))) then return false end
            if movable(preview, handle) then return write(preview, x, y, handle) end
        end,
        NudgeDelta = function(_, dx, dy) return preview.kit:Nudge(dx, dy) end,
        ResetOffsets = function(_, handle)
            if not movable(preview, handle) then return false end
            if View.IsAnchor(preview, handle) then
                local x, y = View.Keys(preview)
                local rules = P.catalog[ID].rules
                return View.Write(preview, rules[x].default, rules[y].default)
            end
            if handle == preview.scaleButton then return write(preview, 100, 0, handle) end
            local size = sizeField(handle)
            if size then return write(preview, preview.skin.Defaults.theme.tooltipLayout[size], 0, handle) end
            if barPrefix(handle) then return write(preview, 0, 0, handle) end
            return write(preview, 10, 0)
        end,
        OpenSettings = function(_, handle) return (handle.openSize or handle.open)() end,
        SelectHandle = function(_, handle) preview.kit:Select(handle) return true end,
    })
    P.PreviewInteraction.DropOpenSettings(selection)
    preview.selection = selection
    selection:Hide()
    TrackInput(preview, selection.axisX.edit)
    TrackInput(preview, selection.axisY.edit)
end

