local root=assert(arg[1])
local H=dofile(root.."/tools/tests/suite_bags_harness.lua")
local W=H.New(root,{client=arg[2] or "Mainline",config={inventoryView=3,inventoryRows=5,groupEquipmentSlots=true,compactGroups=false}})
local combat,loads,paints,focused=true,0,0,nil
local P={ S=W.S,PreviewConfig=W.S.Config,Suite=W.NS,Tr=function(s) return s end,catalog={bags=W.NS.SuiteCatalog.bags},
 T={colors={text={1,1,1}}},HM={SkipHistoryCheckpoint=function() end},
 Combat=function() return combat end,StylePreviewFont=function() end,
 SetTranslatedText=function(label,text) label:SetText(text) end }
P.Text=function(parent,text,x,y,width)
 local r=parent:CreateFontString(nil,"OVERLAY");r:SetText(text);r:SetHeight(12)
 r:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);r:SetWidth(width);return r
end
P.M={AddTooltip=function(owner, title, description) owner.tooltip = { title, description } end, TrackRefresh=function(ctx,fn) ctx.refreshers[#ctx.refreshers+1]=fn end}
local exact, exactAvailable = nil, true
function W.NS.HostBridge.OpenExactMenuSetting(menu, page, section, key)
 assert(menu==P.M,"gold preview used the wrong host menu")
 exact={page,section,key}
 return exactAvailable
end
P.HM.SetFixedPreviewHeight = function(_, height) P.reservedHeight = height end
P.W = {}
assert(loadfile(root.."/MSUF_Suite_Options/Menu/Workspace.lua"))("Options",P)
assert(loadfile(root.."/MSUF_Suite_Options/Menu/PreviewInteraction.lua"))("Options",P)
assert(loadfile(root.."/MSUF_Suite_Options/Menu/PreviewCanvas.lua"))("Options",P)
local createPreview=W.S.BagsNewPreview
W.S.BagsNewPreview=nil
C_AddOns.LoadAddOn=function(addon)
 assert(not combat and addon=="MSUF_Suite_Bags","cold-combat preview tried loading runtime")
 loads=loads+1;W.S.BagsNewPreview=createPreview;return true
end
local paintWindow=W.S.BagsPaintPreviewWindow
-- Paints of the bag or bank window's chrome (the reagent bag window's chrome has no gold label).
W.S.BagsPaintPreviewWindow=function(t,...)
 if t.goldLabel then paints=paints+1 end
 return paintWindow(t,...)
end
local uiWidth=tonumber(arg[3]) or 720
local ui={width=uiWidth,selected="bags",spec={height=220},ctx={wrapper=CreateFrame("Frame",nil,UIParent),refreshers={}},
 header=CreateFrame("Frame",nil,UIParent),Focus=function(_,section) focused=section;return true end}
ui.header:SetSize(uiWidth,220);ui.header:SetPoint("TOPLEFT",UIParent,"TOPLEFT",0,0)
for _,file in ipairs({"BagsPreview","BagsPreviewList","BagsPreviewReagent","BagsLooks"}) do
 assert(loadfile(root.."/MSUF_Suite_Options/Pages/Bags/"..file..".lua"))("Options",P)
end
P.BuildBagsMenuPreview(ui)
local preview=ui.bagsPreview
-- The shell sizes the preview column (pattern v2); a cold combat preview only says why it waits.
assert(loads==0 and paints==0 and preview.footer:GetText()=="Preview is available outside combat.",
 "cold-combat fallback painted or loaded the runtime")
W.config.inventoryView = W.NS.BagsView.BLIZZARD_GRID
combat=false;W.Fire("PLAYER_REGEN_ENABLED");W.Settle()
assert(loads==1 and paints==1 and preview.nativeBackpack and preview.nativeBackpack.frame:IsVisible(),
 "visible regen never paints a cold Blizzard grid preview")
assert(not preview.categories:IsShown(), "cold Blizzard grid shows Suite categories")
assert(not preview.caption[2].previewMuted, "Blizzard-grid preview dims the working maximize control")
assert(preview.search:IsShown(), "Blizzard-grid search is hidden by default")
W.config.hideSearchBar = true;ui.refreshPreview()
assert(not preview.search:IsShown(), "Blizzard-grid preview ignores Hide Search Bar")
W.config.inventoryView = W.NS.BagsView.CATEGORIES
ui.refreshPreview()
assert(not preview.search:IsShown(), "Suite bags preview ignores Hide Search Bar")
W.config.hideSearchBar = false;ui.refreshPreview()
assert(preview.search:IsShown(), "bags preview did not restore search")
preview.search:GetScript("OnClick")()
assert(focused == "search", "the search sample does not select the Search bar part")
preview.window:Hide();preview.window:Show()
assert(next(preview.slots), "switching from the cold Blizzard grid never paints Suite slots")
assert(not W.M.active and not W.CF:IsShown(),"preview activated bag replacement")
local before=paints;ui.refreshPreview();assert(paints==before,"unchanged preview repainted")
-- The sample text follows MSUF's global font and Skinning's readable values, which only other pages change.
do
    local slot, S, path = select(2, next(preview.slots)), W.S, MSUF_GetFontPath
    local started, order, states, level = S.started, S.order, S.states, W.config.itemLevelSize
    S.started, S.order, S.states = true, S.order or {}, S.states or {}
    local function Shown(font, size, when)
        ui.refreshPreview()
        local levelFont, levelSize = slot.level:GetFont()
        assert(slot.count:GetFont() == font and levelFont == font and levelSize == size, "bags preview keeps the old text style " .. when)
        local settled = paints
        ui.refreshPreview()
        assert(paints == settled, "bags preview repaints an unchanged text style")
    end
    MSUF_GetFontPath = function() return "NewGlobal.ttf" end
    S.ApplyGlobalFont()
    Shown("NewGlobal.ttf", level, "after a global font change")
    MapkoSkin = { addonName = "MSUF_Suite_Skin", DB = { theme = { readableValues = true } } }
    S.RefreshReadableValues()
    Shown("NewGlobal.ttf", level + 2, "after readable values were turned on")
    MapkoSkin, MSUF_GetFontPath = nil, path
    S.ApplyGlobalFont()
    Shown(S.GlobalFontPath(), level, "after both were taken back")
    S.started, S.order, S.states = started, order, states
end
do
    local window, trial, applied = W.NS.ShapeArt.WindowFor
    -- The focused harness loads the Bags catalog without the shared Shape row.
    local rules = W.NS.SuiteCatalog.bags.rules
    local original, rule = W.config.uiShape, rules.uiShape
    rules.uiShape = rule or { default = 1 }
    W.NS.ShapeArt.WindowFor = function(id, value)
        applied = value
        return window(id, value)
    end
    P.PreviewConfig = function() return trial or W.config end
    for _, choice in ipairs({ 3, 4 }) do
        trial = setmetatable({ uiShape = choice }, { __index = W.config })
        ui.refreshPreview()
        assert(applied == choice and W.config.uiShape == original, "bag shape did not follow hover")
    end
    trial = nil
    ui.refreshPreview()
    assert(applied == original, "bag shape did not reset after hover")
    W.NS.ShapeArt.WindowFor, P.PreviewConfig, rules.uiShape = window, W.S.Config, rule
end
local borderStyle = W.NS.BagsBorderStyle
W.config.backpackBorderStyle = borderStyle.CUSTOM
W.config.backpackBorderWidth = 3
W.config.backpackBorderColor = "ff0000"
W.config.backpackBorderOpacity = 40
ui.refreshPreview()
assert(preview.chrome[6]:GetHeight() == 3 and preview.chrome[6].color[1] == 1 and preview.chrome[6].color[4] == .4,
    "custom Backpack border did not update in the preview")
W.config.backpackBorderStyle = borderStyle.DEFAULT
ui.refreshPreview()
assert(preview.chrome[6]:GetHeight() == 1 and preview.chrome[6].color[1] < .1, "preview did not restore the dark standard border")
local function GuideIs(target, thickness)
 local guide=assert(preview.guide,"bags preview has no guide")
 assert(guide:IsShown()==(target~=nil) and guide:IsMouseEnabled()==false,"guide visibility or input is wrong")
 if target then
  local _,anchor=guide:GetPoint(1)
  local edges=guide._suitePreviewSelectionEdges
  assert(anchor==target and edges.thickness==thickness,"guide points at the wrong target or uses the wrong emphasis")
 end
end
GuideIs(nil)
local slot=preview.slots[9]
slot:GetScript("OnEnter")();GuideIs(slot,1)
slot:GetScript("OnClick")();assert(focused=="items","a slot does not select the Item slots part")
-- A click on a slot's drawn text selects that text's part (every preview element selects its part).
do
 local textSlot,label
 for _,candidate in pairs(preview.slots) do
  if candidate:IsShown() and candidate.level:IsShown() and (candidate.level:GetText() or "")~="" then
   textSlot,label=candidate,candidate.level break
  end
 end
 if label then
  local scale=label:GetEffectiveScale()
  W.mouseX,W.mouseY=(label:GetRight()-8)*scale,(label:GetTop()-3)*scale
  textSlot:GetScript("OnClick")();assert(focused=="itemLevel","the item level text does not select the Item level part")
  assert(preview.lastSlot==textSlot,"the clicked slot is not remembered for the text grip")
  W.mouseX,W.mouseY=(label:GetLeft()-40)*scale,(label:GetTop()-3)*scale
  textSlot:GetScript("OnClick")();assert(focused=="items","a click beside the text does not select Item slots")
  W.mouseX,W.mouseY=nil,nil
 end
 assert(label,"fixture: no slot draws an item level")
 -- Group headers and the window's border edges select their parts too.
 local plate
 for _,header in ipairs(preview.groups) do if header.plate:IsShown() then plate=header.plate break end end
 assert(plate,"fixture: the categories sample draws no group header")
 plate:GetScript("OnClick")();assert(focused=="groups","a group header does not select Groups and headers")
 assert(preview.pinned and preview.pinned.plate:IsShown(),"fixture: no pinned dummy header")
 preview.pinned.plate:GetScript("OnClick")();assert(focused=="pinned","the pinned header does not select Pinned items")
 assert(plate:GetFrameLevel()<slot:GetFrameLevel(),"a group plate covers its slots' clicks")
 preview.borderBands[3]:GetScript("OnClick")();assert(focused=="border","the window border does not select the Border part")
 slot:GetScript("OnClick")()
end
slot:GetScript("OnLeave")();GuideIs(slot,2)
preview.search:GetScript("OnEnter")();GuideIs(preview.search,1)
preview.search:GetScript("OnLeave")();GuideIs(slot,2)
W.config.qualityColor=not W.config.qualityColor;ui.refreshPreview();GuideIs(slot,2)
preview.window:Hide();GuideIs(nil)
preview.window:Show();GuideIs(nil)
W.config.showFreeSlots=true;ui.refreshPreview()
preview.freeJump:GetScript("OnClick")();GuideIs(preview.freeJump,2)
W.config.showFreeSlots=false;ui.refreshPreview();GuideIs(nil)
assert(not preview.freeJump:IsShown(),"hidden free-slot count retains its hit target")
W.config.showFreeSlots=true;ui.refreshPreview()
local function CurrentItems()
 local visible={}
 for _,cell in ipairs(W.S.BagsPreviewLayout(preview.snapshot,W.config,ui.selected=="bank")) do
  if cell.row and cell.line<preview.rows then visible[cell.row.item.itemID]=true end
 end
 for id,slot in pairs(preview.slots) do
  assert(not slot:IsShown() or visible[id],"stale preview item persists: "..id)
 end
end
assert(preview.slots[9] and preview.slots[9]:IsShown() and not preview.slots[4],"fixture needs sparse cold category pool")
W.config.category_equipment=false;ui.refreshPreview();CurrentItems()
W.config.category_equipment=true
local function InsideContent(frame)
 if not frame:IsVisible() then return end
 local x,y,w,h=W.Rect(frame)
 local cx,cy,cw,ch=W.Rect(preview.content)
 assert(x>=cx-.01 and x+w<=cx+cw+.01 and y>=cy-.01 and y+h<=cy+ch+.01,
 "visible preview hit target exceeds canvas")
end
local function Disjoint(a,b)
 if not a:IsVisible() or not b:IsVisible() then return end
 local ax,ay,aw,ah=W.Rect(a);local bx,by,bw,bh=W.Rect(b)
 assert(ax+aw<=bx or bx+bw<=ax or ay+ah<=by or by+bh<=ay,
 "finance hit target intercepts cleanup")
end
local originalLook = {}
for key in pairs(W.NS.BagsLookVisualKeys) do originalLook[key] = W.config[key] end
originalLook.look = W.config.look
W.config.inventoryView = W.NS.BagsView.BLIZZARD_GRID
W.config.windowPresentation = W.NS.BagsPresentation.PANEL
ui.refreshPreview()
local grid = assert(preview.nativeBackpack, "Blizzard grid lacks a combined backpack sample")
local scaleGrip = assert(grid.scaleGrip, "Blizzard-grid preview is missing the window scale grip")
assert(scaleGrip.icon:GetTexture() == "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up", "preview uses the wrong scale icon")
InsideContent(scaleGrip)
Disjoint(scaleGrip, preview.goldJump)
scaleGrip:GetScript("OnClick")()
assert(focused == "window", "the preview grip does not select the whole bag window")
assert(grid.frame:IsShown() and #grid.slots == 66 and not preview.geometry.panel, "Blizzard grid lost its compact shape")
assert(not preview.slots[9]:IsShown(), "Suite slots remain visible in the Blizzard grid")
local x, y = W.Rect(grid.slots[1])
local tenthX, tenthY = W.Rect(grid.slots[10])
local nextX, nextY = W.Rect(grid.slots[11])
assert(x > tenthX and y == tenthY and x == nextX and nextY > y, "Blizzard slots do not fill from the bottom right")
assert(grid.slots[1].icon:IsShown() and not grid.slots[4].icon:IsShown(), "Blizzard grid lacks item and empty-slot samples")
InsideContent(preview.search)
InsideContent(preview.cleanup)
Disjoint(preview.search,preview.cleanup)
for _, nativeSlot in ipairs(grid.slots) do
 InsideContent(nativeSlot)
 Disjoint(nativeSlot,preview.search)
 Disjoint(nativeSlot,preview.cleanup)
end
InsideContent(preview.sessionJump)
Disjoint(preview.sessionJump,preview.goldJump)
assert(preview.chrome[2].sublevel > preview.chrome[1].sublevel and preview.chrome[3].layer == "BORDER"
 and preview.chrome[6].layer == "ARTWORK", "preview chrome does not follow the live draw order")
for _, look in ipairs({1, 3, 2, 5, 6}) do
 W.config.look = look
 for key, value in pairs(W.NS.BagsLookPresets[look]) do W.config[key] = value end
 ui.refreshPreview()
 local body, line = preview.chrome[2], preview.chrome[4].color
 local r, g, b = W.S.RGB(W.config.backgroundColor)
 local ar, ag, ab = W.S.RGB(W.config.accentColor)
 local opacity = W.config.backgroundOpacity / 100
 assert(line[1] == ar and line[2] == ag and line[3] == ab, "preview kept the old preset accent")
 if look == 3 then
  local gradient = body.gradient
  assert(gradient[1] == "VERTICAL" and gradient[2].r == r and gradient[2].a == opacity * .88
   and gradient[3].r == r * .85, "Forever preset lacks the live glass gradient")
 elseif body.gradient then
  local flat = body.gradient[2]
  assert(flat == body.gradient[3] and flat.r == r and flat.g == g and flat.b == b and flat.a == opacity,
   "live preset color or opacity did not replace the glass gradient")
 else
  assert(body.color[1] == r and body.color[2] == g and body.color[3] == b and body.color[4] == opacity,
   "preview kept the old preset background")
 end
end
for key, value in pairs(originalLook) do W.config[key] = value end
W.config.inventoryView = W.NS.BagsView.CATEGORIES
ui.refreshPreview()
assert(not grid.frame:IsShown() and preview.slots[9]:IsShown(), "Blizzard grid survives a return to Suite categories")
assert(not scaleGrip:IsVisible(), "Blizzard grip survives in the Suite preview")
for _, presentation in ipairs({1,2}) do
W.config.windowPresentation=presentation
for _,columns in ipairs({8,12,20}) do
 for _,view in ipairs({1,2,3,4}) do
  ui.selected="bags";W.config.inventoryColumns=columns;W.config.inventoryView=view;ui.refreshPreview();CurrentItems()
  if view==4 then
   assert(not preview.equipped:IsShown(),"native-grid sample retains Suite equipped drawer")
   for _,button in ipairs(preview.viewButtons) do assert(not button:IsShown(),"native-grid sample retains Suite view tabs") end
  else assert(preview.equipped:IsShown(),"Suite sample loses equipped drawer") end
  InsideContent(preview.search);InsideContent(preview.equipped);InsideContent(preview.cleanup);InsideContent(preview.goldJump)
  InsideContent(preview.finance)
  Disjoint(preview.cleanup,preview.goldJump)
  Disjoint(preview.finance,preview.goldJump)
  Disjoint(preview.finance,preview.freeJump)
  Disjoint(preview.finance,preview.sessionJump)
  Disjoint(preview.finance,preview.cleanup)
  assert(preview.sessionJump:IsShown()==preview.session:IsShown(),"gold period target visibility differs from its text")
  InsideContent(preview.sessionJump)
  Disjoint(preview.freeJump,preview.sessionJump)
  if presentation==2 and view~=4 then
   assert(preview.geometry.panel and preview.chrome.feather:IsShown() and not preview.title:IsShown(), "sample lost panel style")
  else assert(not preview.geometry.panel, "compact/native sample uses panel") end
  preview.categories:GetScript("OnClick")();assert(focused=="sidebar","the category sidebar misses its part")
  preview.goldJump:GetScript("OnClick")();assert(focused=="finance","gold target misses finance")
  preview.cleanup:GetScript("OnClick")();assert(focused=="buttons","bag cleanup misses the Window buttons part")
 end
end
end
ui.selected="bags";W.config.inventoryView=1;ui.refreshPreview()
focused=nil
preview.sessionJump:GetScript("OnEnter")();GuideIs(preview.sessionJump,1)
preview.sessionJump:GetScript("OnClick")();GuideIs(preview.sessionJump,2)
-- A click selects the Gold summary part (its gold period is that part's text setting).
assert(focused=="sessionGold" and exact==nil,"session gold misses the Gold summary part")
W.config.goldPeriod=2;ui.refreshPreview()
assert(preview.session:GetText():match("^Today ") and preview.sessionJump:IsShown(),"Today loses the gold period target")
W.config.goldPeriod=3;ui.refreshPreview()
assert(preview.session:GetText():match("^Session .+\nToday ") and preview.sessionJump:IsShown(),
 "Both does not show both periods in the clickable preview")
InsideContent(preview.sessionJump)
Disjoint(preview.sessionJump,preview.freeJump)
Disjoint(preview.sessionJump,preview.categories)
W.config.showSessionGold=false;ui.refreshPreview();GuideIs(nil)
assert(not preview.sessionJump:IsShown(),"hidden gold period retains its hit target")
W.config.showSessionGold=true;ui.refreshPreview()
preview.equipped:GetScript("OnClick")();GuideIs(preview.equipped,2)
W.config.hideSearchBar=true
ui.selected="bank";ui.refreshPreview();GuideIs(nil)
for _,view in ipairs({1,2,3,4}) do
 ui.selected="bank";W.config.bankView=view;ui.refreshPreview();CurrentItems()
 assert(not preview.equipped:IsShown() and not preview.goldJump:IsShown() and not preview.chrome.goldLabel:IsShown(),
 "bank preview retains bag-only targets")
 assert(not preview.sessionJump:IsShown(),"bank preview retains the gold period target")
 assert(preview.search:IsShown(),"hiding bag search also hid the bank search preview")
 for _,button in ipairs(preview.viewButtons) do assert(not button:IsShown(),"bank preview retains bag tabs") end
 if view==1 then
  local native=assert(preview.nativeBank,"Bank tabs still previews the combined bank")
  assert(native.frame:IsVisible() and #native.slots==12 and preview.title:GetText()==(BANK or "Bank"),
   "Bank tabs has no native sample")
  local firstX,firstY=W.Rect(native.slots[1]);local secondX,secondY=W.Rect(native.slots[2])
  local thirdX=W.Rect(native.slots[3])
  assert(firstY==secondY and thirdX-secondX>secondX-firstX,"Bank tabs lost Blizzard's paired columns")
  assert(not preview.cleanupLabel:IsShown() and not preview.free:IsShown(),"Bank tabs retains the organized bank footer")
 else
  assert(not preview.nativeBank.frame:IsShown(),"organized view retains the native sample")
  assert(preview.cleanupLabel:GetText()=="Manage bank tabs","organized bank footer shows bag cleanup")
 end
 preview.search:GetScript("OnClick")();assert(focused=="bank","bank search opens bag settings")
 GuideIs(preview.search,2)
 preview.categories:GetScript("OnClick")();assert(focused=="bank","bank categories open bag settings")
 preview.cleanup:GetScript("OnClick")();assert(focused=="bank","bank footer opens bag settings")
 InsideContent(preview.search);InsideContent(preview.cleanup)
end
before=paints;ui.header:Hide();W.config.accentColor="00ff00";ui.refreshPreview()
assert(paints==before,"hidden preview repaints")
ui.header:Show();ui.refreshPreview();assert(paints>before,"reshown preview fails to refresh")
-- True preview (editor pattern v2): no captioned border example row; the
-- border widths show on the real sample slots, whose Blizzard grid holds
-- item and empty slots.
ui.selected="appearance"
W.config.inventoryView=W.NS.BagsView.BLIZZARD_GRID
W.config.slotBorderWidth=0;W.config.emptySlotBorderWidth=0
ui.refreshPreview()
assert(preview.borderExamples==nil,"the preview draws the captioned border example row")
assert(preview.footer:GetText()=="","the preview shows a sample caption under the window")
local itemSlot,emptySlot=grid.slots[1],grid.slots[4]
assert(itemSlot:IsVisible() and emptySlot:IsVisible() and not emptySlot.icon:IsShown(),"Blizzard grid lacks item and empty samples")
for _,sample in ipairs({itemSlot,emptySlot}) do
 for _,edge in ipairs(sample.slotEdges) do assert(not edge:IsShown(),"zero border is still drawn in preview") end
end
local ix,iy,iw,ih=W.Rect(itemSlot.icon)
local sx,sy,sw,sh=W.Rect(itemSlot)
assert(ix==sx and iy==sy and iw==sw and ih==sh,"zero border preview retains an inset outline")
W.config.slotBorderWidth=2;W.config.emptySlotBorderWidth=4
ui.refreshPreview()
assert(itemSlot.slotEdges[1]:GetHeight()==2 and emptySlot.slotEdges[1]:GetHeight()==4,
 "preview ignores independent border widths")
W.config.inventoryView=1;ui.refreshPreview()
-- Slot details the runtime draws appear only while their setting is on, at
-- the runtime anchors and sizes (InventoryDetails.lua:263-294).
local function Detail(field,on,size)
 local shown=0
 for id,slot in pairs(preview.slots) do
  local label=preview.details[slot] and preview.details[slot][field]
  if label and label:IsShown() then
   assert(on and slot:IsShown(),"slot detail "..field.." drawn although off: "..id)
   assert(not size or select(2,label:GetFont())==size,"slot detail "..field.." ignores its text size")
   shown=shown+1
  end
 end
 assert(not on or shown>0,"slot detail "..field.." missing although on")
end
for _,on in ipairs({true,false}) do
 W.config.showUpgradeTrack,W.config.showEquipmentSetNames=on,on
 W.config.showTransmogStatus,W.config.showTransmogBadges=on,on
 W.config.upgradeTextSize,W.config.equipmentSetNameSize=on and 11 or 9,on and 10 or 8
 ui.refreshPreview()
 -- Forever has no upgrade ranks: a saved switch draws none.
 Detail("upgrade",on and not W.NS.Client.isForever,W.config.upgradeTextSize)
 Detail("setName",on,W.config.equipmentSetNameSize)
 Detail("transmogBadge",on)
end
if not W.NS.Client.isForever then
 W.config.showBindBadge=true;ui.refreshPreview();Detail("bindBadge",true)
 W.config.showBindBadge=false;ui.refreshPreview();Detail("bindBadge",false)
end
-- The sidebar lists the runtime's rows: All items, Pinned items, then each
-- model group with its count; a category that is off is not listed.
local presentation,rows=W.config.windowPresentation,W.config.inventoryRows
do
 local label = preview.categoryLabel
 local measure, fullHeight = label.GetStringHeight, W.config.panelFullHeight
 function label:GetStringHeight()
  local lines = 0
  for line in (self:GetText() .. "\n"):gmatch("(.-)\n") do
   lines = lines + math.max(1, math.ceil(#line * 7 / self:GetWidth()))
  end
  return lines * 14
 end
 W.config.windowPresentation=W.NS.BagsPresentation.PANEL
 W.config.inventoryView=W.NS.BagsView.CATEGORIES
 W.config.inventoryRows=9
 W.config.panelFullHeight=false
 ui.refreshPreview()
 assert(label:GetStringHeight() + 6 <= preview.categories:GetHeight(), "wrapped sidebar reaches session gold")
 assert(not preview.free.wordWrap and preview.free:GetWidth() >= preview.free:GetStringWidth(), "free slots wrap in the footer")
 Disjoint(preview.freeJump,preview.goldJump)
 label.GetStringHeight, W.config.panelFullHeight = measure, fullHeight
end
W.config.windowPresentation=W.NS.BagsPresentation.WINDOW
W.config.inventoryView=W.NS.BagsView.CATEGORIES;W.config.inventoryRows=12;ui.refreshPreview()
assert(preview.snapshot.model.groupsByKey.consumables,"fixture: the sample has no consumables")
local sidebar=preview.categoryLabel:GetText()
assert(sidebar:find("^All items\n\nPinned items %(2%)\n\n") and sidebar:find("Consumables (4)",1,true),
 "the sidebar misses the runtime's rows or an enabled category")
W.config.showPinned=false;ui.refreshPreview()
assert(not preview.categoryLabel:GetText():find("Pinned items",1,true),"the sidebar lists Pinned items while off")
W.config.showPinned=true;ui.refreshPreview()
W.config.category_consumables=false;ui.refreshPreview()
assert(not preview.categoryLabel:GetText():find("Consumables",1,true),"the sidebar lists a category that is off")
W.config.category_consumables=true
W.config.windowPresentation,W.config.inventoryRows=presentation,rows
W.config.inventoryView=1;ui.refreshPreview()
W.config.combineReagentBag=true;ui.refreshPreview()
assert(preview.snapshot.model.groupsByKey.reagentBag,"combined reagent section missing from preview")
W.config.combineReagentBag=false;ui.refreshPreview()
assert(not preview.snapshot.model.groupsByKey.reagentBag,"disabled integration persists in preview")
W.config.inventoryView = W.NS.BagsView.REAGENT_SECTION
W.config.inventoryRows = 8
ui.refreshPreview()
local groups = preview.snapshot.model.groups
assert(groups[1].key == "all" and groups[2].key == "reagentBag", "sectioned preview did not place reagents below the bags")
if W.NS.Client.isForever then
 assert(groups[3] and groups[3].key == "keyring", "Forever preview did not place the keyring below reagents")
 local key = preview.snapshot.keyringItem
 local slot = preview.slots[key.itemID]
 assert(slot and slot:IsVisible() and slot.icon:GetTexture() == key.icon, "the preview did not render the key")
 assert(slot.level:GetText() == "", "the preview key showed an item level")
else
 assert(#groups == 2, "Retail preview showed a keyring")
end

-- The shell's preview column (pattern v2) replaced the workspace's tab row and
-- fixed header: the sample hangs in its pane, follows the sample switch
-- (ui.selected) and never lays out tabs or reserves a header height.
assert(ui.layoutTabContent == nil and P.reservedHeight == nil, "the preview still lays out the old workspace header")
assert(preview.stage:GetParent() == ui.header, "the sample is not inside its preview pane")
-- The sample sits at the pane's left edge (never pushed to the far right) and the window, its
-- click target, outline and grip handle, is exactly the sample, at most 1:1.
do
 local point,relative=preview.content:GetPoint(1)
 local scale=preview.content:GetScale()
 assert(point=="TOPLEFT" and relative==preview.window and scale<=1,"the sample is not at the pane's left")
 assert(math.abs(preview.window:GetWidth()-math.ceil(preview.content:GetWidth()*scale))<1
  and preview.window:GetWidth()<=preview.width+.5,"the window is not exactly the sample")
end
before = paints
ui.selected = "bank"; ui.refreshPreview()
assert(paints == before + 1 and preview.borderExamples == nil, "the Bank sample did not repaint or shows border samples")
ui.selected = "bags"; ui.refreshPreview()
assert(paints == before + 2 and preview.borderExamples == nil, "returning to the Bags sample did not repaint")
-- Live samples (BagsPreviewMotion.lua, as MSUF_Suite_Bags animates the window): the view tab
-- selection travels to the chosen view, the window eases to a new size, a tab fades on hover;
-- animations Off snaps every sample.
assert(loadfile(root.."/MSUF_Suite_Options/Menu/PreviewMotion.lua"))("Options",P)
assert(loadfile(root.."/MSUF_Suite_Options/Pages/Bags/BagsPreviewMotion.lua"))("Options",P)
ui.preview,ui.motion=preview,P.PreviewMotion.New(ui.header)
function ui:Painted() P.BagsPreviewMotion.Painted(self) end
local ANIM=W.NS.BagsAnimation
W.config.animationMode=ANIM.SIMPLE;W.config.windowPresentation=W.NS.BagsPresentation.WINDOW
W.config.inventoryView=1;W.config.inventoryColumns=12;ui.refreshPreview()
local tabs=assert(ui.tabSelection,"the view tabs have no selection fill")
assert(tabs.at==preview.viewButtons[1] and tabs.frame:IsShown(),"the selection fill is not on the chosen view")
W.config.inventoryView=2;ui.refreshPreview()
assert(ui.motion.groups.tabTravel==tabs.group and tabs.group:IsPlaying() and tabs.at==preview.viewButtons[1]
 and tabs.move.x==preview.viewButtons[2]:GetLeft()-preview.viewButtons[1]:GetLeft() and tabs.move.valueSetDuration==.12,
 "the view tab selection does not travel to the chosen view")
tabs.group:Finish()
assert(tabs.at==preview.viewButtons[2] and ui.motion.groups.tabTravel==nil,"the selection did not rest on its tab")
local oldWidth=preview.content:GetWidth()
W.config.inventoryColumns=16;ui.refreshPreview()
local ease=ui.motion.movers.resizeEase
assert(ease and math.abs(preview.content:GetWidth()-oldWidth)<.01,"the window does not ease to its new size")
assert(ease(.06)==true and ease(.1)==false and preview.content:GetWidth()>oldWidth,"the size ease never arrives")
local tab=preview.viewButtons[3]
assert(tab.surface and tab.surface:GetAlpha()==.7,"a view tab has no hover surface")
tab:GetScript("OnEnter")()
local hover=ui.motion.groups.hoverFade3
assert(hover and hover:IsPlaying() and hover.fade.valueSetToAlpha==1,"a view tab does not fade on hover")
hover:Finish();assert(ui.motion.groups.hoverFade3==nil and tab.surface:GetAlpha()==1,"the hover fade did not arrive")
W.config.animationMode=ANIM.OFF;W.config.inventoryView=1;W.config.inventoryColumns=12;ui.refreshPreview()
assert(tabs.at==preview.viewButtons[1] and not ui.motion.groups.tabTravel and not ui.motion.movers.resizeEase,
 "animations Off still animate the preview")
tab:GetScript("OnLeave")();assert(tab.surface:GetAlpha()==.7 and not ui.motion.groups.hoverFade3,"Off still fades on hover")
assert(not ui.motion.armed,"the preview driver runs while nothing moves")
assert(W.calls.info==0 and W.calls.quest==0,"representative menu preview scans inventory")
ui.frame=ui.header
W.config.animationMode=ANIM.SIMPLE
P.BagsPreviewMotion.Replay(ui)
assert(ui.revealGroup:IsPlaying(),"Animate does not replay the bag opening")
ui.revealGroup:Finish()
W.config.animationMode=ANIM.OFF
P.BagsPreviewMotion.Replay(ui)
assert(not ui.revealGroup:IsPlaying(),"Animate ignores motion settings")
local problems = {}
local function Need(ok, what) if not ok then problems[#problems+1]=what end end
if preview.nativeBank then
 for i=1,6 do
  local icon=preview.nativeBank.icons and preview.nativeBank.icons[i]
  Need(icon and icon.texture==preview.snapshot.items[i].icon, "bank icon "..i)
 end
end
ui.selected="bags"
local original=W.config.inventoryView
preview.width,preview.maxHeight=800,760
ui.showcase="bags"
ui.refreshPreview()
Need(not preview.reagentScale and not preview.categories:IsShown() and not preview.viewButtons[1]:IsShown(), "single backpack")
Need(preview.content:GetScale()>1 and preview.window:GetPoint(1)=="CENTER", "large centered sample")
for i,name in ipairs({"Recent items","Equipment","Consumables","Reagents","Junk"}) do
 Need(preview.groups[i] and preview.groups[i].label:GetText()==name,name)
end
Need(preview.slots[3].level:GetPoint(1)=="BOTTOM" and preview.slots[3].arrow:GetPoint(1)=="TOPRIGHT","mark placement")
Need(preview.equipment and preview.equipment:IsShown(),"equipment outline")
Need(preview.session:IsShown() and preview.session:GetText():find("since login"),"session gold")
ui.showcase="search";ui.refreshPreview()
Need(preview.searchLabel:GetText()~="Search items","search example")
ui.showcase="new";ui.refreshPreview()
Need(preview.slots[1]:GetAlpha()==1 and preview.slots[3]:GetAlpha()<1,"new items emphasis")
ui.showcase="full";ui.refreshPreview()
Need(preview.free:GetText()=="0 free","full bags")
ui.showcase=nil;ui.refreshPreview()
Need(W.config.inventoryView==original and preview.slots[1]:GetAlpha()==1,"sample leaked")
Need(preview.cleanup:IsShown(),"clean up button after the item marks")
ui.showcase="looks";ui.refreshPreview()
ui.showcase,ui.selected=nil,"bank";ui.refreshPreview()
Need(preview.cleanup:IsShown(),"bank tabs button after the looks")
assert(#problems==0,table.concat(problems,", "))
print("independent Bags menu geometry/routing/cold/hidden/provider checks passed: "..(arg[2] or "Mainline"))
