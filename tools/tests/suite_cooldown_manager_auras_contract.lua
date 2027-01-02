local root=assert(arg[1],"repository root required")
-- The client's securecallfunction reports an error and returns nothing;
-- this stand-in lets errors raise, so a failing callback fails the test.
securecallfunction = function(callback, ...) return callback(...) end
-- Offline contract for the cooldown manager aura layer: Auras.lua and
-- AuraButtons.lua (buff icon
-- bars, buff bars and cooldown overlays on AuraContainer) and Alerts.lua
-- (ready sounds, speech, native aura sounds). Blizzard objects are fakes that
-- refuse addon field writes, validate every binding, and refuse any touch of
-- a sealed aura button while auras are secret. Secret values are sentinels
-- that raise on comparison, arithmetic, concatenation, indexing and tostring.

------------------------------------------------------------------ secrets
local SecretMT={}
local function Raise(what) return function() error("secret value used: "..what,2) end end
for _,key in ipairs({"__add","__sub","__mul","__div","__mod","__pow","__unm","__concat","__lt","__le","__eq","__call"}) do
    SecretMT[key]=Raise(key)
end
SecretMT.__index=Raise("index");SecretMT.__newindex=Raise("assignment");SecretMT.__tostring=Raise("tostring")
local function Secret() return setmetatable({},SecretMT) end
local function IsSecret(value) return getmetatable(value)==SecretMT end
issecretvalue=IsSecret

------------------------------------------------------------------ clock, combat, timers
local NOW,COMBAT,ACCESS,AURAS_SECRET,V125=100,false,true,false,true
function GetTime() return NOW end
function InCombatLockdown() return COMBAT end
C_Secrets={ShouldAurasBeSecret=function() return AURAS_SECRET end}
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
table.wipe=wipe
local timerFns,timerDelays,timerCount={},{},0
C_Timer={After=function(delay,fn)
    assert(type(fn)=="function","timer callback")
    timerCount=timerCount+1
    timerFns[timerCount],timerDelays[timerCount]=fn,delay
end}
-- Forever's gamepad panels (SmartNavigation, see Display): Platform.lua's
-- AuraBuildBlocked reads the open panels for real; its wait (AfterAuraBuild,
-- own contract suite_aura_build_wait_contract) is recorded here and called
-- back by Gamepad.Close. Test-only fields on the stand-in: the main chunk is
-- at the local limit.
C_Timer.Gamepad={waits={}}
function C_Timer.Gamepad.Open(client)
    local pad=C_Timer.Gamepad
    pad.forever,pad.after,pad.navigation=client.isForever,client.AfterAuraBuild,{activePanels={{}}}
    client.isForever=true
    client.AfterAuraBuild=function(owner,callback) pad.waits[owner]=callback end
    rawset(_G,"SmartNavigation",pad.navigation)
end
function C_Timer.Gamepad.Reopen() C_Timer.Gamepad.navigation.activePanels[1]={} end
function C_Timer.Gamepad.Waiting() return next(C_Timer.Gamepad.waits)~=nil end
function C_Timer.Gamepad.Close()
    local waits=C_Timer.Gamepad.waits
    C_Timer.Gamepad.navigation.activePanels[1]=nil
    for owner,callback in pairs(waits) do
        waits[owner]=nil
        callback(owner)
    end
end
function C_Timer.Gamepad.Finish(client)
    local pad=C_Timer.Gamepad
    rawset(_G,"SmartNavigation",nil)
    client.isForever,client.AfterAuraBuild=pad.forever,pad.after
end
local function RunTimers()
    local i,guard=1,0
    while i<=timerCount do
        guard=guard+1
        assert(guard<100,"timer storm")
        local fn=timerFns[i]
        timerFns[i]=false
        fn()
        i=i+1
    end
    timerCount=0
end

------------------------------------------------------------------ widgets
local R=setmetatable({},{__mode="k"})
-- Objects made and widget calls recorded (the build and restyle budgets).
local tally={made=0,writes=0}
RegisterStateDriver=function(frame, state, condition)
    assert(not COMBAT and state=="visibility" and condition=="[combat] show; hide",
        "aura combat gates must be registered outside combat")
    R[frame].combatDriver,R[frame].driverRecord=condition,true
    R[frame].drivers=(R[frame].drivers or 0)+1
end
-- SecureStateDriver.lua: without an attribute the frame leaves the manager's
-- list; UnregisterStateDriver keeps its empty record in every later pass.
UnregisterAttributeDriver=function(frame, attribute)
    assert(not COMBAT and attribute==nil, "aura combat gate teardown in combat")
    R[frame].combatDriver,R[frame].driverRecord=nil,nil
end
local Methods,ContainerMethods,ButtonMethods={},{},{}
local V125_ONLY={SetAuraGroupEnabled=true,SetAuraSlotEnabled=true,SetEditModePreviewEnabled=true,
    IsEditModePreviewEnabled=true,GetAuraSlotFrame=true,AddAuraShownAnimation=true,AddPandemicActiveAnimation=true,
    RemoveAuraShownAnimation=true,RemovePandemicActiveAnimation=true}
local function Sealed(obj)
    local s=R[obj]
    while s do
        if s.button and s.sealed then return true end
        s=s.parent and R[s.parent]
    end
    return false
end
local function Index(obj,key)
    local s=R[obj]
    local m
    if s.button then
        m=ButtonMethods[key]
        if m and V125_ONLY[key] and not R[s.parent].v125 then m=nil end
    end
    if m==nil and s.container then
        m=ContainerMethods[key]
        if m and V125_ONLY[key] and not s.v125 then m=nil end
    end
    if m==nil then m=Methods[key] end
    if m==nil then return nil end
    if (key=="SetScript" or key=="HookScript") and Sealed(obj) then
        return function() error("Frame:"..key.."(): Cannot assign script handler (blocked by secret aspects)",2) end
    end
    if key~="CanBeAccessedInContext" and ACCESS~=true and Sealed(obj) then
        return function() error("sealed aura button touched while auras are secret: "..key,2) end
    end
    return m
end
local RegionMT={__index=Index}
local BlizzardMT={__index=Index,__newindex=function(_,key) error("addon wrote field '"..tostring(key).."' on a Blizzard object",2) end}

-- A parent keeps its children (and animation groups their animations), as
-- in the client: R is weak-keyed, so a child only the addon's locals held
-- (an animation group, a flipbook) would otherwise vanish in a GC cycle.
local function New(kind,parent,mt)
    tally.made=tally.made+1
    local obj=setmetatable({},mt or RegionMT)
    local ps=parent and R[parent]
    R[obj]={kind=kind,parent=parent,shown=true,points={},level=ps and ps.level+1 or 0,calls={},args={}}
    if ps then
        local kids=ps.kids
        if not kids then kids={};ps.kids=kids end
        kids[#kids+1]=obj
    end
    return obj
end
local function Calls(obj,name) return R[obj].calls[name] or 0 end
local function Args(obj,name) return R[obj].args[name] end
local function Record(name)
    return function(self,...)
        tally.writes=tally.writes+1
        local s=R[self]
        s.args[name]={...}
        s.calls[name]=(s.calls[name] or 0)+1
    end
end
for _,name in ipairs({"SetSize","SetWidth","SetHeight","SetAlpha","SetFrameStrata","SetTexture","SetTexCoord",
    "SetColorTexture","SetVertexColor","SetDesaturated","SetBlendMode","SetTextColor","SetText","SetJustifyH",
    "SetJustifyV","SetWordWrap","SetClampedToScreen","EnableMouse","EnableMouseMotion","SetMouseMotionEnabled",
    "SetMouseClickEnabled","SetDrawBling","SetHideCountdownNumbers","SetReverse","SetSwipeColor","SetDrawEdge",
    "SetOrientation","SetReverseFill","SetDrawSwipe","SetMinMaxValues","SetValue","SetStatusBarTexture","SetStatusBarColor","SetShadowOffset",
    "SetShadowColor","SetAtlas","SetClipsChildren","SetLooping","SetFromAlpha","SetToAlpha","SetDuration","SetScale",
    "SetFlipBookRows","SetFlipBookColumns","SetFlipBookFrames","SetFlipBookFrameWidth","SetFlipBookFrameHeight"}) do
    Methods[name]=Record(name)
end
local play,stop=Record("Play"),Record("Stop")
function Methods:Play() play(self);R[self].playing=true end
function Methods:Stop() stop(self);R[self].playing=false end
function Methods:CreateAnimationGroup() return New("AnimationGroup",self) end
function Methods:CreateAnimation(kind)
    assert(R[self].kind=="AnimationGroup","animations live in groups")
    assert(kind=="Alpha" or kind=="FlipBook" or kind=="Translation","animation type "..tostring(kind))
    return New(kind,self)
end
Methods.SetOffset=Record("SetOffset")
-- The fill texture a StatusBar sizes from its value (Blizzard's side).
function Methods:GetStatusBarTexture()
    local s=R[self]
    assert(s.kind=="StatusBar","status bar texture")
    if not s.fill then s.fill=New("Texture",self) end
    return s.fill
end
local setShown=Record("SetShown")
function Methods:SetShown(shown)
    assert(type(shown)=="boolean","SetShown needs a plain boolean")
    setShown(self,shown)
    R[self].shown=shown
end
function Methods:Show() R[self].shown=true end
function Methods:Hide() R[self].shown=false end
function Methods:IsShown() return R[self].shown end
function Methods:SetPoint(...) tally.writes=tally.writes+1;local s=R[self];s.points[#s.points+1]={...};s.calls.SetPoint=(s.calls.SetPoint or 0)+1 end
function Methods:ClearAllPoints() R[self].points={} end
function Methods:SetAllPoints(target) local s=R[self];s.allPoints=target or s.parent end
function Methods:SetFrameLevel(level)
    assert(type(level)=="number")
    tally.writes=tally.writes+1
    R[self].level=level
    local c=R[self].calls
    c.SetFrameLevel=(c.SetFrameLevel or 0)+1
end
function Methods:GetFrameLevel() return R[self].level end
function Methods:GetParent() return R[self].parent end
-- Reparenting as in the client: the frame joins the new parent one level
-- above it (SetParent resets the level), and a sealed button may not be
-- named while auras are secret. Nothing may be reparented into an aura
-- button at all: the button's ForbiddenAspects (Blizzard_AuraButton.xml
-- :16-24) would pass to the frame, and the client refuses (in game,
-- Forever 1.60.1). Frames inside a button are made with their parent.
function Methods:SetParent(parent)
    assert(not (parent and Sealed(parent) and ACCESS~=true),"a sealed aura button was named as a parent while auras are secret")
    local up=parent and R[parent]
    while up do
        assert(not up.button,"Reparenting disallowed as child object would inherit forbidden aspects")
        up=up.parent and R[up.parent]
    end
    local s=R[self]
    local old=s.parent and R[s.parent]
    if old and old.kids then
        for i=#old.kids,1,-1 do if old.kids[i]==self then table.remove(old.kids,i) end end
    end
    local ps=parent and R[parent]
    s.parent,s.level=parent,ps and ps.level+1 or 0
    if ps then
        ps.kids=ps.kids or {}
        ps.kids[#ps.kids+1]=self
    end
end
function Methods:GetEffectiveScale() return 1 end
function Methods:CreateTexture(_,layer,_,sub) local t=New("Texture",self);R[t].layer,R[t].sub=layer,sub;return t end
function Methods:CreateMaskTexture() return New("MaskTexture",self) end
function Methods:AddMaskTexture(mask)
    assert(R[mask] and R[mask].kind=="MaskTexture","AddMaskTexture takes a mask texture")
    local s=R[self]
    s.masks=s.masks or {}
    s.masks[mask]=true
end
function Methods:CreateFontString() return New("FontString",self) end
-- Every font file here is loaded: it measures at FontBridge.lua's first look.
function Methods:GetStringWidth() return 80 end
function Methods:SetFont(path,size,flags)
    assert(type(path)=="string" and type(size)=="number" and size>0,"font")
    R[self].font={path,size,flags}
    return true
end
function Methods:GetFont() return "Fonts\\FRIZQT__.TTF",12,"" end
-- The one script use: kit sound sensors. A plain frame inside an aura
-- button hears the button show and hide; a plain frame on the bar host
-- beside a kit container hears the host (or the UI) show and hide. Only
-- OnShow and OnHide, never on a Blizzard object.
local function InButton(obj)
    local s=R[obj]
    local parent=s and s.parent
    while parent do
        if R[parent].button then return true end
        parent=R[parent].parent
    end
    return false
end
local scripted={}
function Methods:SetScript(key,fn)
    local s=R[self]
    if s.kind=="Cooldown" and key=="OnCooldownDone" then
        s.scripts=s.scripts or {};s.scripts[key]=fn
        return
    end
    assert(s.kind=="Frame","scripts only on plain frames")
    -- nil clears a script (a woken button's sensor once it is built).
    assert((key=="OnShow" or key=="OnHide") and (fn==nil or type(fn)=="function"),"sensor scripts: OnShow and OnHide")
    s.scripts=s.scripts or {}
    s.scripts[key]=fn
    s.sensor=InButton(self)
    scripted[self]=true
end
function Methods:HookScript() error("no hooks on aura layer regions",2) end
-- Blizzard's side of a bound value: kept for secret checks, never readable
-- by the addon without raising when it is a secret.
function Methods:GetValue() return R[self].value end
function Methods:GetText() return R[self].text end

AuraContainerSortMethod={ExpirationOnly=5}
local containers={}
local function NewButton(container)
    local b=New("AuraButton",container,BlizzardMT)
    local s=R[b]
    s.button,s.bind=true,{}
    return b
end
-- AuraUtil.AuraFilters (upstream/live): own helpful target filters include nameplate-only auras.
local TOKENS={HELPFUL=true,HARMFUL=true,PLAYER=true,RAID=true,CANCELABLE=true,INCLUDE_NAME_PLATE_ONLY=true}
local function ValidFilter(filter)
    assert(type(filter)=="string" and filter~="","filter string")
    for token in filter:gmatch("[^|%s]+") do
        assert(TOKENS[(token:gsub("^!",""))],"bad filter token "..token)
    end
end
local function SecureCopy(value)
    if type(value)~="table" then return value end
    local copy={}
    for k,v in pairs(value) do copy[k]=SecureCopy(v) end
    return copy
end
local function ValidCandidates(cand)
    if cand==nil then return end
    assert(type(cand)=="table","candidateFilters")
    if cand.includeSpellIDs~=nil then assert(type(cand.includeSpellIDs)=="table","includeSpellIDs") end
    if cand.maxDuration~=nil then assert(type(cand.maxDuration)=="number" and cand.maxDuration>=0,"maxDuration") end
end
local function Log(self,name,key,value)
    local log=R[self].log
    log[#log+1]={name,key,value}
end

function ContainerMethods:SetUnit(unit)
    assert(type(unit)=="string","unit")
    local s=R[self]
    if s.unit~=unit then s.unit=unit;s.unitSets=s.unitSets+1 end
end
function ContainerMethods:GetUnit() return R[self].unit end
-- Blizzard_AuraContainer.lua: IsEnabled is enabled == true and only
-- SetEnabled sets it; a new container starts disabled (UNIT_AURA is
-- registered and ParseAllAuras reads only while enabled).
function ContainerMethods:SetEnabled(on)
    assert(type(on)=="boolean","enabled")
    R[self].enabled=on
    Log(self,"SetEnabled",nil,on)
end
function ContainerMethods:IsEnabled() return R[self].enabled==true end
function ContainerMethods:UpdateAllAuras() local s=R[self];s.updates=s.updates+1 end
function ContainerMethods:SetEditModePreviewEnabled(on) R[self].editPreview=on end
local function Display(self,key,filter,opts,count,slot)
    -- Forever's SmartNavigation post-hooks CreateFrame and, while a gamepad
    -- panel is registered, walks each new button's private parent from the
    -- addon's execution (SmartNavigation.lua:203-209, :921-934).
    local navigation=rawget(_G,"SmartNavigation")
    if navigation and navigation.activePanels[1]~=nil then
        error("SmartNavigation.lua:929: attempted to index a table that cannot be accessed while tainted",2)
    end
    local s=R[self]
    assert(type(key)=="string" and key~="","key")
    assert(not s.groups[key] and not s.slots[key],"key reused: "..key)
    ValidFilter(filter)
    assert(type(opts)=="table" and type(opts.initializeFrame)=="function","initializeFrame")
    ValidCandidates(opts.candidateFilters)
    local g={filter=filter,cand=SecureCopy(opts.candidateFilters),layout=SecureCopy(opts.layout),max=opts.maxFrameCount,sort=opts.sortMethod,buttons={},enabled=true,
        init=opts.initializeFrame}
    if slot then s.slots[key]=g else s.groups[key]=g end
    s.order[#s.order+1]=key
    s.adds=s.adds+1
    Log(self,slot and "AddAuraSlot" or "AddAuraGroup",key,filter)
    for i=1,count do
        local b=NewButton(self)
        g.buttons[i]=b
        opts.initializeFrame(b)
        R[b].sealed=true
    end
    return g
end
-- Blizzard_CustomAuraContainer.lua: AddAuraGroup pre-builds a batch of
-- FrameCreationBatchSize (10) buttons, calling initializeFrame for each.
-- The group's frame provider (Blizzard_AuraContainerFrameProviders.lua)
-- hands out the newest free button and takes a released one back on top,
-- so a one-frame group only ever shows the last button of its batch.
function ContainerMethods:AddAuraGroup(key,filter,opts)
    assert(type(opts.layout)=="table" and type(opts.layout.layoutIndex)=="number","group layout")
    assert(opts.maxFrameCount==1,"one frame per entry group")
    Display(self,key,filter,opts,10,false)
end
function ContainerMethods:AddAuraSlot(key,filter,opts)
    local g=Display(self,key,filter,opts,1,true)
    if not R[self].v125 then return g.buttons[1] end
end
local function Group(self,key,slot)
    local s=R[self]
    local g=(slot and s.slots or s.groups)[key]
    assert(g,"unknown "..(slot and "slot " or "group ")..tostring(key))
    return g
end
function ContainerMethods:SetAuraGroupFilterString(key,filter) ValidFilter(filter);Group(self,key).filter=filter;Log(self,"GroupFilter",key,filter) end
function ContainerMethods:SetAuraGroupCandidateFilters(key,cand) ValidCandidates(cand);Group(self,key).cand=SecureCopy(cand);Log(self,"GroupCandidates",key,cand) end
function ContainerMethods:SetAuraGroupMaxFrameCount(key,n) assert(n==0 or n==1);Group(self,key).max=n;Log(self,"GroupMax",key,n) end
function ContainerMethods:SetAuraGroupLayout(key,layout) Group(self,key).layout=SecureCopy(layout);Log(self,"GroupLayout",key,layout) end
function ContainerMethods:SetAuraGroupEnabled(key,on) Group(self,key).enabled=on;Log(self,"GroupEnabled",key,on) end
function ContainerMethods:SetAuraSlotFilterString(key,filter) ValidFilter(filter);Group(self,key,true).filter=filter;Log(self,"SlotFilter",key,filter) end
function ContainerMethods:SetAuraSlotCandidateFilters(key,cand) ValidCandidates(cand);Group(self,key,true).cand=SecureCopy(cand);Log(self,"SlotCandidates",key,cand) end
function ContainerMethods:SetAuraSlotEnabled(key,on) Group(self,key,true).enabled=on;Log(self,"SlotEnabled",key,on) end
function ContainerMethods:SetFlowLayoutAxis(axis) R[self].flow.axis=axis end
function ContainerMethods:SetFlowLayoutAnchorPoint(point) R[self].flow.anchor=point end
function ContainerMethods:SetFlowLayoutGrowthDirection(h,v) R[self].flow.h,R[self].flow.v=h,v end
function ContainerMethods:SetFlowLayoutMaximumLineSize(n) R[self].flow.line=n end
function ContainerMethods:SetFlowLayoutPadding(a,b,c,d) R[self].flow.padding={a,b,c,d} end

local function Descendant(region,button,kind)
    local s=R[region]
    assert(s,"bound object is not a widget")
    if kind then assert(s.kind==kind,"expected "..kind..", got "..s.kind) end
    local parent=s.parent
    while parent do
        if parent==button then return end
        parent=R[parent].parent
    end
    error("bound region is not a descendant of its aura button",3)
end
function ButtonMethods:SetIcon(t) Descendant(t,self,"Texture");R[self].bind.icon=t end
function ButtonMethods:ClearIcon() R[self].bind.icon=nil end
function ButtonMethods:SetDurationCooldown(cd) Descendant(cd,self,"Cooldown");R[self].bind.cooldown=cd end
function ButtonMethods:SetDurationText(fs,opts)
    Descendant(fs,self,"FontString")
    assert(type(opts)=="table","duration text options")
    local b=R[self].bind
    b.text,b.textOpts,b.textBinds=fs,opts,(b.textBinds or 0)+1
end
-- Options are securecopied by Blizzard; the formatter object inside is
-- shared (the identity is what the test checks).
function ButtonMethods:SetApplicationCount(fs,opts)
    Descendant(fs,self,"FontString")
    local b=R[self].bind
    if opts~=nil then
        assert(type(opts)=="table" and opts.formatter and type(opts.formatter.FormatNumber)=="function",
            "count options carry a numeric rule formatter")
    end
    b.count,b.countFormatter,b.countBinds=fs,opts and opts.formatter,(b.countBinds or 0)+1
end
-- Clear* drops the binding only; the region keeps its state (the addon
-- hides it itself).
function ButtonMethods:ClearDurationText() local b=R[self].bind;b.text,b.textOpts,b.textClears=nil,nil,(b.textClears or 0)+1 end
function ButtonMethods:ClearApplicationCount()
    local b=R[self].bind
    b.count,b.countFormatter,b.countClears=nil,nil,(b.countClears or 0)+1
end
function ButtonMethods:SetApplicationBar(bar,opts)
    Descendant(bar,self,"StatusBar")
    assert(type(opts)=="table" and type(opts.maxApplications)=="number" and opts.maxApplications>=1,
        "application bar needs maxApplications")
    local b=R[self].bind
    b.appBar,b.appOpts,b.appBinds=bar,SecureCopy(opts),(b.appBinds or 0)+1
end
-- A group bound twice is an error (Blizzard_CustomAuraButton.lua AddDisplayElement).
function ButtonMethods:AddAuraShownAnimation(group)
    Descendant(group,self,"AnimationGroup")
    local b=R[self].bind
    assert(not R[group].shownAnim,"display element has already been added")
    assert(ACCESS==true or not Sealed(self),"a sealed aura button bound a loop")
    b.shownAnims,R[group].shownAnim=(b.shownAnims or 0)+1,true
end
function ButtonMethods:RemoveAuraShownAnimation(group)
    assert(ACCESS==true or not Sealed(self),"a sealed aura button let go of a loop")
    local b=R[self].bind
    if R[group].shownAnim then b.shownAnims,R[group].shownAnim=b.shownAnims-1,nil end
end
function ButtonMethods:SetDurationBar(bar,opts) Descendant(bar,self,"StatusBar");R[self].bind.bar,R[self].bind.barOpts=bar,SecureCopy(opts) end
function ButtonMethods:ClearDurationBar() R[self].bind.bar,R[self].bind.barOpts=nil,nil end
function ButtonMethods:SetSpellName(fs) Descendant(fs,self,"FontString");R[self].bind.name=fs end
-- A bound pandemic region carries a secret Shown aspect
-- (Blizzard_CustomAuraButton.lua AddPandemicRegion): only Blizzard shows
-- and hides it; Lua shows the glow inside it. The bound region gets its
-- own lookup, so no other widget call pays for the check (a block: the
-- main chunk is at the local limit).
do
    local function Refuse() error("Lua showed or hid a bound pandemic region (Blizzard owns its Shown aspect)",2) end
    local SecretShown={__index=function(obj,key)
        if key=="Show" or key=="Hide" or key=="SetShown" then return Refuse end
        return Index(obj,key)
    end}
    function ButtonMethods:AddPandemicRegion(region)
        Descendant(region,self)
        local b=R[self].bind
        b.pandemic,b.panRegion=(b.pandemic or 0)+1,region
        R[region].secretShown=true
        setmetatable(region,SecretShown)
        if not R[R[self].parent].v125 then return b.pandemic end
    end
end
-- 12.1.5 and Forever: Blizzard plays these while the aura is inside its
-- pandemic window and stops them when it leaves (EnterPandemicWindow).
function ButtonMethods:AddPandemicActiveAnimation(group)
    Descendant(group,self,"AnimationGroup")
    local b=R[self].bind
    assert(not R[group].panAnim,"display element has already been added")
    assert(ACCESS==true or not Sealed(self),"a sealed aura button bound a loop")
    b.panAnims,R[group].panAnim,b.panLoop=(b.panAnims or 0)+1,true,group
end
function ButtonMethods:RemovePandemicActiveAnimation(group)
    assert(ACCESS==true or not Sealed(self),"a sealed aura button let go of a loop")
    local b=R[self].bind
    if R[group].panAnim then b.panAnims,R[group].panAnim=b.panAnims-1,nil end
end
local ANCHORS={ANCHOR_LEFT=true,ANCHOR_RIGHT=true,ANCHOR_BOTTOMLEFT=true,ANCHOR_BOTTOM=true,ANCHOR_BOTTOMRIGHT=true,
    ANCHOR_TOPLEFT=true,ANCHOR_TOP=true,ANCHOR_TOPRIGHT=true,ANCHOR_CURSOR=true,ANCHOR_NONE=true}
function ButtonMethods:SetTooltipAnchorPoint(point) assert(ANCHORS[point],"tooltip anchor") end
function ButtonMethods:CanBeAccessedInContext() return ACCESS end
-- Every script object has it (SimpleFrameScriptObjectAPIDocumentation); an
-- addon frame outside the sealed buttons is always accessible.
function Methods:CanBeAccessedInContext()
    if Sealed(self) then return ACCESS end
    return true
end
function ButtonMethods:SetAuraBorder() error("SetAuraBorder must never be called",2) end
function ButtonMethods:SetAuraSymbol() error("SetAuraSymbol must never be called",2) end

function CreateFrame(kind,name,parent,template)
    -- Forever's SmartNavigation post-hooks CreateFrame (SmartNavigation.lua
    -- :203-209): while a gamepad panel is open, a frame made with a parent
    -- has its parent chain walked from our execution, and inside an aura
    -- button or container that walk throws (:929).
    local navigation=rawget(_G,"SmartNavigation")
    if parent and navigation and navigation.activePanels[1]~=nil then
        local s=R[parent]
        while s do
            if s.button or s.container then
                error("SmartNavigation.lua:929: attempted to index a table that cannot be accessed while tainted",2)
            end
            s=s.parent and R[s.parent]
        end
    end
    if kind=="AuraContainer" then
        assert(template=="CustomAuraContainerTemplate","container template")
        local c=New("AuraContainer",parent,BlizzardMT)
        local s=R[c]
        s.container,s.v125,s.unit,s.enabled=true,V125,"none",nil
        s.updates,s.unitSets,s.adds=0,0,0
        s.groups,s.slots,s.order,s.log,s.flow={},{},{},{},{}
        containers[#containers+1]=c
        return c
    end
    assert(kind=="Frame" or kind=="Cooldown" or kind=="StatusBar","frame type "..tostring(kind))
    return New(kind,parent)
end
UIParent=New("Frame",nil)
-- One physical pixel is one UI unit (S.PixelUnit reads both clients' API).
GetPhysicalScreenSize=function() return 1024,768 end

------------------------------------------------------------------ WoW API
Constants={SpellCooldownConsts={GLOBAL_RECOVERY_CATEGORY=133}}
INVSLOT_TRINKET1,INVSLOT_TRINKET2=13,14
Enum={StatusBarTimerDirection={ElapsedTime=0,RemainingTime=1},StatusBarInterpolation={Immediate=0,ExponentialEaseOut=1},
    NumericRuleFormatRounding={Nearest=0,Up=1,Down=2},UnitAuraSoundTrigger={Added=0,ApplicationsIncreased=1,Removed=2},
    TtsVoiceType={Standard=0,Alternate=1}}
RAID_CLASS_COLORS={MAGE={r=.25,g=.78,b=.92}}
function UnitClass() return "Mage","MAGE",8 end
function UnitIsUnit(a,b) return a==b end
local FRIENDLY,assistCalls=false,0
function UnitCanAssist(a,b)
    assert(a=="player" and b=="target","assist check on the target only")
    assistCalls=assistCalls+1
    return FRIENDLY
end
local bindings={}
C_DurationUtil={CreateDurationTextBinding=function()
    local binding={calls={}}
    local function Set(name) return function(self,value) self.calls[name]=value==nil and true or value end end
    for _,name in ipairs({"SetFormatter","SetZeroDurationText","SetExpiredText","SetUpdateInterval","SetEnabled"}) do binding[name]=Set(name) end
    bindings[#bindings+1]=binding
    return binding
end}
-- FormatNumber stands in for Blizzard's C side: the last breakpoint at or
-- below the value picks the format (components ignored).
local formatters={}
C_StringUtil={CreateNumericRuleFormatter=function()
    local formatter={SetBreakpoints=function(self,points) self.points=SecureCopy(points) end}
    function formatter:FormatNumber(value)
        local pick
        for _,point in ipairs(self.points) do if value>=point.threshold then pick=point end end
        if not pick or pick.format=="" then return "" end
        return (pick.format:gsub("%%%.0f","%%d")):format(value)
    end
    formatters[#formatters+1]=formatter
    return formatter
end}
local played={kits=0,files=0,speech=0}
function PlaySoundFile(file,channel) played.files=played.files+1;played.file,played.fileChannel=file,channel;return true,2 end
local kitParams
C_Sound={PlaySoundWithOptions=function(params)
    assert(not kitParams or kitParams==params,"kit playback reuses its parameters")
    kitParams=params
    played.kits=played.kits+1
    played.kit,played.kitChannel=params.soundKitID,params.uiSoundSubType
    return true,1
end}
C_VoiceChat={SpeakText=function(voice,text,rate,volume,overlap)
    assert(type(voice)=="number" and type(rate)=="number" and type(volume)=="number" and type(overlap)=="boolean","speech args")
    played.speech=played.speech+1;played.text=text
end}
C_TTSSettings={GetVoiceOptionID=function() return 3 end,GetSpeechRate=function() return 0 end,GetSpeechVolume=function() return 80 end}
local LSM={Fetch=function(_,kind,name) if kind=="sound" and name=="Boom" then return "Sound\\Boom.ogg" end
    if kind=="sound" and name=="None" then return 1 end end}
LibStub=setmetatable({GetLibrary=function(_,name) if name=="LibSharedMedia-3.0" then return LSM end end},
    {__call=function(self,name) return self:GetLibrary(name) end})
local auraSounds,nextSound={},0
C_UnitAuras={
    AddAuraSound=function(trigger,info)
        assert(type(trigger)=="number" and type(info)=="table","AddAuraSound args")
        assert((info.unitToken=="player" or info.unitToken=="target") and type(info.spellID)=="number","sound info")
        assert((info.soundFileName~=nil)~=(info.soundFileID~=nil),"one sound source")
        nextSound=nextSound+1
        auraSounds[nextSound]={trigger=trigger,unit=info.unitToken,spell=info.spellID,name=info.soundFileName,
            file=info.soundFileID,channel=info.outputChannel}
        return nextSound
    end,
    RemoveAuraSound=function(id) assert(auraSounds[id],"unknown aura sound "..tostring(id));auraSounds[id]=nil end,
}
local function SoundCount() local n=0 for _ in pairs(auraSounds) do n=n+1 end return n end

------------------------------------------------------------------ suite core + catalog
MSUF_NS={Client={Family="Mainline",Flavor="Mainline",IsRetail=true,SupportsEvent=function() return true end}}
WOW_PROJECT_ID,WOW_PROJECT_MAINLINE=1,1
C_CooldownViewer={GetCooldownViewerCategorySet=function() return {} end,GetCooldownViewerCooldownInfo=function() end}
C_Spell={GetSpellCooldownDuration=function() end,GetSpellCooldown=function() end,GetSpellCharges=function() end}
local store={}
MSUF_EncodeCompactTable=function(t,prefix) store[#store+1]=t;return prefix..":"..#store end
MSUF_TryDecodeCompactString=function(s) local n=tonumber(s:match("^MSUF3:(%d+)$"));return n and store[n] or nil end
local NS={}
for _,file in ipairs({"Core/Platform.lua","Core/Database.lua","Core/SuiteCatalog.lua","Core/HostBridge.lua"}) do
    assert(loadfile(root.."/MSUF_Suite/"..file))("MSUF_Suite",NS)
end
dofile(root.."/tools/tests/suite_test_support.lua").SquareShape(root,NS)
-- moduleAddons gains the module only at integration: register it locally.
local B=NS.CatalogBuild
local module=B.Module
B.Module=function(id,spec)
    if id=="cooldownManager" and not NS.SuiteCatalog[id] then
        spec.id,spec.addon,spec.controls,spec.rules,spec.conflicts=id,"MSUF_Suite_CooldownManager",{},{},spec.conflicts or {}
        NS.SuiteCatalog[id]=spec
        NS.SuiteOrder[#NS.SuiteOrder+1]=id
        B.Add(id,B.Bool("enabled","Enable module",false))
        return spec
    end
    return module(id,spec)
end
assert(loadfile(root .. "/MSUF_Suite/Core/GlowEngine.lua"))("MSUF_Suite", NS)
assert(loadfile(root.."/MSUF_Suite/Core/Catalog/CooldownManager.lua"))("MSUF_Suite",NS)
assert(loadfile(root.."/MSUF_Suite/Core/Catalog/CooldownManagerData.lua"))("MSUF_Suite",NS)
assert(loadfile(root.."/MSUF_Suite/Core/Catalog/CooldownManagerMultiDot.lua"))("MSUF_Suite",NS)
local CDM=NS.CDM
local S=NS.Suite or {}
NS.Suite=S
S.ApplyOwnedLayer=function() return false end
S.ApplyOwnedChildLayer=function() return false end
-- Run this contract with MSUF_TEST_FOREVER=1 as well: mapped Blizzard kit
-- sounds must use the same file playback and native aura registration there.
if os.getenv("MSUF_TEST_FOREVER")=="1" then NS.Client.isForever=true end
function S.Public(value) return not issecretvalue(value) end
function S.Text(value) return value end
MSUFSuite=NS
-- Blizzard builds its shared font objects at startup on every client.
GameFontHighlightSmall = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", MSUFSuite)
assert(loadfile(root.."/MSUF_Suite_Modules/Surfaces.lua"))("MSUF_Suite_Modules",{})

------------------------------------------------------------------ CDM private table
local C={M={},EMPTY={},views={},plans={},bars={},entries={},Diagnostics={},spells={v=1,e={}},lists=CDM.CleanLists(nil),wipe=wipe}
C.state={config={},px=1,fontFlags="OUTLINE",cdR=1,cdG=1,cdB=1,stackR=1,stackG=1,stackB=1,threshold=0,
    thR=1,thG=.35,thB=.24,muteSounds=false,soundChannel="Master",soundQuietUntil=0,inCombat=false,preview=false}
local P={NS=NS,Suite=S,CDM=C}
-- Bootstrap.lua's wakes, on C_Timer.After as on 12.1.0 (suite_signal_timers_
-- contract runs the real ones on the signal map). Fields, not locals: the main
-- chunk is at the local limit.
C.wakeFns={}
function C.NewWake(fn) C.wakeFns[#C.wakeFns+1]=fn;return #C.wakeFns end
function C.Wake(key,delay) C_Timer.After(delay,C.wakeFns[key]) end
local function LoadRuntime(file,private)
    local path=file=="Alerts.lua" and os.getenv("MSUF_TEST_ALERTS_FILE")
    if file=="AuraTimers.lua" then path=os.getenv("MSUF_TEST_AURA_TIMERS_FILE") end
    local chunk=assert(loadfile(path or root.."/MSUF_Suite_CooldownManager/"..file))
    chunk("MSUF_Suite_CooldownManager",private or P)
end
LoadRuntime("Const.lua")
LoadRuntime("Grid.lua")
C.Catalog, C.Presets = {}, { CONSUMABLES = {} }
LoadRuntime("EntryFill.lua")

-- Events stand-in: a parked glow gate asks for the parked-work listener
-- (the controller contract runs the real one). The main chunk is at the
-- local limit: the count lives on the stand-in.
C.Events={watches=0}
function C.Events.WatchParked() C.Events.watches=C.Events.watches+1 end
-- Layout stand-in with the contract the aura layer uses (EnsureBar, Cell,
-- Metrics, FixedAuras); the real Layout.lua is checked against it further
-- down.
local L={}
C.Layout=L
function L.PixelScale() return 1 end
function L.EnsureBar(slot)
    local bar=C.bars[slot]
    if bar then return bar end
    local frame=CreateFrame("Frame",nil,UIParent)
    frame:SetFrameLevel(10)
    bar={key=slot,frame=frame,cells={}}
    bar.auraHost=CreateFrame("Frame",nil,frame)
    C.bars[slot]=bar
    return bar
end
function L.Cell(slot,i)
    local bar=L.EnsureBar(slot)
    for n=#bar.cells+1,i do bar.cells[n]=CreateFrame("Frame",nil,bar.auraHost) end
    return bar.cells[i]
end
function L.Metrics(view)
    if view.kind==3 then
        return view.barWidth or 200,view.barHeight or 18,view.spacing or 2,1,false,view.grow==1 and 1 or 2,1
    end
    local size=view.size or 36
    return size,size*(view.height or 100)/100,view.spacing or 0,view.perRow or 1,view.vertical==true,
        view.grow==2 and 2 or 1,(view.align==2 or view.align==3) and view.align or 1
end
-- The one fixed-places rule (containers, layout and controller share it).
-- Across the whole list, n1 counts the player part ("both" included), n2 the
-- target entries. Fixed: keepSlots, showMissing (bar or any spell), or a
-- column that mixes both parts (vertical on one line, or one icon per
-- line). Ordered: fixed on one line (or one icon per line). A horizontal
-- mixed row on one line is fixed and ordered when start or end aligned and
-- split (third value, compact) when centered.
function L.AuraParts(entries)
    local n1,n2=0,0
    for i=1,#entries do if entries[i].unit=="target" then n2=n2+1 else n1=n1+1 end end
    return n1,n2
end
function L.FixedAuras(view,entries)
    local n1,n2=L.AuraParts(entries)
    local _,_,_,per,vertical,_,align=L.Metrics(view)
    local n=n1+n2
    local centered=view.kind==2 and view.centerFirst==true and align==1
    local fixed=view.keepSlots==true or view.showMissing==true or centered
    if not fixed then
        for i=1,#entries do
            if entries[i].timer and C.AuraTimers.Wants(entries[i],view) then fixed=true;break end
        end
    end
    for i=1,#entries do
        local ov=entries[i].ov
        if ov and ov.showMissing==true then fixed=true end
    end
    local line,split=n<=per,false
    if not fixed and n1>0 and n2>0 then
        if vertical then fixed=line
        elseif per==1 then fixed=true
        elseif line then split=align==1;fixed=not split end
    end
    return fixed,fixed and (line or per==1 or centered),split
end

-- Strict globals from here on: the runtime files may not create any.
GetNumTotemSlots=function() return 0 end
GetTotemInfo=function() return false,"",0,0,0,1,0 end
GetTotemDuration=function() end
setmetatable(_G,{__newindex=function(_,key) error("global write: "..tostring(key),2) end})
LoadRuntime("GlowLines.lua")
LoadRuntime("AuraGlows.lua")
LoadRuntime("AuraLooks.lua")
LoadRuntime("StackColors.lua")
-- The text levels (TextLevel) the buttons share with the cooldown icons.
LoadRuntime("IconFrames.lua")
LoadRuntime("TrackingBars.lua")
LoadRuntime("AuraButtons.lua")
LoadRuntime("AuraPlaceholders.lua")
LoadRuntime("AuraTimers.lua")
LoadRuntime("AuraContainers.lua")
LoadRuntime("Auras.lua")
LoadRuntime("AuraRecipients.lua")
LoadRuntime("ReadyPulse.lua")
LoadRuntime("Alerts.lua")
local A,Alerts=C.Auras,C.Alerts
assert(A and Alerts,"exports")
for _,name in ipairs({"Sync","SyncOverlays","Restyle","TargetChanged","TargetReaction","OverlayShown","SetBarMouse","FlushPending",
    "Release","ReleaseAll","SetPreview"}) do
    assert(type(A[name])=="function","C.Auras."..name)
end
assert(type(A.pending)=="table","C.Auras.pending")
for _,name in ipairs({"Ready","SyncAuraSounds","ReleaseAll","Play"}) do assert(type(Alerts[name])=="function","C.Alerts."..name) end

-- Static rules on the source text.
-- Scripts per file: the kit sensors of buttons built inside initializeFrame
-- and the sensors every batch button gets there (wake, kit; AuraButtons.lua),
-- and the watchers beside kit containers. Priority needs no script.
local SCRIPTS={["AuraGlows.lua"]=0,["AuraButtons.lua"]=4,["AuraContainers.lua"]=2,["Auras.lua"]=0,["Alerts.lua"]=0}
for _,file in ipairs({"AuraGlows.lua","AuraButtons.lua","AuraContainers.lua","Auras.lua","Alerts.lua"}) do
    local handle=assert(io.open(root.."/MSUF_Suite_CooldownManager/"..file,"rb"))
    local text=handle:read("*a")
    handle:close()
    local header=text:gsub("\r",""):match("^([^\n]*\n[^\n]*\n[^\n]*)\n")
    assert(header=="local _, P = ...\nlocal NS, S = P.NS, P.Suite\nlocal C = P.CDM",file.." header")
    -- No event registration of its own: no Lua runs per UNIT_AURA.
    for _,word in ipairs({"pcall","loadstring","setfenv","hooksecurefunc","HookScript","OnUpdate",
        "RegisterEvent","RegisterUnitEvent","NewTicker","SetAuraBorder","SetAuraSymbol","Cl".."aude","Anth".."ropic"}) do
        assert(not text:find(word,1,true),file.." must not contain "..word)
    end
    -- Stack counts, bar values and shown states stay in C: nothing reads
    -- them back (no Lua comparison of a secret count can exist).
    for _,word in ipairs({":GetValue(",":GetText(",":IsShown(",":IsVisible(",".applications",":GetApplication",
        ":GetMinMaxValues("}) do
        assert(not text:find(word,1,true),file.." must not read "..word)
    end
    -- Scripts: kit sensors and their watchers only (OnShow/OnHide on our own frames).
    local scripts=0
    for key in text:gmatch(":SetScript%(\"(%a+)\"") do
        assert(SCRIPTS[file]>0 and (key=="OnShow" or key=="OnHide"),file..": script "..key)
        scripts=scripts+1
    end
    assert(scripts==SCRIPTS[file] and select(2,text:gsub(":SetScript%(",""))==scripts,
        file..": only the sensor and watcher scripts")
end

------------------------------------------------------------------ views and entries
local rules=NS.SuiteCatalog.cooldownManager.rules
-- Slots the aura layer serves: four cooldown bars (overlays), Buffs (icons),
-- Buff bars, then six custom bars of any kind.
local ORDER={"ess","uti","def","ext","buf","bar","c1","c2","c3","c4","c5","c6"}
assert(#CDM.SLOTS==#ORDER,"twelve slots")
for i,key in ipairs(ORDER) do assert(CDM.SLOTS[i].key==key and CDM.SLOT_INDEX[key]==i,"slot order at "..key) end
for i=1,4 do assert(CDM.SLOTS[i].kind==1 and CDM.SLOTS[i].builtin,"built-in cooldown bar "..ORDER[i]) end
assert(CDM.SLOTS[5].kind==2 and CDM.SLOTS[6].kind==3,"Buffs are icons, Buff bars are bars")
assert(CDM.KEYS.def.showAura and CDM.KEYS.ext.showAura and not CDM.KEYS.def.keepSlots,"new cooldown bars carry the overlay switch only")
assert(CDM.KEYS.bar.grow and rules[CDM.KEYS.bar.grow].default==1,"Buff bars carry a grow rule, Down by default")
for _,slot in ipairs(ORDER) do
    for _,suffix in ipairs({"layer","cdLayer","stackLayer"}) do
        local rule=assert(rules[CDM.KEYS[slot][suffix]],slot.." has no "..suffix)
        assert(rule.default==-1 and rule.max==30,slot.." lacks Auto or the top layer for "..suffix)
    end
end
local function View(slot,kind)
    local view={key=slot,index=CDM.SLOT_INDEX[slot],kind=kind,builtin=slot:sub(1,1)~="c",title=slot,
        styleGen=1,layoutGen=1,behaviorGen=1}
    for suffix,key in pairs(CDM.KEYS[slot]) do view[suffix]=rules[key].default end
    view.on,view.kind=true,kind
    view.borderR,view.borderG,view.borderB=S.RGB(view.borderColor or "000000")
    if view.barColor then view.barR,view.barG,view.barB=S.RGB(view.barColor) end
    return view
end
local function Set(...) local set={} for i=1,select("#",...) do set[select(i,...)]=true end return set end
local function Aura(slot,key,src,unit,ids,extra)
    local e={key=key,src=src,id=tonumber(key:sub(2)),family=2,unit=unit,slot=slot,ov=C.EMPTY,auraIDs=ids,
        texture=500000+tonumber(key:sub(2)),name="Aura "..key,selfAura=unit=="player",hasAura=true,linked=C.EMPTY}
    if extra then for k,v in pairs(extra) do e[k]=v end end
    return e
end
local function Plan(slot,kind,entries)
    local timed=false
    for i,e in ipairs(entries) do e.index=i;C.AuraTimers.Classify(e);timed=timed or e.timer end
    local recipients=false
    for _,entry in ipairs(entries) do recipients=recipients or entry.unit=="group" end
    C.plans[slot]={slot=slot,kind=kind,entries=entries,gen=1,hasTimers=timed,hasRecipients=recipients}
    return C.plans[slot]
end
local function Count(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
local function Live(slot,unit,over)
    -- the newest container of a bar/unit that is enabled, found through the fakes
    local bar=C.bars[slot]
    local parent=over and bar.frame or bar.auraHost
    local found
    for _,c in ipairs(containers) do
        local s=R[c]
        if s.parent==parent and s.enabled and s.unit==unit and s.shown~=false then found=c end
    end
    return found
end
local function LogCount(c,name,key)
    local n=0
    for _,row in ipairs(R[c].log) do if row[1]==name and (key==nil or row[2]==key) then n=n+1 end end
    return n
end
local function Buttons(c,key)
    local s=R[c]
    local g=s.groups[key] or s.slots[key]
    return g and g.buttons or {}
end
-- The one button a group or slot shows (the newest of a group's batch).
local function Acquired(c,key)
    local list=Buttons(c,key)
    return list[#list]
end
-- Every point of every container ever made names its own bar's frame (the
-- aura host, or the bar frame for overlays): never another container (Blizzard
-- forbids anchoring one AuraContainer to another) or any Blizzard object.
local function OwnAnchors(label)
    local own={}
    for _,bar in pairs(C.bars) do
        own[bar.frame]=true
        if bar.auraHost then own[bar.auraHost]=true end
    end
    for _,c in ipairs(containers) do
        local s=R[c]
        for _,p in ipairs(s.points) do
            local rel=p[2]
            assert(own[rel] and rel==s.parent and not R[rel].container and not R[rel].button,
                label..": a container anchors to its own bar only")
        end
    end
end

------------------------------------------------------------------ compact aura icon bar
C.views.buf=View("buf",2)
local buf=C.views.buf
assert(buf.grow==1 and buf.perRow==10 and buf.size==30 and buf.height==90 and buf.spacing==2
    and buf.pandemic==true and buf.cdText==true,"Buffs defaults: 30 px at 10:9, ten per row, growing down")
local e1=Aura("buf","b11","b","player",Set(1001,1002,1003,1004))
local e2=Aura("buf","a2001","a","player",Set(2001))
local e3=Aura("buf","b12","b","target",Set(3001,3002))
local e4=Aura("buf","d4001","d","target",Set(4001))
Plan("buf",2,{e1,e2,e3,e4})
A.Sync("buf")
assert(#containers==2,"one container per unit")
local pc,tc=Live("buf","player"),Live("buf","target")
assert(pc and tc and pc~=tc,"player and target containers")
local ps,ts=R[pc],R[tc]
assert(ps.editPreview==false and ts.editPreview==false,"12.1.5: Edit Mode preview switched off")
assert(ps.order[1]=="g1" and ps.order[2]=="g2" and #ps.order==2,"player groups per entry")
assert(ps.groups.g1.filter=="HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY" and ps.groups.g2.filter=="HELPFUL|INCLUDE_NAME_PLATE_ONLY","player filters by entry type")
assert(ts.groups.g1.filter=="HARMFUL|PLAYER" and ts.groups.g2.filter=="HARMFUL|PLAYER","target filters")
local inc=ps.groups.g1.cand.includeSpellIDs
assert(Count(inc)==4 and inc[1001] and inc[1004],"Blizzard entry includes all its IDs")
assert(ps.groups.g2.cand.includeSpellIDs[2001] and Count(ps.groups.g2.cand.includeSpellIDs)==1)
assert(ts.groups.g1.cand.includeSpellIDs[3002] and ts.groups.g2.cand.includeSpellIDs[4001])
assert(ps.groups.g1.layout.layoutIndex==1 and ps.groups.g2.layout.layoutIndex==2,"layoutIndex = entry index")
assert(ts.groups.g1.layout.layoutIndex==3 and ts.groups.g2.layout.layoutIndex==4)
local layout=ps.groups.g1.layout
assert(layout.elementWidth==30 and layout.elementHeight==27 and layout.elementSpacing==0 and layout.groupSpacing==2
    and layout.groupLineSpacing==2,"one-frame groups spaced by groupSpacing, 10:9 elements")
assert(ps.groups.g1.max==1)
assert(ps.groups.g1.sort==AuraContainerSortMethod.ExpirationOnly,"native selection prefers timed buffs over permanent linked talents")
-- growth Down, centered: flow from the top-left
assert(ps.flow.axis==0 and ps.flow.anchor=="TOPLEFT" and ps.flow.h==1 and ps.flow.v==-1,"flow down/right")
assert(math.abs(ps.flow.line-(10*30+9*2))<.1,"ten icons per line")
local host=C.bars.buf.auraHost
local pp,tp=ps.points[1],ts.points[1]
-- Two buffs and two target debuffs fit one centered line of ten: a mixed
-- row stays compact and splits at the host's top center. The player
-- container ends there by its top right corner, the target container
-- starts there by its top left corner, one 2 px group gap apart (the gap
-- between two icons of one row); Blizzard sizes each container to its
-- shown auras, so both grow from the middle.
assert(Count(ps.slots)==0 and Count(ts.slots)==0,"a centered mixed row stays compact")
assert(pp[1]=="TOPRIGHT" and pp[2]==host and pp[3]=="TOP" and pp[4]==-1 and pp[5]==0,"player part ends at the center")
assert(tp[1]=="TOPLEFT" and tp[2]==host and tp[3]=="TOP" and tp[4]==1 and tp[5]==0,"target part starts at the center")
assert(tp[4]-pp[4]==layout.groupSpacing,"the two parts one group gap apart: no hole in the row")
assert(ts.flow.axis==0 and ts.flow.anchor=="TOPLEFT" and ts.flow.h==1 and ts.flow.v==-1 and ts.flow.line==ps.flow.line,
    "the target container flows like the player container")
assert(#ps.points==1 and #ts.points==1,"one anchor per container")
assert(ps.level==C.bars.buf.frame:GetFrameLevel()+4,"above host and cells")
-- growth Up flips flow and host point on the same containers; Down restores
local layoutCalls=LogCount(pc,"GroupLayout")
buf.grow=2;buf.layoutGen=2
A.Sync("buf")
assert(Live("buf","player")==pc and Live("buf","target")==tc and #containers==2,"growth is a container write, not a rebuild")
assert(ps.flow.anchor=="BOTTOMLEFT" and ps.flow.v==1 and ps.flow.h==1,"flow up/right")
assert(ps.points[1][1]=="BOTTOMRIGHT" and ps.points[1][2]==host and ps.points[1][3]=="BOTTOM" and ps.points[1][4]==-1
    and ps.points[1][5]==0 and #ps.points==1,"player part ends at the bottom center")
assert(ts.points[1][1]=="BOTTOMLEFT" and ts.points[1][2]==host and ts.points[1][3]=="BOTTOM" and ts.points[1][4]==1
    and ts.points[1][5]==0 and #ts.points==1 and ts.flow.anchor=="BOTTOMLEFT","target part starts at the bottom center")
assert(LogCount(pc,"GroupLayout")==layoutCalls,"same element size: no group layout writes")
buf.grow=1;buf.layoutGen=3
A.Sync("buf")
assert(ps.flow.anchor=="TOPLEFT" and ps.flow.v==-1 and ps.points[1][1]=="TOPRIGHT" and ps.points[1][3]=="TOP"
    and ps.points[1][4]==-1 and ts.points[1][1]=="TOPLEFT" and ts.points[1][2]==host and ts.points[1][3]=="TOP"
    and ts.points[1][4]==1 and #ps.points==1 and #ts.points==1,"back to growing down")
assert(ps.unit=="player" and ts.unit=="target" and ps.enabled and ts.enabled)
OwnAnchors("compact centered row")
-- buttons: Blizzard makes ten per group; the one it shows is styled and
-- bound, the other nine stay bare with one sensor each
local buttons=Buttons(pc,"g1")
assert(#buttons==10,"a group creates ten buttons")
for i=1,9 do
    local s=R[buttons[i]]
    local kids=s.kids or {}
    assert(next(s.bind)==nil and #kids==1 and R[kids[1]].kind=="Frame" and R[kids[1]].scripts.OnShow~=nil,
        "button "..i.." of the batch was built although Blizzard never shows it")
end
buttons[1]=buttons[10]
local b1=R[buttons[1]]
assert(b1.sealed and b1.bind.icon and b1.bind.cooldown and b1.bind.text and b1.bind.count and b1.bind.pandemic==1,"bindings")
assert(b1.bind.textOpts.binding,"duration text through a binding template")
local binding=b1.bind.textOpts.binding
assert(binding.calls.SetFormatter and binding.calls.SetZeroDurationText=="" and binding.calls.SetExpiredText==""
    and binding.calls.SetUpdateInterval==.1 and binding.calls.SetEnabled==true,"binding fallbacks")
assert(Args(buttons[1],"SetSize")[1]==30 and Args(buttons[1],"SetSize")[2]==27 and Args(buttons[1],"SetMouseClickEnabled")[1]==false
    and Args(buttons[1],"SetMouseMotionEnabled")[1]==false,"compact button size and mouse")
local cd=b1.bind.cooldown
assert(Args(cd,"SetReverse")[1]==true and math.abs(Args(cd,"SetSwipeColor")[4]-.6)<1e-9,"reverse swipe at swipeAlpha")
assert(Args(cd,"SetHideCountdownNumbers")[1]==true,"text comes from the binding")
local shared=R[Acquired(pc,"g2")].bind.textOpts
assert(shared==b1.bind.textOpts,"one template per threshold, shared")

-- retarget: at once, target containers only, no timer. UpdateAllAuras only
-- marks the container dirty, so repeats within a frame still parse once.
local before=ts.updates
local sets=LogCount(tc,"SetEnabled")
A.TargetChanged()
assert(timerCount==0,"no next-frame refresh")
assert(ts.updates==before+1 and ps.updates==0,"one UpdateAllAuras per target container per call")
A.TargetChanged();A.TargetChanged()
assert(timerCount==0 and ts.updates==before+3 and ps.updates==0 and LogCount(tc,"SetEnabled")==sets,
    "every retarget tells each running target container once, no enable call")

------------------------------------------------------------------ in-place content changes
local adds=ps.adds+ts.adds
local e2b=Aura("buf","a2002","a","player",Set(2002))
Plan("buf",2,{e1,e2b,e3,e4})
A.Sync("buf")
assert(#containers==2 and ps.adds+ts.adds==adds,"new spell reuses the group")
assert(ps.groups.g2.cand.includeSpellIDs[2002] and not ps.groups.g2.cand.includeSpellIDs[2001],"candidate filters updated")
-- both filter and spell list change: spell list first
local e2c=Aura("buf","b13","b","player",Set(1301))
Plan("buf",2,{e1,e2c,e3,e4})
local mark=#ps.log
A.Sync("buf")
local candAt,filterAt
for i=mark+1,#ps.log do
    local row=ps.log[i]
    if row[2]=="g2" and row[1]=="GroupCandidates" then candAt=i end
    if row[2]=="g2" and row[1]=="GroupFilter" then filterAt=i end
end
assert(candAt and filterAt and candAt<filterAt,"spell list before filter string")
assert(ps.groups.g2.filter=="HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY")
-- an entry leaves: its group is switched off, then back on
Plan("buf",2,{e1,e2c,e3})
A.Sync("buf")
assert(ts.groups.g2.enabled==false and LogCount(tc,"GroupEnabled","g2")==1,"12.1.5: surplus group disabled")
Plan("buf",2,{e1,e2c,e3,e4})
A.Sync("buf")
assert(ts.groups.g2.enabled==true and ts.adds==2,"re-enabled, never re-added")

------------------------------------------------------------------ combat
COMBAT=true
local e5=Aura("buf","a2003","a","player",Set(2003))
Plan("buf",2,{e1,e2c,e5,e3,e4})
local addsBefore=ps.adds
A.Sync("buf")
A.Restyle("buf")
assert(ps.adds==addsBefore and A.pending.buf==true,"no structural work in combat")
A.FlushPending()
assert(A.pending.buf==true,"flush waits for combat to end")
COMBAT=false
A.FlushPending()
assert(A.pending.buf==nil and ps.adds==addsBefore+1 and ps.groups.g3,"pending sync after combat")
assert(ps.groups.g3.cand.includeSpellIDs[2003])
-- five entries still fit one centered line: still split at the center
assert(#ts.points==1 and ts.points[1][1]=="TOPLEFT" and ts.points[1][2]==host and ts.points[1][3]=="TOP"
    and ts.points[1][4]==1 and ts.points[1][5]==0 and #ps.points==1 and ps.points[1][1]=="TOPRIGHT"
    and ps.points[1][2]==host and ps.points[1][4]==-1,"five entries: still split at the center")

------------------------------------------------------------------ restyle in place
local icon1=b1.bind.icon
local coordCalls=Calls(icon1,"SetTexCoord")
buf.zoom,buf.styleGen,buf.showIconBorder=20,2,true
A.Restyle("buf")
assert(#containers==2,"restyle keeps containers")
assert(Calls(icon1,"SetTexCoord")==coordCalls+1,"sealed button restyled while accessible")
local coords=Args(icon1,"SetTexCoord")
assert(math.abs(coords[1]-.1)<1e-9 and math.abs(coords[2]-.9)<1e-9,"zoom crop")
-- The full 30x27 artwork keeps its aspect behind the one-pixel overlay.
local v=.8*27/30
assert(math.abs(coords[3]-(.5-v/2))<1e-9 and math.abs(coords[4]-(.5+v/2))<1e-9,"flat icons keep the art's aspect")
-- per-spell choices on a live button: swipe mode and warning threshold
e1.ov={swipe=3,threshold=4}
A.Sync("buf")
assert(Args(cd,"SetDrawSwipe")[1]==false,"per-spell hidden swipe")
assert(b1.bind.textBinds==2 and b1.bind.textOpts~=shared,"per-spell threshold rebinds the text")
local points=b1.bind.textOpts.binding.calls.SetFormatter.points
assert(points[1].format:find("|cff",1,true) and points[2].threshold==4,"threshold breakpoints")
-- MSUF's icon skin (view.skin from Settings.ReadViews, painted through
-- HostBridge): part of the look, so it restyles the open buttons in place
-- with no new container (it is not part of RegionSet); the button is the
-- owner and an icon fills it (no anchor, no border edges); an unchanged
-- restyle and a button that never showed a skin never call MSUF.
do
    local HB=NS.HostBridge
    local paint=HB.PaintIconSkin
    local painted={}
    HB.PaintIconSkin=function(owner,look,w,h,anchor,clip)
        painted[#painted+1]={owner=owner,look=look,w=w,h=h,anchor=anchor,clip=clip}
        return look~=nil
    end
    local count=#containers
    A.Restyle("buf")
    assert(#painted==0,"buttons without a skin called MSUF")
    local skin={signature="K:SHADOW1"}
    buf.skin=skin;buf.styleGen=buf.styleGen+1
    A.Restyle("buf")
    assert(#containers==count,"a skin must restyle in place, never build a container")
    assert(#painted>0,"the open buttons did not take the skin")
    for _,call in ipairs(painted) do
        assert(R[call.owner] and R[call.owner].button and call.look==skin and call.anchor==nil and call.w>0 and call.h>0,
            "the skin goes on the aura button, which its icon fills")
        assert(not call.clip,"a button over an empty cell draws its whole skin")
    end
    -- The icon fills the button: Style placed it with no inset (bw 0).
    local points=R[icon1].points
    local point=points[#points]
    assert(point and point[4]==0 and point[5]==0,"under a skin the icon fills the button")
    local before=#painted
    A.Restyle("buf")
    assert(#painted==before,"an unchanged restyle repainted the skin")
    buf.skin=nil;buf.styleGen=buf.styleGen+1
    A.Restyle("buf")
    assert(#painted>before and painted[#painted].look==nil,"No skin hides it once")
    before=#painted
    buf.styleGen=buf.styleGen+1
    A.Restyle("buf")
    assert(#painted==before,"a hidden skin is not asked again")
    buf.showIconBorder, buf.zoom = false, 8
    A.Restyle("buf")
    local borderless = R[icon1].points[#R[icon1].points]
    assert(borderless[4] == 0 and borderless[5] == 0 and #containers == count,
        "the buff should fill its button without rebuilding its native container")
    local crop = Args(icon1,"SetTexCoord")
    assert(math.abs(crop[1] - .08) < 1e-9 and math.abs(crop[2] - .92) < 1e-9,
        "default borderless buffs should crop off the artwork rim")
    buf.zoom = 6
    A.Restyle("buf")
    assert(Args(icon1,"SetTexCoord")[1] < .08 and #containers == count, "lower zoom must reveal more buff art in place")
    buf.showIconBorder, buf.zoom = true, 20
    A.Restyle("buf")
    local bordered = R[icon1].points[#R[icon1].points]
    assert(bordered[4] == 0 and bordered[5] == 0, "an overlay border shrank the buff art")
    local swipe = R[cd].points
    assert(#swipe == 2 and swipe[1][4] == 1 and swipe[2][4] == -1, "the swipe covered the buff border")
    HB.PaintIconSkin=paint
    -- MSUF's icon shape: a mask is part of a button's regions, so a shape
    -- builds its own containers and their buttons take it at creation, over
    -- the icon and the swipe; a square bar never asks MSUF.
    local apply=HB.ApplyIconShape
    local shapes={}
    HB.ApplyIconShape=function(owner,shape,anchor,cooldowns,...)
        shapes[#shapes+1]={owner=owner,shape=shape,anchor=anchor,cooldowns=cooldowns,first=(...)}
        return shape
    end
    local built=#containers
    buf.shape="CIRCLE";buf.styleGen=buf.styleGen+1
    A.Sync("buf")
    RunTimers()
    assert(#containers>built,"a shape must build its own containers")
    assert(#shapes>0,"the new buttons did not take the shape")
    for _,call in ipairs(shapes) do
        assert(call.shape=="CIRCLE" and R[call.owner].button and call.anchor==call.first and call.cooldowns
            and call.cooldowns[1],"the shape goes over the icon and the swipe of an aura button")
    end
    buf.shape=nil;buf.styleGen=buf.styleGen+1
    A.Sync("buf")
    RunTimers()
    -- The bar's border texture (view.borderArt; Core/ShapeArt.lua on a recording MSUF painter): restyled in place,
    -- the icon moves in by the band's line and the edges go; the active color tints it; an unchanged restyle asks
    -- MSUF nothing. The later sections read the painter too.
    local painter={made={},applied=0}
    HB.Painter,HB.BorderStyles=painter,function() return painter end
    function painter.Resolve(key) return "art:"..key end
    function painter.Placement(key) return key=="SHADOW" and "inner" or "outer" end
    function painter.EdgeSize(_,thickness) return thickness*8 end
    function painter.Create(owner,layer,sublevel,texture)
        local pieces={owner=owner,sublevel=sublevel}
        for i=1,8 do pieces[i]=owner:CreateTexture(nil,layer,nil,sublevel);pieces[i]:SetTexture(texture) end
        painter.made[#painter.made+1]=pieces
        return pieces
    end
    function painter.SetTexture(pieces,texture) for i=1,8 do pieces[i]:SetTexture(texture) end end
    function painter.Apply(pieces,target,_,_,_,r,g,b,a)
        assert(target==pieces.owner or target==R[pieces.owner].parent,"a border belongs to its owner or a frame on it")
        pieces.target=target
        painter.applied=painter.applied+1
        for i=1,8 do pieces[i]:Show() end
        pieces.shown,pieces.color=true,("%d %d %d %.1f"):format(r*255,g*255,b*255,a)
    end
    function painter.Hide(pieces) for i=1,8 do pieces[i]:Hide() end pieces.shown=false end
    -- The color of the border a frame shows, or nil.
    function painter.On(owner)
        for _,pieces in ipairs(painter.made) do if pieces.target==owner and pieces.shown then return pieces.color end end
    end
    local open=#containers
    local button=Acquired(Live("buf","player"),"g1")
    buf.borderArt=NS.ShapeArt.BorderLook("LSM:Frame",1,"RECTANGLE");buf.styleGen=buf.styleGen+1
    A.Restyle("buf")
    local art=R[R[button].bind.icon].points[1]
    assert(#containers==open and painter.On(button)=="0 0 0 1.0","a border texture must restyle the open buttons in place")
    assert(art[4]==3 and art[5]==-3,"the icon must move in by the band's line")
    for _,kid in ipairs(R[button].kids) do
        assert(not (R[kid].kind=="Texture" and R[kid].shown and R[kid].args.SetColorTexture),"a solid edge stayed under the texture")
    end
    local applied=painter.applied
    A.Restyle("buf")
    assert(painter.applied==applied,"an unchanged restyle painted the border again")
    local ov=e1.ov
    C.lookChoices=true -- the settings read: an entry chose a look
    e1.ov={activeBorder="ff0000"}
    A.Sync("buf")
    assert(painter.On(button)=="255 0 0 1.0","the active color must tint the border texture")
    e1.ov=ov
    A.Sync("buf")
    assert(painter.On(button)=="0 0 0 1.0","without a choice the bar's color must come back")
    C.lookChoices=nil
    -- A shade on a shaped icon is cut to it, so its pieces are made with the button.
    buf.borderArt,buf.shape=nil,"ROUNDED";buf.styleGen=buf.styleGen+1
    A.Sync("buf")
    RunTimers()
    open,shapes=#containers,{}
    buf.borderArt=NS.ShapeArt.BorderLook("SHADOW",1,"ROUNDED");buf.styleGen=buf.styleGen+1
    A.Sync("buf")
    RunTimers()
    button=Acquired(Live("buf","player"),"g1")
    local cut
    for _,call in ipairs(shapes) do cut=cut or call.owner==button and call.shape=="ROUNDED" and R[call.first].args.SetTexture[1]=="art:SHADOW" end
    assert(#containers>open and painter.On(button) and cut,"a shade must come with new buttons, cut to their shape")
    buf.borderArt,buf.shape=nil,nil;buf.styleGen=buf.styleGen+1
    A.Sync("buf")
    RunTimers()
    HB.ApplyIconShape=apply
end
-- sealed buttons (auras secret): no touch, replaced after the debounce
ACCESS=Secret()
buf.zoom=24;buf.styleGen=3
local count=#containers
A.Restyle("buf")
assert(#containers==count and A.pending.buf==true and timerCount==1,"secret context: debounced rebuild")
RunTimers()
assert(#containers==count+2,"rebuilt with the new look")
assert(R[pc].enabled==false and R[tc].enabled==false,"old containers retired")
pc,tc=Live("buf","player"),Live("buf","target")
ps,ts=R[pc],R[tc]
assert(#ts.points==1 and ts.points[1][1]=="TOPLEFT" and ts.points[1][2]==host and ts.points[1][4]==1
    and #ps.points==1 and ps.points[1][1]=="TOPRIGHT" and ps.points[1][2]==host and ps.points[1][4]==-1,
    "a rebuilt pair splits at the center again")
local nb=R[Acquired(pc,"g1")]
local ncoords=Args(nb.bind.icon,"SetTexCoord")
assert(math.abs(ncoords[1]-.12)<1e-9,"new container carries the new look")
-- Its buttons refused while auras are plain, so the new container builds
-- every button of a batch in initializeFrame.
for _,b in ipairs(Buttons(pc,"g1")) do assert(R[b].bind.icon,"a refusing container's batch was left bare") end
ACCESS=true
-- auras secret (M+ key, PvP match; a secret predicate counts as secret):
-- the structure stays current, the look waits for the auras to open, and
-- no container is created or timer armed (a container is never freed)
AURAS_SECRET=Secret()
buf.zoom=8;buf.styleGen=4
count=#containers
local armed=timerCount
local liveP=pc
A.Restyle("buf")
assert(A.pending.buf==true and #containers==count and timerCount==armed,"secret: deferred, no replacement, no timer")
A.FlushPending()
assert(A.pending.buf==true and #containers==count and Live("buf","player")==liveP,"still secret after combat: still waiting")
AURAS_SECRET=true
buf.zoom=10;buf.styleGen=5
A.Restyle("buf")
assert(A.pending.buf==true and #containers==count and timerCount==armed,"plain secret flag: same")
-- a binding change while secret takes pooled containers: toggling never
-- creates more than one new set, and the pool never drops one
buf.pandemic=false
A.Sync("buf")
assert(#containers==count+2 and Live("buf","player")~=liveP,"new binding set: one new pair")
for _=1,6 do
    buf.pandemic=not buf.pandemic
    A.Sync("buf")
end
assert(#containers==count+2 and buf.pandemic==false,"toggling reuses the pool")
buf.pandemic=true
A.Sync("buf")
assert(Live("buf","player")==liveP and #containers==count+2,"the pooled pair comes back")
AURAS_SECRET=false
A.FlushPending()
assert(A.pending.buf==nil and #containers==count+2,"auras open: restyled in place")
ncoords=Args(nb.bind.icon,"SetTexCoord")
assert(math.abs(ncoords[1]-(.08+.02/6))<1e-9,"the waiting look applied to the live buttons")

------------------------------------------------------------------ fixed places, missing buffs, pool reuse
count=#containers
local compactP,compactT=pc,tc
buf.keepSlots=true
A.Sync("buf")
assert(#containers==count+2,"fixed mode uses slot containers")
assert(R[compactP].enabled==false and R[compactP].shown==false,"compact containers retired: disabled and hidden")
local fp=Live("buf","player")
local fs=R[fp]
assert(fs.order[1]=="s1" and fs.slots.s1 and Count(fs.groups)==0,"one slot per entry")
local slotButton=R[Acquired(fp,"s1")]
assert(slotButton.allPoints==C.bars.buf.cells[1],"slot follows the entry's cell")
assert(not slotButton.args.SetSize,"slot size comes from the cell")
assert(R[Acquired(fp,"s3")].allPoints==C.bars.buf.cells[3],"third entry (a2003) on cell 3")
local ft=Live("buf","target")
assert(R[Acquired(ft,"s1")].allPoints==C.bars.buf.cells[4],"target entries keep their plan cells")
assert(R[ft].slots.s1.filter=="HARMFUL|PLAYER")
-- no placeholders without showMissing
local function Holder(cell)
    local found
    for obj,s in pairs(R) do if s.parent==cell and s.kind=="Texture" and s.shown and s.args.SetTexture then found=obj end end
    return found
end
assert(not Holder(C.bars.buf.cells[1]),"no placeholder unless missing buffs are shown")
buf.showMissing=true
A.Sync("buf")
local ph=Holder(C.bars.buf.cells[2])
assert(ph and Args(ph,"SetDesaturated")[1]==true and Args(ph,"SetTexture")[1]==e2c.texture,"dimmed placeholder")
-- Square bordered missing-buff placeholders draw their 4 matching edges directly on cell
-- ("BACKGROUND", 2) above h.icon and hide them when borderless, unheld, or when no hostile target is eligible.
do
    local function ShownEdges(cell)
        local n = 0
        for _, s in pairs(R) do
            if s.parent == cell and s.kind == "Texture" and s.shown and s.args.SetColorTexture then n = n + 1 end
        end
        return n
    end
    local cell2, cell4 = C.bars.buf.cells[2], C.bars.buf.cells[4]
    local prevBorder, prevShow = buf.border, buf.showIconBorder
    buf.showIconBorder, buf.border = true, 2
    buf.styleGen = buf.styleGen + 1
    A.Sync("buf")
    assert(ShownEdges(cell2) == 4, "square bordered missing buff placeholder must show 4 matching edges")
    local painter = NS.HostBridge.Painter
    buf.borderArt = NS.ShapeArt.BorderLook("LSM:Frame", 1, "RECTANGLE")
    buf.styleGen = buf.styleGen + 1
    A.Sync("buf")
    assert(ShownEdges(cell2) == 0 and painter.On(cell2), "a placeholder must show the bar's border texture instead of its edges")
    -- Target missingGlow placeholder must hide its border edges without an eligible hostile target
    -- and show/hide them live as TargetMissingChanged transitions.
    local e4 = C.plans.buf.entries[4]
    local prevOv, prevAttack, prevDead = e4.ov, _G.UnitCanAttack, _G.UnitIsDeadOrGhost
    local canAttack, targetDead = false, false
    rawset(_G, "UnitCanAttack", function() return canAttack end)
    rawset(_G, "UnitIsDeadOrGhost", function() return targetDead end)
    e4.ov = { missingGlow = true }
    A.Sync("buf")
    assert(ShownEdges(cell4) == 0, "target missingGlow placeholder must hide border edges without an eligible hostile target")
    assert(not painter.On(cell4), "target missingGlow placeholder must hide its border texture without a hostile target")
    canAttack, targetDead = true, false
    C.AuraButtons.TargetMissingChanged()
    assert(painter.On(cell4), "target missingGlow placeholder must show its border texture for a live hostile target")
    buf.borderArt = nil
    buf.styleGen = buf.styleGen + 1
    A.Sync("buf")
    assert(not painter.On(cell2) and not painter.On(cell4), "Solid must take the border texture off the placeholders")
    assert(ShownEdges(cell4) == 4, "target missingGlow placeholder must show 4 border edges for a live hostile target")
    targetDead = true
    C.AuraButtons.TargetMissingChanged()
    assert(ShownEdges(cell4) == 0, "target missingGlow placeholder must hide border edges when the target dies")
    e4.ov = prevOv
    rawset(_G, "UnitCanAttack", prevAttack)
    rawset(_G, "UnitIsDeadOrGhost", prevDead)
    buf.showIconBorder = false
    buf.styleGen = buf.styleGen + 1
    A.Sync("buf")
    assert(ShownEdges(cell2) == 0, "borderless placeholder must hide its border edges")
    buf.showIconBorder, buf.border = prevBorder ~= nil and prevShow or false, prevBorder
    buf.styleGen = buf.styleGen + 1
    A.Sync("buf")
end
-- The stand-in rule (static, settings only): a fixed slot clips its skin to
-- its icon exactly while its stand-in is held (showMissing), and the held
-- stand-in draws the bar's skin around its own icon (the shadow and frame
-- outside the slot's icon, once). Showing or hiding a stand-in, also in
-- combat, shows or hides its Suite frame and asks MSUF nothing.
do
    local HB=NS.HostBridge
    local paint=HB.PaintIconSkin
    local clips,looks,paints,calls={},{},{},0
    HB.PaintIconSkin=function(owner,look,w,h,anchor,clip)
        calls=calls+1
        paints[owner]=(paints[owner] or 0)+1
        clips[owner],looks[owner]=clip==true,look
        return look~=nil
    end
    -- The stand-in's skin: the shown frame over its cell that MSUF painted.
    local function StandIn(c)
        for owner,look in pairs(looks) do
            if look and R[owner] and R[owner].parent==c and R[owner].shown then return look end
        end
    end
    local function Painted(c)
        local n=0
        for owner,k in pairs(paints) do if R[owner] and R[owner].parent==c then n=n+k end end
        return n
    end
    buf.skin={signature="K:SHADOW1"};buf.styleGen=buf.styleGen+1
    C.AuraButtons.StandIns(true) -- the settings read: a bar decorates
    A.Sync("buf")
    local slot=Acquired(fp,"s1")
    local cell=L.Cell("buf",1)
    assert(clips[slot]==true and StandIn(cell)~=nil,"a slot over a held stand-in must clip its skin; the stand-in draws the rest")
    buf.showMissing=false
    A.Sync("buf")
    assert(clips[slot]==false,"without a stand-in the slot draws its whole skin")
    assert(StandIn(cell)==nil,"an unheld stand-in draws no skin")
    -- The preview's samples under the slots do not clip them (closing the
    -- preview then has nothing to undo, also while sealed buttons refuse).
    ACCESS=Secret()
    A.SetPreview(true)
    assert(clips[slot]==false and not A.pending.buf,"the preview must not clip a slot")
    ACCESS=true
    A.Sync("buf")
    assert(clips[slot]==false and not A.pending.buf,"a sync in the preview must not clip a slot either")
    ACCESS=Secret()
    A.SetPreview(false)
    ACCESS=true
    assert(clips[slot]==false and not A.pending.buf,"closing the preview has nothing to undo")
    -- The preview closed in combat hides the samples' skins without MSUF
    -- (their frames hide).
    A.SetPreview(true)
    assert(StandIn(cell)~=nil,"a sample under a skinned slot shows the bar's skin")
    local asked=calls
    COMBAT=true
    A.SetPreview(false)
    COMBAT=false
    assert(calls==asked and StandIn(cell)==nil,"closing the preview in combat must hide the samples' skins without MSUF")
    local repainted=Painted(cell)
    buf.showMissing=true
    A.Sync("buf")
    assert(clips[slot]==true,"the stand-in again")
    assert(StandIn(cell)~=nil and Painted(cell)==repainted,"a stand-in shown again must show its skin without a repaint")
    -- The documented limit (owner, 2026-10-18): while auras are secret (M+,
    -- PvP) sealed slots restyle only when auras open, and the stand-ins follow
    -- the rule at once. showMissing off: the stand-in's outer skin goes now,
    -- the sealed slot keeps its clipped skin until auras open.
    ACCESS=Secret()
    buf.showMissing=false
    A.Sync("buf")
    assert(A.pending.buf and clips[slot]==true and StandIn(cell)==nil,
        "the documented limit: a sealed slot keeps its clipped skin while its stand-in already follows the rule")
    ACCESS=true
    A.FlushPending()
    assert(not A.pending.buf and clips[slot]==false and StandIn(cell)==nil,"auras open: the slot draws its whole skin")
    -- A new look while sealed: the new outer skin around the old inner skin
    -- until auras open, then one look again.
    buf.showMissing=true
    A.Sync("buf")
    assert(clips[slot]==true and StandIn(cell)~=nil,"the stand-in again")
    local old,new=buf.skin,{signature="K:DARK2"}
    ACCESS=Secret()
    buf.skin=new;buf.styleGen=buf.styleGen+1
    A.Sync("buf")
    assert(A.pending.buf and looks[slot]==old and StandIn(cell)==new,
        "the documented limit: the new outer skin around the sealed slot's old inner skin")
    ACCESS=true
    A.FlushPending()
    assert(not A.pending.buf and looks[slot]==new and clips[slot]==true and StandIn(cell)==new,"auras open: one look again")
    -- No bar decorates any more: the stand-ins' skin frames are parked and
    -- Suite main's Hold and Unhold run, so the preview's samples (also closed
    -- in combat) touch no skin frame.
    local frame
    for owner in pairs(looks) do if R[owner] and R[owner].parent==cell then frame=owner end end
    buf.skin=nil;buf.styleGen=buf.styleGen+1
    C.AuraButtons.StandIns(false)
    A.Sync("buf")
    assert(frame and not R[frame].shown,"a parked stand-in skin frame is hidden")
    local touched=Calls(frame,"Hide")+Calls(frame,"Show")+Calls(frame,"SetShown")
    A.SetPreview(true)
    COMBAT=true
    A.SetPreview(false)
    COMBAT=false
    assert(Calls(frame,"Hide")+Calls(frame,"Show")+Calls(frame,"SetShown")==touched and not R[frame].shown,
        "without a skin the stand-ins must not touch their parked skin frames")
    -- Suite main's Hold and Unhold run then, never the skinned ones (a call
    -- hook names the functions by their line in AuraPlaceholders.lua).
    local kinds={}
    do
        local handle=assert(io.open(root.."/MSUF_Suite_CooldownManager/AuraPlaceholders.lua","rb"))
        local n=0
        for line in handle:read("*a"):gsub("\r\n","\n"):gmatch("([^\n]*)\n") do
            n=n+1
            if line:find("^local function HoldPlain%(") or line:find("^local function UnholdPlain%(") then
                kinds[n]="plain"
            elseif line:find("^local function HoldSkinned%(") or line:find("^local function UnholdSkinned%(") then
                kinds[n]="skinned"
            end
        end
        handle:close()
    end
    local ran={plain=0,skinned=0}
    debug.sethook(function()
        local info=debug.getinfo(2,"S")
        local kind=info and info.source:find("AuraPlaceholders.lua",1,true) and kinds[info.linedefined]
        if kind then ran[kind]=ran[kind]+1 end
    end,"c")
    A.Sync("buf")
    A.SetPreview(true)
    A.SetPreview(false)
    debug.sethook()
    assert(ran.plain>0 and ran.skinned==0,"without a skin on any bar the stand-ins must run Suite main's Hold and Unhold")
    -- A parked frame stays parked: once a bar decorates again (this one keeps
    -- no skin and no shape), its stand-in asks MSUF nothing.
    C.AuraButtons.StandIns(true)
    local asked=Painted(cell)
    A.Sync("buf")
    A.SetPreview(true)
    A.SetPreview(false)
    assert(Painted(cell)==asked,"a skinless bar's stand-in must not ask MSUF for its parked frame")
    C.AuraButtons.StandIns(false)
    HB.PaintIconSkin=paint
end
-- entry leaves a fixed bar: 12.1.5 switches its slot off
Plan("buf",2,{e1,e2c,e3,e4})
A.Sync("buf")
assert(fs.slots.s3.enabled==false,"slot switched off")
-- back to compact: the pooled compact containers come back; no stand-in is
-- held then, so none draws a skin
do
    local HB=NS.HostBridge
    local paint,skins=HB.PaintIconSkin,{}
    HB.PaintIconSkin=function(owner,look) skins[owner]=look return look~=nil end
    C.AuraButtons.StandIns(true)
    local function StandIn(c)
        for owner,look in pairs(skins) do
            if look and R[owner] and R[owner].parent==c and R[owner].shown then return look end
        end
    end
    buf.skin={signature="K:SHADOW1"};buf.styleGen=buf.styleGen+1
    A.Sync("buf")
    local kept=0
    for _,cell in ipairs(C.bars.buf.cells) do if StandIn(cell) then kept=kept+1 end end
    assert(kept>0,"a held stand-in under a skinned slot draws its skin")
    buf.keepSlots,buf.showMissing=false,false
    count=#containers
    A.Sync("buf")
    for _,cell in ipairs(C.bars.buf.cells) do assert(StandIn(cell)==nil,"no stand-in is held on a compact bar") end
    buf.skin=nil;buf.styleGen=buf.styleGen+1
    A.Sync("buf")
    C.AuraButtons.StandIns(false)
    HB.PaintIconSkin=paint
end
assert(#containers==count,"compact containers reused from the pool")
assert(R[compactP].enabled and R[compactP].shown and R[compactT].enabled,"reused containers enabled and shown")
assert(R[fp].enabled==false,"fixed containers retired")
assert(not Holder(C.bars.buf.cells[2]),"placeholders hidden again")

------------------------------------------------------------------ preview
A.SetPreview(true)
assert(R[compactP].shown==false,"compact containers step aside in the preview")
local sample=Holder(C.bars.buf.cells[1])
assert(sample and Args(sample,"SetDesaturated")[1]==false,"preview sample icon per entry")
A.SetPreview(false)
assert(R[compactP].shown==true and not Holder(C.bars.buf.cells[1]),"preview off restores")

------------------------------------------------------------------ buff bars (kind 3)
C.views.bar=View("bar",3)
local barView=C.views.bar
local k1=Aura("bar","b21","b","player",Set(2101))
local k2=Aura("bar","b22","b","player",Set(2201))
Plan("bar",3,{k1,k2})
count=#containers
A.Sync("bar")
assert(#containers==count+1,"player container only")
local bc=Live("bar","player")
local bs=R[bc]
local bb=R[Acquired(bc,"g1")]
assert(bb.bind.bar and bb.bind.barOpts.direction==1,"drain bar via RemainingTime")
assert(bb.bind.name and bb.bind.text and bb.bind.icon and bb.bind.count,"name, time, icon and stacks bound")
do
    local time,stacks=R[bb.bind.text].parent,R[bb.bind.count].parent
    local beforeTime,beforeStacks=R[time].level,R[stacks].level
    local owned=S.OwnedElementLevel
    S.OwnedElementLevel=function(layer,detail) return 100+layer*32+detail end
    for layer=1,30 do
        barView.cdLayer,barView.stackLayer=layer,31-layer
        barView.relook=(barView.relook or 0)+1
        A.Sync("bar")
        assert(R[time].level==100+layer*32+20 and R[stacks].level==100+(31-layer)*32+21,"Buff bar text layer "..layer)
    end
    barView.cdLayer,barView.stackLayer=-1,-1
    barView.relook=barView.relook+1
    A.Sync("bar")
    assert(R[time].level==beforeTime and R[stacks].level==beforeStacks,"Buff bar Auto did not restore both texts")
    S.OwnedElementLevel=owned
end
assert(not bb.bind.cooldown,"no swipe on bars")
assert(Args(Acquired(bc,"g1"),"SetSize")[1]==220 and Args(Acquired(bc,"g1"),"SetSize")[2]==20,"bar size")
assert(barView.grow==1,"Buff bars grow down by default")
assert(bs.flow.anchor=="TOPLEFT" and bs.flow.v==-1 and math.abs(bs.flow.line-220)<.1,"one bar per line, growing down")
assert(bs.points[1][1]=="TOP" and bs.points[1][2]==C.bars.bar.auraHost,"bars hang from the top edge")
barView.grow=2
A.Sync("bar")
assert(Live("bar","player")==bc and bs.flow.anchor=="BOTTOMLEFT" and bs.flow.v==1 and bs.points[1][1]=="BOTTOM","growing up in place")
barView.grow=1
A.Sync("bar")
assert(bs.flow.anchor=="TOPLEFT" and bs.points[1][1]=="TOP")
barView.barFill=2
A.Sync("bar")
local bc2=Live("bar","player")
assert(bc2~=bc and R[Acquired(bc2,"g1")].bind.barOpts.direction==0,"fill direction is a new binding set")
barView.barStacks, barView.barStackMax, barView.barStackEach, barView.barStackMarks = true, 8, false, "2,4,4,99"
k1.ov={stackGlow=3}
A.Sync("bar")
local stackContainer=Live("bar","player")
local stackButton=R[Acquired(stackContainer,"g1")]
assert(stackButton.bind.appBar and stackButton.bind.appOpts.maxApplications==8 and not stackButton.bind.bar,
    "stack-filled bars use one native application sink, never overwrite it with stack-glow or duration bindings")
assert(stackButton.bind.appBinds==1 and stackButton.bind.text and stackButton.bind.count)
local function ChildSensor(parent, slot)
    for _,candidate in ipairs(containers) do
        if R[candidate].parent==parent and R[candidate].slots[slot] then return candidate end
    end
end
local glowSensor=ChildSensor(Acquired(stackContainer,"g1"),"stack")
assert(glowSensor and #R[glowSensor].points==0,"stack glow owns an unanchored child aura container")
-- Blizzard's containers start disabled: a child sensor that is never
-- enabled registers no UNIT_AURA and parses nothing, so its glow never shows.
assert(R[glowSensor].enabled==true and LogCount(glowSensor,"SetEnabled")==1,"the stack glow sensor is enabled after creation")
for _,c in ipairs(containers) do
    assert(R[c].enabled~=nil or R[c].adds==0,"every container with a slot or group was enabled or disabled on purpose")
end
assert(R[Acquired(glowSensor,"stack")].bind.appOpts.maxApplications==3,
    "stack glow retains an independent threshold alongside native stack fill")
do
    local before=#containers
    barView.barStackColorAt,barView.barStackColor=4,"ff6633"
    A.Sync("bar")
    local primary=Live("bar","player")
    local primaryButton=Acquired(primary,"g1")
    local secondary=ChildSensor(primaryButton,"color")
    local glowChild=ChildSensor(primaryButton,"stack")
    local glowButton=Acquired(glowChild,"stack")
    assert(secondary and #containers>before,"threshold coloring creates native child sensors only when enabled")
    assert(#R[secondary].points==0,"child sensor container never anchors to another aura container")
    assert(R[secondary].enabled==true and R[glowChild].enabled==true,"the color and stack glow sensors are enabled after creation")
    local sensorButton=Acquired(secondary,"color")
    local binding=R[sensorButton].bind
    local fill=R[primaryButton].bind.appBar
    assert(R[primaryButton].bind.appOpts.maxApplications==8 and binding.appOpts.maxApplications==4,
        "independent native bindings preserve the stack fill maximum")
    local sensor=binding.appBar
    local point=R[sensor].points[1]
    local width=Args(sensor,"SetSize")[1]
    local host,gate
    for obj,s in pairs(R) do
        if s.points[1] and s.points[1][2]==R[sensor].fill then host=obj;gate=s.parent;break end
    end
    local colorWidth=Args(host,"SetSize")[1]
    assert(R[gate].allPoints==R[fill].fill,"color is clipped to the native primary fill, not the bar background")
    assert(point[4]+width/4*3+colorWidth<0 and math.abs(point[4]+width)<.001,
        "below threshold overlay is fully clipped; threshold aligns the complete fill color")
    local total=#containers
    A.Sync("bar")
    assert(#containers==total and R[sensorButton].bind.appBinds==1,"unchanged styling neither allocates nor rebinds")
    assert(R[glowButton].bind.appBinds==1,"unchanged auxiliary glow does not rebind")
    k1.ov.stackGlowOp=2
    A.Sync("bar")
    assert(#containers==total and R[glowButton].bind.appOpts.maxApplications==4
        and R[primaryButton].bind.appOpts.maxApplications==8 and binding.appOpts.maxApplications==4,
        "exact stack-glow comparison must not overwrite stack fill or threshold color")
    barView.barStackColorAt=6
    A.Sync("bar")
    assert(Live("bar","player")==primary and #containers==total and binding.appOpts.maxApplications==6,
        "threshold edits reuse containers and replace only the native sensor binding")
    local old=k1.auraIDs
    k1.auraIDs=Set(987654)
    A.Sync("bar")
    assert(R[secondary].slots.color.cand.includeSpellIDs[987654],"entry changes update the child native candidate IDs")
    assert(R[glowChild].slots.stack.cand.includeSpellIDs[987654],"entry changes also update auxiliary glow candidates")
    k1.auraIDs=old
    COMBAT,ACCESS,AURAS_SECRET=true,false,true
    barView.barStackColor= "33ff66"
    A.Sync("bar")
    assert(A.pending.bar,"sealed native sensor color edits defer during combat")
    COMBAT,ACCESS,AURAS_SECRET=false,true,false
    A.FlushPending()
    do
        barView.barStackColorAt2,barView.barStackColorAt3=2,4
        barView.barStackColor2,barView.barStackColor3="440000","221111"
        A.Sync("bar")
        local parent=Acquired(Live("bar","player"),"g1")
        local seen,count={},0
        for _,child in ipairs(containers) do
            if R[child].parent==parent and R[child].slots.color then
                local n=R[Acquired(child,"color")].bind.appOpts.maxApplications
                count=count+1
                seen[count]=n
            end
        end
        assert(count==3 and seen[1]==2 and seen[2]==4 and seen[3]==6,"three native stack sensors sorted by threshold")
        local allocated=#containers
        A.Sync("bar")
        assert(#containers==allocated,"unchanged three-color stack bars reuse the same sensors")
        barView.barStackColorAt2,barView.barStackColorAt3=0,0
        A.Sync("bar")
    end
    barView.barStackColorAt=0
    A.Sync("bar")
    assert(not R[primary].enabled and not R[primary].shown,
        "disabling threshold colors retires the primary owner, natively hiding and unregistering its child containers")
    local plain=Live("bar","player")
    assert(not ChildSensor(Acquired(plain,"g1"),"color"),"disabled color has no color sensor")
    assert(ChildSensor(Acquired(plain,"g1"),"stack"),"disabling color preserves independent stack glow")
    k2.ov={stackGlow=2}
    A.Sync("bar")
    local firstChild=ChildSensor(Acquired(plain,"g1"),"stack")
    local childCount=#containers
    local oldOverride=k1.ov
    k1.ov=C.EMPTY
    A.Sync("bar")
    assert(Live("bar","player")==plain and not R[firstChild].enabled and not R[firstChild].shown,
        "one disabled entry must stop its child sensor while other entries keep stack glow")
    k1.ov=oldOverride
    A.Sync("bar")
    assert(#containers==childCount and R[firstChild].enabled and R[firstChild].shown,
        "reenabling an entry reuses its native child sensor")
    k1.ov,k2.ov=C.EMPTY,C.EMPTY
    A.Sync("bar")
    local bare=Acquired(Live("bar","player"),"g1")
    assert(not ChildSensor(bare,"stack") and not ChildSensor(bare,"color"),"ordinary stack bars have no secondary sensors")
end
-- A stack-filled bar's icon swap rides its stack sensor's own bar and
-- covers the primary's icon (whose button keeps the fill's binding), in
-- the primary icon's shape.
do
    local HB=NS.HostBridge
    local apply=HB.ApplyIconShape
    local shaped={}
    HB.ApplyIconShape=function(owner,shape,anchor,_,...)
        for i=1,select("#",...) do
            local region=select(i,...)
            if region then shaped[region]={owner=owner,shape=shape,anchor=anchor} end
        end
        return shape
    end
    barView.shape,barView.styleGen="CIRCLE",barView.styleGen+1
    k1.ov={stackIcon=6,stackIconFile=135001}
    A.Sync("bar")
    RunTimers()
    local pb=Acquired(Live("bar","player"),"g1")
    local sensor=ChildSensor(pb,"stack")
    local sb=sensor and Acquired(sensor,"stack")
    local swap
    for obj,s in pairs(R) do if sb and s.parent==sb and s.masks then swap=obj end end
    assert(swap and R[swap].allPoints==R[pb].bind.icon and R[swap].shown==true and Args(swap,"SetTexture")[1]==135001,
        "the sensor's swap covers the primary's icon")
    assert(R[sb].bind.appOpts.maxApplications==6 and R[pb].bind.appOpts.maxApplications==8,
        "the swap's maximum on the sensor's bar; the fill keeps its own")
    local shape=shaped[swap]
    assert(shape and shape.owner==sb and shape.anchor==R[pb].bind.icon and shape.shape=="CIRCLE",
        "the swap takes the primary icon's shape")
    k1.ov=C.EMPTY
    barView.shape,barView.styleGen=nil,barView.styleGen+1
    A.Sync("bar")
    RunTimers()
    HB.ApplyIconShape=apply
end
-- The stack maximum and the marker list are looks: a "Maximum stacks" drag
-- or a marker edit restyles the live buttons in place (the fill's
-- application bar is rebound, markers come from a per-button pool) and
-- never builds another container tree, which could never be freed.
do
    local function Widgets() local n=0 for _ in pairs(R) do n=n+1 end return n end
    local function Marks(button)
        local xs={}
        for _,s in pairs(R) do
            local parent=s.parent and R[s.parent]
            local color=s.args.SetColorTexture
            if s.kind=="Texture" and s.shown and parent and parent.parent==button and color and color[4]==.7 then
                xs[#xs+1]=s.points[#s.points][4]
            end
        end
        table.sort(xs)
        return table.concat(xs,",")
    end
    barView.barStacks,barView.barStackEach,barView.barStackMax=true,true,9
    barView.barStackColorAt,barView.barStackColor=4,"ff6633"
    k1.ov,k2.ov={stackGlow=3},C.EMPTY
    A.Sync("bar")
    local primary=Live("bar","player")
    local first=Acquired(primary,"g1")
    -- Markers go to the buttons that are built: the one each group shows.
    local parts=2
    local count,widgets,binds=#containers,Widgets(),R[first].bind.appBinds
    for n=9,99 do barView.barStackMax=n;A.Sync("bar") end
    assert(#containers==count and Live("bar","player")==primary,"a Maximum stacks sweep builds no container")
    assert(R[first].bind.appOpts.maxApplications==99 and R[first].bind.appBinds==binds+90,
        "the fill is rebound in place, once per new maximum")
    local grown=Widgets()-widgets
    assert(grown==parts*90,"one pooled marker per new stack and button, nothing else: "..grown)
    widgets=Widgets()
    for n=99,9,-1 do barView.barStackMax=n;A.Sync("bar") end
    for n=9,99 do barView.barStackMax=n;A.Sync("bar") end
    assert(#containers==count and Widgets()==widgets,"a second sweep creates nothing")
    barView.barStackEach=false
    for i=1,60 do barView.barStackMarks=i..","..(i+3);A.Sync("bar") end
    assert(#containers==count and Widgets()==widgets and Live("bar","player")==primary,"marker edits create nothing")
    barView.barStackMax,barView.barStackMarks=4,"2, 3, 3, 12"
    A.Sync("bar")
    assert(Marks(first)=="100,150","listed markers below the maximum, each once ("..Marks(first)..")")
    barView.barStackEach=true
    A.Sync("bar")
    assert(Marks(first)=="50,100,150","every stack marked at maximum 4 ("..Marks(first)..")")
    assert(R[first].bind.appOpts.maxApplications==4 and #containers==count,"back to 4: rebound, same containers")
    barView.barStackColorAt,barView.barStackMax,barView.barStackMarks=0,10,""
    k1.ov=C.EMPTY
end
-- Frame levels inside a stack-filled buff bar, bottom to top: the fill, the
-- threshold colour, the markers, every glow (edges included), the
-- countdown and name, the stacks (Text on top swaps the last two).
do
    local function Under(obj,root)
        local p=R[obj].parent
        while p do
            if p==root then return true end
            p=R[p].parent
        end
        return false
    end
    -- Glow frames: the frame that holds a flipbook texture, and its edge ring.
    local function Glows(root)
        local levels={}
        for obj,s in pairs(R) do
            if s.kind=="AnimationGroup" and s.parent and R[s.parent].kind=="Texture" and Under(s.parent,root) then
                for _,kid in ipairs(s.kids or {}) do
                    if R[kid].kind=="FlipBook" then
                        local frame=R[s.parent].parent
                        levels[#levels+1]=R[frame].level
                        for _,child in ipairs(R[frame].kids or {}) do
                            if R[child].kind=="Frame" then levels[#levels+1]=R[child].level end
                        end
                    end
                end
            end
        end
        table.sort(levels)
        return levels
    end
    barView.barStacks,barView.barStackEach,barView.barStackMax=true,true,5
    barView.barStackColorAt,barView.auraGlow=2,true
    k1.ov={stackGlow=3,glowStyle=4}
    A.Sync("bar")
    local primary=Live("bar","player")
    local b=Acquired(primary,"g1")
    local bind=R[b].bind
    local fill=R[bind.appBar].level
    local colorButton=Acquired(ChildSensor(b,"color"),"color")
    local colorLevel,markLevel
    for _,s in pairs(R) do
        local parent=s.parent and R[s.parent]
        if s.kind=="Texture" and parent and parent.parent and R[parent.parent].calls.SetClipsChildren
            and Under(s.parent,colorButton) then colorLevel=parent.level end
        local color=s.args.SetColorTexture
        if s.kind=="Texture" and color and color[4]==.7 and parent and parent.parent==b then markLevel=parent.level end
    end
    local glows=Glows(b)
    local sensorGlows=Glows(Acquired(ChildSensor(b,"stack"),"stack"))
    for _,level in ipairs(sensorGlows) do glows[#glows+1]=level end
    table.sort(glows)
    local text,name,stacks=R[R[bind.text].parent].level,R[R[bind.name].parent].level,R[R[bind.count].parent].level
    assert(colorLevel and markLevel and #glows>=4,"the probe found every layer")
    assert(fill<colorLevel and colorLevel<markLevel and markLevel<glows[1],
        ("fill %d < colour %d < markers %d < glows %d"):format(fill,colorLevel,markLevel,glows[1]))
    assert(glows[#glows]<text and text==name and text<stacks,
        ("glows up to %d < countdown and name %d < stacks %d"):format(glows[#glows],text,stacks))
    k1.ov={stackGlow=3,glowStyle=4,textTop=3}
    A.Sync("bar")
    local text2,stacks2=R[R[bind.text].parent].level,R[R[bind.count].parent].level
    assert(text2>stacks2 and stacks2>glows[#glows],"countdown on top: both text frames stay above every glow")
    barView.barStackColorAt,barView.auraGlow,barView.barStackMax=0,false,10
    k1.ov=C.EMPTY
end
-- A same-token retarget fires no UNIT_AURA. Aura groups release and show
-- their buttons again on the target container's rebuild, fixed slot buttons
-- stay shown: the stack colour and stack glow sensors inside a fixed target
-- slot are told directly, or they keep the previous target's stacks.
do
    barView.barStacks,barView.keepSlots,barView.barStackColorAt=true,true,3
    local dot=Aura("bar","d2301","d","target",Set(2301),{ov={stackGlow=2}})
    Plan("bar",3,{k1,k2,dot})
    A.Sync("bar")
    local target=Live("bar","target")
    assert(target and R[target].slots.s1,"a fixed target container")
    local slotButton=Acquired(target,"s1")
    local color,stack=ChildSensor(slotButton,"color"),ChildSensor(slotButton,"stack")
    assert(color and stack and R[color].unit=="target" and R[stack].unit=="target" and R[color].enabled and R[stack].enabled,
        "stack colour and stack glow sensors watch the target")
    local primary,cu,su=R[target].updates,R[color].updates,R[stack].updates
    A.TargetChanged()
    assert(R[target].updates==primary+1 and R[color].updates==cu+1 and R[stack].updates==su+1,
        "a retarget reparses the sensors inside fixed target slots")
    barView.keepSlots,barView.barStackColorAt=false,0
    Plan("bar",3,{k1,k2})
    A.Sync("bar")
end
barView.barStacks=false; k1.ov=C.EMPTY
A.Sync("bar")
assert(R[Acquired(Live("bar","player"),"g1")].bind.bar,"duration view restores its native duration binding")

------------------------------------------------------------------ cooldown overlays (kind 1)
C.views.ess=View("ess",1)
local ess=C.views.ess
local bar=L.EnsureBar("ess")
-- A cooldown icon the layout shows (Layout's shown memo on our own frame).
local function Icon() local icon=CreateFrame("Frame",nil,bar.frame);icon.layShown=true;return icon end
local o1={key="b31",src="b",family=1,hasAura=true,selfAura=true,unit="player",auraIDs=Set(3101,3102),ov=C.EMPTY,icon=Icon(),slot="ess",linked=C.EMPTY}
local o2={key="b32",src="b",family=1,hasAura=true,unit="target",auraIDs=Set(3201),ov=C.EMPTY,icon=Icon(),slot="ess",linked=C.EMPTY}
local o3={key="b33",src="b",family=1,hasAura=false,ov=C.EMPTY,icon=Icon(),slot="ess",linked=C.EMPTY}
local o4={key="b34",src="b",family=1,hasAura=true,unit="player",auraIDs=Set(3401),ov={showAura=false},icon=Icon(),slot="ess",linked=C.EMPTY}
Plan("ess",1,{o1,o2,o3,o4})
count=#containers
A.Sync("ess")
assert(#containers==count+2,"overlay container per unit")
local oc,ot=Live("ess","player",true),Live("ess","target",true)
local os=R[oc]
assert(#os.order==1 and os.slots.s1.filter=="HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY" and os.slots.s1.cand.includeSpellIDs[3102],"one slot per aura entry")
assert(#R[ot].order==1 and R[ot].slots.s1.filter=="HARMFUL|PLAYER","target overlay")
local ob=R[Acquired(oc,"s1")]
assert(ob.allPoints==o1.icon,"overlay covers its cooldown icon")
local ocd=ob.bind.cooldown
local swipe=Args(ocd,"SetSwipeColor")
assert(swipe[1]==1 and math.abs(swipe[2]-.82)<1e-9 and swipe[4]==.55 and Args(ocd,"SetReverse")[1]==true,"gold reverse swipe")
-- Overlays mark the pandemic window like aura bars (owner request
-- 2026-10-20; Blizzard's Cooldown Manager marks it on its items).
assert(CDM.KEYS.ess.pandemic and rules[CDM.KEYS.ess.pandemic].default==true and ess.pandemic==true,
    "cooldown bars carry the pandemic switch, on by default")
assert(ob.bind.text and ob.bind.icon and ob.bind.pandemic==1,"full-cover icon, duration text and the pandemic window")
assert(os.level==R[o1.icon].level+C.Const.LEVEL.cd and os.level>R[o1.icon].level,"above the icon, at its swipe")
-- One countdown per cooldown icon. A spell can keep the cooldown number
-- without losing its debuff swipe or changing the next spell's timer.
do
    local target=R[Acquired(ot,"s1")]
    assert(target.bind.text and target.bind.cooldown and target.allPoints==o2.icon)
    o2.ov={auraCountdown=2}
    A.SyncOverlays("ess")
    assert(not target.bind.text and target.bind.cooldown and target.bind.icon and ob.bind.text,
        "cooldown selected: the target must release its duration text only")
    o2.ov={auraCountdown=1}
    A.SyncOverlays("ess")
    assert(target.bind.text and R[target.bind.text].shown~=false,"selecting the debuff must restore its number")
    o2.ov={timeText=3}
    A.SyncOverlays("ess")
    assert(not target.bind.text,"countdown disabled overrides the duration choice")
    o2.ov=C.EMPTY
    A.SyncOverlays("ess")
    assert(target.bind.text,"reset restores the active debuff")
end
-- An overlay has no stack colour or markers: its swipe, countdown and
-- stacks keep their levels over its own button (+1, +3, +4), so they never
-- rise over the cooldown icon's countdown on top.
do
    local swipeLevel,textLevel=R[ocd].level,R[R[ob.bind.text].parent].level
    local stackLevel=R[R[ob.bind.count].parent].level
    assert(swipeLevel==ob.level+1 and textLevel==ob.level+3 and stackLevel==ob.level+4,
        ("overlay swipe %d, countdown %d, stacks %d over button %d"):format(swipeLevel,textLevel,stackLevel,ob.level))
    assert(stackLevel<=R[o1.icon].level+C.Const.LEVEL.top,"overlay stacks stay under the icon's countdown on top")
end
-- An overlay covers its cooldown icon, which shows the bar's skin: the
-- overlay clips its own skin to the icon, so the shadow outside draws once.
do
    local HB=NS.HostBridge
    local paint=HB.PaintIconSkin
    local clips={}
    HB.PaintIconSkin=function(owner,look,w,h,anchor,clip) clips[owner]=clip==true return look~=nil end
    ess.skin={signature="K:SHADOW1"};ess.styleGen=(ess.styleGen or 0)+1
    A.Sync("ess")
    assert(clips[Acquired(oc,"s1")]==true,"an overlay must clip its skin to the icon it covers")
    ess.skin=nil;ess.styleGen=ess.styleGen+1
    A.Sync("ess")
    HB.PaintIconSkin=paint
    -- The icon below draws a glow in the bar's color already; an active color draws the overlay's own.
    local button,border=Acquired(oc,"s1"),ess.showIconBorder
    ess.showIconBorder,ess.borderArt=true,NS.ShapeArt.BorderLook("GLOW",1,"RECTANGLE");ess.styleGen=ess.styleGen+1
    A.Sync("ess")
    assert(not HB.Painter.On(button),"an overlay doubled the glow of the icon below")
    C.lookChoices,o1.ov=true,{activeBorder="00ff00"}
    A.Sync("ess")
    assert(HB.Painter.On(button)=="0 255 0 1.0","an overlay must draw the glow in the active color")
    C.lookChoices,o1.ov=nil,C.EMPTY
    ess.borderArt=NS.ShapeArt.BorderLook("LSM:Frame",1,"RECTANGLE");ess.styleGen=ess.styleGen+1
    A.Sync("ess")
    assert(HB.Painter.On(button)=="0 0 0 1.0","an overlay must cover the frame of the icon below with its own")
    ess.showIconBorder,ess.borderArt=border,nil;ess.styleGen=ess.styleGen+1
    A.Sync("ess")
    assert(not HB.Painter.On(button),"Solid must take the border texture off an overlay")
end
-- icon frame changed: new slot on the new icon, old slot off
o1.icon=Icon()
A.SyncOverlays("ess")
assert(os.slots.s2 and R[Acquired(oc,"s2")].allPoints==o1.icon and os.slots.s1.enabled==false,"rebuilt on the new icon")
-- retarget reaches overlay target containers too
local tu=R[ot].updates
A.TargetChanged()
RunTimers()
assert(R[ot].updates==tu+1)
-- The bar's pandemic switch: Blizzard makes a button's regions with it, so
-- the overlays get containers without the window and the pooled ones back.
do
    ess.pandemic=false
    A.SyncOverlays("ess")
    local plain=Live("ess","player",true)
    local rec=C.AuraContainers.live.ess.over.player
    assert(plain~=oc and rec.frame==plain and rec.pandemic==false,"the switch off builds overlays without the window")
    for key in pairs(R[plain].slots) do
        local button=Acquired(plain,key)
        assert(button and not R[button].bind.pandemic,"no pandemic region on overlay "..key)
    end
    ess.pandemic=true
    A.SyncOverlays("ess")
    assert(Live("ess","player",true)==oc and Live("ess","target",true)==ot and C.AuraContainers.live.ess.over.player.pandemic==true,
        "the switch on takes the pooled overlays with the window back")
    -- A cooldown's own choice: with the bar's switch off, a spell that asks
    -- for the window keeps it on the overlays (need.pandemic).
    ess.pandemic=false
    o1.ov={pandemic=true}
    A.SyncOverlays("ess")
    assert(Live("ess","player",true)==oc and Live("ess","target",true)==ot and C.AuraContainers.live.ess.over.player.pandemic==true,
        "a cooldown's pandemic on keeps the window on the overlays with the bar's switch off")
    o1.ov=C.EMPTY
    ess.pandemic=true
    A.SyncOverlays("ess")
end
ess.showAura=false
A.Sync("ess")
assert(R[oc].enabled==false and R[ot].enabled==false,"overlays off with the bar setting")
-- the new Defensives bar (class preset list) is a cooldown bar like Essential:
-- overlays on icons whose spell has an aura; a preset-only spell has none
do
    C.views.def=View("def",1)
    assert(C.views.def.showAura==true,"Defensives show active buff durations by default")
    local host=L.EnsureBar("def").frame
    local d1={key="b51",src="b",family=1,hasAura=true,selfAura=true,unit="player",auraIDs=Set(5101),ov=C.EMPTY,
        icon=CreateFrame("Frame",nil,host),slot="def",linked=C.EMPTY}
    local d2={key="s48707",src="s",family=1,hasAura=false,presetSpell=true,ov=C.EMPTY,
        icon=CreateFrame("Frame",nil,host),slot="def",linked=C.EMPTY}
    Plan("def",1,{d1,d2})
    count=#containers
    A.Sync("def")
    assert(#containers==count+1,"one player overlay container on Defensives")
    local dc=Live("def","player",true)
    assert(dc and #R[dc].order==1 and R[Acquired(dc,"s1")].allPoints==d1.icon,"overlay on the aura spell only")
    assert(not Live("def","player"),"no aura containers on a cooldown bar")
    A.Release("def")
    assert(R[dc].enabled==false and R[dc].shown==false,"released with the bar")
    C.plans.def=nil
end

------------------------------------------------------------------ 12.1.0 shape
V125=false
C.views.c1=View("c1",2)
local c1=C.views.c1
c1.keepSlots=true
local x1=Aura("c1","a61","a","player",Set(61))
local x2=Aura("c1","a62","a","player",Set(62))
Plan("c1",2,{x1,x2})
A.Sync("c1")
local xc=Live("c1","player")
local xs=R[xc]
assert(xs.editPreview==nil,"no Edit Mode opt-out on 12.1.0")
Plan("c1",2,{x1})
A.Sync("c1")
local neutral=xs.slots.s2.cand
assert(neutral.maxDuration==0 and not neutral.includeSpellIDs,"12.1.0 slot neutralized by maxDuration=0")
Plan("c1",2,{x1,x2})
A.Sync("c1")
assert(xs.slots.s2.cand.includeSpellIDs[62] and xs.adds==2,"slot restored in place")
c1.keepSlots=false
A.Sync("c1")
local gc=Live("c1","player")
Plan("c1",2,{x1})
A.Sync("c1")
assert(R[gc].groups.g2.max==0,"12.1.0 group neutralized by max count 0")
Plan("c1",2,{x1,x2})
A.Sync("c1")
assert(R[gc].groups.g2.max==1)
V125=true

------------------------------------------------------------------ release
A.Release("c1")
assert(R[gc].enabled==false and R[gc].shown==false)
A.ReleaseAll()
for _,c in ipairs(containers) do
    local s=R[c]
    local parent=R[s.parent]
    local owner=parent and parent.button and R[parent.parent]
    assert(s.enabled==false or owner and owner.enabled==false and owner.shown==false,
        "every container disabled or natively hidden through its disabled primary owner")
end
before=timerCount
A.TargetChanged()
assert(timerCount==before,"no target containers, no refresh")
A.Sync("buf")
assert(Live("buf","player")==compactP,"re-enable reuses the pool")

------------------------------------------------------------------ real Layout interface
do
    local chunk=loadfile(root.."/MSUF_Suite_CooldownManager/Layout.lua")
    if chunk then
        local C2={EMPTY={},views={},plans={},bars={},entries={},Diagnostics={},state={px=1},Auras={TargetRow=A.TargetRow},AuraTimers=C.AuraTimers,Const=C.Const,Grid=C.Grid,
            Visibility={Paint=function() end}}
        assert(loadfile(root.."/MSUF_Suite_CooldownManager/FrameAnchors.lua"))("MSUF_Suite_CooldownManager",{NS=NS,Suite=S,CDM=C2})
        chunk("MSUF_Suite_CooldownManager",{NS=NS,Suite=S,CDM=C2})
        local L2=C2.Layout
        assert(type(L2.EnsureBar)=="function" and type(L2.Cell)=="function" and type(L2.Metrics)=="function","Layout interface")
        C2.views.buf=View("buf",2)
        C2.plans.buf={slot="buf",kind=2,entries={e1,e3},gen=1}
        local w,h,sp,per,vertical,grow,align=L2.Metrics(C2.views.buf)
        assert(w==30 and h==27 and sp==2 and per==10 and vertical==false and grow==1 and align==1,"Layout metrics")
        -- the stand-in above agrees with the real Layout for both aura kinds
        local a={L.Metrics(C2.views.buf)}
        local b={L2.Metrics(C2.views.buf)}
        for i=1,7 do assert(a[i]==b[i],"icon metrics stand-in at "..i) end
        C2.views.bar=View("bar",3)
        a,b={L.Metrics(C2.views.bar)},{L2.Metrics(C2.views.bar)}
        for i=1,7 do assert(a[i]==b[i],"bar metrics stand-in at "..i) end
        assert(b[1]==220 and b[2]==20 and b[4]==1 and b[6]==1,"Buff bars: 220x20, one per line, growing down")
        C2.views.bar.grow=2
        assert(select(6,L2.Metrics(C2.views.bar))==2,"Buff bars grow up on request")
        local bar2=L2.EnsureBar("buf")
        assert(bar2.frame and bar2.auraHost and type(bar2.cells)=="table","bar record")
        assert(L2.Cell("buf",2)==bar2.cells[2],"cell per plan position")
    else
        print("note: Layout.lua not loadable, interface check skipped")
    end
end

------------------------------------------------------------------ one fixed-places rule: layout cells and controller extent
-- Layout.FixedAuras is the one rule: the aura layer takes fixed and split
-- from it, Layout.PlaceAuras places the cells and the footprint by it and
-- the controller's Extent (grow/orientation conversion) sizes the bar by
-- it. Ordered or split: one sequence of n1+n2 cells, each entry on its plan
-- position. Otherwise the player part first and the target part from a new
-- line. Checked on the real Layout.lua, against the stand-in's statement of
-- the rule and against the real Extent from Exports.lua.
do
    local chunk=assert(loadfile(root.."/MSUF_Suite_CooldownManager/Layout.lua"))
    local Cx={EMPTY={},views={},plans={},bars={},entries={},Diagnostics={},state={px=1},Auras={TargetRow=A.TargetRow},AuraTimers=C.AuraTimers,Const=C.Const,Grid=C.Grid,
        Visibility={Paint=function() end},DisplayRules={Follow=function() end}}
    assert(loadfile(root.."/MSUF_Suite_CooldownManager/FrameAnchors.lua"))("MSUF_Suite_CooldownManager",{NS=NS,Suite=S,CDM=Cx})
    chunk("MSUF_Suite_CooldownManager",{NS=NS,Suite=S,CDM=Cx})
    local L2=Cx.Layout
    assert(type(L2.FixedAuras)=="function","Layout.FixedAuras")
    local handle=assert(io.open(root.."/MSUF_Suite_CooldownManager/Exports.lua","rb"))
    local text=(handle:read("*a"):gsub("\r",""))
    handle:close()
    local body=text:match("\n(local function Extent%(view, plan%)\n.-\nend)\n")
    assert(body and body:find("FixedAuras(",1,true),"Exports.lua: Extent sizes aura bars by Layout.FixedAuras")
    local Extent=assert(loadstring("local C,offsetScratch,ceil,KIND=...\n"..body.."\nreturn Extent","=Exports.Extent"))(Cx,{},math.ceil,
        C.Const.KIND)
    local UNIT={p="player",t="target",b="both",m="player"}
    -- p player, t target, b both (player part), m player with a per-spell showMissing
    local function Entries(units)
        local list={}
        for i=1,#units do
            local u=units:sub(i,i)
            list[i]={key="x"..i,unit=UNIT[u],ov=u=="m" and {showMissing=true} or C.EMPTY}
        end
        return list
    end
    -- 30x30 cells, 2 px spacing, ten per line, horizontal, centered, down.
    local function Case(name,set,units,rule,size,at)
        local view=View("c3",2)
        view.size,view.height,view.spacing,view.perRow,view.vertical,view.align,view.grow,view.maxIcons=30,100,2,10,false,1,1,0
        view.keepSlots,view.showMissing=false,false
        for k,v in pairs(set) do view[k]=v end
        local list=Entries(units)
        Cx.views.c3,Cx.plans.c3=view,{slot="c3",kind=2,entries=list,gen=1}
        local fixed,ordered,split=L2.FixedAuras(view,list)
        assert(fixed==rule[1] and ordered==rule[2] and split==rule[3],
            name..": fixed/ordered/split "..tostring(fixed).."/"..tostring(ordered).."/"..tostring(split))
        local f2,o2,s2=L.FixedAuras(view,list)
        assert(f2==fixed and o2==ordered and s2==split,name..": the stand-in states the same rule")
        L2.Cell("c3",#list)
        L2.Apply("c3")
        local bar=Cx.bars.c3
        assert(bar.frame.layW==size[1] and bar.frame.layH==size[2],
            name..": footprint "..tostring(bar.frame.layW).."x"..tostring(bar.frame.layH))
        local ew,eh=Extent(view,Cx.plans.c3)
        assert(ew==size[1] and eh==size[2],name..": controller extent "..tostring(ew).."x"..tostring(eh))
        for i=1,#bar.cells do
            local cell,want=bar.cells[i],at[i]
            if want then
                local points=R[cell].points
                local p=points[#points]
                assert(cell.layShown==true and p and p[1]=="TOPLEFT" and p[2]==bar.auraHost and p[3]=="TOPLEFT"
                    and p[4]==want[1] and p[5]==want[2],
                    name..": cell "..i.." at "..tostring(p and p[4])..","..tostring(p and p[5]))
            else
                assert(cell.layShown==false,name..": cell "..i.." hidden")
            end
        end
    end
    local ROW4,COL4={{0,0},{32,0},{64,0},{96,0}},{{0,0},{0,-32},{0,-64},{0,-96}}
    -- Center-first reserves native slots in plan order, across unit groups
    -- and rows; the live cells and mover conversion must share the footprint.
    Case("center-first mixed buffs",{centerFirst=true},"ptpt",{true,true,false},{158,30},
        {{64,0},{96,0},{32,0},{128,0}})
    Case("center-first mixed buff rows",{centerFirst=true,perRow=2},"ptpt",{true,true,false},{94,62},
        {{32,0},{64,0},{32,-32},{64,-32}})
    Case("center-first vertical buff columns",{centerFirst=true,perRow=2,vertical=true},"ptpt",{true,true,false},{62,94},
        {{0,-32},{0,-64},{32,-32},{32,-64}})
    Case("center-first ignores legacy cap",{centerFirst=true,maxIcons=3},"ptpt",{true,true,false},{158,30},
        {{64,0},{96,0},{32,0},{128,0}})
    Case("center-first ignored at start",{centerFirst=true,align=2},"pppp",{false,false,false},{126,30},ROW4)
    -- A column that mixes both parts: fixed, every entry on its plan cell.
    Case("vertical mixed column",{vertical=true},"ptpt",{true,true,false},{30,126},COL4)
    Case("vertical mixed column growing left",{vertical=true,grow=2},"ptpt",{true,true,false},{30,126},COL4)
    Case("one icon per line",{perRow=1},"ptp",{true,true,false},{30,94},{{0,0},{0,-32},{0,-64}})
    Case("one icon per line growing up",{perRow=1,grow=2},"ptp",{true,true,false},{30,94},{{0,-64},{0,-32},{0,0}})
    Case("both beside a target in a column",{vertical=true},"bt",{true,true,false},{30,62},{{0,0},{0,-32}})
    -- A horizontal mixed row on one line: centered splits (compact, one
    -- line in plan order, no gap), start or end aligned is fixed.
    Case("centered mixed row",{},"ptpt",{false,false,true},{126,30},ROW4)
    Case("centered uneven mixed row",{},"pbpt",{false,false,true},{126,30},ROW4)
    Case("both beside a target in a centered row",{},"bt",{false,false,true},{62,30},{{0,0},{32,0}})
    Case("start-aligned mixed row",{align=2},"ptpt",{true,true,false},{126,30},ROW4)
    Case("end-aligned mixed row",{align=3},"ptpt",{true,true,false},{126,30},ROW4)
    -- Mixed but longer than a line: compact, the target part from a new line.
    Case("mixed row over two lines",{perRow=2},"ptpt",{false,false,false},{62,62},{{0,0},{0,-32},{32,0},{32,-32}})
    Case("mixed row over two lines growing up",{perRow=2,grow=2},"ptpt",{false,false,false},{62,62},
        {{0,-32},{0,0},{32,-32},{32,0}})
    Case("vertical mixed bar over two columns",{vertical=true,perRow=2},"ptpt",{false,false,false},{62,62},
        {{0,0},{32,0},{0,-32},{32,-32}})
    Case("vertical, one icon per column",{vertical=true,perRow=1},"ptp",{false,false,false},{94,30},{{0,0},{64,0},{32,0}})
    -- One part only: compact, never split.
    Case("player-only column",{vertical=true},"ppp",{false,false,false},{30,94},{{0,0},{0,-32},{0,-64}})
    Case("target-only centered row",{},"ttt",{false,false,false},{94,30},{{0,0},{32,0},{64,0}})
    Case("both entries only",{vertical=true},"bb",{false,false,false},{30,62},{{0,0},{0,-32}})
    -- keepSlots and showMissing: fixed, ordered only on one line.
    Case("keepSlots row on one line",{keepSlots=true},"ptp",{true,true,false},{94,30},{{0,0},{32,0},{64,0}})
    Case("keepSlots row over two lines",{keepSlots=true,perRow=2},"ptp",{true,false,false},{62,62},
        {{0,0},{16,-32},{32,0}})
    Case("keepSlots, one icon per line",{keepSlots=true,perRow=1},"ppp",{true,true,false},{30,94},
        {{0,0},{0,-32},{0,-64}})
    Case("showMissing over two lines",{showMissing=true,perRow=2},"ppp",{true,false,false},{62,62},
        {{0,0},{32,0},{16,-32}})
    Case("per-spell showMissing",{},"mp",{true,true,false},{62,30},{{0,0},{32,0}})
    Case("keepSlots on a centered mixed row",{keepSlots=true},"ptpt",{true,true,false},{126,30},ROW4)
    -- Even a target entry past the old limit determines the layout.
    Case("late target in column",{vertical=true,maxIcons=2},"ppt",{true,true,false},{30,94},{{0,0},{0,-32},{0,-64}})
    Case("mixed columns past limit",{vertical=true,perRow=2,maxIcons=2},"tpppp",{false,false,false},{94,62},
        {{64,-16},{0,0},{0,-32},{32,0},{32,-32}})
    Case("late targets split the row",{maxIcons=3},"ppptt",{false,false,true},{158,30},{{0,0},{32,0},{64,0},{96,0},{128,0}})
    -- Five player procs flow in a six-wide row. Recipient and target cells
    -- share the next line without forcing gaps between the active procs.
    UNIT.g="group"
    local list,view=Entries("pgpptgpp"),View("buf",2)
    view.key,view.size,view.height,view.spacing,view.perRow="buf",30,100,2,6
    view.vertical,view.align,view.grow,view.keepSlots,view.showMissing=false,1,1,false,false
    Cx.state.specID,Cx.state.raidEssentials,Cx.lists=105,true,{specs={}}
    local notified=false
    Cx.AnchorChanged=function() notified=true end
    Cx.views.buf,Cx.plans.buf=view,{slot="buf",kind=2,entries=list,gen=1}
    local fixed,_,_,recipients=L2.FixedAuras(view,list)
    assert(not fixed and recipients==2,"recipient forced all preset procs into fixed slots")
    L2.Cell("buf",#list)
    L2.Apply("buf")
    assert(notified,"buff anchor did not notify its followers")
    local ew,eh=Extent(view,Cx.plans.buf)
    local bar=Cx.bars.buf
    assert(ew==158 and eh==62 and bar.frame.layW==ew and bar.frame.layH==eh,"separate recipient footprint")
    for j,i in ipairs({2,5,6}) do
        local points=R[bar.cells[i]].points
        local p=points[#points]
        assert(p[4]==j*32 and p[5]==-32,"recipient or target overlaps the player row")
    end
    view.keepSlots=true
    assert(L2.FixedAuras(view,list),"explicit fixed places ignored")
    view.keepSlots=false
    Cx.lists.specs[105]={buf={}}
    assert(L2.FixedAuras(view,list),"custom list unexpectedly reflowed")
end

------------------------------------------------------------------ alerts: ready sounds and speech
local r1={key="b41",family=1,name="Fireball",ov={sound="kit:1234"}}
Alerts.Ready(r1)
assert(played.kits==1 and played.kit==1234 and played.kitChannel=="Master","unknown kit fallback")
Alerts.Ready(r1)
assert(played.kits==1,"1 s throttle per entry")
NOW=NOW+1.1
Alerts.Ready(r1)
assert(played.kits==2)
C.state.muteSounds=true
NOW=NOW+2
Alerts.Ready(r1)
assert(played.kits==2,"muted")
C.state.muteSounds=false
C.state.soundQuietUntil=NOW+2
Alerts.Ready(r1)
assert(played.kits==2,"quiet after a loading screen")
NOW=NOW+2.5
Alerts.Ready(r1)
assert(played.kits==3)
C.state.soundChannel="SFX"
local r2={key="b42",family=1,name="Frost Nova",ov={sound="lsm:Boom",tts=true}}
Alerts.Ready(r2)
assert(played.files==1 and played.file=="Sound\\Boom.ogg" and played.fileChannel=="SFX","LSM sound on the chosen channel")
assert(played.speech==1 and played.text=="Frost Nova","speaks the name")
local r3={key="b43",family=1,name=Secret(),ov={tts=true}}
Alerts.Ready(r3)
assert(played.speech==1,"secret names are never spoken")
do
    local entry = {key="s100", family=1, name="Fireball", ov={tts=true,ttsText="Kick now"}}
    Alerts.Ready(entry)
    assert(played.speech == 2 and played.text == "Kick now", "custom phrase replaces the spell name")
    Alerts.Ready(entry)
    assert(played.speech == 2, "duplicate ready edge must be throttled")
    entry.ov.ttsText, NOW = "", NOW + 2
    Alerts.Ready(entry)
    assert(played.speech == 3 and played.text == "Fireball", "empty override restores spell name")
    entry.ov.tts, entry.ov.ttsText, NOW = false, "Saved for later", NOW + 2
    Alerts.Ready(entry)
    entry.ov.tts, C.state.muteSounds = true, true
    Alerts.Ready(entry)
    C.state.muteSounds = false
    assert(played.speech == 3, "the phrase must obey Off and Mute")
end
local files=played.files
Alerts.Ready({key="b31518",family=1,name="Known CDM kit",ov={sound="kit:316531"}})
assert(played.files==files+1 and played.file==7466901 and played.fileChannel=="SFX",
    "CDM kit ready sound uses its mapped audio file")
assert(Alerts.IsKit("kit:316531")==false and Alerts.IsKit("kit:5001")==true,
    "only unknown kits need an aura-button sensor")
Alerts.Ready({key="a9",family=2,ov={sound="kit:1"}})
assert(played.kits==3,"aura entries sound natively")
C.state.muteSounds=true
assert(Alerts.Play("file:555")==false and played.files==files+1,"preview respects mute unless forced")
assert(Alerts.Play("file:555",true)==true and played.files==files+2 and played.file==555,"forced preview")
assert(Alerts.Play("lsm:None",true)==false and Alerts.Play("bogus",true)==false,"silent values")
C.state.muteSounds=false
C.state.soundChannel="Master"
-- allocation-free ready path
collectgarbage("collect")
collectgarbage("stop")
local mem=collectgarbage("count")
for _=1,2000 do NOW=NOW+1.5;Alerts.Ready(r1) end
local grew=collectgarbage("count")-mem
collectgarbage("restart")
assert(grew<1,"ready alerts allocate nothing ("..grew.." KB)")

------------------------------------------------------------------ alerts: native aura sounds
local s1=Aura("buf","a71","a","player",Set(71),{ov={sound="file:777",lossSound="lsm:Boom"}})
local s2=Aura("buf","a72","a","player",Set(71),{ov={sound="file:777"}})
local s3=Aura("buf","d73","d","target",Set(73),{ov={sound="kit:5"}})
Plan("buf",2,{s1,s2,s3})
C.plans.ess,C.plans.bar,C.plans.c1=nil,nil,nil
Alerts.SyncAuraSounds()
assert(SoundCount()==2,"shared registration counted once; kits cannot be registered")
local added,removed
for _,row in pairs(auraSounds) do
    if row.trigger==0 then added=row else removed=row end
end
assert(added.unit=="player" and added.spell==71 and added.file==777 and added.channel=="Master","gain sound")
assert(removed.trigger==2 and removed.name=="Sound\\Boom.ogg","loss sound")
local n,have=Alerts.Registrations()
local refs=0
for _,reg in pairs(have) do refs=math.max(refs,reg.refs) end
assert(n==2 and refs==2,"reference counted")
s2.ov={}
Alerts.SyncAuraSounds()
assert(SoundCount()==2,"still wanted by one entry")
s1.ov={}
Alerts.SyncAuraSounds()
assert(SoundCount()==0,"released when unused")
s1.ov={sound="file:777"}
AURAS_SECRET=true
Alerts.SyncAuraSounds()
assert(SoundCount()==0 and Alerts.pending==true,"secret aura restriction defers sound registration")
AURAS_SECRET=false
A.FlushPending()
assert(SoundCount()==1 and Alerts.pending==false,"sound registration retries when auras become public")
s1.ov={}
Alerts.SyncAuraSounds()
s1.ov={sound="file:777"}
local addSound=C_UnitAuras.AddAuraSound
local refused=true
C_UnitAuras.AddAuraSound=function(trigger,info)
    if refused then refused=false;return nil end
    return addSound(trigger,info)
end
Alerts.SyncAuraSounds()
assert(SoundCount()==0 and Alerts.pending==true,"rejected native sound stays pending")
A.FlushPending()
assert(SoundCount()==1 and Alerts.pending==false,"native sound registration retries")
C_UnitAuras.AddAuraSound=addSound
-- A value that resolves to no file (a SharedMedia name nobody registered) is
-- no transient refusal: it holds no pending flag, a pending flush leaves it
-- alone, and the next cold sync tries it again (the name may be registered
-- by then).
do
s1.ov={}
Alerts.SyncAuraSounds()
local lsmFetch,lsmLate,fetches=LSM.Fetch,false,0
LSM.Fetch=function(self,kind,name)
    fetches=fetches+1
    if kind=="sound" and name=="Late" and lsmLate then return "Sound\Late.ogg" end
    return lsmFetch(self,kind,name)
end
s1.ov={sound="lsm:Late"}
Alerts.SyncAuraSounds()
assert(SoundCount()==0 and Alerts.pending==false,"an unresolvable SharedMedia name does not hold pending")
local tried=fetches
Alerts.pending=true
A.FlushPending()
assert(fetches==tried and Alerts.pending==false,"a pending flush does not retry an unresolvable sound")
lsmLate=true
Alerts.SyncAuraSounds()
assert(fetches>tried and SoundCount()==1,"a cold sync retries it once the name exists")
LSM.Fetch=lsmFetch
s1.ov={}
Alerts.SyncAuraSounds()
end
s1.ov={sound="file:777"}
COMBAT=true
Alerts.SyncAuraSounds()
assert(SoundCount()==0 and Alerts.pending==true,"out of combat only")
COMBAT=false
A.FlushPending()
assert(SoundCount()==1 and Alerts.pending==false,"registered after combat")
C.state.soundQuietUntil=NOW+2
Alerts.SyncAuraSounds()
assert(SoundCount()==0 and timerCount==1,"quiet window drops registrations and waits")
NOW=NOW+2.2
RunTimers()
assert(SoundCount()==1,"back after the quiet window")
-- Entering combat during the loading-screen silence restores aura sounds before lockdown.
C.state.soundQuietUntil=NOW+2
Alerts.SyncAuraSounds()
assert(SoundCount()==0 and timerCount==1,"quiet window dropped registrations before combat")
NOW=NOW+1
Alerts.CombatStart()
do
    local kits, speech = played.kits, played.speech
    Alerts.Ready({key="b41",family=1,name="Fireball",ov={sound="kit:1234",tts=true}})
    assert(played.kits==kits and played.speech==speech,"early aura registration broke Ready and speech silence")
end
COMBAT=true
NOW=NOW+1.2
RunTimers()
assert(SoundCount()==1,"entering combat during the quiet window lost aura sounds for the fight")
COMBAT=false
A.FlushPending()
assert(SoundCount()==1 and Alerts.pending==false,"combat end keeps aura sounds clean")
C.state.muteSounds=true
Alerts.SyncAuraSounds()
assert(SoundCount()==0,"mute drops registrations")
C.state.muteSounds=false
Alerts.SyncAuraSounds()
assert(SoundCount()==1)
C.state.soundQuietUntil=NOW+2
Alerts.SyncAuraSounds()
Alerts.ReleaseAll()
NOW=NOW+3
RunTimers()
assert(SoundCount()==0,"release wins over a pending quiet timer")
s1.ov={sound="kit:316446",lossSound="kit:316531"}
Alerts.SyncAuraSounds()
assert(SoundCount()==2,"mapped CDM kits register native gain and loss sounds")
local nativeFiles={}
for _,row in pairs(auraSounds) do nativeFiles[row.trigger]=row.file end
assert(nativeFiles[0]==7466070 and nativeFiles[2]==7466901,
    "native aura sounds use the Blizzard CDM kit's actual FileDataID")
s1.ov={sound="kit:353387"}
Alerts.SyncAuraSounds()
assert(SoundCount()==1 and Alerts.IsKit("kit:353387")==false,
    "Short CDM kit also uses native file registration on Retail and Forever")
for _,row in pairs(auraSounds) do assert(row.file==7962208,"Short kit FileDataID") end
s1.ov={}
Alerts.SyncAuraSounds()
assert(SoundCount()==0,"mapped kit registrations are released")

------------------------------------------------------------------ allocation-free retarget
A.Sync("buf")
collectgarbage("collect")
collectgarbage("stop")
mem=collectgarbage("count")
for _=1,500 do A.TargetChanged();RunTimers() end
grew=collectgarbage("count")-mem
collectgarbage("restart")
assert(grew<1,"retarget refresh allocates nothing ("..grew.." KB)")

do
------------------------------------------------------------------ "both" entries watch both units
-- Resolve gives every entry one unit; "both" comes only from the per-spell
-- "Track on" choice. A both entry has a group in each container and counts
-- in the player part; player places come first, and on a bar longer than
-- one line the target part starts after the lines the layout reserves.
C.views.c2=View("c2",2)
local both=C.views.c2
both.perRow,both.size,both.height,both.spacing,both.grow=2,30,100,2,1
local w1=Aura("c2","b81","b","both",Set(8101),{selfAura=true})
local w2=Aura("c2","b82","b","both",Set(8201),{selfAura=false})
local w3=Aura("c2","a83","a","player",Set(8301))
local w4=Aura("c2","d84","d","target",Set(8401))
Plan("c2",2,{w1,w2,w3,w4})
count=#containers
A.Sync("c2")
assert(#containers==count+2,"one container per unit")
local bothP,bothT=Live("c2","player"),Live("c2","target")
local bp,bt=R[bothP],R[bothT]
assert(#bp.order==3 and #bt.order==3,"each unit: its own entries plus the both entries")
assert(bp.groups.g1.cand.includeSpellIDs[8101] and bp.groups.g2.cand.includeSpellIDs[8201] and bp.groups.g3.cand.includeSpellIDs[8301])
assert(bt.groups.g1.cand.includeSpellIDs[8101] and bt.groups.g2.cand.includeSpellIDs[8201] and bt.groups.g3.cand.includeSpellIDs[8401])
assert(bp.groups.g1.filter=="HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY" and bp.groups.g3.filter=="HELPFUL|INCLUDE_NAME_PLATE_ONLY","player side: own buffs, any caster for custom")
assert(bt.groups.g1.filter=="HARMFUL|PLAYER" and bt.groups.g3.filter=="HARMFUL|PLAYER","target side: own debuffs only")
assert(bp.groups.g2.layout.layoutIndex==2 and bt.groups.g2.layout.layoutIndex==2 and bt.groups.g3.layout.layoutIndex==4,
    "a both entry keeps its plan place in both rows")
-- rows: only target entries take the target part; a both entry counts in
-- the player part whatever Blizzard's selfAura hint says. Player part b81
-- + b82 + a83 (two lines at two per row), target part d84 two 30 px lines
-- plus spacing further down: four entries never fit one line of two, so
-- the row is neither fixed nor split and both containers sit at the
-- bar's growth point (centered: TOP), the target one two lines on.
assert(A.TargetRow(w4) and not A.TargetRow(w1) and not A.TargetRow(w2) and not A.TargetRow(w3),"row rule: target entries only")
assert(A.TargetRow({unit="target",selfAura=true}) and not A.TargetRow({unit="player",selfAura=false})
    and not A.TargetRow({unit="both",selfAura=false}),"the row is the unit alone: selfAura plays no part")
local c2Host=C.bars.c2.auraHost
assert(#bp.points==1 and bp.points[1][1]=="TOP" and bp.points[1][2]==c2Host and bp.points[1][3]=="TOP" and bp.points[1][4]==0
    and bp.points[1][5]==0,"player part at the growth point")
assert(#bt.points==1 and bt.points[1][1]=="TOP" and bt.points[1][2]==c2Host
    and bt.points[1][3]=="TOP" and bt.points[1][4]==0 and bt.points[1][5]==-64,"target part after the two reserved player lines")
-- no player entry: the target part starts at the growth point
Plan("c2",2,{w4})
A.Sync("c2")
assert(#bt.points==1 and bt.points[1][1]=="TOP" and bt.points[1][2]==c2Host and bt.points[1][4]==0 and bt.points[1][5]==0
    and not Live("c2","player"),"a bar of tracked debuffs starts at the growth point")
-- a both entry and a debuff fit one centered line of two: the both entry
-- is the player part, and the row splits at the center after it
Plan("c2",2,{w2,w4})
A.Sync("c2")
assert(Live("c2","player")==bothP,"the player container back from the pool")
assert(bp.groups.g1.cand.includeSpellIDs[8201] and bt.groups.g1.cand.includeSpellIDs[8201]
    and bt.groups.g2.cand.includeSpellIDs[8401],"the both entry in both containers")
assert(#bp.order==3 and bp.groups.g1.enabled and bp.groups.g2.enabled==false and bp.groups.g3.enabled==false
    and bt.groups.g1.enabled and bt.groups.g2.enabled and bt.groups.g3.enabled==false,
    "the pooled containers keep their groups: the surplus ones switched off")
assert(#bp.points==1 and bp.points[1][1]=="TOPRIGHT" and bp.points[1][2]==c2Host and bp.points[1][3]=="TOP"
    and bp.points[1][4]==-1 and bp.points[1][5]==0,"the both entry ends at the center")
assert(#bt.points==1 and bt.points[1][1]=="TOPLEFT" and bt.points[1][2]==c2Host and bt.points[1][3]=="TOP"
    and bt.points[1][4]==1 and bt.points[1][5]==0,"the target part starts at the center")
Plan("c2",2,{w1,w2,w3,w4})
A.Sync("c2")
assert(#bt.points==1 and bt.points[1][1]=="TOP" and bt.points[1][2]==c2Host and bt.points[1][4]==0 and bt.points[1][5]==-64
    and #bp.points==1 and bp.points[1][1]=="TOP" and bp.points[1][4]==0,"back to the reserved lines")
do
    local chunk=loadfile(root.."/MSUF_Suite_CooldownManager/Layout.lua")
    if chunk then
        local C3={EMPTY={},views={c2=both},plans={c2=C.plans.c2},bars={},entries={},Diagnostics={},state={px=1},Auras={TargetRow=A.TargetRow},AuraTimers=C.AuraTimers,Const=C.Const,Grid=C.Grid,
            Visibility={Paint=function() end},DisplayRules={Follow=function() end}}
        assert(loadfile(root.."/MSUF_Suite_CooldownManager/FrameAnchors.lua"))("MSUF_Suite_CooldownManager",{NS=NS,Suite=S,CDM=C3})
        chunk("MSUF_Suite_CooldownManager",{NS=NS,Suite=S,CDM=C3})
        C3.Layout.Apply("c2")
        local lb=C3.bars.c2
        -- the layout reserves the lines the aura layer offsets by: three
        -- player-part entries (two lines of two), then the target line
        local lines1,lines2=C3.Diagnostics.BarLines(lb.key)
        assert(lines1==2 and lines2==1,"the real layout reserves two player lines and the target line")
        assert(Args(lb.frame,"SetSize")[1]==62 and Args(lb.frame,"SetSize")[2]==94,"footprint: two per line, three lines")
    end
end
-- fixed places: both units of an entry share its cell (only one of them
-- can match: own buffs on you, own debuffs on a hostile target)
both.keepSlots=true
A.Sync("c2")
local fixedP,fixedT=Live("c2","player"),Live("c2","target")
local cells=C.bars.c2.cells
assert(R[Acquired(fixedP,"s1")].allPoints==cells[1] and R[Acquired(fixedT,"s1")].allPoints==cells[1],"one cell for both units")
assert(R[Acquired(fixedP,"s2")].allPoints==cells[2] and R[Acquired(fixedT,"s2")].allPoints==cells[2])
assert(R[Acquired(fixedP,"s3")].allPoints==cells[3] and R[Acquired(fixedT,"s3")].allPoints==cells[4],"single-unit entries on their own cells")
both.keepSlots=false
A.Sync("c2")
assert(Live("c2","player")==bothP and Live("c2","target")==bothT,"compact pair back from the pool")
OwnAnchors("both entries")

------------------------------------------------------------------ friendly target pause
-- Own debuffs on a friendly unit bypass spell-ID filters (12.1.0 shows all
-- of them), so every target container pauses while the target is friendly.
-- Container-level switches only, legal in combat, nothing while it holds.
local function TargetStates(state)
    for _,c in ipairs(containers) do
        local s=R[c]
        if s.unit=="target" and s.shown~=false and s.adds>0 and s.pausable then
            if s.enabled~=state then return false end
        end
    end
    return true
end
-- The bars' own target containers pause. A stack sensor inside an aura
-- button pauses through its owner: a paused container clears its buttons,
-- which hides them and every container inside (Blizzard's slot frames hide
-- on clear), so those are not counted here.
for _,c in ipairs(containers) do
    local s=R[c]
    if s.unit=="target" and s.enabled and s.shown~=false and not R[s.parent].button then s.pausable=true end
end
local upd=bt.updates
FRIENDLY=true
A.TargetChanged()
assert(bt.enabled==false and TargetStates(false),"friendly target: every target container paused at once")
assert(bp.enabled==true,"player containers keep running")
RunTimers()
assert(bt.updates==upd,"a paused container is not refreshed")
local sets=LogCount(bothT,"SetEnabled")
A.TargetChanged();A.TargetChanged()
RunTimers()
assert(LogCount(bothT,"SetEnabled")==sets and bt.updates==upd,"still friendly: no container call")
-- a sync while friendly builds new target containers paused
both.pandemic=false
A.Sync("c2")
local fresh=Live("c2","player")
local freshT
for _,c in ipairs(containers) do if R[c].parent==C.bars.c2.auraHost and R[c].unit=="target" and R[c].shown then freshT=c end end
assert(fresh~=bothP and freshT and R[freshT].enabled==false,"new target container starts paused")
both.pandemic=true
A.Sync("c2")
assert(Live("c2","player")==bothP and bt.enabled==false,"pooled target container comes back paused")
-- in combat: a duel starts (UNIT_FACTION) and the disposition flips
COMBAT=true
local addsNow=bp.adds+bt.adds
FRIENDLY=false
A.TargetReaction()
assert(bt.enabled==true and TargetStates(true) and bp.adds+bt.adds==addsNow,"hostile again: resumed in combat, no structure")
sets=LogCount(bothT,"SetEnabled")
local asks=assistCalls
A.TargetReaction()
assert(LogCount(bothT,"SetEnabled")==sets and assistCalls==asks+1,"unchanged disposition: one check, no call")
FRIENDLY=Secret()
A.TargetReaction()
assert(bt.enabled==true,"an unreadable disposition never pauses")
FRIENDLY=true
A.TargetReaction()
assert(bt.enabled==false,"friendly again in combat: paused")
FRIENDLY=false
upd=bt.updates
sets=LogCount(bothT,"SetEnabled")
A.TargetChanged()
-- Blizzard's SetEnabled reparses a container that turns on: no second
-- UpdateAllAuras for it, and nothing waits for the next frame.
assert(bt.enabled==true and LogCount(bothT,"SetEnabled")==sets+1 and bt.updates==upd and TargetStates(true)
    and timerCount==0,"hostile retarget: resumed at once, SetEnabled reparses it")
A.TargetChanged()
assert(LogCount(bothT,"SetEnabled")==sets+1 and bt.updates==upd+1,"the next retarget refreshes the running container once")
COMBAT=false
FRIENDLY=false
-- Visibility hides the bar (its rule, or opacity 0): the containers hide
-- with it, so invisible buttons take no mouse or tooltip and no aura work
-- runs. Container writes only, in combat too; not a retirement.
COMBAT=true
A.SetBarMouse("c2",false)
assert(bp.shown==false and bt.shown==false and bp.enabled and bt.enabled,"hidden with the bar, in combat")
local shownCalls=Calls(bothP,"SetShown")+Calls(bothT,"SetShown")
A.SetBarMouse("c2",false)
assert(Calls(bothP,"SetShown")+Calls(bothT,"SetShown")==shownCalls,"unchanged: no call")
COMBAT=false
both.pandemic=false
A.Sync("c2")
local hiddenNew=Live("c2","player")
assert(hiddenNew==nil,"a container built while the bar is hidden starts hidden")
A.SetPreview(true)
A.SetPreview(false)
both.pandemic=true
A.Sync("c2")
assert(bp.shown==false,"a pooled container comes back hidden")
A.SetBarMouse("c2",true)
assert(bp.shown==true and bt.shown==true and Live("c2","player")==bothP,"shown again with the bar")
A.SetPreview(true)
assert(bp.shown==false,"the preview still draws compact entries on their cells")
;(function() -- the main chunk has no room for more locals
    local gate,runs=C.MissingGlowGate,0
    C.MissingGlowGate=function() runs=runs+1 end
    A.SetBarMouse("c2",false)
    A.SetBarMouse("c2",false)
    assert(runs==1,"a hidden bar's missing glows are told once")
    A.SetBarMouse("c2",true)
    assert(runs==2,"the bar seen again lights them")
    C.MissingGlowGate=gate
end)()
assert(bp.shown==false,"showing the bar keeps the preview rule")
A.SetPreview(false)
assert(bp.shown==true)
C.plans.c2=nil
A.Release("c2")

end

do
------------------------------------------------------------------ overlays follow their icons
-- An overlay slot sits on its icon (SetAllPoints) but is the container's
-- child: the layout switches it with the icon's shown state, in combat too.
C.views.uti=View("uti",1)
local uti=C.views.uti
uti.showAura,uti.hideReady,uti.maxIcons=true,true,0
local utiHost=L.EnsureBar("uti").frame
local function UtiIcon(shown) local icon=CreateFrame("Frame",nil,utiHost);icon.layShown=shown;return icon end
local function Over(key,icon,extra)
    local e={key=key,src="b",id=tonumber(key:sub(2)),family=1,hasAura=true,unit="both",auraIDs=Set(tonumber(key:sub(2))*100+1),
        ov=C.EMPTY,icon=icon,slot="uti",linked=C.EMPTY}
    if extra then for k,v in pairs(extra) do e[k]=v end end
    return e
end
local q1,q2,q3=Over("b91",UtiIcon(true)),Over("b92",UtiIcon(false)),Over("b93",UtiIcon(nil))
Plan("uti",1,{q1,q2,q3})
count=#containers
A.Sync("uti")
assert(#containers==count+2,"overlay container per unit")
local qc,qt=Live("uti","player",true),Live("uti","target",true)
local qp,qs=R[qc],R[qt]
assert(#qp.order==3 and #qs.order==3,"a both entry has a slot in each container")
assert(R[Acquired(qc,"s1")].allPoints==q1.icon and R[Acquired(qt,"s1")].allPoints==q1.icon,"both slots on the icon")
assert(qp.slots.s1.enabled==true and qp.slots.s2.enabled==false and qp.slots.s3.enabled==false,"slots start with their icon")
assert(qs.slots.s1.enabled==true and qs.slots.s2.enabled==false and qs.slots.s3.enabled==false)
-- hideReady edges in combat: container switches only
COMBAT=true
local structure=qp.adds+qs.adds
q2.icon.layShown=true
A.OverlayShown(q2,true)
assert(qp.slots.s2.enabled==true and qs.slots.s2.enabled==true,"icon shown: its overlay shows")
q1.icon.layShown=false
A.OverlayShown(q1,false)
assert(qp.slots.s1.enabled==false and qs.slots.s1.enabled==false,"icon hidden: its overlay goes with it")
assert(qp.adds+qs.adds==structure and A.pending.uti==nil,"no structural work")
local switches=LogCount(qc,"SlotEnabled")+LogCount(qt,"SlotEnabled")
A.OverlayShown(q1,false);A.OverlayShown(q2,true);A.OverlayShown(q2,true)
assert(LogCount(qc,"SlotEnabled")+LogCount(qt,"SlotEnabled")==switches,"unchanged state: no call")
-- an in-combat resolve pools q2's icon and binds it to another entry: the
-- old slot never shows the old spell's aura on the new spell's icon
local reused=q2.icon
A.OverlayShown(q2,false,reused)
q2.icon=nil
local q4=Over("b94",reused)
A.OverlayShown(q4,true)
assert(qp.slots.s2.enabled==false and qs.slots.s2.enabled==false,"a rebound icon keeps the old slot off")
A.OverlayShown(nil,false,reused)
A.OverlayShown({icon=UtiIcon(true)},true)
A.OverlayShown(nil,true)
COMBAT=false
-- out of combat the rebuild keys the slot to the entry on the icon
Plan("uti",1,{q1,q4,q3})
A.Sync("uti")
assert(qp.slots.s2.enabled==true and qp.slots.s2.cand.includeSpellIDs[9401] and not qp.slots.s2.cand.includeSpellIDs[9201],
    "slot follows the new entry")
assert(qp.slots.s1.enabled==false,"a rebuild keeps a hidden icon's overlay off")
-- maxIcons: an icon behind maxIcons icons that never hide gets no slot
uti.hideReady,uti.maxIcons=false,1
q1.icon.layShown=true
A.Sync("uti")
assert(qp.slots.s1.enabled==true and qp.slots.s2.enabled==false and qp.slots.s3.enabled==false,"only the first icon can show")
uti.hideReady=true
A.Sync("uti")
assert(qp.slots.s2.enabled==true,"with hideReady any icon may move up")
q1.ov={hideReady=false}
A.Sync("uti")
assert(qp.slots.s2.enabled==false,"per-spell rule: the first icon always holds the one place")
-- A conditionally hidden icon can give up its position even with hideReady disabled.
q1.icon.layShown=false
for _,rule in ipairs({"procOnly","usableOnly","hideEmpty"}) do
    q1.ov={hideReady=false,[rule]=true}
    q1.hideEmpty=rule=="hideEmpty"
    A.Sync("uti")
    assert(qp.slots.s2.enabled and qs.slots.s2.enabled,rule.." lost the next player or target overlay")
    uti.cooldownFixed=true
    A.Sync("uti")
    assert(not qp.slots.s2.enabled and not qs.slots.s2.enabled,"fixed slots must reserve the first place")
    uti.cooldownFixed=false
end
q1.hideEmpty,q1.icon.layShown=nil,true
q1.ov=C.EMPTY
local ph=Over("p1",UtiIcon(true),{src="p",hasAura=false})
Plan("uti",1,{ph,q1,q4,q3})
A.Sync("uti")
assert(qp.enabled==false and qs.enabled==false,"a placeholder never hides and holds the one place: nothing to overlay")
uti.maxIcons=0
Plan("uti",1,{q1,q4,q3})
A.Sync("uti")
assert(Live("uti","player",true)==qc and qp.slots.s1.enabled==true and qp.slots.s2.enabled==true and qp.adds==3,"all back from the pool, no new slots")
-- the switch costs nothing for icons without an overlay and allocates nothing
local plain={icon=UtiIcon(true)}
collectgarbage("collect")
collectgarbage("stop")
mem=collectgarbage("count")
for _=1,2000 do A.OverlayShown(plain,true);A.OverlayShown(q1,true);A.OverlayShown(nil,false) end
grew=collectgarbage("count")-mem
collectgarbage("restart")
assert(grew<1,"overlay switch allocates nothing ("..grew.." KB)")
-- 12.1.0: no slot enable flag; a hidden icon's slot carries NONE and gets
-- the current spell list back when it shows
V125=false
C.views.c3=View("c3",1)
local legacy=C.views.c3
legacy.showAura,legacy.hideReady,legacy.maxIcons=true,true,0
local c3Host=L.EnsureBar("c3").frame
local r1={key="b96",src="b",family=1,hasAura=true,unit="player",auraIDs=Set(9601),ov=C.EMPTY,slot="c3",linked=C.EMPTY,
    icon=CreateFrame("Frame",nil,c3Host)}
r1.icon.layShown=true
Plan("c3",1,{r1})
A.Sync("c3")
local lc=Live("c3","player",true)
local ls=R[lc]
assert(ls.slots.s1.cand.includeSpellIDs[9601],"12.1.0 overlay live")
COMBAT=true
r1.icon.layShown=false
A.OverlayShown(r1,false)
assert(ls.slots.s1.cand.maxDuration==0 and not ls.slots.s1.cand.includeSpellIDs,"12.1.0: NONE while the icon is hidden")
COMBAT=false
r1.auraIDs=Set(9602)
local candWrites=LogCount(lc,"SlotCandidates")
A.Sync("c3")
assert(ls.slots.s1.cand.maxDuration==0 and LogCount(lc,"SlotCandidates")==candWrites,"a resync while hidden keeps NONE")
COMBAT=true
r1.icon.layShown=true
A.OverlayShown(r1,true)
assert(ls.slots.s1.cand.includeSpellIDs[9602] and not ls.slots.s1.cand.includeSpellIDs[9601],"back with the current list")
COMBAT=false
V125=true
-- overlays hide with their cooldown bar
COMBAT=true
A.SetBarMouse("uti",false)
assert(qp.shown==false and qs.shown==false and qp.enabled,"overlay containers hidden with the bar")
A.SetBarMouse("uti",true)
assert(qp.shown==true and qs.shown==true)
COMBAT=false
C.plans.uti,C.plans.c3=nil,nil
A.Release("uti");A.Release("c3")

end

do
------------------------------------------------------------------ mixed rows and columns on the containers
-- The aura layer takes fixed and split from Layout.FixedAuras. A mixed
-- column (vertical on one line, or one icon per line) and a start or end
-- aligned mixed row on one line: slots on the entries' plan cells. A
-- centered mixed row on one line: compact, split at the center. Longer
-- mixed bars: compact, the target container the reserved player lines on.
C.views.c3=View("c3",2)
local mv=C.views.c3
mv.size,mv.height,mv.spacing,mv.perRow,mv.vertical,mv.align,mv.grow,mv.maxIcons=30,100,2,10,true,1,1,0
local m1=Aura("c3","a3101","a","player",Set(3101))
local m2=Aura("c3","d3102","d","target",Set(3102))
local m3=Aura("c3","b3103","b","player",Set(3103))
local m4=Aura("c3","b3104","b","target",Set(3104))
Plan("c3",2,{m1,m2,m3,m4})
local mHost=L.EnsureBar("c3").auraHost
-- A live slot on cell i (watching spell id, when given).
local function OnCell(c,i,id)
    local cell=C.bars.c3.cells[i]
    for _,g in pairs(R[c].slots) do
        local inc=g.cand and g.cand.includeSpellIDs
        if R[g.buttons[1]].allPoints==cell and g.enabled and inc and (id==nil or inc[id]) then return true end
    end
    return false
end
local function Fixed(label)
    local p,t=Live("c3","player"),Live("c3","target")
    assert(p and t and Count(R[p].groups)==0 and Count(R[t].groups)==0,label..": slot containers")
    assert(OnCell(p,1,3101) and OnCell(t,2,3102) and OnCell(p,3,3103) and OnCell(t,4,3104),
        label..": every entry on its plan cell, in the bar's order")
    assert(not OnCell(p,2) and not OnCell(p,4) and not OnCell(t,1) and not OnCell(t,3),
        label..": each unit only on its own entries' cells")
    for _,c in ipairs({p,t}) do
        local pt=R[c].points
        assert(#pt==1 and pt[1][1]=="TOPLEFT" and pt[1][2]==mHost and pt[1][3]=="TOPLEFT","slot containers sit on the host")
    end
end
local function Split(label,edge,gap)
    local p,t=Live("c3","player"),Live("c3","target")
    local ps,ts=R[p],R[t]
    assert(Count(ps.slots)==0 and Count(ts.slots)==0 and ps.groups.g2 and ts.groups.g2,label..": compact containers")
    local pp,tp=ps.points,ts.points
    assert(#pp==1 and pp[1][1]==edge.."RIGHT" and pp[1][2]==mHost and pp[1][3]==edge and pp[1][4]==-gap/2 and pp[1][5]==0,
        label..": the player part ends at the center")
    assert(#tp==1 and tp[1][1]==edge.."LEFT" and tp[1][2]==mHost and tp[1][3]==edge and tp[1][4]==gap/2 and tp[1][5]==0,
        label..": the target part starts at the center")
    assert(ps.groups.g1.layout.groupSpacing==gap and ts.groups.g1.layout.groupSpacing==gap,
        label..": the parts one group gap apart, like two icons of the row")
    assert(ps.flow.axis==0 and ts.flow.axis==0 and ps.flow.anchor==ts.flow.anchor and ps.flow.h==1 and ts.flow.h==1
        and ps.flow.line==ts.flow.line,label..": both parts flow the same way")
end
local function Compact(label,point,dx,dy)
    local p,t=Live("c3","player"),Live("c3","target")
    local pp,tp=R[p].points,R[t].points
    assert(Count(R[p].slots)==0 and Count(R[t].slots)==0,label..": compact containers")
    assert(#pp==1 and pp[1][1]==point and pp[1][2]==mHost and pp[1][3]==point and pp[1][4]==0 and pp[1][5]==0,
        label..": the player part at the growth point")
    assert(#tp==1 and tp[1][1]==point and tp[1][2]==mHost and tp[1][3]==point and tp[1][4]==dx and tp[1][5]==dy,
        label..": the target part after the reserved player lines")
end
-- a vertical bar on one line: a mixed column, fixed in the bar's order
A.Sync("c3")
Fixed("vertical mixed column")
assert(not Holder(C.bars.c3.cells[1]),"a mixed column shows no placeholders without showMissing")
-- horizontal and centered on one line: compact, split at the center
mv.vertical=false
A.Sync("c3")
Split("centered mixed row","TOP",2)
mv.spacing=4
A.Sync("c3")
Split("wider spacing","TOP",4)
mv.spacing,mv.grow=2,2
A.Sync("c3")
Split("growing up","BOTTOM",2)
assert(R[Live("c3","player")].flow.anchor=="BOTTOMLEFT","growing up: flow from the bottom")
mv.grow=1
-- start or end aligned on one line: fixed in the bar's order
mv.align=2
A.Sync("c3")
Fixed("start-aligned mixed row")
mv.align=3
A.Sync("c3")
Fixed("end-aligned mixed row")
mv.align=1
-- one icon per line: a mixed column
mv.perRow=1
A.Sync("c3")
Fixed("one icon per line")
-- longer than a line: compact, the target part a line on (two per line:
-- one player line, 30 px icon plus 2 px spacing)
mv.perRow=2
A.Sync("c3")
Compact("mixed row over two lines","TOP",0,-32)
do
    -- Player and target rows account for all selected auras, including
    -- ordinary buffs, potions, explicit "both" and late debuffs.
    local pot=Aura("c3","a1236994","a","player",Set(1236994))
    mv.maxIcons=2
    local both=Aura("c3","a3105","a","both",Set(3105))
    Plan("c3",2,{m1,both,pot})
    A.Sync("c3")
    Compact("both and a late potion","TOP",0,-64)
    assert(R[Live("c3","target")].groups.g1.cand.includeSpellIDs[3105]
        and R[Live("c3","player")].groups.g3.cand.includeSpellIDs[1236994],"both and potion need independent bindings")
    Plan("c3",2,{m1,m2,m3,m4,pot})
    A.Sync("c3")
    Compact("late player buff pushes target row down","TOP",0,-64)
    assert(R[Live("c3","target")].groups.g2.cand.includeSpellIDs[3104],"late target debuff missing")
    mv.perRow=7
    A.Sync("c3")
    Split("potion in a centered mixed row","TOP",2)
    local group=R[Live("c3","player")].groups.g3
    assert(group and group.filter=="HELPFUL|INCLUDE_NAME_PLATE_ONLY" and group.cand.includeSpellIDs[1236994]
        and group.layout.layoutIndex==5 and group.max==1,"native player filter follows the selected potion")
    mv.keepSlots,mv.showMissing=true,true
    A.Sync("c3")
    Fixed("fixed entries beyond the old cap")
    assert(OnCell(Live("c3","player"),5,1236994) and Holder(C.bars.c3.cells[5]),"late entry lost its slot or placeholder")
    mv.keepSlots,mv.showMissing=false,false
    mv.maxIcons,mv.perRow=0,2
    Plan("c3",2,{m1,m2,m3,m4})
end
mv.align=2
A.Sync("c3")
Compact("start-aligned row over two lines","TOPLEFT",0,-32)
mv.align,mv.vertical=1,true
A.Sync("c3")
Compact("vertical bar over two columns","LEFT",32,0)
assert(R[Live("c3","player")].flow.axis==1,"vertical flow")
mv.vertical,mv.perRow=false,10
-- one part only: never split, the part at the growth point
Plan("c3",2,{m1,m3})
A.Sync("c3")
local lone=R[Live("c3","player")].points
assert(#lone==1 and lone[1][1]=="TOP" and lone[1][2]==mHost and lone[1][4]==0 and not Live("c3","target"),
    "buffs only: the row at the growth point")
Plan("c3",2,{m2,m4})
A.Sync("c3")
lone=R[Live("c3","target")].points
assert(#lone==1 and lone[1][1]=="TOP" and lone[1][2]==mHost and lone[1][4]==0 and lone[1][5]==0 and not Live("c3","player"),
    "target debuffs only: the row at the growth point")
Plan("c3",2,{m1,m2,m3,m4})
A.Sync("c3")
Split("both parts again","TOP",2)
-- the layout's rule decides, and nothing else: forced answers are obeyed
-- (keepSlots and showMissing are the layout's to read)
local rule,asked=L.FixedAuras,0
L.FixedAuras=function(view,entries)
    asked=asked+1
    assert(view==mv and entries==C.plans.c3.entries,"the rule sees the bar's view and entries")
    return true,true,false
end
A.Sync("c3")
Fixed("the layout says fixed")
assert(asked==1,"one rule call per sync")
L.FixedAuras=function() return false,false,false,1 end
A.Sync("c3")
assert(R[Live("c3","player")].groups.g2 and OnCell(Live("c3","target"),2,3102)
    and OnCell(Live("c3","target"),4,3104),"preset procs must flow independently of fixed target and recipient cells")
L.FixedAuras=function() return false,false,true end
mv.align=2
A.Sync("c3")
Split("the layout says split","TOP",2)
L.FixedAuras=function() return false,false,false end
mv.keepSlots,mv.showMissing=true,true
A.Sync("c3")
Compact("the layout says compact","TOPLEFT",0,-32)
assert(not Holder(C.bars.c3.cells[2]),"compact: no placeholders")
L.FixedAuras=rule
mv.keepSlots,mv.showMissing,mv.align=false,false,1
A.Sync("c3")
Split("the real rule again","TOP",2)
OwnAnchors("mixed rows and columns")
C.plans.c3=nil
A.Release("c3")

end

do
------------------------------------------------------------------ sounds for both units
-- "both" is no unit token: Blizzard entries register for the player, and
-- for the target too unless the catalog calls the aura a self aura.
for id in pairs(auraSounds) do auraSounds[id]=nil end
local y1=Aura("buf","b87","b","both",Set(87),{selfAura=true,ov={sound="file:887"}})
local y2=Aura("buf","b88","b","both",Set(88),{selfAura=false,ov={sound="file:888",lossSound="file:889"}})
Plan("buf",2,{y1,y2})
Alerts.SyncAuraSounds()
local units={}
for _,row in pairs(auraSounds) do units[row.spell..row.unit..row.trigger]=true end
assert(SoundCount()==5,"one self aura, two both-unit sounds")
assert(units["87player0"] and not units["87target0"],"a self aura sounds for the player only")
assert(units["88player0"] and units["88target0"] and units["88player2"] and units["88target2"],"gain and loss on both units")
Alerts.ReleaseAll()
assert(SoundCount()==0)

end

-- Stack choices, glow styles and kit sounds: a function of its own (the
-- main chunk is near Lua's 200-local limit).
local function Features()
------------------------------------------------------------------ helpers over the fakes
local function Under(obj,root)
    local s=R[obj]
    local parent=s and s.parent
    while parent do
        if parent==root then return true end
        parent=R[parent].parent
    end
    return false
end
local function Find(root,pred)
    local out={}
    for obj,s in pairs(R) do if Under(obj,root) and pred(obj,s) then out[#out+1]=obj end end
    return out
end
local function Child(parent,kind)
    for obj,s in pairs(R) do if s.parent==parent and s.kind==kind then return obj end end
end
-- A texture carrying a flipbook loop (the glow's flipbook), and whether a
-- clipping gate lies between it and the button (the stack glow's).
local function IsFlip(obj,s)
    if s.kind~="Texture" then return false end
    local group=Child(obj,"AnimationGroup")
    return group~=nil and Child(group,"FlipBook")~=nil
end
local function Gated(obj,root)
    local parent=R[obj].parent
    while parent and parent~=root do
        if R[parent].calls.SetClipsChildren then return true end
        parent=R[parent].parent
    end
    return false
end
-- The parts of one glow, from its flipbook texture.
local function GlowParts(flip)
    local frame=R[flip].parent
    local ring=Child(frame,"Frame")
    local pulse=Child(ring,"AnimationGroup")
    local edges=Find(ring,function(_,s) return s.kind=="Texture" end)
    return {frame=frame,flip=flip,ring=ring,pulse=pulse,fade=Child(pulse,"Alpha"),edges=edges,
        loop=Child(flip,"AnimationGroup")}
end
-- The "glow while active" parts of one aura button (not its pandemic glow).
local function AuraGlow(button)
    local pan=R[button].bind.panRegion
    local flips=Find(button,function(obj,s) return IsFlip(obj,s) and not Gated(obj,button) and not (pan and Under(obj,pan)) end)
    assert(#flips==1,"one aura glow per button")
    return GlowParts(flips[1])
end
-- The pandemic window of one aura button: the bound region and the glow
-- inside it.
local function PandemicGlow(button)
    local region=R[button].bind.panRegion
    assert(region and R[region].parent==button,"the pandemic region is bound and sits in its button")
    local flips=Find(region,IsFlip)
    assert(#flips==1,"one pandemic glow per button")
    local g=GlowParts(flips[1])
    g.region=region
    return g
end
local function Near(a,b) return math.abs(a-b)<1e-6 end
local function CountFormatters()
    local n=0
    for _,f in ipairs(formatters) do if f.points and f.points[1].format=="" then n=n+1 end end
    return n
end
local function Fire(frame,key) R[frame].scripts[key](frame) end

do
------------------------------------------------------------------ stack text color: shared count formatters
-- stackColorAt N: one numeric rule formatter per (N, color), shared by
-- every button of every container. Nothing below two applications, plain
-- from two, colored from N (N = 1 colors a single application too).
C.views.c4=View("c4",2)
local sv=C.views.c4
local made=CountFormatters()
local t1=Aura("c4","a4101","a","player",Set(4101),{ov={stackColorAt=3,stackColor="00ff00"}})
local t2=Aura("c4","a4102","a","player",Set(4102),{ov={stackColorAt=3,stackColor="00ff00"}})
local t3=Aura("c4","a4103","a","player",Set(4103),{ov={stackColorAt=1}})
local t4=Aura("c4","a4104","a","player",Set(4104),{ov={stackColorAt=2,stackColor="3366ff"}})
local t5=Aura("c4","a4105","a","player",Set(4105))
local t6=Aura("c4","d4106","d","target",Set(4106),{ov={stackColorAt=3,stackColor="00ff00"}})
Plan("c4",2,{t1,t2,t3,t4,t5,t6})
A.Sync("c4")
local sc,st=Live("c4","player"),Live("c4","target")
assert(#R[sc].order==5 and #R[st].order==1)
local f1=R[Acquired(sc,"g1")].bind.countFormatter
assert(f1,"stack color binds a count formatter")
for _,key in ipairs({"g1","g2"}) do
    assert(R[Acquired(sc,key)].bind.countFormatter==f1,"one formatter per (N, color): every shown button")
end
assert(R[Acquired(st,"g1")].bind.countFormatter==f1,"shared across containers")
local f3,f4=R[Acquired(sc,"g3")].bind.countFormatter,R[Acquired(sc,"g4")].bind.countFormatter
assert(f3 and f4 and f3~=f1 and f4~=f1 and f3~=f4,"a new signature, a new formatter")
assert(R[Acquired(sc,"g5")].bind.count and R[Acquired(sc,"g5")].bind.countFormatter==nil,"no stack color: Blizzard's plain count")
assert(CountFormatters()==made+3,"three signatures, three formatters")
local p=f1.points
assert(#p==3 and p[1].threshold==0 and p[1].format=="" and p[2].threshold==2 and p[2].format=="%d"
    and p[3].threshold==3 and p[3].format=="|cff00ff00%d|r","breakpoints: hidden, plain, colored")
assert(f1:FormatNumber(0)=="" and f1:FormatNumber(1)=="" and f1:FormatNumber(2)=="2"
    and f1:FormatNumber(3)=="|cff00ff003|r" and f1:FormatNumber(12)=="|cff00ff0012|r","colored from N")
assert(#f3.points==2 and f3.points[2].threshold==1 and f3:FormatNumber(0)=="" and f3:FormatNumber(1)=="|cffff5a3c1|r",
    "N = 1 colors one application, default color ff5a3c")
assert(#f4.points==2 and f4:FormatNumber(1)=="" and f4:FormatNumber(2)=="|cff3366ff2|r","N = 2: no plain step")
-- A specialization's explicit default color ("", over a shared color) is
-- the default color: the same signature and formatter.
t3.ov={stackColorAt=1,stackColor=""}
A.Sync("c4")
assert(R[Acquired(sc,"g3")].bind.countFormatter==f3 and CountFormatters()==made+3,"stack color \"\": the default color")
t3.ov={stackColorAt=1}
A.Sync("c4")
-- The preview's sample row colors its stacks the same way: "" is the
-- default color, not a color of its own.
do
    local v, parent, row = View("bar",3),CreateFrame("Frame")
    v.barSmooth,v.barWidth,v.barHeight,v.barStacks,v.barStackMax=true,200,18,true,10
    v.barStackColorAt,v.barStackColorAt2,v.barStackColorAt3=2,4,6
    v.barStackColor3="00ff00"
    for _,axis in ipairs({3,4,2,1}) do
        v.fillAxis,v.styleGen=axis,v.styleGen+1
        row=C.AuraButtons.Sample(parent,row,v,{},1001,"Sample")
        local bar,icon=row.part.bar,row.part.icon
        assert(Args(bar,"SetOrientation")[1]==(axis>2 and "VERTICAL" or "HORIZONTAL"))
        assert(Args(bar,"SetReverseFill")[1]==(axis==2 or axis==4))
        assert(Args(bar,"SetValue")[2]==Enum.StatusBarInterpolation.ExponentialEaseOut)
        assert(Args(bar,"SetStatusBarColor")[2]==1 and Args(bar,"SetStatusBarColor")[1]==0,"third color threshold")
        local size=Args(icon,"SetSize")
        assert(size[1]==size[2] and size[1]<=18,"the icon uses the short side")
    end
    local sample=C.AuraButtons.Sample(CreateFrame("Frame"),nil,View("bar",3),{stackColorAt=1,stackColor=""},1001,"Sample")
    local r,g,b=S.RGB(CDM.SPELL_DEFAULTS.stackColor)
    local color=Args(sample.part.count,"SetTextColor")
    assert(color and color[1]==r and color[2]==g and color[3]==b,"sample stack color \"\": the default color")
    sample=C.AuraButtons.Sample(CreateFrame("Frame"),nil,View("bar",3),{stackColorAt=1,stackColor="3366ff"},1001,"Sample")
    r,g,b=S.RGB("3366ff")
    color=Args(sample.part.count,"SetTextColor")
    assert(color[1]==r and color[2]==g and color[3]==b,"sample stack color: the entry's own color")
    -- An entry's icon swap where its rule takes the sample's stacks, else its own icon.
    sample=C.AuraButtons.Sample(CreateFrame("Frame"),nil,View("bar",3),{stackIcon=1,stackIconFile=135002},1001,"Sample")
    assert(Args(sample.part.icon,"SetTexture")[1]==135002,"a sample whose stacks meet the rule shows the swap's icon")
    sample=C.AuraButtons.Sample(CreateFrame("Frame"),nil,View("bar",3),{stackIcon=99,stackIconFile=135002},1001,"Sample")
    assert(Args(sample.part.icon,"SetTexture")[1]==1001,"a sample below the rule keeps its own icon")
end
-- live changes rebind in place while buttons are accessible; an equal
-- signature is no change
local b1=R[Acquired(sc,"g1")]
local binds=b1.bind.countBinds
t1.ov={stackColorAt=3,stackColor="00ff00"}
A.Sync("c4")
assert(b1.bind.countBinds==binds,"same signature: no rebind")
t1.ov={stackColorAt=4,stackColor="00ff00"}
A.Sync("c4")
assert(Live("c4","player")==sc and b1.bind.countBinds==binds+1 and b1.bind.countFormatter.points[3].threshold==4,
    "new N: a new formatter, rebound in place")
assert(R[Acquired(sc,"g2")].bind.countFormatter==f1,"other entries keep theirs")
t1.ov=C.EMPTY
A.Sync("c4")
assert(b1.bind.countFormatter==nil and b1.bind.countBinds==binds+2,"off: the plain binding again")
-- combat: sealed buttons are not touched, the change waits for combat to end
COMBAT=true
t1.ov={stackColorAt=3,stackColor="00ff00"}
A.Sync("c4")
assert(b1.bind.countFormatter==nil and A.pending.c4==true,"combat: deferred")
COMBAT=false
A.FlushPending()
assert(b1.bind.countFormatter==f1 and A.pending.c4==nil,"after combat: the shared formatter")
-- Both clients have the formatter API (C_StringUtil.CreateNumericRuleFormatter):
-- the runtime calls it without a probe.
for _,file in ipairs({"AuraButtons.lua","Icons.lua"}) do
    local handle=assert(io.open(root.."/MSUF_Suite_CooldownManager/"..file,"rb"))
    local text=handle:read("*a")
    handle:close()
    for _,probe in ipairs({"_G.C_StringUtil","_G.C_DurationUtil","AddBreakpoint","formatter.SetBreakpoints then"}) do
        assert(not text:find(probe,1,true),file.." probes "..probe)
    end
end

------------------------------------------------------------------ stack glow: clip gate and application bar
-- stackGlow N: an invisible StatusBar Blizzard fills with the applications
-- (maximum N) from the icon's center, and the glow fixed on the icon inside
-- a gate that clips its children and rides the fill's right edge. Below N
-- the gate lies wholly beside the glow; from N on it holds it. No Lua reads
-- the count.
local sg=Aura("c4","a4201","a","player",Set(4201),{ov={stackGlow=3,glowStyle=2,glowColor="3399ff"}})
Plan("c4",2,{t1,t2,t3,t4,t5,t6,sg})
A.Sync("c4")
local sc2=Live("c4","player")
assert(sc2~=sc and R[sc].enabled==false,"a stack glow is a new binding set")
local gb=Acquired(sc2,"g6")
local bind=R[gb].bind
assert(bind.appBar and bind.appOpts.maxApplications==3 and bind.appBinds==1,"application bar bound with maximum N")
local plain=R[Acquired(sc2,"g1")].bind
assert(plain.appBar and plain.appOpts.maxApplications==1,"entries without a stack glow: bound at 1, gate hidden")
local gates=Find(gb,function(_,s) return s.calls.SetClipsChildren~=nil end)
assert(#gates==1 and Args(gates[1],"SetClipsChildren")[1]==true,"one clipping gate")
local gate=gates[1]
assert(R[R[gate].parent].parent==gb and R[gate].shown==true,"gate shown for N > 0, inside the button's combat gate")
local plainGate=Find(Acquired(sc2,"g1"),function(_,s) return s.calls.SetClipsChildren~=nil end)[1]
assert(R[plainGate].shown==false)
local sbar=bind.appBar
assert(R[sbar].parent==gb and Args(sbar,"SetAlpha")[1]==0,"invisible application bar")
local bp=R[sbar].points
assert(#bp==1 and bp[1][1]=="LEFT" and bp[1][2]==gb and bp[1][3]=="CENTER" and bp[1][4]==0 and bp[1][5]==0,
    "the bar starts at the icon's center")
local fill=R[sbar].fill
local gp=R[gate].points[1]
assert(#R[gate].points==1 and gp[1]=="CENTER" and gp[2]==fill and gp[3]=="RIGHT" and gp[5]==0,"gate on the fill's right edge")
local hosts=Find(gate,function(_,s) return s.kind=="Frame" and s.points[1]~=nil and s.points[1][2]==gb end)
assert(#hosts==1 and R[hosts[1]].parent==gate,"glow host inside the gate")
local host=hosts[1]
local hp=R[host].points[1]
assert(hp[1]=="CENTER" and hp[3]=="CENTER" and hp[4]==0 and hp[5]==0,"host fixed on the icon")
local w,h=Args(gb,"SetSize")[1],Args(gb,"SetSize")[2]
local gw,gh=Args(gate,"SetSize")[1],Args(gate,"SetSize")[2]
assert(Args(host,"SetSize")[1]==w and Args(host,"SetSize")[2]==h,"host is the icon's size")
-- Where a window (the glow's gate, the swap's mask) stands at `apps`
-- applications: Blizzard's fill is value / max of the bar's width, and
-- applications above the maximum fill the bar. Holds: what it shows (half
-- wide around the icon's center) lies wholly inside; Clears: wholly outside.
local function Span(region,apps,owner)
    local ob=R[owner or gb].bind
    local bar,cap=ob.appBar,ob.appOpts.maxApplications
    local p=R[region].points[1]
    assert(#R[region].points==1 and p[1]=="CENTER" and p[2]==R[bar].fill and p[3]=="RIGHT","a window rides the fill's right edge")
    local center=Args(bar,"SetSize")[1]*math.min(apps,cap)/cap+p[4]
    local half=Args(region,"SetSize")[1]/2
    return center-half,center+half
end
local function Holds(region,apps,half,owner) local lo,hi=Span(region,apps,owner) return lo<=-half and hi>=half end
local function Clears(region,apps,half,owner) local lo,hi=Span(region,apps,owner) return hi< -half or lo>half end
local travel=Args(sbar,"SetSize")[1]/3
assert(travel>gw and travel>gh,"one application moves the gate further than it is wide")
local flip=Find(host,function(obj,s) return IsFlip(obj,s) end)[1]
assert(Args(flip,"SetAtlas")[1]=="rotationhelper_ants_flipbook","per-spell glow style 2")
assert(Args(flip,"SetDesaturated")[1]==true and Near(Args(flip,"SetVertexColor")[1],.2) and Near(Args(flip,"SetVertexColor")[2],.6)
    and Near(Args(flip,"SetVertexColor")[3],1),"per-spell glow color")
local fw,fh=Args(flip,"SetSize")[1],Args(flip,"SetSize")[2]
assert(fw<=gw and fh<=gh and fw>w,"the gate holds the whole glow")
for apps=0,2 do assert(Clears(gate,apps,fw/2),"below N the glow is clipped ("..apps..")") end
for _,apps in ipairs({3,4,99}) do assert(Holds(gate,apps,fw/2),"from N on the glow is on the icon") end
assert(bind.shownAnims==1 and R[Child(flip,"AnimationGroup")].shownAnim,"12.1.5: only the ants' loop plays with the button")
assert((plain.shownAnims or 0)==0,"a button without a glow plays no loop")
do
    C.state.allGlowsCombat=true
    A.Sync("c4")
    local gated=Find(gb,function(_,s) return s.combatDriver~=nil end)
    assert(#gated==1,"stack glow needs one native combat gate without reading applications")
    -- The state driver manager re-reads every driver on each pass and every
    -- group pools ten buttons: a glow its entry does not use holds none.
    local idle=0
    for _,key in ipairs({"g1","g2","g3","g4","g5"}) do
        for _,b in ipairs(Buttons(sc2,key)) do
            idle=idle+#Find(b,function(_,s) return s.combatDriver~=nil end)
        end
    end
    assert(idle==0,"stack glows nobody uses hold "..idle.." state drivers")
    COMBAT=true
    C.state.allGlowsCombat=false
    A.Sync("c4")
    assert(R[gated[1]].combatDriver and A.pending.c4,"combat gate edits must defer while protected")
    COMBAT=false
    A.FlushPending()
    assert(not R[gated[1]].combatDriver,"native gate did not unregister after combat")
    assert(not R[gated[1]].driverRecord,"an unregistered gate stayed in the state driver manager's list")
    -- The glow while active and the stack glow of one button share one driver.
    -- The icon swap, the application bar and the pandemic window stay outside.
    C.state.allGlowsCombat=true
    local function Drivers(container,key)
        local n=0
        for _,b in ipairs(Buttons(container,key)) do n=n+#Find(b,function(_,s) return s.driverRecord~=nil end) end
        return n
    end
    local before=sg.ov
    sg.ov={stackGlow=3,glowStyle=2,auraGlow=true}
    A.Sync("c4")
    local both=Live("c4","player")
    assert(Drivers(both,"g6")==1,"a button with both glows holds "..Drivers(both,"g6").." state drivers")
    local shared=Find(Acquired(both,"g6"),function(_,s) return s.combatDriver~=nil end)[1]
    local inside=Find(shared,IsFlip)
    assert(#inside==2 and not Under(R[Acquired(both,"g6")].bind.appBar,shared),"both glows sit in the gate, the application bar does not")
    -- An entry that leaves the bar gives its driver up, and gets it back.
    local entries=C.plans.c4.entries
    Plan("c4",2,{t1,t2,t3,t4,t5})
    A.Sync("c4")
    assert(Live("c4","player")~=both or Drivers(both,"g6")==0,"a removed entry kept its state driver")
    t5.ov={stackGlow=9,auraGlow=true}
    Plan("c4",2,entries)
    A.Sync("c4")
    local kept=Live("c4","player")
    assert(Drivers(kept,"g6")==1 and Drivers(kept,"g5")==1,"both entries hold one driver each")
    local other=Find(Acquired(kept,"g5"),function(_,s) return s.combatDriver~=nil end)[1]
    local registered=R[other].drivers
    Plan("c4",2,{t1,t2,t3,t4,t5})
    A.Sync("c4")
    assert(Live("c4","player")==kept and Drivers(kept,"g6")==0 and Drivers(kept,"g5")==1 and R[other].drivers==registered,
        "a removed entry kept its state driver, or took another's")
    Plan("c4",2,entries)
    A.Sync("c4")
    assert(Live("c4","player")==kept and Drivers(kept,"g6")==1,"an entry that came back lost its combat gate")
    -- Away and back while auras are secret: the parked wish of the removal is void.
    ACCESS,AURAS_SECRET=Secret(),Secret()
    Plan("c4",2,{t1,t2,t3,t4,t5})
    A.Sync("c4")
    assert(C.AuraGlows.HasParkedGates() and Drivers(kept,"g6")==1,"the release waits for the button")
    Plan("c4",2,entries)
    A.Sync("c4")
    ACCESS,AURAS_SECRET=true,false
    C.AuraGlows.FlushGates()
    assert(not C.AuraGlows.HasParkedGates() and Drivers(kept,"g6")==1,"an entry that came back lost its gate to an old wish")
    A.pending.c4=nil
    t5.ov,sg.ov=C.EMPTY,before
    C.state.allGlowsCombat=false
    A.Sync("c4")
    assert(Live("c4","player")==sc2,"the first binding set is back")
    -- A container released in combat parks its gate. A module disable after
    -- combat that runs before this module hears PLAYER_REGEN_ENABLED (a
    -- profile switch queued in combat) still unregisters it.
    C.state.allGlowsCombat=true
    A.Sync("c4")
    assert(R[gated[1]].combatDriver,"the combat gate is registered again")
    COMBAT=true
    A.Release("c4")
    assert(R[gated[1]].combatDriver,"in combat the release parks the gate")
    COMBAT=false
    A.ReleaseAll()
    assert(not R[gated[1]].combatDriver,"a release after combat left a parked combat gate registered")
    C.state.allGlowsCombat=false
    A.Sync("c4")
    assert(Live("c4","player")==sc2 and not R[gated[1]].combatDriver,"the pooled container comes back without its gate")
    -- A gate change under lockdown (a button built in combat) is parked,
    -- never a protected call, and applies once combat ends.
    local host=CreateFrame("Frame",nil,UIParent)
    local draw=C.AuraGlows
    local g=draw.NewGate(host)
    C.state.allGlowsCombat=true
    COMBAT=true
    assert(draw.ApplyCombatGate(g,true,true)==true,"a dry run reports the pending gate")
    draw.ApplyCombatGate(g,true,false)
    assert(not R[g.frame].combatDriver and C.AuraGlows.HasParkedGates(),"a gate change in combat is parked")
    C.AuraGlows.FlushGates()
    assert(not R[g.frame].combatDriver,"the parked gate applied in combat")
    COMBAT=false
    C.AuraGlows.FlushGates()
    assert(R[g.frame].combatDriver and not C.AuraGlows.HasParkedGates(),"the parked gate applies after combat")
    COMBAT=true
    draw.ApplyCombatGate(g,false,false)
    draw.ApplyCombatGate(g,true,false)
    assert(not C.AuraGlows.HasParkedGates(),"a wish back to the registered state parks nothing")
    COMBAT=false
    draw.ApplyCombatGate(g,false,false)
    assert(not R[g.frame].combatDriver,"the gate unregistered")
    C.state.allGlowsCombat=false
    -- Auras secret out of combat (an M+ key, a PvP match): the sealed button
    -- refuses every touch of its descendants, so a release parks the gate
    -- instead of showing it, the container still reaches its pool, and the
    -- gate applies once the button is plain again.
    C.state.allGlowsCombat=true
    A.Sync("c4")
    assert(R[gated[1]].combatDriver,"the combat gate is registered before the key")
    ACCESS,AURAS_SECRET=Secret(),Secret()
    local watches=C.Events.watches
    A.Release("c4")
    assert(R[gated[1]].combatDriver and C.AuraGlows.HasParkedGates(),"a release while auras are secret parks the gate")
    assert(C.Events.watches>watches,"a gate parked while auras are secret waits for no listener (the last bar may be gone)")
    C.AuraGlows.FlushGates()
    assert(R[gated[1]].combatDriver and C.AuraGlows.HasParkedGates(),"still secret after combat: the gate stays parked")
    ACCESS,AURAS_SECRET=true,false
    C.AuraGlows.FlushGates()
    assert(not R[gated[1]].combatDriver and not C.AuraGlows.HasParkedGates(),"the parked gate applies once auras are plain")
    C.state.allGlowsCombat=false
    A.Sync("c4")
    assert(Live("c4","player")==sc2,"the container released while auras were secret went back to its pool")
end
-- N changes on a live button: placed again and rebound (the setter
-- replaces the element); unchanged choices make no call
local sizes=Calls(gate,"SetSize")
A.Sync("c4")
assert(Calls(gate,"SetSize")==sizes and bind.appBinds==1,"unchanged: no call")
sg.ov={stackGlow=5,glowStyle=2,glowColor="3399ff"}
A.Sync("c4")
assert(Live("c4","player")==sc2 and bind.appBinds==2 and bind.appOpts.maxApplications==5,"new N rebinds the same bar")
for apps=0,4 do assert(Clears(gate,apps,fw/2),"below the new N: clipped") end
assert(Holds(gate,5,fw/2) and Holds(gate,99,fw/2))
-- another stack glow on the bar keeps the binding set
t5.ov={stackGlow=9}
sg.ov={stackGlow=0,glowStyle=2}
A.Sync("c4")
assert(Live("c4","player")==sc2 and R[gate].shown==false and bind.appBinds==2,"off: gate hidden, nothing rebound")
assert(bind.shownAnims==0,"a stack glow switched off still plays with the button")
assert(R[Acquired(sc2,"g5")].bind.appOpts.maxApplications==9,"the other entry's gate")
sg.ov={stackGlow=3,glowStyle=4}
A.Sync("c4")
assert(R[gate].shown==true and bind.appOpts.maxApplications==3)
local ring=Child(R[flip].parent,"Frame")
assert(R[ring].shown==true and R[flip].shown==false,"per-spell style 4 on the stack glow: edges")
sg.ov={stackGlow=3,stackGlowOp=2,glowStyle=4}
A.Sync("c4")
assert(bind.appOpts.maxApplications==4,"equality leaves one extra native range step")
assert(Holds(gate,3,fw/2) and Clears(gate,2,fw/2) and Clears(gate,4,fw/2) and Clears(gate,99,fw/2),
    "exact stacks clips both below and above without reading applications")
sg.ov={stackGlow=3,stackGlowOp=3,glowStyle=4}
A.Sync("c4")
assert(bind.appOpts.maxApplications==4 and Clears(gate,3,fw/2) and Holds(gate,4,fw/2) and Holds(gate,99,fw/2),
    "strict greater uses the next integer threshold and clamps there")
-- Lower comparisons move a clipping window around a fixed glow. Native
-- values never enter addon Lua; this verifies anchors and clamp geometry.
do
    local function CheckLow(op, threshold)
        sg.ov={stackGlow=threshold,stackGlowOp=op,glowStyle=4}
        A.Sync("c4")
        local limit=op==4 and threshold-1 or threshold
        local cap=bind.appOpts.maxApplications
        local gatePoint=R[gate].points[1]
        local gateWidth=Args(gate,"SetSize")[1]
        local barWidth=Args(sbar,"SetSize")[1]
        local hostPoint=R[host].points[1]
        assert(cap==limit+1 and gatePoint[2]==R[sbar].fill and gatePoint[3]=="RIGHT",
            "lower comparison needs a native zero-based moving clip window")
        assert(hostPoint[2]==gb and hostPoint[3]=="CENTER" and R[sbar].points[1][2]==gb,
            "lower comparison must keep the glow and bar on the aura button")
        for _,apps in ipairs({0,1,threshold-1,threshold,threshold+1,999}) do
            local center=barWidth*math.min(apps,cap)/cap+gatePoint[4]
            local lo,hi=center-gateWidth/2,center+gateWidth/2
            if apps<=limit then
                assert(lo<=-fw/2 and hi>=fw/2,"accepted low stacks clipped the glow")
            else
                assert(lo>fw/2,"rejected high stacks left part of the glow visible")
            end
        end
        local calls=tally.writes
        A.Sync("c4")
        assert(tally.writes==calls,"unchanged lower stacks wrote widgets")
    end
    CheckLow(4,1)
    CheckLow(4,3)
    CheckLow(5,3)
    CheckLow(5,99)
    -- Same range, different geometry: AT_MOST 3 and EXACTLY 3 both cap4.
    CheckLow(5,3)
    sg.ov={stackGlow=3,stackGlowOp=2,glowStyle=4}; A.Sync("c4")
    assert(Holds(gate,3,fw/2) and Clears(gate,2,fw/2) and Clears(gate,4,fw/2) and R[sbar].points[1][2]==gb,
        "every comparison is one window on the bar: equality after a lower one")
end
sg.ov={stackGlow=3,glowStyle=4}; A.Sync("c4")
-- Blizzard writes secret counts into every bound region; restyles and
-- threshold changes never read them
for _,c in ipairs({sc2,Live("c4","target")}) do
    for _,key in ipairs(R[c].order) do
        local bb=R[Acquired(c,key)].bind
        R[bb.count].text=Secret()
        if bb.appBar then R[bb.appBar].value=Secret() end
    end
end
sv.zoom=16;sv.styleGen=2
A.Restyle("c4")
sg.ov={stackGlow=2,glowStyle=1}
A.Sync("c4")
assert(bind.appOpts.maxApplications==2 and Live("c4","player")==sc2,"secret counts: restyled and rebound without a read")
-- (Bare batch buttons carry a wake sensor, OnShow only: no kit sensor.)
assert(#Find(C.bars.c4.auraHost,function(_,s) return s.scripts~=nil and s.scripts.OnHide~=nil end)==0,
    "no kit value: no sensor, no watcher")
-- Icon swap at stacks (stackIcon N with an icon file ID): a second icon
-- texture just above the aura's icon on the button, shown through a mask that
-- rides the same bar's fill edge as the glow's gate. One bar serves both rules
-- at the larger maximum.
do
    sg.ov={stackGlow=3,glowStyle=4,stackIcon=5,stackIconFile=135000}
    A.Sync("c4")
    local sw=Live("c4","player")
    assert(sw~=sc2 and sw~=sc,"an icon swap is a new binding set")
    local b=Acquired(sw,"g6")
    local bb=R[b].bind
    assert(bb.appBinds==1 and bb.appOpts.maxApplications==5,"one bar serves the glow and the swap at the larger maximum")
    local masks=Find(b,function(_,s) return s.kind=="MaskTexture" end)
    assert(#masks==1 and R[masks[1]].parent==b,"one mask on the button")
    local mask=masks[1]
    assert(Args(mask,"SetTexture")[2]=="CLAMPTOBLACKADDITIVE" and Args(mask,"SetTexture")[3]=="CLAMPTOBLACKADDITIVE",
        "nothing shows outside the mask")
    local swaps=Find(b,function(_,s) return s.masks~=nil and s.masks[mask] end)
    assert(#swaps==1,"one masked swap texture")
    local swap=swaps[1]
    local ss,icon=R[swaps[1]],bb.icon
    assert(ss.kind=="Texture" and ss.parent==b and ss.layer=="ARTWORK" and ss.sub==1 and ss.allPoints==icon
        and R[icon].layer=="ARTWORK" and (R[icon].sub or 0)<1,"the swap covers the icon just above it, under every frame")
    assert(ss.shown==true and Args(swap,"SetTexture")[1]==135000,"the chosen icon file")
    local function Crop() return Args(swap,"SetTexCoord")[1]==Args(icon,"SetTexCoord")[1]
        and Args(swap,"SetTexCoord")[3]==Args(icon,"SetTexCoord")[3] end
    assert(Crop(),"the icon's crop")
    local gate2=Find(b,function(_,s) return s.calls.SetClipsChildren~=nil end)[1]
    for apps=0,2 do assert(Clears(gate2,apps,fw/2,b) and Clears(mask,apps,w/2,b),"below both rules ("..apps..")") end
    for apps=3,4 do assert(Holds(gate2,apps,fw/2,b) and Clears(mask,apps,w/2,b),"the glow from 3, the own icon below 5") end
    for _,apps in ipairs({5,6,99}) do assert(Holds(gate2,apps,fw/2,b) and Holds(mask,apps,w/2,b),"the swap from 5 ("..apps..")") end
    -- At most 2 under a glow from 6: the glow's maximum, rebound in place.
    sg.ov={stackGlow=6,glowStyle=4,stackIcon=2,stackIconOp=5,stackIconFile=135000}
    A.Sync("c4")
    assert(Live("c4","player")==sw and bb.appOpts.maxApplications==6 and bb.appBinds==2,"the larger maximum, rebound in place")
    for apps=0,2 do assert(Holds(mask,apps,w/2,b) and Clears(gate2,apps,fw/2,b),"at most 2 ("..apps..")") end
    for _,apps in ipairs({3,5}) do assert(Clears(mask,apps,w/2,b) and Clears(gate2,apps,fw/2,b),"neither ("..apps..")") end
    for _,apps in ipairs({6,99}) do assert(Clears(mask,apps,w/2,b) and Holds(gate2,apps,fw/2,b),"the glow alone ("..apps..")") end
    -- The swap alone: the gate hides and the bar keeps serving the swap.
    sg.ov={stackIcon=4,stackIconOp=2,stackIconFile=135000}
    A.Sync("c4")
    assert(Live("c4","player")==sw and R[gate2].shown==false and ss.shown==true and bb.appOpts.maxApplications==5,
        "the swap alone keeps its bar")
    assert(Holds(mask,4,w/2,b) and Clears(mask,3,w/2,b) and Clears(mask,5,w/2,b) and Clears(mask,99,w/2,b),"exactly 4")
    local writes=tally.writes
    A.Sync("c4")
    assert(tally.writes==writes,"an unchanged swap writes nothing")
    -- A new icon file repaints the swap in place.
    sg.ov={stackIcon=4,stackIconFile=135009}
    A.Sync("c4")
    assert(Live("c4","player")==sw and ss.shown==true and Args(swap,"SetTexture")[1]==135009,"a new icon file, in place")
    -- Secret counts in the bound regions: a restyle and a new rule read none,
    -- and the swap follows the icon's new crop.
    R[bb.appBar].value=Secret()
    R[bb.count].text=Secret()
    sv.zoom=12;sv.styleGen=sv.styleGen+1
    A.Restyle("c4")
    sg.ov={stackIcon=3,stackIconFile=135000}
    A.Sync("c4")
    assert(ss.shown==true and Holds(mask,3,w/2,b) and Clears(mask,2,w/2,b) and Crop(),"secret counts: restyled and placed without a read")
    sv.zoom=16;sv.styleGen=sv.styleGen+1
    A.Restyle("c4")
    sg.ov={stackGlow=2,glowStyle=1}
    A.Sync("c4")
    assert(Live("c4","player")==sc2,"no swap: the glow's binding set from the pool")
end
-- the bar's last stack glow gone: the pooled pair without gates returns
t5.ov,sg.ov=C.EMPTY,C.EMPTY
A.Sync("c4")
assert(Live("c4","player")==sc and R[sc2].enabled==false,"no stack glow: the gate-less pair from the pool")

------------------------------------------------------------------ aura glow styles
-- "Glow while active": one builder, styled by widget writes only. 1 Blizzard
-- alert and 2 marching ants are 6x5 flipbooks (30 frames, 1 s loop), 3
-- pulses four edges, 4 holds them still. Per-spell style and color first,
-- then the bar's.
C.views.c5=View("c5",2)
local gv=C.views.c5
gv.glowStyle,gv.glowTint,gv.glowR,gv.glowG,gv.glowB=3,false,.1,.2,.3
gv.height=60 -- the art follows each side of a flat icon
local g1=Aura("c5","a5101","a","player",Set(5101),{ov={auraGlow=true,glowStyle=1}})
local g2=Aura("c5","a5102","a","player",Set(5102),{ov={auraGlow=true,glowStyle=2,glowColor="ff0000"}})
local g3=Aura("c5","a5103","a","player",Set(5103),{ov={auraGlow=true,glowStyle=3}})
local g4=Aura("c5","a5104","a","player",Set(5104),{ov={auraGlow=true,glowStyle=4}})
local g5=Aura("c5","a5105","a","player",Set(5105),{ov={auraGlow=true}})
local g6=Aura("c5","a5106","a","player",Set(5106))
Plan("c5",2,{g1,g2,g3,g4,g5,g6})
-- "Animate icons" binds no fade to a buff button: Blizzard replays shown
-- animations on every rebind, so the icon would blink (the count below).
C.state.animateNewIcons=true
A.Sync("c5")
C.state.animateNewIcons=nil
local gc=Live("c5","player")
local function GlowOf(key) return AuraGlow(Acquired(gc,key)) end
local gw1=GlowOf("g1")
assert(R[gw1.frame].shown and R[gw1.flip].shown and not R[gw1.ring].shown,"style 1: flipbook")
assert(Args(gw1.flip,"SetAtlas")[1]=="UI-HUD-ActionBar-Proc-Loop-Flipbook" and Args(gw1.flip,"SetDesaturated")[1]==false
    and Args(gw1.flip,"SetVertexColor")[1]==1,"Blizzard alert art in its own gold")
local gbw,gbh=Args(Acquired(gc,"g1"),"SetSize")[1],Args(Acquired(gc,"g1"),"SetSize")[2]
assert(gbw>gbh and Near(Args(gw1.flip,"SetSize")[1],gbw*1.4) and Near(Args(gw1.flip,"SetSize")[2],gbh*1.4),
    "the alert surrounds the icon, as in the preview (Effects.lua)")
assert(Args(gw1.flip,"SetAlpha")[1]==0,"the sheet rests hidden; only the loop lifts it")
local loop=gw1.loop
local book=Child(loop,"FlipBook")
local lift=Child(loop,"Alpha")
assert(Args(loop,"SetLooping")[1]=="REPEAT" and R[loop].playing,"looping in C")
assert(Args(book,"SetFlipBookRows")[1]==6 and Args(book,"SetFlipBookColumns")[1]==5 and Args(book,"SetFlipBookFrames")[1]==30
    and Args(book,"SetDuration")[1]==1,"6x5 flipbook, 30 frames, 1 s")
assert(Args(lift,"SetFromAlpha")[1]==1 and Args(lift,"SetToAlpha")[1]==1)
-- Only the loop a style draws is bound: Blizzard plays every bound one each time the aura shows.
local function Runs(key,anim)
    local g,bind=GlowOf(key),R[Acquired(gc,key)].bind
    for _,name in ipairs({"loop","pulse"}) do
        local on=name==anim
        assert((R[g[name]].shownAnim==true)==on and (R[g[name]].playing==true)==on,key..": the "..name.." runs only for its styles")
    end
    assert((bind.shownAnims or 0)==(anim and 1 or 0),key..": "..tostring(bind.shownAnims).." loops play with the button")
end
assert(Args(gw1.pulse,"SetLooping")[1]=="BOUNCE")
Runs("g1","loop") Runs("g2","loop") Runs("g3","pulse") Runs("g4",nil) Runs("g5","pulse") Runs("g6",nil)
local gw2=GlowOf("g2")
assert(Args(gw2.flip,"SetAtlas")[1]=="rotationhelper_ants_flipbook" and Args(gw2.flip,"SetDesaturated")[1]==true
    and Args(gw2.flip,"SetVertexColor")[1]==1 and Args(gw2.flip,"SetVertexColor")[2]==0,"style 2 tinted by the spell's color")
assert(Near(Args(gw2.flip,"SetSize")[1]*65/101,gbw) and Near(Args(gw2.flip,"SetSize")[2]*65/101,gbh),"the ants' line runs on the icon's edge")
local gw3=GlowOf("g3")
assert(R[gw3.ring].shown and not R[gw3.flip].shown and #gw3.edges==4,"style 3: four edges")
local edge=Args(gw3.edges[1],"SetColorTexture")
assert(edge[1]==1 and Near(edge[2],.82) and edge[3]==0,"untinted edges in the alert's gold")
assert(Near(Args(gw3.fade,"SetToAlpha")[1],.25),"style 3 pulses")
local gw4=GlowOf("g4")
assert(R[gw4.ring].shown,"style 4 holds still")
local gw5=GlowOf("g5")
assert(R[gw5.ring].shown and Near(Args(gw5.fade,"SetToAlpha")[1],.25),"no per-spell style: the bar's (3)")
assert(not R[GlowOf("g6").frame].shown,"no glow while active: hidden")
-- the bar's tint colors every glow without a per-spell color
gv.glowTint=true
A.Sync("c5")
edge=Args(gw5.edges[1],"SetColorTexture")
assert(Near(edge[1],.1) and Near(edge[2],.2) and Near(edge[3],.3),"bar tint on the edges")
assert(Args(gw1.flip,"SetDesaturated")[1]==true and Near(Args(gw1.flip,"SetVertexColor")[3],.3),"bar tint on the flipbook")
assert(Args(gw2.flip,"SetVertexColor")[1]==1 and Args(gw2.flip,"SetVertexColor")[2]==0,"a per-spell color wins")
local atlases=Calls(gw1.flip,"SetAtlas")+Calls(gw2.flip,"SetAtlas")
A.Sync("c5")
assert(Calls(gw1.flip,"SetAtlas")+Calls(gw2.flip,"SetAtlas")==atlases,"unchanged look: no call")
-- a style change in combat waits for the next out-of-combat sync
COMBAT=true
g3.ov={auraGlow=true,glowStyle=1}
A.Sync("c5")
assert(R[gw3.ring].shown and not R[gw3.flip].shown and A.pending.c5==true,"combat: no restyle")
COMBAT=false
A.FlushPending()
assert(R[gw3.flip].shown and not R[gw3.ring].shown and Args(gw3.flip,"SetAtlas")[1]=="UI-HUD-ActionBar-Proc-Loop-Flipbook",
    "restyled after combat")
Runs("g3","loop")
-- the bar's "glow while active" lights every entry; a per-spell false wins
gv.auraGlow=true
g5.ov={auraGlow=false}
A.Sync("c5")
assert(R[GlowOf("g6").frame].shown and not R[gw5.frame].shown,"bar switch and per-spell exception")
Runs("g5",nil) Runs("g6","pulse")
g5.ov={}
A.Sync("c5")
assert(R[gw5.frame].shown and R[gw5.ring].shown,"a glow switched on again")
Runs("g5","pulse")
g5.ov={auraGlow=false}
A.Sync("c5")

-- A shaped bar (containers built per shape) glows with rings of its shape
-- around the icon in place of the square edges; the alert keeps its art.
do
    local HB=NS.HostBridge
    local art,apply=HB.IconShapeArt,HB.ApplyIconShape
    HB.IconShapeArt=function(shape) if shape~="RECTANGLE" then return "ring:"..shape,"fill:"..shape,false,false end end
    HB.ApplyIconShape=function(_,shape) return shape end
    gv.shape="CIRCLE";gv.styleGen=(gv.styleGen or 0)+1
    A.Sync("c5")
    RunTimers()
    local round=Live("c5","player")
    assert(round~=gc,"a shape builds its own containers")
    local button=Acquired(round,"g4")
    local rings,edges,anchored=0,0,true
    for _,tex in ipairs(AuraGlow(button).edges) do
        if R[tex].shown and (Args(tex,"SetTexture") or {})[1]=="ring:CIRCLE" then
            rings=rings+1
            for _,p in ipairs(R[tex].points or {}) do if p[2]~=R[button].bind.icon then anchored=false end end
        elseif R[tex].shown then
            edges=edges+1
        end
    end
    assert(rings>=1 and edges==0,("a round bar's edge glow must be rings of its shape (%d rings, %d edges)"):format(rings,edges))
    assert(anchored,"the glow rings go around the icon")
    gv.shape=nil;gv.styleGen=gv.styleGen+1
    A.Sync("c5")
    RunTimers()
    HB.IconShapeArt,HB.ApplyIconShape=art,apply
end

------------------------------------------------------------------ pandemic window style
-- The pandemic window (owner request 2026-10-20) in one of the glow styles,
-- a color and a thickness per bar, switched per spell. Blizzard shows its
-- region while the aura is inside the window (AddPandemicRegion: a secret
-- Shown aspect, so the fakes refuse any Lua show or hide once it is bound)
-- and plays its loops (AddPandemicActiveAnimation on 12.1.5 and Forever);
-- Lua paints the glow inside at build and restyle time and shows it per
-- entry. A look change restyles in place, never a new container.
do
    local made=#containers
    local function Pan(key) return PandemicGlow(Acquired(gc,key)) end
    local function Thickness(g)
        local out
        for _,e in ipairs(g.edges) do
            local size=(Args(e,"SetHeight") or Args(e,"SetWidth"))[1]
            assert(out==nil or out==size,"the four edges share one thickness")
            out=size
        end
        return out
    end
    local function Edge(g) return Args(g.edges[1],"SetColorTexture") end
    local function InPlace(label) assert(Live("c5","player")==gc and #containers==made,label) end
    -- Settings writes the hex and its channels together (COLOR).
    local function Color(hex) gv.pandemicColor=hex;gv.pandemicR,gv.pandemicG,gv.pandemicB=S.RGB(hex) end
    -- Defaults: a still 2 px border in ff4d26 on every entry.
    local p6=Pan("g6")
    local bind=R[Acquired(gc,"g6")].bind
    -- What runs in it: the style's loop, played by Blizzard inside the window; a restyle of a bound
    -- button starts it, as the aura may be inside already.
    local function RunsPan(anim,played)
        for _,name in ipairs({"loop","pulse"}) do
            assert((R[p6[name]].panAnim==true)==(name==anim) and (R[p6[name]].playing==true)==(name==anim and played==true),
                "pandemic: the "..name.." runs only for its styles")
        end
        assert((bind.panAnims or 0)==(anim and 1 or 0) and bind.shownAnims==1,"the pandemic loop is a pandemic active animation")
    end
    assert(bind.pandemic==1 and R[p6.frame].shown and R[p6.ring].shown and not R[p6.flip].shown
        and Thickness(p6)==2,"default pandemic window: a still 2 px border")
    local edge=Edge(p6)
    assert(edge[1]==1 and Near(edge[2],0x4d/255) and Near(edge[3],0x26/255),"default pandemic color ff4d26")
    -- A still border runs nothing (the aura glow's pulse plays with the button).
    RunsPan(nil)
    -- Styles 1 and 2: the flipbook in the pandemic color; 3 and 4: the
    -- edges at the bar's thickness. The aura glow keeps the glow look.
    gv.pandemicStyle=1
    A.Sync("c5")
    InPlace("a pandemic style change restyles in place")
    assert(R[p6.flip].shown and not R[p6.ring].shown and Args(p6.flip,"SetAtlas")[1]=="UI-HUD-ActionBar-Proc-Loop-Flipbook"
        and Args(p6.flip,"SetDesaturated")[1]==true and Near(Args(p6.flip,"SetVertexColor")[2],0x4d/255),
        "style 1: the alert flipbook in the pandemic color")
    RunsPan("loop",true)
    -- A new button size restyles the buttons and repaints the glow inside.
    local size0=gv.size
    gv.size=size0+4;gv.styleGen=gv.styleGen+1
    A.Sync("c5")
    local bw6,bh6=Args(Acquired(gc,"g6"),"SetSize")[1],Args(Acquired(gc,"g6"),"SetSize")[2]
    assert(bw6==size0+4 and Near(Args(p6.flip,"SetSize")[1],bw6*1.4) and Near(Args(p6.flip,"SetSize")[2],bh6*1.4),"a new button size repaints the pandemic glow")
    gv.size=size0;gv.styleGen=gv.styleGen+1
    gv.pandemicStyle=2
    A.Sync("c5")
    assert(R[p6.flip].shown and Args(p6.flip,"SetAtlas")[1]=="rotationhelper_ants_flipbook","style 2: marching ants")
    gv.pandemicStyle,gv.pandemicSize=3,5
    Color("1a334d")
    A.Sync("c5")
    InPlace("a pandemic color and thickness change restyles in place")
    edge=Edge(p6)
    assert(R[p6.ring].shown and not R[p6.flip].shown and Near(Args(p6.fade,"SetToAlpha")[1],.25) and Thickness(p6)==5
        and Near(edge[1],0x1a/255) and Near(edge[2],0x33/255) and Near(edge[3],0x4d/255),"style 3: pulsing edges, 5 px, the bar's color")
    RunsPan("pulse",true)
    gv.pandemicStyle,gv.pandemicSize=4,7
    A.Sync("c5")
    InPlace("a pandemic thickness change restyles in place")
    assert(Thickness(p6)==7,"style 4: still edges at the bar's thickness")
    RunsPan(nil)
    gv.pandemicSize=3
    A.Sync("c5")
    InPlace("a thickness change alone restyles in place")
    assert(Thickness(p6)==3,"a thickness change alone repaints the edges")
    local aura6=GlowOf("g6")
    assert(R[aura6.ring].shown and Near(Args(aura6.fade,"SetToAlpha")[1],.25),"the pandemic look leaves the aura glow alone")
    -- A spell's pandemic off hides its glow only; the region stays Blizzard's.
    g6.ov={pandemic=false}
    A.Sync("c5")
    local p4=Pan("g4")
    InPlace("a spell's pandemic choice restyles in place")
    assert(not R[p6.frame].shown and R[p4.frame].shown and R[p6.region].secretShown,"a spell's pandemic off")
    -- The bar off and one spell on: every button keeps the region
    -- (need.pandemic) and only that spell's glow shows.
    gv.pandemic=false
    g4.ov={auraGlow=true,glowStyle=4,pandemic=true}
    A.Sync("c5")
    InPlace("a spell's pandemic on keeps the region with the bar's switch off")
    assert(C.AuraContainers.live.c5.aura.player.pandemic==true and R[p4.frame].shown and not R[Pan("g1").frame].shown
        and not R[p6.frame].shown and Thickness(p4)==3,"only the spell that asks shows the pandemic window")
    -- Nobody asks: a new region set, buttons without the region.
    g4.ov={auraGlow=true,glowStyle=4}
    A.Sync("c5")
    local bare=Live("c5","player")
    assert(bare~=gc and C.AuraContainers.live.c5.aura.player.pandemic==false and not R[Acquired(bare,"g1")].bind.panRegion,
        "no pandemic window asked for: buttons without the region")
    -- 12.1.0 has no AddPandemicActiveAnimation: Lua starts the style's loop
    -- (the region stays hidden outside the window).
    V125=false
    gv.pandemic,gv.keepSlots,gv.pandemicStyle=true,true,3
    A.Sync("c5")
    local old=R[Acquired(Live("c5","player"),"s1")]
    local p0=PandemicGlow(Acquired(Live("c5","player"),"s1"))
    assert(old.bind.panRegion and old.bind.panAnims==nil and not R[p0.loop].playing and R[p0.pulse].playing,
        "12.1.0: the pandemic loop is started by Lua")
    gv.pandemicStyle=1
    A.Sync("c5")
    assert(R[p0.loop].playing and not R[p0.pulse].playing,"12.1.0: a restyle swaps the running loop")
    V125=true
    g6.ov,gv.keepSlots,gv.pandemicStyle,gv.pandemicSize=C.EMPTY,false,4,2
    Color("ff4d26")
    A.Sync("c5")
    assert(Live("c5","player")==gc and R[p6.frame].shown and Thickness(p6)==2,"the pooled container comes back")
end

------------------------------------------------------------------ overlays: stack glow and color
-- Aura overlays on cooldown icons carry the same per-spell stack choices;
-- kit sounds stay with aura entries (cooldowns sound when ready).
C.views.c6=View("c6",1)
local ov6=C.views.c6
ov6.showAura=true
local host6=L.EnsureBar("c6").frame
local oe={key="b61",src="b",family=1,hasAura=true,selfAura=true,unit="player",auraIDs=Set(6101),slot="c6",
    ov={stackGlow=2,stackColorAt=2,sound="kit:6000"},icon=CreateFrame("Frame",nil,host6),linked=C.EMPTY}
oe.icon.layShown=true
Plan("c6",1,{oe})
A.Sync("c6")
local oc6=Live("c6","player",true)
local ob6=Acquired(oc6,"s1")
local ob=R[ob6].bind
assert(ob.appBar and ob.appOpts.maxApplications==2,"overlay stack glow")
assert(ob.countFormatter and ob.countFormatter.points[2].threshold==2,"overlay stack color")
assert(R[Find(ob6,function(_,s) return s.calls.SetClipsChildren~=nil end)[1]].shown,"overlay gate shown")
assert(#Find(host6,function(_,s) return s.scripts~=nil end)==0,"no kit sensor on overlays")
C.plans.c4,C.plans.c5,C.plans.c6=nil,nil,nil
A.Release("c4");A.Release("c5");A.Release("c6")
end

do
------------------------------------------------------------------ kit sounds on aura entries
-- C_UnitAuras.AddAuraSound takes files only: kit values play from a sensor
-- in each aura button (OnShow gain, OnHide loss), decided one frame later.
-- Mute, channel, the quiet window, the container's hush and a 1 s throttle
-- per entry and direction apply; a loss and a gain of one entry in the
-- same frame are a button reset and play nothing.
C.views.c1.keepSlots=false
C.state.soundQuietUntil,C.state.muteSounds,C.state.soundChannel=0,false,"Master"
local k1=Aura("c1","a7101","a","player",Set(7101),{ov={sound="kit:5001",lossSound="kit:5002"}})
local k2=Aura("c1","a7102","a","player",Set(7102),{ov={sound="file:777"}})
local k3=Aura("c1","d7103","d","target",Set(7103),{ov={sound="kit:5003"}})
for _,e in ipairs({k1,k2,k3}) do C.entries[e.key]=e end
Plan("c1",2,{k1,k2,k3})
A.Sync("c1")
local kp,kt=Live("c1","player"),Live("c1","target")
local function SensorOf(button)
    local list=Find(button,function(_,s) return s.scripts~=nil end)
    assert(#list==1 and R[list[1]].sensor and R[list[1]].kind=="Frame","one sensor per button")
    return list[1]
end
-- Every batch button of a kit container got its one sensor inside
-- initializeFrame (OnShow and OnHide): a bare one wakes, the shown one,
-- built after the batch, hears gains and losses through the same sensor.
for _,c in ipairs({kp,kt}) do
    for _,key in ipairs(R[c].order) do
        local list=Buttons(c,key)
        for i,b in ipairs(list) do
            local scripts=R[SensorOf(b)].scripts
            assert(scripts.OnShow~=nil and scripts.OnHide~=nil,"kit batch button "..i.." without its sensor")
        end
        assert(R[list[#list]].bind.icon and next(R[list[1]].bind)==nil,"only the shown kit button is built")
    end
end
local watch={}
for obj,s in pairs(R) do
    if s.scripts and not s.sensor and s.parent==C.bars.c1.auraHost then watch[#watch+1]=obj end
end
assert(#watch==2,"one watcher per kit container, on the bar host")
local hostOf={}
for _,bar in pairs(C.bars) do hostOf[bar.auraHost]=true end
for obj in pairs(scripted) do
    local s=R[obj]
    assert(s.sensor or hostOf[s.parent],"scripts: sensors in aura buttons and watchers on bar hosts only")
end
local s1=SensorOf(Acquired(kp,"g1"))
local s2=SensorOf(Acquired(kp,"g2"))
local s3=SensorOf(Acquired(kt,"g1"))
NOW=NOW+5
local kits,timers=played.kits,timerCount
Fire(s1,"OnShow")
assert(played.kits==kits and timerCount==timers+1,"an edge waits one frame")
RunTimers()
assert(played.kits==kits+1 and played.kit==5001 and played.kitChannel=="Master","gain kit fallback")
NOW=NOW+.4
Fire(s1,"OnHide")
RunTimers()
assert(played.kits==kits+2 and played.kit==5002,"loss kit")
NOW=NOW+.3
Fire(s1,"OnShow")
RunTimers()
assert(played.kits==kits+2,"1 s throttle per entry and direction")
NOW=NOW+1
Fire(s1,"OnShow")
RunTimers()
assert(played.kits==kits+3 and played.kit==5001)
-- a full rebuild releases and re-acquires the group's button in one pass:
-- the loss and the gain in one frame are no change
NOW=NOW+2
Fire(s1,"OnHide");Fire(s1,"OnShow")
assert(timerCount==1,"one flush per frame")
RunTimers()
assert(played.kits==kits+3,"a button reset plays nothing")
-- file sounds are native registrations: the sensor passes them by
NOW=NOW+2
Fire(s2,"OnShow")
assert(timerCount==0 and Alerts.PlayAura(k2.key,"gain")==false,"no kit value: nothing taken")
-- a retarget hushes the target containers, even later in the same frame
Fire(s3,"OnShow")
A.TargetChanged()
RunTimers()
assert(played.kits==kits+3,"retarget: target sensors silent")
NOW=NOW+.1
Fire(s3,"OnShow")
RunTimers()
assert(played.kits==kits+3,"still inside the hush")
NOW=NOW+.5
Fire(s3,"OnShow")
RunTimers()
assert(played.kits==kits+4 and played.kit==5003,"target debuff gain")
-- ... but never the player's buffs
NOW=NOW+2
A.TargetChanged()
Fire(s1,"OnShow")
RunTimers()
assert(played.kits==kits+5 and played.kit==5001,"a retarget leaves player sensors alone")
-- an ancestor hidden and shown again (the UI hidden for a cinematic): the
-- watchers hush their containers, in any order within the frame
NOW=NOW+2
Fire(s1,"OnHide")
for i=1,#watch do Fire(watch[i],"OnHide") end
RunTimers()
NOW=NOW+30
for i=1,#watch do Fire(watch[i],"OnShow") end
Fire(s1,"OnShow")
RunTimers()
assert(played.kits==kits+5,"UI hidden and shown: silent")
-- quiet window after a loading screen, mute, channel
NOW=NOW+5
C.state.soundQuietUntil=NOW+2
Fire(s1,"OnHide")
RunTimers()
assert(played.kits==kits+5,"quiet after a loading screen")
C.state.soundQuietUntil=0
C.state.muteSounds=true
NOW=NOW+2
Fire(s1,"OnShow")
RunTimers()
assert(played.kits==kits+5,"muted")
C.state.muteSounds=false
C.state.soundChannel="SFX"
NOW=NOW+2
Fire(s1,"OnHide")
RunTimers()
assert(played.kits==kits+6 and played.kit==5002 and played.kitChannel=="SFX","unknown kits use the chosen channel")
C.state.soundChannel="Master"
-- kits are never registered natively; files still are
Alerts.ReleaseAll()
Alerts.SyncAuraSounds()
local regs={}
for _,row in pairs(auraSounds) do if row.spell>=7101 and row.spell<=7103 then regs[#regs+1]=row end end
assert(#regs==1 and regs[1].spell==7102 and regs[1].file==777 and regs[1].trigger==0,"file sounds keep AddAuraSound")
Alerts.ReleaseAll()
-- sensor edges allocate nothing
collectgarbage("collect")
collectgarbage("stop")
local mem=collectgarbage("count")
for _=1,300 do
    NOW=NOW+1.5;Fire(s1,"OnShow");RunTimers()
    NOW=NOW+1.5;Fire(s1,"OnHide");RunTimers()
end
local grew=collectgarbage("count")-mem
collectgarbage("restart")
assert(grew<1,"kit sensor edges allocate nothing ("..grew.." KB)")
-- no Lua per UNIT_AURA: a stacking aura changes bound regions only (the
-- button stays shown), which runs none of our scripts
local before=played.kits
R[R[Acquired(kp,"g1")].bind.count].text=Secret()
assert(timerCount==0 and played.kits==before,"stack changes run nothing")
-- the kit containers go when the bar's last kit value goes
k1.ov={sound="file:778"}
A.Sync("c1")
assert(Live("c1","player")==kp,"a kit value left on the bar: same containers")
k3.ov={sound="file:779"}
A.Sync("c1")
local np=Live("c1","player")
assert(np~=kp and #Find(np,function(_,s) return s.scripts~=nil and s.scripts.OnHide~=nil end)==0,
    "no kit value left: containers without sensors")
C.plans.c1=nil
A.Release("c1")
end

end
Features()

------------------------------------------------------------------ countdown and stack text per entry
-- The bar's "Show countdown" and "Show charges and stacks" stand behind each
-- spell's choice (timeText, stackText: 2 show, 3 hide). Hidden text is never
-- bound: a bound region is cleared, then hidden by hand; the stack glow keeps
-- its application bar. Text on top trades the levels of the two text frames
-- above the glows. Every change runs through the out-of-combat sync; sealed
-- buttons wait. The countdown regions exist while the bar or a spell shows
-- the countdown (a region set change is a new container).
local function TextChoices()
    C.views.c5=View("c5",2)
    local tv=C.views.c5
    assert(tv.stackText==true and tv.textTop==1 and tv.cdText==true,"text defaults: shown, stacks on top")
    local u1=Aura("c5","a5101","a","player",Set(5101))
    local u2=Aura("c5","a5102","a","player",Set(5102),{ov={stackText=3,timeText=3,textTop=3,stackGlow=2}})
    Plan("c5",2,{u1,u2})
    A.Sync("c5")
    local c=Live("c5","player")
    local function First(container,key) return R[Acquired(container,key)] end
    local g1,g2=First(c,"g1"),First(c,"g2")
    assert(g1.bind.text and g1.bind.count and g1.bind.textBinds==1 and g1.bind.countBinds==1,"bar default: both bound")
    assert(not g2.bind.text and not g2.bind.count and (g2.bind.textBinds or 0)==0 and (g2.bind.countBinds or 0)==0,
        "a hidden choice is never bound")
    assert(g2.bind.appBar and g2.bind.appOpts.maxApplications==2,"the stack glow keeps its application bar")
    -- the regions: stacks and countdown on two frames, stacks on top
    local count,dur=g1.bind.count,g1.bind.text
    local stacks,texts=R[count].parent,R[dur].parent
    assert(stacks~=texts and R[stacks].parent==Acquired(c,"g1") and R[texts].parent==Acquired(c,"g1"),
        "two text frames in the button")
    assert(R[stacks].level>R[texts].level,"stacks on top by default")
    -- shown again: bound and shown; hidden again: cleared and hidden
    u2.ov={stackGlow=2}
    A.Sync("c5")
    assert(Live("c5","player")==c,"a text choice changes no container")
    assert(g2.bind.text and g2.bind.count and g2.bind.textBinds==1 and g2.bind.countBinds==1,"shown: bound in place")
    local count2,dur2=g2.bind.count,g2.bind.text
    assert(R[count2].shown and R[dur2].shown,"shown regions")
    assert(R[R[count2].parent].level>R[R[dur2].parent].level,"back to the bar's order: stacks on top")
    u2.ov={stackText=3,timeText=3,stackGlow=2}
    A.Sync("c5")
    assert(not g2.bind.count and not g2.bind.text and g2.bind.countClears==1 and g2.bind.textClears==1,"hidden: cleared")
    assert(R[count2].shown==false and R[dur2].shown==false,"hidden: the regions hide")
    assert(g1.bind.count==count and g1.bind.text==dur and g1.bind.countBinds==1,"the other entry keeps its bindings")
    local writes=g2.bind.countBinds+g2.bind.countClears+g2.bind.textBinds+g2.bind.textClears
    A.Sync("c5")
    assert(g2.bind.countBinds+g2.bind.countClears+g2.bind.textBinds+g2.bind.textClears==writes,"unchanged: no call")
    u2.ov={stackGlow=2}
    A.Sync("c5")
    assert(g2.bind.count==count2 and g2.bind.text==dur2 and g2.bind.countBinds==2 and g2.bind.textBinds==2
        and R[count2].shown and R[dur2].shown,"shown again: rebound, shown")
    -- Text on top per spell: the countdown frame above the stacks frame
    u1.ov={textTop=3}
    A.Sync("c5")
    local shownBind=R[Acquired(c,"g1")].bind
    assert(R[R[shownBind.text].parent].level>R[R[shownBind.count].parent].level,"countdown on top")
    u1.ov={textTop=2}
    A.Sync("c5")
    assert(R[stacks].level>R[texts].level,"stacks on top again")
    -- the bar's switches: stacks off hides every entry without a choice
    tv.stackText=false;tv.styleGen=tv.styleGen+1
    u1.ov=C.EMPTY
    u2.ov={stackText=2,stackGlow=2}
    A.Sync("c5")
    assert(not g1.bind.count and R[count].shown==false and g2.bind.count==count2 and R[count2].shown,
        "bar off: a spell that shows its stacks keeps them")
    tv.textTop=2;tv.styleGen=tv.styleGen+1
    A.Sync("c5")
    assert(R[texts].level>R[stacks].level,"bar: countdown on top")
    tv.stackText,tv.textTop=true,1;tv.styleGen=tv.styleGen+1
    u2.ov={stackGlow=2}
    A.Sync("c5")
    assert(g1.bind.count==count and R[count].shown and R[stacks].level>R[texts].level,"bar on again")
    -- countdown off on the bar with no spell asking for it: containers
    -- without countdown regions; a spell that shows it brings them back
    tv.cdText=false;tv.styleGen=tv.styleGen+1
    A.Sync("c5")
    local plain=Live("c5","player")
    assert(plain~=c,"no countdown anywhere: a container without countdown regions")
    local p1=First(plain,"g1")
    assert(not p1.bind.text and p1.bind.count,"no countdown region, stacks bound")
    u2.ov={timeText=2,stackGlow=2}
    A.Sync("c5")
    local back=Live("c5","player")
    assert(back==c,"a spell that shows the countdown: the pooled container with the regions")
    assert(g2.bind.text==dur2 and not g1.bind.text and R[dur].shown==false,"only that spell's countdown is bound")
    tv.cdText=true;tv.styleGen=tv.styleGen+1
    u2.ov={stackGlow=2}
    A.Sync("c5")
    assert(Live("c5","player")==c and g1.bind.text==dur and R[dur].shown,"bar countdown on again")
    -- combat: nothing touches sealed buttons; the change waits for combat end
    COMBAT=true
    u1.ov={stackText=3}
    A.Sync("c5")
    assert(g1.bind.count==count and A.pending.c5==true,"combat: deferred")
    COMBAT=false
    A.FlushPending()
    assert(not g1.bind.count and R[count].shown==false and A.pending.c5==nil,"after combat: cleared")
    u1.ov=C.EMPTY
    A.Sync("c5")
    -- The look signature covers every field Look writes: a font shadow or
    -- rendering change restyles aura buttons like a size change.
    local function Shadows()
        local n=0
        for _,s in pairs(R) do if s.kind=="FontString" then n=n+(s.calls.SetShadowColor or 0) end end
        return n
    end
    local before=Shadows()
    C.state.fontShadow,C.state.fontRendering,C.state.fontShadowOpacity,C.state.fontShadowDistance=true,1,100,2
    tv.styleGen=tv.styleGen+1
    A.Restyle("c5")
    assert(Shadows()>before,"a shadow change restyles the aura text")
    local shadowed=Shadows()
    A.Restyle("c5")
    assert(Shadows()==shadowed,"the same look: no restyle")
    C.state.fontShadowDistance=1
    A.Restyle("c5")
    assert(Shadows()>shadowed,"a shadow distance change restyles")
    C.state.fontShadow,C.state.fontRendering,C.state.fontShadowOpacity,C.state.fontShadowDistance=nil,nil,nil,nil
    A.Restyle("c5")
    C.plans.c5=nil
    A.Release("c5")
end
TextChoices()
-- Every field Look writes must independently invalidate the right display.
do
    local file=assert(io.open(root.."/MSUF_Suite_CooldownManager/AuraButtons.lua","rb"))
    local text=file:read("*a"):gsub("\r","")
    file:close()
    local code=assert(text:match("\n(local function Signature%(lk, bar%)\n.-\nend)\n"),"look signature")
    local signature=assert(loadstring("local sig,tconcat={},table.concat\n"..code.."\nreturn Signature"))()
    local body=assert(text:match("\nlocal function Look%(rec, view%)\n(.-)\n    return Signature"),"Look body")
    local values,seen={},0
    for names in body:gmatch("\n%s*(lk%.[%w_.,%s]-)%s*=") do
        for name in names:gmatch("lk%.(%w+)") do values[name]=1 end
    end
    local barOnly={tall=true,axis=true,smooth=true,tex=true,fr=true,fg=true,fb=true,bgA=true,icon=true,side=true,smax=true,marks=true}
    local flags={shadow=true,edge=true,tip=true,borders=true,icon=true,numbers=true,tall=true,smooth=true}
    for key in pairs(flags) do
        assert(values[key], "Look missed "..key)
        values[key]=true
    end
    local icon,timer=signature(values,false),signature(values,true)
    for name,value in pairs(values) do
        seen=seen+1
        if flags[name] then values[name]=false else values[name]=2 end
        assert(signature(values,true)~=timer,"bar missed "..name)
        assert((signature(values,false)==icon)==(barOnly[name]==true),"icon signature mishandled "..name)
        values[name]=value
    end
    assert(seen==46,"Look scan found "..seen.." fields")
end
OwnAnchors("every container")

-- The action-bar bridge owns only native aura presentation. Routes are
-- public out of combat; slot, page and form storms share one trailing pass;
-- in combat only records whose button no longer shows their spell go off.
do
    LoadRuntime("ActionGlows.lua")
    LoadRuntime("ActionUsableGlows.lua")
    local bridge=C.ActionGlows
    local action,paged=New("Button",UIParent),New("Button",UIParent)
    function Methods:GetSize() return 36,36 end
    function Methods:GetAttribute(key) local a=R[self].attrs;return a and a[key] end
    R[action].attrs,R[paged].attrs={action=5},{action=6}
    -- The slots' actions as GetActionInfo reports them (kind, id, subtype).
    local slots={[5]={"spell",123,"spell"},[6]={"macro",123,"spell"},[77]={"spell",999,"spell"}}
    rawset(_G,"GetActionInfo",function(slot) local a=slots[slot];if a then return a[1],a[2],a[3] end end)
    local visits=0
    S.ActionBarButtonSwipe=function()return nil end
    S.ForEachActionBarButtonForSpell=function(spell,callback)
        assert(not COMBAT and spell==123,"only a public OOC action route is queried")
        visits=visits+1
        callback(action)
        callback(paged)
        return 2
    end
    -- The suite action bars run (their module state), and a wanted flip
    -- asks the flush to re-register the slot, page and form events.
    S.states={actionbars={active=true}}
    local schedules=0
    C.Flush,C.Schedule={dirty={}},function() schedules=schedules+1 end
    C.M.active=true
    C.entries.bridge={key="a456",slot="bridge",auraIDs={[456]=true},ov={actionGlowSpell=123}}
    C.views.bridge={glowStyle=4,glowTint=false,glowR=1,glowG=1,glowB=1}
    local made=#containers
    bridge.Refresh()
    assert(bridge.wanted and C.Flush.dirty.events and schedules==1,"glows wanted: the events follow")
    assert(#containers==made+2,"one container per decorated button")
    local container,second=containers[made+1],containers[made+2]
    local button=R[container].slots.glow.buttons[1]
    assert(R[container].parent==action and R[button].allPoints==action and R[second].parent==paged,
        "glow follows the actual action button")
    assert(R[container].slots.glow.cand.includeSpellIDs[456] and R[container].enabled==true,"native received-buff binding")
    assert(R[container].editPreview==false and R[second].editPreview==false,
        "12.1.5: action glows kept Blizzard Edit Mode's sample auras")
    assert(not R[button].bind.icon and not R[button].bind.text,"no duplicate action icon or timer")
    local count=#containers
    bridge.Refresh()
    assert(#containers==count,"same route reuses the aura container")
    -- A storm of slot, page and form events: one pass, 0.2 s after the first.
    local before,armed=visits,timerCount
    for _=1,100 do bridge.RouteChanged() end
    assert(visits==before and timerCount==armed+1,"a route storm arms one trailing pass and visits nothing yet")
    RunTimers()
    assert(visits==before+1,"the trailing pass visits once")
    C.entries.bridge.ov.actionGlowMode=2
    C.entries.bridge.ov.stackGlow=3
    C.entries.bridge.ov.stackGlowOp=2
    bridge.Refresh()
    assert(#containers==count+2,"the stack mode takes its own record per button")
    local stacked,stackedPaged=containers[count+1],containers[count+2]
    local stackButton=R[stacked].slots.glow.buttons[1]
    assert(not R[container].enabled and not R[second].enabled and R[stackButton].bind.appOpts.maxApplications==4,
        "mode change retires presence and binds native exact-stack geometry")
    -- In combat a form change pages the second button to another spell;
    -- the first keeps its slot. Nothing is touched before the trailing
    -- pass (the page applies a frame later); then only the paged one goes.
    COMBAT,ACCESS,AURAS_SECRET=true,false,true
    before=visits
    R[paged].attrs.action=77
    bridge.RouteChanged()
    assert(R[stacked].enabled and R[stackedPaged].enabled,"no switch before the page applied")
    RunTimers()
    assert(R[stacked].enabled==true and R[stackedPaged].enabled==false and bridge.pending and visits==before,
        "in combat only the record whose button lost its spell goes off; no visit, no sealed region touched")
    R[paged].attrs.action=6
    bridge.RouteChanged()
    RunTimers()
    assert(R[stackedPaged].enabled==true,"paged back in combat: the glow comes back")
    slots[5]={Secret(),Secret(),Secret()}
    bridge.RouteChanged()
    RunTimers()
    assert(R[stacked].enabled==false,"an unreadable action counts as moved")
    slots[5]={"spell",123,"spell"}
    COMBAT,ACCESS,AURAS_SECRET=false,true,false
    bridge.Refresh()
    assert(R[stacked].enabled and R[stackedPaged].enabled and not bridge.pending,"safe route rebind resumes")
    -- A new entry with the same mode takes the records nobody placed.
    C.entries.bridge=nil
    C.entries.other={key="a789",slot="bridge",auraIDs={[789]=true},ov={actionGlowSpell=123,actionGlowMode=2,stackGlow=2}}
    bridge.Refresh()
    bridge.Refresh()
    assert(#containers==count+2 and R[stacked].enabled and R[stacked].slots.glow.cand.includeSpellIDs[789]
        and not R[stacked].slots.glow.cand.includeSpellIDs[456],"a freed record is reused for another entry")
    -- Without running action bars there is nothing to decorate.
    C.Flush.dirty.events=nil
    S.states.actionbars.active=false
    bridge.Refresh()
    assert(not bridge.wanted and C.Flush.dirty.events and not R[stacked].enabled and not R[stackedPaged].enabled,
        "action bars off: no glow wanted, every record off, the events follow")
    local quiet=timerCount
    bridge.RouteChanged()
    assert(timerCount==quiet,"nothing wanted: route events arm nothing")
    -- The action bars start again (MSUFSuite.ActionBars.BindingsChanged):
    -- that always arms the pass, which finds the glows wanted again.
    S.states.actionbars.active=true
    bridge.RouteChanged(true)
    assert(timerCount==quiet+1,"the action bars starting arms the pass")
    RunTimers()
    assert(bridge.wanted and R[stacked].enabled and R[stackedPaged].enabled,"the glows come back with the action bars")
    -- Forever with a gamepad panel open: a new record's slot waits for the
    -- panel (SmartNavigation, see Display); the pass runs once it closed.
    local pad=C_Timer.Gamepad
    pad.Open(NS.Client)
    C.entries.third={key="a790",slot="bridge",auraIDs={[790]=true},ov={actionGlowSpell=123,actionGlowMode=2,stackGlow=2}}
    local held=#containers
    bridge.Refresh()
    assert(#containers==held and bridge.pending and pad.Waiting(),"an action glow built its slot under an open gamepad panel")
    pad.Close()
    assert(#containers==held+2 and not bridge.pending and not pad.Waiting(),
        "the action glow did not build after the gamepad panel closed")
    C.entries.third=nil
    bridge.Refresh()
    pad.Finish(NS.Client)
    -- Native B outer / A inner hierarchy implements A AND B without addon
    -- aura getters. The stack threshold still belongs to A, not to B.
    C_Timer.GlowAnd={mark=#containers}
    C.entries.other.ov.actionGlowRequireSpell=321
    bridge.Refresh()
    assert(#containers==C_Timer.GlowAnd.mark+4,"conditional bridge did not build two levels per action")
    C_Timer.GlowAnd.outer,C_Timer.GlowAnd.inner=containers[C_Timer.GlowAnd.mark+1],containers[C_Timer.GlowAnd.mark+2]
    C_Timer.GlowAnd.gate=R[C_Timer.GlowAnd.outer].slots.glow.buttons[1]
    C_Timer.GlowAnd.main=R[C_Timer.GlowAnd.inner].slots.glow.buttons[1]
    assert(R[C_Timer.GlowAnd.inner].parent==C_Timer.GlowAnd.gate and R[C_Timer.GlowAnd.main].parent==C_Timer.GlowAnd.inner and R[C_Timer.GlowAnd.outer].slots.glow.cand.includeSpellIDs[321]
        and R[C_Timer.GlowAnd.inner].slots.glow.cand.includeSpellIDs[789],"native AND topology/filters wrong")
    assert(R[C_Timer.GlowAnd.main].bind.appOpts.maxApplications==2,"secondary buff replaced the primary stack condition")
    C.entries.other.ov.actionGlowRequireSpell=654
    bridge.Refresh()
    assert(#containers==C_Timer.GlowAnd.mark+4 and R[C_Timer.GlowAnd.outer].slots.glow.cand.includeSpellIDs[654]
        and not R[C_Timer.GlowAnd.outer].slots.glow.cand.includeSpellIDs[321],"secondary edit leaked an old filter or allocated containers")
    COMBAT,ACCESS,AURAS_SECRET=true,false,true
    C.entries.other.ov.actionGlowRequireSpell=987
    bridge.Refresh()
    assert(bridge.pending and R[C_Timer.GlowAnd.outer].slots.glow.cand.includeSpellIDs[654],"secret edit touched sealed hierarchy")
    bridge.Release()
    assert(not R[C_Timer.GlowAnd.outer].enabled,"restricted release left the C_Timer.GlowAnd.outer C_Timer.GlowAnd.gate active")
    COMBAT,ACCESS,AURAS_SECRET=false,true,false
    bridge.Refresh()
    assert(R[C_Timer.GlowAnd.outer].enabled and R[C_Timer.GlowAnd.outer].slots.glow.cand.includeSpellIDs[987],"safe refresh lost pending secondary choice")
    -- The additional buff remains on the player, primary harmful aura on
    -- target. Unit/filter changes take a separate sealed native record.
    C.entries.other.ov.actionGlowUnit=2
    C_Timer.GlowAnd.targetMark=#containers
    bridge.Refresh()
    C_Timer.GlowAnd.targetOuter=containers[C_Timer.GlowAnd.targetMark+1]
    C_Timer.GlowAnd.targetInner=containers[C_Timer.GlowAnd.targetMark+2]
    assert(R[C_Timer.GlowAnd.targetOuter].unit=="player"
        and R[C_Timer.GlowAnd.targetOuter].slots.glow.filter=="HELPFUL"
        and R[C_Timer.GlowAnd.targetInner].unit=="target"
        and R[C_Timer.GlowAnd.targetInner].slots.glow.filter=="HARMFUL|PLAYER",
        "target AND bridge changed the secondary unit or lost own-debuff filtering")
    assert(bridge.targetWanted,"target-only bridge must request target identity events")
    COMBAT,ACCESS,AURAS_SECRET=true,false,true
    C_Timer.GlowAnd.outerUpdates=R[C_Timer.GlowAnd.targetOuter].updates
    C_Timer.GlowAnd.innerUpdates=R[C_Timer.GlowAnd.targetInner].updates
    bridge.TargetChanged()
    assert(R[C_Timer.GlowAnd.targetOuter].updates==C_Timer.GlowAnd.outerUpdates+1
        and R[C_Timer.GlowAnd.targetInner].updates==C_Timer.GlowAnd.innerUpdates,
        "retarget must rebuild the outer assignment without calling the sealed inner target")
    COMBAT,ACCESS,AURAS_SECRET=false,true,false
    C.entries.other.ov.actionGlowUnit=nil
    bridge.Refresh()
    assert(not R[C_Timer.GlowAnd.targetOuter].enabled and R[C_Timer.GlowAnd.outer].enabled,
        "switching aura source left the old target record running")
    assert(not bridge.targetWanted,"clearing target source left a target identity watcher")
    C.entries.other.ov.actionGlowRequireSpell=nil
    bridge.Refresh()
    assert(not R[C_Timer.GlowAnd.outer].enabled and R[stacked].enabled,"clearing the extra condition failed to restore the single-buff record")
    C.entries.other=nil
    bridge.Refresh()
    assert(not R[stacked].enabled and not bridge.wanted,"removed entry releases its glow")
    bridge.Release()
    C.M.active=false
    C.views.bridge=nil
    S.ForEachActionBarButtonForSpell=nil
    rawset(_G,"GetActionInfo",nil)
end

------------------------------------------------------------------ instruction budgets
do
    -- Lua VM instructions of fn(...) with the GC stopped (deterministic for one
    -- interpreter build): the budgets of the hot paths. A budget holds the
    -- instructions measured on 2026-10-01 before the wave-1 restructuring plus
    -- 2 %; a path may get cheaper, never dearer.
    local function Cost(fn,...)
        local n=0
        collectgarbage("stop")
        debug.sethook(function() n=n+1 end,"",1)
        fn(...)
        debug.sethook()
        collectgarbage("restart")
        return n
    end
    local function Budget(label,used,baseline)
        assert(used<=math.floor(baseline*1.02),
            ("%s: %d instructions, budget %d (+2%%)"):format(label,used,math.floor(baseline*1.02)))
    end
    -- Aura sync: an unchanged structural sync of a compact bar and of a
    -- buff bar (every flush that marks them runs it).
    -- 2026-11-06: Both self-target dedup and own-only Lifebloom add cold
    -- slot/filter checks; native aura events still run no Lua. Measured 15766.
    Budget("aura sync: an unchanged compact bar",Cost(A.Sync,"buf"),15766)
    C.views.c6=View("c6",3)
    local rows={}
    for i=1,4 do rows[i]=Aura("c6","a"..(6300+i),"a","player",Set(6300+i)) end
    Plan("c6",3,rows)
    A.Sync("c6")
    -- 2026-10-17 icon skins and shapes and 2026-10-20 the pandemic window's
    -- style and per-spell switch (accepted trades, merged test build): 3987
    -- for the skins plus 39 for the pandemic stamps.
    Budget("aura sync: an unchanged buff bar",Cost(A.Sync,"c6"),3987+39)
    -- A look change restyles every button of the compact bar (a baseline
    -- measured on 2026-10-02 at q11/merge, before the named modes of wave 3).
    do
        local view=C.views.buf
        view.zoom=(view.zoom or 8)+1
        view.styleGen=(view.styleGen or 0)+1
        Budget("aura restyle: a zoom change on the compact bar",Cost(A.Restyle,"buf"),179539)
    end
    A.Release("c6")
    C.views.c6,C.plans.c6=nil,nil
end

------------------------------------------------------------------ build and restyle budget
-- Blizzard's AddAuraGroup pre-builds a batch of ten buttons
-- (CustomAuraContainerConstants.FrameCreationBatchSize, Blizzard_Custom-
-- AuraContainer.lua) and its frame provider hands out the newest free one
-- (table.remove of the available list; a released frame goes back on top),
-- so a one-frame entry group only ever shows that button. Only it carries
-- regions and is restyled; the other nine hold one wake sensor each.
-- Measured on the same two bars before buttons were built per batch: icons
-- 2321 objects, 7204 writes to build, 4480 to restyle, 230 per choice;
-- stack bars 2201, 6404, 3560, 250 and 81 aura containers (two sensor
-- containers in each of the forty buttons).
-- Accepted trade (2026-10-20): every button with the pandemic window builds
-- its glow with both looks (flipbook and edges, so a style change restyles
-- in place) inside the region Blizzard shows: +8 objects and +19 writes per
-- button to build (icons 385 -> 449 and 724 -> 876, bars 297 -> 329 and
-- 644 -> 720); a restyle no longer redraws fixed edges: -20 writes per
-- button (icons 448 -> 288, bars 356 -> 276).
-- Accepted trade (2026-12-22): only the painted style's loop runs, so a style
-- choice stops one loop and starts another: +1 write per choice, once. Built
-- glows run fewer loops: -16 and -8 writes to build.
do
    local function Budget(kind,entries,setup,choiceOv)
        C.views.c6=View("c6",kind)
        local view=C.views.c6
        setup(view)
        Plan("c6",kind,entries)
        local m,w,n=tally.made,tally.writes,#containers
        A.Sync("c6")
        local built,builtWrites=tally.made-m,tally.writes-w
        local c=Live("c6","player")
        w=tally.writes
        view.zoom=14;view.styleGen=view.styleGen+1
        A.Restyle("c6")
        local restyle=tally.writes-w
        w=tally.writes
        entries[1].ov=choiceOv
        A.Sync("c6")
        local choice=tally.writes-w
        assert(Live("c6","player")==c,"the budget bar rebuilt its container")
        A.Release("c6")
        C.views.c6,C.plans.c6=nil,nil
        return built,builtWrites,restyle,choice,#containers-n
    end
    local icons={}
    for i=1,8 do icons[i]=Aura("c6","a"..(6100+i),"a","player",Set(6100+i),{ov={auraGlow=true}}) end
    local b,bw,r,c,n=Budget(2,icons,function(view) view.pandemic=true end,{auraGlow=true,swipe=2,glowStyle=3,timeText=3})
    assert(b<=449 and bw<=756 and r<=184 and c<=24 and n==1,
        ("eight glowing icons: %d objects, %d writes to build, %d to restyle, %d per choice, %d containers"):format(b,bw,r,c,n))
    local bars={}
    for i=1,4 do bars[i]=Aura("c6","a"..(6200+i),"a","player",Set(6200+i),{ov={stackGlow=3}}) end
    b,bw,r,c,n=Budget(3,bars,function(view) view.barStacks,view.barStackColorAt=true,4 end,{stackGlow=5,glowStyle=3,timeText=3})
    assert(b<=329 and bw<=660 and r<=220 and c<=26 and n==9,
        ("four stack bars: %d objects, %d writes to build, %d to restyle, %d per choice, %d containers"):format(b,bw,r,c,n))
    -- Should Blizzard show a bare button after all, it is built a frame
    -- later; in combat or while auras are secret, once they open again.
    C.views.c6=View("c6",2)
    C.views.c6.pandemic,C.views.c6.pandemicStyle=true,1
    Plan("c6",2,{icons[1]})
    A.Sync("c6")
    local list=Buttons(Live("c6","player"),"g1")
    local function Wake(i)
        local kid=R[list[i]].kids[1]
        assert(R[kid].scripts.OnShow and not R[kid].scripts.OnHide,"a bare button's wake sensor")
        R[kid].scripts.OnShow(kid)
    end
    local timers=timerCount
    Wake(3)
    assert(next(R[list[3]].bind)==nil and timerCount==timers+1,"a woken button is built a frame later")
    RunTimers()
    assert(R[list[3]].bind.icon and R[list[3]].bind.cooldown,"a bare button Blizzard showed was not built")
    -- Its aura may be inside the pandemic window already, and Blizzard plays
    -- the loop on the way in only.
    assert(R[R[list[3]].bind.panLoop].playing,"a button built late left its pandemic flipbook dark")
    COMBAT=true
    Wake(4)
    RunTimers()
    assert(next(R[list[4]].bind)==nil,"a bare button was built in combat")
    COMBAT=false
    A.FlushPending()
    assert(R[list[4]].bind.icon,"the woken button was not built after combat")
    A.Release("c6")
    -- The shown button refused right after its batch: built late as well (a region set of its own: a new container).
    Plan("c6",2,{Aura("c6","a6302","a","player",Set(6302),{ov={stackGlow=2}})})
    ACCESS=Secret()
    A.Sync("c6")
    local refused=Acquired(Live("c6","player"),"g1")
    assert(next(R[refused].bind)==nil,"a button that refuses is not built")
    ACCESS=true
    A.FlushPending()
    A.Sync("c6")
    assert(R[refused].bind.icon and R[R[refused].bind.panLoop].playing,"a button built after it refused left its pandemic flipbook dark")
    A.Release("c6")
    -- Forever with a gamepad panel open (SmartNavigation, see Display): a new
    -- bar's groups and a woken stack-colour button's sensor slot would be
    -- walked from our execution. Both wait for the panel and build once it
    -- closed.
    local pad=C_Timer.Gamepad
    pad.Open(NS.Client)
    C.views.c5=View("c5",3)
    C.views.c5.barStacks,C.views.c5.barStackColorAt=true,4
    Plan("c5",3,{Aura("c5","a6301","a","player",Set(6301),{ov={stackGlow=3}})})
    local made=#containers
    A.Sync("c5")
    assert(#containers==made and A.pending.c5 and pad.Waiting(),"a bar built aura groups under an open gamepad panel")
    pad.Close()
    assert(not pad.Waiting() and not A.pending.c5 and Live("c5","player"),"the bar did not build after the gamepad panel closed")
    -- Its stack-colour and stack-glow sensors keep their real auras in Blizzard's Edit Mode, like the bar.
    local sensors=0
    for i=made+1,#containers do
        local s=R[containers[i]]
        if R[s.parent].button then
            sensors=sensors+1
            assert(s.editPreview==false,"12.1.5: a stack sensor kept Blizzard Edit Mode's sample auras")
        end
    end
    assert(sensors>0,"the stack-colour bar built no sensor container")
    list=Buttons(Live("c5","player"),"g1")
    pad.Reopen()
    Wake(5)
    RunTimers()
    assert(next(R[list[5]].bind)==nil and pad.Waiting(),"a woken button built its stack sensor under an open gamepad panel")
    pad.Close()
    assert(next(R[list[5]].bind)~=nil and not pad.Waiting(),"the woken button was not built after the gamepad panel closed")
    -- Blizzard never grows a group's pool on its own (one frame of ten,
    -- AddAuraGroup above asserts maxFrameCount 1; Const.lua K.Child), so no
    -- initializeFrame runs outside our own, waiting builds.
    pad.Finish(NS.Client)
    A.Release("c5")
    C.views.c5,C.plans.c5=nil,nil
    C.views.c6,C.plans.c6=nil,nil
end

------------------------------------------------------------------ bounded option caches
-- A color picker drag makes a new threshold or stack color on every tick. The
-- option objects are shared per value, kept in two bounded generations, and
-- what falls out is collected.
do
    local limit=C.Const.CACHE_LIMIT
    assert(type(limit)=="number" and limit<=1024,"the option caches have a limit")
    local liveBindings,liveFormatters=setmetatable({},{__mode="v"}),setmetatable({},{__mode="v"})
    local makeBinding,makeFormatter=C_DurationUtil.CreateDurationTextBinding,C_StringUtil.CreateNumericRuleFormatter
    C_DurationUtil.CreateDurationTextBinding=function()
        local binding=makeBinding()
        bindings[#bindings]=nil
        liveBindings[#liveBindings+1]=binding
        return binding
    end
    C_StringUtil.CreateNumericRuleFormatter=function()
        local formatter=makeFormatter()
        formatters[#formatters]=nil
        liveFormatters[#liveFormatters+1]=formatter
        return formatter
    end
    local function Count(set)
        collectgarbage("collect")
        local n=0
        for _ in pairs(set) do n=n+1 end
        return n
    end
    local state=C.state
    local savedR,savedG,savedB=state.thR,state.thG,state.thB
    local first=C.AuraButtons.TextOpts(77)
    assert(C.AuraButtons.TextOpts(77)==first,"one threshold and color: one shared binding")
    local bound=Count(liveBindings)
    for i=1,4*limit do
        state.thR,state.thG,state.thB=(i%256)/255,math.floor(i/256)/255,.25
        C.AuraButtons.TextOpts(77)
    end
    assert(Count(liveBindings)-bound<=2*limit,"a threshold color drag kept "..(Count(liveBindings)-bound).." bindings alive")
    state.thR,state.thG,state.thB=savedR,savedG,savedB
    -- stack text: one formatter per (N, color) of an entry's choices
    local drag=Aura("c4","a4301","a","player",Set(4301),{ov={stackColorAt=7,stackColor="000000"}})
    Plan("c4",2,{drag})
    A.Sync("c4")
    local bound=Count(liveFormatters)
    for i=1,3*limit do
        drag.ov={stackColorAt=7,stackColor=("%06x"):format(i*977)}
        A.Sync("c4")
    end
    assert(Count(liveFormatters)-bound<=2*limit,"a stack color drag kept "..(Count(liveFormatters)-bound).." formatters alive")
    drag.ov={stackColorAt=7,stackColor="123456"}
    A.Sync("c4")
    local button=R[Acquired(Live("c4","player"),"g1")]
    assert(button.bind.countFormatter and button.bind.countFormatter.points[3].format=="|cff123456%d|r","the dragged color reached the button")
    C_DurationUtil.CreateDurationTextBinding,C_StringUtil.CreateNumericRuleFormatter=makeBinding,makeFormatter
    drag.ov=C.EMPTY
    A.Sync("c4")
end

local nativeFile=PlaySoundFile
PlaySoundFile=function(file,channel)
    if file==7466901 then return false end
    return nativeFile(file,channel)
end
local fallbackKits=played.kits
assert(Alerts.Play("kit:316531",true)==true and played.kits==fallbackKits+1,
    "a CDM file unavailable on this client falls back to the sound kit")
PlaySoundFile=nativeFile
-- A kit without a mapped file plays like Blizzard's viewer plays it.
local kits=played.kits
assert(Alerts.Play("kit:5001",true)==true and played.kits==kits+1 and played.kit==5001,
    "an unmapped kit did not play through C_Sound.PlaySoundWithOptions")

------------------------------------------------------------------ summon/manual clocks, real Sample and native aura bindings
do (function()
    A.ReleaseAll()
    local T=C.AuraTimers
    local oldCooldown=C_Spell.GetSpellCooldown
    local cooldowns={}
    local cooldownReads=0
    C_Spell.GetSpellCooldown=function(spell)
        cooldownReads=cooldownReads+1
        return cooldowns[spell] or {isActive=false,isEnabled=true,isOnGCD=false}
    end
    local dtCalls=0
    local function Duration(start,length)
        local d={start=start,length=length}
        function d:SetTimeFromStart(a,b)
            assert(not IsSecret(a) and not IsSecret(b),"manual clock inputs must be public")
            self.start,self.length=a,b
        end
        return d
    end
    C_DurationUtil.CreateDuration=function() return Duration(0,0) end
    local make=C_DurationUtil.CreateDurationTextBinding
    C_DurationUtil.CreateDurationTextBinding=function()
        local binding=make()
        function binding:Assign(template) self.template=template end
        function binding:SetFontString(fs) self.font=fs end
        function binding:SetDuration(d) self.duration=d end
        return binding
    end
    function Methods:SetTimerDuration(d,interpolation,direction)
        assert(type(d)=="table" and interpolation==0 and (direction==0 or direction==1),"native duration object sink")
        R[self].duration,R[self].direction=d,direction
        dtCalls=dtCalls+1
    end
    function Methods:SetCooldownFromDurationObject(d) R[self].duration=d end
    function Methods:Clear() R[self].duration=nil end
    local totems={}
    local reads=0
    GetNumTotemSlots=function() return 4 end
    GetTotemInfo=function(slot)
        reads=reads+1
        local t=totems[slot]
        if not t then return false,"",0,0,0,1,0 end
        return t.have,"",t.start,t.length,0,1,t.spell
    end
    GetTotemDuration=function(slot) return assert(totems[slot]).object end
    local spirit=Aura("bar","b1260565","b","player",Set(1260511,1260565))
    local chi=Aura("bar","a406220","a","player",Set(406220),{base=406220,ov={auraGlow=true,stackGlow=2,sound="kit:5001"}})
    local yu=Aura("bar","a389422","a","player",Set(389422),{base=389422})
    C.views.bar=View("bar",3)
    local view=C.views.bar
    view.maxIcons=1 -- Simulate a saved custom cooldown limit on a timer bar.
    local plan=Plan("bar",3,{spirit,chi,yu})
    assert(plan.hasTimers and chi.timer and yu.timer and not spirit.timer,"cold alias classification")
    A.Sync("bar")
    local rec=C.AuraContainers.live.bar.aura.player
    assert(rec.fixed and #rec.keys==3,"summon bars retain entry positions and native aura routes")
    local native=R[Acquired(rec.frame,rec.keys[2])].bind
    assert(native.icon and native.name and native.count and native.appBar and not native.bar and not native.text,
        "summon duration ownership keeps icon/name/stacks/glows while excluding the zero aura clock")
    assert(native.shownAnims,"native aura glow preserved")
    local function Timer(key)
        local cell=C.bars.bar.cells[key]
        for _,child in ipairs(R[cell].kids or {}) do
            local s=R[child]
            if child.part and child.part.dur then
                for _,gate in ipairs(s.kids or {}) do
                    if gate.timerRow then return gate.timerRow end
                end
            end
        end
        error("timer row missing at cell "..key)
    end
    local crane,dragon=Timer(2),Timer(3)
    assert(crane.binding~=dragon.binding,"each timer owns a separate text binding")
    assert(not crane.frame:IsShown() and not dragon.frame:IsShown(),"permanent aura alone does not start a summon clock")
    local d=Duration(NOW,12)
    totems[1]={have=true,spell=325197,start=NOW,length=12,object=d}
    T.Totem(nil,nil,1)
    assert(crane.frame:IsShown() and not dragon.frame:IsShown() and crane.binding.duration==d,
        "Chi-Ji cast ID matches aura alias and uses the game's 12-second duration")
    assert(R[crane.frame.part.bar].duration==d and R[crane.gate].duration==d,"native bar, text and completion share one clock")
    local latest=crane.binding.duration
    ACCESS=false;AURAS_SECRET=true
    totems[1].object=Duration(Secret(),Secret())
    T.Totem(nil,nil,1)
    assert(crane.binding.duration==totems[1].object,"secret numeric duration data goes to native sinks only")
    totems[1].have,totems[1].spell=Secret(),Secret()
    T.Totem(nil,nil,1)
    T.Totem(nil,nil,Secret())
    T.Cast(nil,nil,Secret(),nil,Secret())
    T.Cast(nil,nil,"player",nil,Secret())
    -- M+ hides both event identity and direct totem identity. Blizzard's
    -- native CDM item has already associated its public cooldownID/slot.
    local oldCatalog=C.Catalog
    -- Chi-Ji overrides Yu'lon. The native cooldown keeps its base spell,
    -- unlike the readable GetTotemInfo cast ID used in the open world.
    C.Catalog={records=setmetatable({[701]={spell=322118,override=325197},[702]={spell=322118},[703]={spell=9999}},
        {__index=function(_,key) assert(not IsSecret(key),"secret catalog key");return nil end})}
    local function Source(fields)
        return setmetatable({}, {__index=fields,__newindex=function() error("native source write") end})
    end
    local nativeData={slot=1,spellID=Secret(),expirationTime=Secret(),duration=Secret()}
    local source=Source({cooldownID=701,totemData=nativeData})
    R[crane.gate].scripts.OnCooldownDone(crane.gate)
    assert(not crane.active,"prepare a fresh summon inside the instance")
    local directReads=reads
    T.Totem(nil,nil,1);T.Cast(nil,nil,"player",nil,Secret())
    assert(not crane.active,"restricted direct events cannot identify the summon")
    T.Source(source)
    assert(crane.active and crane.binding.duration==totems[1].object and crane.source==source,
        "M+ uses the native CDM slot without inspecting protected spell/timing fields")
    assert(not dragon.active,"a Chi-Ji override cannot start the base Yu'lon timer")
    assert(reads==directReads+1,"source binding performs no additional GetTotemInfo query")
    local unchanged=crane.binding.duration
    for _,bad in ipairs({Secret(),Source({cooldownID=Secret()}),Source({cooldownID=701,totemData=Secret()}),
        Source({cooldownID=701,totemData={slot=Secret()}}),Source({cooldownID=703,totemData=nativeData})}) do
        T.Source(bad)
    end
    assert(crane.binding.duration==unchanged,"unreadable/unrelated native records preserve the running clock")
    T.Source(Source({cooldownID=701}))
    assert(crane.active,"an inactive duplicate source cannot cancel the active source")
    local sourceFields={cooldownID=701,totemData=nil}
    local removed=Source(sourceFields)
    sourceFields.totemData=nativeData;T.Source(removed)
    sourceFields.totemData=nil;T.Source(removed)
    assert(not crane.active,"native totem removal retires its own timer")
    -- A settings sync preserves native time, even with a manual override.
    chi.ov.timerDuration=25;Plan("bar",3,{spirit,chi,yu});A.Sync("bar")
    nativeData.expirationTime,nativeData.duration=NOW+8,12
    T.Source(source)
    assert(crane.binding.duration.start==NOW-4 and crane.binding.duration.length==25,
        "public native time preserves a custom summon duration after mid-cast setup")
    nativeData.expirationTime,nativeData.duration=Secret(),Secret()
    T.Source(source)
    assert(crane.binding.duration==crane.manual and crane.binding.duration.length==25,
        "protected native timing cannot replace an established configured clock")
    chi.ov.timerDuration=nil;Plan("bar",3,{spirit,chi,yu});A.Sync("bar")
    T.Source(source)
    local frames,timersBefore=tally.made,timerCount
    local hot=collectgarbage("count")
    collectgarbage("stop")
    for i=1,1000 do T.Source(source) end
    local sourceMemory=collectgarbage("count")-hot
    collectgarbage("restart")
    assert(sourceMemory<1,"native source routing allocated "..sourceMemory.." KB")
    assert(tally.made==frames and timerCount==timersBefore,"native refresh adds no frames or Lua timers")
    -- Both picker choices must share the effective spell: a Blizzard row
    -- retains Yu'lon as its base, while a custom row names the Chi-Ji aura.
    local blizzard=Aura("bar","b701","b","player",Set(322118,325197,406220),
        {base=322118,spell=325197,override=325197})
    Plan("bar",3,{blizzard,chi,yu});A.Sync("bar")
    local nativeCrane,aliasCrane,nativeDragon=Timer(1),Timer(2),Timer(3)
    assert(nativeCrane.cast==325197 and aliasCrane.cast==325197,
        "Blizzard and custom Chi-Ji rows prefer the current spell over the shared Yu'lon base")
    T.Source(source)
    assert(nativeCrane.active and aliasCrane.active and not nativeDragon.active
        and nativeCrane.binding.duration==totems[1].object and aliasCrane.binding.duration==totems[1].object,
        "both default Chi-Ji choices use the same native instance clock")
    -- Blizzard may draw an active bar without exposing a usable totem record.
    -- Model its native widget values (not an invented duration object), with
    -- every payload opaque and its own timer text disabled.
    R[nativeCrane.gate].scripts.OnCooldownDone(nativeCrane.gate)
    R[aliasCrane.gate].scripts.OnCooldownDone(aliasCrane.gate)
    local nativeBar=New("StatusBar")
    local min,max,value=Secret(),Secret(),Secret()
    R[nativeBar].min,R[nativeBar].max,R[nativeBar].value=min,max,value
    function Methods:GetMinMaxValues() return R[self].min,R[self].max end
    function Methods:GetValue() return R[self].value end
    Methods.SetFormattedText=Record("SetFormattedText")
    local recordAlpha,recordBoolean=Methods.SetAlpha,Record("SetAlphaFromBoolean")
    Methods.SetAlpha=function(self,v) R[self].alpha=v;recordAlpha(self,v) end
    Methods.SetAlphaFromBoolean=function(self,v,a,b) R[self].alpha=v;recordBoolean(self,v,a,b) end
    local fields={cooldownID=701,totemData=Secret(),Bar=nativeBar,isActive=Secret()}
    local mirrored=Source(fields)
    local slotsBefore=reads
    T.Source(mirrored);T.SourceBar(mirrored,true)
    assert(nativeCrane.active and aliasCrane.active and nativeCrane.mirror==mirrored
        and aliasCrane.mirror==mirrored,"both Chi-Ji choices mirror a native bar with unreadable totem identity")
    assert(rawequal(Args(nativeCrane.frame.part.bar,"SetMinMaxValues")[1],min)
        and rawequal(Args(nativeCrane.frame.part.bar,"SetMinMaxValues")[2],max)
        and rawequal(Args(nativeCrane.frame.part.bar,"SetValue")[1],value),"opaque native range/value reach only C sinks")
    assert(rawequal(Args(nativeCrane.frame.part.dur,"SetFormattedText")[2],value)
        and rawequal(Args(nativeCrane.frame,"SetAlphaFromBoolean")[1],fields.isActive),
        "timer text ignores Blizzard's hidden text; protected activity reaches the alpha sink")
    assert(not nativeCrane.binding.calls.SetEnabled and not R[nativeCrane.gate].duration and reads==slotsBefore,
        "native mirror disables competing clock owners and performs no totem queries")
    -- Native sinks retain payloads without constructing Lua argument tables.
    -- The hot path shares two widget reads across both user-selected rows.
    local rangeSink,valueSink,textSink,alphaSink=Methods.SetMinMaxValues,Methods.SetValue,
        Methods.SetFormattedText,Methods.SetAlphaFromBoolean
    local rangeGetter,valueGetter=Methods.GetMinMaxValues,Methods.GetValue
    local rangeReads,valueReads,sinkCalls=0,0,0
    Methods.GetMinMaxValues=function(self) rangeReads=rangeReads+1;return rangeGetter(self) end
    Methods.GetValue=function(self) valueReads=valueReads+1;return valueGetter(self) end
    Methods.SetMinMaxValues=function(self,a,b) R[self].mirrorMin,R[self].mirrorMax=a,b;sinkCalls=sinkCalls+1 end
    Methods.SetValue=function(self,a) R[self].mirrorValue=a;sinkCalls=sinkCalls+1 end
    Methods.SetFormattedText=function(self,fmt,a) R[self].mirrorText=a;sinkCalls=sinkCalls+1 end
    Methods.SetAlphaFromBoolean=function(self,a) R[self].mirrorAlpha=a;sinkCalls=sinkCalls+1 end
    local beforeFrames,beforeTimers=tally.made,timerCount
    collectgarbage("collect");collectgarbage("stop")
    local beforeKB=collectgarbage("count")
    for i=1,1000 do T.SourceBar(mirrored) end
    local mirrorKB=collectgarbage("count")-beforeKB
    collectgarbage("restart")
    assert(mirrorKB<1 and tally.made==beforeFrames and timerCount==beforeTimers,
        "native bar forwarding allocates no Lua memory, widgets or timers: "..mirrorKB.." KB")
    assert(rangeReads==1000 and valueReads==1000 and sinkCalls==8000 and reads==slotsBefore,
        "native bar forwarding shares its two C reads and uses four sinks per mirrored row")
    Methods.SetMinMaxValues,Methods.SetValue,Methods.SetFormattedText,Methods.SetAlphaFromBoolean=
        rangeSink,valueSink,textSink,alphaSink
    Methods.GetMinMaxValues,Methods.GetValue=rangeGetter,valueGetter
    R[nativeCrane.gate].scripts.OnCooldownDone(nativeCrane.gate)
    assert(nativeCrane.active,"a stale clock completion cannot stop a native mirror")
    NS.Client.requiresQuantityTag=true
    T.SourceBar(mirrored)
    assert(not nativeCrane.active and not aliasCrane.active,"untagged PTR status values must retire the native mirrors")
    R[nativeBar].min,R[nativeBar].max,R[nativeBar].value=0,10,5
    T.SourceBar(mirrored)
    assert(nativeCrane.active and aliasCrane.active,"a readable native clock must resume without re-acquiring the item")
    NS.Client.requiresQuantityTag=nil
    R[nativeBar].min,R[nativeBar].max,R[nativeBar].value=min,max,value
    fields.isActive=false;T.SourceBar(mirrored)
    assert(not nativeCrane.active and not aliasCrane.active,"native inactive edge retires its own mirrors")
    fields.isActive=true;T.SourceBar(mirrored,true)
    fields.cooldownID=703;T.SourceBar(mirrored,true)
    assert(not nativeCrane.active and not aliasCrane.active,"pooled source reassignment retires former mirrors")
    fields.cooldownID=701;T.SourceBar(mirrored,true)
    fields.cooldownID=nil;T.SourceBar(mirrored,true)
    assert(not nativeCrane.active,"pool reset retires the mirror before reuse")
    C.Catalog.records[704]={spell=406220}
    fields.cooldownID=704;T.SourceBar(mirrored,true)
    assert(not nativeCrane.active and not aliasCrane.active,
        "a permanent native aura-alias bar cannot impersonate the actual summon clock")
    C.Catalog.records[705]={spell=325197}
    fields.cooldownID,fields.cooldownInfo=705,{linkedSpellID=406220}
    T.SourceBar(mirrored,true)
    assert(nativeCrane.active and aliasCrane.active,
        "a real Invoke Chi-Ji source remains eligible when its dynamic appearance names the aura alias")
    fields.cooldownInfo=nil
    -- Native dynamic/tooltip identity has precedence over the base talent.
    C.Catalog.records[701]={spell=322118,tooltip=325197}
    blizzard.spell,blizzard.tooltip=322118,325197
    Plan("bar",3,{blizzard,chi,yu});A.Sync("bar")
    fields.cooldownID=701;T.SourceBar(mirrored,true)
    assert(nativeCrane.cast==325197 and nativeCrane.active and aliasCrane.active and not nativeDragon.active,
        "native tooltip override cannot incorrectly route to Yu'lon")
    fields.GetSpellID=function() error("addon code must not invoke native Lua secret branches") end
    fields.cooldownInfo={linkedSpellID=325197}
    C.Catalog.records[701]={spell=322118,linked={325197}}
    T.SourceBar(mirrored,true)
    assert(aliasCrane.active,"public native linked identity selects the current summon")
    fields.cooldownInfo={linkedSpellID=Secret()}
    C.Catalog.records[701]={spell=322118,override=325197}
    blizzard.spell,blizzard.tooltip=325197,nil
    T.SourceBar(mirrored,true)
    assert(aliasCrane.active,"protected native identity uses only copied public catalog metadata")
    -- A settings/route rebuild can happen before Native.Apply may seed again
    -- (notably in combat). Cached callbacks must use the new route generation.
    Plan("bar",3,{spirit,chi,yu});A.Sync("bar")
    T.SourceBar(mirrored)
    assert(not nativeCrane.active and not nativeCrane.frame:IsShown() and aliasCrane.active,
        "a cached native callback cannot resurrect a removed consumer while another remains")
    Plan("bar",3,{yu,chi});A.Sync("bar")
    local recycled=Timer(1)
    assert(recycled==nativeCrane and recycled.cast==322118,"fixture reuses the released frame for Yu'lon")
    T.SourceBar(mirrored)
    assert(not recycled.active and aliasCrane.active,"old Chi-Ji routes cannot paint a pooled Yu'lon row")
    Plan("bar",3,{blizzard,chi,yu});A.Sync("bar")
    nativeCrane,aliasCrane,nativeDragon=Timer(1),Timer(2),Timer(3)
    T.SourceBar(mirrored)
    assert(nativeCrane.active and aliasCrane.active and not nativeDragon.active,
        "a generation change seeds the current native values without waiting for protected viewer writes")
    -- Visibility/settings replay keeps source time; a usable native duration
    -- takes back clock ownership and restores the public alpha.
    C.state.preview=true;T.SetPreview();T.SourceBar(mirrored)
    assert(not aliasCrane.frame:IsShown(),"preview masks native mirrors")
    C.state.preview=false;T.SetPreview()
    assert(aliasCrane.frame:IsShown(),"preview exit retains the active mirror")
    T.Source(source)
    assert(not nativeCrane.mirror and nativeCrane.binding.duration==totems[1].object
        and R[nativeCrane.frame].alpha==1,"a duration object restores the native clock and alpha")
    Methods.SetAlpha=recordAlpha
    T.SourceBar(source,true)
    local catalogReads=0
    local records=C.Catalog.records
    C.Catalog.records=setmetatable({}, {__index=function() catalogReads=catalogReads+1;error("hot catalog lookup") end})
    T.SourceBar(source);T.SourceBar(mirrored)
    C.Catalog.records=records
    assert(catalogReads==0,"hot source callbacks never inspect the catalog, including working clock owners")
    T.SourceBar(mirrored,true)
    R[nativeCrane.gate].scripts.OnCooldownDone(nativeCrane.gate)
    R[aliasCrane.gate].scripts.OnCooldownDone(aliasCrane.gate)
    T.SourceBar(mirrored)
    assert(nativeCrane.mirror==mirrored and aliasCrane.mirror==mirrored,
        "completion from an icon's engine clock wakes the separate native buff-bar fallback")
    fields.totemData=nativeData
    T.Source(mirrored);T.SourceBar(mirrored,true)
    assert(not nativeCrane.mirror and nativeCrane.source==mirrored,"same native item temporarily regains an engine clock")
    fields.totemData=Secret()
    R[nativeCrane.gate].scripts.OnCooldownDone(nativeCrane.gate)
    T.SourceBar(mirrored)
    assert(nativeCrane.active and nativeCrane.mirror==mirrored,
        "an expired engine clock can fall back to a still-active native bar without a new activity edge")
    T.Source(source)
    R[aliasCrane.gate].scripts.OnCooldownDone(aliasCrane.gate)
    -- A catalog/entry refill after removing the talent drops the override.
    C.Catalog.records[701].override=nil
    blizzard.spell,blizzard.override=322118,nil
    blizzard.auraIDs=Set(322118,389422)
    Plan("bar",3,{blizzard,chi,yu});A.Sync("bar")
    assert(nativeCrane.cast==322118 and not nativeCrane.active,
        "returning to Yu'lon retires the former Chi-Ji clock")
    local dragonDuration=Duration(Secret(),Secret())
    totems[2]={have=Secret(),spell=Secret(),object=dragonDuration}
    nativeData.slot=2
    T.Source(source)
    assert(nativeCrane.active and nativeDragon.active and not aliasCrane.active
        and nativeCrane.binding.duration==dragonDuration and nativeDragon.binding.duration==dragonDuration,
        "removing the override routes the native source to Yu'lon only")
    totems[2],nativeData.slot=nil,1
    -- Shaman's totems have the same native clock contract as the summons,
    -- including two picker choices and opaque combat identity/bar values.
    local shaman={2484,5394,8143,16191,51485,98008,108270,108280,157153,192058,
        192077,192222,198838,204331,204336,207399,355580,383013,383017,383019,444995}
    for _,spell in ipairs(shaman) do
        local base=spell==157153 and 5394 or spell
        local picked=Aura("bar","b706","b","player",Set(base,spell),{base=base,spell=spell})
        local custom=Aura("bar","a"..spell,"a","player",Set(spell),{base=spell})
        C.Catalog.records[706]={spell=base,override=spell}
        Plan("bar",3,{picked,custom});A.Sync("bar")
        local a,b=Timer(1),Timer(2)
        assert(picked.timer and custom.timer and a.cast==spell and b.cast==spell and T.NeedsSources(),
            "both Shaman picker choices require the native totem source: "..spell)
        totems[1]={have=true,spell=spell,start=NOW,length=15,object=d}
        T.Totem(nil,nil,1)
        assert(a.active and b.active and a.binding.duration==d and b.binding.duration==d,
            "public Shaman totem slot uses the native duration: "..spell)
        totems[1].have,totems[1].spell=Secret(),Secret()
        local shamanFields={cooldownID=706,totemData=nativeData,Bar=nativeBar,isActive=Secret()}
        local nativeTotem=Source(shamanFields)
        local before=reads
        T.Source(nativeTotem)
        assert(a.source==nativeTotem and b.source==nativeTotem and reads==before,
            "Shaman combat source ignores protected totem identity: "..spell)
        shamanFields.totemData=Secret()
        R[a.gate].scripts.OnCooldownDone(a.gate);R[b.gate].scripts.OnCooldownDone(b.gate)
        T.SourceBar(nativeTotem,true)
        assert(a.mirror==nativeTotem and b.mirror==nativeTotem and reads==before,
            "Shaman combat bar remains timed without readable totem data: "..spell)
        shamanFields.isActive=false;T.SourceBar(nativeTotem)
        assert(not a.active and not b.active,"native removal retires both Shaman choices: "..spell)
    end
    local grounding=Aura("bar","a8178","a","player",Set(8178),{base=8178})
    T.Classify(grounding)
    assert(grounding.timer,"Grounding's aura alias retains the summon clock")
    local ordinary=Aura("bar","a2825","a","player",Set(2825),{base=2825})
    T.Classify(ordinary)
    assert(not ordinary.timer,"ordinary Shaman buffs retain native AuraContainer ownership")
    C.Catalog.records[706]=nil
    C.Catalog.records[701].override=325197
    Plan("bar",3,{spirit,chi,yu});A.Sync("bar")
    crane,dragon=Timer(2),Timer(3)
    C.Catalog=oldCatalog
    ACCESS=true;AURAS_SECRET=false
    totems[1]={have=true,spell=325197,start=NOW,length=12,object=latest}
    NOW=NOW+4
    A.Sync("bar")
    assert(crane.binding.duration==latest and latest.start==NOW-4,"settings sync never restarts a native summon")
    chi.ov.timerDuration=25
    Plan("bar",3,{spirit,chi,yu});A.Sync("bar")
    assert(crane.binding.duration.start==NOW-4 and crane.binding.duration.length==25,"custom summon length retains the native start")
    local clocks=tally.made
    T.Cast(nil,nil,"target",nil,325197)
    assert(crane.binding.duration.start==NOW-4,"other-unit casts cannot start our timer")
    T.Cast(nil,nil,"player",nil,325197)
    assert(crane.binding.duration.start==NOW and crane.binding.duration.length==25,"successful player cast starts the chosen duration")
    assert(tally.made==clocks,"cast edge allocates no widgets")
    T.SetBarMouse("bar",false)
    assert(not crane.frame:IsShown(),"visibility masks the owned timer")
    T.SetBarMouse("bar",true)
    assert(crane.frame:IsShown() and crane.binding.duration.start==NOW,"show edge preserves the clock")
    C.state.preview=true;T.SetPreview()
    assert(not crane.frame:IsShown(),"preview shows its samples instead of live timer rows")
    C.state.preview=false;T.SetPreview()
    assert(crane.frame:IsShown(),"preview exit restores the existing clock")
    view.barFill=C.Const.BAR_FILL.FILL;view.styleGen=view.styleGen+1;A.Sync("bar")
    assert(R[crane.frame.part.bar].direction==0,"filling view uses native elapsed direction")
    chi.ov.timeText=3;Plan("bar",3,{spirit,chi,yu});A.Sync("bar")
    assert(not crane.frame.part.dur:IsShown() and crane.binding.calls.SetEnabled==false,"per-spell countdown hide respected")
    R[crane.gate].scripts.OnCooldownDone(crane.gate)
    assert(not crane.frame:IsShown() and not crane.active and crane.binding.calls.SetEnabled==false,"native completion retires the manual clock")
    totems[1]=nil
    chi.ov.timerDuration=nil
    yu.ov.timerDuration=25;yu.ov.timerSpell=322118
    Plan("bar",3,{spirit,chi,yu});A.Sync("bar")
    local nextRec=C.AuraContainers.live.bar.aura.player
    local binds=R[Acquired(nextRec.frame,nextRec.keys[3])].bind
    assert(not binds.text and not binds.bar,"a timer setting on another entry cannot restore native zero text")
    yu.ov.threshold=3;view.styleGen=view.styleGen+1;A.Sync("bar")
    binds=R[Acquired(C.AuraContainers.live.bar.aura.player.frame,nextRec.keys[3])].bind
    assert(not binds.text,"warning-color changes cannot rebind the native zero countdown")
    T.Cast(nil,nil,"player",nil,322118)
    assert(dragon.frame:IsShown() and dragon.binding.duration.length==25,"Yu'lon trigger spell starts the matching aura entry")
    totems[2]={have=true,spell=389422,start=NOW,length=25,object=Duration(NOW,25)}
    T.Totem(nil,nil,2)
    totems[2]=nil;T.Totem(nil,nil,2)
    assert(not dragon.frame:IsShown(),"totem removal stops the timer")
    -- An unmapped aura can opt in with its distinct trigger spell.
    local custom=Aura("bar","a9991","a","player",Set(9991),{base=9991,ov={timerDuration=7,timerSpell=8881}})
    cooldowns[8881]={isActive=true,isEnabled=true,isOnGCD=true,startTime=Secret(),duration=Secret()}
    Plan("bar",3,{custom});A.Sync("bar")
    local own=Timer(1)
    -- No native CDM item exists (hidden category/viewer); UNIT casts and
    -- timing are protected. Only the documented public cooldown flags start
    -- the configured clock. Shared GCDs/reductions cannot restart it.
    assert(T.hasManual,"manual timers consume cooldown edges independently of native viewer availability")
    T.Cooldown(Secret(),Secret())
    assert(not own.active,"a shared GCD cannot start a configured buff timer")
    cooldowns[8881].isOnGCD=false
    T.Cast(nil,nil,"player",nil,Secret())
    T.Cooldown(Secret(),Secret())
    assert(own.active and own.binding.duration.start==NOW and own.binding.duration.length==7,
        "hidden Blizzard source still starts the manual duration in restricted M+")
    NOW=NOW+2;T.Cooldown(nil,nil)
    assert(own.binding.duration.start==NOW-2,"cooldown reduction or unrelated broadcast cannot restart a running timer")
    local queries=cooldownReads
    T.Cooldown(9991,nil)
    assert(cooldownReads==queries,"unrelated public cooldown payload performs no timer query")
    cooldowns[8881].isActive=false;T.Cooldown(8881,nil)
    cooldowns[8881].isActive=true;T.Cooldown(Secret(),8881)
    assert(own.binding.duration.start==NOW,"cooldown reset and next cast restart the clock")
    cooldowns[8881].isActive=false;T.Cooldown(8881,nil)
    cooldowns[8881].isActive=Secret();T.Cooldown(nil,nil)
    assert(own.binding.duration.start==NOW,"unreadable cooldown flags cannot fabricate a cast")
    cooldowns[8881].isActive=true;T.Cooldown(8881,nil)
    local nativeQueries, luaTimers, ownFrames=cooldownReads,timerCount,tally.made
    local payload=Secret()
    local manualHot=collectgarbage("count")
    local instructions=0
    collectgarbage("stop")
    debug.sethook(function() instructions=instructions+1 end,"",1)
    for i=1,1000 do T.Cooldown(payload,nil) end
    debug.sethook()
    local manualDelta=collectgarbage("count")-manualHot
    collectgarbage("restart")
    assert(cooldownReads-nativeQueries==1000,"one native query per configured cast per secret broadcast")
    assert(instructions<200000,"bounded manual event VM budget: "..instructions)
    assert(manualDelta<1,"manual routing's own Lua work allocated "..manualDelta.." KB")
    assert(timerCount==luaTimers and tally.made==ownFrames,"manual cooldown events add no Lua timers or frames")
    -- GetSpellCooldown returns a native result table in the client; the
    -- above allocation bound covers our Lua work with reused fixture data.
    -- Accept that one required native query per selected trigger to replace
    -- the previously skipped restricted cast, without polling or aura scans.
    -- A cooldown on hold starts once the spell's buff is used up. It counts from the cast on: neither a shared GCD
    -- during the hold nor the end of the hold is another cast.
    local held=cooldowns[8881]
    held.isActive=false;T.Cooldown(8881,nil)
    NOW=NOW+3;held.isEnabled=false;T.Cast(nil,nil,"player",nil,8881);T.Cooldown(8881,nil)
    NOW=NOW+4
    held.isOnGCD=true;T.Cooldown(nil,nil)
    held.isOnGCD=false;T.Cooldown(nil,nil)
    held.isEnabled,held.isActive=true,true;T.Cooldown(8881,nil)
    assert(own.binding.duration.start==NOW-4,"the end of a hold restarted the configured timer")
    held.isActive=false;T.Cooldown(8881,nil)
    held.isEnabled=false;T.Cast(nil,nil,"player",nil,Secret());T.Cooldown(8881,nil)
    assert(own.binding.duration.start==NOW,"an unreadable cast that puts its cooldown on hold did not start the timer")
    -- The menu can plan the bar while the cooldown is on hold.
    Plan("bar",3,{});A.Sync("bar")
    held.isEnabled,held.isActive=false,false
    Plan("bar",3,{custom});A.Sync("bar")
    held.isEnabled,held.isActive=true,true;T.Cooldown(8881,nil)
    assert(not own.active,"a hold that ends after the bar was planned started the timer")
    held.isActive=false;T.Cooldown(8881,nil)
    held.isActive=true;T.Cooldown(8881,nil)
    assert(own.active and own.binding.duration.start==NOW,"the next cast did not start the timer")
    R[own.gate].scripts.OnCooldownDone(own.gate)
    T.Cast(nil,nil,"player",nil,9991)
    assert(not own.frame:IsShown(),"aura ID does not replace an explicit cast ID")
    T.Cast(nil,nil,"player",nil,8881)
    assert(own.frame:IsShown() and own.binding.duration.length==7,"arbitrary custom aura timer")
    local before=tally.made
    for i=1,50 do A.Release("bar");A.Sync("bar") end
    assert(tally.made==before,"disable/re-enable reuses the same timer cell widgets")
    T.Cast(nil,nil,"player",nil,8881)
    local hotMemory=collectgarbage("count")
    collectgarbage("stop")
    for i=1,1000 do T.Cast(nil,nil,"player",nil,8881) end
    local delta=collectgarbage("count")-hotMemory
    collectgarbage("restart")
    assert(delta<1,"manual cast routing allocated "..delta.." KB")
    custom.ov.timerDuration=nil;Plan("bar",3,{custom});A.Sync("bar")
    local plain=C.AuraContainers.live.bar.aura.player
    local restored=R[Acquired(plain.frame,plain.keys[1])].bind
    assert(restored.bar and restored.text and not T.Wanted(),"clearing the option restores ordinary native duration tracking")
    local noReads=reads
    A.Sync("bar")
    assert(reads==noReads,"ordinary aura bars make no totem API reads")
    assert(not C.AuraButtons.TextOpts(C.state.threshold).binding.font,"owned timers never mutate a cached text-binding template")
    local other=Aura("bar","a9992","a","player",Set(9992),{base=9992,ov={timerDuration=6,timerSpell=8882}})
    custom.ov.timerDuration=7
    Plan("bar",3,{custom,other});A.Sync("bar")
    T.Cast(nil,nil,"player",nil,8881);T.Cast(nil,nil,"player",nil,8882)
    local started1,started2=Timer(1).duration.start,Timer(2).duration.start
    assert(Timer(1).active and Timer(2).active,"both custom timers run before reordering")
    local create, allocations = C_DurationUtil.CreateDuration, 0
    C_DurationUtil.CreateDuration = function(...) allocations = allocations + 1 return create(...) end
    Plan("bar",3,{other,custom});A.Sync("bar")
    C_DurationUtil.CreateDuration = create
    assert(allocations == 0, "reorder allocated replacement manual durations")
    assert(Timer(1).active and Timer(2).active and Timer(1).duration.length==6 and Timer(2).duration.length==7
        and Timer(1).duration.start==started2 and Timer(2).duration.start==started1,
        "reordering running custom timers must preserve their active countdowns")
    T.Cast(nil,nil,"player",nil,8881);T.Cast(nil,nil,"player",nil,8882)
    assert(Timer(1).active and Timer(2).active,"reordering two timer cells preserves both spell routes")
    C_Spell.GetSpellCooldown=oldCooldown
    custom.ov.timerDuration=nil
    Plan("bar",3,{other,custom});A.Sync("bar")
    local transferred=C.AuraContainers.live.bar.aura.player
    local first=R[Acquired(transferred.frame,transferred.keys[1])].bind
    local second=R[Acquired(transferred.frame,transferred.keys[2])].bind
    assert(not first.bar and not first.text and second.bar and second.text,"moving the duration option restores only the correct native clock")
    A.ReleaseAll()

    NS.Client.restrictsCooldownViewerItems=true
    view.keepSlots=true
    local restrictedChi=Aura("bar","a406220","a","player",Set(406220),{base=406220,ov={}})
    local restrictedYu=Aura("bar","a389422","a","player",Set(389422),{base=389422,ov={}})
    local healing=Aura("bar","a5394","a","player",Set(5394),{base=5394,ov={}})
    local summons={restrictedChi,restrictedYu,healing}
    assert(not Plan("bar",3,summons).hasTimers,"12.2 disables automatic summon clocks")
    A.Sync("bar")
    local restricted=C.AuraContainers.live.bar.aura.player
    for i=1,3 do
        local nativeClock=R[Acquired(restricted.frame,restricted.keys[i])].bind
        assert(nativeClock.bar and nativeClock.text,"12.2 keeps ordinary aura bars and their native clocks")
    end

    restrictedChi.ov.timerDuration=12
    local slotReads=reads
    Plan("bar",3,summons);A.Sync("bar")
    assert(T.Wanted() and T.hasManual and not T.NeedsSources(),"12.2 keeps explicit timers without native CDM sources")
    assert(reads==slotReads,"12.2 does not look up totem identities for a manual timer")
    T.Cast(nil,nil,"player",nil,325197)
    local manual=Timer(1)
    assert(manual.frame:IsShown() and manual.binding.duration.length==12,"12.2 keeps the saved manual duration and cast alias")

    A.ReleaseAll()
    NS.Client.restrictsCooldownViewerItems=nil
end)() end
do (function()
    -- Bridge the real entry resolver into native containers: a harmful cast
    -- may provide a helpful player buff (Envenom, saved viewer ID 105493).
    local previousForever=NS.Client.isForever
    NS.Client.isForever=false
    local oldHarmful=C_Spell.IsSpellHarmful
    C_Spell.IsSpellHarmful=function(id) return id==32645 or id==385627 end
    local catalog={records={
        [105493]={id=105493,spell=32645,override=32645,family=2,linked={},known=true,selfAura=false,hasAura=false},
        [105403]={id=105403,spell=385627,override=385627,family=2,linked={},known=true,hasAura=true},
    },Num=function(v) return v end,
        RecordTexture=function(rec) return rec.spell end,
        RecordName=function(rec) return rec.spell==32645 and "Envenom" or "Kingsbane" end}
    local private={NS=NS,Suite=S,CDM={Const=C.Const,EMPTY=C.EMPTY,wipe=wipe,Catalog=catalog,Presets={CONSUMABLES={}}}}
    assert(loadfile(root.."/MSUF_Suite_CooldownManager/EntryFill.lua"))("MSUF_Suite_CooldownManager",private)
    local envenom,kingsbane={key="b105493",ov={}},{key="b105403",ov={}}
    assert(private.CDM.EntryFill.Fill(envenom,envenom.key))
    assert(private.CDM.EntryFill.Fill(kingsbane,kingsbane.key))
    local function KeyFor(rec,entry)
        for k,e in pairs(rec.entry) do if e==entry and rec.on[k] then return rec.keys[k] end end
        error("entry has no active native binding")
    end
    COMBAT,ACCESS,AURAS_SECRET,FRIENDLY=false,true,false,false
    C.state.preview=false
    for _,version in ipairs({true,false}) do
        V125=version
        for _,kind in ipairs({2,3}) do
            local slot=kind==2 and "buf" or "bar"
            for _,fixed in ipairs({false,true}) do
                A.ReleaseAll()
                C.views[slot]=View(slot,kind)
                C.views[slot].keepSlots=fixed
                C.views[slot].cdText,C.views[slot].barTime=true,true
                C.views[slot].barStacks=false
                envenom.slot,kingsbane.slot=slot,slot
                Plan(slot,kind,{envenom,kingsbane})
                A.Sync(slot)
                local player=assert(Live(slot,"player"),"Envenom must bind a native player container")
                local target=assert(Live(slot,"target"),"Kingsbane must bind a native target container")
                local playerRec=C.AuraContainers.live[slot].aura.player
                local targetRec=C.AuraContainers.live[slot].aura.target
                local ps,ts=R[player],R[target]
                local pk,tk=KeyFor(playerRec,envenom),KeyFor(targetRec,kingsbane)
                local pg=(ps.groups[pk] or ps.slots[pk])
                local tg=(ts.groups[tk] or ts.slots[tk])
                assert(pg.filter=="HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY" and pg.cand.includeSpellIDs[32645],"Envenom matches its own buff")
                assert(tg.filter=="HARMFUL|PLAYER" and tg.cand.includeSpellIDs[385627],"Kingsbane keeps its DoT binding")
                local bind=R[Acquired(player,pk)].bind
                assert(bind.text and (kind==2 and bind.cooldown or kind==3 and bind.bar),
                    "native Envenom owns duration text and the icon swipe or bar fill")
                FRIENDLY=true
                A.TargetChanged()
                assert(R[player].enabled and not R[target].enabled,"friendly targets cannot disable the player buff")
                FRIENDLY=false
                A.TargetChanged()
                local made,timers=tally.made,timerCount
                COMBAT,ACCESS,AURAS_SECRET=true,false,true
                A.Sync(slot)
                assert(Live(slot,"player")==player and tally.made==made and timerCount==timers,
                    "unchanged restricted combat keeps the native binding without new widgets or timers")
                COMBAT,ACCESS,AURAS_SECRET=false,true,false
            end
        end
    end
    A.ReleaseAll()
    C_Spell.IsSpellHarmful=oldHarmful
    NS.Client.isForever=previousForever
end)() end
do (function()
    -- A selected replacement reaches the real AuraContainer slot on the
    -- original cooldown icon, with native duration/icon bindings intact.
    local catalog = { records = {
        [412001] = { id=412001, spell=412002, family=1, linked={412003},
            known=true, selfAura=true, hasAura=true },
    }, Num=function(v) return v end, RecordTexture=function(r) return r.spell end,
        RecordName=function() return "Cooldown" end, SpellName=function() return "Buff" end }
    local private={NS=NS,Suite=S,CDM={Const=C.Const,EMPTY=C.EMPTY,wipe=wipe,
        Catalog=catalog,Presets={CONSUMABLES={}}}}
    assert(loadfile(root.."/MSUF_Suite_CooldownManager/EntryFill.lua"))("MSUF_Suite_CooldownManager",private)
    local fill, entry = private.CDM.EntryFill, {key="b412001",ov={showAura=true}}
    local function Slot(rec)
        for k,e in pairs(rec.entry) do
            if e==entry and rec.on[k] then return rec.keys[k] end
        end
        error("no active replacement slot")
    end
    local oldRange,oldHarmful=C_Spell.SpellHasRange,C_Spell.IsSpellHarmful
    C_Spell.SpellHasRange=function() return false end
    C_Spell.IsSpellHarmful=function() return false end
    COMBAT,ACCESS,AURAS_SECRET,FRIENDLY=false,true,false,false
    C.state.preview=false
    for _,version in ipairs({true,false}) do
        A.ReleaseAll()
        V125=version
        C.views.ess=View("ess",1)
        assert(fill.Fill(entry,entry.key))
        entry.icon,entry.slot=Icon(),"ess"
        for _,id in ipairs({412004,412005}) do
            fill.ApplyReplacement(entry,{replaceAura=id})
            Plan("ess",1,{entry});A.Sync("ess")
            local native=assert(Live("ess","player",true),"replacement has no native overlay")
            local data=R[native]
            local key=Slot(C.AuraContainers.live.ess.over.player)
            local slot=assert(data.slots[key])
            assert(slot.cand.includeSpellIDs[id] and Count(slot.cand.includeSpellIDs)==1,
                "replacement did not replace the native candidate set")
            local button=R[Acquired(native,key)]
            assert(button.allPoints==entry.icon and button.bind.icon and button.bind.text and button.bind.cooldown,
                "replacement lost native icon, swipe, text or original anchor")
            -- The native client controls visibility on aura loss; it keeps
            -- the parent cooldown icon independent of the aura slot.
            local buttonObject=Acquired(native,key)
            R[buttonObject].shown=false
            assert(not R[buttonObject].shown and entry.icon:IsShown(),
                "aura loss hid the underlying cooldown icon")
            R[buttonObject].shown=true
        end
        local icon=entry.icon
        assert(fill.Fill(entry,entry.key))
        entry.icon,entry.slot=icon,"ess"
        Plan("ess",1,{entry});A.Sync("ess")
        local key=Slot(C.AuraContainers.live.ess.over.player)
        local restored=R[Live("ess","player",true)].slots[key].cand.includeSpellIDs
        assert(restored[412003] and not restored[412004] and not restored[412005],
            "clearing the replacement did not restore Blizzard's linked buff")
    end
    A.ReleaseAll()
    C_Spell.SpellHasRange,C_Spell.IsSpellHarmful=oldRange,oldHarmful
end)() end
-- After the contract's timer setup: the cases with live timer rows.
-- A bar's sample row in the preview hides a skinned stand-in's skin without
-- forgetting it: closing the preview in combat shows the stand-in's skin
-- again and asks MSUF nothing.
do
    local HB=NS.HostBridge
    local paint,calls,clips=HB.PaintIconSkin,0,{}
    HB.PaintIconSkin=function(owner,look,w,h,anchor,clip) calls=calls+1 clips[owner]=clip==true return look~=nil end
    C.AuraButtons.StandIns(true)
    C.views.c4=View("c4",3)
    local v=C.views.c4
    v.keepSlots,v.showMissing,v.skin=true,true,{signature="K:SHADOW1"}
    -- The second entry has a timer: its live row (AuraTimers) over its held
    -- stand-in clips its skin to its icon, as a slot does.
    local timed=Aura("c4","b96","b","player",Set(9601),{ov={timerDuration=7}})
    Plan("c4",3,{Aura("c4","b95","b","player",Set(9501)),timed})
    A.Sync("c4")
    assert(calls>0,"the bar's stand-in draws its skin")
    local timerCell,rowClip=L.Cell("c4",2),nil
    for owner,clip in pairs(clips) do
        if R[owner] and R[owner].parent==timerCell and owner.rec then rowClip=clip end
    end
    assert(rowClip==true,"a live timer row over its held stand-in must clip its skin")
    A.SetPreview(true)
    -- A settings change in the preview (a cold pass): the hidden stand-ins
    -- take the new size there, not when the preview closes.
    v.barHeight=(v.barHeight or 20)+4;v.styleGen=v.styleGen+1
    A.Sync("c4")
    local asked=calls
    COMBAT=true
    A.SetPreview(false)
    COMBAT=false
    assert(calls==asked,"closing the preview in combat must show a bar stand-in's skin again without MSUF")
    -- A missing buff's row shows the bar's border texture over its background, and no outline without one, as before.
    local painter,cell=HB.Painter,L.Cell("c4",1)
    assert(not painter.On(cell),"a missing buff's row without a texture must stay without an outline")
    v.skin,v.border,v.borderArt=nil,4,NS.ShapeArt.BorderLook("LSM:Frame",4,nil);v.styleGen=v.styleGen+1
    A.Sync("c4")
    assert(painter.On(cell)=="0 0 0 0.5","a missing buff's row must show the bar's border texture")
    for _,pieces in ipairs(painter.made) do
        if pieces.owner==cell then assert(R[pieces[1]].parent==cell and pieces.sublevel>1,"the border must sit above the row's background") end
    end
    v.borderArt=nil;v.styleGen,v.relook=v.styleGen+1,(v.relook or 0)+1 -- as Settings.lua counts a changed texture
    A.Sync("c4")
    assert(not painter.On(cell),"Solid must take the texture off a missing buff's row")
    v.on=false
    A.Sync("c4")
    C.views.c4,C.plans.c4=nil,nil
    C.AuraButtons.StandIns(false)
    HB.PaintIconSkin=paint
end
-- The second documented limit (owner, 2026-10-18), pinned as it is: two live
-- surfaces over one cell without a held stand-in each draw their whole skin
-- (only translucent layers darken where both show), never a missing outer
-- skin: a timer row over its own aura's slot, and a both entry's player and
-- target slots.
do
    local HB=NS.HostBridge
    local paint,clips=HB.PaintIconSkin,{}
    HB.PaintIconSkin=function(owner,look,w,h,anchor,clip) clips[owner]=clip==true return look~=nil end
    C.AuraButtons.StandIns(true)
    C.views.c5=View("c5",3)
    local v=C.views.c5
    v.keepSlots,v.showMissing,v.skin=true,false,{signature="K:SHADOW1"}
    Plan("c5",3,{Aura("c5","b97","b","player",Set(9701),{ov={timerDuration=7}})})
    A.Sync("c5")
    local cell,rowClip=L.Cell("c5",1),nil
    for owner,clip in pairs(clips) do
        if R[owner] and R[owner].parent==cell and owner.rec then rowClip=clip end
    end
    local slot=Acquired(Live("c5","player"),"s1")
    assert(rowClip==false and clips[slot]==false,
        "documented limit: a timer row and its own aura's slot each draw their whole skin")
    C.views.c6=View("c6",2)
    local w=C.views.c6
    w.keepSlots,w.showMissing,w.skin=true,false,{signature="K:SHADOW1"}
    Plan("c6",2,{Aura("c6","b98","b","both",Set(9801),{selfAura=true})})
    A.Sync("c6")
    local ps,ts=Acquired(Live("c6","player"),"s1"),Acquired(Live("c6","target"),"s1")
    assert(clips[ps]==false and clips[ts]==false,
        "documented limit: a both entry's player and target slots each draw their whole skin")
    v.on,w.on=false,false
    A.Sync("c5")
    A.Sync("c6")
    C.views.c5,C.plans.c5,C.views.c6,C.plans.c6=nil,nil,nil,nil
    C.AuraButtons.StandIns(false)
    HB.PaintIconSkin=paint
end
-- Multi-DoT uses the real fixed-slot container and sealed-button harness
-- above. A pull can change public membership, never inspect an aura button.
;(function()
    local nameplates, byUnit, fighting, dead = {}, {}, {}, {}
    local kind, watch, context = "party", false, false
    local prev, fresh = {}, {}
    local function Mock(k, fn)
        prev[k], fresh[k] = rawget(_G, k), true
        rawset(_G, k, fn)
    end
    Mock("IsInInstance", function() return kind ~= "none", kind end)
    Mock("UnitAffectingCombat", function(unit) return unit == "player" and COMBAT or fighting[unit] or false end)
    Mock("UnitCanAttack", function(_,unit) return byUnit[unit] ~= nil end)
    Mock("UnitIsDeadOrGhost", function(unit) return dead[unit] or false end)
    Mock("C_NamePlate", {
        GetNamePlates = function() return nameplates end,
        GetNamePlateForUnit = function(unit) return byUnit[unit] end,
    })
    local lookup, texture, priorAlias = S.NameplateUnit, C_Spell.GetSpellTexture, NS.HostBridge.ForeverAuraAliases
    S.NameplateUnit = {}
    C_Spell.GetSpellTexture = function(id) return id + 100 end
    NS.HostBridge.ForeverAuraAliases = function(id) if id == 703 then return { 8631 } end end
    local saved = {NOW,COMBAT,ACCESS,AURAS_SECRET,V125,C.state.inCombat,C.state.specID}
    COMBAT, ACCESS, AURAS_SECRET, V125, C.state.inCombat, C.state.specID = false,true,false,true,false,259
    local before = #containers
    local wakes, oldWake = {}, C.Wake
    C.Wake = function(key, delay) wakes[key] = NOW + delay end
    local function Step(dt)
        NOW = NOW + (dt or .016)
        local due = {}
        for k,t in pairs(wakes) do
            if t <= NOW then due[#due+1] = k end
        end
        for _,k in ipairs(due) do wakes[k] = nil C.wakeFns[k]() end
    end
    local function Frames(n) for _ = 1,n do Step() end end
    local function Count()
        local n = 0
        for i = before+1,#containers do
            if R[containers[i]].enabled then n = n+1 end
        end
        return n
    end
    local anchorReads = 0
    local function Plate(i)
        local unit = "nameplate"..i
        local bars = { healthBar = UIParent }
        local plate = { unitToken = unit, UnitFrame = setmetatable({}, { __index = function(_,key)
            if key=="HealthBarsContainer" then anchorReads=anchorReads+1 return bars end
        end }) }
        nameplates[i],byUnit[unit],fighting[unit],S.NameplateUnit[unit] = plate,plate,true,true
        return unit
    end
    C.Events.MultiDotWatch = function(on) watch = on end
    C.Events.MultiDotContext = function(on) context = on end
    local priorChoices, dotFields = C.Choices, {}
    C.Choices = function() return dotFields end
    LoadRuntime("MultiDotDisplay.lua")
    LoadRuntime("MultiDot.lua")
    local T,V = C.MultiDot,C.MultiDotDisplay
    local labels, bind = {}, V.Bind
    V.Bind = function(i,unit,id,bar)
        labels[i] = id
        return bind(i,unit,id,bar)
    end
    local config = { multiDotEnabled=false, multiDotSpells="", multiDotStyle=1, multiDotLimit=5, multiDotLabels=1,
        multiDotThreshold=2, multiDotPlates=1, multiDotSize=32, multiDotPandemic=true, multiDotWarning=3, multiDotLabelGlow=true,
        multiDotWorld=true, multiDotRaid=false, multiDotDungeon=true, multiDotX=0, multiDotY=-110 }
    local pair = CDM.SetMultiDotIDs("",259," 703, 1943 ")
    pair = CDM.SetMultiDotIDs(pair,50259,"8631")
    local a,b = CDM.MultiDotIDs(pair,259)
    assert(a==703 and b==1943 and CDM.MultiDotIDs(pair,50259)==8631,"per-spec spell order")
    assert(not CDM.MultiDotIDs(CDM.SetMultiDotIDs(pair,259,""),259),"explicit empty selection")
    assert(not CDM.SetMultiDotIDs(pair,259,"703,703") and not CDM.SetMultiDotIDs(pair,259,"703, nope"),"invalid IDs")
    assert(not CDM.MultiDotIDs("259=703,",259) and not CDM.MultiDotIDs("259=703,703",259),"malformed imported pair")
    if NS.Client.isForever then assert(not CDM.SetMultiDotIDs(pair,259,"703,8631"),"two ranks are one DoT") end
    local editable = assert(CDM.SetMultiDotIDs(pair,258,"589,34914,335467,15407"))
    assert(table.concat({CDM.MultiDotIDs(editable,258)},",")=="589,34914,335467,15407")
    assert(not CDM.SetMultiDotIDs(pair,258,"1,2,3,4,5,6,7") and not CDM.SetMultiDotIDs(pair,258,"1,2,3,1"))
    assert(CDM.SetMultiDotIDs(editable,258,nil)==pair)
    if not NS.Client.isForever then assert(select(3,CDM.MultiDotIDs("",258))==335467) end
    T.Refresh(config)
    config.multiDotEnabled,kind=true,"raid"
    T.Refresh(config)
    assert(not watch and not context and #containers==before and not next(wakes),"cold/raid must stay dormant")
    kind,AURAS_SECRET="party",Secret()
    T.Refresh(config)
    assert(T.pending and context and not watch and #containers==before,"wait for public aura configuration")
    -- A reload in a key may start with secret auras even out of combat.
    AURAS_SECRET,ACCESS=true,false
    T.RestrictionEnded()
    T.RestrictionEnded()
    Step()
    assert(#containers==before+2,"coalesce restriction end, one column per frame")
    local priorEdit=S.editMode
    S.editMode=true
    Frames(5)
    assert(#containers==before+10 and Count()==0 and context and not watch and not T.pending,"bounded warm pool")
    assert(V.Frame():IsShown(),"enter edit while preparing")
    config.multiDotStyle=2
    T.Refresh(config)
    assert(T.deferred and not T.pending and V.Frame():IsShown(),"keep the prepared view while a restyle is restricted")
    config.multiDotStyle=1
    config.multiDotX,config.multiDotThreshold=7,4
    T.Refresh(config)
    assert(not T.pending and V.Frame():IsShown(),"movement and threshold changes preserve the preview")
    config.multiDotThreshold=2
    T.Refresh(config)
    local one,warning = R[containers[before+1]],R[containers[before+2]]
    local slot=one.slots.dot1
    assert(slot.filter=="HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY" and slot.cand.includeSpellIDs[703] and not slot.cand.includeSpellIDs[1943])
    if NS.Client.isForever then assert(slot.cand.includeSpellIDs[8631],"Forever rank alias missing") end
    assert(one.slots.dot2.cand.includeSpellIDs[1943] and not next(one.groups) and one.adds==2)
    assert(warning.slots.dot1.sort==AuraContainerSortMethod.ExpirationOnly and warning.adds==1)
    assert(warning.slots.dot1.cand.includeSpellIDs[703] and warning.slots.dot1.cand.includeSpellIDs[1943])
    assert(R[warning.slots.dot1.buttons[1]].bind.panAnims==1, "the native earliest DoT must pulse its own nameplate label")
    local made=tally.made
    local boss=Plate(1)
    C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=true,true,false,true
    S.editMode=false
    T.HideEdit()
    assert(not V.Frame():IsShown(),"combat hides preview without touching sealed buttons")
    T.Combat()
    Frames(8)
    assert(watch and Count()==0 and one.unitSets==0 and anchorReads==0,"a single boss never activates the aura pool")
    -- Unbound plates can come and go repeatedly while a boss is present.
    -- The retry and the original check must both finish before reuse.
    do
        local unit = Plate(2)
        fighting[unit] = false
        -- Drain immediate work without Step's freshly allocated due list.
        local function Drain()
            for _ = 1, 8 do
                local due
                for k, at in pairs(wakes) do
                    if at <= NOW then due = k break end
                end
                if not due then return end
                wakes[due] = nil
                C.wakeFns[due]()
            end
            error("Multi-DoT immediate queue did not settle")
        end
        local function Visit()
            T.Event(nil,"NAME_PLATE_UNIT_ADDED",unit)
            Drain()
            NOW = NOW + .12
            Drain()
            T.Event(nil,"NAME_PLATE_UNIT_REMOVED",unit)
            Drain()
        end
        for _ = 1, 12 do Visit() end
        collectgarbage("collect")
        collectgarbage("stop")
        local base = collectgarbage("count")
        for _ = 1, 128 do Visit() end
        local growth = collectgarbage("count") - base
        collectgarbage("restart")
        assert(growth < 2, "Multi-DoT allocated records for settled plate churn: "..growth.." KiB")
        -- Multi-plate burst churn reuses pooled records and skips attackable/death
        -- queries on idle dungeon/raid plates before combat checks pass.
        local burst, attackCalls, deadCalls = {}, 0, 0
        local origAttack, origDead = UnitCanAttack, UnitIsDeadOrGhost
        rawset(_G, "UnitCanAttack", function(...) attackCalls = attackCalls + 1 return origAttack(...) end)
        rawset(_G, "UnitIsDeadOrGhost", function(...) deadCalls = deadCalls + 1 return origDead(...) end)
        for i = 3, 8 do
            local token = Plate(i)
            fighting[token] = false
            burst[#burst + 1] = token
        end
        local function BurstVisit()
            for j = 1, #burst do T.Event(nil, "NAME_PLATE_UNIT_ADDED", burst[j]) end
            Drain()
            for j = 1, #burst do T.Event(nil, "NAME_PLATE_UNIT_REMOVED", burst[j]) end
            Drain()
        end
        BurstVisit()
        assert(attackCalls == 0 and deadCalls == 0,
            "idle dungeon plates queried attackable/death before combat check")
        rawset(_G, "UnitCanAttack", origAttack)
        rawset(_G, "UnitIsDeadOrGhost", origDead)
        for _ = 1, 4 do BurstVisit() end
        collectgarbage("collect")
        collectgarbage("stop")
        local burstBase = collectgarbage("count")
        for _ = 1, 32 do BurstVisit() end
        local burstGrowth = collectgarbage("count") - burstBase
        collectgarbage("restart")
        assert(burstGrowth < 2, "Multi-DoT allocated records on multi-plate churn: "..burstGrowth.." KiB")
        -- Removal can also precede the queued check or the delayed retry.
        T.Event(nil,"NAME_PLATE_UNIT_ADDED",unit)
        T.Event(nil,"NAME_PLATE_UNIT_REMOVED",unit)
        Visit()
        T.Event(nil,"NAME_PLATE_UNIT_ADDED",unit)
        Drain()
        T.Event(nil,"NAME_PLATE_UNIT_REMOVED",unit)
        Visit()
        assert(Count()==0 and one.unitSets==0 and anchorReads==0, "an old lifetime bound the idle plate")
    end
    T.Event(nil,"NAME_PLATE_UNIT_ADDED",Secret())
    for i=2,20 do T.Event(nil,"NAME_PLATE_UNIT_ADDED",Plate(i)) end
    for i=1,5 do Step() assert(Count()==i*2,"bind budget per frame") end
    assert(one.unit==boss and warning.unit==boss and labels[1]==1 and labels[5]==5,"include the original boss")
    do
        local known = {}
        for i=1,5 do
            local sensor = R[containers[before+2*i]]
            local binding = R[sensor.slots.dot1.buttons[1]].bind
            local frame = R[binding.panLoop].parent
            local tag = R[frame].allPoints
            assert(tag and not known[tag] and R[frame].parent==binding.panRegion, "one private glow per public label")
            assert(R[tag].shown and R[tag].points[1][2]==UIParent and sensor.unit=="nameplate"..i)
            assert(not R[binding.panLoop].playing, "Lua must not start a pandemic loop on a live plate")
            known[tag]=true
        end
    end
    assert(anchorReads==5,"only bound enemies need health-bar lookups")
    T.Event(nil,"NAME_PLATE_UNIT_REMOVED",boss)
    T.Event(nil,"NAME_PLATE_UNIT_ADDED",Plate(1))
    assert(Count()==8,"detach both old views immediately")
    Step()
    assert(one.unit=="nameplate6" and labels[1]==6 and labels[2]==2 and labels[5]==5,"oldest waiter, stable survivors")
    dead.nameplate3=true
    T.Event(nil,"UNIT_FLAGS","nameplate3")
    Step()
    assert(labels[3]==7 and Count()==10,"death without removal")
    C.state.inCombat, COMBAT=false,false
    T.Combat()
    Step(.2) Step()
    C.state.inCombat, COMBAT=true,true
    T.Combat()
    Frames(10)
    assert(labels[1]==6 and labels[2]==2 and Count()==10 and made==tally.made,"Vanish and steady pull")
    for i=1,20 do T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate"..i) end
    assert(Count()==0 and not V.Frame():IsShown(),"clear at zero")
    wipe(nameplates) wipe(byUnit) wipe(dead)
    C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=false,false,true,false
    T.Combat()
    Step(.2) Step() Step(5.1)
    assert(not watch,"idle reset releases membership listeners")
    do
        local binding=R[warning.slots.dot1.buttons[1]].bind
        local loop, icon=binding.panLoop,binding.icon
        config.multiDotLabelGlow=false
        T.Refresh(config)
        Frames(6)
        assert(binding.panAnims==0 and not R[R[loop].parent].shown and binding.text, "turn off only the label glow")
        config.multiDotLabelGlow,config.multiDotPlates,config.multiDotPandemic=true,2,false
        T.Refresh(config)
        Frames(6)
        assert(binding.panAnims==1 and binding.panLoop==loop and binding.pandemic==1 and not binding.text,
            "label-only mode reuses the native window even without the icon highlight")
        assert(not binding.icon and not R[icon].shown and #containers==before+10, "no timer updates or extra sensor")
        for i=1,2 do Plate(i) end
        C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=true,true,false,true
        T.Combat()
        Frames(5)
        assert(Count()==4 and warning.enabled and warning.unit==one.unit,"label-only glow follows the matching enemy")
        for i=1,2 do T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate"..i) end
        assert(Count()==0 and not R[R[R[loop].parent].allPoints].shown, "despawn immediately releases the glowing tag")
        wipe(nameplates) wipe(byUnit)
        C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=false,false,true,false
        T.Combat()
        Step(.2) Step() Step(5.1)
        config.multiDotPlates,config.multiDotPandemic=1,true
    end
    config.multiDotLow,config.multiDotStyle,config.multiDotLabels=true,2,2
    T.Refresh(config)
    Frames(4)
    for i=1,4 do Plate(i) end
    C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=true,true,false,true
    T.Combat()
    Frames(9)
    assert(Count()==3 and labels[1]==1 and #containers==before+10,"low mode reuses pool and resets after empty")
    assert(R[slot.buttons[1]].bind.bar,"bars use native duration binding")
    config.multiDotThreshold=5
    T.Refresh(config)
    Step()
    assert(Count()==3 and not T.pending,"short dips do not flash")
    Step(.36)
    assert(Count()==0 and not V.Frame():IsShown(),"threshold is independent of the display cap")
    local fifth=Plate(5)
    fighting[fifth]=Secret()
    T.Event(nil,"UNIT_FLAGS",fifth)
    Step()
    assert(Count()==0,"never count secret combat flags")
    fighting[fifth]=true
    T.Event(nil,"UNIT_THREAT_LIST_UPDATE",fifth)
    Frames(2)
    assert(Count()==3 and labels[1]==1,"late threat recovers a plate missed by the snapshot")
    T.Event(nil,"NAME_PLATE_UNIT_ADDED","nameplate1")
    assert(Count()==2,"detach old identity immediately even if the frame is recycled")
    Step()
    assert(labels[1]==4 and labels[2]==2 and labels[3]==3,"replacement plate cannot inherit a displayed ID")
    T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate4")
    T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate5")
    T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate1")
    T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate2")
    T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate3")
    Step()
    assert(Count()==0,"no active remaining column")
    kind="raid"
    T.Refresh(config)
    assert(not context and not watch and Count()==0 and not V.Frame():IsShown(),"raid cutoff in combat")
    kind,COMBAT,ACCESS,AURAS_SECRET,C.state.inCombat="party",false,false,false,false
    T.Refresh(config)
    assert(T.pending and #containers==before+10,"sealed pooled buttons wait for a quiet retry")
    ACCESS=true
    Step(.51) Frames(3)
    assert(not T.pending and #containers==before+10,"reopened pool reused after debounce")
    T.Release()
    -- Outdoor training targets can be attackable and alive without ever
    -- setting their own combat flag. The player still enters combat.
    wipe(nameplates) wipe(byUnit) wipe(dead)
    kind, config.multiDotThreshold, config.multiDotStyle = "none", 2, 3
    local controlled = {}
    Mock("UnitPlayerControlled",function(unit) return controlled[unit] or false end)
    for i=1,2 do fighting[Plate(i)] = false end
    byUnit.target=byUnit.nameplate1
    T.Refresh(config)
    Frames(5)
    C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=true,true,false,true
    T.Combat()
    Frames(5)
    assert(Count()==2 and V.Frame():IsShown(),"two open-world dummies with no combat flag must display")
    assert(one.unit=="nameplate1" and labels[1]==1,"put the selected outdoor target first")
    byUnit.target=nil
    T.Target()
    Frames(2)
    assert(Count()==2 and labels[1]==1,"brief deselection does not clear a practice group")
    byUnit.target=byUnit.nameplate1
    T.Target()
    Frames(2)
    config.multiDotPractice=false
    T.Refresh(config)
    Frames(2)
    assert(Count()==0 and not T.pending,"strict outdoor mode excludes idle plates")
    config.multiDotPractice=true
    controlled.nameplate2=true
    T.Refresh(config)
    Frames(2)
    assert(Count()==0,"no player-controlled bystanders")
    controlled.nameplate2=false
    fighting.nameplate1=true
    T.Event(nil,"UNIT_FLAGS","nameplate1")
    T.Event(nil,"UNIT_FLAGS","nameplate2")
    Frames(2)
    assert(Count()==0,"a real solo fight must not pull in idle neighbors")
    byUnit.target=byUnit.nameplate2
    T.Target()
    Frames(3)
    assert(Count()==0,"tabbing to an idle NPC must not widen a real fight")
    byUnit.target=byUnit.nameplate1
    T.Target()
    fighting.nameplate1=false
    T.Event(nil,"UNIT_FLAGS","nameplate1")
    for i=3,7 do
        local token=Plate(i)
        fighting[token]=false
        T.Event(nil,"NAME_PLATE_UNIT_ADDED",token)
    end
    Frames(4)
    byUnit.target=byUnit.nameplate7
    T.Target()
    Frames(2)
    assert(Count()==3 and R[containers[before+5]].unit=="nameplate7","show the selected dummy beyond the cap")
    byUnit.target=byUnit.nameplate6
    T.Target()
    Frames(2)
    assert(R[containers[before+3]].unit=="nameplate6" and R[containers[before+5]].unit=="nameplate7",
        "do not replace a recently selected dummy while an untouched one is visible")
    C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=false,false,true,false
    T.Combat()
    Frames(2)
    assert(Count()==0 and not V.Frame():IsShown(),"idle outdoor plates after combat")
    -- Grow a prepared two-slot pool, then turn on sound on an existing
    -- (sealed, silent) slot. The combined warning must never get sensors.
    config.multiDotSpells, config.multiDotLow, config.multiDotPlates = "259=589,34914,335467,1943,703,15407", false, 1
    dotFields.m589 = { sound="kit:8959", lossSound="kit:8960", timeText=CDM.CHOICE.NO, stackText=CDM.CHOICE.YES,
        stackGlow=3, auraGlow=true, missingGlow=true, glowStyle=5, glowColor="ff3300", activeBorder="0066ff" }
    dotFields.m335467 = { threshold=4, tenthsSeconds=2, barColor="1111aa", pandemic=false }
    T.Refresh(config)
    Frames(6)
    assert(one.slots.dot6.cand.includeSpellIDs[15407] and warning.slots.dot1.cand.includeSpellIDs[335467])
    assert(warning.slots.dot1.cand.includeSpellIDs[15407] and not warning.slots.alert1)
    assert(R[R[warning.slots.dot1.buttons[1]].bind.icon].shown, "restore timer after label-only mode")
    assert(one.slots.alert1 and not one.slots.dot1.enabled, "upgrade never attaches scripts to a sealed child")
    local active=R[one.slots.alert1.buttons[1]].bind
    assert(not active.text and active.count and active.bar and active.appBar and active.pandemic==1)
    assert(not R[one.slots.dot3.buttons[1]].bind.pandemic and R[one.slots.dot3.buttons[1]].bind.text)
    local played, oldPlay = {}, C.Alerts.Play
    C.Alerts.Play = function(value) played[#played+1]=value end
    local function Edge(i, which)
        local button=R[containers[before+2*i-1]].slots.alert1.buttons[1]
        for _, kid in ipairs(R[button].kids) do
            local scripts=R[kid].scripts
            if scripts and scripts[which] then scripts[which](kid) return end
        end
        error("no DoT alert sensor")
    end
    COMBAT,ACCESS,AURAS_SECRET=true,false,true
    V.Count(5,5,5)
    for i=1,5 do V.Bind(i,"nameplate"..i,i) Edge(i,"OnShow") end
    Step(.4)
    assert(#played==0, "a bind is not a gain")
    local watchRoot=R[V.Frame()].scripts
    assert(watchRoot and watchRoot.OnShow and watchRoot.OnHide, "hide/show of the UI must hush alerts")
    Edge(1,"OnHide")
    watchRoot.OnHide(V.Frame())
    Step()
    Step(.5)
    Edge(1,"OnShow")
    watchRoot.OnShow(V.Frame())
    Step()
    assert(#played==0, "ancestor visibility is not an aura transition")
    Step(.4)
    for i=1,5 do Edge(i,"OnShow") end
    Step()
    assert(#played==1 and played[1]=="kit:8959","one gain for five simultaneous applications")
    Edge(1,"OnHide") Edge(1,"OnShow") Edge(2,"OnShow")
    Step()
    assert(#played==1,"refresh and throttled gain")
    Edge(1,"OnHide") V.Unbind(1)
    dead.nameplate2=Secret()
    Edge(2,"OnHide")
    dead.nameplate3=true
    Edge(3,"OnHide")
    Step()
    assert(#played==1,"no loss on recycle, private health or death")
    Edge(4,"OnHide") Edge(5,"OnHide")
    Step()
    assert(#played==2 and played[2]=="kit:8960")
    for i=1,5 do V.Unbind(i) end
    COMBAT,ACCESS,AURAS_SECRET=false,true,false
    C.Alerts.Play=oldPlay
    local adds=one.adds
    config.multiDotSpells, dotFields.m589 = "259=589", nil
    T.Refresh(config)
    Frames(6)
    assert(not one.slots.dot6.enabled and one.adds==adds and not warning.slots.dot1.cand.includeSpellIDs[335467])
    assert(active.text and not active.count and not T.pending,"old display bindings must clear")
    local priorResolve, allowed = C.Resolve, false
    C.Resolve = { ConditionsAllow=function(ov) return allowed and ov.requireSpell1==123 end }
    dotFields.m589 = { requireSpell1=123 }
    T.Refresh(config)
    assert(T.conditions and not T.enabled, "empty filtered tracker must keep a talent watch")
    allowed=true
    T.Refresh(config)
    Frames(5)
    assert(T.enabled and not T.pending and T.conditions, "the only DoT can become available again")
    C.Resolve=priorResolve
    T.Release()
    -- One boss, then a full pull. Use the actual public labels and the
    -- earliest-expiring slot on each plate, including the last pooled slot.
    do
        local previousSize = Methods.GetSize
        function Methods:GetSize()
            if self==UIParent then return 800,600 end
            return previousSize(self)
        end
        local function Caption(frame)
            for _, child in ipairs(R[frame].kids) do
                if R[child].kind=="FontString" then return Args(child,"SetText")[1] end
            end
        end
        wipe(nameplates) wipe(byUnit) wipe(dead) wipe(dotFields)
        kind,config.multiDotLimit,config.multiDotLabels,config.multiDotStyle="party",20,2,1
        config.multiDotSpells,config.multiDotThreshold="259=589,34914,335467,1943,703,15407",2
        config.multiDotSize=52
        T.Refresh(config)
        Frames(21)
        assert(not T.pending and #containers==before+40 and Count()==0,"prepare at most one pair per enemy")
        local board=R[V.Frame()].kids[1]
        local built, sizes = tally.made, Calls(V.Frame(),"SetSize")
        local root, show, shows = V.Frame(), Methods.Show, 0
        function Methods:Show()
            if self == root then shows = shows + 1 end
            return show(self)
        end
        Plate(1)
        C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=true,true,false,true
        T.Combat()
        Frames(8)
        assert(Count()==0,"one boss must still be silent")
        for i=2,20 do T.Event(nil,"NAME_PLATE_UNIT_ADDED",Plate(i)) end
        for i=1,20 do Step() assert(Count()==2*i,"respect the two-activation budget even on a burst") end
        assert(Caption(board)=="20" and tally.made==built,"twenty enemies without new combat widgets")
        local size=Args(V.Frame(),"SetSize")
        assert(size[1]<=800 and size[2]<=600 and Args(board,"SetScale")[1]<1,"fit a wide twenty-enemy pull on screen")
        assert(Calls(V.Frame(),"SetSize")==sizes+1,"one layout for the whole burst")
        Methods.Show = show
        assert(shows == 1 and root:IsShown(), "root:Show must run once per visible burst, got " .. shows)
        for i=1,20 do
            local dot, plate=R[containers[before+2*i-1]],R[containers[before+2*i]]
            assert(dot.unit=="nameplate"..i and plate.unit==dot.unit and dot.slots.dot6.cand.includeSpellIDs[15407])
            local pulse=R[plate.slots.dot1.buttons[1]].bind.panLoop
            assert(labels[i]==i and Caption(R[R[pulse].parent].allPoints)==string.char(64+i),"A through T on the correct plates")
        end
        T.Event(nil,"NAME_PLATE_UNIT_ADDED",Plate(21))
        Step()
        assert(Count()==40 and Caption(board)=="20 / 21  +1","overflow is counted, never bound twice")
        T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate12")
        Step()
        assert(Count()==40 and labels[12]==21 and labels[20]==20 and Caption(board)=="20","reuse only the released slot")
        for i=1,21 do
            if i~=20 then T.Event(nil,"NAME_PLATE_UNIT_REMOVED","nameplate"..i) end
        end
        Step() Step(.36)
        assert(Count()==0 and not V.Frame():IsShown(),"falling below threshold must also clear slot 20 and its label")
        T.Event(nil,"NAME_PLATE_UNIT_ADDED",Plate(22))
        Frames(3)
        assert(Count()==4 and labels[1]==20 and labels[2]==22 and tally.made==built,"restore the surviving enemy without stale slots")
        assert(Args(board,"SetScale")[1]==1,"restore the configured size on a smaller pull")
        C.state.inCombat,COMBAT,ACCESS,AURAS_SECRET=false,false,true,false
        T.Release()
        -- The client alone changes the visibility of each refresh window.
        -- No new script, duration read or label write on a sealed button.
        config.multiDotRefreshOnly,config.multiDotPandemic,config.multiDotStyle=true,false,3
        config.multiDotSpells="259=703,1943"
        dotFields.m703={missingGlow=true,showMissing=true,auraGlow=true,glowStyle=1,activeBorder="ff0000",stackGlow=2,stackText=CDM.CHOICE.YES}
        T.Refresh(config)
        Frames(21)
        local rec=R[containers[before+39]]
        local function Window(j)
            local slot=rec.slots["refresh"..j]
            assert(slot and slot.enabled and not rec.slots["dot"..j].enabled,"only the refresh slot may paint")
            local b=R[slot.buttons[1]].bind
            assert(b.pandemic==1 and R[b.panRegion].secretShown,"visibility must be Blizzard's, even with highlights off")
            if j==1 then assert(b.panAnims==2 and not R[b.panLoop].playing, "active and stack glows wait for the native window") end
            for _,obj in ipairs({b.icon,b.text,b.bar,b.count}) do Descendant(obj,b.panRegion) end
            assert(b.icon and b.text and b.bar and Caption(b.panRegion)=="T","the spell and its fixed label disappear together")
            return b.panRegion
        end
        local aWindow,bWindow=Window(1),Window(2)
        assert(aWindow~=bWindow,"the two spells have independent windows")
        local holder=R[containers[before+39]].parent
        local builtRefresh=tally.made
        COMBAT,ACCESS,AURAS_SECRET=true,false,true
        V.Bind(20,"nameplate22",37,UIParent)
        V.Count(20,20,20)
        assert(not R[R[board].kids[1]].shown and not R[R[holder].kids[2]].shown,"no permanent counter or title")
        local plateButton=R[containers[before+40]].slots.dot1.buttons[1]
        local platePulse=R[plateButton].bind.panLoop
        assert(Caption(R[R[platePulse].parent].allPoints)=="T",
            "replacement nameplate must match the prebuilt label")
        config.multiDotRefreshOnly=false
        T.Refresh(config)
        assert(T.deferred and rec.slots.refresh1.enabled, "defer layout changes while restricted")
        V.Unbind(20)
        assert(tally.made==builtRefresh and Count()==0, "no combat widgets or leaked activation")
        COMBAT,ACCESS,AURAS_SECRET=false,true,false
        T.Refresh(config)
        Frames(21)
        assert(rec.slots.dot1.enabled and not rec.slots.refresh1.enabled, "full view restored")
        local adds=rec.adds
        config.multiDotRefreshOnly=true
        T.Refresh(config)
        Frames(21)
        assert(Window(1)==aWindow and Window(2)==bWindow and rec.adds==adds, "reuse the same native slots")
        dotFields.m703={sound="kit:8959"}
        T.Refresh(config)
        Frames(21)
        local alert=rec.slots.refreshAlert1
        assert(alert and alert.enabled and not rec.slots.refresh1.enabled and not rec.slots.dot1.enabled)
        local button=alert.buttons[1]
        Descendant(R[button].bind.icon,R[button].bind.panRegion)
        local sensor
        for _,kid in ipairs(R[button].kids) do
            if R[kid].scripts and R[kid].scripts.OnShow then sensor=kid end
        end
        assert(sensor, "aura gain and loss must not follow the refresh window")
        S.editMode=true
        T.Refresh(config)
        local firstHolder=R[containers[before+1]].parent
        assert(V.Frame():IsShown() and not R[R[firstHolder].kids[2]].shown and R[R[holder].kids[2]].shown,
            "only rows with refresh samples show labels in edit mode")
        local anchor=R[button].allPoints
        local background
        for _,kid in ipairs(R[anchor].kids) do
            if R[kid].kind=="Texture" and R[kid].allPoints==anchor then background=kid end
        end
        assert(background and R[background].shown, "the expiring sample bar needs a background")
        S.editMode=false
        T.HideEdit()
        assert(not V.Frame():IsShown() and not R[background].shown)
        T.Release()
        Methods.GetSize = previousSize
        assert(Count()==0 and not V.Frame():IsShown())
    end
    C.Choices=priorChoices
    T.Release()
    assert(not T.conditions)
    S.editMode=priorEdit
    NOW,COMBAT,ACCESS,AURAS_SECRET,V125,C.state.inCombat,C.state.specID=unpack(saved)
    C.Wake,S.NameplateUnit,C_Spell.GetSpellTexture,NS.HostBridge.ForeverAuraAliases=oldWake,lookup,texture,priorAlias
    for key in pairs(fresh) do rawset(_G,key,prev[key]) end
end)()
print("suite_cooldown_manager_auras_contract: ok")
