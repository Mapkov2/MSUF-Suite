local root = assert(arg[1])
local secret, combat, target, focus = {}, false, "nameplate1", "nameplate1"
local created, calls = {}, 0
local function Public(v) return not rawequal(v, secret) end
local function NoValues() error("decoration queried gameplay values or restricted geometry") end
UnitHealth, UnitHealthMax, UnitPower = NoValues, NoValues, NoValues
local nativeStyle = "0"
NamePlateSetupOptions = { useClassicHealthBar = false }
C_CVar = { GetCVar = function(key)
    if key == "nameplateStyle" then return nativeStyle end
    if key == "nameplateSelectedScale" then return "1.1" end
end }
UnitIsUnit = function(unit, other)
    local value = other == "target" and target or focus
    if rawequal(value, secret) then return secret end
    return unit == value
end
local Frame
Frame = function(kind, parent)
    local f = { kind = kind, parent = parent, shown = true, points = {}, hooks = {}, width = 100, height = 20 }
    created[#created + 1] = f
    function f:IsForbidden() return self.forbidden or self.parent and self.parent:IsForbidden() or false end
    function f:IsProtected() return self.protected or self.parent and self.parent:IsProtected() or false end
    local function Write(self)
        assert(not self:IsForbidden(), "forbidden region written")
        assert(not (combat and self:IsProtected()), "protected write in combat")
        calls = calls + 1
    end
    function f:SetShown(v) Write(self); self.shown = v end
    function f:Show() self:SetShown(true) end
    function f:Hide() self:SetShown(false) end
    function f:IsShown() return self.shown end
    function f:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function f:SetPoint(...) Write(self); self.points[#self.points + 1] = { ... } end
    function f:ClearAllPoints() Write(self); self.points = {} end
    function f:SetAllPoints(owner) Write(self); self.allPoints = owner end
    function f:SetWidth(value) Write(self); self.width = value end
    function f:SetHeight(value) Write(self); self.height = value end
    function f:SetSize(w, h) Write(self); self.width, self.height = w, h end
    function f:SetAlpha(v) Write(self); self.alpha = v end
    function f:SetColorTexture(...) Write(self); self.color = { ... } end
    function f:SetVertexColor(...) Write(self); self.vertex = { ... } end
    function f:SetTexture(v) Write(self); self.texture = v end
    function f:SetBlendMode(v) Write(self); self.blend = v end
    function f:HookScript(key, fn) self.hooks[key] = fn end
    function f:CreateTexture() return Frame("Texture", self) end
    f.GetWidth, f.GetHeight, f.GetPoint, f.GetRect = NoValues, NoValues, NoValues, NoValues
    if kind == "StatusBar" then
        f.fill = Frame("Texture", f)
        function f:GetStatusBarTexture() return self.fill end
        function f:SetStatusBarTexture(v) Write(self); self.fill.texture = v end
        function f:SetMinMaxValues(lo, hi) Write(self); self.min, self.max = lo, hi end
        function f:SetValue(v) Write(self); self.value = v end
    end
    return f
end
CreateFrame = function(kind, _, parent) return Frame(kind, parent) end
local NS = { Client = { isForever = false, isMainline = true }, Text = function(v) return v end,
    Public = Public, IsSecret = function(v) return rawequal(v, secret) end, IsCombatLocked = function() return combat end,
    Safety = { IsForbidden = function(f) return f and f:IsForbidden() end },
    RGB = function(hex) return tonumber(hex:sub(1,2),16)/255, tonumber(hex:sub(3,4),16)/255, tonumber(hex:sub(5,6),16)/255 end }
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("Core", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("Core", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("Core", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/Nameplates.lua"))("Core", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateDependencies.lua"))("Core", NS)
do
    local rules = NS.SuiteCatalog.nameplates.rules
    local arrow = rules.enemyTargetStyle.choiceIcons[10]
    assert(arrow:match("Chevron%.tga$") and NS.NameplateStyle.TargetLabels[10] == "MSUF arrow")
    assert(rules.enemyFocusMarkerStyle.choiceIcons[2] == arrow and NS.NameplateStyle.MarkerLabels[2] == "MSUF arrow")
    assert(rules.mouseoverMarkerStyle.choiceIcons[3] == arrow and NS.NameplateStyle.HoverLabels[3] == "MSUF arrow")
    assert(rules.enemyCastImportantMarker.choiceIcons[3] == arrow and rules.enemyCastOnYouMarker.choiceIcons[3] == arrow)
end
local config = {}
for key, rule in pairs(NS.SuiteCatalog.nameplates.rules) do config[key] = rule.default end
config.nativeStyle, config.barGeometry = 2, 2
assert(NS.SuiteCatalog.nameplates.cvars.nameplateSelectedScale)
local Draw = assert(NS.NameplateStyle.Decor)
assert(not Draw.Plan(config, "enemy").active and not Draw.Plan(config, "friendly").active)
assert(Draw.TargetScale(config, 1.1) == 1.1)
config.targetScaleEnabled, config.targetScalePercent = true, 130
assert(Draw.TargetScale(config, 1.1) == 1.3)
local function Plate(kind)
    local uf = Frame("Button")
    local health, cast = Frame(kind or "StatusBar", uf), Frame("StatusBar", uf)
    uf.HealthBarsContainer = { healthBar = health }
    return uf, health, cast
end
config.enemyOuterFrame, config.enemyShadowEnabled = true, true
config.enemyGlowEnabled, config.enemyGlowMode = true, 2
config.enemyThresholdEnabled, config.enemyFocusMarker = true, true
config.enemyTextureEnabled, config.enemyFillTexture = true, 2
config.enemyBorderStyle = 2
local p = Draw.Plan(config, "enemy")
local uf, health, cast = Plate()
local s = { parent = uf, health = health, cast = cast }
Draw.Paint(s, p, true, true, true)
assert(s.combined.outer.host:IsVisible() and not (s.single.outer and s.single.outer.host:IsVisible()))
assert(s.thresholdBar.value == .2 and s.threshold.points[1][3] == "TOPRIGHT")
assert(s.focusMarker.points[1][3] == "LEFT" and s.focusMarker.points[1][4] == -56)
assert(not s.finish and not p.texture, "a legacy setting revived the retired texture overlay")
config.enemyFocusMarkerStyle = 5
Draw.Paint(s, Draw.Plan(config, "enemy"), true, true, true)
assert(s.focusMarker.texture:find("Slim.tga", 1, true), "focus shape not applied")
config.enemyFocusMarkerStyle = 1
Draw.Paint(s, p, true, true, true)
assert(s.focusMarker.texture:find("Focus.tga", 1, true), "original focus diamond not restored")
local count, before = #created, calls
for _ = 1, 100 do Draw.Paint(s, p, true, true, true) end
assert(#created == count and calls == before, "warm paint created objects or rewrote unchanged native properties")
Draw.Paint(s, p, false, false, false)
assert(s.single.outer.host:IsVisible() and not s.combined.outer.host:IsVisible())
assert(not s.focusMarker:IsShown() and not (s.single.glow and s.single.glow.host:IsShown()))
Draw.Paint(s, p, true, true, true)
assert(s.combined.shadow.host:IsShown())
-- A cast show or hide only toggles painted rings; a hide forgets them, and a hidden plan change paints at the next show.
Draw.Hide(s)
Draw.Paint(s, p, true, true, true)
assert(s.combined.shadow.host:IsShown() and s.combined.outer.host:IsShown(), "a paint after a hide left the rings hidden")
local outerSize = config.enemyOuterFrameSize
config.enemyOuterFrameSize = 3
local resized = Draw.Plan(config, "enemy")
Draw.Paint(s, resized, true, true, false)
Draw.Paint(s, resized, true, true, true)
assert(s.combined.outer.host:IsShown() and s.combined.outer.size == 3, "a cast show reused rings painted for an older plan")
config.enemyOuterFrameSize = outerSize
p = Draw.Plan(config, "enemy")
Draw.Paint(s, p, false, false, false)
Draw.Paint(s, p, false, false, true)
Draw.Paint(s, p, false, false, false)
assert(s.single.outer.host:IsShown() and not s.single.glow.host:IsShown(), "a cast hide showed the glow of an untargeted plate")
Draw.Paint(s, p, true, true, true)
s.cast = Frame("StatusBar", uf)
Draw.Paint(s, p, true, true, true)
assert(s.combined.outer.last == s.cast, "a new castbar kept the rings anchored to the old one")
s.cast = cast
Draw.Paint(s, p, true, true, true)
config.enemyOuterFrame = false
p = Draw.Plan(config, "enemy")
Draw.Paint(s, p, true, true, true)
assert(not s.combined.shadow.host:IsShown(), "disabled joined frame retained stale decoration")
for _, key in ipairs({ "HealthWidthDelta", "HealthOffsetX", "HealthOffsetY", "CastOffsetX", "CastOffsetY",
    "CastIconOffsetX", "CastIconOffsetY" }) do
    for _, value in ipairs({ -20, 20 }) do
        config["enemy" .. key], config.enemyOuterFrame = value, true
        p = Draw.Plan(config, "enemy")
        assert(not p.joined, "offset bars must use separate enclosing frames")
        Draw.Paint(s, p, true, true, true)
        assert(s.single.outer.host:IsVisible() and s.castOnly.outer.host:IsVisible())
        assert(s.castOnly.outer.first == cast and s.castOnly.outer.last == cast)
        config["enemy" .. key] = 0
    end
end
p = Draw.Plan(config, "enemy")
assert(p.joined, "style lifecycle control must start with join-eligible geometry")
Draw.Paint(s, p, true, true, true)
assert(s.combined.outer.host:IsVisible(), "style lifecycle control did not start joined")
NamePlateSetupOptions.useClassicHealthBar = true
nativeStyle, config.nativeStyle = "6", 8
Draw.Paint(s, p, true, true, true)
assert(s.castOnly.outer.host:IsVisible() and s.single.outer.host:IsVisible(),
    "native style change reused stale joined geometry")
NamePlateSetupOptions.useClassicHealthBar = false
nativeStyle, config.nativeStyle = "0", 2
NS.Client.isForever, config.barGeometry = true, 1
assert(not Draw.Plan(config,"enemy").joined, "native Forever badge reservation needs separate frames")
NS.Client.isForever, config.barGeometry = false, 2
health.shown = false
for _, region in ipairs({ s.single.outer.host, s.castOnly.outer.host, s.threshold, s.focusMarker }) do
    assert(not region:IsVisible() or region == s.castOnly.outer.host, "names-only health retained ghost decoration")
end
health.shown, cast.shown = true, false
-- Preview bars are Buttons, not StatusBars; only the explicit sample fill exists.
local pu, pb, pc = Plate("Button")
local ps = { parent = pu, health = pb, cast = pc }
Draw.Paint(ps, Draw.Plan(config,"enemy"), true, true, false)
assert(ps.single.glow.host:IsVisible(), "preview frame lost its glow")
local plateSupport = dofile(root .. "/tools/tests/suite_test_support.lua")
plateSupport.NameplateKinds(root, NS)
local function Views(config) return plateSupport.NameplateViews(NS, config) end
local private = { NS = NS }
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Decor.lua"))("Nameplates", private)
local owner = { config = config, active = true, pendingPlates = {} }
local Runtime = private.Decor
owner.barSettings = Views(owner.config)
Runtime.Configure(owner)
combat = true
local cu, ch, cc = Plate()
local oldCount = #created
Runtime.Paint(cu, ch, cc, "enemy", "nameplate1")
assert(#created > oldCount and not owner.pendingPlates[cu], "new unprotected combat plate did not receive decoration")
local function GlowCount(bar)
    local count = 0
    for _, region in ipairs(created) do
        if region.kind == "Frame" and region.parent == bar and region.alpha == .25 and region:IsVisible() then
            count = count + 1
        end
    end
    return count
end
assert(GlowCount(ch) > 0)
-- The native driver can bind and paint B before PLAYER_TARGET_CHANGED.
do
    local second, bar, castBar = Plate()
    target = "nameplate2"
    Runtime.Paint(second, bar, castBar, "enemy", "nameplate2")
    Runtime.TargetChanged(second)
    assert(GlowCount(ch) == 0 and GlowCount(bar) > 0, "early target paint left both plates glowing")
    local writes, objects = calls, #created
    Runtime.TargetChanged(second)
    Runtime.Paint(second, bar, castBar, "enemy", "nameplate2")
    assert(calls == writes and #created == objects, "steady target rewrote or recreated decoration")
    target = "nameplate1"
    Runtime.TargetChanged(cu)
    Runtime.Paint(cu, ch, cc, "enemy", "nameplate1")
    assert(GlowCount(bar) == 0 and GlowCount(ch) > 0, "event-first target switch lost the new glow")
    cu.protected, target = true, "nameplate2"
    Runtime.Paint(second, bar, castBar, "enemy", "nameplate2")
    assert(owner.pendingPlates[cu] and GlowCount(bar) > 0, "lost a deferred glow clear in combat")
    cu.protected, owner.pendingPlates[cu] = false, nil
    Runtime.Paint(cu, ch, cc, "enemy", "nameplate1")
    assert(GlowCount(ch) == 0, "the deferred plate retained the old target glow")
    target = "nameplate1"
    Runtime.Paint(cu, ch, cc, "enemy", "nameplate1")
    assert(GlowCount(ch) > 0 and GlowCount(bar) == 0)
end
target = "nameplate2"
Runtime.TargetChanged(nil)
assert(GlowCount(ch) == 0, "target change without target arrows retained the previous glow")
target, focus = secret, secret
Runtime.Paint(cu, ch, cc, "enemy", "nameplate1")
cc.shown = secret
cc.hooks.OnHide(cc)
target, focus, cc.shown = "nameplate1", "nameplate1", true
local protected, ph, pc = Plate()
protected.protected = true
oldCount = #created
Runtime.Paint(protected, ph, pc, "enemy", "nameplate2")
assert(owner.pendingPlates[protected] and #created == oldCount, "protected combat plate was mutated")
cu.forbidden = true
Runtime.Paint(cu, ch, cc, "enemy", "nameplate1")
Runtime.Restore(ch)
cu.forbidden, combat = false, false
Runtime.Disable()
assert(not Runtime.inUse)

-- A plate can glow without a solid rim. Exercise the same plan on a recycled bar and the editor sample.
local function CheckOutline(kind, forever)
    NS.Client.isForever, NS.Client.isMainline = forever, not forever
    local parent, bar = Plate(kind)
    local state = { parent = parent, health = bar }
    local settings = { look = 1, enemy = true, enemyOutlineMode = 3, enemyBorderSize = 1, enemyBorderStyle = 2,
        enemyOuterFrame = true, enemyGlowEnabled = true, enemyGlowMode = 2, enemyGlowColor = "ffcc44", enemyEffectSize = 5 }
    local function Paint()
        local plan = Draw.Plan(settings, "enemy")
        Draw.Paint(state, plan, true, false, false)
        return plan
    end
    Paint()
    local rings = state.single
    assert(rings.outer.host:IsVisible() and rings.double.host:IsVisible() and rings.glow.host:IsVisible())
    settings.enemyOutlineMode = 4
    local off = Paint()
    assert(off.borderSize == 0 and not rings.outer.host:IsVisible() and not rings.double.host:IsVisible())
    assert(rings.glow.host:IsVisible() and rings.glowSoft.host:IsVisible() and rings.glow.color == "ffcc44"
        and rings.glow.size == 5, "Frame outline Off removed or changed the target glow")
    assert(off.active, "the glow alone must keep the decoration active")
    local objects, writes = #created, calls
    for _ = 1, 100 do Draw.Paint(state, off, true, false, false) end
    assert(#created == objects and calls == writes, "steady glow without an outline rewrote the bar")
    Draw.Paint(state, off, false, false, false)
    assert(not rings.glow.host:IsVisible() and not rings.glowSoft.host:IsVisible(), "glow remained after deselection")
    settings.enemyGlowMode = 3
    local focusOnly = Paint()
    assert(not rings.glow.host:IsVisible())
    Draw.Paint(state, focusOnly, false, true, false)
    assert(rings.glow.host:IsVisible() and not rings.outer.host:IsVisible())
    settings.enemyGlowMode = 1
    Draw.Paint(state, Draw.Plan(settings, "enemy"), false, false, false)
    assert(rings.glow.host:IsVisible() and not rings.double.host:IsVisible())
    settings.enemyGlowEnabled = false
    assert(not Paint().active and not rings.glow.host:IsVisible())
    settings.enemyGlowEnabled, settings.enemyOutlineMode = true, 3
    Paint()
    assert(rings.outer.host:IsVisible() and rings.double.host:IsVisible() and rings.glow.host:IsVisible())
end
CheckOutline("StatusBar", false)
CheckOutline("Button", false)
CheckOutline("StatusBar", true)
CheckOutline("Button", true)
print("Nameplate decoration: native/preview painters, lifecycle, guarded combat and zero-write warm paint passed")
