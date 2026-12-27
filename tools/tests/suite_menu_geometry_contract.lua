-- Real-host retained headers and Nameplates hover-art visibility across lazy tabs.
local root = assert(arg[1]):gsub("\\", "/")
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local options = ...
local mw = MenuWorld.Open(host, flavor, { locale = "deDE", clientScriptBindings = true,
    nativeButtonLifecycle = type(options) == "table" and options.nativeButtonLifecycle,
    beforeCore = function(world)
        if type(options) == "table" and options.nativeUnitInputs then MenuWorld.InstallNativeUnitInputs(world) end
        world.widgets.Methods.SetParent = function(self, parent)
            if self.parent == parent then return end
            if self.parent then
                for _,list in ipairs({self.parent.children,self.parent.regions}) do
                    for i=#list,1,-1 do if list[i]==self then table.remove(list,i) end end
                end
            end
            self.parent=parent
            if parent then
                local kind=self:GetObjectType()
                local list=(kind=="Texture" or kind=="FontString") and parent.regions or parent.children
                list[#list+1]=self
            end
        end
        for _,name in ipairs({"SetSize","SetWidth","SetHeight"}) do
            local setter=world.widgets.Methods[name]
            world.widgets.Methods[name]=function(self,...)
                local w,h=self:GetWidth(),self:GetHeight()
                setter(self,...)
                if (self._msuf2ControlKind=="segment" or self._msuf2StickyPageHeaderRecord)
                    and (self:GetWidth()~=w or self:GetHeight()~=h) then
                    MenuWorld.FireScript(self,"OnSizeChanged",self:GetWidth(),self:GetHeight())
                end
            end
        end
    end })
local env, M, world = mw.env, mw.M, mw.world
world.widgets.Methods.ClearTextureSlice = function(self)
    self.textureSliceMargins = nil
    self.textureSliceMode = nil
end
world.widgets.Methods.SetVertexOffset = function(self, index, x, y)
    self.vertexOffsets = self.vertexOffsets or {}
    self.vertexOffsets[index] = { x, y }
end
world.widgets.Methods.GetUnboundedStringWidth = function(self) return self:GetStringWidth() end
world.widgets.Methods.SetTextHeight = function(self, value) self.textHeight=value end
world.widgets.Methods.SetPointsOffset = function(self,x,y) self.pointsOffset={x,y} end
-- Lines, and the HUD AFK tab's PlayerModel sample (Pages/HUD/HUDAFKPreview.lua).
for _,name in ipairs({"SetStartPoint","SetEndPoint","SetThickness","SetUnit","SetPortraitZoom","SetRotation"}) do
    if not world.widgets.Methods[name] then world.widgets.Methods[name]=function(self,...) self[name.."Args"]={...} end end
end
env.C_SpecializationInfo = {GetSpecialization=function() return 1 end, GetActiveSpecGroup=function() return 1 end,
    GetSpecializationInfo=function() return flavor=="Forever" and 1482 or 71,"Fixture specialization" end}
-- Client visibility includes every ancestor; the generic widget stubs only
-- model each region's own shown flag.
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end, IsAddOnLoaded = function(name) local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil return loaded, loaded end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
local function Load(addon, namespace)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a"); file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
            assert(ok, tostring(message))
        end
    end
end
env.C_CVar.GetCVar = function() return "1" end
-- Blizzard's ScrollFrameTemplate brings its ScrollBar (the HUD Character panel tab's custom tabs scroll).
local createFrame = env.CreateFrame
env.CreateFrame = function(frameType, name, parent, template, ...)
    local frame = createFrame(frameType, name, parent, template, ...)
    if template == "ScrollFrameTemplate" and not frame.ScrollBar then frame.ScrollBar = createFrame("Slider", nil, frame) end
    return frame
end
world.widgets.Methods.SetHideIfUnscrollable = function(self, value) self.hideIfUnscrollable = value end
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.Config("nameplates").enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)



env.GameTooltip = {SetOwner=function() end, SetText=function() end, AddLine=function() end, Show=function() end, Hide=function() end}
local width, checks = 1300, 0
M.GetContentMetrics=function() return width,900 end
M.Theme.ReducedMotionEnabled=function() return true end
-- Reduced motion holds the action bar preview's sample cooldowns still (Cooldown:Pause / Resume), also for
-- the tests that load this world as a fixture.
world.widgets.Methods.Pause = world.widgets.Methods.Pause or function() end
world.widgets.Methods.Resume = world.widgets.Methods.Resume or function() end
local function Check(ok,message) checks=checks+1; assert(ok,message) end
local function CheckTabDivider(toolbar, selector)
    local divider = toolbar and toolbar.divider
    Check(divider and toolbar:IsVisible() and divider:IsShown(), "preview tab divider is hidden")
    for i, side in ipairs({ "LEFT", "RIGHT" }) do
        local point, relative, anchor, _, y = divider:GetPoint(i)
        Check(point == "TOP" .. side and relative == selector and anchor == "BOTTOM" .. side and y < 0,
            "preview divider is not anchored below the tab row")
    end
end
local function CheckHeader(entry)
    Check(entry.pageHeaders and #entry.pageHeaders>0, "page has no navigation header")
    local workspace=entry.context.suiteWorkspace
    -- A Basics view page is one accordion list: it has no tabs at all.
    if workspace and not workspace.flat then
        Check(workspace.chooseTab and not workspace.selector,"workspace replaced direct tabs with dropdown")
        CheckTabDivider(workspace.toolbar, workspace.tabs)
    end
    local choices=0
    for _,record in ipairs(entry.pageHeaders or {}) do
        local section=record.section
        for _,child in ipairs({section:GetChildren()}) do
            if child._msuf2ControlKind=="segment" and child.buttons then
                local _,_,_,x=child:GetPoint()
                Check((x or 0)+child:GetWidth()<=section:GetWidth()+.01,"tab strip exceeds header")
                for _,button in ipairs(child.buttons) do
                    if workspace and section==workspace.header then
                        choices=choices+1
                        Check(button:IsVisible(),"direct workspace tab is hidden")
                        local caption=button._msuf2Label
                        Check(caption._msuf2FontRole=="control","workspace tab kept its action-button font")
                        Check(button:GetWidth()>=caption:GetStringWidth()+20,"workspace caption clips at this width")
                        local selected=workspace.selected
                        MenuWorld.FireScript(button,"OnClick")
                        Check(workspace.selected==button._msuf2Value,"direct tab click did not select its area")
                        for id,group in pairs(workspace.groups) do
                            Check(group.frame:IsShown()==(id==workspace.selected),"tab click showed wrong settings group")
                        end
                        workspace.select(selected)
                    end
                    local _,relative,_,bx=button:GetPoint()
                    if relative==child then
                        Check((bx or 0)+button:GetWidth()<=child:GetWidth()+.01,"choice exceeds tab strip")
                    end
                end
            end
        end
    end
    if workspace and not workspace.flat then Check(choices==#workspace.spec.tabs,"a workspace area has no visible tab") end
    -- The + button follows the last tab. The module switch (All bars) stands at the edge, More left of its label;
    -- removal lives in More.
    local ui = entry.context.dataTextShell
    if ui then
        local actions = assert(ui.topActions)
        local toggle, add, more = actions.switch, actions.addBar, actions.more
        local head = add and add:GetParent()
        Check(head and ui.selector and toggle and more and toggle:IsVisible() and add:IsVisible() and more:IsVisible(),
            "the DataTexts header lost its tabs, Add bar, More or the module switch")
        local point, parent, relative, x = toggle:GetPoint()
        Check(point == "TOPRIGHT" and relative == "TOPRIGHT" and parent == head and x <= 0, "the switch escaped the DataTexts header")
        local _, label, _, gap = more:GetPoint()
        Check(label == toggle.text and gap < 0, "More does not stand left of the switch's label")
        local room = head:GetWidth() + x - P.ModuleSwitch.Width("suite_dataTexts") + gap - more:GetWidth()
        local anchor, last, edge, gap = add:GetPoint()
        Check(anchor == "LEFT" and edge == "RIGHT" and gap >= 0 and last == ui.selector.buttons[#ui.selector.buttons]
            and last:IsVisible(), "Add bar must follow the last bar tab")
        local _, owner, origin, left, y = last:GetPoint()
        local right = left + last:GetWidth() + gap + add:GetWidth()
        Check(owner == head and origin == "TOPLEFT" and left >= 0 and right <= (y <= -56 and head:GetWidth() or room)
            and -y + add:GetHeight()/2 <= head:GetHeight(), "Add bar overlaps More or leaves the header")
        local options, enabled, remove = env.MSUFSuite.Menu.EditorNamespace
        local previous = options.AnchoredContextMenu
        options.AnchoredContextMenu = function(button, populate)
            Check(button == more, "DataTexts menu has the wrong anchor")
            local menu = {}
            function menu:CreateCheckbox(label)
                if label == P.Tr("Enable Data Bars") then enabled = true end
            end
            function menu:CreateButton(label, click)
                if label == P.Tr("Delete bars") then remove = click end
                return {}
            end
            populate(button, menu)
        end
        MenuWorld.FireScript(more, "OnClick", "LeftButton")
        options.AnchoredContextMenu = previous
        Check(not enabled and type(remove) == "function", "DataTexts More kept the old enable entry or lost Delete bars")
    end
end
if arg[4] == "fixture" then
    return { env = env, M = M, world = world, mw = mw, P = P, MenuWorld = MenuWorld, CheckTabDivider = CheckTabDivider }
end
do
    local holder = env.CreateFrame("Frame", nil, env.UIParent)
    holder:Hide()
    local nextY = P.SectionHeading(holder, "Direct tab shortcuts", -10, 248)
    local heading = holder:GetRegions()
    Check(heading and heading._msuf2FontRole == (M.Theme.editorType and "editorSection" or "section"), "section heading role")
    Check(-10 - nextY >= heading:GetStringHeight() + P.T.spacing.xs, "the heading overlaps its first control")
    for _, role in ipairs({ "editorSection", "editorLabel", "card" }) do
        local caption = P.Text(holder, "Choose a data source", 12, -10, 300, nil, role)
        local expected = M.Theme.editorType and role or "card"
        Check(caption._msuf2FontRole == expected, "picker font role mismatch for " .. role)
        Check(caption:GetStringWidth() <= caption:GetWidth(), "picker title clipped for " .. role)
    end
end
world.widgets.Methods.SetDrawBling = world.widgets.Methods.SetDrawBling or function() end
world.widgets.Methods.SetSwipeColor = world.widgets.Methods.SetSwipeColor or function() end
world.widgets.Methods.GetCountdownFontString = world.widgets.Methods.GetCountdownFontString or function(self)
    if not self.countdownFont then self.countdownFont = self:CreateFontString(nil, "OVERLAY") end
    return self.countdownFont
end
-- The Minimap page is on the editor shell (pattern v2): one sticky top bar, then Parts |
-- Preview | Inspector inside the body at a wide menu; a disabled FPS text reveals its switch
-- in the inspector without turning it on.
do
    local page = "suite_minimap"
    for _, size in ipairs({ 370, 1300 }) do
        M.SelectPage("home")
        M.InvalidatePage(page)
        width = size
        Check(M.SelectPage(page), "could not open Minimap settings")
        mw:RunTimers(1000)
        local entry = M.cache[page]
        local mod = P.EditorRegistry.Module("minimap")
        local ui = mod.nav.ui
        Check(ui and ui.head and entry.context.suiteWorkspace == nil and entry.context.minimapPreview,
            "Minimap is not on the editor shell")
        if size == 1300 then
            ui.body:SetSize(1260, 640)
            ui:Layout()
            local columns, body = ui.columns, ui.body:GetWidth()
            Check(columns and columns.preview > 0 and columns.list + columns.inspector + columns.preview + 16 <= body + 1,
                "the Minimap editor columns do not fit the body")
            local config = P.S.Config("minimap")
            local savedFPS = config.infoFPS
            config.infoFPS = false
            Check(mod.nav.Reveal("infoFPS"), "the disabled FPS text did not reveal")
            mw:RunTimers(1000)
            local part = mod.registry.HomeOf("infoFPS")
            local switch
            for _, row in ipairs(ui.elementPanel.rows) do if row.def.key == part.key then switch = row.switch end end
            -- A homes page (Menu/EditorHomes.lua): FPS is a tile of the Texts home, its tick the switch.
            local function Tick(frame)
                if frame.part == part and frame.tick then switch = frame.tick end
                for _, child in ipairs({ frame:GetChildren() }) do Tick(child) end
            end
            if P.EditorHomes.Of(mod) then Tick(ui.inspector) end
            Check(select(2, mod.nav.Current()) == part.key and switch and switch:IsVisible() and switch.on == false,
                "the disabled Minimap FPS settings did not reveal its Show FPS control")
            Check(config.infoFPS == false, "opening the disabled FPS settings enabled the setting")
            config.infoFPS = savedFPS
        end
    end
end
-- The HUD page (pattern v2, Pages/HUD/HUDPage.lua): one tab per HUD feature in the editor's sticky
-- top bar. Wide and narrow, every tab is visible inside the header, a click selects that feature and
-- shows only its panel with its own editor controls. At the wide menu its columns fit the
-- body (the fixture lays out no anchors: the body gets the wide menu's size, as the Minimap check does).
-- Which tabs go into More depends on their order and the row's width only (E37): at one width the same tabs stand
-- in the row whichever is selected, and a tab picked from More stays there with the More button carrying its name.
-- (The HUD page gives the row the room its selected tab's buttons leave, so the width itself may change.)
local function ButtonText(button)
    local label = P.HM.GetControlLabel(button)
    return label and label:GetText() or button:GetText()
end
local function CheckHUDPanel(shell, tab, wide)
    if tab.overview then
        -- All HUD (HUDOverview.lua): its cards and its screen stand in the editor's columns.
        Check(shell and shell.cardsFrame:IsVisible() and shell.stage:IsVisible(), "All HUD shows no cards or screen")
    elseif tab.id == "afkScreen" then
        local ed = shell and shell.afkEditor
        Check(ed and ed.list:IsVisible() and ed.contents:IsVisible() and ed.style:IsVisible() and ed.enabled:IsVisible(),
            "AFK is missing its layout, contents, appearance or enable switch")
        Check(not shell.elementPanel:IsShown() and not shell.inspector:IsShown(),
            "the generic editor covers the AFK controls")
        Check(ed.list:GetParent().allPoints == shell.elementPanel and ed.contents:GetParent().allPoints == shell.inspector,
            "AFK controls are not docked to their editor columns")
        Check(#ed.tiles == #P.catalog.afkScreen.rules.layout.choices and #ed.fields == #Suite.AFKFields,
            "the AFK editor lost layouts or content switches")
        for _, tile in ipairs(ed.tiles) do Check(tile:IsVisible(), "an AFK preset is hidden") end
        for _, field in ipairs(ed.fields) do Check(field:IsVisible(), "an AFK content switch is hidden") end
    else
        Check(shell and shell.elementPanel:IsVisible() and shell.inspector:IsVisible(),
            "the HUD tab " .. tab.id .. " has no visible Parts | Inspector editor")
    end
    if wide then
        shell.body:SetSize(1260, 640)
        shell:Layout()
        -- One 8 px gap between the columns, two with a preview (Menu/EditorShell.lua Columns).
        local columns = shell.columns
        local gaps = columns and columns.preview > 0 and 16 or 8
        Check(columns and columns.list + columns.inspector + columns.preview + gaps <= shell.body:GetWidth() + 1,
            "the HUD tab " .. tab.id .. " editor columns do not fit its body")
    end
end
local function CheckHUDTabs(hud, wide)
    local head, selector = hud.head and hud.head.head, hud.head and hud.head.selector
    Check(head and selector and selector:IsVisible() and selector.buttons and #selector.buttons == #hud.tabs,
        "the HUD top bar lost its feature tabs")
    local selected, rows, overflow = hud.selected, {}, 0
    local function InRow()
        local shown = {}
        for index, button in ipairs(selector.buttons) do
            shown[index] = button:IsVisible() and "row" or "more"
            if shown[index] == "more" then overflow = overflow + 1 end
        end
        return table.concat(shown, " ")
    end
    rows[selector:GetWidth()] = InRow()
    Check(wide or overflow > 0, "probe: the narrow HUD top bar has no tab in More")
    for index, button in ipairs(selector.buttons) do
        local tab = hud.tabs[index]
        local fromMore = not button:IsVisible()
        if button:IsVisible() then
            local _, relative, _, x, y = button:GetPoint()
            Check(relative == selector and y == 0 and x + button:GetWidth() <= selector:GetWidth() + .01,
                "HUD tab " .. tab.id .. " leaves the single visible tab row")
            MenuWorld.FireScript(button, "OnClick", "LeftButton")
        else
            Check(selector.more and selector.more:IsVisible(), "hidden HUD tab " .. tab.id .. " has no More button")
            local lines, add = {}, env.GameTooltip.AddLine
            env.GameTooltip.AddLine = function(_, line) lines[#lines + 1] = line end
            MenuWorld.FireScript(selector.more, "OnEnter")
            MenuWorld.FireScript(selector.more, "OnLeave")
            env.GameTooltip.AddLine = add
            Check(#lines == 0, "HUD overflow lists tabs twice, on hover and on click")
            local options = env.MSUFSuite.Menu.EditorNamespace
            local original, choices = options.AnchoredContextMenu, {}
            options.AnchoredContextMenu = function(owner, populate)
                Check(owner == selector.more, "HUD overflow menu has the wrong anchor")
                populate(owner, { CreateButton = function(_, label, choose) choices[label] = choose end })
            end
            MenuWorld.FireScript(selector.more, "OnClick", "LeftButton")
            options.AnchoredContextMenu = original
            for i, choice in ipairs(selector.buttons) do
                local entry = choices[selector.values[i].text]
                Check((type(entry) == "function") == (not choice:IsVisible()), "HUD overflow mismatch for " .. hud.tabs[i].id)
            end
            local choose = choices[selector.values[index].text]
            Check(type(choose) == "function", "HUD More omitted " .. tab.id)
            choose()
        end
        mw:RunTimers(1000)
        local width, shown = selector:GetWidth(), InRow()
        Check(rows[width] == nil or rows[width] == shown, ("selecting HUD tab %s changed which tabs stand in the row"
            .. " at the same width: %s, before %s"):format(tab.id, shown, tostring(rows[width])))
        rows[width] = rows[width] or shown
        Check(button:IsVisible() or selector.more:IsVisible() and ButtonText(selector.more) == P.Tr(selector.values[index].text),
            ("the More button does not name the selected HUD tab %s (from More: %s): %s"):format(tab.id, tostring(fromMore),
                tostring(ButtonText(selector.more))))
        Check(hud.selected == tab.id, "the HUD tab click did not select " .. tab.id)
        for id, panel in pairs(hud.panels) do
            Check(panel:IsShown() == (id == tab.id), "the HUD tab " .. tab.id .. " showed the panel of " .. id)
        end
        CheckHUDPanel(hud.shells[tab.id], tab, wide)
    end
    P.HUDMenu.Choose(hud, selected)
end
for _,size in ipairs({1300, 620}) do
    M.SelectPage("home")
    M.InvalidatePage("suite_hud")
    width = size
    assert(M.SelectPage("suite_hud"), "suite_hud")
    mw:RunTimers(1000)
    local hud = P.HUDMenu.ui
    Check(hud and hud.ctx == M.cache.suite_hud.context and hud.tabs and #hud.tabs >= 10,
        "suite_hud is not the HUD editor page at " .. size)
    CheckHUDTabs(hud, size == 1300)
end
-- Action bars runs on the shared editor shell (pattern v2): the bar tabs sit in its sticky top bar, no topic tabs.
for _,size in ipairs({1300, 620}) do
    M.SelectPage("home")
    M.InvalidatePage("suite_actionbars")
    width = size
    assert(M.SelectPage("suite_actionbars"), "suite_actionbars")
    mw:RunTimers(1000)
    local shell = P.EditorRegistry.Module("actionbars").nav.ui
    Check(shell and shell.selector and shell.elementPanel and shell.inspector, "suite_actionbars has no editor shell at " .. size)
end
for _,page in ipairs({"suite_bags","suite_damageMeter","suite_dataTexts"}) do
    local first
    for _,size in ipairs({1300,680,950,620,1300}) do
        M.SelectPage("home")
        width=size
        assert(M.SelectPage(page),page)
        mw:RunTimers(1000)
        local entry=M.cache[page]
        first=first or entry
        Check(entry==first,page.." resize recreated widgets")
        CheckHeader(entry)
    end
end
-- A narrow FIRST open must retain the same direct navigation as a cached resize.
for _,page in ipairs({"suite_damageMeter","suite_bags"}) do
    for _,size in ipairs({620,720,900}) do
        M.SelectPage("home")
        M.InvalidatePage(page)
        width=size
        assert(M.SelectPage(page))
        mw:RunTimers(1000)
        CheckHeader(M.cache[page])
    end
end
M.SelectPage("home")
M.InvalidatePage("suite_dataTexts")
Suite.Suite.Config("dataTexts").barIds="1,2,3,4,5,6"
for _,size in ipairs({1300,680,480,950,620,1300}) do
    M.SelectPage("home")
    width=size
    assert(M.SelectPage("suite_dataTexts"))
    mw:RunTimers(1000)
    local entry = M.cache.suite_dataTexts
    if size == 480 then
        Check(entry.context.dataTextShell.head:GetWidth()<520, "fixture did not exercise compact DataTexts")
    end
    CheckHeader(entry)
end
local W=M.Widgets
local captured = {}
local toggleAt = W.ToggleAt
W.ToggleAt = function(parent, label, ...)
    local control = toggleAt(parent, label, ...)
    captured[control] = label or "toggle"
    return control
end
local grid = P.RuleGrid
P.RuleGrid = function(...)
    local y, entries = grid(...)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then captured[entry.widget] = entry.rule.key end
    end
    return y, entries
end
M.SelectPage("suite_nameplates")
mw:RunTimers(1000)
-- The Nameplates editor builds a part's settings when the part is selected (the lazy tabs of the
-- old page): select every part of every plate kind so their switches exist, then check them all.
local nameplates=P.EditorRegistry.Module("nameplates")
for _,scope in ipairs(nameplates.registry.Scopes()) do
    for _,part in ipairs(nameplates.registry.PartsFor(scope)) do
        Check(nameplates.nav.SelectPart(part.key,{kind=scope,tab="basics"}) and nameplates.nav.SelectPart(part.key,{kind=scope,tab="all"}),"could not select Nameplates part "..part.key)
        local opened = {}
        for _, group in ipairs(nameplates.registry.GroupsFor(part, scope)) do
            for _, key in ipairs(nameplates.registry.SettingsFor(part, group, scope)) do
                local record = nameplates.registry.Setting(key)
                local overlay = record and record.editor and record.editor:match("^overlay:(.+)$")
                if overlay and not opened[overlay] then
                    opened[overlay] = true
                    nameplates.overlay.Open(nameplates.nav.Ui(true), overlay, part, scope)
                    nameplates.overlay.Close()
                end
            end
        end
    end
end
mw:RunTimers(1000)
local hovered=0
W.ToggleAt = toggleAt
P.RuleGrid = grid
for button,key in pairs(captured) do
    local hover=button._msuf2ToggleRowHover
    if hover then
        hovered=hovered+1
        Check(not hover:IsShown(),key.." idle hover artwork is shown")
        local hit=button._msuf2LabelHit
        MenuWorld.FireScript(hit,"OnEnter")
        if button:IsEnabled() then Check(hover:IsShown(),key.." hover feedback missing") end
        MenuWorld.FireScript(hit,"OnLeave")
        Check(not hover:IsShown(),key.." leave retained hover artwork")
        W.SetControlShown(button,false)
        W.SetControlShown(button,true)
        Check(not hover:IsShown(),key.." reopen exposed hover artwork")
        W.SetControlEnabled(button,false)
        MenuWorld.FireScript(hit,"OnEnter")
        Check(not hover:IsShown(),key.." disabled hover artwork is shown")
    end
end
-- 2026-12-01: the Nameplates editor builds 188 (Forever) / 189 (Retail) switches with hover art over all
-- its parts and plate kinds, about five checks each; the HUD tabs, Minimap, Action bars and the Bags,
-- Damage meter and Data texts headers add about 500. The floors fail when the part walk stops building
-- the switches or a page loses its editor checks, not when a part gains or loses a setting.
Check(hovered>=150,"the Nameplates editor built only "..hovered.." switches with hover artwork")
Check(checks>1000,"missing real menu geometry coverage: "..checks.." checks")
-- Rebuild the actual rail after mounting Suite, as on a fresh game load. Suite pages light the rail
-- at full strength, like Core pages; the shared selection driver never carries a dimmed fill along.
do
    local rail = env.CreateFrame("Frame", nil, env.UIParent)
    rail:SetSize(240, 800)
    M.BuildNavRail(rail)
    M.UpdateNav("suite_nameplates")
    local driver = assert(M.navButtons.suite_nameplates._msuf2SelectionMotion.driver)
    Check(math.abs(driver:GetAlpha() - 1) < 0.001, "a Suite page dimmed its rail selection")
    -- A native page next to the Suite pages: an 8.0 host has no Bars page, its Colors page stands in.
    for _, key in ipairs({ "suite_chat", M.navButtons.opt_bars and "opt_bars" or "opt_colors", "suite_nameplates", "suite_cooldownManager", "suite_buffReminders" }) do
        assert(M.navButtons[key], key)
        M.UpdateNav(key)
        Check(math.abs(driver:GetAlpha() - 1) < 0.001, key .. " inherited another page's selection fill")
    end
end
-- The Suite tab of MSUF's Colors page after a menu resize, also one of the height only: every control and text stands
-- where a page built at that size has it, in the open sub-tab and in one first opened after the resize.
do
    local height = 900
    local function Open(newWidth, newHeight, fresh)
        width, height = newWidth, newHeight
        if fresh then M.InvalidatePage("opt_colors") end
        M.activeKey = nil
        M.SetMenuStateValue("colorsPainterCategory", "suite")
        assert(M.SelectPage("opt_colors"))
        local entry, ids = M.cache.opt_colors, {}
        for id, section in pairs(entry.sections) do
            if id:find("^colors_suite_") then
                ids[#ids + 1] = id
                section._msuf2CollapsibleEntry.SetOpenImmediate(true)
                P.EnsureSectionContent(section)
            end
        end
        mw:RunTimers(1000)
        return entry, ids
    end
    local function Places(frame, path, found)
        for kind, objects in pairs({ child = { frame:GetChildren() }, region = { frame:GetRegions() } }) do
            for i, object in ipairs(objects) do
                local name = path .. " > " .. kind .. " " .. i
                local point, _, relativePoint, x, y = object:GetPoint(1)
                found[name] = { at = tostring(point) .. tostring(relativePoint), x = x or 0, y = y or 0, w = object:GetWidth(),
                    text = object._msuf2SearchText or object.GetText and object:GetText() or object:GetObjectType() }
                -- Core lays out a tab strip's own buttons.
                if kind == "child" and object._msuf2ControlKind ~= "segment" then Places(object, name, found) end
            end
        end
        return found
    end
    -- Opens another sub-tab of every section that has some.
    local function NextTab(entry, ids)
        for _, id in ipairs(ids) do
            for _, child in ipairs({ entry.sections[id]:GetChildren() }) do
                if child._msuf2ControlKind == "segment" and child.buttons then
                    MenuWorld.FireScript(child.buttons[2], "OnClick", "LeftButton")
                end
            end
        end
        mw:RunTimers(1000)
    end
    local metrics, Methods = M.GetContentMetrics, world.widgets.Methods
    M.GetContentMetrics = function() return width, height end
    -- Native: a frame held at its parent's left and right edge is as wide as that room.
    local GetWidth = Methods.GetWidth
    Methods.GetWidth = function(self)
        local left, right
        for i = 1, self:GetNumPoints() do
            local point, relative, relativePoint, x = self:GetPoint(i)
            if relative == self.parent and point == relativePoint then
                if point == "TOPLEFT" or point == "BOTTOMLEFT" then left = x or 0
                elseif point == "TOPRIGHT" or point == "BOTTOMRIGHT" then right = x or 0 end
            end
        end
        if left and right and self.parent then return math.max(0, self.parent:GetWidth() + right - left) end
        return GetWidth(self)
    end
    for _, case in ipairs({ { 820, 900, 820, 860 }, { 820, 900, 668, 900 }, { 668, 900, 820, 900 }, { 820, 900, 668, 900, true } }) do
        local label = ("Suite colors from %dx%d to %dx%d%s"):format(case[1], case[2], case[3], case[4], case[5] and ", next sub-tab" or "")
        local built = Open(case[1], case[2], true)
        local resized, ids = Open(case[3], case[4])
        Check(resized == built, label .. ": the page was rebuilt")
        if case[5] then NextTab(resized, ids) end
        local places, compared = {}, 0
        for _, id in ipairs(ids) do Places(resized.sections[id], id, places) end
        local fresh = Open(case[3], case[4], true)
        if case[5] then NextTab(fresh, ids) end
        for _, id in ipairs(ids) do
            for name, place in pairs(Places(fresh.sections[id], id, {})) do
                local got = assert(places[name], label .. ": " .. name .. " is missing")
                compared = compared + 1
                -- A tab strip (it has no caption) may stay narrower on a wider page, like the menu's other wide controls, and
                -- keep a second row over its panels (the only plain frames).
                Check(got.at == place.at and math.abs(got.x - place.x) <= 2
                    and (math.abs(got.y - place.y) <= 2 or place.text == "Frame" and got.y < place.y)
                    and (math.abs(got.w - place.w) <= 2 or place.text == "" and got.w < place.w),
                    ("%s: %s (%s) is at %s %d, %d and %d wide, on a new page at %s %d, %d and %d wide"):format(label, name,
                    tostring(place.text), got.at, got.x, got.y, got.w, place.at, place.x, place.y, place.w))
            end
        end
        Check(compared > 1000, label .. ": only " .. compared .. " places were compared")
    end
    M.GetContentMetrics, Methods.GetWidth = metrics, GetWidth
end
print("PASS menu geometry/idle-toggle lifecycle "..flavor.." "..checks.." checks")
