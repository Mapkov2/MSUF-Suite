local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- The frames a bar follows without anchoring to them: MSUF's player and
-- target frames, Blizzard's Essential bar and, for "Other frame", any global
-- frame by name. Such a frame may be protected, and a bar in its anchor
-- family could not reflow in combat, so the bar reads the frame's rectangle
-- and sits against UIParent at that spot instead. Two probes stretched from
-- UIParent's corner to the frame's corners report every move or resize
-- through OnSizeChanged: no polling, no hooks. Between two reports the
-- rectangle is read once and kept, so relayouts of bars on these frames make
-- no geometry reads. Layout.lua asks; it is the only caller.
local Public, CanAccess = S.Public, NS.Safety.CanAccessFrame
local UnitFrameOutlineBounds = NS.HostBridge and NS.HostBridge.UnitFrameOutlineBounds
local Frames = { gen = 0 }
C.Frames = Frames
local scalePending
local screenX, screenY = 0, 0
function Frames.PixelUnit()
    local w, h = GetPhysicalScreenSize()
    screenX = Public(w) and type(w) == "number" and w % 2 * .5 or 0
    screenY = Public(h) and type(h) == "number" and h % 2 * .5 or 0
    if C.bars then
        for _, bar in pairs(C.bars) do bar.aX = nil end
    end
    local read = NS.HostBridge and NS.HostBridge.ScreenPixelUnit
    if read then
        if NS.IsCombatLocked() then
            scalePending = true
        else
            return read() or S.PixelUnit()
        end
    end
    return S.PixelUnit()
end

local WEAK = { __mode = "k" }
local watched, rects = setmetatable({}, { __mode = "kv" }), setmetatable({}, WEAK)
-- Something waits for the combat end: a frame that appeared (it is probed and
-- judged then) or an add-on loaded in the fight.
local pending = false
local denied, AccessListener
local function Denied()
    -- Only previously public geometry may be reused until the restriction ends.
    if not denied then
        denied = true
        AccessListener(true)
    end
    return true
end
local function Blocked(kept)
    Denied()
    if kept then return kept[1], kept[2], kept[3], kept[4] end
end
local deferredRounding, deferredGrid = {}, {}
local follow

-- Remember only flags this owner changed, including through pooled reuse.
local function RoundRegion(region, exact)
    if not region.GetRoundLayoutToNearestPixel then return end
    if exact then
        if region.cdmRestoreRounding then return end
        local enabled = region:GetRoundLayoutToNearestPixel()
        if Public(enabled) and enabled == true then
            region:SetRoundLayoutToNearestPixel(false)
            region.cdmRestoreRounding = true
        end
    elseif region.cdmRestoreRounding then
        region:SetRoundLayoutToNearestPixel(true)
        region.cdmRestoreRounding = nil
    end
end

-- Grid.lua solves icon and cell sizes and pitch in physical pixels.
function Frames.GridRegion(region)
    if region.GetRoundLayoutToNearestPixel then
        if NS.IsCombatLocked() then deferredGrid[region] = true else RoundRegion(region, true) end
    end
    return region
end

-- An odd-sized row must have a half-pixel center for its edges to be whole.
-- Cache that offset on a resize. Attached rows use the difference between
-- their centers so an odd parent never passes a half pixel down the chain.
function Frames.GridSize(bar, width, height, unit)
    bar.gridUnit = unit
    local x = math.floor(width / unit + .5) % 2 * .5
    local y = math.floor(height / unit + .5) % 2 * .5
    if bar.halfX == x and bar.halfY == y then return end
    bar.halfX, bar.halfY, bar.aX = x, y, nil
    local follow
    for _, child in pairs(C.bars) do
        if child.parent == bar.key then child.aX, follow = nil, true end
    end
    return follow
end

-- Whether `bar` still hangs from the bar of `slot` on screen. A new layout can
-- turn two bars around, and the client refuses an anchor to a frame that
-- depends on the anchored one.
function Frames.HangsFrom(bar, slot)
    while bar do
        if bar.key == slot then return true end
        bar = C.bars[bar.parent]
    end
    return false
end

-- A solved corner or half-pixel center must not have its offset rounded again.
local function MatchAnchorRounding(bar, exact)
    if not bar.frame.GetRoundLayoutToNearestPixel then return end
    if exact == (bar.exactOrigin == true) and not bar.roundingDirty then return end
    if NS.IsCombatLocked() then
        deferredRounding[bar] = true
        return
    end
    bar.exactOrigin, bar.roundingDirty = exact, nil
    RoundRegion(bar.frame, exact)
end

function Frames.SnapOrigin(bar, rel, relPoint, centerX, centerY, x, y, unit)
    local dx, dy = 0, 0
    local screen = relPoint == "CENTER"
    local parent = bar.parent and C.bars[bar.parent]
    -- Expanded attachment surfaces can have fractional outsets. A free row
    -- still centers its content, regardless of the decorative skin.
    local exact = screen or bar.attachSurface == bar.frame and (not parent or parent.attachSurface == parent.frame)
    if screen then
        dx = ((centerX and bar.halfX or 0) - screenX) * unit
        dy = ((centerY and bar.halfY or 0) - screenY) * unit
    elseif exact then
        if centerX then dx = ((bar.halfX or 0) - (parent and parent.halfX or 0)) * unit end
        if centerY then dy = ((bar.halfY or 0) - (parent and parent.halfY or 0)) * unit end
    end
    if rel == UIParent and relPoint == "BOTTOMLEFT" then
        -- Frame-to-UI scale conversion can put an exact half a few ulps below the tie.
        x = math.floor((x - dx) / unit + .5000001) * unit
        y = math.floor((y - dy) / unit + .5000001) * unit
    end
    -- A row may gain an icon in combat. Settle the policy even when the
    -- current count needs no correction, while it is still safe to do so.
    MatchAnchorRounding(bar, exact)
    return x + dx, y + dy
end

-- Layout's walk over the bars that sit on frames (bars on any frame wake).
function Frames.OnMoved(callback) follow = callback end
-- Bumped whenever a watched frame may have moved or the pixel scale changed:
-- cached rectangles older than this generation are read again. Also the
-- OnSizeChanged script of the probes.
function Frames.Moved()
    Frames.gen = Frames.gen + 1
    if follow then follow() end
    if C.state.assistIcon and C.state.assistIconAnchor == 3 then C.Effects.RecommendationPlace() end
end
local function Probe(frame, relPoint)
    local probe = S.CreateFrame("Frame", nil, UIParent)
    probe:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
    probe:SetPoint("TOPRIGHT", frame, relPoint, 0, 0)
    probe:SetScript("OnSizeChanged", Frames.Moved)
    return probe
end
local function Num(v) return Public(v) and type(v) == "number" and v == v end

-- Rectangle of a frame in UIParent units: left, bottom, right, top; nil when
-- it is missing or unreadable. A watched frame's readable rectangle is kept
-- until its probes (or a scale change) bump the generation; a frame without
-- probes yet (it appeared in combat) is read on every call.
function Frames.Rect(frame)
    if not Public(frame) then return Blocked() end
    if type(frame) ~= "table" then return nil end
    local kept = rects[frame]
    if kept and kept.gen == Frames.gen then return kept[1], kept[2], kept[3], kept[4] end
    if not CanAccess(frame) then
        if NS.Safety.IsForbidden(frame) then return nil end
        return Blocked(kept)
    end
    local source = watched[frame]
    if not source then
        if NS.IsCombatLocked() then
            pending, source = true, frame
        else
            if UnitFrameOutlineBounds then
                source = UnitFrameOutlineBounds(frame)
                if not Public(source) then return Blocked(kept) end
            end
            source = source or frame
            if source ~= frame and not CanAccess(source) then return Blocked(kept) end
            watched[frame] = source
            Probe(source, "BOTTOMLEFT")
            Probe(source, "TOPRIGHT")
        end
    elseif source ~= frame and not CanAccess(source) then
        return Blocked(kept)
    end
    local left, bottom, width, height = source:GetRect()
    local scale, ui = source:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (Num(left) and Num(bottom) and Num(width) and Num(height) and Num(scale) and Num(ui)) or ui <= 0 then
        return nil
    end
    local k = scale / ui
    local right, top = (left + width) * k, (bottom + height) * k
    left, bottom = left * k, bottom * k
    if watched[frame] then
        if not kept then
            kept = {}
            rects[frame] = kept
        end
        kept.gen = Frames.gen
        kept[1], kept[2], kept[3], kept[4] = left, bottom, right, top
    end
    return left, bottom, right, top
end

-- A skin on an aura timer belongs to the square icon inside the row border.
-- A cooldown timer's square icon fills the height of its row.
local function SkinOutsets(view, skin)
    local K = C.Const
    local w, h
    local auraTimer = view.kind == K.KIND.AURA_BAR
    local timer = auraTimer or (view.kind == K.KIND.COOLDOWN and view.cooldownDuration)
    local inset = 0
    if auraTimer then
        local px = K.Px()
        inset = view.showIconBorder ~= false and math.floor(view.border or 1) * px or 0
        h = select(2, C.Grid.TimerPixels(view, px)) * px - 2 * inset
        if view.barIcon == false then skin = nil end
    else
        w, h = K.IconSize(view)
    end
    local tall = timer and (view.fillAxis or 1) > 2
    if tall and not auraTimer then h = w end
    local x, y = NS.HostBridge.IconSkinOutset(skin, timer and h or w, h)
    x, y = math.max(0, x - inset), math.max(0, y - inset)
    if timer and not tall then
        if view.barIconSide == K.BAR_ICON_SIDE.RIGHT then return 0, x, y end
        return x, 0, y
    end
    return x, x, y
end

-- Only bars with actual protruding art need a separate attachment surface;
-- the three anchors exported to the host already have one.
local function FitSurface(bar, left, right, y)
    local frame = bar.frame
    local anchor = bar.anchorFrame or bar.skinAnchor
    local expanded = left > 0 or right > 0 or y > 0
    if expanded then
        if not anchor then
            anchor = S.CreateFrame("Frame", nil, frame)
            bar.skinAnchor = anchor
        end
        anchor:ClearAllPoints()
        anchor:SetPoint("TOPLEFT", frame, "TOPLEFT", -left, y)
        anchor:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", right, -y)
    elseif anchor then
        anchor:ClearAllPoints()
        anchor:SetAllPoints(frame)
    end
    bar.attachSurface = expanded and anchor or frame
    bar.outsetL, bar.outsetR, bar.outsetY = left, right, y
end

-- Refit at settings/scale time. A skin or its old surface waits for combat
-- end; callers can still place the row using the last known footprint.
function Frames.FitBar(bar, view)
    if not bar or not view then return end
    local skin = not C.Const.Iconless(view) and view.skin or nil
    if not (bar.anchorFrame or skin or bar.skinAnchor) then return end
    if (skin or bar.attachSurface ~= bar.frame) and NS.IsCombatLocked() then return false, true end
    local left, right, y = SkinOutsets(view, skin)
    if bar.outsetL == left and bar.outsetR == right and bar.outsetY == y then return end
    FitSurface(bar, left, right, y)
    bar.matchSource, bar.aPoint = false, nil
    return true
end

------------------------------------------------------------------ other frames
-- Whether `frame` is one of our bars, a child of one or anchored (a few links
-- deep) to such a frame: following it would make the bar chase itself.
local function IsBar(frame)
    for _, bar in pairs(C.bars) do
        if bar.frame == frame then return true end
    end
    return false
end
local function Hangs(frame, depth)
    local cursor = frame
    for _ = 1, 16 do
        if not CanAccess(cursor) then return Denied() end
        if IsBar(cursor) or not NS.PublicFunction(cursor.GetParent) then return true end
        cursor = cursor:GetParent()
        if not Public(cursor) then return Denied() end
        if type(cursor) ~= "table" then break end
    end
    if depth <= 0 then return false end
    if not NS.PublicFunction(frame.GetNumPoints) then return true end
    local count = frame:GetNumPoints()
    if not (Public(count) and type(count) == "number") then return Denied() end
    if count > 0 and not NS.PublicFunction(frame.GetPoint) then return true end
    for i = 1, count do
        local _, relative = frame:GetPoint(i)
        if not Public(relative) then return Denied() end
        if type(relative) == "table" and Hangs(relative, depth - 1) then return true end
    end
    return false
end
local function Judge(frame)
    if type(frame) ~= "table" or Hangs(frame, 3) then return false end
    return NS.PublicFunction(frame.GetRect) ~= nil and NS.PublicFunction(frame.GetEffectiveScale) ~= nil
end

-- The global frame a "Frame name" names, or nil: a frame object that is not
-- one of our bars, a child of one or hanging from one. Judged once per frame
-- and generation, and only out of combat: a frame met in a fight is judged at
-- its end (a protected frame's anchors are never read in a fight). slot: the
-- bar that waits while the frame does not exist (Wait, below).
local named = {}
function Frames.Named(name, slot)
    if not Public(name) or type(name) ~= "string" then return nil end
    local frame = rawget(_G, name)
    if not Public(frame) then return Blocked() end
    if slot then Frames.Wait(slot, frame == nil and name ~= "" and name or nil) end
    if frame == nil then return nil end
    local entry = named[name]
    if entry and entry.frame == frame and (entry.gen == Frames.gen or NS.IsCombatLocked()) then
        return entry.ok and frame or nil
    end
    if NS.IsCombatLocked() then
        pending = true
        return nil
    end
    if not entry then
        entry = {}
        named[name] = entry
    end
    entry.frame, entry.gen, entry.ok = frame, Frames.gen, Judge(frame)
    return entry.ok and frame or nil
end

-- A bar on a frame that does not exist yet (its add-on has not loaded) sits
-- where its own x/y put it and waits: ADDON_LOADED (and a loading screen's end,
-- for frames made later) is listened to only while some bar waits, and a load
-- outside combat tries again.
local missing, listener = {}, nil
local function Listen(on)
    if on then
        listener:RegisterEvent("ADDON_LOADED")
        listener:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        listener:UnregisterEvent("ADDON_LOADED")
        listener:UnregisterEvent("PLAYER_ENTERING_WORLD")
    end
end
local function OnAddon(_, event)
    if event == "ADDON_RESTRICTION_STATE_CHANGED" and denied then
        AccessListener(false)
        Frames.Moved()
        return
    end
    if NS.IsCombatLocked() then
        pending = true
        return
    end
    local found = false
    for slot, name in pairs(missing) do
        local frame = rawget(_G, name)
        if Public(frame) and frame ~= nil then
            missing[slot], found = nil, true
        end
    end
    if not found then return end
    if next(missing) == nil then Listen(false) end
    Frames.Moved()
end
local function Listener()
    if not listener then
        listener = S.CreateFrame("Frame")
        listener:SetScript("OnEvent", OnAddon)
    end
end
AccessListener = function(on)
    Listener()
    denied = on
    if on then
        listener:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    else
        listener:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end
end
function Frames.Wait(slot, name)
    if missing[slot] == name then return end
    local was = next(missing) ~= nil
    missing[slot] = name
    local now = next(missing) ~= nil
    if now == was then return end
    Listener()
    Listen(now)
end
-- The module goes: nothing waits any more.
function Frames.Clear()
    if denied then AccessListener(false) end
    if next(missing) == nil then return end
    for slot in pairs(missing) do missing[slot] = nil end
    Listen(false)
end

-- Combat end: watch the frames that appeared during combat.
function Frames.CombatEnded()
    if pending or denied then
        if denied then AccessListener(false) end
        pending = false
        Frames.Moved()
    end
    if next(deferredGrid) and not NS.IsCombatLocked() then
        for region in pairs(deferredGrid) do
            deferredGrid[region] = nil
            RoundRegion(region, true)
        end
    end
    if next(deferredRounding) and not NS.IsCombatLocked() then
        for bar in pairs(deferredRounding) do
            deferredRounding[bar], bar.aPoint, bar.roundingDirty = nil, nil, true
            C.Layout.Request(bar.key)
        end
    end
    if scalePending and not NS.IsCombatLocked() then
        scalePending = false
        local previous = C.state.px
        return C.Layout.InvalidateScale() ~= previous
    end
end
