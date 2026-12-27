local _, Suite = ...
local Installer = {}
Suite.Installer = Installer
local DB = Suite.Database
local Appearance = Suite.InstallerAppearance
local Picker = Suite.InstallerProfiles
local selected, chosenLook = Picker.DefaultLayout, nil
local keepFrames, useRaidEssentials = true, true
local useScale, scale, scalePreset = false, 1, "custom"
local page, previewOrigin = 1, nil
local frame, backToUnitFrames
-- Dashboard previews belong to the open window. No settings are written until Install.
local previewSession, defaultFrames, factoryFrames
local function FramePreview(layout)
    if defaultFrames then return factoryFrames end
    return Suite.HostBridge.FactoryFramePreview(layout)
end

local function FrameSource(source)
    if source == "default" and not factoryFrames then
        factoryFrames = previewSession.factory()
        if not factoryFrames then return false end
        Picker.UseSharedFont(factoryFrames)
    end
    keepFrames, defaultFrames = source == "current", source == "default"
    return true
end
-- The last page's undo hint: the profile the install switched away from, else whether a restore point was kept.
local switchedFrom, restorePointKept
local moduleOverrides = {}
for _, entry in ipairs(Picker.Layouts) do moduleOverrides[entry[1]] = {} end
local COLORS_STEP, MODULES_STEP, SCALE_STEP, REVIEW_STEP, COMPLETE = 3, 4, 5, 6, 7

function Installer.IsFirstRunPending()
    if Installer.deferred then return false end
    local status, guid = DB.GetCharacterInstallationStatus()
    return Suite.RootDB ~= nil and status ~= "complete" and status ~= "skipped"
        and not (guid and Suite.SuiteProfiles.NewCharacterDefault())
end

function Installer.IsOpen()
    return frame ~= nil and frame:IsShown() or false
end

local function NotifyInstaller(event)
    local registry = EventRegistry
    if registry then registry:TriggerEvent(event) end
end

local Text = Suite.Text

local function OnOff(on)
    return Text(on and "On" or "Off")
end

-- Refusal reasons arrive as English text and are translated where shown.
local function ReasonText(reason)
    return Suite.StatusText(tostring(reason), Text)
end

local function FrameProfileName()
    local name = Suite.HostBridge.ActiveFrameProfileName()
    return type(name) == "string" and name ~= "" and name or DB.GetActiveProfileName()
end

local function FrameSourceLabel()
    if keepFrames then return Text("Current MSUF frames") end
    if defaultFrames then return "MSUF Default" end
    return Text(Picker.LayoutName(selected))
end

local function AppliedLook()
    return Picker.HasPaletteChoice(selected) and chosenLook or nil
end

local function SkinPreset()
    return Suite.Presets.Layout(selected, "Skin")
end

-- Decode once per visible setup session. The source string is already
-- interned. Keep it as a reference instead of copying it into every key.
local decodedFactories = {}
local function FactoryProfile(layout, authored)
    layout = layout or selected
    local look = Picker.HasPaletteChoice(layout) and not authored and chosenLook or nil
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

local function ModuleEnabled(profile, id)
    return Suite.InstallerModules.Enabled(profile, id, moduleOverrides[selected])
end

local function LayoutScale()
    if useScale then return scale end
    -- Bundled frames release the outgoing overlay on activation, even in Quick Setup.
    if not keepFrames then return Suite.HostBridge.BlizzardScale() end
end

local function PreparedProfile()
    local factory, reason = FactoryProfile()
    if not factory then return false, reason end
    local profile = Suite.CopyValue(factory)
    local modules = profile.suite.modules
    Picker.PrepareCooldowns(modules.cooldownManager, selected, keepFrames, useRaidEssentials)
    local preset = { layout = selected, look = AppliedLook(), overrides = moduleOverrides[selected] }
    local target = LayoutScale()
    local view = Suite.InstallerPreviewModel.Viewport({ useScale = target ~= nil, scale = target })
    preset.width, preset.height = view.width, view.height
    profile.suite.resetPreset = preset
    Suite.Presets.ApplyLayout(modules, preset)
    return profile
end

-- The profile Install writes and whether it is a new one (Profiles.lua: keeping the frames without colors
-- replaces the Suite settings of the active MSUF profile; every other choice creates a profile).
local function InstallTarget(preview)
    if not keepFrames then return Picker.NextFactoryName(Picker.LayoutName(selected), preview), true end
    if Suite.InstallerFrameColors.Choices() then return Picker.NextFactoryName("MSUF Suite Setup", preview), true end
    return FrameProfileName(), false
end

-- What Install does with the current choice; Profiles.lua keeps the restore point only through the workbench.
local function InstallPlan()
    local name, created = InstallTarget(true)
    if created then
        return Text('Install creates the profile "%s" and switches to it. "%s" stays as it is.'):format(name, FrameProfileName())
    end
    return Text(Suite.HostBridge.ProfileWorkbench()
        and 'Install replaces the Suite settings of profile "%s" and keeps a restore point "Before Suite setup".'
        or 'Install replaces the Suite settings of profile "%s".'):format(name)
end

local function ApplySuiteOnly(target, profile, finish, frameColors)
    local options = { preserveSkinLayout = true, screenHeight = false, frameColors = frameColors,
        colorProfileName = frameColors and target or nil }
    return Suite.SuiteProfiles.InstallSuiteFactory(FrameProfileName(), profile, SkinPreset(), AppliedLook(), finish, options)
end

local function ApplyFullFactory(target, profile, finish, frameColors)
    local host, compact = Suite.HostBridge
    if defaultFrames then
        -- Keep the host format and the normal transactional import. The
        -- bundled envelope alone lacks Core's current fresh-profile overrides.
        compact = host.TransformFrameFactory(host.FactoryFrameCompact(Suite.Client.isForever), function()
            if frameColors then return Suite.InstallerFrameColors.Apply(factoryFrames, frameColors) end
            return factoryFrames
        end)
        frameColors = nil
    else
        compact = host.LayoutFrameCompact(selected, profile.suite.resetPreset)
    end
    return Suite.SuiteProfiles.InstallFactory(target, compact, profile,
        Suite.Client.AddOnEnabled("MSUF_Suite_Skin") and SkinPreset() or nil,
        AppliedLook(), finish, { screenHeight = false, preserveSkinLayout = true,
            frameColors = frameColors })
end

local function PixelPerfectScale(fallback)
    local pixel = type(Suite.HostBridge.Profiles.GetPixelPerfectScale) == "function"
        and Suite.HostBridge.Profiles.GetPixelPerfectScale()
    return tonumber(pixel) or fallback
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

-- Resolve pixel scale before fitting. FinishSetup preserves the kept profile's own frame scale.
local function ScaleSpec()
    if not useScale then return not keepFrames and { msufScale = 1 } or nil end
    if scalePreset == "pixel" then scale = PixelPerfectScale(scale) end
    return { msufScale = 1, global = { preset = scalePreset, scale = scale } }
end

-- Validate the scale before installation. FinishSetup runs with the new profile active: the host can apply
-- its tooltip choice and scale. A refusal rolls back the transaction and frees the name for a retry.
function Installer.Apply()
    if Suite.InCombat() then return false, "Finish combat first." end
    local _, guid = DB.GetCharacterInstallationStatus()
    if type(Suite.RootDB) ~= "table" or not guid then return false, "Suite database unavailable" end
    -- The Dashboard may be previewing from a Core profile that has no
    -- Suite settings yet. Keep the two owners separate for undo and receipts.
    local previousProfile, previousFrames = DB.GetActiveProfileName(), FrameProfileName()
    local spec = not (previewSession and previewSession.quick) and ScaleSpec() or nil
    if spec then
        local ready, why = Suite.HostBridge.ScaleReady(spec)
        if not ready then return false, why end
    end
    local profile, reason = PreparedProfile()
    if not profile then return false, reason end
    local enableSkin = (selected == "blizzard" or selected == "preMidnight" or selected == "nexus"
        or selected == "sha" or selected == "yulu" or selected == "glow" or selected == "cinematic" or Suite.InstallerLayout.IsCompact(selected))
        and Suite.Client.AddOnEnabled("MSUF_Suite_Skin")
    if enableSkin then
        local loaded, skinReason = Suite.Skin.EnsureEngine()
        if not loaded then return false, skinReason end
    end
    local frameColors = Suite.InstallerFrameColors.Choices()
    local function FinishSetup()
        if not keepFrames and not Suite.Presets.ApplyFrameTooltips(profile, frameColors) then return false end
        if not spec then return true end
        if keepFrames then spec.msufScale = Suite.HostBridge.SavedFrameScale() end
        return Suite.HostBridge.ApplyScale(spec)
    end
    local target, created = InstallTarget()
    local apply = keepFrames and ApplySuiteOnly or ApplyFullFactory
    local ok, reason = ChangeProfile(apply, target, profile, FinishSetup, frameColors)
    if not ok then return false, reason end
    switchedFrom, restorePointKept = created and previousFrames or nil, not created and Suite.HostBridge.ProfileWorkbench() ~= nil
    -- New profiles already have a fresh baseline unless Setup also enables the skin.
    local restartHistory = not created or enableSkin and Suite.RootDB.skinEnabled ~= true
    if enableSkin then Suite.Skin.SetEnabled(true) end
    if restartHistory then Suite.HostBridge.RestartHistory() end
    Suite.SuiteProfiles.EnsureNewCharacterProfile()
    Suite.RootDB.installation = {
        revision = 4, status = "complete", profile = keepFrames and "suite" or selected, resetPresetRecorded = true,
        layout = Suite.Client.isForever and "forever" or "retail",
        look = AppliedLook() or "authored", keepFrames = keepFrames,
        frameColors = frameColors,
        modernMeterMenuRevision = 2,
        modernPanelAnchorRevision = 1,
        resourceStackRevision = 1,
        nexusUnitTextRevision = selected == "nexus" and not keepFrames and 1 or nil,
        nexusTrackerRevision = selected == "nexus" and not keepFrames and 1 or nil,
        nexusRemindersRevision = selected == "nexus" and not keepFrames and 1 or nil,
        frameProfileName = FrameProfileName(),
        moduleOverrides = moduleOverrides[selected],
        raidEssentials = not Suite.Client.isForever and useRaidEssentials,
        uiScaleEnabled = useScale, uiScale = useScale and scale or nil,
        uiScalePreset = useScale and scalePreset or nil,
    }
    DB.SetCharacterInstallationStatus("complete", previousProfile)
    DB.SetCharacterInstallationStatus("complete")
    local session = previewSession
    previewSession, defaultFrames, factoryFrames = nil, false, nil
    if session and session.onInstall then session.onInstall() end
    NotifyInstaller("MSUFSuite.Installer.Finished")
    return true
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
    switchedFrom, restorePointKept = previousFrames ~= name and previousFrames or nil, false
    DB.SetCharacterInstallationStatus("complete", previousProfile)
    DB.SetCharacterInstallationStatus("complete")
    page = COMPLETE
    Installer.Refresh()
    Suite.HostBridge.PlaySetupSuccess()
    NotifyInstaller("MSUFSuite.Installer.Finished")
    return true
end

local Style, Panel, Label, NavButton = Appearance.Style, Appearance.Panel, Appearance.Label, Appearance.Button

local function ToggleModule(id)
    if frame.quick and frame.quickBlocked[id] then return end
    local profile = FactoryProfile()
    local enabled = profile and ModuleEnabled(profile, id)
    if enabled == nil then return end
    moduleOverrides[selected][id] = not enabled
    frame.moduleFocus = id
    frame.layoutPreview.selectedModule = id
    Installer.Refresh()
end

------------------------------------------------------------------ window
local function CreateWindow()
    local window = Appearance.CreateWindow()
    window.quickButtons = false
    window:SetScript("OnHide", function()
        if previewSession then Suite.InstallerFrameColors.Reset()
        else Suite.InstallerFrameColors.ClosePicker(true) end
        window.existingProfilesOpen = false
        window.existingProfiles:Hide()
        local session = previewSession
        previewSession, defaultFrames, factoryFrames = nil, false, nil
        -- Release before onBack, which can synchronously reopen the installer.
        decodedFactories, window.quickProfile = {}, nil
        Suite.InstallerPreview.Close(window)
        Suite.HostBridge.ReleaseFramePreviews()
        if session then
            local firstRun = session.quick or session.modeLabels ~= nil
            if firstRun then Installer.deferred = true end
            if session.onBack and (firstRun or not Suite.InCombat()) then session.onBack() end
        end
        if not Installer.IsFirstRunPending() and not window:IsShown() then NotifyInstaller("MSUFSuite.Installer.Finished") end
    end)
    Suite.Client.AttachControllerWindow(window)
    return window
end

local function ResetModuleOverrides()
    moduleOverrides[selected] = {}
    Installer.Refresh()
end

-- The steps after Welcome, pages 2 to REVIEW_STEP; the welcome cards name them with the counter's numbers.
local STEPS = {
    { "Preset", "Choose a Suite preset and its style where available." },
    { "Health bar colors", "Choose colors for unit frames and group frames." },
    { "Modules", "Keep the preset's modules or switch single modules on or off." },
    { "UI scale", "Scaling stays off unless you turn it on." },
    { "Review", "See what Install will change, then install." },
}

local function FrameChoice(window, left, width, text, source)
    return Appearance.FrameButton(window, left, width, text, function()
        if not previewSession then return end
        if not FrameSource(source) then
            window.status:SetText(ReasonText("Factory frame profile unavailable"))
            return
        end
        window.layoutPreview.showLayout = true
        Installer.Refresh()
    end)
end

-- Welcome cards, profile choice with the keep-frames and cooldown switches.
local function BuildProfileSteps(window)
    local function Mode(quick)
        if Suite.InCombat() or window.quick == quick then return end
        -- Quick skips explicit scaling. Preserve the full setup draft for Back.
        if quick then
            previewSession.fullScale, useScale = useScale, false
        else
            useScale = previewSession.fullScale == true
        end
        window.quick, previewSession.quick = quick, quick
        Installer.Refresh()
    end
    window.quickMode = Appearance.FrameButton(window, 36, 250, "", function() Mode(true) end)
    window.fullMode = Appearance.FrameButton(window, 294, 250, "", function() Mode(false) end)
    window.keepFrames = Appearance.FrameButton(window, 36, 508, "", function()
        keepFrames = not keepFrames
        Installer.Refresh()
    end)
    window.presetFrames = FrameChoice(window, 36, 159, Text("Same as preset"), "preset")
    window.currentFrames = FrameChoice(window, 201, 186, Text("Current MSUF frames"), "current")
    window.defaultFrames = FrameChoice(window, 393, 151, "MSUF Default", "default")
    Suite.InstallerProfiles.BuildExisting(window, NavButton, function(name)
        local ok, reason = Installer.UseExistingProfile(name)
        if not ok then window.status:SetText("|cffff6666" .. ReasonText(reason) .. "|r") end
    end)
    Suite.InstallerProfiles.Build(window, Label, Appearance.ProfileCard, NavButton, Style,
        function(layout)
            selected = layout
            if not Picker.HasPaletteChoice(layout) then chosenLook = nil end
            Installer.Refresh()
        end,
        function(look)
            chosenLook = Picker.HasPaletteChoice(selected) and look or nil
            Installer.Refresh()
        end, function(layout) return FactoryProfile(layout, true) end)
    local cooldowns = Panel(window, 36, 50, 508, 52, true)
    cooldowns.title = Label(cooldowns, "GameFontNormal", 14, -3, 360, 15)
    cooldowns.detail = Label(cooldowns, "GameFontHighlightSmall", 14, -20, 460, 30)
    cooldowns.mark = Label(cooldowns, "GameFontNormalSmall", 388, -3, 105, 18)
    cooldowns.mark:SetJustifyH("RIGHT")
    cooldowns:SetScript("OnClick", function()
        useRaidEssentials = not useRaidEssentials
        Installer.Refresh()
    end)
    window.cooldowns = cooldowns
    Suite.InstallerModules.Build(window, Panel, Label, NavButton, Style, ToggleModule, ResetModuleOverrides)
end

local MIN_SCALE, MAX_SCALE = 0.3, 1.15
local SCALE_PRESETS = {
    { "Pixel perfect" }, { "Small", 0.6 }, { "Medium", 0.7 }, { "Large", 0.8 },
}

local function BuildScaleStep(window)
    window.scaleToggle = Appearance.ProfileCard(window, 36, 260, function()
        useScale = not useScale
        Installer.Refresh()
    end)
    local controls = Panel(window, 36, 126, 508, 120)
    window.scaleControls = controls
    Label(controls, "GameFontHighlightSmall", 18, -10, 472, 18):SetText(Text("Presets"))
    window.scaleHint = Label(window, "GameFontHighlightSmall", 36, -264, 508, 44)
    window.scaleHint:SetText(Text("Off restores Blizzard scaling. This preview uses the current UI scale."))
    window.presets = {}
    for index, preset in ipairs(SCALE_PRESETS) do
        window.presets[index] = NavButton(controls, 18 + (index - 1) * 120, 57, 112,
            Text(preset[1]), function()
                local wanted = preset[2] or PixelPerfectScale(1)
                if not Suite.Finite(wanted) then wanted = 1 end
                window.scaleSlider:SetValue(math.max(MIN_SCALE, math.min(MAX_SCALE, wanted)))
                scale = wanted
                scalePreset = index == 1 and "pixel" or "custom"
                Installer.Refresh()
            end)
    end
    window.scaleSlider = Appearance.ScaleSlider(controls, MIN_SCALE, MAX_SCALE, scale, function(value)
        scale = math.floor(value * 100 + 0.5) / 100
        scalePreset = "custom"
        Installer.Refresh()
    end)
    window.scaleLabel = Label(controls, "GameFontNormal", 418, -82, 72, 24)
    window.scaleLabel:SetJustifyH("RIGHT")
    window.scaleLabel:SetJustifyV("MIDDLE")
end

-- openDashboard: MaybeShow("login") opens the Dashboard once after this reload (the saved key keeps its old name).
local function ReloadInstallation(window, openDashboard)
    if Suite.InCombat() then
        window.status:SetText(Text("Finish combat first."))
        return
    end
    local _, guid = DB.GetCharacterInstallationStatus()
    Suite.RootDB.installerEditor = openDashboard and guid and { guid = guid, profile = DB.GetActiveProfileName() } or nil
    ReloadUI()
end

local function OnContinue(window)
    if window.quick and page == MODULES_STEP then
        page, previewOrigin = COLORS_STEP, nil
        Installer.Refresh()
    elseif page < REVIEW_STEP and not (window.quick and page == COLORS_STEP) then
        if page == 2 then
            local profile, reason = FactoryProfile()
            if not profile then
                window.status:SetText("|cffff6666" .. ReasonText(reason) .. "|r")
                return
            end
        end
        previewOrigin = nil
        page = page + 1
        if backToUnitFrames and page == COLORS_STEP then page = MODULES_STEP end
        Installer.Refresh()
        Suite.HostBridge.PlaySetupSuccess()
    elseif page == REVIEW_STEP or window.quick then
        local ok, reason = Installer.Apply()
        if not ok then
            window.status:SetText("|cffff6666" .. (reason and ReasonText(reason) or Text("Installation failed")) .. "|r")
            return
        end
        page = COMPLETE
        if window.quick then
            window.quick = false
            window:Hide()
            ReloadInstallation(window)
            return
        end
        Installer.Refresh()
        Suite.HostBridge.PlaySetupSuccess()
    else
        ReloadInstallation(window)
    end
end

local function BuildNavigation(window)
    window.status = Label(window, "GameFontHighlightSmall", 36, -403, 508, 17)
    window.back = NavButton(window, 36, 15, 104, Text("Back"), function()
        if page == 2 and previewSession and previewSession.onImport then
            if Suite.InCombat() then return end
            local import = previewSession.onImport
            window:Hide()
            import()
            return
        end
        if page == 2 and previewSession then window:Hide() return end
        if page == 1 and backToUnitFrames then
            window:Hide()
            backToUnitFrames()
            return
        end
        page, previewOrigin = previewOrigin or math.max(1, page - 1), nil
        if backToUnitFrames and page == COLORS_STEP then page = 2 end
        Installer.Refresh()
    end)
    window.close = NavButton(window, 150, 15, 170, Text("Skip Suite Setup"), function()
        if page == COMPLETE then
            ReloadInstallation(window, true)
            return
        end
        if previewSession then
            local later = previewSession.onLater
            window:Hide()
            if later and not Suite.InCombat() then later() end
            return
        end
        if Suite.RootDB and Installer.IsFirstRunPending()
            and DB.SetCharacterInstallationStatus("skipped") then
            local installation = Suite.RootDB.installation
            if type(installation) ~= "table" or installation.status == "pending" then
                Suite.RootDB.installation = { revision = 2, status = "skipped" }
            end
        end
        window:Hide()
    end)
    window.next = NavButton(window, 362, 15, 182, Text("Continue"), function() OnContinue(window) end, true)
end

local function Build()
    if frame then return frame end
    local window = CreateWindow()
    window.setupPreview = Suite.HostBridge.SetupPreview() or false
    Appearance.BuildHeader(window, REVIEW_STEP, #STEPS)
    BuildProfileSteps(window)
    window.hoverPreset = function(layout)
        if page == 2 and window:IsShown() then Suite.InstallerPreview.Show(window, true, layout or selected) end
    end
    Suite.InstallerPreview.Build(window, function(layout)
        layout = layout or selected
        local choices = Suite.InstallerModules.PreviewChoices(window, moduleOverrides[layout])
        local target = LayoutScale()
        return FactoryProfile(layout), choices, { keepFrames = keepFrames, useScale = target ~= nil,
            look = Picker.HasPaletteChoice(layout) and chosenLook, useRaidEssentials = useRaidEssentials,
            scale = target, defaultFrames = defaultFrames, frameSourceLabel = layout ~= selected and Text(Picker.LayoutName(layout)) or FrameSourceLabel(),
            frameColorsStep = page == COLORS_STEP, layoutStep = page == 2, modulesStep = page == MODULES_STEP, reviewStep = page == REVIEW_STEP,
            plan = page == COLORS_STEP and InstallPlan() or nil }
    end, FramePreview, function(id)
        local target = id == "frames" and COLORS_STEP or MODULES_STEP
        -- MSUF's unit frame setup already chose the frames and their colors: this way in has no color step.
        if backToUnitFrames and target == COLORS_STEP then target = page end
        -- Back should retrace a preview shortcut, even when it skipped a step.
        if page ~= target then previewOrigin, page = page, target end
        if id and id ~= "frames" then Suite.InstallerModules.Focus(window, id) end
        Installer.Refresh()
    end)
    BuildScaleStep(window)
    Appearance.BuildResultCards(window)
    BuildNavigation(window)
    -- Kept only once complete: a build cut by an error or the script time limit is redone on the next open.
    UISpecialFrames[#UISpecialFrames + 1] = "MSUFSuiteInstallFrame"
    frame = window
    return window
end

------------------------------------------------------------------ pages
local function SetShownAll(list, shown)
    for _, item in ipairs(list) do item:SetShown(shown) end
end

-- The step number shown: none on Welcome and the last page; no color step after MSUF's unit frame setup.
local function StepNumber(p)
    if p == 1 or p == COMPLETE or backToUnitFrames and p == COLORS_STEP then return nil end
    return p - ((backToUnitFrames and p > COLORS_STEP) and 2 or 1)
end

-- Update progress, navigation and which controls occupy the shared window.
local function ShowPage(f)
    local complete, scaling = page == COMPLETE, page == SCALE_STEP
    f.body:SetHeight(page == 2 and 32 or 57)
    f.status:ClearAllPoints()
    -- Forever leaves the cooldown panel free for a two-line preset notice.
    local showCooldowns = page == 2 and not Suite.Client.isForever
    f.status:SetHeight(page == 2 and not showCooldowns and 40 or 17)
    -- The one line no control covers: above the buttons, or above the cards where the cooldown panel reaches down to them.
    f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 36, showCooldowns and -91 or page == 2 and -403 or -438)
    local total, shownStep = StepNumber(REVIEW_STEP), StepNumber(page)
    if f.quick then total, shownStep = 2, page == 2 and 1 or 2 end
    f.step:SetText(complete and Text("Done") or shownStep and ("%d / %d"):format(shownStep, total) or "")
    Appearance.Progress(f, complete and total or shownStep or 0, total)
    Suite.InstallerProfiles.ShowExisting(f, page == 1 and not backToUnitFrames)
    for index, card in ipairs(f.intro) do card:SetShown(page == 1 and not f.existingProfilesOpen and index <= total) end
    f.next:SetShown(not (page == 1 and f.existingProfilesOpen))
    Suite.InstallerProfiles.Show(f, page == 2, selected, chosenLook or "authored")
    Suite.InstallerPreview.Show(f, page >= 2 and page <= REVIEW_STEP, selected)
    f.cooldowns:SetShown(showCooldowns)
    Suite.InstallerModules.Show(f, page == MODULES_STEP)
    f.keepFrames:SetShown(page == 2 and not backToUnitFrames and not previewSession)
    local modes = page == 2 and previewSession and previewSession.modeLabels ~= nil or false
    f.quickMode:SetShown(modes)
    f.fullMode:SetShown(modes)
    if modes then
        local quick, full = previewSession.modeLabels()
        f.quickMode.caption:SetText(quick)
        f.fullMode.caption:SetText(full)
        Style(f.quickMode, f.quick)
        Style(f.fullMode, not f.quick)
    end
    local staged = page == 2 and previewSession ~= nil and not f.quick and not modes
    f.presetFrames:SetShown(staged)
    f.currentFrames:SetShown(staged)
    f.defaultFrames:SetShown(staged)
    f.scaleToggle:SetShown(scaling)
    f.scaleControls:SetShown(scaling and useScale)
    f.scaleHint:SetShown(scaling and not keepFrames and not f.layoutPreview.source.options.useScale)
    f.scaleSlider:SetShown(scaling and useScale)
    f.scaleLabel:SetShown(scaling and useScale)
    SetShownAll(f.presets, scaling and useScale)
    SetShownAll(f.review, page == REVIEW_STEP)
    SetShownAll(f.done, complete)
    f.back:SetShown((page > 1 or backToUnitFrames ~= nil) and not complete)
    f.close:ClearAllPoints()
    local closeWidth = complete and 240 or page == 1 and 170 or 200
    f.close:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", (complete or page == 1 and not backToUnitFrames) and 36 or 150, 15)
    f.close:SetWidth(closeWidth)
    f.close.caption:SetWidth(closeWidth - 8)
    f.close.caption:SetText(Text(complete and "Reload and open Dashboard" or page == 1 and "Skip Suite Setup"
        or "Close without installing"))
    f.next.caption:SetText(complete and Text("Reload UI") or page == REVIEW_STEP and Text("Install") or Text("Continue"))
    f.back.caption:SetText(Text(page == 2 and previewSession and previewSession.onImport and "Profile import" or "Back"))
    if f.quick then
        f.close.caption:SetText(Text("Later"))
        if page == COLORS_STEP then f.next.caption:SetText(Text("Apply and reload")) end
    end
    f.status:SetText("")
end

local function SetPageText(f, title, body)
    f.title:SetText(Text(title))
    f.body:SetText(Text(body))
end

-- The chosen factory profile for the preview pages, read-only (never
-- copied). A reason the install would refuse is shown in the status line.
local function PreviewProfile(f)
    local profile, reason = FactoryProfile()
    if reason then
        f.status:SetText("|cffff6666" .. ReasonText(reason) .. "|r")
        return nil
    end
    return profile
end

local function PaintWelcome(f)
    if f.existingProfilesOpen then
        SetPageText(f, "Profile", "Use a saved profile for this character instead of a preset.")
        return
    end
    SetPageText(f, "Welcome to MSUF Suite",
        backToUnitFrames and "Your MSUF frames stay as you set them up. Choose a Suite preset and the modules you want."
            or "Preview your setup now. Install applies your choices, then reloads the interface.")
    for index, step in ipairs(STEPS) do
        local number = StepNumber(index + 1)
        if number then
            f.intro[number].title:SetText(("%d. %s"):format(number, Text(step[1])))
            f.intro[number].detail:SetText(Text(step[2]))
        end
    end
end

local function PaintProfiles(f)
    SetPageText(f, "Choose a Suite preset", backToUnitFrames and "Preview a preset and choose its style." or "")
    f.keepFrames.caption:SetText(Text("Keep current MSUF frames: %s"):format(OnOff(keepFrames)))
    Style(f.keepFrames, keepFrames)
    if previewSession then
        Style(f.presetFrames, not keepFrames and not defaultFrames)
        Style(f.currentFrames, keepFrames)
        Style(f.defaultFrames, defaultFrames)
    end
    if f.frameNotice then
        if f.fullMode:IsShown() then f.layoutPreview.note:SetText(f.frameNotice)
        else f.body:SetText(f.frameNotice) end
    end
    f.cooldowns.title:SetText(Text("MSUF spec cooldown profiles"))
    f.cooldowns.detail:SetText(Text("Raid essentials, utility and buffs for your spec; off uses Blizzard's Cooldown Manager."))
    f.cooldowns.mark:SetText(OnOff(useRaidEssentials))
    Style(f.cooldowns, useRaidEssentials)
end

local function PaintFrameColors(f)
    local title = Text("Health bar colors")
    f.title:SetText(f.quick and title .. " & " .. Text("Modules") or title)
    f.body:SetText(Text("Choose health bar colors for unit frames and group frames, or keep Blizzard's own frames."))
end

local function PaintModules(f)
    SetPageText(f, "Choose Suite modules",
        "Choose which Suite modules the chosen preset enables.")
    Suite.InstallerModules.Paint(f, PreviewProfile(f), moduleOverrides[selected])
end

local function PaintScaling(f)
    SetPageText(f, "UI scale", "UI scaling stays off unless you turn it on.")
    f.scaleToggle.title:SetText(useScale and Text("UI scaling is on") or Text("UI scaling is off"))
    f.scaleToggle.detail:SetText(useScale and Text("Choose a preset below or fine-tune with the slider.")
        or Text(keepFrames and "Scaling starts off and changes only if you enable it."
            or "Off keeps your current Blizzard UI scale; click to enable scaling."))
    f.scaleToggle.mark:SetText(OnOff(useScale))
    Style(f.scaleToggle, useScale)
    for index, preset in ipairs(SCALE_PRESETS) do
        Style(f.presets[index], scalePreset == "pixel" and index == 1 or scalePreset == "custom" and scale == preset[2])
    end
    f.scaleLabel:SetText(scalePreset == "pixel" and ("%.2f%%"):format(scale * 100)
        or ("%d%%"):format(scale * 100 + 0.5))
end

local function PaintReview(f)
    f.title:SetText(Text("Review and install"))
    f.body:SetText(InstallPlan())
    local profile = PreviewProfile(f)
    local layoutName, sourceName = Text(Picker.LayoutName(selected)), FrameSourceLabel()
    local styleName = Suite.InstallerProfiles.LookLabel(chosenLook)
    f.review[1].title:SetText(Text("Preset"))
    f.review[1].detail:SetText(sourceName == layoutName
        and Text("%s · Style: %s", true):format(layoutName, styleName)
        or Text("%s · Style: %s · %s", true):format(layoutName, styleName, sourceName))
    local colors = Suite.InstallerFrameColors
    f.review[2].title:SetText(Text("Health bar colors"))
    f.review[2].detail:SetText(backToUnitFrames and Text("Kept from MSUF setup")
        or Text("Unit frames (%s) · Group frames (%s)", true):format(colors.Label("unit"), colors.Label("group")))
    f.review[3].title:SetText(Text("Modules"))
    f.review[3].detail:SetText(Suite.InstallerModules.Summary(f, profile, moduleOverrides[selected], useRaidEssentials))
    f.review[4].title:SetText(Text("UI scaling"))
    f.review[4].detail:SetText(useScale and (scalePreset == "pixel"
        and Text("Pixel perfect · adapts to resolution", true)
        or ("%d%%"):format(scale * 100 + 0.5))
        or Text(keepFrames and "Off" or "Off · Blizzard setting retained", true))
end

local function PaintComplete(f)
    SetPageText(f, "Suite Setup complete",
        "Reload the interface to finish. Start Suite Setup again from the Dashboard or with /msufsuite.")
    f.done[1].title:SetText(Text("Active profile: %s"):format(DB.GetActiveProfileName()))
    f.done[1].detail:SetText(switchedFrom
        and Text('Your previous profile "%s" is kept. Switch back on the Profiles page.'):format(switchedFrom)
        or restorePointKept and Text('To undo, restore "Before Suite setup" on the Profiles page.') or "")
end

local PAGE_PAINTERS = { PaintWelcome, PaintProfiles, PaintFrameColors, PaintModules, PaintScaling, PaintReview, PaintComplete }

function Installer.Refresh()
    local f = Build()
    Appearance.Refresh()
    Suite.InstallerModules.PrepareQuick(f, selected, moduleOverrides[selected], FactoryProfile)
    ShowPage(f)
    local paint = PAGE_PAINTERS[page] or PaintComplete
    paint(f)
    Suite.InstallerModules.PaintQuick(f, page == COLORS_STEP, ToggleModule, ModuleEnabled)
end

-- presetKey: the preset picked in MSUF's first-run card (Picker.Find); nil or unknown keeps the default.
function Installer.Open(onBack, preserveFrames, presetKey, preview)
    if Suite.InCombat() then return false, "combat" end
    backToUnitFrames = type(onBack) == "function" and onBack or nil
    selected = Picker.Find(presetKey) or Picker.DefaultLayout
    chosenLook, keepFrames = nil, backToUnitFrames ~= nil or preserveFrames == true
    previewSession, defaultFrames, factoryFrames = preview, false, nil
    if preview and not FrameSource(presetKey) then
        previewSession = nil
        return false, "Factory frame profile unavailable"
    end
    Suite.InstallerFrameColors.Reset(preview)
    local active = DB.GetProfile(DB.GetActiveProfileName())
    local current = active and active.suite and active.suite.modules
        and active.suite.modules.cooldownManager
    previewOrigin = nil
    useScale, scale, scalePreset, page = false, 1, "custom", preview and 2 or 1
    useRaidEssentials = not (current and current.raidEssentials == false)
    for _, entry in ipairs(Picker.Layouts) do moduleOverrides[entry[1]] = {} end
    Build().moduleTab = "modules"
    if frame.setupPreview and not preview and not backToUnitFrames then page = 2 end
    frame.quick = preview and preview.quick == true or false
    frame.quickLayout = false
    frame.frameNotice = frame.quick and preview.frameNotice or false
    -- The optional reference gallery never replaces an interactive scene on open.
    frame.layoutPreview.showLayout = preview ~= nil or frame.setupPreview ~= false
    if frame.moduleFilter then frame.moduleFilter:SetText("") end
    frame.moduleFilterText = ""
    frame.existingProfilesOpen = false
    frame.moduleFocus, frame.moduleFocusPending, frame.layoutPreview.selectedModule = nil, nil, nil
    -- A reopened window still shows the last session's slider position.
    frame.scaleSlider:SetValue(scale)
    Installer.Refresh()
    frame.moduleScroll:SetVerticalScroll(0)
    if not backToUnitFrames then Suite.HostBridge.CloseHostMenu() end
    if not frame:IsShown() then
        frame:Show()
        NotifyInstaller("MSUFSuite.Installer.Opened")
    end
    Suite.HostBridge.PlaySetupSound()
    Suite.Client.ResumeControllerWindow(frame)
    Suite.Client.RaiseControllerCursor()
    return true
end

-- Automatic setup and Core's preset preview retain configured frames.
-- A manual launch uses Open() so the selected preset creates a new profile.
function Installer.OpenKeepingFramesInUse(presetKey)
    return Installer.Open(nil, not Suite.HostBridge.HasFreshFrameSetup(), presetKey)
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
