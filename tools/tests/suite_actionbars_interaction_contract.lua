local root = assert(arg[1])
arg[2], arg[3] = "native", "interaction"
local w = assert(loadfile(root .. "/tools/tests/suite_actionbars_contract.lua"))()
local S, AB, Run = w.S, w.AB, w.Run
local function Change(values)
    assert(S.SetMany("actionbars", values))
    Run()
end
local function Event(event, ...)
    w.Advance()
    w.Event(event, ...)
    Run()
end
local function Child(parent)
    local f = CreateFrame("Frame", nil, parent)
    function f:GetScale() return self.scale or 1 end
    function f:SetScale(scale) self.scale = scale end
    return f
end
local native = MultiBarBottomLeft.actionButtons[1]
MultiBarBottomLeft.isHorizontal, MultiBarBottomLeft.numRows, MultiBarBottomLeft.numButtonsShowable = true, 2, 12
local cast = Child(native)
cast:SetScript("OnHide", function() native.cooldown:SetSwipeColor(0, 0, 0, .64) end)
cast:Hide()
native.SpellCastAnimFrame, native.InterruptDisplay, native.TargetReticleAnimFrame = cast, Child(native), Child(native)
PetActionButton1.AutoCastOverlay = Child(PetActionButton1)
function native:UpdateButtonArt()
    self.SlotArt:SetAlpha(1)
    self.PushedTexture:SetAlpha(1)
end
function native:UpdateProfessionQuality()
    self.ProfessionQualityOverlayFrame = Child(self)
end
w.actions[61], w.actions[13] = {kind="spell", id=61, texture=161}, {kind="spell", id=13, texture=113}
S.started = true
local config = S.Config("actionbars")
config.enabled, config.imported = false, false
Change({enabled=true})
assert(config.bar2Start == AB.ENUM.START.BOTTOM_LEFT, "import reversed the rows")
Change({bar2Visibility=1, bar9Visibility=1, bar10Visibility=1, bar12Visibility=1, bar12Size=60,
    bar2Size=36, desaturateCooldown=true, cooldownAlpha=50})
local own, free = w.Button(9,1), w.Button(10,1)
local slot, independent = own.button, free.button

-- The layout, cast and profession writers run after the Suite's style pass.
native:UpdateButtonArt()
assert(not native.SlotArt:IsShown(), "native art overlaid the entire bar")
native:UpdateProfessionQuality()
assert(native.ProfessionQualityOverlayFrame.scale == 36/45, "late quality overlay stayed at default scale")
assert(native.InterruptDisplay.scale == 36/45 and native.TargetReticleAnimFrame.scale == 36/45, "cast size")
assert(PetActionButton1.AutoCastOverlay.scale == 2, "pet autocast did not follow its bar")
cast:Show()
native.cooldown:SetSwipeColor(0,0,0,0)
AB.StyleButton(w.Button(2,1))
assert(native.cooldown.swipe[4] == 0, "style interrupted the native cast fill")
cast:Hide()
assert(native.cooldown.swipe[4] == AB.style.swipeAlpha, "cast lost the swipe color")
w.actions[61].remaining = 8
Event("ACTIONBAR_UPDATE_COOLDOWN")
assert(native.alpha == .5, "cooldown feedback missing")
native.icon:SetDesaturation(0)
Event("SPELL_UPDATE_ICON")
assert(native.icon.desaturation == 1, "icon event lost cooldown feedback")
do
    local paints, paint = 0, native.icon.SetDesaturation
    native.icon.SetDesaturation = function(self, value)
        paints = paints + 1
        return paint(self, value)
    end
    for _, event in ipairs({ "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN" }) do
        paints = 0
        w.Advance()
        w.Event("SPELL_UPDATE_ICON")
        w.Event(event)
        Run()
        assert(paints == 1, event .. " and SPELL_UPDATE_ICON duplicated native cooldown feedback")
    end
    native.icon.SetDesaturation = paint
end
-- Blizzard's OnEnter and OnActionBarSlotChanged both run UpdateAction(true),
-- whose Update paints the icon in color (Shared/ActionButton.lua, both clients).
local function Repaint()
    native.icon:SetDesaturation(0)
    native:UpdateAction(true)
end
Repaint()
assert(native.icon.desaturation == 1 and native.alpha == .5, "the mouse took the cooldown look off a native button")
w.actions[61].remaining = 0
Repaint()
assert(native.icon.desaturation == 0 and native.alpha == 1, "a ready action kept the opacity of the replaced one")
w.actions[61].remaining = 8
Repaint()
assert(native.icon.desaturation == 1 and native.alpha == .5, "an action placed on cooldown looks ready")
w.actions[61].remaining = 0
w.Fire(native.cooldown, "OnCooldownDone")
assert(native.alpha == 1 and native.icon.desaturation == 0, "cooldown appearance survived the swipe")

assert(slot:HasAction() and slot:GetActionButtonInfo().id == 13 and slot.attrs["ping-receiver"], "slot ping")
assert(not independent:HasAction() and not independent.attrs["ping-receiver"] and independent.attrs.type == "none", "empty ping or flyout")
assert(AB.Virtual.SetSnapshotSpell(1,false,4001))
Run()
assert(independent:GetActionButtonInfo().id == 4001 and independent.attrs["ping-receiver"], "independent ping")
assert(slot.attrs.checkmouseovercast and not independent.attrs.checkmouseovercast, "virtual spell asks about slot 1")
local friendly = true
local old = GetModifiedClick
GetModifiedClick = function(name) if name == "MOUSEOVERCAST" then return "NONE" end return old(name) end
w.secure.UnitExists = function() return true end
w.secure.PlayerCanAssist = function() return friendly end
w.secure.PlayerCanAttack = function() return not friendly end
w.secure.IsSpellHelpful = function(id) return id == 4001 end
w.secure.IsSpellHarmful = function(id) return id == 4002 end
w.cvars.enableMouseoverCast = true
Event("CVAR_UPDATE","enableMouseoverCast")
local function Cast(want)
    w.Combat(true)
    independent.checked = true
    w.Click(independent, "Keybind", false)
    local click = w.clicks[#w.clicks]
    assert(click.unit == want and click.button == "LeftButton" and independent.attrs.unit == nil, "wrong or stale mouseover")
    assert(not independent.checked and independent.attrs.checkselfcast and independent.attrs.checkfocuscast, "click changed checked state or cast options")
    w.Combat(false)
end
Cast("mouseover")
friendly = false
Cast(nil)
assert(AB.Virtual.SetSnapshotSpell(1,4001,4002))
Run()
Cast("mouseover")
friendly = true
Cast(nil)
local spell
GameTooltip.SetSpellByID = function(_,id) spell=id end
GameTooltip.owner = independent
independent:UpdateTooltip()
assert(spell == 4002, "stale tooltip")
assert(AB.Virtual.SetSnapshotSpell(1,4002,false))
Run()
independent:UpdateTooltip()
assert(not GameTooltip.owner, "empty button retained the tooltip")
local copy
PickupAction = function(id, flag) assert(id == 13) copy = flag end
IsAnyIconSelectorPopupFrameShown = function() return true end
w.modified.PICKUPACTION = true
w.Fire(slot, "OnMouseDown")
w.Fire(slot, "OnDragStart", "LeftButton")
assert(copy and not own.decorPushed, "icon picker moved the spell or left a pressed border")

local function Replace(kind, sub)
    w.actions[13] = {kind=kind, id=7, sub=sub, texture=131}
    Event("ACTIONBAR_SLOT_CHANGED", 13)
end
Replace("macro", "spell")
assert(not slot:GetActionButtonInfo(), "macro ping without the client query")
C_ActionBar.IsMacroActionWithShowTooltip = function(id) assert(id == 13) return true end
assert(slot:GetActionButtonInfo().id == 7, "showtooltip macro did not ping")
C_ActionBar.IsMacroActionWithShowTooltip = function() return false end
assert(not slot:GetActionButtonInfo(), "macro without showtooltip pinged")
Replace("item")
Replace("flyout")
Replace("item")
local changes = w.FlyoutUpdates()
Replace("flyout")
assert(w.FlyoutUpdates() > changes, "a second flyout swap skipped the grid")
local updates = 0
AssistedCombatManager.GetUpdateRate = function() return .1 end
C_ActionBar.ForceUpdateAction = function(id, suppress)
    assert(id == 13 and suppress)
    updates = updates + 1
    w.actions[id].texture, w.actions[id].id = 232, 32
end
Replace("spell", "assistedcombat")
assert(own.rotation and own.rotation:IsShown(), "assistant recommendation not tracked")
w.Fire(own.rotation, "OnUpdate", .15)
assert(updates == 1 and slot.icon.texture == 232, "rotation did not follow the recommendation")
Replace("spell")
assert(not own.rotation:IsShown(), "rotation kept polling an ordinary spell")

-- Slots and saved actions use different kind names for the same journal entries.
do
    local pet = "BattlePet-0-00000ABCDEF1"
    local old, spellInfo = C_MountJournal, C_Spell.GetSpellInfo
    C_Spell.GetSpellInfo = function(id) return {name = "Spell " .. id} end
    C_MountJournal = { GetMountInfoByID = function(id) if id == 55 then return "Swift Horse" end end }
    w.actions[25] = {kind="summonmount", id=55}
    w.actions[26] = {kind="summonpet", id=pet}
    free.virtualAction = {kind="battlepet", id=pet}
    local function CheckPet(name)
        local labels = {}
        for _, row in ipairs(S.ActionKeyAuditRows(false)) do labels[row.key] = row.label end
        assert(labels["slot:" .. w.Button(4,1).command]:find("Swift Horse", 1, true), "slot mount label")
        assert(labels["slot:" .. w.Button(4,2).command]:find(name, 1, true), "slot pet label")
        assert(labels["slot:" .. free.command]:find(name, 1, true), "saved pet label")
    end
    CheckPet("Snowshoe Rabbit")
    local lookup = C_PetJournal.GetPetInfoByPetID
    C_PetJournal.GetPetInfoByPetID = function(id) assert(id == pet) return 39, "Clover" end
    CheckPet("Clover")
    C_PetJournal.GetPetInfoByPetID, C_MountJournal = lookup, old
    C_Spell.GetSpellInfo = spellInfo
    free.virtualAction, w.actions[25], w.actions[26] = nil, nil, nil
end

Change({globalVisibility=1, bar3UseGlobalVisibility=true, bar3Visibility=2, bar3Buttons=2, bar3Rows=1, bar3Vertical=false})
S.SetEditMode(true)
local mover = w.edits.bar3
local before = mover.captureState()
for _, control in ipairs(mover.extraControls) do
    if control.id == "buttons" then
        control.set(1)
        control.set(2)
        assert(config.bar3Rows == 1, "one button lost the prior orientation")
    elseif control.id == "mouseover" then control.set(true) end
end
assert(not config.bar3UseGlobalVisibility and mover.restoreState(before))
assert(config.bar3UseGlobalVisibility and config.bar3Visibility == 2, "undo failed to restore inheritance")
-- A style pass leaves an empty charge count hidden on native, Suite and independent buttons.
do
    local SPELL, charges = 4001, { currentCharges = 0, maxCharges = 2, isActive = true, cooldownDuration = 20 }
    local display, read = C_Spell.GetSpellDisplayCount, C_Spell.GetSpellCharges
    C_Spell.GetSpellDisplayCount = function(id) if id == SPELL then return "0" end return display and display(id) or "" end
    C_Spell.GetSpellCharges = function(id) if id == SPELL then return charges end return read and read(id) end
    for _, at in ipairs({ 61, 13 }) do w.actions[at] = { kind = "spell", id = SPELL, texture = 161, count = "0", charges = charges } end
    Change({ hideEmptyCharges = true })
    assert(AB.Virtual.SetSnapshotSpell(1, false, SPELL))
    Run()
    for _, at in ipairs({ 61, 13 }) do Event("ACTIONBAR_SLOT_CHANGED", at) end
    Event("SPELL_UPDATE_CHARGES")
    local function Alpha(expected, case)
        for _, bar in ipairs({ 2, 9, 10 }) do
            assert(w.Button(bar, 1).button.Count:GetAlpha() == expected, ("bar %d: %s"):format(bar, case))
        end
    end
    Alpha(0, "an empty charge count is shown")
    Change({ borderSize = config.borderSize == 2 and 1 or 2 })
    Alpha(0, "a border size showed the hidden charge count")
    Change({ bar2CountSize = config.bar2CountSize + 1, bar9CountSize = config.bar9CountSize + 1, bar10CountSize = config.bar10CountSize + 1 })
    Alpha(0, "a count size showed the hidden charge count")
    charges.currentCharges = 1
    Event("SPELL_UPDATE_CHARGES")
    Alpha(1, "a returned charge stayed hidden")
    Change({ borderSize = config.borderSize == 2 and 1 or 2 })
    Alpha(1, "a border size hid a charge count")
    C_Spell.GetSpellDisplayCount, C_Spell.GetSpellCharges = display, read
end
-- Buttons a bar gains later wear frame art in the bar's proportions, not in those they had while hidden.
do
    Change({ borderArt = 2, buttonShape = 1, bar4Visibility = 1, bar4Buttons = 6, bar4Size = 40 })
    Change({ bar4HeightPercent = 50 })
    Change({ bar4Buttons = 12 })
    for _, index in ipairs({ 1, 12 }) do
        local rec = w.Button(4, index)
        for _, part in ipairs({ rec.button, rec.borderArt, rec.stateArt }) do
            assert(part:GetWidth() == 40 and part:GetHeight() == 20,
                ("button %d: %gx%g"):format(index, part:GetWidth(), part:GetHeight()))
        end
    end
end
print("Action bar interaction and lifecycle checks passed")
