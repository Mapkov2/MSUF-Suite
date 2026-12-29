-- Performance & safety regression contract for Nameplates Stages 1-3 optimizations.
local root = assert(arg[1])
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Secrets = support.StrictSecrets(root)
Secrets.Install()
local secret = Secrets.New("number")
local function Public(v) return not issecretvalue(v) end
local function Finite(v) return Public(v) and type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
local function RGB(hex)
    hex = hex or "ffffff"
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- Resolve keeps flat snapshots for existing plates across mutable and replacement profiles.
do
    local kinds = support.NameplateKinds(root, {})
    local enemy, neutral = kinds.Views.enemy, kinds.Views.neutral
    local config = { enemyBorderSize = 3, neutralBorderSize = 4, shared = false, removed = 1 }
    kinds.Resolve(config)
    config.shared, config.removed, config.added = true, nil, false
    assert(enemy.shared == false and neutral.removed == 1 and enemy.added == nil)
    kinds.Resolve(config)
    assert(neutral.removed == nil and rawget(enemy, "added") == false and neutral.shared == true)
    assert(enemy.enemyBorderSize == 3 and neutral.enemyBorderSize == 4)
    kinds.Resolve({ enemyBorderSize = 5, shared = false })
    assert(enemy == kinds.Views.enemy and neutral == kinds.Views.neutral)
    assert(enemy.enemyBorderSize == 5 and neutral.enemyBorderSize == nil and neutral.shared == false)
    kinds.Resolve({})
    for _, view in pairs(kinds.Views) do assert(next(view) == nil, "old setting survived an empty profile") end
end

-- Shared minimal frame factory
local function NewRegion(kind, parent)
    local r = {
        kind = kind or "Frame", parent = parent, alpha = 1, shown = true, visible = true,
        level = 1, scale = 1, points = {}, children = {}, hooks = {}, events = {}, unitEvents = {},
        fontPath = "native.ttf", fontSize = 10, fontFlags = "", text = "",
        shadowR = 0, shadowG = 0, shadowB = 0, shadowA = 1, shadowX = 1, shadowY = -1,
        r = 1, g = 1, b = 1, a = 1, setFontCalls = 0, setTextCalls = 0, setValueCalls = 0,
    }
    function r:IsForbidden() return self.forbidden == true end
    function r:IsProtected()
        self.protectedReads = (self.protectedReads or 0) + 1
        return self.protected == true
    end
    function r:CanBeAccessedInContext() return not self.sealed end
    function r:GetParent() return self.parent end
    function r:SetParent(p) self.parent = p end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:SetShown(v) self.shown = v == true end
    function r:IsShown() return self.shown end
    function r:IsVisible() return self.shown and self.visible end
    function r:SetAlpha(a) self.alpha = a end
    function r:GetAlpha() return self.alpha end
    function r:SetAlphaFromBoolean(b, t, f) self.boolAlpha = { b, t, f } end
    function r:SetScale(s) self.scale = s end
    function r:GetScale() return self.scale end
    function r:GetEffectiveScale() return 1 end
    function r:SetFrameLevel(l) self.level = l end
    function r:GetFrameLevel() return self.level end
    function r:SetSize(w, h) self.w, self.h = w, h end
    function r:SetWidth(w) self.w = w end
    function r:SetHeight(h) self.h = h end
    function r:GetHeight() return self.h or 12 end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:ClearAllPoints() self.points = {} end
    function r:SetAllPoints(t) self.allPoints = t end
    function r:EnableMouse() end
    function r:SetIgnoringChildrenForBounds() end
    function r:SetFont(p, s, f)
        self.setFontCalls = self.setFontCalls + 1
        if self.rejectFont then return false end
        if self.fallbackFont then
            self.fontPath, self.fontSize, self.fontFlags = self.fallbackFont, s, f or ""
            return true
        end
        self.fontPath = p
        self.fontSize = self.snapSize and (s - 0.000001) or s
        self.fontFlags = self.canonFlags and ((f or "") .. ", SLUG") or (f or "")
        return true
    end
    function r:GetFont() return self.fontPath, self.fontSize, self.fontFlags end
    function r:SetTextHeight(h) self.textHeight = h end
    function r:SetWordWrap(on) self.wordWrap = on end
    function r:SetText(t) self.setTextCalls = self.setTextCalls + 1 self.text = t end
    function r:SetFormattedText(fmt, ...) self.setTextCalls = self.setTextCalls + 1 self.text = fmt end
    function r:GetText() return self.text end
    function r:SetTextColor(cr, cg, cb, ca) self.r, self.g, self.b, self.a = cr, cg, cb, ca or 1 end
    function r:GetTextColor() return self.r, self.g, self.b, self.a end
    function r:SetShadowColor(sr, sg, sb, sa) self.shadowR, self.shadowG, self.shadowB, self.shadowA = sr, sg, sb, sa end
    function r:GetShadowColor() return self.shadowR, self.shadowG, self.shadowB, self.shadowA end
    function r:SetShadowOffset(sx, sy) self.shadowX, self.shadowY = sx, sy end
    function r:GetShadowOffset() return self.shadowX, self.shadowY end
    function r:SetTexture(t) self.texture = t end
    function r:SetColorTexture(...) self.color = { ... } end
    function r:SetVertexColor(...) self.vertex = { ... } end
    function r:SetVertexColorFromBoolean(...) self.boolVertex = { ... } end
    function r:SetAtlas(a) self.atlas = a end
    function r:SetTexCoord(...) end
    function r:SetBlendMode() end
    function r:SetStatusBarTexture(t) self.barTexture = t end
    function r:GetStatusBarTexture()
        if not self.fill then self.fill = NewRegion("Texture", self) end
        return self.fill
    end
    function r:SetStatusBarColor(...) self.barColor = { ... } end
    function r:SetMinMaxValues(lo, hi) self.min, self.max = lo, hi end
    function r:SetValue(v) self.setValueCalls = self.setValueCalls + 1 self.value = v end
    function r:AddMaskTexture(m) self.mask = m end
    function r:RemoveMaskTexture() self.mask = nil end
    function r:SetReverseFill() end
    function r:CreateTexture()
        local t = NewRegion("Texture", self)
        self.children[#self.children + 1] = t
        return t
    end
    function r:CreateMaskTexture()
        local t = NewRegion("MaskTexture", self)
        self.children[#self.children + 1] = t
        return t
    end
    function r:CreateFontString()
        local fs = NewRegion("FontString", self)
        self.children[#self.children + 1] = fs
        return fs
    end
    function r:CreateAnimationGroup()
        local g = { playing = false }
        function g:CreateAnimation()
            return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end }
        end
        function g:SetLooping() end
        function g:Play() self.playing = true end
        function g:Stop() self.playing = false end
        function g:IsPlaying() return self.playing end
        return g
    end
    function r:SetScript(ev, fn) self.hooks[ev] = fn end
    function r:HookScript(ev, fn) self.hooks[ev] = fn end
    function r:RegisterEvent(ev) self.events[ev] = true end
    function r:UnregisterEvent(ev) self.events[ev] = nil end
    function r:UnregisterAllEvents() self.events, self.unitEvents = {}, {} end
    function r:RegisterUnitEvent(ev, ...) self.unitEvents[ev] = { ... } end
    function r:CanChangeHitTestPoints() return true end
    function r:GetHitTestPoints() return self.hitPoints or { { point = "TOPLEFT", relativeTo = self, relativePoint = "TOPLEFT", offsetX = 0, offsetY = 0 } } end
    function r:ClearAllHitTestPoints() self.hitPoints = {} end
    function r:SetHitTestPoints(pts) self.hitPoints = pts end
    function r:SetEnabled(v) self.enabled = v end
    function r:SetUnit(u) self.unit = u end
    function r:AddAuraSlot(k, f, o)
        self.slots = self.slots or {}
        self.slots[k] = o
    end
    function r:SetAuraSlotCandidateFilters() end
    return r
end

local now = 100
GetTime = function() return now end
CreateFrame = function(kind, _, parent) return NewRegion(kind, parent) end
UIParent = NewRegion("Frame")
WorldFrame = NewRegion("Frame")
canaccesstable = function(t) return type(t) == "table" and not issecretvalue(t) end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
hooksecurefunc = function() end
Enum = {
    LuaCurveType = { Step = 1 },
    TooltipDataLineType = { None = 0, QuestTitle = 17, QuestPlayer = 18, QuestObjective = 8 },
    PowerType = { Mana = 0 },
    CustomAuraButtonDispelTypeTextureStyle = { CustomAsset = 1 },
    PvPUnitClassification = { FlagCarrierHorde = 0, FlagCarrierAlliance = 1 },
}
C_CurveUtil = {
    CreateCurve = function()
        return { SetType = function() end, AddPoint = function() end }
    end,
}

------------------------------------------------------------------
-- 1. Text.Apply float-snapped size & canonicalized flags cache
------------------------------------------------------------------
do
    local NS = {
        IsSecret = issecretvalue, Public = Public, Finite = Finite,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
        NameplateStyle = {
            Font = function(k) return k end, FontFlags = function() return "OUTLINE" end,
            ScaleFontSize = function(s) return s end,
        },
    }
    local S = {
        Public = Public, Finite = Finite, RGB = RGB,
        SetFont = function(r, face, h, fl) return r:SetFont(face, h, fl) end,
    }
    support.NameplateKinds(root, NS)
    local P = { NS = NS, Suite = S, Mode = { LOOK_BLIZZARD = 2 }, Key = {},
        CanAccess = function(f) return Public(f) and f and not NS.Safety.IsForbidden(f) end }
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("Suite", NS)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Text.lua"))("Plates", P)
    local Text = P.Text
    local style = { enabled = true, font = "custom.ttf", flags = "OUTLINE", shadow = true, shadowAlpha = 1, shadowKey = "s1" }

    -- Float-snapped height (11.999999) + canonicalized flags ("OUTLINE, SLUG") must cache-hit on 2nd apply.
    local label = NewRegion("FontString")
    label.snapSize, label.canonFlags = true, true
    Text.Apply(label, style, 12)
    assert(label.setFontCalls == 1, "first apply must call SetFont once")
    Text.Apply(label, style, 12)
    assert(label.setFontCalls == 1, "float-snapped size + canonicalized flags missed Text.Apply cache")

    -- Rejected SetFont must retry on next Apply.
    local rejected = NewRegion("FontString")
    rejected.rejectFont = true
    Text.Apply(rejected, style, 12)
    assert(rejected.setFontCalls == 1)
    Text.Apply(rejected, style, 12)
    assert(rejected.setFontCalls == 2, "rejected SetFont was wrongly cached")

    -- Fallback font must retry on next Apply.
    local fallback = NewRegion("FontString")
    fallback.fallbackFont = "fallback.ttf"
    Text.Apply(fallback, style, 12)
    assert(fallback.setFontCalls == 1)
    Text.Apply(fallback, style, 12)
    assert(fallback.setFontCalls == 2, "fallback font was wrongly cached")
end

------------------------------------------------------------------
-- 2. AuraColors & AuraDisplay combat SPELLS_CHANGED fast-path,
--    DispelOptions=false when off, and AuraColors reduced objects
------------------------------------------------------------------
do
    local specID, textureVal, decodeCalls, planCalls = 258, 136207, 0, 0
    C_SpecializationInfo = {
        GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return specID end,
    }
    IsPlayerSpell = function(id) return id == 589 or id == 34914 end
    C_Spell = {
        GetOverrideSpell = function(id) return id end,
        GetSpellTexture = function() return textureVal end,
        DoesSpellExist = function() return true end,
    }
    C_StringUtil = { CreateNumericRuleFormatter = function() return { SetBreakpoints = function() end } end }
    C_Secrets = { ShouldAurasBeSecret = function() return false end }
    AuraUtil = { GetAuraBorderColor = function() return { GetRGB = function() return 1, 1, 1 end } end }

    local NS = {
        IsSecret = issecretvalue, Public = Public, Finite = Finite, RGB = RGB, L = {},
        Text = function(s) return s end,
        InCombat = function() return true end,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
        Client = { isForever = false, AuraBuildBlocked = function() return false end, RealAurasOnly = function() return true end },
        ShapeArt = { Follow = function() return nil end },
        NameplateStyle = { ReplaceSlantedMask = function() end, AuraCVar = {}, AuraBits = {},
            NativeBit = function() return true end, NativeToggle = function() return false end,
            CreateBorder = function() return {} end, PaintBorder = function() end },
        HostBridge = {
            CuratedAuraColorSeeds = function() return nil end,
            NameplateAuraColorSeeds = function() return nil end,
            NameplateAuraCatalog = function() return nil end,
            SpellBookKnown = function() return false end,
        },
    }
    local S = { Public = Public, Finite = Finite, RGB = RGB, ResolveFont = function() return "font.ttf" end, GlobalFontPath = function() return "font.ttf" end }
    assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("Core", NS)
    NS.CatalogBuild.ForAddon("MSUF_Suite_Nameplates").Module("nameplates", { title = "Nameplates", look = { key = "look", visualKeys = {}, presets = { {}, {} } } })
    local B = NS.CatalogBuild
    B.Add("nameplates", B.Choice("look", "Look", 1, { "a", "b", "c", "d" }))
    B.Add("nameplates", B.Bool("enemy", "Enemy", true))
    B.Add("nameplates", B.Bool("friendly", "Friendly", true))
    B.Add("nameplates", B.String("auraColorsData", "x", "", 4096))
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraColors.lua"))("Core", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraDisplay.lua"))("Core", NS)
    support.NameplateKinds(root, NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateAuras.lua"))("Core", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/Database.lua"))("Core", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateKinds.lua"))("Core", NS)
    local function CanAccess(f)
        if not Public(f) or not f or NS.Safety.IsForbidden(f) then return false end
        local check = f.CanBeAccessedInContext
        if not Public(check) then return false end
        if not check then return true end
        local ok = check(f)
        return Public(ok) and ok == true
    end
    local P = { NS = NS, Suite = S, PlateScope = function() return "enemy" end, CanAccessContext = CanAccess }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/AuraColors.lua"))("Plates", P)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/AuraFilter.lua"))("Plates", P)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/AuraDisplay.lua"))("Plates", P)

    local AC, AD, AF = P.AuraColors, P.AuraDisplay, P.AuraFilter
    local viewer, talent = C_CooldownViewer, { spellID = 589, isKnown = true }
    C_CooldownViewer = { GetCooldownViewerCooldownInfo = function(id) if id == 27 then return talent end end }
    local encoded = NS.NameplateAuraColors.Encode({
        [258] = {
            { id = 589, ids = { 589 }, enabled = true, color = "ff0000" },
            { id = 34914, ids = { 34914 }, enabled = true, color = "00ff00" },
        },
        [257] = {
            { id = 589, ids = { 589 }, enabled = true, color = "ff0000", cooldown = 27 },
            { id = 34914, ids = { 34914 }, enabled = true, color = "00ff00" },
        },
    })
    local cfg = support.NameplateConfig(NS, {
        look = 1, enemy = true,
        auraColorsEnabled = true, auraColorsData = encoded, auraColorsIndividual = false,
        auraDisplayEnabled = true,
        auraEnemyDotsVisible = true, auraEnemyDotsSource = 1, auraEnemyDotsLayout = 2, auraEnemyDotsMissing = true,
        auraDispelHighlight = false, auraEnrageHighlight = false,
    })
    NS.NameplateKinds.Resolve(cfg)

    -- DispelOptions must return false when both dispel and enrage highlights are disabled.
    assert(AF.DispelOptions({ auraDispelHighlight = false, auraEnrageHighlight = false }) == false,
        "DispelOptions built an options table when both highlights were off")

    local repaintArg
    AD.Bind({ context = { RemoveEvent = function() end } }, function(_, only) repaintArg = only end, nil)
    AC.Configure(cfg, false)
    AD.Configure(cfg, false)

    -- Unchanged combat SPELLS_CHANGED must skip full Decode and Model.Plan rebuilds.
    local origDecode, origPlan = NS.NameplateAuraColors.Decode, NS.NameplateAuraDisplay.Plan
    NS.NameplateAuraColors.Decode = function(...) decodeCalls = decodeCalls + 1 return origDecode(...) end
    NS.NameplateAuraDisplay.Plan = function(...) planCalls = planCalls + 1 return origPlan(...) end
    local cChanged = AC.Configure(cfg, true)
    local dChanged = AD.Configure(cfg, true)
    assert(cChanged == false and dChanged == false and decodeCalls == 0 and planCalls == 0,
        "unchanged combat SPELLS_CHANGED triggered full decode/plan rebuild")

    -- Spell icon override changes still refresh missing-aura textures via SeedArt without full Plan rebuild.
    local repaintArt, artCalls = AF.RepaintArt, 0
    AF.RepaintArt = function(...) artCalls = artCalls + 1 return repaintArt(...) end
    textureVal = 999999
    assert(AD.Configure(cfg, true) == false and planCalls == 0 and artCalls == 1,
        "spell texture refresh should repaint only the changed art")

    -- Both specs show identical DoTs, but only 257 follows the talent's known state.
    -- The listener repaints if either Configure call reports a visual change.
    local function CheckEvents(spec, builds, firstChanged)
        specID = spec
        for i = 1, 10 do
            local changed = firstChanged and i == 1
            assert(AC.Configure(cfg, true) == changed, "unexpected DoT color change on event " .. i)
            assert(AD.Configure(cfg, true) == changed, "unexpected DoT display change on event " .. i)
        end
        assert(planCalls == builds and decodeCalls == 0,
            ("spec %d built %d plans, expected %d and no full decode"):format(spec, planCalls, builds))
    end
    CheckEvents(257, 1, false)
    CheckEvents(258, 2, false)
    CheckEvents(257, 3, false)
    talent.isKnown = false
    CheckEvents(257, 4, true)
    CheckEvents(258, 5, true)
    assert(artCalls == 1, "unchanged textures caused extra art repaints")
    C_CooldownViewer, AF.RepaintArt = viewer, repaintArt
    NS.NameplateAuraColors.Decode, NS.NameplateAuraDisplay.Plan = origDecode, origPlan

    -- AuraColors object budget: 1 shared none layer, 0 individual layers when individual=false.
    local health = NewRegion("StatusBar", WorldFrame)
    local uf = NewRegion("Frame", WorldFrame)
    uf.HealthBarsContainer = { healthBar = health }
    AC.Apply(uf, "nameplate1", true, "enemy")
    local texCount = 0
    for _, child in ipairs(health.children) do if child.kind == "Texture" then texCount = texCount + 1 end end
    assert(texCount == NS.NameplateAuraColors.LIMIT + 1,
        "AuraColors allocated " .. texCount .. " textures (expected " .. (NS.NameplateAuraColors.LIMIT + 1) .. ")")

    -- AuraDisplay.Resume passes pending set as 2nd argument to repaint.
    UnitIsUnit = function() return true end
    local blockedUF = NewRegion("Frame", WorldFrame)
    blockedUF.HealthBarsContainer = { healthBar = NewRegion("StatusBar", blockedUF) }
    blockedUF.HealthBarsContainer.healthBar.sealed = true
    AD.Apply(blockedUF, "nameplate2", true, "enemy")
    AD.Resume()
    assert(type(repaintArg) == "table" and repaintArg[blockedUF] == true,
        "AuraDisplay.Resume did not pass pending plate subset to repaint")

    -- Swapping the primary spell and its alias preserves the filter but changes the missing icon.
    local aliasData = NS.NameplateAuraColors.Encode({
        [258] = { { id = 589, ids = { 589, 139 } } },
        [257] = { { id = 139, ids = { 139, 589 } } },
    })
    local function AliasConfig(display)
        return support.NameplateConfig(NS, {
            look = 1, enemy = true, auraDisplayEnabled = true, auraColorsData = aliasData,
            auraEnemyDotsVisible = true, auraEnemyDotsSource = 1, auraEnemyDotsMissing = true, auraEnemyDotsDisplay = display,
        })
    end
    cfg = AliasConfig(1)
    local getTexture, artID = C_Spell.GetSpellTexture
    C_Spell.GetSpellTexture = function(id) artID = id return id end
    assert(AD.Configure(cfg) and artID == 589, "edited DoT did not resolve the primary spell icon")
    local function CheckIcon(spec, expected)
        specID, artID = spec, nil
        local changed = AD.Configure(cfg, true)
        assert(changed and artID == expected, "spec switch kept alias art from spell " .. tostring(artID))
        assert(not AD.Configure(cfg, true), "unchanged alias set rebuilt the display")
    end
    CheckIcon(257, 139)
    CheckIcon(258, 589)
    cfg = AliasConfig(2)
    assert(AD.Configure(cfg))
    specID, artID = 257, nil
    assert(not AD.Configure(cfg, true) and not artID, "packed rows should reuse the same filter without icon lookups")
    C_Spell.GetSpellTexture = getTexture
end

------------------------------------------------------------------
-- 3. Roles intra-instance lieutenants, TakeTooltip one-shot,
--    and SkinListeners.EventUnits scoping
------------------------------------------------------------------
do
    local instanceType, tipReads = "party", 0
    IsInInstance = function() return instanceType ~= "none", instanceType end
    GetInstanceInfo = function() return nil, nil, nil, nil, nil, nil, nil, nil, nil, false end
    C_PvP = { GetZonePVPInfo = function() return nil end }
    PlayerUtil = { IsPlayerEffectivelyTank = function() return false end }
    UnitInParty = function() return true end
    IsInRaid = function() return false end
    UnitEffectiveLevel = function() return 90 end
    UnitLevel = function() return 90 end
    UnitIsBossMob = function() return false end
    UnitIsLieutenant = function() return true end
    C_Secrets = { ShouldUnitIdentityBeSecret = function() return false end }
    C_QuestLog = { UnitIsRelatedToActiveQuest = function() return true end }
    C_TooltipInfo = {
        GetUnit = function()
            tipReads = tipReads + 1
            return { lines = { { type = Enum.TooltipDataLineType.QuestObjective, leftText = "1/5 slain" } } }
        end,
    }
    UnitName = function() return "Player" end

    local NS = {
        IsSecret = issecretvalue, Public = Public, Finite = Finite,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
        HostBridge = { NPCColoring = function() return nil end },
    }
    local S = { Public = Public, Finite = Finite, NameplateUnits = { "nameplate1", "nameplate2" } }
    support.NameplateKinds(root, NS)
    NS.NameplateKinds.Resolve(support.NameplateConfig(NS, { look = 1, enemy = true }))
    local P = {
        NS = NS, Suite = S, PlateScope = function() return "enemy" end,
        CanAccess = function(f) return Public(f) and f and not NS.Safety.IsForbidden(f) end,
        CVars = { InstanceChanged = function() end },
        SkinScopes = { suppressed = {} }, FriendlyNames = { plain = {} },
        AuraColors = {}, AuraDisplay = {}, Extensions = {}, Selection = {}, Threat = {},
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Roles.lua"))("Plates", P)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/SkinListeners.lua"))("Plates", P)

    P.Roles.RefreshContext("PLAYER_ENTERING_WORLD")
    assert(P.Roles.Classify("nameplate1", "elite") == "Miniboss")
    assert(P.Roles.lieutenants[90] == true)
    P.Roles.RefreshContext("GROUP_ROSTER_UPDATE")
    assert(P.Roles.lieutenants[90] == true, "intra-instance GROUP_ROSTER_UPDATE wiped learned lieutenants")
    P.Roles.RefreshContext("PLAYER_ENTERING_WORLD")
    assert(P.Roles.lieutenants[90] == nil, "PLAYER_ENTERING_WORLD failed to reset lieutenants")

    -- One-shot same-frame tooltip consume (and secret tooltips are never cached)
    instanceType = "none"
    P.Roles.RefreshContext("ZONE_CHANGED_NEW_AREA")
    assert(P.Roles.Quest("nameplate1") == true and tipReads == 1)
    local cached = P.Roles.TakeTooltip("nameplate1")
    assert(type(cached) == "table", "same-frame TakeTooltip did not return Roles.Quest tooltip")
    assert(P.Roles.TakeTooltip("nameplate1") == nil, "TakeTooltip was not one-shot consumed")
    local origGetUnit = C_TooltipInfo.GetUnit
    C_TooltipInfo.GetUnit = function() return Secrets.New("table") end
    P.Roles.ClearQuest("nameplate2")
    P.Roles.Quest("nameplate2")
    assert(P.Roles.TakeTooltip("nameplate2") == nil, "secret tooltip was cached in TakeTooltip")
    C_TooltipInfo.GetUnit = origGetUnit

    -- SkinListeners.EventUnits scoping
    local L = P.SkinListeners
    assert(L.EventUnits("UNIT_FLAGS", false) == S.NameplateUnits, "UNIT_FLAGS without aggro expanded unit filter")
    local flagUnits = L.EventUnits("UNIT_FLAGS", true)
    local sitUnits = L.EventUnits("UNIT_THREAT_SITUATION_UPDATE", true)
    local hasPlayerFlag, hasTargetFlag, hasPlayerSit = false, false, false
    for _, u in ipairs(flagUnits) do
        if u == "player" then hasPlayerFlag = true end
        if u == "target" then hasTargetFlag = true end
    end
    for _, u in ipairs(sitUnits) do if u == "player" then hasPlayerSit = true end end
    assert(not hasPlayerFlag and hasTargetFlag and hasPlayerSit,
        "EventUnits leaked player onto UNIT_FLAGS or omitted target/player on aggro")
end

------------------------------------------------------------------
-- 4. Combat pendingPlates non-poisoning (UnitMarkers + Status.Raid)
------------------------------------------------------------------
do
    local combat = true
    local NS = {
        IsSecret = issecretvalue, Public = Public, Finite = Finite,
        InCombat = function() return combat end, IsCombatLocked = function() return combat end,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
        NameplateStyle = { Status = {} },
        Client = { SupportsEvent = function() return true end },
    }
    local S = { Public = Public, Finite = Finite, RGB = RGB, NameplateUnits = { "nameplate1" } }
    support.NameplateKinds(root, NS)
    local cfg = support.NameplateConfig(NS, { look = 1, enemy = true, enemyRaidIconSize = 26 })
    NS.NameplateKinds.Resolve(cfg)
    local pendingPlates = {}
    local M = { active = true, config = cfg, activeUnits = {}, pendingPlates = pendingPlates }
    local P = {
        NS = NS, Suite = S, Mode = { LOOK_BLIZZARD = 2 },
        CanAccess = function(f) return Public(f) and f and not NS.Safety.IsForbidden(f) end,
        Key = setmetatable({}, { __index = function(_, pre) return setmetatable({}, { __index = function(_, k) return pre .. k end }) end }),
        PlateScope = function() return "enemy" end, PlateConfig = function() return NS.NameplateKinds.Views.enemy end,
        FriendlyNames = { IsNameOnly = function() return false end, plain = {} },
        ExtensionLayout = {
            Mutable = function(state, region)
                if combat and region:IsProtected() then state.owner.pendingPlates[state.uf] = true return false end
                return true
            end,
        },
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/UnitMarkers.lua"))("Plates", P)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Status.lua"))("Plates", P)

    -- UnitMarkers.Paint on an enemy NPC in combat must not call IsProtected or poison pendingPlates.
    local npcUF = NewRegion("Frame")
    npcUF.protected = true
    local markerState = { uf = npcUF, owner = M, kind = "enemyNpc", scope = "enemy", unit = "nameplate1", visible = true }
    P.UnitMarkers.Paint(markerState, { types = { enemy = { arena = true, group = true, objective = false } } })
    assert(not pendingPlates[npcUF] and not npcUF.protectedReads,
        "UnitMarkers.Paint checked IsProtected or poisoned pendingPlates on an enemy NPC")

    -- UnitMarkers.Release clears frameShown so pooled markers show again on reuse.
    local arenaUF = NewRegion("Frame")
    arenaUF.name = NewRegion("FontString", arenaUF)
    local arenaState = { uf = arenaUF, owner = M, kind = "enemyPlayer", prefix = "enemy", scope = "enemy", unit = "nameplate2", visible = true }
    local arenaPlan = { arena = true, inArena = true, arenaFormat = 2, types = { enemy = { size = 12, y = 4 } }, labels = { [1] = "1" } }
    UnitIsUnit = function(u, o) return u == "nameplate2" and o == "arena1" end
    combat = false
    P.UnitMarkers.Paint(arenaState, arenaPlan)
    assert(arenaState.unitMarker and arenaState.unitMarker.frame.shown == true)
    P.UnitMarkers.Release(arenaState)
    assert(arenaState.unitMarker.frame.shown == false)
    P.UnitMarkers.Paint(arenaState, arenaPlan)
    assert(arenaState.unitMarker.frame.shown == true, "pooled UnitMarkers frame stayed hidden after Release")
    P.Status.Configure(M)
    local raidUF = NewRegion("Frame")
    raidUF.RaidTargetFrame = NewRegion("Frame", raidUF)
    raidUF.RaidTargetFrame.RaidTargetIcon = NewRegion("Texture", raidUF.RaidTargetFrame)
    combat = false
    P.Status.Raid(raidUF, "enemy")
    assert(raidUF.RaidTargetFrame.w == 26)
    combat, raidUF.protected, raidUF.RaidTargetFrame.protected = true, true, true
    raidUF.protectedReads, raidUF.RaidTargetFrame.protectedReads = 0, 0
    P.Status.Raid(raidUF, "enemy")
    assert(raidUF.protectedReads == 0 and raidUF.RaidTargetFrame.protectedReads == 0,
        "Status.Raid checked IsProtected in combat when raid icon already matched")
end

------------------------------------------------------------------
-- 5. TargetResource: no double Update(), secret-safe UpdateRow
------------------------------------------------------------------
do
    local reads, value, maximum = 0, 3, 5
    PowerBarColor = { COMBO_POINTS = { r = 1, g = .8, b = 0 } }
    local uf = NewRegion("Frame")
    local health = NewRegion("StatusBar", uf)
    uf.HealthBarsContainer = { healthBar = health }
    local plate = { UnitFrame = uf, IsForbidden = function() return false end, CanBeAccessedInContext = function() return true end }
    C_NamePlate = { GetNamePlateForUnit = function(u) return u == "target" and plate or nil end }
    local NS = {
        IsSecret = issecretvalue, Public = Public, Finite = Finite, InCombat = function() return false end,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
        Client = { isForever = false },
        HostBridge = {
            ClassPowerPlate = function() return nil end,
            TargetResourceFrame = function() return nil end,
            NameplateResource = function()
                return 4, function() reads = reads + 1 return value end, function() return maximum end, "COMBO_POINTS"
            end,
        },
    }
    support.NameplateKinds(root, NS)
    local cfg = support.NameplateConfig(NS, {
        look = 1, enemy = true, targetClassResource = true,
        targetClassResourceWidth = 100, targetClassResourceHeight = 6, targetClassResourceY = -4,
    })
    NS.NameplateKinds.Resolve(cfg)
    local M = { active = true, config = cfg, pendingPlates = {} }
    local P = {
        NS = NS, PlateScope = function() return "enemy" end,
        CanAccessContext = function(f) return Public(f) and f and not NS.Safety.IsForbidden(f) and (not f.CanBeAccessedInContext or f:CanBeAccessedInContext() == true) end,
        PlateConfig = function() return NS.NameplateKinds.Views.enemy end,
        SkinAllowed = function() return true end,
        FriendlyNames = { IsNameOnly = function() return false end },
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/TargetResource.lua"))("Plates", P)
    P.TargetResource.Configure(M)
    reads = 0
    P.TargetResource.Selection()
    assert(reads == 1, "TargetResource.Selection read power " .. reads .. " times (expected 1)")
    -- Unchanged public value skips redundant SetValue; secret value always writes without throwing.
    local watcher
    -- Trigger another Selection(true) when already bound: must be a no-op (0 reads).
    P.TargetResource.Selection(true)
    assert(reads == 1, "TargetResource.Selection(true) re-ran while target was already bound")
    value = secret
    P.TargetResource.Selection()
    assert(reads == 2, "secret resource value failed to update cleanly")
end

------------------------------------------------------------------
-- 6. KickReady: showingCasts projection-only & STOP_EVENTS fast-exit
------------------------------------------------------------------
do
    local castDurationCalls, fillColorCalls, projectionEnd, looks = 0, 0, 110, 0
    UnitCastingDuration = function() castDurationCalls = castDurationCalls + 1 return nil end
    UnitChannelDuration = function() return nil end
    local castDur = { GetStartTime = function() return 100 end, GetEndTime = function() return 115 end }
    local engineCb
    local look = { show = true, style = "fill", texture = "tex", marker = true, segment = false,
        readyR = 0, readyG = 1, readyB = 0, readyA = 1, outline = 2 }
    local engine = {
        Register = function(_, cb) engineCb = cb end,
        Unregister = function() engineCb = nil end,
        SetActive = function() end,
        Look = function() looks = looks + 1 return look end,
        SlotCount = function() return 1 end,
        FillColors = function() fillColorCalls = fillColorCalls + 1 return {}, {}, {} end,
        SelectColor = function(a) return a end,
        Cooldown = function() return { GetEndTime = function() return projectionEnd end } end,
    }
    local NS = {
        IsSecret = issecretvalue, Public = Public, Finite = Finite,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
        Client = { requiresQuantityTag = false },
        NameplateStyle = { PaintBorder = function() end },
        HostBridge = { KickReady = function() return engine end },
    }
    local S = { Public = Public, Finite = Finite }
    local M = { active = true, kicks = {} }
    local P = {
        NS = NS, Suite = S, Mode = { LOOK_BLIZZARD = 2, HIDE = 3 },
        CanAccess = function(f) return Public(f) and f and not NS.Safety.IsForbidden(f) end,
        Textures = { CastFill = function() return nil end, RefreshCastColors = function() end },
        CastTime = { SyncEvents = function() end },
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/KickReady.lua"))("Plates", P)
    P.KickReady.Bind(M, function() end)
    P.KickReady.Configure()
    local idleCast, activeCast = NewRegion("StatusBar"), NewRegion("StatusBar")
    local c = { look = 1, enemy = true }
    looks = 0
    P.KickReady.Paint(idleCast, "enemy", "nameplate1", c)
    assert(castDurationCalls == 1 and looks == 0, "idle plate must check the cast without resolving its look")
    -- Duplicate stop on an idle cast must skip UnitCastingDuration.
    castDurationCalls = 0
    P.KickReady.OnCast(idleCast, "nameplate1", "UNIT_SPELLCAST_STOP")
    assert(castDurationCalls == 0, "STOP event on idle cast called UnitCastingDuration")
    -- Active casting plate: projection reason must update projections without calling FillColors,
    -- and must handle secret boolean notInterruptible without truth-testing it.
    local secretBool = Secrets.New("boolean")
    UnitCastingDuration = function() return castDur end
    UnitCastingInfo = function() return "Cast", nil, nil, nil, nil, nil, nil, secretBool end
    P.KickReady.Paint(activeCast, "enemy", "nameplate2", c)
    assert(looks == 1 and fillColorCalls > 0, "a live cast needs its current look")
    local beforeFill = fillColorCalls
    projectionEnd = 112
    engineCb("projection")
    assert(fillColorCalls == beforeFill, "KickReady projection callback repainted fill instead of projections only")
    local state = M.kicks[activeCast]
    UnitCastingDuration = function() return nil end
    looks = 0
    P.KickReady.OnCast(activeCast, "nameplate2", "UNIT_SPELLCAST_STOP")
    assert(looks == 0 and not state.showing and not state.fillShown and not state.projections[1].shown,
        "an ended cast must release readiness and hide the fill and projections without resolving a look")
end

------------------------------------------------------------------
-- 7. NameplateDecor: lazy rings (0 created when hidden / non-target)
------------------------------------------------------------------
do
    local madeFrames = 0
    local prevCreate = CreateFrame
    CreateFrame = function(kind, _, parent)
        madeFrames = madeFrames + 1
        return prevCreate(kind, nil, parent)
    end
    local NS = {
        Client = { isForever = false, isMainline = true }, Text = function(s) return s end,
        Public = Public, Finite = Finite, RGB = RGB,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
    }
    NamePlateSetupOptions = { useClassicHealthBar = false }
    C_CVar = { GetCVar = function() return "0" end }
    assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("Core", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("Core", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("Core", NS)
    local Draw = NS.NameplateStyle.Decor
    local plan = Draw.Plan({ look = 1, enemy = true, enemyOuterFrame = true, enemyGlowEnabled = true, enemyGlowMode = 2 }, "enemy")
    local uf, health, cast = prevCreate("Frame"), prevCreate("StatusBar"), prevCreate("StatusBar")
    local st = { parent = uf, health = health, cast = cast }
    madeFrames = 0
    Draw.Paint(st, plan, false, false, false)
    -- Only single.outer (1 frame) should be created; combined (hidden) and glow (non-target) create 0 frames.
    assert(madeFrames == 1 and st.combined.outer == nil and st.single.glow == nil,
        "NameplateDecor eagerly created " .. madeFrames .. " ring frames for hidden/non-target states")
    CreateFrame = prevCreate
end

------------------------------------------------------------------
-- 8. Extensions: O(1) OnSelection, silent OnCombatEnded,
--    ObserveCast split (interrupt-only skips hooks & Presentation),
--    ExtensionText UNIT_POWER_UPDATE token filter
------------------------------------------------------------------
do
    local tipCalls, powerReads, unitPowerTok = 0, 0, "ENERGY"
    local targetTok, focusTok = "nameplate1", "nameplate2"
    local plates = {}
    UnitExists = function(u) return u == "target" and targetTok ~= nil or u == "focus" and focusTok ~= nil end
    UnitCanAttack = function() return true end
    UnitIsUnit = function(u, o)
        if o == "target" then return u == targetTok end
        if o == "focus" then return u == focusTok end
        return u == o
    end
    UnitIsPlayer = function() return false end
    UnitReaction = function() return 2 end
    UnitAffectingCombat = function() return false end
    UnitPower = function() powerReads = powerReads + 1 return 50 end
    UnitPowerMax = function() return 100 end
    UnitPowerType = function() return 3, unitPowerTok end
    UnitCastingDuration = function() return nil end
    UnitChannelDuration = function() return nil end
    UnitNameFromGUID = function() return "Kicker" end
    C_Secrets = { ShouldUnitIdentityBeSecret = function() return false end }
    C_TooltipInfo = { GetUnit = function() tipCalls = tipCalls + 1 return { lines = { { type = 0 }, { type = 0, leftText = "Boss" } } } end }
    C_Spell = { DoesSpellExist = function() return true end, GetOverrideSpell = function(id) return id end, IsSpellInRange = function() return true end, EnableSpellRangeCheck = function() end }
    C_NamePlate = {
        GetNamePlateForUnit = function(u)
            if u == "target" then return plates[targetTok] end
            if u == "focus" then return plates[focusTok] end
            return plates[u]
        end,
    }
    NamePlateUnitFrameMixin = { UpdateHitTestArea = function() end }
    NamePlateSetupOptions = { useClassicCastBar = false, spellNameInsideCastBar = false, useClassicHealthBar = false }
    local NS = {
        IsSecret = issecretvalue, Public = Public, Finite = Finite, RGB = RGB,
        InCombat = function() return false end, IsCombatLocked = function() return false end,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
        Client = { isForever = false }, Text = function(t) return t end,
        AnchorPoints = { "CENTER" }, AnchorLabels = { "Center" },
        NameplateStyle = { CreateBorder = function() return {} end, PaintBorder = function() end },
    }
    local S = {
        Public = Public, Finite = Finite, RGB = RGB, SetFont = function() end, GlobalFontPath = function() return "f.ttf" end,
        NameplateUnits = { "nameplate1", "nameplate2", "nameplate3" }, SetNativeSpellRange = function() end,
        CreateFrame = CreateFrame,
    }
    support.NameplateKinds(root, NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateExtensions.lua"))("Core", NS)
    local P = {
        NS = NS, Suite = S, Mode = { LOOK_BLIZZARD = 2 }, UnitKinds = {},
        Mouseover = { SetOpacity = function() end }, AuraColors = { SetOpacity = function() end },
        EasyFeatures = { SetOpacity = function() end },
        CastAppearance = { StopFeedback = function() end, ShakeFeedback = function() end },
        Selection = {}, FriendlyNames = { IsNameOnly = function() return false end, KeepsQuestText = function() return false end },
        Power = { SetExtraTextEvents = function() end },
        Geometry = { Point = function(r, ...) r:SetPoint(...) end },
        Text = { styles = { enemy = { font = "f.ttf" }, friendly = { font = "f.ttf" } } },
        Roles = { Quest = function() return false end, Classify = function() return "Melee" end, TakeTooltip = function() end },
        Layout = { Reapply = function() end, Restore = function() end, Observe = function() end },
        HookPlates = function() end,
    }
    for _, file in ipairs({ "Threat", "ExtensionLayout", "ExtensionText", "ExtensionEffects", "Extensions" }) do
        assert(loadfile(root .. "/MSUF_Suite_Nameplates/" .. file .. ".lua"))("Plates", P)
    end
    local ctx = { Event = function() end, RemoveEvent = function() end, After = function() end, Cancel = function() end,
        Coalesce = function() return { Request = function() end, Cancel = function() end } end }
    local cfg = support.NameplateConfig(NS, {
        look = 1, enemy = true,
        focusScaleEnabled = true, focusScalePercent = 120,
        interruptFeedbackEnabled = true, interruptFeedbackDuration = 1.5,
        enemyExtraTextResource = true, enemyExtraTextTitle = true,
    })
    NS.NameplateKinds.Resolve(cfg)
    local M = { active = true, config = cfg, activeUnits = {}, context = ctx, pendingPlates = {}, castbarStyle = {} }
    P.Extensions.Bind(M)
    P.Extensions.Configure(M)
    local ufs, casts = {}, {}
    for i = 1, 5 do
        local u = "nameplate" .. i
        local pl, uf = NewRegion("Frame"), NewRegion("Frame")
        pl.UnitFrame, uf.unit = uf, u
        uf.name, uf.HealthBarsContainer, uf.CastBarsContainer = NewRegion("FontString", uf), NewRegion("Frame", uf), NewRegion("Frame", uf)
        local h, c = NewRegion("StatusBar", uf.HealthBarsContainer), NewRegion("StatusBar", uf.CastBarsContainer)
        uf.HealthBarsContainer.healthBar, uf.CastBarsContainer.castBar = h, c
        plates[u], M.activeUnits[u], ufs[i], casts[i] = pl, uf, uf, c
        P.Extensions.Apply(uf, h, c, "enemy", u, true)
    end
    -- Interrupt-only must NOT hook cast OnShow/OnHide.
    assert(casts[1].hooks.OnShow == nil and casts[1].hooks.OnHide == nil,
        "interrupt-only mode installed OnShow/OnHide hooks on castbars")
    -- Focus switch updates old and new focus scale cleanly in O(1).
    assert(ufs[2].scale == 1.2 and ufs[3].scale == 1)
    focusTok = "nameplate3"
    P.Extensions.OnSelection("focus")
    assert(ufs[2].scale == 1 and ufs[3].scale == 1.2, "O(1) OnSelection failed to update old/new focus scale")
    -- Focus switch via Apply before OnSelection must still clear previous focus plate.
    focusTok = "nameplate4"
    P.Extensions.Apply(ufs[4], ufs[4].HealthBarsContainer.healthBar, casts[4], "enemy", "nameplate4", true)
    assert(ufs[3].scale == 1 and ufs[4].scale == 1.2, "Apply before OnSelection left prior focus plate scaled")
    -- OnCombatEnded without enemyLoad/opacityCombat must NOT synchronously rescan tooltips.
    local beforeTips = tipCalls
    P.Extensions.OnCombatEnded()
    assert(tipCalls == beforeTips, "OnCombatEnded synchronously rescanned tooltips on all plates")
    -- UNIT_POWER_UPDATE with mismatched powerToken must skip UnitPower reads.
    local beforePow = powerReads
    P.Extensions.OnUnit(M, "UNIT_POWER_UPDATE", "nameplate1", "MANA")
    assert(powerReads == beforePow, "ExtensionText read UnitPower for mismatched powerToken")
    P.Extensions.OnUnit(M, "UNIT_POWER_UPDATE", "nameplate1", "ENERGY")
    assert(powerReads == beforePow + 1, "ExtensionText skipped matching powerToken")
end

------------------------------------------------------------------
-- 9. Auras duplicate pre-check (skip Writable/GetParent for non-matching IDs)
--    and shared per-plate GetUnitAuras cache across multiple containers
------------------------------------------------------------------
do
    local unitAuraCalls = 0
    C_Secrets = { ShouldAurasBeSecret = function() return false end }
    C_UnitAuras = {
        GetUnitAuras = function()
            unitAuraCalls = unitAuraCalls + 1
            return { { spellId = 589, duration = 12 } }
        end,
    }
    C_Timer = { After = function(_, fn) fn() end }
    local NS = {
        IsSecret = issecretvalue, Public = Public, Finite = Finite,
        PublicFunction = function(fn) return type(fn) == "function" end,
        IsCombatLocked = function() return false end,
        Safety = { IsForbidden = function(f) return f.forbidden == true end },
        NameplateAuraDisplay = {
            Scopes = {}, NativeRows = {},
            Own = function(_, k) return k end, Prefix = function(_, r) return r.key end,
            Clickthrough = function() return false end,
        },
        NameplateAuraEmphasis = {},
    }
    local S = { Public = Public, Finite = Finite }
    local M = { active = true, auraHooks = {}, auraButtons = {}, pendingPlates = {} }
    local function CanAccess(f)
        if not Public(f) or not f or NS.Safety.IsForbidden(f) then return false end
        local check = f.CanBeAccessedInContext
        if not Public(check) then return false end
        if not check then return true end
        local ok = check(f)
        return Public(ok) and ok == true
    end
    local P = { NS = NS, Suite = S, PlateScope = function() return "enemy" end, CanAccessContext = CanAccess }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/AuraFilter.lua"))("Plates", P)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Auras.lua"))("Plates", P)
    P.Auras.Bind(M)

    local debuffLane = NewRegion("Frame")
    debuffLane.requireSourceIsLocalPlayer = true
    local buffLane = NewRegion("Frame")
    local controlLane = NewRegion("Frame")
    local irrelevantBtn = NewRegion("Button", debuffLane)
    irrelevantBtn.spellID = 99999 -- NOT in duplicateDebuffs
    local trackedBtn = NewRegion("Button", debuffLane)
    trackedBtn.spellID = 589
    function trackedBtn:IsMouseMotionEnabled() return true end
    function trackedBtn:IsMouseClickEnabled() return true end
    function trackedBtn:SetMouseMotionEnabled() end
    function trackedBtn:SetMouseClickEnabled() end
    local buttons = { irrelevantBtn, trackedBtn }
    local pool = {
        GetNextActive = function(_, prev)
            if not prev then return buttons[1] end
            if prev == buttons[1] then return buttons[2] end
        end,
    }
    local aurasFrame = NewRegion("Frame")
    aurasFrame.BuffListFrame, aurasFrame.DebuffListFrame, aurasFrame.CrowdControlListFrame = buffLane, debuffLane, controlLane
    aurasFrame.auraItemFramePool = pool
    aurasFrame.RefreshList = function() end
    local uf = NewRegion("Frame")
    uf.AurasFrame = aurasFrame

    local cFrame1, cFrame2 = NewRegion("Frame"), NewRegion("Frame")
    local shownBtn = NewRegion("Button", cFrame1)
    function cFrame1:GetAuraGroupFrameCount() return 1 end
    function cFrame1:GetAuraGroupFrame() return shownBtn end
    function cFrame2:GetAuraGroupFrameCount() return 1 end
    function cFrame2:GetAuraGroupFrame() return shownBtn end
    local rec1 = { shown = true, unit = "nameplate1", frame = cFrame1, dedup = {},
        c = { hideDuplicates = true, helpful = false, alpha = 1, groupCount = 1, anyCount = 0,
            filter = "HARMFUL|PLAYER|", candidate = { includeSpellIDs = { [589] = true } } } }
    local rec2 = { shown = true, unit = "nameplate1", frame = cFrame2, dedup = {},
        c = { hideDuplicates = true, helpful = false, alpha = 1, groupCount = 1, anyCount = 0,
            filter = "HARMFUL|PLAYER|", candidate = { includeSpellIDs = { [589] = true } } } }
    -- Note: rec1 fails match (count mismatch) so rec2 also runs ConfirmedIDs for the exact same filter!
    rec1.c.candidate.maxDuration = 5
    local dupState = { visible = true, wrapper = NewRegion("Frame"), side = "enemy",
        sides = { enemy = { records = { a = rec1, b = rec2 } } } }
    P.Auras.SetDuplicateState(uf, dupState, { debuff = { [589] = true } })
    assert(not irrelevantBtn.protectedReads, "irrelevant native aura button triggered IsProtected before spellID check")
    assert(unitAuraCalls == 1, "two containers on the same plate called C_UnitAuras.GetUnitAuras " .. unitAuraCalls .. " times (expected 1)")
end

print("Nameplates perf optimizations contract passed: all 9 sections green")
