local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- What the aura layer draws inside Blizzard's aura buttons, and the stand-in
-- icons it draws on cells. Auras.lua builds the containers and calls in
-- here: a container record (rec) carries the look (rec.lk) and the bar's
-- choices; each button's regions and state live in a part record, never on
-- the button.
--  * Look: every visual value of a container's buttons and the signature
--    that changes exactly when a button needs restyling;
--  * Init (initializeFrame) and the batch: a group's ten pre-built buttons
--    are collected and only the one Blizzard shows is built (Adopt: every
--    region, styled, bound last; bound regions are sealed);
--  * Style and ApplyEntry restyle a button and apply its per-spell choices
--    (swipe, glows, stack text, countdown, text on top); Mutable says
--    whether sealed buttons accept that now;
--  * kit sensors hear a button show or hide (unknown kit sounds only);
--  * the glows, their combat gates and the pandemic window are AuraGlows.lua's;
--  * placeholders: a dimmed icon for missing buffs (showMissing) and the
--    sample icon in the preview, on the cell under the slot button.
local K = C.Const
local SWIPE = K.SWIPE
local NORMAL_SWIPE, REVERSED_SWIPE, HIDDEN_SWIPE = SWIPE.NORMAL, SWIPE.REVERSED, SWIPE.HIDDEN
local Choice = K.Choice
local ICON_LEFT, ICON_RIGHT = K.BAR_ICON_SIDE.LEFT, K.BAR_ICON_SIDE.RIGHT
local AuraButtons = {}
C.AuraButtons = AuraButtons

-- Regions inside Blizzard's aura buttons are created with the client's
-- CreateFrame, with their parent at creation (K.Child): the container lays
-- those buttons out and seals their bound regions, so MSUF's pixel-layout
-- policy (S.CreateFrame) must not round what Blizzard positions.
-- Placeholders sit on our own cells (S.CreateTexture).
local IsCombatLocked = NS.IsCombatLocked
local floor, max, min = math.floor, math.max, math.min
local type, tonumber = type, tonumber
local tconcat = table.concat
local Public = S.Public
local EMPTY = C.EMPTY

local BAR_TEXTURE = K.BAR_TEXTURE
-- Init of a button whose group has no entry yet: the bar's choices.
local NO_ENTRY = {}
local TIMER = Enum.StatusBarTimerDirection
local IMMEDIATE = Enum.StatusBarInterpolation.Immediate
-- Options by the bar's fill: draining counts the remaining time down, filling
-- the elapsed time up.
local Tracking = C.TrackingBars
local BAR_LEVEL, ICON_LEVEL = K.AURA_LEVEL, K.AURA_ICON_LEVEL
local STACK_COLOR = NS.CDM.SPELL_DEFAULTS.stackColor
local NO_MARKS = {}
local sig = {}
local countOpts = K.NewCache() -- stack text options per (N, color)
local Recall, Remember = K.Recall, K.Remember
local sensed = {}    -- kit sensor frame -> its button record
-- Batch button -> its sensor, made inside initializeFrame: the client seals
-- an aura button once initializeFrame returns, and SetScript on it or on a
-- child is refused from then on ("blocked by secret aspects").
local premade = setmetatable({}, { __mode = "k" })

local Px = K.Px
local Child = K.Child
local function Snap(value, px) return floor(value / px + .5) * px end
local ClassRGB = K.ClassRGB
-- Glows and edges (AuraGlows.lua), per-spell border, fill and name
-- (AuraLooks.lua): both load first.
local Glows, Looks, SQUARE = C.AuraGlows, C.AuraLooks, K.SQUARE
local Edges, NewGlow, NewStack, BindStack = Glows.Edges, Glows.NewGlow, Glows.NewStack, Glows.BindStack
local ApplyGlow, ApplyStack, ApplyCombatGate = Glows.ApplyGlow, Glows.ApplyStack, Glows.ApplyCombatGate
local NewPandemic, ApplyPandemic = Glows.NewPandemic, Glows.ApplyPandemic
local ApplyStackColors = C.StackColors.Apply

-- Countdown options for Blizzard's aura bindings live in Const.
local TextOpts = K.DurationText

-- Stack text options per (stackColorAt, stackColor): one formatter per
-- signature, shared by every button. Nothing below two applications (like
-- Blizzard's default), plain from two, colored from N (N = 1 colors a
-- single application too). nil: the plain binding (off).
local function CountOpts(ov)
    local n = ov.stackColorAt
    if type(n) ~= "number" or n < 1 then return nil end
    n = floor(n)
    -- "": a specialization's explicit default color.
    local hex = ov.stackColor
    if hex == nil or hex == "" then hex = STACK_COLOR end
    local rgb = type(hex) == "string" and #hex == 6 and tonumber(hex, 16)
    if not rgb then return nil end
    local key = n * 16777216 + rgb
    local opts = countOpts.young[key] or Recall(countOpts, key)
    if opts then return opts end
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    local points = { { threshold = 0, format = "" } }
    if n > 2 then points[2] = { threshold = 2, format = "%d" } end
    points[#points + 1] = { threshold = n, format = "|cff" .. hex .. "%d|r" }
    formatter:SetBreakpoints(points)
    return Remember(countOpts, key, { formatter = formatter })
end

------------------------------------------------------------------ look
-- An icon never uses the nine timer-bar fields. Reuse the same buffer and
-- convert only the flags, keeping the signature local to the container.
local function Signature(lk, bar)
    sig[1], sig[2], sig[3], sig[4] = lk.w, lk.h, lk.px, lk.bw
    sig[5], sig[6], sig[7] = lk.er, lk.eg, lk.eb
    sig[8], sig[9], sig[10], sig[11] = lk.l, lk.r, lk.t, lk.b
    sig[12], sig[13], sig[14] = lk.font or 0, lk.flags or 0, lk.rendering or 0
    sig[15], sig[16], sig[17] = lk.shadow and 1 or 0, lk.shadowOpacity or 0, lk.shadowDistance or 0
    sig[18], sig[19], sig[20] = lk.cs, lk.ss, lk.sp
    sig[21], sig[22], sig[23] = lk.cr, lk.cg, lk.cb
    sig[24], sig[25], sig[26] = lk.sr, lk.sg, lk.sb
    sig[27], sig[28], sig[29] = lk.swipe, lk.edge and 1 or 0, lk.tip and 1 or 0
    sig[30], sig[31], sig[32], sig[33] = lk.borders and 1 or 0, lk.relook, lk.skinSig or 0, lk.shape
    sig[34] = lk.numbers and 1 or 0
    if not bar then return tconcat(sig, "\031", 1, 34) end
    sig[34], sig[35], sig[36], sig[37] = lk.tex or 0, lk.fr, lk.fg, lk.fb
    sig[38], sig[39], sig[40] = lk.bgA, lk.icon and 1 or 0, lk.side
    sig[41], sig[42] = lk.smax, lk.marks
    sig[43], sig[44], sig[45] = lk.tall and 1 or 0, lk.axis, lk.smooth and 1 or 0
    sig[46] = lk.numbers and 1 or 0
    return tconcat(sig, "\031", 1, 46)
end

-- Every visual value of a container's buttons in rec.lk; the returned
-- string changes exactly when a button needs restyling. The looks the style
-- pass reads from the view itself (the swipe colors, the spark, the Pixel
-- and Autocast lines) stand in it as their settings' count (lk.relook:
-- view.relook, Settings.lua), so an unchanged sync pays nothing for them.
local function Look(rec, view)
    local state, lk, bar = C.state, rec.lk, rec.role == "bar"
    local px = Px()
    local w, h
    if bar then
        w, h = C.Grid.TimerPixels(view, px)
        w, h = w * px, h * px
    else
        local size = view.size or 36
        w, h = max(px, Snap(size, px)), max(px, Snap(size * (view.height or 100) / 100, px))
    end
    -- MSUF's icon skin draws an icon button's border (a bar keeps its own
    -- frame; the skin goes around its icon). The look itself is the record's
    -- (rec.skinLook); its signature is part of the look.
    lk.numbers = view.numbers == true
    lk.axis, lk.smooth = view.fillAxis or 1, view.barSmooth == true
    local tall = bar and lk.axis > 2
    lk.tall = tall
    if tall then w, h = h, w end
    -- A border texture (never with a skin; a relook) draws it too: bw is then how far the icon moves in for it.
    local skin, art, shape = view.skin, view.borderArt, view.shape or SQUARE
    rec.skinLook = skin
    lk.skinSig, lk.shape = skin and skin.signature or false, shape
    lk.borders = not view.numbers and view.showIconBorder ~= false
    local bw = lk.borders and (not skin or bar) and floor(art and select(2, NS.ShapeArt.FitBorder(art, w, h, px)) or view.border or (bar and 1 or 0)) * px or 0
    lk.w, lk.h, lk.px, lk.bw = w, h, px, bw
    local r, g, b
    if view.borderClass then r, g, b = ClassRGB() end
    if not r then r, g, b = view.borderR or 0, view.borderG or 0, view.borderB or 0 end
    lk.er, lk.eg, lk.eb = r, g, b
    -- Timer icons are square. Only an icon inside its border needs the inner aspect.
    local iw, ih = w, h
    if tall then ih = w elseif bar then iw = h elseif art or shape ~= SQUARE then iw, ih = w - 2 * bw, h - 2 * bw end
    lk.l, lk.r, lk.t, lk.b = K.Crop(view, iw, ih)
    lk.font, lk.flags = state.font, state.fontFlags
    lk.rendering, lk.shadow, lk.shadowOpacity, lk.shadowDistance =
        state.fontRendering, state.fontShadow, state.fontShadowOpacity, state.fontShadowDistance
    local font = K.FONT
    if tall then h = w end
    lk.cs = K.TextSize(view.cdSize, bar and font.barText or font.countdown, h)
    lk.ss = K.TextSize(view.stackSize, bar and font.barStacks or font.stacks, h)
    local pos = view.stackPos
    lk.sp = (pos and K.POINTS[pos]) and pos or 9
    lk.cr, lk.cg, lk.cb = state.cdR or 1, state.cdG or 1, state.cdB or 1
    lk.sr, lk.sg, lk.sb = state.stackR or 1, state.stackG or 1, state.stackB or 1
    lk.swipe = (view.swipeAlpha or K.SWIPE_ALPHA) / 100
    lk.relook = view.relook or 0
    lk.edge = view.edge == true
    lk.tip = view.tooltips == true and not view.followCursor
    if bar then
        lk.tex = S.ResolveTexture(view.barTexture, BAR_TEXTURE)
        r, g, b = nil, nil, nil
        if view.barClass ~= false then r, g, b = ClassRGB() end
        local fill = K.BAR_RGB
        if not r then r, g, b = view.barR or fill[1], view.barG or fill[2], view.barB or fill[3] end
        lk.fr, lk.fg, lk.fb = r, g, b
        lk.bgA = (view.barBgAlpha or K.BAR_BG_ALPHA) / 100
        lk.icon = view.barIcon ~= false
        lk.side = view.barIconSide == ICON_RIGHT and ICON_RIGHT or ICON_LEFT
        -- Stack fill maximum and markers are looks, not region sets: a new
        -- value restyles the buttons in place (application bar rebound,
        -- pooled markers placed), never builds another container.
        lk.smax = max(1, min(99, floor(view.barStackMax or 10)))
        lk.marks = view.barStackEach ~= false and "each" or (view.barStackMarks or "")
    end
    return Signature(lk, bar)
end

-- Unknown kit sounds of aura entries (AddAuraSound takes files only): a
-- sensor in the button hears it show (aura gained) and hide (aura lost).
-- The sound, mute, quiet window, pairing and throttle are the alert
-- layer's; the container record is the hush gate of its sensors.
local function Heard(sensor, which)
    local part = sensed[sensor]
    local rec = part and part.rec
    if not rec then return end
    local k = part.pos
    local entry = rec.on[k] and rec.entry[k]
    -- Entries without a sound on the kit bar cost these reads only.
    local ov = entry and entry.ov
    if not entry or not (rec.view and rec.view.auraReady) and (not ov or ov == EMPTY or not (ov.sound or ov.lossSound)) then return end
    C.Alerts.PlayAura(entry.key, which, rec)
end
local function Gained(sensor) Heard(sensor, "gain") end
local function Lost(sensor) Heard(sensor, "loss") end

-- Container switches show or hide buttons without an aura changing:
-- that container's sensors stay silent for a moment.
local function Hush(rec)
    if rec.kit then C.Alerts.Hush(rec) end
end
-- Tainted code may touch sealed aura buttons only out of combat, while
-- auras are not secret and each button says so plainly.
local function Quiet()
    if IsCombatLocked() then return false end
    local secret = C_Secrets.ShouldAurasBeSecret()
    return Public(secret) and not secret
end
local function Open(button)
    local ok = button:CanBeAccessedInContext()
    return Public(ok) and ok == true
end
-- Forever's gamepad navigation would walk every new aura button from our
-- execution while a gamepad panel is open, and throw (MSUF_Suite/Core/
-- Platform.lua AuraBuildBlocked): new groups, slots and stack sensors wait.
-- resume(owner) runs once the panel closed; the aura layer's FlushPending
-- unless the caller names its own.
local function Blocked(owner, resume)
    if not NS.Client.AuraBuildBlocked() then return false end
    NS.Client.AfterAuraBuild(owner or C.Auras, resume or C.Auras.FlushPending)
    return true
end
local function Mutable(rec)
    if not Quiet() then return false end
    local parts = rec.parts
    for i = 1, #parts do
        if not Open(parts[i].button) or not C.StackColors.Open(parts[i]) then
            return false
        end
    end
    return true
end

-- The stacks a stack-filled bar marks: every stack below the maximum, or
-- the listed ones below it (each once, rising). One list per container,
-- refilled only when the look's markers or maximum changed.
local function MarkValues(rec, lk)
    local values = rec.markValues
    if not values then
        values = {}
        rec.markValues = values
    end
    if rec.mvMarks == lk.marks and rec.mvMax == lk.smax then return values end
    rec.mvMarks, rec.mvMax = lk.marks, lk.smax
    for i = #values, 1, -1 do values[i] = nil end
    local top = lk.smax - 1
    if lk.marks == "each" then
        for n = 1, top do values[n] = n end
        return values
    end
    local listed = {}
    for token in lk.marks:gmatch("%d+") do
        local n = tonumber(token)
        if n > 0 and n <= top then listed[n] = true end
    end
    for n = 1, top do
        if listed[n] then values[#values + 1] = n end
    end
    return values
end

-- Diagnostics: the stacks a sample row's markers stand for.
function C.Diagnostics.MarkerValues(row)
    local rec = row.rec
    return rec.stackFill and MarkValues(rec, rec.lk) or NO_MARKS
end

-- Markers come from a per-button pool (made while the button accepts
-- writes, never freed): a new maximum or marker list places them again.
-- Sample rows are our own frames and take the pixel-layout policy.
local function PlaceMarkers(rec, part, lk, bar)
    local values = rec.stackFill and MarkValues(rec, lk) or NO_MARKS
    local markers = part.markers
    if not markers then
        markers = {}
        part.markers = markers
    end
    local host, px, bw = part.markerHost or bar, lk.px, lk.bw
    local width = lk.w - (lk.icon and not lk.tall and lk.h or bw) - bw
    local height = lk.h - (lk.icon and lk.tall and lk.w or bw) - bw
    for i = 1, #values do
        local marker = markers[i]
        if not marker then
            marker = part.sample and S.CreateTexture(host, nil, "OVERLAY") or host:CreateTexture(nil, "OVERLAY")
            marker:SetColorTexture(0, 0, 0, .7)
            markers[i] = marker
        end
        Tracking.Mark(marker, bar, width, height, values[i] / lk.smax, px)
        marker:Show()
    end
    for i = #values + 1, #markers do markers[i]:Hide() end
end

-- The regions of a buff bar's button: icon, background, fill, markers and the
-- time and name texts.
local function StyleBar(rec, part, lk, b, icon)
    local bw, px = lk.bw, lk.px
    local bar, bg, inner = Tracking.PlaceAura(rec, part, lk, b, icon)
    -- STYLE > Shapes: one compare once shaped (the container is made per shape: Ensure).
    NS.ShapeArt.ShapeBar(bar, (rec.view or EMPTY).barMaterial, bar:GetStatusBarTexture(), bg)
    if rec.stackFill or part.markers then PlaceMarkers(rec, part, lk, bar) end
    -- The spark rides the fill's edge, under the texts (not while an owned
    -- timer draws the bar instead: part.external).
    local spark = (rec.view or EMPTY).barSpark == true
    if spark or part.spark then
        Tracking.Spark(part, spark and not part.external, part.timeFrame, part.sample, bar, inner, px)
    end
    -- The fill's range is its application bar's maximum: a bound button
    -- is rebound in place when the maximum changes.
    if rec.stackFill and part.bound and part.appMax ~= lk.smax then
        Tracking.BindAura(rec, part)
    end
    local dur = part.dur
    if dur then
        K.Text(dur, lk.cs, (rec.view and rec.view.textStyles or C.state).cdFont, lk.cr, lk.cg, lk.cb)
        dur:ClearAllPoints()
        local view = rec.view or EMPTY
        local align = lk.tall and "CENTER" or "RIGHT"
        dur:SetPoint(align, bar, align, (view.cdX or 0) - (lk.tall and 0 or 4 * px), view.cdY or 0)
        dur:SetJustifyH(align)
    end
    -- The spell's name, and the entry's own name in its place (AuraLooks).
    for i = 1, 2 do
        local name = i == 1 and part.name or part.label
        if name then
            K.Text(name, lk.cs, (rec.view and rec.view.textStyles or C.state).barNameFont, lk.cr, lk.cg, lk.cb)
            name:ClearAllPoints()
            -- Room for the time text without anchoring to a sealed string.
            name:SetPoint("LEFT", bar, "LEFT", 4 * px, 0)
            name:SetPoint("RIGHT", bar, "RIGHT", dur and -floor(lk.cs * 2.6 + .5) or -4 * px, 0)
            name:SetJustifyH("LEFT")
            name:SetWordWrap(false)
        end
    end
end

local function StyleIcon(rec, part, lk, b, icon)
    local framed, bw = lk.shape ~= SQUARE or (rec.view or EMPTY).borderArt, lk.bw
    local inset = framed and bw or 0
    icon:SetPoint("TOPLEFT", b, "TOPLEFT", inset, -inset)
    icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -inset, inset)
    local cd, view = part.cd, rec.view or EMPTY
    C.IconFrames.PlaceSwipe(cd, b, icon, framed and 0 or bw)
    -- The active buff's swipe over a cooldown icon, else the bar's swipe.
    if rec.role == "over" then
        local r, g, sb = K.AuraSwipeRGB(view)
        cd:SetSwipeColor(r, g, sb, .55)
        cd:SetDrawEdge(false)
    else
        local r, g, sb = K.SwipeRGB(view)
        cd:SetSwipeColor(r, g, sb, lk.swipe)
        cd:SetDrawEdge(not view.numbers and lk.edge)
    end
    local dur = part.dur
    if dur then
        K.Text(dur, lk.cs, (rec.view and rec.view.textStyles or C.state).cdFont, lk.cr, lk.cg, lk.cb)
        dur:ClearAllPoints()
        dur:SetPoint("CENTER", icon, "CENTER", view.cdX or 0, view.cdY or 0)
    end
end

-- MSUF's icon skin (rec.skinLook): textures of the button around the button
-- (an icon fills it) or a bar's icon, painted with the look only (creation,
-- restyle while writable); a button never skinned never calls MSUF. Clipped:
-- an overlay over its cooldown icon, and a fixed slot exactly while its
-- missing buff's stand-in is held (AuraButtons.Held: the same static rule
-- holds the stand-in, which draws the rest; not the preview's samples), draw
-- only the part over the icon. While auras are secret a sealed slot keeps
-- its skin until auras open; two live surfaces over one cell each draw their
-- whole skin (both documented limits, AuraPlaceholders.lua).
local function Clipped(rec, part)
    if rec.role == "over" then return true end
    if rec.held ~= nil then return rec.held or nil end -- a live timer row (AuraTimers.Sync)
    local entry = rec.fixed and AuraButtons.Held and rec.on[part.pos] and rec.entry[part.pos]
    return entry and AuraButtons.Held(entry, rec.view or EMPTY, false) or nil
end
local function PaintSkin(rec, part, lk, b, icon)
    part.clip = Clipped(rec, part)
    local skin, w, h, anchor = rec.skinLook, lk.w, lk.h, nil
    if rec.role == "bar" then
        if not lk.icon then skin = nil end
        w, anchor = (lk.tall and lk.w or lk.h) - 2 * lk.bw, icon
        h = w
    end
    part.skinned = NS.HostBridge.PaintIconSkin(b, skin, w, h, anchor, part.clip) or nil
end

-- MSUF's icon shape (lk.shape): one mask over the icon, its swap and the
-- swipe, made with the button (containers are built per shape: RegionSet),
-- and an icon's border as rings of the shape. Square buttons never call MSUF.
local function PaintShape(rec, part, lk, b, icon)
    if part.cd and not part.cooldowns then part.cooldowns = { part.cd } end
    local drawn = NS.HostBridge.ApplyIconShape(b, lk.shape, icon, part.cooldowns, icon, part.stack and part.stack.swap)
    part.shaped = drawn ~= K.SQUARE or nil
    if rec.role ~= "bar" and (part.shaped or part.rings) then
        part.rings = part.rings or {}
        local ring = not (rec.skinLook or (rec.view or EMPTY).borderArt) and part.shaped and lk.shape
        K.PlaceRings(part.rings, b, icon, ring, math.floor(lk.bw / lk.px + .5), lk.er, lk.eg, lk.eb)
    end
end

-- Text on top: the two text frames trade levels (both stay above the glows). A text on its own MSUF layer
-- (stackLayer, cdLayer: a relook) takes that level (IconFrames.TextLevel); a bar's name follows its countdown.
-- Rows built by AuraButtons.Sample place their texts there.
local function Layer(part, top)
    local b, view, D = part.button, part.rec.view or EMPTY, C.IconFrames.TEXT_DETAIL
    local low, TextLevel = b:GetFrameLevel() + (part.rec.role == "bar" and BAR_LEVEL or ICON_LEVEL).text, C.IconFrames.TextLevel
    part.stackFrame:SetFrameLevel(TextLevel(b, false, view, view.stackLayer, D.stacks) or top and low + 1 or low)
    part.timeFrame:SetFrameLevel(TextLevel(b, false, view, view.cdLayer, top and D.under or D.over) or top and low or low + 1)
end

-- Every region of one button from rec.lk; idempotent (init and restyle).
local function Style(rec, part)
    local lk, b = rec.lk, part.button
    local bw, px = lk.bw, lk.px
    if not rec.fixed or not rec.anchors[part.pos] then b:SetSize(lk.w, lk.h) end
    -- A shaped icon keeps its inset; rings of the shape replace its square
    -- edges (PaintShape). A buff bar keeps the edges of its row.
    Looks.Edges(rec, part, nil)
    local icon = part.icon
    icon:ClearAllPoints()
    if rec.role == "bar" then
        StyleBar(rec, part, lk, b, icon)
    else
        StyleIcon(rec, part, lk, b, icon)
    end
    icon:SetTexCoord(lk.l, lk.r, lk.t, lk.b)
    if part.cd then icon:SetAlpha((rec.view or EMPTY).numbers and 0 or 1) end
    local count, pos = part.count, lk.sp
    local point, inset = K.POINTS[pos], px + bw
    -- Stack and countdown X, Y and layers are relooks (Settings.lua): read from the view, they add nothing to an
    -- unchanged sync.
    local view = rec.view or EMPTY
    K.Text(count, lk.ss, (view.textStyles or C.state).stackFont, lk.sr, lk.sg, lk.sb)
    count:ClearAllPoints()
    count:SetPoint(point, icon, point, K.POINT_X[pos] * inset + (view.stackX or 0), K.POINT_Y[pos] * inset + (view.stackY or 0))
    count:SetJustifyH(K.JUSTIFY[pos])
    if not part.sample then Layer(part, part.top) end
    -- A new size repaints the pandemic glow, the bar's look the per-spell
    -- border and fill (ApplyEntry follows).
    part.pGen = nil
    Looks.Restyled(part)
    b:SetMouseMotionEnabled(lk.tip)
    if rec.skinLook or part.skinned then PaintSkin(rec, part, lk, b, icon) end
    if lk.shape ~= K.SQUARE or part.shaped then PaintShape(rec, part, lk, b, icon) end
    Glows.Reshape(part, lk.shape, rec.view)
end

-- Per-spell choices on one button: swipe mode, glows, pandemic window,
-- border, fill and name (AuraLooks), stack text (shown, color), countdown
-- (shown, warning threshold) and which text is on top. With dry set it
-- only reports whether a write is needed.
-- Unbound (initializeFrame) it prepares what the binding takes. Hidden text
-- is never bound: a bound one is cleared, then hidden by hand.
local function ApplyEntry(rec, part, entry, dry)
    if (rec.stackExtra or rec.color) and ApplyStackColors(rec, part, entry, dry) then return true end
    -- A stand-in came or went under a skinned slot (showMissing).
    if part.skinned and part.clip ~= Clipped(rec, part) then
        if dry then return true end
        PaintSkin(rec, part, rec.lk, part.button, part.icon)
    end
    local ov, cd = entry.ov or EMPTY, part.cd
    if cd and rec.role == "icon" then
        local mode = rec.view and rec.view.numbers and HIDDEN_SWIPE or ov.swipe or NORMAL_SWIPE
        if part.swipe ~= mode then
            if dry then return true end
            part.swipe = mode
            -- Normal aura swipes run reversed; REVERSED flips them.
            cd:SetReverse(mode ~= REVERSED_SWIPE)
            cd:SetDrawSwipe(mode ~= HIDDEN_SWIPE)
        end
    end
    if part.gate and (part.glow and ApplyGlow(rec, part, ov, dry) or part.stack and ApplyStack(rec, part, ov, dry)
        or ApplyCombatGate(part.gate, part.gOn or part.stack and part.stack.on, dry)) then return true end
    -- The pandemic window: only a new bar look (pGen) or spell choice writes.
    if part.pan and (part.pGen ~= rec.pGen or part.pWant ~= ov.pandemic) and ApplyPandemic(rec, part, ov, dry) then return true end
    -- Border, fill and name where entries choose one (rec.looks) or it still shows (part.looked).
    if (rec.looks or part.looked) and Looks.Apply(rec, part, ov, dry) then return true end
    local b = part.button
    local stacks = Choice(ov.stackText, rec.stackBar)
    local count = stacks and CountOpts(ov) or nil
    if part.countOn ~= stacks or part.countOpts ~= count then
        if dry then return true end
        local was = part.countOn
        part.countOn, part.countOpts = stacks, count
        if not stacks then
            if part.bound and was then b:ClearApplicationCount() end
            part.count:Hide()
        else
            if was == false then part.count:Show() end
            if part.bound then b:SetApplicationCount(part.count, count) end
        end
    end
    local dur = not part.external and part.dur
    if dur then
        local shown = (rec.role ~= "over" or ov.auraCountdown ~= NS.CDM.AURA_COUNTDOWN.COOLDOWN) and Choice(ov.timeText, rec.timeBar)
        if part.durOn ~= shown then
            if dry then return true end
            local was = part.durOn
            part.durOn = shown
            if not shown then
                if part.bound and was then b:ClearDurationText() end
                part.textOpts = nil
                dur:Hide()
            elseif was == false then
                dur:Show()
            end
        end
        if shown and part.bound then
            local opts = TextOpts(ov.threshold, ov.tenthsSeconds, ov.thresholdColor)
            if part.textOpts ~= opts then
                if dry then return true end
                part.textOpts = opts
                b:SetDurationText(dur, opts)
            end
        end
    end
    local top = Choice(ov.textTop, rec.topBar)
    if part.top ~= top then
        if dry then return true end
        part.top = top
        Layer(part, top)
    end
    return false
end

-- Every region of a new button, as its descendants, in our own part record.
local function NewPart(rec, button, k)
    -- No fade-in here ("Animate icons"): Blizzard replays shown animations on
    -- every rebind (a replaced aura, a full rebuild), so the icon would blink.
    local part = { button = button, pos = k, rec = rec }
    part.edges = Edges(button)
    part.icon = button:CreateTexture(nil, "ARTWORK")
    -- Every layer at its own level above the button. Bars (K.AURA_LEVEL):
    -- fill, stack colour (StackColors), markers, glows, countdown and name,
    -- stacks. Icons and overlays (K.AURA_ICON_LEVEL): swipe, glows,
    -- countdown, stacks.
    local base = button:GetFrameLevel()
    local LEVEL = rec.role == "bar" and BAR_LEVEL or ICON_LEVEL
    local lower
    if rec.role == "bar" then
        part.bg = button:CreateTexture(nil, "BACKGROUND")
        lower = Child("StatusBar", button)
        lower:SetMinMaxValues(0, 1)
        lower:SetValue(0)
        part.bar = lower
        -- Stack markers sit above the threshold colour (Style places them
        -- from a pool; the look says which).
        if rec.stackFill and rec.color then
            local markerHost = Child("Frame", button)
            markerHost:SetFrameLevel(base + LEVEL.marks)
            part.markerHost = markerHost
        end
    else
        lower = Child("Cooldown", button, "CooldownFrameTemplate")
        lower:SetDrawBling(false)
        lower:SetHideCountdownNumbers(true)
        lower:SetReverse(true)
        part.cd = lower
    end
    lower:SetFrameLevel(base + LEVEL.fill)
    -- Glows over the icon, fill, colour and markers; text above the glows.
    local level = base + LEVEL.glow
    if rec.pandemic then part.pan = NewPandemic(button, level, part.icon, rec.panLines) end
    if rec.glow or rec.stack then part.gate = Glows.NewGate(button) end
    if rec.glow then part.glow = NewGlow(button, part.gate.frame, level, part.icon, nil, rec.glowLines) end
    if rec.stack then part.stack = NewStack(button, part.gate.frame, level, rec.glowLines, rec.swap and part.icon) end
    -- Stacks and countdown (with the name) on two frames above the glows,
    -- stacks on top until the entry's Text on top says otherwise.
    local stacks = Child("Frame", button)
    stacks:SetAllPoints(button)
    stacks:SetFrameLevel(base + LEVEL.stacks)
    local texts = Child("Frame", button)
    texts:SetAllPoints(button)
    texts:SetFrameLevel(base + LEVEL.text)
    part.stackFrame, part.timeFrame, part.top = stacks, texts, true
    part.count = stacks:CreateFontString(nil, "OVERLAY")
    if rec.text then part.dur = texts:CreateFontString(nil, "OVERLAY") end
    if rec.name then part.name = texts:CreateFontString(nil, "OVERLAY") end
    -- A bar where an entry has its own name gets the string for it.
    if rec.name and rec.label then part.label = texts:CreateFontString(nil, "OVERLAY") end
    if rec.kit then
        -- A new button hides once it is set up: not an aura leaving.
        Hush(rec)
        -- A batch button built after its batch is sealed: it reuses the
        -- sensor initializeFrame gave it; no script is set any more.
        local sensor = premade[button]
        if not sensor then
            sensor = Child("Frame", button)
            sensor:SetAllPoints(button)
            sensor:SetScript("OnShow", Gained)
            sensor:SetScript("OnHide", Lost)
        end
        sensed[sensor] = part
    end
    return part
end

-- Hands the styled regions to the button; bound regions are sealed.
local function Bind(rec, part, k)
    local button = part.button
    button:SetIcon(part.icon)
    if part.cd then button:SetDurationCooldown(part.cd) end
    if part.bar then
        Tracking.BindAura(rec, part)
    end
    if part.dur and part.durOn and not part.external then
        local ov = (rec.styles[k] or NO_ENTRY).ov or EMPTY
        local opts = TextOpts(ov.threshold, ov.tenthsSeconds, ov.thresholdColor)
        button:SetDurationText(part.dur, opts)
        part.textOpts = opts
    end
    if part.name then button:SetSpellName(part.name) end
    -- Without a formatter Blizzard shows stacks above 1 only; the per-spell
    -- stack color passes a shared formatter (CountOpts).
    if part.countOn then button:SetApplicationCount(part.count, part.countOpts) end
    if part.stack then BindStack(button, part.stack) end
    -- 12.1.5 and Forever return nothing here; the result is never used.
    if part.pan then button:AddPandemicRegion(part.pan.region) end
    part.bound = true
end

-- Builds and styles every region of a button as its descendant, binds last
-- (bound regions are sealed) and keeps our state in our own table, never on
-- the button. Its part joins rec.parts, the buttons restyles reach.
-- late: built after its batch, so Blizzard may have given it its aura.
local function Adopt(rec, button, k, late)
    local part = NewPart(rec, button, k)
    part.late = late
    button:SetMouseClickEnabled(false)
    button:SetTooltipAnchorPoint("ANCHOR_BOTTOMRIGHT")
    -- Slots are outside the flow layout: they follow their cell or icon.
    if rec.fixed and rec.anchors[k] then
        button:ClearAllPoints()
        button:SetAllPoints(rec.anchors[k])
    end
    Style(rec, part)
    local entry = rec.entry[k] or NO_ENTRY
    part.external = entry.timer == true and C.AuraTimers.Wants(entry, rec.view)
    if part.external then
        part.bar:Hide()
        if part.dur then part.dur:Hide() end
        if part.spark then part.spark:Hide() end
    end
    ApplyEntry(rec, part, rec.styles[k] or NO_ENTRY, false)
    Bind(rec, part, k)
    local parts = rec.parts
    parts[#parts + 1] = part
end

------------------------------------------------------------------ batches
-- AddAuraGroup pre-builds a batch of buttons (FrameCreationBatchSize, ten,
-- Blizzard_CustomAuraContainer.lua) and runs initializeFrame for each
-- before it returns. The group's frame provider hands out the newest free
-- button (AcquireFrame takes the last of its available list; a released
-- one goes back on top), so a one-frame entry group only ever shows the
-- last button of its batch. While auras are plain (Quiet) the batch is
-- collected and only that button is built; the others stay bare, each
-- with one sensor. Should Blizzard show one of them after all, it is built
-- a frame later, or once auras are plain again (A.FlushPending). While
-- auras are secret the buttons seal on creation, so each is built in
-- initializeFrame, like a button made outside a batch, and so is every
-- batch of a container made because sealed buttons refused a restyle
-- (rec.eager). A shown button that refuses right after its batch waits in
-- rec.waiting; Finish reports the container unfinished meanwhile.
local batch = {}
local dormant = {} -- sensor of a bare button -> { rec, button, pos, sensor }
local woken = {}   -- bare buttons Blizzard showed, waiting to be built
local wakeArmed = false

local function AdoptWoken()
    wakeArmed = false
    for i = #woken, 1, -1 do
        local shell = woken[i]
        if not (Quiet() and Open(shell.button)) or Blocked() then
            -- Pending, so the end of combat, of a restriction or of a
            -- gamepad panel comes back.
            C.Auras.pending[shell.rec.slot] = true
            return
        end
        woken[i] = nil
        Adopt(shell.rec, shell.button, shell.pos, true)
    end
end
AuraButtons.AdoptWoken = AdoptWoken

local function Woke(sensor)
    local shell = dormant[sensor]
    if not shell then return end
    dormant[sensor] = nil
    woken[#woken + 1] = shell
    if wakeArmed then return end
    wakeArmed = true
    C_Timer.After(0, AdoptWoken)
end

-- One sensor per batch button, made inside initializeFrame (the only time
-- the client accepts its scripts): a bare button wakes on show; once built,
-- a kit button's sensor hears gains and losses (sensed).
local function SensorShown(sensor)
    if dormant[sensor] then return Woke(sensor) end
    if sensed[sensor] then Gained(sensor) end
end
local function SensorHidden(sensor)
    if sensed[sensor] then Lost(sensor) end
end
local function Dormant(rec, button, k)
    local sensor = Child("Frame", button)
    sensor:SetAllPoints(button)
    dormant[sensor] = { rec = rec, button = button, pos = k, sensor = sensor }
    premade[button] = sensor
    sensor:SetScript("OnShow", SensorShown)
    if rec.kit then sensor:SetScript("OnHide", SensorHidden) end
end

-- Around AddAuraGroup: true when the batch is collected (auras plain).
function AuraButtons.BeginBatch(rec)
    for i = #batch, 1, -1 do batch[i] = nil end
    if rec.eager or not Quiet() then return false end
    rec.batch = batch
    return true
end
function AuraButtons.EndBatch(rec, k)
    rec.batch = nil
    local n = #batch
    local shown = batch[n]
    -- The shown button is built now; its sensor no longer wakes it.
    local sensor = shown and premade[shown]
    if sensor then dormant[sensor] = nil end
    if shown and Open(shown) then
        Adopt(rec, shown, k)
    elseif shown then
        local waiting = rec.waiting or {}
        rec.waiting = waiting
        waiting[#waiting + 1] = { rec = rec, button = shown, pos = k }
    end
    for i = n, 1, -1 do batch[i] = nil end
end
-- Builds the shown buttons that refused right after their batch; false
-- while one still refuses (the container then counts as refusing a
-- restyle, Auras.Run).
function AuraButtons.Finish(rec)
    local waiting = rec.waiting
    if not waiting then return true end
    for i = #waiting, 1, -1 do
        local shell = waiting[i]
        if not (Quiet() and Open(shell.button)) then return false end
        waiting[i] = nil
        Adopt(rec, shell.button, shell.pos, true)
    end
    rec.waiting = nil
    return true
end

-- initializeFrame, from Blizzard's frame provider: inside a collected
-- batch the button waits for EndBatch; otherwise it is built at once (a
-- slot's one button, a batch made while auras are secret). Both run inside
-- our AddAuraGroup and AddAuraSlot, which wait for an open Forever gamepad
-- panel (Blocked); a group's pool never grows on its own (K.Child).
local function Init(rec, button, k)
    local list = rec.batch
    if list then
        list[#list + 1] = button
        Dormant(rec, button, k)
        return
    end
    Adopt(rec, button, k)
end

AuraButtons.TextOpts, AuraButtons.Look, AuraButtons.Hush, AuraButtons.Quiet, AuraButtons.Mutable = TextOpts, Look, Hush, Quiet, Mutable

AuraButtons.Blocked = Blocked
AuraButtons.Style, AuraButtons.ApplyEntry, AuraButtons.Init, AuraButtons.NewPart = Style, ApplyEntry, Init, NewPart
