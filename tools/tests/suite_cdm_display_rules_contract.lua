-- Exercise the real event controller and preview on the same pooled icons.
local root = assert(arg[1])
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
    local keys = Suite.CDM.KEYS.ess
    local function Step(key, value)
        config[key] = value
        module:Refresh()
        Run()
    end
    local function Spell(spell)
        Step("spellsData", assert(Codec.EncodeSpells({e={b11=spell}})))
    end
    local function Cooldown(gcd)
        cdState[101] = gcd ~= nil and {start=now, length=8, gcd=gcd} or nil
        Fire("SPELL_UPDATE_COOLDOWN",101)
        Run()
    end
    Run(3)
    local icon = e11.icon
    assert(not icon.black, "default appearance")
    do
        local pot = C.entries.b52
        local bar = Suite.CDM.KEYS[pot.slot]
        local ids = C.Presets.CATEGORY_ITEMS[4]
        local function Bags(value)
            for i=1,#ids do bagCounts[ids[i]]=value end
            Fire("BAG_UPDATE_DELAYED")
            Run()
        end
        local last = pot.catItem
        pot.catItem = ids[1]
        Bags(0)
        assert(not pot.hidden, "empty potions are visible by default")
        Step(bar.stackText, false)
        Step(assert(bar.hideOutOfStock), true)
        assert(pot.hidden and not e11.hidden, "only the empty potion hides")
        local reads = C_Item.countReads[ids[1]]
        Fire("BAG_UPDATE_COOLDOWN")
        Run()
        assert(C_Item.countReads[ids[1]]==reads, "cooldown event rescanned bags")
        pot.catItem = 999998
        Bags(0)
        assert(not pot.hidden, "unlisted last potion is still stocked")
        pot.catItem = last
        bagCounts[ids[#ids]]=1
        Fire("BAG_UPDATE_DELAYED")
        Run()
        assert(not pot.hidden and not pot.icon.stackOn, "a single rank restores the icon with count text off")
        Bags(SECRET_NUM)
        assert(not pot.hidden, "unknown stock is not zero")
        Bags(nil)
        Step(bar.hideOutOfStock, false)
        Step(bar.stackText, true)
    end
    Step(assert(keys.hideNoCharges), true)
    do
        local current = 0
        local reads = setmetatable({charges=function()
            return {currentCharges=current,maxCharges=2,isActive=true}
        end},{__index=C.Time.LiveReads})
        C.Time.Refresh(e11,"full",nil,reads)
        assert(e11.hidden, "public zero charges must hide")
        current = 1
        C.Time.Refresh(e11,"recharge",nil,reads)
        assert(not e11.hidden, "public partial recharge restores the icon")
    end
    chargeState[101].isActive=true
    combat=true
    Cooldown(true)
    assert(not e11.hidden, "GCD or partial recharge hid an available charge")
    Cooldown(false)
    assert(e11.hidden, "last charge spent with restricted count")
    Cooldown(nil)
    assert(not e11.hidden, "first charge back while still recharging")
    combat=false
    chargeState[101].isActive=false
    Step(keys.hideNoCharges, false)
    -- A talent or an override changes a spell that keeps its entry and its icon.
    do
        local bar = Suite.CDM.KEYS.c1
        local lists, on = config.listsData, config[bar.on]
        config[bar.on], config[bar.hideNoCharges] = true, true
        Step("listsData", assert(Codec.EncodeLists({specs={[C.state.specID]={c1={"s9001"}}}})))
        local plain = assert(C.entries.s9001)
        local own = assert(plain.icon)
        local reads = setmetatable({charges=function(spell)
            return chargeState[spell] and {currentCharges=0,maxCharges=2,isActive=true} or nil
        end},{__index=C.Time.LiveReads})
        local function Talent(charged)
            chargeState[9001] = charged and {isActive=false} or nil
            assert(Fire("SPELLS_CHANGED"))
            Run()
            assert(C.entries.s9001==plain and plain.icon==own and plain.charges==charged)
            C.Time.Refresh(plain,"full",nil,reads)
        end
        assert(not plain.hidden and not plain.charges, "one charge to start with")
        Talent(true)
        assert(plain.hidden, "a talent's second charge brings the rule along")
        Talent(false)
        assert(not plain.hidden, "the rule left a ready spell hidden when its second charge went")
        combat = true
        Fire("PLAYER_REGEN_DISABLED")
        Run()
        Talent(true)
        assert(plain.hidden, "a build in combat brings the rule along")
        combat = false
        Fire("PLAYER_REGEN_ENABLED")
        Talent(false)
        assert(not plain.hidden)
        Step(bar.cooldownDuration, true)
        local label = assert(own.timerBar).name
        assert(label.text=="Custom Spell")
        names[9011] = "Custom Override"
        assert(Fire("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",9001,9011))
        Run()
        assert(plain.icon==own and label.text=="Custom Override", "the timer row kept the name of the replaced spell")
        assert(Fire("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",9001,nil))
        Run()
        assert(label.text=="Custom Spell")
        -- On a plain icon an override leaves the recharge swipe's style alone and asks the show conditions again.
        Step(bar.cooldownDuration, false)
        chargeState[9001] = {isActive=true}
        assert(Fire("SPELLS_CHANGED"))
        Run()
        local styled = assert(own.chargeCd).calls
        local before = styled.SetDrawSwipe
        assert(Fire("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",9001,9011))
        Run()
        assert(plain.icon==own and plain.spell==9011 and styled.SetDrawSwipe==before, "an override styled the recharge swipe again")
        assert(Fire("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",9001,nil))
        Run()
        local spells = config.spellsData
        Step("spellsData", assert(Codec.EncodeSpells({e={s9001={procOnly=true}}})))
        assert(plain.hidden, "no spell alert: hidden")
        overlayed[9011] = true
        assert(Fire("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",9001,9011))
        Run()
        assert(not plain.hidden, "the replacement's running spell alert did not show the icon")
        assert(Fire("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",9001,nil))
        Run()
        assert(plain.hidden, "the icon kept the spell alert of the replacement")
        overlayed[9011], chargeState[9001], names[9011] = nil, nil, nil
        config[bar.on], config[bar.hideNoCharges], config.spellsData = on, false, spells
        Step("listsData", lists)
    end
    -- An entry that leaves its bar and comes back gets the same pooled icon.
    do
        local first, second = Suite.CDM.KEYS.c1, Suite.CDM.KEYS.c2
        local coverage, covered, lists, slots = C.TotemCoverage, {}, config.listsData, GetNumTotemSlots
        GetNumTotemSlots = function() return 4 end
        coverage.Sync = function(own) covered[own] = true end
        coverage.Retire = function(own) covered[own] = nil end
        rawset(_G,"C_TradeSkillUI",{GetItemReagentQualityInfo=function(id)
            return id==7777 and {iconInventory="Quality-7777"} or nil
        end,GetItemCraftedQualityInfo=function() end})
        local function Bar(slot, key)
            Step("listsData", assert(Codec.EncodeLists({specs={[C.state.specID]={[slot]={key}}}})))
            return assert(C.entries[key].icon)
        end
        for _,bar in ipairs({first,second}) do
            config[bar.on], config[bar.itemQuality], config[bar.hideNoCharges] = true, true, true
        end
        local potion = Bar("c1","i7777")
        assert(potion.quality:IsShown())
        assert(Bar("c2","i7777")~=potion and not potion.quality:IsShown() and Bar("c1","i7777")==potion)
        assert(potion.quality:IsShown(), "the quality mark did not come back")
        local totem = Bar("c1","t4")
        assert(covered[totem])
        assert(Bar("c2","t4")~=totem and not covered[totem] and Bar("c1","t4")==totem)
        assert(covered[totem], "the totem coverage did not come back")
        local plain = Bar("c1","s9001")
        assert(not plain.checkCharges and Bar("c2","s9001")~=plain)
        chargeState[9001] = {isActive=false}
        assert(Fire("SPELLS_CHANGED"))
        Run()
        assert(Bar("c1","s9001")==plain and plain.checkCharges, "the charges learned on another bar did not reach the icon")
        chargeState[9001] = nil
        coverage.Sync, coverage.Retire, GetNumTotemSlots = nil, nil, slots
        for _,bar in ipairs({first,second}) do
            config[bar.on], config[bar.itemQuality], config[bar.hideNoCharges] = false, false, false
        end
        Step("listsData", lists)
    end
    Step(keys.blackCooldown, true)
    Cooldown(true)
    assert(not icon.black, "GCD is not a real cooldown")
    Cooldown(false)
    assert(icon.black and icon.tex.vc[1]==0 and icon.tex.vc[2]==0 and icon.tex.vc[3]==0, "black cooldown")
    Cooldown(nil)
    assert(not icon.black and icon.tex.vc[1]~=0, "first charge restores the icon")
    chargeState[101].isActive=true
    combat=true
    C.Time.Refresh(e11, "recharge")
    assert(not icon.black, "partial recharge with hidden charge count")
    combat=false
    Spell({blackCooldown=false,hideCooling=true,reserve=2})
    Cooldown(false)
    assert(e11.hidden and C.Layout.KeepGap(e11,C.views.ess) and not icon.black, "per-spell override and gap")
    Spell({reserve=3,hideCooling=true})
    assert(not C.Layout.KeepGap(e11,{cooldownFixed=true}),"a spell may close its gap")
    Cooldown(nil)
    Spell({coolingGlow=true})
    Cooldown(false)
    assert(icon.gReady and icon.black)
    local stage=New("Frame",UIParent)
    local canvas=assert(S.CooldownManagerRenderPreview(stage,"ess",500,180))
    S.CooldownManagerPreviewState(stage,"cooldown")
    local sample=canvas.icons[1]
    assert(sample.black and sample.tex.vc[1]==0 and sample.simCooling,"black in the held preview")
    S.CooldownManagerPreviewState(stage,"ready")
    assert(not sample.black and icon.black,"preview cannot change the real cooldown")
    Step(keys.digitsOnly,true)
    S.CooldownManagerRenderPreview(stage,"ess",500,180)
    S.CooldownManagerPreviewState(stage,"cooldown")
    assert(C.views.ess.numbers and not sample.tex:IsShown() and sample.cd.running,"numbers without icon art")
    Step(keys.digitsOnly,false)
    S.CooldownManagerRenderPreview(stage,"ess",500,180)
    assert(sample.tex:IsShown(),"leaving numbers-only restores artwork")
    S.CooldownManagerReleasePreview(stage)
    local styles={Test={barHeight=23,fillAxis=4,barSmooth=true,anchor=42,on=true,barColor="ffee77"}}
    local result=Codec.DecodeStyles(assert(Codec.EncodeStyles(styles))).Test
    assert(result.barHeight==23 and result.barSmooth and result.fillAxis==4 and result.barColor=="ffee77")
    assert(result.on==nil and result.anchor==nil,"saved looks cannot move or enable a bar")
    local bad=Codec.DecodeLists(assert(Codec.EncodeLists({autoBars={[62]="c1",[63]="missing"}})))
    assert(bad.autoBars[62]=="c1" and not bad.autoBars[63])
    local gap=assert(C.Resolve.Describe("x1",{}))
    assert(gap.blank and gap.known and C.EntryFill.FamilyOf("x1")==1)
    local saved=assert(Codec.EncodeSpells({e={x1={requireSpell1="10:12:101",excludeSpell1="bogus"}}}))
    assert(Codec.DecodeSpells(saved).e.x1.requireSpell1=="10:12:101" and not Codec.DecodeSpells(saved).e.x1.excludeSpell1)
    local rank,choice=1,12
    rawset(_G,"C_ClassTalents",{GetActiveConfigID=function() return 7 end})
    rawset(_G,"C_Traits",{GetNodeInfo=function(config,id)
        assert(config==7 and id==10)
        return {currentRank=rank,activeEntry={entryID=choice}}
    end})
    assert(C.EntryFill.HasTalent("10:12:101"))
    choice=13
    assert(not C.EntryFill.HasTalent("10:12:101"))
    rank,choice=0,12
    assert(not C.EntryFill.HasTalent("10:12:101"))
    rawset(_G,"GetShapeshiftForm",function() return 1 end)
    rawset(_G,"GetShapeshiftFormInfo",function() return nil,nil,nil,123 end)
    Spell({formRule=123})
    assert(not e11.hidden)
    rawset(_G,"GetShapeshiftForm",function() return 0 end)
    Fire("UPDATE_SHAPESHIFT_FORM")
    Run()
    assert(e11.hidden, "form event hides the entry")
    Spell({})
    assert(not e11.hidden and not Registered("UPDATE_STEALTH"))
    rawset(_G,"GetCursorPosition",function() return 40,50 end)
    Step(keys.followCursor,true)
    assert(LiveTickers()==1 and C.bars.ess.aRel==C.DisplayRules.Cursor())
    Step(keys.followCursor,false)
    assert(LiveTickers()==0,"cursor listener released")
    -- An empty cursor bar with a visible attached child must keep the cursor ticker running.
    do
        local c1Keys, extKeys = Suite.CDM.KEYS.c1, Suite.CDM.KEYS.ext
        local c1Anchor
        for i = 1, #Suite.CDM.SLOTS do
            if Suite.CDM.SLOTS[i].key == "c1" then c1Anchor = C.Const.ANCHOR.FREE + i break end
        end
        assert(c1Anchor, "c1 anchor index missing")
        local prevAnchor = config[extKeys.anchor]
        Step(c1Keys.on, true)
        Step(c1Keys.followCursor, true)
        assert(C.bars.c1 and C.bars.c1.empty and LiveTickers() == 0, "empty cursor bar alone must stay idle")
        Step(extKeys.anchor, c1Anchor)
        assert(C.bars.ext.parent == "c1" and not C.bars.ext.empty, "ext must attach to empty cursor bar")
        assert(LiveTickers() == 1, "attached visible bar stopped following when its cursor parent was empty")
        local follow, calls = C.DisplayRules.Follow, 0
        C.DisplayRules.Follow = function(...) calls = calls + 1 return follow(...) end
        C.Layout.ApplyAll()
        C.DisplayRules.Follow = follow
        assert(calls == 1 and LiveTickers() == 1, "full layout must decide cursor tracking once")
        Step(extKeys.on, false)
        assert(LiveTickers() == 0, "cursor ticker stayed active after attached child turned off")
        Step(extKeys.on, true)
        Step(extKeys.anchor, prevAnchor)
        Step(c1Keys.followCursor, false)
        Step(c1Keys.on, false)
        assert(LiveTickers() == 0, "cursor ticker released after cleanup")
    end
    Cooldown(nil)
    local results = {}
    rawset(_G,"UnitCanAttack",function(_,who) return who == "focus" or who == "target" end)
    Setter("SetCooldown",function(self,start,duration) self.started,self.seconds=start,duration end)
    PlaySoundFile=function(file) results[#results+1]=file return true end
    Spell({castSound="file:123",activeSeconds=6})
    assert(Registered("UNIT_SPELLCAST_START") and Registered("UNIT_SPELLCAST_SUCCEEDED"))
    Fire("UNIT_SPELLCAST_SUCCEEDED","player",nil,SECRET_NUM)
    assert(not icon.afterCast)
    Fire("UNIT_SPELLCAST_SUCCEEDED","player",nil,101)
    assert(icon.afterCast and icon.afterCast.seconds==6 and icon.gActive)
    icon.afterCast.scripts.OnCooldownDone(icon.afterCast)
    assert(not icon.gActive)
    Fire("UNIT_SPELLCAST_START","target")
    assert(#results==0)
    Fire("UNIT_SPELLCAST_START","focus")
    assert(#results==1 and results[1]==123,"focus warning while ready")
    Cooldown(false)
    Run(1)
    Fire("UNIT_SPELLCAST_CHANNEL_START","focus")
    assert(#results==1,"do not warn while cooling")
    Spell({})
    assert(not Registered("UNIT_SPELLCAST_START"), "last cast rule removed")
    local rec={frame=New("Frame",UIParent)}
    local masked,aura=false,nil
    rawset(_G,"UnitHealthPercent",function(unit,maximum,curve)
        assert(unit=="player" and not maximum and curve.points[2][1]==.35)
        return curve.points[1][2]
    end)
    C_Secrets.ShouldSpellAuraBeSecret=function() return masked end
    rawset(_G,"C_UnitAuras",{GetPlayerAuraBySpellID=function(id)
        assert(not masked and id==999)
        return aura
    end})
    local rule={glowHealth=35,glowWithout=true,actionGlowRequireSpell=999}
    C.DisplayRules.ConfigureGate(rec,rule)
    assert(rec.frame.alpha==1 and rec.actionGate)
    masked=true
    C.DisplayRules.ConfigureGate(rec,rule)
    assert(rec.frame.alpha==0,"a restricted aura must never count as missing")
    masked,aura=false,{}
    C.DisplayRules.ConfigureGate(rec,rule)
    assert(rec.frame.alpha==0,"the second aura is present")
    aura,rule.glowAbove=nil,true
    C.DisplayRules.ConfigureGate(rec,rule)
    assert(rec.frame.alpha==0,"health below the minimum")
    C.DisplayRules.ConfigureGate(rec,{})
    assert(rec.frame.alpha==1 and not rec.actionGate and not rec.hpCurve,"recycled action glow is ungated")
    names[375226]="Free movement"
    local group=assert(C.Resolve.Describe("a2000374968",{}))
    assert(group.base==374968 and group.auraIDs[375226] and group.auraIDs[375258] and group.unit=="player")
    print("CDM display rules and settings samples passed")
end)() end
]=], "------------------------------------------------------------------ MSUF anchor notifications")
