local root=assert(arg[1])
local function Widget(parent)
    local w={shown=true,parent=parent}
    for _,key in ipairs({"SetAllPoints","ClearAllPoints","SetExpiredText","SetUpdateInterval",
        "SetDesiredUnitCount","SetMinInterval","SetDefaultAbbreviation","SetWordWrap","SetMaxLines"}) do w[key]=function() end end
    -- points: every anchor since the last ClearAllPoints, by its point.
    function w:ClearAllPoints() self.points={} end
    function w:SetPoint(...)
        self.point={...}
        self.points=self.points or {}
        self.points[self.point[1]]=self.point
        if self.point[1]=="LEFT" then self.left=true end
        if self.point[1]=="RIGHT" then self.right=true end
    end
    function w:SetSize(a,b) self.width,self.height=a,b end
    function w:SetWidth(v) self.width=v end
    function w:SetAlpha(v) self.alpha=v end
    function w:GetStringHeight()
        if self.left and self.right then
            assert(self.parent and self.parent.width and self.parent.width>0,
                "opposing-anchor text measured before its parent width exists")
        end
        return self.fontSize or 12
    end
    function w:SetFormattedText(format,...) self.text=string.format(format,...) end
    function w:SetScale(v) self.scale=v end
    function w:SetColorTexture(...) self.color={...} end
    function w:SetTextColor(...) self.color={...} end
    function w:SetText(v)
        assert(not self.isFontString or self.fontSize,"flight text written before its font was assigned")
        self.text=v
    end
    function w:SetScript(k,v) self[k]=v end
    function w:SetShown(v) self.shown=v end
    function w:Show() self.shown=true end
    function w:Hide() self.shown=false end
    function w:SetHeight(v) self.height=v end
    function w:SetJustifyH(v) self.justify=v end
    function w:SetTexture(v) self.texture=v end
    function w:SetTexCoord(...) self.texCoord={...} end
    function w:SetBlendMode(v) self.blend=v end
    -- The Timer bar's StatusBar: a still value replaces a running timer, as the client's.
    function w:SetMinMaxValues(a,b) self.min,self.max=a,b end
    function w:SetValue(v) self.value,self.timer=v,nil end
    function w:SetTimerDuration(d,interpolation,direction)
        self.timer={finish=d.finish,length=d.duration,interpolation=interpolation,direction=direction}
        self.timers=(self.timers or 0)+1
    end
    function w:SetStatusBarTexture(v) self.statusTexture=v;self.fill=self.fill or Widget(self) end
    function w:GetStatusBarTexture() return self.fill end
    function w:SetStatusBarColor(...) self.barColor={...} end
    function w:SetVertexColor(...) self.vertex={...} end
    function w:SetGradient(orientation,from,to) self.gradient={orientation,from,to} end
    function w:GetEffectiveScale() return (self.scale or 1)*(self.parent and self.parent:GetEffectiveScale() or 1) end
    function w:SetEnabled(v) self.enabled=v end
    function w:EnableMouse(v) self.mouse=v end
    function w:SetTimeFromEnd(finish,duration) self.finish,self.duration,self.start=finish,duration,nil end
    function w:SetTimeFromStart(start,span) self.start,self.span,self.finish=start,span,nil end
    -- A text format and a formatter replace each other on a binding.
    function w:SetTextFormat(format,components) self.textFormat,self.components,self.formatter=format,components,nil end
    function w:SetFontString(v) self.fontString=v end
    function w:SetDuration(v)
        self.bound=v
        self.binds=(self.binds or 0)+1
    end
    function w:UpdateFontString()
        if self.bound.finish then self.fontString:SetText(tostring(math.ceil(self.bound.finish-GetTime())))
        else self.fontString:SetText("clock from "..self.bound.start) end
        self.paints=(self.paints or 0)+1
    end
    function w:SetFormatter(v) self.formatter,self.textFormat,self.components=v,nil,nil end
    function w:GetID() return 3 end
    function w:GetParent() return self.parent end
    return w
end
local now,taxi=100,false
local timeReads,taxiReads=0,0
GetTime=function() timeReads=timeReads+1;return now end
UnitOnTaxi=function() taxiReads=taxiReads+1;return taxi end
local guid="Player-1-taxi"
UnitGUID=function() return guid end
UnitClass=function() return "Warrior","WARRIOR" end
RAID_CLASS_COLORS={WARRIOR={r=.7,g=.5,b=.3}}
UIParent=Widget()
wipe=function(t) for k in pairs(t) do t[k]=nil end end
local nodes={{"A",0,0},{"B",.5,.5},{"C",1,1}}
NumTaxiNodes=function() return 3 end
TaxiNodeName=function(i) return nodes[i][1] end
TaxiNodeGetType=function(i) return i==1 and "CURRENT" or "REACHABLE" end
TaxiNodePosition=function(i) return nodes[i][2],nodes[i][3] end
GetNumRoutes=function(i) return i-1 end
TaxiGetDestX=function(i,part) return nodes[part+1][2] end
TaxiGetDestY=function(i,part) return nodes[part+1][3] end
TaxiGetNodeSlot=function(i,part) return part+1 end
local hooks,events={},{}
-- The client's rule: a name without a function raises.
C_SummonInfo = { ConfirmSummon = function() end }
hooksecurefunc=function(name,fn,post)
    if name == C_SummonInfo then
        assert(fn == "ConfirmSummon" and type(post) == "function")
        hooks[fn] = post
        return
    end
    assert(type(_G[name])=="function","hooksecurefunc(): "..name.." is not a function")
    hooks[name]=fn
end
TakeTaxiNode,TaxiNodeOnButtonEnter=function() end,function() end
local early=0
TaxiRequestEarlyLanding=function() early=early+1;hooks.TaxiRequestEarlyLanding() end
GameTooltip=Widget();GameTooltip.AddLine=function(self,line) self.line=line end
GameTooltip.Show=function(self) self.shows=(self.shows or 0)+1 end
GameTooltip.ownerReads=0
-- Script hooks as the client runs them: after the original handler, on a show.
GameTooltip.scripts={}
function GameTooltip:HookScript(name,fn) self.scripts[name]=fn end
function GameTooltip:GetOwner() self.ownerReads=self.ownerReads+1;return self.owner end
Enum={FlightPathState={Current=0,Reachable=1,Unreachable=2}}
C_DurationUtil={CreateDuration=Widget,CreateDurationTextBinding=Widget}
local formatters=0
C_StringUtil={CreateSecondsFormatter=function() formatters=formatters+1;return Widget() end}
Enum.SecondsFormatterInterval,Enum.SecondsFormatterAbbreviation={Seconds=0},{OneLetter=2}
-- The Timer bar's clock (NumericRuleFormatter) and the StatusBar timer enums (Retail and Forever).
local clocks=0
C_StringUtil.CreateNumericRuleFormatter=function()
    clocks=clocks+1
    local formatter={}
    function formatter:SetBreakpoints(points) self.points=points end
    return formatter
end
Enum.NumericRuleFormatRounding={Down=1}
Enum.StatusBarInterpolation={Immediate=0,ExponentialEaseOut=1}
Enum.StatusBarTimerDirection={ElapsedTime=0,RemainingTime=1}
CreateColor=function(r,g,b,a) return {r=r,g=g,b=b,a=a} end
local S={}
local state={}
-- The runtime's per-profile module state (MSUF_Suite/Core/Suite.lua).
S.ModuleState=function(id) assert(id=="flightTimer");return state end
S.Public=function(v) return v~="secret" end
S.Finite=function(v) return S.Public(v) and type(v)=="number" and v==v end
S.CreateFrame=function(_,_,parent) return Widget(parent) end
S.CreateTexture=Widget
S.CreateFontString=function(parent) local label=Widget(parent);label.isFontString=true;return label end
S.SetStyledFont=function(label,path,size) label.fontSize=size end;
S.QoLStyleText=function(label,config,path,size) label.style=config; S.SetStyledFont(label,path,size) end;S.GlobalFontPath=function() return "font" end
S.Text=function(v) return v end
-- SharedMedia keys resolve to a path; an empty key keeps the fallback (MSUF_Suite/Core/Platform.lua).
S.ResolveTexture=function(key,fallback) if key==nil or key=="" then return fallback end return "media:"..key end
S.RGB=function(hex) return tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255 end
-- Four hairlines around an owner, hidden at width 0 (MSUF_Suite_Modules/Surfaces.lua).
S.PlaceEdges=function(set,owner,width,r,g,b,a)
    for i=1,4 do
        set[i]:SetShown(width>0)
        if width>0 then set[i]:SetColorTexture(r,g,b,a or 1) end
    end
    if width>0 then
        set[1]:SetHeight(width)
        set[2]:SetHeight(width)
        set[3]:SetWidth(width)
        set[4]:SetWidth(width)
    end
end
-- The format of the clock the client writes (MSUF_Suite_Modules/Surfaces.lua), nil on a client that
-- cannot: the module then keeps its ticker. The cases below run without it unless they set it.
local clockFormat
S.ElapsedClock=function() return clockFormat end
S.CLOCK_SPAN=604800
local movers={}
S.RegisterOwnedMover=function(id,element,spec) assert(id=="flightTimer");movers[element]=spec end
S.Install=function(id,m) assert(id=="flightTimer");S.module=m end
dofile(root.."/tools/tests/suite_test_support.lua").QoLSquareShapes(S)
local qol=(arg[2] or root).."/MSUF_Suite_QualityOfLife/"
local private={NS={Client={isForever=false},Safety={IsForbidden=function(frame) return frame.forbidden==true end},
    MSUFMedia={barTexture="msuf-bar.tga"}},Suite=S}
canaccesstable=function(value) return not value.restricted end
local function LoadTimer()
    assert(loadfile(qol.."Navigation/FlightTimerData.lua"))("test",private)
    assert(loadfile(qol.."Navigation/FlightJourney.lua"))("test",private)
    assert(loadfile(qol.."Navigation/FlightTimer.lua"))("test",private)
    return S.module
end
assert(not LoadTimer() and not private.FlightTimerData and not private.FlightJourney
    and not S.DrawFlightTimerPreview and not S.ExperienceSlotChanged, "Forever flight timer loaded on Retail")
local loadTimes=assert(loadfile(qol.."Forever/ForeverFlightTimes.lua"))
local loadDistances=assert(loadfile(qol.."Forever/ForeverFlightDistances.lua"))
loadTimes("test",private)
loadDistances("test",private)
assert(not private.ForeverFlightTimes and not private.LoadForeverFlightDistances,"Forever flight data loaded on Retail")
private.NS.Client.isForever=true
loadTimes("test",private)
loadDistances("test",private)

-- Until taxi map IDs are available, fall back to the learned route.
UnitFactionGroup=function() return nil end
Enum.UIMapSystem={Taxi=1,Adventure=2}
GetTaxiMapID=function() end
C_Map={GetBestMapForUnit=function() end}
local m=LoadTimer()
m.active=true;m.config={width=340,scale=100,x=0,y=0,fontSize=12,showStops=true,routePreview=true,classColor=true,hideDisplay=false,
    displayStyle=1,barLook=1,barHeight=4,barColor="4a98f5",barTexture="",barSpark=true,replaceXPBar=true}
local tickers,deadlines={},{}
m.context={
    Event=function(_,name,callback) events[name]=callback end,
    RemoveEvent=function(_,name) events[name]=nil end,
    After=function(_,delay,callback) deadlines[callback]=now+delay end,
    Cancel=function(_,callback) deadlines[callback]=nil end,
    Ticker=function(_,interval,callback)
    local handle={interval=interval,callback=callback,running=true}
    function handle:Cancel() self.running=false end
    tickers[#tickers+1]=handle
    return handle
end}
local function Fire(name,...)
    if m.active and events[name] then events[name](m,name,...) end
end
local function FlushDeadlines()
    for callback,due in pairs(deadlines) do
        if now>=due then
            deadlines[callback]=nil
            callback(m)
        end
    end
end
local function Tick()
    for _,handle in ipairs(tickers) do if handle.running then handle.callback(m) end end
end
local function Running()
    local count=0;for _,handle in ipairs(tickers) do if handle.running then count=count+1 end end;return count
end
m:Enable()
assert(not events.UNIT_FLAGS and not next(deadlines),"idle flight timer watches player flags or has a pending timer")
assert(not next(movers),"Enable registered the mover; the controller does it through RegisterMovers")
-- The controller registers the movers right after Enable (S.RefreshEditMover).
m:RegisterMovers()
assert(movers.flight and movers.flight.getFrame()==m.host and movers.flight.xKey=="x","flight timer mover missing")
events.TAXIMAP_OPENED(m)
assert(formatters==1 and m.binding.formatter,"the remaining time is not formatted by the client's seconds formatter")
assert(m.routes[3].key=="A > B > C","native route stops were not reconstructed")
hooks.TaxiNodeOnButtonEnter(Widget())
assert(GameTooltip.line=="A > B > C","taxi route preview lost intermediate stops")
-- FV-12a: the flight map (FlightMapFrame, what Forever's and many Retail
-- flight masters open) shows its nodes as pins whose tooltip is filled by
-- Blizzard and then shown; the route line joins it on that show.
do
    local function Pin(fields)
        local pin=Widget()
        pin.pinTemplate="FlightMap_FlightPointPinTemplate"
        pin.taxiNodeData={slotIndex=3,state=Enum.FlightPathState.Reachable}
        for key,value in pairs(fields or {}) do pin[key]=value end
        return pin
    end
    local function Hover(owner)
        GameTooltip.owner,GameTooltip.line,GameTooltip.shows=owner,nil,0
        assert(GameTooltip.scripts.OnShow,"the flight map pin tooltip is not watched")
        GameTooltip.scripts.OnShow(GameTooltip)
    end
    Hover(Pin())
    assert(GameTooltip.line=="A > B > C" and GameTooltip.shows==1,"flight map pin lost its route preview")
    Hover(Pin({taxiNodeData={slotIndex=2,state=Enum.FlightPathState.Reachable}}))
    assert(GameTooltip.line=="A > B","flight map pin showed another node's route")
    Hover(Pin({taxiNodeData={slotIndex=3,state=Enum.FlightPathState.Unreachable}}))
    assert(GameTooltip.line==nil,"an unreachable flight map node got a route")
    Hover(Pin({taxiNodeData={slotIndex=3,state=Enum.FlightPathState.Current}}))
    assert(GameTooltip.line==nil,"the current flight map node got a route")
    Hover(Pin({isMapLayerTransition=true}))
    assert(GameTooltip.line==nil,"a map transition point got a route")
    Hover(Pin({taxiNodeData={slotIndex="secret",state=Enum.FlightPathState.Reachable}}))
    assert(GameTooltip.line==nil,"a restricted slot index got a route")
    Hover(Pin({forbidden=true}))
    assert(GameTooltip.line==nil,"a forbidden owner was read")
    Hover(Pin({pinTemplate="WorldMap_POIPinTemplate"}))
    assert(GameTooltip.line==nil,"another map pin got a route line")
    Hover(nil)
    assert(GameTooltip.line==nil,"a tooltip without owner got a route line")
    Hover(Widget())
    assert(GameTooltip.line==nil,"an unrelated tooltip got a route line")
    m.config.routePreview=false
    Hover(Pin())
    assert(GameTooltip.line==nil,"the preview switch ignored the flight map")
    m.config.routePreview=true
    m.active=false
    Hover(Pin())
    assert(GameTooltip.line==nil,"a disabled flight timer previewed a route")
    m.active=true
    -- TAXIMAP_OPENED/CLOSED (live, ptr2 and forever; HandleTaxiMapOpened opens
    -- the old TaxiFrame or FlightMapFrame, both close on TAXIMAP_CLOSED): with no
    -- taxi map open the hook returns before it reads anything.
    assert(events.TAXIMAP_CLOSED,"the flight timer does not follow TAXIMAP_CLOSED")
    events.TAXIMAP_CLOSED(m)
    GameTooltip.ownerReads=0
    Hover(Pin())
    assert(GameTooltip.line==nil and GameTooltip.ownerReads==0,
        "a tooltip show with no taxi map open still did work")
    events.TAXIMAP_OPENED(m)
    Hover(Pin())
    assert(GameTooltip.line=="A > B > C" and GameTooltip.ownerReads==1,"reopening the taxi map did not restore the preview")
    Fire("TAXIMAP_CLOSED")
    FlushDeadlines()
    assert(not events.UNIT_FLAGS,"a closed taxi map kept the flag subscription")
    GameTooltip.owner=nil
end
-- The client's takeoff order: TakeTaxiNode returns before the flight starts,
-- PLAYER_CONTROL_LOST arrives while UnitOnTaxi is still false, the taxi flag
-- follows with UNIT_FLAGS.
local function TakeOff(at)
    now=at;hooks.TakeTaxiNode(3)
    Fire("PLAYER_CONTROL_LOST")
    now=at+.5;taxi=true;Fire("UNIT_FLAGS","player")
end
local function Landed(at)
    now=at;taxi=false;Fire("PLAYER_CONTROL_GAINED")
end
TakeOff(100)
assert(m.host.shown and m.host.title.text=="A > C" and not m.binding.enabled,
    "takeoff dropped the chosen route, or a first journey invented an estimate")
assert(m.host.time.text=="0:00" and m.host.status.text=="Learning flight time" and Running()==1,
    "first flight has no visible elapsed clock")
assert(m.host.route.text=="B" and m.host.route.shown,"intermediate display repeats the full route")
for _,key in ipairs({"title","route","time","status","landText"}) do
    assert(m.host[key].style==m.config,"flight text bypassed shared QoL font rules: "..key)
end
now=125;Tick();assert(m.host.time.text=="0:25","unknown route elapsed clock does not advance")
local savedTick=tickers[#tickers]
Landed(160)
assert(Running()==0 and not events.UNIT_FLAGS and not next(deadlines),"landing kept idle timer or flag work")
local oldText=m.host.time.text;savedTick.callback(m);assert(m.host.time.text==oldText,"late tick repainted after landing")
assert(state.timings["A > B > C"]==60 and not m.host.shown,"completed flight did not learn its time from takeoff")
TakeOff(200)
assert(m.binding.enabled and m.duration.finish==260 and Running()==0,"learned flight ETA not natively bound, or elapsed ticker still runs")
assert(m.host.status.text=="Remaining time","learned route countdown has no remaining-time caption")
m.host.land.OnClick();assert(early==1,"manual early-landing action missing")
assert(not m.host.land.enabled,"landing request left the manual button enabled")
assert(not m.binding.enabled and Running()==1 and m.host.status.text=="Elapsed time",
    "early landing kept an invalid full-route estimate")
Landed(215)
assert(state.timings["A > B > C"]==60,"early landing overwrote full route duration")
-- Where the client can write the clock, the elapsed time is the countdown's binding showing the time
-- since departure: no ticker, no paint per second. The countdown gets its own format back.
do
    clockFormat={{property=2}}
    now=216;Fire("TAXIMAP_OPENED")
    TakeOff(216)
    assert(m.binding.enabled and m.binding.formatter and not m.binding.textFormat and m.duration.finish==276,
        "probe: the learned route has no countdown")
    local binds=m.binding.binds
    m.host.land.OnClick()
    assert(m.host.status.text=="Elapsed time" and Running()==0,"the client's clock still runs a ticker")
    assert(m.binding.enabled and m.binding.textFormat=="{}" and m.binding.components==clockFormat,
        "the elapsed time is not the client's clock")
    assert(m.duration.start==m.departed and m.duration.span==S.CLOCK_SPAN and m.binding.binds==binds+1
        and m.host.time.text=="clock from "..m.departed,"the clock does not count from the departure")
    Landed(230)
    assert(not m.binding.enabled and m.binding.formatter==m.formatter and not m.binding.textFormat,
        "landing left the client's clock running, or the countdown without its format")
    now=231;Fire("TAXIMAP_OPENED")
    TakeOff(231)
    assert(m.binding.enabled and m.binding.formatter==m.formatter and m.duration.finish==291 and Running()==0,
        "the countdown after a client clock is not the countdown's format")
    -- A refresh of the display leaves the running countdown alone.
    m:Refresh()
    assert(m.binding.enabled and m.binding.formatter==m.formatter and m.duration.finish==291,
        "a refresh after a client clock stopped the countdown")
    -- Disabled with the client's clock running: the clock stops too.
    m.host.land.OnClick()
    assert(m.binding.enabled and m.binding.textFormat=="{}","probe: the early landing did not start the client's clock")
    m.active=false;m:Disable()
    assert(not m.binding.enabled and m.binding.formatter==m.formatter and Running()==0,
        "disabling left the client's clock running")
    taxi=false;m.active=true;m:Enable();m:RegisterMovers()
    clockFormat=nil
end
-- The client can report the taxi flag from inside TakeTaxiNode, before the
-- secure post-hook has supplied the route. Play the saved duration immediately
-- from the already observed departure, without waiting for another event.
now=220
Fire("TAXIMAP_OPENED")
Fire("TAXIMAP_CLOSED")
taxi=true;Fire("UNIT_FLAGS","player")
now=221;hooks.TakeTaxiNode(3)
FlushDeadlines()
assert(m.departed==220 and m.duration.finish==280 and m.binding.enabled,
    "a taxi flag before the post-hook lost the observed start or saved countdown")
assert(m.host.time.text=="59" and m.host.status.text=="Remaining time",
    "the saved countdown was not painted immediately")
assert(Running()==0 and not m.host.OnUpdate,"a known route runs a Lua timer")
local binds,paints=m.binding.binds,m.binding.paints
m:Refresh()
assert(m.binding.binds==binds and m.binding.paints==paints,"a visual refresh restarted the native countdown")
local timeBefore,taxiBefore=timeReads,taxiReads
collectgarbage("collect");collectgarbage("stop")
local memory=collectgarbage("count")
for _=1,1000 do
    events.UNIT_FLAGS(m,"UNIT_FLAGS","player")
    events.PLAYER_CONTROL_GAINED(m,"PLAYER_CONTROL_GAINED")
end
local allocated=collectgarbage("count")-memory
collectgarbage("restart")
assert(timeReads==timeBefore and taxiReads-taxiBefore==2000,
    "steady taxi events read the clock or sampled the flag more than once")
assert(m.binding.binds==binds and m.binding.paints==paints and Running()==0 and allocated<1,
    "steady taxi events restarted the known countdown or added Lua work")
now=280;taxi=false;Fire("UNIT_FLAGS","player")
assert(not m.binding.enabled,"landing left the native countdown running")
assert(not events.UNIT_FLAGS,"landing flag without a control event kept observing")
-- A flag that is already true without an earlier Lua event also seeds the
-- departure at the hook. This flight must bind even at the same duration.
now=285;taxi=true;hooks.TakeTaxiNode(3)
assert(m.departed==285 and m.duration.finish==345 and m.binding.binds==binds+1,
    "the hook failed to seed an already active taxi or reuse the saved route")
m.host.land.OnClick();Landed(290)
-- A rejected choice must expire even when no control or flag event follows.
now=300;hooks.TakeTaxiNode(3)
now=306;FlushDeadlines()
assert(not events.UNIT_FLAGS and not m.current and not m.departed,"refused flight left a permanent watch")

-- A matching control loss marks the departure even if the taxi flag takes
-- longer than the selection window to arrive. A control regain with no taxi
-- flag, such as after a stun, instead discards the tentative departure.
now=310;hooks.TakeTaxiNode(3)
now=311;Fire("PLAYER_CONTROL_LOST")
now=316;FlushDeadlines()
taxi=true;Fire("UNIT_FLAGS","player")
assert(m.binding.enabled and m.duration.finish==371,"a delayed taxi flag lost its confirmed departure")
m.host.land.OnClick();Landed(320)
now=325;hooks.TakeTaxiNode(3)
now=326;Fire("PLAYER_CONTROL_LOST")
Landed(328)
assert(not events.UNIT_FLAGS and not next(deadlines),"grounded control regain kept a taxi request pending")
assert(state.timings["A > B > C"]==60,"refused request or unrelated control loss fabricated flight timing")
-- A flight long after the last choice has no known route.
now=330;hooks.TakeTaxiNode(3)
now=340;FlushDeadlines()
taxi=true;Fire("PLAYER_CONTROL_LOST")
assert(m.host.title.text=="Flight route unavailable","a stale choice was taken as the current route")
Landed(390)
assert(state.timings["A > B > C"]==60,"a flight on an unknown route taught a route time")
-- Enabling/reloading in flight has no captured route and must not learn a partial trip.
taxi=true;now=400;m.current,m.departed,m.requested=nil,nil,nil
m:Refresh()
assert(m.departed==400 and m.host.time.text=="0:00" and Running()==1,"mid-flight enable/refresh waits for another taxi event")
now=405;Tick();assert(m.host.time.text=="0:05","reload-in-flight clock failed to advance")
Landed(415)
assert(state.timings["A > B > C"]==60,"reload-in-flight replaced the full learned route")
TakeOff(500)
local old=state;state={};m:Refresh()
assert(m.departed==500.5 and not m.current and Running()==1,"profile switch does not reseed unknown flight elapsed time")
Landed(530)
assert(next(state.timings)==nil and old.timings["A > B > C"]==60,"profile switch wrote a foreign in-progress route")
-- UNIT_FLAGS and the control events fire for far more than flights. A storm
-- of them, on the ground or in the air, lays nothing out, draws nothing
-- again and allocates nothing.
local fonts, texts = 0, 0
S.SetStyledFont = function() fonts = fonts + 1 end
local titleText = m.host.title.SetText
m.host.title.SetText = function(self, value) texts = texts + 1; titleText(self, value) end
for _, flying in ipairs({ false, true }) do
    taxi = flying
    Fire("PLAYER_CONTROL_LOST")
    fonts, texts = 0, 0
    collectgarbage("collect"); collectgarbage("stop")
    local memory = collectgarbage("count")
    for _ = 1, 1000 do
        Fire("UNIT_FLAGS", "player")
        Fire("PLAYER_CONTROL_GAINED")
    end
    local allocated = collectgarbage("count") - memory
    collectgarbage("restart")
    assert(fonts == 0 and texts == 0 and allocated < 1,
        "flag and control events laid out, redrew or allocated the flight display: " .. allocated .. " KB")
end
Landed(now)
assert(next(state.timings) == nil and not m.host.shown, "the event storm taught or kept a flight")
-- Exact native slot identity wins even when positions overlap.
do
    local original=TaxiGetNodeSlot
    TaxiGetNodeSlot=function() return 3 end
    nodes[2][2],nodes[2][3]=1,1
    events.TAXIMAP_OPENED(m)
    assert(m.routes[3].key=="A > C","co-located unrelated stop polluted route identity")
    nodes[2][2],nodes[2][3]=.5,.5
    TaxiGetNodeSlot=original
    events.TAXIMAP_OPENED(m)
end
-- A direct route has no duplicate second line; narrow/large-font layout fits.
now=580;hooks.TakeTaxiNode(2);taxi=true;events.UNIT_FLAGS(m,"UNIT_FLAGS","player")
assert(not m.host.route.shown,"direct route repeats its endpoints as stops")
m.config.width,m.config.fontSize=180,24;m:Refresh()
assert(m.host.land.width==160 and m.host.height>100,"narrow large-font footer has invalid geometry")
m.config.hideDisplay=true;m:Refresh();assert(Running()==0,"hidden display keeps elapsed work running")
m.config.hideDisplay=false;Landed(590)
assert(state.timings["A > B"]==10,"direct route did not learn its completed duration")
state.timings["A > B"]=nil
m.config.width,m.config.fontSize=340,12;m:Refresh()
TakeOff(600)
events.TAXIMAP_OPENED(m)
m.active=false;m:Disable();Landed(650)
assert(m.mapOpen==nil,"disabling left the taxi map flag set")
assert(Running()==0,"disable left elapsed work running")
assert(not events.UNIT_FLAGS and not next(deadlines),"disable left flag work or a deadline")
assert(next(state.timings)==nil and not m.host.shown,"disabled flight timer recorded or reopened")
-- Cold enabling on an existing taxi needs no further native flag/control event.
now=700;taxi=true;m.active=true;m:Enable()
assert(m.departed==700 and m.host.time.text=="0:00" and Running()==1,"cold enable failed to seed a running flight")
now=705;Tick();assert(m.host.time.text=="0:05","cold-enabled flight clock stayed blank")
Landed(710);assert(next(state.timings)==nil,"cold enable learned a partial route")
m.active=false;m:Disable()
assert(not m.host.bar and clocks==0,"the card layout built the Timer bar or its clock")

-- The Timer bar layout (displayStyle 2): the destination and the time left as a clock on one line, and a bar
-- the client fills from the countdown's own span: no Lua timer, no paint per second. While flying it takes the
-- shown MSUF experience bar's place, scale and size (replaceXPBar; ExperienceBar.lua lends and takes it back).
do
    local covers,slotShown={},true
    local slot=Widget(UIParent)
    function slot:GetScale() return .8 end
    function slot:GetWidth() return 400 end
    function slot:GetHeight() return 41 end
    S.ExperienceBarSlot=function() return slotShown and slot or nil end
    S.CoverExperienceBar=function(covered) covers[#covers+1]=covered end
    local function Covered() return covers[#covers]==true end
    -- The event storm above counted font writes; sizes are recorded again.
    S.SetStyledFont=function(label,_,size) label.fontSize=size end
    local c=m.config
    c.displayStyle=2
    taxi=false;m.active=true;m:Enable()
    local bar=m.host.bar
    do
        local parent, small = Widget(UIParent), Widget(UIParent)
        function small:GetHeight() return 16 end
        local example = {names={"Origin","Stop","Destination"},destination="Destination"}
        local host = S.DrawFlightTimerPreview(parent,c,example,false,small)
        assert(host.title.points.TOPLEFT[3]==-1 and host.bar.points.TOPLEFT[3]==-(1+c.fontSize+5),
            "setup used a floating timer inside the short XP bar")
        S.TickFlightTimerPreview(parent,1)
        assert(host.time.text=="1:41" and #covers==0 and host~=m.host, "preview touched the live timer")
        S.DrawFlightTimerPreview(parent,c,example,false)
        assert(host.title.points.TOPLEFT[3]==-7 and #covers==0, "free sample inherited the old XP slot")
    end
    assert(bar and bar.shown and bar.statusTexture=="media:MSUF Lucent" and bar.height==4,
        "the Timer bar lost its MSUF texture or height")
    assert(math.abs(bar.barColor[1]-0x4a/255)<.001 and math.abs(bar.barColor[3]-0xf5/255)<.001,"the Timer bar ignored its color")
    assert(bar.spark.texture and bar.spark.blend=="ADD" and bar.spark.point[2]==bar:GetStatusBarTexture(),
        "the spark does not ride the fill's edge")
    assert(not m.host.shown and #covers==0,"a grounded Timer bar showed or took the experience bar's place")
    state.timings["A > B > C"]=60
    now=1499;Fire("TAXIMAP_OPENED")
    TakeOff(1500)
    assert(m.host.shown and m.host.title.text=="C" and m.host.title.style==c,"the Timer bar does not name the destination")
    assert(m.binding.enabled and m.binding.formatter==m.clockFormatter and clocks==1 and m.duration.finish==1560,
        "the Timer bar's countdown is not the clock")
    local points=m.clockFormatter.points[1]
    assert(points.format=="%d:%02d" and points.components[1].div==60 and points.components[2].mod==60,"the clock is not m:ss")
    assert(bar.timer and bar.timer.finish==1560 and bar.timer.length==60 and bar.timer.direction==Enum.StatusBarTimerDirection.ElapsedTime
        and bar.timers==1 and bar.spark.shown,"the client does not fill the bar from takeoff to arrival")
    assert(Running()==0 and not m.host.OnUpdate,"the Timer bar runs a Lua timer")
    assert(not m.host.route.shown and not m.host.status.shown and not m.host.land.shown,"the Timer bar kept card rows")
    assert(m.host.time.justify=="RIGHT" and m.host.time.fontSize==c.fontSize,"the time is not the line's right end")
    -- In the experience bar's place: its scale and its corners, and the experience bar draws nothing.
    local function InSlot()
        local points=m.host.points
        return points.TOPLEFT and points.TOPLEFT[2]==slot and points.BOTTOMRIGHT[2]==slot and not points.CENTER
    end
    local function OwnPlace()
        local points=m.host.points
        return points.CENTER and points.CENTER[2]==UIParent and not points.TOPLEFT
    end
    assert(Covered() and #covers==1 and InSlot() and m.host.scale==.8,"the Timer bar did not take the experience bar's place")
    assert(m.host.title.point[3]=="TOPLEFT" and m.host.time.point[3]==-10,"the line is not centered in the slot's height")
    assert(bar.point[1]=="TOPRIGHT" and m.host.title.point[2]==m.host.time,"the Timer bar line is not laid out")
    -- Flag storms neither restart the fill nor lend the slot again.
    for _=1,200 do Fire("UNIT_FLAGS","player") end
    assert(bar.timers==1 and #covers==1,"flag events restarted the fill or took the slot again")
    -- A refresh keeps the running fill and the slot.
    m:Refresh()
    assert(bar.timers==1 and Covered() and #covers==1 and m.binding.formatter==m.clockFormatter,
        "a refresh restarted the fill or handed the experience bar back")
    -- The experience bar goes (hidden or switched off): the bar returns to its own place; it comes back: the bar
    -- takes it again. The fill keeps running throughout.
    slotShown=false;S.ExperienceSlotChanged()
    assert(not Covered() and OwnPlace() and m.host.scale==1 and m.host.width==c.width
        and m.host.height==c.fontSize+5+c.barHeight+14,"the Timer bar stayed in a slot that went away")
    slotShown=true;S.ExperienceSlotChanged()
    assert(Covered() and InSlot() and bar.timers==1,"the Timer bar did not take a returning slot")
    -- MSUF Edit Mode places the bar on its own; the switch keeps the experience bar.
    S.editMode=true;m:Refresh()
    assert(not Covered() and OwnPlace(),"Edit Mode left the bar in the experience bar's place")
    S.editMode=false;m:Refresh()
    assert(Covered(),"leaving Edit Mode did not take the slot again")
    c.replaceXPBar=false;m:Refresh()
    assert(not Covered() and OwnPlace(),"the switch off kept the experience bar covered")
    c.replaceXPBar=true;m:Refresh()
    assert(Covered(),"the switch on did not take the slot")
    -- Landing hands the experience bar back and empties the bar.
    Landed(1560)
    assert(not Covered() and not m.host.shown and bar.value==0 and not bar.timer and not bar.spark.shown,
        "landing kept the experience bar covered or the fill running")
    assert(state.timings["A > B > C"]==60,"the Timer bar changed what a journey teaches")
    -- Without a known time the clock counts up from takeoff and the bar stays empty.
    now=1599;Fire("TAXIMAP_OPENED")
    now=1600;hooks.TakeTaxiNode(2);taxi=true;Fire("UNIT_FLAGS","player")
    assert(m.host.title.text=="B" and Running()==1 and m.host.time.text=="0:00" and bar.value==0 and not bar.spark.shown,
        "an unknown route invented a fill")
    now=1612;Tick()
    assert(m.host.time.text=="0:12","the unknown route's clock does not count up")
    -- Without a shown experience bar the Timer bar keeps its own place.
    slotShown=false;Landed(1620)
    TakeOff(1700)
    assert(m.host.shown and not Covered() and OwnPlace(),"the Timer bar took a missing slot")
    Landed(1760)
    slotShown=true
    -- MSUF Edit Mode shows a sample fill.
    S.editMode=true;m:Refresh()
    assert(m.host.shown and m.host.title.text=="Flight route preview" and bar.value==.6 and bar.spark.shown,
        "the Timer bar preview has no sample fill")
    -- The skins. Modern: the frameless dark bar with white text. MSUF Forever: the Forever skin's graphite glass
    -- with its top sheen, the experience bar's hairline frame with the gold top trim, an ivory title and a gold
    -- time. A chosen class color still wins over the look's text.
    local function Near(color,hex) return math.abs(color[1]-tonumber(hex:sub(1,2),16)/255)<.001 end
    c.classColor=false;m:Refresh()
    local edges,sheen=m.host.edges,m.host.sheen
    assert(not edges[1].shown and not sheen.shown and m.host.background.color[4]==.82 and m.host.title.color[1]==1
        and Near(bar.track.color,"00"),"Modern drew a frame, a sheen or tinted text")
    c.barLook=2;m:Refresh()
    assert(edges[1].shown and edges[4].shown and edges[1].height==1 and Near(edges[1].color,"d8") and Near(edges[2].color,"9f"),
        "MSUF Forever lost its hairline frame or gold trim")
    assert(sheen.shown and sheen.gradient[1]=="VERTICAL" and sheen.gradient[3].a==.07 and Near(m.host.background.color,"14")
        and m.host.background.color[4]==.94 and Near(bar.track.color,"20"),"MSUF Forever lost its graphite glass")
    assert(Near(m.host.title.color,"f1") and Near(m.host.time.color,"d8") and Near(bar.spark.vertex,"ff"),
        "MSUF Forever text is not ivory and gold")
    c.classColor=true;m:Refresh()
    assert(m.host.title.color[1]==.7 and m.host.time.color[1]==.7,"the look's text colors replaced the class color")
    c.barLook=1;m:Refresh()
    assert(not edges[1].shown and not sheen.shown,"Modern kept the Forever frame")
    c.barLook=2;m:Refresh()
    S.editMode=false;m:Refresh()
    -- Disabled while it stands in: the experience bar comes back.
    TakeOff(1800)
    assert(Covered(),"probe: the flight did not take the slot")
    m.active=false;m:Disable()
    assert(not Covered() and not m.host.shown,"disabling kept the experience bar covered")
    -- Back to the card: its rows, its countdown format and no bar.
    c.displayStyle=1
    taxi=false;m.active=true;m:Enable()
    assert(not bar.shown and m.binding.formatter==m.formatter and m.host.time.justify=="LEFT",
        "the card kept the Timer bar or its clock")
    assert(not m.host.edges[1].shown and not m.host.sheen.shown and m.host.background.color[4]==.92,
        "the card kept the Forever frame or the bar's panel")
    now=1899;Fire("TAXIMAP_OPENED")
    TakeOff(1900)
    assert(not Covered() and m.host.status.shown and m.host.land.shown and m.host.title.text=="A > C",
        "the card took the experience bar's place or lost its rows")
    -- Switching mid-flight reuses the native bar. Only the next real leg
    -- gets a one-shot deadline, never a polling loop or a borrowed XP slot.
    state.timings["A > B"],state.timings["B > C"]=20,40
    c.displayStyle,c.classColor=3,false
    m:Refresh()
    local h=m.host
    assert(h.route.text=="A" and h.title.text=="C" and h.nextStop.text=="Next stop (B)")
    assert(not Covered() and h.land.shown and h.status.shown and h.stops[1].shown)
    assert(h.stops[1].point[4]==101 and h.bar.timer.finish==1960 and Running()==0)
    local before=early
    local pin=h.stopPins[1]
    local height=h.height
    assert(not h.stopButtons and not h.keepFlying and pin.enabled,"only the marker should be interactive")
    pin.OnClick()
    assert(m.plannedStop==1 and h.landText.text=="Land now" and h.land.enabled)
    assert(h.nextStop.text=="Planned stop: B" and h.height==height,"selection added rows or lost the name")
    pin.OnClick()
    assert(not m.plannedStop and h.nextStop.text=="Next stop (B)" and h.landText.text=="Land at next stop")
    pin.OnClick()
    assert(m.plannedStop==1 and early==before,"a marker immediately requested landing")
    local writes=h.bar.timers
    now=1921;FlushDeadlines()
    assert(not m.plannedStop and not pin.mouse and early==before)
    assert(h.nextStop.text=="Next stop (C)" and not m.stopPending)
    c.displayStyle,c.width,c.fontSize=4,180,24
    m:Refresh()
    assert(h.bar.spark.texture:match("UI%-Taxi%-Icon") and h.title.width==148)
    assert(h.route.width==148 and h.nextStop.width==148 and h.nextStop.point[3]<h.route.point[3],
        "narrow travel card did not give each label its own row")
    assert(h.bar.timers==writes and not Covered() and h.land.shown)
    c.showStops=false;m:Refresh()
    assert(not h.stops[1].shown and not h.nextStop.shown)
    c.displayStyle,c.width,c.fontSize,c.showStops=2,340,12,true
    m:Refresh()
    assert(Covered() and h.bar.spark.blend=="ADD" and not h.nextStop.shown)
    c.displayStyle=3;m:Refresh()
    assert(not Covered())
    state.timings["A > B"],state.timings["B > C"]=nil,nil
    local preview=Widget(UIParent)
    local example={names={"Origin","Stop","Destination"},destination="Destination"}
    local sample=S.DrawFlightTimerPreview(preview,c,example,false)
    assert(sample.stops[1].shown and not sample.bar.timer and sample.land.enabled==false)
    assert(not sample.stopPins[1].mouse,"preview intercepted mouse input")
    local marker=sample.stops[1]
    local long="Waldläuferposten am südlichen Nebelgebirge"
    for _,width in ipairs({180,264,400,432,700}) do
        for _,size in ipairs({8,12,16,24}) do
            c.width,c.fontSize=width,size
            S.DrawFlightTimerPreview(preview,c,{names={long,"Stop",long},destination=long},false)
            local space=width-32
            assert(sample.title.width>0 and sample.nextStop.width<=space and sample.stops[1]==marker)
            if sample.route.point[3]==sample.nextStop.point[3] then
                assert(sample.route.width+sample.nextStop.width<=space)
            end
        end
    end
    c.width,c.fontSize=340,12
    S.DrawFlightTimerPreview(preview,c,example,true)
    assert(not sample.stops[1].shown and sample.nextStop.text=="Stop" and not sample.bar.spark.shown)
    c.displayStyle=1
    S.DrawFlightTimerPreview(preview,c,example,false)
    assert(not sample.bar.shown and not sample.nextStop.shown)
    Landed(1960)
    m.active=false;m:Disable()
    S.ExperienceBarSlot,S.CoverExperienceBar=nil,nil
    wipe(state.timings)
end

-- Multiple intermediate stops, including tightly spaced markers. Only confirmation
-- may shorten the trip, and only while the selected leg is still next.
do
    local c,h=m.config,m.host
    c.displayStyle,c.width,c.fontSize=4,340,12
    m.active=true
    m:Enable()
    local trip={names={"A","B","C","D"},key="A > B > C > D",destination="D",segments=3,
        legs={{reachable=true},{reachable=true},{reachable=true}},estimate=100}
    state.timings["A > B"],state.timings["B > C"],state.timings["C > D"]=20,40,40
    m.routes[3]=trip
    TakeOff(2000)
    local before=early
    local first,second=h.stopPins[1],h.stopPins[2]
    second.OnEnter()
    assert(h.nextStop.text=="C" and not m.plannedStop)
    second.OnLeave()
    assert(h.nextStop.text=="Next stop (B)")
    h.land.OnClick()
    assert(m.plannedStop==1 and h.landText.text=="Land now" and early==before)
    second.OnClick()
    h.land.OnClick()
    assert(m.plannedStop==2 and early==before and not h.land.enabled and h.nextStop.text=="Planned stop: C")
    first.OnClick()
    assert(m.plannedStop==1 and h.land.enabled)
    first.OnClick()
    assert(not m.plannedStop and early==before)
    h.stopPins[2].OnClick()
    m:Refresh()
    now=2021;FlushDeadlines()
    assert(early==before and not first.enabled and h.land.enabled and h.landText.text=="Land now")
    assert(m.plannedStop==2 and h.nextStop.text=="Planned stop: C" and h.stops[2].width>h.stops[1].width)
    taxi="secret";h.land.OnClick();taxi=true
    assert(early==before)
    now=2061;h.land.OnClick()
    assert(early==before and not m.plannedStop,"late confirmation requested the wrong stop")
    h.land.OnClick()
    assert(early==before and not h.land.enabled)
    Landed(2100)
    state.timings[trip.key]=120
    TakeOff(2100)
    first.OnClick()
    now=2121;h.land.OnClick()
    assert(not m.plannedStop and early==before,"inconsistent learned and individual leg times requested landing")
    Landed(2199)
    state.timings[trip.key]=100
    TakeOff(2200)
    second.OnClick()
    now=2221;FlushDeadlines()
    h.land.OnClick();h.land.OnClick()
    assert(early==before+1 and m.earlyLanding and m.current.destination=="C")
    assert(not m.plannedStop and not second.shown and not h.land.enabled)
    Landed(2260)
    c.width,c.fontSize=180,24
    state.timings["A > B"],state.timings["B > C"]=1,59
    TakeOff(2270)
    assert(first.shown and second.shown and first.enabled and second.enabled)
    assert(first.point[4]>=first.width/2 and second.point[4]-first.point[4]>=first.width)
    second.OnClick()
    assert(m.plannedStop==2 and not h.land.enabled)
    now=2272;FlushDeadlines()
    assert(h.land.enabled and early==before+1)
    S.editMode=true;m:Refresh()
    assert(not m.plannedStop and not second.mouse and not h.land.enabled)
    S.editMode=false;m:Refresh()
    second.OnClick()
    TaxiRequestEarlyLanding()
    assert(not m.plannedStop and h.landText.text=="Landing requested")
    Landed(2290)
    c.width,c.fontSize=340,12
    state.timings["A > B"],state.timings["B > C"]=20,40
    trip.legs[1].reachable=false
    TakeOff(2300)
    assert(not first.enabled and second.enabled)
    second.OnClick()
    c.showStops=false;m:Refresh()
    assert(not m.plannedStop and not second.shown)
    c.showStops=true;m:Refresh()
    second.OnClick()
    c.displayStyle=1;m:Refresh()
    assert(not second.shown and not m.plannedStop and h.landText.text=="Land at next stop")
    Landed(2400)
    m.active=false;m:Disable()
    wipe(state.timings)
end

-- The bundled data is loaded by the QoL TOC and stays off Retail.
local manifest=assert(io.open(qol.."MSUF_Suite_QualityOfLife_Mainline.toc","rb"))
local contents=manifest:read("*a"):gsub("\r\n","\n")
manifest:close()
assert(contents:find("Forever\\ForeverFlightTimes.lua\nForever\\ForeverFlightDistances.lua\n"
        .. "Navigation\\FlightTimerData.lua\nNavigation\\FlightJourney.lua\nNavigation\\FlightTimer.lua",1,true),
    "flight timer dependencies are missing from the load graph")
-- Slots are per map, and labels are localized. Only native taxi IDs match
-- the bundled routes. Capture a modern map without legacy enumeration.
Enum.UIMapSystem={Taxi=1,Adventure=2}
UnitFactionGroup=function() return "Horde" end
GetTaxiMapID=function() return 101 end
C_Map={GetBestMapForUnit=function() return 202 end}
local expectedMap=101
local entries={
    {slotIndex=3,nodeID=58,name="Zoramgar-Außenposten",state=1},
    {slotIndex=1,nodeID=23,name="Orgrimmar",state=0},
    {slotIndex=2,nodeID=61,name="Splitterholzposten",state=1},
    {slotIndex=2,nodeID=25,name="Transition",state=1,isMapLayerTransition=true},
    {slotIndex=2,nodeID=25,name="Restricted",state=1,restricted=true},
    {slotIndex=2,nodeID="secret",name="Secret ID",state=1},
}
C_TaxiMap={GetAllTaxiNodes=function(mapID)
    assert(mapID==expectedMap,"queried the wrong flight map")
    return entries
end}
NumTaxiNodes=function() return 0 end
m.active=true;m:Enable()
events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",Enum.UIMapSystem.Adventure)
local route="Orgrimmar > Splitterholzposten > Zoramgar-Außenposten"
GameTooltip.owner={pinTemplate="FlightMap_FlightPointPinTemplate",taxiNodeData=entries[1]}
GameTooltip.scripts.OnShow(GameTooltip)
assert(GameTooltip.line==route.." (4:15)","the tooltip did not sum the selected flight legs")
events.TAXIMAP_CLOSED(m) -- the native selection may close the map before the post-hook
TakeOff(800)
assert(m.binding.enabled and m.duration.finish==1055 and Running()==0,
    "a first Forever flight had no countdown from the bundled data")
Landed(1060)
assert(state.timings[route]==260,"the bundled estimate prevented learning the actual flight")
TakeOff(1100)
assert(m.binding.enabled and m.duration.finish==1360,"a learned route lost priority over the estimate")
now=1120
m.host.land.OnClick()
assert(m.binding.enabled and m.duration.finish==1189 and m.host.time.text=="69" and Running()==0,
    "early landing did not replace the full ETA with the remaining time to the first stop")
assert(m.host.title.text=="Orgrimmar > Splitterholzposten" and not m.host.route.shown
    and m.host.status.text=="Estimated time","the card did not show the estimated landing point")
Landed(1190)
assert(state.timings[route]==260,"an early landing overwrote the learned route")
assert(not next(deadlines),"landing kept the shortened estimate pending")
local firstLeg="Orgrimmar > Splitterholzposten"
assert(not state.timings[firstLeg],"an unconfirmed early landing taught a leg time")

-- The native leave button uses the same request, including in Timer bar mode.
m.config.displayStyle,m.config.replaceXPBar=2,false
m:Refresh()
state.timings[firstLeg]=95
TakeOff(1400)
now=1430
TaxiRequestEarlyLanding()
local timer=m.host.bar.timer
assert(m.host.title.text=="Splitterholzposten" and m.host.time.text=="65"
    and timer and timer.finish==1495 and timer.length==95,"the bar did not use the learned ETA to land")
now=1500
TaxiRequestEarlyLanding()
m:Refresh()
assert(m.host.bar.timer==timer and m.host.title.text=="Splitterholzposten",
    "a repeated request or refresh changed the selected landing point")
now=1506;FlushDeadlines()
assert(m.host.title.text=="Land at next stop" and not m.host.bar.timer and Running()==1,
    "a missed estimated landing point kept its stale countdown")
Landed(1510)
assert(state.timings[firstLeg]==95 and state.timings[route]==260,"early landing wrote a saved time")
m.config.displayStyle,m.config.replaceXPBar=1,true
m:Refresh()
TakeOff(1600)
now=1700
TaxiRequestEarlyLanding()
assert(m.binding.enabled and m.duration.finish==1860 and m.host.title.text=="Orgrimmar > Zoramgar-Außenposten",
    "early landing after the estimated first stop did not move on to the next stop")
Landed(1860)

now=1900;hooks.TakeTaxiNode(2);taxi=true;Fire("UNIT_FLAGS","player")
now=1910
TaxiRequestEarlyLanding()
assert(m.binding.enabled and m.duration.finish==1995 and m.host.title.text=="Orgrimmar > Splitterholzposten",
    "early landing dropped the known ETA on a direct flight")
Landed(1996)
state.timings[firstLeg]=nil

-- The native request can arrive before Suite sees the first taxi flag.
now=2050;hooks.TakeTaxiNode(3)
TaxiRequestEarlyLanding()
assert(not m.earlyLanding,"a request on the ground marked the next trip as shortened")
Fire("PLAYER_CONTROL_LOST")
now=2051;taxi=true
TaxiRequestEarlyLanding()
assert(m.binding.enabled and m.duration.finish==2139,"a landing request before UNIT_FLAGS missed the current trip")
Landed(2140)

entries[3].state=2
events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",Enum.UIMapSystem.Adventure)
TakeOff(2100)
now=2120
TaxiRequestEarlyLanding()
assert(m.binding.enabled and m.duration.finish==2360 and m.host.title.text=="Orgrimmar > Zoramgar-Außenposten",
    "an unavailable intermediate stop was picked as a landing point")
Landed(2360)
entries[3].state=1

-- A legacy taxi map uses the player's UiMap. With no known leg chain use
-- the measured endpoint pair. An unknown destination still learns normally.
state.timings[route]=nil
expectedMap=202
NumTaxiNodes=function() return 3 end
nodes[1][1],nodes[2][1],nodes[3][1]=entries[2].name,entries[3].name,entries[1].name
entries[3].nodeID=99999
events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",Enum.UIMapSystem.Taxi)
hooks.TaxiNodeOnButtonEnter(Widget())
assert(GameTooltip.line==route.." (4:10)","a known endpoint pair was lost when a leg was missing on TaxiFrame")
TakeOff(2000)
now=2020
TaxiRequestEarlyLanding()
assert(not m.binding.enabled and Running()==1 and m.host.status.text=="Elapsed time",
    "a full-route estimate was used to guess past an untimed intermediate stop")
assert(m.host.title.text=="Land at next stop" and not m.host.route.shown,
    "an unknown landing point still showed the original destination and stops")
Landed(2030)
entries[1].nodeID=99998
events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",Enum.UIMapSystem.Taxi)
TakeOff(1200)
assert(not m.binding.enabled and Running()==1,"a route with no data invented a countdown")
Landed(1220)
assert(state.timings[route]==20,"a missing route could not learn its own time")

-- Keep only SavedVariables and the native taxi/clock across new UI instances.
local function CopySaved(value)
    if type(value) ~= "table" then return value end
    local copy={}
    for key,child in pairs(value) do copy[key]=CopySaved(child) end
    return copy
end
local function SaveForReload(at)
    now=at
    Fire("PLAYER_LOGOUT")
    return CopySaved(state)
end
local function Boot(at, saved, loginKind, inFlight)
    local config,context=m.config,m.context
    m.active=false;m:Disable()
    wipe(events);wipe(hooks)
    assert(not next(deadlines) and Running()==0,"shutdown left a timer behind")
    state,now,taxi=saved,at,inFlight
    private.NS.startingModules,private.NS.loginKind=true,loginKind
    m=LoadTimer()
    m.active,m.config,m.context=true,config,context
    m:Enable()
    private.NS.startingModules=nil
end

entries[3].nodeID,entries[1].nodeID=61,58
expectedMap=101
events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",Enum.UIMapSystem.Adventure)
m.config.displayStyle,m.config.replaceXPBar=2,false
m:Refresh()
state.timings[route]=260
TakeOff(2400)
local saved=SaveForReload(2420)
Boot(2427,saved,nil,true)
assert(not m.host.shown and not m.departed and events.UNIT_FLAGS,"startup committed a taxi before learning the login kind")
private.NS.loginKind="reload"
Fire("PLAYER_ENTERING_WORLD",false,true)
assert(m.departed==2400 and m.host.bar.timer and m.host.bar.timer.finish==2660 and m.host.bar.timer.length==260
    and m.host.time.text=="233" and m.host.title.text=="Zoramgar-Außenposten",
    "reload reset the flight's native countdown or bar")
assert(not state.flight and not m.flightTimes and not m.flightDistances and Running()==0 and not m.host.OnUpdate,
    "reload kept its snapshot, loaded static data eagerly or started Lua updates")
local reloadTimeReads=timeReads
for _=1,1000 do Fire("UNIT_FLAGS","player") end
assert(timeReads==reloadTimeReads and Running()==0,"restored taxi flags read the clock or started polling")

now=2440
TaxiRequestEarlyLanding()
assert(m.host.bar.timer and m.host.bar.timer.finish==2489,"reload lost the bundled time to the next stop")
saved=SaveForReload(2450)
Boot(2456,saved,"reload",false)
assert(not m.host.shown and events.UNIT_FLAGS,"the startup taxi flag could not arrive after enabling")
saved=SaveForReload(2457)
Boot(2459,saved,"reload",false)
taxi=true;Fire("UNIT_FLAGS","player")
assert(m.earlyLanding and m.host.bar.timer and m.host.bar.timer.finish==2489 and m.host.time.text=="30"
    and m.host.title.text=="Splitterholzposten","two reloads before the taxi flag lost the shortened flight")
saved=SaveForReload(2492)
Boot(2500,saved,"reload",true)
assert(m.departed==2400 and m.earlyLanding and not m.host.bar.timer and m.host.time.text=="1:40",
    "reload restarted a stale early landing estimate")
Landed(2510)
assert(state.timings[route]==260 and not events.PLAYER_LOGOUT and not next(deadlines),
    "landing after reload wrote a shortened time or kept a handler")

-- A tracked flight without a route still retains the original elapsed start.
now=2700;taxi=true;Fire("PLAYER_ENTERING_WORLD")
saved=SaveForReload(2710)
clockFormat={{property=2}}
Boot(2712,saved,"reload",true)
assert(m.departed==2700 and m.binding.textFormat=="{}" and m.duration.start==2700 and Running()==0,
    "reload reset the elapsed clock or added a Lua ticker")
Landed(2730)
clockFormat=nil

-- A login or a different character must never adopt a previous flight.
state.flight={guid=guid,departed=2800,savedAt=2810}
saved=CopySaved(state)
Boot(2812,saved,"login",true)
assert(m.departed==2812 and not state.flight,"a normal login adopted a saved departure")
Landed(2820)
state.flight={guid="Player-2-foreign",departed=2800,savedAt=2810}
Boot(2830,CopySaved(state),"reload",true)
assert(m.departed==2830 and not state.flight,"reload adopted a different character's flight")
Landed(2840)
state.flight={guid=guid,departed=2800,savedAt=2840}
Boot(2842,CopySaved(state),"reload",false)
now=2848;taxi=true;FlushDeadlines()
assert(m.departed==2800 and m.resumed,"the startup deadline dropped a late taxi flag without an event")
Landed(2850)
state.flight={guid=guid,departed=2800,savedAt=2850}
Boot(2852,CopySaved(state),"reload",false)
now=2858;FlushDeadlines()
assert(not m.resume and not events.UNIT_FLAGS and not events.PLAYER_LOGOUT and Running()==0,
    "a grounded reload with a snapshot kept listening after its startup window")
taxi=true;Fire("PLAYER_ENTERING_WORLD")
assert(m.departed==2858,"a later untracked flight adopted the expired reload record")
Landed(2860)
m.config.displayStyle=1
m:Refresh()

do
    local previousEntries, previousCount=entries,NumTaxiNodes
    expectedMap=101
    NumTaxiNodes=function() return 0 end
    local ids={45,12,5,3276,8,16,43}
    local names={"Nethergarde Keep","Darkshire","Lakeshire","Farholde Keep","Thelsamar","Refuge Pointe","Aerie Peak"}
    local key=table.concat(names," > ")
    entries={}
    for i,id in ipairs(ids) do
        entries[i]={slotIndex=i,nodeID=id,name=names[i],state=i==1 and 0 or 1}
    end
    UnitFactionGroup=function() return "Alliance" end
    m.flightTimes=nil
    events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",Enum.UIMapSystem.Adventure)
    GameTooltip.owner={pinTemplate="FlightMap_FlightPointPinTemplate",taxiNodeData=entries[7]}
    GameTooltip.scripts.OnShow(GameTooltip)
    assert(GameTooltip.line==key.." (~11:31)","the route via Farholde Keep had no first-trip estimate")
    assert(m.flightTimes[5][3276]==131,"the latest recorded Lakeshire–Farholde time was not used")
    assert(m.routes[4].estimate==282 and not m.routes[4].approximate,
        "a complete chain of recorded legs was replaced by a distance estimate")
    now=2900;hooks.TakeTaxiNode(7);taxi=true;Fire("UNIT_FLAGS","player")
    assert(m.duration.finish==3591 and m.host.status.text=="Estimated time" and Running()==0,
        "the first trip did not start an estimated native countdown")
    saved=SaveForReload(2920)
    for style=3,4 do
        m.config.displayStyle=style
        Boot(2930,CopySaved(saved),"reload",true)
        local host=m.host
        assert(m.legTotal==691 and m.duration.finish==3591 and host.nextStop.text=="Next stop (Darkshire)",
            "reload lost the distance-timed stops on the estimated journey")
        for i=1,5 do
            local pin=host.stopPins[i]
            assert(host.stops[i].shown and pin.shown and pin.mouse and pin.enabled,"reload lost a selectable stop")
        end
        host.stopPins[1].OnClick()
        assert(m.plannedStop==1 and m.confirmStop==1,"the first stop could not be selected after reload")
        host.stopPins[1].OnClick()
        now=2992
        FlushDeadlines()
        assert(m.nextLeg==2 and host.nextStop.text=="Next stop (Lakeshire)","the restored journey did not advance")
    end
    local learned=CopySaved(saved)
    learned.timings["Farholde Keep > Thelsamar"]=173
    Boot(2930,learned,"reload",true)
    assert(m.legTotal==691 and not m.flightDistances,"a fully timed journey loaded distances on reload")
    m.config.displayStyle=1
    Boot(2930,saved,"reload",true)
    assert(m.duration.finish==3591 and m.host.status.text=="Estimated time" and Running()==0,
        "reload lost the estimated countdown")
    now=3200;TaxiRequestEarlyLanding()
    assert(not m.binding.enabled and m.host.status.text=="Elapsed time",
        "a rough leg estimate was used to guess the early landing point")
    Landed(3300)
    assert(not state.timings[key] and not next(deadlines),"early landing retained the ETA or taught a partial time")

    m.config.displayStyle=2
    m:Refresh()
    events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",Enum.UIMapSystem.Adventure)
    now=4000;hooks.TakeTaxiNode(7);taxi=true;Fire("UNIT_FLAGS","player")
    assert(m.host.bar.timer.finish==4691 and m.binding.formatter.points[1].format=="~%d:%02d",
        "the Timer bar did not mark its first-trip countdown as estimated")
    clockFormat={{property=2}}
    now=4692;FlushDeadlines()
    assert(not m.host.bar.timer and m.duration.start==4000 and m.binding.textFormat=="{}" and Running()==0,
        "an overrun stayed on the expired countdown or started polling")
    clockFormat=nil
    Landed(4720)
    assert(state.timings[key]==720 and not next(deadlines),"the overrun prevented learning the completed route")
    now=4800;hooks.TakeTaxiNode(7);taxi=true;Fire("UNIT_FLAGS","player")
    assert(m.duration.finish==5520 and m.binding.formatter.points[1].format=="%d:%02d",
        "the learned route did not replace the distance estimate")
    Landed(5520)
    m.config.displayStyle=1
    m:Refresh()
    UnitFactionGroup=function() return "Horde" end
    m.flightTimes=nil
    entries,NumTaxiNodes=previousEntries,previousCount
end

-- TaxiFrame's nodes: Forever 1.60.1 fills their tooltip in the global TaxiNodeOnButtonEnter, 1.60.2 in the
-- button's own OnEnter. Both own the tooltip by the button and show it; the route joins it once.
do
    TaxiRouteMap,expectedMap=Widget(),202
    local node,lines=Widget(TaxiRouteMap),0
    local AddLine=GameTooltip.AddLine
    GameTooltip.AddLine=function(...) lines=lines+1;return AddLine(...) end
    local function Hover(owner)
        lines,GameTooltip.line,GameTooltip.owner=0,nil,owner
        GameTooltip.scripts.OnShow(GameTooltip)
        if TaxiNodeOnButtonEnter and owner==node then hooks.TaxiNodeOnButtonEnter(owner) end
    end
    local handler=TaxiNodeOnButtonEnter
    for _,global in ipairs({handler,false}) do
        TaxiNodeOnButtonEnter=global or nil
        Boot(6000,CopySaved(state),nil,false)
        events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",Enum.UIMapSystem.Taxi)
        local label=global and "with" or "without"
        Hover(node)
        assert(lines==1 and GameTooltip.line:find(m.routes[3].key,1,true)==1,
            "a TaxiFrame node "..label.." the global handler got "..lines.." route lines")
        Hover(Widget())
        assert(lines==0,"another frame's tooltip got a route line")
        node.forbidden=true
        GameTooltip.line,lines=nil,0
        GameTooltip.scripts.OnShow(GameTooltip)
        assert(lines==0,"a forbidden owner was read")
        node.forbidden=nil
        m.config.routePreview=false
        Hover(node)
        assert(lines==0,"the preview switch ignored the TaxiFrame node")
        m.config.routePreview=true
        events.TAXIMAP_CLOSED(m)
        GameTooltip.ownerReads=0
        GameTooltip.owner=node
        GameTooltip.scripts.OnShow(GameTooltip)
        assert(GameTooltip.ownerReads==0,"a tooltip with no taxi map open was read")
        FlushDeadlines()
        TakeOff(6100)
        assert(m.host.shown and m.current==m.routes[3],"the chosen TaxiFrame route did not start "..label.." the handler")
        Landed(6101)
    end
    local before=hooks.TakeTaxiNode
    m:Disable();m:Enable()
    assert(hooks.TakeTaxiNode==before,"switching the module on again hooked the client twice")
    TaxiNodeOnButtonEnter=handler
    GameTooltip.AddLine,GameTooltip.owner=AddLine,nil
end

local Strict=dofile(root .. "/tools/tests/suite_test_support.lua").StrictSecrets(root)
Strict.Install()
Strict.GUARD_NAMES.falsy.Public=true
Strict.GUARD_NAMES.falsy.Finite=true
S.Public=function(value) return not issecretvalue(value) end
local secretNumber=Strict.New("number")
local secretBoolean=Strict.New("boolean")
local secretText=Strict.New("string")
local stop=Strict.Watch(qol.."Navigation/FlightTimerData.lua",{strict=true})
expectedMap=202
entries[1].nodeID,entries[3].nodeID=99998,99999
entries[4]={slotIndex=secretNumber,nodeID=61,name="Restricted slot",state=1}
entries[5]={slotIndex=2,nodeID=secretNumber,name="Restricted node",state=1}
entries[6]={slotIndex=2,nodeID=61,name=secretText,state=1}
entries[7]={slotIndex=2,nodeID=61,name="Restricted transition",state=1,isMapLayerTransition=secretBoolean}
entries[8]={slotIndex=2,nodeID=99999,name="Restricted state",state=secretNumber}
events.TAXIMAP_OPENED(m,"TAXIMAP_OPENED",secretNumber)
local violations=stop()
assert(#violations==0 and not m.routes[3].estimate,
    "secret taxi metadata influenced a route estimate: "..table.concat(violations," | "))
m.config.frameAnchor = "target"
S.MoverParent = function() error("disable recreated the flight timer attachment") end
m.active=false;m:Disable()
print("suite_flight_timer_contract: OK")
