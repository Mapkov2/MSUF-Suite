local _, P = ...
local NS, S = P.NS, P.Suite
local M = {}
-- MSUF's icon skins (the Icon Skins page rows "Buffs" and "Debuffs": the
-- Player aura layout settings buffSkin and debuffSkin) on Blizzard's own
-- player buffs and debuffs, at Blizzard's size and layout, while Player aura
-- layout (PlayerAuras.lua, which paints them itself) is off.
--
-- Blizzard_BuffFrame (live 12.1.5 and Forever 1.60.1) makes every aura button
-- once, when it loads (AuraFrame_OnLoad: maxAuras buttons per frame); aura
-- updates only show, hide and refill them, and the grid layout (Edit Mode
-- too) scales a button and anchors its fixed 30x30 Icon again. A skin is
-- textures of the button around its Icon, so it follows all of that by
-- itself: every button is painted once, out of combat (enable, a choice on
-- the Icon Skins page, MSUF's report, Player aura layout going off), and no
-- aura update, layout or combat runs any code here. Private aura anchors
-- (isAuraAnchor), the deadly debuff and external defensives frames stay
-- Blizzard's. Side tables only; nothing is written onto Blizzard frames.
-- After a reload in combat the Suite starts its modules when combat ends (the
-- controller's rule, as for the action bars' skins), so the skins appear then:
-- painting in combat would make textures in combat.
--   painted  button -> { look, w, h } it shows
--   layers   native region -> its original draw layer and sublevel
local painted, layers = {}, {}
local yielded = false -- Player aura layout paints the buttons now
local waiting -- a frame that paints at the combat end
local IsSecret, IsForbidden = NS.IsSecret, NS.Safety.IsForbidden

local function Layer(region, target)
    if IsSecret(region) or not region or IsForbidden(region) or not region.SetDrawLayer then return end
    local before = layers[region]
    if target and not before then
        local layer, sublayer = region:GetDrawLayer()
        if IsSecret(layer) or IsSecret(sublayer) then return end
        layers[region] = { layer, sublayer or 0 }
        region:SetDrawLayer(target, 0)
    elseif not target and before then
        layers[region] = nil
        region:SetDrawLayer(before[1], before[2])
    end
end

-- AuraButtonArtTemplate puts Icon on BACKGROUND and the native dispel and
-- enchant borders on OVERLAY. Keep their colors above Icon, below the skin's
-- ARTWORK and gloss. Count and Symbol already draw above the gloss.
local function SetLayers(button, skin)
    Layer(button.Duration, skin and "OVERLAY")
    Layer(button.DebuffBorder, skin and "BORDER")
    Layer(button.TempEnchantBorder, skin and "BORDER")
end

-- One button at its Icon's size; a button that never showed a skin never
-- calls MSUF.
local function PaintLook(cache, button, icon, look, w, h)
    local shown = cache[button]
    if not (look or shown) then return end
    if shown and shown.look == look and shown.w == w and shown.h == h then return true end
    local skin = NS.HostBridge.PaintIconSkin(button, look, w, h, icon)
    cache[button] = skin and { look = look, w = w, h = h } or nil
    SetLayers(button, skin)
    return skin
end

local function NativeIcon(button)
    local icon, private = button.Icon, button.isAuraAnchor
    if not (IsSecret(private) or private or IsSecret(icon) or not icon or IsForbidden(icon)) then return icon end
end

-- Both layout owners share the fixed Blizzard button pool. Only change
-- masks on settings/load transitions, never in the native refill hooks.
local shaped = {}
local function Drawable(region)
    if not IsSecret(region) and region and not IsForbidden(region) then return region end
end

local function ShapeButton(button, shape)
    if not Drawable(button) or shaped[button] == shape then return end
    local icon = NativeIcon(button)
    if not icon then return end
    -- A temporary restriction must not cache an incomplete set of masks.
    local dispel, enchant = button.DebuffBorder, button.TempEnchantBorder
    if IsSecret(dispel) or IsSecret(enchant) or (dispel and IsForbidden(dispel))
        or (enchant and IsForbidden(enchant)) then return end
    NS.HostBridge.ApplyIconShape(button, shape or "RECTANGLE", icon, nil, icon, dispel, enchant)
    shaped[button] = shape
end

local function ShapeFrame(frame, shape)
    if not Drawable(frame) then return end
    for _, button in ipairs(frame.auraFrames or {}) do ShapeButton(button, shape) end
    ShapeButton(frame.ConsolidatedBuffs, shape)
end

-- Blizzard shows this texture only for TempEnchant and hides it on pool reuse.
-- Use the same styling pass as the row masks, never inspect aura identities.
local enchantColors = {}
local function EnchantBorders(c)
    local enabled = c and c.customEnchantBorder
    if not enabled then
        for border, saved in pairs(enchantColors) do
            if Drawable(border) then
                border:SetDesaturation(saved[5])
                border:SetVertexColor(saved[1], saved[2], saved[3], saved[4])
            end
            enchantColors[border] = nil
        end
        return
    end
    if not Drawable(BuffFrame) then return end
    local r, g, b = S.RGB(c.enchantColor)
    for _, button in ipairs(BuffFrame.auraFrames or {}) do
        local border = Drawable(button) and Drawable(button.TempEnchantBorder)
        if border and border.GetVertexColor and border.GetDesaturation then
            if not enchantColors[border] then
                local x, y, z, a = border:GetVertexColor()
                local saturation = border:GetDesaturation()
                if S.Finite(x) and S.Finite(y) and S.Finite(z) and S.Finite(a) and S.Finite(saturation) then
                    enchantColors[border] = { x, y, z, a, saturation }
                    border:SetDesaturation(1)
                end
            end
            if enchantColors[border] then border:SetVertexColor(r, g, b, c.enchantOpacity / 100) end
        end
    end
end

local function ShapeRows(on, config)
    if not NS.IsCombatLocked() then EnchantBorders(on and config) end
    local shape
    if on and NS.Shape and NS.ShapeArt then
        local family, size, lean = NS.Shape.Global()
        if family == "rounded" or family == "slanted" then shape = NS.ShapeArt.IconShape(family, lean, size) end
    end
    if (shape or next(shaped)) and not NS.IsCombatLocked() then
        ShapeFrame(BuffFrame, shape)
        ShapeFrame(DebuffFrame, shape)
    end
    return shape
end

-- Player aura layout's border around Blizzard's untouched icon: four solid edges on it, or the border texture with
-- its band outside. A shaped icon only shows a texture that fits it.
function P.PlayerAuraBorder(borders, button, icon, c, geometry, r, g, b)
    local border = borders[button]
    if not border then
        border = S.CreateFrame("Frame", nil, button)
        border:EnableMouse(false)
        border.edges = {}
        for index = 1, 4 do border.edges[index] = S.CreateTexture(border, nil, "OVERLAY") end
        border.surface = { owner = border, anchor = icon }
        borders[button] = border
    end
    local art, shape = NS.ShapeArt, shaped[button]
    local look = art and art.BorderLook(c.borderTexture, c.borderSize, shape or "RECTANGLE")
    local out = look and select(2, art.FitBorder(look, geometry.width + 2 * look.inset, geometry.height + 2 * look.inset, 1)) or 0
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", icon, "TOPLEFT", -out, out)
    border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", out, -out)
    local level = geometry.borderLevel
    if not level then
        local native = button:GetFrameLevel()
        if S.Finite(native) then level = look and look.place == "behind" and math.max(0, native - 1) or native + 1 end
    end
    if level then border:SetFrameLevel(level) end
    S.PlaceEdges(border.edges, border, look and 0 or c.borderSize, r, g, b, 1)
    if art then art.PaintBorder(border.surface, look, geometry.width + 2 * out, geometry.height + 2 * out, 1, r, g, b, 1) end
    border:SetShown(c.borderSize > 0 and (look ~= nil or not shape))
end

-- Retail 12.2 keeps no layout cache: its container holds the direction and the buttons it laid out.
local function NativeGrid(container)
    if IsSecret(container) or not container or IsForbidden(container) then return end
    local cache, buttons = container.currentGridLayoutInfo, container.layoutAuras
    if not IsSecret(cache) and type(cache) == "table" then return cache end
    if not IsSecret(buttons) and type(buttons) == "table" then return container end
end

local OPPOSITE = { TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" }

-- The slot edge that holds the icon, and the corner the grid grows from.
local function GridSides(grid)
    local horizontal, up, right = grid.isHorizontal, grid.addIconsToTop, grid.addIconsToRight
    if IsSecret(horizontal) or IsSecret(up) or IsSecret(right) then return end
    local row, column = up and "BOTTOM" or "TOP", right and "LEFT" or "RIGHT"
    return horizontal and row or column, row .. column
end

-- The loaded BuffFrame grid anchors the icon to its slot and the timer to the
-- opposite edge of the icon, including Edit Mode's vertical and upward layouts.
local function NativePoints(button, region, container)
    local cache = NativeGrid(container)
    if not cache or IsForbidden(button) then return end
    local icon = NativeIcon(button)
    if not icon then return end
    local point = GridSides(cache)
    if not point then return end
    if region == icon then return { { n = 5, point, button, point, 0, 0 } } end
    local duration = button.Duration
    if not IsSecret(duration) and region == duration then
        return { { n = 5, point, icon, OPPOSITE[point], 0, 0 } }
    end
end

-- Restore a single captured region before returning the row to Blizzard's grid.
local function Put(region, setter, values)
    if values then region[setter](region, unpack(values, 1, values.n)) end
end
local function RestoreRegion(region, state)
    state.timerOf = nil
    if NS.Safety.IsForbidden(region) then return end
    local points = state.points
    if state.nativeContainer then
        points = NS.Safety.CanAnchor(region)
            and (NativePoints(state.nativeButton, region, state.nativeContainer) or points)
        if points and NS.Safety.IsForbidden(points[1][2]) then points = nil end
    end
    if points and not state.reanchored then
        local clear = region.ClearAllPointsBase or region.ClearAllPoints
        local set = region.SetPointBase or region.SetPoint
        clear(region)
        for _, point in ipairs(points) do set(region, unpack(point, 1, point.n)) end
    end
    Put(region, "SetSize", state.size)
    Put(region, "SetScale", state.scale)
    Put(region, "SetAlpha", state.alpha)
    Put(region, "SetTexCoord", state.coords)
    Put(region, "SetFont", state.font)
    Put(region, "SetTextColor", state.color)
    Put(region, "SetShadowColor", state.shadow)
    Put(region, "SetShadowOffset", state.shadowOffset)
end

local function AnchorNative(button, region, container)
    region = Drawable(region)
    local points = region and NS.Safety.CanAnchor(region) and NativePoints(button, region, container)
    if not points then return end
    region:ClearAllPoints()
    region:SetPoint(unpack(points[1], 1, 5))
end

-- Blizzard's 12.2 grid anchors a slot only when its button changes, so the buttons it laid out while
-- the Suite owned them get their cells here. The container itself is only read.
local function RestoreCells(container)
    local edge, corner = GridSides(container)
    local perLine, gap, scale = container.iconStride, container.iconPadding, container.iconScale
    if not edge or not NS.Safety.CanAnchor(container) or IsSecret(perLine) or IsSecret(gap) or IsSecret(scale) then return end
    local horizontal = container.isHorizontal
    local width, height = horizontal and 30 or 60, horizontal and 40 or 30
    perLine, gap = math.max(perLine or 1, 1), gap or 0
    local x = (width + gap) * (container.addIconsToRight and 1 or -1)
    local y = (height + gap) * (container.addIconsToTop and 1 or -1)
    for index, button in ipairs(container.layoutAuras) do
        if Drawable(button) and NS.Safety.CanAnchor(button) then
            local column, row = (index - 1) % perLine, math.floor((index - 1) / perLine)
            if not horizontal then column, row = row, column end
            button:SetScale(scale or 1)
            button:SetSize(width, height)
            button:ClearAllPoints()
            button:SetPoint(corner, container, corner, column * x, row * y)
            AnchorNative(button, button.Icon, container)
            AnchorNative(button, button.Duration, container)
        end
    end
end

-- Only on Traditional Chinese clients AuraButtonMixin:OnUpdate writes a font object and a TOP point to
-- the timer on every frame (Blizzard_FrameXMLUtil/Localization.lua). The hook takes both back within it.
--   timers   timer -> its saved state in PlayerAuras.lua, which names the button while it is held
local timers = {}
local function TimerWritten(timer, point, relative)
    local state = timers[timer]
    if point ~= "TOP" or relative ~= state.timerOf then return end -- The grid anchors it to the Icon.
    timer:ClearPoint("TOP")
    timer:SetFont(state.timerFont, state.timerSize, state.timerFlags)
end
function P.PlayerAuraTimer(button, state, font, size, flags)
    if not state or GetLocale() ~= "zhTW" then return end
    local timer = button.Duration
    if not timers[timer] then hooksecurefunc(timer, "SetPoint", TimerWritten) end
    timers[timer], state.timerOf, state.timerFont, state.timerSize = state, button, font, size
    state.timerFlags = flags
end

-- Restore native geometry while keeping the layout cache on an owned receiver.
local GRID_KEYS = { "isHorizontal", "iconStride", "iconPadding", "addIconsToRight", "addIconsToTop" }
local function RestoreGrid(frame)
    if IsForbidden(frame) then return end
    local container = frame.AuraContainer
    local cache = NativeGrid(container)
    if not cache then return end
    if cache == container then return RestoreCells(container) end
    local anchor, layout = cache.anchor, cache.layout
    if IsSecret(anchor) or IsSecret(layout) or not anchor or not layout then return end
    -- Reuse the last native layout even while new settings are pending.
    local proxy = { currentGridLayoutInfo = cache, iconScale = container.iconScale,
        GetParent = function() return frame end }
    for _, key in ipairs(GRID_KEYS) do
        local value = cache[key]
        if IsSecret(value) then return end
        proxy[key] = value
    end
    local icons, collect = frame.auraFrames, frame.ConsolidatedBuffs
    local include = collect and collect:ShouldShow()
    if IsSecret(include) then return end
    if include then
        icons = { collect }
        for _, button in ipairs(frame.auraFrames) do icons[#icons + 1] = button end
    end
    for _, button in ipairs(icons) do
        if not button.Icon or not button.Duration or IsForbidden(button)
            or IsForbidden(button.Icon) or IsForbidden(button.Duration) then return end
    end
    AuraContainerMixin.UpdateGridLayout(proxy, icons, frame.doNotAnchorDisabledFrames)
end
-- While a button uses the native grid, its artwork may still have secret resolved bounds.
local function PaintNative(button, look, cache)
    if IsSecret(button) or not button or IsForbidden(button) then return end
    local icon = NativeIcon(button)
    if not icon then return end
    local w, h = icon:GetWidth(), icon:GetHeight()
    if not S.Finite(w) or w <= 0 then w = icon:GetWidth(true) end
    if not S.Finite(h) or h <= 0 then h = icon:GetHeight(true) end
    -- Ordinary AuraButtonArtTemplate textures on both clients start at 30 x 30.
    PaintLook(cache, button, icon, look, S.Finite(w) and w > 0 and w or 30, S.Finite(h) and h > 0 and h or 30)
end

local function PaintNativeRow(frame, look, cache)
    for _, button in ipairs(frame.auraFrames) do NS.Dispatch(PaintNative, button, look, cache) end
    if frame.ConsolidatedBuffs then NS.Dispatch(PaintNative, frame.ConsolidatedBuffs, look, cache) end
end

-- Natively anchored artwork can have secret bounds; PaintNative then sizes the skin from the template.
local function Paint(button, look)
    if look then return PaintNative(button, look, painted) end
    if IsSecret(button) or not button or IsForbidden(button) then return end
    PaintLook(painted, button)
end
local function PaintFrame(name, look)
    local frame = _G[name]
    if not frame then return end
    for _, button in ipairs(frame.auraFrames or {}) do Paint(button, look) end
    -- BuffFrame's consolidated buffs button (BuffFrame.xml) is its own child.
    Paint(frame.ConsolidatedBuffs, look)
end

-- The rows' looks while the piece runs and Player aura layout is off; else
-- none (every skin it painted goes). Out of combat only: a change in a fight
-- (a reload in combat) waits for its end.
local function Apply()
    if NS.IsCombatLocked() then
        if not waiting then
            waiting = S.CreateFrame("Frame")
            waiting:SetScript("OnEvent", function(frame)
                frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
                Apply()
            end)
        end
        waiting:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local on, c = M.active and not yielded, S.Config("playerAuras")
    local bridge = NS.HostBridge
    local shape
    if not yielded then shape = ShapeRows(on, c) end
    PaintFrame("BuffFrame", on and bridge.PlayerAuraSkin(c.buffSkin, shape) or nil)
    PaintFrame("DebuffFrame", on and bridge.PlayerAuraSkin(c.debuffSkin, shape) or nil)
end

local function NativeLoaded(self, _, addon)
    if addon ~= "Blizzard_BuffFrame" then return end
    self.context:RemoveEvent("ADDON_LOADED")
    Apply()
end

function M:Enable()
    self.active = true
    -- MSUF's default icon skin changed: Refresh paints the new look.
    NS.HostBridge.WatchIconSkins("playerAuraSkins", true)
    if not (BuffFrame and DebuffFrame) then
        self.context:Event("ADDON_LOADED", NativeLoaded)
    end
    Apply()
end

function M:Refresh()
    Apply()
end

function M:Disable()
    self.active = false
    self.context:RemoveEvent("ADDON_LOADED")
    NS.HostBridge.WatchIconSkins("playerAuraSkins", false)
    Apply()
end

-- Player aura layout starts (on) or has let go of the buttons (off): the
-- skins it would paint over go first, and come back after it.
P.PlayerAuraSkins = {
    ShapeRows = ShapeRows,
    PaintNativeRow = PaintNativeRow,
    PaintLook = PaintLook,
    SetLayers = SetLayers,
    NativePoints = NativePoints,
    RestoreRegion = RestoreRegion,
    RestoreGrid = RestoreGrid,
    Yield = function(on)
        yielded = on == true
        Apply()
    end,
}

S.Install("playerAuraSkins", M)
