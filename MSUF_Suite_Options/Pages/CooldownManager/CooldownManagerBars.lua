local _, P = ...
-- Cooldown manager page, bar edits: the note line with its Undo, adding,
-- reusing, deleting, copying and resetting bars, and the add-bar and
-- bar-action menus. Builds on the page state of CooldownManagerData.lua and
-- the list edits of CooldownManagerLists.lua, which load first.
local Page = P.CDMPage
local S, M, W, Tr = P.S, P.M, P.W, P.Tr
local CDM = P.Suite.CDM
local KIND, FREE = CDM.KIND, CDM.ANCHOR.FREE
local ID = Page.ID
local RULES, SLOTS, KEYS = P.catalog[ID].rules, CDM.SLOTS, CDM.KEYS
local format = string.format
local Prune, KIND_NAMES = Page.PruneLists, Page.KIND_NAMES

------------------------------------------------------------------ notes and undo
-- One short line under the spell tiles; it clears itself after 8 seconds
-- through Menu2's cancellable timer (nothing is scheduled in combat).
function Page.ClearNote()
    local task = Page.noteTask
    Page.noteTask, Page.note, Page.undo, Page.undoHover = nil, nil, nil, nil
    if task and task.Cancel then task:Cancel() end
    if Page.ui and Page.ui.PaintNote then Page.ui.PaintNote() end
end
local function ExpireNote()
    local task = Page.noteTask
    Page.noteTask = nil
    if task and task.Cancel then task:Cancel() end
    local timer = M.MenuTimer
    if Page.note and not Page.undoHover and timer and timer.After then Page.noteTask = timer.After(8, Page.ClearNote) end
end
local function UndoEnter(self)
    if Page.undo then
        Page.undoHover = self
        ExpireNote()
    end
end
local function UndoLeave(self)
    if Page.undoHover == self then
        Page.undoHover = nil
        ExpireNote()
    end
end
function Page.BindUndo(button)
    if not button then return end
    button:HookScript("OnEnter", UndoEnter)
    button:HookScript("OnLeave", UndoLeave)
    button:HookScript("OnHide", UndoLeave)
end
-- Ends a pending spell-option search (CooldownManagerInspection.lua): a new
-- note, the page hiding and the reveal itself all call it.
function Page.ClearSpellSearch()
    Page.searchSpellOption, Page.searchSpellHint, Page.searchSpellSlot, Page.pendingSpellEntry = nil, nil, nil, nil
end
function Page.Note(text, undo, isError)
    Page.ClearSpellSearch()
    Page.note, Page.undo, Page.noteError = text, undo, isError == true
    ExpireNote()
    if Page.ui and Page.ui.PaintNote then Page.ui.PaintNote() end
end
function Page.Fail(reason) Page.Note(Tr(reason or "That did not work."), nil, true) end

-- A gesture that can drop data, with an 8 s Undo line. keys: the settings it
-- may change. The Undo puts them back as one history entry, and only while
-- nothing changed them since. Returns what `run` returned.
local LIST_KEYS = { "listsData" }
local function Snapshot(keys)
    local out = {}
    for i = 1, #keys do out[keys[i]] = P.Get(ID, keys[i]) end
    return out
end
local function Restore(before, after, config, marks, settles, onRestore)
    if P.Combat() or S.Config(ID) ~= config then return false end
    local values = {}
    for key, value in pairs(after) do
        local now = P.Get(ID, key)
        if now ~= value and not (settles and settles[key] and not P.Edited(ID, key)) then
            Page.Fail("That changed since, so it cannot be undone.")
            return false
        end
        if before[key] ~= now then values[key] = before[key] end
    end
    local restored
    P.WithHistory("Undo", "suite:cooldownManager.undo", function()
        -- Turning the module back on applies the suite look first; the other
        -- values follow it, so they come back exactly.
        if values.enabled == true then
            values.enabled = nil
            if not P.Set(ID, "enabled", true) then return false end
        end
        restored = P.SetMany(ID, values)
        if restored then
            local state = S.ModuleState(ID)
            local edited = state.edited or {}
            for key, marked in pairs(marks) do edited[key] = marked or nil end
            state.edited = next(edited) and edited or nil
        end
        return restored
    end)
    if restored and onRestore then onRestore() end
    return restored
end
-- text: the note, or a function of run's extra results that returns it. settles: RESET_SETTLES below.
function Page.WithUndo(text, keys, run, settles, onRestore)
    local spells, edited = P.Get(ID, "spellsData"), P.Edited(ID, "spellsData")
    local before, marks = Snapshot(keys), {}
    for _, key in ipairs(keys) do marks[key] = P.Edited(ID, key) end
    local ok, reason, extra, skipped = run()
    if not ok then return false, reason end
    local after, config = Snapshot(keys), S.Config(ID)
    -- A list gesture that opens a talent group stores its spell choices too (Page.OpenGroup).
    local choices = P.Get(ID, "spellsData")
    if choices ~= spells then before.spellsData, after.spellsData, marks.spellsData = spells, choices, edited end
    for key, value in pairs(after) do
        if before[key] ~= value then
            if type(text) == "function" then text = text(reason, extra, skipped) end
            Page.Note(text, function() return Restore(before, after, config, marks, settles, onRestore) end)
            break
        end
    end
    return ok, reason, extra, skipped
end
-- Keys of one bar (plus its spell lists) for Page.WithUndo.
function Page.SlotKeys(slot, withLists)
    local keys = {}
    for _, key in pairs(KEYS[slot]) do keys[#keys + 1] = key end
    if withLists then keys[#keys + 1], keys[#keys + 2] = "listsData", "positionsData" end
    -- The Essential bar's x/y may count from Blizzard's bar.
    if slot == "ess" and RULES.essOnViewer then keys[#keys + 1] = "essOnViewer" end
    return keys
end

function Page.RemoveWithUndo(slot, key, name)
    local ok, reason = Page.WithUndo(format(Tr("Removed %s."), name or key), LIST_KEYS,
        function() return Page.RemoveEntry(slot, key) end)
    if not ok then Page.Fail(reason) end
    return ok
end
-- The Spell list's list-wide actions, each with its Undo line.
function Page.ClearWithUndo(slot)
    local label = Page.ClearLabel(slot)
    local text = label == "Remove all spells" and format(Tr("Removed every spell from %s."), Page.BarName(slot))
        or label == "Restore default spells" and format(Tr("%s is back to its default spells."), Page.BarName(slot))
        or label == "Restore raid essentials" and format(Tr("%s is back to its raid essentials."), Page.BarName(slot))
        or label == "Restore spec defaults" and format(Tr("%s is back to its spec defaults."), Page.BarName(slot))
        or format(Tr("%s follows Blizzard's list again."), Page.BarName(slot))
    if Page.SharedList(slot) then text = format(Tr("Removed every spell from %s for all specializations."), Page.BarName(slot)) end
    local ok, reason = Page.WithUndo(text, LIST_KEYS, function() return Page.ClearList(slot) end)
    if not ok then Page.Fail(reason) end
    return ok
end
function Page.ImportBlizzardWithUndo(pasted)
    local ok, reason = Page.WithUndo(Tr("Imported Blizzard's cooldown layout for this specialization."), LIST_KEYS,
        function() return Page.ImportBlizzard(pasted) end)
    if not ok then Page.Fail(reason) end
    return ok
end
function Page.RestoreWithUndo()
    local count = Page.HiddenCount()
    local ok, reason = Page.WithUndo(format(Tr("Brought back the removed spells (%d)."), count), LIST_KEYS, Page.RestoreHidden)
    if not ok then Page.Fail(reason) end
    return ok
end
local function CopiedText(added, specs, skipped)
    if skipped and skipped > 0 then
        return format(Tr("Copied %d entries to %d other specializations. %d destinations were full and could not accept every entry."), added, specs, skipped)
    end
    return format(Tr("Copied %d entries to %d other specializations."), added, specs)
end
function Page.CopyListWithUndo(slot)
    local ok, added = Page.WithUndo(CopiedText, LIST_KEYS, function() return Page.CopyListToSpecs(slot) end)
    if not ok then
        Page.Fail(added)
        return false
    end
    if added == 0 then
        Page.Note(Tr(Page.SharedList(slot) and "This shared group's list already applies to all specializations."
            or "Your other specializations have them already."))
    end
    return true
end
function Page.RunUndo()
    local undo = Page.undo
    Page.ClearNote()
    if undo then undo() end
end

------------------------------------------------------------------ bars
-- Replaced by CooldownManagerWorkspace.lua (loaded after this file), which shows the bar's tab.
function Page.ShowBar() end
function Page.Select(slot)
    if type(slot) ~= "string" or not CDM.SLOT_INDEX[slot] then return false end
    if Page.selected ~= slot then
        Page.CommitFocus()
        Page.selected = slot
        Page.ClosePopups()
    end
    Page.ShowBar(slot)
    P.Refresh()
    return true
end
-- New bars prefer a custom slot that was never named; a used slot that is off
-- is reused only when no fresh one is left (second result true).
function Page.FreeCustom(reserved)
    local reuse
    for i = 1, #SLOTS do
        local info = SLOTS[i]
        if info.custom and not (reserved and reserved[info.key]) and not Page.IsOn(info.key) then
            if P.Get(ID, KEYS[info.key].name) == "" then return info.key, false end
            reuse = reuse or info.key
        end
    end
    return reuse, reuse ~= nil
end
local DEFAULT_NAMES = { "Cooldowns %d", "Buffs %d", "Timers %d" }
Page.DefaultNames = DEFAULT_NAMES
-- A free bar that would sit exactly on another shown free bar moves down a
-- step, so several new bars never stack on one spot.
local function Occupied(slot, x, y)
    for i = 1, #SLOTS do
        local other = SLOTS[i].key
        local k = KEYS[other]
        if other ~= slot and Page.IsOn(other) and P.Get(ID, k.anchor) == FREE
            and P.Get(ID, k.x) == x and P.Get(ID, k.y) == y then return true end
    end
    return false
end
local function FreeSpot(slot, x, y)
    local low = RULES[KEYS[slot].y].min
    for _ = 1, #SLOTS do
        if not Occupied(slot, x, y) or y - 48 < low then break end
        y = y - 48
    end
    return x, y
end
-- Bars a saved layout attaches to the slot take its place there, as they do
-- while the bar is off, each further one a step lower.
local PLACE = { "anchor", "anchorFrame", "side", "gap", "x", "y" }
local function ReleasePlaces(slots, slot)
    local gone, count = slots[slot] or {}, 0
    for i = 1, #SLOTS do
        local other = SLOTS[i].key
        local place = slots[other]
        if other ~= slot and place and place.anchor == FREE + CDM.SLOT_INDEX[slot] then
            for _, suffix in ipairs(PLACE) do place[suffix] = gone[suffix] end
            if place.anchor == FREE + i then place.anchor = FREE end
            if place.y then place.y = place.y - 48 * count end
            count = count + 1
        end
    end
    return count > 0
end
-- The slot's saved layout of every specialization. An older build left them
-- behind when it deleted a bar, so even an unnamed slot may still hold some.
local function DropPositions(slot, values)
    local positions = CDM.Codec.DecodePositions(P.Get(ID, "positionsData"))
    local changed = false
    for spec, slots in pairs(positions.specs) do
        if ReleasePlaces(slots, slot) then changed = true end
        if slots[slot] then
            slots[slot], changed = nil, true
            if next(slots) == nil then positions.specs[spec] = nil end
        end
    end
    if changed then values.positionsData = CDM.Codec.EncodePositions(positions) end
end
-- A hidden bar has no screen rectangle. Never use its old offsets in a new coordinate system.
function Page.ApplyAnchor(values, slot, anchor)
    local k = KEYS[slot]
    values[k.anchor] = anchor
    if anchor == FREE and P.Get(ID, k.anchor) == FREE then return end
    local moved = S.CooldownManagerConvertAnchor and S.CooldownManagerConvertAnchor(slot, anchor)
    if type(moved) == "table" then for key, value in pairs(moved) do values[key] = value end end
    if slot == "ess" then values.essOnViewer = values.essOnViewer == true end
    values[k.x] = values[k.x] or CDM.PlaceDefault(values, k.x)
    values[k.y] = values[k.y] or CDM.PlaceDefault(values, k.y)
end
-- Bars attached to the slot stay where they are on screen; bars that send
-- their excess cooldowns to it keep them. The next bar in the slot is another bar.
local function ReleaseLinks(slot, values)
    local index = CDM.SLOT_INDEX[slot]
    for i = 1, #SLOTS do
        local other = SLOTS[i].key
        local k = KEYS[other]
        if other ~= slot and P.Get(ID, k.anchor) == FREE + index then
            Page.ApplyAnchor(values, other, FREE)
        end
        if other ~= slot and k.overflow and P.Get(ID, k.overflow) == CDM.OVERFLOW.OFF + index then
            values[k.overflow] = CDM.OVERFLOW.OFF
        end
    end
end
-- Undo also puts those links back.
local function SlotAndLinkKeys(slot)
    local keys = Page.SlotKeys(slot, true)
    for i = 1, #SLOTS do
        local k = KEYS[SLOTS[i].key]
        for _, key in ipairs({ k.anchor, k.x, k.y, k.overflow }) do keys[#keys + 1] = key end
    end
    if RULES.essOnViewer then keys[#keys + 1] = "essOnViewer" end
    return keys
end
-- A custom slot used before starts over as a new bar: settings back to
-- their defaults and its spells dropped from every specialization.
local function ResetSlot(slot, values)
    ReleaseLinks(slot, values)
    for _, key in pairs(KEYS[slot]) do
        local default = RULES[key].default
        if P.Get(ID, key) ~= default then values[key] = default end
    end
    local lists = CDM.Codec.DecodeLists(P.Get(ID, "listsData"))
    local changed = false
    for spec, destination in pairs(lists.autoBars or {}) do
        if destination == slot then lists.autoBars[spec], changed = nil, true end
    end
    if lists.shared and lists.shared[slot] then
        lists.shared[slot] = nil
        changed = true
    end
    for spec, slots in pairs(lists.specs) do
        if slots[slot] then
            slots[slot] = nil
            changed = true
            Prune(lists, spec)
        end
    end
    if changed then
        values.listsData = CDM.Codec.EncodeLists(lists)
        local spells = Page.DropCopies(lists)
        if spells then values.spellsData = CDM.Codec.EncodeSpells(spells) end
    end
    DropPositions(slot, values)
end
local function DefaultName(slot, kind)
    local number = tonumber(slot:sub(2))
    local name = Tr(DEFAULT_NAMES[kind]):format(number)
    return #name > RULES[KEYS[slot].name].maxLength and Tr("Bar %d"):format(number) or name
end
-- An empty name marks a free slot, so a bar whose name is cleared gets its first name back.
function Page.SetText(key, value)
    local slot = RULES[key].slot
    if value == "" and RULES[key].suffix == "name" and (P.Get(ID, key) ~= "" or Page.IsOn(slot)) then value = DefaultName(slot, Page.Kind(slot)) end
    return P.Set(ID, key, value)
end
function Page.NewBarValues(slot, kind, reused, values)
    local keys = KEYS[slot]
    values = values or {}
    if reused then ResetSlot(slot, values) else DropPositions(slot, values) end
    values[keys.on], values[keys.kind] = true, kind
    values[keys.name] = DefaultName(slot, kind)
    local anchor = values[keys.anchor] or P.Get(ID, keys.anchor)
    if anchor == FREE then
        local x, y = values[keys.x] or P.Get(ID, keys.x), values[keys.y] or P.Get(ID, keys.y)
        local nx, ny = FreeSpot(slot, x, y)
        if nx ~= x or ny ~= y then values[keys.x], values[keys.y] = nx, ny end
    end
    return values
end
-- A reused slot starts over; its old settings and spells come back with Undo.
function Page.AddBar(kind)
    if P.Combat() then return false end
    local slot, reused = Page.FreeCustom()
    if not slot then
        Page.Fail("All six custom bars are in use.")
        return false
    end
    kind = (kind == KIND.AURA_ICON or kind == KIND.AURA_BAR) and kind or KIND.COOLDOWN
    Page.CommitFocus()
    local ok
    local values = Page.NewBarValues(slot, kind, reused)
    -- Layouts an older build left on a fresh slot are dropped with an Undo too.
    if reused or values.positionsData then
        ok = Page.WithUndo(format(Tr("%s was reset for the new bar."), Page.BarName(slot)), SlotAndLinkKeys(slot),
            function() return P.SetMany(ID, values) end)
    else
        ok = P.SetMany(ID, values)
    end
    if ok then
        Page.Select(slot)
        Page.FocusName()
    end
    return ok
end
-- The name input of the selected custom bar takes the keyboard (a new or
-- renamed bar); Basics comes into view first.
function Page.FocusName()
    if P.Combat() or not Page.ui or not Page.SlotInfo(Page.selected).custom then return false end
    local ui = Page.ui
    if ui.looks then
        ui.mod.nav.Reveal(Page.Key("name"))
    else
        P.EnsureSectionContent(ui.sections.bars)
    end
    local input = ui.nameInputs and ui.nameInputs[Page.selected] or ui.nameInput
    if not (input and input.SetFocus) then return false end
    if not ui.looks then Page.FocusSection("bars") end
    input:SetFocus()
    if input.HighlightText then input:HighlightText() end
    return true
end
function Page.AskDeleteBar(slot)
    if P.Combat() or not Page.SlotInfo(slot).custom then return end
    Page.CommitFocus()
    P.Confirm("suite.cdm.deleteBar", format(Tr("Delete %s with its settings and its spells in every specialization?"),
        Page.BarName(slot)), function() Page.DeleteBar(slot) end, Tr("Delete"), Tr("Cancel"))
end
-- A custom bar goes back to a free slot: default settings, no name, off, and
-- its spells gone from every specialization. One history entry, with Undo.
function Page.DeleteBar(slot)
    if P.Combat() or not Page.SlotInfo(slot).custom then return false end
    Page.CommitFocus()
    local ok, reason = Page.WithUndo(format(Tr("Deleted %s."), Page.BarName(slot)), SlotAndLinkKeys(slot), function()
        local values = {}
        ResetSlot(slot, values)
        if next(values) == nil then return true end
        return P.SetMany(ID, values)
    end)
    if not ok then
        Page.Fail(reason)
        return false
    end
    if Page.selected == slot then
        local first = "ess"
        for i = 1, #SLOTS do
            if Page.IsOn(SLOTS[i].key) then
                first = SLOTS[i].key
                break
            end
        end
        Page.Select(first)
    end
    return true
end
-- Settings that make a bar what it is and where it sits never copy: name,
-- type, attachment, position and how it grows.
Page.COPY_SKIP = { on = true, name = true, kind = true, anchor = true, anchorFrame = true, side = true, gap = true, x = true, y = true,
    vertical = true, grow = true, align = true, centerFirst = true, shareContents = true,
    followCursor = true, mouseX = true, mouseY = true, emptyX = true, emptyY = true }
-- Overflow is a link to another bar. A receiving bar cannot forward its
-- icons, and copying a link onto its own destination would create a loop.
function Page.CanCopyOverflow(to, value)
    if value == CDM.OVERFLOW.OFF then return true end
    local incoming = CDM.SLOT_INDEX[to] + CDM.OVERFLOW.OFF
    if value == incoming then return false end
    local target = SLOTS[value - CDM.OVERFLOW.OFF]
    if not target or Page.Kind(target.key) ~= KIND.COOLDOWN
        or P.Get(ID, KEYS[target.key].overflow) ~= CDM.OVERFLOW.OFF then return false end
    for _, slot in ipairs(SLOTS) do
        local key = KEYS[slot.key].overflow
        if slot.key ~= to and key and Page.Kind(slot.key) == KIND.COOLDOWN and P.Get(ID, key) == incoming then return false end
    end
    return true
end
-- Changing fill axis can move the growth edge. The converted offsets belong to the same Undo.
function Page.CopyFill(slot, values, keys)
    local axis = values[KEYS[slot].fillAxis]
    local convert = S.CooldownManagerConvertFill
    local offsets = axis and convert and convert(slot, axis)
    if not offsets then return end
    for key, value in pairs(offsets) do
        if values[key] == nil then keys[#keys + 1] = key end
        values[key] = value
    end
end

function Page.CopyBarSettings(from, to)
    if P.Combat() or from == to or not (KEYS[from] and KEYS[to]) then return false end
    local values, keys = {}, {}
    -- The batch also replaces the cooldown display mode. Filter against the
    -- source mode so an icon-to-timer copy includes the new timer's dimensions.
    local takesMode = Page.Kind(from) == KIND.COOLDOWN and Page.Kind(to) == KIND.COOLDOWN
        and Page.Relevant(from, "cooldownDuration") and Page.Relevant(to, "cooldownDuration")
    for suffix, key in pairs(KEYS[to]) do
        local source = KEYS[from][suffix]
        if source and not Page.COPY_SKIP[suffix] and Page.Relevant(to, suffix, takesMode) and Page.Relevant(from, suffix) then
            local value = P.Get(ID, source)
            if P.Get(ID, key) ~= value and (suffix ~= "overflow" or Page.CanCopyOverflow(to, value)) then
                values[key], keys[#keys + 1] = value, key
            end
        end
    end
    if #keys == 0 then
        Page.Note(format(Tr("%s already looks like %s."), Page.BarName(to), Page.BarName(from)))
        return true
    end
    Page.CopyFill(to, values, keys)
    local label = M.HistoryStepLabel and P.CopyStepLabel(ID, values, Page.BarName(to))
    local ok, reason = Page.WithUndo(format(Tr("%s now uses the settings of %s."), Page.BarName(to), Page.BarName(from)),
        keys, function() return P.SetMany(ID, values, label) end)
    if not ok then Page.Fail(reason) end
    return ok
end
-- Reset keeps identity and a free bar's place; attachment conversion may move the bar.
local RESET_KEEP = { on = true, name = true, kind = true, x = true, y = true, shareContents = true }
function Page.ResetBar(slot)
    if P.Combat() then return false end
    local k = KEYS[slot]
    local ok, reason = Page.WithUndo(format(Tr("Reset the settings of %s."), Page.BarName(slot)), Page.SlotKeys(slot),
        function()
            local values = {}
            for suffix, key in pairs(k) do
                if not RESET_KEEP[suffix] then values[key] = RULES[key].default end
            end
            Page.ApplyAnchor(values, slot, values[k.anchor])
            Page.HoldPlace(values, slot)
            return P.SetMany(ID, values)
        end)
    if not ok then Page.Fail(reason) end
    return ok
end
-- "Reset this bar" (Layout and the bar actions) asks first.
function Page.AskResetBar(slot)
    P.Confirm("suite.cdm.resetBar", format(Tr("Reset %s to its defaults? Name, type and spells stay."), Page.BarName(slot)),
        function() Page.ResetBar(slot) end, Tr("Reset"), Tr("Cancel"))
end
-- Settings the runtime writes itself into fresh ones a frame later (Settings.lua PersistCapture): the specialization's
-- layout, Blizzard's place for Essential, a talent group's first lists. They are no change since, unless marked as edited.
local RESET_SETTLES = { positionsData = true, captured = true, essOnViewer = true, [KEYS.ess.x] = true, [KEYS.ess.y] = true,
    listsData = true, spellsData = true }
-- The page's Reset (Menu2's toolbar, Menu/Register.lua, which owns the
-- confirmation and the one history entry): everything of the module back
-- to the catalog defaults, settings, every specialization's spell lists and
-- every spell's options, with an Undo line on the page.
function Page.ResetModule()
    if P.Combat() then return false end
    local keys = {}
    for key in pairs(RULES) do keys[#keys + 1] = key end
    return Page.WithUndo(Tr("Cooldown Manager was reset: settings, spell lists and spell options."), keys,
        function() return S.Reset(ID) == true end, RESET_SETTLES)
end
function Page.SetBarEnabled(slot, enabled)
    local key = KEYS[slot].on
    if enabled and not P.Get(ID, "enabled") then
        return P.SetMany(ID, { enabled = true, [key] = true })
    end
    return P.Set(ID, key, enabled)
end

function Page.EnableBar(slot)
    if P.Combat() or not Page.SlotInfo(slot).custom then return false end
    Page.CommitFocus()
    local ok = Page.SetBarEnabled(slot, true)
    if ok then
        Page.Select(slot)
    end
    return ok
end
-- New bars by type, then custom bars that are off but were named before.
local addValues = {}
local function AddValue(n, value, text, header)
    local item = addValues[n] or {}
    addValues[n] = item
    item.value, item.text, item.header, item.translate, item.tooltip = value, text, header, nil, nil
    -- Bar names are already translated (or typed by the player).
    if not header and type(value) == "string" then item.translate = false end
    return n
end
local function AddPicked(value)
    if type(value) == "string" then Page.EnableBar(value) else Page.AddBar(tonumber(value) or 1) end
end
function Page.OpenAddBar(owner)
    if P.Combat() then return false end
    local free, reused = Page.FreeCustom()
    if not free then
        Page.Fail("All six custom bars are in use.")
        return false
    end
    if not (W.OpenDropdown and owner) then return Page.AddBar(1) end
    -- Every slot was used: a new bar starts one of them over, and says which.
    local old = reused and Page.BarName(free) or nil
    local n = 0
    for kind = 1, #KIND_NAMES do
        n = AddValue(n + 1, kind, KIND_NAMES[kind])
        if old then
            local item = addValues[n]
            item.text, item.translate = format(Tr("%s (replaces %s)"), Tr(KIND_NAMES[kind]), old), false
            item.tooltip = format(Tr("Replaces %s: its settings and its spells in every specialization."), old)
        end
    end
    local headed = false
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        if SLOTS[i].custom and not Page.IsOn(slot) and P.Get(ID, KEYS[slot].name) ~= "" then
            if not headed then
                n = AddValue(n + 1, "header", "Turn a bar back on", true)
                headed = true
            end
            n = AddValue(n + 1, slot, Page.BarName(slot))
        end
    end
    for i = n + 1, #addValues do addValues[i] = nil end
    Page.dropdownOpen = true
    return W.OpenDropdown(owner, addValues, nil, AddPicked)
end

-- Bar actions: right-click on a bar chip, or "Bar actions" in Basics.
-- One flat list (Menu2 lists do not nest): the actions, then the bars whose
-- settings can be copied onto this one.
local barMenu, COPY_VALUE, COPY_FROM = {}, {}, {}
for i = 1, #SLOTS do
    local key = SLOTS[i].key
    COPY_VALUE[key] = "copy:" .. key
    COPY_FROM[COPY_VALUE[key]] = key
end
local function MenuItem(n, value, text)
    local item = barMenu[n] or {}
    barMenu[n] = item
    item.value, item.text, item.header, item.translate, item.disabled, item.tooltip = value, text, nil, nil, nil, nil
    item.destructive = nil
    return item
end
-- The same compact picker is used by the bar header and by a single section.
-- The bar that opened the menu can be different from the one selected for editing.
local function ConfirmBar(from, to)
    local owner = Page.selected
    P.Confirm("suite.cdm.copyBar", format(Tr("Replace the settings of %s with those of %s? Name, type and position stay."),
        Page.BarName(to), Page.BarName(from)), function()
            if Page.selected == owner and Page.Listed(from) and Page.Listed(to) then
                Page.CopyBarSettings(from, to)
            end
        end, Tr("Replace"), Tr("Cancel"))
end
local copyState = {}
local function Caption(key)
    if key == "all" then return Tr("All compatible bars") end
    return Page.ShortName(key)
end
local function MakeCopy()
    local targets = {}
    for _, slot in ipairs(SLOTS) do targets[#targets + 1] = slot.key end
    targets[#targets + 1] = "all"
    return M.UnitSectionsShared.MakeScopeCopyPopup(nil, {
        controlDomain = "suite", controlPageKey = Page.PAGE, controlPath = "cooldownManager.copy",
        copyTitle = Tr("Cooldown manager"), targets = targets, categories = {}, scopes = {},
        dynamicLabels = true, sourceLabel = Caption, targetLabelText = Caption,
        sourceKey = function() return copyState.slot end,
        fixedSetting = function()
            local spec = copyState.spec
            return Tr(spec and (spec.title or spec.label) or "Settings")
        end,
        isTargetVisible = function(key) return copyState.targets[key] == true end,
        selectedTarget = function() return copyState.target end,
        onTargetClick = function(key) copyState.target = key end,
        runLabel = "Copy selected", note = "Positions stay unchanged.",
        onRun = function(api, panel)
            local from, to = api.source, api.target
            if P.Combat() or not (from and to and from ~= to and Page.Listed(from)) then return end
            if copyState.spec then
                if not Page.CopySection(copyState.spec, from, to) then return end
            elseif to ~= "all" and Page.Listed(to) then
                ConfirmBar(from, to)
            end
            panel:Hide()
        end,
    })
end
function Page.OpenSettingsCopy(anchor, slot, spec)
    if not M.CopyDialog then return Page.OpenBarMenu(anchor, slot) end
    if P.Combat() or not (anchor and slot and Page.Listed(slot)) then return end
    local targets, first = {}, nil
    if spec then
        for _, item in ipairs(Page.SectionTargets(slot)) do
            targets[item.value] = true
            if item.value ~= "all" then first = first or item.value end
        end
    else
        for _, item in ipairs(SLOTS) do
            if item.key ~= slot and Page.Listed(item.key) then
                targets[item.key], first = true, first or item.key
            end
        end
    end
    if not first then return end
    copyState.slot, copyState.spec, copyState.targets, copyState.target = slot, spec, targets, first
    copyState.popup = copyState.popup or MakeCopy()
    if not anchor._msufSuiteCopyClose then
        anchor._msufSuiteCopyClose = true
        anchor:HookScript("OnHide", function(self)
            if copyState.anchor == self then copyState.popup.Hide() end
        end)
    end
    copyState.anchor = anchor
    copyState.popup.Show(anchor, not spec)
    Page.settingsCopy = copyState.popup.GetPopup()
end

local function HomeActions(n, slot)
    local ui = Page.ui
    Page.menuHome = nil
    if not (ui and ui.looks and ui.scope == slot) then return n end
    local home = P.CooldownManagerHomesData.byKey[ui.inspectedKey]
    if not home or home.shared or home.key == "spells" then return n end
    Page.menuHome = home
    n = n + 1
    MenuItem(n, "sectionReset", format(Tr("Reset %s"), Tr(home.label))).translate = false
    local targets = Page.SectionTargets(slot)
    if #targets > 1 then
        n = n + 1
        if M.CopyDialog then
            MenuItem(n, "sectionCopy", format(Tr("Copy %s to"), Tr(home.label)) .. "…").translate = false
            return n
        end
        local header = MenuItem(n, "section", format(Tr("Copy %s to"), Tr(home.label)))
        header.header, header.translate = true, false
        for _, target in ipairs(targets) do
            n = n + 1
            MenuItem(n, "section:" .. target.value, target.text).translate = target.translate
        end
    end
    return n
end
local function ResetHome(home, slot)
    if Page.selected ~= slot then return end
    local rules = {}
    for _, suffix in ipairs(home.suffixes) do
        if suffix ~= "name" and suffix ~= "kind" and suffix ~= "on" and Page.Relevant(slot, suffix, true) then
            rules[#rules + 1] = RULES[KEYS[slot][suffix]]
        end
    end
    return P.ResetRules(ID, rules, nil, nil, Page.ResetMove)
end
local function BarPicked(value)
    local slot = Page.menuSlot
    if P.Combat() or not (slot and KEYS[slot]) then return end
    local from, home = COPY_FROM[value], Page.menuHome
    local target = home and type(value) == "string" and value:match("^section:(.+)$")
    if Page.BarTool(value, slot, Page.menuOwner) then return end
    if value == "openCopy" or value == "sectionCopy" then
        Page.OpenSettingsCopy(Page.menuOwner, slot, value == "sectionCopy" and home or nil)
    elseif target then
        Page.CopySection(home, slot, target)
    elseif home and value == "sectionReset" then
        P.Confirm("suite.cdm.resetHome", format(Tr("Reset %s for %s?"), Tr(home.label), Page.BarName(slot)),
            function() ResetHome(home, slot) end, Tr("Reset"), Tr("Cancel"))
    elseif from then
        ConfirmBar(from, slot)
    elseif value == "show" then
        if Page.SlotInfo(slot).custom then Page.EnableBar(slot) else Page.SetBarEnabled(slot, true) end
    elseif value == "hide" then
        Page.SetBarEnabled(slot, false)
    elseif value == "rename" then
        Page.Select(slot)
        Page.FocusName()
    elseif value == "reset" then
        Page.AskResetBar(slot)
    elseif value == "delete" then
        Page.AskDeleteBar(slot)
    end
end
local RESET_TIP = "Keeps name, type and spells; resets attachment, side, gap and growth so attached bars sit flush."
function Page.OpenBarMenu(owner, slot)
    slot = slot or Page.selected
    if P.Combat() or not (W.OpenDropdown and owner and KEYS[slot]) then return false end
    local custom = Page.SlotInfo(slot).custom
    local on = P.Get(ID, "enabled") and Page.IsOn(slot)
    local n = 1
    MenuItem(n, on and "hide" or "show", on and "Hide this bar" or "Show this bar")
    if custom then
        n = n + 1
        MenuItem(n, "rename", "Rename this bar")
    end
    n = n + 1
    local free = P.Get(ID, KEYS[slot].anchor) == FREE and RULES[KEYS[slot].anchor].default == FREE
    MenuItem(n, "reset", "Reset this bar").tooltip =
        Tr(free and "Keeps its name, type and position." or RESET_TIP)
    if custom then
        n = n + 1
        local delete = MenuItem(n, "delete", "Delete this bar")
        delete.destructive = true
        delete.tooltip = Tr("Frees this custom bar: its settings and spells in every specialization; you can undo it.")
    end
    Page.menuOwner = owner
    n = Page.BarTools(slot, n, MenuItem)
    n = HomeActions(n, slot) + 1
    if M.CopyDialog then
        Page.menuOwner = owner
        MenuItem(n, "openCopy", "Copy…").tooltip =
            Tr("Copies look, size, text, effects and visibility; name, type and position stay.")
    else
        local header = MenuItem(n, "copy", "Copy settings from")
        header.header = true
        header.tooltip = Tr("Copies look, size, text, effects and visibility; name, type and position stay.")
        for i = 1, #SLOTS do
            local other = SLOTS[i].key
            if other ~= slot and Page.Listed(other) then
                n = n + 1
                local item = MenuItem(n, COPY_VALUE[other], Page.BarName(other))
                item.translate = false
            end
        end
    end
    for i = n + 1, #barMenu do barMenu[i] = nil end
    Page.menuSlot = slot
    Page.dropdownOpen = true
    return W.OpenDropdown(owner, barMenu, nil, BarPicked)
end
function Page.FocusSection(id)
    local ui = Page.ui
    if ui and ui.looks and ui.live then return Page.FocusHome(id) end
    local body = ui and ui.live and ui.sections[id]
    if not (body and W.FocusCollapsibleSection) then return false end
    return W.FocusCollapsibleSection(body, { persist = true, flash = true }) ~= false
end
-- Blizzard_CooldownViewer loads at startup on 12.1.0, 12.1.5 and WoW Forever.
function Page.CanOpenBlizzardSettings()
    return not P.Combat()
end
-- Blizzard's panel sits below the MSUF window, so the menu steps aside.
function Page.OpenBlizzardSettings()
    if not Page.CanOpenBlizzardSettings() then return false end
    if M.frame and M.frame.Hide then M.frame:Hide() end
    CooldownViewerSettings:TogglePanel()
    return true
end
