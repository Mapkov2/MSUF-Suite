local _, P = ...
-- The Tooltips preview's resize grips (pattern v2: every visible size is edited in the preview):
-- the shared controller (Menu/PreviewResize.lua) on the header (height), the item or spell icon
-- (size), the bar values (font size; 0 = the font's own size, resolved to the drawn size
-- first), the health and resource bars (width in percent of the frame, height) and the whole
-- tooltip (its scale; the grips sit on the frame's corners while the whole tooltip is inspected).
-- The exact values are the selection bar's fields; a bar's width and height have theirs under it
-- (Grips.RefreshFields, P.PreviewFields). One write on release or per typed value (one history
-- step); no OnUpdate while idle, no repaint during a gesture.
local Tr, Keys, Kit = P.Tr, P.TooltipsKeys, P.SkinPageKit
local Grips = {}
P.TooltipsPreviewGrips = Grips

local function Card(preview) return preview.card end

local function Clamp(preview, field, value)
    local low, high = Card(preview).Range(field)
    value = math.floor((tonumber(value) or 0) + 0.5)
    local clamped = math.max(low or value, math.min(high or value, value))
    return clamped, clamped ~= value
end

local function HeaderSpec(preview)
    return { mode = "wh", axes = "y", grow = { .5, 1 },
        read = function() return nil, Card(preview).Setting("height") end,
        clamp = function(a, b)
            local value, limit = Clamp(preview, "height", b)
            return a, value, limit
        end,
        text = function(_, b) return Tr("H %d"):format(b or 0) end,
        write = function(_, b) return Keys.SetCard("height", b) end }
end

local function UniformSpec(preview, field, label, grow, read, low)
    return { mode = "uniform", grow = grow, live = field == "iconSize" and "size" or "scale",
        read = read or function() return Card(preview).Setting(field) end,
        clamp = function(a)
            local value, limit = Clamp(preview, field, a)
            if low and value < low then value, limit = low, true end
            return value, nil, limit
        end,
        text = function(a) return Tr(label):format(a or 0) end,
        write = function(a) return Keys.SetCard(field, a) end }
end

-- A bar's width is a percent of the frame (100 = edge to edge less 2 px each side) and grows on
-- both sides; its height grows down. With "Fit bars to the tooltip" the width has no grip.
local function BarSpec(preview, handle, prefix)
    local card = Card(preview)
    local fit = Grips.Fitted(preview, handle)
    local function Unit() return math.max(1, preview.frame:GetWidth() - 4) / 100 end
    local function Percent(a)
        return Clamp(preview, prefix .. "Width", a / Unit())
    end
    return { mode = "wh", axes = fit and "y" or "xy", grow = { .5, 1 },
        read = function()
            return not fit and card.Setting(prefix .. "Width") * Unit() or nil, card.Setting(prefix .. "Height")
        end,
        clamp = function(a, b)
            local height, limitH = Clamp(preview, prefix .. "Height", b)
            if fit or not a then return a, height, limitH end
            local width, limitW = Percent(a)
            return width * Unit(), height, limitW or limitH
        end,
        text = function(a, b)
            if fit then return Tr("H %d"):format(b or 0) end
            return Tr("W %d · H %d", true):format(Percent(a or 0), b or 0)
        end,
        write = function(a, b)
            local width = fit and card.Setting(prefix .. "Width") or Percent(a)
            return Kit.Change(preview.skin, handle.spec[2], "theme.tooltipLayout." .. prefix .. "Size", function()
                return card.SetUnitBarSize(prefix, width, b)
            end)
        end }
end

-- The whole tooltip's scale (percent): the corner grips scale the frame about its centre.
local function ScaleSpec(preview)
    local Position = P.TooltipPositionPreview
    return { mode = "uniform", grow = { .5, .5 },
        read = function() return Position.Scale(preview, true) end,
        clamp = function(a)
            local value = Position.ClampScale(a)
            return value, nil, value ~= math.floor(a + 0.5)
        end,
        text = function(a) return ("%d%%"):format(a or 0) end,
        write = function(a) return Position.WriteScale(preview, a) end }
end

-- The drawn size of a bar value when 0 selects the font's own size.
local function TextSize(preview, id, key)
    local stored = Card(preview).Setting(key)
    if tonumber(stored) and stored > 0 then return stored end
    local text = preview.vitals and preview.vitals[id]
    local size = text and select(2, text:GetFont())
    return math.floor((size or 12) + 0.5)
end

local BARS = { health = "unitHealth", power = "unitPower" }

function Grips.Fitted(preview, handle)
    return BARS[handle.spec[1]] ~= nil and preview.card.Setting("unitBarsFit") == true
end

-- The grip spec of a selected handle, or nil (no size of its own, or it cannot change now).
function Grips.Spec(preview, handle)
    if not handle or not handle.spec or P.Combat() then return nil end
    if handle == preview.scaleButton then return preview.movable(preview, handle) and ScaleSpec(preview) or nil end
    local id = handle.spec[1]
    if id == "header" and preview.header.frame:IsShown() then return HeaderSpec(preview) end
    if id == "icon" and handle.spec[4] == "iconSize" then return UniformSpec(preview, "iconSize", "Size %d", { 0, .5 }) end
    if id == "healthText" or id == "powerText" then
        local key = handle.spec[4] .. "Size"
        return UniformSpec(preview, key, "Font %d", { .5, .5 }, function() return TextSize(preview, id, key) end, 6)
    end
    if BARS[id] and preview.movable(preview, handle) then return BarSpec(preview, handle, BARS[id]) end
end

------------------------------------------------------------------ exact bar sizes
-- A selected health or resource bar: its width (percent of the frame) and height as number fields
-- under the selection bar; the width only while "Fit bars to the tooltip" is off (as its grip).
local SIDES, SIDE_LABELS = { "Width", "Height" }, { Width = "Bar width", Height = "Bar height" }
local SIDE_UNITS = { Width = P.PreviewFields.PERCENT }
-- The registry's name of a layout key (TooltipsRegistryData.lua): what P.PreviewFields.Reveal finds.
local LAYOUT = "skin:theme.tooltipLayout."

local function SizeData(preview, prefix, side, label)
    local card, key = Card(preview), prefix .. side
    local low, high = card.Range(key)
    local function Write(value)
        local width = side == "Width" and value or card.Setting(prefix .. "Width")
        local height = side == "Height" and value or card.Setting(prefix .. "Height")
        return Kit.Change(preview.skin, label, "theme.tooltipLayout." .. prefix .. "Size", function()
            return card.SetUnitBarSize(prefix, width, height)
        end)
    end
    local function Default() return preview.skin.Defaults.theme.tooltipLayout[key] end
    return { label = Tr(SIDE_LABELS[side]), unit = SIDE_UNITS[side], min = low, max = high, step = 1, keys = { LAYOUT .. key },
        get = function() return card.Setting(key) end,
        set = Write,
        enabled = function() return preview.root:IsVisible() end,
        changed = function() return card.Setting(key) ~= Default() end,
        reset = function() return Write(Default()) end }
end

local function SizeIds(preview, handle, fitted)
    local prefix = handle and handle.spec and BARS[handle.spec[1]]
    if not (prefix and handle:IsVisible() and preview.movable(preview, handle)) then return {} end
    local bar, ids = preview.sizeFields, {}
    for _, side in ipairs(SIDES) do
        if side == "Height" or not fitted then
            local id = prefix .. side
            if not bar.fields[id] then bar:Field(id, SizeData(preview, prefix, side, handle.spec[2])) end
            ids[#ids + 1] = id
        end
    end
    return ids
end

-- After a selection change or a paint: the selected bar's fields under the selection bar.
function Grips.RefreshFields(preview)
    local bar, selection = preview.sizeFields, preview.selection
    if not bar then return end
    local shown = selection and selection:IsShown()
    local handle = shown and preview.kit:Selected()
    local fitted = handle and Grips.Fitted(preview, handle) or false
    local ids = shown and SizeIds(preview, handle, fitted) or {}
    if shown and (bar.fitted or false) ~= fitted then
        bar.fitted = fitted
        selection.axisX:SetShown(not fitted)
    end
    bar:ClearAllPoints()
    if shown then bar:SetPoint("TOPLEFT", selection, "BOTTOMLEFT", 0, -4) end
    preview.fieldsHeight = bar:ShowFields(ids, preview.availableWidth or 300)
    P.TooltipPreviewLayout.Declare(preview)
end

function Grips.Attach(preview)
    if preview.grips then return preview.grips end
    preview.sizeFields = P.PreviewFields.New(preview.ui.ctx, preview.center, { columns = P.PreviewFields.Columns })
    preview.grips = P.PreviewResize.New({
        layer = preview.stage,
        spec = function(handle) return Grips.Spec(preview, handle) end,
        begin = function() preview.resizing = true end,
        finish = function(_, wrote)
            preview.resizing = nil
            if not wrote then P.TooltipPreview.Paint(preview) end
        end,
    })
    preview.root:HookScript("OnHide", function() preview.grips:Hide() end)
    return preview.grips
end

-- After a selection change or a paint: the grips follow the selected handle; with nothing
-- selected while the whole tooltip is inspected, they sit on the frame for its scale.
function Grips.Refresh(preview)
    local grips = preview.grips
    if not grips or grips.active then return end
    local handle = preview.kit:Selected()
    if not handle and preview.ui.WholeInspected() then handle = preview.scaleButton end
    grips:Attach(handle and handle:IsVisible() and Grips.Spec(preview, handle) and handle or nil)
    Grips.RefreshFields(preview)
end
