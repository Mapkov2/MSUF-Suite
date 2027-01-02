local root=assert(arg[1],"repository root required")
-- The client's securecallfunction reports an error and returns nothing;
-- this stand-in lets errors raise, so a failing callback fails the test.
securecallfunction = function(callback, ...) return callback(...) end
hooksecurefunc = function(object, method, callback)
    local original = object[method]
    object[method] = function(...) original(...); callback(...) end
end
-- Offline contract for the cooldown manager render plane (Const, Presets, Icons,
-- Time, Effects). Secret values are sentinels that raise on comparison,
-- arithmetic, concatenation, indexing and tostring, and report their WoW
-- type through type(), so an unguarded type check followed by a compare
-- fails here as it would in game. Widgets record every setter call.

------------------------------------------------------------------ secrets
local SecretMT={}
local function Raise(what) return function() error("secret value used: "..what,2) end end
for _,key in ipairs({"__add","__sub","__mul","__div","__mod","__pow","__unm","__concat","__lt","__le","__eq","__call","__len"}) do
    SecretMT[key]=Raise(key)
end
SecretMT.__index=Raise("index");SecretMT.__newindex=Raise("assignment");SecretMT.__tostring=Raise("tostring")
local secretType=setmetatable({},{__mode="k"})
local function IsSecret(value) return getmetatable(value)==SecretMT end
local function Secret(kind) local value=setmetatable({},SecretMT);secretType[value]=kind;return value end
issecretvalue=IsSecret
local rawtype=type
type=function(value) if IsSecret(value) then return secretType[value] end return rawtype(value) end
local SECRET_NUM,SECRET_BOOL,SECRET_COUNT=Secret("number"),Secret("boolean"),Secret("string")
local SECRET_START,SECRET_LENGTH=Secret("number"),Secret("number")

------------------------------------------------------------------ widgets
local writes=0
local Widget={}
Widget.__index=Widget
local all={}
local function New(kind,parent)
    local widget=setmetatable({kind=kind,parent=parent,calls={},last={},scripts={},shown=true,level=(parent and parent.level or 0)+1,w=0,h=0},Widget)
    all[#all+1]=widget
    return widget
end
local function Record(name,apply)
    Widget[name]=function(self,...)
        local a,b,c,d,e=...
        local calls=self.calls
        calls[name]=(calls[name] or 0)+1
        self.last[name]=a
        writes=writes+1
        if apply then apply(self,a,b,c,d,e) end
    end
end
-- The message is built only on failure so the stubs stay allocation-free.
local function Plain(value,what) if IsSecret(value) then error("secret value reached "..what,2) end end
for _,name in ipairs({"SetOffset","SetBlendMode","SetAllPoints","ClearAllPoints","SetPoint","SetColorTexture","SetHeight","SetWidth","SetClipsChildren",
    "SetJustifyH","SetWordWrap","SetSwipeColor","SetFlipBookRows","SetFlipBookColumns","SetFlipBookFrames",
    "SetFlipBookFrameWidth","SetFlipBookFrameHeight","SetDuration","SetFromAlpha","SetToAlpha","SetLooping","SetOwner",
    "SetItemByID","SetInventoryItem","SetSpellByID","SetDesaturation","SetAlpha","SetStatusBarTexture","SetStatusBarColor","SetMinMaxValues","SetValue",
    "SetOrientation","SetReverseFill"}) do Record(name) end
-- In game a FontString without a font raises on SetText.
Record("SetText",function(self) if self.kind=="FontString" and not self.font then error("SetText before SetFont",3) end end)
-- Sinks documented AllowedWhenUntainted must never see a secret.
for _,name in ipairs({"SetDrawSwipe","SetDrawEdge","SetDrawBling","SetHideCountdownNumbers","SetReverse","SetAtlas",
    "SetDesaturated","SetVertexColor","SetTexture","EnableMouse","EnableMouseMotion"}) do
    Record(name,function(_,a,b,c) Plain(a,name);Plain(b,name);Plain(c,name) end)
end
Record("SetSize",function(self,w,h) Plain(w,"SetSize");self.w,self.h=w,h end)
Record("SetTexCoord",function(self,l,r,t,b) self.tcL,self.tcR,self.tcT,self.tcB=l,r,t,b end)
Record("SetFrameLevel",function(self,level) self.level=level end)
Record("SetAttribute",function(self,key,value) self.attributes=self.attributes or {};self.attributes[key]=value end)
Record("Show",function(self) self.shown=true end)
Record("Hide",function(self) self.shown=false end)
Record("SetShown",function(self,shown)
    Plain(shown,"SetShown")
    local before=self.shown
    self.shown=shown and true or false
    local script=self.scripts[self.shown and "OnShow" or "OnHide"]
    if script and self.shown~=before then script(self) end
end)
Record("SetScript",function(self,key,fn) self.scripts[key]=fn end)
Record("SetFont",function(self,path,size,flags) Plain(size,"SetFont");self.font=path;self.size=size;self.flags=flags end)
Record("SetShadowColor",function(self,r,g,b,a) self.shadowColor={r,g,b,a} end)
Record("SetShadowOffset",function(self,x,y) self.shadowOffset={x,y} end)
Record("SetTextColor",function(self,r,g,b) self.textColor=r end)
Record("SetCooldownFromDurationObject",function(self,duration) assert(getmetatable(duration)==_G.DurationMT,"not a duration object");self.running=true end)
Record("SetTimerDuration",function(self,duration) assert(getmetatable(duration)==_G.DurationMT,"not a duration object");self.running=true end)
Record("Clear",function(self) self.running=false end)
Record("SetCountdownFormatter",function(self,formatter) Plain(formatter,"SetCountdownFormatter");self.formatter=formatter end)
Record("Play",function(self)
    self.playing=true
    local onPlay=self.scripts.OnPlay
    if onPlay then onPlay(self) end
end)
Record("Stop",function(self)
    self.playing=false
    local onStop=self.scripts.OnStop
    if onStop then onStop(self) end
end)
function Widget:GetFrameLevel() return self.level end
function Widget:GetWidth() return self.w end
function Widget:GetHeight() return self.h end
function Widget:GetStatusBarTexture()
    if not self.fill then self.fill=New("Texture",self) end
    return self.fill
end
function Widget:IsShown() return self.shown end
function Widget:GetParent() return self.parent end
Record("SetParent",function(self,parent) self.parent=parent end)
function Widget:CreateTexture() return New("Texture",self) end
function Widget:CreateFontString() return New("FontString",self) end
-- Every font file here is loaded: it measures at FontBridge.lua's first look.
function Widget:GetStringWidth() return 80 end
function Widget:CreateAnimationGroup() return New("AnimationGroup",self) end
function Widget:CreateAnimation(kind) return New(kind,self) end
function Widget:GetCountdownFontString()
    if not self.countdown then self.countdown=New("FontString",self) end
    return self.countdown
end
local function Calls(widget,name) return widget and widget.calls[name] or 0 end
local frameKinds={}
CreateFrame=function(kind,_,parent,template)
    frameKinds[#frameKinds+1]={kind,template}
    local frame=New(kind,parent)
    frame.template=template
    return frame
end
GameTooltip=New("GameTooltip")
-- Like Blizzard's (SharedTooltipTemplates.lua): owner first, then its corner.
GameTooltip_SetDefaultAnchor=function(tip,owner) tip:SetOwner(owner,"ANCHOR_NONE") end
function GameTooltip:IsOwned(frame) return self.last.SetOwner==frame end

------------------------------------------------------------------ durations and curves
DurationMT={}
DurationMT.__index=DurationMT
local now=100
GetTime=function() return now end
local function NewDuration(secret)
    return setmetatable({secret=secret,active=true,start=0,length=0},DurationMT)
end
function DurationMT:HasSecretValues() return self.secret end
function DurationMT:IsActive() if self.secret then return SECRET_BOOL end return self.start+self.length>now end
function DurationMT:EvaluateRemainingDuration(curve)
    assert(curve and curve.points and #curve.points==2,"curve missing")
    if self.secret then return SECRET_NUM end
    return (self.start+self.length>now) and curve.points[2][2] or curve.points[1][2]
end
function DurationMT:SetTimeFromStart(start,length)
    Plain(start,"SetTimeFromStart");Plain(length,"SetTimeFromStart")
    self.start,self.length,self.secret=start,length,false
    self.sets=(self.sets or 0)+1
end
local durations,durationIndex,durationCalls={},0,0
for i=1,64 do durations[i]=NewDuration(true) end
local function NextDuration()
    durationIndex=durationIndex%64+1
    durationCalls=durationCalls+1
    return durations[durationIndex]
end
local createdDurations=0
C_DurationUtil={CreateDuration=function() createdDurations=createdDurations+1;return NewDuration(false) end}
local CurveMT={}
CurveMT.__index=CurveMT
function CurveMT:SetType(kind) self.type=kind end
function CurveMT:AddPoint(x,y) self.points[#self.points+1]={x,y} end
local createdCurves=0
-- Weak views of every object made: what the caches let go of is collected.
local liveCurves,liveFormatters=setmetatable({},{__mode="v"}),setmetatable({},{__mode="v"})
C_CurveUtil={CreateCurve=function()
    createdCurves=createdCurves+1
    local curve=setmetatable({points={}},CurveMT)
    liveCurves[createdCurves]=curve
    return curve
end}
local FormatterMT={}
FormatterMT.__index=FormatterMT
function FormatterMT:SetBreakpoints(points) self.points=points end
local createdFormatters=0
C_StringUtil={CreateNumericRuleFormatter=function()
    createdFormatters=createdFormatters+1
    local formatter=setmetatable({},FormatterMT)
    liveFormatters[createdFormatters]=formatter
    return formatter
end}
Constants={SpellCooldownConsts={GLOBAL_RECOVERY_CATEGORY=133}}
INVSLOT_TRINKET1,INVSLOT_TRINKET2=13,14
Enum={LuaCurveType={Linear=0,Step=1},NumericRuleFormatRounding={Nearest=0,Up=1,Down=2},
    StatusBarTimerDirection={ElapsedTime=0,RemainingTime=1},StatusBarInterpolation={Immediate=0}}

------------------------------------------------------------------ spell and item APIs
local info,charges,usable,noPower,inRange={}, {}, {}, {}, {}
local overlayed={}
local rangeLog={}
local cooldownQueries,countQueries=0,0
local function Info(spell,active,gcd) info[spell]={isActive=active,isOnGCD=gcd,isEnabled=true,startTime=SECRET_START,duration=SECRET_LENGTH,modRate=SECRET_NUM} end
C_Spell={
    GetSpellPowerCost = function() return nil end,
    GetSpellCooldown=function(spell) Plain(spell,"GetSpellCooldown");cooldownQueries=cooldownQueries+1;return info[spell] end,
    GetSpellCooldownDuration=function(spell,ignoreGCD) Plain(spell,"duration");Plain(ignoreGCD,"duration");return NextDuration() end,
    GetSpellCharges=function(spell) Plain(spell,"charges");return charges[spell] end,
    GetSpellChargeDuration=function(spell) Plain(spell,"charge duration");return NextDuration() end,
    GetSpellDisplayCount=function(spell) Plain(spell,"display count");return SECRET_COUNT end,
    IsSpellUsable=function(spell) Plain(spell,"usable");return usable[spell]~=false,noPower[spell]==true end,
    IsSpellInRange=function(spell) Plain(spell,"range");return inRange[spell] end,
    EnableSpellRangeCheck=function(spell,on) Plain(spell,"range check");Plain(on,"range check");rangeLog[#rangeLog+1]={spell,on} end,
    GetSpellCooldownDurationUnused=nil,
}
C_SpellActivationOverlay={IsSpellOverlayed=function(spell) Plain(spell,"overlay");return overlayed[spell]==true end}
-- Slot details and duration handles can be available independently.
local totems,totemReads={},0
GetTotemInfo=function(slot)
    Plain(slot,"GetTotemInfo");totemReads=totemReads+1
    local t=totems[slot]
    if not t then return false,"",0,0,0 end
    if t.noInfo then return end
    return t.have,t.name,t.start,t.length,t.icon
end
GetTotemDuration=function(slot)
    Plain(slot,"GetTotemDuration")
    local t=totems[slot]
    if t and t.noDuration then return nil end
    if t and t.clock then return t.clock end
    return NextDuration()
end
local equip={start=0,length=0,enable=1}
GetInventoryItemCooldown=function(unit,slot) assert(unit=="player" and slot==13);return equip.start,equip.length,equip.enable end
-- Bag contents by item ID; the last GetItemCount flags are kept for the count contract.
local bag,countArgs,itemCd={},{},{}
C_Item={
    GetItemIconByID=function(item) return item+100000 end,
    GetItemCooldown=function(item)
        Plain(item,"item cooldown")
        local cd=itemCd[item]
        if cd then return cd[1],cd[2],cd[3] end
        return 0,0,true
    end,
    GetItemCount=function(item,bank,uses)
        Plain(item,"item count");countQueries=countQueries+1
        countArgs.bank,countArgs.uses=bank,uses
        return bag[item] or 0
    end,
    IsUsableItem=function(item) return true,false end,
}
RAID_CLASS_COLORS={MAGE={r=.25,g=.78,b=.92}}
UnitClass=function() return "Mage","MAGE" end

------------------------------------------------------------------ core catalog (moduleAddons patched locally)
MSUF_NS={Client={Family="Mainline",Flavor="Mainline",IsRetail=true,SupportsEvent=function() return true end}}
-- Not in combat lockdown here (C.state.inCombat drives the effects): the icon
-- decoration's combat guard (Icons.lua) asks the client.
InCombatLockdown=function() return false end
WOW_PROJECT_ID,WOW_PROJECT_MAINLINE=1,1
C_CooldownViewer={GetCooldownViewerCategorySet=function() return {} end,GetCooldownViewerCooldownInfo=function() end}
MSUF_EncodeCompactTable=function() return "" end
MSUF_TryDecodeCompactString=function() return nil end
-- The client's securecallfunction (Platform.lua's Dispatch): errors raise here.
securecallfunction=function(fn,...) return fn(...) end
local NS={}
for _,file in ipairs({"Core/Platform.lua","Core/Database.lua","Core/SuiteCatalog.lua"}) do
    assert(loadfile(root.."/MSUF_Suite/"..file))("MSUF_Suite",NS)
end
dofile(root.."/tools/tests/suite_test_support.lua").SquareShape(root,NS)
do
    local B=NS.CatalogBuild
    local original=B.Module
    B.Module=function(id,spec)
        if id~="cooldownManager" then return original(id,spec) end
        spec.id,spec.addon,spec.controls,spec.rules,spec.conflicts=id,"MSUF_Suite_CooldownManager",{},{},spec.conflicts or {}
        NS.SuiteCatalog[id],NS.SuiteOrder[#NS.SuiteOrder+1]=spec,id
        B.Add(id,B.Bool("enabled","Enable module",false))
        return spec
    end
end
assert(loadfile(root .. "/MSUF_Suite/Core/GlowEngine.lua"))("MSUF_Suite", NS)
assert(loadfile(root.."/MSUF_Suite/Core/Catalog/CooldownManager.lua"))("MSUF_Suite",NS)
assert(loadfile(root.."/MSUF_Suite/Core/Catalog/CooldownManagerData.lua"))("MSUF_Suite",NS)
local S={}
NS.Suite=S
assert(loadfile(root.."/MSUF_Suite/Core/SpellRange.lua"))("MSUF_Suite",NS)
MSUFSuite=NS
-- Blizzard builds its shared font objects at startup on every client.
GameFontHighlightSmall = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", MSUFSuite)
assert(loadfile(root.."/MSUF_Suite_Modules/Surfaces.lua"))("MSUF_Suite_Modules",{})
S.Public=function(value) return not IsSecret(value) end
-- Runtime.lua is not loaded here: its S.Dispatch is Platform's NS.Dispatch.
S.Dispatch=NS.Dispatch

------------------------------------------------------------------ bootstrap stub and render files
local C={M={},EMPTY={},views={},plans={},bars={},entries={},Diagnostics={},wipe=function(t) for k in pairs(t) do t[k]=nil end return t end,state={
    px=1,font="Fonts\\TEST.TTF",fontFlags="OUTLINE",cdR=1,cdG=1,cdB=1,stackR=1,stackG=1,stackB=1,keyR=1,keyG=1,keyB=1,
    threshold=0,thR=1,thG=90/255,thB=60/255,showGCD=false,readyGlowCombat=true,inCombat=false,preview=false}}
local P={NS=NS,Suite=S,CDM=C}
local FILES={"Const.lua","Presets.lua","IconFrames.lua","Icons.lua","Masque.lua","Grid.lua","FrameAnchors.lua","TrackingBars.lua",
    "CooldownQueryReads.lua","Time.lua","GlowLines.lua","Effects.lua","AssistIcon.lua","ReadyPulse.lua"}
-- Presets.lua is plain data plus one class lookup: it needs only the CDM table.
local HEADERS={["Presets.lua"]="^local _, P = %.%.%.\nlocal C = P%.CDM\n"}
for _,file in ipairs(FILES) do
    local path=root.."/MSUF_Suite_CooldownManager/"..file
    local handle=assert(io.open(path,"rb"))
    local text=handle:read("*a"):gsub("\r","")
    handle:close()
    assert(text:find(HEADERS[file] or "^local _, P = %.%.%.\nlocal NS, S = P%.NS, P%.Suite\nlocal C = P%.CDM\n"),file.." must start with the runtime header")
    for _,banned in ipairs({"pcall","loadstring","setfenv","OnUpdate","hooksecurefunc","NewTicker","Cl".."aude","Anth".."ropic"}) do
        assert(not text:find(banned,1,true),file.." uses banned "..banned)
    end
    assert(loadfile(path))("MSUF_Suite_CooldownManager",P)
end
-- Time delegates inventory and cooldown visibility to the display rules after the render files load.
assert(loadfile(root .. "/MSUF_Suite_CooldownManager/DisplayRules.lua"))("MSUF_Suite_CooldownManager", P)
local K,I,T,E,Presets=C.Const,C.Icons,C.Time,C.Effects,C.Presets
-- Shared renderer on rectangular nameplates. The CDM widget harness records native calls and rejects secret arithmetic.
do
    local plate = { Client = NS.Client, Public = NS.Public, IsSecret = NS.IsSecret, Finite = NS.Finite, RGB = NS.RGB,
        AnchorPoints = {}, AnchorLabels = {}, Text = NS.Text, Safety = NS.Safety, GlowEngine = NS.GlowEngine }
    for _, file in ipairs({ "NameplateStyle", "NameplateDecor" }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))("MSUF_Suite", plate)
    end
    local draw = plate.NameplateStyle.Decor
    local pixels, getScale = PixelUtil, Widget.GetEffectiveScale
    PixelUtil = { GetPixelToUIUnitFactor = function() return .75 end }
    function Widget:GetEffectiveScale() return self.scale or 1.5 end
    local bar = CreateFrame("Frame")
    local state = { health = bar, separate = true }
    local function Plan(style)
        return draw.Plan({ enemyGlowEnabled = true, enemyGlowStyle = style, enemyGlowMode = 2,
            enemyGlowColor = "ff8000", enemyGlowLines = 12, enemyGlowThickness = 2, enemyGlowSpeed = 150 }, "enemy")
    end
    local p = Plan(6)
    local cold = #all
    draw.PaintCast(state, p, false, false, false)
    assert(#all == cold, "non-target allocated animated regions")
    draw.PaintCast(state, p, true, false, false)
    local fx = assert(state.single.effect, "Pixel did not use the glow engine")
    local resize = assert(fx.host.scripts.OnSizeChanged)
    resize(fx.host, 218, 16)
    local lines = fx.lines
    assert(fx.host.shown and lines.spec == K.GLOW[5] and lines.count == 12 and lines.speed == 150)
    assert(lines.px == .5 and not fx.flip and not fx.pulse and not fx.host.scripts.OnUpdate)
    for i = 1, 4 do assert(lines[i].group.playing) end
    local objects, paints = #all, writes
    for _ = 1, 100 do draw.PaintCast(state, p, true, false, false) end
    assert(writes == paints and #all == objects, "steady target repainted or reallocated the glow")
    draw.PaintCast(state, p, false, false, false)
    for i = 1, 4 do assert(not lines[i].group.playing) end
    assert(not fx.host.shown)
    fx.host.w, fx.host.h = 218, 16
    draw.PaintCast(state, p, true, false, false)
    assert(fx.lines == lines and #all == objects and lines[1].group.playing, "target reacquisition rebuilt its bands")
    resize(fx.host, Secret("number"), 13)
    resize(fx.host, 170, 0)
    fx.host.scale = Secret("number")
    resize(fx.host, 170, 13)
    assert(not lines[1].group.playing and not lines.frame.shown)
    fx.host.scale = nil
    resize(fx.host, 170, 13)
    assert(lines.w == 170 and lines.h == 13)
    draw.PaintCast(state, Plan(7), true, false, false)
    assert(fx.lines == lines and lines.spec == K.GLOW[6] and lines[1].group.playing)
    draw.PaintCast(state, Plan(2), true, false, false)
    assert(not lines.frame.shown and not lines[1].group.playing and fx.anim.playing and fx.flip.shown)
    local anim = fx.anim
    draw.PaintCast(state, Plan(3), true, false, false)
    assert(fx.anim == anim and fx.flip.last.SetAtlas == K.GLOW[2].atlas)
    draw.PaintCast(state, Plan(4), true, false, false)
    assert(fx.pulse.playing and not anim.playing and not fx.flip.shown)
    draw.PaintCast(state, Plan(5), true, false, false)
    assert(not fx.pulse.playing and not fx.anim and fx.border.borderShown)
    draw.PaintCast(state, Plan(1), true, false, false)
    assert(not fx.host.shown and state.single.glow.host.shown and state.single.glowSoft.host.shown)
    draw.PaintCast(state, p, true, false, false)
    draw.Hide(state)
    assert(not fx.host.shown and not lines[1].group.playing, "recycled plate retained animation")
    local setup = NamePlateSetupOptions
    NamePlateSetupOptions = { useClassicHealthBar = false }
    state.separate, state.cast = false, CreateFrame("Frame")
    local focus = Plan(4)
    focus.glow, focus.outer, focus.joined = 4, true, true
    draw.PaintCast(state, focus, false, true, false)
    assert(fx.pulse.playing)
    draw.PaintCast(state, focus, false, true, true)
    local combined = state.combined.effect
    assert(not fx.pulse.playing and combined.pulse.playing, "cast did not take over the joined glow")
    draw.PaintCast(state, focus, false, true, false)
    assert(fx.pulse.playing and not combined.pulse.playing, "finished cast kept the joined glow")
    state.separate = true
    draw.PaintCast(state, focus, false, true, true)
    local cast = state.castOnly.effect
    assert(fx.pulse.playing and cast.pulse.playing and not combined.pulse.playing)
    local hover = draw.MouseGlow(nil, bar, { mouseoverGlowStyle = 4, mouseoverGlowAlpha = 40 })
    assert(hover.effect ~= fx and hover.effect.pulse.playing and hover.effect.pulse.fade.last.SetFromAlpha == .4)
    draw.MouseGlow(hover, bar)
    assert(not hover.effect.pulse.playing and fx.pulse.playing, "leaving hover cleared the focus")
    draw.PaintCast(state, focus, true, false, true)
    assert(not fx.pulse.playing and not cast.pulse.playing, "focus glow leaked onto a target")
    draw.Hide(state)
    NamePlateSetupOptions = setup

    local plates = {}
    for i = 1, 40 do plates[i] = { health = CreateFrame("Frame"), separate = true } end
    objects = #all
    for i = 1, 40 do draw.PaintCast(plates[i], p, false, false, false) end
    assert(#all == objects, "inactive plates allocated glow regions")
    for i = 1, 40 do
        draw.PaintCast(plates[i], p, true, false, false)
        local host = plates[i].single.effect.host
        host.w, host.h = 180, 15
        resize(host, host.w, host.h)
        draw.PaintCast(plates[i], p, false, false, false)
        assert(not plates[i].single.effect.lines[1].group.playing)
    end
    objects = #all
    local always = Plan(6)
    always.glow = 2
    for i = 1, 40 do draw.PaintCast(plates[i], always, false, false, false) end
    paints = writes
    for _ = 1, 100 do
        for i = 1, 40 do draw.PaintCast(plates[i], always, false, false, false) end
    end
    assert(#all == objects and writes == paints, "steady pack rebuilt or repainted glow regions")
    for i = 1, 40 do
        draw.Hide(plates[i])
        assert(not plates[i].single.effect.lines[1].group.playing)
    end
    objects = #all
    draw.MouseGlow(nil, bar, { mouseoverGlowStyle = 4, mouseoverGlowAlpha = 0 })
    assert(#all == objects, "invisible mouseover created a running glow")
    -- Drive the real target callbacks in both orders, including protected frames during combat.
    local previousUnit, target, locked = UnitIsUnit, "nameplate1", false
    UnitIsUnit = function(unit, other)
        Plain(unit, "UnitIsUnit")
        if unit == "nameplate3" then return Secret("boolean") end
        return other == "target" and unit == target
    end
    plate.InCombat = function() return locked end
    plate.IsCombatLocked = function() return false end
    plate.NameplateKinds = { List = { "enemy" }, Side = { enemy = "enemy" } }
    local private = { NS = plate }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Decor.lua"))("MSUF_Suite_Nameplates", private)
    local owner = { active = true, pendingPlates = {}, barSettings = {
        enemy = { enemyGlowEnabled = true, enemyGlowMode = 2, enemyGlowStyle = 4 },
    } }
    local live = private.Decor
    local first, second = CreateFrame("Frame"), CreateFrame("Frame")
    local one, two = CreateFrame("Frame", nil, first), CreateFrame("Frame", nil, second)
    function first:IsProtected() return true end
    local rendered, paint = {}, draw.Paint
    draw.Paint = function(current, ...)
        rendered[current.health] = current
        return paint(current, ...)
    end
    live.Configure(owner)
    live.Paint(first, one, nil, "enemy", "nameplate1")
    local a = rendered[one].single.effect
    assert(a.pulse.playing)
    target = "nameplate2"
    live.Paint(second, two, nil, "enemy", target)
    local b = rendered[two].single.effect
    live.TargetChanged(second)
    assert(not a.pulse.playing and b.pulse.playing, "late target event left the old plate lit")
    live.TargetChanged(first)
    assert(not b.pulse.playing, "early target event kept the old glow")
    target, locked = "nameplate1", true
    paints = writes
    live.Paint(first, one, nil, "enemy", target)
    assert(writes == paints and owner.pendingPlates[first], "protected plate painted at combat entry")
    locked, owner.pendingPlates[first] = false, nil
    live.Paint(first, one, nil, "enemy", target)
    assert(a.pulse.playing)
    live.Paint(first, one, nil, "enemy", Secret("string"))
    assert(not a.pulse.playing, "unreadable identity retained a recycled target")
    live.Paint(first, one, nil, "enemy", "nameplate3")
    assert(not a.pulse.playing, "unreadable comparison selected a target")
    live.Paint(first, one, nil, "enemy", target)
    live.Disable()
    assert(not a.pulse.playing and not b.pulse.playing)
    UnitIsUnit, draw.Paint = previousUnit, paint
    PixelUtil, Widget.GetEffectiveScale = pixels, getScale
end
assert(K and I and T and E and Presets,"render tables missing")
local requests,ready={},{}
-- Stand-ins for the layout, aura and alert layers (Layout.lua, Auras.lua, Alerts.lua).
local function Noop() end
C.Layout={Request=function(slot) requests[slot]=(requests[slot] or 0)+1 end,PixelScale=function() return 1 end,
    Forget=Noop}
C.Visibility={SyncVisual=Noop,Visual=function(bar) return bar.frame end}
C.Alerts={Ready=function(entry) ready[entry.key]=(ready[entry.key] or 0)+1 end}
C.MissingGlowGate=Noop
C.Auras={OverlayShown=Noop}
-- Index.lua's consumer arrays for ready glows and assist ants, filled with
-- every entry of the icon bars (the index is not loaded here).
C.Index={ready={},assist={}}
local function IndexIconEntries()
    for _,list in pairs(C.Index) do for i=#list,1,-1 do list[i]=nil end end
    for _,plan in pairs(C.plans) do
        if plan.kind==1 then
            for i=1,#plan.entries do
                C.Index.ready[#C.Index.ready+1]=plan.entries[i]
                C.Index.assist[#C.Index.assist+1]=plan.entries[i]
            end
        end
    end
end

------------------------------------------------------------------ Const
assert(K.GCD_CATEGORY==133 and #K.POINTS==9 and K.POINTS[9]=="BOTTOMRIGHT")
assert(K.CATEGORY_ICONS[4] and K.CATEGORY_ICONS[30] and K.CATEGORY_ICONS[1711] and K.CATEGORY_ICONS[2566])
-- Every hardcoded category icon has the bag items its count sums.
for category in pairs(K.CATEGORY_ICONS) do
    local items=Presets.CATEGORY_ITEMS[category]
    assert(type(items)=="table" and #items>0,"category "..category.." needs its bag items")
    for i=1,#items do assert(type(items[i])=="number" and items[i]>0 and math.floor(items[i])==items[i]) end
end
do
    local desat=K.DesatCurve()
    assert(desat.type==1 and desat.points[1][1]==0 and desat.points[1][2]==0 and desat.points[2][1]==.001 and desat.points[2][2]==1)
    assert(K.DesatCurve()==desat,"desat curve must be shared")
    local alpha=K.StepCurve(100,40)
    assert(alpha.points[1][2]==1 and alpha.points[2][2]==.4 and K.StepCurve(100,40)==alpha and K.StepCurve(100,50)~=alpha)
    local texture=New("Texture")
    local group=K.FlipBook(texture,K.GLOW[1])
    local flip=group.flip
    assert(group.last.SetLooping=="REPEAT" and flip.last.SetFlipBookRows==6 and flip.last.SetFlipBookColumns==5
        and flip.last.SetFlipBookFrames==30 and flip.last.SetDuration==1,"flipbook parameters")
    assert(K.GLOW[1].atlas=="UI-HUD-ActionBar-Proc-Loop-Flipbook" and K.GLOW[1].scale==1.4)
    assert(K.GLOW[2].atlas=="rotationhelper_ants_flipbook" and K.GLOW[2].scale==101/65 and K.GLOW[3].pulse==.6)
    C.state.px=768/1440
    local snapped=K.Snap(10)
    assert(math.abs(snapped/C.state.px-math.floor(snapped/C.state.px+.5))<1e-9,"snap must land on whole pixels")
    assert(math.abs(K.Pixels(2)-2*C.state.px)<1e-12)
    C.state.px=1
end

------------------------------------------------------------------ fixtures
local rules=NS.SuiteCatalog.cooldownManager.rules
local function View(slot,index)
    local view={key=slot,index=index,kind=1,builtin=true,title=slot,styleGen=1,layoutGen=1,behaviorGen=1}
    for suffix,key in pairs(NS.CDM.KEYS[slot]) do view[suffix]=rules[key].default end
    view.borderR,view.borderG,view.borderB=S.RGB(view.borderColor)
    view.glowR,view.glowG,view.glowB=S.RGB(view.glowColor)
    view.rangeR,view.rangeG,view.rangeB=S.RGB(view.rangeColor)
    return view
end
local ess,uti=View("ess",1),View("uti",2)
C.views.ess,C.views.uti=ess,uti
assert(ess.size==40 and ess.height==90 and ess.perRow==9 and ess.gap==2 and ess.anchor==1 and ess.keybind==false
    and ess.cdText==true and ess.range==true and ess.charges==true and ess.stackPos==9,"catalog defaults changed")
assert(uti.size==32 and uti.height==90 and uti.perRow==12 and uti.gap==2 and uti.anchor==2 and uti.side==1,"utility defaults changed")
-- Built-in cooldown icons are 10:9, snapped to whole pixels.
do
    local function Footprint(slot) return K.IconSize(View(slot,NS.CDM.SLOT_INDEX[slot])) end
    local w,h=Footprint("ess");assert(w==40 and h==36)
    w,h=Footprint("uti");assert(w==32 and h==29)
    w,h=Footprint("def");assert(w==32 and h==29)
    w,h=Footprint("ext");assert(w==28 and h==25)
end
C.bars.ess={frame=CreateFrame("Frame",nil,nil)}
C.bars.uti={frame=CreateFrame("Frame",nil,nil)}
local function Entry(key,slot,fields)
    local entry={key=key,src=key:sub(1,1),id=tonumber(key:sub(2)),family=1,linked=C.EMPTY,ov=C.EMPTY,slot=slot,known=true}
    for field,value in pairs(fields) do entry[field]=value end
    C.entries[key]=entry
    return entry
end
local b1=Entry("b1","ess",{spell=100,base=100,hasRange=true,texture=1001,charges=false})
local b2=Entry("b2","ess",{spell=200,base=200,texture=1002,charges=true})
local b3=Entry("b3","ess",{spell=300,base=300,hasRange=true,texture=1003})
local b4=Entry("b4","ess",{spellCategory=4,texture=K.CATEGORY_ICONS[4]})
local e13=Entry("e13","ess",{equipSlot=13,itemID=1013,texture=1013})
local s300=Entry("s300","uti",{spell=300,base=300,hasRange=true,texture=1003})
local b6=Entry("b6","uti",{spell=600,base=600,texture=1006,charges=false})
Info(100,false,false);Info(200,false,false);Info(300,false,false);Info(600,false,false);Info(400,false,false)
C.plans.ess={slot="ess",kind=1,entries={b1,b2,b3,b4,e13}}
C.plans.uti={slot="uti",kind=1,entries={s300,b6}}

------------------------------------------------------------------ Icons: pools, styling, memoization
I.Sync("ess");I.Sync("uti")
assert(C.Diagnostics.IconCount("ess")==5 and C.Diagnostics.IconCount("uti")==2)
local zoomLeft, zoomRight = K.Crop({zoom=20,showIconBorder=false}, 40, 40)
assert(math.abs(zoomLeft-.10)<1e-9 and math.abs(zoomRight-.90)<1e-9,
    "a stronger explicit zoom must win over the borderless minimum")
assert(b1.icon.template=="PingReceiverAttributeTemplate" and b1.icon.ping==true
    and b1.icon.attributes["ping-receiver"]==true and not b1.icon:GetAllowRadialWheel(),"live icons are contextual ping receivers")
assert(b1.icon:GetIsPingable() and b1.icon:GetTargetInfo().spellID==100,"spell ping target")
assert(b4.icon:GetTargetInfo().spellCategoryID==4,"consumable category ping target")
assert(e13.icon:GetTargetInfo().itemID==1013,"equipped trinket ping target")
assert(Calls(b1.icon,"SetAttribute")==1,"ping receiver state is set once on binding")
for _,entry in ipairs(C.plans.ess.entries) do
    local icon=entry.icon
    assert(icon and icon.entry==entry and icon.parent==C.bars.ess.frame,"icon must be pooled under its bar frame")
    assert(icon.cd.template=="CooldownFrameTemplate" and icon.cd.scripts.OnCooldownDone,"swipe needs OnCooldownDone")
    assert(icon.tex.last.SetTexture==entry.texture,"texture")
    assert(icon.w==40 and icon.h==36 and Calls(icon,"SetSize")==1)
    -- Wider than tall: the art is cropped top and bottom to keep its aspect.
    local tex=icon.tex
    assert(math.abs(tex.tcL-.08)<1e-9 and math.abs(tex.tcR-.92)<1e-9 and tex.tcT>.08 and tex.tcB<.92,
        "borderless 10:9 crop must hide the artwork rim")
    assert(math.abs((tex.tcB-tex.tcT)/(tex.tcR-tex.tcL)-36/40)<1e-9,"texture aspect must match the full icon")
    local countdown=icon.cd.countdown
    assert(countdown.font=="Fonts\\TEST.TTF" and countdown.size==math.max(10,math.floor(36*.38)) and countdown.flags=="OUTLINE",
        "countdown size follows the icon height")
    assert(icon.cd.last.SetHideCountdownNumbers==false,"countdown shown when cdText is on")
    assert(Calls(icon,"EnableMouseMotion")==0 and not icon.mouse,"no mouse without tooltips")
    assert(icon.count.last.SetPoint=="BOTTOMRIGHT")
end
assert(b2.icon.chargeCd and not b1.icon.chargeCd,"recharge edge only for charge entries")
assert(b2.icon.chargeCd.last.SetDrawSwipe==false and b2.icon.chargeCd.last.SetDrawEdge==true)
-- Cone of Cold: the target slow can outlast the spell. The native aura icon
-- must cover both running clocks, then reveal the real time left on loss.
do
    local icon, old = b2.icon, b2.ov
    local base = icon:GetFrameLevel()
    b2.unit, b2.hasAura, b2.auraIDs = "target", true, { [120]=true }
    I.Apply(b2)
    assert(icon.cd.level < base + K.LEVEL.cd and icon.chargeCd.level < base + K.LEVEL.cd
        and not icon.cd.last.SetHideCountdownNumbers, "active debuff must cover the running cooldown and charge numbers")
    local priorLayer=ess.cdLayer
    ess.cdLayer=4
    b2.ov={auraCountdown=1,textTop=3}
    I.Apply(b2)
    assert(icon.cd.level<base+K.LEVEL.cd and icon.chargeCd.level<base+K.LEVEL.cd,
        "a manual text layer must not lift the underlying clocks above the effect")
    ess.cdLayer=priorLayer
    b2.ov={auraCountdown=2}
    I.Apply(b2)
    assert(icon.cd.level > base + K.LEVEL.cd and icon.chargeCd.level > base + K.LEVEL.cd + 2,
        "cooldown selection must keep the original number over the aura")
    b2.ov={showAura=false}
    I.Apply(b2)
    assert(icon.chargeCd.level==base+K.LEVEL.charge and icon.cd.level>base+K.LEVEL.cd,"overlay off restores normal layers")
    b2.ov=old
    I.Apply(b2)
    b2.unit,b2.hasAura,b2.auraIDs=nil,nil,nil
    I.Apply(b2)
    assert(icon.chargeCd.level==base+K.LEVEL.charge and icon.cd.level>base+K.LEVEL.cd,"aura removal restores normal layers")
end
do
    local before=writes
    I.Sync("ess");I.Sync("uti");I.Style("ess")
    assert(writes==before,"unchanged sync must not write: "..(writes-before))
    ess.styleGen=2
    I.Sync("ess")
    assert(Calls(b1.icon,"SetSize")==2 and Calls(s300.icon,"SetSize")==1,"style only on the bar whose generation moved")
    before=writes
    I.Style("ess")
    assert(writes==before,"style pass without generation change must not write")
end
-- Tooltips: mouse motion only while enabled; hidden bars show none.
do
    ess.tooltips=true
    I.Style("ess")
    assert(Calls(b1.icon,"EnableMouseMotion")==1 and b1.icon.last.EnableMouseMotion==true)
    I.Style("ess")
    assert(Calls(b1.icon,"EnableMouseMotion")==1,"mouse state memoized")
    b1.icon.scripts.OnEnter(b1.icon)
    assert(GameTooltip.last.SetSpellByID==100 and Calls(GameTooltip,"SetSpellByID")==1)
    e13.icon.scripts.OnEnter(e13.icon)
    assert(GameTooltip.last.SetInventoryItem=="player")
    C.bars.ess.hidden=true
    local before=Calls(GameTooltip,"SetOwner")
    b1.icon.scripts.OnEnter(b1.icon)
    assert(Calls(GameTooltip,"SetOwner")==before,"hidden bar must not show tooltips")
    -- A hidden bar is only transparent: its icons give up mouse motion, and
    -- syncs and restyles while it stays hidden keep them off without writes.
    I.SetBarMouse("ess",false)
    for _,entry in ipairs(C.plans.ess.entries) do
        assert(entry.icon.mouse==false and entry.icon.last.EnableMouseMotion==false,"hidden bar icons must drop the mouse")
        assert(entry.icon.ping==false and entry.icon.attributes["ping-receiver"]==false,"hidden bar icons must release ping targets")
    end
    local quiet=writes
    I.SetBarMouse("ess",false);I.Style("ess");I.Sync("ess")
    assert(writes==quiet,"a hidden bar keeps its icons mouse-free without writes")
    C.bars.ess.hidden=nil
    I.SetBarMouse("ess",true)
    assert(b1.icon.mouse==true and b1.icon.last.EnableMouseMotion==true and s300.icon.mouse==false,"shown again: tooltips take the mouse back")
    assert(b1.icon.ping==true and b1.icon.attributes["ping-receiver"]==true,"shown bar restores ping targets")
    quiet=writes
    I.SetBarMouse("ess",true);I.Style("ess")
    assert(writes==quiet,"bar mouse memoized")
    I.SetBarMouse("nope",true)
    ess.tooltips=false
    I.Style("ess")
    assert(b1.icon.last.EnableMouseMotion==false)
    assert(b1.icon.ping==true and b1.icon:GetIsPingable(),"ping remains available with tooltips off")
    b1.icon.scripts.OnEnter(b1.icon)
    assert(Calls(GameTooltip,"SetOwner")==before,"tooltips off")
end
-- Threshold formatter: shared per signature, nil when off.
do
    C.state.threshold=3
    ess.styleGen=3;uti.styleGen=2
    I.Sync("ess");I.Sync("uti")
    local formatter=b1.icon.cd.formatter
    assert(formatter and b2.icon.cd.formatter==formatter and s300.icon.cd.formatter==formatter and createdFormatters==1)
    local points=formatter.points
    assert(points[1].threshold==0 and points[1].format=="|cffff5a3c%.0f|r" and points[1].rounding==1)
    assert(points[2].threshold==3 and points[2].format=="%.0f" and points[2].rounding==1)
    assert(points[3].threshold==60 and points[3].format=="%d:%02d" and points[3].components[1].div==60 and points[3].components[2].mod==60)
    assert(points[4].threshold==3600 and points[4].format=="%dh" and points[4].components[1].div==3600)
    local calls=Calls(b1.icon.cd,"SetCountdownFormatter")
    I.Sync("ess")
    assert(Calls(b1.icon.cd,"SetCountdownFormatter")==calls,"formatter memoized")
    C.state.threshold=0
    ess.styleGen=4;uti.styleGen=3
    I.Sync("ess");I.Sync("uti")
    assert(b1.icon.cd.formatter==nil and Calls(b1.icon.cd,"SetCountdownFormatter")==calls+1)
end
-- Keybind text is lazy and follows the entry to a new icon; keybinds are off by default.
do
    assert(not b1.icon.keyText)
    I.SetKeybind(b1,"S1")
    local key=b1.icon.keyText
    assert(key and key.last.SetText=="S1" and key.font and key.last.SetPoint=="TOPRIGHT" and key.shown==false)
    I.SetKeybind(b1,"S1")
    assert(Calls(key,"SetText")==1,"keybind text memoized")
    ess.keybind=true;ess.styleGen=5
    I.Sync("ess")
    assert(key.shown==true and Calls(key,"SetText")==1,"turning keybinds on shows the text")
    ess.keybindBadge=true;ess.styleGen=ess.styleGen+1
    I.Sync("ess")
    assert(b1.icon.keyBackground.shown and b1.icon.keyBorder.shown,"key badge missing")
    I.SetKeybind(b1,"")
    assert(not b1.icon.keyBackground.shown,"empty key kept its badge")
    I.SetKeybind(b1,"S1")
    ess.keybindBadge=false
    ess.keybind=false;ess.styleGen=ess.styleGen+1
    I.Sync("ess")
    assert(key.shown==false)
end
-- A released icon takes its aura overlay (at once, combat too) and its
-- layout memo with it: a rebound icon never shows the old aura and is
-- placed and reported again.
do
    local overlays,forgot={},{}
    C.Auras.OverlayShown=function(entry,on,icon) overlays[#overlays+1]={entry,on,icon} end
    C.Layout.Forget=function(icon) forgot[#forgot+1]=icon end
    local icon=b6.icon
    C.plans.uti.entries={s300}
    I.Sync("uti")
    assert(#overlays==1 and overlays[1][1]==b6 and overlays[1][2]==false and overlays[1][3]==icon,
        "a released icon must switch its aura overlay off")
    assert(#forgot==1 and forgot[1]==icon and b6.icon==nil,"a released icon must drop its layout memo")
    C.plans.uti.entries={s300,b6}
    I.Sync("uti")
    assert(b6.icon and #overlays==1 and #forgot==1,"binding does not release")
    C.Auras.OverlayShown,C.Layout.Forget=Noop,Noop
end

------------------------------------------------------------------ Time: secret sinks and isolation
for _,plan in pairs(C.plans) do
    if plan.kind==1 then for _,entry in ipairs(plan.entries) do T.Refresh(entry,"full") end end
end
assert(b1.cooling==false and b1.hidden==false and not b1.icon.cd.running)
local function Snapshot(entry) local icon=entry.icon;return Calls(icon.cd,"SetCooldownFromDurationObject")+Calls(icon.cd,"Clear")+Calls(icon.tex,"SetDesaturation")+Calls(icon,"SetAlpha")+Calls(icon.count,"SetText") end
do
    local other=Snapshot(b2)+Snapshot(b3)+Snapshot(s300)
    Info(100,true,false)
    local changed=T.Refresh(b1,"cooldown")
    assert(changed==false and b1.cooling==true and b1.coolStart==100)
    assert(b1.icon.cd.running and b1.icon.tex.last.SetDesaturation==SECRET_NUM,"desaturation must come from the C-side curve")
    assert(b1.icon.count.last.SetText==SECRET_COUNT,"display count goes straight to SetText")
    assert(Snapshot(b2)+Snapshot(b3)+Snapshot(s300)==other,"other entries must not be written")
    NS.Client.requiresQuantityTag=true
    assert(loadfile(root.."/MSUF_Suite_CooldownManager/Time.lua"))("MSUF_Suite_CooldownManager",P)
    local ptrTime=C.Time
    C.Time=T
    ptrTime.Refresh(b1,"cooldown")
    assert(b1.icon.cd.running and b1.icon.tex.last.SetDesaturation==0,
        "an untagged curve must leave the PTR cooldown swipe working")
    NS.Client.requiresQuantityTag=nil
end
-- Opacity curve per spell choice; the secret result feeds SetAlpha.
do
    b6.ov={cdAlpha=40,readyAlpha=100}
    Info(600,true,false)
    T.Refresh(b6,"cooldown")
    assert(b6.icon.last.SetAlpha==SECRET_NUM,"cooldown opacity must come from the curve")
    Info(600,false,false)
    T.Refresh(b6,"cooldown")
    assert(b6.icon.last.SetAlpha==1 and b6.icon.tex.last.SetDesaturation==0)
    local calls=Calls(b6.icon,"SetAlpha")
    T.Refresh(b6,"cooldown")
    assert(Calls(b6.icon,"SetAlpha")==calls,"ready opacity memoized")
end
-- GCD on display: the swipe runs but no ready alert or cooling follows.
do
    Info(200,true,true)
    charges[200]={maxCharges=2,isActive=false,currentCharges=Secret("number"),cooldownStartTime=SECRET_START}
    T.Refresh(b2,"cooldown")
    assert(b2.cooling==false)
    Info(200,false,false)
    b2.icon.cd.scripts.OnCooldownDone(b2.icon.cd)
    assert(not ready.b2,"a GCD must not raise a ready alert")
end
-- Real cooldown: one ready alert on the OnCooldownDone edge.
do
    now=110
    Info(100,false,false)
    b1.icon.cd.scripts.OnCooldownDone(b1.icon.cd)
    assert(ready.b1==1 and b1.cooling==false and b1.coolStart==nil)
    b1.icon.cd.scripts.OnCooldownDone(b1.icon.cd)
    assert(ready.b1==1,"ready alert exactly once")
    -- Under two seconds: no alert.
    Info(100,true,false)
    T.Refresh(b1,"cooldown")
    now=111.5
    Info(100,false,false)
    b1.icon.cd.scripts.OnCooldownDone(b1.icon.cd)
    assert(ready.b1==1 and b1.cooling==false,"short cooldowns stay silent")
end
-- A real cooldown that ends inside another spell's GCD (showGCD off): the
-- GCD-free swipe ran out, so the entry is ready although isActive still
-- reports the GCD and the GCD-free duration is secret. Nothing is queried
-- for the main cooldown.
do
    Info(100,true,false)
    T.Refresh(b1,"cooldown")
    assert(b1.cooling==true and b1.icon.cdReal==true,"the swipe holds the GCD-free duration")
    now=120
    Info(100,true,true)
    local queries,alerts=cooldownQueries,ready.b1
    b1.icon.cd.scripts.OnCooldownDone(b1.icon.cd)
    assert(b1.cooling==false and ready.b1==alerts+1,"a cooldown ending inside a GCD must be ready")
    assert(cooldownQueries==queries,"an expired swipe must not query the main cooldown")
    assert(not b1.icon.cd.running and b1.icon.tex.last.SetDesaturation==0 and b1.icon.cdReal==nil)
    -- Showing the GCD: the swipe's end can be a GCD end, so the state is read.
    C.state.showGCD=true
    Info(100,true,false)
    T.Refresh(b1,"cooldown")
    assert(b1.cooling==true and b1.icon.cdReal==false)
    now=130
    Info(100,false,false)
    queries=cooldownQueries
    b1.icon.cd.scripts.OnCooldownDone(b1.icon.cd)
    assert(b1.cooling==false and cooldownQueries==queries+1)
    C.state.showGCD=false
end
-- Charge spells: cooling holds until every charge is back.
do
    Info(200,true,false)
    charges[200].isActive=true
    T.Refresh(b2,"cooldown")
    assert(b2.cooling and b2.icon.chargeCd.running,"recharge edge runs while recharging")
    assert(b2.icon.chargeCd.last.SetHideCountdownNumbers==true, "two countdowns would be visible with no charges left")
    now=145
    Info(200,false,false)
    T.Refresh(b2,"charges")
    assert(b2.cooling==true and not ready.b2,"one charge back is not ready yet")
    local charge = b2.icon.chargeCd
    assert(charge.running and charge.last.SetHideCountdownNumbers==false,
        "the remaining recharge loses its countdown when the first charge returns")
    assert(b2.icon.cd.last.SetHideCountdownNumbers==false and not b2.icon.cd.running,
        "only the recharge should still be running")
    b2.ov={timeText=3}
    T.Refresh(b2,"full")
    assert(charge.last.SetHideCountdownNumbers==true,"per-spell countdown Off leaked recharge numbers")
    b2.ov=C.EMPTY
    T.Refresh(b2,"full")
    assert(charge.last.SetHideCountdownNumbers==false,"returning to the bar setting did not restore recharge numbers")
    b2.ov={threshold=5}
    T.Refresh(b2,"full")
    assert(charge.formatter and charge.formatter==b2.icon.cd.formatter,"recharge did not inherit the spell formatter")
    ess.cooldownDuration=true
    I.StyleIcon(b2.icon,ess)
    assert(charge:GetCountdownFontString().last.SetPoint=="RIGHT","recharge text was not placed on the timer bar")
    ess.cooldownDuration=false
    I.StyleIcon(b2.icon,ess)
    assert(charge:GetCountdownFontString().last.SetPoint=="CENTER","recharge text did not return to the icon")
    b2.ov=C.EMPTY
    T.Refresh(b2,"full")
    charges[200].isActive=false
    b2.icon.cd.scripts.OnCooldownDone(b2.icon.cd)
    assert(b2.cooling==false and ready.b2==1 and not b2.icon.chargeCd.running)
    -- The last charge returns inside a GCD: the recharge edge ends, the main
    -- cooldown only shows the GCD (secret GCD-free duration), and the plain
    -- charge isActive=false settles it.
    Info(200,true,false)
    charges[200].isActive=true
    T.Refresh(b2,"cooldown")
    assert(b2.cooling==true)
    Info(200,true,true)
    T.Refresh(b2,"charges")
    assert(b2.cooling==true,"a recharging spell stays cooling")
    now=150
    charges[200].isActive=false
    b2.icon.chargeCd.scripts.OnCooldownDone(b2.icon.chargeCd)
    assert(b2.cooling==false and ready.b2==2,"every charge back inside a GCD must be ready")
    Info(200,false,false)
end
-- SPELL_UPDATE_CHARGES ("recharge", no payload): while a charge is
-- available the main swipe is clear, so only the recharge swipe and the
-- count are read and the main state holds; a main swipe that shows (no
-- charge left) is read in full.
do
    charges[200].isActive=false
    T.Refresh(b2,"cooldown")
    assert(b2.cooling==false and not b2.icon.cdSet,"a charge available: the main swipe is clear")
    charges[200].isActive=true
    local queries,durationsBefore,counts=cooldownQueries,durationCalls,Calls(b2.icon.count,"SetText")
    local mainWrites=Calls(b2.icon.cd,"SetCooldownFromDurationObject")+Calls(b2.icon.cd,"Clear")
    T.Refresh(b2,"recharge")
    assert(cooldownQueries==queries and durationCalls==durationsBefore+1,"recharge read the main cooldown")
    assert(b2.icon.chargeCd.running and Calls(b2.icon.count,"SetText")==counts+1,"recharge swipe and count follow")
    assert(Calls(b2.icon.cd,"SetCooldownFromDurationObject")+Calls(b2.icon.cd,"Clear")==mainWrites,"the main swipe is untouched")
    assert(b2.cooling==false,"a spent charge with one left is not cooling")
    -- No charge left: the main swipe shows and is read in full.
    Info(200,true,false)
    T.Refresh(b2,"cooldown")
    assert(b2.cooling==true and b2.icon.cdSet==true)
    queries=cooldownQueries
    T.Refresh(b2,"recharge")
    assert(cooldownQueries==queries+1 and b2.cooling==true,"a showing main swipe is read in full")
    -- The main swipe ran out (a charge is back): cooling holds while
    -- recharging, and the last charge back settles it without a main query.
    Info(200,false,false)
    b2.icon.cd.scripts.OnCooldownDone(b2.icon.cd)
    assert(b2.cooling==true and not b2.icon.cdSet,"one charge back is not ready yet")
    local alerts=ready.b2 or 0
    charges[200].isActive=false
    queries=cooldownQueries
    now=now+10
    T.Refresh(b2,"recharge")
    assert(cooldownQueries==queries and b2.cooling==false and ready.b2==alerts+1,"every charge back is ready")
    assert(not b2.icon.chargeCd.running,"the recharge swipe clears")
end
-- Outside SPELL_UPDATE_COOLDOWN, isOnGCD is ignored when a plain probe exists or state is known.
do
    Info(300,true,true)
    T.Refresh(b3,"full")
    assert(b3.cooling==false,"unknown state falls back to isOnGCD")
    Info(300,true,false)
    T.Refresh(b3,"charges")
    assert(b3.cooling==false,"secret duration keeps the last known state")
    Info(300,false,false)
    T.Refresh(b3,"cooldown")
end
-- hideReady: the ready edge hides the entry and requests one relayout; never in preview.
do
    b3.ov={hideReady=true}
    Info(300,true,false)
    assert(T.Refresh(b3,"cooldown")==false and b3.hidden==false)
    now=160
    Info(300,false,false)
    requests.ess=nil
    b3.icon.cd.scripts.OnCooldownDone(b3.icon.cd)
    assert(b3.hidden==true and requests.ess==1,"ready edge with hideReady relayouts its bar once")
    C.state.preview=true
    assert(T.Refresh(b3,"full")==true and b3.hidden==false,"preview never hides")
    C.state.preview=false
    assert(T.Refresh(b3,"full")==true and b3.hidden==true)
    b3.ov=C.EMPTY
    T.Refresh(b3,"full")
end
-- Category entries: nothing known clears; a known source spell is a spell entry.
do
    T.Refresh(b4,"cooldown")
    assert(not b4.icon.cd.running and b4.cooling==false)
    b4.catSpell=400
    Info(400,true,false)
    T.Refresh(b4,"cooldown")
    assert(b4.icon.cd.running and b4.cooling==true)
    Info(400,false,false)
    T.Refresh(b4,"cooldown")
end
-- Category counts: the bag count of every rank behind the category
-- (Presets.CATEGORY_ITEMS) summed, uses included; secret counts are skipped;
-- cleared at zero and while charges are off.
do
    local items=Presets.CATEGORY_ITEMS[4]
    local count=b4.icon.count
    assert(#items>=3 and count.last.SetText=="" and b4.icon.countOff==true,"an empty bag shows no count")
    b4.catSpell=nil
    bag[items[1]],bag[items[2]],bag[items[3]]=2,1,Secret("number")
    bag[Presets.CATEGORY_ITEMS[30][1]]=7
    T.Refresh(b4,"item")
    assert(count.last.SetText=="","bag totals are cached until the bags change")
    T.BagsChanged()
    local queries=countQueries
    T.Refresh(b4,"item")
    assert(count.last.SetText==3 and b4.icon.countOff==false,"summed ranks; secret counts and other categories stay out")
    assert(countQueries==queries+#items,"one count per rank after a bag change")
    assert(countArgs.bank==false and countArgs.uses==false,"potions count physical bag stacks")
    local quiet=writes
    T.Refresh(b4,"item");T.Refresh(b4,"cooldown");T.Refresh(b4,"full")
    assert(count.last.SetText==3 and b4.icon.lastCount==3,"an unchanged count stays")
    assert(writes==quiet and countQueries==queries+#items,"unchanged bags: no recount and no writes")
    bag[items[1]]=4
    T.BagsChanged()
    T.Refresh(b4,"item")
    assert(count.last.SetText==5)
    -- A behavior change (the controller bumps behaviorGen) re-applies the
    -- icon's text switches on the next full refresh.
    ess.charges=false
    ess.behaviorGen=ess.behaviorGen+1
    T.Refresh(b4,"full")
    assert(count.last.SetText=="" and b4.icon.countOff==true and b4.icon.stackOn==false,"charges off clears the count")
    T.Refresh(b4,"item")
    assert(count.last.SetText=="" and b4.icon.countOff==true,"a hidden count is never written")
    ess.charges=true
    ess.behaviorGen=ess.behaviorGen+1
    T.Refresh(b4,"full")
    assert(count.last.SetText==5,"charges on shows it again")
    bag[items[1]],bag[items[2]],bag[items[3]]=0,nil,nil
    T.BagsChanged()
    T.Refresh(b4,"item")
    assert(count.last.SetText=="" and b4.icon.countOff==true,"zero clears the count")
    -- With a known source spell the bag total still owns the count text:
    -- the spell's display count must not replace it on a later refresh.
    bag[items[1]]=2
    T.BagsChanged()
    b4.catSpell=400
    Info(400,true,false)
    T.Refresh(b4,"cooldown")
    assert(b4.icon.cd.running and count.last.SetText==2)
    T.Refresh(b4,"cooldown")
    assert(count.last.SetText==2,"the source spell's display count replaced the bag count")
    -- Bag events never re-read the category's cooldown (it arrives with
    -- SPELL_UPDATE_COOLDOWN): no query, no write, the state holds.
    queries,quiet=cooldownQueries,writes
    T.Refresh(b4,"item");T.Refresh(b4,"item")
    assert(cooldownQueries==queries and writes==quiet and b4.cooling==true and b4.icon.cd.running,
        "a bag event re-read a category cooldown")
    Info(400,false,false)
    T.Refresh(b4,"cooldown")
    assert(count.last.SetText==2 and b4.cooling==false)
    bag[items[1]],bag[Presets.CATEGORY_ITEMS[30][1]]=nil,nil
    T.BagsChanged()
    T.Refresh(b4,"item")
    assert(count.last.SetText=="")
end
-- Equipment: plain numbers feed one reused duration object; secrets clear.
do
    local created=createdDurations
    equip.start,equip.length,equip.enable=150,120,1
    T.Refresh(e13,"item")
    assert(createdDurations==created+1 and e13.icon.itemDur.sets==1 and e13.icon.cd.running and e13.cooling==true)
    -- A repeated BAG_UPDATE_COOLDOWN with the same cooldown writes nothing.
    local quiet=writes
    T.Refresh(e13,"item");T.Refresh(e13,"item");T.Refresh(e13,"full")
    assert(e13.icon.itemDur.sets==1 and writes==quiet,"an unchanged item cooldown was written again: "..(writes-quiet))
    -- A new cooldown reuses the duration object.
    equip.start=160
    T.Refresh(e13,"item")
    assert(createdDurations==created+1 and e13.icon.itemDur.sets==2 and e13.icon.itemDur.start==160,"item duration must be reused")
    -- The swipe's end retires the cooldown even while the API still reports
    -- it; later bag events with the same values stay quiet.
    now=280
    local alerts=ready.e13 or 0
    e13.icon.cd.scripts.OnCooldownDone(e13.icon.cd)
    assert(e13.cooling==false and not e13.icon.cd.running and ready.e13==alerts+1,"an item swipe's end is its ready edge")
    quiet=writes
    T.Refresh(e13,"item");T.Refresh(e13,"full")
    assert(writes==quiet and e13.cooling==false and e13.icon.itemDur.sets==2,"a finished item cooldown stays finished")
    -- A cooldown already over when first read never arms.
    equip.start=10
    T.Refresh(e13,"item")
    assert(e13.cooling==false and not e13.icon.cd.running and e13.icon.itemDur.sets==2)
    equip.start=Secret("number")
    T.Refresh(e13,"item")
    assert(not e13.icon.cd.running,"secret item values clear the swipe")
    equip.start,equip.length=now,120
    T.Refresh(e13,"item")
    local beforeHidden=ready.e13 or 0
    now=now+5
    equip.enable=SECRET_BOOL
    T.Refresh(e13,"item")
    assert(e13.cooling and not e13.icon.cd.running and (ready.e13 or 0)==beforeHidden,
        "an unreadable trinket state must not generate a ready alert")
    equip.start,equip.length,equip.enable=0,0,1
    T.Refresh(e13,"item")
    assert(e13.cooling==false and ready.e13==beforeHidden+1,"the public trinket end notifies once")
    now=now-5
end
-- Validate every timer field independently with and without the native group
-- predicate. A protected value clears the swipe without a false ready edge.
do (function()
    local host=os.getenv("MSUF_SUITE_TEST_HOST") or root.."/../MidnightSimpleUnitFrames-8.0"
    local strict=dofile(host.."/tools/tests/classpower_secrets.lua")
    local path=root.."/MSUF_Suite_CooldownManager/Time.lua"
    local hidden, oldCheck, oldAny = strict.New("number"), NS.IsSecret, hasanysecretvalues
    local singles, groups = 0, 0
    local function Check(v) return strict.IsSecret(v) or IsSecret(v) end
    NS.IsSecret=function(v) singles=singles+1;return Check(v) end
    local function Any(a,b,c) groups=groups+1;return Check(a) or Check(b) or Check(c) end
    for _, native in ipairs({false,true}) do
        hasanysecretvalues=native and Any or nil
        assert(loadfile(path))("MSUF_Suite_CooldownManager",P)
        local time=C.Time
        local stop=strict.Watch(path,{strict=true})
        for _, field in ipairs({"start","length","enable"}) do
            equip.start,equip.length,equip.enable=now,30,1
            time.Refresh(e13,"item")
            assert(e13.cooling and e13.icon.cd.running)
            local before=ready.e13
            equip[field]=hidden
            time.Refresh(e13,"item")
            assert(e13.cooling and not e13.icon.cd.running and ready.e13==before,"secret "..field.." announced ready")
        end
        local violations=stop()
        assert(#violations==0,table.concat(violations,"\n"))
        equip.start,equip.length,equip.enable=0,0,1
        time.Refresh(e13,"item")
        local oldWrites=writes
        singles,groups=0,0
        for _=1,20 do time.Refresh(e13,"item") end
        assert(groups==(native and 20 or 0) and singles==(native and 0 or 60),"unguarded or repeated item checks")
        assert(not e13.cooling and writes==oldWrites,"an idle item repainted")
        time.Simulate(e13,NewDuration(false,now,15))
        time.Simulate(e13,nil)
        assert(not e13.icon.cd.running and not e13.cooling,"simulation leaked through the idle timer memo")
    end
    NS.IsSecret,hasanysecretvalues,C.Time=oldCheck,oldAny,T
end)() end
-- Bag items: the count waits for the bag change; a new cooldown (the item
-- was used) reads the item's own count again.
do
    local entry=Entry("i9002","uti",{itemID=9002,texture=1902})
    table.insert(C.plans.uti.entries,entry)
    bag[9002]=3
    I.Sync("uti")
    local icon=entry.icon
    assert(icon.count.last.SetText==3 and entry.cooling==false and not icon.cd.running)
    bag[9002]=2
    local queries=countQueries
    T.Refresh(entry,"item")
    assert(icon.count.last.SetText==3 and countQueries==queries,"item counts wait for the bag change")
    itemCd[9002]={now,30,1}
    T.Refresh(entry,"item")
    assert(entry.cooling==true and icon.cd.running and icon.count.last.SetText==2 and countQueries==queries+1,
        "a use reads the item's count again")
    local quiet=writes
    T.Refresh(entry,"item")
    assert(writes==quiet and countQueries==queries+1,"a repeated bag event on a cooling item wrote or counted")
    itemCd[9002],bag[9002]=nil,nil
    table.remove(C.plans.uti.entries)
    I.Sync("uti")
    assert(not entry.icon)
end
-- Several count icons bound in one pass recount the bags once.
do
    local p1=Entry("b8","uti",{spellCategory=4,texture=K.CATEGORY_ICONS[4]})
    local p2=Entry("b9","uti",{spellCategory=4,texture=K.CATEGORY_ICONS[4]})
    table.insert(C.plans.uti.entries,p1)
    table.insert(C.plans.uti.entries,p2)
    local queries=countQueries
    I.Sync("uti")
    assert(countQueries==queries+#Presets.CATEGORY_ITEMS[4],"one recount per pass, not per icon: "..(countQueries-queries))
    local first,second=Presets.CATEGORY_ITEMS[4][1],Presets.CATEGORY_ITEMS[4][2]
    local oldFirst,oldSecond=bag[first],bag[second]
    C.state.potionStockIcon=true
    bag[first],bag[second]=0,2
    T.BagsChanged();T.Refresh(p1,"item")
    assert(p1.categoryItem==second and p1.icon.tex.last.SetTexture==second+100000,"stocked potion not displayed")
    bag[first]=10
    T.BagsChanged();T.Refresh(p1,"item")
    assert(p1.categoryItem==second and p1.icon.count.last.SetText==2,"the stocked potion must show its own count")
    bag[first],bag[second]=3,0
    T.BagsChanged();T.Refresh(p1,"item")
    assert(p1.categoryItem==first and p1.icon.tex.last.SetTexture==first+100000,"depleted potion did not switch")
    local reads=countQueries
    T.Refresh(p1,"item")
    assert(countQueries==reads,"unchanged potion refreshed its inventory")
    C.state.potionStockIcon=false
    bag[second]=10
    T.BagsChanged()
    T.Refresh(p1,"item")
    assert(p1.categoryItem==nil and p1.icon.tex.last.SetTexture==K.CATEGORY_ICONS[4],"generic category did not restore")
    assert(p1.icon.count.last.SetText==13,"the generic category still totals all ranks")
    bag[first],bag[second]=oldFirst,oldSecond

    local healing,otherHealing=Presets.CATEGORY_ITEMS[30][1],Presets.CATEGORY_ITEMS[30][2]
    assert(healing==288946 and otherHealing==288945 and Presets.CATEGORY_ITEMS[30][3]==271884,
        "12.2 health potion ranks must precede the previous season")
    local oldHealing,oldOtherHealing=bag[healing],bag[otherHealing]
    -- The player's choice per icon (ov.potionItem): that rank with its own
    -- count, its other rank while it is used up, 0 of it without either.
    local BEST=NS.CDM.POTION_BEST
    local function Shows(entry,item,count,message)
        T.BagsChanged();T.Refresh(entry,"item")
        assert(entry.categoryItem==item and entry.icon.count.last.SetText==count
            and entry.icon.tex.last.SetTexture==(item and item+100000 or K.CATEGORY_ICONS[4]),message)
    end
    bag[first],bag[second]=5,2
    p1.ov={potionItem=second}
    Shows(p1,second,2,"the chosen rank must win over the better one")
    bag[second]=0
    Shows(p1,first,5,"the other rank steps in")
    bag[first],bag[Presets.CATEGORY_ITEMS[4][3]]=0,4
    Shows(p1,second,0,"a different potion must not stand in for the chosen one")
    p1.ov={potionItem=BEST}
    Shows(p1,Presets.CATEGORY_ITEMS[4][3],4,"best in bags takes the next potion")
    bag[first],bag[second]=1,9
    Shows(p1,first,1,"best in bags takes the higher rank, not the bigger stack")
    p1.ov={potionItem=Presets.CATEGORY_ITEMS[30][1]}
    Shows(p1,first,1,"an item of another category is no choice")
    p1.ov=C.EMPTY
    Shows(p1,nil,14,"without a choice the generic icon totals every potion")
    bag[first],bag[second],bag[Presets.CATEGORY_ITEMS[4][3]]=oldFirst,oldSecond,nil
    p2.spellCategory=30
    C.state.potionStockIcon=true
    bag[healing],bag[otherHealing]=8,12
    T.BagsChanged();T.Refresh(p2,"item")
    assert(p2.categoryItem==healing and p2.icon.count.last.SetText==8,"healing potion must show its own bag count")
    bag[healing],bag[otherHealing]=oldHealing,oldOtherHealing
    C.state.potionStockIcon=false
    T.BagsChanged()
    table.remove(C.plans.uti.entries)
    table.remove(C.plans.uti.entries)
    I.Sync("uti")
    assert(not p1.icon and not p2.icon)
end
-- Healthstones (hideEmpty, from Resolve): the Healthstone item and
-- Blizzard's healthstone category leave their bar while the bags hold none,
-- counts on or off; the refresh reports the flip so the caller relayouts
-- once. Previews show them; potion categories (no hideEmpty) never hide.
local stone,stoneCat
do
    stone=Entry("i5512","uti",{itemID=5512,texture=538745,hideEmpty=true})
    stoneCat=Entry("b10","uti",{spellCategory=1711,texture=K.CATEGORY_ICONS[1711],hideEmpty=true})
    table.insert(C.plans.uti.entries,stone)
    table.insert(C.plans.uti.entries,stoneCat)
    bag[5512]=nil
    I.Sync("uti")
    assert(stone.hidden==true and stone.empty==true and stoneCat.hidden==true and stoneCat.empty==true,"empty healthstones hide")
    assert(stone.icon.countOff==true and stoneCat.icon.countOff==true,"no count while empty")
    bag[5512]=2
    T.BagsChanged()
    assert(T.Refresh(stone,"item")==true and stone.hidden==false and stone.empty==false,"a stone in the bags shows the item")
    assert(T.Refresh(stoneCat,"item")==true and stoneCat.hidden==false and stoneCat.icon.count.last.SetText==2,
        "and the category, with its count")
    assert(stone.icon.count.last.SetText==2)
    assert(T.Refresh(stone,"item")==false and T.Refresh(stoneCat,"full")==false,"no flip, no relayout")
    bag[5512]=1
    T.BagsChanged()
    assert(T.Refresh(stone,"item")==false and stone.hidden==false and stone.icon.countOff==false
        and stone.icon.count.last.SetText==1,"the final healthstone use stays visible")
    assert(T.Refresh(stoneCat,"item")==false and stoneCat.icon.count.last.SetText==1,"native and item counts agree at one use")
    itemCd[5512]={SECRET_START,SECRET_LENGTH,SECRET_BOOL}
    local beforeHidden=stone.cooling
    bag[5512]=0
    T.BagsChanged()
    assert(T.Refresh(stone,"item") and stone.hidden and stone.empty and stone.cooling==beforeHidden,
        "an unreadable cooldown blocked the last public item use")
    bag[5512]=1
    T.BagsChanged()
    assert(T.Refresh(stone,"item") and not stone.hidden and not stone.empty and stone.cooling==beforeHidden,
        "a new public stone must show even while the cooldown is unreadable")
    itemCd[5512]=nil
    -- Counts off: the bags are still read for the hide rule, no count shows.
    -- (A behavior change re-applies the icons' text switches.)
    uti.charges=false
    uti.behaviorGen=uti.behaviorGen+1
    I.Apply(stone);I.Apply(stoneCat)
    bag[5512]=nil
    T.BagsChanged()
    assert(T.Refresh(stone,"item")==true and stone.hidden==true,"counts off still hide an empty stone")
    assert(T.Refresh(stoneCat,"item")==true and stoneCat.hidden==true and stoneCat.icon.countOff==true)
    bag[5512]=2
    T.BagsChanged()
    assert(T.Refresh(stoneCat,"item")==true and stoneCat.hidden==false and stoneCat.icon.countOff==true,"shown, no count")
    uti.charges=true
    uti.behaviorGen=uti.behaviorGen+1
    I.Apply(stone);I.Apply(stoneCat)
    T.Refresh(stoneCat,"item")
    bag[5512]=nil
    T.BagsChanged()
    C.state.preview=true
    assert(T.Refresh(stone,"full")==true and stone.hidden==false and stone.empty==true,"previews show empty stones")
    C.state.preview=false
    assert(T.Refresh(stone,"full")==true and stone.hidden==true)
    -- A flip without a cooling edge re-evaluates the ready glow as well.
    stone.ov={readyGlow=true}
    C.state.inCombat=true
    T.Refresh(stone,"full")
    assert(stone.hidden==true and not stone.icon.gReady,"no ready glow while empty")
    bag[5512]=2
    T.BagsChanged()
    assert(T.Refresh(stone,"item")==true and stone.icon.gReady==true,"a stone back in the bags glows ready")
    bag[5512]=nil
    T.BagsChanged()
    assert(T.Refresh(stone,"item")==true and not stone.icon.gReady,"the glow goes with the last stone")
    C.state.inCombat=false
    stone.ov=C.EMPTY
    T.Refresh(stone,"full")
    T.Refresh(stoneCat,"item")
    T.Refresh(b4,"item")
    assert(b4.icon.countOff==true and b4.hidden==false and b4.empty==false,"an empty potion category stays")
end
-- An empty healthstone reads the bags once per bag change, not per refresh
-- (2026-11-11 raid trace: an empty stone read 1,692 times in 300 s, 50 us a
-- read): with none in the bags it has no uses to lose. A stone entering the
-- bags shows with that bag change; one in the bags keeps reading its uses.
do
    bag[5512]=nil
    T.BagsChanged()
    local queries=countQueries
    T.Refresh(stone,"item");T.Refresh(stoneCat,"item")
    assert(countQueries==queries+2,"an empty stone reads the bags after a bag change: "..(countQueries-queries))
    local quiet=writes
    for _=1,10 do T.Refresh(stone,"item");T.Refresh(stoneCat,"item");T.Refresh(stone,"full");T.Refresh(stoneCat,"full") end
    assert(countQueries==queries+2 and writes==quiet and stone.hidden==true and stoneCat.hidden==true,
        "an empty stone read the bags again without a bag change: "..(countQueries-queries))
    bag[5512]=2
    T.BagsChanged()
    assert(T.Refresh(stone,"item")==true and T.Refresh(stoneCat,"item")==true and stone.icon.count.last.SetText==2
        and stoneCat.icon.count.last.SetText==2,"a stone entering the bags shows with the bag change")
    queries=countQueries
    T.Refresh(stone,"item");T.Refresh(stoneCat,"item")
    assert(countQueries==queries+2,"a stone in the bags reads its uses on every refresh")
    bag[5512]=nil
    T.BagsChanged()
    T.Refresh(stone,"item");T.Refresh(stoneCat,"item")
    assert(stone.hidden==true and stoneCat.hidden==true,"the last stone used hides both")
end
-- An item cooldown on hold (Blizzard starts it when combat ends: false from
-- C_Item, 0 from C_Container and the inventory API) shows no swipe, looks
-- held (desaturated even with desaturation off, at the cooling opacity) and
-- counts as cooling, so no ready alert fires; the use is counted at once.
-- The enabled cooldown then arms the swipe, and its end is one ready edge.
do
    local icon=stone.icon
    bag[5512]=3
    T.BagsChanged()
    stone.ov={desat=2,cdAlpha=40}
    T.Refresh(stone,"full")
    assert(stone.hidden==false and stone.cooling==false and icon.count.last.SetText==3)
    local alerts=ready.i5512 or 0
    itemCd[5512]={now,60,false}
    bag[5512]=2
    T.Refresh(stone,"item")
    assert(stone.cooling==true and not icon.cd.running and icon.tex.last.SetDesaturation==1 and icon.last.SetAlpha==.4,
        "a held cooldown: no swipe, desaturated, cooling opacity")
    assert(icon.count.last.SetText==2 and (ready.i5512 or 0)==alerts,"the use is counted; no ready alert")
    local quiet,queries=writes,countQueries
    T.Refresh(stone,"item");T.Refresh(stone,"cooldown");T.Refresh(stone,"full")
    itemCd[5512]={now,60,0}
    T.Refresh(stone,"item")
    -- Each healthstone refresh rechecks uses even while timing is unchanged;
    -- event routing bounds bag refreshes. Unchanged answers write nothing.
    assert(writes==quiet and countQueries==queries+4 and stone.cooling==true,"held uses refresh once per pass without repaint")
    -- Zero allocation while held.
    collectgarbage("collect")
    collectgarbage("stop")
    for _=1,20 do T.Refresh(stone,"item");T.Refresh(stoneCat,"item") end
    local before=collectgarbage("count")
    for _=1,300 do T.Refresh(stone,"item");T.Refresh(stoneCat,"item") end
    local after=collectgarbage("count")
    collectgarbage("restart")
    assert(after==before,("a held item cooldown allocated %.3f KB"):format(after-before))
    -- Combat ended: the cooldown starts (BAG_UPDATE_COOLDOWN).
    itemCd[5512]={now,60,true}
    T.Refresh(stone,"item")
    assert(stone.cooling==true and icon.cd.running and icon.itemDur.start==now and icon.tex.last.SetDesaturation==0
        and icon.last.SetAlpha==.4,"the released cooldown arms the swipe")
    assert((ready.i5512 or 0)==alerts,"no ready alert on release")
    now=now+61
    icon.cd.scripts.OnCooldownDone(icon.cd)
    assert(stone.cooling==false and not icon.cd.running and ready.i5512==alerts+1 and icon.last.SetAlpha==1,
        "its end is one ready edge")
    -- A secret flag is never compared: the icon clears.
    itemCd[5512]={now,60,SECRET_BOOL}
    T.Refresh(stone,"item")
    assert(stone.cooling==false and not icon.cd.running and ready.i5512==alerts+1)
    -- Equipment slots hold the same way.
    equip.start,equip.length,equip.enable=now,120,0
    T.Refresh(e13,"item")
    assert(e13.cooling==true and not e13.icon.cd.running and e13.icon.tex.last.SetDesaturation==1,"a held trinket")
    equip.enable=1
    T.Refresh(e13,"item")
    assert(e13.cooling==true and e13.icon.cd.running,"the trinket's released cooldown")
    equip.start,equip.length=0,0
    T.Refresh(e13,"item")
    itemCd[5512],bag[5512]=nil,nil
    table.remove(C.plans.uti.entries)
    table.remove(C.plans.uti.entries)
    I.Sync("uti")
    assert(not stone.icon and not stoneCat.icon)
end
-- Item families (WoW Forever, Presets.STOCK): every Healthstone rank is an
-- item of its own on one shared cooldown. The family's entry keeps its key
-- (i5512) and reads the strongest rank the bags hold: that item's cooldown,
-- icon and tooltip, and the count of every rank; Blizzard's category entry
-- counts the same ranks. With none in the bags both hide and the icon is
-- the family's own again. One-item categories (Retail) read no bag for it.
do
    local items=Presets.CATEGORY_ITEMS
    local one=items[1711]
    assert(#one==1 and next(Presets.STOCK)==nil,"Retail has no item families")
    items[1711]={5512,5511,9421}
    Presets.STOCK[5512]=1711
    local family=Entry("i5512","uti",{itemID=5512,texture=538745,hideEmpty=true})
    local native=Entry("b10","uti",{spellCategory=1711,texture=K.CATEGORY_ICONS[1711],hideEmpty=true})
    table.insert(C.plans.uti.entries,family)
    table.insert(C.plans.uti.entries,native)
    T.BagsChanged()
    I.Sync("uti")
    local icon=family.icon
    assert(family.hidden==true and family.empty==true and native.hidden==true and family.categoryItem==nil
        and icon.tex.last.SetTexture==538745,"an empty family hides under its own icon")
    -- A Lesser Healthstone only: the family shows it and reads its cooldown.
    bag[5511]=1
    itemCd[5511]={now,120,true}
    T.BagsChanged()
    assert(T.Refresh(family,"item")==true and family.hidden==false and family.categoryItem==5511
        and icon.tex.last.SetTexture==105511 and icon.count.last.SetText==1,"the held rank shows with its icon and count")
    assert(family.cooling==true and icon.cd.running and icon.itemDur.start==now and icon.itemDur.length==120,
        "the shared cooldown is read from the held rank, not the family's key")
    assert(T.Refresh(native,"item")==true and native.hidden==false and native.icon.count.last.SetText==1,
        "Blizzard's category counts the same ranks")
    uti.tooltips=true
    I.Style("uti")
    icon.scripts.OnEnter(icon)
    assert(GameTooltip.last.SetItemByID==5511,"the tooltip names the held rank")
    -- A stronger rank joins: it leads, and every rank counts.
    bag[9421]=2
    itemCd[9421]={now,120,true}
    T.BagsChanged()
    assert(T.Refresh(family,"item")==false and family.categoryItem==9421 and icon.tex.last.SetTexture==109421
        and icon.count.last.SetText==3 and family.cooling==true,"the strongest held rank leads; all ranks count")
    T.Refresh(native,"item")
    assert(native.icon.count.last.SetText==3)
    -- An unchanged pass repaints nothing and reads no bag: using a rank
    -- changes bag contents, which is what recounts a family.
    local quiet,queries=writes,countQueries
    T.Refresh(family,"item");T.Refresh(native,"item")
    assert(writes==quiet and countQueries==queries,"an unchanged family repainted or recounted")
    -- The stronger rank is used up: the rank that is left takes over, and a
    -- keyed item family requests a keybind refresh only when the shown rank changes.
    local keyRequests, prevKB, prevKeybind = 0, C.Keybinds, uti.keybind
    C.Keybinds = { Request = function() keyRequests = keyRequests + 1 end }
    uti.keybind = true
    bag[9421] = 1
    T.BagsChanged()
    T.Refresh(family, "item")
    assert(keyRequests == 0, "a count change within the same rank must not request a keybind refresh")
    bag[9421]=nil
    T.BagsChanged()
    T.Refresh(family,"item")
    assert(family.categoryItem==5511 and icon.tex.last.SetTexture==105511 and icon.count.last.SetText==1
        and family.cooling==true,"the remaining rank takes over")
    assert(keyRequests == 1, "changing the shown item family rank must request a keybind refresh")
    uti.keybind, C.Keybinds = prevKeybind, prevKB
    -- The last one goes: hidden, the family's own icon again.
    bag[5511]=nil
    T.BagsChanged()
    assert(T.Refresh(family,"item")==true and family.hidden==true and family.categoryItem==nil
        and icon.tex.last.SetTexture==538745,"an emptied family hides")
    assert(T.Refresh(native,"item")==true and native.hidden==true)
    -- A chosen rank shows its own count; without it the strongest held one.
    local ranked=Presets.RANKED
    ranked[1711]=true
    Presets.LISTED[5511],Presets.LISTED[9421]=1711,1711
    bag[5511],bag[9421]=1,2
    for _,entry in ipairs({family,native}) do
        entry.ov={potionItem=5511}
        T.BagsChanged();T.Refresh(entry,"item")
        assert(entry.categoryItem==5511 and entry.icon.count.last.SetText==1 and entry.hidden==false,"the chosen family rank")
    end
    bag[5511]=nil
    T.BagsChanged();T.Refresh(family,"item");T.Refresh(native,"item")
    assert(family.categoryItem==9421 and family.icon.count.last.SetText==2 and native.categoryItem==9421
        and native.icon.count.last.SetText==2,"another rank steps in")
    bag[9421],family.ov,native.ov=nil,C.EMPTY,C.EMPTY
    ranked[1711],Presets.LISTED[5511],Presets.LISTED[9421]=nil,nil,nil
    T.BagsChanged();T.Refresh(family,"item");T.Refresh(native,"item")
    assert(family.hidden and native.hidden and not family.categoryItem and not native.categoryItem)
    itemCd[5511],itemCd[9421]=nil,nil
    items[1711],Presets.STOCK[5512]=one,nil
    uti.tooltips=false
    I.Style("uti")
    T.BagsChanged()
    table.remove(C.plans.uti.entries)
    table.remove(C.plans.uti.entries)
    I.Sync("uti")
    assert(not family.icon and not native.icon)
end
-- An unchanged bag may need a new potion when the player switches talents.
do
    local category=K.SPELL_CATEGORY.FOREVER_COMBAT_POTION
    local pot=Entry("i2459","uti",{itemID=2459,texture=538745,hideEmpty=true})
    Presets.CATEGORY_ITEMS[category],Presets.STOCK[2459]={2459,250937,250949},category
    table.insert(C.plans.uti.entries,pot)
    bag[250937],bag[250949]=2,5
    Presets.preferredPotions={250937}
    T.BagsChanged()
    I.Sync("uti")
    assert(pot.categoryItem==250937 and pot.icon.count.last.SetText==2,"spell potion must not count healing potions")
    Presets.preferredPotions={250949}
    T.Refresh(pot,"item")
    assert(pot.categoryItem==250949 and pot.icon.count.last.SetText==5,"respec without a bag event")
    local queries=countQueries
    T.Refresh(pot,"item")
    assert(queries==countQueries,"stocked combat potion bypassed the bag cache")
    bag[250937],bag[250949],Presets.preferredPotions=nil,nil,nil
    Presets.CATEGORY_ITEMS[category],Presets.STOCK[2459]=nil,nil
    table.remove(C.plans.uti.entries)
    T.BagsChanged()
    I.Sync("uti")
end
-- Category 0 is no category; OnCooldownDone never re-enters its own refresh.
do
    local entry=Entry("b7","uti",{spell=600,base=600,spellCategory=0,texture=1007,charges=false})
    table.insert(C.plans.uti.entries,entry)
    I.Sync("uti")
    Info(600,true,false)
    T.Refresh(entry,"cooldown")
    assert(entry.icon.cd.running and entry.cooling==true,"category 0 entries are spell entries")
    Info(600,false,false)
    local cd=entry.icon.cd
    local nested=0
    local original=Widget.Clear
    Widget.Clear=function(self,...)
        original(self,...)
        if self==cd then nested=nested+1;cd.scripts.OnCooldownDone(cd) end
    end
    cd.scripts.OnCooldownDone(cd)
    Widget.Clear=original
    assert(nested==1 and entry.cooling==false,"Done must not re-enter")
    table.remove(C.plans.uti.entries)
    I.Sync("uti")
    assert(not entry.icon)
end
-- Simulation owns the icon; live refreshes stay out.
do
    local fake=NewDuration(false)
    fake.start,fake.length=now,8
    T.Simulate(b6,fake)
    local calls=Calls(b6.icon.cd,"SetCooldownFromDurationObject")
    Info(600,true,false)
    T.Refresh(b6,"cooldown")
    assert(Calls(b6.icon.cd,"SetCooldownFromDurationObject")==calls,"simulated icon must ignore live events")
    T.Simulate(b6,nil)
    assert(b6.icon.cd.running and not b6.icon.sim)
    Info(600,false,false)
    T.Refresh(b6,"cooldown")
end

------------------------------------------------------------------ Time: zero allocation for spell entries
do
    Info(100,true,false)
    -- A full collect shrinks the Lua stack; warm up afterwards so the
    -- measurement does not count the stack growing back.
    collectgarbage("collect")
    collectgarbage("stop")
    local cd=b1.icon.cd
    for _=1,20 do T.Refresh(b1,"cooldown");T.Refresh(b1,"charges");T.Refresh(b1,"done");T.Refresh(b2,"charges");T.Refresh(b2,"recharge");T.Done(b1.icon,cd) end
    local before=collectgarbage("count")
    for _=1,300 do T.Refresh(b1,"cooldown");T.Refresh(b1,"charges");T.Refresh(b1,"done");T.Refresh(b2,"charges");T.Refresh(b2,"recharge");T.Done(b1.icon,cd) end
    local after=collectgarbage("count")
    collectgarbage("restart")
    assert(after==before,("Time.Refresh allocated %.3f KB"):format(after-before))
    Info(100,false,false)
    T.Refresh(b1,"cooldown")
end

------------------------------------------------------------------ budgets per hot path
-- GCD start that matches an icon while icons ignore the GCD: one cooldown
-- query, one GCD-free duration, the swipe, the curve and the count; no
-- second duration, no cooling. (Icons that do not match the payload are
-- never called: the controller routes by spell.)
do
    Info(100,true,true)
    local queries,durationsBefore,quiet=cooldownQueries,durationCalls,writes
    T.Refresh(b1,"cooldown")
    assert(cooldownQueries==queries+1 and durationCalls==durationsBefore+1,"a GCD refresh queried more than once")
    assert(writes-quiet<=3 and b1.cooling==false,"a GCD refresh wrote "..(writes-quiet).." widgets")
    Info(100,false,false)
    T.Refresh(b1,"cooldown")
end
-- Repeated bag events, unchanged effects and bar mouse: zero allocation
-- and zero widget calls.
do
    equip.start,equip.length,equip.enable=now,60,1
    T.Refresh(e13,"item")
    assert(e13.cooling==true and e13.icon.cd.running)
    b4.catSpell=400
    Info(400,true,false)
    T.Refresh(b4,"cooldown")
    E.Update(b1)
    IndexIconEntries()
    local function Pass()
        T.Refresh(e13,"item")
        T.Refresh(b4,"item")
        E.Update(b1);E.Usable(b1);E.Range(b1,nil);E.ReadRange(b1);E.CombatChanged()
        I.SetBarMouse("ess",true);I.Style("ess");I.Sync("ess")
    end
    collectgarbage("collect")
    collectgarbage("stop")
    for _=1,20 do Pass() end
    local quiet,queries,counted=writes,cooldownQueries,countQueries
    local before=collectgarbage("count")
    for _=1,300 do Pass() end
    local after=collectgarbage("count")
    collectgarbage("restart")
    assert(after==before,("repeated bag, effect and mouse passes allocated %.3f KB"):format(after-before))
    assert(writes==quiet,"repeated bag, effect and mouse passes wrote "..(writes-quiet).." widgets")
    assert(cooldownQueries==queries and countQueries==counted,"repeated bag events queried cooldowns or counts")
    Info(400,false,false)
    T.Refresh(b4,"cooldown")
    equip.start,equip.length=0,0
    T.Refresh(e13,"item")
    b4.catSpell=nil
    T.Refresh(b4,"full")
end
-- Item and equipment cooldowns (instructions, GC stopped): a repeated
-- refresh, and a new cooldown on every refresh. These budgets hold the
-- instructions measured on 2026-10-02 at q11/merge, before the named modes of
-- wave 3, plus 2 %.
do
    local function Cost(fn)
        local n=0
        collectgarbage("stop")
        debug.sethook(function() n=n+1 end,"",1)
        fn()
        debug.sethook()
        collectgarbage("restart")
        return n
    end
    local function Budget(label,used,baseline)
        assert(used<=math.floor(baseline*1.02),
            ("%s: %d instructions, budget %d (+2%%)"):format(label,used,math.floor(baseline*1.02)))
    end
    equip.start,equip.length,equip.enable=now,60,1
    T.Refresh(e13,"item")
    -- A spell known to have no charges skips charge handling. This warm refresh
    -- took 310 instructions before the shortcut and 257 after it.
    assert(b1.charges==false)
    Info(100,false,false)
    T.Refresh(b1,"cooldown")
    local queries,durations=cooldownQueries,durationCalls
    Budget("time: spell without charges",Cost(function() T.Refresh(b1,"cooldown") end),257)
    assert(cooldownQueries==queries+1 and durationCalls==durations,"extra reads for a spell without charges")
    -- 2026-10-02: 371 -> 387. Category item cooldowns (Forever 70170) share the
    -- item timing with ItemState through ItemTiming and carry the modRate:
    -- one call and the rate compare per unchanged refresh. Wave 4: 387 -> 372 and
    -- 451 -> 436 with Time.lua testing secrets through issecretvalue directly.
    -- 2026-11-03: 372 -> 384 for healthstone-specific bag timing/count guards.
    -- Ordinary items/potions gain no native reads; healthstones recheck uses
    -- once per refresh, with bag bursts still coalesced at 0.1 seconds.
    Budget("time: an unchanged item cooldown refresh",Cost(function() T.Refresh(e13,"item");T.Refresh(b4,"item") end),384)
    -- 2026-10-02: 427 -> 451, the same ItemTiming call and modRate as above.
    Budget("time: a new item cooldown",Cost(function() equip.start=equip.start+1;T.Refresh(e13,"item") end),436)
    equip.start,equip.length=0,0
    T.Refresh(e13,"item")
    b4.catSpell=nil
    T.Refresh(b4,"full")
end

------------------------------------------------------------------ bounded native caches
-- Curves and formatters are shared per value, and a slider or a color picker
-- drag makes a new value on every tick: the caches keep two generations of
-- K.CACHE_LIMIT entries and let the rest be collected.
do
    local limit=K.CACHE_LIMIT
    assert(type(limit)=="number" and limit>=64 and limit<=1024,"the native caches have a limit")
    local function Live(set)
        collectgarbage("collect")
        local n=0
        for _ in pairs(set) do n=n+1 end
        return n
    end
    assert(K.StepCurve(30,60)==K.StepCurve(30,60) and K.StepCurve(0,100)==K.DesatCurve(),"a value shares its curve")
    local curves=Live(liveCurves)
    for from=0,100 do
        for to=0,100 do K.StepCurve(from,to) end
    end
    assert(Live(liveCurves)-curves<=2*limit,"a slider drag kept "..(Live(liveCurves)-curves).." curves alive")
    local a,b=K.StepCurve(25,75),nil
    b=K.StepCurve(25,75)
    assert(a==b and a.points[2][2]==.75,"a repeated value is still shared and right")
    assert(K.CountdownFormatter(5,1,.5,0)==K.CountdownFormatter(5,1,.5,0),"a value shares its formatter")
    local formatters=Live(liveFormatters)
    for i=1,6*limit do K.CountdownFormatter(5,(i%256)/255,math.floor(i/256)/255,.5) end
    assert(Live(liveFormatters)-formatters<=2*limit,"a color drag kept "..(Live(liveFormatters)-formatters).." formatters alive")
    local made=createdFormatters
    local one=K.CountdownFormatter(9,.2,.4,.6)
    assert(K.CountdownFormatter(9,.2,.4,.6)==one and createdFormatters==made+1,"a formatter just made is a hit")
    local points=one.points
    assert(points[1].format=="|cff336699%.0f|r" and points[2].threshold==9,"the formatter keeps its breakpoints")
    -- Per-spell glow, keybind and stack colors (K.HexRGB): a picker drag
    -- keeps two generations of decoded colors, not one per tick.
    local r,g,b=K.HexRGB("ff8000")
    assert(r==1 and g==128/255 and b==0 and K.HexRGB("ff8000")==1,"a hex decodes to its color")
    local function Drag(from,count)
        for i=from,from+count-1 do K.HexRGB(string.format("%06x",i)) end
        collectgarbage("collect")
        return collectgarbage("count")
    end
    -- The interpreter's own string table grows once with the drag's hex
    -- strings (a jump of its size, wherever the count crosses it): a long drag
    -- warms it up, an equally long one after it must keep no more.
    local start=Drag(0,0)
    local warm=Drag(1,20*limit)
    local long=Drag(20*limit+1,20*limit)
    assert(long-warm<(warm-start)/2,
        string.format("a color drag kept its decoded colors: %.0f KB after warm-up, %.0f KB more after as long a drag",warm-start,long-warm))
end

------------------------------------------------------------------ Effects: usable and range tint
do
    E.Update(b1)
    usable[100],noPower[100]=false,true
    E.Usable(b1)
    local tex=b1.icon.tex
    assert(tex.last.SetVertexColor==.5 and b1.usableCode==2)
    local calls=Calls(tex,"SetVertexColor")
    E.Usable(b1)
    assert(Calls(tex,"SetVertexColor")==calls,"tint memoized")
    usable[100],noPower[100]=nil,nil
    E.Usable(b1)
    assert(tex.last.SetVertexColor==1 and b1.usableCode==1)
    assert(b1.rangeSpell==100)
    E.Range(b1,false)
    assert(math.abs(tex.last.SetVertexColor-ess.rangeR)<1e-9 and b1.outOfRange)
    calls=Calls(tex,"SetVertexColor")
    E.Range(b1,false)
    assert(Calls(tex,"SetVertexColor")==calls)
    E.Range(b1,nil)
    assert(tex.last.SetVertexColor==1 and not b1.outOfRange)
    E.Range(b1,Secret("boolean"))
    assert(not b1.outOfRange,"a secret range answer never tints")
end
-- Range references: one enable per spell, one disable after the last holder.
do
    local function Count(spell,on)
        local count=0
        for _,call in ipairs(rangeLog) do if call[1]==spell and call[2]==on then count=count+1 end end
        return count
    end
    -- Binding already took one reference per ranged entry: b1 (100), b3 and s300 (300).
    assert(b1.rangeSpell==100 and b3.rangeSpell==300 and s300.rangeSpell==300 and C.Diagnostics.RangeReferences()==3)
    assert(Count(300,true)==1 and Count(100,true)==1,"a shared spell is enabled once")
    E.Update(b3);E.Update(s300)
    assert(C.Diagnostics.RangeReferences()==3 and Count(300,true)==1,"updates keep their single reference")
    local pooled=b3.icon
    C.plans.ess.entries={b1,b2,b4,e13}
    I.Sync("ess")
    assert(not b3.icon and not b3.rangeSpell and C.Diagnostics.RangeReferences()==2 and not pooled.shown)
    assert(Count(300,false)==0,"range must stay enabled while another icon holds it")
    C.plans.uti.entries={b6}
    I.Sync("uti")
    assert(Count(300,false)==1 and C.Diagnostics.RangeReferences()==1,"the last holder disables once")
    C.plans.ess.entries={b1,b2,b3,b4,e13}
    I.Sync("ess")
    assert(b3.icon==pooled and pooled.shown and b3.rangeSpell==300 and Count(300,true)==2,"pooled icon reused")
end

do
    local range, tint, generation = ess.range, ess.usable, ess.behaviorGen
    ess.range, ess.usable, ess.behaviorGen = false, false, generation + 1
    E.Update(b1)
    usable[100], inRange[100] = false, false
    E.Usable(b1)
    E.Range(b1, false)
    assert(not b1.rangeSpell and not b1.outOfRange and b1.icon.tex.last.SetVertexColor == 1,
        "with both tints off, unusable/out-of-range spell updates must leave icon brightness alone")
    usable[100], inRange[100] = nil, nil
    ess.range, ess.usable, ess.behaviorGen = range, tint, generation
    E.Update(b1)
end

------------------------------------------------------------------ Effects: glows
do
    IndexIconEntries()
    local icon=b1.icon
    overlayed[100]=true;E.Proc(b1,true)
    local glow=icon.glow
    assert(glow and glow.shown and glow.flipAnim.playing and Calls(glow.flipAnim,"Play")==1)
    assert(glow.flip.last.SetAtlas=="UI-HUD-ActionBar-Proc-Loop-Flipbook" and glow.flip.w==40*1.4 and glow.flip.h==36*1.4)
    E.Proc(b1,true)
    assert(Calls(glow.flipAnim,"Play")==1,"no restart without an edge")
    ess.readyGlow=true;ess.behaviorGen=2
    C.state.inCombat=false
    E.Update(b1)
    assert(not icon.gReady,"ready glow waits for combat")
    C.state.inCombat=true
    E.CombatChanged()
    assert(icon.gReady and Calls(glow.flipAnim,"Play")==1,"a second reason shares the running glow")
    overlayed[100]=nil;E.Proc(b1,false)
    assert(Calls(glow.flipAnim,"Stop")==0 and glow.shown,"ready keeps the glow")
    C.state.inCombat=false
    E.CombatChanged()
    assert(Calls(glow.flipAnim,"Stop")==1 and not glow.shown)
    -- Style change while glowing restarts once with the new look.
    C.state.inCombat=true
    E.CombatChanged()
    ess.glowStyle=3;ess.behaviorGen=3
    E.Update(b1)
    assert(glow.pulse.playing and glow.edges[1].shown and not glow.flip.shown)
    -- A pixel-scale change repaints the edge width of a glow shown again.
    local edge=glow.edges[1]
    local height=edge.last.SetHeight
    ess.readyGlow=false;ess.behaviorGen=4
    E.Update(b1)
    C.state.px=.5
    ess.readyGlow=true;ess.behaviorGen=5
    E.Update(b1)
    assert(glow.shown and edge.last.SetHeight==height*.5,"edge glow keeps the old pixel width")
    C.state.px=1
    -- MSUF's icon shape through the real style pass (Icons.StyleIcon: Shape
    -- drops the glow's paint memo and marks it, then Effects.Refit): a running
    -- edge glow repaints as rings of the shape, a hidden glow takes the shape
    -- there too, so showing it paints nothing; the glow events stay plain.
    local bridge=NS.HostBridge
    local arts=0
    NS.HostBridge={IconShapeArt=function(shape) arts=arts+1 if shape~="RECTANGLE" then return "ring:"..shape,"fill:"..shape,shape=="STAR",shape=="STAR" end end,
        ApplyIconShape=function(_,shape) return shape end,PaintIconSkin=function(_,skin) return skin~=nil end}
    local function Reshape(shape)
        ess.shape=shape or "RECTANGLE";ess.styleGen=ess.styleGen+1
        K.Decor(ess)
        I.Decorations(ess.decor~=false)
        I.StyleIcon(icon,ess)
    end
    E.Update(b1)
    ess.showIconBorder = true
    Reshape("CIRCLE")
    assert(icon.shape=="CIRCLE" and glow.shown and glow.rings and glow.rings[1].shown and glow.rings[1].last.SetTexture=="ring:CIRCLE"
        and not glow.edges[1].shown,"a shape change must repaint a running glow with rings")
    assert(icon.rings and icon.rings[1].shown,"a round icon must start with a static outline")
    ess.showIconBorder = false
    Reshape("CIRCLE")
    assert(icon.shape=="CIRCLE" and not icon.rings[1].shown and glow.rings[1].shown,
        "disabling the static outline must preserve the shape and running glow")
    ess.showIconBorder = true
    Reshape("CIRCLE")
    assert(icon.rings[1].shown and glow.rings[1].shown,"the static outline must return independently of the glow")
    -- A relayout (a later row's own size, also in combat) shows the glow again
    -- at the new size; its rings follow the icon texture: nothing is placed and
    -- MSUF is not asked.
    local placed,asked=Calls(glow.rings[1],"SetTexture"),arts
    I.StyleIcon(icon,ess,30,30)
    assert(icon.w==30 and glow.shown and glow.rings[1].shown and Calls(glow.rings[1],"SetTexture")==placed and arts==asked,
        "a relayout must not place the glow's rings again")
    I.StyleIcon(icon,ess)
    -- Another icon of the shaped bar: the decoration makes and paints its glow,
    -- so its first glow (in combat) places nothing and asks MSUF nothing.
    local other=b2.icon
    E.SetGlow(other,"proc",false);E.SetGlow(other,"ready",false);E.SetGlow(other,"aura",false)
    I.StyleIcon(other,ess)
    assert(other.shape=="CIRCLE" and other.glow and other.glow.ringsOn and other.glow.rings[1].last.SetTexture=="ring:CIRCLE",
        "a shaped icon's glow must be made with its decoration")
    local otherPlaced,otherAsked=Calls(other.glow.rings[1],"SetTexture"),arts
    E.SetGlow(other,"proc",true)
    assert(other.glow.shown and Calls(other.glow.rings[1],"SetTexture")==otherPlaced and arts==otherAsked,
        "a shaped icon's first glow in combat must place nothing")
    -- A pixel grid change (OnScale restyles every bar: a new style generation)
    -- places the rings of a running and of a hidden glow again, also when the
    -- icon keeps its size.
    E.SetGlow(other,"proc",false)
    local running,hidden=Calls(glow.rings[1],"SetTexture"),Calls(other.glow.rings[1],"SetTexture")
    C.state.px=.5;ess.styleGen=ess.styleGen+1
    I.StyleIcon(icon,ess);I.StyleIcon(other,ess)
    assert(Calls(glow.rings[1],"SetTexture")>running and Calls(other.glow.rings[1],"SetTexture")>hidden,
        "a pixel grid change must place the glows' rings again")
    C.state.px=1;ess.styleGen=ess.styleGen+1
    I.StyleIcon(icon,ess);I.StyleIcon(other,ess)
    -- A glow setting edited out of combat (the settings reader marks behavior
    -- and restyle: no new style generation) with the glow hidden, then its
    -- first glow in combat: the rings are placed then, as main places its
    -- edges then, from the art read out of combat into the textures the
    -- decoration made: MSUF is not asked and nothing is made.
    local style0=ess.glowStyle
    ess.glowStyle=1;ess.styleGen=ess.styleGen+1
    I.StyleIcon(other,ess)
    local made,unasked=#other.glow.rings,arts
    ess.glowStyle=4;ess.behaviorGen=ess.behaviorGen+1
    E.Update(b2)
    E.SetGlow(other,"proc",true)
    assert(made>=2 and other.glow.shown and other.glow.rings[1].shown and #other.glow.rings==made and arts==unasked,
        "a shaped glow's first show after a glow setting edit must make nothing and ask MSUF nothing")
    E.SetGlow(other,"proc",false)
    ess.glowStyle=style0;ess.behaviorGen=ess.behaviorGen+1;ess.styleGen=ess.styleGen+1
    I.StyleIcon(other,ess)
    -- A fresh icon of a skinned, shaped bar decorated while the alert style is
    -- chosen (no ring drawn: the skin draws the border, the alert keeps its
    -- art), with a new bridge (no ring art read yet); then its style set to
    -- Border the way the settings reader does and its first proc in combat:
    -- the decoration read the art and made the rings, so the proc asks MSUF
    -- nothing and makes nothing.
    do
        local shapeBridge,asks,made,masked=NS.HostBridge,0,0,{}
        NS.HostBridge={IconShapeArt=function(shape) asks=asks+1 return "ring:"..shape,"fill:"..shape,false,false end,
            ApplyIconShape=function(owner,shape,_,_,...) masked[owner]={...} return shape end,
            PaintIconSkin=function(_,skin) return skin~=nil end}
        -- An icon first pressed while square (Suite main's Press makes its
        -- flash) and shaped later: the shape's mask takes that flash too.
        local early=I.CreateStandalone(CreateFrame("Frame",nil,nil))
        E.Press({icon=early,slot=b1.slot})
        local flash=assert(early.pressPulse,"a square icon's first press makes its flash")
        local create=S.CreateTexture
        S.CreateTexture=function(...) made=made+1 return create(...) end
        local saved={ess.skin,ess.shape,ess.glowStyle}
        ess.skin,ess.shape,ess.glowStyle={signature="K:RENDER"},"HEXAGON",1
        ess.styleGen=ess.styleGen+1
        K.Decor(ess);I.Decorations(true)
        local fresh=I.CreateStandalone(CreateFrame("Frame",nil,nil))
        fresh.entry=b2
        I.StyleIcon(fresh,ess)
        assert(fresh.shape=="HEXAGON" and fresh.skinned and fresh.glow and not fresh.glow.ringsOn,"the alert keeps its art under a skin")
        -- Its press flash and charge swipe were made by the decoration, so a first
        -- press in combat makes and shapes nothing.
        assert(fresh.pressPulse and fresh.chargeCd and fresh.chargeSet==false
            and masked[fresh][2]==fresh.pressPulse:GetParent()
            and not fresh.pressPulse:GetParent().shown,
            "a shaped icon's decoration makes its press flash hidden and charge swipe, under the mask")
        I.StyleIcon(early,ess)
        assert(early.pressPulse==flash and masked[early] and masked[early][2]==flash:GetParent(),
            "the flash a square first press made must take the icon's later shape")
        E.ResetIcon(early)
        local asked,textures=asks,made
        ess.glowStyle=4;ess.behaviorGen=ess.behaviorGen+1
        E.SetGlow(fresh,"proc",true)
        assert(fresh.glow.shown and fresh.glow.ringsOn and fresh.glow.rings[1].shown and asks==asked and made==textures,
            "a skinned shaped glow's first Border show in combat must ask MSUF nothing and make nothing")
        E.SetGlow(fresh,"proc",false)
        S.CreateTexture,NS.HostBridge=create,shapeBridge
        ess.skin,ess.shape,ess.glowStyle=saved[1],saved[2],saved[3]
        ess.behaviorGen,ess.styleGen=ess.behaviorGen+1,ess.styleGen+1
        K.Decor(ess);I.Decorations(true)
    end
    ess.readyGlow=false;ess.behaviorGen=7
    E.Update(b1)
    assert(not glow.shown)
    Reshape("DIAMOND")
    assert(glow.rings[1].last.SetTexture=="ring:DIAMOND","a hidden glow takes a new shape in the style pass")
    local rings=Calls(glow.rings[1],"SetTexture")
    ess.readyGlow=true;ess.behaviorGen=8
    E.Update(b1)
    assert(glow.shown and Calls(glow.rings[1],"SetTexture")==rings,"showing a glow repainted its shape")
    -- No bar decorates any more: the settings read clears every decorated
    -- icon at once (a pooled one too), without waiting for its next style.
    ess.shape="RECTANGLE";K.Decor(ess)
    I.Decorations(false)
    assert(not icon.shape and not icon.decorated and glow.edges[1].shown and not glow.rings[1].shown,"square again: edges, no rings")
    -- The last shaped icon cleared (the paint is the plain one then): the
    -- decoration's glow refresh hides its rings itself.
    Reshape("CIRCLE")
    assert(glow.shown and glow.rings[1].shown,"a running glow with rings again")
    ess.shape="RECTANGLE";K.Decor(ess)
    I.Decorations(false)
    assert(not glow.rings[1].shown and glow.edges[1].shown,"clearing the last shaped icon must hide its glow's rings")
    -- A relayout after the shape is gone runs the plain paint: the hidden rings
    -- are left alone.
    local touched=Calls(glow.rings[1],"SetShown")+Calls(glow.rings[1],"Hide")+Calls(glow.rings[1],"SetTexture")
    I.StyleIcon(icon,ess,30,30)
    assert(glow.shown and Calls(glow.rings[1],"SetShown")+Calls(glow.rings[1],"Hide")+Calls(glow.rings[1],"SetTexture")==touched,
        "a relayout after the shape is gone must not touch its rings")
    I.StyleIcon(icon,ess)
    -- Removing the shape parks what only the shape made: a non-charge icon's
    -- charge swipe and a glow it never showed, so a relayout sets no level on
    -- them and no glow path or combat edge visits them, as on Suite main; a new
    -- shape takes them back. A charge spell keeps its swipe (main makes it). A
    -- glow the icon did show stays, its plain paint memo painted in the style
    -- pass, so its next show (in combat) is a memo hit.
    do
        local bare,charged=I.CreateStandalone(CreateFrame("Frame",nil,nil)),I.CreateStandalone(CreateFrame("Frame",nil,nil))
        bare.entry,charged.entry=b1,b2
        Reshape("CIRCLE")
        I.StyleIcon(bare,ess);I.StyleIcon(charged,ess)
        local swipe,fx,gate,flash=bare.chargeCd,bare.glow,bare.effectGate,bare.pressPulse
        assert(swipe and fx and gate and flash and charged.chargeCd,"a shaped icon's decoration makes its charge swipe, glow and flash")
        E.Press({icon=charged,slot=b2.slot})
        local played=charged.pressPulse
        Reshape(nil)
        assert(not bare.shape and bare.chargeCd==nil and bare.glow==nil and bare.effectGate==nil and not fx.shown
            and bare.pressPulse==nil,"removing the shape must park the swipe, glow and flash only the shape made")
        assert(charged.pressPulse==played,"a flash a press played stays")
        E.ResetIcon(charged)
        local stops=Calls(flash,"Stop")
        E.ResetIcon(bare)
        assert(Calls(flash,"Stop")==stops,"the recycle path must not stop a parked flash")
        assert(charged.chargeCd,"a charge spell's icon keeps its charge swipe")
        local levels=Calls(swipe,"SetFrameLevel")+Calls(fx,"SetFrameLevel")
        I.StyleIcon(bare,ess,30,30)
        assert(Calls(swipe,"SetFrameLevel")+Calls(fx,"SetFrameLevel")==levels,"a relayout must not set levels on parked frames")
        Reshape("CIRCLE")
        I.StyleIcon(bare,ess)
        assert(bare.shape=="CIRCLE" and bare.chargeCd==swipe and bare.glow==fx and bare.effectGate==gate and fx.parent==gate
            and bare.pressPulse==flash,"a new shape must take the parked swipe, glow and flash back")
        local style1=ess.glowStyle
        ess.glowStyle=4;ess.behaviorGen=ess.behaviorGen+1
        E.SetGlow(bare,"proc",true);E.SetGlow(bare,"proc",false)
        Reshape(nil)
        assert(bare.glow==fx and fx.pStyle~=nil,"a glow the icon showed stays, its plain memo painted")
        local edge=fx.edges[1]
        local placed=Calls(edge,"SetPoint")+Calls(edge,"SetHeight")+Calls(edge,"SetWidth")
        C.state.inCombat=true
        E.SetGlow(bare,"proc",true)
        assert(fx.shown and Calls(edge,"SetPoint")+Calls(edge,"SetHeight")+Calls(edge,"SetWidth")==placed,
            "a shown glow's next show after the shape went must be a plain memo hit")
        E.SetGlow(bare,"proc",false)
        C.state.inCombat=false
        ess.glowStyle=style1;ess.behaviorGen=ess.behaviorGen+1
    end
    -- The lost shape alone: a shaped icon under the alert glow style (its glow
    -- places no rings) that never showed its glow. Taking the last shape off
    -- parks that glow too, as it parks one with rings.
    do
        local style2=ess.glowStyle
        ess.glowStyle=1
        local alert=I.CreateStandalone(CreateFrame("Frame",nil,nil))
        alert.entry=b1
        Reshape("CIRCLE")
        I.StyleIcon(alert,ess)
        local fx=alert.glow
        assert(alert.shape=="CIRCLE" and fx and not fx.ringsOn and not fx.shown,
            "a shaped icon's alert-style glow: made by the decoration, no rings, never shown")
        Reshape(nil)
        assert(not alert.shape and alert.glow==nil and alert.parkedGlow==fx and not fx.shown,
            "removing the last shape must park a never-shown glow without rings too")
        ess.glowStyle=style2
    end
    NS.HostBridge=bridge
    -- No bar draws a skin or shape and no icon still shows one: the icon style
    -- is the plain one again (Suite main's StyleIcon, also for relayouts).
    local handle=assert(io.open(root.."/MSUF_Suite_CooldownManager/Icons.lua","rb"))
    local plainLine,n=0,0
    for line in handle:read("*a"):gsub("\r\n","\n"):gmatch("([^\n]*)\n") do
        n=n+1
        if line:find("^local function StylePlain%(") then plainLine=n end
    end
    handle:close()
    assert(plainLine>0 and debug.getinfo(I.StyleIcon,"S").linedefined==plainLine,"without skins or shapes the icon style must be the plain one")
    ess.glowStyle=1;ess.readyGlow=false;ess.behaviorGen=6
    E.Update(b1)
    assert(not glow.shown and not glow.pulse.playing and not glow.flipAnim.playing)
    C.state.inCombat=false
    -- Per-spell tint desaturates the atlas before coloring.
    b1.ov={glowColor="00ff00"}
    overlayed[100]=true;E.Proc(b1,true)
    assert(glow.flip.last.SetDesaturated==true and glow.flip.last.SetVertexColor==0)
    overlayed[100]=nil;E.Proc(b1,false)
    b1.ov=C.EMPTY
    -- Same look again: shown and played, not repainted; hiding stops only
    -- the animation that runs.
    overlayed[100]=true;E.Proc(b1,true)
    local atlas,size,tint,plays=Calls(glow.flip,"SetAtlas"),Calls(glow.flip,"SetSize"),Calls(glow.flip,"SetVertexColor"),Calls(glow.flipAnim,"Play")
    local pulses=Calls(glow.pulse,"Stop")
    overlayed[100]=nil;E.Proc(b1,false)
    assert(Calls(glow.pulse,"Stop")==pulses,"hiding an atlas glow stopped the idle pulse")
    overlayed[100]=true;E.Proc(b1,true)
    assert(glow.shown and glow.flip.shown and Calls(glow.flipAnim,"Play")==plays+1)
    assert(Calls(glow.flip,"SetAtlas")==atlas and Calls(glow.flip,"SetSize")==size and Calls(glow.flip,"SetVertexColor")==tint,
        "a glow shown again with the same look was repainted")
    local quiet=writes
    E.Update(b1);E.Proc(b1,true)
    assert(writes==quiet,"an unchanged effect update wrote "..(writes-quiet))
    overlayed[100]=nil;E.Proc(b1,false)
end
-- Assisted combat: ants only on the suggestion, painted on change only.
do
    C.state.inCombat=true
    b1.ov={readyGlow=true,readyResources=true}
    b1.cooling=false
    noPower[100]=true
    E.Update(b1)
    assert(not b1.icon.gReady,"insufficient resources allowed a ready glow")
    -- Resource glow is independent of tint and of the range optimization.
    ess.usable=false
    b1.outOfRange=true
    noPower[100]=false
    E.Usable(b1)
    assert(b1.icon.gReady,"resource recovery did not refresh the out-of-range ready glow")
    noPower[100]=true
    E.Usable(b1)
    assert(not b1.icon.gReady,"resource loss left a ready glow running")
    b1.outOfRange=nil
    ess.usable=true
    b1.ov=C.EMPTY
    E.Update(b1)
    b2.ov={fullChargeGlow=true,chargeSwipe=true,chargeEdge=false}
    I.Apply(b2)
    assert(b2.icon.chargeCd.last.SetDrawSwipe==true and b2.icon.chargeCd.last.SetDrawEdge==false,
        "recharge decoration did not honor independent choices")
    charges[200]={maxCharges=2,isActive=false,currentCharges=SECRET_NUM}
    info[200]={isActive=false}
    -- The choice change arrives as a behavior refresh (state, then effects).
    T.Refresh(b2,"full")
    E.Update(b2)
    assert(b2.fullyCharged and b2.icon.gReady,"public full-charge state did not drive its distinct glow")
    -- From here the events alone drive the glow (no E.Update): a charge
    -- spell with one charge left is not cooling, so neither spending one
    -- from full nor the last one coming back is a cooling edge.
    charges[200].isActive=true
    T.Refresh(b2,"cooldown")
    assert(b2.cooling==false and not b2.fullyCharged and not b2.icon.gReady,
        "spending a charge from full left the all-charges glow on")
    charges[200].isActive=false
    b2.icon.chargeCd.scripts.OnCooldownDone(b2.icon.chargeCd)
    assert(b2.cooling==false and b2.fullyCharged and b2.icon.gReady,
        "the last charge coming back while not cooling did not light the all-charges glow")
    charges[200].isActive=SECRET_BOOL
    T.Refresh(b2,"charges")
    assert(not b2.fullyCharged and not b2.icon.gReady,"unknown charge state was treated as full")
    charges[200].isActive=false
    T.Refresh(b2,"recharge")
    assert(b2.fullyCharged and b2.icon.gReady,"SPELL_UPDATE_CHARGES did not bring the all-charges glow back")
    b2.ov=C.EMPTY
    E.Update(b2)
    C.state.inCombat=false
end
do
    IndexIconEntries()
    ess.assist=true
    E.Assist(100)
    local ants=b1.icon.ants
    assert(ants and ants.shown and Calls(ants.anim,"Play")==1 and b1.assistOn and not b2.assistOn)
    assert(math.abs(ants.tex.w*65/101-40)<1e-6 and math.abs(ants.tex.h*65/101-36)<1e-6,"the ants' line runs on the icon's edge")
    local before=writes
    E.Assist(100)
    assert(writes==before,"same suggestion paints nothing")
    local late=Entry("s100","ess",{spell=100,base=100,texture=1001,charges=false})
    table.insert(C.plans.ess.entries,late)
    I.Sync("ess")
    assert(late.assistOn and late.icon.ants and late.icon.ants.shown,"an entry bound later matches the current suggestion")
    table.remove(C.plans.ess.entries)
    I.Sync("ess")
    assert(not late.icon)
    E.Assist(nil)
    assert(not ants.shown and Calls(ants.anim,"Stop")==1 and not b1.assistOn)
    local sized=Calls(ants.tex,"SetSize")
    E.Assist(100)
    assert(ants.shown and Calls(ants.tex,"SetSize")==sized,"ants shown again keep their size")
    E.Assist(nil)
    ess.assist=false
end

do
    E.SetGlow(b1.icon,"active",true)
    C.state.allGlowsCombat=true
    C.state.inCombat=false
    E.CombatChanged(true)
    assert(not b1.icon.effectGate.shown,"out-of-combat effects were not gated")
    C.state.inCombat=true
    E.CombatChanged(true)
    assert(b1.icon.effectGate.shown,"combat did not restore effect visibility")
    C.state.allGlowsCombat=false
    C.state.inCombat=false
    E.CombatChanged() -- a settings change: the full pass (Flush EffectsUnit)
    assert(b1.icon.effectGate.shown,"disabling combat-only did not restore effects")
    -- A closed gate runs no loop: outside a fight with "All glows only in
    -- combat", and on a bar of which nothing shows. A glow lit meanwhile waits.
    local icon=b1.icon
    ess.glowStyle,ess.behaviorGen=1,ess.behaviorGen+1
    E.SetGlow(icon,"active",true)
    E.Ants(icon,true)
    local loop,ants=icon.glow.anim,icon.ants.anim
    local function Loops(on,why)
        assert(icon.effectGate.shown==on and (loop.playing==true)==on and (ants.playing==true)==on,why)
    end
    Loops(true,"an open gate plays the glow and the ants")
    C.bars.ess.hidden=true
    I.SetBarMouse("ess",false)
    Loops(false,"a hidden bar kept its loops running")
    local quiet=writes
    I.SetBarMouse("ess",false)
    assert(writes==quiet,"an unchanged gate writes nothing")
    E.SetGlow(icon,"active",false);E.SetGlow(icon,"active",true)
    E.Ants(icon,false);E.Ants(icon,true)
    assert(icon.glow.shown and icon.ants.shown,"lit behind the gate")
    Loops(false,"a glow lit on a hidden bar played")
    -- An action button carries the entry, not its icon: another bar's button stays lit.
    local host=CreateFrame("Frame",nil,UIParent)
    host.entry,host.w,host.h=b1,36,36
    E.SetGlow(host,"ready",true)
    assert(host.effectGate.shown and host.glow.anim.playing,"a hidden bar darkened an action button's glow")
    E.ResetIcon(host)
    C.bars.ess.hidden=nil
    I.SetBarMouse("ess",true)
    Loops(true,"a bar seen again did not resume its loops")
    C.state.allGlowsCombat=true
    E.CombatChanged()
    Loops(false,"loops ran outside combat")
    C.state.inCombat=true
    E.CombatChanged(true)
    Loops(true,"combat did not start the loops")
    -- A dark icon costs a combat edge nothing; its gate is set as it lights.
    E.SetGlow(icon,"active",false);E.Ants(icon,false)
    quiet=writes
    C.state.inCombat=false
    E.CombatChanged(true)
    assert(writes==quiet and icon.effectGate.shown,"a combat edge visited a dark icon's gate")
    E.SetGlow(icon,"active",true)
    assert(not icon.effectGate.shown and not loop.playing,"a glow lit outside combat ignored the gate")
    E.SetGlow(icon,"active",false)
    C.state.inCombat=true
    E.Ants(icon,true)
    assert(icon.effectGate.shown and ants.playing,"ants lit in combat stayed behind the old gate")
    -- A new icon's first effect plays once, behind one gate anchored once.
    for _,first in ipairs({"ants","glow"}) do
        host=CreateFrame("Frame",nil,UIParent)
        host.w,host.h=36,36
        if first=="ants" then E.Ants(host,true) end
        E.SetGlow(host,"ready",true)
        E.Ants(host,true)
        assert(Calls(host.ants.anim,"Play")==1 and Calls(host.glow.anim,"Play")==1 and Calls(host.effectGate,"SetAllPoints")==1,
            first.." first: a first effect played twice or anchored its gate again")
        E.ResetIcon(host)
    end
    -- Without the option a combat edge visits no gate.
    C.state.allGlowsCombat=false
    E.CombatChanged()
    local walk,seen=C.MissingGlowGate,0
    C.MissingGlowGate=function() seen=seen+1 end
    C.state.inCombat=false
    E.CombatChanged(true)
    assert(seen==0,"a plain combat edge walked the glow gates")
    E.CombatChanged()
    assert(seen==1,"a settings change reaches the missing glows")
    C.MissingGlowGate=walk
    E.SetGlow(icon,"active",false)
    E.Ants(icon,false)
    E.Press(b1)
    assert(b1.icon.pressPulse and b1.icon.pressPulse.playing and b1.icon.pressPulse:GetParent().shown,
        "action press did not start native feedback and show its texture")
    b1.icon.pressPulse.scripts.OnFinished(b1.icon.pressPulse)
    assert(not b1.icon.pressPulse:GetParent().shown,"press pulse texture did not hide on OnFinished")
    E.Press(b1)
    assert(b1.icon.pressPulse:GetParent().shown,"second press did not re-show pulse texture")
    E.ResetIcon(b1.icon)
    assert(not b1.icon.pressPulse.playing and not b1.icon.pressPulse:GetParent().shown,
        "recycled icon kept its press animation or visible pulse texture")
end

------------------------------------------------------------------ Icons: text per entry
do
    C.Keybinds={Text=function(spell) return spell==100 and "Q" or "" end}
    C_Spell.GetSpellTexture=function(spell) return spell+1000 end
    C.state.assistIcon=true
    C.state.assistIconKeybind=true
    C.state.assistIconGCD=true
    E.Assist(100)
    local frame=E.RecommendationFrame()
    assert(frame and frame.shown and frame.tex.last.SetTexture==1100 and frame.key.last.SetText=="Q"
        and frame.badge.shown and frame.cd.running,"standalone recommendation did not use native spell/key/GCD")
    C.state.assistIconGCD=false
    E.RecommendationGCD()
    assert(not frame.cd.running,"standalone GCD toggle did not clear swipe")
    E.Assist(nil)
    assert(not frame.shown,"unavailable recommendation remained shown")
    C.state.preview=true
    E.Recommendation()
    assert(frame.shown and frame.tex.last.SetTexture==K.QUESTION_ICON,"Edit Mode did not expose its mover frame")
    C.state.assistIcon=false
    C.state.preview=false
    E.Recommendation()
    assert(not frame.shown,"disabled recommendation icon remained shown")
    -- Its border texture, live and as the menu's sample with a hovered choice (the icon's own, else All bars').
    local bridge,preview,assistant=NS.HostBridge,C.Preview,C.state.assistIconKeybind
    local shown={}
    local function Create(owner) local pieces={owner=owner} for i=1,8 do pieces[i]=owner:CreateTexture() end return pieces end
    local styles={Resolve=function(key) return "art:"..key end,Placement=function() return "outer" end,EdgeSize=function(_,n) return n*8 end,
        Create=function(owner,_,_,texture) local pieces=Create(owner) pieces.texture=texture return pieces end,
        SetTexture=function(pieces,texture) pieces.texture=texture end,
        Apply=function(pieces) shown[pieces.owner]=pieces.texture end,Hide=function(pieces) shown[pieces.owner]=nil end}
    NS.HostBridge=setmetatable({BorderStyles=function() return styles end},{__index=bridge})
    C.Preview={Duration=function() return {SetTimeFromStart=function() end} end}
    local oldSettings = C.Settings
    C.Settings={PreviewFonts=function() return C.state end}
    C.state.assistIcon,C.state.assistIconKeybind,C.state.assistIconBorder=true,false,1
    C.state.assistIconArt=NS.ShapeArt.BorderLook("FRAME",1,"RECTANGLE")
    E.Assist(100)
    assert(shown[frame]=="art:FRAME","the assisted icon must draw its border texture")
    local host=CreateFrame("Frame")
    local sample=E.RecommendationSample(host)
    assert(shown[sample]=="art:FRAME","the sample must show the icon's border texture")
    E.RecommendationSample(host,{assistIconBorderTexture="",globalBorderTexture="GLOW"})
    assert(shown[sample]=="art:GLOW" and shown[frame]=="art:FRAME","a hovered texture of All bars must reach the sample only")
    E.RecommendationSample(host,{assistIconBorderTexture="SOLID",globalBorderTexture="GLOW"})
    assert(not shown[sample],"the icon's own hovered Solid must beat All bars")
    E.RecommendationSample(host)
    assert(shown[sample]=="art:FRAME","the sample kept a hovered choice")
    C.state.assistIconArt,C.state.assistIconBorder,C.state.assistIcon=nil,nil,false
    E.Assist(nil)
    NS.HostBridge,C.Preview,C.state.assistIconKeybind=bridge,preview,assistant
    C.Settings=oldSettings
end
-- Countdown, charges/stacks and Text on top per entry: the spell's choice
-- (timeText, stackText, textTop: 2 yes, 3 no), else the bar's switches
-- (stacks also follow "Show charges"). Memoized: a repeated pass writes
-- nothing. A hidden count is cleared once and never written again (the
-- time layer skips it); countdown on top lifts the swipe, which draws the
-- countdown, above the text frame.
do
    local icon=b1.icon
    local cd,count=icon.cd,icon.count
    local level=icon.level
    assert(icon.lastTime==true and icon.stackOn==true and icon.lastTop==true and cd.level==level+K.LEVEL.countdown
        and icon.over.level==level+K.LEVEL.text,"bar defaults: countdown and stacks shown, stacks on top")
    assert(K.LEVEL.top>K.LEVEL.text and K.LEVEL.text>K.LEVEL.glow,"countdown on top sits above the text frame")
    local function Choose(ov) b1.ov=ov;I.Apply(b1) end
    local hides=Calls(cd,"SetHideCountdownNumbers")
    Choose({timeText=3})
    assert(cd.last.SetHideCountdownNumbers==true and Calls(cd,"SetHideCountdownNumbers")==hides+1,"spell: countdown hidden")
    ess.styleGen=ess.styleGen+1
    I.Style("ess")
    assert(cd.last.SetHideCountdownNumbers==true and Calls(cd,"SetHideCountdownNumbers")==hides+1,
        "a restyle keeps the spell's choice without writing it again")
    ess.cdText=false;ess.styleGen=ess.styleGen+1
    Choose({timeText=2})
    assert(cd.last.SetHideCountdownNumbers==false,"spell: countdown shown on a bar without it")
    Choose(C.EMPTY)
    assert(cd.last.SetHideCountdownNumbers==true,"the bar's switch")
    ess.cdText=true;ess.styleGen=ess.styleGen+1
    Choose(C.EMPTY)
    assert(cd.last.SetHideCountdownNumbers==false)
    -- stacks: hidden once, then never written
    Info(100,true,false)
    Choose({stackText=3})
    assert(icon.stackOn==false and icon.countOff==true and count.last.SetText=="","spell: stacks hidden and cleared")
    local texts,queries=Calls(count,"SetText"),cooldownQueries
    T.Refresh(b1,"cooldown");T.Refresh(b1,"full");T.Refresh(b1,"count")
    assert(Calls(count,"SetText")==texts,"a hidden count is never written")
    ess.stackText=false;ess.styleGen=ess.styleGen+1
    Choose({stackText=2})
    T.Refresh(b1,"cooldown")
    assert(icon.stackOn==true and count.last.SetText==SECRET_COUNT,"spell: stacks shown on a bar without them")
    Choose(C.EMPTY)
    assert(icon.stackOn==false and count.last.SetText=="","the bar's switch")
    ess.stackText=true;ess.styleGen=ess.styleGen+1
    Choose(C.EMPTY)
    -- SPELL_UPDATE_USES ("count"): the count alone, no cooldown query, no swipe
    queries=cooldownQueries
    local quiet,swipes=writes,Calls(cd,"SetCooldownFromDurationObject")
    assert(T.Refresh(b1,"count")==false)
    assert(cooldownQueries==queries and writes==quiet+1 and count.last.SetText==SECRET_COUNT
        and Calls(cd,"SetCooldownFromDurationObject")==swipes,"a use count writes the count only ("..(writes-quiet)..")")
    Info(100,false,false)
    T.Refresh(b1,"full")
    -- Text on top
    Choose({textTop=3})
    assert(icon.lastTop==false and cd.level==level+K.LEVEL.top and cd.level>icon.over.level,"spell: countdown on top")
    local levels=Calls(cd,"SetFrameLevel")
    Choose({textTop=3})
    assert(Calls(cd,"SetFrameLevel")==levels,"the same choice writes no level")
    Choose({textTop=2})
    assert(cd.level==level+K.LEVEL.countdown,"spell: stacks on top")
    ess.textTop=2;ess.styleGen=ess.styleGen+1
    Choose(C.EMPTY)
    assert(cd.level==level+K.LEVEL.top,"bar: countdown on top")
    ess.textTop=1;ess.styleGen=ess.styleGen+1
    Choose(C.EMPTY)
    assert(cd.level==level+K.LEVEL.countdown and (not icon.chargeCd or icon.chargeCd.level==level+K.LEVEL.charge),"back")
end

------------------------------------------------------------------ preview and release
do
    local previous=charges[100]
    b1.charges=true
    charges[100]={maxCharges=2,currentCharges=SECRET_NUM,isActive=true}
    b1.ov={hideAvailableCharges=true}
    Info(100,false,false);T.Refresh(b1,"full")
    assert(b1.icon.last.SetAlpha==0,"available charge did not fade the icon")
    Info(100,true,false);T.Refresh(b1,"cooldown")
    assert(b1.icon.last.SetAlpha==SECRET_NUM,"restricted no-charge cooldown must drive opacity through a native curve sink")
    b1.ov=C.EMPTY;b1.charges=false;charges[100]=previous
    Info(100,false,false);T.Refresh(b1,"full")
    assert(b1.icon.last.SetAlpha==1,"turning off charge visibility did not restore opacity")
end
do
    local icon = b1.icon
    S.ResolveTexture = function(_, fallback) return fallback end
    ess.cooldownDuration, ess.barWidth, ess.barHeight, ess.barName = true, 220, 22, true
    ess.styleGen = ess.styleGen + 1
    I.StyleIcon(icon, ess); I.Apply(b1)
    assert(icon.w == 220 and icon.h == 22 and icon.timerBar.shown and icon.durationBar)
    assert(icon.timerBar.name.last.SetText == (b1.name or "") and icon.cd.last.SetDrawSwipe == false)
    local duration = NextDuration()
    C.TrackingBars.Duration(icon, duration)
    assert(icon.timerBar.last.SetTimerDuration == duration, "timer bars take native secret duration objects directly")
    C.TrackingBars.Duration(icon, nil)
    assert(not icon.timerBar.last.SetTimerDuration:IsActive(), "ready state replaces the running native timer")
    local shape, segmented = NS.ShapeArt.ShapeBar
    NS.ShapeArt.ShapeBar = function(owner, material, fill, count, recharge)
        if owner == icon.timerBar.countFill then
            assert(count == owner:GetStatusBarTexture() and recharge == icon.timerBar.recharge:GetStatusBarTexture())
            segmented = material
        end
    end
    ess.barMaterial = "SLANTED"
    ess.barChargeSegments=true;ess.styleGen=ess.styleGen+1;I.StyleIcon(icon,ess)
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=SECRET_NUM,isActive=true},duration)
    local bar=icon.timerBar
    assert(segmented == ess.barMaterial, "charge segments did not receive their track shape")
    ess.barMaterial = nil
    I.StyleIcon(icon,ess)
    assert(segmented == nil, "charge segments retained masks on a square bar")
    NS.ShapeArt.ShapeBar = shape
    -- Live timing already verified the limit and active recharge. The bar still
    -- owns the secret count and must never compare it or retain it as plain.
    local checked=setmetatable({currentCharges=SECRET_NUM}, {__index=function(_, key)
        error("already validated charge field read twice: " .. key)
    end})
    C.TrackingBars.Charges(icon,checked,duration,3)
    assert(bar.lastValue==nil and bar.recharge.shown, "verified recharge lost its running segment")
    C.TrackingBars.Charges(icon,checked,nil,3)
    assert(not bar.recharge.shown, "finished recharge left a running timer")
    C.TrackingBars.Charges(icon,checked,duration,3)
    assert(bar.segmentMode and bar.countFill.last.SetValue==SECRET_NUM and bar.recharge.last.SetTimerDuration==duration,
        "charge counts and recharge durations must reach separate native sinks without a Lua comparison")
    assert(#bar.separators==2 and bar.recharge.last.SetStatusBarColor==bar.r*.5)
    -- The bar, its charge segments, the countdown, then the name and stacks.
    local level=icon.level
    assert(bar.level==level and bar.countFill.level==level+K.LEVEL.fill and bar.recharge.level==bar.countFill.level
        and icon.cd.level>bar.countFill.level and icon.over.level>icon.cd.level and bar.name.parent==icon.over,
        "a timer bar's charge segments must sit under its countdown")
    local geometry=Calls(bar.recharge,"SetPoint")
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=SECRET_NUM,isActive=true},duration)
    assert(Calls(bar.recharge,"SetPoint")==geometry,"unchanged charge geometry was rebuilt on a cooldown event")
    -- A new width, a matched width and a turned bar move the segments with
    -- the style pass: no time event, no count and no timer written again.
    local setPoint=Widget.SetPoint
    Record("SetPoint",function(self,a,b,c,d,e) self.pt={a,b,c,d,e} end)
    local function Resized(message)
        local count,timer=Calls(bar.countFill,"SetValue"),Calls(bar.recharge,"SetTimerDuration")
        ess.styleGen=ess.styleGen+1
        I.StyleIcon(icon,ess)
        local tall=ess.fillAxis==4
        for n=1,2 do
            local x,y=K.Snap(bar.innerWidth*n/3),-K.Snap(bar.innerHeight*n/3)
            local mark=bar.separators[n]
            assert(mark.shown and mark.pt and mark.pt[4]==(tall and 0 or x) and mark.pt[5]==(tall and y or 0),
                message..": divider "..n.." kept its old place")
        end
        assert(bar.recharge.w==(tall and bar.innerWidth or bar.innerWidth/3) and bar.recharge.h==(tall and bar.innerHeight/3
            or bar.innerHeight) and bar.recharge.shown and bar.segmentMode,message..": recharge")
        assert(Calls(bar.countFill,"SetValue")==count and Calls(bar.recharge,"SetTimerDuration")==timer
            and bar:GetStatusBarTexture().last.SetAlpha==0,message..": the running segments started again")
    end
    ess.barWidth=310
    Resized("wider")
    assert(bar.innerWidth==310-24-2*icon.border,"the bar kept its old width")
    ess.barW=160
    Resized("matched width")
    ess.barW,ess.fillAxis,ess.barHeight=nil,4,30
    Resized("vertical")
    ess.fillAxis,ess.barWidth,ess.barHeight=nil,220,22
    Resized("back")
    -- A readable count keeps its fast path across a resize; full charges stay without a recharge.
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=3,isActive=false},nil)
    local values=Calls(bar.countFill,"SetValue")
    ess.barWidth,ess.styleGen=250,ess.styleGen+1
    I.StyleIcon(icon,ess)
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=3,isActive=false},nil)
    assert(Calls(bar.countFill,"SetValue")==values and not bar.recharge.shown and bar.separators[2].pt[4]==K.Snap(bar.innerWidth*2/3),
        "full charges: a resize wrote the count again or left the dividers")
    ess.barWidth,ess.styleGen,Widget.SetPoint=220,ess.styleGen+1,setPoint
    I.StyleIcon(icon,ess)
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=SECRET_NUM,isActive=false},nil)
    assert(not bar.recharge.shown and bar.separators[1].shown,"full charges lost separators")
    C.TrackingBars.Charges(icon,nil,nil)
    assert(not bar.segmentMode and not bar.countFill.shown and bar:GetStatusBarTexture().last.SetAlpha==1)
    -- The class color unreadable: the bar's own color, segments shaded from
    -- it; the texture is resolved once per style pass.
    local classRGB,resolve,resolved=S.ClassRGB,S.ResolveTexture,0
    S.ClassRGB=function() end
    S.ResolveTexture=function(value,fallback) resolved=resolved+1;return resolve(value,fallback) end
    ess.barClass,ess.barR,ess.barG,ess.barB=true,.25,.5,.75
    ess.styleGen=ess.styleGen+1
    I.StyleIcon(icon,ess)
    assert(resolved==1 and bar.r==.25 and bar.g==.5 and bar.b==.75,"no class color: the bar's own color is stored")
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=SECRET_NUM,isActive=true},duration)
    assert(bar.recharge.last.SetStatusBarColor==.125,"segments shade the stored color")
    NS.Client.requiresQuantityTag=true
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=SECRET_NUM,isActive=true},duration)
    assert(not bar.segmentMode and bar.last.SetTimerDuration==duration,
        "an unreadable PTR charge count should retain the duration bar")
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=2,isActive=true},duration)
    assert(bar.segmentMode and bar.countFill.last.SetValue==2,"readable charges must restore the segments")
    assert(bar.separators[1].shown and bar.separators[2].shown,"readable charges must restore the dividers")
    NS.Client.requiresQuantityTag=nil
    -- A reused bar still probes an unknown spell, clears the recharge on a
    -- definite false and restores the same number of segments on rebinding.
    local previous=charges[100]
    b1.charges,charges[100]=nil,{maxCharges=3,currentCharges=2,isActive=true}
    T.Refresh(b1,"full")
    assert(icon.chargeSet and bar.recharge.shown and bar.segmentMode,"unknown charge capability was skipped")
    b1.charges=false
    T.Refresh(b1,"full")
    assert(not icon.chargeSet and not icon.chargeCd.running and not bar.segmentMode and not bar.recharge.shown)
    b1.charges,charges[100].isActive,charges[100].currentCharges=true,false,3
    T.Refresh(b1,"full")
    assert(b1.fullyCharged and bar.segmentMode and bar.separators[1].shown and bar.separators[2].shown)
    b1.charges,charges[100]=false,previous
    T.Refresh(b1,"full")
    assert(not b1.fullyCharged and not bar.segmentMode and not bar.countFill.shown)
    -- Return a segmented spell to the pool, then bind an item without charges.
    C.TrackingBars.Charges(icon,{maxCharges=3,currentCharges=2,isActive=true},duration)
    assert(bar.segmentMode and bar.recharge.shown)
    local list=C.plans.ess.entries
    assert(table.remove(list,1)==b1)
    I.Sync("ess")
    local potion=Entry("i9601","ess",{itemID=9601,texture=9601})
    itemCd[9601]={now,30,true}
    table.insert(list,1,potion)
    I.Sync("ess")
    assert(potion.icon==icon and not bar.segmentMode and not bar.recharge.shown and not bar.countFill.shown
        and bar.last.SetTimerDuration==icon.itemDur,"an item inherited charge segments instead of its own timer")
    table.remove(list,1)
    I.Sync("ess")
    itemCd[9601],C.entries.i9601=nil,nil
    table.insert(list,1,b1)
    I.Sync("ess")
    assert(b1.icon==icon)
    S.ClassRGB,S.ResolveTexture=classRGB,resolve
    ess.barClass=false;ess.styleGen=ess.styleGen+1
    I.StyleIcon(icon,ess)
    ess.cooldownDuration = false; ess.styleGen = ess.styleGen + 1
    I.StyleIcon(icon, ess); I.Apply(b1)
    assert(not icon.timerBar.shown and not icon.timerBar.name.shown and icon.tex.shown)
    assert(icon.cd:GetCountdownFontString().last.SetPoint == "CENTER", "switching back restores native centered countdown")
end
do
    local parent=CreateFrame("Frame",nil,nil)
    local icon=I.CreateStandalone(parent)
    I.StyleIcon(icon,uti)
    assert(icon.w==32 and icon.h==29 and icon.parent==parent and C.Diagnostics.IconCount("ess")==5)
    assert(icon.template==nil and icon.GetIsPingable==nil,"options preview is not a ping target")
    local placeholder=Entry("p1","ess",{texture=134400})
    table.insert(C.plans.ess.entries,placeholder)
    I.Sync("ess")
    assert(placeholder.icon and T.Refresh(placeholder,"full")==false and not placeholder.rangeSpell)
    assert(placeholder.icon.ping==false and placeholder.icon.attributes["ping-receiver"]==false,"placeholder cannot be pinged")
    -- A bar that stops being a cooldown bar releases its icons.
    C.plans.uti.kind=2
    I.Sync("uti")
    assert(C.Diagnostics.IconCount("uti")==0 and not b6.icon)
    C.plans.uti.kind=1
    I.Sync("uti")
    assert(b6.icon and b6.icon.shown)
    IndexIconEntries()
    overlayed[100]=true
    E.Proc(b1,true)
    ess.assist=true
    E.Assist(100)
    E.ReleaseAll()
    assert(C.Diagnostics.RangeReferences()==0 and not b1.icon.glow.shown and not b1.icon.gProc and not b1.icon.ants.shown and not b1.assistOn)
    E.Assist(100)
    assert(b1.icon.ants.shown,"assist paints again after a release")
    ess.assist=false
    I.ReleaseAll()
    assert(C.Diagnostics.IconCount("ess")==0 and C.Diagnostics.IconCount("uti")==0 and not b1.icon and not b2.icon)
    for _,widget in ipairs(all) do
        if widget.kind=="AnimationGroup" and widget.playing then
            assert(false,"an animation kept running after release")
        end
    end
end
-- Shared constants (Const.lua): one countdown formatter per (threshold,
-- color) for the swipes and the aura buttons' duration text, automatic
-- text sizes with their floors, and the glow spec behind every glow.
do
    local formatter=I.Formatter(4.2,1,.5,0)
    assert(formatter and formatter==K.CountdownFormatter(4.2,1,.5,0) and formatter~=I.Formatter(4,1,.5,0),
        "the swipes and the aura buttons share one countdown formatter per threshold and color")
    assert(I.Formatter(0,1,1,1)==nil and K.CountdownFormatter(0)~=formatter,"no threshold: Blizzard's own countdown")
    local font=K.FONT
    assert(K.TextSize(0,font.countdown,36)==13 and K.TextSize(nil,font.countdown,20)==10 and K.TextSize(14,font.countdown,36)==14,
        "automatic countdown size")
    assert(K.TextSize(0,font.barText,12)==9 and K.TextSize(0,font.keybind,20)==8,"one floor for bar text and for keybinds")
    assert(K.SWIPE_ALPHA==70 and K.BAR_BG_ALPHA==55 and K.BAR_RGB[1]==.91,"shared fallbacks")
    assert(select("#",K.GlowSpec({},2,false))==1 and K.GlowSpec({},2,false)==2 and K.GlowSpec({glowStyle=9},2)==1,
        "glow style: per-spell, else the bar's, else the first")
    local style,r,g,b=K.GlowSpec({},3,true,nil,.5,nil)
    assert(style==3 and r==1 and g==.5 and b==1,"a tinted bar without a color part")
    style,r=K.GlowSpec({glowStyle=4,glowColor="ff0000"},1,true,0,0,0)
    assert(style==4 and r==1,"a per-spell color wins over the bar's tint")
end
-- Skinning's "Readable values and status symbols" never applies to the cooldown manager:
-- no +/-/!/? badges, no +2 font bump, and RefreshReadableValues skips cooldownManager.
do
    local savedSkin = MapkoSkin
    local savedStarted, savedStates, savedApply = S.started, S.states, S.Apply
    local applied = {}
    MapkoSkin = { addonName = "MSUF_Suite_Skin", DB = { theme = { readableValues = true } } }
    S.started, S.states = true, { bags = { active = true }, characterPanel = { active = true }, cooldownManager = { active = true } }
    S.Apply = function(id) applied[id] = true end
    assert(S.ReadableValues() == true, "skin readableValues test fixture did not enable")
    S.RefreshReadableValues()
    assert(applied.bags and applied.characterPanel and not applied.cooldownManager,
        "RefreshReadableValues still targeted cooldownManager")
    assert(T.SetReadability == nil and I.UpdateReadiness == nil and I.PaintReadiness == nil,
        "cooldown manager kept readiness badge hooks")
    C.state.readableValues = true
    ess.stackText = true
    ess.styleGen = ess.styleGen + 1
    I.Sync("ess")
    Info(100, false, false)
    T.Refresh(b1, "full")
    local icon = b1.icon
    assert(icon.readinessText == nil and icon.readinessValue == nil, "cooldown icon painted a readiness badge")
    local h = icon.h
    assert(icon.cd:GetCountdownFontString().size == K.TextSize(ess.cdSize, K.FONT.countdown, h),
        "cooldown countdown text gained a readableValues size bump")
    assert(icon.count.size == K.TextSize(ess.stackSize, K.FONT.stacks, h),
        "cooldown stack text gained a readableValues size bump")
    assert(b2.icon and b2.icon.chargeCd, "charge entry lost its recharge cooldown widget")
    C.TrackingBars.StyleChargeText(b2.icon, ess)
    assert(b2.icon.chargeCd:GetCountdownFontString().size == K.TextSize(ess.cdSize, K.FONT.countdown, b2.icon.h),
        "cooldown charge countdown text gained a readableValues size bump")
    I.Release("ess")
    C.state.readableValues = nil
    MapkoSkin, S.started, S.states, S.Apply = savedSkin, savedStarted, savedStates, savedApply
end
-- Totem slots (Time's TotemState, Icons' TotemTexture): a placed totem
-- counts as cooling, swipes its duration object reversed and shows its own
-- icon, never desaturated; an empty slot, or a totem past its plain end (no
-- event comes when a totem runs out), hides the icon and shows the slot's
-- icon; the swipe's end re-reads the slot. A secret slot keeps the icon in
-- its place and lets the client show or hide it (SetAlphaFromBoolean) and
-- paint its icon (SetTexture is AllowedWhenTainted); an icon choice wins.
-- The tooltip names the totem, or the slot while it is empty.
do
    Record("SetAlphaFromBoolean",function(self,_,on,off) self.activeAlpha,self.emptyAlpha=on,off end)
    Record("SetTotem")
    local plan=C.plans.ess
    local t1=Entry("t1","ess",{texture=136099,hideEmpty=true,name="Totem slot 1"})
    local uses=0
    C.Alerts.Used=function(entry) assert(entry==t1); uses=uses+1 end
    t1.ov={readyAlpha=0,cdAlpha=75,usedSound="test"}
    C.plans.ess={slot="ess",kind=1,entries={t1}}
    ess.desat=true
    ess.behaviorGen=ess.behaviorGen+1
    I.Sync("ess")
    local icon=t1.icon
    assert(icon and t1.hidden==true and t1.empty==true and t1.cooling==false,"an empty slot hides its icon")
    assert(icon.tex.last.SetTexture==136099 and not icon.cd.running and icon.cd.last.SetReverse==true,
        "an empty slot shows the slot icon, no swipe, reversed by default")
    -- The spell options show "Normal" for no choice and for a saved Normal (this specialization only).
    local own=t1.ov
    for _,case in ipairs({{nil,true},{K.SWIPE.REVERSED,false},{K.SWIPE.NORMAL,true}}) do
        t1.ov={swipe=case[1]}
        I.Apply(t1)
        assert(icon.cd.last.SetReverse==case[2] and icon.cd.last.SetDrawSwipe==true,"a totem's swipe choice "..tostring(case[1]))
    end
    t1.ov={swipe=K.SWIPE.HIDDEN}
    I.Apply(t1)
    assert(icon.cd.last.SetDrawSwipe==false,"a totem's hidden swipe")
    t1.ov=own
    I.Apply(t1)
    totems[1]={have=true,name="Searing Totem",start=now-5,length=60,icon=4444}
    assert(T.Refresh(t1,"totem")==true and t1.hidden==false and t1.cooling==true and t1.empty==false,
        "a placed totem shows its icon (a hidden flip relayouts)")
    assert(icon.cd.running and icon.tex.last.SetTexture==4444 and icon.tex.last.SetDesaturation==0,
        "a placed totem swipes its duration and keeps its colors")
    assert(icon.last.SetAlpha==.75,"a placed totem uses its active opacity even when ready opacity is zero")
    assert(uses==1,"a confirmed placement can play its configured sound")
    -- One refresh: one GetTotemInfo, one duration object, no other client read.
    local reads,durations,cooldowns=totemReads,durationCalls,cooldownQueries
    T.Refresh(t1,"totem")
    assert(totemReads==reads+1 and durationCalls==durations+1 and cooldownQueries==cooldowns,"one slot read per refresh")
    ess.tooltips=true
    I.Style("ess")
    icon.scripts.OnEnter(icon)
    assert(GameTooltip.last.SetTotem==1,"the tooltip names the totem")
    totems[1].start=now-61
    assert(T.Refresh(t1,"done")==true and t1.hidden==true and icon.tex.last.SetTexture==136099,
        "a totem past its plain end counts as gone")
    icon.scripts.OnEnter(icon)
    assert(GameTooltip.last.SetText=="Totem slot 1","an empty slot's tooltip names the slot")
    totems[1].start=now
    T.Refresh(t1,"totem")
    totems[1]=nil
    icon.cd.scripts.OnCooldownDone(icon.cd)
    assert(t1.hidden==true and t1.cooling==false and not icon.cd.running,"the swipe's end re-reads the slot")
    local setTexture=Widget.SetTexture
    Record("SetTexture")
    local secretIcon=Secret("number")
    local publicUses=uses
    totems[1]={have=SECRET_BOOL,name=SECRET_COUNT,start=SECRET_START,length=SECRET_LENGTH,icon=secretIcon}
    T.Refresh(t1,"totem")
    assert(t1.hidden==false and t1.cooling==true and icon.cd.running,"a secret slot keeps its place and its swipe")
    assert(icon.last.SetAlphaFromBoolean==SECRET_BOOL and icon.tex.last.SetTexture==secretIcon and icon.lastTex==nil,
        "the client shows the secret slot and paints its icon")
    assert(icon.activeAlpha==.75 and icon.emptyAlpha==0,"the native visibility gate uses the configured active opacity")
    assert(uses==publicUses,"entering a protected slot state is not a confirmed placement")
    totems[1].icon=5555
    I.Texture(t1)
    assert(icon.tex.last.SetTexture==5555,"a protected slot can have a public replacement texture")
    ess.cooldownDuration=true
    ess.styleGen=ess.styleGen+1
    I.StyleIcon(icon,ess); I.Apply(t1)
    local clock=NewDuration(true)
    totems[1].clock=clock
    local writesBefore=Calls(icon.timerBar,"SetTimerDuration")
    T.Refresh(t1,"totem")
    assert(icon.timerBar.last.SetTimerDuration==clock and icon.cd.last.SetCooldownFromDurationObject==clock
        and Calls(icon.timerBar,"SetTimerDuration")==writesBefore+1,"swipe and bar share one slot clock")
    totems[1].noDuration=true
    assert(T.Refresh(t1,"totem") and t1.empty and t1.hidden and not t1.cooling and not icon.cd.running
        and icon.timerBar.duration==nil,"a missing slot clock frees a protected empty slot")
    totems[1]={have=SECRET_BOOL,icon=6789,clock=NewDuration(true)}
    assert(T.Refresh(t1,"totem") and not t1.hidden and icon.tex.last.SetTexture==6789
        and icon.timerBar.duration==totems[1].clock,"a recast replaces the previous texture and clock")
    totems[1].noInfo=true
    T.Refresh(t1,"totem")
    assert(not t1.hidden and icon.cd.running and icon.last.SetAlphaFromBoolean==SECRET_BOOL,
        "a duration can still drive the native visibility gate when GetTotemInfo returns nothing")
    totems[1].clock=NewDuration(false)
    totems[1].clock:SetTimeFromStart(now-30,15)
    icon.cd.scripts.OnCooldownDone(icon.cd)
    assert(t1.hidden and not icon.cd.running,"an expired public clock does not reserve a slot with missing details")
    totems[1]={have=SECRET_BOOL,icon=secretIcon,clock=Secret("userdata")}
    T.Refresh(t1,"totem")
    assert(not t1.hidden and not icon.cd.running and icon.timerBar.duration==nil and icon.activeAlpha==.75,
        "an opaque duration reference never reaches a duration widget")
    t1.ov={readyAlpha=50,cdAlpha=0}
    T.Refresh(t1,"totem")
    assert(icon.activeAlpha==0,"a user-selected zero active opacity is respected")
    totems[1]={have=true,start=now-60,length=0,icon=8888,noDuration=true}
    T.Refresh(t1,"totem")
    assert(not t1.hidden and t1.cooling and not icon.cd.running and icon.last.SetAlpha==0,
        "a confirmed untimed totem still occupies its slot")
    totems[1]={have=SECRET_BOOL,icon=secretIcon}
    t1.ov={icon=777}
    I.Texture(t1)
    assert(icon.tex.last.SetTexture==777,"an icon choice wins over the totem's")
    t1.ov=C.EMPTY
    Widget.SetTexture=setTexture
    C.Alerts.Used=nil
    totems[1]=nil
    ess.cooldownDuration=false
    ess.tooltips,ess.desat=false,false
    I.Release("ess")
    C.plans.ess,C.entries.t1=plan,nil
end
-- Countdown X/Y and the text layers, in the style pass only: a layer puts the countdown (with its swipe and the
-- recharge) and the stacks (on their own frame) on MSUF's scale; Auto gives back the icon's order; a menu sample
-- counts the same order from itself.
do
    local setPoint=Widget.SetPoint
    Record("SetPoint",function(self,a,b,c,d,e) self.pt={a,b,c,d,e} end)
    S.OwnedElementLevel=function(layer,detail) return 100+layer*32+detail end
    local sample=C.IconFrames.Create(CreateFrame("Frame"))
    local flat=setmetatable({border=2,showIconBorder=true,zoom=8,shape="RECTANGLE",decor=false},{__index=ess})
    I.StyleIcon(sample,flat)
    I.ChargeCooldown(sample)
    assert(sample.tex.pt[4]==0 and sample.tex.pt[5]==0 and sample.tex.tcL==.08,"square crop must fill its overlay")
    assert(sample.cd.pt[4]==-2 and sample.chargeCd.pt[4]==-2, "swipes must stay inside the overlay")
    flat.zoom=6
    for _,width in ipairs({51,32,27}) do
        I.StyleIcon(sample,flat,width,width)
        assert(sample.tex.pt[4]==0 and sample.tex.pt[5]==0 and math.abs(sample.tex.tcL-.07)<1e-9
            and math.abs(sample.tex.tcB-.93)<1e-9,"square artwork at "..width.." pixels")
    end
    flat.zoom=8
    local moves=Calls(sample.cd,"SetPoint")+Calls(sample.chargeCd,"SetPoint")
    I.StyleIcon(sample,flat)
    assert(moves==Calls(sample.cd,"SetPoint")+Calls(sample.chargeCd,"SetPoint"),"static swipes anchored twice")
    sample.masqued=true
    I.StyleIcon(sample,flat)
    assert(sample.chargeCd.last.SetAllPoints==sample.tex, "Masque must not inherit the previous charge inset")
    sample.masqued=nil
    I.StyleIcon(sample,flat)
    assert(Calls(sample.cd,"SetPoint")+Calls(sample.chargeCd,"SetPoint")==moves+4,"return from Masque")
    moves=moves+4
    flat.cooldownDuration=true
    I.StyleIcon(sample,flat)
    assert(sample.cd.last.SetAllPoints==sample.tex and sample.chargeCd.last.SetAllPoints==sample.tex,
        "duration bar swipes must follow the small icon, never the whole row")
    flat.cooldownDuration=false
    I.StyleIcon(sample,flat)
    assert(Calls(sample.cd,"SetPoint")+Calls(sample.chargeCd,"SetPoint")==moves+4,"return to a bordered icon")
    local view=setmetatable({cdX=5,cdY=-3,cdLayer=4,stackLayer=6,stackX=2},{__index=ess})
    local icon=C.IconFrames.Create(CreateFrame("Frame"))
    I.ChargeCooldown(icon)
    I.StyleIcon(icon,view)
    local text=icon.cd:GetCountdownFontString()
    assert(text.pt[1]=="CENTER" and text.pt[4]==5 and text.pt[5]==-3,"the countdown takes its X and Y")
    assert(icon.cd.level==100+4*32+20 and icon.chargeCd.level==100+4*32+19,"the countdown layer places the swipe and the recharge")
    assert(icon.count.parent==icon.countHost and icon.countHost.level==100+6*32+21,"the stacks layer gets the count its own frame")
    view.cdLayer,view.stackLayer=-1,-1
    I.StyleIcon(icon,view)
    local base=icon:GetFrameLevel()
    assert(icon.cd.level==base+K.LEVEL.countdown and icon.chargeCd.level==base+K.LEVEL.charge
        and icon.countHost.level==icon.over.level,"Auto restores the icon's own order")
    local plain=C.IconFrames.Create(CreateFrame("Frame"))
    view.cdX,view.cdY=0,0
    I.StyleIcon(plain,view)
    assert(not plain.countHost and Calls(plain.cd:GetCountdownFontString(),"SetPoint")==0,
        "an icon without text offsets or layers keeps the native countdown and makes no stacks frame")
    I.StyleIcon(icon,view)
    assert(text.pt[4]==0 and text.pt[5]==0,"a countdown back at 0 returns to the centre")
    local sample=I.CreateStandalone(CreateFrame("Frame"))
    view.cdLayer,view.layer=2,3
    I.StyleIcon(sample,view)
    assert(sample.cd.level==math.max(0,sample:GetFrameLevel()-32+20),"a menu sample counts the layer from the bar's own")
    Widget.SetPoint,S.OwnedElementLevel=setPoint,nil
end
print("Cooldown manager render: totem slots, constants, 10:9 defaults, pooled icons, memoized styling, tooltips, hidden-bar mouse, threshold formatter, keybinds, secret sinks, isolation, ready edges, ready inside a GCD, charges, hideReady, category counts, cached bag totals, memoized items, empty healthstones, held item cooldowns, item families, simulation, zero allocation, hot-path budgets, tint, range references, glow union and repaint memo, assist and release passed")
