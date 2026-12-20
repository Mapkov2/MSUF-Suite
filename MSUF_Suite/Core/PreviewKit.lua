local _, NS = ...
local PixelLayoutRegion = NS.PixelLayoutRegion or function(region) return region end
-- The Suite's own preview kit: one lifecycle and one handle controller for
-- the options previews, so each preview keeps only its painting. It names no
-- MSUF host function; what a page needs from its host (secure arrow
-- bindings, the duplicate-nudge filter) comes in through opts, so the kit
-- runs on every supported MSUF build.
--   Kit.NewHost(parent, opts)   lifecycle, pools, one coalesced repaint
--   Kit.Handles(host, opts)     select, drag, nudge, commit, tooltip hook
-- Static samples only: no unit or aura query, no secure frame, no event
-- registered here. A closed host holds no timer and does no work.
local Kit = {}
NS.PreviewKit = Kit
local IsSecret, Number = NS.IsSecret, NS.Number
local EMPTY, DELTAS = {}, { LEFT = { -1, 0 }, RIGHT = { 1, 0 }, UP = { 0, 1 }, DOWN = { 0, -1 } }
local CLICKS = { "LeftButtonUp", "RightButtonUp" }
local SCRIPTS = { "OnMouseDown", "OnMouseUp", "OnDragStart", "OnDragStop", "OnClick", "OnHide", "OnEnter", "OnLeave",
    "OnKeyDown" }

local function Readable(value) return not IsSecret(value) and Number(value) end

------------------------------------------------------------------ host
local Host = {}
Host.__index = Host

-- opts: frame (a frame the page's layout already owns; else one is made),
-- build(host) once, activate/deactivate(host), paint(host, reason),
-- pools = { kind = create(host, index) }, animate(host) with interval for
-- SetAnimate.
function Kit.NewHost(parent, opts)
    opts = opts or EMPTY
    local host = setmetatable({ opts = opts, frame = opts.frame, pools = {} }, Host)
    host.flush = function()
        if host.queued and host.active then
            host:Paint(host.reason)
        else
            host.queued, host.reason = false, nil
        end
    end
    if not host.frame and parent then
        host.frame, host.owned = PixelLayoutRegion(CreateFrame("Frame", nil, parent)), true
        host.frame:Hide()
    end
    return host
end

-- Opens the host. What was built stays built; the activate hook runs on every
-- call (it is the page's "now shown" work, so it must be safe to repeat).
function Host:Activate()
    self.active = true
    if not self.built then
        self.built = true
        if self.opts.build then self.opts.build(self) end
    end
    if self.owned then self.frame:Show() end
    if self.opts.activate then self.opts.activate(self) end
    return self
end

-- Closes the host and leaves nothing held. The hook is cleanup, so it runs
-- on every call, also for a host that never opened.
function Host:Deactivate()
    self.active, self.queued = false, false
    self:SetAnimate(false)
    if self.handles then self.handles:Release() end
    if self.opts.deactivate then self.opts.deactivate(self) end
    if self.owned then self.frame:Hide() end
    return self
end

-- Paints now. A native drag defers the paint to the end of the gesture.
function Host:Paint(reason)
    local handles = self.handles
    self.reason = reason or self.reason or true
    if handles and handles.drag and handles.drag.native then return false end
    reason, self.reason, self.queued = self.reason, nil, false
    if self.opts.paint then self.opts.paint(self, reason) end
    return true
end

-- A change signal: any number of requests in a frame paint once, next frame.
function Host:Request(reason)
    if not self.active then return end
    self.reason = reason or self.reason or true
    if self.queued then return end
    self.queued = true
    C_Timer.After(0, self.flush)
end

-- The one ticker; it lives only while the host is open and animating.
function Host:SetAnimate(on)
    on = on == true and self.active == true and self.opts.animate ~= nil
    if on == (self.ticker ~= nil) then return on end
    if on then
        self.ticker = C_Timer.NewTicker(self.opts.interval or 0.1, function() self.opts.animate(self) end)
    else
        self.ticker:Cancel()
        self.ticker = nil
    end
    return on
end

------------------------------------------------------------------ pools
-- Acquire(kind) takes the next object of a pool, Acquire(kind, index) the one
-- at a place the page keeps between paints. Objects are made on first use by
-- opts.pools[kind](host, index); shown and hidden state is remembered, so a
-- warm repaint makes no widget call.
function Host:Acquire(kind, index)
    self:List(kind)
    local pool = self.pools[kind]
    index = index or pool.used + 1
    local object = pool.list[index]
    if not object then
        object = self.opts.pools[kind](self, index)
        pool.list[index] = object
    end
    if index > pool.used then pool.used = index end
    if not pool.on[index] then
        pool.on[index] = true
        object:Show()
    end
    return object
end

-- Hides every object of the pool from `first` on (all by default).
function Host:ReleaseAll(kind, first)
    local pool = self.pools[kind]
    if not pool then return end
    first = first or 1
    for index = first, #pool.list do
        if pool.on[index] then
            pool.on[index] = false
            pool.list[index]:Hide()
        end
    end
    if pool.used >= first then pool.used = first - 1 end
end

-- The pool's objects in place order (the table a page may keep and read).
function Host:List(kind)
    local pool = self.pools[kind]
    if not pool then
        pool = { list = {}, on = {}, used = 0 }
        self.pools[kind] = pool
    end
    return pool.list
end

------------------------------------------------------------------ handles
local Handles = {}
Handles.__index = Handles

-- opts (all optional):
--   owner      keyboard owner and holder of the selection (default host.frame)
--   field      the owner's selection field (default "_selectedHandle")
--   keys       false: no arrow keys; keydown(frame, key) replaces the key handler
--   keep       a selected region that hides stays selected (the page clears it)
--   steps      { shift = 10, ctrl = n, alt = n } arrow step multipliers
--   threshold  distance a press must travel to be a drag (default 3), in units
--              of the drag's scale; pixels = true counts raw screen pixels
--   pointerHeld()  active followed-drag release check for mouse-up outside a handle
--   escape()   releases the page's selection or drag
--   propagateEscape   embedded previews share Escape with their settings window
--   combat()   refusal test (default: the Suite's combat flag)
--   dedupe(owner, dx, dy)   true when this key press was already applied
--   mark(region, selected)  selection look; tip(region, entering)  hover
--   focus(owner, region, active)  the page's keyboard capture
--   selecting(region, previous)  right after the selection changed, before the
--   keyboard moves; select(region, previous) after it; click(region, button,
--   moved); tab(shift); moved(region) after a drag wrote.
--   drag(region, phase, moved): press (before the drag exists: select here),
--   start (a followed drag passed the threshold; a native one began), stop
--   (before the write), done (after the write and moved), cancel.
--   write(x, y, dragged) gets dragged = true for the commit of a drag.
--   snap(region, dx, dy, scale) -> dx, dy: adjusts a followed drag's offset
--   (region units; scale = screen pixels per unit) before it is drawn and
--   again for its commit, so the stored value is the position shown.
--   press(region, button)   another mouse button than the left one went down on a region.
--   group: Shift-click several regions, then one drag or arrow press moves them all (see the group section):
--     member(region) -> the region that joins for it, nil when it cannot join (no offsets now);
--     limits(region) -> the rules ({ min, max }) of its x and y; nil: no limit, false: the axis never moves;
--     target(region) -> what a group drag moves by its points (default the region);
--     write(move, dx, dy) -> stores every member (move[i] = { region, x, y }) moved by dx, dy in one write
--       (default: each member's own write inside batch(fn), one history step);
--     guard() -> a check that turns false once the group no longer applies (another profile);
--     select(region) -> selects the lead and keeps the group, nil clears (default: the kit's pick).
function Kit.Handles(host, opts)
    opts = opts or EMPTY
    local owner = opts.owner or host.frame
    local controller = setmetatable({ host = host, opts = opts, owner = owner, list = {}, entries = {},
        field = opts.field or "_selectedHandle", threshold = opts.threshold or 3, selects = 0 }, Handles)
    host.handles = controller
    if owner and opts.keys ~= false then
        owner:EnableKeyboard(true)
        owner:SetPropagateKeyboardInput(true)
        owner:SetScript("OnKeyDown", function(frame, key) return controller:Key(frame, key) end)
    end
    return controller
end

function Handles:Blocked()
    if self.opts.combat then return self.opts.combat() end
    return NS.InCombat()
end

-- With no readable global focus, previews may still settle their own inputs.
-- Keyboard shortcuts must wait until the absence of an edit box is known.
function Kit.KeyboardFocus()
    local focus = GetCurrentKeyBoardFocus()
    if IsSecret(focus) then return nil, false end
    return focus, true
end

function Handles:Typing()
    local focus, known = Kit.KeyboardFocus()
    return not known or (focus ~= nil and focus:IsObjectType("EditBox"))
end

-- The arrow multiplier of the held modifier (1 without one).
function Handles:Step()
    local steps = self.opts.steps or EMPTY
    if IsControlKeyDown() then return steps.ctrl or 1 end
    if IsShiftKeyDown() then return steps.shift or 10 end
    if steps.alt and IsAltKeyDown() then return steps.alt end
    return 1
end

local function Movable(entry)
    return entry.write ~= nil and (not entry.can or entry.can(entry.region) ~= false)
end

------------------------------------------------------------------ group
-- opts.group: a Shift-click adds a region to the group (the selection is its first member) or takes it out again; a
-- drag or an arrow press on a member moves every member by one delta, written once. The delta stays inside every
-- member's limits, so the distances between them stay equal at a limit. Nothing runs until a member moves.
local function Always() return true end
local function Run(fn) return fn() end

-- The group while it applies (out of combat, under its guard); a stale one is dropped.
local function LiveGroup(controller)
    local set = controller.group
    if set and (controller:Blocked() or not controller.groupGuard()) then controller.group, set = nil, nil end
    return set
end

local function Member(controller, region)
    local group = controller.opts.group
    local member = region and group and group.member(region)
    return member and controller.entries[member] and member or nil
end

local function RidesOn(frame, target, depth)
    if depth > 8 or not frame or not frame.GetNumPoints then return false end
    local count = frame:GetNumPoints()
    if not Readable(count) then return false end
    for index = 1, count do
        local _, relative = frame:GetPoint(index)
        if IsSecret(relative) then return false end
        if relative == target or (relative and RidesOn(relative, target, depth + 1)) then return true end
    end
    return false
end

local function EntryScale(entry)
    local scale = entry.scale and entry.scale() or entry.region:GetEffectiveScale()
    return Readable(scale) and scale > 0 and scale or 1
end

local function FinalizeCapture(move, group, set)
    for i = 1, #move do
        local item = move[i]
        local ride = group.rides and group.rides(item.region, set) or false
        if not ride then
            for j = 1, #move do
                if j ~= i and RidesOn(item.target, move[j].target, 1) then ride = true break end
            end
        end
        if ride == true then item.mx, item.my = 0, 0
        elseif ride == "x" then item.mx = 0
        elseif ride == "y" then item.my = 0 end
        if item.mx ~= 0 and item.xr then
            move.left = math.max(move.left, (item.xr.min - item.x) / item.ratio)
            move.right = math.min(move.right, (item.xr.max - item.x) / item.ratio)
        end
        if item.my ~= 0 and item.yr then
            move.bottom = math.max(move.bottom, (item.yr.min - item.y) / item.ratio)
            move.top = math.min(move.top, (item.yr.max - item.y) / item.ratio)
        end
    end
    move.left, move.right = math.min(move.left, 0), math.max(move.right, 0)
    move.bottom, move.top = math.min(move.bottom, 0), math.max(move.top, 0)
    return move
end

-- Every member's stored x, y and, for a drag, its drawn points: once per gesture, never per frame.
local function Capture(controller, entry, drawn)
    local set, lead = LiveGroup(controller), Member(controller, entry.region)
    if not (set and lead and set[lead]) then return nil end
    local group, leadScale = controller.opts.group, EntryScale(entry)
    local move = { set = set, left = -math.huge, right = math.huge, bottom = -math.huge, top = math.huge }
    for region in pairs(set) do
        local member = controller.entries[region]
        local x, y = member.read()
        if not (Readable(x) and Readable(y)) then return nil end
        local xr, yr = group.limits(region)
        local target = group.target and group.target(region) or region
        local item = { entry = member, region = region, target = target, x = x, y = y,
            ratio = leadScale / EntryScale(member), xr = xr, yr = yr,
            mx = xr == false and 0 or 1, my = yr == false and 0 or 1 }
        if drawn then
            local targetScale = target:GetEffectiveScale()
            item.per = Readable(targetScale) and targetScale > 0 and leadScale / targetScale or 1
            item.points = {}
            for index = 1, target:GetNumPoints() do item.points[index] = { target:GetPoint(index) } end
            if target ~= region then target._suitePreviewController = controller end
        end
        move[#move + 1] = item
    end
    return FinalizeCapture(move, group, set)
end

local function Delta(move, dx, dy)
    return math.max(move.left, math.min(move.right, math.floor(dx + .5))),
        math.max(move.bottom, math.min(move.top, math.floor(dy + .5)))
end

-- Draws every member moved by dx, dy (lead stored units) from its captured points.
local function Place(controller, move, dx, dy)
    local place = controller.opts.group and controller.opts.group.place
    if place then return place(move, dx, dy) end
    for _, item in ipairs(move) do
        if item.mx ~= 0 or item.my ~= 0 then
            local target, ox, oy = item.target, dx * item.per * item.mx, dy * item.per * item.my
            target:ClearAllPoints()
            for _, p in ipairs(item.points) do target:SetPoint(p[1], p[2], p[3], (p[4] or 0) + ox, (p[5] or 0) + oy) end
        end
    end
end

local function WriteEach(move, dx, dy)
    local stored = false
    for _, item in ipairs(move) do
        if item.mx ~= 0 or item.my ~= 0 then
            local ix, iy = math.floor(dx * item.ratio + .5) * item.mx, math.floor(dy * item.ratio + .5) * item.my
            if item.entry.write(item.x + ix, item.y + iy) ~= false then stored = true end
        end
    end
    return stored
end

-- Whether a region is a member of the group (its mark shows like the selection's).
function Handles:Grouped(region)
    return self.group ~= nil and self.group[region] == true
end

-- Writes the captured group moved by dx, dy at once; refused when a member moved or hid, or the group changed.
function Handles:MoveGroup(move, dx, dy)
    dx, dy = Delta(move, dx, dy)
    if (dx == 0 and dy == 0) or LiveGroup(self) ~= move.set then return false end
    for _, item in ipairs(move) do
        local x, y = item.entry.read()
        if x ~= item.x or y ~= item.y or not item.region:IsShown() then return false end
    end
    local group, ok = self.opts.group, nil
    if group.write then
        ok = group.write(move, dx, dy) ~= false
    else
        ok = (group.batch or Run)(function() return WriteEach(move, dx, dy) end) ~= false
    end
    if not self.opts.ownsCommitPaint then self.host:Paint("commit") end
    return ok
end

-- The selected region. The owner's field is the truth where there is an owner:
-- the host's selection bar and the page read it, and a page may clear it.
function Handles:Selected()
    local owner = self.owner
    if owner then return owner[self.field] or nil end
    return self.selected
end

-- Selects a region by key or region; nil clears. Keyboard goes to a shown,
-- movable selection out of combat.
function Handles:Select(target)
    local entry = target and self.entries[target] or nil
    local region, opts, owner, previous = entry and entry.region, self.opts, self.owner, self:Selected()
    -- Anything but a member ends the group.
    local set = LiveGroup(self)
    if set and not set[Member(self, region)] then self.group = nil end
    self.selects = self.selects + 1
    if previous and previous ~= region then previous:EnableKeyboard(false) end
    if region ~= self.pickedDrag then self.pickedDrag = nil end
    self.selected = region
    if owner then owner[self.field] = region end
    if opts.selecting then opts.selecting(region, previous) end
    local active = entry ~= nil and Movable(entry) and region:IsShown() and not self:Blocked()
        and (not owner or owner:IsShown()) or false
    if region then region:EnableKeyboard(active) end
    if opts.focus then opts.focus(owner, region, active) end
    if opts.mark then
        for _, each in ipairs(self.list) do opts.mark(each, each == region or self:Grouped(each)) end
    end
    if opts.select then opts.select(region, previous) end
end

-- Writes the selected region's value moved by (dx, dy).
function Handles:Nudge(dx, dy)
    local entry = self.entries[self:Selected()]
    if not entry or not Movable(entry) or not entry.region:IsShown() or self:Blocked() then return false end
    local move = Capture(self, entry)
    if move then return self:MoveGroup(move, dx, dy) end
    local x, y = entry.read()
    if not (Readable(x) and Readable(y)) then return false end
    return self:Commit(entry, x + dx, y + dy)
end

-- Every write goes here: refused in combat, repainted unless the page owns
-- the commit paint. A drag's commit says so to the page's write, which may
-- refuse a stale one.
function Handles:Commit(entry, x, y, dragged)
    local ok = not self:Blocked() and entry.write(x, y, dragged) ~= false
    if not self.opts.ownsCommitPaint then self.host:Paint("commit") end
    return ok
end

-- An arrow press (unit offsets) steps by the modifier held. True when the
-- press was applied; the page's duplicate filter may also consume it.
function Handles:Arrow(dx, dy)
    local entry, owner = self.entries[self:Selected()], self.owner
    if not entry or not Movable(entry) or not entry.region:IsShown() or (owner and not owner:IsShown()) then return false end
    if self:Blocked() or self:Typing() or (self.opts.popup and self.opts.popup()) then return false end
    local step = self:Step()
    dx, dy = dx * step, dy * step
    if self.opts.dedupe and self.opts.dedupe(owner, dx, dy) then return true end
    return self:Nudge(dx, dy)
end

-- The keys of a focused region or owner. Escape and Tab only where the page
-- asks for them; every other key goes on to the game.
function Handles:Key(frame, key)
    if self:Blocked() then return false end
    local opts, delta = self.opts, DELTAS[key]
    -- Check before page-specific handlers too. Escape or Tab may belong
    -- to a list or text box above the preview.
    if (opts.popup and opts.popup()) or ((key == "ESCAPE" or key == "TAB") and self:Typing()) then
        frame:SetPropagateKeyboardInput(true)
        return false
    end
    -- A selected handle receives the press before the canvas. Release only
    -- once, on the canvas, then let the window handle that same Escape.
    if key == "ESCAPE" and opts.propagateEscape then
        if frame == self.owner then
            if opts.keydown then opts.keydown(frame, key)
            elseif opts.escape then opts.escape() end
        end
        frame:SetPropagateKeyboardInput(true)
        return false
    end
    if opts.keydown then return opts.keydown(frame, key) end
    local consumed = false
    if key == "ESCAPE" and opts.escape then
        opts.escape()
        consumed = true
    elseif key == "TAB" and opts.tab then
        consumed = opts.tab(IsShiftKeyDown()) and true or false
    elseif delta then
        consumed = self:Arrow(delta[1], delta[2])
    end
    frame:SetPropagateKeyboardInput(not consumed)
    return consumed
end

------------------------------------------------------------------ drag
local function Cursor(entry)
    local x, y = GetCursorPosition()
    local scale = entry.scale and entry.scale() or entry.region:GetEffectiveScale()
    if not (Readable(x) and Readable(y) and Readable(scale)) then return nil end
    return x, y, scale > 0 and scale or 1
end

local function Stop(drag)
    local region = drag.entry.region
    region:SetScript("OnUpdate", nil)
    if drag.native then region:StopMovingOrSizing() end
    local controller = drag.entry.controller
    if controller.opts.smart then controller.opts.smart.End(controller) end
end

-- Back to where the stored value puts the region: a followed drawing is
-- recentered at once; a region that moved by itself is placed again by the
-- repaint every ended drag asks for.
local function Restore(drag)
    local entry = drag.entry
    if drag.group then return Place(entry.controller, drag.group, 0, 0) end
    if entry.follow and not drag.blocked then entry.follow(entry.region, 0, 0) end
end

-- Only user picks are visits. A repaint, a hidden region or a released
-- preview also calls Select, without changing the reader's history.
local function PickRegion(controller, region)
    local navigate = controller.opts.navigate
    if navigate then return navigate(controller.Select, controller, region) end
    return controller:Select(region)
end

-- Shift-click: the region joins the group or leaves it. False leaves the click to a plain pick (it cannot join).
function Handles:Toggle(region)
    local group = self.opts.group
    local member, current = Member(self, region), Member(self, self:Selected())
    if not (member and current) or self:Blocked() then return false end
    local set, lead = LiveGroup(self) or { [current] = true }, member
    if set[member] then
        set[member] = nil
        local first = next(set)
        lead = set[current] and current or first
        if not first or not next(set, first) then set = nil end
    else
        set[member] = true
    end
    if set and set ~= self.group then self.groupGuard = group.guard and group.guard() or Always end
    self.group = set
    if group.select then group.select(lead) else PickRegion(self, lead) end
    return true
end

-- Drops the group. Quiet (a hidden preview, a selection that follows): only the members' marks change.
function Handles:Ungroup(quiet)
    local set, mark, selected = self.group, self.opts.mark, self:Selected()
    if not set then return end
    self.group = nil
    if not quiet then return self:Select(selected) end
    if mark then
        for region in pairs(set) do mark(region, region == selected) end
    end
end

-- After a repaint: a group that no longer applies (combat, another profile) or lost a member shows as gone.
function Handles:CheckGroup()
    local set = self.group
    if not set then return end
    local live = LiveGroup(self)
    for region in pairs(set) do
        if not region:IsShown() then live = nil end
    end
    if live then return end
    self.group = nil
    self:Select(self:Selected())
end

-- How far the cursor went since the press, in the unit the threshold counts.
local function Travel(controller, drag, x, y, scale)
    if controller.opts.pixels then return math.abs(x - drag.x) + math.abs(y - drag.y) end
    return (math.abs(x - drag.x) + math.abs(y - drag.y)) / scale
end

local Up
local function Follow(entry)
    local controller, drag = entry.controller, entry.controller.drag
    if not drag or drag.entry ~= entry then return end
    if controller:Blocked() then
        controller:Cancel()
        return
    end
    local pointerHeld = controller.opts.pointerHeld
    if pointerHeld and not pointerHeld() then return Up(entry, "LeftButton") end
    local x, y, scale = Cursor(entry)
    if not x then return end
    local dx, dy = (x - drag.x) / scale, (y - drag.y) / scale
    if not drag.moving then
        if Travel(controller, drag, x, y, scale) < controller.threshold then return end
        drag.moving = true
        if entry.pendingPick and entry.select then PickRegion(controller, entry.region) end
        if controller.opts.beginSmart then controller.opts.beginSmart(controller, entry.region) end
        if not drag.native and controller.opts.drag then controller.opts.drag(entry.region, "start") end
    end
    if controller.opts.snap then dx, dy = controller.opts.snap(entry.region, dx, dy, scale) end
    if drag.group then
        Place(controller, drag.group, Delta(drag.group, dx, dy))
    elseif not drag.native then
        entry.follow(entry.region, dx, dy)
    end
    if controller.opts.smart then controller.opts.smart.Update(controller, dx * scale, dy * scale, drag.native) end
end

local function Down(entry, button)
    local controller, region = entry.controller, entry.region
    if button and button ~= "LeftButton" and controller.opts.press then controller.opts.press(region, button) end
    if (button and button ~= "LeftButton") or controller.drag or controller:Blocked() then return end
    entry.moved, entry.skipClick = false, nil
    -- Delay the inspector change until the user resolves a stack or starts dragging.
    local probe, source = controller.opts.pick, entry
    local pending, preferred
    if probe then pending, preferred = probe(region, button, true) end
    -- A Shift press may still be a group pick: its click decides, like a stack's.
    if controller.opts.group and IsShiftKeyDown() then pending = true end
    if not preferred then controller.pickedDrag = nil end
    local choice = preferred and controller.entries[preferred]
    -- A read-only or temporarily locked choice also owns the press. The
    -- normal guards below refuse movement without moving the button above.
    if choice then entry, region = choice, choice.region end
    entry.pendingPick, entry.moved = pending, false
    if entry.select and not entry.pendingPick then PickRegion(controller, region) end
    if not entry.write then return end
    local blocked = not Movable(entry)
    if not blocked and controller.opts.drag then controller.opts.drag(region, "press", nil, entry.pendingPick) end
    local x, y, scale = Cursor(entry)
    local ox, oy = entry.read()
    if not x or not (Readable(ox) and Readable(oy)) then return end
    local drag = { entry = entry, source = source, x = x, y = y, scale = scale, ox = ox, oy = oy, native = not entry.follow,
        blocked = blocked }
    controller.drag = drag
    if drag.blocked then return end
    drag.group = Capture(controller, entry, true)
    if drag.group then drag.native = false end
    if not drag.native then
        region:SetScript("OnUpdate", function() Follow(entry) end)
        return
    end
    region:StartMoving()
    if controller.opts.smart then region:SetScript("OnUpdate", function() Follow(entry) end) end
    if controller.opts.drag then controller.opts.drag(region, "start") end
end

Up = function(entry, button)
    local controller = entry.controller
    local drag = controller.drag
    if (button and button ~= "LeftButton") or not drag or (drag.entry ~= entry and drag.source ~= entry) then return end
    entry = drag.entry
    controller.drag = nil
    Stop(drag)
    local x, y, scale = Cursor(entry)
    local dx, dy = x and (x - drag.x) / scale or 0, y and (y - drag.y) / scale or 0
    local moved = drag.moving or x ~= nil and Travel(controller, drag, x, y, scale) >= controller.threshold
    entry.moved = moved
    if moved then
        controller.pickedDrag = nil
        if drag.source ~= entry then
            -- Only the button that received the press gets a trailing click.
            drag.source.skipClick, entry.moved = true, false
        end
    end
    if moved and not drag.moving and entry.pendingPick and entry.select then PickRegion(controller, entry.region) end
    -- Let the native button finish an ordinary click with its hit area intact.
    if controller.opts.manualDrag and entry.follow and not moved then
        if controller.opts.drag then controller.opts.drag(entry.region, "done", false, entry.pendingPick) end
        return
    end
    -- The commit takes the snapped offset the last frame drew.
    if moved and x and not drag.native and controller.opts.snap then
        dx, dy = controller.opts.snap(entry.region, dx, dy, scale)
    end
    if controller.opts.drag then controller.opts.drag(entry.region, "stop", moved) end
    -- Members go back to their points first; the write's repaint then draws them where they were stored.
    if drag.group then Restore(drag) end
    local ok = moved and not drag.blocked and (drag.group and controller:MoveGroup(drag.group, dx, dy)
        or not drag.group and controller:Commit(entry, drag.ox + dx, drag.oy + dy, true))
    if not ok then Restore(drag) end
    if ok and controller.opts.moved then controller.opts.moved(entry.region) end
    if not ok then controller.host:Paint("drag") end
    if controller.opts.drag then controller.opts.drag(entry.region, "done", moved, entry.pendingPick) end
end

-- Ends a drag in progress without writing: the region goes back to `read`.
function Handles:Cancel()
    local drag = self.drag
    if not drag then return end
    self.drag, self.pickedDrag = nil, nil
    Stop(drag)
    Restore(drag)
    if self.opts.drag then self.opts.drag(drag.entry.region, "cancel") end
    self.host:Paint("cancel")
end

-- Drops a drag and the selection (combat, closing the preview).
function Handles:Release()
    self.pickedDrag, self.group = nil, nil
    self:Cancel()
    if self:Selected() then self:Select(nil) end
end

------------------------------------------------------------------ regions
local function Remark(controller, count)
    if count and count == controller.selects then controller:Select(controller:Selected()) end
end

local function Click(entry, button)
    local controller = entry.controller
    if entry.skipClick or controller.drag and controller.drag.source == entry then
        entry.skipClick = nil
        return
    end
    local plain = not entry.moved and (not button or button == "LeftButton") and controller.opts.group ~= nil
    if plain and IsShiftKeyDown() and controller:Toggle(entry.region) then return end
    -- A plain click ends the group; the marks repaint once, unless the pick below already did.
    local ungrouped = plain and controller.group ~= nil and controller.selects
    if ungrouped then controller.group = nil end
    if not entry.moved and controller.opts.pick and controller.opts.pick(entry.region, button) then
        return Remark(controller, ungrouped)
    end
    if entry.select then PickRegion(controller, entry.region) end
    if controller.opts.click then controller.opts.click(entry.region, button, entry.moved) end
    entry.moved = false
    Remark(controller, ungrouped)
end

local function Hide(entry)
    local controller = entry.controller
    if controller.pickedDrag == entry.region then controller.pickedDrag = nil end
    if controller.drag and (controller.drag.entry == entry or controller.drag.source == entry) then controller:Cancel() end
    -- A hidden member ends the group; a closing preview needs no marks.
    local owner = controller.owner
    if controller:Grouped(entry.region) then controller:Ungroup(owner ~= nil and not owner:IsVisible()) end
    if controller:Selected() == entry.region and not controller.opts.keep then controller:Select(nil) end
end

-- Adds a region. read() returns its stored x, y; write(x, y) stores them and
-- returns false when refused (no write: select and click only). info:
-- select = false (never selected), can(region) = false (not movable now),
-- follow(region, dx, dy) (draws the drag instead of moving the region),
-- scale() (pixels per unit of the drag), clicks (mouse buttons).
function Handles:Add(key, region, read, write, info)
    info = info or EMPTY
    local opts = self.opts
    local entry = { key = key, region = region, read = read, write = write, controller = self,
        select = info.select ~= false, can = info.can, follow = info.follow, scale = info.scale }
    self.entries[region], self.entries[key] = entry, entry
    if opts.smart or opts.group then region._suitePreviewController = self end
    self.list[#self.list + 1] = region
    region:EnableMouse(true)
    region:RegisterForClicks(unpack(info.clicks or CLICKS))
    if write then
        region:SetMovable(not entry.follow)
        -- Followed drags already use MouseDown, OnUpdate and MouseUp. An
        -- opted-in button lets those scripts arbitrate instead of native drag.
        if not (opts.manualDrag and entry.follow) then
            region:RegisterForDrag("LeftButton")
            region:SetScript("OnDragStart", function(_, button) Down(entry, button) end)
            region:SetScript("OnDragStop", function(_, button) Up(entry, button) end)
        end
        if opts.keys ~= false then
            region:EnableKeyboard(false)
            region:SetScript("OnKeyDown", function(frame, pressed) return self:Key(frame, pressed) end)
        end
    end
    region:SetScript("OnMouseDown", function(_, button) Down(entry, button) end)
    region:SetScript("OnMouseUp", function(_, button) Up(entry, button) end)
    region:SetScript("OnClick", function(_, button) Click(entry, button) end)
    region:SetScript("OnHide", function() Hide(entry) end)
    if opts.tip then
        region:SetScript("OnEnter", function() opts.tip(region, true) end)
        region:SetScript("OnLeave", function() opts.tip(region, false) end)
    elseif write and opts.moveHint then
        opts.moveHint(region, entry)
    end
    if self.viewInput then self.viewInput:Button(region) end
    return region
end

function Handles:Clear()
    self:Release()
    for _, region in ipairs(self.list) do
        if region._suitePreviewController == self then region._suitePreviewController = nil end
        if self.viewInput then
            region._suiteViewTarget = nil
            region:SetScript("OnMouseWheel", nil)
            region:EnableMouseWheel(false)
        end
        for _, script in ipairs(SCRIPTS) do region:SetScript(script, nil) end
    end
    self.list, self.entries = {}, {}
end
