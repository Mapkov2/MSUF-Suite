-- Per-type nameplate size (*PlateSize):
--   1. Changing Nameplate size on Friendly (or any type) writes only that
--      type's *PlateSize key and never writes Blizzard's global nativeSize
--      or nameplateSize CVar.
--   2. Friendly Player Name-only (PaintPlain, CenterName ON and OFF) and
--      custom Name-only (Friendly NPC / Neutral / Enemy) scale font height
--      without inflating hidden bar/cast heights or shifting LEFT-aligned
--      names away from the unit; horizontal name span expands cleanly so
--      enlarged names never truncate.
--   3. Font scaling is continuous at plateSize == nativeSize (no jump or
--      size inversion when nativeSize ~= Medium) for custom/shared fonts
--      and native fallbacks; CastTextEnabled == false does not recolor
--      cast text under plateSize > 1.
--   4. Simultaneous Enemy, Neutral, Friendly, and Friendly NPC bar plates
--      render at distinct sizes (symmetric insets, bar/cast/icon heights,
--      fonts, cast-time sizes, level numbers, native aura rows, Classic
--      cast border width & height, Forever level anchors under Client
--      default, and Bar <-> Name-only transitions).
--   5. Blizzard look (look == 2), disabled side, and reset (plateSize == 1)
--      cleanly restore native geometry, auras, and fonts.
--   6. Options UI: Size has *PlateSize with inherited nativeSize label,
--      Stacking and distance keeps nativeSize as "Blizzard base size",
--      Copy copies *PlateSize across plate types, Look cards omit *PlateSize,
--      world names do not scale, and preview keeps Name-only anchored
--      while scaling bar plates per type.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local isForever = flavor == "Forever"

local function Near(a, b, tol)
    return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (tol or 1e-4)
end

-- =========================================================================
-- Part 1: Runtime contract (Retail / Forever, Modern & Classic)
-- =========================================================================
do
    local combat, styleVal, sizeCvar, cvarWrites = false, 0, "3", {}
    local sharedFontSpec = nil
    local NS = {
        Client = { isMainline = not isForever, isForever = isForever, requiresQuantityTag = not isForever },
        HasSecretValues = not isForever and function(a, b, c, d)
            return a == "secret" or b == "secret" or c == "secret" or d == "secret"
        end or nil,
        Public = function(v) return v ~= "secret" end,
        IsSecret = function(v) return v == "secret" end,
        Finite = function(v) return type(v) == "number" and v == v end,
        IsCombatLocked = function() return combat end,
        InCombat = function() return combat end,
        Safety = { IsForbidden = function(r) return r and r.forbidden == true end },
        HostBridge = {
            NameFormatter = function()
                if not sharedFontSpec then return nil end
                return { Nameplates = function() return sharedFontSpec end }
            end,
        },
        RGB = function() return 1, 1, 1 end,
        ResolveFont = function(key) return key and key ~= "" and key or "Fonts\\FRIZQT__.TTF" end,
        CaptureFriendlyNameplates = function() end,
        GroupActionsRestricted = function() return false end,
    }
    local S = {
        Public = NS.Public,
        Finite = NS.Finite,
        SetFont = function(region, face, height, flags) region:SetFont(face, height, flags) end,
        RestoreCVar = function(_, key) cvarWrites[#cvarWrites + 1] = { key, nil } end,
        ForgetCVar = function() end,
        CVarBaseline = function(_, _, cur) return cur end,
    }
    C_CVar = {
        GetCVar = function(name)
            if name == "nameplateStyle" then return tostring(styleVal) end
            if name == "nameplateSize" then return tostring(sizeCvar) end
            return "0"
        end,
        GetCVarBool = function(name)
            return name == "nameplateShowOnlyNameForFriendlyPlayerUnits"
        end,
    }
    PixelUtil = { SetPoint = function(region, ...) region:SetPoint(...) end }
    hooksecurefunc = function() end
    UnitIsGameObject = function() return false end
    UnitIsFriend = function(_, unit) return unit == "nameplate3" or unit == "nameplate4" end
    UnitIsPlayer = function(unit) return unit == "nameplate3" end
    UnitReaction = function(unit)
        if unit == "nameplate1" then return 2 end
        if unit == "nameplate2" then return 4 end
        return 5
    end
    UnitLevel = function() return 70 end
    UnitEffectiveLevel = function() return 70 end
    UnitIsWildBattlePet = function() return false end
    UnitIsBattlePetCompanion = function() return false end
    UnitCanAttack = function(_, unit) return unit == "nameplate1" or unit == "nameplate2" end
    UnitIsDead = function() return false end
    UnitIsTapDenied = function() return false end
    UnitExists = function() return true end
    UnitAffectingCombat = function() return false end
    UnitTreatAsPlayerForDisplay = function(unit) return unit == "nameplate3" end
    UnitInParty = function() return true end
    UnitInRaid = function() return false end
    UnitName = function(unit) return unit end
    C_PlayerInteractionManager = nil
    STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    GetMaxPlayerLevel = function() return 80 end

    local support = dofile(root .. "/tools/tests/suite_test_support.lua")
    support.NameplateKinds(root, NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("MSUF_Suite", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraDisplay.lua"))("MSUF_Suite", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateExtensions.lua"))("MSUF_Suite", NS)
    NS.NameplatePortableText = { Stored = function() end, Resolve = function() end }
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("MSUF_Suite", NS)

    local unitKinds = {}
    local private = {
        NS = NS,
        Suite = S,
        UnitKinds = unitKinds,
        Textures = { inUse = false },
        Extensions = { inUse = false, OnAnchors = function() end },
        Mouseover = { textInUse = false, Restore = function() end },
        NameText = { inUse = false, Suspend = function() end, Release = function() end,
            ColorOwnerChanged = function() end, CustomNameColor = function() end },
        Status = {},
        Roles = { inInstance = false },
        HookPlates = function() end,
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Modes.lua"))("MSUF_Suite_Nameplates", private)
    private.PlateScope = function(uf)
        local kind = unitKinds[uf]
        if kind == "friendlyPlayer" then return "friendly" end
        if kind == "friendlyNpc" then return "friendlyNpc" end
        if kind == "neutralNpc" then return "neutral" end
        return "enemy"
    end
    private.PlateConfig = function(uf) return NS.NameplateKinds.Views[private.PlateScope(uf)] end
    private.HealthNameOnly = function(uf) return uf.showOnlyName == true end
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Geometry.lua"))("MSUF_Suite_Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/PlateAnchors.lua"))("MSUF_Suite_Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Layout.lua"))("MSUF_Suite_Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Text.lua"))("MSUF_Suite_Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Level.lua"))("MSUF_Suite_Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/FriendlyNames.lua"))("MSUF_Suite_Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/CVars.lua"))("MSUF_Suite_Nameplates", private)

    local function FontString(face, height, flags, justify)
        local fs = {
            face = face or "Fonts\\FRIZQT__.TTF",
            size = height or 12,
            flags = flags or "OUTLINE",
            textHeight = height or 12,
            sr = 0.1, sg = 0.2, sb = 0.3, sa = 0.85,
            sx = 2, sy = -2,
            r = 1, g = 1, b = 1, a = 1,
            shown = true,
            justify = justify or "LEFT",
            points = {},
        }
        function fs:GetFont() return self.face, self.size, self.flags end
        function fs:SetFont(f, h, fl) self.face, self.size, self.flags = f, h, fl or "" end
        function fs:SetTextHeight(h) self.textHeight = h end
        function fs:GetShadowColor() return self.sr, self.sg, self.sb, self.sa end
        function fs:SetShadowColor(r, g, b, a) self.sr, self.sg, self.sb, self.sa = r, g, b, a end
        function fs:GetShadowOffset() return self.sx, self.sy end
        function fs:SetShadowOffset(x, y) self.sx, self.sy = x, y end
        function fs:GetTextColor() return self.r, self.g, self.b, self.a end
        function fs:SetTextColor(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a or 1 end
        function fs:GetVertexColor() return self.vr or 1, self.vg or 1, self.vb or 1, 1 end
        function fs:SetVertexColor(r, g, b) self.vr, self.vg, self.vb = r, g, b end
        function fs:GetAlpha() return self.alpha or 1 end
        function fs:SetAlpha(v) self.alpha = v end
        function fs:IsShown() return self.shown end
        function fs:Show() self.shown = true end
        function fs:Hide() self.shown = false end
        function fs:IsProtected() return false end
        function fs:CanBeAccessedInContext() return true end
        function fs:IsAnchoringRestricted() return false end
        function fs:GetEffectiveScale() return 1 end
        function fs:SetPoint(p, o, r, x, y) self.points[p] = { o, r, x, y } end
        function fs:ClearAllPoints() self.points = {} end
        function fs:SetPointsOffset(x, y) self.ox, self.oy = x, y end
        function fs:SetWidth(w) self.width = w end
        function fs:SetJustifyH(j) self.justify = j end
        function fs:GetJustifyH() return self.justify end
        function fs:SetText(t) self.text = t end
        function fs:GetText() return self.text or "" end
        return fs
    end

    local function Region()
        local r = { points = {}, scale = 1, alpha = 1, layer = 4, shown = true }
        function r:SetPoint(p, o, rel, x, y) self.points[p] = { o, rel, x, y } end
        function r:ClearAllPoints() self.points = {} end
        function r:SetHeight(h) self.height = h end
        function r:SetSize(w, h) self.width, self.height = w, h end
        function r:SetPointsOffset(x, y) self.ox, self.oy = x, y end
        function r:IsShown() return self.shown end
        function r:Show() self.shown = true end
        function r:Hide() self.shown = false end
        function r:IsProtected() return false end
        function r:CanBeAccessedInContext() return true end
        function r:GetScale() return self.scale end
        function r:GetEffectiveScale() return 1 end
        function r:SetScale(v) self.scale = v end
        function r:GetAlpha() return self.alpha end
        function r:SetAlpha(v) self.alpha = v end
        function r:GetFrameLevel() return self.layer end
        function r:SetFrameLevel(v) self.layer = v end
        function r:HookScript() end
        function r:CreateFontString() return FontString("Fonts\\FRIZQT__.TTF", 10, "") end
        return r
    end

    local function Plate(unit, kind, showOnlyName, nativeFontHeight)
        local uf = Region()
        uf.unit, uf.showOnlyName, uf.isPlayer = unit, showOnlyName, kind == "friendlyPlayer"
        uf.UpdateAnchors = function() end
        uf.name = FontString("Fonts\\FRIZQT__.TTF", nativeFontHeight or (isForever and 14 or 12), "OUTLINE",
            showOnlyName and "CENTER" or "LEFT")
        uf.HealthBarsContainer = Region()
        uf.HealthBarsContainer.healthBar = Region()
        local hb = uf.HealthBarsContainer.healthBar
        hb.Text = FontString("Fonts\\FRIZQT__.TTF", nativeFontHeight or 12, "OUTLINE")
        hb.LeftText = FontString("Fonts\\FRIZQT__.TTF", nativeFontHeight or 12, "OUTLINE")
        hb.RightText = FontString("Fonts\\FRIZQT__.TTF", nativeFontHeight or 12, "OUTLINE")
        uf.CastBarsContainer = Region()
        uf.CastBarsContainer.castBar = Region()
        local cb = uf.CastBarsContainer.castBar
        cb.Icon, cb.Border = Region(), Region()
        cb.Text = FontString("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
        cb.CastTargetNameText = FontString("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
        uf.PlayerLevelDiffFrame = Region()
        uf.PlayerLevelDiffFrame.shown = true
        uf.LevelFrame = Region()
        uf.AurasFrame = Region()
        uf.AurasFrame.BuffListFrame = Region()
        uf.AurasFrame.DebuffListFrame = Region()
        uf.AurasFrame.CrowdControlListFrame = Region()
        uf.AurasFrame.LossOfControlFrame = Region()
        unitKinds[uf] = kind
        return uf
    end

    local module = {
        active = true,
        config = {},
        activeUnits = {},
        units = {},
        roles = {},
        friendlyNames = {},
        levelLabels = {},
        nativeLevelAlphas = {},
        castTimes = {},
        pendingPlates = {},
        context = { CVar = function(_, k, v) cvarWrites[#cvarWrites + 1] = { k, v } end },
    }
    private.Layout.Bind(module, private.FriendlyNames.plain)
    private.Text.Bind(module)
    private.Level.Bind(module)
    private.FriendlyNames.Bind(module, function(uf)
        private.Layout.Restore(uf)
        private.FriendlyNames.plain[uf] = true
    end)

    local function ResetNative(uf, setup)
        local cast, health = uf.CastBarsContainer, uf.HealthBarsContainer
        cast:SetPoint("BOTTOMLEFT", uf, "BOTTOMLEFT", setup.insetWidth, 0)
        cast:SetPoint("BOTTOMRIGHT", uf, "BOTTOMRIGHT", -setup.insetWidth, 0)
        health:SetPoint("BOTTOMLEFT", cast, "TOPLEFT", 0, setup.castBarToHealthBarSpacing)
        health:SetPoint("BOTTOMRIGHT", cast, "TOPRIGHT", 0, setup.castBarToHealthBarSpacing)
        health:SetHeight(setup.healthBarHeight)
        cast:SetHeight(setup.castBarHeight + (setup.spellNameInsideCastBar and 0 or setup.castIconHeight))
        cast.castBar:SetHeight(setup.castBarHeight)
        cast.castBar.Icon:SetSize(setup.castIconWidth, setup.castIconHeight)
        cast.castBar.Border:SetSize(setup.castBarBorderWidth, setup.castBarBorderHeight)
        uf.AurasFrame.BuffListFrame.scale = 1
        uf.AurasFrame.DebuffListFrame.scale = 1
    end

    local function ConfigureAll(cfg, castStyles)
        module.config = cfg
        NS.NameplateKinds.Resolve(cfg)
        private.Layout.Configure(cfg)
        private.Text.Configure(cfg, castStyles)
        private.FriendlyNames.ConfigureNameOnly()
    end

    local nativeWidth = isForever and 190 or 230
    NamePlateConstants = isForever
        and { NAME_PLATE_WIDTH = 190, CLASSIC_NAME_PLATE_WIDTH = 152 }
        or { NAMEPLATE_WIDTH = 230, CLASSIC_NAME_PLATE_WIDTH = 152 }

    -- Scenario A: Global nativeSize = Large (4, scale 1.25). User changes ONLY friendlyPlateSize = Huge (6, scale 1.6).
    -- 1. Friendly Player Name-only grows smoothly (12 * 1.6 / 1.25 = 15px; at nativeSize = Large, plateSize = Large stays 12px!).
    -- 2. Friendly Player Name-only does NOT inflate CastBarsContainer/HealthBarsContainer height (0px vertical drift!)
    --    and expands its horizontal text span symmetrically around center (0px horizontal drift!).
    -- 3. Enemy and Neutral bars stay completely unchanged; nameplateSize CVar is NOT touched!
    sizeCvar = "3"
    local setupLarge = {
        horizontalScale = 1.25, verticalScale = 1.25, insetWidth = 12 * 1.25,
        castBarToHealthBarSpacing = 2 * 1.25, healthBarToNameAboveSpacing = 2 * 1.25,
        healthBarHeight = (isForever and 13 or 20) * 1.25,
        castBarHeight = (isForever and 6 or 10) * 1.25, castIconWidth = 12 * 1.25, castIconHeight = 12 * 1.25,
        castBarBorderWidth = 128 * 1.25, castBarBorderHeight = 31 * 1.25,
        playerLevelDiffWidth = 28, useClassicCastBar = false, useClassicHealthBar = false,
        spellNameInsideCastBar = false, unitNameAnchorStyle = 1,
    }
    NamePlateSetupOptions = setupLarge

    local enemyUF = Plate("nameplate1", "enemyNpc", false, isForever and 18 or 15)
    local neutralUF = Plate("nameplate2", "neutralNpc", false, isForever and 18 or 15)
    local friendlyUF = Plate("nameplate3", "friendlyPlayer", true, isForever and 18 or 15)
    local npcUF = Plate("nameplate4", "friendlyNpc", false, isForever and 18 or 15)
    for _, uf in ipairs({ enemyUF, neutralUF, friendlyUF, npcUF }) do
        module.activeUnits[uf.unit] = uf
        module.units[uf.HealthBarsContainer.healthBar] = uf.unit
        ResetNative(uf, setupLarge)
    end

    local cfg = {
        enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4,
        enemy = true, friendly = true,
        nativeSize = 4,
        enemyBarGeometry = 2, neutralBarGeometry = 2, friendlyBarGeometry = 2, friendlyNpcBarGeometry = 2,
        enemyPlateSize = 1, neutralPlateSize = 1, friendlyPlateSize = 1, friendlyNpcPlateSize = 1,
        enemyTextEnabled = true, enemyNameSize = 12,
        neutralTextEnabled = true, neutralNameSize = 12,
        friendlyTextEnabled = true, friendlyNameSize = 12, friendlyTextShadow = true, friendlyCenterName = true,
        friendlyNpcTextEnabled = true, friendlyNpcNameSize = 12,
        friendlyNamesOnly = 2, friendlyNPCs = 5,
    }

    if not isForever then
        local style = NS.NameplateStyle
        local measure, castSize, castWidth = style.PlateGeometry, style.CastDimensions, private.Geometry.CastWidthDelta
        local calculations, binding = 0, false
        local function Count(fn)
            return function(...)
                if binding then calculations = calculations + 1 end
                return fn(...)
            end
        end
        style.PlateGeometry, style.CastDimensions, private.Geometry.CastWidthDelta = Count(measure), Count(castSize), Count(castWidth)
        local function Bind(onlyName, unlocked, prepare)
            local frame = Plate("nameplate5", "enemyNpc", onlyName or false, 15)
            module.activeUnits[frame.unit] = frame
            ResetNative(frame, setupLarge)
            if prepare then prepare(frame.CastBarsContainer.castBar) end
            combat, binding = not unlocked, true
            private.Layout.Apply(frame, "enemy", "enemy")
            combat, binding = false, false
            module.activeUnits[frame.unit], module.pendingPlates[frame] = nil, nil
            return frame.CastBarsContainer.castBar, frame.HealthBarsContainer, frame
        end
        cfg.enemyCastHeight, cfg.enemyCastIconSize = 16, 16
        ConfigureAll(cfg)
        local bar, health = Bind()
        assert(bar.height == 16 and bar.Icon.width == 16 and health.height == 25)
        assert(calculations == 0, "fresh combat binding rebuilt prepared bar dimensions")
        do
            local reads = 0
            local function DenyText(cast)
                function cast.Text:IsProtected() reads = reads + 1 return true end
            end
            bar, health = Bind(false, false, DenyText)
            assert(reads == 0 and bar.height == 16 and bar.Icon.width == 16 and health.height == 25,
                "size-only binding inspected untouched cast text")
            cfg.enemyCastTextOffsetX = 3
            ConfigureAll(cfg)
            bar = Bind(false, false, DenyText)
            assert(reads == 1 and bar.height == setupLarge.castBarHeight, "text offset bypassed combat preflight")
            cfg.enemyCastTextOffsetX = nil
            ConfigureAll(cfg)
            bar = Bind(false, false, function(cast) function cast.Icon:IsProtected() return true end end)
            assert(bar.height == setupLarge.castBarHeight, "protected icon allowed a partial resize")
            local function DenyBorder(cast)
                function cast.Border:IsProtected() return true end
            end
            bar = Bind(false, false, DenyBorder)
            assert(bar.height == 16, "modern size pass inspected the unused border")
            setupLarge.useClassicCastBar = true
            ConfigureAll(cfg)
            bar = Bind(false, false, DenyBorder)
            assert(bar.height == setupLarge.castBarHeight, "protected classic border allowed a partial resize")
            setupLarge.useClassicCastBar = false
            ConfigureAll(cfg)
            local _, _, pool = Bind()
            local cast = pool.CastBarsContainer.castBar
            combat = true
            module.activeUnits[pool.unit] = pool
            local function Rebind()
                private.Layout.Restore(pool, true)
                ResetNative(pool, setupLarge)
                private.Layout.Apply(pool, "enemy", "enemy")
            end
            local read = cast.Icon.CanBeAccessedInContext
            function cast.Icon:CanBeAccessedInContext() return false end
            Rebind()
            assert(cast.height == setupLarge.castBarHeight, "recycled icon kept earlier access")
            setupLarge.verticalScale = 1
            Rebind()
            assert(cast.height == setupLarge.castBarHeight, "stale geometry bypassed protected icon preflight")
            setupLarge.verticalScale = 1.25
            cast.Icon.CanBeAccessedInContext = read
            function cast.Icon:GetEffectiveScale() return "secret" end
            Rebind()
            assert(cast.height == 16 and cast.Icon.width == 16, "unshifted icon required a readable scale")
            cfg.enemyCastTextOffsetX = 1
            ConfigureAll(cfg)
            Rebind()
            assert(cast.height == setupLarge.castBarHeight, "offset pass ignored an unreadable icon scale")
            combat = false
            private.Layout.Restore(pool, true)
            module.activeUnits[pool.unit], module.pendingPlates[pool] = nil, nil
            cfg.enemyCastTextOffsetX = nil
            ConfigureAll(cfg)
        end
        bar, health = Bind(false, true)
        assert(bar.height == 16 and bar.Icon.width == 16 and health.height == 25 and calculations == 0,
            "unlocked binding rebuilt prepared bar dimensions")
        cfg.enemyCastHeight, cfg.enemyCastIconSize = nil, nil
        for mode = 1, 3 do
            cfg.enemyCastWidthMode = mode
            ConfigureAll(cfg)
            bar, health = Bind()
            assert(bar.height == 12.5 and health.height == 25 and calculations == 0, "combat width mode " .. mode)
        end
        cfg.enemyCastWidthMode = nil
        ConfigureAll(cfg)
        -- Same setup table and size, different modern styles, even before CVAR_UPDATE arrives.
        styleVal = 2
        bar, health = Bind()
        assert(bar.height == 20 and health.height == 25, "modern cast height stayed stale")
        styleVal = 4
        bar, health = Bind()
        assert(bar.height == 20 and health.height == 12.5, "modern health height stayed stale")
        styleVal, setupLarge.verticalScale = 0, 1
        bar, health = Bind()
        assert(bar.height == 10 and health.height == 20, "in-place scale change stayed stale")
        assert(calculations > 0, "test missed the invalidated native setup")
        -- A stale plan must recover on the next unlocked pass even if the client
        -- changed the same table in place without another CVAR_UPDATE.
        local _, _, stale = Bind()
        private.Layout.Apply(stale, "enemy", "enemy")
        calculations = 0
        bar, health = Bind()
        assert(bar.height == 10 and health.height == 20 and calculations == 0, "stale geometry was not rebuilt")
        setupLarge.verticalScale = 1.25
        private.Layout.OnCVarUpdate(module, "CVAR_UPDATE", "nameplateSize")
        bar, health = Bind()
        assert(bar.height == 12.5 and health.height == 25 and calculations == 0, "size event missed the plan")
        cfg.enemyPlateSize = 6
        ConfigureAll(cfg)
        bar, health = Bind(true)
        assert(bar.height == 12.5 and health.height == 25 and calculations == 0, "name-only used the enlarged plate")
        bar, health = Bind()
        assert(bar.height == 16 and health.height == 32 and calculations == 0, "custom scale not prepared")
        local enlarged, enlargedHealth, sameFrame = Bind(false, true)
        cfg.enemyPlateSize = 1
        ConfigureAll(cfg)
        private.Layout.Apply(sameFrame, "enemy", "enemy")
        assert(enlarged.height == 12.5 and enlargedHealth.height == 25
            and sameFrame.CastBarsContainer.points.BOTTOMLEFT[3] == setupLarge.insetWidth,
            "a reused unlocked plate kept the enlarged dimensions")
        cfg.enemyBarGeometry, cfg.enemyCastHeight = 1, 16
        ConfigureAll(cfg)
        private.Layout.Apply(sameFrame, "enemy", "enemy")
        assert(enlarged.height == 16 and enlargedHealth.height == setupLarge.healthBarHeight
            and sameFrame.CastBarsContainer.points.BOTTOMLEFT[3] == setupLarge.insetWidth,
            "cast-only transition kept the previous inset")
        cfg.enemyBarGeometry, cfg.enemyCastHeight = 2, nil
        cfg.enemyCastOffsetX, cfg.enemyCastIconOffsetX, cfg.enemyCastTextOffsetX = 7, 3, 5
        cfg.enemyHealthHeightDelta = 2
        ConfigureAll(cfg)
        bar, health = Bind()
        assert(bar.ox == 7 and bar.Icon.ox == 10 and bar.Text.ox == 2 and health.height == 27,
            "outside icon offsets or health delta changed")
        setupLarge.spellNameInsideCastBar = true
        ConfigureAll(cfg)
        bar = Bind()
        assert(bar.ox == 7 and bar.Icon.ox == 3 and bar.Text.ox == 2, "inside icon offsets changed")
        setupLarge.spellNameInsideCastBar = false
        cfg.enemyPlateSize = 2
        setupLarge.useClassicCastBar, setupLarge.useClassicHealthBar, styleVal = true, true, 6
        ConfigureAll(cfg)
        bar, health = Bind()
        assert(Near(bar.Border.width, 128 * .8) and Near(bar.Border.height, 31 * .8) and calculations == 0,
            "classic border not prepared")
        assert(bar.ox == 7 and bar.Icon.ox == 3 and bar.Text.ox == 5, "classic icon offsets changed")
        cfg.enemyCastOffsetX, cfg.enemyCastIconOffsetX, cfg.enemyCastTextOffsetX = nil, nil, nil
        cfg.enemyHealthHeightDelta = nil
        setupLarge.verticalScale = "secret"
        bar, health = Bind()
        assert(bar.height == setupLarge.castBarHeight and health.height == setupLarge.healthBarHeight,
            "secret geometry was written")
        setupLarge.useClassicCastBar, setupLarge.useClassicHealthBar, styleVal = false, false, 0
        cfg.enemyPlateSize, setupLarge.verticalScale = 1, 1.25
        style.PlateGeometry, style.CastDimensions, private.Geometry.CastWidthDelta = measure, castSize, castWidth
    end

    -- Baseline Friendly Player Name-only position at friendlyPlateSize = 1 (Large)
    ConfigureAll(cfg)
    assert(private.FriendlyNames.PaintPlain(friendlyUF) == true)
    local baseNameY = friendlyUF.name.points.BOTTOMLEFT[4]
    local baseCastH = friendlyUF.CastBarsContainer.height
    local baseHealthH = friendlyUF.HealthBarsContainer.height
    local baseInset = friendlyUF.CastBarsContainer.points.BOTTOMLEFT[3]

    -- Continuity check: explicit friendlyPlateSize = 4 (Large == nativeSize) keeps 12px (zero jump!)
    cfg.friendlyPlateSize = 4
    ConfigureAll(cfg)
    assert(private.FriendlyNames.PaintPlain(friendlyUF) == true)
    assert(friendlyUF.name.size == 12, "Setting plateSize equal to nativeSize must keep custom font continuous (got " .. tostring(friendlyUF.name.size) .. ")")

    -- Now change Friendly to Huge (6): grows 12 -> 15px, keeps exact same Y and container heights (0px drift!), widens span symmetrically!
    cfg.friendlyPlateSize = 6
    ConfigureAll(cfg)
    cvarWrites = {}
    private.CVars.Apply(module)
    for _, write in ipairs(cvarWrites) do
        if write[1] == "nameplateSize" then
            assert(write[2] == "3", "friendlyPlateSize must never alter Blizzard global nameplateSize CVar")
        end
    end

    assert(private.FriendlyNames.PaintPlain(friendlyUF) == true, "Friendly name-only did not take PaintPlain")
    assert(friendlyUF.name.size == 15 and friendlyUF.name.textHeight == 15,
        "Friendly name-only did not scale 12px -> 15px for Huge on Large base (got " .. tostring(friendlyUF.name.size) .. ")")
    assert(Near(friendlyUF.CastBarsContainer.height, baseCastH)
        and Near(friendlyUF.HealthBarsContainer.height, baseHealthH)
        and Near(friendlyUF.CastBarsContainer.points.BOTTOMLEFT[3], baseInset),
        "Name-only plate inflated hidden bar/cast container heights or inset")
    assert(Near(friendlyUF.name.points.BOTTOMLEFT[4], baseNameY)
        and Near(friendlyUF.name.points.BOTTOMRIGHT[4], baseNameY),
        "Centered Friendly name-only drifted vertically when enlarged to Huge")
    local leftX, rightX = friendlyUF.name.points.BOTTOMLEFT[3], friendlyUF.name.points.BOTTOMRIGHT[3]
    assert(leftX < 4 and rightX > -4 and Near(leftX + rightX, 0),
        "Centered Friendly name-only did not expand symmetrically around center (left=" .. tostring(leftX) .. ", right=" .. tostring(rightX) .. ")")

    -- Friendly Player Name-only with CenterName OFF: still 0px vertical/horizontal drift and symmetric span!
    cfg.friendlyCenterName = false
    ConfigureAll(cfg)
    assert(private.FriendlyNames.PaintPlain(friendlyUF) == true)
    assert(Near(friendlyUF.CastBarsContainer.height, baseCastH)
        and Near(friendlyUF.HealthBarsContainer.height, baseHealthH),
        "Non-centered Friendly name-only inflated hidden container heights")
    local fitLeft, fitRight = friendlyUF.name.points.LEFT, friendlyUF.name.points.RIGHT
    assert(fitLeft and fitRight and fitLeft[3] < 0 and fitRight[3] > 0 and Near(fitLeft[3] + fitRight[3], 0)
        and fitLeft[4] == 0 and fitRight[4] == 0,
        "Non-centered Friendly name-only drifted or failed symmetric span")

    -- A player met during combat gets the same span at once: the text is already larger there.
    combat = true
    local lateUF = Plate("nameplate3", "friendlyPlayer", true, isForever and 18 or 15)
    module.activeUnits.nameplate3, module.units[lateUF.HealthBarsContainer.healthBar] = lateUF, "nameplate3"
    ResetNative(lateUF, setupLarge)
    lateUF.name:SetPoint("LEFT", lateUF.HealthBarsContainer, "LEFT", 4, 0)
    lateUF.name:SetPoint("RIGHT", lateUF.HealthBarsContainer, "RIGHT", -4, 0)
    assert(private.FriendlyNames.PaintPlain(lateUF) == true and lateUF.name.size == 15)
    assert(Near(lateUF.name.points.LEFT[3], fitLeft[3]) and Near(lateUF.name.points.RIGHT[3], fitRight[3]),
        "A larger names-only name met in combat kept the normal span (left=" .. tostring(lateUF.name.points.LEFT[3]) .. ")")
    combat = false
    module.pendingPlates[lateUF], module.units[lateUF.HealthBarsContainer.healthBar] = nil, nil
    module.activeUnits.nameplate3 = friendlyUF

    -- Paint Enemy and Neutral on the same configuration: both keep Large (1.25) bar geometry and unscaled 12px font!
    private.Layout.Apply(enemyUF, "enemy", "enemy")
    private.Text.Apply(enemyUF.name, private.Text.styles.enemy, private.Text.styles.enemy.size)
    private.Layout.Apply(neutralUF, "enemy", "neutral")
    private.Text.Apply(neutralUF.name, private.Text.styles.neutral, private.Text.styles.neutral.size)
    local expectedLargeInset = setupLarge.insetWidth + (nativeWidth * 1.25 - 230 * 1.25) / 2
    assert(Near(enemyUF.CastBarsContainer.points.BOTTOMLEFT[3], expectedLargeInset)
        and Near(enemyUF.HealthBarsContainer.height, 20 * 1.25)
        and enemyUF.name.size == 12,
        "Changing friendlyPlateSize altered Enemy nameplate dimensions or font")
    assert(Near(neutralUF.CastBarsContainer.points.BOTTOMLEFT[3], expectedLargeInset)
        and Near(neutralUF.HealthBarsContainer.height, 20 * 1.25)
        and neutralUF.name.size == 12,
        "Changing friendlyPlateSize altered Neutral nameplate dimensions or font")
    assert(enemyUF.AurasFrame.DebuffListFrame.scale == 1 and neutralUF.AurasFrame.DebuffListFrame.scale == 1,
        "Changing friendlyPlateSize altered Enemy/Neutral native aura scale")

    -- No size inversion when global nativeSize = Huge (6) and user shrinks Friendly to Large (4)
    cfg.nativeSize, cfg.friendlyPlateSize = 6, 4
    ConfigureAll(cfg)
    assert(private.Text.styles.friendly.size == 9,
        "Shrinking from Huge base to Large must shrink custom font (12 -> 9), got " .. tostring(private.Text.styles.friendly.size))
    cfg.nativeSize, cfg.friendlyPlateSize = 4, 6

    -- Switching friendlyTextEnabled OFF while friendlyPlateSize == 6:
    -- scales native fallback (12 Retail / 14 Forever -> 19 / 22) AND restores native shadow!
    cfg.friendlyTextEnabled = false
    ConfigureAll(cfg)
    assert(private.FriendlyNames.PaintPlain(friendlyUF) == true)
    local expectedNativeHuge = isForever and 22 or 19
    assert(friendlyUF.name.size == expectedNativeHuge and friendlyUF.name.textHeight == expectedNativeHuge,
        "Native text did not scale under friendlyPlateSize = Huge")
    assert(Near(friendlyUF.name.sr, 0.1) and Near(friendlyUF.name.sa, 0.85)
        and friendlyUF.name.sx == 2 and friendlyUF.name.sy == -2,
        "Switching from custom shadow to native scaled text did not restore original shadow")

    -- MSUF shared font also scales cleanly under friendlyPlateSize = Huge (13 * 1.6 / 1.25 = 17)
    sharedFontSpec = {
        font = "Fonts\\ARIALN.TTF", fontFlags = "OUTLINE", fontSize = 11, nameFontSize = 13,
        fontShadow = true, fontShadowAlpha = 0.8, fontShadowX = 1, fontShadowY = -1,
    }
    ConfigureAll(cfg)
    assert(private.FriendlyNames.PaintPlain(friendlyUF) == true)
    assert(friendlyUF.name.face == "Fonts\\ARIALN.TTF" and friendlyUF.name.size == 17,
        "Shared MSUF font did not scale under friendlyPlateSize = Huge (got " .. tostring(friendlyUF.name.size) .. ")")
    sharedFontSpec = nil

    -- Scenario B: Friendly NPC Name-only (LEFT-justified on Modern!) scales via friendlyNpcPlateSize
    -- WITHOUT shifting LEFT edge off the NPC or inflating hidden bar heights!
    cfg.friendlyTextEnabled = true
    cfg.friendlyPlateSize = 2
    cfg.friendlyNpcPlateSize = 6
    ConfigureAll(cfg)
    assert(private.FriendlyNames.ApplyNameOnly(npcUF, "nameplate4", nil, nil, "friendlyNpc") == true)
    private.Layout.Apply(npcUF, "friendly", "friendlyNpc")
    private.Text.Apply(friendlyUF.name, private.Text.styles.friendly, private.Text.styles.friendly.size)
    private.Text.Apply(npcUF.name, private.Text.styles.friendlyNpc, private.Text.styles.friendlyNpc.size)
    assert(friendlyUF.name.size == 8 and npcUF.name.size == 15,
        "Friendly player (Small=8) and Friendly NPC (Huge=15) did not scale independently")
    assert(Near(npcUF.CastBarsContainer.points.BOTTOMLEFT[3], expectedLargeInset)
        and Near(npcUF.CastBarsContainer.height, baseCastH)
        and Near(npcUF.HealthBarsContainer.height, baseHealthH),
        "Friendly NPC Name-only inflated or shifted hidden bar container when enlarged to Huge")
    assert(npcUF.name.points.LEFT and npcUF.name.points.LEFT[3] == 0
        and npcUF.name.points.RIGHT and npcUF.name.points.RIGHT[3] > 0,
        "LEFT-justified Friendly NPC Name-only shifted left instead of keeping LEFT pinned and extending RIGHT")

    -- CastTextEnabled == false with castStyle.textR does NOT recolor cast spell text under plateSize > 1
    cfg.friendlyNpcCastTextEnabled = false
    ConfigureAll(cfg, { friendlyNpc = { textR = 1, textG = 0, textB = 0, textA = 1 } })
    assert(private.Text.styles.friendlyNpcCast.enabled == true and private.Text.styles.friendlyNpcCast.keepShadow == true
        and private.Text.styles.friendlyNpcCast.spell == nil,
        "Disabled CastTextEnabled unexpectedly tinted cast spell text under plateSize > 1")

    -- Scenario C: Simultaneous Enemy = Huge (6), Neutral = Small (2) on global Medium (3)
    sizeCvar = "2"
    local setupMed = {
        horizontalScale = 1, verticalScale = 1, insetWidth = 12,
        castBarToHealthBarSpacing = 2, healthBarToNameAboveSpacing = 2,
        healthBarHeight = isForever and 13 or 20,
        castBarHeight = isForever and 6 or 10, castIconWidth = 12, castIconHeight = 12,
        castBarBorderWidth = 128, castBarBorderHeight = 31,
        playerLevelDiffWidth = 28, useClassicCastBar = false, useClassicHealthBar = false,
        spellNameInsideCastBar = false, unitNameAnchorStyle = 1,
    }
    NamePlateSetupOptions = setupMed
    private.Layout.Restore(enemyUF)
    private.Layout.Restore(neutralUF)
    ResetNative(enemyUF, setupMed)
    ResetNative(neutralUF, setupMed)
    cfg.nativeSize = 3
    cfg.enemyBarGeometry, cfg.neutralBarGeometry = 1, 1
    cfg.enemyPlateSize, cfg.neutralPlateSize = 6, 2
    cfg.enemyCastTimeSize, cfg.neutralCastTimeSize = 10, 10
    cfg.enemyLevelEnabled, cfg.enemyLevelSize, cfg.enemyLevelAppearance = true, 10, 1
    cfg.neutralLevelEnabled, cfg.neutralLevelSize, cfg.neutralLevelAppearance = true, 10, 1
    ConfigureAll(cfg)
    private.Layout.Apply(enemyUF, "enemy", "enemy")
    private.Layout.Apply(neutralUF, "enemy", "neutral")
    private.Level.Paint(enemyUF, "enemy", "nameplate1", NS.NameplateKinds.Views.enemy)
    private.Level.Paint(neutralUF, "enemy", "nameplate2", NS.NameplateKinds.Views.neutral)

    assert(enemyUF.CastBarsContainer.points.BOTTOMLEFT[3] < neutralUF.CastBarsContainer.points.BOTTOMLEFT[3],
        "Enemy Huge inset must be wider (smaller inset) than Neutral Small inset")
    assert(Near(enemyUF.HealthBarsContainer.height, setupMed.healthBarHeight * 1.6)
        and Near(neutralUF.HealthBarsContainer.height, setupMed.healthBarHeight * 0.8),
        "Per-type health bar heights did not scale independently under Client default")
    assert(Near(enemyUF.CastBarsContainer.castBar.height, setupMed.castBarHeight * 1.6)
        and Near(neutralUF.CastBarsContainer.castBar.height, setupMed.castBarHeight * 0.8),
        "Per-type cast bar heights did not scale independently")
    assert(Near(enemyUF.AurasFrame.DebuffListFrame.scale, 1.6)
        and Near(neutralUF.AurasFrame.DebuffListFrame.scale, 0.75),
        "Per-type native aura rows did not scale proportionally to plateSize")
    assert(private.Text.styles.enemyCast.time.size == 16 and private.Text.styles.neutralCast.time.size == 8,
        "Per-type CastTimeSize did not scale independently")
    if isForever then
        assert(enemyUF.HealthBarsContainer.points.BOTTOMRIGHT[3] == 0
            and neutralUF.HealthBarsContainer.points.BOTTOMRIGHT[3] == 0,
            "the external level badge took space from the resized health bar")
        enemyUF.PlayerLevelDiffFrame.alpha, enemyUF.LevelFrame.alpha = 0, 0
        neutralUF.PlayerLevelDiffFrame.alpha, neutralUF.LevelFrame.alpha = 0, 0
        private.Level.Paint(enemyUF, "enemy", "nameplate1", NS.NameplateKinds.Views.enemy)
        private.Level.Paint(neutralUF, "enemy", "nameplate2", NS.NameplateKinds.Views.neutral)
    else
        enemyUF.PlayerLevelDiffFrame.shown, neutralUF.PlayerLevelDiffFrame.shown = false, false
        private.Level.Paint(enemyUF, "enemy", "nameplate1", NS.NameplateKinds.Views.enemy)
        private.Level.Paint(neutralUF, "enemy", "nameplate2", NS.NameplateKinds.Views.neutral)
    end
    assert(module.levelLabels[enemyUF] and module.levelLabels[enemyUF].textHeight == 16
        and module.levelLabels[neutralUF] and module.levelLabels[neutralUF].textHeight == 8,
        "Per-type level number font size did not scale with plateSize")

    -- Bar -> Name-only transition restores container geometry cleanly so Name-only never inherits Huge bar height!
    cfg.enemyPlateNameOnly = true
    ConfigureAll(cfg)
    assert(private.FriendlyNames.ApplyNameOnly(enemyUF, "nameplate1", nil, nil, "enemyNpc") == true)
    private.Layout.Apply(enemyUF, "enemy", "enemy")
    assert(Near(enemyUF.CastBarsContainer.points.BOTTOMLEFT[3], 12)
        and Near(enemyUF.HealthBarsContainer.height, setupMed.healthBarHeight),
        "Bar -> Name-only transition did not restore baseline container geometry")
    cfg.enemyPlateNameOnly = false
    ConfigureAll(cfg)
    private.FriendlyNames.RestoreNameOnly(enemyUF)
    private.Layout.Apply(enemyUF, "enemy", "enemy")
    assert(Near(enemyUF.HealthBarsContainer.height, setupMed.healthBarHeight * 1.6),
        "Name-only -> Bar transition did not re-apply Huge bar height")

    -- Scenario D: Classic style (Small uses 0.8/0.8 and Classic cast border scales in BOTH width and height)
    styleVal = 6
    local setupClassic = {
        horizontalScale = 1, verticalScale = 1, insetWidth = 12,
        castBarToHealthBarSpacing = 2, healthBarToNameAboveSpacing = 2,
        healthBarHeight = 10, castBarHeight = 10, castIconWidth = 14, castIconHeight = 14,
        castBarBorderWidth = 128, castBarBorderHeight = 31,
        playerLevelDiffWidth = 28, useClassicCastBar = true, useClassicHealthBar = true,
        spellNameInsideCastBar = true, unitNameAnchorStyle = 3,
    }
    NamePlateSetupOptions = setupClassic
    private.Layout.Restore(enemyUF)
    private.Layout.Restore(neutralUF)
    ResetNative(enemyUF, setupClassic)
    ResetNative(neutralUF, setupClassic)
    ConfigureAll(cfg)
    private.Layout.Apply(enemyUF, "enemy", "enemy")
    private.Layout.Apply(neutralUF, "enemy", "neutral")
    assert(Near(enemyUF.CastBarsContainer.castBar.Border.width, 128 * 1.6)
        and Near(enemyUF.CastBarsContainer.castBar.Border.height, 31 * 1.6)
        and Near(neutralUF.CastBarsContainer.castBar.Border.width, 128 * 0.8)
        and Near(neutralUF.CastBarsContainer.castBar.Border.height, 31 * 0.8),
        "Classic castbar border did not scale proportionally in width and height")
    assert(Near(neutralUF.AurasFrame.DebuffListFrame.scale, 0.8),
        "Classic Small aura scale did not use Classic 0.8 scale")

    -- Scenario E: Disabled side toggle, Blizzard look (look == 2), and Reset (plateSize == 1) restore cleanly
    cfg.enemy = false
    ConfigureAll(cfg)
    assert(private.Text.styles.enemy.size == 12, "Disabled enemy side must not scale font via enemyPlateSize")
    cfg.enemy = true
    cfg.enemyLook = 2
    cfg.neutralPlateSize = 1
    ConfigureAll(cfg)
    private.Layout.Apply(enemyUF, "enemy", "enemy")
    private.Layout.Apply(neutralUF, "enemy", "neutral")
    assert(Near(enemyUF.CastBarsContainer.points.BOTTOMLEFT[3], 12)
        and Near(enemyUF.HealthBarsContainer.height, 10)
        and Near(enemyUF.CastBarsContainer.castBar.Border.width, 128)
        and Near(enemyUF.CastBarsContainer.castBar.Border.height, 31)
        and Near(enemyUF.AurasFrame.DebuffListFrame.scale, 1),
        "Switching to Blizzard look did not restore native geometry/border/auras")
    assert(Near(neutralUF.CastBarsContainer.points.BOTTOMLEFT[3], 12)
        and Near(neutralUF.HealthBarsContainer.height, 10)
        and Near(neutralUF.CastBarsContainer.castBar.Border.width, 128)
        and Near(neutralUF.CastBarsContainer.castBar.Border.height, 31)
        and Near(neutralUF.AurasFrame.DebuffListFrame.scale, 1),
        "Resetting plateSize to 1 did not restore native geometry/border/auras")
end

-- =========================================================================
-- Part 2: Options UI, Direct Dropdown, Copy, Look Cards, and Preview Truth
-- =========================================================================
do
    local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
    local function InstallLineMethods(world)
        local methods = world.widgets.Methods
        for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
            if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
        end
    end
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallLineMethods })
    local env, M, world = mw.env, mw.M, mw.world
    local methods = world.widgets.Methods
    methods.SetTextHeight = function(self, value) self.textHeight = value end
    methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
    methods.SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end
    methods.ClearTextureSlice = function() end
    methods.CreateMaskTexture = function(self) return self:CreateTexture() end
    methods.AddMaskTexture = function(self, mask) self.testMask = mask end
    methods.RemoveMaskTexture = function(self) self.testMask = nil end
    methods.SetVertexOffset = function() end
    methods.SetGradient = function(self, axis) self.gradientAxis = axis end
    methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return isForever and 1482 or 71, "Fixture spec" end }
    env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsControlKeyDown, env.IsShiftKeyDown, env.IsAltKeyDown = function() return false end, function() return false end, function() return false end
    env.GetCursorPosition = function() return 400, 300 end
    env.IsMouseButtonDown = function() return false end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name)
            local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil
            return loaded, loaded
        end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    env.C_CVar.GetCVar = function(key)
        if key == "nameplateSize" then return "3" end
        if key == "nameplateStyle" then return "0" end
        return "1"
    end
    env.C_GameRules = { IsGameRuleActive = function() return false end }
    env.NamePlateSetupOptions = {
        horizontalScale = 1.25, verticalScale = 1.25, insetWidth = 12 * 1.25,
        healthBarHeight = (isForever and 13 or 20) * 1.25, castBarHeight = 10 * 1.25,
        castIconWidth = 12 * 1.25, castIconHeight = 12 * 1.25,
        healthBarFontHeight = (isForever and 14 or 12) * 1.25, castBarFontHeight = 10 * 1.25,
        castBarToHealthBarSpacing = 2 * 1.25, healthBarToNameAboveSpacing = 2 * 1.25,
        unitNameAnchorStyle = 1, useClassicHealthBar = false, useClassicCastBar = false,
        spellNameInsideCastBar = false, classificationScale = 1.25, playerLevelDiffWidth = 28,
    }

    local function Load(addon, namespace)
        local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
        local source = file:read("*a")
        file:close()
        for line in source:gmatch("[^\r\n]+") do
            if line:sub(1, 1) ~= "#" then
                local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end

    Load("MSUF_Suite", {})
    local Suite, P = env.MSUFSuite, {}
    assert(Suite.Database.Initialize(nil))
    Suite.Suite.Config("nameplates").enabled = true
    dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    local ID = "nameplates"

    assert(P.SetMany(ID, {
        enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4,
        enemy = true, friendly = true,
        nativeSize = 4,
        enemyBarGeometry = 2, neutralBarGeometry = 2, friendlyBarGeometry = 2, friendlyNpcBarGeometry = 2,
        friendlyNamesOnly = 2, friendlyTextEnabled = true, friendlyNameSize = 12, friendlyCenterName = true,
        enemyTextEnabled = true, enemyNameSize = 12,
        neutralTextEnabled = true, neutralNameSize = 12,
    }))
    assert(M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)

    local Workspace = P.NameplatesWorkspace
    -- 1. Homes layout: Size has *PlateSize; Stacking and distance preserves nativeSize ("Blizzard base size").
    local plateHomes = P.NameplatesHomesData.rules.plate
    assert(plateHomes["Size"]:find("*PlateSize", 1, true), "Whole nameplate > Size missing *PlateSize")
    assert(not plateHomes["Size"]:find("nativeSize", 1, true), "Whole nameplate > Size must not bind global nativeSize")
    assert(plateHomes["Stacking and distance"]:find("nativeSize", 1, true),
        "Global nativeSize must remain accessible under Stacking and distance")
    local nativeProxy = P.NameplatesSettingRows.Proxy(P.catalog[ID].rules.nativeSize)
    assert(nativeProxy.label == "Blizzard base size",
        "Global nativeSize proxy label must be 'Blizzard base size'")
    assert(P.catalog[ID].rules.nativeSize.label == "Nameplate size",
        "Catalog nativeSize label must stay unchanged for inventory stability")

    -- 2. Friendly tab: ModeChoice shows inherited Large (4), writing Huge (6) writes ONLY friendlyPlateSize,
    --    scales name height without shifting Name-only bar height or baseY!
    assert(Workspace.Open("friendly"))
    mw:RunTimers(1000)
    local preview = assert(Workspace.ui and Workspace.ui.preview)
    local friendlySample = assert(preview.samplesByPrefix.friendly)
    local enemySample = assert(preview.samplesByPrefix.enemy)

    local function SizeDropdown(key)
        local rule = P.NameplatesSettingRows.Proxy(P.catalog[ID].rules[key])
        return P.RuleRow("suite_nameplates", ID, rule, nil, "plate")
    end

    local friendlyRow = SizeDropdown("friendlyPlateSize")
    assert(friendlyRow and friendlyRow.values and #friendlyRow.values() == 5,
        "Direct RuleRow missing 5 Small..Huge choices for *PlateSize")
    assert(friendlyRow.get() == 4, "Unset friendlyPlateSize must display inherited nativeSize (Large = 4)")
    local beforeFriendlyNameHeight = friendlySample.name:GetHeight()
    local beforeFriendlyBaseY = friendlySample.name.previewCenteredNameBaseY
    local beforeFriendlyBarW = friendlySample.bar:GetWidth()

    assert(Workspace.Open("enemy"))
    mw:RunTimers(1000)
    preview:Paint()
    local beforeEnemyWidth = enemySample.bar:GetWidth()
    local beforeEnemyHeight = enemySample.bar:GetHeight()

    assert(Workspace.Open("friendly"))
    mw:RunTimers(1000)
    friendlyRow.set(6)
    mw:RunTimers(1000)
    preview:Paint()

    assert(P.Get(ID, "friendlyPlateSize") == 6, "Dropdown did not write friendlyPlateSize = 6")
    assert(P.Get(ID, "nativeSize") == 4, "Friendly Nameplate size dropdown mutated global nativeSize")
    assert(P.Get(ID, "enemyPlateSize") == 1 and P.Get(ID, "neutralPlateSize") == 1 and P.Get(ID, "friendlyNpcPlateSize") == 1,
        "Friendly Nameplate size dropdown bled into other plate types")
    assert(friendlySample.name:GetHeight() > beforeFriendlyNameHeight,
        "Friendly Name-only preview did not grow when friendlyPlateSize changed to Huge")
    assert(Near(friendlySample.name.previewCenteredNameBaseY, beforeFriendlyBaseY)
        and Near(friendlySample.bar:GetWidth(), beforeFriendlyBarW),
        "Friendly Name-only preview shifted baseY or hidden bar width when enlarged to Huge")

    -- Disabled TextEnabled (without shared MSUF font, look == 1) in Preview uses scaled native baseFont, not disabled custom NameSize!
    assert(P.SetMany(ID, { friendlyLook = 1, friendlyTextEnabled = false, friendlyNameSize = 8 }))
    mw:RunTimers(1000)
    preview:Paint()
    assert(friendlySample.name:GetHeight() == (isForever and 22 or 19),
        "Preview name height used disabled custom NameSize instead of scaled native baseFont (got "
            .. tostring(friendlySample.name:GetHeight()) .. ")")
    assert(P.SetMany(ID, { friendlyLook = 4, friendlyTextEnabled = true, friendlyNameSize = 12 }))

    -- Friendly NPC world names (friendlyNPCs == 4) do NOT scale in preview
    assert(Workspace.Open("friendlyNpc"))
    mw:RunTimers(1000)
    assert(P.SetMany(ID, { friendlyNPCs = 4, friendlyNpcPlateSize = 6 }))
    mw:RunTimers(1000)
    preview:Paint()
    assert(not friendlySample.metrics.customPlateSize,
        "Friendly NPC world names must not enable customPlateSize scaling in preview")

    -- Enemy preview must remain identical to Large (1.25)!
    assert(Workspace.Open("enemy"))
    mw:RunTimers(1000)
    preview:Paint()
    assert(Near(enemySample.bar:GetWidth(), beforeEnemyWidth) and Near(enemySample.bar:GetHeight(), beforeEnemyHeight),
        "Enemy preview bar changed when only friendlyPlateSize was changed to Huge")

    -- Neutral preview set to Small (2) shrinks independently of Enemy (Large) and Friendly (Huge)!
    assert(Workspace.Open("neutral"))
    mw:RunTimers(1000)
    local neutralRow = SizeDropdown("neutralPlateSize")
    neutralRow.set(2)
    mw:RunTimers(1000)
    preview:Paint()
    assert(P.Get(ID, "neutralPlateSize") == 2 and P.Get(ID, "enemyPlateSize") == 1 and P.Get(ID, "friendlyPlateSize") == 6,
        "Neutral plateSize edit did not stay scoped to neutral")
    assert(enemySample.bar:GetWidth() < beforeEnemyWidth and enemySample.bar:GetHeight() < beforeEnemyHeight,
        "Neutral Small preview did not shrink compared to Large")

    -- 3. Gate checks: Blizzard look and disabled side toggle gate *PlateSize.
    assert(P.SetMany(ID, { neutralLook = 2 }))
    assert(P.Gates[ID](P.catalog[ID].rules.neutralPlateSize, "neutralPlateSize") == false,
        "neutralPlateSize must be gated when neutral uses Blizzard look")
    assert(P.SetMany(ID, { neutralLook = 4, enemy = false }))
    assert(P.Gates[ID](P.catalog[ID].rules.neutralPlateSize, "neutralPlateSize") == false,
        "neutralPlateSize must be gated when enemy side skin is off")
    assert(P.SetMany(ID, { enemy = true }))
    assert(P.Gates[ID](P.catalog[ID].rules.neutralPlateSize, "neutralPlateSize") == true,
        "neutralPlateSize must be editable under a Suite look with side enabled")
    -- Neutral aura rows follow the same two gates as Enemy's, and the reason leads to Neutral's own setting.
    for _, field in ipairs({ "BuffScale", "DebuffAlpha", "ControlLayer", "DotsVisible", "Custom1Visible", "Custom1Size" }) do
        local key = "auraNeutral" .. field
        for _, case in ipairs({ { { neutralLook = 2 }, false, "neutralLook" }, { { neutralLook = 4, enemy = false }, false, "enemy" },
            { { enemy = true }, true } }) do
            assert(P.SetMany(ID, case[1]))
            local ok, _, need = P.Gates[ID](assert(P.catalog[ID].rules[key], key), key)
            assert(ok == case[2] and need == case[3], key .. " is " .. (ok and "editable" or "gated") .. " by " .. tostring(need))
        end
    end

    -- 4. Copy between plate types copies *PlateSize in dimensions without touching nativeSize or other types.
    local copied = Workspace.CopyValues("friendly", "neutral", { dimensions = true })
    assert(copied.neutralPlateSize == 6 and copied.nativeSize == nil and copied.enemyPlateSize == nil,
        "Copy dimensions from Friendly to Neutral did not copy friendlyPlateSize -> neutralPlateSize cleanly")

    -- 5. Look cards omit *PlateSize (NOT_LOOK).
    local looks = assert(P.NameplatesLooks)
    for _, key in ipairs({ "enemyPlateSize", "neutralPlateSize", "friendlyPlateSize", "friendlyNpcPlateSize" }) do
        assert(not looks.Appearance(key, P.catalog[ID].rules[key]),
            "Look appearance must not claim " .. key)
    end
    for _, key in ipairs(looks.Keys()) do
        assert(not key:match("PlateSize$"), "Look Keys() must not include " .. key)
    end
    for _, choice in ipairs({ 1, 2, 4, "modernDark", "blizzard" }) do
        local values = looks.Values(choice)
        if values then
            assert(values.enemyPlateSize == nil and values.neutralPlateSize == nil
                and values.friendlyPlateSize == nil and values.friendlyNpcPlateSize == nil,
                "Look preset " .. tostring(choice) .. " must not overwrite *PlateSize")
        end
    end
end
