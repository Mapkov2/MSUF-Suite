local addonName, Suite = ...
_G.MSUFSuite = Suite

local initialized = false
local events = CreateFrame("Frame")
local Start
local FinishWorldEntry
local startupFinished = false
local startedBeforeLockdown = false
local waitingForCombat = false
local combatEvent
-- True from a reload's world entry until the queued start runs. Combat that
-- begins in between still starts the modules before lockdown.
local watchingCombatStart = false

local function WatchCombatStart(watch)
    if watchingCombatStart == watch then return end
    watchingCombatStart = watch
    if watch then
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
    elseif not combatEvent then
        events:UnregisterEvent("PLAYER_REGEN_DISABLED")
    end
end

local function SetCombatWait(wait)
    if waitingForCombat == wait then return end
    waitingForCombat = wait
    if wait then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        events:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if combatEvent or watchingCombatStart then
            events:UnregisterEvent("PLAYER_REGEN_DISABLED")
            combatEvent, watchingCombatStart = nil, false
        end
    end
end

-- Starts the modules while combat is known or starting and protected writes
-- are still allowed. Profile repairs and setup keep their post-combat path.
local function StartBeforeLockdown()
    Suite.startingBeforeLockdown = true
    Suite.Dispatch(Start, "PLAYER_ENTERING_WORLD")
    Suite.startingBeforeLockdown = nil
end

local function AutoSetupPending()
    local installer = Suite.Installer
    if installer.IsFirstRunPending() then return true end
    if installer.IsEditorPending then return installer.IsEditorPending() end
    return Suite.RootDB.installerEditor ~= nil
end

local function ReserveFirstRunOffer()
    local installer = Suite.Installer
    if installer and installer.ReserveFirstRun and installer.IsFirstRunPending() then
        Suite.Dispatch(installer.ReserveFirstRun)
    end
end

local function FinishInstaller()
    if Suite.startupError or not Suite.Suite.started then return end
    if Suite.InCombat() and AutoSetupPending() then
        ReserveFirstRunOffer()
        SetCombatWait(true)
        return
    end
    SetCombatWait(false)
    Suite.Dispatch(Suite.Installer.MaybeShow, "login")
    Suite.Dispatch(Suite.UpdateNotice.MaybeShow)
end

local function ShowInstaller(transition)
    if Suite.startupError or not Suite.Suite.started then return end
    if Suite.InCombat() and AutoSetupPending() then
        ReserveFirstRunOffer()
        if transition == "PLAYER_REGEN_ENABLED" and not Suite.IsCombatLocked() and Suite.CombatGate then
            SetCombatWait(false)
            Suite.CombatGate.RunOrDefer("suite:startup-installer", FinishInstaller)
        else
            SetCombatWait(true)
        end
        return
    end
    FinishInstaller()
end

local function FinishDeferredStartup()
    if not startupFinished and not Suite.startupError then Start("PLAYER_REGEN_ENABLED") end
end

-- PLAYER_ENTERING_WORLD distinguishes a real login from /reload. Optional
-- modules loaded later can use this without keeping their own startup frame.
local loginEvent = CreateFrame("Frame")
loginEvent:RegisterEvent("PLAYER_ENTERING_WORLD")
loginEvent:SetScript("OnEvent", function(self, _, isInitialLogin, isReloadingUi)
    -- Only the first world entry counts; later ones are zone changes.
    self:UnregisterAllEvents()
    -- Mark a new login even when the optional XP module never loads. Reloads
    -- retain the generation, including legacy sessions before the first stamp.
    if isReloadingUi ~= true and not Suite.startupError then
        local root = Suite.RootDB
        local generation = root.xpSessionGeneration
        root.xpSessionGeneration = Suite.Finite(generation) and generation >= 0
            and generation < 9007199254740991 and generation + 1 or 1
    end
    Suite.loginKind = isReloadingUi == true and "reload" or "login"
    Suite.CaptureSessionGold(isReloadingUi)
    -- Settle the chat colour ledger before starting the reload layout.
    Suite.Dispatch(Suite.Skin.SettleChatColors)
    -- A reload in combat can report combat here while protected writes are
    -- still allowed. The next frame is already locked. PLAYER_LOGIN has
    -- finished, so loading modules here also avoids a nested login load.
    if isReloadingUi == true and waitingForCombat and not Suite.Suite.started and not Suite.IsCombatLocked() then
        if Suite.InCombat() then
            StartBeforeLockdown()
        else
            -- Combat can still begin before the queued start runs.
            WatchCombatStart(true)
        end
    end
    -- The next frame follows client login readiness and all startup listeners.
    C_Timer.After(0, FinishWorldEntry)
end)

local function HostBindingFailed()
    if not Suite.HostBridge.ProfileBindingFailed() then return false end
    Suite.startupError = "host-profile-binding-failed"
    -- The host may have waited for a name until login. The new Suite root
    -- can already contain imports. Keep it and remember the unfinished fit.
    if Suite.Database.freshInstallation and _G.MSUFSuiteDB == Suite.RootDB then
        Suite.RootDB.pendingFirstFrameLayout = true
    end
    return true
end

local function Initialize()
    if initialized then return true end
    Suite.freshInstall = _G.MSUFSuiteDB == nil
    -- A new factory profile can carry pending nameplate defaults. Without
    -- a bound host they could overwrite existing settings on the next login.
    if Suite.freshInstall and HostBindingFailed() then return false end
    -- Older Suite profiles may live inside MapkoSkinDB. Load the legacy addon
    -- as data only before choosing the Suite profile, then hand skinning to the
    -- Suite-owned engine below.
    if _G.MSUFSuiteDB == nil then Suite.Skin.LoadLegacyDatabase() end
    local ok, reason, quarantined = Suite.Database.Initialize(_G.MSUFSuiteDB, _G.MapkoSkinDB)
    if not ok then
        Suite.startupError = reason
        Suite.Print(Suite.Text("Cannot load suite profiles: %s"):format(tostring(reason)))
        return false
    end
    -- Reported once: the saved root keeps them set aside from now on.
    if quarantined > 0 then
        Suite.Print(Suite.Text("Unreadable Suite profiles were set aside, their data is kept: %d"):format(quarantined))
    end
    -- No standalone SavedVariables always opens setup, including a migration.
    -- Migrated settings stay intact until the player chooses Install.
    if Suite.freshInstall then
        Suite.RootDB.installation = { revision = 3, status = "pending" }
    end
    _G.MSUFSuiteDB = Suite.RootDB
    initialized = true
    return true
end

-- Startup steps run isolated: a step that raises is reported and the others,
-- above all the module start, still run.
local function Step(owner, name, ...)
    Suite.Dispatch(owner[name], ...)
end

-- At combat end and in the reload window, the unit flag can still report
-- combat. Both paths must respect actual lockdown.
local function StartupInCombat(transition)
    if transition == "PLAYER_REGEN_ENABLED" or transition == "PLAYER_ENTERING_WORLD" then
        return Suite.IsCombatLocked()
    end
    return Suite.InCombat(transition)
end

local profilesPrepared = false
local function PrepareProfiles(transition)
    if not Initialize() then return end
    if StartupInCombat(transition) then
        ReserveFirstRunOffer()
        SetCombatWait(true)
        return false
    end
    local skin = _G.MapkoSkin
    local legacy = skin and skin.Suite
    if legacy and legacy.started then
        -- A manually loaded suite must not take ownership from a running old
        -- development runtime. Reloading allows the owner guard to run first.
        Suite.startupError = "legacy-runtime-active"
        Suite.Print(Suite.Text("Reload the UI to start MSUF Suite."))
        return false
    end
    if profilesPrepared then return true end
    local profiles = Suite.SuiteProfiles
    Step(Suite.Skin, "SetEnabled", Suite.RootDB.skinEnabled ~= false)
    Step(profiles, "EnsureNewCharacterProfile")
    Step(Suite.ProfileVariants,"Register")
    -- Bind the correct profile first. StartNameplateProfile owns the startup
    -- CVar transaction, including deferral through a combat reload.
    local name = Suite.HostBridge.ActiveFrameProfileName() or "Default"
    local ran, synced, why = Suite.Dispatch(Suite.Finish, profiles.SyncActive, name, true)
    -- A name from an older MSUF that the Suite cannot store is skipped, not refused: its last profile stays.
    if not ran or synced == false and Suite.Database.IsProfileName(name) then
        Suite.Print(Suite.Text(why or "Profile switch failed"))
        return false
    end
    Step(Suite.ProfileVariants, "Start", false, profiles.EnsureRetailForeverCooldownLayout)
    Step(Suite.EquipmentProfiles, "Start")
    profilesPrepared = true
    return true
end

local function RepairHUDLayouts()
    Step(Suite.SuiteProfiles, "EnsureCenteredTop")
    Step(Suite.SuiteProfiles, "EnsureDeckLayout")
    Step(Suite.SuiteProfiles, "EnsurePreMidnightCooldownVisibility")
    Step(Suite.SuiteProfiles, "EnsurePreMidnightDataTextVisibility")
    Step(Suite.SuiteProfiles, "EnsureWayfarerBuffReminders")
    Step(Suite.SuiteProfiles, "EnsureNexusUnitText")
    Step(Suite.SuiteProfiles, "EnsureNexusTracker")
    Step(Suite.SuiteProfiles, "EnsureNexusBuffReminders")
end

local function FinishPostCombatRepairs()
    if Suite.startupError or Suite.InCombat() then return end
    local profiles = Suite.SuiteProfiles
    Step(profiles, "EnsureModernPanelLayout")
    Step(profiles, "EnsureModernDarkTooltips")
    Step(profiles, "EnsureModernDarkMinimap")
    Step(profiles, "EnsureModernDarkPetBar")
    RepairHUDLayouts()
    Step(profiles, "EnsureRetailResourceStack", false)
end

local function RunStartupRepairs(transition)
    if transition == "PLAYER_REGEN_ENABLED" and Suite.InCombat() then
        if not Suite.IsCombatLocked() and Suite.CombatGate then
            Suite.CombatGate.RunOrDefer("suite:startup-repairs", FinishPostCombatRepairs)
        else
            -- The unit combat flag can outlast the first deferred startup pass.
            C_Timer.After(0, FinishPostCombatRepairs)
        end
    else
        FinishPostCombatRepairs()
    end
end

-- The client can cut a long login start ("script ran too long") and the module it hit stays stopped. Each enabled
-- module that is not running gets one more start, one per frame so each runs in a fresh script.
local function RetryStoppedModules()
    local controller, missing = Suite.Suite, nil
    for _, id in ipairs(controller.order) do
        local state = controller.states[id]
        if not state.active and not state.unavailable and controller.Config(id).enabled then
            missing = missing or {}
            missing[#missing + 1] = id
        end
    end
    if not missing then return end
    local index = 0
    local function RetryNext()
        index = index + 1
        Suite.startingModules = true
        Suite.Dispatch(controller.RetryStartup, missing[index])
        Suite.startingModules = nil
        if missing[index + 1] then C_Timer.After(0, RetryNext) end
    end
    C_Timer.After(0, RetryNext)
end

function Start(transition)
    if startupFinished or Suite.startupError then return end
    if not PrepareProfiles(transition) then
        if Suite.startupError then
            SetCombatWait(false)
        elseif transition == "PLAYER_REGEN_ENABLED" and not Suite.IsCombatLocked() and Suite.InCombat() and Suite.CombatGate then
            SetCombatWait(false)
            Suite.CombatGate.RunOrDefer("suite:startup-finish", FinishDeferredStartup)
        end
        return
    end
    local beforeLockdown = transition == "PLAYER_ENTERING_WORLD"
    if beforeLockdown then
        -- Settle the saved UI scale before the skin or modules measure UIParent.
        local applyScale = Suite.HostBridge.Profiles.ApplyCurrentProfileGlobalUiScale
        if applyScale then Suite.Dispatch(applyScale) end
        Step(Suite.Skin, "ApplyStartupLayout")
    else
        startupFinished = true
        SetCombatWait(false)
    end
    if not Suite.Suite.started then
        Suite.startingModules = true
        Step(Suite.Suite, "Start")
        Suite.startingModules = nil
        -- The start filled the missing defaults of the login profile.
        Step(Suite.ProfileVariants, "Start", true)
        local ran, ok, reason = Suite.Dispatch(Suite.Finish, Suite.ProfileIO.StartNameplateProfile, transition)
        if ran and not ok and reason then Suite.Print(Suite.Text(reason)) end
    end
    -- Profile repairs and setup retain their normal post-combat start path.
    if beforeLockdown then
        if Suite.InCombat() then ReserveFirstRunOffer() end
        Step(Suite.Skin, "FinishStartupLayout")
        startedBeforeLockdown = Suite.Suite.started == true
        return
    end
    if startedBeforeLockdown then Step(Suite.Suite, "RetryStartup") else Suite.Dispatch(RetryStoppedModules) end
    RunStartupRepairs(transition)
    ShowInstaller(transition)
    -- A restored combat force flag must never gate the Suite's own startup.
    if Suite.RootDB.devModeCVars then Step(Suite.DevMode, "RestoreRestrictions", transition) end
end

-- Finish the login dispatch before loading optional addons. AceAddon may
-- enable unrelated addons on a nested ADDON_LOADED while login is in flight.
local startQueued = false
local function RunStart()
    startQueued = false
    WatchCombatStart(false)
    Start(combatEvent)
end

local function QueueStart(beforeSkinLogin)
    -- A failed host binding must not switch a saved Suite profile to Default.
    if startQueued or HostBindingFailed() then return end
    -- An already loaded skin must see the selected profile on its login pass.
    -- An unloaded skin stays in the deferred path: profile sync may load it.
    if beforeSkinLogin and Suite.Client.IsAddOnLoaded("MSUF_Suite_Skin") and Suite.Skin.IsAvailable() then
        if not PrepareProfiles() then return end
    end
    -- Combat can end before the queued callback reads the unit combat flag.
    if Suite.InCombat() then ReserveFirstRunOffer() end
    SetCombatWait(true)
    startQueued = true
    C_Timer.After(0, RunStart)
end

function FinishWorldEntry()
    Step(Suite.Menu, "EndLogin")
    if waitingForCombat and not startupFinished then
        if not startQueued then RunStart() end
    else
        ShowInstaller()
    end
end

events:SetScript("OnEvent", function(self, event, loadedAddon)
    if event == "ADDON_LOADED" then
        if loadedAddon ~= addonName then return end
        self:UnregisterEvent("ADDON_LOADED")
        if not Initialize() then
            self:UnregisterAllEvents()
            return
        end
        if Suite.RootDB.devModeCVars then Step(Suite.DevMode, "RestoreLogging") end
        -- Load the Suite-owned skin engine before PLAYER_LOGIN so it can skin
        -- Blizzard's first visible frames without a reload.
        if Suite.RootDB.skinEnabled ~= false then Step(Suite.Skin, "EnsureEngine") end
        Step(Suite.Menu, "Watch")
        -- Before the client reads it at login; PLAYER_LOGIN sets it again
        -- once every addon's SharedMedia fonts are registered.
        Step(Suite.Suite, "ApplyDamageTextFont")
        if IsLoggedIn() then
            self:UnregisterEvent("PLAYER_LOGIN")
            QueueStart()
        end
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        Step(Suite.Suite, "ApplyDamageTextFont")
        QueueStart(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if startupFinished then
            ShowInstaller(event)
        else
            if not combatEvent then self:RegisterEvent("PLAYER_REGEN_DISABLED") end
            combatEvent = event
            WatchCombatStart(false)
            QueueStart()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if watchingCombatStart then
            -- The client sends this event before lockdown begins.
            WatchCombatStart(false)
            if not Suite.Suite.started and not Suite.IsCombatLocked() then StartBeforeLockdown() end
        else
            combatEvent = event
        end
    end
end)
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
