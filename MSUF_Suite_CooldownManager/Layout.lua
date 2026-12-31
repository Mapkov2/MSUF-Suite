local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Bar frames and their placement; the grid math is Grid.lua's. Every bar
-- is a plain UIParent child, so moving, sizing and reflowing stay legal in
-- combat. Math runs in whole physical pixels and every widget write is
-- diffed against memo fields on our own frames: a repeated pass with
-- unchanged inputs makes no widget calls.
-- Offsets are TOPLEFT offsets inside the bar frame; the bar frame itself is
-- anchored by its growth edge to the screen center (free, x/y from there) or
-- to its parent's edge (attached, x/y an offset from the attach point).
local Layout = { dirty = {} }
C.Layout = Layout
local SLOTS = NS.CDM.SLOTS
local SLOT_KEYS = {}
for i = 1, #SLOTS do SLOT_KEYS[i] = SLOTS[i].key end
local Public = S.Public
local floor, ceil, max = math.floor, math.ceil, math.max
local BarStrata = C.Const.BarStrata
local AURA_KINDS = C.Const.AURA_KINDS
local SIDE, ALIGN = C.Const.SIDE, C.Const.ALIGN
local CENTER, START, END = ALIGN.CENTER, ALIGN.START, ALIGN.END
local BELOW, ABOVE, LEFT, RIGHT = SIDE.BELOW, SIDE.ABOVE, SIDE.LEFT, SIDE.RIGHT
-- The bar an "Attach to" value names (its slot index plus FREE); free, a unit
-- frame and anything unreadable name none.
local BAR_OF = {}
for i = 1, #SLOTS do BAR_OF[i + C.Const.ANCHOR.FREE] = SLOTS[i] end
local VALID_SIDE = { [ABOVE] = true, [LEFT] = true, [RIGHT] = true }
local VALID_ALIGN = { [START] = true, [END] = true }
-- Attach sides x alignment along that edge: own point, target point; gap
-- sign per side.
local function Edge(center, start, last) return { [CENTER] = center, [START] = start, [END] = last } end
local ATTACH = {
    [BELOW] = Edge({ "TOP", "BOTTOM" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" }),
    [ABOVE] = Edge({ "BOTTOM", "TOP" }, { "BOTTOMLEFT", "TOPLEFT" }, { "BOTTOMRIGHT", "TOPRIGHT" }),
    [LEFT] = Edge({ "RIGHT", "LEFT" }, { "TOPRIGHT", "TOPLEFT" }, { "BOTTOMRIGHT", "BOTTOMLEFT" }),
    [RIGHT] = Edge({ "LEFT", "RIGHT" }, { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }),
}
local SIDE_X = { [BELOW] = 0, [ABOVE] = 0, [LEFT] = -1, [RIGHT] = 1 }
local SIDE_Y = { [BELOW] = -1, [ABOVE] = 1, [LEFT] = 0, [RIGHT] = 0 }
-- Where a point sits on a rectangle: -1 left/bottom, 0 center, 1 right/top.
local POINT_X = { TOP = 0, BOTTOM = 0, LEFT = -1, RIGHT = 1, TOPLEFT = -1, TOPRIGHT = 1, BOTTOMLEFT = -1, BOTTOMRIGHT = 1, CENTER = 0 }
local POINT_Y = { TOP = 1, BOTTOM = -1, LEFT = 0, RIGHT = 0, TOPLEFT = 1, TOPRIGHT = 1, BOTTOMLEFT = -1, BOTTOMRIGHT = -1, CENTER = 0 }
-- The attach choices that sit on a frame: MSUF's player and target frames and
-- "Other frame" (the bar's own frame name).
local FRAME_ANCHORS = { [NS.CDM.OTHER_ANCHOR] = "other" }
for index, unit in pairs(NS.CDM.FRAME_ANCHORS) do FRAME_ANCHORS[index] = unit end
local UNIT_FRAME = { player = "MSUF_player", target = "MSUF_target", viewer = "EssentialCooldownViewer" }
local Frames = C.Frames
-- Bars MSUF may anchor to (Native.AnchorFrame); they carry an anchor frame.
local ANCHORED = { ess = true, uti = true, buf = true }

local function Round(value) return floor(value + .5) end

------------------------------------------------------------------ pixel scale
local px
-- UI units per physical pixel for UIParent children (S.PixelUnit, 1 while
-- unreadable). Cached; recomputed only after InvalidateScale
-- (UI_SCALE_CHANGED / DISPLAY_SIZE_CHANGED).
function Layout.PixelScale()
    if px then return px end
    local value = Frames.PixelUnit() or 1
    px = value
    C.state.px = value
    return value
end
function Layout.InvalidateScale()
    px = nil
    Frames.gen = Frames.gen + 1
    return Layout.PixelScale()
end
function Layout.Snap(value)
    local unit = px or Layout.PixelScale()
    return Round(value / unit) * unit
end


------------------------------------------------------------------ grid
-- The grid math is Grid.lua's; the layout supplies its pixel unit.
local Grid = C.Grid
local Cells, Fill, MixedRows, Footprint = Grid.Cells, Grid.Fill, Grid.MixedRows, Grid.Footprint
local Offsets, Point = Grid.Offsets, Grid.Point
Layout.MixedRows, Layout.Point = MixedRows, Point
function Layout.Footprint(view, index) return Footprint(view, index, px or Layout.PixelScale()) end
function Layout.Offsets(view, count, out) return Offsets(view, count, out, px or Layout.PixelScale()) end
function Layout.Metrics(view) return Grid.Metrics(view, px or Layout.PixelScale()) end

------------------------------------------------------------------ frames
local function Host(bar)
    local host = bar.auraHost
    if not host then
        host = S.CreateFrame("Frame", nil, bar.frame)
        host:SetAllPoints(bar.frame)
        bar.auraHost = host
    end
    return host
end

-- Apply before structure sync. Aura containers and icon texts read this
-- level while styling, before the placement pass can run.
function Layout.ApplyLayer(bar, view)
    local restored = S.ApplyOwnedLayer(bar.frame, view.layer)
    if bar.visual then C.Visibility.LayerVisual(bar, view.layer, restored) end
    if bar.auraHost then S.ApplyOwnedChildLayer(bar.auraHost, bar.frame, view.layer, 1, restored) end
    bar.layer = view.layer
end

function Layout.EnsureBar(slot)
    local bar = C.bars[slot]
    if bar then return bar end
    local frame = S.CreateFrame("Frame", nil, UIParent)
    frame:SetClampedToScreen(true)
    frame:Hide()
    -- out: offsets scratch; laid/spare: icons of the last two passes.
    bar = { key = slot, frame = frame, attachSurface = frame, cells = {}, out = {}, laid = {}, spare = {}, pass = 0, shown = false }
    if ANCHORED[slot] then
        -- MSUF's anchor: same rectangle as the bar, never a restricted frame.
        local anchor = S.CreateFrame("Frame", nil, frame)
        anchor:SetAllPoints(frame)
        bar.anchorFrame, bar.outsetL, bar.outsetR, bar.outsetY = anchor, 0, 0, 0
    end
    C.bars[slot] = bar
    -- A bar made after its flush (a deferred first aura build) starts at its
    -- footprint all the same.
    local view = C.views[slot]
    if bar.anchorFrame or (view and view.skin) then Layout.FitAnchor(slot) end
    if view and AURA_KINDS[view.kind] then Host(bar) end
    if view and view.layer then Layout.ApplyLayer(bar, view) end
    -- A driver may have reported before the bar existed.
    C.Visibility.Paint(slot)
    return bar
end

-- Width changed, either dimension changed.
local function Size(region, w, h)
    if region.layW ~= w or region.layH ~= h then
        local widened = region.layW ~= w
        region.layW, region.layH = w, h
        region:SetSize(w, h)
        return widened, true
    end
end

-- Shows or hides a region once per change (memo: layShown); the options
-- canvas (Preview.lua) shares it.
local function Shown(region, shown)
    if region.layShown ~= shown then
        region.layShown = shown
        if shown then
            region:Show()
        else
            region:Hide()
        end
    end
end
Layout.Shown = Shown

-- One TOPLEFT point per region; the first write after a memo reset also
-- clears foreign points.
local function Place(region, rel, x, y)
    if region.layX ~= x or region.layY ~= y then
        if region.layX == nil then region:ClearAllPoints() end
        region.layX, region.layY = x, y
        region:SetPoint("TOPLEFT", rel, "TOPLEFT", x, y)
    end
    Shown(region, true)
end

-- Drops an icon's placement memo: the next pass writes it again and
-- reports its overlay edge. The icon pool calls it when it hides an icon
-- behind the layout's back.
local function Forget(icon)
    icon.layX, icon.layY, icon.layShown, icon.layEntry, icon.layIndex = nil, nil, nil, nil, nil
end
Layout.Forget = Forget

local function ApplyStrata(bar, view)
    local strata = BarStrata(view)
    if bar.strata ~= strata then
        bar.strata = strata
        bar.frame:SetFrameStrata(strata)
    end
end

function Layout.Strata(slot)
    local bar, view = C.bars[slot], C.views[slot]
    if bar and view then ApplyStrata(bar, view) end
end

------------------------------------------------------------------ anchoring
-- Parent candidate: the first shown bar up the attach chain. A bar that is
-- off passes the attachment on to its own target, so switching a bar off
-- never strands the bars attached to it. With no shown bar up the chain the
-- second value names the off bar whose place the bar takes over.
local function Direct(slot)
    local cursor, standIn = slot, nil
    for _ = 1, #SLOTS do
        local view = C.views[cursor]
        local target = BAR_OF[view and view.anchor]
        local key = target and target.key
        if not key or key == slot then return nil, standIn end
        local parent = C.views[key]
        if not parent then return nil, standIn end
        if parent.on then return key end
        standIn, cursor = key, key
    end
    return nil, standIn
end
-- Resolved parent, or nil for a free bar. A bar inside an anchor cycle is
-- free; a bar leading into a cycle attaches to its (then free) parent.
function Layout.Parent(slot)
    local parent = Direct(slot)
    if not parent then return nil end
    local cursor = parent
    for _ = 1, #SLOTS do
        cursor = Direct(cursor)
        if not cursor then return parent end
        if cursor == slot then return nil end
    end
    return parent
end

local function SetAnchor(bar, point, rel, relPoint, x, y, followed)
    local frame = bar.frame
    frame._msufFollows = followed -- Edit Mode needs the measured anchor even when its coordinates did not change.
    if bar.aPoint == point and bar.aRel == rel and bar.aRelPoint == relPoint then
        if bar.aX == x and bar.aY == y then return end
    else
        frame:ClearAllPoints()
        bar.aPoint, bar.aRel, bar.aRelPoint, bar.aX = point, rel, relPoint, nil
    end
    local atX, atY = Frames.SnapOrigin(bar, rel, relPoint, POINT_X[point] == 0, POINT_Y[point] == 0, x, y, px)
    if bar.attachSurface ~= frame and relPoint ~= "CENTER" then
        local side = POINT_X[point]
        atX = atX + (side < 0 and bar.outsetL or side > 0 and -bar.outsetR or (bar.outsetL - bar.outsetR) * 0.5)
        atY = atY - POINT_Y[point] * bar.outsetY
    end
    frame:SetPoint(point, rel, relPoint, atX, atY)
    bar.aX, bar.aY = x, y -- Last: the next pass repeats an anchor the client refused.
end

------------------------------------------------------------------ frames
-- A bar attached to MSUF's player or target frame, or to any other frame,
-- never anchors to it (FrameAnchors.lua): it reads the frame's rectangle and
-- sits against UIParent at that spot, and the frame's probes report its moves
-- and resizes. MSUF frames do not move in combat, so this is exact.
local function FollowsViewer(slot)
    return slot == "ess" and C.Native ~= nil and C.Native.FollowViewer()
end
local function FrameMoved()
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local view = C.views[slot]
        if view and view.on then
            local parent, off = Direct(slot)
            local src = (not parent and off) and C.views[off] or view
            if FRAME_ANCHORS[src.anchor] or FollowsViewer(src.key) then Layout.Request(slot) end
        end
    end
end
Frames.OnMoved(FrameMoved)
-- Rectangle of MSUF's frame for `unit`, of Blizzard's Essential bar for
-- "viewer" or of the frame `view` names for "other", in UIParent units: left,
-- bottom, right, top; nil when the frame is missing or unreadable (a missing
-- named frame makes the bar wait for its add-on).
local function Rect(unit, view)
    local frame
    if unit == "other" then frame = Frames.Named(view.anchorFrame, view.key) else frame = _G[UNIT_FRAME[unit]] end
    local left, bottom, right, top = Frames.Rect(frame)
    return left, bottom, right, top, left and frame
end
Layout.FrameRect = Rect
-- MSUF's "follow the cooldown bars" toggle (foreign saved data, so every
-- level is type-checked) and whether this MSUF knows our bars
-- (MSUF_GetSuiteCooldownAnchor): then MSUF follows our Essential bar itself,
-- and without it MSUF stays attached to Blizzard's invisible one. The one
-- place that reads either; Native.lua asks it too. Returns wants, follows.
local MSUFAnchor = NS.HostBridge.CooldownAnchor
Layout.MSUFAnchor = MSUFAnchor
-- MSUF places its unit frames by our Essential bar when it follows the
-- cooldown bars; then the Essential bar and every bar it attaches to stay
-- off MSUF's frames, or the two would chase each other.
local function MSUFFollows()
    local _, follows = MSUFAnchor()
    return follows
end
-- from: the switched-off bar whose placement `slot` takes over, if any.
function Layout.FrameTarget(slot, from)
    local view = C.views[from or slot]
    local target = view and FRAME_ANCHORS[view.anchor]
    if not target then return nil end
    -- (Another frame hanging from our bars is refused by FrameAnchors.Named.)
    if target ~= "other" and MSUFFollows() then
        local cursor = "ess"
        for _ = 1, #SLOTS do
            if cursor == slot or cursor == from then return nil end
            cursor = Direct(cursor)
            if not cursor then break end
        end
    end
    return target
end

-- Placed by its own absolute x/y: not attached to a bar or an MSUF frame,
-- not standing in for a switched-off bar and not riding Blizzard's
-- Essential bar. Position conversion needs this.
function Layout.Free(slot)
    if Layout.Parent(slot) ~= nil or Layout.FrameTarget(slot) ~= nil then return false end
    local _, standIn = Direct(slot)
    if standIn ~= nil then return false end
    return not FollowsViewer(slot)
end
-- Draggable in Edit Mode: free bars move, attached bars and
-- the Essential bar riding Blizzard's bar shift by an offset from it.
function Layout.Movable(slot)
    if C.views[slot] == nil or C.views[slot].followCursor then return false end
    local parent, off = Direct(slot)
    return not (parent == nil and off ~= nil)
end
Layout.FollowsViewer = FollowsViewer
-- The bar's own x/y count from Blizzard's Essential bar: it follows that
-- bar (FollowsViewer) and has no parent bar, MSUF frame or switched-off bar
-- whose placement it takes, the condition Anchor rides it under. A bar
-- standing in for it reads the same x/y the same way.
function Layout.RidesViewer(slot)
    if not FollowsViewer(slot) or Layout.Parent(slot) ~= nil or Layout.FrameTarget(slot) ~= nil then return false end
    local _, standIn = Direct(slot)
    return standIn == nil
end
-- Growth-edge point of a bar with this view laid on Blizzard's Essential
-- bar (UIParent units from its bottom left); nil when that bar's rectangle
-- is unreadable.
local function ViewerPoint(view)
    local left, bottom, right, top = Rect("viewer")
    if not left then return nil end
    local point = Point(view)
    return point == "LEFT" and left or point == "RIGHT" and right or (left + right) / 2,
        point == "TOP" and top or point == "BOTTOM" and bottom or (bottom + top) / 2
end
Layout.ViewerPoint = ViewerPoint

-- x/y of an attached bar are an offset from its attach point. A drag
-- preview passes its values in without writing settings. above: the bars it
-- hangs from take their places first, the topmost one before the others.
local dragSlot, dragX, dragY
local function Anchor(slot, above)
    local bar, view = C.bars[slot], C.views[slot]
    if not bar or not view or not view.on then return end
    local unit = px or Layout.PixelScale()
    if view.followCursor and not C.state.preview then
        bar.parent = nil
        return SetAnchor(bar, "CENTER", C.DisplayRules.Cursor(), "CENTER", view.mouseX, view.mouseY)
    end
    local parent, standIn, base = Layout.Parent(slot), nil, nil
    if parent then
        base = Layout.EnsureBar(parent)
    else
        local _, off = Direct(slot)
        standIn = off
    end
    -- Standing in for an off bar: take its whole placement.
    local pv = standIn and C.views[standIn] or view
    local vx, vy = pv.x or 0, pv.y or 0
    if dragSlot == slot and not standIn then vx, vy = dragX, dragY end
    if base and base.empty and not C.state.preview then
        vx, vy = vx + (view.emptyX or 0), vy + (view.emptyY or 0)
    end
    local side, align = pv.side, pv.align
    if not VALID_SIDE[side] then side = BELOW end
    if not VALID_ALIGN[align] then align = CENTER end
    local attach = ATTACH[side][align]
    local gap = Round((pv.gap or 0) / unit) * unit
    local ox, oy = Round(vx / unit) * unit, Round(vy / unit) * unit
    if base then
        if above or bar.parent ~= parent and Frames.HangsFrom(base, slot) then Anchor(parent, true) end
        bar.parent = parent
        return SetAnchor(bar, attach[1], base.attachSurface, attach[2], SIDE_X[side] * gap + ox, SIDE_Y[side] * gap + oy)
    end
    bar.parent = nil
    local target = Layout.FrameTarget(slot, standIn)
    local left, bottom, right, top, followed
    if target then left, bottom, right, top, followed = Rect(target, pv) end
    -- Blizzard's invisible Essential bar carries MSUF's frames: sit on it,
    -- growth edge on growth edge, centered (also for a bar standing in for
    -- a switched-off Essential bar: its x/y count from Blizzard's bar too).
    if not left and FollowsViewer(standIn or slot) then
        local x, y = ViewerPoint(pv)
        if x then
            SetAnchor(bar, Point(pv), UIParent, "BOTTOMLEFT", x + ox, y + oy)
            return
        end
    end
    if left then
        local rel = attach[2]
        local rx, ry = POINT_X[rel], POINT_Y[rel]
        local x = rx < 0 and left or rx > 0 and right or (left + right) / 2
        local y = ry < 0 and bottom or ry > 0 and top or (bottom + top) / 2
        SetAnchor(bar, attach[1], UIParent, "BOTTOMLEFT", x + SIDE_X[side] * gap + ox, y + SIDE_Y[side] * gap + oy, followed)
    else
        local point = Point(pv)
        SetAnchor(bar, point, UIParent, "CENTER", ox, oy)
    end
end

-- Combat end: watch the frames that appeared during combat.
Layout.CombatEnded = Frames.CombatEnded

-- Edit Mode drag preview: place the bar as if x/y were these values.
function Layout.DragPlace(slot, x, y)
    if not C.bars[slot] or not Layout.Movable(slot) then return false end
    dragSlot, dragX, dragY = slot, x, y
    Anchor(slot)
    dragSlot, dragX, dragY = nil, nil, nil
    return true
end

-- Anchors of other bars change only when some bar's layout rules, the pixel
-- scale, a watched frame or who follows whom (MSUF and Blizzard's bar)
-- changed; one generation check per slot decides that.
local seenGen, seenPx, seenFrames, seenFollow = {}, nil, nil, nil

-- MSUF Edit Mode drags move bar frames directly: forget the anchor memo so
-- the next pass writes the saved position again (a cancelled drag included).
function Layout.ForgetAnchors()
    for _, bar in pairs(C.bars) do bar.aPoint, bar.aRel, bar.aRelPoint, bar.aX, bar.aY = nil, nil, nil, nil, nil end
    seenPx = nil
end

local function Reanchor()
    local follow = (FollowsViewer("ess") and 1 or 0) + (MSUFFollows() and 2 or 0)
    local frameGen = Frames.gen
    local stale = seenPx ~= px or seenFrames ~= frameGen or seenFollow ~= follow
    seenFrames, seenFollow = frameGen, follow
    local views = C.views
    for i = 1, #SLOTS do
        local view = views[SLOT_KEYS[i]]
        local gen = false
        if view then gen = view.layoutGen end
        if gen == nil then stale = true end
        if seenGen[i] ~= gen then
            seenGen[i] = gen
            stale = true
        end
    end
    if not stale then return end
    seenPx = px
    for i = 1, #SLOTS do Anchor(SLOT_KEYS[i]) end
end

------------------------------------------------------------------ content
-- An aura overlay sits on its cooldown icon without being its child: it switches with the icon on every
-- shown/hidden edge (hideReady, maxIcons, an icon handed to another entry), as does the report of its
-- cooldown's end. Edges only, so a steady pass calls nothing.
local function Overlay(entry, on)
    C.Auras.OverlayShown(entry, on)
    C.DisplayRules.Drawn(entry, on)
end
-- Pooled cooldown icons lose their layout memo on leaving the bar.
function Layout.KeepGap(entry, view)
    local mode = entry.ov and entry.ov.reserve
    return mode == 2 or view.cooldownFixed and mode ~= 3
end
local function PlaceIcons(bar, view, plan)
    local entries = plan.entries
    local showAll = C.state.preview == true
    local reduced = NS.HostBridge and NS.HostBridge.MenuReducedMotion
    local animate = not showAll and C.state.animateNewIcons and not (reduced and reduced())
    local n = 0
    for i = 1, #entries do
        local entry = entries[i]
        if entry.icon and (showAll or not entry.hidden or Layout.KeepGap(entry, view)) then n = n + 1 end
    end
    local width, height
    width, height, n = Offsets(view, n, bar.out, px or Layout.PixelScale())
    local out, frame = bar.out, bar.frame
    local pass = bar.pass + 1
    bar.pass = pass
    local current, last = bar.spare, bar.laid
    local count, index = 0, 0
    for i = 1, #entries do
        local entry = entries[i]
        local icon = entry.icon
        if icon then
            count = count + 1
            current[count] = icon
            icon.layPass = pass
            if icon.layEntry ~= entry then
                Forget(icon)
                icon.layEntry = entry
            end
            local was = icon.layShown
            local reserved = index < n and (showAll or not entry.hidden or Layout.KeepGap(entry, view))
            if reserved then index = index + 1 end
            if reserved and (showAll or not entry.hidden and not entry.blank) then
                -- The icon's place: Icons styles it at that row's size.
                icon.layIndex = index
                if MixedRows(view) then
                    local iw, ih = Footprint(view, index, px or Layout.PixelScale())
                    if icon.w ~= iw or icon.h ~= ih then C.Icons.StyleIcon(icon, view, iw, ih) end
                end
                if was ~= true and entry.usablePending and not bar.hidden then C.Effects.Usable(entry) end
                Place(icon, frame, out[2 * index - 1], out[2 * index])
                if was ~= true then
                    Overlay(entry, true)
                    if animate or icon.cdmExit then C.Icons.ShowLayoutIcon(icon, view, bar, animate) end
                end
            else
                if animate and was == true then
                    C.Icons.FadeLayoutIcon(icon)
                else
                    Shown(icon, false)
                end
                if was ~= false then Overlay(entry, false) end
            end
        end
    end
    for i = #current, count + 1, -1 do current[i] = nil end
    for i = 1, #last do
        local icon = last[i]
        if icon.layPass ~= pass then Forget(icon) end
    end
    if view.masque then C.Icons.MasqueFinish(view.key) end
    bar.laid, bar.spare = current, last
    if bar.empty ~= (n == 0) then bar.empty, seenPx = n == 0, nil end
    return width, height
end
local function HideCells(bar)
    local cells = bar.cells
    for i = 1, #cells do Shown(cells[i], false) end
end
-- The part an aura entry takes: the aura layer's rule (e.unit=="target"
-- entries the target part, a per-spell "both" the player part), so
-- containers and cells agree.
local function TargetRow(entry)
    return C.Auras.TargetRow(entry)
end
-- Count the full plan so fixed cells, compact containers and movers agree.
-- A "both" entry has two bindings but only one place on the player side.
function Layout.AuraParts(entries)
    local targets = 0
    for i = 1, #entries do
        if TargetRow(entries[i]) then targets = targets + 1 end
    end
    return #entries - targets, targets
end
-- Aura bars in fixed places: keepSlots or showMissing on the bar or a
-- spell, or a column (a vertical one-line bar, or one icon per line) that
-- mixes player and target entries. Player and target auras sit in two
-- containers that cannot interleave, so in a column every entry keeps its
-- own cell in the bar's order. Horizontal rows stay compact and grow from
-- their alignment point like Blizzard's. Second value: the cells follow the
-- bar's order on that single line or column. A centered horizontal row
-- with both units fits on one line: the two compact containers grow away
-- from the midpoint. The third value marks that split row.
-- On a multi-line preset, group recipients need fixed cells, but personal
-- procs can still flow. The fourth value moves recipients into the fixed
-- second part with the target auras. A "both" binding needs one shared cell.
-- Callers sizing the bar already counted player places in AuraParts.
function Layout.FixedAuras(view, entries, players)
    local _, _, _, per, vertical, _, align = Cells(view, px or Layout.PixelScale())
    local n = #entries
    local single = n <= per or per == 1
    local centered = view.centerFirst == true and Grid.CenterFirst(view)
    local fixed = view.keepSlots == true or view.showMissing == true or centered
    local recipients, both
    if not fixed then
        for i = 1, #entries do
            local unit = entries[i].unit
            if unit == "group" then recipients = (recipients or 0) + 1 end
            if unit == "both" then both = true end
            local ov = entries[i].ov
            if entries[i].timer and C.AuraTimers.Wants(entries[i], view) then
                fixed = true
                break
            end
            if ov and (ov.showMissing == true or ov.missingGlow == true) then
                fixed = true
                break
            end
        end
    end
    if recipients and not fixed then
        local own = C.lists and C.lists.specs and C.lists.specs[C.state.specID]
        if not single and not both and view.key == "buf" and view.kind == C.Const.KIND.AURA_ICON
            and C.state.raidEssentials ~= false and not (own and own.buf) then
            return false, false, false, recipients
        end
        fixed = true
    end
    if fixed or not single then return fixed, fixed and (single or centered), false end
    local split = false
    players = players or Layout.AuraParts(entries)
    if players > 0 and players < n then
        if (vertical and n <= per) or (not vertical and per == 1) then
            fixed = true
        elseif not vertical and n <= per then
            if align == CENTER then split = true else fixed = true end
        end
    end
    return fixed, fixed, split
end
-- Diagnostics: the player and target lines an aura bar reserves.
function C.Diagnostics.BarLines(slot)
    local view, plan = C.views[slot], C.plans[slot]
    if not (view and plan) then return nil end
    local n1, n2 = Layout.AuraParts(plan.entries)
    local _, _, _, recipients = Layout.FixedAuras(view, plan.entries, n1)
    if recipients then n1, n2 = n1 - recipients, n2 + recipients end
    local _, _, _, per = Cells(view, px or Layout.PixelScale())
    return ceil(n1 / per), ceil(n2 / per)
end
-- Aura bars: footprint of every entry (the container shows the active ones);
-- player-row entries first, target-row entries from a new line in growth
-- order. Fixed cells follow entry positions in the plan.
local function PlaceAuras(bar, view, plan)
    local entries = plan.entries
    local n1, n2 = Layout.AuraParts(entries)
    if bar.empty ~= (n1 + n2 == 0) then bar.empty, seenPx = n1 + n2 == 0, nil end
    local unit = px or Layout.PixelScale()
    local w, h, sp, per, vertical, grow, align = Cells(view, unit)
    local out = bar.out
    -- Fixed places on one line: every entry in the bar's order. Otherwise
    -- the target part starts on a new line after the player part.
    local _, ordered, split, recipients = Layout.FixedAuras(view, entries, n1)
    if recipients then n1, n2 = n1 - recipients, n2 + recipients end
    ordered = ordered or split
    local width, height
    if view.centerFirst == true and Grid.CenterFirst(view) then
        width, height = Offsets(view, n1 + n2, out, unit)
    elseif ordered then
        width, height = Fill(w, h, sp, per, vertical, grow, align, n1 + n2, 0, out, unit)
    else
        width, height = Fill(w, h, sp, per, vertical, grow, align, n1, n2, out, unit)
    end
    local cells = bar.cells
    if #cells > 0 then
        local host = Host(bar)
        local cw, ch = w * unit, h * unit
        local r1, r2 = 0, 0
        for i = 1, #cells do
            local cell, entry = cells[i], entries[i]
            local at
            if entry and r1 + r2 < n1 + n2 then
                if TargetRow(entry) or recipients and entry.unit == "group" then
                    r2 = r2 + 1
                    at = n1 + r2
                else
                    r1 = r1 + 1
                    at = r1
                end
                if ordered then at = r1 + r2 end
            end
            if at then
                Size(cell, cw, ch)
                Place(cell, host, out[2 * at - 1], out[2 * at])
            else
                Shown(cell, false)
            end
        end
    end
    return width, height
end
-- Fixed-place frame for entry i of an aura bar (AuraSlot anchor target).
-- An existing cell costs one lookup: the layout passes keep it placed.
-- Missing cells are made for every entry the bar can lay out at once and
-- placed in one pass, so a container build stays linear.
function Layout.Cell(slot, i)
    local bar = Layout.EnsureBar(slot)
    local cells = bar.cells
    local cell = cells[i]
    if cell then return cell end
    local host = Host(bar)
    local view, plan = C.views[slot], C.plans[slot]
    local want = plan and #plan.entries or 0
    if want < i then want = i end
    for index = #cells + 1, want do
        cell = Frames.GridRegion(S.CreateFrame("Frame", nil, host))
        cell:Hide()
        cell.layShown = false
        cells[index] = cell
    end
    if view and plan and AURA_KINDS[view.kind] then PlaceAuras(bar, view, plan) end
    return cells[i]
end
-- A bar's width changed: the bars that match it follow.
local function WidthChanged(slot)
    for i = 1, #SLOTS do
        local other = SLOTS[i].key
        local view = C.views[other]
        if view and view.barW and other ~= slot and Layout.Parent(other) == slot then Layout.Request(other) end
    end
end
-- The settings, scale change and first creation settle each visible skin
-- footprint. FrameAnchors also updates the three anchors exported to MSUF.
local fitLater = false
function Layout.FitAnchor(slot)
    local bar = C.bars[slot]
    local changed, deferred = Frames.FitBar(bar, C.views[slot])
    if deferred then fitLater = true end
    if not changed then return end
    seenPx = nil
    if bar.frame.layW then
        for _, child in pairs(C.bars) do child.matchSource = false end
        WidthChanged(slot)
    end
    Layout.Request(slot)
    if bar.anchorFrame then C.AnchorChanged() end
end
function Layout.FitAnchors()
    local skinned = false
    for i = 1, #SLOT_KEYS do
        local slot = SLOT_KEYS[i]
        local view = C.views[slot]
        local bar = C.bars[slot]
        if view and view.skin then skinned = true end
        if ANCHORED[slot] or (view and view.skin) or (bar and bar.attachSurface ~= bar.frame) then Layout.FitAnchor(slot) end
    end
    return skinned
end
function Layout.SettleAnchors()
    if not fitLater then return end
    fitLater = false
    Layout.FitAnchors()
end
------------------------------------------------------------------ passes
-- MSUF resolves and follows the anchored bars (ess, uti, buf: its Width
-- modes and what it attaches to them): tell it when one appears or goes, a
-- bar switched on later included (C.AnchorChanged merges a frame's calls).
local function Notify(bar)
    if bar.anchorFrame then C.AnchorChanged() end
end
function Layout.Hide(slot)
    local bar = C.bars[slot]
    if bar and bar.shown then
        bar.shown = false
        bar.frame:Hide()
        Notify(bar)
    end
end
function Layout.HideAll()
    for i = 1, #SLOTS do Layout.Hide(SLOTS[i].key) end
    Frames.Clear()
end
-- "Bar width 0" matches what the bar is attached to: its parent bar, or the
-- frame it sits on (the width follows when that resizes, through the frame's
-- probes). Attached to nothing readable it keeps its usual width. The view
-- holds the result (Settings.MatchWidth).
local function AttachWidth(slot)
    local parent = Layout.Parent(slot)
    if parent then
        local bar = C.bars[parent]
        return bar and bar.frame.layW, bar
    end
    local _, off = Direct(slot)
    local target = Layout.FrameTarget(slot, off)
    if not target then return nil end
    local left, _, right = Rect(target, C.views[off or slot])
    return left and right - left
end
local function MatchWidth(slot, view, bar)
    local kind = view.kind
    if not (kind == C.Const.KIND.AURA_BAR or kind == C.Const.KIND.COOLDOWN and view.cooldownDuration) then return end
    local width, parent = AttachWidth(slot)
    local unit = px or Layout.PixelScale()
    if bar.matchSource ~= width or bar.matchUnit ~= unit or bar.matchParent ~= parent then
        bar.matchSource, bar.matchUnit, bar.matchParent = width, unit, parent
        if width and parent then width = width + (parent.outsetL or 0) + (parent.outsetR or 0) end
        bar.matchInner = width and max(unit, Round((width - (bar.outsetL or 0) - (bar.outsetR or 0)) / unit) * unit)
    end
    C.Settings.MatchWidth(slot, bar.matchInner)
end
function Layout.Apply(slot, batch)
    Layout.dirty[slot] = nil
    local view, plan = C.views[slot], C.plans[slot]
    if not view or not view.on or not plan then
        Layout.Hide(slot)
    else
        local bar = Layout.EnsureBar(slot)
        ApplyStrata(bar, view)
        if bar.layer ~= view.layer then Layout.ApplyLayer(bar, view) end
        local width, height
        if view.barW then MatchWidth(slot, view, bar) end
        if AURA_KINDS[view.kind] then
            Host(bar)
            width, height = PlaceAuras(bar, view, plan)
        else
            width, height = PlaceIcons(bar, view, plan)
            HideCells(bar)
        end
        local widened, resized = Size(bar.frame, width, height)
        if resized or bar.gridUnit ~= px then
            if Frames.GridSize(bar, width, height, px or Layout.PixelScale()) then seenPx = nil end
        end
        if widened then WidthChanged(slot) end
        Anchor(slot)
        if not bar.shown then
            bar.shown = true
            bar.frame:Show()
            Notify(bar)
        end
    end
    Reanchor()
    if not batch then C.DisplayRules.Follow() end
end
-- Roots before attached children, so parents exist and carry their size.
local depths = {}
function Layout.ApplyAll()
    local deepest = 0
    for i = 1, #SLOTS do
        local depth, cursor = 0, Layout.Parent(SLOTS[i].key)
        while cursor and depth < #SLOTS do
            depth = depth + 1
            cursor = Layout.Parent(cursor)
        end
        depths[i] = depth
        if depth > deepest then deepest = depth end
    end
    for depth = 0, deepest do
        for i = 1, #SLOTS do
            if depths[i] == depth then Layout.Apply(SLOTS[i].key, true) end
        end
    end
    C.DisplayRules.Follow()
end
-- Relayout request from runtime paths (hideReady edges); the controller's flush calls Flush once per frame.
function Layout.Request(slot)
    Layout.dirty[slot] = true
    C.Schedule()
end
function Layout.Flush(run)
    local requests = Layout.dirty
    if next(requests) == nil then return end
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        if requests[slot] then run(requests, slot, true, Layout.Apply, slot) end
    end
end
