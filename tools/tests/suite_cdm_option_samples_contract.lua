-- Every choice of the Cooldown Manager page shows on its preview at once: the
-- page picks the situation (CooldownManagerSamples.lua), the runtime draws it
-- (PreviewStates.lua), and the drawn canvas differs from the one before.
local root = assert(arg[1])
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
    local CDM, ID = Suite.CDM, "cooldownManager"
    local KIND, rules = CDM.KIND, S.catalog[ID].rules
    local missing = {}
    for _, keys in pairs(CDM.KEYS) do keys.workProbe=nil end -- the harness's own probe
    local function Miss(what) missing[#missing+1] = what end
    -- The page's half on this runtime's settings.
    local Page = { ID=ID, selected="ess", FIELDS={} }
    local P = { CDMPage=Page, S=S, Suite=Suite, catalog=S.catalog, Tr=function(text) return text end }
    function P.Get(id,key)
        assert(id==ID and rules[key],"unknown setting "..tostring(key))
        local value=config[key]
        if value==nil then value=rules[key].default end
        return value
    end
    function P.RuleValueText(_,_,value) return tostring(value) end
    function Page.Kind(slot) return P.Get(ID,CDM.KEYS[slot].kind) end
    function Page.Public() return true end
    function Page.Spec() return 259 end
    function Page.SoundLabel(value) return tostring(value) end
    local fields
    function Page.SpellFields() return fields end
    assert(loadfile(arg[1].."/MSUF_Suite_Options/Pages/CooldownManager/CooldownManagerSamples.lua"))("MSUF_Suite_Options",P)

    -- Every setting has its place: a situation, visible anywhere, or named as one without a picture.
    local own, shared = Page.SampleMaps()
    for suffix in pairs(CDM.KEYS.c1) do if own[suffix]==nil then Miss("no sample for "..suffix) end end
    for name in pairs(CDM.SPELL_FIELDS) do if own[name]==nil then Miss("no sample for spell option "..name) end end
    for key, rule in pairs(rules) do
        if not rule.slot and not rule.hidden and shared[key]==nil then Miss("no sample for shared "..key) end
    end
    for name in pairs(shared) do assert(rules[name],"foreign key "..name) end

    for _, name in ipairs({"SetClipsChildren","SetScaleFrom","SetScaleTo","SetOrigin","SetBlendMode","SetApplicationBar","SetCooldown",
        "SetOrientation","SetReverseFill","SetRotation","SetMaskTexture","SetStartDelay"}) do
        if not Widget[name] then Setter(name) end
    end
    function Widget:GetStringWidth() return 20 end
    function Widget:GetStringHeight() return 10 end
    function Widget:CreateMaskTexture() return New("MaskTexture",self) end
    function Widget:AddMaskTexture() end
    -- What the canvas shows: the last value of every setter on every shown widget.
    local function Text(value,depth)
        if issecretvalue(value) then return "secret" end
        if type(value)~="table" then return type(value)=="function" and "function" or tostring(value) end
        if getmetatable(value)==_G.DurationMT then return "duration" end
        if value.children or depth==4 then return "table" end
        local out={}
        for key, part in pairs(value) do out[#out+1]=tostring(key)..":"..Text(part,(depth or 0)+1) end
        table.sort(out)
        return table.concat(out,",")
    end
    for name, setter in pairs(Widget) do
        if type(setter)=="function" and (name:find("^Set") or name=="Clear") then
            Widget[name]=function(self,...)
                local last=rawget(self,"last") or {}
                rawset(self,"last",last)
                local out={}
                for i=1,select("#",...) do
                    out[i]=Text((select(i,...)))
                end
                if name=="Clear" then last.SetCooldownFromDurationObject=nil end
                last[name]=table.concat(out,",")
                return setter(self,...)
            end
        end
    end
    local SKIP={ SetScript=true, SetFrameStrata=true, SetParent=true, SetEnabled=true }
    -- A glow's loop lifts its art from opacity 0.
    local function Playing(widget)
        for _, child in ipairs(widget.children) do if child.playing then return true end end
    end
    local function Shot(widget,path,out)
        if not widget.shown or widget.alpha==0 and not Playing(widget) then return out end
        for name, value in pairs(rawget(widget,"last") or {}) do
            if not SKIP[name] then out[#out+1]=path..name.."="..value end
        end
        if widget.playing then out[#out+1]=path.."playing" end
        for i, child in ipairs(widget.children) do Shot(child,path..i.."/",out) end
        return out
    end
    local function Snap(stage)
        local out=Shot(stage,"",{})
        table.sort(out)
        return table.concat(out,"\n")
    end

    rawset(_G,"GetCursorPosition",function() return 20,40 end)
    for _, name in ipairs({"IsInInstance","IsFlying","IsMounted","IsResting","IsInGroup","IsInRaid","UnitIsDeadOrGhost","UnitInVehicle"}) do
        if not rawget(_G,name) then rawset(_G,name,function() return false end) end
    end
    rawset(_G,"GetShapeshiftForm",function() return 0 end)
    rawset(_G,"GetShapeshiftFormInfo",function() return nil end)
    rawset(_G,"GetNumShapeshiftForms",function() return 0 end)
    local function Quality() return { iconInventory="quality-2" } end
    rawset(_G,"C_TradeSkillUI",{ GetItemReagentQualityInfo=Quality, GetItemCraftedQualityInfo=Quality })
    assert(S.CooldownManagerSetPreview(true))
    local stage=New("Frame",UIParent)
    local function Refresh() Suite.Shape.Applying(ID) module:Refresh() Run() end
    local DEFAULTS={ [KIND.COOLDOWN]="ready", [KIND.AURA_ICON]="rest", [KIND.AURA_BAR]=50 }
    local stamp=0
    local function Shown(slot,ui)
        Refresh()
        stamp=stamp+1
        local panel=assert(S.CooldownManagerRenderPreview(stage,slot,500,180,nil,nil,nil,ui.sampleState=="rows"),slot)
        S.CooldownManagerPreviewState(stage,ui.sampleState,ui.sampleFocus,stamp,ui.sampleSetting)
        return Snap(stage),panel
    end
    -- The canvas in the situation the change asks for, before and after it. A rule
    -- that hides the whole bar shows by its situation alone: before it is the bar at rest.
    local RULE={ hideMounted=true, hideVehicle=true, hideResting=true, hideSolo=true, hideWorld=true, hideFlying=true, hideDead=true,
        hideRaid=true, hideParty=true, hideNoTarget=true, hideNoEnemy=true,
        barStackColorAt=true, barStackColorAt2=true, barStackColorAt3=true }
    local function Differs(slot,name,change,undo)
        local ui={ scope=slot, sampleState=DEFAULTS[Page.Kind(slot)] }
        Page.selected=slot
        Page.MatchSample(ui)
        change()
        Page.MatchSample(ui)
        ui.sampleState=ui.sampleState or DEFAULTS[Page.Kind(slot)]
        undo()
        -- Said in words above the canvas, or played once.
        if ui.sampleNote or ui.samplePlay then return true, ui end
        local before=Shown(slot,RULE[name] and { sampleState=DEFAULTS[Page.Kind(slot)] } or ui)
        change()
        local after=Shown(slot,ui)
        undo()
        return before~=after, ui
    end
    -- Another valid value of a rule.
    local function Other(rule,value)
        if rule.font then return "Sample Font" end
        if type(rule.default)=="boolean" then return not value end
        if rule.color then return value=="12ab34" and "ab3412" or "12ab34" end
        if rule.choices then return value%#rule.choices+1 end
        if type(rule.default)=="number" then return value~=rule.max and math.min(rule.max,value+4*(rule.step or 1)) or rule.min end
    end
    local function Each(names,visit) for name in names:gmatch("%S+") do visit(name) end end
    local function With(slot,settings,visit)
        local old={}
        for suffix, value in pairs(settings) do
            local key=assert(CDM.KEYS[slot][suffix],suffix)
            old[#old+1]={ key, config[key] }
            config[key]=value
        end
        visit()
        for _, pair in ipairs(old) do config[pair[1]]=pair[2] end
    end
    local seen={}
    local function Try(slot,suffix,value)
        local key=CDM.KEYS[slot][suffix]
        local old=config[key]
        if value==nil then value=Other(rules[key],P.Get(ID,key)) end
        local ok,ui=Differs(slot,suffix,function() config[key]=value end,function() config[key]=old end)
        seen[slot][suffix]=true
        if not ok then
            Miss(slot.." "..suffix.." -> "..tostring(value).." ["..tostring(ui.sampleState).."]")
        end
    end

    -- Enough buffs for a row, two buff bars.
    config.listsData=assert(Codec.EncodeLists({v=1,specs={[S.CooldownManagerSpec()]={buf={"b31","b32","a133","a134"},bar={"b41","a135"}}}}))
    config.ess_hideVehicle,config.buf_hideVehicle,config.bar_hideVehicle=false,false,false
    -- The host's icon shapes and border art.
    local Host=Suite.HostBridge
    Host.IconShapeArt=function(shape) return shape.." ring","","",false end
    Host.ApplyIconShape=function(_,shape,texture) if texture then texture:SetAtlas(shape) end return shape end
    rawset(_G,"MSUF_ResolveStatusbarTextureKey",function(key) return key end)
    Host.BorderStyles=function()
        return { Resolve=function(key) return key end, Placement=function() return "outer" end, EdgeSize=function(_,size) return size*4 end,
            Create=function(owner,_,_,texture)
                local pieces={}
                for i=1,8 do pieces[i]=New("Texture",owner) pieces[i]:SetTexture(texture) end
                return pieces
            end,
            SetTexture=function(pieces,texture) for _, piece in ipairs(pieces) do piece:SetTexture(texture) end end,
            Hide=function(pieces) for _, piece in ipairs(pieces) do piece:Hide() end end,
            Apply=function(pieces,_,edge,_,_,r,g,b,a)
                for _, piece in ipairs(pieces) do piece:SetSize(edge,edge) piece:SetVertexColor(r,g,b,a) piece:Show() end
            end }
    end
    -- What a setting waits for, and a value that acts with this few icons.
    local TIMER="barWidth barHeight barTexture barColor barClass barBgAlpha barIcon barIconSide barName barTime barFill fillAxis barSmooth barSpark "
        .."barChargeSegments"
    local STEPS="barStackMax barStackEach barStackMarks barStackColorAt barStackColor barStackColorAt2 barStackColor2 barStackColorAt3 barStackColor3"
    local BORDER="border borderTexture borderColor borderClass"
    local CURSOR="mouseX mouseY"
    local VALUES={ perRow=2, maxIcons=2, barStackMarks="3,6", barStackColorAt3=9, anchorFrame="ChatFrame1", barTexture="Interface\\Test",
        borderTexture="Interface\\Border" }
    local CASES={
        ess={ { { cooldownDuration=true, barClass=false }, TIMER }, { { cooldownDuration=true, barChargeSegments=true }, "barChargeDim" },
            { { glowTint=true }, "glowColor" }, { { glowStyle=5 }, "glowLines glowThickness glowSpeed" },
            { { blackCooldown=true }, "blackNoCharges" },
            { { keybind=true }, "keybindSize keybindPos keybindBadge" },
            { { keybind=true, keybindBadge=true }, "keybindBackground keybindBorder keybindPadding" },
            { { readyGlow=true }, "readyResources" }, { { anchor=CDM.ANCHOR.FREE+2 }, "side gap" } },
        buf={ { { pandemicStyle=5 }, "glowLines glowThickness glowSpeed" } },
        bar={ { { barClass=false }, "barColor" }, { { pandemicStyle=5 }, "glowLines glowThickness glowSpeed" },
            { { barStacks=true, barStackColorAt=2, barStackColorAt2=5, barStackColorAt3=8, barStackEach=false }, STEPS } },
    }
    -- Settings these kinds of bars do not have (Page.Relevant), and the two whose
    -- offset the page itself applies ("Empty anchor").
    local NONE={ ess=STEPS.." name iconSkin kind barStacks emptyX emptyY", buf="name iconSkin kind maxIcons emptyX emptyY",
        bar="name iconSkin kind digitsOnly barChargeSegments barChargeDim emptyX emptyY iconShape grow" }
    for _, slot in ipairs({"ess","buf","bar"}) do
        seen[slot]={}
        Each(NONE[slot],function(suffix) seen[slot][suffix]=true end)
        for _, case in ipairs(CASES[slot]) do
            With(slot,case[1],function() Each(case[2],function(suffix) Try(slot,suffix,VALUES[suffix]) end) end)
        end
        With(slot,{ showIconBorder=true },function() Each(BORDER,function(suffix) Try(slot,suffix,VALUES[suffix]) end) end)
        With(slot,{ anchor=CDM.OTHER_ANCHOR },function() Try(slot,"anchorFrame",VALUES.anchorFrame) end)
        With(slot,{ followCursor=true },function() Each(CURSOR,function(suffix) Try(slot,suffix) end) end)
        local names={}
        for suffix in pairs(CDM.KEYS[slot]) do if not seen[slot][suffix] then names[#names+1]=suffix end end
        table.sort(names)
        for _, suffix in ipairs(names) do Try(slot,suffix,VALUES[suffix]) end
        assert(Shown(slot,{})==Shown(slot,{}),"the same canvas reads the same twice")
    end

    -- The options of one spell, with the popover open on it.
    local pop={ IsShown=function() return true end, OnClosed=function() end }
    Page.popover=pop
    local function TrySpell(slot,key,name,value,with)
        pop.slot,pop.key=slot,key
        local function Set(chosen)
            fields={}
            for field, own in pairs(with or {}) do fields[field]=own end
            if chosen then fields[name]=value end
            config.spellsData=assert(Codec.EncodeSpells({e={[key]=fields}}))
        end
        Set()
        local ok,ui=Differs(slot,name,function() Set(true) end,Set)
        if not ok then
            Miss(slot.." "..key.." "..name.." -> "..tostring(value).." ["..tostring(ui.sampleState).."]")
        end
    end
    local SPELL={ readyMode=2, powerAlpha=20, powerDesat=false, glowStyle=3, glowColor="12ab34", desat=2, readyAlpha=30, cdAlpha=30,
        replaceAura=302, swipe=3, threshold=5, thresholdColor="12ab34", tenthsSeconds=5, icon=4242, stackGlow=3, stackGlowOp=4, stackColorAt=2,
        stackColor="12ab34", stackIcon=2, stackIconOp=4, stackIconFile=4343, timeText=3, stackText=3, textTop=3, requireSpell1=987654,
        requireSpell2=987654, requireSpell3=987654, excludeSpell1=101, excludeSpell2=101, excludeSpell3=101, activeBorder="12ab34",
        barColor="12ab34", barText="Own name", reserve=2, formRule=5, activeSeconds=8 }
    -- What an option waits for: a companion's own row, the glow it styles.
    local WAITS={ stackColor={stackColorAt=2}, thresholdColor={threshold=5}, stackGlowOp={stackGlow=3}, stackIconOp={stackIcon=2,stackIconFile=4343},
        stackIconFile={stackIcon=2}, stackIcon={stackIconFile=4343}, powerAlpha={readyMode=2}, powerDesat={readyMode=2},
        blackNoCharges={blackCooldown=true}, readyResources={readyGlow=true}, replaceAura={showAura=true}, activeBorder={showAura=true} }
    local AURA_WAITS={ glowStyle={auraGlow=true}, glowColor={auraGlow=true}, icon={showMissing=true} }
    local function Applies(slot,field)
        -- Items and potions; a buff bar has no swipe (its row does nothing there).
        -- Shared place choices need two entries. suite_cdm_shared_place_contract.lua draws them together.
        if field.key=="share" or field.key=="shareStyle" or field.key=="shareMaster" then return false end
        if field.itemOnly or field.key=="potionItem" or slot=="bar" and field.key=="swipe" then return false end
        if slot~="bar" and (field.bars or field.timer) then return false end
        return field.stack or slot=="ess" and field.cd or slot~="ess" and field.aura
    end
    assert(loadfile(arg[1].."/MSUF_Suite_Options/Pages/CooldownManager/CooldownManagerPopoverFields.lua"))("MSUF_Suite_Options",P)
    Page.CompleteFields()
    for slot in pairs({ ess=true, buf=true, bar=true }) do config[CDM.KEYS[slot].showIconBorder]=true end
    for _, field in ipairs(Page.FIELDS) do
        for slot, key in pairs({ ess="b11", buf="b31", bar="b41" }) do
            if Applies(slot,field) then
                for _, name in ipairs({ field.key, field.color }) do
                    local valid, value, bar=CDM.SPELL_FIELDS[name], SPELL[name], CDM.KEYS[slot][name] or rules[name] and name
                    if value==nil and bar and type(P.Get(ID,bar))=="boolean" and valid(true) then value=not P.Get(ID,bar) end
                    for _, other in ipairs({ true, 2, "file:141" }) do if value==nil and valid(other) then value=other end end
                    assert(valid(value),name)
                    TrySpell(slot,key,name,value,slot~="ess" and AURA_WAITS[name] or WAITS[name])
                end
            end
        end
    end
    -- Cone of Cold: the ten-second spell and twelve-second slow share a tile.
    for _, source in ipairs({1,2}) do
        config.spellsData=assert(Codec.EncodeSpells({e={b11={showAura=true,auraCountdown=source}}}))
        local _, panel=Shown("ess",{sampleState="buff",sampleFocus="b11",sampleSetting="auraCountdown"})
        local icon
        for i=1,panel.count do if panel.keys[i]=="b11" then icon=panel.icons[i] end end
        local effect=assert(icon.pvPart)
        assert(icon.cd.running.length==10 and effect.cd.running.length==12,"preview must show independent durations")
        assert((icon.cd.level<effect.button.level)==(source==1)
            and effect.cd.last.SetHideCountdownNumbers==tostring(source==2),"preview must show exactly the selected time")
    end
    Page.popover,config.spellsData=nil,""

    -- All bars: the overview holds every bar in the changed setting's situation;
    -- the assisted icon stands beside them.
    local assist=New("Frame",UIParent)
    local function Overview(ui)
        Refresh()
        S.CooldownManagerPreviewAssist(assist)
        local out={ Snap(assist) }
        for _, slot in ipairs({"ess","buf","bar"}) do
            S.CooldownManagerRenderPreview(stage,slot,500,180)
            Page.HoldOverview(ui,stage,slot)
            out[#out+1]=Snap(stage)
        end
        S.CooldownManagerPreviewState(stage)
        return table.concat(out,"\n\n")
    end
    -- What they wait for, where that is off by default.
    local ON={ assistIcon=true, assistIconKeybind=true, assistIconBorder=2, thresholdSeconds=5, urgentSeconds=3, readyGlowCombat=false, fontRendering=1,
        fontShadow=true, uiShape=1, [CDM.KEYS.ess.keybind]=true, [CDM.KEYS.ess.readyGlow]=true }
    for key, value in pairs(ON) do assert(rules[key],key) config[key]=value end
    Host.IconSkins=function() return { SHAPES={ "RECTANGLE", "ROUNDED" }, Compile=function() end } end
    -- Unregistered paths resolve to the default font. Exercise a font the host knows.
    local resolveFont = _G.MSUF_ResolveFontKeyPath
    _G.MSUF_ResolveFontKeyPath = function(key) if key=="Sample Font" then return "Fonts\\MORPHEUS.TTF" end end
    local SHARED={ fontOutline=3, uiShape=3, globalBorderTexture="Interface\\Border", assistIconBorderTexture="Interface\\Border",
        font="Sample Font", assistIconAlpha=40, multiDotSpells="259=1943,703" }
    local sharedNames={}
    for name in pairs(shared) do sharedNames[#sharedNames+1]=name end
    table.sort(sharedNames)
    for _, name in ipairs(sharedNames) do
        -- Make only the text under test independent, leaving the global
        -- controls observable on every other text. Its shadow must be on
        -- to see a change in opacity or distance.
        local font=name:match("^(.+Font)")
        local saved={}
        if font and rules[font.."Override"] then
            for suffix, sample in pairs({Override=true,Outline=1,Rendering=1,Shadow=true,ShadowOpacity=70}) do
                local key=font..suffix
                saved[#saved+1]={key,config[key]}
                config[key]=sample
            end
        end
        local old, ui=config[name], { scope="all" }
        local value=SHARED[name]
        if value==nil then value=Other(rules[name],P.Get(ID,name)) end
        assert(value~=nil,name)
        Page.MatchSample(ui)
        config[name]=value
        Page.MatchSample(ui)
        if not ui.sampleNote and not ui.samplePlay then
            config[name]=old
            local before=Overview(ui)
            config[name]=value
            if before==Overview(ui) then Miss("all "..name.." -> "..tostring(value).." ["..tostring(ui.overviewState).."]") end
        end
        config[name]=old
        for _, row in ipairs(saved) do config[row[1]]=row[2] end
    end
    _G.MSUF_ResolveFontKeyPath = resolveFont
    -- A buff or totem slot counts down what is up: its swipe runs reversed and "Reversed" flips it, in play
    -- (AuraButtons ApplyEntry, Icons.Apply) and on the canvas, also where that borrows the live buff's look.
    local spells,lists=config.spellsData,config.listsData
    config.listsData=assert(Codec.EncodeLists({v=1,specs={[S.CooldownManagerSpec()]={ess={"t1","s101"},buf={"a133"}}}}))
    local function Reverse(slot,key,state)
        local _,panel=Shown(slot,{ sampleState=state })
        for i=1,panel.count do
            local icon=panel.icons[i]
            if panel.keys[i]==key then return (icon.pvPart or icon).cd.last.SetReverse end
        end
    end
    for _, case in ipairs({ { nil, "true", "false" }, { CDM.SWIPE.REVERSED, "false", "true" } }) do
        local own={ swipe=case[1] }
        config.spellsData=assert(Codec.EncodeSpells({v=2,e={a133=own,t1=own,s101=own},s={}}))
        for _, try in ipairs({ { "buf", "a133", "active" }, { "buf", "a133", "pandemic" }, { "ess", "t1", "cooldown" } }) do
            assert(Reverse(unpack(try))==case[2],table.concat(try," ").." draws swipe choice "..tostring(case[1]).." the wrong way")
        end
        assert(Reverse("ess","s101","cooldown")==case[3],"a cooldown's swipe choice "..tostring(case[1]))
    end
    config.spellsData,config.listsData=spells,lists
    table.sort(missing)
    assert(#missing==0,"options without a picture:\n"..table.concat(missing,"\n"))
end)() end
]=], "MSUF anchor notifications")
print("CDM option samples passed")
