local root = assert(arg[1])
-- The Suite is set up afresh for every combination below: compile each of its files only once.
local compiled, compile = {}, loadfile
function loadfile(path)
    local chunk, reason = compiled[path], nil
    if not chunk then
        chunk, reason = compile(path)
        compiled[path] = chunk
    end
    return chunk, reason
end
local H = assert(loadfile(root .. "/tools/tests/suite_installer_harness.lua"))()
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end
local function Equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
local MODES = { "class", "dark", "unified", "gradient" }
local LAYOUTS = { "preMidnight", "blizzard", "modernDark" }
local GRADIENT = {
    healthGradientLowR = 1, healthGradientLowG = 0, healthGradientLowB = 0,
    healthGradientMidR = 1, healthGradientMidG = 1, healthGradientMidB = 0,
    healthGradientHighR = 0, healthGradientHighG = 1, healthGradientHighB = 0,
}
local function CheckAndRemoveGradient(config)
    for channel, value in pairs(GRADIENT) do
        assert(config[channel] == value, channel .. " did not receive its red/yellow/green stop")
        config[channel] = nil
    end
end
local UNIT_COLOR, GROUP_COLOR = "336699", "cc3366"
local authored = { general = { barMode = "dark", darkBarGray = .2,
    unifiedBarR = .1, unifiedBarG = .6, unifiedBarB = .9, font = "Expressway" },
    player = { healthColorMode = "DARK", width = 310, offsetX = -320 },
    target = { healthColorMode = "CLASS", width = 280 }, arena3 = { healthColorMode = "GRADIENT" },
    targettarget = { healthColorMode = "CLASS", anchorToUnitframe = "target", width = 138, height = 16 },
    gf_party = { gfBarMode = "GLOBAL", width = 120 }, gf_raid = { gfBarMode = "CUSTOM", width = 80 },
    gf_mythicraid = { gfBarMode = "CLASS", gfUnifiedR = .8 }, bars = { classPowerWidth = 340 } }

-- Exercise color choices on a preset already using Shared. The default-frame
-- case below explicitly supplies legacy local typography.
authored.general.menuFontKey, authored.general._fontScopeKey = "GLOBAL", "shared"
for _, key in ipairs({ "player", "target", "targettarget", "gf_party", "gf_raid", "gf_mythicraid" }) do
    authored[key].fontOverride = false
end

local function Setup(forever)
    local Suite = H.Setup({ root = root, forever = forever })
    ColorPickerFrame = H.Widget("Frame")
    ColorPickerFrame:Hide()
    function ColorPickerFrame:SetupColorPickerAndShow(info)
        self.r, self.g, self.b = info.r, info.g, info.b
        self.swatchFunc, self.cancelFunc = info.swatchFunc, info.cancelFunc
        self:Show()
    end
    function ColorPickerFrame:GetColorRGB() return self.r, self.g, self.b end
    local encoded, serial = {}, 0
    local decode, encode = MSUF_TryDecodeCompactString, MSUF_EncodeCompactTable
    MSUF_TryDecodeCompactString = function(text)
        if encoded[text] then return Copy(encoded[text]) end
        if text == "MSUF3:frames" then
            return { addon = "MSUF", fmt = 2, schema = 600, kind = "all", payload = Copy(MSUF_DB) }
        end
        if text == Suite.HostBridge.FactoryFrameCompact(forever)
            or text == Suite.PreMidnightFramesCompact or text == Suite.PreMidnightForeverFramesCompact or text == Suite.BlizzardFramesCompact
            or text == Suite.ModernDarkFramesCompact then
            return { addon = "MSUF", fmt = 2, schema = 1, kind = "all", payload = { player = { width = 1 } },
                msuf6 = { schema = 600, kind = "all", payload = Copy(authored) } }
        end
        return decode(text)
    end
    MSUF_EncodeCompactTable = function(value, prefix)
        if not value.payload then return encode(value, prefix) end
        assert(prefix == "MSUF3", "frame color staging used the wrong export prefix")
        serial = serial + 1
        local key = "MSUF3:styled" .. serial
        encoded[key] = Copy(value)
        return key
    end
    MSUF_Profiles_ImportIntoNewProfile = function(name, compact)
        local envelope = assert(MSUF_TryDecodeCompactString(compact))
        -- Like the native importer, accept the canonical embedded snapshot.
        -- A bad codec fallback must reach our no-write assertion, rather than
        -- fail incidentally because the fixture rejects a valid Wago wrapper.
        envelope = MSUF_NS.ProfilePolicy and MSUF_NS.ProfilePolicy.SelectSupportedDecodedProfile(envelope)
            or envelope.msuf6 or envelope
        assert(envelope.kind == "all" and envelope.schema == 600, "color selection destroyed the import envelope")
        MSUF_GlobalDB.profiles[name] = Copy(envelope.payload)
        MSUF_ActiveProfile, MSUF_DB = name, MSUF_GlobalDB.profiles[name]
        return true
    end
    if forever then
        MSUF_NS.ProfilePolicy = { SelectSupportedDecodedProfile = function(envelope)
            if not envelope then return nil end
            local full = envelope.msuf6
            if not full then return envelope end
            return { addon = "MSUF", fmt = 2, schema = full.schema, kind = full.kind, payload = full.payload }
        end }
    end
    local A = Suite.InstallerAppearance
    local style = A.Style
    A.Style = function(panel, selected, ...)
        panel.selected = selected == true
        return style(panel, selected, ...)
    end
    assert(Suite.Installer.Open())
    return Suite, assert(MSUFSuiteInstallFrame)
end

-- The step a tab of the full setup opens.
local PRESET, COLORS, MODULES, REVIEW = 1, 2, 4, 6
local function Step(window, index)
    window.steps[index].scripts.OnClick(window.steps[index])
    H.RunTimers()
    assert(window.step:GetText() == index .. " / 6", "a step tab opened " .. window.step:GetText())
end

local function FrameRegion(panel, label)
    for _, region in ipairs(panel.regions) do
        if region:IsShown() and region.module == "frames" and region.label == label then return region end
    end
end

-- The host can be on a new profile before its Suite counterpart exists.
-- Follow the Dashboard through the Party click, Review, and the way back.
for _, forever in ipairs({ false, true }) do
    local suite, f = Setup(forever)
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", suite)
    local old = Copy(authored)
    old.player.width = 221
    MSUF_GlobalDB.profiles.LunaPTR, MSUF_GlobalDB.profiles["Modern Raid UI"] = old, {}
    MSUF_ActiveProfile, MSUF_DB = "LunaPTR", old
    assert(suite.Database.GetActiveProfileName() == "Default")
    local title = suite.Text("Modern Raid UI")
    local frames = suite.HostBridge.FactoryFramePreview("preMidnight")
    frames.gf_party = { enabled = true, width = 145, height = 32, spacing = 2,
        offsetX = 12, offsetY = -120, point = "TOPLEFT", growth = "DOWN" }
    local preview = { unit = "dark", group = "class", onBack = function() end,
        factory = function() error("preset request read MSUF Default") end }
    assert(suite.API.PreviewSetup("preMidnight", preview))
    H.RunTimers()
    local panel = f.layoutPreview
    local plan = suite.Text('Install creates the profile "%s" and switches to it. "%s" stays as it is.')
        :format("Modern Raid UI 2", "LunaPTR")
    assert(panel.frames("preMidnight") == frames and f.preMidnight.chosen and f.presetTitle:GetText() == title)
    assert(f.frameSources[1].selected and not f.frameSources[2].selected and not f.frameSources[3].selected,
        "the preset's own frames are not the chosen source")
    assert(f.status:GetText() == plan, f.status:GetText())
    Step(f, MODULES)
    assert(FrameRegion(panel, "Party"), "missing party sample").scripts.OnClick()
    assert(f.step:GetText() == "2 / 6" and f.pages[3]:IsShown(), "clicking Party did not open the colors")
    assert(panel.frameColorFrames.player.width == frames.player.width and panel.frameColorFrames.player.healthColorMode == "DARK")
    Step(f, REVIEW)
    assert(f.dockText:GetText() == plan and f.targets[1].name:GetText() == "Modern Raid UI 2"
        and f.targets[2].name:GetText() == "LunaPTR", f.dockText:GetText())
    assert(f.review[1].detail:GetText():sub(1, #title) == title)
    assert(MSUF_DB == old and suite.Database.GetActiveProfileName() == "Default")
    f.next.scripts.OnClick()
    assert(MSUF_ActiveProfile == "Modern Raid UI 2" and MSUF_GlobalDB.profiles.LunaPTR == old)
    assert(f.done[1].detail:GetText() == suite.Text('Your previous profile "%s" is kept. Switch back on the Profiles page.')
        :format("LunaPTR"))
    f:Hide()
end

-- The Dashboard's MSUF Default frames come from the host's fresh profile, not
-- the raw bundled string. They remain independent of the selected Suite layout.
for _, forever in ipairs({ false, true }) do
    local suite, f = Setup(forever)
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", suite)
    local calls, returns, commits = 0, 0, 0
    local function Factory()
        calls = calls + 1
        local profile = Copy(authored)
        profile.gf_raid.maxColumns = 8
        profile.player.width = 359
        profile.general.menuFontKey, profile.general._fontScopeKey = "EXPRESSWAY", "target"
        profile.player.fontOverride, profile.player.fontKey = true, "FRIZQT"
        profile.gf_party = { enabled = true, width = 165, height = 55, spacing = 1, offsetX = -476, offsetY = 129,
            point = "CENTER", growth = "DOWN", showPlayer = true }
        return profile
    end
    local preview = { factory = Factory, unit = "dark", group = "class",
        onBack = function() returns = returns + 1 end, onInstall = function() commits = commits + 1 end }
    local previous, oldProfile = MSUF_DB, MSUF_ActiveProfile
    assert(suite.API.PreviewSetup("default", preview))
    H.RunTimers()
    local preset, current, default = unpack(f.frameSources)
    assert(default:IsShown() and current:IsShown() and preset:IsShown() and not f.keepFrames:IsShown())
    assert(default.selected and not current.selected and not preset.selected, "MSUF Default is not the chosen source")
    local function Source() return f.layoutPreview.frames("preMidnight") end
    assert(Source().gf_raid.maxColumns == 8 and calls == 1)
    f.preMidnight.scripts.OnClick()
    assert(Source().player.width == 359, "clicking the selected layout dropped MSUF Default")
    preset.scripts.OnClick()
    assert(Source().player.width == authored.player.width, "the preset frame source did not switch back")
    default.scripts.OnClick()
    assert(Source().player.width == 359)
    -- Compact, Nexus and other preset fitters require fields that are
    -- specific to the authored frames. They must never reshape MSUF Default.
    local panel = f.layoutPreview
    local width = assert(FrameRegion(panel, "Player")):GetWidth()
    for _, row in ipairs(suite.InstallerProfiles.Layouts) do
        f[row[1]].scripts.OnClick()
        H.RunTimers()
        assert(default.selected and panel.layoutScene.layout == row[1], "stale frame source for " .. row[1])
        assert(FrameRegion(panel, "Player"):GetWidth() == width and FrameRegion(panel, "Party"),
            "preset changed the default geometry for " .. row[1])
    end
    f.modernDark.scripts.OnClick()
    assert(Source().player.width == 359, "choosing a Suite layout dropped the explicit frame source")
    for step = 1, 5 do f.next.scripts.OnClick() end
    assert(MSUF_DB == previous and MSUF_ActiveProfile == oldProfile and commits == 0, "staging wrote a profile")
    f.next.scripts.OnClick()
    assert(commits == 1 and MSUF_ActiveProfile ~= oldProfile and MSUF_GlobalDB.profiles[oldProfile] == previous,
        "failure while installing default frames: " .. tostring(f.status.text))
    assert(MSUF_DB.player.width == 359 and MSUF_DB.gf_raid.maxColumns == 8 and MSUF_DB.gf_raid.gfBarMode == "CLASS")
    assert(MSUF_DB.general._fontScopeKey == "shared" and MSUF_DB.general.menuFontKey == "GLOBAL")
    assert(not MSUF_DB.player.fontOverride and not MSUF_DB.player.fontKey, "MSUF Default ignores Shared")
    f:Hide()
    assert(returns == 0, "successful setup went back to Dashboard")
    H.Open(suite)
    assert(f.keepFrames:IsShown() and not default:IsShown() and not suite.InstallerFrameColors.Choices())
    f:Hide()
end

local function Choice(window, index, mode)
    for _, button in ipairs(window.layoutPreview.frameColors[index].buttons) do
        if button.mode == mode then return button end
    end
    error("missing color choice " .. mode)
end

-- "One color" brings its color row; any other color comes from the game's color picker.
local function Pick(Suite, window, index)
    local page, picker = window.layoutPreview.frameColorPage, ColorPickerFrame
    assert(page.pick:IsVisible() and page.swatches[1]:IsVisible(), "One color offers no color")
    page.pick.scripts.OnClick(page.pick)
    assert(picker:IsShown() and window:GetFrameStrata() == "HIGH", "the picker did not open in front of setup")
    picker.r, picker.g, picker.b = Suite.RGB(index == 1 and UNIT_COLOR or GROUP_COLOR)
    picker.swatchFunc()
    return picker
end

local function Choose(Suite, window, index, mode, cancel)
    local button = Choice(window, index, mode)
    assert(button:IsVisible(), "frame color control is hidden")
    button.scripts.OnClick(button)
    for _, other in ipairs(window.layoutPreview.frameColors[index].buttons) do
        assert(other.selected == (other == button), "the tiles do not show the staged choice")
    end
    if mode ~= "unified" then return end
    local picker = Pick(Suite, window, index)
    if cancel then picker.cancelFunc() end
    picker:Hide()
    assert(window:GetFrameStrata() == "DIALOG", "closing the picker did not restore setup")
    H.RunTimers()
end

-- MSUF's "Green to red" and "Class to red" are no choice in setup, but a profile can hold them: a unit color leaves
-- them on the group frames, and the color page shows them as they are.
for _, forever in ipairs({ false, true }) do
    local Suite, window = Setup(forever)
    local palettes = {
        healthclassic = { gradientLowR = 1, gradientLowG = 0, gradientLowB = 0, gradientMidR = 1, gradientMidG = 1, gradientMidB = 0,
            gradientHighR = 0, gradientHighG = 1, gradientHighB = 0 },
        classred = { gradientLowR = 1, gradientLowG = 0, gradientLowB = 0, gradientMidR = .8, gradientMidG = .2, gradientMidB = .4,
            gradientHighR = .6, gradientHighG = .4, gradientHighB = .8 },
    }
    MSUF_NS.UFBarTextCommon = { HealthBarPalette = function(preset, class)
        -- Like MSUF: without a class both modes run from green to red.
        return preset == "classred" and class == select(2, UnitClass("player")) and palettes.classred or palettes.healthclassic
    end }
    MSUF_DB.general, MSUF_DB.player = { barMode = "healthclassic" }, { width = 310 }
    MSUF_DB.gf_party, MSUF_DB.gf_raid = { gfBarMode = "CLASSRED" }, { gfBarMode = "HEALTHCLASSIC" }
    MSUF_DB.gf_mythicraid, MSUF_DB.gf_priority = { gfBarMode = "GLOBAL" }, { gfBarMode = "CUSTOM" }
    local kept, before = MSUF_DB, Copy(MSUF_DB)
    H.Way(window, "full")
    window.keepFrames.scripts.OnClick()
    for index = 1, 2 do
        local tile = Choice(window, index, "profile")
        for _, bar in ipairs({ tile.low, tile.high }) do
            bar.SetGradient = function(self, _, from, to) self.ends = { from, to } end
        end
    end
    Step(window, COLORS)
    -- The tile of the profile's own colors fades from low over half to full health.
    local function Shown(index, stops)
        local tile = Choice(window, index, "profile")
        for slot, color in ipairs({ tile.low.ends[1], tile.low.ends[2], tile.high.ends[2] }) do
            local r, g, b = Suite.RGB(stops[slot])
            assert(math.abs(color.r - r) < .001 and math.abs(color.g - g) < .001 and math.abs(color.b - b) < .001,
                "row " .. index .. " does not show stop " .. slot .. " as " .. stops[slot])
        end
    end
    Shown(1, { "ff0000", "ffff00", "00ff00" })
    Shown(2, { "ff0000", "cc3366", "9966cc" })
    Choose(Suite, window, 1, "dark")
    Shown(2, { "ff0000", "cc3366", "9966cc" })
    assert(Suite.Installer.Apply())
    assert(MSUF_DB ~= kept and Equal(kept, before), "the profile in use changed")
    assert(MSUF_DB.player.healthColorMode == "DARK" and MSUF_DB.gf_party.gfBarMode == "CLASSRED"
        and MSUF_DB.gf_raid.gfBarMode == "HEALTHCLASSIC" and MSUF_DB.gf_mythicraid.gfBarMode == "healthclassic"
        and MSUF_DB.gf_priority.gfBarMode == "CUSTOM", "a unit color replaced the group frames' own colors")
    -- An older MSUF draws neither mode: its groups keep what it draws instead.
    MSUF_NS.UFBarTextCommon = nil
    assert(Suite.InstallerFrameColors.Apply(before, { unit = "class" }).gf_raid.gfBarMode == "dark")
    assert(#H.reported == 0, H.reported[1])
end

for _, forever in ipairs({ false, true }) do
    for _, layout in ipairs(LAYOUTS) do
        for _, unit in ipairs(MODES) do
            for _, group in ipairs(MODES) do
                local Suite, window = Setup(forever)
                H.Way(window, "full") -- layouts
                window[layout].scripts.OnClick()
                H.RunTimers()
                window.next.scripts.OnClick() -- frame colors
                local rows = assert(window.layoutPreview.frameColors, "setup has no independent frame color choices")
                assert(#rows == 2 and #rows[1].buttons == 6 and #rows[2].buttons == 6)
                local beforeFrames, beforeSuite = Copy(MSUF_DB), Copy(Suite.RootDB)
                local source = Suite.HostBridge.FactoryFramePreview(layout)
                local pristine = Copy(source)
                Choose(Suite, window, 1, unit)
                Choose(Suite, window, 2, group)
                assert(Equal(source, pristine) and Equal(MSUF_DB, beforeFrames)
                    and Equal(Suite.RootDB, beforeSuite), "staging changed the saved or cached profiles")
                local sample, tot
                for _, region in ipairs(window.layoutPreview.regions) do
                    if region.label == "Player" then sample = region end
                    if region.label == "Target of Target" then tot = region end
                end
                assert(sample, "player preview missing")
                local expected = unit == "class" and "c79c6e" or unit == "dark" and "333333"
                    or unit == "gradient" and "ffff00" or UNIT_COLOR
                local r, g, b = Suite.RGB(expected)
                assert(math.abs(sample.fill.color[1] - r) < .00001
                    and math.abs(sample.fill.color[2] - g) < .00001
                    and math.abs(sample.fill.color[3] - b) < .00001, "unit preview ignores the staged frame color: " .. layout .. "/" .. unit .. "/" .. group .. " " .. table.concat(sample.fill.color, ","))
                assert(tot and math.abs(tot.fill.color[1] - r) < .00001
                    and math.abs(tot.fill.color[2] - g) < .00001 and math.abs(tot.fill.color[3] - b) < .00001,
                    "target-of-target preview ignores the staged frame color")
                window.back.scripts.OnClick()
                window[layout == "preMidnight" and "modernDark" or "preMidnight"].scripts.OnClick()
                window[layout].scripts.OnClick()
                H.RunTimers()
                assert(Suite.InstallerFrameColors.Choices().unit == unit
                    and Suite.InstallerFrameColors.Choices().group == group, "layout switching lost explicit frame colors")
                assert(Suite.Installer.Apply())
                assert(MSUF_DB.general.barMode == unit and MSUF_DB.general.darkMode == (unit == "dark")
                    and MSUF_DB.general.useClassColors == (unit == "class"))
                for _, key in ipairs({ "player", "target", "targettarget", "arena3" }) do
                    assert(MSUF_DB[key].healthColorMode == unit:upper(), "unit override won over the install choice")
                end
                for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
                    assert(MSUF_DB[key].gfBarMode == (group == "class" and "CLASS" or group))
                end
                local comparable = Copy(MSUF_DB)
                comparable.general.barMode, comparable.general.darkMode, comparable.general.useClassColors =
                    authored.general.barMode, nil, nil
                for _, key in ipairs({ "player", "target", "targettarget", "arena3" }) do
                    comparable[key].healthColorMode = authored[key].healthColorMode
                end
                for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
                    comparable[key].gfBarMode = authored[key].gfBarMode
                    if group == "gradient" then CheckAndRemoveGradient(comparable[key]) end
                    if group == "unified" then
                        local r, g, b = Suite.RGB(GROUP_COLOR)
                        assert(comparable[key].gfUnifiedR == r and comparable[key].gfUnifiedG == g and comparable[key].gfUnifiedB == b)
                        comparable[key].gfUnifiedR, comparable[key].gfUnifiedG, comparable[key].gfUnifiedB =
                            authored[key].gfUnifiedR, authored[key].gfUnifiedG, authored[key].gfUnifiedB
                    end
                end
                if unit == "gradient" then
                    assert(comparable.general.enableHealthGradient == true)
                    assert(Suite.InstallerFrameColors.HealthFill(MSUF_DB, "unit", nil, nil, "Low") == "ff0000")
                    assert(Suite.InstallerFrameColors.HealthFill(MSUF_DB, "unit", nil, nil, "Mid") == "ffff00")
                    assert(Suite.InstallerFrameColors.HealthFill(MSUF_DB, "unit", nil, nil, "High") == "00ff00")
                    CheckAndRemoveGradient(comparable.general)
                    comparable.general.enableHealthGradient = nil
                end
                if unit == "unified" then
                    assert(Suite.InstallerFrameColors.HealthFill(MSUF_DB, "unit") == UNIT_COLOR)
                    comparable.general.unifiedBarR, comparable.general.unifiedBarG, comparable.general.unifiedBarB =
                        authored.general.unifiedBarR, authored.general.unifiedBarG, authored.general.unifiedBarB
                end
                assert(Equal(comparable, authored), "frame colors changed layout, fonts, power bars or custom palette values")
                assert(Suite.RootDB.installation.frameColors.unit == unit
                    and Suite.RootDB.installation.frameColors.group == group)
                assert(Suite.Installer.Open() and Suite.InstallerFrameColors.Choices() == nil,
                    "reopened setup inherited the last session's color overrides")
            end
        end
    end
    local Suite, window = Setup(forever)
    MSUF_DB.player = { width = 310, offsetX = -320 }
    H.Way(window, "full")
    window.keepFrames.scripts.OnClick()
    window.next.scripts.OnClick() -- colors
    local before = Copy(MSUF_DB)
    local old = MSUF_DB
    -- The presets and the review say what Install does with the current choice: a color saves a new profile.
    local function CheckPlan(text)
        Step(window, PRESET)
        assert(window.status:GetText():find(text, 1, true), window.status:GetText())
        Step(window, REVIEW)
        assert(window.dockText:GetText():find(text, 1, true), window.dockText:GetText())
        Step(window, COLORS)
    end
    CheckPlan('Install changes the modules and skin of "Default", not its frames.')
    assert(Choice(window, 1, "profile").caption:GetText() == "As now" and Suite.InstallerFrameColors.Label("unit", true) == "As now",
        "kept frames are named after the preset")
    Choose(Suite, window, 1, "class")
    CheckPlan('Install creates the profile "MSUF Suite Setup"')
    Choose(Suite, window, 1, "unified", true)
    assert(Suite.InstallerFrameColors.Choices().unit == "unified" and Suite.InstallerFrameColors.Choices().unitColor == nil,
        "Cancel kept the color of the picker")
    local swatch = window.layoutPreview.frameColorPage.swatches[2]
    swatch.scripts.OnClick(swatch)
    assert(Suite.InstallerFrameColors.Choices().unitColor == swatch.hex and swatch.selected, "a swatch did not choose its color")
    Pick(Suite, window, 1).cancelFunc()
    ColorPickerFrame:Hide()
    H.RunTimers()
    assert(Suite.InstallerFrameColors.Choices().unitColor == swatch.hex, "Cancel lost the previous choice")
    -- Okay right after the last color, before the drag counts as resting: the picture still gets that color.
    Pick(Suite, window, 1):Hide()
    H.timers[#H.timers + 1] = table.remove(H.timers, 1)
    local drawn, refresh = 0, Suite.Installer.Refresh
    Suite.Installer.Refresh = function(...) drawn = drawn + 1 return refresh(...) end
    H.RunTimers()
    Suite.Installer.Refresh = refresh
    assert(drawn == 1 and Suite.InstallerFrameColors.Choices().unitColor == UNIT_COLOR, "the picture kept the color before the last one: " .. drawn)
    Choose(Suite, window, 1, "unified")
    Choose(Suite, window, 2, "unified")
    Choose(Suite, window, 2, "profile")
    assert(Suite.InstallerFrameColors.Choices().group == nil, "Profile colors did not clear the override")
    H.combat = true
    assert(not Suite.Installer.Apply() and Equal(MSUF_DB, before), "combat install mutated frame settings")
    H.combat = false
    assert(Suite.Installer.Apply())
    assert(Equal(old, before) and MSUF_DB ~= old and Equal(MSUF_DB.player,
        { width = 310, offsetX = -320, healthColorMode = "UNIFIED" }), "keep frames did not preserve the layout in a separate profile")
    assert(Suite.RootDB.installation.frameColors.unitColor == UNIT_COLOR)
    assert(Suite.HostBridge.StyleFrameFactory("MSUF3:bad", { unit = "invalid" }) == nil)
    assert(Suite.HostBridge.StyleFrameFactory("MSUF3:frames", { unit = "unified", unitColor = "bad" }) == nil)
    assert(#H.reported == 0, "frame color setup raised errors")
    H.combat = false
    H.Open(Suite)
    window.next.scripts.OnClick()
    Choose(Suite, window, 1, "dark")
    local saved = Copy(Suite.RootDB)
    local active = MSUF_ActiveProfile
    local encode = MSUF_EncodeCompactTable
    MSUF_EncodeCompactTable = nil
    assert(not Suite.Installer.Apply() and Equal(Suite.RootDB, saved) and MSUF_ActiveProfile == active,
        "missing encoder installed an unstyled factory or changed profiles")
    MSUF_EncodeCompactTable = function() return nil end
    assert(not Suite.Installer.Apply() and Equal(Suite.RootDB, saved) and MSUF_ActiveProfile == active,
        "refusing encoder installed an unstyled factory")
    MSUF_EncodeCompactTable = encode
    local policy = MSUF_NS.ProfilePolicy
    MSUF_NS.ProfilePolicy = { SelectSupportedDecodedProfile = function() return nil end }
    assert(not Suite.Installer.Apply() and Equal(Suite.RootDB, saved) and MSUF_ActiveProfile == active,
        "host profile policy refusal fell back to a legacy payload")
    MSUF_NS.ProfilePolicy = policy
    local scaleApply = Suite.HostBridge.ApplyScale
    Suite.HostBridge.ApplyScale = function() return false, "failed" end
    Suite.Installer.state.useScale = true
    assert(not Suite.Installer.Apply() and Equal(Suite.RootDB, saved) and MSUF_ActiveProfile == active,
        "failed final scale step did not roll back frame colors and installed profiles")
    Suite.HostBridge.ApplyScale, Suite.Installer.state.useScale = scaleApply, false
    local inherited = { general = { barMode = "class" }, player = { healthColorMode = "DARK" }, target = {} }
    assert(Suite.InstallerFrameColors.HealthFill(inherited, "unit", inherited.target) == "c79c6e",
        "unoverridden target inherited the player's override instead of the global mode")
    for _, layout in ipairs(LAYOUTS) do
        for scope = 1, 2 do
            for _, mode in ipairs(MODES) do
                local stagedSuite, stagedWindow = Setup(forever)
                H.Way(stagedWindow, "full")
                stagedWindow[layout].scripts.OnClick()
                H.RunTimers()
                stagedWindow.next.scripts.OnClick()
                local source = stagedSuite.HostBridge.FactoryFramePreview(layout)
                local unchosen = scope == 1 and "group" or "unit"
                local beforeColor = stagedSuite.InstallerFrameColors.HealthFill(source, unchosen)
                Choose(stagedSuite, stagedWindow, scope, mode)
                local preview = stagedSuite.InstallerFrameColors.Preview(source)
                assert(stagedSuite.InstallerFrameColors.HealthFill(preview, unchosen) == beforeColor,
                    "single-scope choice changed the other frame preview")
                assert(stagedSuite.Installer.Apply())
                assert(stagedSuite.InstallerFrameColors.HealthFill(MSUF_DB, unchosen) == beforeColor,
                    "single-scope install changed the other frame coloring")
            end
        end
    end
    -- Blizzard default: a row leaves its frames to Blizzard and writes no colors.
    local Apply = Suite.InstallerFrameColors.Apply
    local owned = Copy(authored)
    owned.pettarget, owned.boss1 = { enabled = true, width = 120 }, { enabled = true }
    owned.gf_party.blizzardFallbackMode, owned.gf_raid.blizzardFallbackMode = "NONE", false
    owned.gf_mythicraid.blizzardFallbackMode = "SHOW"
    owned.gf_priority = { enabled = true, blizzardFallbackMode = "HIDE" }
    local pristineOwned = Copy(owned)
    local function Blizzard(frames, units, groups)
        local expected = Copy(frames)
        for _, key in ipairs(units and { "player", "target", "targettarget", "arena3", "pettarget", "boss1" } or {}) do
            expected[key].enabled = false
            if key ~= "pettarget" then expected[key].useBlizzardFrame = true end
        end
        for _, key in ipairs(groups and { "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" } or {}) do
            expected[key].enabled = false
            if expected[key].blizzardFallbackMode ~= "SHOW" then expected[key].blizzardFallbackMode = "AUTO" end
        end
        return expected
    end
    assert(Equal(Apply(owned, { unit = "blizzard" }), Blizzard(owned, true)),
        "unit Blizzard default changed more than unit frame ownership")
    assert(Equal(Apply(owned, { group = "blizzard" }), Blizzard(owned, false, true)),
        "group Blizzard default changed more than group frame ownership or kept a hiding fallback")
    assert(Equal(Apply(owned, { unit = "blizzard", group = "blizzard" }), Blizzard(owned, true, true)),
        "Blizzard default on both rows changed more than frame ownership")
    for _, mode in ipairs(MODES) do
        assert(Equal(Apply(owned, { unit = "blizzard", group = mode }), Blizzard(Apply(owned, { group = mode }), true)),
            "unit Blizzard default changed the group " .. mode .. " colors")
        assert(Equal(Apply(owned, { unit = mode, group = "blizzard" }), Blizzard(Apply(owned, { unit = mode }), false, true)),
            "group Blizzard default changed the unit " .. mode .. " colors")
    end
    assert(Equal(owned, pristineOwned), "Blizzard default changed its source frames")
    local function Drawn(shownWindow, label)
        for _, region in ipairs(shownWindow.layoutPreview.regions) do
            if region:IsShown() and region.label == label then return true end
        end
        return false
    end
    local blizzardSuite, blizzardWindow = Setup(forever)
    H.Way(blizzardWindow, "full")
    blizzardWindow.preMidnight.scripts.OnClick()
    blizzardWindow.next.scripts.OnClick()
    local rows, staged = blizzardWindow.layoutPreview.frameColors, blizzardSuite.InstallerFrameColors
    -- Blizzard's own frames are the last tile of each row, after the colors.
    local A, page = blizzardSuite.InstallerAppearance, blizzardWindow.layoutPreview.frameColorPage
    for _, row in ipairs(rows) do
        assert(row.buttons[1].mode == "profile" and row.buttons[#row.buttons] == row.blizzard
            and row.blizzard.caption:GetText() == "Blizzard's frames", "a row does not end with Blizzard's frames")
        for _, button in ipairs(row.buttons) do
            assert(button.point[4] >= A.PAD and button.point[4] + button.width <= A.PAD + A.CONTENT, "a tile leaves the content width")
        end
    end
    assert(Drawn(blizzardWindow, "Player") and Drawn(blizzardWindow, "Party"), "preview fixture draws no MSUF frames")
    Choose(blizzardSuite, blizzardWindow, 1, "blizzard")
    assert(staged.Choices().unit == "blizzard" and staged.Choices().group == nil and not page.pick:IsShown()
        and blizzardWindow.dockTitle:GetText() == "Unit frames: Blizzard's frames"
        and blizzardWindow.dockText:GetText() == "Blizzard draws these frames. MSUF turns its own off.",
        "Blizzard frames were not switched on for their row")
    assert(not Drawn(blizzardWindow, "Player") and not Drawn(blizzardWindow, "Target of Target")
        and Drawn(blizzardWindow, "Party"), "preview still draws MSUF unit frames")
    Choose(blizzardSuite, blizzardWindow, 1, "profile")
    assert(staged.Choices() == nil and Drawn(blizzardWindow, "Player"), "switching Blizzard frames off kept them")
    Choose(blizzardSuite, blizzardWindow, 1, "blizzard")
    Choose(blizzardSuite, blizzardWindow, 1, "class")
    assert(staged.Choices().unit == "class" and Drawn(blizzardWindow, "Player"), "picking a color did not switch Blizzard frames off")
    Choose(blizzardSuite, blizzardWindow, 1, "profile")
    Choose(blizzardSuite, blizzardWindow, 2, "blizzard")
    assert(not Drawn(blizzardWindow, "Party") and Drawn(blizzardWindow, "Player"), "preview still draws MSUF party frames")
    page.reset.scripts.OnClick(page.reset)
    assert(staged.Choices() == nil and Drawn(blizzardWindow, "Party"), "the reset kept a choice")
    Choose(blizzardSuite, blizzardWindow, 2, "class")
    Choose(blizzardSuite, blizzardWindow, 1, "blizzard")
    assert(staged.Label("unit") == "Blizzard's frames" and staged.Label("group") == "Class color")
    Step(blizzardWindow, REVIEW)
    local review = blizzardWindow.review[2].detail:GetText()
    assert(review == "Unit frames: Blizzard's frames\nGroup frames: Class color", "review does not name Blizzard's own frames")
    assert(blizzardSuite.Installer.Apply())
    for _, key in ipairs({ "player", "target", "targettarget", "arena3" }) do
        assert(MSUF_DB[key].enabled == false and MSUF_DB[key].useBlizzardFrame == true
            and MSUF_DB[key].healthColorMode == authored[key].healthColorMode, "install did not leave the unit frames to Blizzard")
    end
    assert(MSUF_DB.general.barMode == authored.general.barMode and MSUF_DB.gf_party.gfBarMode == "CLASS"
        and MSUF_DB.gf_party.enabled == nil and blizzardSuite.RootDB.installation.frameColors.unit == "blizzard",
        "unit Blizzard default changed unit colors or the group frames")
    local keepSuite, keepWindow = Setup(forever)
    H.Way(keepWindow, "full")
    keepWindow.keepFrames.scripts.OnClick()
    keepWindow.next.scripts.OnClick() -- colors
    local kept = MSUF_DB
    local keptBefore = Copy(kept)
    Choose(keepSuite, keepWindow, 2, "blizzard")
    assert(keepSuite.Installer.Apply())
    assert(MSUF_DB ~= kept and Equal(kept, keptBefore) and MSUF_DB.gf_party.enabled == false
        and MSUF_DB.gf_raid.enabled == false and MSUF_DB.gf_mythicraid.enabled == false,
        "keep frames did not save Blizzard group frames in a new profile")
    assert(#H.reported == 0, "Blizzard default raised errors")
end

-- MSUF's own setup hands over "gradient". With an MSUF that names those colors Green to red, that tile is the chosen one.
do
    local Suite, window = Setup(false)
    local Colors, namespace = Suite.InstallerFrameColors, Suite.HostBridge.Namespace
    Colors.Reset({ unit = "gradient", group = "dark" })
    assert(Colors.Choices().unit == "gradient" and Colors.Choices().group == "dark", "an older MSUF lost its gradient")
    Suite.HostBridge.Namespace = function() return { UFBarTextCommon = { HealthBarPalette = function() return {} end } } end
    Colors.Reset({ unit = "gradient", group = "dark" })
    assert(Colors.Choices().unit == "healthclassic" and Colors.Choices().group == "dark", "the gradient of MSUF's setup has no tile")
    Suite.HostBridge.Namespace = namespace
    window:Hide()
end

-- Combat closes setup and its color picker at once. The window is not moved, scaled or put on another layer in
-- combat; the next opening puts it back on its own layer.
local LAYOUT_WRITES = { "SetFrameStrata", "SetFrameLevel", "SetScale", "SetPoint" }
for _, forever in ipairs({ false, true }) do
    for _, pickerFirst in ipairs({ false, true }) do
        for _, session in ipairs({ false, { unit = "class", onBack = function() end, factory = function() return Copy(authored) end } }) do
            local suite, window = Setup(forever)
            window:Hide()
            H.Open(suite, nil, false, "preMidnight", session or nil)
            Step(window, COLORS)
            local strata, writes = suite.InstallerAppearance.STRATA, {}
            Choice(window, 1, "unified").scripts.OnClick(Choice(window, 1, "unified"))
            local picker = Pick(suite, window, 1)
            for _, name in ipairs(LAYOUT_WRITES) do
                local write = window[name]
                window[name] = function(...)
                    if H.combat then writes[#writes + 1] = name end
                    return write(...)
                end
            end
            H.combat = true
            if pickerFirst then picker:Hide() end
            window.scripts.OnEvent(window, "PLAYER_REGEN_DISABLED")
            assert(not window:IsShown() and not picker:IsShown(), "combat left setup or its color picker open")
            picker.swatchFunc()
            picker.cancelFunc()
            H.RunTimers()
            assert(#writes == 0, "the combat close called " .. table.concat(writes, ", ") .. " on the window")
            assert(window:GetFrameStrata() == "HIGH", "fixture: the picker did not lift the window")
            H.combat = false
            H.RunTimers()
            assert(not window:IsShown(), "setup came back by itself after combat")
            H.Open(suite)
            assert(window:IsShown() and window:GetFrameStrata() == strata and strata == "DIALOG",
                "setup stayed on the layer of the color picker")
            assert(suite.InstallerFrameColors.Choices() == nil, "a closed setup handed its color to the next one")
            Step(window, COLORS)
            Choose(suite, window, 1, "unified")
            assert(#H.reported == 0, "the combat close raised: " .. tostring(H.reported[1]))
        end
    end
end
print("installer frame colors: 96 paired + 48 single-scope client/layout/mode combinations, preview, retention, reopen, Blizzard default and combat close passed")
