local root = assert(arg and arg[1], "suite root missing"):gsub("\\", "/")
-- Blizzard hangs the castbar of a nameplate on its spell icon (Blizzard_NamePlateCastingBar.lua, ApplyStyleAndAnchoring: icon on
-- the container, castbar BOTTOM on the icon's TOP). "Spell icon position" hangs the icon on the castbar instead, and the client
-- refuses the SetPoint that closes such a circle ("Cannot anchor to a region dependent on it"), which stops the whole module.
-- So every later layout pass (a setting, the end of a fight, a font color drag) starts from Blizzard's anchors again, and a
-- plate on the screen ends with the same anchors as a plate that appears with the same settings.
-- The nameplate module's own files run on plates with the client's anchor rules, in both clients and all castbar styles.
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
local step = "start"

local function DependsOn(region, other)
    if region == other then return true end
    for _, anchor in pairs(region.points) do
        if DependsOn(anchor[1], other) then return true end
    end
    return false
end

local function Region(name, parent)
    local region = { name_ = name, parent = parent, points = {}, dx = 0, dy = 0, alpha = 1, scale = 1, shown = true }
    -- SetPointsOffset moves the region on top of its anchors, ClearAllPoints drops anchors and move.
    function region:ClearAllPoints()
        assert(not self.denied, "a restricted region was written")
        self.points, self.dx, self.dy = {}, 0, 0
    end
    function region:SetPointsOffset(x, y) self.dx, self.dy = x, y end
    function region:SetPoint(point, owner, relative, x, y)
        assert(not self.denied, "a restricted region was written")
        if DependsOn(owner, self) then
            error(step .. ": Cannot anchor to a region dependent on it: " .. self.name_ .. ":SetPoint(" .. point .. ", " .. owner.name_ .. ")", 2)
        end
        self.points[point] = { owner, relative, x or 0, y or 0 }
    end
    function region:SetAllPoints(owner) self.points = { ALL = { owner or self.parent, "ALL", 0, 0 } } end
    function region:GetAlpha() return self.alpha end
    function region:SetAlpha(value) self.alpha = value end
    function region:GetScale() return self.scale end
    function region:SetScale(value) self.scale = value end
    function region:GetEffectiveScale() return 1 end
    function region:IsProtected() return false end
    function region:CanBeAccessedInContext() return not self.denied end
    function region:IsShown() return self.shown end
    function region:Show() self.shown = true end
    function region:Hide() self.shown = false end
    function region:SetShown(value) self.shown = value end
    function region:GetFrameLevel() return 1 end
    function region:GetFont() return "font", 10, "" end
    function region:GetVertexColor() return 1, 1, 1, 1 end
    function region:GetTextColor() return 1, 1, 1, 1 end
    function region:GetStatusBarTexture() return self.barTexture end
    function region:CreateTexture() return Region("texture", self) end
    function region:CreateFontString() return Region("text", self) end
    for method in ("SetSize SetWidth SetHeight SetColorTexture SetTexture SetAtlas SetTexCoord SetVertexColor SetTextColor SetFontObject " ..
        "SetText SetFormattedText SetJustifyH SetDrawLayer SetFrameLevel SetFont SetShadowColor SetShadowOffset SetTextHeight " ..
        "SetBlendMode HookScript SetMouseClickEnabled SetWordWrap SetMaxLines"):gmatch("%S+") do
        region[method] = function() end
    end
    return region
end

-- A nameplate module without a part in these anchors: not in use, its methods do nothing.
local function Neighbour()
    return setmetatable({ inUse = false }, { __index = function(_, key)
        if key:match("^%u") then return function() end end
    end })
end

local function No() return false end

local function Fixture(isForever)
    local combat, plates = false, {}
    Enum = { GameRule = {}, LuaCurveType = { Step = 1 } }
    C_GameRules = { IsGameRuleActive = No }
    C_CVar = { GetCVar = function() return "1" end, GetCVarBool = No }
    C_Spell = { EnableSpellRangeCheck = function() end, DoesSpellExist = function() return true end,
        GetOverrideSpell = function(spell) return spell end, IsSpellInRange = function() end }
    C_CurveUtil = { CreateCurve = function() return { SetType = function() end, AddPoint = function() end } end }
    GetCVarNumberOrDefault = function() return 0 end
    PixelUtil = { SetPoint = function(region, ...) region:SetPoint(...) end }
    UnitExists = function(unit) return plates[unit] ~= nil end
    UnitIsPlayer, UnitIsUnit, UnitAffectingCombat, UnitIsDead, UnitIsTapDenied, UnitIsGameObject, UnitIsFriend = No, No, No, No, No, No, No
    UnitThreatSituation, UnitReaction, UnitCanAttack = function() end, function() return 2 end, function() return true end
    UnitClassification, UnitLevel, UnitEffectiveLevel = function() return "normal" end, function() return 80 end, function() return 80 end
    IsInInstance = function() return false, "none" end
    hooksecurefunc = function(owner, method, callback)
        if type(owner) ~= "table" then owner, method, callback = _G, owner, method end
        local original = assert(owner[method], "no function " .. tostring(method))
        owner[method] = function(...) original(...) callback(...) end
    end
    CreateFrame = function(_, _, parent) return Region("Suite frame", parent) end
    CompactUnitFrame_UpdateName, CompactUnitFrame_UpdateCenterStatusIcon = function() end, function() end
    NamePlateUnitFrameMixin = { ApplyFrameOptions = function() end, UpdateShowOnlyName = function() end }
    NamePlateConstants = { NAMEPLATE_WIDTH = 230, CLASSIC_NAMEPLATE_WIDTH = 152, DEBUFF_PADDING_CVAR = "nameplateDebuffPadding" }

    local module
    local NS = {
        Client = { isMainline = true, isForever = isForever, requiresQuantityTag = not isForever or nil, IsAddOnLoaded = No },
        Text = function(text) return text end, IsSecret = No, Public = function() return true end,
        Finite = function(value) return type(value) == "number" and value == value end,
        IsCombatLocked = function() return combat end, Safety = { IsForbidden = No },
        InCombat = function(event)
            if event == "PLAYER_REGEN_DISABLED" then return true end
            if event == "PLAYER_REGEN_ENABLED" then return false end
            return combat
        end,
        SyncFriendlyNameplates = function() end, CharacterData = {}, PublicText = tostring, ReadText = tostring,
        RGB = function(hex) return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 end,
        HostBridge = { NameFormatter = function() end, HasFriendlyNPCColor = No, NameplateRoleHex = function() end,
            NPCNameColor = function() return .1, .8, .3 end, Namespace = function() end, BossTargetIndicator = function() end },
    }
    NS.Number = NS.Finite
    local S = setmetatable({ Install = function(_, built) module = built end, instances = {},
        NameplateUnit = { nameplate1 = true, nameplate2 = true, nameplate3 = true }, NameplateUnits = { "nameplate1", "nameplate2", "nameplate3" },
        Dispatch = function(callback, ...) return callback(...) end, SetNativeSpellRange = function() end }, { __index = NS })
    NS.Suite = S
    support.NameplateKinds(root, NS)
    NS.NameplatePortableText = { Stored = function() end, Resolve = function() end }
    for _, file in ipairs({ "SuiteCatalog", "NameplateStyle", "NameplateExtensions", "NameplateAuraDisplay", "NameplateText", "Catalog/Nameplates" }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))("MSUF_Suite", NS)
    end
    local private = { NS = NS, Suite = S }
    for neighbour in ("Roles Text Power Threat CastTime KickReady CVars Auras AuraColors Selection Mouseover Decor AuraDisplay ExtensionText " ..
        "Status EasyFeatures SlantedHealth Textures NameText PersonalDisplay CastAppearance"):gmatch("%S+") do
        private[neighbour] = Neighbour()
    end
    private.Roles.allowedFor, private.Text.sharedBy, private.Selection.highlights = {}, {}, {}
    private.Text.styles = setmetatable({}, { __index = function() return { size = 10 } end })
    private.SlantedHealth.BindVisual = function() return true end
    private.NameText.Configure = function() private.Layout.NameLimits() end -- the width of a name follows its font
    for _, file in ipairs({ "Modes", "Geometry", "PlateAnchors", "Layout", "Level", "FriendlyNames", "ExtensionLayout", "ExtensionEffects", "Extensions",
        "SkinListeners", "HealthAppearance", "PlateVisualState", "Skin" }) do
        assert(loadfile(root .. "/MSUF_Suite_Nameplates/" .. file .. ".lua"))("MSUF_Suite_Nameplates", private)
    end

    local setup = { useClassicHealthBar = false, useClassicCastBar = false, spellNameInsideCastBar = false, unitNameAnchorStyle = 1,
        horizontalScale = 1, verticalScale = 1, insetWidth = 12, castBarToHealthBarSpacing = 2, healthBarHeight = 20, castBarHeight = 10,
        castIconWidth = 13, castIconHeight = 12, castBarBorderWidth = 128, castBarBorderHeight = 31, levelIconWidth = 15, levelIconHeight = 15,
        levelFontHeight = 10, playerLevelDiffWidth = 28, healthBarToNameAboveSpacing = 2 }
    NamePlateSetupOptions = setup

    -- Blizzard_NamePlateUnitFrame.lua UpdateAnchors and NamePlateCastingBarMixin:ApplyStyleAndAnchoring, the parts the Suite moves.
    local function UpdateAnchors(uf)
        local container, health, cast = uf.CastBarsContainer, uf.HealthBarsContainer, uf.CastBarsContainer.castBar
        container:ClearAllPoints()
        container:SetPoint("BOTTOMLEFT", uf, "BOTTOMLEFT", setup.insetWidth, 0)
        container:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -setup.insetWidth, 0)
        for _, part in ipairs({ cast, cast.Border, cast.BorderShield, cast.CastTargetNameText, cast.Icon, cast.Text }) do part:ClearAllPoints() end
        if setup.useClassicCastBar then
            cast:SetPoint("TOPLEFT", container, "TOPLEFT", 20.75, .5)
            cast:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -3.5, .5)
            cast.Icon:SetPoint("CENTER", cast.Border, "LEFT", 11.5, 0)
            cast.Text:SetPoint("TOPLEFT", cast, "TOPLEFT", 0, -1)
            cast.Text:SetPoint("BOTTOMRIGHT", cast, "BOTTOMRIGHT", 0, -1)
            cast.CastTargetNameText:SetPoint("TOPRIGHT", cast, "BOTTOMRIGHT", 0, 0)
            cast.Border:SetPoint("CENTER", container, "CENTER", 0, 0)
        else
            if setup.spellNameInsideCastBar then
                cast:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
                cast:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
                cast.Icon:SetPoint("LEFT", cast, "LEFT", 0, 0)
            else
                cast.Icon:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 0, 0)
                cast:SetPoint("BOTTOM", cast.Icon, "TOP", 0, 0)
                cast:SetPoint("LEFT", container, "BOTTOMLEFT", 0, 0)
                cast:SetPoint("RIGHT", container, "BOTTOMRIGHT", 0, 0)
            end
            cast.Text:SetPoint("LEFT", cast.Icon, "RIGHT", 2, 0)
            cast.CastTargetNameText:SetPoint("LEFT", cast.Text, "RIGHT", 2, 0)
            cast.CastTargetNameText:SetPoint("RIGHT", cast, "RIGHT", -4, 0)
            cast.BorderShield:SetPoint("RIGHT", cast.Icon, "RIGHT", 0, 0)
        end
        health:ClearAllPoints()
        health:SetPoint("BOTTOMLEFT", container, "TOPLEFT", 0, setup.castBarToHealthBarSpacing)
        -- Neither of Forever's level anchors is RIGHT, so UpdateAnchors leaves the full width on both clients.
        health:SetPoint("BOTTOMRIGHT", container, "TOPRIGHT", 0, setup.castBarToHealthBarSpacing)
        uf.name:ClearAllPoints()
        uf.name:SetPoint("BOTTOMLEFT", health, "TOPLEFT", 0, setup.healthBarToNameAboveSpacing)
        uf.name:SetPoint("RIGHT", health, "RIGHT", 0, 0)
        uf.RaidTargetFrame:ClearAllPoints()
        uf.RaidTargetFrame:SetPoint("RIGHT", health, "LEFT", 0, 0)
    end

    local events, defaults = {}, {}
    for key, rule in pairs(NS.SuiteCatalog.nameplates.rules) do defaults[key] = rule.default end
    defaults.enabled = true
    C_NamePlate = { GetNamePlateForUnit = function(unit) return plates[unit] end, GetNamePlates = function()
        local list = {}
        for _, plate in pairs(plates) do list[#list + 1] = plate end
        return list
    end }
    module.config, module.active = support.NameplateConfig(NS, defaults), true
    module.context = { Event = function(_, event, callback) events[event] = callback end,
        RemoveEvent = function(_, event) events[event] = nil end, After = function() end, Cancel = function() end,
        Coalesce = function() return { Request = function() end, Cancel = function() end } end }
    module:Enable()

    local fixture = { module = module, setup = setup }
    local function Send(event, ...) if events[event] then events[event](module, event, ...) end end
    function fixture.Set(values)
        local config = {}
        for key, value in pairs(defaults) do config[key] = value end
        for key, value in pairs(values) do config[key] = value end
        module.config = support.NameplateConfig(NS, config)
        module:Refresh()
    end
    -- A frame the client has just built, with Blizzard's anchors and no unit yet.
    function fixture.Frame()
        local uf = Region("UnitFrame")
        for part in ("name LevelFrame HealthBarsContainer CastBarsContainer AurasFrame RaidTargetFrame ClassificationFrame PlayerLevelDiffFrame " ..
            "WidgetContainer"):gmatch("%S+") do uf[part] = Region(part, uf) end
        local bar, cast = Region("healthBar", uf.HealthBarsContainer), Region("castBar", uf.CastBarsContainer)
        bar.barTexture, uf.HealthBarsContainer.healthBar, uf.healthBar, uf.CastBarsContainer.castBar = Region("fill", bar), bar, bar, cast
        for part in ("Icon Text Border BorderShield CastTargetNameText"):gmatch("%S+") do cast[part] = Region(part, cast) end
        bar:SetAllPoints(uf.HealthBarsContainer)
        uf.PlayerLevelDiffFrame.shown = false
        uf.isFriend, uf.isPlayer, uf.showOnlyName, uf.optionTable = false, false, false, {}
        uf.UpdateAnchors, uf.UpdateShowOnlyName, uf.ApplyFrameOptions = UpdateAnchors, function() end, function() end
        uf:UpdateAnchors()
        return uf
    end
    function fixture.Add(unit, uf)
        uf = uf or fixture.Frame()
        uf.unit, plates[unit] = unit, { unitToken = unit, UnitFrame = uf }
        uf:UpdateAnchors()
        Send("NAME_PLATE_UNIT_ADDED", unit)
        return uf
    end
    function fixture.Remove(unit)
        local uf = plates[unit].UnitFrame
        Send("NAME_PLATE_UNIT_REMOVED", unit)
        plates[unit], uf.unit = nil, nil
        return uf
    end
    function fixture.Combat(value)
        if value then Send("PLAYER_REGEN_DISABLED") end
        combat = value
        if not value then Send("PLAYER_REGEN_ENABLED") end
    end
    return fixture
end

local function Anchors(uf)
    local cast, list = uf.CastBarsContainer.castBar, {}
    for _, region in ipairs({ cast, cast.Icon, cast.Text, cast.CastTargetNameText, uf.RaidTargetFrame, uf.HealthBarsContainer }) do
        for point, anchor in pairs(region.points) do
            list[#list + 1] = ("%s.%s on %s.%s %g %g"):format(region.name_, point, anchor[1].name_, anchor[2], anchor[3] + region.dx, anchor[4] + region.dy)
        end
    end
    table.sort(list)
    return table.concat(list, "\n")
end

local function Same(actual, wanted, label)
    if actual ~= wanted then error(label .. ", anchors:\n" .. actual .. "\nwanted:\n" .. wanted, 2) end
end

local STYLES = { { "name below the bar" }, { "name inside the bar", spellNameInsideCastBar = true }, { "classic", useClassicCastBar = true } }
-- "Spell icon position": 2 and 3 beside the castbar, 4 and 5 beside the health bar.
local PLACES = { [2] = { "Icon.RIGHT on castBar.LEFT", -3 }, [3] = { "Icon.LEFT on castBar.RIGHT", 3 },
    [4] = { "Icon.RIGHT on healthBar.LEFT", -3 }, [5] = { "Icon.LEFT on healthBar.RIGHT", 3 } }

for _, isForever in ipairs({ false, true }) do
    for _, style in ipairs(STYLES) do
        local f = Fixture(isForever)
        local client = (isForever and "Forever, " or "Mainline, ") .. style[1]
        f.setup.spellNameInsideCastBar, f.setup.useClassicCastBar = style.spellNameInsideCastBar == true, style.useClassicCastBar == true
        local blizzard = Anchors(f.Frame())
        local function New()
            local anchors = Anchors(f.Add("nameplate3"))
            f.Remove("nameplate3")
            return anchors
        end
        local live = f.Add("nameplate1")
        local function Settings(label, values)
            step = client .. ", " .. label
            f.Set(values)
            Same(Anchors(live), New(), step .. ": the plate on the screen differs from a new one")
        end

        -- The raid marker's own places survive a pass in the same way: a font color drag and the end of a fight.
        for place = 2, 5 do
            local values = { enemyRaidRelativeAnchor = place, enemyRaidIconOffsetX = 5, enemyCastWidthDelta = -20 }
            Settings("raid marker position " .. place, values)
            local expected = Anchors(live)
            f.module:RefreshTextColors(true)
            Same(Anchors(live), expected, step .. ", font color drag")
            f.Combat(true)
            local added = f.Add("nameplate2")
            f.Combat(false)
            Same(Anchors(added), expected, step .. ", a fight ended")
            f.Remove("nameplate2")
        end

        for place = 2, 5 do
            local wanted, label = PLACES[place], "icon position " .. place
            Settings(label, { enemyCastIconRelativeAnchor = place })
            for x = 1, 2 do
                Settings(label .. " nudged by " .. x, { enemyCastIconRelativeAnchor = place, enemyCastIconOffsetX = x })
                local line = ("%s %g 0"):format(wanted[1], wanted[2] + x)
                assert(Anchors(live):find(line, 1, true), step .. ": the icon is not at " .. line .. "\n" .. Anchors(live))
            end
            Settings(label .. ", castbar width", { enemyCastIconRelativeAnchor = place, enemyCastWidthDelta = -20 })
            Settings(label .. ", castbar and text moved", { enemyCastIconRelativeAnchor = place, enemyCastWidthDelta = -20,
                enemyCastOffsetX = 4, enemyCastOffsetY = -2, enemyCastTextOffsetX = 5 })
            Settings(label .. ", another setting", { enemyCastIconRelativeAnchor = place, enemyCastWidthDelta = -20, enemyHealthWidthDelta = 10 })
            Settings("back to Blizzard's position, nudged", { enemyCastIconOffsetX = 2 })
            Settings(label .. " after the nudge", { enemyCastIconRelativeAnchor = place, enemyCastIconOffsetX = 2 })

            -- Blizzard lays the plate out again (its size or style options), also during a fight.
            local expected = Anchors(live)
            step = client .. ", " .. label .. ", Blizzard's layout"
            live:UpdateAnchors()
            Same(Anchors(live), expected, step)

            -- Plates that appear in a fight get their final layout when it ends.
            step = client .. ", " .. label .. ", a fight"
            f.Combat(true)
            local added = f.Add("nameplate2")
            live:UpdateAnchors()
            f.Combat(false)
            Same(Anchors(added), expected, step .. " ended: the plate added in it")
            Same(Anchors(live), expected, step .. " ended: the older plate")
            f.Add("nameplate2", f.Remove("nameplate2"))
            Same(Anchors(added), expected, step .. ": the plate's next unit")
            f.Remove("nameplate2")

            -- The font color picker lays out every plate at each step of a drag, without a settings change.
            step = client .. ", " .. label .. ", font color drag"
            for _ = 1, 2 do f.module:RefreshTextColors(true) end
            Same(Anchors(live), expected, step)

            -- A setting changed in a fight, and a castbar the client holds back during one pass.
            step = client .. ", " .. label .. ", nudged in a fight"
            f.Combat(true)
            f.Set({ enemyCastIconRelativeAnchor = place, enemyCastIconOffsetX = 7, enemyCastWidthDelta = 6 })
            f.Combat(false)
            Same(Anchors(live), New(), step)
            if not isForever then
                step = client .. ", " .. label .. ", castbar held back"
                local cast = live.CastBarsContainer.castBar
                expected, cast.denied, cast.Icon.denied, cast.Text.denied = Anchors(live), true, true, true
                f.module:RefreshTextColors(true)
                cast.denied, cast.Icon.denied, cast.Text.denied = nil, nil, nil
                f.Combat(false)
                Same(Anchors(live), expected, step)
                for _, child in ipairs({ cast.Icon, cast.Text }) do
                    child.denied = true
                    f.module:RefreshTextColors(true)
                    child.denied = nil
                    f.Combat(false)
                    Same(Anchors(live), expected, step .. ", one region restricted during release")

                    f.Set({})
                    child.denied = true
                    f.Set({ enemyCastIconRelativeAnchor = place, enemyCastIconOffsetX = 7, enemyCastWidthDelta = 6 })
                    child.denied = nil
                    f.Combat(false)
                    Same(Anchors(live), expected, step .. ", one region restricted during first placement")
                end
            end

            Settings(label .. " and the raid marker over the name", { enemyCastIconRelativeAnchor = place, enemyCastIconOffsetX = 3,
                enemyRaidRelativeAnchor = 4, enemyRaidIconOffsetX = 5 })
            Settings(label .. ", the raid marker back at its place", { enemyCastIconRelativeAnchor = place, enemyCastIconOffsetX = 3,
                enemyRaidIconOffsetX = 5 })

            step = client .. ", " .. label .. ", icon and marker back at Blizzard's places in a fight"
            f.Set({ enemyCastIconRelativeAnchor = place, enemyRaidRelativeAnchor = 4, enemyRaidIconOffsetX = 5, enemyCastTextOffsetX = 5 })
            f.Combat(true)
            f.Set({ enemyRaidIconOffsetX = 5, enemyCastTextOffsetX = 5 })
            f.Combat(false)
            Same(Anchors(live), New(), step)

            step = client .. ", " .. label .. ", enemy nameplates back to Blizzard"
            f.Set({ enemyCastIconRelativeAnchor = place, enemyCastIconOffsetX = 3, enemyCastWidthDelta = -20, look = 2 })
            Same(Anchors(live), blizzard, step)
        end
    end
end
print("suite nameplates moved icon contract ok")
