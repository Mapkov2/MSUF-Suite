-- Check the actual layout, skin and cast icon owners together on both clients.
local function noop() end
local function no() return false end
PixelUtil = { SetPoint = function(r, ...) r:SetPoint(...) end }
C_NamePlate = {GetNamePlateForUnit = noop}
NamePlateSetupOptions = {castBarToHealthBarSpacing = 2, useClassicCastBar = true, useClassicHealthBar = true, spellNameInsideCastBar = true}
InCombatLockdown, UnitAffectingCombat, issecretvalue = no, no, no
function hooksecurefunc(obj, k, fn)
    local prior = obj[k]
    obj[k] = function(...) if prior then prior(...) end fn(...) end
end
local function region(parent)
    local r = { parent = parent, points = {}, shown = true, alpha = 1, SetColorTexture = noop, IsProtected = no }
    function r:SetHeight(h) self.h = h end
    function r:SetTexCoord(...) self.uv = { ... } end
    function r:ClearAllPoints() self.points = {} end
    function r:SetAllPoints(target) self.all = target end
    function r:SetPoint(...) self.points[#self.points+1] = {...} end
    function r:SetWidth(n) self.w = n end
    function r:CreateTexture() return region(self) end
    function r:GetTexture() return self.asset end
    function r:SetTexture(id) self.asset = id end
    function r:GetAlpha() return self.alpha end
    function r:SetAlpha(n) self.alpha = n end
    function r:IsShown() return self.shown end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:SetShown(v) self.shown = v end
    function r:GetTexCoord() return 0, 0, 0, 1, 1, 0, 1, 1 end
    return r
end
function CreateFrame(_, _, parent) return region(parent) end
local function run(root, build, forever)
    MSUF_NS = {Client = {Flavor = "Mainline", IsForever = forever}}
    GetBuildInfo = function() return "", "", "", build end
    local ns = {AnchorPoints = {}, NameplateStyle = {Elements = {}, HighlightOrder = noop, HasPlateSize = no},
        NameplateText = {Shared = noop, NameAnchor = noop}}
    local plan
    local p = {NS = ns, Suite = ns, TargetResource = {Configure = noop, Attach = noop, Restore = noop},
        PlateAnchors = {Plan = function(value, view) if view == ns.NameplateKinds.Views.enemy then plan = value end end}}
    local function loadCore(file, tbl) assert(loadfile(root.."/MSUF_Suite/Core/"..file..".lua"))("MSUF_Suite", tbl) end
    for _, file in ipairs({"Platform", "NameplateExtensions", "Catalog/NameplateKindData", "NameplateKinds"}) do loadCore(file, ns) end
    local borderNS = {AnchorPoints = {}, RGB = function() return 0, 0, 0 end}
    loadCore("NameplateStyle", borderNS)
    ns.NameplateStyle.CreateBorder = borderNS.NameplateStyle.CreateBorder
    ns.NameplateStyle.PaintBorder = borderNS.NameplateStyle.PaintBorder
    ns.Safety.HookScript = noop
    for _, file in ipairs({"Modes", "Geometry", "Layout", "EasyFeatures", "ExtensionLayout"}) do
        assert(loadfile(root.."/MSUF_Suite_Nameplates/"..file..".lua"))("MSUF_Suite_Nameplates", p)
    end
    p.CanAccessContext = function(r) return r ~= nil end
    p.Geometry.AuraStyles = noop
    local cast, health = region(), region()
    local native, copy = region(cast)
    cast.Icon = native
    native:SetTexture(135812)
    function cast:GetHeight() return 9 end
    function health:GetHeight() return 14 end
    function cast:CreateTexture()
        copy = region(self)
        return copy
    end
    local uf = {CastBarsContainer = {castBar = cast}, IsProtected = no}
    p.UnitKinds[uf] = "enemyNpc"
    local cfg = {enemy = true, enemyLook = 3, enemyCastEnabled = 2, enemyCastDisplay = 2, enemyCastSpellIcon = true, enemyCastIconZoom = 200,
        enemyCastIconBorderSize = 2, enemyCastIconRelativeAnchor = 5}
    local owner, state = {active = true, config = cfg, pendingPlates = {}}, { }
    local ext = {uf = uf, cast = cast, health = health, prefix = "enemy", scope = "enemy", owner = owner}
    cfg.enemyCastIconCombinedHeight, cfg.enemyCastIconRelativeAnchor = true, 1
    ns.NameplateKinds.Resolve(cfg)
    p.EasyFeatures.Configure(owner)
    p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", true)
    assert(#copy.points == 2 and copy.points[1][2] == health and copy.points[2][2] == cast)
    cfg.enemyCastIconOffsetX, cfg.enemyCastIconOffsetY = 4, -3
    local function paint(combined, border, anchor)
        cfg.enemyCastIconRelativeAnchor = anchor
        cfg.enemyCastIconCombinedHeight, cfg.enemyCastIconBorder = combined, border
        ns.NameplateKinds.Resolve(cfg)
        local view = ns.NameplateKinds.Views.enemy
        p.Layout.Configure()
        p.EasyFeatures.Configure(owner)
        if plan.castIconStyle or state.castIconStyle then assert(p.Geometry.CastIconStyle(state, uf, plan)) end
        p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", view.enemy and view.look ~= 2)
        ext.plan = ns.NameplateExtensions.Plan(cfg)
        assert(ext.plan.enemy.iconAnchor == anchor)
        p.ExtensionLayout.Anchors(ext, true)
        local b = state.castIconBorder
        local target = anchor > 3 and health or cast
        local right = anchor == 3 or anchor == 5
        assert(b and b.host.parent == cast and native.points[1][2] == target)
        local visible = (copy and copy.shown and copy.alpha > 0) and copy or native
        assert(visible.alpha > 0 and visible.shown and visible.asset == 135812)
        assert(b.host.shown == border)
        assert(visible == (combined and copy or native))
        if combined then
            local pt = visible.points[1]
            assert(pt[2] == target and pt[3]:find(right and "RIGHT" or "LEFT"), "combined icon on wrong side")
            assert(pt[4] == (right and 7 or 1) and pt[5] == -3, "combined icon offsets lost")
            assert(visible.w == 25 and visible.h == 25 and pt[1]:find(anchor > 3 and "TOP" or "BOTTOM"))
        end
        if border then
            assert(b.host.all == visible, "border host detached from visible icon")
            for _, e in ipairs(b.edges) do
                assert(e.points[1][2] == visible and e.points[2][2] == visible, "border edge detached from visible icon")
            end
        end
    end
    paint(false, true, 5)
    paint(true, true, 5)
    paint(true, false, 5)
    paint(true, true, 3)
    paint(true, true, 2)
    paint(true, true, 4)
    paint(false, true, 4)
    paint(true, true, 5)
    paint(false, true, 5)
    paint(true, true, 5)
    local prior, priorCopy, oldBorder, oldIcon = cast, copy, state.castIconBorder, native
    p.EasyFeatures.Restore(uf)
    assert(native.alpha == 1 and not priorCopy.shown, "restoring combined icon did not return native alpha")
    local function replaceCast()
        cast = region()
        native = region(cast)
        cast.Icon = native
        native:SetTexture(135812)
        function cast:GetHeight() return 9 end
        function cast:CreateTexture()
            copy = region(self)
            return copy
        end
        uf.CastBarsContainer.castBar, ext.cast = cast, cast
        ext.layoutPlan = nil
        copy = nil
    end
    replaceCast()
    paint(true, true, 5)
    assert(not oldBorder.enabled and not oldBorder.host.shown, "orphan cast border still enabled")
    assert(native.uv and native.uv[1] == .25 and oldIcon.uv[1] == 0, "zoom cache survived cast replacement")
    assert(copy.parent == cast and not priorCopy.shown, "copy retained the previous cast bar")
    local oldNative, oldCopy = native, copy
    function oldNative:CanBeAccessedInContext() return false end
    replaceCast()
    p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", true)
    assert(owner.pendingPlates[uf] and native.alpha == 1 and not copy, "failed restore rebound a new cast bar")
    oldNative.CanBeAccessedInContext = nil
    paint(true, true, 5)
    assert(oldNative.alpha == 1 and not oldCopy.shown and copy.parent == cast, "old icon restoration lost")
    local shownCopy = copy
    prior:UpdateIconShown()
    assert(not oldBorder.host.shown, "stale hook reactivated the old border")
    assert(copy == shownCopy and copy.shown, "stale hook repainted an unrelated cast")
    print("Combined icon anchor and border passed", build)
end
run(assert(arg[1]), 120200, false)
run(arg[1], 16002, true)
