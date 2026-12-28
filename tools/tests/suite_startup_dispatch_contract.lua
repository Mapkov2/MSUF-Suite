-- Optional addon loads must follow the complete login/load event dispatch.
-- AceAddon enables queued addons on nested ADDON_LOADED when IsLoggedIn is
-- true. A Suite runtime load there can start another addon's repeating timer.
local root = assert(arg[1])
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end

local function Scenario(late, combatAtFlush, listenerFirst, installerFirst, recovery, skinLoaded, diagnostics, cut)
    local frames, timers, starts = {}, {}, 0
    local loggedIn, loadOwner = false, nil
    local earlyRecovery = recovery == "early-regen" or recovery == "early-reentry"
    -- Combat begins after a reload's world entry, before the queued start.
    local edgeStart = recovery == "forever-combat-edge" or recovery == "mainline-combat-edge"
    local combatReload = recovery == "forever-combat-reload" or recovery == "mainline-combat-reload"
    local startBeforeLockdown = combatReload or edgeStart
    local startEvent = edgeStart and "PLAYER_REGEN_DISABLED" or "PLAYER_ENTERING_WORLD"
    local forever = recovery ~= "mainline-combat-reload" and recovery ~= "mainline-combat-edge"
    local enterBeforeLockdown = combatReload or recovery == "forever-combat-login"
    local locked = earlyRecovery
    local unitCombat = locked or recovery == "world-entry" or enterBeforeLockdown
    local foreignEnabled, timerOwner, dispatching = false, nil, false
    local scaleSupported = listenerFirst
    local width, layoutWidth, scaleApplies = 2117.5, nil, 0
    local profilesReady = false
    MSUF_ApplyCurrentProfileGlobalUiScale = nil
    if scaleSupported then
        MSUF_ApplyCurrentProfileGlobalUiScale = function()
            Check(startBeforeLockdown and not locked and unitCombat and profilesReady,
                "host scale applied outside the prepared reload layout")
            width = 2541
            scaleApplies = scaleApplies + 1
        end
    end
    MSUFSuiteDB, MapkoSkinDB, MapkoSkin = {}, nil, nil
    MSUF_NS = { LOCALE = "enUS", Client = { Flavor = "Mainline", IsForever = forever } }
    local caught = {}
    securecallfunction = function(fn, ...)
        if not cut then return fn(...) end
        -- The client reports a raising call and returns nothing (Platform.lua Dispatch).
        local results = { coroutine.resume(coroutine.create(fn), ...) }
        if results[1] then return unpack(results, 2, table.maxn(results)) end
        caught[#caught + 1] = tostring(results[2])
    end
    InCombatLockdown = function() return locked end
    UnitAffectingCombat = function(unit)
        assert(unit == "player")
        return unitCombat
    end
    C_AddOns = { IsAddOnLoaded = function(name) return name == "MSUF_Suite_Skin" and skinLoaded == true end }
    CreateFrame = function()
        local frame = { events = {} }
        frames[#frames + 1] = frame
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:UnregisterAllEvents() self.events = {} end
        function frame:SetScript(_, callback) self.callback = callback end
        return frame
    end
    C_Timer = { After = function(delay, callback)
        Check(delay == 0, "startup must use a single next-frame callback")
        timers[#timers + 1] = callback
    end }
    IsLoggedIn = function() return loggedIn end
    local pendingSetup
    local function Emit(event, ...)
        local previous = dispatching
        dispatching = event
        for _, frame in ipairs(frames) do
            if frame.events[event] then frame:callback(event, ...) end
        end
        if pendingSetup and event == "PLAYER_REGEN_ENABLED" and not locked and not unitCombat then
            local resume = pendingSetup
            pendingSetup = nil
            resume()
        end
        dispatching = previous
    end
    -- The relevant AceAddon rule; additionally verified with the installed
    -- unmodified AceAddon library in the external reproduction.
    local function ForeignListener()
        local frame = CreateFrame()
        frame:RegisterEvent("ADDON_LOADED")
        frame:RegisterEvent("PLAYER_LOGIN")
        frame:SetScript("OnEvent", function(_, event)
            if loggedIn and not foreignEnabled and (event == "ADDON_LOADED" or event == "PLAYER_LOGIN") then
                foreignEnabled = true
                timerOwner = loadOwner or event
            end
        end)
    end
    if listenerFirst then ForeignListener() end
    local suite = {
        Database = {},
        CaptureSessionGold = Noop,
        Skin = { LoadLegacyDatabase = Noop, EnsureEngine = Noop, SetEnabled = Noop, SettleChatColors = Noop,
            IsAvailable = function() return skinLoaded == true end },
        Menu = { Watch = Noop, EndLogin = Noop },
        Installer = {
            IsFirstRunPending = function() return recovery == "installer" end,
            IsEditorPending = function() return false end,
        },
        CombatGate = { RunOrDefer = function(key, callback)
            if key == "suite:startup-repairs" then
                Check(unitCombat and not locked, "repairs deferred outside the combat transition")
                return C_Timer.After(0, callback)
            end
            Check(key == "suite:startup-installer" and not pendingSetup and unitCombat and not locked,
                "unexpected or duplicate installer deferral")
            pendingSetup = callback
        end },
        SuiteProfiles = setmetatable({}, { __index = function() return Noop end }),
        EquipmentProfiles = { Start = Noop }, UpdateNotice = { MaybeShow = Noop },
        ProfileVariants = { Register = Noop, Start = function() profilesReady = true end },
    }
    suite.Skin.ApplyStartupLayout = function()
        Check(startBeforeLockdown and suite.startingBeforeLockdown and not locked,
            "early skin layout was outside the unlocked reload window")
        Check(width == (scaleSupported and 2541 or 2117.5), "skin captured the old UIParent width")
    end
    suite.Skin.FinishStartupLayout = function()
        Check(startBeforeLockdown and suite.startingBeforeLockdown and not locked and starts == 1,
            "early skin refresh was outside the completed module pass")
    end
    local logRestores, restrictionRestores = 0, 0
    suite.DevMode = {
        RestoreLogging = function()
            Check(dispatching == "ADDON_LOADED" and starts == 0 and MSUFSuiteDB == suite.RootDB,
                "taint logger did not restore during addon load after database initialization")
            logRestores = logRestores + 1
        end,
        RestoreRestrictions = function()
            Check(starts == 1 and not locked, "restriction restore ran before startup or during lockdown")
            restrictionRestores = restrictionRestores + 1
        end,
    }
    suite.Database.Initialize = function()
        suite.RootDB = { skinEnabled = skinLoaded == true, devModeCVars = diagnostics and {} or nil }
        return true, "ready", 0
    end
    local layoutRepairs, startupRetries = 0, 0
    suite.SuiteProfiles.EnsureModernPanelLayout = function()
        Check(not locked and (not startBeforeLockdown or not unitCombat), "layout repair ran during combat")
        layoutRepairs = layoutRepairs + 1
    end
    -- The module states the login retry reads (Core/Suite.lua).
    local order, states, configs, retried = { "bars", "meter", "chat", "loot", "bags", "off" }, {}, {}, {}
    for _, id in ipairs(order) do states[id], configs[id] = { active = false }, { enabled = id ~= "off" } end
    suite.Suite = { order = order, states = states, Config = function(id) return configs[id] end,
        ApplyDamageTextFont = Noop, Start = function()
        Check(not dispatching or startBeforeLockdown and dispatching == startEvent,
            "optional runtime loaded before the login/load dispatch finished")
        Check(not locked, "startup ran inside combat lockdown")
        Check(suite.startingModules == true, "initial module startup did not expose its bounded catch-up window")
        layoutWidth = width
        starts = starts + 1
        suite.Suite.started = true
        loadOwner = "MSUF_Suite_Modules"
        Emit("ADDON_LOADED", loadOwner)
        loadOwner = nil
        for _, id in ipairs(order) do states[id].active = configs[id].enabled end
        if cut then
            -- The client cut the start: one module stopped after an error, two never reached, one unavailable.
            states.meter.active, states.meter.error = false, "Stopped after an error"
            states.chat.active, states.loot.active = false, false
            states.bags.active, states.bags.unavailable = false, "Unavailable on this client"
        end
    end, RetryStartup = function(only)
        if only == nil then
            Check(startBeforeLockdown and starts == 1 and not locked and not unitCombat,
                "early module retry ran outside its post-combat path")
            startupRetries = startupRetries + 1
            return
        end
        Check(cut and suite.startingModules == true, "a login retry ran outside its startup window")
        retried[#retried + 1] = only
        local state = states[only]
        if state.active or not configs[only].enabled then return end
        if only == "meter" then error("meter failed again") end
        state.error, state.active = nil, true
    end }
    local installerCalls = 0
    suite.Installer.MaybeShow = function()
        Check(suite.Suite.started, "installer ran before module/profile startup")
        Check((recovery ~= "installer" and not startBeforeLockdown) or not suite.InCombat(),
            "installer opened during combat")
        installerCalls = installerCalls + 1
    end
    assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))("MSUF_Suite", suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeScale.lua"))("MSUF_Suite", suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", suite)
    suite.ProfileIO = { StartNameplateProfile = function()
        assert(suite.Suite.started, "nameplate profile applied before module startup")
        return true
    end }
    assert(loadfile(root .. "/MSUF_Suite/Core/Startup.lua"))("MSUF_Suite", suite)
    if startBeforeLockdown and scaleSupported then
        local host = CreateFrame()
        host:RegisterEvent("PLAYER_ENTERING_WORLD")
        host:SetScript("OnEvent", function() width = 2541 end)
    end
    if not listenerFirst then ForeignListener() end
    loggedIn = late
    Emit("ADDON_LOADED", "MSUF_Suite")
    Check(logRestores == (diagnostics and 1 or 0) and restrictionRestores == 0, "incorrect early diagnostics restore")
    if not late then
        loggedIn = true
        Emit("PLAYER_LOGIN")
    end
    Check(starts == 0, "Suite started synchronously")
    Check(foreignEnabled and timerOwner ~= "MSUF_Suite_Modules", "foreign timer was created in Suite runtime load")
    local function FireTimer(index)
        local callback = assert(table.remove(timers, index or 1), "missing startup callback")
        callback()
    end
    if enterBeforeLockdown then
        -- Observed on Forever: the unit is fighting throughout login and
        -- world entry, but actual lockdown starts before the next frame.
        local isReload = recovery ~= "forever-combat-login"
        Emit("PLAYER_ENTERING_WORLD", not isReload, isReload)
        Check(starts == (startBeforeLockdown and 1 or 0), "incorrect start in the pre-lockdown reload window")
        if startBeforeLockdown then
            Check(layoutWidth == width, "module layout used a viewport superseded by the host world-entry listener")
        end
        Check(installerCalls == 0 and layoutRepairs == 0, "startup follow-up ran before combat ended")
        locked = true
        while #timers > 0 do FireTimer() end
        Check(starts == (startBeforeLockdown and 1 or 0) and installerCalls == 0 and layoutRepairs == 0,
            "post-entry callbacks applied startup work during lockdown")
        locked, unitCombat = false, false
        Emit("PLAYER_REGEN_ENABLED")
        while #timers > 0 do FireTimer() end
    elseif edgeStart then
        -- The client sends PLAYER_REGEN_DISABLED before lockdown begins. The
        -- modules start in that dispatch instead of waiting out the fight.
        Emit("PLAYER_ENTERING_WORLD", false, true)
        Check(starts == 0, "a reload out of combat started inside world entry")
        unitCombat = true
        Emit("PLAYER_REGEN_DISABLED")
        Check(starts == 1 and layoutWidth == width, "combat before the queued start missed the unlocked start")
        Check(installerCalls == 0 and layoutRepairs == 0, "startup follow-up ran before combat ended")
        locked = true
        while #timers > 0 do FireTimer() end
        Check(starts == 1 and installerCalls == 0 and layoutRepairs == 0,
            "queued callbacks applied startup work during lockdown")
        locked, unitCombat = false, false
        Emit("PLAYER_REGEN_ENABLED")
        while #timers > 0 do FireTimer() end
    elseif recovery == "world-entry" then
        if #timers > 0 then FireTimer() end
        Check(starts == 0 and #timers == 0, "combat at login did not defer startup")
        unitCombat = false
        Emit("PLAYER_ENTERING_WORLD", false, true)
        Check(#timers == 1, "first world entry did not queue one startup retry")
        FireTimer()
        Check(starts == 1, "first world entry did not recover startup without a combat event")
    elseif earlyRecovery then
        local worldTimer = #timers + 1
        Emit("PLAYER_ENTERING_WORLD", false, true)
        locked = false
        Emit("PLAYER_REGEN_ENABLED")
        if recovery == "early-reentry" then
            unitCombat = false
            Emit("PLAYER_REGEN_DISABLED")
            Check(#timers == 2, "expected pending startup and world-entry callbacks")
            FireTimer(worldTimer == 1 and 2 or 1)
            Check(starts == 0, "startup ignored the combat edge")
            FireTimer()
            Check(starts == 0 and #timers == 0, "world entry forgot the new combat edge")
            Emit("PLAYER_REGEN_ENABLED")
        elseif #timers == 2 then
            -- The world-entry callback can run before or after the queued start.
            FireTimer(worldTimer)
        end
        Check(starts == 0 and #timers == 1, "world entry and early combat exit did not coalesce startup")
        FireTimer()
        Check(starts == 1, "combat exit before the initial timer was lost")
    elseif recovery == "world-timer" then
        Emit("PLAYER_ENTERING_WORLD", false, true)
        Check(#timers == 2, "world entry did not queue its one readiness callback")
        unitCombat = true
        FireTimer()
        Check(starts == 0, "initial timer started with an uncleared combat flag")
        unitCombat = false
        FireTimer()
        Check(starts == 1, "queued world-entry callback did not recheck deferred startup")
    else
        Check(#timers == 1, "startup was not coalesced")
    end
    if installerFirst then
        Emit("PLAYER_ENTERING_WORLD", true, false)
        Check(#timers == 2, "world-entry installer did not schedule its one attempt")
        -- Same-frame timers need not fire in registration order.
        FireTimer(2)
        Check(installerCalls == 0, "world-entry timer opened setup before startup")
    end
    if not enterBeforeLockdown and not edgeStart and recovery ~= "world-entry" and not earlyRecovery
        and recovery ~= "world-timer" then
        locked, unitCombat = combatAtFlush, combatAtFlush
        FireTimer()
    end
    if combatAtFlush then
        Check(starts == 0, "combat entered after queueing did not defer startup")
        if recovery then
            Emit("PLAYER_ENTERING_WORLD", false, true)
            FireTimer()
            Check(starts == 0 and #timers == 0, "world entry started modules or polled during combat")
        end
        locked = false
        unitCombat = recovery == "regen" or recovery == "installer"
        Emit("PLAYER_REGEN_ENABLED")
        Check(starts == 0 and #timers == 1, "combat exit did not queue exactly one startup")
        if recovery == "reentry" or recovery == "lockdown" then
            if recovery == "reentry" then
                -- The new combat edge is authoritative before the native probes catch up.
                Emit("PLAYER_REGEN_DISABLED")
            else
                locked = true
            end
            FireTimer()
            Check(starts == 0 and #timers == 0, "startup ignored a newer combat edge or current lockdown")
            locked = false
            Emit("PLAYER_REGEN_ENABLED")
            Check(#timers == 1, "the next combat exit did not queue exactly one startup")
        end
        FireTimer()
        if recovery == "installer" then
            Check(starts == 1 and installerCalls == 0, "startup did not leave the pending installer safely queued")
            unitCombat = false
            Emit("PLAYER_REGEN_ENABLED")
            if #timers > 0 then FireTimer() end
        end
    end
    -- A stale unit combat flag defers only the two pre-Midnight profile repairs.
    if unitCombat and #timers == 1 then
        unitCombat = false
        FireTimer()
    end
    if cut then
        -- Each enabled module that is not running gets one more start, one per frame.
        Check(#timers == 1 and #retried == 0, "a cut start did not queue exactly one retry")
        FireTimer()
        Check(retried[1] == "meter" and states.meter.error and not states.meter.active and #timers == 1
            and suite.startingModules == nil, "a module that failed again did not stay stopped, or left the window open")
        configs.chat.enabled = false
        FireTimer()
        Check(retried[2] == "chat" and not states.chat.active and #timers == 1, "the retry started a module switched off")
        FireTimer()
        Check(retried[3] == "loot" and states.loot.active and #retried == 3 and #timers == 0,
            "the retry did not start a module the cut start never reached, or kept going")
        Check(#caught == 1 and caught[1]:find("meter failed again", 1, true), "unexpected error: " .. tostring(caught[1]))
    end
    Check(starts == 1, "Suite did not start exactly once")
    Check(layoutRepairs == 1, "startup layout repair did not run exactly once")
    Check(scaleApplies == (startBeforeLockdown and scaleSupported and 1 or 0),
        "saved UI scale was not applied exactly once before the reload layout")
    Check(startupRetries == (startBeforeLockdown and 1 or 0), "early module retry did not run exactly once")
    Check(suite.startingModules == nil, "module startup left its catch-up window open")
    Check(suite.startingBeforeLockdown == nil, "startup leaked its pre-lockdown layout scope")
    Check(not pendingSetup, "startup leaked a deferred installer")
    Check(installerCalls == 1, "queued startup did not make the installer attempt")
    Check(restrictionRestores == (diagnostics and 1 or 0), "saved restrictions did not restore once after startup")
    Emit("PLAYER_LOGIN")
    Emit("PLAYER_REGEN_ENABLED")
    Check(starts == 1 and installerCalls == 1 and #timers == 0, "startup or installer ran again after completion")
    for _, frame in ipairs(frames) do
        Check(not frame.events.PLAYER_REGEN_ENABLED and not frame.events.PLAYER_REGEN_DISABLED,
            "startup retained an idle combat listener")
    end
end
for _, late in ipairs({ false, true }) do
    for _, combat in ipairs({ false, true }) do
        for _, first in ipairs({ false, true }) do
            for _, installerFirst in ipairs({ false, true }) do Scenario(late, combat, first, installerFirst) end
        end
    end
end
for _, skinLoaded in ipairs({ false, true }) do
    Scenario(false, false, true, false, "world-entry", skinLoaded)
    Scenario(false, false, true, false, "early-regen", skinLoaded)
    Scenario(false, false, true, false, "early-reentry", skinLoaded)
    Scenario(false, false, true, false, "world-timer", skinLoaded)
    Scenario(false, true, true, false, "regen", skinLoaded)
    Scenario(false, true, true, false, "reentry", skinLoaded)
    Scenario(false, true, true, false, "lockdown", skinLoaded)
    Scenario(false, true, true, false, "installer", skinLoaded)
    Scenario(false, false, true, false, "forever-combat-reload", skinLoaded)
    Scenario(false, false, false, false, "forever-combat-reload", skinLoaded)
    Scenario(false, false, true, false, "mainline-combat-reload", skinLoaded)
    Scenario(false, false, false, false, "mainline-combat-reload", skinLoaded)
    Scenario(false, false, true, false, "forever-combat-edge", skinLoaded)
    Scenario(false, false, false, false, "forever-combat-edge", skinLoaded)
    Scenario(false, false, true, false, "mainline-combat-edge", skinLoaded)
    Scenario(false, false, true, false, "forever-combat-login", skinLoaded)
end
Scenario(false, false, true, false, "mainline-combat-reload", false, true)
Scenario(false, false, true, false, "forever-combat-reload", false, true)
-- The client's time limit cut the login start ("script ran too long").
Scenario(false, false, true, false, nil, false, false, true)

-- W1E-1 (Retail 12.2 + Forever): real CombatGate settles pending first-run /
-- installerEditor and FinishDeferredStartup once after a lingering
-- UnitAffectingCombat flag clears post-PLAYER_REGEN_ENABLED, with zero timers
-- or polling during combat and no queueing when no automatic setup is owed.
for _, forever in ipairs({ false, true }) do
    for _, mode in ipairs({ "firstRun", "firstRunSkinLoaded", "firstRunLateCombat", "editor", "foreignEditor", "none" }) do
        local isFirstRun = mode == "firstRun" or mode == "firstRunSkinLoaded" or mode == "firstRunLateCombat"
        local skinLoaded = mode == "firstRunSkinLoaded"
        local loggedIn = not skinLoaded
        local frames, timers, gateTickers = {}, {}, {}
        local locked, unitCombat = mode ~= "firstRunLateCombat", mode ~= "firstRunLateCombat"
        local starts, installerOpens, layoutRepairs, petBarRepairs, coreHomeOpens = 0, 0, 0, 0, 0
        local suiteLaunch, firstOpenAt, reservedOfferCalls = nil, nil, 0
        MSUFSuiteDB, MapkoSkinDB, MapkoSkin = {}, nil, nil
        MSUF_NS = { LOCALE = "enUS", Client = { Flavor = "Mainline", IsForever = forever } }
        securecallfunction = function(fn, ...) return fn(...) end
        InCombatLockdown = function() return locked end
        UnitAffectingCombat = function(unit) assert(unit == "player"); return unitCombat end
        debugprofilestop = function() return 0 end
        IsLoggedIn = function() return loggedIn end
        C_AddOns = { IsAddOnLoaded = function(name) return skinLoaded and name == "MSUF_Suite_Skin" end }
        CreateFrame = function()
            local f = { events = {} }
            frames[#frames + 1] = f
            function f:RegisterEvent(ev) self.events[ev] = true end
            function f:UnregisterEvent(ev) self.events[ev] = nil end
            function f:UnregisterAllEvents() self.events = {} end
            function f:SetScript(_, cb) self.callback = cb end
            return f
        end
        C_Timer = {
            After = function(_, cb) timers[#timers + 1] = cb end,
            NewTimer = function(_, cb)
                local h = { cb = cb, cancelled = false }
                function h:Cancel() self.cancelled = true end
                gateTickers[#gateTickers + 1] = h
                return h
            end,
        }
        local function Emit(ev, ...)
            for _, f in ipairs(frames) do if f.events[ev] then f:callback(ev, ...) end end
        end
        local function FlushAfter()
            while #timers > 0 do
                local q = timers
                timers = {}
                for _, cb in ipairs(q) do cb() end
            end
        end
        local function LiveTickers()
            local n = 0
            for _, h in ipairs(gateTickers) do if not h.cancelled then n = n + 1 end end
            return n
        end
        local suite
        suite = {
            Database = {
                Initialize = function()
                    local editor = mode == "editor" and { guid = "Player-Self", profile = "Default" }
                        or mode == "foreignEditor" and { guid = "Player-Other", profile = "Default" } or nil
                    suite.RootDB = { skinEnabled = false, installerEditor = editor }
                    return true, "ready", 0
                end,
                GetCharacterInstallationStatus = function() return nil, "Player-Self" end,
                GetActiveProfileName = function() return "Default" end,
            },
            CaptureSessionGold = Noop,
            Skin = { LoadLegacyDatabase = Noop, EnsureEngine = Noop, SetEnabled = Noop,
                SettleChatColors = Noop, IsAvailable = function() return skinLoaded end },
            Menu = { Watch = Noop, EndLogin = Noop, Open = function() installerOpens = installerOpens + 1; return true end },
            Host = { build = "Mainline" },
            Installer = {
                IsOpen = function() return false end,
                IsFirstRunPending = function() return isFirstRun end,
                Open = function(_, _, _, session)
                    Check(not locked and not unitCombat, "installer opened while combat flag still active")
                    Check(session and session.quick == true, "reserved quick setup session lost")
                    installerOpens = installerOpens + 1
                    return true
                end,
                OpenKeepingFramesInUse = function() installerOpens = installerOpens + 1; return true end,
            },
            SuiteProfiles = setmetatable({
                NewCharacterDefault = function() return nil end,
                EnsureModernPanelLayout = function()
                    if suite.InCombat() then return false end
                    layoutRepairs = layoutRepairs + 1
                    return true
                end,
                EnsureModernDarkPetBar = function()
                    if suite.InCombat() then return false end
                    petBarRepairs = petBarRepairs + 1
                    return true
                end,
            }, { __index = function() return Noop end }),
            EquipmentProfiles = { Start = Noop }, UpdateNotice = { MaybeShow = Noop },
            ProfileVariants = { Register = Noop, Start = Noop },
            ProfileIO = { StartNameplateProfile = function() return true end },
            DevMode = { RestoreLogging = Noop, RestoreRestrictions = Noop },
            HostBridge = setmetatable({
                Profiles = {},
                OpenUnitFrameSetup = function(_, offer)
                    if not isFirstRun then return false end
                    if firstOpenAt then return false end
                    if suiteLaunch then return true end
                    reservedOfferCalls = reservedOfferCalls + 1
                    local session = { quick = true }
                    suiteLaunch = function() return offer(session) end
                    return true
                end,
            }, { __index = function() return Noop end }),
            Suite = { order = {}, states = {}, Config = function() return {} end, ApplyDamageTextFont = Noop,
                Start = function()
                    suite.Suite.started = true
                    starts = starts + 1
                end },
        }
        assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))("MSUF_Suite", suite)
        assert(loadfile(root .. "/MSUF_Suite/Appearance/Bootstrap.lua"))("MSUF_Suite", suite)
        assert(loadfile(root .. "/MSUF_Suite/Appearance/Safety.lua"))("MSUF_Suite", suite)
        assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite", suite)
        assert(loadfile(root .. "/MSUF_Suite/Core/InstallerProfiles.lua"))("MSUF_Suite", suite)
        suite.Installer.MaybeShow = suite.InstallerProfiles.MaybeShow
        suite.Installer.IsEditorPending = suite.InstallerProfiles.IsEditorPending
        suite.Installer.ReserveFirstRun = suite.InstallerProfiles.ReserveFirstRun
        assert(loadfile(root .. "/MSUF_Suite/Core/Startup.lua"))("MSUF_Suite", suite)
        Emit("ADDON_LOADED", "MSUF_Suite")
        loggedIn = true
        Emit("PLAYER_LOGIN")
        if mode == "firstRunLateCombat" then
            locked, unitCombat = true, true
        end
        FlushAfter()
        -- During combat: zero starts, zero installer opens, zero CombatGate polling tickers.
        Check(starts == 0 and installerOpens == 0 and LiveTickers() == 0,
            "cold combat start started installer work or polled during combat")
        if isFirstRun then
            Check(reservedOfferCalls == 1 and suiteLaunch ~= nil, "cold combat start did not reserve Core first-run offer")
        end
        -- PLAYER_REGEN_ENABLED fires while UnitAffectingCombat lags true.
        -- Simulate Core's ShowFirstOpen firing on REGEN_ENABLED after 2s deadline expired in combat.
        locked = false
        if isFirstRun then
            local launch = suiteLaunch
            suiteLaunch = nil
            if launch and launch() then
                firstOpenAt = 1
            else
                firstOpenAt = 1
                coreHomeOpens = coreHomeOpens + 1
            end
        end
        Emit("PLAYER_REGEN_ENABLED")
        FlushAfter()
        Check(coreHomeOpens == 0, "Core stole firstOpenAt before Suite's delayed first-run offer")
        if mode == "none" or mode == "foreignEditor" then
            -- Only combat-sensitive repairs queue on CombatGate (no installer gate job!).
            Check(starts == 1 and installerOpens == 0 and not suite.CombatGate.IsPending("suite:startup-installer"),
                "idle or foreign-editor startup queued an installer gate job")
            Check(suite.CombatGate.IsPending("suite:startup-repairs") and layoutRepairs == 0 and petBarRepairs == 0,
                "lingering flag dropped combat-sensitive profile repair")
        else
            Check(starts == 1 and installerOpens == 0 and layoutRepairs == 0 and petBarRepairs == 0,
                "lingering combat flag ran owed installer or repair before combat settled")
            Check(LiveTickers() == 1, "lingering combat flag did not arm CombatGate settlement")
        end
        -- Re-entering combat before settlement must cancel resumeTimer synchronously (0 live timers in combat).
        locked = true
        Emit("PLAYER_REGEN_DISABLED")
        Check(LiveTickers() == 0, "combat re-entry left CombatGate resumeTimer active synchronously")
        -- Real combat exit with lingering flag -> single CombatGate timer after flag clears settles once.
        locked = false
        Emit("PLAYER_REGEN_ENABLED")
        FlushAfter()
        unitCombat = false
        local pendingTimers = gateTickers
        gateTickers = {}
        for _, h in ipairs(pendingTimers) do
            if not h.cancelled then
                h.cancelled = true
                h.cb()
            end
        end
        Check(LiveTickers() == 0, "CombatGate kept polling after settling")
        Check(layoutRepairs == 1 and petBarRepairs == 1, "startup repairs did not settle exactly once")
        local expectedOpens = (isFirstRun or mode == "editor") and 1 or 0
        Check(installerOpens == expectedOpens, "owed installer/editor did not settle exactly once")
        if mode == "foreignEditor" then
            Check(suite.RootDB.installerEditor and suite.RootDB.installerEditor.guid == "Player-Other",
                "foreign character editor receipt was cleared")
        end
        -- No replay on subsequent combat exit.
        Emit("PLAYER_REGEN_ENABLED")
        FlushAfter()
        Check(installerOpens == expectedOpens and layoutRepairs == 1 and petBarRepairs == 1 and LiveTickers() == 0,
            "settled startup or installer ran a second time")
    end
end
print("Suite startup dispatch: " .. checks .. " lifecycle checks passed")
