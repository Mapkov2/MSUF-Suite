local _, P = ...
-- Cooldown manager page, shared state and data: bar model, runtime access,
-- the sound catalog and entry names. List and per-spell edits (one history
-- entry per gesture) are in CooldownManagerLists.lua, bar edits and the note
-- line with its Undo in CooldownManagerBars.lua; the pooled editors (spell
-- tiles and picker in CooldownManagerWidgets.lua and CooldownManagerPicker.lua,
-- sound picker in CooldownManagerSounds.lua, per-spell popover in
-- CooldownManagerPopover.lua) build on the helpers exported here.
local Suite, S, T, Tr = P.Suite, P.S, P.T, P.Tr
local CDM = Suite.CDM
local KIND, FAMILY = CDM.KIND, CDM.FAMILY
local ID, PAGE = "cooldownManager", "suite_cooldownManager"

local RULES, SLOTS, KEYS = P.catalog[ID].rules, CDM.SLOTS, CDM.KEYS
local REF_KEYS = { KEYS.ess, KEYS.buf, KEYS.bar }
local QUESTION = 134400
local RUNTIME = "MSUF_Suite_CooldownManager"
local floor, min, format = math.floor, math.min, string.format

local Page = { popups = {}, inputs = {}, selected = "ess" }
P.CDMPage = Page
Page.ID, Page.PAGE = ID, PAGE
Page.QUESTION = QUESTION

function Page.ConfirmIconBorder(key, enable, apply)
    if P.Combat() then return false end
    local config = S.Config(ID)
    local prompt = enable and Tr("Icon skins require icon borders. Turn on the required borders and apply the skin?")
        or Tr("Turn off the icon border? Icon skins and Masque will stop applying to this bar.")
    P.Confirm("suite.cdm.iconBorder." .. key, prompt, function()
        if not P.Combat() and S.Config(ID) == config then apply() end
    end, Tr(enable and "Turn on" or "Turn off"), Tr("Cancel"))
    P.Refresh()
    return false
end

------------------------------------------------------------------ basics
-- The suite's secret check (MSUF_Suite/Core/Platform.lua, always loaded).
local Public = Suite.Public
Page.Public = Public
-- Runtime records are plain by contract. A protected field is treated as
-- missing instead of being tested; textures go straight to the texture sink.
local function Plain(value) if Public(value) then return value end end
local function EntryKey(entry)
    local key = type(entry) == "table" and entry.key
    if Public(key) and CDM.ValidEntryKey(key) then return key end
end
Page.Plain, Page.EntryKey = Plain, EntryKey
local function SetIcon(region, texture)
    if Public(texture) and not texture then texture = QUESTION end
    region:SetTexture(texture)
end
Page.SetIcon = SetIcon

local function Color(name, r, g, b)
    local color = T.colors and T.colors[name]
    if type(color) == "table" and type(color[1]) == "number" then return color[1], color[2], color[3] end
    return r, g, b
end
-- Theme colors with the page's fallbacks.
local function Accent() return Color("accent", 0.30, 0.74, 1.00) end
local function TextColor() return Color("text", 0.92, 0.94, 0.98) end
local function MutedColor() return Color("muted", 0.6, 0.65, 0.72) end
Page.Color, Page.Accent, Page.TextColor, Page.MutedColor = Color, Accent, TextColor, MutedColor

-- Spell and item names never go through the locale table: they are data, and
-- a protected value must not become a table key. Translated text takes the
-- same raw setter (P.SetTranslatedText).
Page.SetRaw = P.SetTranslatedText

function Page.SlotInfo(slot) return SLOTS[CDM.SLOT_INDEX[slot] or 1] end
function Page.Kind(slot)
    local info = Page.SlotInfo(slot)
    if info.custom then return P.Get(ID, KEYS[info.key].kind) end
    return info.kind
end
function Page.Family(slot) return Page.Kind(slot) == KIND.COOLDOWN and FAMILY.COOLDOWN or FAMILY.AURA end
function Page.IsOn(slot) return P.Get(ID, KEYS[slot].on) == true end
-- Bars the strip and the bar list keep in view: every bar that is on or
-- selected, the built-in bars, and custom bars that were set up (named).
function Page.Listed(slot)
    if slot == Page.selected or Page.IsOn(slot) or not Page.SlotInfo(slot).custom then return true end
    return P.Get(ID, KEYS[slot].name) ~= ""
end
-- The bar a bar is attached to (nil: placed freely or on a unit frame).
local function AnchorBar(slot)
    local anchor = P.Get(ID, KEYS[slot].anchor)
    local target = type(anchor) == "number" and anchor >= 2 and SLOTS[anchor - 1] or nil
    return target and target.key or nil
end
-- The saved attachments lead from `from` to `slot`: attaching `slot` to
-- `from` would close a loop, and the runtime places every bar of a loop
-- freely.
function Page.Follows(from, slot)
    local cursor = from
    for _ = 1, #SLOTS do
        if cursor == slot then return true end
        cursor = AnchorBar(cursor)
        if not cursor then return false end
    end
    return false
end
function Page.InLoop(slot)
    local first = AnchorBar(slot)
    return first ~= nil and Page.Follows(first, slot)
end
-- The runtime's attach chain, read from the saved settings: the first shown
-- bar up the chain, or nil plus the switched-off bar whose place this one
-- takes (a bar that is off hands its attachment on to its own target).
function Page.Chain(slot)
    local cursor, standIn = slot, nil
    for _ = 1, #SLOTS do
        local anchor = P.Get(ID, KEYS[cursor].anchor)
        local target = type(anchor) == "number" and anchor >= 2 and SLOTS[anchor - 1] or nil
        if not target or target.key == slot then return nil, standIn end
        if Page.IsOn(target.key) then return target.key end
        standIn, cursor = target.key, target.key
    end
    return nil, standIn
end
-- Every bar can be dragged (attached bars shift from their anchor) except
-- the Essential bar while it rides Blizzard's bar for MSUF and a bar that
-- takes the place of a switched-off bar.
function Page.Movable(slot)
    local movable = S.CooldownManagerMovable
    return not movable or movable(slot) ~= false
end
-- The module runs (live bars exist, the simulation can play).
function Page.Running()
    return S.states[ID].active == true
end
function Page.BarName(slot)
    local info = Page.SlotInfo(slot)
    if info.custom then
        local name = P.Get(ID, KEYS[info.key].name)
        if type(name) == "string" and name ~= "" then return name end
    end
    return Tr(info.title)
end
-- One name per bar type everywhere on the page: the bar type list, "+ Add
-- bar", summaries and notes. Type 3 draws timer bars ("Buff bars" stays the
-- name of the built-in bar that shows them).
local KIND_NAMES = { "Cooldown bar", "Buff icon bar", "Timer bar" }
Page.KIND_NAMES = KIND_NAMES
function Page.KindName(kind) return Tr(KIND_NAMES[kind] or KIND_NAMES[1]) end
function Page.Key(suffix) return KEYS[Page.selected][suffix] end
-- Why an entry cannot go to a bar of the other family (untranslated).
function Page.FamilyError(family)
    return family == FAMILY.COOLDOWN and "That bar shows buffs." or "That bar shows cooldowns."
end

-- A template suffix applies to a bar when that bar's kind declares it.
-- Custom timer bars keep extra icon rules. Built-in Buff bars also expose zoom.
local KIND3_EXTRA = {}
for _, suffix in ipairs({ "spacing", "zoom", "border", "borderTexture", "borderColor", "borderClass", "cdText", "cdSize", "cdX", "cdY", "cdLayer",
    "stackText", "stackSize", "stackPos", "stackX", "stackY", "stackLayer", "textTop" }) do
    if KEYS.c1[suffix] then KIND3_EXTRA[suffix] = true end
end
Page.KIND3_EXTRA = KIND3_EXTRA
-- Custom buff bars of both types keep the bar's glow style and tint: the
-- runtime styles their aura glows ("glow while active", stack glows) with
-- them. The built-in Buffs and Buff bars rows have none (default look).
local AURA_EXTRA = { glowStyle = true, glowTint = true, glowColor = true }
Page.AURA_EXTRA = AURA_EXTRA
local TIMER_FIELDS = { barWidth=true, barHeight=true, barTexture=true, barColor=true, barClass=true,
    barBgAlpha=true, barIcon=true, barIconSide=true, barName=true, barTime=true, barFill=true, barSmooth=true, fillAxis=true, barSpark=true }
local ICON_GRID = { perRow = true, vertical = true, align = true, size = true, height = true }
-- any: whether the bar's kind uses the suffix with either timer display (the static answer the search index needs).
function Page.Relevant(slot, suffix, any)
    local key = KEYS[slot] and KEYS[slot][suffix]
    if not key or RULES[key].hidden then return false end
    local kind = Page.Kind(slot)
    local function Timer(on) return any or (P.Get(ID, KEYS[slot].cooldownDuration) == true) == on end
    if suffix == "emptyX" or suffix == "emptyY" then
        local target = P.Get(ID, KEYS[slot].anchor)
        return any or (target and SLOTS[target - CDM.ANCHOR.FREE] ~= nil and not P.Get(ID, KEYS[slot].followCursor))
    end
    if suffix == "digitsOnly" then return kind == KIND.AURA_ICON or kind == KIND.COOLDOWN and Timer(false) end
    if suffix == "maxIcons" then return kind == KIND.COOLDOWN end
    if suffix == "laterPerRow" or suffix == "laterSize" then
        return kind == KIND.COOLDOWN and Timer(false)
    end
    -- Timer rows take their size from the bar width and height and stand one per line (Grid.lua Cells).
    if kind == KIND.COOLDOWN and ICON_GRID[suffix] then return Timer(false) end
    if suffix == "centerFirst" then return kind == KIND.AURA_ICON or kind == KIND.COOLDOWN and Timer(false) end
    if suffix == "barStacks" or suffix == "barStackMax" or suffix == "barStackEach" or suffix == "barStackMarks"
        or suffix:sub(1, 13) == "barStackColor" then return kind == KIND.AURA_BAR end
    if suffix == "barChargeSegments" or suffix == "barChargeDim" then return kind == KIND.COOLDOWN and Timer(true) end
    if kind == KIND.COOLDOWN and TIMER_FIELDS[suffix] then return Timer(true) end
    if not Page.SlotInfo(slot).custom or suffix == "name" or suffix == "kind" or suffix == "shareContents" then return true end
    if kind == KIND.AURA_BAR and KIND3_EXTRA[suffix] then return true end
    if (kind == KIND.AURA_ICON or kind == KIND.AURA_BAR) and AURA_EXTRA[suffix] then return true end
    local ref = REF_KEYS[kind] or REF_KEYS[1]
    return ref[suffix] ~= nil
end

-- Controls are built from custom bar 1's rules; keyFn points them at the
-- selected bar. A suffix the bar lacks keeps the template key; its gate below
-- keeps that control disabled.
local TEMPLATE_SUFFIX = {}
for suffix, key in pairs(KEYS.c1) do TEMPLATE_SUFFIX[key] = suffix end
function Page.KeyFn(key)
    local suffix = TEMPLATE_SUFFIX[key]
    if not suffix then return key end
    return KEYS[Page.selected][suffix] or key
end
-- A section reset writes only the selected bar's own keys: a suffix the bar
-- lacks resolves to nothing, so P.ResetRules skips it instead of resetting
-- custom bar 1's template key.
function Page.ResetKeyFn(key)
    local suffix = TEMPLATE_SUFFIX[key]
    if not suffix then return key end
    return KEYS[Page.selected][suffix]
end
-- Fading instead of hiding needs a rule that can hide the bar; mouseover and fade
-- time also act on its out-of-combat fade.
local HIDE_RULES = { "hideMounted", "hideVehicle", "hideResting", "hideSolo", "hideWorld", "hideFlying", "hideDead",
    "hideRaid", "hideParty", "hideNoTarget", "hideNoEnemy" }
local CONCEALS = { hiddenAlpha = "hide", hoverShow = "fade", fadeTime = "transition" }
function Page.Conceals(slot, how)
    local keys = KEYS[slot]
    if P.Get(ID, keys.vis) ~= CDM.VIS.ALWAYS then return true end
    for i = 1, #HIDE_RULES do
        if P.Get(ID, keys[HIDE_RULES[i]]) == true then return true end
    end
    local outside, normal = P.Get(ID, keys.oocAlpha) or 100, P.Get(ID, keys.alpha) or 100
    if how == "fade" and outside < normal or how == "transition" and outside ~= normal then return true end
    if how ~= "hide" and (outside > 0 or normal > 0) and Suite.HUDVisibility.CanDim(ID, how == "fade") then return true end
    return false, "Nothing hides or fades this bar."
end
-- A total cap at or below the first-row count leaves no later row.
function Page.LaterRowsReason(slot)
    if not Page.Relevant(slot, "laterPerRow") then return end
    local keys = KEYS[slot]
    local cap, first = P.Get(ID, keys.maxIcons), P.Get(ID, keys.perRow)
    if cap > 0 and cap <= first then
        return "Maximum icons prevents a second row. Raise the limit or set it to 0."
    end
end
local function NeedsSwitch(key)
    return false, Tr("Turn on \"%s\" to change this."):format(Tr(RULES[key].label)), key, false
end

-- Some choices have two parents or depend on the kind of the selected bar.
-- Never use the custom-bar template's saved values for these decisions.
local COUNTDOWN = { cdSize = true, cdX = true, cdY = true, cdLayer = true, textTop = true }
local STACKS = { stackSize = true, stackPos = true, stackX = true, stackY = true, stackLayer = true, textTop = true }
local LINES = { glowLines = true, glowThickness = true, glowSpeed = true }
local function NeedsOff(key)
    return false, Tr("Turn off \"%s\" to change this."):format(Tr(RULES[key].label)), key, true
end
local ART = { blackCooldown=true, blackNoCharges=true, itemQuality=true, keybind=true, range=true, usable=true, showAura=true,
    bling=true, flashColor=true, edge=true, chargeSwipe=true, chargeEdge=true, masque=true }
local STACK_STEP = { barStackColor=1, barStackColorAt2=1, barStackColor2=2, barStackColorAt3=2, barStackColor3=3 }
local function BarDependency(slot, suffix)
    local keys = KEYS[slot]
    if suffix ~= "on" and suffix ~= "name" and not Page.IsOn(slot) then return NeedsSwitch(keys.on) end
    if (suffix == "hoverShow" or suffix == "tooltips") and keys.followCursor and P.Get(ID, keys.followCursor) then
        return NeedsOff(keys.followCursor)
    end
    if ART[suffix] and keys.digitsOnly and P.Get(ID, keys.digitsOnly) and Page.Relevant(slot, "digitsOnly") then
        return NeedsOff(keys.digitsOnly)
    end
    if COUNTDOWN[suffix] then
        if not P.Get(ID, keys.cdText) then return NeedsSwitch(keys.cdText) end
        if Page.Relevant(slot, "barTime") and not P.Get(ID, keys.barTime) then return NeedsSwitch(keys.barTime) end
    end
    if STACKS[suffix] and Page.Kind(slot) == KIND.COOLDOWN and not P.Get(ID, keys.charges) then
        return NeedsSwitch(keys.charges)
    end
    if suffix == "readyResources" and not P.Get(ID, keys.readyGlow) and not P.Get(ID, keys.fullChargeGlow) then
        return NeedsSwitch(keys.readyGlow)
    end
    if suffix == "borderTexture" and Page.Relevant(slot, "digitsOnly") then -- icons, not timer rows
        local choice, Art = P.Get(ID, keys.iconShape), Suite.ShapeArt
        local shape = choice == 1 and Art.Follow(ID) or Suite.IconShapeIds[choice] or Suite.IconShapeIds[1]
        if not Art.FitsBorder(shape) then return false, "Border textures fit square and rounded icons.", keys.iconShape, "choice" end
    end
    local step = STACK_STEP[suffix]
    if step then
        return P.Get(ID, keys.barStackColorAt) > 0 and (step < 2 or P.Get(ID, keys.barStackColorAt2) > 0)
            and (step < 3 or P.Get(ID, keys.barStackColorAt3) > 0)
    end
    if LINES[suffix] then
        if Page.Relevant(slot, "glowStyle") and CDM.LINE_STYLES[P.Get(ID, keys.glowStyle)] then return true end
        if not P.Get(ID, keys.pandemic) then return NeedsSwitch(keys.pandemic) end
        return CDM.LINE_STYLES[P.Get(ID, keys.pandemicStyle)] == true
    end
    return true
end
local thresholds = { thresholdColor = "thresholdSeconds", urgentColor = "urgentSeconds", assistIconBorderColor = "assistIconBorder",
    assistIconBorderTexture = "assistIconBorder" }
local function ActiveCooldownUses(suffix)
    for _, info in ipairs(SLOTS) do
        local key = KEYS[info.key][suffix]
        if key and P.Get(ID, key) and Page.IsOn(info.key) and (suffix == "readyPulse" or Page.Kind(info.key) == KIND.COOLDOWN) then return true end
    end
    return false
end
P.Gates[ID] = function(rule)
    local threshold = thresholds[rule.key]
    if threshold then return P.Get(ID, threshold) > 0 end
    if rule.key == "keybindColor" or rule.key == "keybindStable" then
        -- The assisted icon uses the same lookup, but has its own text color.
        if rule.key == "keybindStable" and P.Get(ID, "assistIcon") and P.Get(ID, "assistIconKeybind") then return true end
        if ActiveCooldownUses("keybind") then return true end
        return NeedsSwitch(KEYS.ess.keybind)
    end
    if rule.key == "soundChannel" then
        if P.Get(ID, "muteSounds") == true then
            return NeedsOff("muteSounds")
        end
        return true
    end
    -- The pulse's own settings mean nothing while no bar pulses.
    if rule.key:find("^pulse") then
        if ActiveCooldownUses("readyPulse") then return true end
        return false, "Turn on \"Pulse ready cooldowns in the screen center\" for a bar first."
    end
    if not rule.suffix then return true end
    if not Page.Relevant(Page.selected, rule.suffix) then return false end
    local ok, reason, key, off = BarDependency(Page.selected, rule.suffix)
    if not ok then return false, reason, key, off end
    if rule.suffix == "masque" and not Suite.Client.IsAddOnLoaded("Masque") then return false, "Masque is not loaded." end
    if rule.suffix == "laterPerRow" or rule.suffix == "laterSize" then
        local reason = Page.LaterRowsReason(Page.selected)
        if reason then return false, reason, KEYS[Page.selected].maxIcons, "choice" end
    end
    local how = CONCEALS[rule.suffix]
    if how then return Page.Conceals(Page.selected, how) end
    return true
end

P.SearchPreparers[ID] = function(rule)
    if not rule.suffix or Page.Relevant(Page.selected, rule.suffix) then return end
    local fallback
    for _, slot in ipairs(SLOTS) do
        if Page.Relevant(slot.key, rule.suffix) then
            if Page.IsOn(slot.key) then return Page.Select(slot.key) end
            fallback = fallback or slot.key
        end
    end
    if fallback then Page.Select(fallback) end
end

-- Text inputs commit on blur. An input remembers the bar it was focused on,
-- and a bar switch commits the pending text first, so a typed name always
-- lands on the bar it was typed for.
local function InputFocusGained(self) self._cdmSlot = Page.selected end
local function InputFocusLost(self) self._cdmSlot = nil end
function Page.TrackInput(input)
    if not (input and input.HookScript) then return end
    input:HookScript("OnEditFocusGained", InputFocusGained)
    input:HookScript("OnEditFocusLost", InputFocusLost)
    Page.inputs[#Page.inputs + 1] = input
end
function Page.InputKey(input, key)
    local slot, suffix = input and input._cdmSlot, TEMPLATE_SUFFIX[key]
    local own = slot and suffix and KEYS[slot] and KEYS[slot][suffix]
    return own or Page.KeyFn(key)
end
function Page.CommitFocus()
    local inputs = Page.inputs
    for i = 1, #inputs do
        local input = inputs[i]
        if input.HasFocus and input:HasFocus() then input:ClearFocus() end
        input._cdmSlot = nil
    end
end

------------------------------------------------------------------ runtime access
-- Changes and resets use the same conversion when the optional runtime is loaded.
function Page.ConvertDirection(suffix, value, vertical, axis, slot)
    local convert
    if suffix == "grow" then convert = S.CooldownManagerConvertGrow
    elseif suffix == "vertical" then convert = S.CooldownManagerConvertVertical
    else convert = S.CooldownManagerConvertFill end
    return convert and convert(slot or Page.selected, value, vertical, axis)
end
-- A free bar's x/y count from its growth edge (Grid.lua Point). A reset that turns that edge converts them, so the bar
-- keeps its place in the same undo step, unless x/y are reset too or a new attachment already set them.
function Page.HoldPlace(values, slot)
    local k = KEYS[slot]
    if values[k.x] ~= nil or values[k.y] ~= nil then return end
    local function Turned(suffix)
        local key = k[suffix]
        local value = key and values[key]
        if value ~= nil and value ~= P.Get(ID, key) then return value end
    end
    local grow, vertical, axis = Turned("grow"), Turned("vertical"), Turned("fillAxis")
    -- Timer bars lie along their fill direction; Vertical turns icons only.
    if Page.Kind(slot) == KIND.AURA_BAR or k.cooldownDuration and P.Get(ID, k.cooldownDuration) then vertical = nil end
    local moved
    if grow ~= nil then moved = Page.ConvertDirection("grow", grow, vertical, axis, slot)
    elseif vertical ~= nil then moved = Page.ConvertDirection("vertical", vertical, nil, nil, slot)
    elseif axis ~= nil then moved = Page.ConvertDirection("fillAxis", axis, nil, nil, slot) end
    for key, value in pairs(moved or {}) do values[key] = value end
end

-- The runtime addon owns the spell catalog and the preview renderer. It loads
-- on page activation, never in combat, and only where the module can run;
-- until then its S.CooldownManager* exports are nil.
function Page.EnsureRuntime()
    if S.CooldownManagerBarEntries then return true end
    if Page.loadFailed or P.Combat() or not S.Availability(ID) then return false end
    if not Suite.Client.IsAddOnLoaded(RUNTIME) then
        local loaded, reason = C_AddOns.LoadAddOn(RUNTIME)
        if not loaded and not Suite.Client.IsAddOnLoaded(RUNTIME) then
            Page.loadFailed = Suite.Client.LoadReasonText(reason, Tr("not installed"))
        end
    end
    return S.CooldownManagerBarEntries ~= nil
end

function Page.Entries(slot, base)
    local get = S.CooldownManagerBarEntries
    local list = get and get(slot, nil, base)
    return type(list) == "table" and list or nil
end
-- Materializing a built-in preset may also bring in unclaimed Blizzard entries.
function Page.PickerUsesDefaults(slot)
    if not Page.SlotInfo(slot).builtin then return false end
    local spec, lists = Page.Spec(), Page.ListsView()
    local slots, replace = lists.specs[spec], lists.replace[spec]
    local list = slots and slots[slot]
    return (not list or list.inherit) and not (replace and replace[slot])
end
local function GroupContains(keys, key)
    for i = 1, #keys do if keys[i] == key then return true end end
end
-- Overlapping groups share one view of the bar, including implicit catalog entries.
function Page.UpdatePickerGroups(items, first, last, slot, picked, wasDefault, repaint)
    local on, rowIndex = nil, 0
    for i = first, last do
        local item = items[i]
        local keys, changed = item.keys
        if keys and (not picked or wasDefault and item.key ~= "totems" or GroupContains(keys, picked)) then
            local fresh = 0
            if item.key == "totems" then
                for j = 1, #keys do
                    if Page.WhereIs(keys[j]) ~= slot then fresh = fresh + 1 end
                end
            else
                if not on then
                    on = {}
                    local shown = Page.Entries(slot)
                    for j = 1, shown and #shown or 0 do on[EntryKey(shown[j]) or ""] = true end
                end
                for j = 1, #keys do
                    if not on[keys[j]] then fresh = fresh + 1 end
                end
            end
            changed = fresh ~= item.count
            item.count, item.slot = fresh, fresh == 0 and slot or nil
        elseif repaint and item.key == picked and item.slot ~= slot then
            item.slot, changed = slot, true
        end
        -- A typed ID keeps the filtered order, including section headers.
        if repaint and item.match then
            rowIndex = rowIndex + 1
            if changed then repaint(rowIndex, item) end
        end
    end
end
function Page.Catalog(family)
    local get = S.CooldownManagerCatalogEntries
    local list = get and get(family)
    return type(list) == "table" and list or nil
end

function Page.CatalogUnavailable()
    local context = Page.TargetContext()
    local rows = context and context.bars[Page.selected]
    if context and context.catalogUnavailable and (not rows or #rows == 0) then
        return Tr("Log in on this character and specialization to load its cooldowns.")
    end
end

-- "Add new Blizzard buff bars here" (lists.autoBars, as the resolver routes it): the bar shows this one without listing it.
function Page.Collects(lists, spec, slot, key)
    if not lists.autoBars or lists.autoBars[spec] ~= slot or not Page.IsOn(slot) or Page.SharedList(slot)
        or Page.Kind(slot) ~= KIND.AURA_BAR then return false end
    for _, row in ipairs(Page.Catalog(FAMILY.AURA) or {}) do
        if EntryKey(row) == key then return row.buffBar == true end
    end
    return false
end

-- Why the spell editor is empty, or nil when it can edit.
function Page.EditorBlocked()
    local ok, reason = S.Availability(ID)
    if not ok then return Suite.StatusText(reason or "Unavailable on this client", Tr) end
    if not S.CooldownManagerBarEntries then
        if Page.loadFailed then return format(Tr("Cannot load %s: %s"), Tr("Cooldown Manager"), Page.loadFailed) end
        if Suite.Client.IsAddOnLoaded(RUNTIME) then return Tr("Cooldown Manager needs an update. Reload the interface.") end
        return Tr("Open this page out of combat to load Cooldown Manager.")
    end
    local spec, name = Page.Spec()
    if not spec then return Tr("Your specialization is not known yet.") end
    return nil, spec, name
end

-- Bind direct ID edits to the specialization which owned the focused field.
function Page.MultiDotInput(ctx, parent, y, width, sectionId, plus)
    local rule = RULES.multiDotSpells
    local input, owner
    local info = Page.Label(parent, "GameFontHighlightSmall", "", "muted")
    info:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y - 84)
    info:SetWidth(width)
    info:SetWordWrap(false)
    info:SetJustifyH("LEFT")
    local function Get()
        return table.concat({ CDM.MultiDotIDs(P.Get(ID, rule.key), owner or Page.Spec()) }, ", ")
    end
    local function Set(value)
        if P.Combat() then return end
        local spec = owner or Page.Spec()
        local updated = CDM.SetMultiDotIDs(P.Get(ID, rule.key), spec, value or "")
        if not updated then
            info:SetText(Tr("Enter up to six different debuff IDs, separated by commas."))
            return
        end
        for _, id in ipairs({ CDM.MultiDotIDs(updated, spec) }) do
            local spell = C_Spell.GetSpellName(id)
            if not Public(spell) or type(spell) ~= "string" or spell == "" then
                info:SetText(Tr("Unknown spell ID. Check the debuff IDs."))
                return
            end
        end
        return P.Set(ID, rule.key, updated)
    end
    input = P.M.BindTextInputAt(ctx, parent, Tr(rule.label), 16, y, width, Get, Set, true,
        P.Meta(PAGE, ID, rule.key, "setting", sectionId))
    input:SetHeight(P.T.controlHeights.input)
    input:HookScript("OnEditFocusGained", function() owner = Page.Spec() end)
    input:HookScript("OnEditFocusLost", function() owner = nil end)
    P.M.AddTooltip(input, Tr(rule.label), Tr(rule.tooltip), { hook = true })
    input.dotAdd, input.dotPreset = Page.DotControls(parent, y, width, plus)
    P.GateControls(ctx, ID, { { rule = rule, widget = input } })
    P.M.TrackRefresh(ctx, function()
        if P.Combat() then return end
        local spec, name = Page.Spec()
        local ids = { CDM.MultiDotIDs(P.Get(ID, rule.key), spec) }
        input.dotAdd:SetEnabled(spec ~= nil and #ids < CDM.MAX_DOTS)
        input.dotPreset:SetEnabled(CDM.MultiDotPreset(spec) ~= nil)
        if plus then
            info:SetText(#ids == 0 and Tr("No DoTs selected") or name or "")
            return
        end
        for i, id in ipairs(ids) do
            local spell = Page.Plain(C_Spell.GetSpellName(id))
            ids[i] = type(spell) == "string" and spell or tostring(id)
        end
        local line = #ids > 0 and table.concat(ids, "  /  ") or Tr("No DoTs selected")
        info:SetText(name and (name .. "  ·  " .. line) or line)
    end)
    return input
end

function Page.Spec()
    local get = S.CooldownManagerSpec
    if get then
        local id, name, icon = get()
        if Public(id) and type(id) == "number" and id > 0 then
            return id, Public(name) and type(name) == "string" and name or nil, Public(icon) and icon or nil
        end
    end
    local index = C_SpecializationInfo.GetSpecialization()
    if not Public(index) or type(index) ~= "number" or index < 1 then return nil end
    local id, name, _, icon = C_SpecializationInfo.GetSpecializationInfo(index)
    if not Public(id) or type(id) ~= "number" or id <= 0 then return nil end
    -- WoW Forever's active talent group, as the runtime keys it.
    return CDM.PlayerSpecKey(id), Public(name) and type(name) == "string" and name or nil, Public(icon) and icon or nil
end

function Page.ClassSpecs(out)
    local count = GetNumSpecializations()
    if not Public(count) or type(count) ~= "number" then return out end
    for i = 1, min(count, 6) do
        local id = C_SpecializationInfo.GetSpecializationInfo(i)
        if Public(id) and type(id) == "number" and id > 0 then out[#out + 1] = id end
    end
    return out
end

local Media = Suite.SharedMedia
Page.Media = Media
function Page.PlaySound(value)
    if type(value) ~= "string" or value == "" then return end
    local played
    if S.CooldownManagerPlaySound then
        played = S.CooldownManagerPlaySound(value)
    else
        local name = value:match("^lsm:(.+)$")
        local lsm = name and Media()
        local path = lsm and lsm.Fetch and lsm:Fetch("sound", name, true)
        -- PlaySoundFile is not referenced in Blizzard's UI source, so it is checked.
        if path and type(_G.PlaySoundFile) == "function" then played = _G.PlaySoundFile(path, "Master") end
    end
    if played ~= true then Page.Fail("This sound could not be played. It may be unavailable.") end
    return played == true
end
-- Blizzard's Cooldown Manager sound list, read only: CooldownViewerSoundData
-- maps Enum.CooldownViewerSoundCategory values to { soundEnum, soundKitID,
-- text } rows. Built once per table; the kits play as "kit:<soundKitID>".
local kitSounds = { groups = {}, names = {} }
local function CategoryTitle(id)
    -- Blizzard_CooldownViewer defines it at startup on 12.1.0, 12.1.5 and Forever.
    local key
    for name, value in pairs(Enum.CooldownViewerSoundCategory) do
        if value == id and type(name) == "string" then key = name end
    end
    if not key then return format(Tr("Category %d"), id) end
    local text = _G["COOLDOWN_VIEWER_SETTINGS_SOUND_ALERT_CATEGORY_" .. key:upper()]
    if type(text) == "string" and text ~= "" then return text end
    -- "War2" reads "War 2", "ShortSounds" reads "Short Sounds".
    return (key:gsub("(%l)(%u)", "%1 %2"):gsub("(%a)(%d)", "%1 %2"))
end
local function KitGroup(id, rows)
    local group = { title = CategoryTitle(id) }
    for i = 1, #rows do
        local row = rows[i]
        local kit = type(row) == "table" and row.soundKitID or nil
        if type(kit) == "number" and kit > 0 and kit < 2147483648 and kit == floor(kit) then
            local text = row.text
            if type(text) ~= "string" or text == "" then text = format(Tr("Sound kit %s"), format("%d", kit)) end
            group[#group + 1] = { value = "kit:" .. format("%d", kit), text = text }
            kitSounds.names[kit] = text
        end
    end
    return group
end
function Page.BlizzardSounds()
    local data = CooldownViewerSoundData
    if kitSounds.data == data then return kitSounds end
    local groups, ids = kitSounds.groups, {}
    for i = #groups, 1, -1 do groups[i] = nil end
    for kit in pairs(kitSounds.names) do kitSounds.names[kit] = nil end
    for id, rows in pairs(data) do
        if type(id) == "number" and type(rows) == "table" then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for i = 1, #ids do
        local group = KitGroup(ids[i], data[ids[i]])
        if #group > 0 then groups[#groups + 1] = group end
    end
    kitSounds.data = data
    return kitSounds
end
function Page.SoundLabel(value)
    if type(value) ~= "string" or value == "" then return Tr("None") end
    local name = value:match("^lsm:(.+)$")
    if name then
        local lsm = Media()
        local path = lsm and lsm.Fetch and lsm:Fetch("sound", name, true)
        if not path then return format(Tr("The sound %s is unavailable."), name) end
        return name
    end
    local kit = value:match("^kit:(%d+)$")
    if kit then
        return Page.BlizzardSounds().names[tonumber(kit)] or format(Tr("Sound kit %s"), kit)
    end
    local file = value:match("^file:(%d+)$")
    return file and format(Tr("Sound file %s"), file) or value
end
function Page.Identity(key)
    local kind, number = CDM.EntryKind(key), CDM.EntryID(key)
    if kind == "b" then return Tr("From Blizzard's Cooldown Manager") end
    if kind == "s" or kind == "m" then return format(Tr("Spell %d"), number) end
    if kind == "i" then return format(Tr("Item %d"), number) end
    if kind == "e" then return format(Tr("Equipment slot %d"), number) end
    if kind == "t" then return format(Tr("Totem slot %d"), number) end
    if kind == "a" then
        local group = CDM.AURA_GROUPS[number]
        return group and Tr(group.name) or format(Tr("Buff %d on you"), number)
    end
    if kind == "g" then return format(Tr("External defensive %d cast by you"), number) end
    return format(Tr("Debuff %d on your target"), number)
end
