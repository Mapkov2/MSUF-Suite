-- Actual host first-load lifecycle plus the real Suite installer window.
local root = assert(arg[1], "Suite root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

do
    local host = os.getenv("MSUF_SUITE_TEST_HOST") or root .. "/../MidnightSimpleUnitFrames-7.0"
    for _, forever in ipairs({ false, true }) do
        MSUF2, MSUF_UI, MSUF, MSUFSuiteInstallFrame = nil, nil, nil, nil
        local namespace = { Client = { Flavor = "Mainline", IsForever = forever,
            SupportsOnboardingScenes = not forever } }
        local suite = H.Setup({ root = root, forever = forever, msuf = namespace })
        -- The host settles clean SavedVariables before the dependent Suite.
        MSUF_GlobalDB, MSUF_DB, MSUF_ActiveProfile = nil, nil, nil
        local hostRoot = host .. "/MidnightSimpleUnitFrames/"
        assert(loadfile(hostRoot .. "Kernel/MSUF_SuiteLink.lua"))("MidnightSimpleUnitFrames", namespace)
        assert(loadfile(hostRoot .. "State/MSUF_FirstLoad.lua"))("MidnightSimpleUnitFrames", namespace)
        local firstLoad = namespace.FirstLoad6
        Check(firstLoad:GetInstallKind() == "fresh", host .. ": fixture is not a fresh host")
        -- 8.0 presents the fresh frame picker on Forever without onboarding scenes.
        local pending = not forever or firstLoad.QuickSetup ~= nil
        Check(firstLoad:IsFirstRunPending() == pending, host .. ": wrong client onboarding policy")
        Check(suite.Host.build == "Classic", host .. ": modern host guard was bypassed")
        Check(suite.Installer.MaybeShow("login") == true,
            host .. ": unloaded Options prevented the automatic installer")
        Check(suite.Installer.IsOpen(), host .. ": real installer window did not open")
        Check(suite.RootDB.installation.status == "pending", "opening setup changed its receipt")
        Check(firstLoad:GetState().status == "pending", "Suite changed host onboarding state")
        Check(suite.Installer.MaybeShow("login") == false, "automatic setup opened twice")
        MSUFSuiteInstallFrame:Hide()

        MSUF2 = { frame = H.Widget("Frame") }
        MSUF2.frame:Hide()
        Check(suite.Installer.MaybeShow("login") == true,
            host .. ": loaded but hidden Options prevented automatic setup")
        MSUFSuiteInstallFrame:Hide()
        MSUF2.frame:Show()
        Check(suite.Installer.MaybeShow("login") == not pending,
            host .. ": visible host onboarding lost its existing priority")
        if not pending then MSUFSuiteInstallFrame:Hide() end
        if not forever then
            firstLoad:Start("guided_tour")
            Check(suite.Installer.MaybeShow("login") == false, "visible Quick Setup was interrupted")
            MSUF2.frame:Hide()
            Check(suite.Installer.MaybeShow("login") == true, "hidden Quick Setup blocked the installer")
            MSUFSuiteInstallFrame:Hide()
        end

        -- The host's explicit completion handoff still bypasses the login wait.
        MSUF2.frame:Show()
        Check(suite.Installer.MaybeShow() == true, "host handoff did not open the real installer")
        MSUFSuiteInstallFrame:Hide()
        MSUF2.frame:Hide()
        for _, status in ipairs({ "complete", "skipped" }) do
            suite.RootDB.installation = { revision = 3, status = status }
            suite.Database.SetCharacterInstallationStatus(status)
            Check(suite.Installer.MaybeShow("login") == false, status .. " installation reopened")
        end
        suite.RootDB.installation = nil
        suite.RootDB.characterInstallations = nil
        suite.RootDB.profileInstallations = nil
        Check(suite.Installer.MaybeShow("login") == true, "missing receipt did not recover setup")
        MSUFSuiteInstallFrame:Hide()
        suite.RootDB.installation = { revision = 3, status = "pending" }
        H.combat = true
        Check(suite.Installer.MaybeShow("login") == false, "setup opened during combat")
        H.combat = false
        Check(suite.Installer.MaybeShow("login") == true, "setup did not open after combat")
        MSUFSuiteInstallFrame:Hide()
        firstLoad:Reset()
        firstLoad:GetState().installReason = "no_saved_variables"
        MSUF_ActiveProfile = "Default"
        local coreOpens, fresh = 0, true
        namespace.HostAPI = { OpenUnitFrameSetup = function(freshOnly)
            coreOpens = coreOpens + 1
            return fresh or not freshOnly
        end }
        Check(suite.Installer.MaybeShow("login"), "fresh shared setup was refused")
        if forever then
            local window = MSUFSuiteInstallFrame
            Check(coreOpens == 0 and window:IsShown(), "fresh Forever deferred to an old Core frame picker")
            window.next.scripts.OnClick()
            Check(window.keepFrames.caption:GetText() == suite.Text("Keep current MSUF frames: %s"):format(suite.Text("Off")),
                "fresh Forever kept the standalone Core frames")
            window:Hide()
            firstLoad:GetState().installKind = "upgrade"
        else
            Check(coreOpens == 1 and not suite.Installer.IsOpen(), "Suite opened ahead of Core setup")
        end
        fresh = false
        Check(suite.Installer.MaybeShow("login"), "configured Core did not open Suite setup")
        local window = MSUFSuiteInstallFrame
        Check(window:IsShown() and not window.back:IsShown(), "configured Core entered the shared continuation")
        window.next.scripts.OnClick()
        Check(window.keepFrames:IsShown()
            and window.keepFrames.caption:GetText() == suite.Text("Keep current MSUF frames: %s"):format(suite.Text("On")),
            "Suite first login must offer the full installer and default to keeping existing frames")
        window:Hide()
        Check(suite.Installer.Open(function() namespace.HostAPI.OpenUnitFrameSetup(false) end), "continuation failed to open")
        Check(window:IsShown() and window.back:IsShown(), "shared setup lost the return to Core")
        window.back.scripts.OnClick()
        Check(coreOpens == (forever and 2 or 3) and not window:IsShown(), "Back did not return to the shared setup")

        -- Opening an already loaded Core menu can succeed with no return value.
        -- The real host boundary must still claim the first-login handoff.
        firstLoad:Reset("fresh")
        if forever then MSUF_ActiveProfile = "Personal frames" end
        namespace.Util = { InCombat = function() return false end }
        namespace.ExportPublic = function() end
        UnitAffectingCombat = function() return false end
        namespace.MSUF2 = { OpenUnitFrameSetup = function() coreOpens = coreOpens + 1 end }
        namespace.OpenOptionsFromLauncher = function(page, afterOpen)
            assert(page == "home")
            afterOpen()
        end
        assert(loadfile(hostRoot .. "Runtime/MSUF_HostAPI.lua"))("MidnightSimpleUnitFrames", namespace)
        -- Exercise the real frame launcher on the pre-QuickSetup interface.
        -- QuickLogin below exercises the complete 8.0 interface separately.
        namespace.HostAPI = { OpenUnitFrameSetup = assert(namespace.HostAPI.OpenUnitFrameSetup) }
        Check(suite.Installer.MaybeShow("login"), "loaded Core could not claim the setup")
        Check(coreOpens == (forever and 3 or 4) and not window:IsShown(), "loaded Core opened both setups")

        Check(#H.reported == 0, "real installer raised: " .. tostring(H.reported[1]))
    end
end
local function QuickLogin(forever, saved)
    MSUF2, MSUF_UI, MSUF, MSUFSuiteInstallFrame = nil, nil, nil, nil
    local ns = { Client = { Flavor = "Mainline", IsRetail = true, IsForever = forever, SupportsOnboardingScenes = not forever } }
    local suite = H.Setup({ root = root, forever = forever, msuf = ns })
    MSUF_GlobalDB, MSUF_DB, MSUF_ActiveProfile = saved, nil, "Default"
    local hostRoot = root .. "/../MidnightSimpleUnitFrames-8.0/MidnightSimpleUnitFrames/"
    assert(loadfile(hostRoot .. "Kernel/MSUF_SuiteLink.lua"))("MidnightSimpleUnitFrames", ns)
    assert(loadfile(hostRoot .. "State/MSUF_FirstLoad.lua"))("MidnightSimpleUnitFrames", ns)
    ns.FirstLoad6:GetState()
    ns.Util = { InCombat = function() return H.combat end, IsSecret = function() return false end }
    ns.Translate = function(text) return text end
    ns.EventBus = { Register = function(_, event, _, callback) ns[event] = callback end }
    ns.Scheduler = { ScheduleAfter = function(_, _, callback) ns.delayed = callback end }
    ns.ExportPublic = function() end
    ns.Require = function(key)
        assert(key == "MSUF_GetDefaultProfileForNewCharacters", key)
        return function() end
    end
    assert(loadfile(hostRoot .. "Runtime/MSUF_HostAPI.lua"))("MidnightSimpleUnitFrames", ns)
    return suite, ns.FirstLoad6, ns
end

for _, forever in ipairs({ false, true }) do
    local existing = QuickLogin(forever, { profiles = { Default = { _msufProfileSchema = 600 } } })
    Check(not existing.Installer.MaybeShow("login"), "8.0 upgrade or alt prompted")
    local suite, first, ns = QuickLogin(forever)
    local cues = 0
    ns.HostAPI.PlaySetupSound = function()
        Check(suite.Installer.IsOpen(), "setup cue before the window opened")
        cues = cues + 1
    end
    Check(first.ArmFirstOpen(), "fresh account did not arm")
    if forever then ns.FIRST_FRAME_RENDERED() else ns.PLAYER_ENTERING_WORLD() end
    Check(not ns.delayed, "first open scheduled before both login events")
    if forever then ns.PLAYER_ENTERING_WORLD() else ns.FIRST_FRAME_RENDERED() end
    H.loaded.Bartender4 = true
    Check(suite.Installer.MaybeShow("login") and not suite.Installer.IsOpen(), "installer opened during startup")
    H.combat = true
    Check(suite.Installer.MaybeShow("login"), "duplicate login dropped a queued setup")
    Check(not ns.delayed() and not first:GetState().firstOpenAt, "combat consumed first open")
    H.combat = false
    Check(cues == 0, "queued or blocked setup played the greeting")
    Check(ns.PLAYER_REGEN_ENABLED(), "fresh setup missing")
    Check(cues == 1, "the visible Suite setup did not call the host greeting")
    local w = MSUFSuiteInstallFrame
    Check(w.quick and w.step:GetText() == "1 / 2" and first:GetState().firstOpenAt, "missing two-step handoff")
    Check(not suite.Installer.MaybeShow("login"), "opened twice")
    local name = suite.Database.GetActiveProfileName()
    w.hoverPreset("modernDark")
    w.hoverPreset()
    Check(suite.Database.GetActiveProfileName() == name and first:GetState().status == "pending", "hover changed profile")
    w.modernDark.scripts.OnClick()
    w.next.scripts.OnClick()
    Check(w.step:GetText() == "2 / 2" and w.quickButtons[1]:IsShown(), "missing quick choices")
    Check(w.quickBlocked.actionbars == "Bartender4" and w.body:GetText():find("Bartender4"), "conflict hidden")
    local sample = { general = { castbarPlayerBackend = "MSUF", enablePlayerCastbar = true } }
    local copy = suite.InstallerFrameColors.Apply(sample, { playerCastbar = false })
    Check(copy.general.castbarPlayerBackend == "BLIZZARD" and copy.general.enablePlayerCastbar == false,
        "reload would undo the disabled player castbar")
    Check(sample.general.castbarPlayerBackend == "MSUF" and sample.general.enablePlayerCastbar, "preset changed")
    w.back.scripts.OnClick()
    Check(w.step:GetText() == "1 / 2", "back lost preset page")
    local destination
    ns.OpenOptionsFromLauncher = function(page) destination = page end
    w.close.scripts.OnClick()
    Check(destination == "home", "Later did not go to Dashboard")
    Check(not suite.Installer.MaybeShow("login") and not first:ShouldShowDashboard(), "later reopened")
    Check(suite.Database.GetActiveProfileName() == name and not first:GetState().moveHint, "cancel wrote settings")
    Check(#H.reported == 0, "quick setup raised: " .. tostring(H.reported[1]))

    local _, lifecycle, host = QuickLogin(forever)
    local session
    lifecycle.ArmFirstOpen()
    Check(lifecycle.QuickSetup(function(request) session = request return true end), "missing quick session")
    host.PLAYER_ENTERING_WORLD()
    host.FIRST_FRAME_RENDERED()
    host.delayed()
    lifecycle:CompleteProfileImport("import")
    Check(not lifecycle:GetState().moveHint, "import alone queued a setup hint")
    session.onInstall()
    Check(lifecycle.TakeMoveHint(), "preset import swallowed hint")
    Check(not lifecycle.TakeMoveHint() and not lifecycle.ArmFirstOpen(), "repeated move hint")
    Check(cues == 1, "setup navigation repeated the greeting")
end
print("Suite first login: " .. checks .. " checks passed across both hosts and clients")
