local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Secrets = Support.StrictSecrets(root)
issecretvalue = Secrets.IsSecret
local Suite, frames, skinReleases = {}, {}, 0
-- The client's securecallfunction reports an error to the error handler and
-- returns nothing; this harness models exactly that. dispatched counts the
-- calls (in game each is one native call).
local reported, dispatched = {}, 0
securecallfunction = function(callback, ...)
    dispatched = dispatched + 1
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2)
end
-- Classic MSUF (the multi-client build) hosts the Suite on WoW Forever.
MSUF_NS = { Client = {
    Family = "Mainline", Flavor = "Mainline", IsForever = true, IsRetail = true,
    SupportsEvent = function() return true end,
} }
MSUFSuite = Suite
MapkoSkin = setmetatable({}, { __index = function() error("runtime touched the skin provider") end })
SlashCmdList = {}
local pixelVisits = 0
MSUF_PixelLayoutRegion = function(region) pixelVisits = pixelVisits + 1;return region end
CreateFrame = function(kind)
    local frame = { events = {}, registrations = 0, unregistrations = 0 }
    function frame:SetScript(_, callback) self.callback = callback end
    function frame:RegisterEvent(event) self.events[event] = true; self.registrations = self.registrations + 1 end
    function frame:RegisterUnitEvent(event, ...)
        self.events[event] = select("#", ...) > 1 and { ... } or ...
        self.registrations = self.registrations + 1
    end
    function frame:UnregisterEvent(event) self.events[event] = nil; self.unregistrations = self.unregistrations + 1 end
    function frame:UnregisterAllEvents() self.events = {} end
    if kind == "MessageFrame" then
        frame.messages = {}
        for _, method in ipairs({ "SetSize", "SetPoint", "SetFrameStrata", "EnableMouse", "SetFontObject",
            "SetJustifyH", "SetInsertMode", "SetTimeVisible", "SetFadeDuration", "SetFading", "SetFont",
            "ClearAllPoints", "SetScale",
            "SetShadowColor", "SetShadowOffset", "SetSpacing" }) do
            frame[method] = function() end
        end
        function frame:Show() self.shown = true end
        function frame:Hide() self.shown = false end
        function frame:Clear() self.messages = {} end
        function frame:AddMessage(text, r, g, b)
            assert(r == 1 and g == .2 and b == .2, "death warning color changed")
            self.messages[#self.messages + 1] = text
        end
    end
    frames[#frames + 1] = frame
    return frame
end
local cvarValues = { rotateMinimap = "0", combinedBags = "0", autoLootDefault = "0" }
C_CVar = {
    GetCVar = function(key) return cvarValues[key] end,
    SetCVar = function(key, value) cvarValues[key] = tostring(value) end,
}
UnitName = function() return "Tester", "Stone" end
GetRealmName = function() return "Realm" end
InCombatLockdown = function() return false end
Support.Load(root, "MSUF_Suite", Suite, "Core/Suite.lua")
Support.Load(root, "MSUF_Suite", Suite, "Core/MinimapDock.lua")
assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite", Suite)
assert(Suite.Database.Initialize(nil))
local retiredCelebrations = { enabled = true, onLust = true }
Suite.DB.suite.modules.partyEffects = retiredCelebrations
local retiredRoutes = { enabled = true, radar = true }
Suite.DB.suite.modules.gatheringRoutes = retiredRoutes
local retiredSummary = { enabled = true, showMythicPlus = true, keepRuns = 30 }
Suite.DB.suite.modules.runSummary = retiredSummary
local retiredThreat = { enabled = true, windows = 3, pullAlert = 90 }
Suite.DB.suite.modules.threatMeter = retiredThreat
Suite.Suite.Normalize(Suite.DB)
assert(Suite.DB.suite.modules.partyEffects == retiredCelebrations, "normalization changed legacy profile data")
-- Native spellbook enums/namespaces exist even while the new opt-in helper is off.
-- Enum.ItemQuality and Enum.BagIndex: Delete cheapest item reads them at load
-- (CheapestItem.lua).
Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1 },
    ItemQuality = { Poor = 0, Common = 1, Uncommon = 2 }, BagIndex = { Backpack = 0 } }
Constants = Constants or { InventoryConstants = { NumBagSlots = 4 } }
Constants.CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " }
C_SpellBook = {}
local private = {}
-- Blizzard builds its shared font objects at startup on every client.
GameFontHighlightSmall = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
Support.Load(root, "MSUF_Suite_Modules", private)
assert(private.NS == Suite and #frames == 0 and pixelVisits == 0)
-- The shared runtime registers only the modules that run there by design
-- (Core/Catalog: ForAddon("MSUF_Suite_Modules")); the HUD modules belong to
-- MSUF_Suite_HUD, which loads after it.
local SHARED = { notificationHistory = true, worldQuestTab = true, nativeCooldownVisibility = true }
local HUD = { afkScreen = true, objectives = true, announcements = true, questProgress = true }
local shared, hud = {}, {}
for id in pairs(Suite.Suite.instances) do
    assert(SHARED[id], "shared runtime registered a module it does not own: " .. id)
    shared[#shared + 1] = id
end
assert(not Suite.Suite.instances.objectives, "the HUD modules ran with the shared runtime")
for id in pairs(SHARED) do assert(Suite.Suite.instances[id], "the shared runtime lost its module " .. id) end
-- Each addon registers all of its own modules as it loads, not just a subset.
Support.Load(root, "MSUF_Suite_HUD", {})
for id in pairs(Suite.Suite.instances) do
    if not SHARED[id] then
        assert(HUD[id], "the HUD registered a module it does not own: " .. id)
        hud[#hud + 1] = id
    end
end
table.sort(shared)
table.sort(hud)
for id in pairs(HUD) do assert(Suite.Suite.instances[id], "the HUD lost its module " .. id) end
assert(#shared == 3 and #hud == 4, "shared: " .. table.concat(shared, ", ") .. " | hud: " .. table.concat(hud, ", "))
assert(Suite.Suite.MythicPlus == nil, "Forever loaded the Mythic+ view")
local qol = {}
Support.Load(root, "MSUF_Suite_QualityOfLife", qol)
for _, id in ipairs({ "battleRes", "skyriding", "mythicKeyShare" }) do
    assert(Suite.Suite.catalog[id].available() == false and not Suite.Suite.instances[id],
        "Retail-only runtime on Forever: " .. id)
end
assert(not qol.KeystoneSources and not qol.KeystoneTeleport and not Suite.Suite.DrawSkyridingPreview
    and not Suite.Suite.DrawBattleResPreview, "Retail-only provider retained on Forever")
assert(qol.FlightJourney and qol.FlightTimerData and qol.ExperienceOptimizer and Suite.Suite.DrawFlightTimerPreview)
-- On Retail the shared Glimmer preview is still available without its live module.
local retail = { NS = { Client = { isForever = false } }, Suite = { Install = function(id)
    error("Forever-only runtime on Retail: " .. id)
end } }
for _, file in ipairs({ "AutoUprank", "TargetDotEstimate", "GlimmerVisuals", "Glimmer" }) do
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/" .. file .. ".lua"))("MSUF_Suite_QualityOfLife", retail)
end
assert(retail.GlimmerVisuals and retail.Suite.DrawGlimmerPreview, "missing shared Glimmer preview")
Enum.TooltipDataType = { Item = 1, Spell = 2, Unit = 3, UnitAura = 4, PetAction = 5, Totem = 6, Flyout = 7, Macro = 8 }
Enum.TooltipDataLineType = { UnitName = 1 }
CurveConstants = { ScaleTo100 = {} }
Support.Load(root, "MSUF_Suite_Tooltips", {})
assert(not Suite.SuiteCatalog.partyEffects and not Suite.Suite.instances.partyEffects,
    "retired Celebrations still registered from an enabled legacy profile")
assert(Suite.Suite.Set("partyEffects", "enabled", true) == false, "retired Celebrations accepts setting writes")
assert(Suite.DB.suite.modules.gatheringRoutes == retiredRoutes, "legacy route settings were rewritten")
assert(not Suite.SuiteCatalog.gatheringRoutes and not Suite.Suite.instances.gatheringRoutes
    and not SlashCmdList.MSUFSUITEGATHER and not Suite.Suite.Set("gatheringRoutes", "enabled", true),
    "retired resource routes registered from a legacy profile")
assert(Suite.DB.suite.modules.runSummary == retiredSummary and retiredSummary.keepRuns == 30
    and not Suite.SuiteCatalog.runSummary and not Suite.Suite.instances.runSummary
    and not SlashCmdList.MSUFSUITERUNS and not Suite.Suite.Set("runSummary", "enabled", true),
    "the retired run summary registered from a legacy profile or rewrote its settings")
-- The Quality of Life threat meter retired into the Damage Meter's threat windows (2026-12-18).
assert(Suite.DB.suite.modules.threatMeter == retiredThreat and retiredThreat.pullAlert == 90
    and not Suite.SuiteCatalog.threatMeter and not Suite.Suite.instances.threatMeter
    and not Suite.Suite.Set("threatMeter", "enabled", true),
    "the retired threat meter registered from a legacy profile or rewrote its settings")
local count = 0
for id in pairs(Suite.Suite.instances) do
    assert(Suite.Suite.catalog[id], "unknown module registration")
    count = count + 1
end
-- The shared notice owner and supported QoL tools are available on Forever.
-- Craft shopping and mail templates remain Retail-only.
assert(count == 101 and Suite.Suite.instances.auctionPriceTooltip
    and Suite.Suite.instances.bnetToast and Suite.Suite.instances.cheapestItem
    and Suite.Suite.instances.lootRolls and Suite.Suite.instances.navigation and Suite.Suite.instances.foreverWorldMap and Suite.Suite.instances.gatheringTooltips
    and Suite.Suite.instances.groupFinderLocations
    and not Suite.Suite.instances.castbarArt and Suite.Suite.instances.glimmer and Suite.Suite.instances.autoResponses and Suite.Suite.instances.questRewardValue and Suite.Suite.instances.fishingComfort and Suite.Suite.instances.autoUprank and Suite.Suite.instances.playerAuras
    and Suite.Suite.instances.playerAuraSkins and Suite.Suite.instances.selfCombatText and Suite.Suite.instances.actionTracker and Suite.Suite.instances.durabilityAlert
    and Suite.Suite.instances.innervateCue and Suite.Suite.instances.merchantLevel
    and Suite.Suite.instances.vaultSpec and Suite.Suite.instances.tooltipIDs
    and Suite.Suite.instances.itemCounts and Suite.Suite.instances.loadoutReminder
    and Suite.Suite.instances.quietPopups and Suite.Suite.instances.waypoints
    and Suite.Suite.instances.dailyComfort and Suite.Suite.instances.groupDeathAlert and Suite.Suite.instances.releaseProtection
    and Suite.Suite.instances.tooltipVisibility and Suite.Suite.instances.uiErrorFilter
    and Suite.Suite.instances.groupFinderDoubleClick and Suite.Suite.instances.groupFinderApplicantSort
    and not Suite.Suite.instances.mythicAutoQueue
    and Suite.Suite.instances.groupBloodlust and Suite.Suite.instances.lootContainers
    and Suite.Suite.instances.lootVendorRules and Suite.Suite.instances.cursorEffects
    and not Suite.Suite.instances.mapQuickSwitch and Suite.Suite.instances.combatStatsHUD
    and Suite.Suite.instances.combatPetStatus and Suite.Suite.instances.delveSolePower
    and Suite.Suite.instances.mythicResetReminder and Suite.Suite.instances.mapLandingShortcuts
    and Suite.Suite.instances.socketGemSuggestions and Suite.Suite.instances.tooltipSpellCopy
    and Suite.Suite.instances.macroBuilder and Suite.Suite.instances.chatProfileLinks
    and Suite.Suite.instances.tooltipMPlusScore and Suite.Suite.instances.tooltipClassColors
    and Suite.Suite.instances.collectionNewMarkers
    and Suite.Suite.instances.guildChatPrivacy and Suite.Suite.instances.groupFinderExitReminder
    and Suite.Suite.instances.groupRaidShortcuts and Suite.Suite.instances.trainerLearnAll
    and Suite.Suite.instances.characterUpgradeWindow and Suite.Suite.instances.lootToastFilter
    and Suite.Suite.instances.combatMovementCue and Suite.Suite.instances.professionAppearance
    and Suite.Suite.instances.trustedPartyInvites and Suite.Suite.instances.burningRushCue
    and Suite.Suite.instances.flightTimer and Suite.Suite.instances.characterExtras
    and Suite.Suite.instances.merchantList and Suite.Suite.instances.tooltipDetails
    and Suite.Suite.instances.popupAttention and Suite.Suite.instances.notificationHistory
    and Suite.Suite.instances.inventoryArchive and Suite.Suite.instances.inventoryProtection
    and Suite.Suite.instances.restockPlanner and not Suite.Suite.instances.planningTools
    and Suite.Suite.instances.keyAudit and Suite.Suite.instances.currencyGoals
    and Suite.Suite.instances.keywordAlerts and Suite.Suite.instances.waypointLists and Suite.Suite.instances.soundProfiles
    and not Suite.Suite.instances.craftShopping and Suite.Suite.instances.bankTransfer and not Suite.Suite.instances.mailTemplates,
    "shared HUD modules and Quality of Life helpers did not register together")
Support.Load(root, "MSUF_Suite_AdventurePlanner", {})
assert(Suite.Suite.instances.planningTools, "standalone Planner did not register")
local eventOnly = Suite.Suite.instances.groupFinderExitReminder
assert(type(eventOnly.Refresh) == "function"
    and eventOnly.Refresh == Suite.Suite.instances.delveSolePower.Refresh
    and eventOnly:Refresh() == nil,
    "event-only modules lack the shared refresh callback required by history reapply")
assert(Suite.Suite.instances.afkScreen.Refresh ~= eventOnly.Refresh,
    "installing the refresh fallback replaced a module's own refresh callback")
local context = Suite.Suite.NewContext("qol")
assert(context:Skin() == nil, "disabled skin should require no provider")
local module, events = Suite.Suite.instances.qol, 0
module.active = true
context:Event("TEST_EVENT", function(self, event, value)
    assert(self == module and event == "TEST_EVENT" and value == 42)
    events = events + 1
end)
context.frame:callback("TEST_EVENT", 42)
assert(events == 1 and pixelVisits == 1)
context:Event("TEST_EVENT", function(self, event, value)
    assert(self == module and event == "TEST_EVENT" and value == 42)
    events = events + 1
end, true)
context.frame:callback("TEST_EVENT", 42)
assert(events == 2 and context.frame.registrations == 1 and context.combatEvents.TEST_EVENT,
    "refresh re-registered an unchanged event or lost its updated callback")
-- Named options: { inCombat = true } marks the event for combat delivery
-- like the older positional true; no options, or none named, do not.
context:Event("TEST_EVENT", function() end)
assert(context.combatEvents.TEST_EVENT == nil, "an event without options kept its combat delivery")
context:Event("TEST_EVENT", function() end, { inCombat = true })
assert(context.combatEvents.TEST_EVENT == true, "the named inCombat option was ignored")
context:Event("TEST_EVENT", function() end, {})
assert(context.combatEvents.TEST_EVENT == nil, "an options table without inCombat marked the event")
context:RemoveEvent("TEST_EVENT")
context:RemoveEvent("TEST_EVENT")
context:Event("UNIT_FLAGS", function() end, { inCombat = true }, "player")
assert(context.frame.events.UNIT_FLAGS == "player" and context.combatEvents.UNIT_FLAGS,
    "a unit event was registered for every unit or lost its named option")
context:RemoveEvent("UNIT_FLAGS")
assert(context.frame.unregistrations == 2, "removing an absent event repeated a native call")
-- Dispatch at boundaries, the documented rule (2026-10-11; the owner
-- asked for the most the raid trace allows). A callback goes through
-- Dispatch (securecallfunction) where its caller must go on after a raise:
-- a loop over units, records or ticks (S.NewUnitRunner run, Context:Release,
-- data ticks), or more work after the call. A frame script that ends with
-- its one callback is a boundary of its own: the client reports a raising
-- script to the error handler (BugSack) and runs the script again for the
-- next event. Taint is the same either way: addon code calls addon code,
-- and securecallfunction only restores the caller's own (addon) taint.
-- So RouteEvent, the OnEvent of every context frame, and DirectEvent call
-- the module callback directly, as a plain call (not a tail call, so
-- RouteEvent stays in the error's stack). The 2026-10-11 raid trace routed
-- 59,858 events through RouteEvent (677 per second), one native
-- securecallfunction each. A raising module callback therefore raises out
-- of OnEvent, where the client reports it, and the next event still
-- reaches the module.
do
    local heard, caller = 0, nil
    context:Event("RAISING_EVENT", function(self, event, fail)
        assert(self == module and event == "RAISING_EVENT")
        heard, caller = heard + 1, debug.getinfo(2, "f").func
        if fail then error("module callback raised") end
    end)
    local reportedBefore, dispatchedBefore = #reported, dispatched
    local ok, message = pcall(context.frame.callback, context.frame, "RAISING_EVENT", true)
    assert(not ok and tostring(message):find("module callback raised", 1, true),
        "a raising module callback did not raise out of OnEvent for the client to report")
    assert(#reported == reportedBefore and dispatched == dispatchedBefore,
        "RouteEvent ran the module callback through Dispatch")
    assert(caller == context.frame.callback, "RouteEvent left the error's stack (a tail call or a wrapper)")
    assert(pcall(context.frame.callback, context.frame, "RAISING_EVENT", false) and heard == 2
        and dispatched == dispatchedBefore, "the event after a raise did not reach the module directly")
    context:RemoveEvent("RAISING_EVENT")
end
-- S.NewUnitRunner keeps Dispatch: its pass must go on after a raising unit.
do
    local run, settle = Suite.Suite.NewUnitRunner()
    local set, ran = { a = true, b = true }, {}
    local reportedBefore, dispatchedBefore = #reported, dispatched
    set.a = nil
    run(set, "a", true, function() error("unit raised") end)
    set.b = nil
    run(set, "b", true, function() ran[#ran + 1] = "b" end)
    assert(#reported == reportedBefore + 1 and dispatched == dispatchedBefore + 2 and ran[1] == "b",
        "a raising unit was not reported through Dispatch or stopped the pass")
    assert(settle() == true and set.a == true and not set.b, "a raising unit did not get its mark back")
end
-- options.direct: a hot event on the context's own direct frame, called
-- without Dispatch (the damage meter's session storm, 22,487 events in 60 s
-- of the 2026-10-07 raid trace). Its OnEvent is the boundary: a raising
-- callback raises out of it, where the client reports it.
do
    local direct, hot = { inCombat = true, direct = true }, 0
    local routed, routedOff = context.frame.registrations, context.frame.unregistrations
    context:Event("HOT_EVENT", function(self, event, a, b)
        assert(self == module and event == "HOT_EVENT" and a == 1 and b == 2)
        hot = hot + 1
    end, direct)
    local frame = assert(context.directFrame, "a direct event made no direct frame")
    -- The direct frame is a Suite frame (S.CreateFrame) like the routing frame.
    assert(pixelVisits == 2, "the direct frame skipped S.CreateFrame")
    assert(frame.events.HOT_EVENT and not context.frame.events.HOT_EVENT and context.frame.registrations == routed
        and context.combatEvents.HOT_EVENT, "a direct event was registered on the routing frame")
    local reportedBefore, dispatchedBefore = #reported, dispatched
    frame:callback("HOT_EVENT", 1, 2)
    assert(hot == 1, "the direct frame did not run its callback")
    module.active = false
    frame:callback("HOT_EVENT", 1, 2)
    module.active = true
    assert(hot == 1, "a stopped module heard a direct event")
    context:Event("HOT_EVENT", function() error("direct callback raised") end, direct)
    assert(frame.registrations == 1, "a re-registered direct event repeated the native registration")
    assert(not pcall(frame.callback, frame, "HOT_EVENT", 1, 2) and #reported == reportedBefore
        and dispatched == dispatchedBefore,
        "a direct callback went through Dispatch")
    context:RemoveEvent("HOT_EVENT")
    assert(not frame.events.HOT_EVENT and context.callbacks.HOT_EVENT == nil and frame.unregistrations == 1
        and context.frame.unregistrations == routedOff, "removing a direct event missed its frame")
    for _, bad in ipairs({ { "UNIT_HEALTH", { inCombat = true, direct = true }, "player" },
        { "ADDON_LOADED", { inCombat = true, direct = true } }, { "HOT_EVENT", { direct = true } } }) do
        assert(not pcall(context.Event, context, bad[1], function() end, bad[2], bad[3]),
            "a direct registration skipped a RouteEvent filter: " .. bad[1])
    end
    context:Event("HOT_EVENT", function() end, direct)
end
local native = { scale = 1 }
function native:GetScale() return self.scale end
function native:SetScale(value) self.scale = value end
context:Scale(native, 1.3)
assert(native.scale == 1.3 and pixelVisits == 2, "native parent was claimed by suite layout")
context:Release()
assert(native.scale == 1 and not next(context.frame.events) and not next(context.callbacks)
    and not next(context.directFrame.events) and not next(context.directEvents), "release kept a direct event")
context:Scale(native, 1.2)
native.scale = 1.5
context:Release()
assert(native.scale == 1.5, "release overwrote a later external change")
-- Muting moves a native frame under a shown, invisible host only while its
-- visibility stays the same, so its OnShow/OnHide never run in the Suite's
-- call; protected frames are refused, in combat too.
local function Region(parent, shown)
    local region = { parent = parent, shown = shown ~= false, protected = false }
    function region:GetParent() return self.parent end
    function region:GetFrameStrata() return self.strata or "HIGH" end
    function region:GetFrameLevel() return self.level or 17 end
    function region:SetFrameStrata(v) self.strata = v end
    function region:SetFrameLevel(v) self.level = v end
    function region:SetParent(value)
        self.strata, self.level = "LOW", 1
        local before = self:IsVisible()
        self.parent = value
        assert(self:IsVisible() == before, "muting changed a native frame's visibility")
    end
    function region:IsShown() return self.shown end
    function region:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function region:IsProtected() return self.protected end
    function region:SetPoint(_, relative) self.anchor = type(relative) == "table" and relative or self.parent end
    function region:SetAllPoints() self.covers = self.parent end
    for _, method in ipairs({ "SetSize", "SetAlpha", "SetScale", "EnableMouse" }) do
        region[method] = function() end
    end
    return region
end
UIParent = Region()
local createFrame = CreateFrame
CreateFrame = function(_, _, parent)
    local frame = createFrame()
    local region = Region(parent)
    for key, value in pairs(region) do frame[key] = value end
    return frame
end
local alert, protectedAlert = Region(UIParent), Region(UIParent)
protectedAlert.protected = true
local alpha, mouse = 1, true
function alert:GetAlpha() return alpha end
function alert:SetAlpha(value) alpha = value end
function alert:IsMouseEnabled() return mouse end
function alert:EnableMouse(value) mouse = value end
local hiddenParent = Region(UIParent, false)
local hiddenAlert = Region(hiddenParent)
assert(context:Mute(alert) and alert:GetParent() ~= UIParent and alert:GetParent():IsShown()
    and not context:Mute(protectedAlert) and protectedAlert:GetParent() == UIParent
    and not context:Mute(hiddenAlert) and hiddenAlert:GetParent() == hiddenParent,
    "muting must move only unprotected frames whose visibility it keeps")
local host = alert:GetParent()
InCombatLockdown = function() return true end
context:HideUnprotected(alert, true)
assert(alpha == 0 and not mouse and context:Mute(Region(UIParent)),
    "unprotected native frames must be muted and hidden in combat as well")
InCombatLockdown = function() return false end
-- Blizzard places the next toast of a queue while the frame is still muted (EventToastManager.lua UpdateAnchor).
alert:SetPoint("TOP", 0, -190)
context:Unmute(alert)
assert(alert:GetParent() == UIParent and alert.strata == "HIGH" and alert.level == 17, "unmuting did not restore the native parent")
assert(alert.anchor == UIParent or alert.anchor.covers == UIParent, "an anchor set while muted kept the place of the mute host")
context:Mute(alert)
alert.parent = Region(UIParent)
context:Release()
assert(alert:GetParent() ~= host and alpha == 1 and mouse and not next(context.muted),
    "release moved a frame Blizzard had re-parented or kept a mute record")
CreateFrame = createFrame
-- One RegisterUnitEvent filters at most four units: a longer list (the five
-- boss tokens) is split over routing frames that reach the same callback.
local bossHits = {}
context:Event("UNIT_HEALTH", function(self, event, unit)
    assert(self == module and event == "UNIT_HEALTH")
    bossHits[#bossHits + 1] = unit
end, true, { "boss1", "boss2", "boss3", "boss4", "boss5" })
local overflow = context.unitFrames and context.unitFrames[1]
local firstUnits = context.frame.events.UNIT_HEALTH
assert(type(firstUnits) == "table" and #firstUnits == 4 and firstUnits[1] == "boss1" and firstUnits[4] == "boss4"
    and overflow and overflow.events.UNIT_HEALTH == "boss5",
    "a boss unit list was not split into four-unit registrations")
overflow:callback("UNIT_HEALTH", "boss5")
context.frame:callback("UNIT_HEALTH", "boss2")
assert(bossHits[1] == "boss5" and bossHits[2] == "boss2", "a routing frame did not reach the event callback")
context:RemoveEvent("UNIT_HEALTH")
assert(not context.frame.events.UNIT_HEALTH and not overflow.events.UNIT_HEALTH,
    "removing a unit list left a routing frame registered")
context:Event("UNIT_HEALTH", function() end, true, { "boss1", "boss2", "boss3", "boss4", "boss5" })
assert(context.unitFrames[1] == overflow, "a routing frame was created again instead of reused")
context:Release()
assert(not next(overflow.events), "release left a routing frame registered")
-- Nothing remembers a skin call (Context:OwnSkin had no caller), so the
-- controller has nothing to repeat after Enable (its RefreshOwnedSkins stub
-- and call are gone: suite_modules_audit_contract.lua).
assert(context.ownedSkins == nil and not context.OwnSkin, "a context kept a skin call nothing makes")

local S = Suite.Suite
do
    -- An incoming whisper can create a temporary edit box with secret anchors.
    local secret = Secrets.New("number")
    local chat = S.NewContext("chat")
    local native = { { "TOPLEFT", UIParent, "BOTTOMLEFT", -5, -2 }, { "RIGHT", UIParent, "RIGHT", 8, 0 } }
    local input = { points = native }
    function input:GetNumPoints() return self.secretCount and secret or #self.points end
    function input:GetPoint(i)
        local point, relative, edge, x, y = unpack(self.points[i] or {}, 1, 5)
        if self.secretPoint == i then y = secret end
        return point, relative, edge, x, y
    end
    function input:ClearAllPoints() self.points = {} end
    function input:SetPoint(...)
        for i = 1, select("#", ...) do assert(not issecretvalue(select(i, ...)), "replayed a secret anchor") end
        self.points[#self.points + 1] = { ... }
    end
    local function Anchor()
        chat:Anchor(input, "TOPLEFT", UIParent, "BOTTOMLEFT", -4, -6)
    end
    local stop = Secrets.Watch(root .. "/MSUF_Suite_Modules/Runtime.lua", { strict = true })
    input.secretCount = true
    Anchor()
    assert(input.points == native and not chat.points[input], "secret count changed native anchors")
    input.secretCount, input.secretPoint = false, 2
    Anchor()
    assert(input.points == native and not chat.points[input], "partially secret layout was taken over")
    input.secretPoint = nil
    Anchor()
    local owned = input.points
    assert(#owned == 1 and owned[1][5] == -6, "readable input did not pick up Suite layout")
    input.secretCount = true
    chat:RestorePoints(input)
    Anchor()
    assert(input.points == owned and chat.points[input], "secret refresh changed owned anchors or dropped their backup")
    input.secretCount, input.secretPoint = false, 1
    chat:RestorePoints(input)
    Anchor()
    assert(input.points == owned and chat.points[input], "secret refresh changed an unreadable anchor or lost its backup")
    input.secretPoint = nil
    chat:RestorePoints(input)
    assert(#input.points == 2 and input.points[1][5] == -2 and input.points[2][4] == 8 and not chat.points[input],
        "readable input did not recover both native anchors")
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
end

-- CVar ownership: a context sets only CVars its module declares, and a saved
-- record is dropped only once it is resolved.
local function Saved(id, key)
    local recovery = Suite.RootDB.suiteRecovery and Suite.RootDB.suiteRecovery["Realm/Tester Stone"]
    return recovery and recovery[id] and recovery[id][key]
end
-- Glimmer declares and restores every native interaction setting it owns.
do
    local glimmer = S.NewContext("glimmer")
    cvarValues.graphicsOutlineMode, cvarValues.raidGraphicsOutlineMode = "2", "1"
    assert(not glimmer:CVar("graphicsOutlineMode", "0") and not glimmer:CVar("raidGraphicsOutlineMode", "0"),
        "Glimmer must not own the player's outline graphics settings")
    local before = { SoftTargetInteract = "1", SoftTargetNameplateInteract = "0",
        SoftTargetIconGameObject = "0", SoftTargetInteractRange = "10", SoftTargetInteractOnlyInRange = "1", SoftTargetInteractArc = "0", outlineModeShowLootEffectWhenDisabled = "0" }
    for key, value in pairs(before) do
        cvarValues[key] = value
        local applied = key == "SoftTargetInteractRange" and "15" or key == "SoftTargetInteractOnlyInRange" and "0" or "3"
        assert(glimmer:CVar(key, applied))
        assert(Saved("glimmer", key), "Glimmer did not save the original " .. key)
    end
    cvarValues.SoftTargetInteractRange = "18" -- a later player choice wins
    glimmer:Release()
    for key, value in pairs(before) do
        assert(cvarValues[key] == (key == "SoftTargetInteractRange" and "18" or value),
            "Glimmer did not restore native setting " .. key)
        assert(not Saved("glimmer", key), "Glimmer recovery record remained")
    end
end
-- Glimmer adopts later external choices, including combat flip-backs, without
-- changing the behavior of ordinary two-argument CVar owners.
do
    local glimmer = S.NewContext("glimmer")
    for _, key in ipairs({ "SoftTargetIconGameObject", "SoftTargetInteractOnlyInRange" }) do
        local wanted = key == "SoftTargetIconGameObject" and "1" or "0"
        local original = wanted == "1" and "0" or "1"
        for _, choice in ipairs({ original, wanted }) do
            cvarValues[key] = original
            assert(glimmer:CVar(key, wanted))
            cvarValues[key] = choice
            assert(glimmer:CVar(key, wanted, true))
            assert(Saved("glimmer", key).before == choice, "external restore choice was lost")
            glimmer:Release()
            assert(cvarValues[key] == choice, "Glimmer release lost the latest external choice")
            assert(not Saved("glimmer", key), "adopted record survived release")
        end
    end
end
-- Exercise the shipped Disable and recovery together: the controller can stop
-- Glimmer before its own regen callback has consumed pending external edits.
do
    local glimmer = S.instances.glimmer
    local previousContext = glimmer.context
    glimmer.context = S.NewContext("glimmer")
    for _, key in ipairs({ "SoftTargetIconGameObject", "SoftTargetInteractOnlyInRange" }) do
        local wanted = key == "SoftTargetIconGameObject" and "1" or "0"
        local original = wanted == "1" and "0" or "1"
        for _, choice in ipairs({ original, wanted }) do
            cvarValues[key] = original
            assert(glimmer.context:CVar(key, wanted))
            glimmer.changedCVars[key], glimmer.pending = true, true
            cvarValues[key] = choice
            glimmer:Disable()
            glimmer.context:Release()
            assert(cvarValues[key] == choice, "disable before regen lost the latest choice: " .. key)
            assert(not Saved("glimmer", key), "disabled Glimmer retained recovery")
        end
    end
    glimmer.context = previousContext
end
local minimap = S.NewContext("minimap")
assert(S.instances.minimap == nil and not minimap:CVar("autoLootDefault", 1)
    and cvarValues.autoLootDefault == "0" and not Saved("minimap", "autoLootDefault"),
    "a context set a CVar its module never declared")
assert(minimap:CVar("rotateMinimap", 1) and cvarValues.rotateMinimap == "1" and Saved("minimap", "rotateMinimap"))
-- The module addon is not loaded: its catalog entry still hands the CVar back.
S.RestoreSaved("minimap")
assert(cvarValues.rotateMinimap == "0" and not Saved("minimap", "rotateMinimap"),
    "a saved CVar was dropped without being restored while its addon was not loaded")
-- An unreadable value keeps the record for a later attempt.
assert(minimap:CVar("rotateMinimap", 1))
cvarValues.rotateMinimap = nil
S.RestoreCVar("minimap", "rotateMinimap")
assert(Saved("minimap", "rotateMinimap"), "an unrestored CVar record was dropped")
cvarValues.rotateMinimap = "1"
S.RestoreCVar("minimap", "rotateMinimap")
assert(cvarValues.rotateMinimap == "0" and not Saved("minimap", "rotateMinimap"))
-- A later change by the player resolves the record without overwriting it.
assert(minimap:CVar("rotateMinimap", 1))
cvarValues.rotateMinimap = "0"
minimap:Release()
assert(cvarValues.rotateMinimap == "0" and not Saved("minimap", "rotateMinimap"))
-- Records of CVars no loaded code declares are kept for their owner.
Suite.RootDB.suiteRecovery = { ["Realm/Tester Stone"] = { bags = {
    combinedBags = { before = "0", applied = "1" }, unknownCVar = { before = "0", applied = "1" },
} } }
cvarValues.combinedBags = "1"
S.RestoreSaved("bags")
assert(cvarValues.combinedBags == "0" and not Saved("bags", "combinedBags") and Saved("bags", "unknownCVar"),
    "the Bags catalog did not own combinedBags or an unknown record was dropped")
local bagsModule = { cvars = { unknownCVar = true } }
S.instances.bags = bagsModule
cvarValues.unknownCVar = "1"
S.RestoreSaved("bags")
S.instances.bags = nil
assert(cvarValues.unknownCVar == "0" and Suite.RootDB.suiteRecovery["Realm/Tester Stone"] == nil,
    "a module-level cvars declaration did not restore its record")
-- An error in the skin engine during release is reported; the CVars are
-- still handed back.
local skinRelease, errors = Suite.Skin.Release, #reported
Suite.Skin.Release = function() error("skin release failed") end
assert(minimap:CVar("rotateMinimap", 1) and cvarValues.rotateMinimap == "1")
minimap:Release()
Suite.Skin.Release = skinRelease
assert(#reported == errors + 1 and cvarValues.rotateMinimap == "0" and not Saved("minimap", "rotateMinimap"),
    "a skin error during release kept a module CVar applied")

-- Every frame is released on its own: a native setter that raises is
-- reported, the other frames are still restored and the CVars are handed
-- back. A restore that raised stays for the next release.
local function ScaleFrame(failRestore)
    local frame = { scale = 1 }
    function frame:GetScale() return self.scale end
    function frame:SetScale(value)
        if failRestore and value == 1 then error("setter failed") end
        self.scale = value
    end
    return frame
end
local release = S.NewContext("minimap")
local stuck, scaled = ScaleFrame(true), ScaleFrame(false)
release:Scale(stuck, 2)
release:Scale(scaled, 1.5)
assert(release:CVar("rotateMinimap", 1) and scaled.scale == 1.5)
errors = #reported
-- The controller releases through Dispatch (MSUF_Suite/Core/Suite.lua Stop).
Suite.Dispatch(release.Release, release)
assert(#reported == errors + 1 and scaled.scale == 1 and stuck.scale == 2
    and cvarValues.rotateMinimap == "0" and not Saved("minimap", "rotateMinimap")
    and release.properties[stuck] and not release.properties[scaled],
    "one raising restore skipped the other frames or kept a CVar applied")
-- Isolation is per record: whichever setter of one frame raises first, the
-- frame's other setters are still restored, and only the raising record
-- stays for the next release.
local twice = { scale = 1, alpha = 1, failures = 1 }
local function Fail(self)
    if self.failures > 0 then
        self.failures = self.failures - 1
        error("first restore failed")
    end
end
function twice:GetScale() return self.scale end
function twice:SetScale(value) if value == 1 then Fail(self) end self.scale = value end
function twice:GetAlpha() return self.alpha end
function twice:SetAlpha(value) if value == 1 then Fail(self) end self.alpha = value end
local perRecord = S.NewContext("minimap")
perRecord:Scale(twice, 2)
perRecord:Alpha(twice, 0.5)
errors = #reported
Suite.Dispatch(perRecord.Release, perRecord)
local kept = perRecord.properties[twice]
local restored = (twice.scale == 1 and 1 or 0) + (twice.alpha == 1 and 1 or 0)
local keptCount = 0
for _ in pairs(kept or {}) do keptCount = keptCount + 1 end
assert(#reported == errors + 1 and restored == 1 and keptCount == 1,
    "one raising setter skipped the frame's other setters or dropped its own record")
perRecord:Release()
assert(twice.scale == 1 and twice.alpha == 1 and not perRecord.properties[twice],
    "the record kept after a raising restore was not restored by the next release")

-- Blizzard may change a value we own (the chat menu resizes a font we set).
-- UpdateTupleBefore adopts that change as the value to restore, so modules
-- never reach into the context's private tuple records.
local label = { font = { "Base.ttf", 12, "" } }
function label:GetFont() return unpack(self.font) end
function label:SetFont(path, size, flags) self.font = { path, size, flags } end
local fonts = S.NewContext("chat")
assert(fonts:UpdateTupleBefore(label, "SetFont", 2, 12) == false, "an unowned tuple reported an original")
fonts:Tuple(label, "GetFont", "SetFont", "Suite.ttf", 14, "OUTLINE")
label.font[2] = 16
local owned, path, size, flags = fonts:UpdateTupleBefore(label, "SetFont", 2, 16)
assert(owned and path == "Base.ttf" and size == 16 and flags == "", "Blizzard's new size was not adopted")
owned, path, size = fonts:UpdateTupleBefore(label, "SetFont", 2, 14)
assert(owned and size == 16, "our own applied size replaced the original")
fonts:Tuple(label, "GetFont", "SetFont", "Suite.ttf", 14, "OUTLINE")
fonts:Release()
assert(label.font[1] == "Base.ttf" and label.font[2] == 16, "release did not return to Blizzard's adopted size")

local tabColor = { r = .1, g = .2, b = .3, a = 1 }
function tabColor:GetTextColor() return self.r, self.g, self.b, self.a end
function tabColor:SetTextColor(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end
local colors = S.NewContext("chat")
local function PaintColor(context, frame, ...)
    if context.TextColor then context:TextColor(frame, ...)
    else context:Tuple(frame, "GetTextColor", "SetTextColor", ...) end
end
PaintColor(colors, tabColor, 1, 1, 1, 1)
local appliedColor = colors.tuples[tabColor].SetTextColor.applied
InCombatLockdown = function() return true end
PaintColor(colors, tabColor, .8, .4, .2, 1)
assert(tabColor.r == .8 and colors.tuples[tabColor].SetTextColor.applied == appliedColor,
    "combat tab repaint was deferred or allocated a replacement ownership record")
local unknown = { GetTextColor = tabColor.GetTextColor, SetTextColor = tabColor.SetTextColor }
PaintColor(colors, unknown, 1, 1, 1, 1)
assert(not unknown.r and not colors.tuples[unknown], "combat painting acquired new font ownership")
InCombatLockdown = function() return false end
colors:Release()
assert(tabColor.r == .1 and tabColor.g == .2 and tabColor.b == .3, "combat color did not restore its original")

-- Data ticks share one timer. A tick that raises is reported; the other ticks
-- of that round still run and the timer is armed again.
local timers, now, ran = {}, 100, {}
GetTime = function() return now end
C_Timer = { NewTimer = function(delay, callback)
    local timer = { delay = delay, callback = callback }
    function timer:Cancel() self.cancelled = true end
    timers[#timers + 1] = timer
    return timer
end }
S.ScheduleDataTick("failing", 1, function() error("tick failed") end)
S.ScheduleDataTick("working", 1, function() ran[#ran + 1] = "working" end)
local round = assert(timers[#timers])
now = 101
errors = #reported
round.callback()
assert(#reported == errors + 1 and ran[1] == "working", "a failing data tick stopped the other ticks")
S.ScheduleDataTick("later", 1, function() ran[#ran + 1] = "later" end)
local rearmed = timers[#timers]
assert(rearmed ~= round and not rearmed.cancelled, "a failing data tick left the shared timer disarmed")
now = 102
rearmed.callback()
assert(ran[2] == "later", "data ticks stayed frozen after a failing tick")
-- Blizzard's localized global string wins; the English text is the fallback.
SUITE_TEST_LABEL = "Minikarte"
assert(S.BlizzardText("SUITE_TEST_LABEL", "Minimap") == "Minikarte"
    and S.BlizzardText("SUITE_MISSING_LABEL", "Minimap") == "Minimap"
    and S.RGB == Suite.RGB and S.ResolveFont == Suite.ResolveFont,
    "the runtime lost a shared text, color or media helper")
SUITE_TEST_LABEL = nil

-- Use the loaded core and module runtime: isolated QoL fixtures previously
-- supplied their own Print and hid the missing runtime export.
assert(S.Print == Suite.Print, "the runtime lost the core chat helper")
local death = assert(S.instances.groupDeathAlert)
local deadUnits = { raid1 = false, raid5 = false, raid6 = false }
local deathChat, deathScreen, deathSounds = {}, {}, 0
local inCombat = true
InCombatLockdown = function() return inCombat end
IsInGroup, IsInRaid = function() return true end, function() return true end
UnitExists = function(unit) return deadUnits[unit] ~= nil end
UnitIsDeadOrGhost = function(unit) return deadUnits[unit] end
UnitIsUnit = function(unit, other) return unit == "raid1" and other == "player" end
UnitName = function(unit) return unit == "raid5" and "RÃ¸xÃ¬" or "Teammate" end
UnitGUID = function(unit) return deadUnits[unit] ~= nil and "Player-1-" .. unit or nil end
UnitIsFeignDeath = function() return false end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) deathChat[#deathChat + 1] = text end }
RaidWarningFrame, GameFontNormalHuge = {}, {}
ChatTypeInfo, SOUNDKIT = { RAID_WARNING = { r = 1, g = .28, b = 0 } }, { RAID_WARNING = 8959 }
RaidWarningUtil = { AddMessage = function() error("death messages mutated the shared Blizzard warning pool") end }
PlaySound = function(kit, channel)
    assert(kit == SOUNDKIT.RAID_WARNING and channel == "Master")
    deathSounds = deathSounds + 1
end
death.active, death.config = true, S.Config("groupDeathAlert")
for key, value in pairs({ chat = true, screen = true, sound = true, includePlayer = false }) do death.config[key] = value end
death.context = S.NewContext("groupDeathAlert")
death:Enable()
deathScreen = assert(death.screen.messages, "screen deaths did not use an owned native message frame")
deadUnits.raid5 = true
death.context.frame:callback("UNIT_FLAGS", "raid5")
death.context.frame:callback("UNIT_HEALTH", "raid5")
assert(#deathChat == 1 and deathChat[1] == "MSUF Suite: RÃ¸xÃ¬ died"
    and #deathScreen == 1 and deathScreen[1]:find("RÃ¸xÃ¬ died", 1, true) and deathSounds == 1,
    "real runtime death event failed or duplicated chat/screen/sound")
deadUnits.raid6 = true
death.context.frame:callback("UNIT_HEALTH", "raid6")
assert(#deathChat == 2 and #deathScreen == 2 and deathSounds == 1,
    "simultaneous runtime deaths overlapped sounds or lost messages")
deadUnits.raid5 = false
death.context.frame:callback("UNIT_FLAGS", "raid5")
assert(#deathChat == 2, "resurrection emitted a death message")
-- The client's own death event reaches the module through the real runtime.
assert(death.context.frame.events.UNIT_DIED == true, "the death event was not registered in combat")
death.context.frame:callback("UNIT_DIED", "Player-1-raid5")
assert(#deathChat == 3 and deathChat[3] == "MSUF Suite: RÃ¸xÃ¬ died", "the runtime lost the client's death event")
inCombat = false
death.context.frame:callback("PLAYER_REGEN_ENABLED")
assert(not death.dead and not death.context.callbacks.UNIT_HEALTH
    and not death.context.callbacks.UNIT_FLAGS and not death.context.callbacks.UNIT_DIED,
    "runtime watched deaths outside combat")
death:Disable()
death.active = false
print("Standalone runtime: shared HUD modules and " .. (count - #shared - #hud)
    .. " Quality of Life helpers register without skin or frames; event and property cleanup passed")
