local _, P = ...
-- Cooldown manager page, per-spell popover: what the player types into its
-- boxes (spell and icon file ID inputs, and the number a value click opens).
-- Enter and leaving the box store valid input once; Escape restores the
-- stored value. Invalid input keeps its text and shows why, except a number,
-- which goes back to its stored value. The popover stores what is left when
-- it closes, scope or entry change.
local Page, CDM = P.CDMPage, P.Suite.CDM
if not Page then return end
local floor, max, min = math.floor, math.max, math.min

function Page.BoundPopoverNumber(field, value)
    local units = 1 / field.step
    -- The cap comes last: a maximum may lie between two steps.
    return min(field.max, floor(max(0, value) * units + .5) / units)
end

local function StoredText(edit)
    local value = Page.SpellField(Page.popover.key, edit.row.field.key)
    if value == nil or (value == 0 and edit.inputKind ~= "number") then return "" end
    if edit.inputKind == "spell" then value = CDM.TalentParts(value) or value end
    local name = edit.inputKind == "spell" and C_Spell.GetSpellName(value)
    return Page.Public(name) and name or tostring(value)
end
-- A repaint shows the stored value, never over typed text.
function Page.PaintPopoverInput(edit, text)
    if edit.dirty or edit:HasFocus() then return end
    edit.savedText = text
    edit:SetText(text)
end
-- valid, value: the value to store (nil clears) or why the text is invalid.
local function InputValue(edit, text)
    local field, kind = edit.row.field, edit.inputKind
    if kind == "number" then
        if field.step < 1 then text = text:gsub(",", ".") end
        local value = tonumber(text)
        if not value or value ~= value then return false, "Invalid value." end
        value = Page.BoundPopoverNumber(field, value)
        -- 0 turns an "Off" field off: cleared, or stored where a clear would
        -- fall back to an on value (Page.StoresOff).
        if field.off and value == 0 and not Page.StoresOff(Page.popover.key, field.key) then return true, nil end
        return true, value
    end
    if text == "" then
        -- Cleared, or stored as an explicit "none" where the catalog has one
        -- and a clear would fall back to an on value (Page.StoresOff).
        local none = kind == "text" and "" or 0
        if CDM.SPELL_FIELDS[field.key](none) and Page.StoresOff(Page.popover.key, field.key) then return true, none end
        return true, nil
    end
    -- Names and spoken phrases are plain text, without escape sequences.
    if kind == "text" then
        if text:find("[|%c]") then return false, "A name cannot contain the | character." end
        return true, text
    end
    if kind == "spell" then
        -- Replacements can share a name with their base spell. Keep an exact ID.
        if field.anySpell and text:match("^%d+$") then
            local exact = tonumber(text)
            if exact > 0 and exact < 2147483648 then return true, exact end
            return false, "Enter a valid talent or spell name or ID."
        end
        local id = C_Spell.GetSpellIDForSpellIdentifier(text)
        if Page.Public(id) and type(id) == "number" and id > 0 and id < 2147483648 then return true, id end
        return false, "Enter a valid talent or spell name or ID."
    end
    local id = tonumber((text:gsub("%s", "")))
    if id and id >= 1 and id < 2147483648 and id == floor(id) then return true, id end
    return false, "Enter a texture file ID."
end
-- A number's box closes again and shows its value button.
local function Close(edit)
    if edit.inputKind ~= "number" then return end
    edit:Hide()
    edit.row.value:Show()
end
-- committing: this box is being written or reset; its focus loss is no edit.
local function Restore(edit)
    edit.dirty, edit.committing = nil, true
    edit.savedText = StoredText(edit)
    edit:SetText(edit.savedText)
    edit:ClearFocus()
    edit.committing = nil
    Close(edit)
    if Page.popover.draft == edit.row.field.key then
        Page.popover.draft = nil
        Page.PaintPopover()
    end
end
-- enter: Enter keeps an invalid number open for correction. Returns false
-- while invalid text stays in the box.
local function Commit(edit, enter)
    if edit.committing then return end
    local text = (edit:GetText() or ""):match("^%s*(.-)%s*$")
    if not edit.dirty and text == edit.savedText then
        Close(edit)
        return true
    end
    local valid, value = InputValue(edit, text)
    if not valid then
        Page.Fail(value)
        if edit.inputKind == "number" and not enter then
            Restore(edit)
            return true
        end
        edit.dirty = true
        return false
    end
    local draft = Page.popover.draft == edit.row.field.key
    -- Keep an emptied draft open through mouse down so its buttons can still receive the click.
    if draft and value == nil then
        edit.dirty, edit.savedText = nil, text
        return true
    end
    -- A settings write repaints synchronously; mark this transaction first.
    edit.committing, edit.dirty, edit.savedText = true, nil, text
    if draft then Page.popover.draft = nil end
    local ok, reason = Page.SetSpellField(Page.popover.key, edit.row.field.key, value)
    edit.committing = nil
    if not ok then
        if draft then Page.popover.draft = edit.row.field.key end
        edit.dirty = true
        Page.Fail(reason)
        return false
    end
    Close(edit)
    return true
end
local function Enter(edit)
    if Commit(edit, true) then edit:ClearFocus() end
end
local function PreviewSpeech(button)
    local pop = Page.popover
    if not Commit(button.row.edit, true) or not Page.SpellField(pop.key, "tts") then return end
    local phrase = Page.SpellField(pop.key, "ttsText")
    if not phrase or phrase == "" then
        phrase = Page.Plain(pop.entryName)
        -- The picker prefixes a ranked item's name with its quality atlas.
        if type(phrase) == "string" then phrase = phrase:gsub("^|A:.-|a ", "") end
    end
    local speak = P.S.CooldownManagerPreviewSpeech
    if not speak or not speak(phrase) then
        Page.Fail("This sound could not be played. It may be unavailable.")
    end
end
function Page.PrepareSpeechPreview(row)
    if row.field.key ~= "ttsText" then return end
    row.edit:SetWidth(102)
    row.play = Page.Button(row, "Play", 42, 20, PreviewSpeech)
    row.play.row = row
    row.play:SetPoint("LEFT", row.edit, "RIGHT", 4, 0)
end
local function Changed(edit, userInput)
    if userInput then edit.dirty = true end
end
function Page.InitPopoverInput(edit, kind)
    edit.inputKind = kind
    edit:SetScript("OnEnterPressed", Enter)
    edit:SetScript("OnEditFocusLost", Commit)
    edit:SetScript("OnEscapePressed", Restore)
    edit:SetScript("OnTextChanged", Changed)
end
-- Stores what was typed into the open popover; discard (another entry
-- opens) then empties every box. A closed popover stored its valid input
-- when it closed; what is left there is invalid and reported already.
-- Returns false while invalid text stays.
function Page.FlushPopoverInputs(discard)
    local pop = Page.popover
    if not pop then return true end
    local valid, store = true, not discard or pop:IsShown()
    for _, row in pairs(pop.rows) do
        local edit = row.edit
        if edit then
            if store and row:IsShown() and edit:IsShown() and (edit.dirty or edit:GetText() ~= edit.savedText)
                and Commit(edit) == false then
                valid = false
            end
            edit.committing = true
            edit:ClearFocus()
            edit.committing = nil
            Close(edit)
            if discard then
                edit.dirty, edit.savedText = nil, ""
                edit:SetText("")
            end
        end
    end
    return valid
end
-- A click on a number's value opens its box in place (one per row, made on
-- the first click), holding the value shown.
function Page.BeginPopoverNumber(self)
    local row = self.row
    local edit = row.edit
    if not edit then
        edit = Page.NewPopoverEdit(row, "number", 36)
        edit:SetPoint("LEFT", self, "LEFT", 0, 0)
    end
    local value = Page.SpellField(Page.popover.key, row.field.key)
    edit.dirty, edit.savedText = nil, tostring(value == nil and row.shownNumber or value)
    edit:SetText(edit.savedText)
    self:Hide()
    edit:Show()
    edit:SetFocus()
    edit:HighlightText()
end

-- A rule is still a normal validated spell field. Only a deliberate Add or
-- a search reveals an empty slot. The draft itself never enters the profile.
local function AddTalent(self)
    local pop = Page.popover
    if P.Combat() or not Page.FlushPopoverInputs() or not self.nextKey then return end
    pop.draft = self.nextKey
    Page.PaintPopover()
    local row = pop.rows[pop.draft]
    local _, _, _, _, y = row:GetPoint(1)
    local height = pop:GetHeight() - pop.top - 10
    pop.scroll:SetVerticalScroll(max(0, -y + row:GetHeight() + 4 - height))
    row.edit:SetFocus()
end

local function RemoveTalent(self)
    local row = self.row
    if P.Combat() then return end
    if Page.popover.draft == row.field.key then
        Restore(row.edit)
        return
    end
    row.edit.dirty = nil
    local ok, reason = Page.SetSpellField(Page.popover.key, row.field.key, nil)
    if not ok then Page.Fail(reason) end
end

function Page.PrepareTalentInput(row)
    row.reset:SetScript("OnClick", RemoveTalent)
    row.edit:SetWidth(234)
    row.edit:ClearAllPoints()
    row.edit:SetPoint("LEFT", row, "LEFT", 34, 0)
    row.preview:ClearAllPoints()
    row.preview:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row.edit, "RIGHT", 6, 0)
    row.label:SetWidth(80)
    row.tip:ClearAllPoints()
    row.tip:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.tip:SetWidth(26)
    Page.TalentButton(row)
    row.edit:HookScript("OnEnter", function(self)
        Page.ShowTip(self, P.Tr("Talent or spell name or ID"), P.Tr(self.row.field.help))
    end)
    row.edit:HookScript("OnLeave", Page.HideTip)
end

function Page.PaintTalentInput(row, value, custom)
    if row.talents then row.talents:SetEnabled(not Page.ForeignSpec()) end
    local inherited = value and not custom
    Page.SetRaw(row.label, inherited and P.Tr("Shared") or "")
    Page.ButtonText(row.reset, Page.spellSpecScope and custom and P.Tr("Reset") or "x")
    row.reset:SetShown(custom or not value)
    row.preview:SetShown(value ~= nil)
end

function Page.TalentControls(pop, section, y, nextKey)
    local page = pop.pages.talents
    local button = section.button
    if not button then
        button = Page.Button(page, section.add, 210, 22, AddTalent)
        Page.ForwardWheel(button, pop.scroll)
        section.button = button
    end
    local draft = pop.draft and pop.rows[pop.draft]
    if draft and draft.field.section == section then nextKey = nil end
    button.nextKey = nextKey
    button:SetShown(nextKey ~= nil)
    if nextKey then
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
        y = y + 26
    end
    return y + 8
end
