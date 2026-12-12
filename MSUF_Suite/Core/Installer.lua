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

-- Refusal reasons arrive as English text and are translated where shown.
local function ReasonText(reason)
    return Suite.StatusText(tostring(reason), Text)
end

local function RetailCooldowns()
    return not Suite.Client.isForever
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
    if look then Suite.Suite.StyleProfile(profile, look, true) end
    decodedFactories[cacheKey] = profile
    return profile
end

-- Whether a module starts enabled in the chosen profile: the choice made on
-- the modules page, else the factory value. nil for a module the factory
-- does not carry.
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
    if cooldowns and RetailCooldowns() then
        cooldowns.raidEssentials = useRaidEssentials
        if keepFrames or selected == "wayfarer" or selected == "modernDark" then
            local active = DB.GetProfile(DB.GetActiveProfileName())
            local old = active and active.suite and active.suite.modules and active.suite.modules.cooldownManager
            if old and type(old.listsData) == "string" then cooldowns.listsData = old.listsData end
            if old and type(old.spellsData) == "string" then cooldowns.spellsData = old.spellsData end
        end
    end
    for id, enabled in pairs(moduleOverrides[selected]) do
        local config = modules[id]
        if config then config.enabled = enabled == true end
    end
    return profile
end

local function NextFactoryName(base)
    local name = base
    local index = 2
    while DB.HasProfile(name) or Suite.HostBridge.FrameProfile(name) or Suite.SuiteProfiles.SkinProfileExists(name) do
        name = base .. " " .. index
        index = index + 1
    end
    return name
end

local function ApplySuiteOnly(profile, finish, frameColors)
    local options = { preserveSkinLayout = true, screenHeight = false, frameColors = frameColors }
    if frameColors then options.colorProfileName = NextFactoryName("MSUF Suite Setup") end
    return Suite.SuiteProfiles.InstallSuiteFactory(FrameProfileName(), profile, SkinPreset(), AppliedLook(), finish, options)
end

local function ApplyFullFactory(profile, finish)
    return Suite.SuiteProfiles.InstallFactory(NextFactoryName(Picker.LayoutName(selected)),
        Suite.HostBridge.LayoutFrameCompact(Picker.FrameLayout(selected)), profile,
        Suite.Client.AddOnEnabled("MSUF_Suite_Skin") and SkinPreset() or nil,
        AppliedLook(), finish, { screenHeight = false, preserveSkinLayout = true,
            frameColors = Suite.InstallerFrameColors.Choices() })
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

-- The profile install is the commit point. Every check that can refuse runs
-- before it (the scale through HostBridge.ScaleReady, the same answer on
-- both host paths, with MSUF's ranges). The scale goes to the installed
-- profile, so it is the transaction's last step (finish): should MSUF still
-- refuse it, the profile helpers roll the whole install back like any other
-- refusal. A failed attempt leaves the profile name available for a retry.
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
    local enableSkin = (selected == "blizzard" or selected == "preMidnight")
        and Suite.Client.AddOnEnabled("MSUF_Suite_Skin")
    if enableSkin then
        local loaded, skinReason = Suite.Skin.EnsureEngine()
        if not loaded then return false, skinReason end
    end
    local function ApplyScale()
        if not spec then return true end
        return Suite.HostBridge.ApplyScale(spec)
    end
    local frameColors = Suite.InstallerFrameColors.Choices()
    local ok
    if keepFrames then
        ok, reason = ApplySuiteOnly(profile, ApplyScale, frameColors)
    else
        ok, reason = ApplyFullFactory(profile, ApplyScale)
    end
    if not ok then return false, reason end
    if enableSkin then Suite.Skin.SetEnabled(true) end
    Suite.SuiteProfiles.EnsureNewCharacterProfile()
    Suite.RootDB.installation = {
        revision = 4, status = "complete", profile = keepFrames and "suite" or selected,
        layout = Suite.Client.isForever and "forever" or "retail",
        look = AppliedLook() or "authored", keepFrames = keepFrames,
        frameColors = frameColors,
        modernMeterMenuRevision = 2,
        modernPanelAnchorRevision = 1,
        resourceStackRevision = 1,
        frameProfileName = FrameProfileName(),
        moduleOverrides = moduleOverrides[selected],
        raidEssentials = RetailCooldowns() and useRaidEssentials,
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
    DB.SetCharacterInstallationStatus("complete", previousProfile)
    DB.SetCharacterInstallationStatus("complete")
    page = COMPLETE
    Installer.Refresh()
    Suite.HostBridge.PlaySetupSuccess()
    NotifyInstallerFinished()
    return true
end

local Style, Panel, Label, NavButton = Appearance.Style, Appearance.Panel, Appearance.Label, Appearance.Button

local function InfoCard(parent, x, y, title, detail)
    local card = Panel(parent, x, y, 508, 56, false)
    card.title = Label(card, "GameFontNormal", 14, -10, 474, 18)
    card.title:SetText(title)
    card.detail = Label(card, "GameFontHighlightSmall", 14, -30, 474, 21)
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
    if Suite.Client.isForever then UISpecialFrames[#UISpecialFrames + 1] = "MSUFSuiteInstallFrame" end
    return window
end

-- Brand, step counter, page text and progress segments.
local function BuildHeader(window)
    window.brand = Label(window, "GameFontNormalSmall", 36, -19, 310, 17)
    window.brand:SetText("MSUF SUITE  /  " .. Text("INSTALLATION"))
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

-- Welcome cards and profile choice with the cooldown switch.
local function BuildProfileSteps(window)
    window.intro = {
        InfoCard(window, 36, 231, Text("1. Layout and colors"),
            Text("Choose a Suite layout, palette, and optional health bar colors.")),
        InfoCard(window, 36, 157, Text("2. Modules"),
            Text("Keep the profile defaults or switch individual Suite modules on or off.")),
        InfoCard(window, 36, 83, Text("3. UI scale and review"),
            Text("Scaling starts off and changes only if you enable it.")),
    }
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
    window.keepFrames = NavButton(window, 36, 76, 508, "", function()
        keepFrames = not keepFrames
        Installer.Refresh()
    end)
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
        InfoCard(window, 36, 176, Text("Profile activated"), ""),
    }
end

local function ReloadInstallation(window, openEditor)
    if Suite.InCombat() then
        window.status:SetText(Text("Finish combat first."))
        return
    end
    local _, guid = DB.GetCharacterInstallationStatus()
    Suite.RootDB.installerEditor = openEditor and guid and { guid = guid, profile = DB.GetActiveProfileName() } or nil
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
    window.close = NavButton(window, 150, 15, 170, Text("Skip setup"), function()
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
            scale = scale, frameColorsStep = page == COLORS_STEP, layoutStep = page == 2 }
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

-- Update progress, navigation and which controls occupy the shared window.
local function ShowPage(f)
    local complete, scaling = page == COMPLETE, page == SCALE_STEP
    f.body:SetHeight(page == 2 and 32 or 57)
    f.status:ClearAllPoints()
    -- Step 2: the status line ends where the first layout card begins (its text stood 2 px on the card).
    f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 36, page == 2 and -141 or scaling and -376 or -403)
    local totalSteps = backToUnitFrames and (REVIEW_STEP - 1) or REVIEW_STEP
    local shownStep = backToUnitFrames and page > COLORS_STEP and (page - 1) or page
    f.brand:SetText(backToUnitFrames and ("MSUF SUITE  /  " .. Text("SUITE SETUP"))
        or "MSUF SUITE  /  " .. Text("INSTALLATION"))
    f.step:SetText(complete and Text("DONE") or ("%d / %d"):format(shownStep, totalSteps))
    Appearance.Progress(f, complete and totalSteps or shownStep, totalSteps)
    Suite.InstallerProfiles.ShowExisting(f, page == 1 and not backToUnitFrames)
    SetShownAll(f.intro, page == 1 and not f.existingProfilesOpen)
    f.next:SetShown(not (page == 1 and f.existingProfilesOpen))
    Suite.InstallerProfiles.Show(f, page == 2, selected, chosenLook or "authored")
    Suite.InstallerPreview.Show(f, page >= 2 and page <= REVIEW_STEP, selected)
    f.cooldowns:SetShown(page == 2 and RetailCooldowns())
    Suite.InstallerModules.Show(f, page == MODULES_STEP)
    f.keepFrames:SetShown(scaling and not backToUnitFrames)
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
    local closeWidth = complete and 240 or 170
    f.close:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", (complete or page == 1 and not backToUnitFrames) and 36 or 150, 15)
    f.close:SetWidth(closeWidth)
    f.close.caption:SetWidth(closeWidth - 8)
    f.close.caption:SetText(complete and Text("Reload and open editor") or Text("Skip setup"))
    f.next.caption:SetText(complete and Text("Reload UI") or page == REVIEW_STEP and Text("Install") or Text("Continue"))
    f.status:SetText("")
end

local function SetPageText(f, title, body)
    f.title:SetText(Text(title))
    f.body:SetText(Text(body))
end

-- The profile of the current choice; a failure is shown in the status line.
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
        SetPageText(f, "Profile", "Use a saved profile for this character without running the layout setup.")
        return
    end
    SetPageText(f, "Welcome to MSUF Suite",
        backToUnitFrames and "Keep your frame layout and choose the Suite modules and frame colors you want."
            or "Preview your setup now. Install applies your choices, then reload the interface.")
end

local function PaintProfiles(f)
    SetPageText(f, "Choose a Suite layout",
        Suite.Client.isForever and selected == Picker.DefaultLayout and not keepFrames
            and "Pre-Midnight uses MSUF Blizzard frames on Forever."
            or "Preview a layout and choose its Suite color palette.")
    f.cooldowns.title:SetText(Text("MSUF spec cooldown profiles"))
    f.cooldowns.detail:SetText(Text("Raid essentials, utility and buffs for your spec; off follows Blizzard's CDM."))
    f.cooldowns.mark:SetText(useRaidEssentials and Text("ON") or Text("OFF"))
    Style(f.cooldowns, useRaidEssentials)
end

local function PaintFrameColors(f)
    SetPageText(f, "Health bar colors",
        "Choose health bar colors for unit frames and group frames, or keep Blizzard's own frames.")
end

local function PaintModules(f)
    SetPageText(f, "Choose Suite modules",
        "Choose which Suite modules the chosen profile enables.")
    local profile = PreviewProfile(f)
    local overrides = moduleOverrides[selected]
    for _, row in ipairs(f.moduleRows) do
        local enabled = profile ~= nil and ModuleEnabled(profile, row.id) == true
        Style(row, enabled)
        local tag = enabled and Text("ON") or Text("OFF")
        row.state:SetText(overrides[row.id] ~= nil and ("* " .. tag) or tag)
    end
    if f.moduleReset then
        local dirty = next(overrides) ~= nil
        f.moduleReset:SetAlpha(dirty and 1 or 0.45)
        if f.moduleReset.SetEnabled then f.moduleReset:SetEnabled(dirty) end
    end
end

local function PaintScaling(f)
    f.keepFrames.caption:SetText(Text("Keep current MSUF frames: %s"):format(keepFrames and Text("ON") or Text("OFF")))
    Style(f.keepFrames, keepFrames)
    SetPageText(f, "Frames and UI scale",
        "UI scaling stays off unless you turn it on.")
    f.scaleToggle.title:SetText(useScale and Text("UI scaling is on") or Text("UI scaling is off"))
    f.scaleToggle.detail:SetText(useScale and Text("Choose a preset below or fine-tune with the slider.")
        or Text(backToUnitFrames and "Scaling starts off and changes only if you enable it."
            or "Off keeps your current Blizzard UI scale; click to enable scaling."))
    f.scaleToggle.mark:SetText(useScale and Text("ON") or Text("OFF"))
    Style(f.scaleToggle, useScale)
    for index, preset in ipairs(SCALE_PRESETS) do
        Style(f.presets[index], scalePreset == "pixel" and index == 1 or scalePreset == "custom" and scale == preset[2])
    end
    f.scaleLabel:SetText(scalePreset == "pixel" and ("%.2f%%"):format(scale * 100)
        or ("%d%%"):format(scale * 100 + 0.5))
end

local function ModuleSummary(profile)
    local enabled, total = 0, 0
    for _, id in ipairs(Suite.SuiteOrder) do
        total = total + 1
        if profile and ModuleEnabled(profile, id) then enabled = enabled + 1 end
    end
    local summary = Text("%d / %d enabled"):format(enabled, total)
    if RetailCooldowns() and profile and ModuleEnabled(profile, "cooldownManager") then
        summary = summary .. "  -  "
            .. (useRaidEssentials and Text("MSUF spec cooldowns") or Text("Blizzard cooldowns"))
    end
    return summary
end

local function PaintReview(f)
    SetPageText(f, "Review and install",
        "Install applies your choices together; you can still go back to any step.")
    local profile = PreviewProfile(f)
    f.review[1].title:SetText(Text("Profile"))
    f.review[1].detail:SetText(Text("%s · Colors: %s · %s", true):format(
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
    SetPageText(f, "Installation complete", "Reload the interface to finish applying your setup.")
    f.done[1].detail:SetText(DB.GetActiveProfileName())
end

local PAGE_PAINTERS = { PaintWelcome, PaintProfiles, PaintFrameColors, PaintModules, PaintScaling, PaintReview, PaintComplete }

function Installer.Refresh()
    local f = Build()
    Appearance.Refresh()
    ShowPage(f)
    local paint = PAGE_PAINTERS[page] or PaintComplete
    paint(f)
end

function Installer.Open(onBack, preserveFrames)
    if Suite.InCombat() then return false, "combat" end
    backToUnitFrames = type(onBack) == "function" and onBack or nil
    selected = Picker.DefaultLayout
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
            if pending.profile == DB.GetActiveProfileName() then return Suite.Menu.OpenFirstEditor() end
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
    return Installer.Open()
end

_G.SLASH_MSUFSUITEINSTALL1 = "/msufsuite"
_G.SlashCmdList.MSUFSUITEINSTALL = function(message)
    message = type(message) == "string" and message:match("^%s*(.-)%s*$"):lower() or ""
    if message == "" or message == "install" then
        local _, reason = Installer.Open()
        if reason == "combat" then Suite.Print(Text("Finish combat first.")) end
    else
        Suite.Print("/msufsuite install")
    end
end
