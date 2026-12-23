local root = assert(arg and arg[1], "suite root missing"):gsub("\\", "/")
-- Blizzard writes the opacity of a nameplate's unit frame itself. CompactUnitFrame_OnEvent (Blizzard_UnitFrame/Shared/
-- CompactUnitFrame.lua) calls CompactUnitFrame_UpdateCenterStatusIcon after UNIT_FLAGS, UNIT_PHASE and UNIT_CTR_OPTIONS, and its
-- last line is frame:SetAlpha(CompactUnitFrame_GetRangeAlpha(frame)): 1 for every nameplate, whose option tables have
-- fadeOutOfRange = false, and 0.5 for a raid frame out of range. A plate the Suite fades or hides keeps the Suite's opacity.
-- Skin.lua and the files that own the opacity are the real ones and run through their own events on both clients.
local support = dofile(root .. "/tools/tests/suite_test_support.lua")

local function Same(actual, wanted, label)
    if type(actual) == "number" and math.abs(actual - wanted) < .001 then return end
    error(label .. ": opacity " .. tostring(actual) .. ", wanted " .. wanted, 2)
end

local function Region(parent)
    local region = { alpha = 1, writes = 0, scale = 1, shown = true, parent = parent }
    function region:GetAlpha() return self.alpha end
    function region:SetAlpha(value)
        assert(not self.denied, "a restricted frame was written")
        self.alpha, self.writes = value, self.writes + 1
    end
    function region:GetScale() return self.scale end
    function region:SetScale(value) self.scale = value end
    function region:IsProtected() return false end
    function region:CanBeAccessedInContext() return not self.denied end
    function region:IsShown() return self.shown end
    function region:Show() self.shown = true end
    function region:Hide() self.shown = false end
    function region:SetShown(value) self.shown = value end
    function region:GetVertexColor() return 1, 1, 1, 1 end
    function region:GetTextColor() return 1, 1, 1, 1 end
    function region:GetFrameLevel() return 1 end
    function region:GetFont() return "font", 10, "" end
    function region:CreateTexture() return Region(self) end
    function region:CreateFontString() return Region(self) end
    for method in ("SetPoint ClearAllPoints SetAllPoints SetSize SetWidth SetHeight SetColorTexture SetTexture SetAtlas SetTexCoord " ..
        "SetVertexColor SetTextColor SetFontObject SetText SetFormattedText SetJustifyH SetDrawLayer SetFrameLevel SetPointsOffset SetFont " ..
        "SetShadowColor SetShadowOffset SetTextHeight SetBlendMode HookScript"):gmatch("%S+") do
        region[method] = function() end
    end
    return region
end

-- A nameplate module without a part in the opacity: not in use, its methods do nothing.
local function Neighbour()
    return setmetatable({ inUse = false }, { __index = function(_, key)
        if key:match("^%u") then return function() end end
    end })
end

local function Fixture(isForever)
    local combat, target, health, secretHealth, range = false, false, 1, false, nil
    -- A secret number or boolean: the Suite may only hand it on, the test sees what the client would draw.
    local secrets = setmetatable({}, { __mode = "k" })
    local function Secret(value)
        local secret = setmetatable({}, { __lt = function() error("secret comparison") end, __mul = function() error("secret arithmetic") end })
        secrets[secret] = { value }
        return secret
    end
    local function Open(value) if secrets[value] then return secrets[value][1] end return value end

    Enum = { GameRule = {}, LuaCurveType = { Step = 1 } }
    C_GameRules = { IsGameRuleActive = function() return false end }
    C_CVar = { GetCVar = function() return "1" end, GetCVarBool = function() return false end }
    C_Spell = { EnableSpellRangeCheck = function() end, DoesSpellExist = function() return true end,
        GetOverrideSpell = function(spell) return spell end, IsSpellInRange = function() return range end }
    C_CurveUtil = { CreateCurve = function()
        local curve = { points = {} }
        function curve:SetType() end
        function curve:AddPoint(x, y) self.points[#self.points + 1] = { x, y } end
        return curve
    end }
    UnitHealthPercent = function(_, _, curve)
        local result
        for _, point in ipairs(curve.points) do if health >= point[1] then result = point[2] end end
        return secretHealth and Secret(result) or result
    end
    PixelUtil = { SetPoint = function(region, ...) region:SetPoint(...) end }
    UnitIsPlayer, UnitReaction = function() return false end, function() return 2 end
    UnitExists = function(unit) return unit == "nameplate1" or unit == "target" and target end
    UnitIsUnit = function(unit, other) return target and unit == "nameplate1" and other == "target" end
    UnitThreatSituation, UnitAffectingCombat = function() end, function() return false end
    UnitIsDead, UnitIsTapDenied, UnitCanAttack = function() return false end, function() return false end, function() return true end
    UnitClassification, UnitLevel, UnitEffectiveLevel = function() return "normal" end, function() return 80 end, function() return 80 end
    IsInInstance = function() return false, "none" end
    local installed = 0
    hooksecurefunc = function(owner, method, callback)
        if type(owner) ~= "table" then owner, method, callback = _G, owner, method end
        local original = assert(owner[method], "no function " .. tostring(method))
        if method == "CompactUnitFrame_UpdateCenterStatusIcon" then installed = installed + 1 end
        owner[method] = function(...) original(...) callback(...) end
    end
    CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
    CompactUnitFrame_UpdateName = function() end
    CompactUnitFrame_UpdateCenterStatusIcon = function(frame) -- Blizzard's own code may write every frame
        frame.alpha = frame.fadeOutOfRange and .5 or 1
    end
    NamePlateUnitFrameMixin = { ApplyFrameOptions = function() end, UpdateShowOnlyName = function() end }

    local module
    local NS = {
        Client = { isMainline = true, isForever = isForever, requiresQuantityTag = not isForever or nil, IsAddOnLoaded = function() return false end },
        Text = function(text) return text end, IsSecret = function(value) return secrets[value] ~= nil end,
        Public = function(value) return value == nil or secrets[value] == nil end,
        Finite = function(value) return type(value) == "number" and value == value end,
        IsCombatLocked = function() return combat end, Safety = { IsForbidden = function() return false end },
        InCombat = function(event)
            if event == "PLAYER_REGEN_DISABLED" then return true end
            if event == "PLAYER_REGEN_ENABLED" then return false end
            return combat
        end,
        SyncFriendlyNameplates = function() end, CharacterData = {}, PublicText = tostring, ReadText = tostring,
        RGB = function(hex) return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 end,
        HostBridge = { NameFormatter = function() end, HasFriendlyNPCColor = function() return false end, NameplateRoleHex = function() end,
            NPCNameColor = function() return .1, .8, .3 end, Namespace = function() end, BossTargetIndicator = function() end },
    }
    NS.Number = NS.Finite
    local S = setmetatable({ Install = function(_, built) module = built end, instances = {}, NameplateUnit = { nameplate1 = true },
        NameplateUnits = { "nameplate1" }, Dispatch = function(callback, ...) return callback(...) end,
        CreateFrame = CreateFrame, SetNativeSpellRange = function() end }, { __index = NS })
    NS.Suite = S
    for _, file in ipairs({ "SuiteCatalog", "NameplateStyle", "NameplateExtensions", "NameplateAuraDisplay", "Catalog/Nameplates" }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))("MSUF_Suite", NS)
    end
    support.NameplateKinds(root, NS)
    local private = { NS = NS, Suite = S }
    for neighbour in ("Layout Roles Text Power Threat CastTime KickReady CVars Auras AuraColors Selection Mouseover Decor AuraDisplay " ..
        "ExtensionText Status EasyFeatures SlantedHealth Textures NameText PersonalDisplay CastAppearance"):gmatch("%S+") do
        private[neighbour] = Neighbour()
    end
    private.Roles.allowedFor, private.Text.sharedBy, private.Selection.highlights = {}, {}, {}
    private.Text.styles = setmetatable({}, { __index = function() return { size = 10 } end })
    private.SlantedHealth.BindVisual = function() return true end
    for _, file in ipairs({ "Modes", "Geometry", "Level", "FriendlyNames", "ExtensionLayout", "ExtensionEffects", "Extensions", "SkinListeners",
        "HealthAppearance", "PlateVisualState", "Skin" }) do
        assert(loadfile(root .. "/MSUF_Suite_Nameplates/" .. file .. ".lua"))("MSUF_Suite_Nameplates", private)
    end

    NamePlateSetupOptions = { useClassicHealthBar = false, unitNameAnchorStyle = 1, horizontalScale = 1, verticalScale = 1,
        levelIconWidth = 15, levelIconHeight = 15, levelFontHeight = 10, healthBarHeight = 20 }
    local uf = Region()
    function uf:SetAlphaFromBoolean(value, yes, no) self:SetAlpha(Secret(Open(value) and Open(yes) or Open(no))) end
    uf.UpdateShowOnlyName, uf.ApplyFrameOptions, uf.optionTable = function() end, function() end, {}
    uf.isFriend, uf.isPlayer = false, false
    for part in ("name LevelFrame HealthBarsContainer CastBarsContainer AurasFrame RaidTargetFrame ClassificationFrame PlayerLevelDiffFrame " ..
        "WidgetContainer"):gmatch("%S+") do uf[part] = Region(uf) end
    local bar = Region(uf.HealthBarsContainer)
    bar.barTexture = Region(bar)
    function bar:GetStatusBarTexture() return self.barTexture end
    uf.HealthBarsContainer.healthBar, uf.healthBar = bar, bar
    uf.CastBarsContainer.castBar = Region(uf.CastBarsContainer)
    local plate = { unitToken = "nameplate1", UnitFrame = uf }
    C_NamePlate = { GetNamePlates = function() return uf.unit and { plate } or {} end,
        GetNamePlateForUnit = function(unit) return uf.unit and (unit == uf.unit or unit == "target" and target) and plate or nil end }

    local events, defaults = {}, {}
    for key, rule in pairs(NS.SuiteCatalog.nameplates.rules) do defaults[key] = rule.default end
    defaults.enabled = true
    module.config, module.active = support.NameplateConfig(NS, defaults), true
    module.context = { Event = function(_, event, callback) events[event] = callback end,
        RemoveEvent = function(_, event) events[event] = nil end, After = function() end, Cancel = function() end,
        Coalesce = function() return { Request = function() end, Cancel = function() end } end }
    module:Enable()

    local fixture = { module = module, uf = uf }
    function fixture.Opacity() return Open(uf.alpha) end
    function fixture.Send(event, ...) if events[event] then events[event](module, event, ...) end end
    function fixture.Show(values)
        local config = {}
        for key, value in pairs(defaults) do config[key] = value end
        for key, value in pairs(values) do config[key] = value end
        module.config = support.NameplateConfig(NS, config)
        module:Refresh()
        uf.unit, uf.alpha = "nameplate1", 1
        fixture.Send("NAME_PLATE_UNIT_ADDED", "nameplate1")
    end
    function fixture.Remove()
        fixture.Send("NAME_PLATE_UNIT_REMOVED", "nameplate1")
        uf.unit = nil
    end
    -- One change of the mob's flags. The client does not promise an order between Blizzard's frame and the Suite's listener.
    function fixture.Flags(suiteFirst)
        if suiteFirst then fixture.Send("UNIT_FLAGS", "nameplate1") end
        CompactUnitFrame_UpdateCenterStatusIcon(uf)
        if not suiteFirst then fixture.Send("UNIT_FLAGS", "nameplate1") end
    end
    function fixture.Combat(value)
        if value then fixture.Send("PLAYER_REGEN_DISABLED") end
        combat = value
        if not value then fixture.Send("PLAYER_REGEN_ENABLED") end
    end
    function fixture.Health(value, secret) health, secretHealth = value, secret end
    function fixture.Target(value, inRange)
        target, range = value, inRange
        if secrets[inRange] == nil and inRange ~= nil then range = Secret(inRange) end
        fixture.Send("PLAYER_TARGET_CHANGED")
    end
    function fixture.Installed() return installed end
    function fixture.SecretFrame()
        secrets[uf] = { true }
        CompactUnitFrame_UpdateCenterStatusIcon(uf)
        secrets[uf] = nil
    end
    return fixture
end

for _, isForever in ipairs({ false, true }) do
    local client = isForever and "Forever" or "Mainline"
    local f = Fixture(isForever)
    local function Kept(values, wanted, label)
        f.Show(values)
        Same(f.Opacity(), wanted, client .. " " .. label .. ", plate appears")
        for _, suiteFirst in ipairs({ false, true }) do
            f.Flags(suiteFirst)
            Same(f.Opacity(), wanted, client .. " " .. label .. ", the mob's flags changed" .. (suiteFirst and " (Suite first)" or ""))
        end
    end

    -- Without a fade the Suite neither watches nor writes the opacity.
    f.Show({})
    f.Flags()
    assert(f.Installed() == 0 and f.uf.writes == 0, client .. ": a plate without an opacity setting was watched or written")
    f.Remove()

    -- Load conditions and the fade out of combat follow the player's combat, not the mob's.
    for _, case in ipairs({ { 0, "hide out of combat", { enemyHideOutOfCombat = true } },
        { .5, "fade out of combat", { enemyFadeOutOfCombat = true } } }) do
        Kept(case[3], case[1], case[2])
        f.Combat(true)
        Same(f.Opacity(), 1, client .. " " .. case[2] .. ", in combat")
        f.Flags()
        Same(f.Opacity(), 1, client .. " " .. case[2] .. ", flags changed in combat")
        f.Combat(false)
        Same(f.Opacity(), case[1], client .. " " .. case[2] .. ", combat ended")
        f.Flags()
        Same(f.Opacity(), case[1], client .. " " .. case[2] .. ", the mob runs home")
        f.Remove()
    end

    -- A switched-off plate type stays hidden while the other hostile type is on.
    Kept({ enemySkinEnabled = false }, 0, "enemy nameplates off")
    f.Remove()

    -- "Show only below 100% health": the client answers with a secret number in most fights.
    for _, secret in ipairs({ false, true }) do
        f.Health(1, secret)
        Kept({ enemyShowWhenInjured = true }, 0, "full health, secret " .. tostring(secret))
        f.Health(.4, secret)
        f.Send("UNIT_HEALTH", "nameplate1")
        f.Flags()
        Same(f.Opacity(), 1, client .. " injured, secret " .. tostring(secret))
        f.Remove()
    end
    f.Health(1, false)

    -- The target's range is a secret boolean; the opacity goes through SetAlphaFromBoolean.
    f.Show({ enemyRangeEnabled = true, enemyRangeSpell = 100, enemyRangeAlpha = 40 })
    f.Target(true, false)
    Same(f.Opacity(), .4, client .. " target out of range")
    f.Flags()
    Same(f.Opacity(), .4, client .. " target out of range, the mob's flags changed")
    f.Target(false)
    f.Remove()

    -- Raid and party frames share Blizzard's function and keep its value.
    local raid = Region()
    raid.fadeOutOfRange = true
    f.Show({ enemyHideOutOfCombat = true })
    CompactUnitFrame_UpdateCenterStatusIcon(raid)
    assert(raid.alpha == .5 and raid.writes == 0, client .. ": a raid frame out of range was written")

    -- A frame the client holds back is left alone and gets its opacity with the plates held back in combat.
    f.uf.denied = true
    f.Flags()
    Same(f.Opacity(), 1, client .. " restricted frame")
    f.uf.denied = nil
    f.Combat(false)
    Same(f.Opacity(), 0, client .. " restricted frame after combat")

    local oldWrites = f.uf.writes
    f.uf.denied = true
    f.Remove()
    f.uf.denied = nil
    CompactUnitFrame_UpdateCenterStatusIcon(f.uf)
    assert(f.Opacity() == 1 and f.uf.writes == oldWrites, client .. ": the native hook wrote a released, previously restricted plate")
    f.Combat(false)
    f.Show({ enemyHideOutOfCombat = true })
    oldWrites = f.uf.writes
    f.SecretFrame()
    assert(f.Opacity() == 1 and f.uf.writes == oldWrites, client .. ": the native hook touched a secret frame")
    f.Flags()
    Same(f.Opacity(), 0, client .. " plate after the frame is public again")

    -- A released plate belongs to Blizzard again: a pooled frame without a unit and every frame once the module is off.
    f.Remove()
    local writes = f.uf.writes
    f.Flags()
    assert(f.Opacity() == 1 and f.uf.writes == writes, client .. ": a released plate was written")
    f.Show({ enemyHideOutOfCombat = true })
    Same(f.Opacity(), 0, client .. " plate before the module stops")
    f.module.active = false
    f.module:Disable()
    writes = f.uf.writes
    f.Flags()
    assert(f.Opacity() == 1 and f.uf.writes == writes, client .. ": the stopped module wrote an opacity")
    assert(f.Installed() == 1, client .. ": the opacity watch was installed " .. f.Installed() .. " times")
end
print("suite nameplates native opacity contract ok")
