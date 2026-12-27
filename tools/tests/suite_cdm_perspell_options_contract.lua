-- Per-spell rules in the popover (package cdm11-C): each new row shows
-- where the runtime reads it (cooldowns, spells only, items only, buffs,
-- bars), sits in its section, keeps a specialization's explicit values
-- apart from inheriting, and the bar name box stores plain text only. The
-- rows are made on the first open or search, not at load. Reuses the
-- options contract's Menu2 world up to its popover checks.
local root = assert(arg[1]):gsub("\\", "/")
local file = assert(io.open(root .. "/tools/tests/suite_cooldown_manager_options_contract.lua", "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
local stop = assert(source:find("------------------------------------------------------------------ per-spell popover", 1, true))
source = source:sub(1, stop - 1) .. [[
return { Page = Page, P = P, CDM = CDM, Config = Config, Fire = Fire, Grid = grid, Dropdown = function() return lastDropdown end }
]]
local world = assert(loadstring(source, "@perspell-world"))()
local Page, CDM, Fire = world.Page, world.CDM, world.Fire
local config = world.Config()
local NEW = { "usableOnly", "procOnly", "missingGlow", "activeBorder", "itemAura", "barColor", "barText", "usedSound", "chargeSound",
    "procSound", "overrideSound", "overrideSoundSpell" }

-- The rows of the popover file: the new ones only inside the function that
-- makes them on the first open or search.
local handle = assert(io.open(root .. "/MSUF_Suite_Options/Pages/CooldownManager/CooldownManagerPopoverFields.lua", "rb"))
local text = handle:read("*a"):gsub("\r", "")
handle:close()
local lazy = assert(text:match("\nlocal function MoreFields%(%)\n(.-)\nend\n"), "the lazy rows")
for _, key in ipairs(NEW) do
    assert(lazy:find('key = "' .. key .. '"', 1, true) and select(2, text:gsub('key = "' .. key .. '"', "")) == 1,
        key .. ": made lazily, once")
end
Page.CompleteFields()
Page.CompleteFields()
local count = {}
for _, field in ipairs(Page.FIELDS) do count[field.key] = (count[field.key] or 0) + 1 end
for _, key in ipairs(NEW) do assert(count[key] == 1, key .. " has one row") end

local anchor = assert(world.Grid:Tile("b1"))
local tile = { key = "b1", family = CDM.FAMILY.COOLDOWN, aura = true, name = "Fireball", texture = 1001 }
local function Open(key, slot, family, aura)
    if Page.popover and Page.popover:IsShown() then Page.popover:Hide() end
    Page.selected, tile.key, tile.family, tile.aura = slot, key, family, aura
    assert(Page.TogglePopover(tile, anchor))
    return Page.popover
end
local function Shown(pop, key) return pop.rows[key] ~= nil and pop.rows[key]:IsShown() end
local function Expect(pop, label, want)
    for key, on in pairs(want) do
        assert(Shown(pop, key) == on, label .. ": " .. key .. (on and " must show" or " must not show"))
    end
end
config.spellsData = ""
-- A Blizzard cooldown with a buff on cooldown icons.
local pop = Open("b1", "ess", CDM.FAMILY.COOLDOWN, true)
Expect(pop, "cooldown icon", { usableOnly = true, procOnly = true, usedSound = true, chargeSound = true, activeBorder = true,
    procSound = true, overrideSound = true, overrideSoundSpell = true,
    missingGlow = false, itemAura = false, barColor = false, barText = false })
assert(not pop.rows.activeBorder.dimmed, "the bar shows the buff: the active border applies")
config.ess_showAura = false
Page.PaintPopover()
assert(pop.rows.activeBorder.dimmed, "the active border waits for \"Show active buff duration\"")
config.ess_showAura = true
assert(pop.rows.usableOnly.field.section.label == "Appearance" and pop.rows.procOnly.field.section.label == "Appearance"
    and pop.rows.activeBorder.field.section.label == "Buff and stacks" and pop.rows.usedSound.field.section.label == "Sound"
    and pop.rows.chargeSound.field.section.label == "Sound", "sections")
-- Timer bars draw bars: their color and name apply.
config.ess_cooldownDuration = true
Page.PaintPopover()
Expect(pop, "timer bars", { barColor = true, barText = true })
config.ess_cooldownDuration = false
-- An item: its use buff and its cooldown sound, no spell rules.
pop = Open("i5512", "ess", CDM.FAMILY.COOLDOWN, false)
Expect(pop, "item", { itemAura = true, usedSound = true, usableOnly = false, procOnly = false, chargeSound = false })
Expect(pop, "item sounds", { procSound = false, overrideSound = false, overrideSoundSpell = false })
assert(pop.rows.itemAura.field.section.label == "Buff and stacks", "the item's buff row")
-- A buff on a buff bar.
pop = Open("a1126", "bar", CDM.FAMILY.AURA, true)
Expect(pop, "buff bar", { missingGlow = true, activeBorder = true, barColor = true, barText = true, usableOnly = false,
    usedSound = false, itemAura = false, procSound = false, overrideSound = false, overrideSoundSpell = false })
assert(not pop.rows.activeBorder.dimmed and pop.rows.missingGlow.field.section.label == "Glow", "buff rows")

-- Switches store On or nothing; a specialization stores Off over a shared On.
local function Effective(key) return CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), Page.Spec())[key] or {} end
config.spellsData = ""
Page.spellSpecScope = false
pop = Open("b1", "ess", CDM.FAMILY.COOLDOWN, true)
do
    local hide = pop.rows.hideAvailableCharges
    Fire(hide.off, "OnClick")
    assert(config.spellsData == "" and not hide.reset:IsShown(), "shared Off created a charge override")
    Fire(hide.on, "OnClick")
    assert(Effective("b1").hideAvailableCharges and hide.reset:IsShown())
    Fire(pop.spec, "OnClick")
    Fire(hide.off, "OnClick")
    assert(Effective("b1").hideAvailableCharges == false, "spec Off must mask shared On")
    Fire(hide.reset, "OnClick")
    assert(Effective("b1").hideAvailableCharges == true, "spec reset must inherit shared On")
    Fire(pop.all, "OnClick")
    Fire(hide.off, "OnClick")
    assert(config.spellsData == "" and not hide.reset:IsShown() and not Page.CustomLine("b1"),
        "shared On then Off left the spell customized")
end
do
    local original = Page.OpenSoundPicker
    local pick
    Page.OpenSoundPicker = function(_, _, callback) callback(pick) end
    for _, key in ipairs({ "procSound", "overrideSound" }) do
        local sound = pop.rows[key]
        assert(sound.field.section.label == "Sound" and sound.field.section.tab == "glow")
        pick = "kit:353421"
        Fire(sound.choice, "OnClick")
        assert(Effective("b1")[key] == pick and sound.play:IsEnabled(), key)
        Fire(pop.spec, "OnClick")
        pick = ""
        Fire(sound.choice, "OnClick")
        assert(Effective("b1")[key] == "" and not sound.play:IsEnabled())
        Fire(sound.reset, "OnClick")
        assert(Effective("b1")[key] == "kit:353421")
        Fire(pop.all, "OnClick")
    end
    Page.OpenSoundPicker = original
    local filter = pop.rows.overrideSoundSpell
    local function Enter(text)
        filter.edit.focus = true
        filter.edit:SetText(text)
        Fire(filter.edit, "OnTextChanged", true)
        Fire(filter.edit, "OnEnterPressed")
    end
    Enter("1269383")
    assert(Effective("b1").overrideSoundSpell == 1269383, "exact replacement ID")
    Fire(pop.spec, "OnClick")
    Enter("")
    assert(Effective("b1").overrideSoundSpell == 0 and filter.edit:GetText() == "", "any replacement in this spec")
    Fire(filter.reset, "OnClick")
    assert(Effective("b1").overrideSoundSpell == 1269383, "reset inherits shared replacement")
    Fire(pop.all, "OnClick")
end
local row = pop.rows.usableOnly
Fire(row.on, "OnClick")
assert(Page.SpellField("b1", "usableOnly") == true and row.reset:IsShown(), "On")
Fire(row.off, "OnClick")
assert(Page.SpellField("b1", "usableOnly") == nil, "Off clears a shared switch")
Fire(row.on, "OnClick")
Fire(pop.spec, "OnClick")
assert(Page.spellSpecScope, "specialization scope")
Fire(row.off, "OnClick")
assert(Page.SpellField("b1", "usableOnly") == false and Effective("b1").usableOnly == false, "explicit Off over shared On")
Fire(row.reset, "OnClick")
assert(Page.SpellField("b1", "usableOnly") == true, "Reset inherits the shared On")
-- Colors: the chosen one clicked again follows the bar ("" in a specialization).
Page.spellSpecScope = false
config.ess_cooldownDuration = true
Page.PaintPopover()
row = pop.rows.barColor
Fire(row.swatches[3], "OnClick")
assert(Page.SpellField("b1", "barColor") == "ff4d4d", "a shared bar color")
Fire(pop.spec, "OnClick")
Fire(row.swatches[3], "OnClick")
assert(Page.SpellField("b1", "barColor") == "" and Effective("b1").barColor == "", "the bar's color over the shared one")
Fire(row.reset, "OnClick")
assert(Page.SpellField("b1", "barColor") == "ff4d4d", "Reset inherits it")
Fire(pop.all, "OnClick")
-- The bar name box: plain text up to 40 characters, Enter stores it.
row = pop.rows.barText
local edit = assert(row.edit, "the name box")
local function Type(value)
    edit.focus = true
    edit:SetText(value)
    Fire(edit, "OnTextChanged", true)
    Fire(edit, "OnEnterPressed")
end
Type("Big hit")
assert(Page.SpellField("b1", "barText") == "Big hit", "a name is stored")
Type("a|cffff0000b")
assert(Page.SpellField("b1", "barText") == "Big hit" and edit.dirty, "an escape sequence is refused and stays for correction")
local han = ("\228\184\173"):rep(20)
Type(han)
assert(Effective("b1").barText == han and edit:GetText() == han, "a name of 20 Chinese letters is stored whole")
Type("")
assert(Page.SpellField("b1", "barText") == nil, "empty: the spell's name")
-- A Suite choice (CDM.SPEC_SPELLS) shows as the value, not as an own one;
-- Off stores 0 over it and Reset returns to it.
do
    local base = CDM.BaseSpec(Page.Spec())
    local saved = CDM.SPEC_SPELLS[base]
    CDM.SPEC_SPELLS[base] = { a1126 = { stackGlow = 1 } }
    config.spellsData = ""
    Page.spellSpecScope = false
    pop = Open("a1126", "bar", CDM.FAMILY.AURA, true)
    local glow = pop.rows.stackGlow
    assert(Page.SpellField("a1126", "stackGlow") == 1 and not glow.reset:IsShown(), "the Suite's value, not an own one")
    Fire(glow.minus, "OnClick")
    assert(Page.SpellField("a1126", "stackGlow") == 0 and Page.OwnSpellFields("a1126").stackGlow == 0
        and Effective("a1126").stackGlow == 0, "Off stores 0 over it")
    Fire(glow.reset, "OnClick")
    assert(Page.SpellField("a1126", "stackGlow") == 1 and Page.OwnSpellFields("a1126") == nil, "Reset returns to it")
    CDM.SPEC_SPELLS[base] = saved
end
config.ess_cooldownDuration = false
-- "Customized spells" opens a cooldown with the rows its tile offers: the
-- buff and stack rows only where the cooldown has a buff.
do
    local P = world.P
    config.spellsData = assert(CDM.Codec.EncodeSpells({ e = { b1 = { stackGlow = 3 }, b2 = { stackGlow = 3 } } }))
    Page.selected = "ess"
    pop:Hide()
    local menu, items = P.ContextMenu, {}
    P.ContextMenu = function(_, build)
        build(nil, { CreateTitle = function() end, SetScrollMode = function() end,
            CreateButton = function(_, label, run) items[label:match("^%a+")] = run end })
    end
    P.CDMOverrides.Open(CreateFrame("Frame"))
    P.ContextMenu = menu
    items.Fireball()
    assert(pop:IsShown() and pop.key == "b1", "the entry opens its popover")
    Expect(pop, "customized cooldown with a buff", { stackGlow = true, auraUnit = true })
    items.Frostbolt()
    assert(pop:IsShown() and pop.key == "b2", "the next entry opens its popover")
    Expect(pop, "customized cooldown without a buff", { stackGlow = false, auraUnit = false })
end
-- Every number a field's steps and its box can give is one the catalog stores,
-- the maximum too: 99 is no step of Glow below health.
do
    config.spellsData = ""
    pop = Open("b1", "ess", CDM.FAMILY.COOLDOWN, true)
    local health = pop.rows.glowHealth
    assert(Page.SetSpellField("b1", "glowHealth", 95))
    Fire(health.plus, "OnClick")
    assert(Page.SpellField("b1", "glowHealth") == 99, "+ at 95 reaches the maximum")
    Fire(health.minus, "OnClick")
    assert(Page.SpellField("b1", "glowHealth") == 95, "- returns to the step below")
    for text, value in pairs({ ["97"] = 95, ["98"] = 99, ["99"] = 99, ["500"] = 99 }) do
        Fire(health.value, "OnClick")
        health.edit:SetText(text)
        Fire(health.edit, "OnTextChanged", true)
        Fire(health.edit, "OnEnterPressed")
        assert(Page.SpellField("b1", "glowHealth") == value, "typed " .. text)
    end
    for _, field in ipairs(Page.FIELDS) do
        if field.kind == "number" then
            for value = 0, field.max, field.step do
                assert(CDM.SPELL_FIELDS[field.key](Page.BoundPopoverNumber(field, value)), field.key .. " refuses its step " .. value)
            end
            assert(Page.BoundPopoverNumber(field, field.max) == field.max, field.key .. ": its maximum")
        end
    end
end
-- An emptied name or replacement buff counts for the specialization, over a
-- shared one; Reset and the shared scope clear.
do
    config.spellsData = ""
    config.ess_cooldownDuration = true
    pop = Open("b1", "ess", CDM.FAMILY.COOLDOWN, true)
    local name, buff = pop.rows.barText, pop.rows.replaceAura
    local function Enter(row, value)
        row.edit:SetText(value)
        Fire(row.edit, "OnTextChanged", true)
        Fire(row.edit, "OnEnterPressed")
    end
    Enter(name, "Shared")
    Enter(buff, "Arcane Intellect")
    local text = buff.edit:GetText()
    Fire(pop.spec, "OnClick")
    assert(Page.spellSpecScope and name.edit:GetText() == "Shared" and buff.edit:GetText() == text and text ~= "", "the shared choices show first")
    Enter(name, "")
    Enter(buff, "")
    local shared = Page.SpellOverrides().e.b1
    assert(Effective("b1").barText == "" and Effective("b1").replaceAura == 0, "emptied for this specialization")
    assert(shared.barText == "Shared" and shared.replaceAura == 1459, "the shared choices stay")
    local spellName, asked = C_Spell.GetSpellName, 0
    C_Spell.GetSpellName = function(id)
        if id == 0 then asked = asked + 1 end
        return spellName(id)
    end
    Page.PaintPopover()
    assert(name.edit:GetText() == "" and buff.edit:GetText() == "" and buff.reset:IsShown(), "both boxes stay empty")
    assert(Page.CustomLine("b1"):find("Replacement buff", 1, true) and asked == 0, "no spell is looked up for an emptied box")
    C_Spell.GetSpellName = spellName
    buff.edit:SetText("x")
    Fire(buff.edit, "OnEscapePressed")
    assert(buff.edit:GetText() == "", "Escape returns to the empty box")
    Fire(name.reset, "OnClick")
    Fire(buff.reset, "OnClick")
    assert(Effective("b1").barText == "Shared" and Effective("b1").replaceAura == 1459 and buff.edit:GetText() == text,
        "Reset inherits the shared choices")
    Fire(pop.all, "OnClick")
    Enter(name, "")
    Enter(buff, "")
    assert(Page.SpellOverrides().e.b1 == nil, "the shared scope clears")
    config.ess_cooldownDuration = false
end
config.spellsData = ""
pop:Hide()
print("suite_cdm_perspell_options_contract: ok")
