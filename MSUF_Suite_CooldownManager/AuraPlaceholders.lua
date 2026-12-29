local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Addon-owned stand-ins on aura bar cells: the sample rows the options
-- page and MSUF Edit Mode draw, and the dimmed icons of missing buffs.
local K, AuraButtons = C.Const, C.AuraButtons
local floor, max = math.floor, math.max
local EMPTY, QUESTION = C.EMPTY, K.QUESTION_ICON
local STACK_COLOR = NS.CDM.SPELL_DEFAULTS.stackColor
local Px = K.Px
local holders = {} -- addon-owned samples and missing-aura placeholders per cell
local targetHolds = {} -- the harmful target stand-ins configured to glow
local targetEligible = false

-- A plain, reusable sample shares the live bar's style. It never binds a
-- unit, reads aura state, or writes an entry; menu and Edit Mode use it alike.
local function StackColor(view, amount)
    local a, b, c = view.barStackColorAt or 0, view.barStackColorAt2 or 0, view.barStackColorAt3 or 0
    if a <= 0 then return end
    local best, color = 0
    if amount >= a then best, color = a, view.barStackColor or "ff6633" end
    if b > 0 then
        if amount >= b and b >= best then best, color = b, view.barStackColor2 or "ff6633" end
        if c > 0 and amount >= c and c >= best then color = view.barStackColor3 or "ff6633" end
    end
    return color
end

-- The editor owns these ordinary sample values. No live aura frame is read.
-- count: the stacks to show on a bar that time fills (a stack rule's sample).
function AuraButtons.SampleProgress(row, value, phase, count)
    local view, ov, part, lk = row.sampleView, row.sampleOv, row.part, row.rec.lk
    local stacks = row.rec.stackFill
    local amount = stacks and value or not stacks and count or max(1, floor(lk.smax * .6))
    local remaining = phase and 10 - phase or 8
    local fill = view.barFill == K.BAR_FILL.FILL
    local fraction = fill and .4 or .6
    if not stacks and value then
        fraction = value / 100
        remaining = floor(10 * (fill and 1 - fraction or fraction) + .5)
    elseif phase then
        fraction = (fill and phase or remaining) / 10
    end
    if row.sampleAmount == amount and row.sampleTime == remaining and row.sampleFraction == fraction then return end
    row.sampleAmount, row.sampleTime, row.sampleFraction = amount, remaining, fraction
    part.bar:SetValue(stacks and amount or fraction, part.bar.ease)
    local hex = stacks and StackColor(view, amount) or part.fillHex
    if hex then
        part.bar:SetStatusBarColor(K.HexRGB(hex))
    else
        part.bar:SetStatusBarColor(lk.fr, lk.fg, lk.fb, 1)
    end
    part.icon:SetTexture(not row.liveTimer and C.AuraGlows.SwapIcon(ov, amount) or row.sampleTexture or QUESTION)
    local threshold, tenths, r, g, b = K.CountdownSettings(ov)
    part.dur:SetText(tenths > remaining and remaining .. ".0" or tostring(remaining))
    local state = C.state
    if (state.urgent or 0) > remaining then
        part.dur:SetTextColor(state.urR or 1, state.urG or 1, state.urB or 1)
    elseif threshold > remaining then
        part.dur:SetTextColor(r or 1, g or 1, b or 1)
    else
        part.dur:SetTextColor(lk.cr, lk.cg, lk.cb)
    end
    part.count:SetText(amount > 1 and tostring(amount) or "")
    if (ov.stackColorAt or 0) > 0 and amount >= ov.stackColorAt then
        local color = ov.stackColor
        part.count:SetTextColor(K.HexRGB(color ~= nil and color ~= "" and color or STACK_COLOR))
    else
        part.count:SetTextColor(lk.sr, lk.sg, lk.sb)
    end
end

function AuraButtons.SampleRows(holder, value, tick)
    if type(value) ~= "number" then value = nil end
    for i = 1, holder.count do
        local row, amount = holder.rows[i], value
        local phase = tick and (tick + i - 1) % 10 or nil
        if phase and row.rec.stackFill then
            amount = 1 + floor((row.rec.lk.smax - 1) * phase / 9)
        end
        AuraButtons.SampleProgress(row, amount, phase)
    end
end

function AuraButtons.Sample(parent, row, view, ov, texture, name, liveTimer)
    if not row then
        row = S.CreateFrame("Frame", nil, parent)
        row.rec = { role = "bar", lk = {} }
        local times = S.CreateFrame("Frame", nil, row)
        local stacks = S.CreateFrame("Frame", nil, row)
        times:SetAllPoints(row)
        stacks:SetAllPoints(row)
        local part = { button = row, edges = {}, sample = true,
            timeFrame = times, stackFrame = stacks,
            icon = S.CreateTexture(row, nil, "ARTWORK"), bg = S.CreateTexture(row, nil, "BACKGROUND"),
            bar = S.CreateFrame("StatusBar", nil, row),
            name = S.CreateFontString(times, nil, "OVERLAY"), dur = S.CreateFontString(times, nil, "OVERLAY"),
            count = S.CreateFontString(stacks, nil, "OVERLAY") }
        for i = 1, 4 do part.edges[i] = S.CreateTexture(row, nil, "OVERLAY") end
        part.bar:SetFrameLevel(row:GetFrameLevel())
        row.part = part
        row.name, row.icon, row.bg, row.fill = part.name, part.icon, part.bg, part.bar
    end
    ov = ov or EMPTY
    local px = Px()
    if row.sampleView == view and row.sampleStyle == view.styleGen and row.sampleBehavior == view.behaviorGen
        and row.sampleOv == ov and row.sampleTexture == texture and row.sampleName == name and row.samplePx == px then return row end
    row.sampleView, row.sampleStyle, row.sampleBehavior = view, view.styleGen, view.behaviorGen
    row.sampleOv, row.sampleTexture, row.sampleName = ov, texture, name
    row.samplePx = px
    local rec, part = row.rec, row.part
    rec.stackFill, rec.view = view.barStacks == true, view
    -- The live buttons' look and markers (AuraButtons Look and Style).
    AuraButtons.Look(rec, view)
    AuraButtons.Style(rec, part)
    -- The entry's own border and fill, as on its live button.
    C.AuraLooks.Apply(rec, part, ov, false)
    part.name:SetText(name or "")
    part.name:SetShown(view.barName ~= false and not rec.lk.tall)
    part.dur:SetShown(K.Choice(ov.timeText, K.BarTime(view)))
    part.count:SetShown(K.Choice(ov.stackText, K.BarStacks(view, false)))
    part.bar:SetMinMaxValues(0, rec.stackFill and rec.lk.smax or 1)
    if view.barSmooth then part.bar:SetValue(0, Enum.StatusBarInterpolation.Immediate) end
    row.sampleAmount = nil
    row.liveTimer = liveTimer
    AuraButtons.SampleProgress(row)

    local level, menu = row:GetFrameLevel(), parent.menuSample == true
    local top, TextLevel, D = K.Choice(ov.textTop, K.BarStacksTop(view)), C.IconFrames.TextLevel, C.IconFrames.TEXT_DETAIL
    part.stackFrame:SetFrameLevel(TextLevel(row, menu, view, view.stackLayer, D.stacks) or level + (top and 3 or 2))
    part.timeFrame:SetFrameLevel(TextLevel(row, menu, view, view.cdLayer, top and D.under or D.over) or level + (top and 2 or 3))
    return row
end

------------------------------------------------------------------ placeholders
-- Addon-owned regions on the cell, under the slot button: a dimmed icon
-- for missing buffs (showMissing) and the sample icon in the preview. The
-- bar's icon skin (barMeta.skinLook) frames the dimmed icon as on the live
-- buttons, from its own frame over the cell (SkinHeld), so showing or hiding
-- a stand-in, also in combat (a buff that drops, the preview's end), shows or
-- hides that frame and asks MSUF nothing.
--
-- The rule is static (settings only): a fixed slot clips its skin to its icon
-- exactly while its stand-in is held (AuraButtons.Held, AuraButtons.lua's
-- Clipped), and the held stand-in draws the skin around its icon, so the
-- shadow and frame outside the slot's icon are drawn once. Documented limit
-- (owner, 2026-10-18): a skin, border or showMissing change while auras are
-- secret (M+, PvP: sealed slots that restyle when auras open) shows the new
-- outer skin around the old inner skin until then. Second documented limit
-- (owner, 2026-10-18): where two live surfaces overlap in one cell without a
-- held stand-in (a running summon or manual timer row over its own active
-- aura's slot; a both entry's player and target slots with both auras up),
-- each draws its whole skin, so translucent layers (the soft shadow) darken
-- there; opaque frame layers look the same, in and out of combat alike.
local function HideSkin(h)
    if h.skinFrame then h.skinFrame:Hide() end
end
local skinnedMode = false -- a bar decorates (AuraButtons.StandIns)
-- The frame hides and waits for a later skin; the mask comes off.
local function Park(cell, h)
    local frame = h.skinFrame
    if frame then
        frame:Hide()
        h.skinFrame, h.parkedSkin = nil, frame
        h.skinLook, h.skinW, h.skinH, h.skinned = nil, nil, nil, nil
    end
    if h.shapeOf then
        h.shapeOf = nil
        NS.HostBridge.ApplyIconShape(cell, K.SQUARE, h.icon, nil, h.icon)
    end
end
-- The stand-in's skin frame in `look` at its size around its icon: MSUF
-- paints only when the look or the size changed; showing or hiding the frame
-- asks it nothing.
local function Draw(cell, h, look, w, height)
    local frame = h.skinFrame
    if look and not frame then
        frame = h.parkedSkin or S.CreateFrame("Frame", nil, cell)
        frame:SetAllPoints(cell)
        h.skinFrame, h.parkedSkin = frame, nil
    end
    if not frame then return end
    if h.skinLook ~= look or h.skinW ~= w or h.skinH ~= height then
        h.skinLook, h.skinW, h.skinH = look, w, height
        h.skinned = NS.HostBridge.PaintIconSkin(frame, look, w, height, h.icon) or nil
    end
    frame:SetShown(h.skinned == true)
end
-- What a stand-in's cell shows: (no bar decorating: parked) the bar's own
-- skin while the stand-in is held, else nothing.
local function Settle(cell, h)
    if not skinnedMode then return Park(cell, h) end
    if h.shown then return Draw(cell, h, h.ownLook, h.ownW, h.ownH) end
    HideSkin(h)
end
local function ShowEdges(edges, show)
    for i = 1, 4 do edges[i]:SetShown(show) end
end

-- A stand-in's border: its edges, or the bar's border texture (h.art) under the slot button like its icon.
local function ShowBorder(cell, h, show)
    if h.edges then ShowEdges(h.edges, show and h.edgesWanted == true) end
    local art, surface, lk = show and h.art or nil, h.border, h.lk
    if not (art or surface) then return end
    if not surface then
        surface = { owner = cell, anchor = h.icon, layer = "BACKGROUND" }
        h.border = surface
    end
    NS.ShapeArt.PaintBorder(surface, art, lk.w, lk.h, lk.px, lk.er, lk.eg, lk.eb, h.dim and .5 or 1)
end

local function PlaceEdges(cell, h, lk, dim, art, show)
    local bw, edges = show and not art and lk.shape == K.SQUARE and lk.bw or 0, h.edges
    if bw > 0 then
        if not edges then
            edges = {}
            for i = 1, 4 do edges[i] = S.CreateTexture(cell, nil, "BACKGROUND", nil, 2) end
            h.edges = edges
        end
        K.PlaceEdges(edges, cell, bw, lk.er, lk.eg, lk.eb, dim and .5 or 1)
    end
    h.edgesWanted, h.art, h.lk = bw > 0, show and art or nil, lk
    ShowBorder(cell, h, true)
end

local Missing
local function UnholdPlain(cell)
    local h = cell and holders[cell]
    if h then targetHolds[cell] = nil end
    if h and h.glow then Missing(cell, h, nil, nil, false) end
    if h and h.shown then
        h.shown = false
        h.edgesWanted = false
        h.icon:Hide()
        h.bg:Hide()
        h.name:Hide()
        ShowBorder(cell, h, false)
        if h.sample then h.sample:Hide() end
    end
end
local function UnholdSkinned(cell)
    UnholdPlain(cell)
    local h = cell and holders[cell]
    if h then Settle(cell, h) end
end

-- The bar's own skin of a held stand-in (Settle draws it) and its shape when
-- that changed (a style pass); a stand-in shown again only shows the skin's
-- frame.
local function SkinHeld(cell, h, lk, bar, look)
    local inset = (bar or lk.shape ~= K.SQUARE) and lk.bw or 0
    local skin, w, height = look, lk.w - 2 * inset, lk.h - 2 * inset
    if bar then
        if not lk.icon then skin = nil end
        if lk.tall then height = w else w = height end
    end
    h.ownLook, h.ownW, h.ownH = skin, w, height
    Settle(cell, h)
    local shape = lk.shape ~= K.SQUARE and lk.shape or nil
    if h.shapeOf ~= shape then
        h.shapeOf = shape
        NS.HostBridge.ApplyIconShape(cell, lk.shape, h.icon, nil, h.icon)
    end
end
local function HoldPlain(cell, entry, barMeta, dim, view)
    local h = holders[cell]
    if not h then
        h = { bg = S.CreateTexture(cell, nil, "BACKGROUND", nil, 0), icon = S.CreateTexture(cell, nil, "BACKGROUND", nil, 1),
            name = S.CreateFontString(cell, nil, "ARTWORK") }
        h.name:SetWordWrap(false)
        h.name:SetJustifyH("LEFT")
        holders[cell] = h
    end
    local tex = (entry.ov or EMPTY).icon or entry.texture or QUESTION
    if not dim and barMeta.role == "bar" then
        h.shown, h.e, h.look, h.dim = true, nil, nil, nil
        h.icon:Hide()
        h.bg:Hide()
        h.name:Hide()
        h.edgesWanted, h.art = false, nil
        ShowBorder(cell, h, false)
        local ov = (entry.placeStyle or entry).ov
        h.sample = AuraButtons.Sample(cell, h.sample, view, ov, tex, C.Const.EntryLabel(entry))
        h.sample:SetAllPoints(cell)
        h.sample:Show()
        return
    end
    if h.sample then h.sample:Hide() end
    local label = barMeta.role == "bar" and C.Const.EntryLabel(entry)
    if h.shown and h.e == entry and h.tex == tex and h.look == barMeta.look and h.dim == dim
        and h.label == label and h.barName == view.barName then return end
    h.label, h.barName = label, view.barName
    h.shown, h.e, h.tex, h.look, h.dim = true, entry, tex, barMeta.look, dim
    local lk, icon = barMeta.lk, h.icon
    local bw = lk.bw
    icon:SetTexture(tex)
    icon:SetTexCoord(lk.l, lk.r, lk.t, lk.b)
    icon:SetDesaturated(dim)
    icon:SetAlpha(view.numbers and 0 or dim and .5 or 1)
    icon:ClearAllPoints()
    if barMeta.role == "bar" then
        local left = lk.side == K.BAR_ICON_SIDE.LEFT
        local point = left and "TOPLEFT" or lk.tall and "BOTTOMLEFT" or "TOPRIGHT"
        local size = (lk.tall and lk.w or lk.h) - 2 * bw
        icon:SetPoint(point, cell, point, (left or lk.tall) and bw or -bw, lk.tall and not left and bw or -bw)
        icon:SetSize(size, size)
        icon:SetShown(lk.icon)
        local bg, name = h.bg, h.name
        bg:ClearAllPoints()
        bg:SetAllPoints(cell)
        bg:SetTexture(lk.tex)
        bg:SetVertexColor(lk.fr * .25, lk.fg * .25, lk.fb * .25, dim and lk.bgA * .6 or lk.bgA)
        bg:Show()
        S.SetStyledFont(name, lk.font, lk.cs, lk.flags, lk.rendering, lk.shadow, lk.shadowOpacity, lk.shadowDistance)
        name:SetTextColor(lk.cr, lk.cg, lk.cb, dim and .6 or 1)
        name:ClearAllPoints()
        local lead = lk.icon and lk.h or 0
        name:SetPoint("LEFT", cell, "LEFT", (left and lead or 0) + 4 * lk.px, 0)
        name:SetPoint("RIGHT", cell, "RIGHT", -(left and 0 or lead) - 4 * lk.px, 0)
        name:SetText(label)
        name:SetShown(view.barName ~= false and not lk.tall)
        PlaceEdges(cell, h, lk, dim, view.borderArt, view.borderArt ~= nil)
    else
        local inset = (view.borderArt or lk.shape ~= K.SQUARE) and bw or 0
        icon:SetPoint("TOPLEFT", cell, "TOPLEFT", inset, -inset)
        icon:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -inset, inset)
        icon:Show()
        h.bg:Hide()
        h.name:Hide()
        PlaceEdges(cell, h, lk, dim, view.borderArt, true)
    end
end
-- Suite main's Hold, then the skin: none under a bar's sample row (its own
-- look), else the bar's skin and shape (SkinHeld).
local function HoldSkinned(cell, entry, barMeta, dim, view)
    HoldPlain(cell, entry, barMeta, dim, view)
    local h, lk, look = holders[cell], barMeta.lk, barMeta.skinLook
    -- A bar's sample row: its own look. The stand-in's skin, size and mask
    -- stay current (a settings change in the preview) and its frame hidden,
    -- so the stand-in coming back (the preview closed in combat) only shows it.
    if h.e == nil then
        if look or h.skinFrame or lk.shape ~= K.SQUARE or h.shapeOf then SkinHeld(cell, h, lk, true, look) end
        return HideSkin(h)
    end
    if look or h.skinFrame or lk.shape ~= K.SQUARE or h.shapeOf then SkinHeld(cell, h, lk, barMeta.role == "bar", look) end
end

-- Without a skin or shape on any bar (the settings read, beside
-- Icons.Decorations), stand-ins run Suite main's Hold and Unhold; each
-- stand-in's skin frame is parked and its mask taken off then (out of
-- combat), and a later skin takes the frame back.
local Hold, Unhold = HoldPlain, UnholdPlain
function AuraButtons.StandIns(any)
    any = any == true
    if any == skinnedMode then return end
    skinnedMode = any
    Hold, Unhold = any and HoldSkinned or HoldPlain, any and UnholdSkinned or UnholdPlain
    if any then return end
    for cell, h in pairs(holders) do Park(cell, h) end
end
local function Unholds(slot)
    local bar = C.bars[slot]
    if not bar or not bar.cells then return end
    local cells = bar.cells
    for i = 1, #cells do Unhold(cells[i]) end
end

-- Whether a fixed slot's cell holds a stand-in under its button: in the
-- preview every entry's sample, else a missing buff the entry or its bar
-- shows (AuraButtons.lua clips the slot button's skin over it).
local function Held(entry, view, preview)
    if preview then return true end
    if entry.src == "p" then return false end
    local ov = entry.ov or EMPTY
    local show = ov.showMissing
    if show == nil then show = view.showMissing == true end
    -- A glow while missing glows on the stand-in, so it holds one.
    return (show or ov.missingGlow == true) and true or false
end
AuraButtons.Held = Held

------------------------------------------------------------------ glow while missing
-- "Glow while missing" (missingGlow): a missing buff's stand-in glows in its
-- spell's glow style and color (else the bar's). Textures of a frame at its
-- cell's level, so the slot button above covers it while the buff is
-- active: nothing runs per aura event. The flipbook styles have their usual
-- size, clipped at the icon (their halo would show around the active buff);
-- the edge styles draw its border (Pulse pulses; Pixel and Autocast hold a
-- still border). Made on first use, kept per cell. "All glows only in
-- combat" shows it in combat only (MissingCombat, the combat edges); hidden
-- there, over a target it does not fit or on an unseen bar, it runs nothing.
local lit = {} -- cell -> its glow frame while one is wanted
local function Light(cell, g)
    local state, bar = C.state, C.bars[g.slot]
    local on = (not state.allGlowsCombat or state.inCombat or state.preview) and (not targetHolds[cell] or targetEligible)
        and not (bar and bar.hidden) and true or false
    if g.on == on then return end
    g.on = on
    g:SetShown(on)
    local anim = g.anim
    if not anim then return end
    if on then anim:Play() else anim:Stop() end
end
function AuraButtons.WantsTargetMissing(entry)
    return entry.unit == "target" and not entry.auraHelpful and entry.src ~= "p"
        and (entry.ov or EMPTY).missingGlow == true
end
local function SetTargetContent(cell, h, show)
    h.icon:SetShown(show and h.targetIcon)
    ShowBorder(cell, h, show)
    if h.targetBar then
        h.bg:SetShown(show)
        h.name:SetShown(show and h.targetName)
    end
    if h.skinFrame then h.skinFrame:SetShown(show and h.skinned == true) end
end
local function EligibleTarget()
    local attackable = UnitCanAttack("player", "target")
    if not S.Public(attackable) or attackable ~= true then return false end
    local dead = UnitIsDeadOrGhost("target")
    return S.Public(dead) and dead == false
end
function AuraButtons.TargetMissingChanged()
    if not next(targetHolds) then return end
    local eligible = EligibleTarget()
    if targetEligible == eligible then return end
    targetEligible = eligible
    for cell, h in pairs(targetHolds) do
        SetTargetContent(cell, h, eligible)
        if lit[cell] then Light(cell, lit[cell]) end
    end
end
local function Paint(g, lk, style, r, gg, b)
    local spec = K.GLOW[style]
    local w, h, px = lk.w, lk.h, Px()
    if g.st == style and g.r == r and g.g == gg and g.b == b and g.w == w and g.h == h and g.px == px then return end
    g.st, g.r, g.g, g.b, g.w, g.h, g.px = style, r, gg, b, w, h, px
    if g.anim then g.anim:Stop() end
    g.on = nil
    if spec.atlas then
        g.flip:SetAtlas(spec.atlas)
        g.flip:SetSize(w * spec.scale, h * spec.scale)
        g.flip:SetDesaturated(r ~= nil)
        g.flip:SetVertexColor(r or 1, gg or 1, b or 1)
        K.SetFlipBook(g.book, spec)
        K.PlaceEdges(g.edges, g, 0)
    else
        local gold = K.GLOW_GOLD
        K.PlaceEdges(g.edges, g, K.Pixels(spec.edge), r or gold[1], gg or gold[2], b or gold[3], 1)
    end
    g.flip:SetShown(spec.atlas ~= nil)
    g.anim = (spec.atlas and g.book) or (spec.pulse and g.pulse) or nil
end
function Missing(cell, h, entry, view, on)
    local g = h.glow
    if not on then
        if g and lit[cell] then
            lit[cell], g.on = nil, nil
            if g.anim then g.anim:Stop() end
            g:Hide()
        end
        return
    end
    if not g then
        g = S.CreateFrame("Frame", nil, cell)
        g:SetAllPoints(cell)
        g:SetClipsChildren(true)
        g.art = S.CreateFrame("Frame", nil, g)
        g.art:SetAllPoints(g)
        g.flip = S.CreateTexture(g.art, nil, "OVERLAY")
        g.flip:SetPoint("CENTER", g, "CENTER")
        g.book, g.edges, g.pulse = K.FlipBook(g.flip, K.GLOW[1]), K.NewEdges(g), K.Pulse(g, K.GLOW[3].pulse)
        h.glow = g
    end
    -- Under the slot button: the cell's own level.
    local level = cell:GetFrameLevel()
    g:SetFrameLevel(level)
    g.art:SetFrameLevel(level)
    local ov = (entry.placeStyle or entry).ov or EMPTY
    Paint(g, h.lk, K.GlowSpec(ov, view.glowStyle, view.glowTint, view.glowR, view.glowG, view.glowB))
    lit[cell], g.slot = g, entry.slot
    Light(cell, g)
end
-- Combat edges, the "only in combat" switch and a bar hidden or seen again.
function AuraButtons.MissingCombat()
    for cell, g in pairs(lit) do Light(cell, g) end
end
C.MissingGlowGate = AuraButtons.MissingCombat
-- Diagnostics and tests: the glow a cell's stand-in shows (nil: none).
function C.Diagnostics.MissingGlow(cell) return lit[cell] end

-- preview: the aura layer's preview state (every entry shows its sample).
local function Placeholders(slot, view, plan, barMeta, preview)
    -- The bar and its cells exist once the layout built them.
    local bar = C.bars[slot]
    if not (bar and bar.cells) then return end
    local Cell = C.Layout.Cell
    local entries = plan.entries
    local targetWanted = false
    for i = 1, #entries do
        local entry = entries[i]
        local show, glow = preview, false
        if not show and barMeta.fixed and entry.src ~= "p" then
            local ov = entry.ov or EMPTY
            show, glow = ov.showMissing, ov.missingGlow == true
            if show == nil then show = view.showMissing == true end
            show = show or glow
        end
        if show then
            local cell = Cell(slot, i)
            local target = glow and AuraButtons.WantsTargetMissing(entry)
            if targetHolds[cell] and not target then Unhold(cell) end
            Hold(cell, entry, barMeta, not preview, view)
            local h = holders[cell]
            if target then
                targetWanted, targetHolds[cell] = true, h
                h.targetBar = barMeta.role == "bar"
                h.targetIcon = not h.targetBar or barMeta.lk.icon == true
                h.targetName = view.barName ~= false and not barMeta.lk.tall
                SetTargetContent(cell, h, targetEligible)
            end
            if glow or h.glow then Missing(cell, h, entry, view, glow) end
        else
            Unhold(bar.cells[i])
        end
    end
    local cells = bar.cells
    for i = #entries + 1, #cells do Unhold(cells[i]) end
    if targetWanted then AuraButtons.TargetMissingChanged() end
end

AuraButtons.Unholds, AuraButtons.Placeholders = Unholds, Placeholders
