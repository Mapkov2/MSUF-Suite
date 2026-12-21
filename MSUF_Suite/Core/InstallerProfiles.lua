local _, Suite = ...
-- Layout profiles and palette choices are independent. Default palettes keep
-- each author's settings; changing colors only restyles the staged copy.
local Picker = {}
Suite.InstallerProfiles = Picker
local Text = Suite.Text
local COLORS = {
    { "authored", "Same as preset" },
    { "midnight", "Midnight Blue" },
    { "midnightDark", "Midnight Dark" },
    { "foreverGlass", "MSUF Forever" },
    { "cleanModern", "Clean Modern" },
    { "classColor", "Class Style" },
}

Picker.DefaultLayout = "preMidnight"
Picker.Layouts = {
    { "preMidnight", "Modern Raid UI", "Dark minimal HUD, compact side panels and narrow action bars." },
    { "blizzard", "MSUF Blizzard", "Gold portraits, centered cooldowns and a familiar Blizzard layout." },
    { "modernDark", "Modern Dark", "Dark unit frames, class colors and square cooldown icons." },
    { "wayfarer", "Wayfarer", "Brass frames, three action rows and a quest tracker below the map." },
    { "nexus", "Nexus", "Central power bar, square portraits and two action rows." },
    { "centered", "Centered UI", "Health, power and actions in one compact stack." },
    { "deck", "Steam Deck", "Large frames, fading chat and a lower-right map." },
    { "glow", "Portrait Focused Glow", "Centered portraits, mirrored health bars and split action bars." },
    { "cinematic", "Cinematic", "Explore with a quiet HUD. Combat or a target brings your bars back." },
    { "yulu", "Yulu Style", "Round class portraits, split action bars and chat at the top left." },
}

function Picker.LayoutName(layout)
    for _, entry in ipairs(Picker.Layouts) do
        if entry[1] == layout then return entry[2] end
    end
    return Picker.Layouts[1][2]
end

-- The layout of a preset key from MSUF's first-run card: the key GetSetupFramePresets supplies, or the name an
-- older host passes. nil for anything else.
function Picker.Find(key)
    if key == "Pre-Midnight" then return Picker.DefaultLayout end
    for _, entry in ipairs(Picker.Layouts) do
        if key == entry[1] or key == entry[2] then return entry[1] end
    end
end

function Picker.HasPaletteChoice(layout)
    return layout == "modernDark"
end

-- Only edit private setup copies, before the installer's module choices.
local function SetupGroupTools(m, layout)
    local dark, raid = layout == "modernDark", layout == "preMidnight"
    local nexus, wayfarer = layout == "nexus", layout == "wayfarer"
    local reminders = m.buffReminders
    if reminders then
        reminders.enabled = true
        if dark or layout == "blizzard" then
            reminders.point, reminders.x, reminders.y = 3, 16, -8
            reminders.size, reminders.spacing, reminders.columns, reminders.countSize = 24, 3, 6, 11
            reminders.classBuff, reminders.classReminders, reminders.personalBuffWarningSeconds = true, true, 30
            reminders.groupBuff, reminders.onlyInRange, reminders.consumable_showWorld = true, true, false
            if Suite.Client.isForever then reminders.foreverWellFed, reminders.foreverWeaponImbues = true, true end
        end
        if raid or dark or nexus or wayfarer or layout == "glow" then
            reminders.readyCheckIssues, reminders.readyCheckSize = true, 14
        end
    end
    local battle = m.battleRes
    if Suite.Client.isForever then
        if battle then battle.enabled = false end
        return
    end
    if m.groupFinderExitReminder and (raid or nexus) then m.groupFinderExitReminder.enabled = true end
    if battle and (dark or nexus or wayfarer or layout == "blizzard" or layout == "centered") then
        battle.enabled, battle.visibility, battle.textOnly, battle.textFormat = true, 1, true, 2
        battle.width, battle.height, battle.scale, battle.fontSize = 86, 16, 100, 11
        battle.anchorTarget, battle.point, battle.x, battle.y = 2, 7, 12, 180
    end
end

function Picker.SetupUtilities(m, layout)
    if not Picker.Find(layout) then return end
    SetupGroupTools(m, layout)
    if m.bags then m.bags.showRecent, m.bags.showRecentGains, m.bags.desaturateJunk = true, true, true end
    if m.characterPanel then m.characterPanel.currencyCaps = true end
    if m.merchantQuestNeeds then m.merchantQuestNeeds.enabled = true end
    if m.keyAudit then m.keyAudit.enabled, m.keyAudit.onlyIssues = true, true end
    if m.dailyComfort then m.dailyComfort.rememberMapView = true end

    local dark, cinematic = layout == "modernDark", layout == "cinematic"
    if dark and m.damageMeter then m.damageMeter.inlineRecap = true end
    if (dark or layout == "preMidnight") and m.chat then m.chat.copyOnTimestamp = true end
    if layout == "wayfarer" and m.waypointLists then m.waypointLists.enabled = true end
    if layout == "glow" and m.lootRolls then m.lootRolls.highlightExtremeRolls = true end
    if cinematic and m.lootWindow then
        -- Filtered loot notices already provide the personal gain feed.
        local loot = m.lootWindow
        loot.enabled, loot.window, loot.feed = true, true, false
        loot.fadeIn, loot.fadeOut = .2, .35
    end
    local q = m.objectives
    if q and (dark or layout == "blizzard") then
        q.groupQuestsByHeader, q.questCurrentZoneFirst, q.groupReadyQuests = true, true, true
    elseif q and (layout == "deck" or cinematic or layout == "centered") then
        q.focusQuestInCombat = true
        q.collapseInCity = layout ~= "centered"
    end
    local t = m.tooltipDetails
    if t and (layout == "blizzard" or layout == "glow" or layout == "centered") then
        t.enabled, t.target, t.selfTarget, t.unitClassification = true, true, true, true
        t.inspectHovered, t.spec, t.itemLevel, t.guildRank, t.titles = false, false, false, false, false
        t.unitMount, t.unitMountOwned, t.ownedMount, t.mythicForces = false, false, false, false
    end
end

-- Keep the second row clear of the first boss even on short widescreen windows.
function Picker.DarkBossLeft(view)
    return math.min(506, view.width - 628)
end

function Picker.FitUtilities(m, view, layout)
    local battle, data = m.battleRes, m.dataTexts
    if layout == "nexus" and battle and data and data.bar1Y and data.bar1Height and not Suite.Client.isForever then
        -- The loot rolls use the chat header. Follow the scaled footer instead.
        battle.anchorTarget, battle.point = 1, 9
        battle.x, battle.y = data.bar1X, data.bar1Y + data.bar1Height + 4
    end
    local row, xp = m.buffReminders, m.xpBar
    -- Older previews may have no XP geometry. Reserve the strip even if
    -- reminders are unchecked so re-enabling them doesn't cover the loot.
    if layout ~= "modernDark" and layout ~= "blizzard" then return end
    if not row or row.point ~= 3 or not xp or not xp.width then return end
    local width = row.columns * (row.size + row.spacing) - row.spacing
    local edge = math.floor((view.width - xp.width) / 2)
    if layout == "modernDark" then
        local toast = m.lootToastFilter
        -- Reserve the whole personal loot stack plus six units on either side.
        local left = toast and toast.x and toast.scale and math.ceil((toast.x + 258) * toast.scale / 100) or 0
        edge = math.max(edge, left + width + 12)
        xp.width = math.min(xp.width, math.max(300, math.floor(view.width - 2 * edge)))
        if Suite.Presets.CompactDark(view) then edge = math.min(edge, Picker.DarkBossLeft(view)) end
    end
    row.x = edge - width - 6
end

local function ExistingRows(window, button, choose)
    local names = Suite.SuiteProfiles.Names()
    local height = math.max(177, #names * 36)
    window.existingProfileContent:SetHeight(height)
    for index, name in ipairs(names) do
        local row = window.existingProfileRows[index]
        if not row then
            row = button(window.existingProfileContent, 0, 0, 484, "", function(self)
                if window:IsShown() and window.existingProfilesOpen then choose(self.profileName) end
            end)
            window.existingProfileRows[index] = row
        end
        row.profileName = name
        row.caption:SetText(Text("Use profile: %s"):format(name))
        row:ClearAllPoints()
        row:SetPoint("BOTTOMLEFT", window.existingProfileContent, "BOTTOMLEFT", 0, height - index * 36 + 6)
        row:Show()
    end
    for index = #names + 1, #window.existingProfileRows do window.existingProfileRows[index]:Hide() end
    window.existingProfiles:SetVerticalScroll(0)
    return #names > 0
end

function Picker.BuildExisting(window, button, choose)
    window.existingProfileRows = {}
    local scroll = CreateFrame("ScrollFrame", nil, window, "ScrollFrameTemplate")
    scroll:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 36, 110)
    scroll:SetSize(484, 177)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(484, 177)
    scroll:SetScrollChild(content)
    scroll:Hide()
    window.existingProfiles, window.existingProfileContent = scroll, content
    window.existingProfileButton = button(window, 36, 300, 508, Text("Use an existing profile"), function()
        window.existingProfilesOpen = not window.existingProfilesOpen and ExistingRows(window, button, choose) or false
        Suite.Installer.Refresh()
        Suite.Client.ResumeControllerWindow(window)
    end)
end

function Picker.ShowExisting(window, shown)
    if not shown then window.existingProfilesOpen = false end
    window.existingProfileButton:SetShown(shown and #Suite.SuiteProfiles.Names() > 0)
    window.existingProfileButton.caption:SetText(window.existingProfilesOpen and Text("Back") or Text("Use an existing profile"))
    window.existingProfiles:SetShown(shown and window.existingProfilesOpen)
end

function Picker.LookLabel(look)
    for _, choice in ipairs(COLORS) do
        if choice[1] == look then return Text(choice[2]) end
    end
    return Text(COLORS[1][2])
end

-- Only a temporary module-sized palette is restyled. Previewing never
-- activates profiles, loads the meter runtime or writes the saved settings.
local function Colors(profile, look)
    local config = profile and profile.suite.modules.damageMeter
    if not config then return nil end
    local colors = { bgColor = config.bgColor, barColor = config.barColor,
        borderColor = config.borderColor, leftColor = config.leftColor, bgAlpha = config.bgAlpha }
    if look ~= "authored" then Suite.SuiteLooks.ApplyToConfig("damageMeter", colors, look) end
    return colors
end

local function Tint(region, hex, alpha)
    local r, g, b = Suite.RGB(hex)
    region:SetVertexColor(r, g, b, alpha or 1)
end

local function Sample(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(104, 17)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 279, -1)
    frame.edge = frame:CreateTexture(nil, "BACKGROUND")
    frame.edge:SetTexture("Interface\\Buttons\\WHITE8X8")
    frame.edge:SetAllPoints(frame)
    frame.background = frame:CreateTexture(nil, "ARTWORK")
    frame.background:SetTexture("Interface\\Buttons\\WHITE8X8")
    frame.background:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    frame.background:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.fill = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    frame.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    frame.fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    -- Keep the sample text on the background, clear of light class colors.
    frame.fill:SetSize(22, 15)
    frame.caption = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.caption:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -1)
    frame.caption:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.caption:SetText(Text("Preview"))
    return frame
end

local function PaintSample(frame, colors)
    frame:SetShown(colors ~= nil)
    if not colors then return end
    Tint(frame.edge, colors.borderColor)
    Tint(frame.background, colors.bgColor, colors.bgAlpha / 100)
    Tint(frame.fill, colors.barColor)
    frame.caption:SetTextColor(Suite.RGB(colors.leftColor))
end

local function Swatches(control)
    control.swatches = {}
    control:SetSize(80, 38)
    control.caption:ClearAllPoints()
    control.caption:SetPoint("CENTER", control, "CENTER", 0, 5)
    control.caption:SetSize(74, 24)
    for index = 1, 4 do
        local texture = control:CreateTexture(nil, "ARTWORK")
        texture:SetTexture("Interface\\Buttons\\WHITE8X8")
        texture:SetSize(15, 5)
        texture:SetPoint("BOTTOMLEFT", control, "BOTTOMLEFT", 8 + (index - 1) * 16, 4)
        control.swatches[index] = texture
    end
end

local function PaintPreviews(window, layout, look)
    local selectedProfile
    for _, card in ipairs(window.layoutCards) do
        local profile = window.previewProfile(card.layout)
        local palette = Picker.HasPaletteChoice(card.layout) and look or "authored"
        PaintSample(card.preview, Colors(profile, palette))
        if card.layout == layout then selectedProfile = profile end
    end
    if not Picker.HasPaletteChoice(layout) then return end
    local keys = { "bgColor", "borderColor", "barColor", "leftColor" }
    for _, control in ipairs(window.colors) do
        local colors = Colors(selectedProfile, control.look)
        for index, texture in ipairs(control.swatches) do
            texture:SetShown(colors ~= nil)
            if colors then Tint(texture, colors[keys[index]]) end
        end
    end
end

function Picker.Build(window, label, card, button, style, chooseLayout, chooseLook, previewProfile)
    local cards = {}
    for index, entry in ipairs(Picker.Layouts) do
        local layout, name, description = entry[1], entry[2], entry[3]
        local control = card(window, 36, 0, function() chooseLayout(layout) end)
        control.layout = layout
        control.title:SetText(layout == Picker.DefaultLayout and Text("%s (recommended)"):format(Text(name)) or Text(name))
        control.detail:SetText(Text(description))
        control:SetHeight(19)
        control.title:SetSize(256, 17)
        control.mark:SetPoint("TOPLEFT", control, "TOPLEFT", 388, -1)
        control.title:SetPoint("TOPLEFT", control, "TOPLEFT", 16, -1)
        control.detail:SetPoint("TOPLEFT", control, "TOPLEFT", 16, -20)
        control.detail:Hide()
        control:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(Text(name))
            GameTooltip:AddLine(Text(description), .82, .87, .92, true)
            GameTooltip:Show()
            if window.quick and window.hoverPreset then window.hoverPreset(layout) end
        end)
        control:SetScript("OnLeave", function()
            GameTooltip:Hide()
            if window.quick and window.hoverPreset then window.hoverPreset() end
        end)
        control.preview = Sample(control)
        cards[index], window[layout] = control, control
    end
    window.layoutCards, window.previewProfile = cards, previewProfile
    window.colorLabel = label(window, "GameFontNormalSmall", 36, -342, 508, 12)
    window.colorLabel:SetText(Text("Style"))
    window.colorFixedNote = label(window, "GameFontHighlightSmall", 36, -344, 508, 28, "muted")
    window.colorFixedNote:SetText(Text("This preset uses its own style."))
    window.colorFixedNote:Hide()
    window.colors, window.colorStyle = {}, style
    for index, choice in ipairs(COLORS) do
        local key = choice[1]
        local control = button(window, 36 + (index - 1) * 85, 104, 80, Text(choice[2]),
            function() chooseLook(key ~= "authored" and key or nil) end)
        control.look = key
        control.caption:SetSize(74, 28)
        control.caption:SetFontObject("GameFontHighlightSmall")
        control.caption:SetJustifyH("CENTER")
        control:SetScript("OnLeave", function(self) style(self, window.colorChoice == key) end)
        Swatches(control)
        window.colors[index] = control
    end
end

function Picker.Show(window, shown, layout, look)
    window.colorChoice = look
    for index, card in ipairs(window.layoutCards) do
        local selected = card.layout == layout
        card:ClearAllPoints()
        card:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 36, 343 - (index - 1) * 20)
        card:SetShown(shown)
        window.colorStyle(card, selected)
        card.mark:SetText(selected and Text("Selected") or "")
    end
    if shown then PaintPreviews(window, layout, look) end
    local palettes = shown and Picker.HasPaletteChoice(layout)
    window.colorLabel:SetShown(palettes)
    if window.colorFixedNote then window.colorFixedNote:SetShown(shown and not palettes) end
    for _, control in ipairs(window.colors) do
        control:SetShown(palettes)
        window.colorStyle(control, control.look == look)
    end
end

-- preview (page text): an unloaded Skin addon is not loaded just to read its profile names.
function Picker.NextFactoryName(base, preview)
    local name, index = base, 2
    local skin = not preview or Suite.Client.IsAddOnLoaded("MSUF_Suite_Skin")
    while Suite.Database.HasProfile(name) or Suite.HostBridge.FrameProfile(name) or skin and Suite.SuiteProfiles.SkinProfileExists(name) do
        name = base .. " " .. index
        index = index + 1
    end
    return name
end

function Picker.PrepareCooldowns(cooldowns, selected, keepFrames, useRaidEssentials)
    if cooldowns and not Suite.Client.isForever then
        cooldowns.raidEssentials = useRaidEssentials
        if keepFrames or Suite.InstallerLayout.IsCompact(selected) or selected == "wayfarer" or selected == "modernDark"
            or selected == "nexus" or selected == "sha" or selected == "yulu" or selected == "glow" or selected == "cinematic" then
            local active = Suite.Database.GetProfile(Suite.Database.GetActiveProfileName())
            local old = active and active.suite and active.suite.modules and active.suite.modules.cooldownManager
            if old and type(old.listsData) == "string" then cooldowns.listsData = old.listsData end
            if old and type(old.spellsData) == "string" then cooldowns.spellsData = old.spellsData end
        end
    end
end

-- At login, give a visible MSUF welcome/Quick Setup/import priority.
-- Unopened Options must not hold setup; the host still hands off with MaybeShow().
local function HostFirstRunPending()
    if Suite.Host.build ~= "Classic" then return false end
    return Suite.HostBridge.FirstRunVisible()
end

function Picker.MaybeShow(reason)
    local Installer, DB = Suite.Installer, Suite.Database
    if not IsLoggedIn() then return false end
    if Installer.IsOpen() then return false end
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
        -- Only 8.0 can distinguish an unconfigured account from a twink or an upgrade.
        local offer = Suite.HostBridge.OpenUnitFrameSetup(true, function(session)
            if Installer.IsOpen() then return true end
            if not Installer.IsFirstRunPending() then return false end
            return Installer.Open(nil, false, Picker.DefaultLayout, session)
        end)
        if offer ~= nil then
            if not offer then Installer.deferred = true end
            return offer
        end
        if Suite.Client.isForever and Suite.HostBridge.HasFreshFrameSetup() then return Installer.Open() end
        local opened = Suite.HostBridge.OpenUnitFrameSetup(true)
        if opened == true then return true end
        if opened == false then return Installer.Open(nil, true) end
    end
    return Installer.OpenKeepingFramesInUse()
end
