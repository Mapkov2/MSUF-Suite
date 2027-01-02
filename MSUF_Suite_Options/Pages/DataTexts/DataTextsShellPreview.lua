local _, P = ...
-- Size editing in the DataTexts preview (pattern v2: sizes only in the preview, never a slider):
-- the shared grips (Menu/PreviewResize.lua) on the selected element, per DataTextsPreviewMeta:
--   the whole bar (sample)  Width / Height edge and corner grips (a bar tab only); on a vertical bar
--                           the length is drawn upright, so the axes swap; full screen keeps its length
--   a place (Slot#)         its scale from a corner (%); its width share (Fixed width) from the edges
--   the bag medallion       its size from a corner (square)
--   Text                    the text size from a corner of the first place
-- The keys are the selected scope's: a shared key on All bars, the bar's own key on its tab.
-- One P.SetMany per gesture (one undo step); the preview repaints after it. Nothing runs while
-- idle: the grips' OnUpdate exists only during a drag.
local Tr = P.Tr
local ID = "dataTexts"
local Registry = P.DataTextsRegistry
local ShellPreview = {}
P.DataTextsShellPreview = ShellPreview

local function Rule(key) return key and P.catalog[ID].rules[key] or nil end

-- Rounds to the rule's step and keeps it in range; pulls to the Look value within tolerance.
-- least: the smallest value the element is drawn with, above the rule's own minimum.
local function Clamp(key, value, free, tolerance, least)
    local rule = Rule(key)
    if not (rule and value) then return value end
    local step = rule.step or 1
    value = math.floor(value / step + 0.5) * step
    local low, high = rule.min or value, rule.max or value
    if least then low = math.min(high, math.max(low, math.ceil(least / step) * step)) end
    local limited = value <= low or value >= high
    value = math.max(low, math.min(high, value))
    local look = not free and P.PreviewSnap.Enabled() and P.EditorShell.Module(ID).rows.LookValue(key)
    local onLook = false
    if type(look) == "number" and math.abs(look - value) <= (tolerance or 0) and not (least and look < low) then
        value, onLook = look, true
    end
    return value, limited, onLook
end

local function Write(values) return P.SetMany(ID, values) end

local function SampleSpec(preview)
    local bar = P.DataTextsShell.PreviewBar()
    if not bar then return nil end
    local prefix = "bar" .. bar
    local vertical = P.Get(ID, prefix .. "Vertical") == true
    local full = P.Get(ID, prefix .. "FullScreen") == true
    -- Drawn width / height keys: Width is the length along the bar.
    local wKey, hKey = prefix .. "Width", prefix .. "Height"
    if vertical then wKey, hKey = hKey, wKey end
    local axes = full and (vertical and "x" or "y") or "xy"
    if axes == "x" then hKey = nil elseif axes == "y" then wKey = nil end
    -- Fit text draws the bar at least as long as its text: a drag starts at that length, not at a shorter saved one.
    local function Least(key) return key == prefix .. "Width" and preview.entries and preview.entries.least or nil end
    local function Read(key)
        local least, value = Least(key), key and P.Get(ID, key) or nil
        return least and math.min(Rule(key).max, math.max(value, least)) or value
    end
    -- The size each axis of a drag starts with: one the drag does not change keeps its saved value.
    local startW, startH
    return { usesAlt = true, mode = "wh", apart = true, axes = axes, grow = { .5, .5 },
        read = function()
            local w, h = Read(wKey), Read(hKey)
            startW, startH = Clamp(wKey, w, true, 0, Least(wKey)), Clamp(hKey, h, true, 0, Least(hKey))
            return w, h
        end,
        clamp = function(a, b, free, tolerance)
            local w, wLimit, wLook = Clamp(wKey, a, free, tolerance, Least(wKey))
            local h, hLimit, hLook = Clamp(hKey, b, free, tolerance, Least(hKey))
            return w, h, wLimit or hLimit, wLook or hLook
        end,
        text = function(a, b)
            if a and b then return Tr("W %d \194\183 H %d", true):format(a, b) end
            return a and Tr("W %d"):format(a) or Tr("H %d"):format(b or 0)
        end,
        write = function(a, b)
            local values = {}
            if wKey and a and a ~= startW then values[wKey] = a end
            if hKey and b and b ~= startH then values[hKey] = b end
            return next(values) ~= nil and Write(values)
        end }
end

-- The place's width share (Fixed width): its drawn length follows its weight, so a drag scales the
-- weight by the drawn length (the other places rebalance on the repaint).
local function WeightSpec(key, vertical)
    local base, drawn
    return { usesAlt = true, mode = "wh", axes = vertical and "y" or "x", grow = { 0, 1 }, live = "size",
        read = function()
            base, drawn = P.Get(ID, key) or 100, nil
            return nil, nil
        end,
        clamp = function(a, b, free, tolerance)
            local length = vertical and b or a
            drawn = drawn or length
            local weight, limited, onLook = Clamp(key, base * length / math.max(1, drawn), free, (tolerance or 0) * base / drawn)
            local value = weight * drawn / math.max(1, base)
            if vertical then return a, value, limited, onLook end
            return value, b, limited, onLook
        end,
        text = function(a, b)
            local length = vertical and b or a
            return Tr("Width %d%%"):format(math.floor(base * (length or drawn) / math.max(1, drawn) + 0.5))
        end,
        write = function(a, b)
            local length = vertical and b or a
            local weight = Clamp(key, base * length / math.max(1, drawn), true)
            drawn = nil
            return Write({ [key] = weight })
        end }
end

local function UniformSpec(key, live, format, grow)
    if not Rule(key) then return nil end
    local link = P.LinkedText.Find(ID, key)
    if link and not link:Can(key) then return nil end
    return { usesAlt = true, mode = "uniform", grow = grow or { .5, .5 }, live = live,
        read = function() return P.LinkedText.Get(ID, key) end,
        clamp = function(a, _, free, tolerance)
            local value, limited, onLook = Clamp(key, a, free, tolerance)
            return value, nil, limited, onLook
        end,
        text = function(a) return Tr(format):format(a or 0) end,
        write = function(a)
            if link then return link:Set(key, a) end
            return Write({ [key] = a })
        end }
end

-- A style key on the selected scope: the shared key on All bars, the bar's own copy on its tab.
local function ScopeKey(key)
    local bar = Registry.Bar()
    return bar and P.Suite.DataTextBarStyleKey(bar, key) or key
end
ShellPreview.ScopeKey = ScopeKey

local function PlaceSpec(bar, slot)
    local block = "bar" .. bar .. "Slot" .. slot
    local spec = UniformSpec(block .. "Scale", "scale", "%d%%")
    if spec and P.Get(ID, "bar" .. bar .. "Layout") == P.Suite.DataTextLayout.EQUAL then
        spec.edges = WeightSpec(block .. "Weight", P.Get(ID, "bar" .. bar .. "Vertical") == true)
    end
    return spec
end

local function FirstPlace(preview)
    for _, button in ipairs(preview.slots or {}) do
        if button:IsShown() then return button end
    end
end

-- The handle the selection resizes and its spec, or nil.
local function Selected(ui)
    local preview, key = ui.preview, ui.inspectedKey
    if not preview then return nil end
    local bar = Registry.Bar()
    local slot = type(key) == "string" and tonumber(key:match("^place(%d+)$"))
    if slot then
        local button = bar and preview.slots and preview.slots[slot]
        if button and button:IsShown() then return button, PlaceSpec(bar, slot) end
        return nil
    end
    if key == "bagBadge" then
        local badge = preview.badge
        if badge and badge:IsShown() then return badge, UniformSpec(ScopeKey("bagBadgeSize"), "size", "Size %d", { 0, .5 }) end
        return nil
    end
    if key == "text" then
        local button = FirstPlace(preview)
        if button then return button, UniformSpec(ScopeKey("fontSize"), "scale", "Text size %d") end
        return nil
    end
    if key == nil and bar and preview.sample and preview.sample:IsShown() then return preview.sample, SampleSpec(preview) end
end

-- Puts the grips on the element the inspector selected (after every selection change and paint).
function ShellPreview.Refresh(ui)
    local grips = ui.dataTextGrips
    if not grips then return end
    local handle, spec = Selected(ui)
    ui.dataTextGripSpec = spec
    grips:Attach(spec and handle or nil)
end

function ShellPreview.Attach(ui)
    local preview = ui.preview
    if not preview then return end
    ui.dataTextGrips = P.PreviewResize.New({
        layer = preview.host,
        spec = function() return ui.dataTextGripSpec end,
        finish = function() preview:Refresh() end,
    })
    preview.host:HookScript("OnHide", function() ui.dataTextGrips:Cancel() end)
    ShellPreview.Refresh(ui)
end
