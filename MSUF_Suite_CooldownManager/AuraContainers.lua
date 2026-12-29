local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- One aura container: its record, groups and slots, and its place on the
-- bar. Auras.lua syncs every bar through these.
--  * Groups and slots cannot be removed, so they are updated in place and
--    surplus ones switched off; structure changes out of combat only.
--  * Containers cannot be freed either: retired ones are disabled, hidden
--    and parked in a per-bar pool for reuse (never dropped from it).
--  * Regions are made at button creation, so a change of region set swaps
--    containers (Ensure); looks and per-spell choices restyle in place
--    (Refit, AuraButtons.lua).
local K = C.Const
local AuraContainers = {}
C.AuraContainers = AuraContainers
local AuraButtons = C.AuraButtons
local Look, Hush, Mutable = AuraButtons.Look, AuraButtons.Hush, AuraButtons.Mutable
local Style, ApplyEntry, Init = AuraButtons.Style, AuraButtons.ApplyEntry, AuraButtons.Init

-- The containers are created with the client's CreateFrame: they lay out
-- and seal Blizzard's buttons, so MSUF's pixel-layout policy
-- (S.CreateFrame) must not round what Blizzard positions. Frames on our
-- own bars use S.CreateFrame.
local CreateFrame = CreateFrame
local next, type = next, type
local tremove = table.remove
local Public = S.Public

local STRATA = K.STRATA
-- The pandemic window's default color (the catalog's pandemicColor).
local PAN_R, PAN_G, PAN_B = K.HexRGB("ff4d26")
-- Blizzard includes hidden tracking/proxy auras on every friendly unit,
-- including the player; omitting this flag makes them appear target-only.
local HELP_MINE, HELP_ANY = "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", "HELPFUL|INCLUDE_NAME_PLATE_ONLY"
local HARM_MINE = "HARMFUL|PLAYER"
local HELP_TARGET = "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY"
-- No aura passes this (maxDuration also drops permanent auras): 12.1.0
-- slots have no enable flag.
local NONE = { maxDuration = 0 }
-- Container levels above the bar frame: aura bars sit over their host (+1)
-- and cells (+2); overlays sit on the icon (+1) at swipe height, under the
-- icon's glows and text.
local AURA_LEVEL = 4
local OVER_LEVEL = 1 + K.LEVEL.cd

-- Shared with the bar sync (Auras.lua): live containers, overlay icons,
-- hidden bars, the entries being built (list/where), the compact geometry
-- (geo) and the bindings the bar asks for (need).
local live = {}     -- live[slot] = { aura = {player=rec,target=rec}, over = {...} }
local pools = {}    -- retired container records per bar
local overIcon = {} -- cooldown icon -> bar slot, for icons that carry an overlay
local unseen = {}   -- bar slot -> true while Visibility hides the bar
local list, where, cand, lay, geo = {}, {}, {}, {}, {}
-- Default sorting can let a permanent talent aura mask its timed linked
-- buff. Blizzard's ExpirationOnly comparator puts timed auras first without
-- exposing their expiration times to addon Lua (live/Forever AuraUtil).
local durationSort = AuraContainerSortMethod.ExpirationOnly
local groupOpts, slotOpts = { maxFrameCount = 1, sortMethod = durationSort }, { sortMethod = durationSort }
local need = {}     -- bindings the bar being synced asks for: glow, stack, kit
local watching = {} -- ancestor watch frame -> its kit container record
local stamp = 0
AuraContainers.live, AuraContainers.overIcon, AuraContainers.unseen = live, overIcon, unseen
AuraContainers.list, AuraContainers.where, AuraContainers.geo, AuraContainers.need = list, where, geo, need

------------------------------------------------------------------ helpers
local SameSet, CopySet = K.SameSet, K.CopySet

-- includeSpellIDs of an entry: Resolve gives every aura entry (and every
-- cooldown with an aura) its auraIDs; callers copy what they keep.
local function Ids(entry)
    local map = entry.auraIDs
    if type(map) == "table" and next(map) ~= nil then return map end
end

-- The unit Resolve gave the entry (native aura identities, else cast polarity;
-- a per-spell "Track on" choice wins). "both": the player and the target
-- container.
local function UnitOf(entry) return entry.unit or "player" end
local function OnUnit(entry, unit)
    local u = UnitOf(entry)
    return u == unit or u == "both"
end
-- Own harmful auras on a friendly target bypass spell-ID filters (Blizzard's
-- identity rule), so target containers pause while the target is friendly.
local function FriendlyTarget()
    local assist = UnitCanAssist("player", "target")
    return Public(assist) and assist == true
end
local function TargetIsPlayer()
    local same = UnitIsUnit("player", "target")
    return Public(same) and same == true
end
-- Own helpful auras (any caster for custom "a" entries) or own harmful
-- auras on the target.
local function FilterOf(entry, unit)
    if unit == "target" then return entry.auraHelpful and HELP_TARGET or HARM_MINE end
    -- Lifebloom includes a hidden caster-side tracking aura. It must never
    -- inherit the any-caster behavior of ordinary custom buffs.
    return entry.src == "a" and entry.unit ~= "group"
        and not (entry.auraIDs and entry.auraIDs[33763]) and HELP_ANY or HELP_MINE
end
-- A shared place (Resolve.Share): its group or slot asks for the auras of
-- every buff on it, from any caster once one of them does (never Lifebloom).
local together = {}
local function Together(entry, set, filter, unit)
    CopySet(together, set)
    for _, mate in ipairs(entry.mates) do
        for id in pairs(Ids(mate) or C.EMPTY) do together[id] = true end
        if FilterOf(mate, unit) == HELP_ANY then filter = HELP_ANY end
    end
    if filter == HELP_ANY and together[33763] then filter = HELP_MINE end
    return together, filter
end
-- The part of an aura bar an entry takes: e.unit=="target" entries the
-- target part; a per-spell "both" counts in the player part. Player and
-- target auras live in two containers that cannot interleave (and Blizzard
-- forbids anchoring one AuraContainer to another); Layout.FixedAuras is the
-- one rule for how the two parts are arranged.
local function TargetRow(entry)
    return entry.unit == "target"
end

-- An ancestor of a kit container shown or hidden (the UI hidden for a
-- cinematic, the bar hidden): a plain frame beside the container on the
-- same host hears it and hushes the container.
local function Woke(watch)
    local rec = watching[watch]
    if rec then Hush(rec) end
end

------------------------------------------------------------------ groups and slots
-- A group or slot shows while the build wants it (on) and, for overlays,
-- while the layout shows its cooldown icon (not shut). Container-level
-- switches only: legal at any time, in combat too; unchanged state makes
-- no call. 12.1.0 lacks SetAuraSlotEnabled and SetAuraGroupEnabled: an off
-- slot carries NONE as its candidate filters and gets its spell list back
-- when it comes on.
local function Apply(rec, k)
    local on = rec.on[k] == true and not rec.shut[k]
        and not (rec.friendly and rec.filter[k] == HARM_MINE)
        and not (rec.sameAsPlayer and rec.entry[k].unit == "both")
    if rec.act[k] == on then return end
    rec.act[k] = on
    local container, key = rec.frame, rec.keys[k]
    if rec.fixed then
        if container.SetAuraSlotEnabled then
            container:SetAuraSlotEnabled(key, on)
        elseif on then
            cand.includeSpellIDs = rec.ids[k]
            container:SetAuraSlotCandidateFilters(key, cand)
            cand.includeSpellIDs = nil
        else
            container:SetAuraSlotCandidateFilters(key, NONE)
        end
    elseif container.SetAuraGroupEnabled then
        container:SetAuraGroupEnabled(key, on)
    else
        -- 12.1.0 groups have no enable flag either: a zero frame count hides them.
        container:SetAuraGroupMaxFrameCount(key, on and 1 or 0)
    end
end

local function SetCandidates(rec, k, set)
    local container, key, fixed = rec.frame, rec.keys[k], rec.fixed
    local have = rec.ids[k]
    -- Spell list first, then the filter string: the group never passes
    -- through a state without its spell list. A 12.1.0 slot that is off
    -- keeps NONE until Apply hands it the list.
    CopySet(have, set)
    if fixed and not container.SetAuraSlotEnabled and not rec.act[k] then return end
    cand.includeSpellIDs = have
    if fixed then
        container:SetAuraSlotCandidateFilters(key, cand)
    else
        container:SetAuraGroupCandidateFilters(key, cand)
    end
    cand.includeSpellIDs = nil
end

-- ExpirationOnly cannot rank one spell above the others. A separate native
-- slot tracks just the master. Its child's visibility selects the display's
-- filter without reading an aura, its time, or any sealed button state.
-- Changing a filter rebuilds that container, so the sensor must live outside
-- the display container or the rebuild would retrigger its own hide/show.
local function MasterShown(rec, k, watch, shown)
    if not watch.on or watch.shown == shown then return end
    watch.shown = shown
    if not rec.on[k] then return end
    local extra = watch.extra
    if extra then
        rec.shut[k], rec.shut[extra] = shown, not shown
        Apply(rec, shown and k or extra)
        Apply(rec, shown and extra or k)
    else
        local set = shown and watch.ids or watch.all
        if not SameSet(rec.ids[k], set) then SetCandidates(rec, k, set) end
    end
end

local function NewMaster(rec, k, ids, filter)
    local parent = C.bars[rec.slot].frame
    local frame = rec.masterFrame
    if not frame then
        frame = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
        NS.Client.RealAurasOnly(frame)
        frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        if not rec.shown then frame:Hide() end
        frame:SetUnit(rec.unit)
        rec.masterFrame, rec.masters = frame, {}
    end
    local watch = { ids = CopySet({}, ids), filter = filter, shown = false }
    rec.masters[k] = watch
    local function InitMaster(button)
        button:SetMouseClickEnabled(false)
        button:SetMouseMotionEnabled(false)
        button:SetSize(1, 1)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        local sensor = K.Child("Frame", button)
        sensor:SetAllPoints(button)
        sensor:SetScript("OnShow", function() MasterShown(rec, k, watch, true) end)
        sensor:SetScript("OnHide", function() MasterShown(rec, k, watch, false) end)
    end
    frame:AddAuraSlot(rec.keys[k], filter, { candidateFilters = { includeSpellIDs = watch.ids }, initializeFrame = InitMaster })
    return watch
end

local function DisableMaster(rec, k)
    local watch = rec.masters[k]
    if not (watch and watch.on) then return end
    watch.on, watch.shown = false, false
    rec.masterFrame:SetAuraSlotCandidateFilters(rec.keys[k], NONE)
end

local function WatchMaster(rec, k, master, filter)
    local ids = Ids(master)
    local watch = rec.masters and rec.masters[k]
    if not watch then
        watch = NewMaster(rec, k, ids, filter)
    else
        local frame, key = rec.masterFrame, rec.keys[k]
        if not watch.on or not SameSet(watch.ids, ids) then
            cand.includeSpellIDs = CopySet(watch.ids, ids)
            frame:SetAuraSlotCandidateFilters(key, cand)
            cand.includeSpellIDs = nil
        end
        if watch.filter ~= filter then
            watch.filter = filter
            frame:SetAuraSlotFilterString(key, filter)
        end
    end
    watch.on = true
    return watch
end

local function EnableMasters(rec, enabled)
    if rec.masterEnabled ~= enabled then
        rec.masterEnabled = enabled
        rec.masterFrame:SetEnabled(enabled)
    end
end
AuraContainers.EnableMasters = EnableMasters

-- One-frame groups: the gap between them is group spacing (only positive
-- values apply), the line gap follows the bar spacing.
local function GroupLayout(rec, index)
    lay.elementWidth, lay.elementHeight = rec.gw, rec.gh
    lay.elementSpacing, lay.lineSpacing = 0, rec.gc
    lay.groupSpacing, lay.groupLineSpacing = rec.gp, rec.gc
    lay.layoutIndex = index
    return lay
end

-- The buttons after a build: restyled when the look changed, per-spell
-- choices applied where they differ. Returns false when sealed buttons
-- would need a write they refuse.
local function Refit(rec, look)
    if not AuraButtons.Finish(rec) then return false end
    local parts, on, entries = rec.parts, rec.on, rec.entry
    local restyle = rec.look ~= look
    local dirty = restyle
    if not dirty then
        for i = 1, #parts do
            local part = parts[i]
            local pos = part.pos
            local entry = on[pos] and entries[pos]
            if entry and ApplyEntry(rec, part, entry, true) then
                dirty = true
                break
            end
        end
    end
    if not dirty then return true end
    if not Mutable(rec) then return false end
    for i = 1, #parts do
        local part = parts[i]
        if restyle then Style(rec, part) end
        local pos = part.pos
        local entry = on[pos] and entries[pos]
        if entry then ApplyEntry(rec, part, entry, false) end
    end
    rec.look = look
    return true
end

-- The bar's pandemic window switch and look (style, color, thickness).
-- rec.pGen moves when one of them changes: a button painted for the current
-- pGen and its spell's choice makes no call (ApplyEntry; a new button size
-- restyles, and Style drops the button's stamp), so an unchanged sync costs
-- two compares per button. The color's channels come from its hex
-- (Settings COLOR), so the hex stands for all three.
local function PandemicChoices(rec, view)
    local all, style, edge, hex = view.pandemic == true, view.pandemicStyle, view.pandemicSize, view.pandemicColor
    if rec.panAll == all and rec.pStyle == style and rec.pEdge == edge and rec.pHex == hex then return end
    rec.panAll, rec.pStyle, rec.pEdge, rec.pHex = all, style, edge, hex
    rec.pR, rec.pG, rec.pB = view.pandemicR or PAN_R, view.pandemicG or PAN_G, view.pandemicB or PAN_B
    rec.pGen = (rec.pGen or 0) + 1
end

-- Bar-level glow, pandemic window and text choices behind the per-spell ones.
local function BarChoices(rec, view)
    rec.view = view
    rec.glowAll = view.auraGlow == true
    rec.gStyle, rec.gTint = view.glowStyle, view.glowTint == true
    rec.gR, rec.gG, rec.gB = view.glowR or 1, view.glowG or 1, view.glowB or 1
    PandemicChoices(rec, view)
    rec.timeBar, rec.stackBar, rec.topBar = K.BarTime(view), K.BarStacks(view, false), K.BarStacksTop(view)
    rec.colorAt, rec.colorHex = view.barStackColorAt or 0, view.barStackColor or "ff6633"
end

-- The key of entry i (list[i], where[i] its place in the plan): compact mode
-- keys groups by position, fixed mode keys slots by their anchor (cell or
-- cooldown icon).
local function KeyOf(rec, entry, i)
    local keys = rec.keys
    if not rec.fixed then
        if not keys[i] then keys[i] = rec.prefix .. i end
        return i
    end
    local over, slot = rec.fam == "over", rec.slot
    local anchor = over and entry.icon or C.Layout.Cell(slot, where[i])
    local k = rec.byAnchor[anchor]
    if not k then
        k = #keys + 1
        keys[k] = rec.prefix .. k
        rec.byAnchor[anchor], rec.anchors[k] = k, anchor
    end
    -- An overlay starts from the layout's shown state of its icon
    -- (layShown); the layout reports every change (Auras.OverlayShown).
    if over then
        overIcon[anchor] = slot
        rec.shut[k] = anchor.black == true or anchor.layShown ~= true
    end
    return k
end

-- An entry the container has no group or slot for yet: initializeFrame
-- styles each button as Blizzard makes it.
local function AddEntry(rec, k, entry, filter, set)
    local container, keys = rec.frame, rec.keys
    rec.entry[k], rec.filter[k], rec.ids[k], rec.on[k], rec.act[k] = entry, filter, CopySet({}, set), true, true
    cand.includeSpellIDs = rec.ids[k]
    local function init(button) Init(rec, button, k) end
    if rec.fixed then
        slotOpts.candidateFilters, slotOpts.initializeFrame = cand, init
        container:AddAuraSlot(keys[k], filter, slotOpts)
    else
        rec.li[k], rec.lg[k] = entry.index, rec.geo
        groupOpts.candidateFilters, groupOpts.initializeFrame, groupOpts.layout = cand, init, GroupLayout(rec, entry.index)
        -- Of the ten buttons Blizzard pre-builds, only the one it
        -- shows gets regions (AuraButtons.BeginBatch).
        local collected = AuraButtons.BeginBatch(rec)
        container:AddAuraGroup(keys[k], filter, groupOpts)
        if collected then AuraButtons.EndBatch(rec, k) end
    end
    cand.includeSpellIDs = nil
    slotOpts.initializeFrame, groupOpts.initializeFrame = nil, nil
    -- An overlay on a hidden icon starts off.
    Apply(rec, k)
end

local function BindEntry(rec, k, entry, filter, set)
    rec.mark[k] = stamp
    local have = rec.ids[k]
    if not have then return AddEntry(rec, k, entry, filter, set) end
    local container, key, fixed = rec.frame, rec.keys[k], rec.fixed
    if not SameSet(have, set) then SetCandidates(rec, k, set) end
    if rec.filter[k] ~= filter then
        rec.filter[k] = filter
        if fixed then
            container:SetAuraSlotFilterString(key, filter)
        else
            container:SetAuraGroupFilterString(key, filter)
        end
    end
    rec.on[k], rec.entry[k] = true, entry
    Apply(rec, k)
    if not fixed and (rec.li[k] ~= entry.index or rec.lg[k] ~= rec.geo) then
        rec.li[k], rec.lg[k] = entry.index, rec.geo
        container:SetAuraGroupLayout(key, GroupLayout(rec, entry.index))
    end
end

-- Stack sensors and different active glows need separate sealed buttons.
-- Keep both at this position and switch only their outer groups or slots.
local function PairedPlace(rec, k, watch, entry, filter, nextGroup, lit, set)
    local extra = rec.fixed and (watch.fixedSlot or #rec.keys + 1) or nextGroup
    if not rec.keys[extra] then rec.keys[extra] = rec.prefix .. extra end
    if rec.fixed then
        watch.fixedSlot = extra
        rec.anchors[extra] = rec.anchors[k]
    end
    DisableMaster(rec, extra)
    watch.extra = extra
    rec.shut[k], rec.shut[extra] = watch.shown, not watch.shown
    if lit then
        local master = entry.placeMaster
        local fallback = master == entry and entry.mates[1] or entry
        rec.placeGlow = rec.placeGlow or {}
        rec.placeGlow[k], rec.placeGlow[extra] = lit == fallback, lit == master
        -- Never let the master appear on the fallback's glowing button,
        -- even before the first visibility event from the master sensor.
        set = Ids(fallback)
    end
    BindEntry(rec, extra, entry, filter, watch.ids)
    return set
end

-- Brings a container to list[1..n]. Returns false when sealed buttons would
-- need a write they refuse (Refit).
local function Build(rec, view, n)
    local container, last = rec.frame, n
    local look = Look(rec, view)
    local parts = rec.parts
    if parts[1] == nil then rec.look = look end
    BarChoices(rec, view)
    rec.looks = need.looks
    local keys, unit, mark = rec.keys, rec.unit, rec.mark
    stamp = stamp + 1
    if rec.placeGlow then C.wipe(rec.placeGlow) end
    rec.helpfulTarget, rec.hasMaster = false, false
    for i = 1, n do
        local entry = list[i]
        local set, filter = Ids(entry), FilterOf(entry, unit)
        if entry.mates then set, filter = Together(entry, set, filter, unit) end
        if unit == "target" and entry.auraHelpful then rec.helpfulTarget = true end
        local k = KeyOf(rec, entry, i)
        if entry.placeMaster then
            rec.hasMaster = true
            local watch = WatchMaster(rec, k, entry.placeMaster, filter)
            local lit = need.lit and need.lit[entry]
            if lit or rec.color or rec.stackExtra then
                last = last + 1
                set = PairedPlace(rec, k, watch, entry, filter, last, lit, set)
            else
                watch.extra, rec.shut[k] = nil, nil
                if not watch.all or not SameSet(watch.all, set) then watch.all = CopySet(watch.all or {}, set) end
                set = watch.shown and watch.ids or watch.all
            end
        elseif rec.masters then
            DisableMaster(rec, k)
            rec.shut[k] = nil
        end
        BindEntry(rec, k, entry, filter, set)
    end
    local gone = false
    for k = 1, #keys do
        if rec.on[k] and mark[k] ~= stamp then
            rec.on[k], gone = false, true
            if rec.masters then DisableMaster(rec, k) end
            Apply(rec, k)
        end
    end
    if gone then C.AuraGlows.ReleaseGlows(rec, true) end
    local enabled = not rec.friendly or rec.helpfulTarget
    if rec.enabled ~= enabled then
        rec.enabled = enabled
        container:SetEnabled(enabled)
    end
    if rec.masterFrame then EnableMasters(rec, enabled and rec.hasMaster) end
    return Refit(rec, look)
end

------------------------------------------------------------------ containers
-- A container shows unless its bar is hidden (SetBarMouse) or, in the
-- preview, it is a compact aura container (the preview draws every entry
-- on its cell instead). Container widget writes: legal in combat.
local function Show(rec)
    local shown = not (unseen[rec.slot] or (AuraContainers.preview and rec.fam == "aura" and not rec.fixed))
    if rec.shown ~= shown then
        rec.shown = shown
        Hush(rec)
        if rec.masterFrame then rec.masterFrame:SetShown(shown) end
        rec.frame:SetShown(shown)
    end
end

local function Bar(slot)
    local bar = C.bars[slot]
    if not bar then bar = C.Layout.EnsureBar(slot) end
    return bar and bar.frame and bar or nil
end

local function Retire(slot, fam, unit)
    local fams = live[slot]
    local byUnit = fams and fams[fam]
    local rec = byUnit and byUnit[unit]
    if not rec then return end
    byUnit[unit] = nil
    C.AuraRecipients.Retire(rec)
    rec.sameAsPlayer = nil
    rec.enabled, rec.shown = false, false
    Hush(rec)
    if rec.masterFrame then
        EnableMasters(rec, false)
        rec.masterFrame:Hide()
    end
    rec.frame:SetEnabled(false)
    rec.frame:Hide()
    C.AuraGlows.ReleaseGlows(rec)
    -- Every retired container stays reusable: it cannot be freed, so one
    -- dropped from the pool would only be replaced by a new one.
    local pool = pools[slot]
    if not pool then
        pool = {}
        pools[slot] = pool
    end
    pool[#pool + 1] = rec
end

-- Same unit first: a unit switch costs the container a full rebuild. Taken
-- even while buttons are sealed: the structure applies at once and the
-- look follows when they open.
local function Acquire(slot, fam, bind, unit)
    local pool = pools[slot]
    if not pool then return nil end
    for pass = 1, 2 do
        for i = #pool, 1, -1 do
            local rec = pool[i]
            if rec.fam == fam and rec.bind == bind and (pass == 2 or rec.unit == unit) then
                tremove(pool, i)
                return rec
            end
        end
    end
end

-- The region set the bar's entries ask of one container, as the signature
-- that swaps containers when it changes: Blizzard's buttons get their
-- regions when they are made, so a change of mode, countdown text, name,
-- pandemic, glow, stack glow, icon swap, kit sensor, bar direction or Pixel
-- and Autocast lines (a glow style of the bar or a spell, the pandemic
-- window's) needs a new container (`need` says what the entries ask for).
-- Region sets only: the stack maximum and markers are looks (Look), and the
-- lines' count, thickness and speed restyle in place too (Look's relook), so
-- a slider drag never builds another container. The parts are left in `want`.
local want = {}
local LINE_STYLES = K.LINE_STYLES
-- A shade over a shaped icon takes the icon's mask, so its pieces are made with the button too.
local function Shade(art) return art and art.shape and "B" or "" end
local function RegionSet(fam, role, fixed, view)
    local DRAIN, FILL = K.BAR_FILL.DRAIN, K.BAR_FILL.FILL
    local text, name, fill = need.text == true, false, DRAIN
    if role == "bar" then name, fill = (view.fillAxis or 1) < 3 and view.barName ~= false, view.barFill == FILL and FILL or DRAIN end
    local aura = fam == "aura"
    -- The pandemic window also on cooldown icons' aura overlays, as
    -- Blizzard's Cooldown Manager shows it on its items (CooldownViewer.lua
    -- CheckPandemicTimeDisplay).
    local pan = view.pandemic == true or need.pandemic == true
    local glow = aura and (view.auraGlow == true or need.glow == true)
    local stack, swap, kit = need.stack == true, need.swap == true, aura and need.kit == true
    local stackFill = role == "bar" and view.barStacks == true
    local stackExtra = stackFill and stack
    if stackFill then stack = false end -- The native button has one application-bar binding.
    local color = stackFill and (view.barStackColorAt or 0) > 0
    want.colorCount = color and ((view.barStackColorAt2 or 0) == 0 and 1 or (view.barStackColorAt3 or 0) == 0 and 2 or 3) or 0
    -- G: the glows (while active, the stack glow), P: the pandemic window's.
    local glowLines = (glow or stack) and (need.lines or LINE_STYLES[view.glowStyle]) and "G" or ""
    local panLines = pan and LINE_STYLES[view.pandemicStyle] and "P" or ""
    want.text, want.name, want.fill, want.pandemic, want.glow = text, name, fill, pan, glow
    want.stack, want.swap, want.kit, want.stackFill, want.stackExtra, want.color = stack, swap, kit, stackFill, stackExtra, color
    want.glowLines, want.panLines = glowLines ~= "", panLines ~= ""
    -- A buff bar's shape masks its regions when its buttons are made, so it is part of the region set too.
    return (fixed and "s" or "g") .. role .. (text and 1 or 0) .. (name and 1 or 0) .. (pan and 1 or 0) .. (glow and 1 or 0)
        .. (stack and 1 or 0) .. (kit and 1 or 0) .. fill .. (stackFill and 1 or 0) .. want.colorCount .. (stackExtra and 1 or 0)
        .. (swap and 1 or 0) .. (need.timers or "")
        .. (view.shape and view.shape ~= K.SQUARE and view.shape .. Shade(view.borderArt) or "") .. glowLines .. panLines
        .. (role == "bar" and view.barMaterialKey or "") .. (role == "bar" and view.barSmooth and "S" or "")
end

-- A new container for one bar, family and unit with the region set in `want`.
-- eager: buttons refused a restyle while auras are plain, so this container
-- builds every button of a batch (AuraButtons.BeginBatch).
local function NewContainer(bar, slot, fam, unit, role, fixed, bind, eager)
    local parent = fam == "over" and bar.frame or bar.auraHost or bar.frame
    local container = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    if not container then return nil end
    -- No fake Edit Mode auras in our bars (12.1.0 lacks
    -- SetEditModePreviewEnabled and shows none).
    if container.SetEditModePreviewEnabled then container:SetEditModePreviewEnabled(false) end
    if fixed then container:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0) end
    local rec = { frame = container, slot = slot, fam = fam, role = role, fixed = fixed, bind = bind, prefix = fixed and "s" or "g",
        eager = eager == true,
        text = want.text, name = want.name, pandemic = want.pandemic, glow = want.glow, stack = want.stack, swap = want.swap, kit = want.kit,
        glowLines = want.glowLines, panLines = want.panLines, label = need.label,
        fill = want.fill, geo = 0, stackFill = want.stackFill, stackExtra = want.stackExtra, color = want.color, colorCount = want.colorCount,
        keys = {}, on = {}, act = {}, shut = {}, filter = {}, ids = {}, entry = {}, anchors = {}, byAnchor = {}, li = {}, lg = {},
        mark = {}, parts = {}, lk = {} }
    if want.kit then
        local watch = S.CreateFrame("Frame", nil, parent)
        watch:SetAllPoints(parent)
        watching[watch] = rec
        watch:SetScript("OnShow", Woke)
        watch:SetScript("OnHide", Woke)
    end
    return rec
end

-- Level, strata, unit and enabled state of a container; each is written
-- only when it changed.
local function FitContainer(rec, bar, fam, unit, view)
    local container = rec.frame
    local level = bar.frame:GetFrameLevel() + (fam == "over" and OVER_LEVEL or AURA_LEVEL)
    if rec.level ~= level then
        rec.level = level
        container:SetFrameLevel(level)
    end
    local strata = STRATA[view.strata] or "MEDIUM"
    if rec.strata ~= strata then
        rec.strata = strata
        container:SetFrameStrata(strata)
    end
    if rec.unit ~= unit then
        rec.unit = unit
        container:SetUnit(unit)
        if rec.masterFrame then rec.masterFrame:SetUnit(unit) end
        rec.sameAsPlayer = nil
    end
    rec.friendly = unit == "target" and FriendlyTarget()
    if rec.sameAsPlayer == nil then rec.sameAsPlayer = unit == "target" and TargetIsPlayer() end
    local enabled = not rec.friendly or rec.helpfulTarget == true
    if rec.enabled ~= enabled then
        rec.enabled = enabled
        container:SetEnabled(enabled)
    end
    Show(rec)
end

-- The live container of one bar, family and unit. fresh: a new container for
-- buttons that refused a restyle (a pooled one would refuse it too).
local function Ensure(slot, fam, unit, role, fixed, view, fresh, identity)
    local bar = Bar(slot)
    if not bar then return nil end
    local fams = live[slot]
    if not fams then
        fams = { aura = {}, over = {} }
        live[slot] = fams
    end
    local byUnit = fams[fam]
    local bind = RegionSet(fam, role, fixed, view)
    local key = identity or unit
    local rec = byUnit[key]
    if rec and rec.bind ~= bind then
        Retire(slot, fam, key)
        rec = nil
    end
    if not rec then
        if not fresh then rec = Acquire(slot, fam, bind, unit) end
        rec = rec or NewContainer(bar, slot, fam, unit, role, fixed, bind, fresh)
        if not rec then return nil end
        byUnit[key] = rec
    end
    FitContainer(rec, bar, fam, unit, view)
    return rec
end

-- Compact containers: flow layout and host anchor from geo. A centered
-- horizontal row with both units uses opposite sides of the midpoint.
local function Place(rec, offset, split)
    local container, g = rec.frame, geo
    if rec.gw ~= g.w or rec.gh ~= g.h or rec.gp ~= g.gp or rec.gc ~= g.gc then
        rec.gw, rec.gh, rec.gp, rec.gc = g.w, g.h, g.gp, g.gc
        rec.geo = rec.geo + 1
    end
    if rec.axis ~= g.axis then
        rec.axis = g.axis
        container:SetFlowLayoutAxis(g.axis)
    end
    local flow = g.flow
    if rec.flowPoint ~= flow[1] then
        rec.flowPoint = flow[1]
        container:SetFlowLayoutAnchorPoint(flow[1])
    end
    if rec.hd ~= flow[2] or rec.vd ~= flow[3] then
        rec.hd, rec.vd = flow[2], flow[3]
        container:SetFlowLayoutGrowthDirection(flow[2], flow[3])
    end
    if rec.line ~= g.line then
        rec.line = g.line
        container:SetFlowLayoutMaximumLineSize(g.line)
    end
    if not rec.padded then
        rec.padded = true
        container:SetFlowLayoutPadding(0, 0, 0, 0)
    end
    local dx, dy = 0, 0
    local point, host = g.point, g.host
    local rel = point
    if split then
        -- Blizzard sizes each container to its visible auras. Anchoring
        -- opposite edges to the host midpoint keeps both on one row.
        rel = flow[1]:find("BOTTOM") and "BOTTOM" or "TOP"
        if split == "lead" then
            point, dx = rel .. "RIGHT", -g.gp / 2
        else
            point, dx = rel .. "LEFT", g.gp / 2
        end
    elseif g.vertical then
        dx = offset * g.step
    else
        dy = offset * g.step
    end
    if rec.pt ~= point or rec.host ~= host or rec.rel ~= rel or rec.dx ~= dx or rec.dy ~= dy then
        rec.pt, rec.host, rec.rel, rec.dx, rec.dy = point, host, rel, dx, dy
        container:ClearAllPoints()
        container:SetPoint(point, host, rel, dx, dy)
    end
end

AuraContainers.Ids, AuraContainers.UnitOf, AuraContainers.OnUnit, AuraContainers.TargetRow = Ids, UnitOf, OnUnit, TargetRow
AuraContainers.FriendlyTarget, AuraContainers.TargetIsPlayer = FriendlyTarget, TargetIsPlayer
AuraContainers.Apply, AuraContainers.Build, AuraContainers.Show, AuraContainers.Bar, AuraContainers.BarChoices = Apply, Build, Show, Bar, BarChoices
AuraContainers.Retire, AuraContainers.Ensure, AuraContainers.Place = Retire, Ensure, Place
