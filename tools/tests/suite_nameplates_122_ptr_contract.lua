-- WoW Retail 12.2.0 PTR2 (build 71569, Gethe/wow-ui-source ptr2 c774b447) Nameplates contract.
-- Verifies every 12.2 compatibility requirement:
--   1. Platform.lua: Safety.IsForbidden and Safety.CanAnchor survive 12.2 secret objects
--      and 12.2.0 (71569) build detection sets requiresQuantityTag / restrictsCooldownViewerItems.
--   2. PersonalDisplay.lua: 12.2 PersonalResourceDisplayFrame (SecureUnitButtonTemplate)
--      AuraContainer disables mouse clicks/motion and guards CanBeAccessedInContext().
--   3. CastAppearance.lua: HoldFinished / InterruptStopped / RunShake survive secret GetParent().
--   4. Layout.lua (NameLinkPoint) & Geometry.lua (NameWidthWithinPlate, icon helpers):
--      survive secret uf.showOnlyName (even when forcedNPCHealth masks namesOnly) and secret cast/icon.
--   5. AuraColors.lua (Root) & AuraDisplay.lua (synchronous 12.2 SPELL_DATA_LOAD_RESULT):
--      Root stops cleanly at secret/access-denied parents; SpellDataLoaded survives nil plan.
--   6. DenyTaintedAccess* (CanBeAccessedInContext() == false) & secret objects across Nameplates
--      modules (NameText, PlateVisualState, Textures, SkinListeners, TargetResource, KickReady,
--      Threat, Status, Power, Level, CastTime, UnitMarkers, Modes, Text, FriendlyNames,
--      SlantedHealth, Absorbs, PlateTextureRegions) + 12.2 SecretTag.Quantity enforcement.
--   7. Options 12.2 FrameAPITooltip:SetText (IsProtectedFunction = true) combat guard.
local root = assert(arg[1], "repository root required"):gsub("\\", "/")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Secrets = Support.StrictSecrets(root)
Secrets.Install()

local SECRET = Secrets.New("table")
local SECRET_BOOL = Secrets.New("boolean")
local SECRET_NUM = Secrets.New("number")

local function IsSecret(v) return issecretvalue(v) end
local function Public(v) return not issecretvalue(v) end
local function Finite(v) return not issecretvalue(v) and type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
local function RGB(hex)
    hex = type(hex) == "string" and hex:gsub("^#", "") or "ffffff"
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255,
        (tonumber(hex:sub(5, 6), 16) or 255) / 255
end

local function CanAccess122(frame)
    if not Public(frame) or not frame or frame:IsForbidden() == true then return false end
    local check = frame.CanBeAccessedInContext
    if not Public(check) then return false end
    if not check then return true end
    local allowed = check(frame)
    return Public(allowed) and allowed == true
end

local function BaseRegion(parent)
    local r = {
        parent = parent, shown = true, alpha = 1, width = 120, height = 16,
        forbidden = false, protected = false, access = true,
        points = {}, scripts = {},
    }
    function r:IsForbidden() return self.forbidden end
    function r:IsProtected() return self.protected, self.explicitProtected or false end
    function r:CanBeAccessedInContext() return self.access end
    function r:IsAnchoringRestricted() return false end
    function r:GetParent() return self.parent end
    function r:SetParent(p) self.parent = p end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:SetShown(v) self.shown = v and true or false end
    function r:IsShown() return self.shown end
    function r:IsVisible() return self.shown end
    function r:GetAlpha() return self.alpha end
    function r:SetAlpha(a) self.alpha = a end
    function r:SetAlphaFromBoolean() end
    function r:GetWidth() return self.width end
    function r:GetHeight() return self.height end
    function r:SetWidth(w) self.width = w end
    function r:SetHeight(h) self.height = h end
    function r:SetSize(w, h) self.width, self.height = w, h end
    function r:GetScale() return 1 end
    function r:GetEffectiveScale() return 1 end
    function r:SetScale() end
    function r:ClearAllPoints() self.points = {} end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:SetAllPoints(target) self.allPoints = target end
    function r:SetPointsOffset(x, y) self.offsetX, self.offsetY = x, y end
    function r:SetFrameLevel(l) self.level = l end
    function r:GetFrameLevel() return self.level or 1 end
    function r:SetIgnoringChildrenForBounds() end
    function r:EnableMouse(v) self.mouse = v end
    function r:SetMouseClickEnabled(v) self.mouseClick = v end
    function r:SetMouseMotionEnabled(v) self.mouseMotion = v end
    function r:SetTexture(t) self.texture = t return true end
    function r:GetTexture() return self.texture end
    function r:SetAtlas(a) self.atlas = a end
    function r:GetAtlas() return self.atlas end
    function r:ClearTextureSlice() end
    function r:SetColorTexture(cr, cg, cb, ca) self.color = { cr, cg, cb, ca } end
    function r:SetVertexColor(cr, cg, cb, ca) self.vertex = { cr, cg, cb, ca } end
    function r:SetVertexColorFromBoolean() end
    function r:SetTexCoord(...) self.texCoord = { ... } end
    function r:GetTexCoord() return 0, 0, 0, 1, 1, 0, 1, 1 end
    function r:SetDesaturated(v) self.desat = v end
    function r:SetFont(p, s, f) self.font = { p, s, f } return true end
    function r:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
    function r:SetTextHeight(h) self.textHeight = h end
    function r:SetText(t) self.text = t end
    function r:GetText() return self.text or "Unit" end
    function r:SetFormattedText(fmt, ...) self.text = fmt end
    function r:SetTextColor(cr, cg, cb, ca) self.textColor = { cr, cg, cb, ca } end
    function r:GetTextColor() return 1, 1, 1, 1 end
    function r:SetShadowColor() end
    function r:GetShadowColor() return 0, 0, 0, 1 end
    function r:SetShadowOffset() end
    function r:GetShadowOffset() return 1, -1 end
    function r:SetJustifyH() end
    function r:GetJustifyH() return "LEFT" end
    function r:SetDrawLayer() end
    function r:SetBlendMode() end
    function r:AddMaskTexture() end
    function r:RemoveMaskTexture() end
    function r:SetStatusBarTexture(t) self.barTex = self.barTex or BaseRegion(self) self.barTex:SetTexture(t) end
    function r:GetStatusBarTexture() self.barTex = self.barTex or BaseRegion(self) return self.barTex end
    function r:SetStatusBarColor(...) self.barColor = { ... } end
    function r:SetMinMaxValues(lo, hi) self.minVal, self.maxVal = lo, hi end
    function r:SetValue(v) self.val = v end
    function r:SetReverseFill(v) self.reverse = v end
    function r:GetReverseFill() return self.reverse or false end
    function r:SetEnabled(v)
        if not self.access then error("SetEnabled on access-denied AuraContainer") end
        self.enabled = v
    end
    function r:SetUnit(u) self.unit = u end
    function r:SetEditModePreviewEnabled() end
    function r:SetFlowLayoutAnchorPoint() end
    function r:SetFlowLayoutGrowthDirection() end
    function r:SetFlowLayoutMaximumLineSize() end
    function r:AddAuraGroup() end
    function r:SetAuraGroupMaxFrameCount() end
    function r:SetAuraGroupLayout() end
    function r:AddAuraSlot() end
    function r:SetAuraSlotCandidateFilters() end
    function r:RegisterEvent() end
    function r:RegisterUnitEvent() end
    function r:UnregisterEvent() end
    function r:UnregisterAllEvents() end
    function r:SetScript(name, fn) self.scripts[name] = fn end
    function r:HookScript(name, fn)
        local prev = self.scripts[name]
        self.scripts[name] = prev and function(...) prev(...) fn(...) end or fn
    end
    function r:CreateTexture() return BaseRegion(self) end
    function r:CreateMaskTexture() return BaseRegion(self) end
    function r:CreateFontString() return BaseRegion(self) end
    function r:CreateAnimationGroup()
        local g = BaseRegion(self)
        g.anims = {}
        function g:CreateAnimation()
            local a = BaseRegion(self)
            function a:SetOrder() end
            function a:SetDuration() end
            function a:SetFromAlpha() end
            function a:SetToAlpha() end
            function a:SetOffset() end
            function a:GetOrder() return 1 end
            function a:GetDuration() return 0.5 end
            self.anims[#self.anims + 1] = a
            return a
        end
        function g:GetAnimations() return unpack(self.anims) end
        function g:IsPlaying() return self.playing == true end
        function g:Play() self.playing = true end
        function g:Stop() self.playing = false end
        function g:SetLooping() end
        return g
    end
    return r
end

local createdFrames = {}
CreateFrame = function(kind, name, parent, template)
    local f = BaseRegion(parent)
    f.kind, f.name, f.template = kind, name, template
    createdFrames[#createdFrames + 1] = f
    return f
end
PixelUtil = { SetPoint = function(r, ...) r:SetPoint(...) end, GetNearestPixelSize = function(v) return v end }
AnchorUtil = { FlowDirection = { LeftToRight = 1, BottomToTop = 2 } }
PowerBarColor = { COMBO_POINTS = { r = 1, g = 0.8, b = 0 }, MANA = { r = 0, g = 0, b = 1 } }
Enum = Enum or {}
Enum.StatusBarInterpolation = { Immediate = 0 }
Enum.PowerType = { Mana = 0, ComboPoints = 4, Runes = 5 }
Enum.SecretTag = { Quantity = 0 }
CurveConstants = { ScaleTo100 = 1 }
hooksecurefunc = function(tbl, method, cb)
    if type(tbl) == "table" and type(method) == "string" then
        local orig = tbl[method]
        tbl[method] = function(...)
            if orig then orig(...) end
            cb(...)
        end
    end
end
wipe = function(t) for k in pairs(t) do t[k] = nil end end
canaccesstable = function(t) return type(t) == "table" and not issecretvalue(t) end
GetTime = function() return 100 end

------------------------------------------------------------------
-- 1. Platform.lua: 12.2.0.71569 build flags & secret frame safety
------------------------------------------------------------------
do
    local Suite = {}
    MSUF_NS = { L = {} }
    WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
    GameEvent = nil
    GetBuildInfo = function() return "12.2.0", "71569", "2026-12-18", 120200 end
    C_EventUtils = { IsEventValid = function() return true end }
    C_AddOns = { DoesAddOnExist = function() return false end, LoadAddOn = function() return false, "MISSING" end }
    assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))("MSUF_Suite", Suite)
    assert(Suite.Client.requiresQuantityTag == true, "12.2.0.71569 must set requiresQuantityTag")
    assert(Suite.Client.restrictsCooldownViewerItems == true, "12.2.0.71569 must set restrictsCooldownViewerItems")
    assert(Suite.Safety.IsForbidden(SECRET) == true, "12.2 Safety.IsForbidden must treat a secret object as forbidden")
    local secretFn = Secrets.New("function")
    assert(Suite.Safety.IsForbidden({ IsForbidden = secretFn }) == true,
        "12.2 Safety.IsForbidden must reject a secret IsForbidden method")
    assert(Suite.Safety.CanAnchor(SECRET) == false, "12.2 Safety.CanAnchor must reject a secret object")
    -- Use the real platform guard. Count each query about the region itself
    -- separately from the required checks of methods and native return values.
    local region, probes = BaseRegion(), 0
    local isSecret = Suite.IsSecret
    Suite.IsSecret = function(value)
        if rawequal(value, region) then probes = probes + 1 end
        return isSecret(value)
    end
    local P = { NS = Suite, Mode = { SAME_GEOMETRY = 2 }, Key = {} }
    local castPath = root .. "/MSUF_Suite_Nameplates/CastAppearance.lua"
    local geometryPath = root .. "/MSUF_Suite_Nameplates/Geometry.lua"
    assert(loadfile(castPath))("Plates", P)
    local quantity = Suite.Client.requiresQuantityTag
    Suite.Client.requiresQuantityTag = false
    assert(loadfile(geometryPath))("Plates", P)
    Suite.Client.requiresQuantityTag = quantity
    local function Probe(path, check)
        local stop = Secrets.Watch(path, { strict = true })
        assert(not check(SECRET) and not check(nil), "invalid region reached native access")
        region.forbidden = true
        assert(not check(region), "forbidden region was accepted")
        region.forbidden, region.access = false, false
        assert(not check(region), "denied region was accepted")
        region.access = true
        stop()
        local before, count = probes, 0
        debug.sethook(function() count = count + 1 end, "", 1)
        for i = 1, 100 do assert(check(region)) end
        debug.sethook()
        print(("Plate %s: %d VM, %d extra region checks"):format(path:match("[^/]+$"), count, probes - before))
        return probes - before
    end
    local castExtra = Probe(castPath, P.CastAppearance.Accessible)
    local geometryExtra = Probe(geometryPath, P.Geometry.CombatWritable)
    local modesPath = root .. "/MSUF_Suite_Nameplates/Modes.lua"
    local modes = { NS = Suite, Suite = Suite }
    Suite.NameplateKinds = { OfUnit = {}, Views = {}, Side = {} }
    Suite.NameplateExtensions = {}
    assert(loadfile(modesPath))("Plates", modes)
    assert(Probe(modesPath, modes.CanAccessContext) == 0, "context repeated the platform's region check")
    -- Exercise the real 12.2 branch too. Missing optional children are allowed,
    -- but a denied, protected or secret child must never count as missing.
    Suite.Client.requiresQuantityTag = true
    assert(loadfile(geometryPath))("Plates", modes)
    Suite.Client.requiresQuantityTag = quantity
    local writable = modes.Geometry.CombatWritable
    assert(Probe(geometryPath, writable) == 0, "combat layout repeated the 12.2 region check")
    assert(writable(nil, true) and not writable(nil) and not writable(SECRET, true))
    region.access = false
    assert(not writable(region, true))
    region.access, region.forbidden = true, true
    assert(not writable(region, true))
    region.forbidden = false
    region.protected = true
    assert(not P.Geometry.CombatWritable(region) and P.Geometry.CombatWritable(nil, true))
    assert(castExtra == 0 and geometryExtra == 0, "region was rechecked outside Safety.IsForbidden")
    Suite.IsSecret = isSecret
    assert(Suite.Safety.CanAnchor({ IsForbidden = function() return false end, IsAnchoringRestricted = secretFn }) == false,
        "12.2 Safety.CanAnchor must reject a secret IsAnchoringRestricted method")
end

------------------------------------------------------------------
-- 2. PersonalDisplay.lua: 12.2 SecureUnitButton PersonalResourceDisplayFrame
------------------------------------------------------------------
do
    createdFrames = {}
    local combat = false
    local prd = BaseRegion()
    prd.protected, prd.explicitProtected = true, true
    prd.HealthBarsContainer = BaseRegion(prd)
    prd.HealthBarsContainer.healthBar = BaseRegion(prd.HealthBarsContainer)
    prd.PowerBar = BaseRegion(prd)
    PersonalResourceDisplayFrame = prd

    local NS = {
        Public = Public, Finite = Finite, InCombat = function() return combat end,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { isForever = false, AuraBuildBlocked = function() return false end,
            RealAurasOnly = function() end, AfterAuraBuild = function() end },
        NameplateKinds = { Skinned = { friendly = false }, Views = { friendly = {} } },
    }
    local S = { ResolveTexture = function() return "tex" end, Finite = Finite, Public = Public }
    local P = { NS = NS, Suite = S, CanAccessContext = CanAccess122, ExtensionLayout = { IncomingHeals = function() end } }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/PersonalDisplay.lua"))("Plates", P)
    local mod = { active = true, config = { nameplatePersonalEnabled = true, nameplatePersonalAuras = 2,
        nameplatePersonalAuraCount = 4, nameplatePersonalAuraSize = 20 } }
    P.PersonalDisplay.Configure(mod)
    local container
    for _, f in ipairs(createdFrames) do
        if f.kind == "AuraContainer" then container = f end
    end
    assert(container, "PersonalDisplay did not create its AuraContainer")
    assert(container.mouseClick == false and container.mouseMotion == false,
        "12.2 PersonalDisplay AuraContainer must disable mouse clicks and motion over SecureUnitButton PRD")
    -- If 12.2 denies context access on the AuraContainer, Disable/Refresh must not call SetEnabled on it.
    container.access = false
    P.PersonalDisplay.Disable()
    container.access = true
    -- In combat lockdown, Refresh must defer without touching PRD children.
    combat = true
    prd.PowerBar.height = 13
    mod.config.nameplatePersonalStyle = 3
    P.PersonalDisplay.Configure(mod)
    assert(prd.PowerBar.height == 13, "12.2 PersonalDisplay mutated SecureUnitButton PRD child during combat")
    PersonalResourceDisplayFrame = nil
end

------------------------------------------------------------------
-- 3. CastAppearance.lua: secret group:GetParent() in HoldFinished
------------------------------------------------------------------
local function LoadCastStyles(NS)
    NS.RGB, NS.AnchorPoints = RGB, {}
    for _, file in ipairs({ "NameplateStyle", "NameplateCastWarning", "ShapeArt", "NameplateShape" }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))("Suite", NS)
    end
end

do
    local NS = {
        Public = Public, Finite = Finite, IsSecret = IsSecret,
        IsCombatLocked = function() return false end,
        InCombat = function() return false end,
        Safety = { HookScript = dofile(root .. "/tools/tests/suite_test_support.lua").HookScript,
            IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { isForever = false },
    }
    local P = {
        NS = NS, Suite = { Public = Public, Finite = Finite },
        CanAccess = CanAccess122,
        CastOutline = { Paint = function() return true end, Apply = function() return true end, Restore = function() return true end },
        CastTextStyle = { Paint = function() return true end, Apply = function() return true end, Restore = function() return true end },
        CastGlowStyle = { Paint = function() return true end, Apply = function() return true end, Restore = function() return true end },
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/CastAppearance.lua"))("Plates", P)
    local cast = BaseRegion()
    cast.HoldFadeOutAnim = cast:CreateAnimationGroup()
    cast.HoldFadeOutAnim:CreateAnimation()
    cast.HoldFadeOutAnim:CreateAnimation()
    cast.PlayInterruptAnims = function() end
    cast.StopInterruptAnims = function() end
    cast.Spark = BaseRegion(cast)
    cast.Icon = BaseRegion(cast)
    cast.BorderShield = BaseRegion(cast)
    P.CastAppearance.Apply(cast, { interruptDuration = 0.7, interruptShake = true, shakeStrength = 6 })
    assert(cast.HoldFadeOutAnim.scripts.OnFinished, "HoldFadeOutAnim OnFinished hook missing")
    cast.HoldFadeOutAnim.parent = SECRET
    -- Must not throw "table index is secret" when GetParent() returns a secret frame in 12.2.
    cast.HoldFadeOutAnim.scripts.OnFinished(cast.HoldFadeOutAnim)
    cast:PlayInterruptAnims()
    cast:StopInterruptAnims()
    local secretAccess = BaseRegion()
    secretAccess.CanBeAccessedInContext = Secrets.New("function")
    assert(P.CastAppearance.Accessible(secretAccess) == false,
        "CastAppearance.Accessible must reject a secret CanBeAccessedInContext method")

    LoadCastStyles(NS)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/CastOutline.lua"))("Plates", P)
    cast.CastTargetIndicator = BaseRegion(cast)
    function cast:GetIsHighlightedCastTarget() return self.aimed end
    function cast:SetIsHighlightedCastTarget(v) self.aimed = v end
    local edges, create = {}, cast.CreateTexture
    function cast:CreateTexture(...)
        local texture = create(self, ...)
        edges[#edges + 1] = texture
        return texture
    end
    local inherited, off = { targetHighlight = true, outlineSize = 0 }, { targetHighlight = true }
    NS.NameplateCastWarning.ApplyBorder(off, { castOutlineSize = 2 })
    assert(P.CastOutline.Paint(cast, inherited))
    cast:SetIsHighlightedCastTarget(true)
    assert(edges[1].shown and edges[1].height == 1 and edges[1].vertex[1] == 1, "inherited warning lost")
    assert(P.CastOutline.Paint(cast, off))
    cast:SetIsHighlightedCastTarget(false)
    cast:SetIsHighlightedCastTarget(true)
    assert(not edges[1].shown, "target changed during a cast and restored the disabled warning")
    assert(P.CastOutline.Paint(cast, inherited) and edges[1].shown, "inherited warning failed to return")
    NS.NameplateKinds = { List = {} }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/SlantedHealth.lua"))("Plates", P)
    inherited.slanted, inherited.outlineSize = true, 4
    assert(P.CastOutline.Paint(cast, inherited) and not edges[1].shown and #edges == 8 and edges[8].shown,
        "shaped castbar did not inherit all four pixels")
    off.slanted = true
    assert(P.CastOutline.Paint(cast, off) and not edges[5].shown and not edges[8].shown,
        "Off left the shaped castbar outline visible")
    inherited.outlineSize = 0
    assert(P.CastOutline.Paint(cast, inherited) and edges[5].shown and not edges[6].shown and #edges == 8,
        "shaped castbar did not reuse one rim for the inherited target warning")
    assert(P.CastOutline.Paint(cast, nil) and not edges[1].shown and cast.CastTargetIndicator.alpha == 1,
        "native cast target indicator failed to return")
    do
        local target, reads, writes = cast.CastTargetIndicator, 0, 0
        local get, set = target.GetAlpha, target.SetAlpha
        function target:GetAlpha() reads = reads + 1; return get(self) end
        function target:SetAlpha(alpha) writes = writes + 1; return set(self, alpha) end
        NS.Client.SecretCaps = { Toggle = 16 }
        NS.Client.HasSecretCaps = function(value, cap)
            assert(rawequal(value, SECRET_BOOL) and cap == 16)
            return false
        end
        cast.aimed = SECRET_BOOL
        assert(P.CastOutline.Paint(cast, inherited, true) and P.CastOutline.Paint(cast, inherited, true))
        assert(target.alpha == 1 and reads == 0 and writes == 0, "opaque target briefly hid the native warning")
        cast:SetIsHighlightedCastTarget(true)
        assert(target.alpha == 0 and writes == 1, "readable target did not replace native warning")
        cast:SetIsHighlightedCastTarget(SECRET_BOOL)
        assert(target.alpha == 1 and writes == 2, "lost native warning on restriction")
        assert(P.CastOutline.Paint(cast, off) and target.alpha == 0, "off must hide the native warning")
        assert(P.CastOutline.Paint(cast, nil) and target.alpha == 1, "disable did not restore native warning")
        target.GetAlpha, target.SetAlpha = get, set
        NS.Client.SecretCaps, NS.Client.HasSecretCaps = nil, nil
        cast.aimed = false
    end
    local art = { artwork = true, artworkNamePanel = false }
    P.CastAppearance.Apply(cast, art)
    local frame = edges[#edges - 1]
    assert(frame.shown and frame.texture:find("CastFrame.tga", 1, true))
    P.CastAppearance.Apply(cast, { artwork = true, artworkNamePanel = false, outlineSize = 0, outlineOff = true })
    assert(not frame.shown, "Off left the decorative cast frame visible")

    -- Bind and release of a settled plate: the same end state as a full
    -- paint, within a fixed number of Lua frames of the two cast files.
    local plate = BaseRegion()
    plate.Spark, plate.Border, plate.CastTargetIndicator = BaseRegion(plate), BaseRegion(plate), BaseRegion(plate)
    for _, name in ipairs({ "ShowSpark", "HideSpark", "HandleCastStart", "SetIsHighlightedCastTarget" }) do
        plate[name] = function() end
    end
    function plate:GetIsHighlightedCastTarget() return false end
    local own = #edges
    plate.CreateTexture = function(self, ...)
        local texture = create(self, ...)
        edges[#edges + 1] = texture
        return texture
    end
    local style = { showSpark = false, reverseFill = false, outlineSize = 2, targetHighlight = true }
    local function Frames(run)
        local count, result = 0, nil
        debug.sethook(function()
            local source = debug.getinfo(2, "S").source
            if source:find("CastAppearance.lua", 1, true) or source:find("CastOutline.lua", 1, true) then count = count + 1 end
        end, "c")
        result = run()
        debug.sethook()
        return count, result
    end
    local function Styled(on, message)
        local alpha = on and 0 or 1
        assert(plate.Spark.alpha == alpha and plate.Border.alpha == alpha and plate.CastTargetIndicator.alpha == alpha, message)
        for i = own + 1, own + 4 do assert(edges[i].shown == on, message) end
    end
    assert(P.CastAppearance.Apply(plate, style))
    Styled(true, "first bind was incomplete")
    assert(P.CastAppearance.Restore(plate, true))
    Styled(false, "first release was incomplete")
    local bind, bound = Frames(function() return P.CastAppearance.Apply(plate, style, nil, nil, true) end)
    assert(bound and #edges == own + 4)
    Styled(true, "a reused castbar was not styled again")
    local release, released = Frames(function() return P.CastAppearance.Restore(plate, true) end)
    assert(released)
    Styled(false, "a reused castbar was not given back")
    print(("Castbar bind %d, release %d Lua frames"):format(bind, release))
    assert(bind <= 14 and release <= 6, "castbar bind or release entered more Lua frames than needed")

    -- Each cast start hides Blizzard's spark again and takes the direction back. An empowered cast gets both back.
    assert(P.CastAppearance.Apply(plate, style))
    plate.Spark.alpha = 1
    plate:SetReverseFill(true)
    local start = Frames(function() plate:HandleCastStart() end)
    assert(plate.Spark.alpha == 0 and not plate:GetReverseFill(), "a cast start kept the native spark or direction")
    assert(start <= 8, "a cast start entered " .. start .. " Lua frames")
    plate.reverseChanneling = true
    plate:HandleCastStart()
    assert(plate.Spark.alpha == 1 and plate:GetReverseFill(), "an empowered cast lost Blizzard's spark or direction")
    plate.reverseChanneling = SECRET_BOOL
    plate:HandleCastStart()
    assert(plate.Spark.alpha == 1, "a withheld cast kind changed the spark")
    plate.reverseChanneling = nil
    plate:SetReverseFill(false)
    plate:HandleCastStart()
    Styled(true, "the cast after an empowered one was not styled")
    -- A style change can leave a recorded height: it goes back before the spark hides.
    plate.Spark.height, plate.height = 12, 20
    assert(P.CastAppearance.Apply(plate, { showSpark = true, outlineSize = 2, targetHighlight = true }))
    assert(plate.Spark.alpha == 1 and plate.Spark.height ~= 12)
    assert(P.CastAppearance.Apply(plate, style) and plate.Spark.height == 12)
    Styled(true, "a hidden spark style did not replace a sized one")
    assert(P.CastAppearance.Restore(plate, true))
    Styled(false, "a changed style was not given back")

    -- An interrupt style asks a reused castbar once whether it is visible.
    local visible, timed = 0, { showSpark = false, reverseFill = false, outlineSize = 2, targetHighlight = true, interruptDuration = .7 }
    function plate:IsVisible() visible = visible + 1 return false end
    assert(P.CastAppearance.Apply(plate, timed) and P.CastAppearance.Restore(plate, true))
    visible = 0
    bind, bound = Frames(function() return P.CastAppearance.Apply(plate, timed, nil, nil, true) end)
    assert(bound and visible == 1 and bind <= 15, "a reused interrupt style did not settle its visibility once")
    Styled(true, "a reused interrupt style was incomplete")
    assert(P.CastAppearance.Restore(plate, true))
    Styled(false, "an interrupt style was not given back")

    -- A checked castbar still answers for combat protection, and every
    -- region for itself. A refused one keeps what is owed for the retry.
    assert(P.CastAppearance.Apply(plate, style))
    local inCombat = NS.InCombat
    NS.InCombat, plate.protected = function() return true end, true
    assert(P.CastAppearance.Restore(plate, true) == false)
    Styled(true, "a protected castbar was released in combat")
    plate.protected = SECRET_BOOL
    assert(P.CastAppearance.Restore(plate, true) == false)
    Styled(true, "a castbar with withheld protection was released in combat")
    NS.InCombat, plate.protected, plate.access = inCombat, false, false
    assert(P.CastAppearance.Restore(plate) == false)
    Styled(true, "an access-denied castbar was released")
    plate.access = true
    for _, key in ipairs({ "Spark", "Border", "CastTargetIndicator" }) do
        plate[key].access = false
        assert(P.CastAppearance.Restore(plate, true) == false, key .. " denial was reported as released")
        assert(plate[key].alpha == 0, key .. " was written while denied")
        plate[key].access = true
        assert(P.CastAppearance.Restore(plate, true))
        Styled(false, key .. " lost its native alpha after a denied release")
        assert(P.CastAppearance.Apply(plate, style))
    end
    -- What a release gives back is the other owner's latest direction.
    assert(P.CastAppearance.Apply(plate, { showSpark = false, reverseFill = true, outlineSize = 2 }) and plate:GetReverseFill())
    assert(P.CastAppearance.Restore(plate, true) and not plate:GetReverseFill())
    Styled(false, "a reversed castbar was not given back")
end

------------------------------------------------------------------
-- 4. Layout.lua (NameLinkPoint) & Geometry.lua (NameWidthWithinPlate & icon helpers)
------------------------------------------------------------------
do
    local NS = {
        Public = Public, Finite = Finite, IsSecret = IsSecret,
        InCombat = function() return true end,
        IsCombatLocked = function() return true end,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { isForever = false, isMainline = true },
        NameplateStyle = {
            PlateScale = function(_, _, h, v) return h, v end,
            PlateAuraRatio = function() return 1 end,
            HasPlateSize = function() return false end,
            MirrorHeader = function() return false end,
            ClassicNativePlate = function() return false end,
            NameOnlyExtraWidth = function() return 0 end,
            Elements = { { key = "Health" }, { key = "SoftTarget" }, { key = "RaidIcon" },
                { key = "Auras" }, { key = "Buffs" }, { key = "Classification" }, { key = "HealthText", section = "health" }, { key = "Name", section = "health" },
                { key = "Level", section = "health" }, { key = "Cast", section = "castbar" },
                { key = "CastIcon", section = "castbar" }, { key = "ControlAura", section = "auras" } },
        },
        NameplateText = { Shared = function() return nil end, NameAnchor = function() return nil end,
            NameLengthLimit = function() return nil end },
        NameplateAuraDisplay = { NativeRows = {}, Scope = function() return {} end },
        NameplateExtensions = { CustomNameOnly = function() return false end },
        NameplateKinds = {
            List = { "enemy", "neutral", "friendly", "friendlyNpc" },
            Side = { enemy = "enemy", neutral = "enemy", friendly = "friendly", friendlyNpc = "friendly" },
            Views = { enemy = {}, neutral = {}, friendly = {}, friendlyNpc = {} },
            Skinned = {},
        },
    }
    local S = { Public = Public, Finite = Finite }
    local forcedNPCHealth = {}
    local enemyKey = { CenterName = "enemyCenterName", HealthWidthDelta = "enemyHealthWidthDelta",
        HealthHeightDelta = "enemyHealthHeightDelta", CastWidthDelta = "enemyCastWidthDelta",
        CastHeight = "enemyCastHeight", CastIconSize = "enemyCastIconSize" }
    local friendlyKey = { CenterName = "friendlyCenterName", HealthWidthDelta = "friendlyHealthWidthDelta",
        HealthHeightDelta = "friendlyHealthHeightDelta", CastWidthDelta = "friendlyCastWidthDelta",
        CastHeight = "friendlyCastHeight", CastIconSize = "friendlyCastIconSize" }
    local P = {
        NS = NS, Suite = S, CanAccessContext = CanAccess122,
        Mode = { SAME_GEOMETRY = 2, LOOK_BLIZZARD = 2, HIDE = 3, LEVEL_BADGE = 2, NPC_NAMES_ONLY = 3 },
        Key = { enemy = enemyKey, neutral = enemyKey, friendly = friendlyKey, friendlyNpc = friendlyKey },
        HealthNameOnly = function(uf) return not forcedNPCHealth[uf] and uf.showOnlyName end,
        PlateScope = function() return "enemy" end,
        FriendlyNames = { IsNameOnly = function() return false end },
        Textures = { OnLayout = function() end },
        Extensions = { inUse = false },
    }
    NamePlateConstants = { NAME_PLATE_WIDTH = 230, CLASSIC_NAME_PLATE_WIDTH = 152, DEBUFF_PADDING_CVAR = "nameplateDebuffPadding" }
    NamePlateSetupOptions = {
        unitNameAnchorStyle = 1, horizontalScale = 1, verticalScale = 1, insetWidth = 12,
        useClassicHealthBar = false, healthBarHeight = 20, castBarHeight = 10,
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Geometry.lua"))("Plates", P)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/PlateAnchors.lua"))("Plates", P)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Layout.lua"))("Plates", P)
    local uf = BaseRegion()
    uf.showOnlyName = SECRET
    forcedNPCHealth[uf] = true
    uf.HealthBarsContainer = BaseRegion(uf)
    uf.HealthBarsContainer.healthBar = BaseRegion(uf.HealthBarsContainer)
    uf.HealthBarsContainer.healthBar.LeftText = BaseRegion(uf.HealthBarsContainer.healthBar)
    uf.HealthBarsContainer.healthBar.Text = BaseRegion(uf.HealthBarsContainer.healthBar)
    uf.name = BaseRegion(uf)
    uf.CastBarsContainer = BaseRegion(uf)
    uf.CastBarsContainer.castBar = BaseRegion(uf.CastBarsContainer)
    uf.unit = "nameplate1"
    -- NameWidthWithinPlate must return nil safely on secret uf.showOnlyName.
    assert(P.Geometry.NameWidthWithinPlate(120, uf, NamePlateSetupOptions, { enemyTextMode = 2 }, false, 0, 12) == nil,
        "Geometry.NameWidthWithinPlate did not bail safely on secret uf.showOnlyName")
    -- Geometry icon helpers must reject secret cast/icon cleanly.
    assert(P.Geometry.CastIconZoom({}, SECRET, 120) == false, "CastIconZoom failed on secret cast")
    assert(P.Geometry.RestoreIconZoom({ iconZoom = { icon = SECRET, coords = { 0, 0, 0, 1, 1, 0, 1, 1 } } }) == false,
        "RestoreIconZoom failed on secret icon")
    -- SyncCastIconBorder must survive border.icon == nil without crashing.
    NS.NameplateStyle.CreateBorder = function() return {} end
    NS.NameplateStyle.PaintBorder = function() end
    local castForBorder = BaseRegion()
    castForBorder.Icon = BaseRegion(castForBorder)
    castForBorder.UpdateIconShown = function() end
    local ufBorder = BaseRegion()
    ufBorder.CastBarsContainer = { castBar = castForBorder }
    local iconState = {}
    assert(P.Geometry.CastIconStyle(iconState, ufBorder, { iconBorder = 1, iconBorderColor = "000000", castIconStyle = true }))
    iconState.castIconBorder.icon = nil
    castForBorder:UpdateIconShown()
    assert(iconState.castIconBorder.host.shown == false, "SyncCastIconBorder did not hide host when icon became nil")
    -- Layout.Apply in combat with HealthText offset + forcedNPCHealth + secret uf.showOnlyName
    -- hits ApplyCombatHealthText -> NameLinkPoint: must not throw comparing uf.showOnlyName == true.
    local mod = {
        active = true, pendingPlates = {}, activeUnits = { nameplate1 = uf },
        levelLabels = {}, config = { look = 1, enemy = true, enemyHealthTextOffsetX = 4, enemyHealthTextOffsetY = 2 },
    }
    NS.NameplateKinds.Views.enemy = mod.config
    P.Layout.Bind(mod)
    P.Layout.Configure(mod)
    P.Layout.Apply(uf, "enemy", "enemy")
    -- Layout.Apply in combat with a name limit + NameOnlyExtraWidth > 0 + secret uf.showOnlyName
    -- hits NativeNameLayout -> PlaceNativeName: must not throw comparing uf.showOnlyName == true.
    NS.NameplateStyle.NameOnlyExtraWidth = function() return 24 end
    P.NameText = { limits = { enemy = { pixels = 100 } } }
    P.Layout.NameLimits()
    mod.config = { look = 1, enemy = true }
    NS.NameplateKinds.Views.enemy = mod.config
    P.Layout.Configure(mod)
    P.Layout.Apply(uf, "enemy", "enemy")
end

------------------------------------------------------------------
-- 5. AuraColors.lua (Root) & AuraDisplay.lua (synchronous SPELL_DATA_LOAD_RESULT)
------------------------------------------------------------------
do
    local NS = {
        Public = Public, Finite = Finite, RGB = RGB,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { isForever = false, AuraBuildBlocked = function() return false end,
            RealAurasOnly = function() return true end, AfterAuraBuild = function() end },
        NameplateStyle = { ReplaceSlantedMask = function() end },
        NameplateKinds = {
            ENEMY = "enemy", NEUTRAL = "neutral", List = { "enemy", "neutral" },
            Skinned = { enemy = true, neutral = false },
            Key = function(scope, suffix) return scope .. suffix end,
            Views = {
                enemy = { enemy = true, enemyDotColorsEnabled = true, enemyDotAllColor = "00ff00", enemyDotNoneColor = "ff0000",
                    enemyDotWarnColor = "ffff00", enemyDotColorsData = "0:1:ff0000" },
                neutral = {},
            },
        },
        NameplateAuraColors = {
            LIMIT = 8,
            CurrentSpec = function() return 0 end,
            DecodeSpec = function() return { { id = 1, color = "ff0000", filter = { includeSpellIDs = { [1] = true } } } } end,
            Select = function(rows) return rows end,
            SelectUnchanged = function() return false end,
        },
    }
    local P = { NS = NS, Suite = { Public = Public, Finite = Finite }, CanAccessContext = CanAccess122, PlateScope = function() return "enemy" end }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/AuraColors.lua"))("Plates", P)
    -- Health bar whose parent chain ends in a secret parent in 12.2: Root() must stop cleanly.
    local mid = BaseRegion(SECRET)
    local health = BaseRegion(mid)
    local uf = BaseRegion()
    uf.HealthBarsContainer = { healthBar = health }
    P.AuraColors.Bind({ active = true, config = NS.NameplateKinds.Views.enemy }, function() end)
    P.AuraColors.Configure(NS.NameplateKinds.Views.enemy)
    P.AuraColors.Apply(uf, "nameplate1", true, nil, "enemy")
    -- Secret HealthBarsContainer and access-denied health bar must bail cleanly.
    local ufSecretBars = BaseRegion()
    ufSecretBars.HealthBarsContainer = SECRET
    P.AuraColors.Apply(ufSecretBars, "nameplate3", true, nil, "enemy")
    local ufDeniedHealth = BaseRegion()
    local deniedHealth = BaseRegion()
    deniedHealth.access = false
    ufDeniedHealth.HealthBarsContainer = { healthBar = deniedHealth }
    P.AuraColors.Apply(ufDeniedHealth, "nameplate4", true, nil, "enemy")
    -- Also test parent with CanBeAccessedInContext() == false.
    local deniedParent = BaseRegion()
    deniedParent.access = false
    local uf2 = BaseRegion()
    uf2.HealthBarsContainer = { healthBar = BaseRegion(deniedParent) }
    P.AuraColors.Apply(uf2, "nameplate2", true, nil, "enemy")
end

do
    -- AuraDisplay.SpellDataLoaded firing synchronously before plan is assigned must not crash.
    local NS = {
        Public = Public, Finite = Finite, RGB = RGB,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { isForever = false, AuraBuildBlocked = function() return false end, RealAurasOnly = function() end },
        NameplateKinds = { List = { "enemy" }, Views = { enemy = {} } },
        NameplateAuraDisplay = { Active = function() return true end, Plan = function() return nil end },
        ShapeArt = { Follow = function() return 1 end },
    }
    local P = { NS = NS, Suite = { Public = Public, Finite = Finite }, CanAccessContext = CanAccess122, PlateScope = function() return "enemy" end,
        AuraFilter = { SpellArt = function() error("must not run while plan is nil") end } }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/AuraDisplay.lua"))("Plates", P)
    -- Call SpellDataLoaded directly while plan is nil (e.g. synchronous 12.2 SPELL_DATA_LOAD_RESULT during boot).
    P.AuraDisplay.SpellDataLoaded(nil, "SPELL_DATA_LOAD_RESULT", 12345, true)
end

------------------------------------------------------------------
-- 6. 12.2 DenyTaintedAccess* (CanBeAccessedInContext == false) & secret frames across Nameplates
------------------------------------------------------------------
do
    -- KickReady: requiresQuantityTag = true disables projections, Safe rejects access-denied & secret cast.
    local projectionWrites = 0
    local engine = {
        Register = function() end, Unregister = function() end, SetActive = function() end,
        Look = function() return { show = true, style = "fill", texture = "tex", marker = true, segment = true,
            readyR = 0, readyG = 1, readyB = 0, readyA = 1, outline = 2 } end,
        SlotCount = function() return 1 end,
        FillColors = function() return {}, {}, {} end,
        SelectColor = function(a) return a end,
        Cooldown = function() return { GetEndTime = function() projectionWrites = projectionWrites + 1 return SECRET_NUM end } end,
    }
    UnitCastingDuration = function() return { GetStartTime = function() return SECRET_NUM end, GetEndTime = function() return SECRET_NUM end } end
    UnitCastingInfo = function() return "Cast", nil, nil, nil, nil, nil, nil, SECRET_BOOL end
    local NS = {
        IsSecret = IsSecret, Public = Public, Finite = Finite,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { requiresQuantityTag = true },
        HostBridge = { KickReady = function() return engine end },
    }
    local P = {
        NS = NS, Suite = { Public = Public, Finite = Finite },
        CanAccess = CanAccess122,
        Mode = { LOOK_BLIZZARD = 2, HIDE = 3 },
        Textures = { CastFill = function() return nil end, RefreshCastColors = function() end },
        CastTime = { SyncEvents = function() end },
    }
    LoadCastStyles(NS)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/KickReady.lua"))("Plates", P)
    local M = { active = true, kicks = {} }
    P.KickReady.Bind(M, function() end)
    P.KickReady.Configure()
    local deniedCast = BaseRegion()
    deniedCast.access = false
    P.KickReady.Paint(deniedCast, "enemy", "nameplate1", { look = 1, enemy = true })
    assert(M.kicks[deniedCast] == nil, "KickReady painted an access-denied 12.2 castbar")
    P.KickReady.Restore(SECRET)
    local liveCast = BaseRegion()
    P.KickReady.Paint(liveCast, "enemy", "nameplate2", { look = 1, enemy = true })
    assert(projectionWrites == 0 and M.kicks[liveCast] and M.kicks[liveCast].fillShown == true,
        "12.2 KickReady must keep fill active while disabling untagged-timestamp projections")
    engine.Look = function() return { show = true, style = "border", outline = 2 } end
    engine.RGBA = function() return 1, 0, 0, 1 end
    local state, config = M.kicks[liveCast], { look = 1, enemy = true }
    M.castbarStyle = {}
    local function PaintKick(style)
        M.castbarStyle.enemy = style
        P.KickReady.Paint(liveCast, "enemy", "nameplate2", config, "enemy")
    end
    PaintKick({ outlineSize = 4 })
    assert(state.border.borderSize == 4, "kick border ignored the plate width")
    PaintKick({ outlineSize = 3, slanted = true, slantedDirection = "RIGHT_DOWN" })
    assert(not state.borderShown and state.rimCount == 3 and state.rims[3].shown, "shaped kick border missing")
    PaintKick({ outlineSize = 1, slanted = true, slantedDirection = "LEFT_UP" })
    assert(state.rims[1].shown and not state.rims[2].shown and not state.rims[3].shown, "extra rims survived")
    PaintKick({ outlineSize = 0 })
    P.KickReady.OnCast(liveCast, "nameplate2", "UNIT_SPELLCAST_INTERRUPTIBLE")
    assert(not state.borderShown and not state.rims[1].shown, "interruptibility restored a disabled outline")
    PaintKick({})
    assert(state.border.borderSize == 2, "kick border did not restore the shared width")
end

do
    -- Text.lua: secret region and access-denied region must not call GetFont/SetFont.
    local fontReads = 0
    local denied = BaseRegion()
    denied.access = false
    function denied:GetFont() fontReads = fontReads + 1 return "Fonts\\FRIZQT__.TTF", 12, "" end
    local NS = {
        IsSecret = IsSecret,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        NameplateStyle = {}, NameplateKinds = { List = {} },
    }
    local P = {
        NS = NS, Suite = { Public = Public, Finite = Finite },
        CanAccess = CanAccess122,
        CastOutline = { Paint = function() return true end, Apply = function() return true end, Restore = function() return true end },
        CastTextStyle = { Paint = function() return true end, Apply = function() return true end, Restore = function() return true end },
        CastGlowStyle = { Paint = function() return true end, Apply = function() return true end, Restore = function() return true end },
    }
    NS.Finite = Finite
    local helper = root .. "/MSUF_Suite/Core/NameplateText.lua"
    local function Grouped(r, g, b, a)
        return IsSecret(r) or IsSecret(g) or IsSecret(b) or IsSecret(a)
    end
    for _, api in ipairs({ false, {}, Grouped }) do
        local original = hasanysecretvalues
        hasanysecretvalues = api
        NS.HasSecretValues = Support.LoadPlatform(root).HasSecretValues
        hasanysecretvalues = original
        assert(NS.HasSecretValues == (api == Grouped and Grouped or nil), "optional secret API resolved incorrectly")
        assert(loadfile(helper))("Suite", NS)
        local stop = Secrets.Watch(helper, { strict = true })
        local valid = NS.NameplateText.FiniteColor
        assert(valid(1, .2, 0, 1) and not valid(SECRET_NUM, 1, 1, 1) and not valid(1, SECRET_NUM, 1, 1))
        assert(not valid(1, 1, SECRET_NUM, 1) and not valid(1, 1, 1, SECRET_NUM))
        assert(not valid(nil, 1, 1, 1) and not valid(1, 0/0, 1, 1) and not valid(1, 1, math.huge, 1))
        stop()
    end
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Text.lua"))("Plates", P)
    P.Text.Apply(SECRET, { enabled = true }, 12, false)
    P.Text.Restore(SECRET)
    P.Text.Invalidate(SECRET)
    P.Text.RestoreHealth(SECRET)
    P.Text.ApplyCast(SECRET, { enabled = true })
    P.Text.Apply(denied, { enabled = true }, 12, false)
    assert(fontReads == 0, "Text.Apply read GetFont on an access-denied 12.2 region")
end

do
    -- PlateVisualState.lua: Safe rejects secret frames and access-denied frames.
    local NS = {
        Public = Public, Finite = Finite,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        NameplateStyle = { Gradient = {} },
        NameplateKinds = { Views = {}, Side = {} },
        NameplateExtensions = { UnitKind = function() return "enemyNpc" end },
    }
    local P = {
        NS = NS, Suite = { Public = Public, Finite = Finite },
        CanAccess = CanAccess122,
        Mode = { LOOK_BLIZZARD = 2 }, Key = {}, Roles = {}, FriendlyNames = {}, Textures = {},
        PlateScope = function() return "enemy" end, UnitKinds = {},
        HealthAppearance = { RestoreFonts = function() end },
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/PlateVisualState.lua"))("Plates", P)
    local Safe = P.BindPlateVisualState({ visuals = {}, roles = {}, facts = {}, units = {}, activeUnits = {} })
    assert(Safe(SECRET) == false, "PlateVisualState Safe did not reject secret frame")
    local denied = BaseRegion()
    denied.access = false
    assert(Safe(denied) == false, "PlateVisualState Safe did not reject access-denied 12.2 frame")
end

do
    -- TargetResource.lua: Selection() rejects access-denied plate/uf and secret HealthBarsContainer.
    local attached = 0
    local deniedPlate = BaseRegion()
    deniedPlate.access = false
    deniedPlate.UnitFrame = BaseRegion(deniedPlate)
    C_NamePlate = { GetNamePlateForUnit = function() return deniedPlate end }
    local NS = {
        Public = Public, Finite = Finite, InCombat = function() return false end,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { isForever = false },
        NameplateKinds = {
            List = { "enemy" }, Skinned = { enemy = true }, Side = { enemy = "enemy" },
            Views = { enemy = { targetClassResource = true, targetClassResourceWidth = 80,
                targetClassResourceHeight = 8, targetClassResourceY = -4 } },
        },
        HostBridge = {
            ClassPowerPlate = function() return nil end,
            TargetResourceFrame = function() return nil end,
            NameplateResource = function() return 4, function() attached = attached + 1 return 3 end, function() return 5 end, "COMBO_POINTS" end,
        },
    }
    local P = {
        NS = NS, CanAccessContext = CanAccess122, PlateScope = function() return "enemy" end,
        PlateConfig = function() return NS.NameplateKinds.Views.enemy end,
        SkinAllowed = function() return true end,
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/TargetResource.lua"))("Plates", P)
    P.TargetResource.Configure({ active = true, pendingPlates = {}, config = { targetClassResource = true } })
    P.TargetResource.Selection()
    assert(P.TargetResource.targetUF == nil, "TargetResource.Selection bound an access-denied 12.2 plate")
    -- NameText.lua: ReadLabel and OnNativeName survive secret uf, secret uf.name, and access-denied frame.
    local onNativeName
    local prevHook = hooksecurefunc
    hooksecurefunc = function(name, fn) if name == "CompactUnitFrame_UpdateName" then onNativeName = fn end end
    local textGets = 0
    local NS = {
        Public = Public, Finite = Finite, IsSecret = IsSecret,
        IsCombatLocked = function() return false end,
        Client = { requiresQuantityTag = true },
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        NameplateText = {
            Compile = function() return { enabled = true, displayName = true } end,
            CustomNameColor = function() return nil end,
            FontStyle = function() return { size = 12 } end,
            ResolveSize = function() return 12 end,
            Format = function(_, v) return v end,
            PaintColor = function() return true end,
        },
        NameplateKinds = {
            List = { "enemy" }, Side = { enemy = "enemy" },
            Views = { enemy = { look = 1, enemy = true } }, Skinned = { enemy = true },
        },
    }
    local P = {
        NS = NS, Suite = { Public = Public, Finite = Finite },
        Mode = { LOOK_BLIZZARD = 2 },
        Layout = { NameLimits = function() end },
        FriendlyNames = { OwnsColor = function() return false end },
    }
    NS.NameplateKinds.OfUnit = {}
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Modes.lua"))("Plates", P)
    P.PlateScope = function() return "enemy" end
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/NameText.lua"))("Plates", P)
    local stopNameTextWatch = Secrets.Watch(root .. "/MSUF_Suite_Nameplates/NameText.lua", { strict = true })
    local deniedUF = BaseRegion()
    deniedUF.name = BaseRegion(deniedUF)
    deniedUF.name.GetText = function() textGets = textGets + 1 return "Mob" end
    deniedUF.access = false
    P.NameText.Bind({ active = true, activeUnits = { nameplate1 = deniedUF }, pendingPlates = {}, config = { enemy = true } })
    P.NameText.Configure({ enemy = true })
    hooksecurefunc = prevHook
    P.NameText.Apply(deniedUF, "enemy", "nameplate1")
    assert(textGets == 0, "NameText.Apply read GetText on an access-denied 12.2 plate")
    -- Secret uf, access-denied uf, secret uf.name, and secret UpdateNameOverride in hook must not throw or read GetText.
    assert(onNativeName, "NameText did not hook CompactUnitFrame_UpdateName")
    onNativeName(SECRET)
    local foreign = setmetatable({}, { __index = function(_, key)
        error("native name hook queried an unowned frame: " .. key)
    end })
    onNativeName(foreign)
    onNativeName(deniedUF)
    assert(textGets == 0, "NameText 12.2 hook read GetText on an access-denied plate")
    -- Acquire normally. A later loss of access must not expose the label,
    -- even though the hook can now find this frame in its private map.
    deniedUF.access = true
    P.NameText.Apply(deniedUF, "enemy", "nameplate1")
    assert(textGets > 0 and P.NameText.states[deniedUF].unit == "nameplate1", "failed to acquire nameplate")
    textGets = 0
    deniedUF.access = false
    onNativeName(deniedUF)
    deniedUF.access, deniedUF.name.access = true, false
    onNativeName(deniedUF)
    deniedUF.name.access, deniedUF.UpdateNameOverride = true, SECRET
    onNativeName(deniedUF)
    assert(textGets == 0, "mapped name hook bypassed context or override checks")
    deniedUF.UpdateNameOverride = nil
    onNativeName(deniedUF)
    assert(textGets > 0, "mapped hook did not recover when access returned")
    local secretNameUF = BaseRegion()
    secretNameUF.name = BaseRegion(secretNameUF)
    P.NameText.Bind({ active = true, activeUnits = { nameplate2 = secretNameUF }, pendingPlates = {}, config = { enemy = true } })
    P.NameText.Apply(secretNameUF, "enemy", "nameplate2")
    secretNameUF.name = SECRET
    onNativeName(secretNameUF)
    local secretOverrideUF = BaseRegion()
    secretOverrideUF.name = BaseRegion(secretOverrideUF)
    secretOverrideUF.UpdateNameOverride = SECRET
    P.NameText.Bind({ active = true, activeUnits = { nameplate3 = secretOverrideUF }, pendingPlates = {}, config = { enemy = true } })
    P.NameText.Apply(secretOverrideUF, "enemy", "nameplate3")
    assert(P.NameText.states[secretOverrideUF].unit == "nameplate3")
    onNativeName(secretOverrideUF)
    stopNameTextWatch()
end

------------------------------------------------------------------
-- 7. Options 12.2 FrameAPITooltip:SetText (IsProtectedFunction = true) combat guard
------------------------------------------------------------------
do
    local combat, tipWrites = true, 0
    local capturedTips = {}
    local function MakeMenu()
        local m = {}
        function m:CreateTitle() end
        function m:CreateButton(label, cb)
            local row = {}
            function row:SetTooltip(fn) capturedTips[#capturedTips + 1] = fn end
            function row:CreateRadio(l, g, s)
                local sub = {}
                function sub:SetTooltip(fn) capturedTips[#capturedTips + 1] = fn end
                return sub
            end
            return row
        end
        function m:CreateCheckbox(l, g, s) return self:CreateButton(l, s) end
        return m
    end
    local P = {
        Combat = function() return combat end,
        Tr = function(s) return s end,
        Get = function() return true end,
        Available = function() return true end,
        AnchoredContextMenu = function(_, build) build(nil, MakeMenu()) end,
        NameplatesEditorLayers = { NPCWorldNames = function() return false end },
        NameplatesPreviewState = { Setting = function() return 1 end },
        NameplatesWorkspace = { Kind = function() return "enemy" end },
        Suite = { Client = { isForever = false }, NameplateExtensions = { SkinKeys = { enemy = "enemySkinEnabled" } } },
    }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesLayoutTemplates.lua"))("Opts", P)
    -- Open out of combat, then enter combat before hovering tooltip.
    combat = false
    P.NameplatesLayoutTemplates.Open({ scope = "enemy" }, BaseRegion())
    assert(#capturedTips > 0, "NameplatesLayoutTemplates did not register menu tooltips")
    combat = true
    local tip = { SetText = function() tipWrites = tipWrites + 1 end, AddLine = function() tipWrites = tipWrites + 1 end }
    for _, fn in ipairs(capturedTips) do fn(tip) end
    assert(tipWrites == 0, "12.2 NameplatesLayoutTemplates called protected tooltip:SetText during combat")
    combat = false
    capturedTips[1](tip)
    assert(tipWrites == 1, "NameplatesLayoutTemplates skipped tooltip:SetText outside combat")
end

------------------------------------------------------------------
-- 8. Real Modes.lua CanAccess under 12.2 (requiresQuantityTag = true)
------------------------------------------------------------------
do
    local NS = {
        Public = Public, Finite = Finite, IsSecret = IsSecret,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { requiresQuantityTag = true },
        NameplateKinds = { OfUnit = { enemyNpc = "enemy" }, Views = { enemy = {} }, Side = { enemy = "enemy" } },
        NameplateExtensions = {},
    }
    local P = { NS = NS, Suite = { Public = Public, Finite = Finite } }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Modes.lua"))("Plates", P)
    local live, denied, forbidden = BaseRegion(), BaseRegion(), BaseRegion()
    denied.access, forbidden.forbidden = false, true
    local secretCheck = BaseRegion()
    secretCheck.CanBeAccessedInContext = Secrets.New("function")
    local secretResult = BaseRegion()
    function secretResult:CanBeAccessedInContext() return SECRET_BOOL end
    assert(P.CanAccess(live) == true, "Modes.CanAccess rejected a live 12.2 frame")
    assert(P.CanAccess(nil) == false, "Modes.CanAccess accepted nil")
    assert(P.CanAccess(SECRET) == false, "Modes.CanAccess accepted a secret frame")
    assert(P.CanAccess(denied) == false, "Modes.CanAccess accepted a 12.2 access-denied frame")
    assert(P.CanAccess(forbidden) == false, "Modes.CanAccess accepted a forbidden frame")
    assert(P.CanAccess(secretCheck) == false, "Modes.CanAccess accepted a secret CanBeAccessedInContext method")
    assert(P.CanAccess(secretResult) == false, "Modes.CanAccess accepted a secret CanBeAccessedInContext return value")
    -- Modes.CanAccess must not add an extra Lua frame hop via CanAccessPublic.
    local modesFrames = 0
    debug.sethook(function()
        local info = debug.getinfo(2, "S")
        if info and info.source and info.source:find("Modes.lua", 1, true) then modesFrames = modesFrames + 1 end
    end, "c")
    assert(P.CanAccess(live) == true)
    debug.sethook()
    assert(modesFrames == 1, "Modes.CanAccess entered " .. modesFrames .. " Lua frames in Modes.lua (expected 1)")
end

------------------------------------------------------------------
-- 9. 12.2 hot-path duplicate-probe and write budgets
------------------------------------------------------------------
do
    -- 9a. Geometry.Ready122 must not re-check Safety.IsForbidden via ReadyBase.
    local forbidCalls, accessCalls = 0, 0
    local NS = {
        Public = Public, Finite = Finite, IsSecret = IsSecret,
        Safety = { IsForbidden = function(f) forbidCalls = forbidCalls + 1 return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { requiresQuantityTag = true, isForever = false },
        NameplateStyle = {
            PlateGeometry = function(_, s) return 10, s.healthBarHeight, s.castBarHeight, s.castIconWidth, s.castIconHeight end,
            CastDimensions = function(_, _, ch, iw, ih) return ch, iw, ih end,
        },
    }
    local P = {
        NS = NS, Mode = { SAME_GEOMETRY = 2 },
        Key = setmetatable({}, { __index = function(t, p)
            t[p] = setmetatable({}, { __index = function(k, s) k[s] = p .. s return k[s] end })
            return t[p]
        end }),
        CanAccess = function(f) accessCalls = accessCalls + 1 return CanAccess122(f) end,
        CanAccessPublic = function(f) accessCalls = accessCalls + 1 return CanAccess122(f) end,
        CanAccessContext = function(f) accessCalls = accessCalls + 1 return CanAccess122(f) end,
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Geometry.lua"))("Plates", P)
    local uf = BaseRegion()
    uf.CastBarsContainer = BaseRegion(uf)
    uf.HealthBarsContainer = BaseRegion(uf)
    uf.CastBarsContainer.castBar = BaseRegion(uf.CastBarsContainer)
    uf.CastBarsContainer.castBar.Icon = BaseRegion(uf.CastBarsContainer.castBar)
    local setup = { insetWidth = 12, castBarToHealthBarSpacing = 2, healthBarHeight = 12, castBarHeight = 10,
        castIconWidth = 12, castIconHeight = 12, horizontalScale = 1, verticalScale = 1, useClassicHealthBar = false }
    local state = {}
    forbidCalls, accessCalls = 0, 0
    assert(P.Geometry.Apply(state, uf, setup, { barGeometry = 2 }, true, "enemy", 0) == 12)
    assert(accessCalls == 4 and forbidCalls == 0,
        ("Geometry.Ready122 rechecked IsForbidden (%d access, %d forbid)"):format(accessCalls, forbidCalls))
    local zero, cast = { 0, 0 }, uf.CastBarsContainer.castBar
    local plan = { zeroCast = true, Cast = zero, CastText = zero, CastTime = zero, CastIcon = zero, CastShield = zero, CastTarget = zero }
    local probes = 0
    state.offsets = setmetatable({}, { __index = function() probes = probes + 1 end })
    assert(P.Geometry.CastOffsets(state, uf, plan, setup, true, 0, {}))
    assert(probes == 0, "a zero cast plan visited unchanged child offsets")
    -- Same cast after reuse. A previous offset must be released even though the next plan is zero.
    P.Geometry.Offset(state, cast, 7, -3, true)
    assert(cast.offsetX == 7 and cast.offsetY == -3)
    assert(P.Geometry.CastOffsets(state, uf, plan, setup, true, 0, {}))
    assert(cast.offsetX == 0 and cast.offsetY == 0 and not next(state.offsets), "cast kept its previous unit's offset")
end

do
    -- 9b. Text.Restore and Text.RestoreCast must skip access checks on untouched / non-casting regions.
    local accessCalls = 0
    local NS = {
        Public = Public, Finite = Finite, IsSecret = IsSecret, HasSecretValues = hasanysecretvalues,
        Client = { requiresQuantityTag = true },
        NameplateText = { FiniteColor = function(r, g, b, a) return Finite(r) and Finite(g) and Finite(b) and Finite(a) end },
        NameplateStyle = {}, NameplateKinds = { List = {}, Views = {}, Side = {} },
    }
    local S = { Public = Public, Finite = Finite, SetFont = function(r, f, h, fl) return r:SetFont(f, h, fl) end, FontRevision = 1 }
    local P = {
        NS = NS, Suite = S,
        CanAccess = function(f) accessCalls = accessCalls + 1 return CanAccess122(f) end,
        CanAccessPublic = function(f) accessCalls = accessCalls + 1 return CanAccess122(f) end,
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Text.lua"))("Plates", P)
    local untouched = BaseRegion()
    P.Text.Restore(untouched)
    assert(accessCalls == 0, "Text.Restore probed CanAccess on an untouched region (" .. accessCalls .. ")")
    local cast = BaseRegion()
    cast.shown = false
    cast.Text, cast.CastTargetNameText = BaseRegion(cast), BaseRegion(cast)
    P.Text.ApplyCast(cast, { enabled = true, size = 12, font = "custom.ttf", flags = "OUTLINE" })
    accessCalls = 0
    P.Text.RestoreCast(cast)
    assert(accessCalls == 0, "Text.RestoreCast probed CanAccess on a castbar that never showed (" .. accessCalls .. ")")
    cast.shown = true
    P.Text.ApplyCast(cast, { enabled = true, size = 14, font = "custom.ttf", flags = "OUTLINE" })
    assert(cast.Text.font[1] == "custom.ttf" and cast.CastTargetNameText.font[1] == "custom.ttf")
    cast.Text.access = false
    P.Text.RestoreCast(cast)
    assert(cast.Text.font[1] == "custom.ttf" and cast.CastTargetNameText.font[1] == "Fonts\\FRIZQT__.TTF")
    cast.Text.access = true
    P.Text.RestoreCast(cast)
    assert(cast.Text.font[1] == "Fonts\\FRIZQT__.TTF", "cast label not restored after temporary access denial")
end

do
    -- 9c. Level.PaintNative must skip Protected/Safe probes for nil LevelFrame and already-settled alpha.
    local accessCalls, protectCalls = 0, 0
    local NS = {
        Public = Public, Finite = Finite, IsSecret = IsSecret,
        IsCombatLocked = function() return true end,
        Client = { isForever = false },
        NameplateStyle = {},
    }
    local P = {
        NS = NS, Suite = { Public = Public, Finite = Finite },
        Mode = { LOOK_BLIZZARD = 2, LEVEL_BADGE = 2 },
        Key = setmetatable({}, { __index = function(t, p)
            t[p] = setmetatable({}, { __index = function(k, s) k[s] = p .. s return k[s] end })
            return t[p]
        end }),
        PlateConfig = function() return { look = 1, enemy = true, enemyLevelEnabled = false } end,
        Geometry = { LevelBadgeShown = function() return false end },
        CanAccess = function(f) accessCalls = accessCalls + 1 return CanAccess122(f) end,
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Level.lua"))("Plates", P)
    local mod = { nativeLevelAlphas = {}, levelLabels = {}, pendingPlates = {} }
    P.Level.Bind(mod)
    local uf = BaseRegion()
    uf.HealthBarsContainer = BaseRegion(uf)
    uf.PlayerLevelDiffFrame = BaseRegion(uf)
    uf.PlayerLevelDiffFrame.alpha = 0
    uf.LevelFrame = nil
    local function WrapProtected(r)
        local orig = r.IsProtected
        function r:IsProtected() protectCalls = protectCalls + 1 return orig(self) end
    end
    WrapProtected(uf); WrapProtected(uf.HealthBarsContainer); WrapProtected(uf.PlayerLevelDiffFrame)
    P.Level.PaintNative(uf, "enemy", false, { look = 1, enemy = true, enemyLevelEnabled = false })
    assert(protectCalls == 0 and accessCalls == 1,
        ("Level.PaintNative probed Protected or nil LevelFrame unnecessarily (%d access, %d protect)"):format(accessCalls, protectCalls))

    -- Absent labels need no access check. Existing labels must pass it before use.
    local label = BaseRegion(uf)
    accessCalls, label._suiteLevelShown = 0, false
    P.Level.Hide(uf)
    assert(accessCalls == 0, "a missing level number was asked for access")
    mod.levelLabels[uf] = label
    P.Level.Hide(uf)
    assert(accessCalls == 1, "an existing level number needs an access check")
    accessCalls = 0
    label._suiteLevelShown, label.shown, label.access = true, true, false
    P.Level.Hide(uf)
    assert(label.shown and label._suiteLevelShown, "a denied level number was written")
    label.access = true
    P.Level.Hide(uf)
    assert(not label.shown and label._suiteLevelShown == false and accessCalls == 2)

    -- Withheld protection counts as protected.
    uf.PlayerLevelDiffFrame.alpha, uf.protected = 1, SECRET_BOOL
    P.Level.PaintNative(uf, "enemy", false, { look = 1, enemy = true, enemyLevelEnabled = false })
    assert(uf.PlayerLevelDiffFrame.alpha == 1 and mod.pendingPlates[uf], "withheld protection allowed a level write in combat")
end

do
    -- 9d. Selection.Apply must paint selectedBorder once (not twice) when a highlighted plate overrides it.
    local NS = {
        Public = Public, Finite = Finite, IsSecret = IsSecret, RGB = RGB,
        IsCombatLocked = function() return false end,
        Safety = { IsForbidden = function(f) return IsSecret(f) or (f and f:IsForbidden() == true) end },
        Client = { isForever = false },
        NameplateKinds = { List = { "enemy" }, Views = { enemy = {} }, Side = { enemy = "enemy" }, Skinned = { enemy = true } },
    }
    LoadCastStyles(NS)
    NS.NameplateStyle.Decor = NS.NameplateStyle.Decor or { DimAlpha = function() return 1 end }
    local P = {
        NS = NS, Suite = { Public = Public, Finite = Finite },
        Mode = { KEEP = 1, CUSTOMIZE = 2, HIDE = 3 },
        Textures = { HasHealthBackground = function() return true end },
        Mouseover = { IsHovered = function() return false end },
        Roles = { grouped = true },
    }
    NamePlateHealthBarMixin = { UpdateSelectionBorder = function() end }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Selection.lua"))("Plates", P)
    P.Selection.Configure({ enemy = {
        enemy = true, selectionBorder = 1, selectionDim = 1,
        highlightTarget = true, highlightTargetColor = "ffffff", highlightTargetWidth = 2,
    } })
    local uf = BaseRegion()
    local health = BaseRegion(uf)
    health.isTarget = true
    local border = BaseRegion(health)
    local borderAlphaWrites = 0
    function border:SetAlpha(a) borderAlphaWrites = borderAlphaWrites + 1 self.alpha = a end
    health.selectedBorder = border
    local outline = NS.NameplateStyle.CreateBorder(health)
    P.Selection.Apply(health, true, uf, "enemy", outline, 1, "000000")
    assert(borderAlphaWrites == 1 and border.alpha == 0,
        ("Selection.Apply wrote selectedBorder alpha %d times (expected 1)"):format(borderAlphaWrites))
end

print("Nameplates 12.2.0 PTR2 contract passed")
