-- Deferred work after combat (Core/CombatGate.lua) runs in the order of the
-- latest request, so the last thing asked for a surface during combat is
-- what it shows afterwards; a window part that refuses to release in combat
-- is not counted as released and releases once combat ends; the Auction
-- House UI loaded during combat is skinned after it.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

local locked, staleUnitCombat = false, false
InCombatLockdown = function() return locked and not staleUnitCombat end
local frames = {}
-- CombatGate times its drain (about 4 ms per frame); these jobs cost nothing.
debugprofilestop = function() return 0 end
CreateFrame = function()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(_, script) self.script = script end
    frames[#frames + 1] = frame
    return frame
end
local NS = { TutorialPointers = { Enable = function() end, Disable = function() end },
    IsCombatLocked = function() return locked end,
    Safety = { Dispatch = function(callback, ...) return callback(...) end },
}
assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite_Skin", NS)
local Gate, gateFrame = NS.CombatGate, frames[#frames]
local function EndCombat()
    locked = false
    gateFrame.script(gateFrame, "PLAYER_REGEN_ENABLED")
end

-- The latest request for a surface wins: attach then hide leaves it hidden,
-- hide then attach leaves it shown, also when the attach was asked first.
local shown
local function Attach() shown = true end
local function Hide() shown = false end
locked = true
Gate.RunOrDefer("surface:row", Attach)
Gate.RunOrDefer("surface-visible:row", Hide)
EndCombat()
Check(shown == false, "a surface hidden during combat was shown again after it")
locked = true
Gate.RunOrDefer("surface-visible:row", Hide)
Gate.RunOrDefer("surface:row", Attach)
EndCombat()
Check(shown == true, "a surface attached after its hide during combat stayed hidden")
locked = true
Gate.RunOrDefer("surface:row", Attach)
Gate.RunOrDefer("surface-visible:row", Hide)
Gate.RunOrDefer("surface:row", Attach)
EndCombat()
Check(shown == true, "a repeated request did not move behind the requests made since")

-- Jobs run in request order, independent of how the keys hash.
local ran = {}
locked = true
for index = 1, 40 do
    local name = ("job%02d"):format(41 - index)
    Gate.RunOrDefer(name, function() ran[#ran + 1] = name end)
end
Check(Gate.GetPendingCount() == 40 and gateFrame.events.PLAYER_REGEN_ENABLED, "deferred jobs were not counted")
EndCombat()
local ordered = #ran == 40
for index = 1, #ran do
    if ran[index] ~= ("job%02d"):format(41 - index) then ordered = false end
end
Check(ordered, "deferred jobs ran out of request order: " .. table.concat(ran, " ", 1, math.min(#ran, 6)))
Check(Gate.GetPendingCount() == 0 and not gateFrame.events.PLAYER_REGEN_ENABLED,
    "the gate kept jobs or its event after the drain")

-- A key asked for on every update during a long fight keeps the list short;
-- a cancelled job does not run.
locked = true
local updates = 0
for _ = 1, 2000 do
    Gate.RunOrDefer("stats:refresh", function() updates = updates + 1 end)
    Gate.RunOrDefer("slots:refresh", function() end)
end
Check(#Gate.order <= Gate.GetPendingCount() * 2 + 17,
    ("re-requests grew the deferred list to %d entries"):format(#Gate.order))
Gate.RunOrDefer("cancelled", function() error("contract: a cancelled job ran") end)
Gate.Cancel("cancelled")
EndCombat()
Check(updates == 1, "a job asked for many times ran " .. updates .. " times")

-- The client can deliver regen before the unit flag settles. The next
-- frame is free to retry, while further probes wait for a short interval.
local wake, wakeDelay, originalTimer = nil, nil, C_Timer
local function Wake(delay, callback)
    Check(wake == nil, "combat end queued multiple wake-ups")
    wake, wakeDelay = callback, delay
    return { Cancel = function() Check(wake == nil or wake == callback, "gate canceled an unrelated wake") wake = nil end }
end
C_Timer = { After = Wake, NewTimer = Wake }
local applied = 0
local function SkinPopup() applied = applied + 1 end
locked = true
Gate.RunOrDefer("static-popup", SkinPopup)
staleUnitCombat = true
gateFrame:script("PLAYER_REGEN_ENABLED")
gateFrame:script("PLAYER_REGEN_ENABLED")
Check(applied == 0 and wake and wakeDelay == 0 and Gate.IsPending("static-popup"),
    "early regen stranded or ran the skin job")
local callback = wake
wake = nil
-- The next combat starts before the callback. No protected work and no
-- repeated callback: the next regen owns the pending job.
staleUnitCombat = false
callback()
Check(applied == 0 and wake == nil and Gate.IsPending("static-popup"), "locked wake-up drained or polled")
staleUnitCombat = true
gateFrame:script("PLAYER_REGEN_ENABLED")
callback, wake = wake, nil
callback()
Check(applied == 0 and wake and wakeDelay > 0 and Gate.IsPending("static-popup"),
    "the gate stranded work when the unit combat flag lingered past the next frame")
callback, wake = wake, nil
callback()
Check(applied == 0 and wake and wakeDelay > 0, "the gate stopped probing while still waiting for the unit flag")
callback, wake = wake, nil
locked, staleUnitCombat = false, false
callback()
Check(applied == 1 and wake == nil and Gate.GetPendingCount() == 0
    and not gateFrame.events.PLAYER_REGEN_ENABLED and not gateFrame.events.PLAYER_REGEN_DISABLED,
    "the first settled probe did not finish the skin job or left its event active")

-- A new combat event must stop even a retry that arrives before native
-- lockdown (and before the unit reports combat), then wait for new regen.
locked = true
Gate.RunOrDefer("pending-at-combat-edge", SkinPopup)
staleUnitCombat = true
gateFrame:script("PLAYER_REGEN_ENABLED")
callback, wake = wake, nil
locked, staleUnitCombat = false, false
gateFrame:script("PLAYER_REGEN_DISABLED")
callback()
Check(applied == 1 and wake == nil and Gate.IsPending("pending-at-combat-edge"),
    "a retained drain ran on the pre-lockdown combat edge")
Check(not Gate.RunOrDefer("pending-at-combat-edge", SkinPopup) and applied == 1,
    "a request during the pre-lockdown combat edge ran immediately")
EndCombat()
Check(applied == 2 and Gate.GetPendingCount() == 0, "combat resumption replayed the replaced job")

-- A later regen listener can queue the first job after event dispatch has
-- already passed the gate. The unit flag still says combat; lockdown ended.
locked, staleUnitCombat = true, true
Gate.RunOrDefer("late-popup", SkinPopup)
Check(wake and Gate.IsPending("late-popup"), "first job queued on the unlock edge missed regen")
callback, wake = wake, nil
locked, staleUnitCombat = false, false
callback()
Check(applied == 3 and Gate.GetPendingCount() == 0
    and not gateFrame.events.PLAYER_REGEN_ENABLED, "job queued after regen never drained")

locked, staleUnitCombat = true, true
Gate.RunOrDefer("cancel-before-wake", SkinPopup)
Gate.RunOrDefer("other-wake-owner", SkinPopup)
Gate.Cancel("cancel-before-wake")
Check(wake and Gate.IsPending("other-wake-owner"), "cancel removed another owner's shared timer")
Gate.Cancel("other-wake-owner")
Check(not wake, "last combat gate cancel left a native timer callback")
locked, staleUnitCombat = false, false
Check(applied == 3 and Gate.GetPendingCount() == 0
    and not gateFrame.events.PLAYER_REGEN_ENABLED, "a cancelled job survived the scheduled wake")
-- Another listener can cancel the last job in the same dispatch that already queued our event.
do
    locked, staleUnitCombat = true, true
    Gate.RunOrDefer("leaving", SkinPopup)
    local inFlight = gateFrame.script
    staleUnitCombat = false
    Gate.Cancel("leaving")
    Check(not gateFrame.events.PLAYER_REGEN_DISABLED and not gateFrame.events.PLAYER_REGEN_ENABLED and not wake,
        "empty gate still owns combat events")
    inFlight(gateFrame, "PLAYER_REGEN_DISABLED")
    locked = false -- the unsubscribed gate receives no regen event
    local ran = 0
    local immediate = Gate.RunOrDefer("unrelated", function() ran = ran + 1 end)
    Check(immediate and ran == 1 and not wake and Gate.GetPendingCount() == 0, "late combat event left an idle gate locked")
end
-- When a retry suspended itself in new lockdown, an unlocked caller may
-- arrive before this frame receives regen. Its old request must not replay.
local requests = {}
locked = true
Gate.RunOrDefer("surface:latest", function() requests[#requests + 1] = "stale" end)
Gate.RunOrDefer("surface:other", function() requests[#requests + 1] = "other" end)
staleUnitCombat = true
gateFrame:script("PLAYER_REGEN_ENABLED")
callback, wake = wake, nil
staleUnitCombat = false
callback()
locked = false
Check(Gate.RunOrDefer("surface:latest", function() requests[#requests + 1] = "latest" end),
    "unlocked request did not apply synchronously")
Check(wake and wakeDelay == 0, "an unlocked request left unrelated work waiting for another regen event")
callback, wake = wake, nil
callback()
Check(table.concat(requests, ",") == "latest,other" and Gate.GetPendingCount() == 0,
    "the new unlocked request replayed a superseded callback or dropped unrelated work")

-- Requests made by a callback inside the drain follow the same rule.
requests = {}
locked = true
Gate.RunOrDefer("parent", function()
    Gate.RunOrDefer("child", function() requests[#requests + 1] = "latest" end)
end)
Gate.RunOrDefer("child", function() requests[#requests + 1] = "stale" end)
EndCombat()
Check(table.concat(requests, ",") == "latest" and Gate.GetPendingCount() == 0,
    "a reentrant unlocked request allowed the old child callback to run")
-- Transient regen-resume jobs (cancelOnCombat = true) cancel synchronously on
-- combat re-entry so the module's next PLAYER_REGEN_ENABLED does not duplicate,
-- while persistent jobs remain queued.
local transientRuns, persistentRuns = 0, 0
locked, staleUnitCombat = true, true
Gate.RunOrDefer("module:transient-only", function() transientRuns = transientRuns + 1 end, true)
Check(wake and Gate.IsPending("module:transient-only"), "transient job was not queued")
locked, staleUnitCombat = true, false
gateFrame:script("PLAYER_REGEN_DISABLED")
Check(not wake and not Gate.IsPending("module:transient-only") and Gate.GetPendingCount() == 0
    and not gateFrame.events.PLAYER_REGEN_ENABLED and not gateFrame.events.PLAYER_REGEN_DISABLED,
    "transient-only job survived combat re-entry or left gate events active")
EndCombat()
Check(transientRuns == 0, "cancelled transient job ran on subsequent regen")

locked, staleUnitCombat = true, true
Gate.RunOrDefer("module:persistent", function() persistentRuns = persistentRuns + 1 end)
Gate.RunOrDefer("module:transient", function() transientRuns = transientRuns + 1 end, true)
locked, staleUnitCombat = true, false
gateFrame:script("PLAYER_REGEN_DISABLED")
Check(not wake and Gate.IsPending("module:persistent") and not Gate.IsPending("module:transient")
    and Gate.GetPendingCount() == 1,
    "combat re-entry did not keep persistent job while cancelling transient job")
EndCombat()
Check(persistentRuns == 1 and transientRuns == 0 and Gate.GetPendingCount() == 0,
    "subsequent regen did not drain only the persistent job")

C_Timer = originalTimer

------------------------------------------------------------------ window parts
-- A part's release refused in combat is retried after combat; the adapter
-- reports "combat", not a completed release.
local releases = {}
local PARTS = { "DeepWindows", "SemanticHUD", "SharedChrome", "UIPanelButtons", "CommonMenus",
    "Commerce", "CharacterPanel", "InspectPanel", "SocialUISkin", "MajorWindows", "LegacyWindows",
    "CommonArt", "ForeverGroupFinder", "ForeverLegacyTree" }
for _, name in ipairs(PARTS) do
    NS[name] = { Disable = function()
        releases[name] = (releases[name] or 0) + 1
        if name == "CharacterPanel" and locked then return false, "combat" end
        return true
    end }
end
NS.GenericWindows = { Disable = function() return true end, IsCategoryEnabled = function() return true end }
NS.WindowControls = { TrackFocus = function() end, DisableOwner = function() end }
NS.Client = { isForever = false }
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/Blizzard.lua"))("MSUF_Suite_Skin", NS)
local definition = NS.Adapters.definitions.blizzardWindows
locked = true
local released, reason = definition.disable(nil, "blizzardWindows")
Check(released == false and reason == "combat", "a part that refused in combat was counted as released")
Check(releases.CharacterPanel == 1 and releases.DeepWindows == 1, "the other parts were not released")
EndCombat()
Check(releases.CharacterPanel == 2 and releases.DeepWindows == 1,
    "the part that refused in combat did not release after it")
released, reason = definition.disable(nil, "blizzardWindows")
Check(released == true, "an out-of-combat release did not complete: " .. tostring(reason))

------------------------------------------------------------- auction house
-- Blizzard_AuctionHouseUI loaded during combat is skinned once combat ends.
local loadContinuations = {}
EventUtil = { ContinueOnAddOnLoaded = function(_, callback) loadContinuations[#loadContinuations + 1] = callback end }
local skinnedControls = 0
local function Noop() end
NS.Safety.Field = function(target, key) return type(target) == "table" and target[key] or nil end
NS.Safety.CanDecorate = function() return true end
NS.Safety.Read = Noop
NS.AdapterKit = {
    Fade = Noop, FadeNineSlice = Noop, Attach = Noop, Ensure = Noop, HideSurfaces = Noop,
    SurfaceSpec = function(role) return { role = role } end,
    WeakSet = function() return setmetatable({}, { __mode = "k" }) end,
    PathOf = function() return nil end,
    SkinControl = function() skinnedControls = skinnedControls + 1 end,
}
NS.ControlSkin = { DisableOwner = Noop }
NS.Cosmetics = { RestoreOwner = Noop }
NS.DB = { skinCategories = { economy = true, social = false } }
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/Commerce.lua"))("MSUF_Suite_Skin", NS)
local Commerce = NS.Commerce
AuctionHouseFrame = nil
Commerce.Apply("combat-load")
for i = 1, 5 do
    Commerce.Disable("combat-load")
    Commerce.Apply("combat-load")
end
Check(#loadContinuations == 1, "auction load registered again after a skin toggle")
Commerce.Apply("disabled-in-combat")
Commerce.Apply("disabled-before-load")
Commerce.Disable("disabled-before-load")
Check(#loadContinuations == 3 and Commerce.GetStatus("combat-load").auctionWaiting,
    "the skin did not wait for the Auction House UI")
locked = true
AuctionHouseFrame = {}
for _, continuation in ipairs(loadContinuations) do continuation() end
Check(skinnedControls == 0 and not Commerce.GetStatus("combat-load").auction,
    "the Auction House was skinned during combat")
Commerce.Disable("disabled-in-combat")
EndCombat()
Check(skinnedControls == 8 and Commerce.GetStatus("combat-load").auction,
    "the Auction House UI loaded during combat was never skinned")
Check(not Commerce.GetStatus("disabled-in-combat").auction and Gate.GetPendingCount() == 0,
    "a disabled owner's Auction House skin ran after combat")

print("Suite skin combat gate: " .. checks .. " checks passed")
