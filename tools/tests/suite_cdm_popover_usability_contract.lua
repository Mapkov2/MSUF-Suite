-- Package 1: exercise actual pooled controls, codec and settings refreshes.
-- Reuse the existing Menu2 world up to its first popover assertion.
local root = assert(arg[1]):gsub("\\", "/")
local file = assert(io.open(root .. "/tools/tests/suite_cooldown_manager_options_contract.lua", "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
local stop = assert(source:find("------------------------------------------------------------------ per-spell popover", 1, true))
source = source:sub(1, stop - 1) .. [[
return { Page = Page, P = P, CDM = CDM, Config = Config, Fire = Fire, Widget = Widget,
    Grid = grid, Frames = frames, Tooltip = tooltip, Runtime = runtime, Writes = function() return historyWrites end,
    Dropdown = function() return lastDropdown end, Methods = methods, Strict = strict, L = L }
]]
local world = assert(loadstring(source, "@popover-world"))()
-- Font strings wrap like the client's: only when allowed, at most MaxLines
-- lines, about 4 px per character of their width; one line is 14 px.
world.Methods.SetWordWrap = function(self, wrap) self.wordWrap = wrap == true end
world.Methods.SetMaxLines = function(self, lines) self.maxLines = lines end
world.Methods.GetStringHeight = function(self)
    local lines = 1
    if self.wordWrap and (self.width or 0) > 0 then
        lines = math.max(1, math.ceil(#(self.text or "") * 4 / self.width))
        if (self.maxLines or 0) > 0 then lines = math.min(lines, self.maxLines) end
    end
    return lines * 14
end
local Page, CDM, Fire = world.Page, world.CDM, world.Fire
local config, mode = world.Config(), arg[2]
local key = "b1"
local anchor = assert(world.Grid:Tile(key))
local tile = { key = key, family = CDM.FAMILY.COOLDOWN, aura = true, name = "Fireball", texture = 1001 }
local function Open(slot, family, aura)
    if Page.popover and Page.popover:IsShown() then Page.popover:Hide() end
    Page.selected, tile.family, tile.aura = slot or "ess", family or CDM.FAMILY.COOLDOWN, aura ~= false
    assert(Page.TogglePopover(tile, anchor))
    return Page.popover
end
local function Fresh()
    if Page.popover then Page.popover:Hide() end
    Page.spellSpecScope = false
    config.spellsData = ""
    return Open()
end
-- Model the client's synchronous focus events.
local function Focusable(edit)
    edit.ClearFocus = function(self)
        local focused = self.focus
        self.focus = false
        if focused then Fire(self, "OnEditFocusLost") end
    end
    edit.SetFocus = function(self) self.focus = true end
    return edit
end
local function Type(edit, text)
    Focusable(edit):SetFocus()
    edit:SetText(text)
    Fire(edit, "OnTextChanged", true)
end
-- The runtime's text and glow rules (MSUF_Suite_CooldownManager/Const.lua).
local function Runtime()
    local runtime = {}
    local chunk = assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Const.lua"))
    setfenv(chunk, setmetatable({ Constants = { SpellCooldownConsts = { GLOBAL_RECOVERY_CATEGORY = 133 } } }, { __index = _G }))
    chunk("CDM", { CDM = runtime, NS = { CDM = CDM, GlowEngine = world.P.Suite.GlowEngine }, Suite = world.P.Suite })
    return runtime.Const
end
local function Pick(row, value)
    Fire(row.choice, "OnClick")
    world.Dropdown().onSelect(value)
end
local function SpecField(field, shared)
    local pop = Fresh()
    assert(Page.SetSpellField(key, field, shared))
    Fire(pop.spec, "OnClick")
    assert(Page.spellSpecScope)
    return pop, pop.rows[field]
end
-- A redraw can move the selected icon to another button or hide it.
local function CheckSampleAnchors(ui)
    local paint, workspace = ui.PaintPreview, ui.workspace
    local clicked, moved = world.Widget("Button"), world.Widget("Button")
    function clicked:Light(on) self.lit = on end
    moved.Light = clicked.Light
    ui.workspace = true
    ui.sampleFocus, ui.sampleState, ui.sampleSetting = "b2", "recharge", "blackNoCharges"
    ui.PaintPreview = function() Page.MovePopover(moved) end
    assert(Page.TogglePopover(tile, clicked))
    assert(Page.popover.anchor == moved and moved.lit and not clicked.lit, "only the new anchor stays lit")
    assert(ui.sampleSeen.key == key, "a skipped column repaint must still bind the new spell")
    ui.sampleFocus, ui.sampleState, ui.sampleSetting = key, "recharge", "blackNoCharges"
    ui.PaintPreview = function() Page.popover:Hide() end
    assert(not Page.TogglePopover({ key = "b2", family = CDM.FAMILY.COOLDOWN }, clicked))
    assert(not clicked.lit and not moved.lit, "closing during a repaint must not relight the anchor")
    ui.PaintPreview, ui.workspace = paint, workspace
end
local tests = {}
function tests.F01_bool()
    local bar=CDM.KEYS.bar
    config[bar.barStackMax],config[bar.barStackColorAt],config[bar.barStackColorAt2],config[bar.barStackColorAt3]=9,7,3,7
    local states=Page.StackSamples("bar")
    assert(#states==4 and states[2][1]==3 and states[3][1]==7 and states[4][1]==9,"show actual thresholds once in order")
    local spell=Fresh()
    assert(Page.SetSpellField(key,"actionGlowSpell",133))
    assert(Page.SetSpellField(key,"glowHealth",35))
    Page.PaintPopover()
    local demo=assert(spell.actionSample,"action example is present")
    assert(demo.shown and demo.icon and demo.text.text:find("35",1,true),"action preview gives the actual threshold")
    Fire(demo,"OnClick")
    assert(demo.blocked,"toggle the condition without changing the saved spell")
    assert(Page.SpellField(key,"glowHealth")==35)
    local sample = { sampleState = "ready" }
    local black = Fresh().rows.blackNoCharges
    assert(black and not black.on:IsEnabled(), "only at zero needs Black icon on cooldown")
    Page.MatchSample(sample)
    assert(Page.SetSpellField(key, "blackCooldown", true))
    Page.MatchSample(sample)
    assert(sample.sampleState == "cooldown", "preview switches when black is enabled")
    assert(black.on:IsEnabled())
    Fire(black.on, "OnClick")
    assert(Page.SpellField(key, "blackNoCharges"), "the charge condition is stored with the black icon")
    Page.MatchSample(sample)
    assert(sample.sampleState == "recharge" and sample.sampleSetting == "blackNoCharges", "compare at one charge left")
    Fire(black.reset, "OnClick")
    assert(Page.SpellField(key, "blackNoCharges") == nil, "reset returns to the bar setting")
    Page.MatchSample(sample)
    sample.sampleState = "ready"
    Page.MatchSample(sample)
    assert(sample.sampleState == "ready", "respect a manual preview change")
    assert(Page.SetSpellField(key, "reserve", 2))
    assert(Page.CustomLine(key):find("Keep space", 1, true))
    local ui = Page.ui
    ui.sampleFocus, ui.sampleState, ui.sampleSetting = key, "recharge", "blackNoCharges"
    assert(Page.TogglePopover({ key = "b2", family = CDM.FAMILY.COOLDOWN }, anchor))
    assert(not ui.sampleFocus and not ui.sampleSetting and ui.sampleState ~= "recharge",
        "switching spells without closing must not spread the comparison to the whole bar")
    assert(ui.sampleSeen.key == "b2", "compare the new spell against its own settings")
    ui.sampleFocus, ui.sampleState, ui.sampleSetting = "b2", "recharge", "blackNoCharges"
    Page.popover:Hide()
    assert(not ui.sampleFocus and not ui.sampleSetting, "closing a spell drops its charge comparison")
    CheckSampleAnchors(ui)
    local pop, row = SpecField("tts", true)
    Fire(row.off, "OnClick")
    assert(Page.SpellField(key, "tts") == false, "F01: TTS Off inherited shared On")
    assert(CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), Page.Spec())[key].tts == false)
    Fire(row.off, "OnClick")
    assert(Page.SpellField(key, "tts") == false, "an explicit spec choice must remain explicit")
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "tts") == true, "Reset must inherit shared On")
end
function tests.SPEECH()
    local pop = Fresh()
    local phrase = assert(pop.rows.ttsText, "speech text control")
    assert(not phrase.edit:IsEnabled() and not phrase.play:IsEnabled(), "speech starts disabled")
    Fire(pop.rows.tts.on, "OnClick")
    assert(phrase.edit:IsEnabled() and phrase.play:IsEnabled())
    local old, spoken = world.P.S.CooldownManagerPreviewSpeech
    world.P.S.CooldownManagerPreviewSpeech = function(value) spoken = value; return true end
    Type(phrase.edit, "  Jetzt kicken!  ")
    Fire(phrase.edit, "OnEnterPressed")
    assert(Page.SpellField(key, "ttsText") == "Jetzt kicken!")
    Fire(phrase.play, "OnClick")
    assert(spoken == "Jetzt kicken!", "preview says the saved phrase")
    Fire(pop.spec, "OnClick")
    Type(phrase.edit, "")
    Fire(phrase.edit, "OnEnterPressed")
    assert(Page.SpellField(key, "ttsText") == "", "explicit name shadows the shared phrase")
    Fire(phrase.play, "OnClick")
    assert(spoken == "Fireball", "preview falls back to the spell name")
    pop.entryName = "|A:quality:16:16|a Healing Potion"
    Fire(phrase.play, "OnClick")
    assert(spoken == "Healing Potion", "the quality atlas is not spoken")
    pop.entryName = "Fireball"
    Fire(phrase.reset, "OnClick")
    assert(Page.SpellField(key, "ttsText") == "Jetzt kicken!", "reset inherits shared phrase")
    assert(not Page.SetSpellField(key, "ttsText", "|Hspell:123|h") and not Page.SetSpellField(key, "ttsText", string.rep("a",41)))
    assert(Page.SetSpellField(key, "ttsText", string.rep("界",40)), "count characters, not bytes")
    world.P.S.CooldownManagerPreviewSpeech = old
    Fresh()
end
-- What the runtime reads for each choice's first entry (the menu's 0).
local FIRST = { reserve = 1, formRule = 0, glowHero = 0, castUnit = 1, readyMode = 1, swipe = CDM.SWIPE.NORMAL, desat = CDM.CHOICE.BAR, timeText = CDM.CHOICE.BAR,
    stackText = CDM.CHOICE.BAR, textTop = CDM.CHOICE.BAR, auraUnit = 1, auraCountdown = CDM.AURA_COUNTDOWN.AURA, actionGlowUnit = 1,
    actionGlowMode = CDM.ACTION_GLOW.PRESENT, actionAuraDisplay = CDM.ACTION_AURA.GLOW, actionAuraGlow = CDM.ACTION_AURA_GLOW.SHOW,
    stackGlowOp = CDM.STACK_OP.AT_LEAST, stackIconOp = CDM.STACK_OP.AT_LEAST, glowStyle = 0, potionItem = 0 }
-- Two ranks of one potion (same name) and another one, with Blizzard's marks.
local family = false
C_Item.GetItemCount = function(id) return id == 7002 and 4 or 0 end
world.P.S.CooldownManagerPotionChoices = function(id) if id == key then return { 7001, 7002, 7003 }, family end end
world.P.S.CooldownManagerItemQuality = function(id) return id < 7003 and { iconChat = "Rank" .. id } or nil end
function tests.F01_choice()
    local pop, row = SpecField("swipe", 2)
    Pick(row, 0)
    assert(Page.SpellField(key, "swipe") == CDM.SWIPE.NORMAL and row.choice.text == "Normal" and row.reset.shown,
        "F01: Normal inherited Reversed")
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "swipe") == 2)
    local K = Runtime()
    local env = getfenv(Page.DynamicChoices)
    rawset(env, "GetNumShapeshiftForms", function() return 1 end)
    rawset(env, "GetShapeshiftFormInfo", function() return 1, true, true, 133 end)
    rawset(env, "C_ClassTalents", { GetActiveConfigID = function() return 7 end,
        GetHeroTalentSpecsForClassSpec = function() return { 99 } end })
    rawset(env, "C_Traits", { GetSubTreeInfo = function() return { name = "Fire" } end })
    Fresh()
    for _, field in ipairs(Page.FIELDS) do
        if field.kind == "choice" then
            assert(FIRST[field.key], "F01: say what the runtime reads for the first choice of " .. field.key)
            pop, row = SpecField(field.key, field.menu[#field.menu].value)
            -- An inline comparison sits in front of its threshold's row (stackGlowOp: stackGlow).
            local button = field.inline and pop.rows[(field.key:gsub("Op$", ""))].op or row.choice
            local shared = config.spellsData
            config.spellsData = ""
            Page.PaintPopover()
            local inherited = button.text
            config.spellsData = shared
            Page.PaintPopover()
            Fire(button, "OnClick")
            world.Dropdown().onSelect(0)
            local effective = CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), Page.Spec())[key]
            assert(Page.SpellField(key, field.key) == FIRST[field.key] and effective[field.key] == FIRST[field.key],
                "F01: the first choice inherited the shared choice: " .. field.key)
            assert(button.text == inherited, "F01: a stored first choice reads differently: " .. field.key)
        end
    end
    -- Glow style 0 is the bar's style, not Blizzard alert (style 1).
    assert(K.GlowSpec({ glowStyle = 0 }, 3) == 3 and K.GlowSpec({ glowStyle = 1 }, 3) == 1 and K.GlowSpec({}, 3) == 3,
        "F01: the runtime must read a specialization's glow style 0 as the bar's style")
    pop = Fresh()
    assert(Page.SetSpellField(key, "glowStyle", 1))
    Fire(pop.rows.glowStyle.choice, "OnClick")
    assert(world.Dropdown().current == 1 and pop.rows.glowStyle.choice.text == "Blizzard alert",
        "F01: a shared Blizzard alert must not read as the bar setting")
    -- Forever: a saved earlier rank of a form still names that form in the popover and sample label.
    local prevForever = world.P.Suite.Client.isForever
    local prevFormKey = world.P.S.CooldownManagerFormKey
    local prevSpellName = C_Spell.GetSpellName
    world.P.Suite.Client.isForever = true
    world.P.S.CooldownManagerFormKey = function(spell)
        if spell == 10290 then return 465 end
        if spell == 9634 then return 5487 end
        return spell
    end
    C_Spell.GetSpellName = function(id)
        if id == 10290 then return "Devotion Aura" end
        return prevSpellName(id)
    end
    rawset(env, "GetShapeshiftFormInfo", function() return 1, true, true, 10290 end)
    pop = Fresh()
    assert(Page.SetSpellField(key, "formRule", 465))
    Page.PaintPopover()
    assert(pop.rows.formRule.choice.text == "Devotion Aura",
        "Forever form rule lost its dropdown label after training rank 2: " .. tostring(pop.rows.formRule.choice.text))
    assert(Page.SampleLabel(pop.rows.formRule.field, 465, "Form or stance") == "Devotion Aura",
        "Forever form sample label lost its name after training rank 2")
    world.P.Suite.Client.isForever = prevForever
    world.P.S.CooldownManagerFormKey = prevFormKey
    C_Spell.GetSpellName = prevSpellName
end
-- "Potion or item": the entry's own way, the best held, then every item with
-- the mark of its rank and its bag count; no row for other entries.
function tests.POTION()
    local getName = C_Item.GetItemNameByID
    C_Item.GetItemNameByID = function(id) return id < 7003 and "Light's Potential" or "Draught" end
    local row = Fresh().rows.potionItem
    assert(row:IsShown() and row.choice.text == "Default", "potion row: " .. tostring(row.choice.text))
    Fire(row.choice, "OnClick")
    local menu = world.Dropdown().values or row.field.menu
    assert(#menu == 5 and menu[1].text == "Default" and menu[2].text == "Best in bags" and menu[2].value == CDM.POTION_BEST)
    assert(menu[3].text == "|A:Rank7001:16:16|a Light's Potential" and menu[4].text == "|A:Rank7002:16:16|a Light's Potential (4)"
        and menu[5].text == "Draught", "ranks are told apart by their mark")
    Pick(row, 7002)
    assert(Page.SpellField(key, "potionItem") == 7002 and row.choice.text == "|A:Rank7002:16:16|a Light's Potential",
        "the button names the rank without its count: " .. tostring(row.choice.text))
    assert(Page.CustomLine(key):find("Potion or item (|A:Rank7002", 1, true), Page.CustomLine(key))
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "potionItem") == nil and row.choice.text == "Default")
    -- The picker's rows and the bar's tiles carry the mark next to the plain name.
    assert(Page.MarkedName("i7001", "Potion") == "|A:Rank7001:16:16|a Potion" and Page.MarkedName(key, "Potion") == "Potion")
    local rows = {}
    world.P.S.CooldownManagerConsumableCatalog = function() return { { 7002 } }, {} end
    Page.PickerStock.Add(0, {}, function(index, _, text) rows[index] = { text = text } return rows[index] end, error, {})
    world.P.S.CooldownManagerConsumableCatalog = nil
    assert(rows[2].text == "Light's Potential" and rows[2].mark == "|A:Rank7002:16:16|a " and rows[2].stock == 4, "picker row")
    -- WoW Forever's families show the best one on their own; same names count up.
    family = true
    world.P.S.CooldownManagerItemQuality = function() end
    Page.PaintPopover()
    Fire(row.choice, "OnClick")
    menu = row.field.menu
    assert(#menu == 4 and menu[1].text == "Best in bags" and menu[1].value == 0 and menu[2].value == 7001
        and menu[3].text == "Light's Potential +1 (4)" and row.choice.text == "Best in bags", "an item family's choices")
    tile.key = "b2"
    assert(not Fresh().rows.potionItem:IsShown(), "only potions and healthstones have the row")
    tile.key, family = key, false
    C_Item.GetItemNameByID = getName
end
-- "Potions and racials" shows the own racial without a saved list: the picker's row knows that bar, tracked by Blizzard (b30) or not.
function tests.RACIAL()
    local S, lists, book = world.P.S, config.listsData, C_SpellBook
    local consumables, catalog, entries = S.CooldownManagerConsumableCatalog, S.CooldownManagerCatalogEntries, S.CooldownManagerBarEntries
    S.CooldownManagerConsumableCatalog = function() return {}, { { 26297 }, { 20572 } } end
    S.CooldownManagerCatalogEntries = function(family)
        local rows = catalog(family)
        for _, row in ipairs(rows) do if row.key == "b30" then row.spell = 26297 end end
        return rows
    end
    S.CooldownManagerBarEntries = function(slot, ...)
        local rows = entries(slot, ...)
        if slot == "ext" and not Page.WhereIs("s20572") then rows[#rows + 1] = { key = "s20572", name = "Blood Fury", known = true } end
        return rows
    end
    C_SpellBook = { IsSpellKnownOrInSpellBook = function() return true end }
    if Page.popover then Page.popover:Hide() end
    config.listsData, Page.selected = "", "ext"
    assert(Page.TogglePicker(world.Grid.plus))
    local function Row(racial)
        for _, row in ipairs(Page.picker.rows) do if row:IsShown() and row.item.key == racial then return row end end
    end
    for _, racial in ipairs({ "b30", "s20572" }) do
        assert(Row(racial).status.text == "On this bar", racial .. " on its default bar reads: " .. Row(racial).status.text)
        Fire(Row(racial), "OnClick")
        assert(config.listsData == "" and Page.picker.note.text == "", "a racial already on the bar was added again")
    end
    Page.selected = "ess"
    Page.RebuildPicker()
    for _, racial in ipairs({ "b30", "s20572" }) do
        assert(Row(racial).status.text == "On Potions and racials", racial .. " on another bar reads: " .. Row(racial).status.text)
        Fire(Row(racial), "OnClick")
        assert(Page.picker.note.text:find("^Moved .+ from Potions and racials%.$"), racial .. ": " .. Page.picker.note.text)
        assert(Row(racial).status.text == "On this bar", racial .. " did not move")
    end
    Page.picker:Hide()
    S.CooldownManagerConsumableCatalog, S.CooldownManagerCatalogEntries, S.CooldownManagerBarEntries = consumables, catalog, entries
    config.listsData, C_SpellBook = lists, book
end
-- The list names bars under its spells: the bar itself, or the one the icons past Maximum icons show on.
function tests.RENAME()
    local T, ess, c1, shortName, lists = world.P.T, CDM.KEYS.ess, CDM.KEYS.c1, Page.ShortName, config.listsData
    local on, name, cap, route = config[c1.on], config[c1.name], config[ess.maxIcons], config[ess.overflow]
    local colors, check, paintCheck = T.colors, T.MenuCheck, T.PaintMenuCheck
    T.colors = setmetatable({ pillBase = { 0, 0, 0 }, pillHover = { 1, 1, 1 } }, { __index = colors })
    T.MenuCheck, T.PaintMenuCheck = function(parent) return world.Widget("Frame", parent) end, function() end
    Page.ShortName = Page.BarName
    if Page.popover then Page.popover:Hide() end
    local list = Page.CreateTileGrid(nil, world.Grid.host, 0, 0, 360, true)
    local paint, paints = list.PaintTiles, 0
    list.PaintTiles = function(...) paints = paints + 1 return paint(...) end
    local function Line(wanted, what)
        list:Refresh()
        assert(list.tiles[1].detail.text == wanted, what .. ": " .. tostring(list.tiles[1].detail.text))
    end
    config.listsData = assert(CDM.Codec.EncodeLists({ specs = { [Page.Spec()] = { c1 = { "b4" } } } }))
    config[c1.on], config[c1.name], Page.selected = true, "Old name", "c1"
    Line("Old name", "a spell without own options")
    Page.SetText(c1.name, "New name")
    Line("New name", "the renamed bar")
    config[ess.maxIcons], config[ess.overflow], world.Runtime.moved.b1, Page.selected = 1, CDM.SLOT_INDEX.c1 + 1, "c1", "ess"
    Line("Past Maximum icons: shown on New name.", "an icon shown on another bar")
    Page.SetText(c1.name, "Raid")
    Line("Past Maximum icons: shown on Raid.", "the renamed other bar")
    local before = paints
    list:Refresh()
    assert(paints == before, "an unchanged list was painted again")
    list.host:Hide()
    T.colors, T.MenuCheck, T.PaintMenuCheck = colors, check, paintCheck
    world.Runtime.moved.b1, Page.ShortName, config.listsData = nil, shortName, lists
    config[c1.on], config[c1.name], config[ess.maxIcons], config[ess.overflow] = on, name, cap, route
end
-- The runtime runs a custom timer only for what it tracks on you (AuraTimers.lua Classify). Anywhere else its rows are dimmed
-- and say why, a saved value stays in sight and can be reset, and "Track on: Me" makes them work.
function tests.TIMER()
    Page.spellSpecScope, config.spellsData = false, ""
    local function Rows(unit, enabled, what)
        tile.unit = unit
        local rows = Open("bar", CDM.FAMILY.AURA).rows
        for _, name in ipairs({ "timerDuration", "timerSpell" }) do
            local row = rows[name]
            local control = row.minus or row.edit
            assert(row:IsShown() and (control.enabled ~= false) == enabled and (row.alpha == 1) == enabled,
                name .. " for " .. what .. (enabled and " must work" or " must be dimmed"))
            Fire(row.tip, "OnEnter")
            local text = ""
            for _, line in ipairs(world.Tooltip.lines) do text = text .. "|" .. tostring(line) end
            assert((text:find('Needs "Track on" set to "Me".', 1, true) == nil) == enabled, name .. " for " .. what .. " explains itself: " .. text)
            Fire(row.tip, "OnLeave")
        end
        return rows
    end
    Rows("player", true, "a buff on you")
    Rows(nil, true, "a buff without a known unit")
    assert(Page.SetSpellField(key, "timerDuration", 12))
    for _, unit in ipairs({ "both", "group", "target" }) do Rows(unit, false, unit) end
    local rows = Page.popover.rows
    assert(rows.timerDuration.value.text == "12" and rows.timerDuration.reset.shown, "a saved timer is out of sight")
    Fire(rows.timerDuration.reset, "OnClick")
    assert(Page.SpellField(key, "timerDuration") == nil, "a dimmed timer cannot be reset")
    assert(Page.SetSpellField(key, "auraUnit", 2))
    Rows("target", true, "a debuff tracked on you")
    assert(Page.SetSpellField(key, "auraUnit", 3))
    Rows("player", false, "a buff tracked on the target")
    -- Rows of another specialization carry no unit: the key of an added buff or debuff says where it is tracked.
    for added, onYou in pairs({ a32645 = true, d32645 = false, g33206 = false }) do
        tile.key = added
        Rows(nil, onYou, added .. " in another specialization")
        assert(Page.SetSpellField(added, "auraUnit", 2))
        Rows(nil, true, added .. " tracked on you")
        assert(Page.SetSpellField(added, "auraUnit", 3))
        Rows(nil, false, added .. " tracked on the target")
    end
    Page.popover:Hide()
    tile.key, tile.unit, config.spellsData = key, nil, ""
end
function tests.F01_step()
    local pop, row = SpecField("stackGlow", 5)
    for _ = 1, 5 do Fire(row.minus, "OnClick") end
    assert(Page.SpellField(key, "stackGlow") == 0 and row.value.text == "Off", "F01: Off inherited shared threshold: " .. tostring(Page.SpellField(key, "stackGlow")) .. "/" .. tostring(row.value.text))
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "stackGlow") == 5)
end
function tests.F01_sound()
    local pop, row = SpecField("sound", "kit:316406")
    local original, selected = Page.OpenSoundPicker
    Page.OpenSoundPicker = function(_, _, pick) selected = pick end
    Fire(row.choice, "OnClick")
    selected("")
    Page.OpenSoundPicker = original
    assert(Page.SpellField(key, "sound") == "" and row.choice.text == "None" and not row.play.enabled,
        "F01: None inherited shared sound")
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "sound") == "kit:316406")
end
-- A specialization follows the bar's glow color and the default stack color
-- over shared colors ("", which the runtime reads as no own color).
local function Effective()
    return CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), Page.Spec())[key]
end
local function Selected(row)
    for i = 1, #row.swatches do
        if row.swatches[i]:IsShown() and row.swatches[i].edge.color[1] == 0.2 then return i end
    end
end
function tests.F01_color()
    local K = Runtime()
    local pop, row = SpecField("glowColor", "ff4d4d")
    assert(Selected(row) == 3)
    Fire(row.swatches[3], "OnClick")
    assert(Page.SpellField(key, "glowColor") == "" and Effective().glowColor == "" and row.reset.shown
        and Selected(row) == nil, "F01: following the bar inherited the shared glow color")
    local style, r, g, b = K.GlowSpec(Effective(), 2, true, 0.1, 0.2, 0.3)
    assert(style == 2 and r == 0.1 and g == 0.2 and b == 0.3, "F01: the runtime must tint with the bar's glow color")
    assert(K.GlowSpec(Effective(), 2) == 2 and select("#", K.GlowSpec(Effective(), 2)) == 1, "F01: no tint: the art's gold")
    Fire(row.swatches[5], "OnClick")
    assert(Page.SpellField(key, "glowColor") == "4db8ff" and Selected(row) == 5)
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "glowColor") == "ff4d4d" and Selected(row) == 3, "F01: Reset must inherit the shared glow color")
    Page.spellSpecScope = false
    Page.PaintPopover()
    Fire(row.swatches[3], "OnClick")
    assert(Page.SpellField(key, "glowColor") == nil and Selected(row) == nil, "a shared color clicked again follows the bar")
    -- The stack color: Default in a specialization over a shared color.
    pop = Fresh()
    row = pop.rows.stackColorAt
    assert(Page.SetSpellField(key, "stackColorAt", 3) and Page.SetSpellField(key, "stackColor", "4dff73"))
    Fire(pop.spec, "OnClick")
    Fire(row.swatch, "OnClick")
    assert(world.Dropdown().current == "4dff73")
    world.Dropdown().onSelect("")
    local dr, dg, db = world.P.RGB(CDM.SPELL_DEFAULTS.stackColor)
    local fill = row.swatch.fill.color
    assert(Page.SpellField(key, "stackColor") == "" and Effective().stackColor == "" and row.reset.shown
        and fill[1] == dr and fill[2] == dg and fill[3] == db, "F01: Default inherited the shared stack color")
    Fire(row.swatch, "OnClick")
    assert(world.Dropdown().current == "", "F01: an explicit default must show as Default")
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "stackColor") == "4dff73" and Page.SpellField(key, "stackColorAt") == 3,
        "F01: Reset must inherit the shared stack color")
end
function tests.F03()
    local pop = Fresh()
    local K = Runtime()
    for _, switches in ipairs({ { true, false }, { false, true }, { false, false }, { true, true } }) do
        config.ess_stackText, config.ess_charges = switches[1], switches[2]
        Page.PaintPopover()
        local shown = K.BarStacks({ stackText = switches[1], charges = switches[2] }, true)
        assert(pop.rows.stackText.choice.text == (shown and "Show" or "Hide"), "F03: combined charges hint")
    end
    for _, slot in ipairs({ "bar", "c1" }) do
        config.c1_kind, config.c1_cooldownDuration = CDM.KIND.COOLDOWN, true
        Open(slot, slot == "bar" and CDM.FAMILY.AURA or CDM.FAMILY.COOLDOWN)
        for _, switches in ipairs({ { true, false }, { false, true }, { false, false }, { true, true } }) do
            config[CDM.KEYS[slot].cdText], config[CDM.KEYS[slot].barTime] = switches[1], switches[2]
            Page.PaintPopover()
            local shown = K.BarTime({ kind = Page.Kind(slot), cooldownDuration = slot == "c1",
                cdText = switches[1], barTime = switches[2] })
            assert(pop.rows.timeText.on.active == shown and pop.rows.timeText.off.active ~= shown, "F03: combined countdown hint")
        end
    end
    config.c1_kind, config.c1_barTime, config.c1_cdText = CDM.KIND.AURA_ICON, false, true
    Open("c1", CDM.FAMILY.AURA)
    assert(K.BarTime({ kind = Page.Kind("c1"), cooldownDuration = true, cdText = true, barTime = false })
        and pop.rows.timeText.on.active and pop.rows.threshold.plus.enabled,
        "an old timer choice must not turn off countdowns on a buff icon")
end
function tests.U04()
    local pop = Fresh()
    local keys = { "actionGlowSpell", "actionGlowRequireSpell", "requireSpell1", "excludeSpell1",
        "requireSpell2", "excludeSpell2", "requireSpell3", "excludeSpell3", "icon" }
    local writes = world.Writes()
    for _, field in ipairs(keys) do
        if field:find("^requireSpell") or field:find("^excludeSpell") then
            Fire(pop.tabs.talents, "OnClick")
            local section = Page.POPOVER_SECTIONS[field:find("^require") and 10 or 11]
            assert(section.button.nextKey == field, "Add must use the first empty slot")
            Fire(section.button, "OnClick")
            assert(pop.rows[field]:IsShown() and world.Writes() < writes + #keys)
        else
            Fire(field == "icon" and pop.tabs.display or pop.tabs.glow, "OnClick")
        end
        local edit = pop.rows[field].edit
        Type(edit, field == "icon" and "12345" or "Fireball")
        edit:ClearFocus()
        local expected = field == "icon" and 12345 or 133
        assert(Page.SpellField(key, field) == expected, "U04: blur lost " .. field)
        Type(edit, field == "icon" and "54321" or "Frost Nova")
        Fire(edit, "OnEscapePressed")
        assert(Page.SpellField(key, field) == expected and not edit.dirty, "U04: Escape committed " .. field)
        Type(edit, field == "icon" and "0" or "bogus spell")
        edit:ClearFocus()
        Page.PaintPopover()
        assert(edit:GetText() == (field == "icon" and "0" or "bogus spell") and Page.noteError,
            "U04: invalid input disappeared: " .. field)
        Fire(edit, "OnEscapePressed")
    end
    assert(world.Writes() == writes + #keys, "blur or Escape committed twice")
    local edit = pop.rows.actionGlowSpell.edit
    Type(edit, "Frost Nova")
    pop:Hide()
    assert(Page.SpellField(key, "actionGlowSpell") == 122 and world.Writes() == writes + #keys + 1,
        "U04: closing lost input or committed twice")
    Open("bar", CDM.FAMILY.AURA)
    edit = pop.rows.timerSpell.edit
    Type(edit, "Fireball")
    Fire(edit, "OnEnterPressed")
    assert(Page.SpellField(key, "timerSpell") == 133 and world.Writes() == writes + #keys + 2,
        "U04: Enter followed by blur committed twice")
    Type(edit, "bogus spell")
    pop:Hide()
    Open("bar", CDM.FAMILY.AURA)
    assert(edit:GetText() == "bogus spell" and edit.dirty, "U04: reopening must retain invalid input for correction")
    Fire(edit, "OnEscapePressed")
    assert(edit:GetText() == "Fireball", "U04: Escape must restore the stored name")
    Type(edit, "Frost Nova")
    Fire(pop.spec, "OnClick")
    assert(Page.spellSpecScope and Page.SpellOverrides().e[key].timerSpell == 122,
        "U04: scope switch must commit under the old scope")
end
-- Typed text belongs to its entry, and a reset drops it.
function tests.U04_entries()
    local pop = Fresh()
    local row = pop.rows.actionGlowSpell
    Type(row.edit, "bogus spell")
    row.edit:ClearFocus()
    pop:Hide()
    assert(Page.TogglePopover({ key = "b2", family = CDM.FAMILY.COOLDOWN, aura = true }, anchor) and pop:IsShown()
        and pop.key == "b2", "U04: invalid input of a closed popover blocked another entry")
    assert(row.edit:GetText() == "" and not row.edit.dirty, "U04: typed text moved to another entry")
    Type(row.edit, "Frost Nova")
    assert(Page.TogglePopover({ key = key, family = CDM.FAMILY.COOLDOWN, aura = true }, anchor) and pop.key == key)
    assert(Page.SpellField("b2", "actionGlowSpell") == 122 and Page.SpellField(key, "actionGlowSpell") == nil
        and row.edit:GetText() == "", "U04: switching entries must store typed input on its own entry")
    assert(Page.SetSpellField(key, "actionGlowSpell", 133))
    Type(row.edit, "bogus spell")
    row.edit:ClearFocus()
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "actionGlowSpell") == nil and row.edit:GetText() == "" and not row.edit.dirty,
        "U04: Reset must drop typed text")
end
function tests.U10()
    local pop = Fresh()
    for _, field in ipairs({ "readyAlpha", "cdAlpha", "threshold", "tenthsSeconds", "stackGlow", "stackColorAt" }) do
        local row = pop.rows[field]
        local rounded = row.field.step < 1 and 2.7 or 3
        Fire(row.value, "OnClick")
        local edit = assert(row.edit, "U10: number has no inline edit: " .. field)
        Type(edit, "9999")
        Fire(edit, "OnEnterPressed")
        assert(Page.SpellField(key, field) == row.field.max, "U10: clamp failed")
        Fire(row.value, "OnClick")
        Type(edit, "2.7")
        edit:ClearFocus()
        assert(Page.SpellField(key, field) == rounded, "U10: step rounding failed")
        Fire(row.value, "OnClick")
        Type(edit, "9")
        Fire(edit, "OnEscapePressed")
        assert(Page.SpellField(key, field) == rounded and not edit:IsShown() and row.value:IsShown(), "U10: cancel failed")
    end
    Fire(pop.rows.stackGlow.value, "OnClick")
    Type(pop.rows.stackGlow.edit, "0")
    pop.rows.stackGlow.edit:ClearFocus()
    assert(Page.SpellField(key, "stackGlow") == nil, "U10: 0 must disable shared off fields")
    Open("bar", CDM.FAMILY.AURA)
    local row = pop.rows.timerDuration
    Fire(row.value, "OnClick")
    Type(row.edit, "601")
    row.edit:ClearFocus()
    assert(Page.SpellField(key, "timerDuration") == 600)
    Open()
    assert(Page.SetSpellField(key, "stackGlow", 5))
    Fire(pop.spec, "OnClick")
    row = pop.rows.stackGlow
    Fire(row.value, "OnClick")
    Type(row.edit, "0")
    row.edit:ClearFocus()
    assert(Page.SpellField(key, "stackGlow") == 0, "U10: typed spec Off must override shared threshold")
    Fire(row.reset, "OnClick")
    assert(Page.SpellField(key, "stackGlow") == 5)
    local other = assert(world.Grid:Tile("b2"))
    assert(Page.TogglePopover({ key = "b2", family = CDM.FAMILY.COOLDOWN, aura = true }, other))
    pop:Hide()
    assert(Page.SpellField("b2", "stackGlow") == nil, "U10: a hidden number editor wrote into the next entry")
    -- Leaving the box unchanged closes it; invalid text goes back on leaving
    -- and stays open for correction on Enter.
    pop = Fresh()
    row = pop.rows.readyAlpha
    Fire(row.value, "OnClick")
    Focusable(row.edit):SetFocus()
    row.edit:ClearFocus()
    assert(not row.edit:IsShown() and row.value:IsShown(), "U10: an unchanged number box stayed open")
    Fire(row.value, "OnClick")
    Type(row.edit, "abc")
    Fire(row.edit, "OnEnterPressed")
    assert(row.edit:IsShown() and row.edit:GetText() == "abc" and Page.noteError, "U10: Enter dropped invalid text")
    row.edit:ClearFocus()
    assert(not row.edit:IsShown() and row.value:IsShown() and Page.SpellField(key, "readyAlpha") == nil
        and not row.edit.dirty, "U10: invalid text left in a number box must go back to the stored value")
end
-- Longer translations (here: German-length stand-ins) wrap instead of
-- running past the 150 px label column and the scope line.
local LABEL = "Ready glow requires enough resources"
local SCOPE = "Edit for"
function tests.U11()
    local pop = Fresh()
    local row, below = pop.rows.readyResources, pop.rows.fullChargeGlow
    local before, top = below.points[1][5], pop.top
    assert(row:GetHeight() == 24, "U11: a one-line label keeps its row")
    world.L[LABEL] = "Leuchten bei Bereitschaft erfordert genug Ressourcen"
    Page.PaintPopover()
    assert(row:GetHeight() == 32 and below.points[1][5] == before - 8, "U11: wrapped label did not grow its row")
    assert(row.tip:GetHeight() == 32 and row.label.points[1][1] == "LEFT", "U11: row must stay centered")
    world.L[LABEL] = "Leuchten bei Bereitschaft erfordert genug Ressourcen, sonst bleibt das Symbol ohne Leuchten stehen"
    Page.PaintPopover()
    assert(row:GetHeight() == 32, "U11: a label wraps to two lines at most")
    world.L[SCOPE] = "Diese Auswahl gilt fuer diesen Zauber auf jeder Leiste und in jeder Spezialisierung deines Charakters."
    Page.PaintPopover()
    assert(pop.scope:GetHeight() == 28 and pop.top == top + 6, "U11: scope must wrap and move the rows below it")
    world.L[LABEL], world.L[SCOPE] = nil, nil
    Page.PaintPopover()
    assert(row:GetHeight() == 24 and pop.top == top and below.points[1][5] == before, "U11: rows return to one line")
end
function tests.U17()
    local pop = Fresh()
    assert(Page.SetSpellField(key, "glowColor", "12AbEf"))
    local swatch = pop.rows.glowColor.swatches[9]
    assert(swatch and swatch:IsShown() and swatch.hex == "12abef" and swatch.edge.color[1] == 0.2,
        "U17: imported color has no selected ninth swatch")
    Fire(swatch, "OnEnter")
    assert(world.Tooltip.text:find("#12abef", 1, true), "U17: custom color tooltip must name hex")
    -- Like any chosen swatch, clicked it follows the bar: cleared, or stored
    -- as "" by a specialization over the shared color.
    local frames = #world.Frames
    Fire(swatch, "OnClick")
    assert(Page.SpellField(key, "glowColor") == nil and not swatch:IsShown() and #world.Frames == frames,
        "U17: the imported swatch clicked must follow the bar")
    assert(Page.SetSpellField(key, "glowColor", "12AbEf"))
    Fire(pop.spec, "OnClick")
    Fire(swatch, "OnClick")
    assert(Page.SpellOverrides().e[key].glowColor == "12AbEf" and Page.SpellField(key, "glowColor") == ""
        and not swatch:IsShown(), "U17: a specialization must follow the bar over the imported color")
    Fire(pop.all, "OnClick")
    assert(Page.SetSpellField(key, "glowColor", "FF4D4D"))
    assert(not swatch:IsShown() and pop.rows.glowColor.swatches[3].edge.color[1] == 0.2)
    Fire(pop.rows.glowColor.swatches[3], "OnClick")
    assert(not swatch:IsShown() and Page.SpellField(key, "glowColor") == nil, "U17: chosen imported swatch must reset")
end
-- The popover's files load in their TOC order, from nothing of each
-- other, into a working popover.
local SPLIT_EXPORTS = { "FIELDS", "PreparePopoverFields", "PaintPopoverInput", "InitPopoverInput",
    "FlushPopoverInputs", "BeginPopoverNumber", "NewPopoverEdit", "PaintPopover", "TogglePopover", "popover" }
function tests.SPLIT()
    local handle = assert(io.open(root .. "/MSUF_Suite_EditorContent/MSUF_Suite_EditorContent_Mainline.toc", "rb"))
    local toc = handle:read("*a")
    handle:close()
    local files = {}
    for file in toc:gmatch("(Pages\\CooldownManager\\CooldownManagerPopover%w*%.lua)") do files[#files + 1] = file:gsub("\\", "/") end
    assert(#files == 3, "SPLIT: the TOC must list the popover and its two helper files")
    if Page.popover then Page.popover:Hide() end
    for _, name in ipairs(SPLIT_EXPORTS) do Page[name] = nil end
    for _, file in ipairs(files) do
        local chunk = assert(loadfile(root .. "/MSUF_Suite_Options/" .. file))
        setfenv(chunk, world.Strict)
        chunk("MSUF_Suite_Options", world.P)
    end
    local pop = Fresh()
    assert(pop and pop:IsShown() and #Page.FIELDS > 40 and pop.rows.glowColor and pop.rows.actionGlowSpell.edit,
        "SPLIT: the popover's files did not load into a working popover")
    Type(pop.rows.actionGlowSpell.edit, "Fireball")
    pop.rows.actionGlowSpell.edit:ClearFocus()
    Fire(pop.rows.readyAlpha.value, "OnClick")
    assert(Page.SpellField(key, "actionGlowSpell") == 133 and pop.rows.readyAlpha.edit:IsShown(),
        "SPLIT: inputs and number boxes must work after the split")
    pop:Hide()
end
function tests.RESOURCES()
    local pop = Fresh()
    local rows = pop.rows
    assert(rows.readyMode and rows.readyMode:IsShown(), "per-spell readiness control")
    Pick(rows.readyMode, CDM.READY_MODE.RESOURCES)
    Page.PaintPopover()
    assert(rows.powerAlpha:IsShown() and rows.powerAlpha.label.text == "Opacity with too few resources (%)"
        and rows.readyAlpha.label.text == "Opacity with enough resources (%)")
    assert(rows.powerDesat:IsShown() and rows.powerDesat.label.text == "Desaturate with too few resources"
        and rows.sound.label.text == "Sound with enough resources")
    assert(not rows.readyResources:IsShown() and rows.readyGlow.label.text == "Glow with enough resources")
    Fire(rows.powerAlpha.minus, "OnClick")
    Fire(rows.powerDesat.off, "OnClick")
    assert(Page.SpellField(key, "powerAlpha") == 99 and Page.SpellField(key, "powerDesat") == false)
    assert(Page.SpellField(key, "cdAlpha") == nil and Page.SpellField(key, "desat") == nil)
    Pick(rows.readyMode, CDM.READY_MODE.COOLDOWN)
    Page.PaintPopover()
    assert(rows.cdAlpha.label.text == "Opacity on cooldown (%)" and rows.readyResources:IsShown())
    assert(not rows.powerAlpha:IsShown() and not rows.powerDesat:IsShown())
    local old = world.P.S.CooldownManagerResourceReady
    world.P.S.CooldownManagerResourceReady = function(k) return k == key end
    Pick(rows.readyMode, 0)
    Page.PaintPopover()
    assert(rows.powerAlpha:IsShown() and rows.powerDesat:IsShown() and rows.powerAlpha.shownNumber == 99)
    world.P.S.CooldownManagerResourceReady = old
    Open("bar", CDM.FAMILY.AURA)
    assert(not rows.readyMode:IsShown() and rows.sound.label.text == "Sound when gained", "pooled aura labels")
end
function tests.SECTIONS()
    local pop = Fresh()
    local expected = { "Quick settings", "Appearance", "Buff and stacks", "Text", "Readiness", "Custom timer",
        "Glow", "Sound", "Action bars", "Show only if I know all of these", "Hide if I know any of these" }
    assert(Page.POPOVER_SECTIONS and #Page.POPOVER_SECTIONS == #expected, "SECTIONS: missing section model")
    for i, section in ipairs(Page.POPOVER_SECTIONS) do
        assert(section.label == expected[i])
        local visible, last = section.add ~= nil, nil
        for _, field in ipairs(Page.FIELDS) do
            local row = pop.rows[field.key]
            if field.section == section and row and row:IsShown() then
                visible = true
                local y = row.points[1][5]
                if last then assert(y == last - 26, "SECTIONS: broken row adjacency") end
                last = y
            end
        end
        local header = pop.headers[section]
        assert((header and header:IsShown() or false) == visible, "SECTIONS: empty header")
    end
    for _, field in ipairs(Page.FIELDS) do
        assert(field.section and (" " .. field.section.keys .. " "):find(" " .. field.key .. " ", 1, true),
            "SECTIONS: no section names " .. field.key)
    end
    local frames = #world.Frames
    Page.PaintPopover()
    assert(#world.Frames == frames, "SECTIONS: headers must be pooled")
    Open("bar", CDM.FAMILY.AURA)
    assert(pop.headers[Page.POPOVER_SECTIONS[6]]:IsShown(), "SECTIONS: timer section missing")
    Open("ess", CDM.FAMILY.COOLDOWN, false)
    assert(not pop.headers[Page.POPOVER_SECTIONS[6]]:IsShown(), "SECTIONS: empty timer header persists")
end
local function CheckTabGaps(pop)
    local right
    for _, button in ipairs({ pop.tabs.display, pop.tabs.glow, pop.tabs.talents }) do
        if button:IsShown() then
            local x = button.points[1][4]
            assert(x == (right and right + 6 or 12), "spell tabs need space for both borders")
            right = x + button:GetWidth()
        end
    end
    assert(right == pop:GetWidth() - 12, "tab spacing changed the outer margin")
end
function tests.TABS()
    local pop = Fresh()
    CheckTabGaps(pop)
    local glowHeight = pop.pages.glow.rowsHeight
    pop.pages.glow.rowsHeight = 0
    Page.LayoutSpellTabs(pop, pop:GetWidth(), pop:GetHeight())
    assert(not pop.tabs.glow:IsShown())
    CheckTabGaps(pop)
    pop.pages.glow.rowsHeight = glowHeight
    Page.PaintPopover()
    local writes = world.Writes()
    Fire(pop.tabs.glow, "OnClick")
    assert(pop.tab == "glow" and pop.pages.glow:IsShown() and not pop.pages.display:IsShown())
    assert(pop.rows.timeText.parent == pop.pages.quick)
    local second = { key = "b2", texture = 1002, family = CDM.FAMILY.COOLDOWN }
    assert(Page.TogglePopover(second, anchor))
    assert(pop.tab == "glow" and pop.key == "b2" and pop.pages.glow:IsShown() and world.Writes() == writes)
    Fire(pop.tabs.talents, "OnClick")
    local requireButton, exclude = Page.POPOVER_SECTIONS[10].button, Page.POPOVER_SECTIONS[11].button
    assert(requireButton:IsShown() and exclude:IsShown())
    for _, field in ipairs(Page.FIELDS) do
        if field.section.add then
            local row = pop.rows[field.key]
            assert(not row or not row:IsShown(), "an empty slot appeared before Add")
        end
    end
    for _, button in ipairs({ requireButton, exclude }) do
        local field = button.nextKey
        Fire(button, "OnClick")
        local row = pop.rows[field]
        Type(row.edit, "Fi")
        Type(row.edit, button == exclude and " " or "")
        if button == exclude then Fire(row.edit, "OnEnterPressed") else row.edit:ClearFocus() end
        assert(pop.draft == field and row:IsShown(), "empty draft lost its buttons before mouse up")
        Fire(row.reset, "OnClick")
        assert(not row:IsShown() and not pop.draft and button:IsShown() and button.nextKey == field
            and world.Writes() == writes, "empty talent row did not close cleanly")
    end
    Fire(exclude, "OnClick")
    local edit = pop.rows.excludeSpell1.edit
    assert(not exclude:IsShown() and requireButton:IsShown(), "one blank input at a time in each group")
    Fire(edit, "OnEscapePressed")
    assert(not pop.draft and not edit.row:IsShown() and world.Writes() == writes)
    assert(Page.SetSpellField("b2", "excludeSpell3", 122))
    assert(pop.rows.excludeSpell3:IsShown() and not pop.rows.excludeSpell1:IsShown() and exclude.nextKey == "excludeSpell1")
    Fire(exclude, "OnClick")
    Type(edit, "Fireball")
    Fire(edit, "OnEnterPressed")
    assert(Page.SpellField("b2", "excludeSpell3") == 122 and Page.SpellField("b2", "excludeSpell1") == 133)
    Fire(pop.rows.excludeSpell3.reset, "OnClick")
    assert(not pop.rows.excludeSpell3:IsShown() and Page.SpellField("b2", "excludeSpell1") == 133)
    assert(world.Writes() == writes + 3, "navigating the editor must not add history")
    Fire(pop.spec, "OnClick")
    assert(pop.rows.excludeSpell1.label.text == "Shared" and not pop.rows.excludeSpell1.reset:IsShown())
    Type(edit, "Frost Nova")
    Fire(edit, "OnEnterPressed")
    assert(Page.SpellField("b2", "excludeSpell1") == 122 and Page.SpellOverrides().e.b2.excludeSpell1 == 133)
    Fire(pop.rows.excludeSpell1.reset, "OnClick")
    assert(Page.SpellField("b2", "excludeSpell1") == 133, "clearing a spec override must restore the shared rule")
    Fire(pop.all, "OnClick")
    Fire(pop.rows.timeText.off, "OnClick")
    Fire(pop.spec, "OnClick")
    assert(pop.rows.timeText.off.active and not pop.rows.timeText.reset:IsShown())
    Fire(pop.rows.timeText.on, "OnClick")
    assert(Page.SpellField("b2", "timeText") == 2 and Page.SpellOverrides().e.b2.timeText == 3)
    Fire(pop.rows.timeText.reset, "OnClick")
    assert(pop.rows.timeText.off.active and Page.SpellField("b2", "timeText") == 3)
end
-- The reset question clears only the choices it asked about.
function tests.RESET()
    local P, answer = world.P, nil
    local confirm = P.Confirm
    P.Confirm = function(_, _, accept) answer = accept end
    local pop = Fresh()
    assert(Page.SetSpellField(key, "readyAlpha", 41))
    Fire(pop.spec, "OnClick")
    assert(Page.SetSpellField(key, "readyAlpha", 79))
    Fire(pop.reset, "OnClick")
    Fire(pop.all, "OnClick")
    answer()
    assert(Page.SpellField(key, "readyAlpha") == 41, "RESET: a question about This spec cleared the choice for All specs")
    Fire(pop.spec, "OnClick")
    assert(Page.SpellField(key, "readyAlpha") == 79, "RESET: a refused reset still changed This spec")
    Fire(pop.reset, "OnClick")
    local target = Page.targetSpec
    Page.targetSpec = 63
    assert(Page.SetSpellField(key, "readyAlpha", 55))
    answer()
    assert(Page.SpellField(key, "readyAlpha") == 55, "RESET: the question cleared another specialization's choice")
    Page.targetSpec = target
    Fire(pop.reset, "OnClick")
    answer()
    assert(Page.SpellField(key, "readyAlpha") == 41, "RESET: accepting must clear This spec only")
    P.Confirm = confirm
end
-- Exercise the tall editor list rather than the compact icon grid. A white
-- accent must not turn the entire row behind the two light captions white.
function tests.SKIN()
    local T, M = world.P.T, world.P.M
    local oldColors, makePanel, check, paint = T.colors, M.CreateMenuPopupPanel, T.MenuCheck, T.PaintMenuCheck
    local colors = { accent = { 1, 1, 1 }, pillActive = { 1, 1, 1, .96 },
        pillBase = { .10, .12, .14, .5 }, pillHover = { .18, .19, .20, .8 } }
    T.colors = setmetatable(colors, { __index = oldColors })
    T.MenuCheck = function(parent) return world.Widget("Frame", parent) end
    T.PaintMenuCheck = function() end
    local options
    M.CreateMenuPopupPanel = function(parent, opts)
        options = opts
        return makePanel(parent, opts)
    end
    Page.selected, Page.spellSpecScope = "ess", false
    local list = Page.CreateTileGrid(nil, world.Grid.host, 0, 0, 360, true)
    local shortName = Page.ShortName
    Page.ShortName = Page.BarName
    list:PaintTiles({ tile }, "ess")
    Page.ShortName = shortName
    local row = assert(list.tiles[1])
    Fire(row, "OnEnter")
    assert(row.edge.color[1] == colors.pillHover[1], "the list keeps light labels even when active buttons use dark ink")
    Fire(row, "OnClick", "LeftButton")
    Fire(row, "OnLeave")
    local pop = assert(Page.popover)
    assert(pop:IsShown() and pop.anchor == row and pop.key == key)
    assert(options and options.solid, "the host must own the opaque popup surface")
    local function NoOverlay(frame)
        for _, child in ipairs(frame.children or {}) do
            assert(child.kind ~= "Texture" or not child.color, "a flat color obscures the menu skin")
        end
    end
    NoOverlay(pop)
    NoOverlay(pop.all)
    NoOverlay(pop.spec)
    local toggle = pop.rows.timeText
    NoOverlay(toggle.on)
    NoOverlay(toggle.off)
    assert(pop.all.active and not pop.spec.active and toggle.on.active ~= toggle.off.active)
    assert(row.edge.color[1] == colors.pillHover[1] and row.edge.color[4] == colors.pillHover[4])
    assert(row.stripe:IsShown() and row.stripe:GetWidth() < 5 and row.stripe.color[1] == 1)
    pop:Hide()
    assert(row.edge.color[1] == colors.pillBase[1] and not row.stripe:IsShown())
    list.host:Hide()
    T.colors, M.CreateMenuPopupPanel, T.MenuCheck, T.PaintMenuCheck = oldColors, makePanel, check, paint
end
local order = { "SKIN", "RESET", "SPLIT", "TABS", "RESOURCES", "SECTIONS", "F01_bool", "F01_choice", "POTION", "RACIAL", "RENAME", "TIMER", "F01_step", "F01_sound", "F01_color", "F03", "U04", "U04_entries",
    "U10", "U11", "U17", "SPEECH" }
for _, name in ipairs(order) do
    if not mode or mode == name then tests[name](); print("PASS popover " .. name) end
end
