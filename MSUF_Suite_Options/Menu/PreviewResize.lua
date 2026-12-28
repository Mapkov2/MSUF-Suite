local _, P = ...
-- The shared resize grips of the Suite previews (pattern v2 item 8: size is
-- edited in the preview, never with a slider). Page-agnostic like
-- PreviewSnap.lua: the page says which keys a handle resizes; the controller
-- draws the grips, runs the gesture and calls the page's write once.
--
--   local grips = P.PreviewResize.New({
--       layer = canvas,              -- grips' parent; it clips them
--       spec = function(handle) return spec or nil end,
--       combat = function() end,     -- refusal test (default P.Combat)
--       begin = function(handle) end,            -- the page blocks its paints
--       finish = function(handle, wrote) end,    -- the page repaints
--   })
--   grips:Attach(handle)   after every selection change (nil hides them); it
--                          re-anchors only when the handle changes
--   grips:Cancel()         Escape, combat, a hide: back, no write
--   grips:Hide()           cancel and hide (selection cleared, compact strip)
--   grips.active           the gesture in progress (nil while idle)
--   grips.grips, grips.tag the 8 grip buttons and the value tag (built on the
--                          first resizable selection, once per preview)
-- spec (the page's, per handle):
--   mode   "wh": width and/or height (bars); "uniform": one value (icon size,
--          font size, size %), corner grips keep the shape
--   axes   "xy" | "x" | "y" (wh): which sizes have a key
--   apart  (wh, optional) each size is a setting of its own: a side grip passes nil
--          for the size it does not drag to clamp, text and write, so what is
--          stored there stays (a 0 = automatic, a value next to the Look's)
--   grow   { fx, fy }: the point that stays fixed, as fractions of the handle
--          (0 / .5 / 1). Default: the handle's first point (CENTER grows on
--          both sides, no X/Y write). SetAllPoints proxies pass { .5, .5 }.
--   live   "size" (SetSize, default) or "scale" (SetScale: text, % rows)
--   read() -> w, h (wh, handle units; nil for an axis without key) or value
--          (uniform; a 0 = "inherit" value resolved to the drawn size first)
--   usesAlt   true if free changes the clamped size or its tag (including the limit color)
--   clamp(a, b, free, tolerance) -> a', b', atLimit, onLook: rounded to the
--          setting's step and clamped to its min/max; pulls toward the Look
--          value within `tolerance` (in the value's units) unless free (Alt)
--   text(a, b) -> the value tag ("W 226 · H 14", "Size 24", "Font 13", "120%")
--   write(a, b) -> one P.SetMany (one history step); the page repaints
--   step(a, b) (optional) after the handle is placed for a new value: what
--          follows the size live (a custom aura group's icons), no repaint
--   edges  (uniform, optional) a "wh" spec of its own for the edge grips: a
--          second size of the part (an icon's height in percent) beside the
--          corners' uniform value
-- Performance: no OnUpdate while idle. During a gesture one OnUpdate on the
-- grip resizes the handle directly (no repaint) and updates the tag only when
-- its value, Look marker or limit color changes.
local Resize = {}
P.PreviewResize = Resize
local Controller = {}
Controller.__index = Controller
local T, Tr = P.T, P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion
local GRIP, HIT, SMALL, TAG_GAP, LOOK_PIXELS = 5, 4, 18, 6, 4
local AMBER = { 1, .72, .25, 1 }
local GRIPS = {
    { "TOPLEFT", 0, 1 }, { "TOP", .5, 1 }, { "TOPRIGHT", 1, 1 }, { "RIGHT", 1, .5 },
    { "BOTTOMRIGHT", 1, 0 }, { "BOTTOM", .5, 0 }, { "BOTTOMLEFT", 0, 0 }, { "LEFT", 0, .5 },
}
local FRACTION = { TOPLEFT = { 0, 1 }, TOP = { .5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, .5 }, CENTER = { .5, .5 },
    RIGHT = { 1, .5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { .5, 0 }, BOTTOMRIGHT = { 1, 0 } }

-- The fractions of an anchor point name (CENTER for an unknown one).
function Resize.Fraction(point)
    local fraction = FRACTION[point] or FRACTION.CENTER
    return fraction[1], fraction[2]
end

-- A region's rectangle in screen pixels and its effective scale.
function Resize.ScreenRect(region)
    local left, bottom, width, height = region:GetRect()
    local scale = region:GetEffectiveScale()
    if not (tonumber(left) and tonumber(bottom) and tonumber(width) and tonumber(height) and tonumber(scale)) then return end
    return left * scale, bottom * scale, width * scale, height * scale, scale
end
local ScreenRect = Resize.ScreenRect

local function Grow(handle, spec)
    if spec.grow then return spec.grow[1], spec.grow[2] end
    return Resize.Fraction(handle:GetNumPoints() > 0 and handle:GetPoint(1) or "CENTER")
end

function Resize.New(opts)
    return setmetatable({ opts = opts or {} }, Controller)
end

function Controller:Blocked()
    local combat = self.opts.combat or P.Combat
    return combat and combat() or false
end

local function BuildTag(self, layer)
    local tag = PixelLayoutRegion(CreateFrame("Frame", nil, layer))
    tag:SetSize(40, 16)
    local back = tag:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(tag)
    back:SetColorTexture(.04, .06, .09, .92)
    tag.text = T.Font(tag, "GameFontHighlightSmall", "", T.colors.text)
    tag.text:SetPoint("CENTER", tag, "CENTER")
    tag:Hide()
    self.tag = tag
end

local function BuildGrip(self, layer, def, color)
    local grip = PixelLayoutRegion(CreateFrame("Button", nil, layer))
    grip:SetSize(GRIP, GRIP)
    grip:SetHitRectInsets(-HIT, -HIT, -HIT, -HIT)
    local edge = grip:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(grip)
    edge:SetColorTexture(0, 0, 0, .9)
    local fill = grip:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", grip, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(color[1], color[2], color[3], 1)
    grip.point, grip.gx, grip.gy = def[1], def[2], def[3]
    grip:EnableMouse(true)
    P.M.AddTooltip(grip, Tr("Size"), Tr("Drag to resize this element."))
    grip:SetScript("OnMouseDown", function(_, button) self:Begin(grip, button) end)
    grip:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then self:Update(false, true) end end)
    grip:SetScript("OnHide", function() if self.active and self.active.grip == grip then self:Cancel() end end)
    grip:Hide()
    return grip
end

local function Build(self)
    local layer = self.opts.layer
    local color = T.colors.accent or T.colors.text or { 1, 1, 1, 1 }
    self.grips = {}
    for index, def in ipairs(GRIPS) do self.grips[index] = BuildGrip(self, layer, def, color) end
    BuildTag(self, layer)
end

-- Which grips a part shows: the free edges of each axis with a key, the
-- corners where both are free (uniform: corners only). A part smaller than
-- SMALL screen pixels keeps one grip, so its body can still be dragged.
local function Shows(spec, grip, fx, fy, small)
    local gx, gy = grip.gx, grip.gy
    local uniform, axes = spec.mode == "uniform", spec.axes or "xy"
    if small then
        local cx, cy = fx <= .5 and 1 or 0, fy >= .5 and 0 or 1
        if not uniform and axes == "x" then cy = .5 elseif not uniform and axes == "y" then cx = .5 end
        return gx == cx and gy == cy
    end
    local freeX, freeY = gx ~= fx, gy ~= fy
    local edge = gx == .5 or gy == .5
    if uniform and edge and spec.edges then return Shows(spec.edges, grip, fx, fy, false) end
    if uniform then return not edge and freeX and freeY end
    local useX, useY = axes ~= "y", axes ~= "x"
    if gy == .5 then return useX and freeX end
    if gx == .5 then return useY and freeY end
    return useX and useY and freeX and freeY
end

function Controller:SetSuppressed(hidden)
    self.suppressed = hidden == true
    if self.active or not self.grips then return end
    if self.suppressed then
        for _, grip in ipairs(self.grips) do
            if grip:IsShown() then grip:Hide() end
        end
    elseif self.handle and self.spec then
        self:Attach(self.handle)
    end
end

function Controller:Attach(handle)
    if not self._highlightRegistered and self.opts.layer then
        self._highlightRegistered = true
        local interaction = P.PreviewInteraction
        if interaction and interaction.RegisterResizeGrips then
            interaction.RegisterResizeGrips(self.opts.layer, self)
        end
    end
    if self.active and self.active.handle ~= handle then self:Cancel() end
    local spec = handle and handle:IsShown() and self.opts.spec(handle) or nil
    self.handle, self.spec = handle, spec
    if not spec then
        for _, grip in ipairs(self.grips or {}) do if grip:IsShown() then grip:Hide() end end
        return false
    end
    if not self.grips then Build(self) end
    local fx, fy = Grow(handle, spec)
    local _, _, width, height = ScreenRect(handle)
    local small = width and (width < SMALL or height < SMALL)
    local level = handle:GetFrameLevel() + 2
    for _, grip in ipairs(self.grips) do
        local shown = not (self.suppressed and not self.active) and Shows(spec, grip, fx, fy, small)
        if shown and grip.anchored ~= handle then
            grip:ClearAllPoints()
            grip:SetPoint("CENTER", handle, grip.point)
            grip.anchored = handle
        end
        if shown and grip:GetFrameLevel() ~= level then grip:SetFrameLevel(level) end
        if grip:IsShown() ~= shown then grip:SetShown(shown) end
    end
    return true
end

function Controller:Hide()
    self:Cancel()
    return self:Attach(nil)
end

function Controller:Begin(grip, button)
    if button ~= "LeftButton" or self.active or not self.spec or self:Blocked() then return end
    local handle, spec = self.handle, self.spec
    if spec.edges and (grip.gx == .5 or grip.gy == .5) then spec = spec.edges end
    local l, b, w, h, es = ScreenRect(handle)
    local pl, pb = ScreenRect(handle:GetParent())
    local x, y = GetCursorPosition()
    if not (l and pl and tonumber(x) and tonumber(y)) or w <= 0 or h <= 0 then return end
    local a0, b0 = spec.read()
    if spec.mode == "uniform" then
        if not a0 or a0 <= 0 then return end
    else
        a0, b0 = a0 or w / es, b0 or h / es
    end
    local points = {}
    for index = 1, handle:GetNumPoints() do points[index] = { handle:GetPoint(index) } end
    local fx, fy = Grow(handle, spec)
    -- A side grip leaves the other dimension alone.
    local ux, uy = grip.gx ~= .5 and grip.gx - fx or 0, grip.gy ~= .5 and grip.gy - fy or 0
    if spec.apart then a0, b0 = ux ~= 0 and a0 or nil, uy ~= 0 and b0 or nil end
    -- l / bottom: the handle's screen rect; a / b are the spec's two values while dragging.
    local g = { grip = grip, handle = handle, spec = spec, x = x, y = y, l = l, bottom = b, w = w, h = h, es = es,
        pl = pl, pb = pb, points = points, width = handle:GetWidth(), height = handle:GetHeight(),
        scale = handle:GetScale(), fx = fx, fy = fy, a0 = a0, b0 = b0, ux = ux, uy = uy }
    if spec.usesAlt then g.altDown = IsAltKeyDown end
    g.ia, g.ib = spec.clamp(a0, b0, true, 0)
    self.active = g
    if self.opts.begin then self.opts.begin(handle) end
    self.tag:SetFrameLevel(grip:GetFrameLevel() + 1)
    self.tag.value = nil
    grip:SetScript("OnUpdate", function() self:Update() end)
    self:Update(true)
end

-- The candidate size of the gesture: a grip at fraction g moves its edge by
-- the cursor's travel; the size changes by travel / (g - fixed), so a centred
-- part grows by twice the travel. Corner grips of a uniform part scale by the
-- mean of both axes.
local function Compute(g, x, y, free)
    local spec, es, ux, uy = g.spec, g.es, g.ux, g.uy
    local dx, dy = (x - g.x) / es, (y - g.y) / es
    local gw, gh = ux ~= 0 and dx / ux or 0, uy ~= 0 and dy / uy or 0
    if spec.mode == "uniform" then
        local sum, count = 0, 0
        if ux ~= 0 then sum, count = sum + gw * es / g.w, count + 1 end
        if uy ~= 0 then sum, count = sum + gh * es / g.h, count + 1 end
        local k = 1 + (count > 0 and sum / count or 0)
        local tolerance = g.a0 * LOOK_PIXELS / math.max(g.w, g.h)
        local value, _, limit, look = spec.clamp(g.a0 * k, nil, free, tolerance)
        local ratio = value / g.a0
        return g.w * ratio, g.h * ratio, value, nil, limit, look
    end
    local a0, b0 = g.a0, g.b0
    local a, b, limit, look = spec.clamp(a0 and a0 + gw, b0 and b0 + gh, free, LOOK_PIXELS / es)
    return a and math.max(1, g.w + (a - a0) * es) or g.w, b and math.max(1, g.h + (b - b0) * es) or g.h, a, b, limit, look
end

-- The live drawing: the fixed point stays, the rest follows; no repaint.
local function Place(g, width, height)
    local handle = g.handle
    local left = g.l + g.fx * (g.w - width)
    local bottom = g.bottom + g.fy * (g.h - height)
    local scale = g.es
    if g.spec.live == "scale" then
        local ratio = width / g.w
        handle:SetScale(g.scale * ratio)
        scale = g.es * ratio
    end
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMLEFT", handle:GetParent(), "BOTTOMLEFT", (left - g.pl) / scale, (bottom - g.pb) / scale)
    if g.spec.live ~= "scale" then handle:SetSize(width / g.es, height / g.es) end
    g.gripX, g.gripY = left + g.grip.gx * width, bottom + g.grip.gy * height
end

local function PlaceTag(self, g)
    local tag, grip = self.tag, g.grip
    local left, bottom, width, height, scale = ScreenRect(self.opts.layer)
    local dx, dy, below = 0, 0, false
    if left then
        local x, y = (g.gripX - left) / scale, (g.gripY - bottom) / scale
        local half = tag:GetWidth() / 2
        dx = math.max(half, math.min(x, width / scale - half)) - x
        local gap, h = grip:GetHeight() / 2 + TAG_GAP, tag:GetHeight()
        below = y + gap + h > height / scale
        local base = below and y - gap - h or y + gap
        dy = math.max(0, math.min(base, height / scale - h)) - base
    end
    if g.below == below and g.tagX == dx and g.tagY == dy then return end
    g.below, g.tagX, g.tagY = below, dx, dy
    tag:ClearAllPoints()
    if below then tag:SetPoint("TOP", grip, "BOTTOM", dx, dy - TAG_GAP)
    else tag:SetPoint("BOTTOM", grip, "TOP", dx, dy + TAG_GAP) end
end

local function Restore(g)
    local handle = g.handle
    handle:ClearAllPoints()
    for _, point in ipairs(g.points) do handle:SetPoint(unpack(point)) end
    if g.spec.live == "scale" then handle:SetScale(g.scale) end
    handle:SetSize(g.width, g.height)
end

local function PaintTag(self, g, limit, look)
    local tag = self.tag
    if not tag.value or tag.atLimit ~= limit then
        tag.atLimit = limit
        local color = limit and AMBER or T.colors.text or AMBER
        tag.text:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    end
    -- Different percentages can draw the same pixel height.
    local text = g.spec.text(g.a, g.b)
    if look then text = Tr("%s · Look", true):format(text) end
    if tag.value == text then return end
    tag.value = text
    P.SetTranslatedText(tag.text, text)
    tag:SetWidth(math.ceil(tag.text:GetStringWidth() or 0) + 10)
    tag:Show()
    return true
end

function Controller:Update(first, released)
    local g = self.active
    if not g then return end
    if self:Blocked() then return self:Cancel() end
    released = released or (not first and not IsMouseButtonDown("LeftButton"))
    local x, y = GetCursorPosition()
    local free
    if x == g.cx and y == g.cy then
        -- Only a changed unsnapped size can respond to Alt.
        if g.free ~= nil then free = g.altDown() end
        if free == g.free then
            if released then return self:Finish(true) end
            if self.smart then self.smart.Update(self.smartOwner, 0, 0, true) end
            return
        end
    end
    -- Snapping must not start a resize or change the value when the cursor returns.
    local width, height, a, b, limit, look = Compute(g, x, y, true)
    if not first and (a ~= g.ia or b ~= g.ib) then
        if not g.started then
            g.started = true
            local interaction = P.PreviewInteraction
            if interaction and not released then interaction.BeginResize(self, g.handle) end
        end
        if g.spec.usesAlt then
            if free == nil and g.altDown then free = g.altDown() end
            if not free then width, height, a, b, limit, look = Compute(g, x, y, false) end
        end
    else
        free = nil
    end
    g.cx, g.cy, g.free = x, y, free
    if released then
        g.a, g.b = a, b
        return self:Finish(true)
    end
    local moved = a ~= g.a or b ~= g.b or first
    if moved then
        g.a, g.b = a, b
        Place(g, width, height)
        local step = g.spec.step
        if step then step(a, b) end
    end
    if self.smart then self.smart.Update(self.smartOwner, 0, 0, true) end
    if PaintTag(self, g, limit, look) or moved then PlaceTag(self, g) end
end

-- Mouse-up writes once (one history step); a cancel only restores.
function Controller:Finish(commit)
    local g = self.active
    if not g then return false end
    self.active = nil
    if self.smart then
        self.smart.End(self.smartOwner)
        self.smart, self.smartOwner = nil, nil
    end
    g.grip:SetScript("OnUpdate", nil)
    self.tag:Hide()
    Restore(g)
    local wrote = false
    if commit and g.started and not self:Blocked() and (g.a ~= g.ia or g.b ~= g.ib) then
        wrote = g.spec.write(g.a, g.b) ~= false
    end
    if self.opts.finish then self.opts.finish(g.handle, wrote) end
    return wrote
end

function Controller:Cancel() return self:Finish(false) end
