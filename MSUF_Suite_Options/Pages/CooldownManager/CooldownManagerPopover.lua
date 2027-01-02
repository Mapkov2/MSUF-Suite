local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
-- Cooldown manager page, pooled editor: the per-spell popover. Its sound rows
local Page = P.CDMPage
if not Page then return end
local W, T, Tr = P.W, P.T, P.Tr
local Suite = P.Suite
local CDM = Suite.CDM
local FAMILY = CDM.FAMILY
local ID = Page.ID
local SLOTS, KEYS = CDM.SLOTS, CDM.KEYS
local max, min, format = math.max, math.min, string.format
local Public, SetIcon, SetRaw = Page.Public, Page.SetIcon, Page.SetRaw
local Accent, TextColor = Page.Accent, Page.TextColor
local Button, Label, ButtonText = Page.Button, Page.Label, Page.ButtonText
local ShowTip, HideTip, Light = Page.ShowTip, Page.HideTip, Page.Light

-- Options of one entry, limited to its family and to what the runtime reads for it. A missing
-- value means "follow the bar": customised rows get the accent label and a reset button, which
-- sits in its own column right of every control. Glow style and color style every glow of the
-- entry (spell alert, ready, buff while active and stack glows). Stack rows (0 = off) serve buffs
-- and cooldowns that show their buff; "Color stacks from" also holds the stack color (its swatch
-- opens a color list, reset clears both). Every row explains itself on its label (help).
local POP_W, POP_MAX = 396, 534
-- Label column and the x where every row's control starts.
local LABEL_W, POP_X = 150, 154
Page.POP_X = POP_X
local FIELDS = Page.FIELDS
local SWATCHES, COLOR_MENU
local SWATCH, SWATCH_STEP, STACK_SWATCH = 16, 17, 18
local STACK_COLOR = CDM.SPELL_DEFAULTS.stackColor
local pop

-- A totem slot (kind t) counts its totem down: no charges, glows, ready
-- state or use. Its appearance, spell conditions and supported coverage can
-- be edited here.
local TOTEM_FIELDS = { swipe = true, timeText = true, threshold = true, tenthsSeconds = true, icon = true, barColor = true, barText = true,
    requireSpell1 = true, requireSpell2 = true, requireSpell3 = true, excludeSpell1 = true, excludeSpell2 = true, excludeSpell3 = true }
local function CoverageSlot(key)
    if not Suite.Client.isForever or CDM.EntryKind(key) ~= "t" then return end
    local slot = CDM.EntryID(key)
    if not slot or (slot ~= AIR_TOTEM_SLOT and slot ~= EARTH_TOTEM_SLOT) then return end
    local _, class = UnitClass("player")
    if Public(class) and class == "SHAMAN" then return slot end
end
-- aura includes linked cooldowns. Bars include cooldowns drawn as timers.
local function Applies(field, family, kind, aura, barKind, bars, key)
    if kind == "m" then return CDM.MultiDotOption(key, field.key) and (not field.bars or bars) end
    if kind == "x" then return field.section and field.section.add ~= nil or false end
    if field.dynamic and not Page.DynamicChoices(field, key) then return false end
    if field.key == "totemPulse" then
        if kind ~= "t" or not Suite.Client.isForever or CDM.EntryID(key) ~= WATER_TOTEM_SLOT then return false end
        local _, class = UnitClass("player")
        return Public(class) and class == "SHAMAN"
    end
    if field.key == "totemCoverage" then return kind == "t" and CoverageSlot(key) ~= nil end
    if kind == "t" then return TOTEM_FIELDS[field.key] == true and not (field.bars and not bars) end
    if field.timer and barKind ~= CDM.KIND.AURA_BAR then return false end
    if field.blizzardOnly and kind ~= "b" then return false end
    if field.bars and not bars then return false end
    if field.itemOnly and kind ~= "i" and kind ~= "e" then return false end
    if field.overlay then return family == FAMILY.COOLDOWN and aura == true and not bars end
    if field.stack then return family == FAMILY.AURA or aura == true end
    if family == FAMILY.AURA then return field.aura == true end
    if not field.cd then return false end
    return not (field.spellOnly and (kind == "i" or kind == "e"))
end
Page.FieldApplies = Applies
local function BarSetting(suffix)
    if pop.dot then return Page.DotDefault(suffix) end
    local key = KEYS[pop.slot] and KEYS[pop.slot][suffix]
    if key then return P.Get(ID, key) end
end
local function BarValue(field)
    if pop.dot then return Page.DotDefault(field.key) end
    if field.global then return P.Get(ID, field.global) end
    if field.key == "showGCD" then return P.Get(ID, "showGCD") end
    -- Match K.BarTime and K.BarStacks. Timer bars also follow "Show time",
    -- cooldown icons also "Show charges".
    if field.key == "timeText" then
        return Page.PlaceCountdown(BarSetting("cdText") ~= false and (not pop.bars or BarSetting("barTime") ~= false))
    end
    if field.key == "stackText" then
        return BarSetting("stackText") ~= false and not (pop.family ~= FAMILY.AURA and BarSetting("charges") == false)
    end
    return field.bar and BarSetting(field.bar)
end

-- "Own options: ..." for tooltips, built once per entry and stored string.
local customLines, customText = {}, nil
local customSpec
function Page.CustomLine(key, spec, spells)
    Page.CompleteFields()
    local text = P.Get(ID, "spellsData")
    spec = spec or Page.Spec()
    if customText ~= text or customSpec ~= spec then
        for entry in pairs(customLines) do customLines[entry] = nil end
        customText = text
        customSpec = spec
    end
    local line = customLines[key]
    if line == nil then
        local fields = (spells or Page.EffectiveSpells(spec))[key]
        line = false
        if fields then
            local names = {}
            local resources = Page.ResourceMode(key, fields)
            for i = 1, #FIELDS do
                local field = FIELDS[i]
                if fields[field.key] ~= nil or (field.color and fields[field.color] ~= nil) then
                    names[#names + 1] = Page.SampleLabel(field, fields[field.key], Tr(Page.SpellRowLabel(field, resources, nil, fields)), fields)
                end
            end
            if #names > 0 then line = Tr("Own options") .. ": " .. table.concat(names, ", ") end
        end
        customLines[key] = line
    end
    return line or nil
end
-- Stacks need a visible buff duration on cooldowns.
local function StacksShown(fields)
    if pop.family == FAMILY.AURA or fields and fields.itemAura then return true end
    local value = fields and fields.showAura
    if value == nil then
        local key = KEYS[pop.slot] and KEYS[pop.slot].showAura
        value = key and P.Get(ID, key)
    end
    return value == true
end
local function SetField(field, value)
    local ok, reason = Page.SetSpellField(pop.key, field.key, value)
    if not ok then Page.Fail(reason) end
end
local function ResetClick(self)
    local field = self.row.field
    if self.row.edit then self.row.edit.dirty = nil end
    if field.kind == "placeChoice" then return Page.ResetPlaceChoice(field.key) end
    if not field.clears then
        SetField(field, nil)
        return
    end
    local ok, reason = Page.ClearSpellFields(pop.key, field.clears)
    if not ok then Page.Fail(reason) end
end
-- An explicit Off overrides the shared setting until reset.
local function BoolClick(self)
    local field = self.row.field
    if field.key == "timeText" then
        SetField(field, self.value and CDM.CHOICE.YES or CDM.CHOICE.NO)
    elseif field.switch and not Page.spellSpecScope then
        SetField(field, self.value == true or nil)
    else
        SetField(field, self.value)
    end
end
-- self.field: an inline choice (the stack comparison) inside another row.
-- The first choice clears a shared choice; a specialization stores it
-- (field.zero), so it does not inherit the shared one.
local function ChoiceClick(self)
    local field, currentOwner = self.field or self.row.field, Page.PinSpellChoice(pop)
    local current = Page.SpellField(pop.key, field.key) or 0
    if current == field.zero then current = 0 end
    local function Pick(value)
        if currentOwner and not currentOwner() then return end
        value = tonumber(value) or 0
        if value == 0 then value = Page.spellSpecScope and field.zero or nil end
        SetField(field, value)
    end
    if W.OpenDropdown then
        Page.dropdownOpen = true
        if field.key == "glowStyle" then return Page.OpenGlowStyles(self, field.menu, current, Pick) end
        if field.dynamic then Page.DynamicChoices(field, pop.key) end
        Page.BindSpellChoice(self, field.key, field.zero)
        return W.OpenDropdown(self, field.menu, current, Pick)
    end
    -- Without Menu2's list, step through the choices.
    local menu, index = field.menu, 1
    for i = 1, #menu do if menu[i].value == current then index = i end end
    Pick(menu[index % #menu + 1].value)
end
-- Fields with "off" start at 0; stepped back to it they clear, or, in a
-- specialization, store 0 (off over a shared count).
local function StepClick(self)
    local field = self.row.field
    local current = Page.SpellField(pop.key, field.key)
    if current == nil then current = field.off and 0 or tonumber(BarValue(field)) or 0 end
    local multiplier = IsControlKeyDown() and 10 or IsShiftKeyDown() and 5 or 1
    local value = Page.BoundPopoverNumber(field, current + self.delta * field.step * multiplier)
    SetField(field, not (field.off and value == 0 and not Page.StoresOff(pop.key, field.key)) and value or nil)
end
-- The chosen color clicked again follows the bar: cleared, or, in a
-- specialization, stored as "" (the bar's color over a shared color).
local function SwatchClick(self)
    local field = self.row.field
    local current = Page.SpellField(pop.key, field.key)
    if not (current and current:lower() == self.hex) then
        SetField(field, self.hex)
    else
        SetField(field, Page.spellSpecScope and "" or nil)
    end
end
local function DefaultColor(field)
    if pop.dot and field.color == "thresholdColor" then return P.Get(ID, "multiDotWarnColor") end
    return field.colorGlobal and P.Get(ID, field.colorGlobal) or STACK_COLOR
end
-- An inherited color ("") clears a shared choice; a specialization stores it.
local function ColorClick(self)
    local field, key, currentOwner = self.row.field, pop.key, Page.PinSpellChoice(pop)
    local name, menu = field.color, COLOR_MENU
    local current = Page.SpellField(key, name) or ""
    if field.colorGlobal then
        local inherited = DefaultColor(field)
        if Page.OpenPopoverWarningColor(self, field, key, current ~= "" and current or inherited) then return end
        menu = Page.PopoverWarningColors(inherited)
    end
    local function Pick(value)
        if currentOwner and not currentOwner() then return end
        local ok, reason = Page.SetSpellField(key, name, (value ~= "" or Page.spellSpecScope) and value or nil)
        if not ok then Page.Fail(reason) end
    end
    if W.OpenDropdown then
        Page.dropdownOpen = true
        Page.BindSpellChoice(self, name, "")
        W.OpenDropdown(self, menu, current, Pick)
        return
    end
    -- Without Menu2's list, step through the colors.
    local index = 1
    for i = 1, #menu do if menu[i].value == current then index = i end end
    Pick(menu[index % #menu + 1].value)
end
local function ColorEnter(self)
    local field = self.row.field
    if field.colorLabel then
        ShowTip(self, Tr(field.colorLabel), Tr(field.help))
        return
    end
    ShowTip(self, Tr("Stack color"), Tr("Stacks show in this color from the number on the left."))
end
-- None clears a shared sound; a specialization stores it ("", silent).
local function SoundClick(self)
    local field, currentOwner = self.row.field, Page.PinSpellChoice(pop)
    Page.OpenSoundPicker(self, Page.SpellField(pop.key, field.key) or "", function(value)
        if currentOwner and not currentOwner() then return end
        SetField(field, (value ~= "" or Page.spellSpecScope) and value or nil)
    end)
end
local function PlayClick(self) Page.PlaySound(Page.SpellField(pop.key, self.row.field.key)) end
local function NewSwatch(row, size, onClick)
    local swatch = PixelLayoutRegion(CreateFrame("Button", nil, row))
    swatch:SetSize(size, size)
    swatch.edge = swatch:CreateTexture(nil, "BACKGROUND")
    swatch.edge:SetAllPoints(swatch)
    swatch.fill = swatch:CreateTexture(nil, "ARTWORK")
    swatch.fill:SetPoint("TOPLEFT", swatch, "TOPLEFT", 2, -2)
    swatch.fill:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -2, 2)
    swatch.row = row
    swatch:SetScript("OnClick", onClick)
    return swatch
end
-- The comparison in front of its threshold reads "Glow at stacks >= 3"; its
-- tooltip says the rule in words.
local OP_W = 40
local function OpMenuItem(field, value)
    local menu = field.menu
    for i = 1, #menu do if menu[i].value == (value or 0) then return menu[i] end end
    return menu[1]
end
local function StackRule(row)
    local fields = Page.SpellFields(pop.key)
    local count = fields and fields[row.field.key]
    if not count or count == 0 then return Tr(row.field.offRule) end
    return format(Tr(OpMenuItem(row.op.field, fields[row.field.op]).rule), count)
end
local function OpEnter(self)
    ShowTip(self, Tr(self.field.label), Tr(self.field.help), StackRule(self.row))
end
local function NumberControls(row, x)
    local field = row.field
    if field.op then
        row.op = Button(row, "", OP_W, 20, ChoiceClick)
        row.op.row, row.op.field = row, field.opField
        Page.Chevron(row.op)
        row.op:SetPoint("LEFT", row, "LEFT", x, 0)
        row.op:HookScript("OnEnter", OpEnter)
        row.op:HookScript("OnLeave", HideTip)
        x = x + OP_W + 4
    end
    row.minus = Button(row, "-", 22, 20, StepClick)
    row.minus.row, row.minus.delta = row, -1
    row.minus:SetPoint("LEFT", row, "LEFT", x, 0)
    -- A click on the value types it (CooldownManagerPopoverInputs.lua).
    row.value = Button(row, "", 36, 20, Page.BeginPopoverNumber)
    row.value.row = row
    row.value:SetPoint("LEFT", row.minus, "RIGHT", 2, 0)
    row.plus = Button(row, "+", 22, 20, StepClick)
    row.plus.row, row.plus.delta = row, 1
    row.plus:SetPoint("LEFT", row.value, "RIGHT", 2, 0)
    if field.color then
        row.swatch = NewSwatch(row, STACK_SWATCH, ColorClick)
        row.swatch:SetPoint("LEFT", row.plus, "RIGHT", 8, 0)
        row.swatch:SetScript("OnEnter", ColorEnter)
        row.swatch:SetScript("OnLeave", HideTip)
    end
    if field.fallback then
        row.hint = Label(row, "GameFontDisableSmall", "", "muted")
        row.hint:SetPoint("LEFT", row.swatch or row.plus, "RIGHT", 6, 0)
        row.hint:SetWidth(60)
    end
end

-- The label explains its row; a dimmed row (row.dimmed is the reason) also says why.
local STACK_DIM = "Needs \"Show active buff duration\"."
local function LabelEnter(self)
    local row = self.row
    ShowTip(self, row.label:GetText(), row.placeHelp or Tr(row.field.help), row.op and StackRule(row) or nil, row.dimmed and Tr(row.dimmed) or nil)
end
-- The glow color swatches. A stored color that is none of them (imported)
-- shows as a ninth, selected swatch that names it; like any chosen swatch,
-- clicked it follows the bar. No picker: one color route.
local function CustomColorEnter(self)
    ShowTip(self, format(Tr("Glow color: #%s"), self.hex))
end
local function ColorControls(row, x)
    row.swatches = {}
    for i = 1, #SWATCHES + 1 do
        local swatch = NewSwatch(row, SWATCH, SwatchClick)
        swatch:SetPoint("LEFT", row, "LEFT", x + (i - 1) * SWATCH_STEP, 0)
        if SWATCHES[i] then
            local r, g, b = P.RGB(SWATCHES[i])
            swatch.fill:SetColorTexture(r, g, b, 1)
            swatch.hex = SWATCHES[i]
        else
            swatch:SetScript("OnEnter", CustomColorEnter)
            swatch:SetScript("OnLeave", HideTip)
            swatch:Hide()
        end
        row.swatches[i] = swatch
    end
end
-- value "": a specialization follows the bar, so no swatch is selected.
local function PaintColors(row, value)
    local hex, found = value and value ~= "" and value:lower() or nil, false
    local ar, ag, ab = Accent()
    for i = 1, #SWATCHES do
        local swatch = row.swatches[i]
        if swatch.hex == hex then
            found = true
            swatch.edge:SetColorTexture(ar, ag, ab, 1)
        else
            swatch.edge:SetColorTexture(0, 0, 0, 0.8)
        end
    end
    local custom = row.swatches[#SWATCHES + 1]
    custom:SetShown(hex ~= nil and not found)
    if hex and not found then
        custom.hex = hex
        local r, g, b = P.RGB(hex)
        custom.fill:SetColorTexture(r, g, b, 1)
        custom.edge:SetColorTexture(ar, ag, ab, 1)
    end
end
-- A text box of a row: kind "spell", "icon" or "number" (the box a value
-- click opens). CooldownManagerPopoverInputs.lua stores what is typed.
function Page.NewPopoverEdit(row, kind, width)
    local edit = PixelLayoutRegion(CreateFrame("EditBox", nil, row, "InputBoxTemplate"))
    edit:SetSize(width, 20)
    edit:SetAutoFocus(false)
    edit:SetNumeric(kind == "icon")
    edit:SetMaxLetters(kind == "spell" and 100 or kind == "text" and 40 or 10)
    local numeric = kind == "icon" or kind == "number"
    -- Signed/fractional values ("-12.5") fit inside the 80 box with slim insets.
    if numeric and edit.SetTextInsets then edit:SetTextInsets(3, 3, 0, 0) end
    if T.SkinEditBox then T.SkinEditBox(edit) end
    -- Compact 20 field keeps its height; numbers use the Suite checkbox role.
    -- Spell and free-text boxes keep their existing font.
    if numeric and T.ApplyMenuFont then T.ApplyMenuFont(edit, nil, P.SettingFontRole()) end
    edit.row = row
    Page.InitPopoverInput(edit, kind)
    row.edit = edit
    return edit
end
local function InputControls(row, kind, x)
    local edit = Page.NewPopoverEdit(row, kind, kind == "text" and 150 or kind == "spell" and 118 or 80)
    edit:SetPoint("LEFT", row, "LEFT", x + 4, 0)
    if kind == "text" then return Page.PrepareSpeechPreview(row) end
    row.preview = P.Suite.PrepareIconTexture(row:CreateTexture(nil, "ARTWORK"), true)
    row.preview:SetSize(20, 20)
    row.preview:SetPoint("LEFT", edit, "RIGHT", 8, 0)
end
local CONTROLS = { number = NumberControls, color = ColorControls, share = Page.ShareControls, placeChoice = Page.PlaceChoiceControls }
local function Row(field)
    local row = pop.rows[field.key]
    if row then return row end
    local parent = pop.pages[field.section.tab]
    row = CreateFrame("Frame", nil, parent)
    row:SetSize(parent:GetWidth(), 24)
    row.field = field
    row.label = Label(row, "GameFontHighlightSmall", "")
    row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.label:SetWidth(LABEL_W)
    row.label:SetWordWrap(true)
    row.label:SetMaxLines(2)
    row.tip = CreateFrame("Frame", nil, row)
    row.tip:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.tip:SetSize(LABEL_W, 20)
    row.tip:EnableMouse(true)
    row.tip.row = row
    row.tip:SetScript("OnEnter", LabelEnter)
    row.tip:SetScript("OnLeave", HideTip)
    row.reset = Button(row, "Reset", 46, 20, ResetClick)
    row.reset.row = row
    row.reset:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    local x, kind = POP_X, field.kind
    if kind == "bool" then
        local width = field.section.tab == "quick" and 81 or 73
        row.on = Button(row, "On", width, 20, BoolClick)
        Page.FitSpellCaption(row.on)
        row.on.row, row.on.value = row, true
        row.on:SetPoint("LEFT", row, "LEFT", x, 0)
        row.off = Button(row, "Off", width, 20, BoolClick)
        Page.FitSpellCaption(row.off)
        row.off.row, row.off.value = row, false
        row.off:SetPoint("LEFT", row.on, "RIGHT", 4, 0)
    elseif kind == "choice" or kind == "sound" then
        row.choice = Button(row, "", kind == "sound" and 106 or 150, 20, kind == "sound" and SoundClick or ChoiceClick)
        row.choice.row = row
        Page.Chevron(row.choice)
        row.choice:SetPoint("LEFT", row, "LEFT", x, 0)
        if kind == "sound" then
            row.play = Button(row, "Play", 42, 20, PlayClick)
            row.play.row = row
            row.play:SetPoint("LEFT", row.choice, "RIGHT", 2, 0)
        end
    elseif CONTROLS[kind] then
        CONTROLS[kind](row, x)
    elseif kind == "icon" or kind == "spell" or kind == "text" then
        InputControls(row, kind, x)
        if field.section.add then Page.PrepareTalentInput(row) end
    end
    -- Every control of the row (label help included) scrolls the popover.
    for _, child in ipairs({ row:GetChildren() }) do Page.ForwardWheel(child, pop.scroll) end
    pop.rows[field.key] = row
    return row
end

-- An empty color follows the default, even over a shared choice.
local function PaintNumber(row, field, value, companion, custom)
    if companion == "" then companion = nil end
    local shown = value
    if shown == nil then shown = field.off and 0 or tonumber(BarValue(field)) or 0 end
    row.shownNumber = shown
    ButtonText(row.value, field.off and shown == 0 and Tr("Off") or tostring(shown))
    row.value:SetAlpha(value ~= nil and 1 or 0.6)
    if row.hint then
        local showHint = value == nil and not (row.swatch and custom)
        SetRaw(row.hint, showHint and Tr(pop.dot and "Multi-DoT" or field.fallback) or "")
    end
    local swatch = row.swatch
    if swatch then
        local r, g, b = P.RGB(companion or DefaultColor(field))
        swatch.fill:SetColorTexture(r, g, b, 1)
        if companion then r, g, b = Accent() else r, g, b = 0, 0, 0 end
        swatch.edge:SetColorTexture(r, g, b, companion and 1 or 0.8)
        swatch:SetAlpha(shown > 0 and 1 or 0.5)
    end
end
local function PaintRow(row, fields)
    local field = row.field
    if field.kind == "placeChoice" then return Page.PaintPlaceChoice(row) end
    local value = fields and fields[field.key]
    local companion = field.color and fields and fields[field.color] or nil
    local own = Page.OwnSpellFields(pop.key)
    local partner = field.color or field.op
    local custom = own and (own[field.key] ~= nil or (partner and own[partner] ~= nil)) or false
    SetRaw(row.label, Tr(Page.SpellRowLabel(field, pop.resources, pop.family == FAMILY.AURA, fields)))
    local r, g, b
    if custom then r, g, b = Accent() else r, g, b = TextColor() end
    row.label:SetTextColor(r, g, b)
    row.reset:SetShown(custom)
    -- Stack rows of a cooldown whose buff is not shown stay editable, dimmed.
    row.dimmed = (field.stack or field.overlay) and not StacksShown(fields) and STACK_DIM or nil
    local enabled = Page.GateSpellRow(row, fields, BarValue, BarSetting, pop.item)
    row:SetAlpha(enabled and not row.dimmed and 1 or 0.45)
    local kind = field.kind
    if kind == "bool" then
        if field.key == "timeText" then
            value = Page.CountdownShown(fields, BarValue)
        elseif value == nil and not field.switch then
            value = BarValue(field)
        end
        row.on:SetActive(value == true)
        row.off:SetActive(value ~= true)
    elseif kind == "choice" then
        -- A specialization's stored first choice reads as the first choice.
        local menu, choice = field.menu, value
        if choice == field.zero then choice = nil end
        -- A row that follows the bar names the bar's current choice.
        local shown = choice
        if shown == nil and field.fromBar then shown = field.fromBar[BarValue(field)] end
        if shown == nil and field.key == "glowStyle" then shown = BarSetting("glowStyle") or 1 end
        if shown == nil and field.key == "desat" then shown = BarSetting("desat") and 3 or 2 end
        local text = menu[1].text
        for i = 1, #menu do if menu[i].value == (shown or 0) then text = menu[i].short or menu[i].text end end
        if choice == nil and field.key == "auraUnit" and (pop.unit == "player" or pop.unit == "target") then
            -- What Automatic picked, when the runtime says so.
            ButtonText(row.choice, Tr(pop.unit == "target" and "Automatic: target" or "Automatic: you"))
        else
            ButtonText(row.choice, Tr(text))
        end
    elseif kind == "number" then
        PaintNumber(row, field, value, companion, custom)
        if row.op then ButtonText(row.op, OpMenuItem(row.op.field, fields and fields[field.op]).mark) end
    elseif kind == "color" then
        PaintColors(row, value)
    elseif kind == "share" then
        Page.PaintShare(row)
    elseif kind == "sound" then
        ButtonText(row.choice, value and Page.SoundLabel(value) or Tr("None"))
        row.play:SetEnabled(value ~= nil and value ~= "")
    elseif kind == "text" then
        Page.PaintPopoverInput(row.edit, value or "")
    elseif kind == "icon" or kind == "spell" then
        if value == 0 then value = nil end
        if field.section.add then value = CDM.TalentParts(value) or value end
        local name = value and kind == "spell" and C_Spell.GetSpellName(value)
        Page.PaintPopoverInput(row.edit, value and (Public(name) and name or tostring(value)) or "")
        if value and kind == "spell" then
            SetIcon(row.preview, C_Spell.GetSpellTexture(value))
        else
            SetIcon(row.preview, value or pop.texture)
        end
        if field.section.add then Page.PaintTalentInput(row, value, custom) end
    end
    if Page.spellSpecScope and not custom and value ~= nil and row.hint then SetRaw(row.hint, Tr("Shared")) end
end

local function RemoveClick()
    local key, slot, name = pop.key, pop.slot, Public(pop.entryName) and pop.entryName or nil
    pop:Hide()
    Page.RemoveWithUndo(slot, key, name)
end
local function MoveClick(self)
    local values, n = pop.moveValues, 0
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        if slot ~= pop.slot and Page.IsOn(slot) then
            n = n + 1
            local item = values[n] or {}
            values[n] = item
            item.value, item.text, item.translate = slot, Page.BarName(slot), false
            item.disabled = Page.Family(slot) ~= pop.family
            item.tooltip = item.disabled and Tr(Page.FamilyError(pop.family)) or nil
        end
    end
    for i = n + 1, #values do values[i] = nil end
    if n == 0 then
        Page.Fail("Turn on another bar first.")
        return
    end
    if not W.OpenDropdown then return end
    Page.dropdownOpen = true
    W.OpenDropdown(self, values, nil, function(slot)
        local key, family = pop.key, pop.family
        local name = Public(pop.entryName) and pop.entryName or key
        pop:Hide()
        local ok, reason = Page.MoveEntry(key, slot, nil, family)
        if ok then Page.Note(format(Tr("Moved %s to %s."), name, Page.BarName(slot))) else Page.Fail(reason) end
    end)
end
local function ResetSpellClick()
    if P.Combat() or not Page.FlushPopoverInputs() or not Page.OwnSpellFields(pop.key) then return end
    local key, scope, spec = pop.key, Page.spellSpecScope, Page.Spec()
    local name = Public(pop.entryName) and pop.entryName or key
    P.Confirm("suite.cdm.resetSpell", format(Tr("Reset every option of %s?"), name), function()
        if Page.spellSpecScope ~= scope or scope and Page.Spec() ~= spec then return end
        if pop.key == key then
            for _, row in pairs(pop.rows) do if row.edit then row.edit.dirty = nil end end
        end
        local ok, reason = Page.ResetSpell(key)
        if not ok then Page.Fail(reason) end
    end, Tr("Reset"), Tr("Cancel"))
end
local function CoverageReportSlot(key)
    local slot = CoverageSlot(key)
    if not slot or not Suite.ReportTotemCoverage then return end
    local fields = Page.SpellFields(key, true)
    if fields and fields.totemCoverage == true then return slot end
end
local function MoreClick(self)
    if P.Combat() or not W.OpenDropdown or not Page.FlushPopoverInputs() then return end
    local items = {}
    if CDM.EntryKind(pop.key) ~= "b" then items[1] = { value = 4, text = "Copy to all specs" } end
    local slot = CoverageReportSlot(pop.key)
    if slot then items[#items + 1] = { value = 5, text = "Report totem coverage" } end
    local key = pop.key
    Page.dropdownOpen = true
    W.OpenDropdown(self, items, nil, function(value)
        if not pop:IsShown() or pop.key ~= key or P.Combat() then return end
        if value == 4 then
            local ok, result = Page.CopyToSpecs(pop.slot, key)
            if not ok then return Page.Fail(result) end
            Page.Note(result == 0 and Tr("Every specialization already has it.") or format(Tr("Copied to %d specializations."), result))
        elseif value == 5 and slot and CoverageReportSlot(key) == slot then Suite.ReportTotemCoverage(slot) end
    end)
end
local function EnsurePopover()
    if pop then return pop end
    Page.PreparePopoverFields()
    SWATCHES, COLOR_MENU = Page.POPOVER_SWATCHES, Page.COLOR_MENU
    pop = Page.NewPopup(POP_W, 300, { solid = true })
    Page.popover = pop
    pop.rows, pop.moveValues, pop.headers = {}, {}, {}
    pop.icon = P.Suite.PrepareIconTexture(pop:CreateTexture(nil, "ARTWORK"), true)
    pop.icon:SetSize(36, 36)
    pop.icon:SetPoint("TOPLEFT", pop, "TOPLEFT", 12, -10)
    pop.title = Label(pop, "GameFontNormal", "")
    pop.title:SetPoint("TOPLEFT", pop.icon, "TOPRIGHT", 8, -1)
    pop.sub = Label(pop, "GameFontDisableSmall", "", "muted")
    pop.sub:SetPoint("TOPLEFT", pop.title, "BOTTOMLEFT", 0, -4)
    pop.close = Button(pop, "x", 24, 22, function() pop:Hide() end)
    pop.close:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -12, -10)
    pop.reset = Button(pop, "", 24, 22, ResetSpellClick)
    pop.reset:SetPoint("RIGHT", pop.close, "LEFT", -6, 0)
    pop.reset.icon = P.ResetIcon(pop.reset, 14)
    pop.reset.icon:SetPoint("CENTER", pop.reset, "CENTER", 0, 0)
    pop.reset:HookScript("OnEnter", function(self) ShowTip(self, Tr("Reset this spell")) end)
    pop.reset:HookScript("OnLeave", HideTip)
    pop.more = Button(pop, "", 24, 22, MoreClick)
    pop.more:SetPoint("RIGHT", pop.reset, "LEFT", -6, 0)
    P.ArrowIcon(pop.more, "down", 10)
    pop.more:HookScript("OnEnter", function(self) ShowTip(self, Tr("More")) end)
    pop.more:HookScript("OnLeave", HideTip)
    pop.detach = Page.DetachButton(pop)
    pop.detachWidth = T.MeasureButtonWidth and T.MeasureButtonWidth(pop.detach, 64, 104) or 64
    pop.detach:SetWidth(pop.detachWidth)
    local half = (POP_W - 32) / 2
    pop.move = Button(pop, "Move to bar", half, 24, MoveClick)
    Page.Chevron(pop.move)
    pop.move:SetPoint("TOPLEFT", pop, "TOPLEFT", 12, -52)
    pop.remove = Button(pop, "Remove from bar", half, 24, RemoveClick)
    pop.remove:SetPoint("LEFT", pop.move, "RIGHT", 8, 0)
    local measured = T.MeasureButtonWidth and T.MeasureButtonWidth(pop.remove, half, half + 32)
    if measured and measured > half then
        pop.remove:SetWidth(measured)
        pop.move:SetWidth(2 * half - measured)
    end
    pop.actions = { pop.remove, pop.move, pop.reset, [5] = pop.detach }
    Page.BuildSpellScope(pop, POP_W)
    Page.BuildSpellTabs(pop, POP_W)
    pop.OnClosed = function(self)
        Page.EndGlowPreview()
        Page.FlushPopoverInputs()
        self.draft = nil
        Light(self.anchor, false)
    end
    return pop
end
-- Section headers: the section's name in the accent color and a thin rule,
-- one pooled frame per section, shown above the first row it holds.
local SECTION_H = 20
local function Header(section, y)
    local page = pop.pages[section.tab]
    local header = pop.headers[section]
    if not header then
        header = CreateFrame("Frame", nil, page)
        header:SetSize(page:GetWidth(), SECTION_H)
        header.label = Label(header, "GameFontNormalSmall", "")
        header.label:SetPoint("LEFT", header, "LEFT", 0, 0)
        SetRaw(header.label, Tr(section.label))
        header.line = header:CreateTexture(nil, "ARTWORK")
        header.line:SetHeight(1)
        header.line:SetPoint("LEFT", header.label, "RIGHT", 8, 0)
        header.line:SetPoint("RIGHT", header, "RIGHT", 0, 0)
        pop.headers[section] = header
    end
    local r, g, b = Accent()
    header.label:SetTextColor(r, g, b)
    header.line:SetColorTexture(r, g, b, 0.25)
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
    header:Show()
end
-- A label may wrap to two lines; its row grows to fit and keeps the
-- controls centered on it. Single-line rows keep their 26 px step.
local function RowHeight(row)
    local height = max(24, math.ceil(row.label:GetStringHeight() or 14) + 4)
    row:SetHeight(height)
    row.tip:SetHeight(height)
    return height + 2 + (row.noteHeight or 0)
end
local function PaintSection(section, fields, kind, barKind, hasAura, search)
    local page = pop.pages[section.tab]
    local y, started, nextKey = page.rowsHeight, false, nil
    if section.add then
        Header(section, y)
        y, started = y + SECTION_H, true
    end
    for _, field in ipairs(section.fields) do
        local row = pop.rows[field.key]
        local redundant = pop.resources and field.key == "readyResources" or field.resources and not pop.resources or Page.SetByOwner(field, fields)
        local shown = not field.inline and not redundant
            and Applies(field, pop.family, kind, hasAura, barKind, pop.bars, pop.key)
        if shown and section.add and not (fields and fields[field.key]) then
            if search == field.key then pop.draft = field.key end
            shown = pop.draft == field.key
            if not shown then nextKey = nextKey or field.key end
        end
        if field.sample then y = Page.ActionSample(pop, page, y, shown and fields, field.key) end
        if shown then
            if not started then
                Header(section, y)
                y, started = y + SECTION_H, true
            end
            if search and (search == field.key or search == field.op) and section.tab ~= "quick" then
                pop.tab = section.tab
            end
            row = Row(field)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
            PaintRow(row, fields)
            row:Show()
            y = y + RowHeight(row)
        elseif row then
            row:Hide()
        end
    end
    if section.add then y = Page.TalentControls(pop, section, y, nextKey) end
    page.rowsHeight = y
end
local function Subtitle(kind)
    if kind == "t" or pop.item then return Page.Identity(pop.key) end
    if pop.family ~= FAMILY.AURA then return Tr("Cooldown") end
    return Tr((pop.auraHelpful == false or pop.auraHelpful == nil and pop.unit == "target") and "Debuff" or "Buff")
end
function Page.PaintPopover()
    if not pop then return end
    local fields = Page.SpellFields(pop.key)
    local kind = CDM.EntryKind(pop.key)
    local barKind = Page.SpellContext(pop, kind, fields, BarSetting)
    SetIcon(pop.icon, pop.texture)
    SetRaw(pop.title, Public(pop.entryName) and pop.entryName or pop.key)
    SetRaw(pop.sub, (pop.dot and Tr("Multi-DoT") or Page.BarName(pop.slot)) .. "  \194\183  " .. Subtitle(kind))
    local custom = Page.OwnSpellFields(pop.key) ~= nil
    pop.reset:SetEnabled(custom)
    pop.reset.icon:SetAlpha(custom and 1 or 0.4)
    pop.actions[4] = not pop.dot and kind ~= "b" and pop.more or nil
    pop.more:SetShown(pop.actions[4] ~= nil)
    local titleWidth = POP_W - 130 - (pop.actions[4] and 30 or 0) - Page.PlaceDetach(pop, kind)
    pop.title:SetWidth(titleWidth)
    pop.sub:SetWidth(titleWidth)
    Page.PaintSpellScope(pop)
    local hasAura = pop.hasAura or fields and (fields.replaceAura or 0) > 0
    local search = not pop.dot and Page.searchSpellSlot == Page.selected and Page.searchSpellOption
    for _, header in pairs(pop.headers) do header:Hide() end
    for _, page in pairs(pop.pages) do page.rowsHeight = 0 end
    pop.pages.talents.rowsHeight = 24
    for _, section in ipairs(Page.POPOVER_SECTIONS) do PaintSection(section, fields, kind, barKind, hasAura, search) end
    for _, page in pairs(pop.pages) do page:SetHeight(max(1, page.rowsHeight)) end
    Page.LayoutSpellTabs(pop, POP_W, POP_MAX)
    Page.PaintSpellOptionFeedback(pop)
end
-- Opens the entry of a spell tile, anchored under the tile or under anchor
-- (its icon in the preview). The same spell clicked there again closes it.
function Page.TogglePopover(tile, anchor)
    anchor = anchor or tile
    local slot = tile.multiDot and "multiDot" or Page.selected
    if pop and pop:IsShown() and pop.key == tile.key and pop.slot == slot and pop.anchor == anchor then
        pop:Hide()
        return false
    end
    if P.Combat() or not tile.key then return false end
    if tile.grid then tile.grid:Pick(tile) end
    EnsurePopover()
    -- Typed input belongs to its entry: stored first, emptied for another one.
    Page.FlushPopoverInputs(pop.key ~= tile.key)
    pop.draft = nil
    Page.ClosePopups(pop)
    if pop:IsShown() and pop.anchor ~= anchor then Light(pop.anchor, false) end
    pop.key, pop.slot, pop.family, pop.hasAura = tile.key, slot, tile.family, tile.aura == true
    if tile.key:sub(1, 1) == "x" then pop.tab = "talents" end
    pop.auraHelpful = tile.auraHelpful
    pop.entryName, pop.texture, pop.unit = tile.name, tile.texture, tile.unit
    Page.PlacePopup(pop, anchor)
    pop.scroll:SetVerticalScroll(0)
    Page.PaintPopover()
    pop:Show()
    if not pop.dot and Page.ui and not Page.OpenSpellSample(Page.ui, pop) then return false end
    Page.SpellPointer(pop)
    -- The host already smooths this ScrollFrame: the skin adopts the authored
    -- content only, or it adds a second translation to every scroll update.
    P.Suite.Skin.RegisterMenu(pop, "cdmMenuMotion", true)
    P.Suite.Skin.AnimateContent(pop.content, pop.key, "cdmMenuMotion")
    if pop.anchor == anchor then Light(anchor, true) end
    return true
end
-- The preview moves the open popover to the icon that now holds its entry.
function Page.MovePopover(anchor)
    if not (pop and pop:IsShown()) then return end
    if pop.anchor == anchor then
        -- A live bar that moved or grew keeps its popover beside it.
        if pop.liveCanvas then Page.PositionSpellPopup(pop, anchor) end
        return
    end
    Light(pop.anchor, false)
    Page.PositionSpellPopup(pop, anchor)
    Light(anchor, true)
end
