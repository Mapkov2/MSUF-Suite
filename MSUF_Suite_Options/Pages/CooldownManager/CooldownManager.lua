local _, P = ...
-- Cooldown manager page: one home for every bar. The docked preview shows the
-- selected bar and edits its spells. The first card holds the module switch,
-- what applies to every bar, and the bar being edited with its name, type
-- and actions. The sections below edit that bar through custom bar 1's
-- rules, which Page.KeyFn maps from c1_<setting> to <selected bar>_<setting>.
local Page, HM = P.CDMPage, P.HM
if not Page then return end
local Suite, S, M, W, T, Tr = P.Suite, P.S, P.M, P.W, P.T, P.Tr
local ID, PAGE = Page.ID, Page.PAGE
local CDM = Suite.CDM
local KIND, FREE = CDM.KIND, CDM.ANCHOR.FREE
local RULES, SLOTS, KEYS = P.catalog[ID].rules, CDM.SLOTS, CDM.KEYS
local max, min, floor, format = math.max, math.min, math.floor, string.format
local MODULE_SECTION = PAGE .. "_" .. ID .. "_module"

-- Per-bar settings by topic; every custom bar 1 rule appears exactly once.
-- Basics holds the most used ones (attachment complete) and stays open; the
-- rest start closed. The bar's name and type sit in Basics.
local function SectionDefinitions()
    return {
        { id = "basics", title = "Basics", open = true, suffixes = { "on", "size", "laterSize", "perRow", "laterPerRow", "maxIcons", "spacing",
            "anchor", "anchorFrame", "followCursor", "mouseX", "mouseY", "emptyX", "emptyY", "side", "gap", "align", "shareContents" } },
        { id = "layout", title = "Layout", suffixes = { "height", "cooldownDuration", "centerFirst", "overflow",
            "vertical", "grow", "x", "y" } },
        { id = "look", title = "Look", suffixes = { "iconShape", "zoom", "showIconBorder", "digitsOnly", "border", "borderTexture", "borderColor",
            "borderClass", "masque", "itemQuality", "itemCountRest", "swipeAlpha", "swipeColor", "swipeClass", "edge", "strata", "layer" } },
        { id = "text", title = "Text", module = "text", suffixes = { "cdText", "cdSize", "cdX", "cdY", "cdLayer", "stackText",
            "stackSize", "textTop", "stackPos", "stackX", "stackY", "stackLayer", "keybind", "keybindSize", "keybindPos",
            "keybindBadge", "keybindBackground", "keybindBorder", "keybindPadding" } },
        { id = "effects", title = "Cooldown effects", suffixes = { "desat", "blackCooldown",
            "cdAlpha", "readyAlpha", "procGlow",
            "readyGlow", "readyResources", "fullChargeGlow", "glowStyle", "glowTint", "glowColor", "glowLines", "glowThickness", "glowSpeed", "usable", "range",
            "rangeColor", "showAura", "auraSwipeColor", "charges", "chargeSwipe", "chargeEdge",
            "assist", "kickMark", "bling", "readyPulse" } },
        -- The pandemic window keeps its own look; line styling sits beside glow style.
        { id = "buffs", title = "Buffs", suffixes = { "showMissing", "keepSlots", "auraGlow", "pandemic", "pandemicStyle",
            "pandemicColor", "pandemicSize" } },
        { id = "barstyle", title = "Timer bar style", suffixes = { "barWidth", "barHeight", "barTexture", "barColor",
            "barClass", "barBgAlpha", "barIcon", "barIconSide", "barName", "barTime", "barFill", "barSmooth", "fillAxis", "barSpark",
            "barStacks", "barStackMax", "barStackEach", "barStackMarks", "barStackColorAt", "barStackColor",
            "barStackColorAt2", "barStackColor2", "barStackColorAt3", "barStackColor3", "barChargeSegments", "barChargeDim" } },
        { id = "visibility", title = "Visibility", suffixes = { "vis", "alpha", "oocAlpha", "hideReady", "cooldownFixed",
            "hideMounted", "hideVehicle", "hideResting",
            "hideSolo", "hideWorld", "hideFlying", "hideDead", "hideOutOfStock", "hideNoCharges", "hiddenAlpha", "fadeTime", "hoverShow", "tooltips" } },
    }
end
local CARD_SUFFIXES = { "name", "kind" }
local SECTIONS = {}
Page.SECTIONS, Page.CARD_SUFFIXES = SECTIONS, CARD_SUFFIXES
-- Only settings the catalog has. One it adds that no section names joins
-- Cooldown effects, so every rule keeps exactly one control.
local sectionsReady
function Page.PrepareSections()
    if sectionsReady then return SECTIONS end
    local listed, effects = {}, nil
    for _, suffix in ipairs(CARD_SUFFIXES) do listed[suffix] = true end
    for index, spec in ipairs(SectionDefinitions()) do
        local kept = {}
        for _, suffix in ipairs(spec.suffixes) do
            if KEYS.c1[suffix] and not listed[suffix] then kept[#kept + 1], listed[suffix] = suffix, true end
        end
        spec.suffixes = kept
        SECTIONS[index] = spec
        if spec.id == "effects" then effects = spec end
    end
    for _, rule in ipairs(P.SectionRules(ID, "c1")) do
        -- A hidden rule (the icon skin, chosen on MSUF's Icon Skins page) has no control here.
        if rule.suffix and not rule.hidden and not listed[rule.suffix] then
            effects.suffixes[#effects.suffixes + 1], listed[rule.suffix] = rule.suffix, true
        end
    end
    sectionsReady = true
    return SECTIONS
end
-- Module settings: Blizzard's bars and sounds share a row, then the switches.
local GENERAL_ORDER = { "blizzard", "raidEssentials", "soundChannel", "showGCD", "muteSounds", "readyGlowCombat" }

------------------------------------------------------------------ selected-bar rows
-- Choice lists that follow the selected bar are edited in place: SettingsRows
-- resolves a row's list once, the dropdown reads the same table on open.
local anchorValues = {}
-- Why an attach target is greyed; built on hover only.
local function AnchorTip(item)
    if item.own then return Tr("A bar cannot attach to itself.") end
    if item.loopOf then
        return format(Tr("%s follows this bar; attaching to it would make a loop."), Page.BarName(item.loopOf))
    end
end
local kindValues = {}
-- Send excess cooldowns to: only another cooldown bar can take them (the
-- runtime routes nothing else, Resolve.OverflowTarget).
local overflowValues = {}
function Page.OverflowReason(slot, choice)
    local keys = KEYS[slot]
    choice = choice or P.Get(ID, keys.overflow)
    if not choice or choice == CDM.OVERFLOW.OFF then return nil end
    if not Page.IsOn(slot) then return "Overflow is inactive because this bar is off." end
    if P.Get(ID, keys.maxIcons) == 0 then return "Overflow needs a Maximum icons limit above 0." end
    local target = SLOTS[choice - CDM.OVERFLOW.OFF]
    if not target then return nil end
    if target.key == slot then return "A bar cannot send cooldowns to itself." end
    if Page.Kind(target.key) ~= KIND.COOLDOWN then return "Only a cooldown bar can take excess cooldowns." end
    if not Page.IsOn(target.key) then return "Overflow is inactive because the destination bar is off." end
    if P.Get(ID, KEYS[target.key].overflow) ~= CDM.OVERFLOW.OFF then
        return "Overflow is inactive: the destination sends its own excess cooldowns."
    end
end
local function OverflowTip(item)
    if item.own then return Tr("A bar cannot send cooldowns to itself.") end
    if item.notCooldown then return Tr("Only a cooldown bar can take excess cooldowns.") end
    local reason = Page.OverflowReason(Page.selected, item.value)
    return reason and Tr(reason)
end
-- Blizzard's cooldown bars: each choice explains itself, and the current one
-- also says what the runtime does right now.
local BLIZZARD_TIPS = {
    "Blizzard's Cooldown Manager stops completely unless MSUF frames follow its bars.",
    "Keeps Blizzard's bars running invisibly, so frames other addons attach to them stay put.",
}
-- S.CooldownManager* come with the cooldown manager addon (Exports.lua).
local function BlizzardTip(item)
    local tip = Tr(BLIZZARD_TIPS[item.value] or "")
    local status = P.Get(ID, "blizzard") == item.value and S.CooldownManagerStatus and S.CooldownManagerStatus()
    if type(status) == "string" and status ~= "" then tip = tip .. "\n\n" .. Tr("Right now:") .. " " .. status end
    return tip
end
local blizzardValues = {}
local function PrepareChoices()
    if anchorValues[1] then return end
    for i, label in ipairs(CDM.ANCHOR_LABELS) do
        anchorValues[i] = { value = i, text = label }
        if i >= 2 and i <= #SLOTS + 1 then anchorValues[i].tooltip = AnchorTip end
    end
    for i, name in ipairs(Page.KIND_NAMES) do kindValues[i] = { value = i, text = name } end
    for i, label in ipairs(RULES[KEYS.c1.overflow].choices) do
        overflowValues[i] = { value = i, text = label }
        if i >= 2 then overflowValues[i].tooltip = OverflowTip end
    end
    for i, choice in ipairs(RULES.blizzard.choices) do
        blizzardValues[i] = { value = i, text = choice, tooltip = BlizzardTip }
    end
end

local function PaintChoices()
    -- Bar targets carry the bars' own names; MSUF frame targets keep theirs.
    -- A bar that already follows this one would close a loop.
    for i = 2, #SLOTS + 1 do
        local slot = SLOTS[i - 1].key
        local item = anchorValues[i]
        local own = slot == Page.selected
        local loop = not own and Page.Follows(slot, Page.selected)
        item.text, item.translate = Page.BarName(slot), false
        item.disabled, item.own, item.loopOf = own or loop, own or nil, loop and slot or nil
        local target = overflowValues[i]
        local notCooldown = Page.Kind(slot) ~= KIND.COOLDOWN
        target.text, target.translate = Page.BarName(slot), false
        target.disabled, target.own, target.notCooldown = own or notCooldown, own or nil, not own and notCooldown or nil
    end
end

-- Preserve the bar center when its growth edge changes.
local function ConvertSet(suffix, value)
    local key = Page.Key(suffix)
    if not key or P.Combat() then return end
    local convert = suffix == "grow" and S.CooldownManagerConvertGrow or S.CooldownManagerConvertVertical
    if suffix == "fillAxis" then convert = S.CooldownManagerConvertFill end
    local values = convert and convert(Page.selected, value)
    if type(values) == "table" and next(values) ~= nil then
        if values[key] == nil then values[key] = value end
        if P.SetMany(ID, values) then return end
    end
    P.Set(ID, key, value)
end

-- Attach changes go through the runtime too: the bar stays where it is
-- (free) or starts flush on its new anchor (zero offset).
local function AnchorSet(value)
    local key = Page.Key("anchor")
    if not key or P.Combat() then return end
    local values = S.CooldownManagerConvertAnchor and S.CooldownManagerConvertAnchor(Page.selected, value)
    if type(values) == "table" and next(values) ~= nil and P.SetMany(ID, values) then return end
    P.Set(ID, key, value)
end

local function SetIconBorder(value)
    local keys = KEYS[Page.selected]
    local key = keys.showIconBorder
    if value == false and P.Get(ID, key) then
        return Page.ConfirmIconBorder(key, false, function() P.Set(ID, key, false) end)
    end
    if value == true then
        local choice = P.Get(ID, keys.iconSkin)
        if P.KeepCDMShape(keys.iconShape, choice) then return P.Set(ID, key, true) end
        local wanted = Suite.HostBridge.IconSkinShape(choice)
        for index, shape in ipairs(Suite.IconShapeIds) do
            if shape == wanted and P.Get(ID, keys.iconShape) ~= index then
                return P.SetMany(ID, { [key] = true, [keys.iconShape] = index })
            end
        end
    end
    return P.Set(ID, key, value)
end

local function SetMasque(value)
    local key, border = Page.Key("masque"), Page.Key("showIconBorder")
    if value and not P.Get(ID, border) then
        return Page.ConfirmIconBorder(key, true, function()
            P.SetMany(ID, { [key] = true, [border] = true })
        end)
    end
    return P.Set(ID, key, value)
end

local function OverflowStatus(ctx, body, widget, width)
    local note = P.Text(body, "", 0, 0, width, T.colors.muted)
    note:ClearAllPoints()
    note:SetPoint("TOPLEFT", widget, "BOTTOMLEFT", 0, -4)
    M.TrackRefresh(ctx, function()
        local reason = Page.Relevant(Page.selected, "overflow") and Page.OverflowReason(Page.selected)
        Page.SetRaw(note, reason and Tr(reason) or "")
    end)
end
-- Grid.Cells uses the fill axis for timers. Icons wrap across their orientation.
local function PaintGrowth(row, title)
    local keys, kind = KEYS[Page.selected], Page.Kind(Page.selected)
    local timer = kind == KIND.AURA_BAR or kind == KIND.COOLDOWN and P.Get(ID, keys.cooldownDuration)
    local vertical
    if timer then vertical = (P.Get(ID, keys.fillAxis) or 1) > 2
    else vertical = P.Get(ID, keys.vertical) == true end
    if row.vertical == vertical then return end
    row.vertical, row.label = vertical, vertical and Tr("New columns") or Tr("New rows")
    row.values[1].text, row.values[2].text = vertical and "Right" or "Down", vertical and "Left" or "Up"
    if title then Page.SetRaw(title, row.label) end
end
local function RuleGrid(ctx, body, rules, y, width, sectionId)
    local rows, bound, strings, growTitle = {}, {}, {}
    for _, rule in ipairs(rules) do
        local row = not rule.color and P.RuleRow(PAGE, ID, rule, Page.KeyFn, sectionId)
        if row then
            if rule.suffix == "kind" then
                row.values = kindValues
            elseif rule.suffix == "grow" then
                row.values = { { value = 1 }, { value = 2 } }
                PaintGrowth(row)
                -- The inspector refreshes individual rows. Update choices before the host reads the selected text.
                M.TrackRefresh(ctx, function() if not P.Combat() then PaintGrowth(row, growTitle) end end)
                row.set = function(value) ConvertSet("grow", tonumber(value) or rule.default) end
            elseif rule.suffix == "vertical" then
                row.set = function(value) ConvertSet("vertical", value == true) end
            elseif rule.suffix == "fillAxis" then
                row.set = function(value) ConvertSet("fillAxis", tonumber(value) or rule.default) end
            elseif rule.suffix == "anchor" then
                row.values = anchorValues
                row.set = function(value) AnchorSet(tonumber(value) or rule.default) end
            elseif rule.suffix == "showIconBorder" then
                row.set = SetIconBorder
            elseif rule.suffix == "masque" then
                row.set = SetMasque
            elseif rule.suffix == "overflow" then
                row.values = overflowValues
                row.height = 90
            elseif rule.key == "thresholdSeconds" or rule.key == "tenthsSeconds" then
                row.step, row.roundStep = rule.step, false
            elseif rule.key == "blizzard" and #blizzardValues > 0 then
                row.values = blizzardValues
            end
            rows[#rows + 1], bound[#bound + 1] = row, rule
        elseif not rule.color and type(rule.default) == "string" then
            strings[#strings + 1] = rule
        end
    end
    local entries = {}
    local columns = width >= 560 and 2 or 1
    if #rows > 0 then
        local grid = W.SettingsRows(ctx, body, { x = 16, y = y, width = width, columns = columns, rows = rows })
        for _, rule in ipairs(bound) do
            local widget = grid.controls[rule.key]
            if rule.suffix == "grow" and widget then growTitle = HM.GetControlTitle(widget) end
            entries[#entries + 1] = { rule = rule, widget = widget }
            if rule.tooltip and widget then M.AddTooltip(widget, Tr(rule.label), Tr(rule.tooltip), { hook = true }) end
            if rule.suffix == "overflow" and widget then OverflowStatus(ctx, body, widget, (width - (columns - 1) * 18) / columns) end
        end
        y = grid.bottomY
    end
    for _, rule in ipairs(strings) do
        -- Commit on blur writes to the bar the input was focused on.
        local input
        input = M.BindTextInputAt(ctx, body, Tr(rule.label), 16, y, width,
            function() return P.Get(ID, Page.InputKey(input, rule.key)) end,
            function(value) Page.SetText(Page.InputKey(input, rule.key), value or "") end, true,
            P.Meta(PAGE, ID, rule.key, "setting", sectionId))
        Page.TrackInput(input)
        input:SetHeight(T.controlHeights.input)
        -- Bytes, as the setter counts them (Menu/Controls.lua).
        if input.SetMaxBytes and rule.maxLength then input:SetMaxBytes(rule.maxLength + 1) end
        entries[#entries + 1] = { rule = rule, widget = input }
        y = y - 58
        if rule.suffix == "anchorFrame" then y = Page.Tools().PickButton(ctx, body, y, width, sectionId) end
    end
    P.GateControls(ctx, ID, entries, Page.KeyFn)
    return y, entries
end

local function Divider(body, y)
    if W.DividerAt then W.DividerAt(body, y + 4, 16, 16) end
end
-- Section headers name the bar they edit. A section the bar does not use
-- keeps its plain title and a muted badge instead. Writes only on change.
local NO_BADGES = {}
local function Header(body, title, unused, kind)
    local entry = HM.GetSectionEntry(body)
    if not (entry and entry.label) then return end
    local name = Page.BarName(Page.selected)
    if body._cdmName == name and body._cdmUnused == unused and body._cdmKind == kind then return end
    body._cdmName, body._cdmUnused, body._cdmKind = name, unused, kind
    Page.SetRaw(entry.label, unused and Tr(title) or (Tr(title) .. ": " .. name))
    if W.SetCollapsibleBadges then
        W.SetCollapsibleBadges(body, unused and { { text = format(Tr("Not used by %s"), kind), kind = "muted",
            showWhenClosed = true } } or title == "Text" and {
                { text = Tr("Cooldown text") .. " / " .. Tr("Stacks"), kind = "muted", showWhenClosed = true },
            } or NO_BADGES)
    end
end

-- Why controls of a section are greyed: the module is unavailable or off,
-- the bar type uses all of them, none of them (MODULE_PART: none of the
-- bar's own, while the module part below works) or some.
local STATE = { UNAVAILABLE = 1, MODULE_OFF = 2, ALL_USED = 3, NONE_USED = 4, MODULE_PART = 5, SOME_UNUSED = 6, BAR_OFF = 7 }
local function SectionState(spec)
    local ok, why = S.Availability(ID)
    if not ok then return STATE.UNAVAILABLE, why end
    if not P.Get(ID, "enabled") then return STATE.MODULE_OFF end
    if not Page.IsOn(Page.selected) then return STATE.BAR_OFF end
    local unused = 0
    for i = 1, #spec.suffixes do
        if not Page.Relevant(Page.selected, spec.suffixes[i]) then unused = unused + 1 end
    end
    if unused == 0 then return STATE.ALL_USED end
    if unused == #spec.suffixes then return spec.module and STATE.MODULE_PART or STATE.NONE_USED end
    return STATE.SOME_UNUSED
end
local function StateText(state, why, kind)
    if state == STATE.UNAVAILABLE then return Suite.StatusText(why or "Unavailable on this client", Tr) end
    if state == STATE.MODULE_OFF then return Tr("Turn on the Cooldown Manager switch at the top to edit these.") end
    if state == STATE.BAR_OFF then return Tr("This bar is off.") end
    if state == STATE.NONE_USED then return format(Tr("Not used by the %s type. Pick another bar to edit these."), kind) end
    if state == STATE.MODULE_PART then
        return format(Tr("Not used by the %s type; the settings below apply to every bar."), kind)
    end
    if state == STATE.SOME_UNUSED then return Tr("Greyed options are not used by this bar type.") end
    return ""
end
-- A color edits nothing while its bar does not use it or its own switch
-- (Tint glows, Class-colored border, ...) says otherwise.
local function ColorValue(key) return P.Get(ID, key) end
local function ColorEnabled(rule) return P.RuleEnabled(ID, rule, Page.KeyFn) end

-- Layout's bar actions below its controls.
local function LayoutButtons(ctx, body, y, width, sectionId)
    -- The reset records its own history entry.
    HM.SkipHistoryCheckpoint(P.Button(ctx, body, "Reset this bar", 16, y - 4, width, function() Page.AskResetBar(Page.selected) end,
        function() return S.Availability(ID) and true or false end,
        P.Meta(PAGE, ID, "editor.reset", "action", sectionId)))
    return Page.Tools().CopyButton(ctx, body, y - 40, width, sectionId)
end

-- A lazy host builds a closed section's controls on first open
-- (P.LazySection). Its header (bar name, badge, "...") is there at once.
local function ResetAnchor(values)
    values[KEYS[Page.selected].on] = nil
    local key = KEYS[Page.selected].anchor
    local anchor = values[key]
    if anchor and anchor ~= P.Get(ID, key) and S.CooldownManagerConvertAnchor then
        local moved = S.CooldownManagerConvertAnchor(Page.selected, anchor)
        for setting, value in pairs(moved or {}) do values[setting] = value end
    end
end
-- The icon skin of the selected bar is chosen on MSUF's Icon Skins page; the
-- Look section shows which one applies and opens that page.
local function SkinKey() return P.IconSkinKey(Page.selected or SLOTS[1].key) end
local function SkinStatus(ctx, body, y, width)
    local height = Suite.HostBridge.IconSkinStatusRowFor(M, ctx, body, 16, y, width, SkinKey)
    if height > 0 then return y - height - 8 end
    return y
end
local function BuildBarSwitch(ctx, body, sectionId)
    local rule = RULES[KEYS.c1.on]
    local toggle = P.BindSectionSwitch(ctx, body, {
        label = Tr(rule.label), displayLabel = Tr(rule.label),
        get = function() return P.Get(ID, "enabled") == true and Page.IsOn(Page.selected) end,
        set = function(value) return Page.SetBarEnabled(Page.selected, value == true) end,
        meta = P.Meta(PAGE, ID, rule.key, "setting", sectionId),
    })
    P.GateControls(ctx, ID, { { rule = rule, widget = toggle } }, Page.KeyFn, true)
end

-- X and Y of the bars and the assisted icon are set in Edit Mode (a drag or the
-- popup, on every client and in every attachment): no rows here; their search
-- hits land on these lines. Resets, copy and import still cover them.
local POSITION_SUFFIX = { x = true, y = true }
local BAR_POSITION = { text = "X and Y are set in Edit Mode: drag the bar or type them in its popup.",
    page = PAGE, id = ID, section = PAGE .. "_layout", keys = { KEYS.c1.x, KEYS.c1.y } }
local ASSIST_POSITION = { text = "Assisted icon X and Y are set in Edit Mode: drag the icon or type them in its popup.",
    page = PAGE, id = ID, section = MODULE_SECTION, keys = { "assistIconX", "assistIconY" } }
local EDIT_KEYS = { assistIconX = true, assistIconY = true, pulseX = true, pulseY = true }
local function BuildSection(ctx, b, ui, spec)
    local sectionId = "suite_cooldownManager_" .. spec.id
    local own, rules = {}, {}
    for _, suffix in ipairs(spec.suffixes) do
        local rule = RULES[KEYS.c1[suffix]]
        if suffix ~= "on" and not POSITION_SUFFIX[suffix] then own[#own + 1] = rule end
        rules[#rules + 1] = rule
    end
    local shared = spec.module and P.SectionRules(ID, spec.module) or {}
    for _, rule in ipairs(shared) do rules[#rules + 1] = rule end
    local function Content(body)
        local width = max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
        local y = -18
        local unused = P.Text(body, "", 16, y, width, T.colors.dim or T.colors.muted)
        y = y - 20
        if spec.id == "look" then y = SkinStatus(ctx, body, y, width) end
        y = RuleGrid(ctx, body, own, y, width, sectionId)
        if spec.module then
            P.Text(body, "These apply to every bar:", 16, y - 6, width, T.colors.text)
            y = RuleGrid(ctx, body, shared, y - 28, width, sectionId)
        end
        P.AttachRuleColors(body, spec.title, ID, rules, Page.KeyFn, ColorEnabled, nil, nil, ColorValue)
        if spec.id == "layout" then y = LayoutButtons(ctx, body, Page.PositionNote(body, y, width, BAR_POSITION), width, sectionId) end
        M.TrackRefresh(ctx, function()
            if P.Combat() then return end
            local state, why = SectionState(spec)
            local kind = Page.KindName(Page.Kind(Page.selected))
            if body._cdmState ~= state or body._cdmStateKind ~= kind then
                body._cdmState, body._cdmStateKind = state, kind
                Page.SetRaw(unused, StateText(state, why, kind))
            end
        end)
        return y
    end
    local function Shell(body)
        -- The selected bar and availability badge already summarize this header.
        body._msufSuiteSkipSummary = true
        ui.sections[spec.id] = body
        P.AttachSectionReset(ctx, body, spec.title, function()
            return P.ResetRules(ID, rules, Page.ResetKeyFn, nil, spec.id == "basics" and ResetAnchor or nil)
        end, Page.SectionCopy(spec))
        M.TrackRefresh(ctx, function()
            if P.Combat() then return end
            local state = SectionState(spec)
            Header(body, spec.title, state == STATE.NONE_USED, Page.KindName(Page.Kind(Page.selected)))
        end)
    end
    -- The attach list (Basics) and the overflow list (Layout) are
    -- repainted before the dropdowns that show them read their captions
    -- (refreshers run in order), also while Basics is closed on a lazy host.
    if spec.id == "basics" then M.TrackRefresh(ctx, function() if not P.Combat() then PaintChoices() end end) end
    return P.LazySection(b, sectionId, Tr(spec.title), spec.open == true, {
        deferOpen = true,
        head = spec.id == "basics" and function(body) BuildBarSwitch(ctx, body, sectionId) end or nil,
        content = Content, shell = Shell, finish = function(body, y) P.FinishBody(b, body, y) end,
    })
end

------------------------------------------------------------------ bar choice
local ATTACH_SUMMARY = { "%s - attached below %s", "%s - attached above %s", "%s - attached left of %s", "%s - attached right of %s" }
function Page.Summary(slot)
    local keys = KEYS[slot]
    local text = Page.KindName(Page.Kind(slot))
    local anchor = P.Get(ID, keys.anchor)
    local parent = anchor > FREE and SLOTS[anchor - FREE]
    local target = parent and Page.BarName(parent.key) or CDM.FRAME_ANCHORS[anchor] and Tr(CDM.ANCHOR_LABELS[anchor])
    if anchor == CDM.OTHER_ANCHOR then
        local name = P.Get(ID, keys.anchorFrame)
        target = type(name) == "string" and name ~= "" and name or Tr(CDM.ANCHOR_LABELS[anchor])
    end
    if target then
        text = format(Tr(ATTACH_SUMMARY[P.Get(ID, keys.side)] or ATTACH_SUMMARY[1]), text, target)
        if parent and Page.InLoop(slot) then
            text = format(Tr("%s (attachment loop; placed freely)"), text)
        elseif parent and not Page.IsOn(parent.key) then
            local shown, standIn = Page.Chain(slot)
            if shown then
                text = format(Tr("%s (anchor off; follows %s)"), text, Page.BarName(shown))
            elseif standIn then
                text = format(Tr("%s (anchor off; takes the place of %s)"), text, Page.BarName(standIn))
            else
                text = format(Tr("%s (anchor off)"), text)
            end
        end
    else
        text = format(Tr("%s - placed freely"), text)
    end
    if not Page.IsOn(slot) then text = format(Tr("%s - off"), text) end
    return text
end

-- After the module actions: what applies to every bar.
local function BuildGeneral(ctx, card, y, width)
    Divider(card, y)
    y = y - 12
    local rules, seen = {}, {}
    for _, key in ipairs(GENERAL_ORDER) do
        local rule = RULES[key]
        if rule and rule.section == "general" then rules[#rules + 1], seen[key] = rule, true end
    end
    for _, rule in ipairs(P.SectionRules(ID, "general")) do
        if not seen[rule.key] and not EDIT_KEYS[rule.key] then rules[#rules + 1] = rule end
    end
    -- STYLE > Shapes gives the module its Shape (uiShape) without a section (Catalog/Shapes.lua): an All bars setting.
    rules[#rules + 1] = RULES.uiShape
    y = Page.PositionNote(card, RuleGrid(ctx, card, rules, y, width, MODULE_SECTION), width, ASSIST_POSITION)
    local move = P.Button(ctx, card, "Move in Edit Mode", 16, y, width, function()
        if P.RuleEnabled(ID, RULES.pulseX) then P.MoveOnScreen(ID, "readyPulse", true) end
    end, function() return P.RuleEnabled(ID, RULES.pulseX) end, P.Meta(PAGE, ID, "action.movePulse", "action", MODULE_SECTION))
    HM.SkipHistoryCheckpoint(move)
    if M.RegisterControlMetadata then
        for _, key in ipairs({ "pulseX", "pulseY" }) do
            local link = CreateFrame("Frame", nil, card)
            link:SetAllPoints(move)
            M.RegisterControlMetadata(link, P.Meta(PAGE, ID, key, "setting", MODULE_SECTION), RULES[key].label)
        end
    end
    y = y - 32
    local native = "nativeCooldownVisibility"
    local rule = P.catalog[native].rules.enabled
    local row = P.RuleRow(PAGE, native, rule, nil, MODULE_SECTION)
    local grid = W.SettingsRows(ctx, card, { x = 16, y = y, width = width, columns = 1, rows = { row } })
    P.GateControls(ctx, native, { { rule = rule, widget = grid.controls[rule.key] } })
    P.AttachRuleColors(card, "Basics", ID, rules, nil, ColorEnabled, nil, nil, ColorValue)
    return grid.bottomY
end

-- The bar's name (custom bars) and type, next to the bar choice.
local function BuildIdentity(ctx, ui, body, y, half)
    local nameRule, kindRule = RULES[KEYS.c1.name], RULES[KEYS.c1.kind]
    local entries = {}
    if nameRule then
        local input
        input = M.BindTextInputAt(ctx, body, Tr(nameRule.label), 16, y, half,
            function() return P.Get(ID, Page.InputKey(input, nameRule.key)) end,
            function(value) Page.SetText(Page.InputKey(input, nameRule.key), value or "") end, true,
            P.Meta(PAGE, ID, nameRule.key, "setting", MODULE_SECTION))
        Page.TrackInput(input)
        if input.SetMaxBytes and nameRule.maxLength then input:SetMaxBytes(nameRule.maxLength + 1) end
        entries[#entries + 1] = { rule = nameRule, widget = input }
        ui.nameInput = input
    end
    local row = kindRule and P.RuleRow(PAGE, ID, kindRule, Page.KeyFn, MODULE_SECTION)
    if row then
        row.values = kindValues
        local grid = W.SettingsRows(ctx, body, { x = 28 + half, y = y, width = half, columns = 1, rows = { row } })
        entries[#entries + 1] = { rule = kindRule, widget = grid.controls[kindRule.key] }
    end
    P.GateControls(ctx, ID, entries, Page.KeyFn)
    return y - 58
end

-- The bar choice closes the Basics card: the bar being edited, + Add
-- bar and the bar's actions, its name and type, and its summary.
local function BuildBars(ctx, ui, body, y, width)
    local half = floor((width - 12) / 2)
    Divider(body, y)
    y = y - 12
    local values = {}
    local function Values()
        for i, info in ipairs(SLOTS) do
            local item = values[i] or {}
            values[i] = item
            local name = Page.BarName(info.key)
            if not Page.IsOn(info.key) then name = Tr("%s (off)"):format(name) end
            item.value, item.text, item.translate = info.key, name, false
        end
        return values
    end
    local picker = M.BindDropdownAt(ctx, body, Tr("Bar to edit"), 16, y, Values, half,
        function() return Page.selected end, function(value) Page.Select(value) end,
        P.Meta(PAGE, ID, "editor.selected", "ephemeral", MODULE_SECTION))
    local buttonWidth = floor((half - 8) / 2)
    local add = Page.Button(body, "+ Add bar", buttonWidth, 24, function(self) Page.OpenAddBar(self) end)
    T.SkinSuccessButton(add)
    add:SetPoint("TOPLEFT", body, "TOPLEFT", 28 + half, y - 24)
    local actions = Page.Button(body, "Bar actions", buttonWidth, 24, function(self) Page.OpenBarMenu(self, Page.selected) end)
    actions:SetPoint("TOPLEFT", body, "TOPLEFT", 36 + half + buttonWidth, y - 24)
    actions:HookScript("OnEnter", function(self)
        Page.ShowTip(self, Tr("Bar actions"), Tr("Show, hide, rename, reset, copy or delete this bar."))
    end)
    actions:HookScript("OnLeave", Page.HideTip)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(add, P.Meta(PAGE, ID, "editor.add", "action", MODULE_SECTION), "+ Add bar", "button")
        M.RegisterControlMetadata(actions, P.Meta(PAGE, ID, "editor.actions", "action", MODULE_SECTION), "Bar actions", "button")
    end
    y = BuildIdentity(ctx, ui, body, y - 58, half)
    local summary = P.Text(body, "", 16, y, width, T.colors.text)
    y = y - 24
    M.TrackRefresh(ctx, function()
        if P.Combat() then return end
        if picker and picker.SetValue then picker:SetValue(Page.selected) end
        local available = S.Availability(ID) and true or false
        add:SetEnabled(Page.FreeCustom() ~= nil and available)
        actions:SetEnabled(available)
        Page.SetRaw(summary, Page.Summary(Page.selected))
    end)
    return y
end

------------------------------------------------------------------ spells
-- The preview is the spell editor; this closed list keeps every entry
-- (unlearned and rule-hidden ones too) and the list-wide actions, each with
-- an Undo line.
-- Each list action that replaces the player's list asks first (tip, question, button).
local CLEAR_TIPS = {
    ["Reset to Blizzard's list"] = { "Drops this bar's own order and added spells for this specialization; removed spells stay hidden.",
        "Remove the spells added to %s and its own order for this specialization?", "Remove" },
    ["Restore raid essentials"] = { "Returns this specialization to raid essentials; other bars and specializations stay.",
        "Replace the spells of %s with the raid essentials for this specialization?", "Replace" },
    ["Restore spec defaults"] = { "Restores this bar's default spells for this specialization; other bars stay as they are.",
        "Replace the spells of %s with its default spells for this specialization?", "Replace" },
    ["Restore default spells"] = { "Goes back to your class's defensive cooldowns for this specialization.",
        "Replace the spells of %s with its default spells for this specialization?", "Replace" },
    ["Remove all spells"] = { "Empties this bar for this specialization.", "Remove every spell from %s for this specialization?", "Remove" },
}
local SHARED_CLEAR = { "Empties this shared group for all specializations.", "Remove every spell from %s for all specializations?", "Remove" }
local function PasteBlizzardLayout()
    if Page.EditorBlocked() or Page.ForeignSpec() or not S.CooldownManagerReadBlizzardString then return end
    local spec, profile = Page.Spec(), Suite.Database.GetActiveProfileName()
    P.AskText("suite.cdm.pasteBlizzard", Tr("Paste a Blizzard Cooldown Manager export"), function(blob)
        local bars, reason, count = S.CooldownManagerReadBlizzardString(blob)
        if not bars then S.Print(Tr(reason)) return end
        local message = Tr("Import %d Blizzard cooldowns into this specialization's built-in Suite bars?"):format(count)
        P.Confirm("suite.cdm.applyBlizzardPaste", message, function()
            if Page.Spec() ~= spec or Suite.Database.GetActiveProfileName() ~= profile then
                S.Print(Tr("The specialization or profile changed. Paste the layout again."))
                return
            end
            Page.ImportBlizzardWithUndo(bars)
        end, Tr("Import"), Tr("Cancel"))
    end, 16384, 16384)
end

local function OpenListActions(button)
    if P.Combat() or Page.EditorBlocked() or not W.OpenDropdown then return end
    local slot, spec, config = Page.selected, Page.Spec(), S.Config(ID)
    local live = not Page.ForeignSpec()
    local hidden, shared = Page.HiddenCount(), Page.SharedList(slot)
    local clear = Page.ClearLabel(slot)
    local clearTexts = shared and SHARED_CLEAR or CLEAR_TIPS[clear]
    local restore = format(Tr("Restore removed spells from all bars (%d)"), hidden)
    local rows = {
        { value = "restore", text = restore, translate = false, disabled = hidden == 0,
            tooltip = Tr("Brings back spells you removed from the built-in bars for this specialization.") },
        { value = "clear", text = Tr(clear), translate = false, disabled = not Page.HasList(slot), tooltip = Tr(clearTexts[1]) },
        { value = "copy", text = Tr("Copy to other specializations"), translate = false, disabled = shared or not Page.HasOwnEntries(slot),
            tooltip = Tr(shared and "This shared group's list already applies to all specializations."
                or "Copies the spells and items you added to this bar to your other specializations.") },
        { value = "import", text = Tr("Import current Blizzard layout"), translate = false,
            disabled = not (live and S.CooldownManagerBlizzardSnapshot),
            tooltip = Tr("Copies Blizzard's active spell selection and order into this spec's five built-in bars.") },
        { value = "paste", text = Tr("Paste Blizzard layout"), translate = false,
            disabled = not (live and S.CooldownManagerReadBlizzardString) },
        { value = "custom", text = Tr("Customized spells"), translate = false,
            disabled = #P.CDMOverrides.Entries() == 0 },
    }
    if Page.ShowsShamanSetup() then
        rows[#rows + 1] = { value = "starter", text = Tr("Shaman starter setup"), translate = false, disabled = not live }
    end
    if Page.dropdownOpen ~= button then Page.ClosePopups() end
    local function Still()
        return not (P.Combat() or Page.EditorBlocked()) and Page.selected == slot and Page.Spec() == spec and S.Config(ID) == config
    end
    -- The answer acts only on the bar, specialization and profile it was asked for.
    local function Ask(question, verb, run)
        P.Confirm("suite.cdm.listAction", question, function() if Still() then run() end end, Tr(verb), Tr("Cancel"))
    end
    local opened = W.OpenDropdown(button, rows, nil, function(value)
        Page.dropdownOpen = nil
        if not Still() or not button:IsVisible() then return end
        if value == "restore" then
            Ask(format(Tr("Bring back the spells you removed from the built-in bars for this specialization (%d)?"), hidden),
                "Restore", Page.RestoreWithUndo)
        end
        if value == "clear" then
            Ask(format(Tr(clearTexts[2]), Page.BarName(slot)), clearTexts[3], function() Page.ClearWithUndo(slot) end)
        end
        if value == "import" then
            Ask(Tr("Replace the spells of this specialization's five built-in bars with Blizzard's current selection and order?"),
                "Replace", Page.ImportBlizzardWithUndo)
        end
        if value == "copy" then Page.CopyListWithUndo(slot) end
        if value == "paste" then PasteBlizzardLayout() end
        if value == "custom" then P.CDMOverrides.Open(button) end
        if value == "starter" then Page.OpenShamanSetup() end
    end)
    Page.dropdownOpen = opened and button or nil
end

local function BuildSpells(ctx, b, ui)
    local sectionId = "suite_cooldownManager_spells"
    local body = b:CollapsibleSection(sectionId, Tr("All spells"), 120, false)
    local width = max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
    local y = -18
    local spec = P.Text(body, "", 16, y, width, T.colors.text)
    y = y - 22
    local grid = Page.CreateTileGrid(ctx, body, 16, y, width)
    grid.ui, ui.grid = ui, grid
    local note = T.Font(body, "GameFontHighlightSmall", "", T.colors.text)
    ui.note = note
    note:SetPoint("TOPLEFT", grid.host, "BOTTOMLEFT", 0, -12)
    note:SetWidth(width - 100)
    note:SetJustifyH("LEFT")
    local undo = Page.Button(body, "Undo", 80, 20, Page.RunUndo)
    Page.BindUndo(undo)
    undo:SetPoint("TOPLEFT", grid.host, "BOTTOMLEFT", width - 84, -8)
    undo:Hide()
    local actions = Page.Button(body, "List actions", max(220, floor(width / 2)), 24, OpenListActions)
    Page.Chevron(actions)
    actions:SetPoint("TOPLEFT", grid.host, "BOTTOMLEFT", 0, -36)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(grid.plus, P.Meta(PAGE, ID, "spells.add", "action", sectionId), "Add spells", "button")
        M.RegisterControlMetadata(actions, P.Meta(PAGE, ID, "spells.actions", "action", sectionId), "List actions", "button")
    end
    -- The note shows here and under the preview.
    ui.PaintNote = function()
        -- A search for a spell option says what to click next.
        Page.SetRaw(note, Page.note or Page.SpellSearchHint() or "")
        if Page.noteError then note:SetTextColor(1, 0.4, 0.35) else note:SetTextColor(Page.TextColor()) end
        undo:SetShown(Page.undo ~= nil)
        if ui.PaintPreviewNote then ui.PaintPreviewNote() end
    end
    local top = y
    local function Layout(height)
        if height == ui.gridHeight then return end
        ui.gridHeight = height
        P.FinishBody(b, body, top - height - 72)
    end
    M.TrackRefresh(ctx, function()
        if P.Combat() then return end
        local _, specName = Page.Spec()
        -- A shared group's list applies to every specialization.
        if Page.SharedList(Page.selected) then specName = Tr("Shared by all specializations") end
        Page.SetRaw(spec, Page.BarName(Page.selected) .. " - " .. (specName or Tr("No specialization")))
        Layout(grid:Refresh())
        Page.RevealPendingSpellEntry()
        ui.PaintNote()
        actions:SetEnabled(not Page.EditorBlocked())
        Header(body, "All spells", false, "")
    end)
    ui.sections.spells = body
    Layout(grid:Refresh())
end

------------------------------------------------------------------ page
Page.ResetAnchor, Page.PaintChoices = ResetAnchor, PaintChoices
Page.SpecialGrid, Page.SkinStatus, Page.AssistPosition = RuleGrid, SkinStatus, ASSIST_POSITION
Page.OpenListActions = OpenListActions

local function Build(ctx)
    PrepareChoices()
    if W.ScopeOverrideBar and W.MeasureScopeOverrideBar then return Page.BuildWorkspace(ctx) end
    -- Older hosts without the sticky editor header keep the docked page.
    Page.PrepareSections()
    local b = W.PageBuilder(ctx)
    local ui = { sections = {} }
    -- A layout built while another one is on screen (Menu2 builds one per
    -- window size, and may build hidden) takes over only when it is shown.
    if not (Page.ui and Page.ui.live) then Page.ui = ui end
    -- FixedPreviewSection releases the first builder slot from scroll flow.
    Page.BuildPreview(ctx, b, ui)
    Page.BindUndo(ui.previewUndo)
    ui.sections.bars = P.ModuleCard(ctx, b, PAGE, ID, {
        { "Open Blizzard's Cooldown Settings", Page.OpenBlizzardSettings, Page.CanOpenBlizzardSettings, key = "blizzard" },
    }, {
        title = "Cooldown Manager", deferOpen = true,
        setEnabled = function(value)
            if value == true then return Page.SetBarEnabled(Page.selected, true) end
            return P.Set(ID, "enabled", false)
        end,
        prepareControl = function(_, button, _, kind)
            if kind == "action" then HM.SkipHistoryCheckpoint(button) end
        end,
        buildBody = function(body, y, width)
            y = BuildGeneral(ctx, body, y, width)
            return BuildBars(ctx, ui, body, y, width)
        end,
        reset = function()
            local rules = P.SectionRules(ID, "general")
            rules[#rules + 1] = RULES[KEYS.c1.name]
            rules[#rules + 1] = RULES[KEYS.c1.kind]
            rules[#rules + 1] = RULES.uiShape
            return P.ResetRules(ID, rules, Page.ResetKeyFn, { "enabled" })
        end,
    })
    -- Keep the complete list available below the frequently used bar settings.
    for _, spec in ipairs(SECTIONS) do
        BuildSection(ctx, b, ui, spec)
        if spec.id == "basics" then BuildSpells(ctx, b, ui) end
    end
end

function Suite.Menu.FocusCooldownBar(slot)
    if P.Combat() or not CDM.KEYS[slot] then return false end
    if Page.targetSpec ~= nil and not Page.SelectSpec(nil) then return false end
    if not Page.Select(slot) then return false end
    if not Page.FocusSection("basics") then Page.pendingFocus = "basics" end
    return true
end

P.RegisterPage({ key = PAGE, label = "Cooldown Manager", title = "Cooldown Manager", build = Build, icon = { 1, 1 },
    nav = "combat", navOrder = 2, resetPage = Page.ResetModule,
    aliases = { "cdm", "cooldowns", "cooldown manager", "tracked buffs", "received buffs", "buffs", "buff bars", "timer bars", "ccm" } })
