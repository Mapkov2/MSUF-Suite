local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Native animations start and stop on edges. Proc, ready and aura share one
-- glow per icon; assisted combat uses separate ants (AssistIcon owns its own icon).
-- Range checks are reference counted per spell until the last icon lets go.
local K, bars, views = C.Const, C.bars, C.views
local KIND = K.KIND
local USABLE, USABLE_TINT = S.USABLE, S.USABLE_TINT
local DEFAULT_USABLE, NO_POWER, UNUSABLE = USABLE and USABLE.USABLE, USABLE and USABLE.NO_POWER, USABLE and USABLE.UNUSABLE
local Effects = {}
C.Effects = Effects
local Public = S.Public
local issecret, Scrub = _G.issecretvalue, scrubsecretvalues
local EMPTY = C.EMPTY
local Lines = C.GlowLines
local IsUsable = C_Spell.IsSpellUsable
local InRange = C_Spell.IsSpellInRange
local function EnableRangeCheck(spell, enabled) S.SetNativeSpellRange("cooldownManager", spell, enabled) end
local IsOverlayed = C_SpellActivationOverlay.IsSpellOverlayed
local IsUsableItem = C_Item.IsUsableItem
local rangeRefs = {}
local ranged = {}
local fxIcons = {}
local REASONS = { proc = "gProc", ready = "gReady", aura = "gAura", active = "gActive" }
local assistSpell
function Effects.AssistSpell() return assistSpell end
-- The press flash fades over the icon. Ordinary icons make it on first press;
-- shaped icons make it in their decoration so both share the shape mask.
-- ParkPulse parks an unplayed flash with its shape. First play clears that mark.
local unplayed = setmetatable({}, { __mode = "k" })
local function Played(flash)
    flash:SetScript("OnPlay", nil)
    unplayed[flash] = nil
end
function Effects.ParkPulse(icon)
    local flash = icon.pressPulse
    if flash and unplayed[flash] then icon.pressPulse, icon.parkedPulse = nil, flash end
end
local function HidePulse(flash)
    local tex = flash:GetParent()
    if tex then tex:Hide() end
end
local function BuildPulse(icon)
    local overlay = S.CreateTexture(icon.over, nil, "OVERLAY")
    overlay:SetAllPoints(icon.cd)
    overlay:SetColorTexture(1, 1, 1, 1)
    overlay:SetAlpha(0)
    overlay:Hide()
    local flash = overlay:CreateAnimationGroup()
    local alpha = flash:CreateAnimation("Alpha")
    alpha:SetFromAlpha(.35)
    alpha:SetToAlpha(0)
    alpha:SetDuration(.18)
    flash:SetScript("OnFinished", HidePulse)
    flash:SetScript("OnStop", HidePulse)
    return flash
end
function Effects.PreparePulse(icon)
    if icon.pressPulse then return end
    local parked = icon.parkedPulse
    if parked then icon.pressPulse, icon.parkedPulse = parked, nil return end
    local flash = BuildPulse(icon)
    unplayed[flash] = true
    flash:SetScript("OnPlay", Played)
    icon.pressPulse = flash
end
function Effects.Press(entry)
    local icon, bar = entry.icon, bars[entry.slot]
    if not icon or not icon:IsShown() or entry.hidden or not entry.canvas and (not bar or bar.hidden) then return end
    local pulse = icon.pressPulse
    if not pulse then
        pulse = BuildPulse(icon)
        icon.pressPulse = pulse
    end
    pulse:Stop()
    local tex = pulse:GetParent()
    if tex then tex:Show() end
    pulse:Play()
end
-- An icon's glow and ants share a gate: closed outside a fight ("All glows only in combat") and on a bar of
-- which nothing shows, it runs no loop. A dark icon's gate may be out of date: it is set as the icon lights.
local function Seen(icon)
    local state, entry = C.state, icon.entry
    if state.preview then return true end
    if state.allGlowsCombat and not state.inCombat then return false end
    -- Action buttons carry another icon's entry; a kick mark names its icon.
    local bar = entry and entry.icon == (icon.owner or icon) and not entry.canvas and bars[entry.slot]
    return not (bar and bar.hidden)
end
local function GlowGate(icon)
    local seen = Seen(icon)
    if icon.effectsAllowed == seen then return seen end
    icon.effectsAllowed = seen
    icon.effectGate:SetShown(seen)
    local run, anim = seen and "Play" or "Stop", icon.glow and icon.glow.anim
    if anim then anim[run](anim) end
    if icon.antsOn then icon.ants.anim[run](icon.ants.anim) end
    return seen
end
Effects.GlowGate = GlowGate
local function EnsureGate(icon)
    if icon.effectGate then return icon.effectGate end
    icon.effectGate = S.CreateFrame("Frame", nil, icon)
    icon.effectGate:SetAllPoints(icon)
    return icon.effectGate
end

------------------------------------------------------------------ glow frames
local function EnsureGlow(icon)
    local glow = icon.glow
    if glow then return glow end
    glow = S.CreateFrame("Frame", nil, EnsureGate(icon))
    glow:SetAllPoints(icon)
    glow:SetFrameLevel(icon:GetFrameLevel() + K.LEVEL.glow)
    glow:Hide()
    local flip = S.CreateTexture(glow, nil, "OVERLAY")
    flip:SetPoint("CENTER", icon, "CENTER")
    flip:Hide()
    glow.flip, glow.flipOn = flip, false
    glow.flipAnim = K.FlipBook(flip, K.GLOW[1])
    local edges = K.NewEdges(glow)
    for i = 1, 4 do edges[i]:Hide() end
    glow.edges, glow.edgesOn = edges, false
    glow.pulse = K.Pulse(glow, K.GLOW[3].pulse)
    icon.glow = glow
    fxIcons[icon] = true
    return glow
end

-- Style and color for an entry: per-spell choices first, then the bar.
local function GlowSpec(entry, view)
    return K.GlowSpec(entry and entry.ov or EMPTY, view.glowStyle, view.glowTint, view.glowR, view.glowG, view.glowB)
end

-- Atlas, edges, size and tint persist while hidden. Pixel and Autocast lines
-- are painted by GlowLines.PaintIcon.
local function PaintPlain(glow, icon, spec, style, r, g, b, w, h)
    if spec.lines then return Lines.PaintIcon(glow, icon, spec, r, g, b, w, h) end
    local px = K.Px()
    if glow.pStyle == style and glow.pR == r and glow.pG == g and glow.pB == b and glow.pW == w and glow.pH == h and glow.pPx == px then return end
    glow.pStyle, glow.pR, glow.pG, glow.pB, glow.pW, glow.pH, glow.pPx = style, r, g, b, w, h, px
    local flip, edges = glow.flip, glow.edges
    if glow.linesOn then Lines.Off(glow) end
    if spec.atlas then
        NS.GlowEngine.PaintFlip(flip, glow.flipAnim, spec, r, g, b, w, h)
        if glow.edgesOn then
            glow.edgesOn = false
            for i = 1, 4 do
                edges[i]:Hide()
            end
        end
        if not glow.flipOn then
            glow.flipOn = true
            flip:Show()
        end
    else
        local gold = K.GLOW_GOLD
        K.PlaceEdges(edges, icon, K.Pixels(spec.edge), r or gold[1], g or gold[2], b or gold[3], 1)
        glow.edgesOn = true
        if glow.flipOn then
            glow.flipOn = false
            flip:Hide()
        end
    end
end

-- A shaped glow uses its icon's ring. Style, color, pixel grid and shape
-- affect placement; size alone moves the rings with the texture.
-- The Blizzard alert keeps its square art. STAR has no edge ring.
local function PaintShaped(glow, icon, spec, style, r, g, b, w, h)
    local shape = icon.shape
    if not shape or spec.atlas then
        if glow.ringsOn then
            glow.ringsOn = false
            K.PlaceRings(glow.rings, glow, icon.tex, nil, 0)
        end
        return PaintPlain(glow, icon, spec, style, r, g, b, w, h)
    end
    local px = K.Px()
    if glow.ringsOn and glow.rStyle == style and glow.rR == r and glow.rG == g and glow.rB == b and glow.rPx == px
        and glow.rShape == shape then return end
    glow.rStyle, glow.rR, glow.rG, glow.rB, glow.rPx, glow.rShape = style, r, g, b, px, shape
    glow.pStyle = nil
    if glow.linesOn then Lines.Off(glow) end
    K.PlaceEdges(glow.edges, icon, 0)
    glow.edgesOn = false
    if glow.flipOn then
        glow.flipOn = false
        glow.flip:Hide()
    end
    local gold = K.GLOW_GOLD
    glow.rings = glow.rings or {}
    K.PlaceRings(glow.rings, glow, icon.tex, shape, math.max(1, math.floor(spec.edge + .5)), r or gold[1], g or gold[2], b or gold[3])
    glow.ringsOn = true
end
-- The most rings an edge glow style draws (PaintShaped: one per edge pixel).
local MAX_RINGS = 1
for _, spec in pairs(K.GLOW) do
    if spec.edge then MAX_RINGS = math.max(MAX_RINGS, math.floor(spec.edge + .5)) end
end
-- ShowGlow and PrepareGlow paint through this: Suite main's PaintPlain while
-- no icon has a shape (Icons.lua's Shape tells: Effects.Shapes).
local Paint = PaintPlain
function Effects.Shapes(any) Paint = any and PaintShaped or PaintPlain end

-- Prepare optional action feedback on its cold binding path, so the first
-- usable/cooldown event creates no frames, regions or animation groups.
function Effects.PrepareGlow(icon)
    local entry = icon.entry
    local view = entry and (entry.sampleView or C.views[entry.slot]) or EMPTY
    local style, r, g, b = GlowSpec(entry, view)
    Paint(EnsureGlow(icon), icon, K.GLOW[style], style, r, g, b, icon.w, icon.h)
end

local function ShowGlow(icon, style, r, g, b)
    local glow = EnsureGlow(icon)
    local spec = K.GLOW[style]
    local w, h = icon.w or icon:GetWidth(), icon.h or icon:GetHeight()
    Paint(glow, icon, spec, style, r, g, b, w, h)
    local anim = (spec.atlas and glow.flipAnim) or (glow.linesOn and glow.lines) or (spec.pulse and glow.pulse) or nil
    if GlowGate(icon) and anim then anim:Play() end
    glow.anim = anim
    glow:Show()
    icon.gStyle, icon.gR, icon.gG, icon.gB, icon.gW, icon.gH = style, r, g, b, w, h
end

-- Only the running animation is stopped; hiding the glow frame hides every part.
local function HideGlow(icon)
    local glow = icon.glow
    icon.gStyle = nil
    if not glow then return end
    if glow.anim then glow.anim:Stop() end
    glow.anim = nil
    glow:Hide()
end

-- Menu samples only. The simulation derives its reasons afresh on leave.
function Effects.SampleGlow(icon, style, r, g, b)
    if icon.gStyle then HideGlow(icon) end
    icon.gProc, icon.gReady, icon.gAura = nil, nil, nil
    if style then ShowGlow(icon, style, r, g, b) end
end

-- Reasons are a union: the animation starts on the first reason and stops
-- after the last one; repeated calls without an edge do nothing.
function Effects.SetGlow(icon, reason, on)
    if not icon then return end
    on = on and true or false
    if reason == "assist" then return Effects.Ants(icon, on) end
    local field = REASONS[reason]
    if not field or (icon[field] or false) == on then return end
    icon[field] = on
    local want = (icon.gProc or icon.gReady or icon.gAura or icon.gActive) and true or false
    if want == (icon.gStyle ~= nil) then return end
    if want then
        local entry = icon.entry
        local view = entry and (entry.sampleView or C.views[entry.slot]) or EMPTY
        ShowGlow(icon, GlowSpec(entry, view))
    else
        HideGlow(icon)
    end
end

-- A running glow follows style, color and size changes and its bar's
-- Pixel or Autocast lines (cold path).
local function Restyle(icon, entry, view)
    if icon.gStyle == nil then return end
    local style, r, g, b = GlowSpec(entry, view)
    if style == icon.gStyle and r == icon.gR and g == icon.gG and b == icon.gB and icon.gW == icon.w and icon.gH == icon.h
        and not (icon.glow.linesOn and Lines.Changed(icon.glow, view)) then return end
    HideGlow(icon)
    ShowGlow(icon, style, r, g, b)
end

------------------------------------------------------------------ assist ants
local function EnsureAnts(icon)
    local ants = icon.ants
    if ants then return ants end
    local spec = K.GLOW[K.ASSIST_STYLE]
    ants = S.CreateFrame("Frame", nil, EnsureGate(icon))
    ants:SetAllPoints(icon)
    ants:SetFrameLevel(icon:GetFrameLevel() + K.LEVEL.assist)
    ants:Hide()
    local tex = S.CreateTexture(ants, nil, "OVERLAY")
    tex:SetAtlas(spec.atlas)
    tex:SetPoint("CENTER", icon, "CENTER")
    ants.tex = tex
    ants.anim = K.FlipBook(tex, spec)
    icon.ants = ants
    fxIcons[icon] = true
    return ants
end

local function SizeAnts(icon)
    local w, h = icon.w or icon:GetWidth(), icon.h or icon:GetHeight()
    if icon.aW == w and icon.aH == h then return end
    local spec = K.GLOW[K.ASSIST_STYLE]
    icon.ants.tex:SetSize(w * spec.scale, h * spec.scale)
    icon.aW, icon.aH = w, h
end

function Effects.Ants(icon, on)
    on = on and true or false
    if (icon.antsOn or false) == on then return end
    if on then
        local ants = EnsureAnts(icon)
        SizeAnts(icon)
        ants:Show()
        if GlowGate(icon) then ants.anim:Play() end
    elseif icon.ants then
        icon.ants.anim:Stop()
        icon.ants:Hide()
    end
    icon.antsOn = on
end

------------------------------------------------------------------ tint
-- One vertex color from a memoized code: out of range beats usable state.
function Effects.Tint(entry)
    local icon, view = entry.icon, views[entry.slot]
    if not icon then return end
    local code = entry.outOfRange and USABLE.OUT_OF_RANGE or entry.usableCode or USABLE.USABLE
    if icon.black then code = -1 end
    local gen = view and view.behaviorGen or 0
    if icon.tint == code and icon.tintGen == gen then return end
    icon.tint, icon.tintGen = code, gen
    if code == -1 then icon.tex:SetVertexColor(0, 0, 0)
    elseif code == USABLE.OUT_OF_RANGE then
        icon.tex:SetVertexColor(view and view.rangeR or .8, view and view.rangeG or .18, view and view.rangeB or .18)
    elseif code == DEFAULT_USABLE and view and view.usableR then
        icon.tex:SetVertexColor(view.usableR, view.usableG, view.usableB)
    else
        local color = USABLE_TINT[code]
        icon.tex:SetVertexColor(color[1], color[2], color[3])
    end
end
local Tint = Effects.Tint

-- A non-charge spell has no ready feedback while cooling. Never defer a
-- tint, a visibility/glow consumer, a preview, or an unknown charge state.
local function CanWait(entry, icon, view, preview)
    local ov = entry.ov
    return entry.charges == false and not preview and icon.tint == DEFAULT_USABLE
        and icon.tintGen == (view.behaviorGen or 0) and not (ov and (ov.usableOnly or ov.actionUsableGlow))
end
function Effects.UsableShown(entry)
    local bar = entry.icon and bars[entry.slot]
    if not bar or bar.hidden == true then return false end
    if entry.usablePending == "cooling" and entry.cooling then
        local view = views[entry.slot]
        if view and not view.usable and CanWait(entry, entry.icon, view, C.state.preview) then return false end
    end
    if not entry.outOfRange then return true end
    local view, rules = views[entry.slot], entry.cooldownRules
    if not view then return false end
    if rules then return rules.readyResources end
    return K.Pick(entry.ov or EMPTY, view, "readyResources")
end

function Effects.Usable(entry, queries, shownOnly, ending)
    local slot, icon = entry.slot, entry.icon
    if shownOnly then
        local bar = bars[slot]
        if not icon or not bar or bar.hidden == true then return end
    end
    local view, rules = views[slot], entry.cooldownRules
    local id, reader, resourceRule = entry.spell, IsUsable, rules and rules.readyResources
    if not (view and rules and rules.directView == view) then
        if not view then resourceRule, reader = nil, nil
        else
            if not rules then
                resourceRule = (entry.ov or view).readyResources
                if resourceRule == nil then resourceRule = view.readyResources end
                resourceRule = resourceRule == true
            end
            local src = entry.src
            if not (view.usable or resourceRule) or src == "p" then reader = nil
            elseif src == "i" then id, reader = entry.categoryItem or entry.itemID or entry.id, IsUsableItem
            elseif entry.equipSlot or src == "e" then id = nil
            elseif (entry.spellCategory or 0) ~= 0 then id = entry.catSpell end
        end
    end
    -- Range tint wins, but resource feedback still needs a fresh answer.
    if entry.outOfRange and not resourceRule then return end
    local previous, code = entry.resourcesAvailable, DEFAULT_USABLE
    entry.resourcesAvailable = nil
    if reader then
        local tint, usable, noPower = view.usable
        if issecret(id) then usable, noPower = reader(id)
        elseif not id then
            if entry.equipSlot ~= nil or entry.src == "e" or (entry.spellCategory or 0) > 0 then entry.resourcesAvailable = true end
        elseif queries and queries.seen[id] then
            usable, noPower = queries.usable[id], queries.noPower[id]
        elseif shownOnly and icon.layShown == false and not entry.resourceMode and not C.state.preview
            and not (entry.ov and (entry.ov.usableOnly or entry.ov.actionUsableGlow)) then
            -- A capped icon catches up before layout reveals it. Always consume a same-pass answer above.
            entry.usablePending, entry.resourcesAvailable = true, previous
            return
        elseif shownOnly and not tint and entry.cooling and rules and rules.directView == view
            and CanWait(entry, icon, view, C.state.preview) then
            entry.usablePending, entry.resourcesAvailable = "cooling", previous
            return
        else
            usable, noPower = reader(id)
            if queries then
                queries.seen[id] = true
                queries.usable[id], queries.noPower[id] = usable, noPower
            end
        end
        if Scrub then usable, noPower = Scrub(usable, noPower)
        else
            if issecret(noPower) then noPower = nil end
            if tint and issecret(usable) then usable = nil end
        end
        if noPower == false then entry.resourcesAvailable = true end
        if entry.resourceMode and entry.resourceLow ~= noPower then C.Time.Resources(entry, noPower, shownOnly, ending) end
        if tint and usable == false then
            code = noPower and USABLE.NO_POWER or USABLE.UNUSABLE
        end
    end
    entry.usableCode = code
    if icon and (icon.tint ~= code or icon.tintGen ~= (view and view.behaviorGen or 0)) then Tint(entry) end
    if resourceRule and (not (queries or shownOnly) or previous ~= entry.resourcesAvailable) then Effects.RefreshReady(entry) end
    entry.usablePending = nil
end

-- DirectCount proves unique ownership for this sweep only. Always read the
-- current spell, bar and rules. Let Usable handle caps, rebinds and secrets
-- before a read, so there is never a second query for the same answer.
function Effects.DirectUsable(list)
    local preview, fallback, default = C.state.preview, Effects.Usable, DEFAULT_USABLE
    local liveBars, liveViews, scrub = bars, views, Scrub
    for i = 1, #list do
        local entry = list[i]
        if entry.hidden and not entry.resourceMode and not preview then
            entry.usablePending = true
        else
            local slot, icon = entry.slot, entry.icon
            local bar = liveBars[slot]
            if icon and bar and bar.hidden ~= true then
                local rules, id = entry.cooldownRules, entry.spell
                local view = rules and rules.directView
                if not view or view ~= liveViews[slot] or icon.layShown == false or issecret(id) or not id then
                    fallback(entry, nil, true)
                elseif entry.cooling and not view.usable and CanWait(entry, icon, view, preview) then
                    entry.usablePending = "cooling"
                elseif not entry.outOfRange or rules.readyResources then
                    local usable, noPower = IsUsable(id)
                    if scrub then usable, noPower = scrub(usable, noPower) else
                        if issecret(noPower) then noPower = nil end
                        if not view.usable or issecret(usable) then usable = nil end
                    end
                    local code, previous = default, entry.resourcesAvailable
                    if usable == false and view.usable then code = noPower and NO_POWER or UNUSABLE end
                    if noPower ~= false then entry.resourcesAvailable = nil else entry.resourcesAvailable = true end
                    if entry.resourceMode and entry.resourceLow ~= noPower then C.Time.Resources(entry, noPower, true) end
                    entry.usableCode = code
                    if icon.tint ~= code or icon.tintGen ~= (view.behaviorGen or 0) then Tint(entry) end
                    if rules.readyResources and previous ~= entry.resourcesAvailable then Effects.RefreshReady(entry) end
                    entry.usablePending = nil
                end
            end
        end
    end
end

------------------------------------------------------------------ range
local function Hold(spell)
    local count = rangeRefs[spell] or 0
    rangeRefs[spell] = count + 1
    if count == 0 then EnableRangeCheck(spell, true) end
end

local function Drop(spell)
    local count = (rangeRefs[spell] or 1) - 1
    if count > 0 then rangeRefs[spell] = count return end
    rangeRefs[spell] = nil
    EnableRangeCheck(spell, false)
end

local function Seed(entry, spell)
    local inRange = InRange(spell)
    entry.outOfRange = (Public(inRange) and inRange == false) or nil
end

-- Holds one reference on the entry's base spell (the ID Blizzard's viewer
-- checks) while wanted; there is no initial range event, so it seeds once.
function Effects.EnableRange(entry, on)
    local want
    if on and entry.hasRange and entry.src ~= "p" then want = entry.base or entry.spell end
    local held = entry.rangeSpell
    if held == want then return end
    if held then
        Drop(held)
        entry.rangeSpell, entry.outOfRange, ranged[entry] = nil, nil, nil
    end
    if want then
        Hold(want)
        entry.rangeSpell, ranged[entry] = want, true
        Seed(entry, want)
    end
    Tint(entry)
end

-- SPELL_RANGE_CHECK_UPDATE: pass nil when checksRange is false.
function Effects.Range(entry, inRange)
    if not entry.rangeSpell then return end
    local out = (Public(inRange) and inRange == false) or nil
    if entry.outOfRange == out then return end
    local wasOut = entry.outOfRange
    entry.outOfRange = out
    if wasOut and not out then Effects.Usable(entry) else Tint(entry) end
end

-- Target changes: re-read the held check without touching references.
function Effects.ReadRange(entry)
    local spell = entry.rangeSpell
    if not spell then return end
    local before = entry.outOfRange
    Seed(entry, spell)
    if before ~= entry.outOfRange then
        if before and not entry.outOfRange then Effects.Usable(entry) else Tint(entry) end
    end
end

------------------------------------------------------------------ reasons
local function ProcWanted(entry, view)
    if not entry.procOn then return false end
    local rules = entry.cooldownRules
    if rules then return rules.procGlow end
    return K.Pick(entry.ov or EMPTY, view, "procGlow")
end

-- Preview.Glows supplies its own cooling and full-charge states.
local function ReadyRule(ov, view, cooling, full)
    return (not cooling and K.Pick(ov, view, "readyGlow")) or (full == true and K.Pick(ov, view, "fullChargeGlow"))
end
Effects.ReadyRule = ReadyRule

function Effects.CategorySource(entry, spell, item)
    local changed = entry.catSpell ~= spell
    entry.catSpell, entry.catItem = spell, item
    if changed and entry.icon and entry.cooldownRules and entry.cooldownRules.readyResources then Effects.Usable(entry) end
end
local function ReadyWanted(entry, view)
    if entry.hidden then return false end
    if entry.mainCooling and entry.ov.coolingGlow then return true end
    local rules = entry.cooldownRules
    local ready, needsResources
    if rules then
        ready = (not entry.cooling and rules.readyGlow) or (entry.fullyCharged == true and rules.fullChargeGlow)
        needsResources = rules.readyResources
    else
        local ov = entry.ov or EMPTY
        ready = ReadyRule(ov, view, entry.cooling, entry.fullyCharged)
        needsResources = ready and K.Pick(ov, view, "readyResources")
    end
    if not ready or (needsResources and entry.resourcesAvailable ~= true) then return false end
    local state = C.state
    if state.readyGlowCombat and not state.inCombat and not state.preview then return false end
    return true
end

------------------------------------------------------------------ show conditions
-- Gate changes relayout the bar and restore any tint deferred while hidden.
local function Regate(entry, resourcesChanged, queries)
    local ov, icon = entry.ov or EMPTY, entry.icon
    local gated = entry.formHidden == true or (ov.usableOnly == true and entry.unusable == true) or (ov.procOnly == true and entry.procOn ~= true)
    if entry.gated == gated and not resourcesChanged then return end
    entry.gated = gated
    if not (icon and (icon.gate or resourcesChanged)) then return end
    local ready = not entry.cooling and (not entry.resourceMode or entry.resourcesAvailable)
    local hidden = (not C.state.preview and ((icon.hideReady and ready) or (icon.hideCooling and entry.mainCooling) or entry.empty or gated)) and true or false
    if (entry.hidden == true) == hidden then return end
    entry.hidden = hidden
    C.Layout.Request(entry.slot)
    if entry.usablePending and not hidden and not resourcesChanged then Effects.Usable(entry, queries, true) end
    Effects.RefreshReady(entry)
end
Effects.Regate = Regate
-- One usability answer for the gate, also while the icon is hidden (it is
-- what shows it again), also while its bar is hidden: from the flush's
-- maps (queries: the usable sweep's spells and items) or, outside the
-- sweep, the client. A secret answer shows the icon.
function Effects.GateUsable(entry, queries)
    if not entry.icon then return end
    if queries then queries.used = true end
    local id, reader
    if entry.src == "i" then
        id, reader, queries = entry.categoryItem or entry.itemID or entry.id, IsUsableItem, queries and queries.items
    else
        local category = entry.spellCategory
        if category and category ~= 0 then id = entry.catSpell else id = entry.spell end
        reader, queries = IsUsable, queries and queries.spells
    end
    local usable
    if issecret(id) then usable = reader(id)
    elseif not id then return
    elseif queries then
        if not queries.seen[id] then
            local noPower
            usable, noPower = reader(id)
            queries.seen[id], queries.usable[id], queries.noPower[id] = true, usable, noPower
        end
        usable = queries.usable[id]
    else
        usable = reader(id)
    end
    entry.unusable = (not issecret(usable) and usable == false) or nil
    Regate(entry, nil, queries)
end

local function SeedProc(entry, spell)
    local shown = IsOverlayed(spell)
    entry.procOn = (Public(shown) and shown) and true or false
end
-- The first answers of an entry's show conditions, or letting go of them (cold):
-- Time's curves ask when its choices or bar behavior changed, Update when its spell did.
function Effects.SeedGate(entry, queries)
    local ov, spell = entry.ov or EMPTY, entry.spell
    if ov.procOnly and spell then SeedProc(entry, spell) end
    if ov.usableOnly then return Effects.GateUsable(entry, queries) end
    Regate(entry)
end

-- A simulated icon (icon.simFx, Preview.lua) keeps the simulation's glows.
function Effects.Proc(entry, on)
    entry.procOn = on and true or false
    if entry.ov.procOnly then Regate(entry) end
    local icon = entry.icon
    if not icon or icon.simFx then return end
    local view = C.views[entry.slot]
    Effects.SetGlow(icon, "proc", view and ProcWanted(entry, view) or false)
end

-- Rebinds and show catch-up share the same synchronous query domain.
local function SeedUsable(entry, queries, ending)
    if queries then
        queries.used = true
        queries = entry.src == "i" and queries.items or queries.spells
    end
    Effects.Usable(entry, queries, nil, ending)
end
Effects.SeedUsable = SeedUsable
-- Changed icon, spell, choices or bar behavior: bind proc, range and usable state.
local function Bind(entry, icon, view, queries)
    icon.fxEntry, icon.fxOv, icon.fxGen, icon.fxSpell = entry, entry.ov, view.behaviorGen, entry.spell
    if entry.src == "p" then return end
    local spell = entry.spell
    if spell then SeedProc(entry, spell) end
    -- Entries bound after the last suggestion change still match it.
    local assist = assistSpell
    entry.assistOn = assist ~= nil and (spell == assist or entry.base == assist or entry.override == assist)
    if entry.rangeSpell or view.range then Effects.EnableRange(entry, view.range == true and not view.numbers) end
    if view.numbers and entry.cooldownRules and not entry.cooldownRules.readyResources then
        entry.usablePending, entry.usableCode = nil, nil
        return
    end
    return SeedUsable(entry, queries)
end

-- Re-derives every effect of one entry from its flags and its bar.
function Effects.Update(entry, queries)
    local icon = entry.icon
    if not icon then return end
    local view = C.views[entry.slot]
    if not view then return end
    if icon.fxEntry ~= entry or icon.fxOv ~= entry.ov or icon.fxGen ~= view.behaviorGen or icon.fxSpell ~= entry.spell then
        local respelled = icon.gate and icon.fxEntry == entry and icon.fxSpell ~= entry.spell
        Bind(entry, icon, view, queries)
        if respelled then Effects.SeedGate(entry, queries) end
    elseif entry.usablePending and (not entry.hidden or C.state.preview) then
        SeedUsable(entry, queries)
    end
    if icon.simFx then
        C.Preview.Glows(entry)
    else
        Effects.SetGlow(icon, "proc", ProcWanted(entry, view))
        Effects.SetGlow(icon, "ready", ReadyWanted(entry, view))
    end
    Effects.Ants(icon, entry.assistOn == true and view.assist == true)
    Restyle(icon, entry, view)
    Tint(entry)
end

------------------------------------------------------------------ assisted combat
local function AssistEntry(entry, spell)
    local on = spell ~= nil and (entry.spell == spell or entry.base == spell or entry.override == spell)
    if (entry.assistOn or false) == on then return end
    entry.assistOn = on
    local icon = entry.icon
    if not icon then return end
    local view = C.views[entry.slot]
    Effects.Ants(icon, on and view ~= nil and view.assist == true)
end

local function Walk(list, fn, arg)
    if list then
        for i = 1, #list do fn(list[i], arg) end
        return
    end
    for _, plan in pairs(C.plans) do
        if plan.kind == KIND.COOLDOWN then
            local entries = plan.entries
            for i = 1, #entries do fn(entries[i], arg) end
        end
    end
end

-- Paints only on a suggestion change.
function Effects.Assist(spell)
    if spell ~= nil and not (Public(spell) and type(spell) == "number") then spell = nil end
    if spell == assistSpell then return end
    assistSpell = spell
    Effects.Recommendation()
    Walk(C.Index.assist, AssistEntry, spell)
end

------------------------------------------------------------------ combat and release
local function ReadyEntry(entry)
    local icon = entry.icon
    local view = icon and C.views[entry.slot]
    if view and not icon.simFx then Effects.SetGlow(icon, "ready", ReadyWanted(entry, view)) end
end
Effects.RefreshReady = ReadyEntry

-- Ready glows gated to combat flip here; everything else is untouched.
-- Only entries that want a ready glow (Index.ready) are walked; on a combat
-- edge (edge set) only while those glows wait for combat.
function Effects.CombatChanged(edge)
    if not edge or C.state.allGlowsCombat then
        for icon in pairs(fxIcons) do if icon.gStyle or icon.antsOn then GlowGate(icon) end end
        C.MissingGlowGate() -- missing buffs' glows (AuraPlaceholders.lua)
    end
    if edge and not C.state.readyGlowCombat then return end
    Walk(C.Index.ready, ReadyEntry)
end

-- Size changes from the icon style pass.
function Effects.Refit(icon)
    local entry = icon.entry
    local view = entry and (entry.sampleView or C.views[entry.slot]) or EMPTY
    Restyle(icon, entry, view)
    if view.kickMark and icon.kickGlow then C.KickMark.Style(entry, view) end
    if icon.antsOn then SizeAnts(icon) end
end

-- A glow only a shape made (the icon never showed one: icon.gW, which
-- ShowGlow sets) is parked when the shape goes, with its gate unless assist
-- ants share it, so no glow path or combat edge visits it, as on Suite main;
-- a new shape takes it back.
local function ParkGlow(icon, glow)
    glow:Hide()
    icon.glow, icon.parkedGlow = nil, glow
    if icon.ants then return end
    fxIcons[icon] = nil
    icon.effectGate, icon.parkedGate, icon.effectsAllowed = nil, icon.effectGate, nil
end
local function UnparkGlow(icon)
    local glow, gate = icon.parkedGlow, icon.effectGate
    icon.parkedGlow = nil
    if gate then glow:SetParent(gate) else icon.effectGate = icon.parkedGate end
    icon.parkedGate = nil
    glow:SetFrameLevel(icon:GetFrameLevel() + K.LEVEL.glow)
    icon.glow, fxIcons[icon] = glow, true
end

-- Independent owned layers leave the shared combat walk while parked.
function Effects.ParkOwnedGlow(icon)
    if not icon.glow then return end
    HideGlow(icon)
    ParkGlow(icon, icon.glow)
end
function Effects.ResumeOwnedGlow(icon) if icon.parkedGlow then UnparkGlow(icon) end end

-- Refresh shape-dependent memos and prepare hidden glows before combat.
function Effects.Reshaped(icon, view)
    local glow = icon.glow
    if glow then
        glow.pStyle, glow.rStyle = nil, nil
        if glow.ringsOn and not icon.shape then
            glow.ringsOn = false
            K.PlaceRings(glow.rings, glow, icon.tex, nil, 0)
        end
        if not icon.shape and icon.gW == nil and icon.gStyle == nil then return ParkGlow(icon, glow) end
    elseif icon.shape and icon.parkedGlow then
        UnparkGlow(icon)
    end
    local style, r, g, b = GlowSpec(icon.entry, view)
    if icon.gStyle ~= nil then
        HideGlow(icon)
        ShowGlow(icon, style, r, g, b)
    elseif icon.shape or icon.glow then
        Paint(EnsureGlow(icon), icon, K.GLOW[style], style, r, g, b, icon.w, icon.h)
    end
    -- Every edge glow style's rings exist now (also while the alert style is
    -- chosen), so a glow setting edited later and shown first in combat
    -- places its rings without making any.
    if icon.shape then
        glow = icon.glow
        glow.rings = glow.rings or {}
        K.EnsureRings(glow.rings, glow, MAX_RINGS)
    end
end
-- Stops every visual on a recycled icon; the next Update re-seeds.
function Effects.ResetIcon(icon)
    if icon.kickGlow then C.KickMark.Recycled(icon) end
    if icon.pressPulse then icon.pressPulse:Stop() end
    icon.gProc, icon.gReady, icon.gAura, icon.gActive, icon.simFx = nil, nil, nil, nil, nil
    HideGlow(icon)
    Effects.Ants(icon, false)
    icon.fxEntry = nil
end
-- The entry left every bar: drop its range reference and assist state.
function Effects.Detach(entry)
    Effects.EnableRange(entry, false)
    entry.assistOn = nil
end
local function ClearAssist(entry) entry.assistOn = nil end

function Effects.ReleaseAll()
    for entry in pairs(ranged) do
        local spell = entry.rangeSpell
        entry.rangeSpell, entry.outOfRange, ranged[entry] = nil, nil, nil
        if spell then Drop(spell) end
    end
    for icon in pairs(fxIcons) do Effects.ResetIcon(icon) end
    Walk(nil, ClearAssist)
    assistSpell = nil
    Effects.ReleaseRecommendation()
end
-- Diagnostics: range references currently held.
function C.Diagnostics.RangeReferences()
    local total = 0
    for _, count in pairs(rangeRefs) do total = total + count end
    return total
end
