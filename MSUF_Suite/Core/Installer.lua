local _, Suite = ...
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region) return region end
local Installer = {}
Suite.Installer = Installer
local DB = Suite.Database
local Appearance = Suite.InstallerAppearance
local Picker = Suite.InstallerProfiles
local selected = Picker.DefaultLayout
local chosenLook
local keepFrames = true
local useRaidEssentials = true
local useScale = false
local scale = 1
local scalePreset = "custom"
local page = 1
local frame, backToUnitFrames
-- The last page's undo hint: the profile the install switched away from, else whether a restore point was kept.
local switchedFrom, restorePointKept
local moduleOverrides = {}
for _, entry in ipairs(Picker.Layouts) do moduleOverrides[entry[1]] = {} end
local COLORS_STEP, MODULES_STEP, SCALE_STEP, REVIEW_STEP, COMPLETE = 3, 4, 5, 6, 7
-- Above MSUF menu popups (DIALOG level 400); see CreateWindow.
local INSTALLER_FRAME_LEVEL = 500

function Installer.IsFirstRunPending()
    local status, guid = DB.GetCharacterInstallationStatus()
    return Suite.RootDB ~= nil and status ~= "complete" and status ~= "skipped"
        and not (guid and Suite.SuiteProfiles.NewCharacterDefault())
end

function Installer.IsOpen()
    return frame ~= nil and frame:IsShown() or false
end

local function NotifyInstallerFinished()
    local registry = EventRegistry
    if registry then registry:TriggerEvent("MSUFSuite.Installer.Finished") end
end

-- Installer texts follow the Suite localization: English source strings
-- looked up in MSUF's locale table, which MSUF_Suite/Locales fills for
-- every supported language (MSUF's own wording wins where it has one).
local function Text(english, plainSeparators)
    return Suite.Text(english, plainSeparators)
end

local function OnOff(on)
    return Text(on and "On" or "Off")
end

-- Refusal reasons arrive as English text and are translated where shown.
local function ReasonText(reason)
    return Suite.StatusText(tostring(reason), Text)
end

local function FrameProfileName()
    return type(Suite.HostBridge.ActiveFrameProfileName()) == "string" and Suite.HostBridge.ActiveFrameProfileName() ~= ""
        and Suite.HostBridge.ActiveFrameProfileName() or DB.GetActiveProfileName()
end

local function AppliedLook()
    return Picker.HasPaletteChoice(selected) and chosenLook or nil
end

local function SkinPreset()
    return Suite.Presets.Layout(selected, "Skin")
end

-- Decoding a factory string is costly, so each one is decoded once. The
-- cached profile stays pristine: previews read it and installs copy it.
local decodedFactories = {}
local function FactoryProfile(layout, authored)
    layout = layout or selected
    local look = Picker.HasPaletteChoice(layout) and not authored and chosenLook or nil
    local compact = Suite.Presets.Layout(layout, "Module")
    if type(compact) ~= "string" then return nil, "Suite factory profile unavailable" end
    local cacheKey = layout .. (look or "authored") .. compact
    local profile = decodedFactories[cacheKey]
    if profile then return profile end
    local reason
    profile, reason = Suite.ProfileIO.PrepareProfile(compact, false)
    if not profile then return nil, reason end
    profile = Suite.Presets.SetupProfile(profile, layout)
    if look then Suite.Suite.StyleProfile(profile, look, true) end
    decodedFactories[cacheKey] = profile
    return profile
end

-- A module choice overrides the factory value. Absent modules have no value.
local function ModuleEnabled(profile, id)
    local config = profile.suite.modules[id]
    if not config then return nil end
    local override = moduleOverrides[selected][id]
    if override ~= nil then return override == true end
    return config.enabled == true
end

local function PreparedProfile()
    local factory, reason = FactoryProfile()
    if not factory then return false, reason end
    local profile = Suite.CopyValue(factory)
    local modules = profile.suite.modules
    local cooldowns = modules.cooldownManager
    if cooldowns and not Suite.Client.isForever then
        cooldowns.raidEssentials = useRaidEssentials
        if keepFrames or Suite.InstallerLayout.IsCompact(selected) or selected == "wayfarer" or selected == "modernDark"
            or selected == "nexus" or selected == "yulu" or selected == "glow" or selected == "cinematic" then
            local active = DB.GetProfile(DB.GetActiveProfileName())
            local old = active and active.suite and active.suite.modules and active.suite.modules.cooldownManager
            if old and type(old.listsData) == "string" then cooldowns.listsData = old.listsData end
            if old and type(old.spellsData) == "string" then cooldowns.spellsData = old.spellsData end
        end
    end
    local preset = { layout = selected, look = AppliedLook(), overrides = moduleOverrides[selected] }
    local view = Suite.InstallerPreviewModel.Viewport({ useScale = useScale, scale = scale })
    preset.width, preset.height = view.width, view.height
    profile.suite.resetPreset = preset
    Suite.Presets.ApplyLayout(modules, preset)
    return profile
end

-- preview (page text): an unloaded Skin addon is not loaded just to read its profile names.
local function NextFactoryName(base, preview)
    local name, index = base, 2
    local skin = not preview or Suite.Client.IsAddOnLoaded("MSUF_Suite_Skin")
    while DB.HasProfile(name) or Suite.HostBridge.FrameProfile(name) or skin and Suite.SuiteProfiles.SkinProfileExists(name) do
        name = base .. " " .. index
        index = index + 1
    end
    return name
end

-- The profile Install writes and whether it is a new one (Profiles.lua: keeping the frames without colors
-- replaces the Suite settings of the active MSUF profile; every other choice creates a profile).
local function InstallTarget(preview)
    if not keepFrames then return NextFactoryName(Picker.LayoutName(selected), preview), true end
    if Suite.InstallerFrameColors.Choices() then return NextFactoryName("MSUF Suite Setup", preview), true end
    return FrameProfileName(), false
end

-- What Install does with the current choice; Profiles.lua keeps the restore point only through the workbench.
local function InstallPlan()
    local name, created = InstallTarget(true)
    if created then
        return Text('Install creates the profile "%s" and switches to it. "%s" stays as it is.'):format(name, DB.GetActiveProfileName())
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
    return Suite.SuiteProfiles.InstallFactory(target,
        Suite.HostBridge.LayoutFrameCompact(Picker.FrameLayout(selected),
            profile.suite.resetPreset), profile,
        Suite.Client.AddOnEnabled("MSUF_Suite_Skin") and SkinPreset() or nil,
        AppliedLook(), finish, { screenHeight = false, preserveSkinLayout = true,
            frameColors = frameColors })
end

local function PixelPerfectScale(fallback)
    local pixel = type(Suite.HostBridge.Profiles.GetPixelPerfectScale) == "function"
        and Suite.HostBridge.Profiles.GetPixelPerfectScale()
    return tonumber(pixel) or fallback
end

-- The scale the installer applies, decided once before anything commits:
-- MSUF's own frame scale back to 1 and, when chosen, the global UI scale
-- (the pixel preset takes the screen's current pixel-perfect scale).
local function ScaleSpec()
    if not useScale then return { msufScale = 1 } end
    if scalePreset == "pixel" then scale = PixelPerfectScale(scale) end
    return { msufScale = 1, global = { preset = scalePreset, scale = scale } }
end

-- Validate the scale before installation. FinishSetup runs with the new
-- profile active so the host can apply its tooltip choice and scale.
-- A refusal rolls back the transaction and frees the name for a retry.
function Installer.Apply()
    if Suite.InCombat() then return false, "Finish combat first." end
    local _, guid = DB.GetCharacterInstallationStatus()
    if type(Suite.RootDB) ~= "table" or not guid then return false, "Suite database unavailable" end
    local previousProfile = DB.GetActiveProfileName()
    local spec = (not backToUnitFrames or useScale) and ScaleSpec() or nil
    if spec then
        local ready, why = Suite.HostBridge.ScaleReady(spec)
        if not ready then return false, why end
    end
    local profile, reason = PreparedProfile()
    if not profile then return false, reason end
    local enableSkin = (selected == "blizzard" or selected == "preMidnight" or selected == "nexus"
        or selected == "yulu" or selected == "glow" or selected == "cinematic" or Suite.InstallerLayout.IsCompact(selected))
        and Suite.Client.AddOnEnabled("MSUF_Suite_Skin")
    if enableSkin then
        local loaded, skinReason = Suite.Skin.EnsureEngine()
        if not loaded then return false, skinReason end
    end
    local frameColors = Suite.InstallerFrameColors.Choices()
    local function FinishSetup()
        if not keepFrames and not Suite.Presets.ApplyFrameTooltips(profile, frameColors) then return false end
        if not spec then return true end
        return Suite.HostBridge.ApplyScale(spec)
    end
    local target, created = InstallTarget()
    local ok
    if keepFrames then
        ok, reason = ApplySuiteOnly(target, profile, FinishSetup, frameColors)
    else
        ok, reason = ApplyFullFactory(target, profile, FinishSetup, frameColors)
    end
    if not ok then return false, reason end
    switchedFrom, restorePointKept = created and previousProfile or nil, not created and Suite.HostBridge.ProfileWorkbench() ~= nil
    if enableSkin then Suite.Skin.SetEnabled(true) end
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
    NotifyInstallerFinished()
    return true
end

-- Reuse the existing profile transaction; no factory, scale or account
-- default is changed by this character's choice.
function Installer.UseExistingProfile(name)
    if Suite.InCombat() then return false, "Finish combat first." end
    local _, guid = DB.GetCharacterInstallationStatus()
    if not Suite.RootDB or not guid then return false, "Suite database unavailable" end
    local previousProfile = DB.GetActiveProfileName()
    local ok, reason = Suite.SuiteProfiles.Activate(name)
    if not ok then return false, reason end
    switchedFrom, restorePointKept = previousProfile ~= name and previousProfile or nil, false
    DB.SetCharacterInstallationStatus("complete", previousProfile)
    DB.SetCharacterInstallationStatus("complete")
    page = COMPLETE
    Installer.Refresh()
    Suite.HostBridge.PlaySetupSuccess()
    NotifyInstallerFinished()
    return true
end

local Style, Panel, Label, NavButton = Appearance.Style, Appearance.Panel, Appearance.Label, Appearance.Button

-- short: a welcome step card, title and detail packed into the height of a preset card.
local function InfoCard(parent, x, y, title, detail, short)
    local card = Panel(parent, x, y, 508, short and 38 or 56, false)
    card.title = Label(card, "GameFontNormal", 14, short and -3 or -10, 474, short and 15 or 18)
    card.title:SetText(title)
    card.detail = Label(card, "GameFontHighlightSmall", 14, short and -20 or -30, 474, short and 17 or 21)
    card.detail:SetText(detail)
    return card
end

local function ProfileCard(parent, x, y, callback, colors)
    local card = Panel(parent, x, y, 508, 64, true)
    card.title = Label(card, "GameFontNormal", 16, -8, 370, 20)
    card.detail = Label(card, "GameFontHighlightSmall", 16, -29, 360, 29)
    card.mark = Label(card, "GameFontNormalSmall", 388, -8, 105, 20)
    card.mark:SetJustifyH("RIGHT")
    for index, hex in ipairs(colors or {}) do
        local swatch = card:CreateTexture(nil, "ARTWORK")
        swatch:SetTexture("Interface\\Buttons\\WHITE8X8")
        swatch:SetSize(16, 16)
        swatch:SetPoint("TOPLEFT", card, "TOPLEFT", 388 + (index - 1) * 25, -36)
        local r, g, b = Suite.RGB(hex)
        swatch:SetVertexColor(r, g, b, 1)
    end
    card:SetScript("OnClick", callback)
    return card
end

local function ToggleModule(id)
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
    local window = PixelLayoutRegion(CreateFrame("Frame", "MSUFSuiteInstallFrame", _G.UIParent, "BackdropTemplate"))
    window:SetSize(580, 500)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    -- MSUF's menu shares DIALOG strata (window level 10, its popups 400), and
    -- the host may open the installer while the menu is up. Set once, before
    -- the children exist: a fixed level never ratchets.
    window:SetFrameLevel(INSTALLER_FRAME_LEVEL)
    Appearance.Window(window)
    Appearance.Movable(window)
    window:Hide()
    window:SetScript("OnHide", function()
        Suite.InstallerFrameColors.ClosePicker()
        window.existingProfilesOpen = false
        window.existingProfiles:Hide()
        if not Installer.IsFirstRunPending() then NotifyInstallerFinished() end
    end)
    Suite.Client.AttachControllerWindow(window)
    UISpecialFrames[#UISpecialFrames + 1] = "MSUFSuiteInstallFrame"
    return window
end

-- Brand, step counter, page text and progress segments.
local function BuildHeader(window)
    window.brand = Label(window, "GameFontNormalSmall", 36, -19, 310, 17)
    window.brand:SetText(Text("Suite Setup"))
    window.step = Label(window, "GameFontNormalSmall", 455, -19, 89, 17)
    window.step:SetJustifyH("RIGHT")
    window.title = Label(window, "GameFontNormalLarge", 36, -47, 508, 30)
    window.body = Label(window, "GameFontHighlight", 36, -108, 508, 57)
    window.progress = {}
    for i = 1, REVIEW_STEP do
        local segment = window:CreateTexture(nil, "ARTWORK")
        segment:SetTexture("Interface\\Buttons\\WHITE8X8")
        local width = (508 - (REVIEW_STEP - 1) * 7) / REVIEW_STEP
        segment:SetSize(width, 3)
        segment:SetPoint("TOPLEFT", window, "TOPLEFT", 36 + (i - 1) * (width + 7), -87)
        window.progress[i] = segment
    end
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

-- Welcome cards, profile choice with the keep-frames and cooldown switches.
local function BuildProfileSteps(window)
    window.intro = {}
    for index in ipairs(STEPS) do window.intro[index] = InfoCard(window, 36, 251 - (index - 1) * 42, "", "", true) end
    window.keepFrames = NavButton(window, 36, 362, 508, "", function()
        keepFrames = not keepFrames
        Installer.Refresh()
    end)
    window.keepFrames:SetHeight(24)
    window.keepFrames.caption:SetSize(500, 24)
    Suite.InstallerProfiles.BuildExisting(window, NavButton, function(name)
        local ok, reason = Installer.UseExistingProfile(name)
        if not ok then window.status:SetText("|cffff6666" .. ReasonText(reason) .. "|r") end
    end)
    Suite.InstallerProfiles.Build(window, Label, ProfileCard, NavButton, Style,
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

local function BuildScaleSlider(window, controls)
    local slider = PixelLayoutRegion(CreateFrame("Slider", "MSUFSuiteInstallScaleSlider", controls))
    slider:SetPoint("BOTTOMLEFT", controls, "BOTTOMLEFT", 18, 14)
    slider:SetSize(376, 24)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(MIN_SCALE, MAX_SCALE)
    slider:SetValueStep(0.01)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouse(true)
    window.scaleSlider = slider
    slider:SetValue(scale)
    Appearance.StyleSlider(slider, MIN_SCALE, MAX_SCALE, function(value)
        scale = math.floor(value * 100 + 0.5) / 100
        scalePreset = "custom"
        Installer.Refresh()
    end)
end

local function BuildScaleStep(window)
    window.scaleToggle = ProfileCard(window, 36, 260, function()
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
    BuildScaleSlider(window, controls)
    window.scaleLabel = Label(controls, "GameFontNormal", 418, -82, 72, 24)
    window.scaleLabel:SetJustifyH("RIGHT")
    window.scaleLabel:SetJustifyV("MIDDLE")
end

-- Pages 5 and 6: the review summary and the completion cards.
local function BuildResultCards(window)
    window.review = {
        InfoCard(window, 36, 278, "", ""),
        InfoCard(window, 36, 211, "", ""),
        InfoCard(window, 36, 144, "", ""),
        InfoCard(window, 36, 77, Text("Health bar colors"), ""),
    }
    window.done = {
        InfoCard(window, 36, 176, "", ""),
    }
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
    if page < REVIEW_STEP then
        if page == 2 then
            local profile, reason = FactoryProfile()
            if not profile then
                window.status:SetText("|cffff6666" .. ReasonText(reason) .. "|r")
                return
            end
        end
        page = page + 1
        if backToUnitFrames and page == COLORS_STEP then page = MODULES_STEP end
        Installer.Refresh()
        Suite.HostBridge.PlaySetupSuccess()
    elseif page == REVIEW_STEP then
        local ok, reason = Installer.Apply()
        if not ok then
            window.status:SetText("|cffff6666" .. (reason and ReasonText(reason) or Text("Installation failed")) .. "|r")
            return
        end
        page = COMPLETE
        Installer.Refresh()
        Suite.HostBridge.PlaySetupSuccess()
    else
        ReloadInstallation(window)
    end
end

local function BuildNavigation(window)
    window.status = Label(window, "GameFontHighlightSmall", 36, -403, 508, 17)
    window.back = NavButton(window, 36, 15, 104, Text("Back"), function()
        if page == 1 and backToUnitFrames then
            window:Hide()
            backToUnitFrames()
            return
        end
        page = math.max(1, page - 1)
        if backToUnitFrames and page == COLORS_STEP then page = 2 end
        Installer.Refresh()
    end)
    window.close = NavButton(window, 150, 15, 170, Text("Skip Suite Setup"), function()
        if page == COMPLETE then
            ReloadInstallation(window, true)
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
    frame = CreateWindow()
    BuildHeader(frame)
    BuildProfileSteps(frame)
    Suite.InstallerPreview.Build(frame, function()
        return FactoryProfile(), moduleOverrides[selected], { keepFrames = keepFrames, useScale = useScale,
            scale = scale, frameColorsStep = page == COLORS_STEP, layoutStep = page == 2,
            plan = page == COLORS_STEP and InstallPlan() or nil }
    end, function(layout) return Suite.HostBridge.FactoryFramePreview(Picker.FrameLayout(layout)) end, function(id)
        page = id == "frames" and COLORS_STEP or MODULES_STEP
        if id and id ~= "frames" then Suite.InstallerModules.Focus(frame, id) end
        Installer.Refresh()
    end)
    BuildScaleStep(frame)
    BuildResultCards(frame)
    BuildNavigation(frame)
    return frame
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
    f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 36, showCooldowns and -141 or scaling and -376 or -403)
    local total, shownStep = StepNumber(REVIEW_STEP), StepNumber(page)
    f.step:SetText(complete and Text("Done") or shownStep and ("%d / %d"):format(shownStep, total) or "")
    Appearance.Progress(f, complete and total or shownStep or 0, total)
    Suite.InstallerProfiles.ShowExisting(f, page == 1 and not backToUnitFrames)
    for index, card in ipairs(f.intro) do card:SetShown(page == 1 and not f.existingProfilesOpen and index <= total) end
    f.next:SetShown(not (page == 1 and f.existingProfilesOpen))
    Suite.InstallerProfiles.Show(f, page == 2, selected, chosenLook or "authored")
    Suite.InstallerPreview.Show(f, page >= 2 and page <= REVIEW_STEP, selected)
    f.cooldowns:SetShown(showCooldowns)
    Suite.InstallerModules.Show(f, page == MODULES_STEP)
    f.keepFrames:SetShown(page == 2 and not backToUnitFrames)
    f.scaleToggle:SetShown(scaling)
    f.scaleControls:SetShown(scaling and useScale)
    f.scaleHint:SetShown(scaling and not useScale and not backToUnitFrames)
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
            or "Preview your setup now. Install applies your choices, then reload the interface.")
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
    if Suite.Client.isForever and selected == Picker.DefaultLayout and not keepFrames then
        f.status:SetText(Text("Modern Raid UI uses MSUF Blizzard frames on Forever."))
    end
    f.cooldowns.title:SetText(Text("MSUF spec cooldown profiles"))
    f.cooldowns.detail:SetText(Text("Raid essentials, utility and buffs for your spec; off uses Blizzard's Cooldown Manager."))
    f.cooldowns.mark:SetText(OnOff(useRaidEssentials))
    Style(f.cooldowns, useRaidEssentials)
end

local function PaintFrameColors(f)
    SetPageText(f, "Health bar colors",
        "Choose health bar colors for unit frames and group frames, or keep Blizzard's own frames.")
end

local function PaintModules(f)
    SetPageText(f, "Choose Suite modules",
        "Choose which Suite modules the chosen preset enables.")
    local profile = PreviewProfile(f)
    local overrides = moduleOverrides[selected]
    for _, row in ipairs(f.moduleRows) do
        local enabled = profile ~= nil and ModuleEnabled(profile, row.id) == true
        Style(row, enabled)
        local tag = OnOff(enabled)
        row.state:SetText(overrides[row.id] ~= nil and ("* " .. tag) or tag)
    end
    if f.moduleReset then
        local dirty = next(overrides) ~= nil
        f.moduleReset:SetAlpha(dirty and 1 or 0.45)
        if f.moduleReset.SetEnabled then f.moduleReset:SetEnabled(dirty) end
    end
end

local function PaintScaling(f)
    SetPageText(f, "UI scale", "UI scaling stays off unless you turn it on.")
    f.scaleToggle.title:SetText(useScale and Text("UI scaling is on") or Text("UI scaling is off"))
    f.scaleToggle.detail:SetText(useScale and Text("Choose a preset below or fine-tune with the slider.")
        or Text(backToUnitFrames and "Scaling starts off and changes only if you enable it."
            or "Off keeps your current Blizzard UI scale; click to enable scaling."))
    f.scaleToggle.mark:SetText(OnOff(useScale))
    Style(f.scaleToggle, useScale)
    for index, preset in ipairs(SCALE_PRESETS) do
        Style(f.presets[index], scalePreset == "pixel" and index == 1 or scalePreset == "custom" and scale == preset[2])
    end
    f.scaleLabel:SetText(scalePreset == "pixel" and ("%.2f%%"):format(scale * 100)
        or ("%d%%"):format(scale * 100 + 0.5))
end

-- Counts the modules step 4 offers on this client.
local function ModuleSummary(profile)
    local enabled = 0
    for _, row in ipairs(frame.moduleRows) do
        if profile and ModuleEnabled(profile, row.id) then enabled = enabled + 1 end
    end
    local summary = Text("%d / %d enabled"):format(enabled, #frame.moduleRows)
    if not Suite.Client.isForever and profile and ModuleEnabled(profile, "cooldownManager") then
        summary = summary .. " - " .. (useRaidEssentials and Text("MSUF spec cooldowns") or Text("Blizzard cooldowns"))
    end
    return summary
end

local function PaintReview(f)
    f.title:SetText(Text("Review and install"))
    f.body:SetText(InstallPlan())
    local profile = PreviewProfile(f)
    f.review[1].title:SetText(Text("Preset"))
    f.review[1].detail:SetText(Text("%s · Style: %s · %s", true):format(
        Text(Picker.LayoutName(selected)),
        Suite.InstallerProfiles.LookLabel(chosenLook),
        keepFrames and Text("Current MSUF frames") or Text(Picker.LayoutName(Picker.FrameLayout(selected)))))
    f.review[2].title:SetText(Text("Modules"))
    f.review[2].detail:SetText(ModuleSummary(profile))
    f.review[3].title:SetText(Text("UI scaling"))
    f.review[3].detail:SetText(useScale and (scalePreset == "pixel"
        and Text("Pixel perfect · adapts to resolution", true)
        or ("%d%%"):format(scale * 100 + 0.5))
        or Text(backToUnitFrames and "Off" or "Off · Blizzard setting retained", true))
    local colors = Suite.InstallerFrameColors
    f.review[4].detail:SetText(backToUnitFrames and Text("Kept from MSUF setup")
        or Text("Unit frames (%s) · Group frames (%s)", true):format(colors.Label("unit"), colors.Label("group")))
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
    ShowPage(f)
    local paint = PAGE_PAINTERS[page] or PaintComplete
    paint(f)
end

-- presetKey: the preset picked in MSUF's first-run card (Picker.Find); nil or unknown keeps the default.
function Installer.Open(onBack, preserveFrames, presetKey)
    if Suite.InCombat() then return false, "combat" end
    backToUnitFrames = type(onBack) == "function" and onBack or nil
    selected = Picker.Find(presetKey) or Picker.DefaultLayout
    chosenLook, keepFrames = nil, backToUnitFrames ~= nil or preserveFrames == true
    Suite.InstallerFrameColors.Reset()
    local active = DB.GetProfile(DB.GetActiveProfileName())
    local current = active and active.suite and active.suite.modules
        and active.suite.modules.cooldownManager
    useScale, scale, scalePreset, page = false, 1, "custom", 1
    useRaidEssentials = not (current and current.raidEssentials == false)
    for _, entry in ipairs(Picker.Layouts) do moduleOverrides[entry[1]] = {} end
    Build().moduleTab = "modules"
    if frame.moduleFilter and frame.moduleFilter.SetText then frame.moduleFilter:SetText("") end
    frame.moduleFilterText = ""
    frame.existingProfilesOpen = false
    frame.moduleFocus, frame.moduleFocusPending, frame.layoutPreview.selectedModule = nil, nil, nil
    -- A reopened window still shows the last session's slider position.
    frame.scaleSlider:SetValue(scale)
    Installer.Refresh()
    frame.moduleScroll:SetVerticalScroll(0)
    if not backToUnitFrames then Suite.HostBridge.CloseHostMenu() end
    frame:Show()
    Suite.Client.ResumeControllerWindow(frame)
    Suite.Client.RaiseControllerCursor()
    return true
end

-- Automatic setup and Core's preset preview retain configured frames.
-- A manual launch uses Open() so the selected preset creates a new profile.
function Installer.OpenKeepingFramesInUse(presetKey)
    return Installer.Open(nil, not Suite.HostBridge.HasFreshFrameSetup(), presetKey)
end

-- At login, give a visible MSUF welcome/Quick Setup/import priority.
-- Unopened Options must not hold setup; the host still hands off with MaybeShow().
local function HostFirstRunPending()
    if Suite.Host.build ~= "Classic" then return false end
    return Suite.HostBridge.FirstRunVisible()
end

function Installer.MaybeShow(reason)
    if not IsLoggedIn() then return false end
    if frame and frame:IsShown() then return false end
    local pending = Suite.RootDB and Suite.RootDB.installerEditor
    if reason == "login" and type(pending) == "table" then
        if Suite.InCombat() then return false end
        local _, guid = DB.GetCharacterInstallationStatus()
        if guid and pending.guid == guid then
            Suite.RootDB.installerEditor = nil
            if pending.profile == DB.GetActiveProfileName() then return Suite.Menu.Open() end
        end
    end
    if Suite.SuiteProfiles.NewCharacterDefault() then
        DB.SetCharacterInstallationStatus("complete")
        return false
    end
    if not Installer.IsFirstRunPending() or (reason == "login" and HostFirstRunPending()) then return false end
    if reason == "login" then
        if Suite.Client.isForever and Suite.HostBridge.HasFreshFrameSetup() then return Installer.Open() end
        local opened = Suite.HostBridge.OpenUnitFrameSetup(true)
        if opened == true then return true end
        if opened == false then return Installer.Open(nil, true) end
    end
    return Installer.OpenKeepingFramesInUse()
end

_G.SLASH_MSUFSUITEINSTALL1 = "/msufsuite"
_G.SlashCmdList.MSUFSUITEINSTALL = function(message)
    message = type(message) == "string" and message:match("^%s*(.-)%s*$"):lower() or ""
    if message ~= "" and message ~= "install" then return Suite.Menu.PrintHelp() end
    local _, reason = Installer.Open()
    if reason == "combat" then Suite.Print(Text("Not available in combat.")) end
end
