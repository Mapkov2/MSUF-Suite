local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Glows inside Blizzard's aura buttons: the glow while an aura is active,
-- the stack glow and icon swap that an application bar Blizzard fills
-- places (no Lua reads a count), the pandemic window that Blizzard shows
-- and animates, and the native combat gate behind "All glows only in
-- combat". The aura buttons (AuraButtons.lua), their stack sensors
-- (StackColors.lua) and the action-bar bridge (ActionGlows.lua) build and
-- style them through this file; the loops run in C and are styled by
-- widget writes only.
local K = C.Const
local STACK_OP = K.STACK_OP
local AuraGlows = {}
C.AuraGlows = AuraGlows

-- Regions inside Blizzard's aura buttons are created with the client's
-- CreateFrame, with their parent at creation (K.Child, AuraButtons.lua).
local Child = K.Child
-- Pixel and Autocast's lines (GlowLines.lua loads first).
local Lines = C.GlowLines
local IsCombatLocked = NS.IsCombatLocked
local floor, max = math.floor, math.max
local type, pairs, ipairs, next = type, pairs, ipairs, next
local GOLD = K.GLOW_GOLD
-- Glow styles (Const): 1 Blizzard alert and 2 marching ants share one
-- flipbook layout, 3 pulses the edges, 4 holds them still, 5 Pixel and 6
-- Autocast run lines around the button (GlowLines.lua).
local GLOW = K.GLOW
local FLIP = GLOW[1]
local PULSE = GLOW[3].pulse
local PULSE_LOW = .25
-- The widest glow reaches this far around its button: the stack gate's size.
local REACH = 1
for i = 1, #GLOW do
    local scale = GLOW[i].scale
    if scale and scale > REACH then REACH = scale end
end
local STACK_TEXTURE = K.WHITE
local barOpts = {} -- SetApplicationBar options (Blizzard copies them)

------------------------------------------------------------------ edges
-- Four OVERLAY textures on a region inside an aura button (the client's
-- CreateTexture: no pixel-layout policy on what Blizzard positions).
local function Edges(owner)
    local set = {}
    for i = 1, 4 do set[i] = owner:CreateTexture(nil, "OVERLAY") end
    return set
end

------------------------------------------------------------------ glows
-- One glow on an aura button, built in initializeFrame: a flipbook texture
-- for styles 1 and 2 and four edges on their own frame for 3 (pulsing) and
-- 4 (still). Every loop runs in C, and only the painted style's (Animate).
-- The flipbook rests at alpha 0 and only its loop lifts it, so a stopped
-- loop never shows the whole sheet.
-- anchor: the region its shaped rings go around (an aura button's icon).
-- pandemic: the pandemic window's glow (NewPandemic).
-- lines: the container's region set asks for Pixel or Autocast.
local function NewGlow(button, parent, level, anchor, pandemic, lines)
    local frame = Child("Frame", parent)
    frame:SetAllPoints(parent)
    frame:SetFrameLevel(level)
    frame:Hide()
    local flip = frame:CreateTexture(nil, "OVERLAY")
    flip:SetPoint("CENTER", frame, "CENTER", 0, 0)
    flip:SetAlpha(0)
    flip:Hide()
    local loop = flip:CreateAnimationGroup()
    loop:SetLooping("REPEAT")
    local lift = loop:CreateAnimation("Alpha")
    lift:SetFromAlpha(1)
    lift:SetToAlpha(1)
    lift:SetDuration(FLIP.duration)
    local book = loop:CreateAnimation("FlipBook")
    book:SetFlipBookRows(FLIP.rows)
    book:SetFlipBookColumns(FLIP.cols)
    book:SetFlipBookFrames(FLIP.frames)
    book:SetFlipBookFrameWidth(0)
    book:SetFlipBookFrameHeight(0)
    book:SetDuration(FLIP.duration)
    -- The edges share the glow's level: a child would sit one above it, on
    -- the countdown's level.
    local ring = Child("Frame", frame)
    ring:SetAllPoints(frame)
    ring:SetFrameLevel(level)
    ring:Hide()
    local pulse = ring:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(PULSE_LOW)
    fade:SetDuration(PULSE)
    local g = { frame = frame, flip = flip, ring = ring, edges = Edges(ring), loop = loop, pulse = pulse,
        lines = lines and Lines.New(frame, false, level) or nil, button = button, anchor = anchor, pandemic = pandemic }
    if pandemic then
        g.add, g.remove = button.AddPandemicActiveAnimation, button.RemovePandemicActiveAnimation
    else
        g.add, g.remove = button.AddAuraShownAnimation, button.RemoveAuraShownAnimation
    end
    return g
end

-- The one loop a glow runs: its flipbook's, its pulse, its lines' four or
-- none (a still border, a glow switched off). 12.1.5 and Forever play every
-- loop bound to the button each time its aura shows (the pandemic window's:
-- while the aura is inside it) and stop it afterwards, so only this one is
-- bound; 12.1.0 binds none and keeps what Lua starts here. A pandemic loop
-- waits for its window until the button is bound (live: ApplyPandemic);
-- later, or on a button built after Blizzard showed it (late), the aura may
-- already be inside it.
local function Tie(g, call, anim)
    if anim ~= g.lines then return call(g.button, anim) end
    for i = 1, 4 do call(g.button, anim[i].group) end
end
local function Animate(g, anim)
    local was = g.anim
    if was == anim then return end
    g.anim = anim
    if was then
        if g.add then Tie(g, g.remove, was) end
        was:Stop()
    end
    if not anim then return end
    if g.add then Tie(g, g.add, anim) end
    if not (g.add and g.pandemic) or g.live then anim:Play() end
end
-- A glow switched off keeps nothing running; shown again it paints anew.
local function Rest(g)
    g.st = nil
    Animate(g, nil)
end

-- The pandemic window, built in initializeFrame: a region Blizzard shows
-- while the aura is inside its window (AddPandemicRegion, bound last, gives
-- it a secret Shown aspect: Lua never shows or hides it once bound) and the
-- glow inside it, which Lua shows per entry (ApplyPandemic).
local function NewPandemic(button, level, anchor, lines)
    local region = Child("Frame", button)
    region:SetAllPoints(button)
    region:SetFrameLevel(level)
    region:Hide()
    local g = NewGlow(button, region, level, anchor, true, lines)
    g.region = region
    return g
end

-- "All glows only in combat": a secure state driver shows a button's gate,
-- the frame its glow while active and its stack glow share (the pandemic
-- window has none), in combat only: it never reads aura state, and a sealed
-- button's descendants refuse Lua in combat. The state driver manager
-- re-reads every driver on each pass, so only a gate with a glow that can
-- show (on: its entry uses one) holds one. g.combatOnly is what is
-- registered now. Registering or unregistering a state driver is protected,
-- and the gate is a descendant of a sealed aura button, which refuses
-- tainted Lua while auras are secret, also out of combat (an M+ key, a PvP
-- match; DenyTaintedAccessWhenAurasAreSecret). Under lockdown or while the
-- button refuses access the wish waits in parkedGates for FlushGates.
local function NewGate(button)
    local frame = Child("Frame", button)
    frame:SetAllPoints(button)
    return { frame = frame, button = button, combatOnly = false }
end
local parkedGates = {}
local function Writable(g)
    if IsCombatLocked() then return false end
    local ok = g.button:CanBeAccessedInContext()
    return S.Public(ok) and ok == true
end
local function Gate(g, wanted)
    if g.combatOnly == wanted then
        parkedGates[g] = nil
        return
    end
    if not Writable(g) then
        parkedGates[g] = wanted
        -- Applied at the end of combat or of the restriction, also after
        -- the module or its last aura bar was switched off.
        C.Events.WatchParked()
        return
    end
    parkedGates[g] = nil
    g.combatOnly = wanted
    if wanted then
        RegisterStateDriver(g.frame, "visibility", "[combat] show; hide")
    else
        -- The whole frame: UnregisterStateDriver leaves its empty record in every later pass.
        UnregisterAttributeDriver(g.frame)
        g.frame:Show()
    end
end
local function ApplyCombatGate(g, on, dry)
    local wanted = on == true and C.state.allGlowsCombat == true and not C.state.preview
    if g.combatOnly == wanted then
        parkedGates[g] = nil -- an older wish is void
    elseif dry then
        return true
    else
        Gate(g, wanted)
    end
    return false
end

-- The glows of a retired container, or only of its entries that left it
-- (gone), hold no state driver (parked under lockdown).
function AuraGlows.ReleaseGlows(rec, gone)
    for _, part in ipairs(rec.parts) do
        if not (gone and rec.on[part.pos]) then
            if part.gate then Gate(part.gate, false) end
            if part.stackSensor then Gate(part.stackSensor.part.gate, false) end
        end
    end
end

-- Combat or the restriction ended (or the module let go): every parked wish
-- is applied, or stays parked while the buttons still refuse.
function AuraGlows.FlushGates()
    if IsCombatLocked() then return end
    for g, wanted in pairs(parkedGates) do Gate(g, wanted) end
end
function AuraGlows.HasParkedGates() return next(parkedGates) ~= nil end

-- A shaped button's edge glow is rings of its shape (g.shape, nil when
-- square) around its icon (g.anchor; a stack glow's own frame); the Blizzard
-- alert keeps its art. Rings of an earlier shape go when it is square again.
local function RingEdges(g, edge, px, r, gg, b)
    local shape = g.shape
    K.PlaceEdges(g.edges, g.ring, shape and 0 or edge * px, r, gg, b, 1)
    g.rings = g.rings or {}
    K.PlaceRings(g.rings, g.ring, g.anchor or g.ring, shape, shape and max(1, floor(edge + .5)) or 0, r, gg, b)
end

-- Style, color (nil: the art's own gold), the size of what the glow
-- surrounds and the edge thickness in pixels of styles 3 and 4 (nil: the
-- style's own). Same input: no call. The icon shape (g.shape) is set by
-- the button's style pass, which drops this memo when it changes, so the
-- glow events run the plain code.
local function Painted(g, style, r, gg, b, lk, edge)
    return g.st == style and g.cr == r and g.cg == gg and g.cb == b and g.w == lk.w and g.h == lk.h and g.px == lk.px
        and g.edge == edge
end
local function PaintGlow(g, style, r, gg, b, lk, edge)
    if Painted(g, style, r, gg, b, lk, edge) then return end
    local w, h, px = lk.w, lk.h, lk.px
    g.st, g.cr, g.cg, g.cb, g.w, g.h, g.px, g.edge = style, r, gg, b, w, h, px, edge
    local spec = GLOW[style] or FLIP
    -- Pixel and Autocast: the lines where the button has them, unless the
    -- icon is shaped (its rings, as a still border, below).
    local lines = g.lines
    if spec.lines and lines and not g.shape then
        Lines.PaintAura(g, spec, r, gg, b, lk)
        return Animate(g, lines)
    end
    if lines then lines.frame:Hide() end
    if spec.atlas then
        -- The art's margin is a share of its size: scaled per side, its ring meets every edge (as in Effects.lua).
        local flip = g.flip
        flip:SetAtlas(spec.atlas)
        flip:SetSize(w * spec.scale, h * spec.scale)
        -- Tinting a golden atlas needs it gray first.
        flip:SetDesaturated(r ~= nil)
        if r then
            flip:SetVertexColor(r, gg, b)
        else
            flip:SetVertexColor(1, 1, 1)
        end
        flip:Show()
        g.ring:Hide()
        Animate(g, g.loop)
    else
        local thick = edge or spec.edge or 2
        if g.shape or g.rings then
            RingEdges(g, thick, px, r or GOLD[1], gg or GOLD[2], b or GOLD[3])
        else
            K.PlaceEdges(g.edges, g.ring, thick * px, r or GOLD[1], gg or GOLD[2], b or GOLD[3], 1)
        end
        g.ring:Show()
        g.flip:Hide()
        Animate(g, spec.pulse and g.pulse or nil)
    end
end

-- Style and color of an entry's aura glows: per-spell choices first, then
-- the bar's (Build copies them to the record).
local function GlowSpec(rec, ov)
    return K.GlowSpec(ov, rec.gStyle, rec.gTint, rec.gR, rec.gG, rec.gB)
end

-- Stack glow and icon swap, built in initializeFrame. One invisible
-- StatusBar that Blizzard fills with the aura's applications
-- (SetApplicationBar, maximum cap: a native button has one such binding)
-- starts at the button's center and is cap travels long, so its fill edge
-- sits min(count, cap) travels right of the center. Each rule is a window
-- riding that edge (PlaceStack): the glow's gate clips the glow fixed on the
-- button, the swap's mask clips a second icon texture. The count stays in
-- C: no Lua compares it.
-- icon: the icon the swap covers (the button's own; a stack-filled bar's
-- sensor gets its primary's), nil without a swap in the region set. The
-- swap sits on the button just above its icon (ARTWORK 1): under the swipe,
-- the edges, the glows and the texts.
-- parent: the button's combat gate (NewGate); the bar and the swap stay
-- outside it.
local function NewStack(button, parent, level, lines, icon)
    local gate = Child("Frame", parent)
    gate:SetFrameLevel(level)
    gate:SetClipsChildren(true)
    gate:Hide()
    local bar = Child("StatusBar", button)
    bar:SetStatusBarTexture(STACK_TEXTURE)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetAlpha(0)
    bar:SetPoint("LEFT", button, "CENTER", 0, 0)
    local host = Child("Frame", gate)
    host:SetPoint("CENTER", button, "CENTER", 0, 0)
    local glow = NewGlow(button, host, level, nil, nil, lines)
    glow.frame:Show()
    local s = { gate = gate, bar = bar, host = host, glow = glow, owner = button, on = false, swapOn = false }
    if icon then
        local swap = button:CreateTexture(nil, "ARTWORK", nil, 1)
        swap:SetAllPoints(icon)
        local mask = button:CreateMaskTexture()
        mask:SetTexture(STACK_TEXTURE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        swap:AddMaskTexture(mask)
        swap:Hide()
        s.swap, s.mask = swap, mask
    end
    return s
end

-- A rule as the counts it accepts, lo..hi (hi nil: no upper end), and the
-- bar maximum it needs (one past a closed range, so the count above it
-- still moves the edge); nil when off. Shared with the previews.
local function StackRange(n, op)
    if type(n) ~= "number" or n < 1 then return nil end
    n = floor(n)
    if op == STACK_OP.EXACTLY then return n, n, n + 1 end
    if op == STACK_OP.MORE_THAN then return n + 1, nil, n + 1 end
    if op == STACK_OP.BELOW then return 0, n - 1, n end
    if op == STACK_OP.AT_MOST then return 0, n, n + 1 end
    return n, nil, n
end
AuraGlows.StackRange = StackRange

-- The bar's range is Blizzard's: every apply sets it to 0..maxApplications.
-- A window over lo..hi rides the fill edge (lo + hi) / 2 travels behind it,
-- the travels between them wider than what it shows: inside the range it
-- covers the button, one application outside it lies a travel away, more
-- than the glow reaches. An open range ends at the cap, where the fill stops.
local function Window(region, bar, travel, lo, hi, w, h)
    region:SetSize(w + travel * (hi - lo), h)
    region:ClearAllPoints()
    region:SetPoint("CENTER", bar:GetStatusBarTexture(), "RIGHT", -travel * (lo + hi) / 2, 0)
end
local function Placed(s, want, lk)
    return s.cap == want.cap and s.lo == want.lo and s.hi == want.hi and s.ilo == want.ilo and s.ihi == want.ihi
        and s.w == lk.w and s.h == lk.h and s.px == lk.px
end
local function PlaceStack(s, want, lk)
    if Placed(s, want, lk) then return end
    local cap, lo, ilo, w, h, px = want.cap, want.lo, want.ilo, lk.w, lk.h, lk.px
    s.cap, s.lo, s.hi, s.ilo, s.ihi, s.w, s.h, s.px = cap, lo, want.hi, ilo, want.ihi, w, h, px
    local gw, gh = w * REACH + 2 * px, h * REACH + 2 * px
    local travel = max(gw, gh) + 2 * px
    s.host:SetSize(w, h)
    s.bar:SetSize(travel * cap, px)
    if lo then Window(s.gate, s.bar, travel, lo, want.hi or cap, gw, gh) end
    if ilo then Window(s.mask, s.bar, travel, ilo, want.ihi or cap, w + 2 * px, h + 2 * px) end
end

-- One glow of a part painted and shown (on) or hidden; part[flag] says
-- whether it shows now. With dry set it only reports whether a write is
-- needed.
local function Lit(part, flag, g, on, style, r, gg, b, lk, edge, dry)
    local shown = part[flag]
    if not on then
        if not shown then return false end
        if dry then return true end
        part[flag] = false
        g.frame:Hide()
        Rest(g)
        return false
    end
    if shown and Painted(g, style, r, gg, b, lk, edge) then return false end
    if dry then return true end
    PaintGlow(g, style, r, gg, b, lk, edge)
    if not shown then
        part[flag] = true
        g.frame:Show()
    end
    return false
end

-- Glow while active: shown and painted per entry.
local function ApplyGlow(rec, part, ov, dry)
    local on = rec.placeGlow and rec.placeGlow[part.pos]
    if on == nil then on = ov.auraGlow end
    if on == nil then on = rec.glowAll end
    if on ~= true then return part.gOn == true and Lit(part, "gOn", part.glow, false, nil, nil, nil, nil, nil, nil, dry) end
    local style, r, gg, b = GlowSpec(rec, ov)
    return Lit(part, "gOn", part.glow, true, style, r, gg, b, rec.lk, nil, dry)
end

-- Pandemic window: Blizzard shows the region while the aura is inside its
-- window and plays the loops. The glow inside shows per entry (per-spell
-- choice, else the bar's switch) in the bar's style, color and thickness
-- (Build copies them to the record and stamps them, rec.pGen). A part
-- that is current keeps the stamp and the choice it was painted for.
local function ApplyPandemic(rec, part, ov, dry)
    local want = ov.pandemic
    local on = want
    if on == nil then on = rec.panAll end
    part.pan.live = part.bound or part.late
    if Lit(part, "pOn", part.pan, on == true, rec.pStyle, rec.pR, rec.pG, rec.pB, rec.lk, rec.pEdge, dry) then return true end
    part.pGen, part.pWant = rec.pGen, want
    return false
end

-- An entry asks for the icon swap: a rule and an icon file ID (Needs, the
-- sensors).
function AuraGlows.Swaps(ov)
    return StackRange(ov.stackIcon, ov.stackIconOp) ~= nil and type(ov.stackIconFile) == "number"
end
-- The icon a sample with `count` applications shows instead of its own:
-- the swap's while its rule holds (plain sample counts only), else nil.
function AuraGlows.SwapIcon(ov, count)
    local lo, hi = StackRange(ov.stackIcon, ov.stackIconOp)
    if not lo or count < lo or hi and count > hi or type(ov.stackIconFile) ~= "number" then return nil end
    return ov.stackIconFile
end

-- What an entry asks of its stack record: each rule's window (the swap's
-- only with its icon file ID) and the bar maximum both need.
local want = {}
local function Wanted(s, ov)
    local lo, hi, cap = StackRange(ov.stackGlow, ov.stackGlowOp)
    want.lo, want.hi, want.ilo, want.ihi, want.tex = lo, hi, nil, nil, nil
    if s.swap then
        local ilo, ihi, icap = StackRange(ov.stackIcon, ov.stackIconOp)
        local tex = ov.stackIconFile
        if ilo and type(tex) == "number" then
            want.ilo, want.ihi, want.tex = ilo, ihi, tex
            if not cap or icap > cap then cap = icap end
        end
    end
    want.cap = cap
    return want
end
-- The swap's picture and the icon's crop (symmetric: K.Crop).
local function PaintSwap(s, tex, lk)
    if s.tex ~= tex then
        s.tex = tex
        s.swap:SetTexture(tex)
    end
    if s.l ~= lk.l or s.t ~= lk.t then
        s.l, s.t = lk.l, lk.t
        s.swap:SetTexCoord(lk.l, lk.r, lk.t, lk.b)
    end
end

-- Stack glow and icon swap: windows placed on the one bar for their rules,
-- the glow painted and its gate shown, the swap painted and shown where the
-- icon shows (a buff bar can hide it). A bound bar is rebound when the
-- maximum changes (a setter replaces its element).
local function ApplyStack(rec, part, ov, dry)
    local s, lk = part.stack, rec.lk
    local rule = Wanted(s, ov)
    local glow, swap = rule.lo ~= nil, rule.tex ~= nil and (rec.role ~= "bar" or lk.icon == true)
    local style, r, gg, b
    if glow then style, r, gg, b = GlowSpec(rec, ov) end
    if s.on == glow and s.swapOn == swap and (not rule.cap or Placed(s, rule, lk) and (s.bound == rule.cap or not part.bound))
        and (not glow or Painted(s.glow, style, r, gg, b, lk))
        and (not swap or s.tex == rule.tex and s.l == lk.l and s.t == lk.t) then return false end
    if dry then return true end
    if rule.cap then
        PlaceStack(s, rule, lk)
        if part.bound and s.bound ~= rule.cap then
            s.bound = rule.cap
            barOpts.maxApplications = rule.cap
            part.button:SetApplicationBar(s.bar, barOpts)
        end
    end
    if glow then PaintGlow(s.glow, style, r, gg, b, lk) end
    if swap then PaintSwap(s, rule.tex, lk) end
    if s.on ~= glow then
        s.on = glow
        s.gate:SetShown(glow)
        if not glow then Rest(s.glow) end
    end
    if s.swapOn ~= swap then
        s.swapOn = swap
        s.swap:SetShown(swap)
    end
    return false
end

-- The stack record's application bar on its button, at the maximum its
-- rules need (PlaceStack; the native button has one application-bar binding).
local function BindStack(button, stack)
    stack.bound = stack.cap or 1
    barOpts.maxApplications = stack.bound
    button:SetApplicationBar(stack.bar, barOpts)
end

-- Private drawing primitives reused by the native action-bar aura bridge.
-- The button of a bridge container (a stack sensor of a stack-filled bar,
-- an action-bar glow) covers its target and takes no mouse.
local function Overlay(button, target)
    button:SetAllPoints(target)
    button:SetMouseClickEnabled(false)
    button:SetMouseMotionEnabled(false)
end
-- A bridge button's stack glow and swap: regions placed for ov, bound, then
-- gated. icon: a stack-filled bar's primary icon. Its shape is the
-- container's (a shape builds its own containers), so the swap takes it once.
local function BridgeStack(rec, part, ov, level, icon)
    part.gate = NewGate(part.button)
    part.stack = NewStack(part.button, part.gate.frame, level, nil, icon)
    local shape = icon and rec.lk.shape
    if shape and shape ~= K.SQUARE then NS.HostBridge.ApplyIconShape(part.button, shape, icon, nil, part.stack.swap) end
    ApplyStack(rec, part, ov, false)
    BindStack(part.button, part.stack)
    ApplyCombatGate(part.gate, part.stack.on, false)
    part.bound = true
end

AuraGlows.Edges, AuraGlows.NewGlow, AuraGlows.NewStack, AuraGlows.NewPandemic = Edges, NewGlow, NewStack, NewPandemic
AuraGlows.NewGate = NewGate
AuraGlows.ApplyGlow, AuraGlows.ApplyStack, AuraGlows.ApplyCombatGate = ApplyGlow, ApplyStack, ApplyCombatGate

-- A button's icon shape for its glows (lk.shape, from its style pass): the
-- paint memo leaves it out (Painted), so a new one drops the memo and they
-- repaint with their next apply; the glow events stay the plain code. A
-- glow with Pixel and Autocast lines keeps its bar's count, thickness and
-- speed (view: the container's) the same way.
local NO_VIEW = {}
local function Relined(g, view)
    local count, thick, speed = view.glowLines, view.glowThickness, view.glowSpeed
    if g.lc == count and g.lt == thick and g.lv == speed then return false end
    g.lc, g.lt, g.lv = count, thick, speed
    return true
end
function AuraGlows.Reshape(part, shape, view)
    if shape == K.SQUARE then shape = nil end
    if shape then K.RingArt(shape) end
    view = view or NO_VIEW
    local g = part.glow
    if g and (g.lines and Relined(g, view) or g.shape ~= shape) then g.shape, g.st = shape, nil end
    g = part.stack and part.stack.glow
    if g and (g.lines and Relined(g, view) or g.shape ~= shape) then g.shape, g.st = shape, nil end
    g = part.pan
    if g and (g.lines and Relined(g, view) or g.shape ~= shape) then g.shape, g.st = shape, nil end
end
AuraGlows.ApplyPandemic = ApplyPandemic
AuraGlows.BindStack, AuraGlows.Overlay, AuraGlows.BridgeStack = BindStack, Overlay, BridgeStack
