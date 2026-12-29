local _, Suite = ...
local Installer = {}
local DB, A, Picker, Text = Suite.Database, Suite.InstallerAppearance, Suite.InstallerProfiles, Suite.Text
Suite.Installer, DB.factoryLayout = Installer, Picker.DefaultLayout
local Pages, Start, Modules, Colors, Skins = Suite.InstallerPages, Suite.InstallerStart, Suite.InstallerModules,
    Suite.InstallerFrameColors, Suite.InstallerSkin
local START, PRESET, COLORS_STEP, MODULES_STEP, SCALE_STEP, REVIEW_STEP, SKIN_STEP, COMPLETE = 1, 2, 3, 4, 5, 6, 7, 8
-- Everything the player chose so far. Nothing is written to the settings until Install.
local S = { selected = Picker.DefaultLayout, looks = {}, overrides = {}, keepFrames = true, defaultFrames = false,
    raidEssentials = true, useScale = false, scale = 1, scalePreset = "custom", page = START }
Installer.state = S
local frame, backToUnitFrames
-- Dashboard previews belong to the open window. paused: the first setup that combat closed.
local previewSession, factoryFrames, paused
local function FramePreview(layout)
    if S.defaultFrames then return factoryFrames end
    return Suite.HostBridge.FactoryFramePreview(layout)
end

local function FrameSource(source)
    if source == "default" and not factoryFrames then
        factoryFrames = previewSession.factory()
        if not factoryFrames then return false end
        Picker.UseSharedFont(factoryFrames)
    end
    S.keepFrames, S.defaultFrames = source == "current", source == "default"
    return true
end
-- The last page's undo hint: the profile the install switched away from, else whether a restore point was kept.
local switchedFrom, restorePointKept

local function Unanswered()
    local status, guid = DB.GetCharacterInstallationStatus()
    return Suite.RootDB ~= nil and status ~= "complete" and status ~= "skipped"
        and not (guid and Suite.SuiteProfiles.NewCharacterDefault())
end

-- deferred: this session does not ask by itself any more; the player can still answer.
function Installer.IsFirstRunPending() return not Installer.deferred and Unanswered() end

function Installer.IsOpen() return frame ~= nil and frame:IsShown() or false end
local function NotifyInstaller(event) if EventRegistry then EventRegistry:TriggerEvent(event) end end
-- Refusal reasons arrive as English text and are translated where shown.
local function ReasonText(reason) return Suite.StatusText(tostring(reason or "Installation failed"), Text) end

local function FrameProfileName()
    local name = Suite.HostBridge.ActiveFrameProfileName()
    return type(name) == "string" and name ~= "" and name or DB.GetActiveProfileName()
end

-- Each preset keeps its own palette while others are tried.
local function Look(layout) return Picker.HasPaletteChoice(layout) and S.looks[layout] or nil end
local function AppliedLook() return Look(S.selected) end
local function SkinPreset() return Suite.Presets.Layout(S.selected, "Skin") end
-- The player's module choices, for whichever preset, with those another addon forbids in the quick setup.
local function Choices()
    return frame and Modules.PreviewChoices(frame, S.overrides) or S.overrides
end

-- Decode once per visible setup session. The source string is already
-- interned. Keep it as a reference instead of copying it into every key.
local decodedFactories = {}
local function FactoryProfile(layout, authored)
    layout = layout or S.selected
    local look = not authored and Look(layout) or nil
    local compact = Suite.Presets.Layout(layout, "Module")
    if type(compact) ~= "string" then return nil, "Suite factory profile unavailable" end
    local cacheKey = layout .. ":" .. (look or "authored")
    local slot = decodedFactories[cacheKey]
    if slot and slot.source == compact then return slot.profile end
    local profile, reason = Suite.ProfileIO.PrepareProfile(compact, false)
    if not profile then return nil, reason end
    profile = Suite.Presets.SetupProfile(profile, layout)
    if look then Suite.Suite.StyleProfile(profile, look, true) end
    decodedFactories[cacheKey] = { source = compact, profile = profile }
    return profile
end

local function PreparedProfile(scale)
    local factory, reason = FactoryProfile()
    if not factory then return false, reason end
    local profile = Suite.CopyValue(factory)
    local modules = profile.suite.modules
    Picker.PrepareCooldowns(modules.cooldownManager, S.selected, S.keepFrames, S.raidEssentials)
    local preset = { layout = S.selected, look = AppliedLook(), skin = S.skin, overrides = Choices() }
    local view = Suite.InstallerPreviewModel.Viewport({ useScale = scale ~= nil, scale = scale })
    preset.width, preset.height = view.width, view.height
    profile.suite.resetPreset = preset
    Suite.Presets.ApplyLayout(modules, preset)
    return profile
end

-- The profile Install writes and whether it is a new one (Profiles.lua: keeping the frames without colors
-- replaces the Suite settings of the active MSUF profile; every other choice creates a profile).
local function InstallTarget(preview)
    if not S.keepFrames then return Picker.NextFactoryName(Picker.LayoutName(S.selected), preview), true end
    if Colors.Choices() then return Picker.NextFactoryName("MSUF Suite Setup", preview), true end
    return FrameProfileName(), false
end

-- What Install does with the current choice; Profiles.lua keeps the restore point only through the workbench.
local function InstallPlan()
    local name, created = InstallTarget(true)
    S.planned = FrameProfileName()
    if created then
        return Text('Install creates the profile "%s" and switches to it. "%s" stays as it is.'):format(name, FrameProfileName())
    end
    return Text(Suite.HostBridge.ProfileWorkbench()
        and 'Install changes the modules and skin of "%s", not its frames. It keeps a restore point "Before Suite setup".'
        or 'Install changes the modules and skin of "%s", not its frames.'):format(name)
end

local function ApplySuiteOnly(target, profile, finish, frameColors)
    local options = { preserveSkinLayout = true, screenHeight = false, frameColors = frameColors,
        colorProfileName = frameColors and target or nil }
    return Suite.SuiteProfiles.InstallSuiteFactory(FrameProfileName(), profile, SkinPreset(), AppliedLook(), finish, options)
end

local function ApplyFullFactory(target, profile, finish, frameColors)
    local host, compact = Suite.HostBridge
    if S.defaultFrames then
        -- Keep the host format and the normal transactional import. The
        -- bundled envelope alone lacks Core's current fresh-profile overrides.
        compact = host.TransformFrameFactory(host.FactoryFrameCompact(Suite.Client.isForever), function()
            if frameColors then return Colors.Apply(factoryFrames, frameColors) end
            return factoryFrames
        end)
        frameColors = nil
    else
        compact = host.LayoutFrameCompact(S.selected, profile.suite.resetPreset)
    end
    return Suite.SuiteProfiles.InstallFactory(target, compact, profile,
        Suite.Client.AddOnEnabled("MSUF_Suite_Skin") and SkinPreset() or nil,
        AppliedLook(), finish, { screenHeight = false, preserveSkinLayout = true,
            frameColors = frameColors })
end

local function PixelPerfectScale(fallback)
    local pixel = type(Suite.HostBridge.Profiles.GetPixelPerfectScale) == "function" and Suite.HostBridge.Profiles.GetPixelPerfectScale()
    return tonumber(pixel) or fallback
end

local function UpdatePixelScale()
    if S.useScale and S.scalePreset == "pixel" then S.scale = PixelPerfectScale(S.scale) end
end

-- Only this synchronous transaction may change the preview's profile identity.
local function ChangeProfile(action, ...)
    local previous = frame and frame.setupApplying
    if frame then frame.setupApplying = true end
    local ran, ok, reason = Suite.Dispatch(Suite.Finish, action, ...)
    if frame then frame.setupApplying = previous end
    if not ran then return false, "Installation failed" end
    return ok, reason
end

-- Only a chosen or transferred scale has a preset to apply. A native projection is read-only.
local function LayoutScale()
    if S.useScale and not (previewSession and previewSession.quick) then return S.scale, S.scalePreset end
    if S.keepFrames or backToUnitFrames then return end
    local scale, preset = Suite.HostBridge.CurrentGlobalScale()
    return scale or Suite.HostBridge.BlizzardScale(), preset
end

-- The character has its setup: a session's owner hears about it once, before the window closes.
local function Completed(previousProfile)
    DB.SetCharacterInstallationStatus("complete", previousProfile)
    DB.SetCharacterInstallationStatus("complete")
    local session = previewSession
    previewSession, factoryFrames, S.defaultFrames = nil, nil, false
    if session and session.onInstall then session.onInstall() end
    -- The profile's UI scale moved the window.
    if frame then A.Fit(frame) end
    NotifyInstaller("MSUFSuite.Installer.Finished")
end

-- Validate the scale before installation. FinishSetup runs with the new
-- profile active so the host can apply its tooltip choice and scale.
-- A refusal rolls back the transaction and frees the name for a retry.
function Installer.Apply()
    if Suite.InCombat() then return false, "Finish combat first." end
    local _, guid = DB.GetCharacterInstallationStatus()
    if type(Suite.RootDB) ~= "table" or not guid then return false, "Suite database unavailable" end
    -- The Dashboard may be previewing from a Core profile that has no
    -- Suite settings yet. Keep the two owners separate for undo and receipts.
    local previousProfile, previousFrames = DB.GetActiveProfileName(), FrameProfileName()
    local target, created = InstallTarget()
    -- The player read about the profile that was in use then. Another one can have become active since, and its frames
    -- would be kept or its settings replaced.
    if S.keepFrames and S.planned and S.planned ~= previousFrames then
        Installer.Refresh()
        return false, "Settings changed. Review again before applying."
    end
    UpdatePixelScale()
    local scale, preset = LayoutScale()
    local spec = preset and { msufScale = 1, global = { preset = preset, scale = scale } }
    if spec then
        local ready, why = Suite.HostBridge.ScaleReady(spec)
        if not ready then return false, why end
    end
    local profile, reason = PreparedProfile(scale)
    if not profile then return false, reason end
    local layout = S.selected
    local enableSkin = (S.skin and S.skin ~= Skins.BLIZZARD or layout == "blizzard" or layout == "preMidnight" or layout == "nexus"
        or layout == "sha" or layout == "yulu" or layout == "glow" or layout == "cinematic" or Suite.InstallerLayout.IsCompact(layout))
        and Suite.Client.AddOnEnabled("MSUF_Suite_Skin")
    if enableSkin then
        local loaded, skinReason = Suite.Skin.EnsureEngine()
        if not loaded then return false, skinReason end
    end
    local frameColors = Colors.Choices()
    local function FinishSetup()
        if not S.keepFrames and not Suite.Presets.ApplyFrameTooltips(profile, frameColors) then return false end
        if not spec then return true end
        if S.keepFrames then spec.msufScale = Suite.HostBridge.SavedFrameScale() end
        return Suite.HostBridge.ApplyScale(spec)
    end
    local apply = S.keepFrames and ApplySuiteOnly or ApplyFullFactory
    local ok, reason = ChangeProfile(apply, target, profile, FinishSetup, frameColors)
    if not ok then return false, reason end
    switchedFrom, restorePointKept = created and previousFrames or nil, not created and Suite.HostBridge.ProfileWorkbench() ~= nil
    -- New profiles already have a fresh baseline unless Setup also enables the skin.
    local restartHistory = not created or enableSkin and Suite.RootDB.skinEnabled ~= true
    if enableSkin then Suite.Skin.SetEnabled(true) end
    if restartHistory then Suite.HostBridge.RestartHistory() end
    Suite.SuiteProfiles.EnsureNewCharacterProfile()
    Suite.RootDB.installation = {
        revision = 4, status = "complete", profile = S.keepFrames and "suite" or layout, resetPresetRecorded = true,
        layout = Suite.Client.isForever and "forever" or "retail",
        look = AppliedLook() or "authored", keepFrames = S.keepFrames,
        frameColors = frameColors,
        modernMeterMenuRevision = 2,
        modernPanelAnchorRevision = 1,
        resourceStackRevision = 1,
        preMidnightCooldownVisibilityRevision = 1, preMidnightDataTextVisibilityRevision = 1,
        nexusUnitTextRevision = layout == "nexus" and not S.keepFrames and 1 or nil,
        nexusTrackerRevision = layout == "nexus" and not S.keepFrames and 1 or nil,
        nexusRemindersRevision = layout == "nexus" and not S.keepFrames and 1 or nil,
        frameProfileName = FrameProfileName(),
        moduleOverrides = Choices(),
        raidEssentials = not Suite.Client.isForever and S.raidEssentials,
        uiScaleEnabled = S.useScale, uiScale = S.useScale and S.scale or nil,
        uiScalePreset = S.useScale and S.scalePreset or nil,
    }
    Completed(previousProfile)
    return true
end

-- A profile the player brought along or already had is in use now: no preset, scale or account default changes.
local function TakenOver(previousProfile, previousFrames)
    local name = FrameProfileName()
    switchedFrom, restorePointKept = previousFrames ~= name and previousFrames or nil, false
    Completed(previousProfile)
    S.page = COMPLETE
    Installer.Refresh()
    Suite.HostBridge.PlaySetupSound("done")
end

-- Reuse the existing profile transaction; no factory, scale or account
-- default is changed by this character's choice.
function Installer.UseExistingProfile(name)
    if Suite.InCombat() then return false, "Finish combat first." end
    local _, guid = DB.GetCharacterInstallationStatus()
    if not Suite.RootDB or not guid then return false, "Suite database unavailable" end
    local previousProfile, previousFrames = DB.GetActiveProfileName(), FrameProfileName()
    local ok, reason = ChangeProfile(Suite.SuiteProfiles.Activate, name)
    if not ok then return false, reason end
    TakenOver(previousProfile, previousFrames)
    return true
end

function Installer.ImportProfile()
    local _, guid = DB.GetCharacterInstallationStatus()
    if not Suite.RootDB or not guid then return Pages.Status(frame, ReasonText("Suite database unavailable"), true) end
    local previousProfile, previousFrames = DB.GetActiveProfileName(), FrameProfileName()
    Start.Import(frame, ChangeProfile, function() TakenOver(previousProfile, previousFrames) end)
end

------------------------------------------------------------------ window
local function CreateWindow()
    local window = A.CreateWindow()
    window:SetScript("OnEvent", function(self) self:Hide() end)
    window:HookScript("OnShow", function(self)
        if Suite.InCombat() then
            self:Hide()
            return
        end
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
    end)
    window:HookScript("OnHide", function(self)
        self:UnregisterEvent("PLAYER_REGEN_DISABLED")
        window.shownView = nil
        local session = previewSession
        local firstRun = session and (session.quick or session.modeLabels ~= nil)
        -- Combat is no answer: the first setup comes back once it ends, as the player left it.
        paused = firstRun and Suite.InCombat() and Picker.OfferQuickSetup(session) and session or nil
        previewSession = nil
        -- Release before onBack, which can synchronously reopen the installer.
        decodedFactories = {}
        Suite.InstallerPreview.Close(window)
        Suite.HostBridge.ReleaseFramePreviews()
        if paused then
            Colors.ClosePicker(true)
            return Start.Cancel(window)
        end
        if session then Colors.Reset() else Colors.ClosePicker(true) end
        factoryFrames, S.defaultFrames = nil, false
        -- The last page still has the reload to offer after the fight.
        local returns = S.page == COMPLETE and Suite.InCombat()
        Start.Reset(window, returns and window.import.asking)
        if returns then
            Suite.CombatGate.RunOrDefer("suite:setup-done", function()
                if S.page ~= COMPLETE or window:IsShown() then return end
                window:Show()
                Installer.Refresh()
                -- An open question about macros keeps the controller.
                if not window.import.asking then Suite.Client.ResumeControllerWindow(window) end
            end)
        end
        if session then
            if firstRun then Installer.deferred = true end
            if session.onBack and not Suite.InCombat() then session.onBack() end
        end
        if not Installer.IsFirstRunPending() and not window:IsShown() then NotifyInstaller("MSUFSuite.Installer.Finished") end
    end)
    Suite.Client.AttachControllerWindow(window)
    return window
end

-- The pages of this setup in order. MSUF's own unit frame setup already chose the frames and their colors.
local FULL, AFTER_FRAMES, QUICK = { PRESET, COLORS_STEP, SKIN_STEP, MODULES_STEP, SCALE_STEP, REVIEW_STEP },
    { PRESET, SKIN_STEP, MODULES_STEP, SCALE_STEP, REVIEW_STEP }, { PRESET, COLORS_STEP, SKIN_STEP }
local STEP_NAMES = { [PRESET] = "Preset", [COLORS_STEP] = "Colors", [SKIN_STEP] = "Skin", [MODULES_STEP] = "Modules",
    [SCALE_STEP] = "UI scale", [REVIEW_STEP] = "Review" }
local function Steps() return frame.quick and QUICK or backToUnitFrames and AFTER_FRAMES or FULL end

local function StepIndex(page)
    for index, step in ipairs(Steps()) do if step == page then return index end end
end

-- origin: the step a detour returns to; back on that step the detour is over.
local function Go(page, origin)
    S.page, S.origin = page, origin ~= page and origin or nil
    Installer.Refresh()
end

-- openDashboard: MaybeShow("login") opens the Dashboard once after this reload (the saved key keeps its old name).
local function ReloadInstallation(window, openDashboard)
    if Suite.InCombat() then
        Pages.Status(window, Text("Finish combat first."), true)
        return
    end
    local _, guid = DB.GetCharacterInstallationStatus()
    Suite.RootDB.installerEditor = openDashboard and guid and { guid = guid, profile = DB.GetActiveProfileName() } or nil
    ReloadUI()
end

local function Install(window)
    local ok, reason = Installer.Apply()
    if not ok then return Pages.Status(window, ReasonText(reason), true) end
    S.page, S.origin = COMPLETE, nil
    if window.quick then
        window.quick = false
        window:Hide()
        ReloadInstallation(window)
        return
    end
    Installer.Refresh()
    Suite.HostBridge.PlaySetupSound("done")
end

local function OnNext(window)
    if S.page == COMPLETE then return ReloadInstallation(window) end
    if S.page == START then
        if window.startView == "import" then return Installer.ImportProfile() end
        local ok, reason = Installer.UseExistingProfile(window.existing.chosen)
        if not ok then Pages.Status(window, ReasonText(reason), true) end
        return
    end
    -- A step opened from the review or, in the quick setup, from the preview returns to where it came from.
    if S.origin then return Go(S.origin) end
    if S.page == PRESET then
        local profile, reason = FactoryProfile()
        if not profile then return Pages.Status(window, ReasonText(reason), true) end
    end
    local target = Steps()[StepIndex(S.page) + 1]
    if not target then return Install(window) end
    Go(target)
    Suite.HostBridge.PlaySetupSound("step")
end

local function OnBack(window)
    if S.page == START then
        Start.Cancel(window)
        window.startView = "ways"
        return Installer.Refresh()
    end
    if S.origin then return Go(S.origin) end
    local index = StepIndex(S.page)
    if index > 1 then return Go(Steps()[index - 1]) end
    if backToUnitFrames then
        window:Hide()
        return backToUnitFrames()
    end
    -- A setup the Dashboard opened returns there, a first run to the choice of its ways.
    if previewSession and not previewSession.modeLabels then return window:Hide() end
    window.startView = "ways"
    Go(START)
end

local function OnClose(window)
    if S.page == COMPLETE then return ReloadInstallation(window, true) end
    if previewSession then
        local later = previewSession.onLater
        window:Hide()
        if later and not Suite.InCombat() then later() end
        return
    end
    if Unanswered() and DB.SetCharacterInstallationStatus("skipped") then
        local installation = Suite.RootDB.installation
        if type(installation) ~= "table" or installation.status == "pending" then
            Suite.RootDB.installation = { revision = 2, status = "skipped" }
        end
    end
    window:Hide()
end

-- Preserve the full setup's scale for a change of mind.
local function SetQuick(window, quick)
    if not previewSession or window.quick == quick then return end
    if quick then S.fullScale, S.useScale = S.useScale, false else S.useScale = S.fullScale == true end
    -- Each way keeps its own module choices: the quick setup shows only a few of them.
    S.overrides, S.otherOverrides = S.otherOverrides, S.overrides
    -- Only the quick setup shows the player castbar's switch.
    Colors.SetPlayerCastbar(nil)
    window.quick, previewSession.quick = quick, quick
end

local function ChooseWay(way)
    if Suite.InCombat() then return end
    if way == "import" or way == "existing" then
        frame.startView = way
        return Installer.Refresh()
    end
    SetQuick(frame, way == "quick")
    Go(PRESET)
end

local function ToggleModule(id)
    if id == "cast" then
        local on = frame.layoutPreview.frameColorFrames.general.enablePlayerCastbar == false
        local own = S.keepFrames and Suite.HostBridge.CurrentFramePreview() or FramePreview(S.selected)
        -- Back to what these frames do is no choice, which alone would make a new profile of kept frames.
        if own and own.general and (own.general.enablePlayerCastbar ~= false) == on then on = nil end
        Colors.SetPlayerCastbar(on)
        return Installer.Refresh()
    end
    if frame.quick and frame.quickBlocked[id] then return end
    local profile = FactoryProfile()
    local enabled = profile and Modules.Enabled(profile, id, Choices())
    if enabled == nil then return end
    -- Back to what the preset does is no choice of its own: the next preset decides again.
    if Modules.Enabled(profile, id) == not enabled then S.overrides[id] = nil else S.overrides[id] = not enabled end
    frame.moduleFocus, frame.layoutPreview.selectedModule = id, id
    Installer.Refresh()
end

-- A click on a part of the preview opens the step it belongs to; the small preview of the gallery grows instead.
local function Navigate(module)
    if S.page == START or not A.Answers() then return end
    if S.page == PRESET then return Suite.InstallerPreview.FullScreen(frame, S.selected) end
    local target = module == "frames" and COLORS_STEP or MODULES_STEP
    if module == "frames" and backToUnitFrames then return end
    frame.layoutPreview.selectedModule = module
    if module ~= "frames" then Modules.Focus(frame, module) end
    if target == S.page then return Installer.Refresh() end
    -- Only the review and the quick setup, which has no such step, are returned to; the full setup goes on from there.
    Go(target, S.origin or (frame.quick or S.page == REVIEW_STEP) and S.page or nil)
end

local function PreviewOptions(layout)
    local scale = layout and LayoutScale()
    return { keepFrames = S.keepFrames, defaultFrames = S.defaultFrames, useScale = scale ~= nil, scale = scale,
        look = Look(layout or S.selected), useRaidEssentials = S.raidEssentials, layoutStep = S.page == PRESET,
        modulesStep = S.page == MODULES_STEP, near = S.page == COLORS_STEP and frame.layoutPreview.frameColorsNear }
end

local function BuildPages(window)
    window.pages = {}
    for page = START, COMPLETE do window.pages[page] = A.Page(window) end
    Suite.InstallerPreview.Build(window, function(layout, preload)
        if preload then return FactoryProfile(layout) end
        layout = layout or S.selected
        return FactoryProfile(layout), Choices(), PreviewOptions(layout)
    end, PreviewOptions, FramePreview, Navigate)
    Start.Build(window, window.pages[START], ChooseWay)
    Suite.InstallerGallery.Build(window, window.pages[PRESET], {
        chooseLayout = function(layout)
            S.selected = layout
            Installer.Refresh()
        end,
        chooseLook = function(look)
            S.looks[S.selected] = look
            Installer.Refresh()
        end,
        keepFrames = function()
            S.keepFrames = not S.keepFrames
            Installer.Refresh()
        end,
        frameSource = function(source)
            if not previewSession then return end
            if not FrameSource(source) then
                return Pages.Status(window, ReasonText("Factory frame profile unavailable"), true)
            end
            Installer.Refresh()
        end,
        cooldowns = function()
            S.raidEssentials = not S.raidEssentials
            Installer.Refresh()
        end,
        previewProfile = function(layout) return FactoryProfile(layout, true) end,
    })
    Modules.Build(window, window.pages[MODULES_STEP], ToggleModule, function()
        S.overrides = {}
        Installer.Refresh()
    end)
    Modules.BuildQuick(window, window.pages[COLORS_STEP], ToggleModule)
    Colors.Build(window.layoutPreview, window.pages[COLORS_STEP])
    Skins.Build(window, window.pages[SKIN_STEP], function(skin)
        S.skin = skin
        Installer.Refresh()
    end)
    Pages.BuildScale(window, window.pages[SCALE_STEP], S)
    Pages.BuildReview(window, window.pages[REVIEW_STEP], function(page) Go(page, REVIEW_STEP) end)
    Pages.BuildDone(window, window.pages[COMPLETE])
end

local function Build()
    if frame then return frame end
    local window = CreateWindow()
    window.setupPreview = Suite.HostBridge.SetupPreview() or false
    window.quick, window.quickBlocked, window.quickNotice = false, {}, ""
    A.BuildHeader(window, #FULL, function(index)
        if S.page > START and S.page < COMPLETE then Go(Steps()[index]) end
    end)
    Pages.BuildFrame(window, {
        next = function() OnNext(window) end,
        back = function() OnBack(window) end,
        close = function() OnClose(window) end,
        install = function() Install(window) end,
        fullScreen = function() Suite.InstallerPreview.FullScreen(window, S.selected) end,
    })
    BuildPages(window)
    -- Kept only once complete: a build cut by an error or the script time limit is redone on the next open.
    UISpecialFrames[#UISpecialFrames + 1] = "MSUFSuiteInstallFrame"
    frame = window
    return window
end

------------------------------------------------------------------ pages
-- The staged profile once the preview has read it: painting a page never decodes a preset by itself.
local function ReadProfile(f)
    return f.layoutPreview.known[S.selected] and FactoryProfile() or nil
end

-- short: for the step tab, which has less room.
local function ModuleSummary(f, profile, short)
    if not profile then return "" end
    local on, changed, total = Modules.Count(f, profile, Choices())
    local text = Text(short and "%d on" or "%d / %d enabled"):format(on, total)
    return changed > 0 and text .. ", " .. Text("%d changed"):format(changed) or text
end

local function PaintHeader(f, profile)
    local steps = Steps()
    local current = S.page > START and S.page < COMPLETE and (StepIndex(S.page) or StepIndex(S.origin) or #steps) or 0
    f.step:SetText(S.page == COMPLETE and Text("Done") or current > 0 and ("%d / %d"):format(current, #steps) or Text("Setup"))
    A.Progress(f, current, #steps)
    for index, step in ipairs(steps) do
        local tab = f.steps[index]
        tab.caption:SetText(Text(STEP_NAMES[step]))
        tab.detail:SetText(step == PRESET and Text(Picker.LayoutName(S.selected))
            or step == COLORS_STEP and Text(Colors.Changed() and "Changed" or S.keepFrames and "As now" or "As in preset")
            or step == SKIN_STEP and Skins.Label(S.skin) or step == MODULES_STEP and ModuleSummary(f, profile, true)
            or step == SCALE_STEP and Pages.ScaleText(S) or Text("Check and install"))
    end
end

local function PaintButtons(f)
    local page, view = S.page, f.startView
    local ways, complete = page == START and view == "ways", page == COMPLETE
    local last = page ~= START and not complete and not S.origin and StepIndex(page) == #Steps()
    f.back:SetShown(not ways and not complete)
    f.next:SetShown(not ways)
    A.Enable(f.close, not f.import.asking)
    if page ~= START then
        A.Enable(f.next, not f.import.asking)
        f.next.caption:SetText(Text(complete and "Reload UI" or last and (f.quick and "Install and reload" or "Install")
            or S.origin == REVIEW_STEP and "Back to review" or "Continue"))
    end
    f.close:SetWidth(complete and 300 or 200)
    f.close.caption:SetWidth(complete and 300 or 200)
    local firstRun = previewSession and (previewSession.quick or previewSession.modeLabels ~= nil)
    f.close.caption:SetText(Text(complete and "Reload and open Dashboard" or firstRun and "Later"
        or not previewSession and Unanswered() and "Skip Suite Setup" or "Close without installing"))
    -- The preset as it is. Settings of the profile in use are only replaced after the review.
    local install = page == PRESET and not f.quick and select(2, InstallTarget(true))
    f.install:SetShown(install)
    f.fullScreen:SetShown(f.layoutPreview:IsShown() and page ~= SKIN_STEP)
    f.fullScreen:ClearAllPoints()
    f.fullScreen:SetPoint("TOPLEFT", f, "TOPLEFT", install and 600 or 748, -652)
end

local function PaintPreset(f)
    Suite.InstallerGallery.Paint(f, { layout = S.selected, look = Look(S.selected), keepFrames = S.keepFrames,
        defaultFrames = S.defaultFrames, raidEssentials = S.raidEssentials, frames = not backToUnitFrames,
        staged = previewSession ~= nil and previewSession.factory ~= nil })
    Pages.Status(f, f.frameNotice or not f.quick and InstallPlan() or "", f.frameNotice ~= false)
end

local function PaintColors(f, profile)
    local source = f.layoutPreview.source
    local own = S.keepFrames and Suite.HostBridge.CurrentFramePreview() or FramePreview(S.selected)
    local frames = source and source.frames or Colors.Preview(own)
    f.dockTitle:SetText("")
    local title, text = Colors.Paint(f.layoutPreview, frames, own, S.keepFrames)
    Modules.PaintQuick(f, frames, profile, Choices())
    Pages.Dock(f, title, text)
    return Text(f.quick and "Colors and modules" or "Health bar colors"), Text("Unit frames and group frames can look different.")
end

local function PaintSkin(f)
    Pages.Dock(f, Skins.Paint(f, { skin = S.skin, layout = S.selected, look = Look(S.selected) }))
    -- The quick setup has no review: its last step says what the button does.
    if f.quick then Pages.Status(f, InstallPlan()) end
    return Text("Window style"), Text("Character, bags, merchant, map and the windows of your addons.")
end

local function PaintModules(f, profile)
    Modules.Paint(f, profile, Choices())
    return Text("Modules"), Text("Keep the preset's choice or change single modules.")
end

local function PaintScale(f)
    Pages.Dock(f, Pages.PaintScale(f, S, S.useScale and S.scalePreset == "pixel" and S.scale or PixelPerfectScale(1)))
    return Text("UI scale"), Text("Makes the whole interface larger or smaller.")
end

local function PaintReview(f, profile)
    local name, created = InstallTarget(true)
    local source = S.keepFrames and Text("With your current MSUF frames") or S.defaultFrames and "MSUF Default"
    local preset = Pages.PresetText(S.selected, Look(S.selected))
    local rows = { { Text("Preset"), source and preset .. "\n" .. source or preset, PRESET },
        { Text("Health bar colors"), backToUnitFrames and Text("Kept from MSUF setup")
            or Text("Unit frames") .. ": " .. Colors.Label("unit", S.keepFrames) .. "\n"
                .. Text("Group frames") .. ": " .. Colors.Label("group", S.keepFrames), not backToUnitFrames and COLORS_STEP or nil } }
    rows[#rows + 1] = { Text("Window style"), Skins.Label(S.skin), SKIN_STEP }
    if not Suite.Client.isForever then
        local on = not profile or Modules.Enabled(profile, "cooldownManager", Choices()) ~= false
        rows[#rows + 1] = { Text("Cooldowns"), Text(not on and "Off" or S.raidEssentials and "MSUF cooldowns for your spec"
            or "Blizzard cooldowns"), on and PRESET or MODULES_STEP }
    end
    rows[#rows + 1] = { Text("Modules"), ModuleSummary(f, profile), MODULES_STEP }
    rows[#rows + 1] = { Text("UI scale"), Pages.ScaleText(S), SCALE_STEP }
    Pages.PaintReview(f, rows, { name = name, created = created, previous = FrameProfileName() })
    Pages.Dock(f, Text("Ready to install"), InstallPlan())
    return Text("Review"), Text("Check your choices. Click a row to change it.")
end

local function PaintComplete(f)
    return Pages.PaintDone(f, FrameProfileName(), switchedFrom
        and Text('Your previous profile "%s" is kept. Switch back on the Profiles page.'):format(switchedFrom)
        or restorePointKept and Text('To undo, restore "Before Suite setup" on the Profiles page.') or "")
end

local function NewProfilePlan(name)
    return Text('Creates the profile "%s" and switches to it. "%s" stays as it is.'):format(name, FrameProfileName())
end

local PAINTERS = { [PRESET] = PaintPreset, [COLORS_STEP] = PaintColors, [SKIN_STEP] = PaintSkin, [MODULES_STEP] = PaintModules,
    [SCALE_STEP] = PaintScale, [REVIEW_STEP] = PaintReview, [COMPLETE] = PaintComplete }

-- The screen changes the proposed scale, never the active profile or the player's choice of preset.
function Installer.ScreenChanged(f)
    if f.setupApplying == true or S.page == COMPLETE then return end
    local previous = S.scale
    if S.page ~= START then UpdatePixelScale() end
    local panel = f.layoutPreview
    if panel:IsShown() and panel.source and not panel.loading then
        if S.page ~= START then
            local options = panel.source.options
            options.scale = LayoutScale()
            options.useScale = options.scale ~= nil
        end
        if not Suite.InstallerPreview.Resize(panel) and previous == S.scale then return end
    end
    if S.page == SCALE_STEP then PaintScale(f) end
    if previous == S.scale then return end
    Pages.UpdateScaleText(f, S, StepIndex(SCALE_STEP), SCALE_STEP, S.page == REVIEW_STEP)
end

function Installer.Refresh()
    if Suite.InCombat() then
        if frame and frame:IsShown() then frame:Hide() end
        return
    end
    local f, page = Build(), S.page
    for index, holder in ipairs(f.pages) do holder:SetShown(index == page) end
    if page ~= COLORS_STEP then Colors.Leave(f.layoutPreview) end
    Pages.Status(f)
    local title, text, preview = Start.Paint(f, page == START, previewSession, NewProfilePlan)
    if page ~= START or not preview then
        preview = page > START and page < COMPLETE
        if preview then UpdatePixelScale() end
        Suite.InstallerPreview.Show(f, preview, S.selected)
    end
    local profile = page > START and page < COMPLETE and ReadProfile(f) or nil
    if page ~= START then title, text = PAINTERS[page](f, profile) end
    f.rail:SetShown(page ~= PRESET)
    f.chrome:SetShown(page ~= PRESET and preview)
    f.night:SetShown(not preview)
    f.title:SetText(title or "")
    f.body:SetText(text or "")
    PaintHeader(f, profile)
    PaintButtons(f)
    local view = page == START and f.startView or page
    if view ~= f.shownView then
        f.shownView = view
        A.PageTurned()
    end
end

-- A new setup: nothing is chosen yet. -> false when the frames of the preset are missing
local function Begin(onBack, preserveFrames, presetKey, preview)
    backToUnitFrames = type(onBack) == "function" and onBack or nil
    S.selected = Picker.Find(presetKey) or Picker.DefaultLayout
    S.keepFrames = backToUnitFrames ~= nil or preserveFrames == true
    previewSession, S.defaultFrames, factoryFrames = preview, false, nil
    if preview and not FrameSource(presetKey) then
        previewSession = nil
        return false
    end
    Colors.Reset(preview)
    local active = DB.GetProfile(DB.GetActiveProfileName())
    local current = active and active.suite and active.suite.modules
        and active.suite.modules.cooldownManager
    S.useScale, S.scale, S.scalePreset, S.fullScale, S.origin, S.planned = false, 1, "custom", false, nil, nil
    S.raidEssentials = not (current and current.raidEssentials == false)
    S.looks, S.skin = {}, nil
    S.overrides, S.otherOverrides = {}, {}
    -- The first page asks for the way; a caller that already answered it starts with the presets.
    S.page = (backToUnitFrames or preview and not preview.modeLabels) and PRESET or START
    local window = Build()
    window.quick = preview and preview.quick == true or false
    window.frameNotice = preview and preview.frameNotice or false
    Modules.FindBlocked(window)
    Start.Reset(window)
    window.moduleTab, window.moduleFocus, window.layoutPreview.selectedModule = "modules", false, false
    window.moduleFilter:SetText("")
    window.moduleFilterText = ""
    Modules.Layout(window)
    window.moduleScroll:SetVerticalScroll(0)
    return true
end

-- presetKey: the preset picked in MSUF's first-run card (Picker.Find); nil or unknown keeps the default.
function Installer.Open(onBack, preserveFrames, presetKey, preview)
    if Suite.InCombat() then return false, "combat" end
    if paused ~= nil and paused == preview then previewSession = preview
    elseif not Begin(onBack, preserveFrames, presetKey, preview) then return false, "Factory frame profile unavailable" end
    paused = nil
    local window = frame
    A.Fit(window)
    if not backToUnitFrames then Suite.HostBridge.CloseHostMenu() end
    -- The preview reads and draws only in a shown window.
    local opened = not window:IsShown()
    window:Show()
    Installer.Refresh()
    if opened then NotifyInstaller("MSUFSuite.Installer.Opened") end
    Suite.HostBridge.PlaySetupSound()
    Suite.Client.ResumeControllerWindow(window)
    Suite.Client.RaiseControllerCursor()
    return true
end

-- Automatic setup and Core's preset preview retain configured frames.
-- A manual launch uses Open() so the selected preset creates a new profile.
function Installer.OpenKeepingFramesInUse(presetKey)
    return Installer.Open(nil, not Suite.HostBridge.HasFreshFrameSetup(), presetKey)
end

function Installer.IsEditorPending()
    return Picker.IsEditorPending()
end

function Installer.ReserveFirstRun()
    return Picker.ReserveFirstRun()
end

function Installer.MaybeShow(reason)
    return Picker.MaybeShow(reason)
end

_G.SLASH_MSUFSUITEINSTALL1 = "/msufsuite"
_G.SlashCmdList.MSUFSUITEINSTALL = function(message)
    message = type(message) == "string" and message:match("^%s*(.-)%s*$"):lower() or ""
    if message ~= "" and message ~= "install" then return Suite.Menu.PrintHelp() end
    local _, reason = Installer.Open()
    if reason == "combat" then Suite.Print(Text("Not available in combat.")) end
end
