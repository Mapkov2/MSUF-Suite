local _, P = ...
local Page, S, Tr = P.CDMPage, P.S, P.Tr
local CDM, ID = P.Suite.CDM, Page.ID
local KEYS, KIND, rules = CDM.KEYS, CDM.KIND, P.catalog[ID].rules
-- Which situation of the preview shows which setting. A changed setting puts
-- the canvas into its situation at once (Page.MatchSample); the runtime holds
-- it there (PreviewStates.lua). Settings without a picture say their new value
-- in the line above the canvas.
local REST = "rest"
-- A situation, its chip (standard chips: Column.lua) and what follows the
-- chip's label, then the settings it shows: of a bar or spell, of all bars.
-- When two settings change together the upper situation wins.
local STATES = {
    { "pandemic", "Refresh highlight", "", "pandemic pandemicStyle pandemicColor pandemicSize" },
    { "ending", "Countdown", "", "threshold thresholdColor tenthsSeconds",
        "thresholdSeconds thresholdColor tenthsSeconds urgentSeconds urgentColor" },
    { "unmet", "Conditions not met", "", "formRule requireSpell1 requireSpell2 requireSpell3 "
        .. "excludeSpell1 excludeSpell2 excludeSpell3" },
    { "missing", "Missing", "", "showMissing missingGlow keepSlots" },
    { "buff", "Buff on the icon", "", "showAura auraCountdown replaceAura itemAura auraSwipeColor activeBorder auraGlow stackGlow stackGlowOp "
        .. "stackIcon stackIconOp stackIconFile stackColorAt stackColor" },
    { "alert", nil, nil, "procGlow" },
    { "range", nil, nil, "range rangeColor" },
    { "spent", "Charges", " 0", "hideNoCharges" },
    { "recharge", "Charges", "", "charges chargeSwipe chargeEdge blackNoCharges hideAvailableCharges barChargeSegments barChargeDim" },
    { "stock", "Item count", " 0", "hideOutOfStock" },
    { "power", "Resources", " 0", "usable readyResources readyMode powerAlpha powerDesat usableOnly" },
    { "gcd", "Global cooldown", "", "showGCD", "showGCD" },
    { "kick", "Interrupts", "", "kickMark" },
    { "assist", "Next spell", "", "assist" },
    { "press", "Pressed", "", "", "pressFeedback" },
    { "new", "Animation", "", "", "animateNewIcons" },
    { "gaps", "Empty slots", "", "reserve cooldownFixed" },
    { "combat", nil, nil, "itemCountRest maxIcons" },
    { "hover", "Mouseover", "", "hoverShow" },
    { "hidden", "Hidden", "", "hiddenAlpha fadeTime hideMounted hideVehicle hideResting hideSolo hideWorld hideFlying hideDead"
        .. " hideRaid hideParty hideNoTarget hideNoEnemy" },
    { "ooc", "Out of combat", "", "vis oocAlpha", "readyGlowCombat allGlowsCombat" },
    { "incombat", "In combat", "", "alpha" },
    { "anchor", "Attachment", "", "anchor anchorFrame side gap" },
    { "rows", "Rows", "", "grow align laterPerRow laterSize" },
    { "cooldown", nil, nil, "blackCooldown hideCooling coolingGlow desat cdAlpha activeSeconds cooldownDuration digitsOnly cdText timeText "
        .. "cdSize cdX cdY cdLayer textTop swipe swipeAlpha swipeColor swipeClass edge "
        .. "barTexture barColor barClass barBgAlpha barTime barFill fillAxis barSpark",
        "cdColor font fontOutline fontRendering fontShadow fontShadowOpacity fontShadowDistance" },
    { "ready", nil, nil, "readyGlow fullChargeGlow readyAlpha usableColor hideReady procOnly" },
}
-- Visible in every situation; "direct" of a bar or spell, then of all bars.
local DIRECT = {
    "name kind shareContents emptyX emptyY followCursor mouseX mouseY size height spacing perRow vertical centerFirst zoom "
        .. "iconSkin iconShape showIconBorder border borderTexture borderColor borderClass itemQuality icon potionItem barText share shareMaster shareStyle "
        .. "stackText stackSize stackPos stackX stackY stackLayer "
        .. "keybind keybindSize keybindPos keybindBadge keybindBackground keybindBorder keybindPadding "
        .. "barWidth barHeight barIcon barIconSide barName barStacks barStackMax barStackEach barStackMarks",
    "stackColor keybindColor globalScale globalZoom globalBorderTexture uiShape raidEssentials "
        .. "assistIcon assistIconKeybind assistIconGCD assistIconSize assistIconAlpha assistIconBorder assistIconBorderTexture "
        .. "assistIconBorderColor assistIconZoom assistIconKeySize assistIconKeyPos",
}
-- Played once by the flash and pulse samples (CooldownManagerReady.lua).
local PLAY = {
    "bling readyPulse readyTrigger flashStyle flashTime flashColor",
    "pulseSize pulseHold pulseMotion pulseName pulseCount",
}
-- Nothing on the canvas can show these: their value is written above it.
local NOTE = {
    "on x y strata layer tooltips masque overflow barSmooth formOutside auraUnit timerDuration timerSpell totemCoverage totemPulse "
        .. "sound lossSound usedSound chargeSound castSound procSound overrideSound overrideSoundSpell castUnit castAny tts ttsText "
        .. "actionGlowSpell actionGlowMode actionGlowUnit actionGlowRequireSpell actionAuraDisplay actionAuraGlow actionUsableGlow "
        .. "glowWithout glowHealth glowAbove glowHero",
    "enabled specPositions potionStockIcon keybindStable soundChannel muteSounds blizzard pulseCombat pulseX pulseY "
        .. "assistIconX assistIconY assistIconVis assistIconAnchor "
        .. "multiDotEnabled multiDotSpells multiDotThreshold multiDotLimit multiDotLow multiDotRaid multiDotWorld "
        .. "multiDotDungeon multiDotStyle multiDotRefreshOnly multiDotLabels multiDotPlates multiDotWarning multiDotPandemic multiDotSize multiDotX multiDotY "
        .. "multiDotPractice multiDotGap multiDotLabelSize multiDotBarWidth multiDotCounter multiDotLabelGlow multiDotSide multiDotTimeSize "
        .. "multiDotBackground multiDotMissing multiDotBarColor multiDotWarnColor multiDotRingColor",
}
local LINES = { glowLines = true, glowThickness = true, glowSpeed = true }
-- Their situation depends on another choice (Choose).
local CHOSEN = "glowStyle glowTint glowColor glowLines glowThickness glowSpeed barStackColorAt barStackColor barStackColorAt2 "
    .. "barStackColor2 barStackColorAt3 barStackColor3"

-- setting -> its situation, false (visible anywhere), or a table above.
local own, shared, titles, rank
local function Fill(map, names, value)
    for name in (names or ""):gmatch("%S+") do map[name] = value end
end
local function Build()
    own, shared, titles, rank = {}, {}, {}, {}
    for i, row in ipairs(STATES) do
        Fill(own, row[4], row[1])
        Fill(shared, row[5], row[1])
        titles[row[1]], rank[row[1]] = row[2] and row, i
    end
    for i, map in ipairs({ own, shared }) do
        Fill(map, DIRECT[i], false)
        Fill(map, PLAY[i], PLAY)
        Fill(map, NOTE[i], NOTE)
    end
    Fill(own, CHOSEN, CHOSEN)
    for _, spec in ipairs(CDM.TEXT_STYLES) do
        if not spec.hidden then
            local sample = spec.totem and NOTE or spec.object and PLAY or spec.prefix == "cd" and "cooldown" or false
            Fill(shared, spec.fields, sample)
        end
    end
end
-- For the tests: every setting has its place here.
function Page.SampleMaps()
    if not own then Build() end
    return own, shared
end

------------------------------------------------------------------ the situation of one setting
-- What the spell (its own choice first) or the bar uses.
local function Value(slot, fields, name)
    if fields and fields[name] ~= nil then return fields[name] end
    local key = KEYS[slot][name]
    return key and P.Get(ID, key)
end
local function On(slot, fields, name)
    local value = Value(slot, fields, name)
    return value == true or type(value) == "number" and value > 0
end
-- Glow choices show on the glow that is on; the line options also belong to the refresh highlight.
local function Glow(slot, fields, name)
    if LINES[name] and not CDM.LINE_STYLES[Value(slot, fields, "glowStyle")] and On(slot, fields, "pandemic")
        and CDM.LINE_STYLES[Value(slot, fields, "pandemicStyle")] then return "pandemic" end
    if Page.Kind(slot) ~= KIND.COOLDOWN then
        return not On(slot, fields, "auraGlow") and On(slot, fields, "missingGlow") and "missing" or "buff"
    end
    if On(slot, fields, "procGlow") then return "alert" end
    if On(slot, fields, "readyGlow") or On(slot, fields, "fullChargeGlow") then return "ready" end
    if On(slot, fields, "coolingGlow") or On(slot, fields, "activeSeconds") then return "cooldown" end
    return On(slot, fields, "stackGlow") and "buff" or "alert"
end
local function Choose(name, slot, fields)
    local step = name:match("^barStackColor(.*)$")
    if not step then return Glow(slot, fields, name) end
    local at = P.Get(ID, KEYS[slot]["barStackColorAt" .. step:gsub("^At", "")])
    return type(at) == "number" and at > 0 and at or false
end
-- Situations every kind of bar can show, and those a running buff icon stands for.
local ANY = { rest = true, pandemic = true, ending = true, missing = true, new = true, unmet = true, incombat = true, ooc = true,
    hidden = true, hover = true, rows = true, anchor = true }
local RUNNING = { active = true, buff = true, cooldown = true, alert = true }
local function ForKind(kind, state)
    if not state or type(state) == "number" then return state end
    if kind == KIND.COOLDOWN then
        if state == "active" then return "buff" end
        return state ~= "missing" and state
    end
    if ANY[state] then return state end
    return kind == KIND.AURA_ICON and RUNNING[state] and "active"
end
-- The situation in which name shows, of a bar's setting in what its kind can show; false: in any.
local function StateOf(map, name, slot, fields)
    if not own then Build() end
    local state = map[name]
    if type(state) == "table" then return false end
    if state == CHOSEN then state = Choose(name, slot, fields) end
    if state == "hidden" and Value(slot, fields, name) == false then state = REST end
    if state == "anchor" and (P.Get(ID, KEYS[slot].anchor) == CDM.ANCHOR.FREE or P.Get(ID, KEYS[slot].followCursor)) then state = REST end
    if map == shared then return state or false end
    local kind = Page.Kind(slot)
    if name == "icon" and kind ~= KIND.COOLDOWN then state = "missing" end
    if name == "barFill" and kind == KIND.AURA_BAR then state = "ending" end
    return ForKind(kind, state) or false
end

------------------------------------------------------------------ in words
local function FieldText(field, value)
    if field.kind == "sound" then return Page.SoundLabel(value) end
    if field.kind == "bool" then return Tr(value and "On" or "Off") end
    if field.kind == "spell" then
        local spell = value and (CDM.TalentParts(value) or value)
        local name = spell and spell > 0 and C_Spell.GetSpellName(spell)
        return Page.Public(name) and name or spell and spell > 0 and tostring(spell) or Tr("None")
    end
    for _, item in ipairs(field.menu or {}) do
        if item.value == (value or 0) or item.value == 0 and value == field.zero then
            return item.translate == false and item.text or Tr(item.text)
        end
    end
    return type(value) == "number" and tostring(value) or Tr("Default")
end
local function Note(name, owner, slot, fields)
    if owner == "spell" then
        for _, field in ipairs(Page.FIELDS) do
            if field.key == name then
                return Tr(field.label) .. ": " .. FieldText(field, fields and fields[name])
            end
        end
        return nil
    end
    local key = owner == "shared" and name or KEYS[slot][name]
    if key == "multiDotSpells" then
        local ids = { CDM.MultiDotIDs(P.Get(ID, key), Page.Spec()) }
        local value = ids[1] and table.concat(ids, ", ") or Tr("No DoTs selected")
        return Tr("Multi-DoT") .. "  " .. value
    end
    local text = P.RuleValueText(ID, rules[key], P.Get(ID, key))
    return text and Tr(rules[key].label) .. ": " .. text
end

------------------------------------------------------------------ following the changes
-- The names that changed since the last look, and whose they are.
local names, owners, count = {}, {}, 0
local function Compare(last, name, value, owner, quiet)
    if last[name] == value then return end
    last[name] = value
    if quiet then return end
    count = count + 1
    names[count], owners[count] = name, owner
end
local function Look(ui, all, slot, key, fields)
    local seen = ui.sampleSeen
    local first = not seen
    if first then
        seen = { own = {}, shared = {}, spell = {} }
        ui.sampleSeen = seen
    end
    local other = first or seen.all ~= all or not all and seen.slot ~= slot
    local spell = other or seen.key ~= key
    seen.all, seen.slot, seen.key = all, slot, key
    count = 0
    if not all then
        for name, id in pairs(KEYS[slot]) do Compare(seen.own, name, P.Get(ID, id), "own", other) end
        for name in pairs(CDM.SPELL_FIELDS) do Compare(seen.spell, name, fields and fields[name], "spell", spell) end
    end
    for name in pairs(shared) do Compare(seen.shared, name, P.Get(ID, name), "shared", first) end
    if other then ui.overviewState = nil end
    if spell then ui.sampleNote = nil end
end
-- The spell options closed: a situation only they asked for ends, its chip stays.
local function Closed()
    local ui = Page.ui
    if not ui or not ui.sampleFocus then return end
    ui.sampleFocus, ui.sampleSetting = nil, nil
    if titles[ui.sampleState] then ui.sampleState = nil end
    ui.PaintPreview()
end
local function Popover(slot)
    local pop = Page.popover
    if not (pop and pop:IsShown() and pop.slot == slot) then return nil end
    if not pop.sampleClosed then
        local close = pop.OnClosed
        pop.sampleClosed = true
        pop.OnClosed = function(self)
            close(self)
            Closed()
        end
    end
    return pop.key
end
local function Rank(state) return state == REST and 99 or rank[state] or 0 end
-- A bar held faint would hide what the next setting does.
local FAINT = { hidden = true, ooc = true, hover = true, incombat = true }

-- Shows the effect right after a setting changed. The situation picked by hand
-- stays until the next change; a preset or undo that moves many settings at
-- once keeps it too.
function Page.MatchSample(ui)
    local all, slot = ui.scope == "all", Page.selected
    if not KEYS[slot] then return end
    if not own then Build() end
    local key = not all and Popover(slot) or nil
    local fields = key and Page.SpellFields(key, true) or nil
    Look(ui, all, slot, key, fields)
    if count == 0 then return end
    ui.sampleNote, ui.samplePlay = nil, nil
    if count > 2 or Page.simulating then return end
    local best, setting, owner = false, names[1], owners[1]
    for i = 1, count do
        local name, map = names[i], owners[i] == "shared" and shared or own
        local state = StateOf(map, name, slot, fields)
        if state and (not best or Rank(state) < Rank(best)) then best, setting, owner = state, name, owners[i] end
        if map[name] == NOTE then ui.sampleNote = Note(name, owners[i], slot, fields) end
        if map[name] == PLAY and (name:find("FontShadow$") or P.Get(ID, map == shared and name or KEYS[slot][name]) ~= false) then
            ui.samplePlay = name
        end
        if name == "emptyX" or name == "emptyY" then ui.emptyExample = true end
    end
    ui.sampleStamp, ui.sampleSetting = (ui.sampleStamp or 0) + 1, setting
    if all then
        ui.overviewState = best ~= REST and best or nil
        return
    end
    ui.sampleFocus = owner == "spell" and key or nil
    if best == REST or not best and FAINT[ui.sampleState] then ui.sampleState = nil
    elseif best then ui.sampleState = best end
end

-- Clicking another spell reuses the popover without firing OnClosed.
-- Clear the previous focus before the canvas can apply it to the whole bar.
function Page.OpenSpellSample(ui, pop)
    if ui.sampleFocus and ui.sampleFocus ~= pop.key then
        Closed()
        -- The redraw may have moved the anchor or closed the popover.
        if not pop:IsShown() then return false end
        -- PaintColumn normally calls MatchSample. A hidden canvas skips it.
        if ui.sampleSeen and ui.sampleSeen.key == pop.key then return true end
    end
    Page.MatchSample(ui)
    return true
end

-- The chip of a situation outside a bar's standard ones.
function Page.SampleTitle(state)
    if not own then Build() end
    local row = titles[state]
    return row and Tr(row[2]) .. row[3] or nil
end
-- What the canvas holds: a choice under the pointer (draft) first, else ui's.
-- Also the spell it is about and the setting that asked for it.
function Page.SampleState(ui, draft)
    if Page.simulating or not ui.showAs then return nil end
    local slot, focus = Page.selected, ui.sampleFocus
    if draft then
        local spell = draft.key == "spellPreview" and draft.config.spellPreview or nil
        local rule = rules[draft.key]
        local name = spell and spell.field or rule and (rule.suffix or rule.key)
        local state = name and StateOf(rule and not rule.suffix and shared or own, name, slot, spell and spell.fields)
        if state and state ~= REST then return state, spell and spell.key, name end
    end
    if focus and Popover(slot) ~= focus then focus = nil end
    return ui.sampleState, focus, ui.sampleSetting
end
-- All bars: the assisted icon stands beside the bars. Returns the width it takes.
function Page.OverviewAssist(ui, draft)
    local icon = S.CooldownManagerPreviewAssist and S.CooldownManagerPreviewAssist(ui.overviewGroup, draft)
    if not icon then return 0 end
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", ui.overviewGroup, "RIGHT", -4, 0)
    return icon:GetWidth() + 16
end
-- All bars: every bar shows the changed setting where its kind can.
function Page.HoldOverview(ui, button, slot)
    if not S.CooldownManagerPreviewState then return end
    local state = not Page.simulating and ForKind(Page.Kind(slot), ui.overviewState) or nil
    if state or button.held then S.CooldownManagerPreviewState(button, state, nil, ui.sampleStamp, ui.sampleSetting) end
    button.held = state ~= nil
end
