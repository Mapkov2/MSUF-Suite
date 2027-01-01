-- New display choices on the actual icon, event owner and editor canvas.
local root = assert(arg[1])
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
    local errors = {}
    local function Check(ok, why)
        if not ok then errors[#errors+1] = why end
    end
    local keys = Suite.CDM.KEYS.ess
    local function Set(options, fields)
        for key, value in pairs(options) do config[assert(keys[key],key)]=value end
        config.spellsData=assert(Codec.EncodeSpells({e={b11=fields or {}}}))
        module:Refresh()
        Run()
    end
    local function Has(list,entry)
        for _,value in ipairs(list) do if value==entry then return true end end
    end
    Run(3)
    Set({usable=true,range=true,keybind=true,showAura=true,readyResources=false,digitsOnly=true})
    local entry,icon=e11,e11.icon
    local count=0
    local read=C.Keybinds.EntryText
    C.Keybinds.EntryText=function(e)
        if e.slot=="ess" then count=count+1 end
        return read(e)
    end
    C.Keybinds.Refresh()
    C.Keybinds.EntryText=read
    local before=usable.calls[101] or 0
    for i=1,100 do Fire("SPELL_UPDATE_USABLE") Run(1) end
    print("numbers only: usable calls", (usable.calls[101] or 0)-before, "keybind lookups", count)
    Check(count==0,"hidden keybinds")
    Check(not Has(C.Index.usable,entry) and (usable.calls[101] or 0)==before,"hidden tint")
    Check(not Has(C.Index.ranged,entry) and not entry.rangeSpell,"hidden range")
    Check(not Has(C.Index.overlay,C.entries.b12),"hidden aura overlay")
    Set({}, {readyResources=true,usableOnly=true})
    Check(Has(C.Index.gated,entry) and Has(C.Index.fastUsable,entry),"resource rules must remain active")
    Set({digitsOnly=false,cooldownDuration=true,barChargeSegments=false,blackCooldown=true})
    Check(Has(C.Index.usable,entry),"restore tint")
    chargeState[101].isActive=true
    cdState[101]=nil
    C.Time.Refresh(entry,"cooldown")
    assert(not icon.black, "a recharge alone never blacks out the icon")
    local bar=assert(icon.timerBar)
    local writes, original=0,bar.SetTimerDuration
    bar.SetTimerDuration=function(self,...)
        writes=writes+1
        return original(self,...)
    end
    for i=1,100 do C.Time.Refresh(entry,"cooldown") end
    bar.SetTimerDuration=original
    print("charge duration writes", writes)
    Check(writes==100 and bar.timerDuration==bar.duration,"one final charge timer per refresh")
    cdState[101]={start=now,length=8}
    C.Time.Refresh(entry,"cooldown")
    assert(icon.black and entry.mainCooling, "default still follows the main cooldown at 1/2")
    Set({blackNoCharges=true})
    assert(not icon.black and entry.mainCooling and not entry.hidden, "keep a 1/2 spell visible without changing readiness")
    local normal=assert(C.entries.b12)
    cdState[normal.spell]={start=now,length=8}
    C.Time.Refresh(normal,"cooldown")
    assert(not normal.charges and normal.icon.black, "ordinary cooldowns still turn black")
    cdState[normal.spell]=nil
    C.Time.Refresh(normal,"cooldown")
    steady={info={isActive=true,isOnGCD=false},duration=NewDuration(false,now,8),
        charges={maxCharges=2,isActive=true,currentCharges=0}}
    local chargeReads=cdSpells.charges
    C.Time.Refresh(entry,"cooldown")
    assert(icon.black and not entry.hidden and cdSpells.charges==chargeReads+1, "0/2 uses the existing charge read without hiding")
    steady.charges.currentCharges=1
    C.Time.Refresh(entry,"recharge")
    assert(not icon.black and entry.mainCooling, "first charge restores color even while the main cooldown runs")
    steady.charges.currentCharges,steady.charges.isActive=2,false
    C.Time.Refresh(entry,"cooldown")
    assert(not icon.black and entry.fullyCharged, "a full spell stays visible")
    steady.charges.isActive=true
    steady.charges.currentCharges=SECRET_NUM
    C.Time.Refresh(entry,"cooldown")
    assert(icon.black, "restricted charge counts follow the main cooldown")
    steady.info.isOnGCD=true
    C.Time.Refresh(entry,"cooldown")
    assert(not icon.black, "a GCD alone must not black out a spell with restricted counts")
    steady=nil
    Set({}, {blackNoCharges=false})
    assert(icon.black, "per-spell Off overrides the bar")
    Set({blackNoCharges=false}, {blackNoCharges=true})
    assert(not icon.black, "per-spell On overrides the bar")
    Set({})
    assert(icon.black, "reset inherits the bar")
    combat=true
    cdState[101]={start=now,length=1,gcd=true}
    chargeState[101].isActive=false
    C.Time.Refresh(entry,"done")
    Check(not icon.black and not entry.mainCooling,"all charges back during a restricted GCD")
    combat=false
    cdState[101]=nil
    C.Time.Refresh(entry,"cooldown")
    rawset(_G,"GetCursorPosition",function() return 20,40 end)
    -- Leave Utility as the only child that needs the cursor when Essential is empty.
    local anchor=Suite.CDM.KEYS.buf.anchor
    local savedAnchor=config[anchor]
    config[anchor]=C.Const.ANCHOR.FREE
    Set({followCursor=true,cooldownDuration=false})
    local tracked=C.bars.ess
    local oldEmpty=tracked.empty
    tracked.empty=true
    C.DisplayRules.Follow()
    Check(C.bars.uti.parent=="ess" and not C.bars.uti.empty and LiveTickers()==1,"visible Utility lost its cursor anchor")
    local visible=C.Visibility.state.uti
    C.Visibility.state.uti="hide"
    C.Visibility.Paint("uti")
    Check(C.bars.uti.hidden and LiveTickers()==0,"empty cursor bar still tracking after Utility hid")
    tracked.empty=oldEmpty
    C.DisplayRules.Follow()
    Check(LiveTickers()==1,"nonempty bar follows again")
    C.Visibility.state.uti=visible
    C.Visibility.Paint("uti")
    config[anchor]=savedAnchor
    Set({followCursor=false})
    local sounds={}
    rawset(_G,"UnitCanAttack",function() return true end)
    rawset(_G,"UnitIsUnit",function() return false end)
    PlaySoundFile=function(file) sounds[#sounds+1]=file return true end
    config.spellsData=assert(Codec.EncodeSpells({e={b11={castSound="file:141",castAny=true},
        b12={castUnit=2,castSound="file:142",castAny=true}}}))
    module:Refresh()
    Run(3)
    Fire("UNIT_SPELLCAST_START","focus",SECRET_NUM,SECRET_NUM,1)
    Fire("UNIT_SPELLCAST_CHANNEL_START","target",SECRET_NUM,SECRET_NUM,2)
    Fire("UNIT_SPELLCAST_START","target",SECRET_NUM,SECRET_NUM,2)
    Fire("UNIT_SPELLCAST_START","focus",SECRET_NUM,SECRET_NUM,1)
    Check(#sounds==2 and sounds[1]==141 and sounds[2]==142,"independent focus and target")
    Run(1)
    C.state.preview=true
    Fire("UNIT_SPELLCAST_START","focus",SECRET_NUM,SECRET_NUM,3)
    C.state.preview=false
    Check(sounds[2]~=141 and #sounds==2,"no enemy warnings from the editor")
    Set({})
    local stage=New("Frame",UIParent)
    local function Draw(state,slot)
        local panel=assert(S.CooldownManagerRenderPreview(stage,slot or "ess",500,180))
        S.CooldownManagerPreviewState(stage,state)
        return panel
    end
    Set({blackCooldown=true,blackNoCharges=true})
    local charged=Draw("spent").icons[1]
    assert(charged.black, "spent preview shows a black icon")
    Draw("recharge")
    assert(not charged.black, "partial recharge preview restores the icon")
    S.CooldownManagerPreviewState(stage,"recharge",nil,nil,"blackNoCharges")
    assert(charged.simCooling and not charged.black, "same state with the charge setting shows a running main cooldown")
    S.CooldownManagerPreviewState(stage,"recharge")
    assert(not charged.simCooling and not charged.black, "ordinary recharge must drop the comparison cooldown")
    Set({cooldownFixed=true,blackCooldown=false,blackNoCharges=false},{hideCooling=true,reserve=3})
    local panel=Draw("ready")
    local first,second=panel.icons[1],panel.icons[2]
    local distance=math.abs(second.pvX-first.pvX)
    assert(panel.keys[1]=="b11" and distance>0)
    Draw("combat")
    Check(not first.layShown and panel.compacted and panel.fakes[2].pvIndex==1 and not panel.icons[3].layShown,"combat sample closes a gap")
    local collapsed=second.pvX
    Draw("ready")
    Check(first.layShown and not panel.compacted and second.pvX==panel.out[3],"restore clickable slots")
    Set({}, {hideCooling=true,reserve=2})
    Draw("combat")
    Check(not first.layShown and panel.fakes[2].pvIndex==2 and second.pvX==collapsed+distance*.5,"hold the empty slot")
    Setter("SetOrientation",function(self,v) self.dir=v end)
    Setter("SetReverseFill",function(self,v) self.reverse=v end)
    Set({cooldownDuration=true,fillAxis=3,barChargeSegments=true,blackCooldown=true},{hideCooling=true,reserve=3})
    Draw("combat")
    Check(panel.icons[2].pvX==panel.out[1],"vertical cooldown timer closes from its anchor")
    Draw("cooldown")
    Check(first.timerBar.segmentMode and first.timerBar.recharge.shown and first.timerBar.recharge.timerDuration,"segmented recharge")
    Set({cooldownDuration=false,barChargeSegments=false,digitsOnly=true,blackCooldown=false})
    Draw("cooldown")
    Draw("cooldown")
    Check(first.count.text==1,"numbers-only retains the partial charge on repaint")
    Set({digitsOnly=false,cooldownFixed=false}, {requireSpell2=999999})
    Check(C.Preview.NeedsLayout(C.views.ess,"ess",panel),"second talent condition affects animation")
    Set({}, {activeSeconds=6})
    Setter("SetCooldown",function(self,start,duration) self.started,self.seconds=start,duration end)
    Draw("cooldown")
    Check(first.afterCast and first.afterCast.seconds==6 and first.gActive,"timed post-cast highlight on a charge spell")
    Draw("ready")
    Check(not first.gActive and not icon.afterCast,"preview highlight isolated from the real spell")
    Set({}, {requireSpell1=999999})
    Draw("combat")
    Check(not first.layShown,"combat view respects talent exclusions")
    Set({})
    Draw("ready")
    local fake=panel.fakes[1]
    local real=fake.real
    fake.real,panel.dim[1]=false,true
    S.CooldownManagerPreviewState(stage,"combat")
    Check(not first.layShown,"unlearned spell without a live entry")
    panel.keys[1]=false
    S.CooldownManagerPreviewState(stage,"combat")
    Check(first.layShown,"empty bar keeps its examples")
    panel.keys[1],panel.dim[1],fake.real="b11",false,real
    Set({itemCountRest=true})
    Draw("ready")
    fake.real={src="i",known=true}
    S.CooldownManagerPreviewState(stage,"combat")
    Check(first.hideStock,"stock count hidden in combat")
    S.CooldownManagerReleasePreview(stage)
    Check(not first.hideStock,"stock count restored on release")
    local editor={bars={ess={{key="i123",name="Test",texture=123}}},choices={}}
    local sample=S.CooldownManagerRenderPreview(stage,"ess",500,180,editor)
    S.CooldownManagerPreviewState(stage,"combat")
    Check(sample.icons[1].hideStock and sample.fakes[1].itemID==123,"foreign item without a live entry")
    editor.bars.ess={{key="s123",name="Test",texture=123}}
    sample=S.CooldownManagerRenderPreview(stage,"ess",500,180,editor)
    S.CooldownManagerPreviewState(stage,"combat")
    Check(not sample.icons[1].hideStock and not sample.fakes[1].itemID,"same-name spell restores the count")
    sample=S.CooldownManagerRenderPreview(stage,"ess",500,180,{bars={},choices={}})
    Check(not sample or sample.count==0,"empty foreign profile must not retain previous icons")
    Set({itemCountRest=false})
    Set({followCursor=true,mouseX=500,mouseY=-500})
    Draw("ready")
    Check(panel.cursor.shown and panel.cursor.point[4]==-500 and panel.cursor.point[5]==500,"cursor marker opposite the offset")
    Check(panel.cursorPadX==510-panel.pvW/2 and panel.cursorPadY==panel.pvH/2-510,"fit includes the cursor marker")
    Set({mouseX=0,mouseY=0})
    Draw("ready")
    Check(panel.cursor.level>panel.level and panel.cursorPadX==0 and panel.cursorPadY==0,"overlay marker at the center")
    Set({followCursor=false})
    Draw("ready")
    Check(not panel.cursor.shown and not panel.cursorPadX,"cursor space released")
    local kv=Suite.CDM.KEYS.bar
    config[kv.barStackMax],config[kv.barStacks],config[kv.barSmooth]=10,true,true
    config[kv.barStackColorAt],config[kv.barStackColorAt2],config[kv.barStackColorAt3]=2,5,8
    config[kv.barStackColor],config[kv.barStackColor2],config[kv.barStackColor3]="ff0000","00ff00","0000ff"
    module:Refresh()
    Run()
    local rows=Draw(2,"bar")
    local part=rows.rows[1].part
    Check(part.count.text=="2","held stack count")
    Draw(8,"bar")
    Check(part.count.text=="8","change threshold on the same row")
    Draw(1,"bar")
    Check(part.count.text=="","one stack")
    assert(S.CooldownManagerSetPreview(true))
    assert(S.CooldownManagerSimulate(true))
    local at=part.count.text
    now=now+1
    local _,ticker=LiveTickers()
    ticker.fn()
    Check(part.count.text~=at,"animated stack bar")
    S.CooldownManagerSimulate(false)
    Check(part.count.text=="6","stop restores default sample")
    S.CooldownManagerReleasePreview(stage)
    S.CooldownManagerSetPreview(false)
    Run()
    local action=New("Frame",UIParent)
    action:SetSize(30,30)
    assert(S.CooldownManagerPreviewAction,"action glow preview missing")
    S.CooldownManagerPreviewAction(action,"ess",{actionGlowSpell=101,glowStyle=3})
    Check(action.gStyle==3 and action.glow.shown,"preview action uses selected glow")
    S.CooldownManagerPreviewAction(action)
    Check(not action.gStyle and not action.glow.shown,"action preview released")
    local hp, reads, restricted, present=0,0,false,false
    rawset(_G,"UnitHealthPercent", function(unit,_,curve)
        hp=hp+1
        return curve.points[1][2]
    end)
    C_Secrets.ShouldSpellAuraBeSecret=function() return restricted end
    rawset(_G,"C_UnitAuras",{GetPlayerAuraBySpellID=function()
        reads=reads+1
        if present then return {} end
    end})
    local a,b={frame=New("Frame",UIParent),on=true},{frame=New("Frame",UIParent),on=true}
    local rule={glowHealth=35,glowWithout=true,actionGlowRequireSpell=998}
    local r=C.DisplayRules
    r.ConfigureGate(a,rule)
    r.ConfigureGate(b,rule)
    r.WatchGates()
    local driver=all[#all]
    local fire=assert(driver.scripts.OnEvent)
    hp,reads=0,0
    for i=1,100 do fire(driver,"UNIT_HEALTH","player") end
    print("100 HP updates: health reads",hp,"aura reads",reads)
    Check(reads==0 and hp==100,"share health reads without repolling the aura")
    reads=0
    present=true
    fire(driver,"UNIT_AURA","player")
    Check(reads==1 and a.frame.alpha==0 and b.frame.alpha==0,"one aura lookup per spell")
    hp,reads=0,0
    fire(driver,"UNIT_HEALTH","player")
    Check(reads==0 and hp==0,"blocked glow is idle")
    present=false
    fire(driver,"UNIT_AURA","player")
    Check(a.frame.alpha==1,"missing buff permits health glow")
    restricted=true
    r.Restrictions()
    Check(a.frame.alpha==0 and b.frame.alpha==0,"aura restrictions close immediately")
    restricted=false
    a.on,b.on=false,false
    hp,reads=0,0
    fire(driver,"UNIT_HEALTH","player")
    fire(driver,"UNIT_AURA","player")
    Check(hp==0 and reads==0,"inactive button records are idle")
    r.ConfigureGate(a,{})
    r.ConfigureGate(b,{})
    r.WatchGates()
    Check(not driver.events.UNIT_HEALTH and not driver.events.UNIT_AURA and not driver.events.ADDON_RESTRICTION_STATE_CHANGED,"gate release")
    assert(#errors==0,table.concat(errors,", "))
end)() end
]=], "------------------------------------------------------------------ MSUF anchor notifications")
