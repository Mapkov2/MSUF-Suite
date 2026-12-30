-- "Share this place" in the menu: the popover's row adds, removes and joins
-- buffs that take turns on one place, stores them per scope with one Undo
-- step, and the Spells list and the live icons name them. Reuses the options
-- contract's Menu2 world up to its popover checks. The runtime's rule itself:
-- suite_cdm_shared_place_contract.lua.
local root = assert(arg[1]):gsub("\\", "/")
local file = assert(io.open(root .. "/tools/tests/suite_cooldown_manager_options_contract.lua", "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
local stop = assert(source:find("------------------------------------------------------------------ per-spell popover", 1, true))
source = source:sub(1, stop - 1) .. [[
return { Page = Page, P = P, CDM = CDM, S = S, M = M, Config = Config, Fire = Fire, Grid = grid, Secret = Secret,
    Dropdown = function() return lastDropdown end, Combat = function(on) combat = on end, Writes = function() return historyWrites end }
]]
local world = assert(loadstring(source, "@shared-place-world"))()
local Page, P, CDM, S, Fire = world.Page, world.P, world.CDM, world.S, world.Fire
local config = world.Config()

-- The runtime's rule in short: the first owner in bar order wins.
local reads, generation, refusals, away = 0, 0, {}, {}
S.CooldownManagerGeneration = function() return generation end
S.CooldownManagerPlaces = function(slot, choices)
    reads = reads + 1
    local hosts, kinds, on = {}, {}, {}
    for _, entry in ipairs(S.CooldownManagerBarEntries(slot)) do on[entry.key] = entry.family == CDM.FAMILY.AURA end
    for _, entry in ipairs(S.CooldownManagerBarEntries(slot)) do
        local key = entry.key
        if on[key] and not refusals[key] then kinds[key] = key == "d589" and "target-" or "player+" end
        for mate in (on[key] and not hosts[key] and (choices[key] or {}).share or ""):gmatch("%S+") do
            if on[mate] and not hosts[mate] then hosts[key], hosts[mate] = key, key end
        end
    end
    return hosts, kinds, refusals, away
end
local spec = Page.Spec()
config.listsData = CDM.Codec.EncodeLists({ shared = {}, hidden = {}, specs = { [spec] = { buf = { "b10", "b11", "b20", "a1126", "a77", "a78", "d589" } } } })
config.spellsData = ""
Page.spellSpecScope = false
Page.selected = "buf"

local function Stored(key) return (CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), spec)[key] or {}).share end
local anchor = assert(world.Grid:Tile("b1"))
local function Open(key, slot)
    if Page.popover and Page.popover:IsShown() then Page.popover:Hide() end
    Page.selected = slot or "buf"
    generation = generation + 1
    assert(Page.TogglePopover({ key = key, family = key == "b1" and 1 or 2, name = key, texture = 1 }, anchor))
    return Page.popover.rows.share
end
local function Place(row)
    local keys = {}
    for _, tile in ipairs(row.tiles) do if tile:IsShown() then keys[#keys + 1] = tile.key end end
    return table.concat(keys, " ")
end
-- What the + menu offers, and what it only explains: "header: keys" per reason.
local function Items(row)
    Fire(row.add, "OnClick")
    local menu, keys, grey = world.Dropdown(), {}, {}
    for _, item in ipairs(menu.values) do
        if item.header then grey[#grey + 1] = item.text .. ":"
        elseif item.disabled then
            assert(#grey > 0 and item.tooltip and item.tooltip ~= "", "a grey buff has no reason")
            grey[#grey + 1] = item.value
        else
            assert(#grey == 0, "a buff that fits is below the ones that do not")
            keys[#keys + 1] = item.value
        end
    end
    return menu, table.concat(keys, " "), table.concat(grey, " ")
end

-- The row belongs to buffs, first under Quick settings.
local row = Open("b1", "ess")
assert(not (row and row:IsShown()), "a cooldown cannot share its place")
row = Open("b10")
assert(row and row:IsShown() and Place(row) == "b10" and row.add:IsShown(), "a buff alone on its place")
assert(row.field.section.label == "Quick settings" and row.field.section.fields[1] == row.field, "the row comes first")
assert(row.note:GetText() == "Buffs share this spot, with the one that expires first shown while several are active." and row.noteHeight > 0, "the row explains itself")
assert(not Page.popover.rows.shareMaster, "a lone buff offers a master")
assert(not row.gold:IsShown() and not Page.popover.rows.shareStyle, "a place of one buff offers a style source")
-- A debuff between buffs on you: the row stays, and + says why nobody fits.
local lone = Open("d589")
assert(lone and lone:IsShown() and lone.add:IsShown(), "the row hides instead of saying why")
local _, fits, grey = Items(lone)
assert(fits == "" and grey == "Can't share: buff on you: b10 b11 b20 a1126 a77 a78", grey)

-- + lists the other buffs of the bar that fit; picking adds one Undo step.
row = Open("b10")
local menu, offered, refused = Items(row)
assert(offered == "b11 b20 a1126 a77 a78", "the menu offers the bar's other buffs: " .. offered)
assert(refused == "Can't share: debuff on your target: d589", "the menu hides why a debuff is missing: " .. refused)
refusals = { b11 = "group", b20 = "both", a77 = "timer", a78 = "sound", a1126 = "none" }
row = Open("b10")
menu, offered, refused = Items(row)
assert(offered == "" and refused == "Can't share: group buff: b11 Can't share: on you and your target: b20 "
    .. "Can't share: own timer: a77 Can't share: sound needs its own place: a78 Can't share: debuff on your target: d589", refused)
refusals = {}
row = Open("b10")
menu = Items(row)
local writes = world.Writes()
menu.onSelect("b11")
assert(Stored("b10") == "b11" and world.Writes() == writes + 1, "one pick, one Undo step")
assert(Place(row) == "b10 b11", "the row shows both buffs")
-- A slider tick repaints the popover without asking the runtime again.
reads = 0
Page.PaintPopover()
Page.PaintPopover()
assert(reads == 0, "an unchanged popover read the bar again")
-- The follower's popover shows the same place; its + adds to the owner.
row = Open("b11")
assert(Place(row) == "b10 b11", "the follower shows the place it is on")
menu = Items(row)
menu.onSelect("b20")
assert(Stored("b10") == "b11 b20" and not Stored("b11"), "a follower's + adds to the place's owner")
-- A buff that owns a place joins with everyone on it.
row = Open("a1126")
menu = Items(row)
menu.onSelect("a77")
row = Open("b10")
menu, offered = Items(row)
writes = world.Writes()
menu.onSelect("a1126")
assert(Stored("b10") == "b11 b20 a1126 a77" and not Stored("a1126") and world.Writes() == writes + 1, "two places become one")
-- A buff from another place changes over alone: one Undo step for both places.
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11 b20" } }, specs = {} })
row = Open("a1126")
menu = Items(row)
writes = world.Writes()
menu.onSelect("b11")
assert(Stored("a1126") == "b11" and Stored("b10") == "b20" and world.Writes() == writes + 1, "a buff sits on two places")
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11 b20 a1126 a77" } }, specs = {} })
row = Open("b10")
-- What the menu shows after a change is what was asked for: no older choice takes a buff back.
local function Scoped(shared, own) config.spellsData = CDM.Codec.EncodeSpells({ e = shared, s = { [spec] = own } }) end
Scoped({ b10 = { share = "b11" } }, { b20 = { share = "b11" } })
Page.spellSpecScope = true
row = Open("a1126")
menu = Items(row)
writes = world.Writes()
menu.onSelect("b10")
assert(Place(row) == "a1126 b10 b11" and world.Writes() == writes + 1, "a merged place lost a buff: " .. Place(row))
Page.spellSpecScope = false
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11" }, b11 = { share = "b20 a999" } } })
row = Open("a1126")
menu = Items(row)
menu.onSelect("b10")
assert(Place(row) == "a1126 b10 b11" and Stored("a1126") == "b10 b11 a999", "an old choice woke up in a merge: " .. Place(row))
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11" }, b11 = { share = "b20 a999" } } })
row = Open("b10")
Fire(row.tiles[2], "OnClick")
row = Open("b11")
assert(Place(row) == "b11" and Stored("b11") == "a999", "a buff with its own place took another one along: " .. Place(row))
-- The popover of a follower says whose look the place has.
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11" } } })
row = Open("b11")
local owner = "Arcane Intellect"
local style = assert(Page.popover.rows.shareStyle, "missing style selector")
local look = style.look
assert(row.gold:IsShown() and style:IsShown() and look.text:GetText():find(owner, 1, true) and row.note:GetText() == "", look.text:GetText())
assert(look.edit:IsShown() and look.own:IsShown() and style.noteHeight == look:GetHeight(), "no way out of another one's place")
-- Only what still works there: sounds, action-bar glows and talents; nothing under Display.
local pop, tabs = Page.popover, Page.popover.tabs
local function On(key) return pop.rows[key] ~= nil and pop.rows[key]:IsShown() end
assert(On("share") and On("sound") and On("lossSound") and On("actionGlowSpell"), "a setting that works on the place is gone")
for _, key in ipairs({ "timeText", "auraGlow", "swipe", "stackText", "threshold", "auraUnit", "glowStyle", "glowColor", "stackGlow", "missingGlow" }) do
    assert(not On(key), key .. " has no effect on another one's place")
end
assert(not tabs.display:IsEnabled() and pop.pages.glow:IsShown() and not pop.pages.display:IsShown(), "an empty Display tab opened")
do
    local function Pick()
        Fire(style.choice, "OnClick")
        return world.Dropdown()
    end
    local function Source()
        return (CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), spec).b10 or {}).shareStyle
    end
    local master = assert(pop.rows.shareMaster, "missing master selector")
    local function Priority()
        Fire(master.choice, "OnClick")
        return world.Dropdown()
    end
    local function SavedMaster()
        return (CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), spec).b10 or {}).shareMaster
    end
    local priority = Priority()
    assert(master:IsShown() and master.field.label == "Master buff" and priority.current == "" and #priority.values == 3)
    assert(priority.values[1].text == "Expires first" and priority.values[2].value == "b10" and priority.values[3].value == "b11")
    world.Combat(true)
    priority.onSelect("b10")
    world.Combat(false)
    assert(not SavedMaster(), "the master changed in combat")
    Priority().onSelect("b10")
    assert(SavedMaster() == "b10" and Priority().current == "b10" and not Source(), "a follower did not update its owner's priority")
    for _, key in ipairs({ "auraGlow", "glowStyle", "glowColor", "timeText", "stackText", "swipe", "stackGlow", "activeBorder" }) do
        assert(On(key), key .. " unavailable for the second buff")
    end
    assert(not On("auraUnit") and not On("missingGlow") and tabs.display:IsEnabled())
    assert(not style.choice:IsShown() and look.edit:IsShown() and look.own:IsShown(), "a pair still offers a static style")
    assert(Page.SetSpellField("b11", "glowColor", "44aaff"))
    assert(Page.SetSpellField("b11", "auraGlow", true))
    row = Open("b10")
    assert(On("auraGlow") and On("glowColor") and On("timeText") and Page.SetSpellField("b10", "auraGlow", false))
    assert(Page.SetSpellField("b10", "glowColor", "cc3300"))
    local saved = CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), spec)
    assert(saved.b11.auraGlow == true and saved.b10.auraGlow == false, "active glow switches overwrote each other")
    assert(saved.b11.glowColor == "44aaff" and saved.b10.glowColor == "cc3300", "the two styles collided")
    assert(row.note:GetText():find(owner, 1, true) and not row.note:GetText():find("expires first", 1, true), "old expiry hint")
    Priority().onSelect("b11")
    assert(SavedMaster() == "b11" and not Source() and not style.choice:IsShown(), "master changed the stored style")
    Fire(look.edit, "OnClick")
    assert(pop.key == "b11" and On("glowStyle"), "cannot edit the other buff from the owner's row")
    row = Open("b10")
    Fire(pop.spec, "OnClick")
    Priority().onSelect("")
    assert(SavedMaster() == "" and Priority().current == "", "explicit expiry order lost to shared priority")
    Fire(master.reset, "OnClick")
    assert(SavedMaster() == "b11" and Stored("b10") == "b11", "master reset changed membership")
    Fire(pop.all, "OnClick")
    away.b11 = true
    Open("b10")
    assert(Priority().current == "" and Priority().values[3].disabled and SavedMaster() == "b11", "temporary talent change lost priority")
    away.b11 = nil
    row = Open("b11")
    assert(Priority().current == "b11")
    Priority().onSelect("")
    assert(style.choice:IsShown() and not On("timeText"), "clearing priority did not restore the shared style")
    local picker, before = Pick(), world.Writes()
    assert(style.field.label == "Use style from" and picker.current == "b10" and #picker.values == 2)
    assert(picker.values[1].value == "b10" and picker.values[2].value == "b11" and picker.values[2].icon == 111)
    world.Combat(true)
    picker.onSelect("b11")
    world.Combat(false)
    assert(not Source() and before == world.Writes(), "style changed in combat")
    Pick().onSelect("b11")
    assert(Source() == "b11" and Stored("b10") == "b11" and world.Writes() == before + 1, "wrong place or history")
    assert(Pick().current == "b11" and look.text:GetText():find("Ice Barrier", 1, true) and On("auraGlow") and On("timeText"))
    assert(not On("missingGlow") and not On("auraUnit") and not look.edit:IsShown() and look.own:IsShown())
    row = Open("b10")
    assert(not On("auraGlow") and not On("timeText") and On("missingGlow") and look.edit:IsShown() and not look.own:IsShown())
    away.b11 = true
    Open("b10")
    local fallback = Pick()
    assert(fallback.current == "b10" and fallback.values[2].disabled and On("auraGlow"), "an unavailable style source is still selected")
    away.b11 = nil
    Open("b10")
    assert(Pick().current == "b11" and Source() == "b11", "a temporary talent change erased the selection")
    Fire(look.edit, "OnClick")
    assert(pop.key == "b11", "Edit opened the place owner instead of the selected style")
    Fire(pop.spec, "OnClick")
    Pick().onSelect("b10")
    assert(Source() == "" and not On("auraGlow") and not On("timeText"), "per-spec owner lost to inherited style")
    Fire(style.reset, "OnClick")
    assert(Source() == "b11" and Stored("b10") == "b11", "style reset changed membership")
    Fire(pop.all, "OnClick")
    row = Open("b10")
    local stale = Pick()
    Priority().onSelect("b10")
    assert(Source() == "b11" and not style.choice:IsShown() and On("timeText"), "the saved common style still hides A's controls")
    stale.onSelect("b10")
    assert(Source() == "b11", "an old style dropdown changed a priority pair")
    local oldPriority = Priority()
    Fire(row.tiles[2], "OnClick")
    assert(not Source() and not On("shareStyle") and On("auraGlow"), "removed source still controls the style")
    oldPriority.onSelect("b11")
    assert(not SavedMaster() and not On("shareMaster"), "a removed master still controls the place")
    stale.onSelect("b11")
    assert(not Source(), "a stale dropdown restored a removed source")
end
-- The master can show its countdown even when another buff supplies the
-- shared style. Changing the countdown must not change the glow or priority.
local function MasterCountdown(members, masterKey)
    local source = masterKey == "b11" and "b10" or "b11"
    local choices = {
        b10 = { share = members, shareMaster = masterKey, shareStyle = source, auraGlow = false },
        b11 = { auraGlow = true },
    }
    choices[source].timeText = 3
    config.spellsData = CDM.Codec.EncodeSpells({ e = choices })
    Open(masterKey)
    local timer = assert(pop.rows.timeText)
    assert(On("timeText") and timer.parent == pop.pages.quick and timer.on:IsEnabled(),
        "Show countdown is missing from the master's quick settings")
    if members == "b11" then
        local glow = masterKey == "b10" and "off" or "on"
        assert(On("auraGlow") and pop.rows.auraGlow[glow].active, "the master lost its own glow")
    else
        assert(timer.off.active, "the master's reset value must reflect the shared countdown")
    end
    Fire(timer.on, "OnClick")
    Open(masterKey)
    local saved = CDM.EffectiveSpells(CDM.Codec.DecodeSpells(config.spellsData), spec)
    assert(timer.on.active and saved[masterKey].timeText == 2 and saved[source].timeText == 3)
    assert(saved.b10.auraGlow == false and saved.b11.auraGlow and saved.b10.shareMaster == masterKey)
    Fire(timer.off, "OnClick")
    assert(Page.SpellField(masterKey, "timeText") == 3 and timer.off.active)
    Fire(timer.reset, "OnClick")
    assert(not Page.SpellField(masterKey, "timeText") and Page.SpellField(source, "timeText") == 3)
    if members ~= "b11" then assert(timer.off.active, "reset did not return to the shared look") end
end
MasterCountdown("b11", "b10")
MasterCountdown("b11", "b11")
MasterCountdown("b11 a1126", "b10")
MasterCountdown("b11 a1126", "b11")
MasterCountdown("b11 a1126", "a1126")
-- An action-bar glow of its own keeps its style, color and stacks.
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11" }, b11 = { actionGlowSpell = 1459 } } })
Open("b11")
assert(On("glowStyle") and On("glowColor") and On("stackGlow") and not On("auraGlow") and not On("threshold"),
    "the action-bar glow lost its look")
-- So does its countdown there, also when the bar itself shows none; a hidden glow has no look.
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11" }, b11 = { actionGlowSpell = 1459, timeText = 3,
    actionAuraDisplay = CDM.ACTION_AURA.FULL, actionAuraGlow = CDM.ACTION_AURA_GLOW.HIDE } } })
Open("b11")
assert(On("threshold") and On("tenthsSeconds") and pop.rows.threshold.value:IsEnabled() and tabs.display:IsEnabled()
    and not On("glowStyle") and not On("stackGlow") and not On("timeText"), "the action-bar countdown lost its settings")
away.b10 = true
Open("b11")
assert(not pop.placeOwner and On("timeText") and pop.rows.threshold.value:IsEnabled() and pop.rows.tenthsSeconds.value:IsEnabled(),
    "a buff on its own place lost the action-bar countdown's settings")
away.b10 = nil
-- An owner that is off (not learned, its talent conditions) gives everyone their own place: the
-- settings work, and the row says so.
away.b10 = true
row = Open("b11")
assert(On("timeText") and On("swipe") and tabs.display:IsEnabled() and style:IsShown() and not style.choice:IsEnabled()
    and look.text:GetText() == owner .. " is off with your current talents. Until it is back, each buff has its own place and look.",
    "an owner that is off hid settings that work: " .. tostring(look.text:GetText()))
assert(not Page.PlaceOwner("b11"), "the Spells page still names the owner's glow")
away.b10 = nil
-- Edit goes to the owner, Own place again takes the buff off the place.
row = Open("b11")
Fire(look.edit, "OnClick")
assert(pop:IsShown() and pop.key == "b10" and not Page.pendingSpellEntry, "Edit did not open the owner: " .. tostring(pop.key))
row = pop.rows.share
assert(style:IsShown() and look.text:GetText():find(owner, 1, true)
    and not look.edit:IsShown() and not look.own:IsShown() and row.note:GetText() ~= "", "the owner does not say that its look counts")
assert(On("timeText") and On("swipe") and On("glowStyle") and tabs.display:IsEnabled() and pop.pages.display:IsShown(), "the owner lost settings")
row = Open("b11")
writes = world.Writes()
Fire(look.own, "OnClick")
assert(Stored("b10") == nil and Place(row) == "b11" and world.Writes() == writes + 1, "Own place again left the buff there")
assert(On("timeText") and On("swipe") and tabs.display:IsEnabled() and not style:IsShown(), "its settings did not come back")
-- Followers that are not on this bar now (another specialization's) stay stored, and they count.
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11 a999" }, a77 = { share = "a998" } }, specs = {} })
row = Open("b10")
menu = Items(row)
menu.onSelect("a77")
assert(Stored("b10") == "b11 a999 a77 a998" and not Stored("a77"), "an edit dropped buffs that are not on this bar: " .. tostring(Stored("b10")))
menu = Items(row)
menu.onSelect("b20")
assert(Stored("b10") == "b11 a999 a77 a998", "a full place took another buff")
Fire(row.tiles[2], "OnClick")
assert(Stored("b10") == "a999 a77 a998", "a removal dropped buffs that are not on this bar")
config.spellsData = CDM.Codec.EncodeSpells({ e = { b10 = { share = "b11 b20 a1126 a77" } }, specs = {} })
row = Open("b10")
-- Five buffs per place are the limit.
assert(not row.add:IsShown(), "a full place still offers +")
-- A click on a small icon gives that buff its own place back; the owner's does nothing.
writes = world.Writes()
Fire(row.tiles[1], "OnClick")
assert(world.Writes() == writes, "a click on the owner changed the place")
Fire(row.tiles[4], "OnClick")
assert(Stored("b10") == "b11 b20 a77" and Place(row) == "b10 b11 b20 a77", "the buff did not get its place back")

-- One specialization: nobody shares there while the shared choice stays.
Fire(Page.popover.spec, "OnClick")
for _ = 1, 3 do Fire(row.tiles[2], "OnClick") end
assert(Stored("b10") == "" and Place(row) == "b10", "a specialization cannot turn a shared place off")
assert(CDM.Codec.DecodeSpells(config.spellsData).e.b10.share == "b11 b20 a77", "a specialization's choice changed every specialization")
Fire(row.reset, "OnClick")
assert(Stored("b10") == "b11 b20 a77", "Reset did not bring the shared choice back")
Fire(Page.popover.all, "OnClick")
for _ = 1, 3 do Fire(row.tiles[2], "OnClick") end
assert(Stored("b10") == nil, "an emptied place left a choice behind")

-- Combat refuses the change.
menu = Items(row)
world.Combat(true)
menu.onSelect("b11")
assert(Stored("b10") == nil, "combat did not refuse the change")
world.Combat(false)

-- The words of the Spells list and the live icons, and the small icon.
assert(Page.PlaceText({ guests = "Ice Barrier" }) == "Shares its place with Ice Barrier"
    and Page.PlaceText({ placeOf = "Arcane Intellect" }) == "On the place of Arcane Intellect" and not Page.PlaceText({}), "place words")
local tile = anchor
Page.PaintPlaceBadge(tile, 111, tile.icon)
assert(tile.placeBadge.icon:IsShown() and tile.placeBadge.texture == 111, "the shared place has no small icon")
Page.PaintPlaceBadge(tile, nil, tile.icon)
assert(not tile.placeBadge.icon:IsShown() and not tile.placeBadge.edge:IsShown(), "the small icon stayed on a place of its own")
Page.popover:Hide()

-- Reuse one hit and texture across changes of orientation, side and bar type.
local hit = CreateFrame("Frame")
hit.liveTile, hit.markOn, hit.ruleOn = { guestTexture = 111 }, false, false
local ui = { slot = "bar", kind = CDM.KIND.AURA_BAR, hits = { hit }, hitCount = 1 }
local function Badge(w, h, size, point, x, y)
    hit:SetSize(w, h)
    Page.PaintPreviewMarks(ui)
    local edge = hit.placeBadge.edge
    local from, region, to, dx, dy = edge:GetPoint()
    if not size then return assert(not edge:IsShown(), "badge with hidden dimensions") end
    assert(edge:IsShown() and edge:GetWidth() == size and edge:GetHeight() == size, "badge exceeds icon size")
    assert(from == "BOTTOMRIGHT" and region == hit and to == point and dx == x and dy == y, "badge missed " .. point)
end
config.bar_barIcon, config.bar_fillAxis, config.bar_barIconSide = true, 1, CDM.BAR_ICON_SIDE.LEFT
Badge(220, 20, 10, "BOTTOMLEFT", 20, 0)
config.bar_fillAxis = 3
Badge(20, 220, 10, "TOPLEFT", 20, -20)
config.bar_barIconSide = CDM.BAR_ICON_SIDE.RIGHT
Badge(20, 220, 10, "BOTTOMRIGHT", 0, 0)
config.bar_fillAxis = 1
Badge(220, 20, 10, "BOTTOMRIGHT", 0, 0)
-- Even a temporarily shorter hit must contain its badge on either axis.
for _, dock in ipairs({ false, true }) do
    ui.slot, Page.selected = "bar", "bar"
    if dock then ui.slot = nil end
    for axis = 1, 4 do
        config.bar_fillAxis, config.bar_barIconSide = axis, CDM.BAR_ICON_SIDE.LEFT
        if axis <= 2 then
            Badge(10, 40, 10, "BOTTOMLEFT", 10, 0)
            Badge(10, 32, 10, "BOTTOMLEFT", 10, 0)
            config.bar_barIconSide = CDM.BAR_ICON_SIDE.RIGHT
            Badge(10, 32, 10, "BOTTOMRIGHT", 0, 0)
        else
            Badge(40, 10, 10, "TOPLEFT", 10, -10)
            Badge(32, 10, 10, "TOPLEFT", 10, -10)
            config.bar_barIconSide = CDM.BAR_ICON_SIDE.RIGHT
            Badge(32, 10, 10, "BOTTOMRIGHT", 0, 0)
        end
    end
end
config.bar_fillAxis = 1
config.bar_barIconSide, config.bar_barIcon = CDM.BAR_ICON_SIDE.LEFT, false
Badge(220, 8, 8, "BOTTOMRIGHT", 0, 0)
ui.slot, ui.kind, Page.selected = nil, CDM.KIND.AURA_ICON, "buf"
Badge(60, 24, 10, "BOTTOMRIGHT", 0, 0)
Badge(30, 27, 12, "BOTTOMRIGHT", 0, 0)
hit.liveTile.guestTexture = world.Secret()
Page.PaintPreviewMarks(ui)
assert(not hit.placeBadge.edge:IsShown())
hit.liveTile.guestTexture = 111
Badge(world.Secret(), 27)
Badge(30, world.Secret())
Badge(30, 27, 12, "BOTTOMRIGHT", 0, 0)
print("suite_cdm_shared_place_options_contract: ok")
