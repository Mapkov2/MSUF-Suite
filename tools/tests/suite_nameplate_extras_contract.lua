local root = assert(arg[1])
local plateSupport = dofile(root .. "/tools/tests/suite_test_support.lua")
local Secrets = plateSupport.StrictSecrets(root)
Secrets.Install()
Secrets.GUARD_NAMES.falsy.Public = true
local secret = Secrets.New("number")
local locked = Secrets.New("boolean")
local combat, value, maximum, target, active, trade, power = false, secret, 5, "nameplate1", true, false, 4
local reads, geometry, created, frames, castReads = 0, 0, 0, {}, 0
local function Public(v) return not issecretvalue(v) end
local function RGB(hex) return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 end
local function Frame(parent)
    created = created + 1
    local f = { parent = parent, alpha = 1, shown = true, textures = {}, scripts = {}, events = {}, height = 8 }
    function f:CanBeAccessedInContext() return not self.sealed end
    function f:IsProtected() return self.protected == true end
    function f:GetParent() return self.parent end
    function f:SetAlpha(a) self.alpha = a end
    function f:GetAlpha() return self.alpha end
    function f:IsShown() return self.shown end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:SetShown(v) self.shown = v end
    function f:SetSize(w,h) geometry = geometry + 1 self.width, self.height = w,h end
    function f:SetWidth(w) geometry = geometry + 1 self.width = w end
    function f:GetHeight() return self.height end
    function f:SetHeight(h) self.height = h end
    function f:SetPoint(...) self.point = { ... }; geometry = geometry + 1 end
    function f:GetParent() return self.parent end
    function f:SetParent(p) self.parent = p end
    function f:ClearAllPoints() geometry = geometry + 1 end
    function f:SetAllPoints(p) self.anchor = p end
    function f:SetMinMaxValues(a,b) self.min, self.max = a,b end
    function f:SetValue(v) self.value = v end -- native sink, including opaque power
    function f:SetStatusBarTexture(p) self.texture = p end
    function f:SetStatusBarColor(...) self.color = {...} end
    function f:GetStatusBarTexture() return self.fill end
    function f:SetTexture(p) self.texture = p end
    function f:GetTexture() return self.texture end
    function f:SetBlendMode(mode) self.blendMode = mode end
    function f:SetGradient(...) self.gradient = { ... } end
    function f:AddMaskTexture(mask)
        assert(not combat and not self.mask, "duplicate mask or mask added in combat")
        self.mask = mask
    end
    function f:RemoveMaskTexture(mask)
        assert(not combat and self.mask == mask, "wrong mask or mask removed in combat")
        self.mask = nil
    end
    function f:SetColorTexture(...) self.color = {...} end
    function f:SetVertexColor(...) self.color = {...} end
    function f:SetVertexColorFromBoolean(v,yes,no) self.boolean, self.yes, self.no = v,yes,no end
    function f:SetTextColor(...) self.color = {...} end
    function f:GetTextColor() return unpack(self.color or {1,1,1,1}) end
    function f:SetTexCoord(...) self.coords = {...} end
    function f:EnableMouse() end
    function f:CreateTexture() local t = Frame(self) self.textures[#self.textures+1] = t return t end
    function f:SetScript(s,fn) assert(s ~= "OnUpdate", "extras added polling") self.scripts[s] = fn end
    function f:HookScript(s,fn) assert(s ~= "OnUpdate", "extras added polling") self.scripts[s] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:RegisterUnitEvent(e,u) assert(u == "player") self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:UnregisterAllEvents() self.events = {} end
    return f
end
function CreateFrame(_, _, parent) local f = Frame(parent) frames[#frames+1] = f return f end
function CreateColor(...) return {...} end
function hooksecurefunc(o,k,fn) local old = assert(o[k]); o[k] = function(self,...) old(self,...) fn(self,...) end end
function UnitIsUnit(unit,other) return unit == target and other == "target" end
function UnitCastingInfo() castReads=castReads+1 if active then return "Spell", "Spell", 123, 0, 1, trade, 1, locked end end
function UnitChannelInfo() end
NamePlateSetupOptions = { castBarToHealthBarSpacing = 2 }
PowerBarColor = { COMBO_POINTS = {r=1,g=.8,b=0}, RUNES = {r=.5,g=.5,b=.5} }
local plates, hover = {}, nil
C_NamePlate = { GetNamePlateForUnit = function(unit) return plates[unit == "target" and target or unit] end }
local ns = { Public = Public, Finite = function(v) return Public(v) and type(v) == "number" end,
    InCombat = function() return combat end, Safety = { IsForbidden = function(f) return f.forbidden end },
    Client = { isForever = arg[2] == "Forever" }, RGB = RGB,
    ResolveTexture = function(p) if p and p ~= "" then return p end end }
local config = { look = 1, enemyTargetPatternTexture = "pattern", enemyTargetPatternAlpha = 35,
    neutralTargetPatternTexture = "pattern", neutralTargetPatternAlpha = 35,
    friendlyTargetPatternTexture = "pattern", friendlyTargetPatternAlpha = 35,
    friendlyNpcTargetPatternTexture = "pattern", friendlyNpcTargetPatternAlpha = 35,
    castHealthColors = true, threatNameColor = true, threatFrameColor = true, enemyThreatLostColor = "ff0000",
    targetClassResource = true, targetClassResourceWidth = 100, targetClassResourceHeight = 5, targetClassResourceY = -6,
    castIconCombinedHeight = true, castSeamLine = true }
ns.IsSecret = issecretvalue
ns.AnchorPoints, ns.AnchorLabels = { "CENTER" }, { "Center" }
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateExtensions.lua"))("Suite", ns)
ns.NameplateStyle = { SharedBars = function() end, BarSettings = function(view) return view end, HighlightOrder = function() return { "target", "focus", "mouseover" } end,
    CreateBorder = function() return {} end, PaintBorder = function(b,_,size,hex) b.size,b.hex = size,hex end }
local reaction, fighting, player = 4, false, false
function UnitIsPlayer() return player end
function UnitReaction() return reaction end
function UnitAffectingCombat() return fighting end
ns.HostBridge = { ClassPowerPlate = function() return nil end, NameplateResource = function()
    return power, function() reads = reads + 1 return value end, function() return maximum end, "COMBO_POINTS"
end }
local function CanAccessContext(f)
    if not Public(f) or not f or ns.Safety.IsForbidden(f) then return false end
    local check = f.CanBeAccessedInContext
    if not Public(check) then return false end
    if not check then return true end
    local ok = check(f)
    return Public(ok) and ok == true
end
local p = { NS = ns, UnitKinds = {}, CanAccess = CanAccessContext, CanAccessContext = CanAccessContext, PlateConfig = function(uf) return ns.NameplateKinds.Views[uf.isFriend and "friendly" or "enemy"] end, PlateScope = function(uf) return uf.isFriend and "friendly" or "enemy" end, Mouseover = { IsHovered = function(f) return hover == f end },
    FriendlyNames = { IsNameOnly = function(frame) return frame.nameOnly == true end },
    SkinAllowed = function() return true end, RoleKey = { ThreatLost = { color = "enemyThreatLostColor", enabled = "enemyThreatLostEnabled" } } }
local owner = { active = true, config = config, barSettings = {}, pendingPlates = {} }
local function Load(name) assert(loadfile(root .. "/MSUF_Suite_Nameplates/" .. name .. ".lua"))("Nameplates",p) end
plateSupport.IconSampling(root, ns)
plateSupport.NameplateKinds(root, ns)
local function Views(config) return plateSupport.NameplateViews(ns, config) end
Load("TargetResource")
Load("EasyFeatures")
local stop = Secrets.Watch(root .. "/MSUF_Suite_Nameplates/EasyFeatures.lua", {strict=true})
local uf, health, cast = Frame(), Frame(), Frame()
uf.name = Frame()
uf.isFriend, uf.isPlayer = false, false
health.fill = Frame(health)
uf.HealthBarsContainer = { healthBar = health }
uf.CastBarsContainer = { castBar = cast }
cast.Icon, cast.unit = Frame(cast), "nameplate1"
cast.Icon.texture = 123
for _,name in ipairs({"HandleCastStart","UpdateInterruptibleState","PlayInterruptAnims","PlayFinishAnim","UpdateIconShown"}) do cast[name] = function() end end
plates.nameplate1 = { UnitFrame = uf }
owner.barSettings = Views(config)
owner.config = plateSupport.NameplateConfig(ns, config)
p.EasyFeatures.Configure(owner)
p.EasyFeatures.Paint(uf,health,cast,"enemy","nameplate1",true,"ThreatLost")
assert(uf.name.color[1] == 1 and uf.name.color[2] == 0)
local tint, pattern
for _,t in ipairs(health.textures) do if t.texture == "pattern" then pattern=t elseif rawequal(t.boolean,locked) then tint=t end end
assert(tint and pattern and pattern.shown, "opaque cast lock or target pattern missing")
-- Disabling cast health colors mid-cast while the seam stays on hides the tint
-- immediately and keeps the seam; re-enabling repaints the same live cast.
do
    local seam
    for _, t in ipairs(cast.textures) do if t.height == 1 then seam = t end end
    config.enemyCastHealthColors = false
    owner.barSettings = Views(config)
    owner.config = plateSupport.NameplateConfig(ns, config)
    p.EasyFeatures.Configure(owner)
    p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", true, "ThreatLost")
    assert(not tint.shown, "disabling cast health colors mid-cast left the cast tint visible")
    assert(not seam or seam.shown, "disabling cast health colors hid the cast seam")
    local hide, calls = tint.Hide, 0
    tint.Hide = function(...) calls = calls + 1 return hide(...) end
    for _ = 1, 100 do p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", true, "ThreatLost") end
    tint.Hide = hide
    assert(calls == 0, "disabled cast colors repeated Hide " .. calls .. " times")
    config.enemyCastHealthColors = true
    owner.barSettings = Views(config)
    owner.config = plateSupport.NameplateConfig(ns, config)
    p.EasyFeatures.Configure(owner)
    p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", true, "ThreatLost")
    assert(tint.shown, "re-enabling cast health colors did not repaint the live cast tint")
end
p.SlantedHealth = setmetatable({}, { __index = function(_, key)
    error("warm pattern paint looked up SlantedHealth." .. key)
end })
for _ = 1, 100 do p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", true, "ThreatLost") end
p.SlantedHealth = nil
assert(rawequal(tint.boolean,locked), "cast lock was transformed in Lua")
assert(cast.Icon.alpha == 0, "combined icon did not replace the native icon visually")
do
    local copy
    for _, texture in ipairs(cast.textures) do if texture.texture == 123 then copy = texture end end
    local function Crop(icon, inset)
        local c = assert(icon.coords)
        assert(math.abs(c[1] - inset) < 1e-6 and math.abs(c[2] - (1 - inset)) < 1e-6
            and c[3] == c[1] and c[4] == c[2], "wrong cast icon crop at inset " .. inset)
    end
    local function Paint(combined, zoom)
        config.castIconCombinedHeight, config.enemyCastIconZoom = combined, zoom
        owner.config = plateSupport.NameplateConfig(ns, config)
        p.EasyFeatures.Configure(owner)
        p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", true, "ThreatLost")
        assert(copy.shown == combined and cast.Icon.alpha == (combined and 0 or 1))
    end
    Crop(copy, .08)
    Paint(true, 200)
    Crop(copy, .29)
    local coords = copy.coords
    cast.Icon.texture = 456
    cast:UpdateIconShown()
    assert(copy.texture == 456 and copy.coords == coords, "spell swap rewrote the combined crop")
    Paint(true, 200)
    assert(copy.coords == coords, "unchanged zoom repainted the combined icon")
    local isShown, reads = cast.Icon.IsShown, 0
    cast.Icon.IsShown = function(self) reads = reads + 1 return isShown(self) end
    Paint(false, 200)
    cast.Icon.IsShown = isShown
    assert(reads == 0, "disabling the combined icon queried native visibility")
    Paint(true, 150)
    Crop(copy, .22)
    cast.Icon.texture = 123
    Paint(true, nil)
    Crop(copy, .08)
end
do
    local options = { Suite = ns, NameplatesPreviewState = { Value = function(m, key) return m[key] end } }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewDecor.lua"))("Options", options)
    local metrics = { enemy = true, look = 3, styled = true, enemyCastIconZoom = 200, enemyCastIconRelativeAnchor = 1,
        nativeBarHeight = 10, heightDelta = 1, castHeight = 12, castSpacing = 2, iconWidth = 15, iconHeight = 15,
        view = { castIconCombinedHeight = true } }
    local sample = { prefix = "enemy", metrics = metrics, castIconFill = Frame(), castIcon = Frame(), cast = Frame(), bar = Frame() }
    local function Place(_, icon, ...) icon:ClearAllPoints() icon:SetPoint(...) end
    options.NameplatesPreviewDecor.CastIcon(sample, Place)
    assert(sample.castIcon.width == 25 and sample.castIcon.point[1] == "BOTTOMRIGHT")
    assert(math.abs(sample.castIconFill.coords[1] - .29) < 1e-6, "combined preview lost its tile crop")
    metrics.view.castIconCombinedHeight = false
    options.NameplatesPreviewDecor.CastIcon(sample, Place)
    assert(sample.castIcon.width == 15 and sample.castIcon.point[1] == "TOPLEFT")
    assert(sample.castIconFill.coords[1] == .25, "native preview inherited the combined crop")
end
p.EasyFeatures.SetOpacity(uf,.5)
assert(pattern.alpha == .175 and tint.alpha == .5, "layer fade discarded the configured pattern opacity")
cast:UpdateInterruptibleState(locked)
assert(tint.alpha == .5, "interruptibility change reset the health layer fade")
local castBefore = castReads
cast:UpdateIconShown()
cast:HandleCastStart()
assert(castReads == castBefore + 1, "one cast start performed duplicate spell queries")
local watcher = assert(frames[1])
local row = assert(frames[2])
assert(row.bars and #row.bars == 5 and rawequal(row.bars[1].value,secret))
local before, geom = reads, geometry
for _=1,100 do watcher.scripts.OnEvent(watcher,"UNIT_POWER_UPDATE","player","ENERGY") end
assert(reads == before and geometry == geom, "unrelated power rebuilt resources")
watcher.scripts.OnEvent(watcher,"UNIT_POWER_UPDATE","player","COMBO_POINTS")
assert(reads == before + 1 and geometry == geom, "matching power did more than one read or rebuilt geometry")
value = 0
watcher.scripts.OnEvent(watcher,"UNIT_POWER_UPDATE","player","COMBO_POINTS")
assert(row.alpha == 1 and row.bars[1].value == 0, "zero resource was treated as a missing resource")
active = false
cast:PlayFinishAnim()
assert(not tint.shown)
p.EasyFeatures.Paint(uf,health,cast,"enemy","nameplate1",true,"ThreatLost")
assert(not tint.shown, "native post-cast hold reactivated the cast health tint")
uf.name:SetTextColor(.2,.3,.4,1)
p.EasyFeatures.NativeName(uf)
assert(uf.name.color[2] == 0, "native name refresh erased threat tint")
p.EasyFeatures.Role(uf,nil)
assert(uf.name.color[1] == .2 and uf.name.color[2] == .3, "threat release restored an obsolete name color")
target = nil
p.EasyFeatures.Selection("target")
assert(not pattern.shown and row.alpha == 0)
target = "nameplate1"
p.EasyFeatures.Added()
assert(pattern.shown, "target plate reappearance missed its pattern")
combat, uf.protected = true,true
p.EasyFeatures.Restore(uf,true)
assert(row.alpha == 0, "protected owner orphaned visible resource pips")
combat, uf.protected = false,false
p.EasyFeatures.Restore(uf,true)
assert(not pattern.shown and cast.Icon.alpha == 1)
p.EasyFeatures.Paint(uf,health,cast,"enemy","nameplate2",true,nil)
assert(not pattern.shown, "pooled frame inherited the previous target")
config.enemyTargetPatternTexture, config.enemyTargetPatternAlpha = "enemy", 60
config.neutralTargetPatternTexture, config.neutralTargetPatternAlpha = "neutral", 0
config.friendlyTargetPatternTexture = ""
config.friendlyNpcTargetPatternTexture, config.friendlyNpcTargetPatternAlpha = "npc", 80
owner.barSettings = Views(config)
owner.config = plateSupport.NameplateConfig(ns, config)
p.EasyFeatures.Configure(owner)
p.EasyFeatures.Paint(uf, health, cast, "enemy", "nameplate1", true)
assert(pattern.shown and pattern.texture == "neutral" and pattern.alpha == 0, "neutral scoped pattern or zero opacity lost")
p.EasyFeatures.SetOpacity(uf, 1)
fighting = true
p.EasyFeatures.UpdatePatternScope(uf, "nameplate1")
assert(pattern.shown and pattern.texture == "enemy" and pattern.alpha == .6, "engaged neutral did not use the enemy pattern")
uf.isFriend, uf.isPlayer, player = true, true, true
p.EasyFeatures.Paint(uf, health, cast, "friendly", "nameplate1", true)
assert(not pattern.shown, "an explicit empty player pattern inherited an old texture")
uf.isPlayer, player, reaction = false, false, 5
p.EasyFeatures.Paint(uf, health, cast, "friendly", "nameplate1", true)
assert(pattern.shown and pattern.texture == "npc" and pattern.alpha == .8, "friendly NPC inherited the player pattern")
config.friendlyNpcTargetPatternTexture, config.friendlyNpcHoverPatternTexture = "", "npc-hover"
config.friendlyNpcHoverPatternAlpha = 25
owner.barSettings = Views(config)
owner.config = plateSupport.NameplateConfig(ns, config)
p.EasyFeatures.Configure(owner)
p.EasyFeatures.Paint(uf, health, cast, "friendly", "nameplate1", true)
assert(p.EasyFeatures.hoverPatterns and not pattern.shown, "hover-only pattern should register before the unit is hovered")
hover = uf
p.EasyFeatures.Hover(uf)
assert(pattern.shown and pattern.texture == "npc-hover" and pattern.alpha == .25)
hover = nil
p.EasyFeatures.Hover(uf)
assert(not pattern.shown, "leaving a hovered nameplate kept its pattern")
owner.active = false
owner.barSettings = Views(config)
owner.config = plateSupport.NameplateConfig(ns, config)
p.EasyFeatures.Configure(owner)
assert(not next(watcher.events), "disabled resources retained event subscriptions")
active = true
cast:HandleCastStart()
assert(not tint.shown, "disabled cast hook painted a stale frame")
assert(not owner.extras and not p.EasyFeatures.enabled, "disabled feature gates disagree")
local violations = stop()
assert(#violations == 0, table.concat(violations,"\n"))
do
    local targetFrame = Frame()
    ns.HostBridge.TargetResourceFrame = function() return targetFrame end
    owner.active = true
    config.look, config.targetUnitFrameResource = 2, true
    config.targetUnitFrameResourceWidth, config.targetUnitFrameResourceHeight, config.targetUnitFrameResourceY = 114, 5, -8
    owner.config = plateSupport.NameplateConfig(ns, config)
    p.TargetResource.Configure(owner)
    local unitFrameRow
    for _, frame in ipairs(frames) do if frame.parent == targetFrame and frame.unitFrame then unitFrameRow = frame end end
    assert(unitFrameRow and unitFrameRow.point[1] == "TOPLEFT" and unitFrameRow.point[2] == targetFrame)
    assert(unitFrameRow.point[5] == -8 and unitFrameRow.width == 114)
    local called = reads
    value = secret
    watcher.scripts.OnEvent(watcher, "UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
    assert(rawequal(unitFrameRow.bars[1].value, secret) and reads == called + 1)
    combat = true
    maximum = 6
    watcher.scripts.OnEvent(watcher, "UNIT_MAXPOWER", "player")
    assert(unitFrameRow.alpha == 0 and #unitFrameRow.bars == 5, "resource row resized during combat")
    combat = false
    watcher.scripts.OnEvent(watcher, "PLAYER_REGEN_ENABLED")
    assert(unitFrameRow.alpha == 1 and #unitFrameRow.bars == 6, "resource row did not resume after combat")
    owner.active = false
    owner.config = plateSupport.NameplateConfig(ns, config)
    p.TargetResource.Configure(owner)
    assert(unitFrameRow.alpha == 0 and not next(watcher.events))

    -- Forever only: the opt-in illustrated dots on the target frame.
    local plays = 0
    local function Animated(region)
        function region:CreateAnimationGroup()
            local group = { playing = false }
            function group:CreateAnimation()
                local animation = {}
                for _, name in ipairs({ "SetFromAlpha", "SetToAlpha", "SetDuration" }) do animation[name] = function() end end
                return animation
            end
            function group:Play() self.playing, plays = true, plays + 1 end
            function group:Stop() self.playing = false end
            return group
        end
        return region
    end
    local createTexture = targetFrame.CreateTexture
    local baseCreate = CreateFrame
    CreateFrame = function(kind, name, parent)
        local frame = baseCreate(kind, name, parent)
        local make = frame.CreateTexture
        function frame:CreateTexture(...) return Animated(make(self, ...)) end
        return frame
    end
    ns.HostBridge.TargetResourceDotMedia = function() return "fill", "back", "rim" end
    maximum, value, combat = 5, 0, false
    owner.active, config.targetUnitFrameResourceStyle = true, 2
    owner.config = plateSupport.NameplateConfig(ns, config)
    p.TargetResource.Configure(owner)
    local dots = unitFrameRow.dots
    if not ns.Client.isForever then
        assert(not dots and #unitFrameRow.bars == 6 and unitFrameRow.bars[1].shown, "dots must stay Forever-only")
    else
        assert(dots and #dots == 5 and not unitFrameRow.bars[1].shown, "the dot row did not replace the segments")
        assert(dots[1].fill.min == 0 and dots[5].fill.max == 5 and dots[1].width == dots[1].height, "dots are not round sinks")
        local function Count(e) watcher.scripts.OnEvent(watcher, e or "UNIT_POWER_UPDATE", "player", "COMBO_POINTS") end
        local function Rim(i) return dots[i].rim.color[1] end
        assert(plays == 0 and dots[1].fill.value == 0, "laying out the row flashed")
        value = 2
        Count()
        assert(plays == 2 and dots[1].pulse.playing and dots[2].pulse.playing and dots[1].fill.value == 2,
            "gaining two points did not flash both")
        dots[1].pulse:Stop()
        dots[2].pulse:Stop()
        value = 3
        Count()
        assert(plays == 3 and dots[3].pulse.playing and not dots[2].pulse.playing
            and dots[3].flash.color[2] == .8, "a gained point did not flash in the combo color")
        value = 1
        Count()
        assert(plays == 5 and dots[2].pulse.playing and dots[3].flash.color[1] == 1
            and dots[3].flash.color[3] == 1 and not dots[1].pulse.playing, "spent points did not flash")
        local beforeFill = plays
        value = 5
        Count()
        assert(unitFrameRow.full and Rim(1) == 1 and Rim(5) == 1, "a full row did not light every rim")
        assert(plays == beforeFill + 5, "reaching full played a gained dot twice")
        local function Playing()
            for i = 1, 5 do if dots[i].pulse.playing then return true end end
        end
        assert(Playing(), "harness: the full flash should still be running")
        -- A native target swap keeps the same target frame: running flashes stop.
        value = 1
        p.TargetResource.Selection()
        assert(not Playing() and not unitFrameRow.full and Rim(1) == 0 and plays == beforeFill + 5,
            "a target swap left a pulse running or replayed feedback")
        value = 3
        Count()
        assert(Playing(), "harness: a gain flash should be running")
        value = 0
        Count("COMBO_TARGET_CHANGED")
        assert(not Playing() and dots[1].fill.value == 0, "moving combo points to a new target kept a pulse running")
        value = 5
        Count()
        assert(unitFrameRow.full and Playing())
        -- An inaccessible row takes no sink writes and no dot writes.
        local beforeSealed = plays
        unitFrameRow.sealed = true
        value = 2
        Count()
        assert(plays == beforeSealed and unitFrameRow.full and dots[1].fill.value == 5,
            "an inaccessible row still received dot feedback")
        unitFrameRow.sealed = nil
        value = 5
        Count()
        local beforeFull = plays
        value = secret
        Count()
        assert(rawequal(dots[4].fill.value, secret) and plays == beforeFull and Rim(1) == 0 and not unitFrameRow.full,
            "a secret count must reach the sinks and stay neutral")
        value = 5
        Count()
        assert(plays == beforeFull and unitFrameRow.full, "the count after a secret one flashed")
        value = 2
        p.TargetResource.Selection()
        assert(plays == beforeFull and not unitFrameRow.full and Rim(5) == 0, "a target change replayed feedback")
        value = 4
        Count("COMBO_TARGET_CHANGED")
        assert(plays == beforeFull and dots[4].fill.value == 4, "combo points moving to a new target flashed")
        combat = true
        config.targetUnitFrameResourceStyle = 1
        owner.config = plateSupport.NameplateConfig(ns, config)
    p.TargetResource.Configure(owner)
        assert(unitFrameRow.alpha == 0, "a style change during combat rebuilt the row")
        combat = false
        watcher.scripts.OnEvent(watcher, "PLAYER_REGEN_ENABLED")
        assert(unitFrameRow.alpha == 1 and unitFrameRow.bars[1].shown and not dots[1].shown
            and not unitFrameRow.sinks, "the default segmented style did not come back")
        Count()
        assert(unitFrameRow.bars[1].value == 4 and plays == beforeFull)
    end
    CreateFrame = baseCreate
    targetFrame.CreateTexture = createTexture
    config.targetUnitFrameResourceStyle = nil
    owner.active = false
    owner.config = plateSupport.NameplateConfig(ns, config)
    p.TargetResource.Configure(owner)
end

do
    local output, width, height, changes
    local oldReads = reads
    local function SetPlate(rootFrame, w, h)
        output, width, height = rootFrame, w, h
        changes = (changes or 0) + 1
    end
    ns.HostBridge.ClassPowerPlate = function() return SetPlate end
    ns.HostBridge.NameplateResource = function() error("second resource reader") end
    local neutral, neutralHealth = Frame(), Frame()
    neutral.HealthBarsContainer = { healthBar = neutralHealth }
    plates.nameplate2 = { UnitFrame = neutral }
    owner.active, combat, target = true, false, "nameplate1"
    config.look, config.targetClassResource, config.enemy = 1, true, true
    config.enemyTargetClassResource, config.neutralTargetClassResource = true, true
    config.enemyTargetClassResourceWidth, config.neutralTargetClassResourceWidth = 122, 91
    owner.config = plateSupport.NameplateConfig(ns, config)
    owner.barSettings = Views(config)
    local hostile
    p.PlateScope = function(f) return f == neutral and not hostile and "neutral" or "enemy" end
    p.PlateConfig = function(f) return ns.NameplateKinds.Views[p.PlateScope(f)] end
    Load("TargetResource")
    p.TargetResource.Configure(owner)
    p.TargetResource.Selection()
    assert(output and output.parent == health and output.alpha == 1 and width == 122, "enemy resource missing")
    local same, prior, positions = output, changes, geometry
    combat, uf.protected = true, true
    p.TargetResource.Selection()
    assert(output.alpha == 1 and changes == prior and geometry == positions, "unrelated add detached the target in combat")
    output.sealed, target = true, nil
    p.TargetResource.Selection()
    assert(owner.pendingPlates[uf] and output.alpha == 1, "an inaccessible resource anchor was changed or lost")
    output.sealed = false
    owner.paintTargetResource(uf, health, false)
    assert(output.alpha == 0, "a deferred target loss left points on the previous plate")
    target = "nameplate2"
    p.TargetResource.Selection()
    assert(output == same and output.parent == neutralHealth and width == 91 and height == 5, "neutral row or geometry missing")
    hostile = true
    p.TargetResource.Attach(neutral, neutralHealth, true)
    assert(width == 122, "a neutral that became hostile kept the wrong size")
    neutral.nameOnly = true
    p.TargetResource.Attach(neutral, neutralHealth, true)
    assert(output.alpha == 0, "name-only plate retained resource")
    neutral.nameOnly = false
    p.TargetResource.Attach(neutral, neutralHealth, true)
    assert(output.alpha == 1, "resource missing when the health bar returned")
    p.TargetResource.Restore(neutral, true)
    assert(output.alpha == 0, "pooled plate retained resource")
    target, combat, uf.protected = nil, false, false
    owner.active = false
    p.TargetResource.Configure(owner)
    assert(not output and reads == oldReads, "disabled output retained work")
end

do
    local prefix = "enemy"
    Load("Modes")
    -- Blizzard_SharedXMLBase's PixelUtil exists before any addon loads; Geometry binds its SetPoint at load.
    PixelUtil = { SetPoint = function(region, ...) region:SetPoint(...) end }
    Load("Geometry")
    p.PlatePrefix, p.PlateScope = function() return prefix end, function() return prefix end
    ns.IsCombatLocked = ns.InCombat
    ns.HostBridge.SharedSlantedBars = function() return true, nil, true, true end
    ns.HostBridge.GlossTexture = function() return not ns.Client.isForever and "gloss" or nil end
    assert(loadfile(root .. "/MSUF_Suite/Core/GlossMaterial.lua"))("MSUF_Suite", ns)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateGradient.lua"))("MSUF_Suite", ns)
    assert(loadfile(root .. "/MSUF_Suite/Core/ShapeArt.lua"))("MSUF_Suite", ns)
    plateSupport.SquareShape(root, ns)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateShape.lua"))("MSUF_Suite", ns)
    if arg[3] then assert(loadfile(arg[3]))("MSUF_Suite_Nameplates", p) else Load("SlantedHealth") end
    local shape, gradient = p.SlantedHealth, ns.NameplateStyle.Gradient
    local frame, hp = Frame(), Frame()
    local firstFill, secondFill, back = Frame(hp), Frame(hp), Frame(hp)
    hp.fill, hp.bgTexture, hp.width = firstFill, back, 240
    firstFill.width, secondFill.width = 125, 95
    frame.HealthBarsContainer = { healthBar = hp }
    frame.selectionHighlight, frame.aggroFlash = Frame(hp), Frame(hp)
    hp.deselectedOverlay, hp.selectedBorder = Frame(hp), Frame(hp)
    local widthReads = 0
    function hp:GetWidth()
        widthReads = widthReads + 1
        return self.width
    end
    hp.CreateMaskTexture = function(self) return Frame(self) end
    local visual = { fill = Frame(hp), back = Frame(hp) }
    local visuals = {}
    local function Writable(region) return not region.forbidden end
    local function Apply(reset) return shape.Apply(frame, hp, true, Writable, reset, visuals) end
    shape.Configure(plateSupport.NameplateViews(ns, { look = 3, enemySlantedHealth = true }))
    combat, frame.protected = true, true
    assert(not Apply() and not firstFill.mask, "protected plate was clipped in combat")
    combat = false
    assert(Apply())
    local fillMask, backdropMask = firstFill.mask, back.mask
    assert(fillMask and backdropMask and fillMask ~= backdropMask and backdropMask.anchor == hp,
        "partial health and backdrop need separate masks")
    assert(fillMask.point and fillMask.point[1] == "BOTTOMRIGHT" and fillMask.point[2] == firstFill and fillMask.width == 240,
        "fill mask must follow the moving edge without scaling the angle at partial health")
    hp.width = 220
    shape.OnLayout(frame)
    assert(fillMask.width == 220 and fillMask.point[2] == firstFill, "layout resize changed the taper relative to the outline")
    -- A new plate can grow after the initial texture bind, including in combat.
    -- The mob is full. A 220 mask on a 275 bar would still clip 20% of it.
    combat, frame.protected = true, false
    hp.width, firstFill.width = 275, 275
    shape.OnLayout(frame)
    assert(fillMask.width == firstFill.width, "combat layout clipped full HP to 80%")
    local observer
    for _, child in ipairs(frames) do
        if child.parent == hp and child.scripts.OnSizeChanged then observer = child end
    end
    assert(observer and not hp.scripts.OnSizeChanged, "late native resize needs a Suite-owned width observer")
    local resize = observer.scripts.OnSizeChanged
    hp.width, firstFill.width = 300, 300
    resize(observer, hp.width, hp.height)
    assert(fillMask.width == 300 and fillMask.point[2] == firstFill, "late native resize left a stale mask")
    local beforeReads, beforeGeometry, beforeCreated = widthReads, geometry, created
    for i = 1, 100 do
        firstFill.width = i * 3
        resize(observer, hp.width, i)
    end
    assert(geometry == beforeGeometry and created == beforeCreated and widthReads == beforeReads,
        "unchanged width sampled the bar, allocated a frame or repainted the mask")
    local deferred = 0
    p.Textures = { RetryShape = function(uf) assert(uf == frame) deferred = deferred + 1 end }
    frame.protected = true
    local stableReads = widthReads
    shape.OnLayout(frame)
    resize(observer, secret, secret)
    assert(deferred == 0 and geometry == beforeGeometry and widthReads <= stableReads + 2,
        "unchanged protected plate requested an unnecessary texture replay")
    hp.width = 330
    resize(observer, hp.width, hp.height)
    shape.OnLayout(frame)
    assert(deferred == 1 and fillMask.width == 300, "protected resize must wait for the texture replay")
    frame.protected, fillMask.protected = false, true
    assert(not Apply() and fillMask.width == 300, "repaint bypassed the mask's own combat protection")
    frame.protected, fillMask.protected = true, false
    combat = false
    assert(Apply() and fillMask.width == 330, "unchanged texture skipped a deferred width")
    hp.width = secret
    resize(observer, secret, secret)
    assert(fillMask.anchor == firstFill, "a withheld width must not clip the fill with a stale measurement")
    hp.width = 220
    resize(observer, hp.width, hp.height)
    assert(fillMask.width == 220 and fillMask.point[2] == firstFill, "public width did not restore the moving taper")
    assert(frame.selectionHighlight.mask == fillMask and frame.aggroFlash.mask == backdropMask
        and hp.deselectedOverlay.mask == backdropMask and hp.selectedBorder.mask == backdropMask,
        "Blizzard selection, flash and dim layers escaped the slanted background")
    local oldFlash, moved = frame.aggroFlash, Frame(hp)
    frame.aggroFlash = moved
    local attach, rebound = back.AddMaskTexture, false
    function back:AddMaskTexture(mask) rebound = true attach(self, mask) end
    assert(Apply(true))
    assert(rebound and not oldFlash.mask and moved.mask == backdropMask,
        "rebuilding native anchors lost a background or overlay mask")
    local hover = Frame(hp)
    ns.NameplateStyle.CreateHighlight = function(bar) assert(bar == hp) return hover end
    ns.NameplateStyle.PaintHighlight = function(_, hex) assert(hex == "ffffff") end
    Load("Mouseover")
    local mouseEvent
    local clock = plateSupport.Clock()
    local module = { active = true, config = plateSupport.NameplateConfig(ns,
        { look = 3, enemy = true, mouseoverHighlight = true, mouseoverHighlightColor = "ffffff" }) }
    ns.Dispatch = function(callback, ...) return callback(...) end
    module.context = plateSupport.ModuleTimers(root, {}, ns)("nameplates", module,
        { Event = function(_, _, callback) mouseEvent = callback end })
    p.Mouseover.Bind(module)
    plates.mouseover = { UnitFrame = frame }
    p.Mouseover.Configure()
    assert(hover.shown and hover.mask == backdropMask,
        "creating the mouseover highlight after the plate must clip the whole highlight")
    local hoveredPlate = plates.mouseover
    p.SlantedHealth = setmetatable({}, { __index = function(_, key)
        error("reused hover highlight looked up SlantedHealth." .. key)
    end })
    plates.mouseover = nil
    clock.Advance(.05)
    assert(not hover.shown, "the masked highlight stayed visible after a silent exit")
    plates.mouseover = hoveredPlate
    mouseEvent()
    assert(hover.shown and hover.mask == backdropMask)
    p.SlantedHealth = shape
    visual.back.forbidden = true
    visuals[hp] = visual
    assert(not shape.BindVisual(hp, visual) and not visual.slanted, "a failed backdrop mask must leave shaping eligible for retry")
    visual.back.forbidden = nil
    assert(Apply(), "the cold texture retry did not bind the newly created plate visual")
    assert(visual.slanted and visual.fill.mask == fillMask and visual.back.mask == backdropMask and visual.slantRim)
    p.Suite = ns
    p.Geometry.LevelBadgeShown = function() end
    p.Textures, p.Selection = { HealthBackground = function() end }, { highlights = {} }
    Load("HealthAppearance")
    local function AssertWarmHealthPaint()
        local paintConfig = setmetatable({ enemyBackdropColor = "000000" }, { __index = function(_, key)
            assert(key ~= "enemySlantedHealth" and key ~= "roundedHealth", "warm health paint queried shape settings")
        end })
        local function Show(region, visible) if region then region:SetShown(visible) end end
        local PaintHealth = p.HealthAppearance.Bind({ config = paintConfig, barSettings = plateSupport.NameplateViews(ns, { enemyBackdropColor = "000000" }), facts = {}, roles = {} }, Show, {}, Writable)
        p.SlantedHealth = setmetatable({}, { __index = function(_, key)
            error("warm health paint looked up SlantedHealth." .. key)
        end })
        for _ = 1, 100 do PaintHealth(frame, hp, visual, "enemy", "enemy", {}) end
        p.SlantedHealth = shape
    end
    AssertWarmHealthPaint()
    local pattern = Frame(hp)
    local allocations, retries = 0, 0
    p.Textures.RetryShape = function(uf)
        assert(uf == frame)
        retries = retries + 1
    end
    local function CreatePattern(bar)
        assert(bar == hp)
        allocations = allocations + 1
        return pattern
    end
    pattern.forbidden = true
    for _ = 1, 2 do
        assert(not shape.AcquireOverlay(frame, hp, "pattern", CreatePattern),
            "an unmasked overlay must stay out of the paint path")
    end
    assert(allocations == 1 and retries == 2, "overlay retry allocated a second texture")
    pattern.forbidden = nil
    assert(Apply() and pattern.mask == fillMask, "cold replay did not mask the pending overlay")
    assert(shape.AcquireOverlay(frame, hp, "pattern", CreatePattern) == pattern and allocations == 1)

    local finish = { healthGradientEnabled = true }
    local plan, pending = gradient.Plan(finish, "health"), {}
    combat = true
    gradient.PaintHealth(hp, visual, plan, frame, pending)
    assert(pending[frame] and not visual.gradient, "protected plate allocated a gradient in combat")
    combat = false
    gradient.PaintHealth(hp, visual, plan, frame, pending)
    assert(visual.gradient[2].mask == firstFill.mask, "health gradient covers the slanted edge")
    local warmGradient = setmetatable({ gradient = visual.gradient }, { __index = function(_, key)
        assert(key ~= "slantMask", "stable gradient paint queried the shape mask")
    end })
    for _ = 1, 100 do gradient.PaintHealth(hp, warmGradient, plan, frame, pending) end

    finish.healthGradientDirLeft, finish.healthGradientDirUp, finish.healthGradientDirDown = true, true, true
    finish.healthGlossEnabled = true
    plan = gradient.Plan(finish, "health", plan)
    gradient.PaintHealth(hp, visual, plan, frame, pending)
    local layers = { unpack(visual.gradient, 1, 4) }
    local glossCount = 0
    for _, texture in ipairs(hp.textures) do
        if texture.blendMode == "ADD" then
            layers[#layers + 1] = texture
            glossCount = glossCount + 1
        end
    end
    assert(glossCount == (ns.Client.isForever and 1 or 2), "test did not create the expected gloss textures")
    for _, texture in ipairs(layers) do
        assert(texture.shown and texture.mask == firstFill.mask and texture.anchor == firstFill)
    end

    hp.fill = secondFill
    assert(Apply() and not firstFill.mask)
    assert(secondFill.mask == fillMask and fillMask.point[2] == secondFill and back.mask == backdropMask,
        "replacing the native fill detached the progressive mask")
    gradient.PaintHealth(hp, visual, plan, frame, pending)
    for _, texture in ipairs(layers) do
        assert(texture.mask == secondFill.mask and texture.anchor == secondFill)
    end

    gradient.PaintHealth(hp, visual, nil, frame, pending)
    prefix = "friendly"
    assert(Apply() and not back.mask and not secondFill.mask
        and not visual.slanted and not visual.fill.mask and not visual.slantRim.shown)
    local released = geometry
    resize(observer, 500, 8)
    assert(not observer.scripts.OnSizeChanged and geometry == released, "released plate still resizes the old mask")
    assert(not (frame.selectionHighlight.mask or frame.aggroFlash.mask or hp.deselectedOverlay.mask
        or hp.selectedBorder.mask or hover.mask or pattern.mask),
        "a recycled friendly plate kept the slanted overlay masks")
    for _, texture in ipairs(layers) do assert(not texture.shown and not texture.mask) end
    gradient.PaintHealth(hp, visual, plan, frame, pending)
    for _, texture in ipairs(layers) do assert(texture.shown and not texture.mask) end
    prefix = "enemy"
    assert(Apply() and secondFill.mask == fillMask and fillMask.point[2] == secondFill)
    assert(observer.scripts.OnSizeChanged == resize, "recycled plate did not reuse its resize observer")
    assert(hover.mask == backdropMask and pattern.mask == fillMask,
        "previously created highlights must regain their masks on reuse")
    for _, texture in ipairs(layers) do assert(texture.shown and texture.mask == secondFill.mask) end
    prefix = "friendly"
    assert(Apply())
    frame.aggroFlash.forbidden = true
    prefix = "enemy"
    assert(not Apply() and back.mask)
    prefix = "friendly"
    frame.aggroFlash.forbidden = nil
    assert(Apply())
    assert(not (back.mask or frame.selectionHighlight.mask or hp.deselectedOverlay.mask or hp.selectedBorder.mask),
        "release must clean up masks from an incomplete shape pass")
    prefix = "enemy"
    local shared = true
    ns.HostBridge.SharedSlantedBars = function() return shared, "RIGHT_UP", true, false end
    local config = { look = 3, enemySlantedHealth = true, slantedDirection = 5 }
    assert(shape.Configure(plateSupport.NameplateViews(ns, config)) and Apply())
    assert(fillMask.point[1] == "BOTTOMLEFT" and fillMask.texture:find("mask_left_up", 1, true)
        and visual.slantRim.texture:find("edge_left_up", 1, true), "left cut was not applied to the fill and rim")
    assert(not hover.mask and pattern.mask == fillMask, "the shared mouseover switch affected the wrong layers")
    hp.width = 280
    resize(observer, hp.width, hp.height)
    assert(fillMask.width == 280 and fillMask.point[1] == "BOTTOMLEFT", "left slant lost its edge on resize")
    config.slantedDirection = 6
    assert(shape.Configure(plateSupport.NameplateViews(ns, config)) and Apply())
    assert(not observer.scripts.OnSizeChanged and fillMask.anchor == secondFill, "double slants do not need a width observer")
    config.slantedDirection = 1
    assert(shape.Configure(plateSupport.NameplateViews(ns, config)) and Apply() and fillMask.point[1] == "BOTTOMRIGHT"
        and backdropMask.texture:find("mask_right_up", 1, true), "the cached mask did not inherit the shared cut")
    shared = false
    assert(not shape.SharedChanged() and not shape.Configure(plateSupport.NameplateViews(ns, config)) and Apply()
        and back.mask == backdropMask and secondFill.mask == fillMask, "disabling unit-frame slants removed a plate's own shape")
    config.enemySlantedHealth = false
    assert(shape.Configure(plateSupport.NameplateViews(ns, config)) and Apply())
    assert(not (back.mask or secondFill.mask or visual.slantRim.shown), "the local switch left a slanted plate")
    config.enemySlantedHealth = true
    -- Exercise the real bridge on a pooled plate, including profiles that have never enabled a Core shape.
    do
        local host = { RoundedSurface = { ResolveMedia = function() return "plate_mask", "plate_edge" end } }
        local bars = { roundedFramesEnabled = false, roundedCastbars = true, roundedPowerBars = false, slantedBarsEnabled = false }
        local saved = ns.HostBridge
        ns.HostBridge = { Namespace = function() return host end, CurrentFrameProfile = function() return { bars = bars } end }
        assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeBars.lua"))("MSUF_Suite", ns)
        local style = ns.NameplateStyle
        local values = { look = 3, neutralSlantedHealth = true, neutralSlantedDirection = 4 }
        prefix = "neutral"
        assert(shape.Configure(plateSupport.NameplateViews(ns, values)) and Apply() and secondFill.mask == fillMask
            and fillMask.texture:find("mask_left_down", 1, true), "neutral slant depended on the Core switch")
        prefix = "enemy"
        assert(Apply() and not secondFill.mask, "a neutral slant leaked to enemy plates")
        values = { look = 3, enemyRoundedHealth = true }
        assert(shape.Configure(plateSupport.NameplateViews(ns, values)) and Apply() and secondFill.mask == fillMask
            and fillMask.texture == "plate_mask" and back.mask == backdropMask and visual.slantRim.texture == "plate_edge",
            "the unit-frame switch blocked a live plate's own rounded health setting")
        assert(not shape.plans.enemy.power and hover.mask == backdropMask and not style.RoundedCastMaterial(),
            "a health edit changed the inherited power, hover or cast switches")
        prefix = "neutral"
        assert(Apply() and not secondFill.mask and not back.mask, "a pooled neutral plate inherited the enemy rounding")
        values.roundedHealth = true
        assert(shape.Configure(plateSupport.NameplateViews(ns, values)))
        for _, scope in ipairs(ns.NameplateKinds.List) do
            prefix = scope
            assert(Apply() and secondFill.mask == fillMask and back.mask == backdropMask, "missing rounded health on " .. scope)
        end
        bars.roundedFramesEnabled = true
        assert(style.RoundedCastMaterial().mask == "plate_mask", "enabled Core castbar rounding was lost")
        prefix = "enemy"
        assert(shape.Configure(plateSupport.NameplateViews(ns, { look = 3 })) and Apply() and not secondFill.mask and not back.mask,
            "disabling local rounding left the live shape attached")
        ns.HostBridge = saved
    end
    local rounded, strength = true, 2
    ns.HostBridge.SharedRoundedBars = function()
        if rounded then return "rounded_mask_" .. strength, "rounded_edge_" .. strength, true, true, true end
    end
    ns.HostBridge.ApplyBarShapeSlice = function(texture, path)
        texture.slice = path:find("rounded_", 1, true) and path or nil
    end
    prefix, config.roundedHealth = "friendly", true
    assert(shape.Configure(plateSupport.NameplateViews(ns, config)) and Apply())
    assert(back.mask == backdropMask and secondFill.mask == fillMask and fillMask.anchor == hp,
        "rounded progress must be clipped to the same fixed corners as the backdrop")
    assert(not observer.scripts.OnSizeChanged, "rounded masks must follow the outer bar without a width observer")
    assert(fillMask.slice == "rounded_mask_2" and visual.slantRim.slice == "rounded_edge_2"
        and hover.mask == backdropMask and pattern.mask == fillMask, "rounded media missed a cached surface")
    strength = 5
    assert(shape.SharedChanged(config) and shape.Configure(plateSupport.NameplateViews(ns, config)) and Apply())
    assert(secondFill.mask == fillMask and fillMask.slice == "rounded_mask_5"
        and visual.slantRim.slice == "rounded_edge_5", "rounding strength replaced the cached mask or missed the rim")
    AssertWarmHealthPaint()
    local style = ns.NameplateStyle
    local castbar = Frame()
    castbar.fill, castbar.Background = Frame(castbar), Frame(castbar)
    castbar.CreateMaskTexture = hp.CreateMaskTexture
    local castLease = {}
    local material = assert(style.RoundedCastMaterial())
    assert(shape.MaskCast(castbar, castLease, true, Writable, nil, material)
        and castbar.fill.mask.slice == "rounded_mask_5" and castbar.Background.mask == castbar.fill.mask,
        "the inherited Rounded castbar toggle missed its fill or background")
    assert(shape.MaskCast(castbar, castLease, false, Writable) and not castbar.fill.mask and not castbar.Background.mask)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplatePowerStyle.lua"))("MSUF_Suite", ns)
    local powerBar = Frame()
    powerBar.CreateMaskTexture = hp.CreateMaskTexture
    powerBar.fill, powerBar.enemyPowerBackground = Frame(powerBar), Frame(powerBar)
    style.EnemyPower.Paint(powerBar, { slanted = true, slantedDirection = material, height = 5, layer = 0,
        border = 1, borderColor = "000000", color = { .2, .4, .8 }, background = { .1, .1, .1 }, backgroundAlpha = 1 })
    assert(powerBar.fill.mask.slice == "rounded_mask_5" and powerBar.enemyPowerBackground.mask.anchor == powerBar,
        "the Rounded power bar fill and backdrop did not share the outer corners")
    local borderNS = setmetatable({}, { __index = ns })
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("MSUF_Suite", borderNS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("MSUF_Suite", borderNS)
    local border = borderNS.NameplateStyle.CreateBorder(hp)
    local roundedRim = Frame(hp)
    border.slantRim, border.paintSlantedRim = roundedRim, style.PaintSlantedRim
    borderNS.NameplateStyle.PaintBorder(border, hp, 1, "ffffff")
    assert(roundedRim.shown, "the bound rim renderer missed the visible outline")
    local warmBorder = setmetatable({ borderSize = 1, borderColor = "ffffff" }, { __index = function(_, key)
        error("an unchanged border entered its renderer: " .. key)
    end })
    for _ = 1, 100 do borderNS.NameplateStyle.PaintBorder(warmBorder, hp, 1, "ffffff") end
    borderNS.NameplateStyle.PaintBorder(border, hp, 0)
    assert(not roundedRim.shown)
    prefix, rounded, shared = "enemy", false, true
    assert(shape.Configure(plateSupport.NameplateViews(ns, config)) and Apply() and secondFill.mask == fillMask
        and not fillMask.slice and not visual.slantRim.slice
        and fillMask.point[1] == "BOTTOMRIGHT", "changing back to Slanted kept the rounded slice")
    prefix = "friendly"
    assert(Apply() and not back.mask and not secondFill.mask and not hover.mask,
        "pooled friendly plates retained the enemy Slanted lease")
end
print("Nameplate extras, clipped native health, and target UnitFrame resources passed")
