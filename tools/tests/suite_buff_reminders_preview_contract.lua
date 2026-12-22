-- Real compiler, painter and controller; record C sinks only after the
-- existing runtime budget tests have finished, so their budgets stay intact.
local root = assert(arg[1])
local originalLoad, private = loadfile
local mutations = {
    buffer = { "Entries.lua", "building = previewBuffer or", "building = nil or" },
    effects = { "Preview.lua", "R.AlertTransition(state, button, entry, entry ~= nil)", "-- missing runtime effects" },
    count = { "Preview.lua", "R.StyleCount(button, config)", "-- missing runtime typography" },
    geometry = { "Preview.lua", "button:SetSize(config.size, config.size)", "button:SetSize(38, 38)" },
    cached = { "Preview.lua", "if not classSample and (dirty or changed or not state.list.entries) then", "if true then" },
}
loadfile = function(path)
    local chunk = assert(originalLoad(path))
    local mutation = mutations[arg[2]]
    if mutation and path:find("MSUF_Suite_BuffReminders/" .. mutation[1], 1, true) then
        local file = assert(io.open(path, "rb"))
        local source = file:read("*a")
        file:close()
        local first, last = assert(source:find(mutation[2], 1, true))
        chunk = assert(loadstring(source:sub(1, first - 1) .. mutation[3] .. source:sub(last + 1), "@" .. path))
    end
    return function(addon, namespace)
        if path:find("MSUF_Suite_BuffReminders/Preview.lua", 1, true) then private = namespace end
        return chunk(addon, namespace)
    end
end
local runtime = assert(originalLoad(root .. "/tools/tests/suite_buff_reminders_contract.lua"))()
loadfile = originalLoad
local NS, S, R = private.NS, private.Suite, private.BuffReminders
NS.Client.isForever = arg[2] == "Forever"
NS.Client.ForeverBuild = function() return nil end
NS.Client.modernEquipment = not NS.Client.isForever
local function Wrap(frame)
    function frame:SetSize(w, h) self.width, self.height = w, h end
    function frame:ClearAllPoints() self.point = nil end
    function frame:SetPoint(point, relative, relativePoint, x, y)
        self.point, self.relativePoint, self.x, self.y = point, relativePoint, x, y
    end
    function frame:SetTexCoord(a, b, c, d) self.crop = { a, b, c, d } end
    function frame:SetColorTexture(r, g, b, a) self.tint = { r, g, b, a } end
    local texture, font = frame.CreateTexture, frame.CreateFontString
    function frame:CreateTexture(...) return Wrap(texture(self, ...)) end
    function frame:CreateFontString(...) return Wrap(font(self, ...)) end
    return frame
end
local nativeFrame = CreateFrame
local secureWrites, sounds = 0, 0
CreateFrame = function(kind, name, parent, template)
    local frame = Wrap(nativeFrame(kind))
    frame.parent, frame.template = parent, template
    local attribute = frame.SetAttribute
    function frame:SetAttribute(...)
        secureWrites = secureWrites + 1
        return attribute(self, ...)
    end
    return frame
end
PlaySound = function() sounds = sounds + 1 end
local config = {}
for key, value in pairs(NS.Defaults.suite.modules.buffReminders) do config[key] = value end
config.spellIDs, config.items = "777", "123:888"
config.mainHandItem, config.offHandItem = "456", ""
config.classBuff, config.groupBuff, config.otherClassBuffs = true, true, false
config.autoFlask, config.autoFood, config.autoRune, config.autoWeapon = false, false, false, false
config.autoRoguePoisons, config.mapPotion = false, false
config.foreverRaidFlask, config.foreverRaidElixirs = false, false
config.size, config.spacing, config.columns = 72, 12, 2
config.countFont, config.countSize, config.countPosition, config.countX, config.countY = "Custom", 17, 5, 9, -4
config.reminderGlow, config.class_glow, config.personal_glow, config.consumable_glow = 3, 4, 2, 3
config.borderColor, config.class_glowColor, config.consumable_glowColor = "123456", "abcdef", "fedcba"
local module = testModule
module.config, module.view.host = config, nil
S.editMode = true
module:Enable()
local live, entries = module.view, module.list.entries
assert(#entries == 4, "fixture must include class, spell, item and weapon reminders")
local liveFirst, writes = entries[1], secureWrites
local stage, opened = CreateFrame("Frame"), 0
local function Open() opened = opened + 1 end
local w, h, count = S.BuffRemindersDrawPreview(stage, config, true, Open)
local state = stage.buffReminderPreview
assert(count == #entries and w == live.host.width and h == live.host.height,
    "preview changed the runtime row geometry")
assert(state.list.entries == state.menuPreview.buffer.list, "preview ignored its isolated entry buffer")
assert(state.list.entries ~= entries and state.list.entries[1] ~= liveFirst,
    "preview borrowed the active entry buffer")
assert(R.SameEntries(entries, state.list.entries), "preview selection differs from runtime")
for i, button in ipairs(state.view.buttons) do
    local actual = live.buttons[i]
    assert(button.template == nil and button.parent == stage and not next(button.attributes), "preview created a secure action")
    assert(button.width == actual.width and button.height == actual.height, "preview ignored configured icon size")
    assert(button.x == actual.x and button.y == actual.y, "preview ignored runtime spacing or columns")
    assert(button.icon.texture == actual.icon.texture and button.icon.desaturated == actual.icon.desaturated,
        "preview icon identity differs from runtime")
    assert(table.concat(button.icon.crop, ",") == table.concat(actual.icon.crop, ","), "preview crop differs from runtime")
    assert(button.count.fontPath == actual.count.fontPath and button.count.fontSize == actual.count.fontSize
        and button.count.fontFlags == actual.count.fontFlags and button.count.point == actual.count.point
        and button.count.x == actual.count.x and button.count.y == actual.count.y, "preview ignored runtime count typography")
    assert(button.count.text == actual.count.text, "preview count differs from Edit Mode samples")
    assert(button.alertColor == actual.alertColor and button.alertPulsing == actual.alertPulsing,
        "preview ignored runtime category border effects")
end
assert(state.view.buttons[1].alertPulse.playing and not state.view.buttons[2].alertPulsing,
    "preview did not apply independent category effects")
state.view.buttons[1].OnClick()
assert(opened == 1 and secureWrites == writes and sounds == 0, "preview changed runtime actions or played sound")
local compile, builds = R.BuildEntries, 0
R.BuildEntries = function(...) builds = builds + 1; return compile(...) end
do
    local draft, follow = {}, NS.ShapeArt.Follow
    for key, value in pairs(config) do draft[key] = value end
    local shape
    NS.ShapeArt.Follow = function(id, trial)
        if id == "buffReminders" then shape = trial end
        return follow(id)
    end
    local button = state.view.buttons[3]
    local old = button.count.point
    for _, choice in ipairs({ 2, 3 }) do
        draft.iconShape, draft.uiShape, draft.countPosition = 1, choice, choice
        S.BuffRemindersDrawPreview(stage, draft, false, Open)
        assert(shape == choice and button.count.point == NS.AnchorPoints[choice], "shape or count position ignored trial")
    end
    S.BuffRemindersDrawPreview(stage, config, false, Open)
    assert(button.count.point == old and secureWrites == writes and sounds == 0, "cancel leaked draft into runtime")
    NS.ShapeArt.Follow = follow
end
config.size, config.spacing, config.columns, config.countSize = 48, 3, 3, 21
S.BuffRemindersDrawPreview(stage, config, false, Open)
assert(builds == 0, "appearance refresh rebuilt the bag selection")
assert(stage.width == 150 and stage.height == 99 and state.view.buttons[4].y == -51,
    "appearance change did not repaint runtime geometry")
assert(state.view.buttons[3].count.fontSize == 21, "count size change did not repaint")
config.spellIDs = "777,778"
S.BuffRemindersDrawPreview(stage, config, false, Open)
assert(builds == 1 and #state.list.entries == 5, "selection change was not compiled")
assert(module.list.entries == entries and entries[1] == liveFirst and #entries == 4,
    "menu compilation overwrote the live entry buffer")
S.BuffRemindersDrawPreview(stage, config, true, Open)
assert(builds == 2, "native bag or spell event did not refresh the selection")
S.BuffRemindersReleasePreview(stage)
assert(not state.view.buttons[1].alertPulse.playing, "hidden menu kept pulsing")
S.BuffRemindersDrawPreview(stage, config, false, Open)
assert(state.view.buttons[1].alertPulse.playing, "reopened preview did not resume its pulse")
config.classBuff, config.groupBuff, config.spellIDs, config.items, config.mainHandItem = false, false, "", "", ""
local _, _, empty = S.BuffRemindersDrawPreview(stage, config, false, Open)
assert(empty == 0, "preview invented reminders for an empty configuration")
for _, button in ipairs(state.view.buttons) do assert(not button.shown and not button.alertPulsing, "removed preview stayed visible") end
assert(secureWrites == writes and sounds == 0, "menu repaint changed runtime actions or played sound")
-- Other-class samples never compile bags, edit a saved list, cast or play sounds.
local snapshot, liveEntries = {}, module.list.entries
for key, value in pairs(config) do snapshot[key] = value end
local classSample = { "WARRIOR", 1, 6673, 1719, 871, 132333 }
local priorBuilds = builds
local _, _, sampleCount = S.BuffRemindersDrawPreview(stage, config, false, Open, classSample)
assert(sampleCount == 3 and builds == priorBuilds, "class sample compiled the character's reminder selection")
assert(state.view.buttons[1].entry.id == 6673, "class sample did not use the selected class buff")
config.classReminders = true
S.BuffRemindersDrawPreview(stage, config, false, Open, classSample)
assert(state.view.buttons[4].entry.option == "classWarriorStance", "a reminder of the class sample does not name its switch")
config.classReminders = snapshot.classReminders
S.BuffRemindersDrawPreview(stage, config, false, Open, classSample)
assert(module.list.entries == liveEntries, "class sample replaced live reminder entries")
for key, value in pairs(config) do assert(snapshot[key] == value, "class sample changed saved reminders") end
S.BuffRemindersDrawPreview(stage, config, false, Open)
assert(#state.list.entries == 0 and not state.view.buttons[1].shown, "returning to character kept class samples")
assert(secureWrites == writes and sounds == 0, "class preview used runtime actions or sounds")
-- The active reminder and the character preview can wait for the same potion independently.
do
    local oldMap, oldSpell = C_Map, C_Item.GetItemSpell
    local load, cached = C_Item.RequestLoadItemDataByID, C_Item.IsItemDataCachedByID
    local map, potion, requests, loaded = 300, 124640, {}, {}
    C_Map = { GetBestMapForUnit = function() return map end }
    C_Item.GetItemSpell = function() end
    C_Item.IsItemDataCachedByID = function(id) return loaded[id] == true end
    C_Item.RequestLoadItemDataByID = function(id) requests[#requests + 1] = id end
    config.mapPotion, config.mapPotionMaps, config.mapPotionItem = true, "300", tostring(potion)
    config.foreverWellFed = false
    module:Refresh()
    module:Refresh()
    assert(#requests == 1 and requests[1] == potion, "live compiles did not share one potion request")
    S.BuffRemindersDrawPreview(stage, config, true, Open)
    S.BuffRemindersDrawPreview(stage, config, true, Open)
    assert(#requests == 2, "the preview did not own exactly one request")
    S.BuffRemindersReleasePreview(stage)
    module:Refresh()
    assert(#requests == 2, "closing the preview lost the live request")
    S.BuffRemindersDrawPreview(stage, config, true, Open)
    assert(#requests == 3, "a closed preview still waited for a reply")
    S.BuffRemindersDrawPreview(stage, config, false, Open, classSample)
    assert(not state.stock.pendingPotion, "a class sample kept waiting for a character potion")
    loaded[potion] = true
    module:Refresh()
    assert(not module.stock.pending and not module.stock.pendingPotion and #requests == 3,
        "a cached item without a use effect kept its request")
    loaded[potion] = nil
    module:Refresh()
    assert(#requests == 4, "returning to an abandoned potion did not request its data")
    local fire, events = runtime.fire, runtime.events
    map = 301
    fire("ZONE_CHANGED")
    assert(not events.ITEM_DATA_LOAD_RESULT and not module.stock.pendingPotion, "the map change kept the request")
    map = 300
    fire("ZONE_CHANGED")
    assert(#requests == 5 and events.ITEM_DATA_LOAD_RESULT, "no retry after missing the reply off the map")
    fire("PLAYER_REGEN_DISABLED")
    assert(not events.ITEM_DATA_LOAD_RESULT and not module.stock.pendingPotion, "combat kept the request")
    fire("PLAYER_REGEN_ENABLED")
    assert(#requests == 6 and events.ITEM_DATA_LOAD_RESULT, "no retry after missing the reply in combat")
    module:Disable()
    assert(not events.ITEM_DATA_LOAD_RESULT and not module.stock.pendingPotion, "disable kept the request")
    module:Enable()
    assert(#requests == 7 and events.ITEM_DATA_LOAD_RESULT, "no retry after missing the reply while disabled")
    local other, compiles, original = 124643, 0, module.Compile
    config.mapPotionItem = tostring(other)
    module:Refresh()
    assert(requests[#requests] == other, "the replacement potion was not requested")
    module.Compile = function(...)
        compiles = compiles + 1
        return original(...)
    end
    local after, queued = C_Timer.After, nil
    C_Timer.After = function(delay, tick)
        if delay == 0 then queued = tick else after(delay, tick) end
    end
    loaded[potion] = true
    fire("ITEM_DATA_LOAD_RESULT", potion, true)
    assert(not queued and compiles == 0 and module.stock.pendingPotion == other, "an old reply affected a different potion")
    -- A full compile may supersede a matching reply before the next frame.
    loaded[other], loaded[potion] = true, nil
    fire("ITEM_DATA_LOAD_RESULT", other, true)
    assert(not module.stock.pendingPotion and not events.ITEM_DATA_LOAD_RESULT, "a loaded potion kept the listener")
    config.mapPotionItem = tostring(potion)
    module:Refresh()
    compiles = 0
    assert(queued, "a matching item reply did not queue a refresh")()
    assert(compiles == 0, "a queued reply compiled a different potion")
    queued = nil
    fire("ITEM_DATA_LOAD_RESULT", potion, false)
    assert(not queued and compiles == 0 and not module.stock.pendingPotion and not events.ITEM_DATA_LOAD_RESULT,
        "a failed load retried immediately or kept its request")
    local previous = #requests
    module:Refresh()
    assert(#requests == previous + 1, "no retry after a load failure")
    module.Compile, C_Timer.After = original, after
    config.mapPotion = false
    module:Refresh()
    assert(not module.stock.pendingPotion, "turning off the map potion kept the request")
    C_Map, C_Item.GetItemSpell = oldMap, oldSpell
    C_Item.RequestLoadItemDataByID, C_Item.IsItemDataCachedByID = load, cached
end
-- The Shadow Protection switch changes a Forever Priest's selection at once; a size change still builds nothing.
local priest = { [1243] = true, [14752] = true, [10958] = true }
C_SpellBook.IsSpellKnown = function(id) return priest[id] == true end
UnitClass = function() return "Priest", "PRIEST" end
local function Icons(shadow, size)
    config.foreverShadowProtection, config.size = shadow, size
    local _, _, shown = S.BuffRemindersDrawPreview(stage, config, false, Open)
    return shown
end
config.classBuff = true
local plain = Icons(false, 48)
priorBuilds = builds
if NS.Client.isForever then
    assert(plain == 2, "fixture must show Fortitude and Divine Spirit")
    assert(Icons(true, 48) == 3 and builds == priorBuilds + 1, "the preview did not add Shadow Protection")
    assert(Icons(true, 52) == 3 and builds == priorBuilds + 1, "a size change rebuilt the selection")
    assert(Icons(false, 52) == 2 and builds == priorBuilds + 2, "the preview kept Shadow Protection after the switch went off")
else
    assert(Icons(true, 48) == plain and builds == priorBuilds, "a Forever switch rebuilt the Retail preview")
end
R.BuildEntries = compile
-- Forever: Magical Awareness censer shows in the character preview even when no
-- live instance type is set, while the live open-world list still excludes it.
do
    local origForever, origInst = NS.Client.isForever, GetInstanceInfo
    NS.Client.isForever = true
    GetInstanceInfo = function() return "Elwynn", "none" end
    config.foreverMagicalAwareness = true
    local _, _, foreverCount = S.BuffRemindersDrawPreview(stage, config, true, Open)
    local found = false
    for i = 1, foreverCount do
        local id = state.list.entries[i] and state.list.entries[i].id
        if id == 281371 or id == 275730 then found = true break end
    end
    assert(found, "Magical Awareness censer missing from the character preview")
    config.foreverMagicalAwareness = false
    NS.Client.isForever, GetInstanceInfo = origForever, origInst
end
S.editMode = false
module:Disable()
print("Buff reminder preview: real runtime selection, geometry, count fonts, category effects and isolated lifecycle passed")
