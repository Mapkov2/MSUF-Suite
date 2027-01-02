local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Secrets = Support.StrictSecrets(root)
Secrets.GUARD_NAMES.falsy.Public = true
local combat, auraReads, itemReads, foodReads = false, 0, 0, 0
local attributeWrites, textureWrites, enchantReads = 0, 0, 0
local inventory
local auras = {}
local enchant = {}
local offhandItemID
local frames = {}
local driver, undriven

local function Widget()
    local w = { shown=true, events={}, attributes={} }
    function w:SetScript(event, callback) self[event] = callback end
    function w:RegisterEvent(event) self.events[event] = true end
    function w:RegisterUnitEvent(event, unit) self.events[event] = unit end
    function w:UnregisterEvent(event) self.events[event] = nil end
    function w:UnregisterAllEvents() self.events = {} end
    function w:CreateTexture() return Widget() end
    function w:CreateFontString() return Widget() end
    function w:RegisterForClicks(...) self.clicks = { ... } end
    function w:SetAttribute(key, value)
        attributeWrites = attributeWrites + 1
        self.attributes[key] = value
    end
    function w:GetAttribute(key) return self.attributes[key] end
    function w:SetShown(value) self.shown = value end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:SetText(value) self.text = value end
    function w:SetFormattedText(format, ...) self.format, self.args = format, { ... } end
    function w:SetTextColor(r, g, b) self.color = { r, g, b } end
    function w:SetTexture(value)
        textureWrites = textureWrites + 1
        self.texture = value
    end
    function w:SetDesaturated(value) self.desaturated = value end
    function w:SetAlpha(value) self.alpha = value end
    function w:CreateAnimationGroup()
        local group = { playing = false }
        function group:SetLooping(value) self.looping = value end
        function group:Play() self.playing = true end
        function group:Stop() self.playing = false end
        function group:CreateAnimation()
            return { SetFromAlpha=function() end, SetToAlpha=function() end, SetDuration=function() end }
        end
        return group
    end
    function w:SetTexCoord() end
    function w:SetColorTexture() end
    function w:SetVertexColor() end
    function w:SetDrawLayer() end
    function w:SetFrameLevel() end
    function w:GetFrameLevel() return 1 end
    function w:SetWidth() end
    function w:SetHeight() end
    function w:SetAllPoints() end
    function w:SetPoint() end
    function w:ClearAllPoints() end
    function w:SetSize() end
    return w
end

UIParent = Widget()
CreateFrame = function(kind, name, parent, template)
    local frame = Widget()
    frame.kind, frame.name, frame.parent, frame.template = kind, name, parent, template
    frames[#frames + 1] = frame
    return frame
end
RegisterStateDriver = function(frame, state, condition)
    assert(state == "visibility" and condition == "[combat] hide; show")
    driver = frame
end
UnregisterStateDriver = function(frame, state)
    assert(state == "visibility")
    undriven = frame
end
-- The global IsPlayerSpell, IsSpellKnown and GetSpecialization shims exist
-- only while Blizzard's deprecation fallbacks load: the module calls the C
-- APIs both clients always have.
local knownSpell = function(id) return id == 1459 end
Enum = { SpellBookSpellBank = { Player = 0, Pet = 1 }, PowerType = { Mana = 0 },
    ItemClass = { Consumable = 0 }, ItemConsumableSubclass = { Fooddrink = 5 },
    SecrecyLevel = { NeverSecret = 0, AlwaysSecret = 1, ContextuallySecret = 2 } }
-- Empty bags unless a test fills them: food is found by its eating spell.
Constants = { InventoryConstants = { NumBagSlots = 4 } }
local bagItems = {}
C_Container = {
    GetContainerNumSlots = function(bag) return bag <= 4 and 16 or 0 end,
    GetContainerItemID = function(bag, slot) return bagItems[bag * 100 + slot] end,
}
DifficultyUtil = { ID={ DungeonTimewalker=24, RaidTimewalker=33 } }
C_SpellBook = {
    IsSpellKnown = function(id, bank)
        assert(bank == Enum.SpellBookSpellBank.Player)
        return knownSpell(id)
    end,
    IsSpellInSpellBook = function(_, bank, includeOverrides)
        assert(bank == Enum.SpellBookSpellBank.Player and includeOverrides == false)
        return false
    end,
}
GetTime = function() return 0 end
UnitClass = function() return "Mage", "MAGE" end
UnitIsDeadOrGhost = function() return false end
UnitInVehicle = function() return false end
UnitOnTaxi = function() return false end
IsMounted = function() return false end
GetInstanceInfo = function() return "World", "none" end
GetInventoryItemID = function(_, slot)
    if slot == 16 then return 900001 end
    if slot == 17 then return offhandItemID end
end
-- The listed Well Fed IDs share one spell name here; Hearty Well Fed has
-- its own. The food rescan looks each name up once per scan.
local FOOD_NAME_IDS = { [104280] = true, [1219179] = true, [1232076] = true }
C_Spell = {
    GetSpellTexture = function(id) return id end,
    GetSpellName = function(id)
        if id == 1232076 then return "Hearty Well Fed" end
        return FOOD_NAME_IDS[id] and "Well Fed" or ("Spell " .. id)
    end,
}
C_Item = {
    IsItemDataCachedByID = function() return true end,
    GetItemCount = function(id)
        itemReads = itemReads + 1
        return inventory and (inventory[id] or 0) or 2
    end,
    GetItemIconByID = function(id) return id end,
    GetItemInfoInstant = function(id)
        if id == 900003 then return id, "Armor", "Shield", "INVTYPE_SHIELD", 0, 4, 0 end
        return id, "Weapon", "Sword", "INVTYPE_WEAPON", 0, 2, 0
    end,
}
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
    enchantReads = enchantReads + 1
    return enchant[slot]
end }
-- A targeted name lookup finds Well Fed variants after reload. Instance-ID
-- lookups are forbidden: they raise on tainted secret auras in live M+.
local namedAuras = {}
C_UnitAuras = {
    GetPlayerAuraBySpellID = function(id)
        auraReads = auraReads + 1
        if FOOD_NAME_IDS[id] or id == 990001 or id == 990002 then foodReads = foodReads + 1 end
        return auras[id]
    end,
    GetAuraDataByAuraInstanceID = function() error("instance-ID aura read is forbidden") end,
    GetAuraDataBySpellName = function(unit, name, filter)
        assert(unit == "player" and type(name) == "string" and filter == "HELPFUL",
            "food name lookup must be a targeted helpful player lookup")
        foodReads = foodReads + 1
        return namedAuras[name]
    end,
}
-- Blizzard_GameTooltip builds GameTooltip at startup on both clients.
-- RequiresNonSecretAura lookups return nothing while aura data is restricted;
-- C_Secrets.ShouldAurasBeSecret reports that state.
local auraRestricted = false
-- No spell of these fixtures is flagged as never secret.
C_Secrets = { ShouldAurasBeSecret = function() return auraRestricted end,
    ShouldSpellAuraBeSecret = function() return C_Secrets.ShouldAurasBeSecret() end,
    GetSpellAuraSecrecy = function() return Enum.SecrecyLevel.ContextuallySecret end }
-- The module's waits are context timers on C_Timer.After: coalesced group
-- passes (0.1 seconds) queue here, every other wait (an advance warning, the
-- ready check note) is scheduled with its due time.
local afterQueue = {}
-- Keep the next-frame spell pass separate from range/threshold timers.
-- No allocation here: the unchanged-compile budget includes the real job.
local spellTick
local function QueueSpellTick(delay, callback)
    assert(delay == 0 and not spellTick, "unexpected or duplicate spell pass")
    spellTick = callback
end
local function RunSpellTick()
    local tick = assert(spellTick, "missing spell pass")
    spellTick = nil
    tick()
end
C_Timer = { After = QueueSpellTick }
local function RunAfter()
    local queued = afterQueue
    afterQueue = {}
    for _, job in ipairs(queued) do job.callback() end
    return #queued
end
GameTooltip = Widget()
function GameTooltip:SetOwner(owner) self.owner, self.spell, self.item, self.lines = owner, nil, nil, {} end
function GameTooltip:IsOwned(frame) return self.owner == frame end
function GameTooltip:SetSpellByID(id) self.spell = id end
function GameTooltip:SetItemByID(id) self.item = id end
function GameTooltip:AddLine(value) self.lines[#self.lines + 1] = value end

-- Regions made through the shared Suite helpers (pixel layout).
local mover, suiteRegions = nil, {}
local S = {
    PixelUnit = function() return 1 end, Public=function(value) return not (type(value) == "table" and value.secret) end,
    Install=function(id, module) assert(id == "buffReminders"); _G.testModule = module end,
    RegisterOwnedMover=function(id, element, spec)
        assert(id == "buffReminders" and element == "buffs")
        mover = spec
    end,
    Config=function() return testModule.config end,
    Set=function(_,key,value) testModule.config[key]=value;testModule:Refresh();return true end,
    Text=function(value) return value end,
    ResolveFont=function(value) return value end,
    SetFont=function(font, path, size, flags) font.fontPath, font.fontSize, font.fontFlags = path, size, flags end,
    SetStyledFont=function(font, path, size, flags, rendering, shadow, opacity, distance)
        font.fontPath, font.fontSize, font.fontFlags = path, size, flags
        font.rendering, font.shadow, font.opacity, font.distance = rendering, shadow, opacity, distance
    end,
    CreateFrame=function(...) return CreateFrame(...) end,
    CreateTexture=function(parent, ...)
        local region = parent:CreateTexture(...)
        suiteRegions[region] = "texture"
        return region
    end,
    CreateFontString=function(parent, ...)
        local region = parent:CreateFontString(...)
        suiteRegions[region] = "font"
        return region
    end,
    RGB=function(hex)
        return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
    end,
    editMode=false }
local NS = { IsCombatLocked=function() return combat end, InCombat=function() return combat end,
    AnchorPoints={ "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" },
    Client={ SupportsEvent=function() return true end } }
-- Data, readers, entry selection and the controller load in TOC order into
-- one private table (Bootstrap only fills it from _G.MSUFSuite).
Support.IconSampling(root, S)
local BR_FILES = { "Bootstrap.lua", "Data.lua", "State.lua", "Readers.lua", "TargetedAura.lua", "Forever.lua", "Group.lua", "Entries.lua", "Preparation.lua", "Alerts.lua", "Visuals.lua", "RaidOverview.lua", "Preview.lua", "Special.lua", "Cursor.lua", "Anchors.lua", "Controller.lua" }
local tocFiles = Support.TocFiles(root, "MSUF_Suite_BuffReminders")
assert(#tocFiles == #BR_FILES, "the BuffReminders TOC must list " .. #BR_FILES .. " files")
for i = 1, #BR_FILES do
    assert(tocFiles[i] == BR_FILES[i], "BuffReminders TOC order: expected " .. BR_FILES[i] .. " at " .. i)
end
-- The module reads the catalog defaults where a profile lacks a key.
local _, catalogNS = Support.CatalogDefaults(root, "buffReminders")
catalogNS.Defaults = {}
catalogNS.FinalizeCatalog()
NS.Defaults = catalogNS.Defaults
NS.IconShapeIds = catalogNS.IconShapeIds
NS.BuffReminderClassReminders = catalogNS.BuffReminderClassReminders
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeAnchors.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", NS)
NS.Safety = Support.LoadPlatform(root).Safety
local private = { NS=NS, Suite=S }
Support.SquareShape(root, NS)
Support.Load(root, "MSUF_Suite_BuffReminders", private, nil, { ["Bootstrap.lua"] = true })
local module = assert(testModule)
assert(private.BuffReminders and private.BuffReminders.FLASKS and private.BuffReminders.BuildEntries,
    "the BuffReminders files do not share P.BuffReminders")
module.config = { classBuff=true, spellIDs="777", items="123:888", mainHandItem="456", offHandItem="",
    instancesOnly=false, hideMounted=true, size=38, spacing=5, columns=6, borderColor="e8b855", point=1, x=0, y=0,
    remindBeforeMinutes=0 }
-- The module context: events are registered per name (unit events keep their
-- unit); eventFrame.OnEvent dispatches like the runtime does.
local eventFrame, callbacks = { events = {} }, {}
-- The shipped context timers (MSUF_Suite_Modules/Timers.lua) on the stub.
NS.Dispatch = function(callback, ...) return callback(...) end
local TimerContext = Support.ModuleTimers(root, S, NS)
module.context = TimerContext("buffReminders", module, {
    Event = function(_, event, callback, allowCombat, unit)
        assert(Support.InCombatOption(allowCombat), "buff reminder event must run its own combat checks")
        callbacks[event] = callback
        eventFrame.events[event] = unit or true
    end,
    RemoveEvent = function(_, event)
        callbacks[event] = nil
        eventFrame.events[event] = nil
    end,
})
-- The ready check note's hide wait (R.HideReadyCheck) and every other
-- deadline wait of the module, which is the advance warning.
local function ReadyNotePending()
    local wait = module.context.timers and module.context.timers[private.BuffReminders.HideReadyCheck]
    return wait ~= nil and wait:Pending()
end
local function ThresholdPending()
    for fn, wait in pairs(module.context.timers or {}) do
        if fn ~= private.BuffReminders.HideReadyCheck and wait.Start and wait:Pending() then return true end
    end
    return false
end
function eventFrame.OnEvent(_, event, ...)
    local callback = callbacks[event]
    if callback and module.active then callback(module, event, ...) end
end
-- Runs fn with the collector stopped until one run allocates nothing (at
-- most five runs). A full collection frees the strings an evaluation reuses
-- and turns the cleared string keys of reused records into dead keys;
-- interning and rehashing them again is not the event's own allocation.
local function Settle(fn)
    collectgarbage("collect")
    collectgarbage("stop")
    for _ = 1, 5 do
        local before = collectgarbage("count")
        fn()
        if collectgarbage("count") == before then return end
    end
end
-- Memory allocated by repeating one event while garbage collection is paused.
local function EventAllocation(event, times)
    local function Dispatch()
        eventFrame.OnEvent(eventFrame, event)
        if event == "SPELLS_CHANGED" then RunSpellTick() end
    end
    Settle(Dispatch)
    local before = collectgarbage("count")
    for _ = 1, times do Dispatch() end
    local grown = collectgarbage("count") - before
    collectgarbage("restart")
    return grown
end
-- A compile event that changes nothing (SPELLS_CHANGED fires often) keeps the
-- active reminder list and allocates no tables or string keys.
local function AssertQuietCompile(label)
    local active = module.list.entries
    local grown = EventAllocation("SPELLS_CHANGED", 100)
    assert(module.list.entries == active and grown < 1,
        label .. ": an unchanged compile rebuilt the reminder list (" .. grown .. " KB)")
end
module.active = true
module:Enable()
assert(driver == module.view.host and #module.list.entries == 4 and #module.view.buttons == 4,
    "enabled module did not create exactly the configured secure buttons")
assert(module.view.buttons[1].attributes["*type1"] == "spell" and module.view.buttons[1].attributes["*spell1"] == 1459)
assert(module.view.buttons[3].attributes["*type1"] == "item" and module.view.buttons[3].attributes["*item1"] == "item:123")
assert(module.view.buttons[4].attributes["target-slot"] == 16,
    "manual weapon enchant did not target the main hand")
assert(module.view.mask == 15 and module.view.buttons[4].shown, "missing buffs did not show")
-- A flight path is independent of normal mounts and vehicles. Takeoff can
-- precede the taxi flag, and crossing a zone must not reveal the reminders.
do
    local taxi, oldTaxi = false, UnitOnTaxi
    UnitOnTaxi = function(unit) assert(unit == "player") return taxi end
    module.config.hideMounted = false
    eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_LOST")
    assert(module.view.mask == 15, "non-taxi control loss hid reminders")
    taxi = true
    eventFrame.OnEvent(eventFrame, "UNIT_FLAGS", "player")
    assert(module.view.mask == 0 and not module.view.buttons[1].shown, "late taxi flag left reminders visible")
    eventFrame.OnEvent(eventFrame, "ZONE_CHANGED_NEW_AREA")
    assert(module.view.mask == 0 and not module.view.allowed, "leaving town showed reminders during a taxi flight")
    auras[1459] = { spellId=1459 }
    taxi = false
    eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_GAINED")
    assert(module.view.mask == 14 and not module.view.buttons[1].shown, "landing did not rescan active buffs")
    assert(not eventFrame.events.UNIT_FLAGS, "solo reminders kept a flag listener on the ground")
    -- Both control events can arrive before their taxi flag. Only deliver
    -- UNIT_FLAGS while registered, as the client would.
    eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_LOST")
    eventFrame.OnEvent(eventFrame, "UNIT_FLAGS", "player")
    assert(eventFrame.events.UNIT_FLAGS, "a flag before takeoff ended the taxi watch")
    taxi = true
    eventFrame.OnEvent(eventFrame, "UNIT_FLAGS", "player")
    eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_GAINED")
    assert(module.view.mask == 0 and eventFrame.events.UNIT_FLAGS, "early control gain dropped the landing listener")
    eventFrame.OnEvent(eventFrame, "UNIT_FLAGS", "player")
    assert(eventFrame.events.UNIT_FLAGS, "unrelated flags dropped the landing listener")
    taxi = false
    eventFrame.OnEvent(eventFrame, "UNIT_FLAGS", "player")
    assert(module.view.mask == 14 and not eventFrame.events.UNIT_FLAGS, "late landing did not restore buffs and release flags")
    taxi = Secrets.New("boolean")
    rawset(taxi, "secret", true)
    local stop = Secrets.Watch(root .. "/MSUF_Suite_BuffReminders/Preparation.lua", { strict = true })
    eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_LOST")
    eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_GAINED")
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(module.view.mask == 0 and eventFrame.events.UNIT_FLAGS, "unknown taxi state exposed reminders or lost the watch")
    UnitOnTaxi, auras[1459], module.config.hideMounted = oldTaxi, nil, true
    eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_GAINED")
    assert(module.view.mask == 15, "reminders stayed hidden after landing")
end
-- Hovering a reminder shows the spell or item its secure button uses.
module.view.buttons[1]:OnEnter()
assert(GameTooltip.owner == module.view.buttons[1] and GameTooltip.spell == 1459 and GameTooltip.shown,
    "a spell reminder did not show its spell tooltip")
module.view.buttons[2]:OnLeave()
assert(GameTooltip.shown, "leaving another reminder hid a tooltip it does not own")
module.view.buttons[1]:OnHide()
assert(not GameTooltip.shown, "a hidden reminder kept its tooltip")
module.view.buttons[1]:OnEnter()
module.view.buttons[1]:OnLeave()
assert(not GameTooltip.shown, "leaving a reminder kept its tooltip")
module.view.buttons[3]:OnEnter()
assert(GameTooltip.owner == module.view.buttons[3] and GameTooltip.item == 123 and not GameTooltip.spell,
    "an item reminder did not show its item tooltip")
module.view.buttons[3]:OnLeave()
assert(module.view.buttons[3].count.text == "2", "item count was not shown")
-- Only the secure frames stay raw CreateFrame; their regions and the preview
-- text use the shared Suite helpers.
assert(suiteRegions[module.view.buttons[1].icon] == "texture" and suiteRegions[module.view.buttons[1].border] == "texture"
    and suiteRegions[module.view.buttons[1].count] == "font" and suiteRegions[module.view.preview] == "font",
    "buff reminder regions bypassed S.CreateTexture/S.CreateFontString")
assert(eventFrame.events.UNIT_AURA == "player" and eventFrame.events.UNIT_INVENTORY_CHANGED == "player")
local before = auraReads
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "target")
assert(auraReads == before, "another unit caused aura work")
auras[1459] = { spellId=1459 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player")
assert(module.view.mask == 14 and not module.view.buttons[1].shown and module.view.buttons[2].shown)
assert(auraReads == before + 3, "player event did more than one targeted lookup per aura")
-- Edit Mode shows enabled reminders despite real presence, without reading
-- live auras or replacing their count/presence cache with sample values.
local cachedPresent,cachedCount=module.list.entries[1].present,module.list.entries[3].count
S.editMode=true
before=auraReads
module:Update("visual")
assert(module.view.mask==15 and module.view.buttons[1].shown and module.view.buttons[3].count.text=="5")
assert(auraReads==before and module.list.entries[1].present==cachedPresent and module.list.entries[3].count==cachedCount)
assert(not ThresholdPending() and not (module.cursor.driver and module.cursor.driver.OnUpdate))
S.editMode=false
module:Update("visual")
assert(module.view.mask==14 and not module.view.buttons[1].shown and module.view.buttons[3].count.text=="2",
    "closing preview must restore actual presence and counts even when cache values did not change")
before, itemReads = auraReads, 0
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player")
assert(auraReads == before + 3 and itemReads == 0, "unchanged auras repainted item counts")
-- In combat only PLAYER_REGEN_ENABLED and the compile inputs stay; those
-- only note what combat end owes (Controller.lua OWED).
local COMBAT_LISTENERS = { PLAYER_REGEN_ENABLED = true, SPELLS_CHANGED = true, PLAYER_SPECIALIZATION_CHANGED = true,
    PLAYER_EQUIPMENT_CHANGED = true, PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true,
    BAG_UPDATE_DELAYED = true, GROUP_ROSTER_UPDATE = true }
local function CombatListeners(label)
    for event in pairs(eventFrame.events) do
        assert(COMBAT_LISTENERS[event], label .. ": combat kept " .. event)
    end
    assert(eventFrame.events.PLAYER_REGEN_ENABLED and eventFrame.events.BAG_UPDATE_DELAYED
        and eventFrame.events.SPELLS_CHANGED, label .. ": combat stopped hearing the compile inputs")
end
eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
CombatListeners("combat start")
-- MSUF Edit Mode closes in its own PLAYER_REGEN_DISABLED handler and the
-- modules apply again right there (S.SetEditMode), lockdown still false.
module:Refresh()
CombatListeners("a refresh at the combat start")
combat = true
before = auraReads
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player")
assert(auraReads == before, "combat caused aura queries")
-- A compile input in combat reads nothing and compiles nothing.
itemReads = 0
local entriesInCombat = module.list.entries
for _, event in ipairs({ "SPELLS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED" }) do
    eventFrame.OnEvent(eventFrame, event)
end
assert(auraReads == before and itemReads == 0 and module.list.entries == entriesInCombat,
    "a compile input in combat did work")
combat = false
enchant[16] = {}
eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
assert(module.view.mask == 6 and not module.view.buttons[4].shown, "weapon enchant presence was ignored")
assert(eventFrame.events.UNIT_AURA == "player" and eventFrame.events.UNIT_INVENTORY_CHANGED == "player"
    and eventFrame.events.BAG_UPDATE_DELAYED, "combat end did not restore the event listeners")
do
    local replay, inCombat = nil, NS.InCombat
    eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
    local previousAuras, previousItems = auraReads, itemReads
    NS.InCombat = function() return true end
    NS.CombatGate = {
        RunOrDefer = function(key, callback, cancelOnCombat)
            assert(key == "buffReminders:resume" and cancelOnCombat)
            replay = callback
        end,
    }
    eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
    assert(replay and module.listen.suspended and auraReads == previousAuras and itemReads == previousItems,
        "the player combat flag did not hold the reminder rebuild")
    NS.InCombat, NS.CombatGate = inCombat, nil
    replay()
    assert(not module.listen.suspended and module.view.mask == 6, "reminders did not resume after the player left combat")
end
auras[888] = { secret=true }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player")
assert(module.view.mask == 2 and not module.view.buttons[3].shown, "secret aura result created a false reminder")
module:RegisterMovers()
assert(mover and #mover.extraControls==3 and #mover.historyKeys==5
    and mover.extraControls[1].get()==38 and mover.extraControls[3].get()==6,
    "buff reminder popup omitted icon layout controls")
local beforeAttributes = attributeWrites
assert(mover.extraControls[1].set(42) and module.config.size==42
    and mover.extraControls[1].set(38),"buff reminder popup icon size did not apply")
assert(attributeWrites == beforeAttributes, "layout-only change rewrote secure actions")
beforeAttributes, before = attributeWrites, auraReads
module.config.x = 12
module:Refresh()
assert(attributeWrites == beforeAttributes and auraReads == before,
    "position-only change rebuilt actions or queried auras")
module.config.x = 0
module:Refresh()
-- Another MSUF font, or a font file that loaded late, raises S.FontRevision (Core/FontBridge.lua): each count is
-- drawn again although no setting changed, once, and no secure action is written.
do
    local count, writes = module.view.buttons[3].count, 0
    local SetFont = S.SetStyledFont
    S.SetStyledFont = function(label, ...)
        if label == count then writes = writes + 1 end
        return SetFont(label, ...)
    end
    module:Refresh()
    assert(writes == 0, "an unchanged refresh wrote a count font")
    S.FontRevision = 1
    module:Refresh()
    assert(writes == 1, "a new MSUF font did not reach the item count")
    module:Refresh()
    assert(writes == 1 and attributeWrites == beforeAttributes, "a new font kept writing or rewrote secure actions")
    local c = module.config
    c.countFontOutline, c.countFontRendering, c.countFontShadow = 3, 2, true
    c.countFontShadowOpacity, c.countFontShadowDistance, c.countColor = 70, 2, "00ff00"
    module:Refresh()
    assert(writes == 2 and count.fontFlags == "THICKOUTLINE" and count.rendering == 2 and count.shadow
        and count.opacity == 70 and count.distance == 2 and count.color[1] == 0 and count.color[2] == 1)
    c.countFontShadow = false
    module:Refresh()
    assert(writes == 3 and count.shadow == false and attributeWrites == beforeAttributes)
    S.SetStyledFont = SetFont
    local native = { GetFont = function() return "native", 14 end, GetTextColor = function() return 1, .82, 0 end }
    local label = { SetTextColor = count.SetTextColor, SetFontObject = function(self, obj) self.object = obj end }
    S.BuffRemindersStyleNote(label, native, { noticeFontRendering=3, noticeColor="ff0000" }, "notice")
    assert(label.fontPath == "native" and label.fontSize == 14 and label.rendering == 3 and label.color[2] == 0)
    S.BuffRemindersStyleNote(label, native, { noticeSize=0 }, "notice")
    assert(label.object == native and label.color[2] == .82, "return to the native note lost its color or font object")
end
module:Disable()
assert(undriven == module.view.host and not module.view.host.shown and not next(eventFrame.events))
before = auraReads
module.active = false
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player")
assert(auraReads == before, "disabled module still queried auras")

-- Mainline defaults select only owned items. Food starts with targeted reads,
-- then unrelated aura deltas must not query those auras again.
NS.Client.modernEquipment = true
inventory = { [241324]=2, [242275]=1, [259085]=3, [243733]=1 }
module.config.spellIDs, module.config.items = "", ""
module.config.mainHandItem, module.config.offHandItem = "", ""
module.config.autoFlask, module.config.autoFood = true, true
module.config.autoRune, module.config.autoWeapon = true, true
enchant[16] = nil
C_UnitAuras.GetAuraDataByIndex = function() error("indexed food aura read is forbidden") end
module.active = true
module:Enable()
assert(#module.list.entries == 5 and #module.view.buttons == 5, "Mainline defaults did not select all owned categories")
AssertQuietCompile("consumables")
assert(module.list.entries[2].id == 241324 and module.list.entries[3].kind == "food"
    and module.list.entries[4].id == 259085 and module.list.entries[5].id == 243733)
assert(module.view.buttons[5].attributes["*type1"] == "item" and module.view.buttons[5].attributes["*item1"] == "item:243733"
    and module.view.buttons[5].attributes["target-slot"] == 16,
    "automatic oil did not securely target the main hand")
-- One scan: the three listed food buff IDs plus their two spell names.
assert(module.view.mask == 30 and foodReads == 5, "missing default consumables were not shown")
-- The augment rune is a separate consumable. Its primary-stat aura must not
-- satisfy the flask reminder when no flask aura is active.
auras[1295329] = { spellId = 1295329, auraInstanceID = 81 }
-- Rune auras run from the highest spell ID down, like the item lists: the
-- current rune is found with one lookup.
do
    local runeAuras = private.BuffReminders.RUNE_AURAS
    for i = 2, #runeAuras do assert(runeAuras[i] < runeAuras[i - 1], "rune auras are not ordered newest first") end
    local lookups, lookup = 0, C_UnitAuras.GetPlayerAuraBySpellID
    C_UnitAuras.GetPlayerAuraBySpellID = function(id) lookups = lookups + 1; return lookup(id) end
    assert(module.list.entries[4].aliases == runeAuras and private.BuffReminders.AuraPresent(module.list.entries[4]) == true
        and lookups == 1, "finding the current rune took " .. lookups .. " aura lookups")
    C_UnitAuras.GetPlayerAuraBySpellID = lookup
end
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player",
    { addedAuras = { auras[1295329] } })
assert(module.view.mask == 22 and module.view.buttons[2].shown and not module.view.buttons[4].shown,
    "augment rune suppressed the missing-flask reminder")
auras[1295329] = nil
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs = { 81 } })
assert(module.view.mask == 30 and module.view.buttons[2].shown and module.view.buttons[4].shown,
    "removing the rune did not restore its reminder alongside the flask")
-- A Tidesworn-only inventory can use the rune and its aura clears the reminder.
inventory[259085], inventory[274797] = 0, 1
eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
assert(module.list.entries[4].id == 274797 and module.view.buttons[4].attributes["*item1"] == "item:274797",
    "a Tidesworn rune in the bags was not selected")
auras[1295329] = { spellId = 1295329, auraInstanceID = 82 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras = { auras[1295329] } })
assert(not module.view.buttons[4].shown and module.view.buttons[2].shown,
    "Tidesworn did not satisfy only the rune reminder")
auras[1295329], inventory[274797], inventory[259085] = nil, nil, 3
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs = { 82 } })
eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
local beforeAura, beforeEnchant, beforeTexture = auraReads, enchantReads, textureWrites
beforeAttributes = attributeWrites
local compiled, compile = 0, module.Compile
module.Compile = function(...) compiled = compiled + 1; return compile(...) end
eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
module.Compile = compile
assert(auraReads == beforeAura and enchantReads == beforeEnchant
    and attributeWrites == beforeAttributes and textureWrites == beforeTexture,
    "unchanged bag update queried buffs or rebound secure buttons")
assert(compiled == 0, "a bag update that kept every consumable pick rebuilt the reminder list")
auras[1459], auras[432778] = nil, { spellId=432778, auraInstanceID=72 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player")
beforeAura, beforeEnchant = auraReads, enchantReads
local beforeFood = foodReads
itemReads = 0
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras={ {spellId=7, icon=7, auraInstanceID=71} } })
assert(module.view.mask == 30 and itemReads == 0 and foodReads == beforeFood
    and auraReads == beforeAura and enchantReads == beforeEnchant,
    "unrelated aura delta queried buffs, items or weapon enchants")
auras[432778] = nil
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs={ 72 } })
assert(module.view.mask == 31 and auraReads > beforeAura,
    "removed tracked class aura did not trigger a fresh lookup")
auras[432778] = { spellId=432778, auraInstanceID=73 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player",
    { addedAuras={ {spellId=432778, auraInstanceID=73} } })
assert(module.view.mask == 30, "added class aura alias did not clear the reminder")
assert(eventFrame.events.WEAPON_ENCHANT_CHANGED and eventFrame.events.WEAPON_SLOT_CHANGED,
    "weapon enchant events were not registered")
enchant[16] = {}
eventFrame.OnEvent(eventFrame, "WEAPON_ENCHANT_CHANGED")
assert(module.view.mask == 14, "weapon enchant event did not hide the oil reminder")
enchant[16] = nil
eventFrame.OnEvent(eventFrame, "WEAPON_ENCHANT_CHANGED")
assert(module.view.mask == 30, "removed weapon enchant did not restore the oil reminder")
offhandItemID = 900002
eventFrame.OnEvent(eventFrame, "PLAYER_EQUIPMENT_CHANGED", 17)
assert(#module.list.entries == 6 and module.view.mask == 62
    and module.view.buttons[6].attributes["*item1"] == "item:243733"
    and module.view.buttons[6].attributes["target-slot"] == 17,
    "equipped off-hand weapon did not receive an oil target")
offhandItemID = 900003
eventFrame.OnEvent(eventFrame, "PLAYER_EQUIPMENT_CHANGED", 17)
assert(#module.list.entries == 5 and module.view.mask == 30,
    "an off-hand shield received an oil reminder")
local oldUnitClass, oldKnownSpell = UnitClass, knownSpell
UnitClass = function() return "Paladin", "PALADIN" end
knownSpell = function(id) return id == 433583 end
eventFrame.OnEvent(eventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
assert(#module.list.entries == 3 and module.view.mask == 7,
    "a known class weapon imbue did not suppress automatic oil")
UnitClass = function() return "Rogue", "ROGUE" end
knownSpell = function() return false end
eventFrame.OnEvent(eventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
assert(#module.list.entries == 4 and module.list.entries[4].slot == 16,
    "Rogue without a temporary enchant could not use an oil")
UnitClass, knownSpell = oldUnitClass, oldKnownSpell
eventFrame.OnEvent(eventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
assert(#module.list.entries == 5 and module.view.mask == 30)
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras={ {spellId=7, icon=7, auraInstanceID=70} } })
assert(foodReads == beforeFood and module.view.mask == 30, "unrelated aura delta rescanned food")
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras={ {spellId=104280, icon=136000, auraInstanceID=42} } })
assert(module.view.mask == 26 and foodReads == beforeFood, "Well Fed delta did not hide food")
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs={ 42 } })
assert(module.view.mask == 30 and foodReads == beforeFood, "removed Well Fed aura did not show food")
-- Food snapshots are recycled: a food aura that follows a removed one reuses
-- its table instead of allocating a new one per aura event.
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras={ {spellId=104280, icon=136000, auraInstanceID=43} } })
local foodSnapshot = assert(module.food.ids[43], "added Well Fed aura was not tracked")
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs={ 43 } })
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras={ {spellId=104280, icon=136000, auraInstanceID=44} } })
assert(module.food.ids[44] == foodSnapshot and module.food.ids[43] == nil and module.view.mask == 26,
    "a new food aura did not reuse the released snapshot")
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs={ 44 } })
assert(module.view.mask == 30 and foodReads == beforeFood and not next(module.food.ids),
    "removed recycled food aura did not show food")
-- Restricted targeted aura data remains unknown, never a missing buff.
auras[104280] = { secret=true }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 26 and not module.view.buttons[3].shown,
    "restricted food aura data created a false reminder")
auras[104280] = nil
inventory[259085] = 0
eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
assert(#module.list.entries == 4 and module.list.entries[4].id == 243733,
    "bag update did not drop an unowned default")
combat = true
before, itemReads = auraReads, 0
eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
assert(auraReads == before and itemReads == 0, "combat caused consumable selection work")
combat = false
module:Disable()
module.config.spellIDs = "1001,1002,1003,1004,1005,1006,1007,1008,1009,1010,1011"
itemReads = 0
module.active = true
module:Enable()
assert(#module.list.entries == 12 and itemReads == 0,
    "full reminder pool still resolved unused automatic consumables")
module:Disable()

-- Rogue spec defaults and the one-shot advance reminder.
local now, scheduled, specID = 1000, {}, 259
GetTime = function() return now end
C_SpecializationInfo = {
    GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return specID end,
}
C_Timer = { After=function(delay, callback)
    if delay == 0 then return QueueSpellTick(delay, callback) end
    if delay == 0.1 then
        afterQueue[#afterQueue + 1] = { callback = callback }
        return
    end
    scheduled[#scheduled + 1] = { due=now + delay, callback=callback }
end }
-- Time runs to the pending advance warning: every wait due until it ran.
local function FireNext()
    assert(ThresholdPending(), "no threshold timer scheduled")
    local target = module.list.thresholdAt
    while ThresholdPending() and module.list.thresholdAt == target do
        local first
        for _, timer in ipairs(scheduled) do
            if not timer.fired and (not first or timer.due < first.due) then first = timer end
        end
        assert(first, "the advance warning has no wait in flight")
        now, first.fired = math.max(now, first.due), true
        first.callback()
    end
end
UnitClass = function() return "Rogue", "ROGUE" end
local knownPoison = { [2823]=true, [315584]=true, [381637]=true, [3408]=true }
knownSpell = function(id) return knownPoison[id] == true end
module.config = { classBuff=false, autoRoguePoisons=true, spellIDs="", items="",
    mainHandItem="", offHandItem="", autoFlask=false, autoFood=false,
    autoRune=false, autoWeapon=false, remindBeforeMinutes=5,
    instancesOnly=false, hideMounted=true, size=38, spacing=5, columns=6,
    borderColor="e8b855", point=1, x=0, y=0 }
auras[1459], auras[432778], auras[888] = nil, nil, nil
auras[2823] = { spellId=2823, auraInstanceID=100, expirationTime=now+420, duration=3600 }
auras[381637] = { spellId=381637, auraInstanceID=101, expirationTime=now+600, duration=3600 }
module.active = true
module:Enable()
assert(#module.list.entries == 2 and module.list.entries[1].id == 2823
    and module.list.entries[2].id == 381637 and module.view.mask == 0,
    "Assassination did not select its lethal and known nonlethal poisons")
AssertQuietCompile("Rogue poisons")
assert(module.list.thresholdAt == 1120, "advance reminder was not scheduled at five minutes remaining")
before = auraReads
FireNext()
assert(module.view.mask == 1 and auraReads == before and module.view.buttons[1].shown,
    "threshold timer did not reveal the expiring poison without scanning auras")
module.config.remindBeforeMinutes = 0
module:Refresh()
assert(module.view.mask == 0 and module.list.thresholdAt == nil and not ThresholdPending(),
    "zero-minute setting did not disable advance reminders")
module.config.remindBeforeMinutes = 5
module:Refresh()
assert(module.view.mask == 1, "restoring advance warning did not refresh the visible reminder")
-- S18-K1: a profile without the setting follows the catalog default (5 minutes)
-- in the threshold and in the entry check alike, not a private zero.
local maskFive, dueFive = module.view.mask, module.list.thresholdAt
module.config.remindBeforeMinutes = nil
module:Refresh()
assert(maskFive == 1 and module.view.mask == maskFive and module.list.thresholdAt == dueFive,
    "a profile without the advance warning ignored the catalog default")
module.config.remindBeforeMinutes = 5
module:Refresh()
auras[2823] = { spellId=2823, auraInstanceID=100, expirationTime=now+900, duration=3600 }
auras[381637] = { spellId=381637, auraInstanceID=101, expirationTime=now+1200, duration=3600 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 0 and module.list.thresholdAt == now+600,
    "refreshing a poison did not postpone its advance reminder")
do
    local instance, difficulty, challenge = GetInstanceInfo, GetDifficultyInfo, C_ChallengeMode
    GetInstanceInfo = function() return "Dungeon", "party", 23, nil, nil, nil, nil, 123 end
    GetDifficultyInfo = function() return "Mythic", "party", false, false, false, true end
    C_ChallengeMode = {
        IsChallengeModeActive = function() return false end,
        GetMapTable = function() return { 1 } end,
        GetMapUIInfo = function() return "Dungeon", 1, 3600, nil, nil, 123 end,
    }
    module.config.keystoneCover = 3
    for _, minutes in ipairs({ 59, 60, 90 }) do
        module.config.keystoneMinutes = minutes
        module:Refresh()
        assert(module.view.mask == 3, "both one-hour poisons must warn before a " .. minutes .. "-minute key")
    end
    module.config.keystoneCover = 2
    module:Refresh()
    assert(module.view.mask == 3, "both poisons must warn for an hour-long dungeon timer")
    module.config.keystoneCover, module.config.keystoneMinutes = 3, 30
    module.config.remindBeforeMinutes = 60
    module:Refresh()
    assert(module.view.mask == 0, "pre-key coverage bypassed the ordinary minimum poison duration")
    module.config.remindBeforeMinutes = 5
    module:Refresh()
    before = auraReads
    eventFrame.OnEvent(eventFrame, "CHALLENGE_MODE_START")
    assert(module.view.mask == 0 and module.list.thresholdAt == now+600 and auraReads == before,
        "key start did not restore the next poison deadline without rescanning")
    GetInstanceInfo, GetDifficultyInfo, C_ChallengeMode = instance, difficulty, challenge
    module.config.keystoneCover, module.config.keystoneMinutes = nil, nil
    eventFrame.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
end
auras[2823] = { spellId=2823, auraInstanceID=100, expirationTime={secret=true}, duration=3600 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 0, "a secret expiration time created a false advance reminder")
specID = 260
auras[2823] = nil
auras[315584] = { spellId=315584, auraInstanceID=102, expirationTime=now+900, duration=3600 }
eventFrame.OnEvent(eventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
assert(module.list.entries[1].id == 315584 and module.view.mask == 0,
    "switching from Assassination to Outlaw did not replace Deadly Poison")
module:Disable()

for _, expectedSpec in ipairs({ 260, 261 }) do
    specID = expectedSpec
    auras[2823] = nil
    auras[315584] = { spellId=315584, auraInstanceID=102, expirationTime=now+900, duration=3600 }
    module.active = true
    module:Enable()
    assert(#module.list.entries == 2 and module.list.entries[1].id == 315584 and module.view.mask == 0,
        "Outlaw or Subtlety did not prefer Instant Poison")
    auras[315584] = nil
    auras[8679] = { spellId=8679, auraInstanceID=103, expirationTime=now+900, duration=3600 }
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
    assert(module.view.mask == 0, "an active alternative lethal poison created a false reminder")
    auras[315584] = { spellId=315584, auraInstanceID=102,
        expirationTime=now+120, duration=3600 }
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
    assert(module.view.mask == 0, "an expiring poison overrode a longer active alternative")
    auras[315584] = nil
    before = auraReads
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player",
        { removedAuraInstanceIDs={ 102 } })
    assert(module.view.mask == 0 and auraReads > before,
        "removing one of two active poisons skipped a targeted refresh")
    module:Disable()
    auras[8679] = nil
end

-- Dragon-Tempered Blades permits two lethal and two nonlethal poisons on
-- Assassination. Missing slots select an actually absent known spell.
specID = 259
knownPoison[381801], knownPoison[381664], knownPoison[5761] = true, true, true
auras[2823] = { spellId=2823, auraInstanceID=200, expirationTime=now+900, duration=3600 }
auras[381664] = { spellId=381664, auraInstanceID=201, expirationTime=now+900, duration=3600 }
auras[381637] = { spellId=381637, auraInstanceID=202, expirationTime=now+900, duration=3600 }
auras[5761] = { spellId=5761, auraInstanceID=203, expirationTime=now+900, duration=3600 }
module.active = true
module:Enable()
assert(#module.list.entries == 4 and module.list.entries[1].id == 2823
    and module.list.entries[2].id == 381664 and module.list.entries[3].id == 381637
    and module.list.entries[4].id == 5761 and module.view.mask == 0,
    "Dragon-Tempered Blades did not track all four poison slots")
auras[2823], auras[381664], auras[381637], auras[5761] = nil, nil, nil, nil
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 15 and module.view.buttons[1].attributes["*spell1"] == 2823
    and module.view.buttons[2].attributes["*spell1"] == 381664
    and module.view.buttons[3].attributes["*spell1"] == 381637
    and module.view.buttons[4].attributes["*spell1"] == 5761,
    "four missing poisons did not create four distinct secure reminders")
auras[2823] = { spellId=2823, auraInstanceID=200, expirationTime=now+900, duration=3600 }
auras[381664] = { spellId=381664, auraInstanceID=201, expirationTime=now+900, duration=3600 }
auras[381637] = { spellId=381637, auraInstanceID=202, expirationTime=now+900, duration=3600 }
auras[5761] = { spellId=5761, auraInstanceID=203, expirationTime=now+900, duration=3600 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 0)
auras[381664] = nil
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs={ 201 } })
assert(module.view.mask == 1 and module.view.buttons[1].attributes["*spell1"] == 381664,
    "missing second lethal poison did not select Amplifying Poison")
auras[8679] = { spellId=8679, auraInstanceID=204, expirationTime=now+900, duration=3600 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player",
    { addedAuras={ {spellId=8679, auraInstanceID=204} } })
assert(module.view.mask == 0, "an active alternative did not fill the second lethal slot")
auras[8679], auras[5761] = nil, nil
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player",
    { removedAuraInstanceIDs={ 204, 203 } })
assert(module.view.mask == 5 and module.view.buttons[3].attributes["*spell1"] == 5761,
    "missing lethal and nonlethal slots did not produce distinct reminders")
auras[381664] = { spellId=381664, auraInstanceID=205, expirationTime=now+900, duration=3600 }
auras[5761] = { spellId=5761, auraInstanceID=206, expirationTime=now+900, duration=3600 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 0, "reapplied poisons did not clear all four reminders")
auras[2823] = { spellId=2823, auraInstanceID=200, expirationTime=now+120, duration=3600 }
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 1 and module.view.buttons[1].attributes["*spell1"] == 2823,
    "expiring Deadly Poison did not rebind its own reminder")
knownPoison[381801] = nil
eventFrame.OnEvent(eventFrame, "SPELLS_CHANGED")
RunSpellTick()
assert(#module.list.entries == 2 and module.view.mask == 0,
    "losing Dragon-Tempered Blades retained four required poisons")
module:Disable()
auras[2823], auras[381664], auras[381637], auras[5761] = nil, nil, nil, nil

-- The same threshold applies to temporary weapon enchants.
module.config.autoRoguePoisons = false
module.config.mainHandItem = "456"
enchant[16] = { hasExpirationTime=true, remainingTimeMs=420000 }
module.active = true
module:Enable()
assert(#module.list.entries == 1 and module.view.mask == 0 and module.list.thresholdAt == now+120,
    "weapon enchant did not schedule its advance reminder")
before = enchantReads
FireNext()
assert(module.view.mask == 1 and enchantReads == before,
    "weapon advance reminder queried equipment at the threshold")
module:Disable()
assert(module.list.thresholdAt == nil and not ThresholdPending(),
    "disabling did not cancel the pending threshold timer")

-- Food warnings use the same timer, while a short eating aura is not treated
-- as an already expiring one-hour food buff.
module.config.mainHandItem, module.config.autoFood = "", true
local foodAura = { spellId=104280, icon=136000, auraInstanceID=555,
    expirationTime=now+420, duration=3600 }
auras[104280] = foodAura
module.active = true
module:Enable()
assert(#module.list.entries == 1 and module.list.entries[1].kind == "food"
    and module.view.mask == 0 and module.list.thresholdAt == now+120,
    "food did not schedule its advance warning")
before = foodReads
FireNext()
assert(module.view.mask == 1 and foodReads == before,
    "food warning rescanned auras at the threshold")
module:Disable()
foodAura = { spellId=104280, icon=133950, auraInstanceID=556,
    expirationTime=now+120, duration=120 }
auras[104280] = foodAura
module.active = true
module:Enable()
assert(module.view.mask == 0 and module.list.thresholdAt == nil and not ThresholdPending(),
    "short eating aura was incorrectly treated as expiring food")
module:Disable()
-- S18-K1: without the setting the entry check uses the catalog's five minutes
-- as the threshold does, not zero (which would warn at once for this aura).
module.config.remindBeforeMinutes = nil
module.active = true
module:Enable()
assert(module.view.mask == 0 and module.list.thresholdAt == nil and not ThresholdPending(),
    "a profile without the advance warning treated a short eating aura as expiring food")
module:Disable()
module.config.remindBeforeMinutes = 5
auras[104280] = nil

-- A food aura learned from a UNIT_AURA delta by its icon, whose spell ID is
-- not in FOOD_AURAS, survives combat end, zone changes and full updates: a
-- rescan re-checks it by spell ID instead of forgetting it.
local learnedFood = { spellId=990001, icon=136000, auraInstanceID=700 }
module.active = true
module:Enable()
assert(#module.list.entries == 1 and module.list.entries[1].kind == "food" and module.view.mask == 1,
    "missing food did not show its reminder")
auras[990001] = learnedFood
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras={ learnedFood } })
assert(module.view.mask == 0 and module.food.ids[700], "a food aura learned by icon did not hide the reminder")
eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
assert(module.view.mask == 0 and module.food.ids[700],
    "combat end forgot a food aura whose spell ID is not in the list (false Food reminder)")
for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
    eventFrame.OnEvent(eventFrame, event)
    assert(module.view.mask == 0 and module.food.ids[700], event .. " forgot a food aura learned by icon")
end
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 0 and module.food.ids[700], "a full aura update forgot a food aura learned by icon")
-- A recreated food aura gets a new instance ID without ever using an
-- instance-ID lookup; the next removal must address the new ID.
local replacedFood = { spellId=990001, icon=136000, auraInstanceID=702 }
auras[990001] = replacedFood
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 0 and module.food.ids[702] and not module.food.ids[700],
    "a food aura with a new instance ID kept its old key")
auras[990001] = learnedFood
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate=true })
assert(module.view.mask == 0 and module.food.ids[700] and not module.food.ids[702],
    "the food snapshot did not follow a second instance-ID change")
-- An update of the learned aura refreshes it in place.
learnedFood.expirationTime, learnedFood.duration = now + 3000, 3600
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { updatedAuraInstanceIDs={ 700 } })
assert(module.view.mask == 0 and module.food.ids[700] and module.food.ids[700].expirationTime == now + 3000,
    "an updated food aura learned by icon was dropped or kept stale timing")
-- A restricted re-check is unknown, never missing, and keeps the aura.
auras[990001] = { secret=true }
eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
assert(module.view.mask == 0 and module.food.ids[700], "a restricted food re-check created a false reminder")
-- Food that ran out in combat (no aura listener then) is dropped by the re-check.
auras[990001] = nil


eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
assert(module.view.mask == 1 and not module.food.ids[700], "an expired learned food aura was kept")
module:Disable()
-- After a reload nothing is learned yet: the targeted lookup by the listed
-- Well Fed spell name finds a variant whose spell ID is not in the list.
local renamedFood = { spellId=990002, icon=133950, auraInstanceID=701 }
namedAuras["Well Fed"], auras[990002] = renamedFood, renamedFood
module.active = true
module:Enable()
assert(module.view.mask == 0 and module.food.ids[701], "an unlisted Well Fed aura was not found after a reload")
namedAuras["Well Fed"], auras[990002] = nil, nil
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs={ 701 } })
assert(module.view.mask == 1 and not next(module.food.ids), "a removed Well Fed aura kept the food satisfied")
module:Disable()
-- Food auras are followed only while the list has the food reminder: back in
-- the list it reads them again, whether or not another entry kept the listener.
for _, other in ipairs({ "", "777" }) do
    local fed = { spellId=104280, icon=133950, auraInstanceID=702 }
    local function Shown() return module.view.buttons[#module.list.entries].shown end
    local function Food(on) module.config.autoFood = on; module:Refresh() end
    auras[104280], module.config.spellIDs = fed, other
    module.active = true
    module:Enable()
    assert(not Shown(), "Well Fed did not hide the food reminder")
    Food(false)
    auras[104280] = nil
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { removedAuraInstanceIDs={ 702 } })
    Food(true)
    assert(Shown(), "the food reminder came back with the Well Fed buff that was gone")
    Food(false)
    auras[104280] = fed
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras={ fed } })
    Food(true)
    assert(not Shown(), "the food reminder came back without the new Well Fed buff")
    module:Disable()
end
auras[104280], module.config.spellIDs = nil, ""
-- With "instances only", no rescan runs in the open world; a food aura eaten
-- there is still learned and still counts after entering a dungeon.
module.config.instancesOnly = true
module.active = true
module:Enable()
assert(module.view.mask == 0 and module.food.known == nil, "the open world ran a food scan under instances only")
eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { addedAuras={ learnedFood } })
auras[990001] = learnedFood
GetInstanceInfo = function() return "Dungeon", "party" end
eventFrame.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
assert(module.view.mask == 0 and module.food.ids[700],
    "a food aura learned before the first rescan was forgotten on entering an instance")
module:Disable()
GetInstanceInfo = function() return "World", "none" end
module.config.instancesOnly = false
auras[990001] = nil

-- A preferred supported item wins when stocked, falls back when depleted,
-- and an empty category stays as an inert restock reminder.
module.config = { classBuff=false, spellIDs="", items="", mainHandItem="", offHandItem="",
    autoFlask=true, restockNotice=true, flaskChoice="241325", instancesOnly=false,
    hideMounted=true, size=38, spacing=5, columns=6, borderColor="e8b855", point=1, x=0, y=0,
    remindBeforeMinutes=5, keystoneCover=3, keystoneMinutes=30, countFont="test-face", countSize=17, countPosition=1, countX=3, countY=-4 }
NS.Client.modernEquipment = true
inventory = { [241324]=3, [241325]=2 }
auras = {}
module.active = true
module:Enable()
assert(module.list.entries[1].id == 241325 and module.view.buttons[1].count.fontSize == 17,
    "preferred stocked flask or count styling was ignored")
inventory[241325] = 0
eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
assert(module.list.entries[1].id == 241324 and not module.list.entries[1].restock,
    "depleted preferred flask did not fall back")
inventory[241324] = 0
eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
assert(module.list.entries[1].id == 241325 and module.list.entries[1].restock and module.view.mask == 1
    and module.view.buttons[1].attributes["*type1"] == nil and module.view.buttons[1].attributes["*item1"] == nil
    and module.view.buttons[1].icon.desaturated and module.view.buttons[1].count.text == "0",
    "out-of-stock category must be a gray, non-actionable reminder")
module.view.buttons[1]:OnEnter()
assert(table.concat(GameTooltip.lines, " "):find("restock", 1, true), "restock tooltip did not explain the disabled action")
inventory[241325] = 4
eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
assert(not module.list.entries[1].restock and module.view.buttons[1].attributes["*item1"] == "item:241325"
    and not module.view.buttons[1].icon.desaturated, "restocking did not restore the secure click action")
AssertQuietCompile("preferred consumable selection")

-- Pre-key warning uses the longer threshold only before the run; one native
-- challenge edge changes the policy without rescanning the aura.
local challengeActive = false
DifficultyUtil = { ID={ DungeonTimewalker=24, RaidTimewalker=33 } }
GetInstanceInfo = function() return "Dungeon", "party", 23 end
GetDifficultyInfo = function() return "Mythic", "party", false, false, false, true end
C_ChallengeMode = { IsChallengeModeActive=function() return challengeActive end }
auras[1235110] = { spellId=1235110, auraInstanceID=801, expirationTime=now+1200, duration=3600 }
eventFrame.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
assert(module.view.mask == 1 and private.BuffReminders.Threshold(module) == 1800,
    "pre-key threshold did not show a buff that expires during the configured run time")
for _, minutes in ipairs({ 60, 90 }) do
    module.config.keystoneMinutes = minutes
    module:Refresh()
    assert(module.view.mask == 1, "one-hour buff must warn for a longer pre-key requirement")
end
module.config.keystoneMinutes = 30
module:Refresh()
before = auraReads
challengeActive = true
eventFrame.OnEvent(eventFrame, "CHALLENGE_MODE_START")
assert(module.view.mask == 0 and auraReads == before and private.BuffReminders.Threshold(module) == 300,
    "key start did not restore the normal threshold without an aura scan")
challengeActive = false
eventFrame.OnEvent(eventFrame, "CHALLENGE_MODE_COMPLETED")
assert(private.BuffReminders.Threshold(module) == 300, "completed key was treated as a new pre-key lobby")
eventFrame.OnEvent(eventFrame, "CHALLENGE_MODE_RESET")
assert(private.BuffReminders.Threshold(module) == 1800, "reset did not restore pre-key preparation")
module.config.showDungeonMythic = false
module:Refresh()
assert(module.view.mask == 0, "content visibility did not hide reminders")
module.config.showDungeonMythic = true

-- Readycheck mana is evaluated once at the check. No aura or inventory work
-- is necessary, and entering combat cancels the one temporary warning timer.
module.config.readyCheckMana, module.config.readyCheckManaPercent = true, 80
module.config.readyCheckDuration = 10
IsInRaid = function() return false end
GetNumSubgroupMembers = function() return 0 end
UnitGroupRolesAssigned = function() return "HEALER" end
UnitPower = function() return 50 end
UnitPowerMax = function() return 100 end
module:Refresh()
before = auraReads
eventFrame.OnEvent(eventFrame, "READY_CHECK")
assert(module.readyCheck.label.shown and module.readyCheck.label.text:find("50%%")
    and auraReads == before and ReadyNotePending(), "readycheck low-mana warning failed")
do
    local c = module.config
    local oldPoint,oldY,oldTarget=c.point,c.y,c.anchorTarget
    local label = module.readyCheck.label
    local original = label.SetPoint
    function label:SetPoint(...) self.lastPoint = { ... } end
    local oldIssues, oldRead, oldWidth = c.readyCheckIssues, S.ReadyCheckPreparation, UIParent.GetWidth
    function label:SetWordWrap(wrap) self.wrap=wrap end
    local oldNames, oldPower = c.readyCheckRaidBuffNames, UnitPower
    S.ReadyCheckPreparation = function() return nil end
    for _, names in ipairs({ false, true }) do
        c.readyCheckMana, c.readyCheckIssues, c.readyCheckRaidBuffNames = true, true, false
        module:Refresh()
        eventFrame.OnEvent(eventFrame, "READY_CHECK")
        assert(label.shown and label.text:find("50%%") and ReadyNotePending())
        c.readyCheckMana, c.readyCheckIssues, c.readyCheckRaidBuffNames = false, not names, names
        module:Refresh()
        assert(eventFrame.events.READY_CHECK and not label.shown and not ReadyNotePending(),
            "another ready check listener kept disabled mana visible")
    end
    c.readyCheckMana, c.readyCheckIssues, c.readyCheckRaidBuffNames = true, true, oldNames
    UnitPower = function() return 20 end
    S.ReadyCheckPreparation = function() return "Low durability" end
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    assert(label.text:find("20%%") and label.color[2] < .5 and label.text:find("Low durability"))
    local wait = module.context.timers[private.BuffReminders.HideReadyCheck]
    local due, duration = wait.due, c.readyCheckDuration
    c.readyCheckCriticalColor, c.readyCheckColor = "0000ff", "00ff00"
    module:Refresh()
    assert(label.color[1] == 0 and label.color[3] == 1 and wait.due == due, "live mana recolor lost the critical state")
    c.readyCheckMana, c.readyCheckDuration = false, duration + 1
    S.ReadyCheckPreparation = function() error("refresh resampled the ready check") end
    module:Refresh()
    assert(label.shown and label.text == "Ready check\nLow durability" and label.color[2] > .5 and wait.due == due,
        "disabling mana lost, recolored or restarted the remaining preparation note")
    assert(label.color[1] == 0 and label.color[2] == 1, "the preparation note inherited the critical color")
    c.readyCheckCriticalColor, c.readyCheckColor = nil, nil
    c.readyCheckMana, c.readyCheckDuration, UnitPower = true, duration, oldPower
    S.ReadyCheckPreparation=function() return "Missing buffs\nLow durability" end
    UIParent.GetWidth=function() return 2560 end
    c.point,c.y,c.anchorTarget=3,-8,""
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    local pos=module.readyCheck.label.lastPoint
    assert(pos[1]=="TOPRIGHT" and pos[2]==UIParent and pos[3]=="TOP" and pos[4]<=-204 and pos[4]>=-212
        and pos[5]<=-146, "top reminder cropped the ready check or covered the quest lane")
    UIParent.GetWidth=function() return 1024 end
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    pos=label.lastPoint
    assert(label.wrap and pos[1]=="TOP" and pos[2]==UIParent and pos[4]==0 and pos[5]<=-215,
        "narrow ready check covers the raid column")
    c.readyCheckIssues, S.ReadyCheckPreparation, UIParent.GetWidth=oldIssues, oldRead, oldWidth
    c.y=-270
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    pos=module.readyCheck.label.lastPoint
    assert(pos[1]=="BOTTOM" and pos[2]==module.view.host, "custom placement lost")
    label.SetPoint=original
    c.point,c.y,c.anchorTarget=oldPoint,oldY,oldTarget
end
-- 12.2 PTR returns secret current mana even outside combat. Only Blizzard
-- evaluates the threshold. Neither its alpha nor percentage is readable.
local oldCurve, oldConstants, oldPowerPercent, oldTypes = C_CurveUtil, CurveConstants, UnitPowerPercent, Enum.LuaCurveType
Enum.LuaCurveType = { Step=1 }
C_CurveUtil = { CreateCurve=function()
    local curve = {}
    function curve:SetType(t) self.kind = t end
    function curve:AddPoint(x,y) self[#self+1] = {x,y} end
    return curve
end }
CurveConstants = { ScaleTo100 = {} }
local samples, gates, scales = {}, {}, {}
UnitPowerPercent = function(unit, kind, unmodified, curve)
    assert(kind == Enum.PowerType.Mana and not unmodified and not combat, "wrong or in-combat mana sample")
    local token = Secrets.New("number")
    rawset(token, "secret", true)
    if curve == CurveConstants.ScaleTo100 then
        scales[unit] = token
    else
        assert(curve.kind == Enum.LuaCurveType.Step and #curve == 2 and curve[1][1] == 0 and curve[1][2] == 1
            and curve[2][1] == module.config.readyCheckManaPercent / 100 and curve[2][2] == 0,
            "wrong ready check threshold curve")
        gates[unit] = token
        samples[unit] = curve
    end
    return token
end
do
    local hidden = Secrets.New("number")
    rawset(hidden, "secret", true)
    UnitPower = function() return hidden end
    module.config.readyCheckManaPercent = 91
    local stop = Secrets.Watch(root .. "/MSUF_Suite_BuffReminders/Preparation.lua", { strict = true })
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    local note = module.readyCheck.manaLabels and module.readyCheck.manaLabels[1]
    assert(note and note.shown and scales.player and gates.player and rawequal(note.alpha,gates.player)
        and rawequal(note.args[1],scales.player) and ReadyNotePending(), "protected personal mana never reached the ready check")
    assert(not module.readyCheck.label.shown, "protected mana was painted as a public number")
    local oldIssues, oldRead = module.config.readyCheckIssues, S.ReadyCheckPreparation
    module.config.readyCheckMana, module.config.readyCheckIssues = false, true
    S.ReadyCheckPreparation = function() return nil end
    module:Refresh()
    assert(not note.shown and not ReadyNotePending(), "disabled protected mana row or timer survived refresh")
    module.config.readyCheckMana = true
    S.ReadyCheckPreparation = function() return "Missing buffs" end
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    assert(note.shown and module.readyCheck.label.shown)
    module.config.readyCheckMana = false
    module:Refresh()
    assert(not note.shown and module.readyCheck.label.shown and ReadyNotePending(),
        "removing protected mana also removed preparation")
    module.config.readyCheckMana, module.config.readyCheckIssues, S.ReadyCheckPreparation = true, oldIssues, oldRead
    local first = samples.player
    module.config.readyCheckManaPercent = 80
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    assert(samples.player ~= first and rawequal(note.alpha,gates.player), "changed threshold did not replace the native curve")
    local due = now + module.config.readyCheckDuration
    for _, timer in ipairs(scheduled) do
        if not timer.fired and timer.due == due then
            now, timer.fired = due, true
            timer.callback()
        end
    end
    assert(not note.shown and not ReadyNotePending(), "protected mana note outlived its duration")
    local previous = gates.player
    UnitPowerMax = function() return 0 end
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    assert(rawequal(previous, gates.player) and not note.shown and not ReadyNotePending(),
        "secret power with no mana pool produced a warning")
    UnitPowerMax = function() return 100 end
end
-- A ready check in a manually formed party must check the opted-in
-- player's own mana regardless of assignment or current specialization.
UnitPower = function() return 25 end
for _, role in ipairs({ "NONE", "DAMAGER", "TANK" }) do
    UnitGroupRolesAssigned = function() return role end
    eventFrame.OnEvent(eventFrame, "READY_CHECK")
    assert(module.readyCheck.label.shown and module.readyCheck.label.text:find("25%%"),
        "missing personal 25% mana warning for " .. role)
end
UnitPowerMax = function() return 0 end
eventFrame.OnEvent(eventFrame, "READY_CHECK")
assert(not module.readyCheck.label.shown, "a character with no mana pool got a warning")
UnitPowerMax = function() return 100 end
-- The mana switch works without the live aura roster or raid-assist permissions.
do
    local oldSpec, oldBuild, oldMount = C_SpecializationInfo, NS.Client.ForeverBuild, IsMounted
    local oldDead, oldCombat = UnitIsDeadOrGhost, NS.InCombat
    local oldHeight, oldWidth = UIParent.GetHeight, UIParent.GetWidth
    local oldPoint, oldY, oldAnchor = module.config.point, module.config.y, module.readyCheck.label.SetPoint
    local c, role, power, raid, members, reads = module.config, "NONE", 69, false, {}, 0
    local label = module.readyCheck.label
    local function Check()
        assert(eventFrame.events.READY_CHECK, "mana alone lost the ready check event")
        eventFrame.OnEvent(eventFrame, "READY_CHECK", "Leader", 30)
        return label.shown and label.text or ""
    end
    c.readyCheckManaPercent = 70
    C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return 257, nil, nil, nil, "HEALER" end }
    IsInRaid = function() return raid end
    GetNumSubgroupMembers = function() assert(not raid) return 4 end
    GetNumGroupMembers = function() assert(raid) return 8 end
    UnitIsUnit = function(unit) return members[unit].me == true end
    UnitExists = function(unit) return unit == "player" or not members[unit].gone end
    UnitIsConnected = function(unit) return unit == "player" or not members[unit].offline end
    UnitIsDeadOrGhost = function(unit) return unit ~= "player" and members[unit].dead == true end
    UnitGroupRolesAssigned = function(unit)
        if unit == "player" then return role end
        return members[unit].role or "HEALER"
    end
    UnitPower = function(unit, kind)
        reads = reads + 1
        assert(kind == Enum.PowerType.Mana)
        if unit == "player" then return power end
        return assert(members[unit].power, "read ineligible healer " .. unit)
    end
    UnitPowerMax = function(unit) return unit == "player" and 100 or members[unit].maximum or 100 end
    GetUnitName = function(unit) return members[unit].name end
    members = { party1={role="DAMAGER"}, party2={role="TANK"}, party3={offline=true}, party4={name="Full",power=70} }
    assert(Check():find("69%%"), "own healer without a group role missed the ready check")
    power = 70
    assert(Check() == "" and not ReadyNotePending(), "mana at the exact threshold warned")
    power = 20
    NS.Client.isForever, NS.Client.modernEquipment = true, false
    NS.Client.ForeverBuild = function() return "restoDruid" end
    assert(Check():find("20%%"), "Forever healer without a role missed the ready check")
    NS.Client.ForeverBuild = function() return "shadow" end
    assert(Check():find("20%%"), "own mana was gated by a Forever talent build")
    NS.Client.isForever, NS.Client.modernEquipment = false, true
    C_SpecializationInfo, role = oldSpec, "DAMAGER"
    members.party1 = {name="Vale",power=15,maximum=50}
    local note = Check()
    assert(note:find("20%%") and note:find("Vale") and note:find("30%%") and not note:find("Full") and label.color[2] < .5,
        "party healer missing for a non-healer")
    raid, role, power = true, "HEALER", 62
    members = {raid1={me=true}, raid2={name="Nora",power=41}, raid3={dead=true}, raid4={name="Zia",power=8},
        raid5={name="Hidden",power={secret=true}}, raid6={role={secret=true}}, raid7={gone=true}, raid8={name="Zero",power=0,maximum=0}}
    note = Check()
    assert(note:find("62%%") and note:find("Nora") and note:find("41%%") and note:find("Zia")
        and note:find("8%%") and not note:find("Hidden") and not note:find("Zero"), "raid mana list was incomplete")
    assert(note:find("Zia") < note:find("Nora") and label.color[2] < .5, "lowest mana was not prominent")
    local native = module.readyCheck.manaLabels[1]
    assert(native.shown and gates.raid5 and rawequal(native.alpha,gates.raid5) and native.args[1]=="Hidden"
        and rawequal(native.args[2],scales.raid5), "protected healer did not get a separate native threshold")
    members.raid2 = {name={secret=true}, power=0}
    members.raid4.maximum = {secret=true}
    power = {secret=true}
    note = Check()
    assert(note:find("Healer  0%%") and not note:find("Zia"), "one unreadable value broke another healer's warning")
    local rows = module.readyCheck.manaLabels
    assert(rawequal(native.alpha,gates.player) and rows[2].shown and rawequal(rows[2].alpha,gates.raid4)
        and rows[3].shown and rawequal(rows[3].alpha,gates.raid5), "other protected healer lost")
    for i = 2, 8 do members["raid" .. i] = {name="Name" .. i, power=70-i} end
    c.point, c.y = 2, -145
    UIParent.GetHeight, UIParent.GetWidth = function() return 768 end, function() return 1024 end
    function label:SetPoint(...) self.lastPoint = { ... } end
    function label:GetStringHeight() return 120 end
    note = Check()
    local pos = label.lastPoint
    assert(pos[1] == "BOTTOM" and pos[2] == UIParent and pos[3] == "CENTER" and pos[5] >= 68,
        "long healer list overlaps the ready check dialog")
    c.point, c.y, label.SetPoint = oldPoint, oldY, oldAnchor
    UIParent.GetHeight, UIParent.GetWidth = oldHeight, oldWidth
    assert(note:find("Name8") and not note:find("Name2") and note:find("+1", 1, true), "large raid lost lowest mana or overflow count")
    members.raid8, power = {name="Nora",power=41}, 62
    IsMounted = function() return true end
    private.BuffReminders.HideReadyCheck(module)
    assert(Check():find("Nora"), "mount hid the one-shot mana warning")
    assert(not native.shown and not module.readyCheck.manaLabels[2].shown, "stale protected rows survived another check")
    c.showDungeonMythic = false
    private.BuffReminders.HideReadyCheck(module)
    assert(Check() == "", "excluded area showed the mana warning")
    c.showDungeonMythic, IsMounted = true, oldMount
    NS.InCombat = function() return true end
    reads = 0
    assert(Check() == "" and reads == 0, "combat start read healer mana before lockdown")
    NS.InCombat = oldCombat
    c.readyCheckMana, c.readyCheckIssues = false, true
    S.ReadyCheckPreparation = function() return nil end
    assert(Check() == "" and reads == 0, "disabled healer check still read mana")
    c.readyCheckMana, c.readyCheckIssues, S.ReadyCheckPreparation = true, nil, nil
    NS.Client.ForeverBuild, c.readyCheckManaPercent = oldBuild, 80
    UnitIsConnected, UnitExists, UnitIsDeadOrGhost, UnitIsUnit = nil, nil, oldDead, nil
    GetUnitName, GetNumGroupMembers = nil, nil
    IsInRaid, GetNumSubgroupMembers = function() return false end, function() return 0 end
    UnitPower, UnitPowerMax = function() return 10 end, function() return 100 end
end
UnitGroupRolesAssigned = function() return "HEALER" end
eventFrame.OnEvent(eventFrame, "READY_CHECK")
assert(ReadyNotePending(), "the low-mana note did not wait to hide")
UnitPower = function() return { secret=true } end
eventFrame.OnEvent(eventFrame, "READY_CHECK")
assert(module.readyCheck.manaLabels[1].shown, "protected warning missing before combat")
combat = true
eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
assert(not module.readyCheck.label.shown and not module.readyCheck.manaLabels[1].shown and not ReadyNotePending()
    and not eventFrame.events.READY_CHECK and not eventFrame.events.CHALLENGE_MODE_START,
    "combat kept preparation listeners or the warning timer running")
combat = false
eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
assert(eventFrame.events.READY_CHECK and not module.readyCheck.label.shown and not ReadyNotePending(),
    "combat end replayed the old warning or did not rearm the next check")
module:Disable()
do
    -- Exercise the real notice, event registration and scheduler. Secret
    -- health is passed through to the label without arithmetic or tests.
    local function CheckRecovery()
        local oldKnown, oldHealth, oldClient = knownSpell, UnitHealthPercent, NS.Client.isForever
        local oldUsable, oldCooldown = C_Spell.IsSpellUsable, C_Spell.GetSpellCooldown
        local oldPublicField, oldNumber, oldText = S.PublicField, S.Finite, S.PublicText
        S.PublicField = function(t, k) if S.Public(t) and t and S.Public(t[k]) then return t[k] end end
        S.Finite = function(v) return S.Public(v) and type(v) == "number" and v == v end
        S.PublicText = function(v) return S.Public(v) and type(v) == "string" and v or nil end
        local api = private.BuffReminders
        local secret, cooldown, reads = Secrets.New("number"), { duration = 0 }, 0
        rawset(secret, "secret", true)
        NS.Client.isForever = false
        knownSpell = function(id) return id == 1231411 end
        C_Spell.IsSpellUsable = function(id) assert(id == 1231411); return true end
        C_Spell.GetSpellCooldown = function(id) assert(id == 1231411); return cooldown end
        UnitHealthPercent = function(unit, unmodified, curve)
            assert(unit == "player" and not unmodified and not combat)
            assert(curve.kind == Enum.LuaCurveType.Step and curve[1][2] == 1
                and curve[2][1] == .65 and curve[2][2] == 0)
            reads = reads + 1
            return secret
        end
        module.active, module.config.recuperate, module.config.recuperatePercent = true, true, 65
        api.SyncSpecialEvents(module, function() end)
        api.SpecialText(module, true)
        local state = assert(module.notices.recuperate)
        assert(state.label.shown and rawequal(state.label.alpha, secret) and reads == 1)
        assert(eventFrame.events.UNIT_HEALTH == "player" and eventFrame.events.UNIT_MAXHEALTH == "player")
        cooldown = { startTime = now, duration = 1.5 }
        local waits = #scheduled
        eventFrame.OnEvent(eventFrame, "SPELL_UPDATE_COOLDOWN")
        eventFrame.OnEvent(eventFrame, "SPELL_UPDATE_USABLE")
        assert(not state.label.shown and #scheduled == waits + 1, "GCD work was not coalesced")
        local wake = scheduled[waits + 1]
        now, cooldown, wake.fired = wake.due, { duration = 0 }, true
        wake.callback()
        assert(state.label.shown and reads == 2, "no recovery reminder after a silent cooldown expiry")
        cooldown = { duration = secret }
        eventFrame.OnEvent(eventFrame, "SPELL_UPDATE_COOLDOWN")
        assert(not state.label.shown and not state.due, "hidden cooldown treated as ready")
        cooldown = { startTime = now, duration = 2 }
        eventFrame.OnEvent(eventFrame, "SPELL_UPDATE_COOLDOWN")
        assert(state.due)
        module.listen.suspended = true
        api.SyncSpecialEvents(module, function() end)
        assert(not state.due and not state.label.shown and not eventFrame.events.UNIT_HEALTH
            and not eventFrame.events.SPELL_UPDATE_USABLE and not eventFrame.events.SPELL_UPDATE_COOLDOWN)
        module.config.recuperate, module.config.recuperatePercent, module.listen.suspended = nil, nil, false
        knownSpell, UnitHealthPercent, NS.Client.isForever = oldKnown, oldHealth, oldClient
        C_Spell.IsSpellUsable, C_Spell.GetSpellCooldown = oldUsable, oldCooldown
        S.PublicField, S.Finite, S.PublicText = oldPublicField, oldNumber, oldText
    end
    CheckRecovery()
end
C_CurveUtil, CurveConstants, UnitPowerPercent, Enum.LuaCurveType = oldCurve, oldConstants, oldPowerPercent, oldTypes
UnitPower = function() return 10 end
assert(not eventFrame.events.READY_CHECK and not eventFrame.events.CHALLENGE_MODE_START, "disable leaked preparation events")

-- Alert identity is independent of positions and event count. Pulse runs in
-- the animation engine, and disappearing/disable stops its animation.
local sounds = 0
SOUNDKIT = { RAID_WARNING=1, READY_CHECK=2, IG_QUEST_LOG_OPEN=3 }
PlaySound = function(id, channel) assert(id == 1 and channel == "Dialog"); sounds = sounds + 1 end
local BR = private.BuffReminders
-- Owners of the function-level checks get the module's state tables; every
-- one of them is checked for undeclared fields at the end.
local owners = { module }
local function Owner(fields)
    local owner = BR.NewState(fields)
    owners[#owners + 1] = owner
    return owner
end
do
    local originalForever, originalClass, originalKnown = NS.Client.isForever, UnitClass, knownSpell
    local class = "WARLOCK"
    local owner = Owner({ config = { classReminders = false, spellIDs = "", items = "", classSoulLink = true, classFearWard = true } })
    local function Targeted()
        for _, entry in ipairs(BR.BuildEntries(owner)) do
            if entry.auraUnit then return entry end
        end
    end
    UnitClass = function() return class, class end
    knownSpell = function(id) return id == 19028 or id == 6346 end
    NS.Client.isForever = true
    local soul = assert(Targeted(), "Forever Warlock's opt-in Soul Link did not compile")
    assert(soul.id == 19028 and soul.aura == 25228 and soul.auraUnit == "pet" and soul.unit == "player",
        "Soul Link observes the pet aura but must cast on the owner")
    owner.config.classSoulLink = false
    assert(not Targeted(), "the Soul Link opt-out or pooled target reset failed")
    class = "PRIEST"
    local ward = assert(Targeted(), "Forever Priest's opt-in Fear Ward did not compile")
    assert(ward.id == 6346 and ward.aura == 6346 and ward.auraUnit == "focus" and ward.unit == "focus",
        "Fear Ward must observe and cast on the designated focus")
    NS.Client.isForever = false
    assert(not Targeted(), "an imported Forever reminder must not compile on Retail")
    NS.Client.isForever, UnitClass, knownSpell = originalForever, originalClass, originalKnown
end

local alertOwner = Owner({ config={ reminderSound=2, reminderSoundChannel=3, reminderGlow=3,
    reminderGlowColor="ff0000" } })
local alertButton = { border=Widget() }
alertOwner.view.buttons = { alertButton }
local alertEntry = { kind="spell", id=1459 }
BR.AlertTransition(alertOwner, alertButton, alertEntry, true)
BR.PlayReminderAlert(alertOwner)
assert(sounds == 1 and alertButton.alertPulse.playing, "new reminder did not sound/pulse")
BR.AlertTransition(alertOwner, alertButton, alertEntry, true)
BR.PlayReminderAlert(alertOwner)
assert(sounds == 1, "unchanged reminder repeated its sound")
BR.AlertTransition(alertOwner, alertButton, alertEntry, false)
assert(not alertButton.alertPulse.playing, "hidden reminder kept its pulse running")
BR.AlertTransition(alertOwner, alertButton, alertEntry, true)
BR.PlayReminderAlert(alertOwner)
assert(sounds == 2, "reappearing reminder did not alert")
-- A visible reminder keeps its running pulse: further mask changes neither
-- restart it nor build identity strings.
do
    local group = alertButton.alertPulse
    local plays, stops = 0, 0
    local play, stop = group.Play, group.Stop
    group.Play = function(self) plays = plays + 1; return play(self) end
    group.Stop = function(self) stops = stops + 1; return stop(self) end
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 500 do BR.AlertTransition(alertOwner, alertButton, alertEntry, true) end
    local grown = collectgarbage("count") - before
    collectgarbage("restart")
    assert(plays == 0 and stops == 0 and group.playing, "an unchanged reminder restarted its pulse")
    assert(grown < 1, "unchanged alert transitions allocated " .. grown .. " KB")
    group.Play, group.Stop = play, stop
    -- The identity is compared field by field; no string is built for it.
    local concats = 0
    local counted = { kind = "spell", id = setmetatable({}, { __concat = function()
        concats = concats + 1
        return "id"
    end }) }
    for _ = 1, 3 do BR.AlertTransition(alertOwner, alertButton, counted, true) end
    assert(concats == 0, "an alert transition built an identity string")
    BR.AlertTransition(alertOwner, alertButton, alertEntry, true)
    alertOwner.view.newAlert = nil
end
BR.StopReminderAlerts(alertOwner)
assert(not alertButton.alertPulse.playing and alertButton.alertKind == nil and alertButton.alertID == nil,
    "alert teardown leaked")
-- Removing the first visible reminder shifts the surviving one onto another
-- pooled button without replaying the new-reminder sound; a genuinely new
-- reminder still plays once.
do
    local savedInv, savedAuras, savedSound, savedChan = inventory, auras, module.config.reminderSound, module.config.reminderSoundChannel
    local savedFlask, savedRune, savedFood, savedWeapon, savedClass, savedRestock = module.config.autoFlask, module.config.autoRune,
        module.config.autoFood, module.config.autoWeapon, module.config.classBuff, module.config.restockNotice
    inventory, auras = { [241324] = 1, [259085] = 1 }, {}
    module.config.autoFlask, module.config.autoRune, module.config.restockNotice = true, true, false
    module.config.autoFood, module.config.autoWeapon, module.config.classBuff = false, false, false
    module.config.reminderSound, module.config.reminderSoundChannel = 2, 3
    module.active = true
    local beforeSounds = sounds
    module:Enable()
    assert(sounds == beforeSounds + 1 and #module.list.entries == 2,
        "initial flask + rune batch did not play one sound")
    inventory[241324] = nil
    eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
    assert(#module.list.entries == 1 and module.list.entries[1].id == 259085 and module.view.buttons[1].shown,
        "surviving rune did not shift to button 1")
    assert(sounds == beforeSounds + 1,
        "removing the first reminder replayed the sound for the surviving one")
    module.config.autoWeapon = true
    inventory[243733] = 1
    enchant[16] = nil
    module:Refresh()
    assert(sounds == beforeSounds + 2, "adding a genuinely new reminder did not play one sound")
    module:Disable()
    module.active = false
    inventory, auras, module.config.reminderSound, module.config.reminderSoundChannel = savedInv, savedAuras, savedSound, savedChan
    module.config.autoFlask, module.config.autoRune = savedFlask, savedRune
    module.config.autoFood, module.config.autoWeapon, module.config.classBuff, module.config.restockNotice = savedFood, savedWeapon, savedClass, savedRestock
end

-- Group coverage uses eligible roster members and targeted aura reads. An
-- invisible/disconnected unit and a restricted lookup cannot imply absence.
do
    local roster={ player="MAGE", party1="PRIEST", party2="WARRIOR" }
    local groupAuras={player=true,party1=false,party2=false}
    local invisible={party2=true}
    local reads=0
    UnitClass=function(unit) return roster[unit],roster[unit] end
    knownSpell=function(id) return id==1459 end
    IsInRaid=function() return false end
    GetNumSubgroupMembers=function() return 2 end
    GetNumGroupMembers=function() return 0 end
    UnitIsUnit=function(unit,other) return unit==other end
    UnitExists=function(unit) return roster[unit]~=nil end
    UnitIsConnected=function() return true end
    UnitIsVisible=function(unit) return not invisible[unit] end
    UnitIsDeadOrGhost=function() return false end
    C_Secrets={ShouldAurasBeSecret=function() return false end,
        ShouldSpellAuraBeSecret=function() return C_Secrets.ShouldAurasBeSecret() end,
        GetSpellAuraSecrecy=function() return Enum.SecrecyLevel.ContextuallySecret end}
    C_UnitAuras.GetUnitAuraBySpellID=function(unit)
        reads=reads+1
        return groupAuras[unit] and {} or nil
    end
    local owner=Owner({config={groupBuff=true,classBuff=true,otherClassBuffs=true}})
    BR.GroupRoster(owner)
    assert(owner.group.classes.PRIEST and owner.group.classes.WARRIOR,"roster class coverage missing")
    BR.RefreshGroup(owner)
    local entry={}
    assert(not BR.GroupPresent(owner,entry) and entry.missingCount==1,"invisible member was reported missing")
    local beforeReads=reads
    groupAuras.party1=true
    BR.RefreshGroup(owner,"party1")
    assert(BR.GroupPresent(owner,entry) and reads==beforeReads+1,"unit delta rescanned the roster")
    local reader=C_UnitAuras.GetUnitAuraBySpellID
    C_Secrets.ShouldAurasBeSecret=function() return true end
    C_UnitAuras.GetUnitAuraBySpellID=function() end
    BR.RefreshGroup(owner,"party1")
    assert(BR.GroupPresent(owner,entry),"a restricted aura lookup that returned nothing became false absence")
    C_Secrets.ShouldAurasBeSecret=function() return false end
    C_UnitAuras.GetUnitAuraBySpellID=reader
    C_Secrets.ShouldAurasBeSecret=function() return true end
    BR.RefreshGroup(owner)
    assert(BR.GroupPresent(owner,entry),"restricted group state became false absence")
    C_Secrets.ShouldAurasBeSecret=function() return false end
    knownSpell=function(id) return id==20707 end
    owner.config={soulstoneOnAlly=true}
    invisible.party2=nil
    local stoneSource
    C_UnitAuras.GetAuraDataBySpellName=function(unit,name,filter)
        assert(name=="Spell 20707" and filter=="HELPFUL|PLAYER")
        if unit=="party1" and stoneSource=="player" then return {sourceUnit=stoneSource} end
    end
    BR.RefreshGroup(owner)
    assert(owner.notices.soulstoneMissing,"missing own Soulstone not detected")
    stoneSource="party2"; BR.RefreshGroup(owner,"party1")
    assert(owner.notices.soulstoneMissing,"another Warlock's Soulstone incorrectly satisfied own reminder")
    stoneSource="player"; BR.RefreshGroup(owner,"party1")
    assert(owner.notices.soulstoneMissing==false,"own Soulstone on party member was not detected")
    -- A member out of sight (or offline, or dead) cannot hold a readable
    -- Soulstone: in a raid one such member must not silence the notice.
    stoneSource=nil; invisible.party2=true; BR.RefreshGroup(owner)
    assert(owner.notices.soulstoneMissing==true,"an out-of-sight member silenced the missing-Soulstone notice")
    stoneSource="player"; BR.RefreshGroup(owner,"party1")
    assert(owner.notices.soulstoneMissing==false,"own Soulstone beside an out-of-sight member was not detected")
    local restrictedGroup=C_Secrets.ShouldAurasBeSecret
    C_Secrets.ShouldAurasBeSecret=function() return true end
    stoneSource=nil; BR.RefreshGroup(owner)
    assert(owner.notices.soulstoneMissing==nil,"restricted aura data must not imply a missing Soulstone")
    C_Secrets.ShouldAurasBeSecret=restrictedGroup
end
do
    local owner=Owner({config={petPassiveWarning=true,healthstoneFromWarlock=true}})
    local oldForever, oldClass, oldKnown = NS.Client.isForever, UnitClass, knownSpell
    NS.Client.isForever, owner.config.foreverManaGem = true, true
    UnitClass = function() return "Mage","MAGE" end
    knownSpell = function(id) return id == 759 end
    inventory = { [5514]=0, [5513]=0, [8007]=0, [8008]=0 }
    BR.CompileManaGem(owner)
    BR.ReadBagNotices(owner)
    assert(owner.notices.missingGem, "mage without a gem")
    owner.view.host, owner.notices.petPassive = Widget(), true
    BR.SpecialText(owner,true)
    assert(owner.notices.text:find("Conjure a mana gem.",1,true) and owner.notices.text:find("Pet is set to passive.",1,true))
    owner.notices.petPassive = nil
    inventory[5514] = 1
    BR.ReadBagNotices(owner)
    assert(not owner.notices.missingGem, "mana agate ignored")
    owner.config.foreverManaGem = false
    BR.CompileManaGem(owner)
    inventory[5514] = 0
    BR.ReadBagNotices(owner)
    assert(not owner.notices.missingGem, "disabled gem warning")
    NS.Client.isForever, UnitClass, knownSpell = oldForever, oldClass, oldKnown
    owner.group.classes, owner.group.unitList, owner.view.host = {WARLOCK=true}, {"player", "party1"}, Widget()
    NUM_PET_ACTION_SLOTS=10
    UnitExists=function(unit) return unit=="pet" end
    UnitIsDeadOrGhost=function() return false end
    local passive=true
    GetPetActionInfo=function(index)
        if index==10 then return "PET_MODE_PASSIVE",nil,true,passive end
    end
    BR.ReadPet(owner)
    assert(owner.notices.petPassive,"active passive pet mode was not detected")
    passive={secret=true}
    BR.ReadPet(owner)
    assert(owner.notices.petPassive==nil,"secret pet reaction became a warning")
    inventory={[5512]=0,[224464]=0}
    owner.group.unitList={"player"}
    BR.ReadBagNotices(owner)
    assert(owner.notices.healthstoneMissing==nil,"solo Warlock received a group Healthstone notice")
    owner.group.unitList={"player", "party1"}
    BR.ReadBagNotices(owner)
    BR.SpecialText(owner,true)
    assert(owner.notices.healthstoneMissing and owner.notices.label.shown,"missing healthstone warning not shown")
    inventory[224464]=1
    BR.ReadBagNotices(owner)
    BR.SpecialText(owner,true)
    assert(not owner.notices.healthstoneMissing and not owner.notices.label.shown,"demonic healthstone did not satisfy reminder")
    owner.group.classes.WARLOCK=nil
    inventory[224464]=0
    BR.ReadBagNotices(owner)
    assert(not owner.notices.healthstoneMissing,"healthstone warning remained after Warlock left")
    NS.BuffReminderDemons={
        {key="demonImp",spells={688},family=23},
        {key="demonFelguard",spells={30146},family=29},
    }
    owner.config={demonChoiceWarning=true,demonImp=false,demonFelguard=true}
    UnitClass=function() return "Warlock","WARLOCK" end
    knownSpell=function(id) return id==688 or id==30146 end
    local family=23
    UnitCreatureFamily=function() return "Pet",family end
    BR.ReadPet(owner); assert(owner.notices.wrongDemon,"disallowed Imp did not warn")
    family=29; BR.ReadPet(owner); assert(owner.notices.wrongDemon==false,"a chosen Felguard warned")
    -- A family the check does not know (a cosmetic version) is never judged.
    family=104; BR.ReadPet(owner); assert(owner.notices.wrongDemon==nil,"an unrecognized demon family caused a warning")
    family={secret=true}; BR.ReadPet(owner); assert(owner.notices.wrongDemon==nil,"secret family caused a demon warning")
    knownSpell=function(id) return id==688 end
    family=23; BR.ReadPet(owner); assert(owner.notices.wrongDemon==nil,"unavailable allowed summon caused an impossible warning")
    -- One known summon of a chosen demon is enough: the spell checks stop
    -- there, and the list stops once the pet's demon is known as well.
    NS.BuffReminderDemons={
        {key="demonImp",spells={688},family=23},
        {key="demonVoidwalker",spells={697},family=16},
        {key="demonFelhunter",spells={691},family=15},
        {key="demonSayaad",spells={366222,712,713},family=17},
        {key="demonFelguard",spells={30146},family=29},
    }
    owner.config={demonChoiceWarning=true,demonImp=false}
    local spellChecks=0
    knownSpell=function(id) spellChecks=spellChecks+1; return id~=688 end
    for _,pet in ipairs({16,29}) do
        spellChecks=0; family=pet; BR.ReadPet(owner)
        assert(owner.notices.wrongDemon==false and spellChecks==1,
            "the demon check read "..spellChecks.." summon spells for family "..pet)
    end
    spellChecks=0; family=23; BR.ReadPet(owner)
    assert(owner.notices.wrongDemon==true and spellChecks==1,"a disallowed Imp did not warn after one summon check")
    local visited={}
    for index,demon in ipairs(NS.BuffReminderDemons) do
        NS.BuffReminderDemons[index]=setmetatable({},{__index=function(_,key)
            if key=="family" then visited[index]=true end
            return demon[key]
        end})
    end
    family=16; BR.ReadPet(owner)
    assert(owner.notices.wrongDemon==false and visited[2] and not visited[3],"the demon list went on after both answers were known")
end

-- Game IDs live in Data.lua only; the selection code reads them from there.
-- Food is found from the game's eating spells, never from an item list.
do
    for _, name in ipairs({ "Entries.lua", "Controller.lua", "Special.lua" }) do
        local file = assert(io.open(root .. "/MSUF_Suite_BuffReminders/" .. name, "rb"))
        local source = file:read("*a")
        file:close()
        for _, id in ipairs({ "1229741", "124640" }) do
            assert(not source:find(id, 1, true), name .. " holds the game ID " .. id .. " outside Data.lua")
        end
    end
    assert(BR.CAMP_BENEFITS == 1229741, "Data.lua lost the Camp Benefits spell")
    assert(BR.FOODS == nil, "food reminders read an item list again")
end

-- Retail and WoW Forever always have the APIs the module calls (GameTooltip
do
    local moves=0
    local owner=Owner({active=true,config={followCursor=true,cursorOffsetX=24,cursorOffsetY=24,point=1,x=0,y=0}})
    owner.view.mask, owner.view.shown, owner.view.host = 1, 1, Widget()
    owner.view.host.SetPoint=function() assert(not combat,"cursor moved a protected host in combat");moves=moves+1 end
    UIParent.GetEffectiveScale=function() return 2 end
    local cx,cy=100,200
    GetCursorPosition=function() return cx,cy end
    BR.SyncCursor(owner)
    assert(owner.cursor.driver.OnUpdate and moves==1)
    owner.cursor.driver.OnUpdate(owner.cursor.driver)
    assert(moves==1,"unchanged cursor rewrote the anchor")
    cx=120;owner.cursor.driver.OnUpdate(owner.cursor.driver)
    assert(moves==2)
    combat=true;owner.cursor.driver.OnUpdate(owner.cursor.driver)
    assert(not owner.cursor.driver.OnUpdate and moves==2,"combat did not immediately stop cursor input")
    combat=false;BR.SyncCursor(owner)
    owner.view.mask, owner.view.shown=0,0;BR.SyncCursor(owner)
    assert(not owner.cursor.driver.OnUpdate,"no visible reminder kept a cursor reader")
    assert(not owner.cursor.displaced,"restoring the anchor retained displacement")
    owner.view.mask, owner.view.shown=1,1;BR.SyncCursor(owner)
    local before=moves
    combat=true;BR.StopCursor(owner)
    owner.config.followCursor=false;BR.SyncCursor(owner)
    assert(moves==before and owner.cursor.displaced,"combat suspension forgot pending anchor restoration")
    combat=false;BR.SyncCursor(owner)
    assert(moves==before+1 and not owner.cursor.displaced,"combat exit did not restore the static anchor")
    owner.config.followCursor=true;BR.SyncCursor(owner)
    before=moves
    owner.active=false;BR.StopCursor(owner)
    owner.config.followCursor=false;owner.active=true;BR.SyncCursor(owner)
    assert(moves==before+1 and not owner.cursor.displaced,"disable/re-enable lost the static anchor")
    -- A dismissed reminder keeps its bit in the mask but is no reminder to follow.
    local saved, reads = module.config, 0
    GetCursorPosition=function() reads=reads+1;return cx,cy end
    module.config={spellIDs="777",items="",mainHandItem="",offHandItem="",followCursor=true,cursorOffsetX=24,cursorOffsetY=24,
        size=38,spacing=5,columns=6,borderColor="e8b855",point=1,x=0,y=0,remindBeforeMinutes=0}
    module.active=true;module:Enable()
    local driver=module.cursor.driver
    assert(module.view.buttons[1].shown and driver.OnUpdate and module.cursor.displaced,"a shown reminder did not follow the cursor")
    module.view.buttons[1]:PostClick("RightButton")
    reads=0
    for _=1,60 do if driver.OnUpdate then driver:OnUpdate() end end
    assert(not module.view.buttons[1].shown and module.view.mask==1 and reads==0 and not module.cursor.displaced,
        "a dismissed reminder kept the empty row at the cursor")
    module:Disable()
    module.config, module.cursor.driver = saved, nil -- the budgets below measure a row that never followed
end

do
    NS.Client.isForever=true
    knownSpell=function(id) return id==1243 end
    UnitClass=function() return "Priest","PRIEST" end
    IsInRaid=function() return false end
    GetNumSubgroupMembers=function() return 1 end
    UnitIsUnit=function(a,b) return a==b end
    UnitExists=function() return true end
    UnitIsConnected=function() return true end
    UnitIsVisible=function() return true end
    UnitIsDeadOrGhost=function() return false end
    do
        local role, class, known, byName = UnitGroupRolesAssigned, UnitClass, knownSpell, C_UnitAuras.GetAuraDataBySpellName
        UnitClass = function() return "Druid", "DRUID" end
        knownSpell = function(id) return id == 9910 end
        local calls, buff, dead = 0, nil, false
        UnitGroupRolesAssigned = function(unit) return unit == "party1" and "TANK" or "HEALER" end
        UnitIsDeadOrGhost = function() return dead end
        C_UnitAuras.GetAuraDataBySpellName = function(unit, name)
            assert(unit == "party1" and name == "Spell 467")
            calls = calls + 1
            return buff
        end
        local druid = Owner({config={foreverTankThorns=true}})
        BR.GroupRoster(druid)
        BR.RefreshGroup(druid)
        assert(druid.notices.tankThorns and calls == 1, "missing tank Thorns")
        druid.list.needsFullRefresh = false
        BR.GroupRoster(druid)
        assert(druid.notices.tankThorns and not druid.list.needsFullRefresh, "same roster lost its Thorns state")
        BR.RefreshGroup(druid, "player")
        assert(calls == 1, "non-tank aura read")
        local roleForUnit = UnitGroupRolesAssigned
        UnitGroupRolesAssigned = function() return { secret = true } end
        BR.RefreshGroup(druid, "party1")
        assert(not druid.notices.tankThorns and calls == 1, "unreadable role warned or queried auras")
        UnitGroupRolesAssigned = roleForUnit
        buff = {spellId=9910}
        BR.RefreshGroup(druid, "party1")
        assert(not druid.notices.tankThorns, "higher rank Thorns ignored")
        buff, dead = nil, true
        BR.RefreshGroup(druid, "party1")
        assert(not druid.notices.tankThorns and calls == 2, "dead tank warning")
        local oldPhase, oldDistance = UnitPhaseReason, UnitDistanceSquared
        local yards, sweep, paints = 90, nil, 0
        UnitPhaseReason = function() end
        UnitDistanceSquared = function() return yards * yards, true end
        druid.context = {
            Coalesce = function(_, _, callback) sweep = callback return { Cancel = function() end } end,
            Event = function() end, RemoveEvent = function() end,
        }
        druid.Update = function() paints = paints + 1 end
        druid.listen.aura, druid.list.entries = "group", {}
        dead, druid.config.onlyInRange = false, true
        BR.RefreshGroup(druid)
        assert(not druid.notices.tankThorns and sweep, "distant tank triggered a Thorns reminder")
        local before = calls
        yards = 20
        sweep(druid)
        assert(druid.notices.tankThorns and calls == before, "return to range rescanned tank auras or missed Thorns")
        yards = 90
        sweep(druid)
        sweep(druid)
        assert(not druid.notices.tankThorns and paints == 2 and calls == before, "idle range pass repainted")
        druid.config.onlyInRange = false
        BR.RefreshGroup(druid)
        assert(druid.notices.tankThorns and not druid.group.range, "range opt-out did not restore Thorns")
        druid.Update, druid.context = nil, nil
        UnitPhaseReason, UnitDistanceSquared = oldPhase, oldDistance
        druid.config.foreverTankThorns = false
        BR.GroupRoster(druid)
        assert(not BR.WantsMemberAuras(druid) and not druid.notices.tankThorns)
        UnitIsDeadOrGhost = function() return false end
        UnitGroupRolesAssigned, UnitClass, knownSpell, C_UnitAuras.GetAuraDataBySpellName = role, class, known, byName
    end
    local rankAura={spellId=10938,name="Spell 1243",auraInstanceID=101,duration=0,expirationTime=0}
    local groupRank=true
    C_UnitAuras.GetAuraDataBySpellName=function(unit,name,filter)
        assert(filter=="HELPFUL")
        if name=="Spell 1243" and (unit=="player" or groupRank) then return rankAura end
    end
    local owner=Owner({config={classBuff=true,groupBuff=true,spellIDs="",items="",mainHandItem="",offHandItem=""}})
    local entries=BR.BuildEntries(owner)
    local entry=entries[1]
    assert(#entries==1 and entry.id==1243 and entry.ranked and entry.spellName=="Spell 1243",
        "Forever priest must use Fortitude and its native named cast")
    assert(BR.AuraPresent(entry)==true,"higher-rank Fortitude was falsely missing")
    entry.present=false
    assert(BR.AuraChangeAffects(entry,{addedAuras={rankAura}}),"added higher rank did not invalidate absence")
    assert(not BR.AuraChangeAffects(entry,{addedAuras={{spellId=999,name="unrelated"}}}),"unrelated aura invalidated rank cache")
    BR.RefreshGroup(owner)
    assert(BR.GroupPresent(owner,entry),"native group rank was falsely missing")
    groupRank=false;BR.RefreshGroup(owner,"party1")
    assert(not BR.GroupPresent(owner,entry) and entry.missingCount==1)
    local secrets=C_Secrets.ShouldAurasBeSecret
    C_Secrets.ShouldAurasBeSecret=function() return true end
    C_UnitAuras.GetAuraDataBySpellName=function() end
    assert(BR.AuraPresent(entry)==nil,"a restricted rank lookup that returned nothing became absence")
    BR.RefreshGroup(owner,"party1")
    assert(BR.GroupPresent(owner,entry),"a restricted group rank lookup became absence")
    C_Secrets.ShouldAurasBeSecret=secrets
    NS.Client.isForever=false
    assert(BR.ClassBuff("PRIEST").cast==21562,"Forever table replaced Retail catalog")
end

do
    local owner=Owner({config={beaconOnAlly=true}})
    owner.group.units, owner.group.classes = {player=true,party1=true,party2=true}, {WARLOCK=true}
    local knownReads, queries = 0, 0
    knownSpell=function(id) knownReads=knownReads+1;return id==53563 or id==156910 end
    local light,faith,restricted
    C_UnitAuras.GetUnitAuraBySpellID=function() error("own aura must use the native caster filter") end
    C_UnitAuras.GetAuraDataBySpellName=function(unit,name,filter)
        queries=queries+1
        assert(filter=="HELPFUL|PLAYER","own buffs must select their caster natively")
        if restricted==unit then return {secret=true} end
        if name=="Spell 53563" and unit==light or name=="Spell 156910" and unit==faith then
            return {sourceUnit={secret=true}} -- Ownership already selected natively.
        end
    end
    BR.RefreshGroup(owner)
    assert(owner.notices.beaconMissing,"known Beacons missing everywhere must warn")
    light="party1";BR.RefreshGroup(owner,"party1")
    assert(owner.notices.beaconMissing,"Faith remains required when only Light is active")
    local beforeKnown=knownReads
    faith="party2";BR.RefreshGroup(owner,"party2")
    assert(not owner.notices.beaconMissing and knownReads==beforeKnown,"targeted Beacon update must reuse spell knowledge")
    local beforeQueries=queries
    BR.RefreshGroup(owner,"nameplate1")
    assert(queries==beforeQueries,"untracked unit event queried group buffs")
    faith=nil;restricted="party2";BR.RefreshGroup(owner,"party2")
    assert(not owner.notices.beaconMissing,"unknown group presence must not become a missing Beacon")
    restricted=nil;BR.RefreshGroup(owner,"party2")
    assert(owner.notices.beaconMissing,"native own-filter absence must warn even if another caster has a Beacon")
    knownSpell=function() return false end;BR.RefreshGroup(owner)
    assert(not owner.notices.beaconMissing,"unavailable Beacon must not warn")

    NS.Client.isForever=true
    local beforeForeverReads=knownReads
    knownSpell=function() knownReads=knownReads+1;return true end
    assert(not BR.WantsGroup(owner) and not BR.WantsMemberAuras(owner), "copied Beacon config must not subscribe on Forever")
    BR.RefreshGroup(owner)
    assert(not owner.notices.beaconMissing and knownReads==beforeForeverReads, "Forever must not evaluate Beacon")

    owner.config={soulstoneOnAlly=true,healthstoneFromWarlock=true}
    owner.group.unitList={"player", "party1"}
    knownSpell=function(id) return id==20757 end
    local ranked=false
    C_UnitAuras.GetAuraDataBySpellName=function(unit,name,filter)
        assert(name=="Spell 20707" and filter=="HELPFUL|PLAYER")
        if unit=="party1" and ranked then return {spellId=20765} end
    end
    BR.RefreshGroup(owner)
    assert(owner.notices.soulstoneMissing,"Forever creation-spell knowledge must enable the reminder")
    ranked=true;BR.RefreshGroup(owner,"party1")
    assert(owner.notices.soulstoneMissing==false,"higher-rank own Soulstone must satisfy native family lookup")
    for _,id in ipairs(BR.FOREVER_HEALTHSTONES) do
        inventory={[id]=1};BR.ReadBagNotices(owner)
        assert(owner.notices.healthstoneMissing==false,"missing Forever Healthstone variant "..id)
    end
    inventory={};BR.ReadBagNotices(owner);assert(owner.notices.healthstoneMissing==true)
    inventory={[19013]={secret=true}};BR.ReadBagNotices(owner)
    assert(owner.notices.healthstoneMissing==nil,"unreadable stone count must remain unknown")
    NS.Client.isForever=false
    inventory={[224464]=1};BR.ReadBagNotices(owner);assert(owner.notices.healthstoneMissing==false)
end

do
    local roster = { player = "MAGE", party1 = "PRIEST", party2 = "WARRIOR" }
    local memberAuras = { player = true, party1 = false, party2 = true }
    UnitClass = function(unit) return roster[unit], roster[unit] end
    knownSpell = function(id) return id == 1459 end
    IsInRaid = function() return false end
    local members = 2
    GetNumSubgroupMembers = function() return members end
    UnitIsUnit = function(unit, other) return unit == other end
    UnitExists = function(unit) return roster[unit] ~= nil end
    UnitIsConnected = function() return true end
    UnitIsVisible = function() return true end
    UnitIsDeadOrGhost = function() return false end
    C_Secrets.ShouldAurasBeSecret = function() return false end
    C_UnitAuras.GetUnitAuraBySpellID = function(unit) return memberAuras[unit] and {} or nil end
    C_Timer.After = function(delay, callback)
        assert(delay == 0.1, "group pass delay changed")
        afterQueue[#afterQueue + 1] = { callback = callback }
    end
    NS.Client.isForever, NS.Client.modernEquipment = false, false
    inventory = { [123] = 4 }
    module.config = { classBuff=true, groupBuff=true, spellIDs="", items="123:888", mainHandItem="",
        offHandItem="", instancesOnly=false, hideMounted=true, size=38, spacing=5, columns=6,
        borderColor="e8b855", point=1, x=0, y=0, remindBeforeMinutes=0 }
    afterQueue = {}
    module.active = true
    module:Enable()
    RunAfter()
    assert(not eventFrame.events.ZONE_CHANGED and not eventFrame.events.ZONE_CHANGED_INDOORS,
        "subzone steps still recompile the reminders")
    local list = eventFrame.events.UNIT_AURA
    assert(type(list) == "table" and #list == 3 and list[1] == "player" and list[2] == "party1" and list[3] == "party2",
        "group options did not limit UNIT_AURA to the player and the roster units")
    for _, event in ipairs({ "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_PHASE" }) do
        assert(eventFrame.events[event] == list, event .. " is not limited to the roster units")
    end
    do
        local oldTaxi, flying = UnitOnTaxi, true
        UnitOnTaxi = function() return flying end
        eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_LOST")
        eventFrame.OnEvent(eventFrame, "PLAYER_CONTROL_GAINED")
        assert(not module.view.allowed and eventFrame.events.UNIT_FLAGS == list, "taxi watch replaced the roster listener")
        flying = false
        eventFrame.OnEvent(eventFrame, "UNIT_FLAGS", "player")
        RunAfter()
        assert(module.view.allowed and eventFrame.events.UNIT_FLAGS == list, "landing did not preserve the roster listener")
        UnitOnTaxi = oldTaxi
    end
    local updates, compiles = 0, 0
    local update, compile = module.Update, module.Compile
    module.Update = function(...) updates = updates + 1; return update(...) end
    module.Compile = function(...) compiles = compiles + 1; return compile(...) end
    itemReads = 0
    for _ = 1, 10 do
        eventFrame.OnEvent(eventFrame, "UNIT_AURA", "party1")
        eventFrame.OnEvent(eventFrame, "UNIT_FLAGS", "party2")
        eventFrame.OnEvent(eventFrame, "UNIT_AURA", "party2")
    end
    assert(updates == 0 and #afterQueue == 1, "member events did immediate work or queued more than one pass")
    memberAuras.party1 = true
    assert(RunAfter() == 1 and updates == 1 and itemReads == 0,
        "the coalesced member pass did not update once without item counts")
    assert(module.list.entries[1].group and module.list.entries[1].missingCount == 0,
        "the member pass did not refresh the marked unit")
    -- The player's own aura delta refreshes the player's group state inside
    -- its personal update: no member pass follows it.
    updates = 0
    memberAuras.player = false
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate = true })
    assert(updates == 1 and #afterQueue == 0 and module.list.entries[1].missingCount == 1,
        "the player's aura update queued a second group pass or missed the player's group state")
    memberAuras.player = true
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { isFullUpdate = true })
    assert(updates == 2 and #afterQueue == 0 and module.list.entries[1].missingCount == 0,
        "the player's own aura did not refresh the group reminder at once")
    -- A roster storm compiles once and relists the member units.
    roster.party3, members = "WARLOCK", 3
    for _ = 1, 20 do eventFrame.OnEvent(eventFrame, "GROUP_ROSTER_UPDATE") end
    assert(compiles == 0 and #afterQueue == 1, "roster events compiled immediately")
    RunAfter()
    list = eventFrame.events.UNIT_AURA
    assert(compiles == 1 and #list == 4 and list[4] == "party3", "the roster pass did not relist the member units")
    -- Entering combat drops a pending pass with its marks.
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "party1")
    eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
    combat = true
    updates = 0
    RunAfter()
    assert(updates == 0 and not next(module.group.dirty), "a member pass ran in combat")
    combat = false
    eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
    -- Group options that need the roster alone (other classes' buffs, a
    -- Warlock's Healthstone) leave the member events alone: UNIT_AURA follows
    -- the player only, and roster changes still recompile.
    module.config.groupBuff, module.config.otherClassBuffs, module.config.healthstoneFromWarlock = false, true, true
    module:Refresh()
    RunAfter()
    assert(eventFrame.events.UNIT_AURA == "player" and eventFrame.events.GROUP_ROSTER_UPDATE,
        "roster-only group options followed the members' auras or stopped following the roster")
    for _, event in ipairs({ "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_PHASE" }) do
        assert(not eventFrame.events[event], event .. " followed the members without an option reading their auras")
    end
    for _, key in ipairs({ "groupBuff", "soulstoneOnAlly", "beaconOnAlly" }) do
        module.config.otherClassBuffs, module.config.healthstoneFromWarlock = false, false
        module.config.groupBuff, module.config.soulstoneOnAlly, module.config.beaconOnAlly = false, false, false
        module.config[key] = true
        module:Refresh()
        RunAfter()
        list = eventFrame.events.UNIT_AURA
        assert(type(list) == "table" and #list == 4 and eventFrame.events.UNIT_PHASE == list,
            key .. " does not follow the members' aura events")
    end
    module.config.soulstoneOnAlly, module.config.beaconOnAlly, module.config.groupBuff = false, false, true
    module:Refresh()
    RunAfter()
    do
        local rangeEvent = "UNIT_IN_RANGE_UPDATE"
        local yards, withheld, targeted = { party1 = 90, party2 = 20, party3 = 10 }, false, true
        local reads, groupReads, spellReads = 0, 0, 0
        local dead, phases = {}, {}
        local groupPassAfter = C_Timer.After
        local secretUnit, secretRange = Secrets.New("string"), Secrets.New("boolean")
        rawset(secretUnit, "secret", true)
        rawset(secretRange, "secret", true)
        C_Timer.After = function(delay, callback)
            if delay == 0 then return QueueSpellTick(delay, callback) end
            assert(delay == 0.1 or delay == 2, "group pass delay changed")
            afterQueue[#afterQueue + 1] = { callback = callback, delay = delay }
        end
        UnitIsDeadOrGhost = function(unit) return dead[unit] == true end
        UnitPhaseReason = function(unit) return phases[unit] end
        -- Both clients keep UnitInRange and the payload of its event secret.
        UnitInRange = function() return secretRange, secretRange end
        UnitDistanceSquared = function(unit)
            reads = reads + 1
            assert(unit ~= "player", "range filter probed the player")
            if withheld then return 0, false end
            return yards[unit] ^ 2, true
        end
        C_Spell.SpellHasRange = function(id)
            assert(id == 1459 and withheld, "a readable distance needs no spell")
            spellReads = spellReads + 1
            return targeted
        end
        C_Spell.IsSpellInRange = function(_, unit) return not targeted or yards[unit] <= 40 end
        CheckInteractDistance = function(unit, index)
            assert(index == 4 and withheld, "a readable distance needs no interact check")
            return yards[unit] <= 28
        end
        C_UnitAuras.GetUnitAuraBySpellID = function(unit)
            groupReads = groupReads + 1
            return memberAuras[unit] and {} or nil
        end
        local function Fire(event, ...) eventFrame.OnEvent(eventFrame, event, ...) end
        local function Missing() return module.list.entries[1].missingCount end
        local function Move(unit, distance)
            yards[unit] = distance
            Fire(rangeEvent, secretUnit, secretRange)
        end
        local function MissingAfter(unit, distance)
            Move(unit, distance)
            RunAfter()
            return Missing()
        end
        assert(NS.Defaults.suite.modules.buffReminders.onlyInRange == false,
            "group range filtering must be opt-in")
        assert(not eventFrame.events[rangeEvent] and Missing() == 1,
            "opt-out must count the missing member without watching range")
        local stop = Secrets.Watch(root .. "/MSUF_Suite_BuffReminders/Group.lua", { strict = true })
        module.config.onlyInRange = true
        module:Refresh()
        assert(eventFrame.events[rangeEvent] == eventFrame.events.UNIT_AURA, "range filter did not follow the roster")
        assert(Missing() == 1, "a near member without the buff did not count with the range filter on")
        assert(MissingAfter("party3", 90) == 0, "a member who left kept counting")
        reads, groupReads = 0, 0
        Move("party3", 10)
        assert(#afterQueue == 1 and afterQueue[1].delay == 2 and reads == 0, "a range event must only ask for its pass")
        assert(RunAfter() == 1 and Missing() == 1 and reads == 3 and groupReads == 0 and #afterQueue == 0,
            "a range event must cost one roster look without aura reads")
        for _ = 1, 20 do Fire(rangeEvent, secretUnit, secretRange) end
        reads = 0
        assert(#afterQueue == 1 and RunAfter() == 1 and reads == 3 and #afterQueue == 1,
            "events during the wait must share one look and ask for one more")
        yards.party3 = 90
        assert(RunAfter() == 1 and Missing() == 0 and #afterQueue == 0, "a member who left during the wait still counted")
        assert(MissingAfter("party3", 10) == 1, "a returning member did not count")
        dead.party3 = true
        Fire("UNIT_FLAGS", "party3")
        RunAfter()
        assert(Missing() == 0, "a dead member counted as in range")
        dead.party3 = nil
        Fire("UNIT_FLAGS", "party3")
        RunAfter()
        assert(Missing() == 1, "a revived in-range member did not count again")
        phases.party3 = 1
        Fire("UNIT_PHASE", "party3")
        RunAfter()
        assert(MissingAfter("party3", 10) == 0, "a range event counted a phased member")
        phases.party3 = nil
        Fire("UNIT_PHASE", "party3")
        RunAfter()
        assert(Missing() == 1, "a member back in phase did not count again")
        -- Instances withhold the distance: the group spell proves 40 yards, the follow distance the rest.
        withheld = true
        assert(MissingAfter("party3", 35) == 1, "the group spell did not prove range in an instance")
        assert(MissingAfter("party3", 45) == 0, "a member beyond the group spell counted in an instance")
        assert(spellReads == 1, "the group spell's own range was read again for each member or look")
        targeted = false
        Fire("SPELLS_CHANGED")
        RunSpellTick()
        assert(MissingAfter("party3", 35) == 0, "a self-centered buff proved range")
        assert(MissingAfter("party3", 20) == 1, "follow distance did not prove range for a self-centered buff")
        withheld, targeted = false, true
        yards.party2 = 90
        MissingAfter("party3", 90)
        assert(BR.GroupPresent(module, { ally = {}, allyMissing = true }) == true,
            "a targeted ally buff appeared with no ally in range")
        memberAuras.player = false
        Fire("UNIT_AURA", "player", { isFullUpdate = true })
        assert(Missing() == 1, "the range filter hid a missing self buff")
        Move("party3", 10)
        Fire("PLAYER_REGEN_DISABLED")
        assert(not eventFrame.events[rangeEvent], "combat kept the range subscription")
        reads = 0
        RunAfter()
        assert(reads == 0 and #afterQueue == 0, "a waiting range pass read the roster in combat")
        Fire("PLAYER_REGEN_ENABLED")
        assert(eventFrame.events[rangeEvent] and Missing() == 2, "combat end did not reseed current range")
        Move("party3", 10)
        Fire("PLAYER_REGEN_DISABLED")
        Fire("PLAYER_REGEN_ENABLED")
        reads = 0
        RunAfter()
        assert(reads == 0, "a look from before a short combat read the roster again")
        local violations = stop()
        assert(#violations == 0, table.concat(violations, "\n"))
        roster.party3, members = nil, 2
        Fire("GROUP_ROSTER_UPDATE")
        RunAfter()
        assert(#eventFrame.events[rangeEvent] == 3 and Missing() == 1,
            "a departed member kept contributing to the range filter")
        module.config.onlyInRange = false
        module:Refresh()
        assert(not eventFrame.events[rangeEvent], "opt-out kept the range subscription")
        C_Timer.After, C_Spell.SpellHasRange, C_Spell.IsSpellInRange = groupPassAfter, nil, nil
    end
    module.Update, module.Compile = update, compile
    module:Disable()
    assert(not eventFrame.events.UNIT_AURA and not eventFrame.events.GROUP_ROSTER_UPDATE,
        "disable kept member events")
end

-- Beacon and Soulstone reminders have no button: where the distance is
-- withheld their own spell proves range. A member who was out of sight has no
-- aura snapshot, so the first look that finds them reads that member.
do
    local secret, group = { secret = true }, module.group
    local class, known, visible, withheld, yards, probes, lookups
    local after, byName, update = C_Timer.After, C_UnitAuras.GetAuraDataBySpellName, module.Update
    C_Timer.After = function(_, callback) afterQueue[#afterQueue + 1] = { callback = callback } end
    knownSpell = function(id) return id == known end
    UnitClass = function() return class, class end
    GetNumSubgroupMembers = function() return 1 end
    UnitExists = function() return true end
    UnitIsVisible = function(unit) return unit == "player" or visible end
    UnitIsDeadOrGhost = function() return false end
    UnitPhaseReason = function() end
    UnitDistanceSquared = function() return withheld and 0 or yards ^ 2, not withheld end
    CheckInteractDistance = function() return yards <= 28 end
    C_Spell.SpellHasRange = function(id)
        assert(id == known, "a spell the player lacks was asked for its range")
        return true
    end
    local spellAnswers
    C_Spell.IsSpellInRange = function()
        probes = probes + 1
        if spellAnswers then return yards <= 40 end
    end
    local function Aura(unit)
        lookups = lookups + 1
        return unit == "player" and class == "MAGE" and {} or nil
    end
    C_UnitAuras.GetUnitAuraBySpellID, C_UnitAuras.GetAuraDataBySpellName = Aura, Aura
    local function Start(newClass, spell, forever, config)
        class, known, NS.Client.isForever, NS.Client.modernEquipment = newClass, spell, forever, not forever
        probes, lookups = 0, 0
        config.spellIDs, config.items, config.mainHandItem, config.offHandItem = "", "", "", ""
        config.size, config.spacing, config.columns, config.borderColor = 38, 5, 6, "e8b855"
        config.point, config.x, config.y, config.remindBeforeMinutes, config.onlyInRange = 1, 0, 0, 0, true
        module.active, module.config = true, config
        module:Enable()
    end
    local function Move(distance)
        yards, probes, lookups = distance, 0, 0
        eventFrame.OnEvent(eventFrame, "UNIT_IN_RANGE_UPDATE", secret, secret)
        RunAfter()
    end
    visible, withheld = true, true
    for _, case in ipairs({
        { "PALADIN", 53563, "beaconOnAlly" }, { "PALADIN", 156910, "beaconOnAlly" },
        { "WARLOCK", 20707, "soulstoneOnAlly" }, { "WARLOCK", 20757, "soulstoneOnAlly", true },
    }) do
        local name = case[3] .. " " .. case[2]
        local proves = case[4] == nil
        yards, spellAnswers = 35, true
        Start(case[1], case[2], case[4] == true, { [case[3]] = true })
        assert(#module.list.entries == 0 and (module.notices.mask > 0) == proves and probes == (proves and 1 or 0),
            name .. ": the spell did not decide the range of an ally 35 yards away")
        Move(45)
        assert(module.notices.mask == 0, name .. ": an ally beyond the spell's range was reminded")
        Move(35)
        assert((module.notices.mask > 0) == proves and probes == (proves and 1 or 0),
            name .. ": an ally who came back into the spell's range was missed")
        spellAnswers = false
        Move(35)
        assert(module.notices.mask == 0, name .. ": an unanswered range check counted as in range")
        Move(20)
        assert(module.notices.mask > 0, name .. ": the follow distance no longer proves range")
        module:Disable()
    end
    withheld = false
    for _, forever in ipairs({ false, true }) do
        for _, overview in ipairs({ false, true }) do
            local name = (forever and "Forever" or "Retail") .. (overview and " with the raid overview" or "")
            visible, yards = false, 90
            Start("MAGE", 1459, forever, { groupBuff = true, classBuff = true, raidBuffOverview = overview })
            local entry = module.list.entries[1]
            assert(group.presence.party1 == nil and entry.missingCount == 0, name .. ": a member out of sight was judged")
            visible = true
            Move(15)
            assert(group.range.party1 == true and group.presence.party1 == false and entry.missingCount == 1 and lookups > 0,
                name .. ": a member back in sight stayed unread until their next aura change")
            for _, row in ipairs(module.raid.rows or {}) do assert(row.unknown == 0, name .. ": the overview kept them unknown") end
            Move(90)
            assert(entry.missingCount == 0 and lookups == 0, name .. ": a member who left kept counting or was read again")
            Move(15)
            assert(entry.missingCount == 1 and lookups == 0, name .. ": a known member's auras were read again")
            module:Disable()
        end
    end
    -- The ally carrying our Beacon leaves sight, while another ally is still near.
    GetNumSubgroupMembers = function() return 2 end
    UnitIsVisible = function(unit) return unit ~= "party1" or visible end
    C_UnitAuras.GetAuraDataBySpellName = function(unit) return unit == "party1" and {} or nil end
    visible, yards, withheld = true, 15, false
    Start("PALADIN", 53563, false, { beaconOnAlly = true })
    assert(group.beaconLightPresence.party1 and group.range.party2 and module.notices.mask == 0)
    visible = false
    Move(15)
    local afterMove = module.notices.mask
    module:Update("all")
    assert(afterMove ~= 0 and afterMove == module.notices.mask, "a departed holder blocked the Beacon reminder")
    module:Disable()
    module.raid, module.Update = {}, update
    C_Timer.After, C_UnitAuras.GetAuraDataBySpellName = after, byName
    C_Spell.SpellHasRange, C_Spell.IsSpellInRange = nil, nil
end

-- With the group option on, the class buff entry counts the members; the
-- advance warning (remindBeforeMinutes) still follows the player's own copy.
do
    local roster = { player = "MAGE", party1 = "PRIEST" }
    UnitClass = function(unit) return roster[unit], roster[unit] end
    knownSpell = function(id) return id == 1459 end
    IsInRaid = function() return false end
    GetNumSubgroupMembers = function() return 1 end
    UnitIsUnit = function(unit, other) return unit == other end
    UnitExists = function(unit) return roster[unit] ~= nil end
    UnitIsConnected = function() return true end
    UnitIsVisible = function() return true end
    UnitIsDeadOrGhost = function() return false end
    C_Secrets.ShouldAurasBeSecret = function() return false end
    C_UnitAuras.GetUnitAuraBySpellID = function() return {} end
    NS.Client.isForever, NS.Client.modernEquipment = false, false
    -- Waits still in flight stay scheduled: C_Timer.After cannot be cancelled.
    afterQueue = {}
    now = 5000
    auras[1459] = { spellId = 1459, auraInstanceID = 950, expirationTime = now + 120, duration = 3600 }
    module.config = { classBuff=true, groupBuff=true, spellIDs="", items="", mainHandItem="", offHandItem="",
        instancesOnly=false, hideMounted=true, size=38, spacing=5, columns=6, borderColor="e8b855",
        point=1, x=0, y=0, remindBeforeMinutes=5 }
    module.active = true
    module:Enable()
    RunAfter()
    local entry = module.list.entries[1]
    assert(entry and entry.group and entry.present == true and entry.missingCount == 0,
        "the group buff entry did not see every member buffed")
    assert(module.view.mask % (entry.bit * 2) >= entry.bit and entry.expiresAt == now + 120,
        "the group buff ignored the advance warning of the player's own buff")
    auras[1459] = { spellId = 1459, auraInstanceID = 950, expirationTime = now + 1800, duration = 3600 }
    eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", { updatedAuraInstanceIDs = { 950 } })
    assert(module.view.mask == 0 and module.list.thresholdAt == now + 1500,
        "a refreshed own buff did not move the group buff's advance warning")
    now = now + 1500
    FireNext()
    assert(module.view.mask % (entry.bit * 2) >= entry.bit, "the group buff's advance warning did not fire")
    module.config.personalBuffWarningSeconds = 30
    local previousAfter = C_Timer.After
    C_Timer.After = function(delay, callback)
        if delay == 0.1 then return previousAfter(delay, callback) end
        scheduled[#scheduled + 1] = { due = now + delay, callback = callback }
    end
    module:Refresh()
    RunAfter()
    assert(module.view.mask == 0 and module.list.thresholdAt == auras[1459].expirationTime - 30,
        "an explicit class threshold replaces the general threshold")
    FireNext()
    assert(module.view.mask % (entry.bit * 2) >= entry.bit, "the class warning did not fire at 30 seconds")
    C_Timer.After = previousAfter
    module.config.classBuff = false
    module:Refresh()
    RunAfter()
    assert(module.view.mask == 0 and module.list.entries[1].expiresAt == nil,
        "without the class buff option the player's own buff still warned")
    module:Disable()
    auras[1459] = nil
end

-- Consumables used in combat: a bag event there only takes note, and leaving
-- combat reads the item counts once more.
do
    combat = false
    NS.Client.isForever, NS.Client.modernEquipment = false, false
    UnitClass = function() return "Warrior", "WARRIOR" end
    inventory = { [123] = 4 }
    module.config = { classBuff=false, spellIDs="", items="123:888", mainHandItem="", offHandItem="",
        instancesOnly=false, hideMounted=true, size=38, spacing=5, columns=6, borderColor="e8b855",
        point=1, x=0, y=0, remindBeforeMinutes=0 }
    module.active = true
    module:Enable()
    local button = module.view.buttons[1]
    assert(button.count.text == "4", "the item count was not shown")
    eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
    combat = true
    inventory[123] = 1
    itemReads = 0
    eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED")
    assert(itemReads == 0 and button.count.text == "4", "a bag event in combat read the bags")
    combat = false
    eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
    assert(button.count.text == "1", "the item count stayed stale after combat: " .. tostring(button.count.text))
    module:Disable()
    inventory = nil
end

-- Budgets: Lua VM instructions of one event (debug hook per instruction,
-- deterministic on Lua 5.1, this harness included) and the KB of 100 events
-- with the GC stopped. A party of four with the group buff, a configured
-- item and the automatic flask, food and rune: the player's unrelated aura
-- delta, one coalesced member pass, an unchanged compile and an unchanged
-- bag update. 2026-10-02 (W-S3b baseline): 1497, 748, 6466 and 3288
-- instructions; each budget is the baseline +2 %. 2026-10-11, a combat
-- end after a fight in which no compile input changed (the raid trace
-- compiled at all 4 combat ends, M:Compile 0.75 ms each): base 10282
-- instructions and 80 bag slots read (the food scan) -> 5963 and none; the
-- owed-input checks cost the other rows 5 (aura delta, bag update) and 19
-- (compile) instructions.
do
    local AURA_BUDGET, MEMBER_BUDGET, COMPILE_BUDGET, BAG_BUDGET = 1526, 762, 6595, 3353
    -- 2026-11-05: missing-only class auras and remembered armor add 23 VM
    -- instructions to the current 6078 combat-end case (6101, +0.38%).
    -- No additional native reads or allocations; no recompile at combat end.
    -- The additional Tidesworn aura alias costs five VM instructions here.
    local COMBAT_END_BUDGET = 6106
    -- 2026-12-26: a running battleground that is switched on, and one that
    -- is off, whose member pass still reads no aura.
    local MATCH_AURA_BUDGET, MATCH_MEMBER_BUDGET, OFF_MEMBER_BUDGET = 2418, 784, 410
    local roster = { player = "MAGE", party1 = "PRIEST", party2 = "WARRIOR", party3 = "DRUID", party4 = "ROGUE" }
    UnitClass = function(unit) return roster[unit], roster[unit] end
    knownSpell = function(id) return id == 1459 end
    IsInRaid = function() return false end
    GetNumSubgroupMembers = function() return 4 end
    UnitIsUnit = function(unit, other) return unit == other end
    UnitExists = function(unit) return roster[unit] ~= nil end
    UnitIsConnected = function() return true end
    UnitIsVisible = function() return true end
    UnitIsDeadOrGhost = function() return false end
    C_Secrets.ShouldAurasBeSecret = function() return false end
    local memberBuff = {}
    C_UnitAuras.GetUnitAuraBySpellID = function(unit) return unit ~= "party2" and memberBuff or nil end
    C_UnitAuras.GetAuraDataBySpellName = function() return nil end
    -- One pending pass at a time, kept without allocating.
    local pendingPass
    C_Timer.After = function(delay, callback)
        if delay == 0 then return QueueSpellTick(delay, callback) end
        if delay ~= 0.1 then return end
        assert(pendingPass == nil, "a second group pass was queued")
        pendingPass = callback
    end
    local function RunPass()
        local callback = pendingPass
        pendingPass = nil
        if callback then callback() end
    end
    NS.Client.isForever, NS.Client.modernEquipment = false, true
    inventory = { [123] = 4, [241324] = 2, [259085] = 3 }
    auras = { [1459] = { spellId = 1459, auraInstanceID = 990, expirationTime = now + 3000, duration = 3600 } }
    module.config = { classBuff=true, groupBuff=true, spellIDs="", items="123:888", mainHandItem="", offHandItem="",
        autoFlask=true, autoFood=true, autoRune=true, instancesOnly=false, hideMounted=true, size=38, spacing=5,
        columns=6, borderColor="e8b855", point=1, x=0, y=0, remindBeforeMinutes=5 }
    module.active = true
    module:Enable()
    RunPass()
    assert(#module.list.entries == 5 and module.list.entries[1].group and module.list.entries[1].missingCount == 1,
        "the budget scenario did not build its five reminders with one member missing the buff")
    local count = 0
    local function Instructions(fn)
        count = 0
        debug.sethook(function() count = count + 1 end, "", 1)
        fn()
        debug.sethook()
        return count
    end
    local function Kilobytes(fn)
        Settle(fn)
        local before = collectgarbage("count")
        for _ = 1, 100 do fn() end
        local grown = collectgarbage("count") - before
        collectgarbage("restart")
        return grown
    end
    local unrelated = { addedAuras = { { spellId = 7, icon = 7, auraInstanceID = 71 } } }
    local function Aura() eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player", unrelated) end
    local function Member()
        eventFrame.OnEvent(eventFrame, "UNIT_AURA", "party1")
        RunPass()
    end
    -- A withheld payload tells nothing, so every aura reminder is looked at again.
    local function MatchAura() eventFrame.OnEvent(eventFrame, "UNIT_AURA", "player") end
    local function Compile()
        eventFrame.OnEvent(eventFrame, "SPELLS_CHANGED")
        RunSpellTick()
    end
    local function Bag() eventFrame.OnEvent(eventFrame, "BAG_UPDATE_DELAYED") end
    -- A fight in which no compile input changed: the combat end.
    local function CombatEnd()
        eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
        eventFrame.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
    end
    do
        local slots, slotRead = 0, C_Container.GetContainerItemID
        C_Container.GetContainerItemID = function(...) slots = slots + 1; return slotRead(...) end
        CombatEnd()
        C_Container.GetContainerItemID = slotRead
        assert(slots == 0, "a combat end without a changed compile input read " .. slots .. " bag slots")
    end
    local results = {
        { "player aura delta", Aura, AURA_BUDGET }, { "member pass", Member, MEMBER_BUDGET },
        { "unchanged compile", Compile, COMPILE_BUDGET }, { "unchanged bag update", Bag, BAG_BUDGET },
        { "combat end", CombatEnd, COMBAT_END_BUDGET },
        { "player aura in a match", MatchAura, MATCH_AURA_BUDGET, true },
        { "member pass in a match", Member, MATCH_MEMBER_BUDGET, true },
        { "member pass in a match that is off", Member, OFF_MEMBER_BUDGET, false },
    }
    local world = GetInstanceInfo
    for _, row in ipairs(results) do
        if row[4] ~= nil then
            -- A running PvP match: out of combat, every aura but the raid buff is withheld.
            C_Secrets.ShouldAurasBeSecret = function() return true end
            C_Secrets.ShouldSpellAuraBeSecret = function(id) return id ~= 1459 end -- not 432778, its variant
            C_Secrets.GetSpellAuraSecrecy = function(id) return id == 1459 and 0 or 2 end
            GetInstanceInfo = function() return "Battleground", "pvp" end
            module.config.showBattleground = row[4]
            module:Refresh()
            RunPass()
        end
        local used, grown = Instructions(row[2]), Kilobytes(row[2])
        print(("buff reminders %s: %d instructions, %.2f KB per 100"):format(row[1], used, grown))
        assert(used <= row[3], "a " .. row[1] .. " cost " .. used .. " instructions (budget " .. row[3] .. ")")
        assert(grown < 1, "100 of the " .. row[1] .. " allocated " .. grown .. " KB")
    end
    -- That battleground is off: the members' buffs are not read for it.
    local readMember = C_UnitAuras.GetUnitAuraBySpellID
    C_UnitAuras.GetUnitAuraBySpellID = function() error("a battleground that is off read a member's buff") end
    Member()
    C_UnitAuras.GetUnitAuraBySpellID = readMember
    GetInstanceInfo = world
    C_Secrets.GetSpellAuraSecrecy = function() return 2 end
    C_Secrets.ShouldAurasBeSecret = function() return false end
    C_Secrets.ShouldSpellAuraBeSecret = function() return C_Secrets.ShouldAurasBeSecret() end
    module:Disable()
    inventory, auras = nil, {}
end

-- Every runtime field lives in a state table State.lua declares: the
-- module and every owner above kept no other field.
do
    local runtime = { config = true, context = true, active = true, id = true }
    for concern in pairs(BR.STATE) do runtime[concern] = true end
    for _, owner in ipairs(owners) do
        for key, value in pairs(owner) do
            assert(runtime[key] or type(value) == "function", "the module keeps the undeclared field " .. tostring(key))
        end
        for concern, fields in pairs(BR.STATE) do
            local declared = {}
            for _, field in ipairs(fields) do declared[field] = true end
            for key in pairs(owner[concern]) do
                assert(declared[key], concern .. "." .. tostring(key) .. " is not declared in State.lua")
            end
        end
    end
end

-- Retail and WoW Forever always have the APIs the module calls (GameTooltip
-- included). The seasonal ID tables live only in Data.lua; every runtime file
-- reads P.BuffReminders in its header.
for i = 2, #BR_FILES do
    local name = BR_FILES[i]
    local file = assert(io.open(root .. "/MSUF_Suite_BuffReminders/" .. name, "rb"))
    local source = file:read("*a"):gsub("\r", "")
    file:close()
    local code = source:gsub("%-%-[^\n]*", "")
    -- Restricted aura lookups return nothing instead of raising: no file
    -- needs a protected call.
    assert(not code:find("pcall", 1, true), name .. " uses pcall or xpcall")
    local guarded = code:match("type%(([^)]*)%)%s*[~=]=%s*\"function\"") or code:match("(_G%.GameTooltip)")
    assert(not guarded or name == "Preparation.lua", name .. " guards " .. tostring(guarded) .. " as if a client lacked it")
    local tables = code:find("local FLASKS = {", 1, true) or code:find("local FOOD_ICONS = {", 1, true)
    assert((name == "Data.lua") == (tables ~= nil), name .. " holds the seasonal ID tables")
    if name == "Data.lua" then
        assert(source:find("^local _, P = %.%.%.\n") and source:find("\nlocal R = {}\nP.BuffReminders = R\n", 1, true),
            "Data.lua does not create P.BuffReminders")
    else
        assert(source:find("^local _, P = %.%.%.\n[^\n]*\nlocal R = P%.BuffReminders\n"),
            name .. " does not read P.BuffReminders in its header")
    end
    assert((name == "Controller.lua") == (code:find("S.Install(", 1, true) ~= nil), name .. " install mismatch")
end
do
    local item, restAura, xpAura = 211527, 429959, 1243969
    local food, plainFood = 6290, 4540
    local maxLevel, cached, requested = false, false, 0
    local oldGameRules, oldItem, oldBags, oldConfig = GameRulesUtil, C_Item, bagItems, module.config
    local oldLastFood, oldAfter = module.stock.lastFood, C_Timer.After
    local refreshFood
    local function Fire(event, ...) eventFrame.OnEvent(eventFrame, event, ...) end
    C_Timer.After = function(delay, callback)
        if delay == 0 then refreshFood = callback else oldAfter(delay, callback) end
    end
    GameRulesUtil = { IsPlayerAtEffectiveMaxLevel = function() return maxLevel end }
    C_Item = setmetatable({}, { __index = oldItem })
    C_Item.IsItemDataCachedByID = function(id) return id ~= food or cached end
    C_Item.RequestLoadItemDataByID = function(id) if id == food then requested = requested + 1 end end
    C_Item.GetItemInfoInstant = function() return nil, nil, nil, nil, nil, 0, 5 end
    C_Item.GetItemSpell = function(id)
        if id == food and cached then return "Spell 1248377", 1248378 end
        if id == plainFood then return "Food", 433 end
        if id == 249876 then return "Spell 1249919", 1249919 end
        if id == 249877 then return "Spell 1249919", 1249920 end
    end
    NS.Client.isForever, NS.Client.modernEquipment = true, false
    inventory, bagItems = { [item] = 1, [food] = 1, [plainFood] = 1 }, { food, plainFood }
    module.config = { spellIDs = "", items = "", mainHandItem = "", offHandItem = "",
        foreverSleepingBag = true, foreverWellFed = true, foodChoice = tostring(plainFood),
        size = 38, spacing = 5, columns = 6,
        borderColor = "e8b855", point = 1, x = 0, y = 0, remindBeforeMinutes = 5 }
    module:Enable()
    local buttons = module.view.buttons
    assert(module.view.mask == 3 and buttons[1].attributes["*item1"] == "item:211527")
    assert(requested == 1 and not buttons[2].attributes["*item1"], "pending food must be an inert notice")
    cached = true
    Fire("ITEM_DATA_LOAD_RESULT", food, true)
    assert(refreshFood, "item data must schedule a refresh outside the bag compile")()
    assert(buttons[2].attributes["*item1"] == "item:6290", "only buff food is usable from the reminder")
    for _, drink in ipairs({ 249876, 249877 }) do
        inventory[drink], bagItems = 1, { plainFood, drink }
        Fire("BAG_UPDATE_DELAYED")
        assert(buttons[2].attributes["*item1"] == "item:" .. drink, "Well Fed drink missing from reminder")
        inventory[drink] = nil
    end
    bagItems = { food, plainFood }
    Fire("BAG_UPDATE_DELAYED")
    assert(buttons[2].attributes["*item1"] == "item:6290", "the drink displaced stocked food after removal")
    local rested = { spellId = restAura, auraInstanceID = 1701, applications = 2, expirationTime = now + 7000, duration = 7200 }
    auras[restAura] = rested
    Fire("UNIT_AURA", "player", { addedAuras = { rested } })
    assert(module.view.mask == 3, "two stacks must still remind")
    local resting = { spellId = 1331671, auraInstanceID = 1703 }
    auras[1331671] = resting
    Fire("UNIT_AURA", "player", { addedAuras = { resting } })
    assert(module.view.mask == 2, "an active sleeping bag kept advertising a second use")
    auras[1331671] = nil
    Fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 1703 } })
    assert(module.view.mask == 3, "getting up below three stacks failed to restore the reminder")
    rested.applications = 3
    Fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 1701 } })
    assert(module.view.mask == 2, "changing the same aura to three stacks must clear the reminder")
    rested.expirationTime = now + 120
    Fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 1701 } })
    assert(module.view.mask == 3, "Well-Rested must warn before expiry")
    rested.applications = { secret = true }
    Fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 1701 } })
    assert(module.view.mask == 2, "unreadable stacks must not be reported as missing")
    local fed = { spellId = xpAura, auraInstanceID = 1702, icon = 1, expirationTime = now + 1200, duration = 1800 }
    auras[xpAura] = fed
    Fire("UNIT_AURA", "player", { addedAuras = { fed } })
    assert(module.view.mask == 0, "a stand-alone XP food aura must satisfy Well Fed")
    auras[xpAura], auras[restAura] = nil, nil
    Fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 1701, 1702 } })
    inventory[item] = 0
    Fire("BAG_UPDATE_DELAYED")
    assert(#module.list.entries == 1 and module.list.entries[1].id == food, "the bag must be owned")
    inventory[item] = 1
    Fire("BAG_UPDATE_DELAYED")
    assert(#module.list.entries == 2, "acquiring a bag must restore the reminder")
    do
        local class, known, count = UnitClass, knownSpell, BR.ItemCount
        UnitClass = function() return "Mage", "MAGE" end
        knownSpell = function(id) return id == 759 end
        module.config.foreverManaGem = true
        module:Refresh()
        local reads = 0
        BR.ItemCount = function(id)
            if id == 8008 or id == 8007 or id == 5513 or id == 5514 then reads = reads + 1 end
            return count(id)
        end
        inventory[item] = 0
        Fire("BAG_UPDATE_DELAYED")
        assert(reads == 4 and module.notices.missingGem, "stock recompile scanned gems twice")
        reads, inventory[5514] = 0, 1
        Fire("BAG_UPDATE_DELAYED")
        assert(reads == 4 and not module.notices.missingGem, "gem-only bag update missed")
        reads, inventory[5514], inventory[item] = 0, nil, 1
        Fire("BAG_UPDATE_DELAYED")
        assert(reads == 4 and module.notices.missingGem, "gem consumption during restock missed")
        UnitClass, knownSpell, BR.ItemCount = class, known, count
        module.config.foreverManaGem = nil
        module:Refresh()
    end
    Fire("PLAYER_LEVEL_UP")
    assert(#module.list.entries == 2, "the early event still sees the previous level")
    maxLevel = true
    Fire("PLAYER_LEVEL_CHANGED")
    assert(#module.list.entries == 1 and module.list.entries[1].id == food, "the reminder must stop at max level")
    module:Disable()
    NS.Client.isForever, NS.Client.modernEquipment = false, true
    module:Enable()
    assert(#module.list.entries == 0 and not eventFrame.events.PLAYER_LEVEL_CHANGED and not eventFrame.events.ITEM_DATA_LOAD_RESULT,
        "Retail must ignore Forever reminders carried over in a profile")
    module:Disable()
    GameRulesUtil, C_Item, bagItems, module.config = oldGameRules, oldItem, oldBags, oldConfig
    inventory, module.stock.lastFood = nil, oldLastFood
    C_Timer.After = oldAfter
end

-- These cases also run when other tests load this harness, so preserve the
-- native fixtures those tests build on.
local foreverGlobals = { "UnitClass", "UnitExists", "UnitIsConnected", "UnitIsVisible", "UnitIsDeadOrGhost", "IsInRaid",
    "GetNumSubgroupMembers", "UnitIsUnit", "UnitCreatureFamily", "GetInstanceInfo", "GetInventoryItemID", "C_Minimap", "bit" }
local savedGlobals = {}
for _, key in ipairs(foreverGlobals) do savedGlobals[key] = _G[key] end
local savedAuraByName = C_UnitAuras.GetAuraDataBySpellName
local savedItemInfo, savedUsable, savedWeaponEnchant = C_Item.GetItemInfoInstant, C_Item.IsUsableItem, C_Item.GetWeaponEnchantInfo
local savedEnchantEnum, savedSlotEnum = Enum.ItemEnchantType, Enum.WeaponSlot
local savedKnownSpell, savedAuras, savedInventory, savedConfig = knownSpell, auras, inventory, module.config
local savedForever, savedModern = NS.Client.isForever, NS.Client.modernEquipment

-- A rank learned without rank one and the talent's separate buff family.
do
    NS.Client.isForever = true
    local roster = { player = "PRIEST", party1 = "MAGE", party2 = "ROGUE" }
    UnitClass = function(unit) return roster[unit], roster[unit] end
    UnitExists, UnitIsConnected, UnitIsVisible = function() return true end, function() return true end, function() return true end
    UnitIsDeadOrGhost, IsInRaid = function() return false end, function() return false end
    GetNumSubgroupMembers = function() return 2 end
    UnitIsUnit = function(a, b) return a == b end
    knownSpell = function(id) return id == 10938 or id == 27841 or id == 10958 or id == 976 end
    local owner = Owner({ config = { classBuff = true, groupBuff = true, spellIDs = "", items = "",
        mainHandItem = "", offHandItem = "" } })
    assert(#BR.BuildEntries(owner) == 2, "an existing priest profile cannot gain the situational reminder by default")
    owner.config.foreverShadowProtection = true
    owner.config.spellIDs = "10957, 27683"
    local entries = BR.BuildEntries(owner)
    local fortitude, spirit, protection = entries[1], entries[2], entries[3]
    assert(#entries == 3 and protection and protection.id == 10958 and protection.group,
        "Shadow Protection must use the highest known rank and deduplicate manually tracked ranks and Prayer")
    assert(fortitude and fortitude.id == 10938, "learned high-rank Fortitude retired the reminder")
    assert(spirit and spirit.id == 27841 and spirit.group, "learned Divine Spirit did not get its own group reminder")
    local prayerName, shadowPrayer = BR.RankName(27681), BR.RankName(27683)
    local shadowRank, rogueProtected = BR.RankName(976), false
    C_UnitAuras.GetAuraDataBySpellName = function(unit, name)
        if unit ~= "party2" and name == prayerName then return { spellId = 27681 } end
        if (unit == "player" or unit == "party2" and rogueProtected) and name == shadowPrayer then return { spellId = 27683 } end
        if unit == "party1" and name == shadowRank then return { spellId = 976 } end
    end
    BR.RefreshGroup(owner)
    assert(not BR.GroupPresent(owner, fortitude) and fortitude.missingCount == 3, "Spirit counted as Fortitude")
    assert(BR.GroupPresent(owner, spirit), "Prayer of Spirit did not satisfy the mana users while skipping a Rogue")
    local protected, missingTarget = BR.GroupPresent(owner, protection)
    assert(protected == false and protection.missingCount == 1 and missingTarget == "party2",
        "the missing Rogue must receive Shadow Protection without requesting Spirit")
    owner.config.raidBuffOverview = true
    BR.BuildRaidOverview(owner, true)
    local rows = owner.raid.rows
    assert(rows[#rows - 1].id == 14752 and rows[#rows].id == 976, "raid preview did not keep both priest extras in order")
    owner.config.foreverShadowProtection = false
    BR.BuildRaidOverview(owner, true)
    assert(rows[#rows].id == 14752, "disabled Shadow Protection left a raid overview row")
    owner.config.foreverShadowProtection = true
    owner.config.raidBuffOverview = false
    rogueProtected = true
    BR.RefreshGroup(owner, "party2")
    assert(BR.GroupPresent(owner, protection), "Prayer of Shadow Protection did not complete the same group aura family")
    owner.config.spellIDs = ""
    C_UnitAuras.GetAuraDataBySpellName = function(unit, name)
        if unit == "player" and name == prayerName then return { spellId = 27681 } end
    end
    BR.RefreshGroup(owner)
    local present, target = BR.GroupPresent(owner, spirit)
    assert(present == false and spirit.missingCount == 1 and target == "party1", "a group reminder would recast a single-target buff on the already-buffed player")
    local oldConfig = module.config
    for key, value in pairs({ size = 38, spacing = 5, columns = 6, borderColor = "e8b855", point = 1,
        x = 0, y = 0, remindBeforeMinutes = 0 }) do owner.config[key] = value end
    module.config = owner.config
    module:Enable()
    assert(module.view.buttons[2].attributes.unit == "party1", "the secure Spirit button did not bind the missing member")
    module:Disable()
    module.config = oldConfig
    knownSpell = function(id) return id == 27681 end
    entries = BR.BuildEntries(owner)
    assert(#entries == 1 and entries[1].id == 27681 and not entries[1].groupTarget,
        "group rank must remain a self-targeted cast without the single-target spell")
    knownSpell = function(id) return id == 27683 end
    entries = BR.BuildEntries(owner)
    assert(#entries == 1 and entries[1].id == 27683 and not entries[1].groupTarget,
        "Prayer alone must provide the Shadow Protection family with the existing group target rules")
    NS.Client.isForever = false
    entries = BR.BuildEntries(owner)
    assert(#entries == 0, "the Forever Shadow Protection family escaped to Retail")
    NS.Client.isForever = true
end

do
    local function Fire(event, ...) eventFrame.OnEvent(eventFrame, event, ...) end
    local function Entry(id)
        for index, entry in ipairs(module.list.entries) do
            if entry.id == id then return entry, module.view.buttons[index] end
        end
    end
    local function Start(overrides)
        module.config = { spellIDs = "", items = "", mainHandItem = "", offHandItem = "",
            size = 38, spacing = 5, columns = 6, borderColor = "e8b855", point = 1, x = 0, y = 0, remindBeforeMinutes = 0 }
        for key, value in pairs(overrides) do module.config[key] = value end
        module:Enable()
    end
    NS.Client.isForever, NS.Client.modernEquipment = true, false
    local class, dungeon, pet, knows, track, weaponEnchants = "ROGUE", false, false, {}, {}, {}
    UnitClass = function() return class, class end
    UnitExists = function(unit) return unit == "player" or unit == "pet" and pet end
    UnitCreatureFamily = function() return "Imp", 23 end
    knownSpell = function(id) return knows[id] == true end
    GetInstanceInfo = function() return "Place", dungeon and "party" or "none" end
    GetInventoryItemID = function(_, slot) if slot == 16 then return 1234 end end
    C_Item.GetItemInfoInstant = function(id) return id, nil, nil, "INVTYPE_WEAPON", nil, 2, 7 end
    C_Item.IsUsableItem = function(id) return id ~= 250328 end
    C_UnitAuras.GetAuraDataBySpellName = function() end
    Enum.ItemEnchantType, Enum.WeaponSlot = { Imbue = 3, Temporary = 2 }, { MainHand = 0, OffHand = 1 }
    C_Item.GetWeaponEnchantInfo = function(slot) assert(slot == 0); return weaponEnchants end
    bit = bit or { band = function(mask, power) return math.floor(mask / power) % 2 * power end }
    inventory = { [281371] = 1, [250328] = 1, [9179] = 1, [12643] = 1, [12404] = 1, [8928] = 1 }
    auras = {}
    Start({ foreverMagicalAwareness = true, foreverIntellect = true, foreverWeaponImbues = true, foreverWeaponItems = true })
    assert(not Entry(281371), "the dungeon buff escaped into the open world")
    assert(Entry(9179) and not Entry(250328), "an unusable high-rank elixir prevented a usable one")
    assert(not Entry(12643), "weightstone selected for a sword")
    local poison, poisonButton = Entry(8928)
    local stone, stoneButton = Entry(12404)
    assert(poison and stone and poison.enchantLayer == "imbue" and stone.enchantLayer == "temporary",
        "a poison and a stone must occupy independent layers on the same weapon")
    assert(poisonButton.attributes["target-slot"] == 16 and stoneButton.attributes["target-slot"] == 16,
        "a weapon enchant click must supply the actual inventory slot")
    weaponEnchants = { { enchantType = 2, hasEnchant = true, timeLeft = 1700000 } }
    Fire("WEAPON_ENCHANT_CHANGED")
    assert(poison.present == false and stone.present == true, "a temporary enchant hid a missing poison")
    weaponEnchants = { { enchantType = 3, hasEnchant = true, timeLeft = 1700000 } }
    Fire("WEAPON_ENCHANT_CHANGED")
    assert(poison.present == true and stone.present == false, "a poison hid a missing temporary enchant")
    weaponEnchants = { { enchantType = { secret = true }, hasEnchant = true, timeLeft = 1700000 } }
    Fire("WEAPON_ENCHANT_CHANGED")
    assert(poison.present == nil and stone.present == nil, "an unreadable enchant was treated as empty")
    dungeon = true
    Fire("ZONE_CHANGED_NEW_AREA")
    local censer, censerButton = Entry(281371)
    assert(censer and censer.aura == 1297774 and censerButton.attributes["*item1"] == "item:281371",
        "Elemental Attractor did not bind to Magical Awareness in a dungeon")
    local awareness = { spellId = 1297774, auraInstanceID = 3010 }
    auras[1297774] = awareness
    Fire("UNIT_AURA", "player", { addedAuras = { awareness } })
    assert(censer.present == true, "Magical Awareness aura did not hide its reminder")
    inventory[281371], inventory[275730] = nil, 1
    Fire("BAG_UPDATE_DELAYED")
    assert(Entry(275730) and not Entry(281371), "the other faction's item did not replace spent stock")
    module:Disable()

    do
        local instance, talent, saved = GetInstanceInfo, NS.Client.ForeverBuild, inventory
        GetInstanceInfo = function() return "Hyjal", "raid" end
        NS.Client.ForeverBuild = function() return "shadow" end
        class, inventory = "PRIEST", { [13512] = 1, [13454] = 1, [9155] = 1, [9264] = 1, [13452] = 1, [13511] = 1 }
        auras = { [17627] = { spellId = 17627, auraInstanceID = 4111 } }
        Start({ foreverRaidElixirs = true, foreverRaidFlask = true, foreverAgility = true })
        local flask, flaskButton = Entry(13512)
        assert(flask and flask.present and flaskButton.attributes["*item1"] == "item:13512", "another flask satisfies the flask slot")
        local arcane = assert(Entry(13454), "caster elixir missing")
        assert(not arcane.present and Entry(9264) and Entry(13452) and #module.list.entries == 4,
            "flask, crit, school and spell power must stack without duplicate stat reminders")
        auras[11390] = { spellId = 11390, auraInstanceID = 4120 }
        Fire("UNIT_AURA", "player", { addedAuras = { auras[11390] } })
        assert(arcane.present and not Entry(9264).present, "a lower rank only satisfies its own family")
        inventory[13454] = nil
        Fire("BAG_UPDATE_DELAYED")
        assert(Entry(9155) and not Entry(13454), "lower rank did not take over")
        auras[11390] = nil
        Fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 4120 } })
        assert(Entry(9155).present == false, "lost elixir was not detected")
        NS.Client.ForeverBuild = function() return "holyPriest" end
        inventory[250333], inventory[250341] = 1, 1
        Fire("ACTIVE_TALENT_GROUP_CHANGED")
        assert(Entry(13511) and Entry(250333) and Entry(250341) and not Entry(9264), "healer picks after respec")
        NS.Client.ForeverBuild = function() return "shadow" end
        Fire("TRAIT_CONFIG_UPDATED")
        assert(Entry(9264) and not Entry(250333), "passive changes can move points between trees")
        NS.Client.ForeverBuild = function() return "holyPriest" end
        Fire("SPELLS_CHANGED")
        RunSpellTick()
        assert(Entry(250333) and not Entry(9264), "spellbook change did not refresh the kit")
        GetInstanceInfo = instance
        Fire("ZONE_CHANGED_NEW_AREA")
        assert(not Entry(13511) and not Entry(250333) and not Entry(250341), "raid items outside a raid")
        module:Disable()
        GetInstanceInfo = function() return "Hyjal", "raid" end
        NS.Client.ForeverBuild = function() return "fury" end
        class, inventory, auras = "WARRIOR", { [250351] = 1, [9206] = 1, [13510] = 1 }, {}
        Start({ foreverRaidElixirs = true, foreverRaidFlask = false })
        assert(Entry(250351) and not Entry(9206) and not Entry(13510), "Grizzly already grants strength and crit")
        inventory[13452] = 1
        Fire("BAG_UPDATE_DELAYED")
        assert(Entry(13452) and Entry(9206) and not Entry(250351), "Mongoose leaves strength open")
        module:Disable()
        GetInstanceInfo = instance
        inventory, NS.Client.ForeverBuild, auras = saved, talent, {}
    end

    class, dungeon, knows = "HUNTER", false, { [2383] = true, [2481] = true }
    local trackingReads = 0
    C_Minimap = {
        GetNumTrackingTypes = function() trackingReads = trackingReads + 1; return #track end,
        GetTrackingInfo = function(index) return track[index] end,
    }
    Start({ foreverGatherTracking = true, foreverFindTreasure = true })
    assert(eventFrame.events.MINIMAP_UPDATE_TRACKING)
    local gather = assert(Entry(2383))
    local treasure = assert(Entry(2481))
    assert(gather.present == false and treasure.present == false)
    track = { { type = "spell", spellID = 2481, active = true } }
    Fire("MINIMAP_UPDATE_TRACKING")
    assert(gather.present == false and treasure.present == true, "a Dwarf racial filled the shared gathering slot")
    track[2] = { type = "spell", spellID = 1494, active = true }
    Fire("MINIMAP_UPDATE_TRACKING")
    assert(gather.present == true and treasure.present == true, "class tracking and Treasure must register independently")
    local readsBefore = trackingReads
    Fire("UNIT_AURA", "player", { addedAuras = { { spellId = 111, auraInstanceID = 211 } } })
    assert(trackingReads == readsBefore, "an unrelated aura rescanned active minimap trackers")
    module.config.foreverGatherTracking = false
    module:Refresh()
    assert(eventFrame.events.MINIMAP_UPDATE_TRACKING and not eventFrame.events.UNIT_AURA,
        "Find Treasure registered an unused aura listener")
    module:Disable()
    assert(not eventFrame.events.MINIMAP_UPDATE_TRACKING, "a disabled module kept the tracking listener")

    class, knows = "WARLOCK", { [18788] = true, [688] = true }
    inventory[13701] = 1
    local itemInfo = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(id) return id, nil, nil, "INVTYPE_WEAPONOFFHAND", nil, 2, 7 end
    Start({ foreverWeaponImbues = true })
    assert(not Entry(13701), "Firestone was offered for an off-hand-only weapon")
    module:Disable()
    C_Item.GetItemInfoInstant = itemInfo
    Start({ classReminders = true, classDemonicSacrifice = true })
    assert(Entry(688) and not Entry(18788), "Sacrifice tried to cast at an absent pet")
    pet = true
    Fire("UNIT_PET", "player")
    local sacrifice, button = Entry(18788)
    assert(sacrifice and button.attributes.unit == "pet", "a summon did not rebind Demonic Sacrifice to the demon")
    local felEnergy = { spellId = 18792, auraInstanceID = 3013 }
    auras[18792] = felEnergy
    Fire("UNIT_AURA", "player", { addedAuras = { felEnergy } })
    assert(sacrifice.present == true, "another demon's Sacrifice buff did not satisfy the reminder")
    module:Disable()

    NS.Client.isForever, NS.Client.modernEquipment = false, true
    Start({ foreverWeaponItems = true, foreverMagicalAwareness = true, foreverGatherTracking = true, foreverIntellect = true })
    assert(#module.list.entries == 0 and not eventFrame.events.MINIMAP_UPDATE_TRACKING, "Forever presets leaked into Retail")
    -- Refresh while suspended in combat defers without compiling or re-registering display events,
    -- then runs one direct full Update("all") on regen without a stale Update("visual") first.
    local compiled, modes = 0, {}
    local origCompile, origUpdate = module.Compile, module.Update
    module.Compile = function(self, ...) compiled = compiled + 1; return origCompile(self, ...) end
    module.Update = function(self, mode, ...) modes[#modes + 1] = mode; return origUpdate(self, mode, ...) end
    Fire("PLAYER_REGEN_DISABLED")
    assert(module.listen.suspended == true and not eventFrame.events.UNIT_AURA)
    module:Refresh()
    assert(compiled == 0 and #modes == 0 and module.listen.refreshOwed == true and not eventFrame.events.UNIT_AURA,
        "Refresh while suspended must defer until combat ends")
    Fire("PLAYER_REGEN_ENABLED")
    assert(compiled >= 1 and not module.listen.suspended and not module.listen.refreshOwed,
        "deferred Refresh did not run when combat ended")
    assert(#modes == 1 and modes[1] == "all",
        "deferred Refresh must run one direct Update('all') without a premature Update('visual'), got " .. tostring(modes[1]))
    module.Compile, module.Update = origCompile, origUpdate
    module:Disable()
end

for _, key in ipairs(foreverGlobals) do _G[key] = savedGlobals[key] end
C_UnitAuras.GetAuraDataBySpellName = savedAuraByName
C_Item.GetItemInfoInstant, C_Item.IsUsableItem, C_Item.GetWeaponEnchantInfo = savedItemInfo, savedUsable, savedWeaponEnchant
Enum.ItemEnchantType, Enum.WeaponSlot = savedEnchantEnum, savedSlotEnum
knownSpell, auras, inventory, module.config = savedKnownSpell, savedAuras, savedInventory, savedConfig
NS.Client.isForever, NS.Client.modernEquipment = savedForever, savedModern

print("Suite buff reminders: secure pool, targeted checks, Rogue spec poisons, advance warnings, restricted aura suppression, combat silence and cleanup passed")

return {
    namespace = private, module = module, events = eventFrame.events, runAfter = RunAfter, runSpellTick = RunSpellTick,
    fire = function(event, ...) eventFrame.OnEvent(eventFrame, event, ...) end,
}
