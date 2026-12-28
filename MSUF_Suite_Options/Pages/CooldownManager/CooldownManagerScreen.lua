local _, P = ...
-- The live editor borrows the runtime's anchors and shares the dock's icon controls.
local Page, S = P.CDMPage, P.S
local slots, kit = P.Suite.CDM.SLOTS, P.Suite.PreviewKit
local EDIT_LEVEL = 360 -- Above MSUF movers in FULLSCREEN, below the options window.
-- Popup gaps beside a live bar; above clears the bar's name label.
local ABOVE_GAP, BELOW_GAP = 22, 6
local floor = math.floor
local Public = Page.Public
local surfaces, data = {}, {}
local owner

local function BuildSurface(slot, anchor)
    -- Layout.EnsureBar keeps the same owned root for a slot across style and type changes.
    local canvas = CreateFrame("Frame", nil, anchor)
    canvas:SetAllPoints(anchor)
    canvas:Hide()
    local surface = { slot = slot, canvas = canvas }
    surface.host = kit.NewHost(nil, { frame = canvas,
        pools = { hit = function(_, index) return Page.NewPreviewHit(surface, index) end } })
    Page.BuildPreviewIcons(surface)
    return surface
end

local function Hide(surface)
    if not surface or not surface.shown then return end
    surface.shown = false
    Page.PaintPreviewIcons(surface, nil, false)
    Page.FollowPreviewPopover(surface)
    surface.host:Deactivate()
    surface.canvas:Hide()
    Page.CloseOrphans()
end

local function Release()
    if not owner then return end
    for _, surface in pairs(surfaces) do Hide(surface) end
    owner = nil
end

local function PaintBar(slot, page, get, spec, spells)
    local record = data[slot]
    if not record then
        record = { items = {}, keys = {}, tiles = {} }
        data[slot] = record
    end
    local surface = surfaces[slot]
    if not get(slot, record) or not P.Suite.Safety.CanAnchor(record.anchor) then
        Hide(surface)
        return spells
    end
    local anchor = record.anchor
    if not surface then
        surface = BuildSurface(slot, anchor)
        surfaces[slot] = surface
    end
    surface.tips = page.tips
    local canvas = surface.canvas
    if not surface.shown then
        surface.shown = true
        surface.host:Activate()
        canvas:Show()
    end
    local strata, level = anchor:GetFrameStrata(), anchor:GetFrameLevel() + 24
    if S.editMode then strata, level = "FULLSCREEN", EDIT_LEVEL end
    if canvas:GetFrameStrata() ~= strata then canvas:SetFrameStrata(strata) end
    if canvas:GetFrameLevel() ~= level then canvas:SetFrameLevel(level) end
    spells = Page.PaintPreviewIcons(surface, record, true, spec, spells)
    Page.FollowPreviewPopover(surface)
    return spells
end

local function ScreenSpec(page)
    if page and page.live and page.previewBody:IsVisible() and not P.Combat()
        and S.CooldownManagerEditorBar and not Page.ForeignSpec() then
        local _, spec = Page.EditorBlocked()
        return spec
    end
end

local function PaintBars(page, spec)
    owner = page
    -- The first populated bar resolves the choices for this paint.
    local get, spells = S.CooldownManagerEditorBar
    for _, slot in ipairs(slots) do spells = PaintBar(slot.key, page, get, spec, spells) end
end

-- The flush and the menu can reach the same grid in either order.
function Page.RefreshEmptyRules(grid, slot, reuse, gridSpec, fromScreen)
    if not reuse then
        local bind = S.CooldownManagerEmptyRules
        if not bind or (not fromScreen and Page.ForeignSpec()) then
            grid.emptyChanged, grid.tileReason = nil, nil
            return
        end
        if not grid.emptyChanged or grid.mBlocked or grid.mSlot ~= slot or grid.mSpec ~= gridSpec
            or grid.mSource ~= S.CooldownManagerBarEntries then
            grid.emptyChanged, grid.tileReason = bind(slot)
        end
    end
    local changed, reason = grid.emptyChanged, grid.tileReason
    if not changed then return end
    local dirty = changed()
    if not reuse or not dirty or (not fromScreen and Page.ForeignSpec()) then return end
    local spells
    for i = 1, grid.count do
        local tile = grid.tiles[i]
        if not tile.movedTo and tile.hiddenBy ~= "cap" then
            local hiddenBy = reason(slot, tile.key)
            if tile.hiddenBy ~= hiddenBy then
                spells = spells or Page.EffectiveSpells(gridSpec)
                Page.PaintTileRule(tile, hiddenBy ~= nil, hiddenBy, slot, gridSpec, spells)
            end
        end
    end
    if spells then grid:PaintHitMarks(spells) end
end

-- Called after a live layout settles, and when the menu enters or leaves the editor.
function Page.RefreshScreenEditor(ready)
    local page = Page.ui
    local spec = ready and ScreenSpec(page)
    if not spec then return Release() end
    local grid = page.grid
    -- Let the grid check its layout and bindings before consuming the change.
    if grid and grid.mSlot == Page.selected and grid.mSpec == spec and grid.emptyChanged and grid.emptyChanged(true) then
        grid:RefreshChecked(true, nil, spec)
    end
    PaintBars(page, spec)
end

-- A frame edge in screen units; nil while the client does not answer it.
local function Edge(value, scale)
    if Public(value) and type(value) == "number" then return value * scale end
end

-- A popup of a live icon or + tile opens on the side of its bar with more
-- room, so the bar it edits stays in sight while changes apply. Writes only
-- when the side or the offset changed.
function Page.PlaceLivePopup(popup, anchor)
    local ui = anchor and anchor.ui
    local surface = ui and ui.slot and surfaces[ui.slot]
    local canvas
    if surface and surface == ui and surface.shown then
        canvas = surface.canvas
    elseif popup == Page.popover and ui and not ui.slot and ui.plus then
        -- The preview's + button follows the bounds of the entire icon
        -- block. Leave every row clickable, including rows below this one.
        canvas = ui.plus.frame
    end
    if not canvas then return false end
    local scale = Page.Scale(canvas)
    local top, bottom = Edge(canvas:GetTop(), scale), Edge(canvas:GetBottom(), scale)
    local left, from = Edge(anchor:GetLeft(), Page.Scale(anchor)), Edge(canvas:GetLeft(), scale)
    local screen = Edge(UIParent:GetTop(), Page.Scale(UIParent))
    if not (top and bottom and left and from and screen) then return false end
    local above = screen - top > bottom
    local popupScale = Page.Scale(popup)
    if popup == Page.popover then
        local room = above and (screen - top) / popupScale - ABOVE_GAP or bottom / popupScale - BELOW_GAP
        popup.spellRoom = math.max(300, floor(room) - 3)
    end
    local x = floor((left - from) / popupScale + 0.5)
    if popup.liveCanvas == canvas and popup.liveAbove == above and popup.liveX == x then return true end
    popup.liveCanvas, popup.liveAbove, popup.liveX = canvas, above, x
    popup:ClearAllPoints()
    if above then
        popup:SetPoint("BOTTOMLEFT", canvas, "TOPLEFT", x, ABOVE_GAP)
    else
        popup:SetPoint("TOPLEFT", canvas, "BOTTOMLEFT", x, -BELOW_GAP)
    end
    return true
end

-- The other live bar under a dragged icon, of the same family, and where the
-- drop lands there: one of its spells, or its + tile (the end of the bar).
local function DropOn(surface)
    local plus = surface.plus
    if plus.pvShown and plus:IsMouseOver() then return plus end
    if not surface.canvas:IsMouseOver() then return nil end
    for i = 1, surface.hitCount do
        local hit = surface.hits[i]
        if hit.key and hit:IsMouseOver() then return hit end
    end
    return plus.pvShown and plus or false
end
-- A click can pick any overlapping bar, even when a cross-family drag is not allowed.
function Page.ScreenPickTargets(targets, add)
    if not owner then return end
    for _, info in ipairs(slots) do
        local surface = surfaces[info.key]
        if surface and surface.shown then add(targets, surface) end
    end
end

function Page.ScreenDropTarget(except, family)
    if not owner then return nil end
    for _, info in ipairs(slots) do
        local surface = surfaces[info.key]
        if surface and surface.shown and info.key ~= except then
            local target = DropOn(surface)
            if target ~= nil and Page.Family(info.key) == family then return surface, target or nil end
        end
    end
end

-- Switching to an offline specialization does not move or select the live bars.
function Page.SyncScreenEditor(page)
    local spec = ScreenSpec(page)
    local wanted = spec ~= nil
    if page.screenEditor == wanted then return end
    page.screenEditor = wanted
    if wanted then PaintBars(page, spec) else Release() end
    if page.PaintPreviewNote then page.PaintPreviewNote() end
end
