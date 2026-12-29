local root=assert(arg[1],"repository root required")
-- Threat mode of the damage meter (MSUF_Suite_DamageMeter/Threat.lua) on WoW
-- Forever: the type picker's sixth damage tile, Omen-style rows from the
-- client's own threat data (sorted, share of the tank, the pull row), a
-- restricted (secret) enemy painted through sinks only, the C-side event
-- filter, coalesced repaints and dormancy without a threat window.
-- Retail has no threat type: suite_damage_meter_contract.lua pins eleven tiles.
securecallfunction=function(callback,...) return callback(...) end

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

------------------------------------------------------------------ frames
local Region={}
Region.__index=Region
local function NewRegion(kind,parent)
    return setmetatable({kind=kind,parent=parent,shown=true,points={},scripts={},events={},unitEvents={},alpha=1,level=1,
        width=0,height=0},Region)
end
for _,name in ipairs({"SetClampedToScreen","SetMovable","SetResizable","SetDontSavePosition","SetResizeBounds","EnableMouse",
    "EnableMouseWheel","RegisterForClicks","RegisterForDrag","SetFrameStrata","SetScale","SetNormalTexture","SetHighlightTexture",
    "SetPushedTexture","SetTexCoord","SetVertexColor","SetJustifyH","SetWordWrap","SetShadowColor","SetShadowOffset",
    "SetBlendMode","SetGradient","SetDrawLayer","SetAtlas","SetTexture","StartMoving","StopMovingOrSizing"}) do
    Region[name]=function() end
end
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
function Region:GetEffectiveScale() return 1 end
function Region:SetAlpha(alpha) self.alpha=alpha end
function Region:GetAlpha() return self.alpha end
function Region:SetFrameLevel(level) self.level=level end
function Region:GetFrameLevel() return self.level end
function Region:IsMouseOver() return false end
function Region:CreateTexture() return NewRegion("Texture",self) end
function Region:CreateFontString() return NewRegion("FontString",self) end
function Region:RegisterEvent(event) self.events[event]=true end
function Region:RegisterUnitEvent(event,...) self.events[event]=true;self.unitEvents[event]={...} end
function Region:UnregisterEvent(event) self.events[event]=nil;self.unitEvents[event]=nil end
function Region:UnregisterAllEvents() self.events={} end
function Region:SetStatusBarColor(r,g,b,a) self.color={r,g,b,a} end
function Region:SetStatusBarTexture() self.statusTexture=NewRegion("Texture",self) end
function Region:GetStatusBarTexture() return self.statusTexture end
function Region:SetMinMaxValues(low,high) self.min,self.max=low,high end
function Region:SetValue(value) self.value=value end
function Region:SetColorTexture(r,g,b,a) self.color={r,g,b,a} end
function Region:SetFont(path,size,flags) self.font={path,size,flags};return true end
-- Every font file here is loaded: it measures at FontBridge.lua's first look.
function Region:GetStringWidth() return 80 end
function Region:SetTextColor(r,g,b) self.textColor={r,g,b} end
function Region:SetText(text) self.text=text end
function Region:SetFormattedText(format,...)
    local args,secret={...},false
    for i=1,select("#",...) do if IsSecret(args[i]) then secret=true end end
    if secret then self.text={format=format,args=args} else self.text=string.format(format,...) end
end
CreateFrame=function(kind,_,parent) return NewRegion(kind,parent) end
CreateColor=function(r,g,b,a) return {r,g,b,a} end
MSUF_ApplyFontScaleAnimationMode=function() end

------------------------------------------------------------------ client
local combat,now=false,100
InCombatLockdown=function() return combat end
GetTime=function() return now end
SlashCmdList={}
MSUFSuite={}
-- The host's client model: WoW Forever.
MSUF_NS={Client={Family="Mainline",Flavor="Mainline",IsForever=true,SupportsEvent=function() return true end}}
IsInInstance=function() return false,"none" end
IsInGroup=function() return true end
UnitGUID=function(unit) return unit=="player" and "Player-1" or nil end
GetRealmName=function() return "Realm" end
GetNormalizedRealmName=function() return "Realm" end
C_AddOns={IsAddOnLoaded=function() return false end}
Ambiguate=function(name) if IsSecret(name) then return Secret() end;return (name:gsub("%-.*$","")) end
AbbreviateNumbers=function(value)
    if IsSecret(value) then return Secret() end
    if value>=1e4 then return tostring(math.floor(value/1e3)).."K" end
    if value>=1e3 then return tostring(math.floor(value/1e2)/10).."K" end
    return tostring(value)
end
RAID_CLASS_COLORS={WARRIOR={r=.78,g=.61,b=.43},MAGE={r=.25,g=.78,b=.92},PRIEST={r=1,g=1,b=1}}
CLASS_ICON_TCOORDS={WARRIOR={0,.25,0,.25},MAGE={.25,.5,0,.25},PRIEST={.5,.75,.25,.5}}
LOCALIZED_CLASS_NAMES_MALE={}
Enum={DamageMeterType={DamageDone=0,Dps=1,HealingDone=2,Hps=3,Absorbs=4,Interrupts=5,Dispels=6,DamageTaken=7,
    AvoidableDamageTaken=8,Deaths=9,EnemyDamageTaken=10},DamageMeterSessionType={Overall=0,Current=1,Expired=2},
    AddOnRestrictionState={Inactive=0,Activating=1,Active=2}}
YES,NO="Yes","No"
local cvars={damageMeterEnabled="1"}
C_CVar={GetCVar=function(key) return cvars[key] end,SetCVar=function(key,value) cvars[key]=tostring(value) end}
C_Texture={GetAtlasInfo=function() return {} end}
C_Spell={GetSpellName=function() return "Spell" end,GetSpellTexture=function() return 1 end}
local afters={}
C_Timer={NewTimer=function() return {Cancel=function() end} end,After=function(delay,callback) afters[#afters+1]={delay=delay,callback=callback} end}
UIParent=NewRegion("Frame");UIParent:SetSize(1920,1080)
GetPhysicalScreenSize=function() return 1920,768 end
GetCursorPosition=function() return 700,500 end
GameTooltip=NewRegion("Frame")
function GameTooltip:SetOwner(owner) self.owner=owner end
function GameTooltip:GetOwner() return self.owner end
dofile(root.."/tools/tests/suite_test_support.lua").StaticPopups()
MenuUtil={CreateContextMenu=function() end}
MSUF_EditModeAPI={RegisterElement=function() return true end,RefreshOwner=function() end,UnregisterOwner=function() end}
MSUF_EM2={ExternalElements={GetRecord=function() return {isEnabled=function() return true end} end}}
local meterFetches=0
C_DamageMeter={
    GetCombatSessionFromType=function() meterFetches=meterFetches+1;return {combatSources={},maxAmount=0,totalAmount=0} end,
    GetCombatSessionFromID=function() meterFetches=meterFetches+1;return {combatSources={},maxAmount=0,totalAmount=0} end,
    GetSessionDurationSeconds=function() return 42 end,
    GetAvailableCombatSessions=function() return {} end,
    IsDamageMeterAvailable=function() return true,"" end,
    ResetAllCombatSessions=function() end,
}

------------------------------------------------------------------ group and threat
-- A party: the player (mage), the tank (party1) and a healer (party2), and a
-- hostile target. Each unit's threat: { isTanking, status, scaled, raw, threat }.
local units={player=true,party1=true,party2=true,target=true}
local names={player="Me",party1="Tank-Realm",party2="Healer"}
local classes={player="MAGE",party1="WARRIOR",party2="PRIEST"}
local hostile,friendlyTarget,targetName={target=true},false,"Hogger"
local threats={player={false,1,80,96,48000},party1={true,3,100,100,50000},party2={false,0,30,40,20000}}
local reads=0
UnitExists=function(unit) return units[unit]==true end
UnitCanAttack=function(_,unit) return hostile[unit]==true end
UnitCanAssist=function(_,unit) return unit=="target" and friendlyTarget end
UnitIsUnit=function(a,b) return a==b or (a=="nameplate3" and b=="targettarget") end
UnitName=function(unit) return unit=="target" and targetName or names[unit] end
GetUnitName=function(unit) return names[unit] end
UnitClass=function(unit) return classes[unit],classes[unit] end
IsInRaid=function() return false end
GetNumGroupMembers=function() return 3 end
UnitDetailedThreatSituation=function(unit,enemy)
    assert(enemy=="target" or enemy=="targettarget","threat read for an unexpected enemy: "..tostring(enemy))
    reads=reads+1
    local entry=threats[unit]
    if not entry then return end
    return entry[1],entry[2],entry[3],entry[4],entry[5]
end
local formatted=0
C_StringUtil={
    TruncateWhenZero=function(value) formatted=formatted+1;return IsSecret(value) and Secret() or tostring(math.floor(value)) end,
    WrapString=function(infix) return infix end,
}

------------------------------------------------------------------ load
local Suite=MSUFSuite
local Support=dofile(root.."/tools/tests/suite_test_support.lua")
Support.Load(root,"MSUF_Suite",Suite,"Core/GlowBorder.lua")
assert(Suite.Database.Initialize(nil))
Suite.Suite.Normalize(Suite.DB)
GameFontHighlightSmall={GetFont=function() return "Fonts\\FRIZQT__.TTF",12,"" end}
local private={}
for _,file in ipairs({"Surfaces","Runtime","Timers","EditMode","Dialogs","MicroMenu"}) do
    assert(loadfile(dofile(root .. "/tools/tests/runtime_files.lua")(root, file)..".lua"))("MSUF_Suite_Modules",private)
end
for _,file in ipairs(Support.TocFiles(root,"MSUF_Suite_DamageMeter")) do
    if file~="Bootstrap.lua" then assert(loadfile(root.."/MSUF_Suite_DamageMeter/"..file))("MSUF_Suite_DamageMeter",private) end
end
local S,D=Suite.Suite,private.DamageMeter
local M=S.instances.damageMeter
Suite.Client.AddOnEnabled=function() return true end
assert(Suite.Client.isForever,"the test client is not WoW Forever")
local labels=Suite.DamageMeterTypeLabels
assert(#labels==12 and labels[12]=="Threat" and D.THREAT==11,"WoW Forever lacks the threat meter type after Blizzard's")

-- The session event lives on the context's direct frame (options.direct,
-- Runtime.lua); every other event on the routing frame.
local function Frame(name)
    local direct=M.context and M.context.directFrame
    if name and direct and direct.events[name] then return direct end
    return M.context and M.context.frame
end
local function Registered(name) return Frame(name)~=nil and Frame(name).events[name]==true end
local function Event(name,...)
    assert(Registered(name),"event not registered: "..name)
    Frame(name).scripts.OnEvent(Frame(name),name,...)
end
local function RunThreatPaint()
    local job,list,ran=D.threatJob,afters,0
    afters={}
    for _,entry in ipairs(list) do
        if entry.callback==job.tick then entry.callback();ran=ran+1 else afters[#afters+1]=entry end
    end
    return ran
end
local function Text(row) return row.valueText.text end

------------------------------------------------------------------ enable: no threat work without a threat window
S.started=true
local c=S.Config("damageMeter")
c.windowCount=1
c.enabled=false
S.Apply("damageMeter")
assert(S.Set("damageMeter","enabled",true))
local win=assert(D.windows[1])
assert(win.shown and win.meterType==0,"the first window does not show damage")
assert(not Registered("UNIT_THREAT_LIST_UPDATE") and not Registered("PLAYER_TARGET_CHANGED") and not Registered("UNIT_PET")
    and reads==0,"threat listens or reads without a threat window")

------------------------------------------------------------------ the picker's sixth damage tile
D.OpenTypeMenu(win,win.header)
local panel=assert(D.typePanel)
local tile=assert(panel.buttons[D.THREAT],"the type picker has no threat tile")
local damageTile=assert(panel.buttons[Enum.DamageMeterType.EnemyDamageTaken])
assert(tile.label.text=="Threat" and tile.points[1][5]==damageTile.points[1][5]
    and tile.points[1][4]~=damageTile.points[1][4],"threat is not the sixth tile beside Enemy damage taken")
local fetches=meterFetches
tile.scripts.OnClick(tile)
assert(win.meterType==D.THREAT and not panel.shown,"picking threat did not switch the window")
assert(c.w1Type==12,"the threat pick was not saved")
assert(meterFetches==fetches,"a threat window fetched a damage meter session")
assert(Registered("UNIT_THREAT_LIST_UPDATE") and Frame().unitEvents.UNIT_THREAT_LIST_UPDATE[1]=="target",
    "the threat list is not filtered to the target in C")
assert(Registered("PLAYER_TARGET_CHANGED") and Frame().unitEvents.UNIT_TARGET[1]=="target" and Registered("UNIT_PET")
    and Registered("GROUP_ROSTER_UPDATE"),"threat window lacks its target, pet or roster events")

------------------------------------------------------------------ Omen rows from plain values
assert(win.title.text=="Threat - Hogger","the title does not name the watched enemy: "..tostring(win.title.text))
local rows={}
for slot=1,4 do rows[slot]=assert(win.rows[slot],"threat row "..slot.." missing") end
-- Pull threshold: the player's 48000 threat is 80% of it, 60000; 120% of the tank's 50000.
assert(rows[1].nameText.text=="Pull aggro" and rows[1].bar.value==60000 and rows[1].bar.color[1]>.8 and rows[1].bar.color[2]<.3,
    "the red pull row is not on top at the player's pull threshold")
assert(rows[2].nameText.text=="Tank" and rows[3].nameText.text=="Me" and rows[4].nameText.text=="Healer",
    "threat rows are not sorted highest first")
assert(rows[2].bar.max==60000 and rows[2].bar.value==50000,"bars do not scale to the highest value")
assert(Text(rows[1])=="120% (60K)" and Text(rows[2])=="100% (50K)" and Text(rows[3])=="96% (48K)" and Text(rows[4])=="40% (20K)",
    "values are not the share of the tank with the threat points: "..tostring(Text(rows[3])))
assert(rows[3].bar.color[1]==RAID_CLASS_COLORS.MAGE.r,"class colors are not kept")
assert(rows[1].rankText.text=="" and rows[2].rankText.text=="1." and rows[3].rankText.text=="2." and rows[4].rankText.text=="3.",
    "rank numbers do not count the members only")
-- The text switches do not hide the pull threshold, bar fill or independent rank.
do
    local row = rows[2]
    local function Unexpected() error("hidden threat text was painted") end
    local write, formatted, name = row.valueText.SetText, row.valueText.SetFormattedText, row.nameText.SetText
    row.valueText.SetText, row.valueText.SetFormattedText, row.nameText.SetText = Unexpected, Unexpected, Unexpected
    assert(S.SetMany("damageMeter", {showNames=false,showValues=false}))
    assert(row.bar.value == 50000 and row.rank == -1 and rows[1].bar.color[1] > .8, "hiding text changed threat bars or ranks")
    row.valueText.SetText, row.valueText.SetFormattedText, row.nameText.SetText = write, formatted, name
    assert(S.SetMany("damageMeter", {showNames=true,showValues=true}))
    assert(row.nameText.text=="Tank" and row.mP==100, "threat text did not refresh immediately")
end
-- A threat-only meter has no damage meter data to hear.
assert(not Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED") and not Registered("ENCOUNTER_START"),
    "a threat-only window keeps the damage meter's data events")

-- Threat changes coalesce into one paint per tick; an unrelated unit is
-- filtered out in C and never reaches the handler.
threats.player={false,1,90,104,52000}
reads=0
Event("UNIT_THREAT_LIST_UPDATE","target")
Event("UNIT_THREAT_LIST_UPDATE","target")
assert(reads==0,"threat was read before the coalesced paint")
assert(RunThreatPaint()==1 and reads==3,"two threat events did not coalesce into one paint of the three members")
assert(rows[2].nameText.text=="Me" and Text(rows[2])=="104% (52K)","the repaint did not re-sort")
local clicked=false
D.OpenBreakdown=function() clicked=true end
rows[2].scripts.OnClick(rows[2],"LeftButton")
assert(not clicked and not win.bd.open,"a threat row opened a breakdown")

-- Tanking: no pull row.
threats.player,threats.party1={true,3,100,147,53000},{false,1,85,94,50000}
Event("UNIT_THREAT_LIST_UPDATE","target")
RunThreatPaint()
assert(rows[1].nameText.text=="Me" and Text(rows[1])=="100% (53K)" and rows[4].shown==false,
    "taunting must set the tank share to 100% and remove the pull row")

-- A tank outside the group: the pull row's share still follows the player's
-- own numbers (96% of the tank at 80% of the pull threshold is 120%).
threats.player,threats.party1={false,1,80,96,48000},nil
Event("UNIT_THREAT_LIST_UPDATE","target")
RunThreatPaint()
assert(rows[1].nameText.text=="Pull aggro" and Text(rows[1])=="120% (60K)",
    "the pull row's share depends on the tank being listed: "..tostring(Text(rows[1])))
threats.party1={true,3,100,100,50000}

-- Roster changes coalesce: the next paint rebuilds the roster once.
local classReads=0
local unitClass=UnitClass
UnitClass=function(unit) classReads=classReads+1;return unitClass(unit) end
Event("GROUP_ROSTER_UPDATE")
Event("UNIT_PET","party1")
Event("GROUP_ROSTER_UPDATE")
assert(classReads==0,"a roster event rebuilt the roster before the paint")
RunThreatPaint()
assert(classReads==3,"a burst of roster events did not coalesce into one rebuild: "..classReads)
UnitClass=unitClass
threats.player={true,3,100,100,53000}
Event("UNIT_THREAT_LIST_UPDATE","target")
RunThreatPaint()

-- A hostile target's own target never matters.
Event("UNIT_TARGET","target")
assert(RunThreatPaint()==0,"the hostile target's target change repainted the threat list")

-- Two threat windows share one read of the threat list per paint.
assert(S.Set("damageMeter","windowCount",2) and S.Set("damageMeter","w2Type",12))
local second=assert(D.windows[2])
assert(second.shown and second.meterType==D.THREAT and second.title.text=="Threat - Hogger",
    "the second threat window lacks its type or the enemy's name")
RunThreatPaint()
reads=0
Event("UNIT_THREAT_LIST_UPDATE","target")
assert(RunThreatPaint()==1 and reads==3 and rawequal(second.session,win.session),
    "two threat windows read the threat list twice")
-- The options page's sample fight (Preview.lua) on threat windows: a window on it fetches the
-- sample, a due tick moves it and a threat list update leaves it alone; beside a live threat
-- window neither borrows the other's session; the end puts the live threat list back.
do
    local draft = {}
    for key, value in pairs(S.Config("damageMeter")) do draft[key] = value end
    draft.markSelf = true
    local parent = CreateFrame("Frame",nil,UIParent)
    local menu = assert(S.DamageMeterDrawMenuPreview(parent,1,false,nil,draft,"w1Type"))
    assert(menu.meterType == D.THREAT and menu.rows[3].marked, "missing own row in the threat draft")
    menu = assert(S.DamageMeterDrawMenuPreview(parent,1))
    assert(S.DamageMeterPreview(true) and rawequal(D.FetchSession(win),D.previewSample)
        and rawequal(win.session,D.previewSample) and rawequal(second.session,D.previewSample),
        "a threat window on All windows did not fetch the sample fight")
    local still=Text(rows[1])
    S.DamageMeterTickMenuPreview(menu,105,10)
    local moved=Text(rows[1])
    assert(moved~=still and Text(second.rows[1])==moved,"a due tick did not move the threat sample")
    reads=0
    Event("UNIT_THREAT_LIST_UPDATE","target")
    RunThreatPaint()
    assert(reads==0 and rawequal(win.session,D.previewSample) and Text(rows[1])==moved,
        "a threat list update overwrote the sample")
    assert(S.DamageMeterPreview(2) and not D.IsSample(win.session) and rawequal(second.session,D.previewSample),
        "Window 2 alone did not split the live and the sampled threat window")
    Event("UNIT_THREAT_LIST_UPDATE","target")
    RunThreatPaint()
    assert(not D.IsSample(win.session) and rows[1].nameText.text=="Me" and rawequal(second.session,D.previewSample),
        "a threat list update gave one window the other's session")
    assert(S.DamageMeterPreview(false) and not D.IsSample(second.session) and second.rows[1].nameText.text=="Me",
        "the end of the sample did not put the live threat list back")
end
-- A damage window beside the threat window hears its data again.
assert(S.Set("damageMeter","w2Type",1))
assert(Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED") and Registered("UNIT_THREAT_LIST_UPDATE"),
    "a damage window beside a threat window lost its data or threat events")
do
    -- The first window remains a live threat meter. The second decides whether
    -- current-session and data updates have a consumer, in a single visit.
    local windows, visits = D.windows, 0
    D.windows = setmetatable({}, { __index = function(_, index)
        if index == 2 then visits = visits + 1 end
        return windows[index]
    end })
    local function CheckEvents(shown, faded, data, current)
        second.shown, second.faded, visits = shown, faded, 0
        D.UpdateEvents()
        assert(visits == 1 and M.dataVisible == data and Registered("UNIT_THREAT_LIST_UPDATE")
            and not not Registered("DAMAGE_METER_COMBAT_SESSION_UPDATED") == data
            and not not Registered("DAMAGE_METER_CURRENT_SESSION_UPDATED") == current,
            "meter visibility repeated a window read or changed its subscriptions")
    end
    local wasShown, wasFaded = second.shown, second.faded
    CheckEvents(true, false, true, true)
    CheckEvents(true, true, false, true)
    CheckEvents(false, false, false, false)
    CheckEvents(wasShown, wasFaded, true, true)
    D.windows = windows
end
do
    -- A waiting damage meter needs the party snapshot without repainting the visible threat window.
    local instance, guid, classBase, saved = IsInInstance, UnitGUID, UnitClassBase, {}
    for _, key in ipairs({ "w1LoadVisibility", "w2LoadVisibility", "w2Type", "w2CombatType", "w2WipeType", "w2Session", "combatDetails" }) do
        saved[key] = c[key]
    end
    IsInInstance = function() return true, "party" end
    UnitGUID = function(unit) if classes[unit] then return "Player-" .. unit end end
    UnitClassBase = function(unit) return classes[unit] end
    assert(S.Set("damageMeter", "w2LoadVisibility", 5) and second.faded)
    for _, pick in ipairs({ 2, 3 }) do
        local before = meterFetches
        assert(S.SetMany("damageMeter", { w1LoadVisibility = 2, w2LoadVisibility = 3, w2Type = 3,
            w2CombatType = pick, combatDetails = true }))
        assert(win.shown and win.meterType == D.THREAT and not second.shown and not win.dirty and not D.paintJob.pending)
        assert(meterFetches == before + 1, "styling a waiting window duplicated the party snapshot")
        local fetched, threatReads = meterFetches, reads
        Event("ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
        assert(meterFetches == fetched + 1 and not win.dirty and not D.paintJob.pending and reads == threatReads,
            "a party snapshot repainted the threat window")
    end
    -- A visible threat meter can become damage on the pull, including when a wipe overlay ends.
    local fetch, snapshots, locked = C_DamageMeter.GetCombatSessionFromType, 0, false
    local known = { combatSources = { { classFilename = "WARRIOR", sourceGUID = "Player-party1", specIconID = 132355 } } }
    local restricted = { classFilename = "WARRIOR", sourceGUID = Secret(), specIconID = Secret() }
    C_DamageMeter.GetCombatSessionFromType = function(session, kind)
        if session == D.OVERALL and kind == D.TYPE.DamageDone and not M.inCombat then
            snapshots = snapshots + 1
            return locked and { combatSources = { restricted } } or known
        end
        return fetch(session, kind)
    end
    -- The second threat window prepares damage only while grouped.
    do
        local inGroup, grouped, condition = IsInGroup, false, c.w2GroupCondition
        IsInGroup = function() return grouped end
        assert(S.SetMany("damageMeter", { w2LoadVisibility = 2, w2GroupCondition = Suite.DamageMeterGroupCondition.GROUP,
            w2Type = 12, w2CombatType = 2, w2WipeType = 1 }))
        assert(M.threatOn and not second.shown and not M.prepareParty)
        local before, threatReads = snapshots, reads
        grouped = true
        Event("GROUP_ROSTER_UPDATE")
        assert(second.shown and second.meterType == D.THREAT and M.prepareParty and D.HasIdentities())
        assert(snapshots == before + 1 and reads == threatReads, "joining did not prepare exactly one damage snapshot")
        grouped = false
        Event("GROUP_ROSTER_UPDATE")
        assert(M.threatOn and not second.shown and not M.prepareParty and not D.HasIdentities())
        assert(snapshots == before + 1 and reads == threatReads, "leaving reread the party or painted threat immediately")
        assert(RunThreatPaint() == 1 and reads > threatReads, "roster changes failed to share the pending threat paint")
        IsInGroup = inGroup
        assert(S.Set("damageMeter", "w2GroupCondition", condition))
    end
    for _, mode in ipairs({
        { 1, 1, 13, locked = true }, { 12, 2, 1 }, { 1, 1, 13 }, { 1, 1, 13, late = true },
        { 1, 1, 13, locked = true, tick = true }, { 1, 1, 13, locked = true, tick = true, late = true },
        { 1, 1, 13, locked = true, tick = true, conflict = "double" },
        { 1, 1, 13, locked = true, tick = true, conflict = "foreign" },
        { 1, 1, 13, edit = 1 }, { 1, 1, 13, late = true, edit = 4 },
    }) do
        assert(S.SetMany("damageMeter", { w2LoadVisibility = 2, w2Session = 1, w2Type = mode[1],
            w2CombatType = mode[2], w2WipeType = mode[3] }))
        for pull = 1, 2 do
            Event("PLAYER_REGEN_DISABLED")
            combat = true
            local expected = (pull == 1 or not mode.conflict) and "Player-party1" or nil
            assert(second.meterType == D.TYPE.DamageDone and D.Identity(restricted, second) == expected,
                "wrong party identity after the threat window switched to damage")
            local wipe = pull == 1 and mode[3] > 1
            if wipe and not mode.late then Event("ENCOUNTER_END", 1, "Boss", 16, 5, 0) end
            combat = false
            locked = mode.locked and pull == 1
            local held = snapshots
            Event("PLAYER_REGEN_ENABLED")
            assert(locked or snapshots == held, "combat end reread a verified party")
            if wipe and mode.late then Event("ENCOUNTER_END", 1, "Boss", 16, 5, 0) end
            if pull == 1 then assert(second.meterType == D.THREAT and second.shown) end
            if locked and mode.tick then
                assert(D.lateJob.pending)
                local original = known.combatSources
                if mode.conflict then
                    local other = { classFilename = "WARRIOR", sourceGUID = "Player-Other", specIconID = 132355 }
                    known.combatSources = mode.conflict == "double" and { original[1], other } or { other }
                    locked = false
                end
                D.lateJob.tick()
                known.combatSources = original
                assert(snapshots == held + 1 and D.HasIdentities() == not mode.conflict, "wrong late wipe identity")
            elseif not locked and D.lateJob.pending then D.lateJob.tick() end
            if wipe and mode.edit then
                assert(S.Set("damageMeter", "w2WipeType", mode.edit))
                assert(second.meterType == D.THREAT and Registered("ADDON_RESTRICTION_STATE_CHANGED"),
                    "changing the next wipe pick dropped the active threat overlay's party snapshot")
            end
        end
    end
    -- A configured wipe pick does not change the live damage meter until a wipe occurs.
    assert(S.SetMany("damageMeter", { w2LoadVisibility = 2, w2Type = 1, w2CombatType = 1, w2WipeType = 13 }))
    local beforeRegen = snapshots
    Event("PLAYER_REGEN_DISABLED")
    Event("PLAYER_REGEN_ENABLED")
    assert(second.meterType == D.TYPE.DamageDone and snapshots == beforeRegen, "an unused wipe pick read the party at regen")
    assert(D.lateJob.pending)
    D.lateJob.tick()
    assert(snapshots == beforeRegen + 1, "expected exactly one late party snapshot without a wipe")
    for _, mode in ipairs({ { 2, 1 }, { 2, 4 }, { 4, 2 } }) do
        local before = snapshots
        assert(S.SetMany("damageMeter", { w2LoadVisibility = mode[1], w2Type = 12, w2CombatType = mode[2], w2WipeType = 1 }))
        assert(second.shown and snapshots == before and not Registered("ADDON_RESTRICTION_STATE_CHANGED"),
            "a threat window without a damage pull requested party data")
    end
    -- Revealing threat and hiding the other window must not expose its new damage type mid-refresh.
    for _, batch in ipairs({ false, true }) do
        assert(S.SetMany("damageMeter", { w1LoadVisibility = 5, w2LoadVisibility = 2, w2Type = 12, w2CombatType = 1 }))
        assert(win.shown and win.faded and win.meterType == D.THREAT)
        assert(second.shown and not second.faded and second.meterType == D.THREAT)
        assert(not M.dataVisible and not D.HasIdentities() and not Registered("ADDON_RESTRICTION_STATE_CHANGED"))
        local before = snapshots
        if batch then
            assert(S.SetMany("damageMeter", { w1LoadVisibility = 2, w2LoadVisibility = 6, w2Type = 1 }))
        else
            assert(S.Set("damageMeter", "w1LoadVisibility", 2))
            assert(S.SetMany("damageMeter", { w2LoadVisibility = 6, w2Type = 1 }))
        end
        assert(win.shown and not win.faded and M.threatOn and not second.shown and second.meterType == D.TYPE.DamageDone)
        assert(not M.meterShown and not M.prepareParty and not M.dataVisible)
        assert(snapshots == before, "a hidden damage window read Overall during the threat switch")
        assert(not D.HasIdentities() and not Registered("ADDON_RESTRICTION_STATE_CHANGED"),
            "the threat switch retained a party snapshot or release watch")
    end
    -- A faded threat window can outlive the target required by a waiting damage window.
    local oldTarget, oldRequirement = units.target, c.w2RequireTarget
    assert(S.SetMany("damageMeter", { w1LoadVisibility = 5, w2LoadVisibility = 3, w2RequireTarget = true,
        w2Type = 1, w2CombatType = 1, w2WipeType = 1 }))
    assert(win.faded and not second.shown and D.Identity(restricted, second) == "Player-party1")
    -- Fill every class. A partial party would read Overall on target return and mask the missed release.
    do
        local original = known.combatSources
        local healer = { classFilename = "PRIEST", sourceGUID = Secret(), specIconID = Secret() }
        known.combatSources = { original[1], { classFilename = "MAGE", sourceGUID = "Player-player" },
            { classFilename = "PRIEST", sourceGUID = "Player-party2" } }
        for _, visibility in ipairs({ 2, 5 }) do
            assert(S.Set("damageMeter", "w1LoadVisibility", visibility))
            Event("GROUP_ROSTER_UPDATE")
            Event("PLAYER_REGEN_DISABLED")
            combat = true
            assert(D.Identity(restricted, second) == "Player-party1")
            combat = false
            Event("PLAYER_REGEN_ENABLED")
            known.combatSources[1] = restricted
            D.lateJob.tick()
            assert(D.Identity(restricted, second) == "Player-party1" and not D.lateJob.pending)
            local before = snapshots
            units.target = false
            Event("PLAYER_TARGET_CHANGED")
            assert(not M.prepareParty and D.HasIdentities())
            known.combatSources[1] = { classFilename = "WARRIOR", sourceGUID = "Player-Other" }
            if Registered("ADDON_RESTRICTION_STATE_CHANGED") then
                Event("ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
            end
            assert(snapshots == before and not Registered("ADDON_RESTRICTION_STATE_CHANGED"))
            local early = visibility == 2
            assert(Registered("GROUP_ROSTER_UPDATE") == early, "release changed the live threat watch")
            if early then
                units.target = true
                Event("PLAYER_TARGET_CHANGED")
            end
            locked = true
            Event("PLAYER_REGEN_DISABLED")
            combat = true
            if not early then
                units.target = true
                Event("PLAYER_TARGET_CHANGED")
            end
            assert(second.shown and D.Identity(restricted, second) == nil, "missed release kept the old tank")
            assert(snapshots == before + (early and 1 or 0))
            assert(D.Identity(healer, second) == (early and "Player-party2" or nil))
            combat, locked = false, false
            known.combatSources[1] = original[1]
            Event("PLAYER_REGEN_ENABLED")
            D.lateJob.tick()
        end
        known.combatSources = original
    end
    -- Removing the last damage consumer must not leave the faded threat window watching a party.
    for _, disabled in ipairs({ { w2LoadVisibility = 6 }, { w2Type = 3 }, { windowCount = 1 } }) do
        local before = snapshots
        assert(S.SetMany("damageMeter", disabled))
        assert(win.faded and not M.prepareParty and not D.HasIdentities() and snapshots == before)
        assert(not Registered("GROUP_ROSTER_UPDATE") and not Registered("ADDON_RESTRICTION_STATE_CHANGED"))
        assert(S.SetMany("damageMeter", { windowCount = 2, w2LoadVisibility = 3, w2Type = 1 }))
        assert(M.prepareParty and D.Identity(restricted, second) == "Player-party1")
    end
    units.target = false
    Event("PLAYER_TARGET_CHANGED")
    assert(Registered("GROUP_ROSTER_UPDATE"), "target loss left a verified party unwatched")
    locked, units.target = true, true
    Event("PLAYER_TARGET_CHANGED")
    assert(D.Identity(restricted, second) == "Player-party1", "target return lost the same tank")
    units.target = false
    Event("PLAYER_TARGET_CHANGED")
    local tank = known.combatSources[1]
    tank.sourceGUID = "Player-Replacement"
    UnitGUID = function(unit)
        if unit == "party1" then return tank.sourceGUID end
        if classes[unit] then return "Player-" .. unit end
    end
    Event("GROUP_ROSTER_UPDATE")
    assert(not Registered("GROUP_ROSTER_UPDATE") and not Registered("ADDON_RESTRICTION_STATE_CHANGED"),
        "discarded party kept an identity watch")
    units.target = true
    Event("PLAYER_TARGET_CHANGED")
    assert(D.Identity(restricted, second) == nil, "the replacement tank inherited the old GUID")
    locked = false
    Event("ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
    assert(D.Identity(restricted, second) == tank.sourceGUID, "the new party did not recover")
    units.target = oldTarget
    assert(S.SetMany("damageMeter", { w1LoadVisibility = 2, w2RequireTarget = oldRequirement, combatDetails = false }))
    local lookups, calls, pull = 0, 0, D.PullMeter
    D.PullMeter = function(window) calls = calls + 1 return pull(window) end
    IsInInstance = function() lookups = lookups + 1 return true, "party" end
    friendlyTarget, hostile, units.targettarget = true, { targettarget = true }, true
    Event("PLAYER_TARGET_CHANGED")
    friendlyTarget, hostile, units.targettarget = false, { target = true }, false
    Event("PLAYER_TARGET_CHANGED")
    assert(lookups == 0, "disabled details queried the instance on a threat filter change")
    assert(calls == 0, "disabled details scanned the next pull on a threat filter change")
    assert(S.Set("damageMeter", "combatDetails", true) and calls > 0)
    D.PullMeter = pull
    C_DamageMeter.GetCombatSessionFromType = fetch
    IsInInstance, UnitGUID, UnitClassBase = instance, guid, classBase
    assert(S.SetMany("damageMeter", saved))
end
assert(S.Set("damageMeter","windowCount",1))

------------------------------------------------------------------ restricted (secret) enemy: sinks only, roster order
threats.player={Secret(),Secret(),Secret(),Secret(),Secret()}
threats.party1={Secret(),Secret(),Secret(),Secret(),Secret()}
threats.party2={Secret(),Secret(),Secret(),Secret(),Secret()}
formatted=0
Event("UNIT_THREAT_LIST_UPDATE","target")
RunThreatPaint()
assert(rows[1].nameText.text=="Me" and rows[2].nameText.text=="Tank" and rows[3].nameText.text=="Healer" and rows[4].shown==false,
    "restricted threat was sorted or got a pull row")
assert(rows[1].bar.max==100 and IsSecret(rows[1].bar.value),"restricted bars do not take the share of the tank as is")
assert(type(Text(rows[1]))=="table" and Text(rows[1]).format=="%s (%s)" and formatted==3,
    "restricted values did not go through the C formatters")
assert(rows[1].rankText.text=="" and rows[2].rankText.text=="","an unsorted restricted list got rank numbers")

------------------------------------------------------------------ a friendly target's enemy
threats={player={false,1,50,50,10000},party1={true,3,100,100,20000}}
units.targettarget,friendlyTarget,hostile=true,true,{targettarget=true}
Event("PLAYER_TARGET_CHANGED")
assert(Registered("UNIT_THREAT_LIST_UPDATE") and Frame().unitEvents.UNIT_THREAT_LIST_UPDATE==nil,
    "the threat list stayed filtered to a friendly target")
assert(win.title.text=="Threat","a friendly target's enemy name was guessed")
RunThreatPaint()
reads=0
Event("UNIT_THREAT_LIST_UPDATE","nameplate7")
assert(RunThreatPaint()==0,"another enemy's threat list repainted")
Event("UNIT_THREAT_LIST_UPDATE","nameplate3")
assert(RunThreatPaint()==1 and reads>0,"the watched enemy's threat list did not repaint")
local originalIsUnit=UnitIsUnit
for _, unreadable in ipairs({false,true}) do
    UnitIsUnit=function() if unreadable then return Secret() end end
    reads=0
    Event("UNIT_THREAT_LIST_UPDATE","nameplate3")
    Event("UNIT_THREAT_LIST_UPDATE","nameplate7")
    assert(RunThreatPaint()==1 and reads>0,"unknown compound identity lost or duplicated a coalesced repaint")
end
UnitIsUnit=originalIsUnit

------------------------------------------------------------------ pull warning sound
-- One sound each time the player's share of the pull threshold climbs to the set level; it re-arms below it,
-- while tanking and on a new target. A restricted enemy uses the threat state instead (1: above the tank).
SOUNDKIT={RAID_WARNING=8959}
local sounds,status={},0
PlaySound=function(kit,channel) sounds[#sounds+1]=kit..":"..channel end
UnitThreatSituation=function(unit,enemy)
    assert(unit=="player" and enemy=="target","the threat state was read for "..tostring(unit).." on "..tostring(enemy))
    return status
end
units.targettarget,friendlyTarget,hostile=nil,false,{target=true}
Event("PLAYER_TARGET_CHANGED")
local function PaintAt(scaled)
    threats={player={false,1,scaled,scaled,scaled*100},party1={true,3,100,100,20000}}
    Event("UNIT_THREAT_LIST_UPDATE","target")
    RunThreatPaint()
end
PaintAt(95)
assert(#sounds==0,"the pull warning played while switched off")
PaintAt(50)
assert(S.Set("damageMeter","threatWarning",true) and c.threatWarningAt==90,"the pull warning did not switch on at 90%")
PaintAt(85)
assert(#sounds==0,"the pull warning played below its level")
PaintAt(90)
assert(#sounds==1 and sounds[1]=="8959:Master","the pull warning did not play the raid warning on Master at its level")
PaintAt(97)
assert(#sounds==1,"the pull warning repeated while the player stayed above its level")
PaintAt(60)
PaintAt(92)
assert(#sounds==2,"the pull warning did not re-arm below its level")
threats.player={true,3,100,100,30000}
Event("UNIT_THREAT_LIST_UPDATE","target")
RunThreatPaint()
PaintAt(95)
assert(#sounds==3,"the pull warning did not re-arm while the player tanked")
Event("PLAYER_TARGET_CHANGED")
PaintAt(95)
assert(#sounds==4,"a new enemy did not re-arm the pull warning")
-- Restricted: the numbers are secret, the state is not.
threats={player={Secret(),Secret(),Secret(),Secret(),Secret()},party1={Secret(),Secret(),Secret(),Secret(),Secret()}}
status=0
Event("UNIT_THREAT_LIST_UPDATE","target")
RunThreatPaint()
assert(#sounds==4,"a restricted enemy warned below the tank")
for _,state in ipairs({1,1}) do
    status=state
    Event("UNIT_THREAT_LIST_UPDATE","target")
    RunThreatPaint()
end
assert(#sounds==5,"a restricted enemy did not warn once when the player passed the tank")
status=Secret()
Event("UNIT_THREAT_LIST_UPDATE","target")
RunThreatPaint()
assert(#sounds==5,"a secret threat state played the pull warning")
assert(S.Set("damageMeter","threatWarning",false))
PaintAt(60)
PaintAt(99)
assert(#sounds==5,"the pull warning played after it was switched off")
-- A meter shown in groups only misses target changes while it is hidden: an enemy taken meanwhile warns once,
-- the enemy it already sounded for stays silent. An unreadable identity counts as a new enemy.
do
    local grouped,guid=true,"Creature-A"
    local isInGroup,members,unitGUID=IsInGroup,GetNumGroupMembers,UnitGUID
    IsInGroup=function() return grouped end
    GetNumGroupMembers=function() return grouped and 3 or 0 end
    UnitGUID=function(unit) if unit=="target" then return guid end return unitGUID(unit) end
    assert(S.Set("damageMeter","visibility",D.VISIBILITY.GROUP) and S.Set("damageMeter","threatWarning",true))
    PaintAt(60)
    sounds={}
    PaintAt(97)
    assert(#sounds==1,"the pull warning is off in a meter shown in groups")
    for step,case in ipairs({{"Creature-A",1},{"Creature-B",2},{"Creature-C",3},{Secret(),4}}) do
        grouped=false
        Event("GROUP_ROSTER_UPDATE")
        assert(not Registered("PLAYER_TARGET_CHANGED"),"a hidden threat meter kept watching the target")
        guid,grouped=case[1],true
        Event("GROUP_ROSTER_UPDATE")
        PaintAt(97)
        PaintAt(98)
        assert(#sounds==case[2],"after hiding, step "..step.." played "..#sounds.." pull warnings, not "..case[2])
    end
    PaintAt(60)
    PaintAt(97)
    assert(#sounds==5,"the pull warning did not re-arm after the meter was hidden")
    assert(S.Set("damageMeter","threatWarning",false) and S.Set("damageMeter","visibility",D.VISIBILITY.ALWAYS))
    IsInGroup,GetNumGroupMembers,UnitGUID=isInGroup,members,unitGUID
end

------------------------------------------------------------------ leaving threat releases everything
D.SetWindowType(win,0)
assert(not Registered("UNIT_THREAT_LIST_UPDATE") and not Registered("PLAYER_TARGET_CHANGED") and not Registered("UNIT_TARGET")
    and not Registered("UNIT_PET"),"threat events stayed registered without a threat window")
-- WoW Forever's sample players keep the bare name (owner 2026-12-11; Retail's carry the realm, Data.lua D.SampleName).
local samplePlayer=D.ThreatSample().combatSources[2]
assert(samplePlayer.name=="WARRIOR" and D.SampleName("Player 1")=="Player 1","a WoW Forever sample player carries a realm")
------------------------------------------------------------------ meter per role follows the talent build
-- Every class has one specialization on WoW Forever, a damage dealer. The active talent group and its trees name the role.
do
    local TYPE,class,group,ready,bear,fighting=D.TYPE,"WARRIOR",1,true,false,false
    local points={{5,0,46},{20,31,0}} -- spent per tree, for each talent group
    UnitClass=function(unit) if unit=="player" then return class,class end return classes[unit],classes[unit] end
    UnitAffectingCombat=function() return fighting end
    Enum.SpellBookSpellBank={Player=0}
    C_SpellBook={IsSpellKnown=function(id) return bear and id==407995 end}
    C_ChallengeMode={IsChallengeModeActive=function() return false end}
    C_SpecializationInfo={GetSpecialization=function() return 1 end,
        GetSpecializationInfo=function() return 1491,class,"",0,"DAMAGER" end,GetActiveSpecGroup=function() return group end,
        GetCombatConfigIDForSpecGroup=function(index) return ready and index+10 or nil end}
    C_Traits={GetConfigInfo=function() return {treeIDs={201}} end,
        GetGroupDisplayInfoByTreeID=function() return {{groupID=5},{groupID=7},{groupID=8}} end,
        GetGroupCurrencyInfo=function(config,ids)
            local costs={}
            for i=1,3 do costs[i]={traitNodeGroupID=ids[i],currencyInfos={{spent=points[config-10][i]}}} end
            return costs
        end}
    assert(S.Set("damageMeter","windowCount",1) and not Registered("ACTIVE_COMBAT_CONFIG_CHANGED"),
        "a meter without role choices listens to talent changes")
    local picks={w1RoleTank=TYPE.DamageTaken+2,w1RoleHealer=TYPE.HealingDone+2,w1RoleDamager=TYPE.Dps+2}
    local keep={w1RoleTank=1,w1RoleHealer=1,w1RoleDamager=1}
    assert(S.SetMany("damageMeter",picks))
    local function Talents(index,spent)
        group,points[index]=index,spent or points[index]
        Event("ACTIVE_COMBAT_CONFIG_CHANGED",index+10)
        return win.meterType
    end
    Event("PLAYER_ENTERING_WORLD",true,false)
    assert(win.meterType==TYPE.DamageTaken,"a Protection warrior logged in without the tank meter")
    assert(Talents(2)==TYPE.Dps,"the Fury talent group did not bring the damage dealer meter")
    D.SetWindowType(win,TYPE.Absorbs)
    assert(Talents(2,{31,20,0})==TYPE.Absorbs,"a change inside one role replaced the player's own pick")
    assert(Talents(1)==TYPE.DamageTaken,"back to Protection: no tank meter")
    class="PRIEST"
    assert(Talents(1,{31,20,0})==TYPE.HealingDone,"a Discipline priest got no healer meter")
    class,bear="DRUID",true
    assert(Talents(1,{0,46,5})==TYPE.DamageTaken,"a bear got no tank meter")
    bear=false
    assert(Talents(1)==TYPE.Dps,"a cat got no damage dealer meter")
    D.SetWindowType(win,TYPE.Absorbs)
    assert(Talents(1,{10,10,10})==TYPE.Absorbs,"undecided talents changed the meter")
    ready=false
    assert(Talents(1,{0,0,51})==TYPE.Absorbs,"missing talent data changed the meter")
    ready=true
    -- The talents are not read in a fight. Its end names the role at once, not with the later repaint, which a hidden
    -- interface drops: a reload only notes it, a login applies its pick unless the player picked a meter in that fight.
    class,points="WARRIOR",{{5,0,46},{20,31,0}}
    local function Fight(login,during)
        for i=1,login and debug.getinfo(M.Enable,"u").nups or 0 do
            if debug.getupvalue(M.Enable,i)=="roleLoginApplied" then debug.setupvalue(M.Enable,i,false) end
        end
        fighting=true
        for _,on in ipairs({false,true}) do S.Config("damageMeter").enabled=on;S.Apply("damageMeter") end
        combat=true
        Event("PLAYER_ENTERING_WORLD",login,not login)
        if during then during() end
        combat=false
        if during then fighting=false end
        Event("PLAYER_REGEN_ENABLED") -- also exercise a simulated late flag when there is no manual pick
        fighting=false
        return win.meterType
    end
    assert(Fight(false)==TYPE.Absorbs,"a reload replaced the player's own pick")
    assert(Talents(2)==TYPE.Dps,"the first talent switch after a reload in combat was missed")
    group=1
    assert(Fight(true)==TYPE.DamageTaken,"a login in a fight brought no tank meter at its end")
    assert(S.SetMany("damageMeter",{windowCount=2,w2RoleTank=TYPE.DamageTaken+2,w2Type=TYPE.DamageDone+1}))
    assert(Fight(true,function() D.SetWindowType(win,TYPE.Absorbs) end)==TYPE.Absorbs,
        "the login's role pick replaced the meter picked in that fight")
    assert(D.windows[2].meterType==TYPE.DamageTaken and M.config.w2Type==TYPE.DamageTaken+1 and M.config.w1Type==TYPE.Absorbs+1,
        "a pick in window one cancelled the login role for window two")
    assert(Talents(2)==TYPE.Dps,"the talent switch after that pick was missed")
    -- A settings edit while the login role waits belongs to that window alone.
    group,ready=1,false
    assert(S.Set("damageMeter","w2Type",TYPE.DamageDone+1))
    Fight(true)
    assert(S.Set("damageMeter","w1Type",TYPE.Absorbs+1))
    ready=true
    Event("PLAYER_ENTERING_WORLD",false,false)
    assert(M.config.w1Type==TYPE.Absorbs+1 and win.meterType==TYPE.Absorbs,"the login role replaced the meter chosen in the settings")
    assert(M.config.w2Type==TYPE.DamageTaken+1 and D.windows[2].meterType==TYPE.DamageTaken,"a settings edit cancelled the other window's role")
    assert(S.SetMany("damageMeter",{windowCount=1,w2RoleTank=1}))
    -- Without a role choice nobody listens: a new one compares with the role of its own moment.
    for _,case in ipairs({{1,TYPE.Absorbs,"a change inside the role of a new choice replaced the player's own pick"},
        {2,TYPE.Dps,"the role from before the choices were off hid the next switch"}}) do
        assert(S.SetMany("damageMeter",keep) and not Registered("ACTIVE_COMBAT_CONFIG_CHANGED"),"the talent event outlived the last role choice")
        group=1
        assert(S.SetMany("damageMeter",picks))
        D.SetWindowType(win,TYPE.Absorbs)
        assert(Talents(case[1])==case[2],case[3])
        Talents(2)
    end
    assert(S.SetMany("damageMeter",keep))
end
print("suite_damage_meter_threat_contract: OK (picker tile, Omen rows, pull row, pull warning, restricted sinks, C filter, coalesced paints, role by talent build)")
