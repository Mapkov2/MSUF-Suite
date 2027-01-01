local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Edit Mode and Options show all bars and include absent spells and samples.
-- Options also draws a standalone bar and can simulate casts while open and
-- out of combat, using only synthetic duration objects and one shared ticker.
local Preview = { mode = nil, sim = false }
C.Preview = Preview
local EMPTY = C.EMPTY
local pairs, type, floor, max, min = pairs, type, math.floor, math.max, math.min
local wipe = table.wipe
local K = C.Const
local QUESTION = K.QUESTION_ICON
local KIND = K.KIND
-- The loop: one step a second, a cast per icon every ten seconds, casts
-- three seconds apart in bar order, six-second cooldowns, recharges and
-- buffs, and a spell alert three seconds before its cast.
local SIM_STEP, SIM_LOOP, SIM_GAP, SIM_LENGTH, PROC_LEAD = 1, 10, 3, 6, 3
-- A held "On cooldown" sample: a 30 s cooldown, each icon at another point of it.
local HOLD_LENGTH = 30
Preview.HOLD_LENGTH = HOLD_LENGTH

------------------------------------------------------------------ sample icons
-- The first class spells of each family in Blizzard's order, unlearned ones
-- included; a neutral empty slot when the catalog has none.
local samples = { {}, {} }
local function Samples()
    local catalog = C.Catalog
    local order, records = catalog.order, catalog.records
    local a, b = samples[1], samples[2]
    wipe(a)
    wipe(b)
    for i = 1, #order do
        local rec = records[order[i]]
        local list = rec and samples[rec.family]
        if list and #list < 3 then
            local tex = catalog.RecordTexture(rec)
            if tex and tex ~= QUESTION then list[#list + 1] = tex end
        end
        if #a >= 3 and #b >= 3 then break end
    end
end
local function Sample(family, n)
    local list = samples[family]
    return list and list[n] or "Interface\\Buttons\\UI-Quickslot2"
end

-- Resolve rebuilds placeholders with the question mark; this runs after
-- every resolve while a preview is on.
function Preview.Decorate()
    if not Preview.mode then return end
    local filled = false
    for _, plan in pairs(C.plans) do
        local entries = plan.entries
        for i = 1, #entries do
            local entry = entries[i]
            if entry.src == "p" then
                if not filled then
                    Samples()
                    filled = true
                end
                -- An Empty space of the player's list is no sample: the neutral slot.
                entry.texture = Sample(not entry.blank and entry.family, entry.id)
            end
        end
    end
end

------------------------------------------------------------------ mode
-- Returns true when the preview turned on or off (the controller then marks
-- resolve, cooldowns, effects, layout and visibility).
function Preview.SetMode(mode)
    if mode ~= "edit" and mode ~= "options" then mode = nil end
    if Preview.mode == mode then return false end
    local was = Preview.mode ~= nil
    Preview.mode = mode
    local on = mode ~= nil
    if not on or mode == "edit" and not Preview.editor then Preview.Simulate(false) end
    if not on then Preview.HideLabels() end
    C.state.preview = on
    if was == on then return false end
    C.Auras.SetPreview(on)
    -- Remove empty live samples at once, even before the deferred rebuild.
    if not on then
        for slot, plan in pairs(C.plans) do
            local first = plan.entries[1]
            if first and first.src == "p" and not first.blank then C.Layout.Hide(slot) end
        end
    end
    return true
end

------------------------------------------------------------------ simulation
-- Simulated casts follow each spell's cooldown, recharge, text and glow
-- settings. Every icon whose Spell alert glow is on plays the alert.
-- Compact aura samples show only active buffs and keep the remaining icons
-- together as effects expire. All simulated effects are silent.
local durations = setmetatable({}, { __mode = "k" })
local touched = {}   -- entry -> true while simulated
local canvases = {}  -- canvas holders by parent
local tick = 0
-- Timer-bar charge segments of a canvas icon at rest.
local SAMPLE_CHARGES = { maxCharges = 3, currentCharges = 2, isActive = false }
-- The stack count a canvas icon draws when nothing else sets one (Time.SimulateCount),
-- so the Stacks part always has a number to drag.
local SAMPLE_STACKS = 3

local function Duration(icon)
    local d = durations[icon]
    if d == nil then
        d = C_DurationUtil.CreateDuration()
        durations[icon] = d
    end
    return d
end

-- The real maximum of a charge spell (NeverSecret, tested anyway); nil for
-- every other entry. A canvas sample reads the entry it draws (sample.real).
local function MaxCharges(entry)
    local real = entry.real or entry
    local spell = real.charges and real.spell
    if not spell then return nil end
    local info = C_Spell.GetSpellCharges(spell)
    local maximum = not NS.IsSecret(info) and info and info.maxCharges
    if NS.IsSecret(maximum) or type(maximum) ~= "number" or maximum < 2 then return nil end
    return maximum
end

-- The count a stack rule waits for (one it accepts); nil while it is off.
local function StackGoal(n, op)
    local lo, hi = C.AuraGlows.StackRange(n, op)
    return hi or lo
end
-- A simulated buff at its sample count shows its icon swap's icon while
-- that rule holds; the icon it covers returns when the buff ends (Ready,
-- Unsim) and follows a repaint meanwhile (simBase).
local function Swap(icon, ov, count)
    local tex = count and C.AuraGlows.SwapIcon(ov, count) or nil
    if tex == icon.simSwap then return end
    if not icon.simSwap then icon.simBase = icon.lastTex end
    icon.simSwap = tex
    C.Icons.SetTexture(icon, tex or icon.simBase)
end

-- The glows of a simulated icon: its sample state through its choices.
function Preview.Glows(entry)
    local icon = entry.icon
    local view = icon and (entry.sampleView or C.views[entry.slot])
    if not view or icon.pvGlow or entry.blank then return end
    local ov, fx = entry.ov or EMPTY, C.Effects
    if K.AURA_KINDS[view.kind] then
        fx.SetGlow(icon, "aura", icon.simActive == true and (K.Pick(ov, view, "auraGlow") or StackGoal(ov.stackGlow, ov.stackGlowOp) ~= nil))
        return
    end
    fx.SetGlow(icon, "proc", icon.simProc == true and K.Pick(ov, view, "procGlow"))
    if icon.blackMode or icon.black then
        icon.black = icon.blackMode and icon.simCooling and (icon.pvHold ~= "recharge" or not K.Pick(ov, view, "blackNoCharges"))
        fx.Tint(entry)
    end
    if icon.simCooling and (ov.hideCooling or view.hideNoCharges and icon.simMax and icon.pvHold ~= "recharge") then
        icon:SetAlpha(.18)
        icon.fbAlpha = nil
    end
    fx.SetGlow(icon, "ready", ov.coolingGlow and icon.simCooling or fx.ReadyRule(ov, view, icon.simCooling, icon.simFull))
end

-- An icon joins ready: every charge back, no alert, its live state held off.
-- An entry without charges draws no charge segments (a canvas sample has them).
local function Claim(entry, aura)
    local icon = entry.icon
    touched[entry] = true
    icon.simFx, icon.simReal, icon.simSlot = true, entry.real, entry.slot
    icon.simCooling, icon.simProc, icon.simActive = false, false, false
    icon.simMax = not aura and MaxCharges(entry) or nil
    icon.simFull = icon.simMax and true or nil
    C.Time.Simulate(entry, false)
    if icon.simMax then
        C.Time.SimulateCharges(entry, icon.simMax, icon.simMax, nil)
    else
        C.TrackingBars.Charges(icon, nil)
    end
    Preview.Glows(entry)
end

-- A cast: a cooldown starts, a charge is spent, or a buff goes up. ago: a held
-- sample (PreviewStates.lua) whose longer cooldown (length) started that long ago;
-- shown for a changed setting, a charge spell is out of charges: only then does it act.
local function Cast(entry, aura, ago, length)
    local icon = entry.icon
    local d = Duration(icon)
    if not d then return end
    d:SetTimeFromStart(GetTime() - (ago or 0), ago and (length or HOLD_LENGTH) or SIM_LENGTH)
    icon.simProc = false
    if aura then
        icon.simActive = true
        C.Time.Simulate(entry, d)
        local ov = entry.ov or EMPTY
        local count = Preview.StackCount(ov, entry.pvSetting)
        C.Time.SimulateCount(entry, count)
        Swap(icon, ov, count)
    else
        local maximum = MaxCharges(entry)
        icon.simMax = maximum
        local view = entry.sampleView or C.views[entry.slot]
        if maximum and not (entry.pvSetting or icon.blackMode or entry.ov.coolingGlow or entry.ov.hideCooling or view and view.hideNoCharges) then
            icon.simFull = false
            C.Time.SimulateCharges(entry, maximum - 1, maximum, d)
        else
            icon.simCooling, icon.simFull = true, nil
            C.Time.Simulate(entry, d)
            if maximum then C.Time.SimulateCharges(entry, 0, maximum, d) end
        end
        if entry.canvas and (entry.ov.activeSeconds or 0) > 0 then C.DisplayRules.AfterCast(entry) end
    end
    Preview.Glows(entry)
end

-- The cooldown, recharge or buff ran out. The main swipe ends on its own,
-- so Flash when ready still plays.
local function Ready(entry, aura)
    local icon = entry.icon
    if aura then
        icon.simActive = false
        C.Time.SimulateCount(entry, nil)
        Swap(icon, EMPTY, nil)
    elseif icon.simMax then
        icon.simCooling, icon.simFull = false, true
        C.Time.SimulateCharges(entry, icon.simMax, icon.simMax, nil)
    else
        icon.simCooling = false
    end
    Preview.Glows(entry)
end

-- Live icons return to their real state (Effects re-derives the glows);
-- canvas icons to rest with their sample charges.
local function Unsim(entry)
    local icon = entry.icon
    if not icon or not icon.simFx then return end
    icon.simFx, icon.simReal, icon.simSlot, icon.simMax = nil, nil, nil, nil
    if entry.canvas then
        Preview.ClearState(entry)
        if icon.afterCast then C.DisplayRules.Clear(icon) end
        if icon.hideStock then C.DisplayRules.StockSample(entry, true) end
    end
    if icon.gActive then C.Effects.SetGlow(icon, "active", false) end
    icon.simCooling, icon.simProc, icon.simActive, icon.simFull = nil, nil, nil, nil
    local fx = C.Effects
    if icon.black or entry.canvas and entry.outOfRange then
        icon.black = nil
        if entry.canvas then entry.outOfRange = nil end
        fx.Tint(entry)
    end
    fx.SetGlow(icon, "proc", false)
    fx.SetGlow(icon, "ready", false)
    fx.SetGlow(icon, "aura", false)
    Swap(icon, EMPTY, nil)
    C.Time.Simulate(entry, nil)
    if entry.src ~= "p" then
        fx.Update(entry)
    elseif entry.canvas then
        C.TrackingBars.Charges(icon, SAMPLE_CHARGES)
    end
end
-- The held states (PreviewStates.lua) are built from the same steps.
Preview.canvases, Preview.touched, Preview.Duration, Preview.MaxCharges = canvases, touched, Duration, MaxCharges
Preview.StackGoal, Preview.Claim, Preview.Cast, Preview.Unsim = StackGoal, Claim, Cast, Unsim

-- Where the loop stands for the icon at bar place n.
local function Visit(entry, n, aura)
    local phase = (tick - (n - 1) * SIM_GAP) % SIM_LOOP
    if phase == 0 then
        Cast(entry, aura)
    elseif phase == SIM_LENGTH then
        Ready(entry, aura)
    elseif phase == SIM_LOOP - PROC_LEAD and not aura then
        -- Glows lights it only where the Spell alert glow is on.
        entry.icon.simProc = true
        Preview.Glows(entry)
    end
end

-- Canvas samples join on a repaint, which only refreshes their glows (a
-- slider tick restarts nothing); a sample that now draws another spell or
-- bar starts over. The loop step (step set) moves them.
local Reflow, RestoreReflow
local function Canvas(holder, step)
    local kind = holder.kind
    if kind == KIND.AURA_BAR then return C.AuraButtons.SampleRows(holder, nil, tick) end
    local aura = kind == KIND.AURA_ICON
    local fakes = holder.fakes
    for i = 1, holder.count do
        local fake = fakes[i]
        local icon = fake.icon
        if icon.simFx and (icon.simReal ~= fake.real or icon.simSlot ~= fake.slot) then Unsim(fake) end
        if not icon.simFx then
            Claim(fake, aura)
        elseif not step then
            Preview.Glows(fake)
        end
        if step and not fake.blank then Visit(fake, i, aura) end
    end
    if holder.reflowing then Reflow(holder, step) end
end

local function StopAll()
    for entry in pairs(touched) do
        touched[entry] = nil
        Unsim(entry)
    end
    for _, holder in pairs(canvases) do
        if holder.shown and holder.kind == KIND.AURA_BAR then C.AuraButtons.SampleRows(holder) end
        RestoreReflow(holder)
    end
end

-- One step of the loop over the live cooldown bars and the shown canvases.
local function Step()
    for _, plan in pairs(C.plans) do
        if plan.kind == KIND.COOLDOWN then
            local entries, n = plan.entries, 0
            for i = 1, #entries do
                local entry = entries[i]
                local icon = entry.icon
                if icon and not entry.blank then
                    n = n + 1
                    if not icon.simFx then Claim(entry, false) end
                    Visit(entry, n, false)
                end
            end
        end
    end
    for _, holder in pairs(canvases) do
        if holder.shown then Canvas(holder, true) end
    end
    tick = (tick + 1) % SIM_LOOP
end

-- The preview kit's host owns the one ticker. It is open while the options
-- page runs the preview, so no timer exists with the page closed.
local host
local function Host()
    host = host or NS.PreviewKit.NewHost(nil, { animate = Step, interval = SIM_STEP })
    return host
end

-- Starts the loop over: every icon ready, the first casts at once.
local function Restart()
    StopAll()
    if not Preview.sim then return end
    tick = 0
    Step()
end
Preview.Restart = Restart

function Preview.Simulate(on)
    on = on == true
    local options = Preview.mode == "options" or Preview.mode == "edit" and Preview.editor ~= nil
    if on and (not options or NS.IsCombatLocked() or not C.M.active) then on = false end
    if on == Preview.sim then return on end
    Preview.sim = on
    if on then
        Host():Activate():SetAnimate(true)
        Restart()
    else
        Host():Deactivate()
        StopAll()
    end
    return on
end

------------------------------------------------------------------ options canvas
-- Reuse one holder per parent for icons or rows in Layout.Offsets order.
-- Options positions mouse buttons using count, kind, items, keys (false
-- for samples) and dim (unlearned or sample). Keys keep the place owner.
local keyScratch, describe = {}, {}

local function Holder(parent)
    local holder = canvases[parent]
    if not holder then
        holder = S.CreateFrame("Frame", nil, parent)
        holder.icons, holder.rows, holder.fakes, holder.out, holder.look = {}, {}, {}, {}, { gen = 0 }
        holder.keys, holder.dim, holder.textures, holder.names = {}, {}, {}, {}
        holder.items = holder.icons
        holder.count, holder.shown, holder.contentRevision = 0, false, 0
        holder.menuSample = true -- its buff rows are not on MSUF's layer scale (AuraButtons.Sample)
        canvases[parent] = holder
    end
    return holder
end

-- What a bar's content depends on besides its own slot and kind: which bars
-- are on and their kinds (claims), by slot index.
local WEIGHT = {}
for i = 1, 16 do WEIGHT[i] = 8 ^ (i - 1) end
local function Bars()
    local sig = 0
    for _, view in pairs(C.views) do
        local weight = view.index and WEIGHT[view.index]
        if weight then sig = sig + ((view.on and 4 or 0) + (view.kind or 0)) * weight end
    end
    return sig
end
-- Resolving a bar's keys is the costly part of a repaint: it runs again only
-- when the catalog, the entries, the spec, the lists, the spell choices,
-- the preview mode or the bars moved (every settings tick repaints).
local function SameContent(holder, slot, kind)
    local catalog, state = C.Catalog, C.state
    local gen, entries = catalog and catalog.generation or 0, state.entryGen or 0
    local spec, bars, preview = state.specID or 0, Bars(), state.preview == true
    local same = holder.cSlot == slot and holder.cKind == kind and holder.cGen == gen and holder.cEntries == entries
        and holder.cSpec == spec and holder.cBars == bars and holder.cPreview == preview and holder.cLists == C.lists
        and holder.cSpells == C.spells
    holder.cSlot, holder.cKind, holder.cGen, holder.cEntries = slot, kind, gen, entries
    holder.cSpec, holder.cBars, holder.cPreview, holder.cLists, holder.cSpells = spec, bars, preview, C.lists, C.spells
    return same
end

-- Textures and names of what the bar holds now (or would hold when off);
-- unlearned spells included, sample icons for an empty bar.
local function Content(slot, kind, holder)
    local keys
    keys, holder.hosts, holder.placeStyles = C.Resolve.PlaceKeys(slot, keyScratch)
    -- The choices in effect for this specialization, as the live bars read them.
    local spells = C.Choices()
    local itemKeys, dim, textures, names = holder.keys, holder.dim, holder.textures, holder.names
    local n = 0
    for i = 1, #keys do
        local key = keys[i]
        local entry = C.entries[key]
        local tex, name, known
        if entry and entry.src ~= "p" then
            tex, name, known = entry.texture, entry.name, entry.known
        else
            local d = C.Resolve.Describe(key, describe)
            if d then tex, name, known = d.texture, d.name, d.known end
        end
        local ov = spells[key]
        if type(ov) == "table" and ov.icon then tex = ov.icon end
        local source = holder.placeStyles and holder.placeStyles[key]
        if source then ov = spells[source.key] end
        if type(ov) == "table" and ov.barText and ov.barText ~= "" then name = ov.barText end
        n = n + 1
        textures[n], names[n] = tex or QUESTION, name or ""
        itemKeys[n], dim[n] = key, known == false
    end
    if n == 0 then
        Samples()
        local family = kind == KIND.COOLDOWN and 1 or 2
        for i = 1, 3 do textures[i], names[i], itemKeys[i], dim[i] = Sample(family, i), "", false, true end
        n = 3
    end
    for i = #textures, n + 1, -1 do textures[i], names[i] = nil, nil end
    for i = #itemKeys, n + 1, -1 do itemKeys[i], dim[i] = nil, nil end
    return n
end

-- Canvas writes are memoized like the live bars: a repaint of an unchanged
-- bar (every settings tick repaints the page) makes no widget calls. The
-- shown state uses the layout's memo (Layout.Shown).
local Shown = C.Layout.Shown
local function Place(region, parent, x, y)
    if region.pvX == x and region.pvY == y then return end
    region.pvX, region.pvY = x, y
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
end
local function HideFrom(list, first)
    for i = first, #list do Shown(list[i], false) end
end

local function FinishSlide(group)
    local holder = group.holder
    if not holder then return end
    group.holder = nil
    Place(group.icon, holder, group.x, group.y)
end
local function StopSlide(icon)
    local group = icon.pvSlide
    if not group or not group.holder then return end
    group:Stop()
    FinishSlide(group)
end
local function Slide(icon, holder, x, y)
    local group = icon.pvSlide
    if not group then
        group = icon:CreateAnimationGroup()
        icon.pvSlide = group
        group.icon = icon
        group.translation = group:CreateAnimation("Translation")
        group.translation:SetDuration(.18)
        group.translation:SetSmoothing("OUT")
        group:SetScript("OnFinished", FinishSlide)
    end
    group.holder, group.x, group.y = holder, x, y
    group.translation:SetOffset(x - icon.pvX, y - icon.pvY)
    group:Play()
end

local function MoveSample(icon, holder, x, y, animate)
    local slide = icon.pvSlide
    if slide and slide.holder then
        if slide.x == x and slide.y == y then return end
        StopSlide(icon)
    end
    if icon.pvX == x and icon.pvY == y then return end
    if animate and icon.layShown and icon.pvX and icon.pvY then
        Slide(icon, holder, x, y)
    else
        Place(icon, holder, x, y)
    end
end

local function StopExit(icon)
    local exit = icon.pvExit
    if exit and exit.pending then
        exit.pending = nil
        exit:Stop()
    end
end

local function FinishExit(exit)
    if not exit.pending then return end
    exit.pending = nil
    Shown(exit.icon, false)
end

local function LeaveSample(icon, animate, reducedMotion)
    local exit = icon.pvExit
    if exit and exit.pending then
        if not reducedMotion then return end
        StopExit(icon)
    end
    if not animate then
        Shown(icon, false)
        return
    end
    if not exit then
        exit = C.Icons.NewIconFade(icon, 1, 0)
        icon.pvExit, exit.icon = exit, icon
        exit:SetScript("OnFinished", FinishExit)
    end
    exit.pending = true
    exit:Play()
end
RestoreReflow = function(holder)
    if not holder.reflowing and not holder.compacted then return end
    holder.reflowing, holder.compacted, holder.allHidden = false, nil, nil
    for i = 1, holder.count do
        local icon = holder.icons[i]
        StopSlide(icon)
        StopExit(icon)
        Place(icon, holder, holder.out[2 * i - 1], holder.out[2 * i])
        Shown(icon, true)
    end
end

-- Only the synthetic canvas moves. Its full footprint keeps the editor steady.
Reflow = function(holder, animate)
    if holder.kind == KIND.COOLDOWN then return Preview.CombatLayout(holder, Place) end
    local icons, view, count = holder.icons, holder.layoutView, 0
    for i = 1, holder.count do
        if icons[i].simActive or icons[i].pvGlow then count = count + 1 end
    end
    holder.reflowOut = holder.reflowOut or {}
    local out = holder.reflowOut
    local width, height = C.Layout.Offsets(view, count, out)
    local x, y = Preview.GridOffset(holder, view, width, height)
    local reduced = NS.HostBridge and NS.HostBridge.MenuReducedMotion
    local reduceMotion = reduced and reduced()
    animate = animate and not reduceMotion
    local index = 0
    for i = 1, holder.count do
        local icon = icons[i]
        if icon.simActive or icon.pvGlow then
            StopExit(icon)
            index = index + 2
            MoveSample(icon, holder, x + out[index - 1], y + out[index], animate)
            Shown(icon, true)
        elseif icon.layShown then
            StopSlide(icon)
            LeaveSample(icon, animate, reduceMotion)
        end
    end
end

function Preview.FocusGlow(parent, slot, key, style)
    Preview.SetGlowFocus(canvases[parent], slot, key, style, Reflow)
end

local function Choice(holder, i, choices)
    local key, tex, name = holder.keys[i], holder.textures[i], holder.names[i]
    local trial, source = holder.spellPreview, holder.placeStyles and holder.placeStyles[key]
    if source then return Preview.PlaceChoice(source, holder, key, choices, tex, name) end
    local ov = trial and trial.key == key and trial.fields or choices[key]
    return key, type(ov) == "table" and ov or EMPTY, tex, name
end
local function Icons(holder, view, count, slot)
    local icons, fakes, out = holder.icons, holder.fakes, holder.out
    local choices = holder.editor and holder.editor.choices or C.Choices()
    for i = 1, count do
        local icon = icons[i]
        if not icon then
            icon = C.Icons.CreateStandalone(holder)
            icons[i] = icon
            -- A plain sample entry lets the glow and time layers find the bar.
            fakes[i] = { key = "preview", src = "p", id = i, family = 1, ov = EMPTY, icon = icon, canvas = true, sampleCount = SAMPLE_STACKS }
            icon.entry = fakes[i]
        end
        local fake = fakes[i]
        local key, ov, tex, name = Choice(holder, i, choices)
        if fake.sampleKey ~= key then
            if icon.simFx then Unsim(fake) end
            fake.sampleKey, icon.esEntry = key, nil
            fake.itemID = key and key:sub(1, 1) == "i" and select(2, C.EntryFill.Parse(key)) or nil
        end
        local row = holder.editorRows and holder.editorRows[i]
        fake.spellCategory = row and row.spellCategory or nil
        -- Consecutive trials can have the same generation and different settings.
        if fake.sampleView ~= view then icon.esEntry = nil end
        fake.sampleView, fake.blank = view, key and key:sub(1, 1) == "x"
        local entry = not holder.editor and key and C.entries[key] or false
        local pick = ov.potionItem or 0
        local texture = pick > 0 and C.DisplayRules.PotionTexture(ov, entry) or tex
        fake.categoryItem = pick > 0 and pick ~= NS.CDM.POTION_BEST and pick or nil
        if fake.ov ~= ov or fake.name ~= name or fake.slot ~= slot or fake.real ~= entry then icon.esEntry = nil end
        -- The entry it draws (false for a sample icon): the simulation reads its charges.
        fake.slot, fake.ov, fake.name, fake.real = slot, ov, name, entry or false
        local style = (view.decor or icon.decorated) and C.Icons.StyleSampleDecoration or C.Icons.StyleIcon
        if C.Layout.MixedRows(view) then
            local iw, ih = C.Layout.Footprint(holder.layoutView, i)
            if icon.styleGen ~= view.styleGen or icon.styleView ~= view or icon.w ~= iw or icon.h ~= ih then style(icon, view, iw, ih) end
        elseif icon.styleGen ~= view.styleGen or icon.styleView ~= view then
            style(icon, view)
        end
        C.Icons.Apply(fake, view)
        if not icon.simFx and icon.countOff ~= false then C.Time.SimulateCount(fake, nil) end
        local keyText = entry and entry.keyText
        C.Icons.SetKeybind(fake, keyText and keyText ~= "" and keyText or tostring(i))
        if icon.pvChargeView ~= view or icon.pvChargeStyle ~= view.styleGen then
            icon.pvChargeView, icon.pvChargeStyle = view, view.styleGen
            -- A simulated icon draws its own charges (Unsim restores the sample).
            if not icon.simFx then C.TrackingBars.Charges(icon, SAMPLE_CHARGES) end
        end
        if icon.simSwap then icon.simBase = texture else C.Icons.SetTexture(icon, texture) end
        if view.numbers or icon.space or fake.blank then C.DisplayRules.Sample(fake, key, view) end
        if not holder.reflowing then
            Place(icon, holder, out[2 * i - 1], out[2 * i])
            Shown(icon, true)
        end
    end
    HideFrom(icons, count + 1)
    HideFrom(holder.rows, 1)
end

-- Buff bars use the same plain sample and live style as Edit Mode.
local function Rows(holder, view, count)
    local choices = holder.editor and holder.editor.choices or C.Choices()
    for i = 1, count do
        local _, ov, tex, name = Choice(holder, i, choices)
        local row = C.AuraButtons.Sample(holder, holder.rows[i], view, ov, tex, name)
        holder.rows[i] = row
        Place(row, holder, holder.out[2 * i - 1], holder.out[2 * i])
        Shown(row, true)
    end
    HideFrom(holder.rows, count + 1)
    HideFrom(holder.icons, 1)
end

function Preview.DrawItems(holder, view, kind, count, slot)
    local draw = kind == KIND.AURA_BAR and Rows or Icons
    draw(holder, view, count, slot)
end

-- Samples past the first keep ones stop (all of them for rows).
local function Rest(holder, keep)
    local fakes = holder.fakes
    for i = keep + 1, #fakes do
        local fake = fakes[i]
        if touched[fake] then
            touched[fake] = nil
            Unsim(fake)
        end
    end
end

-- Draws one bar into parent, scaled down only when it exceeds the space.
local function ClassContent(holder, sample)
    if holder.classSample == sample then return 3 end
    holder.classSample, holder.cSlot = sample, nil
    holder.contentRevision = holder.contentRevision + 1
    for i = 1, 3 do
        local id = sample[i + 2]
        holder.textures[i] = C_Spell.GetSpellTexture(id) or sample[6]
        holder.names[i] = C_Spell.GetSpellName(id) or ""
        holder.keys[i], holder.dim[i] = false, false
    end
    for i = #holder.textures, 4, -1 do holder.textures[i], holder.names[i], holder.keys[i], holder.dim[i] = nil, nil, nil, nil end
    return 3
end

-- The menu must keep every selected entry reachable, including items past
-- the live bar's cap. A per-holder view changes layout only, never settings.
-- rows: the "More rows" sample breaks a one-row bar in two.
local function EditorLayout(holder, view, count, rows)
    if not holder.layoutView then
        holder.layoutMeta = {}
        holder.layoutView = setmetatable({ maxIcons = 0 }, holder.layoutMeta)
    end
    holder.layoutMeta.__index = view
    -- The last row stays shorter, so the alignment shows.
    local later, wrap = view.laterPerRow or 0, rows and count > 1 and (view.perRow or 1) >= count
    holder.layoutView.perRow = wrap and (later > 0 and max(1, count - later - 1) or count == 2 and 1 or floor(count / 2) + 1) or nil
    return holder.layoutView
end

local function ReflowEnabled(view, slot, count, kind, holder)
    if not Preview.sim or count < 1 then return false end
    if kind == KIND.COOLDOWN then return Preview.NeedsLayout(view, slot, holder) end
    if kind ~= KIND.AURA_ICON then return false end
    local plan = C.plans[slot]
    local fixed, _, split = C.Layout.FixedAuras(view, holder.editorRows or plan and plan.entries or EMPTY)
    return not fixed and not split
end

function Preview.Render(parent, slot, maxWidth, maxHeight, classSample, choiceKey, choiceValue, rows)
    local view = parent and C.views[slot]
    if not view then return nil end
    local holder = Holder(parent)
    local n = holder.n
    local editor = classSample and classSample.bars and classSample or nil
    if editor and editor.classToken then view = C.Editor.View(editor, slot, view) end
    holder.spellPreview = choiceKey == "spellPreview" and choiceValue and choiceValue.slot == slot and choiceValue or nil
    if choiceKey then view = C.Settings.PreviewChoice(view, slot, choiceKey, choiceValue) end
    local kind = view.kind or KIND.COOLDOWN
    if holder.editor ~= editor then holder.editor, holder.editorRows, holder.cSlot = editor, nil, nil end
    if editor or classSample then holder.hosts, holder.placeStyles = nil, nil end
    if editor then
        local rows = editor.bars[slot] or EMPTY
        if holder.editorRows ~= rows then
            holder.editorRows = rows
            holder.contentRevision = holder.contentRevision + 1
            n = #rows
            for i = 1, n do
                local row, ov = rows[i], editor.choices[rows[i].key]
                holder.keys[i], holder.dim[i] = row.key, row.unavailable == true
                holder.textures[i], holder.names[i] = ov and ov.icon or row.texture, row.name
            end
            for i = #holder.keys, n + 1, -1 do
                holder.keys[i], holder.dim[i], holder.textures[i], holder.names[i] = nil, nil, nil, nil
            end
            holder.n = n
        end
    elseif classSample then
        n = ClassContent(holder, classSample)
        holder.n = n
    else
        if holder.classSample then holder.classSample, holder.cSlot = nil, nil end
        if not SameContent(holder, slot, kind) or not n then
            n = Content(slot, kind, holder)
            holder.contentRevision = holder.contentRevision + 1
            holder.n = n
        end
    end
    if holder.glowTarget then Preview.CheckGlowFocus(holder, slot, kind, n) end
    local reflow = ReflowEnabled(view, slot, n, kind, holder)
    if not reflow or holder.slot ~= slot or holder.count > n then RestoreReflow(holder) end
    holder.reflowing = reflow
    local width, height, count = C.Layout.Offsets(EditorLayout(holder, view, n, rows), n, holder.out)
    Rest(holder, kind ~= KIND.AURA_BAR and count or 0)
    Preview.DrawItems(holder, view, kind, count, slot)
    holder.kind, holder.count, holder.slot = kind, count, slot
    holder.items = kind == KIND.AURA_BAR and holder.rows or holder.icons
    if view.followCursor or holder.cursor then C.DisplayRules.AnchorSample(holder, view, width, height) end
    if holder.pvW ~= width or holder.pvH ~= height then
        holder.pvW, holder.pvH = width, height
        holder:SetSize(width, height)
    end
    local scale = 1
    if type(maxWidth) == "number" and maxWidth > 0 and width > maxWidth then scale = maxWidth / width end
    if type(maxHeight) == "number" and maxHeight > 0 and height * scale > maxHeight then scale = maxHeight / height end
    scale = max(.1, min(1, scale))
    if holder.pvScale ~= scale then
        holder.pvScale = scale
        holder:SetScale(scale)
    end
    if not holder.shown then
        holder.shown = true
        holder:Show()
    end
    if Preview.sim then Canvas(holder, false) end
    return holder
end

Preview.Place, Preview.RestoreReflow = Place, RestoreReflow

function Preview.Release(parent)
    local holder = canvases[parent]
    if not holder then return end
    if holder.glowTarget then Preview.ClearGlowFocus(holder) end
    RestoreReflow(holder)
    Rest(holder, 0)
    holder.shown, holder.holdState, holder.cSlot, holder.spellPreview, holder.placeFocus = false, false, nil, nil, nil
    holder:Hide()
end

function Preview.ReleaseAll()
    Preview.HideLabels()
    for parent in pairs(canvases) do Preview.Release(parent) end
end
