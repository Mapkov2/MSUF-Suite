local _, P = ...
-- The meter preview's shared preview tools (pattern v2 items 8-9), wired from
-- DamageMeterPreviewMeta.lua:
--   resize grips  Menu/PreviewResize.lua on the selected element: HANDLES[id].resize (wh or
--                 uniform; "0 = use" reads the inherited size, cap = the runtime's clamp; the
--                 window keeps its top-left while unanchored: w*X += dW, w*Y -= dH). One
--                 P.SetMany per gesture. The window: Shift + a corner grip sets its scale
--                 (resize.scale; the grips change while Shift is held, MODIFIER_STATE_CHANGED is
--                 registered only while the window is selected); in a raid and in its sample it sizes
--                 its width only (Rows in raids decides the height). Values in columns: the edge grip on the left
--                 separator of each column sets its width (resize.edges, rateColumn, percentColumn).
--   layer         MSUF's layer overview (Menu/PreviewLayerMenu.lua): HANDLES[id].layer (-1 = Auto draws at
--                 the runtime's auto level), from the toolbar's layer icon and the inspector's Layer chip
--   motion        Menu/PreviewMotion.lua: the header and floating timers tick (1 s, tenths with
--                 Show tenths) and the sample bars grow (repainted once per Update interval in
--                 combat) through S.DamageMeterTickMenuPreview; armed only while the preview
--                 shows, out of combat, and the rows or a timer are drawn, or the meter windows
--                 on the screen show the sample (S.DamageMeterPreview: All windows every window,
--                 a window tab its window; on after each paint, off when the driver stops)
-- Nothing runs while idle: the grips' OnUpdate exists during a gesture only, the motion
-- driver only while the preview shows something that moves.
local Geometry = {}
P.DamageMeterPreviewGeometry = Geometry
local ID = "damageMeter"
local Tr, Window = P.Tr, P.DamageMeterWindow
local TEXT_TAGS = { width = "W %d", height = "H %d", size = "Size %d", scale = "Scale %d%%" }
-- IconLayout places automatic row parts a few detail levels above the bar,
-- within its layer. The bar itself follows the preview's selected window.
function Geometry.AutoLayer(key, config)
    if key ~= "barsLayer" and config.barsLayer and config.barsLayer > 0 then return config.barsLayer end
    return math.max(0, config["w" .. Window.Selected() .. "Layer"] or 0)
end

local function Rule(key) return P.catalog[ID].rules[key] end
local function Meta(handle)
    local meta = P.DamageMeterPreviewMeta
    return handle and handle.metaId and meta.HANDLES[handle.metaId] or nil
end
local function Resolve(preview, key)
    if key and key:sub(1, 2) == "w*" then return "w" .. preview.selected() .. key:sub(3) end
    return key
end

local function Clamp(key, value)
    local rule = Rule(key)
    local step = rule.step or 1
    value = math.floor(value / step + .5) * step
    local clamped = math.max(rule.min or value, math.min(rule.max or value, value))
    return clamped, clamped ~= value
end

local function Grow(resize)
    local by = resize.growBy and P.DamageMeterPreviewMeta.GROW[resize.growBy]
    local fixed = by and by[P.Get(ID, resize.growBy)]
    return fixed or resize.grow
end

-- Rows in raids decide the window's height: in the "In a raid" sample, and in every sample while the player is in one.
function Geometry.RaidHeight(preview)
    return preview.win ~= nil and preview.win.raidRows ~= nil
end

-- Value columns (number format Columns) on the handle's row (Rows.lua StyleValueColumns).
local function Columns(handle)
    local row = handle and handle.previewRow
    return row ~= nil and row.columns == true
end
Geometry.Columns = Columns

------------------------------------------------------------------ resize
local function WriteWindow(preview, values, wKey, hKey, w, h)
    local index = preview.selected()
    if P.Get(ID, "w" .. index .. "AnchorWindow") ~= 1 then return end
    local xKey, yKey = "w" .. index .. "X", "w" .. index .. "Y"
    -- A scale-only profile variant keeps the saved pair in its base scale; a size counts in the shown one.
    local win = preview.win
    if win.resolveScreenOffsets then win:resolveScreenOffsets() end
    local unit = win.previewOffsetScale and win.previewZoom / win.previewOffsetScale or 1
    if wKey then values[xKey] = Clamp(xKey, P.Get(ID, xKey) + (w - P.Get(ID, wKey)) * unit) end
    if hKey then values[yKey] = Clamp(yKey, P.Get(ID, yKey) - (h - P.Get(ID, hKey)) * unit) end
end

local function WHSpec(preview, handle, resize)
    local wKey, hKey = Resolve(preview, resize.width), Resolve(preview, resize.height)
    local axes = resize.axes
    if handle.metaId == "body" and Geometry.RaidHeight(preview) then axes, hKey = "x", nil end
    return {
        mode = "wh", axes = axes, grow = Grow(resize), live = "size",
        read = function() return wKey and P.Get(ID, wKey) or nil, hKey and P.Get(ID, hKey) or nil end,
        clamp = function(w, h)
            local wl, hl
            if wKey then w, wl = Clamp(wKey, w) end
            if hKey then h, hl = Clamp(hKey, h) end
            return w, h, wl or hl, false
        end,
        text = function(w, h)
            if wKey and hKey then return Tr("W %d · H %d", true):format(w, h) end
            return Tr(TEXT_TAGS[wKey and "width" or "height"]):format(wKey and w or h)
        end,
        write = function(w, h)
            if P.Combat() then return false end
            local values = {}
            if wKey then values[wKey] = w end
            if hKey then values[hKey] = h end
            if handle.metaId == "body" then WriteWindow(preview, values, wKey, hKey, w, h) end
            return P.SetMany(ID, values) ~= false
        end,
    }
end

local function UniformSpec(preview, resize, handle)
    local key = Resolve(preview, resize.size)
    local entry = { field = "size", key = key, inherit = resize.inherit, cap = resize.cap }
    local edges = resize.edges and Columns(handle)
        and WHSpec(preview, handle, { axes = "x", width = resize.edges.width, grow = { 1, .5 } }) or nil
    local tag = key:find("Scale$") and TEXT_TAGS.scale or TEXT_TAGS.size
    return {
        edges = edges,
        mode = "uniform", grow = Grow(resize), live = resize.live == "scale" and "scale" or "size",
        read = function() return P.MeterPreviewProperties.Read(entry) end,
        clamp = function(value)
            local limit
            value, limit = Clamp(key, value)
            local cap = resize.cap and P.Get(ID, resize.cap)
            if cap and value > cap then value, limit = cap, true end
            return value, nil, limit, false
        end,
        text = function(value) return Tr(tag):format(value) end,
        write = function(value)
            if P.Combat() then return false end
            return P.SetMany(ID, { [key] = value }) ~= false
        end,
    }
end

-- Shift + a corner grip on the window: its scale (the corners keep the top-left).
local function Shifted() return IsShiftKeyDown() == true end

function Geometry.Spec(preview, handle)
    local meta = Meta(handle)
    local resize = meta and not meta.screen and not meta.selectOnly and meta.resize
    if not resize or preview.screenMode or not handle:IsVisible() then return nil end
    if meta.window and not Window.OwnTab() then return nil end
    if resize.scale and Shifted() then
        return UniformSpec(preview, { size = resize.scale, live = "scale", grow = resize.grow }, handle)
    end
    if resize.mode == "uniform" then return UniformSpec(preview, resize, handle) end
    return WHSpec(preview, handle, resize)
end

-- While a handle with a Shift size is selected, the grips follow the Shift key; the event is
-- registered only then (and never during a gesture's own re-attach).
local function WatchShift(preview, handle)
    local meta = Meta(handle)
    local wanted = meta and meta.resize and meta.resize.scale and not preview.screenMode and handle:IsVisible()
    local watch = preview.shiftWatch
    if not watch then
        if not wanted then return end
        watch = CreateFrame("Frame", nil, preview.viewport)
        watch:SetScript("OnEvent", function(_, _, key)
            if key and not key:find("SHIFT") then return end
            if preview.grips and not preview.grips.active then Geometry.Refresh(preview) end
        end)
        watch:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
        preview.shiftWatch = watch
    end
    if wanted then watch:RegisterEvent("MODIFIER_STATE_CHANGED") else watch:UnregisterAllEvents() end
end

function Geometry.Attach(preview)
    preview.grips = P.PreviewResize.New({
        layer = preview.viewport,
        spec = function(handle) return Geometry.Spec(preview, handle) end,
        combat = function() return preview.inCombat or P.Combat() end,
        finish = function(_, wrote) if not wrote then preview.paint() end end,
    })
    Geometry.Motion(preview)
end

-- After a selection change or a paint: the grips follow the selected element.
function Geometry.Refresh(preview)
    local grips = preview.grips
    if not grips or grips.active then return end
    local handle = preview.viewport._selectedHandle
    WatchShift(preview, handle)
    grips:Attach(handle and Geometry.Spec(preview, handle) and handle or nil)
end

------------------------------------------------------------------ layer menu
function Geometry.LayerInfo(preview, handle)
    local meta = Meta(handle)
    local layer = meta and meta.layer
    if not layer or meta.window and not Window.OwnTab() then return nil end
    local key = Resolve(preview, layer.key)
    local value = P.Get(ID, key) or -1
    local parent = value <= 0 and not meta.window and Geometry.AutoLayer(key, P.S.Config(ID))
    return P.PreviewLayerMenu.Number(key, value, parent)
end

local function Candidates(preview)
    local list = {}
    for _, handle in ipairs(preview.handles) do
        if handle:IsVisible() and Meta(handle) and Meta(handle).layer then list[#list + 1] = handle end
    end
    return list
end

-- The selected element's layer for MSUF's layer overview (nil while it has none): a window part is the
-- selected window's, the rows' parts are shared by every window.
function Geometry.LayerOptions(preview)
    local selected = preview.viewport._selectedHandle
    if not selected or not Geometry.LayerInfo(preview, selected) then return nil end
    return {
        module = ID, selected = selected, candidates = function() return Candidates(preview) end,
        layer = function(handle) return Geometry.LayerInfo(preview, handle) end,
        label = function(handle) return Tr(handle._label or "") end,
        scope = function(handle)
            local meta = Meta(handle)
            return meta and meta.window and Tr("Window %d"):format(preview.selected()) or Tr("All windows")
        end,
        select = function(handle) P.MeterPreviewEditor.Select(preview, handle) end,
        write = function(handle, value)
            local info = Geometry.LayerInfo(preview, handle)
            if info and not P.Combat() then P.SetMany(ID, { [info.key] = value }) end
        end,
    }
end

-- The Suite's own layer menu (an older host).
function Geometry.OpenLayer(preview, button)
    local opts = not P.Combat() and Geometry.LayerOptions(preview)
    return opts and P.PreviewLayerMenu.Open(button, opts) or false
end

------------------------------------------------------------------ motion
-- The sample fight runs from 95 s while the rows (bars grow) or a timer are drawn, and while the
-- meter windows on the screen show it; nothing ticks otherwise (the Screen view, a breakdown
-- without a timer).
local function Moving(preview)
    local win = preview.win
    if win and preview.screenSample then return true end
    if not win or preview.screenMode then return false end
    if not win.detailsSample then return true end
    local c = win.menuConfig or P.S.Config(ID)
    local header = c.headerVisible ~= false and c.combatTime and c.headerTimer and not win.hideHeaderTimer and not win.overall
    return header or win.previewTimerShown == true
end
Geometry.Moving = Moving

-- The meter windows on the screen show the sample of the shown tab: every window on All
-- windows, the tab's window on a window tab. `on` false ends it. Retail only: on WoW Forever
-- the windows on the screen keep their live data while the page is open.
local function ScreenSample(preview, on)
    local show = not P.Suite.Client.isForever and P.S.DamageMeterPreview
    if not show then return end
    if on then on = Window.OwnTab() and Window.Selected() or true end
    preview.screenSample = show(on) and on or false
end

function Geometry.Motion(preview)
    -- The driver stops when the preview hides (page, menu) and when combat starts.
    local motion = P.PreviewMotion.New(preview.viewport, { fps = 10, paused = function() return not Moving(preview) end,
        rest = function() ScreenSample(preview, false) end })
    preview.motion, preview.clock = motion, 95
    motion:Track("sample", function(dt)
        local tick = P.S.DamageMeterTickMenuPreview
        if not tick then return false end
        preview.clock = preview.clock + dt
        if preview.clock >= 3600 then preview.clock = 95 end
        if tick(preview.win, preview.clock, preview.clock - 95) then P.MeterPreviewEditor.Anchors(preview) end
        return true
    end)
end

-- After a paint: the windows on the screen follow the shown tab, and the driver arms while
-- something moves and disarms otherwise.
function Geometry.AfterPaint(preview)
    ScreenSample(preview, preview.viewport:IsVisible())
    if preview.motion then preview.motion:Refresh() end
    Geometry.Refresh(preview)
end
