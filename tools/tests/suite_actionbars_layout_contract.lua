local root=assert(arg[1],"repository root required")
-- The client's securecallfunction reports an error and returns nothing;
-- this stand-in lets errors raise, so a failing callback fails the test.
securecallfunction = function(callback, ...) return callback(...) end
-- Offline contract for the action bar layout math, slot/page tables, bar 1
-- paging drivers (Retail and Forever), visibility drivers and key text.
-- The grid is checked against an independent implementation of the layout
-- contract the menu preview shares.
local Suite={}
MSUFSuite=Suite
MSUF_NS={Client={Family="Mainline",Flavor="Mainline",SupportsEvent=function() return true end}}
SlashCmdList={}
InCombatLockdown=function() return false end
UnitClass=function() return "Warrior","WARRIOR" end
C_ClassColor={GetClassColor=function() return {r=.78,g=.61,b=.43} end}
MSUF_PixelLayoutRegion=function(frame) return frame end
SecureHandlerSetFrameRef=function() end
RegisterStateDriver=function() end
local created=0
CreateFrame=function() created=created+1;return {SetScript=function() end,RegisterEvent=function() end} end
UIParent={GetEffectiveScale=function() return 1 end,GetWidth=function() return 1024 end,GetHeight=function() return 768 end}
GetPhysicalScreenSize=function() return 1024,768 end
for _,file in ipairs({"Platform","Database","SuiteCatalog","Catalog/ActionBars","Bindings",
    "Catalog/ActionBarConditions","CharacterTabs","CharacterBindings",
    "Catalog/DataTexts","Catalog/Bags","NameplateStyle","SuiteMigrations","Suite"}) do
    assert(loadfile(root.."/MSUF_Suite/Core/"..file..".lua"))("MSUF_Suite",Suite)
end
assert(loadfile(root .. "/MSUF_Suite/Core/GlowBorder.lua"))("MSUF_Suite", Suite)
assert(loadfile(root.."/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite",Suite)
dofile(root.."/tools/tests/suite_test_support.lua").SquareShape(root,Suite)
assert(Suite.Database.Initialize(nil));Suite.Suite.Normalize(Suite.DB)
local private={}
-- Blizzard builds its shared font objects at startup on every client.
GameFontHighlightSmall = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", MSUFSuite)
for _,file in ipairs({"Surfaces","Runtime","EditMode"}) do
    assert(loadfile(dofile(root .. "/tools/tests/runtime_files.lua")(root, file)..".lua"))("MSUF_Suite_Modules",private)
end
local files={"Bootstrap","Bars","Decorations","Blizzard","Paging","VirtualActions","Visibility",
    "Bindings","Style","VirtualPaint","Paint","NativeButtons","Flush","Events","Controller"}
for _,file in ipairs(files) do assert(loadfile(root.."/MSUF_Suite_ActionBars/"..file..".lua"))("MSUF_Suite_ActionBars",private) end
local S,AB=Suite.Suite,private.ActionBars
assert(created==0,"loading the runtime created frames")
assert(S.instances.actionbars==AB.M,"module not installed")
for i=1,12 do
    assert(S.Config("actionbars")["bar"..i.."Visibility"]==4,
        "fallback layout did not start on mouseover: "..i)
end

-- A first install must keep unplaced/hidden bars reachable and reject a
-- native anchor that would put the Suite-sized bar outside the screen.
do
    local function Native(x,y,shown,scale)
        return {GetCenter=function() return x,y end, IsShown=function() return shown end,
            GetEffectiveScale=function() return scale or 1 end,
            numRows=1,numButtonsShowable=12,isHorizontal=true,buttonPadding=2}
    end
    local state={
        {frame=Native(623,400,true)}, {frame=Native(9999,9999,false),toggle=false},
        {frame=Native(-500,384,true),toggle=true}, {frame=Native(1000,400,true),toggle=true},
        {frame=Native(768,576,true,2/3),toggle=true},
    }
    local values=AB.BuildImport(state)
    local center=Suite.ActionBarEnum.POINT.CENTER
    assert(values.imported and values.bar1Point==center and values.bar1X==111 and values.bar1Y==16,
        "first install discarded valid Blizzard geometry")
    for _,index in ipairs({2,3,4,6,7,8,9,10}) do
        local p="bar"..index
        assert(values[p.."Point"]==center and values[p.."X"]==0 and values[p.."Y"]==0,
            "unplaced or offscreen first-install bar was not centered: "..index)
        assert(values[p.."Visibility"]==nil,"position recovery changed visibility")
    end
    assert(values.bar5X==0 and values.bar5Y==0,"first import ignored effective scale")
    local c = S.Config("actionbars")
    local shape, round, size, percent = c.buttonShape, c.bar1RoundButtons, c.bar1Size, c.bar1HeightPercent
    c.buttonShape, c.bar1RoundButtons, c.bar1Size, c.bar1HeightPercent = AB.ENUM.BUTTON_SHAPE.SQUARE, false, 20, 50
    local function ImportY(y)
        local frame = Native(512, y, true)
        frame.numRows, frame.numButtonsShowable, frame.buttonPadding = 2, 2, -10
        return AB.BuildImport({ { frame = frame } }).bar1Y
    end
    assert(ImportY(762.5) == 378.5 and ImportY(763) == 0, "import must fit the full eleven-pixel header")
    c.buttonShape, c.bar1RoundButtons, c.bar1Size, c.bar1HeightPercent = shape, round, size, percent
    state[1].frame=Native(0/0,400,true)
    values=AB.BuildImport(state)
    assert(values.bar1X==0 and values.bar1Y==0,"invalid native geometry lost center fallback")
end

------------------------------------------------------------------ tables
local expectedSlots={1,61,49,25,37,145,157,169,13}
for i=1,9 do assert(AB.FIRST_SLOT[i]==expectedSlots[i],"slot table changed for bar "..i) end
assert(AB.FIRST_SLOT[10]==nil,"bar 10 must not own a native action page")
-- The native fixed bars show one whole page.
for i=2,9 do assert((AB.FIRST_SLOT[i]-1)%12==0,"bar "..i.." does not start a page") end
assert(AB.COMMANDS[1]=="ACTIONBUTTON" and AB.COMMANDS[2]=="MULTIACTIONBAR1BUTTON" and AB.COMMANDS[8]=="MULTIACTIONBAR7BUTTON")
assert(AB.COMMANDS[9]=="MSUFSUITE_BAR9_BUTTON" and AB.COMMANDS[10]=="MSUFSUITE_BAR10_BUTTON")
assert(AB.COMMANDS[11]=="SHAPESHIFTBUTTON" and AB.COMMANDS[12]=="BONUSACTIONBUTTON")
assert(BINDING_HEADER_MSUFSUITE=="MSUF Suite" and BINDING_NAME_MSUFSUITE_BAR9_BUTTON1=="Action bar 9 button 1")
assert(BINDING_NAME_MSUFSUITE_BAR10_BUTTON12=="Action bar 10 button 12" and BINDING_HEADER_MSUFSUITE_BAR10=="Action bar 10")
local xml=assert(io.open(root.."/MSUF_Suite/Bindings.xml","rb")):read("*a")
local commands=0
for bar,button in xml:gmatch('name="MSUFSUITE_BAR(%d+)_BUTTON(%d+)"') do
    commands=commands+1
    assert(_G["BINDING_NAME_MSUFSUITE_BAR"..bar.."_BUTTON"..button],"binding without a label")
end
local emptyCommands=0
for tag in xml:gmatch('<Binding%s+name="MSUFSUITE_BAR%d+_BUTTON%d+"[^>]*>') do
    if tag:match('/>$') then emptyCommands=emptyCommands+1 end
end
assert(commands==24 and emptyCommands==24,"Bindings.xml must declare 24 action bar commands without bodies")
assert(BINDING_NAME_MSUFSUITE_TOGGLE_FRIENDLY_NPCS and xml:find('name="MSUFSUITE_TOGGLE_FRIENDLY_NPCS"',1,true),
    "friendly NPC toggle binding is missing")
-- Every Suite binding sits in the MSUF Suite category, each header names a
-- label global (12.x draws it as a spacer row), every body reaches the Suite
-- table only through nil guards, and the file indents with tabs.
local bindings=0
for tag,body in xml:gmatch('(<Binding%s[^>]*>)(.-)</Binding>') do
    bindings=bindings+1
    for call in body:gmatch("MSUFSuite%.Suite%.(%w+)%(") do
        assert(body:find("MSUFSuite and MSUFSuite.Suite and MSUFSuite.Suite."..call.." then",1,true),
            "binding body calls MSUFSuite.Suite."..call.." without the nil guards: "..tag)
    end
end
for tag in xml:gmatch('<Binding%s[^>]*>') do
    local name = assert(tag:match('name="([^"]+)"'))
    if name:match("^MSUFSUITE_CHARACTER_FROM_") then
        assert(tag:find('hidden="true"',1,true) and not tag:find("category=",1,true), "visible delegate: "..tag)
    else
        local category = name:match("^MSUFSUITE_CHARACTER_") and "CHARACTER_BUTTON" or "MSUF Suite"
        assert(tag:match('category="([^"]+)"') == category, "wrong binding category: "..tag)
    end
    local header=tag:match('header="([%w_]+)"')
    assert(not header or type(_G["BINDING_HEADER_"..header])=="string","binding header without a label: "..tag)
end
assert(bindings>=15 and xml:find('name="MSUFSUITE_TOGGLE_BAR1" header="',1,true),
    "the bar toggles start without a header spacer")
for line in xml:gmatch("[^\n]+") do assert(not line:find("^ "),"Bindings.xml indents with spaces: "..line) end
-- The page handler assigns index + (page - 1) * 12; the Lua mirror agrees.
local bar={buttons={}}
for i=1,12 do bar.buttons[i]={index=i} end
for page=1,18 do
    AB.PageSlots(bar,page)
    for i=1,12 do assert(bar.buttons[i].slot==i+(page-1)*12) end
end
AB.PageSlots(bar,"vehicle");assert(bar.page==1 and bar.buttons[12].slot==12,"a non-numeric page must fall back to page 1")
assert(AB.SNIPPET.PAGE_CHILD:find("(page-1)*12",1,true),"page rewrite formula changed")

------------------------------------------------------------------ layout
-- Independent reference of the lead's contract.
local function Reference(n,rows,vertical,start)
    local r=math.min(math.max(rows,1),n)
    local columns,rowCount
    if vertical then columns,rowCount=math.ceil(n/r),math.min(r,n) else local per=math.ceil(n/r);columns,rowCount=per,math.ceil(n/per) end
    local cells={}
    for i=0,n-1 do
        local col,row
        if vertical then row,col=i%r,math.floor(i/r) else local per=math.ceil(n/r);col,row=i%per,math.floor(i/per) end
        if start==2 or start==4 then col=columns-1-col end
        if start==3 or start==4 then row=rowCount-1-row end
        cells[i+1]={col,row}
    end
    return columns,rowCount,cells
end
local checked=0
for n=1,12 do
    for rows=1,12 do
        for _,vertical in ipairs({false,true}) do
            for start=1,4 do
                local columns,rowCount,r=AB.Grid(n,rows,vertical)
                local refColumns,refRows,cells=Reference(n,rows,vertical,start)
                assert(columns==refColumns and rowCount==refRows,("grid %d/%d/%s"):format(n,rows,tostring(vertical)))
                -- The options preview draws with the core's copy (Core/Catalog/ActionBars.lua).
                local coreColumns,coreRows,coreR=Suite.ActionBarGrid(n,rows,vertical)
                assert(coreColumns==columns and coreRows==rowCount and coreR==r,
                    ("the preview grid differs from the bar's: %d/%d/%s"):format(n,rows,tostring(vertical)))
                local seen={}
                for i=0,n-1 do
                    local col,row=AB.Cell(i,columns,rowCount,r,vertical,start)
                    assert(col==cells[i+1][1] and row==cells[i+1][2],("cell %d of %d/%d/%s/%d"):format(i,n,rows,tostring(vertical),start))
                    local coreCol,coreRow=Suite.ActionBarCell(i,columns,rowCount,r,vertical,start)
                    assert(coreCol==col and coreRow==row,("the preview cell differs from the bar's: %d of %d/%d"):format(i,n,rows))
                    assert(col>=0 and col<columns and row>=0 and row<rowCount)
                    local key=col..":"..row
                    assert(not seen[key],"two buttons share a cell");seen[key]=true
                end
                checked=checked+1
            end
        end
    end
end
assert(checked==12*12*2*4)
-- Spot checks: rows first fills a row before the next; columns first fills
-- a column; start corners mirror.
local c,r,rr=AB.Grid(12,5,false);assert(c==3 and r==4 and rr==5,"12 buttons in 5 rows use 4 rows of 3")
c,r=AB.Grid(12,5,true);assert(c==3 and r==5,"12 buttons, 5 per column")
assert(select(1,AB.Cell(1,3,4,5,false,1))==1 and select(2,AB.Cell(3,3,4,5,false,1))==1)
assert(select(2,AB.Cell(1,3,5,5,true,1))==1 and select(1,AB.Cell(5,3,5,5,true,1))==1)
local col,row=AB.Cell(0,12,1,1,false,4);assert(col==11 and row==0,"bottom right mirrors both axes")
col,row=AB.Cell(0,1,12,12,true,3);assert(col==0 and row==11,"bottom left mirrors rows")

-- Header geometry through LayoutBar with plain frame stubs.
local function Region()
    local region={points={}}
    function region:SetSize(w,h) self.width,self.height=w,h end
    function region:ClearAllPoints() self.points={} end
    function region:SetPoint(...) self.points[#self.points+1]={...} end
    function region:GetCenter() return 512,100 end
    function region:SetAttribute(k,v) self[k]=v end
    function region:GetAttribute(k) return self[k] end
    function region:EnableMouse(v) self.mouse=v end
    function region:Hide() self.shown=false end
    function region:Show() self.shown=true end
    function region:SetColorTexture(...) self.color={...} end
    return region
end
AB.M.config=S.Config("actionbars")
local config=AB.M.config
local header=Region()
local layout={index=4,key=AB.KEYS[4],header=header,buttons={},owned=false,background=Region()}
for i=1,12 do layout.buttons[i]={button=Region(),index=i} end
config.bar4Buttons,config.bar4Rows,config.bar4Size,config.bar4Spacing=7,3,20,-4
config.bar4Vertical,config.bar4Start=false,4
config.bar4Point,config.bar4X,config.bar4Y=9,-12,34
AB.LayoutBar(layout)
-- 7 buttons in 3 rows: 3 per row, 3 rows; step 16; bar 3*20-2*4 wide.
assert(header.width==52 and header.height==52,"bar size uses size and negative spacing")
assert(header.points[1][1]=="BOTTOMRIGHT" and header.points[1][2]==UIParent and header.points[1][3]=="BOTTOMRIGHT")
assert(header.points[1][4]==-12 and header.points[1][5]==34,"anchor offsets")
local first=layout.buttons[1].button.points[1]
assert(first[1]=="TOPLEFT" and first[4]==32 and first[5]==-32,"bottom right start places button 1 in the last cell")
local seventh=layout.buttons[7].button.points[1]
assert(seventh[4]==32 and seventh[5]==0,"row 2 (0-based) mirrored to the top row")
assert(#layout.buttons[8].button.points==0,"buttons beyond the count keep no layout")
assert(layout.buttons[1].button.width==20 and layout.count==7)
assert(layout.background.shown==false,"background hidden while disabled")
config.bar4Background,config.bar4BackgroundPadding,config.bar4BackgroundColor,config.bar4BackgroundAlpha=true,3,"ff0000",40
AB.LayoutBar(layout)
local bg=layout.background
assert(bg.shown and bg.points[1][4]==-3 and bg.points[1][5]==3 and bg.color[1]==1 and bg.color[4]==.4)
-- Short action buttons can overlap, but adjacent rows must keep their order.
do
    local saved = SecureHandlerExecute
    SecureHandlerExecute = function() end
    local c = {}
    for key, value in pairs(config) do c[key] = value end
    AB.M.config, layout.owned = c, true
    c.buttonShape, c.bar4RoundButtons, c.bar4HeightPercent = AB.ENUM.BUTTON_SHAPE.SQUARE, false, 50
    local function CheckRows(gap, step, height)
        c.bar4Spacing = gap
        AB.LayoutBar(layout)
        local anchor = layout.buttons[1].button.points[1]
        assert(anchor[5] == -2 * step and layout.buttons[7].button.points[1][5] == 0, "bottom-up rows collapsed or reversed")
        assert(header.height == height + 2 * step and layout.height == height, "header does not enclose all rows")
        assert(anchor[4] == 2 * (c.bar4Size + gap) and c.bar4Spacing == gap, "horizontal or saved spacing changed")
    end
    CheckRows(-4, 6, 10)
    CheckRows(-10, 1, 10)
    c.bar4Size, c.bar4HeightPercent = 16, 40
    CheckRows(-10, 1, 6)
    c.bar4RoundButtons = true
    CheckRows(-10, 6, 16)
    AB.M.config, layout.owned, SecureHandlerExecute = config, false, saved
end
-- A profile from a larger display must leave the hover area reachable.
do
    local saved = AB.bars
    AB.bars = {}
    local function Install(index, point, x, y, vertical)
        local bar = { index=index, key=AB.KEYS[index], header=Region(), buttons={}, background=Region() }
        AB.bars[index] = bar
        local k = bar.key
        config[k.Point], config[k.X], config[k.Y], config[k.Visibility] = point, x, y, 4
        config[k.Vertical], config[k.Rows], config[k.Spacing], config[k.Size] = vertical, vertical and 12 or 1, 0, 40
        AB.LayoutBar(bar)
        return bar.header
    end
    local one, two = Install(1,5,0,-700,false), Install(2,5,0,-660,false)
    local side, fixed = Install(3,8,1220,339,true), Install(5,6,0,-130,true)
    AB.FitBars()
    assert(one.points[1][5] >= -364 and two.points[1][5] >= one.points[1][5]+40, "two bars outside or stacked together")
    assert(side.points[1][4] <= 452 and fixed.points[1][4] == 0, "side bar covers another bar")
    assert(config.bar1Y == -700 and config.bar3X == 1220, "recovery overwrote the saved layout")
    config.bar1Visibility = 6
    AB.FitBars()
    assert(two.points[1][5] == -364, "disabled bar still takes space")
    local w,h = UIParent.GetWidth,UIParent.GetHeight
    UIParent.GetWidth,UIParent.GetHeight = function() return 3200 end,function() return 1800 end
    AB.FitBars()
    assert(two.points[1][5] == -660, "saved offset lost after changing screen")
    UIParent.GetWidth,UIParent.GetHeight = w,h
    AB.bars = saved
end
-- Pixel snapping rounds to physical pixels (here 1.5 UI units per pixel).
GetPhysicalScreenSize=function() return 800,512 end
assert(AB.Snap(40)==40.5 and AB.Snap(-4)==-4.5 and AB.Snap(0)==0)
GetPhysicalScreenSize=function() return 1024,768 end
-- The unit is the suite's shared one (S.PixelUnit); unknown leaves values.
do
    local unit=S.PixelUnit
    S.PixelUnit=function() return .5 end
    assert(AB.Snap(40.3)==40.5,"snapping ignores the shared pixel unit")
    S.PixelUnit=function() return nil end
    assert(AB.Snap(40.3)==40.3,"an unknown pixel unit changed the value")
    S.PixelUnit=unit
end

-- Only the bar indices the catalog knows are available.
assert(not S.ActionBarAvailable(13) and not S.ActionBarAvailable(0) and not S.ActionBarAvailable(1.5))

------------------------------------------------------------------ edges
-- Same contract as the cooldown manager's K.PlaceEdges: no width only hides
-- the edges; points and color are written when they show again.
do
    local edgeWrites=0
    local function Edge()
        local edge={}
        for _,name in ipairs({"ClearAllPoints","SetColorTexture","SetPoint","SetWidth","SetHeight"}) do
            edge[name]=function() edgeWrites=edgeWrites+1 end
        end
        function edge:SetShown(on) self.shown=on end
        return edge
    end
    local set={Edge(),Edge(),Edge(),Edge()}
    AB.PlaceEdges(set,{},0,1,0,0,1)
    assert(edgeWrites==0 and set[1].shown==false and set[4].shown==false,"hidden action bar edges were rewritten")
    AB.PlaceEdges(set,{},2,1,0,0)
    assert(edgeWrites>0 and set[1].shown and set[4].shown,"shown action bar edges were not placed")
end

------------------------------------------------------------------ paging drivers
local base="[vehicleui] vehicle; [overridebar] override; [possessbar] possess; [shapeshift] shapeshift; "
local manual="[bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; "
local forms="[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; "
do
    local migrate = assert(Suite.SuiteMigrationSteps.ActionBarTriggerPages)
    local bars = { pagingTarget = false, pageFriendly = 1, pageHostile = 6, pagingModifiers = true, pageCtrl = 1 }
    migrate({ actionbars = bars })
    assert(bars.pageFriendly == 0 and bars.savedPageFriendly == 1 and bars.pageHostile == 0
        and bars.savedPageHostile == 6, "disabled target paging lost a dormant selection")
    assert(bars.pageCtrl == 1 and bars.savedPageCtrl == 1 and bars.pageShift == 2 and bars.pageAlt == 4,
        "an enabled modifier lost page one or one of its existing defaults")
    assert(bars.pagingTarget == nil and bars.pagingModifiers == nil, "retired paging switches survived migration")
    bars.pageFriendly = bars.savedPageFriendly
    migrate({ actionbars = bars })
    assert(bars.pageFriendly == 1 and bars.pageHostile == 0 and bars.savedPageHostile == 6,
        "reapplying revision 41 changed the player's restored target page")
    local empty = {}
    migrate({ actionbars = empty })
    assert(next(empty) == nil, "a partial import fabricated paging choices")
end
local c2={disableFormPaging=false,disableSkyridingPaging=false,pageShift=0,pageCtrl=0,pageAlt=0}
assert(AB.PageDriver(c2)==base..manual..forms.."[bonusbar:5] 11; 1","default Mainline driver")
assert(not AB.CustomPaging(c2))
c2.pageFriendly=1
assert(AB.PageDriver(c2)==base.."[help] 1; "..manual..forms.."[bonusbar:5] 11; 1" and AB.CustomPaging(c2),
    "page 1 must take precedence over manual and form paging while friendly")
c2.pageFriendly=0
c2.disableFormPaging=true
assert(AB.PageDriver(c2)==base..manual.."[bonusbar:5] 11; 1" and AB.CustomPaging(c2))
-- Moonkin opt-out: bonus bar 4 alone stops paging; the forms opt-out covers it.
c2.disableMoonkinPaging=true
assert(AB.PageDriver(c2)==base..manual.."[bonusbar:5] 11; 1","the forms opt-out covers Moonkin Form")
c2.disableFormPaging=false
assert(AB.PageDriver(c2)==base..manual.."[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:5] 11; 1"
    and AB.CustomPaging(c2),"Moonkin opt-out keeps the other form pages")
c2.disableMoonkinPaging=false
c2.disableFormPaging,c2.disableSkyridingPaging=false,true
assert(AB.PageDriver(c2)==base..manual..forms.."1" and AB.CustomPaging(c2),"skyriding opt-out")
c2.disableSkyridingPaging,c2.pageShift,c2.pageCtrl,c2.pageAlt=false,6,3,4
assert(AB.PageDriver(c2)==base.."[mod:shift] 6; [mod:ctrl] 3; [mod:alt] 4; "..manual..forms.."[bonusbar:5] 11; 1")
assert(AB.CustomPaging(c2),"modifier paging must route bar 1 keys to suite buttons")
-- Forever: bonus bar 5 is the possess bar and always pages.
Suite.Client.isForever=true
c2.pageShift,c2.pageCtrl,c2.pageAlt,c2.disableSkyridingPaging=0,0,0,true
assert(AB.PageDriver(c2)==base..manual..forms.."[bonusbar:5] 11; 1" and not AB.CustomPaging(c2),"Forever keeps possess paging")
Suite.Client.isForever=false

-- Enabled fixed bars reserve their native manual pages even when their
-- visibility mode may hide them temporarily. Explicitly disabled bars
-- release those pages, including the manually selected page 2.
do
    local vis = AB.ENUM.VISIBILITY
    local config = {
        bar9Visibility = vis.MOUSEOVER, bar4Visibility = vis.NEVER, bar5Visibility = vis.COMBAT,
        pageShift = 2, pageCtrl = 3, pageAlt = 4,
        pageFriendly = 4, pageHostile = 5,
    }
    local available = "[bar:3] 3; [bar:5] 5; [bar:6] 6; "
    local expected = base .. "[mod:ctrl] 3; [harm] 5; " .. available .. forms .. "[bonusbar:5] 11; 1"
    assert(AB.PageDriver(config) == expected, "manual, modifier or target paging can borrow an enabled bar's page")
    config.pageShift, config.pageCtrl, config.pageAlt = 0, 0, 0
    config.pageFriendly, config.pageHostile = 0, 0
    assert(AB.CustomPaging(config), "Blizzard's native bindings can bypass a reserved page")
    config.bar9Visibility, config.bar5Visibility = vis.NEVER, vis.NEVER
    assert(AB.PageDriver(config) == base .. manual .. forms .. "[bonusbar:5] 11; 1"
        and not AB.CustomPaging(config), "disabled fixed bars did not release their pages")
end

------------------------------------------------------------------ visibility drivers
local modes={"show","[combat] show; hide","[combat] hide; show","fade","[combat] show; fade"}
for mode=1,5 do
    assert(AB.VisibilityDriver(1,mode,true)=="[petbattle][vehicleui] hide; "..modes[mode])
    assert(AB.VisibilityDriver(9,mode,false)=="[petbattle][vehicleui] hide; "..modes[mode])
    assert(AB.VisibilityDriver(11,mode,true)=="[petbattle][vehicleui][possessbar] hide; "..modes[mode])
    assert(AB.VisibilityDriver(12,mode,false)=="[petbattle][nopet] hide; "..modes[mode])
    assert(AB.VisibilityDriver(11,mode,false)=="hide","stance bar without forms")
end
for index=1,12 do assert(AB.VisibilityDriver(index,6,true)=="hide","Never") end
-- The spellbook/macro reveal follows the implicit hides and never shows a
-- bar that is hidden outright.
assert(AB.VisibilityDriver(1,4,true,false,true)=="[petbattle][vehicleui] hide; [nocombat] show; fade")
assert(AB.VisibilityDriver(12,1,true,false,true)=="[petbattle][nopet] hide; [nocombat] show; show")
for index=1,12 do assert(AB.VisibilityDriver(index,6,true,false,true)=="hide","the reveal showed a Never bar") end
assert(AB.VisibilityDriver(11,1,false,false,true)=="hide","the reveal showed a stance bar without forms")

------------------------------------------------------------------ key text
GetBindingText=function(key) return "<"..key..">" end
local keyText={["SHIFT-1"]="S1",["CTRL-ALT-2"]="CA2",["BUTTON4"]="M4",["SHIFT-BUTTON5"]="SM5",["MOUSEWHEELUP"]="MwU",
    ["MOUSEWHEELDOWN"]="MwD",["CAPSLOCK"]="Caps",["NUMPAD5"]="N5",["NUMPADPLUS"]="N+",["NUMPADDECIMAL"]="N.",
    ["META-Q"]="MQ",["F"]="F",["SHIFT--"]="S-",["PAD1"]="<PAD1>",["SHIFT-PADLTRIGGER"]="<SHIFT-PADLTRIGGER>"}
for key,text in pairs(keyText) do assert(S.KeyText(key)==text,key.." -> "..tostring(S.KeyText(key))) end
assert(S.KeyText(nil)=="" and S.KeyText("")=="")
assert(AB.KeyText==nil,"the action bars keep a second name for S.KeyText")
print("Action bars: slot/page tables, binding commands, layout contract (all 1152 grids), geometry, pixel snap, preview, paging and visibility drivers, key text passed")
