local root = assert(arg[1]):gsub("\\", "/")
local plateSupport = dofile(root .. "/tools/tests/suite_test_support.lua")
local host = plateSupport.HostRoot(root)
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local ClientWorld = assert(loadfile(host .. "/tools/tests/client_world.lua"))()
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local secret = {}
    local isPlayer, tapped, classSecret = false, false, false
    local classReads, playerClass = 0, "WARRIOR"
    local world = ClientWorld.New(host, flavor)
    world.env.issecretvalue = function(v) return rawequal(v, secret) end
    world.env.UnitExists = function(unit) return unit == "nameplate1" end
    world.env.UnitIsPlayer = function(unit) return unit == "player" or isPlayer end
    world.env.UnitIsTapDenied = function() return tapped end
    world.env.UnitReaction = function() return 3 end
    world.env.UnitCanAttack = function() return true end
    world.env.UnitClassification = function() return "normal" end
    local classColor = { r = .78, g = .61, b = .43 }
    world.env.RAID_CLASS_COLORS = { WARRIOR = classColor, MAGE = { r = .25, g = .78, b = .92 } }
    world.env.CUSTOM_CLASS_COLORS = false
    world.env.C_ClassColor = { GetClassColor = function() return classColor end }
    world.env.UnitClass = function(unit)
        if unit == "nameplate1" then
            classReads = classReads + 1
            if classSecret then return secret, secret, secret end
            return playerClass, playerClass, 1
        end
        return "Warrior", "WARRIOR", 1
    end
    world.env.MAX_BOSS_FRAMES = 5
    world:Boot()
    local mw = MenuWorld.Open(host, flavor, { open = false, world = world })
    local engine = assert(mw.core.HostAPI.GetNameFormatter(), "host name formatter is missing")
    local db = mw.M.EnsureDB()
    db.general.nameFormat, db.general.shortenNameMaxChars = "ABBREV_CUT", 14
    db.general.shortenNameClipSide, db.general.shortenNameShowDots = "RIGHT", false
    db.general.fontSize, db.general.fontShadowOpacity, db.general.fontShadowDistance = 19, .35, 2
    db.general.textBackdrop, db.general.nameColorMode = true, "CUSTOM"
    db.general.nameColorR, db.general.nameColorG, db.general.nameColorB = .2, .4, .6
    db.general.fontTextAlpha = .8
    -- This contract retains the optional version-1 legacy provider matrix.
    -- The standard native scope is covered by the real Fonts-page contract.
    local legacy = {}
    for key, value in pairs(engine) do if key ~= "Nameplates" then legacy[key] = value end end
    local formatCalls, format = 0, legacy.Format
    legacy.Format = function(...)
        formatCalls = formatCalls + 1
        return format(...)
    end
    local provider = legacy
    local combat, checks, reads, writes, hooks = false, 0, 0, 0, 0
    local finiteReads, bulkReads = 0, 0
    hasanysecretvalues = function(...)
        bulkReads = bulkReads + 1
        for i = 1, select("#", ...) do if rawequal(select(i, ...), secret) then return true end end
        return false
    end
    -- Count the simulated native predicate separately. Measure the actual
    -- platform validator without charging this fixture's counters to the addon.
    local savedSecret = issecretvalue
    issecretvalue = function(value)
        finiteReads = finiteReads + 1
        return rawequal(value, secret)
    end
    local platform = plateSupport.LoadPlatform(root)
    issecretvalue = savedSecret
    local S = {
        Public = function(v) return not rawequal(v, secret) end,
        Finite = platform.Finite,
        RGB = function(hex) return tonumber(hex:sub(1, 2), 16)/255, tonumber(hex:sub(3, 4), 16)/255,
            tonumber(hex:sub(5, 6), 16)/255 end,
        SetFont = function(label, ...) label:SetFont(...) end,
    }
    local NS = { Suite = S, RGB = S.RGB, Finite = S.Finite, HasSecretValues = platform.HasSecretValues,
        Client = { isForever = flavor == "Forever" }, NameplateStyle = { Font = function(key) return key end,
            FontFlags = function(value) return value == 2 and "THICKOUTLINE" or "OUTLINE" end, HasPlateSize = function() return false end },
        HostBridge = { NameFormatter = function() return provider end },
        Safety = { IsForbidden = function(f) checks = checks + 1 return f.forbidden == true end },
        IsSecret = function(v) return rawequal(v, secret) end,
        IsCombatLocked = function() return combat end }
    NS.NameplatePortableText = { Stored = function() end, Resolve = function() end }
    assert(loadfile(os.getenv("SUITE_NAME_TEXT_HELPER_OVERRIDE") or root .. "/MSUF_Suite/Core/NameplateText.lua"))("Suite", NS)
    plateSupport.NameplateKinds(root, NS)
    local function Views(config) return plateSupport.NameplateViews(NS, config) end
    local private = { NS = NS, FriendlyNames = { OwnsColor = function() return false end }, PlateScope = function(uf) return uf.scope or (uf.isFriend and "friendly" or "enemy") end, Layout = { NameLimits = function() end }, Suite = S, Mode = { LOOK_BLIZZARD = 2 } }
    local callback
    UnitIsPlayer, UnitPlayerControlled, UnitClass = world.env.UnitIsPlayer, world.env.UnitIsPlayer, world.env.UnitClass
    C_Secrets = { ShouldUnitIdentityBeSecret = function() return classSecret end }
    RAID_CLASS_COLORS = world.env.RAID_CLASS_COLORS
    hooksecurefunc = function(name, fn)
        assert(name == "CompactUnitFrame_UpdateName")
        callback, hooks = fn, hooks + 1
    end
    assert(loadfile(os.getenv("SUITE_NAME_FORMAT_OVERRIDE") or root .. "/MSUF_Suite_Nameplates/NameText.lua"))("Nameplates", private)
    local Names = private.NameText
    local config = { enemy = true, friendly = true, nameFormattingEnabled = true }
    local module = { active = true, config = config, pendingPlates = {}, activeUnits = {} }
    Names.Bind(module)
    local label = { value = "Ravenous Twilight Shadowcaster", r = .9, g = .7, b = .5, a = 1, shown = true }
    function label:GetText() reads = reads + 1 return self.value end
    function label:SetText(v) writes = writes + 1 self.value = v end
    function label:GetTextColor() reads = reads + 1 return self.r, self.g, self.b, self.a end
    function label:SetTextColor(r,g,b,a) writes = writes + 1 self.r,self.g,self.b,self.a = r,g,b,a or 1 end
    function label:IsShown() reads = reads + 1 return self.shown end
    label.IsForbidden = NS.Safety.IsForbidden
    function label:IsProtected() return self.protected == true end
    local uf = { name = label }
    uf.IsForbidden = NS.Safety.IsForbidden
    function uf:IsProtected() return self.protected == true end
    module.activeUnits.nameplate1 = uf
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.value == "Ravenous Twilight Shadowcaster", "shortening changed a readable name")
    assert(label.r == .2 and label.g == .4 and label.b == .6 and label.a == .8, "Shared custom name color was not inherited: " .. tostring(label.r) .. "," .. tostring(label.g) .. "," .. tostring(label.b) .. "," .. tostring(label.a))
    local shared = NS.NameplateText.Shared(config)
    assert(shared.fontSize == 19 and shared.fontShadowAlpha == .35 and shared.fontShadowX == 2,
        "Shared typography getter differs from unit configuration")
    config.enemyNameColorEnabled, config.enemyNameColor = true, "00ff00"
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.g == 1 and label.a == .8, "local RGB override dropped Shared opacity")
    config.enemyNameColorEnabled = false
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    local out = label.value
    reads, writes, checks = 0, 0, 0
    for i = 1, 10000 do Names.Apply(uf, "enemy", "nameplate1") end
    assert(reads == 0 and writes == 0 and checks == 0, "warm skin passes perform native name work")
    local function Native(text)
        label.value, label.r, label.g, label.b, label.a = text, .9, .7, .5, 1
        callback(uf)
    end
    Native("Ancient Twilight Archmage")
    assert(label.value == "Ancient Twilight Archmage", "a readable native repaint was rewritten")
    assert(formatCalls == 0, "readable names reached the host formatter")
    local warmFormats = formatCalls
    for _ = 1, 1000 do Native("Ancient Twilight Archmage") end
    assert(formatCalls == warmFormats, "identical native name resets repeatedly called the host formatter")
    assert(label.value == "Ancient Twilight Archmage", "warm native reset changed a readable name")
    combat, uf.protected = true, true
    Native("Ancient Twilight Sorcerer")
    assert(module.pendingPlates[uf], "protected native update was not queued")
    combat, uf.protected = false, false
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.value == "Ancient Twilight Sorcerer" and Names.states[uf].raw == label.value and label.r == .2,
        "protected replay lost the native name or failed to repaint its color")
    Native("Ancient Twilight Archmage")
    module.activeUnits.nameplate1 = {}
    Native("Unmapped Native")
    assert(label.value == "Unmapped Native" and label.r == .9, "native hook repainted an unmapped plate")
    module.activeUnits.nameplate1 = uf
    Native("Ancient Twilight Archmage")
    label.shown = false
    callback(uf)
    label.shown = true
    config.nameTextUseCustomSettings = true
    config.enemyNameFormat, config.enemyNameMaxChars = 2, 7
    config.enemyNameNoEllipsis = true
    config.enemyNameColorEnabled, config.enemyNameColor = true, "00ff00"
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.value == "Ancient Twilight Archmage" and label.g == 1, "the shortening setting altered readable text or suppressed color")
    config.enemyNameFormat, config.enemyNameMaxChars = 4, 5
    config.enemyNameClipSide, config.enemyNameNoEllipsis = 2, false
    config.enemyNameMaxWidth = 81
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.value == "Ancient Twilight Archmage", "legacy options rewrote a readable name")
    do
        assert(Names.limits.enemy.pixels == 30, "retired fixed width replaced the five-character width estimate")
        local limit = Names.limits.enemy
        Native(secret)
        assert(Names.limits.enemy == limit and rawequal(label.value, secret), "a secret name changed the width setting or was rewritten")
        Native("Ancient Twilight Archmage")
        assert(Names.limits.enemy == limit and label.value == "Ancient Twilight Archmage", "a public name changed the width setting or was rewritten")
        config.enemyNameFormat = 3
        Names.Configure(Views(config))
        assert(not Names.limits.enemy, "word abbreviation unexpectedly set a name width")
        config.enemyNameFormat = 4
        Names.Configure(Views(config))
    end
    label.shown = false
    callback(uf)
    config.nameFormattingEnabled, config.enemyNameColorEnabled = false, false
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.value == "Ancient Twilight Archmage" and label.r == .9, "disabled options failed to restore the native baseline")
    reads, writes, checks = 0, 0, 0
    for i = 1, 10000 do Names.Apply(uf, "enemy", "nameplate1") end
    assert(reads == 0 and writes == 0 and checks == 0, "disabled retained states perform native work")
    label.shown = true
    config.nameFormattingEnabled, config.enemyNameColorEnabled = true, true
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    label.shown, label.value = false, secret
    callback(uf)
    config.nameFormattingEnabled, config.enemyNameColorEnabled = false, false
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    assert(rawequal(label.value, secret) and Names.states[uf].raw == nil, "restoration overwrote/cached a hidden secret name")
    label.shown = true
    config.nameFormattingEnabled = true
    Names.Configure(Views(config))
    Native(secret)
    assert(Names.states[uf].unit == "nameplate1" and Names.states[uf].raw == nil, "secret lost the public unit mapping")
    Native("Old Native Name")
    assert(label.value == "Old Native Name", "recovery rewrote the readable name")
    combat, uf.protected = true, true
    module.activeUnits.nameplate1 = nil
    Names.Release(uf)
    assert(Names.states[uf].unit == nil and Names.states[uf].raw == nil, "protected release retained old identity")
    label.value, label.r, label.g, label.b = "New Native Wizard", .9, .7, .5
    combat, uf.protected = false, false
    module.activeUnits.nameplate1 = uf
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.value == "New Native Wizard", "pooled same-token reuse repainted the old name")
    config.enemyNameColorEnabled = true
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    module.config.enemy = false
    Native("Unskinned Enemy")
    assert(label.value == "Unskinned Enemy" and label.r == .9, "native hook repainted a disabled side")
    Names.Apply(uf, "enemy", "nameplate1")
    config.enemyNameColorEnabled = false
    module.config.enemy = true
    provider = nil
    Names.Configure(Views(config))
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.value == "Unskinned Enemy", "old host changed an unformatted native name")
    assert(Names.limits.enemy.pixels == 30, "native clipping requires a host text formatter")
    config.enemyNameColorEnabled = true
    Names.Configure(Views(config))
    Native("Old Host Color")
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.value == "Old Host Color" and label.g == 1, "old host color support depends on the formatter")
    provider = legacy
    Names.Configure(Views(config))
    label.value, label.r, label.g, label.b, label.a = "Restricted Color", secret, .7, .5, 1
    callback(uf)
    assert(rawequal(label.r, secret), "a restricted native color was overwritten")
    Native("Warm Native Input")
    Native("Warm Native Input")
    local function Allocation()
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for i = 1, 1000 do Native("Warm Native Input") end
        local delta = collectgarbage("count") - before
        collectgarbage("restart")
        return delta
    end
    local allocated = math.min(Allocation(), Allocation())
    assert(allocated < .05, "repeated native names allocated " .. allocated .. " KB")
    assert(hooks == 1, "name posthook installed more than once")
    provider, config.nameTextUseCustomSettings, config.enemyNameColorEnabled = engine, false, false
    config.enemyNameColorEnabled, config.enemyNameColor = true, "00ff00"
    config.neutralNameColorEnabled, config.neutralNameColor = true, "ffff00"
    config.friendlyNameColorEnabled, config.friendlyNameColor = true, "ff00ff"
    config.friendly = true
    Names.Configure(Views(config))
    uf.scope = "neutral"
    Names.Apply(uf, "enemy", "nameplate1", "neutralNpc")
    assert(label.r == 1 and label.g == 1 and label.b == 0, "neutral plate inherited the enemy name color")
    Native("Neutral Native Repaint")
    assert(label.r == 1 and label.g == 1 and label.b == 0, "native repaint lost the neutral override")
    uf.scope = "enemy"
    Names.Apply(uf, "enemy", "nameplate1", "enemyNpc")
    assert(label.r == 0 and label.g == 1 and label.b == 0, "reaction change did not repaint the name")
    uf.scope = "neutral"
    Names.Apply(uf, "friendly", "nameplate1", "neutralNpc")
    assert(label.r == 1 and label.g == 1 and label.b == 0, "a friendly-routed neutral inherited the friendly color")
    uf.scope = "friendlyNpc"
    Names.Apply(uf, "friendly", "nameplate1", "friendlyNpc")
    assert(label.r == 1 and label.g == 0 and label.b == 1, "friendly override did not follow a recycled nameplate")
    config.enemyNameColorEnabled, config.neutralNameColorEnabled, config.friendlyNameColorEnabled = false, false, false
    local stored = config.enemyNameMaxChars
    db.general.nameFormat = "ABBREV_SHORT"
    assert(NS.NameplateText.InheritedValue(config, "enemyNameFormat") == 4)
    assert(NS.NameplateText.InheritedValue(config, "enemyNameMaxChars") == 10)
    assert(NS.NameplateText.InheritedValue(config, "enemyNameClipSide") == 1)
    assert(NS.NameplateText.InheritedValue(config, "enemyNameNoEllipsis") == true)
    assert(config.enemyNameMaxChars == stored, "showing Shared values rewrote local overrides")
    db.general.nameFormat = "ABBREV_CUT"
    db.general.nameColorMode, db.general.nameClassColor = "CLASS", true
    db.general.npcNameRed, db.general.nameNpcClassColor, db.general.npcColorMode = false, false, "reaction"
    local colors = engine.Shared({})
    local r,g,b = engine.SampleColor({ MSUFSpec = colors, _msufPortraitSampleClass = "WARRIOR" }, "enemy")
    assert(r == colors.textColor.r and g == colors.textColor.g and b == colors.textColor.b,
        "NPC sample inherited the player-only class color")
    db.general.npcColorMode, db.general.npcTypeColorText, db.general.npcTypeTarget = "type", true, false
    colors = engine.Shared({})
    assert(colors.key == "nameplates" and colors.text.npcColorMode == "type" and colors.text.npcTypeColorText,
        "Shared NPC type policy was not compiled for its independent nameplate scope")
    local er,eg,eb = mw.core.UFText.NPCColor("npcCaster")
    r,g,b = engine.SampleColor({ MSUFSpec = colors }, "enemy")
    assert(r == er and g == eg and b == eb, "NPC type sample differs from the core palette")
    assert(colors.text.tapDeniedGray == (mw.core.Client.SupportsTapDenied == true), "client tagged-mob policy was lost")
    db.general.tapDeniedGray = false
    assert(engine.Shared({}).text.tapDeniedGray == false, "tagged-mob opt-out was lost")
    config.nameTextUseCustomSettings, config.nameFormattingEnabled = false, true
    isPlayer = true
    Names.Begin(uf)
    Names.Configure(Views(config))
    Native("Player Example")
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.r == .78 and label.g == .61 and label.b == .43, "Shared player class color was not applied: " .. tostring(label.r) .. "," .. tostring(label.g) .. "," .. tostring(label.b))
    local beforeClassReads = classReads
    local beforeFinite = finiteReads
    for _ = 1, 1000 do Native("Player Example") end
    assert(classReads == beforeClassReads and label.r == .78, "warm class tint resolved the same public player again")
    assert(finiteReads == beforeFinite, "warm native RGBA was validated one channel at a time")
    label.value, label.g = "Player Example", secret
    callback(uf)
    assert(Names.states[uf].r == nil, "newly restricted RGBA retained the previous baseline")
    Native("Player Example")
    assert(Names.states[uf].g == .7 and label.r == .78, "public RGBA failed to recover")
    Native("Ada")
    local beforeWrites = writes
    for _ = 1, 100 do callback(uf) end
    assert(writes == beforeWrites, "a public name with the correct class color repeated native writes")
    db.classColors.WARRIOR = { r = .3, g = .5, b = .7 }
    mw.core.UF.Config.RefreshSettingsCache()
    Native("Player Example")
    assert(classReads > beforeClassReads and label.r == .3, "cached class tint survived a palette edit")
    db.classColors.WARRIOR = nil
    mw.core.UF.Config.RefreshSettingsCache()
    Native("Player Example")
    assert(label.r == .78, "class tint did not return after the palette reset")
    classSecret = true
    Native("Player Example")
    assert(label.r ~= .78, "an unchanged public name reused a newly restricted class tint")
    classSecret = false
    Native("Player Example")
    assert(label.r == .78, "the public class tint did not recover after restrictions")
    Names.Release(uf)
    Names.Begin(uf)
    playerClass = "MAGE"
    Native("Player Example")
    Names.Apply(uf, "enemy", "nameplate1")
    assert(label.r == .25, "a recycled same-name unit inherited the previous class tint")
    playerClass = "WARRIOR"
    isPlayer = false
    Names.Begin(uf)
    Names.Configure(Views(config))
    Native("NPC Example")
    Names.Apply(uf, "enemy", "nameplate1")
    local state = Names.states[uf]
    local kind = mw.core.UFText.UnitNPCKind(state, "nameplate1", state.MSUFSpec, true)
    er,eg,eb = mw.core.UFText.NPCColor(kind)
    assert(label.r == er and label.g == eg and label.b == eb and kind ~= nil,
        "Shared NPC type color was not applied to the live nameplate")
    -- A target change produced 129 name callbacks, 85 of them full NPC tints.
    -- Each native refresh can reset the same color while the name stays secret.
    do
        combat = true
        local other = {}
        local function Burst()
            for i = 1, 129 do
                if i <= 85 then Native(secret) else callback(other) end
            end
        end
        Burst()
        local oldReads, oldWrites, singles, batches = reads, writes, finiteReads, bulkReads
        local vm, here = 0, debug.getinfo(Burst, "S").source
        debug.sethook(function()
            if debug.getinfo(2, "S").source ~= here then vm = vm + 1 end
        end, "", 1)
        Burst()
        debug.sethook()
        local function Growth()
            collectgarbage("collect")
            collectgarbage("stop")
            local before = collectgarbage("count")
            Burst()
            local growth = collectgarbage("count") - before
            collectgarbage("restart")
            return growth
        end
        singles, batches = finiteReads - singles, bulkReads - batches
        print(("NPC color burst %s: %d VM, %d scalar and %d grouped checks, %d reads, %d writes")
            :format(flavor, vm, singles, batches, reads - oldReads, writes - oldWrites))
        assert(rawequal(label.value, secret) and label.r == er and label.g == eg and label.b == eb,
            "a restricted NPC name lost its live type color")
        assert(writes - oldWrites == 85 and reads - oldReads == 340, "native NPC painting changed its readback or writes")
        local memory = math.min(Growth(), Growth())
        print(("NPC color burst %s: %.3f KiB"):format(flavor, memory))
        assert(memory < 1, "nameplate tint allocated during a repeat burst")
        assert(singles == 0 and batches <= 85 * 3, "NPC tint repeats per-channel secret checks")
        assert(vm < 62000, "NPC tint burst exceeded its Lua work budget")
        for _, invalid in ipairs({ secret, math.huge, -math.huge, 0 / 0, "0.5", false }) do
            for _, channel in ipairs({ "r", "g", "b", "a" }) do
                local before = writes
                label.r, label.g, label.b, label.a = .9, .7, .5, 1
                label[channel] = invalid
                callback(uf)
                assert(writes == before, "invalid " .. channel .. " was accepted on a restricted name")
                Native(secret)
                assert(label.r == er and label.g == eg and label.b == eb, "a public tint failed to recover")
            end
        end
        -- The native setter can store a slightly different result. Restore only
        -- what we actually painted, and only while our color still owns the label.
        local setter = label.SetTextColor
        function label:SetTextColor(red, green, blue, alpha)
            setter(self, red, green, blue, alpha)
            self.a = .875
        end
        Native(secret)
        label.SetTextColor = setter
        assert(label.a == .875 and state.paintA == .875, "lost native color readback")
        combat = false
        Names.Release(uf)
        assert(label.r == .9 and label.g == .7 and label.b == .5 and label.a == 1, "failed to restore a rounded tint")
        Names.Begin(uf)
        Native("NPC Example")
        Names.Apply(uf, "enemy", "nameplate1")
    end
    if mw.core.Client.SupportsTapDenied then
        tapped = true
        Names.Begin(uf)
        db.general.tapDeniedGray = true
        Names.Configure(Views(config))
        Native("Tagged Example")
        Names.Apply(uf, "enemy", "nameplate1")
        assert(label.r == .5 and label.g == .5 and label.b == .5, "Shared tagged-mob gray was lost")
        combat = true
        Native(secret)
        assert(label.r == .5 and label.g == .5 and label.b == .5, "lost tap color on a restricted name")
        tapped = false
        Native(secret)
        assert(label.r == er and label.g == eg and label.b == eb, "same baseline hid a tap change")
        tapped = true
        Native(secret)
        assert(label.r == .5 and label.g == .5 and label.b == .5, "same baseline retained a stale type color")
        tapped, combat = false, false
    end
    db.general.npcColorMode = "reaction"
    isPlayer, classSecret = true, true
    Names.Begin(uf)
    Names.Configure(Views(config))
    Native("Restricted Player")
    Names.Apply(uf, "enemy", "nameplate1")
    assert(S.Finite(label.r) and S.Finite(label.g) and S.Finite(label.b), "restricted class color escaped the engine safety policy")
    isPlayer, classSecret = false, false
    db.general.nameColorMode, db.general.npcColorMode = "CUSTOM", "reaction"
    assert(engine.Shared({}).text.npcTypeColorText == false, "custom name color lost precedence over NPC type")
    config.nameTextUseCustomSettings = true
    config.enemyNameFont, config.enemyNameSize, config.enemyTextOutline, config.enemyTextShadow = "Custom Face", 23, 2, true
    local ownStyle = NS.NameplateText.FontStyle(config, "enemy")
    assert(ownStyle.font == "Custom Face" and ownStyle.size == 23 and ownStyle.flags == "THICKOUTLINE" and ownStyle.shadow,
        "custom preview/runtime typography compiler differs")
    config.nameTextUseCustomSettings = false
    local sampleLook = NS.NameplateText.Compile(config, "friendly")
    local sample = NS.NameplateText.Sample("friendly")
    assert(sample == (flavor == "Forever" and "Alexandriana Brightwhisper" or "Alexandriana"))
    Names.Begin(uf)
    Names.Configure(Views(config))
    Native("Warm Native Input")
    Names.Apply(uf, "enemy", "nameplate1")
    Native("Warm Native Input")
    assert(math.min(Allocation(), Allocation()) < .05, "Shared color/name warm path allocates")
    -- The full-name no-write check exercises the legacy Suite settings.
    -- The native provider takes both formatting and color from the host scope.
    provider, config.nameTextUseCustomSettings, config.enemyNameFormat = legacy, true, 1
    Names.Configure(Views(config))
    Native("Unchanged Full Name")
    writes = 0
    Native("Unchanged Full Name")
    assert(writes == 0, "unchanged full names issue redundant native writes")
    NS.NameplateText.Paint(label, {}, sample, sampleLook)
    assert(label.value == sample, "readable preview was rewritten")
    print("PASS nameplate names " .. flavor .. ": Shared/local/color, native reset, secret recovery, disabled/warm 10000 zero native calls, pool and old-host parity")
end
