local root=assert(arg[1],"repository root required")
-- The client's securecallfunction reports an error and returns nothing;
-- this stand-in lets errors raise, so a failing callback fails the test.
-- dispatches counts the stand-in's calls: in game each is a native
-- securecallfunction, the per-event cost the session storm budget pins.
local dispatches=0
securecallfunction = function(callback, ...) dispatches=dispatches+1;return callback(...) end
-- Offline contract for the damage meter runtime (MSUF_Suite_DamageMeter).
-- Secret values are sentinel tables that raise on comparison, arithmetic,
-- concatenation, indexing and tostring; the runtime may only hand them to sinks.

------------------------------------------------------------------ secrets
local SecretMT={}
local function Raise(what) return function() error("secret value used: "..what,2) end end
for _,key in ipairs({"__add","__sub","__mul","__div","__mod","__pow","__unm","__concat","__lt","__le","__eq","__call"}) do
    SecretMT[key]=Raise(key)
end
SecretMT.__index=Raise("index");SecretMT.__newindex=Raise("assignment");SecretMT.__tostring=Raise("tostring")
local secretLabel=setmetatable({},{__mode="k"})
local function Secret(label) local value=setmetatable({},SecretMT);secretLabel[value]=label;return value end
local function IsSecret(value) return getmetatable(value)==SecretMT end
local function Label(value) return IsSecret(value) and secretLabel[value] or nil end
issecretvalue=IsSecret

------------------------------------------------------------------ frames
local created,frames={},{}
local Region={}
Region.__index=Region
local function NewRegion(kind,parent)
    local region=setmetatable({kind=kind,parent=parent,shown=true,points={},scripts={},events={},alpha=1,level=1,width=0,height=0},Region)
    created[kind]=(created[kind] or 0)+1
    if kind~="Texture" and kind~="FontString" then frames[#frames+1]=region end
    return region
end
local function Created(kind) return created[kind] or 0 end
local noop={"SetClampedToScreen","SetMovable","SetResizable","SetDontSavePosition","SetResizeBounds","EnableMouse",
    "EnableMouseWheel","RegisterForClicks","RegisterForDrag","SetFrameStrata","SetScale","SetNormalTexture","SetHighlightTexture",
    "SetPushedTexture","SetTexCoord","SetVertexColor","SetJustifyH","SetWordWrap"}
for _,name in ipairs(noop) do Region[name]=function() end end
function Region:SetShadowColor(r,g,b,a) self.shadowColor={r,g,b,a} end
function Region:SetShadowOffset(x,y) self.shadowOffset={x,y} end
function Region:Show() self.shown=true end
function Region:Hide() self.shown=false end
function Region:IsShown() return self.shown end
function Region:IsVisible()
    return self.shown and (not self.parent or self.parent:IsVisible())
end
function Region:SetShown(shown) self.shown=shown and true or false end
function Region:SetScript(key,value) self.scripts[key]=value end
function Region:GetScript(key) return self.scripts[key] end
function Region:SetPoint(...) self.points[#self.points+1]={...} end
function Region:ClearAllPoints() self.points={} end
function Region:SetAllPoints(target) self.allPoints=target end
function Region:SetSize(width,height) self.width,self.height=width,height end
function Region:SetWidth(width) self.width=width end
function Region:SetHeight(height) self.height=height end
function Region:GetWidth() return self.width end
function Region:GetHeight() return self.height end
function Region:GetParent() return self.parent end
function Region:GetScale() return self.fixtureScale or 1 end
function Region:GetEffectiveScale() return self:GetScale() end
function Region:GetRight() return self.right end
function Region:GetBottom() return self.bottom end
function Region:SetAlpha(alpha) self.alpha=alpha end
function Region:GetAlpha() return self.alpha end
function Region:SetFrameLevel(level) self.level=level end
function Region:GetFrameLevel() return self.level end
function Region:IsMouseOver() return self.mouseOver==true end
function Region:IsForbidden() return false end
function Region:StartMoving() self.moving=true end
function Region:StartSizing(point) self.sizing=point end
function Region:StopMovingOrSizing() self.moving,self.sizing=nil,nil end
function Region:CreateTexture() return NewRegion("Texture",self) end
function Region:AttachTexture()
    local texture=NewRegion("Texture",self)
    self.attachments=self.attachments or {}
    self.attachments[#self.attachments+1]=texture
    return texture
end
function Region:CreateFontString() return NewRegion("FontString",self) end
function Region:RegisterEvent(event) self.events[event]=true end
function Region:UnregisterEvent(event) self.events[event]=nil end
function Region:UnregisterAllEvents() self.events={} end
function Region:SetStatusBarColor(r,g,b,a) self.color={r,g,b,a} end
function Region:SetStatusBarTexture(path)
    self.statusTexture=NewRegion("Texture",self)
    self.statusTexture:SetTexture(path)
end
function Region:GetStatusBarTexture() return self.statusTexture end
function Region:SetBlendMode(mode) self.blendMode=mode end
function Region:SetGradient(orientation,first,second) self.gradient={orientation,first,second} end
function Region:SetGradientAlpha(...) self.gradientAlpha={...} end
function Region:SetMinMaxValues(low,high) self.min,self.max=low,high;self.rangeWrites=(self.rangeWrites or 0)+1 end
function Region:SetValue(value) self.value=value;self.valueWrites=(self.valueWrites or 0)+1 end
function Region:SetTexture(texture) self.texture=texture end
function Region:SetColorTexture(r,g,b,a) self.color={r,g,b,a} end
function Region:SetDrawLayer(layer,level) self.drawLayer={layer,level} end
function Region:SetAtlas(atlas) self.atlas=atlas end
function Region:SetFont(path,size,flags) self.font={path,size,flags};return true end
-- Every font file here is loaded: it measures at FontBridge.lua's first look.
function Region:GetStringWidth() return 80 end
MSUF_ApplyFontScaleAnimationMode=function(region,flags) region.scaleModeFlags=flags end
function Region:SetTextColor(r,g,b) self.textColor={r,g,b} end
local strictFontText=false
function Region:SetText(text)
    if strictFontText and self.kind=="FontString" then assert(self.font,"FontString:SetText before SetFont") end
    self.text=text;self.writes=(self.writes or 0)+1
end
function Region:SetFormattedText(format,...)
    local args,n,secret={...},select("#",...),false
    for i=1,n do if IsSecret(args[i]) then secret=true end end
    self.writes=(self.writes or 0)+1
    if secret then self.text={format=format,args=args} else self.text=string.format(format,...) end
end
CreateFrame=function(kind,_,parent) return NewRegion(kind,parent) end
CreateColor=function(r,g,b,a) return {r,g,b,a} end

------------------------------------------------------------------ client
local combat,now,inside,instanceType,grouped=false,100,false,"none",false
InCombatLockdown=function() return combat end
GetTime=function() return now end
SlashCmdList={}
MSUFSuite={}
MSUF_NS={Client={Family="Mainline",Flavor="Mainline",SupportsEvent=function() return true end}}
IsInInstance=function() return inside,instanceType end
-- The instance and difficulty a world entry reports (instanceReset, Navigation.lua).
local instanceID,difficultyID=1,1
GetInstanceInfo=function() return "Instance",instanceType,difficultyID,"",5,0,false,instanceID,5 end
IsInGroup=function() return grouped end
-- What the window menu's Report entry asks about chat channels (Report.lua);
-- the report contract brings groups, guild and target of its own.
LE_PARTY_CATEGORY_HOME,LE_PARTY_CATEGORY_INSTANCE=1,2
IsInRaid=function() return false end
IsInGuild=function() return false end
C_GuildInfo={IsGuildOfficer=function() return false end}
UnitIsPlayer=function() return false end
UnitIsUnit=function() return false end
UnitIsConnected=function() return false end
GetUnitName=function() return nil end
UnitExists=function(unit) return unit=="player" end
UnitGUID=function(unit) return unit=="player" and "Player-1" or nil end
UnitClassBase=function(unit) return unit=="player" and "MAGE" or nil end
C_DeathRecap={HasRecapEvents=function() return false end}
UnitName=function() return "Tester" end
GetRealmName=function() return "Realm" end
GetNormalizedRealmName=function() return "Realm" end
-- No other AddOn is loaded, so no conflict claims the meter.
C_AddOns={IsAddOnLoaded=function() return false end}
Ambiguate=function(name,context)
    assert(context=="short")
    if IsSecret(name) then return Secret("short:"..Label(name)) end
    return (name:gsub("%-.*$",""))
end
-- AbbreviateNumbers after its documented breakpoint rule
-- (LocalizationSharedDocumentation.lua) with English abbreviations: 1234 is
-- "1.2K", 12345 "12K". The meter formats every amount, plain or secret,
-- through it (Data.lua); a secret number gives a secret string.
local ENGLISH_POINTS={{1e10,"B",1e9,1},{1e9,"B",1e8,10},{1e7,"M",1e6,1},{1e6,"M",1e5,10},{1e4,"K",1e3,1},{1e3,"K",1e2,10}}
AbbreviateNumbers=function(value)
    if IsSecret(value) then return Secret("abbr:"..secretLabel[value]) end
    assert(type(value)=="number","AbbreviateNumbers takes a number")
    for _,point in ipairs(ENGLISH_POINTS) do
        if value>=point[1] then return tostring(math.floor(value/point[3])/point[4])..point[2] end
    end
    return tostring(value)
end
RAID_CLASS_COLORS={WARRIOR={r=.78,g=.61,b=.43},MAGE={r=.25,g=.78,b=.92},PRIEST={r=1,g=1,b=1}}
CLASS_ICON_TCOORDS={WARRIOR={0,.25,0,.25},MAGE={.25,.5,0,.25},PRIEST={.5,.75,.25,.5}}
-- FrameXML's localized class names exist on both clients; empty here, so
-- sample rows fall back to the class token.
LOCALIZED_CLASS_NAMES_MALE={}
Enum={DamageMeterType={DamageDone=0,Dps=1,HealingDone=2,Hps=3,Absorbs=4,Interrupts=5,Dispels=6,DamageTaken=7,
    AvoidableDamageTaken=8,Deaths=9,EnemyDamageTaken=10},DamageMeterSessionType={Overall=0,Current=1,Expired=2},
    AddOnRestrictionState={Inactive=0,Activating=1,Active=2}}
DAMAGE_METER_TYPE_DAMAGE_DONE="Damage Done"
DAMAGE_METER_OVERALL_SESSION="Overall"
DAMAGE_METER_LABEL="Damage Meter"
YES,NO="Yes","No"
local cvars={damageMeterEnabled="1"}
C_CVar={GetCVar=function(key) return cvars[key] end,SetCVar=function(key,value) cvars[key]=tostring(value) end}
C_Texture={GetAtlasInfo=function() return {} end}
local spellTextureCalls=0
C_Spell={
    GetSpellName=function(id) if IsSecret(id) then return Secret("spellname") end;return "Spell"..id end,
    GetSpellTexture=function(id) assert(not IsSecret(id),"secret spell ID reached a texture lookup");spellTextureCalls=spellTextureCalls+1;return 1000+id end,
}
local timers,afters={},{}
C_Timer={
    NewTimer=function(delay,callback)
        local timer={delay=delay,callback=callback}
        function timer:Cancel() self.cancelled=true end
        timers[#timers+1]=timer
        return timer
    end,
    After=function(delay,callback) afters[#afters+1]={delay=delay,callback=callback} end,
}
-- Runs (and removes) the queued C_Timer.After calls made with callback.
local function RunCalls(callback)
    local list,ran=afters,0
    afters={}
    for _,entry in ipairs(list) do
        if entry.callback==callback then entry.callback();ran=ran+1 else afters[#afters+1]=entry end
    end
    return ran
end
local function RunAfters(delay)
    local list,ran=afters,0
    afters={}
    for _,entry in ipairs(list) do
        if not delay or entry.delay==delay then entry.callback();ran=ran+1 else afters[#afters+1]=entry end
    end
    return ran
end
UIParent=NewRegion("Frame");UIParent.right,UIParent.bottom=1920,0
UIParent:SetSize(1920,1080)
local physicalHeight=768
GetPhysicalScreenSize=function() return 1920,physicalHeight end
GetCursorPosition=function() return 700,500 end
GameTooltip=NewRegion("Frame")
function GameTooltip:SetOwner(owner) self.owner=owner end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:IsOwned(owner) return self.owner == owner end
function GameTooltip:SetSpellByID(id) self.spell=id end
-- Blizzard's dialogs: an addon entry in StaticPopupDialogs raises.
local dialogs=dofile(root.."/tools/tests/suite_test_support.lua").StaticPopups()
local recapOpened
OpenDeathRecapUI=function(id) recapOpened=id end

-- Blizzard menu stub: records descriptions so the test can pick entries.
local lastMenu
local function Description()
    local node={items={}}
    local function Add(entry) node.items[#node.items+1]=entry;return entry end
    function node:CreateButton(text,callback,data) local item=Description();item.text,item.callback,item.data=text,callback,data;return Add(item) end
    function node:CreateTitle(text) return Add({text=text,title=true}) end
    function node:CreateRadio(text,selected,callback,data) local item=Description();item.text,item.selected,item.callback,item.data,item.radio=text,selected,callback,data,true;return Add(item) end
    function node:CreateCheckbox(text,selected,callback,data) local item=Description();item.text,item.selected,item.callback,item.data,item.checkbox=text,selected,callback,data,true;return Add(item) end
    function node:CreateDivider() Add({divider=true}) end
    function node:AddInitializer(initializer) self.initializers=self.initializers or {};self.initializers[#self.initializers+1]=initializer end
    function node:SetIsSelected(selected) self.selected=selected end
    function node:IsSelected() return self.selected and self.selected(self.data) or false end
    function node:SetEnabled(enabled) self.enabled=enabled end
    function node:SetTooltip(initializer) self.tooltip=initializer end
    function node:SetScrollMode(extent) self.scrollExtent=extent end
    return node
end
MenuUtil={CreateContextMenu=function(owner,generator,...) local rootNode=Description();rootNode.owner=owner;generator(owner,rootNode,...);lastMenu=rootNode;return rootNode end}
local function Find(node,text)
    for _,item in ipairs(node.items) do
        if item.text==text then return item end
        if item.items then local found=Find(item,text);if found then return found end end
    end
end
local function Pick(node,text) local item=assert(Find(node,text),"menu entry missing: "..text);item.callback(item.data);return item end

-- MSUF Edit Mode API and one host adapter record for the suppression claim.
local elements={}
MSUF_EditModeAPI={RegisterElement=function(_,element) elements[element.id]=element;return true end,RefreshOwner=function() end,UnregisterOwner=function() end}
local hostRecord={isEnabled=function() return true end}
MSUF_EM2={ExternalElements={GetRecord=function(key) return key=="external:msuf.blizzard:damagemeter" and hostRecord or nil end}}

------------------------------------------------------------------ meter data
local api={secret=false,available=true,reason="",duration=42,resets=0,fetch=0,fetchID=0,source=0}
local function V(value,label) if api.secret and not IsSecret(value) then return Secret(label) end;return value end
local roster={
    {name="Tank-Realm",class="WARRIOR",guid="Player-Tank",total=1500000,pps=15000,death=17},
    {name="Me",class="MAGE",guid="Player-1",total=900000,pps=9000,death=34,isLocal=true,spec=135932},
    {name="Healer-Realm",class="PRIEST",guid="Player-Heal",total=300000,pps=3000,death=51},
}
api.roster=roster
local function Session(meterType)
    if api.empty then return {combatSources={},maxAmount=0,totalAmount=0} end
    if meterType==10 then
        local enemies={{name=V("Boss","bossname"),classFilename="",specIconID=V(0,"bossspec"),sourceGUID=V("Creature-0-99","bossguid"),
            sourceCreatureID=V(99,"bossid"),totalAmount=V(2300,"bosstotal"),amountPerSecond=V(23,"bosspps"),isLocalPlayer=false,
            deathRecapID=0,deathTimeSeconds=V(0,"bossdeath")}}
        if api.targetMode then enemies[2]={name="Add",classFilename="",sourceGUID="Creature-0-100",
            sourceCreatureID=100,totalAmount=700,amountPerSecond=7,isLocalPlayer=false} end
        return {combatSources=enemies,maxAmount=V(2300,"bossmax"),totalAmount=V(2300,"bosssum"),durationSeconds=V(100,"duration")}
    end
    local list,sum={},0
    for i,unit in ipairs(api.roster) do
        list[i]={name=V(unit.name,"name"..i),classFilename=unit.class,specIconID=V(unit.spec or 0,"spec"..i),sourceGUID=V(unit.guid,"guid"..i),
            totalAmount=V(unit.total,"total"..i),amountPerSecond=V(unit.pps,"pps"..i),isLocalPlayer=unit.isLocal==true,
            deathRecapID=unit.recap or 0,deathTimeSeconds=V(unit.death,"death"..i)}
        sum=sum+unit.total
    end
    return {combatSources=list,maxAmount=V(api.roster[1].total,"max"),totalAmount=V(sum,"sum"),durationSeconds=V(100,"duration")}
end
local function Detail(meterType, creature)
    if (meterType==2 or meterType==3) and api.healTargetMode then
        local function Heal(id,amount,unit,class)
            return {spellID=V(id,"healspell"),totalAmount=V(amount,"healtotal"),amountPerSecond=V(amount/100,"healpps"),
                creatureName="",combatSpellDetails={unitName=V(unit,"healunit"),unitClassFilename=class,
                    amount=V(amount,"healamount"),specIconID=V(0,"healspec")}}
        end
        return {combatSpells={Heal(2061,600,"Me","MAGE"),Heal(2061,400,"Me","MAGE"),
            Heal(2060,300,"Healer-Realm","PRIEST")},maxAmount=600,totalAmount=1300}
    end
    if meterType==10 then
        local function Hit(id,amount,unit,class,detailAmount) return {spellID=V(id,"spell"),totalAmount=V(amount,"hit"),amountPerSecond=V(amount/100,"hitpps"),
            creatureName="",combatSpellDetails={unitName=V(unit,"unit"),unitClassFilename=class,
                amount=V(detailAmount or amount,"detail"),specIconID=V(0,"detailspec")}} end
        if api.targetMode and creature==100 then
            return {combatSpells={Hit(133,400,"Tank","WARRIOR"),Hit(116,300,"Me","MAGE")},maxAmount=400,totalAmount=700}
        end
        return {combatSpells={Hit(133,1000,"Tank","WARRIOR",100),Hit(116,700,"Me","MAGE"),Hit(6343,600,"Tank","WARRIOR")},maxAmount=V(1000,"smax"),totalAmount=V(2300,"ssum")}
    end
    return {combatSpells={
        {spellID=V(133,"spell1"),totalAmount=V(600000,"spelltotal1"),amountPerSecond=V(6000,"spellpps1"),creatureName="",combatSpellDetails={}},
        {spellID=V(2136,"spell2"),totalAmount=V(300000,"spelltotal2"),amountPerSecond=V(3000,"spellpps2"),creatureName=V("Pet","pet"),combatSpellDetails={}},
    },maxAmount=V(600000,"spellmax"),totalAmount=V(900000,"spellsum")}
end
local function Plain(...) for i=1,select("#",...) do assert(not IsSecret((select(i,...))),"secret argument passed back into a getter") end end
C_DamageMeter={
    GetCombatSessionFromType=function(sessionType,meterType) Plain(sessionType,meterType);api.fetch=api.fetch+1;api.lastSession=sessionType;return Session(meterType) end,
    GetCombatSessionFromID=function(id,meterType) Plain(id,meterType);api.fetchID=api.fetchID+1;api.lastID=id;return Session(meterType) end,
    GetCombatSessionSourceFromType=function(sessionType,meterType,guid,creature)
        Plain(sessionType,meterType,guid,creature);api.source=api.source+1;api.lastGUID,api.lastCreature=guid,creature;return Detail(meterType,creature)
    end,
    GetCombatSessionSourceFromID=function(id,meterType,guid,creature)
        Plain(id,meterType,guid,creature);api.source=api.source+1;api.lastGUID,api.lastCreature=guid,creature;return Detail(meterType,creature)
    end,
    GetSessionDurationSeconds=function() api.durationReads=(api.durationReads or 0)+1;return api.duration end,
    GetAvailableCombatSessions=function() return {{sessionID=6,name="Trash",durationSeconds=20},{sessionID=7,name="Boss",durationSeconds=65}} end,
    IsDamageMeterAvailable=function() return api.available,api.reason end,
    ResetAllCombatSessions=function() api.resets=api.resets+1 end,
}

------------------------------------------------------------------ load
local Suite=MSUFSuite
local Support=dofile(root.."/tools/tests/suite_test_support.lua")
Support.Load(root,"MSUF_Suite",Suite,"Core/Suite.lua")
Support.Load(root,"MSUF_Suite",Suite,"Core/CharacterData.lua")
Support.Load(root,"MSUF_Suite",Suite,"Core/HUDVisibility.lua")
Support.Load(root,"MSUF_Suite",Suite,"Core/MinimapDock.lua")
Support.Load(root,"MSUF_Suite",Suite,"Core/HostBridge.lua")
Support.Load(root,"MSUF_Suite",Suite,"Core/GlowBorder.lua")
assert(loadfile(root.."/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite",Suite)
assert(Suite.Database.Initialize(nil))
Suite.Suite.Normalize(Suite.DB)
local files={"Data","TargetFilter","CombatDetails","Recap","Navigation","Favorites","Styling","IconLayout","Rows","Window","PinnedRows","Breakdown","Menus","PullCompareData","PullCompare","FightSummary","Report","TimerStyle","Timer","Visibility","Preview","Controller"}
local private={}
-- Blizzard builds its shared font objects at startup on every client.
GameFontHighlightSmall = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", MSUFSuite)
for _,file in ipairs({"Surfaces","Runtime","Timers","EditMode","Dialogs","MicroMenu"}) do
    assert(loadfile(dofile(root .. "/tools/tests/runtime_files.lua")(root, file)..".lua"))("MSUF_Suite_Modules",private)
end
local baseFrames=#frames
for _,file in ipairs(files) do
    assert(loadfile(root.."/MSUF_Suite_DamageMeter/"..file..".lua"))("MSUF_Suite_DamageMeter",private)
end
local S,D=Suite.Suite,private.DamageMeter
local M=S.instances.damageMeter
Suite.Client.AddOnEnabled=function() return true end -- the test loaded this optional addon directly
-- Paints and clock ticks are context jobs (D.paintJob, D.clockJob): a
-- request is pending while its job is, and the job's one C_Timer.After tick
-- in flight serves it.
local function Pending(job) return job and job.pending and 1 or 0 end
local function Tick(job) return job and job.tick end
local function Request(job)
    if Pending(job)==0 then return nil end
    for _,entry in ipairs(afters) do if entry.callback==job.tick then return entry end end
    return {delay="no call in flight"}
end
local function PaintRequest() return Request(D.paintJob) end
local function ClockRequest() return Request(D.clockJob) end
local function LiveTimers() return Pending(D.paintJob)+Pending(D.clockJob) end
local function OtherCalls()
    local count=0
    for _,entry in ipairs(afters) do
        if entry.callback~=Tick(D.paintJob) and entry.callback~=Tick(D.clockJob) then count=count+1 end
    end
    return count
end
local function RunPaint()
    local pending=Pending(D.paintJob)
    RunCalls(Tick(D.paintJob))
    return pending
end
local function RunClock()
    local running=Pending(D.clockJob)
    RunCalls(Tick(D.clockJob))
    return running
end
assert(M and D and S.catalog.damageMeter.cvars.damageMeterEnabled,"module did not install")
assert(#frames==baseFrames and Created("Texture")==0 and #timers==0 and #afters==0,"loading allocated frames or timers")

-- The controller drives the lifecycle; a disabled module stays dormant.
S.started=true
local c=S.Config("damageMeter")
assert(c.windowCount==2 and c.w1Type==1 and c.w2Type==3 and c.w1Session==1 and c.w2Session==1
    and c.w1X==-20 and c.w2X==-20 and c.w1Y==20 and c.w2Y==210
    and c.refreshRate==1.5 and c.showPlayer and c.trackAlpha==42
    and c.bgAlpha==82 and c.borderSize==1 and c.look==5
    and c.bgColor=="101010" and c.borderColor=="333333", "damage meter defaults")
c.enabled = false
S.Apply("damageMeter")
assert(not M.context and #frames==baseFrames and #timers==0 and #afters==0,"disabled module allocated work")

local function Frame() return M.context.frame end
-- The session event lives on the context's direct frame (options.direct,
-- Runtime.lua); every other event on the routing frame.
local function Holder(name)
    local direct=M.context and M.context.directFrame
    if direct and direct.events[name] then return direct end
    return M.context and M.context.frame
end
local function Event(name,...)
    local frame=Holder(name)
    assert(frame and frame.events[name],"event not registered: "..name)
    frame.scripts.OnEvent(frame,name,...)
end
local function Registered(name)
    local frame=Holder(name)
    return frame~=nil and frame.events[name]==true
end
local function Row(win,slot) return win.rows[slot] end

------------------------------------------------------------------ enable
assert(S.Set("damageMeter","enabled",true))
assert(S.states.damageMeter.active and M.active,"module not active")
assert(cvars.damageMeterEnabled=="0","Blizzard meter UI not hidden")
assert(hostRecord.isEnabled()==false,"MSUF damage meter mover not claimed")
local win=assert(D.windows[1])
local heal=assert(D.windows[2],"default healing window was not created")
assert(heal.shown and heal.frame.shown and heal.meterType==2 and heal.sessionType==D.CURRENT
    and heal.frame.points[1][1]=="BOTTOMRIGHT" and heal.frame.points[1][4]==-20
    and heal.frame.points[1][5]==210,"healing window must show Current above damage at bottom right")
-- The outline frames a box one border width outside the window.
do
    local box, edges = heal.borderBox, heal.edges
    assert(box.points[1][1]=="TOPLEFT" and box.points[1][2]==heal.border and box.points[1][4]==-1
        and box.points[1][5]==1 and box.points[2][1]=="BOTTOMRIGHT" and box.points[2][4]==1
        and box.points[2][5]==-1 and not box.shown, "window outline box is not one border width outside")
    for i=1,4 do assert(edges[i].shown and edges[i].points[1][2]==box,"window outline strip "..i.." left the box") end
end
assert(win.shown and win.frame.shown and win.capacity>0)
assert(api.fetch==2,"two default windows should each fetch one session")
local sharedFetches=api.fetch
assert(S.Set("damageMeter","w2Type",c.w1Type))
assert(api.fetch==sharedFetches+1 and rawequal(heal.session,win.session),
    "same meter and fight should fetch one snapshot for both windows")
sharedFetches=api.fetch
D.MarkAll(); D.PaintDirty()
assert(api.fetch==sharedFetches+1,"shared snapshot must be fresh on the next paint batch")
do
    local pin = { name = "Boss", guid = "Creature-0-0-0-0-1-1", creature = 1 }
    local filter = D.FilterSession
    local input, calls
    D.FilterSession = function(w, raw)
        assert(w.damageTarget == pin)
        input, calls = raw, calls + 1
        return nil
    end
    for i = 1, 2 do
        local filtered, other = D.windows[i], D.windows[3 - i]
        filtered.damageTarget, input, calls = pin, nil, 0
        local start = api.fetch
        D.MarkAll()
        D.PaintDirty()
        assert(api.fetch == start + 1 and calls == 1, "target filters repeated the native session read")
        assert(other.session and input == other.session and filtered.session == nil, "window borrowed a filtered result")
        filtered.damageTarget = nil
    end
    D.FilterSession = filter
end
assert(S.Set("damageMeter","w2Session",2))
sharedFetches=api.fetch
D.MarkAll(); D.PaintDirty()
assert(api.fetch==sharedFetches+2,"different fights must keep separate session fetches")
assert(S.SetMany("damageMeter",{w2Type=3,w2Session=1}))
assert(#win.rows == math.min(win.capacity, 12), "the visible window did not prepare its bounded row pool")
for i = 1, #win.rows do
    local row = win.rows[i]
    assert(row.styleGen == M.styleGen and row.valueText.font and (i <= 3 or not row.shown and row.index == nil),
        "an unused prewarmed row was unstyled or visible")
end
assert(Row(win,1).nameText.text=="Tank" and Row(win,1).rankText.text=="1.","plain name or rank missing")
do
    local row, style, session = Row(win,1), M.style, win.session
    local bars, left, right = style.classColors, style.leftClass, style.rightClass
    local heat, emphasis = style.valueHeat, style.emphasis
    style.classColors, style.leftClass, style.rightClass = true, false, false
    style.valueHeat, style.emphasis = false, false
    local function Paint(i) D.PaintSource(row,session.combatSources[i],i,session,win) end
    D.ClearMemo(row)
    Paint(1)
    local name, rank, value, bar = row.nameText.textColor, row.rankText.textColor, row.valueText.textColor, row.bar.color
    Paint(2)
    -- The fixture creates a fresh color table on each native setter.
    assert(row.bar.color~=bar and row.nameText.textColor==name and row.rankText.textColor==rank
        and row.valueText.textColor==value,"reordering classes repainted fixed text or lost the dynamic bar")
    style.classColors, style.leftClass, style.rightClass = false, true, true
    D.ClearMemo(row)
    Paint(1)
    name, value, bar = row.nameText.textColor, row.valueText.textColor, row.bar.color
    Paint(2)
    assert(row.bar.color==bar and row.nameText.textColor~=name and row.valueText.textColor~=value,
        "fixed bar or dynamic class text did not follow its own setting")
    style.leftClass, style.rightClass = false, false
    row.class="PULL"
    row.bar:SetStatusBarColor(.1,.2,.3)
    row.nameText:SetTextColor(.3,.2,.1)
    Paint(1)
    assert(row.bar.color[1]==style.barR and row.nameText.textColor[1]==style.leftR,
        "a regular row retained the special threat pull tint")
    style.valueHeat, style.emphasis = true, true
    Paint(1)
    assert(row.heat)
    style.valueHeat, style.emphasis = false, false
    Paint(2)
    assert(not row.heat and row.valueText.textColor[1]==style.rightR,"class change retained the heat color")
    do
        -- The class stays the same while the specialization changes visibility.
        local icon, hadIcon, shown = row.icon, row.hasIcon, row.iconShown
        local iconStyle, zoom = style.iconStyle, style.zoom
        local previousCoords = rawget(icon, "SetTexCoord")
        local l, r, t, b
        icon.SetTexCoord = function(_, x1, x2, y1, y2) l, r, t, b = x1, x2, y1, y2 end
        row.hasIcon, style.iconStyle, style.zoom = true, D.ICON.SPEC, .125
        local sample = { name="Me", classFilename="MAGE", totalAmount=900000, amountPerSecond=9000 }
        local function Spec(id)
            sample.specIconID = id
            D.PaintSource(row, sample, 2, session, win)
            assert(row.iconShown and row.class=="MAGE")
        end
        D.ClearMemo(row)
        Spec(135932)
        assert(icon.texture==135932 and row.iconKey==135932 and l==.125 and r==.875 and t==.125 and b==.875,
            "public specialization did not use the zoomed standalone icon")
        Spec(Secret("protected spec"))
        assert(Label(icon.texture)=="protected spec" and row.iconKey==nil
            and l==.125 and r==.875 and t==.125 and b==.875,"protected specialization retained a public key or lost zoom")
        Spec(nil)
        assert(not IsSecret(icon.texture) and icon.texture=="Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
            and row.iconKey=="MAGE" and row.iconZoom==nil
            and l==.28125 and r==.46875 and t==.03125 and b==.21875,
            "same-class fallback did not restore the zoomed Mage sprite after a protected specialization")
        icon.SetTexCoord, row.hasIcon, style.iconStyle, style.zoom = previousCoords, hadIcon, iconStyle, zoom
        D.SetIconShown(row, shown)
    end
    style.classColors, style.leftClass, style.rightClass = bars, left, right
    style.valueHeat, style.emphasis = heat, emphasis
    D.ClearMemo(row)
    D.Render(win)
end
assert(c.showRealm==false and D.Short("Tank-Realm")=="Tank","server names should be hidden by default")
assert(S.Set("damageMeter","showRealm",true) and Row(win,1).nameText.text=="Tank-Realm"
    and D.Short("Älvaro-Realm")=="Älvaro-Realm","server-name toggle did not show full names")
assert(S.Set("damageMeter","showRealm",false) and Row(win,1).nameText.text=="Tank",
    "server-name toggle did not restore short names")
local protectedName=Secret("crossRealmName")
assert(Label(D.Short(protectedName))=="short:crossRealmName","protected server name was not passed to Ambiguate")
c.showRealm=true
assert(rawequal(D.Short(protectedName),protectedName),"show-server setting must preserve protected full names")
c.showRealm=false
assert(Row(win,1).valueText.text=="1.5M (15K)","value format 3 wrong: "..tostring(Row(win,1).valueText.text))
assert(Row(win,1).bar.max==1500000 and Row(win,1).bar.value==1500000 and Row(win,3).bar.value==300000)
assert(Row(win,2).icon.texture==135932,"spec icon missing")
assert(Row(win,1).icon.texture:find("CharacterCreate%-Classes"),"class sprite fallback missing")
local bar=Row(win,1).bar
assert(c.gradientEnabled==false and not bar.gradientOverlays,"gradient should be dormant by default")
assert(S.SetMany("damageMeter",{gradientEnabled=true,gradientStrength=60,gradientColor="123456",
    gradientDirLeft=true,gradientDirRight=false,gradientDirUp=true,gradientDirDown=false,barAlpha=70}))
local overlays=assert(bar.gradientOverlays)
local left,up=assert(overlays.gradientLeft),assert(overlays.gradientUp)
assert(not overlays.gradientRight and not overlays.gradientDown,"disabled directions allocated textures")
assert(left.allPoints==bar.statusTexture and up.allPoints==bar.statusTexture,
    "gradient must follow the filled bar texture")
assert(left.gradient[1]=="HORIZONTAL" and up.gradient[1]=="VERTICAL"
    and left.gradient[2][4]==.6 and left.gradient[3][4]==0
    and up.gradient[2][4]==0 and up.gradient[3][4]==.6,
    "direction gradient orientation or alpha is wrong")
assert(math.abs(left.gradient[2][1]-0x12/255)<.001 and left.alpha==.7,
    "gradient color or bar opacity was not applied")
local gradientTextureCount=Created("Texture")
D.MarkAll(); D.PaintDirty()
assert(Created("Texture")==gradientTextureCount,"painting reallocated gradient textures")
assert(S.SetMany("damageMeter",{gradientDirLeft=false,gradientDirRight=true,gradientDirUp=false,
    gradientDirDown=true}))
assert(not left.shown and not up.shown and overlays.gradientRight.shown and overlays.gradientDown.shown,
    "direction toggle did not hide and show the correct overlays")
assert(overlays.gradientRight.allPoints==bar.statusTexture
    and overlays.gradientDown.gradient[2][4]==.6 and overlays.gradientDown.gradient[3][4]==0,
    "direction toggle did not retarget the current fill")
assert(S.SetMany("damageMeter",{gradientEnabled=false,barAlpha=100}))
assert(not overlays.gradientRight.shown and not overlays.gradientDown.shown,
    "turning gradient off left an overlay visible")
assert(win.title.text=="Damage Done","title should use Blizzard's localized type name")
assert(win.timer.text=="(0:42)","header timer should show the Current duration")
strictFontText=true
D.OpenTypeMenu(win,win.header)
strictFontText=false
local typePanel=assert(D.typePanel)
assert(typePanel.shown and typePanel.win==win and typePanel.events.GLOBAL_MOUSE_DOWN,"type picker did not open")
assert(typePanel.headings[1].text=="Damage" and typePanel.headings[2].text=="Healing"
    and typePanel.headings[3].text=="Actions","type picker headings missing")
for _,heading in ipairs(typePanel.headings) do assert(heading.font,"type heading has no font") end
local tileCount=0
for meterType=0,10 do
    local button=assert(typePanel.buttons[meterType])
    assert(button.label.text==D.TypeName(meterType) and button.label.font and button.arrow.font,"type choice has no font")
    tileCount=tileCount+1
end
assert(tileCount==11 and typePanel.buttons[0].points[1][4]~=typePanel.buttons[1].points[1][4],"type picker needs eleven choices in two columns")
assert(typePanel.buttons[0].bg.color[2]>typePanel.buttons[1].bg.color[2],"selected type lacks visible highlight")
assert(math.abs(typePanel.palette.accent[1]-0xe6/255)<.001 and math.abs(typePanel.palette.accent[2]-0xec/255)<.001,
    "Clean Modern picker should use the meter color instead of a fixed teal accent")
assert(typePanel.buttons[0].parent==typePanel and typePanel.buttons[0].label.parent==typePanel.buttons[0],"type choices must be addon-owned frames")
local countAfterFirstOpen=Created("Button")
D.HideTypeMenu()
assert(not typePanel.shown and not typePanel.events.GLOBAL_MOUSE_DOWN,"closed picker must release its dismissal event")
D.OpenTypeMenu(win,win.header)
assert(D.typePanel==typePanel and Created("Button")==countAfterFirstOpen,"type picker must reuse its frames")
typePanel.mouseOver=true
typePanel.scripts.OnEvent(typePanel,"GLOBAL_MOUSE_DOWN","LeftButton")
assert(typePanel.shown,"inside click closed type picker")
typePanel.mouseOver=false
typePanel.scripts.OnEvent(typePanel,"GLOBAL_MOUSE_DOWN","LeftButton")
assert(not typePanel.shown,"outside click failed to close type picker")
D.OpenTypeMenu(win,win.header)
typePanel.scripts.OnHide(typePanel)
assert(not typePanel.shown and not typePanel.events.GLOBAL_MOUSE_DOWN and not typePanel.win,
    "type picker stayed open without its dismissal event after the UI was hidden")
local client=MSUFSuite.Client
local wasForever=client.isForever
client.isForever=true
D.OpenTypeMenu(win,win.header)
assert(math.abs(typePanel.palette.accent[1]-0xe6/255)<.001
    and math.abs(typePanel.palette.accent[2]-0xec/255)<.001,
    "picker should follow the selected Clean Modern meter style even on Forever")
D.HideTypeMenu()
client.isForever=wasForever
D.HeaderButtonClick(win.buttons.type)
assert(typePanel.shown and typePanel.owner==win.buttons.type,"header type button must open the tile picker")
win.buttons.type.mouseOver = true
typePanel.scripts.OnEvent(typePanel, "GLOBAL_MOUSE_DOWN", "LeftButton")
D.HeaderButtonClick(win.buttons.type)
win.buttons.type.mouseOver = false
assert(not typePanel.shown, "the release reopened the picker after a press on its button")
D.HideTypeMenu()
assert(S.SetMany("damageMeter",{bgColor="14181b",headerColor="20272a",borderColor="9f8960",
    barColor="d8b66a",titleColor="f1e3c4"}))
D.OpenTypeMenu(win,win.header)
assert(math.abs(typePanel.palette.accent[1]-0x9f/255)<.001
    and math.abs(typePanel.bg.color[1]-0x14/255)<.001
    and math.abs(typePanel.edges[1].color[2]-0x89/255)<.001
    and math.abs(typePanel.buttons[0].label.textColor[1]-0xf1/255)<.001,
    "picker did not adopt the meter background, border, and text colors")
D.HideTypeMenu()
assert(S.SetMany("damageMeter",{bgColor="000000",headerColor="1b1b1b",borderColor="000000",
    barColor="598ccc",titleColor="ffffff"}))
assert(c.combatTime and c.headerTimer and not c.timer and c.rendering==3
    and c.outline==2 and c.nameMaxChars==0,"text and time defaults")
assert(S.Set("damageMeter","headerTimer",false) and win.timer.text=="" and heal.timer.text=="","header timer switch did not clear both windows")
assert(S.Set("damageMeter","headerTimer",true) and win.timer.text=="(0:42)","header timer did not restore")
assert(S.Set("damageMeter","w2HideHeaderTimer",true) and win.timer.text=="(0:42)" and heal.timer.text=="",
    "hiding window 2's clock changed window 1 or left the second clock visible")
assert(S.Set("damageMeter","w2HideHeaderTimer",false) and heal.timer.text=="(0:42)","window 2 clock did not return")
assert(S.Set("damageMeter","combatTime",false) and win.timer.text=="" and heal.timer.text=="","master combat time switch did not clear headers")
assert(S.Set("damageMeter","combatTime",true) and win.timer.text=="(0:42)","master combat time switch did not restore headers")
assert(S.SetMany("damageMeter",{rendering=3,outline=3,textOpacity=70,baseline=2,nameMaxChars=2,shadowOpacity=55,shadowDistance=2}))
assert(Row(win,1).nameText.font[3]=="OUTLINE,SLUG" and Row(win,1).nameText.shadowOffset[1]==0,
    "Slug must use normal outline without a text shadow")
assert(Row(win,1).nameText.scaleModeFlags=="OUTLINE,SLUG","Slug font scale mode not applied")
assert(Row(win,1).nameText.alpha==.7 and Row(win,1).rankText.points[1][5]==2,"text opacity or baseline did not apply")
assert(Row(win,1).nameText.text=="Ta..." and D.Short("Älvaro-Realm")=="Äl...","UTF-8 name shortening failed")
assert(S.Set("damageMeter","nameEllipsis",false) and Row(win,1).nameText.text=="Ta","shortening without ellipsis failed")
assert(S.SetMany("damageMeter",{rendering=2,outline=1,textOpacity=100,baseline=0,nameMaxChars=0,nameEllipsis=true,shadowOpacity=55,shadowDistance=2}))
assert(Row(win,1).nameText.font[3]=="MONOCHROME" and Row(win,1).nameText.shadowOffset[1]==2
    and Row(win,1).nameText.shadowColor[4]==.55 and Row(win,1).nameText.text=="Tank","sharp font or shadow styling failed")
assert(S.Set("damageMeter","outline",5) and Row(win,1).nameText.font[3]=="OUTLINE,MONOCHROME"
    and Row(win,1).nameText.shadowOffset[1]==2,"outline plus shadow style failed")
assert(S.SetMany("damageMeter",{namesFontCustom=true,namesOutline=5,namesRendering=1,namesShadowOpacity=75,namesShadowDistance=2}))
assert(Row(win,1).nameText.shadowOffset[1]==1 and Row(win,1).nameText.shadowColor[4]==.75,
    "separate name shadow did not override the shared meter settings")
assert(S.SetMany("damageMeter",{namesShadowOpacity=0,namesShadowDistance=1}))
assert(Row(win,1).nameText.shadowOffset[1]==2 and Row(win,1).nameText.shadowColor[4]==.55,
    "automatic name shadow did not return to the meter settings")
assert(S.SetMany("damageMeter",{namesFontCustom=false,namesOutline=2,namesRendering=3}))
assert(S.SetMany("damageMeter",{rendering=1,outline=1,shadowOpacity=100,shadowDistance=1}))
local rejected={calls={}}
function rejected:SetFont(path,size,flags)
    self.calls[#self.calls+1]=flags
    return flags==""
end
assert(S.SetFont(rejected,"missing.ttf",11,"SLUG")=="" and #rejected.calls==3,
    "unsupported rendering flag did not fall back to a visible native font")
-- The remaining lifecycle scenarios start with one window and add more explicitly.
assert(S.Set("damageMeter","windowCount",1))
assert(not heal.frame.shown,"reducing the count did not hide the healing window")
for _,name in ipairs({"DAMAGE_METER_COMBAT_SESSION_UPDATED","DAMAGE_METER_CURRENT_SESSION_UPDATED","DAMAGE_METER_RESET",
    "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","ENCOUNTER_START","ENCOUNTER_END","PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA","CHALLENGE_MODE_START","ADDON_RESTRICTION_STATE_CHANGED"}) do
    assert(Registered(name),"missing event "..name)
end
assert(not Registered("GROUP_ROSTER_UPDATE"),"roster event without group visibility")
assert(#timers==0 and #afters==0,"out-of-combat enable started timers")

-- Unchanged plain values are memoized.
local writes=Row(win,1).valueText.writes
local nameWrites=Row(win,1).nameText.writes
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0);RunPaint()
assert(Row(win,1).valueText.writes==writes and Row(win,1).nameText.writes==nameWrites,"plain memo rewrote unchanged text")

------------------------------------------------------------------ dedupe and coalescing
-- A plain Lua table accepts an opaque token as a key. Catch even a
-- failed lookup that would otherwise leave the visible state unchanged.
local function SecretEvents(event)
    local kinds, sessions = M.activeWatch or M.watchTypes, assert(M.watchTypes[0])
    local km, sm = getmetatable(kinds), getmetatable(sessions)
    local trap = { __index = function(_, k) assert(not IsSecret(k), "secret used as a watch key") end }
    setmetatable(kinds, trap)
    setmetatable(sessions, trap)
    Event(event,Secret("meter"),0)
    Event(event,0,Secret("session"))
    Event(event,999,Secret("session"))
    setmetatable(kinds, km)
    setmetatable(sessions, sm)
end
do
    local event = "DAMAGE_METER_COMBAT_SESSION_UPDATED"
    local frame, revision = Holder(event), M.targetRevision
    assert(not PaintRequest() and not win.dirty)
    SecretEvents(event)
    local ctx = M.context
    local bound = ctx.callbacks[event]
    local single = { inCombat=true, direct=true, single=true }
    assert(frame.scripts.OnEvent==bound and frame~=Frame(), "session event lost its dedicated script")
    ctx:Event(event,bound,single)
    assert(ctx.callbacks[event]==bound and frame.scripts.OnEvent==bound and Registered(event),
        "re-registering a session changed its binding")
    M.active = false
    frame.scripts.OnEvent(frame,event,0,0)
    M.active = true
    assert(not PaintRequest() and not win.dirty and M.targetRevision==revision,"secret or inactive event changed the view")
end
local fetches=api.fetch
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,7)
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",2,0)
assert(not PaintRequest() and not win.dirty,"current-session copy or other meter type repainted a Current window")
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
-- Every shown window is dirty behind a pending paint: the rest of the burst
-- cannot change what that paint draws, so the event is muted until it runs.
assert(not Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"),
    "session updates kept firing behind a pending paint that already covers them")
do
    local frame,revision=M.context.directFrame,M.targetRevision
    frame.scripts.OnEvent(frame,"DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
    assert(M.targetRevision==revision,"a late session event reached the muted handler")
end
Event("DAMAGE_METER_CURRENT_SESSION_UPDATED")
assert(PaintRequest() and PaintRequest().delay==.1 and LiveTimers()==1,
    "event burst was not coalesced into one deferred paint")
RunPaint()
assert(api.fetch==fetches+1,"coalesced repaint should fetch once")
assert(Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"),"session updates stayed muted after the paint")
assert(RunPaint()==0)

-- The three list dropdowns use the selected palette; the tile picker uses it too.
do
    local original, styled = c.dropdownStyle, S.StyledContextMenu
    local palette, expected = nil, Suite.DamageMeterLookPresets[Suite.DamageMeterLook.CLEAN_MODERN]
    local red, green, blue = S.RGB(expected.bgColor)
    c.dropdownStyle = Suite.DamageMeterDropdownStyle.MODERN
    S.StyledContextMenu = function(owner, colors, generator, ...)
        palette = colors
        return MenuUtil.CreateContextMenu(owner, generator, ...)
    end
    for kind, item in pairs({ session = "Current fight", target = "All targets", settings = "Report" }) do
        palette = nil
        D.HeaderButtonClick(win.buttons[kind])
        assert(palette and palette.panel[1] == red and palette.panel[2] == green and palette.panel[3] == blue
            and Find(lastMenu, item), kind .. " lost its selected palette or menu entries")
    end
    D.OpenTypeMenu(win, win.buttons.type)
    local fill = D.typePanel.bg.color
    assert(fill[1] == red and fill[2] == green and fill[3] == blue, "meter-type picker ignored the dropdown style")
    D.HideTypeMenu()
    S.StyledContextMenu, c.dropdownStyle = styled, original
end

-- Fight menu: pin a historic session; it reacts to its own sessionID only.
D.HeaderButtonClick(win.buttons.session)
assert(Find(lastMenu,"Boss [1:05]") and Find(lastMenu,"Current fight") and Find(lastMenu,"Overall"),"fight menu incomplete")
Pick(lastMenu,"Boss [1:05]")
assert(win.sessionID==7 and api.lastID==7 and win.buttons.session.label.text=="#","pinned session not shown")
assert(win.timer.text=="(1:05)","pinned fight should show its stored duration")
assert(c.w1Session==1,"a pinned fight keeps Current as the saved fallback")
fetches=api.fetchID
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0);assert(not PaintRequest(),"pinned window reacted to the overall copy")
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,7);RunPaint()
assert(api.fetchID==fetches+1,"pinned window missed its own session update")

------------------------------------------------------------------ combat, secrets, one-shot paints
api.secret,combat=true,true
now=200
Event("PLAYER_REGEN_DISABLED")
assert(not win.sessionID,"autoCurrent did not return to the current fight")
assert(LiveTimers()==1 and ClockRequest() and not PaintRequest(),
    "combat start must schedule only the visible clock")
local name1=Row(win,1).nameText.text
assert(Label(name1)=="short:name1","secret name was not shortened by native Ambiguate")
assert(Label(Row(win,1).bar.value)=="total1" and Label(Row(win,1).bar.max)=="max","secret totals did not reach the StatusBar")
local value=Row(win,1).valueText.text
assert(type(value)=="table" and value.format=="%s (%s)" and Label(value.args[1])=="abbr:total1" and Label(value.args[2])=="abbr:pps1",
    "secret values must go through AbbreviateNumbers and SetFormattedText")
do
    Suite.Client.requiresQuantityTag=true
    local row=Row(win,1)
    local fill,setRange=row.bar.SetValue,row.bar.SetMinMaxValues
    local previousFill,previousRange=rawget(row.bar,"SetValue"),rawget(row.bar,"SetMinMaxValues")
    function row.bar:SetValue(v,...)
        assert(not IsSecret(v),"PTR refuses an untagged damage-bar value")
        return fill(self,v,...)
    end
    function row.bar:SetMinMaxValues(min,max,...)
        assert(not IsSecret(min) and not IsSecret(max),"PTR refuses an untagged damage-bar limit")
        return setRange(self,min,max,...)
    end
    Enum.StatusBarInterpolation={ExponentialEaseOut=1}
    for _,smooth in ipairs({false,true}) do
        D.UseBarFill(smooth)
        local session=D.FetchSession(win)
        D.PaintSource(row,session.combatSources[1],1,session,win)
        assert(row.bar.max==1 and row.bar.value==1 and Label(row.valueText.text.args[1])=="abbr:total1",
            "rank 1 must paint full fallback bar and real secret text on 12.2")
        D.PaintSource(row,session.combatSources[2],2,session,win)
        assert(row.bar.max==1 and row.bar.value>0 and row.bar.value<1,
            "rank 2 must paint a descending fallback bar on 12.2")
        D.SetBar(row,10,5)
        assert(row.bar.max==10 and row.bar.value==5,"public damage should restore the bar immediately")
    end
    row.bar.SetValue,row.bar.SetMinMaxValues=previousFill,previousRange
    -- Only the total is restricted. Keep the public rate and omit the percentage.
    do
        local session, fmt = D.FetchSession(win), M.style.numberFormat
        local source = session.combatSources[1]
        M.style.numberFormat = D.VALUE_FORMAT.BAR
        local function Mixed(rate, expected)
            source.amountPerSecond = rate
            D.PaintSource(row, source, 1, session, win)
            local result = row.valueText.text
            assert(result.format == "%s | %s" and Label(result.args[1]) == "abbr:total1"
                and result.args[2] == expected and not row.mA and not row.mB and not row.mP and not row.mF)
        end
        Mixed(15000, "15K")
        Mixed(nil, "0")
        Mixed(math.huge, "0")
        Mixed(0/0, "0")
        M.style.numberFormat = D.VALUE_FORMAT.RATE
        for _, rate in ipairs({15000, Secret("speed"), 15000}) do
            source.amountPerSecond = rate
            D.PaintSource(row, source, 1, session, win)
            if IsSecret(rate) then
                assert(Label(row.valueText.text) == "abbr:speed" and not row.mA and not row.mF)
            else
                assert(row.valueText.text == "15K" and row.mA == rate, "public rate lost its own memo")
            end
        end
        -- A restricted rate must replace a cached public value. Returning
        -- to that same public rate must write again, even in a pooled row.
        for _, kind in ipairs({D.TYPE.Dps, D.TYPE.Hps, D.TYPE.DamageDone, D.TYPE.HealingDone}) do
            M.style.numberFormat = D.perSecond[kind] and D.VALUE_FORMAT.PRIMARY or D.VALUE_FORMAT.RATE
            D.SetValueText(row, kind, 100000, 15000, 200000, false)
            local plain = row.valueText.text
            D.SetValueText(row, kind, source.totalAmount, Secret("speed"), session.totalAmount, false)
            assert(Label(row.valueText.text) == "abbr:speed" and not row.mF and not row.mA)
            D.SetValueText(row, kind, 100000, 15000, 200000, false)
            assert(row.valueText.text == plain and plain ~= nil)
        end
        M.style.numberFormat = fmt
    end
    local client=Suite.Client
    local maxima,totals,denyMax,denySecond=0,0,false,true
    client.SecretCaps={Scalar=2}
    client.HasSecretCaps=function(v,cap)
        assert(cap==2)
        local label=Label(v)
        if label=="max" then maxima=maxima+1;return not denyMax end
        if label and label:match("^total%d+$") then totals=totals+1 end
        return not (denySecond and label=="total2")
    end
    for _,smooth in ipairs({false,true}) do
        D.UseBarFill(smooth)
        maxima,totals,denyMax,denySecond=0,0,false,true
        D.Render(win)
        local second=Row(win,2).bar
        assert(Label(row.bar.max)=="max" and Label(row.bar.value)=="total1" and second.max==1 and second.value<1)
        assert(maxima==1 and totals==win.paintedRows,"check the shared maximum once and each amount independently")
        denyMax,denySecond=true,false
        D.Render(win)
        assert(maxima==2 and row.bar.max==1 and second.max==1,"a denied maximum reached a bar")
        denyMax=false
        D.Render(win)
        assert(maxima==3 and Label(second.max)=="max" and Label(second.value)=="total2","stale rank after recovery")
    end
    client.SecretCaps,client.HasSecretCaps=nil,nil
    Suite.Client.requiresQuantityTag=nil
    D.UseBarFill(false)
end
M.style.numberFormat,M.style.valueOrder,M.style.valueSeparator=5,5,3
D.BuildValuePlan(M.style)
D.SetValueText(Row(win,1),0,Secret("customtotal"),Secret("customrate"),Secret("customdenominator"),true)
value=Row(win,1).valueText.text
assert(type(value)=="table" and value.format=="%s [%s]" and Label(value.args[1])=="abbr:customtotal"
    and Label(value.args[2])=="abbr:customrate","custom layout must omit unavailable percent and keep secrets in C sinks")
D.SetValueText(Row(win,1),0,1000,Secret("mixedrate"),2000,true)
value=Row(win,1).valueText.text
assert(type(value)=="table" and value.format=="%s [%s] [%s]" and value.args[1]=="50%"
    and value.args[2]=="1K" and Label(value.args[3])=="abbr:mixedrate",
    "custom layout must place a plain share before a secret rate")
M.style.valueSeparator=6
D.BuildValuePlan(M.style)
D.SetValueText(Row(win,1),0,Secret("hyphentotal"),Secret("hyphenrate"),Secret("hyphendenominator"),true)
value=Row(win,1).valueText.text
assert(type(value)=="table" and value.format=="%s - %s" and Label(value.args[1])=="abbr:hyphentotal"
    and Label(value.args[2])=="abbr:hyphenrate","hyphen layout must keep secrets in C sinks")
M.style.numberFormat,M.style.valueOrder,M.style.valueSeparator=3,1,2
D.BuildValuePlan(M.style)
assert(OtherCalls()==0 and not PaintRequest(),"combat start left a deferred paint")
-- Mixed readability: plain row values with a secret total never compute a share.
D.SetValueText(Row(win,1),0,1000,10,Secret("sessiontotal"),true)
assert(Row(win,1).valueText.text=="1K (10)","secret denominator produced a share")
fetches=api.fetch
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
assert(PaintRequest() and PaintRequest().delay==1.5 and api.fetch==fetches,
    "combat event must schedule one paint at refreshRate (the 1.5 s default)")
now=201;RunPaint()
assert(api.fetch==fetches+1,"one-shot did not paint the dirty window")
now=202;RunClock()
assert(api.fetch==fetches+1 and not PaintRequest(),"clock repainted a clean window")
assert(win.timer.text=="(0:02)","live header timer should follow the combat clock: "..tostring(win.timer.text))

-- Breakdown: another player's secret row is blocked; the own row maps to UnitGUID("player").
local sources=api.source
strictFontText=true
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
strictFontText=false
assert(win.bd.open and win.bd.blocked and win.panel.shown,"blocked breakdown did not open")
assert(win.panel.message.text=="Details are available after combat." and api.source==sources,"secret identity queried the API")
win.panel.scripts.OnClick(win.panel,"RightButton")
assert(not win.bd.open and Row(win,1).shown,"back action did not restore the list")
Row(win,2).scripts.OnClick(Row(win,2),"LeftButton")
assert(win.bd.open and not win.bd.blocked and api.source==sources+1 and api.lastGUID=="Player-1","own row breakdown not allowed in combat")
local spell=win.bdRows[1]
assert(Label(spell.nameText.text)=="spellname" and not spell.icon.shown,"secret spell must use GetSpellName and skip the icon")
assert(Label(spell.bar.value)=="spelltotal1","secret spell totals did not reach the bar")
spell.scripts.OnEnter(spell)
assert(GameTooltip.owner~=spell,"spell tooltip shown for a secret spell ID")
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
fetches=api.fetch
now=203;RunPaint()
assert(api.source==sources+2 and api.fetch==fetches,"open breakdown should refresh with one source fetch")
spell.scripts.OnClick(spell,"LeftButton")
assert(not win.bd.open)

-- Hover tooltip: built once per hover with the same rules.
sources=api.source
strictFontText=true
Row(win,1).scripts.OnEnter(Row(win,1))
strictFontText=false
assert(M.tip.shown and M.tip.message.text=="Details are available after combat." and api.source==sources)
Row(win,1).scripts.OnLeave(Row(win,1))
assert(not M.tip.shown)
Row(win,2).scripts.OnEnter(Row(win,2))
assert(M.tip.shown and api.source==sources+1 and M.tip.rows[1].shown and M.tip.rows[2].shown,"own hover breakdown missing")
Row(win,2).scripts.OnLeave(Row(win,2))

-- A meter pick in combat applies now and is saved after combat.
D.OpenTypeMenu(win,win.header)
typePanel.buttons[2].scripts.OnClick(typePanel.buttons[2])
assert(win.meterType==2 and c.w1Type==1,"combat pick must apply at once and wait with the save")
assert(M.pendingWrites and M.pendingWrites.w1Type==3)
D.HeaderButtonClick(win.buttons.settings)
assert(Find(lastMenu,"Lock window").enabled==false,"window settings must be disabled in combat")
local reason={};Find(lastMenu,"Lock window").tooltip({AddLine=function(_,text) reason[#reason+1]=text end})
assert(reason[1]==S.Text("Not available in combat."),"a setting greyed in combat does not say why")

-- Combat end: final paint, clock stops, a delayed repaint follows.
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
assert(win.bd.open and win.bd.blocked)
combat,api.secret=false,false
fetches=api.fetch
Event("PLAYER_REGEN_ENABLED")
assert(not win.bd.open and Row(win,1).shown,"blocked panel must close once data is readable")
assert(LiveTimers()==0 and not ClockRequest() and not PaintRequest(),"timers survived combat")
assert(c.w1Type==3 and not M.pendingWrites,"combat pick was not saved after combat")
assert(api.fetch>fetches and Row(win,1).nameText.text=="Tank","no final paint after combat")
assert(RunAfters(.5)==1,"no declassification repaint scheduled")
Event("ADDON_RESTRICTION_STATE_CHANGED",0,0)
assert(PaintRequest(),"declassification edge did not request a repaint");RunPaint()
S.Set("damageMeter","w1Type",1)

------------------------------------------------------------------ geometry, visibility, movers
local frame=win.frame
frame.right,frame.bottom,frame.width,frame.height=1800,60,300,220
win.grip.scripts.OnMouseDown(win.grip,"LeftButton")
assert(frame.sizing=="BOTTOMRIGHT","resize grip did not start sizing")
win.grip.scripts.OnMouseUp(win.grip,"LeftButton")
assert(c.w1Width==300 and c.w1Height==220 and c.w1X==-120 and c.w1Y==60,"resize was not saved as BOTTOMRIGHT geometry")
assert(frame.points[1][1]=="BOTTOMRIGHT" and frame.points[1][4]==-120,"window not re-anchored from settings")
S.Set("damageMeter","w1Locked",true)
win.header.scripts.OnDragStart(win.header)
assert(not frame.moving,"locked window moved")
S.Set("damageMeter","w1Locked",false)
combat=true;win.header.scripts.OnDragStart(win.header);assert(not frame.moving,"window moved in combat");combat=false
win.header.scripts.OnDragStart(win.header);assert(frame.moving)
frame.right,frame.bottom=1900,80
win.header.scripts.OnDragStop(win.header)
assert(c.w1X==-20 and c.w1Y==80,"header drag not saved")

for i=1,5 do
    local element=assert(elements["window"..i],"mover missing for window "..i)
    local state=element.captureState()
    assert(state.values["w"..i.."X"]~=nil and state.values["w"..i.."Y"]~=nil,"mover keys wrong for window "..i)
    assert(state.values["w"..i.."Width"]~=nil and state.values["w"..i.."Height"]~=nil
        and state.values["w"..i.."Scale"]~=nil
        and #element.extraControls==5,"meter popup omitted position or window size from Edit Mode history")
end
local windowState=elements.window1.captureState()
assert(elements.window1.extraControls[1].id=="w1X" and elements.window1.extraControls[2].id=="w1Y"
    and elements.window1.extraControls[3].set(340) and c.w1Width==340
    and elements.window1.extraControls[4].set(240) and c.w1Height==240
    and elements.window1.extraControls[5].id=="scale" and elements.window1.extraControls[5].set(120) and c.w1Scale==120
    and elements.window1.restoreState(windowState)
    and c.w1Width==windowState.values.w1Width and c.w1Height==windowState.values.w1Height
    and c.w1Scale==windowState.values.w1Scale,
    "meter popup dimensions did not apply and restore")
assert(elements.window1.label=="Damage Meter 1" and elements.window1.isEnabled() and not elements.window2.isEnabled())
do
    local layout={windowCount=3,w1X=-152,w1Y=2,w1Width=150,w1Height=160,w1Scale=100,
        w2Width=150,w2Height=52,w2Scale=100,w2AnchorWindow=2,w2AnchorSide=3,w2AnchorGap=0,
        w3Width=150,w3Height=107,w3Scale=100,w3AnchorWindow=3,w3AnchorSide=2,w3AnchorGap=1}
    local prior={}
    for key in pairs(layout) do prior[key]=c[key] end
    assert(S.SetMany("damageMeter",layout))
    local function Pixels(units, index)
        return math.floor(units * D.windows[index].cfgScale * physicalHeight / 768 + .5)
    end
    local a,b,d=D.windows[1].frame,D.windows[2].frame,D.windows[3].frame
    local function CheckEdges()
        assert(b.points[1][2]==a and d.points[1][2]==b, "linked meters lost their window anchors")
        assert(Pixels(b.points[1][4],2)==0 and Pixels(d.points[1][4],3)==0
            and Pixels(b:GetWidth(),2)==Pixels(d:GetWidth(),3), "right column does not share both vertical edges")
        assert(Pixels(a:GetHeight(),1)==Pixels(b:GetHeight(),2)+Pixels(d.points[1][5],3)+Pixels(d:GetHeight(),3),
            "linked meter headers land on different physical pixels")
    end
    physicalHeight=1008
    for i=1,3 do D.PlaceWindow(D.windows[i]) end
    CheckEdges()
    for _,height in ipairs({768,900,1080,1440,2160}) do
        physicalHeight=height
        Event("DISPLAY_SIZE_CHANGED")
        CheckEdges()
    end
    physicalHeight=768
    Event("UI_SCALE_CHANGED")
    CheckEdges()
    assert(c.w1Height==160 and c.w2Height==52 and c.w3Height==107 and c.w3AnchorGap==1,
        "pixel alignment rewrote the saved window geometry")
    assert(S.SetMany("damageMeter",{w2Width=200,w3Width=300,w2Scale=75,w3Scale=50,w2Height=72,
        w3Height=210,w3AnchorGap=2}))
    physicalHeight=1008
    Event("DISPLAY_SIZE_CHANGED")
    CheckEdges()
    physicalHeight=768
    assert(S.SetMany("damageMeter",prior))
end
do
    local before={windowCount=c.windowCount,w2AnchorWindow=c.w2AnchorWindow,w3AnchorWindow=c.w3AnchorWindow,
        w3Scale=c.w3Scale,w3X=c.w3X,w3Y=c.w3Y}
    assert(S.SetMany("damageMeter",{windowCount=3,w2AnchorWindow=2,w3AnchorWindow=3,w3Scale=75,w3X=-700,w3Y=450}))
    S.SetEditMode(true)
    local second,third=elements.window2,elements.window3
    assert(second.isEnabled() and third.isEnabled(),"anchored meter windows have no individual Edit Mode mover")
    local secondFrame,thirdFrame=D.windows[2].frame,D.windows[3].frame
    thirdFrame.right,thirdFrame.bottom,thirdFrame.fixtureScale=2460,54,.75
    local state=third.captureState()
    assert(state.origin.w3X==-100 and state.origin.w3Y==54 and state.values.w3AnchorWindow==3,
        "drag did not start at the scaled visible anchor or preserve it for Undo")
    local move={state=state,deltaX=30,deltaY=-15,phase="preview"}
    assert(third.movePosition(move))
    local point=thirdFrame.points[1]
    assert(point[2]==UIParent and point[4]==-60 and point[5]==34 and c.w3AnchorWindow==3,
        "preview jumped to stale saved coordinates or changed the profile before release")
    assert(third.movePosition({state=state,deltaX=0,deltaY=0,phase="commit"})
        and thirdFrame.points[1][2]==secondFrame and c.w3AnchorWindow==3,"a drag back to the origin detached the meter")
    assert(third.movePosition(move))
    assert(third.restoreState(state) and thirdFrame.points[1][2]==secondFrame,"cancelling failed to restore the anchor")
    move.phase="commit"
    assert(third.movePosition(move))
    assert(c.w3AnchorWindow==1 and c.w3X==-60 and c.w3Y==34 and c.w2AnchorWindow==2
        and D.windows[2].frame.points[1][2]==frame,"moving one meter changed the other windows")
    assert(third.restoreState(state) and c.w3AnchorWindow==3 and c.w3X==-700 and c.w3Y==450,
        "Undo did not restore the original anchor and offsets")
    thirdFrame.fixtureScale=nil
    S.SetEditMode(false)
    assert(S.SetMany("damageMeter",before))
end
assert(elements.timer and not elements.timer.isEnabled(),"timer mover must follow the timer setting")
assert(S.Set("damageMeter","timer",true))
assert(M.timerFrame and elements.timer.isEnabled() and elements.timer.captureState().values.timerX==0)
local timerState=elements.timer.captureState()
assert(timerState.values.timerSize==c.timerSize and elements.timer.extraControls[3].set(30)
    and c.timerSize==30 and elements.timer.restoreState(timerState)
    and c.timerSize==timerState.values.timerSize,
    "timer popup text size did not apply and restore")
assert(not M.timerFrame.shown,"standalone timer shown out of combat without timerKeep")

assert(S.Set("damageMeter","timer",false))
do
    local before = api.fetch
    Suite.HUDVisibility.Changed({damageMeter=true}, .6, true)
    assert(frame.alpha==.6 and not win.faded)
    win.hover=true;D.ApplyHover(win)
    assert(frame.alpha==1)
    win.hover=false;D.ApplyHover(win)
    assert(frame.alpha==.6 and api.fetch==before, "dimming fetched a session")
    Suite.HUDVisibility.Changed({damageMeter=true}, 0, true)
    assert(frame.alpha==0 and win.faded and not win.body.shown and not win.border.shown and not win.bg.shown
        and not Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"),
        "HUD 0% did not hide meter visuals and pause session updates")
    local hudFetches = api.fetch
    win.hover=true;D.ApplyHover(win)
    assert(frame.alpha==1 and not win.faded and win.body.shown and api.fetch==hudFetches+1,
        "hovering a HUD-0% meter did not reveal and repaint")
    win.hover=false;D.ApplyHover(win)
    assert(frame.alpha==0 and win.faded and not win.body.shown, "leaving a HUD-0% meter did not re-hide")
    Suite.HUDVisibility.Changed({}, 1, false)
    assert(frame.alpha==1 and not win.faded and win.body.shown)
end
c.visibility=4;S.Apply("damageMeter")
assert(frame.alpha==0 and win.faded,"mouseover window should fade out")
Suite.HUDVisibility.Changed({damageMeter=true}, .6, true)
assert(frame.alpha==0 and win.faded)
Suite.HUDVisibility.Changed({}, 1, false)
fetches=api.fetch
assert(not Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"), "faded windows kept session events")
RunPaint()
assert(api.fetch==fetches and win.dirty,"faded windows should skip painting")
frame.mouseOver=true;frame.scripts.OnEnter(frame)
assert(frame.alpha==1 and api.fetch==fetches+1,"hover did not reveal and repaint")
frame.mouseOver=false;Row(win,1).scripts.OnLeave(Row(win,1))
assert(frame.alpha==0)
combat=true;Event("PLAYER_REGEN_DISABLED")
assert(LiveTimers()==0,"fully faded mouseover meters kept a timer")
fetches=api.fetch
assert(not Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"), "faded combat windows kept session events")
assert(not PaintRequest() and api.fetch==fetches and win.dirty,
    "hidden combat updates scheduled a needless repaint")
frame.mouseOver=true;frame.scripts.OnEnter(frame)
assert(LiveTimers()==1 and ClockRequest() and api.fetch==fetches+1,
    "revealing a meter did not paint and resume its visible clock")
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
assert(PaintRequest(),"visible dirty meter did not schedule a paint")
frame.mouseOver=false;Row(win,1).scripts.OnLeave(Row(win,1))
assert(LiveTimers()==0 and not PaintRequest(),
    "fading the last meter did not cancel clock and pending paint")
frame.mouseOver=true;frame.scripts.OnEnter(frame)
assert(api.fetch==fetches+2 and not win.dirty,"revealed meter did not catch up after a canceled paint")
frame.mouseOver=false;Row(win,1).scripts.OnLeave(Row(win,1))
combat=false;Event("PLAYER_REGEN_ENABLED");RunAfters(.5)
assert(S.Set("damageMeter","timer",true))
c.visibility=1;S.Apply("damageMeter")
S.Set("damageMeter","w1HideWorld",true)
assert(not frame.shown and not Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"),"hidden windows must drop data events")
assert(Registered("PLAYER_ENTERING_WORLD") and Registered("PLAYER_REGEN_DISABLED"),"visibility events lost")
inside,instanceType=true,"party";Event("ZONE_CHANGED_NEW_AREA")
assert(frame.shown and Registered("DAMAGE_METER_RESET"),"window not shown again inside an instance")
inside,instanceType=false,"none"
S.Set("damageMeter","w1HideWorld",false)
S.Set("damageMeter","visibility",3)
assert(not frame.shown and Registered("GROUP_ROSTER_UPDATE"))
grouped=true;Event("GROUP_ROSTER_UPDATE");assert(frame.shown,"group visibility")
grouped=false;S.Set("damageMeter","visibility",1)

------------------------------------------------------------------ edit mode and preview
S.Set("damageMeter","w1Locked",true)
api.empty=true
S.SetEditMode(true)
assert(M.forced and frame.shown and D.CanMove(win),"Edit Mode must force visible, unlocked windows")
assert(Row(win,1).nameText.text=="WARRIOR" and Row(win,1).shown,"Edit Mode should show sample rows without data")
S.SetEditMode(false)
assert(not M.forced and not D.CanMove(win) and #win.rows>0 and not Row(win,1).shown,"Edit Mode state leaked")
api.empty=false
S.Set("damageMeter","w1Locked",false)
assert(S.DamageMeterPreview(true) and D.IsSample(win.session) and win.timer.text=="(1:35)","preview did not show sample data")
fetches=api.fetch
assert(S.DamageMeterPreview(false) and api.fetch==fetches+1 and not D.IsSample(win.session),"preview off did not restore live data")
combat=true;assert(S.DamageMeterPreview(true)==false,"preview must refuse combat");combat=false

------------------------------------------------------------------ windows: new, close and shift
D.HeaderButtonClick(win.buttons.settings)
Pick(lastMenu,"New window")
assert(c.windowCount==2 and D.windows[2] and D.windows[2].shown,"new window not created")
assert(S.SetMany("damageMeter",{windowCount=3,w2Type=6,w3Type=11,w3Width=333,w3Locked=true,w3X=-400}))
local second,third=D.windows[2],D.windows[3]
assert(third and third.meterType==10)
D.HeaderButtonClick(second.buttons.settings)
Pick(lastMenu,"Close window")
assert(c.windowCount==2 and c.w2Type==11 and c.w2Width==333 and c.w2Locked==true and c.w2X==-400,"later window settings not shifted down")
assert(c.w3Type==S.catalog.damageMeter.rules.w3Type.default and c.w3Width==260 and c.w3Locked==false,"freed slot not reset")
assert(D.windows[2]==third and third.index==2 and third.meterType==10 and D.windows[3]==second and not second.frame.shown,"window objects did not follow their settings")
D.HeaderButtonClick(D.windows[2].buttons.settings)
assert(Find(lastMenu,"Close window").enabled==false,"locked windows must not close")
assert(S.SetMany("damageMeter",{windowCount=1}))
assert(not D.windows[2].frame.shown and not elements.window2.isEnabled())

------------------------------------------------------------------ deaths, enemies, reset
S.Set("damageMeter","w1Type",10)
assert(Row(win,1).valueText.text=="0:17" and Row(win,1).bar.value==1 and Row(win,1).bar.max==1,"death rows need a time and a full bar")
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
assert(recapOpened==nil,"row without a recap ID opened the recap")
roster[1].recap=55
Event("DAMAGE_METER_RESET")
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
assert(recapOpened==55,"death recap not opened")
-- Blizzard's recap is a panel of its panel manager (OpenDeathRecapUI:
-- ShowUIPanel): from the Suite's call it is refused in combat lockdown and
-- under WoW Forever's Gamepad UI it would run the frame controls manager
-- tainted. Then the death opens in the Suite's own panel.
recapOpened=nil
InputUtil={IsGamepadUIEnabled=function() return true end}
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
InputUtil=nil
assert(recapOpened==nil and win.bd.open,"the Gamepad UI opened Blizzard's death recap from the Suite's call")
D.CloseBreakdown(win,true)
roster[1].recap=nil
S.Set("damageMeter","w1Session",2)
assert(Row(win,1).valueText.text=="" and win.title.text=="Deaths (Overall)","overall deaths must have no time: "..tostring(win.title.text))
S.Set("damageMeter","overallTitlePrefix",true)
assert(win.title.text=="Overall Deaths","overall title prefix was not applied")
S.Set("damageMeter","overallTitlePrefix",false)
assert(win.title.text=="Deaths (Overall)","default title format was not restored")
S.SetMany("damageMeter",{w1Session=1,w1Type=11})
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
assert(win.bd.open and api.lastCreature==99 and api.lastGUID=="Creature-0-99")
assert(win.bdRows[1].nameText.text=="Tank" and win.bdRows[2].nameText.text=="Me" and not win.bdRows[3],"enemy damage not grouped per attacker")
assert(win.bdRows[1].valueText.text=="1.6K (16) 70%","grouped value wrong: "..tostring(win.bdRows[1].valueText.text))
do
    local previous = api.duration
    api.duration = 20
    D.RefreshBreakdown(win)
    assert(win.bdRows[1].valueText.text=="1.6K (80) 70%", "attackers kept the opening duration")
    api.duration = previous
end
win.panel.scripts.OnClick(win.panel,"LeftButton")
S.Set("damageMeter","w1Type",1)

local resets=api.resets
assert(S.DamageMeterReset(false) and dialogs.Count("GENERIC_CONFIRMATION")==1 and api.resets==resets,
    "reset must confirm first")
local question=dialogs.Last("GENERIC_CONFIRMATION")
assert(question.text=="Reset all sessions?" and question.acceptText=="Reset" and question.cancelText=="Cancel",
    "the reset question lost its text or buttons")
assert(S.DamageMeterReset(false) and dialogs.Count("GENERIC_CONFIRMATION")==1,
    "a second reset question stacked on the first")
dialogs.Cancel(dialogs.Last("GENERIC_CONFIRMATION"));assert(api.resets==resets,"a cancelled question reset")
S.DamageMeterReset(false)
dialogs.Accept(dialogs.Last("GENERIC_CONFIRMATION"));assert(api.resets==resets+1)
assert(S.DamageMeterReset(true) and api.resets==resets+2,"skipConfirm must reset directly")
S.Set("damageMeter","confirmReset",false)
S.DamageMeterReset(false);assert(api.resets==resets+3 and dialogs.Count("GENERIC_CONFIRMATION")==0)
Event("CHALLENGE_MODE_START");assert(api.resets==resets+4,"M+ start did not reset")

------------------------------------------------------------------ scrolling and the pinned own row
roster={}
for i=1,30 do roster[i]={name="Unit"..i,class="WARRIOR",guid="Player-"..(i+10),total=100000-i*1000,pps=1000,death=i} end
roster[25].isLocal=true
api.roster=roster
 S.Set("damageMeter","showPlayer",false)
 S.Set("damageMeter","showPlayer",true)
local capacity=win.capacity
assert(capacity>1 and capacity<25)
assert(Row(win,capacity).rankText.text=="25." and Row(win,capacity).separator.shown,"own row not pinned into the last slot")
fetches=api.fetch
win.body.scripts.OnMouseWheel(win.body,-1)
assert(win.offset==2 and Row(win,1).rankText.text=="3." and api.fetch==fetches,"wheel must scroll two rows without a fetch")
for _=1,20 do win.body.scripts.OnMouseWheel(win.body,-1) end
assert(win.offset==D.MaxOffset(win,30) and win.offset==31-capacity,"scroll clamp")
for slot=1,capacity do
    local row=Row(win,slot)
    assert(not (row.shown and row.separator and row.separator.shown),"visible own row must not be pinned")
end
roster[25].isLocal,roster[5].isLocal=nil,true
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0);RunPaint()
assert(Row(win,1).rankText.text=="5." and Row(win,1).separator.shown,"own row not pinned into the first slot")
assert(Row(win,2).rankText.text==tostring(win.offset+1)..".","list below a top pin starts at the offset")
local oldHeight=S.Config("damageMeter").w1Height
roster[5].isLocal,roster[25].isLocal=nil,true
S.Set("damageMeter","w1Height",50)
assert(win.capacity==1,"minimum height must fit a single row with the test style")
win.offset=0
D.Render(win)
assert(Row(win,1).rankText.text=="25.","keep your own bar visible must pin the player in a one-row window")
win.body.scripts.OnMouseWheel(win.body,-1)
assert(Row(win,1).rankText.text=="25.","scrolling must keep the player visible in a one-row window")
S.Set("damageMeter","showPlayer",false)
win.offset=0
D.Render(win)
assert(Row(win,1).rankText.text=="1.","turning off the pin restores the normal one-row list")
S.Set("damageMeter","w1Height",oldHeight)

------------------------------------------------------------------ availability
api.available,api.reason=false,"Not available here"
local ok,reason=S.DamageMeterAvailability()
assert(ok==false and reason=="Not available here")
Event("PLAYER_ENTERING_WORLD");RunPaint()
assert(win.status.text=="Not available here" and not Row(win,1).shown,"failure reason not shown in the body")
assert(Registered("PLAYER_LEVEL_CHANGED"), "level gate does not notice unlocking the meter")
api.available=true
Event("PLAYER_LEVEL_CHANGED")
RunPaint()
assert(win.status.text=="" and Row(win,1).shown and not Registered("PLAYER_LEVEL_CHANGED"))

------------------------------------------------------------------ standalone timer and paint pacing
assert(S.SetMany("damageMeter",{timer=true,refreshRate=2}))
assert(S.Set("damageMeter","combatTime",false))
now,combat=300,true
Event("PLAYER_REGEN_DISABLED")
assert(LiveTimers()==0 and not M.timerFrame.shown and win.timer.text==""
    and not elements.timer.isEnabled(),"disabled combat time kept a visible timer or polling")
combat=false
Event("PLAYER_REGEN_ENABLED")
assert(S.Set("damageMeter","combatTime",true))
now,combat=300,true
Event("PLAYER_REGEN_DISABLED")
assert(LiveTimers()==1 and ClockRequest(),"a shown timer needs a visible clock timer")
assert(M.timerFrame.shown and M.timerFrame.text.text=="0:00","standalone timer not live in combat")
fetches=api.fetch
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
assert(PaintRequest() and PaintRequest().delay==2,"data paint was not capped by refreshRate")
local durationReads=api.durationReads or 0
now=301;RunClock()
assert(api.fetch==fetches and M.timerFrame.text.text=="0:01",
    "clock must not fetch meter data")
assert(api.durationReads==durationReads+1,"header and separate clock queried duration twice")
assert(not Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED"),
    "session updates kept firing although the pending paint already covers them")
now=302;RunPaint();RunClock()
assert(api.fetch==fetches+1 and M.timerFrame.text.text=="0:02",
    "refreshRate must pace event paints independently of the clock")
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
now=303;RunClock()
assert(api.fetch==fetches+1,"clock repainted unchanged data")
now=304;RunPaint()
assert(api.fetch==fetches+2,"new data missed its next paint window")
combat=false
Event("PLAYER_REGEN_ENABLED")
assert(not M.timerFrame.shown,"timer must hide after combat without timerKeep")
assert(S.Set("damageMeter","timerKeep",true))
assert(M.timerFrame.shown and M.timerFrame.text.text=="0:42","timerKeep must show the last duration")
assert(S.SetMany("damageMeter",{timerKeep=false,refreshRate=1}))
RunAfters()

------------------------------------------------------------------ disable and reuse
S.Set("damageMeter","timer",false)
combat=true;Event("PLAYER_REGEN_DISABLED");combat=false
assert(LiveTimers()==1 and ClockRequest() and not PaintRequest())
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
assert(PaintRequest(),"combat event did not schedule a paint before disable")
local framesBefore=#frames
assert(S.Set("damageMeter","enabled",false))
assert(not M.active and LiveTimers()==0 and not PaintRequest()
    and not next(Frame().events) and not next(M.context.callbacks)
    and not (M.context.directFrame and next(M.context.directFrame.events)),"disable leaked events or timers")
for i=1,5 do if D.windows[i] then assert(not D.windows[i].frame.shown,"window left visible") end end
for _,sessions in pairs(M.watchTypes) do assert(not next(sessions),"a disabled meter still watches session updates") end
assert(cvars.damageMeterEnabled=="1","CVar not restored")
assert(hostRecord.isEnabled()==true,"host mover claim not released")
RunAfters();assert(RunAfters()==0,"inactive module scheduled work")
assert(S.Set("damageMeter","enabled",true))
assert(#frames==framesBefore+0 and D.windows[1]==win and win.frame.shown,"re-enable must reuse frames")

------------------------------------------------------------------ plain path: readable values, percent
issecretvalue=nil
roster={
    {name="Tank-Realm",class="WARRIOR",guid="Player-Tank",total=1500000,pps=15000,death=17},
    {name="Me",class="MAGE",guid="Player-1",total=900000,pps=9000,death=34,isLocal=true},
    {name="Healer-Realm",class="PRIEST",guid="Player-Heal",total=300000,pps=3000,death=51},
}
api.roster=roster
assert(S.Set("damageMeter","percent",true))
assert(Row(win,1).valueText.text=="1.5M (15K) 56%","plain-value percent missing: "..tostring(Row(win,1).valueText.text))
S.Set("damageMeter","numberFormat",4)
assert(Row(win,1).valueText.text=="1.5M | 15K 56%")
S.Set("damageMeter","numberFormat",1)
assert(Row(win,1).valueText.text=="15K 56%")
S.SetMany("damageMeter",{numberFormat=3,w1Type=2})
assert(Row(win,1).valueText.text=="15K (1.5M) 56%","rate types lead with the rate")
S.SetMany("damageMeter",{w1Type=6})
assert(Row(win,1).valueText.text=="1.5M 56%","interrupts are counts only")
S.SetMany("damageMeter",{numberFormat=5,w1Type=2,valueOrder=1,valueSeparator=2})
local ordered={
    "1.5M (15K) (56%)", "1.5M (56%) (15K)",
    "15K (1.5M) (56%)", "15K (56%) (1.5M)",
    "56% (1.5M) (15K)", "56% (15K) (1.5M)",
}
for order,expected in ipairs(ordered) do
    S.Set("damageMeter","valueOrder",order)
    assert(Row(win,1).valueText.text==expected,"custom value order "..order)
end
for separator,expected in ipairs({
    "56% 15K 1.5M", "56% (15K) (1.5M)", "56% [15K] [1.5M]",
    "56% | 15K | 1.5M", "56% / 15K / 1.5M", "56% - 15K - 1.5M",
}) do
    S.Set("damageMeter","valueSeparator",separator)
    assert(Row(win,1).valueText.text==expected,"custom value separator "..separator)
end
S.SetMany("damageMeter",{valueOrder=5,valueSeparator=3,percent=false})
assert(Row(win,1).valueText.text=="1.5M [15K]","disabled percent must collapse the custom layout")
S.SetMany("damageMeter",{w1Type=6,percent=true})
assert(Row(win,1).valueText.text=="56% [1.5M]","count-only meter must omit the rate")
S.SetMany("damageMeter",{w1Type=2,valueSeparator=6,percent=false})
assert(Row(win,1).valueText.text=="1.5M - 15K","hyphen layout must collapse an unavailable share")
S.SetMany("damageMeter",{w1Type=6,percent=true})
assert(Row(win,1).valueText.text=="56% - 1.5M","hyphen layout must collapse a count-only rate")
S.SetMany("damageMeter",{numberFormat=3,w1Type=2})
S.Set("damageMeter","w1Type",1)
-- Hovering a damage row shows damage by enemy, aggregated from Blizzard's
-- EnemyDamageTaken view. The inverse session is read once and shared by later
-- hovers; a meter data event invalidates that snapshot.
api.targetMode=true
D.InvalidateTargets()
local targetSources,targetFetches=api.source,api.fetch
Row(win,1).scripts.OnEnter(Row(win,1))
assert(M.tip.title.text=="Tank - Damage Done" and M.tip.rows[1].nameText.text=="Spell133"
    and M.tip.rows[2].nameText.text=="Spell2136 (Pet)" and M.tip.section.shown
    and M.tip.rows[3].nameText.text=="Boss" and M.tip.rows[3].valueText.text:find("1.6K",1,true)
    and M.tip.rows[4].nameText.text=="Add" and M.tip.rows[4].valueText.text:find("400",1,true),
    "hover did not keep abilities above the target breakdown")
assert(api.source==targetSources+3 and api.fetch==targetFetches+1,
    "target hover did not fetch one ability source and one source per enemy")
Row(win,1).scripts.OnLeave(Row(win,1))
-- Abilities remain the default; the visible Targets tab opens the percentages.
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
assert(win.bd.open and win.bdRows[1].nameText.text=="Spell133"
    and win.panel.targetsTab.shown and win.panel.spellsTab.shown,
    "clicked damage breakdown hid abilities or its target tab")
do
    local reads = api.source
    win.panel.targetsTab.scripts.OnClick(win.panel.targetsTab)
    D.RefreshBreakdown(win)
    assert(api.source==reads and not win.bd.source, "damage targets fetched unused player spells")
end
assert(win.bd.open and win.panel.title.text=="Tank"
    and win.bdRows[1].nameText.text=="Boss" and win.bdRows[1].valueText.text=="1.6K 80%"
    and win.bdRows[2].nameText.text=="Add" and win.bdRows[2].valueText.text=="400 20%",
    "target tab did not show target percentages")
do
    local reads=api.source
    win.panel.spellsTab.scripts.OnClick(win.panel.spellsTab)
    assert(api.source==reads+1 and win.bd.source,"return to abilities did not fetch current spells")
end
assert(win.bd.open and win.bdRows[1].nameText.text=="Spell133",
    "abilities tab did not restore the spell breakdown")
win.panel.scripts.OnClick(win.panel,"LeftButton")
assert(not win.bd.open,"left click did not close the breakdown")
targetSources,targetFetches=api.source,api.fetch
Row(win,2).scripts.OnEnter(Row(win,2))
assert(M.tip.title.text=="Me - Damage Done" and M.tip.rows[1].nameText.text=="Spell133"
    and M.tip.rows[3].nameText.text=="Boss" and M.tip.rows[4].nameText.text=="Add"
    and api.source==targetSources+1 and api.fetch==targetFetches,
    "another player's hover rebuilt the unchanged target cache")
Row(win,2).scripts.OnLeave(Row(win,2))
Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",10,0)
Row(win,1).scripts.OnEnter(Row(win,1))
assert(api.source==targetSources+4 and api.fetch==targetFetches+1,
    "enemy damage update did not invalidate the hover cache")
Row(win,1).scripts.OnLeave(Row(win,1))
S.Set("damageMeter","numberFormat",1)
Row(win,1).scripts.OnEnter(Row(win,1))
assert(M.tip.rows[3].valueText.text:find("1.6K",1,true),
    "DPS-only number format hid the target damage amount")
Row(win,1).scripts.OnLeave(Row(win,1))
S.Set("damageMeter","numberFormat",3)
local className=win.session.combatSources[1].classFilename
win.session.combatSources[1].classFilename=""
D.InvalidateTargets()
assert(D.TargetGroups(win,win.session.combatSources[1])~=nil,
    "a source without a class lost its native enemy target data")
do
    local get=C_DamageMeter.GetCombatSessionSourceFromType
    local count=0
    C_DamageMeter.GetCombatSessionSourceFromType=function(_,_,guid,creature)
        count=count+1
        if guid and not creature then return {combatSpells={{}}} end
        return {combatSpells={}}
    end
    assert(#D.EnemySource(win,nil,77).combatSpells==0 and count==1,"creature-only fallback repeated the same read")
    assert(#D.EnemySource(win,"Creature-77",77).combatSpells==1 and count==4,"mixed identity lost a distinct fallback")
    C_DamageMeter.GetCombatSessionSourceFromType=get
end
win.session.combatSources[1].classFilename=className
api.secret=true
D.InvalidateTargets()
targetSources=api.source
assert(D.TargetGroups(win,win.session.combatSources[1])==nil and api.source==targetSources,
    "restricted enemy data was inspected or returned as a target breakdown")
api.secret=false
api.targetMode=false
D.InvalidateTargets()
api.empty=true
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
assert(win.bdRows[1].nameText.text=="Spell133","missing target data hid abilities")
win.panel.targetsTab.scripts.OnClick(win.panel.targetsTab)
assert(win.panel.title.text=="Tank" and win.panel.message.text=="Target data unavailable"
    and not win.bdRows[1].shown,"missing target data silently fell back to abilities")
win.panel.spellsTab.scripts.OnClick(win.panel.spellsTab)
assert(win.bdRows[1].nameText.text=="Spell133","abilities were not available after switching views")
api.empty=false
now=now+2
win.panel.targetsTab.scripts.OnClick(win.panel.targetsTab)
assert(win.bdRows[1].nameText.text=="Boss" and win.bdRows[1].valueText.text=="1.6K 100%",
    "a temporarily empty enemy view remained cached after native data arrived")
win.panel.scripts.OnClick(win.panel,"LeftButton")
-- A source panel opened from a restricted snapshot must refresh its session
-- when the player asks for targets after that snapshot becomes readable.
api.targetMode=true
api.secret=true
win.session=Session(0)
D.OpenBreakdown(win,2)
assert(win.bd.open and not win.bd.blocked,"own restricted row did not open")
api.secret=false
D.InvalidateTargets()
win.panel.targetsTab.scripts.OnClick(win.panel.targetsTab)
assert(win.bdRows[1].nameText.text=="Boss" and win.bdRows[2].nameText.text=="Add",
    "targets used a secret-bearing combat snapshot after the restriction lifted")
win.panel.scripts.OnClick(win.panel,"LeftButton")
api.targetMode=false
-- Healing uses recipients supplied by the native source details.
api.healTargetMode=true
S.Set("damageMeter","w1Type",3)
targetSources=api.source
Row(win,1).scripts.OnEnter(Row(win,1))
assert(M.tip.title.text=="Tank - "..D.TypeName(2) and M.tip.rows[1].nameText.text=="Spell2061 - Me"
    and M.tip.rows[4].nameText.text=="Me" and M.tip.rows[4].valueText.text:find("1K",1,true)
    and M.tip.rows[5].nameText.text=="Healer" and api.source==targetSources+1,
    "healing recipients were not aggregated from one native source read")
Row(win,1).scripts.OnLeave(Row(win,1))
do
    D.OpenBreakdown(win,1)
    local reads=api.source
    D.SetBreakdownView(win,"targets")
    assert(api.source==reads+1 and win.bdRows[1].nameText.text=="Me","healing targets need the source")
    D.SetBreakdownView(win,"spells")
    assert(api.source==reads+1 and win.bdRows[1].nameText.text=="Spell2061 - Me","healing lost the spell list")
    D.CloseBreakdown(win)
end
api.secret=true
assert(D.TargetGroups(win,win.session.combatSources[1],Detail(2))==nil,
    "secret healing recipients were aggregated")
api.secret=false
api.healTargetMode=false
S.Set("damageMeter","w1Type",1)
combat=true;Event("PLAYER_REGEN_DISABLED")
Row(win,1).scripts.OnEnter(Row(win,1))
assert(M.tip.message.text=="Targets after combat", "combat target restriction was not explained")
Row(win,1).scripts.OnLeave(Row(win,1))
Row(win,1).scripts.OnClick(Row(win,1),"LeftButton")
assert(win.bd.open and api.lastGUID=="Player-Tank" and win.bdRows[1].nameText.text=="Spell133" and win.bdRows[1].icon.shown,
    "plain data must allow any breakdown in combat")
assert(win.bdRows[1].valueText.text=="600K (6K) 67%","breakdown value wrong: "..tostring(win.bdRows[1].valueText.text))
assert(win.bdRows[2].nameText.text=="Spell2136 (Pet)","pet suffix missing")
win.bdRows[1].scripts.OnEnter(win.bdRows[1])
assert(GameTooltip.owner==win.bdRows[1] and GameTooltip.spell==133,"spell tooltip missing")
win.bdRows[1].scripts.OnHide(win.bdRows[1])
assert(not GameTooltip.shown, "hidden spell row kept its tooltip")
win.bdRows[1].scripts.OnLeave(win.bdRows[1])
local enemyDetail=Detail(10,99)
D.PaintSpell(win.bdRows[1],enemyDetail.combatSpells[1],enemyDetail,10,"")
assert(win.bdRows[1].nameText.text=="Spell133 - Tank", "enemy spell omitted the attacking unit")
api.secret=true
local secretEnemy=Detail(10,99)
D.PaintSpell(win.bdRows[1],secretEnemy.combatSpells[1],secretEnemy,10,"")
assert(type(win.bdRows[1].nameText.text)=="table" and IsSecret(win.bdRows[1].nameText.text.args[2]),
    "secret attacker name was not passed directly to the text sink")
do
    local getter, testRow = C_Spell.GetSpellName, win.bdRows[1]
    C_Spell.GetSpellName = function() return nil end
    D.PaintSpell(testRow, secretEnemy.combatSpells[1], secretEnemy, 10, "")
    assert(IsSecret(testRow.nameText.text), "missing spell name formatted with a secret unit")
    D.PaintSpell(testRow, enemyDetail.combatSpells[1], enemyDetail, 10, "")
    assert(testRow.nameText.text == "Tank", "empty spell name kept a separator")
    C_Spell.GetSpellName = getter
end
api.healTargetMode=true
local secretHealing=Detail(2)
D.PaintSpell(win.bdRows[1],secretHealing.combatSpells[1],secretHealing,2,"")
assert(type(win.bdRows[1].nameText.text)=="table" and IsSecret(win.bdRows[1].nameText.text.args[2]),
    "secret healing recipient was not passed directly to the text sink")
api.secret=false
D.PaintSpell(win.bdRows[1],Detail(0).combatSpells[1],Detail(0),0,"")
assert(win.bdRows[1].nameText.text=="Spell133", "recycled row kept an attacker or recipient suffix")
api.healTargetMode=false
D.RefreshBreakdown(win)
combat=false;Event("PLAYER_REGEN_ENABLED")
-- Visibility "Never" without the standalone timer: a combat that starts in
-- Edit Mode must still end, or the options preview is refused afterwards.
local visibility,combatTime=c.visibility,c.combatTime
assert(S.SetMany("damageMeter",{visibility=5,combatTime=false}))
S.SetEditMode(true)
assert(Registered("PLAYER_REGEN_DISABLED"),"Edit Mode windows did not watch combat")
combat=true;Event("PLAYER_REGEN_DISABLED")
assert(M.inCombat and not M.forced,"combat did not end the Edit Mode preview")
combat=false;Event("PLAYER_REGEN_ENABLED")
assert(not M.inCombat,"combat state stuck after Edit Mode combat")
S.SetEditMode(false)
assert(S.DamageMeterPreview(true) and S.DamageMeterPreview(false),"options preview refused after combat")
assert(S.SetMany("damageMeter",{visibility=visibility,combatTime=combatTime}))
-- Native English secret formatting, fill geometry and fractional standalone
-- timer do not depend on Lua-readable combat values.
do
    assert(S.ReadDamageMeterTotals==nil,"the retired run summary's meter snapshot is still exported")
    local cachedOptions
    CreateAbbreviateConfig=function() error("restricted abbreviation config used") end
    local formatter,plainEnglish=AbbreviateNumbers,0
    AbbreviateNumbers=function(value,options)
        local points=assert(options.breakpointData)
        assert(options.locale=="enUS" and #points==7 and points[7].breakpoint==0)
        assert(not cachedOptions or cachedOptions==options,"native options were rebuilt")
        cachedOptions=options
        if not IsSecret(value) then plainEnglish=plainEnglish+1;return "english" end
        return Secret("english")
    end
    assert(S.Set("damageMeter","englishNumbers",true))
    assert(plainEnglish>0 and Row(win,1).valueText.text:find("english",1,true),
        "plain amounts ignored the English K/M/B option")
    assert(IsSecret(D.Abbreviate(Secret("amount"))))
    D.ConfigureAbbreviation();D.Abbreviate(1)
    AbbreviateNumbers=formatter
    assert(S.SetMany("damageMeter",{rowBorderMode=3,rowBorderIcon=true,iconBorder=true}))
    local row=D.CreateRow(win.body,win,"tip")
    D.StyleRow(row)
    assert(row.fillBorder.points[1][2]==row and row.fillBorder.points[2][2]==row.bar:GetStatusBarTexture(),
        "filled border lost native texture anchors")
    assert(row.iconBorder.allPoints==row.icon,"separate icon border lost icon geometry")
    assert(S.SetMany("damageMeter",{timer=true,combatTime=true,timerDecimals=true,timerKeep=true,timerBorderSize=2}))
    M.inCombat=false;M.lastDuration=42.7;D.UpdateTimer()
    assert(M.timerFrame.text.text=="0:42.7" and M.timerFrame.edges[1].shown,"timer decimals or border failed")
    -- In a real fight the session duration counts whole seconds (the meter
    -- shows it through SecondsToClock): the tenths come from the combat clock
    -- that PLAYER_REGEN_DISABLED starts, before the lockdown begins.
    api.duration=12
    Event("PLAYER_REGEN_DISABLED");combat=true
    now=now+12.34;RunAfters(.1)
    assert(M.timerFrame.text.text=="0:12.3","in-combat tenths did not follow the combat clock: "..tostring(M.timerFrame.text.text))
    -- A tick reads no settings colors: they are resolved when the timer is styled.
    local rgb,parsed=S.RGB,0
    S.RGB=function(...) parsed=parsed+1;return rgb(...) end
    now=now+.1;RunAfters(.1)
    S.RGB=rgb
    assert(M.timerFrame.text.text=="0:12.4","the 10 Hz timer did not advance the tenths")
    assert(parsed==0,"a timer tick parsed hex colors")
    combat=false;Event("PLAYER_REGEN_ENABLED");RunAfters()
    assert(M.timerFrame.text.text=="0:12.4","the kept duration dropped the combat clock's tenths")
    local historyHidden,historyPushes
    S.SetActionTrackerSessionHidden=function(hidden) historyHidden=hidden;historyPushes=(historyPushes or 0)+1 end
    assert(S.Set("damageMeter","toggleHistory",true))
    assert(S.ToggleDamageMeterViews() and not M.anyShown and not M.timerFrame.shown and historyHidden)
    assert(S.ToggleDamageMeterViews() and historyHidden==false,"session toggle did not restore current rules")
    assert(S.ToggleDamageMeterViews() and historyHidden)
    assert(S.Set("damageMeter","toggleHistory",false) and historyHidden==false,"disabling shared history toggle left history hidden")
    assert(S.Set("damageMeter","toggleHistory",true) and historyHidden)
    -- The tracker repaints on every push: a meter setting that does not
    -- change the answer pushes nothing.
    local pushes=historyPushes
    assert(S.Set("damageMeter","barHeight",19) and S.Set("damageMeter","barHeight",18) and historyPushes==pushes,
        "a meter setting repainted the action tracker")
    assert(S.Set("damageMeter","enabled",false) and historyHidden==false,"disabling meter left history hidden")
    assert(S.Set("damageMeter","enabled",true) and not M.sessionHidden)
    assert(S.SetMany("damageMeter",{timerDecimals=false,rowBorderMode=1,iconBorder=false,englishNumbers=false}))
end
D.OpenTypeMenu(win,win.header)
assert(typePanel.shown and typePanel.events.GLOBAL_MOUSE_DOWN)
assert(S.Set("damageMeter","enabled",false))
assert(not typePanel.shown and not typePanel.events.GLOBAL_MOUSE_DOWN,"module disable must dismiss the tile picker")
-- Retail and WoW Forever always have the APIs, frame methods, GameTooltip and
-- FrameXML tables the meter calls, and no pre-10.0 gradient remains. Text
-- effects (flags, shadow, MSUF's optional font scale helper) come from the
-- shared S.SetStyledFont, so no meter file builds font flags of its own.
for _,file in ipairs(files) do
    local handle=assert(io.open(root.."/MSUF_Suite_DamageMeter/"..file..".lua","rb"))
    local source=handle:read("*a"):gsub("%-%-[^\n]*","")
    handle:close()
    local guarded=source:match("type%(([^)]*)%)%s*[~=]=%s*\"function\"") or source:match("(_G%.GameTooltip)")
        or source:match("if frame%.(Set%w+) then") or source:match("type%((CLASS_ICON_TCOORDS)%)")
        or source:match("type%((_G%.YES)%)") or source:match("(NS%.Client) and")
    assert(not guarded,file..".lua guards "..tostring(guarded).." as if a client lacked it")
    assert(not source:find("SetGradientAlpha",1,true),file..".lua keeps a pre-10.0 gradient fallback")
    assert(not source:find("MSUF_ApplyFontScaleAnimationMode",1,true) and not source:find("\"MONOCHROME\"",1,true),
        file..".lua applies text effects without S.SetStyledFont")
    -- Readable numbers go through the shared S.Finite under its own name.
    assert(not source:find("[^%w_]Plain =") and not source:find("D.Plain",1,true),file..".lua renames S.Finite")
    -- A row update reads M.style once: the percent helper gets the flag passed in.
    local percentBody=source:match("local function Percent%(.-\nend\n")
    assert(file~="Rows" or (percentBody and not percentBody:find("M.style",1,true)),
        "the per-row percent helper re-reads M.style")
end
-- Paints and clock seconds never create timer objects (C_Timer.NewTimer).
assert(#timers==0,"the meter created "..#timers.." timer objects for paints or clock ticks")
-- Each named mode is the position of its label in the setting's choice list.
do
    local rules=S.catalog.damageMeter.rules
    local NAMES={
        {"visibility",Suite.DamageMeterVisibility,{ALWAYS="Always",COMBAT="In combat",GROUP="In a group",
            MOUSEOVER="Mouseover",NEVER="Never",OUT_OF_COMBAT="Out of combat"}},
        {"w1GroupCondition",Suite.DamageMeterGroupCondition,{ANY="Any group status",SOLO="Solo",GROUP="In a group"}},
        {"w1Session",Suite.DamageMeterSession,{CURRENT="Current fight",OVERALL="Overall"}},
        {"iconStyle",Suite.DamageMeterIconStyle,{NONE="None",SPEC="Specialization",CLASS="Class"}},
        {"rowBorderMode",Suite.DamageMeterRowBorder,{NONE="None",FULL="Full row",FILLED="Filled portion"}},
        {"outline",Suite.DamageMeterTextStyle,{SHADOW="Shadow",OUTLINE="Outline",THICK="Thick outline",NONE="None",
            OUTLINE_SHADOW="Outline + shadow",THICK_SHADOW="Thick outline + shadow"}},
        {"numberFormat",Suite.DamageMeterValueFormat,{RATE="Per second only",PRIMARY="Primary value only",
            PARENTHESES="Primary (secondary)",BAR="Primary | secondary",CUSTOM="Custom layout",COLUMNS="Columns"}},
    }
    for _,entry in ipairs(NAMES) do
        local choices,count=rules[entry[1]].choices,0
        for name,label in pairs(entry[3]) do
            assert(choices[entry[2][name]]==label,entry[1].."."..name.." does not name "..label)
            count=count+1
        end
        assert(count==#choices,entry[1].." has a choice without a name")
    end
end
------------------------------------------------------------------ raid combat budget
-- The 2026-10-02 raid trace: D.FetchSession ran 240 times in 120 s, 19 KB of
-- native session table each, for the two default windows (Damage Done and
-- Healing Done, Current) at the then default 1 s combat refresh; the default
-- is 1.5 s since 2026-10-03 (owner decision), a stored value stays. A fetch happens
-- only for a shown, unfaded window whose meter type and session an event
-- touched since its last paint (Blizzard's own window refreshes on the same
-- test, DamageMeterSessionWindowMixin:OnEvent), once per paint interval,
-- and windows showing the same meter and fight share one fetch. Natives are
-- the C_DamageMeter session getters (api.fetch, api.fetchID).
do
    local defaultRate=S.catalog.damageMeter.rules.refreshRate.default
    assert(defaultRate==1.5,"the combat refresh default is not 1.5 s")
    assert(S.SetMany("damageMeter",{windowCount=2,w1Type=1,w2Type=3,w1Session=1,w2Session=1,
        visibility=Suite.DamageMeterVisibility.ALWAYS,refreshRate=defaultRate}))
    -- The scenarios above end with the module switched off.
    assert(S.Set("damageMeter","enabled",true) and M.active,"the meter did not start again")
    api.secret=true
    combat=true;now=1000;Event("PLAYER_REGEN_DISABLED")
    RunPaint();RunClock()
    local damage,healing=assert(D.windows[1]),assert(D.windows[2])
    assert(damage.shown and healing.shown and damage.meterType==0 and healing.meterType==2,"two default windows expected")
    -- The client sends each change twice (the Overall copy with sessionID 0,
    -- the current fight with its own ID); 5 is a meter no window shows.
    local delivered=0
    local function Send(meterType,sessionID)
        if Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED") then
            delivered=delivered+1
            Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",meterType,sessionID)
        end
    end
    local function Storm(types)
        for _=1,100 do
            for _,meterType in ipairs(types) do Send(meterType,0);Send(meterType,9) end
        end
    end
    local function Second() now=now+1;RunPaint() end
    -- Settings change out of combat only.
    local function Reconfigure(values)
        combat=false;Event("PLAYER_REGEN_ENABLED");RunPaint();RunClock()
        assert(S.SetMany("damageMeter",values))
        combat=true;Event("PLAYER_REGEN_DISABLED");RunPaint();RunClock()
        Second()
    end
    local function Fetches() return api.fetch+api.fetchID end
    local function Measure(fn)
        local before,count=Fetches(),0
        debug.sethook(function()
            local source=debug.getinfo(2,"S").source:gsub("\\","/")
            if source:find("/MSUF_Suite[%w_]*/") and not source:find("/tools/",1,true) then count=count+1 end
        end,"",1)
        fn()
        debug.sethook()
        return Fetches()-before,count
    end
    -- Three seconds of raid combat. Count the last refresh including
    -- its next-frame completion, without moving the next interval.
    local function CombatWindow()
        combat=false;Event("PLAYER_REGEN_ENABLED");RunPaint();RunClock()
        combat=true;Event("PLAYER_REGEN_DISABLED");RunClock()
        local before,requestedAt=Fetches(),nil
        for _=1,30 do
            for _,meterType in ipairs({0,2}) do Send(meterType,0);Send(meterType,9) end
            local request=PaintRequest()
            if request and not requestedAt then requestedAt=now end
            now=now+.1
            if request and now>=requestedAt+request.delay-1e-6 then
                RunPaint()
                requestedAt=PaintRequest() and now or nil
            end
        end
        local pending=PaintRequest()
        if pending and pending.delay==0 then now=now+1/60;RunPaint() end
        return Fetches()-before
    end
    local window=CombatWindow()
    assert(window==4,"three combat seconds at the 1.5 s default fetched "..window.." sessions, not 4")
    Reconfigure({refreshRate=1})
    local storedOne=CombatWindow()
    assert(storedOne==6,"three combat seconds at a stored 1 s fetched "..storedOne.." sessions, not 6")
    Reconfigure({refreshRate=defaultRate})
    Second()
    -- A raid second: both shown meters change, one meter nobody shows too.
    local sentBefore=delivered
    -- Native AbbreviateNumbers calls of that second: every amount is secret
    -- in combat, so each painted value makes one (there is no memo).
    local formatter,abbreviated=AbbreviateNumbers,0
    AbbreviateNumbers=function(...) abbreviated=abbreviated+1;return formatter(...) end
    local firstFetch,firstCost=Measure(function() Storm({0,2,5});Second() end)
    local firstCalls,deadline=abbreviated,M.nextPaint
    local nextFrame=PaintRequest()
    local secondFetch,secondCost=Measure(function() now=now+1/60;RunPaint() end)
    local fetched,instructions=firstFetch+secondFetch,firstCost+secondCost
    AbbreviateNumbers=formatter
    print(("damage meter frame budget: fetches %d + %d, formats %d + %d, instructions %d + %d"):format(
        firstFetch,secondFetch,firstCalls,abbreviated-firstCalls,firstCost,secondCost))
    assert(firstFetch==1 and secondFetch==1 and firstCalls==6 and abbreviated-firstCalls==6,
        "independent combat windows must split native fetches and formatting across frames")
    assert(firstCost<=1500 and secondCost<=1500,"a single combat paint exceeded its per-frame budget")
    assert(nextFrame and nextFrame.delay==0 and M.nextPaint==deadline and not PaintRequest(),
        "the second window must finish next frame without resetting the interval")
    local raidDelivered=delivered-sentBefore
    assert(fetched==2 and not damage.dirty and not healing.dirty,
        "a combat second fetched "..fetched.." sessions for two windows")
    assert(abbreviated==12,"a combat second made "..abbreviated.." AbbreviateNumbers calls, not 12")
    -- Measured 2026-10-02 (wave 4): 2 fetches and 3293 VM instructions at base
    -- a7aee25, 2 fetches and 2864 with the direct secret tests, for 600 sent
    -- events (most muted behind the pending paint). 2026-10-03: 2804 and 12
    -- AbbreviateNumbers calls at both de9835f and since every amount goes
    -- through the native formatter (no Lua secret test before it).
    -- 2026-10-07: 2844 before, 2808 with the direct session event
    -- and the in-combat target cache skip (the 2804 + 2 % ceiling stays).
    -- 2026-10-11: 2783 with the watched-meter return.
    assert(instructions<=math.floor(2804*1.02),"a combat second cost "..instructions.." instructions")
    -- A new change to the first window between the two frames belongs to
    -- the next regular refresh. The second still consumes its latest data.
    do
        local start=Fetches()
        Send(0,0);Send(2,0);Second()
        assert(not damage.dirty and healing.dirty and not M.sessionMuted and Fetches()==start+1)
        Send(2,0);Send(0,0)
        assert(M.sessionMuted and damage.dirty and healing.dirty)
        local due=M.nextPaint
        now=now+1/60;RunPaint()
        assert(not M.sessionMuted and damage.dirty and not healing.dirty and Fetches()==start+2)
        assert(PaintRequest() and math.abs(PaintRequest().delay-(due-now))<1e-6)
        now=due;RunPaint()
        assert(not damage.dirty and Fetches()==start+3 and not PaintRequest())
        Send(0,0);Send(2,0);Second()
        healing.faded=true
        RunPaint()
        assert(healing.dirty and Fetches()==start+4 and not PaintRequest(),"faded window painted next frame")
        healing.faded=false
        D.PaintDirty()
        assert(Fetches()==start+5 and not healing.dirty)
        Send(0,0);Send(2,0);Second()
        local tick=Tick(D.paintJob)
        D.MarkAll();D.PaintDirty()
        assert(Fetches()==start+8 and not PaintRequest(),"immediate paint did not replace the split")
        Send(0,0)
        assert(PaintRequest().delay==c.refreshRate,"cancelled second frame stole a fresh request")
        RunCalls(tick)
        assert(damage.dirty and PaintRequest() and Fetches()==start+8,"stale callback repainted")
        Second()
        assert(not damage.dirty and Fetches()==start+9)
    end
    -- Two live lists and one quiet window. The due pair need not occupy slots 1 and 2.
    do
        Reconfigure({windowCount=3,w3Type=10,w3Session=1})
        local third=assert(D.windows[3])
        assert(third.shown and not third.dirty and third.meterType~=damage.meterType and third.meterType~=healing.meterType)
        local before=Fetches()
        Send(0,0);Send(2,0);Send(0,0);Second()
        assert(Fetches()==before+1 and not damage.dirty and healing.dirty and PaintRequest().delay==0,
            "quiet third window forced both combat sessions into the same frame")
        local due=M.nextPaint
        Send(third.meterType,0)
        now=now+1/60;RunPaint()
        assert(Fetches()==before+2 and not healing.dirty and third.dirty and M.nextPaint==due)
        assert(math.abs(PaintRequest().delay-(due-now))<1e-6,"new third session lost the regular deadline")
        Send(2,0);now=due;RunPaint()
        assert(Fetches()==before+3 and not healing.dirty and third.dirty and PaintRequest().delay==0)
        now=now+1/60;RunPaint()
        assert(Fetches()==before+4 and not third.dirty and not PaintRequest())
        Send(0,0);Send(2,0);Send(third.meterType,0);Second()
        assert(Fetches()==before+7 and not PaintRequest(),"three due lists must finish in the normal batch")
        Send(2,0);Send(third.meterType,0);Second()
        assert(third.dirty and PaintRequest().delay==0)
        third.faded=true
        RunPaint()
        assert(Fetches()==before+8 and third.dirty and not PaintRequest(),"faded third list painted or rearmed")
        third.faded=false
        D.PaintDirty()
        Send(0,0);Send(third.meterType,0);Second()
        D.MarkAll();D.PaintDirty()
        RunPaint()
        assert(Fetches()==before+13 and not PaintRequest(),"canceled continuation survived an immediate paint")
        Reconfigure({w3Type=1})
        before=Fetches()
        Send(0,0);Second()
        assert(Fetches()==before+1 and not PaintRequest() and damage.session==third.session,
            "two matching dirty windows lost their shared snapshot")
        Reconfigure({windowCount=2})
    end
    -- Only the meter nobody shows changed: no fetch, no paint.
    fetched=Measure(function() Storm({5});Second() end)
    assert(fetched==0 and not PaintRequest(),"an unshown meter's update fetched "..fetched.." sessions")
    -- A quiet second fetches nothing.
    fetched=Measure(Second)
    assert(fetched==0,"a quiet second fetched "..fetched.." sessions")
    -- An update always repaints within one paint interval.
    Send(2,0)
    local request=PaintRequest()
    assert(healing.dirty and request and request.delay<=c.refreshRate,"a session update did not schedule its paint")
    fetched=Measure(Second)
    assert(fetched==1 and not healing.dirty,"a session update was not painted within one interval")
    -- Two windows on the same meter and fight share one fetch.
    Reconfigure({w2Type=1})
    fetched=Measure(function() Storm({0});Second() end)
    assert(fetched==1 and not PaintRequest() and not damage.dirty and not healing.dirty,
        "two windows on one meter must share one fetch in one frame")
    -- A mouseover window that is faded fetches nothing until it is shown.
    Reconfigure({w2Type=3,visibility=Suite.DamageMeterVisibility.MOUSEOVER})
    assert(damage.faded and healing.faded,"mouseover windows did not fade")
    fetched=Measure(function() Storm({0,2});Second() end)
    assert(fetched==0,"faded windows fetched "..fetched.." sessions")
    local hidden=Fetches()
    damage.hover=true;D.ApplyHover(damage)
    assert(not damage.dirty and Fetches()==hidden+1,"a revealed window did not catch up with one fetch")
    damage.hover=false;D.ApplyHover(damage)
    combat=false;Event("PLAYER_REGEN_ENABLED");RunPaint();RunClock()
    assert(S.Set("damageMeter","visibility",Suite.DamageMeterVisibility.ALWAYS))
    api.secret=false
    -- The party identity refresh needs Overall damage. Share it only with
    -- an identical late paint, never with Current or a different meter.
    do
        local details=c.combatDetails
        inside,instanceType=true,"party"
        assert(S.SetMany("damageMeter",{windowCount=1,combatDetails=true,w1Type=1,w1Session=2}))
        local function Late()
            D.RequestLateRepaint()
            local start=Fetches()
            assert(RunAfters(.5)>0)
            return Fetches()-start
        end
        D.ClearIdentities()
        local start=Fetches()
        M:Refresh()
        assert(Fetches()==start+1 and D.HasIdentities() and damage.count==#api.roster,
            "refresh read the same Overall party list twice")
        api.empty=true
        assert(Late()==1 and damage.count==0,"an empty Overall list was fetched twice or left old rows")
        api.empty=false
        D.ClearIdentities()
        assert(Late()==1 and D.HasIdentities() and damage.session and damage.count==#api.roster,
            "party identity refresh fetched Overall damage twice")
        local previous=damage.session
        assert(Late()==1 and damage.session~=previous,"a later refresh reused an old session")
        do
            D.OpenBreakdown(damage,1)
            D.SetBreakdownView(damage,"targets")
            D.InvalidateTargets()
            local session=damage.session
            assert(Late()==2 and damage.session~=session and damage.bd.listSource==damage.session.combatSources[1],
                "expected one party Overall and one inverse enemy session, not a second Overall")
            D.CloseBreakdown(damage)
        end
        S.Set("damageMeter","w1Session",1)
        assert(Late()==2 and api.lastSession==D.CURRENT,"Current consumed the party Overall snapshot")
        S.SetMany("damageMeter",{w1Session=2,w1Type=3})
        assert(Late()==2,"healing consumed Overall damage")
        do
            local base=UnitClassBase
            UnitClassBase=function(unit) return unit=="party1" and "MAGE" or base(unit) end
            D.ClearIdentities()
            assert(Late()==1 and not D.HasIdentities(),"roster without a unique class requested Overall")
            UnitClassBase=base
            assert(Late()==2 and D.HasIdentities(),"new unique class did not restore Overall verification")
        end
        inside,instanceType=false,"none"
        D.ClearIdentities()
        S.SetMany("damageMeter",{windowCount=2,combatDetails=details,w1Type=1,w1Session=1})
    end
    -- Stale inspected icons can only override the same observed specialization.
    do
        local entry={icon=456,[D.CURRENT]=123}
        local specs={player=entry}
        local spec,valid=D.ResolveLiveSpec(specs,Secret("guid"),D.CURRENT,Secret("spec"),false)
        assert(not valid and Label(spec)=="spec")
        assert(D.ResolveLiveSpec(specs,"player",D.CURRENT,123,true)==456)
        assert(D.ResolveLiveSpec(specs,"player",D.CURRENT,789,true)==789 and entry[D.CURRENT]==false)
        assert(D.ResolveLiveSpec(specs,"player",D.CURRENT,123,true)==123)
        assert(D.ResolveLiveSpec(specs,"player",D.OVERALL,123,true)==456 and entry[D.OVERALL]==123)
    end
    print(("damage meter raid budget: 2 fetches, %d instructions, %d AbbreviateNumbers calls, %d of 600 events"
        .. " delivered; 3 s of combat: %d fetches at the 1.5 s default, %d at a stored 1 s"):format(
        instructions,abbreviated,raidDelivered,window,storedOne))
end
------------------------------------------------------------------ session storm, unmuted
-- The 2026-10-07 raid trace (60 s): 22,487 DAMAGE_METER_COMBAT_SESSION_UPDATED
-- reached SessionUpdated (30.2 ms self) through RouteEvent (1.7 us self per
-- event, plus one native securecallfunction each), yet only 61 window paints
-- ran: one shown window's meter never changed, so it stayed clean and the
-- mute behind a pending paint (all shown windows dirty) never engaged. That
-- window must keep hearing its own update, so every event is still
-- delivered. The session script owns its direct frame, rejects unwatched
-- combat updates before looking up the registration, and never dispatches.
do
    assert(S.SetMany("damageMeter",{windowCount=2,w1Type=1,w2Type=10,w1Session=1,w2Session=1,
        visibility=Suite.DamageMeterVisibility.ALWAYS}))
    api.secret=true
    combat=true;now=now+10;Event("PLAYER_REGEN_DISABLED")
    RunPaint();RunClock()
    local damage,deaths=assert(D.windows[1]),assert(D.windows[2])
    assert(damage.shown and deaths.shown and damage.meterType==0 and deaths.meterType==9,"busy and quiet window expected")
    do
        local event,revision="DAMAGE_METER_COMBAT_SESSION_UPDATED",M.targetRevision
        assert(not PaintRequest() and not damage.dirty and not deaths.dirty)
        SecretEvents(event)
        Event(event,9,Secret("session"))
        local ctx,frame=M.context,M.context.directFrame
        local handler=ctx.callbacks[event]
        ctx:RemoveEvent(event)
        frame.scripts.OnEvent(frame,event,0,0)
        ctx:Event(event,handler,{inCombat=true,direct=true,single=true})
        assert(not PaintRequest() and not damage.dirty and not deaths.dirty and M.targetRevision==revision,
            "secret or muted combat event changed the view")
    end
    local delivered,sent=0,0
    local function Storm()
        for _=1,50 do
            for meterType=0,10 do
                if meterType~=9 then
                    for _,sessionID in ipairs({0,9}) do
                        sent=sent+1
                        if Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED") then
                            delivered=delivered+1
                            Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",meterType,sessionID)
                        end
                    end
                end
            end
        end
    end
    local count,dispatchBefore,revision=0,dispatches,M.targetRevision
    debug.sethook(function()
        local source=debug.getinfo(2,"S").source:gsub("\\","/")
        if source:find("/MSUF_Suite[%w_]*/") and not source:find("/tools/",1,true) then count=count+1 end
    end,"",1)
    Storm()
    debug.sethook()
    local perEvent=count/delivered
    assert(delivered==sent and damage.dirty and not deaths.dirty and PaintRequest(),
        "the quiet window must keep hearing session updates behind the pending paint")
    assert(dispatches==dispatchBefore,"a session event ran "..(dispatches-dispatchBefore).." Dispatch calls for "..delivered)
    -- The hover target cache is out-of-combat only; combat end invalidates it.
    assert(M.targetRevision==revision,"combat session events invalidated the out-of-combat target cache")
    -- Skip session-ID checks only for meter types with no watch table in combat.
    assert(perEvent<=18,"a delivered session event cost "..perEvent.." instructions")
    -- The quiet window catches up on the next frame of the scheduled refresh.
    Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",9,0)
    assert(deaths.dirty,"the quiet window missed its update")
    now=now+c.refreshRate;RunPaint()
    assert(not damage.dirty and deaths.dirty and PaintRequest().delay==0)
    now=now+1/60;RunPaint()
    assert(not damage.dirty and not deaths.dirty and not PaintRequest(),"the pending paint did not cover both windows")
    combat=false;Event("PLAYER_REGEN_ENABLED");RunPaint();RunClock()
    assert(M.targetRevision>revision,"combat end kept the hover target cache of the fight")
    api.secret=false
    print(("damage meter unmuted storm: %d of %d events delivered, %.1f instructions and 0 Dispatch calls per event")
        :format(delivered,sent,perEvent))
end
------------------------------------------------------------------ session storm, watched meters
-- The 2026-10-11 raid trace (88.5 s): 38,586 session events reached
-- SessionUpdated (0.45 ms/s self) and 4,092 of them (10.6 %) dirtied a
-- window; the rest carried a meter or fight no shown window shows.
-- M.watchTypes (Data.lua D.SyncWatch) holds every shown window's meter and
-- session key (its pinned fight's ID, else 0), rebuilt when a window shows,
-- hides or changes meter or fight; any other update returns before the
-- window walk. Out of combat it still invalidates the hover target cache
-- first: the targets read the Enemy Damage Taken meter, which no window
-- needs to show.
do
    local function Watched()
        local list={}
        for kind,sessions in pairs(M.watchTypes) do
            for key in pairs(sessions) do list[#list+1]=kind..":"..key end
        end
        table.sort(list)
        return table.concat(list,",")
    end
    -- Paint requests and Suite VM instructions of fn (a window walk is about
    -- 30 instructions per update).
    local function Walks(fn)
        local requests,request=0,D.RequestPaint
        D.RequestPaint=function(...) requests=requests+1;return request(...) end
        local count=0
        debug.sethook(function()
            local source=debug.getinfo(2,"S").source:gsub("\\","/")
            if source:find("/MSUF_Suite[%w_]*/") and not source:find("/tools/",1,true) then count=count+1 end
        end,"",1)
        fn()
        debug.sethook()
        D.RequestPaint=request
        return requests,count
    end
    local damage,win2=D.windows[1],D.windows[2]
    assert(S.SetMany("damageMeter",{windowCount=2,w1Type=1,w2Type=3,w1Session=1,w2Session=2,
        visibility=Suite.DamageMeterVisibility.ALWAYS}))
    assert(damage.shown and win2.shown and win2.overall and Watched()=="0:0,2:0",
        "the shown Current damage and Overall healing windows are not the watched updates: "..Watched())
    for i=1,2 do D.windows[i].dirty=false end
    -- Out of combat an unwatched meter still invalidates the target cache.
    local revision=M.targetRevision
    Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",D.TYPE.EnemyDamageTaken,0)
    assert(M.targetRevision==revision+1 and not damage.dirty and not win2.dirty and not PaintRequest(),
        "an out-of-combat update of an unshown meter kept the target cache or dirtied a window")
    api.secret=true
    combat=true;now=now+10;Event("PLAYER_REGEN_DISABLED")
    RunPaint();RunClock()
    assert(not damage.dirty and not win2.dirty and not PaintRequest(),"combat start left work behind")
    -- An unshown meter and the current fight's own copy (no window pinned it)
    -- return before the window walk: no window dirty, no paint request.
    revision=M.targetRevision
    local requests,count=Walks(function()
        Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",5,0)
        Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,9)
        Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",2,9)
    end)
    assert(requests==0 and not damage.dirty and not win2.dirty and not PaintRequest()
        and M.targetRevision==revision,"an unwatched update dirtied a window or invalidated targets in combat")
    -- Measured 2026-10-11: 87 VM instructions for the three (direct
    -- frame and handler), 188 with the window walk.
    assert(count<=53,"three unwatched updates cost "..count.." instructions")
    -- A watched update still dirties its window and asks for the paint.
    requests=Walks(function() Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0) end)
    assert(requests==1 and damage.dirty and not win2.dirty and PaintRequest(),"a watched update missed its window")
    do
        local repeats, cost = Walks(function()
            for _=1,20 do Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0) end
        end)
        assert(repeats==0 and cost<=25*20 and damage.dirty and not win2.dirty and not M.sessionMuted,
            "a unique pending listener repeated work or silenced its quiet peer: "..cost.." instructions")
    end
    Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",2,0)
    assert(win2.dirty,"the Overall window missed the update with sessionID 0")
    now=now+c.refreshRate;RunPaint()
    assert(not damage.dirty and win2.dirty and PaintRequest().delay==0)
    now=now+1/60;RunPaint()
    assert(not damage.dirty and not win2.dirty and not PaintRequest(),"the paint did not cover both windows")
    -- A meter pick (in combat it applies at once) rebuilds the watched set.
    D.SetWindowType(win2,5)
    assert(Watched()=="0:0,5:0","a meter pick did not rebuild the watched updates: "..Watched())
    now=now+c.refreshRate;RunPaint()
    win2.dirty=false
    do
        local inactive = assert(M.watchTypes[2])
        local mt = getmetatable(inactive)
        setmetatable(inactive, { __index = function() error("retired meter still looked up a session") end })
        Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",2,0)
        setmetatable(inactive, mt)
    end
    assert(not win2.dirty,"the previous meter still dirtied the window")
    Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",5,0)
    assert(win2.dirty,"the picked meter's update missed the window")
    now=now+c.refreshRate;RunPaint()
    combat=false;Event("PLAYER_REGEN_ENABLED");RunPaint();RunClock()
    api.secret=false
    assert(c.w2Type==6 and Watched()=="0:0,5:0","the combat pick was not saved or lost its watch")
    -- A pinned fight watches its own sessionID instead of 0.
    D.SetWindowSession(damage,D.SESSION.CURRENT,7,65)
    assert(Watched()=="0:7,5:0","pinning a fight did not rebuild the watched updates: "..Watched())
    damage.dirty=false
    Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,0)
    assert(not damage.dirty,"a pinned window took the Current copy")
    Event("DAMAGE_METER_COMBAT_SESSION_UPDATED",0,7)
    assert(damage.dirty,"a pinned window missed its own fight's update")
    RunPaint()
    D.SetWindowSession(damage,D.SESSION.CURRENT,nil,nil)
    assert(Watched()=="0:0,5:0","returning to Current did not rebuild the watched updates")
    -- Hiding a window drops its updates; showing it again restores them.
    assert(S.Set("damageMeter","windowCount",1) and not win2.shown and Watched()=="0:0",
        "a hidden window's meter is still watched: "..Watched())
    assert(S.Set("damageMeter","windowCount",2) and win2.shown and Watched()=="0:0,5:0",
        "a shown window's meter is not watched: "..Watched())
    local map = S.Config("minimap")
    local mapEnabled = map and map.enabled
    do
        assert(S.Set("damageMeter", "windowCount", 3))
        local state = S.ModuleState("damageMeter")
        state.edited = { w2HideDungeon = true, w3RaidRows = true }
        if map and map.meterWindow then
            map.enabled = false -- the meter-only harness does not load the minimap runtime
            assert(S.Set("minimap", "meterWindow", 4))
            assert(S.Set("damageMeter", "w3MapY", -33))
            D.M.editClosedWindow = D.windows[3]
        end
        assert(D.CloseWindow(D.windows[2]))
        if map and map.meterWindow then
            assert(map.meterWindow == 3 and c.w2MapY == -33, "minimap lost the shifted window")
            assert(D.M.editClosedWindow == D.windows[2], "collapsed state lost its window")
        end
        assert(state.edited.w2RaidRows and not state.edited.w2HideDungeon and not state.edited.w3RaidRows,
            "edited marks did not follow removed window")
        win2 = D.windows[2]
        S.Set("damageMeter", "w2Type", 6)
    end
    -- Closing the last window resets its slot to the defaults (Healing
    -- Done, Current) and stops watching it.
    assert(D.CloseWindow(win2) and c.windowCount==1 and not win2.shown and Watched()=="0:0",
        "a closed window's meter is still watched: "..Watched())
    assert(not map or not map.meterWindow or map.meterWindow == 1, "deleted minimap window remained selected")
    assert(not D.M.editClosedWindow, "a recycled slot inherited the closed state")
    if map then map.enabled = mapEnabled end
    assert(S.Set("damageMeter","windowCount",2) and win2.shown and Watched()=="0:0,2:0",
        "a reopened default window is not watched: "..Watched())
    print(("damage meter watched meters: 3 unwatched updates cost %d instructions, 0 window walks"):format(count))
end
-- No migration: a profile that stored the old default keeps it; a profile
-- without the setting gets the new default.
do
    local stored={suite={schema=1,modules={damageMeter={refreshRate=1}}}}
    S.Normalize(stored)
    assert(stored.suite.modules.damageMeter.refreshRate==1,"normalization moved a stored 1 s refresh")
    local fresh={suite={schema=1,modules={}}}
    S.Normalize(fresh)
    assert(fresh.suite.modules.damageMeter.refreshRate==1.5,"a new profile did not get the 1.5 s default")
end
do
    local c = M.config
    c.headerOutside, c.headerSelectors, c.headerHeight = true, false, 38
    D.StyleWindowLayout(win)
    assert(win.header.points[1][1] == "BOTTOMLEFT", "external header still inside the body")
    assert(win.buttons.settings.shown and win.buttons.reset.shown and not win.buttons.session.shown
        and not win.buttons.type.shown, "two-symbol header has extra selectors")
    local capacity = D.Capacity(c[D.KEYS[win.index].Height])
    c.headerOutside, c.headerSelectors = false, true
    D.StyleWindowLayout(win)
    assert(win.header.points[1][1] == "TOPLEFT" and win.buttons.session.shown and win.buttons.type.shown,
        "header setting did not restore the original layout")
    assert(capacity >= win.capacity, "external header incorrectly consumes body rows")
end
-- Recycled tooltip and breakdown rows must follow the current pet identity,
-- even when the spell ID remains unchanged across owners or sessions.
do
    api.secret = false
    combat, M.inCombat = false, false
    S.Set("damageMeter", "w1Type", 1)
    local fetchType, fetchID = C_DamageMeter.GetCombatSessionSourceFromType, C_DamageMeter.GetCombatSessionSourceFromID
    local spell = { spellID = 6603, totalAmount = 100, amountPerSecond = 10,
        creatureName = "First pet", combatSpellDetails = {} }
    local detail = { totalAmount = 100, maxAmount = 100, combatSpells = { spell } }
    local requests = {}
    local function Fetch(session, kind, guid)
        requests[#requests + 1] = { session, kind, guid }
        return detail
    end
    C_DamageMeter.GetCombatSessionSourceFromType = Fetch
    C_DamageMeter.GetCombatSessionSourceFromID = Fetch
    local sessionID = win.sessionID
    win.sessionID = nil
    D.CloseBreakdown(win, true)
    D.ShowTip(win, Row(win, 1))
    local tipRow = assert(M.tip.rows[1])
    assert(tipRow.nameText.text == "Spell6603 (First pet)", "first pet tooltip label missing")
    D.HideTip()
    spell.creatureName = "Second pet"
    D.ShowTip(win, Row(win, 2))
    assert(requests[#requests][3] ~= requests[#requests - 1][3], "pet reuse test did not switch source owner")
    assert(M.tip.rows[1] == tipRow and tipRow.nameText.text == "Spell6603 (Second pet)",
        "same-spell tooltip retained the previous owner's pet")
    D.HideTip()
    win.sessionID = 73
    spell.creatureName = "Later pet"
    D.ShowTip(win, Row(win, 1))
    assert(requests[#requests][1] == 73 and tipRow.nameText.text == "Spell6603 (Later pet)",
        "same-spell tooltip retained the previous session's pet")
    D.HideTip()
    D.OpenBreakdown(win, 1)
    local breakdownRow = assert(win.bdRows[1])
    assert(breakdownRow.nameText.text == "Spell6603 (Later pet)", "breakdown pet label missing")
    spell.creatureName = "New pet"
    D.RefreshBreakdown(win)
    assert(win.bdRows[1] == breakdownRow and breakdownRow.nameText.text == "Spell6603 (New pet)",
        "same-spell breakdown retained the previous pet")
    for _, pet in ipairs({ "", Secret("pet-name"), false }) do
        spell.creatureName = pet
        D.RefreshBreakdown(win)
        assert(breakdownRow.nameText.text == "Spell6603", "unreadable or absent pet retained the previous suffix")
    end
    spell.creatureName = nil
    D.RefreshBreakdown(win)
    assert(breakdownRow.nameText.text == "Spell6603", "nil pet retained previous suffix")
    spell.creatureName = "Returned pet"
    D.RefreshBreakdown(win)
    assert(breakdownRow.nameText.text == "Spell6603 (Returned pet)", "readable pet did not return after secret pet")
    local nameGetter, nameReads = C_Spell.GetSpellName, 0
    C_Spell.GetSpellName = function(id) nameReads = nameReads + 1 return nameGetter(id) end
    local writes, textureReads = breakdownRow.nameText.writes, spellTextureCalls
    for _ = 1, 100 do D.PaintSpell(breakdownRow, spell, detail, win.meterType, breakdownRow.class) end
    C_Spell.GetSpellName = nameGetter
    assert(nameReads == 0 and spellTextureCalls == textureReads and breakdownRow.nameText.writes == writes,
        "warm unchanged spell label performed native reads or name writes")
    D.CloseBreakdown(win, true)
    win.sessionID = sessionID
    C_DamageMeter.GetCombatSessionSourceFromType, C_DamageMeter.GetCombatSessionSourceFromID = fetchType, fetchID
end
-- Header mouseover & faded chrome zero-render: truly Hide() all header button draw regions
-- (settings, reset, session, type bars, target, sessionToggle) while keeping button anchor frames
-- shown so open dropdown menus never auto-close; also hide 0%-alpha surfaces and faded header chrome.
do
    local oldGradient, oldDirection, oldLine, oldSize = c.headerGradient, c.headerDirection, c.headerLine, c.headerBorderSize
    c.headerGradient, c.headerDirection, c.headerLine, c.headerBorderSize = 57, 5, 3, 2
    D.StyleWindow(win)
    local fill = win.headerBg
    assert(fill.surfaceBits == 5 and fill.surfaceEdges[1].shown and fill.line.shown and fill.surfaceBorder[4].shown)
    D.SyncFadedHeaderChrome(win, c, true)
    assert(not fill.surfaceEdges[1].shown and not fill.line.shown and not fill.surfaceBorder[4].shown)
    D.SyncFadedHeaderChrome(win, c, false)
    assert(fill.surfaceEdges[1].shown and fill.line.shown and fill.surfaceBorder[4].shown)
    c.headerGradient, c.headerDirection, c.headerLine, c.headerBorderSize = oldGradient, oldDirection, oldLine, oldSize
    D.StyleWindow(win)
    assert(not fill.surfaceEdges[1].shown and not fill.line.shown and not fill.surfaceBorder[4].shown)
    local prevMo, prevBgA, prevHdrA, prevSep, prevVis = c.headerMouseover, c.bgAlpha, c.headerAlpha, c.headerSeparator, c.visibility
    c.headerMouseover = true
    c.headerSeparator = true
    D.StyleWindow(win)
    assert(not win.hover and win.buttonAlpha == 0, "headerMouseover off-hover must set buttonAlpha 0")
    for kind, btn in pairs(win.buttons) do
        if btn.configuredShown then
            assert(btn.shown, "header button anchor frame must stay shown for dropdown anchoring: " .. kind)
        end
        if btn.iconScale then assert(not btn.icon.shown, kind .. " icon must be truly hidden off-hover") end
        if btn.label then assert(not btn.label.shown, kind .. " label must be truly hidden off-hover") end
        if btn.bars then
            for i = 1, #btn.bars do assert(not btn.bars[i].shown, "type bar " .. i .. " must be truly hidden off-hover") end
        end
    end
    -- Hover reveals every configured button's draw regions; leaving hides them again.
    D.HoverEnter(win.header)
    assert(win.hover and win.buttonAlpha == 1, "HoverEnter must reveal header controls")
    for kind, btn in pairs(win.buttons) do
        if btn.iconScale then assert(btn.icon.shown, kind .. " icon did not re-show on hover") end
        if btn.label then assert(btn.label.shown, kind .. " label did not re-show on hover") end
        if btn.bars then
            for i = 1, #btn.bars do assert(btn.bars[i].shown, "type bar " .. i .. " did not re-show on hover") end
        end
    end
    D.HoverLeave(win.header)
    assert(not win.hover and not win.buttons.settings.icon.shown and not win.buttons.session.label.shown
        and not win.buttons.type.bars[1].shown, "HoverLeave did not re-hide header button draw regions")
    -- 0%-alpha surfaces truly hide and re-show on non-zero.
    c.bgAlpha, c.headerAlpha = 0, 0
    D.StyleWindow(win)
    assert(not win.bg.shown and not win.headerBg.shown, "0% bgAlpha/headerAlpha must truly Hide() surface textures")
    c.bgAlpha, c.headerAlpha = prevBgA, prevHdrA
    D.StyleWindow(win)
    assert(win.bg.shown and win.headerBg.shown, "restoring non-zero bgAlpha/headerAlpha did not re-show surfaces")
    -- Faded window hides header chrome (headerBg, title, timer, separator, button visuals) and stays hidden across StyleWindow.
    c.headerMouseover = false
    c.visibility = D.VISIBILITY.MOUSEOVER
    D.StyleWindow(win)
    assert(win.faded and not win.headerBg.shown and not win.title.shown and not win.timer.shown
        and not win.header.separator.shown and not win.buttons.settings.icon.shown,
        "faded DamageMeter window must truly Hide() all header chrome and button visuals")
    D.StyleWindow(win)
    assert(not win.bg.shown and not win.headerBg.shown and not win.title.shown,
        "StyleWindow while faded must not re-show bg or header chrome")
    c.headerMouseover, c.bgAlpha, c.headerAlpha, c.headerSeparator, c.visibility = prevMo, prevBgA, prevHdrA, prevSep, prevVis
    D.StyleWindow(win)
    assert(not win.faded and win.bg.shown and win.headerBg.shown and win.title.shown and win.buttons.settings.icon.shown,
        "restoring visible window did not restore header chrome and button visuals")
end
if MSUF_DM_FEATURE_TESTS then
    MSUF_DM_FIXTURE={D=D,S=S,NS=Suite,M=M,api=api,Event=Event,RunPaint=RunPaint,RunAfters=RunAfters,elements=elements,
        Registered=Registered,Secret=Secret,Row=Row,Region=Region,Pick=Pick,
        SetCombat=function(value) combat=value end,
        SetZone=function(kind) inside=kind~="none";instanceType=kind end,
        SetInstance=function(id,difficulty) instanceID,difficultyID=id,difficulty end,
        SetGroup=function(value) grouped=value end, SetTime=function(value) now=value end,
        SetRoster=function(value) roster=value;api.roster=value end,
        GetMenu=function() return lastMenu end}
end
print("Damage meter: tile picker, dormant load, lifecycle, dedupe, event paints, visible clock, secret sinks, damage and healing targets, combat spell unit labels, breakdown rules, movers, window shifting, visibility, preview and plain-value percent passed")
