-- Exercise real dispatch and cache lifetimes with denied frame reads and secret API results.
local root = assert(arg[1])
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
    local errors = {}
    local function Check(ok, label)
        if not ok then errors[#errors+1] = label end
    end
    Run(3)
    local f, kb = C.Frames, C.Keybinds
    local host = New("Frame",UIParent)
    local permission, denied, rect = true, 0, host.GetRect
    function host:CanBeAccessedInContext() return permission end
    function host:GetRect()
        if permission ~= true then denied=denied+1 end
        return rect(self)
    end
    host.rect={3,4,50,24}
    rawset(_G,"CDMExternalProbe",host)
    local function Left()
        return f.Rect(f.Named("CDMExternalProbe"))
    end
    Check(Left()==3,"normal external anchor")
    combat, permission = true, false
    host.rect[1]=500
    f.Moved()
    local left=Left()
    Check(denied==0 and left==3,"keep last public rectangle while denied")
    permission=SECRET_BOOL
    f.Moved()
    Left()
    Check(denied==0,"no restricted rectangle reads")
    permission, combat = true,false
    f.CombatEnded()
    Check(Left()==500,"anchor resumes on combat exit")
    local parent=New("Frame",UIParent)
    function parent:CanBeAccessedInContext() return false end
    function parent:GetParent() denied=denied+1 end
    host.parent=parent
    f.Moved()
    Check(not f.Named("CDMExternalProbe") and denied==0,"no restricted parent reads")
    host.parent,host.points=UIParent,1
    function host:GetPoint() return "CENTER",parent end
    f.Moved()
    Check(not f.Named("CDMExternalProbe") and denied==0,"no restricted relative reads")
    rawset(_G,"CDMExternalProbe",Secret("table"))
    local ok, result=pcall(f.Named,"CDMExternalProbe")
    Check(ok and result==nil,"no indexing secret named anchors")
    rawset(_G,"CDMExternalProbe",nil)
    local keys = Suite.CDM.KEYS.ess
    config[keys.keybind],config.keybindStable=true,false
    module:Refresh()
    Run(2)
    local pages=C_ActionBar.pages
    actionSlots[9201]={3,77}
    bindings.ACTIONBUTTON3,bindings.ACTIONBUTTON5="Q","E"
    pages.action,pages.bonus=1,7
    kb.Clear()
    Check(kb.Text(9201)=="E","form page label")
    config.keybindStable=true
    module:Refresh()
    Run(1)
    Check(kb.Text(9201)=="Q","key preference invalidates cached form label")
    bindings.ACTIONBUTTON3="T"
    config[keys.digitsOnly]=true
    module:Refresh()
    Run()
    Check(kb.Text(9201)=="T","rebuild on entry into numbers mode")
    bindings.ACTIONBUTTON3="Y"
    config[keys.digitsOnly]=false
    module:Refresh()
    Run()
    Check(kb.Text(9201)=="Y","new keys while no visible consumer")
    bindings.ACTIONBUTTON3="Q"
    local hit=registry["MSUFSuite.ActionBars.ActionsChanged"]
    hit.fn()
    Run(.2)
    Check(kb.Text(9201)=="Y","stable page changes keep the binding cache")
    registry["MSUFSuite.ActionBars.BindingsChanged"].fn()
    Run(.2)
    Check(kb.Text(9201)=="Q","independent bar edit restores stable binding")
    local hits=0
    GetActionInfo=function(slot)
        hits=hits+1
        if slot==1 then return "item",SECRET_NUM end
        if slot==2 then return SECRET_TEXT,11 end
        if slot==3 or slot==5 then return "item",11 end
        if slot==64 then return "item",12 end
    end
    bindings.MULTIACTIONBAR1BUTTON4="ALT-4"
    pages.bonus=nil
    kb.Clear()
    local function Item(id) return kb.EntryText({src="i",itemID=id}) end
    Check(Item(11)=="Q","main key has priority")
    local first=hits
    Check(Item(12)=="A4" and Item(13)=="" and Item(14)=="","item keys across bars")
    print("action info calls",hits,"for four items, one pass",first)
    Check(first>0 and hits==first,"only one item scan per binding generation")
    bindings.ACTIONBUTTON3="R"
    kb.Clear()
    Check(Item(11)=="R" and hits==first*2,"refresh after binding change")
    GetActionInfo=function() end
    local reads={}
    for k,v in pairs(C.Time.LiveReads) do reads[k]=v end
    local icon=e11.icon
    cdState[101]={start=now,length=10}
    C.Time.Refresh(e11,"cooldown")
    local normal=reads.cooldown
    reads.cooldown=function() return Secret("table") end
    Check(pcall(C.Time.Refresh,e11,"cooldown",nil,reads) and e11.cooling,"secret cooldown cannot make a tracked spell ready")
    reads.cooldown=normal
    reads.charges=function() return Secret("table") end
    Check(pcall(C.Time.Refresh,e11,"cooldown",nil,reads),"secret charge data")
    reads.charges=C.Time.LiveReads.charges
    reads.duration=function() return Secret("table") end
    Check(pcall(C.Time.Refresh,e11,"cooldown",nil,reads),"secret duration token")
    reads.duration=C.Time.LiveReads.duration
    chargeState[101].isActive=true
    reads.chargeDuration=function() return Secret("table") end
    Check(pcall(C.Time.Refresh,e11,"cooldown",nil,reads),"secret recharge token")
    Setter("SetOrientation",function(self,v) self.dir=v end)
    Setter("SetReverseFill",function(self,v) self.reverse=v end)
    config[keys.cooldownDuration],config[keys.barChargeSegments]=true,true
    module:Refresh()
    Run()
    C.Time.Refresh(e11,"cooldown")
    local bar=e11.icon.timerBar
    assert(bar.segmentMode and bar.recharge.shown,"two-charge spell requires a visible recharge")
    local fill,recharge=bar.countFill.calls,bar.recharge.calls
    local range,values,shown,updates=fill.SetMinMaxValues,fill.SetValue,recharge.SetShown,recharge.SetTimerDuration
    for i=1,100 do C.Time.Refresh(e11,"cooldown") end
    Check(fill.SetMinMaxValues==range and fill.SetValue==values and recharge.SetShown==shown,"stable charge bars skip static writes")
    Check(recharge.SetTimerDuration==updates+100,"a running native recharge is still updated")
    local tagged=Suite.Client.requiresQuantityTag
    Suite.Client.requiresQuantityTag,combat=true,true
    C.Time.Refresh(e11,"cooldown")
    Check(not bar.segmentMode and bar.timerDuration and not bar.countFill.shown and fill.SetValue==values,
        "restricted charges use only the native timer")
    combat=false
    C.Time.Refresh(e11,"cooldown")
    Check(bar.segmentMode and bar.countFill.shown and fill.SetValue==values+1,"restore charge segments and value")
    Suite.Client.requiresQuantityTag,combat=false,true
    C.Time.Refresh(e11,"cooldown")
    Check(bar.segmentMode and bar.lastValue==nil and fill.SetValue==values+2,"older clients forward secret counts without caching")
    combat,Suite.Client.requiresQuantityTag=false,tagged
    C.Time.Refresh(e11,"cooldown")
    Check(fill.SetValue==values+3,"the first readable charge count refreshes after a secret")
    config[keys.barChargeSegments]=false
    cdState[101],chargeState[101].isActive=nil,false
    module:Refresh()
    Run()
    C.Time.Refresh(e11,"cooldown")
    local emptyUpdates=bar.calls.SetTimerDuration
    for i=1,100 do C.Time.Refresh(e11,"cooldown") end
    Check(bar.calls.SetTimerDuration==emptyUpdates,"idle bars do not rebind the same empty timer")
    assert(#errors==0,table.concat(errors,", "))
end)() end
]=], "------------------------------------------------------------------ MSUF anchor notifications")
