local root=assert(arg[1])
local originalLoad, private=loadfile
loadfile=function(path)
 local chunk=assert(originalLoad(path))
 return function(addon,ns)
  if path:find('MSUF_Suite_CooldownManager/Editor.lua',1,true) then private=ns end
  return chunk(addon,ns)
 end
end
assert(originalLoad(root..'/tools/tests/suite_cooldown_manager_contract.lua'))()
loadfile=originalLoad
local C,S,NS=private.CDM,private.Suite,private.NS
local CDM=NS.CDM
UnitClass=function() return 'Warrior','WARRIOR',1 end
C_Spell.GetSpellName=function(id) return 'Spell'..id end
C_Spell.GetSpellTexture=function(id) return id+1000 end
C_SpellBook.IsSpellKnownOrInSpellBook=function(id) return id==871 or id>=10001 and id<=10006 end
C_CooldownViewer.GetCooldownViewerCooldownInfo=function(id)
 local rec=C.Catalog.records[id]
 return rec and {spellID=rec.spell,hasAura=rec.hasAura}
end
C.state.specID=71
local records,order,rows={},{},{}
for i=1,6 do
 local id=100+i
 records[id]={id=id,key='b'..id,spell=10000+i,family=1,bar='ess',category=0,known=true}
 order[#order+1]=id
end
records[107]={id=107,key='b107',spell=871,family=1,bar='uti',category=1,known=true,hasAura=true}
order[#order+1]=107
records[108]={id=108,key='b108',spell=20000,family=1,bar='ess',category=0,known=true,equipSlot=13}
order[#order+1]=108
for _,id in ipairs(order) do
 local rec=records[id]
 rows[#rows+1]={key=rec.key,name=rec.key,texture=rec.spell+1000,spell=rec.spell,family=rec.family,slot=rec.bar,known=rec.known,equipSlot=rec.equipSlot,hasAura=rec.hasAura}
end
local defaults={ess={'b106','b105','b104','b103','b102','b101'},uti={'b107'},buf={},bar={}}
rows.defaults=defaults
rows.knownSpells={}
for _,ids in ipairs({C.Presets.RaidEssentials(71),C.Presets.Defensives(1),C.Presets.RACIALS}) do
 for _,id in ipairs(ids) do rows.knownSpells[id]=id==871 end
end
C.Catalog.records,C.Catalog.order,C.Catalog.defaultByBar=records,order,defaults
C.Catalog.generation=C.Catalog.generation+1
C.Catalog.content=C.Catalog.content+1
local config=S.Config('cooldownManager')
config.listsData,config.spellsData='',''
local profile=NS.Database.GetActiveProfileName()
NS.RootDB.cdmEditorCatalog={[profile]={[71]=rows}}
local function Keys(items)
 local keys={}
 for _,row in ipairs(items) do keys[#keys+1]=row.key end
 return table.concat(keys,',')
end
local function Case(label,lists,raid,defOn,shared)
 C.state.raidEssentials,config.raidEssentials=raid,raid
 for _,def in ipairs(CDM.SLOTS) do
  local on=def.key=='ess' or def.key=='uti' or def.key=='def' and defOn
  config[CDM.KEYS[def.key].on]=on
  C.views[def.key]={on=on,kind=def.kind}
 end
 config.c1_shareContents=shared or false
 C.views.c1.shareContents=shared or false
 C.lists=CDM.CleanLists(lists or {})
 config.listsData=assert(CDM.Codec.EncodeLists(C.lists))
 local context=C.Editor.Context(71,1,config)
 local equal=true
 for _,slot in ipairs({'ess','uti','def','c1'}) do
  local runtime=table.concat(C.Resolve.Keys(slot),',')
  local editor=Keys(context.bars[slot])
  if runtime~=editor then print(label,slot,'runtime='..runtime,'editor='..editor);equal=false end
 end
 return equal
end
local results={
 Case('raid-default',nil,true,true),
 Case('blizzard-stock',nil,false,true),
 Case('def-off',nil,false,false),
 Case('legacy-explicit',{specs={[71]={ess={'b101'}}}},true,true),
 Case('inherit',{specs={[71]={ess={'b101',inherit=true}}}},true,true),
 Case('replace',{specs={[71]={ess={'b101'}}},replace={[71]={ess=true}}},true,true),
 Case('shared-home',{shared={c1={'b101'}}},false,true,true),
 Case('equipment-slot-home',{specs={[71]={ess={'e13'}}}},false,true),
}
for _,result in ipairs(results) do assert(result,'OFFLINE_EDITOR_RESOLVER_MATRIX_MISMATCH') end
print('Independent resolver matrix passed')
assert(C.GuideProfiles[259].moves[105493]==2,"missing Envenom")
NS.RootDB.cdmEditorCatalog[profile][259]=nil
local recs,ord,buf={},{},{}
for _,id in ipairs({42046,105492,31054,105493,91850,105314}) do
 recs[id]={id=id,key='b'..id,spell=400000+id,family=2,bar='buf',category=2,defaultCategory=2,known=true}
 ord[#ord+1]=id
 buf[#buf+1]='b'..id
end
recs[91850].spell,recs[105314].spell=703,1943
C.Catalog.records,C.Catalog.order=recs,ord
assert(C.AddPresetAuras(C.GuideProfiles[259],buf,recs)==2 and buf[1]=='a1249810' and buf[2]=='a1248775',
 'Finish the Job and Unshakeable Drive must precede the viewer rows')
C.Catalog.defaultByBar={ess={},uti={},buf=buf,bar={}}
C.Catalog.content=C.Catalog.content+1
C.Catalog.generation=C.Catalog.generation+1
C_CooldownViewer.GetCooldownViewerCooldownInfo=function(id)
 if id==109474 then return {spellID=8680,category=2,flags=2} end
 local rec=recs[id]
 return rec and {spellID=rec.spell,category=2,flags=2,linkedSpellIDs={}}
end
C.state.specID,C.state.raidEssentials=259,true
C.views.buf={kind=CDM.KIND.AURA_ICON,on=true}
C.lists=CDM.CleanLists({})
config.listsData,config.raidEssentials,config.buf_on='',true,true
local actual=table.concat(C.Resolve.Keys('buf'),',')
-- A native record hidden by Blizzard has no assigned bar. It is still
-- valid metadata for the default list saved by the live catalog.
-- A cached observation from before the guide update still has the old
-- three-icon list, but it contains metadata for all six native auras.
local saved={defaults={buf={'b42046','b105492','b31054'},bar={'b105493'}}}
for _,id in ipairs(ord) do
 local rec=recs[id]
 saved[#saved+1]={key=rec.key,slot=id==105492 and 'buf' or nil,family=2,spell=rec.spell,known=true}
end
NS.RootDB.cdmEditorCatalog[profile][259]=saved
local observed=C.Editor.Context(259,4,config)
assert(Keys(observed.bars.buf)==actual,'SAVED_GUIDE_DROPS_NATIVE_HIDDEN_AURAS')
assert(#observed.bars.bar==0 and #saved.defaults.buf==3,'stale guide changed saved metadata or duplicated a timer')
NS.RootDB.cdmEditorCatalog[profile][259]=nil
C.Catalog.generation=C.Catalog.generation+1
local editor=C.Editor.Context(259,4,config)
assert(editor.catalogCount==6,'missing client metadata created a phantom guide entry')
print('priority guide buff order','runtime='..actual,'editor='..Keys(editor.bars.buf))
assert(Keys(editor.bars.buf)==actual,'OFFLINE_GUIDE_BUFF_ICONS_ORDER_DIFFERS')

-- Earlier Modern Raid UI exports used plain target aura keys. Keep the
-- explicit DoT row and omit its implicit native twin on both paths.
local function CheckDots(on, explicit, expected)
 C.views.c3={kind=CDM.KIND.AURA_ICON,on=on}
 config.c3_on,config.c3_kind,config.c3_shareContents=on,CDM.KIND.AURA_ICON,false
 C.lists=CDM.CleanLists({specs={[259]={c3={'d703','d1943'},buf=explicit}},replace={[259]={buf=explicit~=nil}}})
 config.listsData=assert(CDM.Codec.EncodeLists(C.lists))
 local runtime=table.concat(C.Resolve.Keys('buf'),',')
 local offline=Keys(C.Editor.Context(259,4,config).bars.buf)
 assert(runtime==expected and offline==runtime,'DoT aliases '..runtime..' / '..offline)
end
CheckDots(true,nil,'a1249810,a1248775,b42046,b105492,b31054,b105493')
CheckDots(false,nil,actual)
CheckDots(true,{'b91850'},'b91850')
