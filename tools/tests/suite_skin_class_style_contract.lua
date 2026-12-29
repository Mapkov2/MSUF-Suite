local root = assert(arg[1], "Suite root required")

local classes = {
    WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 },
    HUNTER = { 0.67, 0.83, 0.45 }, ROGUE = { 1.00, 0.96, 0.41 },
    PRIEST = { 1, 1, 1 }, DEATHKNIGHT = { 0.77, 0.12, 0.23 },
    SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 },
    WARLOCK = { 0.53, 0.53, 0.93 }, MONK = { 0, 1, 0.60 },
    DRUID = { 1, 0.49, 0.04 }, DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER = { 0.20, 0.58, 0.50 },
}
local function SameColor(actual, expected, message)
    assert(actual, message .. ": missing color")
    for channel = 1, 3 do
        assert(math.abs(actual[channel] - expected[channel]) < 0.000001, message)
    end
end
local function Noop() end
local function Load(name, ns)
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/" .. name .. ".lua"))("MSUF_Suite_Skin", ns)
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local token, classReads, colorReads = "ROGUE", 0, 0
    UnitClass = function(unit)
        assert(unit == "player", "Class Style queried another unit")
        classReads = classReads + 1
        return token, token
    end
    C_ClassColor = { GetClassColor = function(classToken)
        colorReads = colorReads + 1
        local color = classes[classToken]
        return color and { r = color[1], g = color[2], b = color[3], a = 1 }
    end }
    RAID_CLASS_COLORS = {}
    _G.MSUFSuite = nil
    -- The skin's profile names follow the Suite's rule (MSUF_Suite/Core/Database.lua).
    local suite = dofile(root .. "/tools/tests/suite_test_support.lua").SuiteProfileNames(root)
    -- Core/ForeverFactory.lua's skin string and the host codec that reads it.
    local bundled
    suite.ForeverFactorySkinCompact = "MSKIN1:forever"
    suite.HostBridge = { CompactCodec = function()
        return function(text)
            assert(text == "MSUF3:forever", "the factory string was read without its prefix")
            return { addon = "MapkoSkin", format = 1, kind = "profile", payload = bundled }
        end
    end }
    local ns = {
        SuiteCore = function() return _G.MSUFSuite end,
        Client = { isMainline = true, isForever = flavor == "Forever" },
        IsCombatLocked = function() return false end,
        FontFaces = { "friz", "arial", "morpheus", "skurri", "sharedMedia", "custom" }, -- Typography.lua
        Registry = { AddListener = Noop, QueueRefresh = Noop, NotifyListeners = Noop, RefreshAll = Noop },
        Safety = { Dispatch = function(callback, ...) return callback(...) end, Public = function() return true end },
        SpellLearning = { SyncTrainerNotice = Noop },
        Typography = { Restore = Noop, ApplyConfigured = Noop },
        Adapters = { ApplyAll = Noop, PrepareCombatWindows = Noop },
    }
    Load("Defaults", ns)
    Load("DefaultsLooks", ns)
    Load("Database", ns)
    Load("DatabaseProfiles", ns)
    Load("Theme", ns)
    -- A hand edit keeps the look's control shape (Rendering/Geometry.lua LookControlShape).
    ns.path, Enum = ns.path or "", Enum or { UITextureSliceMode = { Stretched = 1 } }
    assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/Geometry.lua"))("MSUF_Suite_Skin", ns)
    ns.DB = ns.CopyValue(ns.Defaults)
    local theme = ns.Theme
    assert(ns.LookOrder[5] == "classColor" and ns.LookPresets.classColor.label == "Class Style",
        "Class Style is absent from the public catalog")
    for index, name in ipairs({ "cleanModern", "midnight", "foreverGlass", "midnightDark" }) do
        assert(ns.LookOrder[index] == name, "Class Style removed or renumbered an existing look")
    end
    assert(ns.PaletteOrder[4] == "classColor" and ns.PaletteLabels.classColor == "Class Color",
        "the existing Class Color palette was renamed or removed")

    -- The installer prepares a real class palette without modifying the
    -- currently active profile or its independently owned color tables.
    local originalColors = ns.DB.theme.colors
    local savedClass = ns.CopyValue(ns.Defaults)
    assert(theme.StyleProfile(savedClass, "classColor"), "installer rejected Class Style")
    SameColor(savedClass.theme.colors.accent, classes.ROGUE, "installer lost the class accent")
    SameColor(savedClass.theme.colors.microIconPressed, classes.ROGUE,
        "installer did not seed class-colored Micro Bar tokens")
    assert(ns.DB.theme.colors == originalColors and ns.DB.theme.look == "cleanModern",
        "styling an installer profile changed the active theme")

    -- A shared saved profile can still contain the last character's colors.
    -- Run the real login handler after changing the current character.
    ns.RootDB = { activeProfile = "Class", profiles = { Class = savedClass,
        Alt = ns.CopyValue(savedClass), Modern = ns.CopyValue(ns.Defaults) } }
    ns.DB = savedClass
    ns.Database.Initialize = function() return ns.DB end
    ns.InitializeLocalization = Noop
    ns.PublicAPI = { OnDatabaseReady = Noop, OnPlayerLogin = Noop }
    ns.BlizzardYellow, ns.Checkmarks = { Apply = Noop }, { Apply = Noop }
    ns.ChatFramesSkin = { RestoreBlizzardMessageColors = Noop }
    local lifecycle
    CreateFrame = function()
        lifecycle = { events = {} }
        function lifecycle:RegisterEvent(event) self.events[event] = true end
        function lifecycle:UnregisterEvent(event) self.events[event] = nil end
        function lifecycle:SetScript(script, callback)
            assert(script == "OnEvent", "Class Style introduced a frame polling script")
            self[script] = callback
        end
        return lifecycle
    end
    IsLoggedIn = function() return false end
    C_Timer = { After = function(_, callback) callback() end }
    Load("Lifecycle", ns)
    lifecycle:OnEvent("ADDON_LOADED", "MSUF_Suite_Skin")
    token = "MAGE"
    lifecycle:OnEvent("PLAYER_LOGIN")
    SameColor(theme.GetColorTable("accent"), classes.MAGE,
        "login retained the previous character's class")
    SameColor(theme.GetColorTable("microIconPressed"), classes.MAGE,
        "Micro Bar remained on its named blue palette at login")
    assert(not lifecycle.events.PLAYER_LOGIN and not lifecycle.events.ADDON_LOADED,
        "Class Style kept one-shot startup events registered")

    -- Paint paths must return the installed tokens, not rebuild a palette or
    -- ask Blizzard for the player class on every texture or hover repaint.
    local readsBefore, colorsBefore = classReads, colorReads
    local accent, micro = theme.GetColorTable("accent"), theme.GetColorTable("microIconPressed")
    collectgarbage("collect")
    collectgarbage("stop")
    local memoryBefore = collectgarbage("count")
    for _ = 1, 10000 do
        assert(theme.GetColorTable("accent") == accent)
        assert(theme.GetColorTable("microIconPressed") == micro)
        theme.GetPlayerClassColor()
    end
    local growth = collectgarbage("count") - memoryBefore
    collectgarbage("restart")
    assert(classReads == readsBefore and colorReads == colorsBefore,
        "color reads repeatedly queried the player's class")
    assert(growth < 1, ("cached class color reads allocated %.2f KB"):format(growth))

    token = "PRIEST"
    assert(ns.Database.SetActiveProfile("Alt"), "class profile switch failed")
    SameColor(theme.GetColorTable("accent"), classes.PRIEST,
        "profile activation retained the previous character's colors")
    SameColor(theme.GetColorTable("microIconPressed"), classes.PRIEST,
        "profile activation left the Micro Bar with stale class colors")

    -- Every class keeps the broad surfaces dark, including a white Priest.
    -- Semantic warning/danger/success colors and item quality stay intact.
    for classToken, color in pairs(classes) do
        token = classToken
        assert(theme.ApplyLook("classColor"), "cannot apply " .. classToken .. " Class Style")
        SameColor(theme.GetColorTable("accent"), color, "wrong " .. classToken .. " accent")
        SameColor(theme.GetColorTable("checkmark"), color, "wrong " .. classToken .. " checkmark")
        for _, key in ipairs({ "background", "popup", "input", "surface", "buttonFill", "microBarFill" }) do
            local fill = theme.GetColorTable(key)
            assert(math.max(fill[1], fill[2], fill[3]) < 0.25,
                classToken .. " made a broad surface too bright: " .. key)
        end
        for _, key in ipairs({ "warning", "danger", "success" }) do
            SameColor(theme.GetColorTable(key), ns.BaseColors[key], "class look replaced semantic " .. key)
        end
        assert(ns.DB.theme.iconBorderStyle == "quality", "Class Style replaced item quality colors")
    end

    -- The installer and the look switch install a look through one routine:
    -- a styled installer profile matches the active profile after ApplyLook.
    for _, lookName in ipairs(ns.LookOrder) do
        token = "MAGE"
        local styled = ns.CopyValue(ns.DB)
        assert(theme.StyleProfile(styled, lookName) and theme.ApplyLook(lookName))
        for key, color in pairs(ns.DB.theme.colors) do
            SameColor(styled.theme.colors[key], color, lookName .. ": the installer and the look differ in " .. key)
        end
        assert(styled.theme.look == ns.DB.theme.look and styled.theme.preset == ns.DB.theme.preset
            and styled.icons.microMenu.preset == ns.DB.icons.microMenu.preset
            and styled.geometry.radius == ns.DB.geometry.radius
            and styled.theme.shellOpacity == ns.DB.theme.shellOpacity,
            lookName .. ": the installer and the look install different settings")
    end
    local themeFile = assert(io.open(root .. "/MSUF_Suite_Skin/Core/Theme.lua", "rb"))
    local _, seedings = themeFile:read("*a"):gsub("pairs%(NS%.MicroColorSources%)", "")
    themeFile:close()
    assert(seedings == 1, "Theme.lua installs a palette in " .. seedings .. " places")

    -- A hand edit turns the look custom. A modern Micro Bar that showed the
    -- look's own colours (Class Style, Clean Modern) keeps them instead of
    -- flipping to the named Midnight palette.
    for _, lookName in ipairs({ "classColor", "cleanModern" }) do
        token = "ROGUE"
        assert(theme.ApplyLook(lookName), "cannot apply " .. lookName)
        local pressed = ns.CopyValue(theme.GetColorTable("microIconPressed"))
        local fill = ns.CopyValue(theme.GetColorTable("microBarFill"))
        assert(theme.SetColor("text", 0.5, 0.5, 0.5, 1))
        SameColor(theme.GetColorTable("microIconPressed"), pressed,
            lookName .. ": an unrelated colour edit changed the Micro Bar")
        assert(theme.SetAppearance("shellOpacity", 0.8))
        SameColor(theme.GetColorTable("microBarFill"), fill,
            lookName .. ": an opacity change changed the Micro Bar")
        assert(ns.DB.theme.look == "custom", lookName .. ": a hand edit kept the named look")
    end
    assert(theme.ApplyLook("midnight"))
    local midnightPressed = ns.CopyValue(theme.GetColorTable("microIconPressed"))
    assert(theme.SetAppearance("panelOpacity", 0.9) and ns.DB.icons.microMenu.preset == "modern",
        "a hand edit under Midnight Blue changed the Micro Bar style")
    SameColor(theme.GetColorTable("microIconPressed"), midnightPressed,
        "a hand edit under Midnight Blue changed the Micro Bar colours")

    -- Explicit Micro Bar looks are independent. The Class Style default
    -- modern artwork is the one that follows the installed class palette.
    for _, entry in ipairs({ { "midnightDark", "midnightDark" }, { "forever", "foreverGlass" } }) do
        ns.DB.icons.microMenu.preset = entry[1]
        SameColor(theme.GetColorTable("microIconPressed"),
            ns.PresetOverrides[entry[2]].microIconPressed or ns.PresetOverrides[entry[2]].accent,
            "Class Style overrode the independent Micro Bar " .. entry[1] .. " palette")
    end
    assert(theme.ApplyLook("midnight"))
    SameColor(theme.GetColorTable("microIconPressed"), ns.BaseColors.accent,
        "switching back to Blue retained class Micro Bar colors")
    assert(theme.ApplyLook("cleanModern"))
    SameColor(theme.GetColorTable("microBarFill"), ns.PresetOverrides.cleanModern.microBarFill
        or ns.PresetOverrides.cleanModern.background,
        "switching back to Clean Modern retained class Micro Bar colors")
    assert(ns.Database.SetActiveProfile("Modern"))
    local modernColors = ns.DB.theme.colors
    token = "ROGUE"
    assert(not theme.RefreshDynamicLook() and ns.DB.theme.colors == modernColors,
        "a static look was replaced by the current class")

    -- Class color per color: set once, kept through palettes, read once per login; a picked color or Reset ends it.
    token = "MAGE"
    theme.GetPlayerClassColor(true)
    assert(theme.ApplyLook("midnight"))
    local own = ns.CopyValue(theme.GetColorTable("accent"))
    assert(theme.SetClassColor("accent", true) and theme.IsClassColor("accent") and ns.DB.theme.look == "midnight",
        "Class color did not turn on or detached the look")
    SameColor(theme.GetColorTable("accent"), classes.MAGE, "Class color did not paint the color")
    assert(theme.SetClassColor("accent", false) and ns.DB.theme.look == "midnight")
    SameColor(theme.GetColorTable("accent"), own, "turning Class color off did not bring the color back")
    assert(theme.SetClassColor("accent", true) and theme.ApplyPreset("midnightDark"))
    SameColor(theme.GetColorTable("accent"), classes.MAGE, "a palette change dropped the class color")
    local paletteAccent = ns.PresetOverrides.midnightDark.accent or ns.BaseColors.accent
    assert(theme.SetClassColor("accent", false))
    SameColor(theme.GetColorTable("accent"), paletteAccent, "off after a palette change did not show the palette color")
    assert(theme.SetClassColor("accent", true))
    -- SanitizeProfile keeps only keys the defaults name.
    assert(ns.Defaults.theme.classColors.accent == false, "profile copies would drop the class color")
    token = "DRUID"
    theme.GetPlayerClassColor(true)
    local reads = classReads
    theme.RefreshDynamicLook()
    SameColor(theme.GetColorTable("accent"), classes.DRUID, "login did not paint the current class")
    assert(classReads == reads and not theme.IsClassColor("border"), "login read the class again or flagged others")
    assert(theme.SetColor("accent", 0.1, 0.2, 0.3) and not theme.IsClassColor("accent"),
        "a picked color kept the class color")
    assert(theme.SetClassColor("border", true) and theme.ResetColors() and not theme.IsClassColor("border"),
        "Reset colors kept a class color")
    -- Reset colors ends on the palette of this client's own factory profile, like
    -- the Skinning page's resets: Forever Glass on Forever, Clean Modern on Retail.
    bundled = ns.CopyValue(ns.Defaults)
    assert(theme.StyleProfile(bundled, "foreverGlass"))
    local factory = ns.Database.CreateFactoryProfile().theme
    assert(factory.preset == ns.LookPresets[flavor == "Forever" and "foreverGlass" or "cleanModern"].palette)
    assert(theme.SetColor("accent", 0.1, 0.2, 0.3) and theme.ResetColors() and ns.DB.theme.preset == factory.preset,
        "Reset colors chose another palette than the client's factory")
    for key, color in pairs(factory.colors) do
        SameColor(ns.DB.theme.colors[key], color, flavor .. " reset " .. key .. " to another client's color")
    end
    assert(theme.SetClassColor("text", true) and theme.SetClassColor("text", false) and not theme.IsClassColor("text"))

    -- Cancelling the color picker on a class-colored token restores its Class color flag.
    assert(theme.ApplyLook("midnight"))
    assert(theme.SetClassColor("accent", true) and theme.IsClassColor("accent"))
    local savedAccent = ns.CopyValue(theme.GetColorTable("accent"))
    local savedPreset, savedLook, savedMicro = ns.DB.theme.preset, ns.DB.theme.look, ns.DB.icons.microMenu.preset
    assert(theme.SetColor("accent", 0.2, 0.4, 0.6, 1) and not theme.IsClassColor("accent"))
    assert(theme.RestoreColor("accent", savedAccent[1], savedAccent[2], savedAccent[3], savedAccent[4],
        savedPreset, savedLook, savedMicro, true))
    assert(theme.IsClassColor("accent"), "RestoreColor dropped Class color on color picker Cancel")
    assert(theme.SetClassColor("accent", false))

    -- A manual edit supersedes the class-color switch's saved preset.
    assert(theme.ApplyLook("midnight"))
    assert(theme.SetClassColor("microBarFill", true))
    assert(theme.SetColor("microIcon", .24, .33, .77, 1))
    assert(theme.SetClassColor("microBarFill", false))
    assert(ns.DB.icons.microMenu.preset == "custom", "old class toggle overwrote a newer manual color")

    -- Two Micro Bar class colors toggled off FIFO keep micro.preset custom until the last one turns off.
    assert(theme.ApplyLook("midnight") and ns.DB.icons.microMenu.preset == "modern")
    assert(theme.SetClassColor("microBarFill", true) and ns.DB.icons.microMenu.preset == "custom")
    assert(theme.SetClassColor("microIcon", true) and ns.DB.icons.microMenu.preset == "custom")
    assert(theme.SetClassColor("microBarFill", false))
    assert(ns.DB.icons.microMenu.preset == "custom",
        "turning off one Micro Bar class color restored micro.preset while another stayed class-colored")
    SameColor(theme.GetColorTable("microIcon"), classes.DRUID,
        "turning off microBarFill broke the remaining microIcon class color")
    assert(theme.SetClassColor("microIcon", false))
    assert(ns.DB.icons.microMenu.preset == "modern",
        "turning off the last Micro Bar class color did not restore micro.preset")

    -- Login and profile changes rebuild the colors of a dynamic look; the choices that keep the look stay as saved.
    assert(theme.ApplyLook("classColor") and theme.SetAppearance("flatBlizzardButtons", false)
        and theme.SetAppearance("iconBorderStyle", "theme"))
    local outline = { 0.83, 0.21, 0.11, 0.9 }
    theme.SetColor("windowOutline", unpack(outline))
    token = "WARRIOR"
    assert(theme.RefreshDynamicLook() and ns.DB.theme.look == "classColor", "Class Style was not refreshed")
    SameColor(theme.GetColorTable("accent"), classes.WARRIOR, "Class Style kept the previous class")
    assert(ns.DB.theme.flatBlizzardButtons == false and ns.DB.theme.iconBorderStyle == "theme",
        "login reset the button or item border choice made on Class Style")
    SameColor(theme.GetColorTable("windowOutline"), outline, "login reset the picked window outline color")
    theme.SetClassColor("windowOutline", true)
    theme.RefreshDynamicLook()
    SameColor(theme.GetColorTable("windowOutline"), classes.WARRIOR, "login dropped the outline's class color")
    theme.SetClassColor("windowOutline", false)
    SameColor(theme.GetColorTable("windowOutline"), outline, "login lost the outline color under the class color")
    assert(theme.ApplyLook("classColor") and ns.DB.theme.flatBlizzardButtons == true
        and ns.DB.theme.iconBorderStyle == "quality", "picking Class Style again did not install its own values")
    SameColor(theme.GetColorTable("windowOutline"), ns.BaseColors.windowOutline, "picking a look kept the old outline")

    -- The named Micro Bar style under a class color is saved with the profile: off brings it back after /reload too.
    local function Reload()
        ns.DB = ns.Database.SanitizeProfile(ns.DB)
        Load("Theme", ns)
        theme = ns.Theme
        theme.RefreshDynamicLook()
    end
    ns.MicroMenuSkin, ns.MicroMenuShared = {}, { Settings = function() return ns.DB.icons.microMenu end,
        RefreshAfterSetting = function() return true end }
    Load("../Adapters/MicroMenuSettings", ns)
    for _, pair in ipairs({
        { "midnight", "forever" }, { "classColor", "forever" }, { "midnight", "midnightDark" },
        { "foreverGlass", "modern" }, { "cleanModern", "modern" }, { "modernUI2010", "modern" }, { "classColor", "modern" },
    }) do
        local lookName, preset = unpack(pair)
        assert(theme.ApplyLook(lookName) and ns.MicroMenuSkin.ApplyPreset(preset))
        local bar = {}
        for key in pairs(ns.MicroColorSources) do bar[key] = ns.CopyValue(theme.GetColorTable(key)) end
        local function CheckBar(first, second)
            for key, color in pairs(bar) do
                local active = key == first or key == second
                local message = flavor .. " " .. lookName .. "/" .. preset .. ": unexpected color for " .. key
                local actual = theme.GetColorTable(key)
                assert(theme.IsClassColor(key) == active, message)
                SameColor(actual, active and classes.WARRIOR or color, message)
                if not active then assert(actual[4] == color[4], message) end
            end
        end
        assert(theme.SetClassColor("microIcon", true) and ns.DB.icons.microMenu.preset == "custom")
        CheckBar("microIcon")
        Reload()
        CheckBar("microIcon")
        assert(theme.SetClassColor("microBarBorder", true))
        CheckBar("microIcon", "microBarBorder")
        assert(theme.SetClassColor("microIcon", false))
        CheckBar("microBarBorder")
        assert(theme.SetClassColor("microBarBorder", false))
        assert(ns.DB.icons.microMenu.preset == preset, lookName .. ": the bar style under a class color was lost by /reload")
        CheckBar()
    end
    -- The Look page asks what a style installs with a bare profile (SkinningLooks AlreadyApplied): it gains no class colors.
    local probe = { theme = {}, geometry = {}, icons = { microMenu = {} } }
    assert(theme.StyleProfile(probe, "midnight") and probe.icons.microMenu.preset == "modern" and not probe.theme.classColorBase)
    -- A style keeps a Micro Bar class color like every other one, and its own bar style waits underneath.
    assert(theme.ApplyLook("midnight") and theme.SetClassColor("microIcon", true) and theme.SetClassColor("accent", true))
    assert(theme.ApplyLook("foreverGlass") and theme.IsClassColor("microIcon"))
    SameColor(theme.GetColorTable("accent"), classes.WARRIOR, "a style dropped the accent's class color")
    SameColor(theme.GetColorTable("microIcon"), classes.WARRIOR, "a style hid the icon's class color while its switch reads on")
    assert(theme.SetClassColor("microIcon", false) and ns.DB.icons.microMenu.preset == ns.LookPresets.foreverGlass.microStyle,
        "class color off did not bring the picked style's Micro Bar")
    -- Visual edits and leaving a waiting Blizzard layout end the waiting bar style; mere movement keeps it.
    assert(theme.ApplyLook("midnight") and ns.MicroMenuSkin.ApplyPreset("forever"))
    assert(theme.SetClassColor("microIcon", true) and ns.MicroMenuSkin.SetOption("normalOpacity", 0.51))
    assert(theme.GetColorTable("microIconHover") == ns.DB.theme.colors.microIconHover, "a visual edit kept the waiting palette")
    Reload()
    assert(theme.SetClassColor("microIcon", false))
    assert(ns.DB.icons.microMenu.preset == "custom" and math.abs(ns.DB.icons.microMenu.normalOpacity - 0.51) < 1e-6,
        "a visual edit under a class color revived the prior named Micro Bar style")
    assert(ns.MicroMenuSkin.ApplyPreset("blizzard") and theme.SetClassColor("microIcon", true))
    assert(ns.MicroMenuSkin.SetOption("layoutMode", "owned"))
    Reload()
    assert(theme.SetClassColor("microIcon", false))
    assert(ns.DB.icons.microMenu.preset == "custom" and ns.DB.icons.microMenu.layoutMode == "owned",
        "leaving Blizzard layout under a class color revived the Blizzard Micro Bar style")
    assert(ns.MicroMenuSkin.ApplyPreset("forever") and theme.SetClassColor("microIcon", true))
    assert(ns.MicroMenuSkin.SetOption("layoutX", 42) and ns.MicroMenuSkin.SetOption("scale", 1.1))
    Reload()
    assert(theme.SetClassColor("microIcon", false))
    assert(ns.DB.icons.microMenu.preset == "forever" and ns.DB.icons.microMenu.layoutX == 42,
        "moving or scaling the Micro Bar lost the waiting named style")
    assert(theme.SetClassColor("accent", true))
    -- A picked bar style paints its own colors, so it ends the bar's class colors (and no other).
    for name, pick in pairs({ forever = function() return ns.MicroMenuSkin.ApplyPreset("forever") end,
        [ns.Defaults.icons.microMenu.preset] = ns.MicroMenuSkin.ResetRecommended }) do
        assert(theme.SetClassColor("microIcon", true) and pick() and ns.DB.icons.microMenu.preset == name)
        assert(not theme.IsClassColor("microIcon"), name .. ": the class switch reads on under a bar style that hides it")
        assert(theme.IsClassColor("accent") and theme.MicroPresetBeforeClassColor() == "", name .. ": a bar style ended another color")
    end
    assert(theme.SetClassColor("accent", false))
    -- A look's own bar colors do not outlive a hand edit under the class color, as without one.
    assert(theme.ApplyLook("cleanModern"))
    local fill = ns.CopyValue(theme.GetColorTable("microBarFill"))
    assert(theme.SetClassColor("microIcon", true) and theme.SetAppearance("panelOpacity", 0.9))
    Reload()
    assert(theme.SetClassColor("microIcon", false))
    SameColor(theme.GetColorTable("microBarFill"), fill, "class color off flipped an edited Clean Modern bar to another palette")

    -- Character and Inspect headers read the fill synchronously from the color listener.
    C_Timer = { NewTimer = function() return { Cancel = Noop } end }
    Load("Registry", ns)
    Load("Theme", ns)
    theme = ns.Theme
    local registry, menu = ns.Registry, ns.MicroMenuSkin
    local notices, shown = 0
    registry.AddListener(menu, function(_, domain, key)
        if domain == "color" and key == "microBarFill" then
            notices, shown = notices + 1, theme.GetColor("microBarFill")
        end
    end)
    local function CheckHeader(count, step)
        registry.FlushStartupLayout()
        assert(notices == count and shown == theme.GetColor("microBarFill"), flavor .. ": stale or redundant header on " .. step)
        notices = 0
    end
    for _, look in ipairs({ "midnight", "foreverGlass" }) do
        assert(theme.ApplyLook(look) and menu.ApplyPreset("forever"))
        registry.FlushStartupLayout()
        notices, shown = 0, theme.GetColor("microBarFill")
        assert(theme.SetClassColor("microIcon", true))
        CheckHeader(0, "class on")
        local changes = look == "midnight" and 1 or 0
        local saved = ns.CopyValue(ns.DB.theme.colors.microIconHover)
        local preset = ns.DB.theme.preset
        assert(theme.SetColor("microIconHover", .1, .2, .3, .4))
        CheckHeader(changes, "picker")
        assert(theme.SetColor("microIconHover", .2, .2, .3, .4))
        CheckHeader(0, "picker drag")
        assert(theme.RestoreColor("microIconHover", saved[1], saved[2], saved[3], saved[4], preset, look, "custom", false, "forever"))
        CheckHeader(changes, "cancel")
        assert(menu.SetOption("normalOpacity", .51))
        CheckHeader(changes, "opacity")
        assert(menu.SetOption("normalOpacity", .52))
        CheckHeader(0, "opacity drag")
        assert(theme.SetClassColor("microIcon", false))
        CheckHeader(0, "class off")
    end
end

print("Class Style: login, profile/installer, 13 classes, Micro Bar switches and cached reads passed")
