local root=assert(arg[1],"repository root required")
-- Offline contract for the action bar runtime (MSUF_Suite_Modules/ActionBars).
-- The harness emulates the secure environment: restricted snippets run in a
-- sandbox that only offers the restricted API, state drivers resolve macro
-- conditions, wrapped scripts follow SecureHandlers.lua, and every protected
-- write from insecure code during combat raises ADDON_ACTION_BLOCKED.
-- Secret values are sentinels that raise on comparison, arithmetic,
-- concatenation, indexing and tostring.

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
-- A secret value is no accessible table (12.x canaccesstable).
canaccesstable=function(value) return type(value)=="table" and not IsSecret(value) end

------------------------------------------------------------------ callback isolation
-- The client's securecallfunction reports an error to the error handler and
-- returns nothing; the caller goes on. Here errors still raise unless a test
-- expects one; a coroutine then holds the error back from the caller.
local dispatch={expect=false,errors={},calls=0}
securecallfunction=function(fn,...)
    dispatch.calls=dispatch.calls+1
    if not dispatch.expect then return fn(...) end
    local results={coroutine.resume(coroutine.create(fn),...)}
    if results[1] then return unpack(results,2,table.maxn(results)) end
    dispatch.errors[#dispatch.errors+1]=tostring(results[2])
end

------------------------------------------------------------------ clock, timers, combat
local combat,secure=false,0
local now=100
InCombatLockdown=function() return combat end
UnitAffectingCombat=function(unit) return unit=="player" and combat end
GetTime=function() return now end
local timers={}
C_Timer={After=function(delay,fn) timers[#timers+1]={at=now+(delay or 0),fn=fn} end}
local function RunTimers()
    local guard=0
    while #timers>0 do
        guard=guard+1;assert(guard<500,"timer loop")
        table.sort(timers,function(a,b) return a.at<b.at end)
        local timer=table.remove(timers,1)
        if timer.at>now then now=timer.at end
        timer.fn()
    end
end
-- One frame: only the timers already due run; later ones stay queued.
local function RunDue()
    local guard=0
    while true do
        guard=guard+1;assert(guard<500,"timer loop")
        local index
        for i=1,#timers do if timers[i].at<=now then index=i;break end end
        if not index then return end
        table.remove(timers,index).fn()
    end
end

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

------------------------------------------------------------------ frames
local Frame,Region={},{}
Frame.__index=Frame;Region.__index=Region
local nextId,created=0,0
local function IsProtected(frame)
    if frame.explicit or frame.implicit then return true end
    for child in pairs(frame.children or {}) do if IsProtected(child) then return true end end
    return false
end
local function Guard(frame,what)
    if combat and secure==0 and IsProtected(frame) then error("ADDON_ACTION_BLOCKED: "..what.." "..tostring(frame.name),3) end
end
local function Visible(frame)
    while frame do
        if not frame.shown then return false end
        frame=frame.parent
    end
    return true
end
local function EffectiveAlpha(region)
    local alpha=region.alpha
    local parent=region.parent
    while parent do
        alpha=alpha*parent.alpha
        parent=parent.parent
    end
    return alpha
end
local function Fire(frame,script,...)
    local handler=frame.scripts[script]
    if handler then handler(frame,...) end
    local hooks=frame.hooks[script]
    if hooks then
        -- Post-hooks are addon code: insecure even inside secure dispatch.
        local saved=secure;secure=0
        for i=1,#hooks do hooks[i](frame,...) end
        secure=saved
    end
end
local function NewRegion(kind,parent)
    return setmetatable({kind=kind,parent=parent,shown=true,alpha=1,points={}},Region)
end
function Region:SetTexture(value) self.texture=value;self.atlas=nil end
function Region:GetTexture() return self.texture end
function Region:SetAtlas(value) self.atlas=value end
function Region:GetAtlas() return self.atlas end
function Region:SetColorTexture(r,g,b,a) self.color={r,g,b,a};self.texture="color" end
function Region:SetVertexColor(r,g,b,a) assert(not IsSecret(r),"vertex color from a secret");self.vertex={r,g,b,a} end
function Region:SetDesaturation(value) self.desaturation=value end
function Region:SetTexCoord(...) self.coords={...} end
function Region:SetSnapToPixelGrid(snap) self.snap=snap;self.snapWrites=(self.snapWrites or 0)+1 end
function Region:SetTexelSnappingBias(bias) self.bias=bias;self.biasWrites=(self.biasWrites or 0)+1 end
function Region:SetAlpha(value) self.alpha=value end
function Region:GetAlpha() return self.alpha end
function Region:Show() self.shown=true end
function Region:Hide() self.shown=false end
function Region:SetShown(value) self.shown=value and true or false end
function Region:IsShown() return self.shown end
function Region:SetSwipeTexture(texture) self.swipeTexture=texture end
function Region:SetPoint(...) self.points[#self.points+1]={...} end
function Region:ClearAllPoints() self.points={} end
function Region:SetAllPoints(target) self.points={{"ALL",target}} end
function Region:SetSize(w,h) self.width,self.height=w,h end
function Region:SetWidth(w) self.width=w end
function Region:SetHeight(h) self.height=h end
function Region:GetWidth() return self.width end
function Region:GetHeight() return self.height end
function Region:IsProtected() return false end
function Region:SetDrawLayer() end
function Region:SetBlendMode(mode) self.blend=mode end
function Region:GetBlendMode() return self.blend or "BLEND" end
function Region:SetRotation(value) self.rotation=value end
function Region:AddMaskTexture(mask) self.mask=mask end
function Region:RemoveMaskTexture(mask) self.unmasked=mask end
function Region:SetFont(path,size,flags) self.font={path,size,flags};return true end
function Region:SetText(value) self.text=value end
function Region:GetText() return self.text end
function Region:SetTextColor(r,g,b) self.textColor={r,g,b} end
function Region:SetShadowOffset(x,y) self.shadowOffset={x,y} end
function Region:SetShadowColor(r,g,b,a) self.shadowColor={r,g,b,a} end
function Region:SetJustifyH() end
function Region:SetWordWrap() end

local TEMPLATES={}
local allFrames={}
local function NewFrame(kind,name,parent,templates)
    nextId=nextId+1;created=created+1
    local frame=setmetatable({kind=kind,name=name,id=nextId,attrs={},scripts={},hooks={},children={},points={},events={},
        shown=true,alpha=1,width=0,height=0,mouse=true,level=1},Frame)
    allFrames[#allFrames+1]=frame
    if parent then frame.parent=parent;parent.children[frame]=true end
    if name then _G[name]=frame end
    if type(templates)=="string" then
        for template in templates:gmatch("[^,%s]+") do assert(TEMPLATES[template],"unknown template "..template)(frame) end
    end
    return frame
end
CreateFrame=NewFrame
function Frame:GetName() return self.name end
function Frame:IsForbidden() return false end
function Frame:IsProtected() return IsProtected(self),self.explicit==true end
function Frame:GetParent() return self.parent end
function Frame:SetParent(parent)
    Guard(self,"SetParent")
    if self.parent then self.parent.children[self]=nil end
    self.parent=parent
    if parent then parent.children[self]=true end
    self.reparented=(self.reparented or 0)+1
    self.securelyReparented=secure>0
end
function Frame:GetChildren()
    local list={}
    for child in pairs(self.children) do list[#list+1]=child end
    table.sort(list,function(a,b) return a.id<b.id end)
    return unpack(list)
end
-- A frame that becomes visible or invisible passes OnShow/OnHide on to its
-- shown children, which change visibility with it (the client does the same).
local function Cascade(frame,script)
    Fire(frame,script)
    for _,child in ipairs({frame:GetChildren()}) do
        if child.shown then Cascade(child,script) end
    end
end
function Frame:Show()
    Guard(self,"Show")
    local was=Visible(self)
    self.shown=true
    if not was and Visible(self) then Cascade(self,"OnShow") end
end
function Frame:Hide()
    Guard(self,"Hide")
    self.hideCalls=(self.hideCalls or 0)+1
    local was=Visible(self)
    self.shown=false
    if was then Cascade(self,"OnHide") end
end
function Frame:SetShown(value) if value then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return Visible(self) end
function Frame:SetAlpha(value) self.alpha=value end
function Frame:GetAlpha() return self.alpha end
function Frame:SetIgnoreParentAlpha(value) self.ignoreParentAlpha=value end
function Frame:SetPoint(...) Guard(self,"SetPoint");self.points[#self.points+1]={...} end
function Frame:ClearAllPoints() Guard(self,"ClearAllPoints");self.points={} end
function Frame:SetAllPoints(target) Guard(self,"SetAllPoints");self.points={{"ALL",target}} end
function Frame:GetPoint(i) local point=self.points[i or 1];if point then return unpack(point) end end
function Frame:GetNumPoints() return #self.points end
function Frame:SetSize(w,h) Guard(self,"SetSize");self.width,self.height=w,h end
function Frame:SetWidth(w) Guard(self,"SetWidth");self.width=w end
function Frame:SetHeight(h) Guard(self,"SetHeight");self.height=h end
function Frame:GetWidth() return self.width end
function Frame:GetHeight() return self.height end
function Frame:GetSize() return self.width,self.height end
function Frame:GetCenter() return self.cx,self.cy end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetScale() return 1 end
function Frame:SetAttribute(name,value)
    Guard(self,"SetAttribute "..tostring(name))
    self.attrs[name]=value
    Fire(self,"OnAttributeChanged",name,value)
end
function Frame:GetAttribute(name) return self.attrs[name] end
function Frame:SetScript(script,handler) self.scripts[script]=handler end
function Frame:GetScript(script) return self.scripts[script] end
function Frame:HookScript(script,handler)
    self.hooks[script]=self.hooks[script] or {}
    table.insert(self.hooks[script],handler)
end
function Frame:HasScript() return true end
function Frame:RegisterEvent(event) self.events[event]=true end
function Frame:UnregisterEvent(event) self.events[event]=nil end
function Frame:UnregisterAllEvents() self.events={};self.strippedEvents=true end
function Frame:EnableMouse(value) Guard(self,"EnableMouse");self.mouse=value and true or false end
function Frame:IsMouseEnabled() return self.mouse end
function Frame:EnableMouseMotion(value) Guard(self,"EnableMouseMotion");self.motion=value end
function Frame:SetPropagateMouseMotion(value) Guard(self,"SetPropagateMouseMotion");self.propagateMotion=value end
function Frame:SetMouseClickEnabled(value) Guard(self,"SetMouseClickEnabled");self.mouseClick=value and true or false end
function Frame:SetMouseMotionEnabled(value) Guard(self,"SetMouseMotionEnabled");self.motion=value and true or false end
function Frame:IsMouseOver() return self.mouseOver==true end
function Frame:SetFrameStrata(value) self.strata=value end
function Frame:GetFrameStrata() return self.strata or "MEDIUM" end
function Frame:StopAnimating() self.animationStops=(self.animationStops or 0)+1 end
function Frame:SetFrameLevel(value) self.level=value end
function Frame:GetFrameLevel() return self.level end
function Frame:RegisterForClicks(...) self.clickTypes={...} end
function Frame:RegisterForDrag() end
function Frame:GetID() return self.nativeID or 0 end
function Frame:SetChecked(value) assert(not IsSecret(value));self.checked=value and true or false end
function Frame:GetChecked() return self.checked end
function Frame:SetButtonState(state) self.state=state end
function Frame:GetNormalTexture() return self.NormalTexture end
function Frame:GetPushedTexture() return self.PushedTexture end
function Frame:GetHighlightTexture() return self.HighlightTexture end
function Frame:GetCheckedTexture() return self.CheckedTexture end
function Frame:CreateMaskTexture() return NewRegion("MaskTexture",self) end
function Frame:SetHighlightTexture(file) self.HighlightTexture=NewRegion("Texture",self);self.HighlightTexture:SetTexture(file) end
function Frame:SetNormalAtlas(atlas) self.normalAtlas=atlas end
function Frame:SetPushedAtlas(atlas) self.pushedAtlas=atlas end
function Frame:SetDisabledAtlas(atlas) self.disabledAtlas=atlas end
function Frame:SetHighlightAtlas(atlas) self.highlightAtlas=atlas end
-- Button:Click runs the button's OnClick like a click on it.
function Frame:Click(button) Fire(self,"OnClick",button or "LeftButton",false) end
function Frame:CreateTexture(_,layer) local region=NewRegion("Texture",self);region.layer=layer;return region end
function Frame:CreateFontString(_,layer) local region=NewRegion("FontString",self);region.layer=layer;return region end
-- Cooldown sinks. SetCooldown refuses secrets (AllowedWhenUntainted).
function Frame:SetCooldown(start,duration,modRate)
    assert(not IsSecret(start) and not IsSecret(duration) and not IsSecret(modRate),"secret passed to SetCooldown")
    self.cooldown={start,duration};self.object=nil
end
function Frame:SetCooldownFromDurationObject(object)
    assert(type(object)=="table" and object.duration,"not a duration object")
    if object.zero then
        if self.object or self.cooldown then self:Clear() end
    else
        self.object=object;self.cooldown=nil
    end
end
function Frame:Clear() self.object,self.cooldown=nil,nil;self.clears=(self.clears or 0)+1 end
function Frame:SetSwipeColor(...) self.swipe={...} end
function Frame:SetDrawEdge() end
function Frame:SetSwipeTexture(texture) self.swipeTexture=texture end
function Frame:GetChecked() return self.checked end
function Frame:SetDrawBling() end
function Frame:SetHideCountdownNumbers(value) self.hideNumbers=value end
function Frame:GetCountdownFontString() self.countdown=self.countdown or NewRegion("FontString",self);return self.countdown end

------------------------------------------------------------------ restricted environment
local Handles=setmetatable({},{__mode="k"})
local Handle={}
Handle.__index=Handle
local function H(frame)
    if not frame then return nil end
    local handle=Handles[frame]
    if not handle then handle=setmetatable({frame=frame},Handle);Handles[frame]=handle end
    return handle
end
local function Usable(handle)
    if combat and not IsProtected(handle.frame) then error("Invalid frame handle") end
    return handle.frame
end
local actions,special,pressHold,modified={},{},{},{}
-- slot -> "has" or "kind": that answer is a client secret (TestSlotChangeDedupe).
local secretAction={}
local pickupModifier, pickupWrites = "SHIFT", 0
GetModifiedClick = function(action)
    assert(action == "PICKUPACTION")
    return pickupModifier
end
SetModifiedClick = function(action, value)
    assert(action == "PICKUPACTION")
    pickupModifier, pickupWrites = value, pickupWrites + 1
end
local barPage=1
local RENV={tonumber=tonumber,tostring=tostring,floor=math.floor,
    SecureCmdOptionParse=function(test) assert(test=="[combat] 1") return combat and "1" or nil end,
    HasAction=function(slot) return actions[slot]~=nil end,
    GetActionInfo=function(slot) local a=actions[slot];if a then return a.kind,a.id,a.sub end end,
    IsPressHoldReleaseSpell=function(id) return pressHold[id]==true end,
    IsModifiedClick=function(what) return modified[what]==true end,
    GetActionBarPage=function() return barPage end,
    HasVehicleActionBar=function() return special.vehicle==true end,GetVehicleBarIndex=function() return 12 end,
    HasOverrideActionBar=function() return special.override==true end,GetOverrideBarIndex=function() return 18 end,
    HasTempShapeshiftActionBar=function() return special.temp==true end,GetTempShapeshiftBarIndex=function() return 16 end,
    HasBonusActionBar=function() return special.bonus~=nil end,GetBonusBarIndex=function() return 6+(special.bonus or 0) end}
local NILABLE={newstate=true,stateid=true,message=true,scriptid=true,button=true,down=true,kind=true,value=true}
local snippetRuns=0
local function RunSnippet(frame,body,vars,control,...)
    assert(type(body)=="string","snippet body missing")
    local fn=assert(loadstring(body))
    local env=setmetatable({self=H(frame),control=H(control or frame)},{__index=function(_,key)
        local value=RENV[key]
        if value==nil and not NILABLE[key] then error("restricted snippet read unknown global "..tostring(key),2) end
        return value
    end,__newindex=function(_,key) error("restricted snippet wrote global "..tostring(key),2) end})
    for key,value in pairs(vars) do rawset(env,key,value) end
    setfenv(fn,env)
    snippetRuns=snippetRuns+1
    secure=secure+1
    local results={fn(...)}
    secure=secure-1
    return unpack(results)
end
function Handle:ClearBindings() ClearOverrideBindings(Usable(self)) end
function Handle:SetBindingClick(priority,key,name,button)
    SetOverrideBindingClick(Usable(self),priority,key,name,button)
end
function Handle:GetAttribute(name) assert(not name:match("^_"),"restricted read of "..name);return Usable(self).attrs[name] end
function Handle:SetAttribute(name,value) assert(not name:match("^_"),"restricted write of "..name);Usable(self):SetAttribute(name,value) end
function Handle:GetFrameRef(label) return Usable(self).attrs["frameref-"..label] end
function Handle:Show(skip) local frame=Usable(self);frame:Show();if not skip then frame:SetAttribute("statehidden",nil) end end
function Handle:Hide(skip) local frame=Usable(self);frame:Hide();if not skip then frame:SetAttribute("statehidden",true) end end
function Handle:IsShown() return Usable(self):IsShown() end
function Handle:IsUnderMouse() return Usable(self).mouseOver==true end
function Handle:RegisterAutoHide(delay) local frame=Usable(self);frame.autoHideDelay=delay;frame.autoHideState="new" end
function Handle:AddToAutoHide(child) Usable(self).autoHidePeer=Usable(child) end
function Handle:UnregisterAutoHide() local frame=Usable(self);frame.autoHideDelay=nil;frame.autoHideState=nil end
function Handle:GetParent() return H(Usable(self).parent) end
function Handle:SetParent(parent) assert(parent.frame.explicit,"SetParent needs an explicitly protected parent");Usable(self):SetParent(parent.frame) end
function Handle:SetAlpha(value) Usable(self):SetAlpha(value) end
function Handle:EnableMouse(value) Usable(self):EnableMouse(value) end
function Handle:RunAttribute(name,...)
    -- RestrictedExecution.BuildRestrictedClosure preserves the receiver via
    -- SelfScrub(self), but applies scrub(...) to ordinary arguments. Our
    -- frame handles are tables standing in for Blizzard's userdata.
    local frame,args,n=Usable(self),{...},select("#",...)
    for i=1,n do
        if getmetatable(args[i])==Handle then args[i]=nil end
    end
    return RunSnippet(frame,frame.attrs[name],{},frame,unpack(args,1,n))
end
function Handle:ChildUpdate(id,message)
    local frame=Usable(self)
    for _,child in ipairs({frame:GetChildren()}) do
        if IsProtected(child) then
            local body=child.attrs["_childupdate-"..id] or child.attrs["_childupdate"]
            if body then RunSnippet(child,body,{scriptid=id,message=message},frame) end
        end
    end
end
local function StateHandler(frame,name,value)
    local id=type(name)=="string" and name:match("^state%-(.+)")
    local body=id and frame.attrs["_onstate-"..id]
    if body then RunSnippet(frame,body,{stateid=id,newstate=value},frame) end
end
local clicks,flyoutUpdates={},0
TEMPLATES.SecureFrameTemplate=function(frame) frame.explicit=true end
TEMPLATES.SecureHandlerBaseTemplate=function(frame) frame.explicit=true end
TEMPLATES.SecureHandlerStateTemplate=function(frame) frame.explicit=true;frame.scripts.OnAttributeChanged=StateHandler end
TEMPLATES.SecureHandlerEnterLeaveTemplate=function(frame)
    frame.explicit=true
    -- Mirrors Blizzard's SecureHandlerTemplates.xml: motion gates the call,
    -- _entered tracks active hover, and SecureHandler_OnSimpleEvent passes only self.
    frame.scripts.OnEnter=function(self,motion)
        if motion then
            self.attrs._entered=true
            local body=self.attrs._onenter
            if body then RunSnippet(self,body,{},self) end
        end
    end
    frame.scripts.OnLeave=function(self,motion)
        if motion and self.attrs._entered then
            self.attrs._entered=nil
            local body=self.attrs._onleave
            if body then RunSnippet(self,body,{},self) end
        end
    end
end
TEMPLATES.SecureActionButtonTemplate=function(frame)
    frame.explicit=true
    frame.scripts.OnClick=function(self,button,down) clicks[#clicks+1]={frame=self,button=button,down=down,keydown=self.attrs.useOnKeyDown,unit=self.attrs.unit} end
end
local function ActionRegions(frame)
    for _,key in ipairs({"icon","IconMask","NormalTexture","PushedTexture","HighlightTexture","CheckedTexture","SlotArt","SlotBackground",
        "Flash","Border","NewActionTexture","SpellHighlightTexture"}) do frame[key]=NewRegion("Texture",frame) end
    frame.HighlightTexture.atlas="UI-HUD-ActionBar-IconFrame-Mouseover"
    -- Mainline/ActionButtonTemplate.xml puts counts and keys on a child
    -- overlay; its OnLoad also exposes those regions on the action button.
    local overlay=NewFrame("Frame",nil,frame)
    frame.TextOverlayContainer=overlay
    for _,key in ipairs({"Count","HotKey"}) do
        overlay[key]=NewRegion("FontString",overlay)
        frame[key]=overlay[key]
    end
    frame.Name=NewRegion("FontString",frame)
    for _,key in ipairs({"cooldown","chargeCooldown","lossOfControlCooldown"}) do frame[key]=NewFrame("Cooldown",nil,frame) end
end
TEMPLATES.ActionButtonTemplate=function(frame)
    ActionRegions(frame)
    -- BaseActionButtonMixin_OnAttributeChanged -> UpdateFlyout.
    frame.scripts.OnAttributeChanged=function() flyoutUpdates=flyoutUpdates+1 end
end
-- Native QuickKeybind.xml/QuickKeybind.lua boundary. The base action template
-- above intentionally has none of these handlers; Blizzard's derived action
-- bar template normally supplies them. Input targets commandName, not a slot.
TEMPLATES.QuickKeybindButtonTemplate=function(frame)
    frame.quickBinding=true
    frame.QuickKeybindHighlightTexture=NewRegion("Texture",frame)
    function frame:QuickKeybindButtonOnUpdate() end
    function frame:QuickKeybindButtonOnEnter()
        if not QuickKeybindFrame.shown then return end
        QuickKeybindFrame:SetSelected(self.commandName,self)
        self.oldUpdateScript=self:GetScript("OnUpdate")
        self:SetScript("OnUpdate",self.QuickKeybindButtonOnUpdate)
        self.changedUpdateScript=true
    end
    function frame:QuickKeybindButtonOnLeave()
        if QuickKeybindFrame.shown then QuickKeybindFrame:SetSelected(nil,nil) end
        if self.changedUpdateScript then
            self:SetScript("OnUpdate",self.oldUpdateScript)
            self.changedUpdateScript=nil
        end
    end
    function frame:QuickKeybindButtonOnClick(input)
        if QuickKeybindFrame.shown and input~="LeftButton" and input~="RightButton" then
            QuickKeybindFrame:OnKeyDown(input)
        end
    end
    function frame:QuickKeybindButtonOnMouseWheel(delta)
        if QuickKeybindFrame.shown then QuickKeybindFrame:OnMouseWheel(delta) end
    end
    function frame:UpdateMouseWheelHandler()
        self:SetScript("OnMouseWheel",QuickKeybindFrame.shown and self.QuickKeybindButtonOnMouseWheel or nil)
    end
    function frame:DoModeChange(on) self.QuickKeybindHighlightTexture:SetShown(on) end
    frame.scripts.OnShow=frame.UpdateMouseWheelHandler
    frame.scripts.OnEnter=frame.QuickKeybindButtonOnEnter
    frame.scripts.OnLeave=frame.QuickKeybindButtonOnLeave
    frame.scripts.OnClick=frame.QuickKeybindButtonOnClick
    -- CreateFrame runs the shown template's OnShow in the client.
    frame:UpdateMouseWheelHandler()
end
ActionButtonSpellAlertMixin={}
TEMPLATES.ActionButtonSpellAlertTemplate=function(frame)
    frame.shown=false
    local function Animation()
        return {Play=function(self) self.playing=true end,Stop=function(self) self.playing=false end}
    end
    frame.ProcStartAnim,frame.ProcLoop=Animation(),Animation()
end
SecureHandlerExecute=function(frame,body)
    assert(not combat,"Cannot use SecureHandlers API during combat")
    assert(frame.explicit,"Header frame must be explicitly protected")
    RunSnippet(frame,body,{},frame)
end
SecureHandlerSetFrameRef=function(frame,label,target)
    assert(not combat,"Cannot use SecureHandlers API during combat")
    frame.attrs["frameref-"..label]=H(target)
end
local pickups={}
local cursor
GetCursorInfo=function() return cursor end
SecureHandlerWrapScript=function(frame,script,header,pre,post)
    assert(not combat and header.explicit,"invalid wrap")
    local original=frame.scripts[script]
    local wrapped
    if script=="OnClick" then
        wrapped=function(self,button,down)
            local newbutton,message=RunSnippet(self,pre,{button=button,down=down},header)
            if newbutton==false then return end
            if newbutton then button=tostring(newbutton) end
            if original then original(self,button,down) end
            if post and message~=nil then RunSnippet(self,post,{message=message},header) end
        end
    elseif script=="OnDragStart" or script=="OnReceiveDrag" then
        wrapped=function(self,button)
            local kind,value=GetCursorInfo()
            local pickup,target=RunSnippet(self,pre,{button=button,kind=kind,value=value},header)
            if pickup==false then return end
            if pickup then assert(pickup=="action");pickups[#pickups+1]=target;return end
            if original then original(self,button) end
        end
    elseif script=="OnShow" or script=="OnHide" then
        -- Wrapped_ShowHide (SecureHandlers.lua): the pre-body runs for a
        -- protected frame (or out of combat), false aborts, then the original
        -- handler, then the post-body when the pre-body returned a message.
        wrapped=function(self,...)
            local allow,message
            if not combat or IsProtected(self) then allow,message=RunSnippet(self,pre,{},header) end
            if allow==false then return end
            if original then original(self,...) end
            if post and message~=nil then RunSnippet(self,post,{message=message},header) end
        end
    else
        error("unexpected wrap "..script)
    end
    frame.scripts[script]=wrapped
    frame.wraps=(frame.wraps or 0)+1
end

-- State drivers evaluate macro conditions against `conditions`.
local conditions={}
local function Trim(text) return (text:gsub("^%s+",""):gsub("%s+$","")) end
local function Test(condition)
    condition=Trim(condition)
    local negated=condition:match("^no(%a+)$")
    if negated and condition~="none" then return not conditions[negated] end
    return conditions[condition]==true
end
local function Evaluate(values)
    for clause in (values..";"):gmatch("(.-);") do
        clause=Trim(clause)
        if clause:sub(1,1)~="[" then return clause end
        local matched,rest=false,clause
        while rest:sub(1,1)=="[" do
            local group,after=rest:match("^%[([^%]]*)%](.*)$")
            local all=true
            for part in (group..","):gmatch("(.-),") do if not Test(part) then all=false end end
            if all then matched=true end
            rest=after
        end
        if matched then return Trim(rest) end
    end
end
SecureCmdOptionParse=Evaluate
local drivers={}
local function Resolve(frame,state,values)
    local value=Evaluate(values)
    value=tonumber(value) or value
    if frame.attrs["state-"..state]~=value then
        secure=secure+1
        frame:SetAttribute("state-"..state,value)
        secure=secure-1
    end
end
RegisterStateDriver=function(frame,state,values)
    assert(not combat,"driver registration in combat")
    drivers[frame]=drivers[frame] or {}
    drivers[frame][state]=values
    Resolve(frame,state,values)
end
UnregisterStateDriver=function(frame,state)
    assert(not combat,"driver removal in combat")
    if drivers[frame] then drivers[frame][state]=nil end
end
local function Drivers()
    for frame,list in pairs(drivers) do for state,values in pairs(list) do Resolve(frame,state,values) end end
end
local function Click(frame,button,down)
    Fire(frame,"PreClick",button,down);Fire(frame,"OnClick",button,down);Fire(frame,"PostClick",button,down)
end

-- The client sends an event to every frame registered for it.
local function Broadcast(event,...)
    for _,frame in ipairs(allFrames) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
    end
end
local printed={}
DEFAULT_CHAT_FRAME={AddMessage=function(_,text) printed[#printed+1]=text end}

------------------------------------------------------------------ client API
UIParent=NewFrame("Frame","UIParent")
UIParent.width,UIParent.height=1024,768
GetPhysicalScreenSize=function() return 1024,768 end
GameFontHighlightSmall={GetFont=function() return "Fonts\\FRIZQT__.TTF",12,"" end}
RAID_CLASS_COLORS={WARRIOR={r=.78,g=.61,b=.43}}
UnitClass=function() return "Warrior","WARRIOR" end
C_ClassColor={GetClassColor=function() return {r=.78,g=.61,b=.43} end}
Enum={LuaCurveType={Step=1},PowerType={Mana=0,ComboPoints=4}}
-- SpellConstantsDocumentation.lua: the global cooldown's start recovery category.
Constants={SpellCooldownConsts={GLOBAL_RECOVERY_CATEGORY=133}}
local secretEval=false
-- Slots for which the client returns no duration object (seen on 12.1).
local noDuration={}
local function Curve()
    local curve={points={}}
    function curve:SetType(value) self.type=value end
    function curve:AddPoint(x,y) assert(not IsSecret(x) and not IsSecret(y));self.points[#self.points+1]={x,y} end
    function curve:ClearPoints() self.points={} end
    return curve
end
C_CurveUtil={CreateCurve=Curve}
local function Duration(slot,ignoreGCD)
    if noDuration[slot] then return nil end
    local action=actions[slot]
    local object={duration=true,slot=slot,ignoreGCD=ignoreGCD,
        zero=not (action and action.cooldown and action.cooldown.isActive)}
    function object:HasSecretValues() return action and action.secretDuration == true or false end
    function object:IsZero()
        assert(not self:HasSecretValues(),"opaque duration was inspected")
        return self.zero
    end
    function object:EvaluateRemainingDuration(curve)
        assert(curve and curve.points,"curve required")
        if secretEval then return Secret() end
        local a=actions[slot]
        local remaining=a and a.remaining or 0
        local value=curve.points[1][2]
        for _,point in ipairs(curve.points) do if remaining>=point[1] then value=point[2] end end
        return value
    end
    return object
end
local calls,rangeEnabled,ranges={cooldown=0,duration=0,charges=0,loc=0,usable=0,texture=0,usableBySlot={}},{},{}
calls.chargesBySlot={}
-- C_Spell.GetOverrideSpell answers the spell itself without an override.
local spellOverrides={}
-- SPELL_RANGE_CHECK_UPDATE comes only for the spells enabled here.
local spellRanges={}
C_Spell={
    GetOverrideSpell=function(id) assert(not IsSecret(id),"secret spell ID reached GetOverrideSpell");return spellOverrides[id] or id end,
    -- iconID, originalIconID, conditionalIconID.
    GetSpellTexture=function(id) return id+400,id+500 end,
    GetSpellDisplayCount=function() return "" end,
    GetSpellCharges=function() end,
    GetSpellCooldownDuration=function() end,
    GetSpellLossOfControlCooldownInfo=function() return {isActive=false} end,
    GetSpellLossOfControlCooldownDuration=function() end,
    GetSpellChargeDuration=function() end,
    IsSpellUsable=function() return true,false end,
    IsSpellInRange=function() return true end,
    EnableSpellRangeCheck=function(id,on) spellRanges[id]=on or nil end,
    IsCurrentSpell=function() return false end,
    IsAutoRepeatSpell=function() return false end,
}
C_SpellBook={IsSpellKnownOrInSpellBook=function() return true end}
-- A loaded journal with an unrelated pet. The dedicated loss contract also tests login before load.
C_PetJournal = {
    GetNumPets = function() return 1, 1 end,
    GetPetInfoByPetID = function(id)
        if id == "BattlePet-0-00000ABCDEF1" then return 39, nil, 25, nil, nil, nil, nil, "Snowshoe Rabbit", 132762 end
    end,
}
IsAnyIconSelectorPopupFrameShown = function() return false end
local locCount=0
C_LossOfControl={GetActiveLossOfControlDataCountByUnit=function(unit)
    assert(unit=="player")
    return locCount
end}
local rangeOn,rangeOff=0,0
C_ActionBar={
    -- Crafting quality exists for item actions only (CraftingQualityInfo).
    GetProfessionQualityInfo=function(slot)
        calls.quality=(calls.quality or 0)+1
        local a=actions[slot]
        return a and a.quality and {iconInventory=a.quality} or nil
    end,
    IsItemAction=function(slot) local a=actions[slot];return a~=nil and a.kind=="item" end,
    HasAction=function(slot)
        if secretAction[slot]=="has" then return Secret() end
        return actions[slot]~=nil
    end,
    GetActionTexture=function(slot) calls.texture=calls.texture+1;local a=actions[slot];return a and a.texture end,
    GetActionDisplayCount=function(slot) local a=actions[slot];return a and a.count or "" end,
    GetActionCooldown=function(slot)
        calls.cooldown=calls.cooldown+1
        local a=actions[slot]
        return a and a.cooldown or {isActive=false,isEnabled=true,startTime=0,duration=0,modRate=1}
    end,
    GetActionCooldownDuration=function(slot,ignoreGCD)
        calls.duration=calls.duration+1
        return Duration(slot,ignoreGCD)
    end,
    GetActionCharges=function(slot)
        calls.charges=calls.charges+1
        calls.chargesBySlot[slot]=(calls.chargesBySlot[slot] or 0)+1
        local a=actions[slot]
        return a and a.charges or {isActive=false,maxCharges=0,currentCharges=0}
    end,
    GetActionChargeDuration=function(slot)
        local object=Duration(slot)
        if not object then return nil end
        local a=actions[slot];local charges=a and a.charges
        -- Charge duration follows the recharge, independently of the main GCD.
        object.zero=not IsSecret(charges) and not (charges and charges.isActive)
        return object
    end,
    GetActionLossOfControlCooldownInfo=function()
        calls.loc=calls.loc+1
        return {isActive=false,shouldReplaceNormalCooldown=false}
    end,
    GetActionLossOfControlCooldownDuration=function(slot) return Duration(slot) end,
    IsUsableAction=function(slot)
        calls.usable=calls.usable+1
        calls.usableBySlot[slot]=(calls.usableBySlot[slot] or 0)+1
        local a=actions[slot]
        if not a then return false,false end
        return a.usable~=false,a.noMana==true
    end,
    IsCurrentAction=function(slot) local a=actions[slot];return a and a.current==true or false end,
    IsAutoRepeatAction=function() return false end,
    IsEquippedAction=function(slot) local a=actions[slot];return a and a.equipped==true or false end,
    UsesActionText=function(slot) local a=actions[slot];return a and a.text~=nil or false end,
    GetActionText=function(slot) local a=actions[slot];return a and a.text end,
    IsActionInRange=function(slot) return ranges[slot] end,
    EnableActionRangeCheck=function(slot,on)
        if on then rangeEnabled[slot]=true;rangeOn=rangeOn+1 else rangeEnabled[slot]=nil;rangeOff=rangeOff+1 end
    end,
}
local infoReads=0
GetActionInfo=function(slot)
    infoReads=infoReads+1
    local a=actions[slot]
    if a and secretAction[slot]=="kind" then return Secret(),a.id,a.sub end
    if a then return a.kind,a.id,a.sub end
end
-- Flyout 7 (slot 49) holds two spells; both clients have these globals.
local flyoutSpells={[7]={701,702}}
GetFlyoutInfo=function(id) local list=flyoutSpells[id];return "Flyout","",list and #list or 0,true end
GetFlyoutSlotInfo=function(id,index) local list=flyoutSpells[id];return list and list[index] end
local overlayed,alerts,assistedAction={},{},{}
C_SpellActivationOverlay={IsSpellOverlayed=function(id) assert(not IsSecret(id));return overlayed[id]==true end}
ActionButtonSpellAlertManager={
    ShowAlert=function(_,button)
        alerts[button]=true
        -- Like the manager's GetAlertFrame: the frame appears on the first
        -- proc; the assisted-combat rotation action's alert lives on the
        -- button's AssistedCombatRotationFrame.
        local host=button
        if assistedAction[button] then
            button.AssistedCombatRotationFrame=button.AssistedCombatRotationFrame or NewFrame("Frame",nil,button)
            host=button.AssistedCombatRotationFrame
        end
        host.SpellActivationAlert=host.SpellActivationAlert or NewFrame("Frame",nil,host)
        host.SpellActivationAlert:Show()
    end,
    HideAlert=function(_,button) alerts[button]=nil end,
}
-- Blizzard_ActionBar/Mainline/AssistedCombatManager.lua (loads on Retail and
-- on Forever, which offers no setting for it). Candidates are Blizzard's own buttons only (its
-- ActionBarButtonEventsFrame list); a button's highlight frame appears on its
-- first recommendation, at alpha 1. Recommend models the manager's OnUpdate
-- seeing a new C_AssistedCombat.GetNextCastSpell answer.
AssistedCombatManager={candidates={}}
function AssistedCombatManager:SetAssistedHighlightFrameShown(button,shown)
    local frame=button.AssistedCombatHighlightFrame
    if shown then
        if not frame then
            frame=NewFrame("Frame",nil,button)
            frame.Flipbook=frame:CreateTexture(nil,"ARTWORK")
            local size=button.bar==StanceBar and 48 or 66
            frame.Flipbook:SetSize(size,size)
            button.AssistedCombatHighlightFrame=frame
        end
        frame:Show()
    elseif frame then
        frame:Hide()
    end
end
function AssistedCombatManager:UpdateAllAssistedHighlightFramesForSpell(spell)
    for button,candidate in pairs(self.candidates) do
        self:SetAssistedHighlightFrameShown(button,spell~=nil and candidate==spell)
    end
end
local function Recommend(spell)
    AssistedCombatManager.lastNextCastSpellID=spell
    AssistedCombatManager:UpdateAllAssistedHighlightFramesForSpell(spell)
end
-- A spell lands on one of Blizzard's buttons (ActionButton.OnActionChanged).
function AssistedCombatManager:OnActionButtonActionChanged(button,spell)
    self.candidates[button]=spell
    self:SetAssistedHighlightFrameShown(button,self.lastNextCastSpellID~=nil and spell==self.lastNextCastSpellID)
end
-- The cooldown manager learns from this event that the key texts of the
-- suite bars changed.
local BINDINGS_EVENT,triggered="MSUFSuite.ActionBars.BindingsChanged",{}
EventRegistry={
    RegisterCallback=function() end,UnregisterCallback=function() end,
    TriggerEvent=function(_,event) triggered[event]=(triggered[event] or 0)+1 end,
}
local tooltip={}
GameTooltip={SetOwner=function(self,owner) self.owner=owner end,GetOwner=function(self) return self.owner end,
    IsOwned=function(self,owner) return self.owner==owner end,
    SetAction=function(_,slot) tooltip.slot=slot end,Hide=function(self) self.owner=nil;tooltip.slot=nil end}
GameTooltip_SetDefaultAnchor=function(tip,owner) tip.owner=owner end
local bindings,overrides,overrideWrites,overrideClears={},{},0,0
local bindingReads=0
GetBindingKey=function(command)
    bindingReads=bindingReads+1
    local keys=bindings[command]
    if keys then return unpack(keys) end
end
GetBindingText=function(key) return key end
SetOverrideBindingClick=function(owner,priority,key,name,button)
    assert(not combat or secure>0,"insecure override binding in combat")
    assert(priority==false and button=="Keybind")
    overrides[key]=name;overrideWrites=overrideWrites+1
end
ClearOverrideBindings=function()
    assert(not combat or secure>0,"insecure override clear in combat")
    for key in pairs(overrides) do overrides[key]=nil end
    overrideClears=overrideClears+1
end
local cvars={ActionButtonUseKeyDown=true,lockActionBars=true}
GetCVarBool=function(name) return cvars[name]==true end
-- The core catalog asks every module whether its client supports it; this client has no combined bags.
C_CVar={GetCVar=function(name) if cvars[name]~=nil then return cvars[name] and "1" or "0" end end}
local toggles={true,false,true,true,false,false,false}
GetActionBarToggles=function() return unpack(toggles) end
local forms=0
GetNumShapeshiftForms=function() return forms end
local petActions={}
GetPetActionInfo=function(i) return petActions[i] end
hooksecurefunc=function(target,method,hook)
    if type(target)=="table" then
        local original=assert(target[method],"hook method "..tostring(method))
        target[method]=function(self,...) original(self,...);hook(self,...) end
        return
    end
    local name=target
    hook=method
    local original=assert(_G[name],"hook target "..name)
    _G[name]=function(...) original(...);hook(...) end
end
local native={}
ActionButtonDown=function(id)
    native[#native+1]="down"..id
    local button=MainActionBar and MainActionBar.actionButtons[id]
    native.slot=button and button:CalculateAction()
end
ActionButtonUp=function(id) native[#native+1]="up"..id end
MultiActionButtonDown=function(bar,id) native[#native+1]=bar..id end
MultiActionButtonUp=function() end
ActionButton_UpdateCooldownNumberHidden=function(button)
    button.cooldown:SetHideCountdownNumbers(false)
end
ActionButton_ApplyCooldown=function() end
local editElements={}
MSUF_EditModeAPI={RegisterElement=function(owner,element) editElements[element.id]=element;return true end,
    RefreshOwner=function() end,UnregisterOwner=function() end,RegisterSessionListener=function() end,IsActive=function() return false end}
C_AddOns={IsAddOnLoaded=function() return false end,LoadAddOn=function() end,
    DoesAddOnExist=function(name) return type(name)=="string" and name:match("^MSUF_Suite")~=nil end,
    GetAddOnEnableState=function() return 2 end}
UnitGUID=function() return "Player-Test" end
UnitName=function() return "Tester" end
GetRealmName=function() return "Realm" end

------------------------------------------------------------------ Blizzard frames
local function Buttons(prefix,parent,count,small)
    parent.actionButtons=parent.actionButtons or {}
    for i=1,count do
        local button=NewFrame("CheckButton",prefix..i,parent,"SecureActionButtonTemplate")
        button.nativeID=i
        button.bar=parent
        button.index=i
        parent.actionButtons[i]=button
        ActionRegions(button)
        button.SpellActivationAlert=NewFrame("Frame",nil,button)
        button.UpdateUsable=function(self,action,usable,noMana)
            if usable==nil then usable,noMana=C_ActionBar.IsUsableAction(self.attrs.action) end
            self.icon:SetVertexColor(usable and 1 or noMana and .5 or .4,usable and 1 or noMana and .5 or .4,usable and 1 or noMana and 1 or .4)
        end
        button.UpdateState=function(self)
            self:SetChecked(C_ActionBar.IsCurrentAction(self.attrs.action))
        end
        function button:CalculateAction()
            local page=self.attrs.actionpage or (self.bar or self.parent).attrs.actionpage or barPage
            return self.nativeID+(page-1)*12
        end
        function button:UpdateAction()
            self.action=self:CalculateAction()
        end
        button.scripts.OnAttributeChanged=button.UpdateAction
        button.scripts.OnDragStart=function(self)
            if not cvars.lockActionBars or modified.PICKUPACTION then pickups[#pickups+1]=self.action end
        end
        button.scripts.OnReceiveDrag=function(self)
            pickups[#pickups+1]=self.action
        end
        button:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    end
end
local MainBar=NewFrame("Frame","MainActionBar",UIParent)
MainBar.implicit=true
MainBar.attrs.actionpage=1
MainBar.cx,MainBar.cy,MainBar.numRows,MainBar.numButtonsShowable,MainBar.isHorizontal,MainBar.buttonPadding=512,40,1,12,true,2
-- Blizzard_ActionBar/Mainline/MainActionBar.xml (Retail and Forever): the page
-- buttons live on the ActionBarPageNumber child; their OnClick pages the bar.
local pageClicks={}
do
    local pager=NewFrame("Frame",nil,MainBar)
    pager.UpButton=NewFrame("Button",nil,pager)
    pager.DownButton=NewFrame("Button",nil,pager)
    pager.UpButton.scripts.OnClick=function() pageClicks[#pageClicks+1]="up" end
    pager.DownButton.scripts.OnClick=function() pageClicks[#pageClicks+1]="down" end
    MainBar.ActionBarPageNumber=pager
end
MainBar.Selection=NewFrame("Frame",nil,MainBar)
MainBar:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
Buttons("ActionButton",MainBar,12)
local multibars={"MultiBarBottomLeft","MultiBarBottomRight","MultiBarRight","MultiBarLeft","MultiBar5","MultiBar6","MultiBar7"}
for index,name in ipairs(multibars) do
    local bar=NewFrame("Frame",name,UIParent)
    bar.attrs.actionpage=({6,5,3,4,13,14,15})[index]
    bar.implicit=true
    bar:RegisterEvent("ACTIONBAR_SHOWGRID")
    bar.cx,bar.cy,bar.numRows,bar.numButtonsShowable,bar.isHorizontal,bar.buttonPadding=300+index,80,1,12,true,2
    Buttons(name.."Button",bar,12)
end
MultiBarBottomLeft.visibility="InCombat"
do
    local function UpdateShownButtons(self)
        secure=secure+1
        for _,button in ipairs(self.actionButtons) do
            local grid=(button.attrs.showgrid or 0)>0
            button:SetShown(button.index<=self.numButtonsShowable and not button.attrs.statehidden
                and (grid or actions[button.attrs.action]~=nil))
        end
        secure=secure-1
    end
    MainBar.UpdateShownButtons=UpdateShownButtons
    for _,name in ipairs(multibars) do _G[name].UpdateShownButtons=UpdateShownButtons end
end
MultiBarRight.isHorizontal,MultiBarRight.numRows,MultiBarRight.numButtonsShowable=false,2,10
for _,name in ipairs({"StanceBar","PetActionBar"}) do
    local bar=NewFrame("Frame",name,UIParent)
    bar.implicit=true
    bar:RegisterEvent("PET_BAR_UPDATE")
end
PetActionBar.shown=false
Buttons("StanceButton",StanceBar,10,true)
Buttons("PetActionButton",PetActionBar,10,true)
local leave=NewFrame("Button","MainMenuBarVehicleLeaveButton",MainBar)
leave.shown=false
local quick=NewFrame("Frame","QuickKeybindFrame",UIParent,"SecureFrameTemplate")
quick.shown=false
quick.scripts.OnShow=function() quick.shownSecurely=secure>0 end
-- QuickKeybindFrameMixin:OnHide (live and forever) returns to SettingsPanel
-- even when an addon opened the mode. Model the native return and panel
-- occupancy: a direct Hide is not equivalent to HideUIPanel.
do
    SettingsPanel=NewFrame("Frame","SettingsPanel",UIParent)
    GameMenuFrame=NewFrame("Frame","GameMenuFrame",UIParent)
    SettingsPanel.shown,GameMenuFrame.shown=false,false
    function SettingsPanel:Open()
        if combat and secure==0 then return end
        self.panelOccupied=true
        self:Show()
    end
    function SettingsPanel:Close()
        HideUIPanel(self)
        GameMenuFrame:Show()
    end
    HideUIPanel=function(frame)
        assert(not combat or secure>0,"HideUIPanel called insecurely during lockdown")
        frame.panelOccupied=false
        frame:Hide()
    end
    quick.scripts.OnHide=function()
        quick.nativeCloses=(quick.nativeCloses or 0)+1
        quick.closeWasSecure=secure>0
        if not quick.editModeActive and not GameMenuFrame:IsShown() then SettingsPanel:Open() end
        quick.nativeCleanup=(quick.nativeCleanup or 0)+1
    end
    function quick:CancelBinding()
        self.cancelled=(self.cancelled or 0)+1
        self:SetSelected(nil,nil)
        self:Hide()
    end
end
function quick:SetSelected(command,button) self.selected,self.mouseOverButton=command,button end
function quick:OnKeyDown(input)
    if not self.selected then
        if input=="ESCAPE" then self:CancelBinding() end
        return
    end
    local old=bindings[self.selected] or {}
    if input=="ESCAPE" then
        bindings[self.selected]=old[2] and {old[2]} or nil
    else
        bindings[self.selected]={input,old[2]}
    end
end
function quick:OnMouseWheel(delta) self:OnKeyDown(delta>0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end
SpellFlyout=NewFrame("Frame","SpellFlyout",UIParent)
SpellFlyout:SetScript("OnShow",function() end)
SpellFlyout:SetScript("OnHide",function() end) -- SpellFlyout.xml gives it one on every client
SpellFlyout.shown=false

------------------------------------------------------------------ load the suite
local Suite={}
MSUFSuite=Suite
MSUF_NS={Client={Family="Mainline",Flavor="Mainline",SupportsEvent=function() return true end}}
SlashCmdList={}
MSUF_PixelLayoutRegion=function(frame) return frame end
-- STYLE > Shapes (Core/Shape.lua) needs every module's catalog (Catalog/Shapes.lua); the bars read no shape here.
Suite.Shape={Applying=function() end,Pass=function() end}
-- HostBridge: the bars ask it for MSUF's icon skin (none here: no MSUF_HostAPI).
for _,file in ipairs({"Platform","HUDVisibility","Database","SuiteCatalog","AddonConflicts","Catalog/ActionBars","Bindings","Catalog/ActionBarConditions","Catalog/ActionBarFlyouts",
    "Catalog/DataTexts","Catalog/Bags","NameplateStyle","SuiteMigrations","Suite","MinimizedWindows","HostBridge","HostBridgeRuntime","HostBridgeMenu","GlowBorder","SpellRange"}) do
    assert(loadfile(root.."/MSUF_Suite/Core/"..file..".lua"))("MSUF_Suite",Suite)
end
assert(loadfile(root.."/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite",Suite)
dofile(root.."/tools/tests/suite_test_support.lua").SquareShape(root,Suite)
assert(Suite.Database.Initialize(nil));Suite.Suite.Normalize(Suite.DB)
local private={}
Suite.Client.isForever=arg[2]=="forever"
local before=created
assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", MSUFSuite)
for _,file in ipairs({"Surfaces","Runtime","EditMode"}) do
    assert(loadfile(dofile(root .. "/tools/tests/runtime_files.lua")(root, file)..".lua"))("MSUF_Suite_Modules",private)
end
-- MSUF_Suite_Modules/Dialogs.lua owns the snapshot offer question that stopping
-- the bars closes (suite_actionbar_snapshots_contract checks the offer itself).
Suite.Suite.HideQuestion=Suite.Suite.HideQuestion or function() end
local specID, specGroup=102,1
C_SpecializationInfo={
    GetSpecialization=function() return 1 end,
    GetSpecializationInfo=function() return specID end,
    GetActiveSpecGroup=function() return specGroup end,
}
local RUNTIME={"Bootstrap","Bars","Decorations","Blizzard","Paging","VirtualActions","SnapshotNative","Snapshots","Visibility",
    "HoverHide","Bindings","KeyAudit","Style","Masque","RangeText","SpellCosts","MediaBorder","ExtraButtons","VirtualPaint","Paint","NativeButtons",
    "Flush","Events","FlyoutSources","FlyoutFrames","Flyouts","FlyoutAPI","FlyoutEdit","Controller"}
for _,file in ipairs(RUNTIME) do
    assert(loadfile((file=="Paint" and os.getenv("MSUF_ACTIONBARS_PAINT_SOURCE"))
        or root.."/MSUF_Suite_ActionBars/"..file..".lua"))("MSUF_Suite_ActionBars",private)
end
-- The TOC lists the runtime in this order. The paint passes split along
-- their seams: button painting (Paint), Blizzard's reused buttons
-- (NativeButtons), the dirty mask and flush (Flush), the event map
-- (Events); each resolves what it uses from the earlier ones at load.
do
    local handle=assert(io.open(root.."/MSUF_Suite_ActionBars/MSUF_Suite_ActionBars_Mainline.toc","rb"))
    local toc=handle:read("*a"):gsub("\r","")
    handle:close()
    local listed={}
    for line in toc:gmatch("[^\n]+") do
        if line:sub(1,1)~="#" and line:match("%.lua$") then listed[#listed+1]=line:gsub("%.lua$","") end
    end
    assert(#listed==#RUNTIME,"the TOC lists "..#listed.." runtime files")
    for i=1,#RUNTIME do assert(listed[i]==RUNTIME[i],"TOC order: expected "..RUNTIME[i].." at "..i) end
end
assert(created==before,"loading the runtime created frames")
-- Globals both clients always have (Blizzard's Retail and Forever UI source)
-- are called, never probed; the harness above stubs them.
for _,file in ipairs({"Bars","Blizzard","Visibility","HoverHide","Bindings","Style","Paint","NativeButtons","Flush","Events",
    "Controller"}) do
    local handle=assert(io.open((file=="Paint" and os.getenv("MSUF_ACTIONBARS_PAINT_SOURCE"))
        or root.."/MSUF_Suite_ActionBars/"..file..".lua","rb"))
    local text=handle:read("*a")
    handle:close()
    for _,api in ipairs({"GetBindingKey","GetActionInfo","SetOverrideBindingClick","ClearOverrideBindings","GetCVarBool",
        "hooksecurefunc","ActionButtonDown","ActionButtonUp","MultiActionButtonDown","MultiActionButtonUp",
        "GetFlyoutInfo","GetFlyoutSlotInfo","GetNumShapeshiftForms","SecureHandlerExecute","SecureHandlerSetFrameRef",
        "GetPetActionInfo","GetCursorInfo","UnitClass","GetTime","C_Timer"}) do
        assert(not text:find("type("..api..")",1,true),file..".lua probes "..api)
    end
    assert(not text:find("not C_Timer",1,true),file..".lua probes C_Timer")
    for _,probe in ipairs({"if C_Timer","_G.C_Timer","_G.EventRegistry","_G.C_ActionBar","_G.C_LossOfControl",
        "_G.SpellFlyout","_G.ActionButtonSpellAlertManager","type(_G.ActionButtonSpellAlertMixin)",
        "type(ActionButton_UpdateCooldownNumberHidden)","if GameTooltip_SetDefaultAnchor",".UpdateShownButtons) ==",
        ".UpdateUsable) ==",".UpdateState) =="}) do
        assert(not text:find(probe,1,true),file..".lua probes: "..probe)
    end
    -- The runtime files load before any of their functions runs: modules of
    -- this addon are used, never probed.
    for _,probe in ipairs({"AB%.(%u%w*) and AB%.%1","if AB%.%u%w* then","and AB%.%u%w* then AB%."}) do
        assert(not text:find(probe),file..".lua probes one of its own modules: "..probe)
    end
    if file=="Controller" then
        local decorations=assert(io.open(root.."/MSUF_Suite_ActionBars/Decorations.lua","rb"))
        local body=decorations:read("*a"):match("function AB%.StyleDecoration%(.-\nend\n")
        decorations:close()
        assert(body and not body:find("pairs({",1,true),"StyleDecoration builds a table per button")
    end
    -- The flush runs its units through the suite's shared runner (Runtime.lua).
    if file=="Flush" then assert(text:find("S.NewUnitRunner()",1,true),"the flush lost the shared unit runner") end
end
local S,AB=Suite.Suite,private.ActionBars
-- The original full-feature contract exercises the suite-painted fallback.
-- The Retail native-reuse path has a separate branch below.
local nativeReuse=arg[2]=="native" or arg[2]=="forever"
if not nativeReuse then AB.nativeReuse=false end
Suite.Client.isForever=true
assert(S.catalog.actionbars.available==nil and S.Availability("actionbars"),
    "Forever availability must not run the broken compiler or hard-block the module")
Suite.Client.isForever=arg[2]=="forever"
local M=AB.M
local c=S.Config("actionbars")
if arg[3]=="capture" then
    assert(loadfile(root.."/tools/tests/actionbars_capture_cases.lua"))()({
        Suite=Suite,S=S,AB=AB,M=M,MainBar=MainBar,RunTimers=RunTimers,mode=arg[2],
        SetCombat=function(value) combat=value end,
        GetCombat=function() return combat end,
    },assert(arg[4],"capture scenario required"))
    return
end
assert(Suite.Client.hasSecrets,"harness must model a secret client")
-- The cooldown and state storms live on the context's direct frame
-- (Runtime.lua DirectEvent); every other event on the routing frame.
local function Event(name,...)
    local direct=M.context.directFrame
    local frame=direct and direct.events[name] and direct or M.context.frame
    assert(frame.events[name],name.." is not registered")
    frame.scripts.OnEvent(frame,name,...)
end
local function Bar(index) return assert(AB.bars[index],"bar "..index) end
local function Button(index,i) return assert(Bar(index).buttons[i],"button "..index..":"..i) end

-- A proc can replace a child, change its level or revoke access without a
-- style pass. No stale maximum, protected read or redundant level write.
do
    local function CheckDecorationLayers()
        local button, host = NewFrame("Frame"), NewFrame("Frame")
        local rec, writes = { button = button, edgeHost = host }, 0
        function host:SetFrameLevel(value)
            writes = writes + 1
            Frame.SetFrameLevel(self, value)
        end
        local function Check(level, expectedWrites)
            AB.RaiseDecoration(rec)
            assert(host:GetFrameLevel() == level + 5 and rec.edgeLevel == level + 5,
                "proc decoration lost its highest accessible layer")
            assert(writes == expectedWrites, "proc decoration rewrote an unchanged level")
        end
        button:SetFrameLevel(7)
        Check(7, 1)
        local children = { "cooldown", "chargeCooldown", "SpellActivationAlert",
            "AssistedCombatHighlightFrame", "AssistedCombatRotationFrame" }
        for i, key in ipairs(children) do
            local child = NewFrame("Frame", nil, button)
            button[key] = child
            child:SetFrameLevel(10 + i)
            Check(10 + i, 1 + i)
            Check(10 + i, 1 + i)
        end
        local rotation, allowed = button.AssistedCombatRotationFrame, false
        function rotation:CanBeAccessedInContext() return allowed end
        function rotation:GetFrameLevel()
            assert(allowed == true, "read the level of a restricted child")
            return Frame.GetFrameLevel(self)
        end
        Check(14, 7)
        allowed = true
        rotation:SetFrameLevel(21)
        Check(21, 8)
        allowed = Secret()
        Check(14, 9)
        button.AssistedCombatRotationFrame = Secret()
        button.AssistedCombatHighlightFrame = nil
        Check(13, 10)
        button.SpellActivationAlert = NewFrame("Frame", nil, button)
        Check(12, 11)
        button.cooldown:SetFrameLevel(30)
        Check(30, 12)
        button.cooldown:SetFrameLevel(8)
        Check(12, 13)
        rec.edgeHost = nil
        button.chargeCooldown:SetFrameLevel(50)
        AB.RaiseDecoration(rec)
        assert(writes == 13, "an unstyled button changed the decoration")
    end
    CheckDecorationLayers()
end

if arg[3] == "interaction" then
    return {
        S=S, AB=AB, Suite=Suite, Event=Event, Fire=Fire, Click=Click, Button=Button, Bar=Bar, Run=RunTimers,
        Frame=Frame, actions=actions, clicks=clicks, edits=editElements, modified=modified, cvars=cvars, secure=RENV,
        FlyoutUpdates=function() return flyoutUpdates end, Combat=function(value) combat=value end,
        Advance=function() now=now+1 end,
    }
end

local function TestDragLayout()
    local saved, geometry = {}, {}
    local function Change(values)
        for key in pairs(values) do if saved[key] == nil then saved[key] = c[key] end end
        assert(S.SetMany("actionbars", values))
        RunTimers()
    end
    local function Remember(frame)
        geometry[#geometry+1] = {frame, frame.parent, frame.width, frame.height, frame.points}
    end
    local function CheckGeometry()
        for _, entry in ipairs(geometry) do
            local frame = entry[1]
            assert(frame.parent == entry[2] and frame.width == entry[3] and frame.height == entry[4]
                and frame.points == entry[5], "cursor/panel reveal changed the configured actionbar geometry")
        end
        for i = 8, 12 do assert(not Button(2,i).button:IsVisible(), "drag revealed a slot beyond the button limit") end
    end
    -- An off bar may deliberately share the active bar's saved anchor.
    -- Revealing it overlays its slots even though neither bar moved.
    Change({showOnDrag=true,showOnPanels=true,bar1Visibility=1,bar2Visibility=2,
        bar2Buttons=7,bar2Rows=3,bar2ShowEmpty=false,bar2X=-200,bar2Y=80,
        bar6Visibility=6,bar6X=-200,bar6Y=80,bar6Buttons=12,bar6Rows=3})
    for _, index in ipairs({1,2,6}) do
        Remember(Bar(index).header)
        for _, rec in ipairs(Bar(index).buttons) do Remember(rec.button) end
    end
    local function Cursor(kind, event)
        cursor=kind
        Event(event or "CURSOR_CHANGED")
        RunTimers()
        CheckGeometry()
    end
    assert(not Bar(2).header:IsVisible() and not Bar(6).header:IsVisible())
    for _, kind in ipairs({"spell","item","macro","flyout"}) do
        Cursor(kind,"ACTIONBAR_SHOWGRID")
        assert(Bar(2).header:IsVisible(), "drag did not reveal the enabled conditional bar")
        assert(not Bar(6).header:IsVisible() and Bar(6).paintDormant,
            "drag revealed the disabled overlapping bar")
        Cursor(nil,"ACTIONBAR_HIDEGRID")
        assert(not Bar(2).header:IsVisible(), "dropping/cancelling retained the temporary reveal")
    end
    Cursor("spell")
    Change({bar2Visibility=6})
    assert(not Bar(2).header:IsVisible(), "switching a bar off with a held spell retained the reveal")
    Change({bar2Visibility=2})
    assert(Bar(2).header:IsVisible(), "switching a bar on with a held spell lost its reveal")
    Change({showOnDrag=false})
    assert(not Bar(2).header:IsVisible(), "showOnDrag=false retained a cursor reveal")
    Change({showOnDrag=true})
    Change({bar2GroupOnly=true})
    assert(not Bar(2).header:IsVisible(), "solo drag must not bypass the group condition")
    conditions.group=true; Drivers()
    assert(Bar(2).header:IsVisible(), "a group transition must allow an enabled helper bar")
    conditions.group=nil; Drivers()
    assert(not Bar(2).header:IsVisible(), "leaving the group must hide its helper bar")
    Change({bar2GroupOnly=false})
    for _, condition in ipairs({"vehicleui","petbattle"}) do
        conditions[condition]=true;Drivers()
        assert(not Bar(1).header:IsVisible() and not Bar(2).header:IsVisible(),
            "drag bypassed the secure "..condition.." hide")
        conditions[condition]=nil;Drivers()
    end
    local oldBook=PlayerSpellsFrame
    PlayerSpellsFrame=NewFrame("Frame",nil,UIParent)
    PlayerSpellsFrame.SpellBookFrame=NewFrame("Frame",nil,PlayerSpellsFrame)
    AB.SyncPanelReveal()
    Cursor(nil,"ACTIONBAR_HIDEGRID")
    assert(Bar(2).header:IsVisible() and not Bar(6).header:IsVisible(),
        "dropping a spell lost the independent spellbook reveal or exposed an off bar")
    PlayerSpellsFrame:Hide()
    assert(not Bar(2).header:IsVisible(), "closed spellbook retained the reveal")
    PlayerSpellsFrame=oldBook
    assert(S.OpenQuickKeybind())
    Cursor("spell")
    assert(Bar(2).header:IsVisible() and not Bar(6).header:IsVisible(),
        "quick keybind plus a held spell exposed the disabled overlapping bar")
    quick:Hide()
    assert(Bar(2).header:IsVisible(), "closing keybind mode lost the independent cursor reveal")
    Change({bar2Visibility=3})
    combat=true;conditions.combat=true;Drivers()
    assert(not Bar(2).header:IsVisible(), "combat retained the out-of-combat drag override")
    Cursor(nil)
    assert(AB.dragPending, "combat cursor change was not deferred")
    combat=false;conditions.combat=nil;Event("PLAYER_REGEN_ENABLED");Drivers();RunTimers()
    assert(not AB.dragPending and not Bar(6).header:IsVisible())
    CheckGeometry()
    assert(S.SetMany("actionbars",saved))
    RunTimers()
end

local function TestQuickKeybind()
    assert(S.SetMany("actionbars",{showOnPanels=false,bar1Visibility=4,bar2Visibility=4,
        bar9Visibility=4,bar10Visibility=4,bar9ShowEmpty=false,bar9Buttons=12}))
    local quickFrames=created
    assert(S.OpenQuickKeybind() and quick.shown and quick.shownSecurely,"quick keybind opens through the restricted environment")
    assert(Bar(2).header:IsShown() and not Bar(2).hoverSensor:IsShown(), "key binding did not reveal the bar")
    do
        local function Surface(rec)
            for _,child in ipairs({rec.button:GetChildren()}) do
                if child.quickBinding and child:IsVisible() then return child end
            end
        end
        assert(Bar(9).header.alpha==1 and Button(9,12).button:IsVisible(),
            "key binding must reveal mouseover bars and empty slots even with panel reveal disabled")
        for _,index in ipairs({1,2,9,10}) do
            local rec=Button(index,1)
            local surface=Surface(rec)
            if rec.native then
                assert(not surface,"native buttons must keep Blizzard's own binding surface")
            else
                assert(surface,"suite button has no quick key binding input surface: "..index)
                local old=bindings[rec.command]
                local clickCount=#clicks
                Fire(surface,"OnEnter")
                assert(quick.selected==rec.command,"hover did not select the button's binding command")
                quick:OnKeyDown("CTRL-SHIFT-K")
                Event("UPDATE_BINDINGS")
                assert(GetBindingKey(rec.command)=="CTRL-SHIFT-K" and rec.button.HotKey.text==S.KeyText("CTRL-SHIFT-K"),
                    "keyboard binding did not reach the hovered action and its label")
                if index>=9 then assert(overrides["CTRL-SHIFT-K"]==rec.name,"extra bar binding did not route to its button") end
                Fire(surface,"OnClick","Button4",false)
                assert(GetBindingKey(rec.command)=="Button4" and #clicks==clickCount,
                    "mouse binding must reach the listener without casting the action")
                Fire(surface,"OnMouseWheel",1)
                assert(GetBindingKey(rec.command)=="MOUSEWHEELUP","mouse wheel binding was not forwarded")
                quick:OnKeyDown("ESCAPE")
                assert(GetBindingKey(rec.command)==(old and old[2]),"Escape must clear the primary binding")
                Fire(surface,"OnLeave")
                assert(not quick.selected and not surface:GetScript("OnUpdate"),"leaving retained the binding target or update")
                bindings[rec.command]=old
                Event("UPDATE_BINDINGS")
            end
        end
        local surface=assert(Surface(Button(9,12)),"empty buttons must be bindable")
        Fire(surface,"OnEnter")
        local allocated=created
        quick:Hide()
        assert(not surface:IsShown() and not surface:GetScript("OnUpdate"),"closing retained an input surface or its hover update")
        assert(not Bar(2).header:IsShown() and Bar(2).hoverSensor:IsShown(), "closing key binding did not restore hover")
        assert(not Bar(9).header:IsShown() and not Button(9,12).button.shown,"closing failed to restore fade and empty-slot settings")
        assert(S.OpenQuickKeybind() and created==allocated and allocated>quickFrames,"reopening must reuse binding surfaces")
        Fire(surface,"OnEnter")
        combat=true
        secure=secure+1
        quick:Hide()
        secure=secure-1
        assert(not surface.shown and not surface:GetScript("OnUpdate") and AB.panelPending,
            "combat close must remove input immediately while deferring protected grid writes")
        combat=false
        Event("PLAYER_REGEN_ENABLED")
        assert(not AB.panelPending and not Button(9,12).button.shown,"combat exit did not restore the grid")
    end
    combat=true;assert(not S.OpenQuickKeybind());combat=false
end

local function TestQuickKeybindExit()
    local function NativeOpen()
        secure=secure+1
        quick:Show()
        secure=secure-1
    end
    local function NativeClose()
        secure=secure+1
        quick:Hide()
        secure=secure-1
    end
    local function CheckClosed(label)
        assert(not quick.shown and not SettingsPanel.shown and not GameMenuFrame.shown,
            label.." opened Blizzard settings or game menu")
        assert(not SettingsPanel.panelOccupied,label.." retained panel-manager occupancy")
        assert(quick.nativeCloses==quick.nativeCleanup,label.." skipped native cleanup")
        assert(quick.closeWasSecure,label.." tainted native grid cleanup")
    end
    HideUIPanel(SettingsPanel)
    GameMenuFrame:Hide()
    for _,exit in ipairs({"Okay","Cancel","Escape"}) do
        assert(S.OpenQuickKeybind())
        assert(S.OpenQuickKeybind(),"repeated Suite open lost its session")
        local before=quick.nativeCloses or 0
        secure=secure+1
        if exit=="Okay" then
            quick.committed=(quick.committed or 0)+1
            HideUIPanel(quick)
        elseif exit=="Cancel" then
            quick:CancelBinding()
        else
            quick:OnKeyDown("ESCAPE")
        end
        secure=secure-1
        assert(quick.nativeCloses==before+1,"exit did not run the native handler once")
        CheckClosed(exit)
    end
    local hooks=#quick.hooks.OnHide
    assert(S.OpenQuickKeybind())
    NativeClose()
    assert(#quick.hooks.OnHide==hooks,"reopening installed another exit hook")
    CheckClosed("reopen")
    NativeOpen()
    assert(S.OpenQuickKeybind(),"already-open native mode refused")
    NativeClose()
    assert(SettingsPanel.shown,"Suite claimed an already-open native session")
    HideUIPanel(SettingsPanel)
    NativeOpen()
    NativeClose()
    assert(SettingsPanel.shown,"Suite hook changed native entry/exit")
    HideUIPanel(SettingsPanel)
    SettingsPanel:Open()
    assert(S.OpenQuickKeybind())
    NativeClose()
    assert(SettingsPanel.shown and SettingsPanel.panelOccupied,"preexisting settings were closed")
    HideUIPanel(SettingsPanel)
    GameMenuFrame:Show()
    assert(S.OpenQuickKeybind())
    NativeClose()
    assert(GameMenuFrame.shown and not SettingsPanel.shown,"existing game menu changed")
    GameMenuFrame:Hide()
    quick.editModeActive=true
    assert(S.OpenQuickKeybind())
    NativeClose()
    CheckClosed("Edit Mode return")
    quick.editModeActive=nil
    assert(S.OpenQuickKeybind())
    combat=true
    NativeClose()
    assert(SettingsPanel.shown,"fixture must preserve the native secure combat return")
    combat=false
    for _,frame in ipairs({UIParent:GetChildren()}) do
        if frame.events.PLAYER_REGEN_ENABLED then Fire(frame,"OnEvent","PLAYER_REGEN_ENABLED") end
    end
    CheckClosed("combat close")
    assert(S.OpenQuickKeybind())
    combat=true
    NativeClose()
    secure=secure+1
    HideUIPanel(SettingsPanel)
    SettingsPanel:Open()
    secure=secure-1
    combat=false
    for _,frame in ipairs({UIParent:GetChildren()}) do
        if frame.events.PLAYER_REGEN_ENABLED then Fire(frame,"OnEvent","PLAYER_REGEN_ENABLED") end
    end
    assert(SettingsPanel.shown,"deferred cleanup closed a later native Settings session")
    HideUIPanel(SettingsPanel)
    NativeOpen()
    NativeClose()
    assert(SettingsPanel.shown,"combat close retained Suite session ownership")
    HideUIPanel(SettingsPanel)
end

-- The 2026-10-11 raid trace ran five shown-button plans (one restricted GRID
-- execute each, 264 us) in the first flush after every combat end and after
-- a stealth swap. A flush runs at most two, in bar order, and schedules the
-- next one for the rest. None runs in combat, the key routing is never held
-- back, and a raising plan keeps no flush alive.
local function TestGridCap()
    RunTimers()
    local execute,ran,raising=SecureHandlerExecute,{},nil
    SecureHandlerExecute=function(frame,body)
        if body==AB.SNIPPET.GRID then
            ran[#ran+1]=AB.headers[frame].index
            if frame==raising then error("plan raised") end
        end
        return execute(frame,body)
    end
    -- One client frame: the timers due now run; the ones they add wait.
    local function NextFrame()
        local due={}
        for i=#timers,1,-1 do
            if timers[i].at<=now then table.insert(due,1,table.remove(timers,i)) end
        end
        for i=1,#due do due[i].fn() end
        return #due
    end
    local function Expect(label,...)
        local got,want=table.concat(ran,","),table.concat({...},",")
        for i=#ran,1,-1 do ran[i]=nil end
        assert(got==want,label..": plans ran on bars {"..got.."}, expected {"..want.."}")
    end
    for _,index in ipairs({5,2,4,1,3}) do AB.Regrid(Bar(index)) end
    NextFrame();Expect("first flush",1,2)
    NextFrame();Expect("second flush",3,4)
    NextFrame();Expect("third flush",5)
    assert(NextFrame()==0,"a flush without parked plans scheduled another")
    -- Combat parks the rest; combat end resumes in order.
    for index=1,5 do AB.Regrid(Bar(index)) end
    NextFrame();Expect("before combat",1,2)
    combat=true
    NextFrame();Expect("in combat")
    assert(NextFrame()==0,"parked plans kept a flush running in combat")
    combat=false
    Event("PLAYER_REGEN_ENABLED")
    NextFrame();Expect("after combat",3,4)
    NextFrame();Expect("after combat, next flush",5)
    assert(NextFrame()==0,"the resumed plans scheduled another flush")
    -- A full refresh: every bar's plan, two per flush; routing in the first.
    local update,routes=AB.UpdateRouting,0
    AB.UpdateRouting=function(...)
        routes=routes+1
        return update(...)
    end
    AB.MarkAll()
    NextFrame();Expect("full refresh",1,2)
    assert(routes==1,"the plan cap held back the key routing")
    for first=3,9,2 do NextFrame();Expect("full refresh",first,first+1) end
    assert(NextFrame()==0 and routes==1,"a full refresh kept flushing")
    AB.UpdateRouting=update
    -- A raising plan gets its one retry (S.NewUnitRunner) and is dropped.
    raising=Bar(1).header
    dispatch.expect=true;dispatch.errors={}
    for index=1,5 do AB.Regrid(Bar(index)) end
    NextFrame();Expect("raising plan",1,2)
    NextFrame();Expect("raising plan, retry",1,3)
    NextFrame();Expect("raising plan, rest",4,5)
    assert(NextFrame()==0 and #dispatch.errors==2,"a raising plan kept the flush alive: "..#dispatch.errors.." errors")
    dispatch.expect=false;raising=nil
    SecureHandlerExecute=execute
    RunTimers()
end

------------------------------------------------------------------ slot change dedupe
-- 2026-11-10 idle trace: ACTIONBAR_SLOT_CHANGED arrived 12 times in 20 s for
-- one macro slot whose content never changed, and each arrival ran a
-- shown-button plan (0.44 ms of protected work). Lua 5.1, this harness, slot
-- 62 on bar 2 (suite buttons), before -> after: plans per unchanged event
-- 1 -> 0; VM instructions per unchanged event (the Event call and its
-- handler, no flush) 160 -> 255. The +95 instructions are the trade for
-- removing a native SecureHandlerExecute per event. Blizzard's reused buttons
-- follow the same rule (2026-11-11, native mode): 12 plans in 12 unchanged
-- events before the change, 0 after.
local SLOT_EVENT_BUDGET = 255
local function TestSlotChangeDedupe()
    RunTimers()
    local execute,plans=SecureHandlerExecute,0
    SecureHandlerExecute=function(frame,body)
        if body==AB.SNIPPET.GRID then plans=plans+1 end
        return execute(frame,body)
    end
    local saved,slotMap=actions[62],AB.Painter.slotMap
    local function Fire(slot)
        Event("ACTIONBAR_SLOT_CHANGED",slot);RunTimers()
    end
    -- The plans fn runs; the count restarts afterwards.
    local function Count(fn)
        plans=0;fn()
        local ran=plans;plans=0
        return ran
    end
    local function Unchanged(n)
        return Count(function() for _=1,n do Fire(62) end end)
    end
    actions[62]={kind="macro",id=2052,sub="spell",texture=62}
    local list=slotMap[62]
    assert(list and #list>0,"slot 62 is not shown by a button")
    if nativeReuse then
        assert(list[1].native,"slot 62 is not shown by a native button")
        -- The first sighting primes the slot; unchanged events then run nothing.
        Fire(62)
        local ran=Unchanged(12)
        print(("slot change, native: %d plans in 12 unchanged events"):format(ran))
        do
            local snapshot, snapshots = AB.snapshotChanged, 0
            AB.snapshotChanged = function(slot)
                assert(slot==62,"the snapshot was not told which slot changed")
                snapshots = snapshots + 1
            end
            local timersBefore = #timers
            Event("ACTIONBAR_SLOT_CHANGED",62)
            assert(#timers==timersBefore and snapshots==1, "stable native-only slot queued painter or skipped snapshot")
            AB.snapshotChanged = snapshot
        end
        do
            local runs, errorsBefore = 0, #dispatch.errors
            SecureHandlerExecute = function(frame, body)
                if frame == Bar(2).header and body == AB.SNIPPET.GRID then
                    runs = runs + 1
                    if runs == 1 then error("test: one failed grid unit") end
                end
                return execute(frame, body)
            end
            dispatch.expect = true
            AB.Regrid(Bar(2));RunTimers()
            assert(runs==1 and #dispatch.errors==errorsBefore+1 and #timers==0,
                "raising grid unit scheduled its own retry")
            Fire(62)
            assert(runs==2,"stable native slot did not wake the failed grid unit")
            dispatch.expect = false
            SecureHandlerExecute = function(frame,body)
                if body==AB.SNIPPET.GRID then plans=plans+1 end
                return execute(frame,body)
            end
        end
        assert(ran==0,("native slot change: %d plans in 12 unchanged events, expected 0"):format(ran))
        actions[62]=nil
        assert(Count(function() Fire(62) end)==1,"native: a removal did not run one plan")
        actions[62]={kind="spell",id=62,texture=62}
        assert(Count(function() Fire(62) end)==1,"native: a fill did not run one plan")
        actions[62]={kind="spell",id=63,texture=63}
        assert(Count(function() Fire(62) end)==1,"native: spell to other spell did not run one plan")
        assert(Unchanged(12)==0,"native: unchanged events after a spell change ran a plan")
        secretAction[62]="has"
        assert(Count(function() for _=1,5 do Fire(62) end end)==5,"native: an unreadable HasAction did not run a plan per event")
        secretAction[62]=nil
        assert(Count(function() Fire(62) end)==1,"native: the first readable event did not run one plan")
        assert(Unchanged(12)==0,"native: unchanged events after a readable answer ran a plan")
        -- A Blizzard hide of a shown reused button under its visible header is
        -- undone by the restricted OnHide wrap (KEEP_POST) without a grid plan.
        -- The hidden-header repair is the existing "hidden header repair" check.
        -- A child's OnHide cascades only while its header is visible.
        local shown,header=Button(2,1).button,Bar(2).header
        local headerWasShown=header.shown
        header:Show();RunTimers()
        assert(shown.shown and not shown.attrs.statehidden,"native: slot 61 is not shown before the Blizzard hide")
        assert(Count(function() shown:Hide() end)==0,"native: the wrap's restore ran a grid plan")
        assert(shown.shown and not shown.attrs.statehidden,"native: the OnHide wrap did not undo a Blizzard hide")
        if not headerWasShown then header:Hide() end
        actions[62]=saved;SecureHandlerExecute=execute;RunTimers()
        return
    end
    assert(not list[1].native,"slot 62 is shown only by native buttons")
    -- The macro's first event primes what the plan read.
    Fire(62)
    local ran=Unchanged(100)
    local used=0
    for _=1,100 do
        RunTimers()
        used=used+Cost(Event,"ACTIONBAR_SLOT_CHANGED",62)
    end
    local per=math.floor(used/100)
    print(("slot change: %d plans in 100 unchanged events, %d VM instructions per event"):format(ran,per))
    assert(ran==0,("unchanged macro slot ran %d plans in 100 events"):format(ran))
    Budget("unchanged slot change",per,SLOT_EVENT_BUDGET)
    -- a. The same macro, twelve more events.
    assert(Unchanged(12)==0,"a: unchanged macro slot ran a plan")
    do
        local button=list[1].button
        actions[62].count,actions[62].text="7","Old name"
        Fire(62)
        local texture,name,count,swipe=button.icon.SetTexture,button.Name.SetText,button.Count.SetText,
            button.cooldown.SetCooldownFromDurationObject
        local textures,names,counts,swipes=0,0,0,0
        function button.icon:SetTexture(value) textures=textures+1;texture(self,value) end
        function button.Name:SetText(value) names=names+1;name(self,value) end
        function button.Count:SetText(value) counts=counts+1;count(self,value) end
        function button.cooldown:SetCooldownFromDurationObject(value) swipes=swipes+1;swipe(self,value) end
        local used=Cost(function() for _=1,12 do Fire(62) end end)
        print(("stable macro paints: %d VM instructions, writes icon %d / name %d / count %d, cooldown %d")
            :format(used,textures,names,counts,swipes))
        assert(textures==0 and names==0 and counts==0 and swipes==0,"unchanged public macro art or ready swipe was rewritten")
        local action=actions[62]
        action.texture,action.text,action.count=64,"New name","8"
        action.cooldown={isActive=true,isEnabled=true,startTime=now,duration=30,modRate=1}
        action.charges={isActive=true,maxCharges=3,currentCharges=2}
        local chargeReads=calls.chargesBySlot[62] or 0
        Fire(62)
        assert(textures==1 and names==1 and counts==1 and swipes==1 and (calls.chargesBySlot[62] or 0)>chargeReads
            and button.icon.texture==64 and button.Name.text=="New name" and button.Count.text=="8"
            and button.cooldown.object and button.chargeCooldown.object, "same-ID macro kept old visual or cooldown data")
        action.texture,action.text,action.count=Secret(),Secret(),Secret()
        Fire(62);Fire(62)
        assert(textures==3 and names==3 and counts==3 and IsSecret(button.icon.texture)
            and IsSecret(button.Name.text) and IsSecret(button.Count.text), "secret macro output was suppressed or compared")
        action.texture,action.text,action.count=64,"New name","8"
        Fire(62);Fire(62)
        assert(textures==4 and names==4 and counts==4, "public macro output did not recover and dedupe after a secret")
        local active=action.cooldown
        local clears=button.cooldown.clears or 0
        action.cooldown=nil
        Fire(62);Fire(62)
        assert(not button.cooldown.object and button.cooldown.clears==clears+1,"a ready cooldown did not clear the old swipe once")
        local before=swipes
        action.secretDuration=true
        Fire(62);Fire(62)
        assert(swipes==before+2,"an opaque duration did not reach the native sink")
        action.secretDuration,action.cooldown=nil,active
        Fire(62)
        button.icon.SetTexture,button.Name.SetText,button.Count.SetText=texture,name,count
        button.cooldown.SetCooldownFromDurationObject=swipe
    end
    -- a2. 2026-11-16 Ironforge idle trace (Forever, 29.5 s): every pointer
    -- move over a unit sent ACTIONBAR_SLOT_CHANGED for the macro slots and one
    -- ACTIONBAR_UPDATE_COOLDOWN in the same frame. The flush painted each macro
    -- button whole (216 paints, each with its cooldown) and the cooldown walk
    -- of the same flush then read the same buttons again (186 more reads).
    -- Lua 5.1, this harness, slot 62 before -> after: cooldown swipes of the
    -- button in such a flush 2 -> 1; a walk in any later flush still reads it.
    do
        local button=list[1].button
        local swipe=button.cooldown.SetCooldownFromDurationObject
        local swipes=0
        function button.cooldown:SetCooldownFromDurationObject(value) swipes=swipes+1;swipe(self,value) end
        local function Reads(fn)
            RunTimers();now=now+1
            local reads=calls.duration
            swipes=0;fn();RunTimers()
            return calls.duration-reads
        end
        local paint=Reads(function() Event("ACTIONBAR_SLOT_CHANGED",62) end)
        assert(swipes==1,"a2: a slot paint did not paint its cooldown once")
        local walk=Reads(function() Event("ACTIONBAR_UPDATE_COOLDOWN") end)
        assert(swipes==1 and walk>=1,"a2: the action bar cooldown walk does not reach the macro button")
        local both=Reads(function() Event("ACTIONBAR_SLOT_CHANGED",62);Event("ACTIONBAR_UPDATE_COOLDOWN") end)
        print(("slot paint and cooldown walk in one flush: %d cooldown reads (paint %d, walk %d), %d swipes of the painted button")
            :format(both,paint,walk,swipes))
        assert(swipes==1 and both==paint+walk-1,"a2: the walk read a button again that the same flush had just painted")
        -- The count mark of the same frame is covered by that paint as well.
        both=Reads(function()
            Event("BAG_UPDATE_DELAYED");Event("ACTIONBAR_SLOT_CHANGED",62);Event("ACTIONBAR_UPDATE_COOLDOWN")
        end)
        assert(swipes==1 and both==paint+walk-1,"a2: the combined cooldown and count walk read a painted button again")
        -- A walk the cap moved to a later flush reads the button again.
        Reads(function() Event("ACTIONBAR_UPDATE_COOLDOWN") end)
        swipes=0
        Event("ACTIONBAR_SLOT_CHANGED",62);Event("ACTIONBAR_UPDATE_COOLDOWN");RunDue()
        assert(swipes==1,"a2: the capped flush did not paint the slot at once")
        RunTimers()
        assert(swipes==2,"a2: the trailing cooldown walk skipped a button painted in an earlier flush")
        -- So does the walk of the next frame.
        Reads(function() Event("ACTIONBAR_SLOT_CHANGED",62) end)
        Reads(function() Event("ACTIONBAR_UPDATE_COOLDOWN") end)
        assert(swipes==1,"a2: a later cooldown event skipped a button painted before")
        -- A paint that raised painted no cooldown: the walk still reads it.
        do
            local icon=button.icon
            local setTexture,errorsBefore=icon.SetTexture,#dispatch.errors
            function icon:SetTexture() error("test: one failed slot paint") end
            local texture=actions[62].texture
            actions[62].texture=161
            dispatch.expect=true
            Reads(function() Event("ACTIONBAR_SLOT_CHANGED",62);Event("ACTIONBAR_UPDATE_COOLDOWN") end)
            dispatch.expect=false
            icon.SetTexture=setTexture
            assert(#dispatch.errors==errorsBefore+1 and swipes==1,
                "a2: a raising slot paint kept the cooldown walk off its button")
            actions[62].texture=texture
            Fire(62);Fire(62)
        end
        button.cooldown.SetCooldownFromDurationObject=swipe
    end
    -- a3. Same trace: each of the 216 slot paints wrote the icon's Show and
    -- vertex color, the count's text (216 :SetText at Paint.lua:181) and alpha
    -- and the equipped border's Hide again with what the button already had:
    -- 1,080 widget writes, 0.85 ms of the paints' 9.14 ms. Only a write of the
    -- suite's own last public value is skipped. Check the live checked state
    -- (clicks can toggle it) and retain native writes for opaque durations.
    -- Lua 5.1, 12 unchanged paints of slot 62 with a public nil count and a
    -- ready cooldown, widget writes: 84 originally, then 24, now zero.
    do
        local button=list[1].button
        local icon,count,border=button.icon,button.Count,button.Border
        local writes,restore={},{}
        local function Watch(label,object,method)
            local real=object[method]
            writes[label]=0
            restore[#restore+1]={object,method,rawget(object,method)}
            object[method]=function(...) writes[label]=writes[label]+1;return real(...) end
        end
        Watch("iconShow",icon,"Show");Watch("tint",icon,"SetVertexColor")
        Watch("count",count,"SetText");Watch("alpha",count,"SetAlpha")
        Watch("borderHide",border,"Hide");Watch("borderShow",border,"Show")
        Watch("checked",button,"SetChecked");Watch("swipe",button.cooldown,"SetCooldownFromDurationObject")
        local api=AB.Painter.api
        local displayCount,hideEmpty=api.DisplayCount,M.config.hideEmptyCharges
        -- The client's answer as it is, nil included.
        api.DisplayCount=function(slot) local a=actions[slot];return a and a.count end
        local action={kind="macro",id=2052,sub="spell",texture=62}
        actions[62]=action
        M.config.hideEmptyCharges=false
        Fire(62)
        assert(count.text==nil and count.alpha==1 and icon.shown and not border.shown,"a3: the first paint left stale art")
        for label in pairs(writes) do writes[label]=0 end
        for _=1,12 do Fire(62) end
        local total=0
        for _,n in pairs(writes) do total=total+n end
        print(("unchanged macro paints, nil count: %d widget writes in 12 paints (show %d, tint %d, count %d, alpha %d, border %d, checked %d, swipe %d)")
            :format(total,writes.iconShow,writes.tint,writes.count,writes.alpha,writes.borderHide,writes.checked,writes.swipe))
        assert(writes.iconShow==0 and writes.tint==0 and writes.count==0 and writes.alpha==0 and writes.borderHide==0,
            "a3: an unchanged paint repeated a write of its own last public value")
        assert(writes.checked==0 and writes.swipe==0 and writes.borderShow==0,"a3: stable checked state or ready swipe was rewritten")
        button.checked=true
        Fire(62);Fire(62)
        assert(writes.checked==1 and button.checked==false,"a3: an external checked-state toggle was not corrected")
        -- Count: a string, a public nil and a secret stay apart.
        action.count="3";Fire(62);Fire(62)
        assert(writes.count==1 and count.text=="3","a3: a count after a nil one was not written once")
        action.count=nil;Fire(62);Fire(62)
        assert(writes.count==2 and count.text==nil,"a3: a nil count after a string did not clear the text once")
        action.count=Secret();Fire(62);Fire(62)
        assert(writes.count==4 and IsSecret(count.text),"a3: a secret count after a nil one was suppressed or compared")
        action.count=nil;Fire(62);Fire(62)
        assert(writes.count==5 and count.text==nil,"a3: a nil count after a secret did not clear the text once")
        -- Equipped border: shown per paint, hidden once.
        action.equipped=true;Fire(62)
        assert(writes.borderShow==1 and border.shown,"a3: the equipped border was not shown")
        action.equipped=nil;Fire(62);Fire(62)
        assert(writes.borderHide==1 and not border.shown,"a3: the equipped border was not hidden once")
        -- Tint: a new usability and a new style generation both repaint it.
        action.usable=false;Fire(62);Fire(62)
        assert(writes.tint==1 and icon.vertex[1]==.4,"a3: an unusable action kept its tint")
        action.usable=nil;Fire(62)
        assert(writes.tint==2 and icon.vertex[1]==1,"a3: a usable action kept the unusable tint")
        AB.BuildStyle();Fire(62);Fire(62)
        assert(writes.tint==3,"a3: a slot paint after a style change kept the tint of the old colors")
        -- Count alpha: a hidden count is written on every paint, a shown one once.
        M.config.hideEmptyCharges=true
        action.charges={isActive=false,maxCharges=2,currentCharges=0}
        writes.alpha=0;Fire(62);Fire(62)
        assert(writes.alpha==2 and count.alpha==0,"a3: an empty charge count was not hidden on each paint")
        -- The style pass shows the count again; the next paint hides it.
        count:SetAlpha(1);Fire(62)
        assert(writes.alpha==4 and count.alpha==0,"a3: a hidden count stayed shown after another writer showed it")
        action.charges=nil;Fire(62);Fire(62)
        assert(writes.alpha==5 and count.alpha==1,"a3: a refilled charge count was not shown once")
        M.config.hideEmptyCharges=hideEmpty
        -- An emptied and refilled slot shows its icon again; a Show that raised
        -- is repeated by the next paint.
        actions[62]=nil;Fire(62)
        assert(not icon.shown,"a3: an emptied slot kept its icon")
        local show,errorsBefore=icon.Show,#dispatch.errors
        icon.Show=function() error("test: one failed icon show") end
        actions[62]=action
        dispatch.expect=true
        Fire(62)
        dispatch.expect=false
        icon.Show=show
        assert(#dispatch.errors==errorsBefore+1 and not icon.shown,"a3: the raising Show was not reported")
        writes.iconShow=0;Fire(62);Fire(62)
        assert(writes.iconShow==1 and icon.shown,"a3: a refilled slot did not show its icon once")
        for i=1,#restore do restore[i][1][restore[i][2]]=restore[i][3] end
        api.DisplayCount=displayCount
        Fire(62)
    end
    -- b. The macro's resolved spell changes; the slot itself does not.
    actions[62]={kind="macro",id=2053,sub="spell",texture=62}
    assert(Unchanged(12)==0,"b: a macro slot's resolved spell alone ran a plan")
    -- c. Each real change runs exactly one plan, then its unchanged event none.
    local function Step(label,action)
        actions[62]=action
        assert(Count(function() Fire(62) end)==1,label..": expected one plan")
        assert(Unchanged(3)==0,label..": the unchanged event after it ran a plan")
    end
    Step("macro to empty",nil)
    Step("empty to spell",{kind="spell",id=62,texture=62})
    Step("spell to other spell",{kind="spell",id=63,texture=63})
    Step("spell to macro",{kind="macro",id=2052,sub="spell",texture=62})
    Step("macro to empty again",nil)
    -- d. Unreadable answers run a plan every event; once readable, the first
    -- event runs one plan and the unchanged ones after it none.
    actions[62]={kind="spell",id=62,texture=62}
    Fire(62)
    secretAction[62]="has"
    assert(Count(function() for _=1,5 do Fire(62) end end)==5,"d: an unreadable HasAction did not run a plan per event")
    secretAction[62]="kind"
    assert(Count(function() for _=1,3 do Fire(62) end end)==3,"d: an unreadable action kind did not run a plan per event")
    secretAction[62]=nil
    assert(Count(function() Fire(62) end)==1,"d: the first readable event did not run one plan")
    assert(Unchanged(12)==0,"d: unchanged events after a readable answer ran a plan")
    -- e. A slot no button shows forgets what it saw. Bar 1 pages to 2, so
    -- slot 1 leaves its button; the slot changes meanwhile and its events run
    -- nothing. Back on page 1 its first unchanged event runs one plan.
    local slot1=actions[1]
    actions[1]={kind="spell",id=1001,texture=101}
    Fire(1)
    -- The header's paging attribute runs the product's page change.
    local function Page(page)
        Bar(1).header:SetAttribute("actionpage",page)
        RunTimers()
    end
    Page(2)
    assert(not slotMap[1] or #slotMap[1]==0,"e: bar 1 page 2 still shows slot 1")
    actions[1]=nil
    local timersBefore=#timers
    Event("ACTIONBAR_SLOT_CHANGED",1)
    assert(#timers==timersBefore,"e: unmapped slot scheduled an empty paint")
    assert(Count(function() Fire(1) end)==0,"e: an event for an unmapped slot ran a plan")
    do
        local icon=list[1].button.icon
        local setTexture, runs, errorsBefore=icon.SetTexture,0,#dispatch.errors
        function icon:SetTexture(value)
            runs=runs+1
            if runs==1 then error("test: one failed slot paint") end
            setTexture(self,value)
        end
        actions[62].texture=160
        dispatch.expect=true
        Fire(62)
        assert(runs==1 and #dispatch.errors==errorsBefore+1 and #timers==0,
            "raising slot paint scheduled its own retry")
        Fire(1)
        assert(runs==2 and icon.texture==160,"unmapped slot did not wake the failed paint")
        dispatch.expect=false
        icon.SetTexture=setTexture
    end
    actions[1]={kind="spell",id=1001,texture=101}
    Page(1)
    assert(slotMap[1] and #slotMap[1]>0 and Button(1,1).slot==1,"e: slot 1 is not shown again")
    assert(Count(function() Fire(1) end)==1,"e: the first event after the slot is shown again did not run one plan")
    assert(Count(function() for _=1,12 do Fire(1) end end)==0,"e: unchanged events after the slot is shown again ran a plan")
    actions[1]=slot1
    -- f. Stopping and starting the dispatcher drops what it saw (Reset).
    AB.StopDispatcher()
    AB.StartDispatcher()
    RunTimers()
    assert(Count(function() Fire(62) end)==1,"f: the first event after a restart did not run one plan")
    assert(Unchanged(12)==0,"f: unchanged events after a restart ran a plan")
    actions[62]=saved
    SecureHandlerExecute=execute
    RunTimers()
end

------------------------------------------------------------------ reveal cache
-- 2026-11-11 traces: every CURSOR_CHANGED ended in AB.ApplyDrag, which ran
-- AB.Reveal(2, false) and AB.Reveal(4, false): two protected executes (about
-- 0.15 ms each) with nothing changed. Lua 5.1, this harness, before -> after
-- reveal executes per unchanged cursor change (settled, empty cursor): 2 -> 0.
-- Bit 4 costs one execute only after a secure pickup (secureReveal).
local SNAP_PLACED, SNAP_EMPTIED = "true true true 2", "true false false 0"
if nativeReuse then SNAP_PLACED, SNAP_EMPTIED = "false false true 2", "false false true 0" end
local function TestRevealCache()
    RunTimers()
    local grid,execute=AB.grid,SecureHandlerExecute
    local names={}
    for _,bit in ipairs({2,4,8,16}) do
        for _,on in ipairs({"true","false"}) do
            names[('self:RunAttribute("msuf-reveal",%d,%s)'):format(bit,on)]=bit..","..on
        end
    end
    local runs={}
    SecureHandlerExecute=function(frame,body)
        if frame==grid and names[body] then runs[#runs+1]=names[body] end
        return execute(frame,body)
    end
    local function Drain()
        for i=#runs,1,-1 do runs[i]=nil end
    end
    local function Ran(label,...)
        local got,want=table.concat(runs," "),table.concat({...}," ")
        Drain()
        assert(got==want,label..": reveal executes {"..got.."}, expected {"..want.."}")
    end
    -- One CURSOR_CHANGED and the settle it starts.
    local function Change(kind)
        cursor=kind
        Event("CURSOR_CHANGED")
        RunTimers()
    end
    local function Snap()
        return ("%s %s %s %s"):format(tostring(Bar(2).header.shown),tostring(Bar(5).header.shown),
            tostring(Button(5,4).button.shown),tostring(Bar(5).header.attrs.gridmask))
    end
    local savedEdit=S.editMode
    cursor=nil
    Change(nil)
    Drain()
    -- a. Unchanged empty cursor: no reveal execute.
    for _=1,20 do Change(nil) end
    Ran("a: 20 unchanged empty cursor changes")
    -- b. A placeable cursor, then emptied: one 2,true; then 2,false and 4,false.
    local start=Snap()
    Change("spell")
    Ran("b: placeable cursor","2,true")
    local placed=Snap()
    Change(nil)
    Ran("b: emptied","2,false","4,false")
    local emptied=Snap()
    for _=1,5 do Change(nil) end
    Ran("b: further empty changes")
    print(("reveal visible: start %s, placed %s, emptied %s"):format(start,placed,emptied))
    assert(placed==SNAP_PLACED,"b: buttons after a placeable cursor changed: "..placed)
    assert(emptied==SNAP_EMPTIED,"b: buttons after the cursor emptied changed: "..emptied)
    -- c. Picked up and emptied before the settle: only bit 4 is cleared.
    cursor="spell";Event("CURSOR_CHANGED")
    cursor=nil;Event("CURSOR_CHANGED")
    RunTimers()
    Ran("c: pickup over before the settle","4,false")
    -- c2. A drag applied without its cursor event: ApplyDrag marks it too.
    cursor="spell";AB.ApplyDrag()
    Ran("c2: placeable cursor applied directly","2,true")
    cursor=nil;Event("CURSOR_CHANGED");RunTimers()
    Ran("c2: emptied","2,false","4,false")
    -- c3. A settle that cannot reach the grid keeps the pending clear.
    cursor="spell";Event("CURSOR_CHANGED");RunTimers()
    Ran("c3: placeable cursor","2,true")
    local held=AB.grid
    AB.grid=nil
    cursor=nil;Event("CURSOR_CHANGED");RunTimers()
    AB.grid=held
    Ran("c3: settle without a grid")
    Change(nil)
    Ran("c3: emptied afterwards","2,false","4,false")
    -- d. Combat: no execute; the clear waits for combat to end.
    combat=true
    Change("spell")
    Change(nil)
    Ran("d: combat drag and its end")
    combat=false
    cursor=nil
    Event("PLAYER_REGEN_ENABLED");RunTimers()
    Ran("d: after combat","4,false")
    -- e. Edit mode (bit 8) and panels (bit 16): only real changes execute.
    AB.ApplyVisibility()
    Ran("e: unchanged visibility")
    S.editMode=true
    AB.ApplyVisibility()
    Ran("e: edit mode on","8,true")
    AB.ApplyVisibility()
    Ran("e: edit mode unchanged")
    S.editMode=savedEdit or false
    AB.ApplyVisibility()
    Ran("e: edit mode off","8,false")
    AB.Reveal(8,nil)
    Ran("e: a nil request is off")
    local oldBook=PlayerSpellsFrame
    local showPanels=c.showOnPanels
    PlayerSpellsFrame=NewFrame("Frame",nil,UIParent)
    PlayerSpellsFrame.SpellBookFrame=NewFrame("Frame",nil,PlayerSpellsFrame)
    PlayerSpellsFrame.SpellBookFrame:Show();PlayerSpellsFrame:Hide()
    assert(S.Set("actionbars","showOnPanels",true))
    AB.SyncPanelReveal()
    Drain()
    AB.SyncPanelReveal()
    Ran("e: unchanged panels")
    PlayerSpellsFrame:Show()
    Ran("e: spellbook open","16,true")
    PlayerSpellsFrame:Hide()
    Ran("e: spellbook closed","16,false")
    assert(S.Set("actionbars","showOnPanels",showPanels))
    PlayerSpellsFrame=oldBook
    -- A reveal refused in combat is not remembered.
    combat=true
    assert(AB.Reveal(16,true)==false,"e: a reveal in combat reported success")
    combat=false
    Ran("e: refused reveal runs nothing")
    AB.Reveal(16,true)
    Ran("e: refused request is not remembered","16,true")
    AB.Reveal(16,false)
    Ran("e: reveal off","16,false")
    -- f. Disable and enable again: the first settle runs both reveals once.
    assert(S.Set("actionbars","enabled",false))
    assert(S.Set("actionbars","enabled",true))
    RunTimers()
    -- The enable refresh runs the reveals again (the forgotten bits are
    -- unknown); the settle after it finds them already set.
    Ran("f: re-enabling","8,false","2,false","4,false")
    Change(nil)
    Ran("f: first settle after re-enabling")
    for _=1,3 do Change(nil) end
    Ran("f: unchanged empty cursor after re-enabling")
    -- h. Budget: 100 unchanged cursor changes.
    local n=0
    for _=1,100 do
        Change(nil)
        n=n+#runs
        Drain()
    end
    print(("reveal executes: %d in 100 unchanged cursor changes"):format(n))
    assert(n==0,("%d reveal executes in 100 unchanged cursor changes"):format(n))
    S.editMode=savedEdit
    cursor=nil
    SecureHandlerExecute=execute
    RunTimers()
end

-- Actions: bar 1 page 1 and page 2, one spell on bar 2 (slot 61), a flyout
-- on bar 3 (slot 49), an empower spell on bar 4 (slot 25).
for slot=1,12 do actions[slot]={kind="spell",id=1000+slot,texture=100+slot} end
for slot=13,18 do actions[slot]={kind="spell",id=2000+slot,texture=200+slot} end
actions[61]={kind="spell",id=61,texture=61,count="3"}
actions[49]={kind="flyout",id=7,texture=49}
actions[25]={kind="spell",id=25,texture=25}
pressHold[25]=true
bindings.ACTIONBUTTON1={"1"};bindings.ACTIONBUTTON2={"2"}
bindings.MULTIACTIONBAR1BUTTON1={"SHIFT-1"};bindings.MULTIACTIONBAR2BUTTON1={"F"}
bindings.MSUFSUITE_BAR9_BUTTON1={"CTRL-BUTTON4","MOUSEWHEELUP"}
bindings.SHAPESHIFTBUTTON1={"Z"};bindings.BONUSACTIONBUTTON2={"ALT-3"}
forms=2
petActions[1]="Attack"

------------------------------------------------------------------ enable
S.started=true
local builtBefore=created
c.enabled = false
-- DA-1: a profile that shows empty stance slots (the default for normal bars,
-- reached through Copy To) is in place at the FIRST enable of a session, where
-- the first layout runs before the first style pass built AB.style. The module
-- must start with its empty-slot art, not fail with Blizzard's bars disposed.
assert(AB.style==nil,"the first layout of a session must not have a style yet")
c.bar11ShowEmpty = true
c.bar11Buttons = 8
if arg[2]=="native" then c.assistStyle=1 end
-- The client can cut that first enable ("script ran too long") in the middle of AB.Build; the module stops.
-- The next start finishes the build: every bar and button exists once, none twice.
local createFrame,cut=CreateFrame,true
CreateFrame=function(kind,name,...)
    if cut and name=="MSUFSuiteBar9Button7" then cut=false;error("script ran too long") end
    return createFrame(kind,name,...)
end
dispatch.expect=true;dispatch.errors={}
assert(S.Set("actionbars","enabled",true))
CreateFrame=createFrame
assert(not cut and not M.active and S.Status("actionbars")=="Stopped after an error"
    and tostring(dispatch.errors[1]):find("script ran too long",1,true),"the cut build did not stop the module")
dispatch.errors={}
assert(S.Set("actionbars","enabled",true))
do
    local made={}
    for _,frame in ipairs(allFrames) do
        local name=frame.name
        if name and (name:find("^MSUFSuiteBar%d+$") or name:find("^MSUFSuiteBar%d+Button%d+$")) then
            made[name]=(made[name] or 0)+1
            assert(made[name]==1,"the resumed build made "..name.." twice")
        end
    end
    for index=1,12 do
        local bar=AB.bars[index]
        assert(bar and made["MSUFSuiteBar"..index]==1 and bar.header==_G["MSUFSuiteBar"..index],
            "the resumed build left bar "..index.." without its one header")
        if index<=10 then
            assert(#bar.buttons==12,"the resumed build left bar "..index.." with "..#bar.buttons.." buttons")
            for i=1,12 do
                local button=bar.buttons[i].button
                assert(AB.records[button]==bar.buttons[i] and (bar.native or button==_G["MSUFSuiteBar"..index.."Button"..i]),
                    "the resumed build did not record bar "..index.." button "..i)
            end
        end
    end
end
dispatch.expect=false
assert(#dispatch.errors==0,"first enable with ShowEmpty raised: "..tostring(dispatch.errors[1]))
assert(M.active and S.states.actionbars.active and S.Status("actionbars")=="Active",
    "first enable with ShowEmpty left the module stopped")
RunTimers()
if arg[2]=="native" then
    local original={bar2Size=c.bar2Size,bar2HeightPercent=c.bar2HeightPercent,bar11Size=c.bar11Size}
    assert(S.SetMany("actionbars",{bar2Size=24,bar2HeightPercent=75,bar11Size=20}))
    local action,stance=Button(2,1).button,Button(11,1).button
    combat=true
    AssistedCombatManager:SetAssistedHighlightFrameShown(action,true)
    AssistedCombatManager:SetAssistedHighlightFrameShown(stance,true)
    combat=false
    local art=action.AssistedCombatHighlightFrame.Flipbook
    local stanceArt=stance.AssistedCombatHighlightFrame.Flipbook
    local function Near(a,b) return math.abs(a-b)<.001 end
    assert(Near(art.width,24*66/45) and Near(art.height,18*66/45),
        "first Blizzard recommendation ignored the rectangular button size")
    assert(Near(stanceArt.width,32) and Near(stanceArt.height,32),"stance highlight ignored the small-button template")
    assert(S.SetMany("actionbars",{bar2Size=40,bar2HeightPercent=100}))
    assert(Near(art.width,40*66/45) and Near(art.height,art.width),"visible Blizzard recommendation missed a resize")
    art.GetWidth=Secret
    assert(S.Set("actionbars","bar2Size",30))
    art.GetWidth=nil
    AssistedCombatManager:SetAssistedHighlightFrameShown(action,true)
    assert(Near(art.width,30*66/45) and Near(art.height,art.width),"Blizzard recommendation did not retry readable geometry")
    AssistedCombatManager:SetAssistedHighlightFrameShown(action,false)
    AssistedCombatManager:SetAssistedHighlightFrameShown(stance,false)
    assert(S.Set("actionbars","enabled",false))
    assert(art.width==66 and art.height==66 and stanceArt.width==48 and stanceArt.height==48,
        "disabling action bars kept the Suite recommendation size")
    assert(S.Set("actionbars","enabled",true))
    assert(S.SetMany("actionbars",original) and S.Set("actionbars","assistStyle",2))
end
assert(AB.style and Bar(11).count==8 and Bar(11).emptySlots and Bar(11).emptySlots[3].shown,
    "first enable with ShowEmpty did not draw the empty stance slots")
do
    local color = Bar(11).emptySlots[3].color
    local sr, sg, sb = S.RGB(c.slotColor)
    assert(color and color[1]==sr and color[2]==sg and color[3]==sb and color[4]==c.slotAlpha/100,
        "first-layout empty stance art was not painted with the configured slot style")
end
local frames=created-builtBefore
assert(c.imported==true,"first enable must import Blizzard's layout")
assert(S.SetMany("actionbars", { bar11ShowEmpty=true, bar11Buttons=8 }))
RunTimers()
assert(Bar(11).count==8 and Bar(11).emptySlots[3].shown and not Bar(11).buttons[3].button.shown,
    "empty stance slots must be passive Suite art")
do
    -- Empty stance slots follow the bar's own round buttons, also when only ShowEmpty lays them out.
    local bar = Bar(11)
    local function Mask() local mask = bar.slotMasks and bar.slotMasks[bar.emptySlots[4]] return mask and mask.attached and mask.texture end
    local round = c.bar11RoundButtons
    assert(not round and not Mask(), "a square stance bar masks its empty slots")
    assert(S.Set("actionbars", "bar11RoundButtons", true)); RunTimers()
    assert(bar.buttons[1].roundLook and Mask() == bar.buttons[1].roundLook.fill, "empty stance slots stayed square beside round buttons")
    assert(S.Set("actionbars", "bar11ShowEmpty", false)); RunTimers()
    assert(S.Set("actionbars", "bar11ShowEmpty", true)); RunTimers()
    assert(Mask() == bar.buttons[1].roundLook.fill, "ShowEmpty laid out square slots on a round stance bar")
    assert(S.Set("actionbars", "bar11RoundButtons", round)); RunTimers()
    assert(not Mask(), "empty stance slots kept the round mask")
end
do
    local color, alpha = c.slotColor, c.slotAlpha
    for _, count in ipairs({ 3, 1, 2 }) do
        forms = count
        Event("UPDATE_SHAPESHIFT_FORMS");RunTimers()
        assert(Bar(11).count==8 and Bar(11).buttons[count].button.shown,
            "ShowEmpty concealed a newly available native form")
        assert(Bar(11).emptySlots[count+1].shown and not Bar(11).buttons[count+1].button.shown,
            "ShowEmpty did not restore art after a form disappeared")
        if Bar(11).emptySlots[count] then assert(not Bar(11).emptySlots[count].shown, "form retained stale empty art") end
    end
    assert(S.SetMany("actionbars", { slotColor="804020", slotAlpha=30 }));RunTimers()
    local rgba = Bar(11).emptySlots[3].color
    assert(math.abs(rgba[1]-128/255)<0.001 and math.abs(rgba[2]-64/255)<0.001
        and math.abs(rgba[3]-32/255)<0.001 and rgba[4]==0.3, "empty stance art retained old style")
    assert(S.SetMany("actionbars", {slotColor=color,slotAlpha=alpha}));RunTimers()
end
assert(S.Set("actionbars", "bar11ShowEmpty", false)); RunTimers()
assert(Bar(11).count==2 and not Bar(11).emptySlots[3].shown, "stance empty slots did not clear")
assert(S.ActionBarPreviewSlot(2,1)==61,"menu preview did not resolve the selected runtime bar")
assert((triggered[BINDINGS_EVENT] or 0)>0,"starting the bars did not tell the cooldown manager its key texts changed")
assert(c.pickupModifier == 1 and pickupWrites == 0,
    "the default must preserve Blizzard's pickup modifier")
assert(S.Set("actionbars", "pickupModifier", 3) and pickupModifier == "CTRL" and pickupWrites == 1,
    "an explicit Ctrl choice must update Blizzard's pickup action")
M:Refresh()
assert(pickupWrites == 1, "unrelated refreshes must not rewrite the pickup modifier")
assert(S.Set("actionbars", "pickupModifier", 1))
pickupModifier = "ALT"
M:Refresh()
assert(pickupModifier == "ALT" and pickupWrites == 1,
    "returning to Blizzard's setting must stop overriding external changes")

-- Exercise the client selected by the runner. A dormant action bar must actually
-- be hidden, including the native icon grid and the separate text overlay.
local function Hover(bar, over)
    local sensor=assert(bar.hoverSensor,"missing hover sensor for bar "..bar.index)
    bar.header.mouseOver,sensor.mouseOver=over,over
    Fire(sensor:IsShown() and sensor or bar.header,over and "OnEnter" or "OnLeave",true)
end
do
    for _,index in ipairs({1,2,9,10,11}) do
        local bar,button=Bar(index),Button(index,1).button
        assert(not bar.header:IsShown() and not button:IsVisible() and bar.paintDormant,
            "0% mouseover kept the action grid visible: "..index)
        assert(bar.hoverSensor:IsShown() and not bar.hoverSensor.mouseClick and bar.hoverSensor.motion)
        combat=true
        local sensor=bar.hoverSensor
        assert(sensor:IsVisible() and sensor:GetParent()==UIParent and select(2,sensor:GetPoint())==bar.header,
            "hover area does not follow the hidden header independently")
        -- Motion is authoritative even when the separate rectangle query has
        -- not caught up yet. A frame appearing under a still cursor is not.
        bar.header.mouseOver,sensor.mouseOver=false,false
        Fire(sensor,"OnEnter",false)
        assert(not bar.header:IsShown() and bar.paintDormant,"non-motion entry woke a hidden bar")
        Fire(sensor,"OnEnter",true)
        bar.header.mouseOver,sensor.mouseOver=true,true
        assert(bar.header:IsShown() and not bar.paintDormant,"combat hover failed to wake bar "..index)
        if index<=9 then assert(EffectiveAlpha(button.Count)==1,"hover did not restore stack text") end
        Hover(bar,false)
        if button.Count then button.Count:SetAlpha(1) end
        assert(not bar.header:IsShown() and not button:IsVisible() and bar.paintDormant,
            "combat leave or count repaint exposed a hidden bar "..index)
        combat=false
    end
    assert(S.Set("actionbars","bar2FadeAlpha",1))
    assert(Bar(2).header:IsShown() and Bar(2).header.alpha==.01 and EffectiveAlpha(Button(2,1).button.Count)==.01,
        "an explicitly configured 1% must still be visible")
    assert(S.Set("actionbars","bar2FadeAlpha",0))
    assert(S.Set("actionbars","bar2ClickThrough",true))
    assert(Bar(2).hideHoverActive and not Bar(2).header:IsShown() and Bar(2).hoverSensor:IsShown()
        and not Bar(2).header.mouse and Bar(2).header.motion,"click-through lost secure hover")
    assert(S.Set("actionbars","bar2ClickThrough",false))
end

-- One native animation per configured button, no extra callbacks on input.
do
    local rec=Button(1,1)
    assert(not c.pressRipple and not rec.pressRipple and not rec.rippleArt)
    local previous=Region.CreateAnimationGroup
    local made=0
    function Region:CreateAnimationGroup()
        assert(not combat,"press animation allocated in combat")
        made=made+1
        local group={plays=0,scripts={}}
        function group:CreateAnimation(kind)
            local step={}
            self[kind]=step
            function step:SetOrder(v) self.order=v end
            function step:SetScaleFrom(v) self.first=v end
            function step:SetScaleTo(v) self.last=v end
            function step:SetFromAlpha(v) self.first=v end
            function step:SetToAlpha(v) self.last=v end
            function step:SetSmoothing(v) self.easing=v end
            function step:SetOrigin(v) self.origin=v end
            function step:SetDuration(v) self.duration=v end
            return step
        end
        function group:SetScript(name,fn) self.scripts[name]=fn end
        function group:Stop()
            self.playing=false
            if self.scripts.OnStop then self.scripts.OnStop(self) end
        end
        function group:Play() self.playing=true;self.plays=self.plays+1 end
        function group:Finish()
            self.playing=false
            if self.scripts.OnFinished then self.scripts.OnFinished(self) end
        end
        return group
    end
    local count=c.bar1Buttons
    assert(S.SetMany("actionbars",{pressRipple=true,bar1Buttons=1,bar1RoundButtons=true}))
    local group=assert(rec.pressRipple)
    assert(not Button(1,2).pressRipple and not Button(1,2).rippleArt)
    assert(rec.rippleArt.texture:match("PressCircle.tga$") and rec.rippleArt.alpha==0 and not rec.rippleArt.shown,
        "idle ripple texture must start hidden")
    assert(group.Scale.last>1 and group.Scale.first<1 and group.Alpha.last==0)
    assert(group.Scale.duration==group.Alpha.duration and group.Scale.duration<.3)
    local before=made
    combat=true
    AB.SetPushed(rec,true)
    assert(rec.rippleArt.shown,"ripple texture did not show when playing")
    AB.SetPushed(rec,true)
    AB.SetPushed(rec,false)
    group:Finish()
    assert(not rec.rippleArt.shown,"ripple texture did not hide on OnFinished")
    assert(group.plays==1,"repeat press or key-up restarted the animation")
    Fire(rec.button,"OnMouseDown","LeftButton")
    assert(rec.rippleArt.shown,"mouse press did not show ripple texture")
    Fire(rec.button,"OnMouseUp","LeftButton")
    assert(group.plays==2 and made==before,"click didn't reuse the native effect")
    combat=false
    assert(S.SetMany("actionbars",{bar1Buttons=count,bar1RoundButtons=false}))
    assert(group==rec.pressRipple and not group.playing and not rec.rippleArt.shown
        and rec.rippleArt.texture:match("PressSquare.tga$"))
    -- Hidden template art and macro Name text truly Hide() instead of sitting at alpha 0.
    local slotArt,slotBg=rec.button.SlotArt,rec.button.SlotBackground
    assert((not slotArt or not slotArt.shown) and (not slotBg or not slotBg.shown),
        "SlotArt/SlotBackground must truly Hide()")
    local prevMacro=c.bar1Macro
    assert(S.Set("actionbars","bar1Macro",false))
    assert(rec.button.Name and not rec.button.Name.shown,"hidden macro Name must truly Hide()")
    assert(S.Set("actionbars","bar1Macro",true))
    assert(rec.button.Name and rec.button.Name.shown,"enabled macro Name did not re-show")
    assert(S.Set("actionbars","bar1Macro",prevMacro))
    if count>1 then assert(Button(1,2).pressRipple) end
    assert(S.Set("actionbars","pressRipple",false))
    assert(not rec.pressRipple and not group.playing and not rec.rippleArt.shown)
    AB.SetPushed(rec,true)
    AB.SetPushed(rec,false)
    assert(group.plays==2,"disabled animation played")
    -- Reuse the native animation model for the timed zero-opacity path.
    local bar = Bar(2)
    bar.header.CreateAnimationGroup=Region.CreateAnimationGroup
    assert(S.Set("actionbars","bar2FadeDuration",0.25));RunTimers()
    assert(bar.hideHoverActive and not bar.header:IsShown(), "fade duration left the idle grid up")
    local h,sensor=bar.header,bar.hoverSensor
    h.mouseOver,sensor.mouseOver=true,true
    combat=true
    Fire(sensor,"OnEnter",true)
    assert(h:IsShown() and not bar.paintDormant and h.autoHideDelay>=0.25)
    bar.fade.group:Finish()
    h.mouseOver,sensor.mouseOver=false,false
    Fire(sensor,"OnLeave",true)
    assert(h:IsShown() and bar.fade.group.playing and bar.fade.alpha.last==0,
        "timed hover cut off the animation or faded to residual opacity")
    bar.fade.group:Finish()
    assert(h.alpha==0 and bar.paintDormant,"fade did not reach zero")
    -- SecureHoverDriver expires the registration after leaving the rect.
    assert(h.autoHideDelay)
    secure=secure+1;h:Hide();secure=secure-1
    assert(bar.paintDormant and not h:IsShown())
    combat=false
    assert(S.Set("actionbars","bar2FadeDuration",0));RunTimers()
    bar.header.CreateAnimationGroup=nil
    Region.CreateAnimationGroup=previous
end

-- Flat buttons use cropped icons; the same settings work on both reuse paths.
do
    local before={bar1Size=c.bar1Size,bar1HeightPercent=c.bar1HeightPercent,bar1Rows=c.bar1Rows,
        bar1Spacing=c.bar1Spacing,bar1CooldownSize=c.bar1CooldownSize,bar1CooldownAutoSize=c.bar1CooldownAutoSize}
    assert(S.SetMany("actionbars",{bar1Size=48,bar1HeightPercent=67,bar1Rows=2,bar1Spacing=4,
        bar1CooldownSize=30,bar1CooldownAutoSize=true}))
    local button=Button(1,1).button
    assert(button.width==48 and button.height==32 and Bar(1).header.height==68,
        "flat action button geometry did not reach the owned bar")
    local coords=button.icon.coords
    assert(coords[1]<coords[3] and math.abs((coords[2]-coords[1])/(coords[4]-coords[3])-48/32)<.001,
        "flat icons were stretched instead of cropped")
    local rec=Button(1,1)
    assert(button.icon.points[1][4]==0 and button.icon.points[2][4]==0 and rec.borderEdges[1].shown,
        "a flat border should overlay the full art")
    assert(button.cooldown.points[1][2]==rec.slotTexture and button.chargeCooldown.points[1][2]==rec.slotTexture
        and button.lossOfControlCooldown.points[1][2]==rec.slotTexture and rec.slotTexture.points[1][4]==1,
        "the three swipes should stay inside the border")
    assert(not rec.borderEdges[1].snapWrites and not rec.borderEdges[1].biasWrites, "keep native edge rounding")
    assert(not button.icon.snapWrites and not button.icon.biasWrites, "natural icon sampling on owned and native bars")
    assert(button.cooldown:GetCountdownFontString().font[2]==13
        and button.chargeCooldown:GetCountdownFontString().font[2]==13,"flat button countdown escaped its height")
    assert(S.Set("actionbars","bar1RoundButtons",true) and button.height==48)
    assert(Button(1,1).roundLook.shape=="CIRCLE" and not Button(2,1).roundLook and c.buttonShape==1)
    assert(button.icon.points[1][4]==1 and button.cooldown.points[1][2]==button.icon and not button.icon.snapWrites and not button.icon.biasWrites,
        "the ring needs its inset, the mask and swipe follow the same art")
    assert(S.Set("actionbars","bar1RoundButtons",false) and button.height==32 and not Button(1,1).roundLook)
    assert(S.Set("actionbars","buttonShape",2) and button.height==48,"circle inherited the flat-button height")
    assert(S.Set("actionbars","buttonShape",1) and button.height==32,"square did not restore the configured height")
    combat=true
    assert(not S.Set("actionbars","bar1HeightPercent",100) and c.bar1HeightPercent==67 and button.height==32,
        "editing flat buttons was not refused during combat")
    c.bar1HeightPercent=100;M:Refresh()
    assert(button.height==32,"a deferred refresh changed protected geometry during combat")
    combat=false;Broadcast("PLAYER_REGEN_ENABLED");RunTimers()
    assert(S.Set("actionbars","bar1HeightPercent",100) and button.height==48
        and button.icon.coords[1]==button.icon.coords[3],"square action button crop did not recover")
    assert(S.SetMany("actionbars",before))
    -- PrepareIconTexture: nil-safe, optional .08 crop, and safe without pixel-snap methods.
    assert(Suite.PrepareIconTexture(nil) == nil, "PrepareIconTexture must accept nil")
    local bare = {}
    assert(Suite.PrepareIconTexture(bare) == bare, "PrepareIconTexture must no-op on bare stubs")
    local probe = {
        SetSnapToPixelGrid = function(self, v) self.snap = v end,
        SetTexelSnappingBias = function(self, v) self.bias = v end,
        SetTexCoord = function(self, ...) self.tc = { ... } end,
    }
    Suite.PrepareIconTexture(probe)
    assert(probe.snap == nil and probe.bias == nil and probe.tc == nil, "PrepareIconTexture without crop leaves UVs alone")
    Suite.PrepareIconTexture(probe, true)
    assert(probe.snap == nil and probe.bias == nil and probe.tc and probe.tc[1] == .08 and probe.tc[2] == .92 and probe.tc[3] == .08 and probe.tc[4] == .92,
        "PrepareIconTexture with crop applies .08 trim")
    -- Quality star anchor & ActionBarButtonSwipe flat-border inset metadata.
    local qBefore = { borderSize = c.borderSize, borderArt = c.borderArt, bar1RoundButtons = c.bar1RoundButtons, buttonShape = c.buttonShape }
    assert(S.SetMany("actionbars", { borderSize = 2, borderArt = 1, bar1RoundButtons = false, buttonShape = 1 }))
    local qRec = Button(1, 1)
    AB.SetQuality(qRec, { iconInventory = "Professions-ChatIcon-Quality-Tier3" })
    assert(qRec.quality and qRec.quality.points[1][2] == qRec.slotTexture,
        "flat-bordered quality star must anchor inside the border (slotTexture)")
    local qFill, qInset, qW, qH = S.ActionBarButtonSwipe(qRec.button)
    assert(qFill == nil and qInset == 2 and qW and qW > 4 and qH and qH > 4,
        "ActionBarButtonSwipe must report flat-border inset and button dimensions")
    -- Joining Masque returns early in StyleButton and must still re-anchor quality onto button.icon.
    qRec.masqued = true
    AB.StyleButton(qRec)
    assert(qRec.quality.points[1][2] == qRec.button.icon,
        "masqued button quality star must re-anchor back to button.icon")
    local _, masqueInset = S.ActionBarButtonSwipe(qRec.button)
    assert(masqueInset == nil, "masqued button must not report a flat-border inset")
    qRec.masqued = false
    AB.StyleButton(qRec)
    assert(qRec.quality.points[1][2] == qRec.slotTexture,
        "leaving Masque must restore flat-bordered quality star anchor")
    assert(S.Set("actionbars", "borderSize", 0))
    assert(qRec.quality.points[1][2] == qRec.button.icon,
        "borderless quality star must re-anchor to button.icon")
    local _, noInset = S.ActionBarButtonSwipe(qRec.button)
    assert(noInset == nil, "borderless button must not report a flat-border inset")
    AB.HideQuality(qRec)
    assert(S.SetMany("actionbars", qBefore))
end

-- Feedback modes are compiled by the real refresh owner, including an
-- unchanged alpha curve, a replaced config table and a module re-enable.
-- Shared placement keeps both the native and suite-painted branches covered.
do
    local beforeDesaturate,beforeAlpha=c.desaturateCooldown,c.cooldownAlpha
    local beforeVisibility=c.bar2Visibility
    assert(S.Set("actionbars","bar2Visibility",1));RunTimers()
    local beforeRemaining=actions[61].remaining
    local button=Button(2,1).button
    actions[61].remaining=5
    assert(S.SetMany("actionbars",{desaturateCooldown=false,cooldownAlpha=40}));RunTimers()
    assert(button.icon.desaturation==0 and button.alpha==.4,"alpha-only feedback did not apply")
    assert(S.Set("actionbars","desaturateCooldown",true));RunTimers()
    assert(button.icon.desaturation==1 and button.alpha==.4,"same-alpha desaturation enable stayed stale")
    assert(S.Set("actionbars","desaturateCooldown",false));RunTimers()
    assert(button.icon.desaturation==0 and button.alpha==.4,"same-alpha desaturation disable stayed stale")
    local replacement=Suite.CopyValue(c)
    replacement.desaturateCooldown=true
    Suite.DB.suite.modules.actionbars=replacement
    S.Apply("actionbars");RunTimers()
    assert(M.config==replacement and button.icon.desaturation==1 and button.alpha==.4,
        "replaced config did not compile feedback modes")
    assert(S.Set("actionbars","enabled",false) and S.Set("actionbars","enabled",true));RunTimers()
    assert(button.icon.desaturation==1 and button.alpha==.4,"reenable lost compiled feedback modes")
    Suite.DB.suite.modules.actionbars=c
    actions[61].remaining=beforeRemaining
    S.Apply("actionbars");RunTimers()
    assert(M.config==c,"feedback config fixture did not restore the original table")
    assert(S.SetMany("actionbars",{desaturateCooldown=beforeDesaturate,cooldownAlpha=beforeAlpha,
        bar2Visibility=beforeVisibility}));RunTimers()
end

-- Drive the real HUD publisher, including the native button path on both clients.
do
    local saved = { bar1Visibility = c.bar1Visibility, bar1Alpha = c.bar1Alpha, bar9Visibility = c.bar9Visibility }
    assert(S.SetMany("actionbars", { bar1Visibility = 1, bar1Alpha = 80, bar9Visibility = 1 }))
    RunTimers()
    local first, extra = Bar(1), Bar(9)
    local button, scope = Button(1,1).button, { actionBars = true }
    local function expect(factor)
        assert(math.abs(first.header.alpha - .8 * factor) < .001, "HUD alpha missing from main bar: " .. first.header.alpha)
    end
    Suite.HUDVisibility.Changed(scope, .60, true)
    expect(.60)
    assert(math.abs(extra.header.alpha - c.bar9Alpha * .006) < .001)
    Suite.HUDVisibility.Changed(scope, .25, true)
    expect(.25)
    Fire(button, "OnEnter", true)
    expect(1)
    first.header.mouseOver = true
    Fire(button, "OnLeave", true)
    first.header.mouseOver = false
    expect(.25)
    -- Idle while hovering, button-to-button travel and a direct exit.
    Suite.HUDVisibility.Changed(scope, 1, true)
    Fire(button, "OnEnter", true)
    Suite.HUDVisibility.Changed(scope, .60, true)
    expect(1)
    Fire(button, "OnLeave", true)
    Fire(Button(1,2).button, "OnEnter", true)
    expect(1)
    Fire(Button(1,2).button, "OnLeave", true)
    expect(.60)
    assert(not first.hover, "leaving the last button retained the HUD reveal")
    -- A spell flyout may stay open after the mouse leaves the action bar.
    local previous = SpellFlyout.parent
    SpellFlyout.parent, SpellFlyout.shown, SpellFlyout.mouseOver = button, true, true
    Fire(button, "OnEnter", true)
    Fire(button, "OnLeave", true)
    SpellFlyout.mouseOver = false
    assert(not first.hover, "open spell flyout left the always-visible action bar bright")
    expect(.60)
    SpellFlyout.parent, SpellFlyout.shown = previous, false
    -- A secure hide may arrive before the child gets its OnLeave.
    Fire(button, "OnEnter", true)
    first.header:SetAttribute("state-vis", "hide")
    first.header:SetAttribute("state-vis", "show")
    assert(not first.hover, "hidden bar kept hover after reappearing")
    expect(.60)
    combat = true
    Suite.HUDVisibility.Changed(scope, 1, true)
    expect(1)
    combat = false
    Suite.HUDVisibility.Changed(scope, .60, false)
    Fire(button, "OnEnter", true)
    expect(.60)
    Fire(button, "OnLeave", true)
    Suite.HUDVisibility.Changed({}, 1, false)
    expect(1)
    assert(S.SetMany("actionbars", saved))
    RunTimers()
end

-- Secure HoverHide for native bars 2-8: real header:Hide() in
-- OOC and combat, grid repair before reveal, single refresh, fast brush-through
-- settle and dynamic flyout/setting invalidations.
if nativeReuse then
    local saved = {
        bar2Visibility = c.bar2Visibility, bar2FadeAlpha = c.bar2FadeAlpha, bar2FadeDuration = c.bar2FadeDuration,
        bar2Buttons = c.bar2Buttons, bar2ClickThrough = c.bar2ClickThrough, mouseoverShowAll = c.mouseoverShowAll,
    }
    local savedSlot61, savedSlot66 = actions[61], actions[66]
    assert(S.SetMany("actionbars", {
        bar2Visibility = 4, bar2FadeAlpha = 0, bar2FadeDuration = 0, bar2Buttons = 5,
        bar2ClickThrough = false, mouseoverShowAll = false,
    }))
    RunTimers()
    local bar = Bar(2)
    local sensor, header, btn1 = bar.hoverSensor, bar.header, Button(2, 1).button
    assert(bar.hideHoverActive and sensor and sensor:IsShown() and not header:IsShown() and bar.paintDormant,
        "HoverHide did not hide idle mouseover native bar header")
    assert(sensor.mouseClick == false and sensor.motion == true, "HoverHide sensor mouse flags wrong")

    -- Silent Blizzard hide under hidden header is repaired via ChildUpdate("grid") before reveal,
    -- and reveal runs RefreshNativeBar exactly once.
    btn1.shown = false
    local refreshes, oldRefresh = 0, AB.RefreshNativeBar
    AB.RefreshNativeBar = function(target)
        if target == bar then refreshes = refreshes + 1 end
        return oldRefresh(target)
    end
    header.mouseOver, sensor.mouseOver = true, true
    Fire(sensor, "OnEnter", true)
    assert(header:IsShown() and btn1:IsShown() and header.autoHideDelay == 0.05 and not bar.paintDormant,
        "sensor reveal did not repair button grid, show header and arm AutoHide")
    assert(header.alpha == c.bar2Alpha / 100 and EffectiveAlpha(btn1.Count) == header.alpha,
        "HoverHide reveal left stale fade alpha on header or count")
    assert(refreshes == 1, "HoverHide reveal refreshed native bar " .. refreshes .. " times instead of 1")
    AB.RefreshNativeBar = oldRefresh

    -- Fast brush-through with sensor OnLeave immediately hides and cancels AutoHide.
    header.mouseOver, sensor.mouseOver = false, false
    Fire(sensor, "OnLeave", true)
    assert(not header:IsShown() and not header.autoHideDelay and bar.paintDormant,
        "sensor OnLeave did not hide header on brush-through")

    -- Brush-through without sensor OnLeave (button appeared with motion=false and mouse left
    -- before AutoHide's first tick): one-shot next-frame OOC settle closes it.
    header.mouseOver, sensor.mouseOver = true, true
    Fire(sensor, "OnEnter", true)
    assert(header:IsShown())
    header.mouseOver, sensor.mouseOver = false, false
    RunTimers()
    assert(not header:IsShown() and bar.paintDormant, "next-frame OOC settle did not close orphaned bar")

    -- Combat starting before next-frame OOC settle must not run protected Execute in combat.
    header.mouseOver, sensor.mouseOver = true, true
    Fire(sensor, "OnEnter", true)
    header.mouseOver, sensor.mouseOver = false, false
    combat = true; conditions.combat = true; Drivers()
    RunTimers()
    assert(header:IsShown(), "OOC settle ran during combat lockdown")
    Fire(sensor, "OnLeave", true)
    assert(not header:IsShown() and bar.paintDormant, "combat mouseover bar did not hide on leave")
    -- Combat reveal on hover stays functional.
    header.mouseOver, sensor.mouseOver = true, true
    Fire(sensor, "OnEnter", true)
    assert(header:IsShown() and btn1:IsVisible())
    header.mouseOver, sensor.mouseOver = false, false
    Fire(sensor, "OnLeave", true)
    assert(not header:IsShown())
    combat = false; conditions.combat = nil; Event("PLAYER_REGEN_ENABLED"); Drivers(); RunTimers()

    -- MOUSEOVER_OR_COMBAT: OOC hidden, combat cancels AutoHide and shows, HUD dimming stays respected until hovered.
    assert(S.Set("actionbars", "bar2Visibility", 5)); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown() and sensor:IsShown())
    header.mouseOver, sensor.mouseOver = true, true
    Fire(sensor, "OnEnter", true)
    assert(header.autoHideDelay == 0.05)
    header.mouseOver, sensor.mouseOver = false, false
    Fire(sensor, "OnLeave", true)
    Suite.HUDVisibility.Changed({ actionBars = true }, 0.6, true)
    combat = true; conditions.combat = true; Drivers()
    assert(header:IsShown() and not header.autoHideDelay and not sensor:IsShown(),
        "combat start did not cancel AutoHide and hide sensor in MOUSEOVER_OR_COMBAT")
    assert(math.abs(header.alpha - (c.bar2Alpha / 100) * 0.6) < 0.001,
        "combat-shown MOUSEOVER_OR_COMBAT bar bypassed HUDVisibility dimming: " .. tostring(header.alpha))
    Suite.HUDVisibility.Changed({}, 1, false)
    header.mouseOver, sensor.mouseOver = true, true
    combat = false; conditions.combat = nil; Event("PLAYER_REGEN_ENABLED"); Drivers()
    assert(header:IsShown() and header.autoHideDelay == 0.05 and sensor:IsShown(),
        "combat exit with mouse over bar did not keep bar open with AutoHide")
    header.mouseOver, sensor.mouseOver = false, false
    RunTimers()
    assert(not header:IsShown())

    -- Exiting HoverHide (0% -> 1%) repairs silently hidden native buttons and runs RefreshNativeBar once;
    -- 0% -> ClickThrough runs zero refreshes.
    assert(S.Set("actionbars", "bar2Visibility", 4)); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown())
    btn1.shown = false
    local exitRefreshes, prevRefresh = 0, AB.RefreshNativeBar
    AB.RefreshNativeBar = function(target)
        if target == bar then exitRefreshes = exitRefreshes + 1 end
        return prevRefresh(target)
    end
    assert(S.Set("actionbars", "bar2FadeAlpha", 1)); RunTimers()
    assert(not bar.hideHoverActive and header:IsShown() and btn1:IsShown() and exitRefreshes == 1,
        "exiting HoverHide to 1% fade did not repair hidden button or ran " .. exitRefreshes .. " native refreshes")
    assert(S.Set("actionbars", "bar2FadeAlpha", 0)); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown())
    exitRefreshes = 0
    assert(S.Set("actionbars", "bar2ClickThrough", true)); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown() and bar.paintDormant and exitRefreshes == 0,
        "changing ClickThrough while hidden ran " .. exitRefreshes .. " redundant refreshes")
    AB.RefreshNativeBar = prevRefresh
    assert(S.Set("actionbars", "bar2ClickThrough", false)); RunTimers()

    -- A paged bar still hides when the page contains ordinary buttons.
    local prevPaging, prevBar9 = c.bar2Paging, c.bar9Visibility
    assert(S.SetMany("actionbars", { bar2Paging = "[mod:shift] 2", bar9Visibility = 1 })); RunTimers()
    assert(not bar.customPage and bar.hideHoverActive and not header:IsShown())
    assert(S.Set("actionbars", "bar9Visibility", 6)); RunTimers()
    assert(bar.customPage and bar.hideHoverActive and not header:IsShown(),
        "custom paging woke an idle mouseover bar")
    assert(S.SetMany("actionbars", { bar2Paging = prevPaging, bar9Visibility = prevBar9 })); RunTimers()
    assert(not bar.customPage and bar.hideHoverActive and not header:IsShown())

    -- Normal spell/item macros stay eligible (id is spellID/itemID, not a macro index); Suite flyouts use a separate popup parent.
    actions[61] = { kind = "macro", id = 19750, sub = "spell", texture = 11 }
    Event("ACTIONBAR_SLOT_CHANGED", 61); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown(), "normal spell macro wrongly disqualified HoverHide")
    local oldGetMacroInfo = GetMacroInfo
    GetMacroInfo = function(idx)
        if idx == 3 then return "MyFlyout", 134400, AB.Flyouts.MARKER .. "1" end
        return oldGetMacroInfo(idx)
    end
    actions[61] = { kind = "macro", id = 3, sub = "macro", texture = 11 }
    Event("ACTIONBAR_SLOT_CHANGED", 61); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown(), "Suite flyout macro left a visible grid")
    GetMacroInfo = oldGetMacroInfo
    actions[61] = savedSlot61
    Event("ACTIONBAR_SLOT_CHANGED", 61); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown(), "clearing flyout macro did not re-enable HoverHide")

    -- Dynamic invalidations: item->flyout (GridChanged==false), O(1) neighbor skip, slot 0, button count, mouseoverShowAll, QuickKeybind.
    actions[61] = { kind = "item", id = 1234, texture = 11 }
    Event("ACTIONBAR_SLOT_CHANGED", 61); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown())
    actions[61] = { kind = "flyout", id = 99, texture = 11 }
    Event("ACTIONBAR_SLOT_CHANGED", 61); RunTimers()
    assert(not bar.hideHoverActive and header:IsShown() and header.alpha == 0 and sensor:IsShown(),
        "item-to-flyout slot change did not disqualify HoverHide")
    local previousOwner = SpellFlyout:GetParent()
    SpellFlyout:SetParent(btn1)
    SpellFlyout:Show()
    assert(header.alpha == 1 and not bar.paintDormant, "keyboard popup inherited an invisible anchor")
    SpellFlyout:Hide()
    SpellFlyout:SetParent(previousOwner)
    assert(header.alpha == 0 and bar.paintDormant, "closing keyboard popup left the bar visible")
    -- Unrelated neighbor slot while blocked by slot 61 must NOT re-scan the whole bar.
    local rescans, origEligible = 0, AB.IsHoverHideEligible
    AB.IsHoverHideEligible = function(...) rescans = rescans + 1; return origEligible(...) end
    Event("ACTIONBAR_SLOT_CHANGED", 62); RunTimers()
    AB.IsHoverHideEligible = origEligible
    assert(rescans == 0, "unrelated slot event rescanned blocked bar " .. rescans .. " times")
    actions[61] = savedSlot61
    Event("ACTIONBAR_SLOT_CHANGED", 0); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown(), "slot 0 change did not re-enable HoverHide")

    actions[66] = { kind = "flyout", id = 99, texture = 11 }
    assert(S.Set("actionbars", "bar2Buttons", 6)); RunTimers()
    assert(not bar.hideHoverActive and header:IsShown(), "exposing a flyout slot via Buttons did not disqualify HoverHide")
    actions[66] = savedSlot66
    assert(S.Set("actionbars", "bar2Buttons", 5)); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown())

    -- HoverHide V2: ClickThrough stays eligible because the hover sensor already
    -- disables clicks and keeps motion enabled.
    assert(S.Set("actionbars", "bar2ClickThrough", true)); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown() and sensor:IsShown(),
        "ClickThrough disqualified HoverHide V2")
    Hover(bar,true)
    assert(header:IsShown(), "ClickThrough HoverHide sensor did not reveal header")
    Hover(bar,false)
    assert(not header:IsShown(), "ClickThrough HoverHide sensor leave did not hide header")
    assert(S.Set("actionbars", "bar2ClickThrough", false)); RunTimers()

    assert(S.Set("actionbars", "mouseoverShowAll", true)); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown() and not Bar(1).header:IsShown(),
        "shared hover left a grid shown at rest")
    local oldAlpha=c.bar4FadeAlpha
    assert(S.Set("actionbars","bar4FadeAlpha",20));RunTimers()
    combat=true
    header.mouseOver,sensor.mouseOver=false,false
    Fire(sensor,"OnEnter",true)
    header.mouseOver,sensor.mouseOver=true,true
    assert(header:IsShown() and Bar(1).header:IsShown() and Bar(4).header.alpha==1,
        "shared hover did not wake the group in combat")
    Hover(Bar(1),true)
    header.mouseOver,sensor.mouseOver=false,false
    Fire(sensor,"OnLeave",true)
    assert(header:IsShown() and header.autoHidePeer==Bar(1).hoverSensor and Bar(4).header.alpha==1,
        "crossing to the next sensor closed shared bars or lost the active hover area")
    Hover(Bar(1),false)
    assert(not header:IsShown() and not Bar(1).header:IsShown() and Bar(4).header.alpha==.2,
        "shared hover left a residual grid")
    combat=false
    assert(S.Set("actionbars","bar4FadeAlpha",oldAlpha));RunTimers()
    assert(S.Set("actionbars", "mouseoverShowAll", false)); RunTimers()
    assert(bar.hideHoverActive and not header:IsShown())

    actions[61], actions[66] = savedSlot61, savedSlot66
    assert(S.SetMany("actionbars", saved)); RunTimers()
end

-- Bar 1 HoverHide at 0% FadeAlpha: real header:Hide() across pages, inactive
-- form/manual page flyout detection, disableFormPaging and custom bar1Paging.
if nativeReuse then
    local saved1 = {
        bar1Visibility = c.bar1Visibility, bar1FadeAlpha = c.bar1FadeAlpha, bar1FadeDuration = c.bar1FadeDuration,
        bar1Buttons = c.bar1Buttons, bar1Paging = c.bar1Paging, disableFormPaging = c.disableFormPaging,
        mouseoverShowAll = c.mouseoverShowAll,
    }
    local savedSlot1, savedSlot73 = actions[1], actions[73]
    assert(S.SetMany("actionbars", {
        bar1Visibility = 4, bar1FadeAlpha = 0, bar1FadeDuration = 0, bar1Buttons = 5,
        bar1Paging = "", disableFormPaging = false, mouseoverShowAll = false,
    }))
    RunTimers()
    local bar1 = Bar(1)
    local sensor1, header1, btn1 = bar1.hoverSensor, bar1.header, Button(1, 1).button
    assert(bar1.hideHoverActive and sensor1 and sensor1:IsShown() and not header1:IsShown() and bar1.paintDormant,
        "Bar 1 did not engage HoverHide at 0% fade")
    -- Paging to form page 7 while hidden updates button action attributes without revealing header.
    conditions["bonusbar:1"] = true; special.bonus=1; Drivers()
    assert(header1.attrs.actionpage == 7 and btn1.attrs.action == 73 and not header1:IsShown(),
        "Bar 1 paging while hidden did not update action attributes or wrongly revealed header")
    -- Hovering reveals bar 1 on page 7 cleanly.
    header1.mouseOver, sensor1.mouseOver = true, true
    Fire(sensor1, "OnEnter", true)
    assert(header1:IsShown() and btn1.attrs.action == 73 and not bar1.paintDormant)
    header1.mouseOver, sensor1.mouseOver = false, false
    Fire(sensor1, "OnLeave", true)
    assert(not header1:IsShown())
    conditions["bonusbar:1"] = nil; special.bonus=nil; Drivers()
    assert(header1.attrs.actionpage == 1 and btn1.attrs.action == 1 and not header1:IsShown())

    -- An inactive page must never keep the current page rendered. Only an
    -- active Blizzard popup needs a shown (zero-opacity) keyboard anchor.
    actions[73] = { kind = "flyout", id = 99, texture = 11 }
    Event("ACTIONBAR_SLOT_CHANGED", 73); RunTimers()
    assert(bar1.hideHoverActive and not header1:IsShown(), "inactive form flyout kept the current grid up")
    combat=true
    conditions["bonusbar:1"], special.bonus = true, 1
    Drivers()
    assert(header1.attrs.actionpage==7 and header1:IsShown() and header1.alpha==0 and bar1.paintDormant,
        "active form popup lost its keyboard anchor or exposed its grid")
    Hover(bar1,true)
    assert(header1.alpha==1 and not bar1.paintDormant)
    Hover(bar1,false)
    conditions["bonusbar:1"], special.bonus = nil, nil
    Drivers()
    assert(header1.attrs.actionpage==1 and not header1:IsShown() and bar1.paintDormant,
        "leaving a form popup page left the main bar rendered")
    combat=false
    assert(S.Set("actionbars", "disableFormPaging", true)); RunTimers()
    assert(S.Set("actionbars", "bar1Paging", "[mod:shift] 7")); RunTimers()
    assert(not header1:IsShown(), "a modifier page woke the main bar before its modifier")
    conditions["mod:shift"]=true; Drivers()
    assert(header1.attrs.actionpage==7 and header1:IsShown() and header1.alpha==0)
    conditions["mod:shift"]=nil; Drivers()
    assert(not header1:IsShown())
    assert(S.Set("actionbars", "bar1Paging", "")); RunTimers()
    assert(S.Set("actionbars", "disableFormPaging", false)); RunTimers()
    actions[73] = savedSlot73
    Event("ACTIONBAR_SLOT_CHANGED", 73); RunTimers()

    local savedBar2Vis, savedSlot61b = c.bar2Visibility, actions[61]
    assert(S.Set("actionbars", "bar2Visibility", 6)); RunTimers()
    actions[61] = { kind = "flyout", id = 99, texture = 11 }
    Event("ACTIONBAR_SLOT_CHANGED", 61); RunTimers()
    assert(not header1:IsShown(), "unselected manual page woke bar 1")
    conditions["bar:6"],barPage=true,6; Drivers()
    assert(header1.attrs.actionpage==6 and header1:IsShown() and header1.alpha==0)
    conditions["bar:6"],barPage=nil,1; Drivers()
    assert(not header1:IsShown())
    actions[61] = savedSlot61b
    Event("ACTIONBAR_SLOT_CHANGED", 61); RunTimers()
    assert(S.Set("actionbars", "bar2Visibility", savedBar2Vis)); RunTimers()

    actions[1], actions[73] = savedSlot1, savedSlot73
    assert(S.SetMany("actionbars", saved1)); RunTimers()
end

if nativeReuse then
    do
        local before={bar2Size=c.bar2Size,bar2HeightPercent=c.bar2HeightPercent}
        assert(S.SetMany("actionbars",{bar2Size=48,bar2HeightPercent=67}))
        local button=Button(2,1).button
        assert(button.width==48 and button.height==32 and button.icon.coords[1]<button.icon.coords[3],
            "adopted native buttons lost the flat geometry or crop")
        assert(S.SetMany("actionbars",before))
    end
    assert(not Bar(9).native and not Bar(10).native,"extra bars lost their suite buttons")
    for index=1,8 do
        local bar=Bar(index)
        assert(bar.native,"bar did not choose native buttons: "..index)
        assert(_G[AB.NATIVE_BARS[index]].numButtonsShowable==(index==4 and 10 or 12),
            "the suite wrote Blizzard's icon count (a tainted value its secure pass reads)")
        for i=1,12 do
            local rec=Button(index,i)
            local button=_G[AB.NATIVE_BUTTONS[index]..i]
            assert(rec.button==button and rec.native and button.parent==bar.header and button.securelyReparented,
                "native button not adopted securely: "..index..":"..i)
            assert(_G[AB.NATIVE_BARS[index]].actionButtons[i]==button and button:GetID()==i
                and bar.header.attrs.actionpage==math.floor((AB.FIRST_SLOT[index]-1)/12)+1,
                "native command lookup or fixed page diverged")
            -- An insecure write to a field Blizzard's secure code reads would
            -- taint UpdateAction, proc alerts and tooltips.
            assert(button.bar==_G[AB.NATIVE_BARS[index]],"a reused button lost Blizzard's bar field")
            assert(button.attrs.action==AB.FIRST_SLOT[index]+i-1 and button.attrs.index==i,
                "native button lost its action slot")
            assert(button:CalculateAction()==rec.slot,"native binding and slot attributes diverged")
            assert(not button.strippedEvents,"native painter lost its events")
            assert(math.floor((button.attrs.showgrid or 0)/8)%2==1,
                "native showgrid guard missing")
            -- Blizzard's flyout code takes the direction from the attribute
            -- and never asks the hidden bar.
            assert(button.attrs.flyoutDirection~=nil,"a reused button has no flyoutDirection attribute")
        end
    end
    assert(Button(4,11).button.attrs.statehidden and not Button(4,11).button.shown,
        "suite count must cap native bar 4: "..tostring(c.bar4Buttons).."/"..tostring(Bar(4).count).."/"..tostring(Button(4,11).button.attrs.statehidden).."/"..tostring(Button(4,11).button.shown))
    c.bar2ShowEmpty=false;M:Refresh()
    assert(Button(2,2).button.attrs.statehidden and not Button(2,2).button.shown,
        "suite must hide empty native slots")
    c.bar4Buttons=12;M:Refresh()
    assert(Button(4,11).button.shown and not Button(4,11).button.attrs.statehidden,
        "suite must reveal buttons beyond the imported Blizzard count")
    c.bar4Visibility=2;M:Refresh()
    assert(not Bar(4).header:IsShown())
    MultiBarRight:UpdateShownButtons();RunTimers()
    conditions.combat=true;combat=true;Drivers()
    assert(Button(4,11).button:IsVisible() and Button(4,12).button:IsVisible(),
        "native plan under hidden header removed suite buttons")
    conditions.combat=nil;Drivers();combat=false
    c.bar4Visibility=1;M:Refresh()
    -- Blizzard's hidden bar still runs its own plan (spellbook grids, Edit
    -- Mode icon counts); KEEP immediately preserves the suite's chosen count.
    MultiBarRight:UpdateShownButtons()
    assert(Button(4,11).button.shown and Button(4,12).button.shown,
        "Blizzard's icon count capped suite buttons out of combat")
    -- In combat Blizzard's plan still runs (UpdateAction calls
    -- self.bar:UpdateShownButtons); the restricted OnHide wrap answers at
    -- once, and a button the suite hid stays hidden.
    combat=true
    MultiBarRight:UpdateShownButtons()
    assert(Button(4,11).button.shown and Button(4,12).button.shown,"Blizzard's icon count capped suite buttons in combat")
    MultiBarBottomLeft:UpdateShownButtons()
    assert(not Button(2,2).button.shown and Button(2,2).button.attrs.statehidden,"Blizzard's plan showed a slot the suite hid")
    combat=false
    Event("PLAYER_REGEN_ENABLED");RunTimers()
    assert(Button(4,11).button.shown,"the suite's plan did not hold after combat")
    -- Unchanged native plans need no protected suite work, including a burst
    -- in combat. Real slot changes still request the affected bar's grid.
    local execute,grids=SecureHandlerExecute,{}
    local function GridRuns()
        local total=0
        for _,count in pairs(grids) do total=total+count end
        return total
    end
    SecureHandlerExecute=function(frame,body)
        if body==AB.SNIPPET.GRID then grids[frame]=(grids[frame] or 0)+1 end
        return execute(frame,body)
    end
    for _=1,12 do MultiBarRight:UpdateShownButtons();MultiBarBottomLeft:UpdateShownButtons() end
    assert(GridRuns()==0 and Button(4,11).button.shown and Button(4,12).button.shown,
        "Blizzard's plan ran the suite's plan synchronously or capped suite buttons before the flush")
    RunTimers()
    assert(GridRuns()==0, "unchanged native plan burst repeated protected grid work")
    grids={}
    combat=true
    for _=1,12 do MultiBarRight:UpdateShownButtons() end
    RunTimers()
    assert(GridRuns()==0 and Button(4,11).button.shown,"the suite's plan ran in combat")
    combat=false
    Event("PLAYER_REGEN_ENABLED");RunTimers()
    assert(GridRuns()==0,"native plan hooks parked redundant grid work for combat end")
    c.bar4Visibility=2;M:Refresh()
    grids={}
    for _=1,12 do MultiBarRight:UpdateShownButtons() end
    RunTimers()
    assert(GridRuns()==1, "hidden header repair was lost or not coalesced")
    c.bar4Visibility=1;M:Refresh()
    grids={}
    actions[62]={kind="spell",id=62,texture=62}
    Event("ACTIONBAR_SLOT_CHANGED",62);RunTimers()
    assert(GridRuns()==1 and Button(2,2).button.shown and not Button(2,2).button.attrs.statehidden,
        "real native slot fill failed to rebuild its grid")
    actions[62]=nil
    Event("ACTIONBAR_SLOT_CHANGED",62);RunTimers()
    assert(GridRuns()==2 and not Button(2,2).button.shown and Button(2,2).button.attrs.statehidden,
        "real native slot removal failed to rebuild its grid")
    SecureHandlerExecute=execute
    c.bar4Buttons=10;M:Refresh()
    c.bar2ShowEmpty=true;M:Refresh()
    assert(Button(2,2).button.shown and not Button(2,2).button.attrs.statehidden,
        "suite show-empty option was lost")
    c.bar2ShowEmpty=false;M:Refresh()
    -- GSE runs a sequence from an empty slot: type "click" on Blizzard's button. Nothing that sorts out empty slots
    -- hides it, not even in combat; its neighbour stays hidden, and so does the button once GSE gives it back.
    do
        local prevVis=c.bar2Visibility
        c.bar2Visibility=1;M:Refresh()
        local used,free=Button(2,2).button,Button(2,3).button
        local function Check(shown,after)
            assert(used.shown==shown and (not used.attrs.statehidden)==shown and not free.shown and free.attrs.statehidden,
                "a button with another addon's click "..(shown and "was hidden" or "stayed").." after "..after)
        end
        used:SetAttribute("type","click");used:Show();used:SetAttribute("statehidden",nil)
        local function HideEmpty() c.bar2ShowEmpty=true;M:Refresh();c.bar2ShowEmpty=false;M:Refresh() end
        HideEmpty();Check(true,"hiding empty slots")
        cursor="spell";AB.ApplyDrag()
        assert(free.shown,"a drag showed no empty slot")
        cursor=nil;AB.ApplyDrag();Check(true,"a drag")
        AB.Reveal(8,true);AB.Reveal(8,false);Check(true,"Edit Mode")
        combat,MultiBarBottomLeft.numButtonsShowable=true,1
        MultiBarBottomLeft:UpdateShownButtons();Check(true,"a Blizzard hide in combat")
        combat,MultiBarBottomLeft.numButtonsShowable=false,12
        RunTimers()
        used:SetAttribute("type","action");HideEmpty();Check(false,"GSE gave it back")
        c.bar2Visibility=prevVis;M:Refresh()
    end
    c.bar2Visibility=6;M:Refresh()
    assert(not Bar(2).header:IsShown(),"suite visibility did not hide the native bar")
    c.bar2Visibility=1;M:Refresh()
    assert(Bar(2).header:IsShown(),"suite visibility did not reveal the native bar")
    c.bar2Visibility=2;M:Refresh()
    assert(not Bar(2).header:IsShown(),"combat-only native bar was shown out of combat")
    conditions.combat=true;combat=true;Drivers()
    assert(Bar(2).header:IsShown() and Button(2,1).button:IsVisible(),
        "suite driver did not reveal native buttons in combat")
    conditions.combat=nil;Drivers();combat=false
    assert(not Bar(2).header:IsShown(),"suite driver did not hide native buttons after combat")
    c.bar2Visibility=1;M:Refresh()
    ranges[61]=false
    Event("ACTION_RANGE_CHECK_UPDATE",61,false,true)
    assert(Button(2,1).button.icon.vertex[1]==AB.style.rr,"native range color missing")
    local usableBefore=calls.usable
    Button(2,1).button:UpdateUsable()
    assert(calls.usable==usableBefore+1 and Button(2,1).button.icon.vertex[1]==AB.style.rr,
        "native usable hook either duplicated the API call or lost the range tint")
    ranges[61]=true
    Event("ACTION_RANGE_CHECK_UPDATE",61,true,true)
    assert(Button(2,1).button.icon.vertex[1]==1,"native range reset did not restore usability")
    c.bar2Visibility=2;M:Refresh()
    ranges[61]=false
    conditions.combat=true;combat=true;Drivers()
    assert(Button(2,1).button.icon.vertex[1]==AB.style.rr,
        "native range color was not reacquired when the bar appeared in combat")
    conditions.combat=nil;Drivers();combat=false
    c.bar2Visibility=1;c.rangeColoring=false;M:Refresh()
    assert(Button(2,1).button.icon.vertex[1]==1,
        "disabling suite range color left a native button tinted")
    c.rangeColoring=true;M:Refresh()
    c.castHighlight=false;M:Refresh()
    actions[61].current=true
    Button(2,1).button:UpdateState()
    assert(not Button(2,1).button.checked,"suite cast-highlight setting was ignored")
    c.castHighlight=true;M:Refresh()
    Button(2,1).button:UpdateState()
    assert(Button(2,1).button.checked,"native cast-highlight state was not restored")
    c.procGlow=2;overlayed[61]=true;M:Refresh()
    assert(Button(2,1).glow and Button(2,1).glowEdges and Button(2,1).button.SpellActivationAlert.alpha==0,
        "pixel proc glow must replace Blizzard's glow")
    do
        local rec, action, hide=Button(2,1),actions[61],c.hideEmptyCharges
        assert(S.Set("actionbars","hideEmptyCharges",true))
        actions[61]={kind="spell",id=997,texture=61,charges={maxCharges=2,currentCharges=0}}
        Event("ACTIONBAR_SLOT_CHANGED",61);RunTimers()
        assert(not rec.glow and rec.button.Count.alpha==0,"native replacement kept the old proc or missed an empty charge count")
        actions[61]={kind="spell",id=998,texture=61}
        Event("ACTIONBAR_SLOT_CHANGED",61);RunTimers()
        assert(rec.button.Count.alpha==1,"native replacement kept the previous hidden charge count")
        actions[61]=action
        Event("ACTIONBAR_SLOT_CHANGED",61);RunTimers()
        assert(rec.glow,"native replacement missed an already active proc")
        assert(S.Set("actionbars","hideEmptyCharges",hide))
    end
    c.procGlow=3;M:Refresh()
    assert(not Button(2,1).glow and Button(2,1).button.SpellActivationAlert.alpha==0,
        "none proc glow must hide native alert")
    c.procGlow=1;M:Refresh()
    assert(Button(2,1).button.SpellActivationAlert.alpha==1,
        "Blizzard proc glow must be restored")
    -- Blizzard creates a reused button's alert on its first proc, after the
    -- style pass: the Pixel border and None glows keep it invisible.
    local late=Button(2,3).button
    for mode=2,3 do
        c.procGlow=mode;M:Refresh()
        late.SpellActivationAlert=nil
        ActionButtonSpellAlertManager:ShowAlert(late)
        assert(late.SpellActivationAlert and late.SpellActivationAlert.alpha==0,
            "Blizzard's spell alert showed on a reused button with glow mode "..mode)
    end
    c.procGlow=1;M:Refresh()
    late.SpellActivationAlert=nil
    ActionButtonSpellAlertManager:ShowAlert(late)
    assert(late.SpellActivationAlert.alpha==1,"the Blizzard glow mode hid Blizzard's spell alert")
    -- The assisted-combat rotation action's alert sits on the rotation frame
    -- and follows the same rule, whether it already shows or appears later.
    local rotation=Button(2,4).button
    assistedAction[rotation]=true
    ActionButtonSpellAlertManager:ShowAlert(rotation)
    local rotationAlert=rotation.AssistedCombatRotationFrame.SpellActivationAlert
    assert(rotationAlert.alpha==1,"the Blizzard glow mode hid the rotation frame's spell alert")
    c.procGlow=2;M:Refresh()
    assert(rotationAlert.alpha==0,"the Pixel border glow left the rotation frame's spell alert showing")
    for mode=2,3 do
        c.procGlow=mode;M:Refresh()
        rotation.AssistedCombatRotationFrame.SpellActivationAlert=nil
        ActionButtonSpellAlertManager:ShowAlert(rotation)
        assert(rotation.AssistedCombatRotationFrame.SpellActivationAlert.alpha==0,
            "the rotation frame's spell alert showed with glow mode "..mode)
    end
    c.procGlow=1;M:Refresh()
    assert(rotation.AssistedCombatRotationFrame.SpellActivationAlert.alpha==1,
        "the Blizzard glow mode did not restore the rotation frame's spell alert")
    -- 12.2's alert template denies addon code while auras are secret. The
    -- opacity follows once access returns: without another proc, in the mode
    -- of that moment, and Blizzard's own again when the module stopped.
    do
        local denied
        local function Watchers()
            local list={}
            for _,frame in ipairs(allFrames) do
                if frame.events.ADDON_RESTRICTION_STATE_CHANGED then list[#list+1]=frame end
            end
            return list
        end
        local idle=#Watchers()
        local function Proc(button,host)
            denied=true
            local alert=NewFrame("Frame",nil,host)
            function alert:CanBeAccessedInContext() return not denied end
            function alert:SetAlpha(alpha)
                assert(not denied,"wrote a restricted Blizzard proc alert")
                Frame.SetAlpha(self,alpha)
            end
            host.SpellActivationAlert=alert
            ActionButtonSpellAlertManager:ShowAlert(button)
            assert(alert.shown and alert.alpha==1)
            return alert
        end
        local function Release()
            denied=false
            for _,frame in ipairs(Watchers()) do Fire(frame,"OnEvent","ADDON_RESTRICTION_STATE_CHANGED") end
            assert(#Watchers()==idle,"the alert watcher kept its events without waiting work")
        end
        for mode=2,3 do
            c.procGlow=mode;M:Refresh()
            local alert,rotationAlert=Proc(late,late),Proc(rotation,rotation.AssistedCombatRotationFrame)
            Release()
            assert(alert.alpha==0,"a proc alert created while auras were secret stayed visible with glow mode "..mode)
            assert(rotationAlert.alpha==0,"the rotation frame's restricted proc alert stayed visible with glow mode "..mode)
        end
        local alert=Proc(late,late)
        c.procGlow=1;M:Refresh();Release()
        assert(alert.alpha==1,"a waiting opacity overrode the later switch to the Blizzard glow")
        denied=true
        c.procGlow=2;M:Refresh();Release()
        assert(alert.alpha==0,"a glow mode chosen while auras were secret did not reach the alert")
        denied=true
        c.procGlow=1;M:Refresh();M.active=false;Release();M.active=true
        assert(alert.alpha==1,"a stopped module left Blizzard's proc alert invisible")
        Proc(late,late)
        assert(#Watchers()==idle,"the Blizzard glow queued work for Blizzard's proc alert")
        denied=false
    end
    assistedAction[rotation]=nil
    -- Post-hooks inside Blizzard's call chains run isolated: an error is
    -- reported and never reaches the alert manager's caller.
    c.procGlow=2;M:Refresh()
    local alert,errors=late.SpellActivationAlert,#dispatch.errors
    alert.SetAlpha=function() alert.SetAlpha=nil;error("alert hook failed") end
    dispatch.expect=true
    ActionButtonSpellAlertManager:ShowAlert(late)
    dispatch.expect=false
    assert(#dispatch.errors==errors+1 and dispatch.errors[errors+1]:find("alert hook failed",1,true),
        "a raising alert hook reached Blizzard's alert manager")
    c.procGlow=1;M:Refresh()
    -- Blizzard highlights its own (reused) buttons. Under a Suite style its
    -- highlight frame stays invisible, also one Blizzard creates after the
    -- style pass, and the ring follows Blizzard's decision.
    if Suite.Client.isForever then
        assert(not Button(2,1).assist, "Forever created a Retail recommendation overlay")
    else
        local nativeRec=Button(2,1)
        assert(c.assistStyle==2,"the recommendation default does not cover every bar")
        Recommend(61)
        AssistedCombatManager:OnActionButtonActionChanged(nativeRec.button,61)
        local frame=nativeRec.button.AssistedCombatHighlightFrame
        assert(frame and frame.shown and frame.alpha==0 and nativeRec.assist and nativeRec.assist.shown,
            "a Blizzard highlight frame created between recommendations showed instead of the ring")
        Recommend(nil)
        assert(not nativeRec.assist.shown,"the ring outlived Blizzard's recommendation")
        -- The button is a candidate already: Blizzard updates it before it reports the first spell after none.
        Recommend(61)
        assert(frame.shown and frame.alpha==0 and nativeRec.assist.shown,
            "the first recommendation after none showed neither highlight")
        Recommend(nil)
        assert(not nativeRec.assist.shown,"the ring outlived a repeated recommendation")
        assert(S.Set("actionbars","assistStyle",1) and frame.alpha==1,"the Blizzard style did not restore Blizzard's highlight")
        Recommend(61)
        assert(frame.shown and frame.alpha==1 and not nativeRec.assist.shown,"the Blizzard style drew the Suite ring")
        Recommend(nil)
        AssistedCombatManager.candidates[nativeRec.button]=nil
        assert(S.Set("actionbars","assistStyle",2))
    end
    c.hideEmptyCharges=true;actions[61].charges={maxCharges=2,currentCharges=0};M:Refresh()
    assert(Button(2,1).button.Count.alpha==0,"native empty-charge count did not hide")
    local chargeCalls=calls.charges
    actions[61].charges.currentCharges=1;Event("SPELL_UPDATE_CHARGES");RunTimers()
    assert(Button(2,1).button.Count.alpha==1,"native charge count did not return: "..tostring(Button(2,1).button.Count.alpha).."/"..tostring(Button(2,1).button:IsVisible()).."/"..tostring(c.hideEmptyCharges).."/"..tostring(calls.charges-chargeCalls))
    c.cooldownNumbers=false;M:Refresh()
    ActionButton_UpdateCooldownNumberHidden(Button(2,1).button)
    assert(Button(2,1).button.cooldown.hideNumbers,
        "Blizzard CVAR update overrode suite cooldown-number setting")
    c.cooldownNumbers=true;M:Refresh()
    actions[61].cooldown={isActive=true,duration=8}
    actions[61].remaining=8
    c.desaturateCooldown=true;c.cooldownAlpha=50;M:Refresh()
    local cooldownCalls=calls.cooldown
    AB.RefreshNative()
    assert(calls.cooldown==cooldownCalls,"native cooldown feedback allocated cooldown info tables")
    assert(Button(2,1).button.icon.desaturation==1 and Button(2,1).button.alpha==.5,
        "native duration feedback lost suite cooldown effects")
    actions[61].remaining=0;AB.RefreshNative()
    assert(Button(2,1).button.icon.desaturation==0 and Button(2,1).button.alpha==1,
        "native duration feedback did not clear when ready")
    assert(Button(1,1).button.name=="ActionButton1" and Button(9,1).button.name=="MSUFSuiteBar9Button1")
    assert(not AB.ClickRouted(Button(3,1)),"adopted flyout still routed to a second button")
    assert(overrides["CTRL-BUTTON4"]=="MSUFSuiteBar9Button1" and not overrides.F,
        "native commands and extra-bar routing diverged")
    RunTimers()
    local painted=calls.texture
    AB.MarkBar(Bar(2));RunTimers()
    assert(calls.texture==painted,"suite repainted a native button")
    now=now+.2;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(calls.texture==painted,"native cooldown event repainted textures through suite")
    -- A custom paged reused bar follows its page: the range check, the tint and the spell glow move with the slot.
    do
        local rec=Button(2,1)
        local saves={bar2Visibility=c.bar2Visibility,bar9Visibility=c.bar9Visibility,bar2Paging=c.bar2Paging,procGlow=c.procGlow}
        local action,near,far=actions[13],ranges[13],ranges[61]
        actions[13],ranges[13],ranges[61]={kind="spell",id=902,texture=1},true,false
        -- Bar 9 owns page 2 while it is in use.
        assert(S.SetMany("actionbars",{bar2Visibility=1,bar9Visibility=6,bar2Paging="[mod:shift] 2",procGlow=2}))
        AB.MarkAll();RunTimers()
        assert(rec.slot==61 and rec.rangeSlot==61 and rec.outOfRange,"paged native fixture did not start out of range")
        local refresh,refreshed=AB.RefreshNativeBar,{}
        AB.RefreshNativeBar=function(bar) refreshed[bar.index]=(refreshed[bar.index] or 0)+1 return refresh(bar) end
        overlayed[902]=true
        conditions["mod:shift"]=true;Drivers();RunTimers()
        assert(rec.slot==13 and rec.rangeSlot==13 and not rec.outOfRange and rec.button.icon.vertex[1]==1,
            "a page flip left the old page's range tint on a native button")
        assert(rec.glow,"a page flip did not read the new action's spell glow")
        overlayed[902]=nil
        Event("ACTION_RANGE_CHECK_UPDATE",13,false,true)
        assert(rec.outOfRange and rec.button.icon.vertex[1]==AB.style.rr,"a paged native button ignored its new slot's range")
        assert(refreshed[2]==1 and not refreshed[3],"a page flip refreshed more than its own bar once")
        refreshed[2]=nil;AB.MarkAll();RunTimers()
        assert(not refreshed[2] and not refreshed[3],"a full pass refreshed the reused bars twice")
        ranges[61]=true
        assert(S.Set("actionbars","bar2Paging",""));AB.MarkAll();RunTimers()
        assert(rec.slot==61 and rec.rangeSlot==61 and not rec.outOfRange and rec.button.icon.vertex[1]==1,
            "clearing the page text kept the paged slot's range")
        assert(refreshed[2],"a full pass in the same frame absorbed the page change")
        AB.RefreshNativeBar=refresh
        actions[13],ranges[13],ranges[61],conditions["mod:shift"]=action,near,far,nil
        Drivers();assert(S.SetMany("actionbars",saves));AB.MarkAll();RunTimers()
    end
    do
        local rec=Button(1,1)
        local saves={}
        for _,key in ipairs({"bar1Visibility","bar3Visibility","bar4Visibility","bar5Visibility","pageFriendly",
                "pageShift","disableFormPaging","disableMoonkinPaging"}) do
            saves[key]=c[key]
        end
        assert(S.SetMany("actionbars",{bar1Visibility=1,bar3Visibility=6,bar4Visibility=6,bar5Visibility=6,
            pageFriendly=3,pageShift=4,
            disableFormPaging=false,disableMoonkinPaging=false}))
        local function Page(page)
            Drivers()
            local slot=(page-1)*12+1
            assert(rec.slot==slot and rec.button.attrs.action==slot and rec.button.action==slot,
                ("page %d disagrees across slot map, secure attribute and native painter (%s/%s/%s)"):format(
                    page,tostring(rec.slot),tostring(rec.button.attrs.action),tostring(rec.button.action)))
            if rec.bar.header:IsShown() then
                ActionButtonDown(1)
                assert(native.slot==slot and not overrides["1"],"native main key fired a slot different from the displayed page")
                ActionButtonUp(1)
            end
            RunTimers()
        end
        combat=true
        conditions.help=true;Page(3)
        conditions["mod:shift"]=true;Page(4)
        conditions.vehicleui=true;special.vehicle=true;Page(12)
        assert(not rec.bar.header:IsShown(),"vehicle state did not yield to Blizzard's vehicle controls")
        conditions.vehicleui,special.vehicle,conditions.help,conditions["mod:shift"]=nil,nil,nil,nil
        conditions.overridebar=true;special.override=true;Page(18)
        conditions.overridebar,special.override=nil,nil
        conditions["bonusbar:1"]=true;Page(7)
        conditions["bonusbar:1"]=nil
        conditions["bonusbar:4"]=true;Page(10)
        conditions["bonusbar:4"]=nil;Page(1)
        combat=false
        assert(S.SetMany("actionbars",saves));RunTimers()
    end
    do
        local rec, target=Button(1,1),Button(2,2)
        local bar=target.bar
        local saved={bar1Visibility=c.bar1Visibility,bar2Visibility=c.bar2Visibility,bar2ShowEmpty=c.bar2ShowEmpty}
        assert(actions[rec.slot] and not actions[target.slot],"native drag fixture requires a filled source and an empty target")
        assert(S.SetMany("actionbars",{bar1Visibility=1,bar2Visibility=1,bar2ShowEmpty=false}));RunTimers()
        combat=true
        local before=#pickups
        Fire(rec.button,"OnDragStart","LeftButton")
        assert(#pickups==before and not target.button:IsVisible(),"locked native drag revealed slots")
        modified.PICKUPACTION=true
        Fire(rec.button,"OnDragStart","LeftButton")
        assert(#pickups==before+1 and pickups[#pickups]==rec.slot and target.button:IsVisible(),
            "native drag failed to reveal Suite slots or duplicated the pickup")
        cursor="spell"
        Fire(target.button,"OnReceiveDrag","LeftButton")
        assert(#pickups==before+2 and pickups[#pickups]==target.slot and (bar.header.attrs.gridmask or 0)<4,
            "native drop failed to clear Suite reveal or duplicated the drop")
        cursor,modified.PICKUPACTION,combat=nil,nil,false
        assert(S.SetMany("actionbars",saved));RunTimers()
    end
    -- Exercise the actual secure-header attribute route, not UpdateAlpha
    -- called directly: hidden native state must catch up on driver reveal.
    do
        local rec, bar = Button(2,1), Bar(2)
        local current, highlight, art = actions[61].current, c.castHighlight, c.borderArt
        -- Only a Suite overlay (here Blizzard's frame art) shows the checked state itself; a flat
        -- button leaves it to Blizzard (suite_actionbars_inactivity_contract checks that side).
        c.castHighlight=true;assert(S.Set("actionbars","borderArt",2));RunTimers()
        assert(rec.decorFancy,"Blizzard's frame art gave the reused button no Suite overlay")
        bar.header:SetAttribute("state-vis","hide")
        assert(bar.paintDormant,"native driver hide failed to park post-hooks")
        actions[61].current=true;rec.button:UpdateState()
        assert(rec.nativeStateDirty,"hidden native update failed to retain dirty state")
        bar.header:SetAttribute("state-vis","show")
        assert(not bar.paintDormant and rec.decorChecked==true and not rec.nativeStateDirty,
            "secure driver reveal failed current checked-state catch-up")
        actions[61].current=current;c.castHighlight=highlight
        assert(S.Set("actionbars","borderArt",art));RunTimers()
    end
    TestQuickKeybind()
    TestQuickKeybindExit()
    TestDragLayout()
    TestGridCap()
    for index=1,8 do assert(S.Set("actionbars","bar"..index.."Visibility",6)) end
    assert(AB.nativeFeedbackVisible==false,"hidden native bars kept the shared observer awake")
    assert(S.Set("actionbars","bar2Visibility",4))
    do
        local bar=Bar(2)
        assert(bar.paintDormant and not bar.header:IsShown() and not AB.nativeFeedbackVisible,
            "resting mouseover kept the native feedback observer active")
        bar.header.mouseOver,bar.hoverSensor.mouseOver=true,true
        Fire(bar.hoverSensor,"OnEnter",true)
        assert(AB.nativeFeedbackVisible and not bar.paintDormant)
        bar.header.mouseOver,bar.hoverSensor.mouseOver=false,false
        Fire(bar.hoverSensor,"OnLeave",true)
        assert(not AB.nativeFeedbackVisible and bar.paintDormant,"last leave kept shared cooldown work active")
    end
    assert(S.Set("actionbars","bar2Visibility",6))
    assert(S.Set("actionbars","bar6Visibility",2))
    cursor="spell";AB.ApplyDrag()
    assert(Bar(6).header.shown and not Bar(6).paintDormant and AB.nativeFeedbackVisible,
        "drag reveal left native bars or the global feedback gate dormant")
    cursor=nil;AB.ApplyDrag()
    assert(not Bar(6).header.shown and Bar(6).paintDormant and AB.nativeFeedbackVisible==false,
        "ending drag left hidden native bars awake")
    TestSlotChangeDedupe()
    TestRevealCache()
    do
        local main=Button(1,1).button
        assert(S.SetMany("actionbars",{pageFriendly=3,bar1Visibility=1}))
        conditions.help=true;Drivers();RunTimers()
        assert(main.attrs.actionpage==3 and main:CalculateAction()==25,"native test did not select its custom page")
        assert(S.Set("actionbars","enabled",false))
        MainBar.attrs.actionpage=5
        assert(main.attrs.actionpage==nil and main:CalculateAction()==49,"disabled Suite left native keys on its custom page")
        assert(S.Set("actionbars","enabled",true))
        RunTimers()
        assert(main.attrs.actionpage==3 and main:CalculateAction()==25,"re-enabled Suite failed to restore the current custom page")
    end
    print("Action bars native reuse: bars 1-8 adopted, native page and bindings agree, suite painter skipped")
    return
end

-- Disposal: Blizzard bars neutralised, never destroyed or Hide()n.
local hidden=AB.hidden
assert(hidden and hidden.explicit and not hidden.shown,"hidden parent must be protected and hidden")
for _,name in ipairs(multibars) do
    local bar=_G[name]
    assert(bar.parent==hidden and bar.securelyReparented,name.." must move securely under the hidden parent")
    assert(not bar.hideCalls and bar.strippedEvents and not next(bar.events),name.." must keep its shown state and lose its events")
end
for _,name in ipairs({"StanceBar","PetActionBar"}) do
    local bar=_G[name]
    assert(bar.parent==hidden and not bar.hideCalls and bar.events.PET_BAR_UPDATE,name.." keeps its events so Blizzard paints adopted buttons")
end
assert(MainBar.parent==UIParent and MainBar.alpha==0 and MainBar.mouse==false and not MainBar.hideCalls,"main bar stays in its chain")
assert(MainBar.events.ACTIONBAR_PAGE_CHANGED,"main bar keeps its events for vehicle transitions")
assert(MainBar.ActionBarPageNumber.UpButton.mouse==false and MainBar.Selection.mouse==false)
assert(leave.parent==UIParent,"vehicle leave button leaves the invisible main bar")
for _,prefix in ipairs({"ActionButton","MultiBarBottomLeftButton","MultiBar7Button"}) do
    local twin=_G[prefix.."5"]
    assert(twin.attrs.statehidden==true and not twin.shown and twin.strippedEvents,"twin "..prefix.." hidden quietly")
    assert(twin.parent~=hidden and not twin.reparented,"twins stay under their bars for native commands")
end
MainBar.alpha=1;MainBar:Hide();MainBar:Show()
assert(MainBar.alpha==0,"OnShow post-hook re-applies alpha")

-- Import: positions and grids only; every Suite bar keeps mouseover defaults.
for index=1,12 do
    assert(c["bar"..index.."Visibility"]==4,"import replaced mouseover default: "..index)
end
for index=1,10 do
    local header=Bar(index).header
    assert(header.mouse and header.motion and Bar(index).hoverSensor:IsShown() and (not header:IsShown() or header.alpha==0),
        "faded grid or missing hover target: "..index)
end
assert(c.bar1Point==5 and c.bar1X==0 and c.bar1Y==-344,"bar 1 imported as a centre offset")
assert(c.bar4Vertical and c.bar4Buttons==10 and c.bar4Rows==5,"vertical Blizzard bars count columns")

-- Owned frames: 10 bars x 12 secure buttons with wraps and explicit slots.
for index=1,10 do
    local bar=Bar(index)
    assert(bar.header.explicit and bar.header.name=="MSUFSuiteBar"..index)
    for i=1,12 do
        local rec=Button(index,i)
        local button=rec.button
        assert(button.name=="MSUFSuiteBar"..index.."Button"..i and button.explicit)
        assert(button.clickTypes[1]=="AnyDown" and button.clickTypes[2]=="AnyUp" and button.attrs.index==i)
        if index==10 then
            assert(rec.virtual and not rec.slot and not button.attrs.action and button.attrs.type=="none" and button.wraps==1,
                "independent bar borrowed a native action slot")
        else
            assert(button.attrs.type=="action" and button.attrs.typerelease=="actionrelease" and button.wraps==3)
            if index>1 then assert(button.attrs.action==AB.FIRST_SLOT[index]+i-1,"explicit slot on bar "..index) end
        end
    end
end
assert(Bar(1).header.attrs.actionpage==1 and Button(1,5).button.attrs.action==5)
assert(MainBar.attrs.actionpage==1 and Bar(1).header.attrs.mirror==false, "enabled fixed bars reserve their manual pages")
-- Empty slots follow showEmpty: bar 2 hides empty buttons only when set so.
assert(Button(2,1).button.shown and Button(2,2).button.shown,"bar 2 shows empty slots by default")
assert(Button(9,1).button.shown,"bar 9 shows empty slots")
-- Press-and-hold follows the spell in the restricted environment.
assert(Button(4,1).button.attrs.pressAndHoldAction==true and Button(4,2).button.attrs.pressAndHoldAction==nil)
assert(Button(2,1).button.attrs.pressAndHoldAction==false)

-- Stance and pet: Blizzard's buttons move into the suite headers.
local stance,pet=Bar(11),Bar(12)
assert(StanceButton1.parent==stance.header and StanceButton1.securelyReparented and PetActionButton1.parent==pet.header)
assert(StanceButton1.shown and StanceButton2.shown and not StanceButton3.shown and StanceButton3.attrs.statehidden==true,"stance caps at forms")
assert(PetActionButton1.shown and not PetActionButton2.shown and PetActionButton2.attrs.statehidden==nil,"empty pet slot waits for Blizzard")
assert(stance.buttons[1].keyText.text=="Z" and pet.buttons[2].keyText.text=="A3" and StanceButton1.HotKey.alpha==0)

-- Paint: textures, counts, key text, flyout routing.
local b61=Button(2,1).button
assert(b61.icon.texture==61 and b61.Count.text=="3","mouseover bars keep their buttons painted")
assert(S.Set("actionbars","bar2Visibility",1));RunTimers()
assert(b61.icon.texture==61 and b61.Count.text=="3" and b61.HotKey.text=="S1")
assert(Button(1,1).button.HotKey.text=="1" and Button(9,1).button.HotKey.text=="CM4")
assert(overrides["CTRL-BUTTON4"]=="MSUFSuiteBar9Button1" and overrides.MOUSEWHEELUP=="MSUFSuiteBar9Button1","bar 9 keys click suite buttons")
assert(overrides.F=="MSUFSuiteBar3Button1","flyout slots route to the visible button")
assert(overrides["1"]=="MSUFSuiteBar1Button1" and not overrides["SHIFT-1"],
    "bar 1 must not cast a reserved native page; fixed native commands stay native")
local writes=overrideWrites
AB.UpdateRouting();assert(overrideWrites==writes,"unchanged routing must be skipped")
-- Crafting quality badges: item actions only, on Retail and Forever alike
-- (ActionBarActionButtonMixin:UpdateProfessionQuality on both clients).
do
    Hover(Bar(9),true)
    local saved=actions[16]
    actions[16]={kind="item",id=5016,texture=516,quality="Professions-Icon-Quality-Tier3-Inv"}
    Suite.Client.isForever=true
    Event("ACTIONBAR_SLOT_CHANGED",16);RunTimers()
    local rec=Button(9,4)
    assert(rec.slot==16 and rec.quality and rec.quality.shown and rec.quality.atlas=="Professions-Icon-Quality-Tier3-Inv",
        "Forever lost the crafting quality badge")
    do
        local writes, original = 0, {}
        for _, name in ipairs({"SetAtlas","SetSize","SetPoint","ClearAllPoints","Show"}) do
            original[name]=rec.quality[name]
            rec.quality[name]=function(self,...)
                writes=writes+1
                return original[name](self,...)
            end
        end
        for _=1,100 do AB.Painter.Paint(rec) end
        assert(writes==0,"identical item paints rewrote badge artwork or layout")
        actions[16].quality=nil
        AB.Painter.Paint(rec)
        assert(not rec.quality.shown,"unavailable quality retained its badge")
        actions[16].quality="Professions-Icon-Quality-Tier2-Inv"
        AB.Painter.Paint(rec)
        assert(writes==2 and rec.quality.shown and rec.quality.atlas=="Professions-Icon-Quality-Tier2-Inv",
            "the late quality result did not apply only its atlas and visibility")
        for name in pairs(original) do rec.quality[name]=nil end
    end
    Suite.Client.isForever=false
    local reads=calls.quality
    Event("ACTIONBAR_SLOT_CHANGED",13);RunTimers()
    assert(calls.quality==reads,"a spell action asked for a crafting quality")
    actions[16]=saved
    Event("ACTIONBAR_SLOT_CHANGED",16);RunTimers()
    assert(not rec.quality.shown,"the crafting quality badge outlived its item")
    Hover(Bar(9),false)
end

------------------------------------------------------------------ paging
local function ReleaseManualPages()
    local disabled, restore = {}, {}
    for _, index in ipairs({2,3,4,5,9}) do
        local key = AB.KEYS[index].Visibility
        disabled[key], restore[key] = AB.ENUM.VISIBILITY.NEVER, c[key]
    end
    assert(S.SetMany("actionbars",disabled))
    return restore
end
-- The shared Never releases a bar's page like its own Never, and the page returns with the bar.
do
    local V,before=AB.ENUM.VISIBILITY,{globalVisibility=c.globalVisibility,bar9UseGlobalVisibility=c.bar9UseGlobalVisibility}
    local function Reserved(changes,want)
        assert(S.SetMany("actionbars",changes))
        assert(Bar(1).header.attrs["reserved-page-2"]==want,"bar 9's page is "..(want and "free while it shows" or "kept while it is off"))
    end
    Reserved({globalVisibility=V.MOUSEOVER,bar9UseGlobalVisibility=true},true)
    Reserved({globalVisibility=V.NEVER},nil)
    Reserved({bar9UseGlobalVisibility=false},true)
    Reserved({bar9UseGlobalVisibility=true},nil)
    Reserved({globalVisibility=V.MOUSEOVER},true)
    assert(S.SetMany("actionbars",before))
end
Hover(Bar(1),true)
conditions["bar:2"]=true;barPage=2;MainBar.attrs.actionpage=2;Drivers();RunTimers()
assert(Bar(1).header.attrs.actionpage==1 and Button(1,1).slot==1 and Button(9,1).slot==13,
    "native page 2 mirrored the enabled bar 9")
assert(overrides["1"]=="MSUFSuiteBar1Button1","the native page could bypass the Suite's reservation")
conditions.shapeshift=true;Drivers()
assert(Bar(1).header.attrs.actionpage==1,"the secure shapeshift fallback borrowed the reserved native page")
local actionsChanged=triggered["MSUFSuite.ActionBars.ActionsChanged"] or 0
local restoreManualPages=ReleaseManualPages()
RunTimers()
assert(Bar(1).header.attrs["state-page"]=="shapeshift" and Bar(1).header.attrs.actionpage==2,
    "disabling a fixed bar did not re-evaluate the existing special state")
conditions.shapeshift=nil;Drivers();RunTimers()
assert(Bar(1).header.attrs.actionpage==2 and Button(1,1).button.attrs.action==13 and Button(1,1).slot==13)
assert((triggered["MSUFSuite.ActionBars.ActionsChanged"] or 0)>actionsChanged,
    "a bar 1 page change did not tell the cooldown manager its glows moved")
assert(MainBar.attrs.actionpage==2,"page mirrored onto MainActionBar")
assert(Button(1,7).button.shown and Button(1,1).button.icon.texture==213)
conditions["bar:2"]=nil;barPage=1
combat=true
conditions.vehicleui=true;special.vehicle=true;Drivers()
assert(Bar(1).header.attrs.actionpage==12 and Button(1,1).button.attrs.action==133,"vehicle page resolves in combat")
assert(not Bar(1).header.shown and not Bar(2).header.shown and Bar(12).header.attrs["state-vis"],"vehicle UI hides bars 1-11")
conditions.vehicleui=nil;special.vehicle=nil
conditions["bonusbar:1"]=true;special.bonus=1;Drivers()
assert(Bar(1).header.attrs.actionpage==7 and MainBar.attrs.actionpage==7 and Bar(1).header.shown,"form page")
-- Key texts follow bindings only: a page flip repaints without reading them.
local pageKeyReads=bindingReads
RunDue()
assert(bindingReads==pageKeyReads and Button(1,1).slot==73,"a page flip re-read the key bindings")
combat=false
RunTimers()
-- Custom paging: modifiers and opt-outs stop the mirror and route bar 1 keys.
local bindingEvents=triggered[BINDINGS_EVENT] or 0
assert(S.SetMany("actionbars",{disableFormPaging=true}))
assert((triggered[BINDINGS_EVENT] or 0)>bindingEvents,"the forms opt-out did not tell the cooldown manager its key texts changed")
RunTimers()
assert(Bar(1).header.attrs.actionpage==1 and Bar(1).header.attrs.mirror==false,"forms opt-out keeps page 1")
assert(overrides["1"]=="MSUFSuiteBar1Button1" and overrides["2"]=="MSUFSuiteBar1Button2","opt-out routes bar 1 keys")
combat=true
for _,nativeState in ipairs({"petbattle","vehicleui","overridebar","possessbar"}) do
    conditions[nativeState]=true
    Drivers()
    if nativeState=="overridebar" or nativeState=="possessbar" then
        assert(overrides["1"]==nil and overrides["CTRL-BUTTON4"]=="MSUFSuiteBar9Button1",
            nativeState.." must keep the extra bars' keys while releasing the main ones")
    else
        assert(not next(overrides), nativeState.." must release this owner's keyboard routes")
    end
    conditions[nativeState]=nil
    Drivers()
    assert(overrides["1"]=="MSUFSuiteBar1Button1" and overrides["2"]=="MSUFSuiteBar1Button2",
        nativeState.." exit must restore saved routes during combat")
end
combat=false
MainBar.attrs.actionpage=7
conditions["mod:shift"]=true
assert(S.SetMany("actionbars",{disableFormPaging=false,pageShift=3}))
RunTimers()
assert(Bar(1).header.attrs.actionpage==3 and MainBar.attrs.actionpage==7,"modifier page is suite-only")
assert(S.ActionBarPreviewSlot(1,1)==25,"menu preview followed Blizzard's page instead of the Suite's custom page")
conditions["mod:shift"]=nil;conditions["bonusbar:1"]=nil;special.bonus=nil
assert(S.SetMany("actionbars",{pageShift=0}))
RunTimers()
assert(Bar(1).header.attrs.actionpage==1 and MainBar.attrs.actionpage==1 and not overrides["1"],"native routing restored")
-- Moonkin opt-out: bonus bar 4 alone stays on page 1; the other forms page.
conditions["bonusbar:4"]=true;special.bonus=4;Drivers()
assert(Bar(1).header.attrs.actionpage==10 and MainBar.attrs.actionpage==10,"Moonkin Form pages bar 1 by default")
bindingEvents=triggered[BINDINGS_EVENT] or 0
assert(S.SetMany("actionbars",{disableMoonkinPaging=true}))
assert((triggered[BINDINGS_EVENT] or 0)>bindingEvents,"the Moonkin opt-out did not tell the cooldown manager its key texts changed")
RunTimers()
assert(Bar(1).header.attrs.actionpage==1 and Bar(1).header.attrs.mirror==false,"Moonkin opt-out keeps page 1")
assert(Button(1,2).button.attrs.action==2 and overrides["1"]=="MSUFSuiteBar1Button1","Moonkin opt-out routes bar 1 keys to page 1")
conditions["bonusbar:4"]=nil;conditions["bonusbar:1"]=true;special.bonus=1;Drivers()
assert(Bar(1).header.attrs.actionpage==7,"the Moonkin opt-out stopped the other form pages")
conditions["bonusbar:1"]=nil;special.bonus=nil
assert(S.SetMany("actionbars",{disableMoonkinPaging=false}))
RunTimers()
assert(Bar(1).header.attrs.actionpage==1 and MainBar.attrs.actionpage==1 and not overrides["1"],
    "native routing restored after the Moonkin opt-out")
assert(S.SetMany("actionbars",restoreManualPages))
assert(overrides["1"]=="MSUFSuiteBar1Button1","enabling fixed bars restores the safe click route")
RunTimers()

do
    local previous, style, text = bindings.MSUFSUITE_BAR10_BUTTON3, "Generic", GetBindingText
    GetBindingText = function(key) return key == "PAD1" and style or text(key) end
    bindings.MSUFSUITE_BAR10_BUTTON3 = { "PAD1" }
    Event("UPDATE_BINDINGS")
    assert(Button(10,3).button.HotKey.text == "Generic")
    combat, style = true, "Letter"
    Event("GAME_PAD_ACTIVE_CHANGED", true)
    assert(Button(10,3).button.HotKey.text == "Letter", "gamepad text must refresh in combat")
    combat, bindings.MSUFSUITE_BAR10_BUTTON3, GetBindingText = false, previous, text
    Event("UPDATE_BINDINGS")
    assert(not M.context.frame.events.GAME_PAD_ACTIVE_CHANGED, "no pad labels remain")
end

------------------------------------------------------------------ bindings in combat
combat=true
bindings.MSUFSUITE_BAR10_BUTTON3={"G"}
Event("UPDATE_BINDINGS")
assert(not overrides.G and AB.routingPending,"routing waits for combat to end")
assert(Button(10,3).button.HotKey.text=="G","key text is cosmetic and updates in combat")
combat=false
Event("PLAYER_REGEN_ENABLED")
assert(overrides.G=="MSUFSuiteBar10Button3")

------------------------------------------------------------------ click wraps and drags
Click(Button(2,1).button,"Keybind",true)
local last=clicks[#clicks]
assert(last.button=="LeftButton" and last.keydown==true,"routed keys follow ActionButtonUseKeyDown")
Click(Button(2,1).button,"LeftButton",true)
last=clicks[#clicks]
assert(last.button=="LeftButton" and last.keydown==false,"mouse clicks act on release")
Click(Button(2,1).button,"Keybind",false)
assert(Button(2,1).button.state=="NORMAL")
combat=true
c.bar5ShowEmpty=false
local empty=Button(5,4).button
modified.PICKUPACTION=true
Fire(Button(2,1).button,"OnDragStart","LeftButton")
assert(pickups[#pickups]==61,"secure pickup in combat")
assert(Bar(5).header.attrs.gridmask==4,"combat drags reveal empty slots on every bar")
cursor="spell"
Fire(Button(2,2).button,"OnReceiveDrag","LeftButton")
assert(pickups[#pickups]==62 and Bar(5).header.attrs.gridmask==0 and Button(2,2).button.shown,"drop on an empty slot ends the reveal")
modified.PICKUPACTION=nil;cursor=nil
combat=false
Fire(Button(2,2).button,"OnDragStart","LeftButton")
assert(pickups[#pickups]==62,"locked bars without the modifier do not pick up")

------------------------------------------------------------------ show empty and drag reveal (Lua side)
assert(S.Set("actionbars","bar5ShowEmpty",true))
assert(S.Set("actionbars","bar5ShowEmpty",false))
RunTimers()
assert(not empty.shown and empty.attrs.statehidden==true,"empty slot parked")
cursor="item"
Event("CURSOR_CHANGED");RunTimers()
assert(empty.shown and Bar(5).header.attrs.gridmask==2,"dragging reveals empty slots")
cursor=nil
Event("CURSOR_CHANGED");RunTimers()
assert(not empty.shown and Bar(5).header.attrs.gridmask==0)
assert(S.Set("actionbars","bar6Visibility",6))
assert(not Bar(6).header.shown)
cursor="spell";Event("ACTIONBAR_SHOWGRID");RunTimers()
assert(not Bar(6).header.shown and Bar(6).paintDormant,"showOnDrag must keep disabled bars hidden")
cursor=nil;Event("ACTIONBAR_HIDEGRID");RunTimers()
assert(not Bar(6).header.shown)
combat=true;cursor="spell";Event("ACTIONBAR_SHOWGRID");RunTimers()
assert(not Bar(6).header.shown and AB.dragPending,"combat drags from outside wait")
combat=false;cursor=nil;Event("PLAYER_REGEN_ENABLED");RunTimers()
assert(not AB.dragPending)

------------------------------------------------------------------ protected flush cap
TestGridCap()
TestSlotChangeDedupe()
TestRevealCache()

------------------------------------------------------------------ visibility and mouseover
Hover(Bar(1),false)
assert(S.SetMany("actionbars",{bar3Visibility=4,bar3Alpha=80,bar3FadeAlpha=10,bar4Visibility=4,bar4FadeAlpha=30}))
RunTimers()
local h3,h4=Bar(3).header,Bar(4).header
assert(h3.shown and h3.alpha==.1 and h4.alpha==.3 and h3.motion==true,"mouseover bars fade")
do
    local button = Button(3,2).button
    GameTooltip:SetOwner(button)
    Fire(button, "OnHide")
    assert(not GameTooltip:GetOwner(), "hidden action button retained its tooltip")
    GameTooltip:SetOwner(h3)
    Fire(button, "OnHide")
    assert(GameTooltip:GetOwner() == h3, "action button closed a foreign tooltip")
    GameTooltip:Hide()
end
combat=true
Fire(Button(3,2).button,"OnEnter",true)
assert(h3.alpha==.8 and h4.alpha==.3,"hover reveals the hovered bar (alpha only, allowed in combat)")
assert(tooltip.slot==50 or tooltip.slot==nil)
h3.mouseOver=true
Fire(Button(3,2).button,"OnLeave",true)
assert(h3.alpha==.8,"moving inside the bar keeps it revealed")
h3.mouseOver=false
Fire(Button(3,2).button,"OnLeave",true)
assert(h3.alpha==.1)
combat=false
assert(S.Set("actionbars","mouseoverShowAll",true))
Fire(h3,"OnEnter",true)
assert(h3.alpha==.8 and h4.alpha==1,"show-all reveals every mouseover bar")
Fire(h3,"OnLeave",true)
assert(h4.alpha==.3)
-- Blizzard's SecureStateDriver resolves the headers one after another in table order. Whatever that order, the bars
-- that reveal together follow the hovered bar when combat moves it out of its fade state and back.
do
    local c,f=S.Config("actionbars"),{h3,h4,Bar(5).header}
    local old={bar4Visibility=c.bar4Visibility,bar5Visibility=c.bar5Visibility,bar3Visibility=c.bar3Visibility,
        bar3UseGlobalVisibility=c.bar3UseGlobalVisibility,bar5UseGlobalVisibility=c.bar5UseGlobalVisibility}
    assert(S.SetMany("actionbars",{bar3Visibility=5,bar4Visibility=5,bar5Visibility=4,
        bar3UseGlobalVisibility=false,bar5UseGlobalVisibility=false}))
    local function Combat(on,...)
        combat,conditions.combat=on,on or nil
        for _,index in ipairs({...}) do Resolve(f[index],"vis",drivers[f[index]].vis) end
    end
    Hover(Bar(4),true)
    local shown={h3.alpha,h4.alpha,f[3]:IsShown()}
    Hover(Bar(4),false)
    Combat(true,1,2)
    Hover(Bar(4),true)
    local writes,SetAlpha=0,h3.SetAlpha
    h3.SetAlpha=function(self,alpha) writes=writes+1;SetAlpha(self,alpha) end
    Combat(false,1,2)
    h3.SetAlpha=nil
    assert(h3.alpha==shown[1] and h4.alpha==shown[2] and f[3]:IsShown() and shown[3],"combat end hid the bars revealed with the hovered one")
    assert(writes==0,"a bar resolved before the hovered one blinked")
    Combat(true,2,1)
    assert(h3.alpha==shown[1] and h4.alpha==shown[2],"a bar shown in combat faded")
    assert(not f[3]:IsShown(),"a mouseover bar stayed revealed by a bar that left its fade state")
    Combat(false,2,1)
    assert(h3.alpha==shown[1] and h4.alpha==shown[2] and f[3]:IsShown() and shown[3],"the reveal depends on the order of the state drivers")
    -- A sensor newly exposed under a stationary mouse receives motion on the next move.
    Hover(Bar(4),true)
    Hover(Bar(4),false)
    assert(h3.alpha<shown[1] and h4.alpha<shown[2] and not f[3]:IsShown(),"the shared reveal outlived the mouse")
    assert(S.SetMany("actionbars",old))
end
-- A spell flyout keeps its mouseover bar up until it closes. Retail 12.2 puts
-- the popup 9 px off the button, so the pointer is over neither on its way.
do
    local button,parent=Button(3,2).button,SpellFlyout.parent
    local function Leave(owner)
        SpellFlyout:SetParent(owner)
        Fire(button,"OnEnter",true)
        SpellFlyout:Show()
        Fire(button,"OnLeave",true)
    end
    for _,showAll in ipairs({true,false}) do
        assert(S.Set("actionbars","mouseoverShowAll",showAll))
        local shared=showAll and 1 or .3
        Leave(button)
        assert(h3.alpha==.8 and h4.alpha==shared,"the gap before an open spell flyout hid its mouseover bar")
        SpellFlyout:Hide()
        assert(h3.alpha==.1 and h4.alpha==.3,"a closed spell flyout left its mouseover bar revealed")
        Leave(button)
        h3.mouseOver=true
        SpellFlyout:Hide()
        assert(h3.alpha==.8 and h4.alpha==shared,"closing the spell flyout over its bar hid the bar")
        h3.mouseOver=false
        Fire(button,"OnLeave",true)
        assert(h3.alpha==.1 and h4.alpha==.3)
        Leave(Button(4,1).button)
        assert(h3.alpha==.1 and h4.alpha==.3,"another bar's spell flyout kept this bar revealed")
        SpellFlyout:Hide()
    end
    assert(#SpellFlyout.hooks.OnHide==1,"the spell flyout is hooked again on every start")
    SpellFlyout:SetParent(parent)
    assert(S.Set("actionbars","mouseoverShowAll",true))
end
assert(S.SetMany("actionbars",{bar3Visibility=2}))
assert(drivers[h3].vis=="[petbattle][vehicleui] hide; [combat] show; hide" and not h3.shown)
conditions.combat=true;combat=true;Drivers()
assert(h3.shown,"in-combat bar shows through its driver in combat")
conditions.combat=nil;Drivers();combat=false
assert(not h3.shown)
conditions.petbattle=true;Drivers()
assert(not Bar(1).header.shown and not pet.header.shown)
conditions.petbattle=nil;conditions.pet=true;Drivers()
assert(not Bar(1).header.shown and not pet.header.shown and pet.hoverSensor:IsShown(),"pet bar must wait for hover")
Hover(pet,true)
assert(Bar(1).header.shown and pet.header.shown,"pet hover must reveal shared bars")
Hover(pet,false)
-- Placement preview forces bars (except Never) visible at full alpha.
S.SetEditMode(true)
assert(h3.shown and not Bar(6).header.shown and Bar(5).header.attrs.gridmask==8 and h4.alpha==1)
-- Switching an enabled bar off during placement must drop its force-show
-- immediately, and subsequent Edit Mode sessions must not resurrect it.
assert(S.Set("actionbars", "bar3Visibility", 6))
assert(not h3.shown and not h3:GetAttribute("forceshow"), "off bar stayed visible in Edit Mode")
S.SetEditMode(false)
S.SetEditMode(true)
assert(not h3.shown and not Bar(6).header.shown, "off bars returned on Edit Mode re-entry")
assert(S.Set("actionbars", "bar3Visibility", 2))
S.SetEditMode(false)
assert(not h3.shown and Bar(5).header.attrs.gridmask==0)

------------------------------------------------------------------ dispatcher
-- Paint contracts below exercise visible bars; zero-fade suspension is
-- checked separately through the same event and hover owners.
Hover(Bar(1),true)
Hover(Bar(9),true)
-- Cooldown events as the client sends them (SpellBookDocumentation.lua,
-- ActionBarFrameDocumentation.lua): SPELL_UPDATE_COOLDOWN names a spell
-- (nil: every cooldown; startRecoveryCategory 133: a global cooldown
-- starts), ACTIONBAR_UPDATE_COOLDOWN names nothing. Spell actions without
-- charges follow their spell; every other button follows the action bar
-- event; a nil spell, a global cooldown and loss of control repaint all.
local function SpellCooldown(spell,base,recovery,category) Event("SPELL_UPDATE_COOLDOWN",spell,base,category,recovery) end
local function AllCooldowns() Event("SPELL_UPDATE_COOLDOWN") end
-- A spell's cooldown change: its spell event, then the action bar event.
local function SpellChanged(spell) SpellCooldown(spell);Event("ACTIONBAR_UPDATE_COOLDOWN") end
-- The cooldown and recharge duration reads of one slot while fn runs: the
-- painter's resolved getters, wrapped for the scenario only.
local function SlotReads(slot,fn)
    local api=AB.Painter.api
    local cooldown,charge,cooldowns,charges=api.CooldownDuration,api.ChargeDuration,0,0
    api.CooldownDuration=function(at,...) if at==slot then cooldowns=cooldowns+1 end return cooldown(at,...) end
    api.ChargeDuration=function(at,...) if at==slot then charges=charges+1 end return charge(at,...) end
    fn()
    api.CooldownDuration,api.ChargeDuration=cooldown,charge
    return cooldowns,charges
end
-- The real event owner must park a zero-fade owned bar, including direct
-- cooldown completion and targeted updates, then repaint before alpha rises.
do
    local rec,bar=Button(1,1),Bar(1)
    local saved={bar1Visibility=c.bar1Visibility,bar1FadeAlpha=c.bar1FadeAlpha,
        mouseoverShowAll=c.mouseoverShowAll}
    assert(S.SetMany("actionbars",{bar1Visibility=4,bar1FadeAlpha=0,mouseoverShowAll=false}))
    Hover(bar,false);RunTimers()
    local action=actions[rec.slot]
    local texture=action.texture
    action.texture=987654
    now=now+1
    local reads=SlotReads(rec.slot,function()
        AllCooldowns();Event("ACTIONBAR_SLOT_CHANGED",rec.slot)
        Fire(rec.button.cooldown,"OnCooldownDone")
        RunTimers()
    end)
    assert(reads==0 and rec.button.icon.texture~=987654,
        "dormant owned bar queried or painted cooldowns/icons")
    assert(not bar.header:IsShown() and bar.hoverSensor:IsShown(),"dormant owned grid is still rendered")
    bar.header.mouseOver,bar.hoverSensor.mouseOver=true,true
    combat=true
    Fire(bar.hoverSensor,"OnEnter",true)
    combat=false
    assert(rec.button.icon.texture==987654 and not bar.paintDormant,
        "combat hover failed to repaint the dormant owned bar")
    bar.header.mouseOver,bar.hoverSensor.mouseOver=false,false
    Fire(bar.hoverSensor,"OnLeave",true)
    assert(S.Set("actionbars","bar1FadeAlpha",1));RunTimers()
    now=now+1
    reads=SlotReads(rec.slot,function() AllCooldowns();RunTimers() end)
    assert(reads>0 and not bar.paintDormant,"one-percent fade was incorrectly suspended")
    action.texture=texture
    assert(S.SetMany("actionbars",saved))
    Hover(bar,true);RunTimers()
end
RunTimers()
local cooldownCalls=calls.duration
local infoCalls=calls.cooldown
for _=1,5 do AllCooldowns() end
RunTimers()
local walk=calls.duration-cooldownCalls
assert(walk>0,"cooldown walk ran")
assert(calls.cooldown==infoCalls,"default cooldown walk allocated info tables")
cooldownCalls=calls.duration
now=now+.2
assert(M.context.directFrame and M.context.directFrame.events.SPELL_UPDATE_COOLDOWN,
    "spell actions lost their SPELL_UPDATE_COOLDOWN route")
assert(not M.context.frame.events.SPELL_UPDATE_USABLE,
    "Retail action bars retained the redundant global spell usability event")
AllCooldowns()
assert(#timers==1,"one flush per burst")
RunTimers()
assert(calls.duration-cooldownCalls==walk,"same-frame events share one walk")
calls.chargeBaseline=calls.charges
now=now+.2;AllCooldowns();RunTimers()
assert(calls.charges==calls.chargeBaseline,
    "uncharged actions allocated a charge info table on every cooldown walk")
do
    local rec=Button(2,1)
    local saved,setting=AB.Painter.api.Charges,c.hideEmptyCharges
    c.hideEmptyCharges=true
    local queries,result=0,nil
    AB.Painter.api.Charges=function() queries=queries+1;return result end
    AB.Painter.Paint(rec)
    assert(queries==1 and rec.button.Count.alpha==1,
        "a full paint repeated a nil charge query or hid the count")
    result=Secret();AB.Painter.Paint(rec)
    assert(queries==2 and rec.button.Count.alpha==1,
        "a full paint repeated or inspected a secret charge result")
    -- Each opaque field needs its own check. The same sample must never
    -- establish an action type or clear a swipe from an unknown active flag.
    local charges = { isActive = Secret(), maxCharges = Secret() }
    result = charges
    local reads = 0
    debug.sethook(function()
        if debug.getinfo(2, "f").func == IsSecret then
            local _, value = debug.getlocal(2, 1)
            if rawequal(value, charges) or rawequal(value, charges.maxCharges) then reads = reads + 1 end
        end
    end, "c")
    AB.Painter.Count(rec, AB.Painter.Cooldown(rec))
    debug.sethook()
    assert(reads == 2 and rec.button.Count.alpha == 1, "combined paint rechecked the charge sample or its limit")
    c.hideEmptyCharges = false
    local _, queried = AB.Painter.Count(rec, nil, false)
    assert(queried == false, "an unread sample became a cache hit")
    c.hideEmptyCharges = true
    AB.Painter.Count(rec, Secret(), true)
    assert(rec.button.Count.alpha == 1, "opaque raw sample was treated as a checked multi-charge action")
    AB.Painter.Count(rec, { maxCharges = 2, currentCharges = 0 }, true)
    assert(rec.button.Count.alpha == 0, "raw multi-charge count did not hide zero")
    AB.Painter.Count(rec, { maxCharges = 1, currentCharges = 0 }, true)
    assert(rec.button.Count.alpha == 1, "single-charge count stayed hidden")
    rec.chargeCooldownShown = true
    for _, field in ipairs({ "isActive", "maxCharges" }) do
        local reads = 0
        debug.sethook(function()
            if debug.getinfo(2, "f").func == IsSecret then
                local _, value = debug.getlocal(2, 1)
                if rawequal(value, charges[field]) then reads = reads + 1 end
            end
        end, "c")
        AB.Painter.Cooldown(rec, charges, true)
        debug.sethook()
        assert(reads == 1, "charge field must be classified once per sample: " .. field)
        assert(rec.chargeCooldownShown, "secret active flag cleared the charge swipe")
    end
    AB.Painter.Cooldown(rec, { isActive = false, maxCharges = 0 }, true)
    assert(not rec.chargeCooldownShown, "readable charge state did not clear the old swipe")
    AB.Painter.api.Charges=saved;c.hideEmptyCharges=setting
    AB.Painter.Paint(rec)
end
-- Flush: one capped cooldown walk over every filled button. Checking only
-- pending kinds and setting the normal swipe directly cut this visible
-- case from 2572 to 2412 instructions. Zero-fade bars still skip the reads.
now=now+1
Budget("action bars flush: a cooldown walk",Cost(function() AllCooldowns();RunTimers() end),2412)
cooldownCalls=calls.duration
local start=now
AllCooldowns();RunTimers()
assert(calls.duration-cooldownCalls==walk and now>=start+.1-1e-9,"storm cap delays the next walk")
RunTimers()
------------------------------------------------------------------ cooldown routes
-- The 2026-10-02 raid trace: 1,463 ACTIONBAR_UPDATE_COOLDOWN, 7,653 button
-- cooldown reads (681 KiB of duration objects) in 120 s, because every
-- payload-less event repainted every filled button. Native reads per event
-- are counted at the C_ActionBar stand-ins (calls.duration: cooldown
-- duration objects, calls.charges: charge info tables).
do
    -- An item and a macro next to the spell action on bar 2.
    actions[62]={kind="item",id=5062,texture=562}
    actions[63]={kind="macro",id=3,sub="spell",texture=563}
    Event("ACTIONBAR_SLOT_CHANGED",62);Event("ACTIONBAR_SLOT_CHANGED",63);now=now+1;RunTimers()
    local item,macro=Button(2,2).button,Button(2,3).button
    assert(item.icon.texture==562 and macro.icon.texture==563,"item and macro actions were not painted")
    -- The payload-less event: only the buttons the spell event cannot keep
    -- current (the item, the macro, the flyout), never the spell actions.
    local reads,charges=calls.duration,calls.charges
    now=now+1
    local used=Cost(function() Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers() end)
    local others=calls.duration-reads
    assert(others>=2 and others<walk and calls.charges==charges,
        "ACTIONBAR_UPDATE_COOLDOWN read "..others.." of "..walk.." buttons")
    -- Measured 2026-10-02 (wave 4) on this fixture (20 spell buttons, the
    -- item, the macro): before, this event ran the full walk, 2654
    -- instructions and 22 duration reads; now 1309 and 2 (1313 since the
    -- walk consumes the spell marks of the buttons it paints, 2026-10-03).
    -- Route the filled list directly, retaining pending and charge checks.
    Budget("action bars flush: an ACTIONBAR_UPDATE_COOLDOWN walk",used,1095)
    -- A named spell: its own button only (one native duration read), by
    -- the spell or by the base an override names.
    reads=calls.duration
    now=now+1
    used=Cost(function() SpellCooldown(1001);RunTimers() end)
    assert(calls.duration-reads==1,"a named spell cooldown read "..(calls.duration-reads).." buttons, not its own one")
    -- 552 instructions, 1 duration read (measured 2026-10-02); 564 since the
    -- secret base and category tests and the category fallback (2026-10-03).
    -- A named spell bypasses empty full walks, keeping its single read.
    Budget("action bars flush: a named SPELL_UPDATE_COOLDOWN",used,441)
    reads=calls.duration
    SpellCooldown(91001,1001);RunTimers()
    assert(calls.duration-reads==1,"an override's cooldown did not reach its base spell's button")
    reads=calls.duration
    SpellCooldown(424242);RunTimers()
    assert(calls.duration==reads,"a spell on no button read cooldowns")
    -- A global cooldown start, a nil spell or an unreadable payload: every
    -- button, as before.
    -- A cooldown category (other spells and items can share it; no event
    -- for the peers is documented) and an unreadable base or category too.
    for _,send in ipairs({
        function() SpellCooldown(1002,nil,133) end,
        function() Event("SPELL_UPDATE_COOLDOWN",Secret(),1002,nil,0) end,
        function() SpellCooldown(1002,nil,Secret()) end,
        function() SpellCooldown(1002,nil,nil,77) end,
        function() SpellCooldown(1002,Secret()) end,
        function() SpellCooldown(1002,nil,nil,Secret()) end,
    }) do
        reads=calls.duration
        now=now+1;send();RunTimers()
        assert(calls.duration-reads==walk+2,"a global, unnamed, categorized or unreadable cooldown missed buttons")
    end
    -- Category 0 is no category: the named spell only.
    reads=calls.duration
    now=now+1;SpellCooldown(1002,nil,nil,0);RunTimers()
    assert(calls.duration-reads==1,"category 0 repainted every button")
    -- A shared category started by a spell on no button (an item, a racial's
    -- partner) still reaches a spell button that shares it.
    actions[3].cooldown={isActive=true,isEnabled=true,startTime=now,duration=90,modRate=1}
    now=now+1;SpellCooldown(55555,nil,nil,88);Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    local third=Button(1,3).button
    assert(third.cooldown.object and not third.cooldown.object.zero,
        "a shared category cooldown missed a spell button that shares it")
    actions[3].cooldown=nil
    now=now+1;SpellChanged(1003);RunTimers()
    assert(not third.cooldown.object,"the shared category cooldown did not end")
    -- The spell swipe itself: shown by its spell event, cleared by the next.
    actions[1].cooldown={isActive=true,isEnabled=true,startTime=now,duration=8,modRate=1}
    now=now+1;SpellChanged(1001);RunTimers()
    local first=Button(1,1).button
    assert(first.cooldown.object and first.cooldown.object.slot==1 and not first.cooldown.object.zero,
        "a spell's cooldown did not show from its spell event")
    actions[1].cooldown={isActive=false,isEnabled=true,startTime=0,duration=0,modRate=1}
    now=now+1;SpellChanged(1001);RunTimers()
    assert(not first.cooldown.object,"a spell's ended cooldown kept its swipe")
    -- Item and macro swipes follow the action bar event.
    actions[62].cooldown={isActive=true,isEnabled=true,startTime=now,duration=30,modRate=1}
    actions[63].cooldown={isActive=true,isEnabled=true,startTime=now,duration=12,modRate=1}
    now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(item.cooldown.object and not item.cooldown.object.zero and macro.cooldown.object
        and not macro.cooldown.object.zero,"an item or macro cooldown waited for a spell event")
    actions[62].cooldown,actions[63].cooldown=nil,nil
    now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(not item.cooldown.object and not macro.cooldown.object,"an ended item or macro cooldown kept its swipe")
    -- A new charge epoch (SPELL_UPDATE_CHARGES, spells, forms) puts every
    -- spell action back on the action bar event until a read proves it has
    -- no charges again.
    reads=calls.duration
    now=now+1;Event("SPELL_UPDATE_CHARGES");Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(calls.duration-reads==walk+2,"a new charge epoch left spell actions off the action bar event")
    reads=calls.duration
    now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(calls.duration-reads==others,"spell actions without charges stayed on the action bar event")
    -- A spell that gained charges stays on the action bar event, which
    -- also brings its recharge back.
    actions[2].charges={isActive=true,maxCharges=2,currentCharges=1}
    now=now+1;Event("SPELL_UPDATE_CHARGES");Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    local second=Button(1,2).button
    assert(second.chargeCooldown.object and not second.chargeCooldown.object.zero,"a recharge did not show")
    -- Its spell event and the action bar event in one flush read it once:
    -- one cooldown and one recharge duration (measured 2026-10-03: two of
    -- each before the action bar walk consumed the spell mark).
    do
        now=now+1
        local cooldowns,charges=SlotReads(2,function() SpellChanged(1002);RunTimers() end)
        assert(cooldowns==1 and charges==1,"a charge action read "..cooldowns.." cooldown and "..charges
            .." recharge durations for one event pair")
        now=now+1
        -- Visible-case dormant guards add 41 VM instructions; native read counts above stay fixed.
        Budget("action bars flush: a charge action's spell and action bar events",
            Cost(function() SpellChanged(1002);RunTimers() end),1647)
    end
    actions[2].charges.isActive=false
    now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(not second.chargeCooldown.object,"a recharge that came back kept its swipe")
    actions[2].charges=nil
    now=now+1;Event("SPELL_UPDATE_CHARGES");Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    -- A slot change moves the route; the old spell keeps reaching the button
    -- for one change only.
    actions[1]={kind="spell",id=1201,texture=101}
    Event("ACTIONBAR_SLOT_CHANGED",1);now=now+1;RunTimers()
    reads=calls.duration
    SpellCooldown(1201);RunTimers()
    assert(calls.duration-reads==1,"the new spell of a slot did not reach its button")
    reads=calls.duration
    SpellCooldown(1001);RunTimers()
    assert(calls.duration-reads==1,"the previous spell of a slot lost its one-change alias")
    -- An override with the same art: the icon event re-reads the action.
    actions[1].id=1301
    now=now+1;Event("SPELL_UPDATE_ICON");RunTimers()
    reads=calls.duration
    SpellCooldown(1301);RunTimers()
    assert(calls.duration-reads==1,"a same-art override kept the old spell's route")
    reads=calls.duration
    SpellCooldown(1001);RunTimers()
    assert(calls.duration==reads,"a spell two changes back still read its old button")
    -- An override the action itself reports (GetActionInfo), dropped before
    -- its last cooldown event, which names the old override without a base
    -- (Blizzard keeps previousOverrideSpellID for this order).
    actions[1]={kind="spell",id=91001,texture=191}
    Event("ACTIONBAR_SLOT_CHANGED",1);now=now+1;RunTimers()
    actions[1]={kind="spell",id=1001,texture=101}
    now=now+1;Event("SPELL_UPDATE_ICON");RunTimers()
    actions[1].cooldown={isActive=true,isEnabled=true,startTime=now,duration=12,modRate=1}
    now=now+1
    local slotReads=SlotReads(1,function() SpellCooldown(91001);Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers() end)
    assert(slotReads==1 and first.cooldown.object and not first.cooldown.object.zero,
        "the late cooldown event of a dropped override did not repaint its button")
    actions[1].cooldown=nil
    now=now+1;SpellChanged(1001);RunTimers()
    -- An override the client applies to the action's base spell
    -- (C_Spell.GetOverrideSpell) with the same art, then dropped.
    spellOverrides[1001]=92001
    now=now+1;Event("SPELL_UPDATE_ICON");RunTimers()
    assert(Button(1,1).cdOverride==92001,"the base spell's override was not listed")
    now=now+1
    slotReads=SlotReads(1,function() SpellCooldown(92001);RunTimers() end)
    assert(slotReads==1,"an override's own cooldown event missed its base spell's button")
    spellOverrides[1001]=nil
    now=now+1;Event("SPELL_UPDATE_ICON");RunTimers()
    actions[1].cooldown={isActive=true,isEnabled=true,startTime=now,duration=12,modRate=1}
    now=now+1
    slotReads=SlotReads(1,function() SpellCooldown(92001);Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers() end)
    assert(slotReads==1 and first.cooldown.object and not first.cooldown.object.zero,
        "the late cooldown event of a dropped base-spell override did not repaint its button")
    actions[1].cooldown=nil
    now=now+1;SpellChanged(1001);RunTimers()
    actions[1]={kind="spell",id=1001,texture=101}
    Event("ACTIONBAR_SLOT_CHANGED",1)
    -- Clearing a button drops its route.
    actions[62],actions[63]=nil,nil
    Event("ACTIONBAR_SLOT_CHANGED",62);Event("ACTIONBAR_SLOT_CHANGED",63);now=now+1;RunTimers()
    assert(not Button(2,2).cdSpell and not Button(2,3).cdSpell)
    reads=calls.duration
    now=now+1;SpellCooldown(1001);RunTimers()
    assert(calls.duration-reads==1,"the restored spell lost its route")
    -- Bar 1 on an override page (above slot 120, with the skyriding, vehicle,
    -- possess and temporary shapeshift pages) still shows: Blizzard's own
    -- buttons take those cooldowns from ACTIONBAR_UPDATE_COOLDOWN, and no spell
    -- event may name them, so its buttons stay off the spell routes there.
    actions[205]={kind="spell",id=4205,texture=405}
    conditions.overridebar=true;special.override=true;Drivers();now=now+1;RunTimers()
    local override=Button(1,1)
    assert(Bar(1).header.attrs.actionpage==18 and override.slot==205 and Bar(1).header.shown
        and override.button.icon.texture==405,"bar 1 did not show the override page")
    assert(override.cdSpell==nil,"an override page spell joined the spell cooldown routes")
    actions[205].cooldown={isActive=true,isEnabled=true,startTime=now,duration=20,modRate=1}
    now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(override.button.cooldown.object and override.button.cooldown.object.slot==205
        and not override.button.cooldown.object.zero,"an override page spell missed its ACTIONBAR_UPDATE_COOLDOWN swipe")
    actions[205].cooldown=nil
    now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(not override.button.cooldown.object,"an override page spell kept its ended swipe")
    conditions.overridebar=nil;special.override=nil;Drivers();now=now+1;RunTimers()
    actions[205]=nil
    assert(override.slot==1 and override.cdSpell==1001,"bar 1 back on its own page lost the spell route")
    -- Bars 6-8 hold fixed player slots above 120 (145-180): their spells keep
    -- the route, so ACTIONBAR_UPDATE_COOLDOWN reads them no more.
    actions[145]={kind="spell",id=4145,texture=445}
    assert(S.Set("actionbars","bar6Visibility",1));Event("ACTIONBAR_SLOT_CHANGED",145);now=now+1;RunTimers()
    local sixth=Button(6,1)
    assert(sixth.slot==145 and sixth.filled and sixth.cdSpell==4145,"a bar 6 spell lost its spell cooldown route")
    now=now+1
    local fixedReads=SlotReads(145,function() Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers() end)
    assert(fixedReads==0,"ACTIONBAR_UPDATE_COOLDOWN read a routed bar 6 spell")
    now=now+1
    fixedReads=SlotReads(145,function() SpellCooldown(4145);RunTimers() end)
    assert(fixedReads==1,"a bar 6 spell's cooldown event missed its button")
    actions[145]=nil
    assert(S.Set("actionbars","bar6Visibility",6));Event("ACTIONBAR_SLOT_CHANGED",145);now=now+1;RunTimers()
end
-- A capped action-bar mark cannot take the timer from a full pass
-- that was last painted earlier, even when both arrive in reverse order.
do
    now=now+1;AllCooldowns();RunDue()
    local first=now
    now=first+.07;Event("ACTIONBAR_UPDATE_COOLDOWN");RunDue()
    now=first+.08;Event("ACTIONBAR_UPDATE_COOLDOWN");AllCooldowns();RunDue()
    local reads=calls.duration
    now=first+.101;RunDue()
    assert(calls.duration>reads,"a later action-bar deadline delayed a full cooldown pass")
    RunTimers()
end
-- The cap's trailing flush has its own flag: a page change while it waits
-- (a form swap in combat) still repaints bar 1 on the next frame.
actions[73]={kind="spell",id=3073,texture=373}
now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunDue()
Event("ACTIONBAR_UPDATE_COOLDOWN")
assert(#timers == 1 and timers[1].at > now, "capped event queued an empty next-frame pass")
RunDue()
assert(#timers==1 and timers[1].at>now,"the cap arms one trailing flush")
local keyReads=bindingReads
combat=true
conditions["bonusbar:1"]=true;special.bonus=1;Drivers()
RunDue()
assert(Button(1,1).slot==73 and Button(1,1).button.icon.texture==373,"a page change waited for the cooldown cap")
assert(bindingReads==keyReads,"a page change re-read the key bindings")
conditions["bonusbar:1"]=nil;special.bonus=nil;Drivers()
RunDue()
assert(Button(1,1).slot==1 and Button(1,1).button.icon.texture==101)
combat=false
RunTimers()
actions[61].cooldown={isActive=true,isEnabled=true,startTime=now,duration=8,modRate=1}
now=now+1;SpellChanged(61);RunTimers()
assert(b61.cooldown.object and b61.cooldown.object.slot==61,
    "duration-only path did not show an active cooldown")
actions[61].cooldown={isActive=false,isEnabled=true,startTime=0,duration=0,modRate=1}
now=now+1;SpellChanged(61);RunTimers()
assert(not b61.cooldown.object and not b61.cooldown.cooldown and calls.cooldown==infoCalls,
    "duration-only path did not clear an inactive cooldown without info tables")
local locReads=calls.loc
now=now+.2;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
assert(calls.loc==locReads,"no active loss of control still scanned action slots")
locCount=1
Event("LOSS_OF_CONTROL_ADDED","player",1);RunTimers()
assert(calls.loc>locReads,"active loss of control did not scan action slots")
locReads=calls.loc
locCount=0
now=now+.2;Event("LOSS_OF_CONTROL_UPDATE","player");RunTimers()
assert(calls.loc==locReads,"ended loss of control kept scanning action slots")
now=now+.2;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
assert(calls.loc==locReads,"subsequent cooldown event resumed loss-of-control scans")
-- Secret cooldowns: duration objects only, no comparisons.
actions[61].cooldown={isActive=true,isEnabled=true,startTime=Secret(),duration=Secret(),modRate=Secret()}
actions[61].charges={isActive=true,maxCharges=3,currentCharges=Secret(),cooldownStartTime=Secret(),cooldownDuration=Secret(),chargeModRate=Secret()}
actions[61].count=Secret()
actions[61].remaining=5
assert(S.SetMany("actionbars",{desaturateCooldown=true,cooldownAlpha=40,hideEmptyCharges=true}))
infoCalls=calls.cooldown
calls.combinedChargeBaseline=calls.chargesBySlot[61] or 0
now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");Event("SPELL_UPDATE_CHARGES");RunTimers()
assert(calls.chargesBySlot[61]==calls.combinedChargeBaseline+1,
    "same-flush charge and cooldown events repeated the action's native query")
assert(calls.cooldown==infoCalls,
    "cooldown feedback allocated action cooldown info tables")
assert(b61.cooldown.object and b61.cooldown.object.slot==61 and not b61.cooldown.cooldown,"secret cooldown via duration object")
assert(b61.chargeCooldown.object,"secret recharge via duration object")
assert(IsSecret(b61.Count.text) and b61.Count.alpha==1,"secret count reaches SetText only")
do
    local before=calls.chargesBySlot[61]
    for _=1,20 do now=now+.2;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers() end
    assert(calls.chargesBySlot[61]==before and b61.chargeCooldown.object,
        "a known charge action allocated info tables on pure cooldown events")
    actions[61].charges.isActive=false
    now=now+.2;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(calls.chargesBySlot[61]==before and not b61.chargeCooldown.object,
        "native zero recharge duration did not clear the swipe without info")
    actions[61].charges.isActive=true
    now=now+.2;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(b61.chargeCooldown.object,"native recharge duration did not resume the swipe")
    -- No duration object from the client (BugSack, 12.1): the known-charge
    -- fast path, the swipe and the feedback clear instead of erroring.
    local errors=#dispatch.errors
    noDuration[61]=true
    now=now+.2;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(#dispatch.errors==errors,"a missing duration object raised an error")
    assert(not b61.chargeCooldown.object and not b61.cooldown.object,"a missing duration object kept a swipe")
    assert(b61.icon.desaturation==0 and b61.alpha==1,"a missing duration object kept the cooldown feedback")
    noDuration[61]=nil
    now=now+.2;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
    assert(b61.chargeCooldown.object and b61.cooldown.object,"the swipe did not resume after a missing duration object")
end
do
    local reader,errors=AB.Painter.api.Charges,#dispatch.errors
    local raised=false
    AB.Painter.api.Charges=function(slot)
        if slot==61 and not raised then raised=true;error("combined charge read failed") end
        return reader(slot)
    end
    actions[61].charges={isActive=false,maxCharges=3,currentCharges=0}
    dispatch.expect=true
    now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");Event("SPELL_UPDATE_CHARGES");RunTimers()
    dispatch.expect=false;AB.Painter.api.Charges=reader
    assert(#dispatch.errors==errors+1 and b61.Count.alpha==0,
        "a failed combined cooldown walk lost the uncapped count update")
    actions[61].charges={isActive=true,maxCharges=3,currentCharges=Secret()}
    now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");Event("SPELL_UPDATE_CHARGES");RunTimers()
    assert(b61.Count.alpha==1,"the combined cooldown retry kept a stale count")
end
assert(b61.icon.desaturation==1 and b61.alpha==.4,"curve-driven cooldown feedback")
assert(AB.desatCurve.points[2][2]==1 and AB.alphaCurve.points[2][2]==.4)
secretEval=true
now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
assert(IsSecret(b61.icon.desaturation) and IsSecret(b61.alpha),"secret evaluations go straight to the sinks")
secretEval=false
actions[61].savedCharges=actions[61].charges
actions[61].charges=Secret()
cooldownCalls=calls.cooldown
now=now+1;Event("SPELL_UPDATE_CHARGES");RunTimers()
assert(b61.chargeCooldown.object,
    "an unreadable charge result cleared a previously visible recharge")
assert(calls.cooldown==cooldownCalls,
    "Retail charge-only event repeated the cooldown walk")
actions[61].charges=actions[61].savedCharges
actions[61].savedCharges=nil
Fire(b61.cooldown,"OnCooldownDone")
actions[61].remaining=0;actions[61].cooldown={isActive=false,isEnabled=true,startTime=0,duration=0,modRate=1}
Fire(b61.cooldown,"OnCooldownDone")
assert(b61.icon.desaturation==0 and b61.alpha==1 and b61.cooldown.clears,"cooldown end restores the button")
local normalClears,chargeClears=b61.cooldown.clears,b61.chargeCooldown.clears
now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
assert(b61.cooldown.clears==normalClears and b61.chargeCooldown.clears==chargeClears,
    "Inactive cooldowns were repeatedly cleared during a spell storm")
actions[61].charges={isActive=false,maxCharges=3,currentCharges=0}
Event("SPELL_UPDATE_CHARGES");now=now+1;RunTimers()
assert(b61.Count.alpha==0,"readable zero charges hide the count")
-- Usable tint and range.
actions[61].usable=false;actions[61].noMana=true
Event("ACTION_USABLE_CHANGED",{{slot=61,usable=false,noMana=true}})
assert(b61.icon.vertex[3]==1 and b61.icon.vertex[1]==.5,"no-mana tint")
assert(rangeEnabled[61],"visible filled slots hold a range check")
local registrations=rangeOn
AB.MarkBar(Bar(2));RunTimers()
assert(rangeOn==registrations,"repaint registered the same range check again")
actions[145]={kind="spell",id=145,texture=145}
assert(S.Set("actionbars","bar6Visibility",1));RunTimers()
assert(rangeEnabled[145],"extended action bar needs range events")
assert(S.Set("actionbars","bar6Visibility",6))
assert(not rangeEnabled[145],"hidden extended bar retained its range check")
Event("ACTION_RANGE_CHECK_UPDATE",61,false,true)
assert(math.abs(b61.icon.vertex[1]-0.8)<.01,"out of range tint")
Event("ACTION_RANGE_CHECK_UPDATE",61,true,true)
assert(b61.icon.vertex[1]==.5,"back in range restores the usable tint")
Event("ACTION_RANGE_CHECK_UPDATE",61,Secret(),true)
assert(b61.icon.vertex[1]==.5,"secret range payload never compared")
-- An owned button should not query usability while range tint covers it;
-- the return edge must read the current answer before repainting.
Event("ACTION_RANGE_CHECK_UPDATE",1,false,true)
calls.rangeGateReads=calls.usableBySlot[1] or 0
actions[1].usable=false
Event("ACTION_USABLE_CHANGED",{{slot=1}})
assert((calls.usableBySlot[1] or 0)==calls.rangeGateReads
    and Button(1,1).button.icon.vertex[1]==AB.style.rr,
    "out-of-range owned action queried hidden usability")
Event("ACTION_RANGE_CHECK_UPDATE",1,true,true)
assert((calls.usableBySlot[1] or 0)==calls.rangeGateReads+1
    and Button(1,1).button.icon.vertex[1]==.4,
    "owned action did not recover unusable tint on range return")
calls.rangeGateReads=calls.usableBySlot[1]
Event("ACTION_RANGE_CHECK_UPDATE",1,true,true)
assert(calls.usableBySlot[1]==calls.rangeGateReads,
    "unchanged range event repeated an owned usability query")
actions[1].usable=true
Event("ACTION_USABLE_CHANGED",{{slot=1,usable=true,noMana=false}})
assert(Button(1,1).button.icon.vertex[1]==1,"owned action did not accept usable payload")
-- Hot events of a visible suite button (instructions, GC stopped): usable
-- reports and range edges repaint its tint, proc glows show and hide. These
-- budgets hold the instructions measured on 2026-10-02 at q11/merge, before
-- the named modes of wave 3, plus 2 %.
do
    local function Usable(on) Event("ACTION_USABLE_CHANGED",{{slot=61,usable=on,noMana=not on}}) end
    Budget("actionbars: a usable report pair",Cost(function() Usable(true);Usable(false) end),461)
    -- Zero-fade visibility gate: visible-case VM 412 -> 430; native work unchanged.
Budget("actionbars: a range edge pair",Cost(function()
        Event("ACTION_RANGE_CHECK_UPDATE",61,false,true);Event("ACTION_RANGE_CHECK_UPDATE",61,true,true)
    end),430)
end
-- Usability follows Blizzard's buttons (ActionButton.lua, Retail and
-- Forever): slot payloads, plus one full re-read when the mount display
-- changes; target changes walk nothing. Suite buttons on slots the payload
-- never named (bar 9: slots 13-24 have no Blizzard button) follow
-- ACTIONBAR_UPDATE_USABLE, which re-reads only those.
do
    local events=M.context.frame.events
    assert(not events.PLAYER_TARGET_CHANGED,"a target change walks every button's usability")
    actions[1].usable=false
    local reads=calls.usableBySlot[1] or 0
    now=now+1;Event("PLAYER_MOUNT_DISPLAY_CHANGED");RunTimers()
    assert(calls.usableBySlot[1]==reads+1 and Button(1,1).button.icon.vertex[1]==.4,
        "a mount display change did not re-read usability")
    actions[1].usable=true
    now=now+1;Event("PLAYER_MOUNT_DISPLAY_CHANGED");RunTimers()
    assert(Button(1,1).button.icon.vertex[1]==1)
    actions[13].usable=false
    local named,unnamed=calls.usableBySlot[1] or 0,calls.usableBySlot[13] or 0
    now=now+1;Event("ACTIONBAR_UPDATE_USABLE");RunTimers()
    assert(calls.usableBySlot[13]==unnamed+1 and Button(9,1).button.icon.vertex[1]==.4,
        "a suite button on a slot ACTION_USABLE_CHANGED never named went stale")
    assert((calls.usableBySlot[1] or 0)==named,"ACTIONBAR_UPDATE_USABLE re-read a slot the payload tracks")
    actions[13].usable=true
    now=now+1;Event("ACTIONBAR_UPDATE_USABLE");RunTimers()
    assert(Button(9,1).button.icon.vertex[1]==1)
end
-- Every flush unit runs isolated: a raising bar paint is reported, the
-- units after it still run, and the bar gets its paint back once.
do
    local info,errors=GetActionInfo,#dispatch.errors
    GetActionInfo=function() GetActionInfo=info;error("paint failed") end
    bindings.MSUFSUITE_BAR9_BUTTON1={"F9"}
    dispatch.expect=true
    AB.MarkBar(Bar(9));AB.Mark("keys");RunTimers()
    dispatch.expect=false
    assert(#dispatch.errors==errors+1 and dispatch.errors[errors+1]:find("paint failed",1,true),
        "a raising bar paint was not reported")
    assert(Button(9,1).button.HotKey.text==S.KeyText("F9"),"a raising bar paint stopped the key texts after it")
    local reads=infoReads
    AB.Mark("state");RunTimers()
    assert(infoReads>reads,"the raising bar paint was not retried")
    bindings.MSUFSUITE_BAR9_BUTTON1={"CTRL-BUTTON4","MOUSEWHEELUP"}
    AB.Mark("keys");RunTimers()
end
local references=AB.Diagnostics.RangeReferences()
assert(references>0)
assert(S.Set("actionbars","bar2Visibility",6))
assert(not rangeEnabled[61] and AB.Diagnostics.RangeReferences()<references,"hidden bars release range checks")
assert(S.Set("actionbars","bar2Visibility",1))
RunTimers()
assert(rangeEnabled[61],"shown bars re-acquire")
-- Proc glows by spell id; secret payloads fall back to a full rescan.
-- The suite plays Blizzard's alert template itself: no entry in the
-- manager's shared table, which Blizzard walks for its own buttons.
overlayed[61]=true
local flyouts=0
for index=1,10 do
    local bar=AB.bars[index]
    if not bar.native and bar.header:IsVisible() then
        for _,rec in ipairs(bar.filled) do
            if actions[rec.slot] and actions[rec.slot].kind=="flyout" then flyouts=flyouts+1 end
        end
    end
end
local reads=infoReads
assert(S.Set("actionbars","bar2HeightPercent",67))
Event("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",61)
assert(infoReads-reads==flyouts,"a proc glow event read action info for spell buttons: "..(infoReads-reads))
local alert=b61.SpellActivationAlert
assert(alert and alert.shown and alert.ProcStartAnim.playing and alert.width==b61.width*1.4,
    "Blizzard spell alert on the matching button")
assert(alert.height==b61.height*1.4 and alert.width> alert.height, "proc glow retained square geometry")
assert(S.Set("actionbars","bar2HeightPercent",50) and alert.height==b61.height*1.4 and alert.width> alert.height,
    "existing proc glow ignored another flat button height")
assert(S.Set("actionbars","bar2HeightPercent",100) and alert.height==b61.height*1.4,
    "existing proc glow did not follow the button height change")
-- A proc glow pair on the Blizzard alert (instructions, GC stopped).
-- Zero-fade visibility gate: visible-case VM 1555 -> 1646; native work unchanged.
Budget("actionbars: a proc glow pair, Blizzard alert",Cost(function()
    Event("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",61);Event("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",61)
end),1646)
assert(not next(alerts),"a suite button entered Blizzard's shared spell alert table")
do
    local allowed=false
    function alert:CanBeAccessedInContext() return allowed end
    function alert:Hide()
        assert(allowed,"hid a restricted Blizzard proc alert")
        Frame.Hide(self)
    end
    overlayed[61]=nil
    Event("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",61)
    assert(alert.shown,"the template should remain inaccessible during the restriction")
    allowed=true
    for _,frame in ipairs(allFrames) do
        if frame.events.ADDON_RESTRICTION_STATE_CHANGED then Fire(frame,"OnEvent","ADDON_RESTRICTION_STATE_CHANGED") end
    end
    assert(not alert.shown and not alert.ProcStartAnim.playing,"the proc alert stayed active after frame access returned")
    alert.CanBeAccessedInContext,alert.Hide=nil,nil
end
overlayed[61]=nil
Event("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",61)
assert(not alert.shown and not alert.ProcStartAnim.playing and not next(alerts))
do
    function alert:CanBeAccessedInContext() return false end
    function alert:SetSize() error("styled a restricted Blizzard proc alert") end
    overlayed[61]=true
    -- Reuse the real proc handler so any attempted widget write is observable.
    local rec61=AB.records[b61]
    AB.Painter.GlowCheck(rec61)
    assert(rec61.glowMode==2 and rec61.glowEdges, "a public proc did not fall back to the pixel glow")
    alert.CanBeAccessedInContext, alert.SetSize=nil,nil
    overlayed[61]=false
    AB.Painter.GlowCheck(rec61)
end
Event("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",Secret());RunTimers()
assert(S.Set("actionbars","procGlow",2))
overlayed[61]=true;Event("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",61)
assert(not alerts[b61] and Button(2,1).glowEdges and Button(2,1).glowEdges[1].shown,"pixel border glow")
-- Zero-fade visibility gate: visible-case VM 1820 -> 1908; native work unchanged.
Budget("actionbars: a proc glow pair, pixel border",Cost(function()
    Event("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",61);Event("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",61)
end),1908)
-- A new highlight color reaches a pixel glow that is already showing.
local highlightColor=c.interactionColor
assert(not c.interactionClassColor and S.Set("actionbars","interactionColor","00ff00"))
local glowEdge=Button(2,1).glowEdges[1]
assert(glowEdge.shown and glowEdge.color[1]==0 and glowEdge.color[2]==1 and glowEdge.color[3]==0,
    "a showing pixel glow kept the old highlight color")
assert(S.Set("actionbars","interactionColor",highlightColor))
overlayed[61]=nil;Event("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",61)
assert(not Button(2,1).glowEdges[1].shown)
assert(S.Set("actionbars","procGlow",3));RunTimers()
assert(not M.context.frame.events.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW
    and not M.context.frame.events.SPELL_ACTIVATION_OVERLAY_GLOW_HIDE,
    "disabled proc glows kept high-frequency spell listeners")
assert(S.Set("actionbars","procGlow",2));RunTimers()
assert(M.context.frame.events.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW,
    "enabling proc glows did not restore their listener")
assert(S.Set("actionbars","rangeColoring",false));RunTimers()
-- Range updates arrive on the context's direct frame (Events.lua SyncOptionalEvents, DIRECT).
assert(not M.context.frame.events.ACTION_RANGE_CHECK_UPDATE and not M.context.directFrame.events.ACTION_RANGE_CHECK_UPDATE
    and AB.Diagnostics.RangeReferences()==0,
    "disabled range coloring kept range checks or its event listener")
assert(S.Set("actionbars","rangeColoring",true));RunTimers()
assert(M.context.directFrame.events.ACTION_RANGE_CHECK_UPDATE and AB.Diagnostics.RangeReferences()>0,
    "enabling range coloring did not restore its listener and checks")
-- Slot changes in combat repaint, park later.
combat=true
actions[62]={kind="spell",id=62,texture=62}
Event("ACTIONBAR_SLOT_CHANGED",62);RunTimers()
assert(Button(2,2).button.icon.texture==62,"slot change repaints in combat")
actions[64]=nil
combat=false
-- Native key presses show the pushed state while there are no reservations.
restoreManualPages=ReleaseManualPages()
ActionButtonDown(2)
assert(Button(1,2).button.state=="PUSHED" and native[#native]=="down2")
ActionButtonUp(2)
assert(Button(1,2).button.state=="NORMAL")
-- The press hooks run inside Blizzard's binding handlers, isolated: an
-- error is reported and never reaches Blizzard's handler.
do
    local button,errors=Button(1,2).button,#dispatch.errors
    button.SetButtonState=function() button.SetButtonState=nil;error("press hook failed") end
    dispatch.expect=true
    ActionButtonDown(2)
    dispatch.expect=false
    assert(#dispatch.errors==errors+1 and dispatch.errors[errors+1]:find("press hook failed",1,true),
        "a raising press hook reached Blizzard's binding handler")
    ActionButtonUp(2)
end
assert(S.SetMany("actionbars",restoreManualPages))
MultiActionButtonDown("MultiBarBottomLeft",1)
assert(b61.state=="PUSHED")
-- Checked state and equipped border.
actions[61].current=true;actions[61].equipped=true
Event("ACTIONBAR_UPDATE_STATE");Event("PLAYER_EQUIPMENT_CHANGED");now=now+1;RunTimers()
assert(b61.checked==true and b61.Border.shown)
assert(S.Set("actionbars","castHighlight",false));RunTimers()
assert(b61.checked==false)

------------------------------------------------------------------ cooldown feedback off
-- Turning the feedback off clears what the duration curves painted.
actions[61].cooldown={isActive=true,isEnabled=true,startTime=now,duration=8,modRate=1}
actions[61].remaining=5
now=now+1;Event("ACTIONBAR_UPDATE_COOLDOWN");RunTimers()
assert(b61.icon.desaturation==1 and b61.alpha==.4 and not b61.cooldown.cooldown,"duration curves paint the feedback")
assert(S.SetMany("actionbars",{desaturateCooldown=false,cooldownAlpha=100}));RunTimers()
assert(b61.icon.desaturation==0 and b61.alpha==1,
    "duration-only path did not clear previous cooldown feedback")

------------------------------------------------------------------ style
assert(Button(2,1).button.icon.unmasked,"square icons drop the template mask")
assert(#Suite.ActionBarLookPresets == 3 or (Suite.ActionBarLookPresets[1]
    and Suite.ActionBarLookPresets[2] and Suite.ActionBarLookPresets[3]),
    "Action Bar Blue, Dark and Forever looks are missing")
assert(S.Config("actionbars").look == 5 and S.Config("actionbars").borderColor == "333333",
    "new Retail Action Bars did not use Clean Modern")
assert(Button(2,1).borderEdges[1].shown
    and math.abs(Button(2,1).borderEdges[1].color[1] - 51 / 255) < .01)
assert(S.SetMany("actionbars",{borderClassColor=true,highlightStyle=2,pushedStyle=4,iconZoom=10}))
local style=Button(2,1)
assert(math.abs(style.borderEdges[1].color[1]-.78)<.01 and style.button.HighlightTexture.color and style.button.PushedTexture.alpha==0)
assert(style.button.icon.coords[1]==.1)
assert(S.Set("actionbars","highlightStyle",3))
assert(style.button.HighlightTexture.atlas=="UI-HUD-ActionBar-IconFrame-Mouseover","Blizzard style restores the template art")
assert(S.SetMany("actionbars",{fontOutline=2,fontRendering=2,fontShadow=true,
    fontShadowOpacity=75,fontShadowDistance=2}))
assert(style.button.Count.font[3]=="THICKOUTLINE,MONOCHROME"
    and style.button.Count.shadowColor[4]==0.75 and style.button.Count.shadowOffset[1]==2,
    "Action Bar text effects did not apply")
assert(S.Set("actionbars","fontRendering",3))
assert(style.button.Count.font[3]=="OUTLINE,SLUG" and style.button.Count.shadowColor[4]==0,
    "Action Bar Slug retained a shadow")
do
    local legacy = { countFontOverride=true, fontRendering=2, fontShadow=true, fontShadowDistance=2, fontShadowOpacity=75 }
    for _, key in ipairs({"keybindFont","macroFont","countFont","cooldownFont"}) do
        local rules=Suite.SuiteCatalog.actionbars.rules
        assert(rules[key.."Rendering"].enableKey==key.."Override" and rules[key.."Rendering"].default==1)
        assert(rules[key.."Shadow"].requiresChoice.key==key.."Rendering")
        assert(rules[key.."ShadowDistance"].enableKey==key.."Shadow")
    end
    Suite.SuiteCatalog.actionbars.prepareConfig(legacy)
    assert(legacy.countFontRendering==2 and legacy.countFontShadow and legacy.countFontShadowDistance==2
        and legacy.countFontShadowOpacity==75, "a saved count face lost the bar's previous text effects")
    legacy.countFontShadow=false
    legacy.macroFontOverride, legacy.fontRendering=true, nil
    Suite.SuiteCatalog.actionbars.prepareConfig(legacy)
    assert(legacy.countFontShadow==false and legacy.macroFontRendering==3, "a saved override or legacy Slug default was lost")
    local button=style.button
    local count=button.Count
    assert(S.SetMany("actionbars",{countFontOverride=true,countFontOutline=3,countFontRendering=2,
        countFontShadow=true,countFontShadowOpacity=60,countFontShadowDistance=2,countColor="00ff00"}))
    assert(count.font[3]=="MONOCHROME" and count.shadowColor[4]==.6 and count.shadowOffset[1]==2
        and count.textColor[1]==0 and count.textColor[2]==1 and button.Name.font[3]=="OUTLINE,SLUG")
    assert(S.Set("actionbars","countFontRendering",3))
    assert(count.font[3]=="SLUG" and count.shadowColor[4]==0 and count.shadowOffset[1]==0)
    assert(S.SetMany("actionbars",{countFontOverride=false,countColor=Suite.SuiteCatalog.actionbars.rules.countColor.default}))
    assert(count.font[3]=="OUTLINE,SLUG" and c.countFontShadow==true, "restoring inheritance lost the saved override")
end
assert(Button(2,1).button.cooldown.hideNumbers==false and Button(2,1).button.chargeCooldown.hideNumbers==false)
assert(S.Set("actionbars","cooldownNumbers",false))
assert(Button(2,1).button.cooldown.hideNumbers==true and Button(2,1).button.chargeCooldown.hideNumbers==true)

-- The manual size chosen in Menu2 paints both countdowns immediately;
-- explicitly re-enabling fit restores the button-size cap.
do
    local before={bar1Size=c.bar1Size,bar1CooldownSize=c.bar1CooldownSize,bar1CooldownAutoSize=c.bar1CooldownAutoSize}
    assert(S.SetMany("actionbars",{bar1Size=40,bar1CooldownSize=18,bar1CooldownAutoSize=false}))
    local button=Button(1,1).button
    assert(button.cooldown:GetCountdownFontString().font[2]==18
        and button.chargeCooldown:GetCountdownFontString().font[2]==18,
        "manual main-bar cooldown size did not reach main and charge countdowns")
    assert(S.Set("actionbars","bar1CooldownAutoSize",true))
    assert(button.cooldown:GetCountdownFontString().font[2]==16
        and button.chargeCooldown:GetCountdownFontString().font[2]==16,
        "explicit auto fit did not restore the button-size cap")
    assert(S.SetMany("actionbars",before))
end

-- Explicit anchors and independent offsets affect text only; the cooldown
-- clamp responds to actual button size, including charge countdowns.

do
    assert(S.SetMany("actionbars", { bar2Size=16, bar2CooldownSize=30, bar2CooldownPoint=3,
        bar2CooldownX=4, bar2CooldownY=-5, bar2KeybindPoint=8, bar2KeybindX=7 }))
    local button=Button(2,1).button
    local text=button.cooldown:GetCountdownFontString()
    assert(text.font[2]==6 and text.points[1][1]=="TOP" and text.points[1][4]==4 and text.points[1][5]==-5,
        "cooldown anchor/offset or small-button clamp failed")
    assert(button.chargeCooldown:GetCountdownFontString().font[2]==6,"charge countdown escaped clamp")
    local keyText=Button(2,1).owned and not Button(2,1).native and button.HotKey or Button(2,1).keyText
    assert(keyText.points[1][1]=="BOTTOMLEFT" and keyText.points[1][4]==7,
        "independent keybind anchor failed")
    assert(S.SetMany("actionbars", { bar2CooldownAutoSize=false }))
    assert(text.font[2]==30,"explicit font size was not restored when auto fit was off")
    -- A font file that loaded after its first use keeps its path: S.FontRevision moves (Core/FontBridge.lua).
    local drawn=text.font
    M:Refresh()
    assert(text.font==drawn,"an unchanged refresh wrote a font")
    S.FontRevision=S.FontRevision+1
    M:Refresh();RunTimers()
    assert(text.font~=drawn and text.font[1]==drawn[1],"the bar texts were not drawn again once their font had loaded")
    assert(S.SetMany("actionbars", { bar2Size=40, bar2CooldownAutoSize=true, bar2CooldownPoint=1,
        bar2CooldownX=0, bar2CooldownY=0, bar2KeybindPoint=1, bar2KeybindX=0 }))
    local old=c.bar2Visibility
    assert(S.ToggleActionBar(2) and c.bar2Visibility==6 and c.bar2ResumeVisibility==old)
    assert(S.ToggleActionBar(2) and c.bar2Visibility==old,"bar toggle lost resume mode")
    -- Under a shared Never the key shows its own bar and leaves the shared rule alone.
    assert(S.SetMany("actionbars",{globalVisibility=6,bar2UseGlobalVisibility=true,bar3UseGlobalVisibility=true}))
    assert(Bar(2).visDriver=="hide" and S.ToggleActionBar(2) and Bar(2).visDriver~="hide" and c.bar2Visibility==old,
        "the toggle key did not show a bar hidden by the shared rule")
    assert(c.globalVisibility==6 and c.bar3UseGlobalVisibility and Bar(3).visDriver=="hide","the toggle key reached another bar")
    assert(S.ToggleActionBar(2) and Bar(2).visDriver=="hide" and S.ToggleActionBar(2) and c.bar2Visibility==old)
    assert(S.SetMany("actionbars",{globalVisibility=4,bar3UseGlobalVisibility=false}))
    combat=true
    assert(not S.ToggleActionBar(2) and c.bar2Visibility==old,"bar toggle changed protected state in combat")
    assert(printed[#printed] and printed[#printed]:find("Action bar 2 switches when combat ends.",1,true),
        "a bar toggle pressed in combat was silent")
    combat=false;Broadcast("PLAYER_REGEN_ENABLED")
    assert(c.bar2Visibility==6 and c.bar2ResumeVisibility==old,"a bar toggle pressed in combat never switched the bar")
    -- Pressed twice in combat, the second press cancels the first.
    combat=true
    S.ToggleActionBar(2);S.ToggleActionBar(2)
    assert(printed[#printed]:find("Action bar 2 stays as it is.",1,true),"a cancelled bar toggle was silent")
    combat=false;Broadcast("PLAYER_REGEN_ENABLED")
    assert(c.bar2Visibility==6,"a cancelled bar toggle still switched the bar")
    assert(S.ToggleActionBar(2) and c.bar2Visibility==old,"bar toggle lost resume mode after combat")
    local driver=AB.PageDriver({pageFriendly=3,pageHostile=4})
    assert(driver:find("[help] 3; [harm] 4;",1,true) and driver:find("[vehicleui]",1,true)==1)
    assert(AB.CustomPaging({pageFriendly=1}),"target paging did not route native key commands")
end

-- Static ornaments and custom feedback reuse native state/geometry.
do
    assert(S.SetMany("actionbars",{bar1LeftEndcap=2,bar1RightEndcap=3,bar1LeftEndcapSize=42,
        bar1LeftEndcapX=-7,bar1Background=true,bar1BackgroundPaddingX=9,bar1BackgroundPaddingY=3,
        bar1BackgroundX=5,bar1BackgroundBorder=2,buttonShape=2,borderArt=2}))
    local rec=Button(1,1)
    assert(Bar(1).LeftEndcap.width==42 and Bar(1).RightEndcap.pieces[4].shown,"independent endcaps not laid out")
    assert(Bar(1).background.points[1][4]==-4 and Bar(1).background.points[1][5]==3,"axis background geometry incorrect")
    assert(rec.shapeMask and rec.button.icon.mask==rec.shapeMask and rec.button.cooldown.swipeTexture:find("TempPortraitAlphaMask",1,true))
    assert(rec.borderArt.shown and rec.edgeHost:GetFrameLevel()>rec.button.cooldown:GetFrameLevel())
    AB.SetPushed(rec,true);assert(rec.stateArt.shown,"pressed textured frame missing")
    AB.SetPushed(rec,false);assert(not rec.stateArt.shown)
    -- Endcaps and the bar background border wear the resolved border color
    -- (the class color with "Class-colored border"), placed once per layout.
    assert(S.Set("actionbars","borderClassColor",true))
    local piece,edge=Bar(1).RightEndcap.pieces[1],Bar(1).backgroundEdges[1]
    assert(math.abs(piece.color[1]-.78)<.01 and math.abs(edge.color[1]-.78)<.01,
        "endcaps or the bar background border ignored the class-colored border")
    assert(S.Set("actionbars","borderClassColor",false) and math.abs(piece.color[1]-AB.style.br)<.01,
        "endcaps kept the class color")
    do
        local placeEdges,placed=S.PlaceEdges,0
        S.PlaceEdges=function(set,...) if set==Bar(1).backgroundEdges then placed=placed+1 end;return placeEdges(set,...) end
        assert(S.Set("actionbars","bar1BackgroundBorder",3))
        S.PlaceEdges=placeEdges
        assert(placed==1,"a background border tick placed its edges "..placed.." times")
    end
    assert(S.SetMany("actionbars",{bar1LeftEndcap=4,bar1RightEndcap=4}))
    for side,atlas in pairs({Left="ui-hud-actionbar-gryphon-left",Right="ui-hud-actionbar-gryphon-right"}) do
        local cap=Bar(1)[side.."Endcap"]
        assert(cap.pieces[1].shown and cap.pieces[1].atlas==atlas,"native gryphon art missing")
        assert(not cap.pieces[2].shown and not cap.pieces[4].shown,"geometric pieces leaked behind gryphon")
        assert(math.abs(cap.pieces[1].width/cap.pieces[1].height-104.5/98)<.001,"gryphon art stretched")
    end
    assert(S.SetMany("actionbars",{bar1LeftEndcap=2,bar1RightEndcap=3}))
    assert(Bar(1).RightEndcap.pieces[4].shown,"switching from gryphons lost chevrons")
    -- Round buttons: a ring for the mouseover border and for the pixel glow.
    local highlightBefore=c.highlightStyle
    assert(S.SetMany("actionbars",{highlightStyle=1,procGlow=2}))
    assert(rec.hoverRing and rec.hoverRing.shown and rec.hoverRing.layer=="HIGHLIGHT" and not rec.hoverEdges[1].shown,
        "a round button kept a square mouseover border")
    overlayed[1001]=true;Event("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",1001)
    assert(rec.glowRing and rec.glowRing.shown and not (rec.glowEdges and rec.glowEdges[1].shown),
        "a round button kept a square pixel glow")
    overlayed[1001]=nil;Event("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",1001)
    assert(not rec.glowRing.shown,"the round pixel glow stayed")
    assert(S.Set("actionbars","highlightStyle",highlightBefore))
    AB.SetPushed(rec,true)
    assert(rec.stateArt.shown,"pressed frame missing before style switch")
    assert(S.SetMany("actionbars",{buttonShape=1,borderArt=1,bar1LeftEndcap=1,bar1RightEndcap=1}))
    assert(not rec.hoverRing.shown,"a square button kept the round mouseover border")
    assert(not rec.stateArt.shown,"old textured state survived style switch")
    assert(S.Set("actionbars","buttonShape",2))
    assert(rec.stateArt.shown,"restored textured style lost the pressed state")
    AB.SetPushed(rec,false)
    assert(not rec.stateArt.shown,"released button kept the restored pressed state")
    assert(S.Set("actionbars","buttonShape",1))
    -- The spellbook of Retail and Forever: Blizzard_PlayerSpells'
    -- PlayerSpellsFrame.SpellBookFrame (the addon loads on demand).
    PlayerSpellsFrame=NewFrame("Frame",nil,UIParent)
    PlayerSpellsFrame.SpellBookFrame=NewFrame("Frame",nil,PlayerSpellsFrame)
    PlayerSpellsFrame.SpellBookFrame:Show();PlayerSpellsFrame:Hide()
    local neverBefore=c.bar6Visibility
    assert(S.Set("actionbars","showOnPanels",true) and not AB.panelsOpen,"hidden spellbook parent revealed bars")
    assert(S.Set("actionbars","bar6Visibility",6))
    PlayerSpellsFrame:Show()
    -- The reveal follows the implicit hides and leaves Never bars hidden.
    assert(AB.panelsOpen and Bar(1).visDriver:find("[petbattle][vehicleui] hide; [nocombat] show; ",1,true)==1,
        "spellbook reveal missing or ahead of the vehicle and pet battle hides: "..Bar(1).visDriver)
    assert(Bar(6).visDriver=="hide" and not Bar(6).header.shown,"the spellbook reveal showed a Never bar")
    conditions.vehicleui=true;Drivers()
    assert(not Bar(1).header.shown,"the spellbook reveal showed bar 1 over the vehicle UI")
    conditions.vehicleui=nil;conditions.petbattle=true;Drivers()
    assert(not Bar(1).header.shown and not Bar(2).header.shown,"the spellbook reveal showed bars over a pet battle")
    conditions.petbattle=nil;Drivers()
    -- Closed in combat: the reveal waits for combat to end, then drops.
    combat=true
    PlayerSpellsFrame:Hide()
    assert(AB.panelsOpen and AB.panelPending,"harness: a spellbook closed in combat parks the reveal")
    combat=false;Event("PLAYER_REGEN_ENABLED");RunTimers()
    assert(not AB.panelsOpen and not AB.panelPending and not Bar(1).visDriver:find("[nocombat] show;",1,true)
        and Bar(5).header.attrs.gridmask==0,"the spellbook reveal outlived combat")
    assert(S.Set("actionbars","showOnPanels",false) and S.Set("actionbars","bar6Visibility",neverBefore))
    PlayerSpellsFrame=nil
    assert(S.Set("actionbars","pageArrows",true))
    local arrows=assert(Bar(1).pageArrows,"page arrows did not appear beside bar 1")
    local pager=MainBar.ActionBarPageNumber
    assert(arrows.shown and arrows.buttons[1]:GetAttribute("type")=="click"
        and arrows.buttons[1]:GetAttribute("clickbutton")==pager.UpButton
        and arrows.buttons[2]:GetAttribute("clickbutton")==pager.DownButton,"arrows must route to native page actions")
    assert(arrows.buttons[1].normalAtlas=="ui-hud-actionbar-pageuparrow-up"
        and arrows.buttons[2].highlightAtlas=="ui-hud-actionbar-pagedownarrow-mouseover",
        "page arrows must wear Blizzard's page arrow atlases, not font glyphs")
    -- SecureActionButton_OnClick (Blizzard_FrameXML/SecureTemplates.lua): an
    -- addon's secure button acts on the press while its useOnKeyDown (default:
    -- the ActionButtonUseKeyDown CVar, on here) is set, else on the release;
    -- the "click" action then clicks its clickbutton. Only the registered
    -- click kinds ever arrive.
    local function HardwareClick(frame)
        local keydown=frame.attrs.useOnKeyDown
        if keydown==nil then keydown=cvars.ActionButtonUseKeyDown==true end
        for _,kind in ipairs(frame.clickTypes or {}) do
            local down=kind:find("Down",1,true)~=nil
            if (down and keydown) or (not down and not keydown) then
                if frame.attrs.type=="click" then frame.attrs.clickbutton:Click("LeftButton") end
                return
            end
        end
    end
    HardwareClick(arrows.buttons[1]);HardwareClick(arrows.buttons[2])
    assert(pageClicks[1]=="up" and pageClicks[2]=="down","a page arrow click never reached Blizzard's page button")
    assert(S.Set("actionbars","pageArrows",false) and not arrows.shown)
    -- Recommendation ring: Blizzard's candidates are its own (hidden) buttons,
    -- so a suite button matches the spell its paint cached.
    assert(c.assistStyle==2,"the recommendation default does not cover bar 1")
    Recommend(1001)
    assert(rec.assist and rec.assist.shown and rec.assist.ring.shown and not rec.assist.fill.shown,
        "the ring missed bar 1's recommended spell")
    assert(S.Set("actionbars","assistStyle",4) and rec.assist.ring.shown and rec.assist.fill.shown)
    Recommend(nil);assert(S.Set("actionbars","assistStyle",1));Recommend(1001)
    assert(S.Set("actionbars","assistStyle",4) and rec.assist.shown,"the cached recommendation was omitted on a style change")
    -- A slider tick of an unrelated setting re-reads no action for the rings.
    local reads=infoReads
    assert(S.Set("actionbars","bar3Alpha",60) and infoReads==reads,"an unrelated setting re-read every action for the rings")
    Recommend(1002)
    assert(not rec.assist.shown and Button(1,2).assist.shown,"native recommendation change did not move feedback")
    -- A recommendation change only moves which rings show: no ring is laid
    -- out or colored again while its look stays the same.
    do
        local rings,writes={rec.assist,Button(1,2).assist},0
        for _,holder in ipairs(rings) do
            for _,name in ipairs({"SetSize","SetPoint","ClearAllPoints"}) do
                local real=getmetatable(holder).__index[name]
                holder[name]=function(...) writes=writes+1;return real(...) end
            end
            local real=getmetatable(holder.ring).__index.SetVertexColor
            holder.ring.SetVertexColor=function(...) writes=writes+1;return real(...) end
        end
        for i=1,6 do Recommend(i%2==1 and 1001 or 1002) end
        assert(writes==0,"a recommendation change laid the rings out again ("..writes.." writes)")
        assert(not rec.assist.shown and Button(1,2).assist.shown,"the last recommendation is not shown")
        assert(S.Set("actionbars","assistX",3) and writes>0,"a ring setting did not lay the ring out")
        assert(S.Set("actionbars","assistX",0))
        for _,holder in ipairs(rings) do
            holder.SetSize,holder.SetPoint,holder.ClearAllPoints,holder.ring.SetVertexColor=nil,nil,nil,nil
        end
    end
    -- A released page remains reachable in combat; the ring follows its spell.
    local bar9Visibility=c.bar9Visibility
    assert(S.Set("actionbars","bar9Visibility",AB.ENUM.VISIBILITY.NEVER))
    combat=true
    conditions["bar:2"]=true;barPage=2;Drivers();RunDue()
    assert(Button(1,2).slot==14 and not Button(1,2).assist.shown,"the ring stayed on a button whose page changed")
    conditions["bar:2"]=nil;barPage=1;Drivers();RunDue()
    assert(Button(1,2).assist.shown,"the ring did not come back with the page")
    combat=false
    assert(S.Set("actionbars","bar9Visibility",bar9Visibility))
    assert(S.Set("actionbars","assistStyle",1) and not Button(1,2).assist.shown,"custom feedback lingered after native style restored")
    Recommend(nil)
end

------------------------------------------------------------------ keybind export
-- The cooldown manager's icons show the key of the suite button that
-- presses a spell: bar order first, then bar 1's form pages.
local spellSlots={}
C_ActionBar.FindSpellActionButtons=function(spell) return spellSlots[spell] or {} end
spellSlots[1001]={1}
spellSlots[61]={61}
spellSlots[2013]={13}
spellSlots[2110]={110}
spellSlots[2075]={75}
spellSlots[2076]={62,75}
spellSlots[3000]={}
bindings.MSUFSUITE_BAR10_BUTTON2={"CTRL-SPACE"}
assert(S.ActionBarsBindingForSpell(1001)=="1" and S.ActionBarsBindingForSpell(61)=="S1","native command keys")
do
    local visited, context = {}, {}
    local function Visit(button, passed) assert(passed==context);visited[button]=true end
    assert(S.ForEachActionBarButtonForSpell(1001,Visit,context)==1 and visited[Button(1,1).button],"public spell visitor missed current action button")
    combat=true;assert(S.ForEachActionBarButtonForSpell(1001,Visit,context)==0);combat=false
    assert(S.ForEachActionBarButtonForSpell("secret",Visit,context)==0,"spell visitor accepted non-public ID")
end
-- Retail's clear-outfit button uses the same spell as Forever, without an exported spell constant.
do
    local old = GameTooltip.SetSpellByID
    local spell
    GameTooltip.SetSpellByID = function(_, id) spell = id end
    local action = { kind = "outfit", id = 0 }
    local tile = { name = { SetText = function(self, text) self.text = text end }, cooldown = { Clear = function() end } }
    assert(AB.VirtualPaint.Preview(action, tile, {}) == 1247917 + 400, "clear outfit preview uses an invalid spell")
    assert(tile.name.text == nil, "the preview named an outfit by an icon ID")
    AB.VirtualPaint.Preview({ kind = "spell", id = 4001 }, tile, {})
    assert(tile.name.text == nil, "the preview named a spell by an icon ID")
    local rec, set = Button(10, 3), AB.Virtual.SetSnapshotSpell
    assert(set(3, false, 4001))
    RunTimers()
    assert(rec.button.icon.texture == 4401 and rec.button.Name.text == nil, "bar 10 named a spell by an icon ID")
    assert(set(3, 4001, false))
    GetMacroInfo, GetMacroIndexByName = function() return "Burst", 4321 end, function() return 1 end
    GetMacroSpell = function() end
    AB.VirtualPaint.Preview({ kind = "macro", id = "Burst" }, tile, {})
    assert(tile.name.text == "Burst", "the preview lost a macro's name")
    GetMacroInfo, GetMacroIndexByName, GetMacroSpell = nil, nil, nil
    AB.VirtualPaint.Tooltip({ virtualAction = action })
    assert(spell == 1247917, "clear outfit tooltip uses an invalid spell")
    GameTooltip.SetSpellByID = old
end
assert(S.ActionBarsBindingForSpell(2013)=="CM4","bar 9 presses slots 13-24")
assert(S.ActionBarsBindingForSpell(2110)=="2","page 10 belongs to bar 1's form")
do
    local rec=Button(10,2)
    local oldCursor,oldClear=GetCursorInfo,ClearCursor
    local held=4001
    GetCursorInfo=function() if held then return "spell",1,0,held end end
    ClearCursor=function() held=nil end
    rec.button:GetScript("OnReceiveDrag")(rec.button)
    assert(held==nil and rec.button.attrs.spell==4001)
    local oldPickup=C_Spell.PickupSpell
    held=4004
    C_Spell.PickupSpell=function() end
    rec.button:GetScript("OnReceiveDrag")(rec.button)
    assert(held==4004 and rec.button.attrs.spell==4001, "failed swap lost a cursor action or the occupied slot")
    C_Spell.PickupSpell=function(id) held=id==4004 and id or nil end
    rec.button:GetScript("OnReceiveDrag")(rec.button)
    assert(held==4004 and rec.button.attrs.spell==4001, "native cursor cancellation lost the incoming action")
    held=4001
    C_Spell.PickupSpell=function() error("duplicate action pickup") end
    rec.button:GetScript("OnReceiveDrag")(rec.button)
    assert(held==4001 and rec.button.attrs.spell==4001, "identical drop changed the slot or cursor")
    C_Spell.PickupSpell=function(id) held=id end
    held=4004
    rec.button:GetScript("PreClick")(rec.button,"Keybind",false)
    assert(held==4004 and rec.button.attrs.spell==4001,"a keybind attempted to place the cursor action")
    rec.button:GetScript("PreClick")(rec.button,"LeftButton",false)
    assert(held==4001 and rec.button.attrs.spell==4004 and rec.button.attrs.independentdrop,
        "click placement failed to exchange actions and suppress its cast")
    rec.button:GetScript("PostClick")(rec.button)
    assert(not rec.button.attrs.independentdrop,"click placement disabled later casts")
    local priorBindings=triggered[BINDINGS_EVENT] or 0
    assert(AB.Virtual.SetSnapshotSpell(2,4004,4001))
    assert((triggered[BINDINGS_EVENT] or 0)>priorBindings,"independent reassignment left stale CDM keys")
    C_Spell.PickupSpell=oldPickup
    GetCursorInfo,ClearCursor=oldCursor,oldClear
    assert(rec.button.attrs.type=="spell" and rec.button.attrs.spell==4001 and not rec.button.attrs.action,
        "independent spell was not assigned as a secure spell")
    assert(S.ActionBarsBindingForSpell(4001)=="CSpc","independent spell key needs no native slot")
    RunDue()
    local duration=C_Spell.GetSpellCooldownDuration
    local directReads=0
    C_Spell.GetSpellCooldownDuration=function(...)
        directReads=directReads+1
        return duration(...)
    end
    Fire(rec.button.cooldown,"OnCooldownDone")
    C_Spell.GetSpellCooldownDuration=duration
    assert(directReads>0,"cooldown completion fell back to a native slot")
    conditions["bonusbar:4"]=true
    Drivers()
    assert(Button(1,2).button.attrs.action==110 and rec.button.attrs.spell==4001,
        "entering the form changed the independent bar")
    conditions["bonusbar:4"]=nil
    Drivers()
    assert(Button(1,2).button.attrs.action==2 and rec.button.attrs.spell==4001,
        "leaving the form changed the independent bar")
    combat=true
    specID=105
    Broadcast("PLAYER_SPECIALIZATION_CHANGED","player")
    assert(rec.button.attrs.spell==4001 and AB.Virtual.SnapshotSpell(2)==nil,"combat swap wrote stale or protected data")
    combat=false
    Broadcast("PLAYER_REGEN_ENABLED")
    assert(not rec.virtualAction and not rec.button.attrs.spell,"another spec saw the independent spell")
    specID=102
    Broadcast("PLAYER_SPECIALIZATION_CHANGED","player")
    assert(rec.button.attrs.spell==4001,"original spec lost its independent spell")
    assert(AB.Virtual.SetSnapshotSpell(2,4001,false),"independent spell clear refused its matching assignment")

    -- Forever has one class specialization and two native talent groups.
    local context=AB.M.context
    AB.Virtual.Stop(context)
    Suite.Client.isForever=true
    specGroup=1
    AB.Virtual.Start(context)
    assert(AB.Virtual.SetSnapshotSpell(2,false,4002),"first talent group could not store an action")
    specGroup=2
    Broadcast("ACTIVE_COMBAT_CONFIG_CHANGED",2)
    assert(AB.Virtual.SnapshotSpell(2)==false and not rec.button.attrs.spell,"Forever talent groups shared assignments")
    assert(AB.Virtual.SetSnapshotSpell(2,false,4003))
    specGroup=1
    Broadcast("ACTIVE_COMBAT_CONFIG_CHANGED",1)
    assert(rec.button.attrs.spell==4002,"switching back to the first Forever group did not restore its own action")
    AB.Virtual.Stop(context)
    Suite.Client.isForever=false
    AB.Virtual.Start(context)
    assert(not rec.button.attrs.spell,"Forever assignments leaked into the Retail specialization fixture")
end
-- Equipment set IDs start at zero, and the secure binding uses the current name.
do
    local setName = "Raid"
    local oldEquipment, oldCursor, oldClear = C_EquipmentSet, GetCursorInfo, ClearCursor
    C_EquipmentSet = {
        GetEquipmentSetIDs = function() return setName and { 0 } or {} end,
        GetEquipmentSetInfo = function(id) if setName and id == 0 then return setName, 134400, 0, false end end,
        GetEquipmentSetID = function(name) if name == setName then return 0 end end,
    }
    local held
    GetCursorInfo = function() if held ~= nil then return "equipmentset", held end end
    ClearCursor = function() held = nil end
    local rec = Button(10, 2)
    held = "Raid"
    rec.button:GetScript("OnReceiveDrag")(rec.button)
    assert(held == nil and rec.button.attrs.type == "equipmentset" and rec.button.attrs.equipmentset == "Raid",
        "the free bar rejected the first native set ID")
    setName = "Raid B"
    Broadcast("EQUIPMENT_SETS_CHANGED")
    assert(rec.button.attrs.equipmentset == "Raid B", "renaming a set left a stale secure action")

    specID = 105
    Broadcast("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(not rec.button.attrs.equipmentset, "equipment shortcut leaked to another spec")
    held = 0
    rec.button:GetScript("OnReceiveDrag")(rec.button)
    assert(held == nil and rec.button.attrs.equipmentset == "Raid B", "a numeric equipment cursor was rejected")
    setName, combat = nil, true
    Broadcast("EQUIPMENT_SETS_CHANGED")
    assert(rec.button.attrs.equipmentset == "Raid B", "deleting a set wrote protected attributes in combat")
    combat = false
    Broadcast("PLAYER_REGEN_ENABLED")
    assert(not rec.button.attrs.equipmentset and not rec.virtualAction, "deleted set left a stale free-bar button")
    setName, specID = "New set", 102
    Broadcast("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(not rec.button.attrs.equipmentset, "a recycled ID replaced a deleted set on an inactive spec")
    C_EquipmentSet, GetCursorInfo, ClearCursor = oldEquipment, oldCursor, oldClear
end
-- Bar 10 saves a macro by name: a deleted or renamed one frees its button until the name is back.
do
    local rec, oldCursor, oldClear = Button(10, 2), GetCursorInfo, ClearCursor
    local macros, held = { "Burst" }, { "macro", 1 }
    local function Changed(index, name) macros[index] = name; Broadcast("UPDATE_MACROS") end
    local function Drop() rec.button:GetScript("OnReceiveDrag")(rec.button) end
    GetMacroInfo = function(index) return macros[index], 4321 end
    GetMacroIndexByName = function(name)
        for index, known in pairs(macros) do if known == name then return index end end
        return 0
    end
    GetMacroSpell = function() end
    PickupMacro = function(index) held = { "macro", index } end
    GetCursorInfo = function()
        if held and held[1] == "spell" then return "spell", 1, 0, held[2] end
        if held then return held[1], held[2] end
    end
    ClearCursor = function() held = nil end
    Drop()
    assert(held == nil and rec.button.attrs.type == "macro" and rec.button.attrs.macro == 1, "the free bar rejected a macro")
    Changed(1, nil)
    assert(rec.button.attrs.type == "none" and rec.button.attrs.independentfilled == false and not rec.virtualAction,
        "a deleted macro still occupies its bar 10 button")
    Changed(3, "Burst")
    assert(rec.button.attrs.macro == 3 and rec.button.attrs.independentfilled == true, "a macro that came back lost its button")
    Changed(3, "Renamed")
    held = { "spell", 4005 }
    Drop()
    assert(held == nil and rec.button.attrs.type == "spell" and rec.button.attrs.spell == 4005,
        "a renamed macro blocked the next drop on its button")
    AB.Virtual.Stop(AB.M.context)
    AB.Virtual.Start(AB.M.context)
    assert(rec.button.attrs.spell == 4005, "a restart brought the missing macro back")
    assert(AB.Virtual.SetSnapshotSpell(2, 4005, false))
    GetMacroInfo, GetMacroIndexByName, GetMacroSpell, PickupMacro = nil, nil, nil, nil
    GetCursorInfo, ClearCursor = oldCursor, oldClear
end
-- Bar 10 has no slots, so its range colors need the client's per-spell check for what each button shows now.
do
    local spell, macro, twin, set = Button(10, 2), Button(10, 3), Button(10, 4), AB.Virtual.SetSnapshotSpell
    local inRange, outside = C_Spell.IsSpellInRange, {}
    C_Spell.IsSpellInRange = function(id) return not outside[id] end
    GetMacroInfo, GetMacroIndexByName = function() return "Burst", 4321 end, function() return 1 end
    GetMacroSpell = function() return 4007 end
    local function Walk(id, out)
        outside[id] = out
        if spellRanges[id] then Event("SPELL_RANGE_CHECK_UPDATE", id, not out, true) end
    end
    local function Red(rec) return rec.outOfRange == true and rec.button.icon.vertex[2] == AB.style.rg end
    assert(set(2, false, 4006) and set(4, false, 4006) and AB.Virtual.SetFlyout(macro, "Burst"))
    RunTimers()
    assert(not Red(spell) and not Red(macro) and AB.style.rg ~= 1)
    Walk(4006, true)
    Walk(4007, true)
    assert(Red(spell) and Red(twin) and Red(macro), "bar 10 missed its target leaving the range of a spell or a macro")
    Walk(4006, nil)
    assert(not Red(spell) and Red(macro), "bar 10 kept the range color of a target back in range")
    assert(set(4, 4006, false))
    RunTimers()
    assert(spellRanges[4006], "clearing one of two buttons ended the other one's range check")
    spellOverrides[4006] = 4008
    Event("SPELL_UPDATE_ICON")
    RunTimers()
    assert(spellRanges[4008] and not spellRanges[4006], "the range check did not follow the spell's override")
    AB.StopDispatcher()
    assert(not next(spellRanges), "stopped bars kept a range check")
    AB.StartDispatcher()
    RunTimers()
    assert(spellRanges[4008] and spellRanges[4007])
    assert(S.Set("actionbars", "rangeColoring", false))
    RunTimers()
    assert(not next(spellRanges), "disabled range coloring kept a spell's range check")
    assert(S.Set("actionbars", "rangeColoring", true))
    RunTimers()
    Bar(10).header:Hide()
    assert(not next(spellRanges), "a hidden bar 10 kept its range checks")
    Bar(10).header:Show()
    assert(set(2, 4006, false) and AB.Virtual.SetFlyout(macro, nil))
    RunTimers()
    assert(not next(spellRanges), "an emptied button kept its range check")
    spellOverrides[4006], C_Spell.IsSpellInRange = nil, inRange
    GetMacroInfo, GetMacroIndexByName, GetMacroSpell = nil, nil, nil
end
bindings.ACTIONBUTTON3={"3"}
assert(S.ActionBarsBindingForSpell(2075)=="3","form pages take bar 1's keys")
assert(S.ActionBarsBindingForSpell(2076)=="3","an unbound bar slot falls back to a form page key")
assert(S.ActionBarsBindingForSpell(3000)=="","a spell on no button has no key")
c.disableFormPaging=true
assert(S.ActionBarsBindingForSpell(2075)=="","bar 1 never pages to forms with the opt-out")
c.disableFormPaging=false
c.disableMoonkinPaging=true
assert(S.ActionBarsBindingForSpell(2110)=="" and S.ActionBarsBindingForSpell(2075)=="3",
    "the Moonkin opt-out drops page 10's keys and keeps the other form pages'")
c.disableMoonkinPaging=false
assert(S.ActionBarsBindingForSpell(2110)=="2","page 10 lost bar 1's key after the Moonkin opt-out")
do
    local class, paging = UnitClass, c.bar1Paging
    UnitClass = function() return "Mage", "MAGE" end
    assert(S.ActionBarsBindingForSpell(2075)=="" and S.ActionBarsBindingForSpell(2110)=="",
        "old slots on unreachable form pages acquired main bar keys")
    assert(S.ActionBarsBindingForItem(2300, false, { [75] = 2300 })=="", "unreachable item got a form key")
    assert(S.Set("actionbars", "bar1Paging", "[help] 7"))
    RunTimers()
    assert(S.ActionBarsBindingForSpell(2075)=="3" and S.ActionBarsBindingForSpell(2110)=="",
        "explicit paging must retain only the requested page")
    UnitClass = class
    assert(S.Set("actionbars", "bar1Paging", paging))
    RunTimers()
end
-- Labels that follow the page (the cooldown manager's "Keep key labels
-- stable across action pages and forms" off): each button answers for the
-- slot it presses now. Bar 1 in cat form (page 7, slots 73-84) presses slot
-- 75 with key 3; page 1 and the other form pages count no longer.
do
    spellSlots[2003]={3}
    AB.PageSlots(Bar(1),7)
    assert(S.ActionBarsBindingForSpell(2075,true)=="3","bar 1 in a form lost the key that presses its form page")
    assert(S.ActionBarsBindingForSpell(2003,true)=="","a page 1 spell kept bar 1's key while bar 1 presses the form page")
    assert(S.ActionBarsBindingForSpell(2003)=="3" and S.ActionBarsBindingForSpell(2075)=="3","stable labels changed")
    assert(S.ActionBarsBindingForSpell(2013,true)=="CM4","a bar that never pages lost its key")
    AB.PageSlots(Bar(1),1)
    assert(S.ActionBarsBindingForSpell(2003,true)=="3" and S.ActionBarsBindingForSpell(2075,true)=="",
        "back on page 1 bar 1's keys press page 1 again")
    spellSlots[2003]=nil
end
-- Bar 1's custom pages press their slots with bar 1's keys: a target page
-- with the plain key, a modifier page with the modifier held while that
-- combination has no binding of its own.
GetBindingAction=function(key)
    for command,keys in pairs(bindings) do
        for _,bound in ipairs(keys) do if bound==key then return command end end
    end
    return ""
end
spellSlots[4050]={50}
assert(S.ActionBarsBindingForSpell(4050)=="","harness: slot 50 starts without a key")
assert(S.SetMany("actionbars",{pageFriendly=1,pageHostile=5}))
assert(S.ActionBarsBindingForSpell(4050)=="","bar 1's key appeared on a reserved target page")
local keyLabelBar3Visibility=c.bar3Visibility
c.bar3Visibility=AB.ENUM.VISIBILITY.NEVER
assert(S.ActionBarsBindingForSpell(4050)=="2","a spell on a released target page lost bar 1's key")
assert(S.SetMany("actionbars",{pageFriendly=0,pageHostile=0}))
assert(S.SetMany("actionbars",{pageShift=5,pageCtrl=2,pageAlt=3}))
assert(S.ActionBarsBindingForSpell(4050)==S.KeyText("SHIFT-2"),"a spell on the Shift page lost its modified key")
bindings.TOGGLEAUTORUN={"SHIFT-2"}
assert(S.ActionBarsBindingForSpell(4050)=="","a modified key bound elsewhere was shown for bar 1")
bindings.TOGGLEAUTORUN=nil
c.bar3Visibility=keyLabelBar3Visibility
assert(S.SetMany("actionbars",{pageShift=0,pageCtrl=0,pageAlt=0}))
bindings.ACTIONBUTTON3=nil
bindings.MSUFSUITE_BAR10_BUTTON2=nil

------------------------------------------------------------------ settings work
-- A slider tick does the work of its setting only: bar 3's size restyles
-- bar 3's buttons, its opacity restyles and lays out nothing.
local restore={bar3Size=c.bar3Size,bar3Alpha=c.bar3Alpha,iconZoom=c.iconZoom}
local styled={}
local styleButton=AB.StyleButton
AB.StyleButton=function(rec) styled[rec.bar.index]=(styled[rec.bar.index] or 0)+1;return styleButton(rec) end
local layoutBar=AB.LayoutBar
local laid={}
AB.LayoutBar=function(bar) laid[bar.index]=(laid[bar.index] or 0)+1;return layoutBar(bar) end
assert(S.Set("actionbars","bar3Size",44))
assert(styled[3]==12 and laid[3]==1 and not styled[2] and not laid[2],"a bar size tick restyled or moved other bars")
styled,laid={},{}
assert(S.Set("actionbars","bar3Alpha",55))
assert(not next(styled) and not next(laid) and Bar(3).header.alpha==.55,"an opacity tick restyled or moved bars")
assert(S.Set("actionbars","iconZoom",8))
local total=0
for _,n in pairs(styled) do total=total+n end
assert(total==#AB.owned+#AB.adopted and not next(laid),"a global look change must restyle every button, move none")
styled={}
M:Refresh()
assert(not next(styled) and not next(laid),"a refresh without changes did work")
-- Every per-bar catalog setting has its key and its own work: none falls
-- back to rebuilding its bar, let alone everything.
for key,rule in pairs(S.catalog.actionbars.rules) do
    if rule.bar then
        local suffix=key:match("^bar%d+(.+)$")
        assert(AB.KEYS[rule.bar][suffix]==key,"per-bar setting without a key: "..key)
        assert(AB.BAR_WORK[suffix],"per-bar setting without its own work: "..key)
    end
end
-- The MSUF layer reaches the bar's header and only lays that bar out.
do
    local surfaces={}
    MSUF_NS.UF={Layers={
        ApplyOwnedSurface=function(frame,layer) surfaces[#surfaces+1]={frame=frame,layer=layer};return false end,
        ElementLevel=function(layer,_,detail) return layer*32+detail end}}
    local bindingEvents=triggered[BINDINGS_EVENT] or 0
    assert(S.Set("actionbars","bar3Layer",12))
    local reached=false
    for _,call in ipairs(surfaces) do reached=reached or call.frame==Bar(3).header and call.layer==12 end
    assert(reached,"the bar 3 MSUF layer never reached its header")
    assert(laid[3]==1 and not laid[2] and not next(styled) and (triggered[BINDINGS_EVENT] or 0)==bindingEvents,
        "an MSUF layer tick did more than lay out its bar")
    styled,laid={},{}
    assert(S.Set("actionbars","bar3Layer",-1))
    MSUF_NS.UF=nil
    styled,laid={},{}
    -- The gamepad rule only changes visibility (Forever; hidden on Retail).
    assert(S.catalog.actionbars.rules.bar3HideGamepad.hidden,"Retail offers the Forever gamepad rule")
    assert(S.Set("actionbars","bar3HideGamepad",true) and not next(styled) and not next(laid),
        "the gamepad rule restyled or moved bars")
    assert(S.Set("actionbars","bar3HideGamepad",false))
end
AB.StyleButton,AB.LayoutBar=styleButton,layoutBar
assert(S.SetMany("actionbars",restore))

------------------------------------------------------------------ icon skins
-- MSUF's icon skin (HostBridge, no MSUF_HostAPI here: none so far). With a
-- host the look is asked once per choice and button shape in the refresh,
-- painted on every button in the style pass only (the button is the owner,
-- no anchor), and replaces the border edges and Blizzard's frame art; a round
-- button asks for a round look and keeps its state art. An unchanged refresh
-- paints nothing, and a button that never showed a skin never calls MSUF.
do
    local HB=Suite.HostBridge
    for _,rec in pairs(AB.records) do assert(not rec.skinned,"a button painted a skin without MSUF") end
    local look,paint=HB.IconSkinLook,HB.PaintIconSkin
    local looks={RECTANGLE={signature="square"},CIRCLE={signature="round"}}
    local asked,painted={},{}
    HB.IconSkinLook=function(choice,shape)
        asked[#asked+1]=(choice or "nil").."/"..(shape or "RECTANGLE")
        if choice=="CUSTOM" then return nil end
        return looks[shape or "RECTANGLE"]
    end
    HB.PaintIconSkin=function(owner,skin,w,h,anchor)
        painted[#painted+1]={owner=owner,look=skin,w=w,h=h,anchor=anchor}
        return skin~=nil
    end
    local buttons=#AB.owned+#AB.adopted
    M:Refresh()
    assert(#painted==buttons,"a new look must paint every button once ("..#painted.." of "..buttons..")")
    for _,call in ipairs(painted) do
        local rec=AB.records[call.owner]
        assert(rec and call.look==looks.RECTANGLE and call.anchor==nil and call.w==(rec.bar.size or c[rec.bar.key.Size])
            and call.h==(rec.bar.height or call.w),"the skin goes on the button at its size")
        assert(rec.skinned and not rec.borderEdges[1].shown,"a skin replaces the border edges")
    end
    painted={}
    M:Refresh()
    assert(#painted==0,"an unchanged refresh repainted the skin")
    -- MSUF recompiled an equal look (a new table, the same signature).
    looks.RECTANGLE={signature="square"}
    M:Refresh()
    assert(#painted==0,"an equal recompiled look restyled the buttons")
    assert(S.Set("actionbars","borderArt",2))
    for _,rec in pairs(AB.records) do
        assert(not (rec.borderArt and rec.borderArt.shown),"Blizzard's frame art showed under a skin")
    end
    painted,asked={},{}
    assert(S.Set("actionbars","buttonShape",2))
    assert(asked[#asked]=="DEFAULT/CIRCLE" and #painted==buttons and painted[1].look==looks.CIRCLE,
        "a round button asks for a round look")
    for _,rec in pairs(AB.records) do
        assert(rec.borderArt and not rec.borderArt.shown and rec.stateArt,"a round skin replaces the ring, not the state art")
    end
    assert(S.SetMany("actionbars",{buttonShape=1,borderArt=1}))
    -- A painter without shape art and a saved shape it cannot draw: the bars
    -- draw square, and the refresh asks for that same square look, so a new
    -- square default still restyles them.
    painted,asked={},{}
    assert(S.Set("actionbars","buttonShape",3))
    assert(asked[#asked]=="DEFAULT/RECTANGLE","a shape the host cannot draw must ask for the square look")
    painted={}
    looks.RECTANGLE={signature="square2"}
    M:Refresh()
    assert(#painted==buttons and painted[1].look==looks.RECTANGLE,"a new square default must restyle those buttons")
    assert(S.Set("actionbars","buttonShape",1))
    painted={}
    assert(S.Set("actionbars","iconSkin","CUSTOM"))
    assert(#painted==buttons and painted[1].look==nil,"No skin hides the skin once on every button")
    for _,rec in pairs(AB.records) do
        assert(not rec.skinned and (c.borderSize==0 or rec.borderEdges[1].shown),"No skin brings the border back")
    end
    painted={}
    M:Refresh()
    assert(S.Set("actionbars","iconSkin","DEFAULT") and #painted==buttons,"Like default paints again")
    -- MSUF's button shapes: one mask over the icon and every highlight and
    -- flash texture, the swipes, and shape-ring frame, hover and state art.
    local art,apply=HB.IconShapeArt,HB.ApplyIconShape
    local shaped={}
    local squareAsks=0
    HB.IconShapeArt=function(shape)
        if shape=="RECTANGLE" then squareAsks=squareAsks+1 return nil end
        return "ring:"..shape,"fill:"..shape
    end
    HB.ApplyIconShape=function(owner,shape,anchor,cooldowns,...)
        shaped[#shaped+1]={owner=owner,shape=shape,anchor=anchor,cooldowns=cooldowns,n=select("#",...),first=(...)}
        return shape
    end
    assert(S.SetMany("actionbars",{iconSkin="CUSTOM",buttonShape=3}))
    assert(#shaped==buttons,"every button takes the rounded shape once")
    for _,call in ipairs(shaped) do
        local rec=AB.records[call.owner]
        assert(rec and call.shape=="ROUNDED" and call.anchor==call.owner.icon and call.first==call.owner.icon and call.n==8
            and #call.cooldowns>=1,"the shape goes over the icon, its highlights, flash and swipes")
        assert(rec.borderArt and rec.borderArt.texture=="ring:ROUNDED" and rec.stateArt.texture=="ring:ROUNDED",
            "the frame and state art take the shape's ring")
        -- Its proc glow ring is made, hidden, by the style pass: a first proc
        -- (also in combat) makes no texture.
        assert(rec.glowRing and not rec.glowRing.shown and rec.glowRing.texture=="ring:ROUNDED",
            "a shaped button's proc glow ring must be made by its style pass")
    end
    -- In Blizzard's proc alert mode a shaped button holds no glow ring: its
    -- glow paths stay Suite main's; a pixel glow running at the switch keeps
    -- the ring it showed parked and makes no other.
    local procRec=Button(1,1) -- the button of spell 1001
    overlayed[1001]=true;Event("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",1001)
    local running=procRec.glowRing
    assert(running and running.shown,"a shaped button's pixel glow shows its ring")
    assert(S.Set("actionbars","procGlow",1))
    assert(not procRec.glowRing and procRec.parkedGlowRing==running and not running.shown,
        "a switch to Blizzard's alert must park the running ring and make no other")
    overlayed[1001]=nil;Event("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",1001)
    for _,rec in pairs(AB.records) do assert(not rec.glowRing,"a shaped button in Blizzard's alert mode kept a glow ring") end
    assert(S.Set("actionbars","procGlow",2))
    shaped={}
    M:Refresh()
    assert(#shaped==0,"an unchanged refresh reshaped buttons")
    assert(S.Set("actionbars","buttonShape",1))
    assert(#shaped==buttons and shaped[1].shape=="RECTANGLE","square again takes the shape off once")
    for _,rec in pairs(AB.records) do
        assert(not rec.glowRing and rec.parkedGlowRing and not rec.parkedGlowRing.shown,
            "a square button parks its glow ring: its glow paths stay Suite main's")
    end
    shaped={}
    M:Refresh()
    -- A real style pass (another border size) over the square buttons.
    local border=c.borderSize
    assert(S.Set("actionbars","borderSize",border+1) and #shaped==0,"a square button that is not shaped is not asked")
    assert(S.Set("actionbars","borderSize",border))
    assert(squareAsks==0,"square buttons must not ask MSUF for shape art")
    HB.IconShapeArt,HB.ApplyIconShape=art,apply
    assert(S.Set("actionbars","iconSkin","DEFAULT"))
    HB.IconSkinLook,HB.PaintIconSkin=look,paint
    painted={}
    M:Refresh()
    for _,rec in pairs(AB.records) do assert(not rec.skinned,"without MSUF the skin must go") end
end
-- Mover specs are built once per bar, not on every refresh.
local specs={}
local register=S.RegisterOwnedMover
S.RegisterOwnedMover=function(id,element,spec) specs[element]=specs[element] or {};table.insert(specs[element],spec);return register(id,element,spec) end
M:RegisterMovers();M:RegisterMovers()
assert(specs.bar3 and specs.bar3[1]==specs.bar3[2],"mover specs were rebuilt")
S.RegisterOwnedMover=register

------------------------------------------------------------------ UI scale
-- A new UI scale or resolution moves the pixel grid: one refresh per burst,
-- next frame, snaps every bar again (here 1.5 UI units per pixel).
RunTimers()
assert(S.Set("actionbars","bar3Size",40) and Button(3,1).button.width==40)
GetPhysicalScreenSize=function() return 800,512 end
Event("UI_SCALE_CHANGED");Event("DISPLAY_SIZE_CHANGED")
assert(#timers==1,"a scale burst must share one refresh")
RunTimers()
assert(Button(3,1).button.width==40.5,"a UI scale change left the bars on the old pixel grid")
GetPhysicalScreenSize=function() return 1024,768 end
combat=true
local queue,queued=S.Queue,nil
S.Queue=function(id) queued=id;return queue(id) end
Event("DISPLAY_SIZE_CHANGED");RunTimers()
S.Queue=queue
assert(queued=="actionbars" and Button(3,1).button.width==40.5,"a scale refresh in combat must wait for combat to end")
combat=false
S.Apply("actionbars")
assert(Button(3,1).button.width==40,"the queued scale refresh did not re-snap the bars")

------------------------------------------------------------------ movers and exports
M:RegisterMovers()
local element=assert(editElements.bar3,"mover for bar 3")
local function PopupControl(mover, id)
    for _, control in ipairs(mover.extraControls) do
        if control.id == id then return control end
    end
end
assert(element.getFrame()==Bar(3).header and element.label=="Action bar 3" and #element.extraControls==9)
assert(PopupControl(element,"bar3X") and PopupControl(element,"bar3Y"),
    "action bar popup omitted exact position controls")
for _,control in ipairs(element.extraControls) do assert(#control.label<=40 and control.id:match("^[%w_]+$")) end
assert(element.isEnabled() and not editElements.bar6.isEnabled(),"Never bars have no mover")
local horizontal,vertical=PopupControl(element,"horizontal"),PopupControl(element,"vertical")
assert(S.SetMany("actionbars",{bar4Buttons=12,bar4Rows=1,bar4Vertical=true})
    and PopupControl(editElements.bar4,"horizontal").get() and not PopupControl(editElements.bar4,"vertical").get(),
    "popup orientation follows the visible row even with column-first fill")
assert(horizontal.id=="horizontal" and vertical.id=="vertical" and horizontal.get() and not vertical.get(),
    "popup starts in horizontal layout")
assert(vertical.set(true) and c.bar3Vertical and c.bar3Rows==c.bar3Buttons and vertical.get() and not horizontal.get(),
    "vertical popup control makes a single column")
assert(Bar(3).header.width==40 and Bar(3).header.height==502,"vertical popup control lays out the bar")
assert(vertical.set(false)==false and vertical.get(),"active orientation cannot be deselected")
PopupControl(element,"buttons").set(4)
assert(c.bar3Buttons==4 and c.bar3Rows==4 and Bar(3).header.width==40 and Bar(3).header.height==166,
    "changing button count keeps a vertical bar in one column")
assert(horizontal.set(true) and not c.bar3Vertical and c.bar3Rows==1 and horizontal.get() and not vertical.get(),
    "horizontal popup control makes a single row")
assert(Bar(3).header.width==166 and Bar(3).header.height==40,"horizontal popup control lays out the bar")
assert(PopupControl(element,"rows").set(2) and not horizontal.get() and not vertical.get(),
    "custom grids remain available without a misleading orientation selection")
local mouseover=PopupControl(element,"mouseover")
assert(S.Set("actionbars","bar3Visibility",2) and not mouseover.get())
mouseover.set(true);assert(c.bar3Visibility==5,"mouseover keeps the combat rule")
mouseover.set(false);assert(c.bar3Visibility==2)
local popupState=element.captureState()
assert(popupState.values.bar3Buttons==4 and popupState.values.bar3Rows==2
    and popupState.values.bar3Visibility==2, "Edit Mode omitted popup settings from history")
assert(S.SetMany("actionbars",{bar3Buttons=6,bar3Rows=3,bar3Size=51,bar3Spacing=5,bar3Visibility=4})
    and element.restoreState(popupState)
    and c.bar3Buttons==4 and c.bar3Rows==2 and c.bar3Size==40
    and c.bar3Visibility==2, "Edit Mode undo did not restore popup controls")
assert(S.ActionBarAvailable(8) and not S.ActionBarAvailable(13))
Hover(Bar(1),false)
Hover(Bar(9),false)
TestQuickKeybind()
TestQuickKeybindExit()
TestDragLayout()

------------------------------------------------------------------ disable and re-enable
do
    local oldForever,oldInput,oldPad=Suite.Client.isForever,InputUtil,C_GamePad
    local input,devices=true,{1}
    Suite.Client.isForever=true
    InputUtil={IsGamepadUIEnabled=function() return input end}
    C_GamePad={GetAllDeviceIDs=function() return devices end}
    assert(S.SetMany("actionbars",{bar1Visibility=1,bar1HideGamepad=true,bar2Visibility=1,bar2HideGamepad=false}))
    RunTimers()
    assert(not Bar(1).header.shown and Bar(2).header.shown,"connected active gamepad only hides selected bars")
    devices={};Event("GAME_PAD_DISCONNECTED")
    assert(Bar(1).header.shown,"disconnect restores the normal visibility driver")
    devices={1};input=false;Event("INPUT_DEVICE_INTERFACE_TRANSITION")
    assert(Bar(1).header.shown,"connected inactive gamepad leaves bars visible")
    input=true;combat=true
    local oldQueue,queued=S.Queue,nil
    S.Queue=function(id) queued=id;return oldQueue(id) end
    Event("GAME_PAD_ACTIVE_CHANGED")
    S.Queue=oldQueue
    assert(queued=="actionbars" and Bar(1).header.shown,"combat gamepad changes defer protected visibility")
    combat=false;S.Apply("actionbars")
    assert(not Bar(1).header.shown,"the deferred gamepad visibility applies outside combat")
    combat=true;devices={};Event("GAME_PAD_DISCONNECTED")
    devices={1};Event("GAME_PAD_CONNECTED");devices={};Event("GAME_PAD_DISCONNECTED")
    combat=false;S.Apply("actionbars")
    assert(Bar(1).header.shown,"combat exit uses the latest connected device state")
    Suite.Client.isForever=oldForever
    InputUtil,C_GamePad=oldInput,oldPad
    assert(S.Set("actionbars","bar1HideGamepad",false));RunTimers()
    assert(Bar(1).header.shown and not M.context.frame.events.GAME_PAD_ACTIVE_CHANGED,"other client flavors release gamepad triggers")
end
-- The 2026-10-07 raid trace (60 s): these four storms reached the bars
-- through RouteEvent and a Dispatch each (1,596 + 739 + 381 + 278 events).
-- They arrive on the context's direct frame: no Dispatch per event.
do
    local before=dispatch.calls
    for _,event in ipairs({"SPELL_UPDATE_COOLDOWN","ACTIONBAR_UPDATE_COOLDOWN","CURRENT_SPELL_CAST_CHANGED",
        "ACTIONBAR_UPDATE_STATE"}) do
        assert(M.context.directFrame.events[event] and not M.context.frame.events[event],
            event.." is not on the direct frame")
        Event(event)
    end
    assert(dispatch.calls==before,"an action bar storm event ran "..(dispatch.calls-before).." Dispatch calls")
    RunTimers()
end
local clears=overrideClears
local enabledEvents=triggered[BINDINGS_EVENT] or 0
-- Every release step runs isolated: the first one raising is reported, and
-- the steps after it still stop paging, hide the bars, clear the override
-- bindings and tell the cooldown manager (asserted below).
do
    local stopDispatcher,errors=AB.StopDispatcher,#dispatch.errors
    AB.StopDispatcher=function() error("dispatcher stop failed") end
    dispatch.expect=true
    assert(S.Set("actionbars","enabled",false))
    dispatch.expect=false
    AB.StopDispatcher=stopDispatcher
    assert(#dispatch.errors==errors+1 and dispatch.errors[errors+1]:find("dispatcher stop failed",1,true),
        "the raising release step was not reported")
    stopDispatcher()
end
assert((triggered[BINDINGS_EVENT] or 0)>enabledEvents and not S.ActionBarsBindingForSpell(1001),
    "stopping the bars did not tell the cooldown manager its key texts changed")
assert(overrideClears==clears+1 and not next(overrides),"disable clears override bindings")
assert(S.Status("actionbars")==AB.RELOAD_MESSAGE,"reload message after disable")
for index=1,12 do assert(not Bar(index).header.shown,"suite bars hide on disable") end
assert(not next(M.context.frame.events) and not next(M.context.directFrame.events),"no events while disabled")
assert(AB.Diagnostics.RangeReferences()==0)
local count=created
assert(S.Set("actionbars","enabled",true))
RunTimers()
assert(created==count,"re-enable reuses frames")
assert(Bar(1).header.shown and overrides["CTRL-BUTTON4"]=="MSUFSuiteBar9Button1" and S.Status("actionbars")=="Active")
assert(MultiBarBottomLeft.reparented==1 and ActionButton5.hideCalls==1,"disposal ran once per session")
do
    local rec=Bar(9).buttons[1]
    local round,fill,masqued=AB.style.round,AB.style.fill,rec.masqued
    AB.style.round,AB.style.fill,rec.masqued=true,"owner-swipe",nil
    assert(S.ActionBarButtonSwipe(rec.button)=="owner-swipe","owner swipe metadata")
    combat=true
    assert(S.ActionBarButtonSwipe(rec.button)=="owner-swipe","combat changed read-only swipe metadata")
    combat=false
    rec.masqued=true
    assert(S.ActionBarButtonSwipe(rec.button)==nil,"Masque swipe guessed from global shape")
    rec.masqued=nil
    assert(S.ActionBarButtonSwipe({})==nil and S.ActionBarButtonSwipe(Secret())==nil,
        "foreign or secret button reached owner metadata")
    AB.style.round=false
    assert(S.ActionBarButtonSwipe(rec.button)==nil,"square button received a round swipe")
    AB.style.round,AB.style.fill,rec.masqued=round,fill,masqued
end
print("Action bars: secure disposal, import, owned buttons, paging (vehicle, forms, opt-outs, modifiers), routing, click and drag wraps, grid reveal, visibility and mouseover, dispatcher dedupe/cap/secrets, range, glows, style, movers, quick keybind, disable and re-enable passed")
