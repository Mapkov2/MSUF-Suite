local root = assert(arg[1], "repository root required")
local secret = {}
local afk, portraitFails, combat, checks = false, false, false, 0
local cameraStarts, cameraStops, sceneSetups = 0, 0, 0
local actor = { fileID = 0 }
function actor:ClearModel() self.cleared = (self.cleared or 0) + 1 end
function actor:GetModelFileID() return self.fileID end
function actor:SetModelByUnit(unit, sheathe, dress, hideWeapons, native)
    assert(unit == "player" and sheathe and dress and hideWeapons == false and native)
    self.nativeCalls = (self.nativeCalls or 0) + 1
end
function actor:UseUnitSheatheCategory(value) assert(value == true) end
function actor:SetOnModelLoadedCallback(callback)
    self.onModelLoaded = callback
end
local deferred, nextFrame
local installed, formMode
local formActor = { fileID = 0 }
for key, value in pairs(actor) do
    if type(value) == "function" then formActor[key] = value end
end
ANIMAL_FORMS = { [1] = { actorTag = "flight" } }
GetShapeshiftFormID = function() return formMode and 1 or nil end

local function Frame(kind)
    local frame = { kind = kind, shown = true, effectiveScale = 1 }
    if kind == "ModelScene" then
        function frame:ReleaseAllActors()
            actor:ClearModel()
            if formMode then formActor:ClearModel() end
        end
        function frame:GetPlayerActor(tag)
            if tag == "flight" then return formMode and formActor or nil end
            if formMode == "only" then return nil end
            return actor
        end
        function frame:EnumerateActiveActors()
            return next, { [formActor] = true }, nil
        end
    end
    function frame:CreateTexture() return Frame("Texture") end
    function frame:CreateFontString() return Frame("FontString") end
    function frame:Hide() self.shown = false end
    function frame:Show() self.shown = true end
    function frame:IsShown() return self.shown end
    function frame:SetShown(value) self.shown = value == true end
    function frame:SetTexture(path) self.texture = path end
    function frame:SetText(value) self.text = value end
    function frame:SetTextColor(r, g, b) self.color = { r, g, b } end
    function frame:GetEffectiveScale() return self.effectiveScale or 1 end
    function frame:SetScale(value) self.scale = value end
    function frame:SetPoint(...) self.point = { ... } end
    function frame:SetSize(width, height) self.width, self.height = width, height end
    function frame:EnableMouse(value) self.mouse = value end
    function frame:IsMouseMotionFocus() return rawget(self, "motionFocus") end
    function frame:SetScript(name, callback) self[name] = callback end
    frame.events = {}
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterAllEvents() self.events = {} end
    function frame:SetPropagateKeyboardInput(value) self.propagate = value end
    return setmetatable(frame, { __index = function() return function() end end })
end

UIParent = Frame("UIParent")
UIParent.GetWidth = function() return 1200 end
UIParent.GetHeight = function() return 750 end
UIParent.effectiveScale = .8
UIParent.alpha = .85
UIParent.GetAlpha = function(self) return self.alpha end
UIParent.SetAlpha = function(self, value) self.alpha = value end
WorldFrame = Frame("WorldFrame")
Minimap = Frame("Minimap")
local firstName, surname = "Tester", nil
UnitName = function() return firstName, surname end
GetZoneText = function() return "Test zone" end
UnitClass = function() return "Mage" end
UnitLevel = function() return 80 end
-- PaperDollInfoDocumentation.lua: both clients have it; the answer is the
-- character sheet's own (Retail shows no ranged slot).
-- UnitUsesAmmo exists on WoW Forever only (the sheet's own gate for its ammo slot).
local rangedShown, usesAmmo = false, false
C_PaperDollInfo = { IsRangedSlotShown = function() return rangedShown end }
UnitUsesAmmo = function(unit) assert(unit == "player"); return usesAmmo end
GetInventoryItemTexture = function(unit, slot)
    assert(unit == "player")
    return 1000 + slot
end
-- 12.x item links carry the named quality token |cnIQ<quality>: (live and
-- forever ColorManager.lua), never |cffRRGGBB.
GetInventoryItemLink = function(unit, slot)
    assert(unit == "player")
    if slot == 1 then return "|cnIQ3:|Hitem:1::::::::80:::::|h[Test Helm]|h|r" end
end
GetInventoryItemQuality = function(unit, slot)
    assert(unit == "player")
    if slot == 1 then return 3 end
end
-- Blizzard_Colors fills it from the quality colors, overrides included.
ITEM_QUALITY_COLORS = { [3] = { r = 0, g = 0.44, b = 0.87 } }
ModelSceneUtil = { SetUpCharacterSheetScene = function(scene)
    assert(scene.kind == "ModelScene")
    sceneSetups = sceneSetups + 1
    -- Blizzard releases scene actors and clears their load callbacks here.
    actor.onModelLoaded = nil
    formActor.onModelLoaded = nil
end }
MoveViewLeftStart = function(speed)
    assert(speed > 0 and speed < .1)
    cameraStarts = cameraStarts + 1
end
MoveViewLeftStop = function() cameraStops = cameraStops + 1 end
SetPortraitTexture = function(texture, unit)
    assert(unit == "player")
    -- A missing portrait leaves the texture unchanged (the API has no result).
    if portraitFails then return end
    texture.portraitUnit = unit
end
UnitIsAFK = function(unit)
    assert(unit == "player")
    checks = checks + 1
    return afk
end
GetTime = function() return 1 end
C_Timer = { After = function(delay, callback)
    if delay == 0 then
        assert(not nextFrame)
        nextFrame = callback
        return
    end
    assert(delay == .1 and deferred == nil)
    deferred = callback
end }

local events, createdFrames = {}, nil
-- A distinct media path proves the screen reads MSUF's shared font constant.
local SUITE_FONT = "Interface\\AddOns\\Test\\SuiteFont.ttf"
local fontWrites = 0
local suite = {
    FontRevision = 0,
    GlobalFontPath = function() return SUITE_FONT end,
    Public = function(value) return value ~= secret end,
    CreateFrame = function(kind, name, parent)
        local frame = Frame(kind)
        frame.parent = parent
        if createdFrames then createdFrames[#createdFrames + 1] = frame end
        return frame
    end,
    CreateTexture = function(_, ...) return Frame("Texture") end,
    CreateFontString = function(_, ...) return Frame("FontString") end,
    SetFont = function(label, path)
        fontWrites = fontWrites + 1
        label.fontPath = path or SUITE_FONT
        return true
    end,
    Install = function(id, module) assert(id == "afkScreen"); installed = module end,
    -- The translation lookup (Platform.lua) and Blizzard's global strings
    -- with that fallback (Surfaces.lua).
    Text = function(text) return text end,
    BlizzardText = function(global, english)
        local value = global and _G[global]
        if type(value) == "string" and value ~= "" then return value end
        return english
    end,
}
-- A client-localized slot name from GlobalStrings.
SHOULDERSLOT = "Schulter"
-- Shared readers as defined by MSUF_Suite/Core/Platform.lua (aliased by Runtime.lua).
function suite.PublicText(value)
    return suite.Public(value) and type(value) == "string" and value ~= "" and value or nil
end
function suite.Number(value)
    return suite.Public(value) and type(value) == "number" and value == value
end
local NS = { MSUFMedia = { font = SUITE_FONT }, Client = { isForever = false, SupportsEvent = function() return true end }, HostBridge = {},
    Dispatch = function(callback, ...) return callback(...) end }
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", NS)
function NS.InCombat() return combat end
-- The slot list and count the screen shares with its menu preview come from
-- the real catalog file (HUD.lua); its count follows NS.Client.
do
    local defaults, catalog = dofile(root .. "/tools/tests/suite_test_support.lua").CatalogDefaults(root, "afkScreen", "HUD", NS.Client)
    suite.Config = function() return defaults end
    NS.AFKLayouts, NS.AFKFieldOn, NS.AFKClassicInset = catalog.AFKLayouts, catalog.AFKFieldOn, catalog.AFKClassicInset
    NS.RGB = function() return .88, .69, .42 end
    NS.AFKSlots, NS.AFK_RANGED_ROW, NS.AFK_AMMO_ROW, NS.AFKSlotCount =
        catalog.AFKSlots, catalog.AFK_RANGED_ROW, catalog.AFK_AMMO_ROW, catalog.AFKSlotCount
end
-- The shipped context timers on each module's stub context.
local TimerContext = dofile(root .. "/tools/tests/suite_test_support.lua").ModuleTimers(root, suite, NS)
local InCombatOption = dofile(root .. "/tools/tests/suite_test_support.lua").InCombatOption
-- STYLE > Shapes stays square here: the painters paint the colors the screen always had.
NS.Shape = { Revision = function() return 0 end, Family = function() return "square" end, Lean = function() return 1 end }
NS.Skin = { PaintPanelFill = function(texture, _, _, r, g, b, a) texture:SetColorTexture(r, g, b, a) return false end }
dofile(root .. "/tools/tests/suite_test_support.lua").IconSampling(root, suite)
local private = { NS = NS, Suite = suite }
assert(loadfile(root .. "/MSUF_Suite_HUD/AFKScreen.lua"))("MSUF_Suite_Modules", private)
local module = assert(installed)
module.active = true
local eventUnits = {}
module.context = TimerContext("afkScreen", module, { Event = function(_, event, callback, allowCombat, unit)
    assert(InCombatOption(allowCombat))
    events[event] = callback
    eventUnits[event] = unit
end, RemoveEvent = function(_, event) events[event] = nil end })

module:Enable()
assert(not events.PLAYER_STARTED_MOVING, "idle movement must not dispatch to AFK")
assert(events.PLAYER_FLAGS_CHANGED and events.UNIT_FLAGS
    and events.PLAYER_ENTERING_WORLD and events.PLAYER_LEAVING_WORLD
    and events.PLAYER_REGEN_DISABLED and not events.PLAYER_REGEN_ENABLED)
assert(not module.host and checks == 1, "inactive players should allocate no screen")
assert(not events.GLOBAL_MOUSE_DOWN and not events.GLOBAL_MOUSE_UP)
assert(eventUnits.UNIT_FLAGS == "player" and eventUnits.PLAYER_FLAGS_CHANGED == nil,
    "UNIT_FLAGS must be registered for the player only")

afk = true
events.PLAYER_FLAGS_CHANGED(module, "PLAYER_FLAGS_CHANGED", "party1")
assert(checks == 1, "another unit should not trigger the screen")
events.PLAYER_FLAGS_CHANGED(module, "PLAYER_FLAGS_CHANGED", "player")
assert(module.host:IsShown() and module.model and module.fallback.portraitUnit == "player"
    and module.name.text == "Tester" and module.class.text == "LEVEL 80  /  Mage",
    "AFK should show the character sheet and player details: "
        .. tostring(module.model and module.model.kind) .. ", "
        .. tostring(module.fallback.portraitUnit) .. ", "
        .. tostring(module.name.text) .. ", " .. tostring(module.class.text))
do
    local getZone = GetZoneText
    GetZoneText = function() return "Next zone" end
    events.ZONE_CHANGED_NEW_AREA(module, "ZONE_CHANGED_NEW_AREA")
    assert(module.zone.text == "Next zone", "an open AFK screen kept the previous flight zone")
    GetZoneText = getZone
end
assert(module.name.fontPath == SUITE_FONT, "AFK text must use MSUF's shared font")
local layoutWrites = fontWrites
assert(events.PLAYER_STARTED_MOVING and layoutWrites > 0, "movement must dismiss an active screen")
module:Refresh()
assert(fontWrites == layoutWrites, "an unchanged font revision repainted the AFK labels")
suite.FontRevision = suite.FontRevision + 1
module:Refresh()
assert(fontWrites == 2 * layoutWrites, "a visible AFK screen missed a font change")
Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
NS.Client.isForever, firstName, surname = true, "Torven", "Steinweg"
events.UNIT_FLAGS(module, "UNIT_FLAGS", "player")
assert(module.name.text == "Tester", "the active AFK screen should not be rebuilt on status events")
assert(module.host.parent == WorldFrame and UIParent.alpha == 0,
    "AFK presentation should remain visible while regular UI fades out")
assert(not Minimap:IsShown(), "native minimap markers should hide while AFK")
assert(math.abs(module.panel.scale - (1200 / 2120) * .8) < .0001,
    "WorldFrame presentation must retain the UIParent visual scale: "
        .. tostring(module.panel.scale))
assert(#module.icons == 18 and module.icons[1].texture == 1001
    and module.icons[17].texture == 1016 and module.icons[18].texture == 1017
    and module.itemNames[1].text == "Test Helm" and module.captions[1].text == "Head"
    and module.itemNames[2].text == "Neck" and module.itemNames[3].text == "Schulter",
    "equipped items and names should flank the character, with Blizzard's slot names")
local helmColor = module.itemNames[1].color
assert(helmColor[1] == 0 and helmColor[2] == 0.44 and helmColor[3] == 0.87,
    "an equipped item's name lost its quality color: " .. table.concat(helmColor, " "))
assert(sceneSetups == 1 and cameraStarts == 1 and cameraStops == 0,
    "AFK should set up the model scene and start one camera orbit")
actor.fileID = 12345
assert(type(actor.onModelLoaded) == "function", "actor load callback must use the ModelSceneActor API")
actor.onModelLoaded(actor)
assert(not module.fallback:IsShown() and not module.fallbackNote:IsShown(),
    "loaded 3D actor should replace the portrait fallback")
assert(actor.nativeCalls == 1, "the AFK scene should request the equipped native model")
events.UNIT_FLAGS(module, "UNIT_FLAGS", "player")
assert(cameraStarts == 1, "repeated status events must not restart the camera")

afk = secret
events.UNIT_FLAGS(module, "UNIT_FLAGS", "player")
assert(module.host:IsShown(), "secret AFK state must preserve the last known state")
assert(deferred, "secret state should receive one check after the chat event")
local before = checks
events.PLAYER_FLAGS_CHANGED(module, "PLAYER_FLAGS_CHANGED", secret)
assert(checks == before + 1 and deferred,
    "secret event unit should trigger a safe player recheck")

afk = false
local recheck = deferred
deferred = nil
recheck()
assert(not module.host:IsShown(), "deferred check should dismiss a cleared AFK state")
assert(not events.ZONE_CHANGED_NEW_AREA, "the zone watch survived AFK")
assert(cameraStops == 1, "leaving AFK should stop the camera")
assert(UIParent.alpha == .85, "leaving AFK should restore the previous UI alpha")
assert(Minimap:IsShown(), "leaving AFK should restore the minimap")
events.UNIT_FLAGS(module, "UNIT_FLAGS", "player")
assert(not module.host:IsShown(), "returning from AFK should dismiss the screen")

-- After the first absence, normal play must not touch the retained layout.
local hiddenWrites = fontWrites
do
    assert(not events.PLAYER_STARTED_MOVING, "movement kept waking the hidden screen")
    local shown, reads = module.host.IsShown, 0
    module.host.IsShown = function(self)
        reads = reads + 1
        return shown(self)
    end
    for _ = 1, 100 do events.UNIT_FLAGS(module, "UNIT_FLAGS", "player") end
    module.host.IsShown = shown
    assert(reads == 0, "inactive flags still query the hidden host")
    local prior = checks
    for _ = 1, 100 do module:Refresh() end
    assert(checks == prior, "hidden menu refresh polled AFK")
    for _ = 1, 3 do
        suite.FontRevision = suite.FontRevision + 1
        module:Refresh()
    end
    assert(fontWrites == hiddenWrites, "refresh restyled a hidden layout")
end
afk = secret
events.PLAYER_FLAGS_CHANGED(module, "PLAYER_FLAGS_CHANGED", "player")
assert(events.PLAYER_STARTED_MOVING, "movement must be able to cancel the initial secret check")
assert(deferred, "a slash-command event with a secret value needs one deferred check")
afk = true
actor.fileID = 0
recheck = deferred
deferred = nil
recheck()
assert(module.host:IsShown() and deferred == nil,
    "deferred check should show AFK when chat lockdown ends")
assert(fontWrites == hiddenWrites + layoutWrites, "show must apply the latest deferred font revision once")
assert(module.name.text == "Torven Steinweg", "Forever AFK should show both name parts")
assert(cameraStarts == 2, "returning to AFK should restart the orbit")
assert(UIParent.alpha == 0, "returning to AFK should fade the UI again")
assert(module.fallback:IsShown() and type(actor.onModelLoaded) == "function",
    "a released and reacquired actor must receive a new load callback")
actor.fileID = 12345
actor.onModelLoaded(actor)
assert(not module.fallback:IsShown(), "a reloaded actor should replace the portrait fallback")

afk = false
events.UNIT_FLAGS(module, "UNIT_FLAGS", "player")

portraitFails = true
actor.fileID = 0
surname = secret
afk = true
events.PLAYER_ENTERING_WORLD(module, "PLAYER_ENTERING_WORLD")
assert(module.name.text == "Torven", "secret surname should leave the public first name readable")
assert(module.host:IsShown()
    and module.fallback.texture == "Interface\\Icons\\INV_Misc_QuestionMark"
    and module.fallback:IsShown(),
    "portrait failure should keep a visible fallback")
events.PLAYER_LEAVING_WORLD(module, "PLAYER_LEAVING_WORLD")
assert(not module.host:IsShown() and cameraStops == 3,
    "world exit should dismiss the screen and stop camera movement")
assert(UIParent.alpha == .85, "world exit should restore the UI")
afk = true
firstName, surname = "Torven Steinweg", "Steinweg"
events.PLAYER_ENTERING_WORLD(module, "PLAYER_ENTERING_WORLD")
assert(module.name.text == "Torven Steinweg", "merged Forever name should not repeat the surname")
module:Disable()
assert(not module.host:IsShown() and cameraStops == 4,
    "disabling should dismiss the screen and stop the camera")
assert(UIParent.alpha == .85, "disabling should restore the UI")
portraitFails = false
installed = nil
assert(loadfile(root .. "/MSUF_Suite_HUD/AFKScreen.lua"))("MSUF_Suite_Modules", private)
local combatModule = assert(installed)
local combatEvents = {}
combatModule.active = true
combatModule.context = TimerContext("afkScreen", combatModule, {
    Event = function(_, event, callback, allowCombat)
        assert(InCombatOption(allowCombat))
        combatEvents[event] = callback
    end,
    RemoveEvent = function(_, event) combatEvents[event] = nil end,
})
combat, afk = true, true
local beforeChecks, beforeScenes, beforeStarts = checks, sceneSetups, cameraStarts
local function OnlyWake(events)
    assert(events.PLAYER_REGEN_ENABLED)
    for event in pairs(events) do assert(event == "PLAYER_REGEN_ENABLED", "combat listener left active: " .. event) end
end
combatModule:Enable()
OnlyWake(combatEvents)
assert(not combatModule.recheckJob and not NS.TestAFKScreen())
combatModule:Refresh()
assert(not combatModule.host and checks == beforeChecks
    and sceneSetups == beforeScenes and cameraStarts == beforeStarts,
    "combat during enable and refresh must not query AFK or create a scene")

combat = false
combatEvents.PLAYER_REGEN_ENABLED(combatModule, "PLAYER_REGEN_ENABLED")
assert(combatModule.host:IsShown() and combatModule.model:IsShown()
    and sceneSetups == beforeScenes + 1 and cameraStarts == beforeStarts + 1,
    "AFK can appear after combat ends")
assert(combatEvents.PLAYER_FLAGS_CHANGED and combatEvents.UNIT_FLAGS
    and combatEvents.PLAYER_STARTED_MOVING,
    "AFK status events should resume after combat")

afk = secret
combatEvents.UNIT_FLAGS(combatModule, "UNIT_FLAGS", "player")
assert(deferred, "secret status should have one pending recheck")
combat = true
combatEvents.PLAYER_REGEN_DISABLED(combatModule, "PLAYER_REGEN_DISABLED")
OnlyWake(combatEvents)
assert(not combatModule.modelActor and actor.onModelLoaded == nil and actor.cleared)
assert(not combatModule.host:IsShown() and not combatModule.model:IsShown()
    and UIParent.alpha == .85 and Minimap:IsShown()
    and not combatModule.cameraSpinning,
    "combat start must hide the model, stop the camera and restore the UI/minimap")

beforeChecks = checks
local pending = deferred
deferred = nil
pending()
local combatWrites = fontWrites
suite.FontRevision = suite.FontRevision + 1
combatModule:Refresh()
assert(fontWrites == combatWrites, "combat refreshed a hidden AFK layout")
assert(checks == beforeChecks and sceneSetups == beforeScenes + 1,
    "pending rechecks and refresh must do no AFK or scene work in combat")

combat, afk = false, false
combatEvents.PLAYER_REGEN_ENABLED(combatModule, "PLAYER_REGEN_ENABLED")
assert(not combatModule.host:IsShown() and combatEvents.PLAYER_FLAGS_CHANGED,
    "post-combat state should resume without showing a non-AFK player")
afk = true
combatEvents.PLAYER_FLAGS_CHANGED(combatModule, "PLAYER_FLAGS_CHANGED", "player")
assert(combatModule.host:IsShown(), "AFK should work again after combat")
-- Combat that starts before PLAYER_REGEN_DISABLED arrives closes the scene
-- on the next status event without querying AFK (InCombatLockdown is never
-- secret: Blizzard's secure code tests it directly).
combat = true
beforeChecks = checks
combatEvents.UNIT_FLAGS(combatModule, "UNIT_FLAGS", "player")
assert(checks == beforeChecks and not combatModule.host:IsShown()
    and UIParent.alpha == .85,
    "combat must close the scene without querying AFK")
combat = false
combatEvents.PLAYER_REGEN_ENABLED(combatModule, "PLAYER_REGEN_ENABLED")
combatModule:Disable()
assert(UIParent.alpha == .85, "combat lifecycle must leave the UI restored")

installed = nil
assert(loadfile(root .. "/MSUF_Suite_HUD/AFKScreen.lua"))("MSUF_Suite_Modules", private)
local ownerModule = assert(installed)
local ownerEvents = {}
ownerModule.active = true
ownerModule.context = TimerContext("afkScreen", ownerModule, {
    Event = function(_, event, callback) ownerEvents[event] = callback end,
    RemoveEvent = function(_, event) ownerEvents[event] = nil end,
})
afk = true
ownerModule:Enable()
assert(UIParent.alpha == 0, "AFK should fade the UI")
UIParent.alpha = .35
Minimap:Show()
afk = false
ownerEvents.PLAYER_FLAGS_CHANGED(ownerModule, "PLAYER_FLAGS_CHANGED", "player")
assert(UIParent.alpha == .35 and Minimap:IsShown(),
    "AFK exit must preserve newer UI or minimap visibility set by another addon")
-- A failed restore still owns the hidden map until its state becomes readable.
afk = true
ownerEvents.UNIT_FLAGS(ownerModule, "UNIT_FLAGS", "player")
Minimap.shown = secret
afk = false
ownerEvents.UNIT_FLAGS(ownerModule, "UNIT_FLAGS", "player")
assert(ownerModule.minimapWasShown and not ownerEvents.PLAYER_STARTED_MOVING)
Minimap.shown = false
ownerEvents.UNIT_FLAGS(ownerModule, "UNIT_FLAGS", "player")
assert(Minimap:IsShown() and not ownerModule.minimapWasShown, "idle shortcut stranded the minimap")
ownerModule:Disable()
UIParent.alpha = .85

formMode, afk, actor.fileID, formActor.fileID = "paired", true, 12345, 0
installed = nil
assert(loadfile(root .. "/MSUF_Suite_HUD/AFKScreen.lua"))("MSUF_Suite_Modules", private)
local paired = assert(installed)
paired.active = true
paired.context = TimerContext("afkScreen", paired,
    { Event = module.context.Event, RemoveEvent = module.context.RemoveEvent })
paired:Enable()
assert(formActor.cleared == 1 and actor.nativeCalls >= 2
    and not paired.fallback:IsShown(),
    "a separate animal-form actor should be cleared while the equipped model is shown")
paired:Disable()

formMode, formActor.fileID = "only", 23456
installed = nil
assert(loadfile(root .. "/MSUF_Suite_HUD/AFKScreen.lua"))("MSUF_Suite_Modules", private)
local formOnly = assert(installed)
formOnly.active = true
formOnly.context = TimerContext("afkScreen", formOnly,
    { Event = module.context.Event, RemoveEvent = module.context.RemoveEvent })
formOnly:Enable()
assert(formActor.nativeCalls == 1 and not formOnly.fallback:IsShown(),
    "a form-tagged active actor should be reused for the native model")
formOnly:Disable()
assert(UIParent.alpha == .85, "form previews should restore the UI")

-- FV-10b: WoW Forever's character sheet has a ranged slot (INVSLOT_RANGED, 18;
-- Blizzard's gate is C_PaperDollInfo.IsRangedSlotShown). The screen lists it
-- after the off hand there and nowhere else: Retail has no such slot.
do
    local savedForever = NS.Client.isForever
    local function Screen(forever, shown)
        NS.Client.isForever, rangedShown = forever, shown
        createdFrames = {}
        installed = nil
        assert(loadfile(root .. "/MSUF_Suite_HUD/AFKScreen.lua"))("MSUF_Suite_Modules", private)
        local screen = assert(installed)
        local screenEvents = {}
        screen.active = true
        screen.context = TimerContext("afkScreen", screen, {
            Event = function(_, event, callback) screenEvents[event] = callback end,
            RemoveEvent = function(_, event) screenEvents[event] = nil end,
        })
        afk = true
        screen:Enable()
        assert(screen.host:IsShown(), "the ranged slot scenario did not show the screen")
        afk = false
        screenEvents.PLAYER_FLAGS_CHANGED(screen, "PLAYER_FLAGS_CHANGED", "player")
        screen:Disable()
        screen.rows = {}
        for _, frame in ipairs(createdFrames) do
            if frame.width == 418 and frame.height == 62 then screen.rows[#screen.rows + 1] = frame end
        end
        createdFrames = nil
        return screen
    end
    local forever = Screen(true, true)
    assert(#forever.icons == 20 and forever.icons[19].texture == 1018 and forever.itemNames[19].text == "Ranged"
        and forever.itemNames[18].text == "Off Hand" and forever.icons[18].texture == 1017,
        "WoW Forever's AFK screen lacks the ranged slot after the off hand")
    RANGEDSLOT = "Fernkampf"
    local localized = Screen(true, true)
    assert(localized.itemNames[19].text == "Fernkampf", "the ranged slot name ignored Blizzard's localized string")
    RANGEDSLOT = nil
    assert(#Screen(true, false).icons == 18, "a Forever sheet without a ranged slot got an extra row")
    assert(#Screen(false, true).icons == 18, "the ranged slot leaked onto Retail")
    -- The ammunition slot (INVSLOT_AMMO, 0): Forever, with a ranged slot; shown
    -- while the ranged weapon uses ammunition (PaperDollFrame_OnShow).
    usesAmmo = true
    local ammo = Screen(true, true)
    assert(#ammo.icons == 20 and ammo.icons[20].texture == 1000 and ammo.itemNames[20].text == "Ammo"
        and ammo.icons[19].texture == 1018 and ammo.ammoSlot and ammo.ammoSlot:IsShown(),
        "WoW Forever's AFK screen lacks the ammunition slot of an ammunition user")
    AMMOSLOT = "Munition"
    assert(Screen(true, true).itemNames[20].text == "Munition", "the ammo slot name ignored Blizzard's localized string")
    AMMOSLOT = nil
    usesAmmo = false
    local noAmmo = Screen(true, true)
    assert(#noAmmo.icons == 20 and noAmmo.ammoSlot and not noAmmo.ammoSlot:IsShown(),
        "the ammunition slot stayed visible for a ranged weapon without ammunition")
    -- A client without UnitUsesAmmo keeps the slot hidden instead of raising.
    local unitUsesAmmo = UnitUsesAmmo
    UnitUsesAmmo = nil
    local noApi = Screen(true, true)
    assert(noApi.ammoSlot and not noApi.ammoSlot:IsShown(), "a client without UnitUsesAmmo showed the ammunition slot")
    UnitUsesAmmo = unitUsesAmmo
    usesAmmo = true
    assert(#Screen(true, false).icons == 18, "a Forever sheet without a ranged slot listed the ammunition")
    assert(#Screen(false, true).icons == 18, "the ammunition slot leaked onto Retail")
    -- Every row stays inside the 1120 high panel, in its own column cell.
    local rows = Screen(true, true).rows
    assert(#rows == 20, "expected twenty slot rows")
    local seen = {}
    for _, row in ipairs(rows) do
        local x, y = row.point[4], row.point[5]
        assert(-y + 62 <= 1120, "a slot row ends below the panel: " .. y)
        local key = x .. ":" .. y
        assert(not seen[key], "two slot rows share a cell: " .. key)
        seen[key] = true
    end
    NS.Client.isForever, rangedShown, usesAmmo = savedForever, false, false
end

installed = nil
assert(loadfile(root .. "/MSUF_Suite_HUD/AFKScreen.lua"))("MSUF_Suite_Modules", private)
local exitModule = assert(installed)
local exitEvents = {}
exitModule.active = true
exitModule.context = TimerContext("afkScreen", exitModule, {
    Event = function(_, event, callback) exitEvents[event] = callback end,
    RemoveEvent = function(_, event) exitEvents[event] = nil end,
})
afk = true
exitModule:Enable()
assert(exitModule.host:IsShown(), "AFK exit scenario should start with a visible screen")
-- A /reload can enable the HUD while already AFK, before PLAYER_ENTERING_WORLD.
-- A later load of Chat or Skin must inherit the cover until an actual dismissal.
local visibleScene = sceneSetups
exitEvents.PLAYER_ENTERING_WORLD(exitModule, "PLAYER_ENTERING_WORLD")
assert(UIParent.alpha == 0 and not Minimap:IsShown() and sceneSetups == visibleScene,
    "entering world restored the UI under an already visible AFK screen")
assert(NS.afkCoverVisible == true, "late-loading artwork does not see the active cover")
local notices = {}
NS.afkCoverListeners = NS.afkCoverListeners or {}
NS.afkCoverListeners.fixture = function(covered)
    assert(NS.afkCoverVisible == covered)
    notices[#notices + 1] = covered
end
afk = secret
exitEvents.UNIT_FLAGS(exitModule, "UNIT_FLAGS", "player")
assert(deferred and exitModule.host:IsShown(), "a secret AFK read should get one grace recheck")
local unknownRecheck = deferred
deferred = nil
unknownRecheck()
assert(not exitModule.host:IsShown() and UIParent.alpha == .85 and Minimap:IsShown()
    and not exitModule.cameraSpinning,
    "an unreadable AFK state after the grace check must restore the UI")
assert(#notices == 1 and notices[1] == false, "late-loaded artwork was not released")

afk = true
exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
assert(exitModule.host:IsShown(), "a later public AFK event may reopen the screen")
afk = secret
exitEvents.UNIT_FLAGS(exitModule, "UNIT_FLAGS", "player")
local staleRecheck = assert(deferred)
deferred = nil
local checksBeforeMove = checks
exitEvents.PLAYER_STARTED_MOVING(exitModule, "PLAYER_STARTED_MOVING")
assert(not exitModule.host:IsShown() and UIParent.alpha == .85 and Minimap:IsShown()
    and not exitModule.cameraSpinning and not exitModule.recheckJob.pending,
    "movement must dismiss the screen immediately, even while AFK is secret")
staleRecheck()
assert(checks == checksBeforeMove and not exitModule.host:IsShown(),
    "a cancelled secret-state callback must not reopen the screen")
afk = false
exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
afk = secret
exitEvents.UNIT_FLAGS(exitModule, "UNIT_FLAGS", "player")
local hiddenRecheck = assert(deferred)
deferred = nil
exitEvents.PLAYER_STARTED_MOVING(exitModule, "PLAYER_STARTED_MOVING")
afk = true
checksBeforeMove = checks
hiddenRecheck()
assert(checks == checksBeforeMove and not exitModule.host:IsShown(),
    "movement must also cancel an unknown-state check before the screen appears")
afk = false
exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
-- A dungeon queue popup or a ready check needs the UI: the AFK screen closes
-- and stays closed until the player is back from AFK.
assert(not exitEvents.LFG_PROPOSAL_SHOW and not exitEvents.READY_CHECK, "idle AFK listeners should be asleep")
for _, event in ipairs({ "LFG_PROPOSAL_SHOW", "READY_CHECK" }) do
    afk = true
    exitEvents.UNIT_FLAGS(exitModule, "UNIT_FLAGS", "player")
    assert(exitModule.host:IsShown(), "the AFK screen did not show before " .. event)
    exitEvents[event](exitModule, event)
    assert(not exitModule.host:IsShown() and UIParent.alpha == .85 and Minimap:IsShown(),
        event .. " left the UI faded behind the AFK screen")
    exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
    assert(not exitModule.host:IsShown(), "a status event reopened the AFK screen over " .. event)
    afk = secret
    exitEvents.UNIT_FLAGS(exitModule, "UNIT_FLAGS", "player")
    assert(exitEvents.PLAYER_STARTED_MOVING)
    local check = assert(deferred)
    deferred, afk = nil, true
    check()
    assert(not exitEvents.PLAYER_STARTED_MOVING and not exitModule.host:IsShown(),
        "a dismissed AFK period kept its movement listener past the secret check")
    afk = false
    exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
end
afk = true
exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
assert(exitModule.host:IsShown(), "a new AFK period did not show the screen again")
assert(exitModule.host.mouse == true, "clicks reach the invisible menu behind the AFK screen")
assert(exitModule.closeButton and exitModule.closeButton.kind == "Button")
-- One player click while the editor is behind the cover. The native button
-- highlights, but another mouse capture took its local release.
local function Mouse(event, button)
    local route = exitEvents[event]
    if route then route(exitModule, event, button) end
end
local function NextFrame()
    local run = nextFrame
    nextFrame = nil
    if run then run() end
end
local function AnotherAbsence()
    afk = false
    exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
    afk = true
    exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
end
for _, surface in ipairs({ exitModule.host, exitModule.closeButton }) do
    surface.motionFocus = true
    Mouse("GLOBAL_MOUSE_UP", "LeftButton")
    Mouse("GLOBAL_MOUSE_DOWN", "RightButton")
    Mouse("GLOBAL_MOUSE_UP", "RightButton")
    Mouse("GLOBAL_MOUSE_DOWN", secret)
    Mouse("GLOBAL_MOUSE_UP", "LeftButton")
    surface.motionFocus = secret
    Mouse("GLOBAL_MOUSE_DOWN", "LeftButton")
    surface.motionFocus = true
    Mouse("GLOBAL_MOUSE_UP", "LeftButton")
    Mouse("GLOBAL_MOUSE_DOWN", "LeftButton")
    surface.motionFocus = false
    Mouse("GLOBAL_MOUSE_UP", "LeftButton")
    surface.motionFocus = true
    assert(not nextFrame and exitModule.host:IsShown(), "a partial or unrelated press released the cover")
    Mouse("GLOBAL_MOUSE_DOWN", "LeftButton")
    AnotherAbsence()
    Mouse("GLOBAL_MOUSE_UP", "LeftButton")
    assert(not nextFrame and exitModule.host:IsShown(), "a press crossed two AFK periods")
    local stops = cameraStops
    Mouse("GLOBAL_MOUSE_DOWN", "LeftButton")
    Mouse("GLOBAL_MOUSE_UP", "LeftButton")
    assert(exitModule.host:IsShown() and UIParent.alpha == 0, "the release can reach the faded editor")
    NextFrame()
    assert(not exitModule.host:IsShown() and cameraStops == stops + 1 and UIParent.alpha == .85 and Minimap:IsShown(),
        "lost local mouse release left AFK cover and camera active")
    assert(not exitEvents.GLOBAL_MOUSE_DOWN and not exitEvents.GLOBAL_MOUSE_UP, "mouse events remained after AFK")
    exitEvents.UNIT_FLAGS(exitModule, "UNIT_FLAGS", "player")
    assert(not exitModule.host:IsShown(), "the lost-release fallback did not suppress this AFK period")
    surface.motionFocus = false
    AnotherAbsence()
end
for _, surface in ipairs({ exitModule.host, exitModule.closeButton }) do
    local dismiss = assert(rawget(surface, surface == exitModule.host and "OnMouseUp" or "OnClick"),
        "missing AFK dismiss action")
    local last = #notices
    assert(notices[last] == true and NS.afkCoverVisible)
    exitEvents.PLAYER_ENTERING_WORLD(exitModule, "PLAYER_ENTERING_WORLD")
    assert(#notices == last and UIParent.alpha == 0, "world entry blinked the underlying artwork")
    surface.motionFocus = true
    Mouse("GLOBAL_MOUSE_DOWN", "LeftButton")
    Mouse("GLOBAL_MOUSE_UP", "LeftButton")
    dismiss(surface, "LeftButton")
    surface.motionFocus = false
    assert(#notices == last + 1 and notices[last + 1] == false and not NS.afkCoverVisible,
        "dismissing the cover did not immediately release the artwork")
    assert(afk and not exitModule.host:IsShown() and UIParent.alpha == .85 and Minimap:IsShown(),
        "dismissing the cover must restore the UI without changing AFK")
    exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
    assert(not exitModule.host:IsShown(), "a flag change reopened the dismissed screen")
    afk = false
    exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
    afk = true
    exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
    NextFrame()
    assert(exitModule.host:IsShown(), "the next AFK period did not restore the screen")
end
afk = false
exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
-- Options may load after the HUD. A faded menu still owns keyboard input,
-- so leave the visible editor usable for the whole absence.
local window = Frame("Frame")
window.IsVisible = window.IsShown
MSUF2 = { frame = window }
local priorStarts = cameraStarts
afk = true
exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
assert(not exitModule.host:IsShown() and UIParent.alpha == .85 and Minimap:IsShown()
    and not NS.afkCoverVisible and cameraStarts == priorStarts, "AFK covered the open MSUF menu")
assert(not exitEvents.GLOBAL_MOUSE_DOWN and not exitEvents.GLOBAL_MOUSE_UP, "AFK intercepted clicks in the menu")
window:Hide()
exitEvents.UNIT_FLAGS(exitModule, "UNIT_FLAGS", "player")
exitModule:Refresh()
assert(not exitModule.host:IsShown(), "closing the menu brought the AFK screen back over the player")
AnotherAbsence()
assert(exitModule.host:IsShown() and cameraStarts == priorStarts + 1, "a hidden menu blocked the next AFK period")
window:Show()
exitModule:Refresh()
assert(not exitModule.host:IsShown() and UIParent.alpha == .85 and Minimap:IsShown()
    and not exitModule.cameraSpinning, "the menu opened underneath an active cover")
MSUF2 = nil
afk = false
exitEvents.PLAYER_FLAGS_CHANGED(exitModule, "PLAYER_FLAGS_CHANGED", "player")
exitModule:Disable()

-- The test borrows the real cover and orbit without changing AFK or module state.
local closed, paints, hides = 0, 0, 0
local function Closed() closed = closed + 1 end
local config = { layout = 2 }
suite.Config = function(id) assert(id == "afkScreen") return config end
NS.AFKView = {
    Dim = function(c) assert(c == config) return .75 end,
    Create = function(panel) return { panel = panel } end,
    Paint = function(view, c, name, sample)
        assert(view.panel and c == config and not sample)
        assert((not not name) == NS.AFKFieldOn(NS.AFKLayouts[c.layout].mask, 2))
        paints = paints + 1
    end,
    Hide = function() hides = hides + 1 end,
}
installed = nil
assert(loadfile(root .. "/MSUF_Suite_HUD/AFKScreen.lua"))("MSUF_Suite_Modules", private)
local test, priorChecks, priorScenes, priorCamera = installed, checks, sceneSetups, cameraStarts
assert(NS.TestAFKScreen(Closed) and not NS.TestAFKScreen(Closed))
local keys = test.testFrame
assert(not test.active and not test.context and test.host:IsShown() and keys.events.PLAYER_REGEN_DISABLED)
assert(not test.classic and not test.model and paints == 1 and UIParent.alpha == 0 and not Minimap:IsShown())
keys:OnKeyDown("W")
assert(keys.propagate and closed == 0)
keys:OnKeyDown("ESCAPE")
assert(not keys.propagate and closed == 1 and hides == 1 and not next(keys.events) and not keys:IsShown())
assert(UIParent.alpha == .85 and Minimap:IsShown(), "test close did not restore the UI")
test.closeButton:OnClick("LeftButton")
assert(closed == 1 and NS.TestAFKScreen(Closed))
combat = true
keys:OnEvent("PLAYER_REGEN_DISABLED")
assert(closed == 2 and hides == 2 and not test.host:IsShown() and not next(keys.events) and not NS.TestAFKScreen())
combat = false
assert(checks == priorChecks and sceneSetups == priorScenes and cameraStarts == priorCamera + 2 and cameraStops == cameraStarts)
config.layout = 1
config.classicCamera = false
assert(NS.TestAFKScreen(Closed) and test.classic:IsShown() and test.modelActor)
assert(cameraStarts == priorCamera + 2 and not test.cameraSpinning)
test.closeButton:OnClick("LeftButton")
assert(closed == 3 and not test.modelActor and not test.host:IsShown() and not actor.onModelLoaded)
test.active = true
test.context = TimerContext("afkScreen", test, { Event = module.context.Event, RemoveEvent = module.context.RemoveEvent })
config.layout = 2
test:Enable()
assert(NS.TestAFKScreen(Closed))
priorChecks = checks
events.UNIT_FLAGS(test, "UNIT_FLAGS", "player")
assert(checks == priorChecks and closed == 3 and not test.classic:IsShown())
events.PLAYER_REGEN_DISABLED(test, "PLAYER_REGEN_DISABLED")
OnlyWake(events)
assert(closed == 4 and hides == 3 and not next(keys.events) and not test.host:IsShown())
events.PLAYER_REGEN_ENABLED(test, "PLAYER_REGEN_ENABLED")
afk = true
events.UNIT_FLAGS(test, "UNIT_FLAGS", "player")
assert(paints == 4 and UIParent.alpha == 0 and not NS.TestAFKScreen())
events.PLAYER_REGEN_DISABLED(test, "PLAYER_REGEN_DISABLED")
OnlyWake(events)
assert(hides == 4 and closed == 4 and UIParent.alpha == .85 and Minimap:IsShown() and not test.cameraSpinning)
assert(cameraStarts == cameraStops)
afk = false
events.PLAYER_REGEN_ENABLED(test, "PLAYER_REGEN_ENABLED")
config.layout, config.classicFields = 1, 0
priorScenes = sceneSetups
assert(NS.TestAFKScreen() and sceneSetups == priorScenes and not test.cameraSpinning)
assert(not test.stage:IsShown() and not test.equipment:IsShown() and not test.name:IsShown())
assert(not test.class:IsShown() and not test.zone:IsShown() and not test.zoneLabel:IsShown())
test.closeButton:OnClick("LeftButton")
for i, def in ipairs(NS.AFKLayouts) do
    config.layout, config[def[1] .. "Camera"] = i, true
    priorCamera = cameraStarts
    assert(NS.TestAFKScreen() and cameraStarts == priorCamera + 1)
    keys:OnKeyDown("ESCAPE")
    assert(cameraStarts == cameraStops and not test.cameraSpinning)
    config[def[1] .. "Camera"] = false
    assert(NS.TestAFKScreen() and cameraStarts == priorCamera + 1 and not test.cameraSpinning)
    test.closeButton:OnClick("LeftButton")
end

print("Suite AFK screen: native/form models, equipment, camera, secrets, fallback and combat quiescence passed")
