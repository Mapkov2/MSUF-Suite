local suiteRoot = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local root = arg[3] or (suiteRoot:match("^(.*)/[^/]+$") .. "/MidnightSimpleUnitFrames")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local function AddNativeLineMethods(world)
    for _, key in ipairs({ "SetThickness", "SetStartPoint", "SetEndPoint" }) do
        world.widgets.Methods[key] = world.widgets.Methods[key] or function() end
    end
end
local mw = MenuWorld.Open(root, flavor, {
    page = "gameplay", clientScriptBindings = true, tocMetadata = true, beforeCore = AddNativeLineMethods,
})
local env, M, core = mw.env, mw.M, mw.core
env.GetCurrentKeyBoardFocus = function() return nil end
local methods = getmetatable(env.UIParent).__index
for _, key in ipairs({ "SetDrawBling", "SetSwipeColor", "SetSwipeTexture", "SetReverse", "SetEdgeScale", "SetMotionScriptsWhileDisabled", "SetCooldownFromDurationObject" }) do
    methods[key] = methods[key] or function() end
end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
-- As in the client, a frame is visible only while its parents are (the host stub reads the own flag only;
-- an editor keeps the rows of a part that is not selected built but hidden).
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
methods.GetCountdownFontString = methods.GetCountdownFontString or function(self)
    if not self.countdownFont then self.countdownFont = self:CreateFontString(nil, "OVERLAY") end
    return self.countdownFont
end
methods.GetThumbTexture = function(self)
    if not self.testThumb then self.testThumb = self:CreateTexture(nil, "ARTWORK") end
    return self.testThumb
end
local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
local disabled = {}
local Support = assert(loadfile(suiteRoot .. "/tools/tests/suite_test_support.lua"))()
env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
env.C_SpecializationInfo.GetSpecialization = env.C_SpecializationInfo.GetSpecialization or function() return nil end
local getCVar = env.C_CVar.GetCVar
env.C_CVar.GetCVar = function(key) if key == "combinedBags" then return "1" end return getCVar(key) end
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
    DoesAddOnExist = function() return true end,
    GetAddOnEnableState = function(name) return disabled[name] and 0 or 2 end,
    LoadAddOn = function(name)
        if Support.LoadLocaleAddon(suiteRoot, name, env) then loaded[name] = true; return true end
        return false, "MISSING"
    end,
    GetNumAddOns = function() return 0 end,
}
local function Load(addon, ns)
    for _, file in ipairs(Support.TocFiles(suiteRoot, addon, "Mainline")) do
        if file:match("%.lua$") then
            local ok, why = mw.world:LoadFile(suiteRoot .. "/" .. addon .. "/" .. file, addon, ns)
            assert(ok, file .. ": " .. tostring(why))
        end
    end
    loaded[addon] = true
end
assert(not (M.cache.gameplay and M.cache.gameplay.qualityOfLifeView),
    "standalone MSUF already exposed Suite controls")
if M.EditorPilot then
    -- An 8.0 host has no castbar page: the unit editor's Castbar part holds those rows.
    for _, row in ipairs(assert(M.EditorPilot.Open("all frames", "Castbar")).partByKey.Castbar.settings) do
        assert(not (row.savedKey or ""):find("msufsuite.", 1, true), "standalone MSUF already exposed Suite castbar artwork")
    end
else
    assert(mw:Select("opt_castbar"))
    mw:RunTimers()
    for _, widget in ipairs(M.cache.opt_castbar.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        assert(not (record and (record.settingKey or ""):find("msufsuite.", 1, true)),
            "standalone MSUF already exposed Suite castbar artwork")
    end
end
if flavor ~= "Forever" then
    assert(mw:Select("opt_misc"))
    for _, widget in ipairs(M.cache.opt_misc.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        assert(not (record and (record.settingKey or ""):find("msufsuite.", 1, true)),
            "standalone MSUF already exposed Suite tooltips")
    end
end
local NS = {}
local secretSpell = setmetatable({}, { __concat = function() error("secret icon in movement label") end })
local isSecret = env.issecretvalue
env.issecretvalue = function(value) return rawequal(value, secretSpell) or isSecret(value) end
Load("MSUF_Suite", NS)
assert(NS.Database.Initialize(nil))
local S, W = NS.Suite, core.ProfileWorkbench
local defaults = core.ProfileFields.CopySnapshot(M.EnsureDB())
core.MSUF_CreateFactoryDefaultProfile = function() return core.ProfileFields.CopySnapshot(defaults) end
env.MSUF_ForceReanchorAllUnitFrames_Once = function() end
-- The menu world does not initialize live unit-frame text runtimes.
env.MSUF_UFCore_NotifyConfigChanged = function() end
local originalContext = M.Search.Text.ControlContext
local finishCalls = 0
local originalRegister = NS.HostBridge.RegisterPageExtension
NS.HostBridge.RegisterPageExtension = function(menu, pageKey, name, provider)
    local finish = provider.finish
    provider.finish = function(key)
        finishCalls = finishCalls + 1
        return finish(key)
    end
    return originalRegister(menu, pageKey, name, provider)
end
local P = {}
dofile(suiteRoot .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
NS.HostBridge.RegisterPageExtension = originalRegister
-- The host window precedes Suite initialization in this fixture.
M.SyncExternalHistoryState()

local checks = 0
local function Check(value, why)
    checks = checks + 1
    assert(value, why)
end
local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
-- The XP editor shares the menu fixture. The separate QoL contract covers its own page and search state.
if arg[4] == "xp-editor" then
    assert(loadfile(suiteRoot .. "/tools/tests/xp_editor_acceptance.lua"))()(mw, P,
        function() return P.HUDMenu.ui.indicatorPreviews.xpBar end, Settle, MenuWorld.FireScript)
    return
end
local function Select(page)
    Check(mw:Select(page) ~= false, "failed to open " .. page)
    Settle()
end
local function Widget(key)
    local entry = M.cache[M.activeKey]
    for _, widget in ipairs(entry.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        if record then
            if record.settingKey == key or (widget._msuf2ControlSchema or {}).setting == key then return widget end
            for _, setting in ipairs(record.searchSettingKeys or {}) do if setting == key then return widget end end
        end
    end
end
-- Independent acceptance follows native public host entries, not row internals.
local publicWidgets=P.W
local sectionSwitchCalls={}
local realSectionSwitch=publicWidgets.SectionSwitch
publicWidgets.SectionSwitch=function(body,...)
    local button=realSectionSwitch(body,...)
    sectionSwitchCalls[body]=button
    return button
end
local contexts={}
for _,page in ipairs({"suite_qualityOfLife","gameplay","suite_hud","suite_bags","opt_misc"}) do
    local build=M.pages[page].build
    M.pages[page].build=function(ctx,...)
        contexts[page]=ctx
        return build(ctx,...)
    end
    M.InvalidatePage(page)
end
local function Feature(id)
    return assert(P.QoLView.FindFeature(id), "missing feature "..id)
end
local function Section(id)
    local feature=Feature(id)
    return P.QoLView.FeatureSectionId(feature)
end
local function Native(id)
    local body=M.cache[M.activeKey].sections[Section(id)]
    local entry=body and P.HM.GetSectionEntry(body)
    Check(entry and entry.kind=="collapsible" and entry.header and entry.builder,
        "missing real native accordion: "..id)
    Check(sectionSwitchCalls[body]==entry.featureSwitch and entry.featureSwitch~=nil,
        "header does not use native SectionSwitch: "..id)
    Check(entry.header:GetParent()==entry.outer,"header lost native parent")
    return entry
end
local function ClickHeader(entry)
    entry.header:GetScript("OnClick")(entry.header,"LeftButton")
    Settle()
end
local function CountWidgets()
    return #(M.cache[M.activeKey].searchWidgets or {})
end
local function CheckGeometry(entry)
    Check(entry.outer:GetHeight()==entry.headerHeight+(entry.open and entry.contentHeight or 0),
        "accordion outer height does not track expanded content")
    local builder=entry.builder
    local priorBottom
    for _,row in ipairs(builder.layoutEntries) do
        if row.kind=="collapsible" and row.outer:IsShown() then
            local _,parent,_,_,y=row.outer:GetPoint(1)
            Check(parent==builder.parent and type(y)=="number","native flow lost its parent or coordinate")
            if priorBottom then Check(y<=priorBottom,"native accordion headers overlap") end
            priorBottom=y-row.outer:GetHeight()
        end
    end
end
local function FindDetail(id)
    for _,rule in ipairs(P.catalog[id].controls) do
        if rule.key~="enabled" and not rule.hidden and not rule.color and not rule.requires
            and not rule.requiresChoice and not rule.enableKey and not rule.disabledBy
            and type(rule.default)=="boolean" then return rule end
    end
end
local function Exact(target,why)
    local called,opened,focused=M.SearchBridge.OpenSearchTarget(target.pageKey,"",nil,nil,{},target)
    Settle()
    Check(called and opened and focused,why)
end
S.Config("dailyComfort").enabled=false
S.Config("quietPopups").enabled=true
Select("suite_qualityOfLife")
local view=M.cache.suite_qualityOfLife.qualityOfLifeView
Check(view and view.selector,"existing category navigation missing")
if flavor == "Forever" then
    -- A category opened after the page refresh builds its simple switches on demand.
    local hints, reward = S.Config("professionHints"), S.Config("questRewardValue")
    local savedHints, savedReward = hints.enabled, reward.enabled
    hints.enabled, reward.enabled = false, true
    for i, item in ipairs(view.selector.values) do
        if item.value == "questsProfessions" then MenuWorld.FireScript(view.selector.buttons[i], "OnClick", "LeftButton") end
    end
    Settle()
    local profession = assert(Widget("msufsuite.professionHints.enabled"))
    local quest = assert(Widget("msufsuite.questRewardValue.enabled"))
    Check(quest:GetChecked() and not profession:GetChecked(), "simple switches ignored saved values on first category visit")
    MenuWorld.FireScript(profession, "OnClick", "LeftButton")
    Settle()
    Check(profession:GetChecked() and hints.enabled and quest:GetChecked() and reward.enabled, "profession hints moved quest reward value")
    MenuWorld.FireScript(quest, "OnClick", "LeftButton")
    Settle()
    Check(profession:GetChecked() and hints.enabled and not quest:GetChecked() and not reward.enabled, "quest reward value moved profession hints")
    hints.enabled, reward.enabled = savedHints, savedReward
    M.Refresh()
    Settle()
end
-- A themed backdrop can be translucent. The page must not show through the search results.
do
    local header = M.cache.suite_qualityOfLife.pageHeader
    local popup
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetParent() == header.section and frame.model and frame.model.SEARCH then popup = frame break end
    end
    local box = assert(popup, "QoL page search is missing").find.box
    local setText = box.SetText
    function box:SetText(text)
        setText(self, text)
        self:GetScript("OnTextChanged")(self, false)
    end
    for attempt = 1, 2 do
        -- Docking the sticky header can reset its children to the page level.
        popup:SetFrameStrata("DIALOG")
        popup:SetFrameLevel(view.body:GetFrameLevel())
        box:SetText("fl")
        Check(popup:IsVisible() and #popup.find.order > 0, "fl did not open QoL search results")
        Check(popup:GetFrameStrata() == "FULLSCREEN_DIALOG", "QoL results share the scrolling page layer")
        Check(popup:GetFrameLevel() > view.body:GetFrameLevel(), "QoL popup stayed behind the page after docking")
        local surface
        for _, region in ipairs({ popup:GetRegions() }) do
            if region.allPoints == popup and region.colorTexture and region.colorTexture[4] == 1
                and region.drawLayer == "BACKGROUND" and region:IsVisible() then surface = region end
        end
        Check(surface, "QoL results need an opaque background covering the tabs and settings")
        box:GetScript("OnEscapePressed")(box)
        Check(not popup:IsShown() and not surface:IsVisible() and view.body:IsVisible(), "Escape did not restore the QoL page")
    end
    box.SetText = setText
end
view:SelectCategory(Feature("dailyComfort").category)
Settle()
local first,second=Native("dailyComfort"),Native("quietPopups")
Check(not first.open and not second.open,"fresh accordions did not default closed")
Check(first.outer:GetAlpha() == 0.6 and second.outer:GetAlpha() == 1, "closed accordions start with their saved state")
Check(not assert(first._msufSuiteResetButton, "missing QoL reset action"):IsShown(),
    "closed QoL section exposes its action button")
Check(not Widget("msufsuite.dailyComfort."..FindDetail("dailyComfort").key),"closed content eagerly instantiated")
local before=CountWidgets()
ClickHeader(first)
Check(first.open and not S.Config("dailyComfort").enabled,"opening enabled disabled feature")
Check(first.outer:GetAlpha() == 0.6, "opening an off accordion must keep its dimming")
do
    local setting = "msufsuite.parallelWindows.enabled"
    local toggle = Widget(setting)
    Check(toggle and toggle:IsVisible() and toggle:IsEnabled(), "independent window toggle is missing")
    Check(not toggle:GetChecked(), "parallel windows defaulted on")
    local limit = Widget("msufsuite.parallelWindows.windowLimit")
    Check(limit and limit:IsVisible() and not limit:IsEnabled() and S.Config("parallelWindows").windowLimit == 0,
        "parallel windows limit did not default to disabled and unlimited")
    toggle:GetScript("OnClick")(toggle, "LeftButton")
    Settle()
    Check(S.Config("parallelWindows").enabled and not S.Config("dailyComfort").enabled,
        "parallel windows toggle changed unrelated helpers")
    Check(limit:IsEnabled(), "window limit did not enable with parallel windows")
    MenuWorld.FireScript(limit, "OnValueChanged", 3, true)
    Settle()
    Check(S.Config("parallelWindows").windowLimit == 3, "window limit did not save from the slider")
    toggle:GetScript("OnClick")(toggle, "LeftButton")
    Settle()
    Check(not S.Config("parallelWindows").enabled, "parallel windows toggle did not turn off")
end
local detailRule=assert(FindDetail("dailyComfort"))
local detail=Widget("msufsuite.dailyComfort."..detailRule.key)
Check(detail and detail:IsVisible(),"open disabled feature did not show its options")
Check(detail:IsEnabled(),"off-state independent stored option is not editable")
local oldDetailValue=S.Config("dailyComfort")[detailRule.key]
detail:SetChecked(not oldDetailValue)
detail:GetScript("OnClick")(detail,"LeftButton")
Settle()
Check(S.Config("dailyComfort")[detailRule.key]==not oldDetailValue and not S.Config("dailyComfort").enabled,
    "editing stored option while off failed or enabled runtime")
Check(M.Undo(),"stored option edit has no Undo")
Check(S.Config("dailyComfort")[detailRule.key]==oldDetailValue and not S.Config("dailyComfort").enabled,
    "Undo did not restore independent option")
Check(M.Redo(),"stored option edit has no Redo")
mw.world:EnterCombat()
Settle()
Check(P.Combat() and not P.RuleEnabled("dailyComfort",detailRule,nil,false,true),"off-state policy bypassed combat gate")
Check(not mw.win:IsShown(),"native menu did not close at combat start")
Check(not P.Set("dailyComfort",detailRule.key,oldDetailValue),"off-state edit committed during combat")
Check(S.Config("dailyComfort")[detailRule.key]==not oldDetailValue,"combat edit changed stored option")
mw.world:LeaveCombat()
Check(P.Suite.Menu.Open("suite_qualityOfLife"),"menu failed to reopen after combat")
Settle()
local built=CountWidgets()
Check(built>before,"opening did not instantiate lazy controls")
ClickHeader(second)
Check(first.open and second.open,"opening second accordion closed the first")
CheckGeometry(first)
CheckGeometry(second)
local stableCount=CountWidgets()
ClickHeader(first)
Check(not first.open and second.open,"closing one accordion changed another")
ClickHeader(first)
Check(first.open and CountWidgets()==stableCount,"reopening duplicated detail controls")
-- Direct master click must not open/close its header.
local wasOpen=first.open
local switchMoves, setPoint = 0, first.featureSwitch.SetPoint
first.featureSwitch.SetPoint = function(self, ...)
    switchMoves = switchMoves + 1
    return setPoint(self, ...)
end
first.featureSwitch:SetChecked(true)
first.featureSwitch:GetScript("OnClick")(first.featureSwitch,"LeftButton")
Settle()
Check(S.Config("dailyComfort").enabled and first.open==wasOpen,"master toggle changed accordion state")
Check(first.outer:GetAlpha() == 1 and second.outer:GetAlpha() == 1, "enabling an accordion restores its opacity")
first.featureSwitch:SetChecked(false)
first.featureSwitch:GetScript("OnClick")(first.featureSwitch,"LeftButton")
Settle()
Check(not S.Config("dailyComfort").enabled,"master did not switch back off")
Check(first.outer:GetAlpha() == 0.6, "disabling the feature dims its accordion again")
Check(first.open and second.open,"master change closed an accordion")
Check(switchMoves == 0, "refresh moved the accordion switch during a click")
-- Host persistence survives page reconstruction while module remains off.
M.InvalidatePage("suite_qualityOfLife")
Select("suite_qualityOfLife")
view=M.cache.suite_qualityOfLife.qualityOfLifeView
view:SelectCategory(Feature("dailyComfort").category)
Settle()
first,second=Native("dailyComfort"),Native("quietPopups")
Check(first.open and second.open,"native open state was lost on rebuild")
Check(not S.Config("dailyComfort").enabled,"rebuild enabled an off feature")
-- Deprecated actions are navigation-only, including control-only favourites.
for _,action in ipairs({"settings","reset"}) do
    local old=P.Meta("suite_qualityOfLife","dailyComfort","action."..action..".enabled","action",Section("dailyComfort"))
    Select("home")
    Exact({pageKey="suite_qualityOfLife",controlId=old.controlId},"old control-only "..action.." bookmark failed")
    Check(not S.Config("dailyComfort").enabled,"old action bookmark enabled a feature")
    Check(S.Config("dailyComfort")[detailRule.key]==not oldDetailValue,"old reset bookmark actually reset a setting")
end
-- The reset moved into the lazily created header menu and remains undoable.
do
    first = Native("dailyComfort")
    local more = assert(first._msufSuiteResetButton, "QoL feature has no header actions")
    Check(first._msuf2SectionActions == more and more:GetParent() == first.header, "reset is not a header action")
    Check(not more._msuf2GetSectionPopup(), "QoL reset popup was built before use")
    Check(not more:IsShown(), "an open QoL header exposes actions without interaction")
    first.header.mouseOver = true
    local tooltip = env.GameTooltip
    env.GameTooltip = nil
    MenuWorld.FireScript(first.header, "OnEnter")
    env.GameTooltip = tooltip
    Check(more:IsShown(), "hover did not reveal the open QoL section's actions")
    more:GetScript("OnClick")(more)
    local popup = assert(more._msuf2GetSectionPopup(), "QoL reset popup did not open")
    MenuWorld.FireVisibilityScripts(popup)
    first.header.mouseOver = false
    MenuWorld.FireScript(first.header, "OnLeave")
    Check(more:IsShown(), "moving off the header hid the active QoL action")
    local reset
    for _, child in ipairs({ popup:GetChildren() }) do
        if child:GetObjectType() == "Button" and child:GetText() == P.Tr("Reset section") then reset = child end
    end
    Check(reset and popup:IsShown(), "QoL popup has no Reset section action")
    local confirm, accept = P.Confirm
    P.Confirm = function(key, _, callback)
        Check(key == "suite-section-reset", "wrong confirmation for a section reset")
        accept = callback
    end
    reset:GetScript("OnClick")(reset)
    P.Confirm = confirm
    Check(accept and S.Config("dailyComfort")[detailRule.key] == not oldDetailValue, "section reset ran before confirmation")
    accept()
    Settle()
    Check(not popup:IsShown() and not more:IsShown(), "reset did not close and hide the section menu")
    Check(S.Config("dailyComfort")[detailRule.key] == detailRule.default and not S.Config("dailyComfort").enabled,
        "QoL reset did not restore the feature's settings while preserving its switch")
    Check(M.Undo(), "QoL header reset has no Undo")
    Check(S.Config("dailyComfort")[detailRule.key] == not oldDetailValue and not S.Config("dailyComfort").enabled,
        "Undo did not restore the QoL option after reset")
    local target = P.HM.GetControlSearchMeta(more)
    first.SetOpenByUser(false)
    Select("home")
    Exact({ pageKey = "suite_qualityOfLife", sectionId = Section("dailyComfort"), controlId = target.controlId,
        prepareKind = target.searchPrepareKind, prepareValue = target.searchPrepareValue },
        "exact reset search did not reach the header menu")
    first = Native("dailyComfort")
    more = first._msufSuiteResetButton
    popup = more._msuf2GetSectionPopup()
    Check(first.open and popup and popup:IsShown() and more:IsShown(), "exact reset search left the menu hidden")
    Check(S.Config("dailyComfort")[detailRule.key] == not oldDetailValue, "search activated the reset")
    popup:Hide()
    first.SetOpenByUser(false)
    first.SetOpenByUser(true)
end
-- Every relocated feature opens native controls and reveals a hidden owner tab.
-- The Experience bar is a HUD editor tab now (no QoL helper group there): suite_hud_basics_view_contract checks
-- that its Edit Mode settings and searches open that tab.
-- Inventory protection and tooltip visibility live in editor pages (pattern v2: the Bags tool part, the
-- Tooltips "visibility" part) instead of QoL accordions there: their rows are hidden while another part is
-- selected, and a search hit (the editor's section or a saved QoL section id) opens the page with the owning
-- part selected and the setting shown, without switching the helper on. suite_bags_inspector_contract and
-- suite_tooltips_registry_contract check their switches and rows.
for _, case in ipairs({
    { id = "inventoryProtection", page = "suite_bags", module = "bags", part = "tools" },
    { id = "tooltipVisibility", page = "suite_tooltips", module = "tooltipAppearance", part = "visibility",
        key = "showItems" },
}) do
    if P.Available(case.id) then
        Check(P.QoLView.GetFeaturePage(Feature(case.id)) == case.page, case.id .. " left its editor page")
        local mod = assert(P.EditorRegistry.Modules()[case.module], case.page .. " registered no editor module")
        local name = case.key or assert(FindDetail(case.id)).key
        local key = "msufsuite." .. case.id .. "." .. name
        local part, group = mod.registry.PartOf(case.id .. ":" .. name)
        Check(part and part.key == case.part, key .. " is not in the " .. case.part .. " part of " .. case.page)
        local other
        for _, candidate in ipairs(mod.registry.Parts()) do
            if candidate.key ~= case.part and not other then other = candidate.key end
        end
        local wasOn = S.Config(case.id).enabled
        for _, section in ipairs({ mod.registry.SectionId(part, group), Section(case.id) }) do
            Select(case.page)
            Check(not M.cache[case.page].qualityOfLifeView, case.page .. " still embeds the QoL helper group")
            Check(mod.nav.SelectPart(other), case.page .. " did not select another part")
            Settle()
            local _, current = mod.nav.Current()
            Check(current == other and not (Widget(key) and Widget(key):IsVisible()),
                case.id .. " rows show while another part is selected")
            Select("home")
            Exact({ pageKey = case.page, settingKey = key, sectionId = section },
                "warm detail search failed " .. case.id .. " via " .. section)
            _, current = mod.nav.Current()
            Check(M.activeKey == case.page and current == case.part,
                "search did not select the part of " .. key .. " via " .. section)
            Check(Widget(key) and Widget(key):IsVisible(), "search left " .. key .. " hidden")
            Check(S.Config(case.id).enabled == wasOn, "search changed the switch of " .. case.id)
        end
    end
end
-- Travel details stay visible for search, but only their own Enable switch can unlock them.
do
    local retail = flavor ~= "Forever"
    local id = retail and "dungeonPortals" or "foreverWorldMap"
    local key = retail and "showMinimap" or "zoneLevels"
    Select("suite_qualityOfLife")
    local travel = M.cache.suite_qualityOfLife.qualityOfLifeView
    local priorCategory, priorFilter = travel.selected, travel.filter
    travel:SetFilter("all")
    travel:SelectCategory("travel")
    local entry = Native(id)
    if not entry.open then ClickHeader(entry) end
    local function Detail(name) return assert(Widget("msufsuite." .. id .. "." .. name), name) end
    local check, toggle = Detail(key), entry.featureSwitch
    Check(check:IsVisible() and check:GetChecked() and not check:IsEnabled(), "off Travel option is still interactive")
    Check(toggle:IsEnabled() and not toggle:GetChecked(), "Travel switch should stay available")
    local function FindCover()
        for _, child in ipairs({ entry.body:GetChildren() }) do
            if child.allPoints == entry.body and child:GetScript("OnMouseDown") then return child end
        end
    end
    local cover, picker = FindCover()
    Check(cover and cover:IsVisible() and cover:GetFrameLevel() > check:GetFrameLevel(), "Travel click cover missing")
    local flash, target, wheel, delta = P.T.PlayNeonFlash, nil, M.ForwardMenuScrollWheel
    P.T.PlayNeonFlash = function(frame) target = frame end
    M.ForwardMenuScrollWheel = function(value) delta = value end
    MenuWorld.FireScript(cover, "OnMouseDown", "LeftButton")
    MenuWorld.FireScript(cover, "OnMouseWheel", -1)
    P.T.PlayNeonFlash, M.ForwardMenuScrollWheel = flash, wheel
    Check(target == toggle and S.Config(id)[key] and not S.Config(id).enabled and entry.open, "blocked click must only flash Enable")
    Check(delta == -1, "off Travel settings swallowed page scrolling")
    if retail then
        for _, child in ipairs({ entry.body:GetChildren() }) do
            if child.GetText and child:GetText() == P.Tr("Choose dungeon portals") then picker = child end
        end
        Check(picker and not picker:IsEnabled(), "Choose dungeon portals is active while off")
        Check(not Detail("portalSet"):IsEnabled() and not Detail("flyoutScale"):IsEnabled(), "portal dropdown or scale active")
    end
    local function Switch(on)
        toggle:SetChecked(on)
        MenuWorld.FireScript(toggle, "OnClick", "LeftButton")
        Settle()
    end
    Switch(true)
    Check(S.Config(id).enabled and entry.open and not cover:IsShown() and check:IsEnabled(), "Travel did not unlock")
    if retail then
        Check(picker:IsEnabled() and Detail("portalSet"):IsEnabled() and Detail("flyoutScale"):IsEnabled()
            and not Detail("favoriteHearths"):IsEnabled(), "portal subsetting dependencies changed")
    end
    Switch(false)
    Check(cover:IsVisible() and check:GetChecked() and not check:IsEnabled(), "turning Travel off did not lock details")
    Switch(true)
    Check(M.Undo(), "Travel Enable has no undo")
    Settle()
    -- Undo may rebuild the page, so check the new widgets.
    entry = Native(id)
    check, cover = Detail(key), FindCover()
    Check(not S.Config(id).enabled and cover:IsVisible() and not check:IsEnabled(), "undo did not relock Travel")
    ClickHeader(entry)
    ClickHeader(entry)
    Check(cover:IsVisible() and check:GetChecked() and not check:IsEnabled(), "Travel lock lost on reopen")
    ClickHeader(entry)
    travel = M.cache.suite_qualityOfLife.qualityOfLifeView
    travel:SelectCategory(priorCategory)
    travel:SetFilter(priorFilter)
end
-- Signposts: every feature another page owns now keeps exactly one link row in its QoL category, made from the
-- ownership data. The link and a page-search hit take the sidebar search's route to the owning page and section;
-- the page search finds the signpost and no setting row of a moved feature. The Gameplay category moves whole and
-- has no signposts.
do
    -- Unknown globals are stub handles in this world; the Chat page's crafting window row counts the chat windows.
    env.Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
    local QOL, V = "suite_qualityOfLife", P.QoLView
    local expected, keys, rows = {}, {}, {}
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
        local page = V.GetFeaturePage(feature)
        if page ~= QOL and feature.category ~= "gameplay" then
            expected[feature.id .. "." .. feature.switch] = { page = page, category = feature.category }
        end
    end
    if P.PlayerAurasPage.registered then
        for _, id in ipairs({ "playerAuras", "playerAuraSkins" }) do
            expected[id .. ".enabled"] = { page = "auras3_styling", category = "character" }
        end
    end
    for key in pairs(expected) do keys[#keys + 1] = key end
    table.sort(keys)
    Check(#keys >= 20, "the ownership data lists too few moved features")
    Select(QOL)
    view = M.cache.suite_qualityOfLife.qualityOfLifeView
    local filter = view.filter
    local function Row(key)
        Check(view:SelectCategory(expected[key].category), "moved feature's category is not on the page: " .. key)
        Settle()
        for _, row in ipairs(view.panels[expected[key].category].signposts.rows) do
            if row.group.id .. "." .. row.group.switch == key then return row end
        end
    end
    for id in pairs(view.categories) do
        view:SelectCategory(id)
        for _, row in ipairs(view.panels[id].signposts and view.panels[id].signposts.rows or {}) do
            local key = row.group.id .. "." .. row.group.switch
            Check(expected[key] and expected[key].category == id and not rows[key],
                "signpost is not the one row of a moved feature in its category: " .. key)
            rows[key] = true
        end
    end
    local open, landed = M.SearchBridge.OpenSearchTarget, nil
    M.SearchBridge.OpenSearchTarget = function(...)
        local called, opened, focused = open(...)
        landed = { called = called, opened = opened, focused = focused }
        return called, opened, focused
    end
    for _, key in ipairs(keys) do
        Check(rows[key], "moved feature has no signpost: " .. key)
        local want, available = expected[key], P.Available(key:match("^[^.]+")) and true or false
        Select(QOL)
        view = M.cache.suite_qualityOfLife.qualityOfLifeView
        view:SetFilter(available and "all" or "unavailable")
        local row = Row(key)
        Check(row.frame:IsVisible() and row.link:GetText() == V.SignpostText(row.group)
            and V.SignpostText(row.group):find(P.Tr(M.GetMenuPageLabel(want.page)), 1, true),
            "signpost is hidden from its filter or does not name its page: " .. key)
        landed = nil
        row.link:GetScript("OnClick")(row.link)
        Settle()
        Check(landed and landed.called and landed.opened and M.activeKey == want.page,
            "signpost did not open " .. want.page .. ": " .. key)
        Check(landed.focused or not available, "signpost did not reach its section on " .. want.page .. ": " .. key)
    end
    M.SearchBridge.OpenSearchTarget = open
    Select(QOL)
    view = M.cache.suite_qualityOfLife.qualityOfLifeView
    view:SetFilter("all")
    local popup
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame.texts and frame.texts.title == "Quality of Life" and frame.model and frame.model.SEARCH
            and frame.find.box:IsVisible() then popup = frame break end
    end
    local search = assert(popup, "QoL page search is missing").model.SEARCH
    -- Preserve spellings understood by Menu2, without expanding an ordinary plus sign.
    local fold = P.EditorSearch.Fold
    Check(fold("Mythic+") == "mythic plus" and fold("M+20") == "mythic plus 20"
        and fold("Item +20") == "item 20" and fold("System + UI") == "system ui", "dungeon shorthand drifted")
    local scoreSection = V.FeatureSectionId(Row("tooltipMPlusScore.enabled").group)
    for _, query in ipairs({ "M+", "Mythic+", "Mythic plus", "Mythic score in tooltips" }) do
        local found = false
        for _, unit in ipairs(search.Units(query)) do
            if unit.partKey == scoreSection and unit.partHit then found = true end
        end
        Check(found, "missing tooltip score signpost for " .. query)
    end
    for _, key in ipairs(keys) do
        local row = Row(key)
        local section, signpost = V.FeatureSectionId(row.group), nil
        for _, unit in ipairs(search.Units(V.FeatureTitle(row.group))) do
            if unit.partKey == section then signpost = unit end
            for _, hit in ipairs(unit.settings) do
                Check(not expected[hit.record.section.module .. ".enabled"],
                    "QoL search shows a setting of a moved feature: " .. key)
            end
        end
        Check(signpost and signpost.partHit and #signpost.settings == 0 and signpost.label == V.SignpostText(row.group),
            "QoL search did not return the signpost of " .. key)
        if P.Available(row.group.id) then
            Check(search.Open(signpost.hit) and M.activeKey == expected[key].page, "signpost search hit failed: " .. key)
            Select(QOL)
            view = M.cache.suite_qualityOfLife.qualityOfLifeView
        end
    end
    -- Typing and Enter take the first hit; an empty result offers the sidebar search's hand-off.
    local box, setText = popup.find.box, popup.find.box.SetText
    function box:SetText(text)
        setText(self, text)
        self:GetScript("OnTextChanged")(self, false)
    end
    box:SetText("qqzx none")
    Check(popup:IsShown() and popup.find.everywhere and popup.find.everywhere:IsShown(),
        "an empty QoL search lost the Search all settings hand-off")
    box:SetText(V.FeatureTitle(Feature("xpBar")))
    box:GetScript("OnEnterPressed")(box)
    Settle()
    Check(M.activeKey == V.GetFeaturePage(Feature("xpBar")), "Enter on a signpost hit did not open its page")
    -- The Gameplay category has no tab here while the host page shows it: only the search signposts its features.
    if P.GameplayPage.registered then
        local feature, found
        for _, group in ipairs(V.GameplayCategory.features) do
            -- Keep Action Tracker cold for the lazy-detail check below.
            if group.id ~= "actionTracker" and P.Available(group.id) then feature = group break end
        end
        for _, unit in ipairs(search.Units(V.FeatureTitle(feature))) do
            if unit.partKey == V.FeatureSectionId(feature) then found = unit end
        end
        Check(found and #found.settings == 0 and found.label == V.SignpostText(feature),
            "QoL search lost the Gameplay signposts")
        Check(search.Open(found.hit) and M.activeKey == "gameplay", "a Gameplay signpost hit did not open Gameplay")
    end
    box.SetText = setText
    Select(QOL)
    view = M.cache.suite_qualityOfLife.qualityOfLifeView
    view:SetFilter(filter)
end
for _,case in ipairs({
    {id="actionTracker",page="gameplay"},
}) do
    if P.Available(case.id) then
        Select(case.page)
        local gameplay = M.cache[case.page].qualityOfLifeView
        Check(gameplay.filterControl and gameplay.filterControl:IsVisible() and #gameplay.selector.buttons == #P.QoLView.GameplayCategory.subgroups,
            "the Gameplay tabs lost their shared feature filter")
        Check(gameplay:SelectCategory(Feature(case.id).tab), "Gameplay did not select the feature's subgroup")
        local native=Native(case.id)
        Check(not Widget("msufsuite."..case.id.."."..assert(FindDetail(case.id)).key),"relocated details eager "..case.id)
        ClickHeader(native)
        Check(native.open,"relocated native header did not open "..case.id)
        local ctx=contexts[case.page]
        local workspace=case.context and ctx[case.context]
        if case.id=="inventoryProtection" then
            for _,value in pairs(ctx) do
                if type(value)=="table" and value.groups and value.groups.inventory then workspace=value end
            end
        end
        if workspace then workspace.select(case.other) end
        Select("home")
        local rule=FindDetail(case.id)
        Exact({pageKey=case.page,settingKey="msufsuite."..case.id.."."..rule.key,sectionId=Section(case.id)},
            "warm detail search failed "..case.id)
        Check(Widget("msufsuite."..case.id.."."..rule.key):IsVisible(),"search left detail hidden "..case.id)
        if workspace then Check(workspace.selected==case.wanted,"search did not reveal owner tab "..case.id) end
        CheckGeometry(Native(case.id))
    end
end
-- Both Forever additions use the existing menu and exact setting search. Gathering tooltips is a part of the
-- Tooltips editor (pattern v2): a saved QoL target lands there with that part selected.
for _, case in ipairs({
    { id = "foreverWorldMap", category = "travel", key = "zoneLevels" },
    { id = "gatheringTooltips", category = "questsProfessions", key = "worldTooltips",
        page = "suite_tooltips", module = "tooltipAppearance", part = "lines" },
}) do
    Check(Feature(case.id).category == case.category, "Forever helper is in the wrong menu group")
    Check((P.Available(case.id) == true) == (flavor == "Forever"), "Forever helper lost its client gate")
    if flavor == "Forever" then
        Select("home")
        local key = "msufsuite." .. case.id .. "." .. case.key
        Exact({ pageKey = "suite_qualityOfLife", settingKey = key, sectionId = Section(case.id) },
            "exact Forever setting search failed " .. case.id)
        if case.part then
            local _, current = P.EditorRegistry.Modules()[case.module].nav.Current()
            Check(M.activeKey == case.page and current == case.part and Widget(key):IsVisible(),
                "Forever search did not reveal its option in the " .. case.part .. " part")
        else
            Check(Widget(key):IsVisible() and Native(case.id).open, "Forever search did not reveal its option")
        end
        Check(not S.Config(case.id).enabled, "revealing a Forever setting activated the module")
    end
end
-- All lists the features of the other client too (muted after the others, with their reason); the Unavailable
-- filter shows only them.
Select("suite_qualityOfLife")
view=M.cache.suite_qualityOfLife.qualityOfLifeView
local unavailable=flavor=="Forever" and "mailRecipients" or "fishingComfort"
view:SetFilter("all")
view:SelectCategory(Feature(unavailable).category)
Settle()
local unavailableEntry=Native(unavailable)
Check(unavailableEntry.outer:IsVisible(),"All hid a feature of the other client")
view:SetFilter("unavailable")
Settle()
unavailableEntry=Native(unavailable)
Check(unavailableEntry.outer:IsVisible(),"Unavailable filter did not reveal client-limited feature")
Check(unavailableEntry.featureSwitch:IsEnabled(),"unavailable master lost stored preference editing")
local unavailableBefore=S.Config(unavailable).enabled
unavailableEntry.featureSwitch:GetScript("OnClick")(unavailableEntry.featureSwitch,"LeftButton")
Settle()
Check(S.Config(unavailable).enabled~=unavailableBefore,"unavailable preference was not saved")
Check(not S.instances[unavailable] or not S.instances[unavailable].active,"unavailable preference started a runtime")
if not unavailableEntry.open then ClickHeader(unavailableEntry) end
local unavailableRule=assert(FindDetail(unavailable))
local unavailableDetail=Widget("msufsuite."..unavailable.."."..unavailableRule.key)
Check(unavailableDetail and not unavailableDetail:IsEnabled(),"unavailable detail bypassed its client gate")
unavailableEntry.featureSwitch:GetScript("OnClick")(unavailableEntry.featureSwitch,"LeftButton")
Settle()
-- Skyriding is a HUD editor tab (pattern v2), no longer a QoL accordion with the QoL off-state policy: as on
-- every editor page an off display locks its settings and names its switch; with it on, the speed limit
-- follows its parent switch, and editing that switch leaves the display's own switch alone.
if P.Available("skyriding") then
    S.Config("skyriding").enabled=false
    S.Config("skyriding").showSpeed=false
    Select("suite_hud")
    Check(S.Open("skyriding"),"skyriding detail shortcut failed")
    Settle()
    local sky=P.EditorRegistry.Modules().skyriding
    Check(sky.nav.Reveal("speedMax",{quiet=true}),"the skyriding speed limit did not land in its HUD tab")
    Settle()
    local _,part=sky.nav.Current()
    Check(part=="skySpeed","the speed limit landed outside the speed bar part: "..tostring(part))
    local limit=Widget("msufsuite.skyriding.speedMax")
    local show
    for _, row in ipairs(sky.nav.ui.elementPanel.rows) do
        if row.def.key == "skySpeed" then show = row.switch end
    end
    Check(limit and limit:IsVisible() and show and show:IsVisible(),"the speed limit or the speed bar's part switch is missing")
    Check(not limit:IsEnabled() and not show:IsEnabled(),"an off HUD display left its settings editable")
    local _,reason=P.RuleEnabled("skyriding",P.catalog.skyriding.rules.showSpeed,nil,true)
    Check(reason==P.Tr("Turn on \"%s\" to change this."):format(P.Tr(P.catalog.skyriding.title)),
        "an off HUD display does not name its switch: "..tostring(reason))
    S.Config("skyriding").enabled=true
    P.Refresh()
    Settle()
    Check(not limit:IsEnabled(),"the display switch bypassed the dependent option gate")
    Check(show:IsEnabled(),"the parent option of an on display is not editable")
    show:GetScript("OnClick")(show,"LeftButton")
    Settle()
    Check(S.Config("skyriding").showSpeed and limit:IsEnabled() and S.Config("skyriding").enabled,
        "dependent option did not follow its parent")
    S.Config("skyriding").enabled=false
    P.Refresh()
    Settle()
end


-- A no-option feature stays a plain master row, not an empty accordion.
Select("suite_qualityOfLife")
view=M.cache.suite_qualityOfLife.qualityOfLifeView
view:SetFilter("all")
do
    local id = "suite_qualityOfLife_graphics_performance"
    local entry = M.cache.suite_qualityOfLife
    for _, category in ipairs(P.QoLView.GetCategories()) do
        view:SelectCategory(category.id)
        local body = entry.sections[id]
        local frame = body and P.HM.GetSectionEntry(body).outer
        while frame and frame:IsShown() do frame = frame:GetParent() end
        local visible = body ~= nil and frame == nil
        Check(visible == (category.id == "interface"), "graphics accordion leaked outside Interface")
    end
    view:SetFilter("disabled")
    view:SelectCategory("character")
    local graphicsResults = {}
    P.AppendGraphicsSearchRows(graphicsResults)
    Exact(graphicsResults[1], "the graphics preset search result did not focus its action")
    local body = entry.sections[id]
    Check(body and view.selected == "interface" and P.HM.GetSectionEntry(body).outer:IsVisible(),
        "exact graphics route failed to reveal Interface under a filter")
    Check(view.filter == "disabled", "graphics navigation replaced the user's filter")
    view:SetFilter("all")
end
local plain
for _,feature in ipairs(P.QualityOfLifeSearchFeatures) do
    local _,rules=P.QoLView.FeatureRules(feature)
    if P.QoLView.GetFeaturePage(feature)=="suite_qualityOfLife" and P.Available(feature.id)
        and not P.QoLView.HasDetails(feature,rules) then plain=feature break end
end
Check(plain,"fixture has no plain feature")
view:SelectCategory(plain.category)
Settle()
Check(not M.cache.suite_qualityOfLife.sections[P.QoLView.FeatureSectionId(plain)],"plain feature acquired empty accordion")
Check(Widget("msufsuite."..plain.id.."."..plain.switch):IsVisible(),"plain master is hidden")
-- Empty filtered flows must not fall back to all native collapsibles.
view:SelectCategory("interface")
for _,feature in ipairs(view.categories.interface.features) do S.Config(feature.id).enabled=false end
view:SetFilter("all")
first=Native("dailyComfort")
first.SetOpenByUser(true)
Settle()
view:SetFilter("enabled")
Settle()
Check(view.emptyShown,"probe did not produce empty filter")
Check(view.body:GetHeight()<=view.top+100,"empty filter retained invisible heights")
-- A category filtered to one actionable section opens its settings on entry.
first.SetOpenByUser(false)
S.Config("dailyComfort").enabled = true
view:SetFilter("enabled")
Settle()
Check(first.open and first.outer:IsVisible() and Widget("msufsuite.dailyComfort.hideTutorials"):IsVisible(),
    "the only visible QoL section still requires a second click")
S.Config("dailyComfort").enabled = false
view:SetFilter("enabled")
first.SetOpenByUser(true)
Settle()

M.InvalidatePage("suite_qualityOfLife")
Select("suite_qualityOfLife")
view=M.cache.suite_qualityOfLife.qualityOfLifeView
Check(view.emptyShown,"saved enabled filter was lost")
Check(not Widget("msufsuite.dailyComfort.hideTutorials"),"saved-open filtered-out content eagerly rebuilt")
view:SetFilter("all")
Settle()
first=Native("dailyComfort")
Check(first.open and Widget("msufsuite.dailyComfort.hideTutorials"),"revealing saved-open content did not build it")
-- Both the popup and the exact native widget are scoped to this QoL page.
do
    local popup
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame.texts and frame.texts.title == "Quality of Life" and frame.model and frame.model.SEARCH
            and frame.find.box:IsVisible() then popup = frame break end
    end
    Check(popup and popup.find.hint:GetText() == P.Tr("Search this page"), "QoL lost the shared page search scope")
    local search = popup.model.SEARCH
    local groups = search.Units("hide tutorail prompts")
    local wanted
    for _, group in ipairs(groups) do
        for _, hit in ipairs(group.settings) do
            if hit.key == "hideTutorials" and hit.record.section.module == "dailyComfort" then wanted = hit end
        end
    end
    Check(wanted and search.Value(wanted) ~= nil, "QoL's spelling match lost its actual control or value")
    Check(#search.Units("backpack border") == 0, "another Suite page leaked into QoL search")
    first.SetOpenByUser(false)
    local target = Widget("msufsuite.dailyComfort.hideTutorials")
    Check(search.Open(wanted), "QoL search did not land on the spelling match")
    Settle()
    Check(first.open and target:IsVisible(), "QoL search did not reveal its controlling section")
    local flash = M.cache.suite_qualityOfLife.wrapper._msuf2SearchHighlight
    Check(flash and flash.allPoints == target, "QoL search did not flash the exact control")
end
-- A switch remains in the current filter for the change that was just made.
view:SetFilter("disabled")
first.featureSwitch:GetScript("OnClick")(first.featureSwitch,"LeftButton")
Settle()
Check(S.Config("dailyComfort").enabled and first.outer:IsVisible(),"changed feature vanished under disabled filter")
view:SetFilter("disabled")
Settle()
Check(not first.outer:IsVisible(),"clearing retained row did not reapply disabled filter")
-- The local Gameplay search covers both owners while native accordion bodies are closed.
Select("gameplay")
do
    local entry = M.cache.gameplay
    local header = entry.pageHeader
    Check(header and header.active and header.hostHeight < 85, "Gameplay search must dock above the native accordions")
    local popup
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetParent() == header.section and frame.model and frame.model.SEARCH then popup = frame break end
    end
    Check(popup and popup.find.hint:GetText() == P.Tr("Search this page"), "Gameplay lost the QoL search field")
    local search = popup.model.SEARCH
    local function Find(query, section, key)
        for _, unit in ipairs(search.Units(query)) do
            if unit.partKey == section then
                if not key then return unit.hit end
                for _, hit in ipairs(unit.settings) do if hit.key == key then return hit end end
            end
        end
    end
    local section = "gameplay_crosshair"
    local native = P.HM.GetSectionEntry(entry.sections[section])
    native.SetOpenByUser(false)
    local box = popup.find.box
    -- The frame fixture stores SetText without firing the client's OnTextChanged callback.
    local setText = box.SetText
    function box:SetText(text)
        setText(self, text)
        self:GetScript("OnTextChanged")(self, false)
    end
    M.Search.MarkIndexDirty()
    M.Search.StaticIndex.ClearCache()
    box:SetText("crosshair thickness")
    Check(not Find("crosshair thickness", section, "gameplay.crosshairThickness"),
        "Gameplay unexpectedly built the native index synchronously")
    M.Search.CancelBackgroundIndex()
    box:GetScript("OnEscapePressed")(box)
    Check(not popup:IsShown(), "Escape did not dismiss the Gameplay results")
    box:SetText("crosshair thickness")
    for i = 1, 1000 do
        if Find("crosshair thickness", section, "gameplay.crosshairThickness") then break end
        mw:RunTimers()
    end
    local hit = Find("crosshair thickness", section, "gameplay.crosshairThickness")
    Check(popup:IsShown() and hit and not native.open, "typing did not find a collapsed native Gameplay setting")
    box:GetScript("OnEnterPressed")(box)
    Settle()
    Check(not popup:IsShown(), "Enter did not dismiss the Gameplay results")
    local flash = entry.wrapper._msuf2SearchHighlight
    Check(native.open and flash and flash.allPoints == Widget("gameplay.crosshairThickness"),
        "Gameplay search did not reveal the exact native control")
    native.SetOpenByUser(false)
    local crosshair = Find("Combat Crosshair", section)
    Check(crosshair and search.Open(crosshair) and native.open, "Gameplay search could not open the native section")
    local action = Section("actionTracker")
    local switch = Find("cast history", action, "enabled")
    local before = S.Config("actionTracker").enabled
    Check(switch and search.Open(switch), "Gameplay search missed the Suite module alias")
    Settle()
    Check(S.Config("actionTracker").enabled == before, "search toggled the Suite module")
    Check(#search.Units("hide tutorial prompts") == 0, "another page leaked into Gameplay search")
end
-- Movement choices are built before any optional module runtime is needed.
if P.Available("combatMovementCue") then
    local spells = env.C_Spell
    env.C_Spell = setmetatable({}, { __index = spells })
    local names, icons = 0, 0
    env.C_Spell.GetSpellName = function(spell)
        names = names + 1
        return names == 1 and secretSpell or "Movement " .. spell
    end
    env.C_Spell.GetSpellTexture = function()
        icons = icons + 1
        return icons == 2 and secretSpell or 123
    end
    local makeButton, buttons = P.Button, {}
    P.Button = function(ctx, parent, label, ...)
        local button = makeButton(ctx, parent, label, ...)
        local spell = type(label) == "string" and label:match("Movement (%d+)")
        if spell then
            local setActive = button.SetActive
            buttons[#buttons + 1] = { id = spell, button = button }
            button.SetActive = function(self, on, ...)
                self.testActive = on
                return setActive(self, on, ...)
            end
        end
        return button
    end
    local group = Feature("combatMovementCue")
    local page = P.QoLView.GetFeaturePage(group)
    Select(page)
    P.QoLView.RevealFeature(group, M.cache[page], true)
    Settle()
    env.C_Spell, P.Button = spells, makeButton
    Check(not loaded.MSUF_Suite_Modules and names > 1 and icons == names, "movement choices not built cold")
    -- The cue reads eight IDs: a full list refuses a ninth spell, but still gives one back.
    local first, second = buttons[1], buttons[2]
    local config = S.Config("combatMovementCue")
    -- Exercise the real picker on the cold page, without loading the cue runtime.
    do
        local enabled, sound, choice = config.enabled, config.sound, config.soundChoice
        config.enabled, config.sound = true, true
        P.Refresh()
        Settle()
        local anchor = assert(Widget("msufsuite.combatMovementCue.soundChoice"), "movement sound row missing")
        MenuWorld.FireScript(anchor, "OnClick", "LeftButton")
        local picker = P.CDMPage.soundPicker
        Check(picker and picker:IsShown() and picker.anchor == anchor and picker.fixedChoices
            and picker.current == (choice or ""), "movement sound did not open the shared picker")
        MenuWorld.FireScript(anchor, "OnHide")
        Check(not picker:IsShown() and config.soundChoice == choice, "hiding the sound row changed the selection")
        config.enabled, config.sound = enabled, sound
        P.Refresh()
        Settle()
    end
    local function Fill(text)
        P.Set("combatMovementCue", "spellIDs", text)
        P.Refresh()
        Settle()
    end
    local function Click()
        MenuWorld.FireScript(first.button, "OnClick", "LeftButton")
        Settle()
    end
    local seven = "0, 11, 12, 13, 14, 15, 15, 16, 17"
    Fill(seven)
    Check(first.button:IsEnabled() and not first.button.testActive, "seven spells and a repeat counted as a full list")
    Click()
    Check(config.spellIDs == seven .. ", " .. first.id and first.button.testActive and first.button:IsEnabled(),
        "the eighth movement spell was not added")
    Check(not second.button:IsEnabled() and not second.button.testActive, "a full movement list offers a ninth spell")
    Fill(config.spellIDs .. ", " .. second.id)
    Check(not second.button.testActive, "a spell the cue never reads shows as chosen")
    Fill(seven .. ", " .. first.id)
    Click()
    Check(config.spellIDs == seven and second.button:IsEnabled(), "a full movement list kept its spell")
    Fill("")
    Select("gameplay")
end
-- Warm native headers must not displace the feature master aliases.
for _,feature in ipairs(P.QoLView.GameplayCategory.features) do
    if P.Available(feature.id) then
        S.Config(feature.id).enabled=false
        P.QoLView.RevealFeature(feature,M.cache.gameplay,true)
    end
end
Settle()
Select("home")
P.InvalidateSearch()
local api=M.Search._CoreAPI
api.GetSearchRecords()
if api.WhenIndexReady then
    local ready=false
    api.WhenIndexReady(function()ready=true end)
    for i=1,1000 do if ready then break end mw:RunTimers() end
    Check(ready,"native search index did not finish")
end
for _,case in ipairs({{"enemy casts","enemyCastStack"},{"cast list","enemyCastStack"},{"action tracker","actionTracker"}}) do
    if P.Available(case[2]) then
        local found
        for rank,result in ipairs(api.SearchPages(case[1]) or {}) do
            local key=result.exactTarget and result.exactTarget.settingKey or result.settingKey
            if key=="msufsuite."..case[2]..".enabled" then found=rank break end
        end
        Check(found and found<=6,"warm master rank exceeds6: "..case[1].." rank="..tostring(found))
    end
end
do
    local meta = P.Meta("suite_qualityOfLife", "parallelWindows", "enabled", "setting", Section("dailyComfort"))
    local found
    for _, result in ipairs(api.SearchPages("Keep Blizzard windows open") or {}) do
        local target = result.exactTarget or result
        if target.controlId == meta.controlId then found = target break end
    end
    Check(found, "search did not find the Suite window toggle")
    Exact(found, "search could not open the Suite window toggle")
    Check(not S.Config("parallelWindows").enabled, "search changed the window setting")
    local limitTarget
    for _, result in ipairs(api.SearchPages("Blizzard window limit") or {}) do
        local target = result.exactTarget or result
        if target.settingKey == "msufsuite.parallelWindows.windowLimit" then limitTarget = target break end
    end
    Check(limitTarget, "search did not find the window limit")
    Exact(limitTarget, "search could not open the window limit")
end
-- Indicator samples use ordinary menu hit areas and exact real control routes.
-- Stand in only for the renderers; the pages, lazy content and search/focus
-- machinery above remain the shipped host + Suite implementations.
-- The Experience bar and Skyriding are HUD editor tabs (Pages/HUD/HUDIndicatorPreview.lua, pattern v2): their
-- targets are the preview's element ids, and a click selects the element's part in the tab's inspector (owner
-- rule 2) instead of navigating to an exact setting.
Check(P.Available("cursorEffects") and P.HasQoLIndicatorPreview("cursorEffects"), "cursor highlight or preview unavailable on " .. flavor)
Check(Feature("cursorEffects").title == "Cursor highlight", "cursor highlight has a client-specific title")
local previewCases = {
    { "xpBar", "DrawExperienceBarPreview", "suiteXPPreview", "displayStyle", hud = true },
    { "glimmer", "DrawGlimmerPreview", nil, "size" },
    { "skyriding", "DrawSkyridingPreview", "suiteFlightPreview", "host", "speed", "title", "state", hud = true },
    { "actionTracker", "DrawActionTrackerPreview", nil, "rowHeight" },
    { "cursorEffects", "DrawCursorPreview", nil },
    { "battleRes", "DrawBattleResPreview", "suiteBattleResPreview" },
    { "enemyCastStack", "DrawEnemyCastStackPreview", nil, "rowHeight" },
    -- The loot roll window has the current preview UX: a click selects, no exact-setting navigation.
    { "lootRolls", "DrawLootRollPreview", nil },
}
local createPreviewFrame, previewFrames = env.CreateFrame, 0
env.CreateFrame = function(...)
    previewFrames = previewFrames + 1
    return createPreviewFrame(...)
end
local openPreviewTarget, lastPreviewTarget = M.SearchBridge.OpenSearchTarget, nil
M.SearchBridge.OpenSearchTarget = function(page, label, anchor, section, route, exact)
    local called, opened, focused, matched = openPreviewTarget(page, label, anchor, section, route, exact)
    lastPreviewTarget = { key = exact.settingKey, matched = matched, called = called, opened = opened, focused = focused }
    return called, opened, focused, matched
end
for _, case in ipairs(previewCases) do
    local id, export, field = case[1], case[2], case[3]
    if P.Available(id) then
        if id == "battleRes" then S.HideBattleResPreview = function() end end
        S.Config(id).enabled = false
        S[export] = function(parent)
            local host = parent.testIndicatorHost
            if not host then
                host = env.CreateFrame("Frame", nil, parent)
                host:SetSize(220, 36)
                parent.testIndicatorHost = host
                if field then
                    local regions = { host = host }
                    for _, key in ipairs({ "rested", "levelText", "xpText", "percentText", "sessionText", "rateText", "etaText",
                        "levelTimeText", "details", "speed", "title", "state", "icon", "count" }) do
                        regions[key] = host:CreateTexture(nil, "ARTWORK")
                        regions[key]:SetSize(20, 12)
                    end
                    if id == "xpBar" then
                        regions.segments, regions.edges = {}, {}
                        for index = 1, 4 do
                            regions.segments[index] = host:CreateTexture(nil, "ARTWORK")
                            regions.edges[index] = host:CreateTexture(nil, "OVERLAY")
                        end
                        for _, name in ipairs({ "panel", "background", "fill", "restedMarker" }) do
                            regions[name] = host:CreateTexture(nil, "ARTWORK")
                        end
                    end
                    parent[field] = regions
                end
            end
            if id == "battleRes" then
                local view = parent.suiteBattleResPreview
                view.panel = view.panel or host:CreateTexture(nil, "BACKGROUND")
                view.borderBounds = view.borderBounds or host:CreateTexture(nil, "BACKGROUND")
                view.maximum = view.maximum or host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                view.cooldown = view.cooldown or env.CreateFrame("Frame", nil, host)
                view.panel:SetShown(S.Config(id).backgroundShown)
            end
            if id == "lootRolls" and not parent.suiteLootRollPreview then
                -- The runtime's sample view (LootRolls.lua View): one painted row the element editor targets.
                local frame = env.CreateFrame("Frame", nil, host)
                local function Text(value)
                    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                    text:SetText(value)
                    return text
                end
                local row = { frame = frame, item = frame:CreateTexture(nil, "ARTWORK"), name = Text("Sample item"),
                    details = Text("Item level 600"), status = Text("Need"), remaining = Text("12"),
                    timer = env.CreateFrame("StatusBar", nil, frame), actions = {} }
                parent.suiteLootRollPreview = { host = host, rows = { row }, viewCount = 1 }
            end
            return host
        end
        local page = P.QoLView.GetFeaturePage(Feature(id))
        Select(page)
        Check(S.Open(id), "preview feature route failed " .. id)
        Settle()
        local ui, mod
        if case.hud then
            local hud = P.HUDMenu.ui
            Check(page == "suite_hud" and hud and hud.selected == id, "the preview route did not open the HUD tab " .. id)
            ui = assert(hud.indicatorPreviews and hud.indicatorPreviews[id], "HUD tab preview missing " .. id)
            mod = assert(P.EditorRegistry.Modules()[id], "HUD tab without editor module " .. id)
        else
            ui = assert(contexts[page].qolIndicatorPreviews[id], "indicator preview missing " .. id)
            if M.EditorShell and M.EditorShell.PreviewFirst then
                -- The host now animates the pair. This fixture has no animation
                -- clock. Use the actual reduced-motion path to check the final anchors.
                local general = env.MSUF_DB.general
                local motion = general.reduceMotion
                general.reduceMotion = true
                local open, choose = M.Widgets.OpenDropdown
                M.Widgets.OpenDropdown = function(_, items, _, callback) assert(#items == 2) choose = callback end
                for _, order in ipairs({ "right", "center" }) do
                    MenuWorld.FireScript(assert(ui.layoutButton), "OnClick", "LeftButton")
                    choose(order)
                    local _, _, edge = ui.stage:GetParent():GetPoint(1)
                    Check((edge == "TOPLEFT") == (order == "center"), "stale preview position " .. id)
                end
                M.Widgets.OpenDropdown = open
                general.reduceMotion = motion
            end
        end
        if id == "cursorEffects" then
            local c = S.Config(id)
            ui.Paint()
            Check(ui.pad and ui.inside:IsVisible() and ui.streak:IsVisible(), "cursor test pad or shortcuts missing")
            Check(ui.help:GetWidth() == ui.stage:GetWidth(), "sample hint does not follow pad")
            Check(ui.group == "ring" and ui.panels.ring:IsVisible() and not ui.panels.gcd:IsVisible(), "initial cursor panel")
            local width = c.size
            Check(c.ringThickness == 2 and Widget("msufsuite.cursorEffects.ringThickness"):IsVisible(), "ring thickness slider missing")
            P.Set(id, "ringThickness", 4)
            Settle()
            Check(c.ringThickness == 4 and c.size == width, "ring thickness changed cursor size")
            Check(ui.settingsTitle:IsVisible() and ui.stage:GetParent() ~= ui.settingsTitle:GetParent(), "preview and settings columns")
            local oldX, oldY = c.gcdX, c.gcdY
            local prior = c.showGCD
            MenuWorld.FireScript(ui.pad, "OnClick", "LeftButton")
            Check(ui.group == "gcd" and c.showGCD == prior and not ui.freeControls:IsShown(), "test GCD changed profile or showed free fields")
            MenuWorld.FireScript(ui.pad, "OnClick", "RightButton")
            Check(ui.group == "cast" and not c.showCast, "cast test changed profile or missed the cast tab")
            MenuWorld.FireScript(ui.free, "OnClick", "LeftButton")
            Check(c.showGCD and c.gcdDetached and ui.group == "gcd" and ui.panels.gcd:IsVisible(), "free GCD position")
            Settle()
            Check(ui.freeControls:IsVisible(), "free circle size missing")
            local freeHeight = ui.panels.gcd:GetHeight()
            MenuWorld.FireScript(ui.outside, "OnClick", "LeftButton")
            Check(c.showGCD and not c.gcdDetached and c.gcdOutside and not c.enabled, "GCD outside")
            Settle()
            Check(not ui.freeControls:IsShown() and ui.panels.gcd:GetHeight() < freeHeight, "outside shows free placement controls")
            MenuWorld.FireScript(ui.inside, "OnClick", "LeftButton")
            Check(c.showGCD and not c.gcdDetached and not c.gcdOutside, "GCD inside")
            Check(c.gcdX == oldX and c.gcdY == oldY, "attached placement erased free anchor")
            MenuWorld.FireScript(ui.streak, "OnClick", "LeftButton")
            Check(c.showTrail and c.trailStyle == 2 and not c.enabled and ui.group == "trail", "trail shortcut changed module state")
            MenuWorld.FireScript(ui.tabs.visibility, "OnClick", "LeftButton")
            Check(ui.panels.visibility:IsVisible() and not ui.panels.trail:IsVisible(), "cursor panel switch")
            for key, group in pairs({
                size = "ring", ringThickness = "ring", ringOpacity = "ring", showDot = "dot", dotThickness = "dot", dotOpacity = "dot",
                gcdDetached = "gcd", gcdCursorSize = "gcd", gcdThickness = "gcd", gcdCursorOpacity = "gcd",
                showCast = "cast", castSize = "cast", castStyle = "cast", castThickness = "cast", castOpacity = "cast", castEdgeScale = "cast",
                trailWidth = "trail", trailDotSize = "trail", trailDotSpacing = "trail", ringWhen = "visibility", opacity = "visibility",
            }) do
                Exact({ pageKey = page, sectionId = Section(id), settingKey = "msufsuite." .. id .. "." .. key },
                    "cursor setting not found " .. key)
                Check(ui.group == group and ui.panels[group]:IsVisible(), "cursor search did not select " .. group)
            end
            MenuWorld.FireScript(ui.outside, "OnClick", "LeftButton")
            Settle()
            local more = assert(Native(id)._msufSuiteResetButton)
            more._msufSuiteOpenSectionPopup()
            local popup = assert(more._msuf2GetSectionPopup())
            MenuWorld.FireVisibilityScripts(popup)
            local confirm, accept = P.Confirm
            P.Confirm = function(_, _, callback) accept = callback end
            for _, child in ipairs({ popup:GetChildren() }) do
                if child:GetObjectType() == "Button" and child:GetText() == P.Tr("Reset section") then
                    MenuWorld.FireScript(child, "OnClick", "LeftButton")
                    break
                end
            end
            P.Confirm = confirm
            Check(accept and S.Config(id).gcdOutside, "placement changed before confirming reset")
            accept()
            Settle()
            Check(not S.Config(id).gcdOutside and not S.Config(id).gcdDetached, "reset retained an outside or detached GCD")
            Check(S.Config(id).ringThickness == 2, "reset did not restore original ring thickness")
            Check(M.Undo() and S.Config(id).gcdOutside, "undo failed to restore GCD placement")
            Check(S.Config(id).ringThickness == 4, "undo lost ring thickness")
            Settle()
            ui.ReflowPreview(410)
            Check(ui.stage:GetWidth() == 378 and ui.streak:GetWidth() == 185 and ui.outside:GetWidth() == 185, "cursor preview reflow")
            for _, rule in pairs(P.catalog[id].rules) do
                Check(not rule.label:find("(px)", 1, true), "redundant dimension suffix " .. rule.key)
            end
        end
        if id == "glimmer" then
            local message = P.Tr("Needs Interact Key on in Blizzard's Controls settings for mouse and keyboard.")
            local warning
            for _, region in ipairs({ ui.stage:GetParent():GetRegions() }) do
                if region:GetObjectType() == "FontString" and region:GetText() == message then warning = region end
            end
            Check(warning and warning:IsVisible(), "Glimmer's Interact Key warning is missing")
        end
        ui.Paint()
        for index = 4, case.hud and #case or 0 do
            local key = case[index]
            local handle = assert(ui.geo.buttons[key], "HUD tab preview lacks the target " .. id .. "." .. key)
            local part = ui.geo.opts.meta[key].part
            local other
            for _, candidate in ipairs(mod.registry.Parts()) do
                if candidate.key ~= part and not other then other = candidate.key end
            end
            Check(handle:IsVisible() and mod.nav.SelectPart(other), "HUD tab target hidden or tab not selectable " .. key)
            lastPreviewTarget = nil
            handle:GetScript("OnClick")(handle, "LeftButton")
            Settle()
            Check(lastPreviewTarget == nil and ui.geo.selected == key and mod.inspector.Part(mod.nav.ui).key == part,
                "a click on " .. id .. "." .. key .. " did not select its part " .. tostring(part))
            Check(not S.Config(id).enabled, "preview click enabled a module " .. id)
        end
        for index = 4, case.hud and 0 or #case do
            local key = case[index]
            local handle = assert(ui.targets and ui.targets[key], "indicator lacks exact click target " .. id .. "." .. key)
            Check(handle:IsVisible(), "indicator click target hidden " .. key)
            lastPreviewTarget = nil
            handle:GetScript("OnClick")(handle, "LeftButton")
            Settle()
            Check(lastPreviewTarget and lastPreviewTarget.key == "msufsuite." .. id .. "." .. key
                and lastPreviewTarget.called and lastPreviewTarget.opened and lastPreviewTarget.focused
                and lastPreviewTarget.matched, "preview did not focus exact control " .. id .. "." .. key)
            local widget = Widget("msufsuite." .. id .. "." .. key)
            Check(widget and widget:IsVisible(), "preview did not reveal exact setting " .. id .. "." .. key)
            Check(not S.Config(id).enabled, "preview click enabled a module " .. id)
        end
        local stable = previewFrames
        ui.Paint()
        ui.Paint()
        Check(previewFrames == stable, "warm indicator paint created hit areas")
        if id == "battleRes" then
            local title = ui.targets.title
            title:GetScript("OnClick")(title, "LeftButton")
            Check(ui.selectedLayer == "title" and ui.layerPanels.title:IsShown(), "click did not select the title layer")
            local background = ui.layerButtons[1]
            background:GetScript("OnClick")(background, "LeftButton")
            Check(S.Config(id).backgroundShown == false and not ui.targets.background:IsShown(), "background chip did not persist visibility")
            background:GetScript("OnClick")(background, "LeftButton")
            Check(S.Config(id).backgroundShown and ui.targets.background:IsShown(), "background chip did not restore visibility")
            Check(not S.Config(id).enabled, "changing a layer activated the tracker")
            lastPreviewTarget = nil
            Check(ui.OpenTarget("borderOpacity"), "battle rez search did not focus the border settings")
            Settle()
            local updated = contexts[page].qolIndicatorPreviews[id]
            Check(lastPreviewTarget and lastPreviewTarget.focused and updated.layerPanels.border:IsShown(),
                "search did not reveal the border layer; active layer: " .. tostring(updated.selectedLayer))
            ui = updated
        end
        if id == "xpBar" then
            Check(ui.targets.percent:GetFrameLevel() > ui.geo.buttons.displayStyle:GetFrameLevel(),
                "movable text did not sit above the background target")
            -- A click on a text (press, release, click; no move) selects that text and its part in the inspector.
            local level = ui.targets.level
            lastPreviewTarget = nil
            for _, script in ipairs({ "OnMouseDown", "OnMouseUp", "OnClick" }) do level:GetScript(script)(level, "LeftButton") end
            Settle()
            Check(ui.xpEditor.selected == level and ui.geo.selected == "level"
                and mod.inspector.Part(mod.nav.ui).key == "level" and lastPreviewTarget == nil,
                "text selection did not select its own part")
            ui.layer.suiteXPPreview.sessionText:Hide()
            ui.Paint()
            Check(not ui.targets.session:IsShown(), "hidden session text retained its hit area")
            ui.layer.suiteXPPreview.sessionText:Show()
            ui.Paint()
            -- The sample values live in the toolbar's Sample menu (owner rule 7), view only.
            Check(not ui.sliders and ui.sampleButton, "the XP tab preview kept sample sliders or lost its Sample menu")
            local contextMenu, radios = P.ContextMenu, {}
            P.ContextMenu = function(owner, build)
                build(owner, { CreateTitle = function() end,
                    CreateRadio = function(_, text, _, set) radios[#radios + 1] = { text = text, set = set } end })
            end
            ui.sampleButton:GetScript("OnClick")(ui.sampleButton)
            P.ContextMenu = contextMenu
            local saved, sample = {}, nil
            for key, value in pairs(S.Config(id)) do saved[key] = value end
            for _, radio in ipairs(radios) do if radio.text == "90%" then sample = radio end end
            Check(sample, "the XP Sample menu lacks its experience values")
            sample.set()
            local same = true
            for key, value in pairs(S.Config(id)) do same = same and saved[key] == value end
            Check(ui.sample.xp == 90 and same and not S.Config(id).enabled, "the Sample menu changed stored settings")
        end
        if id == "lootRolls" then
            local editor = assert(ui.lootEditor, "loot preview lacks its element editor")
            Check(not editor.layerButtons and not editor.chips, "loot preview kept a preview-only layer rail")
            Check(editor.bar and editor.bar:IsVisible() and editor.bar.axisX and editor.bar.editY and editor.bar.noOpen,
                "loot preview lacks the host's X/Y bar or still offers Open settings")
            local icon = editor.rows[1] and editor.rows[1].icon
            Check(icon and icon:IsVisible(), "loot preview icon target missing")
            lastPreviewTarget = nil
            icon:GetScript("OnClick")(icon, "LeftButton")
            Settle()
            Check(lastPreviewTarget == nil and editor.kit:Selected() == icon and editor.sizeShown == "icon",
                "a click on the icon did not select it and show its size")
        end
        if id == "battleRes" then MenuWorld.FireVisibilityScripts(ui.stage) end
        ui.stage:Hide()
        lastPreviewTarget = nil
        if id == "battleRes" then
            Check(ui.moves:Selected() == nil and not ui.stage:IsEventRegistered("PLAYER_REGEN_DISABLED"),
                "closed battle rez preview retained focus or combat events")
        elseif case[4] then
            local handle = case.hud and ui.geo.buttons[case[4]] or ui.targets[case[4]]
            handle:GetScript("OnClick")(handle, "LeftButton")
            Check(lastPreviewTarget == nil, "hidden preview navigated")
        end

    end
end
env.CreateFrame = createPreviewFrame
M.SearchBridge.OpenSearchTarget = openPreviewTarget
-- A search from a HUD tab can land on another HUD tab, while other Suite pages stay out.
do
    Select("suite_hud")
    S.Start() -- Undo reapplies the profile through the controller's listener.
    local overview = P.HUDMenu.Choose(P.HUDMenu.ui, "all")
    local switch = overview.cardOf.objectives.switch
    local confirm, hide, asked, pending = S.Confirm, S.HideQuestion, 0, nil
    S.Confirm = function(key, data)
        Check(key == "options:quest-tracker-reload", "unexpected HUD question")
        asked, pending = asked + 1, data
    end
    S.HideQuestion = function(key) if key == "options:quest-tracker-reload" then pending = nil end end
    M.ClearHistory()
    Check(P.Get("objectives", "enabled"), "the loaded tracker should be enabled")
    switch:GetScript("OnClick")(switch)
    Settle()
    Check(not P.Get("objectives", "enabled") and asked == 1 and pending, "All HUD did not offer to reload")
    Check(M.Undo(), "the tracker switch has no Undo")
    Settle()
    Check(S.Open("objectives"), "could not open the objectives tab for a local HUD search")
    Settle()
    Check(P.Get("objectives", "enabled") and asked == 1 and not pending, "Undo left a quest tracker reload question")
    S.Confirm, S.HideQuestion = confirm, hide
    Check(P.HUDMenu.ui.selected == "objectives", "the quest tracker shortcut stayed on All HUD")
    local modules = P.EditorRegistry.Modules()
    local source = modules.objectives
    local search = source.search.Api()
    local result = search.Query("bar heigth", P.EditorRegistry.Scope(source))
    local tabModules, xp = {}, nil
    local tabs = P.HUDMenu.Tabs()
    Check(tabs[1].overview and tabs[1].id == "all" and not tabs[1].registry, "All HUD must be the overview")
    for i = 2, #tabs do
        local tab = tabs[i]
        Check(not tab.overview and modules[tab.registry] and modules[tab.registry].registry,
            "missing HUD editor registry for " .. tab.id)
        tabModules[modules[tab.registry]] = true
    end
    for _, hit in ipairs(result.otherKinds) do
        if hit.hudModule then
            Check(tabModules[hit.hudModule], "HUD local search leaked an unrelated page")
            if hit.hudModule == modules.xpBar and hit.key == "height" then xp = hit end
        end
    end
    Check(xp and search.Open(xp), "the local HUD spelling match could not open the XP bar height")
    Settle()
    Check(P.HUDMenu.ui.selected == "xpBar" and modules.xpBar.nav.ui,
        "the spelling match did not land on the XP bar tab")
    local foreign = search.Query("backpack border", P.EditorRegistry.Scope(source))
    Check(#foreign.settings == 0 and #foreign.otherKinds == 0 and #foreign.parts == 0,
        "the bags search result was visible in the HUD page")
end
-- Picker-owned hidden rules must clear with Reset section and restore in one undo step.
do
    local cases = {
        { id = "actionTracker", keys = { frameAnchor = "target" } },
        { id = "battleRes", keys = { frameAnchor = "target" } },
        { id = "fishingComfort", keys = { rod = "19970", lure = "6533" } },
        { id = "groupFinderTools", keys = { activities = "123,456" } },
        { id = "dungeonPortals", keys = { customPortals = "445414" } },
        { id = "lootRolls", keys = { nameOffsetX = 45, nameOffsetY = -12 } },
        { id = "lootWindow", keys = { nameX = 45, nameY = -12 } },
    }
    for _, case in ipairs(cases) do
        if P.Available(case.id) then
            local group = Feature(case.id)
            local page = P.QoLView.GetFeaturePage(group)
            Select(page)
            P.QoLView.RevealFeature(group, M.cache[page], true)
            Settle()
            P.Set(case.id, "enabled", true)
            for key, value in pairs(case.keys) do P.Set(case.id, key, value) end
            Settle()
            local more = assert(Native(case.id)._msufSuiteResetButton, "missing section reset for " .. case.id)
            more._msufSuiteOpenSectionPopup()
            local popup = assert(more._msuf2GetSectionPopup())
            MenuWorld.FireVisibilityScripts(popup)
            local confirm, accept = P.Confirm
            P.Confirm = function(_, _, callback) accept = callback end
            for _, child in ipairs({ popup:GetChildren() }) do
                if child:GetObjectType() == "Button" and child:GetText() == P.Tr("Reset section") then
                    MenuWorld.FireScript(child, "OnClick", "LeftButton")
                    break
                end
            end
            P.Confirm = confirm
            Check(accept ~= nil, "reset confirmation missing for " .. case.id)
            accept()
            Settle()
            Check(S.Config(case.id).enabled == true, "section reset changed enabled for " .. case.id)
            for key in pairs(case.keys) do
                Check(S.Config(case.id)[key] == P.catalog[case.id].rules[key].default, "section reset retained " .. case.id .. "." .. key)
            end
            Check(M.Undo(), "section reset undo failed for " .. case.id)
            Settle()
            for key, value in pairs(case.keys) do
                Check(S.Config(case.id)[key] == value, "undo failed to restore " .. case.id .. "." .. key)
                P.Set(case.id, key, P.catalog[case.id].rules[key].default)
            end
            P.Set(case.id, "enabled", false)
            Settle()
        end
    end
end
print("independent_native_accordion_acceptance: "..flavor.." "..checks.." checks")
